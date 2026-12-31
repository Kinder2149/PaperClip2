import 'dart:math' show min;

import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/managers/research_manager.dart';
import 'package:paperclip2/models/statistics_manager.dart';

class OfflineProgressResult {
  final DateTime lastActiveAt;
  final DateTime lastOfflineAppliedAt;
  final String offlineSpecVersion;
  final bool didSimulate;
  final Duration absenceDuration;
  final double paperclipsProduced;
  final double moneyEarned;
  final bool wasCapped;

  const OfflineProgressResult({
    required this.lastActiveAt,
    required this.lastOfflineAppliedAt,
    required this.offlineSpecVersion,
    required this.didSimulate,
    required this.absenceDuration,
    required this.paperclipsProduced,
    required this.moneyEarned,
    required this.wasCapped,
  });
}

class OfflineProgressService {
  static OfflineProgressResult apply({
    required void Function(double seconds, DateTime at) playStep,
    required StatisticsManager statistics,
    required DateTime? lastActiveAt,
    required DateTime? lastOfflineAppliedAt,
    DateTime? nowOverride,
    ResearchManager? researchManager,
  }) {
    final now = nowOverride ?? DateTime.now();

    final candidates = <DateTime?>[lastActiveAt, lastOfflineAppliedAt];
    DateTime? base;
    for (final v in candidates) {
      if (v == null) continue;
      if (base == null || v.isAfter(base)) base = v;
    }

    if (base == null) {
      return OfflineProgressResult(
        lastActiveAt: now,
        lastOfflineAppliedAt: now,
        offlineSpecVersion: 'v2',
        didSimulate: false,
        absenceDuration: Duration.zero,
        paperclipsProduced: 0.0,
        moneyEarned: 0.0,
        wasCapped: false,
      );
    }

    var delta = now.difference(base);
    if (delta.isNegative || delta.inSeconds <= 0) {
      // Horloge du téléphone reculée : rien à rattraper, et on repart de
      // maintenant pour que la prochaine absence compte.
      return OfflineProgressResult(
        lastActiveAt: now,
        lastOfflineAppliedAt: delta.isNegative ? now : lastOfflineAppliedAt ?? base,
        offlineSpecVersion: 'v2',
        didSimulate: false,
        absenceDuration: Duration.zero,
        paperclipsProduced: 0.0,
        moneyEarned: 0.0,
        wasCapped: false,
      );
    }

    final actualDelta = delta;
    final wasCapped = delta > GameConstants.OFFLINE_MAX_DURATION;
    if (wasCapped) {
      delta = GameConstants.OFFLINE_MAX_DURATION;
    }

    // Production et ventes réelles, dépenses de métal non déduites
    final initialPaperclips = statistics.totalPaperclipsProduced;
    final initialEarned = statistics.totalMoneyEarned;

    // CHANTIER-03 : bonus de la recherche « Travail en ton absence »
    final offlineBonus = researchManager?.getResearchBonus('offlineProduction') ?? 0.0;

    // Au-delà de la limite, ce sont les premières heures qui comptent.
    final totalSeconds = delta.inMilliseconds / 1000.0;
    for (var done = 0.0; done < totalSeconds;) {
      final step = min(GameConstants.OFFLINE_STEP_SECONDS, totalSeconds - done);
      done += step;
      playStep(step * (1.0 + offlineBonus), base.add(Duration(milliseconds: (done * 1000).round())));
    }

    final paperclipsProduced = (statistics.totalPaperclipsProduced - initialPaperclips).toDouble();
    final moneyEarned = statistics.totalMoneyEarned - initialEarned;

    return OfflineProgressResult(
      lastActiveAt: now,
      lastOfflineAppliedAt: now,
      offlineSpecVersion: 'v2',
      didSimulate: true,
      absenceDuration: actualDelta,
      paperclipsProduced: paperclipsProduced,
      moneyEarned: moneyEarned,
      wasCapped: wasCapped,
    );
  }
}
