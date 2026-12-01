import 'package:flutter_test/flutter_test.dart';
import 'package:rental_admin/features/settings/application/settings_values.dart';
import 'package:rental_core/rental_core.dart';

SettingSpec _spec(String key) => settingSpecs.firstWhere((s) => s.key == key);

void main() {
  final commission = _spec(SettingKeys.commissionRate);
  final expiry = _spec(SettingKeys.requestExpiryHours);
  final minDeposit = _spec(SettingKeys.minDepositAmount);

  test('percent is typed as percent and stored as a fraction', () {
    expect(parseSettingInput(commission, '10'), 0.1);
    expect(parseSettingInput(commission, '7.25'), 0.0725);
    expect(parseSettingInput(commission, ' 0 '), 0);
    expect(parseSettingInput(commission, '100'), 1);
  });

  test('percent refuses out-of-range values and more than two decimals', () {
    expect(() => parseSettingInput(commission, '100.5'), throwsFormatException);
    expect(() => parseSettingInput(commission, '-1'), throwsFormatException);
    expect(() => parseSettingInput(commission, '0.001'), throwsFormatException);
    expect(() => parseSettingInput(commission, 'ten'), throwsFormatException);
  });

  test('whole numbers accept commas and respect the minimum', () {
    expect(parseSettingInput(minDeposit, '1,000'), 1000);
    expect(parseSettingInput(expiry, '48'), 48);
    expect(() => parseSettingInput(expiry, '0'), throwsFormatException);
    expect(() => parseSettingInput(minDeposit, '10.5'), throwsFormatException);
  });

  test('stored values show as typed', () {
    expect(formatSettingValue(commission, 0.1), '10');
    expect(formatSettingValue(commission, 0.0725), '7.25');
    expect(formatSettingValue(minDeposit, 1000.0), '1000');
    expect(formatSettingValue(commission, null), '');
  });

  test('every setting key is covered once', () {
    final keys = settingSpecs.map((s) => s.key).toList();
    expect(keys.toSet().length, keys.length);
    expect(SettingKeys.all.toSet().difference(keys.toSet()), isEmpty);
  });
}
