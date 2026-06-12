import 'package:flutter/foundation.dart'; // 🔥 HATA VEREN EKSİK KÜTÜPHANE EKLENDİ!
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'dart:async';
import 'dart:io';
import 'typing_screen.dart'; // Ana ekranımızı dahil ediyoruz

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  CameraController? _cameraController;
  FaceDetector? _faceDetector;
  final FlutterTts _flutterTts = FlutterTts();
  
  bool _isProcessing = false;
  int _testStep = 0; // 0: Karşılama, 1: Dokunma, 2: Kafa, 3: Mimik, 4: Sonuç
  String _instructionText = "ALS Akıllı Asistan'a Hoş Geldiniz.\nLütfen yüzünüzün kamerada göründüğünden emin olun.";
  
  // Test Skorları (Saniyeler içinde yapılabilirse true)
  bool _canTouch = false;
  bool _canMoveHead = false;
  bool _canSmile = false;
  bool _canBlink = false;

  Timer? _stepTimer;
  int _recommendedTab = 4; // Varsayılan olarak 4'lü Pro Göz

  @override
  void initState() {
    super.initState();
    _initTts();
    _initializeCamera();
    
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: false, 
        enableClassification: true, 
        enableTracking: true, 
        performanceMode: FaceDetectorMode.fast
      ),
    );

    // 3 saniye sonra ilk teste başla
    Future.delayed(const Duration(seconds: 3), () => _startTestStep(1));
  }

  void _initTts() async {
    await _flutterTts.setLanguage('tr-TR');
    await _flutterTts.speak("Akıllı asistan başlatılıyor. Motor beceri testine geçiliyor.");
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front);
      _cameraController = CameraController(
        frontCamera, 
        ResolutionPreset.low, 
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888
      );
      await _cameraController!.initialize();
      _cameraController!.startImageStream((CameraImage image) => _processCameraImage(image));
      if (mounted) setState(() {});
    } catch (e) { print("Kamera Hatası: $e"); }
  }

  // TEST MOTORU
  void _startTestStep(int step) {
    if (!mounted) return;
    setState(() { _testStep = step; });

    if (step == 1) {
      _instructionText = "Test 1: Lütfen ekranda herhangi bir yere dokunun.";
      _flutterTts.speak("Lütfen ekrana dokunun.");
      _stepTimer = Timer(const Duration(seconds: 5), () {
        if (!_canTouch) _startTestStep(2); // Dokunamadı, geç
      });
    } 
    else if (step == 2) {
      _instructionText = "Test 2: Lütfen kafanızı hafifçe SAĞA veya SOLA çevirin.";
      _flutterTts.speak("Kafanızı sağa veya sola çevirin.");
      _stepTimer = Timer(const Duration(seconds: 5), () {
        if (!_canMoveHead) _startTestStep(3); // Çeviremedi, geç
      });
    }
    else if (step == 3) {
      _instructionText = "Test 3: Lütfen GÜLÜMSEYİN veya İKİ GÖZÜNÜZÜ SIKICA KIRPIN.";
      _flutterTts.speak("Gülümseyin veya iki gözünüzü kırpın.");
      _stepTimer = Timer(const Duration(seconds: 6), () {
        if (!_canSmile && !_canBlink) _startTestStep(4); // Yapamadı, geç
      });
    }
    else if (step == 4) {
      _analyzeResults();
    }
  }

  void _analyzeResults() async {
    String resultMessage = "";
    
    // 🔥 KARAR AĞACI (Karar Mekanizması) 🔥
    if (_canTouch) {
      // Hasta dokunabiliyorsa klavye modu idealdir
      _recommendedTab = 2; // Klavye Modu
      resultMessage = "Dokunma algılandı. Sizin için en uygun mod: Akıllı Klavye.";
    } 
    else if (_canMoveHead) {
      // Dokunamıyor ama kafa hareketleri var (Orta Evre)
      _recommendedTab = 0; // Baş Hareketleri Modu
      resultMessage = "Baş hareketi algılandı. Sizin için en uygun mod: Baş ile Yönlendirme.";
    }
    else if (_canSmile) {
      // Sadece mimik yapabiliyor (İleri Evre)
      _recommendedTab = 3; // Manuel (Acil Göz/Mimik) Modu
      resultMessage = "Mimik algılandı. Sizin için en uygun mod: Manuel İletişim.";
    }
    else {
      // Sadece göz kırpma veya göz hareketi kaldı (İleri/Son Evre)
      _recommendedTab = 5; // Yatay Göz (Karusel) Modu
      resultMessage = "Göz hareketi algılandı. En az yorucu mod olan Yatay Göz başlatılıyor.";
    }

    setState(() {
      _instructionText = "Analiz Tamamlandı!\n\n$resultMessage";
    });
    
    await _flutterTts.speak(resultMessage);
    
    // 4 saniye sonra ana ekrana otomatik geçiş yap ve sekme numarasını gönder
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => TypingScreen(initialTab: _recommendedTab)),
        );
      }
    });
  }

  // KAMERA İLE YÜZ/MİMİK ANALİZİ
  Future<void> _processCameraImage(CameraImage image) async {
    if (_faceDetector == null || _isProcessing || _testStep == 0 || _testStep == 4) return;
    _isProcessing = true; 
    try {
      final inputImage = _convertCameraImage(image);
      if (inputImage == null) { _isProcessing = false; return; }
      final faces = await _faceDetector!.processImage(inputImage);
      if (faces.isEmpty) { _isProcessing = false; return; }
      
      if (mounted) {
        final face = faces.first;
        
        // TEST 2: Kafa Hareketi
        if (_testStep == 2) {
          final double yaw = face.headEulerAngleY ?? 0;   
          if (yaw > 12 || yaw < -12) { 
            _canMoveHead = true;
            _stepTimer?.cancel();
            _flutterTts.speak("Harika.");
            _startTestStep(3);
          }
        }
        
        // TEST 3: Gülümseme veya Göz Kırpma
        if (_testStep == 3) {
          final double smileProb = face.smilingProbability ?? 0.0;
          final double leftEyeOpen = face.leftEyeOpenProbability ?? 1.0;
          final double rightEyeOpen = face.rightEyeOpenProbability ?? 1.0;

          if (smileProb > 0.6) {
            _canSmile = true;
            _stepTimer?.cancel();
            _flutterTts.speak("Harika.");
            _startTestStep(4);
          } else if (leftEyeOpen < 0.2 && rightEyeOpen < 0.2) {
            _canBlink = true;
            _stepTimer?.cancel();
            _flutterTts.speak("Harika.");
            _startTestStep(4);
          }
        }
      }
    } catch (e) { print("Yüz Tespiti Hatası: $e"); } finally { _isProcessing = false; }
  }

  InputImage? _convertCameraImage(CameraImage image) {
    if (_cameraController == null) return null;
    final WriteBuffer allBytes = WriteBuffer(); for (final Plane plane in image.planes) allBytes.putUint8List(plane.bytes);
    final bytes = allBytes.done().buffer.asUint8List();
    final InputImageRotation? rotation = InputImageRotationValue.fromRawValue(_cameraController!.description.sensorOrientation);
    final InputImageFormat? format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (rotation == null || format == null) return null;
    return InputImage.fromBytes(bytes: bytes, metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()), rotation: rotation, format: format, bytesPerRow: image.planes[0].bytesPerRow));
  }

  @override
  void dispose() {
    _stepTimer?.cancel();
    _cameraController?.stopImageStream();
    _cameraController?.dispose();
    _faceDetector?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueGrey.shade900,
      // TEST 1 İÇİN EKRANIN TAMAMINI DOKUNMATİK YAPIYORUZ
      body: GestureDetector(
        onTap: () {
          if (_testStep == 1) {
            _canTouch = true;
            _stepTimer?.cancel();
            _flutterTts.speak("Harika.");
            _startTestStep(2);
          }
        },
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Kamera Önizlemesi
              Container(
                margin: const EdgeInsets.all(20),
                width: 150, height: 200,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.blueAccent, width: 4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: _cameraController != null && _cameraController!.value.isInitialized
                      ? CameraPreview(_cameraController!)
                      : const Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
              ),
              const SizedBox(height: 30),
              
              // İlerlemeyi Gösteren Noktalar
              if (_testStep > 0 && _testStep < 4)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(3, (index) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    width: 15, height: 15,
                    decoration: BoxDecoration(
                      color: _testStep - 1 >= index ? Colors.greenAccent : Colors.grey.shade600,
                      shape: BoxShape.circle,
                    ),
                  )),
                ),
              
              const SizedBox(height: 40),
              
              // Talimat Metni
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Text(
                  _instructionText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 26, height: 1.5, fontWeight: FontWeight.bold),
                ),
              ),

              const SizedBox(height: 50),
              // Dokunma Testi İkonu
              if (_testStep == 1)
                const Icon(Icons.touch_app, size: 80, color: Colors.blueAccent),
            ],
          ),
        ),
      ),
    );
  }
}