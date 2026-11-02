import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/config.dart';

class SocketService {
  SocketService._();
  static final SocketService instance = SocketService._();

  final _storage = const FlutterSecureStorage();
  io.Socket? _socket;
  final Map<String, void Function(dynamic)> _handlers = {};
  final Set<String> _families = {};
  Timer? _retry;
  bool _wanted = false;
  bool _connecting = false;

  bool get isConnected => _socket?.connected ?? false;

  /// Connects with the CURRENT access token. If the connection drops or fails, it tries again
  /// every 5 seconds with a fresh token read from storage (the API layer keeps that token refreshed).
  Future<void> connect() async {
    _wanted = true;
    if (_connecting || (_socket != null && _socket!.connected)) return;
    _connecting = true;
    try {
      final token = await _storage.read(key: 'accessToken');
      if (token == null) return;

      _socket?.dispose();
      final s = io.io(
        AppConfig.apiBaseUrl,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .setAuth({'token': token})
            .disableReconnection()
            .disableAutoConnect()
            .build(),
      );
      _socket = s;
      _handlers.forEach((e, h) => s.on(e, h));
      s.onConnect((_) {
        for (final f in _families) {
          s.emit('family:join', f);
        }
      });
      s.onConnectError((e) {
        debugPrint('Socket connect error: $e');
        _scheduleRetry();
      });
      s.onDisconnect((_) {
        debugPrint('Socket disconnected');
        _scheduleRetry();
      });
      s.connect();
    } finally {
      _connecting = false;
    }
  }

  void _scheduleRetry() {
    if (!_wanted) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 5), () {
      if (!_wanted || isConnected) return;
      _socket?.dispose();
      _socket = null;
      connect();
    });
  }

  void joinFamily(String familyId) {
    _families.add(familyId);
    if (isConnected) _socket!.emit('family:join', familyId);
  }

  void clearFamilies() => _families.clear();

  void on(String event, void Function(dynamic data) handler) {
    _handlers[event] = handler;
    _socket?.off(event);
    _socket?.on(event, handler);
  }

  void off(String event) {
    _handlers.remove(event);
    _socket?.off(event);
  }

  void emit(String event, [dynamic data]) {
    if (isConnected) _socket!.emit(event, data);
  }

  void sendLocation(double lat, double lng, double? accuracy) {
    emit('location:update', {
      'latitude': lat,
      'longitude': lng,
      'accuracy': accuracy,
      'recordedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  void disconnect() {
    _wanted = false;
    _retry?.cancel();
    _retry = null;
    _socket?.dispose();
    _socket = null;
  }
}