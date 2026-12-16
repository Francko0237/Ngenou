import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Image réseau avec placeholder animé aux couleurs de Ngenou pendant le
/// chargement et repli soigné en cas d'erreur (jamais d'écran blanc).
class AppNetworkImage extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final img = Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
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
          width: width,
          height: height,
          isError: false,
          showErrorLabel: false,
        );
      },
      errorBuilder: (_, __, ___) {
        if (errorWidget != null) return errorWidget!;
        return _NgenouImagePlaceholder(
          width: width,
          height: height,
          isError: true,
          showErrorLabel: showErrorLabel,
        );
      },
    );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: img);
    }
    return img;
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
