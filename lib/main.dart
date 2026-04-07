import 'package:flutter/material.dart';
import 'package:health_app/screens/model/tscan_runner.dart';
import 'package:health_app/screens/video_ml/facemeshpainter.dart';
import 'package:health_app/screens/video_ml/video_ml_screen.dart';
import 'package:sizer/sizer.dart';

void main() async {
   WidgetsFlutterBinding.ensureInitialized();
debugPrint('tScan initilaize');
  await TscanRunner.init(); // loads model in background isolate
  // await Future.delayed(Duration(seconds: 5));
  debugPrint('🟢 TSCAN ready: ${TscanRunner.isLoaded}');

  // runApp(const MyApp());
  runApp(
    Sizer(
      builder: (context, orientation, deviceType) {
        return const MyApp();
      },
    ),
  );
}

class MyApp extends StatelessWidget {

  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Flutter Demo',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple)),
      home: FaceDetectScreen(),
    );
  }
}
