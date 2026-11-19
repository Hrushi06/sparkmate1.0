import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sparkmate/screens/swipe_screen.dart';
import 'package:sparkmate/screens/match_list_screen.dart';
import 'package:sparkmate/screens/who_liked_you_screen.dart';
import 'package:sparkmate/screens/confession_feed_screen.dart';
import 'package:sparkmate/screens/profile_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/services/notification_service.dart';

/// App shell. Five tabs with Discover in the middle; opens on Discover.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  static const _discoverIndex = 2;
  int _currentIndex = _discoverIndex;

  final List<Widget> _screens = const [
    ProfileScreen(),
    ConfessionFeedScreen(),
    SwipeScreen(),
    WhoLikedYouScreen(),
    MatchListScreen(),
  ];

  static const _tabs = [
    _Tab(Icons.person_outline_rounded, Icons.person_rounded, "Profile"),
    _Tab(Icons.local_fire_department_outlined, Icons.local_fire_department, "Confess"),
    _Tab(Icons.favorite_border_rounded, Icons.favorite_rounded, "Discover"),
    _Tab(Icons.star_border_rounded, Icons.star_rounded, "Likes"),
    _Tab(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, "Chats", hasBadge: true),
  ];

  @override
  void initState() {
    super.initState();
    // Initialize push notifications safely
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.initialize(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.background(context),
          border: Border(top: BorderSide(color: AppColors.divider(context))),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
            child: Row(
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(child: _buildNavItem(i, _tabs[i])),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, _Tab tab) {
    final isActive = _currentIndex == index;
    final iconColor = isActive ? AppColors.themePrimary(context) : AppColors.textTertiary(context);
    final labelColor = isActive ? AppColors.textPrimary(context) : AppColors.textTertiary(context);

    Widget icon = Icon(isActive ? tab.activeIcon : tab.icon, color: iconColor, size: 25);
    if (tab.hasBadge) {
      icon = Badge(
        backgroundColor: AppColors.themePrimary(context),
        smallSize: 8,
        child: icon,
      );
    }

    return Semantics(
      selected: isActive,
      button: true,
      label: tab.label,
      child: InkResponse(
        onTap: () => setState(() => _currentIndex = index),
        radius: 36,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 4),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  color: labelColor,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool hasBadge;
  const _Tab(this.icon, this.activeIcon, this.label, {this.hasBadge = false});
}
