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
      myRole: myRole ?? (json['my_role'] as String?),
      myStatus: myStatus ?? (json['my_status'] as String?),
      membersCount: membersCount != 0
          ? membersCount
          : ((json['members_count'] as num?)?.toInt() ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'category': category.value,
    'visibility': visibility.value,
    'join_policy': joinPolicy.value,
    'owner_id': ownerId,
    'owner_last_active_at': ownerLastActiveAt.toIso8601String(),
    'rules': rules,
    'icon_key': iconKey,
    'cover_url': coverUrl,
    'my_role': myRole,
    'my_status': myStatus,
    'members_count': membersCount,
  };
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

  factory GroupMemberInfo.fromJson(Map<String, dynamic> json) {
    return GroupMemberInfo(
      userId: json['user_id']?.toString() ?? '',
      username: json['username'] as String? ?? 'Membre',
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String? ?? 'member',
      status: json['status'] as String? ?? 'active',
      mutedUntil: json['muted_until'] != null
          ? DateTime.tryParse(json['muted_until'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'username': username,
    'avatar_url': avatarUrl,
    'role': role,
    'status': status,
    'muted_until': mutedUntil?.toIso8601String(),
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

  factory GroupInvitationItem.fromJson(Map<String, dynamic> json) {
    return GroupInvitationItem(
      id: json['id']?.toString() ?? '',
      groupId: json['group_id']?.toString() ?? '',
      groupName: json['group_name'] as String? ?? 'Groupe',
      inviterName: json['inviter_name'] as String? ?? 'Membre',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'group_id': groupId,
    'group_name': groupName,
    'inviter_name': inviterName,
    'created_at': createdAt.toIso8601String(),
  };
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

  factory GroupJoinRequestItem.fromJson(Map<String, dynamic> json) {
    return GroupJoinRequestItem(
      id: json['id']?.toString() ?? '',
      groupId: json['group_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      username: json['username'] as String? ?? 'Apprenant',
      message: json['message'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'group_id': groupId,
    'user_id': userId,
    'username': username,
    'message': message,
    'created_at': createdAt.toIso8601String(),
  };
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

  factory GroupAuditEntry.fromJson(Map<String, dynamic> json) {
    return GroupAuditEntry(
      id: json['id']?.toString() ?? '',
      action: json['action'] as String? ?? '',
      actorName: json['actor_name'] as String? ?? 'Système',
      targetName: json['target_name'] as String?,
      details: json['details'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'action': action,
    'actor_name': actorName,
    'target_name': targetName,
    'details': details,
    'created_at': createdAt.toIso8601String(),
  };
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

  factory GroupChatMessage.fromJson(Map<String, dynamic> json) {
    final rawReactions = json['reactions'];
    final parsedReactions = <String, List<String>>{};
    if (rawReactions is Map) {
      rawReactions.forEach((k, v) {
        if (v is List) {
          parsedReactions[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }
    return GroupChatMessage(
      id: json['id']?.toString() ?? '',
      groupId: json['group_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name'] as String? ?? 'Membre',
      body: json['body'] as String? ?? '',
      messageType: json['message_type'] as String? ?? 'text',
      mediaUrl: json['media_url'] as String?,
      mediaName: json['media_name'] as String?,
      mediaDurationMs: (json['media_duration_ms'] as num?)?.toInt(),
      replyToId: json['reply_to_id']?.toString(),
      readBy: (json['read_by'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      reactions: parsedReactions,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'group_id': groupId,
    'sender_id': senderId,
    'sender_name': senderName,
    'body': body,
    'message_type': messageType,
    'media_url': mediaUrl,
    'media_name': mediaName,
    'media_duration_ms': mediaDurationMs,
    'reply_to_id': replyToId,
    'read_by': readBy,
    'reactions': reactions,
    'created_at': createdAt.toIso8601String(),
  };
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

  factory GroupTask.fromJson(Map<String, dynamic> json) {
    return GroupTask(
      id: json['id']?.toString() ?? '',
      groupId: json['group_id']?.toString() ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      assignedTo: json['assigned_to']?.toString(),
      assignedToName: json['assigned_to_name'] as String?,
      status: json['status'] as String? ?? 'todo',
      completionNote: json['completion_note'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'group_id': groupId,
    'title': title,
    'description': description,
    'assigned_to': assignedTo,
    'assigned_to_name': assignedToName,
    'status': status,
    'completion_note': completionNote,
    'created_at': createdAt.toIso8601String(),
  };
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

  factory GroupResource.fromJson(Map<String, dynamic> json) {
    return GroupResource(
      id: json['id']?.toString() ?? '',
      groupId: json['group_id']?.toString() ?? '',
      uploaderId: json['uploader_id']?.toString() ?? '',
      uploaderName: json['uploader_name'] as String? ?? 'Membre',
      title: json['title'] as String? ?? 'Ressource',
      resourceType: json['resource_type'] as String? ?? 'file',
      filePath: json['file_path'] as String?,
      externalUrl: json['external_url'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'group_id': groupId,
    'uploader_id': uploaderId,
    'uploader_name': uploaderName,
    'title': title,
    'resource_type': resourceType,
    'file_path': filePath,
    'external_url': externalUrl,
    'created_at': createdAt.toIso8601String(),
  };
}
