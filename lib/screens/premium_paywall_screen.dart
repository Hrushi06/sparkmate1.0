import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';

class PremiumPaywallScreen extends StatefulWidget {
  const PremiumPaywallScreen({super.key});

  @override
  State<PremiumPaywallScreen> createState() => _PremiumPaywallScreenState();
}

class _PremiumPaywallScreenState extends State<PremiumPaywallScreen> {
  int _selectedTierIndex = 1; // Default to 6 months
  bool _isLoading = false;
  late Razorpay _razorpay;

  // The Razorpay key id comes from the server with each order (Cloud Function
  // createRazorpayOrder), so no payment credentials live in the app.

  final List<Map<String, dynamic>> _tiers = [
    {
      "duration": "1",
      "period": "month",
      "price": "₹99",
      "amountInPaise": 9900,
      "discount": null,
    },
    {
      "duration": "3",
      "period": "months",
      "price": "₹249",
      "amountInPaise": 24900,
      "discount": "POPULAR",
    },
    {
      "duration": "12",
      "period": "months",
      "price": "₹899",
      "amountInPaise": 89900,
      "discount": "BEST VALUE",
    },
  ];

  final List<Map<String, dynamic>> _features = [
    {
      "icon": Icons.favorite,
      "title": "1000 Swipes a Day",
      "subtitle": "Up from 30 a day on the free plan",
    },
    {
      "icon": Icons.visibility,
      "title": "See Who Liked You",
      "subtitle": "Match instantly with people who already liked you",
    },
    {
      "icon": Icons.bolt,
      "title": "20 Pulse Likes a Day",
      "subtitle": "React to more Daily Pulse answers (5 a day on the free plan)",
    },
    {
      "icon": Icons.star,
      "title": "5 Super Likes a Day",
      "subtitle": "Stand out and get noticed faster",
    },
  ];

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  @override
  void dispose() {
    _razorpay.clear(); // Removes all listeners
    super.dispose();
  }

  // Tier id sent to the server, e.g. "3_months". The server owns the price.
  String _tierId(Map<String, dynamic> tier) =>
      '${tier['duration']}_${tier['period']}';

  void _showSnack(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handlePurchase() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showSnack('Error: No logged in user.', Colors.red);
      return;
    }

    setState(() => _isLoading = true);
    final selectedTier = _tiers[_selectedTierIndex];

    try {
      // 1. The server creates the order at its own price.
      final order = await Backend.call('createRazorpayOrder', {
        'tierId': _tierId(selectedTier),
      });

      // 2. Razorpay checkout; the result arrives in _handlePaymentSuccess.
      _razorpay.open({
        'key': order['keyId'],
        'order_id': order['orderId'],
        'amount': order['amount'],
        'currency': order['currency'] ?? 'INR',
        'name': 'SparkMate+',
        'description':
            'Premium Subscription - ${selectedTier['duration']} ${selectedTier['period']}',
        'prefill': {
          'contact': user.phoneNumber ?? '',
          'email': user.email ?? '',
        },
        'theme': {'color': '#FFC107'},
      });
    } on FirebaseFunctionsException catch (e) {
      setState(() => _isLoading = false);
      _showSnack(
        kDebugMode
            ? 'Payments not available (${e.code}): deploy the Cloud Functions '
                'and set the RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET secrets.'
            : 'Payments are unavailable right now. Please try again later.',
        Colors.red,
      );
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnack('Error launching payment: $e', Colors.red);
    }
  }

  // 3. The server checks Razorpay's signature before granting premium.
  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    try {
      await Backend.call('verifyRazorpayPayment', {
        'orderId': response.orderId,
        'paymentId': response.paymentId,
        'signature': response.signature,
      });
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack('🎉 Welcome to SparkMate Premium!', AppColors.success);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack(
        'Payment received but could not be verified yet. '
        'If premium does not appear shortly, contact support with payment id '
        '${response.paymentId}.',
        Colors.orange,
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    setState(() => _isLoading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Payment failed: ${response.message ?? 'Unknown error'}'),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    setState(() => _isLoading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('External Wallet Selected: ${response.walletName}'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white, size: 28),
          onPressed: () => Navigator.pop(context, false),
        ),
      ),
      body: Stack(
        children: [
          // Background Gradient
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: AppColors.premiumDarkGradient,
              ),
            ),
          ),
          
          SafeArea(
            child: Column(
              children: [
                // Header Area
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.local_fire_department, color: AppColors.gold, size: 50),
                ),
                const SizedBox(height: 16),
                const Text(
                  "SparkMate Premium",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Unlock your full dating potential.",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 30),

                // Features Carousel
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: _features.length,
                    itemBuilder: (context, index) {
                      final feature = _features[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.gold.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(feature['icon'], color: AppColors.gold, size: 28),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    feature['title'],
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    feature['subtitle'],
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.6),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Subscription Tiers
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(_tiers.length, (index) {
                      final tier = _tiers[index];
                      final isSelected = _selectedTierIndex == index;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedTierIndex = index),
                        child: _buildTierCard(tier, isSelected),
                      );
                    }),
                  ),
                ),

                const SizedBox(height: 24),

                // Purchase Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handlePurchase,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.darkBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator(color: AppColors.darkBackground)
                          : const Text(
                              "CONTINUE TO PAY",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                Text(
                  "One-time secure payment via Razorpay.",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsScreen())),
                      child: Text("Terms", style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12, decoration: TextDecoration.underline)),
                    ),
                    Text(" · ", style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12)),
                    GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen())),
                      child: Text("Privacy", style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12, decoration: TextDecoration.underline)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTierCard(Map<String, dynamic> tier, bool isSelected) {
    return Container(
      width: MediaQuery.of(context).size.width * 0.28,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: isSelected ? AppColors.gold.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? AppColors.gold : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tier['duration'],
            style: TextStyle(
              color: isSelected ? AppColors.gold : Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            tier['period'],
            style: TextStyle(
              color: isSelected ? AppColors.gold : Colors.white.withValues(alpha: 0.8),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            tier['price'],
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (tier['discount'] != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                tier['discount'],
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 24), // padding for alignment when no discount
          ]
        ],
      ),
    );
  }
}
