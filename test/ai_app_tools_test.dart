import 'package:flutter_test/flutter_test.dart';
import 'package:ngenou/core/models/study_task.dart';
import 'package:ngenou/core/models/task_priority.dart';
import 'package:ngenou/core/services/ai_app_tools_registry.dart';

void main() {
  group('AiAppToolsRegistry declarations & status keys', () {
    test('declares exactly 8 valid OpenAI/DeepSeek function tools', () {
      const tools = AiAppToolsRegistry.toolDeclarations;
      expect(tools.length, 8);

      final names = <String>{};
      for (final tool in tools) {
        expect(tool['type'], 'function');
        final fn = tool['function'] as Map<String, dynamic>;
        final name = fn['name'] as String;
        expect(name.isNotEmpty, isTrue);
        expect(names.add(name), isTrue, reason: 'Duplicate tool name: $name');
        expect((fn['description'] as String).isNotEmpty, isTrue);
        final params = fn['parameters'] as Map<String, dynamic>;
        expect(params['type'], 'object');
      }

      expect(names, {
        'get_schedule',
        'get_free_slots',
        'get_progression',
        'get_course_outline',
        'get_lesson_content',
        'get_projects',
        'get_daily_challenges',
        'propose_schedule_tasks',
      });
    });

    test('maps every declared tool to a specific ai_chat.tool_* key', () {
      for (final tool in AiAppToolsRegistry.toolDeclarations) {
        final name = (tool['function'] as Map<String, dynamic>)['name'] as String;
        final key = AiAppToolsRegistry.statusLocalizationKeyForTool(name);
        expect(
          key.startsWith('ai_chat.tool_'),
          isTrue,
          reason: 'Unexpected status key for $name: $key',
        );
      }
    });
  });

  group('AiAppToolsRegistry.computeFreeSlots', () {
    test('merges overlapping busy blocks and computes accurate free slots', () {
      final slots = AiAppToolsRegistry.computeFreeSlots(
        busyIntervals: [
          (startMin: 8 * 60, endMin: 10 * 60),
          (startMin: 9 * 60 + 30, endMin: 12 * 60), // chevauche le précédent
          (startMin: 14 * 60, endMin: 15 * 60 + 30),
        ],
        dayStartMin: 7 * 60,
        dayEndMin: 18 * 60,
        minDurationMin: 30,
      );

      expect(slots.length, 3);
      expect(slots[0], (start: '07:00', end: '08:00', minutes: 60));
      expect(slots[1], (start: '12:00', end: '14:00', minutes: 120));
      expect(slots[2], (start: '15:30', end: '18:00', minutes: 150));
    });

    test('filters out gaps shorter than minDurationMin', () {
      final slots = AiAppToolsRegistry.computeFreeSlots(
        busyIntervals: [
          (startMin: 7 * 60, endMin: 9 * 60),
          (startMin: 9 * 60 + 20, endMin: 12 * 60), // trou de 20 min seulement
        ],
        dayStartMin: 7 * 60,
        dayEndMin: 12 * 60,
        minDurationMin: 30,
      );

      expect(slots, isEmpty);
    });

    test('returns empty list when day is completely booked', () {
      final slots = AiAppToolsRegistry.computeFreeSlots(
        busyIntervals: [
          (startMin: 6 * 60, endMin: 23 * 60),
        ],
        dayStartMin: 7 * 60,
        dayEndMin: 22 * 60,
      );

      expect(slots, isEmpty);
    });
  });

  group('AiAppToolsRegistry.parseScheduleProposalArgs', () {
    test('parses valid multi-task proposal, clamps duration, matches subject & detects overlap', () {
      final existing = [
        StudyTask(
          id: 't1',
          scheduleId: StudyTask.manualScheduleId,
          matiereId: 'maths',
          matiereNom: 'Mathématiques',
          title: 'Physique',
          scheduledAt: DateTime(2026, 12, 31, 16, 0),
          durationMinutes: 60,
        ),
      ];

      final proposal = AiAppToolsRegistry.parseScheduleProposalArgs(
        {
          'plan_title': 'Plan de révision express',
          'tasks': [
            {
              'title': 'Réviser les équations',
              'date': '2026-12-31',
              'start_time': '16:30',
              'duration_minutes': 45,
              'priority': 'urgent',
              'subject_name': 'math',
            },
            {
              'title': 'Vocabulaire anglais',
              'date': '2027-01-01',
              'start_time': '09:00',
              'duration_minutes': 500, // doit être borné à 180
              'priority': 'normal',
              'subject_name': 'Anglais',
            },
          ],
        },
        availableSubjects: [
          (id: 'maths', name: 'Mathématiques'),
          (id: 'en', name: 'Anglais'),
        ],
        existingTasks: existing,
      );

      expect(proposal, isNotNull);
      expect(proposal!.planTitle, 'Plan de révision express');
      expect(proposal.tasks.length, 2);

      final first = proposal.tasks[0];
      expect(first.matiereId, 'maths');
      expect(first.matiereNom, 'Mathématiques');
      expect(first.priority, TaskPriority.urgent);
      expect(first.durationMinutes, 45);
      expect(first.hasOverlapWarning, isTrue);

      final second = proposal.tasks[1];
      expect(second.matiereId, 'en');
      expect(second.durationMinutes, 180);
      expect(second.hasOverlapWarning, isFalse);
    });

    test('returns null on empty or malformed tasks payload', () {
      expect(AiAppToolsRegistry.parseScheduleProposalArgs({}), isNull);
      expect(
        AiAppToolsRegistry.parseScheduleProposalArgs({
          'plan_title': 'Bad',
          'tasks': [
            {'title': '', 'date': 'not-a-date', 'start_time': '99:99'},
          ],
        }),
        isNull,
      );
    });
  });
}
