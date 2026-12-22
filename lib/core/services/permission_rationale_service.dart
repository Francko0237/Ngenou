import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/design_system.dart';
import '../localization/app_l10n.dart';

enum AppPermissionKind { microphone, camera, files }

/// Affiche une explication claire et contextuelle avant de déclencher une
/// demande d'autorisation mobile (micro, appareil photo, fichiers/photos).
///
/// La boîte n'est montrée qu'une seule fois par type de permission tant que
/// l'utilisateur n'a pas cliqué sur « Continuer ».
class PermissionRationaleService {
  PermissionRationaleService._();

  static const String _prefPrefix = 'ngenou_perm_rationale_accepted_';

  static Future<bool> confirmIfNeeded(
    BuildContext context,
    AppPermissionKind kind,
  ) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return true;
    }

    final prefs = await SharedPreferences.getInstance();
    final key = '$_prefPrefix${kind.name}';
    if (prefs.getBool(key) == true) {
      return true;
    }

    if (!context.mounted) return false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final c = ctx.colors;
        final (icon, titleKey, bodyKey, accent) = switch (kind) {
          AppPermissionKind.microphone => (
            Icons.mic_rounded,
            'permissions.mic_title',
            'permissions.mic_body',
            c.primary,
          ),
          AppPermissionKind.camera => (
            Icons.photo_camera_rounded,
            'permissions.camera_title',
            'permissions.camera_body',
            c.info,
          ),
          AppPermissionKind.files => (
            Icons.folder_open_rounded,
            'permissions.files_title',
            'permissions.files_body',
            c.warning,
          ),
        };

        return AlertDialog(
          backgroundColor: c.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            side: BorderSide(color: c.border),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 28, color: accent),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  ctx.tRead(titleKey),
                  textAlign: TextAlign.center,
                  style: ctx.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  ctx.tRead(bodyKey),
                  textAlign: TextAlign.center,
                  style: ctx.text.bodyMedium?.copyWith(
                    color: c.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tRead('permissions.later_btn')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tRead('permissions.continue_btn')),
            ),
          ],
        );
      },
    );

    if (accepted == true) {
      await prefs.setBool(key, true);
      return true;
    }
    return false;
  }
}
