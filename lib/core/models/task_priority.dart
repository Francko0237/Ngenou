import '../localization/app_l10n.dart';

enum TaskPriority {
  normal,
  urgent;

  String get label => switch (this) {
        TaskPriority.normal => AppL10n.tr('tasks.priority_normal'),
        TaskPriority.urgent => AppL10n.tr('tasks.priority_urgent'),
      };

  static TaskPriority fromString(String? value) =>
      TaskPriority.values.firstWhere(
        (p) => p.name == value,
        orElse: () => TaskPriority.normal,
      );
}

enum TaskHistoryFilter {
  all,
  completed,
  cancelled;

  String get label => switch (this) {
        TaskHistoryFilter.all => AppL10n.tr('tasks.filter_all'),
        TaskHistoryFilter.completed => AppL10n.tr('tasks.filter_completed'),
        TaskHistoryFilter.cancelled => AppL10n.tr('tasks.filter_cancelled'),
      };
}
