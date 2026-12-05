import '../handover_photos_repository.dart';

/// In-memory stand-in: tests and demos add sets with [add]. Fake data only.
class FakeHandoverPhotosRepository implements HandoverPhotosRepository {
  FakeHandoverPhotosRepository({this.latency = Duration.zero});

  final Duration latency;
  final Map<String, List<HandoverPhotoSet>> _sets = {};

  void add(String bookingId, HandoverPhotoSet set) =>
      (_sets[bookingId] ??= []).add(set);

  @override
  Future<List<HandoverPhotoSet>> photos(String bookingId) async {
    await Future<void>.delayed(latency);
    return List.unmodifiable(_sets[bookingId] ?? const []);
  }
}
