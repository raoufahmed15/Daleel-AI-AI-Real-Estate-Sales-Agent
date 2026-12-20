import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/chat/rag_chat_screen.dart';
import '../features/bookings/bookings_screen.dart';
import '../features/conversations/conversation_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/handoffs/handoffs_screen.dart';
import '../features/integrations/integrations_screen.dart';
import '../features/leads/crm_screen.dart';
import '../features/leads/leads_screen.dart';
import '../features/properties/catalog_screen.dart';
import '../features/account/account_screen.dart';
import '../features/settings/settings_screen.dart';
import 'l10n.dart';
import 'providers.dart';

class _Dest {
  const _Dest(this.key, this.icon, this.builder);
  final String key;
  final IconData icon;
  final Widget Function() builder;
}

final _dests = <_Dest>[
  _Dest('nav_chat', Icons.chat_bubble_outline, () => const RagChatScreen()),
  _Dest(
      'nav_dashboard', Icons.dashboard_outlined, () => const DashboardScreen()),
  _Dest('nav_leads', Icons.people_outline, () => const LeadsScreen()),
  _Dest('nav_properties', Icons.apartment, () => const CatalogScreen()),
  _Dest('nav_conversation', Icons.chat_outlined,
      () => const ConversationScreen()),
  _Dest('nav_crm', Icons.account_tree_outlined, () => const CrmScreen()),
  _Dest('nav_bookings', Icons.event_available_outlined,
      () => const BookingsScreen()),
  _Dest('nav_handoffs', Icons.support_agent, () => const HandoffsScreen()),
  _Dest('nav_integrations', Icons.extension_outlined,
      () => const IntegrationsScreen()),
  _Dest('account', Icons.person_outline, () => const AccountScreen()),
  _Dest('nav_settings', Icons.settings_outlined, () => const SettingsScreen()),
];

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final staffToken = ref.watch(staffTokenProvider);
    final customerToken = ref.watch(customerTokenProvider);
    final customerProfile = staffToken == null && customerToken != null
        ? ref.watch(customerProfileProvider(customerToken))
        : null;
    if (customerProfile?.isLoading == true) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (customerProfile?.hasError == true) {
      return _accessCheckError(
        message: 'تعذر التحقق من جلسة العميل.',
        onRetry: () => ref.invalidate(customerProfileProvider(customerToken!)),
        onSignOut: _clearCustomerSession,
      );
    }
    final staffProfile =
        staffToken == null ? null : ref.watch(staffProfileProvider(staffToken));
    if (staffProfile?.isLoading == true) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (staffProfile?.hasError == true) {
      return _accessCheckError(
        message: 'تعذر التحقق من صلاحيات حساب الفريق.',
        onRetry: () => ref.invalidate(staffProfileProvider(staffToken!)),
        onSignOut: _clearStaffSession,
      );
    }
    final staff = staffProfile?.asData?.value;
    final isStaff = staff != null;
    final admin = staff?['role'] == 'admin';
    final mustChangePassword = staff?['must_change_password'] == true;
    final allowedIndices = isStaff
        ? mustChangePassword
            ? const [9]
            : [
                1,
                2,
                3,
                4,
                5,
                6,
                7,
                9,
                if (admin) 8,
                if (admin) 10,
              ]
        : const [0, 1, 3, 9];
    final requestedIndex = ref.watch(navIndexProvider);
    final index = allowedIndices.contains(requestedIndex)
        ? requestedIndex
        : allowedIndices.first;
    final size = MediaQuery.of(context).size;
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    final wide = size.width >= 800 && size.height >= 720;
    final body = Padding(
        padding: const EdgeInsets.all(16), child: _dests[index].builder());
    void select(int i) {
      if (allowedIndices.contains(i)) {
        ref.read(navIndexProvider.notifier).state = i;
      }
    }

    final desktopDestinations =
        const [1, 3, 2, 4, 6, 7, 0].where(allowedIndices.contains).toList();
    final mobileDestinations =
        const [1, 3, 2, 4, 0].where(allowedIndices.contains).take(4).toList();
    final mobileSelected = mobileDestinations.indexOf(index);

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: Column(children: [
                Container(
                  height: 72,
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                  ),
                  child: Row(children: [
                    Image.asset('assets/logo.png',
                        width: 38, height: 38, fit: BoxFit.contain),
                    const SizedBox(width: 10),
                    Text(
                      'دليل',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 36),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final i in desktopDestinations)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 4),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => select(i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: i == index
                                        ? Theme.of(context).colorScheme.surface
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    context.tr(_dests[i].key),
                                    style: TextStyle(
                                      color: i == index
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                          : Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                      fontWeight: i == index
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (allowedIndices.contains(9))
                      TextButton(
                        onPressed: () => select(9),
                        child: const Text('حسابي'),
                      ),
                    if (allowedIndices.contains(10))
                      TextButton(
                        onPressed: () => select(10),
                        child: const Text('الإعدادات'),
                      ),
                  ]),
                ),
                Expanded(
                  child: body,
                ),
              ]),
            ),
          ]),
        ),
      );
    }
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/logo.png',
                width: 34, height: 34, fit: BoxFit.contain),
            const SizedBox(width: 8),
            Text('دليل',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    )),
          ],
        ),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Row(children: [
                const Icon(Icons.home_work_outlined, size: 30),
                const SizedBox(width: 12),
                Text('دليل', style: Theme.of(context).textTheme.titleLarge),
              ]),
            ),
            for (final i in allowedIndices)
              ListTile(
                leading: Icon(_dests[i].icon),
                title: Text(context.tr(_dests[i].key)),
                selected: i == index,
                selectedColor: Theme.of(context).colorScheme.primary,
                onTap: () {
                  select(i);
                  Navigator.pop(context);
                },
              ),
          ]),
        ),
      ),
      body: SafeArea(child: body),
      bottomNavigationBar: size.height >= 600 && !keyboardVisible
          ? NavigationBar(
              selectedIndex: mobileSelected < 0
                  ? mobileDestinations.length
                  : mobileSelected,
              onDestinationSelected: (selected) {
                if (selected == mobileDestinations.length) {
                  _scaffoldKey.currentState?.openDrawer();
                } else {
                  select(mobileDestinations[selected]);
                }
              },
              destinations: [
                for (final i in mobileDestinations)
                  NavigationDestination(
                    icon: Icon(_dests[i].icon),
                    label: context.tr(_dests[i].key),
                  ),
                NavigationDestination(
                  icon: const Icon(Icons.grid_view_rounded),
                  label: context.tr('more'),
                ),
              ],
            )
          : null,
    );
  }

  Future<void> _clearStaffSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('staff_token');
    ref.read(staffTokenProvider.notifier).state = null;
    ref.read(navIndexProvider.notifier).state = 1;
  }

  Future<void> _clearCustomerSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('customer_token');
    ref.read(customerTokenProvider.notifier).state = null;
    ref.read(navIndexProvider.notifier).state = 1;
  }

  Widget _accessCheckError({
    required String message,
    required VoidCallback onRetry,
    required VoidCallback onSignOut,
  }) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(message),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('إعادة المحاولة'),
                ),
                TextButton(
                  onPressed: onSignOut,
                  child: const Text('تسجيل الخروج'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
