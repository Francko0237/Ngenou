import '../localization/app_l10n.dart';

enum ScheduleActivityType {
  study,
  sleep,
  breakTime,
  distraction,
  meal,
  occupied,
  other;

  String get label => switch (this) {
        ScheduleActivityType.study => AppL10n.tr('schedule.activity_study'),
        ScheduleActivityType.sleep => AppL10n.tr('schedule.activity_sleep'),
        ScheduleActivityType.breakTime => AppL10n.tr('schedule.activity_break'),
        ScheduleActivityType.distraction => AppL10n.tr('schedule.activity_distraction'),
        ScheduleActivityType.meal => AppL10n.tr('schedule.activity_meal'),
        ScheduleActivityType.occupied => AppL10n.tr('schedule.activity_occupied'),
        ScheduleActivityType.other => AppL10n.tr('schedule.activity_other'),
      };

  bool get triggersAlarm => this == ScheduleActivityType.study;

  bool get canComplete => this == ScheduleActivityType.study;

  static ScheduleActivityType fromString(String? value) =>
      ScheduleActivityType.values.firstWhere(
        (t) => t.name == value,
        orElse: () => ScheduleActivityType.study,
      );
}
