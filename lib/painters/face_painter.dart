import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FacePainter extends CustomPainter {
  FacePainter({
    required this.faces,
    required this.imageSize,
    required this.rotation,
    required this.lensDirection,
  });

  final List<Face> faces;
  final Size imageSize; // image width & height (camera frame)
  final int rotation; // sensor orientation degrees
  final CameraLensDirection lensDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = Colors.greenAccent;

    // ML Kit gives bounding boxes in image coordinates (imageSize).
    // The preview widget might be rotated/fit differently, but the simplest robust strategy:
    //  - assume preview is filling the widget and scale bounding box coordinates accordingly.
    // For most devices this will draw correct boxes. More advanced apps compute transform using
    // preview aspect ratio, rotation and cropping. If you get misaligned boxes on some devices,
    // you can adjust using rotation and aspect calculations.

    final double scaleX = size.width / imageSize.width;
    final double scaleY = size.height / imageSize.height;

    for (final face in faces) {
      final rect = face.boundingBox;

      double left = rect.left * scaleX;
      double top = rect.top * scaleY;
      double right = rect.right * scaleX;
      double bottom = rect.bottom * scaleY;

      // Mirror for front camera
      if (lensDirection == CameraLensDirection.front) {
        final double tmpLeft = left;
        left = size.width - right;
        right = size.width - tmpLeft;
      }

      final r = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRect(r, paint);

      // draw small label
      final textPainter = TextPainter(
        text: TextSpan(
          text: 'face',
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(r.left, r.top - 14));
    }
  }

  @override
  bool shouldRepaint(covariant FacePainter oldDelegate) {
    return oldDelegate.faces != faces;
  }
}
