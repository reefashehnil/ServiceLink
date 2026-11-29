import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';

class ServiceItemModel {
  final String id;
  final String name;
  final String description;
  final double price;
  final String category;

  ServiceItemModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name.trim(),
      'description': description.trim(),
      'price': price,
      'category': category.trim(),
    };
  }

  factory ServiceItemModel.fromMap(Map<String, dynamic> map) {
    return ServiceItemModel(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      description: map['description'] ?? '',
      price: (map['price'] ?? 0.0).toDouble(),
      category: map['category'] ?? '',
    );
  }
}

class ProviderScheduleModel {
  final List<String> workingDays; // e.g. ['Monday', 'Tuesday', 'Wednesday', ...]
  final String startHour; // e.g. '09:00 AM'
  final String endHour; // e.g. '08:00 PM'
  final List<String> holidays; // e.g. ['2026-12-25', '2026-12-31']
  final bool isAvailableForEmergency;

  ProviderScheduleModel({
    required this.workingDays,
    required this.startHour,
    required this.endHour,
    required this.holidays,
    this.isAvailableForEmergency = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'workingDays': workingDays,
      'startHour': startHour,
      'endHour': endHour,
      'holidays': holidays,
      'isAvailableForEmergency': isAvailableForEmergency,
    };
  }

