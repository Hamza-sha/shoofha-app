import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:shoofha/core/api/api_client.dart';

class RealtimeMessageEvent {
  final String eventName;
  final Map<String, dynamic> payload;

  const RealtimeMessageEvent({required this.eventName, required this.payload});
}

class RealtimeService {
  static WebSocketChannel? _channel;
  static StreamSubscription? _subscription;
  static String? _connectedAccountId;

  static final _eventController = StreamController<RealtimeMessageEvent>.broadcast();
  static Stream<RealtimeMessageEvent> get events => _eventController.stream;

  /// Optional tap for cross-cutting concerns (telemetry). Set once at app
  /// startup; receives every hub invocation (eventName, payload).
  static void Function(String eventName, Map<String, dynamic> payload)? onEvent;

  static bool get isConnected => _channel != null;

  /// Connect to .NET SignalR / ChatHub scoped to active account_id
  static Future<void> connect(String accountId) async {
    if (_connectedAccountId == accountId && _channel != null) return;

    await disconnect();

    final token = await ApiClient.getToken();
    if (token == null || token.isEmpty) return;

    final wsUri = Uri.parse('${ApiClient.wsBaseUrl}/hubs/chat?access_token=$token&account_id=$accountId');
    try {
      _channel = WebSocketChannel.connect(wsUri);
      _connectedAccountId = accountId;

      // SignalR handshaking protocol init (JSON protocol ending with record separator \u001e)
      _channel!.sink.add('{"protocol":"json","version":1}\u001e');

      _subscription = _channel!.stream.listen(
        (data) {
          _onDataReceived(data.toString());
        },
        onError: (err) {
          disconnect();
        },
        onDone: () {
          disconnect();
        },
      );
    } catch (_) {
      disconnect();
    }
  }

  static void _onDataReceived(String raw) {
    // SignalR messages are delimited by record separator ASCII 30 (\u001e)
    final parts = raw.split('\u001e');
    for (final part in parts) {
      if (part.trim().isEmpty) continue;
      try {
        final json = jsonDecode(part) as Map<String, dynamic>;
        final type = json['type'] as int?;
        if (type == 1) { // Invocation message
          final target = json['target'] as String?;
          final args = json['arguments'] as List<dynamic>?;
          if (target != null && args != null && args.isNotEmpty) {
            final payload = args.first is Map<String, dynamic>
                ? args.first as Map<String, dynamic>
                : <String, dynamic>{'data': args.first};

            _eventController.add(RealtimeMessageEvent(
              eventName: target,
              payload: payload,
            ));
            try {
              onEvent?.call(target, payload);
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
  }

  static Future<void> disconnect() async {
    _connectedAccountId = null;
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
  }
}
