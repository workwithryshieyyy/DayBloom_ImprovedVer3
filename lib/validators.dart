String? validateName(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Name is required.' : null;

String? validateEmail(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
        ? null
        : 'Please enter a valid email address.';

String? validatePassword(String? v) =>
    (v ?? '').length < 6 ? 'Password must be at least 6 characters.' : null;

String? validateTitle(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Task title is required.' : null;

String? validateDuration(String? v) {
  final n = int.tryParse((v ?? '').trim());
  return (n == null || n <= 0) ? 'Enter a duration greater than 0.' : null;
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
