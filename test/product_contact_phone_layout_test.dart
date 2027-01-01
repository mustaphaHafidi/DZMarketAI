import 'dart:convert';
import 'dart:io';

import 'package:dzmarket/src/features/chat/chat_room_page.dart';
import 'package:dzmarket/src/features/listings/product_detail_page.dart';
import 'package:dzmarket/src/services/i18n.dart';
import 'package:dzmarket/src/services/locale_service.dart';
import 'package:dzmarket/src/services/phone_formatter.dart';
import 'package:dzmarket/src/services/translation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// La fiche etroite n'existe que dans l'app mobile : le web affiche toujours la
/// fiche large. Ce test est donc le seul controle automatique de cette fiche.
const _buyerId = '11111111-1111-1111-1111-111111111111';
const _sellerId = '22222222-2222-2222-2222-222222222222';
const _roomId = '33333333-3333-3333-3333-333333333333';

const _phone = '+213550000000';

/// Missing picture on the local server, so that no test reaches the network.
var _imageUrl = '';
var _rooms = <Map<String, Object?>>[];
var _messages = <Map<String, Object?>>[];
final _rpcCalls = <(String, Map<String, dynamic>)>[];

Map<String, Object?> _room() => {
  'id': _roomId,
  'product_id': 350,
  'buyer_id': _buyerId,
  'seller_id': _sellerId,
  'order_id': null,
  'last_message_at': null,
  'last_message_text': null,
};

Map<String, Object?> _vehicle(int id, String ownerId) => {
  'id': id,
  'title': 'Golf 7',
  'price': 480,
  'owner_id': ownerId,
  'is_archived': false,
  'moderation_status': 'approved',
  'status': 'active',
  'stock_quantity': 1,
  'is_negotiable': true,
  'contact_phone': _phone,
  'image_url': _imageUrl,
  'categories': {
    'name_fr': 'Voitures',
    'name_ar': 'سيارات',
    'slug': 'vehicles-cars',
  },
};

Object? _rpc(String name, Map<String, dynamic> params) {
  switch (name) {
    case 'ensure_conversation':
      if (_rooms.isEmpty) _rooms = [_room()];
      return _rooms.first;
    case 'send_message':
      final message = {
        'id': '44444444-4444-4444-4444-44444444444${_messages.length}',
        'conversation_id': params['p_conversation_id'],
        'sender_id': _buyerId,
        'text': params['p_text'],
        'type': params['p_type'] ?? 'text',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      _messages = [..._messages, message];
      return message;
  }
  return null;
}

Future<http.Response> _answer(http.Request request) async {
  final path = request.url.path;
  Object? body;
  if (path.contains('/rpc/')) {
    final name = path.split('/').last;
    final params = jsonDecode(request.body) as Map<String, dynamic>;
    _rpcCalls.add((name, params));
    body = _rpc(name, params);
  } else if (path.contains('/functions/')) {
    body = {'allowed': true, 'action': 'allow'};
  } else {
    final rows = switch (path.split('/').last) {
      'products' =>
        request.url.queryParameters['id'] == 'eq.351'
            ? [_vehicle(351, _buyerId)]
            : [_vehicle(350, _sellerId)],
      'profiles' => [
        {'id': _sellerId, 'full_name': 'Vendeur', 'is_public': true},
      ],
      'conversations' => _rooms,
      'messages' => _messages,
      _ => <Map<String, Object?>>[],
    };
    final single = (request.headers['Accept'] ?? '').contains('pgrst.object');
    body = single ? rows.firstOrNull : rows;
  }
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
    request: request,
  );
}

/// Live channel that accepts every subscription and never pushes anything.
Future<HttpServer> _startLiveServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen((raw) {
      final message = jsonDecode(raw as String) as Map<String, dynamic>;
      final payload = message['payload'];
      final config = payload is Map ? payload['config'] : null;
      final changes = (config is Map ? config['postgres_changes'] : null) ?? [];
      socket.add(
        jsonEncode({
          'event': 'phx_reply',
          'topic': message['topic'],
          'ref': message['ref'],
          'payload': {
            'status': 'ok',
            'response': {
              'postgres_changes': [
                for (final (index, change) in (changes as List).indexed)
                  {...(change as Map), 'id': index + 1},
              ],
            },
          },
        }),
      );
    });
  });
  return server;
}

