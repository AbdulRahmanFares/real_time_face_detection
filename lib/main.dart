import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:real_time_face_detection/object_detection_page.dart';
import 'package:real_time_face_detection/painters/face_painter.dart';

late final List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Realtime Face Detection',
      theme: ThemeData.dark(),
      home: CameraFacePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class CameraFacePage extends StatefulWidget {
  const CameraFacePage({super.key});
  @override
  State<CameraFacePage> createState() => _CameraFacePageState();
}

class _CameraFacePageState extends State<CameraFacePage>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _isDetectorBusy = false;
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      enableLandmarks: false,
      enableContours: false,
      minFaceSize: 0.1,
      enableTracking: false,
    ),
  );

  List<Face> _faces = [];
  Size? _cameraImageSize;
  CameraLensDirection _cameraLensDirection = CameraLensDirection.front;
  File? _imageFile;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  Future<void> _startCamera() async {
    final CameraDescription selectedCamera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _cameraLensDirection = selectedCamera.lensDirection;

    _controller = CameraController(
      selectedCamera,
      ResolutionPreset.medium,
      imageFormatGroup: ImageFormatGroup.yuv420,
      enableAudio: false,
    );

    try {
      await _controller!.initialize();
      if (!mounted) return;
      setState(() {});
      _startImageStream();
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  Future<void> _switchCamera() async {
    if (cameras.isEmpty) return;

    // Toggle between front and back
    final newLensDirection = _cameraLensDirection == CameraLensDirection.front
        ? CameraLensDirection.back
        : CameraLensDirection.front;

    final newCamera = cameras.firstWhere(
      (c) => c.lensDirection == newLensDirection,
      orElse: () => cameras.first,
    );

    // Stop current stream
    await _controller?.stopImageStream();
    await _controller?.dispose();

    // Create new controller
    _controller = CameraController(
      newCamera,
      ResolutionPreset.medium,
      imageFormatGroup: ImageFormatGroup.yuv420,
      enableAudio: false,
    );

    try {
      await _controller!.initialize();
      _cameraLensDirection = newCamera.lensDirection;
      if (!mounted) return;
      setState(() {});
      _startImageStream();
    } catch (e) {
      debugPrint('Switch camera error: $e');
    }
  }

  void _startImageStream() {
    if (_controller == null) return;
    try {
      _controller!.startImageStream((CameraImage image) async {
        if (_isDetectorBusy) return;
        _isDetectorBusy = true;

        try {
          final inputImage = _cameraImageToInputImage(image, _controller!);
          final faces = await _faceDetector.processImage(inputImage);
          if (mounted) {
            // set last image size for scaling overlay
            _cameraImageSize = Size(
              image.width.toDouble(),
              image.height.toDouble(),
            );
            setState(() {
              _faces = faces;
            });
          }
        } catch (e) {
          debugPrint('Error processing camera frame: $e');
        } finally {
          _isDetectorBusy = false;
        }
      });
    } catch (e) {
      debugPrint('startImageStream error: $e');
    }
  }

  // Convert CameraImage to InputImage (ML Kit)
  InputImage _cameraImageToInputImage(
    CameraImage image,
    CameraController controller,
  ) {
    // combine planes
    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    // rotation (sensor orientation)
    final int rotation = controller.description.sensorOrientation;
    final InputImageRotation imageRotation =
        InputImageRotationValue.fromRawValue(rotation) ??
        InputImageRotation.rotation0deg;

    // image format
    final InputImageFormat inputFormat =
        InputImageFormatValue.fromRawValue(image.format.raw) ??
        InputImageFormat.nv21;

    final InputImageMetadata metadata = InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: imageRotation,
      format: inputFormat,
      bytesPerRow: image.planes.isNotEmpty ? image.planes[0].bytesPerRow : 0,
    );

    return InputImage.fromBytes(bytes: bytes, metadata: metadata);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.stopImageStream().catchError((_) {});
    _controller?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  Future<void> _showResultDialog({required String message}) async {
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Result'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _startImageStream();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _stopCamera() async {
    try {
      await _controller?.stopImageStream();
    } catch (_) {
      // ignore errors stopping stream
    }
    try {
      await _controller?.dispose();
      _controller = null;
    } catch (_) {
      // ignore errors disposing
    }
  }

  Future<void> _takePictureAndCheck() async {
    if (_controller == null || !_controller!.value.isInitialized) return;

    try {
      // Pause stream because camera.takePicture may conflict on some devices
      await _controller!.stopImageStream();
    } catch (_) {}

    late final XFile file;
    try {
      file = await _controller!.takePicture();
    } catch (e) {
      debugPrint('takePicture error: $e');
      // resume stream
      _startImageStream();
      return;
    }

    // Run face detection on saved file
    final inputImage = InputImage.fromFilePath(file.path);
    final faces = await _faceDetector.processImage(inputImage);

    if (faces.isEmpty) {
      _showResultDialog(message: "No face is detected, please retake again.");
    } else if (faces.length > 1) {
      _showResultDialog(
        message: "More than one face is detected, please retake again.",
      );
    } else {
      // Stop and dispose the camera before navigating
      await _stopCamera();

      setState(() {
        _imageFile = File(file.path);
      });
      debugPrint("_imageFile set to: ${_imageFile!.path}");

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ObjectDetectionPage(imageFile: _imageFile!),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final preview = CameraPreview(_controller!);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          preview,
          if (_cameraImageSize != null)
            CustomPaint(
              // Painter that draws face bounding boxes on top of camera preview
              painter: FacePainter(
                faces: _faces,
                imageSize: _cameraImageSize!,
                rotation: _controller!.description.sensorOrientation,
                lensDirection: _cameraLensDirection,
              ),
            ),
          Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FloatingActionButton(
                  heroTag: 'switchCam',
                  mini: true,
                  onPressed: _switchCamera,
                  child: const Icon(Icons.cameraswitch),
                ),
                const SizedBox(width: 20),
                FloatingActionButton(
                  heroTag: 'takePic',
                  onPressed: _takePictureAndCheck,
                  child: const Icon(Icons.camera_alt),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
