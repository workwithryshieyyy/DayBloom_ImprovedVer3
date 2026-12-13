import 'package:flutter_test/flutter_test.dart';
import '../lib/logic.dart';
import '../lib/validators.dart';

Activity makeActivity({
  required int id,
  required int start,
  required int end,
  int? taskId,
  bool fixed = false,
  bool essential = true,
}) =>
    Activity({
      'id': id,
      'title': 'Activity $id',
      'category': 'Personal',
      'date': dateKey(DateTime.now()),
      'start_min': start,
      'end_min': end,
      'fixed': fixed ? 1 : 0,
      'essential': essential ? 1 : 0,
      'repeat': 'none',
      'task_id': taskId,
    });

void main() {
  final currentDate = dateKey(DateTime.now());
  group('time-block status', () {
    final today = DateTime.now();
    final date = dateKey(today);
    final block = makeActivity(id: 1, start: 10 * 60, end: 11 * 60);
    DateTime at(int hour, int minute) =>
        DateTime(today.year, today.month, today.day, hour, minute);

    test('shows Upcoming before the block begins', () {
      expect(blockStatus(block, date, at(9, 0), null), 'Upcoming');
    });
    test('shows Happening now during the block', () {
      expect(blockStatus(block, date, at(10, 20), null), 'Happening now');
    });
    test('shows Missed after the block ends unless marked done', () {
      expect(blockStatus(block, date, at(11, 1), null), 'Missed');
      expect(blockStatus(block, date, at(11, 1), {'status': 'done'}), 'Done');
    });
  });

  group('weekly recurrence', () {
    test('activity repeats only on selected weekdays', () {
      final row = {
        'id': 44,
        'title': 'Study',
        'category': 'School',
        'date': '2026-12-01', // Tuesday
        'start_min': 600,
        'end_min': 660,
        'fixed': 0,
        'essential': 1,
        'repeat': 'weekly',
        'repeat_days': '1,3,5', // Monday, Wednesday, Friday
      };
      expect(occursOn(row, '2026-12-02'), isTrue);
      expect(occursOn(row, '2026-12-04'), isTrue);
      expect(occursOn(row, '2026-12-03'), isFalse);
    });

    test('legacy weekly activity without selected days uses its original weekday', () {
      final row = {
        'date': '2026-12-01', // Tuesday
        'repeat': 'weekly',
        'repeat_days': '',
      };
      expect(occursOn(row, '2026-12-08'), isTrue);
      expect(occursOn(row, '2026-12-09'), isFalse);
    });
  });

  group('daily plan and Rescue My Day', () {
    test('counts a linked task and its scheduled block only once', () {
      final progress = todayPlanProgress(
        date: currentDate,
        tasks: [
          {
            'id': 7,
            'done': 0,
            'deadline': currentDate,
          }
        ],
        activities: [makeActivity(id: 1, start: 600, end: 660, taskId: 7)],
        checkins: {1: {'status': 'done'}},
      );
      expect(progress.total, 1);
      expect(progress.done, 1);
    });

    test('unrelated pending tasks are excluded from today’s Bloom plan', () {
      final progress = todayPlanProgress(
        date: currentDate,
        tasks: [
          {'id': 21, 'done': 0, 'deadline': null},
        ],
        activities: [],
        checkins: {},
      );
      expect(progress.total, 0);
      expect(progress.done, 0);
    });


    test('recurring task is due only on selected weekdays', () {
      final task = {
        'id': 9, 'repeat': 'weekly', 'repeat_start': '2026-12-01',
        'repeat_days': '1,3,5', 'deadline': null, 'done': 0,
      };
      expect(taskOccursOn(task, '2026-12-02'), isTrue);
      expect(taskOccursOn(task, '2026-12-04'), isTrue);
      expect(taskOccursOn(task, '2026-12-03'), isFalse);
    });

    test('a one-time task with a scheduled calendar date is part of that day plan', () {
      final task = {
        'id': 10, 'repeat': 'none', 'deadline': null,
        'scheduled_date': '2026-12-05', 'done': 0,
      };
      expect(taskOccursOn(task, '2026-12-05'), isTrue);
      expect(taskOccursOn(task, '2026-12-06'), isFalse);
    });

    test('an unfinished time block does not count as completed', () {
      final progress = todayPlanProgress(
        date: currentDate,
        tasks: [],
        activities: [makeActivity(id: 2, start: 600, end: 660)],
        checkins: {},
      );
      expect(progress.done, 0);
      expect(progress.total, 1);
    });

    test('Rescue protects ongoing and manually protected blocks', () {
      final ongoing = makeActivity(id: 1, start: 60, end: 120);
      final protectedBlock = makeActivity(id: 2, start: 130, end: 180);
      final flexible = makeActivity(id: 4, start: 130, end: 180);
      final result = rescue(
        [ongoing, protectedBlock, flexible],
        90,
        30,
        300,
        protectedActivityIds: {2},
      );
      expect(result.firstWhere((item) => item.activity.id == 1).action, 'keep');
      expect(result.firstWhere((item) => item.activity.id == 2).action, 'keep');
      expect(result.firstWhere((item) => item.activity.id == 4).action, isNot('keep'));
    });

  });
}
