import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  String _filter = 'all'; // all | null | true | false

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(wsClientProvider); // Activate events WS
    });
  }

  Color _statusColor(dynamic confirmed) {
    if (confirmed == null) return Colors.orange;
    return confirmed == true || confirmed == 1 ? Colors.green : Colors.red;
  }

  String _statusLabel(dynamic confirmed) {
    if (confirmed == null) return 'Pending';
    return confirmed == true || confirmed == 1 ? 'Confirmed' : 'False Alarm';
  }

  IconData _statusIcon(dynamic confirmed) {
    if (confirmed == null) return Icons.hourglass_empty;
    return confirmed == true || confirmed == 1 ? Icons.check_circle : Icons.cancel;
  }

  @override
  Widget build(BuildContext context) {
    final events       = ref.watch(eventsProvider);
    final deviceStatus = ref.watch(deviceStatusProvider);
    final isOnline     = deviceStatus == 'online';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFFD32F2F),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () => ref.read(eventsProvider.notifier).fetchEvents(),
          ),
        ],
      ),
      body: Column(children: [
        // ── Device Status Bar ──────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: isOnline ? Colors.green.shade50 : Colors.red.shade50,
          child: Row(children: [
            Container(
              width: 10, height: 10,
              decoration: BoxDecoration(
                color: isOnline ? Colors.green : Colors.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'ESP32: ${deviceStatus.toUpperCase()}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isOnline ? Colors.green.shade800 : Colors.red.shade800,
              ),
            ),
            const Spacer(),
            const Icon(Icons.sensors, size: 16, color: Colors.grey),
            const SizedBox(width: 4),
            const Text('WebSocket Active',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),

        // ── Stats Summary Row ──────────────────────────────────
        _StatsSummary(),

        // ── Filter Chips ───────────────────────────────────────
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final f in [
                ('all', 'Tất cả'),
                ('null', '⏳ Pending'),
                ('true', '✅ Confirmed'),
                ('false', '❌ False Alarm'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    onSelected: (_) {
                      setState(() => _filter = f.$1);
                      ref.read(eventsProvider.notifier).fetchEvents(filter: f.$1 == 'all' ? null : f.$1);
                    },
                  ),
                ),
            ],
          ),
        ),

        // ── Event List ─────────────────────────────────────────
        Expanded(
          child: events.isEmpty
              ? const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle_outline, size: 64, color: Colors.grey),
                    SizedBox(height: 12),
                    Text('Chưa có sự kiện té ngã nào.',
                        style: TextStyle(color: Colors.grey)),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: () => ref.read(eventsProvider.notifier).fetchEvents(),
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final event    = events[index];
                      final dateTime = DateTime.tryParse(event['detected_at'] ?? '')?.toLocal();
                      final formatted = dateTime != null
                          ? DateFormat('dd/MM/yyyy HH:mm:ss').format(dateTime)
                          : 'N/A';
                      final confirmed = event['confirmed'];

                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: _statusColor(confirmed).withOpacity(0.4),
                            width: 1,
                          ),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: _statusColor(confirmed).withOpacity(0.15),
                            child: Icon(_statusIcon(confirmed),
                                color: _statusColor(confirmed)),
                          ),
                          title: Text(
                            'Thiết bị: ${event['device_id']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('🕐 $formatted'),
                              Text(
                                  '📊 ${((event['confidence'] ?? 0) * 100).toStringAsFixed(0)}%  •  ${_statusLabel(confirmed)}'),
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          isThreeLine: true,
                          onTap: () => context.push('/events/${event['id']}'),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ]),
    );
  }
}

// ── Stats Summary Widget ──────────────────────────────────────
class _StatsSummary extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider);
    if (stats == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD32F2F), Color(0xFFFF5722)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatChip('Tổng', '${stats['total'] ?? 0}', Icons.list_alt, Colors.white),
          _StatChip('Xác nhận', '${stats['confirmed'] ?? 0}', Icons.check_circle, Colors.greenAccent),
          _StatChip('Sai', '${stats['false_alarm'] ?? 0}', Icons.cancel, Colors.orangeAccent),
          _StatChip('7 ngày', '${stats['period_days'] ?? 7}d', Icons.calendar_today, Colors.white70),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _StatChip(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(height: 4),
      Text(value,
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
      Text(label,
          style: const TextStyle(color: Colors.white70, fontSize: 11)),
    ],
  );
}
