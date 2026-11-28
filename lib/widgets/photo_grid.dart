import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/face_check_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// A photo in the grid: either a new local file or one already uploaded.
class PhotoItem {
  PhotoItem.file(File this.file, {required this.hasFace}) : url = null;
  PhotoItem.url(String this.url, {required this.hasFace}) : file = null;

  final File? file;
  final String? url;

  /// Passed the on-device face check (or was grandfathered in).
  final bool hasFace;

  ImageProvider get image =>
      file != null ? FileImage(file!) : CachedNetworkImageProvider(url!) as ImageProvider;
}

/// Six photo slots: one large main photo, five smaller ones.
///
/// * The first [ProfileOptions.facePhotoSlots] photos must show the person's
///   face; every new photo is checked on the device as it's added.
/// * Long-press and drag a photo to reorder. Tap a photo for options.
class PhotoGrid extends StatefulWidget {
  const PhotoGrid({super.key, required this.items, required this.onChanged});

  final List<PhotoItem> items;
  final ValueChanged<List<PhotoItem>> onChanged;

  /// Why the photos can't be saved yet, or null when they're fine.
  static String? problem(List<PhotoItem> items) {
    const need = ProfileOptions.facePhotoSlots;
    if (items.length < need) {
      final left = need - items.length;
      return "Add $left more photo${left == 1 ? '' : 's'} of yourself to continue";
    }
    for (var i = 0; i < need; i++) {
      if (!items[i].hasFace) {
        return "Photo ${i + 1} needs to clearly show your face";
      }
    }
    return null;
  }

  @override
  State<PhotoGrid> createState() => _PhotoGridState();
}

class _PhotoGridState extends State<PhotoGrid> {
  int? _checking;

  List<PhotoItem> get _items => widget.items;

  // ── Adding photos ─────────────────────────────────────────────────────

