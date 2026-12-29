import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';

void main() {
  test('handover photos: empty before the handover, then the recorded sets',
      () async {
    final repo = FakeHandoverPhotosRepository();
    expect(await repo.photos('b1'), isEmpty);
    repo.add(
      'b1',
      HandoverPhotoSet(
        stage: 'pickup',
        recordedAt: DateTime.utc(2026, 12, 10, 9),
        urls: const ['https://example.test/a.jpg'],
      ),
    );
    final sets = await repo.photos('b1');
    expect(sets.single.isPickup, isTrue);
    expect(sets.single.urls, hasLength(1));
    expect(await repo.photos('other'), isEmpty);
  });

  test('the backend gives the fake when offline', () {
    expect(RentalBackend.isLive, isFalse);
    expect(RentalBackend.handoverPhotos(), isA<FakeHandoverPhotosRepository>());
  });
}
