import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'phone_login_screen.dart';
import 'profile_setup_screen.dart';
import 'package:sparkmate/screens/main_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

/// Decides what the app shows: login, profile setup or the main tabs.
///
/// This is the only place that switches between them. Login and setup
/// screens never navigate to the next step themselves; they just sign in
/// or save the profile and AuthGate follows. Because AuthGate stays at the
/// bottom of the navigation stack, signing out (or deleting the account)
/// always lands back on the login screen.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  /// True while a login screen is still finishing a sign-in (device check,
  /// writing the new account's first data). The login screen stays on
  /// screen until then, so it can show errors and its own progress.
  static final ValueNotifier<bool> signingIn = ValueNotifier(false);

  /// Whether a user document counts as a finished profile.
  static bool hasProfile(Map<String, dynamic>? data) =>
      data != null && data['name'] != null && data['age'] != null && data['bio'] != null;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: signingIn,
      builder: (context, busy, _) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, authSnapshot) {
          if (authSnapshot.connectionState == ConnectionState.waiting) {
            return const _LoadingScreen();
          }
          final user = authSnapshot.data;
          if (user == null || busy) return const PhoneLoginScreen();
          return _ProfileGate(key: ValueKey(user.uid), uid: user.uid);
        },
      ),
    );
  }
}

/// Follows the signed-in user's profile, so finishing setup switches
/// straight to the main tabs.
class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key, required this.uid});
  final String uid;

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  bool? _hasProfile;

  @override
  void initState() {
    super.initState();
    _sub = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.uid)
        .snapshots(includeMetadataChanges: true)
        .listen((snap) {
      // Offline with nothing cached says "no document"; wait for the
      // server rather than sending an existing user to setup.
      if (!snap.exists && snap.metadata.isFromCache) return;
      final complete = AuthGate.hasProfile(snap.data());
      if (complete != _hasProfile && mounted) setState(() => _hasProfile = complete);
    }, onError: (Object e) {
      debugPrint('AuthGate profile listener: $e');
      if (_hasProfile == null && mounted) setState(() => _hasProfile = false);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (_hasProfile) {
      case null:
        return const _LoadingScreen();
      case false:
        return const ProfileSetupScreen();
      case true:
        return const MainScreen();
    }
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.themePrimaryLight(context),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.local_fire_department,
                color: AppColors.themePrimary(context),
                size: 64,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'SparkMate',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: AppColors.themePrimary(context),
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 48),
            CircularProgressIndicator(color: AppColors.themePrimary(context)),
          ],
        ),
      ),
    );
  }
}
