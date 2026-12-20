import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import 'auth_service.dart';
import 'smart_cache.dart';
import 'social_profile_service.dart';

enum FriendshipStatus {
  none,
  pendingSent,
  pendingReceived,
  accepted,
}

class FriendshipEntry {
  final String friendshipId;
  final PublicProfile otherUser;
  final String status; // pending | accepted | declined
  final bool isIncoming;
  final DateTime createdAt;

  const FriendshipEntry({
    required this.friendshipId,
    required this.otherUser,
    required this.status,
    required this.isIncoming,
    required this.createdAt,
  });
}

class SocialFriendsService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Détermine le statut d'amitié entre l'utilisateur courant et [otherUserId].
  static Future<({FriendshipStatus status, String? friendshipId})>
      getFriendshipStatus(String otherUserId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || uid == otherUserId) {
      return (status: FriendshipStatus.none, friendshipId: null);
    }

    try {
      final rows = await _client
          .from('friendships')
          .select('id, requester_id, addressee_id, status')
          .or(
            'and(requester_id.eq.$uid,addressee_id.eq.$otherUserId),'
            'and(requester_id.eq.$otherUserId,addressee_id.eq.$uid)',
          )
          .limit(1);

      final list = rows as List;
      if (list.isEmpty) {
        return (status: FriendshipStatus.none, friendshipId: null);
      }

      final row = list.first as Map<String, dynamic>;
      final id = row['id'].toString();
      final statusStr = row['status'] as String? ?? '';
      if (statusStr == 'accepted') {
        return (status: FriendshipStatus.accepted, friendshipId: id);
      }
      if (statusStr == 'pending') {
        final isSentByMe = row['requester_id'].toString() == uid;
        return (
          status: isSentByMe
              ? FriendshipStatus.pendingSent
              : FriendshipStatus.pendingReceived,
          friendshipId: id,
        );
      }
      return (status: FriendshipStatus.none, friendshipId: id);
    } catch (_) {
      return (status: FriendshipStatus.none, friendshipId: null);
    }
  }

  /// Envoie une demande d'amitié à [targetUserId].
  static Future<void> sendFriendRequest(String targetUserId) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_friends'));
    if (uid == targetUserId) return;

    // Si une ancienne demande refusée existait, on la supprime avant de ré-envoyer
    await _client
        .from('friendships')
        .delete()
        .eq('status', 'declined')
        .or(
          'and(requester_id.eq.$uid,addressee_id.eq.$targetUserId),'
          'and(requester_id.eq.$targetUserId,addressee_id.eq.$uid)',
        );

    await _client.from('friendships').insert({
      'requester_id': uid,
      'addressee_id': targetUserId,
      'status': 'pending',
    });
    SmartCache.instance.invalidatePrefix('friends:');
  }

  /// Accepte une demande d'amitié reçue.
  static Future<void> acceptRequest(String friendshipId) async {
    await _client
        .from('friendships')
        .update({'status': 'accepted'})
        .eq('id', friendshipId);
    SmartCache.instance.invalidatePrefix('friends:');
  }

  /// Refuse une demande d'amitié reçue.
  static Future<void> declineRequest(String friendshipId) async {
    await _client
        .from('friendships')
        .update({'status': 'declined'})
        .eq('id', friendshipId);
    SmartCache.instance.invalidatePrefix('friends:');
  }

  /// Annule une demande envoyée ou retire un ami.
  static Future<void> removeFriendship(String friendshipId) async {
    await _client.from('friendships').delete().eq('id', friendshipId);
    SmartCache.instance.invalidatePrefix('friends:');
  }

  /// Liste les amis acceptés et les demandes en attente de l'utilisateur courant.
  static Future<List<FriendshipEntry>> fetchMyFriendships({
    bool forceRefresh = false,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    return SmartCache.instance.getOrFetch<List<FriendshipEntry>>(
      key: 'friends:mine',
      freshTtl: const Duration(seconds: 60),
      staleTtl: const Duration(minutes: 10),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final rows = await _client
            .from('friendships')
            .select('*')
            .or('requester_id.eq.$uid,addressee_id.eq.$uid')
            .inFilter('status', ['pending', 'accepted'])
            .order('updated_at', ascending: false);

        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isEmpty) return <FriendshipEntry>[];

        final otherIds = list
            .map((r) => r['requester_id'].toString() == uid
                ? r['addressee_id'].toString()
                : r['requester_id'].toString())
            .toSet()
            .toList();

        final profRows = await _client
            .from('public_profiles')
            .select('*')
            .inFilter('id', otherIds);
        final profMap = {
          for (final p in profRows as List)
            (p as Map<String, dynamic>)['id'].toString():
                PublicProfile.fromJson(p),
        };

        return list.map((r) {
          final isIncoming = r['addressee_id'].toString() == uid;
          final otherId = isIncoming
              ? r['requester_id'].toString()
              : r['addressee_id'].toString();
          final other = profMap[otherId] ??
              PublicProfile(id: otherId, username: 'Apprenant');
          return FriendshipEntry(
            friendshipId: r['id'].toString(),
            otherUser: other,
            status: r['status'] as String? ?? 'pending',
            isIncoming: isIncoming,
            createdAt: DateTime.tryParse(r['created_at'].toString()) ??
                DateTime.now(),
          );
        }).toList();
      },
    );
  }

  /// Recherche des utilisateurs par nom dans `public_profiles`,
  /// ou retourne des suggestions récentes si [query] est vide.
  static Future<List<PublicProfile>> searchUsers(String query) async {
    final q = query.trim();
    final uid = AuthService.currentUser?.id;

    final rows = q.isEmpty
        ? await _client
            .from('public_profiles')
            .select('*')
            .order('created_at', ascending: false)
            .limit(20)
        : await _client
            .from('public_profiles')
            .select('*')
            .ilike('username', '%$q%')
            .limit(20);

    return (rows as List)
        .map((e) => PublicProfile.fromJson(e as Map<String, dynamic>))
        .where((p) => p.id != uid)
        .toList();
  }
}
