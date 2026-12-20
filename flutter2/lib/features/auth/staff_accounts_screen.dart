import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/providers.dart';
import '../../core/repository.dart';
import '../../core/widgets.dart';

final staffAccountsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(repoProvider).staffAccounts(),
);

class StaffAccountsScreen extends ConsumerStatefulWidget {
  const StaffAccountsScreen({super.key});

  @override
  ConsumerState<StaffAccountsScreen> createState() =>
      _StaffAccountsScreenState();
}

class _StaffAccountsScreenState extends ConsumerState<StaffAccountsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _temporaryPassword = TextEditingController();
  String _role = 'staff';
  bool _saving = false;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _temporaryPassword.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final result = await ref.read(repoProvider).createStaffAccount({
        'email': _email.text.trim(),
        'full_name': _name.text.trim(),
        'role': _role,
        if (_temporaryPassword.text.isNotEmpty)
          'temporary_password': _temporaryPassword.text,
      });
      if (!mounted) return;
      _email.clear();
      _name.clear();
      _temporaryPassword.clear();
      ref.invalidate(staffAccountsProvider);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.tr('staff_account_created')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('temporary_password_notice')),
              const SizedBox(height: 8),
              SelectableText(result['temporary_password'] as String),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.tr('close')),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (mounted) snack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(8),
        children: [
          PageHeader(context.tr('staff_accounts')),
          SectionCard(
            title: context.tr('create_staff_account'),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _name,
                    decoration:
                        InputDecoration(labelText: context.tr('full_name')),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? context.tr('required')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(labelText: context.tr('email')),
                    validator: (value) => value == null || !value.contains('@')
                        ? context.tr('invalid_email')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  NullableDropdown(
                    label: context.tr('role'),
                    value: _role,
                    options: const ['staff', 'admin'],
                    allowNull: false,
                    onChanged: (value) => setState(() => _role = value!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _temporaryPassword,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: context.tr('temporary_password_optional'),
                    ),
                    validator: (value) =>
                        value != null && value.isNotEmpty && value.length < 8
                            ? context.tr('password_too_short')
                            : null,
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _create,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: Text(context.tr('create')),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: context.tr('staff_accounts'),
            trailing: IconButton(
              tooltip: context.tr('retry'),
              onPressed: () => ref.invalidate(staffAccountsProvider),
              icon: const Icon(Icons.refresh),
            ),
            child: AsyncBody<List<Json>>(
              value: ref.watch(staffAccountsProvider),
              onRetry: () => ref.invalidate(staffAccountsProvider),
              builder: (accounts) => Column(
                children: [
                  for (final account in accounts)
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(account['full_name'] as String),
                      subtitle: Text(account['email'] as String),
                      trailing: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(context.tr(account['role'] as String)),
                          const SizedBox(width: 8),
                          if (account['must_change_password'] == true)
                            const Icon(Icons.lock_clock_outlined, size: 18),
                          if (account['active'] != true)
                            const Icon(Icons.block_outlined, size: 18),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
}
