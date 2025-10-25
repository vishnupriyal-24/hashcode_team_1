// lib/main.dart
import 'package:flutter/material.dart';
import 'gesture_test/drawing_page.dart';

void main() {
  runApp(FlutterPulseApp());
}

class FlutterPulseApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Pulse',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('FlutterPulse - Gesture Test'),
      ),
      body: Column(
        children: [
          Expanded(child: DrawingPage()),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.all(8.0),
            child: Text(
              'Use one-finger to draw. Use two fingers to test multi-touch.\nUse "Stress CPU" toggle to simulate heavy load.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
