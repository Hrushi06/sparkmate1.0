import 'package:flutter/material.dart';
import 'package:sparkmate/screens/chat_screen.dart';
import 'dart:math';
import 'package:sparkmate/utils/compatibility_calculator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:confetti/confetti.dart';
import 'package:sparkmate/theme/app_colors.dart';

class MatchPopupScreen extends StatefulWidget {
  final String name;
  final String photoUrl;
  final String otherUserId;

  const MatchPopupScreen({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.otherUserId,
  });

  @override
  State<MatchPopupScreen> createState() => _MatchPopupScreenState();
}

class _MatchPopupScreenState extends State<MatchPopupScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late ConfettiController _confettiController;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.elasticOut,
    );
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    _controller.forward();
    _confettiController.play();
  }

  @override
  void dispose() {
    _controller.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black.withOpacity(0.9),
      body: Stack(
        children: [
          Center(
            child: ScaleTransition(
              scale: _scaleAnimation,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                "🎉 IT'S A MATCH!",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 30),
              Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.photoUrl.isNotEmpty)
                    CircleAvatar(
                      radius: 70,
                      backgroundImage: NetworkImage(widget.photoUrl),
                    )
                  else
                    const CircleAvatar(
                      radius: 70,
                      backgroundColor: Color(0xFF2E2E2E),
                      child: Icon(Icons.person, size: 70, color: Colors.white),
                    ),
                  // Heart overlay
                  Positioned(
                    bottom: -10,
                    right: -10,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.favorite, color: AppColors.ink, size: 30),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                widget.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<DocumentSnapshot>>(
                future: Future.wait([
                  FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid).get(),
                  FirebaseFirestore.instance.collection('users').doc(widget.otherUserId).get(),
                ]),
                builder: (context, snapshot) {
                  if (snapshot.hasData && snapshot.data![0].exists && snapshot.data![1].exists) {
                    final currentUserData = snapshot.data![0].data() as Map<String, dynamic>;
                    final otherUserData = snapshot.data![1].data() as Map<String, dynamic>;
                    final score = CompatibilityCalculator.calculateScore(currentUserData, otherUserData);
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        border: Border.all(color: Colors.white54),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        "$score% Match",
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            const SizedBox(height: 8),
            const Text(
              "You both liked each other!",
              style: TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(
                    horizontal: 40, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      otherUserId: widget.otherUserId,
                      otherUserName: widget.name,
                      otherUserPhoto: widget.photoUrl,
                    ),
                  ),
                );
              },
              child: const Text(
                "Start Chat 💬",
                style: TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                "Keep Swiping",
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
      ),
      Align(
        alignment: Alignment.topCenter,
        child: ConfettiWidget(
          confettiController: _confettiController,
          blastDirection: pi / 2,
          maxBlastForce: 5,
          minBlastForce: 2,
          emissionFrequency: 0.05,
          numberOfParticles: 50,
          gravity: 0.1,
          colors: const [Colors.white, Color(0xFFBDBDBD), Color(0xFF7A7A7A), AppColors.goldBright],
        ),
      ),
    ],
  ),
);
}
}