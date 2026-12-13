import 'package:flutter/material.dart';
import '../db.dart';
import '../theme.dart';
import '../undo.dart';
import '../validators.dart';

const categories = ['School', 'Work', 'Personal', 'Fitness', 'Self-care', 'Other'];
const priorities = ['High', 'Medium', 'Low'];

class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({super.key, required this.userId, this.task});
  final int userId;
  final Map<String, Object?>? task;
  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _durationHours = TextEditingController(text: '0');
  final _durationMinutes = TextEditingController(text: '30');
  final _step = TextEditingController();
  int? _id;
  String _category = categories.first;
  String _priority = 'Medium';
  String _repeat = 'none';
  Set<int> _repeatDays = {};
  static const _weekdayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  String? _deadline;
  String? _scheduledDate;
  int? _scheduledStart;
  List<Map<String, Object?>> _steps = [];
  List<Map<String, Object?>> _lists = [];
  int? _listId;

  @override
  void initState() {
    super.initState();
    _loadLists();
    final t = widget.task;
    if (t == null) return;
    _id = t['id'] as int;
    _title.text = t['title'] as String;
    _description.text = (t['description'] as String?) ?? '';
    final duration = t['duration'] as int;
    _durationHours.text = '${duration ~/ 60}';
    _durationMinutes.text = '${duration % 60}';
    _category = t['category'] as String;
    _listId = t['list_id'] as int?;
    _priority = t['priority'] as String;
    _deadline = t['deadline'] as String?;
    _scheduledDate = t['scheduled_date'] as String?;
    _scheduledStart = t['scheduled_start'] as int?;
    _repeat = (t['repeat'] as String?) ?? 'none';
    final rawDays = (t['repeat_days'] as String?) ?? '';
    _repeatDays = rawDays.isEmpty
        ? (_repeat == 'weekly' ? {DateTime.tryParse((t['repeat_start'] as String?) ?? '')?.weekday ?? DateTime.now().weekday} : {})
        : rawDays.split(',').map(int.parse).toSet();
    _loadSteps();
  }

  Future<void> _loadLists() async {
    final lists = await AppDb.instance.taskLists(widget.userId);
    if (!mounted) return;
    setState(() {
      _lists = lists;
      _listId ??= lists.isNotEmpty ? lists.first['id'] as int : null;
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _durationHours, _durationMinutes, _step]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSteps() async {
    final steps = await AppDb.instance.subtasks(_id!);
    if (mounted) setState(() => _steps = steps);
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _deadline == null ? today : DateTime.parse(_deadline!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(today) ? today : current,
      firstDate: today,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) setState(() => _deadline = dateKey(picked));
  }

  Future<void> _pickScheduledDate() async {
    final now = DateTime.now();
    final initial = _scheduledDate == null ? now : DateTime.parse(_scheduledDate!);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(DateTime(now.year, now.month, now.day))
          ? DateTime(now.year, now.month, now.day) : initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) setState(() => _scheduledDate = dateKey(picked));
  }

  Future<void> _pickScheduledTime() async {
    final current = _scheduledStart ?? (9 * 60);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null && mounted) {
      setState(() => _scheduledStart = picked.hour * 60 + picked.minute);
    }
  }

  String _clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  Future<void> _save() async {
    if (_listId == null) {
      final availableLists = await AppDb.instance.taskLists(widget.userId);
      if (availableLists.isNotEmpty) _listId = availableLists.first['id'] as int;
    }
    if (!_form.currentState!.validate()) return;
    if (_scheduledDate != null && _scheduledStart == null) {
      _message('Choose a start time or remove the calendar date.');
      return;
    }
    final hours = int.tryParse(_durationHours.text.trim()) ?? 0;
    final minutes = int.tryParse(_durationMinutes.text.trim()) ?? 0;
    final durationMinutes = hours * 60 + minutes;
    if (hours < 0 || minutes < 0 || durationMinutes <= 0 || minutes > 59) {
      _message('Enter a valid duration (hours and 0–59 minutes).');
      return;
    }
    if (_scheduledStart != null && _scheduledStart! + durationMinutes > 1439) {
      _message('This duration would run past midnight. Choose an earlier start time or shorter duration.');
      return;
    }
    final isNew = _id == null;
    final id = await AppDb.instance.saveTask(_id, {
      'user_id': widget.userId,
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'category': _category,
      'list_id': _listId,
      'priority': _priority,
      'deadline': _deadline,
      'duration': durationMinutes,
      'repeat': _repeat,
      'repeat_days': _repeat == 'weekly' ? (_repeatDays.isEmpty ? DateTime.now().weekday.toString() : (_repeatDays.toList()..sort()).join(',')) : '',
      'repeat_start': _id == null ? (_scheduledDate ?? dateKey(DateTime.now())) : (widget.task?['repeat_start'] as String? ?? (_scheduledDate ?? dateKey(DateTime.now()))),
      'scheduled_date': _scheduledDate,
      'scheduled_start': _scheduledDate == null ? null : _scheduledStart,
    });
    if (!mounted) return;
    if (isNew) {
      setState(() => _id = id);
      _message(_scheduledDate == null ? 'Task saved.' : 'Task saved and added to Calendar.');
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this task?'),
        content: const Text('You can restore it from Recently deleted for 30 days.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    final messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    final trashId = await AppDb.instance.trashTask(_id!);
    notifyDataChanged();
    if (mounted) Navigator.pop(context);
    showUndo(messenger, 'Deleted “$title”', () => AppDb.instance.restoreTrash(trashId));
  }

  Future<void> _addStep() async {
    final text = _step.text.trim();
    if (text.isEmpty) {
      _message('Step name is required.');
      return;
    }
    await AppDb.instance.addSubtask(_id!, text);
    _step.clear();
    _loadSteps();
  }

  Future<void> _addStarterSteps() async {
    for (final text in ['Prepare what I need', 'Work on it for 25 minutes', 'Check and finish']) {
      await AppDb.instance.addSubtask(_id!, text);
    }
    _loadSteps();
  }


  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(_id == null ? 'New task' : 'Task details'),
        actions: [
          if (_id != null)
            IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline)),
        ],
      ),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                  controller: _title,
                  validator: validateTitle,
                  decoration: const InputDecoration(labelText: 'Title')),
              gap,
              TextFormField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description (optional)')),
              gap,
              DropdownButtonFormField<int>(
                key: ValueKey(_listId),
                initialValue: _lists.any((list) => list['id'] == _listId) ? _listId : null,
                decoration: const InputDecoration(labelText: 'List'),
                items: [
                  for (final list in _lists)
                    DropdownMenuItem<int>(
                      value: list['id'] as int,
                      child: Text(list['name'] as String),
                    ),
                ],
                onChanged: (value) => setState(() => _listId = value),
              ),
              gap,
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: [for (final p in priorities) DropdownMenuItem(value: p, child: Text(p))],
                onChanged: (v) => _priority = v!,
              ),
              gap,
              Row(children: [
                Expanded(child: TextFormField(
                  controller: _durationHours,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Hours', suffixText: 'hr'),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(
                  controller: _durationMinutes,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Minutes', suffixText: 'min'),
                )),
              ]),
              gap,
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Add to Calendar', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text('Choose a date and start time. DayBloom will create and keep the time block in sync automatically.', style: TextStyle(color: context.cs.onSurfaceVariant, fontSize: 13)),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(child: OutlinedButton.icon(
                          onPressed: _pickScheduledDate,
                          icon: const Icon(Icons.calendar_month_rounded),
                          label: Text(_scheduledDate ?? 'Choose date'),
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: OutlinedButton.icon(
                          onPressed: _scheduledDate == null ? null : _pickScheduledTime,
                          icon: const Icon(Icons.schedule_rounded),
                          label: Text(_scheduledStart == null ? 'Choose time' : _clock(_scheduledStart!),
                          ),
                        )),
                      ]),
                      if (_scheduledDate != null)
                        Align(alignment: Alignment.centerRight, child: TextButton.icon(
                          onPressed: () => setState(() { _scheduledDate = null; _scheduledStart = null; }),
                          icon: const Icon(Icons.close_rounded, size: 16),
                          label: const Text('Remove schedule'),
                        )),
                    ],
                  ),
                ),
              ),
              gap,
              DropdownButtonFormField<String>(
                initialValue: _repeat,
                decoration: const InputDecoration(labelText: 'Repeat task'),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('Does not repeat')),
                  DropdownMenuItem(value: 'daily', child: Text('Every day')),
                  DropdownMenuItem(value: 'weekly', child: Text('Choose days of the week')),
                ],
                onChanged: (v) => setState(() {
                  _repeat = v!;
                  if (_repeat == 'weekly' && _repeatDays.isEmpty) _repeatDays = {DateTime.now().weekday};
                }),
              ),
              if (_repeat == 'weekly') ...[
                const SizedBox(height: 6),
                const Align(alignment: Alignment.centerLeft, child: Text('Repeat on', style: TextStyle(fontWeight: FontWeight.w800))),
                Wrap(spacing: 6, children: [
                  for (var i = 0; i < 7; i++) FilterChip(
                    label: Text(_weekdayLabels[i]),
                    selected: _repeatDays.contains(i + 1),
                    onSelected: (selected) => setState(() {
                      if (selected) { _repeatDays.add(i + 1); }
                      else if (_repeatDays.length > 1) { _repeatDays.remove(i + 1); }
                    }),
                  ),
                ]),
                Text('Select one or more weekdays.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
              gap,
              OutlinedButton.icon(
                onPressed: _pickDeadline,
                icon: const Icon(Icons.event),
                label: Text(_deadline == null ? 'Set deadline (optional)' : 'Due $_deadline'),
              ),
              gap,
              FilledButton(onPressed: _save, child: const Text('Save task')),
            ],
          ),
        ),
      ),
    );
  }
}
