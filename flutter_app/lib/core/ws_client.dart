import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';

class WebSocketClient {
  WebSocketChannel? _channel;
  final Function(Map<String, dynamic>) onEventReceived;

  WebSocketClient({required this.onEventReceived});

  Future<void> connect(String wsUrl) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    if (token == null) return;

    final urlWithAuth = '$wsUrl?token=$token';
    
    try {
      _channel = WebSocketChannel.connect(Uri.parse(urlWithAuth));
      _channel!.stream.listen(
        (message) {
          try {
            final data = jsonDecode(message);
            onEventReceived(data);
          } catch (e) {
            debugPrint('Error parsing WS message: $e');
          }
        },
        onError: (error) {
          debugPrint('WS Error: $error');
        },
        onDone: () {
          debugPrint('WS Closed. Reconnecting in 5 seconds...');
          Future.delayed(const Duration(seconds: 5), () => connect(wsUrl));
        },
      );
    } catch (e) {
      debugPrint('WS Connection Error: $e');
    }
  }

  void disconnect() {
    _channel?.sink.close();
  }
}
