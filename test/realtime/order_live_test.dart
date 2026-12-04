import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/realtime/realtime_hub.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/orders/data/models/order_models.dart';

import '../orders/flow_harness.dart';
import '../orders/orders_fakes.dart';
import 'realtime_fakes.dart';

/// Orders API whose reads can be held back, to see the screen between the
/// live patch and the refetch.
class GatedOrdersApi extends FakeOrdersApi {
  Completer<void>? gate;
  int listReads = 0;
  int detailReads = 0;

  @override
  Future<OrderPage> list({String? statusGroup, int page = 1, int pageSize = 20}) async {
    listReads++;
    final g = gate;
    if (g != null) await g.future;
    return super.list(statusGroup: statusGroup, page: page, pageSize: pageSize);
  }

  @override
  Future<OrderDetail> detail(int id) async {
    detailReads++;
    final g = gate;
    if (g != null) await g.future;
    return super.detail(id);
  }
}

const _shippedLabel = 'في الطريق إليك';

Map<String, Object?> _changed(int id, String to, String label, {String? from}) => {
  'order_id': id,
  'from_status': from ?? 'pending',
  'to_status': to,
  'status_label': label,
  'changed_at': '2026-12-04T10:00:00Z',
  'cancelled_by': null,
};

void main() {
  late RealtimeRig rig;
  late GatedOrdersApi api;
  RealtimeHub? hub;

  setUp(() {
    rig = RealtimeRig();
    api = GatedOrdersApi();
  });

  Future<AppFlow> launch(WidgetTester t, {bool realtime = true}) => AppFlow.launch(
    t,
    orders: api,
    realtime: realtime
        ? (session) => hub = RealtimeHub(session: session, create: rig.client)
        : null,
  );

  /// Runs queued microtasks (ticket, frames, relays), then draws a frame. A
  /// bare `pump()` does not flush microtasks.
  Future<void> flush(WidgetTester t, [Duration d = Duration.zero]) async {
    await t.pump(d);
    await t.pump();
  }

  Future<void> ready(WidgetTester t) async {
    await flush(t);
    rig.last.send('connection.ready');
    await flush(t);
  }

  /// Leaves the screen (and so the lease) before the test ends.
  Future<void> leave(WidgetTester t, AppFlow f) async {
    await t.pumpWidget(const SizedBox());
    hub?.dispose();
    await flush(t);
  }

  group('order list', () {
    testWidgets('a live status change shows at once, then the list is refetched', (t) async {
      api.all = [orderSummary(1), orderSummary(2)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      expect(rig.channels, hasLength(1));
      expect(find.text(_shippedLabel), findsNothing);
      final before = api.listReads;

      api.gate = Completer<void>();
      rig.last.send('order.status_changed', _changed(1, 'shipped', _shippedLabel));
      await flush(t);
      // The payload's own (Arabic) label, before any REST answer.
      expect(find.text(_shippedLabel), findsOneWidget);
      expect(api.listReads, before + 1);

      // The refetch then brings the real data.
      api.all = [orderSummary(1, status: 'shipped', label: _shippedLabel), orderSummary(2)];
      api.gate!.complete();
      api.gate = null;
      await t.pumpAndSettle();
      expect(find.text(_shippedLabel), findsOneWidget);
      expect(find.text(Strings.orderNumber(2)), findsOneWidget);
      await leave(t, f);
    });

    testWidgets('a new order appears without a manual refresh', (t) async {
      api.all = [orderSummary(1)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      expect(find.text(Strings.orderNumber(5)), findsNothing);

      api.all = [orderSummary(5), orderSummary(1)];
      rig.last.send('order.created', {
        'order_id': 5,
        'status': 'pending',
        'status_label': 'قيد المراجعة',
        'created_at': '2026-12-04T10:00:00Z',
      });
      await t.pumpAndSettle();
      expect(find.text(Strings.orderNumber(5)), findsOneWidget);
      await leave(t, f);
    });

    testWidgets('a cancellation moves the order out of the active filter', (t) async {
      api.all = [orderSummary(1), orderSummary(2)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await tapText(t, find.text(Strings.ordersFilterActive));
      await ready(t);
      expect(find.text(Strings.orderNumber(1)), findsOneWidget);

      api.all = [orderSummary(1, status: 'cancelled', label: 'ملغي'), orderSummary(2)];
      rig.last.send('order.status_changed', _changed(1, 'cancelled', 'ملغي'));
      await t.pumpAndSettle();
      expect(find.text(Strings.orderNumber(1)), findsNothing);
      expect(find.text(Strings.orderNumber(2)), findsOneWidget);
      await leave(t, f);
    });

    testWidgets('resync and a reconnect refetch the list', (t) async {
      api.all = [orderSummary(1)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      var reads = api.listReads;

      rig.last.send('resync', {'reason': 'backlog'});
      await t.pumpAndSettle();
      expect(api.listReads, reads + 1);
      reads = api.listReads;

      // Dropped with 1013: after the backoff the new socket's ready refetches.
      rig.last.serverClose(1013);
      await flush(t, const Duration(milliseconds: 1100));
      expect(rig.channels, hasLength(2));
      expect(api.listReads, reads);
      rig.last.send('connection.ready');
      await t.pumpAndSettle();
      expect(api.listReads, reads + 1);
      await leave(t, f);
    });

    testWidgets('a 4001 reconnect refetches', (t) async {
      api.all = [orderSummary(1)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      final reads = api.listReads;
      rig.last.send('reauth', {'reason': 'max_lifetime'});
      rig.last.serverClose(4001);
      await flush(t);
      await flush(t);
      expect(rig.channels, hasLength(2));
      rig.last.send('connection.ready');
      await t.pumpAndSettle();
      expect(api.listReads, reads + 1);
      await leave(t, f);
    });
  });

  group('order detail', () {
    testWidgets('its status changes live, then the order is refetched', (t) async {
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orderPath(7));
      await ready(t);
      expect(find.text('قيد المراجعة'), findsWidgets);
      final before = api.detailReads;

      api.gate = Completer<void>();
      rig.last.send('order.status_changed', _changed(7, 'shipped', _shippedLabel));
      await flush(t);
      expect(find.text(_shippedLabel), findsOneWidget);
      expect(api.detailReads, before + 1);

      api.detailsById[7] = orderDetail(status: 'shipped', statusLabel: _shippedLabel, canCancel: false);
      api.gate!.complete();
      api.gate = null;
      await t.pumpAndSettle();
      expect(find.text(_shippedLabel), findsOneWidget);
      await leave(t, f);
    });

    testWidgets('the cancel button goes away as soon as it is no longer pending', (t) async {
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orderPath(7));
      await ready(t);
      expect(find.text(Strings.odCancel), findsOneWidget);
      api.gate = Completer<void>();
      rig.last.send('order.status_changed', _changed(7, 'preparing', 'قيد التجهيز'));
      await flush(t);
      expect(find.text(Strings.odCancel), findsNothing);
      api.gate!.complete();
      api.gate = null;
      await t.pumpAndSettle();
      await leave(t, f);
    });

    testWidgets("another order's events do not touch it", (t) async {
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orderPath(7));
      await ready(t);
      final reads = api.detailReads;
      rig.last
        ..send('order.status_changed', _changed(8, 'shipped', _shippedLabel))
        ..send('order.created', {
          'order_id': 9,
          'status': 'pending',
          'status_label': 'قيد المراجعة',
          'created_at': '2026-12-04T10:00:00Z',
        });
      await t.pumpAndSettle();
      expect(api.detailReads, reads);
      expect(find.text(_shippedLabel), findsNothing);
      await leave(t, f);
    });

    testWidgets('resync and reconnect refetch the order', (t) async {
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orderPath(7));
      await ready(t);
      var reads = api.detailReads;
      rig.last.send('resync', {'reason': 'x'});
      await t.pumpAndSettle();
      expect(api.detailReads, reads + 1);
      reads = api.detailReads;
      rig.last.serverClose(4401);
      await flush(t, const Duration(milliseconds: 1100));
      rig.last.send('connection.ready');
      await t.pumpAndSettle();
      expect(api.detailReads, reads + 1);
      await leave(t, f);
    });

    testWidgets('the list under the detail shares its socket and does not refetch while covered',
        (t) async {
      api.all = [orderSummary(7)];
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await f.push(t, Routes.orderPath(7));
      await ready(t);
      expect(rig.channels, hasLength(1));
      final listReads = api.listReads;
      final detailReads = api.detailReads;
      rig.last.send('order.status_changed', _changed(7, 'shipped', _shippedLabel));
      await t.pumpAndSettle();
      expect(api.detailReads, detailReads + 1);
      expect(api.listReads, listReads);
      await leave(t, f);
    });
  });

  group('app lifecycle', () {
    testWidgets('background closes the socket; foreground reconnects and refetches', (t) async {
      api.detailsById[7] = orderDetail();
      final f = await launch(t);
      await f.open(t, Routes.orderPath(7));
      await ready(t);
      final reads = api.detailReads;

      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await flush(t);
      expect(rig.channels.single.closedByClient, isTrue);
      await t.pump(const Duration(minutes: 3));
      expect(rig.channels, hasLength(1));
      expect(api.detailReads, reads);

      api.detailsById[7] = orderDetail(status: 'shipped', statusLabel: _shippedLabel, canCancel: false);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(rig.channels, hasLength(2));
      expect(api.detailReads, reads + 1);
      expect(find.text(_shippedLabel), findsOneWidget);
      await leave(t, f);
    });

    testWidgets('leaving the screen closes the socket', (t) async {
      api.all = [orderSummary(1)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      f.deps.router.go(Routes.home);
      await t.pumpAndSettle();
      expect(rig.channels.single.closedByClient, isTrue);
      await leave(t, f);
    });

    testWidgets('logging out stops the socket and does not reconnect', (t) async {
      api.all = [orderSummary(1)];
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await ready(t);
      await t.runAsync(f.deps.session.signOut);
      await t.pumpAndSettle();
      expect(rig.channels.single.closedByClient, isTrue);
      await t.pump(const Duration(minutes: 2));
      expect(rig.channels, hasLength(1));
      await leave(t, f);
    });

    testWidgets('a signed-out visitor never opens a socket', (t) async {
      final f = await AppFlow.launch(
        t,
        signedIn: false,
        orders: api,
        realtime: (s) => hub = RealtimeHub(session: s, create: rig.client),
      );
      await f.open(t, Routes.orders);
      expect(rig.ticketCalls, 0);
      expect(rig.channels, isEmpty);
      await leave(t, f);
    });
  });

  group('without a working socket the screens are unchanged', () {
    Future<void> checkScreens(WidgetTester t, AppFlow f) async {
      await f.open(t, Routes.orders);
      expect(find.text(Strings.orderNumber(1)), findsOneWidget);
      await tapText(t, find.text(Strings.ordersFilterActive));
      expect(api.listQueries.last.group, 'active');
      await f.push(t, Routes.orderPath(7));
      expect(find.text(Strings.orderNumber(7)), findsOneWidget);
      expect(find.text(Strings.odCancel), findsOneWidget);
    }

    setUp(() {
      api.all = [orderSummary(1)];
      api.detailsById[7] = orderDetail();
    });

    testWidgets('realtime disabled (no hub at all)', (t) async {
      final f = await launch(t, realtime: false);
      await checkScreens(t, f);
    });

    testWidgets('the ticket call fails (server error)', (t) async {
      rig.ticketError = const ApiError(code: 'SERVER_ERROR', backendMessage: null, status: 500);
      final f = await launch(t);
      await checkScreens(t, f);
      expect(rig.channels, isEmpty);
      await leave(t, f);
    });

    testWidgets('the ticket call fails (404, realtime off on the backend)', (t) async {
      rig.ticketError = const ApiError(code: 'NOT_FOUND', backendMessage: null, status: 404);
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await flush(t, const Duration(minutes: 5));
      // Quiet: one ask, no retries while the screen stays open.
      expect(rig.ticketCalls, 1);
      await checkScreens(t, f);
      // Opening another order screen counts as re-opening: one more ask.
      expect(rig.ticketCalls, 2);
      await leave(t, f);
    });

    testWidgets('the socket never opens', (t) async {
      rig.autoOpen = false;
      final f = await launch(t);
      await checkScreens(t, f);
      await leave(t, f);
    });

    testWidgets('the socket is refused with 4403', (t) async {
      final f = await launch(t);
      await f.open(t, Routes.orders);
      await flush(t);
      rig.last.serverClose(4403);
      await flush(t, const Duration(minutes: 5));
      expect(rig.channels, hasLength(1));
      await checkScreens(t, f);
      // Only opening the detail screen (a re-open) tried again.
      expect(rig.channels, hasLength(2));
      await leave(t, f);
    });
  });
}
