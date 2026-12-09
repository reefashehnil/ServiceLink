import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'notification_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const String adminUsername = 'admin327';
  static const String adminPassword = 'admin@327';

  User? get currentUser => _auth.currentUser;

  bool isAdmin(String input, String password) {
    return input.trim() == adminUsername && password == adminPassword;
  }

  // 1. Register Customer with City and Area
  Future<String?> registerCustomer({
    required String name,
    required String email,
    required String phone,
    required String address,
    required String city,
    required String area,
    required String password,
  }) async {
    try {
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      String uid = credential.user!.uid;

      // 1. Save in users collection (for login & auth check)
      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'role': 'customer',
        'isBlocked': false,
        'photoUrl': '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Save in dedicated customers collection
      await _firestore.collection('customers').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'isBlocked': false,
        'photoUrl': '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'An error occurred during registration.';
    } catch (e) {
      return e.toString();
    }
  }

  // 2. Register Service Provider with City and Area
  Future<String?> registerProvider({
    required String name,
    required String email,
    required String phone,
    required String city,
    required String area,
    required String experience,
    required String category,
    required String description,
    required double startingPrice,
    required String password,
  }) async {
    try {
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      String uid = credential.user!.uid;

      await _firestore.collection('users').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'role': 'provider',
        'isBlocked': false,
        'photoUrl': '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await _firestore.collection('providers').doc(uid).set({
        'uid': uid,
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'city': city.trim(),
        'area': area.trim(),
        'experience': experience.trim(),
        'category': category.trim(),
        'categories': [category.trim()],
        'description': description.trim(),
        'startingPrice': startingPrice,
        'isVerified': false,
        'rating': 0.0,
        'totalReviews': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'An error occurred during registration.';
    } catch (e) {
      return e.toString();
    }
  }

  // Ensure Admin account is authenticated in Firebase Auth
  Future<void> ensureAdminAuth() async {
    final user = _auth.currentUser;
    if (user != null && user.email == 'admin327@servicelink.com') return;

    try {
      await _auth.signInWithEmailAndPassword(
        email: 'admin327@servicelink.com',
        password: adminPassword,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'invalid-credential' || e.code == 'channel-error') {
        try {
          await _auth.createUserWithEmailAndPassword(
            email: 'admin327@servicelink.com',
            password: adminPassword,
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  // 3. Login
  Future<Map<String, dynamic>?> login({
    required String email,
    required String password,
  }) async {
    if (isAdmin(email, password)) {
      await ensureAdminAuth();
      return {'role': 'admin', 'name': 'Administrator'};
    }

    UserCredential credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    String uid = credential.user!.uid;

    DocumentSnapshot doc = await _firestore.collection('users').doc(uid).get();

    if (!doc.exists) {
      throw 'User account record not found in database.';
    }

    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    if (data['isBlocked'] == true) {
      await _auth.signOut();
      throw 'Your account has been suspended by the administrator.';
    }

    return data;
  }

  // 4. Forgot / Reset Password (Firebase Auth email reset link)
  Future<void> sendPasswordResetEmail(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      throw 'Please enter a valid email address.';
    }
    try {
      await _auth.sendPasswordResetEmail(email: trimmed);
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-email':
          throw 'That email address is not valid.';
        case 'user-not-found':
          throw 'No account found with that email address.';
        case 'too-many-requests':
          throw 'Too many requests. Please wait a few minutes and try again.';
        case 'network-request-failed':
          throw 'Network error. Please check your internet connection.';
        default:
          throw e.message ?? 'Could not send password reset email.';
      }
    }
  }

  Future<void> signOut() async {
    await NotificationService.instance.stopUserListeners();
    await _auth.signOut();
  }

  // Update Customer Profile
  Future<void> updateCustomerProfile({
    required String uid,
    required String name,
    required String phone,
    required String address,
    required String city,
    required String area,
    String? photoUrl,
  }) async {
    final updateData = <String, dynamic>{
      'name': name.trim(),
      'phone': phone.trim(),
      'address': address.trim(),
      'city': city.trim(),
      'area': area.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (photoUrl != null) {
      updateData['photoUrl'] = photoUrl;
    }

    final batch = _firestore.batch();
    batch.update(_firestore.collection('users').doc(uid), updateData);
    batch.update(_firestore.collection('customers').doc(uid), updateData);
    await batch.commit();
  }

  // Stream current user profile data
  Stream<DocumentSnapshot<Map<String, dynamic>>> getUserProfileStream(String uid) {
    return _firestore.collection('users').doc(uid).snapshots();
  }
}