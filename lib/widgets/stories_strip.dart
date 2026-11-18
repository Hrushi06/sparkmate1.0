import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:sparkmate/services/story_service.dart';
import 'package:sparkmate/screens/story_viewer_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

/// Horizontal story strip — shows at the top of the swipe screen.
/// "Your Story" + circle for each user who posted a story in the last 24h.
class StoriesStrip extends StatefulWidget {
  const StoriesStrip({super.key});

  @override
  State<StoriesStrip> createState() => _StoriesStripState();
}

class _StoriesStripState extends State<StoriesStrip> {
  final _storyService = StoryService();
  final _currentUid = FirebaseAuth.instance.currentUser?.uid;
  bool _isLoading = true;

  // uid → [stories]
  Map<String, List<Map<String, dynamic>>> _groupedStories = {};
  // uid → {name, photoUrl}
  Map<String, Map<String, String?>> _userProfiles = {};
  // My stories
  List<Map<String, dynamic>> _myStories = [];

  @override
  void initState() {
    super.initState();
    _loadStories();
  }

  Future<void> _loadStories() async {
    try {
      final grouped = await _storyService.getActiveStories();

      // Separate my stories
      _myStories = grouped.remove(_currentUid) ?? [];

      // Load user profiles for each storyteller
      final profiles = <String, Map<String, String?>>{};
      for (final uid in grouped.keys) {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        final data = userDoc.data();
        profiles[uid] = {
          'name': data?['name'] ?? 'User',
          'photoUrl': data?['photoUrl'],
        };
      }

      if (mounted) {
        setState(() {
          _groupedStories = grouped;
          _userProfiles = profiles;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Add a new story ───────────────────────────────────────────
  Future<void> _addStory() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Add to your story',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.photo_library,
                    color: Colors.blue),
              ),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    const Icon(Icons.camera_alt, color: AppColors.primary),
              ),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1080,
      imageQuality: 80,
    );

    if (picked == null || !mounted) return;

    // Optional caption
    final captionController = TextEditingController();
    final caption = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: const Text('Add a caption'),
        content: TextField(
          controller: captionController,
          decoration: const InputDecoration(
            hintText: 'Write something... (optional)',
            border: OutlineInputBorder(),
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Skip'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, captionController.text.trim()),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary),
            child: const Text('Post',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (caption == null || !mounted) return;

    // Show posting indicator
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white)),
            SizedBox(width: 12),
            Text('Posting your story...'),
          ],
        ),
        duration: Duration(seconds: 3),
        backgroundColor: AppColors.primary,
      ),
    );

    try {
      await _storyService.postStory(
        imageFile: File(picked.path),
        caption: caption.isEmpty ? null : caption,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Story posted! ✨'),
            backgroundColor: Colors.green,
          ),
        );
        _loadStories(); // Refresh
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to post story: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── View stories ──────────────────────────────────────────────
  void _viewStories(
      String userName, String? userPhoto, List<Map<String, dynamic>> stories) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          userName: userName,
          userPhoto: userPhoto,
          stories: stories,
        ),
      ),
    ).then((_) => _loadStories()); // Refresh viewed status
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        height: 100,
        child: Center(
          child: CircularProgressIndicator(
              color: AppColors.primary, strokeWidth: 2),
        ),
      );
    }

    return SizedBox(
      height: 100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          // ── "Your Story" button ──────────────────────
          _buildMyStoryButton(),

          // ── Other users' stories ────────────────────
          ..._groupedStories.entries.map((entry) {
            final uid = entry.key;
            final stories = entry.value;
            final profile = _userProfiles[uid];
            
            // Fix 10: Null safety guard
            if (profile == null) return const SizedBox.shrink();
            
            final name = profile['name'] ?? 'User';
            final photo = profile['photoUrl'];
            final allViewed =
                stories.every((s) => _storyService.hasViewed(s));

            return _buildStoryCircle(
              name: name,
              photoUrl: photo,
              isViewed: allViewed,
              onTap: () => _viewStories(name, photo, stories),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMyStoryButton() {
    return GestureDetector(
      onTap: _myStories.isNotEmpty
          ? () => _viewStories('Your Story', null, _myStories)
          : _addStory,
      onLongPress: _addStory,
      child: Container(
        width: 72,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _myStories.isNotEmpty
                          ? AppColors.primary
                          : Colors.grey.shade300,
                      width: 2.5,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.grey.shade200,
                    child: Icon(
                      _myStories.isNotEmpty
                          ? Icons.person
                          : Icons.add,
                      color: _myStories.isNotEmpty
                          ? AppColors.primary
                          : Colors.grey,
                      size: 28,
                    ),
                  ),
                ),
                if (_myStories.isEmpty)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.add,
                          color: Colors.white, size: 14),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _myStories.isNotEmpty ? 'My Story' : 'Add Story',
              style: const TextStyle(fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoryCircle({
    required String name,
    String? photoUrl,
    required bool isViewed,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 72,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isViewed
                    ? null
                    : const LinearGradient(
                        colors: [
                          AppColors.primary,
                          AppColors.primaryDark,
                          Color(0xFFFFD200),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                border: isViewed
                    ? Border.all(color: Colors.grey.shade300, width: 2.5)
                    : null,
              ),
              padding: const EdgeInsets.all(2.5),
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Colors.grey.shade200,
                backgroundImage:
                    photoUrl != null ? NetworkImage(photoUrl) : null,
                child: photoUrl == null
                    ? Text(
                        name[0].toUpperCase(),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 20),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              name.split(' ').first,
              style: TextStyle(
                fontSize: 11,
                fontWeight:
                    isViewed ? FontWeight.normal : FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
