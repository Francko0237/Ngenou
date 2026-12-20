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

  static const String publicPolicyUrl = 'https://ngenou.app/privacy';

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
        title: 'Politique de Confidentialité de Ngenou',
        date: 'Dernière mise à jour : 28 octobre 2026',
        badgeText: 'Conforme RGPD & Exigences Stores (Google)',
        description:
            'Chez Ngenou, nous accordons une importance primordiale au respect de votre vie privée et de vos données d\'apprentissage. La présente Politique explique de manière transparente quelles données nous collectons, comment nous les protégeons et comment vous pouvez exercer vos droits (y compris la suppression totale et immédiate de votre compte).',
      ),
      const SizedBox(height: AppSpacing.md),
      _buildClauseCard(
        icon: Icons.business_center_rounded,
        tone: AppSemanticTone.info,
        title: '1. Éditeur et Responsable de traitement',
        content:
            'L\'application mobile Ngenou est développée et éditée par :\n\n'
            '• Développeur / Responsable : Yamga Mokube Franck Daniel\n'
            '• Contact Support & DPO : ngenou.support@gmail.com\n'
            '• Site officiel : https://ngenou.vercel.app/\n\n'
            'Ngenou respecte les réglementations applicables en matière de protection des données personnelles (Règlement Général sur la Protection des Données - RGPD UE 2016/679 et directives de l\'App Store d\'Apple et Google Play).',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.storage_rounded,
        tone: AppSemanticTone.success,
        title: '2. Données collectées et finalités',
        content:
            'Nous collectons uniquement les informations strictement nécessaires au bon fonctionnement de votre tuteur éducatif :\n\n'
            '• Données de compte : pseudonyme/nom affiché, numéro de téléphone (utilisé sous forme d\'identifiant interne sécurisé), adresse email (si connexion via email ou Google OAuth), rôle (élève, enseignant) et niveau scolaire (primaire, secondaire, supérieur).\n'
            '• Données d\'apprentissage : cours personnalisés créés ou importés, quiz et scores de défis quotidiens, tâches de révision planifiées, historique des projets et codes algorithmiques sauvegardés.\n'
            '• Interactions avec le tuteur IA : questions posées et réponses pédagogiques générées. Ces échanges permettent la continuité pédagogique au fil de vos révisions.\n'
            '• Données techniques & autorisations matérielles :\n'
            '   - Microphone (Speech-to-Text) : uniquement activé lorsque vous appuyez explicitement sur le bouton vocal pour dicter votre question à l\'IA. Aucun enregistrement n\'est conservé après transcription.\n'
            '   - Synthèse vocale & Haut-parleurs (TTS) : pour la lecture audio des explications de cours et le déclenchement des alarmes d\'étude.\n'
            '   - Stockage local (SQLite) : pour garantir un fonctionnement hors-ligne à 100% sans connexion Internet.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.psychology_rounded,
        tone: AppSemanticTone.primary,
        title: '3. Traitement des données par Intelligence Artificielle',
        content:
            'Les prompts et questions d\'apprentissage que vous soumettez au tuteur IA sont transmis de manière chiffrée (HTTPS/TLS) aux modèles de langage (DeepSeek / Gemini API) via notre passerelle sécurisée.\n\n'
            '• Aucune donnée personnelle d\'identification (votre nom complet ou email) n\'est envoyée aux modèles tiers.\n'
            '• Vos questions et vos cours ne sont PAS utilisés pour entraîner des modèles publics.\n'
            '• Vous pouvez effacer l\'historique de vos conversations avec l\'IA à tout moment depuis les options de discussion ou les paramètres.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.cloud_sync_rounded,
        tone: AppSemanticTone.warning,
        title: '4. Hébergement et Synchronisation Cloud',
        content:
            'Ngenou utilise une architecture "Offline-First" avec synchronisation conditionnelle :\n\n'
            '• En mode déconnecté : toutes vos données sont stockées localement et chiffrées sur votre appareil via SQLite.\n'
            '• En mode connecté : les données sont sauvegardées sur notre infrastructure Supabase hébergée sur des serveurs sécurisés bénéficiant des certifications SOC 2 et ISO 27001.\n'
            '• Isolation absolue : grâce aux politiques de sécurité Row Level Security (RLS) au niveau de la base de données, chaque utilisateur ne peut accéder qu\'à ses propres données.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.delete_forever_rounded,
        tone: AppSemanticTone.error,
        title: '5. Suppression définitive du compte et des données',
        content:
            'Conformément aux exigences strictes de l\'Apple App Store (Directive 5.1.1(v)) et de Google Play Store :\n\n'
            '• Tout utilisateur peut initier la suppression immédiate et définitive de son compte directement depuis l\'application (Paramètres > Supprimer mon compte).\n'
            '• Cette action purge instantanément l\'ensemble de vos données de la base locale et supprime vos enregistrements de nos serveurs distants (historiques de tchat, scores, cours personnalisés, progression, alertes).\n'
            '• Cette opération est irréversible.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.verified_user_rounded,
        tone: AppSemanticTone.info,
        title: '6. Vos droits (RGPD)',
        content:
            'Vous disposez des droits d\'accès, de rectification, de portabilité et de suppression de vos données personnelles.\n\n'
            'Pour toute question ou demande concernant vos données personnelles, écrivez-nous directement à : support@ngenou.app.',
      ),
      const SizedBox(height: AppSpacing.xl),
    ]);
  }

  Widget _buildTermsTab() {
    return _tabList([
      _buildHeaderCard(
        title: "Conditions Générales d'Utilisation (CGU)",
        date: 'Applicable au : 28 octobre 2026',
        badgeText: 'Contrat d\'utilisation de l\'application Ngenou',
        description:
            'En installant et en utilisant l\'application mobile Ngenou, vous acceptez sans réserve les présentes Conditions Générales d\'Utilisation.',
      ),
      const SizedBox(height: AppSpacing.md),
      _buildClauseCard(
        icon: Icons.school_rounded,
        tone: AppSemanticTone.primary,
        title: '1. Objet du service',
        content:
            'Ngenou est une application d\'apprentissage intelligent conçue pour accompagner les élèves et étudiants dans leurs révisions scolaires et universitaires.\n\n'
            'Elle met à disposition un tuteur d\'intelligence artificielle, des résumés de cours, des défis quotidiens, un simulateur algorithmique et un planificateur d\'emploi du temps.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.warning_amber_rounded,
        tone: AppSemanticTone.warning,
        title: '2. Responsabilité pédagogique & Décharge IA',
        content:
            '• Les réponses et explications fournies par le tuteur IA constituent un outil d\'assistance pédagogique d\'appoint.\n'
            '• Bien que notre technologie vise la plus haute exactitude mathématique et méthodologique, l\'utilisateur est encouragé à croiser les réponses avec ses manuels scolaires et les enseignements de ses professeurs officiels.\n'
            '• L\'éditeur ne pourra être tenu responsable des éventuelles erreurs factuelles générées par les modèles d\'IA.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.shield_rounded,
        tone: AppSemanticTone.success,
        title: '3. Utilisation acceptable',
        content:
            'L\'utilisateur s\'engage à :\n\n'
            '• Ne pas soumettre de contenu illégal, injurieux ou inapproprié au tuteur d\'IA.\n'
            '• Ne pas tenter de contourner les mécanismes de sécurité, quotas d\'API ou de surcharger les serveurs de synchronisation.\n'
            '• Conserver la confidentialité de ses identifiants de connexion.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.copyright_rounded,
        tone: AppSemanticTone.info,
        title: '4. Propriété intellectuelle',
        content:
            'Tous les éléments graphiques, marques, logos, algorithmes et architectures applicatives de Ngenou demeurent la propriété exclusive de Yamga Mokube Franck Daniel.\n\n'
            'Les notes, exercices et synthèses générés par l\'utilisateur lui appartiennent de plein droit.',
      ),
      const SizedBox(height: 14),
      _buildClauseCard(
        icon: Icons.gavel_rounded,
        tone: AppSemanticTone.primary,
        title: '5. Loi applicable et juridiction',
        content:
            'Les présentes CGU sont régies par les lois applicables au territoire de publication et aux règlements internationaux de protection des consommateurs. Tout litige relatif à leur interprétation relèvera des tribunaux compétents.',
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
