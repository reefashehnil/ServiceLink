import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import 'package:servicelink/services/booking_service.dart';
import 'package:servicelink/services/chat_service.dart';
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
      backgroundColor: const Color(0xFFF8FAFC),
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
          color: Colors.white,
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
            backgroundColor: Colors.white,
            elevation: 0,
            selectedItemColor: AppColors.primary,
            unselectedItemColor: AppColors.textSecondary,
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
              : const ChatListScreen(isProvider: true, showAppBar: false),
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
            .fold<double>(0.0, (sum, b) => sum + b.totalPrice);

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
                          const Text(
                            'Your requests',
                            style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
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
