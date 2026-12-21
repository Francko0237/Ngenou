/// Dossier virtuel permettant d'organiser les cours dans l'onglet Cours.
class CourseFolder {
  final String id;
  final String name;
  final int colorValue;
  final List<String> courseIds;

  const CourseFolder({
    required this.id,
    required this.name,
    required this.colorValue,
    this.courseIds = const [],
  });

  CourseFolder copyWith({
    String? name,
    int? colorValue,
    List<String>? courseIds,
  }) {
    return CourseFolder(
      id: id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      courseIds: courseIds ?? this.courseIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colorValue': colorValue,
    'courseIds': courseIds,
  };

  factory CourseFolder.fromJson(Map<String, dynamic> json) {
    final rawIds = json['courseIds'];
    final ids = rawIds is List
        ? rawIds.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    return CourseFolder(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF3B82F6,
      courseIds: ids,
    );
  }
}
