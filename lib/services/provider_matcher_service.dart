import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'location_service.dart';
import 'voice_ai_service.dart';

enum ProviderMatchStatus {
  matchedWithinBudget,
  budgetMismatch,
  noProviderFound,
}

class MatchedProviderCandidate {
  final String providerId;
  final Map<String, dynamic> data;
  final String name;
  final String matchedCategory;
  final double startingPrice;
  final double rating;
  final double distanceMeters;
  final bool isVerified;

  const MatchedProviderCandidate({
    required this.providerId,
    required this.data,
    required this.name,
    required this.matchedCategory,
    required this.startingPrice,
    required this.rating,
    required this.distanceMeters,
    required this.isVerified,
  });
}

class ProviderMatchResult {
  final ProviderMatchStatus status;
  final MatchedProviderCandidate? bestProvider;
  final LatLng resolvedLocation;
  final String resolvedAddress;
  final String resolvedCity;
  final String resolvedArea;
  final double customerBudget;
  final int totalMatchingCategory;

  const ProviderMatchResult({
    required this.status,
    required this.bestProvider,
    required this.resolvedLocation,
    required this.resolvedAddress,
    required this.resolvedCity,
    required this.resolvedArea,
    required this.customerBudget,
    required this.totalMatchingCategory,
  });
}

