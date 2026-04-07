// import 'dart:async';
// import 'dart:io';

// import 'package:flutter/foundation.dart';
// import 'package:flutter/material.dart';
// import 'package:camera/camera.dart';
// import 'package:flutter/services.dart';
// import 'package:google_mlkit_face_mesh_detection/google_mlkit_face_mesh_detection.dart';
// import 'package:image/image.dart' as img;

// class FaceScanScreen extends StatefulWidget {
//   @override
//   _FaceScanScreenState createState() => _FaceScanScreenState();
// }

// class _FaceScanScreenState extends State<FaceScanScreen>
//     with SingleTickerProviderStateMixin {
//   late AnimationController _controller;
//   late Animation<double> _animation;
//   List<CameraDescription> _cameras = [];
//   CameraController? cameraController;

//   bool isRecording = false;
//   int recordingSeconds = 60;
//   int currentSecond = 0;
//   double progress = 0.0;
//   Timer? timer;
//   bool isScanning = false;
//   int frameCount = 0;
//   int collectedFrames = 0;
//   int requiredFrames = 450; // about 15 seconds at 30fps
//   int faceMeshCounter=0;
//   List<FaceMeshPoint>? facePoints;
//   final FaceMeshDetector faceMeshDetector = FaceMeshDetector(
//     option: FaceMeshDetectorOptions.faceMesh,
//   );
//   List<double> greenSignal = [];

//   @override
//   void initState() {
//     super.initState();
//     SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

//     initializeCamera();

//     _controller = AnimationController(
//       vsync: this,
//       duration: Duration(seconds: 2),
//     )..repeat(reverse: true);

//     _animation = Tween<double>(
//       begin: -150,
//       end: 150,
//     ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
//   }

//   Future<void> initializeCamera() async {
//     try {
//       _cameras = await availableCameras();
//       final frontCamera = _cameras.firstWhere(
//         (camera) => camera.lensDirection == CameraLensDirection.front,
//       );

//       cameraController = CameraController(
//         frontCamera,
//         ResolutionPreset.medium,
//         enableAudio: false,
//         fps: 24,
//         imageFormatGroup: Platform.isIOS
//             ? ImageFormatGroup.bgra8888
//             : ImageFormatGroup.nv21,
//       );

//       await cameraController!.initialize();

//       setState(() {});
//     } catch (e) {
//       debugPrint('Initialize Camera error $e');
//     }
//   }

//   void startScan() async {
//     if (cameraController == null || !cameraController!.value.isInitialized) {
//       print("Camera not initialized");
//       return;
//     }
//     if (isScanning) return;
//     collectedFrames = 0;
//     progress = 0;
//     greenSignal.clear();
//     bool isProcessingFrame = false;

//     await cameraController!.startImageStream((CameraImage image) async {
//       if (isProcessingFrame || !isScanning) return;

//       frameCount++;

//       if (frameCount % 5 != 0) return;
//       isProcessingFrame = true;
//       try {
//         await processCameraFrame(image);
//       } catch (e) {
//         print("Error processing frame: $e");
//       }
//       isProcessingFrame = false;
//     });

//     isScanning = true;
//     print("Scan started");
//   }

//   void stopScan() async {
//     if (!isScanning) return;
//     await cameraController?.stopImageStream();
//     timer?.cancel();
//     isScanning = false;
//     print("Stop scan");
//   }

//   List<double> smoothSignal(List<double> signal) {
//     List<double> smooth = [];

//     for (int i = 2; i < signal.length - 2; i++) {
//       double avg =
//           (signal[i - 2] +
//               signal[i - 1] +
//               signal[i] +
//               signal[i + 1] +
//               signal[i + 2]) /
//           5;

//       smooth.add(avg);
//     }

//     return smooth;
//   }

//   List<double> normalizeSignal(List<double> signal) {
//     double mean = signal.reduce((a, b) => a + b) / signal.length;

//     return signal.map((v) => v - mean).toList();
//   }

//   void startFrameProcessing() {
//     cameraController!.startImageStream((CameraImage image) {
//       processCameraFrame(image);
//     });
//   }

//   int detectPeaks(List<double> signal) {
//     int peaks = 0;

//     for (int i = 1; i < signal.length - 1; i++) {
//       if (signal[i] > signal[i - 1] && signal[i] > signal[i + 1]) {
//         peaks++;
//       }
//     }

//     return peaks;
//   }

