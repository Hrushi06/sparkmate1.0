import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// A finished voice call in the conversation ("Outgoing call · 3:24",
/// "Missed voice call"…). The server writes these when a call ends; the
/// caller is the message's senderId. Tap to call back.
class CallLogTile extends StatelessWidget {
  const CallLogTile({super.key, required this.data, required this.myUid, this.onCallBack});

  final Map<String, dynamic> data;
  final String myUid;
  final VoidCallback? onCallBack;

  static String durationLabel(int seconds) {
    final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = data['senderId'] == myUid;
    final status = (data['callStatus'] as String?) ?? 'completed';
    final seconds = (data['durationSec'] as num? ?? 0).toInt();
    final time = (data['timestamp'] as Timestamp?)?.toDate();
    final missedForMe = status != 'completed' && !outgoing;

    final title = switch (status) {
      'completed' => outgoing ? 'Outgoing voice call' : 'Incoming voice call',
      'declined' => outgoing ? 'Call declined' : 'You declined a call',
      _ => outgoing ? 'No answer' : 'Missed voice call',
    };
    final icon = switch (status) {
      'completed' => outgoing ? Icons.call_made_rounded : Icons.call_received_rounded,
      _ => outgoing ? Icons.phone_disabled_rounded : Icons.phone_missed_rounded,
    };
    final iconColor = missedForMe ? AppColors.error : AppColors.textSecondary(context);
    final timeLabel = time == null
        ? ''
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final sub = [
      if (status == 'completed' && seconds > 0) durationLabel(seconds),
      if (timeLabel.isNotEmpty) timeLabel,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Material(
          color: AppColors.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.divider(context)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onCallBack,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 18, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: AppType.sans(context,
                              size: 14,
                              weight: FontWeight.w600,
                              color: missedForMe ? AppColors.error : AppColors.textPrimary(context))),
                      if (sub.isNotEmpty)
                        Text(sub,
                            style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context))),
                    ],
                  ),
                  if (onCallBack != null) ...[
                    const SizedBox(width: 14),
                    Icon(Icons.call_outlined, size: 18, color: AppColors.textSecondary(context)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
