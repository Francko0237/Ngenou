import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../services/ai_app_tools_registry.dart';
import 'ai_markdown_text.dart';
import 'ai_schedule_proposal_card.dart';
import 'tts_button.dart';

/// Présentation éditoriale moderne et aérée des réponses de Ngenou IA.
/// Sans cadre lourd : en-tête raffiné, guide vertical discret en dégradé
/// et barre d'actions en pilules (TTS, Copier avec confirmation, Réessayer).
class AiResponseView extends StatelessWidget {
  final String msgId;
  final String content;
  final String badgeLabel;
  final String timeLabel;
  final VoidCallback? onRegenerate;
  final List<AiScheduleProposal> scheduleProposals;
  final EdgeInsetsGeometry padding;

  const AiResponseView({
    super.key,
    required this.msgId,
    required this.content,
    required this.badgeLabel,
    required this.timeLabel,
    this.onRegenerate,
    this.scheduleProposals = const [],
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 8),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête minimaliste avec halo subtil autour de l'avatar
          Row(
            children: [
              _NgenouAssistantAvatar(primary: c.primary, isDark: isDark),
              const SizedBox(width: 10),
              Text(
                'Ngenou',
                style: context.text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: c.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: c.primaryContainer.withValues(alpha: isDark ? 0.65 : 0.9),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  badgeLabel,
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isDark ? c.textPrimary : c.primary,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                timeLabel,
                style: context.text.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: c.textDisabled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Corps de réponse guidé par une fine ligne verticale en dégradé
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 2,
                  margin: const EdgeInsets.only(left: 13, right: 14, top: 2, bottom: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        c.primary.withValues(alpha: isDark ? 0.45 : 0.35),
                        c.primary.withValues(alpha: 0.04),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AiMarkdownText(
                        text: content,
                        selectable: true,
                        style: context.text.bodyMedium?.copyWith(
                          color: c.textPrimary,
                          fontSize: 15,
                          height: 1.60,
                        ),
                      ),
                      if (scheduleProposals.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        for (final proposal in scheduleProposals)
                          AiScheduleProposalCard(proposal: proposal),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: c.subtleSurface.withValues(
                                alpha: isDark ? 0.65 : 0.85,
                              ),
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                              border: Border.all(color: c.divider),
                            ),
                            child: TtsButton(
                              msgId: msgId,
                              text: content,
                              isDark: isDark,
                            ),
                          ),
                          _AiCopyPill(content: content),
                          if (onRegenerate != null)
                            _AiActionPill(
                              icon: Icons.refresh_rounded,
                              label: context.t('common.retry'),
                              onTap: onRegenerate!,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          Divider(height: 1, color: c.divider.withValues(alpha: 0.6)),
        ],
      ),
    );
  }
}

/// État d'attente assorti à [AiResponseView], aéré et sans cadre lourd.
class AiThinkingView extends StatelessWidget {
  final String label;
  final Widget trailing;
  final EdgeInsetsGeometry padding;

  const AiThinkingView({
    super.key,
    required this.label,
    required this.trailing,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: padding,
      child: Row(
        children: [
          _NgenouAssistantAvatar(primary: c.primary, isDark: isDark),
          const SizedBox(width: 10),
          Text(
            'Ngenou',
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: c.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
  }
}

class _NgenouAssistantAvatar extends StatelessWidget {
  final Color primary;
  final bool isDark;

  const _NgenouAssistantAvatar({
    required this.primary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.cardSurface,
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: isDark ? 0.28 : 0.16),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      padding: const EdgeInsets.all(2),
      child: ClipOval(
        child: Image.asset(
          'assets/images/launcher_icon.png',
          cacheWidth: 64,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class _AiCopyPill extends StatefulWidget {
  final String content;

  const _AiCopyPill({required this.content});

  @override
  State<_AiCopyPill> createState() => _AiCopyPillState();
}

class _AiCopyPillState extends State<_AiCopyPill> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.content));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = c.success;

    return Material(
      color: _copied
          ? activeColor.withValues(alpha: isDark ? 0.16 : 0.12)
          : c.subtleSurface.withValues(alpha: isDark ? 0.65 : 0.85),
      shape: StadiumBorder(
        side: BorderSide(
          color: _copied ? activeColor.withValues(alpha: 0.35) : c.divider,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _copy,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Row(
              key: ValueKey(_copied),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                  size: 14,
                  color: _copied ? activeColor : c.textSecondary,
                ),
                const SizedBox(width: 5),
                Text(
                  _copied
                      ? context.t('common.copied')
                      : context.t('common.copy'),
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _copied ? activeColor : c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AiActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _AiActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: c.subtleSurface.withValues(alpha: isDark ? 0.65 : 0.85),
      shape: StadiumBorder(side: BorderSide(color: c.divider)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: c.textSecondary),
              const SizedBox(width: 5),
              Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
