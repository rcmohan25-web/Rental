import 'package:rental_core/rental_core.dart' show AppException;

import '../two_step_repository.dart';
import 'fake_identity_store.dart';

/// In-memory second step. Done from the start, so the offline panel does not
/// ask for it; tests start it in another [current] state. The code is always
/// [FakeIdentityStore.code].
class FakeTwoStepRepository implements TwoStepRepository {
  FakeTwoStepRepository({
    this.current = TwoStepStatus.done,
    this.latency = Duration.zero,
  });

  final Duration latency;
  TwoStepStatus current;

  @override
  Future<TwoStepStatus> status() async => current;

  @override
  Future<TwoStepKey> startSetup() async {
    await Future<void>.delayed(latency);
    if (current == TwoStepStatus.codeNeeded) {
      throw const AppException('Code needed.', code: 'TWO_STEP_REQUIRED');
    }
    const secret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
    return const TwoStepKey(
      id: 'fake-factor',
      secret: secret,
      uri: 'otpauth://totp/Rental%20Admin:admin@sapati.test'
          '?issuer=Rental%20Admin&secret=$secret',
    );
  }

  @override
  Future<void> finishSetup(TwoStepKey key, String code) => enterCode(code);

  @override
  Future<void> enterCode(String code) async {
    await Future<void>.delayed(latency);
    if (code.trim() != FakeIdentityStore.code) {
      throw const AppException('Wrong code.', code: 'INVALID_CODE');
    }
    current = TwoStepStatus.done;
  }
}
