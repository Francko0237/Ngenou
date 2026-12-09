import 'package:material_ui/material_ui.dart';
import '../../../core/widgets/app_skeleton.dart';

/// Skeleton du fil Découvrir déléguant vers [AppSkeleton].
class PostFeedSkeleton extends StatelessWidget {
  final int count;
  const PostFeedSkeleton({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) => AppSkeleton(count: count);
}
