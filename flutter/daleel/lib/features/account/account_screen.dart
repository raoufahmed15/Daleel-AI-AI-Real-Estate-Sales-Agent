import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _support = [];
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ref.read(customerTokenProvider);
    if (token == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(repoProvider);
      await repo.customerMe(token);
      final account = await repo.catalogAccount();
      final customerId = account['customer_id'] as String?;
      final support = customerId == null
          ? <Map<String, dynamic>>[]
          : await repo.catalogSupport(customerId);
      final requests = await repo.catalogRequests();
      if (!mounted) return;
      setState(() {
        _account = account;
        _support = support;
        _requests = requests;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _message.text.trim();
    final customerId = _account?['customer_id'] as String?;
    if (text.isEmpty || customerId == null) return;
    await ref.read(repoProvider).sendCatalogSupportMessage(customerId, text);
    _message.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final staffToken = ref.watch(staffTokenProvider);
    if (staffToken != null) {
      return _StaffPanel(token: staffToken);
    }
    final customerToken = ref.watch(customerTokenProvider);
    if (customerToken == null) {
      return const AccountAuthGate();
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        children: [
          SectionCard(
            title: 'تعذر تحميل الحساب',
            child: Text(_error!),
          ),
        ],
      );
    }
    final favorites = (_account?['favorites'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final viewings = (_account?['viewings'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final customerId = _account?['customer_id'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          'حسابي',
          actions: [
            TextButton(
              onPressed: () async {
                final token = ref.read(customerTokenProvider);
                if (token != null) {
                  await ref.read(repoProvider).logoutCustomer(token);
                }
                final preferences = await SharedPreferences.getInstance();
                await preferences.remove('customer_token');
                if (mounted) {
                  ref.read(customerTokenProvider.notifier).state = null;
                  setState(() {
                    _account = null;
                    _support = [];
                    _requests = [];
                  });
                }
              },
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'حجوزاتي'),
            Tab(text: 'المفضلة'),
            Tab(text: 'طلباتي'),
            Tab(text: 'الدعم'),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _ViewingsTab(viewings: viewings),
              _FavoritesTab(favorites: favorites),
              _RequestsTab(requests: _requests),
              _SupportTab(
                support: _support,
                customerId: customerId,
                message: _message,
                onSend: _sendMessage,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StaffPanel extends ConsumerStatefulWidget {
  const _StaffPanel({required this.token});
  final String token;

  @override
  ConsumerState<_StaffPanel> createState() => _StaffPanelState();
}

class _StaffPanelState extends ConsumerState<_StaffPanel> {
  Map<String, dynamic>? _staff;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final staff = await ref.read(repoProvider).staffMe(widget.token);
      if (!mounted) return;
      setState(() {
        _staff = staff;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _logout() async {
    try {
      await ref.read(repoProvider).logoutStaff(widget.token);
    } catch (error) {
      if (mounted) snack(context, error.toString(), error: true);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('staff_token');
    if (mounted) {
      ref.read(staffTokenProvider.notifier).state = null;
      ref.invalidate(staffProfileProvider(widget.token));
      ref.read(navIndexProvider.notifier).state = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        children: [
          SectionCard(title: 'تعذر تحميل لوحة الفريق', child: Text(_error!)),
        ],
      );
    }
    final role = '${_staff?['role']}';
    final admin = role == 'admin';
    return ListView(
      children: [
        PageHeader(
          'لوحة ${admin ? 'الإدارة' : 'الفريق'}',
          actions: [
            TextButton(onPressed: _logout, child: const Text('تسجيل الخروج')),
          ],
        ),
        SectionCard(
          title: '${_staff?['full_name']}',
          child: Column(
            children: [
              InfoRow('الدور', admin ? 'مدير' : 'موظف'),
              InfoRow(
                'حالة كلمة المرور',
                _staff?['must_change_password'] == true
                    ? 'تغيير مطلوب'
                    : 'محدّثة',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_staff?['must_change_password'] == true)
          _StaffPasswordChange(
            onChanged: () {
              ref.invalidate(staffProfileProvider(widget.token));
              _load();
            },
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 560
                      ? 2
                      : 1;
              final items = [
                ('الرئيسية', 1, Icons.dashboard_outlined),
                ('العملاء', 2, Icons.people_outline),
                ('الوحدات', 3, Icons.apartment),
                ('المحادثات', 4, Icons.chat_outlined),
                ('إدارة العملاء', 5, Icons.account_tree_outlined),
                ('المعاينات', 6, Icons.event_available_outlined),
                ('الدعم الفني', 7, Icons.support_agent),
                if (admin) ('التكاملات', 8, Icons.extension_outlined),
                if (admin) ('الإعدادات', 10, Icons.settings_outlined),
              ];
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: columns == 1 ? 3.2 : 1.7,
                children: [
                  for (final item in items)
                    Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () =>
                            ref.read(navIndexProvider.notifier).state = item.$2,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Icon(item.$3,
                                  color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.$1,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class AccountAuthGate extends ConsumerStatefulWidget {
  const AccountAuthGate({super.key});

  @override
  ConsumerState<AccountAuthGate> createState() => _AccountAuthGateState();
}

class _AccountAuthGateState extends ConsumerState<AccountAuthGate>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _loginIdentifier = TextEditingController();
  final _loginPassword = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _registerPassword = TextEditingController();
  bool _marketing = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _loginIdentifier.dispose();
    _loginPassword.dispose();
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _registerPassword.dispose();
    super.dispose();
  }

  Future<void> _saveToken(Map<String, dynamic> result) async {
    final token = result['access_token'] as String?;
    if (token == null) {
      throw StateError('${result['detail'] ?? 'تعذر تسجيل الدخول'}');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('staff_token');
    await preferences.remove('guest_chat_used');
    await preferences.setString('customer_token', token);
    ref.read(staffTokenProvider.notifier).state = null;
    ref.read(customerTokenProvider.notifier).state = token;
    ref.read(navIndexProvider.notifier).state = 1;
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(repoProvider).loginCustomer(
            identifier: _loginIdentifier.text.trim(),
            password: _loginPassword.text,
          );
      await _saveToken(result);
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(repoProvider).registerCustomer(
            fullName: _fullName.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            password: _registerPassword.text,
            marketingOptIn: _marketing,
          );
      await _saveToken(result);
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _staffLogin() async {
    final identifier = TextEditingController();
    final password = TextEditingController();
    String? dialogError;
    final result = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('دخول الموظف أو المدير'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: identifier,
                  decoration:
                      const InputDecoration(labelText: 'الإيميل أو الموبايل'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'الباسورد'),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    dialogError!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final value = await ref.read(repoProvider).loginStaff(
                        identifier: identifier.text.trim(),
                        password: password.text,
                      );
                  if (value['access_token'] == null) {
                    setDialogState(() {
                      dialogError =
                          '${value['detail'] ?? 'بيانات دخول الموظف غير صحيحة'}';
                    });
                    return;
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, value);
                  }
                } catch (error) {
                  setDialogState(() => dialogError = error.toString());
                }
              },
              child: const Text('دخول'),
            ),
          ],
        ),
      ),
    );
    identifier.dispose();
    password.dispose();
    if (result == null || !mounted) return;
    final token = result['access_token'] as String?;
    if (token == null) return;

    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('customer_token');
    await preferences.setString('staff_token', token);
    ref.read(customerTokenProvider.notifier).state = null;
    ref.read(staffTokenProvider.notifier).state = token;
    ref.read(navIndexProvider.notifier).state = 1;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colors.outline.withValues(alpha: .45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/logo.png', width: 70, height: 70),
                const SizedBox(height: 10),
                Text(
                  'دليل',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 16),
                TabBar(
                  controller: _tabs,
                  tabs: const [
                    Tab(text: 'تسجيل الدخول'),
                    Tab(text: 'إنشاء حساب'),
                  ],
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SectionCard(
                      title: 'تعذر المتابعة',
                      child: Text(_error!),
                    ),
                  ),
                SizedBox(
                  height: 340,
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      ListView(
                        children: [
                          TextField(
                            controller: _loginIdentifier,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'الإيميل أو الموبايل',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _loginPassword,
                            obscureText: true,
                            decoration:
                                const InputDecoration(labelText: 'الباسورد'),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _login,
                            child: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Text('تسجيل الدخول'),
                          ),
                        ],
                      ),
                      ListView(
                        children: [
                          TextField(
                            controller: _fullName,
                            decoration: const InputDecoration(
                                labelText: 'الاسم الكامل'),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration:
                                const InputDecoration(labelText: 'الإيميل'),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration:
                                const InputDecoration(labelText: 'الموبايل'),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _registerPassword,
                            obscureText: true,
                            decoration:
                                const InputDecoration(labelText: 'الباسورد'),
                          ),
                          Material(
                            color: colors.surface,
                            child: CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                  'أوافق على استلام العروض على الإيميل'),
                              value: _marketing,
                              onChanged: (value) {
                                setState(() => _marketing = value ?? false);
                              },
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: _busy ? null : _register,
                            child: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Text('إنشاء حساب'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _staffLogin,
                  child: const Text('دخول الموظف أو المدير'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerAuth extends ConsumerStatefulWidget {
  const _CustomerAuth({required this.onSignedIn});
  final Future<void> Function() onSignedIn;

  @override
  ConsumerState<_CustomerAuth> createState() => _CustomerAuthState();
}

class _CustomerAuthState extends ConsumerState<_CustomerAuth>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _loginIdentifier = TextEditingController();
  final _loginPassword = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _registerPassword = TextEditingController();
  bool _marketing = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _loginIdentifier.dispose();
    _loginPassword.dispose();
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _registerPassword.dispose();
    super.dispose();
  }

  Future<void> _saveToken(Map<String, dynamic> result) async {
    final token = result['access_token'] as String?;
    if (token == null) {
      throw StateError('${result['detail'] ?? 'تعذر تسجيل الدخول'}');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('customer_token', token);
    ref.read(customerTokenProvider.notifier).state = token;
    ref.read(navIndexProvider.notifier).state = 1;
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(repoProvider).loginCustomer(
            identifier: _loginIdentifier.text.trim(),
            password: _loginPassword.text,
          );
      await _saveToken(result);
      await widget.onSignedIn();
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(repoProvider).registerCustomer(
            fullName: _fullName.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            password: _registerPassword.text,
            marketingOptIn: _marketing,
          );
      await _saveToken(result);
      await widget.onSignedIn();
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _staffLogin() async {
    final identifier = TextEditingController();
    final password = TextEditingController();
    final result = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('دخول الموظف أو المدير'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: identifier,
                decoration:
                    const InputDecoration(labelText: 'الإيميل أو الموبايل'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'الباسورد'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final value = await ref.read(repoProvider).loginStaff(
                      identifier: identifier.text.trim(),
                      password: password.text,
                    );
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext, value);
                }
              } catch (_) {}
            },
            child: const Text('دخول'),
          ),
        ],
      ),
    );
    identifier.dispose();
    password.dispose();
    if (result == null) return;
    final token = result['access_token'] as String?;
    if (token == null) {
      setState(() =>
          _error = '${result['detail'] ?? 'بيانات دخول الموظف غير صحيحة'}');
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('staff_token', token);
    ref.read(staffTokenProvider.notifier).state = token;
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          children: [
            PageHeader('حسابي'),
            TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'دخول'),
                Tab(text: 'حساب جديد'),
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              SectionCard(title: 'تعذر المتابعة', child: Text(_error!)),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  ListView(
                    children: [
                      TextField(
                        controller: _loginIdentifier,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'الإيميل أو الموبايل',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _loginPassword,
                        obscureText: true,
                        decoration:
                            const InputDecoration(labelText: 'الباسورد'),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _login,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('دخول'),
                      ),
                    ],
                  ),
                  ListView(
                    children: [
                      TextField(
                        controller: _fullName,
                        decoration:
                            const InputDecoration(labelText: 'الاسم الكامل'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'الإيميل'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'الموبايل'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _registerPassword,
                        obscureText: true,
                        decoration:
                            const InputDecoration(labelText: 'الباسورد'),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title:
                            const Text('أوافق على استلام العروض على الإيميل'),
                        value: _marketing,
                        onChanged: (value) {
                          setState(() => _marketing = value ?? false);
                        },
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _busy ? null : _register,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('إنشاء حساب'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _staffLogin,
              child: const Text('دخول الموظف أو المدير'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffPasswordChange extends ConsumerStatefulWidget {
  const _StaffPasswordChange({required this.onChanged});
  final VoidCallback onChanged;

  @override
  ConsumerState<_StaffPasswordChange> createState() =>
      _StaffPasswordChangeState();
}

class _StaffPasswordChangeState extends ConsumerState<_StaffPasswordChange> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_new.text.length < 8) {
      snack(context, 'الباسورد يجب ألا يقل عن 8 أحرف', error: true);
      return;
    }
    if (_new.text != _confirm.text) {
      snack(context, 'الباسوردان غير متطابقين', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).changeStaffPassword(
            currentPassword: _current.text,
            newPassword: _new.text,
          );
      if (!mounted) return;
      _current.clear();
      _new.clear();
      _confirm.clear();
      snack(context, 'تم تغيير الباسورد');
      widget.onChanged();
    } catch (error) {
      if (mounted) snack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'غيّر الباسورد المؤقت للمتابعة',
        child: Column(
          children: [
            TextField(
              controller: _current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'الباسورد الحالي'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _new,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'الباسورد الجديد'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'تأكيد الباسورد الجديد'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('حفظ ومتابعة'),
            ),
          ],
        ),
      );
}

class _ViewingsTab extends StatelessWidget {
  const _ViewingsTab({required this.viewings});
  final List<Map<String, dynamic>> viewings;

  @override
  Widget build(BuildContext context) {
    if (viewings.isEmpty) {
      return const Center(child: Text('لا توجد حجوزات معاينة'));
    }
    return ListView.separated(
      itemCount: viewings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = viewings[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: StatusChip('${item['status']}'),
          child: Column(
            children: [
              InfoRow('الوحدة', '${item['unit_code'] ?? '-'}'),
              InfoRow('المشروع', '${item['project_name'] ?? '-'}'),
              InfoRow('الموعد', '${item['starts_at'] ?? '-'}'),
            ],
          ),
        );
      },
    );
  }
}

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({required this.favorites});
  final List<Map<String, dynamic>> favorites;

  @override
  Widget build(BuildContext context) {
    if (favorites.isEmpty) {
      return const Center(child: Text('لا توجد وحدات مفضلة'));
    }
    return ListView.separated(
      itemCount: favorites.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = favorites[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: const Icon(Icons.favorite, size: 18),
          child: Column(
            children: [
              InfoRow('المشروع', '${item['project_name'] ?? '-'}'),
              InfoRow('أضيفت في', '${item['created_at'] ?? '-'}'),
            ],
          ),
        );
      },
    );
  }
}

class _RequestsTab extends StatelessWidget {
  const _RequestsTab({required this.requests});
  final List<Map<String, dynamic>> requests;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) {
      return const Center(child: Text('لا توجد طلبات أسعار'));
    }
    return ListView.separated(
      itemCount: requests.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = requests[index];
        return SectionCard(
          title: '${item['code']}',
          trailing: StatusChip('${item['status']}'),
          child: Column(
            children: [
              InfoRow('السبب', '${item['reason']}'),
              InfoRow(
                'الوحدات',
                '${item['unit_count'] ?? 0}',
              ),
              InfoRow('الحالة', '${item['status']}'),
              if (item['decision_note'] != null)
                InfoRow('قرار الفريق', '${item['decision_note']}'),
            ],
          ),
        );
      },
    );
  }
}

class _SupportTab extends StatelessWidget {
  const _SupportTab({
    required this.support,
    required this.customerId,
    required this.message,
    required this.onSend,
  });
  final List<Map<String, dynamic>> support;
  final String? customerId;
  final TextEditingController message;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final messages = <Map<String, dynamic>>[];
    for (final thread in support) {
      messages.addAll(
        (thread['messages'] as List? ?? const []).cast<Map<String, dynamic>>(),
      );
    }
    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? const Center(child: Text('لا توجد محادثات دعم'))
              : ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (_, index) {
                    final item = messages[index];
                    final isCustomer = item['author'] == 'customer';
                    return Align(
                      alignment: isCustomer
                          ? AlignmentDirectional.centerEnd
                          : AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isCustomer ? 'أنت' : 'فريق الدعم',
                                  style:
                                      Theme.of(context).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text('${item['body']}'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: message,
                enabled: customerId != null,
                maxLines: 3,
                decoration:
                    const InputDecoration(hintText: 'اكتب رسالتك للدعم'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: customerId == null ? null : onSend,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }
}
