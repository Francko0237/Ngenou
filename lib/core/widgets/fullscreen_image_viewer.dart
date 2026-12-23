import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../services/avatar_cache_service.dart';

/// Visionneuse d'image plein écran bord à bord :
/// - Lorsque l'utilisateur zoome (pincement ou double-tap), l'image occupe tout
///   l'écran sans rester enfermée dans un cadre noir.
/// - Lorsque l'image n'est pas zoomée, un glissement vers le bas permet de la
///   fermer de façon fluide.
/// - En mode progressif (`showProgressiveAvatar`), affiche immédiatement la
///   miniature floue en grand et télécharge automatiquement la version HD avec
///   une fine barre de progression indéterminée (indigo/violet), sans bouton
///   ni pourcentage.
class FullScreenImageViewer extends StatefulWidget {
  final ImageProvider? imageProvider;
  final Uint8List? lowResPlaceholderBytes;
  final Future<Uint8List?> Function()? loadFullResBytes;
  final String? heroTag;

  const FullScreenImageViewer({
    super.key,
    this.imageProvider,
    this.lowResPlaceholderBytes,
    this.loadFullResBytes,
    this.heroTag,
  });

  static Future<void> show(
    BuildContext context, {
    required ImageProvider imageProvider,
    String? heroTag,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      useSafeArea: false,
      builder: (_) => FullScreenImageViewer(
        imageProvider: imageProvider,
        heroTag: heroTag,
      ),
    );
  }

