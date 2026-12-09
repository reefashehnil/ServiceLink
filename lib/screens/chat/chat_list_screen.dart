import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import 'chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  final bool isProvider;

  // Set to false when this screen is shown inside another screen that
  // already has its own app bar (for example the provider dashboard).
  final bool showAppBar;

  const ChatListScreen({
    super.key,
    this.isProvider = false,
    this.showAppBar = true,
  });

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final dt = timestamp.toDate();
    final now = DateTime.now();
    final difference = now.difference(dt);

    if (difference.inDays == 0) {
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else {
      return '${dt.day}/${dt.month}/${dt.year}';
    }
  }

  PreferredSizeWidget? _appBar() {
    if (!showAppBar) return null;
    return AppBar(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      title: const Text('Messages', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();
    final chatService = ChatService();
    final currentUser = authService.currentUser;

    if (currentUser == null) {
      return Scaffold(
        appBar: showAppBar
            ? AppBar(
                title: const Text('Messages'),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              )
            : null,
        body: const Center(child: Text('Please log in to view your messages.')),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: _appBar(),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: chatService.getUserConversationsStream(
          userId: currentUser.uid,
          isProvider: isProvider,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _ChatListSkeleton();
          }

          final chats = snapshot.data ?? [];

          if (chats.isEmpty) {
            return Center(
              child: FadeSlideIn(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.chat_bubble_outline, size: 52, color: AppColors.accentTextOf(context)),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'No Messages Yet',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimaryOf(context)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isProvider
                            ? 'Messages from customers requesting your services will appear here.'
                            : 'You have not started any conversations with service providers yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondaryOf(context)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final chat = chats[index];
              final otherName = isProvider
                  ? (chat['customerName'] ?? 'Customer')
                  : (chat['providerName'] ?? 'Service Provider');
              final otherId = isProvider
                  ? (chat['customerId'] ?? '')
                  : (chat['providerId'] ?? '');
              final otherRole = isProvider ? 'Customer' : 'Service Provider';
              final lastMsg = chat['lastMessage'] ?? '';
              final timeStr = _formatTime(chat['lastMessageTime'] as Timestamp?);

              final unreadCount = isProvider
                  ? (chat['unreadForProvider'] as num? ?? 0).toInt()
                  : (chat['unreadForCustomer'] as num? ?? 0).toInt();
              final hasUnread = unreadCount > 0;

              return FadeSlideIn(
                key: ValueKey(chat['id'] ?? index),
                delayMs: (index * 50).clamp(0, 350),
                child: PressScale(
                  scale: 0.98,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: hasUnread
                          ? (AppColors.isDark(context)
                              ? AppColors.primary.withValues(alpha: 0.22)
                              : const Color(0xFFF0F8FC))
                          : AppColors.card(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: hasUnread
                            ? AppColors.primary.withValues(alpha: 0.35)
                            : AppColors.borderOf(context),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                chatId: chat['chatId'] ?? '',
                                otherUserId: otherId,
                                otherUserName: otherName,
                                otherUserRole: otherRole,
                                customerId: chat['customerId'] ?? '',
                                customerName: chat['customerName'] ?? '',
                                providerId: chat['providerId'] ?? '',
                                providerName: chat['providerName'] ?? '',
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Stack(
                                children: [
                                  Container(
                                    width: 50,
                                    height: 50,
                                    decoration: BoxDecoration(
                                      gradient: hasUnread
                                          ? AppGradients.button
                                          : LinearGradient(
                                              colors: [
                                                AppColors.primary.withValues(alpha: 0.12),
                                                AppColors.secondary.withValues(alpha: 0.2),
                                              ],
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 19,
                                        color: hasUnread ? Colors.white : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  if (hasUnread)
                                    Positioned(
                                      right: 0,
                                      top: 0,
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          color: AppColors.error,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      otherName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: hasUnread ? FontWeight.bold : FontWeight.w600,
                                        fontSize: 15,
                                        color: AppColors.textPrimaryOf(context),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      lastMsg,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                                        color: hasUnread ? AppColors.textPrimary : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    timeStr,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                                      color: hasUnread ? AppColors.primary : AppColors.textSecondary,
                                    ),
                                  ),
                                  if (hasUnread) ...[
                                    const SizedBox(height: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        gradient: AppGradients.button,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        unreadCount > 9 ? '9+' : '$unreadCount',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------- Loading skeleton (visual only) ----------

class _ChatListSkeleton extends StatelessWidget {
  const _ChatListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: 5,
        itemBuilder: (_, __) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Row(
            children: [
              SkeletonBox(width: 50, height: 50, radius: 25),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 13),
                    SizedBox(height: 8),
                    SkeletonBox(height: 11),
                  ],
                ),
              ),
              SizedBox(width: 12),
              SkeletonBox(width: 36, height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
