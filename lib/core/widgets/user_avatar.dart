import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import '../services/avatar_cache_service.dart';

/// Avatar utilisateur réutilisable avec cache local mémoire + disque :
/// - Affiche immédiatement l'image depuis le cache mémoire/disque si disponible.
/// - Pendant le chargement, hors ligne ou en cas d'échec, affiche la 1re lettre
///   du nom en majuscule sur un fond coloré harmonieux (jamais de vide blanc).
/// - Se met automatiquement à jour dès que [AvatarCacheService] télécharge
///   l'image (y compris après retour de la connexion).
class UserAvatar extends StatefulWidget {
  final String name;
  final String? avatarUrl;
  final Uint8List? imageBytes;
  final double radius;

  /// Si `false`, la miniature reste uniquement en mémoire de session (évite de
  /// remplir le disque avec les avatars de tout un grand groupe).
  final bool persistToDisk;

  const UserAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.imageBytes,
    this.radius = 22,
    this.persistToDisk = true,
  });

  static const List<Color> _palette = [
    Color(0xFF4A90D9), // Bleu
    Color(0xFF6C63FF), // Violet
    Color(0xFF059669), // Émeraude
    Color(0xFF0891B2), // Cyan pétrole
    Color(0xFF4F46E5), // Indigo
    Color(0xFFDB2777), // Framboise
    Color(0xFF2563EB), // Bleu roi
    Color(0xFF7C3AED), // Améthyste
  ];

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  Uint8List? _cachedBytes;
  String? _activeUrl;

  @override
  void initState() {
    super.initState();
    AvatarCacheService.instance.addListener(_onCacheUpdated);
    _syncUrl();
  }

  @override
  void didUpdateWidget(covariant UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl) {
      _syncUrl();
    }
  }

  @override
  void dispose() {
    AvatarCacheService.instance.removeListener(_onCacheUpdated);
    super.dispose();
  }

  void _syncUrl() {
    final url = widget.avatarUrl?.trim();
    _activeUrl = (url != null && url.isNotEmpty) ? url : null;
    if (_activeUrl == null || widget.imageBytes != null) {
      _cachedBytes = null;
      return;
    }

    final memHit = AvatarCacheService.instance.getCachedSync(_activeUrl);
    _cachedBytes = memHit;
    if (memHit == null) {
      AvatarCacheService.instance.getOrFetch(
        _activeUrl!,
        persistToDisk: widget.persistToDisk,
      );
    }
  }

  void _onCacheUpdated() {
    if (!mounted || _activeUrl == null || widget.imageBytes != null) return;
    final bytes = AvatarCacheService.instance.getCachedSync(_activeUrl);
    if (bytes != null && !identical(bytes, _cachedBytes)) {
      setState(() => _cachedBytes = bytes);
    }
  }

  Color _colorForName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return UserAvatar._palette.first;
    int hash = 0;
    for (final code in trimmed.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return UserAvatar._palette[hash % UserAvatar._palette.length];
  }

  String _initial(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _colorForName(widget.name);
    final size = widget.radius * 2;

    Widget fallback() => _InitialFallback(
      initial: _initial(widget.name),
      bgColor: bgColor,
      radius: widget.radius,
    );

    final bytes = widget.imageBytes ?? _cachedBytes;
    final Widget content;
    if (bytes != null && bytes.isNotEmpty) {
      content = Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallback(),
      );
    } else {
      content = fallback();
    }

    return ClipOval(
      child: SizedBox(width: size, height: size, child: content),
    );
  }
}

class _InitialFallback extends StatelessWidget {
  final String initial;
  final Color bgColor;
  final double radius;

  const _InitialFallback({
    required this.initial,
    required this.bgColor,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: bgColor,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.82,
            height: 1,
          ),
        ),
      ),
    );
  }
}
