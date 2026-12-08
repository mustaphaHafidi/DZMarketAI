import 'dart:convert';

import 'package:dzmarket/src/features/profile/edit_product_page.dart';
import 'package:dzmarket/src/models/product.dart';
import 'package:dzmarket/src/services/i18n.dart';
import 'package:dzmarket/src/services/locale_service.dart';
import 'package:dzmarket/src/services/translation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Mes annonces" lit les annonces par un flux temps reel, sans jointure :
/// la ligne porte `category_id` mais aucun slug de categorie.
Map<String, dynamic> _streamRow(int categoryId) => {
  'id': 259,
  'title': 'Grand i10',
  'price': 1500000,
  'owner_id': 'owner-1',
  'category_id': categoryId,
  'category_slug': null,
  'brand': 'Hyundai',
  'vehicle_model': 'Grand i10',
  'contact_phone': '+213550000000',
  'delivery_options': ['pickup'],
  'stock_quantity': 1,
};

Map<String, String> _category(String id, String slug) => {
  'id': id,
  'slug': slug,
  'name_fr': slug,
  'name_ar': slug,
  'icon': '',
  'parent_id': '',
  'sort_order': '1',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'cache.categories.v5': jsonEncode({
        'ts': DateTime.now().toIso8601String(),
        'items': [
          _category('4761', 'vehicles-cars'),
          _category('30', 'electronics'),
        ],
      }),
    });
    await TranslationService.instance.load();
  });

  setUp(() {
    LocaleService.instance.locale.value = const Locale('fr');
  });

  Future<void> open(WidgetTester tester, int categoryId) async {
    await tester.pumpWidget(
      MaterialApp(
        home: EditProductPage(
          product: Product.fromJson(_streamRow(categoryId)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder label(String key) =>
      find.text(L10n.trLocale('fr', key), skipOffstage: false);

  testWidgets('a vehicle opened from my listings keeps the vehicle form', (
    tester,
  ) async {
    await open(tester, 4761);

    expect(label('listing.add.vehicle_contact_phone_toggle'), findsOneWidget);
    expect(label('listing.add.stock_label'), findsNothing);
  });

  testWidgets('a standard listing keeps the standard form', (tester) async {
    await open(tester, 30);

    expect(label('listing.add.vehicle_contact_phone_toggle'), findsNothing);
    expect(label('listing.add.stock_label'), findsOneWidget);
  });
}
