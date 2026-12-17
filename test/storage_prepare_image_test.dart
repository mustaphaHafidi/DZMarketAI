import 'dart:math' as math;

import 'package:dzmarket/src/services/storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _noisyJpeg(int width, int height) {
  final random = math.Random(7);
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel
      ..r = random.nextInt(256)
      ..g = random.nextInt(256)
      ..b = random.nextInt(256);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test('a small photo is uploaded untouched', () {
    final small = _noisyJpeg(200, 150);
    expect(small.length, lessThan(450 * 1024));
    final prepared = prepareImageForUpload((bytes: small, fileName: 'a.jpg'));
    expect(identical(prepared.bytes, small), isTrue);
    expect(prepared.contentType, 'image/jpeg');
  });

  test('a large photo is resized off the UI thread and gets smaller', () async {
    final large = _noisyJpeg(2400, 1800);
    expect(large.length, greaterThan(450 * 1024));

    final prepared = await compute(prepareImageForUpload, (
      bytes: large,
      fileName: 'big.jpeg',
    ));

    expect(prepared.bytes.length, lessThan(large.length));
    expect(prepared.fileName, 'big.jpg');
    expect(prepared.contentType, 'image/jpeg');
    final decoded = img.decodeImage(prepared.bytes)!;
    expect(math.max(decoded.width, decoded.height), 1280);
    expect(decoded.width / decoded.height, closeTo(2400 / 1800, 0.01));
  });
}
