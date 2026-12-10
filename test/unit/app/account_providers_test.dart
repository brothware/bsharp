import 'package:bsharp/app/account_providers.dart';
import 'package:bsharp/data/data_sources/local/account_storage.dart';
import 'package:bsharp/data/data_sources/local/key_value_store.dart';
import 'package:bsharp/data/providers/demo/demo_data_provider.dart';
import 'package:bsharp/data/services/fcm_token_manager.dart';
import 'package:bsharp/domain/entities/provider_account.dart';
import 'package:bsharp/domain/school_data_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryStore implements KeyValueStore {
  final _map = <String, String>{};
  @override
  Future<String?> read({required String key}) async => _map[key];
  @override
  Future<void> write({required String key, required String value}) async =>
      _map[key] = value;
  @override
  Future<void> delete({required String key}) async => _map.remove(key);
  @override
  Future<void> deleteAll() async => _map.clear();
}

class _PushProvider extends DemoDataProvider {
  _PushProvider(this._storage);

  final AccountStorage _storage;
  final unregistered = <(String, bool)>[];

  @override
  Set<DataProviderCapability> get capabilities => {
    DataProviderCapability.pushNotifications,
  };

  @override
  Future<bool> registerPushToken({
    required String school,
    required String login,
    required String password,
    required String token,
  }) async => true;

  @override
  Future<bool> unregisterPushToken({
    required String school,
    required String login,
    required String password,
    required String token,
  }) async {
    final stored = await _storage.getAccounts();
    unregistered.add((login, stored.any((a) => a.login == login)));
    return true;
  }
}

void main() {
  const removed = ProviderAccount(
    id: 'removed',
    providerType: 'mobireg',
    slug: 'sp1',
    login: 'gone',
    password: 's',
  );
  const kept = ProviderAccount(
    id: 'kept',
    providerType: 'mobireg',
    slug: 'sp1',
    login: 'stays',
    password: 's',
  );

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('removing an account unregisters its push token first', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = AccountStorage(store: _InMemoryStore());
    await storage.saveAccounts(const [removed, kept]);
    final provider = _PushProvider(storage);
    final container = ProviderContainer(
      overrides: [
        accountStorageProvider.overrideWithValue(storage),
        fcmTokenManagerProvider.overrideWithValue(
          FcmTokenManager(
            accountStorage: storage,
            prefs: prefs,
            fetchToken: () async => 'fcm-123',
            providerFor: (_) => provider,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(providerAccountsProvider.future);
    await container
        .read(providerAccountsProvider.notifier)
        .removeAccount(removed.id);

    expect(provider.unregistered, [('gone', true)]);
    expect(
      (await storage.getAccounts()).map((a) => a.id),
      [kept.id],
    );
  });
}
