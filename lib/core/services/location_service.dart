import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocationService {
  /// Cached position from the last successful GPS fetch. Used so repeated
  /// distance calculations across screens don't each trigger a new GPS
  /// acquire — the position is only re-requested on explicit refresh or
  /// when the cache is older than [_cacheTtl].
  static Position? _cachedPosition;
  static DateTime? _cachedAt;
  static const Duration _cacheTtl = Duration(minutes: 10);

  /// Fast, cached read for synchronous callers (like widget builders) who
  /// can't await a GPS fix. Returns null until [getCurrentPosition] is
  /// invoked at least once, after which it returns the last good fix.
  static Position? get cachedPosition => _cachedPosition;

  /// Great-circle distance in kilometres between two lat/lng pairs using
  /// the Haversine formula. Returns 0.0 if any coordinate is missing
  /// (so callers can safely hide "0.0 km" badges in the UI).
  static double haversineKm({
    required double? lat1,
    required double? lng1,
    required double? lat2,
    required double? lng2,
  }) {
    if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
      return 0.0;
    }
    const earthRadiusKm = 6371.0088;
    final dLat = _deg2rad(lat2 - lat1);
    final dLng = _deg2rad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _deg2rad(double deg) => deg * (math.pi / 180.0);

  static Future<Position?> getCurrentPosition({bool forceRefresh = false}) async {
    // Serve the cache whenever possible so we're not punishing every
    // distance calculation with a fresh GPS lock.
    if (!forceRefresh &&
        _cachedPosition != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < _cacheTtl) {
      return _cachedPosition;
    }

    final fresh = await _acquirePosition();
    if (fresh != null) {
      _cachedPosition = fresh;
      _cachedAt = DateTime.now();
    }
    return fresh;
  }

  static Future<Position?> _acquirePosition() async {
    try {
      bool serviceEnabled;
      LocationPermission permission;

      // Check if location services are enabled.
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Location services are disabled.');
        return null;
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        final prefs = await SharedPreferences.getInstance();
        final alreadyRequested = prefs.getBool('location_permission_requested') ?? false;
        
        if (!alreadyRequested) {
          await prefs.setBool('location_permission_requested', true);
          permission = await Geolocator.requestPermission();
          if (permission == LocationPermission.denied) {
            debugPrint('Location permissions are denied');
            return null;
          }
        } else {
          debugPrint('Location permission already requested once and denied. Skipping prompt.');
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Location permissions are permanently denied, we cannot request permissions.');
        return null;
      }

      // When we reach here, permissions are granted and we can
      // continue accessing the position of the device.
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 100,
        ),
      );
    } catch (e) {
      debugPrint('Error getting location: $e');
      return null;
    }
  }
}
