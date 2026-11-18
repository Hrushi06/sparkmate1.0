import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:sparkmate/theme/app_colors.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  String _searchType = "Name"; // "Name" or "Interest"

  // Loaded once (not a live stream of every user), without you, people you
  // blocked, or anyone in ghost mode.
  late final Future<List<Map<String, dynamic>>> _people = _loadPeople();

  Future<List<Map<String, dynamic>>> _loadPeople() async {
    final me = FirebaseAuth.instance.currentUser!.uid;
    final blocked = await MatchService().getBlockedUserIds(me);
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .limit(300)
        .get();
    return snap.docs
        .where((d) => d.id != me && !blocked.contains(d.id))
        .map((d) => {...d.data(), 'uid': d.id})
        .where((u) => u['isGhostMode'] != true && u['isBanned'] != true)
        .where((u) => (u['name'] as String? ?? '').isNotEmpty)
        .toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: const Text("Search", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.surface(context),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _searchType = "Name";
                          _searchQuery = "";
                          _searchController.clear();
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _searchType == "Name" 
                                ? AppColors.themePrimary(context) 
                                : AppColors.surfaceAlt(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              "By Name",
                              style: TextStyle(
                                color: _searchType == "Name" ? Colors.white : AppColors.textSecondary(context),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _searchType = "Interest";
                          _searchQuery = "";
                          _searchController.clear();
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _searchType == "Interest" 
                                ? AppColors.themePrimary(context) 
                                : AppColors.surfaceAlt(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              "By Interest",
                              style: TextStyle(
                                color: _searchType == "Interest" ? Colors.white : AppColors.textSecondary(context),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: _searchType == "Name" ? "Search by username..." : "Search by interest (e.g. Travel)...",
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: AppColors.inputFill(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim().toLowerCase();
                    });
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _searchQuery.isEmpty
                ? _buildEmptyState()
                : _buildSearchResults(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_rounded, size: 80, color: AppColors.textTertiary(context)),
          const SizedBox(height: 16),
          Text(
            "Find your Spark",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Search for specific users or discover\npeople who share your interests.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: AppColors.textSecondary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _people,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text("Couldn't load people. Check your connection.",
                style: TextStyle(color: AppColors.textSecondary(context))),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final results = snapshot.data!.where((data) {
          if (_searchType == "Name") {
            final name = (data['name'] as String? ?? "").toLowerCase();
            return name.contains(_searchQuery);
          } else {
            final interests = List<String>.from(data['interests'] ?? []);
            return interests.any((interest) => interest.toLowerCase().contains(_searchQuery));
          }
        }).toList();

        if (results.isEmpty) {
          return Center(
            child: Text("No results found.", style: TextStyle(color: AppColors.textSecondary(context))),
          );
        }

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.75,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: results.length,
          itemBuilder: (context, index) {
            return _buildUserCard(results[index]);
          },
        );
      },
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user) {
    final String? photoUrl = (user['photoUrls'] != null && (user['photoUrls'] as List).isNotEmpty)
        ? user['photoUrls'][0]
        : user['photoUrl'];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProfileDetailScreen(user: user)),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: AppColors.surface(context),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.hardEdge,
        child: Stack(
          fit: StackFit.expand,
          children: [
            photoUrl != null
                ? CachedNetworkImage(
                    imageUrl: photoUrl,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(color: AppColors.surfaceAlt(context)),
                    errorWidget: (context, url, error) => const Icon(Icons.person, size: 50),
                  )
                : Container(
                    color: AppColors.themePrimary(context),
                    child: const Icon(Icons.person, size: 50, color: Colors.white),
                  ),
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
                    colors: [Colors.black.withOpacity(0.8), Colors.transparent],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${user['name'] ?? 'User'}, ${user['age'] ?? ''}",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
