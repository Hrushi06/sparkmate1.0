import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:sparkmate/services/device_safety_service.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:sparkmate/screens/auth_gate.dart';
import 'package:sparkmate/theme/app_colors.dart';

// ─── Floating particle data ───────────────────────────────────────────────────
class _Particle {
  final double x, y, size, opacity, speed;
  final String symbol;
  _Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.opacity,
    required this.speed,
    required this.symbol,
  });
}

/// What the screen is doing right now.
enum _Mode { login, signup, forgot }

/// Login is by password or by SMS code.
enum _LoginMethod { password, otp }

/// Steps inside a mode: fill the form, type the SMS code, (reset only)
/// choose a new password.
enum _Step { form, otp, newPassword }

/// Sign in and sign up with a mobile number.
///
/// * Log in: number + password, or number + SMS code (OTP).
/// * Sign up: name, number and password, then the SMS code proves the
///   number is yours.
/// * Forgot password: SMS code, then a new password.
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen>
    with TickerProviderStateMixin {
  _Mode _mode = _Mode.login;
  _LoginMethod _method = _LoginMethod.password;
  _Step _step = _Step.form;
  bool get _isLogin => _mode == _Mode.login;

  // ── Controllers ──────────────────────────────────────────────────────────────
  final _fullNameCtrl = TextEditingController();
  final _countryCtrl = TextEditingController(text: '+91');
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  // ── State ────────────────────────────────────────────────────────────────────
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  final _authService = AuthService();

  String? _verificationId;
  int? _resendToken;
  String _e164 = '';
  int _resendIn = 0;
  Timer? _resendTimer;

  // ── Animation controllers ────────────────────────────────────────────────────
  late AnimationController _bgController;
  late AnimationController _floatController;

  // ── Particles ────────────────────────────────────────────────────────────────
  final List<_Particle> _particles = [];
  final _rng = Random();

  // ── Motivational taglines ────────────────────────────────────────────────────
  final List<String> _taglines = [
    'Your love story starts here 💫',
    'Someone is waiting for you ❤️',
    'Find the spark that changes everything ✨',
    'Be bold. Be you. Be loved 🌹',
  ];
  int _taglineIndex = 0;
  late AnimationController _taglineController;
  late Animation<double> _taglineFade;

  @override
  void initState() {
    super.initState();
    _generateParticles();

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _taglineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _taglineFade = CurvedAnimation(
        parent: _taglineController, curve: Curves.easeInOut);
    _taglineController.forward();

    // Cycle taglines
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 3));
      if (!mounted) return false;
      await _taglineController.reverse();
      if (!mounted) return false;
      setState(() => _taglineIndex =
          (_taglineIndex + 1) % _taglines.length);
      _taglineController.forward();
      return true;
    });
  }

  void _generateParticles() {
    const symbols = ['❤️', '✨', '💫', '🌟', '💕', '⭐'];
    for (int i = 0; i < 18; i++) {
      _particles.add(_Particle(
        x: _rng.nextDouble(),
        y: _rng.nextDouble(),
        size: 10 + _rng.nextDouble() * 16,
        opacity: 0.3 + _rng.nextDouble() * 0.5,
        speed: 0.5 + _rng.nextDouble() * 1.5,
        symbol: symbols[_rng.nextInt(symbols.length)],
      ));
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _bgController.dispose();
    _floatController.dispose();
    _taglineController.dispose();
    _fullNameCtrl.dispose();
    _countryCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _otpCtrl.dispose();
    // Left half-way through a password reset: don't stay signed in.
    if (_mode == _Mode.forgot && _step == _Step.newPassword) {
      AuthGate.signingIn.value = false;
    }
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  /// The number in international format, or null (and a message) if it
  /// doesn't look like a phone number.
  String? _readPhone() {
    var cc = _countryCtrl.text.trim().replaceAll(RegExp(r'[^0-9]'), '');
    var number = _phoneCtrl.text.trim().replaceAll(RegExp(r'[^0-9]'), '');
    if (cc.isEmpty) cc = '91';
    // People often type a leading 0 (or the country code) out of habit.
    if (number.startsWith('0')) number = number.substring(1);
    if (number.length > 10 && number.startsWith(cc)) {
      number = number.substring(cc.length);
    }
    final ok = cc == '91' ? number.length == 10 : number.length >= 6 && number.length <= 14;
    if (!ok) {
      _snack('Enter a valid mobile number 📱');
      return null;
    }
    return '+$cc$number';
  }

  void _switchMode(_Mode mode) {
    setState(() {
      _mode = mode;
      _step = _Step.form;
      _passwordCtrl.clear();
      _confirmPasswordCtrl.clear();
      _otpCtrl.clear();
      _verificationId = null;
    });
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendIn = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  bool _checkNewPassword() {
    final password = _passwordCtrl.text.trim();
    if (password.length < 6) {
      _snack('Password must be at least 6 characters 🔒');
      return false;
    }
    if (password != _confirmPasswordCtrl.text.trim()) {
      _snack('Passwords do not match 🔐');
      return false;
    }
    return true;
  }

  // ── Main button ──────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_step == _Step.otp) return _verifyOtp();
    if (_step == _Step.newPassword) return _saveNewPassword();

    final phone = _readPhone();
    if (phone == null) return;

    switch (_mode) {
      case _Mode.login:
        if (_method == _LoginMethod.password) return _passwordLogin(phone);
        return _sendOtp(phone);
      case _Mode.signup:
        if (_fullNameCtrl.text.trim().isEmpty) {
          _snack('Please enter your name 😊');
          return;
        }
        if (!_checkNewPassword()) return;
        setState(() => _isLoading = true);
        try {
          await DeviceSafetyService().checkDeviceEligibility();
        } on FirebaseAuthException catch (e) {
          _snack(_friendlyError(e.code));
          if (mounted) setState(() => _isLoading = false);
          return;
        } catch (_) {
          // Device check unavailable: carry on, the server checks again.
        }
        return _sendOtp(phone);
      case _Mode.forgot:
        return _sendOtp(phone);
    }
  }

  Future<void> _passwordLogin(String phone) async {
    final password = _passwordCtrl.text.trim();
    if (password.isEmpty) {
      _snack('Enter your password 🔑');
      return;
    }
    setState(() => _isLoading = true);
    // AuthGate keeps this screen up until we're done, then moves on to
    // profile setup or the main tabs by itself.
    AuthGate.signingIn.value = true;
    try {
      final cred = await _authService.signInWithPhonePassword(phone, password);
      await DeviceSafetyService().bindDeviceToUser(cred.user!.uid);
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_friendlyError(e.code));
      await FirebaseAuth.instance.signOut().catchError((_) {});
    } catch (e) {
      debugPrint('Sign-in failed: $e');
      if (mounted) _snack('Something went wrong. Check your connection and try again.');
    } finally {
      AuthGate.signingIn.value = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendOtp(String phone, {bool resend = false}) async {
    setState(() => _isLoading = true);
    _e164 = phone;
    try {
      await _authService.sendOtp(
        e164: phone,
        resendToken: resend ? _resendToken : null,
        onCodeSent: (id, token) {
          if (!mounted) return;
          _verificationId = id;
          _resendToken = token;
          setState(() {
            _isLoading = false;
            _step = _Step.otp;
            _otpCtrl.clear();
          });
          _startResendTimer();
          _snack('Code sent to $phone 📩');
        },
        // Android can read the SMS itself; no typing needed.
        onAutoVerified: (credential) {
          if (!mounted || _step == _Step.newPassword) return;
          if (credential.smsCode != null) _otpCtrl.text = credential.smsCode!;
          _completeWithCredential(credential);
        },
        onFailed: (e) {
          debugPrint('verifyPhoneNumber failed: ${e.code} ${e.message}');
          if (!mounted) return;
          setState(() => _isLoading = false);
          _snack(_friendlyError(e.code));
        },
      );
    } catch (e) {
      debugPrint('sendOtp failed: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        _snack("Couldn't send the code. Try again.");
      }
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6 || _verificationId == null) {
      _snack('Enter the 6-digit code 🔢');
      return;
    }
    await _completeWithCredential(AuthService.otpCredential(_verificationId!, code));
  }

  bool _completing = false;

  /// The number is verified: finish logging in, signing up or resetting.
  Future<void> _completeWithCredential(PhoneAuthCredential credential) async {
    if (_completing) return;
    _completing = true;
    setState(() => _isLoading = true);
    AuthGate.signingIn.value = true;
    var keepHolding = false;
    try {
      final result = await _authService.signInWithOtp(credential);
      final user = result.user!;
      final hasPassword = _authService.currentHasPassword;

      switch (_mode) {
        case _Mode.login:
          if (!hasPassword) {
            await _dropUnfinished(user);
            _snack('No account with this number yet. Sign up first ✨');
            _switchMode(_Mode.signup);
            return;
          }
          await DeviceSafetyService().bindDeviceToUser(user.uid);
          break;

        case _Mode.signup:
          if (hasPassword) {
            await FirebaseAuth.instance.signOut();
            _snack('This number is already registered. Log in instead 📱');
            _switchMode(_Mode.login);
            return;
          }
          await _authService.setPassword(_e164, _passwordCtrl.text.trim());
          final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
          // Public profile: visible to other signed-in users.
          // Birthday (and so age) is asked in profile setup, not at signup.
          await userRef.set({
            'uid': user.uid,
            'fullName': _fullNameCtrl.text.trim(),
            'name': _fullNameCtrl.text.trim(),
            'authProvider': 'phone',
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          // Private details: only this user can read them.
          await userRef.collection('private').doc('info').set({
            'phone': _e164,
          }, SetOptions(merge: true));
          await DeviceSafetyService().bindDeviceToUser(user.uid);
          break;

        case _Mode.forgot:
          if (!hasPassword) {
            await _dropUnfinished(user);
            _snack('No account with this number. Sign up first ✨');
            _switchMode(_Mode.signup);
            return;
          }
          // Stay signed in on this screen until the new password is saved.
          keepHolding = true;
          setState(() {
            _step = _Step.newPassword;
            _passwordCtrl.clear();
            _confirmPasswordCtrl.clear();
          });
          break;
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('OTP sign-in failed: ${e.code} ${e.message}');
      if (mounted) _snack(_friendlyError(e.code));
      if (FirebaseAuth.instance.currentUser != null && !_authService.currentHasPassword) {
        await _dropUnfinished(FirebaseAuth.instance.currentUser!);
      }
    } catch (e) {
      debugPrint('OTP sign-in failed: $e');
      if (mounted) _snack('Something went wrong. Check your connection and try again.');
    } finally {
      _completing = false;
      if (!keepHolding) AuthGate.signingIn.value = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// An SMS code made a brand-new login for a number that never finished
  /// signing up: remove it again so the number stays free.
  Future<void> _dropUnfinished(User user) async {
    try {
      await user.delete();
    } catch (_) {
      await FirebaseAuth.instance.signOut().catchError((_) {});
    }
  }

  Future<void> _saveNewPassword() async {
    if (!_checkNewPassword()) return;
    setState(() => _isLoading = true);
    try {
      await _authService.setPassword(_e164, _passwordCtrl.text.trim());
      await DeviceSafetyService().bindDeviceToUser(FirebaseAuth.instance.currentUser!.uid);
      _snack('Password updated. Welcome back 💫');
      AuthGate.signingIn.value = false; // AuthGate opens the app.
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_friendlyError(e.code));
    } catch (e) {
      debugPrint('Password reset failed: $e');
      if (mounted) _snack("Couldn't save the password. Try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelReset() async {
    await FirebaseAuth.instance.signOut().catchError((_) {});
    AuthGate.signingIn.value = false;
    _switchMode(_Mode.login);
  }

  String _friendlyError(String code) {
    switch (code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'Wrong number or password. Try again or log in with OTP 🔑';
      case 'invalid-email':
      case 'invalid-phone-number':
        return 'Enter a valid mobile number 📱';
      case 'invalid-verification-code':
        return 'That code is not right. Check the SMS and try again 🔢';
      case 'session-expired':
      case 'code-expired':
        return 'The code expired. Tap "Resend code" ⏳';
      case 'credential-already-in-use':
      case 'email-already-in-use':
        return 'This number is already registered. Log in instead 📱';
      case 'weak-password':
        return 'Password is too weak. Make it stronger 💪';
      case 'quota-exceeded':
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment ⏳';
      case 'operation-not-allowed':
        return 'Phone sign-in is not switched on yet. Please try later.';
      case 'missing-client-identifier':
      case 'app-not-authorized':
        return "This app couldn't be verified for SMS. Update the app and try again.";
      case 'network-request-failed':
        return 'No internet connection. Try again 📶';
      case 'device-banned':
        return 'A banned account is linked to this device. New sign-ups are blocked.';
      case 'device-blocked':
        return 'Too many accounts have been created on this device.';
      default:
        return 'Something went wrong. Please try again 😅';
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AnimatedBuilder(
        animation: _bgController,
        builder: (context, _) {
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(const Color(0xFF0B0B0B),
                      const Color(0xFF1F1F1F), _bgController.value)!,
                  Color.lerp(const Color(0xFF1A1A1A),
                      const Color(0xFF050505), _bgController.value)!,
                  Color.lerp(const Color(0xFF050505),
                      const Color(0xFF2E2E2E), _bgController.value)!,
                ],
              ),
            ),
            child: Stack(
              children: [
                // Floating particles
                ..._particles.map((p) => _buildParticle(p)),
                // Main content
                SafeArea(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: 32),
                        _buildHeader(),
                        const SizedBox(height: 24),
                        _buildCard(),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildParticle(_Particle p) {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (_, __) {
        final offset = sin(_floatController.value * 2 * pi + p.x * 10) * 8;
        return Positioned(
          left: p.x * MediaQuery.of(context).size.width,
          top: p.y * MediaQuery.of(context).size.height + offset,
          child: Opacity(
            opacity: p.opacity *
                (0.7 + 0.3 * sin(_floatController.value * pi + p.y * 5)),
            child: Text(p.symbol,
                style: TextStyle(fontSize: p.size)),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        // Animated heart logo
        AnimatedBuilder(
          animation: _floatController,
          builder: (_, __) => Transform.scale(
            scale: 1.0 +
                0.06 * sin(_floatController.value * 2 * pi),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF2E2E2E), Color(0xFF0A0A0A)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.12),
                    blurRadius: 20,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: const Icon(Icons.favorite,
                  color: Colors.white, size: 38),
            ),
          ),
        )
            .animate()
            .scale(duration: 600.ms, curve: Curves.elasticOut),
        const SizedBox(height: 14),
        const Text(
          'SparkMate',
          style: TextStyle(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            shadows: [
              Shadow(
                  color: Colors.black,
                  blurRadius: 16,
                  offset: Offset(0, 2)),
            ],
          ),
        )
            .animate()
            .fadeIn(duration: 500.ms)
            .slideY(begin: -0.2, end: 0),
        const SizedBox(height: 8),
        // Animated tagline
        FadeTransition(
          opacity: _taglineFade,
          child: Text(
            _taglines[_taglineIndex],
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 15,
              fontStyle: FontStyle.italic,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: Colors.white.withValues(alpha: 0.1),
          border: Border.all(
              color: Colors.white.withValues(alpha: 0.2), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode == _Mode.forgot || _step != _Step.form)
                  _buildStepHeader()
                else
                  _buildToggle(),
                const SizedBox(height: 24),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.05),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: _buildFields(),
                ),
                const SizedBox(height: 20),
                _buildSubmitButton(),
                if (_step == _Step.otp) ...[
                  const SizedBox(height: 14),
                  _buildResendRow(),
                ],
                if (_mode != _Mode.forgot && _step == _Step.form) ...[
                  const SizedBox(height: 18),
                  GestureDetector(
                    onTap: () => _switchMode(_isLogin ? _Mode.signup : _Mode.login),
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: _isLogin
                                ? "Don't have an account? "
                                : 'Already have an account? ',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 13),
                          ),
                          TextSpan(
                            text: _isLogin ? 'Sign Up ✨' : 'Log In',
                            style: const TextStyle(
                              color: Color(0xFFCFCFCF),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.underline,
                              decorationColor: Color(0xFFCFCFCF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Terms
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    const Text(
                      'By continuing you agree to our ',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const TermsScreen())),
                      child: const Text(
                        'Terms',
                        style: TextStyle(
                          color: Color(0xFFCFCFCF),
                          fontSize: 11,
                          decoration: TextDecoration.underline,
                          decorationColor: Color(0xFFCFCFCF),
                        ),
                      ),
                    ),
                    const Text(' & ',
                        style: TextStyle(
                            color: Colors.white54, fontSize: 11)),
                    GestureDetector(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const PrivacyPolicyScreen())),
                      child: const Text(
                        'Privacy Policy',
                        style: TextStyle(
                          color: Color(0xFFCFCFCF),
                          fontSize: 11,
                          decoration: TextDecoration.underline,
                          decorationColor: Color(0xFFCFCFCF),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      )
          .animate()
          .fadeIn(duration: 600.ms, delay: 200.ms)
          .slideY(begin: 0.1, end: 0, curve: Curves.easeOut),
    );
  }

  /// Title row with a back arrow for the OTP / reset steps.
  Widget _buildStepHeader() {
    final String title;
    final String subtitle;
    if (_step == _Step.otp) {
      title = 'Verify your number';
      subtitle = 'Enter the 6-digit code sent to $_e164';
    } else if (_step == _Step.newPassword) {
      title = 'Set a new password';
      subtitle = 'Number verified ✓ Choose a password you will remember';
    } else {
      title = 'Reset password';
      subtitle = "We'll text a code to your mobile number";
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton(
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: _isLoading
              ? null
              : () {
                  if (_step == _Step.newPassword) {
                    _cancelReset();
                  } else if (_step == _Step.otp) {
                    setState(() => _step = _Step.form);
                  } else {
                    _switchMode(_Mode.login);
                  }
                },
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(color: Colors.white60, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildToggle() {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          _toggleTab('Login', _isLogin, () => _switchMode(_Mode.login)),
          _toggleTab('Sign Up', !_isLogin, () => _switchMode(_Mode.signup)),
        ],
      ),
    );
  }

  Widget _toggleTab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: 38,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    colors: [Colors.white, Color(0xFFDADADA)])
                : null,
            borderRadius: BorderRadius.circular(26),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.15),
                      blurRadius: 10,
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? AppColors.ink : Colors.white60,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFields() {
    if (_step == _Step.otp) return _buildOtpField();
    if (_step == _Step.newPassword) {
      return Column(
        key: const ValueKey('newPassword'),
        children: _passwordPair('New Password'),
      );
    }
    switch (_mode) {
      case _Mode.login:
        return _buildLoginFields();
      case _Mode.signup:
        return _buildSignupFields();
      case _Mode.forgot:
        return Column(key: const ValueKey('forgot'), children: [_phoneField()]);
    }
  }

  Widget _buildLoginFields() {
    final byPassword = _method == _LoginMethod.password;
    return Column(
      key: ValueKey('login-$byPassword'),
      children: [
        _phoneField(),
        if (byPassword) ...[
          const SizedBox(height: 12),
          _field(
            ctrl: _passwordCtrl,
            label: 'Password',
            icon: Icons.lock_outline,
            obscure: _obscurePassword,
            toggleObscure: () =>
                setState(() => _obscurePassword = !_obscurePassword),
          ),
        ],
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() {
                _method = byPassword ? _LoginMethod.otp : _LoginMethod.password;
                _passwordCtrl.clear();
              }),
              child: Text(
                byPassword ? 'Log in with OTP instead' : 'Use password instead',
                style: const TextStyle(color: Color(0xFFCFCFCF), fontSize: 12),
              ),
            ),
            const Spacer(),
            if (byPassword)
              TextButton(
                onPressed: () => _switchMode(_Mode.forgot),
                child: const Text(
                  'Forgot Password?',
                  style: TextStyle(color: Color(0xFFCFCFCF), fontSize: 12),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSignupFields() {
    return Column(
      key: const ValueKey('signup'),
      children: [
        _field(
          ctrl: _fullNameCtrl,
          label: 'Full Name',
          icon: Icons.person_outline,
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 12),
        _phoneField(),
        const SizedBox(height: 12),
        ..._passwordPair('Create Password'),
        const SizedBox(height: 10),
        const Text(
          "We'll text you a code to confirm your number.",
          style: TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    );
  }

  List<Widget> _passwordPair(String label) => [
        _field(
          ctrl: _passwordCtrl,
          label: label,
          icon: Icons.lock_outline,
          obscure: _obscurePassword,
          toggleObscure: () =>
              setState(() => _obscurePassword = !_obscurePassword),
        ),
        const SizedBox(height: 12),
        _field(
          ctrl: _confirmPasswordCtrl,
          label: 'Confirm Password',
          icon: Icons.lock_outline,
          obscure: _obscureConfirm,
          toggleObscure: () =>
              setState(() => _obscureConfirm = !_obscureConfirm),
        ),
      ];

  /// Country code box + mobile number.
  Widget _phoneField() {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: _field(
            ctrl: _countryCtrl,
            label: 'Code',
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[+0-9]')),
              LengthLimitingTextInputFormatter(5),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _field(
            ctrl: _phoneCtrl,
            label: 'Mobile Number',
            icon: Icons.phone_iphone_rounded,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(15),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOtpField() {
    return Column(
      key: const ValueKey('otp'),
      children: [
        TextField(
          controller: _otpCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          onChanged: (v) {
            if (v.length == 6) _verifyOtp();
          },
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: 14,
          ),
          decoration: InputDecoration(
            hintText: '······',
            hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.3), fontSize: 28, letterSpacing: 14),
            counterText: '',
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFCFCFCF), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      ],
    );
  }

  Widget _buildResendRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          onPressed: _isLoading ? null : () => setState(() => _step = _Step.form),
          child: const Text('Change number',
              style: TextStyle(color: Colors.white70, fontSize: 12.5)),
        ),
        const Text('·', style: TextStyle(color: Colors.white38)),
        TextButton(
          onPressed: (_resendIn > 0 || _isLoading)
              ? null
              : () => _sendOtp(_e164, resend: true),
          child: Text(
            _resendIn > 0 ? 'Resend code in ${_resendIn}s' : 'Resend code',
            style: TextStyle(
              color: _resendIn > 0 ? Colors.white38 : const Color(0xFFCFCFCF),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _field({
    required TextEditingController ctrl,
    required String label,
    IconData? icon,
    bool obscure = false,
    VoidCallback? toggleObscure,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    List<TextInputFormatter>? inputFormatters,
    Iterable<String>? autofillHints,
  }) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      autofillHints: autofillHints,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white60, fontSize: 14),
        floatingLabelStyle: const TextStyle(color: Colors.white70, fontSize: 14),
        prefixIcon: icon == null ? null : Icon(icon, color: Colors.white60, size: 20),
        suffixIcon: toggleObscure != null
            ? IconButton(
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Colors.white60,
                  size: 20,
                ),
                onPressed: toggleObscure,
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFCFCFCF), width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  String get _buttonLabel {
    if (_step == _Step.otp) return 'Verify';
    if (_step == _Step.newPassword) return 'Save password';
    switch (_mode) {
      case _Mode.login:
        return _method == _LoginMethod.password ? 'Log in' : 'Send OTP';
      case _Mode.signup:
        return 'Continue';
      case _Mode.forgot:
        return 'Send OTP';
    }
  }

  Widget _buildSubmitButton() {
    return GestureDetector(
      onTap: _isLoading ? null : _submit,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 52,
        decoration: BoxDecoration(
          gradient: _isLoading
              ? null
              : const LinearGradient(colors: [Colors.white, Color(0xFFDADADA)]),
          color: _isLoading ? Colors.white24 : null,
          borderRadius: BorderRadius.circular(30),
          boxShadow: _isLoading
              ? []
              : [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Center(
          child: _isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                )
              : Text(
                  _buttonLabel,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
        ),
      ),
    );
  }
}
