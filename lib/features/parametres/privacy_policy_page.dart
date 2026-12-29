import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';

class PrivacyPolicyPage extends StatefulWidget {
  final int initialTab;
  const PrivacyPolicyPage({super.key, this.initialTab = 0});

  @override
  State<PrivacyPolicyPage> createState() => _PrivacyPolicyPageState();
}

class _PrivacyPolicyPageState extends State<PrivacyPolicyPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  static const String publicPolicyUrl = 'https://www.ngenou.top/confidentialite';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _copyPublicUrl() {
    Clipboard.setData(const ClipboardData(text: publicPolicyUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tRead('privacy.link_copied'),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: c.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          context.t('privacy.page_title'),
          style: context.text.titleLarge,
        ),
        actions: [
          IconButton(
            tooltip: context.t('privacy.copy_link_tooltip'),
            icon: Icon(Icons.share_rounded, color: c.primary, size: 20),
            onPressed: _copyPublicUrl,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: c.primary,
          indicatorWeight: 3,
          labelColor: c.primary,
          unselectedLabelColor: c.textSecondary,
          labelStyle: context.text.labelLarge,
          unselectedLabelStyle: context.text.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          dividerColor: c.divider,
          tabs: [
            Tab(text: context.t('privacy.tab_privacy')),
            Tab(text: context.t('privacy.tab_terms')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildPrivacyTab(), _buildTermsTab()],
      ),
    );
  }

  /// Conteneur commun : largeur max centrée sur tablette / desktop.
  Widget _tabList(List<Widget> children) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppBreakpoints.feedMaxWidth),
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: AppSpacing.lg,
          ),
          children: children,
        ),
      ),
    );
  }

  Widget _buildPrivacyTab() {
    return _tabList([
      _buildHeaderCard(
        title: context.t('privacy.priv_header_title'),
        date: context.t('privacy.priv_header_date'),
        badgeText: context.t('privacy.priv_header_badge'),
        description: context.t('privacy.priv_header_desc'),
      ),
      const SizedBox(height: AppSpacing.md),
      _buildClauseCard(
        icon: Icons.business_center_rounded,
        tone: AppSemanticTone.info,
        title: context.t('privacy.priv_c1_title'),
        content: context.t('privacy.priv_c1_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.storage_rounded,
        tone: AppSemanticTone.success,
        title: context.t('privacy.priv_c2_title'),
        content: context.t('privacy.priv_c2_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.psychology_rounded,
        tone: AppSemanticTone.primary,
        title: context.t('privacy.priv_c3_title'),
        content: context.t('privacy.priv_c3_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.cloud_sync_rounded,
        tone: AppSemanticTone.warning,
        title: context.t('privacy.priv_c4_title'),
        content: context.t('privacy.priv_c4_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.delete_forever_rounded,
        tone: AppSemanticTone.error,
        title: context.t('privacy.priv_c5_title'),
        content: context.t('privacy.priv_c5_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.verified_user_rounded,
        tone: AppSemanticTone.info,
        title: context.t('privacy.priv_c6_title'),
        content: context.t('privacy.priv_c6_body'),
      ),
      const SizedBox(height: AppSpacing.xl),
    ]);
  }

  Widget _buildTermsTab() {
    return _tabList([
      _buildHeaderCard(
        title: context.t('privacy.terms_header_title'),
        date: context.t('privacy.terms_header_date'),
        badgeText: context.t('privacy.terms_header_badge'),
        description: context.t('privacy.terms_header_desc'),
      ),
      const SizedBox(height: AppSpacing.md),
      _buildClauseCard(
        icon: Icons.school_rounded,
        tone: AppSemanticTone.primary,
        title: context.t('privacy.terms_c1_title'),
        content: context.t('privacy.terms_c1_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.warning_amber_rounded,
        tone: AppSemanticTone.warning,
        title: context.t('privacy.terms_c2_title'),
        content: context.t('privacy.terms_c2_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.shield_rounded,
        tone: AppSemanticTone.success,
        title: context.t('privacy.terms_c3_title'),
        content: context.t('privacy.terms_c3_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.copyright_rounded,
        tone: AppSemanticTone.info,
        title: context.t('privacy.terms_c4_title'),
        content: context.t('privacy.terms_c4_body'),
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.gavel_rounded,
        tone: AppSemanticTone.primary,
        title: context.t('privacy.terms_c5_title'),
        content: context.t('privacy.terms_c5_body'),
      ),
      const SizedBox(height: AppSpacing.xl),
    ]);
  }

  Widget _buildHeaderCard({
    required String title,
    required String date,
    required String badgeText,
    required String description,
  }) {
    final c = context.colors;
    return AppCard(
      highlightColor: c.primary,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppBadge(label: badgeText, icon: Icons.verified_rounded),
          const SizedBox(height: 12),
          Text(title, style: context.text.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(date, style: context.text.bodySmall),
          const SizedBox(height: 14),
          Text(
            description,
            style: context.text.bodyMedium?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildClauseCard({
    required IconData icon,
    required AppSemanticTone tone,
    required String title,
    required String content,
  }) {
    final c = context.colors;
    final iconColor = switch (tone) {
      AppSemanticTone.primary => c.primary,
      AppSemanticTone.success => c.success,
      AppSemanticTone.warning => c.warning,
      AppSemanticTone.error => c.error,
      AppSemanticTone.info => c.info,
      AppSemanticTone.question => c.questionBadge,
      AppSemanticTone.neutral => c.textSecondary,
    };

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: context.text.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(content, style: context.text.bodyMedium),
        ],
      ),
    );
  }
}
