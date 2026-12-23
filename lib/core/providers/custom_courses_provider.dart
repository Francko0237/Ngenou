import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/database_helper.dart';
import '../models/course_folder.dart';
import '../models/custom_course_package.dart';
import '../../modules/custom_course_module.dart';
import '../../modules/modules_registry.dart';
import '../../app.dart';
import '../services/auth_service.dart';
import '../services/badge_service.dart';
import '../services/teacher_courses_service.dart';

class CustomCoursesProvider with ChangeNotifier {
  static const String _hiddenBuiltinKey = 'ngenou_hidden_builtin_courses_v1';
  static const String _foldersKey = 'ngenou_course_folders_v1';

  final DatabaseHelper _db = DatabaseHelper.instance;
  final List<CustomCourseModule> _modules = [];
  final Set<String> _hiddenBuiltinIds = {};
  final List<CourseFolder> _folders = [];
  bool _loaded = false;

  List<CustomCourseModule> get modules => List.unmodifiable(_modules);
  Set<String> get hiddenBuiltinIds => Set.unmodifiable(_hiddenBuiltinIds);
  List<CourseFolder> get folders => List.unmodifiable(_folders);
  bool get isLoaded => _loaded;

  String? folderIdForCourse(String courseId) {
    for (final folder in _folders) {
      if (folder.courseIds.contains(courseId)) return folder.id;
    }
    return null;
  }

  Future<void> _saveHiddenBuiltins({bool syncCloud = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_hiddenBuiltinKey, _hiddenBuiltinIds.toList());
    if (syncCloud) {
      _pushFoldersToCloud();
    }
  }

  Future<void> _saveFolders({bool syncCloud = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _foldersKey,
      jsonEncode(_folders.map((f) => f.toJson()).toList()),
    );
    if (syncCloud) {
      _pushFoldersToCloud();
    }
  }

  Future<void> _pushFoldersToCloud() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    final serializedFolders = _folders.map((f) => f.toJson()).toList();
    final hiddenList = _hiddenBuiltinIds.toList();
    final client = Supabase.instance.client;

