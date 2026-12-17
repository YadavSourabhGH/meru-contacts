class AppFailure implements Exception {
  const AppFailure(this.message, {this.retryable = false, this.retryAfter});

  final String message;
  final bool retryable;
  final Duration? retryAfter;

  @override
  String toString() => message;
}
