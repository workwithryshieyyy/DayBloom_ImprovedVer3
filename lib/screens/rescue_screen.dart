import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../widgets.dart';
import '../theme.dart';
import '../undo.dart';
import '../validators.dart';

class RescueScreen extends StatefulWidget {
  const RescueScreen({super.key, required this.userId, this.initialDelay});
  final int userId;
  final int? initialDelay;
  @override
  State<RescueScreen> createState() => _RescueScreenState();
}

class _RescueScreenState extends State<RescueScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _delayHours = TextEditingController(
      text: '${(widget.initialDelay ?? 30) ~/ 60}');
  late final TextEditingController _delayMinutes = TextEditingController(
      text: '${(widget.initialDelay ?? 30) % 60}');
  List<Suggestion>? _plan;
  Set<int> _protected = {};
  int _delayUsed = 30;
  bool _lowEnergy = false;
  bool _showMoreHelp = false;

  @override
  void dispose() {
    _delayHours.dispose();
    _delayMinutes.dispose();
    super.dispose();
  }

  Future<void> _suggest() async {
    final hours = int.tryParse(_delayHours.text.trim()) ?? 0;
    final minutes = int.tryParse(_delayMinutes.text.trim()) ?? 0;
    if (hours < 0 || minutes < 0 || minutes > 59 || (hours == 0 && minutes == 0)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a delay greater than zero, with minutes from 0 to 59.')));
      return;
    }
    final now = DateTime.now();
    final today = dateKey(now);
    final day = await AppDb.instance.activitiesOn(widget.userId, today);
    final user = await AppDb.instance.user(widget.userId);
    final checkins = await AppDb.instance.checkinsOn(widget.userId, today);
    final energy = await AppDb.instance.energy(widget.userId, today);
    final sleep = (user['sleep_time'] as String).split(':');
    final wake = (user['wake_time'] as String).split(':');
    final dayStart = int.parse(wake[0]) * 60 + int.parse(wake[1]);
    var dayEnd = int.parse(sleep[0]) * 60 + int.parse(sleep[1]);
    if (dayEnd <= int.parse(wake[0]) * 60 + int.parse(wake[1])) dayEnd = 24 * 60;
    final protectedIds = checkins.keys.toSet();
    final delay = hours * 60 + minutes;
    final plan = rescue(
      day,
      now.hour * 60 + now.minute,
      delay,
      dayEnd,
      protectedActivityIds: protectedIds,
      lowEnergy: energy == 'Low',
      dayStart: dayStart,
    );
    if (mounted) {
      setState(() {
        _plan = plan;
        _protected = protectedIds;
        _delayUsed = delay;
        _lowEnergy = energy == 'Low';
      });
    }
  }

  Future<void> _approve() async {
    final today = dateKey(DateTime.now());
    final messenger = ScaffoldMessenger.of(context);
    final daySnap = await AppDb.instance.daySnapshot(widget.userId, today);
    for (final suggestion in _plan!) {
      if (suggestion.action == 'keep') continue;
      if (suggestion.action == 'postpone') {
        await AppDb.instance.postpone(suggestion.activity, today);
      } else {
        await AppDb.instance.changeForDay(suggestion.activity.id, today,
            title: suggestion.activity.title,
            start: suggestion.start,
            end: suggestion.end);
      }
    }
    final rescueId = await AppDb.instance.recordRescue(widget.userId, today, _delayUsed);
    int? adjustmentId;
    if (_lowEnergy) {
      adjustmentId = await AppDb.instance
          .recordDailyAdjustment(widget.userId, today, null, 'low_energy_rescue');
    }
    notifyDataChanged();
    showUndo(messenger, 'Your updated plan is ready. You adjusted, not abandoned.', () async {
      await AppDb.instance.restoreDaySnapshot(widget.userId, today, daySnap);
      await AppDb.instance.removeRescue(rescueId);
      if (adjustmentId != null) await AppDb.instance.removeAdjustment(adjustmentId);
    });
    if (!mounted) return;
    Navigator.pop(context);
  }

  String _describe(Suggestion suggestion) {
    final activity = suggestion.activity;
    switch (suggestion.action) {
      case 'move':
        return 'Move: ${activity.timeRange}\nto ${clock(suggestion.start)} - ${clock(suggestion.end)}';
      case 'shorten':
        return 'Shorten: ${activity.timeRange}\nto ${clock(suggestion.start)} - ${clock(suggestion.end)}';
      case 'postpone':
        return 'No room left today: suggest postponing';
      default:
        if (_protected.contains(activity.id)) return '${activity.timeRange}\nAlready completed — protected';
        if (activity.start <= DateTime.now().hour * 60 + DateTime.now().minute &&
            activity.end > DateTime.now().hour * 60 + DateTime.now().minute) {
          return '${activity.timeRange}\nHappening now — protected';
        }
        return activity.fixed
            ? '${activity.timeRange}\nFixed commitment — protected'
            : '${activity.timeRange}\nNo change';
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final hasChanges = plan?.any((s) => s.action != 'keep') ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Rescue My Day')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: context.cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.healing_rounded, color: context.cs.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'A change of plans doesn’t mean your day is ruined. Tell DayBloom how delayed you are and get a gentler plan.',
                            style: TextStyle(color: context.cs.onPrimaryContainer),
                          ),
                        ),
                      ],
                    ),
                    if (_showMoreHelp) ...[
                      const SizedBox(height: 10),
                      Text(
                        'DayBloom protects activities that are already underway or marked as fixed. It suggests changes for the remaining blocks using your preferred wake-up and sleep times. You will always review the suggestions first — nothing changes until you approve them.',
                        style: TextStyle(color: context.cs.onPrimaryContainer),
                      ),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _showMoreHelp = !_showMoreHelp),
                        icon: Icon(_showMoreHelp ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                        label: Text(_showMoreHelp ? 'Read less' : 'Read more'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextFormField(
                controller: _delayHours, keyboardType: TextInputType.number,
                onChanged: (_) => setState(() => _plan = null),
                decoration: const InputDecoration(labelText: 'Hours', suffixText: 'hr'),
              )),
              const SizedBox(width: 10),
              Expanded(child: TextFormField(
                controller: _delayMinutes, keyboardType: TextInputType.number,
                onChanged: (_) => setState(() => _plan = null),
                decoration: const InputDecoration(labelText: 'Minutes', suffixText: 'min'),
              )),
            ]),
            const SizedBox(height: 12),
            FilledButton(onPressed: _suggest, child: const Text('Suggest changes')),
            const SizedBox(height: 12),
            if (plan != null && plan.isEmpty)
              const EmptyState('No remaining activities today.', icon: Icons.wb_sunny_rounded),
            if (plan != null)
              for (final suggestion in plan)
                Card(
                  child: ListTile(
                    leading: CategoryBadge(suggestion.activity.category),
                    title: Text(suggestion.activity.title,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(_describe(suggestion)),
                  ),
                ),
            if (plan != null && !hasChanges)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Your current plan can stay as it is. The important blocks are protected.'),
              ),
            if (hasChanges) ...[
              const SizedBox(height: 8),
              FilledButton(onPressed: _approve, child: const Text('Approve changes')),
              TextButton(
                  onPressed: () => setState(() => _plan = null), child: const Text('Cancel')),
            ],
          ],
        ),
      ),
    );
  }
}
