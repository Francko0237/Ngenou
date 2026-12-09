import 'package:material_ui/material_ui.dart';
import '../../../core/theme/ngenou_theme_ext.dart';

/// Skeleton / Shimmer léger sans dépendance externe pour le chargement du fil.
class PostFeedSkeleton extends StatefulWidget {
  final int count;
  const PostFeedSkeleton({super.key, this.count = 3});

  @override
  State<PostFeedSkeleton> createState() => _PostFeedSkeletonState();
}

class _PostFeedSkeletonState extends State<PostFeedSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.ngenouTokens;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final alpha = 0.06 + (_ctrl.value * 0.08);
        final boneColor =
            (isDark ? Colors.white : Theme.of(context).colorScheme.primary)
                .withValues(alpha: alpha);

        return Column(
          children: List.generate(widget.count, (index) {
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: EdgeInsets.all(tokens.cardPadding),
              decoration: BoxDecoration(
                color: tokens.cardSurface,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(color: tokens.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: boneColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 120,
                            height: 13,
                            decoration: BoxDecoration(
                              color: boneColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 75,
                            height: 10,
                            decoration: BoxDecoration(
                              color: boneColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        width: 74,
                        height: 24,
                        decoration: BoxDecoration(
                          color: boneColor,
                          borderRadius: BorderRadius.circular(
                            tokens.chipRadius,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    height: 15,
                    decoration: BoxDecoration(
                      color: boneColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 230,
                    height: 13,
                    decoration: BoxDecoration(
                      color: boneColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 82,
                        height: 36,
                        decoration: BoxDecoration(
                          color: boneColor,
                          borderRadius: BorderRadius.circular(
                            tokens.chipRadius,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 56,
                        height: 36,
                        decoration: BoxDecoration(
                          color: boneColor,
                          borderRadius: BorderRadius.circular(
                            tokens.chipRadius,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        );
      },
    );
  }
}
