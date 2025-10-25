// lib/worker/worker.dart
import 'dart:isolate';

// Entry point for the worker isolate
void workerEntry(SendPort mainSendPort) {
  final port = ReceivePort();
  // Send the SendPort for main to use to contact the worker.
  mainSendPort.send(port.sendPort);

  port.listen((message) {
    // message is expected to be a Map with 'seq' and 'event'
    if (message is Map && message.containsKey('seq')) {
      final seq = message['seq'];
      // simulate heavy compute (e.g., handwriting recognition)
      heavyComputeSim();
      // Respond back
      mainSendPort.send({'seq': seq, 'result': 'ok'});
    }
  });
}

void heavyComputeSim() {
  // Simulate a CPU-heavy operation (but still decently fast)
  int sum = 0;
  for (int i = 0; i < 2000000; i++) {
    sum += (i ^ (i << 1)) & 0xFF;
  }
}
