import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/api_client.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final prefs = await SharedPreferences.getInstance();
  final savedUrl = prefs.getString('server_url') ?? 'http://192.168.1.15:8000';
  
  await ApiClient.init(savedUrl);

  runApp(
    const ProviderScope(
      child: FallDetectionApp(),
    ),
  );
}

class FallDetectionApp extends StatelessWidget {
  const FallDetectionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fall Detection System',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.redAccent),
        useMaterial3: true,
      ),
      home: const PlaceholderScreen(), // TODO: Thay bằng GoRouter
    );
  }
}

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key});
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("PBL5 Fall Detection")),
      body: const Center(
        child: Text("App is ready for Sprint 4 features!"),
      ),
    );
  }
}
