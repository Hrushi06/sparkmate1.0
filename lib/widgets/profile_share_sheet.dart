import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sparkmate/data/app_info.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Share your profile: a link, and a QR code with the SparkMate logo in
/// the middle that you can show or send as an image.
Future<void> showProfileShareSheet(
  BuildContext context, {
  required String uid,
  required String name,
  String? photoUrl,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ProfileShareSheet(uid: uid, name: name, photoUrl: photoUrl),
  );
}

class _ProfileShareSheet extends StatefulWidget {
  const _ProfileShareSheet({required this.uid, required this.name, this.photoUrl});

  final String uid;
  final String name;
  final String? photoUrl;

  @override
  State<_ProfileShareSheet> createState() => _ProfileShareSheetState();
}

class _ProfileShareSheetState extends State<_ProfileShareSheet> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  String get _link => AppInfo.profileLink(widget.uid);
  String get _message => "Check out ${widget.name}'s profile on SparkMate 💘\n$_link";

  /// Where the iPad share popover points from.
  Rect? _origin(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied')));
  }

  Future<void> _shareLink(BuildContext button) async {
    await Share.share(_message, subject: 'My SparkMate profile', sharePositionOrigin: _origin(button));
  }

  /// Renders the QR card to a PNG and opens the share sheet with it.
  Future<void> _shareQr(BuildContext button) async {
    if (_busy) return;
    setState(() => _busy = true);
    final origin = _origin(button);
    try {
      final boundary = _cardKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/sparkmate_profile_qr.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        text: _message,
        subject: 'My SparkMate profile',
        sharePositionOrigin: origin,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("Couldn't create the QR image. Try again.")));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text('Share your profile', style: AppType.serif(context, size: 26)),
            const SizedBox(height: 4),
            Text(
              'Send the link, or let someone scan your QR code.',
              textAlign: TextAlign.center,
              style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context)),
            ),
            const SizedBox(height: 18),
            RepaintBoundary(key: _cardKey, child: _qrCard()),
            const SizedBox(height: 16),
            // The link, tap to copy.
            Material(
              color: AppColors.surfaceAlt(context),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _copy,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, size: 20, color: AppColors.textSecondary(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _link,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.sans(context, size: 13.5, weight: FontWeight.w500),
                        ),
                      ),
                      Icon(Icons.copy_rounded, size: 18, color: AppColors.textSecondary(context)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (button) => OutlinedButton.icon(
                      onPressed: () => _shareLink(button),
                      icon: const Icon(Icons.ios_share_rounded, size: 19),
                      label: const Text('Share link'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Builder(
                    builder: (button) => FilledButton.icon(
                      onPressed: _busy ? null : () => _shareQr(button),
                      icon: _busy
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.qr_code_2_rounded, size: 20),
                      label: const Text('Share QR'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The card that is shown and exported as the image. Always light, so the
  /// QR scans well and looks the same in dark mode.
  Widget _qrCard() {
    const ink = Color(0xFF111111);
    final photo = widget.photoUrl;
    return Container(
      width: 280,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE6E6E6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (photo != null && photo.isNotEmpty) ...[
                CircleAvatar(radius: 16, backgroundImage: CachedNetworkImageProvider(photo)),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.serif(context, size: 20, weight: FontWeight.w500, color: ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 220,
            height: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                QrImageView(
                  data: _link,
                  size: 220,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white,
                  // High error correction so the logo in the middle doesn't
                  // stop it from scanning.
                  errorCorrectionLevel: QrErrorCorrectLevel.H,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: ink),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.circle,
                    color: ink,
                  ),
                ),
                Container(
                  width: 54,
                  height: 54,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset('assets/branding/cupid_icon.png', fit: BoxFit.cover),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Scan to see me on SparkMate',
            style: AppType.sans(context, size: 12.5, weight: FontWeight.w600, color: const Color(0xFF5E5E5E)),
          ),
        ],
      ),
    );
  }
}
