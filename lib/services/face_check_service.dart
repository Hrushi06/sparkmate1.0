import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

enum FaceCheckResult {
  /// One clear face.
  ok,

  /// No face found.
  noFace,

  /// Two or more faces of similar size, so it's unclear who the profile is.
  groupPhoto,

  /// The detector isn't available on this device; the photo is allowed.
  unavailable,
}

/// On-device face check (Google ML Kit). Nothing is uploaded to check a photo.
///
/// Used to make sure the first profile photos show the person's face. It is a
/// first line of defence; the selfie verification flow is the stronger check.
class FaceCheckService {
  FaceCheckService._();

  static Future<FaceCheckResult> check(File file) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return FaceCheckResult.unavailable;
    }
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        // The face must be at least ~12% of the photo's width.
        minFaceSize: 0.12,
      ),
    );
    try {
      final faces = await detector.processImage(InputImage.fromFilePath(file.path));
      if (faces.isEmpty) return FaceCheckResult.noFace;
      if (faces.length > 1) {
        final areas = faces
            .map((f) => f.boundingBox.width * f.boundingBox.height)
            .toList()
          ..sort((a, b) => b.compareTo(a));
        // A second face more than half the size of the main one: a group shot.
        if (areas[1] > areas[0] * 0.5) return FaceCheckResult.groupPhoto;
      }
      return FaceCheckResult.ok;
    } on MissingPluginException {
      return FaceCheckResult.unavailable;
    } on PlatformException catch (e) {
      debugPrint('Face check failed: $e');
      return FaceCheckResult.unavailable;
    } finally {
      detector.close();
    }
  }

  static String message(FaceCheckResult r) => switch (r) {
        FaceCheckResult.noFace =>
          "We couldn't see a face in that photo. Your first two photos need to clearly show you.",
        FaceCheckResult.groupPhoto =>
          "That looks like a group photo. Your first two photos should show just you.",
        _ => '',
      };
}
