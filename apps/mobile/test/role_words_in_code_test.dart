import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phase 2 fixed the words: the Owner lends, the Renter takes. "Borrower" and "Lender" may come back
/// only as stored database names, which are lower case (ADR-007).
void main() {
  test('no text or name in the Dart code says Borrower or Lender', () {
    final hits = <String>[];
    for (final dir in ['lib', '../admin_web/lib', '../../packages']) {
      for (final file in Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.contains('/test/'))) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (!RegExp('Borrower|Lender').hasMatch(line)) continue;
          // The one place that reads the database's fallback name.
          if (file.path.endsWith('review_repository.dart') &&
              line.contains('Borrower')) {
            continue;
          }
          hits.add('${file.path}:${i + 1} ${line.trim()}');
        }
      }
    }
    expect(hits, isEmpty);
  });
}
