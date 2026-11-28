import 'package:cloud_firestore/cloud_firestore.dart';

class ComplaintService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Submit a complaint about a provider
  Future<void> submitComplaint({
    required String reportedByUserId,
    required String reportedByUserName,
    required String reportedUserRole,
    required String providerId,
    required String providerName,
    required String reason,
    required String details,
  }) async {
    await _firestore.collection('complaints').add({
      'reportedByUserId': reportedByUserId,
      'reportedByUserName': reportedByUserName,
      'reportedUserRole': reportedUserRole,
      'providerId': providerId,
      'providerName': providerName,
      'reason': reason,
      'details': details.trim(),
      'status': 'Pending', // Pending, Reviewed, Resolved, Dismissed
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Stream complaints for Admin
  Stream<List<Map<String, dynamic>>> getComplaintsStream() {
    return _firestore
        .collection('complaints')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final data = doc.data();
              data['id'] = doc.id;
              return data;
            }).toList());
  }

  // Admin updates complaint status
  Future<void> updateComplaintStatus(String complaintId, String status) async {
    await _firestore.collection('complaints').doc(complaintId).update({
      'status': status,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }
}
