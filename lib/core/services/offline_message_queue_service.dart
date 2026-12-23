import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/deep_seek_model.dart';
import '../utils/error_formatter.dart';
import 'ai_tutor_history_service.dart';
import 'ai_tutor_service.dart';
import 'auth_service.dart';
import 'chat_media_service.dart';
import 'chat_sound_service.dart';
import 'direct_messages_service.dart';
import 'quota_guard.dart';
import 'social_groups_service.dart';
import 'social_offline_cache.dart';

/// Message mis en file d'attente hors-ligne (Ngenou IA, chat direct ou groupe).
///
/// Important : [createdOfflineAt] sert UNIQUEMENT à conserver l'ordre FIFO.
/// L'heure officielle du message est toujours estampillée au moment RÉEL de
/// l'envoi effectif (ex. 18h00 si envoyé lors de la reconnexion à 18h00, et
/// non 14h00).
class OfflineQueuedMessage {
  final String id;
  final String kind; // 'ai' | 'dm' | 'group'
  final String targetId; // sessionKey | otherUserId | groupId
  final String body;
  final String messageType; // text | image | document | audio | voice
  final String? localMediaPath;
  final String? mediaName;
  final String? contentType;
  final int? mediaDurationMs;
  final String? replyToId;
  final String? attachmentPayload;
  final String? modelName; // 'flash' | 'pro'
  final Map<String, String>? lessonContextMap;
  final DateTime createdOfflineAt;

  const OfflineQueuedMessage({
    required this.id,
    required this.kind,
    required this.targetId,
    required this.body,
    this.messageType = 'text',
    this.localMediaPath,
    this.mediaName,
    this.contentType,
    this.mediaDurationMs,
    this.replyToId,
    this.attachmentPayload,
    this.modelName,
    this.lessonContextMap,
    required this.createdOfflineAt,
  });