//   double calculateBPM(List<double> signal) {
//     int peaks = detectPeaks(signal);

//     double seconds = signal.length / 24; // fps

//     double bpm = (peaks * 60) / seconds;

//     return bpm;
//   }

//   Future<void> calculateHeartRate() async {
//     if (greenSignal.length < 150) {
//       print("Not enough signal");
//       return;
//     }

//     Map<String, double> bpm = await compute(processSignalIsolate, greenSignal);

//     print("Estimated Heart Rate: $bpm BPM");
//   }

//   Map<String, double> processSignalIsolate(List<double> signal) {
//     List<double> smooth = [];

//     for (int i = 2; i < signal.length - 2; i++) {
//       smooth.add(
//         (signal[i - 2] +
//                 signal[i - 1] +
//                 signal[i] +
//                 signal[i + 1] +
//                 signal[i + 2]) /
//             5,
//       );
//     }

//     double mean = smooth.reduce((a, b) => a + b) / smooth.length;

//     List<double> normalized = smooth.map((v) => v - mean).toList();

//     int peaks = 0;

//     for (int i = 1; i < normalized.length - 1; i++) {
//       if (normalized[i] > normalized[i - 1] &&
//           normalized[i] > normalized[i + 1]) {
//         peaks++;
//       }
//     }

//     double seconds = normalized.length / 10;

//     double bpm = (peaks * 60) / seconds;

//     return {"bpm": bpm};
//   }

//   Future<void> processCameraFrame(CameraImage image) async {
//     if (!isScanning) return;

//     collectedFrames++;

//     progress = collectedFrames / requiredFrames;

//     setState(() {});

//     if (collectedFrames >= requiredFrames) {
//       stopScan();
//       calculateHeartRate();
//       return;
//     }

//     try {
//       final WriteBuffer allBytes = WriteBuffer();
//       for (final Plane plane in image.planes) {
//         allBytes.putUint8List(plane.bytes);
//       }

//       final bytes = allBytes.done().buffer.asUint8List();

//       final inputImage = InputImage.fromBytes(
//         bytes: bytes,
//         metadata: InputImageMetadata(
//           size: Size(image.width.toDouble(), image.height.toDouble()),
//           rotation: InputImageRotation.rotation0deg,
//           format: Platform.isIOS
//               ? InputImageFormat.bgra8888
//               : InputImageFormat.nv21,
//           bytesPerRow: image.planes.first.bytesPerRow,
//         ),
//       );

//       detectFaceMesh(inputImage, image);
//     } catch (e) {
//       print("Frame processing error $e");
//     }
//   }

//   Future<void> detectFaceMesh(InputImage inputImage, CameraImage image) async {
//     faceMeshCounter++;

//     final meshes = await faceMeshDetector.processImage(inputImage);

//     if (meshes.isEmpty) return;

//     final mesh = meshes.first;

//     List<FaceMeshPoint> points = mesh.points;

//     print("Total landmarks: ${points.length}");

//     if (mounted) {
//       setState(() {});
//     }

//     extractForeheadFromMesh(image, points);
//   }

//   //   void extractRGBSignal(img.Image forehead) {
//   //     double r = 0;
//   //     double g = 0;
//   //     double b = 0;
//   //     int count =0;

//   //     for (int y = 0; y < forehead.height; y+=3) {
//   //       for (int x = 0; x < forehead.width; x+=3) {
//   //         final pixel = forehead.getPixel(x, y);

//   //         r += pixel.r.toDouble();
//   //         g += pixel.g.toDouble();
//   //         b += pixel.b.toDouble();
//   //         count ++;

//   //       }
//   //     }
//   // if(count==0) return ;
//   //     r = r / count;
//   //     g = g / count;
//   //     b = b / count;

//   //     greenSignal.add(g);
//   //     if (greenSignal.length > 300) {
//   //       print("Green value: $g");
//   //       greenSignal.removeAt(0);
//   //     }

//   //     print("RGB Signal: R=$r G=$g B=$b");
//   //     print("RGB Signal: R=$r G=$g B=$b");
//   //   }

//   void extractForeheadFromMesh(CameraImage image, List<FaceMeshPoint> points) {
//     List<int> foreheadIds = [10, 338, 297, 332, 284, 251, 389];

//     double minX = double.infinity;
//     double minY = double.infinity;
//     double maxX = 0;
//     double maxY = 0;

//     for (int id in foreheadIds) {
//       final p = points[id];

