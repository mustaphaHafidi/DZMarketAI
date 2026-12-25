import 'dart:convert';

import 'package:dzmarket/src/features/profile/public_profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _sellerId = '22222222-2222-2222-2222-222222222222';

Map<String, Object?> _listing(
  int id,
  String title,
  String moderation, {
  bool archived = false,
}) => {
  'id': id,
  'title': title,
  'price': 1000,
  'owner_id': _sellerId,
  'is_archived': archived,
  'moderation_status': moderation,
  'stock_quantity': 1,
  'status': 'active',
};

final _listings = [
  _listing(1, 'Annonce approuvee', 'approved'),
  _listing(2, 'Annonce masquee', 'masked'),
  _listing(3, 'Annonce bloquee', 'blocked', archived: true),
];

/// Applies the equality filters of the request, like the database API does.
List<Map<String, Object?>> _filtered(Map<String, String> query) => _listings
    .where(
      (row) => query.entries.every(
        (filter) =>
            !filter.value.startsWith('eq.') ||
            '${row[filter.key]}' == filter.value.substring(3),
      ),
    )
    .toList();

Future<http.Response> _answer(http.Request request) async {
  final path = request.url.path;
  var rows = <Map<String, Object?>>[];
  if (path.endsWith('/profiles')) {
    rows = [
      {'id': _sellerId, 'full_name': 'Vendeur', 'is_public': true},
    ];
  } else if (path.endsWith('/products')) {
    rows = _filtered(request.url.queryParameters);
  }
  final single = (request.headers['Accept'] ?? '').contains('pgrst.object');
  return http.Response(
    jsonEncode(single ? rows.firstOrNull : rows),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
    request: request,
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test',
      httpClient: MockClient(_answer),
      // No deep link listener: it needs a native plugin that tests do not have.
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
  });

  testWidgets('Public profile lists approved listings only', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: PublicProfilePage(userId: _sellerId)),
      );
      // The database client decodes answers outside the fake test clock.
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
    });

    expect(find.text('Annonce approuvee'), findsOneWidget);
    expect(find.text('Annonce masquee'), findsNothing);
    expect(find.text('Annonce bloquee'), findsNothing);
  });
}
