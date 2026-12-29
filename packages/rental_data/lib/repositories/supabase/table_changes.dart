import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

int _channels = 0;

/// Fires whenever a row of [table] with [column] = [value] may have changed: read the data again.
///
/// It also fires when the connection becomes live, and after every reconnect. `SupabaseClient.stream`
/// does not do that the first time, so a change between the first read and that moment was lost. The
/// server starts to send changes a little after it confirms the subscription, and says so in a system
/// event; that is why both fire.
Stream<void> tableChanges(
  SupabaseClient client, {
  required String table,
  required String column,
  required String value,
}) {
  late final StreamController<void> controller;
  RealtimeChannel? channel;

  void fire() {
    if (!controller.isClosed) controller.add(null);
  }

  controller = StreamController<void>(
    onListen: () {
      // Two channels with one name would close each other.
      channel = client
          .channel('changes:$table:$value:${_channels++}')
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
      }).subscribe((status, [error]) {
        switch (status) {
          case RealtimeSubscribeStatus.subscribed:
            fire();
          case RealtimeSubscribeStatus.closed:
            unawaited(controller.close());
          case RealtimeSubscribeStatus.timedOut:
          case RealtimeSubscribeStatus.channelError:
            if (!controller.isClosed) {
              controller.addError(RealtimeSubscribeException(status, error));
            }
        }
      });
    },
    onCancel: () async {
      final open = channel;
      if (open != null) await client.removeChannel(open);
    },
  );
  return controller.stream;
}
