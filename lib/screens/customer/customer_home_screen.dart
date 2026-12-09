import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/category_service.dart';
import '../auth/login_screen.dart';
import 'provider_details_screen.dart';
import 'customer_bookings_screen.dart';
import '../chat/chat_list_screen.dart';
import 'nearby_providers_map_screen.dart';
import 'profile_screen.dart';
import 'voice_booking_screen.dart';
import 'package:servicelink/services/chat_service.dart';
//streambuilder
class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final AuthService _authService = AuthService();
  final CategoryService _categoryService = CategoryService();

  String _selectedCategory = 'All';
  String _searchQuery = '';
  final _searchController = TextEditingController();

  // Fixed card height keeps the grid pixel-safe on every screen width.
  static const double _cardHeight = 276;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _requireAuth(String actionName) {
    final user = _authService.currentUser;
    if (user == null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Login Required', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Text('Please login or register to $actionName.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Login / Register'),
            ),
          ],
        ),
      );
    }
  }

  Widget _sectionTitle(String text, {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.secondary],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                trailing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    final isGuest = (user == null);

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: AppColors.primary,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Image.asset('assets/images/logo.png', height: 28, width: 28),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'ServiceLink',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 20, letterSpacing: 0.3),
              ),
            ),
          ],
        ),
        actions: [
          if (!isGuest) ...[
            StreamBuilder<int>(
              stream: ChatService().getTotalUnreadCountStream(
                userId: _authService.currentUser?.uid ?? '',
                isProvider: false,
              ),
              builder: (context, snapshot) {
                final unread = snapshot.data ?? 0;
                return IconButton(
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text(unread > 9 ? '9+' : '$unread'),
                    child: const Icon(Icons.chat_outlined, color: Colors.white),
                  ),
                  tooltip: 'Messages',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ChatListScreen(isProvider: false)),
                    );
                  },
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.assignment_outlined, color: Colors.white),
              tooltip: 'My Bookings',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CustomerBookingsScreen()),
                );
              },
            ),
          ],
          const DarkModeToggleButton(color: Colors.white),
          IconButton(
            icon: const Icon(Icons.map_outlined, color: Colors.white),
            tooltip: 'Nearby Map',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NearbyProvidersMapScreen()),
              );
            },
          ),
          if (!isGuest)
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _authService.getUserProfileStream(_authService.currentUser?.uid ?? ''),
              builder: (context, snap) {
                final photoUrl = snap.data?.data()?['photoUrl'] ?? '';
                return IconButton(
                  icon: photoUrl.isNotEmpty
                      ? Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: ClipOval(
                            child: Image.memory(
                              base64Decode(photoUrl),
                              fit: BoxFit.cover,
                              width: 30,
                              height: 30,
                            ),
                          ),
                        )
                      : const Icon(Icons.person_outline_rounded, color: Colors.white),
                  tooltip: 'My Profile',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProfileScreen()),
                    );
                  },
                );
              },
            ),
          if (isGuest)
            Padding(
              padding: const EdgeInsets.only(right: 12.0),
              child: PressScale(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('Login', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with drifting bubbles + greeting + search bar
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                gradient: AppGradients.headerVertical,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: Stack(
                children: [
                  const Positioned.fill(child: FloatingBubbles()),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FadeSlideIn(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isGuest ? 'Welcome to ServiceLink' : 'Welcome back',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'What do you need help with?',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        FadeSlideIn(
                          delayMs: 100,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: AppColors.card(context),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    style: TextStyle(color: AppColors.textPrimaryOf(context)),
                                    onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                                    decoration: InputDecoration(
                                      filled: false,
                                      hintText: 'Search by provider name or area...',
                                      hintStyle: TextStyle(fontSize: 14, color: AppColors.textSecondaryOf(context)),
                                      prefixIcon: Icon(Icons.search, color: AppColors.accentTextOf(context)),
                                      suffixIcon: _searchQuery.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(Icons.clear, size: 18),
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(() => _searchQuery = '');
                                              },
                                            )
                                          : null,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                    ),
                                  ),
                                ),
                                Container(
                                  height: 28,
                                  width: 1,
                                  color: Colors.grey.withValues(alpha: 0.3),
                                  margin: const EdgeInsets.symmetric(horizontal: 4),
                                ),
                                IconButton(
                                  icon: Icon(Icons.mic_rounded, color: AppColors.accentTextOf(context)),
                                  tooltip: 'AI Voice Booking',
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const VoiceBookingScreen()),
                                    );
                                  },
                                ),
                                IconButton(
                                  icon: Icon(Icons.map_rounded, color: AppColors.accentTextOf(context)),
                                  tooltip: 'Nearby Map',
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const NearbyProvidersMapScreen()),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Promo & Emergency banner
            FadeSlideIn(
              delayMs: 180,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: AppGradients.banner,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: FloatingBubbles()),
                      // Decorative background element
                      Positioned(
                        right: -10,
                        bottom: -20,
                        child: Icon(
                          Icons.handyman,
                          size: 110,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flash_on, size: 13, color: Colors.yellowAccent),
                                SizedBox(width: 3),
                                Text(
                                  'Fast Local Help',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Need Quick Repairs?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Verified local electricians, plumbers & tutors at your door.',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          PressScale(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                if (isGuest) {
                                  _requireAuth('request emergency services');
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Select any verified provider below to book instantly!'),
                                      backgroundColor: AppColors.primary,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                elevation: 2,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.electric_bolt, size: 16, color: Colors.orange),
                              label: const Text('Emergency Request', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Categories section header
            _sectionTitle(
              'Categories',
              trailing: _selectedCategory != 'All' ? 'Filtered: $_selectedCategory' : 'Swipe to explore',
            ),

            // Live categories from Firestore (animated horizontal pills)
            StreamBuilder<List<CategoryModel>>(
              stream: _categoryService.getCategoriesStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(height: 98, child: _CategorySkeleton());
                }

                final liveCategories = snapshot.data ?? [];

                return SizedBox(
                  height: 98,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: liveCategories.length + 1,
                    itemBuilder: (context, index) {
                      final bool isAll = (index == 0);
                      final String catName = isAll ? 'All' : liveCategories[index - 1].name;
                      final IconData catIcon = isAll ? Icons.grid_view_rounded : liveCategories[index - 1].icon;
                      final isSelected = (_selectedCategory == catName);

                      return PressScale(
                        scale: 0.92,
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedCategory = catName),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: isSelected ? 1.08 : 1.0,
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeOutBack,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: isSelected
                                            ? const [AppColors.primary, AppColors.secondary]
                                            : AppColors.isDark(context)
                                                ? const [AppColors.darkSurface, AppColors.darkSurfaceAlt]
                                                : const [Colors.white, Color(0xFFF1F7FB)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: isSelected ? Colors.transparent : AppColors.borderOf(context),
                                        width: 1.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: isSelected
                                              ? AppColors.primary.withValues(alpha: 0.3)
                                              : Colors.black.withValues(alpha: 0.04),
                                          blurRadius: isSelected ? 10 : 4,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      catIcon,
                                      color: isSelected ? Colors.white : AppColors.accentTextOf(context),
                                      size: 26,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: 68,
                                  child: AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 250),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                      color: isSelected
                                          ? AppColors.accentTextOf(context)
                                          : AppColors.textPrimaryOf(context),
                                    ),
                                    child: Text(catName),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            // Live providers header
            _sectionTitle(_selectedCategory == 'All' ? 'Available Experts' : '$_selectedCategory Experts'),

            // Live providers stream from Firestore (staggered animation, pixel-safe grid)
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('providers').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const _ProviderGridSkeleton(cardHeight: _cardHeight);
                }

                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final allDocs = snapshot.data?.docs ?? [];

                // Filter by category and search query
                final filteredProviders = allDocs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  data['id'] = doc.id;

                  // Category check
                  if (_selectedCategory != 'All') {
                    final categories = (data['categories'] as List<dynamic>?)
                            ?.map((e) => e.toString())
                            .toList() ??
                        [(data['category'] ?? '')];
                    if (!categories.contains(_selectedCategory)) {
                      return false;
                    }
                  }

                  // Search query check (name, city, area)
                  if (_searchQuery.isNotEmpty) {
                    final name = (data['name'] ?? '').toString().toLowerCase();
                    final city = (data['city'] ?? '').toString().toLowerCase();
                    final area = (data['area'] ?? '').toString().toLowerCase();
                    if (!name.contains(_searchQuery) &&
                        !city.contains(_searchQuery) &&
                        !area.contains(_searchQuery)) {
                      return false;
                    }
                  }

                  return true;
                }).toList();

                if (filteredProviders.isEmpty) {
                  return FadeSlideIn(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person_search_outlined, size: 48, color: AppColors.primary),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'No service providers found',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _selectedCategory != 'All'
                                  ? 'No providers registered under "$_selectedCategory" yet.'
                                  : 'Try searching another keyword or area.',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  // Fixed height (not a ratio) so cards never overflow on any width.
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: _cardHeight,
                  ),
                  itemCount: filteredProviders.length,
                  itemBuilder: (context, index) {
                    final doc = filteredProviders[index];
                    final data = doc.data() as Map<String, dynamic>;
                    data['id'] = doc.id;

                    final name = data['name'] ?? 'Provider';
                    final city = data['city'] ?? '';
                    final area = data['area'] ?? '';
                    final location = [area, city].where((s) => s.isNotEmpty).join(', ');
                    final startingPrice = (data['startingPrice'] ?? 0.0).toDouble();
                    final rating = (data['rating'] ?? 5.0).toDouble();
                    final isVerified = data['isVerified'] == true;
                    final categories = (data['categories'] as List<dynamic>?)
                            ?.map((e) => e.toString())
                            .toList() ??
                        [(data['category'] ?? 'General')];

                    // Staggered slide and fade-in animation
                    return FadeSlideIn(
                      key: ValueKey('${_selectedCategory}_${doc.id}'),
                      delayMs: (index * 60).clamp(0, 420),
                      child: PressScale(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.card(context),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.borderOf(context)),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.07),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Material(
                            color: AppColors.card(context),
                            borderRadius: BorderRadius.circular(19),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ProviderDetailsScreen(providerData: data),
                                  ),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Provider header banner / avatar
                                  Container(
                                    height: 86,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          AppColors.primary.withValues(alpha: 0.16),
                                          AppColors.secondary.withValues(alpha: 0.16),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                    ),
                                    child: Stack(
                                      children: [
                                        Center(
                                          child: Hero(
                                            tag: 'provider_avatar_${data['id'] ?? data['uid'] ?? name}',
                                            child: Material(
                                              type: MaterialType.transparency,
                                              child: Container(
                                                padding: const EdgeInsets.all(3),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  shape: BoxShape.circle,
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: AppColors.primary.withValues(alpha: 0.2),
                                                      blurRadius: 8,
                                                      offset: const Offset(0, 3),
                                                    ),
                                                  ],
                                                ),
                                                child: CircleAvatar(
                                                  radius: 25,
                                                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                                  child: Text(
                                                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                                                    style: const TextStyle(
                                                      fontSize: 22,
                                                      fontWeight: FontWeight.bold,
                                                      color: AppColors.primary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (isVerified)
                                          Positioned(
                                            top: 6,
                                            right: 6,
                                            child: Container(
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
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      color: Colors.green,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),

                                  // Details (flexible, safe from overflow)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: AppColors.textPrimaryOf(context),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                categories.isNotEmpty ? categories.first : 'Services',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: AppColors.accentTextOf(context),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Row(
                                                children: [
                                                  const Icon(Icons.location_on_outlined, size: 12, color: AppColors.textSecondary),
                                                  const SizedBox(width: 2),
                                                  Expanded(
                                                    child: Text(
                                                      location.isNotEmpty ? location : 'Area N/A',
                                                      style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber.withValues(alpha: 0.15),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(Icons.star_rounded, color: Colors.amber, size: 13),
                                                    const SizedBox(width: 3),
                                                    Text(
                                                      '$rating',
                                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),

                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Starting from',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 9, color: AppColors.textSecondary),
                                              ),
                                              Text(
                                                '৳${startingPrice.toStringAsFixed(0)}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Container(
                                                width: double.infinity,
                                                height: 28,
                                                decoration: BoxDecoration(
                                                  gradient: AppGradients.button,
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: ElevatedButton(
                                                  onPressed: () {
                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (_) => ProviderDetailsScreen(providerData: data),
                                                      ),
                                                    );
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.transparent,
                                                    shadowColor: Colors.transparent,
                                                    foregroundColor: Colors.white,
                                                    elevation: 0,
                                                    padding: EdgeInsets.zero,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                  ),
                                                  child: const Text('View', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 88),
          ],
        ),
      ),
      floatingActionButton: PressScale(
        child: FloatingActionButton.extended(
          heroTag: 'voice_booking_fab',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const VoiceBookingScreen()),
            );
          },
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 5,
          icon: const Icon(Icons.mic_rounded),
          label: const Text(
            'Voice Book',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
          ),
        ),
      ),
    );
  }
}

// ---------- Loading skeletons (visual only) ----------

class _CategorySkeleton extends StatelessWidget {
  const _CategorySkeleton();

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: 6,
        itemBuilder: (_, index) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkeletonBox(width: 56, height: 56, radius: 18),
              SizedBox(height: 8),
              SkeletonBox(width: 44, height: 10, radius: 5),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderGridSkeleton extends StatelessWidget {
  final double cardHeight;
  const _ProviderGridSkeleton({required this.cardHeight});

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          mainAxisExtent: cardHeight,
        ),
        itemCount: 4,
        itemBuilder: (_, index) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(height: 86, radius: 19),
              Padding(
                padding: EdgeInsets.fromLTRB(10, 12, 10, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 90, height: 12),
                    SizedBox(height: 8),
                    SkeletonBox(width: 60, height: 10),
                    SizedBox(height: 8),
                    SkeletonBox(width: 76, height: 10),
                    SizedBox(height: 26),
                    SkeletonBox(width: 50, height: 14),
                    SizedBox(height: 8),
                    SkeletonBox(height: 28, radius: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
