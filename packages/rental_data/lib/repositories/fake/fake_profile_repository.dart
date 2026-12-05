import 'package:rental_core/rental_core.dart' show AppException, NepaliPhone;

import '../../models/models.dart';
import '../profile_repository.dart';
import 'fake_identity_store.dart';

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({
    FakeIdentityStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeIdentityStore();

  final FakeIdentityStore store;
  final Duration latency;

  @override
  Future<Profile> getMyProfile() async {
    await Future<void>.delayed(latency);
    return store.me.toProfile();
  }

  @override
  Future<Profile> updateMyProfile({
    required String fullName,
    String? phone,
    Area? area,
  }) async {
    await Future<void>.delayed(latency);
    final me = store.me;
    if (phone != null && phone.trim().isNotEmpty) await setMyPhone(phone);
    me.fullName = fullName.trim();
    me.area = area;
    return me.toProfile();
  }

  @override
  Future<String> setMyPhone(String phone) async {
    await Future<void>.delayed(latency);
    final clean = NepaliPhone.normalize(phone);
    if (clean == null) {
      throw const AppException(
        'Enter a Nepali mobile number, for example 98XXXXXXXX.',
        code: 'INVALID_PHONE',
      );
    }
    final me = store.me;
    if (store.accounts.any((a) => a.id != me.id && a.phone == clean)) {
      throw const AppException(
        'This number is already used by another account.',
        code: 'PHONE_TAKEN',
      );
    }
    me.phone = clean;
    return clean;
  }
}
