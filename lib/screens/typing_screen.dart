import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:async';

class TypingScreen extends StatefulWidget {
  final int initialTab; 
  const TypingScreen({super.key, this.initialTab = 0}); 

  @override
  State<TypingScreen> createState() => _TypingScreenState();
}

class _TypingScreenState extends State<TypingScreen> {
  static const platform = MethodChannel('com.bakiskodu.gaze/tracker');

  CameraController? _cameraController;
  FaceDetector? _faceDetector;
  final FlutterTts _flutterTts = FlutterTts();
  
  bool _isCameraReady = false;
  bool _isProcessing = false; 
  late int _currentTab; 

  DateTime _lastActionTime = DateTime.now(); 
  DateTime? _hoverStartTime;
  int _hoverIndex = -1;
  double _dwellProgress = 0.0; 

  final List<String> _messages = ['Su içmek istiyorum', 'Ağrım var', 'Yemek yemek', 'Teşekkür ederim', 'Pozisyonumu değiştirin', 'Üşüdüm / Terledim'];
  int _scannedIndex = 0;
  Timer? _scanTimer;
  String _typedText = "";
  String _currentWord = "";
  List<String> _predictions = ["su", "merhaba", "evet"];
  final List<String> _keyboardKeys = ['A','B','C','Ç','D','E','F','G','Ğ','H','I','İ','J','K','L','M','N','O','Ö','P','R','S','Ş','T','U','Ü','V','Y','Z',' ','SİL','OKU'];
  final List<String> _dictionary = ["su", "istiyorum", "evet", "hayır", "merhaba", "ağrım", "var", "yardım"];
  
  int _urgentIndex = 0; 
  final List<String> _urgentMessages = ['Nefes\nAlamıyorum', 'Çok Ağrım\nVar', 'Lavabo\nİhtiyacım', 'Pozisyonumu\nDeğiştirin'];
  
  final List<String> _proGazeMessages = ['Su İstiyorum', 'Ağrım Var', 'Yemek İstiyorum', 'Yardım Edin'];

  double _displayX = 0.5; 
  double _displayY = 0.5;
  double _smoothedNormX = 0.5;
  double _smoothedNormY = 0.5;

  bool _isCalibrated = false;
  bool _isCalibrating = false;
  int _calibStep = 0;
  String _calibText = "";
  List<Offset> _tempSamples = [];
  
  Offset _tl = const Offset(0.3, 0.3); 
  Offset _tr = const Offset(0.7, 0.3); 
  Offset _br = const Offset(0.7, 0.7); 
  Offset _bl = const Offset(0.3, 0.7); 

  @override
  void initState() {
    super.initState();
    _currentTab = widget.initialTab; 
    _initTts();
    
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(enableContours: false, enableClassification: true, enableTracking: true, performanceMode: FaceDetectorMode.fast),
    );

    if (_currentTab == 4) {
      _isCameraReady = false;
      Future.delayed(const Duration(milliseconds: 600), () {
        try { platform.invokeMethod('startNativeGazeTracker'); } catch (e) {}
      });
    } else {
      _initializeCamera();
    }

