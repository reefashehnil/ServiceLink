import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/location_service.dart';
import '../../widgets/map_pin.dart';

/// Full-screen real map where the user moves the map under a fixed pin.
/// Returns the chosen [LatLng] with Navigator.pop, or null if cancelled.
class LocationPickerScreen extends StatefulWidget {
  final LatLng? initial;
  final String title;

  const LocationPickerScreen({
    super.key,
    this.initial,
    this.title = 'Set service location',
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen>
    with SingleTickerProviderStateMixin {
  final MapController _map = MapController();
  final LocationService _loc = LocationService();

  late final ValueNotifier<LatLng> _center =
      ValueNotifier<LatLng>(widget.initial ?? LocationService.dhaka);
  late final AnimationController _cam =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  Animation<double>? _flyCurve;
  VoidCallback? _flyTick;
  Timer? _dragTimer;
  bool _dragging = false;
  bool _locating = false;

  @override
  void dispose() {
    _dragTimer?.cancel();
    _cam.dispose();
    _center.dispose();
    super.dispose();
  }

  void _flyTo(LatLng dest, double zoom) {
    final cam = _map.camera;
    final lat = Tween<double>(begin: cam.center.latitude, end: dest.latitude);
    final lng = Tween<double>(begin: cam.center.longitude, end: dest.longitude);
    final z = Tween<double>(begin: cam.zoom, end: zoom);

    if (_flyTick != null) _flyCurve?.removeListener(_flyTick!);
    final curve = CurvedAnimation(parent: _cam, curve: Curves.easeInOutCubic);
    void tick() {
      _map.move(LatLng(lat.evaluate(curve), lng.evaluate(curve)), z.evaluate(curve));
    }

    _flyCurve = curve;
    _flyTick = tick;
    curve.addListener(tick);
    _cam.forward(from: 0);
  }

  Future<void> _useMyLocation({bool silent = false}) async {
    if (_locating) return;
    setState(() => _locating = true);
    final r = await _loc.getCurrentLocation();
    if (!mounted) return;
    setState(() => _locating = false);

    if (r.position != null) {
      HapticFeedback.selectionClick();
      _flyTo(r.position!, 17);
    } else if (!silent) {
      final issue = r.issue;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocationService.messageFor(issue)),
          action: (issue == LocationIssue.serviceDisabled || issue == LocationIssue.deniedForever)
              ? SnackBarAction(label: 'Settings', onPressed: () => _loc.openSettingsFor(issue))
              : null,
        ),
      );
    }
  }

  void _onMoved(bool hasGesture) {
    if (!hasGesture) return;
    _dragTimer?.cancel();
    if (!_dragging) setState(() => _dragging = true);
    _dragTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _dragging = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    const headerRadius = BorderRadius.vertical(bottom: Radius.circular(28));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFE9F0F5),
        body: Stack(
          children: [
            // ---------- the real map ----------
            Positioned.fill(
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _center.value,
                  initialZoom: widget.initial != null ? 16 : 13,
                  minZoom: 3,
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onMapReady: () {
                    if (widget.initial == null) _useMyLocation(silent: true);
                  },
                  onPositionChanged: (camera, hasGesture) {
                    _center.value = camera.center;
                    _onMoved(hasGesture);
                  },
                ),
                children: [LocationService.tileLayer()],
              ),
            ),

            // ---------- fixed centre pin ----------
            IgnorePointer(
              child: Center(
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // ground shadow under the tip
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: _dragging ? 10 : 18,
                      height: _dragging ? 5 : 8,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: _dragging ? 0.18 : 0.28),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutBack,
                      transform: Matrix4.translationValues(0, _dragging ? -46 : -33, 0),
                      child: const MapPin(selected: true),
                    ),
                  ],
                ),
              ),
            ),

            // ---------- header ----------
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: AppGradients.headerVertical,
                  borderRadius: headerRadius,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: ClipRRect(borderRadius: headerRadius, child: FloatingBubbles()),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 16, 16),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                              onPressed: () => Navigator.maybePop(context),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Move the map to place the pin',
                                    style: TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ---------- bottom sheet ----------
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 14 + bottomInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                          ),
                        ),
                        const Spacer(),
                        PressScale(
                          scale: 0.9,
                          child: Material(
                            color: Colors.white,
                            shape: const CircleBorder(),
                            elevation: 4,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _useMyLocation(),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: _locating
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(strokeWidth: 2.4),
                                      )
                                    : const Icon(Icons.my_location_rounded, color: AppColors.primary, size: 22),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FadeSlideIn(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.18),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.place_rounded, color: AppColors.primary, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Selected location',
                                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                      ),
                                      const SizedBox(height: 2),
                                      ValueListenableBuilder<LatLng>(
                                        valueListenable: _center,
                                        builder: (context, v, _) => Text(
                                          '${v.latitude.toStringAsFixed(5)}, ${v.longitude.toStringAsFixed(5)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            PressScale(
                              child: Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  gradient: AppGradients.button,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.35),
                                      blurRadius: 12,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => Navigator.pop(context, _center.value),
                                    child: const Center(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
                                          SizedBox(width: 8),
                                          Text(
                                            'Confirm location',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
