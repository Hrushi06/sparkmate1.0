import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:io';
import 'package:sparkmate/theme/app_colors.dart';

class PhotoManagerScreen extends StatefulWidget {
  const PhotoManagerScreen({super.key});

  @override
  State<PhotoManagerScreen> createState() => _PhotoManagerScreenState();
}

class _PhotoManagerScreenState extends State<PhotoManagerScreen> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  List<String> photoUrls = [];
  bool isLoading = true;
  bool isUploading = false;
  double uploadProgress = 0;

  @override
  void initState() {
    super.initState();
    loadPhotos();
  }

  // ──────────────────────────────────────────────────────────────────
  // Load existing photos from Firestore
  // ──────────────────────────────────────────────────────────────────
  Future<void> loadPhotos() async {
    setState(() => isLoading = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final data = doc.data() ?? {};

      // Collect photos from the "photos" array
      final List<String> loaded =
          List<String>.from(data['photos'] ?? []);

      // If "photoUrl" (main photo) exists but is NOT yet in the array,
      // insert it at position 0 so it always appears first.
      final String? mainPhoto = data['photoUrl'] as String?;
      if (mainPhoto != null &&
          mainPhoto.isNotEmpty &&
          !loaded.contains(mainPhoto)) {
        loaded.insert(0, mainPhoto);
      }

      setState(() {
        photoUrls = loaded;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      _showSnack('Could not load photos: $e', Colors.red);
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // Show source picker (gallery / camera) then upload
  // ──────────────────────────────────────────────────────────────────
  Future<void> pickAndUpload() async {
    if (photoUrls.length >= 6) {
      _showSnack('Maximum 6 photos allowed', Colors.orange);
      return;
    }

    // Let user choose source
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: Icon(Icons.photo_library, color: Colors.white),
                ),
                title: const Text('Choose from Gallery',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Pick an existing photo'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.primaryDark,
                  child: Icon(Icons.camera_alt, color: Colors.white),
                ),
                title: const Text('Take a Photo',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Use your camera'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1080,
      maxHeight: 1080,
    );
    if (picked == null) return;

    final croppedFile = await ImageCropper().cropImage(
      sourcePath: picked.path,
      aspectRatio: const CropAspectRatio(ratioX: 3, ratioY: 4),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop Photo',
          toolbarColor: AppColors.primary,
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: true,
        ),
        IOSUiSettings(
          title: 'Crop Photo',
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
        ),
      ],
    );

    if (croppedFile == null) return;

    await _uploadFile(File(croppedFile.path));
  }

  // ──────────────────────────────────────────────────────────────────
  // Core upload logic — fixed first-photo detection & Firestore write
  // ──────────────────────────────────────────────────────────────────
  Future<void> _uploadFile(File file) async {
    setState(() {
      isUploading = true;
      uploadProgress = 0;
    });

    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ref = FirebaseStorage.instance
          .ref()
          .child('user_photos')
          .child(uid)
          .child(fileName);

      // Use UploadTask so we can track progress
      final uploadTask = ref.putFile(
        file,
        SettableMetadata(contentType: 'image/jpeg'),
      );

      // Listen to progress events
      uploadTask.snapshotEvents.listen((TaskSnapshot snapshot) {
        if (snapshot.totalBytes > 0) {
          setState(() {
            uploadProgress =
                snapshot.bytesTransferred / snapshot.totalBytes;
          });
        }
      });

      // Wait for completion
      await uploadTask;

      if (uploadTask.snapshot.state != TaskState.success) {
        throw Exception('Upload did not complete successfully');
      }

      final url = await ref.getDownloadURL();

      // ✅ Check BEFORE adding whether this will be the first photo
      final bool isFirstPhoto = photoUrls.isEmpty;

      photoUrls.add(url);

      // ✅ Use set+merge so it works even if the document has no
      //    "photos" field yet (fresh accounts), avoiding update() crash
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set(
        {
          'photos': photoUrls,
          // Only update main photoUrl when this is the very first photo
          if (isFirstPhoto) 'photoUrl': url,
        },
        SetOptions(merge: true),
      );

      _showSnack('Photo uploaded successfully! ✅', AppColors.primary);
    } on FirebaseException catch (e) {
      debugPrint("Firebase Storage Exception: ${e.code} - ${e.message}");
      _showSnack('Firebase error (${e.code}): ${e.message}', Colors.red);
    } catch (e) {
      debugPrint("Upload failed Exception: $e");
      _showSnack('Upload failed: $e', Colors.red);
    } finally {
      setState(() {
        isUploading = false;
        uploadProgress = 0;
      });
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // Delete a photo
  // ──────────────────────────────────────────────────────────────────
  Future<void> deletePhoto(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete photo?'),
        content:
            const Text('This photo will be permanently removed from your profile.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => photoUrls.removeAt(index));

    await FirebaseFirestore.instance.collection('users').doc(uid).set(
      {
        'photos': photoUrls,
        'photoUrl': photoUrls.isNotEmpty ? photoUrls[0] : null,
      },
      SetOptions(merge: true),
    );

    _showSnack('Photo deleted', Colors.black87);
  }

  // ──────────────────────────────────────────────────────────────────
  // Set as main (profile) photo
  // ──────────────────────────────────────────────────────────────────
  Future<void> setAsMain(int index) async {
    final url = photoUrls.removeAt(index);
    photoUrls.insert(0, url);
    setState(() {});

    await FirebaseFirestore.instance.collection('users').doc(uid).set(
      {'photos': photoUrls, 'photoUrl': photoUrls[0]},
      SetOptions(merge: true),
    );

    _showSnack('Main profile photo updated ✅', AppColors.primary);
  }

  void _showSnack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────
  // BUILD
  // ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          'My Photos 📸',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        actions: [
          if (photoUrls.length < 6)
            TextButton.icon(
              onPressed: isUploading ? null : pickAndUpload,
              icon: const Icon(Icons.add_a_photo, size: 18),
              label: const Text('Add'),
              style: TextButton.styleFrom(foregroundColor: AppColors.themePrimary(context)),
            ),
        ],
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(color: AppColors.themePrimary(context)))
          : Stack(
              children: [
                _buildBody(),
                // Upload overlay
                if (isUploading) _buildUploadOverlay(),
              ],
            ),
    );
  }

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header info strip
        Container(
          color: AppColors.surface(context),
          padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${photoUrls.length} / 6 photos',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.textPrimary(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'First photo = your main profile photo  •  Long-press to reorder',
                      style: TextStyle(color: AppColors.textSecondary(context), fontSize: 12),
                    ),
                  ],
                ),
              ),
              // Mini progress ring
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: photoUrls.length / 6,
                      strokeWidth: 4,
                      backgroundColor: AppColors.surfaceAlt(context),
                      valueColor: AlwaysStoppedAnimation<Color>(
                          AppColors.themePrimary(context)),
                    ),
                    Center(
                      child: Text(
                        '${photoUrls.length}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Tip banner
        if (photoUrls.isEmpty)
          Expanded(child: _buildEmptyState())
        else
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: GridView.builder(
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.75,
                ),
                itemCount:
                    photoUrls.length < 6 ? photoUrls.length + 1 : 6,
                itemBuilder: (context, index) {
                  if (index == photoUrls.length && photoUrls.length < 6) {
                    return _buildAddPhotoTile();
                  }
                  return _buildPhotoTile(index);
                },
              ),
            ),
          ),

        // Tips footer
        Container(
          color: AppColors.surface(context),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildTip(Icons.star, 'First photo gets 3× more profile visits',
                  Colors.amber),
              const SizedBox(height: 6),
              _buildTip(Icons.face, 'Clear face photos get more matches',
                  AppColors.themePrimary(context)),
              const SizedBox(height: 6),
              _buildTip(Icons.group, 'Avoid group photos as your main photo',
                  Colors.blueAccent),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTip(IconData icon, String text, Color color) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 8),
        Text(text,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context))),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: AppColors.themePrimaryLight(context),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.add_photo_alternate_outlined,
                size: 50, color: AppColors.themePrimary(context)),
          ),
          const SizedBox(height: 20),
          Text(
            'No photos yet',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary(context)),
          ),
          const SizedBox(height: 8),
          Text(
            'Add your first photo to start getting matches!',
            style: TextStyle(color: AppColors.textSecondary(context), fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 28),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.themePrimary(context),
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30)),
            ),
            onPressed: pickAndUpload,
            icon: const Icon(Icons.add_a_photo, color: Colors.white),
            label: const Text('Add Your First Photo',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoTile(int index) {
    final isMain = index == 0;
    return GestureDetector(
      onLongPress: () => _showPhotoOptions(index),
      onTap: () => _showPhotoOptions(index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Photo
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CachedNetworkImage(
              imageUrl: photoUrls[index],
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                color: Colors.grey.shade200,
                child: const Center(
                    child: CircularProgressIndicator(
                        color: AppColors.primary, strokeWidth: 2)),
              ),
              errorWidget: (_, __, ___) => Container(
                color: AppColors.surfaceAlt(context),
                child: Icon(Icons.broken_image, color: AppColors.textTertiary(context)),
              ),
            ),
          ),

          // "Main" badge on first photo
          if (isMain)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '⭐ Main',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),

          // Delete button
          Positioned(
            top: 6,
            right: 6,
            child: GestureDetector(
              onTap: () => deletePhoto(index),
              child: Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close,
                    color: Colors.white, size: 16),
              ),
            ),
          ),

          // Tap hint overlay at bottom
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(14)),
              child: Container(
                color: Colors.black26,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: const Text(
                  'Hold for options',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 9),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddPhotoTile() {
    return GestureDetector(
      onTap: pickAndUpload,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.themePrimary(context).withValues(alpha: 0.4),
            width: 1.5,
            style: BorderStyle.solid,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.themePrimary(context).withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.add, color: Colors.white, size: 28),
            ),
            const SizedBox(height: 10),
            Text(
              'Add photo',
              style: TextStyle(
                  color: AppColors.themePrimary(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  // Upload progress overlay
  Widget _buildUploadOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 70,
                height: 70,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: uploadProgress > 0 ? uploadProgress : null,
                      strokeWidth: 5,
                      backgroundColor: AppColors.surfaceAlt(context),
                      valueColor: AlwaysStoppedAnimation<Color>(
                          AppColors.themePrimary(context)),
                    ),
                    Center(
                      child: Text(
                        uploadProgress > 0
                            ? '${(uploadProgress * 100).toInt()}%'
                            : '...',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary(context)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Uploading photo…',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary(context)),
              ),
              const SizedBox(height: 6),
              Text(
                'Please wait, this may take a moment',
                style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Photo options bottom sheet
  void _showPhotoOptions(int index) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              if (index != 0)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.star, color: Colors.white),
                  ),
                  title: const Text('Set as main photo',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Use as your profile picture'),
                  onTap: () {
                    Navigator.pop(context);
                    setAsMain(index);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.red,
                  child: Icon(Icons.delete_outline, color: Colors.white),
                ),
                title: const Text('Delete photo',
                    style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.w600)),
                subtitle: const Text('Permanently remove this photo'),
                onTap: () {
                  Navigator.pop(context);
                  deletePhoto(index);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}