import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../validators.dart';
import '../theme.dart';
import '../undo.dart';
import '../widgets.dart';

class EnergyScreen extends StatefulWidget {
  const EnergyScreen({super.key, required this.userId});
  final int userId;
  @override
  State<EnergyScreen> createState() => _EnergyScreenState();
}

class _EnergyScreenState extends State<EnergyScreen> {
  final String _today = dateKey(DateTime.now());
  String? _level;
  List<Activity> _items = [];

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
    final level = await AppDb.instance.energy(widget.userId, _today);
    final items = await AppDb.instance.activitiesOn(widget.userId, _today);
    if (!mounted) return;
    setState(() {
      _level = level;
      _items = items.where((a) => !a.essential).toList();
    });
  }

  Future<void> _setLevel(String level) async {
    await AppDb.instance.setEnergy(widget.userId, _today, level);
    _load();
  }

  Future<void> _adjust(Activity a, String action, String message,
      Future<void> Function() change) async {
    final messenger = ScaffoldMessenger.of(context);
    final snap = await AppDb.instance.daySnapshot(widget.userId, _today);
    await change();
    final adjustmentId =
        await AppDb.instance.recordDailyAdjustment(widget.userId, _today, a.id, action);
    await _load();
    showUndo(messenger, message, () async {
      await AppDb.instance.restoreDaySnapshot(widget.userId, _today, snap);
      await AppDb.instance.removeAdjustment(adjustmentId);
    });
  }

  Future<void> _useAlternative(Activity a) => _adjust(
      a,
      'alternative',
      'Using the easier version of “${a.title}” today',
      () => AppDb.instance
          .changeForDay(a.id, _today, title: a.alternative, start: a.start, end: a.end));

  Future<void> _shorten(Activity a) {
    final length = a.end - a.start;
    final shorter = length ~/ 2 < 15 ? 15 : length ~/ 2;
    return _adjust(
        a,
        'shorten',
        '“${a.title}” was shortened for today',
        () => AppDb.instance
            .changeForDay(a.id, _today, title: a.title, start: a.start, end: a.start + shorter));
  }

  Future<void> _postpone(Activity a) => _adjust(
      a,
      'postpone',
      a.repeat == 'daily'
          ? '“${a.title}” skipped for today. It returns tomorrow.'
          : '“${a.title}” moved to tomorrow.',
      () => AppDb.instance.postpone(a, _today));

  Future<void> _restore(Activity a) async {
    await AppDb.instance.restoreDay(a.id, _today);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    const levels = [
      ('Low', Icons.battery_2_bar_rounded),
      ('Moderate', Icons.battery_5_bar_rounded),
      ('High', Icons.battery_full_rounded),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Energy Check-In')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('How is your energy today?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (name, icon) in levels)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Material(
                      color: _level == name ? cs.primaryContainer : cs.surfaceContainerLowest,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                          side: BorderSide(
                              color: _level == name ? cs.primary : cs.outlineVariant,
                              width: _level == name ? 2 : 1)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => _setLevel(name),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Column(
                            children: [
                              Icon(icon,
                                  size: 32,
                                  color: _level == name ? cs.primary : cs.onSurfaceVariant),
                              const SizedBox(height: 6),
                              Text(name,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_level == null)
            const EmptyState('Pick your energy level to begin.', icon: Icons.bolt_rounded)
          else if (_level != 'Low')
            const EmptyState('Your plan stays as it is. Have a lovely day!', icon: Icons.wb_sunny_rounded)
          else ...[
            Card(
              color: cs.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.spa_rounded, color: cs.secondary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Low-Energy Mode is on. Be gentle with yourself today.',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: cs.onSecondaryContainer)),
                    ),
                  ],
                ),
              ),
            ),
            if (_items.isEmpty) const EmptyState('No nonessential activities today.'),
            for (final a in _items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      ListTile(
                        leading: CategoryBadge(a.category),
                        title: Text(a.title),
                        subtitle: Text([
                          a.timeRange,
                          if (a.alternative.isNotEmpty) 'Easier: ${a.alternative}',
                        ].join('\n')),
                      ),
                      Wrap(
                        spacing: 8,
                        children: a.changed
                            ? [
                                TextButton(
                                    onPressed: () => _restore(a),
                                    child: const Text('Restore original')),
                              ]
                            : [
                                if (a.alternative.isNotEmpty)
                                  TextButton(
                                      onPressed: () => _useAlternative(a),
                                      child: const Text('Use easier')),
                                if (a.end - a.start > 15)
                                  TextButton(
                                      onPressed: () => _shorten(a),
                                      child: const Text('Shorten')),
                                TextButton(
                                    onPressed: () => _postpone(a),
                                    child: const Text('Postpone')),
                              ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
