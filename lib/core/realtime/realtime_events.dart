import 'package:equatable/equatable.dart';

/// What the realtime channel tells the app. The payloads carry ids, statuses
/// and the backend's Arabic `status_label` only: never money, phones,
/// addresses or notes (those still come from the REST endpoints).
sealed class RealtimeEvent extends Equatable {
  const RealtimeEvent();

  @override
  List<Object?> get props => const [];
}

/// `order.status_changed`. A cancellation is `toStatus == 'cancelled'`.
final class OrderStatusChanged extends RealtimeEvent {
  const OrderStatusChanged({
    required this.orderId,
    required this.toStatus,
    required this.statusLabel,
    this.fromStatus,
    this.cancelledBy,
  });

  final int orderId;
  final String? fromStatus;
  final String toStatus;
  final String statusLabel;
  final String? cancelledBy;

  @override
  List<Object?> get props => [
    orderId,
    fromStatus,
    toStatus,
    statusLabel,
    cancelledBy,
  ];
}

/// `order.created`.
final class OrderCreated extends RealtimeEvent {
  const OrderCreated({
    required this.orderId,
    required this.status,
    required this.statusLabel,
  });

  final int orderId;
  final String status;
  final String statusLabel;

  @override
  List<Object?> get props => [orderId, status, statusLabel];
}

/// The server (`resync`), or the app coming back to the foreground, says what
/// is on screen may be stale: refetch it.
final class Resync extends RealtimeEvent {
  const Resync(this.reason);

  final String reason;

  @override
  List<Object?> get props => [reason];
}

/// The socket is up again after a drop (or after failed attempts): events may
/// have been missed meanwhile, so refetch what is on screen. Not emitted for
/// the very first connection of a session.
final class Reconnected extends RealtimeEvent {
  const Reconnected();
}

/// Parses one frame `{type, id, ts, data}`; null for anything that is not an
/// event the app acts on (`connection.ready`, `ping`, `reauth` are handled by
/// the client itself; unknown or malformed frames are ignored).
RealtimeEvent? parseRealtimeEvent(String type, Map<String, dynamic> data) {
  int? id() {
    final v = data['order_id'];
    return v is num && v > 0 ? v.toInt() : null;
  }

  String? str(String key) {
    final v = data[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  switch (type) {
    case 'order.status_changed':
      final orderId = id();
      final to = str('to_status');
      final label = str('status_label');
      if (orderId == null || to == null || label == null) return null;
      return OrderStatusChanged(
        orderId: orderId,
        fromStatus: str('from_status'),
        toStatus: to,
        statusLabel: label,
        cancelledBy: str('cancelled_by'),
      );
    case 'order.created':
      final orderId = id();
      final status = str('status');
      final label = str('status_label');
      if (orderId == null || status == null || label == null) return null;
      return OrderCreated(orderId: orderId, status: status, statusLabel: label);
    case 'resync':
      return Resync(str('reason') ?? 'resync');
  }
  return null;
}
