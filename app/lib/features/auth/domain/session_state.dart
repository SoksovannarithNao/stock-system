/// Session skeleton for Phase 1. Login, refresh rotation, and the offline lease
/// checkpoints arrive with the backend in Phase 4.
sealed class SessionState {
  const SessionState();
}

final class SessionRestoring extends SessionState {
  const SessionRestoring();
}

final class SessionSignedOut extends SessionState {
  const SessionSignedOut();
}

final class SessionSignedIn extends SessionState {
  const SessionSignedIn({
    required this.userId,
    this.displayName,
    this.hasOfflineLease = false,
  });

  final String userId;
  final String? displayName;
  final bool hasOfflineLease;
}

final class SessionRestoreFailed extends SessionState {
  const SessionRestoreFailed(this.message);

  final String message;
}
