import '../database/database_helper.dart';
import 'ai_tutor_service.dart';
import 'sync_service.dart';

/// Service de persistance pour stocker et charger l'historique des discussions avec Ngenou via SQLite.
class AiTutorHistoryService {
  static Future<void> _saveLock = Future.value();

  static String _signatureOf(String role, String content, DateTime timestamp) {
    final epochSec = timestamp.toUtc().millisecondsSinceEpoch ~/ 1000;
    return '${role}_${content.trim()}_$epochSec';
  }

  /// Sauvegarde les messages d'une discussion de façon incrémentale et sérialisée.
  /// Seuls les NOUVEAUX messages non encore présents en base sont insérés.
  /// Les timestamps sont normalisés en UTC pour éviter tout doublon à la sync.
  static Future<void> saveHistory(
    String key,
    List<TutorMessage> messages,
  ) {
    final snapshot = List<TutorMessage>.from(messages);
    final next = _saveLock
        .catchError((_) {})
        .then((_) => _saveHistoryInternal(key, snapshot));
    _saveLock = next;
    return next;
  }

  static Future<void> _saveHistoryInternal(
    String key,
    List<TutorMessage> messages,
  ) async {
    final db = DatabaseHelper.instance;
    final localDb = await db.database;

    // Récupérer les messages existants non supprimés pour cette session
    final existingRows = await localDb.query(
      'tchat_ia_messages',
      where: 'session_key = ? AND is_deleted = 0',
      whereArgs: [key],
      orderBy: 'id ASC',
    );

    final existingSet = <String>{};
    for (final row in existingRows) {
      final role = (row['role'] ?? '').toString();
      final content = (row['content'] ?? '').toString();
      final ts = DateTime.tryParse((row['timestamp'] ?? '').toString());
      if (ts != null) {
        existingSet.add(_signatureOf(role, content, ts));
      } else {
        existingSet.add('${role}_${content.trim()}_${row['timestamp']}');
      }
    }

    bool hasNew = false;
    for (final m in messages) {
      final sig = _signatureOf(m.role, m.content, m.timestamp);
      if (!existingSet.contains(sig)) {
        await db.insertTchatMessage(
          sessionKey: key,
          role: m.role,
          content: m.content,
          timestamp: m.timestamp.toUtc().toIso8601String(),
        );
        existingSet.add(sig);
        hasNew = true;
      }
    }

    // Sync immédiate de la table chat uniquement s'il y a de nouveaux messages
    if (hasNew) {
      _triggerChatSync(key);
    }
  }

  /// Déclenche une sync de `tchat_ia_messages` en arrière-plan sans bloquer l'UI.
  static void _triggerChatSync(String key) {
    SyncService.instance.syncChatMessages();
  }

  /// Charge l'historique de messages pour une clé donnée avec dédoublonnage strict.
  static Future<List<TutorMessage>> loadHistory(String key) async {
    final db = DatabaseHelper.instance;
    final rows = await db.getTchatMessagesBySession(key);

    final List<TutorMessage> list = [];
    final Set<String> seen = {};

    for (final item in rows) {
      final role = (item['role'] ?? 'user').toString();
      final content = (item['content'] ?? '').toString();
      final tsStr =
          item['timestamp']?.toString() ?? DateTime.now().toUtc().toIso8601String();
      final parsedTs = (DateTime.tryParse(tsStr) ?? DateTime.now()).toLocal();

      final sig = _signatureOf(role, content, parsedTs);
      if (!seen.add(sig)) continue;

      list.add(TutorMessage(
        role: role,
        content: content,
        timestamp: parsedTs,
      ));
    }

    list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return list;
  }

  /// Récupère toutes les conversations sauvegardées pour les lister sur l'écran d'accueil.
  static Future<Map<String, List<TutorMessage>>> getAllHistories() async {
    final db = DatabaseHelper.instance;
    final allRows = await db.getAllTchatHistories();

    final Map<String, List<TutorMessage>> allHistories = {};
    allRows.forEach((sessionKey, rows) {
      final List<TutorMessage> list = [];
      final Set<String> seen = {};

      for (final item in rows) {
        final role = (item['role'] ?? 'user').toString();
        final content = (item['content'] ?? '').toString();
        final tsStr =
            item['timestamp']?.toString() ?? DateTime.now().toUtc().toIso8601String();
        final parsedTs = (DateTime.tryParse(tsStr) ?? DateTime.now()).toLocal();

        final sig = _signatureOf(role, content, parsedTs);
        if (!seen.add(sig)) continue;

        list.add(TutorMessage(
          role: role,
          content: content,
          timestamp: parsedTs,
        ));
      }
      list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      allHistories[sessionKey] = list;
    });
    return allHistories;
  }

  /// Supprime une conversation (soft delete pour la synchronisation).
  static Future<void> deleteHistory(String key) async {
    final db = DatabaseHelper.instance;
    await db.deleteTchatHistory(key);
    _triggerChatSync(key);
  }
}
