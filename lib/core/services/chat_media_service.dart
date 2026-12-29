import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import '../utils/image_compression_helper.dart';
import 'auth_service.dart';
import 'cloudflare_r2_media_service.dart';
import 'media_offline_cache_service.dart';

class PickedChatMedia {
  final Uint8List bytes;
  final String fileName;
  final String messageType; // 'image' | 'document' | 'audio' | 'voice'
  final String? contentType;

  const PickedChatMedia({
    required this.bytes,
    required this.fileName,
    required this.messageType,
    this.contentType,
  });
}

class ChatMediaService {
  static final SupabaseClient _client = Supabase.instance.client;
  static const String bucket = 'chat_media';
  static const int _maxFileBytes = 5 * 1024 * 1024; // 5 Mo max (tout fichier)

  static Future<PickedChatMedia?> pickImage() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return null;
    final file = res.files.first;
    final raw = file.bytes;
    if (raw == null || raw.isEmpty) return null;

    final compressed = await ImageCompressionHelper.compressImageBytes(
      raw,
      maxDimension: 1280,
      maxBytes: 450 * 1024,
    );
    if (compressed.bytes.lengthInBytes > _maxFileBytes) {
      throw Exception(AppL10n.tr('services.err_image_max_5mb'));
    }
    final baseName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final ext = ImageCompressionHelper.detectExtension(compressed.bytes);
    final safeExt = switch (ext) {
      'png' => 'png',
      'webp' => 'webp',
      'gif' => 'gif',
      _ => 'jpg',
    };
    final mime = switch (safeExt) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
    return PickedChatMedia(
      bytes: compressed.bytes,
      fileName: '$baseName.$safeExt',
      messageType: 'image',
      contentType: mime,
    );
  }

  static Future<PickedChatMedia?> pickDocument() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'ppt',
        'pptx',
        'xls',
        'xlsx',
        'txt',
        'zip',
      ],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return null;
    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return null;
    if (bytes.lengthInBytes > _maxFileBytes) {
      throw Exception(AppL10n.tr('services.err_doc_max_10mb'));
    }
    return PickedChatMedia(
      bytes: bytes,
      fileName: file.name,
      messageType: 'document',
    );
  }

  static Future<PickedChatMedia?> pickAudio() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'wav', 'aac', 'ogg', 'webm'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return null;
    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return null;
    if (bytes.lengthInBytes > _maxFileBytes) {
      throw Exception(AppL10n.tr('services.err_audio_max_10mb'));
    }
    return PickedChatMedia(
      bytes: bytes,
      fileName: file.name,
      messageType: 'audio',
      contentType: _audioMime(file.name),
    );
  }

  static String _audioMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.webm')) return 'audio/webm';
    return 'audio/mp4';
  }

  static String inferContentType(String name, [String? explicit]) {
    if (explicit != null && explicit.trim().isNotEmpty) {
      return explicit.trim();
    }
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.webm')) return 'audio/webm';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.doc')) return 'application/msword';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.ppt')) return 'application/vnd.ms-powerpoint';
    if (lower.endsWith('.pptx')) {
      return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    }
    if (lower.endsWith('.xls')) return 'application/vnd.ms-excel';
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (lower.endsWith('.txt')) return 'text/plain';
    if (lower.endsWith('.zip')) return 'application/zip';
    return 'application/octet-stream';
  }

  static Future<String> uploadMedia({
    required Uint8List bytes,
    required String fileName,
    required String folder,
    String? contentType,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) {
      throw Exception(AppL10n.tr('services.err_login_send_file'));
    }
    if (bytes.lengthInBytes > _maxFileBytes) {
      throw Exception(AppL10n.tr('services.err_file_max_10mb'));
    }

    final resolvedMime = inferContentType(fileName, contentType);
    String publicUrl;

    try {
      publicUrl = await CloudflareR2MediaService.uploadChatMedia(
        bytes: bytes,
        fileName: fileName,
        folder: folder,
        contentType: resolvedMime,
      );
    } on CloudflareR2TransientException {
      // Secours automatique Supabase Storage si Cloudflare R2 est indisponible.
      final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path =
          '$folder/$uid/${DateTime.now().millisecondsSinceEpoch}_$safeName';

      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: false,
              contentType: resolvedMime,
            ),
          );

      publicUrl = _client.storage.from(bucket).getPublicUrl(path);
    }

    await MediaOfflineCacheService.instance.saveBytes(
      publicUrl,
      bytes,
      fileName: fileName,
    );
    return publicUrl;
  }
}
