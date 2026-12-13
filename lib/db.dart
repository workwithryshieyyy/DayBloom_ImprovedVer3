import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'logic.dart';
import 'validators.dart';

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();
  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    return openDatabase(
      join(await getDatabasesPath(), 'daybloom.db'),
      version: 15,
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, version) async {
        await d.execute('''CREATE TABLE users(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          email TEXT NOT NULL UNIQUE,
          password TEXT NOT NULL,
          wake_time TEXT NOT NULL DEFAULT '06:00',
          sleep_time TEXT NOT NULL DEFAULT '22:00',
          dark INTEGER NOT NULL DEFAULT 0,
          onboarding_done INTEGER NOT NULL DEFAULT 0,
          palette TEXT NOT NULL DEFAULT 'rose',
          photo BLOB)''');
        await d.execute('''CREATE TABLE task_lists(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          name TEXT NOT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          UNIQUE(user_id, name))''');
        await d.execute('CREATE TABLE session(user_id INTEGER NOT NULL)');
        await d.execute('''CREATE TABLE tasks(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          description TEXT,
          category TEXT NOT NULL,
          list_id INTEGER REFERENCES task_lists(id) ON DELETE SET NULL,
          priority TEXT NOT NULL,
          deadline TEXT,
          duration INTEGER NOT NULL,
          done INTEGER NOT NULL DEFAULT 0,
          completed_at TEXT,
          repeat TEXT NOT NULL DEFAULT 'none',
          repeat_days TEXT NOT NULL DEFAULT '',
          repeat_start TEXT,
          scheduled_date TEXT,
          scheduled_start INTEGER)''');
        await d.execute('''CREATE TABLE task_occurrences(
          task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          date TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, completed_at TEXT,
          PRIMARY KEY(task_id, date))''');
        await d.execute('''CREATE TABLE subtasks(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          done INTEGER NOT NULL DEFAULT 0)''');
        await d.execute('''CREATE TABLE activities(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          category TEXT NOT NULL,
          date TEXT NOT NULL,
          start_min INTEGER NOT NULL,
          end_min INTEGER NOT NULL,
          fixed INTEGER NOT NULL DEFAULT 0,
          essential INTEGER NOT NULL DEFAULT 1,
          alternative TEXT,
          repeat TEXT NOT NULL DEFAULT 'none',
          repeat_days TEXT NOT NULL DEFAULT '',
          reminder_min INTEGER NOT NULL DEFAULT 0,
          task_id INTEGER REFERENCES tasks(id) ON DELETE SET NULL)''');
        await d.execute('''CREATE TABLE activity_exceptions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          skipped INTEGER NOT NULL DEFAULT 0,
          title TEXT,
          category TEXT,
          start_min INTEGER,
          end_min INTEGER,
          fixed INTEGER,
          essential INTEGER,
          alternative TEXT,
          UNIQUE(activity_id, date))''');
        await d.execute('''CREATE TABLE energy_logs(
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          level TEXT NOT NULL,
          PRIMARY KEY(user_id, date))''');
        await _createCheckins(d);
        await _createDailyFocus(d);
        await _createRescueHistory(d);
        await _createTaskCompletions(d);
        await _createDailyAdjustments(d);
        await _createTrash(d);
      },
      onUpgrade: (d, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await d.execute('ALTER TABLE users ADD COLUMN dark INTEGER NOT NULL DEFAULT 0');
          await _createArrivals(d);
        }
        if (oldVersion < 3) {
          await d.execute('ALTER TABLE users ADD COLUMN onboarding_done INTEGER NOT NULL DEFAULT 0');
          await d.execute(
              'ALTER TABLE activities ADD COLUMN task_id INTEGER REFERENCES tasks(id) ON DELETE SET NULL');
          await _createCheckins(d);
          await d.execute('''INSERT OR IGNORE INTO activity_checkins
              (activity_id, date, status, arrived_min, completed_at)
              SELECT activity_id, date, 'arrived', arrived_min, NULL FROM arrivals''');
          await _createDailyFocus(d);
          await _createRescueHistory(d);
        }
        if (oldVersion < 5) {
          await _createTaskCompletions(d);
          // Preserve completion dates already stored on tasks from older app versions.
          await d.execute('''
            INSERT OR IGNORE INTO task_completions
              (user_id, task_id, title, category, date, completed_at)
            SELECT user_id, id, title, category, substr(completed_at, 1, 10), completed_at
            FROM tasks
            WHERE done = 1 AND completed_at IS NOT NULL
          ''');
        }
        if (oldVersion < 6) {
          await _createDailyAdjustments(d);
        }
        if (oldVersion < 7) {
          await d.execute("ALTER TABLE activities ADD COLUMN repeat_days TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 8) {
          await d.execute("ALTER TABLE users ADD COLUMN palette TEXT NOT NULL DEFAULT 'rose'");
        }
        if (oldVersion < 9) {
          await d.execute('''CREATE TABLE task_occurrences(
            task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
            date TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, completed_at TEXT,
            PRIMARY KEY(task_id, date))''');
          await d.execute("ALTER TABLE tasks ADD COLUMN repeat TEXT NOT NULL DEFAULT 'none'");
          await d.execute("ALTER TABLE tasks ADD COLUMN repeat_days TEXT NOT NULL DEFAULT ''");
          await d.execute('ALTER TABLE tasks ADD COLUMN repeat_start TEXT');
        }
        if (oldVersion < 10) {
          await d.execute('ALTER TABLE tasks ADD COLUMN scheduled_date TEXT');
          await d.execute('ALTER TABLE tasks ADD COLUMN scheduled_start INTEGER');
        }
        if (oldVersion < 11) {
          await d.execute('ALTER TABLE activity_exceptions ADD COLUMN category TEXT');
          await d.execute('ALTER TABLE activity_exceptions ADD COLUMN fixed INTEGER');
          await d.execute('ALTER TABLE activity_exceptions ADD COLUMN essential INTEGER');
          await d.execute('ALTER TABLE activity_exceptions ADD COLUMN alternative TEXT');
        }
        if (oldVersion < 12) {
          // Arrival tracking was removed from the product. Preserve completed
          // blocks, but discard old arrival-only records during the upgrade.
          await d.execute("DELETE FROM activity_checkins WHERE status = 'arrived'");
          await d.execute('DROP TABLE IF EXISTS arrivals');
        }
        if (oldVersion < 13) {
          await d.execute('DROP TABLE IF EXISTS focus_sessions');
        }
        if (oldVersion < 14) {
          await d.execute('ALTER TABLE users ADD COLUMN photo BLOB');
          await _createTrash(d);
        }
        if (oldVersion < 15) {
          await d.execute('''CREATE TABLE task_lists(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            name TEXT NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            UNIQUE(user_id, name))''');
          await d.execute('ALTER TABLE tasks ADD COLUMN list_id INTEGER REFERENCES task_lists(id) ON DELETE SET NULL');
          final users = await d.query('users', columns: ['id']);
          for (final user in users) {
            final userId = user['id'] as int;
            final inboxId = await d.insert('task_lists', {
              'user_id': userId,
              'name': 'Inbox',
              'sort_order': 0,
              'created_at': DateTime.now().toIso8601String(),
            });
            await d.update('tasks', {'list_id': inboxId},
                where: 'user_id = ? AND list_id IS NULL', whereArgs: [userId]);
          }
        }
      },
    );
  }

  Future<void> _createTrash(Database d) => d.execute('''CREATE TABLE trash(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          kind TEXT NOT NULL,
          title TEXT NOT NULL,
          payload TEXT NOT NULL,
          deleted_at TEXT NOT NULL)''');

  Future<void> _createArrivals(Database d) => d.execute('''CREATE TABLE arrivals(
          activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          scheduled_min INTEGER NOT NULL,
          arrived_min INTEGER NOT NULL,
          PRIMARY KEY(activity_id, date))''');

  Future<void> _createCheckins(Database d) => d.execute('''CREATE TABLE activity_checkins(
          activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          status TEXT NOT NULL,
          arrived_min INTEGER,
          completed_at TEXT,
          PRIMARY KEY(activity_id, date))''');

  Future<void> _createDailyFocus(Database d) => d.execute('''CREATE TABLE daily_focus(
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          PRIMARY KEY(user_id, date, task_id),
          UNIQUE(user_id, date, position))''');

  Future<void> _createRescueHistory(Database d) => d.execute('''CREATE TABLE rescue_history(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          delay_minutes INTEGER NOT NULL,
          created_at TEXT NOT NULL)''');


  Future<void> _createTaskCompletions(Database d) => d.execute('''CREATE TABLE task_completions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          task_id INTEGER NOT NULL,
          title TEXT NOT NULL,
          category TEXT NOT NULL,
          date TEXT NOT NULL,
          completed_at TEXT NOT NULL,
          UNIQUE(user_id, task_id, date))''');

  Future<void> _createDailyAdjustments(Database d) => d.execute('''CREATE TABLE daily_adjustments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          activity_id INTEGER,
          action TEXT NOT NULL,
          created_at TEXT NOT NULL)''');

  String _hash(String email, String password) =>
      sha256.convert(utf8.encode('$email:$password')).toString();

  Future<int?> currentUserId() async {
    final rows = await (await db).query('session', limit: 1);
    return rows.isEmpty ? null : rows.first['user_id'] as int;
  }

  Future<void> _startSession(int userId) async {
    final d = await db;
    await d.delete('session');
    await d.insert('session', {'user_id': userId});
  }

  Future<int?> register(String name, String email, String password) async {
    final d = await db;
    final mail = email.trim().toLowerCase();
    final existing = await d.query('users', where: 'email = ?', whereArgs: [mail]);
    if (existing.isNotEmpty) return null;
    final id = await d.insert('users', {
      'name': name.trim(),
      'email': mail,
      'password': _hash(mail, password),
    });
    await d.insert('task_lists', {
      'user_id': id,
      'name': 'Inbox',
      'sort_order': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    await _startSession(id);
    return id;
  }

  Future<int?> login(String email, String password) async {
    final mail = email.trim().toLowerCase();
    final rows = await (await db).query('users',
        where: 'email = ? AND password = ?',
        whereArgs: [mail, _hash(mail, password)]);
    if (rows.isEmpty) return null;
    final id = rows.first['id'] as int;
    await _startSession(id);
    return id;
  }

  Future<void> logout() async => (await db).delete('session');

  Future<Map<String, Object?>> user(int id) async =>
      (await (await db).query('users', where: 'id = ?', whereArgs: [id])).first;

  Future<void> updateUser(int id, Map<String, Object?> values) async =>
      (await db).update('users', values, where: 'id = ?', whereArgs: [id]);

  Future<void> completeOnboarding(int userId) async =>
      updateUser(userId, {'onboarding_done': 1});

  Future<List<Map<String, Object?>>> taskLists(int userId) async =>
      (await db).query('task_lists', where: 'user_id = ?', whereArgs: [userId], orderBy: 'sort_order, id');

  Future<int> createTaskList(int userId, String name) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT COALESCE(MAX(sort_order), 0) + 1 AS next FROM task_lists WHERE user_id = ?', [userId]);
    return d.insert('task_lists', {
      'user_id': userId,
      'name': name.trim(),
      'sort_order': rows.first['next'] as int,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> renameTaskList(int listId, String name) async =>
      (await db).update('task_lists', {'name': name.trim()}, where: 'id = ?', whereArgs: [listId]);

  Future<void> deleteTaskList(int userId, int listId) async {
    final d = await db;
    final inbox = await d.query('task_lists', where: 'user_id = ? AND name = ?', whereArgs: [userId, 'Inbox'], limit: 1);
    if (inbox.isEmpty || inbox.first['id'] == listId) return;
    await d.transaction((txn) async {
      await txn.update('tasks', {'list_id': inbox.first['id']}, where: 'list_id = ?', whereArgs: [listId]);
      await txn.delete('task_lists', where: 'id = ? AND user_id = ?', whereArgs: [listId, userId]);
    });
  }

  Future<List<Map<String, Object?>>> tasks(int userId, {bool includeAll = false}) async {
    final today = dateKey(DateTime.now());
    final dueFilter = includeAll ? '' : '''
          AND (t.repeat = 'none' OR (
            COALESCE(t.repeat_start, t.deadline, ?) <= ? AND (
              t.repeat = 'daily' OR (t.repeat = 'weekly' AND
                (',' || t.repeat_days || ',') LIKE '%,' ||
                CASE CAST(strftime('%w', ?) AS INTEGER) WHEN 0 THEN '7' ELSE CAST(strftime('%w', ?) AS TEXT) END || ',%')
            )
          ))''';
    final args = includeAll
        ? <Object?>[today, userId]
        : <Object?>[today, userId, today, today, today, today];
    return (await db).rawQuery('''
        SELECT t.id, t.user_id, t.title, t.description, t.category, t.list_id,
          COALESCE(l.name, 'Inbox') AS list_name, t.priority,
          t.deadline, t.duration, t.completed_at, t.repeat, t.repeat_days, t.repeat_start,
          t.scheduled_date, t.scheduled_start,
          CASE WHEN t.repeat = 'none' THEN t.done
               ELSE COALESCE((SELECT o.done FROM task_occurrences o
                 WHERE o.task_id = t.id AND o.date = ? LIMIT 1), 0) END AS done,
          (SELECT COUNT(*) FROM subtasks s WHERE s.task_id = t.id) AS steps,
          (SELECT COUNT(*) FROM subtasks s WHERE s.task_id = t.id AND s.done = 1) AS steps_done,
          (SELECT s.title FROM subtasks s WHERE s.task_id = t.id AND s.done = 0
             ORDER BY s.id LIMIT 1) AS next_step,
          (SELECT COUNT(*) FROM activities a WHERE a.task_id = t.id) AS scheduled_count
        FROM tasks t LEFT JOIN task_lists l ON l.id = t.list_id WHERE t.user_id = ? $dueFilter
        ORDER BY done,
          CASE t.priority WHEN 'High' THEN 0 WHEN 'Medium' THEN 1 ELSE 2 END,
          t.deadline IS NULL, t.deadline''', args);
  }

  Future<({String date, int start})?> firstFreeSlot(int userId, Map<String, Object?> task) async {
    final u = await user(userId);
    int mins(String v) {
      final p = v.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }
    final wake = mins(u['wake_time'] as String);
    final sleep = mins(u['sleep_time'] as String);
    final dayEnd = sleep > wake ? sleep : 1439;
    final length = task['duration'] as int;
    final deadline = task['deadline'] as String?;
    final now = DateTime.now();
    for (var n = 0; n < 7; n++) {
      final date = dateKey(DateTime(now.year, now.month, now.day + n));
      if (deadline != null && date.compareTo(deadline) > 0) break;
      var earliest = wake;
      if (n == 0) {
        final rounded = ((now.hour * 60 + now.minute + 4) ~/ 5) * 5;
        if (rounded > earliest) earliest = rounded;
      }
      final slot = findFreeSlot(await activitiesOn(userId, date), earliest, length, dayEnd);
      if (slot != null) return (date: date, start: slot);
    }
    return null;
  }

  Future<void> setTaskSchedule(Map<String, Object?> task, String? date, int? start) async {
    await saveTask(task['id'] as int, {
      'user_id': task['user_id'],
      'title': task['title'],
      'description': task['description'],
      'category': task['category'],
      'list_id': task['list_id'],
      'priority': task['priority'],
      'deadline': task['deadline'],
      'duration': task['duration'],
      'repeat': task['repeat'],
      'repeat_days': task['repeat_days'],
      'repeat_start': task['repeat_start'],
      'scheduled_date': date,
      'scheduled_start': date == null ? null : start,
    });
  }

  Future<int> saveTask(int? id, Map<String, Object?> values) async {
    final d = await db;
    final taskId = id == null
        ? await d.insert('tasks', values)
        : id;
    if (id != null) {
      await d.update('tasks', values, where: 'id = ?', whereArgs: [id]);
    }

    // A scheduled task owns exactly one recurring activity template. Keep it in
    // sync so Home, Calendar, Progress all use the same row.
    final linked = await d.query('activities', columns: ['id'],
        where: 'task_id = ?', whereArgs: [taskId], limit: 1);
    final scheduledDate = values['scheduled_date'] as String?;
    final scheduledStart = values['scheduled_start'] as int?;
    if (scheduledDate == null || scheduledStart == null) {
      if (linked.isNotEmpty) {
        await d.delete('activities', where: 'task_id = ?', whereArgs: [taskId]);
      }
    } else {
      final duration = (values['duration'] as int?) ?? 30;
      final end = (scheduledStart + duration).clamp(1, 1439);
      final repeat = (values['repeat'] as String?) ?? 'none';
      final repeatDays = repeat == 'weekly'
          ? ((values['repeat_days'] as String?) ?? '')
          : '';
      final activityValues = <String, Object?>{
        'user_id': values['user_id'],
        'title': values['title'],
        'category': values['category'],
        'date': scheduledDate,
        'start_min': scheduledStart,
        'end_min': end,
        'fixed': 0,
        'essential': 1,
        'alternative': '',
        'repeat': repeat,
        'repeat_days': repeatDays,
        'task_id': taskId,
      };
      if (linked.isEmpty) {
        await d.insert('activities', activityValues);
      } else {
        await d.update('activities', activityValues,
            where: 'id = ?', whereArgs: [linked.first['id']]);
      }
    }
    return taskId;
  }

  Future<void> setTaskDone(int id, bool done) async {
    final d = await db;
    final now = DateTime.now();
    final taskRows = await d.query('tasks', where: 'id = ?', whereArgs: [id], limit: 1);
    if (taskRows.isEmpty) return;
    final today = dateKey(now);
    final recurring = taskRows.first['repeat'] != 'none';
    if (recurring && !taskOccursOn(taskRows.first, today)) return;
    if (recurring) {
      await d.insert('task_occurrences', {
        'task_id': id, 'date': dateKey(now), 'done': done ? 1 : 0,
        'completed_at': done ? now.toIso8601String() : null,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      await d.update('tasks', {
        'done': done ? 1 : 0,
        'completed_at': done ? now.toIso8601String() : null,
      }, where: 'id = ?', whereArgs: [id]);
    }
    final linkedActivities = await d.query('activities', where: 'task_id = ?', whereArgs: [id]);
    for (final activity in linkedActivities) {
      if (!occursOn(activity, today)) continue;
      if (done) {
        await markActivityDone(activity['id'] as int, today);
      } else {
        await d.delete('activity_checkins',
            where: 'activity_id = ? AND date = ? AND status = ?',
            whereArgs: [activity['id'], today, 'done']);
      }
    }
    if (!done) {
      // If a user reopens today's task, Progress must no longer count it as a win.
      await d.delete('task_completions',
          where: 'task_id = ? AND date = ?', whereArgs: [id, today]);
      return;
    }
    final task = taskRows.first;
    await d.insert(
      'task_completions',
      {
        'user_id': task['user_id'],
        'task_id': id,
        'title': task['title'],
        'category': task['category'],
        'date': today,
        'completed_at': now.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTask(int id) async {
    final d = await db;
    await d.delete('activities', where: 'task_id = ?', whereArgs: [id]);
    await d.delete('tasks', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> subtasks(int taskId) async =>
      (await db).query('subtasks', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'id');

  Future<void> addSubtask(int taskId, String title) async =>
      (await db).insert('subtasks', {'task_id': taskId, 'title': title});

  Future<void> setSubtaskDone(int id, bool done) async => (await db)
      .update('subtasks', {'done': done ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<void> deleteSubtask(int id) async =>
      (await db).delete('subtasks', where: 'id = ?', whereArgs: [id]);

  Future<List<Activity>> activitiesOn(int userId, String date) async {
    final d = await db;
    final rows = await d.query('activities', where: 'user_id = ?', whereArgs: [userId]);
    final changes = await d.query('activity_exceptions', where: 'date = ?', whereArgs: [date]);
    return buildDay(rows, changes, date);
  }

  Future<int> saveActivity(int? id, Map<String, Object?> values) async {
    final d = await db;
    if (id == null) {
      return d.insert('activities', values);
    }
    await d.update('activities', values, where: 'id = ?', whereArgs: [id]);
    await d.delete('activity_exceptions',
        where: 'activity_id = ? AND skipped = 0', whereArgs: [id]);
    return id;
  }

  Future<Map<String, Object?>> activitySnapshot(int id) async {
    final d = await db;
    final rows = await d.query('activities', where: 'id = ?', whereArgs: [id]);
    final exceptions =
        await d.query('activity_exceptions', where: 'activity_id = ?', whereArgs: [id]);
    return {'row': rows.isEmpty ? null : rows.first, 'exceptions': exceptions};
  }

  Future<void> restoreActivitySnapshot(int id, Map<String, Object?> snapshot) async {
    final d = await db;
    final row = snapshot['row'] as Map<String, Object?>?;
    if (row == null) return;
    await d.transaction((txn) async {
      await txn.update('activities', row, where: 'id = ?', whereArgs: [id]);
      await txn.delete('activity_exceptions', where: 'activity_id = ?', whereArgs: [id]);
      for (final e in snapshot['exceptions'] as List<Map<String, Object?>>) {
        await txn.insert('activity_exceptions', e,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<Map<String, Object?>> daySnapshot(int userId, String date) async {
    final d = await db;
    final exceptions = await d.rawQuery('''
        SELECT e.* FROM activity_exceptions e
        JOIN activities a ON a.id = e.activity_id
        WHERE a.user_id = ? AND e.date = ?''', [userId, date]);
    final dates = await d.query('activities',
        columns: ['id', 'date'],
        where: 'user_id = ? AND repeat = ?',
        whereArgs: [userId, 'none']);
    final maxRows = await d.rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM activities');
    return {'exceptions': exceptions, 'dates': dates, 'maxId': maxRows.first['m']};
  }

  Future<void> restoreDaySnapshot(
      int userId, String date, Map<String, Object?> snapshot) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.rawDelete('''
          DELETE FROM activity_exceptions WHERE date = ?
          AND activity_id IN (SELECT id FROM activities WHERE user_id = ?)''',
          [date, userId]);
      for (final e in snapshot['exceptions'] as List<Map<String, Object?>>) {
        await txn.insert('activity_exceptions', e,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final a in snapshot['dates'] as List<Map<String, Object?>>) {
        await txn.update('activities', {'date': a['date']},
            where: 'id = ?', whereArgs: [a['id']]);
      }
      await txn.delete('activities',
          where: 'user_id = ? AND id > ?', whereArgs: [userId, snapshot['maxId']]);
    });
  }

  Future<void> unmarkActivityDone(int activityId, String date) async =>
      (await db).delete('activity_checkins',
          where: 'activity_id = ? AND date = ? AND status = ?',
          whereArgs: [activityId, date, 'done']);

  Future<List<Map<String, Object?>>> _bundleActivities(
      Database d, List<Map<String, Object?>> activities) async {
    final bundle = <Map<String, Object?>>[];
    for (final a in activities) {
      final id = a['id'];
      bundle.add({
        'row': a,
        'exceptions':
            await d.query('activity_exceptions', where: 'activity_id = ?', whereArgs: [id]),
        'checkins':
            await d.query('activity_checkins', where: 'activity_id = ?', whereArgs: [id]),
      });
    }
    return bundle;
  }

  Future<int> trashTask(int taskId) async {
    final d = await db;
    final rows = await d.query('tasks', where: 'id = ?', whereArgs: [taskId]);
    if (rows.isEmpty) return 0;
    final task = rows.first;
    final payload = {
      'task': task,
      'subtasks': await d.query('subtasks', where: 'task_id = ?', whereArgs: [taskId]),
      'occurrences':
          await d.query('task_occurrences', where: 'task_id = ?', whereArgs: [taskId]),
      'activities': await _bundleActivities(
          d, await d.query('activities', where: 'task_id = ?', whereArgs: [taskId])),
    };
    final id = await d.insert('trash', {
      'user_id': task['user_id'],
      'kind': 'task',
      'title': task['title'],
      'payload': jsonEncode(payload),
      'deleted_at': DateTime.now().toIso8601String(),
    });
    await deleteTask(taskId);
    return id;
  }

  Future<int> trashActivity(int activityId) async {
    final d = await db;
    final rows = await d.query('activities', where: 'id = ?', whereArgs: [activityId]);
    if (rows.isEmpty) return 0;
    final activity = rows.first;
    final payload = {'activities': await _bundleActivities(d, [activity])};
    final id = await d.insert('trash', {
      'user_id': activity['user_id'],
      'kind': 'activity',
      'title': activity['title'],
      'payload': jsonEncode(payload),
      'deleted_at': DateTime.now().toIso8601String(),
    });
    await d.delete('activities', where: 'id = ?', whereArgs: [activityId]);
    return id;
  }

  Map<String, Object?> _asMap(Object? value) => Map<String, Object?>.from(value as Map);

  List<Map<String, Object?>> _asMaps(Object? value) =>
      (value as List).map((e) => _asMap(e)).toList();

  Future<bool> restoreTrash(int trashId) async {
    final d = await db;
    final rows = await d.query('trash', where: 'id = ?', whereArgs: [trashId]);
    if (rows.isEmpty) return false;
    final payload = _asMap(jsonDecode(rows.first['payload'] as String));
    await d.transaction((txn) async {
      if (rows.first['kind'] == 'task') {
        await txn.insert('tasks', _asMap(payload['task']),
            conflictAlgorithm: ConflictAlgorithm.replace);
        for (final r in _asMaps(payload['subtasks'])) {
          await txn.insert('subtasks', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in _asMaps(payload['occurrences'])) {
          await txn.insert('task_occurrences', r,
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      for (final item in _asMaps(payload['activities'])) {
        final row = _asMap(item['row']);
        final taskId = row['task_id'];
        if (taskId != null) {
          final exists = await txn.query('tasks',
              columns: ['id'], where: 'id = ?', whereArgs: [taskId], limit: 1);
          if (exists.isEmpty) row['task_id'] = null;
        }
        await txn.insert('activities', row, conflictAlgorithm: ConflictAlgorithm.replace);
        for (final r in _asMaps(item['exceptions'])) {
          await txn.insert('activity_exceptions', r,
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final r in _asMaps(item['checkins'])) {
          await txn.insert('activity_checkins', r,
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      await txn.delete('trash', where: 'id = ?', whereArgs: [trashId]);
    });
    return true;
  }

  Future<void> purgeOldTrash() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
    await (await db).delete('trash', where: 'deleted_at < ?', whereArgs: [cutoff]);
  }

  Future<List<Map<String, Object?>>> trashItems(int userId) async {
    await purgeOldTrash();
    return (await db).query('trash',
        columns: ['id', 'kind', 'title', 'deleted_at'],
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'deleted_at DESC');
  }

  Future<void> deleteTrashForever(int trashId) async =>
      (await db).delete('trash', where: 'id = ?', whereArgs: [trashId]);

  Future<bool> verifyPassword(int userId, String password) async {
    final u = await user(userId);
    return u['password'] == _hash(u['email'] as String, password);
  }

  Future<void> deleteAccount(int userId) async {
    final d = await db;
    await d.delete('session');
    await d.delete('users', where: 'id = ?', whereArgs: [userId]);
  }

  Future<void> removeRescue(int id) async =>
      (await db).delete('rescue_history', where: 'id = ?', whereArgs: [id]);

  Future<void> removeAdjustment(int id) async =>
      (await db).delete('daily_adjustments', where: 'id = ?', whereArgs: [id]);

  Future<void> deleteActivity(int id) async =>
      (await db).delete('activities', where: 'id = ?', whereArgs: [id]);

  Future<void> changeForDay(int activityId, String date,
          {bool skipped = false, String? title, String? category, int? start, int? end, bool? fixed, bool? essential, String? alternative}) async =>
      (await db).insert(
          'activity_exceptions',
          {
            'activity_id': activityId,
            'date': date,
            'skipped': skipped ? 1 : 0,
            'title': title,
            'category': category,
            'start_min': start,
            'end_min': end,
            'fixed': fixed == null ? null : (fixed ? 1 : 0),
            'essential': essential == null ? null : (essential ? 1 : 0),
            'alternative': alternative,
          },
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> restoreDay(int activityId, String date) async =>
      (await db).delete('activity_exceptions',
          where: 'activity_id = ? AND date = ?', whereArgs: [activityId, date]);

  Future<void> postpone(Activity a, String date) async {
    final d = await db;
    final next = nextDay(date);
    if (a.repeat == 'none') {
      await d.delete('activity_exceptions', where: 'activity_id = ?', whereArgs: [a.id]);
      await d.update('activities', {'date': next}, where: 'id = ?', whereArgs: [a.id]);
      return;
    }
    await changeForDay(a.id, date, skipped: true);
    if (a.repeat == 'weekly') {
      final copy = Map<String, Object?>.from(a.row)
        ..remove('id')
        ..['date'] = next
        ..['repeat'] = 'none';
      await d.insert('activities', copy);
    }
  }

  Future<String?> energy(int userId, String date) async {
    final rows = await (await db).query('energy_logs',
        where: 'user_id = ? AND date = ?', whereArgs: [userId, date]);
    return rows.isEmpty ? null : rows.first['level'] as String;
  }

  Future<void> setEnergy(int userId, String date, String level) async =>
      (await db).insert('energy_logs', {'user_id': userId, 'date': date, 'level': level},
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Map<String, Object?>>> energyBetween(
      int userId, String fromDate, String toDate) async =>
      (await db).query('energy_logs',
          where: 'user_id = ? AND date >= ? AND date <= ?',
          whereArgs: [userId, fromDate, toDate], orderBy: 'date');

  Future<Map<int, Map<String, Object?>>> checkinsOn(int userId, String date) async {
    final rows = await (await db).rawQuery('''
        SELECT c.* FROM activity_checkins c
        JOIN activities a ON a.id = c.activity_id
        WHERE a.user_id = ? AND c.date = ?''', [userId, date]);
    return {for (final r in rows) r['activity_id'] as int: r};
  }

  Future<void> markActivityDone(int activityId, String date) async {
    final d = await db;
    await d.insert(
      'activity_checkins',
      {
        'activity_id': activityId,
        'date': date,
        'status': 'done',
        'completed_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, Object?>>> dailyFocus(int userId, String date) async =>
      (await db).rawQuery('''
        SELECT t.*, f.position,
          (SELECT COUNT(*) FROM activities a WHERE a.task_id = t.id) AS scheduled_count
        FROM daily_focus f JOIN tasks t ON t.id = f.task_id
        WHERE f.user_id = ? AND f.date = ?
        ORDER BY f.position''', [userId, date]);

  Future<Set<int>> dailyFocusIds(int userId, String date) async {
    final rows = await (await db).query('daily_focus',
        columns: ['task_id'], where: 'user_id = ? AND date = ?', whereArgs: [userId, date]);
    return {for (final r in rows) r['task_id'] as int};
  }

  Future<void> saveDailyFocus(int userId, String date, List<int> taskIds) async {
    final d = await db;
    final unique = taskIds.toSet().take(3).toList();
    await d.transaction((txn) async {
      await txn.delete('daily_focus', where: 'user_id = ? AND date = ?', whereArgs: [userId, date]);
      for (var i = 0; i < unique.length; i++) {
        await txn.insert('daily_focus', {
          'user_id': userId,
          'date': date,
          'task_id': unique[i],
          'position': i + 1,
        });
      }
    });
  }

  Future<void> addDailyFocus(int userId, String date, int taskId) async {
    final d = await db;
    final current = await dailyFocusIds(userId, date);
    if (current.contains(taskId) || current.length >= 3) return;
    final rows = await d.query('daily_focus',
        columns: ['position'], where: 'user_id = ? AND date = ?', whereArgs: [userId, date]);
    final maxPosition = rows.isEmpty
        ? 0
        : rows.map((r) => r['position'] as int).fold<int>(0, (a, b) => a > b ? a : b);
    await d.insert('daily_focus', {
      'user_id': userId,
      'date': date,
      'task_id': taskId,
      'position': maxPosition + 1,
    });
  }

  Future<void> removeDailyFocus(int userId, String date, int taskId) async {
    final current = (await dailyFocus(userId, date))
        .where((t) => t['id'] != taskId)
        .map((t) => t['id'] as int)
        .toList();
    await saveDailyFocus(userId, date, current);
  }

  Future<int> recordRescue(int userId, String date, int delayMinutes) async =>
      (await db).insert('rescue_history', {
        'user_id': userId,
        'date': date,
        'delay_minutes': delayMinutes,
        'created_at': DateTime.now().toIso8601String(),
      });

  Future<int> rescueCount(int userId) async {
    final rows = await (await db).rawQuery(
        'SELECT COUNT(*) AS total FROM rescue_history WHERE user_id = ?', [userId]);
    return rows.first['total'] as int;
  }

  Future<Set<String>> rescueDatesBetween(
      int userId, String fromDate, String toDate) async {
    final rows = await (await db).query(
      'rescue_history',
      columns: ['date'],
      distinct: true,
      where: 'user_id = ? AND date >= ? AND date <= ?',
      whereArgs: [userId, fromDate, toDate],
    );
    return {for (final row in rows) row['date'] as String};
  }


  Future<List<Map<String, Object?>>> completedActivitiesBetween(
      int userId, String fromDate, String toDate) async =>
      (await db).rawQuery('''
        SELECT c.date, c.activity_id, a.title, a.task_id
        FROM activity_checkins c JOIN activities a ON a.id = c.activity_id
        WHERE a.user_id = ? AND c.status = 'done' AND c.date >= ? AND c.date <= ?
        ORDER BY c.date''', [userId, fromDate, toDate]);

  Future<List<Map<String, Object?>>> taskCompletionsBetween(
      int userId, String fromDate, String toDate) async =>
      (await db).query(
        'task_completions',
        where: 'user_id = ? AND date >= ? AND date <= ?',
        whereArgs: [userId, fromDate, toDate],
        orderBy: 'date, completed_at',
      );

  Future<int> recordDailyAdjustment(
      int userId, String date, int? activityId, String action) async =>
      (await db).insert('daily_adjustments', {
        'user_id': userId,
        'date': date,
        'activity_id': activityId,
        'action': action,
        'created_at': DateTime.now().toIso8601String(),
      });

  Future<bool> dailyAdjustmentExists(int userId, String date, String action) async {
    final rows = await (await db).query('daily_adjustments',
        columns: ['id'],
        where: 'user_id = ? AND date = ? AND action = ?',
        whereArgs: [userId, date, action],
        limit: 1);
    return rows.isNotEmpty;
  }

  Future<Set<String>> lowEnergyAdjustedDates(
      int userId, String fromDate, String toDate) async {
    final rows = await (await db).rawQuery('''
      SELECT DISTINCT l.date
      FROM daily_adjustments d
      JOIN energy_logs l ON l.user_id = d.user_id AND l.date = d.date
      WHERE d.user_id = ? AND d.action = 'low_energy_rescue' AND l.level = 'Low'
        AND d.date >= ? AND d.date <= ?
      UNION
      SELECT DISTINCT e.date
      FROM activity_exceptions e
      JOIN activities a ON a.id = e.activity_id
      JOIN energy_logs l ON l.user_id = a.user_id AND l.date = e.date
      WHERE a.user_id = ? AND l.level = 'Low'
        AND e.date >= ? AND e.date <= ?
    ''', [userId, fromDate, toDate, userId, fromDate, toDate]);
    return {for (final row in rows) row['date'] as String};
  }
}
