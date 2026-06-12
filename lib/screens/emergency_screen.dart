import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';

class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key});

  void _sendEmergencySMS() async {
    final uri = Uri.parse('sms:05320000000?body=Acil yardım çağrısı! Lütfen beni arayın.');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _callEmergency() async {
    final uri = Uri.parse('tel:112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Acil Durum')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.warning_amber, size: 120, color: Colors.red),
            const SizedBox(height: 30),
            const Text('Acil Durum Butonu',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            const Text('Aşağıdaki butonları sadece acil durumda kullanın.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
            const SizedBox(height: 40),
            ElevatedButton.icon(
              onPressed: _sendEmergencySMS,
              icon: const Icon(Icons.message, size: 30),
              label: const Text('YAKINIMA SMS GÖNDER', style: TextStyle(fontSize: 18)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _callEmergency,
              icon: const Icon(Icons.phone, size: 30),
              label: const Text('112\'Yİ ARA', style: TextStyle(fontSize: 18)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}