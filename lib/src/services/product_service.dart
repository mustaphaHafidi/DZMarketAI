import 'package:dzmarket/src/config/supabase_options.dart';
import 'package:dzmarket/src/models/product.dart';
import 'package:dzmarket/src/services/input_sanitizer.dart';
import 'package:dzmarket/src/services/i18n.dart';
import 'package:dzmarket/src/services/locale_service.dart';
import 'package:dzmarket/src/services/phone_formatter.dart';
import 'package:dzmarket/src/services/rate_limiter.dart';
import 'package:dzmarket/src/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProductService {
  static final Map<String, _ProductCacheEntry> _cache = {};
  static const Duration _cacheTtl = Duration(seconds: 20);
  static const int _maxOwnerProducts = 30;
  static bool _supportsSearchKeywords = true;
  static const String _listingSelect =
      'id,title,price,owner_id,image_url,image_urls,category_id,'
      'categories(name_fr, name_ar, slug),condition,brand,size,color,'
      'vehicle_model,vehicle_year,vehicle_mileage_km,vehicle_fuel,'
      'vehicle_transmission,vehicle_body_type,vehicle_engine,vehicle_power_hp,'
      'contact_phone,'
      'location_wilaya,location_daira,delivery_options,is_negotiable,'
      'shipping_free,stock_quantity,sold_count,is_archived,created_at';

  Stream<List<Product>> streamProducts() {
    final userId = supabase.auth.currentUser?.id;
    final base = RateLimiter.instance.stream(
      'products.stream',
      () => supabase
          .from(SupabaseTables.products)
          .stream(primaryKey: ['id'])
          .eq('moderation_status', 'approved')
          .order('created_at'),
    );
    if (userId == null) {
      return base
          .map((rows) => rows.map(Product.fromJson).toList())
          .map(
            (list) => list
                .where((p) => !p.isArchived && p.stockQuantity > 0)
                .toList(),
          );
    }
    // Filter out own products client-side if filter helper isn't available.
    return base
        .map((rows) => rows.map(Product.fromJson).toList())
        .map(
          (list) => list
              .where(
                (p) =>
                    p.ownerId != userId && !p.isArchived && p.stockQuantity > 0,
              )
              .toList(),
        );
  }

  Stream<List<Product>> streamProductsForOwner(String ownerId) {
    final safeOwnerId = InputSanitizer.sanitizeId(ownerId, maxLength: 64);
    return RateLimiter.instance.stream(
      'products.owner.stream',
      () => supabase
          .from(SupabaseTables.products)
          .stream(primaryKey: ['id'])
          .eq('owner_id', safeOwnerId)
          .order('created_at', ascending: false)
          .limit(_maxOwnerProducts)
          .map((rows) => rows.map(Product.fromJson).toList()),
    );
  }

  Future<List<Product>> fetchProducts({
    String? search,
    String? categoryId,
    List<String>? categoryIds,
    String? condition,
    double? minPrice,
    double? maxPrice,
    String? brand,
    String? size,
    String? color,
    String? nearbyWilaya,
    int? vehicleYearMin,
    int? vehicleYearMax,
    int? vehicleMileageMax,
    String? vehicleFuel,
    String? vehicleTransmission,
    String? vehicleModel,
    String? vehicleBodyType,
    String sort = 'newest',
    int limit = 30,
    int offset = 0,
    bool excludeOwner = true,
  }) async {
    final userId = supabase.auth.currentUser?.id;
    final q = InputSanitizer.sanitizeSearchQuery(search ?? '').toLowerCase();
    final safeCategoryId = InputSanitizer.sanitizeOptionalText(
      categoryId,
      maxLength: 20,
    );
    final safeCategoryIds = (categoryIds ?? const <String>[])
        .map((id) => InputSanitizer.sanitizeOptionalText(id, maxLength: 20))
        .whereType<String>()
        .where((id) => id.isNotEmpty && id != 'any')
        .toSet()
        .toList();
    final safeCondition = InputSanitizer.sanitizeOptionalText(
      condition,
      maxLength: 20,
    );
    final safeBrand = InputSanitizer.sanitizeOptionalText(brand, maxLength: 40);
    final safeSize = InputSanitizer.sanitizeOptionalText(size, maxLength: 40);
    final safeColor = InputSanitizer.sanitizeOptionalText(color, maxLength: 40);
    final safeNearbyWilaya = InputSanitizer.sanitizeOptionalText(
      nearbyWilaya,
      maxLength: 60,
    );
    final safeVehicleFuel = InputSanitizer.sanitizeOptionalText(
      vehicleFuel,
      maxLength: 20,
    );
    final safeVehicleTransmission = InputSanitizer.sanitizeOptionalText(
      vehicleTransmission,
      maxLength: 20,
    );
    final safeVehicleModel = InputSanitizer.sanitizeOptionalText(
      vehicleModel,
      maxLength: 60,
    );
    final safeVehicleBodyType = InputSanitizer.sanitizeOptionalText(
      vehicleBodyType,
      maxLength: 20,
    );
    final key = [
      'q=$q',
      'cat=${safeCategoryId ?? ''}',
      'cats=${safeCategoryIds.join(',')}',
      'cond=${safeCondition ?? ''}',
      'min=${minPrice ?? ''}',
      'max=${maxPrice ?? ''}',
      'brand=${safeBrand ?? ''}',
      'size=${safeSize ?? ''}',
      'color=${safeColor ?? ''}',
      'near=${safeNearbyWilaya ?? ''}',
      'yearMin=${vehicleYearMin ?? ''}',
      'yearMax=${vehicleYearMax ?? ''}',
      'mileageMax=${vehicleMileageMax ?? ''}',
      'fuel=${safeVehicleFuel ?? ''}',
      'transmission=${safeVehicleTransmission ?? ''}',
      'model=${safeVehicleModel ?? ''}',
      'body=${safeVehicleBodyType ?? ''}',
      'sort=$sort',
      'limit=$limit',
      'offset=$offset',
      'user=${userId ?? ''}',
      'exclude=$excludeOwner',
    ].join('|');

    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.timestamp) < _cacheTtl) {
      return cached.items;
    }

    final query = supabase.from(SupabaseTables.products).select(_listingSelect);
    var filtered = query;
    filtered = filtered.eq('is_archived', false);
    filtered = filtered.gt('stock_quantity', 0);
    filtered = filtered.eq('moderation_status', 'approved');
    if (excludeOwner && userId != null) {
      filtered = filtered.neq('owner_id', userId);
    }
    if (q.isNotEmpty) {
      final orParts = <String>['title.ilike.%$q%', 'description.ilike.%$q%'];
      if (_supportsSearchKeywords) {
        orParts.add('search_keywords.ilike.%$q%');
      }
      filtered = filtered.or(orParts.join(','));
    }
    if (safeCategoryIds.isNotEmpty) {
      final ids = safeCategoryIds
          .map<dynamic>((id) => int.tryParse(id) ?? id)
          .toList();
      filtered = filtered.inFilter('category_id', ids);
    } else {
      final cat = (safeCategoryId ?? '').trim();
      if (cat.isNotEmpty && cat != 'any') {
        final parsed = int.tryParse(cat);
        filtered = filtered.eq('category_id', parsed ?? cat);
      }
    }
    final cond = (safeCondition ?? '').trim().toLowerCase();
    if (cond.isNotEmpty && cond != 'any') {
      filtered = filtered.eq('condition', cond);
    }
    if (minPrice != null) {
      filtered = filtered.gte('price', minPrice);
    }
    if (maxPrice != null) {
      filtered = filtered.lte('price', maxPrice);
    }
    if (safeBrand != null && safeBrand.trim().isNotEmpty) {
      filtered = filtered.ilike('brand', '%${safeBrand.trim()}%');
    }
    if (safeSize != null && safeSize.trim().isNotEmpty) {
      filtered = filtered.ilike('size', '%${safeSize.trim()}%');
    }
    if (safeColor != null && safeColor.trim().isNotEmpty) {
      filtered = filtered.ilike('color', '%${safeColor.trim()}%');
    }
    if (safeNearbyWilaya != null && safeNearbyWilaya.trim().isNotEmpty) {
      filtered = filtered.eq('location_wilaya', safeNearbyWilaya.trim());
    }
    if (vehicleYearMin != null) {
      filtered = filtered.gte('vehicle_year', vehicleYearMin);
    }
    if (vehicleYearMax != null) {
      filtered = filtered.lte('vehicle_year', vehicleYearMax);
    }
    if (vehicleMileageMax != null) {
      filtered = filtered.lte('vehicle_mileage_km', vehicleMileageMax);
    }
    if (safeVehicleFuel != null && safeVehicleFuel.trim().isNotEmpty) {
      filtered = filtered.eq('vehicle_fuel', safeVehicleFuel.trim());
    }
    if (safeVehicleTransmission != null &&
        safeVehicleTransmission.trim().isNotEmpty) {
      filtered = filtered.eq(
        'vehicle_transmission',
        safeVehicleTransmission.trim(),
      );
    }
    if (safeVehicleModel != null && safeVehicleModel.trim().isNotEmpty) {
      filtered = filtered.ilike(
        'vehicle_model',
        '%${safeVehicleModel.trim()}%',
      );
    }
    if (safeVehicleBodyType != null && safeVehicleBodyType.trim().isNotEmpty) {
      filtered = filtered.eq('vehicle_body_type', safeVehicleBodyType.trim());
    }

    final ordered = switch (sort) {
      'price_low' => filtered.order('price', ascending: true),
      'price_high' => filtered.order('price', ascending: false),
      _ => filtered.order('created_at', ascending: false),
    };

    List<dynamic> data;
    try {
      data = await RateLimiter.instance.run(
        'products.fetch',
        () => ordered.range(offset, offset + limit - 1),
      );
    } on PostgrestException catch (e) {
      final missingSearchKeywords =
          e.code == '42703' && e.message.contains('search_keywords');
      if (missingSearchKeywords && _supportsSearchKeywords) {
        _supportsSearchKeywords = false;
        return fetchProducts(
          search: search,
          categoryId: categoryId,
          categoryIds: categoryIds,
          condition: condition,
          minPrice: minPrice,
          maxPrice: maxPrice,
          brand: brand,
          size: size,
          color: color,
          nearbyWilaya: nearbyWilaya,
          vehicleYearMin: vehicleYearMin,
          vehicleYearMax: vehicleYearMax,
          vehicleMileageMax: vehicleMileageMax,
          vehicleFuel: vehicleFuel,
          vehicleTransmission: vehicleTransmission,
          vehicleModel: vehicleModel,
          vehicleBodyType: vehicleBodyType,
          sort: sort,
          limit: limit,
          offset: offset,
          excludeOwner: excludeOwner,
        );
      }
      rethrow;
    }
    final items = data
        .map((row) => Product.fromJson(row as Map<String, dynamic>))
        .toList();

    _cache[key] = _ProductCacheEntry(DateTime.now(), items);
    return items;
  }

  Future<void> createProduct({
    required String title,
    required double price,
    String? description,
    String? imageUrl,
    List<String> imageUrls = const [],
    String? categoryId,
    String? categoryName,
    String? condition,
    String? brand,
    String? size,
    String? color,
    String? vehicleModel,
    int? vehicleYear,
    int? vehicleMileageKm,
    String? vehicleFuel,
    String? vehicleTransmission,
    String? vehicleBodyType,
    String? vehicleEngine,
    int? vehiclePowerHp,
    String? locationWilaya,
    String? locationDaira,
    List<String> deliveryOptions = const [],
    bool isNegotiable = true,
    bool shippingFree = false,
    bool exchangeAfterDelivery = false,
    bool insuranceActive = false,
    String? contactPhone,
    double? declaredValue,
    int? weightKg,
    int? heightCm,
    int? widthCm,
    int? lengthCm,
    bool allowStopdesk = true,
    int stockQuantity = 1,
    double? costPrice,
    String moderationStatus = 'approved',
    String? moderationReason,
    List<String>? moderationLabels,
    double? moderationScore,
    List<String> searchTags = const [],
  }) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      throw StateError(
        L10n.trLocale(
          LocaleService.instance.locale.value?.languageCode ?? 'fr',
          'profile.login_required',
        ),
      );
    }
    final locale = LocaleService.instance.locale.value?.languageCode ?? 'fr';
    final safeTitle = InputSanitizer.sanitizeText(title, maxLength: 80);
    if (safeTitle.isEmpty) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_add_title'),
      );
    }
    final safeDescription = InputSanitizer.sanitizeOptionalText(
      description,
      maxLength: 1200,
      allowNewlines: true,
    );
    final safeImageUrl = InputSanitizer.sanitizeUrl(imageUrl);
    final safeImageUrls = InputSanitizer.sanitizeUrlList(
      imageUrls,
      maxItems: 5,
    );
    final safeCategoryId = InputSanitizer.sanitizeOptionalText(
      categoryId,
      maxLength: 20,
    );
    final safeCondition = InputSanitizer.sanitizeOptionalText(
      condition,
      maxLength: 20,
    );
    final safeBrand = InputSanitizer.sanitizeOptionalText(brand, maxLength: 40);
    final safeSize = InputSanitizer.sanitizeOptionalText(size, maxLength: 40);
    final safeColor = InputSanitizer.sanitizeOptionalText(color, maxLength: 40);
    final safeVehicleModel = InputSanitizer.sanitizeOptionalText(
      vehicleModel,
      maxLength: 60,
    );
    final safeVehicleFuel = InputSanitizer.sanitizeOptionalText(
      vehicleFuel,
      maxLength: 20,
    );
    final safeVehicleTransmission = InputSanitizer.sanitizeOptionalText(
      vehicleTransmission,
      maxLength: 20,
    );
    final safeVehicleBodyType = InputSanitizer.sanitizeOptionalText(
      vehicleBodyType,
      maxLength: 20,
    );
    final safeVehicleEngine = InputSanitizer.sanitizeOptionalText(
      vehicleEngine,
      maxLength: 60,
    );
    final safeVehiclePowerHp =
        vehiclePowerHp != null && vehiclePowerHp > 0 && vehiclePowerHp <= 3000
        ? vehiclePowerHp
        : null;
    final safeVehicleYear =
        (vehicleYear != null && vehicleYear > 1900 && vehicleYear < 2100)
        ? vehicleYear
        : null;
    final safeVehicleMileageKm =
        (vehicleMileageKm != null && vehicleMileageKm >= 0)
        ? vehicleMileageKm
        : null;
    final safeContactPhone = _normalizeContactPhone(contactPhone, locale);
    final safeWilaya = InputSanitizer.sanitizeOptionalText(
      locationWilaya,
      maxLength: 60,
    );
    final safeDaira = InputSanitizer.sanitizeOptionalText(
      locationDaira,
      maxLength: 60,
    );
    final imageCount = safeImageUrls.isNotEmpty
        ? safeImageUrls.length
        : (safeImageUrl == null ? 0 : 1);
    if (imageCount < 2) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_min_photo'),
      );
    }
    if ((safeCategoryId ?? '').trim().isEmpty) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_choose_category'),
      );
    }
    if ((safeCondition ?? '').trim().isEmpty) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_missing_info'),
      );
    }
    if ((safeWilaya ?? '').trim().isEmpty) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_invalid_location'),
      );
    }
    final duplicate = await supabase
        .from(SupabaseTables.products)
        .select('id')
        .eq('owner_id', userId)
        .eq('is_archived', false)
        .ilike('title', safeTitle)
        .eq('price', price)
        .limit(1)
        .maybeSingle();
    if (duplicate != null) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_duplicate'),
      );
    }
    final safeCostPrice = costPrice;
    if (safeCostPrice != null && safeCostPrice < 0) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_invalid_cost'),
      );
    }
    if (stockQuantity < 0) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_invalid_stock'),
      );
    }
    final safeDelivery = deliveryOptions
        .map((opt) => InputSanitizer.sanitizeText(opt, maxLength: 20))
        .where((opt) => opt.isNotEmpty)
        .toList();
    final safeDeclaredValue = declaredValue;
    final safeWeight = weightKg;
    final safeHeight = heightCm;
    final safeWidth = widthCm;
    final safeLength = lengthCm;
    final safeAllowStopdesk = allowStopdesk;
    final safeModerationStatus = InputSanitizer.sanitizeText(
      moderationStatus,
      maxLength: 20,
    );
    final safeModerationReason = InputSanitizer.sanitizeOptionalText(
      moderationReason,
      maxLength: 300,
    );
    final safeModerationLabels = (moderationLabels ?? const [])
        .map((e) => InputSanitizer.sanitizeText(e, maxLength: 60))
        .where((e) => e.isNotEmpty)
        .toList();
    final safeSearchTags = searchTags
        .map((e) => InputSanitizer.sanitizeText(e, maxLength: 24))
        .map((e) => e.toLowerCase())
        .map((e) => e.replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF_-]'), ''))
        .where((e) => e.length >= 2)
        .toSet()
        .take(8)
        .toList();
    final safeSearchKeywords = safeSearchTags.isEmpty
        ? null
        : safeSearchTags.join(' ');

    final payload = <String, dynamic>{
      'title': safeTitle,
      'price': price,
      'description': safeDescription,
      'image_url': safeImageUrl,
      'image_urls': safeImageUrls,
      'category_id': safeCategoryId != null
          ? int.tryParse(safeCategoryId) ?? safeCategoryId
          : null,
      'condition': safeCondition,
      'brand': safeBrand,
      'size': safeSize,
      'color': safeColor,
      'vehicle_model': safeVehicleModel,
      'vehicle_year': safeVehicleYear,
      'vehicle_mileage_km': safeVehicleMileageKm,
      'vehicle_fuel': safeVehicleFuel,
      'vehicle_transmission': safeVehicleTransmission,
      'vehicle_body_type': safeVehicleBodyType,
      'vehicle_engine': safeVehicleEngine,
      'vehicle_power_hp': safeVehiclePowerHp,
      'location_wilaya': safeWilaya,
      'location_daira': safeDaira,
      'delivery_options': safeDelivery,
      'is_negotiable': isNegotiable,
      'shipping_free': shippingFree,
      'exchange_after_delivery': exchangeAfterDelivery,
      'insurance_active': insuranceActive,
      'contact_phone': safeContactPhone,
      'declared_value': safeDeclaredValue,
      'weight_kg': safeWeight,
      'height_cm': safeHeight,
      'width_cm': safeWidth,
      'length_cm': safeLength,
      'allow_stopdesk': safeAllowStopdesk,
      'owner_id': userId,
      'stock_quantity': stockQuantity,
      'cost_price': safeCostPrice,
      'moderation_status': safeModerationStatus,
      if (safeModerationReason != null)
        'moderation_reason': safeModerationReason,
      if (safeModerationLabels.isNotEmpty)
        'moderation_labels': safeModerationLabels,
      if (moderationScore != null) 'moderation_score': moderationScore,
      if (safeSearchTags.isNotEmpty) 'search_tags': safeSearchTags,
      if (safeSearchKeywords != null) 'search_keywords': safeSearchKeywords,
      'moderation_updated_at': DateTime.now().toIso8601String(),
    };

    await _insertProductWithSchemaFallback(payload);
  }

  Future<void> _insertProductWithSchemaFallback(
    Map<String, dynamic> payload,
  ) async {
    final mutable = Map<String, dynamic>.from(payload);
    while (true) {
      try {
        await RateLimiter.instance.run(
          'products.insert',
          () => supabase.from(SupabaseTables.products).insert(mutable),
        );
        return;
      } on PostgrestException catch (e) {
        if (e.code != '42703') rethrow;
        final missing = _extractMissingColumn(e.message);
        if (missing == null || !mutable.containsKey(missing)) rethrow;
        mutable.remove(missing);
      }
    }
  }

  String? _extractMissingColumn(String message) {
    final match = RegExp(r'column \"([^\"]+)\"').firstMatch(message);
    return match?.group(1);
  }

  Future<void> updateProduct({
    required String id,
    String? title,
    double? price,
    String? description,
    String? imageUrl,
    List<String>? imageUrls,
    String? categoryId,
    String? categoryName,
    String? condition,
    String? brand,
    String? size,
    String? color,
    String? vehicleModel,
    int? vehicleYear,
    int? vehicleMileageKm,
    String? vehicleFuel,
    String? vehicleTransmission,
    String? vehicleBodyType,
    String? vehicleEngine,
    int? vehiclePowerHp,
    bool updateVehicleDetails = false,
    bool isVehicleListing = false,
    String? locationWilaya,
    String? locationDaira,
    List<String>? deliveryOptions,
    bool? isNegotiable,
    bool? shippingFree,
    bool? exchangeAfterDelivery,
    bool? insuranceActive,
    String? contactPhone,
    bool updateContactPhone = false,
    double? declaredValue,
    int? weightKg,
    int? heightCm,
    int? widthCm,
    int? lengthCm,
    bool? allowStopdesk,
    int? stockQuantity,
    double? costPrice,
    bool? isArchived,
  }) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      throw StateError(
        L10n.trLocale(
          LocaleService.instance.locale.value?.languageCode ?? 'fr',
          'profile.login_required',
        ),
      );
    }
    final locale = LocaleService.instance.locale.value?.languageCode ?? 'fr';
    final safeId = InputSanitizer.sanitizeId(id, maxLength: 64);
    final payload = <String, dynamic>{};
    final safeTitle = InputSanitizer.sanitizeOptionalText(title, maxLength: 80);
    final safeDesc = InputSanitizer.sanitizeOptionalText(
      description,
      maxLength: 1200,
      allowNewlines: true,
    );
    final safeImageUrl = InputSanitizer.sanitizeUrl(imageUrl);
    final safeCategoryId = InputSanitizer.sanitizeOptionalText(
      categoryId,
      maxLength: 20,
    );
    final safeCondition = InputSanitizer.sanitizeOptionalText(
      condition,
      maxLength: 20,
    );
    final safeBrand = InputSanitizer.sanitizeOptionalText(brand, maxLength: 40);
    final safeSize = InputSanitizer.sanitizeOptionalText(size, maxLength: 40);
    final safeColor = InputSanitizer.sanitizeOptionalText(color, maxLength: 40);
    final safeVehiclePowerHp =
        vehiclePowerHp != null && vehiclePowerHp > 0 && vehiclePowerHp <= 3000
        ? vehiclePowerHp
        : null;
    final safeVehicleYear =
        vehicleYear != null && vehicleYear > 1900 && vehicleYear < 2100
        ? vehicleYear
        : null;
    final safeVehicleMileageKm =
        vehicleMileageKm != null && vehicleMileageKm >= 0
        ? vehicleMileageKm
        : null;
    final safeVehicleModel = InputSanitizer.sanitizeOptionalText(
      vehicleModel,
      maxLength: 60,
    );
    final safeVehicleFuel = InputSanitizer.sanitizeOptionalText(
      vehicleFuel,
      maxLength: 20,
    );
    final safeVehicleTransmission = InputSanitizer.sanitizeOptionalText(
      vehicleTransmission,
      maxLength: 20,
    );
    final safeVehicleBodyType = InputSanitizer.sanitizeOptionalText(
      vehicleBodyType,
      maxLength: 20,
    );
    final safeVehicleEngine = InputSanitizer.sanitizeOptionalText(
      vehicleEngine,
      maxLength: 60,
    );
    final safeContactPhone = _normalizeContactPhone(contactPhone, locale);
    final safeWilaya = InputSanitizer.sanitizeOptionalText(
      locationWilaya,
      maxLength: 60,
    );
    final safeDaira = InputSanitizer.sanitizeOptionalText(
      locationDaira,
      maxLength: 60,
    );
    if (stockQuantity != null && stockQuantity < 0) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_invalid_stock'),
      );
    }
    if (costPrice != null && costPrice < 0) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_invalid_cost'),
      );
    }
    if (updateVehicleDetails && safeVehicleModel == null) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_vehicle_required'),
      );
    }
    if (safeTitle != null) payload['title'] = safeTitle;
    if (price != null) payload['price'] = price;
    if (safeDesc != null) payload['description'] = safeDesc;
    if (safeImageUrl != null) payload['image_url'] = safeImageUrl;
    if (imageUrls != null) {
      payload['image_urls'] = InputSanitizer.sanitizeUrlList(
        imageUrls,
        maxItems: 5,
      );
    }
    if (safeCategoryId != null) {
      payload['category_id'] = int.tryParse(safeCategoryId) ?? safeCategoryId;
    }
    if (safeCondition != null) payload['condition'] = safeCondition;
    if (safeBrand != null) payload['brand'] = safeBrand;
    if (safeSize != null) payload['size'] = safeSize;
    if (safeColor != null) payload['color'] = safeColor;
    if (updateVehicleDetails) {
      payload['vehicle_model'] = safeVehicleModel;
      payload['vehicle_year'] = safeVehicleYear;
      payload['vehicle_mileage_km'] = safeVehicleMileageKm;
      payload['vehicle_fuel'] = safeVehicleFuel;
      payload['vehicle_transmission'] = safeVehicleTransmission;
      payload['vehicle_body_type'] = safeVehicleBodyType;
      payload['vehicle_engine'] = safeVehicleEngine;
      payload['vehicle_power_hp'] = safeVehiclePowerHp;
    }
    if (safeWilaya != null) payload['location_wilaya'] = safeWilaya;
    if (safeDaira != null) payload['location_daira'] = safeDaira;
    if (deliveryOptions != null) {
      payload['delivery_options'] = deliveryOptions
          .map((opt) => InputSanitizer.sanitizeText(opt, maxLength: 20))
          .where((opt) => opt.isNotEmpty)
          .toList();
    }
    if (isNegotiable != null) payload['is_negotiable'] = isNegotiable;
    if (shippingFree != null) payload['shipping_free'] = shippingFree;
    if (exchangeAfterDelivery != null) {
      payload['exchange_after_delivery'] = exchangeAfterDelivery;
    }
    if (insuranceActive != null) payload['insurance_active'] = insuranceActive;
    if (updateContactPhone) {
      payload['contact_phone'] = isVehicleListing ? safeContactPhone : null;
    }
    if (declaredValue != null) payload['declared_value'] = declaredValue;
    if (weightKg != null) payload['weight_kg'] = weightKg;
    if (heightCm != null) payload['height_cm'] = heightCm;
    if (widthCm != null) payload['width_cm'] = widthCm;
    if (lengthCm != null) payload['length_cm'] = lengthCm;
    if (allowStopdesk != null) {
      payload['allow_stopdesk'] = allowStopdesk;
    }
    if (stockQuantity != null) payload['stock_quantity'] = stockQuantity;
    if (costPrice != null) payload['cost_price'] = costPrice;
    if (isArchived != null) payload['is_archived'] = isArchived;
    if (isVehicleListing) {
      payload.addAll({
        // Jamais vide : une liste vide autorise le paiement a la livraison.
        'delivery_options': const <String>['pickup'],
        'shipping_free': false,
        'exchange_after_delivery': false,
        'insurance_active': false,
        'allow_stopdesk': false,
        'declared_value': null,
        'weight_kg': null,
        'height_cm': null,
        'width_cm': null,
        'length_cm': null,
      });
    }
    if (payload.isEmpty) return;
    await _updateProductWithSchemaFallback(payload, safeId, userId);
  }

  Future<void> _updateProductWithSchemaFallback(
    Map<String, dynamic> payload,
    String id,
    String ownerId,
  ) async {
    final mutable = Map<String, dynamic>.from(payload);
    while (true) {
      try {
        await RateLimiter.instance.run(
          'products.update',
          () => supabase
              .from(SupabaseTables.products)
              .update(mutable)
              .eq('id', id)
              .eq('owner_id', ownerId),
        );
        return;
      } on PostgrestException catch (e) {
        if (e.code != '42703') rethrow;
        final missing = _extractMissingColumn(e.message);
        if (missing == null || !mutable.containsKey(missing)) rethrow;
        mutable.remove(missing);
        if (mutable.isEmpty) return;
      }
    }
  }

  String? _normalizeContactPhone(String? value, String locale) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return null;
    final normalized = PhoneFormatter.normalizeDzMobileE164(raw);
    if (normalized.isEmpty) {
      throw FormatException(
        L10n.trLocale(locale, 'listing.add.error_contact_phone'),
      );
    }
    return normalized;
  }

  Future<void> deleteProduct(dynamic id) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('User must be signed in to delete products.');
    }
    final safeId = InputSanitizer.sanitizeId(id.toString(), maxLength: 64);
    final dynamic productId = id is int ? id : int.tryParse(safeId) ?? safeId;
    await RateLimiter.instance.run(
      'products.delete',
      () => supabase
          .from(SupabaseTables.products)
          .delete()
          .eq('id', productId)
          .eq('owner_id', userId),
    );
  }
}

class _ProductCacheEntry {
  const _ProductCacheEntry(this.timestamp, this.items);
  final DateTime timestamp;
  final List<Product> items;
}
