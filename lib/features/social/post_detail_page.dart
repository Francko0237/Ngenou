import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/models/social_post.dart';
import 'post_comments_sheet.dart';
import 'widgets/social_post_card.dart';

class PostDetailPage extends StatefulWidget {
  final SocialPost post;
  final bool openCommentsOnLoad;

  const PostDetailPage({
    super.key,
    required this.post,
    this.openCommentsOnLoad = false,
  });

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  @override
  void initState() {
    super.initState();
    if (widget.openCommentsOnLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => PostCommentsSheet(post: widget.post),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          'Publication',
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.feedMaxWidth,
            ),
            child: SocialPostCard(
              post: widget.post,
              onPostRemoved: () {
                if (mounted) Navigator.pop(context);
              },
            ),
          ),
        ),
      ),
    );
  }
}