    try {
      await client
          .from('user_course_folders')
          .upsert({
            'user_id': user.id,
            'folders': serializedFolders,
            'hidden_builtin_ids': hiddenList,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .timeout(const Duration(seconds: 5));
      return;
    } catch (_) {
      // Fallback automatique si la table user_course_folders n'est pas encore créée :
      // persiste la structure dans les métadonnées Auth utilisateur.
    }

    try {
      await client.auth
          .updateUser(
            UserAttributes(
              data: {
                'course_folders': serializedFolders,
                'hidden_builtin_courses': hiddenList,
              },
            ),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> syncFoldersWithCloud() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    final client = Supabase.instance.client;

    List<CourseFolder>? remoteFolders;
    Set<String>? remoteHidden;
    bool fetchedFromCloud = false;

    try {
      final row = await client
          .from('user_course_folders')
          .select('folders, hidden_builtin_ids')
          .eq('user_id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      if (row != null) {
        fetchedFromCloud = true;
        final rawF = row['folders'];
        if (rawF is List) {
          remoteFolders = rawF
              .whereType<Map>()
              .map(
                (item) => CourseFolder.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .where((f) => f.id.isNotEmpty && f.name.isNotEmpty)
              .toList();
        }
        final rawH = row['hidden_builtin_ids'];
        if (rawH is List) {
          remoteHidden = rawH
              .map((e) => e.toString())
              .where(ModulesRegistry.isBuiltinMatiere)
              .toSet();
        }
      }
    } catch (_) {
      // Fallback lecture depuis les métadonnées Auth utilisateur
      final meta = user.userMetadata;
      if (meta != null) {
        final rawF = meta['course_folders'];
        if (rawF is List) {
          fetchedFromCloud = true;
          remoteFolders = rawF
              .whereType<Map>()
              .map(
                (item) => CourseFolder.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .where((f) => f.id.isNotEmpty && f.name.isNotEmpty)
              .toList();
        }
        final rawH = meta['hidden_builtin_courses'];
        if (rawH is List) {
          fetchedFromCloud = true;
          remoteHidden = rawH
              .map((e) => e.toString())
              .where(ModulesRegistry.isBuiltinMatiere)
              .toSet();
        }
      }
    }

    if (!fetchedFromCloud) {
      // Si l'utilisateur a déjà des dossiers en local et rien en cloud, on les pousse
      if (_folders.isNotEmpty || _hiddenBuiltinIds.isNotEmpty) {
        await _pushFoldersToCloud();
      }
      return;
    }

    bool changed = false;
    if (remoteFolders != null &&
        (remoteFolders.isNotEmpty || _folders.isEmpty)) {
      _folders
        ..clear()
        ..addAll(remoteFolders);
      await _saveFolders(syncCloud: false);
      changed = true;
    } else if (_folders.isNotEmpty &&
        (remoteFolders == null || remoteFolders.isEmpty)) {
      await _pushFoldersToCloud();
    }

    if (remoteHidden != null &&
        (remoteHidden.isNotEmpty || _hiddenBuiltinIds.isEmpty)) {
      _hiddenBuiltinIds
        ..clear()
        ..addAll(remoteHidden);
      ModulesRegistry.setHiddenBuiltinIds(_hiddenBuiltinIds);
      await _saveHiddenBuiltins(syncCloud: false);
      changed = true;
    }

    if (changed) notifyListeners();
  }

  Future<void> loadCustomCourses() async {
    final prefs = await SharedPreferences.getInstance();
    final savedHidden = prefs.getStringList(_hiddenBuiltinKey) ?? const [];
    _hiddenBuiltinIds
      ..clear()
      ..addAll(savedHidden.where(ModulesRegistry.isBuiltinMatiere));
    ModulesRegistry.setHiddenBuiltinIds(_hiddenBuiltinIds);

    final rawFolders = prefs.getString(_foldersKey);
    _folders.clear();
    if (rawFolders != null && rawFolders.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFolders);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final folder = CourseFolder.fromJson(item);
              if (folder.id.isNotEmpty && folder.name.isNotEmpty) {
                _folders.add(folder);
              }
            }
          }
        }
      } catch (_) {}
    }

    await TeacherCoursesService.loadPublicMatiereIds();
    final packages = await _db.getAllCustomCourses();
    final newModules = <CustomCourseModule>[];
    for (final pkg in packages) {
      var actualPkg = pkg;
      if (TeacherCoursesService.isPublicMatiere(pkg.matiere.id) && !pkg.meta.isPublic) {
        actualPkg = CustomCoursePackage(
          schemaVersionValue: pkg.schemaVersionValue,
          meta: pkg.meta.copyWith(isPublic: true),
          matiere: pkg.matiere,
          notions: pkg.notions,
          lecons: pkg.lecons,
          exercices: pkg.exercices,
        );
        _db.insertCustomCourse(actualPkg);
      }
      newModules.add(CustomCourseModule(actualPkg));
    }
    _modules
      ..clear()
      ..addAll(newModules);
    ModulesRegistry.clearCustomModules();
    for (final m in newModules) {
      ModulesRegistry.registerCustomModule(m);
    }
    _loaded = true;
    notifyListeners();
    // Synchronisation cloud non bloquante de la structure des dossiers
    syncFoldersWithCloud();
  }

  Future<String?> importCourse(CustomCoursePackage package, {bool triggerBadges = true}) async {
    if (_modules.any((m) => m.matiere.id == package.matiere.id)) {
      return 'Un cours avec cet identifiant existe déjà.';
    }
    if (package.meta.isPublic) {
      TeacherCoursesService.markAsPublic(package.matiere.id);
    }
    await _db.insertCustomCourse(package);
    final module = CustomCourseModule(package);
    _modules.add(module);
    ModulesRegistry.registerCustomModule(module);
    notifyListeners();

    if (triggerBadges) {
      final context = rootNavigatorKey.currentContext;
      if (context != null && context.mounted) {
        Future.microtask(() {
          if (context.mounted) {
            BadgeService.instance.checkAndUnlock(context);
          }
        });
      }
    }

    return null;
  }

  Future<void> deleteCourse(String matiereId) async {
    await _db.deleteCustomCourse(matiereId);
    _modules.removeWhere((m) => m.matiere.id == matiereId);
    ModulesRegistry.unregisterCustomModule(matiereId);
    final changed = _removeCourseFromFoldersInMemory(matiereId);
    if (changed) {
      await _saveFolders();
    }
    notifyListeners();
  }

