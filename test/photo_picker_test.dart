import 'package:dzmarket/src/services/photo_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(List<int> head) => Uint8List.fromList([...head, 0, 0, 0, 0]);

void main() {
  group('file content decides the name', () {
    test('a JPEG kept under a .heic name is renamed .jpg', () {
      final file = PhotoPicker.toPlatformFile(
        'IMG_0042.HEIC',
        _bytes([0xFF, 0xD8, 0xFF, 0xE0]),
      );
      expect(file.name, 'IMG_0042.jpg');
      expect(file.extension, 'jpg');
      expect(file.bytes, isNotNull);
      expect(file.size, file.bytes!.length);
    });

    test('PNG, WebP and GIF signatures are recognised', () {
      expect(
        PhotoPicker.sniffImageExtension(_bytes([0x89, 0x50, 0x4E, 0x47])),
        'png',
      );
      expect(
        PhotoPicker.sniffImageExtension(
          _bytes([
            0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, //
            0x57, 0x45, 0x42, 0x50,
          ]),
        ),
        'webp',
      );
      expect(
        PhotoPicker.sniffImageExtension(_bytes([0x47, 0x49, 0x46, 0x38])),
        'gif',
      );
    });

    test('a real HEIC keeps its name so the page can refuse it', () {
      final heic = _bytes([
        0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63, //
      ]);
      expect(PhotoPicker.sniffImageExtension(heic), isNull);
      expect(PhotoPicker.toPlatformFile('a.heic', heic).name, 'a.heic');
    });

    test('a nameless photo gets a usable name', () {
      final file = PhotoPicker.toPlatformFile(
        '  ',
        _bytes([0xFF, 0xD8, 0xFF]),
      );
      expect(file.name, 'photo.jpg');
    });
  });

  group('platform errors', () {
    test('a second request while the picker is open is ignored', () {
      expect(PhotoPicker.messageKeyFor('already_active'), isNull);
      expect(PhotoPicker.messageKeyFor('multiple_request'), isNull);
    });

    test('refused access and missing camera get their own message', () {
      expect(
        PhotoPicker.messageKeyFor('camera_access_denied'),
        'photo.error.access_denied',
      );
      expect(
        PhotoPicker.messageKeyFor('photo_access_denied'),
        'photo.error.access_denied',
      );
      expect(
        PhotoPicker.messageKeyFor('no_available_camera'),
        'photo.error.no_camera',
      );
      expect(PhotoPicker.messageKeyFor('whatever'), 'photo.error.generic');
    });
  });

  test('camera is offered on phones only', () {
    expect(PhotoPicker.cameraAvailableOn(TargetPlatform.android), isTrue);
    expect(PhotoPicker.cameraAvailableOn(TargetPlatform.iOS), isTrue);
    expect(PhotoPicker.cameraAvailableOn(TargetPlatform.windows), isFalse);
    expect(PhotoPicker.cameraAvailableOn(TargetPlatform.macOS), isFalse);
    expect(PhotoPicker.cameraAvailableOn(TargetPlatform.linux), isFalse);
  });

  Future<PhotoSource?> openSheet(WidgetTester tester) async {
    PhotoSource? chosen;
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await PhotoPicker().chooseSource(context);
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (done) return chosen;
    expect(find.byKey(const Key('photo_source_camera')), findsOneWidget);
    expect(find.byKey(const Key('photo_source_gallery')), findsOneWidget);
    await tester.tap(find.byKey(const Key('photo_source_camera')));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    return chosen;
  }

  testWidgets('on a phone the sheet offers camera and gallery', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      expect(await openSheet(tester), PhotoSource.camera);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('on a computer it goes straight to the gallery', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      expect(await openSheet(tester), PhotoSource.gallery);
      expect(find.byKey(const Key('photo_source_camera')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
