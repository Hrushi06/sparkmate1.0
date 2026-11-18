import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/services/trust_safety_service.dart';
import 'package:sparkmate/utils/compatibility_calculator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/theme/app_colors.dart';

class ProfileDetailScreen extends StatelessWidget {
  final Map<String, dynamic> user;

  const ProfileDetailScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: CustomScrollView(
        slivers: [
          // Full screen photo at top
          SliverAppBar(
            expandedHeight: MediaQuery.of(context).size.height * 0.55,
            pinned: true,
            backgroundColor: AppColors.background(context),
            leading: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back,
                    color: Colors.white),
              ),
            ),
            actions: [
              GestureDetector(
                onTap: () {
                  TrustSafetyService.showBlockReportMenu(
                    context, 
                    user["uid"] ?? "", 
                    user["name"] ?? "User"
                  );
                },
                child: Container(
                  margin: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.4),
                    shape: BoxShape.circle,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.more_vert,
                        color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Photo
                _buildPhotoGallery(),

                  // Gradient overlay
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 180,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.8),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Name & age overlay
                  Positioned(
                    bottom: 20,
                    left: 20,
                    right: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              "${user["name"] ?? "User"}, ${user["age"] ?? ""}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 12),
                            FutureBuilder<DocumentSnapshot>(
                              future: FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid).get(),
                              builder: (context, snapshot) {
                                if (snapshot.hasData && snapshot.data!.data() != null) {
                                  final currentUserData = snapshot.data!.data() as Map<String, dynamic>;
                                  final score = CompatibilityCalculator.calculateScore(currentUserData, user);
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withOpacity(0.9),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      "$score% Match",
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                          ],
                        ),
                        if ((user["location"] ?? "").isNotEmpty)
                          Row(
                            children: [
                              const Icon(Icons.location_on,
                                  color: Colors.white70, size: 16),
                              const SizedBox(width: 4),
                              Text(
                                user["location"],
                                style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 15),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Scrollable content
          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 16),

                // About me section
                _buildSection(
                  context: context,
                  title: "About me",
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if ((user["height"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "📏 ${user["height"]}"),
                      if ((user["gender"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🧬 ${user["gender"]}"),
                      if ((user["location"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "📍 ${user["location"]}"),
                      if ((user["education"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🎓 ${user["education"]}"),
                      if ((user["occupation"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "💼 ${user["occupation"]}"),
                      if ((user["languages"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🗣️ ${user["languages"]}"),
                      if ((user["religion"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🛐 ${user["religion"]}"),
                      if ((user["smoking"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🚬 ${user["smoking"]}"),
                      if ((user["drinking"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🍷 ${user["drinking"]}"),
                      if ((user["workout"] ?? "").isNotEmpty)
                        _buildChip(
                            context, "🏋️ ${user["workout"]}"),
                    ],
                  ),
                ),

                // Bio section
                if ((user["bio"] ?? "").isNotEmpty)
                  _buildSection(
                    context: context,
                    title: "Bio",
                    child: Text(
                      user["bio"],
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary(context),
                        height: 1.5,
                      ),
                    ),
                  ),

                // Prompts section
                if ((user["prompts"] as List?)?.isNotEmpty == true)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Column(
                      children: (user["prompts"] as List).map((prompt) {
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.surface(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.divider(context)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                prompt["question"] ?? "",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textSecondary(context),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                prompt["answer"] ?? "",
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary(context),
                                  fontFamily: 'Georgia', // Serif font for hinge style
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                // Looking for section
                if ((user["lookingFor"] ?? "").isNotEmpty)
                  _buildSection(
                    context: context,
                    title: "I'm looking for",
                    child: _buildChip(
                        context, "🔍 ${user["lookingFor"]}"),
                  ),

                // Interests section
                if ((user["interests"] as List?)?.isNotEmpty ==
                    true)
                  _buildSection(
                    context: context,
                    title: "My interests",
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: (user["interests"] as List)
                          .map((interest) =>
                              _buildChip(context, interest.toString()))
                          .toList(),
                    ),
                  ),

                // Hobbies section
                if ((user["hobbies"] as List?)?.isNotEmpty ==
                    true)
                  _buildSection(
                    context: context,
                    title: "My hobbies",
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: (user["hobbies"] as List)
                          .map((hobby) =>
                              _buildChip(context, hobby.toString()))
                          .toList(),
                    ),
                  ),

                const SizedBox(height: 100),
              ],
            ),
          ),
        ],
      ),

      // Like / Nope buttons at bottom
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 40, vertical: 16),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // Nope
            GestureDetector(
              onTap: () => Navigator.pop(context, "nope"),
              child: Container(
                width: 65,
                height: 65,
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: const Icon(Icons.close,
                    color: Colors.red, size: 32),
              ),
            ),

            // Super like
            GestureDetector(
              onTap: () => Navigator.pop(context, "superlike"),
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.blue.withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: const Icon(Icons.star,
                    color: Colors.blue, size: 26),
              ),
            ),

            // Like
            GestureDetector(
              onTap: () => Navigator.pop(context, "like"),
              child: Container(
                width: 65,
                height: 65,
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: Icon(Icons.favorite,
                    color: AppColors.themePrimary(context), size: 32),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
      {required BuildContext context, required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(
          horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary(context),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildChip(BuildContext context, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Text(
        label,
        style: TextStyle(
            fontSize: 13, color: AppColors.textPrimary(context)),
      ),
    );
  }

  Widget _buildPhotoGallery() {
    final photos = user["photos"] as List?;
    final mainPhoto = user["photoUrl"];

    List<String> allPhotos = [];
    if (photos != null && photos.isNotEmpty) {
      allPhotos = List<String>.from(photos);
    } else if (mainPhoto != null) {
      allPhotos = [mainPhoto];
    }

    if (allPhotos.isEmpty) return _buildNoPhoto();

    final pageController = PageController();

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: pageController,
          itemCount: allPhotos.length,
          itemBuilder: (context, index) {
            return CachedNetworkImage(
              imageUrl: allPhotos[index],
              fit: BoxFit.cover,
              errorWidget: (c, u, e) => _buildNoPhoto(),
            );
          },
        ),
        if (allPhotos.length > 1)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                allPhotos.length,
                (index) => Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.8),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNoPhoto() {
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
              fontSize: 80,
              fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}