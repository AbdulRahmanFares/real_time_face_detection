import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pytorch_lite/pytorch_lite.dart';

class ObjectDetectionPage extends StatefulWidget {
  final File imageFile;

  const ObjectDetectionPage({super.key, required this.imageFile});

  @override
  State<ObjectDetectionPage> createState() => _ObjectDetectionPageState();
}

class _ObjectDetectionPageState extends State<ObjectDetectionPage> {
  ModelObjectDetection? _model;
  List<ResultObjectDetection>? _results;
  File? imageFile;

  @override
  void initState() {
    super.initState();
    imageFile = widget.imageFile;
    _loadModel();
  }

  Future<void> _loadModel() async {
    debugPrint("📦 Loading YOLOv8 model...");
    try {
      _model = await PytorchLite.loadObjectDetectionModel(
        "assets/models/best.torchscript",
        5,
        640,
        640,
        labelPath: "assets/labels_objectDetection.txt",
        objectDetectionModelType: ObjectDetectionModelType.yolov8,
      );
      debugPrint("✅ Model loaded successfully!");
      _runDetection();
    } catch (e) {
      debugPrint("❌ Failed to load model: $e");
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Model load failed: $e")));
      }
    }
  }

  Future<void> _runDetection() async {
    if (_model == null) return;

    try {
      final imageBytes = await imageFile?.readAsBytes();
      final results = await _model!.getImagePrediction(
        imageBytes!,
        minimumScore: 0.6,
        iOUThreshold: 0.6,
      );

      setState(() {
        _results = results;
      });

      for (var e in results) {
        debugPrint(
          "Class: ${e.className}, "
          "Score: ${e.score}, "
          "Rect: ${e.rect}",
        );
      }
    } catch (e) {
      debugPrint("Error during detection: $e");
    }
  }

  Future<Size> _getImageSize(File imageFile) async {
    final completer = Completer<Size>();
    final image = Image.file(imageFile);
    image.image
        .resolve(const ImageConfiguration())
        .addListener(
          ImageStreamListener((ImageInfo info, _) {
            completer.complete(
              Size(info.image.width.toDouble(), info.image.height.toDouble()),
            );
          }),
        );
    return completer.future;
  }

  Color _getClassColor(String className) {
    switch (className.toLowerCase()) {
      case 'face':
        return Colors.blue.withValues(alpha: 0.7);
      case 'helmet':
        return Colors.green.withValues(alpha: 0.7);
      case 'vest':
        return Colors.orange.withValues(alpha: 0.7);
      case 'person':
        return Colors.purple.withValues(alpha: 0.7);
      default:
        return Colors.red.withValues(alpha: 0.7);
    }
  }

  Widget _buildDetectionBorder(
    ResultObjectDetection detection,
    double scale,
    Size imageSize,
  ) {
    final left = detection.rect.left * imageSize.width * scale;
    final top = detection.rect.top * imageSize.height * scale;
    final width = detection.rect.width * imageSize.width * scale;
    final height = detection.rect.height * imageSize.height * scale;
    final boxColor = _getClassColor(detection.className ?? '');

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: boxColor, width: 3.0),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: boxColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Text(
              '${detection.className} ${(detection.score * 100).toStringAsFixed(1)}%',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("YOLOv8 Object Detection")),
      body: Column(
        children: [
          if (_results == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: SingleChildScrollView(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return FutureBuilder<Size>(
                      future: _getImageSize(imageFile!),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final imageSize = snapshot.data!;
                        final displayWidth = constraints.maxWidth;
                        final scale = displayWidth / imageSize.width;
                        final displayHeight = imageSize.height * scale;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: displayWidth,
                              height: displayHeight,
                              child: Stack(
                                children: [
                                  Image.file(
                                    imageFile!,
                                    width: displayWidth,
                                    height: displayHeight,
                                    fit: BoxFit.fill,
                                  ),
                                  ..._results!.map(
                                    (r) => _buildDetectionBorder(
                                      r,
                                      scale,
                                      imageSize,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16),
                              child: Text(
                                "Detected Objects:",
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            ..._results!.map(
                              (r) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: _getClassColor(
                                          r.className ?? '',
                                        ),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${r.className} - ${(r.score * 100).toStringAsFixed(1)}%',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
