import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/widgets/ngenou_ui.dart';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: ngenouBgColor(isDark),
      appBar: AppBar(
        title: const Text(
          'Publication',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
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
