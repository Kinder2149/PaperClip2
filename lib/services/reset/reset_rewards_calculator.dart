import 'dart:math';

import 'package:paperclip2/constants/game_config.dart';

/// Points gagnés en lançant une nouvelle version : l'unique formule du jeu.
///
/// Les trombones et les gains comptent par leur ordre de grandeur (dix fois
/// plus rapporte un même supplément), pour que les parties qui s'enchaînent
/// restent dans les mêmes valeurs. Réglages : [GameConstants].
class ResetRewardsCalculator {
  static double _ordersAbove(double value, double threshold) =>
      value <= threshold ? 0.0 : log(value / threshold) / ln10;

  static int calculateQuantumReward({
    required double totalPaperclipsProduced,
    required double totalMoneyEarned,
    required int autoClipperCount,
    required int playerLevel,
    required int resetCount,
    required double researchBonus,
  }) {
    var total = GameConstants.RESET_QUANTUM_BASE +
        GameConstants.RESET_QUANTUM_PER_CLIPS_ORDER *
            _ordersAbove(totalPaperclipsProduced, GameConstants.RESET_CLIPS_THRESHOLD) +
        GameConstants.RESET_QUANTUM_PER_MONEY_ORDER *
            _ordersAbove(totalMoneyEarned, GameConstants.RESET_MONEY_THRESHOLD) +
        GameConstants.RESET_QUANTUM_PER_AUTOCLIPPER * autoClipperCount +
        GameConstants.RESET_QUANTUM_PER_LEVEL * playerLevel;
    if (resetCount == 0) total *= GameConstants.RESET_FIRST_BONUS;
    total *= 1.0 + researchBonus;
    return min(total, GameConstants.RESET_QUANTUM_MAX).round();
  }

  static int calculateInnovationPointsReward({
    required int researchesCompleted,
    required int playerLevel,
    required int quantumGained,
    required double researchBonus,
  }) {
    final total = GameConstants.RESET_INNOVATION_BASE +
        GameConstants.RESET_INNOVATION_PER_RESEARCH * researchesCompleted +
        GameConstants.RESET_INNOVATION_PER_LEVEL * playerLevel +
        GameConstants.RESET_INNOVATION_PER_QUANTUM * quantumGained;
    return min(total * (1.0 + researchBonus), GameConstants.RESET_INNOVATION_MAX).round();
  }

  /// Calcule les deux récompenses en une seule passe
  static ResetRewards calculateRewards({
    required double totalPaperclipsProduced,
    required double totalMoneyEarned,
    required int autoClipperCount,
    required int playerLevel,
    required int resetCount,
    required int researchesCompleted,
    required double quantumResearchBonus,
    required double innovationResearchBonus,
  }) {
    final quantum = calculateQuantumReward(
      totalPaperclipsProduced: totalPaperclipsProduced,
      totalMoneyEarned: totalMoneyEarned,
      autoClipperCount: autoClipperCount,
      playerLevel: playerLevel,
      resetCount: resetCount,
      researchBonus: quantumResearchBonus,
    );
    return ResetRewards(
      quantum: quantum,
      innovationPoints: calculateInnovationPointsReward(
        researchesCompleted: researchesCompleted,
        playerLevel: playerLevel,
        quantumGained: quantum,
        researchBonus: innovationResearchBonus,
      ),
    );
  }
}

/// Résultat du calcul de récompenses
class ResetRewards {
  final int quantum;
  final int innovationPoints;
  
  const ResetRewards({
    required this.quantum,
    required this.innovationPoints,
  });
  
  @override
  String toString() => 'ResetRewards(quantum: $quantum, innovationPoints: $innovationPoints)';
}
