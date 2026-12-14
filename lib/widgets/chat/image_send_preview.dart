import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';

/// What the user confirmed on [ImageSendPreview].
class ImageToSend {
  const ImageToSend(this.file, this.caption);
  final File file;
  final String caption;
}

/// WhatsApp-style step between picking a photo and sending it: full-screen
/// preview, crop / rotate, an optional caption, then Send. Pops with an
/// [ImageToSend], or null if the user backs out.
class ImageSendPreview extends StatefulWidget {
  const ImageSendPreview({super.key, required this.file, required this.recipientName});

  final File file;
  final String recipientName;

  static Future<ImageToSend?> open(BuildContext context, File file, String recipientName) {
    return Navigator.of(context).push<ImageToSend>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageSendPreview(file: file, recipientName: recipientName),
    ));
  }

  @override
  State<ImageSendPreview> createState() => _ImageSendPreviewState();
}

class _ImageSendPreviewState extends State<ImageSendPreview> {
  late File _file = widget.file;
  final _caption = TextEditingController();
  bool _cropping = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _crop() async {
    if (_cropping) return;
    setState(() => _cropping = true);
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: _file.path,
        compressQuality: 85,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop',
            toolbarColor: Colors.black,
            toolbarWidgetColor: Colors.white,
            statusBarLight: false,
            backgroundColor: Colors.black,
            activeControlsWidgetColor: Colors.white,
            lockAspectRatio: false,
            aspectRatioPresets: const [
              CropAspectRatioPreset.original,
              CropAspectRatioPreset.square,
              CropAspectRatioPreset.ratio4x3,
              CropAspectRatioPreset.ratio16x9,
            ],
          ),
          IOSUiSettings(
            title: 'Crop',
            aspectRatioLockEnabled: false,
            resetAspectRatioEnabled: true,
          ),
        ],
      );
      if (cropped != null && mounted) {
        // New path, so the preview reloads the edited image.
        setState(() => _file = File(cropped.path));
      }
    } catch (e) {
      debugPrint('Crop failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("Couldn't open the editor.")));
      }
    } finally {
      if (mounted) setState(() => _cropping = false);
    }
  }

  void _send() => Navigator.pop(context, ImageToSend(_file, _caption.text.trim()));

  @override
  Widget build(BuildContext context) {
    // A photo viewer: always dark, whatever the app theme.
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Crop and rotate',
            icon: _cropping
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.crop_rotate_rounded),
            onPressed: _crop,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Image.file(_file, key: ValueKey(_file.path), fit: BoxFit.contain),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _caption,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      cursorColor: Colors.white,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Add a caption…',
                        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.12),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Send to ${widget.recipientName}',
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _cropping ? null : _send,
                        child: const SizedBox(
                          width: 50,
                          height: 50,
                          child: Icon(Icons.send_rounded, color: Colors.black),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