  Future<ImageSource?> _askSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 16),
              Text('Add a photo', style: AppType.serif(context, size: 24)),
              const SizedBox(height: 4),
              Text('Clear, recent photos of you work best.',
                  style: AppType.sans(context, size: 13.5, color: AppColors.textSecondary(context))),
              const SizedBox(height: 16),
              _sheetRow(Icons.photo_camera_outlined, 'Take a photo',
                  () => Navigator.pop(sheet, ImageSource.camera)),
              _sheetRow(Icons.photo_library_outlined, 'Choose from gallery',
                  () => Navigator.pop(sheet, ImageSource.gallery)),
            ],
          ),
        ),
      ),
    );
  }

  Future<File?> _pickAndCrop() async {
    final source = await _askSource();
    if (source == null) return null;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1440,
        maxHeight: 1440,
        preferredCameraDevice: CameraDevice.front,
      );
      if (picked == null) return null;
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: const CropAspectRatio(ratioX: 3, ratioY: 4),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Adjust photo',
            toolbarColor: AppColors.primary,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: AppColors.primary,
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: 'Adjust photo',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );
      return File((cropped?.path) ?? picked.path);
    } catch (_) {
      if (mounted) {
        _snack('Could not open your photos. Please allow access in Settings.');
      }
      return null;
    }
  }

  /// Picks a photo and puts it at [index] (replacing what's there if
  /// [replace] is set). Photos for the face slots must pass the face check.
  Future<void> _addAt(int index, {bool replace = false}) async {
    if (_checking != null) return;
    final file = await _pickAndCrop();
    if (file == null || !mounted) return;

    setState(() => _checking = index);
    final result = await FaceCheckService.check(file);
    if (!mounted) return;
    setState(() => _checking = null);

    final hasFace = result == FaceCheckResult.ok || result == FaceCheckResult.unavailable;
    if (index < ProfileOptions.facePhotoSlots && !hasFace) {
      HapticFeedback.heavyImpact();
      _showFaceTips(FaceCheckService.message(result));
      return;
    }

    final next = [..._items];
    final item = PhotoItem.file(file, hasFace: hasFace);
    if (replace && index < next.length) {
      next[index] = item;
    } else {
      next.insert(index.clamp(0, next.length), item);
    }
    HapticFeedback.lightImpact();
    widget.onChanged(next.take(ProfileOptions.maxPhotos).toList());
  }

  // ── Editing ───────────────────────────────────────────────────────────

  void _move(int from, int to) {
    if (from == to) return;
    final next = [..._items];
    final item = next.removeAt(from);
    next.insert(to.clamp(0, next.length), item);
    if (to < ProfileOptions.facePhotoSlots && !item.hasFace) {
      _snack('Only photos that show your face can go in the first two spots.');
      return;
    }
    HapticFeedback.mediumImpact();
    widget.onChanged(next);
  }

  void _remove(int index) {
    final next = [..._items]..removeAt(index);
    widget.onChanged(next);
  }

  Future<void> _showOptions(int index) async {
    final item = _items[index];
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _grabber(),
              const SizedBox(height: 14),
              if (index > 0 && item.hasFace)
                _sheetRow(Icons.star_outline_rounded, 'Make main photo',
                    () => Navigator.pop(sheet, 'main')),
              _sheetRow(Icons.swap_horiz_rounded, 'Replace photo',
                  () => Navigator.pop(sheet, 'replace')),
              _sheetRow(Icons.delete_outline_rounded, 'Remove photo',
                  () => Navigator.pop(sheet, 'remove'),
                  color: AppColors.error),
            ],
          ),
        ),
      ),
    );
    switch (choice) {
      case 'main':
        _move(index, 0);
      case 'replace':
        _addAt(index, replace: true);
      case 'remove':
        _remove(index);
    }
  }

  void _showFaceTips(String reason) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 18),
              Icon(Icons.face_retouching_natural_rounded, size: 34, color: AppColors.textPrimary(context)),
              const SizedBox(height: 12),
              Text("Let's see your face", style: AppType.serif(context, size: 26)),
              const SizedBox(height: 8),
              Text(reason,
                  style: AppType.sans(context, size: 14, height: 1.45, color: AppColors.textSecondary(context))),
              const SizedBox(height: 16),
              ...[
                'Face the camera with good, natural light',
                'Take off sunglasses, masks and helmets',
                'Just you: no group shots for these two',
              ].map((t) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      const Icon(Icons.check_rounded, size: 18, color: AppColors.success),
                      const SizedBox(width: 10),
                      Expanded(child: Text(t, style: AppType.sans(context, size: 14))),
                    ]),
                  )),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheet),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.cta(context),
                    foregroundColor: AppColors.onCta(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Try another photo'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Layout ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      const gap = 10.0;
      final small = (box.maxWidth - gap * 2) / 3;
      final smallH = small * 4 / 3;
      final bigW = small * 2 + gap;
      final bigH = smallH * 2 + gap;

      return Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _slot(0, bigW, bigH),
              const SizedBox(width: gap),
              Column(children: [
                _slot(1, small, smallH),
                const SizedBox(height: gap),
                _slot(2, small, smallH),
              ]),
            ],
          ),
          const SizedBox(height: gap),
          Row(children: [
            _slot(3, small, smallH),
            const SizedBox(width: gap),
            _slot(4, small, smallH),
            const SizedBox(width: gap),
            _slot(5, small, smallH),
          ]),
        ],
      );
    });
  }

  Widget _slot(int index, double w, double h) {
    final filled = index < _items.length;
    final child = filled ? _filledSlot(index, w, h) : _emptySlot(index, w, h);

    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => filled && d.data != index,
      onAcceptWithDetails: (d) => _move(d.data, index),
      builder: (context, candidate, _) {
        final hovering = candidate.isNotEmpty;
        return AnimatedScale(
          scale: hovering ? 1.04 : 1,
          duration: const Duration(milliseconds: 150),
          child: filled
              ? LongPressDraggable<int>(
                  data: index,
                  hapticFeedbackOnStart: true,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Transform.scale(
                      scale: 1.06,
                      child: Opacity(opacity: 0.9, child: _filledSlot(index, w, h, dragging: true)),
                    ),
                  ),
                  childWhenDragging: _emptySlot(index, w, h, ghost: true),
                  child: child,
                )
              : child,
        );
      },
    );
  }

  Widget _filledSlot(int index, double w, double h, {bool dragging = false}) {
    final item = _items[index];
    final needsFace = index < ProfileOptions.facePhotoSlots;
    final bad = needsFace && !item.hasFace;
    final checking = _checking == index;

    return GestureDetector(
      onTap: dragging ? null : () => _showOptions(index),
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: bad ? Border.all(color: AppColors.error, width: 2) : null,
          boxShadow: dragging
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 12))]
              : null,
          image: DecorationImage(image: item.image, fit: BoxFit.cover),
        ),
        child: Stack(
          children: [
            if (index == 0)
              Positioned(left: 10, top: 10, child: _tag('Main', Icons.star_rounded)),
            if (needsFace && item.hasFace && index != 0)
              Positioned(left: 8, top: 8, child: _tag('', Icons.face_rounded)),
            if (bad)
              Positioned(left: 8, right: 8, bottom: 8, child: _tag('Needs your face', Icons.error_outline_rounded)),
            Positioned(
              right: 8,
              top: 8,
              child: GestureDetector(
                onTap: () => _remove(index),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                ),
              ),
            ),
            if (checking) _checkingOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _emptySlot(int index, double w, double h, {bool ghost = false}) {
    final isNext = index == _items.length;
    final needsFace = index < ProfileOptions.facePhotoSlots;
    final checking = _checking == index;
    return GestureDetector(
      onTap: ghost ? null : () => _addAt(_items.length),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isNext ? AppColors.textPrimary(context).withValues(alpha: 0.35) : AppColors.divider(context),
            width: isNext ? 1.4 : 1,
          ),
        ),
        child: checking
            ? _checkingOverlay(light: true)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: index == 0 ? 52 : 34,
                    height: index == 0 ? 52 : 34,
                    decoration: BoxDecoration(
                      color: isNext ? AppColors.cta(context) : AppColors.surfaceAlt(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.add_rounded,
                        size: index == 0 ? 26 : 20,
                        color: isNext ? AppColors.onCta(context) : AppColors.textTertiary(context)),
                  ),
                  if (needsFace) ...[
                    SizedBox(height: index == 0 ? 12 : 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.face_outlined, size: 13, color: AppColors.textTertiary(context)),
                        const SizedBox(width: 4),
                        Text(index == 0 ? 'Clear photo of your face' : 'Your face',
                            style: AppType.sans(context, size: 11.5, color: AppColors.textTertiary(context))),
                      ],
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _checkingOverlay({bool light = false}) {
    return Container(
      decoration: BoxDecoration(
        color: light ? Colors.transparent : Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2.2, color: light ? AppColors.textPrimary(context) : Colors.white),
          ),
          const SizedBox(height: 8),
          Text('Checking…',
              style: AppType.sans(context,
                  size: 11.5, weight: FontWeight.w600, color: light ? AppColors.textSecondary(context) : Colors.white)),
        ],
      ),
    );
  }

  Widget _tag(String text, IconData icon) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: text.isEmpty ? 5 : 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          if (text.isNotEmpty) ...[
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.sans(context, size: 11, weight: FontWeight.w600, color: Colors.white)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _grabber() => Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.divider(context),
          borderRadius: BorderRadius.circular(4),
        ),
      );

  Widget _sheetRow(IconData icon, String label, VoidCallback onTap, {Color? color}) {
    final c = color ?? AppColors.textPrimary(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(width: 14),
          Text(label, style: AppType.sans(context, size: 15.5, weight: FontWeight.w500, color: c)),
        ]),
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Shared tips sheet ("How to choose great photos").
void showPhotoTips(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Photos that get noticed', style: AppType.serif(context, size: 26)),
            const SizedBox(height: 16),
            for (final (icon, title, body) in [
              (Icons.face_rounded, 'Lead with your face', 'Your first two photos must clearly show you, on your own.'),
              (Icons.wb_sunny_outlined, 'Natural light', 'Daylight beats flash. Avoid dark or blurry shots.'),
              (Icons.sentiment_satisfied_alt_rounded, 'Be yourself', 'A real smile and no heavy filters build trust.'),
              (Icons.hiking_rounded, 'Show your life', 'Add photos of hobbies, travel or friends further down.'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 20, color: AppColors.textPrimary(context)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppType.sans(context, size: 15, weight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(body,
                              style: AppType.sans(context,
                                  size: 13.5, height: 1.4, color: AppColors.textSecondary(context))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