  factory OfflineQueuedMessage.fromJson(Map<String, dynamic> json) {
    Map<String, String>? ctxMap;
    final rawCtx = json['lesson_context'];
    if (rawCtx is Map) {
      ctxMap = rawCtx.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return OfflineQueuedMessage(
      id: json['id']?.toString() ?? '',
      kind: json['kind']?.toString() ?? 'dm',
      targetId: json['target_id']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      messageType: json['message_type']?.toString() ?? 'text',
      localMediaPath: json['local_media_path']?.toString(),
      mediaName: json['media_name']?.toString(),
      contentType: json['content_type']?.toString(),
      mediaDurationMs: (json['media_duration_ms'] as num?)?.toInt(),
      replyToId: json['reply_to_id']?.toString(),
      attachmentPayload: json['attachment_payload']?.toString(),
      modelName: json['model_name']?.toString(),
      lessonContextMap: ctxMap,
      createdOfflineAt:
          DateTime.tryParse(json['created_offline_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'target_id': targetId,
    'body': body,
    'message_type': messageType,
    if (localMediaPath != null) 'local_media_path': localMediaPath,
    if (mediaName != null) 'media_name': mediaName,
    if (contentType != null) 'content_type': contentType,
    if (mediaDurationMs != null) 'media_duration_ms': mediaDurationMs,
    if (replyToId != null) 'reply_to_id': replyToId,
    if (attachmentPayload != null) 'attachment_payload': attachmentPayload,
    if (modelName != null) 'model_name': modelName,
    if (lessonContextMap != null) 'lesson_context': lessonContextMap,
    'created_offline_at': createdOfflineAt.toIso8601String(),
  };
}

/// File d'attente persistante par utilisateur avec envoi garanti 1 seule fois
/// dès que la connexion redevient disponible.
class OfflineMessageQueueService extends ChangeNotifier {
  OfflineMessageQueueService._();
  static final OfflineMessageQueueService instance =
      OfflineMessageQueueService._();

  static const String _cacheFileName = 'offline_message_queue';
  static const String _attachmentPathsPrefKey = 'chat_attachment_paths_v1';

  final Random _rng = Random();
  final List<OfflineQueuedMessage> _items = [];
  final Set<String> _inFlightIds = {};
  final Set<String> _completedIds = {};

  bool _initialized = false;
  bool _flushing = false;
  bool _rerunAfterFlush = false;
  String? _loadedUserId;

  /// Incrémenté à chaque envoi réussi pour aider les vues à savoir qu'un
  /// rafraîchissement de l'historique serveur/local est utile.
  int _sentRevision = 0;
  int get sentRevision => _sentRevision;

  List<OfflineQueuedMessage> get allPending => List.unmodifiable(_items);

  bool isFlushingItem(String id) => _inFlightIds.contains(id);

  List<OfflineQueuedMessage> pendingForAi(String sessionKey) => _items
      .where((e) => e.kind == 'ai' && e.targetId == sessionKey)
      .toList(growable: false);

  List<OfflineQueuedMessage> pendingForDm(String otherUserId) => _items
      .where((e) => e.kind == 'dm' && e.targetId == otherUserId)
      .toList(growable: false);

  List<OfflineQueuedMessage> pendingForGroup(String groupId) => _items
      .where((e) => e.kind == 'group' && e.targetId == groupId)
      .toList(growable: false);

  String _nextId() =>
      'offline_${DateTime.now().microsecondsSinceEpoch}_${_rng.nextInt(999999)}';

  Future<void> init({bool flushIfOnline = true}) async {
    final uid = AuthService.currentUser?.id;
    if (_initialized && _loadedUserId == uid) {
      if (flushIfOnline && _items.isNotEmpty) {
        flushAll();
      }
      return;
    }
    await reloadForCurrentUser(flushIfOnline: flushIfOnline);
  }

  Future<void> reloadForCurrentUser({bool flushIfOnline = true}) async {
    final uid = AuthService.currentUser?.id;
    _loadedUserId = uid;
    _items.clear();
    _inFlightIds.clear();
    _completedIds.clear();
    _initialized = true;

    if (uid == null || uid.isEmpty) {
      notifyListeners();
      return;
    }

    final raw = await SocialOfflineCache.instance.readJson(
      _cacheFileName,
      userId: uid,
    );
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          final item = OfflineQueuedMessage.fromJson(
            Map<String, dynamic>.from(entry),
          );
          if (item.id.isNotEmpty && item.targetId.isNotEmpty) {
            _items.add(item);
          }
        }
      }
      _items.sort(
        (a, b) => a.createdOfflineAt.compareTo(b.createdOfflineAt),
      );
    }
    notifyListeners();

    if (flushIfOnline && _items.isNotEmpty) {
      flushAll();
    }
  }

  Future<void> _persist() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || uid.isEmpty) return;
    await SocialOfflineCache.instance.writeJson(
      _cacheFileName,
      _items.map((e) => e.toJson()).toList(),
      userId: uid,
    );
  }

  Future<OfflineQueuedMessage> enqueueAiMessage({
    required String sessionKey,
    required String body,
    String? attachmentPayload,
    String? attachmentLocalPath,
    String modelName = 'flash',
    required LessonContext lessonContext,
  }) async {
    await init(flushIfOnline: false);
    final item = OfflineQueuedMessage(
      id: _nextId(),
      kind: 'ai',
      targetId: sessionKey,
      body: body,
      localMediaPath: attachmentLocalPath,
      attachmentPayload: attachmentPayload,
      modelName: modelName,
      lessonContextMap: {
        'matiereNom': lessonContext.matiereNom,
        'notionNom': lessonContext.notionNom,
        'sectionTitre': lessonContext.sectionTitre,
        'sectionContenu': lessonContext.sectionContenu,
      },
      createdOfflineAt: DateTime.now(),
    );
    _items.add(item);
    await _persist();
    notifyListeners();
    return item;
  }

  Future<OfflineQueuedMessage> enqueueDirectMessage({
    required String otherUserId,
    required String body,
    String messageType = 'text',
    String? localMediaPath,
    String? mediaName,
    String? contentType,
    int? mediaDurationMs,
    String? replyToId,
  }) async {
    await init(flushIfOnline: false);
    final item = OfflineQueuedMessage(
      id: _nextId(),
      kind: 'dm',
      targetId: otherUserId,
      body: body,
      messageType: messageType,
      localMediaPath: localMediaPath,
      mediaName: mediaName,
      contentType: contentType,
      mediaDurationMs: mediaDurationMs,
      replyToId: replyToId,
      createdOfflineAt: DateTime.now(),
    );
    _items.add(item);
    await _persist();
    notifyListeners();
    return item;
  }

  Future<OfflineQueuedMessage> enqueueGroupMessage({
    required String groupId,
    required String body,
    String messageType = 'text',
    String? localMediaPath,
    String? mediaName,
    String? contentType,
    int? mediaDurationMs,
    String? replyToId,
  }) async {
    await init(flushIfOnline: false);
    final item = OfflineQueuedMessage(
      id: _nextId(),
      kind: 'group',
      targetId: groupId,
      body: body,
      messageType: messageType,
      localMediaPath: localMediaPath,
      mediaName: mediaName,
      contentType: contentType,
      mediaDurationMs: mediaDurationMs,
      replyToId: replyToId,
      createdOfflineAt: DateTime.now(),
    );
    _items.add(item);
    await _persist();
    notifyListeners();
    return item;
  }

  Future<void> removeQueuedMessage(String id) async {
    final removed = _items.any((e) => e.id == id);
    if (!removed) return;
    _items.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  /// Vide la file d'attente FIFO de manière strictement sérialisée.
  /// Chaque message est envoyé au maximum une seule fois et estampillé
  /// à l'heure RÉELLE d'envoi (`DateTime.now()` / `now()` PostgreSQL).
  Future<void> flushAll() async {
    if (!AuthService.isAuthenticated) return;
    await init(flushIfOnline: false);
    if (_items.isEmpty) return;

    if (_flushing) {
      _rerunAfterFlush = true;
      return;
    }

    _flushing = true;
    try {
      do {
        _rerunAfterFlush = false;
        final snapshot = List<OfflineQueuedMessage>.from(_items);

        for (final item in snapshot) {
          if (!AuthService.isAuthenticated) break;
          if (_inFlightIds.contains(item.id) ||
              _completedIds.contains(item.id)) {
            continue;
          }
          // Vérifier qu'il n'a pas été annulé entre-temps
          if (!_items.any((e) => e.id == item.id)) continue;

          _inFlightIds.add(item.id);
          notifyListeners();

          bool shouldStopOnOffline = false;
          try {
            switch (item.kind) {
              case 'ai':
                await _flushAiItem(item);
                break;
              case 'dm':
                await _flushDmItem(item);
                break;
              case 'group':
                await _flushGroupItem(item);
                break;
            }
          } catch (e) {
            if (isNetworkError(e)) {
              shouldStopOnOffline = true;
              debugPrint(
                'OfflineMessageQueue: réseau indisponible, arrêt temporaire de flushAll ($e)',
              );
            } else {
              // Erreur définitive (ex. quota, permission, fichier manquant) :
              // retirer de la file pour ne pas bloquer les autres messages.
              debugPrint(
                'OfflineMessageQueue: retrait de ${item.id} suite à erreur définitive: $e',
              );
              _items.removeWhere((x) => x.id == item.id);
              _completedIds.add(item.id);
              await _persist();
            }
          } finally {
            _inFlightIds.remove(item.id);
            notifyListeners();
          }

          if (shouldStopOnOffline) break;
        }
      } while (_rerunAfterFlush && _items.isNotEmpty);
    } finally {
      _flushing = false;
    }
  }

  Future<void> _flushAiItem(OfflineQueuedMessage item) async {
    final sentAt = DateTime.now(); // Heure RÉELLE d'envoi (ex. 18h00)
    final model = item.modelName == DeepSeekModel.pro.name
        ? DeepSeekModel.pro
        : DeepSeekModel.flash;
    final ctxMap = item.lessonContextMap;
    final lessonCtx = LessonContext(
      matiereNom: ctxMap?['matiereNom'] ?? 'Ngenou',
      notionNom: ctxMap?['notionNom'] ?? 'Général',
      sectionTitre: ctxMap?['sectionTitre'] ?? 'Assistant Global Ngenou',
      sectionContenu: ctxMap?['sectionContenu'] ?? '',
    );

    if (item.localMediaPath != null && item.localMediaPath!.isNotEmpty) {
      await _bindAttachmentPathToTimestamp(sentAt, item.localMediaPath!);
    }

    final history = await AiTutorHistoryService.loadHistory(item.targetId);
    final userMsg = TutorMessage(
      role: 'user',
      content: item.body,
      timestamp: sentAt,
      attachmentPayload: item.attachmentPayload,
    );

    try {
      final response = await AiTutorService.ask(
        context: lessonCtx,
        history: [...history, userMsg],
        model: model,
      );

      final replyAt = DateTime.now();
      final assistantMsg = TutorMessage(
        role: 'assistant',
        content: response.content,
        timestamp: replyAt.isBefore(sentAt)
            ? sentAt.add(const Duration(milliseconds: 50))
            : replyAt,
      );

      await AiTutorHistoryService.saveHistory(
        item.targetId,
        [...history, userMsg, assistantMsg],
      );

      _items.removeWhere((x) => x.id == item.id);
      _completedIds.add(item.id);
      _sentRevision++;
      await _persist();
    } on QuotaExceededException catch (e) {
      // Sauvegarder la notice quota à l'heure réelle et retirer de la file
      final replyAt = DateTime.now();
      final quotaNotice = TutorMessage(
        role: 'assistant',
        content: e.message,
        timestamp: replyAt,
      );
      await AiTutorHistoryService.saveHistory(
        item.targetId,
        [...history, quotaNotice],
      );
      _items.removeWhere((x) => x.id == item.id);
      _completedIds.add(item.id);
      _sentRevision++;
      await _persist();
    }
  }

  Future<void> _flushDmItem(OfflineQueuedMessage item) async {
    String? uploadedUrl;
    if (item.localMediaPath != null && item.localMediaPath!.isNotEmpty) {
      if (kIsWeb) {
        throw Exception('Local media file unavailable on web.');
      }
      final file = File(item.localMediaPath!);
      if (!await file.exists()) {
        throw Exception('Offline media file missing: ${item.localMediaPath}');
      }
      final bytes = await file.readAsBytes();
      uploadedUrl = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: item.mediaName ?? 'media.bin',
        folder: 'dm',
        contentType: item.contentType,
      );
    }

    // PostgreSQL attribue `created_at = now()` : heure RÉELLE d'envoi (ex. 18h00)
    await DirectMessagesService.sendMessage(
      recipientId: item.targetId,
      body: item.body,
      messageType: item.messageType,
      mediaUrl: uploadedUrl,
      mediaName: item.mediaName,
      mediaDurationMs: item.mediaDurationMs,
      replyToId: item.replyToId,
    );

    _items.removeWhere((x) => x.id == item.id);
    _completedIds.add(item.id);
    _sentRevision++;
    await _persist();

    try {
      await DirectMessagesService.fetchConversation(item.targetId);
    } catch (_) {}

    if (ChatSoundService.instance.activeConversationKey ==
        'dm_${item.targetId}') {
      ChatSoundService.instance.playSent();
    }
  }

  Future<void> _flushGroupItem(OfflineQueuedMessage item) async {
    String? uploadedUrl;
    if (item.localMediaPath != null && item.localMediaPath!.isNotEmpty) {
      if (kIsWeb) {
        throw Exception('Local media file unavailable on web.');
      }
      final file = File(item.localMediaPath!);
      if (!await file.exists()) {
        throw Exception('Offline media file missing: ${item.localMediaPath}');
      }
      final bytes = await file.readAsBytes();
      uploadedUrl = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: item.mediaName ?? 'media.bin',
        folder: 'groups/${item.targetId}',
        contentType: item.contentType,
      );
    }

    // PostgreSQL attribue `created_at = now()` : heure RÉELLE d'envoi (ex. 18h00)
    await SocialGroupsService.sendGroupMessage(
      groupId: item.targetId,
      body: item.body,
      messageType: item.messageType,
      mediaUrl: uploadedUrl,
      mediaName: item.mediaName,
      mediaDurationMs: item.mediaDurationMs,
      replyToId: item.replyToId,
    );

    _items.removeWhere((x) => x.id == item.id);
    _completedIds.add(item.id);
    _sentRevision++;
    await _persist();

    try {
      await SocialGroupsService.fetchGroupMessages(item.targetId);
    } catch (_) {}

    if (ChatSoundService.instance.activeConversationKey ==
        'group_${item.targetId}') {
      ChatSoundService.instance.playSent();
    }
  }

  Future<void> _bindAttachmentPathToTimestamp(
    DateTime sentAt,
    String localPath,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_attachmentPathsPrefKey);
      Map<String, dynamic> decoded = {};
      if (raw != null && raw.isNotEmpty) {
        decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      }
      decoded[sentAt.millisecondsSinceEpoch.toString()] = localPath;
      await prefs.setString(_attachmentPathsPrefKey, jsonEncode(decoded));
    } catch (_) {}
  }
}
