import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/realtime/realtime_client.dart';
import 'package:lamsa_app/core/realtime/realtime_events.dart';

import 'realtime_fakes.dart';

const _changed = {
  'order_id': 7,
  'from_status': 'pending',
  'to_status': 'preparing',
  'status_label': 'قيد التجهيز',
  'changed_at': '2026-12-04T10:00:00Z',
  'cancelled_by': null,
};

void main() {
  late RealtimeRig rig;
  late RealtimeClient client;
  late List<RealtimeEvent> events;

  setUp(() {
    rig = RealtimeRig();
    client = rig.client();
    events = [];
    client.events.listen(events.add);
  });

  tearDown(() => client.dispose());

  // Pending retry timers must be gone before the test body ends.
  void rtTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (t) async {
        await body(t);
        client.dispose();
        await t.pump();
      });

  /// Lets queued microtasks (ticket, socket open, frames) run.
  Future<void> settle(WidgetTester t, [Duration d = Duration.zero]) async {
    await t.pump(d);
    await t.pump();
  }

  group('backoff', () {
    test('doubles from 1s and is capped at 30s (no jitter at 0.5)', () {
      expect(
        [for (var i = 0; i < 8; i++) client.backoff(i).inMilliseconds],
        [1000, 2000, 4000, 8000, 16000, 30000, 30000, 30000],
      );
    });

    test('jitter stays within +-25% and never above the cap', () {
      final low = rig.client(random: ConstRandom(0));
      final high = rig.client(random: ConstRandom(0.9999));
      expect(low.backoff(0).inMilliseconds, 750);
      expect(low.backoff(2).inMilliseconds, 3000);
      expect(high.backoff(0).inMilliseconds, inInclusiveRange(1240, 1250));
      expect(high.backoff(9).inMilliseconds, 30000);
      expect(low.backoff(9).inMilliseconds, 22500);
      low.dispose();
      high.dispose();
    });

    rtTest('retries after 1s, 2s, 4s with a fresh ticket each time', (t) async {
      rig.autoOpen = false;
      client.start();
      await settle(t);
      expect(rig.channels, hasLength(1));
      rig.last.failToConnect();
      await settle(t);
      await settle(t, const Duration(milliseconds: 999));
      expect(rig.channels, hasLength(1));
      await settle(t, const Duration(milliseconds: 2));
      expect(rig.channels, hasLength(2));
      rig.last.failToConnect();
      await settle(t, const Duration(milliseconds: 1999));
      expect(rig.channels, hasLength(2));
      await settle(t, const Duration(milliseconds: 2));
      expect(rig.channels, hasLength(3));
      rig.last.failToConnect();
      await settle(t, const Duration(seconds: 4, milliseconds: 5));
      expect(rig.channels, hasLength(4));
      expect(
        [for (final c in rig.channels) c.uri.queryParameters['ticket']],
        ['T1', 'T2', 'T3', 'T4'],
      );
    });

    rtTest('resets once the server confirms the connection', (t) async {
      client.start();
      await settle(t);
      rig.last.send('connection.ready');
      await settle(t);
      rig.last.serverClose(1013);
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(2));
      rig.last.send('connection.ready');
      await settle(t);
      rig.last.serverClose(1013);
      // Back to 1s (not 2s) because the previous attempt succeeded.
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(3));
    });
  });

  group('connecting', () {
    rtTest('ws for http, wss for https, with the ticket and ws_path', (t) async {
      client.start();
      await settle(t);
      expect(rig.last.uri.toString(), 'ws://10.0.2.2:8000/api/v1/realtime/ws?ticket=T1');
      client.dispose();

      final secure = RealtimeRig(origin: Uri.parse('https://api.lamsa.example'));
      secure.wsPath = '/custom/ws';
      final c = secure.client()..start();
      await settle(t);
      expect(secure.last.uri.toString(), 'wss://api.lamsa.example/custom/ws?ticket=T1');
      c.dispose();
    });

    rtTest('start is idempotent and stop closes the socket', (t) async {
      client
        ..start()
        ..start();
      await settle(t);
      expect(rig.channels, hasLength(1));
      client.stop();
      await settle(t);
      expect(rig.last.closedByClient, isTrue);
      expect(client.isRunning, isFalse);
      await settle(t, const Duration(minutes: 1));
      expect(rig.channels, hasLength(1));
    });

    rtTest('stop cancels a pending retry; start connects again', (t) async {
      rig.autoOpen = false;
      client.start();
      await settle(t);
      rig.last.failToConnect();
      await settle(t);
      client.stop();
      await settle(t, const Duration(seconds: 10));
      expect(rig.channels, hasLength(1));
      rig.autoOpen = true;
      client.start();
      await settle(t);
      expect(rig.channels, hasLength(2));
      expect(rig.last.uri.queryParameters['ticket'], 'T2');
    });

    rtTest('a failing ticket call never throws and backs off', (t) async {
      rig.ticketError = err500();
      client.start();
      await settle(t);
      expect(rig.channels, isEmpty);
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.ticketCalls, 2);
      rig.ticketError = null;
      await settle(t, const Duration(milliseconds: 2100));
      expect(rig.channels, hasLength(1));
    });

    rtTest('a 404 for the ticket (realtime off) stops until restarted', (t) async {
      rig.ticketError = const ApiError(code: 'NOT_FOUND', backendMessage: null, status: 404);
      client.start();
      await settle(t);
      await settle(t, const Duration(minutes: 5));
      expect(rig.ticketCalls, 1);
      expect(client.isRunning, isFalse);
      rig.ticketError = null;
      client.start();
      await settle(t);
      expect(rig.channels, hasLength(1));
    });

    rtTest('a socket that never opens times out and retries', (t) async {
      rig.autoOpen = false;
      client.start();
      await settle(t);
      await settle(t, const Duration(seconds: 11));
      await settle(t, const Duration(seconds: 2));
      expect(rig.channels, hasLength(2));
    });
  });

  group('close codes', () {
    Future<void> connected(WidgetTester t) async {
      client.start();
      await settle(t);
      rig.last.send('connection.ready');
      await settle(t);
    }

    rtTest('4401: new ticket, retry with backoff', (t) async {
      await connected(t);
      rig.last.serverClose(4401);
      await settle(t);
      expect(rig.channels, hasLength(1));
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(2));
      expect(rig.last.uri.queryParameters['ticket'], 'T2');
    });

    rtTest('4403: stops and does not retry', (t) async {
      await connected(t);
      rig.last.serverClose(4403);
      await settle(t, const Duration(minutes: 5));
      expect(rig.channels, hasLength(1));
      expect(client.isRunning, isFalse);
      client.start();
      await settle(t);
      expect(rig.channels, hasLength(2));
    });

    rtTest('4001: reconnects at once with a new ticket', (t) async {
      await connected(t);
      rig.last.send('reauth', {'reason': 'max_lifetime'});
      await settle(t);
      expect(rig.channels, hasLength(1));
      rig.last.serverClose(4001);
      await settle(t);
      expect(rig.channels, hasLength(2));
      expect(rig.last.uri.queryParameters['ticket'], 'T2');
      rig.last.send('connection.ready');
      await settle(t);
      expect(events.whereType<Reconnected>(), hasLength(1));
    });

    rtTest('4408: evicted, no auto reconnect until started again', (t) async {
      await connected(t);
      rig.last.serverClose(4408);
      await settle(t, const Duration(minutes: 5));
      expect(rig.channels, hasLength(1));
      expect(client.isRunning, isFalse);
      client.start();
      await settle(t);
      expect(rig.channels, hasLength(2));
    });

    rtTest('1013: exponential backoff', (t) async {
      await connected(t);
      rig.last.serverClose(1013);
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(2));
      rig.last.serverClose(1013);
      await settle(t, const Duration(milliseconds: 1500));
      expect(rig.channels, hasLength(2));
      await settle(t, const Duration(milliseconds: 600));
      expect(rig.channels, hasLength(3));
    });

    rtTest('an unknown or missing code retries with backoff', (t) async {
      await connected(t);
      rig.last.serverClose(null);
      await settle(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(2));
      rig.last.serverClose(1006);
      await settle(t, const Duration(milliseconds: 2100));
      expect(rig.channels, hasLength(3));
    });
  });

  group('messages', () {
    Future<void> connected(WidgetTester t) async {
      client.start();
      await settle(t);
      rig.last.send('connection.ready');
      await settle(t);
    }

    rtTest('order.status_changed becomes an event', (t) async {
      await connected(t);
      rig.last.send('order.status_changed', _changed);
      await settle(t);
      expect(events, [
        const OrderStatusChanged(
          orderId: 7,
          fromStatus: 'pending',
          toStatus: 'preparing',
          statusLabel: 'قيد التجهيز',
        ),
      ]);
    });

    rtTest('a cancellation carries cancelled_by', (t) async {
      await connected(t);
      rig.last.send('order.status_changed', {
        ..._changed,
        'to_status': 'cancelled',
        'status_label': 'ملغي',
        'cancelled_by': 'customer',
      });
      await settle(t);
      final e = events.single as OrderStatusChanged;
      expect(e.toStatus, 'cancelled');
      expect(e.cancelledBy, 'customer');
    });

    rtTest('order.created becomes an event', (t) async {
      await connected(t);
      rig.last.send('order.created', {
        'order_id': 9,
        'status': 'pending',
        'status_label': 'قيد المراجعة',
        'created_at': '2026-12-04T10:00:00Z',
      });
      await settle(t);
      expect(events, [
        const OrderCreated(orderId: 9, status: 'pending', statusLabel: 'قيد المراجعة'),
      ]);
    });

    rtTest('resync becomes an event', (t) async {
      await connected(t);
      rig.last.send('resync', {'reason': 'backlog'});
      await settle(t);
      expect(events, [const Resync('backlog')]);
    });

    rtTest('connection.ready, ping, reauth and unknown types are silent', (t) async {
      await connected(t);
      rig.last
        ..send('ping')
        ..send('reauth', {'reason': 'max_lifetime'})
        ..send('something.new', {'x': 1});
      await settle(t);
      expect(events, isEmpty);
      expect(rig.channels, hasLength(1));
    });

    rtTest('malformed frames are ignored and the socket stays up', (t) async {
      await connected(t);
      rig.last
        ..sendRaw('not json')
        ..sendRaw('[1,2]')
        ..sendRaw('{"id":"x"}')
        ..sendRaw(42)
        ..send('order.status_changed', {'order_id': 'x'})
        ..send('order.status_changed', {'order_id': 7})
        ..send('order.created');
      await settle(t);
      expect(events, isEmpty);
      rig.last.send('order.status_changed', _changed);
      await settle(t);
      expect(events, hasLength(1));
    });

    rtTest('the first connection is not a "reconnect"; later ones are', (t) async {
      await connected(t);
      expect(events.whereType<Reconnected>(), isEmpty);
      rig.last.serverClose(1013);
      await settle(t, const Duration(milliseconds: 1100));
      rig.last.send('connection.ready');
      await settle(t);
      expect(events.whereType<Reconnected>(), hasLength(1));
      rig.last.send('connection.ready');
      await settle(t);
      expect(events.whereType<Reconnected>(), hasLength(1));
    });

    rtTest('connecting after failed attempts also counts as a reconnect', (t) async {
      rig.ticketError = err500();
      client.start();
      await settle(t);
      rig.ticketError = null;
      await settle(t, const Duration(milliseconds: 1100));
      rig.last.send('connection.ready');
      await settle(t);
      expect(events.whereType<Reconnected>(), hasLength(1));
    });

    rtTest('nothing arrives after stop', (t) async {
      await connected(t);
      final old = rig.last;
      client.stop();
      await settle(t);
      old.send('order.status_changed', _changed);
      await settle(t);
      expect(events, isEmpty);
    });
  });
}

ApiError err500() => const ApiError(code: 'SERVER_ERROR', backendMessage: null, status: 500);
