import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// What a complaint is about. The labels are shown in both apps.
enum ComplaintCategory {
  payment('payment', 'Payment, refund or payout'),
  item('item', 'Item or delivery'),
  person('person', 'Another person'),
  account('account', 'My account or ID check'),
  privacy('privacy', 'My personal data'),
  other('other', 'Something else');

  const ComplaintCategory(this.wire, this.label);
  final String wire;
  final String label;

  static ComplaintCategory fromWire(String value) =>
      values.firstWhere((c) => c.wire == value, orElse: () => other);
}

enum ComplaintStatus {
  received('received', 'Received'),
  inReview('in_review', 'In review'),
  resolved('resolved', 'Resolved'),
  rejected('rejected', 'Not upheld');

  const ComplaintStatus(this.wire, this.label);
  final String wire;
  final String label;

  bool get isOpen => this == received || this == inReview;

  static ComplaintStatus fromWire(String value) => values.firstWhere(
        (s) => s.wire == value,
        orElse: () => throw FormatException('Unknown ComplaintStatus: $value'),
      );
}

/// A complaint to Sapati, with the number and the deadline the server gave it.
class Complaint extends Equatable {
  const Complaint({
    required this.id,
    required this.number,
    required this.category,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.dueAt,
    this.bookingId,
    this.itemTitle,
    this.answer,
    this.closedAt,
  });

  factory Complaint.fromJson(Map<String, dynamic> json) => Complaint(
        id: json['id'] as String,
        number: json['number'] as String,
        category: ComplaintCategory.fromWire(json['category'] as String),
        description: json['description'] as String,
        status: ComplaintStatus.fromWire(json['status'] as String),
        createdAt: parseTimestamp(json['created_at']),
        dueAt: parseTimestamp(json['due_at']),
        bookingId: json['booking_id'] as String?,
        itemTitle: json['item_title'] as String?,
        answer: json['answer'] as String?,
        closedAt: parseTimestampOrNull(json['closed_at']),
      );

  final String id;

  /// For example C-2026-00012. The user can quote it anywhere.
  final String number;
  final ComplaintCategory category;
  final String description;
  final ComplaintStatus status;
  final DateTime createdAt;

  /// Sapati answers before this moment.
  final DateTime dueAt;
  final String? bookingId;
  final String? itemTitle;

  /// Set when the complaint is closed.
  final String? answer;
  final DateTime? closedAt;

  bool isLate(DateTime now) => status.isOpen && now.isAfter(dueAt);

  @override
  List<Object?> get props => [
        id,
        number,
        category,
        description,
        status,
        createdAt,
        dueAt,
        bookingId,
        itemTitle,
        answer,
        closedAt,
      ];
}

/// A complaint as an admin sees it.
class AdminComplaint extends Equatable {
  const AdminComplaint({
    required this.complaint,
    required this.userName,
    this.userStatus = 'active',
    this.closedByName,
  });

  factory AdminComplaint.fromJson(Map<String, dynamic> json) => AdminComplaint(
        complaint: Complaint.fromJson(json),
        userName: (json['user_name'] as String?) ?? 'User',
        userStatus: (json['user_status'] as String?) ?? 'active',
        closedByName: json['closed_by_name'] as String?,
      );

  final Complaint complaint;
  final String userName;
  final String userStatus;
  final String? closedByName;

  @override
  List<Object?> get props => [complaint, userName, userStatus, closedByName];
}

/// Shortest and longest text of a complaint and of an answer, as on the server.
abstract final class ComplaintLimits {
  static const int minText = 10;
  static const int minAnswer = 5;
  static const int maxText = 2000;
  static const int maxOpen = 5;
}

/// The signed-in user's complaints (RPCs `submit_complaint`,
/// `list_my_complaints`). Works for suspended users too.
abstract class ComplaintRepository {
  /// Sending the same open complaint again returns the first one. Errors:
  /// INVALID_VALUE, NOT_ALLOWED (not a party of [bookingId]), RATE_LIMITED
  /// (five are open already).
  Future<Complaint> submit({
    required ComplaintCategory category,
    required String description,
    String? bookingId,
  });

  /// Newest first.
  Future<List<Complaint>> mine();
}

/// RPCs `admin_list_complaints` and `admin_update_complaint`.
abstract class AdminComplaintRepository {
  /// Open ones with the nearest deadline first, or closed ones, newest first.
  Future<ListPage<AdminComplaint>> list({
    bool open = true,
    String? after,
    int limit = ListPage.size,
  });

  /// INVALID_STATE when it is in review already or closed.
  Future<void> startReview(String id);

  /// Closes it for good. The user reads [answer]. NOTE_REQUIRED without one.
  Future<void> close(String id, {required bool upheld, required String answer});
}
