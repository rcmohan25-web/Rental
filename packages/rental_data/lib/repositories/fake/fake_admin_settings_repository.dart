import 'package:rental_core/rental_core.dart' show AppException, SettingKeys;

import '../admin_settings_repository.dart';

/// In-memory settings. Placeholder numbers (the approved ones plus illustrative values).
class FakeAdminSettingsRepository implements AdminSettingsRepository {
  FakeAdminSettingsRepository({this.latency = Duration.zero})
      : _values = <String, Object?>{
          SettingKeys.commissionRate: 0.1,
          SettingKeys.depositRate: 0.2,
          SettingKeys.minDepositAmount: 1000,
          SettingKeys.lateFeeMultiplier: 1.5,
          SettingKeys.returnGraceHours: 24,
          SettingKeys.legalActionPeriodDays: 14,
          SettingKeys.requestExpiryHours: 48,
          SettingKeys.minDeclaredValue: 2000,
          SettingKeys.autoApproveOrders: true,
          SettingKeys.idPhotoRetentionDays: 30,
          SettingKeys.phoneRequired: true,
          SettingKeys.gatewayPayments: true,
          SettingKeys.paymentHoldMinutes: 30,
          SettingKeys.deliveryAddressRequired: true,
          SettingKeys.adminTwoStepRequired: false,
          SettingKeys.complaintResponseDays: 15,
          SettingKeys.prohibitedItemsApproved: false,
        };

  final Duration latency;
  final Map<String, Object?> _values;

  /// The current values, for the other fakes.
  Map<String, Object?> get values => Map<String, Object?>.unmodifiable(_values);

  @override
  Future<Map<String, Object?>> getAll() async {
    await Future<void>.delayed(latency);
    return Map<String, Object?>.of(_values);
  }

  @override
  Future<void> update(String key, Object value) async {
    await Future<void>.delayed(latency);
    if (!SettingKeys.all.contains(key)) {
      throw const AppException('Unknown key.', code: 'INVALID_KEY');
    }
    final minDeposit = key == SettingKeys.minDepositAmount
        ? value
        : _values[SettingKeys.minDepositAmount];
    final minDeclared = key == SettingKeys.minDeclaredValue
        ? value
        : _values[SettingKeys.minDeclaredValue];
    if (minDeposit is num && minDeclared is num && minDeposit > minDeclared) {
      throw const AppException('Not allowed.', code: 'INVALID_VALUE');
    }
    _values[key] = value;
  }
}
