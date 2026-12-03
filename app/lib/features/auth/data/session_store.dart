import 'dart:convert';

import 'secure_store.dart';

class StoredSession {
  const StoredSession({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
    this.displayName,
    this.offlineLease,
  });

  final String userId;
  final String accessToken;
  final String refreshToken;
  final String? displayName;
  final String? offlineLease;
}

/// Persists credentials exclusively through [SecureStore].
///
/// The whole session is written atomically as one JSON value under one key, so
/// a save can never leave a mix of two users' credentials behind. A value that
/// cannot be decoded is treated as signed out and removed.
class SessionStore {
  SessionStore(this._secureStore);

  final SecureStore _secureStore;

  static const String _sessionKey = 'session.v1';

  /// Keys written by the previous per-field implementation. They are cleaned
  /// up on save and clear. No released build used that format, so [read] does
  /// not probe them on every launch (a signed-out launch should do no extra
  /// secure-storage work).
  static const List<String> _legacyKeys = [
    'session.user_id',
    'session.display_name',
    'session.access_token',
    'session.refresh_token',
    'session.offline_lease',
  ];

  Future<StoredSession?> read() async {
    final raw = await _secureStore.read(_sessionKey);
    if (raw == null) {
      return null;
    }

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return StoredSession(
        userId: map['userId'] as String,
        accessToken: map['accessToken'] as String,
        refreshToken: map['refreshToken'] as String,
        displayName: map['displayName'] as String?,
        offlineLease: map['offlineLease'] as String?,
      );
    } catch (_) {
      await clear();
      return null;
    }
  }

  Future<void> save(StoredSession session) async {
    await _secureStore.write(
      _sessionKey,
      jsonEncode({
        'userId': session.userId,
        'accessToken': session.accessToken,
        'refreshToken': session.refreshToken,
        'displayName': session.displayName,
        'offlineLease': session.offlineLease,
      }),
    );

    // Do not leave a second copy of credentials from the old per-field format.
    await _deleteLegacyKeys();
  }

  Future<void> clear() async {
    await _secureStore.delete(_sessionKey);
    await _deleteLegacyKeys();
  }

  Future<void> _deleteLegacyKeys() async {
    for (final key in _legacyKeys) {
      await _secureStore.delete(key);
    }
  }
}