  /// Ouvre immédiatement la photo floue (basse qualité) en plein écran puis
  /// lance automatiquement le téléchargement HD avec une barre de progression
  /// discrète (indigo/violet), sans pourcentage ni bouton à cliquer.
  static Future<void> showProgressiveAvatar(
    BuildContext context, {
    required String avatarUrl,
    Uint8List? lowResBytes,
    String? heroTag,
  }) {
    final cachedHd = AvatarCacheService.instance.getCachedHdSync(avatarUrl);
    if (cachedHd != null && cachedHd.isNotEmpty) {
      return show(
        context,
        imageProvider: MemoryImage(cachedHd),
        heroTag: heroTag,
      );
    }

    return showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      useSafeArea: false,
      builder: (_) => FullScreenImageViewer(
        lowResPlaceholderBytes: lowResBytes,
        loadFullResBytes: () =>
            AvatarCacheService.instance.downloadHdAvatar(avatarUrl),
        heroTag: heroTag,
      ),
    );
  }

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer>
    with TickerProviderStateMixin {
  final TransformationController _ctrl = TransformationController();
  late final AnimationController _zoomAnimCtrl;
  Animation<Matrix4>? _zoomAnim;
  late final AnimationController _dragAnimCtrl;
  Animation<double>? _dragSnapAnim;
  TapDownDetails? _doubleTapDetails;

  double _dragY = 0.0;
  Uint8List? _hdBytes;
  bool _downloadingHd = false;
  bool _hdOfflineFailed = false;

  bool get _isProgressive => widget.loadFullResBytes != null;

  @override
  void initState() {
    super.initState();
    _zoomAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
      if (_zoomAnim != null) {
        _ctrl.value = _zoomAnim!.value;
      }
    });
    _dragAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
      if (_dragSnapAnim != null && mounted) {
        setState(() => _dragY = _dragSnapAnim!.value);
      }
    });

    if (_isProgressive) {
      _startHdDownload();
    }
  }

  Future<void> _startHdDownload() async {
    setState(() {
      _downloadingHd = true;
      _hdOfflineFailed = false;
    });
    try {
      final bytes = await widget.loadFullResBytes!.call();
      if (!mounted) return;
      if (bytes != null && bytes.isNotEmpty) {
        setState(() {
          _hdBytes = bytes;
          _downloadingHd = false;
          _hdOfflineFailed = false;
        });
      } else {
        setState(() {
          _downloadingHd = false;
          _hdOfflineFailed = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _downloadingHd = false;
          _hdOfflineFailed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _zoomAnimCtrl.dispose();
    _dragAnimCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  bool get _isZoomed => _ctrl.value.getMaxScaleOnAxis() > 1.05;

  void _handleDoubleTap() {
    final currentScale = _ctrl.value.getMaxScaleOnAxis();
    final Matrix4 end;
    if (currentScale > 1.2) {
      end = Matrix4.identity();
    } else {
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      const targetScale = 2.6;
      end = Matrix4.identity()
        ..translateByDouble(
          -pos.dx * (targetScale - 1),
          -pos.dy * (targetScale - 1),
          0,
          1,
        )
        ..scaleByDouble(targetScale, targetScale, 1, 1);
    }

    _zoomAnim = Matrix4Tween(
      begin: _ctrl.value,
      end: end,
    ).animate(CurvedAnimation(parent: _zoomAnimCtrl, curve: Curves.easeOutCubic));
    _zoomAnimCtrl.forward(from: 0);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isZoomed) return;
    _dragAnimCtrl.stop();
    final next = (_dragY + details.delta.dy).clamp(0.0, 360.0);
    if (next != _dragY) {
      setState(() => _dragY = next);
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_isZoomed) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragY > 110 || velocity > 650) {
      Navigator.pop(context);
      return;
    }
    _snapDragBack();
  }

  void _snapDragBack() {
    if (_dragY <= 0.0) return;
    _dragSnapAnim = Tween<double>(begin: _dragY, end: 0.0).animate(
      CurvedAnimation(parent: _dragAnimCtrl, curve: Curves.easeOutCubic),
    );
    _dragAnimCtrl.forward(from: 0);
  }

  Widget _buildImageContent() {
    if (!_isProgressive) {
      return Image(
        image: widget.imageProvider!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Icon(
          Icons.broken_image_outlined,
          size: 48,
          color: Colors.white70,
        ),
      );
    }

    final Widget activeChild;
    if (_hdBytes != null && _hdBytes!.isNotEmpty) {
      activeChild = Image.memory(
        _hdBytes!,
        key: const ValueKey('hd_avatar'),
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const Icon(
          Icons.broken_image_outlined,
          size: 48,
          color: Colors.white70,
        ),
      );
    } else if (widget.lowResPlaceholderBytes != null &&
        widget.lowResPlaceholderBytes!.isNotEmpty) {
      activeChild = ImageFiltered(
        key: const ValueKey('lowres_blur_avatar'),
        imageFilter: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11),
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Image.memory(
            widget.lowResPlaceholderBytes!,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
      );
    } else {
      activeChild = const SizedBox(
        key: ValueKey('empty_avatar_wait'),
        width: 120,
        height: 120,
        child: Icon(Icons.person_rounded, size: 72, color: Colors.white38),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: activeChild,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final progress = (_dragY / 280.0).clamp(0.0, 1.0);
    final bgOpacity = (1.0 - (progress * 0.65)).clamp(0.2, 1.0);
    final scale = 1.0 - (progress * 0.12);

    Widget image = _buildImageContent();
    if (widget.heroTag != null) {
      image = Hero(tag: widget.heroTag!, child: image);
    }

    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: bgOpacity),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: GestureDetector(
                onDoubleTapDown: (details) => _doubleTapDetails = details,
                onDoubleTap: _handleDoubleTap,
                onVerticalDragUpdate: _onVerticalDragUpdate,
                onVerticalDragEnd: _onVerticalDragEnd,
                onVerticalDragCancel: _snapDragBack,
                child: Transform.translate(
                  offset: Offset(0, _dragY),
                  child: Transform.scale(
                    scale: scale,
                    child: InteractiveViewer(
                      transformationController: _ctrl,
                      minScale: 1.0,
                      maxScale: 6.0,
                      clipBehavior: Clip.none,
                      child: SizedBox.expand(
                        child: Center(child: image),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_isProgressive && _downloadingHd)
              Positioned(
                left: 0,
                right: 0,
                bottom: 34,
                child: SafeArea(
                  child: IgnorePointer(
                    child: Center(
                      child: SizedBox(
                        width: 156,
                        height: 3.2,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.18),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              c.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_isProgressive && !_downloadingHd && _hdOfflineFailed)
              Positioned(
                left: 0,
                right: 0,
                bottom: 30,
                child: SafeArea(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 14,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.t('common.offline'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: Opacity(
                  opacity: (1.0 - progress * 1.4).clamp(0.0, 1.0),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.56),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 22),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
