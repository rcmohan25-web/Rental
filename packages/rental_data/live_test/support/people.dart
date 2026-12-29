import 'package:rental_data/repositories/supabase/supabase_repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_stack.dart';
import 'totp.dart';

/// A person with an own phone or browser: one signed-in client.
class Person {
  Person._(this.email, this.client);

  static const String password = 'live-test-password';

  final String email;
  final SupabaseClient client;

  String get id => client.auth.currentUser!.id;

  /// Signs up in the app and confirms the e-mail with the code in it.
  static Future<Person> signUp(String fullName) async {
    final client = LocalStack.appClient();
    final auth = SupabaseAuthRepository(client);
    final email = LocalStack.newEmail(fullName.split(' ').first.toLowerCase());
    await auth.signUp(
      email: email,
      password: password,
      fullName: fullName,
      phone: LocalStack.newPhone(),
    );
    await auth.confirmSignUp(
      email: email,
      code: await LocalStack.codeFor(email, subject: 'Your Rental code'),
    );
    return Person._(email, client);
  }

  /// An admin who has only a password so far.
  static Future<Person> newAdmin(String fullName) async {
    final admin = await signUp(fullName);
    await LocalStack.makeAdmin(admin.id);
    return admin;
  }

  /// The same account in another browser, signed in with the password only.
  Future<Person> signInAgain() async {
    final other = LocalStack.appClient();
    await SupabaseAuthRepository(other)
        .signIn(email: email, password: password);
    return Person._(email, other);
  }

  /// Sets up an authenticator app. Returns its key.
  Future<String> setUpTwoStep() async {
    final twoStep = SupabaseTwoStepRepository(client);
    final key = await twoStep.startSetup();
    await twoStep.finishSetup(key, totpCode(key.secret));
    return key.secret;
  }
}
