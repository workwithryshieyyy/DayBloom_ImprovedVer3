import 'package:flutter/material.dart';
import '../db.dart';
import '../theme.dart';
import '../undo.dart';
import '../widgets.dart';

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key, required this.userId});
  final int userId;
  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<Map<String, Object?>> _items = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await AppDb.instance.trashItems(widget.userId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loaded = true;
    });
  }

  int _daysLeft(String deletedAt) {
    final age = DateTime.now().difference(DateTime.parse(deletedAt)).inDays;
    final left = 30 - age;
    return left < 0 ? 0 : left;
  }

  Future<void> _restore(Map<String, Object?> item) async {
    final ok = await AppDb.instance.restoreTrash(item['id'] as int);
    notifyDataChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? 'Restored “${item['title']}”' : 'That item could not be restored.')));
    _load();
  }

  Future<void> _deleteForever(Map<String, Object?> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text('“${item['title']}” will be permanently removed and cannot be restored.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete forever')),
        ],
      ),
    );
    if (ok != true) return;
    await AppDb.instance.deleteTrashForever(item['id'] as int);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Scaffold(
      appBar: AppBar(title: const Text('Recently deleted')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(
                  child: EmptyState('Nothing here. Deleted tasks and time blocks stay for 30 days.',
                      icon: Icons.delete_sweep_rounded))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                          'Items are removed for good after 30 days.',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ),
                    for (final item in _items)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                      item['kind'] == 'task'
                                          ? Icons.task_alt_rounded
                                          : Icons.schedule_rounded,
                                      color: cs.primary),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item['title'] as String,
                                            style: const TextStyle(
                                                fontSize: 16, fontWeight: FontWeight.w800)),
                                        Text(
                                            '${item['kind'] == 'task' ? 'Task' : 'Time block'} · ${_daysLeft(item['deleted_at'] as String)} days left',
                                            style: TextStyle(
                                                color: cs.onSurfaceVariant, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton(
                                      onPressed: () => _deleteForever(item),
                                      child: const Text('Delete forever')),
                                  FilledButton(
                                      style: FilledButton.styleFrom(
                                          minimumSize: const Size(96, 40)),
                                      onPressed: () => _restore(item),
                                      child: const Text('Restore')),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
