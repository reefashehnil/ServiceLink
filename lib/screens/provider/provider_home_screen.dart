import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import 'package:servicelink/services/booking_service.dart';
import 'package:servicelink/services/chat_service.dart';
import 'package:servicelink/services/provider_service.dart';
import 'package:servicelink/services/review_service.dart';
import '../auth/login_screen.dart';
import 'package:servicelink/screens/chat/chat_screen.dart';
import 'package:servicelink/screens/chat/chat_list_screen.dart';

class ProviderHomeScreen extends StatefulWidget {
  const ProviderHomeScreen({super.key});

  @override
  State<ProviderHomeScreen> createState() => _ProviderHomeScreenState();
}

class _ProviderHomeScreenState extends State<ProviderHomeScreen> {
  int _currentIndex = 0;
  final AuthService _authService = AuthService();
  final _bookingService = BookingService();
  final _providerService = ProviderService();
  final _reviewService = ReviewService();

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return Colors.blue;
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      case 'pending':
      default:
        return Colors.amber.shade800;
    }
  }

  Color _getStatusBgColor(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return Colors.blue.shade50;
      case 'completed':
        return Colors.green.shade50;
      case 'cancelled':
        return Colors.red.shade50;
      case 'pending':
      default:
        return Colors.amber.shade50;
    }
  }

  // ---------- Visual helpers ----------

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return Icons.thumb_up_alt_outlined;
      case 'completed':
        return Icons.done_all_rounded;
      case 'cancelled':
        return Icons.cancel_outlined;
      case 'pending':
      default:
        return Icons.hourglass_top_rounded;
    }
  }

  Widget _summaryTile(String label, int count, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(height: 4),
            Text(
              '$count',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  // Requested -> Accepted -> Completed progress line
  Widget _buildProgress(String status) {
    final s = status.toLowerCase();
    if (s == 'cancelled') {
      return const Row(
        children: [
          Icon(Icons.cancel_outlined, size: 15, color: AppColors.error),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'This booking was cancelled',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    }

    final step = s == 'completed' ? 2 : (s == 'accepted' ? 1 : 0);
    const labels = ['Requested', 'Accepted', 'Completed'];

    Widget dot(int i) {
      final reached = i <= step;
      return Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: reached ? AppColors.primary : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: reached ? AppColors.primary : const Color(0xFFCBD5E1), width: 1.5),
        ),
        child: reached ? const Icon(Icons.check, size: 10, color: Colors.white) : null,
      );
    }

    Widget line(int i) {
      return Expanded(
        child: Container(
          height: 3,
          decoration: BoxDecoration(
            color: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(2),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: i < step ? 1.0 : 0.0),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            dot(0),
            line(0),
            dot(1),
            line(1),
            dot(2),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (int i = 0; i < 3; i++)
              Text(
                labels[i],
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: i == step ? FontWeight.bold : FontWeight.w500,
                  color: i <= step ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in')),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.asset('assets/images/logo.png', height: 24, width: 24),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Provider Dashboard',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: NotificationService.instance.enabledNotifier,
            builder: (context, enabled, _) => IconButton(
              icon: Icon(
                enabled ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
              ),
              tooltip: enabled ? 'Mute Alerts' : 'Enable Alerts',
              onPressed: () async {
                await NotificationService.instance.setEnabled(!enabled);
                if (!enabled) await NotificationService.instance.sendTestAlert();
              },
            ),
          ),
          const DarkModeToggleButton(color: Colors.white),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await _authService.signOut();
              if (context.mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
            },
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            backgroundColor: AppColors.card(context),
            elevation: 0,
            selectedItemColor: AppColors.accentTextOf(context),
            unselectedItemColor: AppColors.textSecondaryOf(context),
            onTap: (index) => setState(() => _currentIndex = index),
            items: [
              const BottomNavigationBarItem(
                icon: Icon(Icons.assignment_outlined),
                activeIcon: Icon(Icons.assignment),
                label: 'Bookings',
              ),
              BottomNavigationBarItem(
                icon: StreamBuilder<int>(
                  stream: ChatService().getTotalUnreadCountStream(userId: user.uid, isProvider: true),
                  builder: (context, snapshot) {
                    final unread = snapshot.data ?? 0;
                    return Badge(
                      isLabelVisible: unread > 0,
                      label: Text(unread > 9 ? '9+' : '$unread'),
                      child: const Icon(Icons.chat_outlined),
                    );
                  },
                ),
                activeIcon: StreamBuilder<int>(
                  stream: ChatService().getTotalUnreadCountStream(userId: user.uid, isProvider: true),
                  builder: (context, snapshot) {
                    final unread = snapshot.data ?? 0;
                    return Badge(
                      isLabelVisible: unread > 0,
                      label: Text(unread > 9 ? '9+' : '$unread'),
                      child: const Icon(Icons.chat),
                    );
                  },
                ),
                label: 'Messages',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.star_outline_rounded),
                activeIcon: Icon(Icons.star_rounded),
                label: 'Profile & Reviews',
              ),
            ],
          ),
        ),
      ),
      // Same tab switch as before, now with a soft cross-fade
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: KeyedSubtree(
          key: ValueKey(_currentIndex),
          child: _currentIndex == 0
              ? _buildBookingsTab(user.uid)
              : _currentIndex == 1
                  ? const ChatListScreen(isProvider: true, showAppBar: false)
                  : _buildProfileAndReviewsTab(user.uid),
        ),
      ),
    );
  }

  Widget _buildBookingsTab(String providerId) {
    return StreamBuilder<List<BookingModel>>(
      stream: _bookingService.getProviderBookings(providerId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _BookingsSkeleton();
        }

        final bookings = snapshot.data ?? [];

        if (bookings.isEmpty) {
          return Center(
            child: FadeSlideIn(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.calendar_today_outlined, size: 52, color: AppColors.primary),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'No Booking Requests Yet',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Customer requests for your services will appear here in real-time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        int countOf(String s) => bookings.where((b) => b.status.toLowerCase() == s).length;
        final earned = bookings
            .where((b) => b.status.toLowerCase() == 'completed')
            .fold<double>(0.0, (total, b) => total + b.totalPrice);

        return Column(
          children: [
            // Summary header
            Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                gradient: AppGradients.headerVertical,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              child: Stack(
                children: [
                  const Positioned.fill(child: FloatingBubbles()),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                    child: FadeSlideIn(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Your requests',
                                style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                              ),
                              StreamBuilder<DocumentSnapshot>(
                                stream: FirebaseFirestore.instance.collection('providers').doc(providerId).snapshots(),
                                builder: (context, pSnap) {
                                  final pData = pSnap.data?.data() as Map<String, dynamic>? ?? {};
                                  final rating = (pData['rating'] ?? 5.0).toDouble();
                                  final totalRev = pData['totalReviews'] ?? 0;
                                  return InkWell(
                                    onTap: () => setState(() => _currentIndex = 2),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                          const SizedBox(width: 4),
                                          Text(
                                            '$rating ($totalRev)',
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _summaryTile('Pending', countOf('pending'), Icons.hourglass_top_rounded),
                              const SizedBox(width: 10),
                              _summaryTile('Accepted', countOf('accepted'), Icons.thumb_up_alt_outlined),
                              const SizedBox(width: 10),
                              _summaryTile('Completed', countOf('completed'), Icons.done_all_rounded),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.account_balance_wallet_outlined, size: 18, color: AppColors.primary),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Earned from completed jobs',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '৳${earned.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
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

            Expanded(
              child: ListView.builder(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                itemCount: bookings.length,
                itemBuilder: (context, index) {
                  final b = bookings[index];
                  final status = b.status;
                  final isPending = status.toLowerCase() == 'pending';
                  final isAccepted = status.toLowerCase() == 'accepted';
                  final statusColor = _getStatusColor(status);

                  return FadeSlideIn(
                    key: ValueKey(b.id),
                    delayMs: (index * 60).clamp(0, 420),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          // Status-colored edge
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 5, color: statusColor),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(21, 16, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header: Customer Name, Category & Status Badge
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 20,
                                            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                            child: Text(
                                              b.customerName.isNotEmpty ? b.customerName[0].toUpperCase() : '?',
                                              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  b.customerName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  b.category,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getStatusBgColor(status),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(_getStatusIcon(status), size: 12, color: statusColor),
                                          const SizedBox(width: 4),
                                          Text(
                                            status,
                                            style: TextStyle(
                                              color: statusColor,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 12),
                                _buildProgress(status),
                                const SizedBox(height: 12),
                                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                const SizedBox(height: 10),

                                // Customer Phone
                                Row(
                                  children: [
                                    const Icon(Icons.phone, size: 14, color: AppColors.textSecondary),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        b.customerPhone.isNotEmpty ? b.customerPhone : 'Phone not provided',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 6),

                                // Address
                                Row(
                                  children: [
                                    const Icon(Icons.location_on_outlined, size: 15, color: AppColors.textSecondary),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${b.address}, ${b.area}, ${b.city}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 6),

                                // Date & Time (Expanded so a long slot can never overflow)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(Icons.calendar_month, size: 15, color: AppColors.primary),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${b.serviceDate} (${b.timeSlot})',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary),
                                      ),
                                    ),
                                  ],
                                ),

                                if (b.problemDescription.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Text(
                                      'Customer Note: ${b.problemDescription}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppColors.textPrimary),
                                    ),
                                  ),
                                ],

                                const Divider(height: 22, color: Color(0xFFF1F5F9)),

                                // Price & Action Buttons (Wrap so it never overflows)
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    Text(
                                      '৳${b.totalPrice.toStringAsFixed(0)}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 17),
                                    ),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        // Chat with Customer Button
                                        PressScale(
                                          child: OutlinedButton.icon(
                                            onPressed: () {
                                              final chatId = ChatService().getChatId(b.customerId, b.providerId);
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) => ChatScreen(
                                                    chatId: chatId,
                                                    otherUserId: b.customerId,
                                                    otherUserName: b.customerName,
                                                    otherUserRole: 'Customer',
                                                    customerId: b.customerId,
                                                    customerName: b.customerName,
                                                    providerId: b.providerId,
                                                    providerName: b.providerName,
                                                  ),
                                                ),
                                              );
                                            },
                                            style: OutlinedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                              side: const BorderSide(color: AppColors.primary),
                                            ),
                                            icon: const Icon(Icons.chat_outlined, size: 15, color: AppColors.primary),
                                            label: const Text('Chat', style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                                          ),
                                        ),

                                        // If Pending: Accept or Decline
                                        if (isPending) ...[
                                          PressScale(
                                            child: OutlinedButton(
                                              onPressed: () async {
                                                await _bookingService.updateBookingStatus(b.id, 'Cancelled');
                                              },
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppColors.error,
                                                side: const BorderSide(color: AppColors.error),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                              ),
                                              child: const Text('Decline', style: TextStyle(fontSize: 12)),
                                            ),
                                          ),
                                          PressScale(
                                            child: ElevatedButton(
                                              onPressed: () async {
                                                await _bookingService.updateBookingStatus(b.id, 'Accepted');
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: AppColors.primary,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                              ),
                                              child: const Text('Accept', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                            ),
                                          ),
                                        ],

                                        // If Accepted: Complete
                                        if (isAccepted)
                                          PressScale(
                                            child: ElevatedButton(
                                              onPressed: () async {
                                                await _bookingService.updateBookingStatus(b.id, 'Completed');
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: AppColors.success,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                              ),
                                              child: const Text('Complete', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ==================== TAB 3: PROVIDER PROFILE & REVIEWS ====================

  Widget _infoBlock(IconData icon, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileAndReviewsTab(String providerId) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('providers').doc(providerId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.hasData && snapshot.data!.exists
            ? (snapshot.data!.data() as Map<String, dynamic>)
            : <String, dynamic>{};

        final name = data['name'] ?? 'Provider';
        final phone = data['phone'] ?? '';
        final city = data['city'] ?? '';
        final area = data['area'] ?? '';
        final location = [area, city].where((s) => s.isNotEmpty).join(', ');
        final experience = data['experience'] ?? 'N/A';
        final startingPrice = (data['startingPrice'] ?? 0.0).toDouble();
        final rating = (data['rating'] ?? 5.0).toDouble();
        final totalReviews = data['totalReviews'] ?? 0;
        final isVerified = data['isVerified'] == true;
        final description = data['description'] ?? 'No description provided.';
        final categories = (data['categories'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [(data['category'] ?? 'General')];

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Provider Profile Header Card
              FadeSlideIn(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: AppGradients.headerVertical,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: FloatingBubbles()),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      name.isNotEmpty ? name[0].toUpperCase() : 'P',
                                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.primary),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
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
                                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.white),
                                            ),
                                          ),
                                          if (isVerified) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.green.shade50,
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.verified, size: 12, color: Colors.green),
                                                  SizedBox(width: 2),
                                                  Text('Verified', style: TextStyle(fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        phone,
                                        style: const TextStyle(fontSize: 13, color: Colors.white70),
                                      ),
                                      if (location.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            const Icon(Icons.location_on_outlined, size: 14, color: Colors.white70),
                                            const SizedBox(width: 3),
                                            Flexible(
                                              child: Text(
                                                location,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 12, color: Colors.white70),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            // Categories pills
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: categories.map((c) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(c, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
                              )).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Quick Management Actions (Services, Schedule, Documents)
              FadeSlideIn(
                delayMs: 80,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Text(
                          'Provider Controls',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.design_services_outlined,
                              label: 'My Services',
                              color: AppColors.primary,
                              onTap: () => _showServicesManagementSheet(providerId, categories),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.calendar_month_outlined,
                              label: 'Schedule',
                              color: Colors.teal,
                              onTap: () => _showScheduleManagementSheet(providerId),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildActionTile(
                              icon: Icons.badge_outlined,
                              label: 'NID / Docs',
                              color: Colors.indigo,
                              badge: data['nidDocumentUrl'] != null || data['certificateDocumentUrl'] != null,
                              onTap: () => _showDocumentUploadSheet(providerId, data),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Star Rating & Review Scorecard
              FadeSlideIn(
                delayMs: 100,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Big Rating
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, color: Color(0xFFD97706), size: 28),
                                const SizedBox(width: 4),
                                Text(
                                  rating.toStringAsFixed(1),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'out of 5.0',
                              style: TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Customer Satisfaction',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                for (int i = 1; i <= 5; i++)
                                  Icon(
                                    i <= rating.round() ? Icons.star_rounded : Icons.star_border_rounded,
                                    size: 18,
                                    color: const Color(0xFFF59E0B),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$totalReviews total reviews received',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Individual Services Catalog Preview Card
              StreamBuilder<List<ServiceItemModel>>(
                stream: _providerService.getServicesStream(providerId),
                builder: (context, servicesSnap) {
                  final services = servicesSnap.data ?? [];
                  return FadeSlideIn(
                    delayMs: 130,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.list_alt_rounded, size: 18, color: AppColors.primary),
                                  SizedBox(width: 8),
                                  Text(
                                    'Individual Services',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary),
                                  ),
                                ],
                              ),
                              TextButton.icon(
                                onPressed: () => _showServicesManagementSheet(providerId, categories),
                                icon: const Icon(Icons.add, size: 15),
                                label: const Text('Manage', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          if (services.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No individual services added yet. Tap "Manage" to list specific service offerings with custom prices.',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary.withValues(alpha: 0.8)),
                              ),
                            )
                          else
                            Column(
                              children: services.map((s) {
                                return Container(
                                  margin: const EdgeInsets.only(top: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.name,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                            if (s.description.isNotEmpty)
                                              Text(
                                                s.description,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '৳${s.price.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // Service Details Card
              FadeSlideIn(
                delayMs: 150,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _infoBlock(Icons.payments_outlined, 'Starting Price', '৳${startingPrice.toStringAsFixed(0)}'),
                          ),
                          Container(width: 1, height: 36, color: const Color(0xFFE2E8F0)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _infoBlock(Icons.work_outline, 'Experience', experience),
                          ),
                        ],
                      ),
                      if (description.isNotEmpty) ...[
                        const Divider(height: 20, color: Color(0xFFF1F5F9)),
                        Text(
                          description,
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // Customer Reviews & Feedback Section Header
              FadeSlideIn(
                delayMs: 200,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Customer Reviews & Feedback',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$totalReviews Reviews',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Reviews Stream
              StreamBuilder<List<ReviewModel>>(
                stream: _reviewService.getProviderReviews(providerId),
                builder: (context, revSnapshot) {
                  if (revSnapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
                  }

                  final reviews = revSnapshot.data ?? [];

                  if (reviews.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.star_outline_rounded, size: 40, color: Colors.amber.shade700),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No Customer Reviews Yet',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'When customers complete bookings and rate your service, their feedback and star ratings will show up here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: reviews.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final r = reviews[idx];
                      final initial = r.customerName.isNotEmpty ? r.customerName[0].toUpperCase() : 'C';
                      final dateStr = r.createdAt != null
                          ? '${r.createdAt!.day}/${r.createdAt!.month}/${r.createdAt!.year}'
                          : 'Recent';
                      final hasReply = r.reply != null && r.reply!.isNotEmpty;

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                  child: Text(
                                    initial,
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 13),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.customerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                      Text(
                                        dateStr,
                                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.amber.shade200),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
                                      const SizedBox(width: 3),
                                      Text(
                                        r.rating.toStringAsFixed(1),
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (r.comment.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  r.comment,
                                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.4),
                                ),
                              ),
                            ],

                            // Provider reply section
                            const SizedBox(height: 10),
                            if (hasReply)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.reply_rounded, size: 16, color: AppColors.primary),
                                        const SizedBox(width: 6),
                                        const Expanded(
                                          child: Text(
                                            'Your Response',
                                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => _showReplyDialog(r),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                            child: Text('Edit', style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      r.reply!,
                                      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary, height: 1.3),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () => _showReplyDialog(r),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    foregroundColor: AppColors.primary,
                                  ),
                                  icon: const Icon(Icons.reply_rounded, size: 16),
                                  label: const Text('Reply to Customer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // Action Tile helper
  Widget _buildActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool badge = false,
  }) {
    return PressScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.2)),
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: color, size: 24),
                  if (badge)
                    Positioned(
                      right: -4,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== REPLY TO REVIEW DIALOG ====================
  void _showReplyDialog(ReviewModel review) {
    final replyCtrl = TextEditingController(text: review.reply ?? '');
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: const Icon(Icons.reply_rounded, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Respond to Review', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Customer: ${review.customerName} (★ ${review.rating.toStringAsFixed(1)})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                ),
                if (review.comment.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '"${review.comment}"',
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 14),
                const Text(
                  'Your Reply:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: replyCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Thank the customer or address their feedback...',
                    hintStyle: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (review.reply != null && review.reply!.isNotEmpty)
              TextButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        setDialogState(() => isSaving = true);
                        await _reviewService.deleteReviewReply(review.id);
                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Response deleted')),
                            );
                          }
                        }
                      },
                child: const Text('Delete', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final text = replyCtrl.text.trim();
                      if (text.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter your response')),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      await _reviewService.replyToReview(reviewId: review.id, reply: text);
                      if (dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Reply posted successfully'), backgroundColor: AppColors.success),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: isSaving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Post Reply'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== DOCUMENT / NID UPLOAD SHEET (OPTIONAL) ====================
  void _showDocumentUploadSheet(String providerId, Map<String, dynamic> providerData) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final nidUrl = providerData['nidDocumentUrl'] as String?;
          final certUrl = providerData['certificateDocumentUrl'] as String?;
          bool isUploading = false;

          Widget buildDocImage(String rawImage) {
            if (rawImage.startsWith('http://') || rawImage.startsWith('https://')) {
              return Image.network(
                rawImage,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Center(
                  child: Icon(Icons.broken_image, size: 36, color: Colors.grey),
                ),
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const Center(child: CircularProgressIndicator());
                },
              );
            }
            try {
              final cleanBase64 = rawImage.contains(',') ? rawImage.split(',').last : rawImage;
              return Image.memory(
                base64Decode(cleanBase64),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Center(
                  child: Icon(Icons.broken_image, size: 36, color: Colors.grey),
                ),
              );
            } catch (e) {
              return const Center(child: Icon(Icons.broken_image, size: 36, color: Colors.grey));
            }
          }

          Future<void> pickAndUpload(String docType, ImageSource source) async {
            final picker = ImagePicker();
            try {
              final picked = await picker.pickImage(
                source: source,
                maxWidth: 600,
                maxHeight: 600,
                imageQuality: 70, // Lightweight compression (~30-50 KB), completely avoids Firebase Storage
              );
              if (picked != null) {
                setSheetState(() => isUploading = true);
                final bytes = await picked.readAsBytes();
                final base64String = base64Encode(bytes);
                final url = await _providerService.saveVerificationDocumentBase64(
                  providerId: providerId,
                  base64Image: base64String,
                  docType: docType,
                );
                providerData[docType == 'nid' ? 'nidDocumentUrl' : 'certificateDocumentUrl'] = url;
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${docType.toUpperCase()} document saved successfully!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              }
            } catch (e) {
              debugPrint('Document save error: $e');
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to save document: $e'),
                    backgroundColor: AppColors.error,
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
            } finally {
              setSheetState(() => isUploading = false);
            }
          }

          void showSourcePicker(String docTitle, String docType) {
            showModalBottomSheet(
              context: context,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
              builder: (pickerCtx) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Upload $docTitle', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 14),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                          child: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
                        ),
                        title: const Text('Choose from Gallery'),
                        onTap: () {
                          Navigator.pop(pickerCtx);
                          pickAndUpload(docType, ImageSource.gallery);
                        },
                      ),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                          child: const Icon(Icons.camera_alt_outlined, color: AppColors.primary),
                        ),
                        title: const Text('Take a Photo'),
                        onTap: () {
                          Navigator.pop(pickerCtx);
                          pickAndUpload(docType, ImageSource.camera);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          Widget docBox({
            required String title,
            required String subtitle,
            required String? url,
            required String docType,
            required IconData icon,
          }) {
            final hasDoc = url != null && url.isNotEmpty;

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: hasDoc ? Colors.green.shade200 : const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (hasDoc ? Colors.green : AppColors.primary).withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(hasDoc ? Icons.check_circle : icon, color: hasDoc ? Colors.green : AppColors.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (hasDoc) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 140,
                        width: double.infinity,
                        color: Colors.grey.shade100,
                        child: buildDocImage(url),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: isUploading ? null : () => showSourcePicker(title, docType),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Change Photo', style: TextStyle(fontSize: 12)),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: isUploading
                              ? null
                              : () async {
                                  await _providerService.removeVerificationDocument(providerId: providerId, docType: docType);
                                  setSheetState(() {
                                    providerData.remove(docType == 'nid' ? 'nidDocumentUrl' : 'certificateDocumentUrl');
                                  });
                                },
                          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 16),
                          label: const Text('Remove', style: TextStyle(color: Colors.red, fontSize: 12)),
                        ),
                      ],
                    ),
                  ] else
                    OutlinedButton.icon(
                      onPressed: isUploading ? null : () => showSourcePicker(title, docType),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text('Upload $title (Optional)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            );
          }

          return Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Verification Documents (Optional)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Upload your National ID (NID) or Trade / Skill Certificate to get verified badge by the Admin. This is optional.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  if (isUploading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Column(
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 8),
                            Text('Saving document...', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    docBox(
                      title: 'National ID Card (NID)',
                      subtitle: 'Front side photo of your NID',
                      url: nidUrl,
                      docType: 'nid',
                      icon: Icons.credit_card,
                    ),
                    const SizedBox(height: 14),
                    docBox(
                      title: 'Skill / Training Certificate',
                      subtitle: 'Diploma, trade license or course certificate',
                      url: certUrl,
                      docType: 'certificate',
                      icon: Icons.workspace_premium_outlined,
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ==================== SERVICE MANAGEMENT CRUD SHEET ====================
  void _showServicesManagementSheet(String providerId, List<String> categories) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF8FAFC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(sheetCtx).viewInsets.bottom + 24),
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            return StreamBuilder<List<ServiceItemModel>>(
              stream: _providerService.getServicesStream(providerId),
              builder: (context, snapshot) {
                final services = snapshot.data ?? [];

                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Manage Services', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                              Text('Add, edit, or remove specific offerings', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ],
                          ),
                          ElevatedButton.icon(
                            onPressed: () => _showAddEditServiceDialog(providerId, categories),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Service', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (services.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.design_services_outlined, size: 40, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              const Text('No Custom Services Added', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(height: 4),
                              const Text(
                                'Create specific services with individual pricing for customers to choose when booking.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: services.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final s = services[idx];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(Icons.handyman_outlined, color: AppColors.primary, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                        if (s.description.isNotEmpty)
                                          Text(
                                            s.description,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                          ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Category: ${s.category.isNotEmpty ? s.category : "General"}',
                                          style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '৳${s.price.toStringAsFixed(0)}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primary),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.edit, size: 18, color: AppColors.primary),
                                            tooltip: 'Edit',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            onPressed: () => _showAddEditServiceDialog(providerId, categories, serviceToEdit: s),
                                          ),
                                          const SizedBox(width: 12),
                                          IconButton(
                                            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                            tooltip: 'Delete',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            onPressed: () async {
                                              await _providerService.deleteService(providerId: providerId, serviceId: s.id);
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  // Dialog to Add or Edit an individual Service
  Future<void> _showAddEditServiceDialog(String providerId, List<String> categories, {ServiceItemModel? serviceToEdit}) async {
    // 1. Fetch all system categories from Firestore so provider is never locked to only 1 category
    List<String> systemCategories = [];
    try {
      final snap = await FirebaseFirestore.instance.collection('categories').get();
      systemCategories = snap.docs
          .map((d) => (d.data()['name'] ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {}

    final Set<String> allCats = {
      ...categories,
      ...systemCategories,
      'AC Repair',
      'Appliance Repair',
      'Carpentry',
      'Cleaning',
      'Electrical',
      'Painting',
      'Plumbing',
    };
    final catList = allCats.toList()..sort();

    final isEditing = serviceToEdit != null;
    final nameCtrl = TextEditingController(text: serviceToEdit?.name ?? '');
    final descCtrl = TextEditingController(text: serviceToEdit?.description ?? '');
    final priceCtrl = TextEditingController(text: serviceToEdit != null ? serviceToEdit.price.toStringAsFixed(0) : '');
    final customCatCtrl = TextEditingController();

    String selectedCat = (serviceToEdit != null && serviceToEdit.category.isNotEmpty)
        ? serviceToEdit.category
        : (categories.isNotEmpty ? categories.first : (catList.isNotEmpty ? catList.first : 'General'));

    bool isCustomCat = !catList.contains(selectedCat) && selectedCat.isNotEmpty && selectedCat != 'General';
    if (isCustomCat) {
      customCatCtrl.text = selectedCat;
    }
    bool isSaving = false;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            isEditing ? 'Edit Service' : 'Add New Service',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Service Name',
                    hintText: 'e.g. Switch Replacement, Deep AC Cleaning',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Price (BDT)',
                    hintText: 'e.g. 350',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: isCustomCat ? '__custom__' : (catList.contains(selectedCat) ? selectedCat : (catList.isNotEmpty ? catList.first : null)),
                  decoration: InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [
                    ...catList.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                    const DropdownMenuItem(value: '__custom__', child: Text('+ Custom / Other Category')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() {
                        if (val == '__custom__') {
                          isCustomCat = true;
                        } else {
                          isCustomCat = false;
                          selectedCat = val;
                        }
                      });
                    }
                  },
                ),
                if (isCustomCat) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: customCatCtrl,
                    decoration: InputDecoration(
                      labelText: 'Custom Category Name',
                      hintText: 'e.g. Pest Control, Solar Panels',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    hintText: 'What is included in this service...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final price = double.tryParse(priceCtrl.text.trim()) ?? 0.0;
                      final finalCat = (isCustomCat ? customCatCtrl.text.trim() : selectedCat).trim();
                      if (name.isEmpty || price <= 0 || finalCat.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter valid name, price, and category')),
                        );
                        return;
                      }

                      setDialogState(() => isSaving = true);
                      if (isEditing) {
                        await _providerService.updateService(
                          providerId: providerId,
                          serviceId: serviceToEdit.id,
                          name: name,
                          description: descCtrl.text.trim(),
                          price: price,
                          category: finalCat,
                        );
                      } else {
                        await _providerService.addService(
                          providerId: providerId,
                          name: name,
                          description: descCtrl.text.trim(),
                          price: price,
                          category: finalCat,
                        );
                      }
                      if (dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: isSaving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : Text(isEditing ? 'Save' : 'Add'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== SCHEDULE MANAGEMENT SHEET ====================
  void _showScheduleManagementSheet(String providerId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF8FAFC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(sheetCtx).viewInsets.bottom + 24),
        child: StreamBuilder<ProviderScheduleModel>(
          stream: _providerService.getScheduleStream(providerId),
          builder: (context, snapshot) {
            final schedule = snapshot.data ?? ProviderScheduleModel.fromMap(null);
            final allDays = ['Saturday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
            List<String> currentDays = List<String>.from(schedule.workingDays);
            String startHour = schedule.startHour;
            String endHour = schedule.endHour;
            List<String> holidays = List<String>.from(schedule.holidays);
            bool emergency = schedule.isAvailableForEmergency;
            bool isSaving = false;

            return StatefulBuilder(
              builder: (ctx, setSheetState) => SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Schedule & Availability', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Choose your working days, working hours, and add holidays when you cannot take bookings.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 18),

                    // Working Days
                    const Text('Working Days', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allDays.map((day) {
                        final isSelected = currentDays.contains(day);
                        return FilterChip(
                          label: Text(day.substring(0, 3)),
                          selected: isSelected,
                          selectedColor: AppColors.primary.withValues(alpha: 0.15),
                          checkmarkColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.primary : AppColors.textPrimary,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (selected) {
                            setSheetState(() {
                              if (selected) {
                                currentDays.add(day);
                              } else {
                                if (currentDays.length > 1) {
                                  currentDays.remove(day);
                                }
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 18),

                    // Working Hours
                    const Text('Working Hours', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: startHour,
                                isExpanded: true,
                                items: [
                                  '08:00 AM',
                                  '09:00 AM',
                                  '10:00 AM',
                                  '11:00 AM',
                                ].map((h) => DropdownMenuItem(value: h, child: Text('From: $h'))).toList(),
                                onChanged: (val) {
                                  if (val != null) setSheetState(() => startHour = val);
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: endHour,
                                isExpanded: true,
                                items: [
                                  '06:00 PM',
                                  '07:00 PM',
                                  '08:00 PM',
                                  '09:00 PM',
                                  '10:00 PM',
                                ].map((h) => DropdownMenuItem(value: h, child: Text('To: $h'))).toList(),
                                onChanged: (val) {
                                  if (val != null) setSheetState(() => endHour = val);
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // Emergency Services Switch
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Available for Emergency Requests', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      subtitle: const Text('Allow emergency bookings outside regular hours', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      value: emergency,
                      activeTrackColor: AppColors.primary.withValues(alpha: 0.5),
                      activeThumbColor: AppColors.primary,
                      onChanged: (val) => setSheetState(() => emergency = val),
                    ),

                    const SizedBox(height: 14),

                    // Holidays List
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Custom Holidays / Days Off', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: DateTime.now().add(const Duration(days: 1)),
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 180)),
                            );
                            if (picked != null) {
                              final dateStr = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                              if (!holidays.contains(dateStr)) {
                                setSheetState(() => holidays.add(dateStr));
                              }
                            }
                          },
                          icon: const Icon(Icons.add_circle_outline, size: 16),
                          label: const Text('Add Holiday', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    if (holidays.isEmpty)
                      const Text('No holidays set. You are available all active working days.', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: holidays.map((h) {
                          return Chip(
                            label: Text(h, style: const TextStyle(fontSize: 12)),
                            deleteIcon: const Icon(Icons.close, size: 14),
                            onDeleted: () {
                              setSheetState(() => holidays.remove(h));
                            },
                          );
                        }).toList(),
                      ),

                    const SizedBox(height: 22),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                setSheetState(() => isSaving = true);
                                final newSchedule = ProviderScheduleModel(
                                  workingDays: currentDays,
                                  startHour: startHour,
                                  endHour: endHour,
                                  holidays: holidays,
                                  isAvailableForEmergency: emergency,
                                );
                                await _providerService.updateSchedule(providerId: providerId, schedule: newSchedule);
                                if (sheetCtx.mounted) {
                                  Navigator.pop(sheetCtx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Schedule updated successfully!'), backgroundColor: AppColors.success),
                                  );
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: isSaving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Save Schedule', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------- Loading skeleton (visual only) ----------

class _BookingsSkeleton extends StatelessWidget {
  const _BookingsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: 3,
        itemBuilder: (_, index) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SkeletonBox(width: 40, height: 40, radius: 20),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 130, height: 14),
                        SizedBox(height: 6),
                        SkeletonBox(width: 80, height: 10),
                      ],
                    ),
                  ),
                  SkeletonBox(width: 64, height: 24, radius: 12),
                ],
              ),
              SizedBox(height: 16),
              SkeletonBox(height: 8, radius: 4),
              SizedBox(height: 16),
              SkeletonBox(width: 180, height: 12),
              SizedBox(height: 8),
              SkeletonBox(width: 150, height: 12),
              SizedBox(height: 14),
              SkeletonBox(width: 110, height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
