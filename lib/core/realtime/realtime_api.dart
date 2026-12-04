import 'package:dio/dio.dart';
import 'package:lamsa_app/core/network/api_call.dart';

/// `POST /realtime/ticket`: a short-lived, single-use ticket for the socket.
final class RealtimeTicket {
  const RealtimeTicket({
    required this.ticket,
    this.wsPath = defaultPath,
    this.maxConnectionSeconds = 900,
  });

  factory RealtimeTicket.fromJson(Map<String, dynamic> json) {
    final path = json['ws_path'];
    final max = json['max_connection_seconds'];
    return RealtimeTicket(
      ticket: json['ticket'] is String ? json['ticket'] as String : '',
      wsPath: path is String && path.startsWith('/') ? path : defaultPath,
      maxConnectionSeconds: max is num ? max.toInt() : 900,
    );
  }

  static const defaultPath = '/api/v1/realtime/ws';

  final String ticket;
  final String wsPath;
  final int maxConnectionSeconds;
}

/// Uses the app's authenticated [Dio], so the bearer token (and its silent
/// refresh) is exactly the one every other call uses.
class RealtimeApi {
  RealtimeApi(this._dio);

  final Dio _dio;

  Future<RealtimeTicket> ticket() async => RealtimeTicket.fromJson(
    (await sendJson(_dio, 'POST', '/realtime/ticket')).map,
  );
}
