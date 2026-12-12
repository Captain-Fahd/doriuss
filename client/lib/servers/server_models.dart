// JSON shapes for /api/v1/servers and /api/v1/invites.

class Server {
  const Server({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.inviteCode,
    this.iconUrl,
  });

  final String id;
  final String name;
  final String ownerId;
  final String inviteCode;
  final String? iconUrl;

  static Server fromJson(Map<String, Object?> json) {
    return Server(
      id: json['id'] as String,
      name: json['name'] as String,
      ownerId: json['ownerId'] as String,
      inviteCode: json['inviteCode'] as String,
      iconUrl: json['iconUrl'] as String?,
    );
  }

  /// Up to two letters for the server rail, e.g. "Study Group" -> "SG".
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
  }

  Server copyWith({String? name, String? inviteCode}) => Server(
        id: id,
        name: name ?? this.name,
        ownerId: ownerId,
        inviteCode: inviteCode ?? this.inviteCode,
        iconUrl: iconUrl,
      );

  @override
  String toString() => 'Server{id: $id, name: $name}';
}

enum MemberRole {
  owner,
  admin,
  member;

  static MemberRole fromJson(String value) => MemberRole.values.byName(value.toLowerCase());

  bool get canManageServer => this != member;

  /// The owner may remove anyone else; an admin only plain members (mirrors the backend).
  bool canRemove(MemberRole target) => switch (this) {
        owner => target != owner,
        admin => target == member,
        member => false,
      };

  String get label => switch (this) { owner => 'Owner', admin => 'Admin', member => 'Member' };
}

class Member {
  const Member({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.role,
  });

  final String userId;
  final String username;
  final String displayName;
  final MemberRole role;

  static Member fromJson(Map<String, Object?> json) {
    return Member(
      userId: json['userId'] as String,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      role: MemberRole.fromJson(json['role'] as String),
    );
  }
}
