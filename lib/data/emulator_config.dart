import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Local Firebase emulator wiring — DEBUG BUILDS ONLY, opt-in only.
///
/// Flip [enabled] to true (and set [host] to your dev machine's LAN IP —
/// physical devices can't reach `localhost`) to point this app at a local
/// `firebase emulators:start --only firestore,auth` instance instead of the
/// real v2 Firebase project. Never flipped on for release builds: guarded by
/// `kDebugMode` at the call site in main.dart regardless of this flag.
class EmulatorConfig {
  EmulatorConfig._();

  /// Set true to connect to local emulators. Must also flip back to false
  /// before shipping any build meant to talk to real Firebase.
  /// Currently false: firebase_options.dart now points at the ORIGINAL
  /// production project (unieats-2025) directly — do not flip this on at
  /// the same time, or Auth/Firestore calls would target the emulator while
  /// other native SDK calls (Storage, FCM) hit real prod.
  static const bool enabled = false;

  /// `127.0.0.1` — reachable from a physical device over USB via
  /// `adb reverse tcp:8080 tcp:8080` + `adb reverse tcp:9099 tcp:9099`
  /// (run once per debug session; see scripts/prod-export/README.md).
  /// Deliberately NOT the LAN IP: the Firestore/Auth emulators have no auth
  /// of their own, so binding them to 0.0.0.0 would expose the seeded prod
  /// PII to anyone on the same Wi-Fi. adb reverse avoids that entirely.
  static const String host = '127.0.0.1';

  static const int firestorePort = 8080;
  static const int authPort = 9099;

  /// Call once, right after `Firebase.initializeApp`, before any Firestore/
  /// Auth call is made.
  static void connectIfEnabled() {
    if (!enabled || !kDebugMode) return;
    FirebaseFirestore.instance.useFirestoreEmulator(host, firestorePort);
    FirebaseAuth.instance.useAuthEmulator(host, authPort);
    debugPrint('[EmulatorConfig] Connected to local emulators at $host (firestore:$firestorePort, auth:$authPort)');
  }
}
