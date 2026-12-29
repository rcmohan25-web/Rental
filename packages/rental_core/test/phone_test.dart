import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';

// The same cases as phone_and_retry_safety.test.sql (rental_private.normalize_phone).
void main() {
  test('Nepali mobile numbers are normalised to ten digits', () {
    expect(NepaliPhone.normalize('+977 984-1234567'), '9841234567');
    expect(NepaliPhone.normalize('00977 9612345678'), '9612345678');
    expect(NepaliPhone.normalize('9712345678'), '9712345678');
    expect(NepaliPhone.normalize('977 9801234567'), '9801234567');
  });

  test('anything else is refused', () {
    expect(NepaliPhone.normalize('9512345678'), isNull);
    expect(NepaliPhone.normalize('98123'), isNull);
    expect(NepaliPhone.normalize('abc'), isNull);
    expect(NepaliPhone.normalize(null), isNull);
    expect(NepaliPhone.normalize(''), isNull);
  });

  test('validator messages and display form', () {
    expect(NepaliPhone.validate(''), 'Enter your mobile number.');
    expect(NepaliPhone.validate('123'), contains('98XXXXXXXX'));
    expect(NepaliPhone.validate('9841234567'), isNull);
    expect(NepaliPhone.display('9841234567'), '+977 984-1234567');
  });
}
