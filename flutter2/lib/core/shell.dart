import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../features/auth/auth_screen.dart';
import '../features/bookings/bookings_screen.dart';
import '../features/conversations/conversation_screen.dart';
import '../features/conversations/customer_chat_screen.dart';
import '../features/customer/customer_screens.dart';
import '../features/customer/staff_support_screen.dart';
import '../features/customer/customer_requests_inbox_screen.dart';
import '../features/auth/staff_accounts_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/handoffs/handoffs_screen.dart';
import '../features/integrations/integrations_screen.dart';
import '../features/leads/crm_screen.dart';
import '../features/leads/leads_screen.dart';
import '../features/properties/properties_screen.dart';
import '../features/settings/settings_screen.dart';
import 'auth.dart';
import 'l10n.dart';
import 'providers.dart';
import 'widgets.dart';

class _Dest {
  const _Dest(this.key, this.icon, this.builder, {this.adminOnly = false});
  final String key;
  final IconData icon;
  final Widget Function() builder;
  final bool adminOnly;
}

final _staffDests = <_Dest>[
  _Dest(
      'nav_dashboard', Icons.dashboard_outlined, () => const DashboardScreen()),
  _Dest('nav_leads', Icons.people_outline, () => const LeadsScreen()),
  _Dest('nav_properties', Icons.apartment, () => const PropertiesScreen()),
  _Dest('nav_conversation', Icons.chat_outlined,
      () => const ConversationScreen()),
  _Dest('nav_crm', Icons.account_tree_outlined, () => const CrmScreen()),
  _Dest('nav_bookings', Icons.event_available_outlined,
      () => const BookingsScreen()),
  _Dest('nav_handoffs', Icons.support_agent, () => const HandoffsScreen()),
  _Dest('support_inbox', Icons.mark_chat_unread_outlined,
      () => const StaffSupportScreen()),
  _Dest('nav_customer_requests', Icons.inbox_outlined,
      () => const CustomerRequestsInboxScreen()),
  _Dest('staff_accounts', Icons.manage_accounts_outlined,
      () => const StaffAccountsScreen(),
      adminOnly: true),
  _Dest('nav_integrations', Icons.extension_outlined,
      () => const IntegrationsScreen(),
      adminOnly: true),
  _Dest('nav_settings', Icons.settings_outlined, () => const SettingsScreen(),
      adminOnly: true),
];

class _PublicDest {
  const _PublicDest(this.section, this.key, this.icon);
  final String section;
  final String key;
  final IconData icon;
}

const _guestDestinations = <_PublicDest>[
  _PublicDest('home', 'nav_home', Icons.home_outlined),
  _PublicDest('sale', 'nav_sale', Icons.sell_outlined),
  _PublicDest('rent', 'nav_rent', Icons.key_outlined),
  _PublicDest('land', 'nav_land', Icons.landscape_outlined),
  _PublicDest('projects', 'nav_projects', Icons.location_city_outlined),
  _PublicDest('chat', 'nav_chat', Icons.chat_bubble_outline),
];

const _customerDestinations = <_PublicDest>[
  ..._guestDestinations,
  _PublicDest('favorites', 'nav_favorites', Icons.favorite_border),
  _PublicDest('viewings', 'nav_viewings', Icons.calendar_month_outlined),
  _PublicDest('requests', 'nav_requests', Icons.request_quote_outlined),
  _PublicDest('support', 'nav_support', Icons.support_agent),
  _PublicDest('account', 'nav_account', Icons.person_outline),
];

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authRestoreProvider, (previous, next) {
      next.whenData((snapshot) {
        ref.read(authTokenProvider.notifier).state = snapshot.token;
        ref.read(accountProvider.notifier).state = snapshot.account;
        ref.read(guestTokenProvider.notifier).state = snapshot.guestToken;
        ref.read(authStatusProvider.notifier).state = snapshot.status;
      });
    });
    final restored = ref.watch(authRestoreProvider);
    final status = ref.watch(authStatusProvider);
    final account = ref.watch(accountProvider);

    if (restored.hasError) {
      return Scaffold(
        body: ErrorView(
          message: restored.error.toString(),
          onRetry: () => ref.invalidate(authRestoreProvider),
        ),
      );
    }
    if (status == AuthStatus.loading || restored.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (account != null && account.role != 'customer') {
      if (account.mustChangePassword) {
        return Scaffold(
          appBar: AppBar(title: Text(context.tr('temporary_password_title'))),
          body: const SafeArea(child: TemporaryPasswordScreen()),
        );
      }
      return _StaffShell(role: account.role);
    }
    return const _CustomerShell();
  }
}

