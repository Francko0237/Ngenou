import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../design/design_system.dart';
import '../utils/course_context_mapper.dart';
import 'app_network_image.dart';

/// Visuel de couverture réutilisable pour les cartes de cours
/// (`Mes Cours` et `Catalogue de cours publics`).
///
/// - Si [coverImageUrl] est valide (data URI base64, HTTP/HTTPS, asset, fichier),
///   affiche l'image proprement avec `BoxFit.cover` et un léger voile supérieur
///   pour la lisibilité des badges.
/// - Sinon (ou en cas d'erreur de chargement), affiche un visuel automatique
///   minimaliste et élégant avec détection multilingue de l'icône SVG et repli
///   Material garanti (jamais vide).
class CourseCoverArt extends StatefulWidget {
  final String titre;
  final String? matiereNom;
  final String? coverImageUrl;
  final Color accentColor;
  final IconData? icon;
  final double iconMedallionSize;
  final bool showTopScrim;
  final bool showBottomScrim;

  const CourseCoverArt({
    super.key,
    required this.titre,
    this.matiereNom,
    this.coverImageUrl,
    required this.accentColor,
    this.icon,
    this.iconMedallionSize = 52,
    this.showTopScrim = true,
    this.showBottomScrim = false,
  });

  /// Indique si [url] correspond à une source d'image non vide et exploitable.
  static bool hasValidCoverUrl(String? url) {
    if (url == null) return false;
    final trimmed = url.trim();
    return trimmed.isNotEmpty;
  }

  @override
  State<CourseCoverArt> createState() => _CourseCoverArtState();
}

class _CourseCoverArtState extends State<CourseCoverArt> {
  Uint8List? _decodedBytes;
  String? _lastDecodedUrl;

  @override
  void initState() {
    super.initState();
    _syncBase64Cache();
  }

  @override
  void didUpdateWidget(covariant CourseCoverArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverImageUrl != widget.coverImageUrl) {
      _syncBase64Cache();
    }
  }

  void _syncBase64Cache() {
    final raw = widget.coverImageUrl?.trim();
    if (raw == _lastDecodedUrl) return;
    _lastDecodedUrl = raw;
    _decodedBytes = null;

    if (raw != null && raw.startsWith('data:image')) {
      try {
        final commaIdx = raw.indexOf(',');
        final b64 = commaIdx != -1 ? raw.substring(commaIdx + 1) : raw;
        final bytes = base64Decode(b64);
        if (bytes.isNotEmpty) {
          _decodedBytes = bytes;
        }
      } catch (_) {
        _decodedBytes = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final raw = widget.coverImageUrl?.trim();

    Widget? imageChild;
    if (raw != null && raw.isNotEmpty) {
      if (raw.startsWith('data:image')) {
        final bytes = _decodedBytes;
        if (bytes != null) {
          imageChild = Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _buildAutoCover(context, isDark),
          );
        }
      } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
        imageChild = AppNetworkImage(
          url: raw,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          showErrorLabel: false,
          errorWidget: _buildAutoCover(context, isDark),
        );
      } else if (raw.startsWith('assets/')) {
        imageChild = Image.asset(
          raw,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildAutoCover(context, isDark),
        );
      } else {
        imageChild = Image.file(
          File(raw),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildAutoCover(context, isDark),
        );
      }
    }

    final hasImage = imageChild != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasImage) imageChild else _buildAutoCover(context, isDark),

        // Léger voile supérieur uniquement si une vraie photo est affichée
        if (hasImage && widget.showTopScrim)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.45],
                    colors: [
                      Colors.black.withValues(alpha: 0.30),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

        if (hasImage && widget.showBottomScrim)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.55, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.38),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Fine ligne de séparation entre la couverture et le corps de la carte
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 1,
          child: ColoredBox(
            color: c.border.withValues(alpha: isDark ? 0.35 : 0.50),
          ),
        ),
      ],
    );
  }

  Widget _buildAutoCover(BuildContext context, bool isDark) {
    final c = context.colors;
    final accent = widget.accentColor;
    final spec = CourseContextMapper.resolveVisual(
      widget.titre,
      matiereNom: widget.matiereNom,
      icon: widget.icon,
      couleur: accent,
    );

    final bgStart = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.24 : 0.14),
      c.cardSurface,
    );
    final bgEnd = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.08 : 0.05),
      c.cardSurface,
    );

    final iconTint = _resolveAccessibleTint(accent, isDark);
    final medallionSize = widget.iconMedallionSize;
    final iconSize = medallionSize * 0.52;
    final useSvg = CourseContextMapper.bundledOutlineSvgs.contains(
      spec.svgAsset,
    );

    return ClipRect(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [bgStart, bgEnd],
          ),
        ),
        child: Stack(
          children: [
            // Cercle décoratif doux en bas à droite
            Positioned(
              right: -28,
              bottom: -34,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: isDark ? 0.11 : 0.08),
                ),
              ),
            ),
            // Petit anneau discret en haut à gauche
            Positioned(
              left: -18,
              top: -22,
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.14 : 0.10),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            // Médaillon central d'icône
            Center(
              child: Container(
                width: medallionSize,
                height: medallionSize,
                decoration: BoxDecoration(
                  color: isDark
                      ? c.elevatedSurface.withValues(alpha: 0.78)
                      : Colors.white.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.30 : 0.22),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: useSvg
                    ? SvgPicture.asset(
                        spec.svgAsset,
                        width: iconSize,
                        height: iconSize,
                        colorFilter: ColorFilter.mode(
                          iconTint,
                          BlendMode.srcIn,
                        ),
                        placeholderBuilder: (_) => Icon(
                          spec.fallbackIcon,
                          size: iconSize,
                          color: iconTint,
                        ),
                      )
                    : Icon(
                        spec.fallbackIcon,
                        size: iconSize,
                        color: iconTint,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Assure un bon contraste de l'icône sur le médaillon (évite les jaunes/pastels illisibles).
  Color _resolveAccessibleTint(Color color, bool isDark) {
    final hsl = HSLColor.fromColor(color);
    if (isDark) {
      if (hsl.lightness < 0.56) {
        return hsl.withLightness(0.64).toColor();
      }
      return color;
    } else {
      if (hsl.lightness > 0.48) {
        return hsl.withLightness(0.40).toColor();
      }
      return color;
    }
  }
}
