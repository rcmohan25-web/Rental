import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../../shell/presentation/case_decision_dialog.dart';
import '../../shell/presentation/evidence_photo.dart';
import '../application/case_providers.dart';
import 'widgets/case_card.dart';

const Map<String, String> _caseErrors = {
  'INVALID_STATE':
      'This case changed, or it is not ready for that step yet. Reload the '
          'case and look again.',
  'INVALID_VALUE':
      'That amount is not allowed: a deduction is 1 to the deposit, and "no '
          'deduction" takes no amount.',
};

/// One case: every piece of evidence side by side, the handover code state, the money, and the
/// decisions that fit the booking's state (settle, open a dispute, close with or without a
/// deduction, escalate, reset the code). Every decision needs a note and is audited.
/// Owner: Mohan.
class CaseDetailScreen extends ConsumerWidget {
  const CaseDetailScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(adminCaseDetailProvider(bookingId));
    return detail.when(
      loading: () => const LoadingView(message: 'Loading case'),
      error: (e, _) => ErrorState(
        message: adminErrorText(e),
        onRetry: () => ref.invalidate(adminCaseDetailProvider(bookingId)),
      ),
      data: (d) => _CaseBody(detail: d),
    );
  }
}

class _CaseBody extends ConsumerStatefulWidget {
  const _CaseBody({required this.detail});

  final AdminCaseDetail detail;

  @override
  ConsumerState<_CaseBody> createState() => _CaseBodyState();
}

class _CaseBodyState extends ConsumerState<_CaseBody> {
  bool _busy = false;

