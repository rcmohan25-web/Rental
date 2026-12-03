import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../config/app_env.dart';

/// Tells whether the backend host can be reached. Owner: Mohan (Build 0.7).
abstract class ConnectivityProbe {
  Future<bool> isOnline();
}

/// Looks up the Supabase host name. No package needed; good enough to tell "no connection".
class DnsConnectivityProbe implements ConnectivityProbe {
  DnsConnectivityProbe(this.host);

  final String host;

  @override
  Future<bool> isOnline() async {
    try {
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on Object {
      return false;
    }
  }
}

/// Null in fake mode (no backend, nothing to reach): the app counts as online.
final connectivityProbeProvider = Provider<ConnectivityProbe?>((ref) {
  if (!AppEnv.isConfigured) return null;
  final host = Uri.tryParse(AppEnv.supabaseUrl)?.host ?? '';
  return host.isEmpty ? null : DnsConnectivityProbe(host);
});

/// True while the backend can be reached. Checked now and every 15 seconds.
final onlineProvider = StreamProvider<bool>((ref) async* {
  final probe = ref.watch(connectivityProbeProvider);
  if (probe == null) {
    yield true;
    return;
  }
  while (true) {
    yield await probe.isOnline();
    await Future<void>.delayed(const Duration(seconds: 15));
  }
});

/// Thin bar shown at the top of the tab screens while offline.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandColors.warning,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: const [
              Icon(Icons.cloud_off, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'You are offline. Changes cannot be saved until the '
                  'connection is back.',
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
