import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shoofha/core/config/feature_gates.dart';

/// Thrown when a direct Firebase Storage upload is attempted while
/// `directFirebaseUploadsEnabled` is false (P0-SEC-003).
class DirectUploadDisabledException implements Exception {
  final String message;
  const DirectUploadDisabledException(this.message);

  @override
  String toString() => message;
}

/// Firebase Storage service for uploading images and videos.
///
/// Path structure:
///   stores/{storeId}/cover.jpg
///   products/{productId}/{imageId}.jpg
///   reels/{storeId}/{timestamp}.mp4
///   chat/{conversationId}/{timestamp}.jpg
class FirebaseStorageService {
  static final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Single choke point for the containment gate (P0-SEC-003).
  ///
  /// This class currently has no callers — real uploads go through the
  /// authenticated REST endpoint in `lib/core/api/upload_api.dart`. The guard
  /// exists so that wiring one of these methods into a screen fails loudly and
  /// immediately instead of quietly reintroducing unauthenticated writes if
  /// `storage.rules` were ever relaxed.
  static void _assertDirectUploadsEnabled() {
    if (!FeatureGates.directFirebaseUploadsEnabled) {
      throw const DirectUploadDisabledException(
        'رفع الملفات المباشر غير متاح. يجب الرفع عبر خادم شوفها.',
      );
    }
  }

  // ── Store Images ──

  /// Upload store cover/logo image
  static Future<String> uploadStoreImage({
    required String storeId,
    required XFile file,
    String name = 'cover',
  }) async {
    final ext = _extension(file.name);
    final path = 'stores/$storeId/$name.$ext';
    return _uploadFile(path, file);
  }

  // ── Product Images ──

  /// Upload a product image
  static Future<String> uploadProductImage({
    required String productId,
    required XFile file,
    int index = 0,
  }) async {
    final ext = _extension(file.name);
    final path = 'products/$productId/img_$index.$ext';
    return _uploadFile(path, file);
  }

  /// Upload multiple product images
  static Future<List<String>> uploadProductImages({
    required String productId,
    required List<XFile> files,
  }) async {
    final urls = <String>[];
    for (int i = 0; i < files.length; i++) {
      final url = await uploadProductImage(
        productId: productId,
        file: files[i],
        index: i,
      );
      urls.add(url);
    }
    return urls;
  }

  // ── Reel Videos ──

  /// Upload a reel video
  static Future<String> uploadReelVideo({
    required String storeId,
    required XFile file,
  }) async {
    final ext = _extension(file.name);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final path = 'reels/$storeId/$timestamp.$ext';
    return _uploadFile(path, file, contentType: 'video/$ext');
  }

  /// Upload a reel thumbnail
  static Future<String> uploadReelThumbnail({
    required String storeId,
    required XFile file,
    required String reelTimestamp,
  }) async {
    final ext = _extension(file.name);
    final path = 'reels/$storeId/${reelTimestamp}_thumb.$ext';
    return _uploadFile(path, file);
  }

  // ── Chat Attachments ──

  /// Upload a chat attachment (image)
  static Future<String> uploadChatAttachment({
    required String conversationId,
    required XFile file,
  }) async {
    final ext = _extension(file.name);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final path = 'chat/$conversationId/$timestamp.$ext';
    return _uploadFile(path, file);
  }

  // ── Generic Upload ──

  /// Upload raw bytes to a specific path
  static Future<String> uploadBytes({
    required String path,
    required Uint8List data,
    String? contentType,
  }) async {
    _assertDirectUploadsEnabled();

    final ref = _storage.ref(path);
    final metadata = contentType != null
        ? SettableMetadata(contentType: contentType)
        : null;
    await ref.putData(data, metadata);
    return ref.getDownloadURL();
  }

  // ── Delete ──

  /// Delete a file by its full Storage path
  static Future<void> deleteFile(String path) async {
    _assertDirectUploadsEnabled();
    try {
      await _storage.ref(path).delete();
    } catch (e) {
      debugPrint('Firebase Storage delete error: $e');
    }
  }

  /// Delete a file by its download URL
  static Future<void> deleteByUrl(String url) async {
    _assertDirectUploadsEnabled();
    try {
      final ref = _storage.refFromURL(url);
      await ref.delete();
    } catch (e) {
      debugPrint('Firebase Storage delete by URL error: $e');
    }
  }

  // ── Helpers ──

  static Future<String> _uploadFile(
    String path,
    XFile file, {
    String? contentType,
  }) async {
    _assertDirectUploadsEnabled();

    final ref = _storage.ref(path);

    UploadTask task;
    if (kIsWeb) {
      final bytes = await file.readAsBytes();
      final metadata = SettableMetadata(
        contentType: contentType ?? _mimeType(file.name),
      );
      task = ref.putData(bytes, metadata);
    } else {
      final metadata = SettableMetadata(
        contentType: contentType ?? _mimeType(file.name),
      );
      task = ref.putFile(File(file.path), metadata);
    }

    final snapshot = await task;
    return snapshot.ref.getDownloadURL();
  }

  static String _extension(String filename) {
    final parts = filename.split('.');
    return parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
  }

  static String _mimeType(String filename) {
    final ext = _extension(filename);
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      default:
        return 'application/octet-stream';
    }
  }
}
