import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/booking_service.dart';
import '../../services/chat_service.dart';
import '../../services/review_service.dart';
import '../chat/chat_screen.dart';

class CustomerBookingsScreen extends StatelessWidget {
  const CustomerBookingsScreen({super.key});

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

  void _showReviewDialog(BuildContext context, BookingModel booking) {
    double selectedRating = 5.0;
    final commentCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.star_rate_rounded, color: Colors.amber, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Review ${booking.providerName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'How was your experience with this service?',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              // 5 Star interactive row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  final starVal = index + 1.0;
                  return IconButton(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      starVal <= selectedRating ? Icons.star_rounded : Icons.star_border_rounded,
                      color: Colors.amber,
                      size: 34,
                    ),
                    onPressed: () => setDialogState(() => selectedRating = starVal),
                  );
                }),
              ),
              const SizedBox(height: 8),
              Text(
                '${selectedRating.toInt()} / 5 Stars',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Write a few words about the quality of service...',
                  hintStyle: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      try {
                        await ReviewService().submitReview(
                          bookingId: booking.id,
                          customerId: booking.customerId,
                          customerName: booking.customerName,
                          providerId: booking.providerId,
                          rating: selectedRating,
                          comment: commentCtrl.text,
                        );
                        if (context.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Thank you! Review submitted successfully.'),
                              backgroundColor: AppColors.success,
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() => isSubmitting = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to submit review: $e'), backgroundColor: AppColors.error),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: isSubmitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Submit Review'),
            ),
          ],
        ),
      ),
    );
  }

  // Display-only: icon that matches each status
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

  // Requested -> Accepted -> Completed progress line (display only)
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
    final authService = AuthService();
    final bookingService = BookingService();
    final user = authService.currentUser;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Bookings'), backgroundColor: AppColors.primary, foregroundColor: Colors.white),
        body: const Center(child: Text('Please log in to view your bookings.')),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        title: const Text('My Bookings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      body: StreamBuilder<List<BookingModel>>(
        stream: bookingService.getCustomerBookings(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _BookingsSkeleton();
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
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
                          color: AppColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.calendar_today_outlined, size: 52, color: AppColors.accentTextOf(context)),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'No Bookings Yet',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimaryOf(context)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Browse our service providers on the home screen and book your first service appointment!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          int countOf(String s) => bookings.where((b) => b.status.toLowerCase() == s).length;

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
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      child: FadeSlideIn(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Your appointments',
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
                    final isPending = b.status.toLowerCase() == 'pending';
                    final location = [b.area, b.city].where((s) => s.isNotEmpty).join(', ');
                    final statusColor = _getStatusColor(b.status);

                    return FadeSlideIn(
                      key: ValueKey(b.id),
                      delayMs: (index * 60).clamp(0, 420),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AppColors.card(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.borderOf(context)),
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
                                  // Header: Provider name + Category + Status Badge
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 20,
                                              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                              child: const Icon(Icons.handyman, size: 20, color: AppColors.primary),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    b.providerName,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                  ),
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
                                          color: _getStatusBgColor(b.status),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(_getStatusIcon(b.status), size: 12, color: statusColor),
                                            const SizedBox(width: 4),
                                            Text(
                                              b.status,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: statusColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 12),
                                  _buildProgress(b.status),
                                  const SizedBox(height: 12),
                                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                  const SizedBox(height: 10),

                                  // Schedule details
                                  Row(
                                    children: [
                                      const Icon(Icons.calendar_month, size: 16, color: AppColors.primary),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Date: ${b.serviceDate}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      const Icon(Icons.access_time, size: 15, color: AppColors.textSecondary),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          b.timeSlot,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 6),

                                  Row(
                                    children: [
                                      const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${b.address}, $location',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                                        'Issue: ${b.problemDescription}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppColors.textPrimary),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 12),

                                  // Total price & actions (Wrap so it can never overflow)
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Text(
                                        'Total: ৳${b.totalPrice.toStringAsFixed(0)} (Cash)',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 15),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          PressScale(
                                            child: OutlinedButton.icon(
                                              onPressed: () {
                                                final chatId = ChatService().getChatId(b.customerId, b.providerId);
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) => ChatScreen(
                                                      chatId: chatId,
                                                      otherUserId: b.providerId,
                                                      otherUserName: b.providerName,
                                                      otherUserRole: 'Service Provider',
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
                                          if (isPending) ...[
                                            const SizedBox(width: 8),
                                            TextButton.icon(
                                              onPressed: () {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                    title: const Text('Cancel Booking?', style: TextStyle(fontWeight: FontWeight.bold)),
                                                    content: const Text('Are you sure you want to cancel this booking request?'),
                                                    actions: [
                                                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('No')),
                                                      ElevatedButton(
                                                        onPressed: () async {
                                                          Navigator.pop(ctx);
                                                          await bookingService.cancelBooking(b.id);
                                                        },
                                                        style: ElevatedButton.styleFrom(
                                                          backgroundColor: AppColors.error,
                                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                                        ),
                                                        child: const Text('Yes, Cancel', style: TextStyle(color: Colors.white)),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                              icon: const Icon(Icons.cancel_outlined, size: 15, color: AppColors.error),
                                              label: const Text('Cancel', style: TextStyle(color: AppColors.error, fontSize: 12)),
                                            ),
                                          ],
                                          if (b.status.toLowerCase() == 'completed') ...[
                                            const SizedBox(width: 8),
                                            StreamBuilder<bool>(
                                              stream: ReviewService().isBookingReviewedStream(b.id),
                                              builder: (context, revSnap) {
                                                final hasReviewed = revSnap.data ?? false;
                                                return PressScale(
                                                  child: ElevatedButton.icon(
                                                    onPressed: hasReviewed
                                                        ? null
                                                        : () => _showReviewDialog(context, b),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.amber.shade700,
                                                      foregroundColor: Colors.white,
                                                      disabledBackgroundColor: Colors.grey.shade300,
                                                      disabledForegroundColor: Colors.grey.shade600,
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                                      elevation: 0,
                                                    ),
                                                    icon: Icon(
                                                      hasReviewed ? Icons.check_circle : Icons.star_rate_rounded,
                                                      size: 15,
                                                      color: hasReviewed ? Colors.grey.shade600 : Colors.white,
                                                    ),
                                                    label: Text(
                                                      hasReviewed ? 'Reviewed' : 'Review',
                                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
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
