import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

enum SessionIntegrityStatus {
  idle,
  running,
  paused,
  completed,
  abandoned,
  invalidated,
}

class ActiveSessionSnapshot {
  const ActiveSessionSnapshot({
    required this.sessionId,
    required this.targetDurationMinutes,
    required this.accumulatedSeconds,
    required this.status,
    required this.deviceId,
    required this.startedAtMs,
  });

  final String sessionId;
  final int targetDurationMinutes;
  final int accumulatedSeconds;
  final SessionIntegrityStatus status;
  final String deviceId;
  final int startedAtMs;

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'targetDurationMinutes': targetDurationMinutes,
        'accumulatedSeconds': accumulatedSeconds,
        'status': status.name,
        'deviceId': deviceId,
        'startedAtMs': startedAtMs,
      };

  factory ActiveSessionSnapshot.fromJson(Map<String, dynamic> json) {
    return ActiveSessionSnapshot(
      sessionId: json['sessionId'] as String? ?? '',
      targetDurationMinutes:
          (json['targetDurationMinutes'] as num?)?.toInt() ?? 25,
      accumulatedSeconds: (json['accumulatedSeconds'] as num?)?.toInt() ?? 0,
      status: SessionIntegrityStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => SessionIntegrityStatus.idle,
      ),
      deviceId: json['deviceId'] as String? ?? 'unknown',
      startedAtMs: (json['startedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Anti-cheat & session integrity engine:
/// - UUID sessionId idempotency key
/// - Monotonic Stopwatch elapsed time
/// - Lifecycle monitoring (>10s backgrounded -> pause/invalidate)
/// - Restart recovery via SharedPreferences
/// - Multi-device session token check
/// - Atomic Firestore transaction for idempotent XP award
class SessionIntegrityService with WidgetsBindingObserver {
  SessionIntegrityService({
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
    VoidCallback? onBackgroundViolation,
  })  : _firestore = firestore,
        _prefs = prefs,
        _onBackgroundViolation = onBackgroundViolation;

  final FirebaseFirestore? _firestore;
  final SharedPreferences? _prefs;
  final VoidCallback? _onBackgroundViolation;

  static const _storageKey = 'fp_active_session_v1';
  static const _uuid = Uuid();
  static const int maxBackgroundSeconds = 10;

  final Stopwatch _stopwatch = Stopwatch();
  DateTime? _backgroundedAt;
  bool _observing = false;

  void startObserving() {
    if (_observing) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
  }

  void stopObserving() {
    if (!_observing) return;
    WidgetsBinding.instance.removeObserver(this);
    _observing = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final bg = _backgroundedAt;
      _backgroundedAt = null;
      if (bg != null && _stopwatch.isRunning) {
        final awaySeconds = DateTime.now().difference(bg).inSeconds;
        if (awaySeconds > maxBackgroundSeconds) {
          _stopwatch.stop();
          _onBackgroundViolation?.call();
        }
      }
    }
  }

  String newSessionId() => _uuid.v4();

  Future<String> getDeviceId() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final android = await info.androidInfo;
        return android.id;
      }
      if (Platform.isIOS) {
        final ios = await info.iosInfo;
        return ios.identifierForVendor ?? 'ios-device';
      }
    } catch (_) {}
    return 'local-device';
  }

  void startStopwatch() => _stopwatch.start();
  void stopStopwatch() => _stopwatch.stop();
  void resetStopwatch() {
    _stopwatch.stop();
    _stopwatch.reset();
  }

  int get elapsedSeconds => _stopwatch.elapsed.inSeconds;

  Future<void> persistSnapshot(ActiveSessionSnapshot snapshot) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(snapshot.toJson()));
  }

  Future<ActiveSessionSnapshot?> loadSnapshot() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ActiveSessionSnapshot.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearSnapshot() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  /// Calculates XP: 10 XP per completed 5-minute interval * streak multiplier.
  static int calculateXp({
    required int durationMinutes,
    int currentStreak = 0,
  }) {
    if (durationMinutes < 5) return 0;
    final intervals = durationMinutes ~/ 5;
    final baseXp = intervals * 10;
    final multiplier = currentStreak >= 7
        ? 1.5
        : currentStreak >= 3
            ? 1.25
            : 1.0;
    return (baseXp * multiplier).round();
  }

  /// Registers this device as the active session holder for multi-device protection.
  Future<void> claimActiveDevice({
    required String uid,
    required String sessionId,
    required String deviceId,
  }) async {
    if (_firestore == null || uid.isEmpty) return;
    await _firestore
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('activeSession')
        .set({
      'sessionId': sessionId,
      'deviceId': deviceId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Completes a session idempotently using a Firestore transaction.
  /// Returns the awarded XP (0 if already processed or invalid).
  Future<int> completeSessionIdempotent({
    required String uid,
    required String sessionId,
    required int durationMinutes,
    required int elapsedSeconds,
    required String deviceId,
    required DateTime startedAt,
    int currentStreak = 0,
  }) async {
    if (_firestore == null || uid.isEmpty || sessionId.isEmpty) return 0;

    // Clock manipulation guard: elapsed monotonic seconds must be plausible
    // (at least 90% of target duration).
    final minRequiredSeconds = (durationMinutes * 60 * 0.9).floor();
    if (elapsedSeconds < minRequiredSeconds) {
      return 0;
    }

    final earnedPoints = calculateXp(
      durationMinutes: durationMinutes,
      currentStreak: currentStreak,
    );

    final sessionRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(sessionId);

    return _firestore.runTransaction<int>((tx) async {
      final existing = await tx.get(sessionRef);
      if (existing.exists) {
        // Idempotency: already recorded and rewarded.
        return 0;
      }

      tx.set(sessionRef, {
        'sessionId': sessionId,
        'uid': uid,
        'durationMinutes': durationMinutes,
        'earnedPoints': earnedPoints,
        'startedAt': Timestamp.fromDate(startedAt),
        'completedAt': FieldValue.serverTimestamp(),
        'deviceId': deviceId,
        'status': 'completed',
        'rewarded': true,
      });

      return earnedPoints;
    });
  }
}
