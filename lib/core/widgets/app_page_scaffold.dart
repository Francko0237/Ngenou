import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Gabarit de page responsive :
/// - Mobile (< 1024 px) : 1 colonne centrée
/// - Desktop (>= 1024 px) : barre latérale optionnelle + contenu centré (max 720 px)
class AppPageScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget? sidebar;
  final Widget body;
  final Widget? rightPanel;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;

  const AppPageScaffold({
    super.key,
    this.appBar,
    this.sidebar,
    required this.body,
    this.rightPanel,
    this.bottomNavigationBar,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: isDesktop ? null : appBar,
      bottomNavigationBar: isDesktop ? null : bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      body: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sidebar != null) sidebar!,
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppBreakpoints.feedMaxWidth,
                      ),
                      child: body,
                    ),
                  ),
                ),
                if (rightPanel != null) rightPanel!,
              ],
            )
          : body,
    );
  }
}
