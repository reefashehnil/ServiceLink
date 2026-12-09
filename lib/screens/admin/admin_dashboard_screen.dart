import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../services/category_service.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import '../../services/complaint_service.dart';
import '../../services/coupon_service.dart';
import '../../widgets/printable_memo_dialog.dart';
import '../auth/login_screen.dart';

// ---------------------------------------------------------------------------
// Visual constants (UI only) - same look as the rest of the app:
// light background, white rounded cards, primary -> secondary gradient.
// ---------------------------------------------------------------------------
const LinearGradient _kBtnGradient = LinearGradient(
  colors: [AppColors.primary, AppColors.secondary],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
const LinearGradient _kDarkGradient = LinearGradient(
  colors: [Color(0xFF1E293B), Color(0xFF334155)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
const Color _kLine = Color(0xFFE2E8F0);

List<BoxShadow> get _kCardShadow => [
      BoxShadow(
        color: AppColors.primary.withValues(alpha: 0.06),
        blurRadius: 14,
        offset: const Offset(0, 5),
      ),
    ];

InputDecoration _deco(String label, {String? hint, IconData? icon}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: TextStyle(color: AppColors.textSecondary.withValues(alpha: 0.7), fontSize: 13),
    prefixIcon: icon == null ? null : Icon(icon, size: 20, color: AppColors.primary),
    filled: true,
    fillColor: const Color(0xFFF8FAFC),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: b(_kLine),
    enabledBorder: b(_kLine),
    focusedBorder: b(AppColors.primary, 1.8),
  );
}

ButtonStyle get _primaryBtn => ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

Widget _dialogTitle(IconData icon, String text) {
  return Row(
    children: [
      Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          gradient: _kBtnGradient,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
    ],
  );
}

Widget _pill(String text, Color fg, Color bg) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.bold)),
  );
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentTabIndex = 0;
  String _complaintFilter = 'All';

  final CategoryService _categoryService = CategoryService();
  final AdminService _adminService = AdminService();
  final AuthService _authService = AuthService();
  final CouponService _couponService = CouponService();
  final ComplaintService _complaintService = ComplaintService();

  @override
  void initState() {
    super.initState();
    _authService.ensureAdminAuth();
  }

  IconData _getAutomaticIcon(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('ac') || lower.contains('air') || lower.contains('cool')) {
      return Icons.ac_unit;
    } else if (lower.contains('electr') || lower.contains('wire') || lower.contains('switch')) {
      return Icons.bolt;
    } else if (lower.contains('clean') || lower.contains('wash') || lower.contains('maid')) {
      return Icons.cleaning_services;
    } else if (lower.contains('plumb') || lower.contains('pipe') || lower.contains('leak') || lower.contains('water')) {
      return Icons.plumbing;
    } else if (lower.contains('computer') || lower.contains('laptop') || lower.contains('pc') || lower.contains('it')) {
      return Icons.computer;
    } else if (lower.contains('tutor') || lower.contains('teach') || lower.contains('study') || lower.contains('coach')) {
      return Icons.school;
    } else if (lower.contains('mechanic') || lower.contains('car') || lower.contains('bike') || lower.contains('vehicle')) {
      return Icons.car_repair;
    } else if (lower.contains('paint') || lower.contains('color')) {
      return Icons.format_paint;
    } else if (lower.contains('carpenter') || lower.contains('wood') || lower.contains('furniture')) {
      return Icons.carpenter;
    } else if (lower.contains('pest') || lower.contains('bug') || lower.contains('termite')) {
      return Icons.pest_control;
    } else if (lower.contains('shift') || lower.contains('move') || lower.contains('pack')) {
      return Icons.local_shipping;
    } else if (lower.contains('appliance') || lower.contains('tv') || lower.contains('fridge')) {
      return Icons.tv;
    } else if (lower.contains('cctv') || lower.contains('security') || lower.contains('lock')) {
      return Icons.security;
    } else {
      return Icons.home_repair_service;
    }
  }

  // Shared look for every AlertDialog in this screen
  static final RoundedRectangleBorder _dialogShape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
  static const EdgeInsets _titlePad = EdgeInsets.fromLTRB(22, 22, 22, 8);
  static const EdgeInsets _contentPad = EdgeInsets.fromLTRB(22, 10, 22, 4);
  static const EdgeInsets _actionsPad = EdgeInsets.fromLTRB(16, 8, 16, 16);
  static const EdgeInsets _dialogInset = EdgeInsets.symmetric(horizontal: 16, vertical: 24);

  // ==================== CATEGORIES TAB ====================

  void _showCategoryDialog({CategoryModel? categoryToEdit}) {
    final nameController = TextEditingController(text: categoryToEdit?.name ?? '');
    final descController = TextEditingController(text: categoryToEdit?.description ?? '');
    bool isEditing = (categoryToEdit != null);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          insetPadding: _dialogInset,
          titlePadding: _titlePad,
          contentPadding: _contentPad,
          actionsPadding: _actionsPad,
          shape: _dialogShape,
          title: _dialogTitle(
            isEditing ? Icons.edit_rounded : Icons.add_circle_outline_rounded,
            isEditing ? 'Edit Category' : 'Add New Category',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  autofocus: true,
                  decoration: _deco('Category Name', hint: 'e.g. AC Fixing, House Cleaning', icon: Icons.category_outlined),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: descController,
                  maxLines: 3,
                  decoration: _deco('Description', hint: 'Describe this service category...'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final desc = descController.text.trim();
                if (name.isEmpty) return;

                final autoIcon = _getAutomaticIcon(name);
                Navigator.pop(context);

                if (isEditing) {
                  await _categoryService.updateCategory(
                    id: categoryToEdit.id,
                    name: name,
                    description: desc,
                    iconCodePoint: autoIcon.codePoint,
                  );
                } else {
                  await _categoryService.addCategory(
                    name: name,
                    description: desc,
                    iconCodePoint: autoIcon.codePoint,
                  );
                }
              },
              style: _primaryBtn,
              child: Text(isEditing ? 'Save' : 'Add'),
            ),
          ],
        );
      },
    );
  }

  void _showCategoryDetails(CategoryModel category) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(context).viewPadding.bottom),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _kLine,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Category Header
              _FadeIn(
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: _kBtnGradient,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(category.icon, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                          ),
                          if (category.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              category.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              const Divider(height: 1, color: _kLine),
              const SizedBox(height: 14),

              // Providers section header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Providers in this Category',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _adminService.getProvidersStream(),
                    builder: (context, snapshot) {
                      final all = snapshot.data ?? [];
                      final count = all.where((p) {
                        final cats = (p['categories'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
                            [(p['category'] ?? '')];
                        return cats.contains(category.name);
                      }).length;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: _kBtnGradient,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$count Providers',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Stream of Providers under this Category
              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _adminService.getProvidersStream(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const _SkeletonList(count: 3, height: 66, radius: 14);
                    }

                    final all = snapshot.data ?? [];
                    final matchingProviders = all.where((p) {
                      final cats = (p['categories'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
                          [(p['category'] ?? '')];
                      return cats.contains(category.name);
                    }).toList();

                    if (matchingProviders.isEmpty) {
                      return const _EmptyBox(
                        icon: Icons.handyman_outlined,
                        title: 'No providers in this category yet',
                        message: 'Create or assign a provider to this category from the Providers tab.',
                      );
                    }

                    return ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: matchingProviders.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = matchingProviders[index];
                        final isVerified = (p['isVerified'] == true);
                        final location = '${p['area'] ?? ''}, ${p['city'] ?? ''}'.trim().replaceAll(RegExp(r'^,\s*|,\s*$'), '');
                        final price = p['startingPrice'] ?? 0;

                        return _FadeIn(
                          key: ValueKey(p['id'] ?? index),
                          delayMs: math.min(index * 50, 300),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _kLine),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: const BoxDecoration(gradient: _kBtnGradient, shape: BoxShape.circle),
                                  child: const Icon(Icons.handyman, color: Colors.white, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              p['name'] ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            ),
                                          ),
                                          if (isVerified) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.green.shade50,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: Colors.green.shade200),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.verified, size: 10, color: Colors.green),
                                                  SizedBox(width: 2),
                                                  Text(
                                                    'Verified',
                                                    style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${p['phone'] ?? ''} • $location',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                      ),
                                      Text(
                                        'Starting: ৳$price • Exp: ${p['experience'] ?? "N/A"}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),

              const SizedBox(height: 14),
              const Divider(height: 1, color: _kLine),
              const SizedBox(height: 12),

              // Action Buttons: Edit and Delete
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _confirmDelete(
                          title: 'Delete Category?',
                          message: 'Are you sure you want to delete "${category.name}"? This cannot be undone.',
                          onConfirm: () async {
                            await _categoryService.deleteCategory(category.id);
                          },
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Delete', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showCategoryDialog(categoryToEdit: category);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.edit, size: 18),
                      label: const Text('Edit', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // Generic confirmation dialog for deletions
  void _confirmDelete({
    required String title,
    required String message,
    required Future<void> Function() onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: _dialogInset,
        shape: _dialogShape,
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.delete_forever_rounded, color: AppColors.error, size: 32),
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: _actionsPad,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await onConfirm();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showDocumentPreviewDialog(
    String title,
    String imageUrl, {
    String? providerId,
    bool? isVerified,
    String? providerName,
  }) {
    Widget imageWidget;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      imageWidget = Image.network(
        imageUrl,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Failed to load image', style: TextStyle(color: Colors.red)),
          ),
        ),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
        },
      );
    } else {
      try {
        final cleanBase64 = imageUrl.contains(',') ? imageUrl.split(',').last : imageUrl;
        imageWidget = Image.memory(
          base64Decode(cleanBase64),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Failed to load image', style: TextStyle(color: Colors.red)),
            ),
          ),
        );
      } catch (e) {
        imageWidget = const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Invalid image format', style: TextStyle(color: Colors.red)),
          ),
        );
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.verified_user_outlined, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          ],
        ),
        content: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 380),
            color: Colors.grey.shade100,
            child: imageWidget,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: AppColors.textSecondary)),
          ),
          if (providerId != null && isVerified != null)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isVerified ? Colors.orange.shade700 : Colors.green.shade600,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: Icon(isVerified ? Icons.cancel_outlined : Icons.verified, size: 16),
              label: Text(isVerified ? 'Revoke Verification' : 'Verify & Approve Provider'),
              onPressed: () async {
                Navigator.pop(ctx);
                await _adminService.toggleProviderVerification(providerId, isVerified);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(isVerified
                          ? 'Verification revoked for ${providerName ?? "provider"}'
                          : '${providerName ?? "Provider"} verified and approved!'),
                      backgroundColor: isVerified ? Colors.orange : AppColors.success,
                    ),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  // ==================== PROVIDER TAB WITH NEW CATEGORY CREATION ====================

  void _showAddProviderDialog(List<CategoryModel> availableCategories) {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController(text: 'pass1234');
    final expCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Dhaka');
    final areaCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '500');
    final descCtrl = TextEditingController();

    final List<String> dialogCategories = availableCategories.map((c) => c.name).toList();
    final List<String> selectedCategories = [];
    if (dialogCategories.isNotEmpty) {
      selectedCategories.add(dialogCategories.first);
    }
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              insetPadding: _dialogInset,
              titlePadding: _titlePad,
              contentPadding: _contentPad,
              actionsPadding: _actionsPad,
              shape: _dialogShape,
              title: _dialogTitle(Icons.person_add_alt_1_rounded, 'Create Provider Account'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.print_outlined, size: 16, color: AppColors.primary),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Account credentials will be printed on a memo.',
                                style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: nameCtrl,
                        decoration: _deco('Provider / Business Name', icon: Icons.business_outlined),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: _deco('Email Address', hint: 'provider@example.com (or leave empty)', icon: Icons.email_outlined),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: _deco('Phone Number ', icon: Icons.phone_outlined),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: passCtrl,
                        decoration: _deco('Set Password (min 6 characters)', icon: Icons.lock_outline),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: cityCtrl,
                              decoration: _deco('City', hint: 'e.g. Dhaka'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: areaCtrl,
                              decoration: _deco('Area', hint: 'e.g. Bashundhara'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: expCtrl,
                        decoration: _deco('Experience (e.g. 4 years)', icon: Icons.work_outline),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _deco('Starting Price (BDT)', icon: Icons.payments_outlined),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: descCtrl,
                        maxLines: 2,
                        decoration: _deco('Service Description'),
                      ),
                      const SizedBox(height: 16),

                      // Multi-Category Selection + Inline "+ Add New Category"
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Categories (Select multiple):',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              _showQuickAddCategoryDialog(onCategoryAdded: (newCatName) {
                                setDialogState(() {
                                  if (!dialogCategories.contains(newCatName)) {
                                    dialogCategories.add(newCatName);
                                  }
                                  selectedCategories.add(newCatName);
                                });
                              });
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('New Category', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: dialogCategories.map((catName) {
                          final isSelected = selectedCategories.contains(catName);
                          return InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              setDialogState(() {
                                if (isSelected) {
                                  selectedCategories.remove(catName);
                                } else {
                                  selectedCategories.add(catName);
                                }
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                gradient: isSelected ? _kBtnGradient : null,
                                color: isSelected ? null : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: isSelected ? Colors.transparent : AppColors.primary),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isSelected)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 4),
                                      child: Icon(Icons.check, size: 14, color: Colors.white),
                                    ),
                                  Flexible(
                                    child: Text(
                                      catName,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected ? Colors.white : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please fill Name, Phone, and Password')),
                            );
                            return;
                          }

                          if (emailCtrl.text.trim().isNotEmpty && !emailCtrl.text.contains('@')) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please enter a valid email address')),
                            );
                            return;
                          }

                          if (passCtrl.text.trim().length < 6) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Password must be at least 6 characters')),
                            );
                            return;
                          }

                          if (selectedCategories.isEmpty) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please select or add at least one category')),
                            );
                            return;
                          }

                          setDialogState(() => isSubmitting = true);

                          final name = nameCtrl.text.trim();
                          final email = emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null;
                          final phone = phoneCtrl.text.trim();
                          final pass = passCtrl.text.trim();
                          final city = cityCtrl.text.trim();
                          final area = areaCtrl.text.trim();

                          try {
                            await _adminService.createProviderByAdmin(
                              name: name,
                              email: email,
                              phone: phone,
                              password: pass,
                              experience: expCtrl.text.trim(),
                              categories: selectedCategories,
                              description: descCtrl.text.trim(),
                              city: city,
                              area: area,
                              startingPrice: double.tryParse(priceCtrl.text) ?? 500.0,
                            );

                            if (dialogCtx.mounted) {
                              Navigator.pop(dialogCtx);
                            }

                            // Show Printable Memo then sign out the temp provider session
                            if (mounted) {
                              await showDialog(
                                context: this.context,
                                barrierDismissible: false,
                                builder: (_) => PrintableMemoDialog(
                                  accountType: 'Service Provider',
                                  name: name,
                                  phone: phone,
                                  loginId: email ?? '$phone@servicelink.com',
                                  password: pass,
                                  categories: selectedCategories,
                                  city: city,
                                  area: area,
                                ),
                              );
                              // Re-authenticate Admin session
                              await _authService.ensureAdminAuth();
                            }
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text('$e'),
                                  backgroundColor: AppColors.error,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 4),
                                ),
                              );
                            }
                          }
                        },
                  style: _primaryBtn,
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Create & Get Memo'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Quick dialog to add a new category without leaving the Add Provider form
  void _showQuickAddCategoryDialog({required Function(String) onCategoryAdded}) {
    final catNameCtrl = TextEditingController();
    final catDescCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: _dialogInset,
        titlePadding: _titlePad,
        contentPadding: _contentPad,
        actionsPadding: _actionsPad,
        shape: _dialogShape,
        title: _dialogTitle(Icons.add_circle_outline_rounded, 'Add New Category'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: catNameCtrl,
                autofocus: true,
                decoration: _deco('Category Name', hint: 'e.g. Painting, Pest Control', icon: Icons.category_outlined),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catDescCtrl,
                decoration: _deco('Brief Description'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newName = catNameCtrl.text.trim();
              if (newName.isEmpty) return;

              final icon = _getAutomaticIcon(newName);
              await _categoryService.addCategory(
                name: newName,
                description: catDescCtrl.text.trim(),
                iconCodePoint: icon.codePoint,
              );

              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
              onCategoryAdded(newName);
            },
            style: _primaryBtn,
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  // ==================== CUSTOMER CREATION BY ADMIN ====================

  void _showAddCustomerDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController(text: 'user1234');
    final addrCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Dhaka');
    final areaCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              insetPadding: _dialogInset,
              titlePadding: _titlePad,
              contentPadding: _contentPad,
              actionsPadding: _actionsPad,
              shape: _dialogShape,
              title: _dialogTitle(Icons.person_add_rounded, 'Create Customer Account'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: _deco('Customer Full Name', icon: Icons.person_outline),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: _deco('Email Address (Optional)', hint: 'customer@example.com (or leave empty)', icon: Icons.email_outlined),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: _deco('Phone Number (for Login)', icon: Icons.phone_outlined),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      decoration: _deco('Set Password (min 6 characters)', icon: Icons.lock_outline),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: addrCtrl,
                      decoration: _deco('Street Address', hint: 'House/Road/Block', icon: Icons.home_outlined),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: cityCtrl,
                            decoration: _deco('City', hint: 'e.g. Dhaka'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: areaCtrl,
                            decoration: _deco('Area', hint: 'e.g. Mirpur'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please fill Name, Phone, and Password')),
                            );
                            return;
                          }

                          if (emailCtrl.text.trim().isNotEmpty && !emailCtrl.text.contains('@')) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please enter a valid email address')),
                            );
                            return;
                          }

                          if (passCtrl.text.trim().length < 6) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Password must be at least 6 characters')),
                            );
                            return;
                          }

                          setDialogState(() => isSubmitting = true);

                          final name = nameCtrl.text.trim();
                          final email = emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null;
                          final phone = phoneCtrl.text.trim();
                          final pass = passCtrl.text.trim();
                          final city = cityCtrl.text.trim();
                          final area = areaCtrl.text.trim();

                          try {
                            await _adminService.createCustomerByAdmin(
                              name: name,
                              email: email,
                              phone: phone,
                              password: pass,
                              address: addrCtrl.text.trim(),
                              city: city,
                              area: area,
                            );

                            if (dialogCtx.mounted) {
                              Navigator.pop(dialogCtx);
                            }

                            if (mounted) {
                              await showDialog(
                                context: this.context,
                                barrierDismissible: false,
                                builder: (_) => PrintableMemoDialog(
                                  accountType: 'Customer / User',
                                  name: name,
                                  phone: phone,
                                  loginId: email ?? '$phone@servicelink.com',
                                  password: pass,
                                  city: city,
                                  area: area,
                                ),
                              );
                              // Re-authenticate Admin session
                              await _authService.ensureAdminAuth();
                            }
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text('$e'),
                                  backgroundColor: AppColors.error,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 4),
                                ),
                              );
                            }
                          }
                        },
                  style: _primaryBtn,
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Create & Get Memo'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==================== BUILD UI WITH TABS ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: _kDarkGradient)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.admin_panel_settings, color: AppColors.secondary, size: 20),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Admin Panel (admin327)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        actions: [
          const DarkModeToggleButton(color: Colors.white),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTabIndex,
        backgroundColor: AppColors.card(context),
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primary.withValues(alpha: 0.16),
        elevation: 8,
        onDestinationSelected: (index) => setState(() => _currentTabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.category_outlined, color: AppColors.textSecondary),
            selectedIcon: Icon(Icons.category, color: AppColors.primary),
            label: 'Categories',
          ),
          NavigationDestination(
            icon: Icon(Icons.handyman_outlined, color: AppColors.textSecondary),
            selectedIcon: Icon(Icons.handyman, color: AppColors.primary),
            label: 'Providers',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline, color: AppColors.textSecondary),
            selectedIcon: Icon(Icons.people, color: AppColors.primary),
            label: 'Customers',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_offer_outlined, color: AppColors.textSecondary),
            selectedIcon: Icon(Icons.local_offer, color: AppColors.primary),
            label: 'Coupons',
          ),
          NavigationDestination(
            icon: Icon(Icons.report_problem_outlined, color: AppColors.textSecondary),
            selectedIcon: Icon(Icons.report_problem, color: Colors.red),
            label: 'Reports',
          ),
        ],
      ),
      body: StreamBuilder<List<CategoryModel>>(
        stream: _categoryService.getCategoriesStream(),
        builder: (context, catSnapshot) {
          final categories = catSnapshot.data ?? [];

          Widget tab;
          if (_currentTabIndex == 0) {
            tab = _buildCategoriesTab(categories);
          } else if (_currentTabIndex == 1) {
            tab = _buildProvidersTab(categories);
          } else if (_currentTabIndex == 2) {
            tab = _buildCustomersTab();
          } else if (_currentTabIndex == 3) {
            tab = _buildCouponsTab();
          } else {
            tab = _buildComplaintsTab();
          }

          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOut,
            transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
            child: KeyedSubtree(key: ValueKey(_currentTabIndex), child: tab),
          );
        },
      ),
    );
  }

  // Gradient summary banner with animated counter
  Widget _statBanner({
    required IconData icon,
    required String label,
    required int count,
    required List<Color> colors,
  }) {
    return _FadeIn(
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -26,
              top: -26,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.10)),
              ),
            ),
            Positioned(
              right: 40,
              bottom: -34,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 27),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                        _CountUp(
                          value: count,
                          style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 1: CATEGORIES
  Widget _buildCategoriesTab(List<CategoryModel> categories) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        elevation: 4,
        onPressed: () => _showCategoryDialog(),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Category', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _statBanner(
              icon: Icons.category_rounded,
              label: 'Total Categories',
              count: categories.length,
              colors: const [AppColors.primary, Color(0xFF3AA6C4)],
            ),
            const SizedBox(height: 16),
            if (categories.isEmpty)
              const _EmptyBox(
                icon: Icons.category_outlined,
                title: 'No categories added yet.',
                message: 'Tap "Add Category" to create your first service category.',
              )
            else
              GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 140,
                ),
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  return _FadeIn(
                    key: ValueKey(cat.id),
                    delayMs: math.min(index * 50, 350),
                    child: _Press(
                      onTap: () => _showCategoryDetails(cat),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _kLine),
                          boxShadow: _kCardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: _kBtnGradient,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(cat.icon, color: Colors.white, size: 23),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.08),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.arrow_outward_rounded, size: 14, color: AppColors.primary),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  cat.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  // TAB 2: PROVIDERS
  Widget _buildProvidersTab(List<CategoryModel> availableCategories) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        elevation: 4,
        onPressed: () => _showAddProviderDialog(availableCategories),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.person_add, color: Colors.white),
        label: const Text('Add Provider', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _adminService.getProvidersStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _SkeletonList(count: 4, height: 150, radius: 20, padding: EdgeInsets.all(16));
          }
          if (snapshot.hasError) {
            return _ErrorBox('Error loading providers: ${snapshot.error}');
          }

          final providers = snapshot.data ?? [];

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _statBanner(
                  icon: Icons.handyman_rounded,
                  label: 'Total Service Providers',
                  count: providers.length,
                  colors: const [Color(0xFF0E7490), AppColors.secondary],
                ),
                const SizedBox(height: 16),
                if (providers.isEmpty)
                  const _EmptyBox(
                    icon: Icons.handyman_outlined,
                    title: 'No providers registered yet.',
                    message: 'Tap "Add Provider" to create a provider account.',
                  )
                else
                  ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    itemCount: providers.length,
                    itemBuilder: (context, index) {
                      final p = providers[index];
                      final isVerified = p['isVerified'] == true;
                      final categoriesList = (p['categories'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
                          [(p['category'] ?? 'General')];
                      final locationStr = '${p['area'] ?? ''}, ${p['city'] ?? ''}'.trim().replaceAll(RegExp(r'^,\s*|,\s*$'), '');

                      return _FadeIn(
                        key: ValueKey(p['id'] ?? index),
                        delayMs: math.min(index * 50, 350),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _kLine),
                            boxShadow: _kCardShadow,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: const BoxDecoration(gradient: _kBtnGradient, shape: BoxShape.circle),
                                    child: const Icon(Icons.handyman, color: Colors.white, size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p['name'] ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${p['phone'] ?? ''} • $locationStr',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 300),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isVerified ? Colors.green.shade50 : Colors.amber.shade100,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isVerified ? Icons.verified : Icons.hourglass_top_rounded,
                                          size: 12,
                                          color: isVerified ? Colors.green.shade800 : Colors.amber.shade900,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          isVerified ? 'Verified' : 'Pending',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isVerified ? Colors.green.shade800 : Colors.amber.shade900,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: categoriesList
                                    .map((c) => _pill(c.toString(), AppColors.primary, AppColors.primary.withValues(alpha: 0.08)))
                                    .toList(),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Starting Price: ৳${p['startingPrice'] ?? 0} • Exp: ${p['experience'] ?? "N/A"}',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 8),
                                    // Verification Documents Row (Always visible)
                                    Row(
                                      children: [
                                        if (p['nidDocumentUrl'] != null && (p['nidDocumentUrl'] as String).isNotEmpty)
                                          InkWell(
                                            onTap: () => _showDocumentPreviewDialog(
                                              'NID Document - ${p['name'] ?? "Provider"}',
                                              p['nidDocumentUrl'],
                                              providerId: p['id'],
                                              isVerified: isVerified,
                                              providerName: p['name'],
                                            ),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.blue.shade600,
                                                borderRadius: BorderRadius.circular(8),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.blue.withValues(alpha: 0.3),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.badge, size: 13, color: Colors.white),
                                                  SizedBox(width: 4),
                                                  Text('View NID', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                          )
                                        else
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.grey.shade200,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.badge_outlined, size: 12, color: Colors.grey),
                                                SizedBox(width: 3),
                                                Text('NID: Not uploaded', style: TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.w500)),
                                              ],
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        if (p['certificateDocumentUrl'] != null && (p['certificateDocumentUrl'] as String).isNotEmpty)
                                          InkWell(
                                            onTap: () => _showDocumentPreviewDialog(
                                              'Skill Certificate - ${p['name'] ?? "Provider"}',
                                              p['certificateDocumentUrl'],
                                              providerId: p['id'],
                                              isVerified: isVerified,
                                              providerName: p['name'],
                                            ),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.teal.shade600,
                                                borderRadius: BorderRadius.circular(8),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.teal.withValues(alpha: 0.3),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.workspace_premium, size: 13, color: Colors.white),
                                                  SizedBox(width: 4),
                                                  Text('View Certificate', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                          )
                                        else
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.grey.shade200,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.workspace_premium_outlined, size: 12, color: Colors.grey),
                                                SizedBox(width: 3),
                                                Text('Cert: None', style: TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.w500)),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: AppColors.error),
                                    tooltip: 'Delete Provider',
                                    onPressed: () {
                                      _confirmDelete(
                                        title: 'Delete Provider?',
                                        message: 'Are you sure you want to permanently delete "${p['name']}"? This will remove their profile and account.',
                                        onConfirm: () async {
                                          await _adminService.deleteProvider(p['id']);
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Provider deleted successfully')),
                                            );
                                          }
                                        },
                                      );
                                    },
                                  ),
                                  if (!isVerified)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade600,
                                        foregroundColor: Colors.white,
                                        elevation: 2,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.verified, size: 16),
                                      label: const Text('Verify & Approve', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      onPressed: () async {
                                        await _adminService.toggleProviderVerification(p['id'], isVerified);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('${p['name'] ?? "Provider"} verified successfully!'),
                                              backgroundColor: AppColors.success,
                                            ),
                                          );
                                        }
                                      },
                                    )
                                  else
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.green.shade800,
                                        side: BorderSide(color: Colors.green.shade400),
                                        backgroundColor: Colors.green.shade50,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.check_circle, size: 15, color: Colors.green),
                                      label: const Text('Verified (Tap to Revoke)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                      onPressed: () async {
                                        await _adminService.toggleProviderVerification(p['id'], isVerified);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Verification revoked for ${p['name'] ?? "Provider"}'),
                                              backgroundColor: Colors.orange,
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 80),
              ],
            ),
          );
        },
      ),
    );
  }

  // TAB 3: CUSTOMERS
  Widget _buildCustomersTab() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        elevation: 4,
        onPressed: () => _showAddCustomerDialog(),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.person_add, color: Colors.white),
        label: const Text('Add Customer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _adminService.getCustomersStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _SkeletonList(count: 5, height: 92, radius: 20, padding: EdgeInsets.all(16));
          }
          if (snapshot.hasError) {
            return _ErrorBox('Error loading customers: ${snapshot.error}');
          }

          final customers = snapshot.data ?? [];

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _statBanner(
                  icon: Icons.people_rounded,
                  label: 'Total Customers',
                  count: customers.length,
                  colors: const [Color(0xFF1E293B), Color(0xFF475569)],
                ),
                const SizedBox(height: 16),
                if (customers.isEmpty)
                  const _EmptyBox(
                    icon: Icons.people_outline,
                    title: 'No customers registered yet.',
                    message: 'Tap "Add Customer" to create a customer account.',
                  )
                else
                  ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    itemCount: customers.length,
                    itemBuilder: (context, index) {
                      final c = customers[index];
                      final isBlocked = c['isBlocked'] == true;
                      final locStr = '${c['area'] ?? ''}, ${c['city'] ?? ''}'.trim().replaceAll(RegExp(r'^,\s*|,\s*$'), '');

                      return _FadeIn(
                        key: ValueKey(c['id'] ?? index),
                        delayMs: math.min(index * 50, 350),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                          decoration: BoxDecoration(
                            color: isBlocked ? const Color(0xFFFEF2F2) : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: isBlocked ? AppColors.error.withValues(alpha: 0.3) : _kLine),
                            boxShadow: _kCardShadow,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  gradient: isBlocked
                                      ? const LinearGradient(colors: [AppColors.error, Color(0xFFF87171)])
                                      : _kBtnGradient,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(isBlocked ? Icons.block : Icons.person, color: Colors.white, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c['name'] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${c['phone'] ?? ''} • $locStr',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                    ),
                                    Text(
                                      '${c['email'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  isBlocked ? Icons.block : Icons.check_circle_outline,
                                  color: isBlocked ? AppColors.error : AppColors.success,
                                ),
                                tooltip: isBlocked ? 'Unblock' : 'Block',
                                onPressed: () async {
                                  await _adminService.toggleBlockStatus(c['id'], isBlocked);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AppColors.error),
                                tooltip: 'Delete Customer',
                                onPressed: () {
                                  _confirmDelete(
                                    title: 'Delete Customer?',
                                    message: 'Are you sure you want to permanently delete "${c['name']}"?',
                                    onConfirm: () async {
                                      await _adminService.deleteCustomer(c['id']);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Customer deleted successfully')),
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 80),
              ],
            ),
          );
        },
      ),
    );
  }

  // ==================== TAB 4: COUPONS & PROMO CODES ====================

  void _showCouponDialog() {
    final codeCtrl = TextEditingController();
    final discountCtrl = TextEditingController(text: '15');
    final maxDiscountCtrl = TextEditingController(text: '200');
    final minOrderCtrl = TextEditingController(text: '500');
    DateTime selectedExpiry = DateTime.now().add(const Duration(days: 30));
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final dateStr = '${selectedExpiry.day}/${selectedExpiry.month}/${selectedExpiry.year}';

            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              insetPadding: _dialogInset,
              titlePadding: _titlePad,
              contentPadding: _contentPad,
              actionsPadding: _actionsPad,
              shape: _dialogShape,
              title: _dialogTitle(Icons.local_offer_rounded, 'Create Promo Coupon'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: _deco(
                          'Coupon Code',
                          hint: 'e.g. SAVE20, WELCOME50',
                          icon: Icons.tag,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: discountCtrl,
                              keyboardType: TextInputType.number,
                              decoration: _deco('Discount (%)', hint: '15', icon: Icons.percent),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: maxDiscountCtrl,
                              keyboardType: TextInputType.number,
                              decoration: _deco('Max Discount (৳)', hint: '200'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: minOrderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _deco('Min Booking Price (৳)', hint: '500', icon: Icons.payments_outlined),
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: dialogCtx,
                            initialDate: selectedExpiry,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setDialogState(() => selectedExpiry = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _kLine),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Expiry Date', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                    Text(dateStr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.edit_calendar, size: 18, color: AppColors.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final code = codeCtrl.text.trim().toUpperCase();
                          final discount = double.tryParse(discountCtrl.text.trim()) ?? 0.0;
                          final maxDisc = double.tryParse(maxDiscountCtrl.text.trim()) ?? 0.0;
                          final minOrder = double.tryParse(minOrderCtrl.text.trim()) ?? 0.0;

                          if (code.isEmpty) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Please enter a coupon code')),
                            );
                            return;
                          }
                          if (discount <= 0 || discount > 100) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Discount must be between 1% and 100%')),
                            );
                            return;
                          }

                          setDialogState(() => isSubmitting = true);
                          try {
                            await _couponService.createCoupon(
                              code: code,
                              discountPercent: discount,
                              maxDiscount: maxDisc,
                              minOrderAmount: minOrder,
                              expiryDate: selectedExpiry,
                            );
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(content: Text('Coupon "$code" created successfully!')),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(content: Text('Error creating coupon: $e'), backgroundColor: AppColors.error),
                              );
                            }
                          }
                        },
                  style: _primaryBtn,
                  child: isSubmitting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Create Coupon'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCouponsTab() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        elevation: 4,
        onPressed: _showCouponDialog,
        backgroundColor: const Color(0xFF0D9488),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Create Coupon', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<List<CouponModel>>(
        stream: _couponService.getCouponsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _SkeletonList(count: 4, height: 120, radius: 20, padding: EdgeInsets.all(16));
          }
          if (snapshot.hasError) {
            return _ErrorBox('Error loading coupons: ${snapshot.error}');
          }

          final coupons = snapshot.data ?? [];
          final activeCount = coupons.where((c) => c.isActive).length;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _statBanner(
                  icon: Icons.local_offer_rounded,
                  label: 'Active Promo Coupons',
                  count: activeCount,
                  colors: const [Color(0xFF0D9488), Color(0xFF14B8A6)],
                ),
                const SizedBox(height: 16),
                if (coupons.isEmpty)
                  const _EmptyBox(
                    icon: Icons.local_offer_outlined,
                    title: 'No promo coupons created yet.',
                    message: 'Tap "Create Coupon" to provide discounts for users at checkout.',
                  )
                else
                  ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    itemCount: coupons.length,
                    itemBuilder: (context, index) {
                      final c = coupons[index];
                      final isExpired = c.expiryDate != null && c.expiryDate!.isBefore(DateTime.now());
                      final expiryStr = c.expiryDate != null
                          ? '${c.expiryDate!.day}/${c.expiryDate!.month}/${c.expiryDate!.year}'
                          : 'No Expiry';

                      return _FadeIn(
                        key: ValueKey(c.id),
                        delayMs: math.min(index * 50, 350),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isExpired
                                  ? Colors.red.shade200
                                  : (c.isActive ? const Color(0xFF99F6E4) : _kLine),
                            ),
                            boxShadow: _kCardShadow,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                    decoration: BoxDecoration(
                                      gradient: c.isActive
                                          ? const LinearGradient(
                                              colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : _kDarkGradient,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.confirmation_number_outlined, size: 16, color: Colors.white),
                                        const SizedBox(width: 6),
                                        Text(
                                          c.code,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            letterSpacing: 1.1,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.copy, size: 16, color: AppColors.textSecondary),
                                    tooltip: 'Copy Code',
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: c.code));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Copied "${c.code}" to clipboard')),
                                      );
                                    },
                                  ),
                                  const Spacer(),
                                  Switch.adaptive(
                                    value: c.isActive,
                                    activeThumbColor: const Color(0xFF0D9488),
                                    onChanged: (val) async {
                                      await _couponService.toggleCouponStatus(c.code, c.isActive);
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: AppColors.error, size: 20),
                                    tooltip: 'Delete Coupon',
                                    onPressed: () {
                                      _confirmDelete(
                                        title: 'Delete Coupon?',
                                        message: 'Are you sure you want to permanently remove coupon "${c.code}"?',
                                        onConfirm: () async {
                                          await _couponService.deleteCoupon(c.code);
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _pill(
                                    '${c.discountPercent.toStringAsFixed(0)}% OFF',
                                    const Color(0xFF0F766E),
                                    const Color(0xFFCCFBF1),
                                  ),
                                  _pill(
                                    c.maxDiscount > 0 ? 'Max ৳${c.maxDiscount.toStringAsFixed(0)}' : 'No Max Limit',
                                    AppColors.primary,
                                    AppColors.primary.withValues(alpha: 0.1),
                                  ),
                                  _pill(
                                    'Min ৳${c.minOrderAmount.toStringAsFixed(0)}',
                                    const Color(0xFF475569),
                                    const Color(0xFFF1F5F9),
                                  ),
                                  if (isExpired)
                                    _pill('Expired', Colors.red.shade800, Colors.red.shade100)
                                  else
                                    _pill('Valid till $expiryStr', Colors.green.shade800, Colors.green.shade100),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 80),
              ],
            ),
          );
        },
      ),
    );
  }

  // ==================== TAB 5: COMPLAINTS & REPORTS ====================

  void _showComplaintStatusSheet(Map<String, dynamic> complaint) {
    final complaintId = complaint['id'] ?? '';
    final currentStatus = complaint['status'] ?? 'Pending';
    final providerId = complaint['providerId'] ?? '';
    final providerName = complaint['providerName'] ?? 'Provider';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: _kLine, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Resolve or Update Complaint',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 6),
                Text(
                  'Current status: $currentStatus',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                  title: const Text('Mark as Resolved', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Issue has been investigated and resolved with the user.'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _complaintService.updateComplaintStatus(complaintId, 'Resolved');
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Complaint marked as Resolved')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.visibility_outlined, color: Colors.blue),
                  title: const Text('Mark as Reviewed', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Under review by administration.'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _complaintService.updateComplaintStatus(complaintId, 'Reviewed');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cancel_outlined, color: Colors.grey),
                  title: const Text('Dismiss Complaint', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Deemed invalid or no action required.'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _complaintService.updateComplaintStatus(complaintId, 'Dismissed');
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.block, color: AppColors.error),
                  title: Text(
                    'Block Provider ($providerName)',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.error),
                  ),
                  subtitle: const Text('Suspend this provider from offering services immediately.'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmDelete(
                      title: 'Block Provider?',
                      message: 'Are you sure you want to suspend/block $providerName from ServiceLink?',
                      onConfirm: () async {
                        if (providerId.isNotEmpty) {
                          await _adminService.toggleBlockStatus(providerId, false);
                          await _complaintService.updateComplaintStatus(complaintId, 'Resolved');
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$providerName has been blocked.')),
                            );
                          }
                        }
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildComplaintsTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _complaintService.getComplaintsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _SkeletonList(count: 4, height: 160, radius: 20, padding: EdgeInsets.all(16));
        }
        if (snapshot.hasError) {
          return _ErrorBox('Error loading reports: ${snapshot.error}');
        }

        final allComplaints = snapshot.data ?? [];
        final pendingCount = allComplaints.where((c) => (c['status'] ?? 'Pending') == 'Pending').length;

        final filtered = allComplaints.where((c) {
          if (_complaintFilter == 'All') return true;
          return (c['status'] ?? 'Pending') == _complaintFilter;
        }).toList();

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _statBanner(
                icon: Icons.report_problem_rounded,
                label: 'Pending Complaints',
                count: pendingCount,
                colors: const [Color(0xFFE11D48), Color(0xFFF43F5E)],
              ),
              const SizedBox(height: 16),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: ['All', 'Pending', 'Reviewed', 'Resolved'].map((filter) {
                    final isSelected = _complaintFilter == filter;
                    final count = filter == 'All'
                        ? allComplaints.length
                        : allComplaints.where((c) => (c['status'] ?? 'Pending') == filter).length;

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('$filter ($count)'),
                        selected: isSelected,
                        selectedColor: const Color(0xFFE11D48).withValues(alpha: 0.12),
                        labelStyle: TextStyle(
                          color: isSelected ? const Color(0xFFE11D48) : AppColors.textSecondary,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                        side: BorderSide(
                          color: isSelected ? const Color(0xFFE11D48) : _kLine,
                        ),
                        backgroundColor: Colors.white,
                        onSelected: (val) {
                          if (val) setState(() => _complaintFilter = filter);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),

              if (filtered.isEmpty)
                _EmptyBox(
                  icon: Icons.assignment_turned_in_outlined,
                  title: 'No complaints under "$_complaintFilter"',
                  message: 'Any complaints submitted by customers will be displayed here for administrative action.',
                )
              else
                ListView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final reporterName = item['reportedByUserName'] ?? 'Customer';
                    final providerName = item['providerName'] ?? 'Provider';
                    final reason = item['reason'] ?? 'Service Issue';
                    final details = item['details'] ?? 'No additional details provided.';
                    final status = item['status'] ?? 'Pending';
                    final createdAt = (item['createdAt'] as Timestamp?)?.toDate();
                    final dateStr = createdAt != null
                        ? '${createdAt.day}/${createdAt.month}/${createdAt.year}'
                        : 'Recent';

                    Color statusColor;
                    Color statusBg;
                    if (status == 'Resolved') {
                      statusColor = Colors.green.shade800;
                      statusBg = Colors.green.shade100;
                    } else if (status == 'Reviewed') {
                      statusColor = Colors.blue.shade800;
                      statusBg = Colors.blue.shade100;
                    } else if (status == 'Dismissed') {
                      statusColor = Colors.grey.shade700;
                      statusBg = Colors.grey.shade200;
                    } else {
                      statusColor = Colors.amber.shade900;
                      statusBg = Colors.amber.shade100;
                    }

                    return _FadeIn(
                      key: ValueKey(item['id'] ?? index),
                      delayMs: math.min(index * 50, 350),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: status == 'Pending' ? Colors.red.shade200 : _kLine,
                          ),
                          boxShadow: _kCardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFE11D48)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Reported by $reporterName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                      Text(
                                        dateStr,
                                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                _pill(status, statusColor, statusBg),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.handyman_outlined, size: 16, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  const Text('Against Provider: ', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                  Expanded(
                                    child: Text(
                                      providerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.red.shade200),
                                  ),
                                  child: Text(
                                    'Reason: $reason',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.red.shade900),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              details,
                              style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _showComplaintStatusSheet(item),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primary,
                                    side: const BorderSide(color: AppColors.primary),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  ),
                                  icon: const Icon(Icons.tune, size: 16),
                                  label: const Text('Take Action / Resolve', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  ),
                const SizedBox(height: 80),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// Private visual helpers (self-contained - no extra files needed)
// ===========================================================================

/// Fade + slide-up entrance, optionally delayed.
class _FadeIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  const _FadeIn({super.key, required this.child, this.delayMs = 0});

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    if (widget.delayMs == 0) {
      _c.forward();
    } else {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _a.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 22 * (1 - _a.value)), child: child),
      ),
    );
  }
}

/// Scale-down tap feedback.
class _Press extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Press({required this.child, required this.onTap});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Number that counts up when shown / changed.
class _CountUp extends StatelessWidget {
  final int value;
  final TextStyle style;
  const _CountUp({required this.value, required this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('$v', style: style),
    );
  }
}

/// Moving shimmer placeholder.
class _Shimmer extends StatefulWidget {
  final double height;
  final double radius;
  const _Shimmer({required this.height, required this.radius});

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final x = -1.5 + 3 * _c.value;
        return Container(
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: const [Color(0xFFE2E8F0), Color(0xFFF1F5F9), Color(0xFFE2E8F0)],
            ),
          ),
        );
      },
    );
  }
}

class _SkeletonList extends StatelessWidget {
  final int count;
  final double height;
  final double radius;
  final EdgeInsets padding;
  const _SkeletonList({
    required this.count,
    required this.height,
    required this.radius,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: count,
      itemBuilder: (_, index) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _Shimmer(height: height, radius: radius),
      ),
    );
  }
}

/// Friendly empty state with a gently floating icon.
class _EmptyBox extends StatefulWidget {
  final IconData icon;
  final String title;
  final String message;
  const _EmptyBox({required this.icon, required this.title, required this.message});

  @override
  State<_EmptyBox> createState() => _EmptyBoxState();
}

class _EmptyBoxState extends State<_EmptyBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  late final Animation<double> _curve = CurvedAnimation(parent: _c, curve: Curves.easeInOut);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _curve,
              builder: (context, child) =>
                  Transform.translate(offset: Offset(0, -7 * _curve.value), child: child),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary.withValues(alpha: 0.10),
                      AppColors.secondary.withValues(alpha: 0.22),
                    ],
                  ),
                ),
                child: Icon(widget.icon, size: 42, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  const _ErrorBox(this.message);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.error),
              const SizedBox(width: 10),
              Flexible(
                child: Text(message, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
