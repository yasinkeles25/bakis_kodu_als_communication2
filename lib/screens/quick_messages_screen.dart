import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

class QuickMessagesScreen extends StatefulWidget {
  const QuickMessagesScreen({super.key});

  @override
  State<QuickMessagesScreen> createState() => _QuickMessagesScreenState();
}

class _QuickMessagesScreenState extends State<QuickMessagesScreen> {
  final FlutterTts _flutterTts = FlutterTts();

  final List<Map<String, String>> _messages = [
    {'title': 'Su', 'text': 'Su içmek istiyorum.'},
    {'title': 'Yemek', 'text': 'Acıktım, yemek ister misiniz?'},
    {'title': 'Ağrı', 'text': 'Ağrım var, lütfen yardım edin.'},
    {'title': 'Tuvalet', 'text': 'Tuvalete gitmek istiyorum.'},
    {'title': 'Teşekkür', 'text': 'Teşekkür ederim, iyiyim.'},
    {'title': 'Evet', 'text': 'Evet'},
    {'title': 'Hayır', 'text': 'Hayır'},
    {'title': 'Doktor', 'text': 'Doktoru arayabilir misiniz?'},
    {'title': 'İlaç', 'text': 'İlaç saatim geldi mi?'},
    {'title': 'Uyku', 'text': 'Uyumak istiyorum.'},
  ];

  Future<void> _speak(String text) async {
    await _flutterTts.setLanguage('tr-TR');
    await _flutterTts.speak(text);
  }

  @override
  void dispose() {
    _flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hazır Mesajlar')),
      body: Padding(
        padding: const EdgeInsets.all(10),
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 3.0,
          ),
          itemCount: _messages.length,
          itemBuilder: (context, index) {
            final msg = _messages[index];
            return ElevatedButton(
              onPressed: () => _speak(msg['text']!),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade100,
                foregroundColor: Colors.black,
                textStyle: const TextStyle(fontSize: 20),
                padding: const EdgeInsets.all(10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: Text(msg['title']!, textAlign: TextAlign.center),
            );
          },
        ),
      ),
    );
  }
}