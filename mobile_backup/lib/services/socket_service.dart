import 'package:socket_io_client/socket_io_client.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/config.dart';

class SocketService {
  Socket? _socket;
  final _storage = const FlutterSecureStorage();

Future<void> connect(String familyId, {void Function(Map)? onLocation}) async {
    final token = await _storage.read(key: 'accessToken');
    if (token == null) return;
    disconnect();
    _socket = io(AppConfig.socketUrl,
        OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).build());
    _socket!.onConnect((_) {
      _socket!.emit('family:join', familyId, (ack) {
        if (ack is Map && ack['ok'] != true) {
          // not a member or error — no silent tracking, room not joined
        }
      });
    });
    if (onLocation != null) {
      _socket!.on('family:location', (data) => onLocation(Map<String, dynamic>.from(data)));
      _socket!.on('emergency:created', (data) => onLocation({'_emergency': data}));
    }
    _socket!.onDisconnect((_) {}); // auto-reconnect is built into socket_io_client
  }

void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}