//       if (p.x < minX) minX = p.x;
//       if (p.y < minY) minY = p.y;
//       if (p.x > maxX) maxX = p.x;
//       if (p.y > maxY) maxY = p.y;
//     }

//     int left = minX.toInt();
//     int top = minY.toInt();
//     int width = (maxX - minX).toInt();
//     int height = (maxY - minY).toInt();

//     left = left.clamp(0, image.width - 1);
//     top = top.clamp(0, image.height - 1);
//     width = width.clamp(0, image.width - left);
//     height = height.clamp(0, image.height - top);

//     extractGreenSignal(image, left, top, width, height);
//   }

//   void extractGreenSignal(
//     CameraImage image,
//     int left,
//     int top,
//     int width,
//     int height,
//   ) {
//     final Plane yPlane = image.planes[0];

//     double sum = 0;
//     int count = 0;

//     for (int y = top; y < top + height; y += 2) {
//       for (int x = left; x < left + width; x += 2) {
//         int index = y * yPlane.bytesPerRow + x;

//         int pixel = yPlane.bytes[index];

//         sum += pixel;
//         count++;
//       }
//     }

//     if (count == 0) return;

//     double value = sum / count;

//     greenSignal.add(value);

//     if (greenSignal.length > 450) {
//       greenSignal.removeAt(0);
//     }
//   }
//   // So first convert it to an image package format.

//   img.Image convertCameraImage(CameraImage image) {
//     final int width = image.width;
//     final int height = image.height;

//     final img.Image imgImage = img.Image(width: width, height: height);

//     final Plane yPlane = image.planes[0];
//     final Plane uPlane = image.planes[1];
//     final Plane vPlane = image.planes[2];

//     final int yRowStride = yPlane.bytesPerRow;
//     final int uvRowStride = uPlane.bytesPerRow;
//     final int uvPixelStride = uPlane.bytesPerPixel ?? 1;

//     for (int y = 0; y < height; y++) {
//       for (int x = 0; x < width; x++) {
//         final int uvIndex = uvPixelStride * (x ~/ 2) + uvRowStride * (y ~/ 2);
//         final int index = y * yRowStride + x;

//         final int yp = yPlane.bytes[index];
//         final int up = uPlane.bytes[uvIndex];
//         final int vp = vPlane.bytes[uvIndex];

//         int r = (yp + 1.370705 * (vp - 128)).round();
//         int g = (yp - 0.337633 * (up - 128) - 0.698001 * (vp - 128)).round();
//         int b = (yp + 1.732446 * (up - 128)).round();

//         r = r.clamp(0, 255);
//         g = g.clamp(0, 255);
//         b = b.clamp(0, 255);

//         imgImage.setPixelRgb(x, y, r, g, b);
//       }
//     }

//     return imgImage;
//   }

//   @override
//   void dispose() {
//     timer?.cancel();
//     cameraController?.dispose();
//     _controller.dispose();
//     faceMeshDetector.close();
//     SystemChrome.setPreferredOrientations(DeviceOrientation.values);
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: Colors.black,

//       body: Stack(
//         fit: StackFit.expand,
//         children: [
//           /// Circular Scan Frame
//           Center(
//             child: Container(
//               width: 500,
//               height: 500,
//               decoration: BoxDecoration(
//                 shape: BoxShape.circle,
//                 border: Border.all(color: Color(0xFF22D3EE), width: 4),
//                 boxShadow: [
//                   BoxShadow(
//                     color: Color(0xFF22D3EE).withOpacity(0.6),
//                     blurRadius: 20,
//                     spreadRadius: 5,
//                   ),
//                 ],
//               ),
//               child: ClipOval(
//                 child: Stack(
//                   alignment: Alignment.center,

//                   children: [
//                     cameraController != null &&
//                             cameraController!.value.isInitialized
//                         ? ClipOval(
//                             child: Transform.scale(
//                               scale:
//                                   2 /
//                                   (cameraController!.value.aspectRatio *
//                                       MediaQuery.of(context).size.aspectRatio),
//                               child: Center(
//                                 child: Stack(
//                                   children: [
//                                     CameraPreview(cameraController!),
//                                     CustomPaint(
//                                       painter: _ForeheadGuide(
//                                         isScanning: isScanning,
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                             ),
//                           )
//                         : Container(color: Colors.black),

