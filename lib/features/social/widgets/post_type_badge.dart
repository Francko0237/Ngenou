import 'package:material_ui/material_ui.dart';
import '../../../core/localization/app_l10n.dart';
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

    final label = switch (postType) {
      PostType.question => context.t('social_posts.type_question'),
      PostType.discovery => context.t('social_posts.type_discovery'),
      PostType.projectShowcase => context.t('social_posts.type_project_showcase'),
      PostType.discussion => context.t('social_posts.type_discussion'),
    };

    return AppBadge(
      label: label,
      icon: icon,
      tone: tone,
    );
  }
}
