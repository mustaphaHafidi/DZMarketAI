import 'dart:convert';
import 'dart:typed_data';

import 'package:dzmarket/src/features/listings/add_listing_page.dart';
import 'package:dzmarket/src/services/photo_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TwoPhotosPicker extends PhotoPicker {
  _TwoPhotosPicker(this.files);

  final List<PlatformFile> files;

  @override
  Future<PhotoSource?> chooseSource(BuildContext context) async =>
      PhotoSource.gallery;

  @override
  Future<List<PlatformFile>> pick(PhotoSource source, {int? limit}) async =>
      files;
}

final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x00, 0x00,
  0x02, 0x00, 0x01, 0xE5, 0x27, 0xD4, 0xA2, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

String _categoriesCache() => jsonEncode({
  'ts': DateTime.now().toIso8601String(),
  'items': [
    {
      'id': '4760',
      'slug': 'vehicles',
      'name_fr': 'Vehicules',
      'name_ar': 'مركبات',
      'icon': '',
      'parent_id': '',
      'sort_order': '1',
    },
    {
      'id': '4761',
      'slug': 'vehicles-cars',
      'name_fr': 'Voitures',
      'name_ar': 'سيارات',
      'icon': '',
      'parent_id': '4760',
      'sort_order': '1',
    },
  ],
});

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    try {
      Supabase.instance.client;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        anonKey: 'test',
      );
    }
  });

  tearDown(() => PhotoPicker.instance = PhotoPicker());

  testWidgets(
    'choosing a vehicle category rebuilds the stepper without delivery steps',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'cache.categories.v5': _categoriesCache(),
      });
      PhotoPicker.instance = _TwoPhotosPicker([
        PlatformFile(name: 'a.png', size: _png.length, bytes: _png),
        PlatformFile(name: 'b.png', size: _png.length, bytes: _png),
      ]);
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const MaterialApp(home: AddListingPage()));
      await tester.pumpAndSettle();

      Stepper stepper() => tester.widget<Stepper>(find.byType(Stepper));
      expect(stepper().steps.length, 8);

      await tester.tap(find.byIcon(Icons.add_photo_alternate_outlined));
      await tester.pumpAndSettle();
      expect(stepper().onStepContinue, isNotNull);
      stepper().onStepContinue!();
      await tester.pumpAndSettle();
      expect(stepper().currentStep, 1);
      expect(stepper().onStepContinue, isNull);

      await tester.tap(find.byIcon(Icons.category_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vehicules'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voitures'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Vehicle listings drop the delivery and shipping steps (8 -> 6).
      expect(stepper().steps.length, 6);
      // The chosen category is displayed and the user can continue.
      expect(find.text('Voitures'), findsWidgets);
      expect(stepper().onStepContinue, isNotNull);
    },
  );
}
