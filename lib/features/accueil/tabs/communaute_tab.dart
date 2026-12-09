import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/widgets/app_tab_bar.dart';
import '../../social/friends_page.dart';
import '../../social/groups_page.dart';
import '../../social/personal_space_page.dart';

class CommunauteTab extends StatefulWidget {
  final GlobalKey? segmentedKey;
  const CommunauteTab({super.key, this.segmentedKey});

  @override
  State<CommunauteTab> createState() => _CommunauteTabState();
}

class _CommunauteTabState extends State<CommunauteTab> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm + 2,
            AppSpacing.md,
            AppSpacing.xs + 2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Communauté', style: context.text.headlineMedium),
                    Text(
                      'Groupes, camarades et ton jardin de savoir',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: ConstrainedBox(
            key: widget.segmentedKey,
            constraints: const BoxConstraints(maxWidth: 520),
            child: AppTabBar(
              labels: const ['Groupes', 'Amis', 'Mon Jardin'],
              selectedIndex: _section,
              onChanged: (idx) => setState(() => _section = idx),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _section,
            children: const [
              GroupsPage(embedded: true),
              FriendsPage(embedded: true),
              PersonalSpacePage(embedded: true),
            ],
          ),
        ),
      ],
    );
  }
}
