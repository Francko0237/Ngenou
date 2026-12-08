import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/social_group.dart';
import 'auth_service.dart';

class SocialGroupsService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Crée un groupe et définit le créateur comme Chef (`owner`).
  static Future<String> createGroup({
    required String name,
    required String description,
    required GroupCategory category,
    required GroupVisibility visibility,
    required GroupJoinPolicy joinPolicy,
    String rules = '',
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
      },
    );
    return res.toString();
  }

  /// Récupère tous les groupes visibles par l'utilisateur (publics + privés dont il est membre).
  static Future<List<SocialGroup>> fetchVisibleGroups() async {
    final uid = AuthService.currentUser?.id;
    final rows = await _client
        .from('groups')
        .select('*')
        .order('created_at', ascending: false);

    final groupsList = List<Map<String, dynamic>>.from(rows);
    if (groupsList.isEmpty) return [];

    final groupIds = groupsList.map((g) => g['id'].toString()).toList();
    final memberRows = await _client
        .from('group_members')
        .select('group_id, user_id, role, status')
        .inFilter('group_id', groupIds)
        .neq('status', 'banned');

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

    return groupsList.map((g) {
      final gid = g['id'].toString();
      return SocialGroup.fromJson(
        g,
        myRole: myRoleByGroup[gid],
        myStatus: myStatusByGroup[gid],
        membersCount: counts[gid] ?? 0,
      );
    }).toList();
  }

  static Future<void> joinOpenGroup(String groupId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception('Connecte-toi pour rejoindre un groupe.');
    await _client.from('group_members').insert({
      'group_id': groupId,
      'user_id': uid,
      'role': 'member',
      'status': 'active',
    });
  }

  static Future<void> requestToJoinGroup(
    String groupId, {
    String message = '',
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception('Connecte-toi pour demander l\'adhésion.');
    await _client.from('group_join_requests').insert({
      'group_id': groupId,
      'user_id': uid,
      'message': message.trim(),
      'status': 'pending',
    });
  }

  static Future<void> leaveGroup(String groupId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('group_members')
        .delete()
        .eq('group_id', groupId)
        .eq('user_id', uid);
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
  }

  static Future<List<GroupInvitationItem>> fetchMyInvitations() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    final rows = await _client
        .from('group_invitations')
        .select('id, group_id, inviter_id, created_at')
        .eq('invitee_id', uid)
        .eq('status', 'pending')
        .order('created_at', ascending: false);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

    final groupIds = list.map((r) => r['group_id'].toString()).toSet().toList();
    final inviterIds =
        list.map((r) => r['inviter_id'].toString()).toSet().toList();

    final gRows =
        await _client.from('groups').select('id, name').inFilter('id', groupIds);
    final pRows = await _client
        .from('public_profiles')
        .select('id, username')
        .inFilter('id', inviterIds);

    final gMap = {
      for (final g in gRows as List)
        g['id'].toString(): g['name'] as String? ?? 'Groupe',
    };
    final pMap = {
      for (final p in pRows as List)
        p['id'].toString(): p['username'] as String? ?? 'Un membre',
    };

    return list.map((r) {
      final gid = r['group_id'].toString();
      final iid = r['inviter_id'].toString();
      return GroupInvitationItem(
        id: r['id'].toString(),
        groupId: gid,
        groupName: gMap[gid] ?? 'Groupe privé',
        inviterName: pMap[iid] ?? 'Un membre',
        createdAt:
            DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now(),
      );
    }).toList();
  }

  static Future<void> respondInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    await _client.rpc(
      'respond_group_invitation',
      params: {'p_invitation_id': invitationId, 'p_accept': accept},
    );
  }

  static Future<List<GroupMemberInfo>> fetchMembers(String groupId) async {
    final rows = await _client
        .from('group_members')
        .select('*')
        .eq('group_id', groupId)
        .neq('status', 'banned')
        .order('joined_at', ascending: true);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

    final uids = list.map((m) => m['user_id'].toString()).toSet().toList();
    final profs = await _client
        .from('public_profiles')
        .select('id, username, avatar_url')
        .inFilter('id', uids);
    final pMap = {
      for (final p in profs as List) p['id'].toString(): p,
    };

    return list.map((m) {
      final uid = m['user_id'].toString();
      final prof = pMap[uid];
      return GroupMemberInfo(
        userId: uid,
        username: prof?['username'] as String? ?? 'Membre',
        avatarUrl: prof?['avatar_url'] as String?,
        role: m['role'] as String? ?? 'member',
        status: m['status'] as String? ?? 'active',
        mutedUntil: m['muted_until'] != null
            ? DateTime.tryParse(m['muted_until'].toString())
            : null,
      );
    }).toList();
  }

  static Future<List<GroupJoinRequestItem>> fetchPendingJoinRequests(
    String groupId,
  ) async {
    final rows = await _client
        .from('group_join_requests')
        .select('*')
        .eq('group_id', groupId)
        .eq('status', 'pending')
        .order('created_at', ascending: true);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

    final uids = list.map((r) => r['user_id'].toString()).toSet().toList();
    final profs = await _client
        .from('public_profiles')
        .select('id, username')
        .inFilter('id', uids);
    final pMap = {
      for (final p in profs as List)
        p['id'].toString(): p['username'] as String? ?? 'Apprenant',
    };

    return list.map((r) {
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
  }

  static Future<void> reviewJoinRequest({
    required String requestId,
    required bool approve,
  }) async {
    await _client.rpc(
      'review_group_join_request',
      params: {'p_request_id': requestId, 'p_approve': approve},
    );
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
  }

  static Future<void> claimInactiveOwnership(String groupId) async {
    await _client.rpc(
      'claim_inactive_group_ownership',
      params: {'p_group_id': groupId},
    );
  }

  static Future<List<GroupAuditEntry>> fetchAuditLogs(String groupId) async {
    final rows = await _client
        .from('group_audit_logs')
        .select('*')
        .eq('group_id', groupId)
        .order('created_at', ascending: false)
        .limit(40);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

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
            .inFilter('id', uids.toList());
    final pMap = {
      for (final p in profs)
        p['id'].toString(): p['username'] as String? ?? 'Membre',
    };

    return list.map((r) {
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
  }
}
