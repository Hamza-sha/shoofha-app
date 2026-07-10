import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';

class UploadApi {
  /// Upload an image file. Returns the server URL path (e.g. "/uploads/abc.jpg")
  static Future<String> uploadImage(File file) async {
    return _upload('/upload/image', file);
  }

  /// Upload a video file. Returns the server URL path.
  static Future<String> uploadVideo(File file) async {
    return _upload('/upload/video', file);
  }

  /// Detect MIME type from file extension
  static String _mimeFromPath(String path) {
    final ext = path.split('.').last.toLowerCase();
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
      case 'avi':
        return 'video/x-msvideo';
      case 'webm':
        return 'video/webm';
      case '3gp':
        return 'video/3gpp';
      default:
        return 'application/octet-stream';
    }
  }

  static Future<String> _upload(String endpoint, File file) async {
    final uri = Uri.parse('${ApiClient.baseUrl}$endpoint');
    final request = http.MultipartRequest('POST', uri);

    // Add auth header
    final token = await ApiClient.getToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    // Explicitly set content type based on file extension
    final mime = _mimeFromPath(file.path);
    final mimeType = MediaType.parse(mime);
    request.files.add(await http.MultipartFile.fromPath(
      'file',
      file.path,
      contentType: mimeType,
    ));

    final streamed = await request.send();
    final body = await streamed.stream.bytesToString();

    if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
      final json = jsonDecode(body) as Map<String, dynamic>;
      return json['url'] as String;
    }

    final detail = jsonDecode(body);
    throw ApiException(
      streamed.statusCode,
      detail is Map ? (detail['detail'] ?? 'فشل رفع الملف').toString() : 'فشل رفع الملف',
    );
  }

  /// Get full URL for a file path (prepends base URL if needed)
  static String fullUrl(String path) {
    if (path.startsWith('http')) return path;
    // Remove /api/v1 suffix from base URL to get host
    final base = ApiClient.baseUrl.replaceAll('/api/v1', '');
    return '$base$path';
  }
}
