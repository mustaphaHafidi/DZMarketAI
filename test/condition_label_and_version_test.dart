import 'dart:convert';
import 'dart:io';

import 'package:dzmarket/src/app_version.dart';
import 'package:dzmarket/src/features/listings/condition_label.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _strings(String locale) =>
    jsonDecode(File('assets/i18n/$locale.json').readAsStringSync())
        as Map<String, dynamic>;

final _arabic = RegExp(r'[؀-ۿ]');

void main() {
  test('every stored condition has a translated label', () {
    const stored = {
      'new': 'condition.new',
      'like new': 'condition.like_new',
      'like_new': 'condition.like_new',
      'good': 'condition.good',
      'fair': 'condition.fair',
      'used': 'condition.used',
      'Good ': 'condition.good',
    };
    final fr = _strings('fr');
    final ar = _strings('ar');
    stored.forEach((value, key) {
      expect(conditionLabelKey(value), key, reason: value);
      expect((fr[key] as String).trim(), isNotEmpty, reason: key);
      expect(_arabic.hasMatch(ar[key] as String), isTrue, reason: key);
    });
    expect(conditionLabelKey('unknown'), isNull);
  });

  test('new photo messages exist in French and Arabic', () {
    final fr = _strings('fr');
    final ar = _strings('ar');
    for (final key in [
      'listing.add.uploading_photos',
      'photo.error.access_denied',
      'photo.error.generic',
      'photo.error.no_camera',
      'photo.source.camera',
      'photo.source.gallery',
    ]) {
      expect((fr[key] as String?)?.trim(), isNotEmpty, reason: key);
      expect(_arabic.hasMatch(ar[key] as String), isTrue, reason: key);
    }
    for (final strings in [fr, ar]) {
      final progress = strings['listing.add.uploading_photos'] as String;
      expect(progress, contains('{current}'));
      expect(progress, contains('{total}'));
    }
  });

  test('error reports carry the version written in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull);
    expect(kAppVersion, match!.group(1));
  });
}
