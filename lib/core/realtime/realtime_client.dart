import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/realtime/realtime_api.dart';
import 'package:lamsa_app/core/realtime/realtime_events.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

typedef TicketFetcher = Future<RealtimeTicket> Function();
typedef SocketConnector = WebSocketChannel Function(Uri uri);

/// Close codes the backend uses.
abstract final class RealtimeClose {
  /// Ticket rejected or expired: get a new one and retry.
  static const unauthorized = 4401;

  /// Realtime refused for this client (misconfiguration): never retry.
  static const forbidden = 4403;

  /// The connection reached its maximum age: reconnect at once.
  static const maxLifetime = 4001;

  /// Evicted by a newer connection of the same customer (limit of 5).
  static const evicted = 4408;

  /// The server is busy: back off.
  static const tryAgainLater = 1013;
}

/// A one-way (server to client) channel, over a fresh single-use ticket per
/// attempt. It never throws to its owner: every failure ends in a quiet retry
/// or a stop, because no screen may depend on it.
///
/// - [start] / [stop] are idempotent; [stop] (app in the background) closes
///   the socket and cancels any retry; [start] connects again.
/// - Reconnects use exponential backoff from [minDelay] to [maxDelay] with
///   jitter; the counter resets when the server confirms (`connection.ready`).
/// - A halt (4403, 4408, a 404 for the ticket: realtime off) lasts until the
///   next [start], i.e. until the customer re-opens the screen or the app.
class RealtimeClient {
  RealtimeClient({
    required this._ticket,
    required this._connect,
    required this._origin,
    Random? random,
    this.minDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
    this.connectTimeout = const Duration(seconds: 10),
  }) : _random = random ?? Random();

  final TicketFetcher _ticket;
  final SocketConnector _connect;
  final Uri _origin;
  final Random _random;
  final Duration minDelay;
  final Duration maxDelay;
  final Duration connectTimeout;

  final _events = StreamController<RealtimeEvent>.broadcast();

  Stream<RealtimeEvent> get events => _events.stream;

  bool _running = false;
  bool _disposed = false;
  int _generation = 0;
  int _attempt = 0;
  bool _catchUp = false;
  Timer? _retry;
  Timer? _connectTimer;
  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _sub;

  bool get isRunning => _running;

  /// The delay before retry number [attempt] (0 based): `min * 2^n`, capped,
  /// then spread by +-25% (and capped again) so clients do not retry together.
  @visibleForTesting
  Duration backoff(int attempt) {
    final base = minDelay.inMilliseconds * pow(2, min(attempt, 20));
    final capped = min(base, maxDelay.inMilliseconds.toDouble());
    final jittered = capped * (0.75 + _random.nextDouble() * 0.5);
    return Duration(
      milliseconds: min(jittered, maxDelay.inMilliseconds.toDouble()).round(),
    );
  }

  void start() {
    if (_disposed || _running) return;
    _running = true;
    _attempt = 0;
    unawaited(_open(++_generation));
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _generation++;
    _retry?.cancel();
    _retry = null;
    _connectTimer?.cancel();
    _connectTimer = null;
    _closeChannel();
  }

  void dispose() {
    stop();
    _disposed = true;
    _events.close();
  }

  void _closeChannel() {
    unawaited(_sub?.cancel());
    _sub = null;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      // Ignore a sink that is already closed or failed.
      channel.sink.close(1000).ignore();
    }
  }

  Uri _urlFor(RealtimeTicket t) => Uri(
    scheme: _origin.scheme == 'https' ? 'wss' : 'ws',
    host: _origin.host,
    port: _origin.hasPort ? _origin.port : null,
    path: t.wsPath,
    queryParameters: {'ticket': t.ticket},
  );

  Future<void> _open(int gen) async {
    try {
      final ticket = await _ticket();
      if (gen != _generation) return;
      if (ticket.ticket.isEmpty) throw const FormatException('empty ticket');
      final channel = _connect(_urlFor(ticket));
      _channel = channel;
      await _untilReady(channel);
      if (gen != _generation) {
        channel.sink.close(1000).ignore();
        return;
      }
      _sub = channel.stream.listen(
        (frame) => _onFrame(gen, frame),
        onError: (Object e) => _onClosed(gen, channel),
        onDone: () => _onClosed(gen, channel),
        cancelOnError: true,
      );
    } on Object catch (e) {
      if (gen != _generation) return;
      _closeChannel();
      if (e is ApiError && e.status == 404) {
        // Realtime is switched off on the backend: stay quiet until re-opened.
        _running = false;
        return;
      }
      debugPrint('[realtime] connect failed: $e');
      _catchUp = true;
      _scheduleRetry(gen, backoff(_attempt++));
    }
  }

  /// Waits for the socket to open, giving up after [connectTimeout]. The
  /// timer is cancelled by [stop] (unlike `Future.timeout`'s), so no timer
  /// outlives a stopped client.
  Future<void> _untilReady(WebSocketChannel channel) {
    final timedOut = Completer<void>();
    _connectTimer = Timer(connectTimeout, () {
      timedOut.completeError(TimeoutException('socket did not open'));
    });
    return Future.any([channel.ready, timedOut.future]).whenComplete(() {
      _connectTimer?.cancel();
      _connectTimer = null;
    });
  }

  void _onFrame(int gen, Object? frame) {
    if (gen != _generation || frame is! String) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(frame);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final type = decoded['type'];
    if (type is! String) return;
    final rawData = decoded['data'];
    final data = rawData is Map<String, dynamic>
        ? rawData
        : const <String, dynamic>{};
    switch (type) {
      case 'connection.ready':
        _attempt = 0;
        if (_catchUp) {
          _catchUp = false;
          _emit(const Reconnected());
        }
      case 'ping':
      case 'reauth':
        // `reauth` is followed by a 4001 close, handled there.
        break;
      default:
        final event = parseRealtimeEvent(type, data);
        if (event != null) _emit(event);
    }
  }

  void _emit(RealtimeEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  void _onClosed(int gen, WebSocketChannel channel) {
    if (gen != _generation || !_running) return;
    final code = channel.closeCode;
    _closeChannel();
    _catchUp = true;
    switch (code) {
      case RealtimeClose.forbidden:
      case RealtimeClose.evicted:
        _running = false;
      case RealtimeClose.maxLifetime:
        _scheduleRetry(gen, Duration.zero);
      case RealtimeClose.unauthorized:
      case RealtimeClose.tryAgainLater:
      default:
        _scheduleRetry(gen, backoff(_attempt++));
    }
  }

  void _scheduleRetry(int gen, Duration delay) {
    _retry?.cancel();
    _retry = Timer(delay, () {
      if (gen != _generation || !_running) return;
      unawaited(_open(++_generation));
    });
  }
}
