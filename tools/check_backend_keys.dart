// Stops a release that has no usable backend keys. Used by the release and deploy workflows:
//   SUPABASE_URL=... SUPABASE_ANON_KEY=... dart run tools/check_backend_keys.dart
// The rule itself is shared with the apps, which refuse to start for the same reasons.
import 'dart:io';

// The file has no package to depend on: tools/ is not part of the workspace.
// ignore: avoid_relative_lib_imports
import '../packages/rental_core/lib/config/backend_keys.dart';

void main() {
  final env = Platform.environment;
  final problem = checkBackendKeys(
    url: env['SUPABASE_URL'] ?? '',
    anonKey: env['SUPABASE_ANON_KEY'] ?? '',
    release: true,
  );
  if (problem == null) {
    stdout.writeln('Backend keys are usable for a release.');
    return;
  }
  // Never print the values.
  stdout.writeln('::error::${problem.code}: ${problem.explanation}');
  exitCode = 1;
}
