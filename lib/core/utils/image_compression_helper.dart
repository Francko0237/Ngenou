import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Paramètres
// ─────────────────────────────────────────────────────────────────────────────

const _kMaxWidth = 960;
const _kMaxHeight = 640;
const _kQuality = 78; // qualité JPEG pour ImagePicker
const _kMaxBytes = 350 * 1024; // 350 Ko — seuil avant 2ème passe
const _kJpegQualityPrimary = 82; // compression équilibrée (nette, légère)
const _kJpegQualityFallback = 72; // 2ème passe douce si encore > maxBytes

// ─────────────────────────────────────────────────────────────────────────────
// Traitement dans un isolate séparé (fonctions top-level obligatoires)
// ─────────────────────────────────────────────────────────────────────────────

class _CompressJob {
  final Uint8List bytes;
  final int maxDimension;
  final int maxBytes;

  const _CompressJob({
    required this.bytes,
    required this.maxDimension,
    required this.maxBytes,
  });
}

bool _hasVisibleTransparency(img.Image image) {
  if (!image.hasAlpha) return false;
  final stepX = (image.width / 64).ceil().clamp(1, 32);
  final stepY = (image.height / 64).ceil().clamp(1, 32);
  for (int y = 0; y < image.height; y += stepY) {
    for (int x = 0; x < image.width; x += stepX) {
      if (image.getPixel(x, y).a < 250) {
        return true;
      }
    }
  }
  return false;
}

String _detectExt(Uint8List bytes, {String fallback = 'jpg'}) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50) {
    // P
    return 'webp';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 && // G
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x38) {
    return 'gif';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'jpg';
  }
  return fallback;
}

({Uint8List bytes, bool isPng}) _compressBalancedInIsolate(_CompressJob job) {
  final raw = job.bytes;
  final rawExt = _detectExt(raw);
  final rawIsPng = rawExt == 'png';

  try {
    final decoded = img.decodeImage(raw);
    if (decoded == null) {
      return (bytes: raw, isPng: rawIsPng);
    }

    final oriented = img.bakeOrientation(decoded);
    final w = oriented.width;
    final h = oriented.height;
    final needsResize = w > job.maxDimension || h > job.maxDimension;
    final keepTransparency = _hasVisibleTransparency(oriented);

    img.Image working = oriented;
    if (needsResize) {
      if (w >= h) {
        working = img.copyResize(
          oriented,
          width: job.maxDimension,
          interpolation: img.Interpolation.linear,
        );
      } else {
        working = img.copyResize(
          oriented,
          height: job.maxDimension,
          interpolation: img.Interpolation.linear,
        );
      }
    }

    if (keepTransparency) {
      final pngBytes = Uint8List.fromList(img.encodePng(working, level: 6));
      if (needsResize || pngBytes.lengthInBytes < raw.lengthInBytes) {
        return (bytes: pngBytes, isPng: true);
      }
      return (bytes: raw, isPng: rawIsPng);
    }

    // Image opaque (photos & captures) : JPEG 82 équilibré, 2ème passe douce à 72 si nécessaire.
    Uint8List jpgBytes = Uint8List.fromList(
      img.encodeJpg(working, quality: _kJpegQualityPrimary),
    );
    if (jpgBytes.lengthInBytes > job.maxBytes) {
      final softer = Uint8List.fromList(
        img.encodeJpg(working, quality: _kJpegQualityFallback),
      );
      if (softer.lengthInBytes < jpgBytes.lengthInBytes) {
        jpgBytes = softer;
      }
    }

    if (needsResize || jpgBytes.lengthInBytes < raw.lengthInBytes) {
      return (bytes: jpgBytes, isPng: false);
    }
    return (bytes: raw, isPng: rawIsPng);
  } catch (e) {
    debugPrint('[ImageCompression] isolate error: $e');
    return (bytes: raw, isPng: rawIsPng);
  }
}

Future<Uint8List> _resizeInIsolate(Uint8List bytes) async {
  ui.Codec? codec;
  ui.FrameInfo? frame;
  try {
    codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: _kMaxWidth,
      targetHeight: _kMaxHeight,
    );
    frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    if (data != null) return data.buffer.asUint8List();
  } catch (e) {
    debugPrint('[ImageCompression] isolate error: $e');
  } finally {
    // Libération explicite des ressources GPU — crucial pour éviter le crash
    try {
      frame?.image.dispose();
    } catch (_) {}
    try {
      codec?.dispose();
    } catch (_) {}
  }
  return bytes; // fallback : retourne les bytes d'origine
}

// ─────────────────────────────────────────────────────────────────────────────
// Helper public
// ─────────────────────────────────────────────────────────────────────────────

class ImageCompressionHelper {
  /// Détecte l'extension réelle d'une image depuis ses magic bytes.
  static String detectExtension(Uint8List bytes, {String fallback = 'jpg'}) {
    return _detectExt(bytes, fallback: fallback);
  }

  /// Sélectionne et compresse une image de couverture.
  ///
  /// Étape 1 : ImagePicker réduit déjà à 960×640 + qualité 78
  ///           → résultat JPEG typiquement < 200 Ko
  /// Étape 2 : Si encore > 350 Ko (ex. format PNG/HEIC depuis galerie),
  ///           on optimise dans un `compute()` isolate pour ne JAMAIS
  ///           bloquer ni crasher le thread principal
  static Future<String?> pickAndCompressCoverImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: _kMaxWidth.toDouble(),
        maxHeight: _kMaxHeight.toDouble(),
        imageQuality: _kQuality,
      );

      if (picked == null) return null;

      Uint8List bytes = await File(picked.path).readAsBytes();

      // Recompression uniquement si le fichier est encore trop lourd
      if (bytes.lengthInBytes > _kMaxBytes) {
        final res = await compressImageBytes(
          bytes,
          maxDimension: _kMaxWidth,
          maxBytes: _kMaxBytes,
        );
        bytes = res.bytes;
      }

      final ext = detectExtension(bytes);
      final mime = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      return 'data:$mime;base64,${base64Encode(bytes)}';
    } catch (e) {
      debugPrint('[ImageCompression] pick error: $e');
      return null;
    }
  }

  /// Compresse des bytes bruts dans un isolate.
  static Future<Uint8List> compressRawBytes(
    Uint8List bytes, {
    int maxWidth = _kMaxWidth,
    int maxHeight = _kMaxHeight,
  }) async {
    if (bytes.lengthInBytes <= _kMaxBytes) return bytes;
    try {
      return await compute(_resizeInIsolate, bytes);
    } catch (e) {
      debugPrint('[ImageCompression] compressRawBytes error: $e');
      return bytes;
    }
  }

  /// Optimise et redimensionne proportionnellement une image (Windows, Web & Mobile)
  /// avec compression équilibrée :
  /// - images opaques -> JPEG qualité 82 (ou 72 si encore > [maxBytes])
  /// - images avec vraie transparence -> PNG compressé (niveau 6)
  static Future<({Uint8List bytes, bool isPng})> compressImageBytes(
    Uint8List bytes, {
    int maxDimension = 1280,
    int maxBytes = 450 * 1024,
  }) async {
    try {
      return await compute(
        _compressBalancedInIsolate,
        _CompressJob(
          bytes: bytes,
          maxDimension: maxDimension,
          maxBytes: maxBytes,
        ),
      );
    } catch (e) {
      debugPrint('[ImageCompression] compressImageBytes error: $e');
      return (bytes: bytes, isPng: detectExtension(bytes) == 'png');
    }
  }
}
