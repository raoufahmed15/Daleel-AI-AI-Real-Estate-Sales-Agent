import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:daleel_ai/core/providers.dart';
import 'package:daleel_ai/core/models.dart';
import 'package:daleel_ai/features/conversations/conversation_screen.dart';
import 'package:daleel_ai/features/properties/properties_screen.dart';
import 'package:daleel_ai/main.dart';

void main() {
  testWidgets('auth layout stays usable while typing with keyboard open',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 360);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [navIndexProvider.overrideWith((ref) => 9)],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsWidgets);
    await tester.tap(find.byType(TextField).first);
    await tester.enterText(find.byType(TextField).first, 'test@example.com');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('إنشاء حساب'));
    await tester.pumpAndSettle();

    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tester.tap(find.byType(TextField).first);
    await tester.enterText(find.byType(TextField).first, 'Test User');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest sees public pages and gets one chat message',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recommendationsHomeProvider.overrideWith(
            (ref) async => {
              'personalized': false,
              'rows': [
                {
                  'key': 'available_sale',
                  'market': 'sale',
                  'title': 'الوحدات المختارة',
                  'cards': [
                    {
                      'id': 'unit-1',
                      'code': 'A-019',
                      'title': 'شقة 3 غرف · دليل',
                      'price': 9125000,
                      'area': 173,
                      'status': 'available',
                    },
                  ],
                },
              ],
            },
          ),
        ],
        child: const DaleelApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('عقارات مميزة'), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('المؤشرات'), findsNothing);
    expect(find.text('إدارة العملاء'), findsNothing);
    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsWidgets);

    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pumpAndSettle();
    expect(find.text('أفضل الوحدات المتاحة'), findsOneWidget);
    await tester.tap(find.text('أفضل الوحدات المتاحة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A-019'), findsOneWidget);
    expect(
      find.text('سجّل الدخول أو أنشئ حسابًا لمتابعة المحادثة'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('سجّل الدخول أو أنشئ حسابًا لمتابعة المحادثة'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard is the home page and RAG chat remains reachable',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerTokenProvider.overrideWith((ref) => 'test-token'),
          customerProfileProvider('test-token').overrideWith(
            (ref) async => {'id': 'test-customer', 'full_name': 'Test User'},
          ),
          recommendationsHomeProvider.overrideWith(
            (ref) async => {
              'personalized': false,
              'rows': [
                {
                  'key': 'available_sale',
                  'market': 'sale',
                  'title': 'الوحدات المختارة',
                  'cards': [
                    {
                      'id': 'unit-1',
                      'code': 'A-019',
                      'title': 'شقة 3 غرف · دليل',
                      'price': 9125000,
                      'area': 173,
                      'status': 'available',
                    },
                  ],
                },
              ],
            },
          ),
          propertiesProvider.overrideWith(
            (ref) async => PageResult<Property>([
              Property.fromJson({
                'id': 1,
                'code': 'V-001',
                'title': 'Palm Residence',
                'property_type': 'villa',
                'location': 'New Cairo',
                'area_sqm': 300,
                'bedrooms': 4,
                'price': 12500000,
                'availability': 'available',
              }),
            ], 1),
          ),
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

    expect(find.text('دليل'), findsOneWidget);
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('A-019'), findsOneWidget);
    await tester.tap(find.text('اسأل دليل').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('أهلًا بك! أنا مساعد دليل العقاري.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.mic_none), findsOneWidget);
    expect(find.byTooltip('ارفع صورة لاستخراج النص منها'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pumpAndSettle();
    expect(find.text('خصوصية تحويل الصوت إلى نص'), findsOneWidget);
    expect(
      find.textContaining('QwenCleo للتعرّف على الكلام العربي'),
      findsOneWidget,
    );
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أفضل الوحدات المتاحة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A-019'), findsOneWidget);
    expect(find.textContaining('9,125,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('الرئيسية'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1200, 500);
    await tester.pumpAndSettle();
    expect(find.text('دليل'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('عقارات مميزة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final chatEditor = find.descendant(
      of: find.byType(TextField),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(chatEditor).focusNode.hasFocus, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    expect(tester.widget<EditableText>(chatEditor).focusNode.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('الدعم الفني'), findsNothing);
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
          staffTokenProvider.overrideWith((ref) => 'test-staff-token'),
          staffProfileProvider('test-staff-token').overrideWith(
            (ref) async => {
              'id': 'test-staff',
              'role': 'staff',
              'must_change_password': false,
            },
          ),
          propertiesProvider.overrideWith(
            (ref) async => PageResult<Property>([], 0),
          ),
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
    await tester.tap(find.text('محادثات العملاء التجريبية').first);
    await tester.pumpAndSettle();

    expect(find.text('أضف عميلًا أولًا لبدء محادثة تجريبية.'), findsOneWidget);
    expect(find.text('عميل جديد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
