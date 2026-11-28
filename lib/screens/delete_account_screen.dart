import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/services/auth_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Asks "Are you sure?" and, on yes, opens [DeleteAccountScreen].
Future<void> confirmDeleteAccount(BuildContext context) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete account?'),
      content: const Text(
          'Are you sure you want to delete your account? This can\'t be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('Cancel',
              style: TextStyle(color: AppColors.textPrimary(dialogContext))),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Yes, delete',
              style: TextStyle(color: AppColors.error)),
        ),
      ],
    ),
  );
  if (sure == true && context.mounted) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DeleteAccountScreen()),
    );
  }
}

/// Final step: the user types DELETE to permanently remove their account.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  static const confirmWord = 'DELETE';

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _controller = TextEditingController();
  bool _deleting = false;
  String? _error;

  bool get _confirmed =>
      _controller.text.trim() == DeleteAccountScreen.confirmWord;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (!_confirmed || _deleting) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.heavyImpact();
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await AuthService().deleteAccount();
      if (!mounted) return;
      // AuthGate (the first route) now shows the login screen.
      Navigator.of(context).popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your account has been deleted.')),
      );
    } on FirebaseFunctionsException catch (e) {
      setState(() {
        _deleting = false;
        _error = e.code == 'unavailable'
            ? 'No internet connection. Please try again.'
            : 'Something went wrong (${e.code}). Please try again.';
      });
    } catch (e) {
      setState(() {
        _deleting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppColors.textSecondary(context);
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        backgroundColor: AppColors.background(context),
        appBar: AppBar(title: const Text('Delete account')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              Container(
                width: 72,
                height: 72,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.delete_forever_rounded,
                    size: 36, color: AppColors.error),
              ),
              const SizedBox(height: 20),
              Text('This is permanent',
                  style: AppType.serif(context, size: 30)),
              const SizedBox(height: 10),
              Text(
                'Deleting your account removes:',
                style: AppType.sans(context, size: 15, color: secondary),
              ),
              const SizedBox(height: 12),
              for (final item in const [
                'Your profile and photos',
                'All your matches and messages',
                'Your likes, Pulse answers and settings',
                'Your login. You won\'t be able to sign back in to this account',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(Icons.close_rounded, size: 18, color: secondary),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(item,
                            style: AppType.sans(context, size: 15, height: 1.4)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Premium subscriptions bought through the App Store or Google '
                'Play are not cancelled automatically. Cancel them in your '
                'store settings.',
                style: AppType.sans(context, size: 13, color: secondary, height: 1.45),
              ),
              const SizedBox(height: 28),
              Text.rich(
                TextSpan(
                  style: AppType.sans(context, size: 15),
                  children: [
                    const TextSpan(text: 'Type '),
                    TextSpan(
                      text: DeleteAccountScreen.confirmWord,
                      style: AppType.sans(context,
                          size: 15, weight: FontWeight.w700),
                    ),
                    const TextSpan(text: ' to confirm'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _controller,
                enabled: !_deleting,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _delete(),
                style: AppType.sans(context,
                    size: 17, weight: FontWeight.w600)
                    .copyWith(letterSpacing: 2),
                decoration: const InputDecoration(
                  hintText: DeleteAccountScreen.confirmWord,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: AppType.sans(context, size: 13, color: AppColors.error)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.error.withValues(alpha: 0.3),
                    disabledForegroundColor: Colors.white70,
                  ),
                  onPressed: _confirmed && !_deleting ? _delete : null,
                  child: _deleting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: Colors.white),
                        )
                      : const Text('Delete my account'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _deleting ? null : () => Navigator.pop(context),
                child: Text('Keep my account',
                    style: TextStyle(color: AppColors.textPrimary(context))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
