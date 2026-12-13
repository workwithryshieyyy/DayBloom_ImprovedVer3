import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../db.dart';
import '../theme.dart';
import '../widgets.dart';
import '../undo.dart';
import '../validators.dart';
import 'auth_screen.dart';
import 'trash_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.userId});
  final int userId;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, Object?>? _user;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = await AppDb.instance.user(widget.userId);
    if (mounted) setState(() => _user = user);
  }

  Future<void> _pickTime(String column) async {
    final parts = (_user![column] as String).split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked == null) return;
    final value =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await AppDb.instance.updateUser(widget.userId, {column: value});
    _load();
  }

  Future<void> _setDark(bool on) async {
    await AppDb.instance.updateUser(widget.userId, {'dark': on ? 1 : 0});
    themeMode.value = on ? ThemeMode.dark : ThemeMode.light;
    _load();
  }


  Future<void> _setPalette(String? value) async {
    if (value == null) return;
    await AppDb.instance.updateUser(widget.userId, {'palette': value});
    themePalette.value = value;
    _load();
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    await AppDb.instance.updateUser(widget.userId, {'photo': bytes});
    notifyDataChanged();
    _load();
  }

  Future<void> _removePhoto() async {
    await AppDb.instance.updateUser(widget.userId, {'photo': null});
    notifyDataChanged();
    _load();
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _user!['name'] as String);
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit your name'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            validator: validateName,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final name = controller.text.trim();
    controller.dispose();
    if (saved != true) return;
    await AppDb.instance.updateUser(widget.userId, {'name': name});
    notifyDataChanged();
    _load();
  }

  Future<void> _photoOptions() async {
    final hasPhoto = _user!['photo'] != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(c, 'pick'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(c, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'pick') await _pickPhoto();
    if (choice == 'remove') await _removePhoto();
  }

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'This permanently deletes your account and all your tasks, time blocks, and progress from this phone. It cannot be undone. Type your password to confirm.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, controller.text),
              child: const Text('Delete account')),
        ],
      ),
    );
    controller.dispose();
    if (password == null) return;
    final ok = await AppDb.instance.verifyPassword(widget.userId, password);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Incorrect password. Your account was not deleted.')));
      return;
    }
    await AppDb.instance.deleteAccount(widget.userId);
    themeMode.value = ThemeMode.light;
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const AuthScreen()));
  }

  Future<void> _logout() async {
    await AppDb.instance.logout();
    themeMode.value = ThemeMode.light;
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const AuthScreen()));
  }

  Widget _tile(IconData icon, String title, Widget trailing, {VoidCallback? onTap, bool sage = false}) {
    final cs = context.cs;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: sage ? cs.secondaryContainer : cs.primaryContainer,
              borderRadius: BorderRadius.circular(16)),
          child: Icon(icon, color: sage ? cs.secondary : cs.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final u = _user;
    if (u == null) return const Center(child: CircularProgressIndicator());
    final name = u['name'] as String;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
      children: [
        Center(
          child: GestureDetector(
            onTap: _photoOptions,
            child: Stack(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        colors: [cs.primary, cs.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                    image: u['photo'] == null
                        ? null
                        : DecorationImage(
                            image: MemoryImage(u['photo'] as Uint8List),
                            fit: BoxFit.cover),
                  ),
                  child: u['photo'] != null
                      ? null
                      : Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                          style: TextStyle(
                              fontSize: 42, fontWeight: FontWeight.w900, color: cs.onPrimary)),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                        color: cs.surfaceContainerLowest,
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.outline)),
                    child: Icon(Icons.edit_rounded, size: 16, color: cs.primary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        Text(u['email'] as String,
            textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        const SectionTitle('Account', icon: Icons.person_rounded),
        _tile(Icons.badge_rounded, 'Edit name',
            const Icon(Icons.chevron_right_rounded),
            onTap: _editName),
        _tile(Icons.delete_sweep_rounded, 'Recently deleted',
            const Icon(Icons.chevron_right_rounded),
            sage: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TrashScreen(userId: widget.userId)))),
        const SectionTitle('Daily rhythm', icon: Icons.schedule_rounded),
        _tile(Icons.wb_sunny_rounded, 'Wake-up time',
            Text(u['wake_time'] as String,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            onTap: () => _pickTime('wake_time')),
        _tile(Icons.bedtime_rounded, 'Sleep time',
            Text(u['sleep_time'] as String,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            sage: true,
            onTap: () => _pickTime('sleep_time')),
        const SectionTitle('Appearance', icon: Icons.palette_rounded),
        _tile(Icons.dark_mode_rounded, 'Dark mode',
            Switch(value: u['dark'] == 1, onChanged: _setDark),
            onTap: () => _setDark(u['dark'] != 1)),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('App color', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: themePalette.value,
                  decoration: const InputDecoration(labelText: 'Choose a color theme'),
                  items: [
                    for (final entry in paletteLabels.entries)
                      DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                  ],
                  onChanged: _setPalette,
                ),
                const SizedBox(height: 6),
                Text('Choose a style that feels right to you. The app is not limited to pink or sage.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Log out')),
        const SizedBox(height: 8),
        TextButton.icon(
            onPressed: _deleteAccount,
            style: TextButton.styleFrom(foregroundColor: cs.error),
            icon: const Icon(Icons.person_remove_rounded),
            label: const Text('Delete account')),
      ],
    );
  }
}