//                     // Dark Overlay
//                     IgnorePointer(
//                       child: CustomPaint(
//                         painter: CircleHolePainter(),
//                         size: MediaQuery.of(context).size,
//                       ),
//                     ),
//                     // AnimatedBuilder(
//                     //   animation: _animation,
//                     //   builder: (context, child) {
//                     //     return Positioned(
//                     //       top:
//                     //           MediaQuery.of(context).size.height / 2 +
//                     //           _animation.value,
//                     //       child: Container(
//                     //         width: 240,
//                     //         height: 2,
//                     //         decoration: BoxDecoration(
//                     //           gradient: LinearGradient(
//                     //             colors: [
//                     //               Colors.transparent,
//                     //               Color(0xFF22D3EE),
//                     //               Colors.transparent,
//                     //             ],
//                     //           ),
//                     //         ),
//                     //       ),
//                     //     );
//                     //   },
//                     // ),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//           Positioned(
//             top: 100,
//             left: 0,
//             right: 0,
//             child: Column(
//               children: [
//                 Text(
//                   "Scanning...",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontSize: 22,
//                     fontWeight: FontWeight.w600,
//                   ),
//                 ),
//                 SizedBox(height: 10),
//                 Text(
//                   "Keep your face steady",
//                   style: TextStyle(color: Colors.white70, fontSize: 14),
//                 ),
//               ],
//             ),
//           ),
//           // Bottom Progress
//           Positioned(
//             bottom: 120,
//             left: 0,
//             right: 0,
//             child: Column(
//               children: [
//                 SizedBox(
//                   width: 200,
//                   child: LinearProgressIndicator(
//                     value: progress,
//                     minHeight: 6,
//                     backgroundColor: Colors.white12,
//                     valueColor: AlwaysStoppedAnimation(Color(0xFF22D3EE)),
//                   ),
//                 ),
//                 SizedBox(height: 10),
//                 Text(
//                   "${(progress * 100).toInt()}%",
//                   style: TextStyle(color: Colors.white),
//                 ),
//               ],
//             ),
//           ),

//           // Cancel Button
//           Positioned(
//             bottom: 40,
//             left: 0,
//             right: 0,
//             child: TextButton(
//               onPressed: () {
//                 setState(() {
//                   startScan();
//                 });
//               },
//               child: Text(
//                 isScanning ? "Scanning..." : "Start Scan",
//                 // "Start Scan",
//                 style: TextStyle(color: Colors.white54, fontSize: 16),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// class CircleHolePainter extends CustomPainter {
//   @override
//   void paint(Canvas canvas, Size size) {
//     final overlayColor = Paint()
//       ..color = Colors.black.withOpacity(0.6)
//       ..style = PaintingStyle.fill;

//     final holePaint = Paint()..blendMode = BlendMode.clear;

//     final center = Offset(size.width / 2, size.height / 2);
//     final radius = 600.0;

//     final layer = Rect.fromLTWH(0, 0, size.width, size.height);

//     canvas.saveLayer(layer, Paint());

//     // Draw dark overlay
//     canvas.drawRect(layer, overlayColor);

//     // Cut circular hole
//     canvas.drawCircle(center, radius, holePaint);

//     canvas.restore();
//   }

//   @override
//   bool shouldRepaint(CustomPainter oldDelegate) => false;
// }

// class _ForeheadGuide extends CustomPainter {
//   final bool isScanning;
//   const _ForeheadGuide({required this.isScanning});

//   @override
//   void paint(Canvas canvas, Size size) {
//     final rect = Rect.fromCenter(
//       center: Offset(size.width / 2, size.height * 0.26),
//       width: size.width * 0.44,
//       height: size.height * 0.11,
//     );
//     final paint = Paint()
//       ..color = isScanning
//           ? const Color(0xFF22D3EE).withOpacity(0.75)
//           : Colors.white30
//       ..style = PaintingStyle.stroke
//       ..strokeWidth = 1.8;
//     canvas.drawRRect(
//       RRect.fromRectAndRadius(rect, const Radius.circular(8)),
//       paint,
//     );
//     final tp = TextPainter(
//       text: TextSpan(
//         text: 'Forehead',
//         style: TextStyle(
//           color: isScanning ? const Color(0xFF22D3EE) : Colors.white30,
//           fontSize: 10,
//         ),
//       ),
//       textDirection: TextDirection.ltr,
//     )..layout();
//     tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, rect.bottom + 4));
//   }

//   @override
//   bool shouldRepaint(_ForeheadGuide old) => old.isScanning != isScanning;
// }
