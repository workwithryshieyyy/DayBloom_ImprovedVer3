import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../undo.dart';
import '../validators.dart';
import '../widgets.dart';
import 'task_form_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.userId});
  final int userId;
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Map<String, Object?>> _tasks = [];
  List<Map<String, Object?>> _lists = [];
  int? _selectedListId;
  String _status = 'Pending';
  String _query = '';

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
    final results = await Future.wait([
      AppDb.instance.tasks(widget.userId, includeAll: true),
      AppDb.instance.taskLists(widget.userId),
    ]);
    if (mounted) setState(() {
      _tasks = results[0] as List<Map<String, Object?>>;
      _lists = results[1] as List<Map<String, Object?>>;
    });
  }

  Future<void> _open([Map<String, Object?>? task]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TaskFormScreen(userId: widget.userId, task: task)));
    _load();
  }

  bool _isOverdue(Map<String, Object?> t) {
    final deadline = t['deadline'] as String?;
    return t['done'] == 0 &&
        deadline != null &&
        deadline.compareTo(dateKey(DateTime.now())) < 0;
  }

  bool _matches(Map<String, Object?> t) {
    if (_selectedListId != null && t['list_id'] != _selectedListId) return false;
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty && !(t['title'] as String).toLowerCase().contains(q)) return false;
    if (_status == 'Pending') {
      final recurring = (t['repeat'] as String? ?? 'none') != 'none';
      return t['done'] == 0 &&
          (!recurring || taskOccursOn(t, dateKey(DateTime.now())));
    }
    if (_status == 'Overdue') return _isOverdue(t);
    if (_status == 'Done') return t['done'] == 1;
    return true;
  }

  String _durationLabel(int minutes) {
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    if (hours == 0) return '$remainder min';
    if (remainder == 0) return '${hours}h';
    return '${hours}h ${remainder}m';
  }

  Future<void> _findTime(Map<String, Object?> t) async {
    final messenger = ScaffoldMessenger.of(context);
    final slot = await AppDb.instance.firstFreeSlot(widget.userId, t);
    if (slot == null) {
      messenger.showSnackBar(const SnackBar(content: Text('No free time found in the next 7 days.')));
      return;
    }
    await AppDb.instance.setTaskSchedule(t, slot.date, slot.start);
    notifyDataChanged();
    final end = slot.start + (t['duration'] as int);
    showUndo(
      messenger,
      'Scheduled “${t['title']}” on ${slot.date}, ${clock(slot.start)} - ${clock(end > 1439 ? 1439 : end)}',
      () async {
        await AppDb.instance.setTaskSchedule(t, null, null);
        notifyDataChanged();
      },
    );
  }

  Future<void> _addList() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Create a list'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 32,
          decoration: const InputDecoration(labelText: 'List name', hintText: 'e.g. University'),
          onSubmitted: (value) => Navigator.pop(c, value.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    try {
      final id = await AppDb.instance.createTaskList(widget.userId, name);
      await _load();
      if (mounted) setState(() => _selectedListId = id);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A list with that name already exists.')));
    }
  }

  Future<void> _manageList(Map<String, Object?> list) async {
    final id = list['id'] as int;
    final currentName = list['name'] as String;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (currentName != 'Inbox') ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Rename list'), onTap: () => Navigator.pop(c, 'rename')),
          if (currentName != 'Inbox') ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Delete list'), subtitle: const Text('Tasks will move to Inbox'), onTap: () => Navigator.pop(c, 'delete')),
        ]),
      ),
    );
    if (choice == 'rename') {
      final controller = TextEditingController(text: currentName);
      final name = await showDialog<String>(context: context, builder: (c) => AlertDialog(
        title: const Text('Rename list'),
        content: TextField(controller: controller, autofocus: true, maxLength: 32),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, controller.text.trim()), child: const Text('Save'))],
      ));
      controller.dispose();
      if (name != null && name.trim().isNotEmpty) {
        try { await AppDb.instance.renameTaskList(id, name); } catch (_) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A list with that name already exists.')));
        }
      }
    } else if (choice == 'delete') {
      final confirm = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        title: const Text('Delete this list?'),
        content: const Text('Its tasks will be moved to Inbox. Your tasks will not be deleted.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete list'))],
      ));
      if (confirm == true) {
        await AppDb.instance.deleteTaskList(widget.userId, id);
        if (_selectedListId == id) _selectedListId = null;
      }
    }
    await _load();
  }

  Widget _card(Map<String, Object?> t) {
    final cs = context.cs;
    final overdue = _isOverdue(t);
    final done = t['done'] == 1;
    final recurring = (t['repeat'] as String? ?? 'none') != 'none';
    final dueToday = !recurring || taskOccursOn(t, dateKey(DateTime.now()));
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Text(t['list_name'] as String? ?? 'Inbox', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSecondaryContainer)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t['title'] as String,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: done ? cs.onSurfaceVariant : cs.onSurface,
                            decoration: done ? TextDecoration.lineThrough : null)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Tag(t['priority'] as String,
                            icon: priorityIcon(t['priority'] as String),
                            color: priorityColor(t['priority'] as String)),
                        Tag(_durationLabel(t['duration'] as int),
                            icon: Icons.timer_outlined, color: cs.onSurfaceVariant),
                        if (recurring)
                          Tag((t['repeat'] == 'daily') ? 'Daily' : 'Weekly', icon: Icons.repeat_rounded, color: cs.secondary),
                        if (recurring && !dueToday)
                          const Tag('Not today', icon: Icons.event_busy_rounded),
                        if (t['deadline'] != null)
                          Tag(overdue ? 'Overdue ${t['deadline']}' : 'Due ${t['deadline']}',
                              icon: overdue
                                  ? Icons.error_outline_rounded
                                  : Icons.event_rounded,
                              color: overdue ? cs.error : cs.secondary),
                        if ((t['scheduled_count'] as int? ?? 0) > 0)
                          const Tag('Time blocked', icon: Icons.link_rounded),
                      ],
                    ),
                  ],
                ),
              ),
              if (!done && !recurring && (t['scheduled_count'] as int? ?? 0) == 0)
                IconButton(
                  tooltip: 'Find me a time',
                  icon: const Icon(Icons.event_available_rounded),
                  onPressed: () => _findTime(t),
                ),
              Checkbox(
                shape: const CircleBorder(),
                value: done,
                onChanged: dueToday ? (v) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final id = t['id'] as int;
                  final nowDone = v ?? false;
                  await AppDb.instance.setTaskDone(id, nowDone);
                  _load();
                  showUndo(
                    messenger,
                    nowDone ? 'Marked “${t['title']}” as done' : 'Marked “${t['title']}” as not done',
                    () => AppDb.instance.setTaskDone(id, !nowDone),
                  );
                } : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chips(List<String> options, String selected, void Function(String) pick) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(o),
                  selected: selected == o,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => pick(o)),
                ),
              ),
          ],
        ),
      );

  Widget _groupHeader(String g, bool byPriority) {
    final cs = context.cs;
    if (byPriority) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
        child: Row(
          children: [
            Icon(priorityIcon(g), size: 20, color: priorityColor(g)),
            const SizedBox(width: 8),
            Text('$g priority',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
      );
    }
    final style = categoryStyle[g]!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
      child: Row(
        children: [
          Icon(style.icon, size: 20, color: context.isDark ? cs.primary : style.fg),
          const SizedBox(width: 8),
          Text(g, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final shown = _tasks.where(_matches).toList();
    const byPriority = true;
    final groups = priorities;
    const key = 'priority';
    final overdueCount = _tasks.where(_isOverdue).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search tasks',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: Row(
              children: [
                const Expanded(child: Text('My Lists', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                TextButton.icon(onPressed: _addList, icon: const Icon(Icons.add_rounded), label: const Text('New list')),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: const Text('All lists'), selected: _selectedListId == null, onSelected: (_) => setState(() => _selectedListId = null))),
              for (final list in _lists)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onLongPress: () => _manageList(list),
                    child: ChoiceChip(
                      label: Text(list['name'] as String),
                      selected: _selectedListId == list['id'],
                      onSelected: (_) => setState(() => _selectedListId = list['id'] as int),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          _chips(['Pending', 'Overdue', 'Done', 'All'], _status, (v) => _status = v),
          if (overdueCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ActionChip(
                avatar: Icon(Icons.error_outline_rounded, color: cs.error),
                label: Text('$overdueCount overdue · View tasks'),
                onPressed: () => setState(() => _status = 'Overdue'),
              ),
            ),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: EmptyState('No tasks here.', icon: Icons.inbox_rounded))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    children: [
                      for (final g in groups)
                        if (shown.any((t) => t[key] == g)) ...[
                          _groupHeader(g, byPriority),
                          for (final t in shown.where((t) => t[key] == g)) _card(t),
                        ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
