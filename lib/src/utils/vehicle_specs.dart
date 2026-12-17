import 'package:dzmarket/src/services/i18n.dart';
import 'package:flutter/widgets.dart';

/// Shared codes/labels for the "Vehicules" category tree, reused by the
/// listing creation form, the browse filters, and the product detail page.
class VehicleSpecs {
  static const List<String> fuels = [
    'petrol',
    'diesel',
    'gpl',
    'electric',
    'hybrid',
  ];

  static const List<String> transmissions = ['manual', 'automatic'];

  static const List<String> bodyTypes = [
    'sedan',
    'suv',
    'hatchback',
    'utility',
    'motorcycle',
  ];

  /// True when [categorySlug] is the root "vehicles" category or one of its
  /// children (slugs are seeded as `vehicles-*`, see the DB migration).
  static bool isVehicleCategory(String? categorySlug) {
    if (categorySlug == null || categorySlug.isEmpty) return false;
    return categorySlug == 'vehicles' || categorySlug.startsWith('vehicles-');
  }

  static bool supportsRoadSpecs(String? categorySlug) {
    return categorySlug == 'vehicles-cars' ||
        categorySlug == 'vehicles-motorcycles' ||
        categorySlug == 'vehicles-utility' ||
        categorySlug == 'vehicles-trucks';
  }

  static bool supportsBodyType(String? categorySlug) {
    return categorySlug == 'vehicles-cars' ||
        categorySlug == 'vehicles-utility' ||
        categorySlug == 'vehicles-trucks';
  }

  /// Groups the digits of [raw] by thousands with a no-break space
  /// ("85000" -> "85 000"). Non-numeric input is returned unchanged so a
  /// half-typed value never disappears from the listing preview.
  static String formatThousands(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^\d+$').hasMatch(value)) return value;
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      if (i > 0 && (value.length - i) % 3 == 0) buffer.write(' ');
      buffer.write(value[i]);
    }
    return buffer.toString();
  }

  static String fuelLabel(BuildContext context, String value) {
    return L10n.tr(context, 'vehicle.fuel.$value', fallback: value);
  }

  static String transmissionLabel(BuildContext context, String value) {
    return L10n.tr(context, 'vehicle.transmission.$value', fallback: value);
  }

  static String bodyTypeLabel(BuildContext context, String value) {
    return L10n.tr(context, 'vehicle.body.$value', fallback: value);
  }
}
