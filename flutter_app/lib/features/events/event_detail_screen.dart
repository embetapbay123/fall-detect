import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../core/api_client.dart';
import '../../core/providers.dart';

class EventDetailScreen extends ConsumerStatefulWidget {
  final String eventId;
  const EventDetailScreen({super.key, required this.eventId});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _event;
  bool _loading = true;
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.dio.get('/events/${widget.eventId}');
      if (res.statusCode == 200 && mounted) {
        setState(() { _event = Map<String, dynamic>.from(res.data); _loading = false; });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm(bool confirmed) async {
    try {
      await ApiClient.dio.patch(
          '/events/${widget.eventId}?confirmed=$confirmed');
      ref.read(eventsProvider.notifier).updateEvent(widget.eventId, confirmed);
      setState(() => _event = {...?_event, 'confirmed': confirmed});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(confirmed ? '✅ Đã xác nhận té ngã' : '❌ Đã đánh dấu là sai'),
          backgroundColor: confirmed ? Colors.green : Colors.orange,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Lỗi khi cập nhật')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_event == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Event Detail')),
        body: const Center(child: Text('Không tìm thấy sự kiện')),
      );
    }

    final confirmed = _event!['confirmed'];
    final dateTime  = DateTime.tryParse(_event!['detected_at'] ?? '')?.toLocal();
    final formatted = dateTime != null
        ? DateFormat('dd/MM/yyyy  HH:mm:ss').format(dateTime)
        : 'N/A';
    final confidence = ((_event!['confidence'] ?? 0.0) * 100).toStringAsFixed(0);
    final snapshot = List<Map<String, dynamic>>.from(_event!['snapshot'] ?? []);

    Color statusColor = confirmed == null
        ? Colors.orange
        : (confirmed == true ? Colors.green : Colors.red);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA), // Light Grey background (MedTech)
      appBar: AppBar(
        title: const Text('Chi Tiết Sự Kiện',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1A73E8), // Medical Blue
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tab,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.info_outline), text: 'Thông tin'),
            Tab(icon: Icon(Icons.show_chart), text: 'Snapshot'),
          ],
        ),
      ),
      body: TabBarView(controller: _tab, children: [
        // ── INFO TAB ──────────────────────────────────────────
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            // Status Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: statusColor.withOpacity(0.5)),
              ),
              child: Row(children: [
                Icon(
                  confirmed == null
                      ? Icons.hourglass_empty
                      : (confirmed == true ? Icons.check_circle : Icons.cancel),
                  color: statusColor,
                  size: 40,
                ),
                const SizedBox(width: 16),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    confirmed == null
                        ? 'Chờ xác nhận'
                        : (confirmed == true ? 'Té ngã thật' : 'Báo động sai'),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: statusColor),
                  ),
                  Text('Độ tin cậy: $confidence%',
                      style: const TextStyle(color: Colors.grey)),
                ]),
              ]),
            ),
            const SizedBox(height: 16),

            // Info Grid
            _InfoRow('🆔 ID', _event!['id'] ?? ''),
            _InfoRow('📡 Thiết bị', _event!['device_id'] ?? ''),
            _InfoRow('🕐 Thời gian', formatted),
            _InfoRow('📊 Điểm dữ liệu', '${snapshot.length} mẫu (${(snapshot.length / 50).toStringAsFixed(1)}s)'),
            const SizedBox(height: 24),

            // Action Buttons
            if (confirmed == null) ...[
              const Text('Xác nhận sự kiện này:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _confirm(true),
                    icon: const Icon(Icons.check),
                    label: const Text('Té ngã thật'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _confirm(false),
                    icon: const Icon(Icons.cancel),
                    label: const Text('Báo động sai'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ]),
            ] else ...[
              ElevatedButton.icon(
                onPressed: () => _confirm(confirmed != true),
                icon: const Icon(Icons.edit),
                label: const Text('Đổi trạng thái'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
          ]),
        ),

        // ── SNAPSHOT CHART TAB ────────────────────────────────
        snapshot.isEmpty
            ? const Center(child: Text('Không có dữ liệu snapshot'))
            : _SnapshotChart(snapshot: snapshot),
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label, value;
  const _InfoRow(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(color: Colors.grey)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(fontWeight: FontWeight.w500)),
        ),
      ],
    ),
  );
}

class _SnapshotChart extends StatelessWidget {
  final List<Map<String, dynamic>> snapshot;
  const _SnapshotChart({required this.snapshot});

  List<FlSpot> _spots(String key) => snapshot
      .asMap()
      .entries
      .map((e) => FlSpot(e.key.toDouble(), (e.value[key] as num?)?.toDouble() ?? 0))
      .toList();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        _ChartCard('Acceleration Magnitude (g)', _spots('amag'),
            color: Colors.deepOrange, minY: 0, maxY: 5),
        const SizedBox(height: 12),
        _ChartCard('AngleX (°)', _spots('angleX'),
            color: Colors.blue, minY: -90, maxY: 90),
        const SizedBox(height: 12),
        _ChartCard('AngleY (°)', _spots('angleY'),
            color: Colors.purple, minY: -90, maxY: 90),
        const SizedBox(height: 12),
        _ChartCard('AccX (g)', _spots('accX'),
            color: Colors.teal, minY: -2, maxY: 2),
      ]),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final List<FlSpot> spots;
  final Color color;
  final double minY, maxY;
  const _ChartCard(this.title, this.spots,
      {required this.color, required this.minY, required this.maxY});

  @override
  Widget build(BuildContext context) => Container(
    height: 180,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: TextStyle(
              fontWeight: FontWeight.bold, fontSize: 12, color: color)),
      const SizedBox(height: 8),
      Expanded(
        child: spots.isEmpty
            ? const Center(child: Text('No data'))
            : LineChart(LineChartData(
                minY: minY,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: Colors.grey.shade200, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: color,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: color.withOpacity(0.1),
                    ),
                  ),
                ],
              )),
      ),
    ]),
  );
}
