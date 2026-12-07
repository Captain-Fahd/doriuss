// JSON shapes for /api/v1/servers/{id}/channels and /api/v1/channels/{id}.

enum ChannelType {
  text,
  voice;

  static ChannelType fromJson(String value) => ChannelType.values.byName(value.toLowerCase());

  String toJson() => name.toUpperCase();
}

class Channel {
  const Channel({
    required this.id,
    required this.serverId,
    required this.name,
    required this.type,
    required this.position,
  });

  final String id;
  final String serverId;
  final String name;
  final ChannelType type;
  final int position;

  static Channel fromJson(Map<String, Object?> json) {
    return Channel(
      id: json['id'] as String,
      serverId: json['serverId'] as String,
      name: json['name'] as String,
      type: ChannelType.fromJson(json['type'] as String),
      position: json['position'] as int,
    );
  }

  @override
  String toString() => 'Channel{id: $id, name: $name, type: $type}';
}