/// Resolves customer location (GPS or Nominatim geocoding) and finds the best
/// nearby matching provider from Firestore, detecting budget mismatches.
class ProviderMatcherService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final LocationService _locationService = LocationService();

  /// Fetches live active service categories from Firestore so the AI can map speech accurately.
  Future<List<String>> fetchAvailableCategories() async {
    final result = <String>{};
    try {
      final catSnap = await _firestore.collection('categories').get();
      for (final doc in catSnap.docs) {
        final data = doc.data();
        if (data['isActive'] != false) {
          final name = (data['name'] ?? '').toString().trim();
          if (name.isNotEmpty) result.add(name);
        }
      }
    } catch (_) {}

    // Also include any category present directly on provider documents
    try {
      final provSnap = await _firestore.collection('providers').get();
      for (final doc in provSnap.docs) {
        final data = doc.data();
        if (data['isBlocked'] == true) continue;
        final cats = data['categories'];
        if (cats is List) {
          for (final c in cats) {
            final s = c.toString().trim();
            if (s.isNotEmpty) result.add(s);
          }
        }
        final single = (data['category'] ?? '').toString().trim();
        if (single.isNotEmpty) result.add(single);
      }
    } catch (_) {}

    return result.toList()..sort();
  }

  /// Resolves the draft location and matches the closest suitable provider.
  Future<ProviderMatchResult> findBestProvider(VoiceBookingDraft draft) async {
    final resolved = await _resolveLocation(draft);
    final budget = draft.budget ?? 0.0;
    final targetCat = (draft.category ?? '').trim().toLowerCase();

    final snapshot = await _firestore.collection('providers').get();
    final candidates = <MatchedProviderCandidate>[];

    for (final doc in snapshot.docs) {
      final data = Map<String, dynamic>.from(doc.data());
      data['id'] = doc.id;

      // Skip blocked providers
      if (data['isBlocked'] == true) continue;

      final matchedCat = _findMatchingCategory(data, targetCat);
      if (matchedCat == null) continue;

      final price = (data['startingPrice'] ?? 0.0).toDouble();
      final effectivePrice = price > 0 ? price : 500.0;
      final rating = (data['rating'] ?? 4.5).toDouble();
      final isVerified = data['isVerified'] == true;
      final providerPos = _providerCoordinates(data, doc.id, resolved.point, resolved.area);
      final dist = _locationService.distanceMeters(resolved.point, providerPos);

      candidates.add(
        MatchedProviderCandidate(
          providerId: doc.id,
          data: data,
          name: (data['name'] ?? 'Service Provider').toString(),
          matchedCategory: matchedCat,
          startingPrice: effectivePrice,
          rating: rating,
          distanceMeters: dist,
          isVerified: isVerified,
        ),
      );
    }

    if (candidates.isEmpty) {
      return ProviderMatchResult(
        status: ProviderMatchStatus.noProviderFound,
        bestProvider: null,
        resolvedLocation: resolved.point,
        resolvedAddress: resolved.address,
        resolvedCity: resolved.city,
        resolvedArea: resolved.area,
        customerBudget: budget,
        totalMatchingCategory: 0,
      );
    }

    // Split into within-budget vs over-budget
    final withinBudget = candidates.where((c) => c.startingPrice <= budget).toList();

    if (withinBudget.isNotEmpty) {
      withinBudget.sort(_compareBestNearby);
      return ProviderMatchResult(
        status: ProviderMatchStatus.matchedWithinBudget,
        bestProvider: withinBudget.first,
        resolvedLocation: resolved.point,
        resolvedAddress: resolved.address,
        resolvedCity: resolved.city,
        resolvedArea: resolved.area,
        customerBudget: budget,
        totalMatchingCategory: candidates.length,
      );
    }

    // Budget mismatch: nearby provider(s) exist, but all exceed the customer's stated budget.
    // Pick the closest affordable one (lowest price first, then nearest distance).
    candidates.sort((a, b) {
      final priceCmp = a.startingPrice.compareTo(b.startingPrice);
      if (priceCmp != 0) return priceCmp;
      return a.distanceMeters.compareTo(b.distanceMeters);
    });

    return ProviderMatchResult(
      status: ProviderMatchStatus.budgetMismatch,
      bestProvider: candidates.first,
      resolvedLocation: resolved.point,
      resolvedAddress: resolved.address,
      resolvedCity: resolved.city,
      resolvedArea: resolved.area,
      customerBudget: budget,
      totalMatchingCategory: candidates.length,
    );
  }

  /// Prefers closer distance first, then verified status, then higher rating, then lower price.
  int _compareBestNearby(MatchedProviderCandidate a, MatchedProviderCandidate b) {
    // Group within ~500m bands so a verified/higher-rated provider right next door wins
    final distBandA = (a.distanceMeters / 500).floor();
    final distBandB = (b.distanceMeters / 500).floor();
    if (distBandA != distBandB) return distBandA.compareTo(distBandB);
    if (a.isVerified != b.isVerified) return a.isVerified ? -1 : 1;
    final ratingCmp = b.rating.compareTo(a.rating);
    if (ratingCmp != 0) return ratingCmp;
    return a.startingPrice.compareTo(b.startingPrice);
  }

  String? _findMatchingCategory(Map<String, dynamic> data, String targetLower) {
    if (targetLower.isEmpty) return null;

    final list = <String>[];
    final cats = data['categories'];
    if (cats is List) {
      for (final c in cats) {
        final s = c.toString().trim();
        if (s.isNotEmpty) list.add(s);
      }
    }
    final single = (data['category'] ?? '').toString().trim();
    if (single.isNotEmpty && !list.contains(single)) list.add(single);

    final targetTokens = targetLower.split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();

    for (final cat in list) {
      final lower = cat.toLowerCase();
      if (lower == targetLower || lower.contains(targetLower) || targetLower.contains(lower)) {
        return cat;
      }
      // Token match (e.g., "AC Repair" vs "AC Servicing")
      if (targetTokens.isNotEmpty && targetTokens.any((t) => lower.contains(t))) {
        return cat;
      }
    }
    return null;
  }

  LatLng _providerCoordinates(
    Map<String, dynamic> data,
    String id,
    LatLng customerPos,
    String customerArea,
  ) {
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    if (lat != null && lng != null && lat != 0.0 && lng != 0.0) {
      return LatLng(lat, lng);
    }

    // If provider's saved area matches customer's spoken area, place closer (~0.4–1.0 km)
    final provArea = (data['area'] ?? '').toString().toLowerCase();
    final sameArea =
        customerArea.isNotEmpty && provArea.isNotEmpty && provArea.contains(customerArea.toLowerCase());

    final hash = id.hashCode.abs();
    final angle = (hash % 360) * (math.pi / 180.0);
    final distanceDeg = sameArea
        ? 0.003 + ((hash % 6) * 0.001)
        : 0.008 + ((hash % 17) * 0.001);

    return LatLng(
      customerPos.latitude + (distanceDeg * math.cos(angle)),
      customerPos.longitude + (distanceDeg * math.sin(angle)),
    );
  }

  Future<_ResolvedLocation> _resolveLocation(VoiceBookingDraft draft) async {
    if (draft.useCurrentLocation) {
      final res = await _locationService.getCurrentLocation();
      if (res.ok && res.position != null) {
        final rev = await _reverseGeocode(res.position!);
        return _ResolvedLocation(
          point: res.position!,
          address: rev?.address ?? 'Current GPS Location',
          city: rev?.city ?? draft.city ?? 'Dhaka',
          area: rev?.area ?? draft.area ?? 'Current Area',
        );
      }
      return _ResolvedLocation(
        point: LocationService.dhaka,
        address: draft.locationText ?? 'Dhaka (Default Location)',
        city: draft.city ?? 'Dhaka',
        area: draft.area ?? 'Dhaka',
      );
    }

    final spoken = draft.locationText?.trim() ?? '';
    if (spoken.isNotEmpty) {
      final geocoded = await _forwardGeocode(spoken);
      if (geocoded != null) {
        return _ResolvedLocation(
          point: geocoded,
          address: spoken,
          city: draft.city ?? 'Dhaka',
          area: draft.area ?? spoken.split(',').first.trim(),
        );
      }
    }

    return _ResolvedLocation(
      point: LocationService.dhaka,
      address: spoken.isNotEmpty ? spoken : 'Dhaka',
      city: draft.city ?? 'Dhaka',
      area: draft.area ?? (spoken.isNotEmpty ? spoken : 'Dhaka'),
    );
  }

  /// Free OpenStreetMap Nominatim forward geocoding scoped to Bangladesh.
  Future<LatLng?> _forwardGeocode(String query) async {
    try {
      final q = query.toLowerCase().contains('bangladesh') ? query : '$query, Bangladesh';
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': q,
        'format': 'json',
        'limit': '1',
        'countrycodes': 'bd',
      });
      final resp = await http
          .get(uri, headers: {'User-Agent': LocationService.tileUserAgent})
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final list = jsonDecode(resp.body) as List<dynamic>;
      if (list.isEmpty) return null;
      final lat = double.tryParse(list.first['lat'].toString());
      final lon = double.tryParse(list.first['lon'].toString());
      if (lat == null || lon == null) return null;
      return LatLng(lat, lon);
    } catch (_) {
      return null;
    }
  }

  /// Free OpenStreetMap Nominatim reverse geocoding for GPS coordinates.
  Future<({String address, String city, String area})?> _reverseGeocode(LatLng pos) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': pos.latitude.toString(),
        'lon': pos.longitude.toString(),
        'format': 'json',
        'accept-language': 'en',
      });
      final resp = await http
          .get(uri, headers: {'User-Agent': LocationService.tileUserAgent})
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final addr = (data['address'] as Map<String, dynamic>?) ?? {};
      final area = (addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['quarter'] ??
              addr['road'] ??
              'Dhaka')
          .toString();
      final city = (addr['city'] ?? addr['town'] ?? addr['state_district'] ?? 'Dhaka').toString();
      final road = (addr['road'] ?? '').toString();
      final display = [road, area, city].where((s) => s.isNotEmpty).toSet().join(', ');
      return (address: display.isNotEmpty ? display : 'Current GPS Location', city: city, area: area);
    } catch (_) {
      return null;
    }
  }
}

class _ResolvedLocation {
  final LatLng point;
  final String address;
  final String city;
  final String area;
  const _ResolvedLocation({
    required this.point,
    required this.address,
    required this.city,
    required this.area,
  });
}
