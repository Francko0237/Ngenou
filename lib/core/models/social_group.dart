import 'package:material_ui/material_ui.dart';

class GroupIconOption {
  final String key;
  final String label;
  final IconData icon;
  const GroupIconOption(this.key, this.label, this.icon);
}

const List<GroupIconOption> kGroupIconOptions = [
  GroupIconOption('groups', 'Communauté', Icons.groups_rounded),
  GroupIconOption('rocket', 'Projet', Icons.rocket_launch_rounded),
  GroupIconOption('code', 'Code', Icons.code_rounded),
  GroupIconOption('science', 'Sciences', Icons.science_rounded),
  GroupIconOption('school', 'École', Icons.school_rounded),
  GroupIconOption('book', 'Lecture', Icons.menu_book_rounded),
  GroupIconOption('lightbulb', 'Idées', Icons.lightbulb_rounded),
  GroupIconOption('calculate', 'Maths', Icons.calculate_rounded),
  GroupIconOption('terminal', 'Terminal', Icons.terminal_rounded),
  GroupIconOption('palette', 'Design', Icons.palette_rounded),
];

IconData groupIconFromKey(String? key, {bool isProject = false}) {
  for (final opt in kGroupIconOptions) {
    if (opt.key == key) return opt.icon;
  }
  return isProject ? Icons.rocket_launch_rounded : Icons.groups_rounded;
}

enum GroupCategory {
  community('community', 'Communautaire'),
  project('project', 'Projet');

  final String value;
  final String label;
  const GroupCategory(this.value, this.label);

  static GroupCategory fromValue(String? raw) => GroupCategory.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => GroupCategory.community,
      );
}

enum GroupVisibility {
  public('public', 'Public'),
  private('private', 'Privé');

  final String value;
  final String label;
  const GroupVisibility(this.value, this.label);

  static GroupVisibility fromValue(String? raw) =>
      GroupVisibility.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => GroupVisibility.public,
      );
}

enum GroupJoinPolicy {
  open('open', 'Ouvert'),
  approval('approval', 'Sur demande'),
  inviteOnly('invite_only', 'Sur invitation');

  final String value;
  final String label;
  const GroupJoinPolicy(this.value, this.label);

  static GroupJoinPolicy fromValue(String? raw) =>
      GroupJoinPolicy.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => GroupJoinPolicy.open,
      );
}

class SocialGroup {
  final String id;
  final String name;
  final String description;
  final GroupCategory category;
  final GroupVisibility visibility;
  final GroupJoinPolicy joinPolicy;
  final String ownerId;
  final DateTime ownerLastActiveAt;
  final String rules;
  final String iconKey;
  final String? coverUrl;
  final String? myRole;
  final String? myStatus;
  final int membersCount;

  const SocialGroup({
    required this.id,
    required this.name,
    this.description = '',
    this.category = GroupCategory.community,
    this.visibility = GroupVisibility.public,
    this.joinPolicy = GroupJoinPolicy.open,
    required this.ownerId,
    required this.ownerLastActiveAt,
    this.rules = '',
    this.iconKey = 'groups',
    this.coverUrl,
    this.myRole,
    this.myStatus,
    this.membersCount = 0,
  });

  bool get isMember => myStatus == 'active' || myStatus == 'muted';
  bool get isOwner => myRole == 'owner';
  bool get canModerate =>
      myStatus == 'active' &&
      (myRole == 'owner' || myRole == 'admin' || myRole == 'moderator');
  bool get canManageRoles =>
      myStatus == 'active' && (myRole == 'owner' || myRole == 'admin');

