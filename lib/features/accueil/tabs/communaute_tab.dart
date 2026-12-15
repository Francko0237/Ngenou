import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/widgets/app_section_header.dart';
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
  int _section = 0; // 0 = Groupes, 1 = Amis, 2 = Mon Jardin

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.feedMaxWidth,
        ),
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: AppSectionHeader(
                title: 'Communauté',
                subtitle: 'Groupes, camarades et ton jardin de savoir',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: SizedBox(
                key: widget.segmentedKey,
                width: double.infinity,
                child: AppTabBar(
                  labels: const ['Groupes', 'Amis', 'Mon Jardin'],
                  selectedIndex: _section,
                  scrollable: true,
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
        ),
      ),
    );
  }
}
