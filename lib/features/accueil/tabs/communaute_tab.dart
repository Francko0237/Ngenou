import 'package:material_ui/material_ui.dart';
import '../../../core/widgets/ngenou_ui.dart';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Communauté',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : const Color(0xFF15151C),
                      ),
                    ),
                    Text(
                      'Groupes, camarades et ton jardin de savoir',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ConstrainedBox(
            key: widget.segmentedKey,
            constraints: const BoxConstraints(maxWidth: 520),
            child: NgenouPillTabs(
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
