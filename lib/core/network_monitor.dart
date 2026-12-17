import 'package:connectivity_plus/connectivity_plus.dart';

abstract interface class NetworkMonitor {
  Future<bool> get isOnline;
  Stream<bool> get changes;
}

class DeviceNetworkMonitor implements NetworkMonitor {
  DeviceNetworkMonitor(this.connectivity);
  final Connectivity connectivity;

  @override
  Future<bool> get isOnline async => !(await connectivity.checkConnectivity())
      .contains(ConnectivityResult.none);

  @override
  Stream<bool> get changes => connectivity.onConnectivityChanged
      .map((results) => !results.contains(ConnectivityResult.none))
      .distinct();
}
