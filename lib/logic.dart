import 'validators.dart';

class Activity {
  Activity(this.row, {String? title, String? category, int? start, int? end, int? fixed, int? essential, String? alternative})
      : title = title ?? row['title'] as String,
        category = category ?? row['category'] as String,
        start = start ?? row['start_min'] as int,
        end = end ?? row['end_min'] as int,
        fixedOverride = fixed,
        essentialOverride = essential,
        alternativeOverride = alternative,
        changed = title != null || category != null || start != null || end != null || fixed != null || essential != null || alternative != null;

  final Map<String, Object?> row;
  final String title;
  final String category;
  final int start;
  final int end;
  final int? fixedOverride;
  final int? essentialOverride;
  final String? alternativeOverride;
  final bool changed;

  int get id => row['id'] as int;
  int? get taskId => row['task_id'] as int?;
  String get repeat => row['repeat'] as String;
  Set<int> get repeatDays {
    final raw = (row['repeat_days'] as String?) ?? '';
    if (raw.trim().isEmpty) return {DateTime.parse(row['date'] as String).weekday};
    return raw.split(',').where((v) => v.trim().isNotEmpty).map(int.parse).toSet();
  }
  bool get fixed => (fixedOverride ?? row['fixed'] as int) == 1;
  bool get essential => (essentialOverride ?? row['essential'] as int) == 1;
  String get alternative => alternativeOverride ?? (row['alternative'] as String?) ?? '';
  String get timeRange => '${clock(start)} - ${clock(end)}';
}

String blockStatus(
    Activity activity, String date, DateTime now, Map<String, Object?>? checkin) {
  if (checkin?['status'] == 'done') return 'Done';
  final day = DateTime.parse(date);
  final start = DateTime(day.year, day.month, day.day, activity.start ~/ 60,
      activity.start % 60);
  final end = DateTime(day.year, day.month, day.day, activity.end ~/ 60,
      activity.end % 60);
  if (now.isBefore(start)) return 'Upcoming';
  if (now.isBefore(end)) return 'Happening now';
  return 'Missed';
}

