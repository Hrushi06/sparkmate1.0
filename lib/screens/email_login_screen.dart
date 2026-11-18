import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:sparkmate/services/device_safety_service.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:sparkmate/screens/profile_setup_screen.dart';
import 'package:sparkmate/screens/main_screen.dart';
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

class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen>
    with TickerProviderStateMixin {
  // ── Form mode ────────────────────────────────────────────────────────────────
  bool _isLogin = true;

  // ── Controllers ──────────────────────────────────────────────────────────────
  final _fullNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  // ── State ────────────────────────────────────────────────────────────────────
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  DateTime? _selectedDob;
  final _authService = AuthService();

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
    _bgController.dispose();
    _floatController.dispose();
    _taglineController.dispose();
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  // ── Auth ──────────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _snack('Please fill in all required fields 💌');
      return;
    }

    if (!_isLogin) {
      if (_fullNameCtrl.text.trim().isEmpty) {
        _snack('Please enter your name 😊');
        return;
      }
      if (_selectedDob == null) {
        _snack('Please select your date of birth 🎂');
        return;
      }
      final now = DateTime.now();
      int calculatedAge = now.year - _selectedDob!.year;
      if (now.month < _selectedDob!.month ||
          (now.month == _selectedDob!.month && now.day < _selectedDob!.day)) {
        calculatedAge--;
      }
      if (calculatedAge < 18) {
        _snack('You must be 18 or older to join SparkMate 🔞');
        return;
      }
      if (password != _confirmPasswordCtrl.text.trim()) {
        _snack('Passwords do not match 🔐');
        return;
      }
      if (password.length < 6) {
        _snack('Password must be at least 6 characters 🔒');
        return;
      }
    }

    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        if (!mounted) return;
        final uid = FirebaseAuth.instance.currentUser!.uid;
        await DeviceSafetyService().bindDeviceToUser(uid);
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        if (!mounted) return;
        final hasProfile = _hasProfile(doc.data());
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => hasProfile
                ? const MainScreen()
                : const ProfileSetupScreen(),
          ),
        );
      } else {
        await DeviceSafetyService().checkDeviceEligibility();
        final cred = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
          email: email,
          password: password,
        );

        final now = DateTime.now();
        int calculatedAge = now.year - _selectedDob!.year;
        if (now.month < _selectedDob!.month ||
            (now.month == _selectedDob!.month && now.day < _selectedDob!.day)) {
          calculatedAge--;
        }

        final userRef = FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid);
        // Public profile: visible to other signed-in users.
        await userRef.set({
          'uid': cred.user!.uid,
          'fullName': _fullNameCtrl.text.trim(),
          'name': _fullNameCtrl.text.trim(),
          'age': calculatedAge,
          'createdAt': FieldValue.serverTimestamp(),
        });
        // Private details: only this user can read them.
        await userRef.collection('private').doc('info').set({
          'email': email,
          'phone': _phoneCtrl.text.trim(),
          'dob': _selectedDob?.toIso8601String(),
        }, SetOptions(merge: true));
        await DeviceSafetyService().bindDeviceToUser(cred.user!.uid);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ProfileSetupScreen()),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _snack(_friendlyError(e.code));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _googleSignIn() async {
    setState(() => _isGoogleLoading = true);
    try {
      final cred = await _authService.signInWithGoogle();
      if (cred == null) return;
      if (!mounted) return;
      await DeviceSafetyService().bindDeviceToUser(cred.user!.uid);
      final hasProfile = await _authService.hasProfile(cred.user!.uid);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              hasProfile ? const MainScreen() : const ProfileSetupScreen(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _snack('Google sign-in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 20),
      firstDate: DateTime(1950),
      lastDate: now.subtract(const Duration(days: 365 * 18)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.primarySoft,
            onPrimary: Colors.white,
            surface: Color(0xFF1F1B17),
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _selectedDob = picked);
  }

  bool _hasProfile(Map<String, dynamic>? data) =>
      data != null &&
      data['name'] != null &&
      data['age'] != null &&
      data['bio'] != null;

  String _friendlyError(String code) {
    switch (code) {
      case 'user-not-found':
        return 'No account found with this email 🤔';
      case 'wrong-password':
        return 'Incorrect password. Try again 🔑';
      case 'email-already-in-use':
        return 'This email is already registered 📧';
      case 'invalid-email':
        return 'Please enter a valid email address 📮';
      case 'weak-password':
        return 'Password is too weak. Make it stronger 💪';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment ⏳';
      case 'device-banned':
        return 'A banned account is linked to this device. New sign-ups are blocked.';
      case 'device-blocked':
        return 'Too many accounts have been created on this device.';
      default:
        return 'Something went wrong. Please try again 😅';
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.primary,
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
                  Color.lerp(const Color(0xFF15120F),
                      const Color(0xFF3A231C), _bgController.value)!,
                  Color.lerp(AppColors.primary,
                      AppColors.primaryDark, _bgController.value)!,
                  Color.lerp(AppColors.primaryDark,
                      const Color(0xFFFF8C42), _bgController.value)!,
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
                  colors: [AppColors.primaryDark, AppColors.primaryDark],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryDark.withValues(alpha: 0.5),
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
                  color: AppColors.primaryDark,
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
                // Toggle pill
                _buildToggle(),
                const SizedBox(height: 24),
                // Fields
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
                  child: _isLogin
                      ? _buildLoginFields()
                      : _buildSignupFields(),
                ),
                const SizedBox(height: 20),
                // Submit button
                _buildSubmitButton(),
                const SizedBox(height: 16),
                _buildDivider(),
                const SizedBox(height: 16),
                _buildGoogleButton(),
                const SizedBox(height: 16),
                // Toggle text
                GestureDetector(
                  onTap: () => setState(() {
                    _isLogin = !_isLogin;
                    _emailCtrl.clear();
                    _passwordCtrl.clear();
                    _confirmPasswordCtrl.clear();
                    _fullNameCtrl.clear();
                    _phoneCtrl.clear();
                    _selectedDob = null;
                  }),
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
                            color: AppColors.primarySoft,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            decoration: TextDecoration.underline,
                            decorationColor: AppColors.primarySoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
                          color: AppColors.primarySoft,
                          fontSize: 11,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primarySoft,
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
                          color: AppColors.primarySoft,
                          fontSize: 11,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primarySoft,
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
          _toggleTab('Login', _isLogin),
          _toggleTab('Sign Up', !_isLogin),
        ],
      ),
    );
  }

  Widget _toggleTab(String label, bool active) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _isLogin = label == 'Login';
          _emailCtrl.clear();
          _passwordCtrl.clear();
          _confirmPasswordCtrl.clear();
          _fullNameCtrl.clear();
          _phoneCtrl.clear();
          _selectedDob = null;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: 38,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark])
                : null,
            borderRadius: BorderRadius.circular(26),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppColors.primary
                          .withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white60,
                fontWeight: active
                    ? FontWeight.bold
                    : FontWeight.normal,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginFields() {
    return Column(
      key: const ValueKey('login'),
      children: [
        _field(
          ctrl: _emailCtrl,
          label: 'Email Address',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _field(
          ctrl: _passwordCtrl,
          label: 'Password',
          icon: Icons.lock_outline,
          obscure: _obscurePassword,
          toggleObscure: () =>
              setState(() => _obscurePassword = !_obscurePassword),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _forgotPassword,
            child: const Text(
              'Forgot Password?',
              style: TextStyle(
                  color: AppColors.primarySoft, fontSize: 12),
            ),
          ),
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
        _field(
          ctrl: _emailCtrl,
          label: 'Email Address',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _field(
          ctrl: _phoneCtrl,
          label: 'Phone Number (optional)',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 12),
        // Date of birth picker
        GestureDetector(
          onTap: _pickDob,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _selectedDob != null
                    ? AppColors.primarySoft
                    : Colors.white.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.cake_outlined,
                    color: Colors.white60, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _selectedDob != null
                        ? '${_selectedDob!.day}/${_selectedDob!.month}/${_selectedDob!.year}'
                        : 'Date of Birth',
                    style: TextStyle(
                      color: _selectedDob != null
                          ? Colors.white
                          : Colors.white38,
                      fontSize: 15,
                    ),
                  ),
                ),
                Icon(Icons.calendar_today_outlined,
                    color: _selectedDob != null
                        ? AppColors.primarySoft
                        : Colors.white38,
                    size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _field(
          ctrl: _passwordCtrl,
          label: 'Create Password',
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
      ],
    );
  }

  Widget _field({
    required TextEditingController ctrl,
    required String label,
    required IconData icon,
    bool obscure = false,
    VoidCallback? toggleObscure,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            const TextStyle(color: Colors.white60, fontSize: 14),
        prefixIcon:
            Icon(icon, color: Colors.white60, size: 20),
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
          borderSide: BorderSide(
              color: Colors.white.withValues(alpha: 0.2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
              color: AppColors.primarySoft, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 14),
      ),
    );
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
              : const LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
          color: _isLoading ? Colors.white24 : null,
          borderRadius: BorderRadius.circular(30),
          boxShadow: _isLoading
              ? []
              : [
                  BoxShadow(
                    color: AppColors.primary
                        .withValues(alpha: 0.5),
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
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5),
                )
              : Text(
                  _isLogin ? '✨ Login' : '✨ Create Account',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return Row(
      children: [
        Expanded(
            child: Divider(
                color: Colors.white.withValues(alpha: 0.2))),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('or',
              style: TextStyle(color: Colors.white54, fontSize: 13)),
        ),
        Expanded(
            child: Divider(
                color: Colors.white.withValues(alpha: 0.2))),
      ],
    );
  }

  Widget _buildGoogleButton() {
    return GestureDetector(
      onTap: _isGoogleLoading ? null : _googleSignIn,
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 10,
            ),
          ],
        ),
        child: Center(
          child: _isGoogleLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: AppColors.primary, strokeWidth: 2.5),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Google G logo
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: Center(
                        child: Text(
                          'G',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            foreground: Paint()
                              ..shader = const LinearGradient(
                                colors: [
                                  Color(0xFF4285F4),
                                  Color(0xFFDB4437),
                                  Color(0xFFF4B400),
                                  Color(0xFF0F9D58),
                                ],
                              ).createShader(
                                  const Rect.fromLTWH(0, 0, 22, 22)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Continue with Google',
                      style: TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // ── Forgot Password ─────────────────────────────────────────────────────────

  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F1B17), Color(0xFF3A231C)],
          ),
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
              color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              '🔑 Reset Password',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              "We'll send a reset link to your email",
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Email Address',
                labelStyle: const TextStyle(color: Colors.white60),
                prefixIcon: const Icon(Icons.email_outlined,
                    color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.08),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.2))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                        color: AppColors.primarySoft, width: 1.5)),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: () async {
                  if (ctrl.text.trim().isEmpty) return;
                  try {
                    await FirebaseAuth.instance
                        .sendPasswordResetEmail(
                            email: ctrl.text.trim());
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      _snack(
                          'Reset link sent! Check your inbox 📬');
                    }
                  } on FirebaseAuthException catch (e) {
                    if (mounted) _snack(_friendlyError(e.code));
                  }
                },
                child: const Text('Send Reset Link',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}