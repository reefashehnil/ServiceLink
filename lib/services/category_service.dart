import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class CategoryModel {
  final String id;
  final String name;
  final String description;
  final int iconCodePoint;
  final bool isActive;

  CategoryModel({
    required this.id,
    required this.name,
    required this.description,
    required this.iconCodePoint,
    this.isActive = true,
  });

  IconData get icon => IconData(iconCodePoint, fontFamily: 'MaterialIcons');

  factory CategoryModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return CategoryModel(
      id: doc.id,
      name: data['name'] ?? '',
      description: data['description'] ?? '',
      iconCodePoint: data['iconCodePoint'] ?? Icons.category.codePoint,
      isActive: data['isActive'] ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
      'iconCodePoint': iconCodePoint,
      'isActive': isActive,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

class CategoryService {
  final CollectionReference _categoryCollection =
  FirebaseFirestore.instance.collection('categories');

  // Stream of all active categories (real-time updates)
  Stream<List<CategoryModel>> getCategoriesStream() {
    return _categoryCollection
        .orderBy('name')
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => CategoryModel.fromFirestore(doc))
        .toList());
  }

  // Add new category
  Future<void> addCategory({
    required String name,
    required String description,
    required int iconCodePoint,
  }) async {
    await _categoryCollection.add({
      'name': name.trim(),
      'description': description.trim(),
      'iconCodePoint': iconCodePoint,
      'isActive': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Update existing category
  Future<void> updateCategory({
    required String id,
    required String name,
    required String description,
    required int iconCodePoint,
  }) async {
    await _categoryCollection.doc(id).update({
      'name': name.trim(),
      'description': description.trim(),
      'iconCodePoint': iconCodePoint,
    });
  }

  // Delete category
  Future<void> deleteCategory(String id) async {
    await _categoryCollection.doc(id).delete();
  }
}