class _StaffShell extends ConsumerWidget {
  const _StaffShell({required this.role});
  final String role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = role == 'admin'
        ? _staffDests
        : _staffDests.where((item) => !item.adminOnly).toList();
    final requestedIndex = ref.watch(navIndexProvider);
    final index = requestedIndex.clamp(0, destinations.length - 1).toInt();
    final size = MediaQuery.of(context).size;
    final wide = size.width >= 800 && size.height >= 600;
    final body = Padding(
      padding: const EdgeInsets.all(16),
      child: destinations[index].builder(),
    );
    final banner = Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          context.tr('demo_banner'),
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ),
    );

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            banner,
            Expanded(
              child: Row(children: [
                NavigationRail(
                  extended: size.width >= 1100,
                  selectedIndex: index,
                  onDestinationSelected: (value) =>
                      ref.read(navIndexProvider.notifier).state = value,
                  labelType: size.width >= 1100
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Daleel AI',
                            style: Theme.of(context).textTheme.titleMedium),
                        IconButton(
                          tooltip: context.tr('sign_out'),
                          onPressed: () => _signOut(context, ref),
                          icon: const Icon(Icons.logout),
                        ),
                      ],
                    ),
                  ),
                  destinations: [
                    for (final item in destinations)
                      NavigationRailDestination(
                        icon: Icon(item.icon),
                        label: Text(context.tr(item.key)),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ]),
            ),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(destinations[index].key)),
        actions: [
          IconButton(
            tooltip: context.tr('sign_out'),
            onPressed: () => _signOut(context, ref),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Daleel AI',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            for (var i = 0; i < destinations.length; i++)
              ListTile(
                leading: Icon(destinations[i].icon),
                title: Text(context.tr(destinations[i].key)),
                selected: i == index,
                onTap: () {
                  ref.read(navIndexProvider.notifier).state = i;
                  Navigator.pop(context);
                },
              ),
          ]),
        ),
      ),
      body: SafeArea(child: Column(children: [banner, Expanded(child: body)])),
    );
  }
}

class _CustomerShell extends ConsumerWidget {
  const _CustomerShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final destinations = account?.role == 'customer'
        ? _customerDestinations
        : _guestDestinations;
    final section = ref.watch(publicSectionProvider);
    final index = destinations.indexWhere((item) => item.section == section);
    final selectedIndex = index < 0 ? 0 : index;
    final size = MediaQuery.of(context).size;
    final wide = size.width >= 800 && size.height >= 600;
    final title = _sectionTitle(context, section);
    final body = Padding(
      padding: const EdgeInsets.all(16),
      child: _publicPage(context, ref, section),
    );

    if (wide) {
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (account == null)
              TextButton.icon(
                onPressed: () =>
                    ref.read(publicSectionProvider.notifier).state = 'login',
                icon: const Icon(Icons.login),
                label: Text(context.tr('nav_login')),
              )
            else
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Center(child: Text(account.fullName)),
              ),
            if (account == null)
              TextButton.icon(
                onPressed: () => ref
                    .read(publicSectionProvider.notifier)
                    .state = 'staff-login',
                icon: const Icon(Icons.badge_outlined),
                label: Text(context.tr('staff_sign_in')),
              ),
          ],
        ),
        body: SafeArea(
          child: Row(children: [
            NavigationRail(
              extended: size.width >= 1100,
              selectedIndex: selectedIndex,
              onDestinationSelected: (value) => ref
                  .read(publicSectionProvider.notifier)
                  .state = destinations[value].section,
              labelType: size.width >= 1100
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('Daleel AI',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              destinations: [
                for (final item in destinations)
                  NavigationRailDestination(
                    icon: Icon(item.icon),
                    label: Text(context.tr(item.key)),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (account == null)
            IconButton(
              tooltip: context.tr('nav_login'),
              onPressed: () =>
                  ref.read(publicSectionProvider.notifier).state = 'login',
              icon: const Icon(Icons.login),
            ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Daleel AI',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            if (account != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(account.fullName),
              ),
            for (final item in destinations)
              ListTile(
                leading: Icon(item.icon),
                title: Text(context.tr(item.key)),
                selected: item.section == section,
                onTap: () {
                  ref.read(publicSectionProvider.notifier).state = item.section;
                  Navigator.pop(context);
                },
              ),
            if (account == null) ...[
              const Divider(),
              ListTile(
                leading: const Icon(Icons.login),
                title: Text(context.tr('customer_sign_in')),
                onTap: () {
                  ref.read(publicSectionProvider.notifier).state = 'login';
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(context.tr('staff_sign_in')),
                onTap: () {
                  ref.read(publicSectionProvider.notifier).state =
                      'staff-login';
                  Navigator.pop(context);
                },
              ),
            ],
          ]),
        ),
      ),
      body: SafeArea(child: body),
    );
  }
}

Future<void> _signOut(BuildContext context, WidgetRef ref) async {
  try {
    await signOut(ref);
  } on ApiException catch (error) {
    if (context.mounted) snack(context, error.message, error: true);
  }
}

String _sectionTitle(BuildContext context, String section) {
  for (final item in _guestDestinations) {
    if (item.section == section) return context.tr(item.key);
  }
  for (final item in _customerDestinations) {
    if (item.section == section) return context.tr(item.key);
  }
  return switch (section) {
    'login' => context.tr('customer_sign_in'),
    'staff-login' => context.tr('staff_sign_in'),
    'unit' => context.tr('details'),
    _ => context.tr('nav_home'),
  };
}

Widget _publicPage(BuildContext context, WidgetRef ref, String section) {
  switch (section) {
    case 'sale':
    case 'rent':
    case 'land':
      return CatalogScreen(market: section);
    case 'projects':
      return const ProjectsUnavailableScreen();
    case 'chat':
      return const CustomerChatScreen();
    case 'login':
      return const AuthScreen();
    case 'staff-login':
      return const AuthScreen(staffLogin: true);
    case 'account':
      return const CustomerAccountScreen();
    case 'favorites':
      return const CustomerFavoritesScreen();
    case 'viewings':
      return const CustomerViewingsScreen();
    case 'requests':
      return const CustomerRequestsScreen();
    case 'support':
      return const CustomerSupportScreen();
    case 'unit':
      final propertyId = ref.watch(selectedPropertyProvider);
      return propertyId == null
          ? const ProjectsUnavailableScreen()
          : CustomerPropertyScreen(propertyId: propertyId);
    default:
      return const CustomerHomeScreen();
  }
}
