import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/secure_store.dart';
import '../data/session_store.dart';
import '../domain/session_state.dart';

final secureStoreProvider = Provider<SecureStore>(
  (ref) => const FlutterSecureStore(),
);

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SessionStore(ref.watch(secureStoreProvider)),
);

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionRestoring();

  Future<void> restore() async {
    state = const SessionRestoring();

    try {
      final session = await ref.read(sessionStoreProvider).read();
      if (session == null) {
        state = const SessionSignedOut();
        return;
      }

      state = SessionSignedIn(
        userId: session.userId,
        displayName: session.displayName,
        hasOfflineLease: session.offlineLease != null,
      );
    } catch (_) {
      state = const SessionRestoreFailed(
        'Could not restore the saved session.',
      );
    }
  }

  Future<void> signOut() async {
    await ref.read(sessionStoreProvider).clear();
    state = const SessionSignedOut();
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
