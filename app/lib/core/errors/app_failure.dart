/// A user-safe failure. Implementations must not include tokens, raw SQL, or
/// other sensitive detail in [message]; diagnostics belong in [cause].
sealed class AppFailure {
  const AppFailure(
    this.message, {
    this.cause,
    this.stackTrace,
  });

  final String message;
  final Object? cause;
  final StackTrace? stackTrace;
}

final class StorageFailure extends AppFailure {
  const StorageFailure(
    super.message, {
    super.cause,
    super.stackTrace,
  });
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message);
}

final class NotFoundFailure extends AppFailure {
  const NotFoundFailure(super.message);
}

final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure(
    super.message, {
    super.cause,
    super.stackTrace,
  });
}
