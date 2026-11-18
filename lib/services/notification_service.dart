import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static Future<void> initialize(BuildContext context) async {
    try {
      // Request permission
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus ==
          AuthorizationStatus.authorized) {
        // Save FCM token to Firestore
        await saveToken();

        // Handle foreground messages
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          if (message.notification != null) {
            _showInAppNotification(
              context,
              message.notification!.title ?? "",
              message.notification!.body ?? "",
            );
          }
        });
      }
    } catch (e) {
      debugPrint("NotificationService initialization failed: $e");
    }
  }

  static Future<void> saveToken() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      final token = await _messaging.getToken();
      if (token != null) {
        await _tokenRef(uid).set({"fcmToken": token}, SetOptions(merge: true));
      }

      // Refresh token when it changes
      _messaging.onTokenRefresh.listen((newToken) async {
        try {
          await _tokenRef(uid)
              .set({"fcmToken": newToken}, SetOptions(merge: true));
        } catch (e) {
          debugPrint("Error saving refreshed FCM token: $e");
        }
      });
    } catch (e) {
      debugPrint("Error saving FCM token: $e");
    }
  }

  static void _showInAppNotification(
      BuildContext context, String title, String body) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.notifications,
                color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    body,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // Private doc: only the owner (and Cloud Functions) can read the token.
  static DocumentReference<Map<String, dynamic>> _tokenRef(String uid) =>
      FirebaseFirestore.instance
          .collection("users")
          .doc(uid)
          .collection("private")
          .doc("info");

  // Like, match and message notifications are sent by Cloud Functions
  // (see functions/index.js), so the app never writes them itself.
}
