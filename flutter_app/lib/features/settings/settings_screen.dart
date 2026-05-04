import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:dio/dio.dart';
import '../../core/api_client.dart';
import '../../core/providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _exporting = false;

  // ── Export CSV ───────────────────────────────────────────────
  Future<void> _exportCSV() async {
    setState(() => _exporting = true);
    try {
      final response = await ApiClient.dio.get(
        '/events/export/csv?days=30',
        options: Options(responseType: ResponseType.bytes),
      );
      final dir  = await getTemporaryDirectory();
      final file = File('${dir.path}/fall_events_export.csv');
      await file.writeAsBytes(response.data);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Fall Events Export',
        text: 'Dữ liệu té ngã xuất từ hệ thống Fall Detection',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi export: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ── Change Server URL ────────────────────────────────────────
  Future<void> _editServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getString('server_url') ?? 'http://192.168.1.15:8000';
    final ctrl = TextEditingController(text: current);

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'URL',
            hintText: 'http://192.168.1.15:8000',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.link),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () async {
              final url = ctrl.text.trim();
              if (url.isNotEmpty) {
                await prefs.setString('server_url', url);
                await ApiClient.init(url);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã cập nhật URL. Vui lòng đăng nhập lại.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  // ── Logout ───────────────────────────────────────────────────
  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA), // Light Grey background (MedTech)
      appBar: AppBar(
        title: const Text('Cài Đặt',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1A73E8), // Medical Blue
      ),
      body: ListView(children: [
        // ── Emergency Contacts ──────────────────────────────
        _SectionHeader('📞 Liên Hệ Khẩn Cấp', subtitle: 'SMS & Cuộc gọi tự động khi phát hiện té ngã'),
        _EmergencyContactsList(),

        // ── Data Export ─────────────────────────────────────
        _SectionHeader('📊 Xuất Dữ Liệu'),
        ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFE8F5E9),
            child: Icon(Icons.table_chart, color: Colors.green),
          ),
          title: const Text('Xuất CSV (30 ngày gần nhất)'),
          subtitle: const Text('Chia sẻ file CSV qua email / Zalo...'),
          trailing: _exporting
              ? const SizedBox(
                  width: 24, height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.download),
          onTap: _exporting ? null : _exportCSV,
        ),

        // ── Server Config ────────────────────────────────────
        _SectionHeader('🌐 Cấu Hình Server'),
        FutureBuilder<SharedPreferences>(
          future: SharedPreferences.getInstance(),
          builder: (ctx, snap) {
            final url = snap.data?.getString('server_url') ?? '...';
            return ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE3F2FD),
                child: Icon(Icons.cloud, color: Colors.blue),
              ),
              title: const Text('Server URL'),
              subtitle: Text(url,
                  style: const TextStyle(
                      fontSize: 12, color: Colors.grey,
                      overflow: TextOverflow.ellipsis)),
              trailing: const Icon(Icons.edit),
              onTap: _editServerUrl,
            );
          },
        ),

        // ── About ────────────────────────────────────────────
        _SectionHeader('ℹ️ Thông Tin'),
        ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFE3F2FD), // Light Blue consistency
            child: Icon(Icons.info_outline, color: Color(0xFF1A73E8)),
          ),
          title: const Text('Fall Detection System'),
          subtitle: const Text('Phiên bản 2.0.0 — PBL5'),
        ),

        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ElevatedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('Đăng Xuất'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935), // Crimson Red
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ]),
    );
  }
}

// ── Section Header ────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _SectionHeader(this.title, {this.subtitle});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1A73E8))), // Medical Blue Header
      if (subtitle != null)
        Text(subtitle!,
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
    ]),
  );
}

// ── Emergency Contacts List ───────────────────────────────────
class _EmergencyContactsList extends ConsumerStatefulWidget {
  @override
  ConsumerState<_EmergencyContactsList> createState() =>
      _EmergencyContactsListState();
}

class _EmergencyContactsListState
    extends ConsumerState<_EmergencyContactsList> {

  Future<void> _showAddDialog() async {
    final nameCtrl  = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool sms  = true;
    bool call = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Thêm liên hệ khẩn cấp'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Họ tên',
                prefixIcon: Icon(Icons.person),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại (E.164)',
                hintText: '+84912345678',
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              title: const Text('Gửi SMS'),
              value: sms,
              onChanged: (v) => setS(() => sms = v!),
            ),
            CheckboxListTile(
              title: const Text('Gọi điện thoại'),
              value: call,
              onChanged: (v) => setS(() => call = v!),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () async {
                final ok = await ref.read(contactsProvider.notifier).add(
                    nameCtrl.text, phoneCtrl.text, sms, call);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? '✅ Đã thêm liên hệ' : '❌ Lỗi hoặc số đã tồn tại'),
                    backgroundColor: ok ? Colors.green : Colors.red,
                  ));
                }
              },
              child: const Text('Thêm'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactsProvider);

    return Column(children: [
      if (contacts.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: const Row(children: [
              Icon(Icons.warning_amber, color: Colors.orange),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chưa có liên hệ khẩn cấp. Khi phát hiện té ngã sẽ không có SMS/Call!',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ]),
          ),
        )
      else
        ...contacts.map((c) => ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFFFEBEE),
            child: Icon(Icons.contact_phone, color: Colors.red),
          ),
          title: Text(c['name'] ?? ''),
          subtitle: Text(c['phone'] ?? ''),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Tooltip(
              message: 'SMS',
              child: Icon(
                Icons.sms,
                color: (c['sms_enabled'] == 1 || c['sms_enabled'] == true)
                    ? Colors.green
                    : Colors.grey,
                size: 18,
              ),
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: 'Gọi điện',
              child: Icon(
                Icons.call,
                color: (c['call_enabled'] == 1 || c['call_enabled'] == true)
                    ? Colors.green
                    : Colors.grey,
                size: 18,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () async {
                final ok = await ref
                    .read(contactsProvider.notifier)
                    .delete(c['id'] as int);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'Đã xóa' : 'Lỗi xóa'),
                  ));
                }
              },
            ),
          ]),
          onTap: () async {
            // Gọi trực tiếp từ app
            final uri = Uri(scheme: 'tel', path: c['phone']);
            if (await canLaunchUrl(uri)) launchUrl(uri);
          },
        )),

      ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFE8F5E9),
          child: Icon(Icons.add, color: Colors.green),
        ),
        title: const Text('Thêm liên hệ khẩn cấp',
            style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
        onTap: _showAddDialog,
      ),
    ]);
  }
}
