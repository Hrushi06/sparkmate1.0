import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:sparkmate/widgets/photo_grid.dart';

/// Uploads the photos from a [PhotoGrid] and saves their order on the
/// user's profile.
class PhotoUploadService {
  PhotoUploadService._();

  /// Reads the saved photos as grid items. Photos saved before the face check
  /// existed are trusted for the face slots so nobody is locked out.
  static List<PhotoItem> itemsFrom(Map<String, dynamic>? data) {
    final urls = <String>[
      ...((data?['photos'] as List?)?.map((e) => e.toString()) ?? const <String>[]),
    ].where((u) => u.isNotEmpty).toList();
    final main = data?['photoUrl'] as String?;
    if (main != null && main.isNotEmpty && !urls.contains(main)) urls.insert(0, main);

    final checked = data?['facePhotos'] as List?;
    final faceSet = checked?.map((e) => e.toString()).toSet();
    return [
      for (var i = 0; i < urls.length; i++)
        PhotoItem.url(urls[i], hasFace: faceSet == null ? i < 2 : faceSet.contains(urls[i])),
    ];
  }

  /// Uploads any new files and writes `photos`, `photoUrl` and `facePhotos`.
  /// Photos that were removed are deleted from Storage.
  static Future<List<String>> save(
    String uid,
    List<PhotoItem> items, {
    List<String> previousUrls = const [],
    void Function(double progress)? onProgress,
  }) async {
    final storage = FirebaseStorage.instance;
    final urls = <String>[];
    final faceUrls = <String>[];
    final newFiles = items.where((i) => i.file != null).length;
    var done = 0;

    for (final item in items) {
      String url;
      if (item.file != null) {
        final ref = storage
            .ref()
            .child('user_photos')
            .child(uid)
            .child('${DateTime.now().microsecondsSinceEpoch}.jpg');
        final task = await ref.putFile(item.file!, SettableMetadata(contentType: 'image/jpeg'));
        if (task.state != TaskState.success) {
          throw Exception('Photo upload failed. Please try again.');
        }
        url = await ref.getDownloadURL();
        done++;
        onProgress?.call(newFiles == 0 ? 1 : done / newFiles);
      } else {
        url = item.url!;
      }
      urls.add(url);
      if (item.hasFace) faceUrls.add(url);
    }

    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'photos': urls,
      'photoUrl': urls.isNotEmpty ? urls.first : '',
      'facePhotos': faceUrls,
    }, SetOptions(merge: true));

    for (final old in previousUrls) {
      if (urls.contains(old)) continue;
      try {
        await storage.refFromURL(old).delete();
      } catch (e) {
        debugPrint('Could not delete old photo: $e');
      }
    }
    return urls;
  }
}
