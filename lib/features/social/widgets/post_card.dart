import 'package:material_ui/material_ui.dart';
import '../../../core/widgets/app_card.dart';

/// Conteneur de carte de publication réutilisable déléguant vers [AppCard].
class PostCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const PostCard({
    super.key,
    required this.child,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(onTap: onTap, child: child);
  }
}
