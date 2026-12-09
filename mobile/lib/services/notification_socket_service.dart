import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../config/app_env.dart';
import '../models/notification.dart';

typedef NotificationTokenProvider = Future<String?> Function();
typedef RealtimeNotificationsHandler =
    void Function(List<FinancialNotification> notifications);
typedef RealtimeConnectedHandler = void Function();

class NotificationSocketService {
  NotificationSocketService._();
  static final instance = NotificationSocketService._();

  WebSocket? _socket;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  NotificationTokenProvider? _tokenProvider;
  RealtimeNotificationsHandler? _onNotifications;
  RealtimeConnectedHandler? _onConnected;
  int _generation = 0;
  int _attempt = 0;
  bool _closed = true;

  void connect({
    required NotificationTokenProvider tokenProvider,
    required RealtimeNotificationsHandler onNotifications,
    required RealtimeConnectedHandler onConnected,
  }) {
    _generation++;
    final generation = _generation;
    _closed = false;
    _attempt = 0;
    _tokenProvider = tokenProvider;
    _onNotifications = onNotifications;
    _onConnected = onConnected;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    final previous = _socket;
    _socket = null;
    if (previous != null) unawaited(previous.close());
    unawaited(_open(generation));
  }

  Future<void> disconnect() async {
    _generation++;
    _closed = true;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) await socket.close();
  }

  Future<void> _open(int generation) async {
    try {
      final token = await _tokenProvider?.call();
      if (token == null || _closed || generation != _generation) return;
      final base = Uri.parse(AppEnv.apiBaseUrl);
      final path =
          '${base.path.replaceAll(RegExp(r'/+$'), '')}/notifications/ws';
      final uri = base.replace(
        scheme: base.scheme == 'https' ? 'wss' : 'ws',
        path: path,
        query: null,
        fragment: null,
      );
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Authorization': 'Bearer $token'},
        compression: CompressionOptions.compressionOff,
      );
      if (_closed || generation != _generation) {
        await socket.close();
        return;
      }
      _socket = socket;
      _attempt = 0;
      _onConnected?.call();
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        if (socket.readyState == WebSocket.open) {
          socket.add(jsonEncode({'type': 'ping'}));
        }
      });
      socket.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect(generation),
        onDone: () => _scheduleReconnect(generation),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect(generation);
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final payload = jsonDecode(raw as String) as Map<String, dynamic>;
      if (payload['type'] != 'notifications' ||
          payload['notifications'] is! List) {
        return;
      }
      final items = (payload['notifications'] as List)
          .map(
            (item) =>
                FinancialNotification.fromJson(item as Map<String, dynamic>),
          )
          .toList();
      if (items.isNotEmpty) _onNotifications?.call(items);
    } catch (_) {
      // Ignore an invalid event and keep the authenticated connection alive.
    }
  }

  void _scheduleReconnect(int generation) {
    if (_closed ||
        generation != _generation ||
        _reconnectTimer?.isActive == true) {
      return;
    }
    _pingTimer?.cancel();
    _socket = null;
    final seconds = min(30, 1 << min(_attempt, 5));
    _attempt++;
    final jitter = Random().nextInt(500);
    _reconnectTimer = Timer(
      Duration(seconds: seconds, milliseconds: jitter),
      () {
        unawaited(_open(generation));
      },
    );
  }
}
