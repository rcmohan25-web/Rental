import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

Future<String?> errorCode(Future<Object?> Function() action) async {
  try {
    await action();
    return null;
  } on AppException catch (e) {
    return e.code;
  }
}

ImageUpload _photo() => ImageUpload(bytes: Uint8List.fromList([1, 2, 3]));

void main() {
  late FakeIdentityStore store;
  late FakeAuthRepository auth;
  late FakeProfileRepository profiles;
  late FakeKycRepository kyc;
  late FakeAdminKycRepository admin;

  setUp(() {
    store = FakeIdentityStore();
    auth = FakeAuthRepository(store: store);
    profiles = FakeProfileRepository(store: store);
    kyc = FakeKycRepository(store: store);
    admin = FakeAdminKycRepository(store: store);
  });

  group('auth', () {
    test('sign up signs the user in with kyc none', () async {
      final result = await auth.signUp(
        email: ' Mina@Example.test ',
        password: 'longenough',
        fullName: 'Mina Tamang',
        phone: '9841000001',
      );
      expect(result.needsEmailConfirmation, isFalse);
      expect(auth.currentUserId, isNotNull);
      final profile = await profiles.getMyProfile();
      expect(profile.firstName, 'Mina');
      expect(profile.kycStatus, KycStatus.none);
      expect(profile.role, UserRole.user);
    });

    test('duplicate e-mail and short password are refused', () async {
      await auth.signUp(
        email: 'a@example.test',
        password: 'longenough',
        fullName: 'A',
        phone: '9841000002',
      );
      expect(
        await errorCode(
          () => auth.signUp(
            email: 'A@example.test',
            password: 'longenough',
            fullName: 'A',
            phone: '9841000003',
          ),
        ),
        'EMAIL_TAKEN',
      );
      expect(
        await errorCode(
          () => auth.signUp(
            email: 'b@example.test',
            password: 'short',
            fullName: 'B',
            phone: '9841000004',
          ),
        ),
        'WEAK_PASSWORD',
      );
    });

    test('sign-up needs a valid phone and stores it normalised', () async {
      expect(
        await errorCode(
          () => auth.signUp(
            email: 'p@example.test',
            password: 'longenough',
            fullName: 'P',
            phone: '12345',
          ),
        ),
        'INVALID_PHONE',
      );
      await auth.signUp(
        email: 'q@example.test',
        password: 'longenough',
        fullName: 'Q',
        phone: '+977 984-5550001',
      );
      expect((await profiles.getMyProfile()).phone, '9845550001');
    });

    test('a taken number does not block sign-up; setMyPhone refuses it',
        () async {
      await auth.signUp(
        email: 'r@example.test',
        password: 'longenough',
        fullName: 'R',
        phone: '9845550002',
      );
      await auth.signUp(
        email: 's@example.test',
        password: 'longenough',
        fullName: 'S',
        phone: '9845550002',
      );
      expect((await profiles.getMyProfile()).phone, isNull);
      expect(
        await errorCode(() => profiles.setMyPhone('9845550002')),
        'PHONE_TAKEN',
      );
      expect(await profiles.setMyPhone('9845550003'), '9845550003');
    });

    test('wrong password gives INVALID_CREDENTIALS, sign out clears', () async {
      expect(
        await errorCode(
          () => auth.signIn(email: 'admin@sapati.test', password: 'nope'),
        ),
        'INVALID_CREDENTIALS',
      );
      await auth.signIn(email: 'admin@sapati.test', password: 'admin12345');
      expect(auth.currentUserId, FakeIdentityStore.adminId);
      await auth.signOut();
      expect(auth.currentUserId, isNull);
    });

    test('watchUserId emits the current id and then changes', () async {
      final seen = <String?>[];
      final sub = auth.watchUserId().listen(seen.add);
      await Future<void>.delayed(Duration.zero);
      await auth.signIn(email: 'admin@sapati.test', password: 'admin12345');
      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen, [null, FakeIdentityStore.adminId, null]);
    });
  });

  group('profile', () {
    test('signed out gives NOT_AUTHENTICATED', () async {
      expect(await errorCode(profiles.getMyProfile), 'NOT_AUTHENTICATED');
    });

    test('update writes name, phone and area', () async {
      await auth.signIn(email: 'admin@sapati.test', password: 'admin12345');
      final p = await profiles.updateMyProfile(
        fullName: 'New Name',
        phone: '9800000000',
        area: Area.bhaktapur,
      );
      expect(p.fullName, 'New Name');
      expect(p.phone, '9800000000');
      expect(p.area, Area.bhaktapur);
    });
  });

  group('ID check, end to end', () {
    Future<void> signUpUser() => auth.signUp(
          email: 'user@example.test',
          password: 'longenough',
          fullName: 'Test User',
          phone: '9841000005',
        );

    test(
      'submit, admin rejects with reason, user resubmits, admin approves',
      () async {
        await signUpUser();
        final userId = auth.currentUserId!;
        final submitted = await kyc.submitKyc(
          idPhoto: _photo(),
          facePhoto: _photo(),
        );
        expect(submitted.status, KycStatus.pending);
        expect(
          await errorCode(
            () => kyc.submitKyc(idPhoto: _photo(), facePhoto: _photo()),
          ),
          'INVALID_STATE',
        );

        await auth.signIn(email: 'admin@sapati.test', password: 'admin12345');
        final pending = await admin.listPending();
        expect(pending.items.single.userId, userId);
        expect(
          await errorCode(
            () => admin.review(userId: userId, approve: false, reason: ' '),
          ),
          'REASON_REQUIRED',
        );
        await admin.review(userId: userId, approve: false, reason: 'Blurry');
        expect((await admin.listPending()).items, isEmpty);

        await auth.signIn(email: 'user@example.test', password: 'longenough');
        final rejected = await kyc.getMyKycStatus();
        expect(rejected.status, KycStatus.rejected);
        expect(rejected.reason, 'Blurry');
        await kyc.submitKyc(idPhoto: _photo(), facePhoto: _photo());
        expect((await kyc.getMyKycStatus()).reason, isNull);

        await auth.signIn(email: 'admin@sapati.test', password: 'admin12345');
        await admin.review(userId: userId, approve: true);
        await auth.signIn(email: 'user@example.test', password: 'longenough');
        expect((await profiles.getMyProfile()).kycStatus, KycStatus.verified);
      },
    );

    test('a normal user cannot use the admin repository', () async {
      await signUpUser();
      expect(await errorCode(admin.listPending), 'NOT_ADMIN');
    });
  });

  group('account recovery and changes', () {
    Future<void> signUp(String email) => auth.signUp(
          email: email,
          password: 'first-password',
          fullName: 'Mina Tamang',
          phone: '9841000001',
        );

    test('sign-up waits for the code when confirmation is on', () async {
      store.requireEmailConfirmation = true;
      final result = await auth.signUp(
        email: 'mina@example.test',
        password: 'first-password',
        fullName: 'Mina Tamang',
        phone: '9841000001',
      );
      expect(result.needsEmailConfirmation, isTrue);
      expect(auth.currentUserId, isNull);
      expect(
        await errorCode(
          () => auth.signIn(
            email: 'mina@example.test',
            password: 'first-password',
          ),
        ),
        'EMAIL_NOT_CONFIRMED',
      );
      expect(
        await errorCode(
          () => auth.confirmSignUp(email: 'mina@example.test', code: '999999'),
        ),
        'INVALID_CODE',
      );
      await auth.confirmSignUp(
        email: 'mina@example.test',
        code: FakeIdentityStore.code,
      );
      expect(auth.currentEmail, 'mina@example.test');
    });

    test('a reset code opens the account and the new password replaces it',
        () async {
      await signUp('mina@example.test');
      await auth.signOut();
      expect(
        await errorCode(
          () => auth.confirmPasswordResetCode(
            email: 'mina@example.test',
            code: FakeIdentityStore.code,
          ),
        ),
        'INVALID_CODE',
        reason: 'no code was asked for yet',
      );
      await auth.sendPasswordResetCode('mina@example.test');
      await auth.confirmPasswordResetCode(
        email: 'mina@example.test',
        code: FakeIdentityStore.code,
      );
      expect(
        await errorCode(() => auth.setNewPassword('short')),
        'WEAK_PASSWORD',
      );
      await auth.setNewPassword('second-password');
      await auth.signOut();
      expect(
        await errorCode(
          () => auth.signIn(
            email: 'mina@example.test',
            password: 'first-password',
          ),
        ),
        'INVALID_CREDENTIALS',
      );
      await auth.signIn(
        email: 'mina@example.test',
        password: 'second-password',
      );
    });

    test('asking a code for an unknown address looks the same', () async {
      expect(
        await errorCode(() => auth.sendPasswordResetCode('no@example.test')),
        isNull,
      );
    });

    test('changing the password needs the current one and a new one', () async {
      await signUp('mina@example.test');
      Future<String?> change(String current, String next) => errorCode(
            () => auth.changePassword(
              currentPassword: current,
              newPassword: next,
            ),
          );
      expect(await change('wrong', 'second-password'), 'INVALID_CREDENTIALS');
      expect(
        await change('first-password', 'first-password'),
        'SAME_PASSWORD',
      );
      expect(await change('first-password', 'second-password'), isNull);
    });

    test('changing the e-mail needs a code from both addresses', () async {
      await signUp('mina@example.test');
      expect(
        await errorCode(
          () => auth.requestEmailChange(
            currentPassword: 'first-password',
            newEmail: 'admin@sapati.test',
          ),
        ),
        'EMAIL_TAKEN',
      );
      await auth.requestEmailChange(
        currentPassword: 'first-password',
        newEmail: 'new@example.test',
      );
      await auth.confirmEmailChange(
        email: 'new@example.test',
        code: FakeIdentityStore.code,
      );
      expect(auth.currentEmail, 'mina@example.test');
      await auth.confirmEmailChange(
        email: 'mina@example.test',
        code: FakeIdentityStore.code,
      );
      expect(auth.currentEmail, 'new@example.test');
    });
  });
}
