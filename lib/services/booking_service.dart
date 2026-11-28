import 'package:cloud_firestore/cloud_firestore.dart';

class BookingModel {
  final String id;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String providerId;
  final String providerName;
  final String category;
  final String serviceDate;
  final String timeSlot;
  final String address;
  final String city;
  final String area;
  final String problemDescription;
  final bool isEmergency;
  final double totalPrice;
  final String? couponCode;
  final double discountAmount;
  final String status; // 'Pending', 'Accepted', 'Completed', 'Cancelled'
  final DateTime? createdAt;

  BookingModel({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.providerId,
    required this.providerName,
    required this.category,
    required this.serviceDate,
    required this.timeSlot,
    required this.address,
    required this.city,
    required this.area,
    required this.problemDescription,
    required this.isEmergency,
    required this.totalPrice,
    this.couponCode,
    this.discountAmount = 0.0,
    required this.status,
    this.createdAt,
  });

  factory BookingModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final timestamp = data['createdAt'] as Timestamp?;
    return BookingModel(
      id: doc.id,
      customerId: data['customerId'] ?? '',
      customerName: data['customerName'] ?? '',
      customerPhone: data['customerPhone'] ?? '',
      providerId: data['providerId'] ?? '',
      providerName: data['providerName'] ?? '',
      category: data['category'] ?? '',
      serviceDate: data['serviceDate'] ?? '',
      timeSlot: data['timeSlot'] ?? '',
      address: data['address'] ?? '',
      city: data['city'] ?? '',
      area: data['area'] ?? '',
      problemDescription: data['problemDescription'] ?? '',
      isEmergency: data['isEmergency'] ?? false,
      totalPrice: (data['totalPrice'] ?? 0.0).toDouble(),
      couponCode: data['couponCode'],
      discountAmount: (data['discountAmount'] ?? 0.0).toDouble(),
      status: data['status'] ?? 'Pending',
      createdAt: timestamp?.toDate(),
    );
  }
}

class BookingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Create a new booking
  Future<String> createBooking({
    required String customerId,
    required String customerName,
    required String customerPhone,
    required String providerId,
    required String providerName,
    required String category,
    required String serviceDate,
    required String timeSlot,
    required String address,
    required String city,
    required String area,
    required String problemDescription,
    required bool isEmergency,
    required double totalPrice,
    String? couponCode,
    double discountAmount = 0.0,
  }) async {
    final docRef = _firestore.collection('bookings').doc();

    await docRef.set({
      'bookingId': docRef.id,
      'customerId': customerId,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'providerId': providerId,
      'providerName': providerName,
      'category': category,
      'serviceDate': serviceDate,
      'timeSlot': timeSlot,
      'address': address,
      'city': city,
      'area': area,
      'problemDescription': problemDescription,
      'isEmergency': isEmergency,
      'totalPrice': totalPrice,
      'couponCode': couponCode,
      'discountAmount': discountAmount,
      'paymentMethod': 'Cash on Service',
      'status': 'Pending',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return docRef.id;
  }

  // Stream of bookings for a specific customer
  Stream<List<BookingModel>> getCustomerBookings(String customerId) {
    return _firestore
        .collection('bookings')
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => BookingModel.fromFirestore(doc))
          .toList();
      // Sort in memory by createdAt descending to avoid composite index requirement
      list.sort((a, b) {
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return b.createdAt!.compareTo(a.createdAt!);
      });
      return list;
    });
  }

  // Customer cancels a pending booking
  Future<void> cancelBooking(String bookingId) async {
    await _firestore.collection('bookings').doc(bookingId).update({
      'status': 'Cancelled',
    });
  }

  // Stream of bookings for a specific provider
  Stream<List<BookingModel>> getProviderBookings(String providerId) {
    return _firestore
        .collection('bookings')
        .where('providerId', isEqualTo: providerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => BookingModel.fromFirestore(doc))
          .toList();
      // Sort in memory by createdAt descending to avoid composite index requirement
      list.sort((a, b) {
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return b.createdAt!.compareTo(a.createdAt!);
      });
      return list;
    });
  }

  // Provider updates booking status ('Accepted', 'Completed', 'Cancelled')
  Future<void> updateBookingStatus(String bookingId, String newStatus) async {
    await _firestore.collection('bookings').doc(bookingId).update({
      'status': newStatus,
    });
  }
}
