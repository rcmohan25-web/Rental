import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/repositories/supabase/table_changes.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A server that refuses or accepts live connections, as Supabase does when too many phones are connected.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  final sockets = <WebSocket>[];
  var refuse = true;
  var joins = 0;

  setUp(() async {
    refuse = true;
    joins = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.listen((data) {
        final raw = jsonDecode(data as String);
        // Protocol 1 sends an object, protocol 2 a list.
        final (joinRef, ref, topic, event) = raw is List
            ? (raw[0], raw[1], raw[2], raw[3])
            : (raw['join_ref'], raw['ref'], raw['topic'], raw['event']);
        if (event != 'phx_join') return;
        joins++;
        final payload = {
          'status': refuse ? 'error' : 'ok',
          'response': refuse
              ? {'reason': 'ConnectionRateLimitReached'}
              : {
                  'postgres_changes': [
                    {
                      'id': 1,
                      'event': '*',
                      'schema': 'public',
                      'table': 'bookings',
                      'filter': 'id=eq.1',
                    },
                  ],
                },
        };
        socket.add(
          jsonEncode(
            raw is List
                ? [joinRef, ref, topic, 'phx_reply', payload]
                : {
                    'topic': topic,
                    'event': 'phx_reply',
                    'payload': payload,
                    'ref': ref,
                    'join_ref': joinRef,
                  },
          ),
        );
      });
    });
    client = SupabaseClient('http://127.0.0.1:${server.port}', 'key');
  });

  tearDown(() async {
    await client.dispose();
    for (final s in sockets) {
      await s.close();
    }
    await server.close(force: true);
  });

  test('refused: no error, reads now and then, and live again later', () async {
    final events = <String>[];
    final subscription = tableChanges(
      client,
      table: 'bookings',
      column: 'id',
      value: '1',
      retryEvery: const Duration(milliseconds: 100),
    ).listen(
      (_) => events.add('read'),
      onError: (Object e) => events.add('error $e'),
      onDone: () => events.add('done'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(joins, greaterThan(0));
    expect(events.toSet(), {'read'});
    expect(events.length, greaterThan(2));

    // There is room again: it joins, and nothing is read every now and then any more.
    refuse = false;
    final before = joins;
    for (var i = 0; i < 150 && joins == before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(joins, greaterThan(before));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final settled = events.length;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(events.length, settled);
    expect(events.toSet(), {'read'});
    await subscription.cancel();
  });
}
