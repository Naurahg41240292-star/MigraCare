import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

import 'firebase_options.dart';
import 'screens/auth/splash.dart';
import 'screens/alarm_screen.dart';
import 'services/notifikasi_service.dart';
import 'services/satusehat_service.dart'; // TAMBAHAN: import service

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Firebase App Check
  await FirebaseAppCheck.instance.activate(
    androidProvider: AndroidProvider.debug,
  );

  await NotificationService.instance.init();
  await NotificationService.instance.requestPermissions();

  NotificationService.instance.onTapNotification = (response) {
    _handleNotificationTap(response.payload);
  };

  final launchDetails = await NotificationService.instance.getLaunchDetails();

  if (launchDetails != null && launchDetails.payload != null) {
    Future.delayed(const Duration(milliseconds: 500), () {
      _handleNotificationTap(launchDetails.payload);
    });
  }

  // === TAMBAHAN: aktifkan mock server untuk demo tugas ===
  // Pakai ini saat mau demo ke dosen tanpa kredensial real SatuSehat.
  // Untuk device fisik (bukan emulator), ganti baseUrl ke IP LAN PC-mu,
  // contoh: 'http://192.168.1.10:3000/api/satusehat'
  // Comment baris ini kalau mau balik ke real SatuSehat.
  SatuSehatService.useMockServer(
    baseUrl: 'http://10.0.2.2:3000/api/satusehat',
  );

  runApp(const MigracareApp());
}

void _handleNotificationTap(String? payload) {
  if (payload == null || payload.isEmpty) return;

  final context = navigatorKey.currentContext;
  if (context == null) return;

  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => AlarmScreen(payload: payload)));
}

class MigracareApp extends StatelessWidget {
  const MigracareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Migracare',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6B4A2B)),
        scaffoldBackgroundColor: const Color(0xFFFAF4EA),
      ),
      home: const SplashScreen(),
    );
  }
}