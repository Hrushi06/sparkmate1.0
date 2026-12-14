import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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

  // ── Phone number + password + OTP ───────────────────────────────────
  //
  // Accounts are phone accounts: the number is verified once by SMS code
  // (Firebase Phone Auth). Firebase has no "phone + password" login, so the
  // password is stored on a linked email/password login whose address is
  // made from the number ([emailForPhone]); it is never shown or mailed.

  static const _phoneEmailDomain = 'phone.sparkmate.app';

  /// "+919876543210" → "919876543210@phone.sparkmate.app".
  static String emailForPhone(String e164) =>
      '${e164.replaceAll(RegExp(r'[^0-9]'), '')}@$_phoneEmailDomain';

  /// True for the made-up addresses above (not a real inbox).
  static bool isPhoneEmail(String? email) =>
      email != null && email.endsWith('@$_phoneEmailDomain');

  /// Log in with number and password.
  Future<UserCredential> signInWithPhonePassword(String e164, String password) =>
      _auth.signInWithEmailAndPassword(email: emailForPhone(e164), password: password);

  /// Sends (or re-sends) the SMS code. [onAutoVerified] fires on Android
  /// when the code is read from the SMS automatically.
  Future<void> sendOtp({
    required String e164,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(PhoneAuthCredential credential) onAutoVerified,
    required void Function(FirebaseAuthException e) onFailed,
    int? resendToken,
  }) =>
      _auth.verifyPhoneNumber(
        phoneNumber: e164,
        forceResendingToken: resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: onAutoVerified,
        verificationFailed: onFailed,
        codeSent: onCodeSent,
        codeAutoRetrievalTimeout: (_) {},
      );

  static PhoneAuthCredential otpCredential(String verificationId, String code) =>
      PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code);

  /// Signs in with a verified SMS code.
  Future<UserCredential> signInWithOtp(PhoneAuthCredential credential) =>
      _auth.signInWithCredential(credential);

  /// Sets (or replaces) the password of the signed-in phone account.
  Future<void> setPassword(String e164, String password) async {
    final user = _auth.currentUser!;
    final hasPassword = user.providerData.any((p) => p.providerId == 'password');
    if (hasPassword) {
      await user.updatePassword(password);
    } else {
      await user.linkWithCredential(
          EmailAuthProvider.credential(email: emailForPhone(e164), password: password));
    }
  }

  /// Whether the signed-in account already finished signing up (has a
  /// password), as opposed to one made just now by an SMS code.
  bool get currentHasPassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ?? false;

  Future<void> signOut() async {
    // Stop this phone getting the account's notifications.
    await NotificationService.detachDevice();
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

  Future<bool> hasProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    final data = doc.data();
    return data != null &&
        data['name'] != null &&
        data['age'] != null &&
        data['bio'] != null;
  }
}