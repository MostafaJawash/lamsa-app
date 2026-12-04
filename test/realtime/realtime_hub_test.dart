import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/realtime/realtime_events.dart';
import 'package:lamsa_app/core/realtime/realtime_hub.dart';
import 'package:lamsa_app/core/realtime/realtime_scope.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';

import '../auth/auth_fakes.dart';
import 'realtime_fakes.dart';

void main() {
  late RealtimeRig rig;
  late SessionCubit session;
  late RealtimeHub hub;
  late List<RealtimeEvent> events;

  Future<void> settle(WidgetTester t, [Duration d = Duration.zero]) async {
    await t.pump(d);
    await t.pump();
  }

  Future<void> signIn(WidgetTester t) async {
    await t.runAsync(session.restore);
    await t.pump();
  }

  setUp(() {
    rig = RealtimeRig();
    session = makeSession(storage: MemoryTokenStorage(storedTokens()));
    hub = RealtimeHub(session: session, create: rig.client);
    events = [];
    hub.events.listen(events.add);
  });

  Future<void> end(WidgetTester t) async {
    hub.dispose();
    await t.pump();
  }

  testWidgets('does not connect without a screen holding a lease', (t) async {
    await signIn(t);
    await settle(t);
    expect(rig.channels, isEmpty);
    expect(rig.ticketCalls, 0);
    await end(t);
  });

  testWidgets('does not connect while signed out', (t) async {
    hub.acquire();
    await settle(t);
    expect(rig.ticketCalls, 0);
    expect(rig.channels, isEmpty);
    hub.release();
    await end(t);
  });

  testWidgets('connects when signed in with a lease; closes on release', (t) async {
    await signIn(t);
    hub.acquire();
    await settle(t);
    expect(rig.channels, hasLength(1));
    hub.release();
    await settle(t);
    expect(rig.last.closedByClient, isTrue);
    expect(hub.isConnecting, isFalse);
    await end(t);
  });

  testWidgets('two screens share one socket and it closes after the last', (t) async {
    await signIn(t);
    hub
      ..acquire()
      ..acquire();
    await settle(t);
    expect(rig.channels, hasLength(1));
    hub.release();
    await settle(t);
    expect(rig.last.closedByClient, isFalse);
    hub.release();
    await settle(t);
    expect(rig.last.closedByClient, isTrue);
    await end(t);
  });

  testWidgets('signing in while a screen waits connects; signing out closes', (t) async {
    hub.acquire();
    await settle(t);
    expect(rig.channels, isEmpty);
    await signIn(t);
    await settle(t);
    expect(rig.channels, hasLength(1));
    await t.runAsync(session.signOut);
    await settle(t);
    expect(rig.channels.single.closedByClient, isTrue);
    expect(hub.isConnecting, isFalse);
    await settle(t, const Duration(minutes: 1));
    expect(rig.channels, hasLength(1));
    await end(t);
  });

  testWidgets('background closes the socket; foreground reconnects and resyncs', (t) async {
    await signIn(t);
    hub.acquire();
    await settle(t);
    rig.last.send('connection.ready');
    await settle(t);
    hub.setForeground(false);
    await settle(t);
    expect(rig.channels.single.closedByClient, isTrue);
    await settle(t, const Duration(minutes: 5));
    expect(rig.channels, hasLength(1));
    expect(rig.ticketCalls, 1);

    hub.setForeground(true);
    await settle(t);
    expect(rig.channels, hasLength(2));
    expect(rig.last.uri.queryParameters['ticket'], 'T2');
    expect(events, [const Resync('foreground')]);
    // Reopened on purpose, not after a drop: no second refetch from the client.
    rig.last.send('connection.ready');
    await settle(t);
    expect(events, [const Resync('foreground')]);
    hub.release();
    await end(t);
  });

  testWidgets('foreground resyncs even when the socket cannot connect', (t) async {
    rig.ticketError = Exception('offline');
    await signIn(t);
    hub.acquire();
    await settle(t);
    hub.setForeground(false);
    hub.setForeground(true);
    await settle(t);
    expect(events, [const Resync('foreground')]);
    hub.release();
    await end(t);
  });

  testWidgets('a disabled hub never connects and never throws', (t) async {
    final off = RealtimeHub.disabled();
    off
      ..acquire()
      ..setForeground(false)
      ..setForeground(true)
      ..release();
    off.dispose();
  });

  group('RealtimeScope lifecycle', () {
    testWidgets('app lifecycle drives the hub; dispose releases the lease', (t) async {
      await signIn(t);
      final got = <RealtimeEvent>[];
      await t.pumpWidget(
        RealtimeHubProvider(
          hub: hub,
          child: RealtimeScope(
            onEvent: (e, {required visible}) => got.add(e),
            child: const SizedBox(),
          ),
        ),
      );
      await settle(t);
      expect(rig.channels, hasLength(1));

      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle(t);
      expect(rig.last.closedByClient, isFalse);

      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(t);
      expect(rig.channels.single.closedByClient, isTrue);

      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(rig.channels, hasLength(2));
      expect(got, [const Resync('foreground')]);

      await t.pumpWidget(const SizedBox());
      await settle(t);
      expect(rig.last.closedByClient, isTrue);
      await end(t);
    });

    testWidgets('without a hub above it the scope does nothing', (t) async {
      await t.pumpWidget(
        RealtimeScope(onEvent: (e, {required visible}) {}, child: const Text('x', textDirection: TextDirection.ltr)),
      );
      expect(find.text('x'), findsOneWidget);
      await end(t);
    });
  });
}
