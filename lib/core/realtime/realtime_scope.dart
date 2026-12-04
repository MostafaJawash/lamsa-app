import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lamsa_app/core/realtime/realtime_events.dart';
import 'package:lamsa_app/core/realtime/realtime_hub.dart';

/// Keeps the realtime channel on while this subtree is mounted, follows the
/// app lifecycle (closed in the background, reconnected on return) and hands
/// every event to [onEvent] with whether this screen is the one on top.
///
/// Invisible: it draws nothing besides [child]. Without a [RealtimeHub] above
/// it (or with a disabled one) it does nothing at all.
class RealtimeScope extends StatefulWidget {
  const RealtimeScope({required this.onEvent, required this.child, super.key});

  final void Function(RealtimeEvent event, {required bool visible}) onEvent;
  final Widget child;

  @override
  State<RealtimeScope> createState() => _RealtimeScopeState();
}

class _RealtimeScopeState extends State<RealtimeScope>
    with WidgetsBindingObserver {
  RealtimeHub? _hub;
  StreamSubscription<RealtimeEvent>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hub = _find();
    _hub?.acquire();
    _sub = _hub?.events.listen((e) {
      if (!mounted) return;
      widget.onEvent(e, visible: ModalRoute.of(context)?.isCurrent ?? true);
    });
  }

  RealtimeHub? _find() {
    try {
      return context.findAncestorWidgetOfExactType<_HubHolder>()?.hub;
    } on Object {
      return null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _hub?.setForeground(true);
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _hub?.setForeground(false);
      case AppLifecycleState.inactive:
        // Transient (a system dialog, the notification shade): stay connected.
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sub?.cancel());
    _hub?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Puts the [RealtimeHub] in the widget tree for [RealtimeScope]s below.
class RealtimeHubProvider extends StatelessWidget {
  const RealtimeHubProvider({
    required this.hub,
    required this.child,
    super.key,
  });

  final RealtimeHub hub;
  final Widget child;

  @override
  Widget build(BuildContext context) => _HubHolder(hub: hub, child: child);
}

class _HubHolder extends InheritedWidget {
  const _HubHolder({required this.hub, required super.child});

  final RealtimeHub hub;

  @override
  bool updateShouldNotify(_HubHolder old) => hub != old.hub;
}
