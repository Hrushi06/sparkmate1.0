import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:sparkmate/services/profile_link_service.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/screens/call_screen.dart';
import 'package:sparkmate/services/call_service.dart';
import 'package:sparkmate/services/incoming_call_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sparkmate/screens/swipe_screen.dart';
import 'package:sparkmate/screens/match_list_screen.dart';
import 'package:sparkmate/screens/who_liked_you_screen.dart';
import 'package:sparkmate/screens/pulse_screen.dart';
import 'package:sparkmate/services/pulse_service.dart';
import 'package:sparkmate/services/age_service.dart';
import 'package:sparkmate/screens/profile_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/services/notification_service.dart';
import 'package:sparkmate/services/location_service.dart';
import 'package:sparkmate/theme/app_type.dart';

/// App shell. Five tabs with Discover in the middle; opens on Discover.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  static const pulseTab = 1;
  static const likesTab = 3;

  /// The tab on screen, so tabs can refresh when they're opened.
  static final ValueNotifier<int> selectedTab = ValueNotifier(_MainScreenState._discoverIndex);

  /// Set to switch tabs from outside (e.g. tapping the Daily Pulse push).
  static final ValueNotifier<int?> requestedTab = ValueNotifier(null);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  StreamSubscription? _incomingCallSub;
  static const _discoverIndex = 2;
  // Starts on the tab that was open last time this screen existed (it can be
  // rebuilt while the app runs), so coming back never jumps to Discover.
  int _currentIndex = MainScreen.selectedTab.value;

  static const _appChannel = MethodChannel('sparkmate/app');

  final List<Widget> _screens = const [
    ProfileScreen(),
    PulseScreen(),
    SwipeScreen(),
    WhoLikedYouScreen(),
    MatchListScreen(),
  ];

  static const _tabs = [
    _Tab(Icons.person_outline_rounded, Icons.person_rounded, "Profile"),
    _Tab(Icons.bolt_outlined, Icons.bolt_rounded, "Pulse"),
    _Tab(Icons.favorite_border_rounded, Icons.favorite_rounded, "Discover"),
    _Tab(Icons.star_border_rounded, Icons.star_rounded, "Likes"),
    _Tab(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, "Chats", hasBadge: true),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MainScreen.requestedTab.addListener(_onTabRequested);
    _onTabRequested();
    // A shared profile link (QR / message) that opened the app.
    ProfileLinkService.pending.addListener(_openProfileLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openProfileLink());
    _setOnline(true);
    _listenForCalls();
    // Ask for notifications first, then location, so the prompts never overlap.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(AgeService.sync());
      await NotificationService.initialize();
      await _maybeAskForLocation();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MainScreen.requestedTab.removeListener(_onTabRequested);
    ProfileLinkService.pending.removeListener(_openProfileLink);
    _incomingCallSub?.cancel();
    _setOnline(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setOnline(true);
      _refreshPulse();
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _setOnline(false);
    }
  }

  void _openProfileLink() {
    if (mounted && ProfileLinkService.pending.value != null) {
      ProfileLinkService.openPending(context);
    }
  }

  void _onTabRequested() {
    final tab = MainScreen.requestedTab.value;
    if (tab == null) return;
    MainScreen.requestedTab.value = null;
    _select(tab);
  }

  void _select(int index) {
    if (index == MainScreen.pulseTab) _refreshPulse();
    MainScreen.selectedTab.value = index;
    if (mounted) setState(() => _currentIndex = index);
  }

  /// Keeps the Pulse tab (and its "not answered yet" dot) current.
  void _refreshPulse() {
    unawaited(PulseService.refresh().then<void>((_) {},
        onError: (Object e) => debugPrint('Pulse refresh failed: $e')));
  }

  /// Presence for the chat header ("online" / "active 5m ago").
  void _setOnline(bool online) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    FirebaseFirestore.instance.collection('users').doc(uid).set({
      'isOnline': online,
      'lastActive': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).catchError((_) {});
  }

  /// Opens the call screen when someone rings this user.
  void _listenForCalls() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    // Get the call relay list ready before any call starts.
    CallService.prefetchIceServers();
    _incomingCallSub = CallService.incomingCalls(uid).listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        final data = change.doc.data();
        if (data == null) continue;
        final created = (data['createdAt'] as Timestamp?)?.toDate();
        final stale = created != null &&
            DateTime.now().difference(created) > CallService.ringTimeout;
        if (stale || CallScreen.activeCallIds.contains(change.doc.id)) continue;
        if (CallScreen.inCall) {
          // Already on a call: tell the caller we're busy.
          change.doc.reference.update({'status': 'declined'}).catchError((_) {});
          continue;
        }
        if (!mounted) return;
        IncomingCallService.open(change.doc.id, data);
      }
    }, onError: (e) => debugPrint('Incoming call listener: $e'));
    // A call answered on the native ringing screen while the app started.
    IncomingCallService.requestPermissions();
    IncomingCallService.resumePending();
  }

  static const _locationPromptKey = 'location_prompt_dismissed_at';
  static const _locationPromptCooldown = Duration(days: 3);

  /// Location is asked here, once the user is fully signed in, instead of
  /// during signup. If it's already allowed we just refresh it silently.
  Future<void> _maybeAskForLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        await LocationService.updateUserLocation();
        return;
      }
      if (permission == LocationPermission.deniedForever) return;

      final prefs = await SharedPreferences.getInstance();
      final dismissedAt = prefs.getInt(_locationPromptKey);
      if (dismissedAt != null &&
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(dismissedAt)) <
              _locationPromptCooldown) {
        return;
      }

      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      final allow = await _showLocationSheet();
      if (allow == true) {
        await prefs.remove(_locationPromptKey);
        final ok = await LocationService.updateUserLocation();
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Couldn't get your location. Turn on location services and try again."),
          ));
        }
      } else {
        await prefs.setInt(_locationPromptKey, DateTime.now().millisecondsSinceEpoch);
      }
    } catch (e) {
      debugPrint("Location prompt failed: $e");
    }
  }

  Future<bool?> _showLocationSheet() {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface(context),
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: AppColors.themePrimaryLight(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.location_on_outlined, size: 36, color: AppColors.themePrimary(context)),
              ),
              const SizedBox(height: 18),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: "Find people ", style: AppType.serif(context, size: 28)),
                  TextSpan(
                    text: "near you",
                    style: AppType.serif(context, size: 28, italic: true, color: AppColors.themePrimary(context)),
                  ),
                ]),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                "Allow location so we can show you matches nearby. Others only see your city, never your exact spot.",
                textAlign: TextAlign.center,
                style: AppType.sans(context, size: 14, height: 1.45, color: AppColors.textSecondary(context)),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text("Allow location",
                      style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: AppColors.cta(context),
                    foregroundColor: AppColors.onCta(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext, false),
                child: Text("Not now",
                    style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Back on the tabs themselves: leave the app running in the background
    // (like Home) instead of closing it, so reopening lands on the same tab.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onRootBack();
      },
      child: Scaffold(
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
    ));
  }

  Future<void> _onRootBack() async {
    if (Platform.isAndroid) {
      try {
        await _appChannel.invokeMethod('moveTaskToBack');
        return;
      } catch (e) {
        debugPrint('moveTaskToBack failed: $e');
      }
    }
    await SystemNavigator.pop();
  }

  Widget _buildNavItem(int index, _Tab tab) {
    final isActive = _currentIndex == index;
    final iconColor = isActive ? AppColors.themePrimary(context) : AppColors.textTertiary(context);
    final labelColor = isActive ? AppColors.textPrimary(context) : AppColors.textTertiary(context);

    Widget icon = Icon(isActive ? tab.activeIcon : tab.icon, color: iconColor, size: 25);
    if (index == MainScreen.pulseTab) {
      // Dot until today's Pulse is answered.
      final base = icon;
      icon = ValueListenableBuilder<PulseFeed?>(
        valueListenable: PulseService.feed,
        builder: (context, feed, _) => Badge(
          isLabelVisible: feed != null && !feed.answered,
          backgroundColor: AppColors.themePrimary(context),
          smallSize: 8,
          child: base,
        ),
      );
    } else if (tab.hasBadge) {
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
        onTap: () => _select(index),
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
