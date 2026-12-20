import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:daleel_ai/core/auth.dart';
import 'package:daleel_ai/core/providers.dart';
import 'package:daleel_ai/core/models.dart';
import 'package:daleel_ai/features/conversations/conversation_screen.dart';
import 'package:daleel_ai/features/customer/customer_screens.dart';
import 'package:daleel_ai/features/customer/customer_requests_inbox_screen.dart';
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
          staffCustomerRequestsProvider.overrideWith(
            (ref) async => [
              {
                'id': 7,
                'account_id': 2,
                'customer_name': 'Buyer Example',
                'customer_email': 'buyer@example.test',
                'property_id': null,
                'message': 'Please call me',
                'status': 'open',
                'created_at': '2025-01-01T10:00:00',
              },
            ],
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
    await tester.tap(find.text('Customer requests'));
    await tester.pumpAndSettle();
    expect(find.text('Buyer Example'), findsOneWidget);
    expect(find.text('Please call me'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Search'), 'not a customer');
    await tester.pumpAndSettle();
    expect(find.text('No matching requests.'), findsOneWidget);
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
            offset: 0,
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

  testWidgets('visitor can open a unit and is prompted to sign in for actions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final unit = Property.fromJson({
      'id': 5,
      'code': 'UNIT-5',
      'title': 'Cairo Apartment',
      'property_type': 'apartment',
      'market': 'sale',
      'location': 'Cairo',
      'area_sqm': 120,
      'bedrooms': 2,
      'price': 5000000,
      'availability': 'available',
      'delivery_date': null,
      'payment_plan': null,
      'description': 'A public unit detail.',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          authRestoreProvider.overrideWith(
              (ref) async => const AuthSnapshot(status: AuthStatus.guest)),
          publicSectionProvider.overrideWith((ref) => 'unit'),
          selectedPropertyProvider.overrideWith((ref) => 5),
          customerPropertyProvider(5).overrideWith((ref) async => unit),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A public unit detail.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Customer sign in'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('public catalog pages through server-sized result sets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Property unit(int id, String title) => Property.fromJson({
          'id': id,
          'code': 'UNIT-$id',
          'title': title,
          'property_type': 'apartment',
          'market': 'sale',
          'location': 'Cairo',
          'area_sqm': 120,
          'bedrooms': 2,
          'price': 5000000,
          'availability': 'available',
          'delivery_date': null,
          'payment_plan': null,
          'description': null,
        });

    const firstPage = (
      market: 'sale',
      query: '',
      location: null,
      propertyType: null,
      minPrice: null,
      maxPrice: null,
      minBedrooms: null,
      sort: 'id',
      offset: 0,
    );
    const secondPage = (
      market: 'sale',
      query: '',
      location: null,
      propertyType: null,
      minPrice: null,
      maxPrice: null,
      minBedrooms: null,
      sort: 'id',
      offset: 24,
    );
    const filteredPage = (
      market: 'sale',
      query: 'cairo',
      location: null,
      propertyType: null,
      minPrice: null,
      maxPrice: null,
      minBedrooms: null,
      sort: 'id',
      offset: 0,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          authRestoreProvider.overrideWith(
              (ref) async => const AuthSnapshot(status: AuthStatus.guest)),
          publicSectionProvider.overrideWith((ref) => 'sale'),
          catalogPropertiesProvider(firstPage).overrideWith(
            (ref) async =>
                PageResult<Property>([unit(1, 'First page unit')], 25),
          ),
          catalogPropertiesProvider(secondPage).overrideWith(
            (ref) async =>
                PageResult<Property>([unit(25, 'Second page unit')], 25),
          ),
          catalogPropertiesProvider(filteredPage).overrideWith(
            (ref) async => PageResult<Property>([unit(26, 'Filtered unit')], 1),
          ),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('First page unit'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Second page unit'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous page'));
    await tester.pumpAndSettle();
    expect(find.text('First page unit'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Search'), 'cairo');
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Filtered unit'), findsOneWidget);
    expect(find.text('Search: cairo'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('First page unit'), findsOneWidget);
    expect(find.byType(InputChip), findsNothing);
  });
}
