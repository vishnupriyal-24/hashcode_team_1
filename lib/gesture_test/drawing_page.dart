// lib/gesture_test/drawing_page.dart
import 'dart:isolate';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../fast_path/fast_classifier.dart';
import '../worker/worker.dart' as worker_lib;
import 'dart:ui';


class DrawingPage extends StatefulWidget {
  @override
  _DrawingPageState createState() => _DrawingPageState();
}

class _DrawingPageState extends State<DrawingPage> {
  Map<int, List<Offset>> strokes = {}; // pointerId -> list of points
  FastClassifier classifier = FastClassifier();
  SendPort? workerSendPort;
  ReceivePort? mainPort;
  int seqNo = 0;
  bool stressCpu = false;
  List<int> latencies = []; // microseconds samples

  @override
  void initState() {
    super.initState();
    _startWorker();
  }

  @override
  void dispose() {
    mainPort?.close();
    super.dispose();
  }

  Future<void> _startWorker() async {
    mainPort = ReceivePort();
    await Isolate.spawn(worker_lib.workerEntry, mainPort!.sendPort);
    mainPort!.listen((message) {
      if (message is SendPort) {
        workerSendPort = message;
      } else if (message is Map && message.containsKey('seq')) {
        // example response from worker; for now we just print it
        // You can use message['seq'] and message['result'] to update UI
        // (Here we don't change strokes when worker returns).
        // Keep this simple for now.
        // print('Worker replied seq=${message['seq']} result=${message['result']}');
      }
    });
  }

  void _simulateCpuLoad() {
    // Simple CPU-bound loop to simulate heavy load. Runs in main isolate intentionally.
    final rnd = Random();
    int work = 0;
    for (int i = 0; i < 2000000; i++) {
      work ^= rnd.nextInt(1 << 16);
    }
    // ignore result; purpose is to create jank if on UI thread
    print('cpu work done $work');
  }

  void _onPointerEvent(PointerEvent event) {
    final t0 = DateTime.now().microsecondsSinceEpoch;

    // If stress toggle on, simulate CPU work to make UI janky so we can see difference
    if (stressCpu) _simulateCpuLoad();

    // Fast classifier heuristic: if returns true -> apply locally as fast path
    final isFast = classifier.isLatencyCritical(event);
    if (isFast) {
      _applyEventLocally(event);
      // measure input->paint: schedule after frame rendered
      SchedulerBinding.instance!.addPostFrameCallback((_) {
        final t1 = DateTime.now().microsecondsSinceEpoch;
        final delta = t1 - t0;
        latencies.add(delta);
        if (latencies.length >= 50) {
          // print some stats occasionally
          latencies.sort();
          final p50 = latencies[(latencies.length * .5).floor()];
          final p95 = latencies[(latencies.length * .95).floor()];
          print('samples=${latencies.length} p50=${p50}us p95=${p95}us');
          latencies.clear();
        }
      });
    } else {
      // Heavy path -> send to worker isolate
      final currentSeq = seqNo++;
      if (workerSendPort != null) {
        workerSendPort!.send({
          'seq': currentSeq,
          'type': 'pointer',
          'event': {
            'time': t0,
            'kind': event.runtimeType.toString(),
            'x': event.position.dx,
            'y': event.position.dy,
            'pointer': event.pointer,
            'delta': event.delta.distance
          }
        });
      } else {
        // worker not ready; fallback to local handling
        _applyEventLocally(event);
      }
    }
  }

  void _applyEventLocally(PointerEvent e) {
    setState(() {
      if (e is PointerDownEvent || e is PointerMoveEvent) {
        final list = strokes[e.pointer] ?? [];
        list.add(e.localPosition);
        strokes[e.pointer] = list;
      } else if (e is PointerUpEvent || e is PointerCancelEvent) {
        // finish stroke - leave it in map or remove pointer entry
        // we'll keep it for now
      }
    });
  }

  void _clearCanvas() {
    setState(() {
      strokes.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Listener(
            onPointerDown: _onPointerEvent,
            onPointerMove: _onPointerEvent,
            onPointerUp: _onPointerEvent,
            onPointerCancel: _onPointerEvent,
            child: Container(
              color: Colors.white,
              child: CustomPaint(
                painter: _StrokePainter(strokes),
                child: Container(),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            ElevatedButton(onPressed: _clearCanvas, child: Text('Clear')),
            Row(children: [
              Text('Stress CPU'),
              Switch(
                value: stressCpu,
                onChanged: (v) => setState(() => stressCpu = v),
              ),
            ]),
            ElevatedButton(
                onPressed: () {
                  // log a few frames sample
                  print('Manual sample triggered');
                },
                child: Text('Sample')),
          ],
        ),
      ],
    );
  }
}

class _StrokePainter extends CustomPainter {
  final Map<int, List<Offset>> strokes;
  _StrokePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var s in strokes.values) {
      if (s.length > 1) {
        for (int i = 0; i < s.length - 1; i++) {
          canvas.drawLine(s[i], s[i + 1], paint);
        }
      } else if (s.length == 1) {
        canvas.drawPoints(PointMode.points, s, paint);

      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

