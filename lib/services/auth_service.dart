import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'dart:io' show Platform;
import 'package:flutter/services.dart' show PlatformException;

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
    // Sign out from Google too if signed in via Google
    final googleSignIn = GoogleSignIn();
    if (await googleSignIn.isSignedIn()) {
      await googleSignIn.signOut();
    }
    await _auth.signOut();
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