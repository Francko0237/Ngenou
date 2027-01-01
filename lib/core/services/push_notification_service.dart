import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'schedule_notification_service.dart';

/// Handler FCM appelé par Android même quand l'application est fermée ou tuée.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}

  final data = message.data;
  final type = data['type']?.toString() ?? '';
  if (type == 'call_invite') {
    try {
      await ScheduleNotificationService.init();
      await ScheduleNotificationService.showTypedNotification(
        type: 'call_invite',
        title: data['title']?.toString() ?? 'Ngenou',
        body: data['body']?.toString() ?? 'Appel entrant…',
        dedupeKey: 'fcm_call_${data['room_id'] ?? message.messageId}',
        payload: jsonEncode({
          '__kind': 'call',
          'room_id': data['room_id']?.toString() ?? '',
        }),
      );
    } catch (_) {}
  }
}

/// Service de notifications Push Firebase Cloud Messaging (Android uniquement).
///
/// Permet de recevoir messages, appels, commentaires, réactions, demandes d'amis
/// et mises à jour **même lorsque l'application est fermée ou l'écran verrouillé**.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  bool _initialized = false;
  String? _currentToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  bool get _isSupported => !kIsWeb && Platform.isAndroid;

  Future<void> init() async {
    if (_initialized || !_isSupported) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        _currentToken = newToken;
        unawaited(_upsertToken(newToken));
      });

      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final cb = ScheduleNotificationService.onSocialNotificationTap;
        if (cb != null && message.data.isNotEmpty) {
          cb(Map<String, dynamic>.from(message.data));
        }
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null && initialMsg.data.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 900), () {
          ScheduleNotificationService.onSocialNotificationTap?.call(
            Map<String, dynamic>.from(initialMsg.data),
          );
        });
      }

      _initialized = true;
      if (AuthService.isAuthenticated) {
        await syncTokenForCurrentUser();
      }
    } catch (e) {
      debugPrint('PushNotificationService.init error (non-fatal): $e');
    }
  }

  Future<void> syncTokenForCurrentUser() async {
    if (!_isSupported || !AuthService.isAuthenticated) return;
    try {
      if (!_initialized) {
        await init();
        return;
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _currentToken = token;
        await _upsertToken(token);
      }
    } catch (e) {
      debugPrint('PushNotificationService.syncToken error: $e');
    }
  }

  Future<void> _upsertToken(String token) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || uid.isEmpty || token.isEmpty) return;
    try {
      await Supabase.instance.client.from('device_tokens').upsert({
        'token': token,
        'user_id': uid,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('PushNotificationService.upsertToken error: $e');
    }
  }

  Future<void> removeCurrentTokenOnSignOut() async {
    if (!_isSupported) return;
    final token = _currentToken;
    if (token == null || token.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('device_tokens')
          .delete()
          .eq('token', token);
    } catch (_) {}
    _currentToken = null;
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _openedSub?.cancel();
  }
}
