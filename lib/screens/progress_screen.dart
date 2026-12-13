import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../undo.dart';
import '../validators.dart';
import '../widgets.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key, required this.userId});
  final int userId;
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  List<Map<String, Object?>> _taskCompletions = [];
  List<Map<String, Object?>> _energyLogs = [];
  List<Map<String, Object?>> _completedBlocks = [];
  Set<String> _adjustedLowDays = {};
  Set<String> _rescueDates = {};
  TodayPlanProgress _todayPlan = const TodayPlanProgress(0, 0);

  @override
  void initState() {
    super.initState();
    dataChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    dataChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final today = dateKey(now);
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final from = dateKey(monday);
    final tasks = await AppDb.instance.tasks(widget.userId);
    final taskCompletions =
        await AppDb.instance.taskCompletionsBetween(widget.userId, from, today);
    final adjustedLowDays =
        await AppDb.instance.lowEnergyAdjustedDates(widget.userId, from, today);
    final energyLogs = await AppDb.instance.energyBetween(widget.userId, from, today);
    final completedBlocks =
        await AppDb.instance.completedActivitiesBetween(widget.userId, from, today);
    final todayCheckins = await AppDb.instance.checkinsOn(widget.userId, today);
    final todayActivities = await AppDb.instance.activitiesOn(widget.userId, today);
    final rescueDates = await AppDb.instance.rescueDatesBetween(widget.userId, from, today);
    if (!mounted) return;

    final plan = todayPlanProgress(
        date: today,
        tasks: tasks,
        activities: todayActivities,
        checkins: todayCheckins);
    setState(() {
      _taskCompletions = taskCompletions;
      _adjustedLowDays = adjustedLowDays;
      _rescueDates = rescueDates;
      _energyLogs = energyLogs;
      _completedBlocks = completedBlocks;
      _todayPlan = plan;
    });
  }

  Widget _stat(IconData icon, String label, int value, {bool sage = false}) {
    final cs = context.cs;
    final bg = sage ? cs.secondaryContainer : cs.primaryContainer;
    final fg = sage ? cs.onSecondaryContainer : cs.onPrimaryContainer;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
        child: Column(
          children: [
            Icon(icon, color: fg),
            const SizedBox(height: 4),
            Text('$value',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: fg)),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
          ],
        ),
      ),
    );
  }

  Widget _garden(List<String> weekKeys, Map<String, int> winsByDate,
      Map<String, String> energyByDate, int todayIndex) {
    final cs = context.cs;
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your week in blooms',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < weekKeys.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(names[i],
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: i == todayIndex ? cs.primary : cs.onSurfaceVariant)),
                        const SizedBox(height: 7),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                              color: i == todayIndex ? cs.primaryContainer : cs.secondaryContainer,
                              shape: BoxShape.circle),
                          child: Icon(
                            winsByDate[weekKeys[i]] == 0
                                ? (energyByDate[weekKeys[i]] == 'Low'
                                    ? Icons.spa_rounded
                                    : Icons.eco_outlined)
                                : winsByDate[weekKeys[i]]! >= 2
                                    ? Icons.local_florist_rounded
                                    : Icons.filter_vintage_rounded,
                            color: i == todayIndex ? cs.primary : cs.secondary,
                            size: 25,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text('${winsByDate[weekKeys[i]] ?? 0}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Read more'),
              children: [Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Each flower reflects completed tasks and days when you adjusted your plan.', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)))],
            ),
          ],
        ),
      ),
    );
  }

  Widget _energyHistory(List<String> weekKeys, Map<String, String> energyByDate) {
    final cs = context.cs;
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    IconData iconFor(String? level) {
      switch (level) {
        case 'Low':
          return Icons.battery_1_bar_rounded;
        case 'Moderate':
          return Icons.battery_4_bar_rounded;
        case 'High':
          return Icons.battery_full_rounded;
        default:
          return Icons.remove_rounded;
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your energy history',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Read more'),
              children: [Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Your check-ins show how your energy changes across the week.', style: TextStyle(color: cs.onSurfaceVariant)))],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < weekKeys.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Icon(iconFor(energyByDate[weekKeys[i]]),
                            color: energyByDate[weekKeys[i]] == null
                                ? cs.onSurfaceVariant
                                : energyByDate[weekKeys[i]] == 'Low'
                                    ? cs.secondary
                                    : cs.primary,
                            size: 25),
                        const SizedBox(height: 5),
                        Text(labels[i], style: TextStyle(color: cs.onSurfaceVariant)),
                        Text(energyByDate[weekKeys[i]] ?? '—',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final weekKeys = [
      for (var i = 0; i < 7; i++)
        dateKey(DateTime(monday.year, monday.month, monday.day + i))
    ];
    final winsByDate = <String, int>{for (final key in weekKeys) key: 0};
    for (final task in _taskCompletions) {
      final date = task['date'] as String;
      if (winsByDate.containsKey(date)) winsByDate[date] = winsByDate[date]! + 1;
    }
    final taskWinKeys = {
      for (final task in _taskCompletions)
        '${task['date']}:${task['task_id']}'
    };
    final activityWins = <String, Map<String, Object?>>{};
    for (final block in _completedBlocks) {
      final key = '${block['date']}:${block['activity_id']}';
      activityWins[key] = block;
    }
    for (final block in activityWins.values) {
      final date = block['date'] as String;
      final taskId = block['task_id'] as int?;
      final isSameTaskWin = taskId != null && taskWinKeys.contains('$date:$taskId');
      if (winsByDate.containsKey(date) && !isSameTaskWin) {
        winsByDate[date] = winsByDate[date]! + 1;
      }
    }
    // Rescuing a disrupted day is a meaningful action, even if no task is finished.
    for (final date in _rescueDates) {
      if (winsByDate.containsKey(date)) winsByDate[date] = winsByDate[date]! + 1;
    }
    final energyByDate = {
      for (final log in _energyLogs) log['date'] as String: log['level'] as String
    };
    final doneDates = <String>{
      for (final task in _taskCompletions) task['date'] as String,
      for (final block in _completedBlocks) block['date'] as String,
      ..._adjustedLowDays,
      ..._rescueDates,
    };
    final run = streak(doneDates, now);

    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          BloomCard(done: _todayPlan.done, pending: _todayPlan.pending),
          const SizedBox(height: 12),
          Row(
            children: [
              _stat(Icons.local_fire_department_rounded, 'Days in a row', run),
              const SizedBox(width: 8),
              _stat(Icons.check_circle_rounded, 'Tasks completed', _taskCompletions.length, sage: true),
              const SizedBox(width: 8),
            ],
          ),
          _garden(weekKeys, winsByDate, energyByDate, now.weekday - 1),
          _energyHistory(weekKeys, energyByDate),
        ],
      ),
    );
  }
}
