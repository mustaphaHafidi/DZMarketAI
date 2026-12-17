import 'package:dzmarket/src/services/i18n.dart';
import 'package:flutter/widgets.dart';

/// i18n key for a stored product condition. Stored values are English
/// ("new", "like new", "good", "fair"); older rows may use "like_new"/"used".
String? conditionLabelKey(String value) {
  switch (value.trim().toLowerCase().replaceAll('_', ' ')) {
    case 'any':
      return 'condition.any';
    case 'new':
      return 'condition.new';
    case 'like new':
      return 'condition.like_new';
    case 'good':
      return 'condition.good';
    case 'fair':
      return 'condition.fair';
    case 'used':
      return 'condition.used';
  }
  return null;
}

/// Label shown to users for a stored condition, in their language.
String conditionLabel(BuildContext context, String value) {
  final key = conditionLabelKey(value);
  return key == null ? value : L10n.tr(context, key);
}
