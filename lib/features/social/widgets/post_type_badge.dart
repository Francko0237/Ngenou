import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_post.dart';
import '../../../core/theme/ngenou_theme_ext.dart';

/// Badge sémantique doux pour le type de publication
/// (Question = ambre, Découverte = bleu, Création = émeraude).
class PostTypeBadge extends StatelessWidget {
  final PostType postType;

  const PostTypeBadge({super.key, required this.postType});

  @override
  Widget build(BuildContext context) {
    final tokens = context.ngenouTokens;
    final (Color color, IconData icon) = switch (postType) {
      PostType.question => (tokens.questionColor, Icons.help_outline_rounded),
      PostType.discovery => (tokens.discoveryColor, Icons.auto_awesome_rounded),
      PostType.projectShowcase => (tokens.creationColor, Icons.rocket_launch_outlined),
      PostType.discussion => (const Color(0xFF6366F1), Icons.forum_outlined),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(tokens.chipRadius),
        border: Border.all(
          color: color.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            postType.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
