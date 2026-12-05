import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import 'features/auth/application/auth_providers.dart';
import 'router/mobile_router.dart';
import 'shared/push/push_controller.dart';

class RentalApp extends ConsumerStatefulWidget {
  const RentalApp({super.key});

  @override
  ConsumerState<RentalApp> createState() => _RentalAppState();
}

class _RentalAppState extends ConsumerState<RentalApp> {
  StreamSubscription<String?>? _auth;

  @override
  void initState() {
    super.initState();
    // Build 1.2: register this phone for push whenever someone is signed in.
    final auth = ref.read(authRepositoryProvider);
    if (auth.currentUserId != null) {
      unawaited(ref.read(pushControllerProvider).start());
    }
    _auth = auth.watchUserId().listen((userId) {
      if (userId != null) unawaited(ref.read(pushControllerProvider).start());
    });
  }

  @override
  void dispose() {
    unawaited(_auth?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      scaffoldMessengerKey: rootMessengerKey,
      routerConfig: ref.watch(mobileRouterProvider),
    );
  }
}
