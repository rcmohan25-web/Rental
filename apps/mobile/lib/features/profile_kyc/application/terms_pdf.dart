import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The built-in PDF fonts cover Latin-1 only. Typographic quotes, dashes and other symbols are mapped
/// to plain characters, anything else outside Latin-1 becomes '?', so a PDF never shows empty boxes.
String pdfSafe(String text) {
  const map = {
    '\u2018': "'",
    '\u2019': "'",
    '\u201A': "'",
    '\u201B': "'",
    '\u201C': '"',
    '\u201D': '"',
    '\u201E': '"',
    '\u2013': '-',
    '\u2014': '-',
    '\u2212': '-',
    '\u2026': '...',
    '\u2022': '-',
    '\u00A0': ' ',
    '\u20B9': 'Rs',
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

/// File name for the share sheet, for example "rental-terms-renter-2026-12-04.pdf".
String termsPdfFileName(AcceptedTerms a) {
  final d = a.acceptedAt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final audience = a.terms.audience?.label.toLowerCase() ?? 'terms';
  return 'rental-terms-$audience-${d.year}-${two(d.month)}-${two(d.day)}.pdf';
}

/// One accepted terms version as a PDF: what was accepted, by which side, when and from which app
/// version, followed by the full text. The honesty notes are always on the first page.
Future<Uint8List> buildTermsPdf(AcceptedTerms a) {
  final audience =
      (a.terms.audience ?? TermsAudience.general).label.toLowerCase();
  final doc = pw.Document(
    title:
        pdfSafe('${AppConstants.appName} $audience terms v${a.terms.version}'),
    author: AppConstants.companyName,
    creator: '${AppConstants.appName} app',
  );
  final muted = PdfColor.fromInt(0xFF5B6478);
  final navy = PdfColor.fromInt(0xFF0F1B3D);
  pw.Widget row(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 120,
              child: pw.Text(pdfSafe(label), style: pw.TextStyle(color: muted)),
            ),
            pw.Expanded(child: pw.Text(pdfSafe(value))),
          ],
        ),
      );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          pdfSafe(
            '${AppConstants.appName} by ${AppConstants.companyName} - '
            'page ${context.pageNumber} of ${context.pagesCount}',
          ),
          style: pw.TextStyle(fontSize: 8, color: muted),
        ),
      ),
      build: (context) => [
        pw.Text(
          pdfSafe('${AppConstants.appName}: accepted $audience terms'),
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
        pw.SizedBox(height: 12),
        row(
          'Booking',
          '${a.itemTitle}, ${Formatters.dateRange(a.startDate, a.endDate)}',
        ),
        row('Accepted as', a.asOwner ? 'Owner' : 'Renter'),
        row(
          'Accepted at',
          '${Formatters.dateTime(a.acceptedAt.toLocal())} (device time)',
        ),
        row(
          'Terms version',
          '${termsTitleFromDb(a.terms.title)}, version ${a.terms.version}',
        ),
        row('App version', a.appVersion.isEmpty ? '-' : a.appVersion),
        row('Booking id', a.bookingId),
        if (a.archived)
          row(
            'Note',
            'A newer version exists. This booking stays under the version above.',
          ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: muted, width: 0.5),
          ),
          child: pw.Text(
            pdfSafe(
              '${HonestyTexts.termsTemplate} ${HonestyTexts.tickIsAcceptance}',
            ),
            style: pw.TextStyle(fontSize: 9, color: muted),
          ),
        ),
        pw.SizedBox(height: 16),
        for (final paragraph in a.terms.body.split(RegExp(r'\n\s*\n')))
          if (paragraph.trim().isNotEmpty)
            pw.Paragraph(text: pdfSafe(paragraph.trim())),
      ],
    ),
  );
  return doc.save();
}