  factory SocialGroup.fromJson(
    Map<String, dynamic> json, {
    String? myRole,
    String? myStatus,
    int membersCount = 0,
  }) {
    return SocialGroup(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      category: GroupCategory.fromValue(json['category'] as String?),
      visibility: GroupVisibility.fromValue(json['visibility'] as String?),
      joinPolicy: GroupJoinPolicy.fromValue(json['join_policy'] as String?),
      ownerId: json['owner_id']?.toString() ?? '',
      ownerLastActiveAt: json['owner_last_active_at'] != null
          ? DateTime.tryParse(json['owner_last_active_at'].toString()) ??
              DateTime.now()
          : DateTime.now(),
      rules: json['rules'] as String? ?? '',
      iconKey: json['icon_key'] as String? ?? 'groups',
      coverUrl: json['cover_url'] as String?,
      myRole: myRole,
      myStatus: myStatus,
      membersCount: membersCount,
    );
  }
}

class GroupMemberInfo {
  final String userId;
  final String username;
  final String? avatarUrl;
  final String role; // owner | admin | moderator | member
  final String status; // active | muted | banned
  final DateTime? mutedUntil;

  const GroupMemberInfo({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.role,
    required this.status,
    this.mutedUntil,
  });

  String get roleLabel => switch (role) {
        'owner' => 'Chef',
        'admin' => 'Admin',
        'moderator' => 'Modérateur',
        _ => 'Membre',
      };
}

class GroupInvitationItem {
  final String id;
  final String groupId;
  final String groupName;
  final String inviterName;
  final DateTime createdAt;

  const GroupInvitationItem({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.inviterName,
    required this.createdAt,
  });
}

class GroupJoinRequestItem {
  final String id;
  final String groupId;
  final String userId;
  final String username;
  final String message;
  final DateTime createdAt;

  const GroupJoinRequestItem({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.username,
    required this.message,
    required this.createdAt,
  });
}

class GroupAuditEntry {
  final String id;
  final String action;
  final String actorName;
  final String? targetName;
  final String details;
  final DateTime createdAt;

  const GroupAuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    this.targetName,
    required this.details,
    required this.createdAt,
  });
}

class GroupChatMessage {
  final String id;
  final String groupId;
  final String senderId;
  final String senderName;
  final String body;
  final String messageType; // text | image | document | audio | voice
  final String? mediaUrl;
  final String? mediaName;
  final int? mediaDurationMs;
  final String? replyToId;
  final List<String> readBy;
  final Map<String, List<String>> reactions;
  final DateTime createdAt;

  const GroupChatMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    required this.senderName,
    required this.body,
    this.messageType = 'text',
    this.mediaUrl,
    this.mediaName,
    this.mediaDurationMs,
    this.replyToId,
    this.readBy = const [],
    this.reactions = const {},
    required this.createdAt,
  });

  GroupChatMessage copyWith({Map<String, List<String>>? reactions}) {
    return GroupChatMessage(
      id: id,
      groupId: groupId,
      senderId: senderId,
      senderName: senderName,
      body: body,
      messageType: messageType,
      mediaUrl: mediaUrl,
      mediaName: mediaName,
      mediaDurationMs: mediaDurationMs,
      replyToId: replyToId,
      readBy: readBy,
      reactions: reactions ?? this.reactions,
      createdAt: createdAt,
    );
  }
}

class GroupTask {
  final String id;
  final String groupId;
  final String title;
  final String description;
  final String? assignedTo;
  final String? assignedToName;
  final String status; // todo | in_progress | done
  final String completionNote;
  final DateTime createdAt;

  const GroupTask({
    required this.id,
    required this.groupId,
    required this.title,
    this.description = '',
    this.assignedTo,
    this.assignedToName,
    required this.status,
    this.completionNote = '',
    required this.createdAt,
  });
}

class GroupResource {
  final String id;
  final String groupId;
  final String uploaderId;
  final String uploaderName;
  final String title;
  final String resourceType; // file | link | course | algo
  final String? filePath;
  final String? externalUrl;
  final DateTime createdAt;

  const GroupResource({
    required this.id,
    required this.groupId,
    required this.uploaderId,
    required this.uploaderName,
    required this.title,
    required this.resourceType,
    this.filePath,
    this.externalUrl,
    required this.createdAt,
  });
}
