import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'dart:ui';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/services/backend.dart';

class WhoLikedYouScreen extends StatefulWidget {
  const WhoLikedYouScreen({super.key});

  @override
  State<WhoLikedYouScreen> createState() => _WhoLikedYouScreenState();
}

class _WhoLikedYouScreenState extends State<WhoLikedYouScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  List<Map<String, dynamic>> likedByUsers = [];
  bool isLoading = true;
  bool isPremium = false;

  @override
  void initState() {
    super.initState();
    loadLikedByUsers();
  }

  Future<void> loadLikedByUsers() async {
    setState(() => isLoading = true);

    try {
      // The server keeps an index of who liked you and only returns full
      // profiles to premium users (free users see the first 3 + a count).
      final result = await Backend.call('getWhoLikedMe');
      final users = (result['users'] as List? ?? [])
          .map((u) => Map<String, dynamic>.from(u as Map))
          .toList();
      final total = (result['count'] as num? ?? users.length).toInt();
      // Locked placeholders for likes the server didn't reveal.
      for (var k = users.length; k < total; k++) {
        users.add({"uid": "", "name": "?"});
      }

      if (!mounted) return;
      setState(() {
        likedByUsers = users;
        isPremium = result['isPremium'] == true;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          "Who Liked You 👀",
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                  color: AppColors.themePrimary(context)))
          : likedByUsers.isEmpty
              ? _buildEmptyState()
              : Column(
                  children: [
                    Expanded(child: _buildGrid()),
                    if (!isPremium && likedByUsers.length > 3)
                      _buildUpgradeBanner(),
                  ],
                ),
    );
  }

  Widget _buildUpgradeBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, -5),
            blurRadius: 10,
          )
        ],
      ),
      child: SafeArea(
        top: false,
        child: ElevatedButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
            ).then((value) {
              if (value == true) loadLikedByUsers();
            });
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.amber,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            elevation: 2,
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.star, color: Colors.black87),
              SizedBox(width: 8),
              Text(
                "UPGRADE TO UNLOCK ALL",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.favorite_border,
              size: 80, color: AppColors.textTertiary(context)),
          const SizedBox(height: 16),
          Text(
            "No likes yet",
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary(context)),
          ),
          const SizedBox(height: 8),
          Text(
            "Keep swiping to get noticed!",
            style: TextStyle(color: AppColors.textSecondary(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate:
          const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.7,
      ),
      itemCount: likedByUsers.length,
      itemBuilder: (context, index) {
        final user = likedByUsers[index];
        final isLocked = !isPremium && index >= 3;
        return _buildUserCard(user, isLocked);
      },
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user, bool isLocked) {
    Widget cardContent = Stack(
      fit: StackFit.expand,
      children: [
        // Photo
        user["photoUrl"] != null
            ? CachedNetworkImage(
                imageUrl: user["photoUrl"],
                fit: BoxFit.cover,
                errorWidget: (c, u, e) =>
                    _buildNoPhoto(user),
              )
            : _buildNoPhoto(user),

        // Gradient & Text Overlay
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.9),
                  Colors.black.withOpacity(0.4),
                  Colors.transparent,
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        "${user["name"] ?? "User"}, ${user["age"] ?? ""}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (user["verificationStatus"] == "verified") ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified, color: Colors.blue, size: 16),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.favorite, color: Colors.white, size: 10),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      "Liked you",
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          letterSpacing: 0.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (isLocked) {
      cardContent = Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: cardContent,
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.amber.shade500,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.amber.withValues(alpha: 0.5),
                    blurRadius: 15,
                    spreadRadius: 4,
                  )
                ],
              ),
              child: const Icon(Icons.lock, color: Colors.black87, size: 32),
            ),
          ),
          const Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Center(
              child: Text(
                "Unlock with Premium",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: () {
        if (isLocked) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
          ).then((value) {
            if (value == true) loadLikedByUsers();
          });
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileDetailScreen(
              user: user,
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: isLocked
              ? Border.all(color: Colors.amber.withValues(alpha: 0.6), width: 2)
              : Border.all(color: AppColors.primary.withValues(alpha: 0.8), width: 3),
          boxShadow: [
            BoxShadow(
              color: isLocked 
                  ? Colors.amber.withValues(alpha: 0.15) 
                  : AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
              spreadRadius: 1,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: cardContent,
        ),
      ),
    );
  }

  Widget _buildNoPhoto(Map<String, dynamic> user) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          (user["name"] ?? "U")[0].toUpperCase(),
          style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}