/// Number of consecutive days (ending today or yesterday) with a meaningful win.
int streak(Set<String> doneDates, DateTime today) {
  var day = DateTime(today.year, today.month, today.day);
  if (!doneDates.contains(dateKey(day))) {
    day = DateTime(day.year, day.month, day.day - 1);
  }
  var count = 0;
  while (doneDates.contains(dateKey(day))) {
    count++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return count;
}

String clock(int minutes) {
  final h = (minutes ~/ 60) % 24;
  final m = (minutes % 60).toString().padLeft(2, '0');
  return '${h % 12 == 0 ? 12 : h % 12}:$m ${h < 12 ? 'AM' : 'PM'}';
}

String nextDay(String date) {
  final d = DateTime.parse(date);
  return dateKey(DateTime(d.year, d.month, d.day + 1));
}

bool occursOn(Map<String, Object?> row, String date) {
  final first = row['date'] as String;
  if (first == date) return true;
  if (date.compareTo(first) < 0) return false;
  if (row['repeat'] == 'daily') return true;
  if (row['repeat'] != 'weekly') return false;
  final rawDays = (row['repeat_days'] as String?) ?? '';
  final selectedDays = rawDays.trim().isEmpty
      ? <int>{DateTime.parse(first).weekday}
      : rawDays.split(',').where((v) => v.trim().isNotEmpty).map(int.parse).toSet();
  return selectedDays.contains(DateTime.parse(date).weekday);
}

List<Activity> buildDay(List<Map<String, Object?>> rows,
    List<Map<String, Object?>> changes, String date) {
  final result = <Activity>[];
  for (final row in rows) {
    if (!occursOn(row, date)) continue;
    final matches = changes.where((c) => c['activity_id'] == row['id']);
    if (matches.isEmpty) {
      result.add(Activity(row));
      continue;
    }
    final c = matches.first;
    if (c['skipped'] == 1) continue;
    result.add(Activity(row,
        title: c['title'] as String?,
        category: c['category'] as String?,
        start: c['start_min'] as int?,
        end: c['end_min'] as int?,
        fixed: c['fixed'] as int?,
        essential: c['essential'] as int?,
        alternative: c['alternative'] as String?));
  }
  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}

List<Activity> overlapping(List<Activity> day, int start, int end, int? ignoreId) =>
    day.where((a) => a.id != ignoreId && start < a.end && end > a.start).toList();

/// Count tasks due today and scheduled blocks marked complete.
class TodayPlanProgress {
  const TodayPlanProgress(this.done, this.pending);
  final int done;
  final int pending;
  int get total => done + pending;
}

bool taskOccursOn(Map<String, Object?> task, String date) {
  final repeat = (task['repeat'] as String?) ?? 'none';
  if (repeat == 'none') {
    return task['deadline'] == date || task['scheduled_date'] == date;
  }
  final start = (task['repeat_start'] as String?) ?? date;
  if (date.compareTo(start) < 0) return false;
  if (repeat == 'daily') return true;
  if (repeat != 'weekly') return false;
  final raw = (task['repeat_days'] as String?) ?? '';
  final days = raw.isEmpty
      ? <int>{DateTime.parse(start).weekday}
      : raw.split(',').where((v) => v.trim().isNotEmpty).map(int.parse).toSet();
  return days.contains(DateTime.parse(date).weekday);
}

TodayPlanProgress todayPlanProgress({
  required String date,
  required List<Map<String, Object?>> tasks,
  required List<Activity> activities,
  required Map<int, Map<String, Object?>> checkins,
}) {
  final plan = <String, bool>{};
  for (final task in tasks) {
    if (taskOccursOn(task, date)) {
      plan['task:${task['id']}'] = task['done'] == 1;
    }
  }
  for (final activity in activities) {
    final status = checkins[activity.id]?['status'];
    // A linked task and its Calendar block are one piece of work, not two
    // separate items in the daily progress total.
    final key = activity.taskId == null
        ? 'activity:${activity.id}'
        : 'task:${activity.taskId}';
    plan[key] = (plan[key] ?? false) || status == 'done';
  }
  final done = plan.values.where((value) => value).length;
  return TodayPlanProgress(done, plan.length - done);
}

class Suggestion {
  Suggestion(this.activity, this.start, this.end, this.action);
  final Activity activity;
  final int start;
  final int end;
  final String action;
}

int? _freeSlot(int earliest, int length, int dayEnd, List<(int, int)> busy) {
  var start = earliest;
  var moved = true;
  while (moved) {
    moved = false;
    for (final (from, to) in busy) {
      if (start < to && start + length > from) {
        start = to;
        moved = true;
      }
    }
  }
  return start + length <= dayEnd ? start : null;
}

List<Suggestion> rescue(
    List<Activity> day, int now, int delay, int dayEnd,
    {Set<int> protectedActivityIds = const {},
    Set<int> protectedTaskIds = const {},
    bool lowEnergy = false,
    int dayStart = 0}) {
  final affected = day.where((a) => a.end > now).toList();
  bool protected(Activity a) =>
      a.fixed ||
      protectedActivityIds.contains(a.id) ||
      (a.start <= now && a.end > now) ||
      (a.taskId != null && protectedTaskIds.contains(a.taskId));

  final busy = <(int, int)>[
    for (final a in affected)
      if (protected(a)) (a.start, a.end)
  ];
  final result = <Suggestion>[
    for (final a in affected)
      if (protected(a))
        Suggestion(a, a.start, a.end, 'keep')
  ];
  final flexible = affected.where((a) => !protected(a)).toList()
    ..sort((a, b) {
      if (a.essential != b.essential) return a.essential ? -1 : 1;
      return a.start.compareTo(b.start);
    });
  for (final a in flexible) {
    var earliest = a.start > now + delay ? a.start : now + delay;
    if (earliest < dayStart) earliest = dayStart;
    var length = a.end - a.start;
    var action = 'move';
    if (lowEnergy && !a.essential && length > 15) {
      length = length ~/ 2 < 15 ? 15 : length ~/ 2;
      action = 'shorten';
    }
    var slot = _freeSlot(earliest, length, dayEnd, busy);
    if (slot == null && length > 15) {
      length = length ~/ 2 < 15 ? 15 : length ~/ 2;
      slot = _freeSlot(earliest, length, dayEnd, busy);
      action = 'shorten';
    }
    if (slot == null) {
      result.add(Suggestion(a, a.start, a.end, 'postpone'));
      continue;
    }
    if (action == 'move' && slot == a.start) action = 'keep';
    busy.add((slot, slot + length));
    result.add(Suggestion(a, slot, slot + length, action));
  }
  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}

int? findFreeSlot(List<Activity> day, int earliest, int length, int dayEnd) =>
    _freeSlot(earliest, length, dayEnd, [for (final a in day) (a.start, a.end)]);
