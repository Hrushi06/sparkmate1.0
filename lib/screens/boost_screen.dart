import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sparkmate/services/revenue_cat_service.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:async';
import 'package:sparkmate/theme/app_colors.dart';

class BoostScreen extends StatefulWidget {
  const BoostScreen({super.key});

  @override
  State<BoostScreen> createState() => _BoostScreenState();
}

class _BoostScreenState extends State<BoostScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  bool isLoading = true;
  bool isActivating = false;
  
  // Timer state
  Timer? _countdownTimer;
  Duration _timeLeft = Duration.zero;
  bool _isBoostActive = false;
  DateTime? _boostExpiresAt;

  @override
  void initState() {
    super.initState();
    checkBoostStatus();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> checkBoostStatus() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection("users")
          .doc(uid)
          .get();
      
      if (!doc.exists) {
        setState(() => isLoading = false);
        return;
      }

      final data = doc.data()!;
      final expiresTimestamp = data["boostExpiresAt"] as Timestamp?;
      
      if (expiresTimestamp != null) {
        final expiresTime = expiresTimestamp.toDate();
        final now = DateTime.now();
        
        if (expiresTime.isAfter(now)) {
          _boostExpiresAt = expiresTime;
          _isBoostActive = true;
          _timeLeft = expiresTime.difference(now);
          startCountdown();
        }
      }

      setState(() => isLoading = false);
    } catch (e) {
      debugPrint("Error checking boost status: $e");
      setState(() => isLoading = false);
    }
  }

  void startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_boostExpiresAt == null) {
        timer.cancel();
        return;
      }
      
      final now = DateTime.now();
      if (_boostExpiresAt!.isAfter(now)) {
        setState(() {
          _timeLeft = _boostExpiresAt!.difference(now);
        });
      } else {
        timer.cancel();
        setState(() {
          _isBoostActive = false;
          _timeLeft = Duration.zero;
          _boostExpiresAt = null;
        });
        // The expireStatuses Cloud Function clears the flag server-side.
      }
    });
  }

  Future<void> activateBoost() async {
    setState(() => isActivating = true);

    try {
      if (RevenueCatService.isMockMode) {
        setState(() => isActivating = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  "Boosts aren't available yet — in-app purchases are not configured."),
            ),
          );
        }
        return;
      }

      // Buy a consumable "boost" product. RevenueCat's webhook then adds a
      // boost credit on the server, and activateBoost spends it.
      final offerings = await RevenueCatService.fetchOfferings();
      final packages = offerings?.current?.availablePackages ?? [];
      final boostPackages =
          packages.where((p) => p.identifier.toLowerCase().contains("boost"));
      if (boostPackages.isEmpty) {
        throw Exception("No boost product is configured in RevenueCat.");
      }
      final bought =
          await RevenueCatService.purchaseConsumable(boostPackages.first);
      if (!bought) {
        setState(() => isActivating = false);
        return;
      }

      // The webhook can take a few seconds to arrive.
      Map<String, dynamic>? result;
      for (var attempt = 0; attempt < 5 && result == null; attempt++) {
        try {
          result = await Backend.call('activateBoost');
        } on FirebaseFunctionsException catch (e) {
          if (e.code != 'failed-precondition') rethrow;
          await Future.delayed(const Duration(seconds: 2));
        }
      }
      if (result == null) {
        throw Exception(
            "Purchase received — your boost will be available shortly.");
      }

      if (mounted) {
        final now = DateTime.now();
        final expiresTime = DateTime.fromMillisecondsSinceEpoch(
            (result['boostExpiresAt'] as num).toInt());

        setState(() {
          _boostExpiresAt = expiresTime;
          _isBoostActive = true;
          _timeLeft = expiresTime.difference(now);
          isActivating = false;
        });

        startCountdown();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("⚡ Spark Boost Activated! Go get 'em!"),
              backgroundColor: AppColors.primaryDark,
            ),
          );
        }
      }
    } catch (e) {
      setState(() => isActivating = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to activate Boost: $e")),
        );
      }
    }
  }

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return "$minutes:$seconds";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          "Spark Boost ⚡",
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF1F1B17),
              Color(0xFF3A231C),
              Color(0xFF15120F),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primaryDark),
              )
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(),
                      
                      // Glowing Lightning / Pulsing Radar Animation
                      _buildGlowingAura(),
                      
                      const SizedBox(height: 40),
                      
                      // Central Information Area
                      _isBoostActive ? _buildActiveCard() : _buildPromoCard(),
                      
                      const Spacer(),
                      
                      // Bottom Button Section
                      if (!_isBoostActive)
                        _buildActivateButton()
                      else
                        _buildActiveIndicator(),
                      
                      const SizedBox(height: 16),
                      
                      Text(
                        _isBoostActive
                            ? "Matches visiting your area will see you first!"
                            : "Standard users get 1 free Boost per week.",
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildGlowingAura() {
    return SizedBox(
      height: 180,
      width: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pulse Ring 3 (Outer)
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryDark.withOpacity(0.04),
            ),
          )
              .animate(onPlay: (controller) => controller.repeat())
              .scale(
                begin: const Offset(0.7, 0.7),
                end: const Offset(1.1, 1.1),
                duration: 2000.ms,
                curve: Curves.easeOut,
              )
              .fadeOut(duration: 2000.ms),

          // Pulse Ring 2
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryDark.withOpacity(0.08),
            ),
          )
              .animate(onPlay: (controller) => controller.repeat())
              .scale(
                begin: const Offset(0.8, 0.8),
                end: const Offset(1.2, 1.2),
                duration: 1500.ms,
                curve: Curves.easeOut,
              )
              .fadeOut(duration: 1500.ms),

          // Pulse Ring 1 (Inner)
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryDark.withOpacity(0.15),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryDark.withOpacity(0.3),
                  blurRadius: 20,
                  spreadRadius: 5,
                )
              ],
            ),
          )
              .animate(onPlay: (controller) => controller.repeat())
              .scale(
                begin: const Offset(0.9, 0.9),
                end: const Offset(1.3, 1.3),
                duration: 1000.ms,
                curve: Curves.easeOut,
              )
              .fadeOut(duration: 1000.ms),

          // Core Glowing Bolt Sphere
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Icon(
              _isBoostActive ? Icons.offline_bolt : Icons.bolt,
              color: Colors.white,
              size: 48,
            ),
          )
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .shimmer(delay: 500.ms, duration: 1500.ms, color: Colors.white24)
              .scale(
                begin: const Offset(0.95, 0.95),
                end: const Offset(1.05, 1.05),
                duration: 800.ms,
                curve: Curves.easeInOut,
              ),
        ],
      ),
    );
  }

  Widget _buildPromoCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Column(
        children: [
          const Text(
            "Be the Spark ✨",
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ).animate().fadeIn(duration: 600.ms).slideY(begin: 0.2, end: 0),
          const SizedBox(height: 12),
          const Text(
            "Skip the line and stand out! Activating a Boost prioritizes your profile to everyone swiping in your area for 30 minutes.",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
              height: 1.5,
            ),
          ).animate().fadeIn(delay: 200.ms, duration: 600.ms),
          const SizedBox(height: 20),
          Divider(color: Colors.white.withOpacity(0.1)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildFeatureIcon(Icons.visibility, "10x Views"),
              const SizedBox(width: 32),
              _buildFeatureIcon(Icons.timer, "30 Mins"),
              const SizedBox(width: 32),
              _buildFeatureIcon(Icons.favorite, "More Matches"),
            ],
          ).animate().fadeIn(delay: 400.ms, duration: 600.ms),
        ],
      ),
    );
  }

  Widget _buildFeatureIcon(IconData icon, String label) {
    return Column(
      children: [
        Icon(icon, color: AppColors.primaryDark, size: 24),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _buildActiveCard() {
    // Fraction of 30 minutes remaining
    final progress = _timeLeft.inSeconds / 1800.0;
    
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.primaryDark.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withOpacity(0.05),
            blurRadius: 20,
            spreadRadius: 2,
          )
        ],
      ),
      child: Column(
        children: [
          const Text(
            "SPARKING ACTIVE ⚡",
            style: TextStyle(
              color: AppColors.primaryDark,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ).animate(onPlay: (c) => c.repeat(reverse: true)).fadeOut(duration: 1000.ms),
          const SizedBox(height: 12),
          
          // Digital Timer Display
          Text(
            _formatDuration(_timeLeft),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 54,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
              letterSpacing: 2,
            ),
          ).animate().scale(duration: 400.ms, curve: Curves.elasticOut),
          
          const SizedBox(height: 16),
          
          // Custom Sleek Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 6,
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: Colors.white.withOpacity(0.1),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primaryDark),
              ),
            ),
          ),
          
          const SizedBox(height: 20),
          const Text(
            "You're currently pinned as the top profile. Sit back and watch the matches Spark!",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivateButton() {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.4),
            blurRadius: 15,
            offset: const Offset(0, 5),
          )
        ],
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        onPressed: isActivating ? null : activateBoost,
        child: isActivating
            ? const CircularProgressIndicator(color: Colors.white)
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.bolt, color: Colors.white, size: 24),
                  SizedBox(width: 8),
                  Text(
                    "Activate Free Boost",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
      ),
    ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(
          begin: const Offset(0.98, 0.98),
          end: const Offset(1.02, 1.02),
          duration: 1000.ms,
          curve: Curves.easeInOut,
        );
  }

  Widget _buildActiveIndicator() {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white24),
        color: Colors.white.withOpacity(0.04),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryDark,
            ),
          ),
          SizedBox(width: 12),
          Text(
            "Transmitting Signal...",
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}