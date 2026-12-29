import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:rental_core/rental_core.dart';

import '../models/role_words.dart';
import '../repositories/agreement_repository.dart';

/// The rental agreement PDF, drawn the same way by the mobile app (Renter and Owner) and the admin
/// panel (print). Two parties' names, the booking and money details, the accepted terms, signature lines for both
/// parties and the fingerprint on every page. Built-in PDF fonts cover Latin-1 only: see [agreementPdfSafe].

/// Maps typographic quotes, dashes and the rupee sign to plain characters; anything else outside Latin-1 becomes '?'.
String agreementPdfSafe(String text) {
  const map = {
    '‘': "'",
    '’': "'",
    '“': '"',
    '”': '"',
    '–': '-',
    '—': '-',
    '−': '-',
    '…': '...',
    '•': '-',
    ' ': ' ',
    '₹': 'Rs',
  };
  final out = StringBuffer();
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    final mapped = map[ch];
    if (mapped != null) {
      out.write(mapped);
    } else if (rune == 0x0A || (rune >= 0x20 && rune <= 0xFF)) {
      out.write(ch);
    } else {
      out.write('?');
    }
  }
  return out.toString();
}

/// For the share sheet, for example "rental-agreement-RA-1A2B3C4D5E.pdf".
String agreementPdfFileName(RentalAgreement a) =>
    'rental-agreement-${a.agreementNumber}.pdf';

Future<Uint8List> buildAgreementPdf(RentalAgreement a) {
  final navy = PdfColor.fromInt(0xFF0F1B3D);
  final pink = PdfColor.fromInt(0xFFFF3D8B);
  final muted = PdfColor.fromInt(0xFF5B6478);
  final line = PdfColor.fromInt(0xFFE1E4EE);
  String s(String t) => agreementPdfSafe(t);

  final doc = pw.Document(
    title: s('${AppConstants.appName} rental agreement ${a.agreementNumber}'),
    author: AppConstants.companyName,
    creator: '${AppConstants.appName} app',
  );

  pw.Widget heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(
          s(text),
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
      );

  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 150,
              child: pw.Text(s(label), style: pw.TextStyle(color: muted)),
            ),
            pw.Expanded(
              child: pw.Text(
                s(value),
                style:
                    bold ? pw.TextStyle(fontWeight: pw.FontWeight.bold) : null,
              ),
            ),
          ],
        ),
      );

  pw.Widget party(String role, AgreementParty p) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: line),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                s(role),
                style:
                    pw.TextStyle(color: pink, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                s(p.printedName),
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              if (p.legalName == null)
                pw.Text(
                  s('Name as given in the app (legal name not recorded yet)'),
                  style: pw.TextStyle(fontSize: 8, color: muted),
                )
              else
                pw.Text(
                  s('Name on the ID checked by Sapati'),
                  style: pw.TextStyle(fontSize: 8, color: muted),
                ),
              pw.SizedBox(height: 2),
              pw.Text(s('Mobile: ${p.phone ?? '-'}')),
              pw.Text(
                s(p.idVerified ? 'ID checked by Sapati' : 'ID not checked'),
              ),
            ],
          ),
        ),
      );

  pw.Widget signature(String role, AgreementParty p) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(height: 36),
            pw.Container(height: 1, color: navy),
            pw.SizedBox(height: 4),
            pw.Text(
              s('$role: ${p.printedName}'),
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              s('Signature                      Date'),
              style: pw.TextStyle(fontSize: 9, color: muted),
            ),
          ],
        ),
      );

  final lateX100 = a.lateFeeMultiplierX100;
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            s('${a.agreementNumber}  Fingerprint ${a.groupedFingerprint}'),
            style: pw.TextStyle(fontSize: 7, color: muted),
          ),
          pw.Text(
            s('Page ${context.pageNumber} of ${context.pagesCount}'),
            style: pw.TextStyle(fontSize: 8, color: muted),
          ),
        ],
      ),
      build: (context) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: navy,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      s('Rental agreement'),
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      s(
                        '${AppConstants.appName} by '
                        '${AppConstants.companyName}',
                      ),
                      style: const pw.TextStyle(color: PdfColors.white),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    s(a.agreementNumber),
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    s('Issued ${Formatters.date(a.issuedAt.toLocal())}'),
                    style: const pw.TextStyle(color: PdfColors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
        heading('The parties'),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            party('Owner (lends the item)', a.owner),
            pw.SizedBox(width: 12),
            party('Renter (takes the item)', a.renter),
          ],
        ),
        heading('The rental'),
        row('Item', a.itemTitle),
        if (a.declaredValue != null)
          row('Declared value', Formatters.npr(a.declaredValue!)),
        row(
          'Dates',
          '${Formatters.dateRange(a.startDate, a.endDate)} '
              '(${a.rentalDays} ${a.rentalDays == 1 ? 'day' : 'days'}, end date included)',
        ),
        row(
          'Delivery',
          a.deliveryAddress == null
              ? 'Delivered and collected by the Owner'
              : 'The Owner delivers to and collects from: '
                  '${a.deliveryAddress}',
        ),
        row('Booking id', a.bookingId),
        heading('Money (whole NPR, fixed when the booking was requested)'),
        row('Daily rate', Formatters.npr(a.dailyRate)),
        row('Rent', Formatters.npr(a.rentalFee)),
        row('Refundable deposit', Formatters.npr(a.deposit)),
        row(
          'Delivery fee',
          '${Formatters.npr(a.deliveryFee)} (all to the Owner)',
        ),
        row('Renter paid', Formatters.npr(a.renterTotal), bold: true),
        row('Sapati commission', Formatters.npr(a.commission)),
        row('Owner receives', Formatters.npr(a.ownerEarning), bold: true),
        if (lateX100 != null)
          row(
            'Late return',
            '${(lateX100 / 100).toStringAsFixed(lateX100 % 100 == 0 ? 0 : 1)}x the '
                'daily rate per late day, never more than the deposit',
          ),
        heading('Terms accepted in the app'),
        if (a.terms.isEmpty)
          row('Terms', 'No acceptance recorded')
        else
          for (final t in a.terms)
            row(
              t.role == 'renter' ? 'Owner' : 'Renter',
              '${termsTitleFromDb(t.title)}, version ${t.version}, accepted '
              '${Formatters.dateTime(t.acceptedAt.toLocal())}',
            ),
        heading('Notes'),
        for (final n in a.notes)
          pw.Bullet(text: s(n), style: const pw.TextStyle(fontSize: 9)),
        heading('Signatures'),
        pw.Text(
          s(
            'By signing, both parties confirm the details above. The terms '
            'accepted in the app apply whether or not this page is signed.',
          ),
          style: pw.TextStyle(fontSize: 9, color: muted),
        ),
        pw.Row(
          children: [
            signature('Owner', a.owner),
            pw.SizedBox(width: 32),
            signature('Renter', a.renter),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Text(
          s(
            'Check this copy: in the app open the booking, then Agreement, '
            'then "Check a printed copy", and type the fingerprint below.',
          ),
          style: pw.TextStyle(fontSize: 8, color: muted),
        ),
        pw.Text(
          s(a.groupedFingerprint),
          style: pw.TextStyle(fontSize: 9, font: pw.Font.courier()),
        ),
      ],
    ),
  );
  return doc.save();
}
