import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'auth_service.dart';

/// Cache disque JSON par utilisateur pour le mode hors-ligne des écrans sociaux
/// (amis, conversations directes, messages, groupes/projets, invitations).
class SocialOfflineCache {
  SocialOfflineCache._();
  static final SocialOfflineCache instance = SocialOfflineCache._();

  static const int maxCachedMessages = 100;

  String _sanitize(String raw) => raw.replaceAll(RegExp(r'[^\w\-]'), '_');

  Future<Directory?> _userDir({String? userId}) async {
    if (kIsWeb) return null;
    final uid = userId ?? AuthService.currentUser?.id;
    if (uid == null || uid.isEmpty) return null;
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(
        '${support.path}${Platform.pathSeparator}social_cache${Platform.pathSeparator}${_sanitize(uid)}',
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> readJson(String name, {String? userId}) async {
    final dir = await _userDir(userId: userId);
    if (dir == null) return null;
    try {
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_sanitize(name)}.json',
      );
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeJson(String name, Object data, {String? userId}) async {
    final dir = await _userDir(userId: userId);
    if (dir == null) return;
    try {
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_sanitize(name)}.json',
      );
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
  }

  Future<void> clearForUser(String uid) async {
    if (kIsWeb || uid.isEmpty) return;
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(
        '${support.path}${Platform.pathSeparator}social_cache${Platform.pathSeparator}${_sanitize(uid)}',
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  static String dmMessagesKey(String otherUserId) => 'dm_messages_$otherUserId';
  static String groupMessagesKey(String groupId) => 'group_messages_$groupId';
  static String groupPostsKey(String groupId) => 'group_posts_$groupId';
  static String groupMembersKey(String groupId) => 'group_members_$groupId';
  static String groupTasksKey(String groupId) => 'group_tasks_$groupId';
  static String groupResourcesKey(String groupId) => 'group_resources_$groupId';
  static String groupJoinRequestsKey(String groupId) =>
      'group_join_requests_$groupId';
  static String groupAuditLogsKey(String groupId) =>
      'group_audit_logs_$groupId';
  static String publicProfileKey(String userId) => 'public_profile_$userId';
  static String authorPostsKey(String authorId) => 'author_posts_$authorId';
  static String teacherCoursesKey(String teacherId) =>
      'teacher_courses_$teacherId';
}
