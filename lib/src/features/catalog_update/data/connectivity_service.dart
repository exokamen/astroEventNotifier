import 'package:connectivity_plus/connectivity_plus.dart';

// ---------------------------------------------------------------------------
// Connection status
// ---------------------------------------------------------------------------

/// Simplified connection status for catalog-update decisions.
enum ConnectionStatus {
  /// Connected via WiFi or Ethernet — unrestricted downloads.
  wifi,

  /// Connected via mobile / cellular data.
  mobile,

  /// No internet connection.
  none,
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/// Wraps [Connectivity] from `connectivity_plus` to provide a simple
/// [ConnectionStatus] for the catalog-update layer.
class ConnectivityService {
  final Connectivity _connectivity;

  ConnectivityService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  /// Current connection status.
  Future<ConnectionStatus> get status async {
    final results = await _connectivity.checkConnectivity();

    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return ConnectionStatus.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return ConnectionStatus.mobile;
    }
    // VPN, Bluetooth, or other — treat as wifi (unrestricted).
    if (results.contains(ConnectivityResult.vpn) ||
        results.contains(ConnectivityResult.other)) {
      return ConnectionStatus.wifi;
    }
    return ConnectionStatus.none;
  }

  /// Whether a catalog update should proceed given the current connection
  /// and the user's [allowMobileData] preference.
  Future<bool> canUpdate({required bool allowMobileData}) async {
    final s = await status;
    if (s == ConnectionStatus.none) return false;
    if (s == ConnectionStatus.mobile && !allowMobileData) return false;
    return true;
  }
}
