import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../design/design_system.dart';
import '../services/media_offline_cache_service.dart';

/// Retourne un [ImageProvider] cache-first : utilise le fichier local si déjà
/// téléchargé (100 % hors-ligne et instantané), sinon retombe sur le réseau.
ImageProvider cachedMediaImageProvider(String url) {
  if (!kIsWeb) {
    final localPath = MediaOfflineCacheService.instance.getLocalPathSync(url);
    if (localPath != null) {
      return FileImage(File(localPath));
    }
  }
  return NetworkImage(url);
}

/// Résout de façon asynchrone le meilleur [ImageProvider] pour [url]
/// (vérifie aussi le disque local sans jamais déclencher d'appel réseau).
Future<ImageProvider> resolveCachedMediaImageProvider(String url) async {
  if (!kIsWeb) {
    final localPath =
        await MediaOfflineCacheService.instance.getExistingLocalPath(url);
    if (localPath != null) {
      return FileImage(File(localPath));
    }
  }
  return NetworkImage(url);
}

/// Image réseau cache-first avec placeholder animé aux couleurs de Ngenou.
///
/// - Sur mobile/desktop : lit automatiquement depuis `MediaOfflineCacheService`
///   (même en ligne) et télécharge une seule fois pour un accès 100 % hors-ligne.
/// - Sur web : affiche directement via `Image.network`.
class AppNetworkImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? errorWidget;
  final bool showErrorLabel;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.errorWidget,
    this.showErrorLabel = true,
  });

  @override
  State<AppNetworkImage> createState() => _AppNetworkImageState();
}

class _AppNetworkImageState extends State<AppNetworkImage> {
  String? _localPath;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    MediaOfflineCacheService.instance.addListener(_onCacheUpdated);
    if (!kIsWeb) {
      _resolve();
    }
  }

  @override
  void didUpdateWidget(covariant AppNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _localPath = null;
      _failed = false;
      if (!kIsWeb) {
        _resolve();
      }
    }
  }

  @override
  void dispose() {
    MediaOfflineCacheService.instance.removeListener(_onCacheUpdated);
    super.dispose();
  }

  void _onCacheUpdated() {
    if (kIsWeb || _localPath != null || !mounted) return;
    final hit = MediaOfflineCacheService.instance.getLocalPathSync(widget.url);
    if (hit != null && hit != _localPath) {
      setState(() {
        _localPath = hit;
        _loading = false;
        _failed = false;
      });
    }
  }

  Future<void> _resolve() async {
    final url = widget.url.trim();
    if (url.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }

    final syncHit = MediaOfflineCacheService.instance.getLocalPathSync(url);
    if (syncHit != null) {
      _localPath = syncHit;
      _loading = false;
      _failed = false;
      return;
    }

    _loading = true;
    _failed = false;

    final path = await MediaOfflineCacheService.instance.getOrDownload(url);
    if (!mounted || widget.url.trim() != url) return;
    setState(() {
      _localPath = path;
      _loading = false;
      _failed = path == null;
    });
  }

  Widget _wrapRadius(Widget child) {
    if (widget.borderRadius != null) {
      return ClipRRect(borderRadius: widget.borderRadius!, child: child);
    }
    return child;
  }

  Widget _buildError() {
    if (widget.errorWidget != null) return widget.errorWidget!;
    return _NgenouImagePlaceholder(
      width: widget.width,
      height: widget.height,
      isError: true,
      showErrorLabel: widget.showErrorLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final img = Image.network(
        widget.url,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0.0 : 1.0,
            duration: AppDurations.normal,
            curve: Curves.easeOut,
            child: child,
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return _NgenouImagePlaceholder(
            width: widget.width,
            height: widget.height,
            isError: false,
            showErrorLabel: false,
          );
        },
        errorBuilder: (_, __, ___) => _buildError(),
      );
      return _wrapRadius(img);
    }

    if (_localPath != null) {
      final img = Image.file(
        File(_localPath!),
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0.0 : 1.0,
            duration: AppDurations.normal,
            curve: Curves.easeOut,
            child: child,
          );
        },
        errorBuilder: (_, __, ___) {
          // Fichier local corrompu : évincer et afficher l'état erreur
          MediaOfflineCacheService.instance.evict(widget.url);
          return _buildError();
        },
      );
      return _wrapRadius(img);
    }

    if (_failed && !_loading) {
      return _wrapRadius(_buildError());
    }

    return _wrapRadius(
      _NgenouImagePlaceholder(
        width: widget.width,
        height: widget.height,
        isError: false,
        showErrorLabel: false,
      ),
    );
  }
}

class _NgenouImagePlaceholder extends StatefulWidget {
  final double? width;
  final double? height;
  final bool isError;
  final bool showErrorLabel;

  const _NgenouImagePlaceholder({
    this.width,
    this.height,
    required this.isError,
    required this.showErrorLabel,
  });

  @override
  State<_NgenouImagePlaceholder> createState() =>
      _NgenouImagePlaceholderState();
}

class _NgenouImagePlaceholderState extends State<_NgenouImagePlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: AppDurations.shimmer);
    if (!widget.isError) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_NgenouImagePlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isError && _ctrl.isAnimating) {
      _ctrl.stop();
    } else if (!widget.isError && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = widget.height;
    final compact = h != null && h < 110;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final tint = widget.isError
            ? c.subtleSurface
            : Color.lerp(
                c.subtleSurface,
                c.primary.withValues(alpha: 0.12),
                _ctrl.value,
              )!;

        return Container(
          width: widget.width ?? double.infinity,
          height: widget.height ?? (compact ? null : 200),
          color: tint,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Opacity(
                opacity: widget.isError ? 0.45 : (0.35 + 0.30 * _ctrl.value),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: compact ? 24 : 42,
                  height: compact ? 24 : 42,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(
                    widget.isError
                        ? Icons.broken_image_outlined
                        : Icons.image_outlined,
                    size: compact ? 22 : 34,
                    color: c.textSecondary,
                  ),
                ),
              ),
              if (widget.isError && widget.showErrorLabel && !compact) ...[
                const SizedBox(height: AppSpacing.xs + 2),
                Text(
                  'Image indisponible',
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
