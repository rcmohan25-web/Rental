import 'package:equatable/equatable.dart';

import 'json_helpers.dart';

/// The two ways the marketplace can work (docs/adr/ADR-001). One is active for everyone.
enum MarketplaceMode {
  managedRental('managed_rental', 'Managed Rental'),
  peerToPeer('peer_to_peer', 'Peer-to-Peer');

  const MarketplaceMode(this.wire, this.label);
  final String wire;

  /// Text shown in the UI.
  final String label;

  static MarketplaceMode fromWire(String value) => values.firstWhere(
        (e) => e.wire == value,
        orElse: () => throw FormatException('Unknown MarketplaceMode: $value'),
      );
}

/// `get_marketplace_config`: the mode for new requests. Apps use it only to choose what to show;
/// the server checks again and answers MODE_NOT_ACTIVE when an app is behind.
class MarketplaceConfig extends Equatable {
  const MarketplaceConfig({required this.mode, required this.version});

  factory MarketplaceConfig.fromJson(Map<String, dynamic> json) =>
      MarketplaceConfig(
        mode: MarketplaceMode.fromWire(json['active_mode'] as String),
        version: (json['version'] as num).toInt(),
      );

  final MarketplaceMode mode;

  /// Goes up by one with every switch.
  final int version;

  @override
  List<Object?> get props => [mode, version];
}

/// One switch in the history.
class MarketplaceSwitch extends Equatable {
  const MarketplaceSwitch({
    required this.at,
    required this.from,
    required this.to,
    required this.version,
    required this.reason,
    this.byName,
  });

  factory MarketplaceSwitch.fromJson(Map<String, dynamic> json) =>
      MarketplaceSwitch(
        at: parseTimestamp(json['at']),
        byName: json['by_name'] as String?,
        from: MarketplaceMode.fromWire(json['from_mode'] as String),
        to: MarketplaceMode.fromWire(json['to_mode'] as String),
        version: (json['version'] as num).toInt(),
        reason: (json['reason'] as String?) ?? '',
      );

  final DateTime at;
  final String? byName;
  final MarketplaceMode from;
  final MarketplaceMode to;

  /// The version this switch created.
  final int version;
  final String reason;

  @override
  List<Object?> get props => [at, byName, from, to, version, reason];
}

/// `admin_get_marketplace_config`: everything the Marketplace Settings page shows.
class MarketplaceAdminConfig extends Equatable {
  const MarketplaceAdminConfig({
    required this.config,
    required this.updatedAt,
    required this.canChange,
    required this.peerTermsPublished,
    required this.openManagedBookings,
    this.updatedByName,
    this.history = const [],
  });

  factory MarketplaceAdminConfig.fromJson(Map<String, dynamic> json) =>
      MarketplaceAdminConfig(
        config: MarketplaceConfig.fromJson(json),
        updatedAt: parseTimestamp(json['updated_at']),
        updatedByName: json['updated_by_name'] as String?,
        canChange: json['can_change'] == true,
        peerTermsPublished: json['peer_terms_published'] == true,
        openManagedBookings: (json['open_managed_bookings'] as num).toInt(),
        history: [
          for (final h in (json['history'] as List? ?? const []))
            MarketplaceSwitch.fromJson(Map<String, dynamic>.from(h as Map)),
        ],
      );

  final MarketplaceConfig config;
  final DateTime updatedAt;

  /// Null until the first switch.
  final String? updatedByName;

  /// The signed-in admin holds the permission. The server checks it again.
  final bool canChange;

  /// Peer-to-Peer cannot be switched on before.
  final bool peerTermsPublished;

  /// Bookings that finish under Managed Rental, whatever the mode is.
  final int openManagedBookings;

  /// The last 50 switches, newest first.
  final List<MarketplaceSwitch> history;

  @override
  List<Object?> get props => [
        config,
        updatedAt,
        updatedByName,
        canChange,
        peerTermsPublished,
        openManagedBookings,
        history,
      ];
}
