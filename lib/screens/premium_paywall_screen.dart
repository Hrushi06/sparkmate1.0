import 'package:flutter/material.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:sparkmate/config/launch_flags.dart';
import 'package:sparkmate/services/revenue_cat_service.dart';
import 'package:sparkmate/screens/terms_screen.dart';
import 'package:sparkmate/screens/privacy_policy_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/data/premium_features.dart';

class PremiumPaywallScreen extends StatefulWidget {
  const PremiumPaywallScreen({super.key});

  @override
  State<PremiumPaywallScreen> createState() => _PremiumPaywallScreenState();
}

class _PremiumPaywallScreenState extends State<PremiumPaywallScreen> {
  int _selectedTierIndex = 1; // Default to the middle plan
  bool _isLoading = false;
  Razorpay? _razorpay;

  /// Google Play / App Store plans from RevenueCat's current offering.
  /// Null while loading; empty when the store has nothing to sell.
  List<Package>? _packages;

  bool get _useStore => !LaunchFlags.useRazorpay;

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

  @override
  void initState() {
    super.initState();
    if (_useStore) {
      _loadPackages();
    } else {
      final rp = Razorpay();
      rp.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
      rp.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
      rp.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
      _razorpay = rp;
    }
  }

  Future<void> _loadPackages() async {
    if (RevenueCatService.isMockMode) {
      setState(() => _packages = const []);
      return;
    }
    final offerings = await RevenueCatService.fetchOfferings();
    final packages = offerings?.current?.availablePackages ?? const <Package>[];
    if (!mounted) return;
    setState(() {
      _packages = packages;
      _selectedTierIndex =
          packages.isEmpty ? 0 : (packages.length > 1 ? 1 : 0);
    });
  }

  /// Plans shown as cards: store packages, or the Razorpay price list.
  List<Map<String, dynamic>> get _cards {
    if (!_useStore) return _tiers;
    return (_packages ?? const <Package>[]).map((p) {
      final (duration, period) = switch (p.packageType) {
        PackageType.monthly => ('1', 'month'),
        PackageType.twoMonth => ('2', 'months'),
        PackageType.threeMonth => ('3', 'months'),
        PackageType.sixMonth => ('6', 'months'),
        PackageType.annual => ('12', 'months'),
        PackageType.weekly => ('1', 'week'),
        PackageType.lifetime => ('∞', 'lifetime'),
        _ => ('', p.storeProduct.title),
      };
      return <String, dynamic>{
        'duration': duration,
        'period': period,
        'price': p.storeProduct.priceString,
        'discount': p.packageType == PackageType.annual
            ? 'BEST VALUE'
            : p.packageType == PackageType.threeMonth
                ? 'POPULAR'
                : null,
      };
    }).toList();
  }

  Future<void> _handleStorePurchase() async {
    final packages = _packages ?? const <Package>[];
    if (packages.isEmpty) {
      _showSnack("Premium isn't available right now. Please try again later.",
          Colors.red);
      return;
    }
    setState(() => _isLoading = true);
    final ok = await RevenueCatService.purchasePackage(
        packages[_selectedTierIndex.clamp(0, packages.length - 1)]);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (ok) {
      // The revenueCatWebhook function marks the profile premium.
      _showSnack('🎉 Welcome to SparkMate Premium!', AppColors.success);
      Navigator.pop(context, true);
    }
  }

  Future<void> _handleRestore() async {
    setState(() => _isLoading = true);
    final ok = await RevenueCatService.restorePurchases();
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (ok) {
      _showSnack('Premium restored.', AppColors.success);
      Navigator.pop(context, true);
    } else {
      _showSnack('No active Premium subscription found.', Colors.orange);
    }
  }

  @override
  void dispose() {
    _razorpay?.clear(); // Removes all listeners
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
    if (_useStore) return _handleStorePurchase();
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
      _razorpay!.open({
        'key': order['keyId'],
        'order_id': order['orderId'],
        'amount': order['amount'],
        'currency': order['currency'] ?? 'INR',
        'name': 'SparkMate+',
        'description':
            'Premium Subscription - ${selectedTier['duration']} ${selectedTier['period']}',
        'prefill': {
          'contact': user.phoneNumber ?? '',
          if (!AuthService.isPhoneEmail(user.email)) 'email': user.email ?? '',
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
                    itemCount: PremiumFeatures.all.length,
                    itemBuilder: (context, index) {
                      final feature = PremiumFeatures.all[index];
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
                              child: Icon(feature.icon, color: AppColors.gold, size: 28),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    feature.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    feature.subtitle,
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
                    children: List.generate(_cards.length, (index) {
                      final tier = _cards[index];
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
                      onPressed: _isLoading || (_useStore && (_packages?.isEmpty ?? true))
                          ? null
                          : _handlePurchase,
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
                          : Text(
                              _useStore && _packages != null && _packages!.isEmpty
                                  ? "NOT AVAILABLE YET"
                                  : "CONTINUE",
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _useStore
                        ? "Subscription renews automatically at the same price "
                            "until you cancel. Cancel anytime in Google Play → "
                            "Payments & subscriptions, at least 24 hours before "
                            "the period ends."
                        : "One-time secure payment via Razorpay.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12),
                  ),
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
                    if (_useStore) ...[
                      Text(" · ", style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12)),
                      GestureDetector(
                        onTap: _isLoading ? null : _handleRestore,
                        child: Text("Restore", style: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 12, decoration: TextDecoration.underline)),
                      ),
                    ],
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
