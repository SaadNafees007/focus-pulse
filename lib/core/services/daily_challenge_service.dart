import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class DailyChallenge {
  const DailyChallenge({
    required this.dateId,
    required this.title,
    required this.description,
    required this.targetSessions,
    required this.completedSessions,
    required this.rewardXp,
    required this.claimed,
  });

  final String dateId;
  final String title;
  final String description;
  final int targetSessions;
  final int completedSessions;
  final int rewardXp;
  final bool claimed;

  bool get isCompleted => completedSessions >= targetSessions;
  double get progress =>
      targetSessions == 0 ? 0.0 : (completedSessions / targetSessions).clamp(0.0, 1.0);
}

/// Manages rotating daily challenges at `users/{uid}/dailyChallenges/{dateId}`.
class DailyChallengeService {
  DailyChallengeService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  static String todayId() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  static DailyChallenge templateForDate(String dateId) {
    final dayOfYear = DateTime.tryParse(dateId)?.day ?? 1;
    final templates = [
      (
        title: 'Double Focus Sprint',
        description: 'Complete two 25-minute focus sessions today to earn 50 bonus XP.',
        target: 2,
        xp: 50,
      ),
      (
        title: 'Deep Work Trio',
        description: 'Complete three focus sessions today to earn 75 bonus XP.',
        target: 3,
        xp: 75,
      ),
      (
        title: 'Steady Scholar',
        description: 'Complete one focused session today to earn 30 bonus XP.',
        target: 1,
        xp: 30,
      ),
    ];
    final t = templates[dayOfYear % templates.length];
    return DailyChallenge(
      dateId: dateId,
      title: t.title,
      description: t.description,
      targetSessions: t.target,
      completedSessions: 0,
      rewardXp: t.xp,
      claimed: false,
    );
  }

  Stream<DailyChallenge> watchTodayChallenge(String uid) {
    final dateId = todayId();
    final base = templateForDate(dateId);
    if (_firestore == null || uid.isEmpty) {
      return Stream.value(base);
    }

    final docRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('dailyChallenges')
        .doc(dateId);

    return docRef.snapshots().map((snap) {
      if (!snap.exists) return base;
      final data = snap.data() ?? const {};
      return DailyChallenge(
        dateId: dateId,
        title: base.title,
        description: base.description,
        targetSessions: base.targetSessions,
        completedSessions: (data['completedSessions'] as num?)?.toInt() ?? 0,
        rewardXp: base.rewardXp,
        claimed: data['claimed'] as bool? ?? false,
      );
    });
  }

  Future<void> recordCompletedSession(String uid) async {
    if (_firestore == null || uid.isEmpty) return;
    final dateId = todayId();
    final docRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('dailyChallenges')
        .doc(dateId);

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      final current = (snap.data()?['completedSessions'] as num?)?.toInt() ?? 0;
      final claimed = snap.data()?['claimed'] as bool? ?? false;
      tx.set(
        docRef,
        {
          'dateId': dateId,
          'completedSessions': current + 1,
          'claimed': claimed,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });
  }

  /// Claims the daily challenge reward idempotently. Returns awarded XP or 0.
  Future<int> claimReward(String uid) async {
    if (_firestore == null || uid.isEmpty) return 0;
    final dateId = todayId();
    final base = templateForDate(dateId);
    final docRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('dailyChallenges')
        .doc(dateId);

    return _firestore.runTransaction<int>((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) return 0;
      final data = snap.data() ?? const {};
      final completed = (data['completedSessions'] as num?)?.toInt() ?? 0;
      final claimed = data['claimed'] as bool? ?? false;
      if (claimed || completed < base.targetSessions) return 0;

      tx.update(docRef, {
        'claimed': true,
        'claimedAt': FieldValue.serverTimestamp(),
      });
      return base.rewardXp;
    });
  }
}
