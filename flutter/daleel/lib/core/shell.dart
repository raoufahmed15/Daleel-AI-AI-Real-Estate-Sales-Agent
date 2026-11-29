import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/rag_chat_screen.dart';
import '../features/bookings/bookings_screen.dart';
import '../features/conversations/conversation_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/handoffs/handoffs_screen.dart';
import '../features/integrations/integrations_screen.dart';
import '../features/leads/crm_screen.dart';
import '../features/leads/leads_screen.dart';
import '../features/properties/properties_screen.dart';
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
  _Dest('nav_properties', Icons.apartment, () => const PropertiesScreen()),
  _Dest('nav_conversation', Icons.chat_outlined,
      () => const ConversationScreen()),
  _Dest('nav_crm', Icons.account_tree_outlined, () => const CrmScreen()),
  _Dest('nav_bookings', Icons.event_available_outlined,
      () => const BookingsScreen()),
  _Dest('nav_handoffs', Icons.support_agent, () => const HandoffsScreen()),
  _Dest('nav_integrations', Icons.extension_outlined,
      () => const IntegrationsScreen()),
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
    final index = ref.watch(navIndexProvider);
    final size = MediaQuery.of(context).size;
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    final wide = size.width >= 800 && size.height >= 720;
    final body = Padding(
        padding: const EdgeInsets.all(16), child: _dests[index].builder());
    final banner = Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(context.tr('demo_banner'),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center),
      ),
    );
    void select(int i) => ref.read(navIndexProvider.notifier).state = i;
    const mobileDestinations = [1, 3, 2, 0];
    const mobileLabels = [
      'nav_home',
      'nav_browse',
      'nav_leads_short',
      'nav_chat_short',
    ];
    final mobileSelected = mobileDestinations.indexOf(index);

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            banner,
            Expanded(
              child: Row(children: [
                NavigationRail(
                  extended: MediaQuery.of(context).size.width >= 1100,
                  selectedIndex: index,
                  onDestinationSelected: select,
                  labelType: MediaQuery.of(context).size.width >= 1100
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('Daleel AI',
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  destinations: [
                    for (final d in _dests)
                      NavigationRailDestination(
                          icon: Icon(d.icon), label: Text(context.tr(d.key)))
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
      key: _scaffoldKey,
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.home_work_outlined, size: 25),
            const SizedBox(width: 9),
            Text(
              'DALEEL',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3,
                  ),
            ),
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
                Text('Daleel AI',
                    style: Theme.of(context).textTheme.titleLarge),
              ]),
            ),
            for (var i = 0; i < _dests.length; i++)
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
      body: SafeArea(child: Column(children: [banner, Expanded(child: body)])),
      bottomNavigationBar: size.height >= 600 && !keyboardVisible
          ? NavigationBar(
              selectedIndex: mobileSelected < 0 ? 4 : mobileSelected,
              onDestinationSelected: (selected) {
                if (selected == 4) {
                  _scaffoldKey.currentState?.openDrawer();
                } else {
                  select(mobileDestinations[selected]);
                }
              },
              destinations: [
                for (var i = 0; i < mobileDestinations.length; i++)
                  NavigationDestination(
                    icon: Icon(_dests[mobileDestinations[i]].icon),
                    label: context.tr(mobileLabels[i]),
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
}
