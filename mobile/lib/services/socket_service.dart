import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/config.dart';

class SocketService {
  SocketService._();
  static final SocketService instance = SocketService._();

  final _storage = const FlutterSecureStorage();
  io.Socket? _socket;

  bool get isConnected => _socket?.connected ?? false;

  Future<void> connect() async {
    if (_socket != null && _socket!.connected) return;

    final token = await _storage.read(key: 'accessToken');
    if (token == null) return;

    _socket?.dispose();
    _socket = io.io(
      AppConfig.apiBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableReconnection()
          .setReconnectionAttempts(1000000)
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(10000)
          .disableAutoConnect()
          .build(),
    );

    _socket!.onConnectError((e) => debugPrint('Socket connect error: $e'));
    _socket!.onDisconnect((_) => debugPrint('Socket disconnected'));
    _socket!.connect();
  }

  void on(String event, void Function(dynamic data) handler) {
    _socket?.on(event, handler);
  }

  void off(String event) {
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
    _socket?.dispose();
    _socket = null;
  }
}