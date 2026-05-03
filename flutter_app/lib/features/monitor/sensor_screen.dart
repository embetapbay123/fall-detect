import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/providers.dart';

class SensorScreen extends ConsumerStatefulWidget {
  const SensorScreen({super.key});
  @override
  ConsumerState<SensorScreen> createState() => _SensorScreenState();
}

class _SensorScreenState extends ConsumerState<SensorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  // Rolling history for chart (last 100 points)
  final List<double> _amagHistory   = [];
  final List<double> _angleXHistory = [];
  final List<double> _angleYHistory = [];
  static const int _maxPoints = 100;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    // Activate sensor WebSocket
    Future.microtask(() => ref.read(wsSensorProvider));
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _updateHistory(Map<String, dynamic>? data) {
    if (data == null) return;
    _addToHistory(_amagHistory, (data['amag'] as num?)?.toDouble() ?? 0);
    _addToHistory(_angleXHistory, (data['angleX'] as num?)?.toDouble() ?? 0);
    _addToHistory(_angleYHistory, (data['angleY'] as num?)?.toDouble() ?? 0);
  }

  void _addToHistory(List<double> list, double val) {
    list.add(val);
    if (list.length > _maxPoints) list.removeAt(0);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(sensorDataProvider);
    _updateHistory(data);

    final isConnected = data != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Sensor Monitor',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1565C0),
        bottom: TabBar(
          controller: _tab,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.bar_chart), text: 'Values'),
            Tab(icon: Icon(Icons.show_chart), text: 'Chart'),
          ],
        ),
      ),
      body: Column(children: [
        // Connection status
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          color: isConnected ? Colors.green.shade50 : Colors.grey.shade100,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            Container(
              width: 10, height: 10,
              decoration: BoxDecoration(
                color: isConnected ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              isConnected ? 'ESP32 연결됨 — 실시간 데이터 수신 중' : '데이터 대기 중...',
              style: TextStyle(
                color: isConnected ? Colors.green.shade800 : Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (isConnected) ...[
              const Spacer(),
              Text(
                '${((data['amag'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}g',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.deepOrange),
              ),
            ],
          ]),
        ),

        Expanded(
          child: TabBarView(
            controller: _tab,
            children: [
              // ── VALUES TAB ───────────────────────────────────
              _buildValuesTab(data),
              // ── CHART TAB ────────────────────────────────────
              _buildChartTab(),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildValuesTab(Map<String, dynamic>? data) {
    final amag   = (data?['amag']   as num?)?.toDouble() ?? 0.0;
    final accX   = (data?['accX']   as num?)?.toDouble() ?? 0.0;
    final accY   = (data?['accY']   as num?)?.toDouble() ?? 0.0;
    final accZ   = (data?['accZ']   as num?)?.toDouble() ?? 0.0;
    final angleX = (data?['angleX'] as num?)?.toDouble() ?? 0.0;
    final angleY = (data?['angleY'] as num?)?.toDouble() ?? 0.0;
    final temp   = (data?['temp']   as num?)?.toDouble() ?? 0.0;

    // Fall risk indicator
    bool highRisk = amag > 2.5 && angleX.abs() > 60;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        // Fall risk alert
        if (highRisk)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(children: [
              Icon(Icons.warning, color: Colors.white),
              SizedBox(width: 8),
              Text('⚠️ CẢNH BÁO: Nguy cơ té ngã cao!',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ]),
          ),

        // Amag Gauge
        _AmagGauge(amag: amag),
        const SizedBox(height: 16),

        // Grid of values
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 2.0,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            _SensorCard('AccX', accX, 'g', Icons.north,
                const Color(0xFF1E88E5), min: -2, max: 2),
            _SensorCard('AccY', accY, 'g', Icons.east,
                const Color(0xFF43A047), min: -2, max: 2),
            _SensorCard('AccZ', accZ, 'g', Icons.south,
                const Color(0xFF8E24AA), min: -2, max: 2),
            _SensorCard('AngleX', angleX, '°', Icons.rotate_right,
                const Color(0xFFE53935), min: -180, max: 180),
            _SensorCard('AngleY', angleY, '°', Icons.rotate_left,
                const Color(0xFFF4511E), min: -180, max: 180),
            _SensorCard('Temp', temp, '°C', Icons.thermostat,
                const Color(0xFF00897B), min: 0, max: 50),
          ],
        ),
      ]),
    );
  }

  Widget _buildChartTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        _LineChartCard('Acceleration Magnitude (g)', _amagHistory,
            color: Colors.deepOrange, minY: 0, maxY: 4),
        const SizedBox(height: 12),
        _LineChartCard('AngleX (°)', _angleXHistory,
            color: Colors.blue, minY: -180, maxY: 180),
        const SizedBox(height: 12),
        _LineChartCard('AngleY (°)', _angleYHistory,
            color: Colors.green, minY: -180, maxY: 180),
        const SizedBox(height: 16), // Thêm khoảng đệm cuối
      ]),
    );
  }
}

