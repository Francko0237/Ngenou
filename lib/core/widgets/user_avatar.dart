import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Avatar utilisateur réutilisable sans double contour :
/// image circulaire pleine (ClipOval + BoxFit.cover) ou initiale centrée
/// sur un fond coloré harmonieux dérivé du nom.
///
/// Pendant le chargement de l'image réseau ou en cas d'erreur, l'initiale
/// colorée s'affiche immédiatement (jamais de cercle blanc/vide).
///
/// Accepte une URL réseau (`avatarUrl`) ou des octets locaux (`imageBytes`,
/// utile pour un aperçu avant upload).
class UserAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final Uint8List? imageBytes;
  final double radius;

  const UserAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.imageBytes,
    this.radius = 22,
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

  Color _colorForName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return _palette.first;
    int hash = 0;
    for (final code in trimmed.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return _palette[hash % _palette.length];
  }

  String _initial(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _colorForName(name);
    final hasUrl = avatarUrl != null && avatarUrl!.trim().isNotEmpty;
    final size = radius * 2;

    Widget fallback() => _InitialFallback(
      initial: _initial(name),
      bgColor: bgColor,
      radius: radius,
    );

    final Widget content;
    if (imageBytes != null) {
      content = Image.memory(
        imageBytes!,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    } else if (hasUrl) {
      content = Image.network(
        avatarUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return fallback();
        },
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
