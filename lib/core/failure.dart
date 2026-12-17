class AppFailure implements Exception {
  const AppFailure(this.message, {this.retryable = false, this.retryAfter});

  final String message;
  final bool retryable;
  final Duration? retryAfter;

  @override
  String toString() => message;
}

String errorMessage(Object error) => error is AppFailure
    ? error.message
    : 'Could not complete this on your device. Please try again.';
