import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:daleel_ai/core/auth.dart';
import 'package:daleel_ai/core/providers.dart';
import 'package:daleel_ai/core/models.dart';
import 'package:daleel_ai/features/conversations/conversation_screen.dart';
import 'package:daleel_ai/features/customer/customer_screens.dart';
import 'package:daleel_ai/main.dart';

void main() {
  testWidgets('Daleel dashboard starts successfully',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          authRestoreProvider.overrideWith((ref) async => AuthSnapshot(
                status: AuthStatus.signedIn,
                account: const AccountSession(
                  id: 1,
                  email: 'staff@example.test',
                  fullName: 'Test Staff',
                  role: 'staff',
                ),
              )),
          dashboardProvider.overrideWith(
            (ref) async => {
              'calculated': {
                'leads_by_status': {'new': 1},
                'leads_total': 1,
                'properties_available': 0,
                'bookings_upcoming': 0,
                'bookings_scheduled_total': 0,
                'bookings_cancelled': 0,
                'crm_activities_total': 0,
                'leads_fully_qualified': 0,
                'leads_opted_out': 0,
              },
              'unavailable_ai_metrics': <Map<String, dynamic>>[],
            },
          ),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Daleel AI'), findsOneWidget);
    expect(find.text('Calculated from stored records'), findsOneWidget);
    expect(find.text('Total leads'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 500);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI sandbox is reachable with an empty lead database',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          authRestoreProvider.overrideWith((ref) async => AuthSnapshot(
                status: AuthStatus.signedIn,
                account: const AccountSession(
                  id: 1,
                  email: 'staff@example.test',
                  fullName: 'Test Staff',
                  role: 'staff',
                ),
              )),
          dashboardProvider.overrideWith(
            (ref) async => {
              'calculated': {
                'leads_by_status': <String, int>{},
                'leads_total': 0,
                'properties_available': 0,
                'bookings_upcoming': 0,
                'bookings_scheduled_total': 0,
                'bookings_cancelled': 0,
                'crm_activities_total': 0,
                'leads_fully_qualified': 0,
                'leads_opted_out': 0,
              },
              'unavailable_ai_metrics': <Map<String, dynamic>>[],
            },
          ),
          conversationLeadsProvider.overrideWith(
            (ref) async => PageResult<Lead>([], 0),
          ),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI Sandbox'));
    await tester.pumpAndSettle();

    expect(find.text('Add a lead first to start a sandbox conversation.'),
        findsOneWidget);
    expect(find.text('New lead'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('visitor starts on public home and can browse markets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          authRestoreProvider.overrideWith(
              (ref) async => const AuthSnapshot(status: AuthStatus.guest)),
          marketPropertiesProvider('sale').overrideWith(
            (ref) async => PageResult<Property>([], 0),
          ),
          catalogPropertiesProvider((
            market: 'rent',
            query: '',
            location: null,
            propertyType: null,
            minPrice: null,
            maxPrice: null,
            minBedrooms: null,
            sort: 'id',
          )).overrideWith((ref) async => PageResult<Property>([], 0)),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Find a place to call home'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('Rent'));
    await tester.pumpAndSettle();
    expect(find.text('Properties for rent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
