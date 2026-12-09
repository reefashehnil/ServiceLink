import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/booking_service.dart';
import '../../services/coupon_service.dart';
import 'customer_bookings_screen.dart';
//pickDate()
//showdatepicker
//pickdate
//_handleconfirmbooking
//createbooking
class BookServiceScreen extends StatefulWidget {
  final Map<String, dynamic> providerData;

  const BookServiceScreen({
    super.key,
    required this.providerData,
  });

  @override
  State<BookServiceScreen> createState() => _BookServiceScreenState();
}

class _BookServiceScreenState extends State<BookServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bookingService = BookingService();
  final _authService = AuthService();
  final _couponService = CouponService();

  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _problemCtrl = TextEditingController();
  final _couponCtrl = TextEditingController();

  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedTimeSlot = 'Morning (09:00 AM - 10:30 AM)';
  String _selectedCategory = '';
  bool _isEmergency = false;
  bool _isLoading = false;
  bool _isApplyingCoupon = false;

  String? _appliedCouponCode;
  double _discountAmount = 0.0;

  String _customerName = '';
  String _customerPhone = '';

  // Two slots for each part of the day. Each text must start with its period name.
  static const List<String> _periods = ['Morning', 'Afternoon', 'Evening'];
  final List<String> _timeSlots = [
    'Morning (09:00 AM - 10:30 AM)',
    'Morning (10:30 AM - 12:00 PM)',
    'Afternoon (01:00 PM - 02:30 PM)',
    'Afternoon (02:30 PM - 04:00 PM)',
    'Evening (05:00 PM - 06:30 PM)',
    'Evening (06:30 PM - 08:00 PM)',
  ];

  // Display-only helpers
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  static const List<String> _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];
  static const List<IconData> _slotIcons = [
    Icons.wb_sunny_outlined,
    Icons.wb_twilight,
    Icons.nights_stay_outlined,
  ];

  @override
  void initState() {
    super.initState();
    final categories = (widget.providerData['categories'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [(widget.providerData['category'] ?? 'General')];

    if (categories.isNotEmpty) {
      _selectedCategory = categories.first;
    }

    _loadCustomerProfile();
  }

  Future<void> _loadCustomerProfile() async {
    final user = _authService.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _customerName = data['name'] ?? '';
          _customerPhone = data['phone'] ?? '';
          _addressCtrl.text = data['address'] ?? '';
          _cityCtrl.text = data['city'] ?? 'Dhaka';
          _areaCtrl.text = data['area'] ?? '';
        });
      }
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _areaCtrl.dispose();
    _problemCtrl.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {  ////////////////////date
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _applyCoupon() async {
    final code = _couponCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a coupon code')),
      );
      return;
    }

    final startingPrice = (widget.providerData['startingPrice'] ?? 0.0).toDouble();
    setState(() => _isApplyingCoupon = true);

    try {
      final res = await _couponService.validateAndApplyCoupon(
        code: code,
        totalPrice: startingPrice,
      );

      if (!mounted) return;

      if (res['isValid'] == true) {
        setState(() {
          _appliedCouponCode = res['code'];
          _discountAmount = (res['discountAmount'] as num).toDouble();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Coupon applied!'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Invalid coupon'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error applying coupon: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isApplyingCoupon = false);
    }
  }

  void _removeCoupon() {
    setState(() {
      _appliedCouponCode = null;
      _discountAmount = 0.0;
      _couponCtrl.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Coupon removed')),
    );
  }

  Future<void> _handleConfirmBooking() async {
    if (!_formKey.currentState!.validate()) return;

    final user = _authService.currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);

    try {
      final providerName = widget.providerData['name'] ?? 'Provider';
      final providerId = widget.providerData['id'] ?? widget.providerData['uid'] ?? '';
      final startingPrice = (widget.providerData['startingPrice'] ?? 0.0).toDouble();
      final finalPrice = (startingPrice - _discountAmount).clamp(0.0, double.infinity);
      final dateStr = '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';

      final bookingId = await _bookingService.createBooking(
        customerId: user.uid,
        customerName: _customerName.isNotEmpty ? _customerName : (user.email ?? 'Customer'),
        customerPhone: _customerPhone,
        providerId: providerId,
        providerName: providerName,
        category: _selectedCategory,
        serviceDate: dateStr,
        timeSlot: _selectedTimeSlot,
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        area: _areaCtrl.text.trim(),
        problemDescription: _problemCtrl.text.trim(),
        isEmergency: _isEmergency,
        totalPrice: finalPrice,
        couponCode: _appliedCouponCode,
        discountAmount: _discountAmount,
      );

      if (!mounted) return;

      // Show Booking Confirmation Dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle, color: AppColors.success, size: 54),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Booking Requested!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Your request has been sent to $providerName.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(
                      'Booking ID: ${bookingId.substring(0, 8).toUpperCase()}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.textPrimary),
                    ),
                    if (_appliedCouponCode != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Total: ৳${finalPrice.toStringAsFixed(0)} (৳${_discountAmount.toStringAsFixed(0)} saved with $_appliedCouponCode)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.success),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Status: Pending Provider Acceptance\nPayment: Cash on Service',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: const Text('Back to Home'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const CustomerBookingsScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('View My Bookings'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to book: $e'), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ---------- Visual helpers ----------

  OutlineInputBorder _border(Color color, {double width = 1.0}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  InputDecoration _decoration({
    required String label,
    String? hint,
    IconData? icon,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    int? hintMaxLines,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintMaxLines: hintMaxLines,
      prefixIcon: icon == null ? null : Icon(icon, color: AppColors.primary),
      filled: true,
      fillColor: Colors.white,
      contentPadding: padding,
      border: _border(const Color(0xFFE2E8F0)),
      enabledBorder: _border(const Color(0xFFE2E8F0)),
      focusedBorder: _border(AppColors.primary, width: 1.6),
      errorBorder: _border(AppColors.error),
      focusedErrorBorder: _border(AppColors.error, width: 1.6),
    );
  }

  Widget _sectionHeader(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  // Splits 'Morning (09:00 AM - 12:00 PM)' into title + time range (display only)
  List<String> _slotParts(String slot) {
    final open = slot.indexOf('(');
    final close = slot.lastIndexOf(')');
    if (open == -1 || close <= open) return [slot, ''];
    return [slot.substring(0, open).trim(), slot.substring(open + 1, close)];
  }

  // One selectable time range (e.g. 09:00 AM - 10:30 AM)
  Widget _slotChoice(String slot) {
    final selected = slot == _selectedTimeSlot;
    final range = _slotParts(slot)[1];
    return PressScale(
      scale: 0.97,
      child: GestureDetector(
        onTap: () => setState(() => _selectedTimeSlot = slot),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.07) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary : const Color(0xFFE2E8F0),
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: selected
                    ? const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.check_circle, color: AppColors.primary, size: 18),
                      )
                    : const SizedBox.shrink(),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    range,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                      color: selected ? AppColors.primary : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final providerName = widget.providerData['name'] ?? 'Provider';
    final categories = (widget.providerData['categories'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [(widget.providerData['category'] ?? 'General')];
    final startingPrice = (widget.providerData['startingPrice'] ?? 0.0).toDouble();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        title: const Text('Book Appointment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: PressScale(
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                gradient: AppGradients.button,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleConfirmBooking,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.transparent,
                  disabledForegroundColor: Colors.white70,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _isLoading
                      ? const SizedBox(
                          key: ValueKey('loading'),
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Text(
                          _appliedCouponCode != null
                              ? 'Confirm & Send (৳${(startingPrice - _discountAmount).clamp(0.0, double.infinity).toStringAsFixed(0)})'
                              : 'Confirm & Send Request',
                          key: ValueKey('label_$_appliedCouponCode'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Provider summary card
              FadeSlideIn(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: AppGradients.banner,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: FloatingBubbles()),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                            child: CircleAvatar(
                              radius: 24,
                              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                              child: const Icon(Icons.handyman, color: AppColors.primary, size: 24),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  providerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Estimated Price: ৳${startingPrice.toStringAsFixed(0)} (Cash on Service)',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // Category selection
              if (categories.length > 1) ...[
                FadeSlideIn(
                  delayMs: 60,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(Icons.handyman_outlined, 'Select Required Service'),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: _cardDecoration(),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCategory,
                            isExpanded: true,
                            borderRadius: BorderRadius.circular(14),
                            items: categories.map((cat) {
                              return DropdownMenuItem(
                                value: cat,
                                child: Text(
                                  cat,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedCategory = val);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
              ],

              // Schedule section
              FadeSlideIn(
                delayMs: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(Icons.event_available_outlined, 'Appointment Schedule'),

                    // Date picker card
                    PressScale(
                      child: Container(
                        decoration: _cardDecoration(),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _pickDate,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 54,
                                    height: 58,
                                    decoration: BoxDecoration(
                                      gradient: AppGradients.button,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${_selectedDate.day}',
                                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                        Text(
                                          _months[_selectedDate.month - 1],
                                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _weekdays[_selectedDate.weekday - 1],
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Date: ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'Change',
                                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Time slots grouped by part of the day (2 slots each)
                    for (int p = 0; p < _periods.length; p++)
                      Builder(builder: (context) {
                        final slots = _timeSlots.where((s) => s.startsWith(_periods[p])).toList();
                        return Padding(
                          padding: EdgeInsets.only(bottom: p == _periods.length - 1 ? 0 : 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(_slotIcons[p % _slotIcons.length], size: 16, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  Text(
                                    _periods[p],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  for (int k = 0; k < slots.length; k++) ...[
                                    if (k > 0) const SizedBox(width: 10),
                                    Expanded(child: _slotChoice(slots[k])),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Address & City/Area
              FadeSlideIn(
                delayMs: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(Icons.location_on_outlined, 'Service Location'),
                    TextFormField(
                      controller: _addressCtrl,
                      decoration: _decoration(
                        label: 'Street Address',
                        hint: 'House 10, Road 4, Block B',
                        icon: Icons.home_outlined,
                      ),
                      validator: (val) => val == null || val.isEmpty ? 'Please enter address' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _cityCtrl,
                            decoration: _decoration(
                              label: 'City',
                              hint: 'Dhaka',
                              icon: Icons.location_city,
                            ),
                            validator: (val) => val == null || val.isEmpty ? 'Enter city' : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _areaCtrl,
                            decoration: _decoration(
                              label: 'Area',
                              hint: 'Mirpur, Gulshan',
                              icon: Icons.location_on_outlined,
                            ),
                            validator: (val) => val == null || val.isEmpty ? 'Enter area' : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // Problem description
              FadeSlideIn(
                delayMs: 180,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionHeader(Icons.edit_note_rounded, 'Problem / Job Details'),
                    TextFormField(
                      controller: _problemCtrl,
                      maxLines: 3,
                      decoration: _decoration(
                        label: 'Describe the issue or work required',
                        hint: 'e.g., Master bedroom AC is not cooling properly and making buzzing noise.',
                        padding: const EdgeInsets.all(14),
                        hintMaxLines: 2,
                      ),
                      validator: (val) => val == null || val.isEmpty ? 'Please describe what you need' : null,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Emergency toggle card
              FadeSlideIn(
                delayMs: 220,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  decoration: BoxDecoration(
                    color: _isEmergency ? const Color(0xFFFEF2F2) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isEmergency ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
                      width: _isEmergency ? 1.5 : 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (_isEmergency ? Colors.red : AppColors.primary).withValues(alpha: 0.07),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: SwitchListTile(
                    value: _isEmergency,
                    title: Row(
                      children: [
                        AnimatedScale(
                          scale: _isEmergency ? 1.2 : 1.0,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutBack,
                          child: Icon(
                            Icons.warning_amber_rounded,
                            color: _isEmergency ? Colors.red : AppColors.textSecondary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Emergency Request',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: _isEmergency ? Colors.red.shade900 : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: const Padding(
                      padding: EdgeInsets.only(top: 4.0),
                      child: Text(
                        'Turn on if you need immediate, urgent same-day assistance.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    activeThumbColor: Colors.red,
                    onChanged: (val) {
                      setState(() => _isEmergency = val);
                    },
                  ),
                ),
              ),

              const SizedBox(height: 18),

              // Promo / Discount Coupon Section
              FadeSlideIn(
                delayMs: 240,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: _cardDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.local_offer_outlined, size: 16, color: Color(0xFF0D9488)),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Have a Promo / Coupon Code?',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_appliedCouponCode == null)
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _couponCtrl,
                                textCapitalization: TextCapitalization.characters,
                                decoration: _decoration(
                                  label: 'Enter Coupon Code',
                                  hint: 'e.g. SAVE20',
                                  icon: Icons.tag,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: _isApplyingCoupon ? null : _applyCoupon,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0D9488),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: _isApplyingCoupon
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                  : const Text('Apply', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFCCFBF1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF5EEAD4)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle, color: Color(0xFF0F766E), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Coupon "$_appliedCouponCode" Applied!',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F766E)),
                                    ),
                                    Text(
                                      'Saved ৳${_discountAmount.toStringAsFixed(0)} on this booking',
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF115E59)),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, color: Color(0xFF0F766E), size: 18),
                                tooltip: 'Remove Coupon',
                                onPressed: _removeCoupon,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      const SizedBox(height: 12),
                      // Price Breakdown
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Base Service Price:', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                          Text('৳${startingPrice.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      if (_appliedCouponCode != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Discount ($_appliedCouponCode):', style: const TextStyle(fontSize: 13, color: Color(0xFF0F766E))),
                            Text('-৳${_discountAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                          ],
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Estimated Total:', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                          Text(
                            '৳${(startingPrice - _discountAmount).clamp(0.0, double.infinity).toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Cash on service notice
              FadeSlideIn(
                delayMs: 260,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.payments_outlined, color: AppColors.success, size: 20),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Payment Method: Cash on Service\nYou will pay the service provider directly after the job is completed.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF166534), fontWeight: FontWeight.w600),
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
    );
  }
}
