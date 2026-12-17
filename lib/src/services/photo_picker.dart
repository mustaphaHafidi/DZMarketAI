import 'package:dzmarket/src/services/i18n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Where a photo comes from.
enum PhotoSource { camera, gallery }

/// A photo could not be picked; [messageKey] is the i18n key to show.
class PhotoPickException implements Exception {
  const PhotoPickException(this.messageKey);

  final String messageKey;

  @override
  String toString() => 'PhotoPickException($messageKey)';
}

/// Picks listing and avatar photos from the camera or the gallery.
///
/// Photos are resized by the platform (Android, iOS) or the browser before
/// they reach Dart, so publishing uploads small JPEG files without decoding
/// large photos on the UI thread.
class PhotoPicker {
  /// Replaced by tests, like `FilePicker.platform`.
  static PhotoPicker instance = PhotoPicker();

  static const double maxEdge = 1280;
  static const int quality = 80;

  ImagePicker? _picker;
  ImagePicker get _imagePicker => _picker ??= ImagePicker();

  /// The camera is offered on phones and tablets, in the app or a mobile
  /// browser; a desktop browser goes straight to the file dialog.
  static bool cameraAvailableOn(TargetPlatform platform) =>
      platform == TargetPlatform.android || platform == TargetPlatform.iOS;

  /// Asks for the source. Returns null when the sheet is dismissed.
  Future<PhotoSource?> chooseSource(BuildContext context) async {
    if (!cameraAvailableOn(defaultTargetPlatform)) return PhotoSource.gallery;
    return showModalBottomSheet<PhotoSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('photo_source_camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(L10n.tr(sheetContext, 'photo.source.camera')),
              onTap: () => Navigator.of(sheetContext).pop(PhotoSource.camera),
            ),
            ListTile(
              key: const Key('photo_source_gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(L10n.tr(sheetContext, 'photo.source.gallery')),
              onTap: () => Navigator.of(sheetContext).pop(PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  /// Returns the picked photos as in-memory files, empty when cancelled.
  /// [limit] caps the gallery selection (null = no cap); the camera gives one.
  Future<List<PlatformFile>> pick(PhotoSource source, {int? limit}) async {
    if (limit != null && limit <= 0) return const [];
    final List<XFile> picked;
    try {
      if (source == PhotoSource.camera) {
        final shot = await _imagePicker.pickImage(
          source: ImageSource.camera,
          maxWidth: maxEdge,
          maxHeight: maxEdge,
          imageQuality: quality,
        );
        picked = [if (shot != null) shot];
      } else {
        picked = await _imagePicker.pickMultiImage(
          maxWidth: maxEdge,
          maxHeight: maxEdge,
          imageQuality: quality,
          limit: limit,
        );
      }
    } on PlatformException catch (e) {
      final key = messageKeyFor(e.code);
      if (key == null) return const [];
      throw PhotoPickException(key);
    }
    final files = <PlatformFile>[];
    for (final file in limit == null ? picked : picked.take(limit)) {
      files.add(toPlatformFile(file.name, await file.readAsBytes()));
    }
    return files;
  }

  /// i18n key for a platform error code, or null when it can be ignored
  /// (a second request while the picker is already open).
  @visibleForTesting
  static String? messageKeyFor(String code) {
    final normalized = code.toLowerCase();
    if (normalized == 'already_active' || normalized == 'multiple_request') {
      return null;
    }
    if (normalized.contains('denied')) return 'photo.error.access_denied';
    if (normalized == 'no_available_camera') return 'photo.error.no_camera';
    return 'photo.error.generic';
  }

  /// Names the file after its real content: a platform may keep a `.heic`
  /// name on a photo it already converted to JPEG while resizing it.
  @visibleForTesting
  static PlatformFile toPlatformFile(String name, Uint8List bytes) {
    final ext = sniffImageExtension(bytes);
    final fixedName = ext == null ? name : _withExtension(name, ext);
    return PlatformFile(name: fixedName, size: bytes.length, bytes: bytes);
  }

  /// File extension matching the image signature, or null if unknown.
  @visibleForTesting
  static String? sniffImageExtension(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'jpg';
    }
    if (b.length >= 4 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return 'png';
    }
    if (b.length >= 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return 'webp';
    }
    if (b.length >= 4 &&
        b[0] == 0x47 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x38) {
      return 'gif';
    }
    return null;
  }

  static String _withExtension(String name, String ext) {
    final base = name.trim().isEmpty ? 'photo' : name.trim();
    final dot = base.lastIndexOf('.');
    final stem = dot > 0 ? base.substring(0, dot) : base;
    return '$stem.$ext';
  }
}
