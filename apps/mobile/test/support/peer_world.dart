import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/app.dart';
import 'package:rental/features/auth/application/auth_providers.dart';
import 'package:rental/features/explore/application/catalog_providers.dart';
import 'package:rental/features/messages/application/messages_providers.dart';
import 'package:rental/features/notifications/application/notification_providers.dart';
import 'package:rental/features/profile_kyc/application/profile_providers.dart';
import 'package:rental/router/mobile_router.dart';
import 'package:rental/shared/marketplace_mode.dart';
import 'package:rental_core/rental_core.dart'
    show AppException, retryLostConnection;
import 'package:rental_data/rental_data.dart';

/// Short frames: the fakes answer through timers and streams.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The whole app, signed in, on in-memory data of one marketplace.
class PeerWorld {
  PeerWorld({
    this.me = FakeData.renterId,
    MarketplaceMode mode = MarketplaceMode.peerToPeer,
    ConversationRepository? conversations,
    this.auth,
    this.more = const [],
    this.size = const Size(800, 2400),
  }) {
    this.mode = mode;
    talks = conversations ?? this.conversations;
  }

  final String me;

  /// Other repositories than the usual in-memory ones.
  final List<Override> more;
  final Size size;

  /// Who is signed in; [me] when left out.
  final AuthRepository? auth;
  final store = FakeBookingStore();
  final terms = FakeAdminTermsRepository();
  final items = FakeItemRepository(
    items: [for (final i in FakeData.items) noPhotos(i)],
  );
  late final marketplace = _Marketplace(store);
  late final conversations = FakeConversationRepository(
    items: items,
    store: store,
    terms: terms,
    me: me,
  );
  late final ConversationRepository talks;
  late GoRouter _router;
  bool _running = false;

  set mode(MarketplaceMode mode) => store.marketplace =
      MarketplaceConfig(mode: mode, version: store.marketplace.version + 1);

  GoRouter get router => _router;

  String get location =>
      _router.routerDelegate.currentConfiguration.last.matchedLocation;

  Widget app() => ProviderScope(
        key: ValueKey(this),
        retry: retryLostConnection,
        overrides: [
          authRepositoryProvider.overrideWithValue(auth ?? _SignedIn(me)),
          profileRepositoryProvider.overrideWithValue(_Profiles(me)),
          itemRepositoryProvider.overrideWithValue(items),
          settingsRepositoryProvider
              .overrideWithValue(FakeSettingsRepository()),
          bookingRepositoryProvider.overrideWithValue(
            FakeBookingRepository(
              items: items,
              settings: FakeSettingsRepository(),
              store: store,
            ),
          ),
          marketplaceRepositoryProvider.overrideWithValue(marketplace),
          conversationRepositoryProvider.overrideWithValue(talks),
          notificationRepositoryProvider
              .overrideWithValue(FakeNotificationRepository(store: store)),
          ...more,
        ],
        child: const RentalApp(),
      );

  Future<void> start(WidgetTester tester) async {
    if (_running) return;
    _running = true;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await attach(tester);
    await settle(tester);
  }

  /// After a test pumped [app] itself.
  Future<void> attach(WidgetTester tester) async {
    _running = true;
    _router = container(tester).read(mobileRouterProvider);
  }

  /// Starts the app when needed and opens [path] on top of Explore.
  Future<void> open(WidgetTester tester, String path) async {
    await start(tester);
    _router.go('/explore');
    await settle(tester);
    if (path == '/explore') return;
    unawaited(_router.push(path));
    await settle(tester);
  }

  /// [path] as the only screen, like a link that starts the app.
  Future<void> openFirst(WidgetTester tester, String path) async {
    await start(tester);
    _router.go(path);
    await settle(tester);
  }

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(RentalApp)));

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<int> count(WidgetTester tester) async =>
      (await tester.runAsync(conversations.list))!.length;

  /// The fake Renter accepts the terms by writing about another listing.
  Future<void> accept(WidgetTester tester) => write(
        tester,
        'Hello',
        itemId: 'item-3',
      );

  /// The fake Renter writes, whoever is signed in.
  Future<void> write(
    WidgetTester tester,
    String body, {
    String itemId = 'item-1',
  }) async {
    conversations.me = FakeData.renterId;
    await tester.runAsync(() async {
      final t = await conversations.peerTerms();
      await conversations.start(
        itemId: itemId,
        body: body,
        termsId: t.id,
        appVersion: '1.1.0',
      );
    });
    conversations.me = me;
  }
}

class _Marketplace extends FakeMarketplaceRepository {
  _Marketplace(FakeBookingStore store) : super(store: store);

  Duration wait = Duration.zero;
  bool broken = false;

  @override
  Future<MarketplaceConfig> config() async {
    await Future<void>.delayed(wait);
    if (broken) throw const AppException('offline', code: 'NETWORK');
    return super.config();
  }
}

class _SignedIn extends Fake implements AuthRepository {
  _SignedIn(this.currentUserId);

  @override
  final String currentUserId;

  @override
  String get currentEmail => 'test@example.test';

  @override
  Stream<String?> watchUserId() => const Stream.empty();
}

class _Profiles extends Fake implements ProfileRepository {
  _Profiles(this.id);

  final String id;

  @override
  Future<Profile> getMyProfile() async => Profile(
        id: id,
        firstName: 'Test',
        fullName: 'Test Person',
        phone: '9812345678',
        kycStatus: KycStatus.verified,
        createdAt: DateTime.utc(2026),
      );
}

Item noPhotos(Item item) => Item(
      id: item.id,
      ownerId: item.ownerId,
      ownerFirstName: item.ownerFirstName,
      category: item.category,
      title: item.title,
      description: item.description,
      condition: item.condition,
      declaredValue: item.declaredValue,
      dailyPrice: item.dailyPrice,
      pickupArea: item.pickupArea,
      photoUrls: const [],
      status: ItemStatus.active,
      createdAt: item.createdAt,
    );
