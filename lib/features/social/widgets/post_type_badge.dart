import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_post.dart';
import '../../../core/widgets/app_chip.dart';

/// Badge sémantique doux pour le type de publication, basé sur [AppBadge].
class PostTypeBadge extends StatelessWidget {
  final PostType postType;

  const PostTypeBadge({super.key, required this.postType});

  @override
  Widget build(BuildContext context) {
    final (AppSemanticTone tone, IconData icon) = switch (postType) {
      PostType.question => (AppSemanticTone.question, Icons.help_outline_rounded),
      PostType.discovery => (AppSemanticTone.info, Icons.auto_awesome_rounded),
      PostType.projectShowcase => (
        AppSemanticTone.success,
        Icons.rocket_launch_outlined,
      ),
      PostType.discussion => (AppSemanticTone.primary, Icons.forum_outlined),
    };

    return AppBadge(
      label: postType.label,
      icon: icon,
      tone: tone,
    );
  }
}
