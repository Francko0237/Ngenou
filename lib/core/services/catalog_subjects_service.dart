import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import 'auth_service.dart';
import 'smart_cache.dart';
import 'teacher_courses_service.dart';

/// Taxonomie officielle des classes par niveau scolaire.
class CatalogTaxonomy {
  CatalogTaxonomy._();

  static const Map<String, List<String>> classesByLevel = {
    'primaire': ['SIL', 'CP', 'CE1', 'CE2', 'CM1', 'CM2'],
    'secondaire': ['6ème', '5ème', '4ème', '3ème', '2nde', '1ère', 'Terminale'],
    'superieur': ['Licence 1', 'Licence 2', 'Licence 3', 'Master'],
  };

  static List<String> get allClasses => [
    ...classesByLevel['primaire']!,
    ...classesByLevel['secondaire']!,
    ...classesByLevel['superieur']!,
  ];

  static String levelForClass(String classe) {
    for (final entry in classesByLevel.entries) {
      if (entry.value.contains(classe)) return entry.key;
    }
    return 'secondaire';
  }

  /// Libellé localisé d'une classe sans modifier la clé DB sous-jacente.
  static String displayLabel(String classe, {String? langCode}) {
    final key = 'catalog_classes.$classe';
    if (langCode != null && AppL10n.isLoaded) {
      final res = AppL10n.trForCode(key, langCode);
      return res == key ? classe : res;
    }
    return AppL10n.trOr(key, classe);
  }
}

class CatalogSubject {
  final String id;
  final String name;
  final String slug;
  final String description;
  final String iconKey;
  final String colorHex;
  final List<String> classes;
  final List<String> schoolLevels;
  final bool isActive;

  const CatalogSubject({
    required this.id,
    required this.name,
    required this.slug,
    required this.description,
    required this.iconKey,
    required this.colorHex,
    required this.classes,
    required this.schoolLevels,
    required this.isActive,
  });

  factory CatalogSubject.fromJson(Map<String, dynamic> map) {
    List<String> toStringList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return const [];
    }

    return CatalogSubject(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      slug: map['slug']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      iconKey: map['icon_key']?.toString() ?? 'book',
      colorHex: map['color_hex']?.toString() ?? '#3B82F6',
      classes: toStringList(map['classes']),
      schoolLevels: toStringList(map['school_levels']),
      isActive: map['is_active'] != false,
    );
  }
}

class CatalogSubjectRequest {
  final String id;
  final String requesterId;
  final String requesterName;
  final String subjectName;
  final String description;
  final String iconKey;
  final String colorHex;
  final List<String> requestedClasses;
  final bool isMultiClass;
  final String status; // pending | approved | rejected
  final String? reviewNote;
  final DateTime createdAt;

  const CatalogSubjectRequest({
    required this.id,
    required this.requesterId,
    required this.requesterName,
    required this.subjectName,
    required this.description,
    required this.iconKey,
    required this.colorHex,
    required this.requestedClasses,
    required this.isMultiClass,
    required this.status,
    this.reviewNote,
    required this.createdAt,
  });

