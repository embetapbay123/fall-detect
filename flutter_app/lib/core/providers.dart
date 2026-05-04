import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'ws_client.dart';

// ── Events State ──────────────────────────────────────────────
class EventsNotifier extends Notifier<List<Map<String, dynamic>>> {
  @override
  List<Map<String, dynamic>> build() {
    fetchEvents();
    return [];
  }

  Future<void> fetchEvents({int limit = 50, String? filter}) async {
    try {
      String url = '/events/?limit=$limit';
      if (filter != null && filter != 'all') url += '&confirmed=$filter';
      final response = await ApiClient.dio.get(url);
      if (response.statusCode == 200) {
        state = List<Map<String, dynamic>>.from(response.data);
      }
    } catch (_) {}
  }

  void addEvent(Map<String, dynamic> event) {
    state = [event, ...state];
  }

  void updateEvent(String id, bool confirmed) {
    state = state.map((e) => e['id'] == id ? {...e, 'confirmed': confirmed} : e).toList();
  }
}

final eventsProvider =
    NotifierProvider<EventsNotifier, List<Map<String, dynamic>>>(EventsNotifier.new);

// ── Live Sensor State ─────────────────────────────────────────
class SensorDataNotifier extends Notifier<Map<String, dynamic>?> {
  @override
  Map<String, dynamic>? build() => null;

  void update(Map<String, dynamic> data) => state = data;
}

final sensorDataProvider =
    NotifierProvider<SensorDataNotifier, Map<String, dynamic>?>(SensorDataNotifier.new);

// ── Device Status ─────────────────────────────────────────────
class DeviceStatusNotifier extends Notifier<String> {
  @override
  String build() {
    _fetch();
    return 'unknown';
  }

  Future<void> _fetch() async {
    try {
      final res = await ApiClient.dio.get('/devices/status');
      if (res.statusCode == 200 && (res.data as List).isNotEmpty) {
        state = res.data[0]['status'] ?? 'unknown';
      }
    } catch (_) {}
  }

  void setStatus(String s) => state = s;
}

final deviceStatusProvider =
    NotifierProvider<DeviceStatusNotifier, String>(DeviceStatusNotifier.new);

// ── Stats State ───────────────────────────────────────────────
class StatsNotifier extends Notifier<Map<String, dynamic>?> {
  @override
  Map<String, dynamic>? build() {
    fetchStats();
    return null;
  }

  Future<void> fetchStats({int days = 7}) async {
    try {
      final res = await ApiClient.dio.get('/events/stats?days=$days');
      if (res.statusCode == 200) state = Map<String, dynamic>.from(res.data);
    } catch (_) {}
  }
}

final statsProvider =
    NotifierProvider<StatsNotifier, Map<String, dynamic>?>(StatsNotifier.new);

// ── Emergency Contacts ────────────────────────────────────────
class ContactsNotifier extends Notifier<List<Map<String, dynamic>>> {
  @override
  List<Map<String, dynamic>> build() {
    fetch();
    return [];
  }

  Future<void> fetch() async {
    try {
      final res = await ApiClient.dio.get('/emergency-contacts/');
      if (res.statusCode == 200) {
        state = List<Map<String, dynamic>>.from(res.data);
      }
    } catch (_) {}
  }

  Future<bool> add(String name, String phone, bool sms, bool call) async {
    try {
      final res = await ApiClient.dio.post('/emergency-contacts/', data: {
        'name': name, 'phone': phone, 'sms_enabled': sms, 'call_enabled': call
      });
      if (res.statusCode == 201) { await fetch(); return true; }
    } catch (_) {}
    return false;
  }

  Future<bool> delete(int id) async {
    try {
      final res = await ApiClient.dio.delete('/emergency-contacts/$id');
      if (res.statusCode == 200) { await fetch(); return true; }
    } catch (_) {}
    return false;
  }

  Future<bool> toggle(int id, {bool? sms, bool? call}) async {
    try {
      final data = <String, dynamic>{};
      if (sms != null) data['sms_enabled'] = sms;
      if (call != null) data['call_enabled'] = call;
      final res = await ApiClient.dio.patch('/emergency-contacts/$id', data: data);
      if (res.statusCode == 200) { await fetch(); return true; }
    } catch (_) {}
    return false;
  }
}

final contactsProvider =
    NotifierProvider<ContactsNotifier, List<Map<String, dynamic>>>(ContactsNotifier.new);

// ── WebSocket Client (Events channel) ────────────────────────
final wsClientProvider = Provider<WebSocketClient>((ref) {
  final wsClient = WebSocketClient(
    onEventReceived: (data) {
      final type = data['type'];
      if (type == 'NEW_FALL_EVENT') {
        ref.read(eventsProvider.notifier).addEvent(Map<String, dynamic>.from(data['data']));
        ref.read(deviceStatusProvider.notifier).setStatus('online');
      } else if (type == 'EVENT_UPDATED') {
        ref.read(eventsProvider.notifier).updateEvent(data['id'], data['confirmed']);
      } else if (type == 'DEVICE_STATUS') {
        ref.read(deviceStatusProvider.notifier).setStatus(data['status'] ?? 'unknown');
      }
    },
  );

  SharedPreferences.getInstance().then((prefs) {
    final httpUrl = (prefs.getString('server_url') ?? 'http://192.168.1.15:8000')
        .trimRight()
        .replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse(httpUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = uri.replace(scheme: wsScheme, path: '/ws/events');
    wsClient.connect(wsUri.toString());
  });

  ref.onDispose(() => wsClient.disconnect());
  return wsClient;
});

// ── WebSocket Client (Sensor channel) ────────────────────────
final wsSensorProvider = Provider<WebSocketClient>((ref) {
  final wsClient = WebSocketClient(
    onEventReceived: (data) {
      ref.read(sensorDataProvider.notifier).update(Map<String, dynamic>.from(data));
      // Auto-update status to online when sensor data flows
      if (ref.read(deviceStatusProvider) != 'online') {
        ref.read(deviceStatusProvider.notifier).setStatus('online');
      }
    },
  );

  SharedPreferences.getInstance().then((prefs) {
    final httpUrl = (prefs.getString('server_url') ?? 'http://192.168.1.15:8000')
        .trimRight()
        .replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse(httpUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = uri.replace(scheme: wsScheme, path: '/ws/sensor');
    wsClient.connect(wsUri.toString());
  });

  ref.onDispose(() => wsClient.disconnect());
  return wsClient;
});
