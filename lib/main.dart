import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

void main() {
  runApp(const MyApp());
}

// ---------------- Fast Gesture Classifier ----------------
class FastGestureClassifier {
  static const double tapThreshold = 5.0;
  static const int tapTimeThreshold = 200;

  Offset? _startPosition;
  int? _startTime;

  void startGesture(Offset position) {
    _startPosition = position;
    _startTime = DateTime.now().millisecondsSinceEpoch;
  }

  String classifyGesture(Offset currentPosition) {
    if (_startPosition == null || _startTime == null) return "unknown";

    final distance = (currentPosition - _startPosition!).distance;
    final duration =
        DateTime.now().millisecondsSinceEpoch - _startTime!;

    if (distance <= tapThreshold && duration <= tapTimeThreshold) return "tap";
    if (distance > tapThreshold) return "scroll";

    return "unknown";
  }

  void endGesture() {
    _startPosition = null;
    _startTime = null;
  }
}

// ---------------- Main App ----------------
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RAW vs OPTIMIZED Latency Demo',
      theme: ThemeData.dark(),
      home: const StressTestPage(),
    );
  }
}

// ---------------- Stress Test Page ----------------
class StressTestPage extends StatefulWidget {
  const StressTestPage({super.key});

  @override
  State<StressTestPage> createState() => _StressTestPageState();
}

