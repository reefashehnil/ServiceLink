import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/location_service.dart';
import '../../widgets/map_pin.dart';
import 'book_service_screen.dart';

enum MapFilter { all, openNow, under600 }

class NearbyProvidersMapScreen extends StatefulWidget {
  const NearbyProvidersMapScreen({super.key});

  @override
  State<NearbyProvidersMapScreen> createState() => _NearbyProvidersMapScreenState();
}

class _NearbyProvidersMapScreenState extends State<NearbyProvidersMapScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final LocationService _locationService = LocationService();

  MapFilter _currentFilter = MapFilter.all;
  LatLng _userPosition = LocationService.dhaka;
  bool _hasUserLocation = false;
  bool _isLoadingLocation = false;
  LocationIssue _locationIssue = LocationIssue.none;
  bool _awaitingSettings = false; // user was sent to system settings
  bool _showTags = true; // name + category tags are hidden when zoomed far out

  Map<String, dynamic>? _selectedProvider;

  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  late final AnimationController _cardAnimController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetchUserLocation(animateCamera: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    _cardAnimController.dispose();
    super.dispose();
  }

  /// When the user comes back from the system settings page, try again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingSettings) {
      _awaitingSettings = false;
      _fetchUserLocation(animateCamera: true);
    }
  }

  Future<void> _fetchUserLocation({bool animateCamera = false, bool promptOnFail = false}) async {
    if (_isLoadingLocation) return;
    setState(() => _isLoadingLocation = true);

    final res = await _locationService.getCurrentLocation();
    if (!mounted) return;

    setState(() {
      _isLoadingLocation = false;
      _locationIssue = res.issue;
    });

    if (res.ok && res.position != null) {
      setState(() {
        _userPosition = res.position!;
        _hasUserLocation = true;
      });
      if (animateCamera) {
        _mapController.move(_userPosition, 14.5);
      }
    } else if (promptOnFail) {
      // Like Google Maps: tell the user why nothing happened and how to fix it
      _showLocationPrompt(res.issue);
    }
  }

  void _showLocationPrompt(LocationIssue issue) {
    final gpsOff = issue == LocationIssue.serviceDisabled;
    final blocked = issue == LocationIssue.deniedForever;
    final denied = issue == LocationIssue.denied;

    final title = gpsOff
        ? 'Turn on location'
        : blocked
        ? 'Location permission needed'
        : denied
        ? 'Allow location access'
        : "Couldn't get your location";
    final message = gpsOff
        ? 'To show where you are on the map, turn on your phone\'s location (GPS).'
        : blocked
        ? 'Location access is blocked for ServiceLink. Open settings and allow location.'
        : denied
        ? 'ServiceLink needs location permission to show where you are on the map.'
        : 'Please make sure location is on and try again.';
    final actionLabel = gpsOff
        ? 'Turn on'
        : blocked
        ? 'Open settings'
        : denied
        ? 'Allow'
        : 'Try again';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.location_off_rounded, color: AppColors.primary, size: 30),
        ),
        title: Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (gpsOff || blocked) {
                _awaitingSettings = true;
                _locationService.openSettingsFor(issue);
              } else {
                _fetchUserLocation(animateCamera: true, promptOnFail: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }

  /// Calculates a deterministic simulated location around Dhaka/user position
  /// if provider document does not yet have 'lat' and 'lng' saved.
  LatLng _getProviderLatLng(Map<String, dynamic> data, String id, int index) {
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    if (lat != null && lng != null && lat != 0.0 && lng != 0.0) {
      return LatLng(lat, lng);
    }

    // Deterministic offset based on ID hash so pins stay fixed on each reload
    final hash = id.hashCode.abs();
    final angle = (hash % 360) * (math.pi / 180.0);
    // 0.008 to 0.025 degrees (~0.9km to 2.8km)
    final distance = 0.008 + ((hash % 17) * 0.001);

    return LatLng(
      _userPosition.latitude + (distance * math.cos(angle)),
      _userPosition.longitude + (distance * math.sin(angle)),
    );
  }

  /// First category of a provider (admin-created ones use 'categories', self-registered ones also have 'category').
  String _categoryOf(Map<String, dynamic> data) {
    final cats = data['categories'];
    if (cats is List && cats.isNotEmpty) return cats.first.toString();
    final c = data['category'];
    if (c != null && c.toString().isNotEmpty) return c.toString();
    return 'Service Expert';
  }

  double _getProviderDistanceMeters(LatLng providerLocation) {
    return _locationService.distanceMeters(_userPosition, providerLocation);
  }

  bool _matchesFilter(Map<String, dynamic> data) {
    final price = (data['startingPrice'] ?? 0.0).toDouble();

    switch (_currentFilter) {
      case MapFilter.all:
        return true;
      case MapFilter.openNow:
      // Shows verified or active providers
        return data['isVerified'] == true || (data['isBlocked'] != true);
      case MapFilter.under600:
        return price > 0 && price <= 600.0;
    }
  }

  void _onSelectProvider(Map<String, dynamic> provider, LatLng location) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedProvider = provider;
    });
    _cardAnimController.forward(from: 0.0);
    _mapController.move(location, 15.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: Stack(
        children: [
          // 1. Live Firestore Providers Stream + Map
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('providers').snapshots(),
            builder: (context, snapshot) {
              final docs = snapshot.data?.docs ?? [];
              final filteredProviders = <Map<String, dynamic>>[];
              final markers = <Marker>[];
              Marker? selectedMarker; // drawn last so it sits on top

              // Add user current location marker
              if (_hasUserLocation) {
                markers.add(
                  Marker(
                    point: _userPosition,
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    child: UserDot(animation: _pulseController),
                  ),
                );
              }

              for (int i = 0; i < docs.length; i++) {
                final doc = docs[i];
                final data = doc.data() as Map<String, dynamic>;
                data['id'] = doc.id;

                if (!_matchesFilter(data)) continue;

                final providerPos = _getProviderLatLng(data, doc.id, i);
                data['_computedLocation'] = providerPos;
                final distMeters = _getProviderDistanceMeters(providerPos);
                data['_distanceMeters'] = distMeters;

                filteredProviders.add(data);

                final startingPrice = (data['startingPrice'] ?? 0.0).toDouble();
                final priceLabel = startingPrice > 0 ? startingPrice.toInt().toString() : '500';
                final isSelected = (_selectedProvider?['id'] == doc.id);

                final marker = Marker(
                  point: providerPos,
                  width: MapPinWithLabel.width,
                  height: MapPinWithLabel.height,
                  // pin tip sits exactly on the provider's coordinates
                  alignment: Alignment.topCenter,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => _onSelectProvider(data, providerPos),
                    child: PinDropIn(
                      delayMs: (i * 60).clamp(0, 500),
                      child: MapPinWithLabel(
                        price: priceLabel,
                        name: (data['name'] ?? 'Provider').toString(),
                        category: _categoryOf(data),
                        selected: isSelected,
                        showTag: _showTags,
                      ),
                    ),
                  ),
                );
                if (isSelected) {
                  selectedMarker = marker;
                } else {
                  markers.add(marker);
                }
              }

              if (selectedMarker != null) markers.add(selectedMarker);

              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _userPosition,
                  initialZoom: 14.2,
                  minZoom: 4,
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onPositionChanged: (camera, hasGesture) {
                    final show = camera.zoom >= 13.0;
                    if (show != _showTags) setState(() => _showTags = show);
                  },
                  onTap: (tapPosition, point) {
                    if (_selectedProvider != null) {
                      setState(() => _selectedProvider = null);
                    }
                  },
                ),
                children: [
                  LocationService.tileLayer(),
                  MarkerLayer(markers: markers),
                ],
              );
            },
          ),

          // 2. Top Header & Filter Chips
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopHeaderAndFilters(),
          ),

          // Map attribution (required by the tile providers)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            left: 12,
            bottom: _selectedProvider != null ? 150 : 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                LocationService.attribution(),
                style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
            ),
          ),

          // 3. Floating GPS Center Button
          Positioned(
            right: 16,
            bottom: _selectedProvider != null ? 180 : 28,
            child: FloatingActionButton.small(
              heroTag: 'my_loc_btn',
              backgroundColor: Colors.white,
              elevation: 4,
              shape: const CircleBorder(),
              onPressed: () => _fetchUserLocation(animateCamera: true, promptOnFail: true),
              child: _isLoadingLocation
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : Icon(
                _locationIssue == LocationIssue.none
                    ? Icons.my_location_rounded
                    : Icons.location_disabled_rounded,
                color: _locationIssue == LocationIssue.none
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
            ),
          ),

          // 4. Bottom Provider Floating Preview Card (Matches Mockup)
          if (_selectedProvider != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: _buildBottomProviderCard(_selectedProvider!),
            ),
        ],
      ),
    );
  }

  /// Top Curved Gradient Header & Filter Pills (All, Open now, Under Tk 600)
  Widget _buildTopHeaderAndFilters() {

    return Container(
      decoration: BoxDecoration(
        gradient: AppGradients.headerVertical,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Back Button & Screen Title
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Nearby providers',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildLangToggle(),
                ],
              ),
              const SizedBox(height: 10),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    _buildFilterChip(
                      label: 'All',
                      filter: MapFilter.all,
                    ),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                      label: 'Open now',
                      filter: MapFilter.openNow,
                    ),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                      label: 'Under Tk 600',
                      filter: MapFilter.under600,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// EN | বাং switch for the map's label language
  Widget _buildLangToggle() {
    Widget seg(String text, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: active ? AppColors.primary : Colors.white,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('EN', LocationService.mapEnglish, () => _setMapLanguage(true)),
          seg('বাং', !LocationService.mapEnglish, () => _setMapLanguage(false)),
        ],
      ),
    );
  }

  void _setMapLanguage(bool english) {
    if (LocationService.mapEnglish == english) return;
    HapticFeedback.selectionClick();
    setState(() => LocationService.mapEnglish = english);
  }

  Widget _buildFilterChip({required String label, required MapFilter filter}) {
    final isSelected = (_currentFilter == filter);

    return PressScale(
      scale: 0.94,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _currentFilter = filter;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.3),
              width: 1.2,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? AppColors.primary : Colors.white,
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  /// Bottom Floating Preview Card matching the uploaded UI mockup exactly
  Widget _buildBottomProviderCard(Map<String, dynamic> provider) {
    final name = provider['name'] ?? 'Service Provider';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'P';
    final category = _categoryOf(provider);
    final rating = (provider['rating'] ?? 4.9).toDouble();
    final startingPrice = (provider['startingPrice'] ?? 500.0).toDouble();
    final isVerified = provider['isVerified'] == true;

    final distMeters = (provider['_distanceMeters'] as double?) ?? 1200.0;
    final distanceStr = LocationService.formatDistance(distMeters);

    return FadeSlideIn(
      key: ValueKey(provider['id']),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // Initial Avatar Circle (e.g. "K")
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // Name, verified badge, category, rating, distance
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (isVerified) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF0284C7),
                              size: 17,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        category,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                          const SizedBox(width: 3),
                          Text(
                            rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.location_on_outlined, color: AppColors.textSecondary, size: 15),
                          const SizedBox(width: 3),
                          Text(
                            distanceStr,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Price badge & Book Button Column
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'Tk ${startingPrice.toInt()}/hr',
                        style: const TextStyle(
                          color: Color(0xFF0369A1),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    PressScale(
                      scale: 0.94,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BookServiceScreen(providerData: provider),
                            ),
                          );
                        },
                        child: const Text(
                          'Book',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}