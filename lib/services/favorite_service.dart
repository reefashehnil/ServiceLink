import 'package:cloud_firestore/cloud_firestore.dart';

class FavoriteService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream checking if a specific provider is favorited by the customer
  Stream<bool> isFavoriteStream({required String customerId, required String providerId}) {
    if (customerId.isEmpty || providerId.isEmpty) return Stream.value(false);

    return _firestore
        .collection('favorites')
        .doc('${customerId}_$providerId')
        .snapshots()
        .map((doc) => doc.exists);
  }

  // Toggle favorite status (Add if not exists, Remove if exists)
  Future<bool> toggleFavorite({
    required String customerId,
    required String providerId,
    required Map<String, dynamic> providerData,
  }) async {
    final docRef = _firestore.collection('favorites').doc('${customerId}_$providerId');
    final doc = await docRef.get();

    if (doc.exists) {
      await docRef.delete();
      return false; // Removed
    } else {
      await docRef.set({
        'id': '${customerId}_$providerId',
        'customerId': customerId,
        'providerId': providerId,
        'providerName': providerData['name'] ?? 'Provider',
        'providerCategory': (providerData['categories'] is List && (providerData['categories'] as List).isNotEmpty)
            ? providerData['categories'][0]
            : (providerData['category'] ?? 'General'),
        'startingPrice': (providerData['startingPrice'] ?? 0.0).toDouble(),
        'rating': (providerData['rating'] ?? 5.0).toDouble(),
        'city': providerData['city'] ?? '',
        'area': providerData['area'] ?? '',
        'isVerified': providerData['isVerified'] == true,
        'providerData': providerData,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true; // Added
    }
  }

  // Stream of all favorites for a customer
  Stream<List<Map<String, dynamic>>> getCustomerFavorites(String customerId) {
    return _firestore
        .collection('favorites')
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => doc.data()).toList();
      return list;
    });
  }
}
