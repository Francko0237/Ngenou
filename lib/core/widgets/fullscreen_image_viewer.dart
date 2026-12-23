import 'package:material_ui/material_ui.dart';

/// Visionneuse d'image plein écran bord à bord :
/// - Lorsque l'utilisateur zoome (pincement ou double-tap), l'image occupe tout
///   l'écran sans rester enfermée dans un cadre noir.
/// - Lorsque l'image n'est pas zoomée, un glissement vers le bas permet de la
///   fermer de façon fluide (façon messagerie moderne).
class FullScreenImageViewer extends StatefulWidget {
  final ImageProvider imageProvider;
  final String? heroTag;

  const FullScreenImageViewer({
    super.key,
    required this.imageProvider,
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

  @override
  Widget build(BuildContext context) {
    final progress = (_dragY / 280.0).clamp(0.0, 1.0);
    final bgOpacity = (1.0 - (progress * 0.65)).clamp(0.2, 1.0);
    final scale = 1.0 - (progress * 0.12);

    Widget image = Image(
      image: widget.imageProvider,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.broken_image_outlined,
        size: 48,
        color: Colors.white70,
      ),
    );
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
