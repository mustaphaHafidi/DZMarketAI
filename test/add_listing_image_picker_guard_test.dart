import 'dart:async';
import 'dart:typed_data';

import 'package:dzmarket/src/features/listings/add_listing_page.dart';
import 'package:dzmarket/src/services/photo_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _DelayedPhotoPicker extends PhotoPicker {
  _DelayedPhotoPicker(this.source);

  final PhotoSource source;
  final completer = Completer<List<PlatformFile>>();
  final requestedSources = <PhotoSource>[];
  final requestedLimits = <int?>[];

  @override
  Future<PhotoSource?> chooseSource(BuildContext context) async => source;

  @override
  Future<List<PlatformFile>> pick(PhotoSource source, {int? limit}) {
    requestedSources.add(source);
    requestedLimits.add(limit);
    return completer.future;
  }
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

  testWidgets('image picker ignores a second tap while it is open', (
    tester,
  ) async {
    final picker = _DelayedPhotoPicker(PhotoSource.gallery);
    PhotoPicker.instance = picker;

    await tester.pumpWidget(const MaterialApp(home: AddListingPage()));
    await tester.pump();

    final addPhoto = find.byIcon(Icons.add_photo_alternate_outlined);
    expect(addPhoto, findsOneWidget);
    await tester.tap(addPhoto);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.hourglass_top_outlined));
    await tester.pump();
    expect(picker.requestedSources, [PhotoSource.gallery]);
    expect(picker.requestedLimits, [5]);

    picker.completer.complete(const []);
    await tester.pump();
  });

  testWidgets('a photo taken with the camera is added to the listing', (
    tester,
  ) async {
    final picker = _DelayedPhotoPicker(PhotoSource.camera);
    PhotoPicker.instance = picker;

    await tester.pumpWidget(const MaterialApp(home: AddListingPage()));
    await tester.pump();
    expect(find.byType(Image), findsNothing);

    await tester.tap(find.byIcon(Icons.add_photo_alternate_outlined));
    await tester.pump();
    expect(picker.requestedSources, [PhotoSource.camera]);

    picker.completer.complete([
      PlatformFile(name: 'shot.png', size: _png.length, bytes: _png),
    ]);
    await tester.pump();
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.hourglass_top_outlined), findsNothing);
  });

  testWidgets('a refused camera access shows a message, not a crash', (
    tester,
  ) async {
    final picker = _DelayedPhotoPicker(PhotoSource.camera);
    PhotoPicker.instance = picker;

    await tester.pumpWidget(const MaterialApp(home: AddListingPage()));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_photo_alternate_outlined));
    await tester.pump();

    picker.completer.completeError(
      const PhotoPickException('photo.error.access_denied'),
    );
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.hourglass_top_outlined), findsNothing);
    expect(find.byIcon(Icons.add_photo_alternate_outlined), findsOneWidget);
  });

  test('image removal rejects an index made stale by an earlier gesture', () {
    expect(AddListingPage.canRemovePickedFile(index: 2, count: 1), isFalse);
    expect(AddListingPage.canRemovePickedFile(index: 0, count: 1), isTrue);
  });
}
