import 'dart:math' show min;

import 'package:paperclip2/constants/game_config.dart';

class UpgradeEffectsCalculator {
  static double speedMultiplier({required int level}) {
    return 1.0 + (level * GameConstants.SPEED_BONUS_PER_LEVEL);
  }

  static double bulkMultiplier({required int level}) {
    return 1.0 + (level * GameConstants.BULK_BONUS_PER_LEVEL);
  }

  static double efficiencyReduction({required int level}) {
    return min(
      level * GameConstants.EFFICIENCY_UPGRADE_MULTIPLIER,
      GameConstants.EFFICIENCY_MAX_REDUCTION,
    );
  }

  static double qualityMultiplier({required int level}) {
    return 1.0 + (level * GameConstants.QUALITY_UPGRADE_BASE);
  }

  static double autoclipperDiscount({required int level}) {
    return min(1.0, level * GameConstants.AUTOMATION_DISCOUNT_BASE);
  }

  static double metalStorageCapacity({required int storageLevel}) {
    return GameConstants.INITIAL_STORAGE_CAPACITY *
        (1 + (storageLevel * GameConstants.STORAGE_UPGRADE_MULTIPLIER));
  }

  static double reputationBonus({required int level}) {
    final bonus = level * GameConstants.REPUTATION_BONUS_PER_LEVEL;
    return min(bonus, GameConstants.REPUTATION_BONUS_CAP);
  }

  static double volatilityReduction({required int level}) {
    final red = level * GameConstants.VOLATILITY_REDUCTION_PER_LEVEL;
    return min(red, GameConstants.VOLATILITY_REDUCTION_CAP);
  }

  static double metalDiscount({required int level}) {
    final d = level * GameConstants.METAL_DISCOUNT_PER_LEVEL;
    return min(d, GameConstants.METAL_DISCOUNT_CAP);
  }
}