  AdminCaseDetail get d => widget.detail;
  Booking get b => d.booking;

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      refreshCases(ref, bookingId: b.id);
      if (mounted) _toast(done);
    } catch (e) {
      if (mounted) _toast(adminErrorText(e, overrides: _caseErrors));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settle() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Settle this booking?'),
        content: Text(
          'The Renter earning (${Formatters.npr(b.renterEarning)}) and the full '
          'deposit refund (${Formatters.npr(b.deposit)}) become due. You pay '
          'them outside the app and record each one in Settlement and ledger.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Settle'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(
      () => ref.read(adminCaseRepositoryProvider).settle(b.id),
      'Settled. Earning and refund are due in the ledger.',
    );
  }

  Future<void> _decide(CaseDecision decision) async {
    final (title, explanation, confirm, done) = switch (decision) {
      CaseDecision.openDispute => (
          'Open a dispute',
          'The booking moves to "In dispute". The Renter earning stays on hold '
              'until you close the case.',
          'Open dispute',
          'Dispute opened.',
        ),
      CaseDecision.noDeduction => (
          'Close without a deduction',
          'The Renter gets the normal earning (${Formatters.npr(b.renterEarning)}) '
              'and the Borrower the full deposit (${Formatters.npr(b.deposit)}).',
          'Close case',
          'Case closed. Earning and refund are due.',
        ),
      CaseDecision.deduct => (
          'Close with a deduction',
          'The amount moves from the Borrower refund to the Renter earning. '
              '${HonestyTexts.claimsRecorded}',
          'Close with deduction',
          'Case closed with a deduction.',
        ),
      CaseDecision.escalate => (
          'Escalate to the legal process',
          HonestyTexts.legalOffline,
          'Escalate',
          'Case escalated.',
        ),
    };
    final input = await askCaseDecision(
      context,
      title: title,
      explanation: explanation,
      confirmLabel: confirm,
      maxAmount: decision == CaseDecision.deduct ? b.deposit : null,
    );
    if (input == null || !mounted) return;
    await _run(
      () => ref.read(adminCaseRepositoryProvider).resolve(
            bookingId: b.id,
            decision: decision,
            note: input.note,
            deductionAmount: input.amount,
          ),
      done,
    );
  }

  Future<void> _resetCode() async {
    final reason = await askReason(
      context,
      title: 'Reset the handover code?',
      hint: 'Why? (kept in the audit log)',
      confirmLabel: 'Reset code',
    );
    if (reason == null || !mounted) return;
    await _run(
      () => ref
          .read(adminCaseRepositoryProvider)
          .resetHandoverCode(b.id, reason: reason),
      'New code issued. The Borrower sees it in the app; five attempts again.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final flags = d.summary.flags;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            TextButton.icon(
              onPressed: () => context.go('/disputes'),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Disputes'),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Reload',
              icon: const Icon(Icons.refresh),
              onPressed: () => refreshCases(ref, bookingId: b.id),
            ),
          ],
        ),
        CaseCard(item: d.summary),
        const SizedBox(height: 12),
        _Section(
          title: 'Money (snapshot of the booking)',
          children: [
            _kv('Rental fee', Formatters.npr(b.rentalFee)),
            _kv('Deposit held by Sapati', Formatters.npr(b.deposit)),
            _kv('Sapati commission', Formatters.npr(b.commissionAmount)),
            _kv('Renter earning', Formatters.npr(b.renterEarning)),
            _kv('Daily rate', Formatters.npr(b.dailyPrice)),
            if (flags.contains(CaseFlag.lateReturn) ||
                flags.contains(CaseFlag.overdue))
              _kv(
                'Days after the end date',
                '${d.summary.lateDays} (late-fee rule not approved yet: '
                    'decide any deduction yourself)',
              ),
          ],
        ),
        if (d.code != null)
          _Section(
            title: 'Handover code',
            children: [
              Text(
                d.code!.used
                    ? 'Used at the handover.'
                    : d.code!.locked
                        ? 'Locked after five wrong attempts.'
                        : '${d.code!.attempts} wrong '
                            '${d.code!.attempts == 1 ? 'attempt' : 'attempts'} '
                            'so far (locks at five).',
              ),
              if (d.code!.resetCount > 0)
                Text('Reset ${d.code!.resetCount} times.'),
              const Text(
                'Admins never see the code. A reset issues a new one to the '
                'Borrower.',
                style: TextStyle(color: BrandColors.textMuted),
              ),
              if (b.status == BookingStatus.paymentVerified &&
                  !d.code!.used) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SecondaryButton(
                    label: 'Reset handover code',
                    icon: Icons.lock_reset,
                    onPressed: _busy ? null : _resetCode,
                  ),
                ),
              ],
            ],
          ),
        _Section(
          title: 'Pickup evidence (Renter)',
          children: d.pickup == null
              ? const [Text('No handover recorded yet.')]
              : [
                  Text(
                    'Recorded ${Formatters.dateTime(d.pickup!.recordedAt.toLocal())}',
                  ),
                  const SizedBox(height: 8),
                  EvidenceStrip(
                    photos: [
                      for (final (i, url) in d.pickup!.itemPhotoUrls.indexed)
                        (label: 'Item ${i + 1}', url: url),
                      if (d.pickup!.borrowerFaceUrl != null)
                        (
                          label: 'Borrower face',
                          url: d.pickup!.borrowerFaceUrl!
                        ),
                      if (d.pickup!.borrowerIdPhotoUrl != null)
                        (
                          label: 'Borrower original ID',
                          url: d.pickup!.borrowerIdPhotoUrl!,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final entry in d.pickup!.checklist.entries)
                    Row(
                      children: [
                        Icon(
                          entry.value
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          size: 18,
                          color: entry.value
                              ? BrandColors.success
                              : BrandColors.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            HandoverChecklist.items[entry.key] ?? entry.key,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 4),
                  const Text(
                    'Compare the face and ID photos with the ID the admin '
                    'verified. ${HonestyTexts.identityManual}',
                    style: TextStyle(color: BrandColors.textMuted),
                  ),
                ],
        ),
        _Section(
          title: 'Borrower receipt',
          children: [
            if (d.receipt == null)
              const Text('Not confirmed by the Borrower.')
            else ...[
              StatusChip(
                label: d.receipt!.conditionOk
                    ? 'Received in good condition'
                    : 'Concern at pickup',
                tone: d.receipt!.conditionOk
                    ? StatusTone.success
                    : StatusTone.warning,
              ),
              if (d.receipt!.note != null) ...[
                const SizedBox(height: 4),
                Text('"${d.receipt!.note}"'),
              ],
              Text(
                Formatters.dateTime(d.receipt!.confirmedAt.toLocal()),
                style: const TextStyle(color: BrandColors.textMuted),
              ),
            ],
          ],
        ),
        _Section(
          title: 'Return evidence (Renter)',
          children: d.returned == null
              ? const [Text('No return recorded yet.')]
              : [
                  Text(
                    'Recorded ${Formatters.dateTime(d.returned!.recordedAt.toLocal())}',
                  ),
                  const SizedBox(height: 4),
                  StatusChip(
                    label: d.returned!.noIssues == true
                        ? 'Renter: no issues'
                        : 'Renter reported an issue',
                    tone: d.returned!.noIssues == true
                        ? StatusTone.success
                        : StatusTone.danger,
                  ),
                  if (d.returned!.note != null) ...[
                    const SizedBox(height: 4),
                    Text('"${d.returned!.note}"'),
                  ],
                  const SizedBox(height: 8),
                  EvidenceStrip(
                    photos: [
                      for (final (i, url) in d.returned!.itemPhotoUrls.indexed)
                        (label: 'Return ${i + 1}', url: url),
                    ],
                  ),
                ],
        ),
        if (d.damage.isNotEmpty)
          _Section(
            title: 'Damage claims',
            children: [
              for (final claim in d.damage) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Claimed ${Formatters.npr(claim.claimedAmount)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    StatusChip(
                      label: claim.status,
                      tone: claim.status == 'resolved'
                          ? StatusTone.success
                          : StatusTone.danger,
                    ),
                  ],
                ),
                Text(claim.description),
                if (claim.claimedAmount > b.deposit)
                  Text(
                    'The claim is above the deposit by '
                    '${Formatters.npr(claim.claimedAmount - b.deposit)}. '
                    '${HonestyTexts.claimsRecorded}',
                    style: const TextStyle(color: BrandColors.warning),
                  ),
                const SizedBox(height: 8),
                EvidenceStrip(
                  photos: [
                    for (final (i, url) in claim.photoUrls.indexed)
                      (label: 'Damage ${i + 1}', url: url),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        if (d.record != null) _RecordSection(record: d.record!),
        if (d.ledger.isNotEmpty)
          _Section(
            title: 'Ledger',
            children: [
              for (final row in d.ledger)
                _kv(
                  ledgerTypeLabel(row.kind),
                  '${Formatters.npr(row.amount)}  ${ledgerStatusLabel(row.status)}'
                  '${row.reference == null ? '' : '  (${row.reference})'}',
                ),
              const SizedBox(height: 4),
              const Text(
                HonestyTexts.payoutsRecorded,
                style: TextStyle(color: BrandColors.textMuted),
              ),
            ],
          ),
        _DecisionSection(
          detail: d,
          busy: _busy,
          onSettle: _settle,
          onDecide: _decide,
        ),
      ],
    );
  }
}

Widget _kv(String key, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 220,
            child: Text(
              key,
              style: const TextStyle(color: BrandColors.textMuted),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _RecordSection extends StatelessWidget {
  const _RecordSection({required this.record});

  final CaseRecord record;

  @override
  Widget build(BuildContext context) {
    String when(DateTime t) => Formatters.dateTime(t.toLocal());
    return _Section(
      title: 'Case record (admins only)',
      children: [
        if (record.openedAt != null)
          _kv(
            'Dispute opened',
            '${when(record.openedAt!)}: ${record.openNote ?? ''}',
          ),
        if (record.escalatedAt != null)
          _kv(
            'Escalated',
            '${when(record.escalatedAt!)}: ${record.escalationNote ?? ''}',
          ),
        if (record.resolvedAt != null) ...[
          _kv(
            'Decision',
            '${decisionLabel(record.decision)}, ${when(record.resolvedAt!)}',
          ),
          _kv('Deducted', Formatters.npr(record.deductionAmount ?? 0)),
          if ((record.recoverableAmount ?? 0) > 0)
            _kv(
              'Claim to recover offline',
              Formatters.npr(record.recoverableAmount!),
            ),
          _kv('Note', record.resolutionNote ?? ''),
        ],
      ],
    );
  }
}

/// The decisions that fit the booking's state. The server checks each one again.
class _DecisionSection extends StatelessWidget {
  const _DecisionSection({
    required this.detail,
    required this.busy,
    required this.onSettle,
    required this.onDecide,
  });

  final AdminCaseDetail detail;
  final bool busy;
  final VoidCallback onSettle;
  final void Function(CaseDecision) onDecide;

  @override
  Widget build(BuildContext context) {
    final b = detail.booking;
    final flags = detail.summary.flags;
    final hasReturn = detail.returned != null;
    final escalated = detail.record?.escalatedAt != null;
    final canSettle = b.status == BookingStatus.returned && flags.isEmpty;
    final canOpen = b.status == BookingStatus.returned ||
        (b.status == BookingStatus.handedOver &&
            flags.contains(CaseFlag.overdue));
    final canClose = (b.status == BookingStatus.returned ||
            b.status == BookingStatus.disputed) &&
        (hasReturn || escalated);
    final period = detail.legalActionPeriodDays;
    final escalateFrom = period == null
        ? null
        : DateTime(b.endDate.year, b.endDate.month, b.endDate.day + 1 + period);
    final canEscalate = b.status == BookingStatus.disputed &&
        !escalated &&
        escalateFrom != null &&
        !DateTime.now().isBefore(escalateFrom);

    final buttons = <Widget>[
      if (canSettle)
        PrimaryButton(
          label: 'Settle (no issues)',
          icon: Icons.check_circle_outline,
          onPressed: busy ? null : onSettle,
        ),
      if (canOpen)
        SecondaryButton(
          label: 'Open dispute',
          icon: Icons.gavel_outlined,
          onPressed: busy ? null : () => onDecide(CaseDecision.openDispute),
        ),
      if (canClose) ...[
        SecondaryButton(
          label: 'Close: no deduction',
          onPressed: busy ? null : () => onDecide(CaseDecision.noDeduction),
        ),
        SecondaryButton(
          label: 'Close: deduct from deposit',
          onPressed: busy ? null : () => onDecide(CaseDecision.deduct),
        ),
      ],
      if (canEscalate)
        SecondaryButton(
          label: 'Escalate (legal process)',
          icon: Icons.policy_outlined,
          onPressed: busy ? null : () => onDecide(CaseDecision.escalate),
        ),
    ];

    final notes = <String>[
      if (b.status == BookingStatus.completed)
        '${decisionLabel(detail.record?.decision)}. Pay what is due in '
            'Settlement and ledger.',
      if (b.status == BookingStatus.disputed && !hasReturn && !escalated)
        'The item is not back. Close the case after the Renter records the '
            'return, or escalate after the legal action period.',
      if (b.status == BookingStatus.disputed && !escalated && period == null)
        'Set "legal action period" in Platform settings to allow escalation.',
      if (b.status == BookingStatus.disputed &&
          !escalated &&
          escalateFrom != null &&
          DateTime.now().isBefore(escalateFrom))
        'Escalation is possible from ${Formatters.date(escalateFrom)}.',
      if (b.status == BookingStatus.returned && flags.isNotEmpty)
        'This return has a flag, so it cannot be settled as a smooth return. '
            'Close it with or without a deduction.',
      if (buttons.isEmpty && b.status != BookingStatus.completed)
        'Nothing to decide right now.',
    ];

    return _Section(
      title: 'Decision',
      children: [
        for (final n in notes) ...[Text(n), const SizedBox(height: 4)],
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: buttons),
        ],
        const SizedBox(height: 8),
        const Text(
          HonestyTexts.legalOffline,
          style: TextStyle(color: BrandColors.textMuted),
        ),
      ],
    );
  }
}
