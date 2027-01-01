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

  void handleLevelUp({
    required int newLevel,
    required List<UnlockableFeature> newFeatures,
    void Function(String message)? notifyUnlock,
    void Function(int innovation, int quantum)? onLevelReward,
    Future<void> Function()? saveOnImportantEvent,
  }) {
    for (final feature in newFeatures) {
      switch (feature) {
        case UnlockableFeature.MANUAL_PRODUCTION:
          notifyUnlock?.call('Production manuelle débloquée !');
          break;
        case UnlockableFeature.MARKET_SALES:
          notifyUnlock?.call('Ventes débloquées !');
          break;
        case UnlockableFeature.AUTOCLIPPERS:
          notifyUnlock?.call('Automates disponibles !');
          _playerManager.updateMoney(
            _playerManager.money + GameConstants.BASE_AUTOCLIPPER_COST,
          );
          break;
        case UnlockableFeature.METAL_PURCHASE:
          notifyUnlock?.call('Achat de métal débloqué !');
          break;
        case UnlockableFeature.MARKET_SCREEN:
        case UnlockableFeature.UPGRADES:
          // Annoncés par le message du chapitre.
          break;
      }
    }

    final reward = GameConstants.LEVEL_REWARDS[newLevel];
    if (reward != null) {
      onLevelReward?.call(reward.innovation, reward.quantum);
      notifyUnlock?.call('Étape franchie : +${reward.innovation} points d\'innovation '
          'et +${reward.quantum} quantum');
    }

    if (newLevel % 5 == 0) {
      _levelSystem.applyXPBoost(2.0, const Duration(minutes: 5));
    }

    saveOnImportantEvent?.call();
  }
}
