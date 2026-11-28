import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AdminService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Stream of all providers from Firestore (in-memory sorted so it never breaks on missing index or missing timestamps)
  Stream<List<Map<String, dynamic>>> getProvidersStream() {
    return _firestore
        .collection('providers')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
      list.sort((a, b) {
        final aTime = (a['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        final bTime = (b['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        return bTime.compareTo(aTime);
      });
      return list;
    });
  }

  // Stream of all customers from the dedicated customers collection
  // (also auto-syncs legacy customer records from users collection in the background)
  Stream<List<Map<String, dynamic>>> getCustomersStream() {
    _syncExistingCustomers();
    return _firestore
        .collection('customers')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
      list.sort((a, b) {
        final aTime = (a['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        final bTime = (b['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        return bTime.compareTo(aTime);
      });
      return list;
    });
  }

  // Ensures any customer created previously in 'users' is also populated in 'customers'
  Future<void> _syncExistingCustomers() async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('role', isEqualTo: 'customer')
          .get();
      for (final doc in snapshot.docs) {
        final custDoc =
            await _firestore.collection('customers').doc(doc.id).get();
        if (!custDoc.exists) {
          final data = doc.data();
          await _firestore.collection('customers').doc(doc.id).set({
            'uid': doc.id,
            'name': data['name'] ?? '',
            'email': data['email'] ?? '',
            'phone': data['phone'] ?? '',
            'address': data['address'] ?? '',
            'city': data['city'] ?? '',
            'area': data['area'] ?? '',
            'isBlocked': data['isBlocked'] ?? false,
            'photoUrl': data['photoUrl'] ?? '',
            'createdAt': data['createdAt'] ?? FieldValue.serverTimestamp(),
          });
        }
      }
    } catch (_) {}
  }

  // If no email is given, the login email is built from the phone number
  String _loginEmail(String? email, String phone) {
    if (email != null && email.trim().isNotEmpty) return email.trim();
    return '${phone.trim()}@servicelink.com';
  }

  // Admin creates a provider account with real Firebase Auth
  Future<String> createProviderByAdmin({
    required String name,
    String? email,
    required String phone,
    required String password,
    required String experience,
    required List<String> categories,
    required String description,
    required String city,
    required String area,
    required double startingPrice,
  }) async {
    final loginEmail = _loginEmail(email, phone);

    try {
      // 1. Create real Firebase Auth account
      final UserCredential credential =
          await _auth.createUserWithEmailAndPassword(
        email: loginEmail,
        password: password,
      );

      final String uid = credential.user!.uid;

      // 2. Save in users collection (no password stored)
      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': loginEmail,
        'phone': phone.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'role': 'provider',
        'isBlocked': false,
        'photoUrl': '',
        'createdByAdmin': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. Save in providers collection (same uid as the users document)
      await _firestore.collection('providers').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': loginEmail,
        'phone': phone.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'experience': experience.trim(),
        'categories': categories,
        'description': description.trim(),
        'startingPrice': startingPrice,
        'isVerified': true, // Auto-verified by admin
        'rating': 5.0,
        'totalReviews': 0,
        'createdByAdmin': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 4. Do NOT sign out here — the caller (admin dashboard) will sign back
      //    in with the admin credentials after showing the memo dialog.
      //    Signing out here would navigate away before the memo is displayed.
      return uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw 'This email/phone ($loginEmail) is already registered. Please use another email or phone.';
      } else if (e.code == 'weak-password') {
        throw 'Password is too weak. Please use at least 6 characters.';
      } else if (e.code == 'invalid-email') {
        throw 'The email ($loginEmail) format is invalid.';
      } else {
        throw e.message ?? e.toString();
      }
    } catch (e) {
      rethrow;
    }
  }

  // Admin creates a customer account with real Firebase Auth
  Future<String> createCustomerByAdmin({
    required String name,
    String? email,
    required String phone,
    required String password,
    required String address,
    required String city,
    required String area,
  }) async {
    final loginEmail = _loginEmail(email, phone);

    try {
      // 1. Create real Firebase Auth account
      final UserCredential credential =
          await _auth.createUserWithEmailAndPassword(
        email: loginEmail,
        password: password,
      );

      final String uid = credential.user!.uid;

      // 2. Save in users collection (for authentication & security checks)
      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': loginEmail,
        'phone': phone.trim(),
        'address': address.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'role': 'customer',
        'isBlocked': false,
        'photoUrl': '',
        'createdByAdmin': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. Save in dedicated customers collection
      await _firestore.collection('customers').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': loginEmail,
        'phone': phone.trim(),
        'address': address.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'isBlocked': false,
        'photoUrl': '',
        'createdByAdmin': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 4. Do NOT sign out here — the caller will re-sign-in admin after showing memo.
      return uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw 'This email/phone ($loginEmail) is already registered. Please use another email or phone.';
      } else if (e.code == 'weak-password') {
        throw 'Password is too weak. Please use at least 6 characters.';
      } else if (e.code == 'invalid-email') {
        throw 'The email ($loginEmail) format is invalid.';
      } else {
        throw e.message ?? e.toString();
      }
    } catch (e) {
      rethrow;
    }
  }

  // Admin verifies a provider
  Future<void> toggleProviderVerification(
      String providerId, bool currentStatus) async {
    await _firestore.collection('providers').doc(providerId).update({
      'isVerified': !currentStatus,
    });
  }

  // Admin blocks/unblocks a user or provider
  Future<void> toggleBlockStatus(String uid, bool currentStatus) async {
    final batch = _firestore.batch();
    batch.update(_firestore.collection('users').doc(uid), {
      'isBlocked': !currentStatus,
    });
    // Also update in customers collection if present
    batch.set(_firestore.collection('customers').doc(uid), {
      'isBlocked': !currentStatus,
    }, SetOptions(merge: true));
    await batch.commit();
  }

  // Delete a provider: removes BOTH documents together
  Future<void> deleteProvider(String uid) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('providers').doc(uid));
    batch.delete(_firestore.collection('users').doc(uid));
    await batch.commit();
  }

  // Delete a customer: removes BOTH documents together
  Future<void> deleteCustomer(String uid) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('customers').doc(uid));
    batch.delete(_firestore.collection('users').doc(uid));
    await batch.commit();
  }
}
