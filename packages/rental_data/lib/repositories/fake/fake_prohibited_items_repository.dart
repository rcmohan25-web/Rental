import 'package:rental_core/rental_core.dart' show AppException, SettingKeys;

import '../prohibited_items_repository.dart';
import 'fake_admin_settings_repository.dart';

/// In-memory list with a few of the groups of the migration
/// 20270108010000_prohibited_items.sql.
class FakeProhibitedItemsRepository implements ProhibitedItemsRepository {
  FakeProhibitedItemsRepository({
    FakeAdminSettingsRepository? settings,
    this.latency = Duration.zero,
  }) : settings = settings ?? FakeAdminSettingsRepository();

  /// Holds the approval, as on the server.
  final FakeAdminSettingsRepository settings;
  final Duration latency;

  final List<ProhibitedItem> _items = [
    const ProhibitedItem(
      id: 'drones',
      name: 'Drones',
      examples: 'Drones of every size',
      words: ['drone', 'drones', 'quadcopter'],
      allowed: ['drone bag'],
      active: false,
    ),
    const ProhibitedItem(
      id: 'vehicles',
      name: 'Vehicles',
      examples: 'Cars, motorbikes, scooters and other motor vehicles',
      words: ['car', 'cars', 'motorbike', 'motorcycle', 'scooter'],
      allowed: ['car seat', 'motorcycle helmet'],
    ),
    const ProhibitedItem(
      id: 'weapons',
      name: 'Weapons and ammunition',
      examples: 'Guns, airguns, ammunition, swords and daggers',
      words: ['pistol', 'rifle', 'air gun', 'airgun', 'ammunition', 'sword'],
      allowed: ['toy pistol'],
    ),
  ];

  /// The current list, for the fake listings.
  ProhibitedItems get current => ProhibitedItems(
        approved: settings.values[SettingKeys.prohibitedItemsApproved] == true,
        items: List.unmodifiable(_items),
      );

  @override
  Future<ProhibitedItems> list() async {
    await Future<void>.delayed(latency);
    return ProhibitedItems(
      approved: current.approved,
      items: [
        for (final i in _items)
          if (i.active) i,
      ],
    );
  }

  @override
  Future<ProhibitedItems> adminList() async {
    await Future<void>.delayed(latency);
    return current;
  }

  @override
  Future<ProhibitedItem> save(ProhibitedItem item) async {
    await Future<void>.delayed(latency);
    List<String> clean(List<String> words) => {
          for (final w in words) ProhibitedItems.plainWords(w),
        }.where((w) => w.isNotEmpty).toList()
          ..sort();
    final words = clean(item.words);
    final name = item.name.trim();
    if (name.length < 2 ||
        words.isEmpty ||
        _items.any(
          (i) => i.id != item.id && i.name.toLowerCase() == name.toLowerCase(),
        )) {
      throw const AppException('Check the group.', code: 'INVALID_VALUE');
    }
    final saved = ProhibitedItem(
      id: item.id ?? 'group-${_items.length + 1}',
      name: name,
      examples: item.examples.trim(),
      words: words,
      allowed: clean(item.allowed),
      active: item.active,
    );
    if (item.id == null) {
      _items.add(saved);
    } else {
      final index = _items.indexWhere((i) => i.id == item.id);
      if (index == -1) {
        throw const AppException('Not found.', code: 'NOT_FOUND');
      }
      _items[index] = saved;
    }
    _items.sort((a, b) => a.name.compareTo(b.name));
    await settings.update(SettingKeys.prohibitedItemsApproved, false);
    return saved;
  }
}
