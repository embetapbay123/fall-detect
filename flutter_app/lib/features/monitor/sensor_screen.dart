import 'package:flutter/material.dart';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/providers.dart';

class SensorScreen extends ConsumerStatefulWidget {
  const SensorScreen({super.key});
  @override
  ConsumerState<SensorScreen> createState() => _SensorScreenState();
}

class _SensorScreenState extends ConsumerState<SensorScreen> {

  // Rolling history for charts (last 100 points)
  final List<double> _amagHistory   = [];
  final List<double> _accXHistory   = [];
  final List<double> _accYHistory   = [];
  final List<double> _accZHistory   = [];
  final List<double> _angleXHistory = [];
  final List<double> _angleYHistory = [];
  final List<double> _tempHistory   = [];
  static const int _maxPoints = 50; // Reduced for performance in side-by-side view

  @override
  void initState() {
    super.initState();
    // Activate sensor WebSocket
    Future.microtask(() => ref.read(wsSensorProvider));
  }

  bool _isAlertActive = false;

  @override
  void dispose() {
    super.dispose();
  }

  void _updateHistory(Map<String, dynamic>? data) {
    if (data == null) return;
    _addToHistory(_amagHistory,   (data['amag']   as num?)?.toDouble() ?? 0);
    _addToHistory(_accXHistory,   (data['accX']   as num?)?.toDouble() ?? 0);
    _addToHistory(_accYHistory,   (data['accY']   as num?)?.toDouble() ?? 0);
    _addToHistory(_accZHistory,   (data['accZ']   as num?)?.toDouble() ?? 0);
    _addToHistory(_angleXHistory, (data['angleX'] as num?)?.toDouble() ?? 0);
    _addToHistory(_angleYHistory, (data['angleY'] as num?)?.toDouble() ?? 0);
    _addToHistory(_tempHistory,   (data['temp']   as num?)?.toDouble() ?? 0);
  }

  void _addToHistory(List<double> list, double val) {
    list.add(val);
    if (list.length > _maxPoints) list.removeAt(0);
  }

