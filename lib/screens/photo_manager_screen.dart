import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/photo_upload_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/photo_grid.dart';
import 'package:sparkmate/widgets/spark_ui.dart';

/// Edit your photos: add, remove, reorder. Changes are saved together, and
/// only when the first two photos show your face.
class PhotoManagerScreen extends StatefulWidget {
  const PhotoManagerScreen({super.key});

  @override
  State<PhotoManagerScreen> createState() => _PhotoManagerScreenState();
}

class _PhotoManagerScreenState extends State<PhotoManagerScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  List<PhotoItem> _items = [];
  List<String> _savedUrls = [];
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final items = PhotoUploadService.itemsFrom(doc.data());
      if (!mounted) return;
      setState(() {
        _items = items;
        _savedUrls = items.map((i) => i.url!).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack("Couldn't load your photos: $e");
    }
  }

  Future<void> _save() async {
    final problem = PhotoGrid.problem(_items);
    if (problem != null) {
      _snack(problem);
      return;
    }
    setState(() {
      _saving = true;
      _progress = 0;
    });
    try {
      final urls = await PhotoUploadService.save(uid, _items,
          previousUrls: _savedUrls,
          onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      if (!mounted) return;
      setState(() {
        _savedUrls = urls;
        _dirty = false;
        _saving = false;
      });
      _snack('Photos saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack("Couldn't save photos: $e");
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text("Your photo changes haven't been saved."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    return discard == true;
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final problem = PhotoGrid.problem(_items);
    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          _dirty = false;
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background(context),
        appBar: AppBar(
          backgroundColor: AppColors.background(context),
          elevation: 0,
          title: Text('My photos', style: AppType.serif(context, size: 24, italic: true)),
        ),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context)))
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  Text(
                    'Add up to ${ProfileOptions.maxPhotos} photos. The first ${ProfileOptions.facePhotoSlots} must clearly show your face.',
                    style: AppType.sans(context, size: 14.5, height: 1.4, color: AppColors.textSecondary(context)),
                  ),
                  const SizedBox(height: 20),
                  PhotoGrid(
                    items: _items,
                    onChanged: (items) => setState(() {
                      _items = items;
                      _dirty = true;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.drag_indicator_rounded, size: 16, color: AppColors.textTertiary(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('Hold and drag to reorder',
                            style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
                      ),
                      TextButton.icon(
                        onPressed: () => showPhotoTips(context),
                        icon: const Icon(Icons.lightbulb_outline_rounded, size: 17),
                        label: const Text('Photo tips'),
                        style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary(context)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const SparkNote(
                    'Faces are checked on your device. Profiles with fake or misleading photos are removed.',
                    icon: Icons.shield_outlined,
                  ),
                ],
              ),
        bottomNavigationBar: _loading
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (problem != null && !_saving)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(problem,
                            textAlign: TextAlign.center,
                            style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton(
                        onPressed: (!_dirty || problem != null || _saving) ? null : _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.cta(context),
                          foregroundColor: AppColors.onCta(context),
                          disabledBackgroundColor: AppColors.surfaceAlt(context),
                          disabledForegroundColor: AppColors.textTertiary(context),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        child: _saving
                            ? Text(
                                _progress > 0 && _progress < 1
                                    ? 'Uploading ${(_progress * 100).round()}%'
                                    : 'Saving…',
                                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600))
                            : Text(_dirty ? 'Save photos' : 'No changes',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
