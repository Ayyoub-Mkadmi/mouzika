import 'dart:math';

class Playlist {
  Playlist({
    String? id,
    required this.name,
    required this.songs,
    this.description = '',
    this.artworkRef,
    this.version = 0,
  }) : id = id ?? _newId();

  final String id;
  String name;
  String description;
  String? artworkRef;
  final int version;
  List<String> songs;

  static String _newId() {
    final random = Random.secure();
    return 'playlist:${DateTime.now().microsecondsSinceEpoch}:${random.nextInt(1 << 32)}';
  }

  Playlist copyWith({
    String? name,
    String? description,
    String? artworkRef,
    List<String>? songs,
    int? version,
  }) => Playlist(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    artworkRef: artworkRef ?? this.artworkRef,
    songs: songs ?? List<String>.from(this.songs),
    version: version ?? this.version,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'artworkRef': artworkRef,
    'version': version,
    'songs': songs,
  };

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
    id: json['id'] as String?,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    artworkRef: json['artworkRef'] as String?,
    version: (json['version'] as num?)?.toInt() ?? 0,
    songs: List<String>.from(json['songs'] as List),
  );
}
