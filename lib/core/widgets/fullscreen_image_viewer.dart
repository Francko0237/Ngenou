import 'package:material_ui/material_ui.dart';

/// Visionneuse d'image plein écran bord à bord :
/// lorsque l'utilisateur zoome (pincement ou double-tap), l'image occupe tout
/// l'écran sans rester enfermée dans un cadre noir.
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
      barrierColor: Colors.black,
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
    with SingleTickerProviderStateMixin {
  final TransformationController _ctrl = TransformationController();
  late final AnimationController _animCtrl;
  Animation<Matrix4>? _zoomAnim;
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
      if (_zoomAnim != null) {
        _ctrl.value = _zoomAnim!.value;
      }
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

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
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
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
      backgroundColor: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (details) => _doubleTapDetails = details,
              onDoubleTap: _handleDoubleTap,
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
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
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
        ],
      ),
    );
  }
}
