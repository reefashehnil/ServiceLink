import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum LocationIssue { none, serviceDisabled, denied, deniedForever, failed }

class LocationResult {
  final LatLng? position;
  final LocationIssue issue;
  const LocationResult(this.position, this.issue);
  bool get ok => position != null;
}

/// GPS access + saving / reading provider coordinates.
class LocationService {
  /// Default map centre when nothing else is known (Dhaka).
  static const LatLng dhaka = LatLng(23.8103, 90.4125);

  /// IMPORTANT: set this to your Android applicationId / iOS bundle id.
  /// OpenStreetMap requires tile requests to identify the app.
  static const String tileUserAgent = 'com.example.servicelink';

  /// Map label language shared by every map screen (true = English, false = Bangla).
  static bool mapEnglish = true;

  /// Real map tiles.
  /// - English: Esri World Street Map (English place names).
  /// - Bangla: standard OpenStreetMap style (prints local Bangla names).
  /// If the English tiles ever fail to load, OpenStreetMap tiles are used instead.
  static TileLayer tileLayer({bool? english}) {
    final en = english ?? mapEnglish;
    return TileLayer(
      key: ValueKey(en ? 'tiles-en' : 'tiles-bn'),
      urlTemplate: en
          ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}'
          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      fallbackUrl: en ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png' : null,
      userAgentPackageName: tileUserAgent,
      maxNativeZoom: en ? 18 : 19,
    );
  }

  /// Attribution text required by the tile providers.
  static String attribution({bool? english}) => (english ?? mapEnglish)
      ? '© Esri, © OpenStreetMap contributors'
      : '© OpenStreetMap contributors';

  /// Asks for permission if needed and returns the phone's current position.
  Future<LocationResult> getCurrentLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return const LocationResult(null, LocationIssue.serviceDisabled);

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const LocationResult(null, LocationIssue.denied);
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(null, LocationIssue.deniedForever);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LocationResult(LatLng(pos.latitude, pos.longitude), LocationIssue.none);
    } catch (_) {
      return const LocationResult(null, LocationIssue.failed);
    }
  }

  /// Opens the right system settings page for a location problem.
  Future<void> openSettingsFor(LocationIssue issue) async {
    if (issue == LocationIssue.serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  static String messageFor(LocationIssue issue) {
    switch (issue) {
      case LocationIssue.serviceDisabled:
        return 'Location is turned off. Turn on GPS to use your current position.';
      case LocationIssue.denied:
        return 'Location permission was denied.';
      case LocationIssue.deniedForever:
        return 'Location permission is blocked. Enable it in app settings.';
      case LocationIssue.failed:
        return 'Could not get your location. Please try again.';
      case LocationIssue.none:
        return '';
    }
  }

  double distanceMeters(LatLng a, LatLng b) =>
      Geolocator.distanceBetween(a.latitude, a.longitude, b.latitude, b.longitude);

  static String formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  // ---------------- provider coordinates in Firestore ('lat', 'lng') ----------------

  Future<void> updateProviderLocation(String providerId, LatLng point) async {
    await FirebaseFirestore.instance.collection('providers').doc(providerId).update({
      'lat': point.latitude,
      'lng': point.longitude,
    });
  }

  Future<LatLng?> getProviderLocation(String providerId) async {
    final doc = await FirebaseFirestore.instance.collection('providers').doc(providerId).get();
    final data = doc.data();
    if (data == null) return null;
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }
}