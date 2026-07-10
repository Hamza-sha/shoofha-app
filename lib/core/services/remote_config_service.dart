import 'package:flutter/foundation.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

/// Remote Config service for dynamic app parameters.
///
/// Parameters:
///   explore_radius_km: search radius for nearby stores
///   featured_stores_enabled: show featured stores section
///   merchant_trial_days: free trial period for new merchants
///   share_message_template: customizable share text
///   show_distance_first: sort by distance or relevance
///   max_products_per_page: pagination limit
///   maintenance_mode: kill switch for maintenance
///   min_app_version: force update threshold
///   promo_banner_text: promotional banner text
///   promo_banner_enabled: show/hide promo banner
class RemoteConfigService {
  static final FirebaseRemoteConfig _config = FirebaseRemoteConfig.instance;

  /// Initialize Remote Config with defaults and fetch
  static Future<void> initialize() async {
    await _config.setConfigSettings(RemoteConfigSettings(
      fetchTimeout: const Duration(minutes: 1),
      minimumFetchInterval: kDebugMode
          ? const Duration(minutes: 5)
          : const Duration(hours: 12),
    ));

    await _config.setDefaults(_defaults);

    try {
      await _config.fetchAndActivate();
    } catch (e) {
      debugPrint('Remote Config fetch error: $e');
    }

    // Listen for real-time updates
    _config.onConfigUpdated.listen((event) async {
      await _config.activate();
      debugPrint('Remote Config updated: ${event.updatedKeys}');
    });
  }

  // ── Default Values ──

  static const Map<String, dynamic> _defaults = {
    'explore_radius_km': 25,
    'featured_stores_enabled': true,
    'merchant_trial_days': 30,
    'share_message_template': 'شوف هالمنتج على شوفها! {url}',
    'show_distance_first': true,
    'max_products_per_page': 20,
    'maintenance_mode': false,
    'min_app_version': '1.0.0',
    'promo_banner_text': '',
    'promo_banner_enabled': false,
    'checkout_cod_enabled': true,
    'checkout_stripe_enabled': true,
    'max_reel_duration_sec': 60,
    'explore_categories_count': 8,
  };

  // ── Explore Settings ──

  static int get exploreRadiusKm => _config.getInt('explore_radius_km');

  static bool get featuredStoresEnabled =>
      _config.getBool('featured_stores_enabled');

  static bool get showDistanceFirst => _config.getBool('show_distance_first');

  static int get maxProductsPerPage => _config.getInt('max_products_per_page');

  static int get exploreCategoriesCount =>
      _config.getInt('explore_categories_count');

  // ── Merchant Settings ──

  static int get merchantTrialDays => _config.getInt('merchant_trial_days');

  // ── Share Settings ──

  static String get shareMessageTemplate =>
      _config.getString('share_message_template');

  // ── Maintenance & Updates ──

  static bool get maintenanceMode => _config.getBool('maintenance_mode');

  static String get minAppVersion => _config.getString('min_app_version');

  // ── Promo Banner ──

  static bool get promoBannerEnabled =>
      _config.getBool('promo_banner_enabled');

  static String get promoBannerText => _config.getString('promo_banner_text');

  // ── Checkout Settings ──

  static bool get codEnabled => _config.getBool('checkout_cod_enabled');

  static bool get stripeEnabled => _config.getBool('checkout_stripe_enabled');

  // ── Reel Settings ──

  static int get maxReelDurationSec => _config.getInt('max_reel_duration_sec');

  // ── Generic Access ──

  static String getString(String key) => _config.getString(key);
  static int getInt(String key) => _config.getInt(key);
  static bool getBool(String key) => _config.getBool(key);
  static double getDouble(String key) => _config.getDouble(key);
}