  Future<void> hideBuiltinCourse(String matiereId) async {
    if (!ModulesRegistry.isBuiltinMatiere(matiereId)) return;
    _hiddenBuiltinIds.add(matiereId);
    ModulesRegistry.setHiddenBuiltinIds(_hiddenBuiltinIds);
    final changed = _removeCourseFromFoldersInMemory(matiereId);
    await _saveHiddenBuiltins();
    if (changed) {
      await _saveFolders();
    }
    notifyListeners();
  }

  Future<void> restoreBuiltinCourses() async {
    _hiddenBuiltinIds.clear();
    ModulesRegistry.setHiddenBuiltinIds(_hiddenBuiltinIds);
    await _saveHiddenBuiltins();
    notifyListeners();
  }

  Future<CourseFolder> createFolder({
    required String name,
    required int colorValue,
  }) async {
    final trimmed = name.trim();
    final folder = CourseFolder(
      id: 'folder_${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      colorValue: colorValue,
    );
    _folders.add(folder);
    await _saveFolders();
    notifyListeners();
    return folder;
  }

  Future<void> renameFolder(
    String folderId, {
    required String name,
    int? colorValue,
  }) async {
    final idx = _folders.indexWhere((f) => f.id == folderId);
    if (idx == -1) return;
    _folders[idx] = _folders[idx].copyWith(
      name: name.trim(),
      colorValue: colorValue,
    );
    await _saveFolders();
    notifyListeners();
  }

  Future<void> deleteFolder(
    String folderId, {
    bool deleteCourses = false,
  }) async {
    final idx = _folders.indexWhere((f) => f.id == folderId);
    if (idx == -1) return;

    final folder = _folders[idx];
    bool hiddenChanged = false;

    if (deleteCourses && folder.courseIds.isNotEmpty) {
      final idsToDelete = List<String>.from(folder.courseIds);
      for (final courseId in idsToDelete) {
        if (ModulesRegistry.isBuiltinMatiere(courseId)) {
          _hiddenBuiltinIds.add(courseId);
          hiddenChanged = true;
        } else {
          await _db.deleteCustomCourse(courseId);
          _modules.removeWhere((m) => m.matiere.id == courseId);
          ModulesRegistry.unregisterCustomModule(courseId);
        }
      }
      if (hiddenChanged) {
        ModulesRegistry.setHiddenBuiltinIds(_hiddenBuiltinIds);
        await _saveHiddenBuiltins(syncCloud: false);
      }
    }

    _folders.removeAt(idx);
    await _saveFolders(syncCloud: true);
    notifyListeners();
  }

  Future<void> moveCourseToFolder(
    String courseId,
    String? targetFolderId,
  ) async {
    bool changed = _removeCourseFromFoldersInMemory(courseId);
    if (targetFolderId != null) {
      final idx = _folders.indexWhere((f) => f.id == targetFolderId);
      if (idx != -1 && !_folders[idx].courseIds.contains(courseId)) {
        final nextIds = List<String>.from(_folders[idx].courseIds)
          ..add(courseId);
        _folders[idx] = _folders[idx].copyWith(courseIds: nextIds);
        changed = true;
      }
    }
    if (changed) {
      await _saveFolders();
      notifyListeners();
    }
  }

  bool _removeCourseFromFoldersInMemory(String courseId) {
    bool changed = false;
    for (int i = 0; i < _folders.length; i++) {
      final f = _folders[i];
      if (f.courseIds.contains(courseId)) {
        final next = f.courseIds.where((id) => id != courseId).toList();
        _folders[i] = f.copyWith(courseIds: next);
        changed = true;
      }
    }
    return changed;
  }

  Future<void> updateCourseInfo(
    String matiereId,
    String nom,
    String description,
  ) async {
    await _db.updateCustomCourseMeta(matiereId, nom, description);
    await loadCustomCourses();
  }

  /// Sauvegarde un package modifié complet (contenu des leçons, chapitres, etc.)
  Future<String?> saveEditedPackage(
    CustomCoursePackage package, {
    String? teacherCourseId, // ID Supabase si l'enseignant veut sync distante
  }) async {
    try {
      await _db.insertCustomCourse(package); // replace via conflictAlgorithm
      if (teacherCourseId != null) {
        await TeacherCoursesService.updateCourse(
          courseId: teacherCourseId,
          package: package,
        );
      }
      await loadCustomCourses();
      return null;
    } catch (e) {
      return 'Erreur lors de la sauvegarde : $e';
    }
  }

  bool isCustomMatiere(String matiereId) =>
      matiereId.startsWith('custom_') ||
      _modules.any((m) => m.matiere.id == matiereId);
}
