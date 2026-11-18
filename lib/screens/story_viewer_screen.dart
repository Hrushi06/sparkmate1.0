import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/services/story_service.dart';
import 'package:sparkmate/theme/app_colors.dart';

class StoryViewerScreen extends StatefulWidget {
  final String userName;
  final String? userPhoto;
  final List<Map<String, dynamic>> stories;

  const StoryViewerScreen({
    super.key,
    required this.userName,
    this.userPhoto,
    required this.stories,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  late AnimationController _progressController;
  final _storyService = StoryService();

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _startStory();
  }

  void _startStory() {
    // Mark current story as viewed
    final story = widget.stories[_currentIndex];
    _storyService.markAsViewed(story['storyId']);

    _progressController.reset();
    _progressController.forward();
    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _nextStory();
      }
    });
  }

  void _nextStory() {
    if (_currentIndex < widget.stories.length - 1) {
      setState(() => _currentIndex++);
      _startStory();
    } else {
      Navigator.pop(context);
    }
  }

  void _prevStory() {
    if (_currentIndex > 0) {
      setState(() => _currentIndex--);
      _startStory();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.stories[_currentIndex];
    final caption = story['caption'] ?? '';

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        // Tap left = prev, tap right = next
        onTapUp: (details) {
          final screenWidth = MediaQuery.of(context).size.width;
          if (details.globalPosition.dx < screenWidth / 3) {
            _prevStory();
          } else {
            _nextStory();
          }
        },
        // Long press = pause
        onLongPressStart: (_) => _progressController.stop(),
        onLongPressEnd: (_) => _progressController.forward(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Story image ─────────────────────────────────
            CachedNetworkImage(
              imageUrl: story['imageUrl'] ?? '',
              fit: BoxFit.contain,
              placeholder: (_, __) => const Center(
                child: CircularProgressIndicator(
                    color: AppColors.primary),
              ),
              errorWidget: (_, __, ___) => const Center(
                child: Icon(Icons.broken_image,
                    color: Colors.white54, size: 64),
              ),
            ),

            // ── Top: progress bars + user info ──────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  child: Column(
                    children: [
                      // Progress bars
                      Row(
                        children: List.generate(
                            widget.stories.length, (i) {
                          return Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 2),
                              height: 3,
                              child: i < _currentIndex
                                  ? Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(2),
                                      ),
                                    )
                                  : i == _currentIndex
                                      ? AnimatedBuilder(
                                          animation:
                                              _progressController,
                                          builder: (_, __) {
                                            return ClipRRect(
                                              borderRadius:
                                                  BorderRadius
                                                      .circular(2),
                                              child:
                                                  LinearProgressIndicator(
                                                value:
                                                    _progressController
                                                        .value,
                                                backgroundColor:
                                                    Colors.white30,
                                                valueColor:
                                                    const AlwaysStoppedAnimation(
                                                        Colors
                                                            .white),
                                                minHeight: 3,
                                              ),
                                            );
                                          },
                                        )
                                      : Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white30,
                                            borderRadius:
                                                BorderRadius.circular(
                                                    2),
                                          ),
                                        ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 12),

                      // User info row
                      Row(
                        children: [
                          // Avatar
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppColors.primarySoft,
                            backgroundImage: widget.userPhoto != null
                                ? NetworkImage(widget.userPhoto!)
                                : null,
                            child: widget.userPhoto == null
                                ? Text(
                                    widget.userName[0].toUpperCase(),
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 10),
                          // Name
                          Expanded(
                            child: Text(
                              widget.userName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          // Close button
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close,
                                color: Colors.white),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Bottom: caption ─────────────────────────────
            if (caption.isNotEmpty)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 30, 20, 40),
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
                  child: Text(
                    caption,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
