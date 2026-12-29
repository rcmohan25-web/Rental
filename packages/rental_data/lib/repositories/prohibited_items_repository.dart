import 'package:equatable/equatable.dart';

/// One group of things that cannot be listed, for example weapons.
class ProhibitedItem extends Equatable {
  const ProhibitedItem({
    required this.name,
    required this.words,
    this.id,
    this.examples = '',
    this.allowed = const [],
    this.active = true,
  });

  factory ProhibitedItem.fromJson(Map<String, dynamic> json) => ProhibitedItem(
        id: json['id'] as String?,
        name: json['name'] as String,
        examples: (json['examples'] as String?) ?? '',
        words: List<String>.from(json['words'] as List),
        allowed: List<String>.from(json['allowed'] as List? ?? const []),
        active: (json['active'] as bool?) ?? true,
      );

  /// Null for a group that is not saved yet.
  final String? id;
  final String name;

  /// Shown to the Renter.
  final String examples;

  /// Whole words or phrases that stop a title.
  final List<String> words;

  /// Phrases that are fine although they contain one of [words], such as
  /// "toy pistol".
  final List<String> allowed;
  final bool active;

  ProhibitedItem copyWith({
    String? id,
    List<String>? words,
    List<String>? allowed,
    bool? active,
  }) =>
      ProhibitedItem(
        id: id ?? this.id,
        name: name,
        examples: examples,
        words: words ?? this.words,
        allowed: allowed ?? this.allowed,
        active: active ?? this.active,
      );

  @override
  List<Object?> get props => [id, name, examples, words, allowed, active];
}

/// A word of a title that the list stops.
typedef ProhibitedMatch = ({ProhibitedItem item, String word});

/// The list as the server sends it.
class ProhibitedItems extends Equatable {
  const ProhibitedItems({
    this.approved = false,
    this.items = const [],
    this.listings = const [],
  });

  factory ProhibitedItems.fromJson(Map<String, dynamic> json) =>
      ProhibitedItems(
        approved: (json['approved'] as bool?) ?? false,
        items: [
          for (final row in json['items'] as List)
            ProhibitedItem.fromJson(Map<String, dynamic>.from(row as Map)),
        ],
        listings: [
          for (final row in json['listings'] as List? ?? const [])
            (
              title: (row as Map)['title'] as String,
              group: row['group'] as String,
            ),
        ],
      );

  /// False until Sapati approved the list after a legal check.
  final bool approved;
  final List<ProhibitedItem> items;

  /// Admin only: published listings the list would stop today.
  final List<({String title, String group})> listings;

  /// The first group that stops [title], or null. The database applies the same
  /// rule (`rental_private.prohibited_match`) and has the last word.
  ProhibitedMatch? match(String title) {
    for (final item in items) {
      if (!item.active) continue;
      var text = ' ${plainWords(title)} ';
      for (final phrase in item.allowed) {
        text = text.replaceAll(' $phrase ', ' | ');
      }
      for (final word in item.words) {
        if (text.contains(' $word ')) return (item: item, word: word);
      }
    }
    return null;
  }

  /// Lower case; punctuation and spaces become one space.
  static String plainWords(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[\s!-/:-@\[-`{-~]+'), ' ').trim();

  @override
  List<Object?> get props => [approved, items, listings];
}

/// What cannot be listed (RPCs `get_prohibited_items`,
/// `admin_list_prohibited_items`, `admin_save_prohibited_item`). Publishing a
/// listing against it fails with PROHIBITED_ITEM.
abstract class ProhibitedItemsRepository {
  /// The groups that are switched on.
  Future<ProhibitedItems> list();

  /// Every group, and the published listings that match. Admin only.
  Future<ProhibitedItems> adminList();

  /// Adds a group (no id) or changes one. Takes the approval of the list back.
  /// INVALID_VALUE for a used name or no words.
  Future<ProhibitedItem> save(ProhibitedItem item);
}
