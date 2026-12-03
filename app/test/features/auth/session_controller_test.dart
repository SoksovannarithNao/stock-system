import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/features/auth/application/session_controller.dart';
import 'package:stock_system/features/auth/data/secure_store.dart';
import 'package:stock_system/features/auth/data/session_store.dart';
import 'package:stock_system/features/auth/domain/session_state.dart';

class _ThrowingStore implements SecureStore {
  @override
  Future<String?> read(String key) =>
      Future.error(StateError('secure storage unavailable'));

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

void main() {
  test('starts restoring, then reports signed out with no stored session',
      () async {
    final store = InMemorySecureStore();
    final container = ProviderContainer(
      overrides: [secureStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    expect(
      container.read(sessionControllerProvider),
      isA<SessionRestoring>(),
    );

    await container.read(sessionControllerProvider.notifier).restore();

    expect(
      container.read(sessionControllerProvider),
      isA<SessionSignedOut>(),
    );
  });

  test('restores a saved session with an offline lease', () async {
    final store = InMemorySecureStore();
    final container = ProviderContainer(
      overrides: [secureStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    await container.read(sessionStoreProvider).save(
          const StoredSession(
            userId: 'user-1',
            displayName: 'Ari',
            accessToken: 'access-token',
            refreshToken: 'refresh-token',
            offlineLease: 'signed-lease',
          ),
        );

    await container.read(sessionControllerProvider.notifier).restore();

    final state = container.read(sessionControllerProvider) as SessionSignedIn;
    expect(state.userId, 'user-1');
    expect(state.displayName, 'Ari');
    expect(state.hasOfflineLease, isTrue);
  });

  test('sign out clears every stored credential key', () async {
    final store = InMemorySecureStore();
    final container = ProviderContainer(
      overrides: [secureStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    final sessionStore = container.read(sessionStoreProvider);
    await sessionStore.save(
      const StoredSession(
        userId: 'user-1',
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      ),
    );

    await container.read(sessionControllerProvider.notifier).signOut();

    expect(container.read(sessionControllerProvider), isA<SessionSignedOut>());
    expect(await sessionStore.read(), isNull);
  });

  test('a corrupt session is treated as signed out and cleared', () async {
    final store = InMemorySecureStore();
    final container = ProviderContainer(
      overrides: [secureStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    await store.write('session.v1', '{"userId":"user-1"}');

    await container.read(sessionControllerProvider.notifier).restore();

    expect(
      container.read(sessionControllerProvider),
      isA<SessionSignedOut>(),
    );
    expect(await store.read('session.v1'), isNull);
  });

  test('saves the whole session under one key and clears legacy keys',
      () async {
    final store = InMemorySecureStore();
    final sessionStore = SessionStore(store);

    await store.write('session.access_token', 'stale-token');
    await sessionStore.save(
      const StoredSession(
        userId: 'user-1',
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
        displayName: 'Ari',
      ),
    );

    expect(await store.read('session.v1'), isNotNull);
    expect(await store.read('session.user_id'), isNull);
    expect(await store.read('session.access_token'), isNull);

    await sessionStore.clear();
    expect(await store.read('session.v1'), isNull);
  });

  test('a secure storage failure surfaces as a restore failure state',
      () async {
    final container = ProviderContainer(
      overrides: [secureStoreProvider.overrideWithValue(_ThrowingStore())],
    );
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).restore();

    expect(
      container.read(sessionControllerProvider),
      isA<SessionRestoreFailed>(),
    );
  });
}
