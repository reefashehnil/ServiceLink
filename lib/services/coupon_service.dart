import 'package:cloud_firestore/cloud_firestore.dart';

class CouponModel {
  final String id;
  final String code;
  final double discountPercent; // e.g. 15 for 15%
  final double maxDiscount; // Max discount in BDT, e.g. 200
  final double minOrderAmount; // Minimum booking price to apply, e.g. 500
  final bool isActive;
  final DateTime? expiryDate;
  final DateTime? createdAt;

  CouponModel({
    required this.id,
    required this.code,
    required this.discountPercent,
    required this.maxDiscount,
    required this.minOrderAmount,
    this.isActive = true,
    this.expiryDate,
    this.createdAt,
  });

  factory CouponModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return CouponModel(
      id: doc.id,
      code: data['code'] ?? '',
      discountPercent: (data['discountPercent'] ?? 0.0).toDouble(),
      maxDiscount: (data['maxDiscount'] ?? 0.0).toDouble(),
      minOrderAmount: (data['minOrderAmount'] ?? 0.0).toDouble(),
      isActive: data['isActive'] ?? true,
      expiryDate: (data['expiryDate'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code': code.toUpperCase().trim(),
      'discountPercent': discountPercent,
      'maxDiscount': maxDiscount,
      'minOrderAmount': minOrderAmount,
      'isActive': isActive,
      'expiryDate': expiryDate != null ? Timestamp.fromDate(expiryDate!) : null,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

class CouponService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream all coupons for admin
  Stream<List<CouponModel>> getCouponsStream() {
    return _firestore
        .collection('coupons')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => CouponModel.fromFirestore(doc)).toList());
  }

  // Create new coupon
  Future<void> createCoupon({
    required String code,
    required double discountPercent,
    required double maxDiscount,
    required double minOrderAmount,
    required DateTime? expiryDate,
  }) async {
    final cleanCode = code.toUpperCase().trim();
    await _firestore.collection('coupons').doc(cleanCode).set({
      'code': cleanCode,
      'discountPercent': discountPercent,
      'maxDiscount': maxDiscount,
      'minOrderAmount': minOrderAmount,
      'isActive': true,
      'expiryDate': expiryDate != null ? Timestamp.fromDate(expiryDate) : null,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Toggle active status
  Future<void> toggleCouponStatus(String code, bool currentStatus) async {
    await _firestore.collection('coupons').doc(code).update({
      'isActive': !currentStatus,
    });
  }

  // Delete coupon
  Future<void> deleteCoupon(String code) async {
    await _firestore.collection('coupons').doc(code).delete();
  }

  // Validate coupon for customer checkout
  Future<Map<String, dynamic>> validateAndApplyCoupon({
    required String code,
    required double totalPrice,
  }) async {
    final cleanCode = code.toUpperCase().trim();
    if (cleanCode.isEmpty) {
      return {'isValid': false, 'message': 'Please enter a coupon code'};
    }

    final doc = await _firestore.collection('coupons').doc(cleanCode).get();
    if (!doc.exists) {
      return {'isValid': false, 'message': 'Coupon code "$cleanCode" is invalid.'};
    }

    final data = doc.data()!;
    final isActive = data['isActive'] ?? true;
    if (!isActive) {
      return {'isValid': false, 'message': 'This coupon is no longer active.'};
    }

    final expiryTimestamp = data['expiryDate'] as Timestamp?;
    if (expiryTimestamp != null && expiryTimestamp.toDate().isBefore(DateTime.now())) {
      return {'isValid': false, 'message': 'This coupon has expired.'};
    }

    final minOrder = (data['minOrderAmount'] ?? 0.0).toDouble();
    if (totalPrice < minOrder) {
      return {
        'isValid': false,
        'message': 'Minimum booking amount for this coupon is ৳${minOrder.toStringAsFixed(0)}.',
      };
    }

    final discountPercent = (data['discountPercent'] ?? 0.0).toDouble();
    final maxDiscount = (data['maxDiscount'] ?? 0.0).toDouble();

    double calculatedDiscount = (totalPrice * discountPercent) / 100.0;
    if (maxDiscount > 0 && calculatedDiscount > maxDiscount) {
      calculatedDiscount = maxDiscount;
    }

    return {
      'isValid': true,
      'discountAmount': calculatedDiscount,
      'code': cleanCode,
      'discountPercent': discountPercent,
      'message': 'Coupon applied! ৳${calculatedDiscount.toStringAsFixed(0)} saved.',
    };
  }
}
