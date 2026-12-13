import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../undo.dart';
import '../validators.dart';
import '../widgets.dart';
import 'activity_form_screen.dart';
import 'rescue_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.userId});
  final int userId;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _day = DateTime.now();
  List<Activity> _items = [];
  bool _monthView = false;
  Set<int> _busyDays = {};
  Map<int, Map<String, Object?>> _checkins = {};
  bool _wakeupAdjusted = false;
  bool _timelineView = true;
  int _wakeMin = 6 * 60;
  int _sleepMin = 22 * 60;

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
    final day = _day;
    final date = dateKey(day);
    final items = await AppDb.instance.activitiesOn(widget.userId, date);
    final checkins = await AppDb.instance.checkinsOn(widget.userId, date);
    final wakeupAdjusted = await AppDb.instance.dailyAdjustmentExists(widget.userId, date, 'wake_up_adjustment');
    final busy = <int>{};
    if (_monthView) {
      final count = DateTime(day.year, day.month + 1, 0).day;
      for (var n = 1; n <= count; n++) {
        final list = await AppDb.instance.activitiesOn(
            widget.userId, dateKey(DateTime(day.year, day.month, n)));
        if (list.isNotEmpty) busy.add(n);
      }
    }
    final profile = await AppDb.instance.user(widget.userId);
    int toMin(String v) {
      final p = v.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }
    final wakeMin = toMin(profile['wake_time'] as String);
    final sleepMin = toMin(profile['sleep_time'] as String);
    if (!mounted || dateKey(day) != dateKey(_day)) return;
    setState(() {
      _wakeMin = wakeMin;
      _sleepMin = sleepMin;
      _items = items;
      _checkins = checkins;
      _busyDays = busy;
      _wakeupAdjusted = wakeupAdjusted;
    });
  }

  bool get _isToday => dateKey(_day) == dateKey(DateTime.now());

  Future<void> _toggleLinkedTask(Activity activity, bool currentlyDone) async {
    final taskId = activity.taskId;
    if (taskId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await AppDb.instance.setTaskDone(taskId, !currentlyDone);
    await _load();
    showUndo(
      messenger,
      currentlyDone ? 'Marked “${activity.title}” as not done' : 'Marked “${activity.title}” as done',
      () => AppDb.instance.setTaskDone(taskId, currentlyDone),
    );
  }

  Future<void> _markDone(Activity activity) async {
    var markTaskToo = false;
    final taskId = activity.taskId;
    if (taskId != null) {
      final tasks = await AppDb.instance.tasks(widget.userId, includeAll: true);
      final linked = tasks.where((task) => task['id'] == taskId).toList();
      if (linked.isNotEmpty && linked.first['done'] != 1 && mounted) {
        markTaskToo = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Finish this time block?'),
                content: Text('Also mark “${linked.first['title']}” as done?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Block only')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Mark both done')),
                ],
              ),
            ) ??
            false;
      }
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final date = dateKey(_day);
    await AppDb.instance.markActivityDone(activity.id, date);
    if (markTaskToo && taskId != null) await AppDb.instance.setTaskDone(taskId, true);
    _load();
    showUndo(messenger, 'Marked “${activity.title}” as done', () async {
      await AppDb.instance.unmarkActivityDone(activity.id, date);
      if (markTaskToo && taskId != null) await AppDb.instance.setTaskDone(taskId, false);
    });
  }

  Future<void> _wakeUpAndAdjust() async {
    final now = DateTime.now();
    final today = dateKey(now);
    if (today != dateKey(_day)) return;
    final user = await AppDb.instance.user(widget.userId);
    final wakeParts = (user['wake_time'] as String).split(':');
    final planned = int.parse(wakeParts[0]) * 60 + int.parse(wakeParts[1]);
    final actual = now.hour * 60 + now.minute;
    final delay = actual - planned;
    if (delay <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are up on time. Your schedule can stay as planned!')),
      );
      return;
    }
    if (_wakeupAdjusted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You have already adjusted today’s schedule.')));
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Good morning!'),
        content: Text('You planned to wake at ${clock(planned)} and checked in at ${clock(actual)}. Shift today’s flexible time blocks by ${delay ~/ 60 > 0 ? '${delay ~/ 60}h ' : ''}${delay % 60}m? Fixed commitments and completed blocks will stay where they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep schedule')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Adjust my day')),
        ],
      ),
    );
    if (confirm != true) return;
    final messenger = ScaffoldMessenger.of(context);
    final daySnap = await AppDb.instance.daySnapshot(widget.userId, today);
    final checkins = await AppDb.instance.checkinsOn(widget.userId, today);
    final items = await AppDb.instance.activitiesOn(widget.userId, today);
    for (final a in items) {
      if (a.fixed || checkins[a.id]?['status'] == 'done' || a.start < planned) continue;
      final shiftedStart = a.start + delay;
      final shiftedEnd = a.end + delay;
      if (shiftedStart >= 1439 || shiftedEnd > 1439) continue;
      final newStart = shiftedStart;
      final newEnd = shiftedEnd;
      await AppDb.instance.changeForDay(a.id, today,
        title: a.title, category: a.category, start: newStart, end: newEnd,
        fixed: a.fixed, essential: a.essential, alternative: a.alternative);
    }
    final adjustmentId = await AppDb.instance
        .recordDailyAdjustment(widget.userId, today, null, 'wake_up_adjustment');
    await _load();
    showUndo(messenger, 'Your flexible blocks were shifted for today', () async {
      await AppDb.instance.restoreDaySnapshot(widget.userId, today, daySnap);
      await AppDb.instance.removeAdjustment(adjustmentId);
    });
  }

  void _select(DateTime day) {
    setState(() => _day = DateTime(day.year, day.month, day.day));
    _load();
  }

  DateTime _shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  Future<void> _open([Activity? activity, int? start, int? length]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ActivityFormScreen(
            userId: widget.userId,
            date: dateKey(_day),
            activity: activity,
            initialStart: start,
            initialLength: length)));
    _load();
  }

  Future<void> _toggleBlockDone(Activity activity, bool done) async {
    if (activity.taskId != null) {
      if (_isToday) await _toggleLinkedTask(activity, done);
      return;
    }
    if (!done) {
      await _markDone(activity);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final date = dateKey(_day);
    await AppDb.instance.unmarkActivityDone(activity.id, date);
    await _load();
    showUndo(messenger, 'Marked “${activity.title}” as not done',
        () => AppDb.instance.markActivityDone(activity.id, date));
  }

  Widget _timelineGrid() {
    final cs = context.cs;
    const hourH = 64.0;
    const labelW = 44.0;
    var first = _wakeMin ~/ 60;
    var last = (_sleepMin + 59) ~/ 60;
    for (final a in _items) {
      if (a.start ~/ 60 < first) first = a.start ~/ 60;
      final e = (a.end + 59) ~/ 60;
      if (e > last) last = e;
    }
    if (last > 24) last = 24;
    if (last <= first) last = first + 1;
    final height = (last - first) * hourH;
    double topOf(int minute) => (minute - first * 60) / 60 * hourH;

    final column = <int>[];
    final span = <int>[];
    var cluster = <int>[];
    var columnEnds = <int>[];
    var clusterEnd = -1;
    void closeCluster() {
      for (final i in cluster) {
        span[i] = columnEnds.length;
      }
      cluster = [];
      columnEnds = [];
    }
    for (var i = 0; i < _items.length; i++) {
      final a = _items[i];
      column.add(0);
      span.add(1);
      if (cluster.isNotEmpty && a.start >= clusterEnd) closeCluster();
      var c = columnEnds.indexWhere((end) => end <= a.start);
      if (c == -1) {
        columnEnds.add(a.end);
        c = columnEnds.length - 1;
      } else {
        columnEnds[c] = a.end;
      }
      column[i] = c;
      cluster.add(i);
      clusterEnd = cluster.length == 1 ? a.end : (a.end > clusterEnd ? a.end : clusterEnd);
    }
    closeCluster();

    final now = DateTime.now();
    final nowMinute = now.hour * 60 + now.minute;
    final date = dateKey(_day);

    return LayoutBuilder(builder: (context, constraints) {
      final blocksW = (constraints.maxWidth - labelW).clamp(0.0, double.infinity).toDouble();
      return SizedBox(
        height: height,
        child: Stack(
          children: [
            for (var h = first; h <= last; h++)
              Positioned(
                top: (h - first) * hourH - 8,
                left: 0,
                right: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: labelW,
                      child: Text(clock(h * 60 > 1439 ? 1439 : h * 60),
                          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                    ),
                    Expanded(child: Divider(height: 1, color: cs.outlineVariant)),
                  ],
                ),
              ),
            Positioned(
              top: 0,
              bottom: 0,
              left: labelW,
              right: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  var minute = first * 60 + (d.localPosition.dy / hourH * 60).round();
                  minute = (minute ~/ 15) * 15;
                  if (minute > 1380) minute = 1380;
                  if (minute < 0) minute = 0;
                  _open(null, minute, 60);
                },
              ),
            ),
            for (var i = 0; i < _items.length; i++)
              Builder(builder: (context) {
                final a = _items[i];
                final checkin = _checkins[a.id];
                final status = blockStatus(a, date, now, checkin);
                final done = checkin?['status'] == 'done' || status == 'Done';
                Color bg;
                Color fg;
                if (status == 'Happening now') {
                  bg = cs.primary;
                  fg = cs.onPrimary;
                } else if (status == 'Done') {
                  bg = cs.surfaceContainerHighest;
                  fg = cs.onSurfaceVariant;
                } else if (status == 'Missed') {
                  bg = cs.errorContainer;
                  fg = cs.onErrorContainer;
                } else {
                  bg = cs.secondaryContainer;
                  fg = cs.onSecondaryContainer;
                }
                final colW = blocksW / span[i];
                final compact = colW < 112;
                final blockH = ((a.end - a.start) / 60 * hourH - 2).clamp(26.0, double.infinity).toDouble();
                return Positioned(
                  top: topOf(a.start) + 1,
                  left: labelW + colW * column[i] + 1,
                  width: colW - 3,
                  height: blockH,
                  child: Material(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(a),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(compact ? 4 : 7, 4, 2, 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.title,
                                      maxLines: compact ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: compact ? 11 : 13,
                                          fontWeight: FontWeight.w800,
                                          color: fg,
                                          decoration: done ? TextDecoration.lineThrough : null)),
                                  if (blockH >= 44 && !compact)
                                    Text('${clock(a.start)} - ${clock(a.end)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, color: fg)),
                                ],
                              ),
                            ),
                            if (!compact && span[i] <= 2 && (a.taskId == null || _isToday))
                              InkResponse(
                                onTap: () => _toggleBlockDone(a, done),
                                radius: 18,
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                      done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                      size: 20,
                                      color: fg),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            if (_isToday && nowMinute >= first * 60 && nowMinute <= last * 60)
              Positioned(
                top: topOf(nowMinute),
                left: labelW - 4,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: cs.error, shape: BoxShape.circle)),
                      Expanded(child: Container(height: 2, color: cs.error)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }

  List<Widget> _timeline() {
    final widgets = <Widget>[];
    int? busyUntil;
    for (final activity in _items) {
      final from = busyUntil;
      if (from != null && activity.start - from >= 30) {
        final length = activity.start - from > 60 ? 60 : activity.start - from;
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: OutlinedButton.icon(
            onPressed: () => _open(null, from, length),
            icon: const Icon(Icons.add_rounded),
            label: Text('Free ${clock(from)} - ${clock(activity.start)}'),
          ),
        ));
      }
      final date = dateKey(_day);
      final checkin = _checkins[activity.id];
      final status = blockStatus(activity, date, DateTime.now(), checkin);
      final minute = DateTime.now().hour * 60 + DateTime.now().minute;
      final active = status == 'Happening now';
      widgets.add(ActivityCard(
        activity,
        onTap: () => _open(activity),
        status: status,
        onDone: activity.taskId != null
            ? (_isToday ? () => _toggleLinkedTask(activity, checkin?['status'] == 'done') : null)
            : (active ? () => _markDone(activity) : null),
        isDone: checkin?['status'] == 'done',
        onReschedule: status == 'Missed'
            ? () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ActivityFormScreen(
                    userId: widget.userId,
                    date: nextDay(dateKey(_day)),
                    copyFrom: activity))).then((_) => _load())
            : null,
      ));
      if (from == null || activity.end > from) busyUntil = activity.end;
    }
    return widgets;
  }

  void _onSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 80) return;
    _move(velocity < 0 ? 1 : -1, byDay: !_monthView);
  }

  void _move(int direction, {bool byDay = false}) {
    _select(_monthView
        ? DateTime(_day.year, _day.month + direction, 1)
        : _shift(_day, byDay ? direction : 7 * direction));
  }

  Widget _dayCell(DateTime date, String label) {
    final cs = context.cs;
    final selected = dateKey(date) == dateKey(_day);
    final isToday = dateKey(date) == dateKey(DateTime.now());
    final busy = _monthView && _busyDays.contains(date.day);
    return Semantics(
      button: true,
      label: '${MaterialLocalizations.of(context).formatFullDate(date)}${busy ? ', has activities' : ''}',
      selected: selected,
      child: GestureDetector(
        onTap: () => _select(date),
        child: Container(
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? cs.primary
                : (busy ? cs.primaryContainer : cs.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: isToday && !selected ? cs.secondary : Colors.transparent, width: 2),
          ),
          child: Text(busy ? '$label\n•' : label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: selected ? cs.onPrimary : cs.onSurface,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w600,
                  height: 1.1)),
        ),
      ),
    );
  }

  Widget _dateGrid() {
    const names = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
    final cells = <Widget>[];
    if (_monthView) {
      final blanks = DateTime(_day.year, _day.month, 1).weekday % 7;
      final count = DateTime(_day.year, _day.month + 1, 0).day;
      for (final name in names) {
        cells.add(Center(child: Text(name)));
      }
      for (var i = 0; i < blanks; i++) {
        cells.add(const SizedBox());
      }
      for (var n = 1; n <= count; n++) {
        cells.add(_dayCell(DateTime(_day.year, _day.month, n), '$n'));
      }
    } else {
      final sunday = _shift(_day, -(_day.weekday % 7));
      for (var i = 0; i < 7; i++) {
        final date = _shift(sunday, i);
        cells.add(_dayCell(date, '${names[i]}\n${date.day}'));
      }
    }
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: _monthView ? 1 : 0.8,
      children: cells,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = MaterialLocalizations.of(context);
    final isToday = _isToday;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          TextButton.icon(
            onPressed: isToday ? null : () => _select(DateTime.now()),
            icon: const Icon(Icons.today_rounded),
            label: const Text('Today'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: _onSwipe,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
        children: [
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false, icon: Icon(Icons.view_week_rounded), label: Text('Week')),
                ButtonSegment(
                    value: true, icon: Icon(Icons.calendar_view_month_rounded), label: Text('Month')),
              ],
              selected: {_monthView},
              onSelectionChanged: (v) {
                setState(() => _monthView = v.first);
                _load();
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Text(_monthView ? texts.formatMonthYear(_day) : texts.formatMediumDate(_day),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              IconButton(onPressed: () => _move(1), icon: const Icon(Icons.chevron_right_rounded)),
            ],
          ),
          _dateGrid(),
              Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(
              'Swipe left or right to move between days (or months). Tap a block to view or change it.',
              style: TextStyle(color: context.cs.onSurfaceVariant, fontSize: 14),
            ),
          ),
          if (isToday)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton.icon(
                onPressed: _wakeupAdjusted ? null : _wakeUpAndAdjust,
                icon: const Icon(Icons.wb_sunny_rounded),
                label: Text(_wakeupAdjusted ? 'Today’s schedule adjusted' : 'I’m awake — adjust my day'),
              ),
            ),
          const SizedBox(height: 8),
          SectionTitle(texts.formatFullDate(_day), icon: Icons.event_note_rounded),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.view_timeline_rounded), label: Text('Timeline')),
                ButtonSegment(value: false, icon: Icon(Icons.view_list_rounded), label: Text('List')),
              ],
              selected: {_timelineView},
              onSelectionChanged: (v) => setState(() => _timelineView = v.first),
            ),
          ),
          if (_timelineView)
            _timelineGrid()
          else if (_items.isEmpty)
            const EmptyState('A free day. Tap Time block to add an activity.', icon: Icons.wb_sunny_rounded)
          else
            ..._timeline(),
          if (!isToday)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                onPressed: () => _select(DateTime.now()),
                icon: const Icon(Icons.today_rounded),
                label: const Text('Back to today'),
              ),
            ),
        ],
      ),
      ),
    );
  }
}
