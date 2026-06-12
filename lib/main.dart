import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'screens/onboarding_screen.dart'; // 🔥 YENİ EKLENEN İÇE AKTARMA

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } catch (e) {
    print('Error initializing cameras: $e');
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ALS İletişim',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const OnboardingScreen(), // 🔥 ARTIK İLK BURASI AÇILACAK
    );
  }
}