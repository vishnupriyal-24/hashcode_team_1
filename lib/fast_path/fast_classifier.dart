// lib/fast_path/fast_classifier.dart
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

class FastClassifier {
  // Very simple heuristics:
  // - single pointer and small delta for taps
  // - single pointer and continuous move with not-too-large delta -> scroll
  // These are intentionally tiny and fast (no async, no heavy work).
  bool isLatencyCritical(PointerEvent e) {
    // If pointer is unknown type, treat small pointer down as fast
    if (e is PointerDownEvent) return true; // taps are critical
    if (e is PointerMoveEvent) {
      // treat single-pointer moves of small delta as fast path (scroll/draw)
      if (e.delta.distance < 20) return true;
    }
    return false;
  }
}
