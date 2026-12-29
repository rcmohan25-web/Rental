import 'package:rental_core/rental_core.dart' show AppException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../two_step_repository.dart';
import 'supabase_helpers.dart';

class SupabaseTwoStepRepository implements TwoStepRepository {
  SupabaseTwoStepRepository(this._client);

  final SupabaseClient _client;

  GoTrueMFAApi get _mfa => _client.auth.mfa;

  /// Must not refresh the session (as listFactors does): the router asks on
  /// every auth event, and a refresh is one.
  @override
  Future<TwoStepStatus> status() => guarded(() async {
        final level = _mfa.getAuthenticatorAssuranceLevel();
        if (level.currentLevel == AuthenticatorAssuranceLevels.aal2) {
          return TwoStepStatus.done;
        }
        if (level.nextLevel == AuthenticatorAssuranceLevels.aal2) {
          return TwoStepStatus.codeNeeded;
        }
        // Without an app, the database says whether the password is enough.
        return await _client.rpc('is_admin') == true
            ? TwoStepStatus.offered
            : TwoStepStatus.setupNeeded;
      });

  @override
  Future<TwoStepKey> startSetup() => guarded(() async {
        final factors = await _mfa.listFactors();
        if (factors.totp.isNotEmpty) {
          throw const AppException('Code needed.', code: 'TWO_STEP_REQUIRED');
        }
        for (final old in factors.all) {
          await _mfa.unenroll(old.id);
        }
        final factor = await _mfa.enroll(issuer: 'Rental Admin');
        final totp = factor.totp!;
        return TwoStepKey(id: factor.id, secret: totp.secret, uri: totp.uri);
      });

  @override
  Future<void> finishSetup(TwoStepKey key, String code) => guarded(
        () => _mfa.challengeAndVerify(factorId: key.id, code: code.trim()),
      );

  @override
  Future<void> enterCode(String code) => guarded(() async {
        final factors = _client.auth.currentUser?.factors ?? const <Factor>[];
        final app = factors.firstWhere(
          (f) =>
              f.factorType == FactorType.totp &&
              f.status == FactorStatus.verified,
        );
        await _mfa.challengeAndVerify(factorId: app.id, code: code.trim());
      });
}
