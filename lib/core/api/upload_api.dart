import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'api_client.dart';

/// What an upload is FOR.
///
/// The server cannot authorize an upload without this. A purpose-less "upload an
/// image" call can only be checked for "is someone logged in?", which is exactly
/// the gap that made the previous Python `/upload/*` route abusable: it
/// authenticated the caller and then performed no ownership check at all.
///
/// Each value maps to a permission and an ownership rule enforced in
/// `shoofha-dotnet/WebApi/Controllers/UploadController.cs`. The wire strings must
/// stay in sync with the `Purposes` map there.
enum UploadPurpose {
  productImage('product_image'),
  storeLogo('store_logo'),
  storeCover('store_cover'),
  reelVideo('reel_video'),
  reviewVideo('review_video'),

  /// KYC documents (commercial register, national ID).
  ///
  /// The server currently REFUSES this purpose with 503
  /// `PRIVATE_STORAGE_NOT_CONFIGURED`, deliberately: the only configured storage
  /// destination is public, and the Python route it replaces called
  /// `blob.make_public()` on every object. Publishing identity documents to a
  /// world-readable URL is not an acceptable failure mode, so the flow stays
  /// closed until a private destination exists. Callers must surface the server's
  /// Arabic message — never treat the refusal as success.
  verificationDocument('verification_document');

  const UploadPurpose(this.wire);
  final String wire;
}

/// Result of a successful upload.
class UploadResult {
  /// Absolute URL to store against the product/reel/store row.
  final String url;

  /// Server-generated object key, needed to delete or replace the object later.
  final String objectKey;

  /// The content type the SERVER detected from the file's bytes — not what this
  /// client declared.
  final String contentType;

  final int size;

  const UploadResult({
    required this.url,
    required this.objectKey,
    required this.contentType,
    required this.size,
  });

  factory UploadResult.fromJson(Map<String, dynamic> json) => UploadResult(
        url: json['url'] as String,
        objectKey: (json['object_key'] ?? '') as String,
        contentType: (json['content_type'] ?? '') as String,
        size: (json['size'] as num?)?.toInt() ?? 0,
      );
}

class UploadApi {
  /// Ceiling for pushing the body to the server.
  ///
  /// Sized for the server's own limits: 50 MB is the video cap, and this must
  /// comfortably exceed the time that takes on a poor mobile connection.
  static const Duration _uploadTimeout = Duration(minutes: 5);

  /// Ceiling for reading the (small JSON) response once the body is sent.
  static const Duration _responseTimeout = Duration(seconds: 30);

  /// Upload an image for [purpose]. Returns the absolute URL to persist.
  static Future<String> uploadImage(
    File file, {
    required UploadPurpose purpose,
  }) async {
    final result = await upload('/upload/image', file, purpose);
    return result.url;
  }

  /// Upload a video for [purpose]. Returns the absolute URL to persist.
  static Future<String> uploadVideo(
    File file, {
    required UploadPurpose purpose,
  }) async {
    final result = await upload('/upload/video', file, purpose);
    return result.url;
  }

  /// Delete a previously uploaded object.
  ///
  /// Authorization is server-side by key prefix — the account id is embedded in
  /// the server-generated key, so another account's object cannot be deleted.
  static Future<void> delete(String objectKey) async {
    await ApiClient.delete('/upload', body: {'object_key': objectKey});
  }

  /// A best-effort content type for the multipart part.
  ///
  /// This is a **hint only**. The server re-derives the real type from the file's
  /// magic bytes and stores that instead, so a wrong or spoofed value here cannot
  /// influence what gets stored — it is sent because multipart parts conventionally
  /// carry one. Extension-derived typing must never be the security decision;
  /// that was the core defect in the Python implementation.
  static String _declaredTypeHint(String path) {
    final ext = path.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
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

  static Future<UploadResult> upload(
    String endpoint,
    File file,
    UploadPurpose purpose,
  ) async {
    final uri = Uri.parse('${ApiClient.baseUrl}$endpoint')
        .replace(queryParameters: {'purpose': purpose.wire});

    final request = http.MultipartRequest('POST', uri);

    final token = await ApiClient.getToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    // Uploads build their own multipart request rather than going through
    // ApiClient, so the App Check header has to be attached here too. Uploads are
    // among the most abusable endpoints, so omitting them would leave the biggest
    // gap unattested. Best-effort, same as ApiClient.
    final appCheckProvider = ApiClient.appCheckTokenProvider;
    if (appCheckProvider != null) {
      try {
        final appCheckToken = await appCheckProvider();
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          request.headers[ApiClient.appCheckHeader] = appCheckToken;
        }
      } catch (_) {
        // Expected on unattestable devices; never logged.
      }
    }

    request.files.add(await http.MultipartFile.fromPath(
      'file',
      file.path,
      contentType: MediaType.parse(_declaredTypeHint(file.path)),
    ));

    // Uploads bypass ApiClient, so they do not inherit its timeout. Without one,
    // a stalled connection leaves the future pending forever and the caller's
    // progress UI never resolves — the user sees a spinner with no way out.
    //
    // The window is deliberately much larger than the JSON timeout: a 50 MB video
    // on a slow mobile link legitimately takes minutes, and a timeout shorter than
    // the work would turn a working upload into a phantom failure (with the bytes
    // possibly still landing server-side).
    //
    // Applied to send() AND to draining the response, because either can stall.
    final http.StreamedResponse streamed;
    final String body;
    try {
      streamed = await request.send().timeout(_uploadTimeout);
      body = await streamed.stream.bytesToString().timeout(_responseTimeout);
    } on TimeoutException {
      // 408 is the client-visible signal; the Arabic message is what the user
      // reads. Never reported as success.
      throw ApiException(408, 'انتهت مهلة رفع الملف. تحقق من الاتصال وحاول مرة أخرى');
    }

    if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
      return UploadResult.fromJson(jsonDecode(body) as Map<String, dynamic>);
    }

    throw ApiException(streamed.statusCode, _errorMessage(body));
  }

  /// Pulls the Arabic message out of the standard error envelope
  /// `{ code, message, detail, errors }`.
  ///
  /// Never falls back to the raw body: that would put a JSON blob or an HTML
  /// error page in front of the user.
  static String _errorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final detail = decoded['detail'] ?? decoded['message'];
        if (detail is String && detail.trim().isNotEmpty) return detail;
      }
    } catch (_) {
      // Non-JSON body (proxy error page, empty response) — fall through.
    }
    return 'فشل رفع الملف';
  }

  /// Resolves a possibly-relative media path to an absolute URL.
  ///
  /// Uploads now return absolute URLs, but rows written by older builds still
  /// hold relative `/uploads/...` paths, so this stays for reading legacy data.
  static String fullUrl(String path) {
    if (path.startsWith('http')) return path;
    final base = ApiClient.baseUrl.replaceAll('/api/v1', '');
    return '$base$path';
  }
}
