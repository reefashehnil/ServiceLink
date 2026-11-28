import 'package:cloud_firestore/cloud_firestore.dart';

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Generates a consistent chatId for a customer and a provider
  String getChatId(String customerId, String providerId) {
    return '${customerId}_$providerId';
  }

  // Sends a message and updates the top-level chat document with unread counters
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String senderName,
    required String receiverId,
    required String receiverName,
    required String customerId,
    required String customerName,
    required String providerId,
    required String providerName,
    required String text,
  }) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) return;

    final chatDocRef = _firestore.collection('chats').doc(chatId);
    final messagesColRef = chatDocRef.collection('messages');

    final isSenderCustomer = (senderId == customerId);

    // 1. Update or create the main conversation metadata
    await chatDocRef.set({
      'chatId': chatId,
      'customerId': customerId,
      'customerName': customerName,
      'providerId': providerId,
      'providerName': providerName,
      'lastMessage': trimmedText,
      'lastMessageTime': FieldValue.serverTimestamp(),
      'lastSenderId': senderId,
      // If customer sent it, it's new/unread for provider; if provider sent it, it's new/unread for customer
      'unreadForProvider': isSenderCustomer ? FieldValue.increment(1) : 0,
      'unreadForCustomer': isSenderCustomer ? 0 : FieldValue.increment(1),
    }, SetOptions(merge: true));

    // 2. Add the message to the subcollection with isRead: false
    await messagesColRef.add({
      'senderId': senderId,
      'senderName': senderName,
      'receiverId': receiverId,
      'receiverName': receiverName,
      'text': trimmedText,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Mark all unread messages in a chat as read
  Future<void> markChatAsRead({
    required String chatId,
    required String currentUserId,
    required bool isProvider,
  }) async {
    final chatDocRef = _firestore.collection('chats').doc(chatId);

    // 1. Reset the conversation unread counter for this user
    await chatDocRef.set({
      if (isProvider) 'unreadForProvider': 0 else 'unreadForCustomer': 0,
    }, SetOptions(merge: true));

    // 2. Mark incoming messages from the other user as read
    try {
      final unreadDocs = await chatDocRef
          .collection('messages')
          .where('receiverId', isEqualTo: currentUserId)
          .where('isRead', isEqualTo: false)
          .get();

      if (unreadDocs.docs.isNotEmpty) {
        final batch = _firestore.batch();
        for (final doc in unreadDocs.docs) {
          batch.update(doc.reference, {'isRead': true});
        }
        await batch.commit();
      }
    } catch (_) {}
  }

  // Real-time stream of messages for a specific conversation, sorted by time
  Stream<List<Map<String, dynamic>>> getMessagesStream(String chatId) {
    return _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .snapshots()
        .map((snapshot) {
      final messages = snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();

      // Sort in-memory to prevent missing Firestore composite index issues
      messages.sort((a, b) {
        final timeA = (a['createdAt'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        final timeB = (b['createdAt'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        return timeA.compareTo(timeB); // Oldest first, newest at the bottom
      });

      return messages;
    });
  }

  // Real-time stream of all conversations for a user (Customer or Provider)
  Stream<List<Map<String, dynamic>>> getUserConversationsStream({
    required String userId,
    required bool isProvider,
  }) {
    final query = isProvider
        ? _firestore.collection('chats').where('providerId', isEqualTo: userId)
        : _firestore.collection('chats').where('customerId', isEqualTo: userId);

    return query.snapshots().map((snapshot) {
      final chats = snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();

      // Sort in-memory by lastMessageTime descending (most recent first)
      chats.sort((a, b) {
        final timeA = (a['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        final timeB = (b['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
        return timeB.compareTo(timeA);
      });

      return chats;
    });
  }

  // Real-time stream of total unread count for a user across all chats
  Stream<int> getTotalUnreadCountStream({
    required String userId,
    required bool isProvider,
  }) {
    return getUserConversationsStream(userId: userId, isProvider: isProvider).map((chats) {
      int total = 0;
      for (final chat in chats) {
        final count = isProvider
            ? (chat['unreadForProvider'] as num? ?? 0).toInt()
            : (chat['unreadForCustomer'] as num? ?? 0).toInt();
        total += count;
      }
      return total;
    });
  }
}
