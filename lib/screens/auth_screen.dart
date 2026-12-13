import 'package:flutter/material.dart';
import '../db.dart';
import '../theme.dart';
import '../validators.dart';
import 'home_shell.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _registering = false;
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final id = _registering
        ? await AppDb.instance.register(_name.text, _email.text, _password.text)
        : await AppDb.instance.login(_email.text, _password.text);
    if (id != null) await loadThemeFor(id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_registering
              ? 'That email is already registered.'
              : 'Incorrect email or password.')));
      return;
    }
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeShell(userId: id)));
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          String? Function(String?) validator,
          {bool secret = false, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: c,
          obscureText: secret && _hidden,
          keyboardType: type,
          validator: validator,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            suffixIcon: secret
                ? IconButton(
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(_hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined))
                : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [cs.primaryContainer, cs.surface, cs.secondaryContainer],
              stops: const [0, 0.55, 1],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                              colors: [cs.primary, cs.secondary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight),
                          boxShadow: [
                            BoxShadow(
                                color: cs.primary.withAlpha(70),
                                blurRadius: 24,
                                offset: const Offset(0, 10))
                          ],
                        ),
                        child: Icon(Icons.local_florist_rounded,
                            size: 60, color: cs.onPrimary),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('DayBloom',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 38, fontWeight: FontWeight.w900, color: cs.primary)),
                    Text('Bloom Through Your Busiest Days',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 28),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(_registering ? 'Create your account' : 'Welcome back',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 16),
                            if (_registering)
                              _field(_name, 'Name', Icons.person_rounded, validateName),
                            _field(_email, 'Email', Icons.mail_rounded, validateEmail,
                                type: TextInputType.emailAddress),
                            _field(_password, 'Password', Icons.lock_rounded, validatePassword,
                                secret: true),
                            if (_registering)
                              _field(
                                  _confirm,
                                  'Confirm password',
                                  Icons.lock_outline_rounded,
                                  (v) => v == _password.text ? null : 'Passwords do not match.',
                                  secret: true),
                            const SizedBox(height: 4),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              child: Text(_registering ? 'Create account' : 'Log in'),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                _registering = !_registering;
                                _form.currentState?.reset();
                              }),
                              child: Text(_registering
                                  ? 'I already have an account'
                                  : 'Create a new account'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
