import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Erreur transitoire (réseau, timeout, 5xx) permettant un repli automatique
/// vers Supabase Storage sans bloquer l'utilisateur.
class CloudflareR2TransientException implements Exception {
  final String message;
  const CloudflareR2TransientException(this.message);

  @override
  String toString() => 'CloudflareR2TransientException: $message';
}

/// Service d'upload vers Cloudflare R2 (`https://media.ngenou.top`) via le
/// Worker sécurisé `https://upload.ngenou.top/upload` :
/// - `posts` : images de publications (max 5 Mo)
/// - `chat`  : fichiers de conversations & ressources de groupes (voice, audio, image, PDF, documents, max 5 Mo)
///
/// Les textes, profils/avatars et fichiers personnels restent sur Supabase.
class CloudflareR2MediaService {
  static const String uploadEndpoint = 'https://upload.ngenou.top/upload';
  static const String publicBaseUrl = 'https://media.ngenou.top';

  static Future<String> uploadPostImage({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) {
    return _upload(
      scope: 'posts',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      timeout: const Duration(seconds: 30),
    );
  }

  static Future<String> uploadChatMedia({
    required Uint8List bytes,
    required String fileName,
    required String folder,
    required String contentType,
  }) {
    return _upload(
      scope: 'chat',
      folder: folder,
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      timeout: const Duration(seconds: 45),
    );
  }

  static Future<String> _upload({
    required String scope,
    String? folder,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    required Duration timeout,
  }) async {
    final auth = Supabase.instance.client.auth;
    var token = auth.currentSession?.accessToken;
    if (token == null || token.isEmpty) {
      throw const CloudflareR2TransientException('Missing Supabase session');
    }

    final query = <String, String>{
      'scope': scope,
      'filename': fileName,
      if (folder != null && folder.isNotEmpty) 'folder': folder,
    };
    final uri = Uri.parse(uploadEndpoint).replace(queryParameters: query);

    http.Response response;
    try {
      response = await _sendPut(uri, token, bytes, contentType, timeout);
      // Si le JWT vient juste d'expirer, on tente un refresh unique.
      if (response.statusCode == 401) {
        final refreshed = await auth.refreshSession();
        final newToken = refreshed.session?.accessToken;
        if (newToken != null && newToken.isNotEmpty) {
          token = newToken;
          response = await _sendPut(uri, token, bytes, contentType, timeout);
        }
      }
    } on TimeoutException catch (e) {
      throw CloudflareR2TransientException('R2 upload timeout: $e');
    } on SocketException catch (e) {
      throw CloudflareR2TransientException('R2 network error: $e');
    } on http.ClientException catch (e) {
      throw CloudflareR2TransientException('R2 HTTP client error: $e');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final url = decoded['url']?.toString().trim() ?? '';
      if (url.isEmpty) {
        throw const CloudflareR2TransientException('R2 returned empty url');
      }
      return url;
    }

    // Erreurs serveur / indisponibilité temporaire -> fallback Supabase.
    if (response.statusCode >= 500 || response.statusCode == 429) {
      throw CloudflareR2TransientException(
        'R2 HTTP ${response.statusCode}: ${response.body}',
      );
    }

    // Erreurs client définitives (taille, type interdit, auth invalide, etc.).
    String errorMsg = 'Upload refusé (${response.statusCode})';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] != null) {
        errorMsg = decoded['error'].toString();
      }
    } catch (_) {}
    throw Exception(errorMsg);
  }

  static Future<http.Response> _sendPut(
    Uri uri,
    String accessToken,
    Uint8List bytes,
    String contentType,
    Duration timeout,
  ) {
    return http
        .put(
          uri,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': contentType,
          },
          body: bytes,
        )
        .timeout(timeout);
  }
}
