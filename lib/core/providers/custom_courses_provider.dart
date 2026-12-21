import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/course_folder.dart';
import '../models/custom_course_package.dart';
import '../../modules/custom_course_module.dart';
import '../../modules/modules_registry.dart';
import '../../app.dart';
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

  Future<void> _saveHiddenBuiltins() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_hiddenBuiltinKey, _hiddenBuiltinIds.toList());
  }

  Future<void> _saveFolders() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _foldersKey,
      jsonEncode(_folders.map((f) => f.toJson()).toList()),
    );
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

  Future<void> deleteFolder(String folderId) async {
    final before = _folders.length;
    _folders.removeWhere((f) => f.id == folderId);
    if (_folders.length != before) {
      await _saveFolders();
      notifyListeners();
    }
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
