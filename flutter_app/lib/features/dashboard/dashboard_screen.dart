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
      backgroundColor: const Color(0xFFF5F7FA), // Light Grey background (MedTech)
      appBar: AppBar(
        title: const Text('Bảng Điều Khiển (Dashboard)',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1A73E8), // Medical Blue
        elevation: 0,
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
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.2, end: 1.0),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeInOut,
                builder: (context, value, child) {
                  return Opacity(
                    opacity: isOnline ? value : 1.0,
                    child: Container(
                      width: 12, height: 12,
                      decoration: BoxDecoration(
                        color: isOnline ? const Color(0xFF4CAF50) : const Color(0xFF9E9E9E),
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 12),
              Text(
                'ESP32: ${isOnline ? 'ONLINE' : 'OFFLINE'}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isOnline ? const Color(0xFF4CAF50) : const Color(0xFF9E9E9E),
                ),
              ),
              const SizedBox(width: 24), // Fixed spacing instead of Spacer for scrollable view
              const Icon(Icons.sensors, size: 18, color: Color(0xFF1A73E8)),
              const SizedBox(width: 6),
              const Text('WebSocket Active',
                  style: TextStyle(fontSize: 13, color: Color(0xFF757575), fontWeight: FontWeight.w500)),
            ]),
          ),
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
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: _statusColor(confirmed).withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                        color: Colors.white,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: _statusColor(confirmed).withOpacity(0.15),
                            child: Icon(_statusIcon(confirmed),
                                color: _statusColor(confirmed)),
                          ),
                          title: Text(
                            formatted,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text('Thiết bị: ${event['device_id']}', 
                                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(
                                  '📊 Tin cậy: ${((event['confidence'] ?? 0) * 100).toStringAsFixed(0)}%  •  ${_statusLabel(confirmed)}',
                                  style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right, color: Colors.grey),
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _StatCard('Tổng số', '${stats['total'] ?? 0}', Icons.assessment_outlined, const Color(0xFF1A73E8)),
          const SizedBox(width: 8),
          _StatCard('Té ngã', '${stats['confirmed'] ?? 0}', Icons.warning_amber_rounded, const Color(0xFFE53935)),
          const SizedBox(width: 8),
          _StatCard('Báo sai', '${stats['false_alarm'] ?? 0}', Icons.info_outline, const Color(0xFFFF9800)),
          const SizedBox(width: 8),
          _StatCard('7 ngày qua', '${stats['total'] ?? 0}', Icons.calendar_today_outlined, const Color(0xFF009688)),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _StatCard(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    color: Color(0xFF212121), 
                    fontSize: 18, 
                    fontWeight: FontWeight.bold, 
                    fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(height: 2),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF757575), fontSize: 9, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}