    platform.setMethodCallHandler((call) async {
      if (call.method == "onGazeUpdated") {
        if (_currentTab != 4) return; 
        
        final Map<dynamic, dynamic> args = call.arguments;
        double rawX = args['socketY'] ?? 0.5; 
        double rawY = args['irisX'] ?? 0.5;   
        bool blink = args['blink'] ?? false;

        if (rawX.isNaN || rawY.isNaN) return;

        if (_isCalibrating) {
          _tempSamples.add(Offset(rawX, rawY));
          if (_tempSamples.length > 30) _tempSamples.removeAt(0);
          return; 
        }

        if (!_isCalibrated) return;

        bool canAction = DateTime.now().difference(_lastActionTime).inMilliseconds > 1000;

        double leftAvgX = (_tl.dx + _bl.dx) / 2.0;
        double rightAvgX = (_tr.dx + _br.dx) / 2.0;
        double topAvgY = (_tl.dy + _tr.dy) / 2.0;
        double bottomAvgY = (_bl.dy + _br.dy) / 2.0;

        double rangeX = rightAvgX - leftAvgX;
        double rangeY = bottomAvgY - topAvgY;

        double normX = 0.5;
        double normY = 0.5;

        if (rangeX.abs() > 0.001) normX = (rawX - leftAvgX) / rangeX;
        if (rangeY.abs() > 0.001) normY = (rawY - topAvgY) / rangeY;

        normX = normX.clamp(0.0, 1.0);
        normY = normY.clamp(0.0, 1.0);

        setState(() {
          // Pürüzsüz orijinal yumuşatma katsayıların
          _smoothedNormX = (_smoothedNormX * 0.7) + (normX * 0.3);
          _smoothedNormY = (_smoothedNormY * 0.7) + (normY * 0.3);

          // ==========================================
          // 🔥 4'LÜ PRO GÖZ MODU (ORİJİNAL KODUN) 🔥
          // ==========================================
          int col = _smoothedNormX < 0.5 ? 0 : 1;
          int row = _smoothedNormY < 0.5 ? 0 : 1;

          int newProHover = (row * 2) + col;

          _displayX = (col == 0) ? 0.25 : 0.75;
          _displayY = (row == 0) ? 0.25 : 0.75;

          if (newProHover != _hoverIndex) {
            _hoverIndex = newProHover;
            _hoverStartTime = DateTime.now();
            _dwellProgress = 0.0;
          } else {
            final elapsed = DateTime.now().difference(_hoverStartTime!).inMilliseconds;
            _dwellProgress = (elapsed / 1500.0).clamp(0.0, 1.0); 
            
            if ((blink || _dwellProgress >= 1.0) && canAction) {
              _flutterTts.speak(_proGazeMessages[_hoverIndex]);
              _hoverIndex = -1;
              _dwellProgress = 0.0;
              _lastActionTime = DateTime.now();
            }
          }
        });
      }
    });
  }

  Future<void> _initializeCamera() async {
    if (_currentTab == 4) {
      setState(() => _isCameraReady = false);
      return;
    }
    try {
      if (_cameraController != null) {
        await _cameraController!.dispose();
        _cameraController = null;
      }
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front);
      _cameraController = CameraController(frontCamera, ResolutionPreset.medium, enableAudio: false, imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888);
      await _cameraController!.initialize();
      _cameraController!.startImageStream((CameraImage image) => _processCameraImage(image));
      if (mounted) setState(() => _isCameraReady = true);
    } catch (e) { print("Kamera Hatası: $e"); }
  }

  Future<void> _startCalibration() async {
    setState(() {
      _isCalibrating = true;
      _isCalibrated = false;
    });
    await _flutterTts.speak("Kalibrasyon başladı. Kırmızı noktaya bakın.");
    await Future.delayed(const Duration(seconds: 2));
    await _recordPoint(0, "Sol üst");
    await _recordPoint(1, "Sağ üst");
    await _recordPoint(2, "Sağ alt");
    await _recordPoint(3, "Sol alt");
    setState(() { _isCalibrating = false; _isCalibrated = true; });
    await _flutterTts.speak("Hazır.");
  }

  Future<void> _recordPoint(int step, String name) async {
    setState(() { _calibStep = step; _calibText = "$name\nköşeye odaklanın."; });
    _flutterTts.speak(name);
    _tempSamples.clear();
    await Future.delayed(const Duration(milliseconds: 1500));
    _tempSamples.clear();
    await Future.delayed(const Duration(milliseconds: 1000));
    if (_tempSamples.isNotEmpty) {
      double avgX = _tempSamples.map((e) => e.dx).reduce((a, b) => a + b) / _tempSamples.length;
      double avgY = _tempSamples.map((e) => e.dy).reduce((a, b) => a + b) / _tempSamples.length;
      Offset result = Offset(avgX, avgY);
      if (step == 0) _tl = result; if (step == 1) _tr = result; if (step == 2) _br = result; if (step == 3) _bl = result;
    }
    _flutterTts.speak("Tamam.");
    await Future.delayed(const Duration(milliseconds: 400));
  }

  void _initTts() async { await _flutterTts.setLanguage('tr-TR'); }
  void _startScanning() { _scanTimer?.cancel(); _scanTimer = Timer.periodic(const Duration(milliseconds: 1500), (timer) { if (mounted) setState(() => _scannedIndex = (_scannedIndex + 1) % _messages.length); }); }
  void _stopScanning() => _scanTimer?.cancel();

  Future<void> _processCameraImage(CameraImage image) async {
    if (_currentTab == 4 || _faceDetector == null || _isProcessing) return;
    _isProcessing = true; 
    try {
      final inputImage = _convertCameraImage(image);
      if (inputImage == null) { _isProcessing = false; return; }
      final faces = await _faceDetector!.processImage(inputImage);
      if (faces.isEmpty) { _isProcessing = false; return; }
      
      if (mounted) {
        final face = faces.first;
        final double pitch = face.headEulerAngleX ?? 0;
        final double yaw = face.headEulerAngleY ?? 0;   
        final double leftEyeOpen = face.leftEyeOpenProbability ?? 1.0;
        final double rightEyeOpen = face.rightEyeOpenProbability ?? 1.0;

        bool canAction = DateTime.now().difference(_lastActionTime).inMilliseconds > 1000;

        if (_currentTab == 3 && canAction) {
          if (leftEyeOpen < 0.2 && rightEyeOpen < 0.2) { _lastActionTime = DateTime.now(); _onItemClicked(_urgentIndex); } 
          else if (rightEyeOpen < 0.2 && leftEyeOpen > 0.6) { _lastActionTime = DateTime.now(); setState(() => _urgentIndex = (_urgentIndex + 1) % _urgentMessages.length); } 
          else if (leftEyeOpen < 0.2 && rightEyeOpen > 0.6) { _lastActionTime = DateTime.now(); setState(() => _urgentIndex = (_urgentIndex - 1) < 0 ? _urgentMessages.length - 1 : _urgentIndex - 1); }
          _isProcessing = false; return; 
        }

        if (_currentTab == 1 && canAction) {
          if (leftEyeOpen < 0.2 || rightEyeOpen < 0.2) { _lastActionTime = DateTime.now(); _onItemClicked(_scannedIndex); _stopScanning(); Future.delayed(const Duration(seconds: 3), () { if (_currentTab == 1 && mounted) _startScanning(); }); }
          _isProcessing = false; return;
        }

        if (!canAction) { _isProcessing = false; return; }
        
        int newHover = -1;
        if (_currentTab == 0) { 
          int row = 1; 
          
          if (pitch > 10) row = 0; 
          else if (pitch < -4) row = 2; 
          else row = 1;

          int col = 0;
          if (yaw > 8) col = 0; 
          else if (yaw < -8) col = 1; 
          else col = _hoverIndex == -1 ? 0 : _hoverIndex % 2; 

          newHover = (row * 2) + col;
          newHover = newHover.clamp(0, 5); 
        } 
        else if (_currentTab == 2) { 
          int row = ((20 - pitch) / 40 * 5).floor().clamp(0, 4); int col = ((20 - yaw) / 40 * 8).floor().clamp(0, 7);
          if (row == 0) { if (col < 3) newHover = 0; else if (col < 5) newHover = 1; else newHover = 2; } 
          else { newHover = 3 + ((row - 1) * 8) + col; }
        }

        if (newHover != -1) {
          if (newHover != _hoverIndex) {
            _hoverIndex = newHover; 
            _hoverStartTime = DateTime.now(); 
            _dwellProgress = 0.0;
          } else {
            final elapsed = DateTime.now().difference(_hoverStartTime!).inMilliseconds;
            _dwellProgress = (elapsed / 1500.0).clamp(0.0, 1.0);
            if (_dwellProgress >= 1.0) { _onItemClicked(_hoverIndex); _hoverIndex = -1; _dwellProgress = 0.0; _lastActionTime = DateTime.now(); }
          }
        } else { _hoverIndex = -1; _dwellProgress = 0.0; }
        setState(() {});
      }
    } catch (e) { print("Hata: $e"); } finally { _isProcessing = false; }
  }

  void _onItemClicked(int index) async {
    if (_currentTab == 0 || _currentTab == 1) { await _flutterTts.speak(_messages[index]); } 
    else if (_currentTab == 3) { await _flutterTts.speak(_urgentMessages[index].replaceAll('\n', ' ')); }
    else if (_currentTab == 2) { 
      if (index >= 0 && index <= 2) {
        if (_predictions[index].isNotEmpty) { _typedText = _typedText.substring(0, _typedText.length - _currentWord.length); _typedText += "${_predictions[index]} "; _currentWord = ""; }
      } else {
        int keyIdx = index - 3; String key = _keyboardKeys[keyIdx];
        if (key == 'SİL') { if (_typedText.isNotEmpty) { _typedText = _typedText.substring(0, _typedText.length - 1); var parts = _typedText.split(' '); _currentWord = parts.isNotEmpty ? parts.last : ""; } } 
        else if (key == 'OKU') { await _flutterTts.speak(_typedText); } 
        else if (key == ' ') { _typedText += " "; _currentWord = ""; } 
        else { _typedText += key; _currentWord += key; }
      }
      _updatePredictions();
    }
  }

  void _updatePredictions() {
    if (_currentWord.isEmpty) { _predictions = ["su", "merhaba", "evet"]; } 
    else { _predictions = _dictionary.where((w) => w.startsWith(_currentWord.toLowerCase())).take(3).toList(); while(_predictions.length < 3) { _predictions.add(""); } }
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
  void dispose() { _scanTimer?.cancel(); _cameraController?.dispose(); _faceDetector?.close(); _flutterTts.stop(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ALS Pro İletişim', style: TextStyle(fontWeight: FontWeight.bold))),
      body: Column(
        children: [
          if (_currentTab != 4)
            SizedBox(
              height: 120, width: double.infinity,
              child: _isCameraReady && _cameraController != null ? CameraPreview(_cameraController!) : const Center(child: CircularProgressIndicator()),
            ),
          Expanded(
            child: Container(
              color: Colors.blueGrey.shade50, padding: const EdgeInsets.all(8),
              child: _currentTab == 0 ? _buildDwellGrid() 
                   : _currentTab == 1 ? _buildScannerList() 
                   : _currentTab == 2 ? _buildSmartKeyboard() 
                   : _currentTab == 3 ? _buildUrgentEyeGrid()
                   : _buildProGazeScreen(), 
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentTab, 
        selectedItemColor: Colors.blue.shade800, 
        unselectedItemColor: Colors.grey, 
        type: BottomNavigationBarType.fixed, 
        selectedFontSize: 12,
        unselectedFontSize: 10,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.grid_view), label: 'Baş'), 
          BottomNavigationBarItem(icon: Icon(Icons.remove_red_eye), label: 'Oto Göz'), 
          BottomNavigationBarItem(icon: Icon(Icons.keyboard), label: 'Klavye'), 
          BottomNavigationBarItem(icon: Icon(Icons.warning), label: 'Mimik (Acil)'), 
          BottomNavigationBarItem(icon: Icon(Icons.apps), label: '4\'lü Göz'), 
        ],
        onTap: (index) async {
          if (index == _currentTab) return;
          
          if (index == 4) {
            if (_cameraController != null) {
              try {
                if (_cameraController!.value.isStreamingImages) {
                  await _cameraController!.stopImageStream();
                }
              } catch (e) {}
              await _cameraController!.dispose();
              _cameraController = null;
            }
            
            setState(() { 
              _currentTab = index; 
              _isCameraReady = false;
              _hoverIndex = -1; 
              _dwellProgress = 0.0; 
            });
            _stopScanning();
            
            await Future.delayed(const Duration(milliseconds: 800)); 
            
            try { await platform.invokeMethod('startNativeGazeTracker'); } catch (e) {}
          } else { 
            try { await platform.invokeMethod('stopNativeGazeTracker'); } catch (e) {}
            
            setState(() { 
              _currentTab = index; 
              _hoverIndex = -1; 
              _dwellProgress = 0.0; 
            });
            if (index == 1) { _scannedIndex = 0; _startScanning(); } else { _stopScanning(); }
            
            await Future.delayed(const Duration(milliseconds: 800)); 
            
            await _initializeCamera();
          }
        },
      ),
    );
  }

  Widget _buildProGazeScreen() {
    return LayoutBuilder(
      builder: (context, constraints) {
        double width = constraints.maxWidth; double height = constraints.maxHeight;
        if (width.isInfinite || width.isNaN) width = 300.0; if (height.isInfinite || height.isNaN) height = 500.0;
        return Stack(
          children: [
            Column(
              children: [
                Expanded(child: Row(children: [ _buildProGazeButton(0, Colors.blue), _buildProGazeButton(1, Colors.red) ])),
                Expanded(child: Row(children: [ _buildProGazeButton(2, Colors.orange), _buildProGazeButton(3, Colors.green) ])),
              ],
            ),
            if (!_isCalibrating && _isCalibrated)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 100), curve: Curves.easeInOut,
                left: (_displayX * width).clamp(0.0, width - 30.0) - 15, top: (_displayY * height).clamp(0.0, height - 30.0) - 15,
                child: Container(width: 30, height: 30, decoration: BoxDecoration(color: Colors.red.withOpacity(0.9), shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)])),
              ),

            if (!_isCalibrated && !_isCalibrating)
              Container(
                color: Colors.black.withOpacity(0.7),
                child: Center(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.api, size: 32),
                    label: const Text("Göz Takibini Başlat", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))
                    ),
                    onPressed: _startCalibration,
                  ),
                ),
              ),

            if (_isCalibrating)
              Container(
                color: Colors.black.withOpacity(0.85),
                child: Stack(
                  children: [
                    Center(child: Text(_calibText, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold))),
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 400),
                      alignment: _calibStep == 0 ? const Alignment(-0.8, -0.8) : _calibStep == 1 ? const Alignment(0.8, -0.8) : _calibStep == 2 ? const Alignment(0.8, 0.8) : const Alignment(-0.8, 0.8),
                      child: Padding(padding: const EdgeInsets.all(25.0), child: Container(width: 45, height: 45, decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.red, blurRadius: 25, spreadRadius: 6)]))),
                    )
                  ],
                ),
              ),
            if (_isCalibrated && !_isCalibrating)
              Positioned(
                bottom: 10, right: 10,
                child: FloatingActionButton.extended(backgroundColor: Colors.blueGrey.withOpacity(0.8), elevation: 0, onPressed: _startCalibration, icon: const Icon(Icons.refresh, color: Colors.white), label: const Text("Yeniden Kalibre Et", style: TextStyle(color: Colors.white))),
              )
          ],
        );
      }
    );
  }

  Widget _buildProGazeButton(int index, Color color) {
    bool isHovered = _hoverIndex == index; double safeDwell = _dwellProgress.isNaN || _dwellProgress.isInfinite ? 0.0 : _dwellProgress.clamp(0.0, 1.0);
    return Expanded(child: Container(margin: const EdgeInsets.all(8.0), child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Stack(children: [Container(decoration: BoxDecoration(color: Colors.white, border: Border.all(color: isHovered ? color : Colors.grey.shade300, width: isHovered ? 5 : 2), borderRadius: BorderRadius.circular(15)), alignment: Alignment.center, child: Text(_proGazeMessages[index], textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.black87))), if (isHovered && safeDwell > 0) Positioned.fill(child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: safeDwell, heightFactor: 1.0, child: Container(color: color.withOpacity(0.4)))))]))));
  }

  Widget _buildDwellButton({required int index, required String text, required Color color, double fontSize = 20}) { bool isHovered = _hoverIndex == index; double safeDwell = _dwellProgress.isNaN || _dwellProgress.isInfinite ? 0.0 : _dwellProgress.clamp(0.0, 1.0); return ClipRRect(borderRadius: BorderRadius.circular(10), child: Stack(children: [Container(decoration: BoxDecoration(color: Colors.white, border: Border.all(color: isHovered ? Colors.blue : Colors.grey.shade300, width: isHovered ? 3 : 1), borderRadius: BorderRadius.circular(10)), alignment: Alignment.center, child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold, color: Colors.black87))), if (isHovered && safeDwell > 0) Positioned.fill(child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: safeDwell, heightFactor: 1.0, child: Container(color: color.withOpacity(0.5)))))])); }
  Widget _buildDwellGrid() { return Column(children: [const Padding(padding: EdgeInsets.only(bottom: 8.0), child: Text("Mesaja 1.5 sn sabit bakın.", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue))), Expanded(child: GridView.builder(physics: const NeverScrollableScrollPhysics(), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.2), itemCount: _messages.length, itemBuilder: (context, index) => _buildDwellButton(index: index, text: _messages[index], color: Colors.green)))]); }
  Widget _buildScannerList() { return ListView.builder(itemCount: _messages.length, itemBuilder: (context, index) { bool isScanned = _scannedIndex == index; return Container(margin: const EdgeInsets.symmetric(vertical: 6), padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: isScanned ? Colors.orange.shade300 : Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: isScanned ? Colors.orange : Colors.grey.shade300, width: 2)), child: Text(_messages[index], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))); }); }
  Widget _buildSmartKeyboard() { return Column(children: [Container(width: double.infinity, height: 60, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.grey.shade400)), alignment: Alignment.centerLeft, child: Text(_typedText.isEmpty ? "Buraya yazın..." : _typedText, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))), const SizedBox(height: 10), Row(children: List.generate(3, (index) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: SizedBox(height: 50, child: _buildDwellButton(index: index, text: _predictions[index], color: Colors.orange, fontSize: 18)))))), const SizedBox(height: 10), Expanded(child: GridView.builder(physics: const NeverScrollableScrollPhysics(), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8, crossAxisSpacing: 4, mainAxisSpacing: 4, childAspectRatio: 0.8), itemCount: _keyboardKeys.length, itemBuilder: (context, index) => _buildDwellButton(index: index + 3, text: _keyboardKeys[index], color: Colors.blue, fontSize: 16)))]); }
  
  Widget _buildUrgentEyeGrid() { 
    return Column(children: [
      Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.red.shade100, borderRadius: BorderRadius.circular(10)), child: const Text("KAFAYI OYNATMAYIN\n1. Sağ Göz Kırp (Sonraki)\n2. Sol Göz Kırp (Önceki)\n3. İki Gözü Kırp (SEÇ)", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 16))), 
      const SizedBox(height: 10), 
      Expanded(
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(), 
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.0), 
          itemCount: _urgentMessages.length, 
          itemBuilder: (context, index) { 
            bool isActive = _urgentIndex == index; 
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300), 
              decoration: BoxDecoration(color: isActive ? Colors.red.shade600 : Colors.white, borderRadius: BorderRadius.circular(15), boxShadow: isActive ? [const BoxShadow(color: Colors.red, blurRadius: 10, spreadRadius: 2)] : [], border: Border.all(color: isActive ? Colors.red.shade900 : Colors.grey.shade400, width: isActive ? 4 : 2)), 
              alignment: Alignment.center, padding: const EdgeInsets.all(5), 
              child: Text(_urgentMessages[index], textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: isActive ? Colors.white : Colors.black87)) 
            ); 
          }
        )
      )
    ]); 
  }
}