import 'dart:async';

import 'package:dzmarket/src/models/app_notification.dart';
import 'package:dzmarket/src/services/app_error_service.dart';
import 'package:dzmarket/src/services/notification_service.dart';
import 'package:dzmarket/src/utils/keep_live_stream.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _connectionLost = RealtimeSubscribeException(
  RealtimeSubscribeStatus.channelError,
  'WebSocketChannelException: SocketException: Failed host lookup',
);
const _reloadFailed = 'ClientException with SocketException: Failed host lookup';

void main() {
  late List<StreamController<List<String>>> sources;
  late bool foreground;

  setUp(() {
    sources = [];
    foreground = true;
  });

  Stream<List<String>> live() => keepLiveStream(
    () {
      final source = StreamController<List<String>>();
      sources.add(source);
      return source.stream;
    },
    isConnectionError: AppErrorService.isConnectionFailure,
    canReopen: () => foreground,
  );

  Widget screen(Stream<List<String>> stream) => MaterialApp(
    home: StreamBuilder<List<String>>(
      stream: stream,
      builder: (context, snapshot) => Text(
        snapshot.hasError ? 'erreur' : (snapshot.data ?? ['vide']).join(','),
      ),
    ),
  );

  testWidgets('a raw stream empties the screen when the connection is lost', (
    tester,
  ) async {
    final raw = StreamController<List<String>>();
    await tester.pumpWidget(screen(raw.stream));
    raw.add(['bonjour']);
    await tester.pumpAndSettle();
    raw.addError(_connectionLost);
    await tester.pumpAndSettle();

    expect(find.text('bonjour'), findsNothing);
  });

  testWidgets('messages stay on screen, then follow the same source', (
    tester,
  ) async {
    await tester.pumpWidget(screen(live()));
    sources.single.add(['bonjour']);
    await tester.pumpAndSettle();
    sources.single.addError(_connectionLost);
    await tester.pumpAndSettle();
    expect(find.text('bonjour'), findsOneWidget);

    sources.single.add(['bonjour', 'salam']);
    await tester.pumpAndSettle();
    expect(find.text('bonjour,salam'), findsOneWidget);
    expect(sources, hasLength(1));
  });

  testWidgets('a failed reload is opened again until it answers', (
    tester,
  ) async {
    await tester.pumpWidget(screen(live()));
    sources.single.add(['bonjour']);
    await tester.pumpAndSettle();

    for (final seconds in [2, 5, 10, 30, 30]) {
      final before = sources.length;
      sources.last.addError(_reloadFailed);
      unawaited(sources.last.close());
      await tester.pumpAndSettle();
      await tester.pump(Duration(seconds: seconds - 1));
      expect(sources, hasLength(before));
      await tester.pump(const Duration(seconds: 1));
      expect(sources, hasLength(before + 1));
      expect(find.text('bonjour'), findsOneWidget);
    }

    sources.last.add(['salam']);
    await tester.pumpAndSettle();
    expect(find.text('salam'), findsOneWidget);
  });

  testWidgets('nothing is reopened in the background or after leaving', (
    tester,
  ) async {
    await tester.pumpWidget(screen(live()));
    sources.single.addError(_reloadFailed);
    unawaited(sources.single.close());
    await tester.pumpAndSettle();
    expect(find.text('erreur'), findsOneWidget);

    foreground = false;
    await tester.pump(const Duration(minutes: 2));
    expect(sources, hasLength(1));
    foreground = true;
    await tester.pump(const Duration(seconds: 2));
    expect(sources, hasLength(2));

    sources.last.addError(_reloadFailed);
    unawaited(sources.last.close());
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
    expect(sources, hasLength(2));
  });

  test('a refused access is still reported and ends the stream', () async {
    final errors = <Object>[];
    final done = Completer<void>();
    live().listen((_) {}, onError: errors.add, onDone: done.complete);
    await Future<void>.delayed(Duration.zero);
    sources.single
      ..add(['bonjour'])
      ..addError(const PostgrestException(message: 'denied', code: '42501'));
    unawaited(sources.single.close());
    await done.future;

    expect(errors, hasLength(1));
    expect(sources, hasLength(1));
  });

  test('notification preferences survive a lost connection', () async {
    final source = StreamController<NotificationPreferences>();
    final received = <NotificationPreferences>[];
    final uncaught = <Object>[];
    runZonedGuarded(() {
      NotificationService.listenToPreferences(source.stream, received.add);
      source
        ..add(const NotificationPreferences(userId: 'a'))
        ..addError(_connectionLost)
        ..add(const NotificationPreferences(userId: 'b'));
    }, (error, _) => uncaught.add(error));
    await source.close();

    expect(uncaught, isEmpty);
    expect(received.map((prefs) => prefs.userId), ['a', 'b']);
  });
}
