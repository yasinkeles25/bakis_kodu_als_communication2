package com.example.bakis_kodu

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.util.Log
import android.graphics.Matrix // 🔥 Görüntüyü çevirmek için eklendi
import android.graphics.Bitmap // 🔥 Bitmap işlemleri için eklendi
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import androidx.camera.core.*
import androidx.camera.lifecycle.ProcessCameraProvider
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarkerResult
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.framework.image.BitmapImageBuilder
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.min

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.bakiskodu.gaze/tracker"
    private var methodChannel: MethodChannel? = null
    private lateinit var backgroundExecutor: ExecutorService
    private var faceLandmarker: FaceLandmarker? = null
    private var cameraProvider: ProcessCameraProvider? = null
    private var lastAnalysisTime = 0L

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            if (call.method == "startNativeGazeTracker") {
                if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                    startCameraAndMediaPipe()
                } else {
                    ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CAMERA), 10)
                }
                result.success(null)
            } else if (call.method == "stopNativeGazeTracker") {
                stopCameraAndMediaPipe()
                result.success(null)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        backgroundExecutor = Executors.newSingleThreadExecutor()
    }

    private fun setupFaceLandmarker() {
        val options = FaceLandmarker.FaceLandmarkerOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath("face_landmarker.task").build())
            .setRunningMode(RunningMode.LIVE_STREAM)
            .setNumFaces(1)
            .setOutputFaceBlendshapes(true)
            .setOutputFacialTransformationMatrixes(true) // Pitch için
            .setResultListener { result: FaceLandmarkerResult, _ ->
                if (result.faceLandmarks().isNotEmpty()) {
                    val landmarks = result.faceLandmarks()[0]

                    // --- X EKSENİ (İRİS) ---
                    val lInner = landmarks[133]
                    val lOuter = landmarks[33]
                    val lIris = landmarks[468]
                    val lWidth = abs(lOuter.x() - lInner.x())
                    val lIrisX = if (lWidth > 0) (lIris.x() - min(lInner.x(), lOuter.x())) / lWidth else 0.5f

                    val rInner = landmarks[362]
                    val rOuter = landmarks[263]
                    val rIris = landmarks[473]
                    val rWidth = abs(rOuter.x() - rInner.x())
                    val rIrisX = if (rWidth > 0) (rIris.x() - min(rInner.x(), rOuter.x())) / rWidth else 0.5f

                    val irisX = (lIrisX + rIrisX) / 2.0f

                    // --- Y EKSENİ (KEMİK/SOCKET) ---
                    val lBrow = landmarks[65]   
                    val lCheek = landmarks[119] 
                    val lSocketHeight = abs(lCheek.y() - lBrow.y())
                    val lSocketY = if (lSocketHeight > 0) (lIris.y() - lBrow.y()) / lSocketHeight else 0.5f

                    val rBrow = landmarks[295]  
                    val rCheek = landmarks[348] 
                    val rSocketHeight = abs(rCheek.y() - rBrow.y())
                    val rSocketY = if (rSocketHeight > 0) (rIris.y() - rBrow.y()) / rSocketHeight else 0.5f

                    val socketY = (lSocketY + rSocketY) / 2.0f

                    // --- PITCH (Kafa Eğimi) DÜZELTİLDİ ---
                    var pitch = 0.0f
                    if (result.facialTransformationMatrixes().isPresent && result.facialTransformationMatrixes().get().isNotEmpty()) {
                        val matrix = result.facialTransformationMatrixes().get()[0]
                        val m32 = matrix.get(9)  // Row 2, Col 1
                        val m33 = matrix.get(10) // Row 2, Col 2
                        pitch = Math.toDegrees(atan2(m32.toDouble(), m33.toDouble())).toFloat()
                    }

                    // --- GÖZ KIRPMA EŞİĞİ ---
                    var isBlinking = false
                    if (result.faceBlendshapes().isPresent && result.faceBlendshapes().get().isNotEmpty()) {
                        val shapes = result.faceBlendshapes().get()[0]
                        val lBlink = shapes.find { it.categoryName() == "eyeBlinkLeft" }?.score() ?: 0f
                        val rBlink = shapes.find { it.categoryName() == "eyeBlinkRight" }?.score() ?: 0f
                        if (lBlink > 0.65f && rBlink > 0.65f) isBlinking = true
                    }

                    if (!irisX.isNaN() && !socketY.isNaN() && !pitch.isNaN()) {
                        runOnUiThread {
                            methodChannel?.invokeMethod("onGazeUpdated", mapOf(
                                "irisX" to irisX, 
                                "socketY" to socketY, 
                                "pitch" to pitch,
                                "blink" to isBlinking
                            ))
                        }
                    }
                }
            }
            .build()
        faceLandmarker = FaceLandmarker.createFromOptions(applicationContext, options)
    }

    private fun startCameraAndMediaPipe() {
        stopCameraAndMediaPipe()
        setupFaceLandmarker()
        val cameraProviderFuture = ProcessCameraProvider.getInstance(this)
        cameraProviderFuture.addListener({
            cameraProvider = cameraProviderFuture.get()
            val analyzer = ImageAnalysis.Builder()
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .build()
            
            analyzer.setAnalyzer(backgroundExecutor) { proxy ->
                val currentTime = System.currentTimeMillis()
                if (currentTime - lastAnalysisTime < 66) {
                    proxy.close()
                    return@setAnalyzer
                }
                lastAnalysisTime = currentTime

                val mediaImage = proxy.image
                if (mediaImage != null) {
                    try {
                        val bitmap = proxy.toBitmap()
                        
                        // 🔥 İŞTE ÇÖZÜM: Kameradan gelen yan ve ters görüntüyü düzeltiyoruz 🔥
                        val matrix = Matrix()
                        matrix.postRotate(proxy.imageInfo.rotationDegrees.toFloat())
                        // Ön kamera için ayna (mirror) efekti yapıyoruz ki sağ-sol karışmasın
                        matrix.postScale(-1f, 1f, bitmap.width / 2f, bitmap.height / 2f)
                        
                        val rotatedBitmap = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)

                        faceLandmarker?.detectAsync(BitmapImageBuilder(rotatedBitmap).build(), currentTime)
                    } catch (e: Exception) {
                        Log.e("BakisKodu", "Görüntü çevirme hatası", e)
                    }
                }
                proxy.close()
            }
            
            try {
                cameraProvider?.unbindAll()
                cameraProvider?.bindToLifecycle(this, CameraSelector.DEFAULT_FRONT_CAMERA, analyzer)
            } catch (exc: Exception) { Log.e("BakisKodu", "Kamera hatası", exc) }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun stopCameraAndMediaPipe() {
        cameraProvider?.unbindAll()
        faceLandmarker?.close()
        faceLandmarker = null
    }
}