  factory CatalogSubjectRequest.fromJson(Map<String, dynamic> map) {
    final classes = (map['requested_classes'] is List)
        ? (map['requested_classes'] as List).map((e) => e.toString()).toList()
        : <String>[];
    return CatalogSubjectRequest(
      id: map['id']?.toString() ?? '',
      requesterId: map['requester_id']?.toString() ?? '',
      requesterName: map['requester_name']?.toString() ?? 'Enseignant',
      subjectName: map['subject_name']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      iconKey: map['icon_key']?.toString() ?? 'book',
      colorHex: map['color_hex']?.toString() ?? '#3B82F6',
      requestedClasses: classes,
      isMultiClass: map['is_multi_class'] == true || classes.length > 1,
      status: map['status']?.toString() ?? 'pending',
      reviewNote: map['review_note']?.toString(),
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class CatalogSubjectsService {
  CatalogSubjectsService._();

  static final SupabaseClient _client = Supabase.instance.client;
  static List<CatalogSubject> _cache = const [];

  static Future<List<CatalogSubject>> fetchSubjects({
    String? schoolLevel,
    String? classe,
    bool forceRefresh = false,
  }) async {
    try {
      if (_cache.isEmpty || forceRefresh) {
        final rows = await _client
            .from('catalog_subjects')
            .select('*')
            .eq('is_active', true)
            .order('name', ascending: true);
        _cache = (rows as List)
            .map((e) => CatalogSubject.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {
      // Fallback cache
    }

    return _cache.where((s) {
      if (classe != null && classe.trim().isNotEmpty && classe != 'all') {
        if (!s.classes.contains(classe.trim())) return false;
      } else if (schoolLevel != null &&
          schoolLevel.trim().isNotEmpty &&
          schoolLevel != 'all') {
        final lvl = schoolLevel.toLowerCase();
        final norm = (lvl == 'college' || lvl == 'lycee') ? 'secondaire' : lvl;
        if (!s.schoolLevels.contains(norm)) return false;
      }
      return true;
    }).toList();
  }

  static Future<CatalogSubjectRequest> submitSubjectRequest({
    required String subjectName,
    String description = '',
    String iconKey = 'book',
    String colorHex = '#3B82F6',
    required List<String> requestedClasses,
    required bool isMultiClass,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception('Vous devez être connecté pour proposer une matière.');
    }
    if (subjectName.trim().isEmpty) {
      throw Exception('Veuillez indiquer le nom de la matière.');
    }
    if (requestedClasses.isEmpty) {
      throw Exception('Veuillez sélectionner au moins une classe.');
    }
    final name = await AuthService.getUsername();
    final inserted = await _client
        .from('catalog_subject_requests')
        .insert({
          'requester_id': user.id,
          'requester_name': name,
          'subject_name': subjectName.trim(),
          'description': description.trim(),
          'icon_key': iconKey,
          'color_hex': colorHex,
          'requested_classes': requestedClasses,
          'is_multi_class': isMultiClass || requestedClasses.length > 1,
          'status': 'pending',
        })
        .select()
        .single();
    return CatalogSubjectRequest.fromJson(
      Map<String, dynamic>.from(inserted as Map),
    );
  }

  /// Récupère les propositions de matières en attente de l'enseignant connecté.
  static Future<List<CatalogSubjectRequest>> fetchMyPendingRequests({
    String? classe,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) return const [];
    try {
      final rows = await _client
          .from('catalog_subject_requests')
          .select('*')
          .eq('requester_id', user.id)
          .eq('status', 'pending')
          .order('created_at', ascending: false);
      final list = (rows as List)
          .map(
            (e) => CatalogSubjectRequest.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
      if (classe != null && classe.trim().isNotEmpty && classe != 'all') {
        final target = classe.trim().toLowerCase();
        return list
            .where(
              (r) => r.requestedClasses.any(
                (cls) => cls.trim().toLowerCase() == target,
              ),
            )
            .toList();
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<CatalogSubjectRequest>> fetchRequestsForAdmin({
    String? status,
  }) async {
    var query = _client.from('catalog_subject_requests').select('*');
    if (status != null && status.isNotEmpty) {
      query = query.eq('status', status);
    }
    final rows = await query.order('created_at', ascending: false);
    return (rows as List)
        .map(
          (e) => CatalogSubjectRequest.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  static Future<int> fetchPendingCountForAdmin() async {
    try {
      final rows = await _client
          .from('catalog_subject_requests')
          .select('id')
          .eq('status', 'pending');
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> reviewRequest({
    required String requestId,
    required bool approve,
    String? finalName,
    List<String>? finalClasses,
    String? note,
  }) async {
    await _client.rpc(
      'review_catalog_subject_request',
      params: {
        'p_request_id': requestId,
        'p_approve': approve,
        'p_final_name': finalName,
        'p_final_classes': finalClasses,
        'p_note': note,
      },
    );
    _cache = const [];
    SmartCache.instance.invalidatePrefix('courses:');
    SmartCache.instance.invalidatePrefix('profiles:teacher_courses:');
    TeacherCoursesService.notifyCoursesChanged();
  }
}
