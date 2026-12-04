import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:lamsa_app/core/realtime/realtime_api.dart';
import 'package:lamsa_app/core/realtime/realtime_client.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class FakeSink implements WebSocketSink {
  final closes = <int?>[];
  final _done = Completer<void>();

  @override
  void add(Object? data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<Object?> stream) async {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    closes.add(closeCode);
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;
}

/// A WebSocket the test drives: [open] accepts it, [send] plays a server
/// frame, [serverClose] ends it with a close code.
class FakeChannel extends StreamChannelMixin<dynamic> implements WebSocketChannel {
  FakeChannel(this.uri);

  final Uri uri;
  // ignore: close_sinks
  final _incoming = StreamController<dynamic>();
  final _ready = Completer<void>();
  @override
  // ignore: close_sinks
  final FakeSink sink = FakeSink();
  int? _code;

  bool get closedByClient => sink.closes.isNotEmpty;

  @override
  int? get closeCode => _code;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  void open() => _ready.complete();

  void failToConnect() => _ready.completeError(const FormatException('refused'));

  void send(String type, [Map<String, Object?> data = const {}]) => _incoming
      .add(jsonEncode({'type': type, 'id': 'e', 'ts': '2026-12-04T10:00:00Z', 'data': data}));

  void sendRaw(Object? frame) => _incoming.add(frame);

  void serverClose(int? code) {
    _code = code;
    _incoming.close();
  }
}

/// Tickets and sockets for a [RealtimeClient]: numbered tickets (`T1`, `T2`,
/// ...), every socket recorded, sockets opened at once unless [autoOpen] is off.
class RealtimeRig {
  RealtimeRig({this.autoOpen = true, Uri? origin})
    : origin = origin ?? Uri.parse('http://10.0.2.2:8000');

  final Uri origin;
  bool autoOpen;
  final channels = <FakeChannel>[];
  int ticketCalls = 0;
  Object? ticketError;
  String wsPath = '/api/v1/realtime/ws';

  FakeChannel get last => channels.last;

  Future<RealtimeTicket> ticket() async {
    ticketCalls++;
    final e = ticketError;
    if (e != null) throw e;
    return RealtimeTicket(ticket: 'T$ticketCalls', wsPath: wsPath);
  }

  FakeChannel connect(Uri uri) {
    final c = FakeChannel(uri);
    channels.add(c);
    if (autoOpen) c.open();
    return c;
  }

  RealtimeClient client({Random? random}) => RealtimeClient(
    ticket: ticket,
    connect: connect,
    origin: origin,
    random: random ?? ConstRandom(0.5),
  );
}

/// A [Random] that always answers [value] (0.5 means "no jitter").
class ConstRandom implements Random {
  ConstRandom(this.value);

  final double value;

  @override
  bool nextBool() => value >= 0.5;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => (value * max).floor();
}
