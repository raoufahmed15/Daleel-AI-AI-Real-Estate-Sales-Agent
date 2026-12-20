import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'providers.dart';

enum AuthStatus { loading, guest, signedIn }

class AuthSnapshot {
  const AuthSnapshot({
    required this.status,
    this.token,
    this.guestToken,
    this.account,
  });

  final AuthStatus status;
  final String? token;
  final String? guestToken;
  final AccountSession? account;
}

class AccountSession {
  const AccountSession({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.mustChangePassword = false,
  });

  factory AccountSession.fromJson(Map<String, dynamic> json) => AccountSession(
        id: json['id'] as int,
        email: json['email'] as String,
        fullName: json['full_name'] as String,
        role: json['role'] as String,
        mustChangePassword: json['must_change_password'] as bool? ?? false,
      );

  final int id;
  final String email;
  final String fullName;
  final String role;
  final bool mustChangePassword;
}

const _accessTokenKey = 'daleel.access_token';
const _guestTokenKey = 'daleel.guest_token';
const _secureStorage = FlutterSecureStorage();

final accountProvider = StateProvider<AccountSession?>((ref) => null);
final authStatusProvider =
    StateProvider<AuthStatus>((ref) => AuthStatus.loading);
final guestTokenProvider = StateProvider<String?>((ref) => null);

final authRestoreProvider = FutureProvider<AuthSnapshot>((ref) async {
  final guestToken = await _secureStorage.read(key: _guestTokenKey);
  final token = await _secureStorage.read(key: _accessTokenKey);
  if (token == null) {
    return AuthSnapshot(status: AuthStatus.guest, guestToken: guestToken);
  }

  try {
    final api = ApiClient(ref.read(baseUrlProvider), accessToken: token);
    final account = AccountSession.fromJson(
      await api.get('/api/auth/me') as Map<String, dynamic>,
    );
    return AuthSnapshot(
      status: AuthStatus.signedIn,
      token: token,
      guestToken: guestToken,
      account: account,
    );
  } on ApiException catch (error) {
    if (error.status == 401) {
      await _secureStorage.delete(key: _accessTokenKey);
    }
    return AuthSnapshot(status: AuthStatus.guest, guestToken: guestToken);
  }
});

Future<void> acceptSession(WidgetRef ref, Map<String, dynamic> response) async {
  final token = response['access_token'] as String;
  final account = AccountSession.fromJson(
    response['account'] as Map<String, dynamic>,
  );
  await _secureStorage.write(key: _accessTokenKey, value: token);
  if (account.role == 'customer') {
    await _secureStorage.delete(key: _guestTokenKey);
    ref.read(guestTokenProvider.notifier).state = null;
  }
  ref.read(authTokenProvider.notifier).state = token;
  ref.read(accountProvider.notifier).state = account;
  ref.read(authStatusProvider.notifier).state = AuthStatus.signedIn;

  final claimed = response['claimed_conversation_id'];
  final pendingProperty = ref.read(pendingPropertyProvider);
  if (account.role == 'staff' || account.role == 'admin') {
    ref.read(publicSectionProvider.notifier).state = 'home';
  } else if (pendingProperty != null) {
    ref.read(selectedPropertyProvider.notifier).state = pendingProperty;
    ref.read(pendingPropertyProvider.notifier).state = null;
    ref.read(publicSectionProvider.notifier).state = 'unit';
  } else if (claimed != null) {
    ref.read(publicSectionProvider.notifier).state = 'chat';
  } else {
    ref.read(publicSectionProvider.notifier).state = 'home';
  }
}

Future<void> signOut(WidgetRef ref) async {
  try {
    await ref.read(apiProvider).post('/api/auth/logout');
  } finally {
    ref.read(authTokenProvider.notifier).state = null;
    ref.read(accountProvider.notifier).state = null;
    ref.read(authStatusProvider.notifier).state = AuthStatus.guest;
    ref.read(publicSectionProvider.notifier).state = 'home';
    await _secureStorage.delete(key: _accessTokenKey);
  }
}

Future<void> saveGuestToken(WidgetRef ref, String token) async {
  await _secureStorage.write(key: _guestTokenKey, value: token);
  ref.read(guestTokenProvider.notifier).state = token;
}