void main() {
  late HttpServer liveServer;
  late Directory cacheDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    await TranslationService.instance.load();
    liveServer = await _startLiveServer();
    _imageUrl = 'http://127.0.0.1:${liveServer.port}/missing.png';
    cacheDir = await Directory.systemTemp.createTemp('dzm_contact_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => cacheDir.path,
        );
    await Supabase.initialize(
      url: 'http://127.0.0.1:${liveServer.port}',
      anonKey: 'test',
      httpClient: MockClient(_answer),
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'test',
        'token_type': 'bearer',
        'user': {
          'id': _buyerId,
          'aud': 'authenticated',
          'created_at': '2027-01-01T00:00:00Z',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
        },
      }),
    );
  });

  tearDownAll(() => liveServer.close(force: true));

  setUp(() {
    LocaleService.instance.locale.value = const Locale('fr');
    _rooms = [];
    _messages = [];
    _rpcCalls.clear();
  });

  Finder text(String key) => find.text(L10n.trLocale('fr', key));

  List<String> chatCalls() => [
    for (final (name, _) in _rpcCalls)
      if (name == 'ensure_conversation' || name == 'send_message') name,
  ];

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsWidgets);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Opens the listing on a phone-sized screen and runs [body] in real time.
  Future<void> onPhone(
    WidgetTester tester,
    String productId,
    Future<void> Function() body, {
    Widget? app,
  }) async {
    tester.view.physicalSize = const Size(411, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        app ?? MaterialApp(home: ProductDetailPage(productId: productId)),
      );
      await waitFor(tester, text('cta.contact'));
      await body();
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });
  }

  testWidgets('A vehicle shows the seller phone and no stock', (tester) async {
    await onPhone(tester, '350', () async {
      expect(find.text(PhoneFormatter.formatDzMobile(_phone)), findsOneWidget);
      expect(text('cta.call_seller'), findsOneWidget);
      expect(find.textContaining('Stock'), findsNothing);
    });
  });

  testWidgets('Contact writes nothing until the buyer sends a message', (
    tester,
  ) async {
    await onPhone(tester, '350', () async {
      await tester.tap(text('cta.contact'));
      await tester.tap(text('cta.contact'), warnIfMissed: false);
      await waitFor(tester, find.byType(ChatRoomPage));
      await settle(tester);
      expect(find.byType(ChatRoomPage), findsOneWidget);
      expect(chatCalls(), isEmpty);

      await tester.enterText(find.byType(TextField), 'Bonjour');
      await tester.tap(find.byIcon(Icons.send));
      await tester.tap(find.byIcon(Icons.send));
      await waitFor(
        tester,
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Bonjour'),
        ),
      );
      expect(chatCalls(), ['ensure_conversation', 'send_message']);
      expect(_messages.single['text'], 'Bonjour');

      await tester.enterText(find.byType(TextField), 'Toujours disponible ?');
      await tester.tap(find.byIcon(Icons.send));
      await settle(tester);
      expect(chatCalls().skip(2), ['send_message']);
    });
  });

  testWidgets('Contact reopens the existing room without a message', (
    tester,
  ) async {
    _rooms = [_room()];
    await onPhone(tester, '350', () async {
      await tester.tap(text('cta.contact'));
      await waitFor(tester, find.byType(ChatRoomPage));
      await settle(tester);
      expect(chatCalls(), ['ensure_conversation']);
      expect(_messages, isEmpty);
    });
  });

  testWidgets('The system Back key returns to the list, one page at a time', (
    tester,
  ) async {
    // Same navigation as the app: the list opens a listing with `go`.
    final router = GoRouter(
      initialLocation: '/product/350',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('liste')),
        GoRoute(
          path: '/product/:id',
          builder: (_, state) =>
              ProductDetailPage(productId: state.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await onPhone(tester, '350', () async {
      await tester.tap(text('cta.contact'));
      await waitFor(tester, find.byType(ChatRoomPage));
      await settle(tester);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await settle(tester);
      expect(find.byType(ChatRoomPage), findsNothing);
      expect(find.byType(ProductDetailPage), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await settle(tester);
      expect(find.byType(ProductDetailPage), findsNothing);
      expect(find.text('liste'), findsOneWidget);

      // Nothing left to go back to: the app may close.
      expect(await tester.binding.handlePopRoute(), isFalse);
    }, app: MaterialApp.router(routerConfig: router));
  });

  testWidgets('A seller cannot contact themselves', (tester) async {
    await onPhone(tester, '351', () async {
      await tester.tap(text('cta.contact'), warnIfMissed: false);
      await settle(tester);
      expect(find.byType(ChatRoomPage), findsNothing);
      expect(chatCalls(), isEmpty);
    });
  });
}
