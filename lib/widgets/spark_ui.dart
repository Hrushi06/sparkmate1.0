import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Soft pill used for every single/multi choice in setup, edit profile and
/// Preferences. Selected = solid ink, unselected = quiet grey.
class SparkChip extends StatelessWidget {
  const SparkChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.emoji = '',
    this.locked = false,
    this.dense = false,
  });

  final String label;
  final String emoji;
  final bool selected;
  final bool locked;
  final bool dense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onCta(context) : AppColors.textPrimary(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: EdgeInsets.symmetric(horizontal: dense ? 14 : 16, vertical: dense ? 9 : 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.cta(context) : AppColors.surfaceAlt(context),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emoji.isNotEmpty) ...[
                Text(emoji, style: TextStyle(fontSize: dense ? 14 : 16)),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  style: AppType.sans(context,
                      size: dense ? 13.5 : 15,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: locked ? AppColors.textSecondary(context) : fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of [SparkChip]s for one question.
class SparkChoiceWrap extends StatelessWidget {
  const SparkChoiceWrap({
    super.key,
    required this.options,
    required this.isSelected,
    required this.onTap,
    this.emojis = const {},
    this.locked = false,
    this.dense = false,
  });

  final List<String> options;
  final Map<String, String> emojis;
  final bool Function(String) isSelected;
  final void Function(String) onTap;
  final bool locked;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          SparkChip(
            label: o,
            emoji: emojis[o] ?? '',
            selected: isSelected(o),
            locked: locked,
            dense: dense,
            onTap: () => onTap(o),
          ),
      ],
    );
  }
}

/// White rounded card with a soft shadow.
class SparkCard extends StatelessWidget {
  const SparkCard({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(24),
        border: dark ? Border.all(color: AppColors.divider(context)) : null,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: child,
    );
  }
}

/// Section title with an optional trailing widget (a lock, a value…).
class SparkSectionTitle extends StatelessWidget {
  const SparkSectionTitle(this.title, {super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.sans(context, size: 19, weight: FontWeight.w600)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!,
                      style: AppType.sans(context, size: 13, color: AppColors.textTertiary(context))),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Grey info strip: "You can change this anytime from your profile."
class SparkNote extends StatelessWidget {
  const SparkNote(this.text, {super.key, this.icon = Icons.info_outline_rounded});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt(context).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.textSecondary(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: AppType.sans(context, size: 13, height: 1.4, color: AppColors.textSecondary(context))),
          ),
        ],
      ),
    );
  }
}