  void _checkAlert(Map<String, dynamic>? data) {
    if (data == null) return;
    final amag = (data['amag'] as num?)?.toDouble() ?? 0.0;
    final angleX = (data['angleX'] as num?)?.toDouble() ?? 0.0;
    if (amag > 2.5 && angleX.abs() > 60 && !_isAlertActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _isAlertActive = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(sensorDataProvider);
    _updateHistory(data);
    _checkAlert(data);

    final isConnected = data != null;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF5F7FA), // Light Grey background (MedTech standard)
          appBar: AppBar(
            title: const Text('Giám sát Cảm biến',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
            backgroundColor: const Color(0xFF1A73E8), // Medical Blue
            elevation: 0,
          ),
          body: Column(children: [
            // Connection status Card
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
                ],
              ),
              child: Row(children: [
                // Blinking effect for Online status
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.2, end: 1.0),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeInOut,
                  builder: (context, value, child) {
                    return Opacity(
                      opacity: isConnected ? value : 1.0,
                      child: Container(
                        width: 12, height: 12,
                        decoration: BoxDecoration(
                          color: isConnected ? const Color(0xFF4CAF50) : const Color(0xFF9E9E9E),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  },
                  onEnd: () {}, // To make it loop, we'd need a controller. This is a simple pulse effect on update.
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isConnected ? 'Hệ thống Đang Hoạt Động (Online)' : 'Mất kết nối thiết bị (Offline)',
                    style: TextStyle(
                      color: isConnected ? const Color(0xFF4CAF50) : const Color(0xFF9E9E9E),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (isConnected)
                  const Icon(Icons.battery_charging_full, color: Color(0xFF4CAF50), size: 20),
              ]),
            ),

            Expanded(
              child: _buildMainDashboard(data),
            ),
          ]),
        ),

        // Full-screen Alert Overlay
        if (_isAlertActive)
          _buildAlertOverlay(),
      ],
    );
  }

  Widget _buildAlertOverlay() {
    return Material(
      color: Colors.transparent,
      child: Container(
        color: const Color(0xFFE53935).withOpacity(0.95), // Crimson Red with slight transparency
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 120),
              const SizedBox(height: 24),
              const Text('PHÁT HIỆN TÉ NGÃ!',
                  style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 1.0)),
              const SizedBox(height: 8),
              const Text('Vui lòng kiểm tra ngay lập tức',
                  style: TextStyle(color: Colors.white70, fontSize: 16)),
              const SizedBox(height: 60),
              ElevatedButton(
                onPressed: () {
                  // Action: Call emergency
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB71C1C), // Dark Red
                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
                  elevation: 6,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                child: const Text('GỌI NGƯỜI THÂN / CẤP CỨU', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () {
                  setState(() => _isAlertActive = false);
                },
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.15),
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                child: const Text('BỎ QUA (BÁO SAI)', style: TextStyle(fontSize: 14, color: Colors.white, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainDashboard(Map<String, dynamic>? data) {
    final amag   = (data?['amag']   as num?)?.toDouble() ?? 0.0;
    final accX   = (data?['accX']   as num?)?.toDouble() ?? 0.0;
    final accY   = (data?['accY']   as num?)?.toDouble() ?? 0.0;
    final accZ   = (data?['accZ']   as num?)?.toDouble() ?? 0.0;
    final angleX = (data?['angleX'] as num?)?.toDouble() ?? 0.0;
    final angleY = (data?['angleY'] as num?)?.toDouble() ?? 0.0;
    final temp   = (data?['temp']   as num?)?.toDouble() ?? 0.0;

    final isMobile = MediaQuery.of(context).size.width < 800;

    final parameters = [
      _ValueTile('Amag', amag, 'g'),
      _ValueTile('AccX', accX, 'g'),
      _ValueTile('AccY', accY, 'g'),
      _ValueTile('AccZ', accZ, 'g'),
      _ValueTile('AngX', angleX, '°'),
      _ValueTile('AngY', angleY, '°'),
      _ValueTile('Temp', temp, '°C'),
    ];

    final charts = [
      _LineChartCard('Total Acceleration (Amag)', _amagHistory,
          color: const Color(0xFF1A73E8), minY: 0, maxY: 4),
      const SizedBox(height: 16),
      _LineChartCard('Angle X-Axis', _angleXHistory,
          color: const Color(0xFF008080), minY: -180, maxY: 180),
      const SizedBox(height: 16),
      _LineChartCard('Angle Y-Axis', _angleYHistory,
          color: const Color(0xFF4CAF50), minY: -180, maxY: 180),
      const SizedBox(height: 16),
      _LineChartCard('Acceleration X', _accXHistory,
          color: const Color(0xFF1A73E8), minY: -2, maxY: 2),
      const SizedBox(height: 16),
      _LineChartCard('Acceleration Y', _accYHistory,
          color: const Color(0xFF008080), minY: -2, maxY: 2),
      const SizedBox(height: 16),
      _LineChartCard('Acceleration Z', _accZHistory,
          color: const Color(0xFF4CAF50), minY: -2, maxY: 2),
      const SizedBox(height: 16),
      _LineChartCard('Temperature (°C)', _tempHistory,
          color: const Color(0xFFFF9800), minY: 20, maxY: 50),
      const SizedBox(height: 32),
    ];

    if (isMobile) {
      return Column(
        children: [
          // Top: Horizontal Parameters
          Container(
            height: 85,
            margin: const EdgeInsets.only(top: 8),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: parameters.length,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) => SizedBox(width: 80, child: parameters[index]),
            ),
          ),
          // Bottom: Full Width Charts
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              physics: const BouncingScrollPhysics(),
              children: charts,
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        // LEFT: Parameters List (PC Layout)
        Container(
          width: 100,
          color: Colors.transparent,
          child: ListView.separated(
            padding: const EdgeInsets.only(left: 16, right: 8, bottom: 16),
            itemCount: parameters.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) => parameters[index],
          ),
        ),

        // RIGHT: Charts List (PC Layout)
        Expanded(
          child: Container(
            color: Colors.transparent,
            child: ListView(
              padding: const EdgeInsets.only(left: 8, right: 16, bottom: 16),
              physics: const BouncingScrollPhysics(),
              children: charts,
            ),
          ),
        ),
      ],
    );
  }
}

class _ValueTile extends StatelessWidget {
  final String label, unit;
  final double value;
  const _ValueTile(this.label, this.value, this.unit);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 4, offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF757575), fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text('${value.toStringAsFixed(1)}$unit',
              style: const TextStyle(
                fontSize: 16, 
                fontWeight: FontWeight.bold, 
                color: Color(0xFF212121),
                fontFeatures: [FontFeature.tabularFigures()], // Monospace numbers to prevent jitter
              )),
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
      height: 180, 
      padding: const EdgeInsets.only(top: 16, bottom: 12, right: 20, left: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF121212), // Very dark background for charts (ECG style)
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12.0, bottom: 12),
            child: Text(title,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70)),
          ),
          Expanded(
            child: LineChart(LineChartData(
              minY: minY,
              maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY > 10 ? 90 : 1, 
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: Colors.white.withOpacity(0.1), strokeWidth: 1), // Clean thin line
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
                    reservedSize: 32,
                    interval: maxY > 10 ? 90 : 1, 
                    getTitlesWidget: (value, meta) => Text(
                      value.toInt().toString(),
                      style: const TextStyle(color: Colors.white70, fontSize: 11, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: color,
                  barWidth: 2.5, // Smooth line
                  isStrokeCapRound: true,
                  dotData: const FlDotData(show: false), // No dots for clean look
                  belowBarData: BarAreaData(
                    show: true,
                    color: color.withOpacity(0.1), // Subtle fill below line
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

