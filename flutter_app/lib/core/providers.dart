import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'ws_client.dart';

class EventsNotifier extends Notifier<List<Map<String, dynamic>>> {
  @override
  List<Map<String, dynamic>> build() {
    fetchEvents();
    return [];
  }

  Future<void> fetchEvents() async {
    try {
      final response = await ApiClient.dio.get('/events/');
      if (response.statusCode == 200) {
        state = List<Map<String, dynamic>>.from(response.data);
      }
    } catch (e) {
      // Handle error quietly
    }
  }

  void addEvent(Map<String, dynamic> event) {
    state = [event, ...state];
  }
}

final eventsProvider = NotifierProvider<EventsNotifier, List<Map<String, dynamic>>>(EventsNotifier.new);

final wsClientProvider = Provider<WebSocketClient>((ref) {
  final wsClient = WebSocketClient(
    onEventReceived: (data) {
      if (data['type'] == 'NEW_FALL_EVENT') {
        ref.read(eventsProvider.notifier).addEvent(data['data']);
      }
    },
  );
  
  SharedPreferences.getInstance().then((prefs) {
    final httpUrl = prefs.getString('server_url') ?? 'http://192.168.1.15:8000';
    final wsUrl = '${httpUrl.replaceFirst('http', 'ws')}/ws/events';
    wsClient.connect(wsUrl);
  });
  
  ref.onDispose(() {
    wsClient.disconnect();
  });
  
  return wsClient;
});
