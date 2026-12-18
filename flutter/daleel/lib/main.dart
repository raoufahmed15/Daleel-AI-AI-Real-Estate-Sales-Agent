import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/providers.dart';
import 'core/shell.dart';
import 'features/account/account_screen.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final ragBaseUrl =
      preferences.getString('rag_base_url') ?? defaultRagBaseUrl();
  final customerToken = preferences.getString('customer_token');
  final staffToken = preferences.getString('staff_token');

  runApp(
    ProviderScope(
      overrides: [
        ragBaseUrlProvider.overrideWith((ref) => ragBaseUrl),
        customerTokenProvider.overrideWith((ref) => customerToken),
        staffTokenProvider.overrideWith((ref) => staffToken),
      ],
      child: const DaleelApp(),
    ),
  );
}

class DaleelApp extends ConsumerWidget {
  const DaleelApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      title: 'دليل',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildTheme(),
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      builder: (context, child) => Directionality(
        textDirection:
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Consumer(
        builder: (context, ref, _) {
          final customerToken = ref.watch(customerTokenProvider);
          final staffToken = ref.watch(staffTokenProvider);
          if (customerToken == null && staffToken == null) {
            return const Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: AccountAuthGate(),
                  ),
                ),
              ),
            );
          }
          return const AppShell();
        },
      ),
    );
  }
}
