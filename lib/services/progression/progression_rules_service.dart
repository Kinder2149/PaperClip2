import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/managers/player_manager.dart';
import 'package:paperclip2/models/progression_system.dart';
import 'package:paperclip2/gameplay/events/game_event.dart';

class ProgressionRulesService {
  final LevelSystem _levelSystem;
  final PlayerManager _playerManager;

  ProgressionRulesService({
    required LevelSystem levelSystem,
    required PlayerManager playerManager,
  })  : _levelSystem = levelSystem,
        _playerManager = playerManager;

  void onSale({required int quantity, required double unitPrice}) {
    _levelSystem.addSale(quantity, unitPrice);
  }

  void onUpgradePurchase({required int upgradeLevel}) {
    _levelSystem.addUpgradePurchase(upgradeLevel);
  }

  void onGameEvent(GameEvent event) {
    switch (event.type) {
      case GameEventType.saleProcessed:
        final quantity = (event.data['quantity'] as num?)?.toInt() ?? 0;
        final unitPrice = (event.data['unitPrice'] as num?)?.toDouble() ?? 0.0;
        if (quantity > 0) {
          onSale(quantity: quantity, unitPrice: unitPrice);
        }
        return;
      case GameEventType.upgradePurchased:
        final upgradeLevel = (event.data['upgradeLevel'] as num?)?.toInt() ?? 0;
        if (upgradeLevel > 0) {
          onUpgradePurchase(upgradeLevel: upgradeLevel);
        }
        return;
      case GameEventType.metalPurchased:
        return;
      case GameEventType.productionTick:
      case GameEventType.marketTick:
      case GameEventType.autoclipperPurchased:
      case GameEventType.progressionPathChosen:
      case GameEventType.importantEventOccurred:
        return;
    }
  }

  /// Verse ce que donne un niveau, une seule fois : quand il est atteint.
  LevelUps handleLevelUp(int level) {
    final prime = LevelUps.primeFor(level);
    _playerManager.updateMoney(_playerManager.money + prime);

    if (level % 5 == 0) {
      _levelSystem.applyXPBoost(2.0, const Duration(minutes: 5));
    }

    final points = GameConstants.LEVEL_REWARDS[level];
    return LevelUps(
      from: level,
      to: level,
      prime: prime,
      innovation: points?.innovation ?? 0,
      quantum: points?.quantum ?? 0,
    );
  }
}
