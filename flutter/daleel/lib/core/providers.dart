import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models.dart';
import 'repository.dart';

const _backendUrlOverride = String.fromEnvironment('DALEEL_BACKEND_URL');

String defaultBaseUrl() {
  if (_backendUrlOverride.isNotEmpty) return _backendUrlOverride;
  return (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
      ? 'http://10.0.2.2:8000'
      : 'http://localhost:8000';
}

String defaultRagBaseUrl() =>
    (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        ? 'http://10.0.2.2:8100'
        : 'http://localhost:8100';

final baseUrlProvider = StateProvider<String>((ref) => defaultBaseUrl());
final ragBaseUrlProvider = StateProvider<String>((ref) => defaultRagBaseUrl());
final customerTokenProvider = StateProvider<String?>((ref) => null);
final staffTokenProvider = StateProvider<String?>((ref) => null);
final apiProvider = Provider<ApiClient>((ref) => ApiClient(
      ref.watch(baseUrlProvider),
      authorization:
          ref.watch(staffTokenProvider) ?? ref.watch(customerTokenProvider),
    ));
final ragApiProvider = Provider<ApiClient>((ref) => ApiClient(
      ref.watch(ragBaseUrlProvider),
      timeout: const Duration(seconds: 150),
      authorization:
          ref.watch(staffTokenProvider) ?? ref.watch(customerTokenProvider),
    ));
final repoProvider = Provider<Repository>(
    (ref) => Repository(ref.watch(apiProvider), ref.watch(ragApiProvider)));
final localeProvider = StateProvider<Locale>((ref) => const Locale('ar'));
final navIndexProvider = StateProvider<int>((ref) {
  return 1;
});

final staffProfileProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>(
        (ref, token) => ref.watch(repoProvider).staffMe(token));
final customerProfileProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>(
        (ref, token) => ref.watch(repoProvider).customerMe(token));

final dashboardProvider =
    FutureProvider.autoDispose((ref) => ref.watch(repoProvider).dashboard());
final integrationsProvider =
    FutureProvider.autoDispose((ref) => ref.watch(repoProvider).integrations());
final settingsProvider =
    FutureProvider.autoDispose((ref) => ref.watch(repoProvider).settings());

final catalogMarketProvider = StateProvider<String>((ref) => 'sale');
final catalogProjectsProvider = FutureProvider.autoDispose
    .family<List<CatalogProject>, String>((ref, market) =>
        ref.watch(repoProvider).catalogProjects(market: market));

final recommendationsHomeProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>(
        (ref) => ref.watch(repoProvider).recommendationHome());
