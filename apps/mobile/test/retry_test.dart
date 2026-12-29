import 'package:flutter_test/flutter_test.dart';
import 'package:rental/shared/retry.dart';
import 'package:rental_core/rental_core.dart' show AppException;

void main() {
  test('only a lost connection is read again, twice', () {
    const offline = AppException('offline', code: 'NETWORK');
    expect(retryLostConnection(0, offline), const Duration(milliseconds: 200));
    expect(retryLostConnection(1, offline), const Duration(milliseconds: 400));
    expect(retryLostConnection(2, offline), isNull);
    const refused = AppException('no', code: 'NOT_ALLOWED');
    expect(retryLostConnection(0, refused), isNull);
    expect(retryLostConnection(0, StateError('bug')), isNull);
  });
}
