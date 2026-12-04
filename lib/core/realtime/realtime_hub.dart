import 'dart:async';

import 'package:lamsa_app/core/realtime/realtime_client.dart';
import 'package:lamsa_app/core/realtime/realtime_events.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';

/// Decides when the one [RealtimeClient] is connected. It is wanted only
/// while ALL of these hold: a screen holds a lease ([acquire]), the app is in
/// the foreground, and the customer is signed in (and past the forced
/// password change). Otherwise the socket is closed, so nothing stays open in
/// the background or after a logout.
///
/// A new client (so a fresh "first connection") is made for each period in
/// which leases exist; the list and a detail screen share one.
class RealtimeHub {
  RealtimeHub({
    required SessionCubit session,
    required RealtimeClient Function() create,
  }) : _session = session,
       // ignore: prefer_initializing_formals
       _create = create {
    _sessionSub = session.stream.listen((_) => _sync());
  }

  /// A hub that never connects (tests, or a build without realtime).
  RealtimeHub.disabled() : _session = null, _create = null;

  final SessionCubit? _session;
  final RealtimeClient Function()? _create;
  StreamSubscription<SessionState>? _sessionSub;
  final _events = StreamController<RealtimeEvent>.broadcast();

  RealtimeClient? _client;
  StreamSubscription<RealtimeEvent>? _clientSub;
  int _leases = 0;
  bool _foreground = true;

  Stream<RealtimeEvent> get events => _events.stream;

  bool get isConnecting => _client?.isRunning ?? false;

  bool get _wanted {
    final s = _session?.state;
    return _create != null &&
        _leases > 0 &&
        _foreground &&
        s != null &&
        s.isAuthenticated &&
        !s.mustChangePassword;
  }

  /// A screen that wants live updates is on. Pair with [release].
  void acquire() {
    _leases++;
    _sync();
  }

  void release() {
    if (_leases > 0) _leases--;
    _sync();
  }

  /// App lifecycle: false when it goes to the background. Coming back emits a
  /// [Resync] so what is on screen refetches, even if the socket never worked.
  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    _sync();
    if (foreground &&
        _leases > 0 &&
        (_session?.state.isAuthenticated ?? false)) {
      _events.add(const Resync('foreground'));
    }
  }

  void _sync() {
    if (_wanted) {
      var client = _client;
      if (client == null) {
        client = _client = _create!();
        _clientSub = client.events.listen(_events.add);
      }
      client.start();
    } else {
      _client?.stop();
      if (_leases == 0 || !(_session?.state.isAuthenticated ?? false)) {
        _dropClient();
      }
    }
  }

  void _dropClient() {
    unawaited(_clientSub?.cancel());
    _clientSub = null;
    _client?.dispose();
    _client = null;
  }

  void dispose() {
    unawaited(_sessionSub?.cancel());
    _dropClient();
    unawaited(_events.close());
  }
}