class _StressTestPageState extends State<StressTestPage>
    with SingleTickerProviderStateMixin {
  final List<Offset> _points = [];
  late AnimationController _animationController;
  final FastGestureClassifier _classifier = FastGestureClassifier();

  // Latency Measurement
  final List<int> _rawLatency = [];
  final List<int> _optimizedLatency = [];
  static const int maxSamples = 8;

  // Mode Toggle
  bool _isRawMode = true;

  // GPU stress spheres
  final int numSpheres = 200;
  final List<double> rotationSpeeds = [];
  final List<double> phaseOffsets = [];

  // Event Isolate
  late Isolate _eventIsolate;
  late SendPort _eventSendPort;
  int _sequenceCounter = 0;
  final Map<int, dynamic> _pendingResults = {};
  int _lastAppliedSeq = -1;

  // Debounce
  int _lastUpdateTime = 0;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();

    for (int i = 0; i < numSpheres; i++) {
      rotationSpeeds.add(math.Random().nextDouble() * 3 + 0.5);
      phaseOffsets.add(math.Random().nextDouble() * 2 * math.pi);
    }

    Future.delayed(Duration.zero, _startEventIsolate);
      _loadMnistModel();

  }

  void _recordLatency(int durationMicroseconds, bool optimized) {
    setState(() {
      final durationMs = (durationMicroseconds / 1000).round();
      final targetList = optimized ? _optimizedLatency : _rawLatency;
      targetList.insert(0, durationMs);
      if (targetList.length > maxSamples) targetList.removeLast();
    });
  }

  void _toggleMode() {
    setState(() {
      _isRawMode = !_isRawMode;
      _points.clear();
      _rawLatency.clear();
      _optimizedLatency.clear();
      _lastAppliedSeq = -1;
    });
  }
  Future<void> _loadMnistModel() async {
  try {
    final interpreter = await Interpreter.fromAsset('mnist.tflite');
    print("✅ MNIST model loaded successfully!");
    interpreter.close();
  } catch (e) {
    print("❌ Failed to load MNIST model: $e");
  }
}


  @override
  void dispose() {
    _animationController.dispose();
    _eventIsolate.kill(priority: Isolate.immediate);
    super.dispose();
  }

  // ---------------- Event Isolate ----------------
  Future<void> _startEventIsolate() async {
    final receivePort = ReceivePort();
    _eventIsolate =
        await Isolate.spawn(_eventIsolateEntry, receivePort.sendPort);

    _eventSendPort = await receivePort.first;
    receivePort.listen(_handleEventIsolateMessage);
  }

  static void _eventIsolateEntry(SendPort mainSendPort) {
    final port = ReceivePort();
    mainSendPort.send(port.sendPort);

    port.listen((message) {
      final seq = message['seq'];
      final data = message['data'];

      // Heavy task in Event Isolate
      final result = _heavyGestureRecognition(data);

      mainSendPort.send({'seq': seq, 'result': result});
    });
  }

  static String _heavyGestureRecognition(dynamic data) {
    int counter = 0;
    for (int i = 0; i < 1000000; i++) { // very heavy CPU loop
      for (int j = 0; j < 5; j++) {
        counter += (i + j) % 7;
      }
    }
    return "recognized_${data['type']}";
  }

  void _handleEventIsolateMessage(dynamic message) {
    final seq = message['seq'];
    final result = message['result'];
    _pendingResults[seq] = result;

    while (_pendingResults.containsKey(_lastAppliedSeq + 1)) {
      final res = _pendingResults.remove(_lastAppliedSeq + 1);
      _applyGestureResult(res);
      _lastAppliedSeq++;
    }
  }

  void _applyGestureResult(dynamic result) {
    print("Event Isolate result applied: $result");
  }

  void _sendGestureToEventIsolate(dynamic gestureData) {
    final seq = _sequenceCounter++;
    _eventSendPort.send({'seq': seq, 'data': gestureData});
  }

  // Simulate extra heavy drawing for RAW mode
  void _simulateHeavyDrawing() {
    for (int i = 0; i < 500; i++) {
      for (int j = 0; j < 500; j++) {
        math.sqrt(i * j * math.Random().nextDouble());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('RAW vs OPTIMIZED Latency Demo'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Stack(
        children: [
          // GPU Stress Animation
          Positioned(
            top: 50,
            right: 50,
            child: SizedBox(
              width: 350,
              height: 350,
              child: Extreme3DAnimation(
                controller: _animationController,
                numSpheres: numSpheres,
                rotationSpeeds: rotationSpeeds,
                phaseOffsets: phaseOffsets,
              ),
            ),
          ),

          // Drawing Layer
          GestureDetector(
            onPanStart: (details) {
              _classifier.startGesture(details.localPosition);
            },
            onPanUpdate: (details) {
              int now = DateTime.now().millisecondsSinceEpoch;
              if (now - _lastUpdateTime < 16) return; // ~60fps
              _lastUpdateTime = now;

              final stopwatch = Stopwatch()..start();
              String gesture = _classifier.classifyGesture(details.localPosition);
              if (gesture != "scroll") return;

              RenderBox renderBox = context.findRenderObject() as RenderBox;
              final point = renderBox.globalToLocal(details.globalPosition);

              setState(() {
                _points.add(point);
                if (_points.length > 50) _points.removeAt(0);
              });

              if (_isRawMode) {
                // ---------------- RAW BLOCKING ----------------
                _heavyGestureRecognition({'type': gesture});
                _simulateHeavyDrawing(); // extra heavy drawing loops
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  stopwatch.stop();
                  _recordLatency(stopwatch.elapsedMicroseconds, false);
                });
              } else {
                // ---------------- OPTIMIZED ----------------
                _sendGestureToEventIsolate({'type': gesture, 'point': point.toString()});
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  stopwatch.stop();
                  _recordLatency(stopwatch.elapsedMicroseconds, true);
                });
              }
            },
            onPanEnd: (details) => _classifier.endGesture(),
            onTapDown: (details) {
              _classifier.startGesture(details.localPosition);
              String gesture = _classifier.classifyGesture(details.localPosition);
              if (gesture == "tap") print("FastClassifier detected tap instantly!");
              _sendGestureToEventIsolate({'type': gesture});
              _classifier.endGesture();
            },
            child: RepaintBoundary(
              child: CustomPaint(
                painter: ExtremeDrawingPainter(_points),
                child: Container(color: Colors.transparent),
              ),
            ),
          ),

          // Latency Display
          Positioned(
            bottom: 20,
            left: 20,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Latency Comparison (ms):',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'RAW (blocking):',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  ..._rawLatency.map((ms) => Text(
                        '${ms.toString().padLeft(3)} ms',
                        style: const TextStyle(
                            color: Colors.redAccent, fontFamily: 'monospace'),
                      )),
                  const SizedBox(height: 5),
                  const Text(
                    'OPTIMIZED (Isolate):',
                    style: TextStyle(color: Colors.lightGreenAccent),
                  ),
                  ..._optimizedLatency.map((ms) => Text(
                        '${ms.toString().padLeft(3)} ms',
                        style: const TextStyle(
                            color: Colors.lightGreenAccent, fontFamily: 'monospace'),
                      )),
                ],
              ),
            ),
          ),

          // Mode Toggle Button
          Positioned(
            top: 20,
            left: 20,
            child: ElevatedButton(
              onPressed: _toggleMode,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _isRawMode ? Colors.red.shade900 : Colors.green.shade700,
                foregroundColor: Colors.white,
              ),
              child:
                  Text(_isRawMode ? 'Mode: RAW (Blocking)' : 'Mode: OPTIMIZED (Async)'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Extreme 3D Animation ----------------
class Extreme3DAnimation extends StatelessWidget {
  final AnimationController controller;
  final int numSpheres;
  final List<double> rotationSpeeds;
  final List<double> phaseOffsets;

  const Extreme3DAnimation({
    required this.controller,
    required this.numSpheres,
    required this.rotationSpeeds,
    required this.phaseOffsets,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..setEntry(3, 2, 0.003),
          child: Stack(
            alignment: Alignment.center,
            children: List.generate(numSpheres, (i) {
              double angle =
                  controller.value * 2 * math.pi * rotationSpeeds[i] +
                      phaseOffsets[i];
              double radius = 20 + i % 20 * 8;
              double dx = radius * math.cos(angle);
              double dy = radius * math.sin(angle);
              double size = 15 + (i % 5) * 8;
              return Transform.translate(
                offset: Offset(dx, dy),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: Colors.primaries[i % Colors.primaries.length]
                        .withOpacity(0.4),
                    shape: BoxShape.circle,
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

// ---------------- Extreme Drawing Painter ----------------
class ExtremeDrawingPainter extends CustomPainter {
  final List<Offset> points;
  ExtremeDrawingPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5;

    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != Offset.zero && points[i + 1] != Offset.zero) {
        for (int j = 0; j < 20; j++) {
          final offset1 = points[i] +
              Offset(math.sin(i * 0.1 + j) * 10, math.cos(i * 0.1 + j) * 10);
          final offset2 = points[i + 1] +
              Offset(math.sin(i * 0.1 + j) * 10, math.cos(i * 0.1 + j) * 10);
          paint.color =
              Colors.primaries[j % Colors.primaries.length].withOpacity(0.4);
          canvas.drawLine(offset1, offset2, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(ExtremeDrawingPainter oldDelegate) => true;
}

