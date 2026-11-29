import 'package:cloud_firestore/cloud_firestore.dart';

class ReviewModel {
  final String id;
  final String bookingId;
  final String customerId;
  final String customerName;
  final String providerId;
  final double rating;
  final String comment;
  final DateTime? createdAt;
  final String? reply;
  final DateTime? repliedAt;

  ReviewModel({
    required this.id,
    required this.bookingId,
    required this.customerId,
    required this.customerName,
    required this.providerId,
    required this.rating,
    required this.comment,
    this.createdAt,
    this.reply,
    this.repliedAt,
  });

  factory ReviewModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ReviewModel(
      id: doc.id,
      bookingId: data['bookingId'] ?? '',
      customerId: data['customerId'] ?? '',
      customerName: data['customerName'] ?? 'Customer',
      providerId: data['providerId'] ?? '',
      rating: (data['rating'] ?? 5.0).toDouble(),
      comment: data['comment'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      reply: data['reply'],
      repliedAt: (data['repliedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class ReviewService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Add review and recalculate provider average rating
  Future<void> submitReview({
    required String bookingId,
    required String customerId,
    required String customerName,
    required String providerId,
    required double rating,
    required String comment,
  }) async {
    final reviewRef = _firestore.collection('reviews').doc(bookingId);

    await reviewRef.set({
      'id': bookingId,
      'bookingId': bookingId,
      'customerId': customerId,
      'customerName': customerName,
      'providerId': providerId,
      'rating': rating,
      'comment': comment.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Mark booking as reviewed
    await _firestore.collection('bookings').doc(bookingId).update({
      'hasReviewed': true,
      'reviewRating': rating,
    });

    // Recalculate provider aggregate rating
    try {
      final reviewsSnap = await _firestore
          .collection('reviews')
          .where('providerId', isEqualTo: providerId)
          .get();

      if (reviewsSnap.docs.isNotEmpty) {
        double sum = 0;
        for (var doc in reviewsSnap.docs) {
          sum += (doc.data()['rating'] as num?)?.toDouble() ?? 5.0;
        }
        final avg = sum / reviewsSnap.docs.length;
        final roundedAvg = double.parse(avg.toStringAsFixed(1));

        await _firestore.collection('providers').doc(providerId).update({
          'rating': roundedAvg,
          'totalReviews': reviewsSnap.docs.length,
        });
      }
    } catch (_) {}
  }

  // Stream reviews for a provider
  Stream<List<ReviewModel>> getProviderReviews(String providerId) {
    return _firestore
        .collection('reviews')
        .where('providerId', isEqualTo: providerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => ReviewModel.fromFirestore(doc)).toList();
      list.sort((a, b) {
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return b.createdAt!.compareTo(a.createdAt!);
      });
      return list;
    });
  }

  // Check if a booking was already reviewed
  Stream<bool> isBookingReviewedStream(String bookingId) {
    return _firestore.collection('reviews').doc(bookingId).snapshots().map((doc) => doc.exists);
  }

  // Provider reply to a review
  Future<void> replyToReview({
    required String reviewId,
    required String reply,
  }) async {
    await _firestore.collection('reviews').doc(reviewId).update({
      'reply': reply.trim(),
      'repliedAt': FieldValue.serverTimestamp(),
    });
  }

  // Delete/clear provider reply
  Future<void> deleteReviewReply(String reviewId) async {
    await _firestore.collection('reviews').doc(reviewId).update({
      'reply': FieldValue.delete(),
      'repliedAt': FieldValue.delete(),
    });
  }
}