  factory ProviderScheduleModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return ProviderScheduleModel(
        workingDays: [
          'Saturday',
          'Sunday',
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
        ],
        startHour: '09:00 AM',
        endHour: '08:00 PM',
        holidays: [],
        isAvailableForEmergency: true,
      );
    }
    return ProviderScheduleModel(
      workingDays: (map['workingDays'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          ['Saturday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      startHour: map['startHour'] ?? '09:00 AM',
      endHour: map['endHour'] ?? '08:00 PM',
      holidays: (map['holidays'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      isAvailableForEmergency: map['isAvailableForEmergency'] ?? true,
    );
  }
}

class ProviderService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream single provider document
  Stream<DocumentSnapshot> getProviderStream(String providerId) {
    return _firestore.collection('providers').doc(providerId).snapshots();
  }

  // ---------- DOCUMENT / NID UPLOAD FOR VERIFICATION (OPTIONAL) ----------
  // Saves directly as compact Base64 in Firestore (same reliable approach as customer profile picture)
  Future<String> saveVerificationDocumentBase64({
    required String providerId,
    required String base64Image,
    required String docType, // 'nid' or 'certificate'
  }) async {
    final fieldName = docType == 'nid' ? 'nidDocumentUrl' : 'certificateDocumentUrl';
    final updates = {
      fieldName: base64Image,
      'documentUploadedAt': FieldValue.serverTimestamp(),
      'verificationStatus': 'pending_review',
    };
    await _firestore.collection('providers').doc(providerId).set(updates, SetOptions(merge: true));
    try {
      await _firestore.collection('users').doc(providerId).set(updates, SetOptions(merge: true));
    } catch (_) {}
    return base64Image;
  }

  Future<String> uploadVerificationDocument({
    required String providerId,
    required File file,
    required String docType, // 'nid' or 'certificate'
  }) async {
    final bytes = await file.readAsBytes();
    final base64String = base64Encode(bytes);
    return saveVerificationDocumentBase64(
      providerId: providerId,
      base64Image: base64String,
      docType: docType,
    );
  }

  // Remove document URL
  Future<void> removeVerificationDocument({
    required String providerId,
    required String docType,
  }) async {
    final fieldName = docType == 'nid' ? 'nidDocumentUrl' : 'certificateDocumentUrl';
    await _firestore.collection('providers').doc(providerId).set({
      fieldName: FieldValue.delete(),
    }, SetOptions(merge: true));
    try {
      await _firestore.collection('users').doc(providerId).set({
        fieldName: FieldValue.delete(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  // ---------- SERVICES MANAGEMENT (CRUD) ----------
  // Stream custom services list for this provider
  Stream<List<ServiceItemModel>> getServicesStream(String providerId) {
    return _firestore
        .collection('providers')
        .doc(providerId)
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) return [];
      final data = snapshot.data() as Map<String, dynamic>;
      final list = (data['services'] as List<dynamic>?) ?? [];
      return list.map((item) => ServiceItemModel.fromMap(Map<String, dynamic>.from(item))).toList();
    });
  }

  // Add a new individual service
  Future<void> addService({
    required String providerId,
    required String name,
    required String description,
    required double price,
    required String category,
  }) async {
    final serviceId = _firestore.collection('providers').doc().id;
    final newService = ServiceItemModel(
      id: serviceId,
      name: name,
      description: description,
      price: price,
      category: category,
    );

    final doc = await _firestore.collection('providers').doc(providerId).get();
    final data = doc.data() ?? {};
    final existing = List<Map<String, dynamic>>.from(data['services'] ?? []);
    existing.add(newService.toMap());

    // Also update startingPrice if lowest
    double startingPrice = (data['startingPrice'] ?? price).toDouble();
    if (price < startingPrice || startingPrice == 0.0) {
      startingPrice = price;
    }

    await _firestore.collection('providers').doc(providerId).update({
      'services': existing,
      'startingPrice': startingPrice,
    });
  }

  // Edit an existing individual service
  Future<void> updateService({
    required String providerId,
    required String serviceId,
    required String name,
    required String description,
    required double price,
    required String category,
  }) async {
    final doc = await _firestore.collection('providers').doc(providerId).get();
    final data = doc.data() ?? {};
    final existing = List<Map<String, dynamic>>.from(data['services'] ?? []);

    final index = existing.indexWhere((s) => s['id'] == serviceId);
    if (index != -1) {
      existing[index] = {
        'id': serviceId,
        'name': name.trim(),
        'description': description.trim(),
        'price': price,
        'category': category.trim(),
      };

      // Recalculate minimum starting price from all services
      double minPrice = price;
      for (var s in existing) {
        final p = (s['price'] as num?)?.toDouble() ?? 0.0;
        if (p > 0 && (minPrice == 0 || p < minPrice)) {
          minPrice = p;
        }
      }

      await _firestore.collection('providers').doc(providerId).update({
        'services': existing,
        'startingPrice': minPrice,
      });
    }
  }

  // Delete an individual service
  Future<void> deleteService({
    required String providerId,
    required String serviceId,
  }) async {
    final doc = await _firestore.collection('providers').doc(providerId).get();
    final data = doc.data() ?? {};
    final existing = List<Map<String, dynamic>>.from(data['services'] ?? []);

    existing.removeWhere((s) => s['id'] == serviceId);

    double minPrice = (data['startingPrice'] ?? 0.0).toDouble();
    if (existing.isNotEmpty) {
      minPrice = (existing.first['price'] as num?)?.toDouble() ?? 0.0;
      for (var s in existing) {
        final p = (s['price'] as num?)?.toDouble() ?? 0.0;
        if (p < minPrice) minPrice = p;
      }
    }

    await _firestore.collection('providers').doc(providerId).update({
      'services': existing,
      'startingPrice': minPrice,
    });
  }

  // ---------- SCHEDULE MANAGEMENT ----------
  // Stream schedule
  Stream<ProviderScheduleModel> getScheduleStream(String providerId) {
    return _firestore.collection('providers').doc(providerId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) {
        return ProviderScheduleModel.fromMap(null);
      }
      final data = doc.data() as Map<String, dynamic>;
      return ProviderScheduleModel.fromMap(data['schedule'] as Map<String, dynamic>?);
    });
  }

  // Save/update schedule
  Future<void> updateSchedule({
    required String providerId,
    required ProviderScheduleModel schedule,
  }) async {
    await _firestore.collection('providers').doc(providerId).update({
      'schedule': schedule.toMap(),
    });
  }

  // Add a holiday date string (e.g. '2026-12-25')
  Future<void> addHoliday({
    required String providerId,
    required String holidayDate,
  }) async {
    final doc = await _firestore.collection('providers').doc(providerId).get();
    final data = doc.data() ?? {};
    final scheduleMap = Map<String, dynamic>.from(data['schedule'] ?? {});
    final holidays = List<String>.from(scheduleMap['holidays'] ?? []);

    if (!holidays.contains(holidayDate)) {
      holidays.add(holidayDate);
      scheduleMap['holidays'] = holidays;
      await _firestore.collection('providers').doc(providerId).update({
        'schedule': scheduleMap,
      });
    }
  }

  // Remove holiday date
  Future<void> removeHoliday({
    required String providerId,
    required String holidayDate,
  }) async {
    final doc = await _firestore.collection('providers').doc(providerId).get();
    final data = doc.data() ?? {};
    final scheduleMap = Map<String, dynamic>.from(data['schedule'] ?? {});
    final holidays = List<String>.from(scheduleMap['holidays'] ?? []);

    holidays.remove(holidayDate);
    scheduleMap['holidays'] = holidays;
    await _firestore.collection('providers').doc(providerId).update({
      'schedule': scheduleMap,
    });
  }
}
