import 'dart:async';
import 'dart:math';

import '../../../core/failure.dart';
import '../../../core/network_monitor.dart';
import 'sync_gateway.dart';

class SyncEngine {
  SyncEngine({
    required this.gateway,
    required this.network,
    DateTime Function()? now,
    double Function()? jitter,
  }) : now = now ?? DateTime.now,
       jitter = jitter ?? Random().nextDouble;

  final SyncGateway gateway;
  final NetworkMonitor network;
  final DateTime Function() now;
  final double Function() jitter;
  StreamSubscription<bool>? _connectivity;
  Timer? _timer;
  Future<void>? _running;
  bool _disposed = false;
  final _errors = StreamController<String>.broadcast();
  Stream<String> get errors => _errors.stream;

  Future<void> start() async {
    await gateway.recoverInterrupted();
    if (_disposed) return;
    _connectivity = network.changes.listen(
      (online) {
        if (online) {
          kick();
        } else {
          _timer?.cancel();
        }
      },
      onError: (_) => _report('Unable to read connectivity. Retry when ready.'),
    );
    kick();
  }

  // All automatic triggers are supervised: storage/platform failures are
  // surfaced instead of becoming unhandled asynchronous exceptions.
  void kick() => unawaited(
    flush().catchError((Object error) {
      _report(
        error is AppFailure ? error.message : 'Sync paused. Please try again.',
      );
    }),
  );

  Future<void> flush() => _running ??= _drain();

  Future<void> _drain() async {
    _timer?.cancel();
    try {
      while (!_disposed && await network.isOnline) {
        final mutation = await gateway.claimNext(now());
        if (mutation == null) break;
        try {
          await gateway.send(mutation);
          await gateway.acknowledge(mutation);
        } catch (error) {
          final failure = error is AppFailure
              ? error
              : const AppFailure(
                  'Could not sync this change. Please retry.',
                  retryable: true,
                );
          final exhausted = !failure.retryable || mutation.attempts >= 5;
          final delay =
              failure.retryAfter ??
              Duration(
                milliseconds:
                    (min(pow(2, mutation.attempts - 1), 60) *
                            1000 *
                            (1 + jitter() * .2))
                        .round(),
              );
          await gateway.fail(
            mutation,
            failure,
            nextAttemptAt: now().add(delay),
            exhausted: exhausted,
          );
        }
      }
      if (!_disposed && await network.isOnline) {
        final next = await gateway.nextRetryAt();
        if (next != null) {
          final delay = next.difference(now());
          _timer = Timer(delay.isNegative ? Duration.zero : delay, kick);
        }
      }
    } finally {
      _running = null;
    }
  }

  void _report(String message) {
    if (!_disposed) _errors.add(message);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_connectivity?.cancel());
    unawaited(_errors.close());
  }
}
