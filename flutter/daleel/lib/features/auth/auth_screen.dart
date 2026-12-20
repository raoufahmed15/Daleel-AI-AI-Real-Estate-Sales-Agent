import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/l10n.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.staffLogin = false});

  final bool staffLogin;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  late bool _staffLogin;

  @override
  void initState() {
    super.initState();
    _staffLogin = widget.staffLogin;
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final api = ApiClient(ref.read(baseUrlProvider));
      final body = <String, dynamic>{
        'email': _email.text.trim(),
        'password': _password.text,
        if (_register) 'full_name': _name.text.trim(),
        if (!_staffLogin && ref.read(guestTokenProvider) != null)
          'guest_token': ref.read(guestTokenProvider),
      };
      final path = _register
          ? '/api/auth/register'
          : _staffLogin
              ? '/api/auth/staff/login'
              : '/api/auth/login';
      final response = await api.post(path, body: body) as Map<String, dynamic>;
      await acceptSession(ref, response);
      if (mounted) {
        snack(context, context.tr('auth_success'));
      }
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _register
        ? context.tr('register')
        : _staffLogin
            ? context.tr('staff_sign_in')
            : context.tr('customer_sign_in');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(context.tr('auth_explanation')),
                  const SizedBox(height: 20),
                  if (_register) ...[
                    TextFormField(
                      controller: _name,
                      decoration:
                          InputDecoration(labelText: context.tr('full_name')),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                              ? context.tr('required')
                              : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(labelText: context.tr('email')),
                    validator: (value) =>
                        (value == null || !value.contains('@'))
                            ? context.tr('invalid_email')
                            : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration:
                        InputDecoration(labelText: context.tr('password')),
                    validator: (value) => (value == null || value.isEmpty)
                        ? context.tr('required')
                        : _register && value.length < 8
                            ? context.tr('password_too_short')
                            : null,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(title),
                  ),
                  if (!_staffLogin) ...[
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _register = !_register),
                      child: Text(_register
                          ? context.tr('already_have_account')
                          : context.tr('create_account')),
                    ),
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _staffLogin = true;
                                _register = false;
                              }),
                      icon: const Icon(Icons.badge_outlined),
                      label: Text(context.tr('staff_sign_in')),
                    ),
                  ] else
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _staffLogin = false;
                                _register = false;
                              }),
                      child: Text(context.tr('customer_sign_in')),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('password_reset_unavailable'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TemporaryPasswordScreen extends ConsumerStatefulWidget {
  const TemporaryPasswordScreen({super.key});

  @override
  ConsumerState<TemporaryPasswordScreen> createState() =>
      _TemporaryPasswordScreenState();
}

class _TemporaryPasswordScreenState
    extends ConsumerState<TemporaryPasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_next.text.length < 8) {
      snack(context, context.tr('password_too_short'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).post('/api/auth/change-password', body: {
        'current_password': _current.text,
        'new_password': _next.text,
      });
      final account = ref.read(accountProvider);
      if (account != null) {
        ref.read(accountProvider.notifier).state = AccountSession(
          id: account.id,
          email: account.email,
          fullName: account.fullName,
          role: account.role,
        );
      }
      if (mounted) snack(context, context.tr('password_changed'));
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.tr('temporary_password_title'),
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(context.tr('temporary_password_explanation')),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _current,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: context.tr('current_password')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _next,
                    obscureText: true,
                    decoration:
                        InputDecoration(labelText: context.tr('new_password')),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _change,
                    child: Text(context.tr('save_new_password')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
