import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

int _channels = 0;

/// Fires whenever a row of [table] with [column] = [value] may have changed: read the data again.
///
/// It also fires when the connection becomes live, and after every reconnect. `SupabaseClient.stream`
/// does not do that the first time, so a change between the first read and that moment was lost. The
/// server starts to send changes a little after it confirms the subscription, and says so in a system
/// event; that is why both fire.
///
/// A lost or refused connection is not an error here: what was read stays on the screen. Until the connection is
/// back this fires every [retryEvery] and asks for a new channel, because the client does not repeat a join that
/// the server refused. (The free plan of Supabase refuses the 201st phone.)
Stream<void> tableChanges(
  SupabaseClient client, {
  required String table,
  required String column,
  required String value,
  Duration retryEvery = const Duration(seconds: 30),
}) {
  late final StreamController<void> controller;
  RealtimeChannel? current;
  Timer? retry;

  void fire() {
    if (!controller.isClosed) controller.add(null);
  }

  Future<void> leave() async {
    final channel = current;
    current = null;
    if (channel != null) await client.removeChannel(channel);
  }

  void join() {
    // Two channels with one name would close each other.
    final channel = client.channel('changes:$table:$value:${_channels++}');
    current = channel;
    channel
        .onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: column,
        value: value,
      ),
      callback: (_) => fire(),
    )
        .onSystemEvents((payload) {
      if (payload is Map && payload['status'] == 'ok') fire();
    }).subscribe((status, [_]) {
      // A channel that was replaced has nothing more to say.
      if (!identical(channel, current) || controller.isClosed) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        retry?.cancel();
        retry = null;
        fire();
        return;
      }
      retry ??= Timer.periodic(retryEvery, (_) {
        fire();
        unawaited(leave());
        join();
      });
    });
  }

  controller = StreamController<void>(
    onListen: join,
    onCancel: () async {
      retry?.cancel();
      await leave();
    },
  );
  return controller.stream;
}
