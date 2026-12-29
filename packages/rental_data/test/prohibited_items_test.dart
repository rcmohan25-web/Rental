import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException, SettingKeys;
import 'package:rental_data/rental_data.dart';

Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

ListingInput _listing(String title, {bool publish = true}) => ListingInput(
      title: title,
      description: '',
      category: 'Tools',
      condition: 'Good',
      declaredValue: 15000,
      dailyPrice: 500,
      pickupArea: 'Kupondole, Lalitpur',
      exactAddress: '',
      photos: const [ListingPhoto.stored(path: 'u/p.jpg', url: 'x')],
      publish: publish,
    );

void main() {
  test('titles match like in the database', () {
    // The same cases as supabase/tests/prohibited_items.test.sql.
    final list = FakeProhibitedItemsRepository().current;
    String? group(String title) => list.match(title)?.item.name;
    expect(group('Air-Gun, barely used'), 'Weapons and ammunition');
    expect(group('Toyota CAR'), 'Vehicles');
    expect(group('Card table'), isNull);
    expect(group('Motorcycle helmet, size L'), isNull);
    expect(group('Motorcycle with motorcycle helmet'), 'Vehicles');
    expect(group('DJI Mini 3 Drone'), isNull, reason: 'switched off');
    expect(group(''), isNull);
    expect(list.match('Old PISTOL')?.word, 'pistol');
  });

  test('reads the JSON of the server', () {
    final list = ProhibitedItems.fromJson(const {
      'approved': true,
      'items': [
        {
          'id': 'a',
          'name': 'Vehicles',
          'examples': 'Cars',
          'words': ['car'],
          'allowed': <String>[],
          'active': false,
        },
      ],
      'listings': [
        {'id': 'i', 'title': 'My car', 'group': 'Vehicles'},
      ],
    });
    expect(list.approved, isTrue);
    expect(list.match('My car'), isNull, reason: 'the group is off');
    expect(list.listings.single.title, 'My car');
  });

  test('publishing is refused, a draft is not', () async {
    final repo =
        FakeListingRepository(prohibited: FakeProhibitedItemsRepository());
    await expectLater(
      repo.createListing(_listing('Hunting rifle')),
      _code('PROHIBITED_ITEM'),
    );
    final draft =
        await repo.createListing(_listing('Hunting rifle', publish: false));
    await expectLater(
      repo.setStatus(draft.id, ItemStatus.active),
      _code('PROHIBITED_ITEM'),
    );
    await repo.updateListing(draft.id, _listing('Hunting tent'));
    await expectLater(
      repo.updateListing(draft.id, _listing('Rifle')),
      _code('PROHIBITED_ITEM'),
    );
  });

  test('a change cleans the words and takes the approval back', () async {
    final settings = FakeAdminSettingsRepository();
    await settings.update(SettingKeys.prohibitedItemsApproved, true);
    final repo = FakeProhibitedItemsRepository(settings: settings);
    expect((await repo.list()).approved, isTrue);
    final saved = await repo.save(
      const ProhibitedItem(name: ' Tents ', words: ['Camping-Tent ', 'TENT']),
    );
    expect(saved.words, ['camping tent', 'tent']);
    expect((await repo.adminList()).approved, isFalse);
    await expectLater(
      repo.save(const ProhibitedItem(name: 'tents', words: ['x1'])),
      _code('INVALID_VALUE'),
    );
  });
}
