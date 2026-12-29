import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import '../models/social_group.dart';
import '../utils/image_compression_helper.dart';
import 'auth_service.dart';
import 'avatar_cache_service.dart';
import 'chat_media_service.dart';
import 'cloudflare_r2_media_service.dart';
import 'media_offline_cache_service.dart';
import 'smart_cache.dart';
import 'social_friends_service.dart';
import 'social_offline_cache.dart';
import 'social_profile_service.dart';

class SocialGroupsService {
  static final SupabaseClient _client = Supabase.instance.client;

  static Future<String> uploadGroupLogo({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_logo'));

    final compressed = await ImageCompressionHelper.compressImageBytes(
      bytes,
      maxDimension: 512,
      maxBytes: 250 * 1024,
    );
    final finalBytes = compressed.bytes;
    if (finalBytes.lengthInBytes > 2 * 1024 * 1024) {
      throw Exception(AppL10n.tr('services.err_logo_too_large'));
    }

    final ext = ImageCompressionHelper.detectExtension(finalBytes);
    final safeExt = switch (ext) {
      'png' => 'png',
      'webp' => 'webp',
      _ => 'jpg',
    };
    final contentType = switch (safeExt) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path = '$uid/logo_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    await _client.storage.from('group-logos').uploadBinary(
          path,
          finalBytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return _client.storage.from('group-logos').getPublicUrl(path);
  }

  /// Crée un groupe et définit le créateur comme Chef (`owner`).
  static Future<String> createGroup({
    required String name,
    required String description,
    required GroupCategory category,
    required GroupVisibility visibility,
    required GroupJoinPolicy joinPolicy,
    String rules = '',
    String iconKey = 'groups',
    String? coverUrl,
  }) async {
    final res = await _client.rpc(
      'create_group_with_owner',
      params: {
        'p_name': name.trim(),
        'p_description': description.trim(),
        'p_category': category.value,
        'p_visibility': visibility.value,
        'p_join_policy': joinPolicy.value,
        'p_rules': rules.trim(),
        'p_icon_key': iconKey,
      },
    );
    final groupId = res.toString();
    if (coverUrl != null && coverUrl.isNotEmpty) {
      await _client
          .from('groups')
          .update({'cover_url': coverUrl})
          .eq('id', groupId);
    }
    SmartCache.instance.invalidatePrefix('groups:');
    return groupId;
  }

  /// [Chef / Admin] Met à jour les informations et paramètres du groupe.
  static Future<void> updateGroupInfo({
    required String groupId,
    required String name,
    required String description,
    required String rules,
    required GroupVisibility visibility,
    required GroupJoinPolicy joinPolicy,
    required String iconKey,
    String? coverUrl,
    bool clearCoverUrl = false,
  }) async {
    await _client.from('groups').update({
      'name': name.trim(),
      'description': description.trim(),
      'rules': rules.trim(),
      'visibility': visibility.value,
      'join_policy': joinPolicy.value,
      'icon_key': iconKey,
      if (clearCoverUrl)
        'cover_url': null
      else if (coverUrl != null)
        'cover_url': coverUrl,
    }).eq('id', groupId);
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static const String _groupsCacheFile = 'groups_visible';
  static const String _invitesCacheFile = 'group_invitations';

  /// Lit immédiatement les groupes visibles depuis le cache disque.
  static Future<List<SocialGroup>> getCachedVisibleGroups() async {
    final mem = SmartCache.instance.peek<List<SocialGroup>>('groups:visible');
    if (mem != null && mem.isNotEmpty) return mem;
    final raw = await SocialOfflineCache.instance.readJson(_groupsCacheFile);
    if (raw is! List) return [];
    try {
      final list = raw
          .map((e) => SocialGroup.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      for (final g in list) {
        AvatarCacheService.instance.prefetch(g.coverUrl);
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  /// Lit immédiatement les invitations de groupe depuis le cache disque.
  static Future<List<GroupInvitationItem>> getCachedInvitations() async {
    final mem =
        SmartCache.instance.peek<List<GroupInvitationItem>>('groups:invitations');
    if (mem != null && mem.isNotEmpty) return mem;
    final raw = await SocialOfflineCache.instance.readJson(_invitesCacheFile);
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) =>
                GroupInvitationItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Lit immédiatement les messages d'un groupe depuis le cache disque.
  static Future<List<GroupChatMessage>> getCachedGroupMessages(
    String groupId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupMessagesKey(groupId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) =>
                GroupChatMessage.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Récupère tous les groupes visibles par l'utilisateur (publics + privés dont il est membre).
  static Future<List<SocialGroup>> fetchVisibleGroups({
    bool forceRefresh = false,
  }) async {
    try {
      return await SmartCache.instance.getOrFetch<List<SocialGroup>>(
        key: 'groups:visible',
        freshTtl: const Duration(seconds: 60),
        staleTtl: const Duration(minutes: 10),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final uid = AuthService.currentUser?.id;
          final rows = await _client
              .from('groups')
              .select('*')
              .order('created_at', ascending: false)
              .timeout(const Duration(seconds: 6));

          final groupsList = List<Map<String, dynamic>>.from(rows);
          if (groupsList.isEmpty) {
            await SocialOfflineCache.instance.writeJson(_groupsCacheFile, []);
            return <SocialGroup>[];
          }

          final groupIds = groupsList.map((g) => g['id'].toString()).toList();
          final memberRows = await _client
              .from('group_members')
              .select('group_id, user_id, role, status')
              .inFilter('group_id', groupIds)
              .neq('status', 'banned')
              .timeout(const Duration(seconds: 6));

          final counts = <String, int>{};
          final myRoleByGroup = <String, String>{};
          final myStatusByGroup = <String, String>{};
          for (final m in memberRows as List) {
            final gid = m['group_id'].toString();
            counts[gid] = (counts[gid] ?? 0) + 1;
            if (uid != null && m['user_id'].toString() == uid) {
              myRoleByGroup[gid] = m['role'] as String? ?? 'member';
              myStatusByGroup[gid] = m['status'] as String? ?? 'active';
            }
          }

          final groups = groupsList.map((g) {
            final gid = g['id'].toString();
            final group = SocialGroup.fromJson(
              g,
              myRole: myRoleByGroup[gid],
              myStatus: myStatusByGroup[gid],
              membersCount: counts[gid] ?? 0,
            );
            AvatarCacheService.instance.prefetch(group.coverUrl);
            return group;
          }).toList();

          await SocialOfflineCache.instance.writeJson(
            _groupsCacheFile,
            groups.map((g) => g.toJson()).toList(),
          );
          return groups;
        },
      );
    } catch (_) {
      return getCachedVisibleGroups();
    }
  }

  static Future<void> joinOpenGroup(String groupId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_join_group'));
    await _client.from('group_members').insert({
      'group_id': groupId,
      'user_id': uid,
      'role': 'member',
      'status': 'active',
    });
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<void> requestToJoinGroup(
    String groupId, {
    String message = '',
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_request_group'));
    await _client.from('group_join_requests').insert({
      'group_id': groupId,
      'user_id': uid,
      'message': message.trim(),
      'status': 'pending',
    });
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<void> leaveGroup(String groupId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('group_members')
        .delete()
        .eq('group_id', groupId)
        .eq('user_id', uid);
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<void> inviteUserToGroup({
    required String groupId,
    required String inviteeId,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client.from('group_invitations').insert({
      'group_id': groupId,
      'inviter_id': uid,
      'invitee_id': inviteeId,
      'status': 'pending',
    });
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<List<GroupInvitationItem>> fetchMyInvitations({
    bool forceRefresh = false,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    try {
      return await SmartCache.instance.getOrFetch<List<GroupInvitationItem>>(
        key: 'groups:invitations',
        freshTtl: const Duration(seconds: 60),
        staleTtl: const Duration(minutes: 10),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('group_invitations')
              .select('id, group_id, inviter_id, created_at')
              .eq('invitee_id', uid)
              .eq('status', 'pending')
              .order('created_at', ascending: false)
              .timeout(const Duration(seconds: 6));

          final list = List<Map<String, dynamic>>.from(rows);
          if (list.isEmpty) {
            await SocialOfflineCache.instance.writeJson(_invitesCacheFile, []);
            return <GroupInvitationItem>[];
          }

          final groupIds =
              list.map((r) => r['group_id'].toString()).toSet().toList();
          final inviterIds =
              list.map((r) => r['inviter_id'].toString()).toSet().toList();

          final gRows = await _client
              .from('groups')
              .select('id, name')
              .inFilter('id', groupIds)
              .timeout(const Duration(seconds: 6));
          final pRows = await _client
              .from('public_profiles')
              .select('id, username')
              .inFilter('id', inviterIds)
              .timeout(const Duration(seconds: 6));

          final gMap = {
            for (final g in gRows as List)
              g['id'].toString(): g['name'] as String? ?? 'Groupe',
          };
          final pMap = {
            for (final p in pRows as List)
              p['id'].toString(): p['username'] as String? ?? 'Un membre',
          };

          final items = list.map((r) {
            final gid = r['group_id'].toString();
            final iid = r['inviter_id'].toString();
            return GroupInvitationItem(
              id: r['id'].toString(),
              groupId: gid,
              groupName: gMap[gid] ?? 'Groupe privé',
              inviterName: pMap[iid] ?? 'Un membre',
              createdAt:
                  DateTime.tryParse(r['created_at'].toString()) ??
                  DateTime.now(),
            );
          }).toList();

          await SocialOfflineCache.instance.writeJson(
            _invitesCacheFile,
            items.map((e) => e.toJson()).toList(),
          );
          return items;
        },
      );
    } catch (_) {
      return getCachedInvitations();
    }
  }

  static Future<void> respondInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    await _client.rpc(
      'respond_group_invitation',
      params: {'p_invitation_id': invitationId, 'p_accept': accept},
    );
    SmartCache.instance.invalidatePrefix('groups:');
  }

  /// Nombre maximal de membres par groupe dont la miniature basse qualité
  /// est mise en cache disque automatiquement (les autres conservent leurs
  /// infos de profil hors-ligne avec avatar par défaut si hors-ligne).
  static const int maxGroupAvatarOfflinePrefetch = 8;

  static Set<String> computePriorityAvatarIds(
    List<GroupMemberInfo> members, {
    Set<String> friendIds = const {},
  }) {
    final ids = <String>{};
    // 1. Encadrement (Chef, Admins, Modérateurs)
    for (final m in members) {
      if (ids.length >= maxGroupAvatarOfflinePrefetch) break;
      if (m.role == 'owner' || m.role == 'admin' || m.role == 'moderator') {
        ids.add(m.userId);
      }
    }
    // 2. Amis déjà connus
    for (final m in members) {
      if (ids.length >= maxGroupAvatarOfflinePrefetch) break;
      if (friendIds.contains(m.userId)) {
        ids.add(m.userId);
      }
    }
    // 3. Compléter jusqu'au quota avec les premiers membres
    for (final m in members) {
      if (ids.length >= maxGroupAvatarOfflinePrefetch) break;
      ids.add(m.userId);
    }
    return ids;
  }

  /// Lit immédiatement les membres d'un groupe depuis le cache disque.
  static Future<List<GroupMemberInfo>> getCachedMembers(String groupId) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupMembersKey(groupId),
    );
    if (raw is! List) return [];
    try {
      final list = raw
          .map(
            (e) => GroupMemberInfo.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      final friends = await SocialFriendsService.getCachedFriendships();
      final friendIds = friends
          .where((f) => f.status == 'accepted')
          .map((f) => f.otherUser.id)
          .toSet();
      final priorityIds = computePriorityAvatarIds(list, friendIds: friendIds);
      for (final m in list) {
        if (priorityIds.contains(m.userId)) {
          AvatarCacheService.instance.prefetch(
            m.avatarUrl,
            persistToDisk: true,
          );
        }
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<List<GroupMemberInfo>> fetchMembers(String groupId) async {
    try {
      final rows = await _client
          .from('group_members')
          .select('*')
          .eq('group_id', groupId)
          .neq('status', 'banned')
          .order('joined_at', ascending: true)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupMembersKey(groupId),
          [],
        );
        return [];
      }

      final uids = list.map((m) => m['user_id'].toString()).toSet().toList();
      final profs = await _client
          .from('public_profiles')
          .select('*')
          .inFilter('id', uids)
          .timeout(const Duration(seconds: 6));
      final profileObjs = <String, PublicProfile>{};
      for (final rawProf in profs as List) {
        final profile = PublicProfile.fromJson(
          Map<String, dynamic>.from(rawProf as Map),
        );
        profileObjs[profile.id] = profile;
      }

      // Persister les infos textuelles de TOUS les membres pour consultation offline
      await SocialProfileService.cachePublicProfiles(profileObjs.values);

      final members = list.map((m) {
        final uid = m['user_id'].toString();
        final prof = profileObjs[uid];
        return GroupMemberInfo(
          userId: uid,
          username: prof?.username ?? 'Membre',
          avatarUrl: prof?.avatarUrl,
          role: m['role'] as String? ?? 'member',
          status: m['status'] as String? ?? 'active',
          mutedUntil: m['muted_until'] != null
              ? DateTime.tryParse(m['muted_until'].toString())
              : null,
        );
      }).toList();

      // Ne précharger sur disque (basse qualité) que pour un petit sous-ensemble
      final friends = await SocialFriendsService.getCachedFriendships();
      final friendIds = friends
          .where((f) => f.status == 'accepted')
          .map((f) => f.otherUser.id)
          .toSet();
      final priorityIds = computePriorityAvatarIds(
        members,
        friendIds: friendIds,
      );
      for (final member in members) {
        if (priorityIds.contains(member.userId)) {
          AvatarCacheService.instance.prefetch(
            member.avatarUrl,
            persistToDisk: true,
          );
        }
      }

      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupMembersKey(groupId),
        members.map((m) => m.toJson()).toList(),
      );
      return members;
    } catch (_) {
      return getCachedMembers(groupId);
    }
  }

  /// Lit immédiatement les demandes d'adhésion en attente depuis le cache disque.
  static Future<List<GroupJoinRequestItem>> getCachedPendingJoinRequests(
    String groupId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupJoinRequestsKey(groupId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) => GroupJoinRequestItem.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<GroupJoinRequestItem>> fetchPendingJoinRequests(
    String groupId,
  ) async {
    try {
      final rows = await _client
          .from('group_join_requests')
          .select('*')
          .eq('group_id', groupId)
          .eq('status', 'pending')
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupJoinRequestsKey(groupId),
          [],
        );
        return [];
      }

      final uids = list.map((r) => r['user_id'].toString()).toSet().toList();
      final profs = await _client
          .from('public_profiles')
          .select('id, username')
          .inFilter('id', uids)
          .timeout(const Duration(seconds: 6));
      final pMap = {
        for (final p in profs as List)
          p['id'].toString(): p['username'] as String? ?? 'Apprenant',
      };

      final items = list.map((r) {
        final uid = r['user_id'].toString();
        return GroupJoinRequestItem(
          id: r['id'].toString(),
          groupId: groupId,
          userId: uid,
          username: pMap[uid] ?? 'Apprenant',
          message: r['message'] as String? ?? '',
          createdAt:
              DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();

      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupJoinRequestsKey(groupId),
        items.map((e) => e.toJson()).toList(),
      );
      return items;
    } catch (_) {
      return getCachedPendingJoinRequests(groupId);
    }
  }

  static Future<void> reviewJoinRequest({
    required String requestId,
    required bool approve,
  }) async {
    await _client.rpc(
      'review_group_join_request',
      params: {'p_request_id': requestId, 'p_approve': approve},
    );
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<void> moderateMember({
    required String groupId,
    required String targetUserId,
    required String action, // warn | mute | unmute | ban | set_role
    int muteHours = 24,
    String? newRole,
    String reason = '',
  }) async {
    await _client.rpc(
      'moderate_group_member',
      params: {
        'p_group_id': groupId,
        'p_target_user_id': targetUserId,
        'p_action': action,
        'p_mute_hours': muteHours,
        'p_new_role': newRole,
        'p_reason': reason,
      },
    );
  }

  static Future<void> transferOwnership({
    required String groupId,
    required String newOwnerId,
  }) async {
    await _client.rpc(
      'transfer_group_ownership',
      params: {'p_group_id': groupId, 'p_new_owner_id': newOwnerId},
    );
    SmartCache.instance.invalidatePrefix('groups:');
  }

  static Future<void> claimInactiveOwnership(String groupId) async {
    await _client.rpc(
      'claim_inactive_group_ownership',
      params: {'p_group_id': groupId},
    );
    SmartCache.instance.invalidatePrefix('groups:');
  }

  /// Lit immédiatement le journal de modération depuis le cache disque.
  static Future<List<GroupAuditEntry>> getCachedAuditLogs(
    String groupId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupAuditLogsKey(groupId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) => GroupAuditEntry.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<GroupAuditEntry>> fetchAuditLogs(String groupId) async {
    try {
      final rows = await _client
          .from('group_audit_logs')
          .select('*')
          .eq('group_id', groupId)
          .order('created_at', ascending: false)
          .limit(40)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupAuditLogsKey(groupId),
          [],
        );
        return [];
      }

      final uids = <String>{};
      for (final r in list) {
        if (r['actor_id'] != null) uids.add(r['actor_id'].toString());
        if (r['target_user_id'] != null) uids.add(r['target_user_id'].toString());
      }

      final profs = uids.isEmpty
          ? <dynamic>[]
          : await _client
                .from('public_profiles')
                .select('id, username')
                .inFilter('id', uids.toList())
                .timeout(const Duration(seconds: 6));
      final pMap = {
        for (final p in profs)
          p['id'].toString(): p['username'] as String? ?? 'Membre',
      };

      final logs = list.map((r) {
        final aid = r['actor_id']?.toString();
        final tid = r['target_user_id']?.toString();
        return GroupAuditEntry(
          id: r['id'].toString(),
          action: r['action'] as String? ?? '',
          actorName: aid != null ? (pMap[aid] ?? 'Membre') : 'Système',
          targetName: tid != null ? pMap[tid] : null,
          details: r['details'] as String? ?? '',
          createdAt:
              DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();

      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupAuditLogsKey(groupId),
        logs.map((e) => e.toJson()).toList(),
      );
      return logs;
    } catch (_) {
      return getCachedAuditLogs(groupId);
    }
  }

  // ── MESSAGERIE DE GROUPE ──────────────────────────────────────────────────

  static Future<List<GroupChatMessage>> fetchGroupMessages(
    String groupId, {
    int limit = 80,
  }) async {
    try {
      final rows = await _client
          .from('group_messages')
          .select('*')
          .eq('group_id', groupId)
          .eq('is_deleted', false)
          .order('created_at', ascending: true)
          .limit(limit)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupMessagesKey(groupId),
          [],
        );
        return [];
      }

      final uids = list.map((m) => m['sender_id'].toString()).toSet().toList();
      final msgIds = list.map((m) => m['id'].toString()).toList();

      final profs = await _client
          .from('public_profiles')
          .select('id, username')
          .inFilter('id', uids)
          .timeout(const Duration(seconds: 6));
      final pMap = {
        for (final p in profs)
          p['id'].toString(): p['username'] as String? ?? 'Membre',
      };

      final Map<String, Map<String, List<String>>> reactionsByMsg = {};
      try {
        final reactRows = await _client
            .from('group_message_reactions')
            .select('message_id, user_id, emoji')
            .inFilter('message_id', msgIds)
            .timeout(const Duration(seconds: 5));
        for (final r in reactRows as List) {
          final m = r as Map<String, dynamic>;
          final mid = m['message_id'].toString();
          final emoji = m['emoji'] as String? ?? '';
          final userId = m['user_id'].toString();
          if (emoji.isEmpty) continue;
          reactionsByMsg
              .putIfAbsent(mid, () => {})
              .putIfAbsent(emoji, () => [])
              .add(userId);
        }
      } catch (_) {}

      // Marquer les messages reçus du groupe comme lus
      _client
          .rpc('mark_group_messages_read', params: {'p_group_id': groupId})
          .then((_) {})
          .catchError((_) {});

      final messages = list.map((m) {
        final sid = m['sender_id'].toString();
        final mid = m['id'].toString();
        final rawReadBy = m['read_by'];
        final readByList = rawReadBy is List
            ? rawReadBy.map((e) => e.toString()).toList()
            : <String>[];
        return GroupChatMessage(
          id: mid,
          groupId: groupId,
          senderId: sid,
          senderName: pMap[sid] ?? 'Membre',
          body: m['body'] as String? ?? '',
          messageType: m['message_type'] as String? ?? 'text',
          mediaUrl: m['media_url'] as String?,
          mediaName: m['media_name'] as String?,
          mediaDurationMs: m['media_duration_ms'] as int?,
          replyToId: m['reply_to_id']?.toString(),
          readBy: readByList,
          reactions: reactionsByMsg[mid] ?? const {},
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();

      final toCache = messages.length > SocialOfflineCache.maxCachedMessages
          ? messages.sublist(
              messages.length - SocialOfflineCache.maxCachedMessages,
            )
          : messages;
      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupMessagesKey(groupId),
        toCache.map((m) => m.toJson()).toList(),
      );

      // Précharger automatiquement les images/vocaux/audios des 15 derniers messages
      final recentStart = messages.length > 15 ? messages.length - 15 : 0;
      for (final m in messages.sublist(recentStart)) {
        if ((m.messageType == 'image' ||
                m.messageType == 'voice' ||
                m.messageType == 'audio') &&
            m.mediaUrl != null &&
            m.mediaUrl!.isNotEmpty) {
          MediaOfflineCacheService.instance.prefetch(
            m.mediaUrl,
            fileName: m.mediaName ?? (m.messageType == 'voice' ? 'voice.m4a' : null),
          );
        }
      }
      return messages;
    } catch (_) {
      return getCachedGroupMessages(groupId);
    }
  }

  static Future<void> sendGroupMessage({
    required String groupId,
    required String body,
    String messageType = 'text',
    String? mediaUrl,
    String? mediaName,
    int? mediaDurationMs,
    String? replyToId,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_message'));
    await _client.from('group_messages').insert({
      'group_id': groupId,
      'sender_id': uid,
      'body': body.trim(),
      'message_type': messageType,
      if (mediaUrl != null) 'media_url': mediaUrl,
      if (mediaName != null) 'media_name': mediaName,
      if (mediaDurationMs != null) 'media_duration_ms': mediaDurationMs,
      if (replyToId != null) 'reply_to_id': replyToId,
    });
  }

  static Future<void> toggleGroupMessageReaction({
    required String messageId,
    required String emoji,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || messageId.startsWith('temp_')) return;

    final existingRows = await _client
        .from('group_message_reactions')
        .select('id, emoji')
        .eq('message_id', messageId)
        .eq('user_id', uid);

    final targetNorm = emoji.replaceAll('\uFE0F', '').trim();
    final rows = List<Map<String, dynamic>>.from(existingRows as List);
    final alreadySame = rows.any(
      (r) =>
          (r['emoji']?.toString() ?? '').replaceAll('\uFE0F', '').trim() ==
          targetNorm,
    );

    if (rows.isNotEmpty) {
      await _client
          .from('group_message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', uid);
    }

    if (!alreadySame) {
      await _client.from('group_message_reactions').insert({
        'message_id': messageId,
        'user_id': uid,
        'emoji': emoji,
      });
    }
  }

  // ── TÂCHES DE PROJET ──────────────────────────────────────────────────────

  /// Lit immédiatement les tâches d'un projet depuis le cache disque.
  static Future<List<GroupTask>> getCachedGroupTasks(String groupId) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupTasksKey(groupId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map((e) => GroupTask.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<GroupTask>> fetchGroupTasks(String groupId) async {
    try {
      final rows = await _client
          .from('group_tasks')
          .select('*')
          .eq('group_id', groupId)
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupTasksKey(groupId),
          [],
        );
        return [];
      }

      final uids = list
          .map((t) => t['assigned_to']?.toString())
          .whereType<String>()
          .toSet()
          .toList();
      final pMap = <String, String>{};
      if (uids.isNotEmpty) {
        final profs = await _client
            .from('public_profiles')
            .select('id, username')
            .inFilter('id', uids)
            .timeout(const Duration(seconds: 6));
        for (final p in profs) {
          pMap[p['id'].toString()] = p['username'] as String? ?? 'Membre';
        }
      }

      final tasks = list.map((t) {
        final aid = t['assigned_to']?.toString();
        return GroupTask(
          id: t['id'].toString(),
          groupId: groupId,
          title: t['title'] as String? ?? '',
          description: t['description'] as String? ?? '',
          assignedTo: aid,
          assignedToName: aid != null ? pMap[aid] : null,
          status: t['status'] as String? ?? 'todo',
          completionNote: t['completion_note'] as String? ?? '',
          createdAt:
              DateTime.tryParse(t['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();

      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupTasksKey(groupId),
        tasks.map((e) => e.toJson()).toList(),
      );
      return tasks;
    } catch (_) {
      return getCachedGroupTasks(groupId);
    }
  }

  static Future<void> createGroupTask({
    required String groupId,
    required String title,
    String description = '',
    String? assignedTo,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client.from('group_tasks').insert({
      'group_id': groupId,
      'title': title.trim(),
      'description': description.trim(),
      if (assignedTo != null && assignedTo.isNotEmpty) 'assigned_to': assignedTo,
      'status': 'todo',
      'created_by': uid,
    });
  }

  static Future<void> updateGroupTaskStatus({
    required String taskId,
    required String status,
    String? completionNote,
  }) async {
    await _client.from('group_tasks').update({
      'status': status,
      if (completionNote != null) 'completion_note': completionNote.trim(),
    }).eq('id', taskId);
  }

  // ── RESSOURCES & FICHIERS PRIVÉS DU GROUPE ────────────────────────────────

  /// Lit immédiatement les ressources d'un projet depuis le cache disque.
  static Future<List<GroupResource>> getCachedGroupResources(
    String groupId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupResourcesKey(groupId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) => GroupResource.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<GroupResource>> fetchGroupResources(String groupId) async {
    try {
      final rows = await _client
          .from('group_resources')
          .select('*')
          .eq('group_id', groupId)
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 6));

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.groupResourcesKey(groupId),
          [],
        );
        return [];
      }

      final uids = list.map((r) => r['uploader_id'].toString()).toSet().toList();
      final profs = await _client
          .from('public_profiles')
          .select('id, username')
          .inFilter('id', uids)
          .timeout(const Duration(seconds: 6));
      final pMap = {
        for (final p in profs)
          p['id'].toString(): p['username'] as String? ?? 'Membre',
      };

      final resources = list.map((r) {
        final uid = r['uploader_id'].toString();
        return GroupResource(
          id: r['id'].toString(),
          groupId: groupId,
          uploaderId: uid,
          uploaderName: pMap[uid] ?? 'Membre',
          title: r['title'] as String? ?? 'Ressource',
          resourceType: r['resource_type'] as String? ?? 'file',
          filePath: r['file_path'] as String?,
          externalUrl: r['external_url'] as String?,
          createdAt:
              DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();

      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.groupResourcesKey(groupId),
        resources.map((e) => e.toJson()).toList(),
      );
      return resources;
    } catch (_) {
      return getCachedGroupResources(groupId);
    }
  }

  static Future<void> uploadGroupResourceFile({
    required String groupId,
    required String title,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_share_file'));

    var finalBytes = bytes;
    var finalFileName = fileName;
    final lowerName = fileName.trim().toLowerCase();
    final isCompressibleImage = lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp');
    if (isCompressibleImage && bytes.isNotEmpty) {
      final compressed = await ImageCompressionHelper.compressImageBytes(
        bytes,
        maxDimension: 1280,
        maxBytes: 450 * 1024,
      );
      finalBytes = compressed.bytes;
      final detectedExt = ImageCompressionHelper.detectExtension(finalBytes);
      final safeExt = switch (detectedExt) {
        'png' => 'png',
        'webp' => 'webp',
        _ => 'jpg',
      };
      final baseName = fileName.trim().replaceAll(RegExp(r'\.[^.]+$'), '');
      finalFileName = '$baseName.$safeExt';
    }

    if (finalBytes.lengthInBytes > 5 * 1024 * 1024) {
      throw Exception(AppL10n.tr('services.err_file_max_10mb'));
    }

    final safeName = finalFileName.trim().replaceAll(RegExp(r'[^\w.\-]'), '_');
    String storedPath;

    try {
      storedPath = await CloudflareR2MediaService.uploadChatMedia(
        bytes: finalBytes,
        fileName: finalFileName,
        folder: 'groups/$groupId',
        contentType: ChatMediaService.inferContentType(finalFileName),
      );
    } on CloudflareR2TransientException {
      // Secours automatique Supabase Storage si Cloudflare R2 est indisponible.
      final path =
          '$groupId/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      await _client.storage
          .from('group-resources')
          .uploadBinary(path, finalBytes);
      storedPath = path;
    }

    await MediaOfflineCacheService.instance.saveBytes(
      'group_res:$storedPath',
      finalBytes,
      fileName: finalFileName,
    );
    await _client.from('group_resources').insert({
      'group_id': groupId,
      'uploader_id': uid,
      'title': title.trim().isNotEmpty ? title.trim() : safeName,
      'resource_type': 'file',
      'file_path': storedPath,
    });
  }

  static Future<void> addGroupResourceLink({
    required String groupId,
    required String title,
    required String url,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client.from('group_resources').insert({
      'group_id': groupId,
      'uploader_id': uid,
      'title': title.trim(),
      'resource_type': 'link',
      'external_url': url.trim(),
    });
  }

  static Future<String> getGroupResourceSignedUrl(String filePath) async {
    if (filePath.startsWith('http://') || filePath.startsWith('https://')) {
      return filePath;
    }
    return _client.storage
        .from('group-resources')
        .createSignedUrl(filePath, 300);
  }
}
