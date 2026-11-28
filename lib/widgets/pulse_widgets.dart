import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// 🟢 Matched Vibes / 🟠 Clashed pill.
class VibeBadge extends StatelessWidget {
  const VibeBadge({super.key, required this.matched, this.compact = false});
  final bool matched;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = matched ? AppColors.success : AppColors.warning;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        matched ? '🟢 Matched Vibes' : '🟠 Clashed',
        style: AppType.sans(context, size: compact ? 11 : 12, weight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// An answer to a Pulse: question, chosen side and the short take.
/// Used for Pinned Pulses on profiles.
class PulseQuote extends StatelessWidget {
  const PulseQuote({
    super.key,
    required this.question,
    required this.option,
    required this.take,
    this.trailing,
  });

  final String question;
  final String option;
  final String take;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: AppColors.textTertiary(context)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(question,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.sans(context,
                        size: 12.5, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          Text(option, style: AppType.sans(context, size: 14, weight: FontWeight.w700)),
          if (take.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('“$take”', style: AppType.serif(context, size: 18, italic: true, height: 1.3)),
          ],
        ],
      ),
    );
  }
}

/// Pinned at the top of a chat that started from a Pulse Like: both
/// people's answers to that day's question.
class PulseChatBanner extends StatefulWidget {
  const PulseChatBanner({
    super.key,
    required this.pulse,
    required this.myUid,
    required this.otherUid,
    required this.otherName,
  });

  final Map<String, dynamic> pulse;
  final String myUid;
  final String otherUid;
  final String otherName;

  @override
  State<PulseChatBanner> createState() => _PulseChatBannerState();
}

class _PulseChatBannerState extends State<PulseChatBanner> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final answers = (widget.pulse['answers'] as Map?) ?? const {};
    final question = (widget.pulse['question'] ?? '').toString();

    Widget row(String who, Object? raw) {
      final a = raw is Map ? raw : const {};
      final option = '${a['emoji'] ?? ''} ${a['label'] ?? ''}'.trim();
      final take = (a['take'] ?? '').toString();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              child: Text(who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.sans(context,
                      size: 12, weight: FontWeight.w700, color: AppColors.textTertiary(context))),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option, style: AppType.sans(context, size: 13.5, weight: FontWeight.w600)),
                  if (take.isNotEmpty)
                    Text('“$take”',
                        style: AppType.serif(context, size: 15, italic: true, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: AppColors.surface(context),
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider(context))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.push_pin_rounded, size: 14, color: AppColors.textTertiary(context)),
                  const SizedBox(width: 6),
                  Text('YOU MATCHED ON THE PULSE', style: AppType.eyebrow(context)),
                  const Spacer(),
                  Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 20, color: AppColors.textTertiary(context)),
                ],
              ),
              const SizedBox(height: 6),
              Text(question,
                  maxLines: _open ? 3 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.serif(context, size: 17, height: 1.25)),
              if (_open) ...[
                if (answers.containsKey(widget.otherUid)) row(widget.otherName, answers[widget.otherUid]),
                if (answers.containsKey(widget.myUid)) row('You', answers[widget.myUid]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