// ── Amag Gauge ────────────────────────────────────────────────
class _AmagGauge extends StatelessWidget {
  final double amag;
  const _AmagGauge({required this.amag});

  Color get _color {
    if (amag > 2.5) return Colors.red;
    if (amag > 1.5) return Colors.orange;
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    final pct = (amag / 4.0).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _color.withOpacity(0.4)),
      ),
      child: Column(children: [
        Row(children: [
          Icon(Icons.speed, color: _color),
          const SizedBox(width: 8),
          Text('Acceleration Magnitude',
              style: TextStyle(fontWeight: FontWeight.bold, color: _color)),
          const Spacer(),
          Text('${amag.toStringAsFixed(2)} g',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: _color)),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 16,
            backgroundColor: Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(_color),
          ),
        ),
        const SizedBox(height: 4),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('0g', style: TextStyle(fontSize: 10, color: Colors.grey)),
            Text('Fall threshold: 2.5g',
                style: TextStyle(fontSize: 10, color: Colors.red)),
            Text('4g', style: TextStyle(fontSize: 10, color: Colors.grey)),
          ],
        ),
      ]),
    );
  }
}

// ── Sensor Value Card ─────────────────────────────────────────
class _SensorCard extends StatelessWidget {
  final String label, unit;
  final double value, min, max;
  final IconData icon;
  final Color color;
  const _SensorCard(this.label, this.value, this.unit, this.icon, this.color,
      {required this.min, required this.max});

  @override
  Widget build(BuildContext context) {
    final pct = ((value - min) / (max - min)).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: color)),
          ]),
          Text('${value.toStringAsFixed(2)} $unit',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          LinearProgressIndicator(
            value: pct,
            minHeight: 4,
            backgroundColor: Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ],
      ),
    );
  }
}

// ── Line Chart Card ───────────────────────────────────────────
class _LineChartCard extends StatelessWidget {
  final String title;
  final List<double> data;
  final Color color;
  final double minY, maxY;
  const _LineChartCard(this.title, this.data,
      {required this.color, required this.minY, required this.maxY});

  @override
  Widget build(BuildContext context) {
    final spots = data.isEmpty
        ? [const FlSpot(0, 0)]
        : data
            .asMap()
            .entries
            .map((e) => FlSpot(e.key.toDouble(), e.value))
            .toList();

    return Container(
      height: 220, // Tăng chiều cao biểu đồ
      padding: const EdgeInsets.only(top: 12, bottom: 12, right: 20, left: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8.0),
            child: Text(title,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: LineChart(LineChartData(
              minY: minY,
              maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY > 10 ? 90 : 1, // Khoảng cách lưới: 90 độ hoặc 1g
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: Colors.grey.shade100, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 35,
                    interval: maxY > 10 ? 90 : 1, // Hiển thị nhãn mỗi 90 độ hoặc 1g
                    getTitlesWidget: (value, meta) => Text(
                      value.toInt().toString(),
                      style: TextStyle(color: color.withOpacity(0.6), fontSize: 10),
                    ),
                  ),
                ),
              ),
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
        ],
      ),
    );
  }
}
