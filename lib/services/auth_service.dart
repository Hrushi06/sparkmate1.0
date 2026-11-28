import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'dart:io' show Platform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:sparkmate/services/notification_service.dart';
import 'package:sparkmate/services/pulse_service.dart';
import 'package:sparkmate/services/revenue_cat_service.dart';

class AuthService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> signUp(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> signOut() async {
    // Stop this phone getting the account's notifications.
    await NotificationService.detachDevice();
    // Sign out from Google too if signed in via Google
    try {
      final googleSignIn = GoogleSignIn();
      if (await googleSignIn.isSignedIn()) {
        await googleSignIn.signOut();
      }
    } catch (_) {}
    await RevenueCatService.logout();
    PulseService.clear();
    await _auth.signOut();
  }

  /// Permanently deletes the signed-in user's account and data.
  ///
  /// The `deleteAccount` Cloud Function removes everything (matches, chats,
  /// photos, the login). If the function isn't deployed yet, the app removes
  /// what the Firestore rules let it and deletes the login itself.
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await Backend.call('deleteAccount');
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'not-found' && e.code != 'unimplemented') rethrow;
      await _deleteAccountOnDevice(user);
    }
    await signOut();
  }

  Future<void> _deleteAccountOnDevice(User user) async {
    final userRef = _db.collection('users').doc(user.uid);
    await userRef.collection('private').doc('info').delete().catchError((_) {});
    await userRef.delete();
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        throw Exception(
            'For your security, please log out, log back in and try again.');
      }
      rethrow;
    }
  }

  // ── Google Sign-In ──────────────────────────────────────────────────
  Future<UserCredential?> signInWithGoogle() async {
    try {
      // Force account chooser to appear every time
      final googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
      await googleSignIn.signOut();

      // Trigger the Google Sign-In flow
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

      // User cancelled the sign-in
      if (googleUser == null) return null;

      // Obtain the auth details from the Google request
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      // Create a new credential for Firebase
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Sign in to Firebase with the Google credential
      final userCredential = await _auth.signInWithCredential(credential);

      // If this is a new user, create their Firestore document
      final user = userCredential.user!;
      final docRef = _db.collection('users').doc(user.uid);
      final doc = await docRef.get();

      if (!doc.exists) {
        await docRef.collection('private').doc('info').set(
            {'email': user.email ?? ''}, SetOptions(merge: true));
        await docRef.set({
          'uid': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
          'authProvider': 'google',
          // Deliberately NOT setting name/age so ProfileSetupScreen is triggered.
        }, SetOptions(merge: true));
      }

      return userCredential;
    } on PlatformException catch (e) {
      // Common cause: SHA-1 fingerprint not added to Firebase Console
      throw Exception(
        'Google Sign-In failed (${e.code}). '
        'Make sure your SHA-1 fingerprint is added in Firebase Console > '
        'Project Settings > Your Android App.',
      );
    } on FirebaseAuthException catch (e) {
      throw Exception('Firebase error: ${e.message}');
    }
  }


  // ── Apple Sign-In ───────────────────────────────────────────────────
  Future<UserCredential?> signInWithApple() async {
    if (!Platform.isIOS && !Platform.isMacOS) {
      throw UnsupportedError('Apple Sign-In is only supported on iOS/macOS');
    }

    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );

    final oauthCredential = OAuthProvider('apple.com').credential(
      idToken: appleCredential.identityToken,
      accessToken: appleCredential.authorizationCode,
    );

    final userCredential = await _auth.signInWithCredential(oauthCredential);

    // If this is a new user, create their Firestore document
    final user = userCredential.user!;
    final docRef = _db.collection('users').doc(user.uid);
    final doc = await docRef.get();

    if (!doc.exists) {
      await docRef.collection('private').doc('info').set(
          {'email': user.email ?? ''}, SetOptions(merge: true));
      await docRef.set({
        'uid': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
        'authProvider': 'apple',
      }, SetOptions(merge: true));
    }

    return userCredential;
  }

  Future<bool> hasProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    final data = doc.data();
    return data != null &&
        data['name'] != null &&
        data['age'] != null &&
        data['bio'] != null;
  }
}