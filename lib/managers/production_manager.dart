// lib/managers/production_manager.dart
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'package:paperclip2/constants/game_config.dart' show GameConstants; // Import des constantes et enums requis
import 'player_manager.dart';
import '../models/statistics_manager.dart';
import 'research_manager.dart';
// MissionSystem (Option A — mise en pause): aucun événement de gameplay n'est branché ici.
import '../models/level_system.dart'; // Import pour LevelSystem
import 'package:paperclip2/services/runtime/clock.dart';
import 'package:paperclip2/utils/logger.dart';
import 'package:paperclip2/managers/agent_manager.dart';

/// Gestionnaire responsable de toute la logique de production de trombones
/// (production manuelle, automatique, gestion des autoclippeuses, etc.)
class ProductionManager extends ChangeNotifier {
  final Logger _logger = Logger.forComponent('production');
  // Managers requis
  final PlayerManager _playerManager;
  final StatisticsManager _statistics; // Utilise maintenant la version de models/statistics_manager.dart
  final LevelSystem _levelSystem;
  final ResearchManager _researchManager;
  AgentManager? _agentManager; // CHANTIER-04 : Optionnel pour compatibilité
  final Clock _clock;
  // Ponts vers le runtime maître (lecture/commande de pause)
  bool Function()? _pauseReader;
  // MissionSystem (Option A — mise en pause): non intégré au runtime.
  double _maintenanceCosts = 0.0;
  double _autoProductionRemainder = 0.0;
  DateTime? _lastUpdateTime;

  bool get isPaused => _pauseReader != null ? (_pauseReader!.call()) : false;

  /// Production automatique théorique en trombones/s (avec tous les bonus)
  double get currentProductionRatePerSecond {
    if (_playerManager.autoClipperCount == 0) return 0.0;
    
    // Bonus vitesse : recherche + agent
    final researchSpeedBonus = _researchManager.getResearchBonus('productionSpeed');
    final agentSpeedBonus = _agentManager?.getProductionSpeedBonus() ?? 0.0;
    final totalSpeedBonus = 1.0 + researchSpeedBonus + agentSpeedBonus;
    
    // Bonus volume : recherche
    final researchBulkBonus = _researchManager.getResearchBonus('productionBulk');
    final bulkBonus = 1.0 + researchBulkBonus;
    
    // Bonus niveau joueur (+5% production par niveau)
    final levelProductionMultiplier = _levelSystem.productionMultiplier;
    
    return _playerManager.autoClipperCount *
        GameConstants.BASE_AUTOCLIPPER_PRODUCTION *
        totalSpeedBonus *
        bulkBonus *
        levelProductionMultiplier *
        (1.0 + _researchManager.getResearchBonus('heritageProduction'));
  }
  
  // Accesseurs pour faciliter le code
  PlayerManager get player => _playerManager;
  LevelSystem get level => _levelSystem;

  void setPauseBridges({bool Function()? reader}) {
    _pauseReader = reader;
  }
  
  // CHANTIER-04 : Setter pour AgentManager (injection tardive)
  void setAgentManager(AgentManager agentManager) {
    _agentManager = agentManager;
  }

  // Constructor avec injection de dépendances
  ProductionManager({
    required PlayerManager playerManager,
    required StatisticsManager statistics, // Utilise maintenant la version de models/statistics_manager.dart
    required LevelSystem levelSystem,
    required ResearchManager researchManager,
    Clock? clock,
    bool Function()? pauseReader,
  }) : 
    _playerManager = playerManager,
    _statistics = statistics,
    _levelSystem = levelSystem,
    _researchManager = researchManager,
    _clock = (clock ?? SystemClock()),
    _pauseReader = pauseReader {
    _lastUpdateTime = _clock.now();
  }

  /// Métal consommé par un trombone, bonus compris.
  double get metalPerPaperclip => _metalPerPaperclip();

  double _metalPerPaperclip() {
    // Bonus efficacité : recherche
    final researchEfficiency = _researchManager.getResearchBonus('metalEfficiency');
    final baseConsumption = GameConstants.METAL_PER_PAPERCLIP;
    return baseConsumption * (1.0 - researchEfficiency);
  }

  /// Traite la production automatique de trombones via les autoclippeuses
  void processProduction({double elapsedSeconds = 1.0}) {
    if (isPaused) {
      if (kDebugMode) _logger.debug('[ProductionManager] processProduction: Ignoré - La production est en pause');
      return;
    }

    final elapsed = elapsedSeconds.isFinite && elapsedSeconds > 0
        ? elapsedSeconds
        : 1.0;

    if (kDebugMode) {
      _logger.debug('===== CYCLE DE PRODUCTION AUTOMATIQUE =====');
      _logger.debug('[ProductionManager] État initial: ${player.paperclips.toStringAsFixed(1)} trombones, ${player.metal.toStringAsFixed(1)} métal, ${player.autoClipperCount} autoclippeuses');
    }

    // Bonus vitesse : recherche + agent
    final double researchSpeedBonus = _researchManager.getResearchBonus('productionSpeed');
    final double agentSpeedBonus = _agentManager?.getProductionSpeedBonus() ?? 0.0;
    final double totalSpeedBonus = 1.0 + researchSpeedBonus + agentSpeedBonus;
    
    // Bonus volume : recherche
    final double researchBulkBonus = _researchManager.getResearchBonus('productionBulk');
    final double bulkBonus = 1.0 + researchBulkBonus;
    
    // Bonus efficacité : recherche
    final double researchEfficiency = _researchManager.getResearchBonus('metalEfficiency');

    if (kDebugMode) {
      _logger.debug('[ProductionManager] Bonus vitesse: recherche +${(researchSpeedBonus * 100).toStringAsFixed(1)}%, agent +${(agentSpeedBonus * 100).toStringAsFixed(1)}% → total x${totalSpeedBonus.toStringAsFixed(2)}');
      _logger.debug('[ProductionManager] Bonus volume: recherche +${(researchBulkBonus * 100).toStringAsFixed(1)}% → total x${bulkBonus.toStringAsFixed(2)}');
      _logger.debug('[ProductionManager] Bonus efficacité: recherche -${(researchEfficiency * 100).toStringAsFixed(1)}%');
    }

    // Si joueur a des autoclippeuses
    if (player.autoClipperCount > 0) {
      // Production automatique: calcul en delta-temps, mais production en unités entières.
      // GameConstants.BASE_AUTOCLIPPER_PRODUCTION est interprété comme une production "par seconde".
      double productionRatePerSecond =
          player.autoClipperCount * GameConstants.BASE_AUTOCLIPPER_PRODUCTION;
      productionRatePerSecond *= totalSpeedBonus; // Inclut bonus recherche + agent + upgrade
      productionRatePerSecond *= bulkBonus;
      
      // Bonus niveau joueur (+5% production par niveau)
      final levelProductionMultiplier = _levelSystem.productionMultiplier;
      productionRatePerSecond *= levelProductionMultiplier;
      productionRatePerSecond *= 1.0 + _researchManager.getResearchBonus('heritageProduction');

      final metalPerPaperclip = _metalPerPaperclip();

      final desiredUnitsDouble = (productionRatePerSecond * elapsed) +
          _autoProductionRemainder;
      final desiredUnits = desiredUnitsDouble.floor();
      _autoProductionRemainder = desiredUnitsDouble - desiredUnits;

      if (kDebugMode) {
        final desiredMetal = desiredUnits * metalPerPaperclip;
        _logger.debug('[ProductionManager] Production (elapsed=${elapsed.toStringAsFixed(2)}s): ${desiredUnits} trombones demandés, nécessite ${desiredMetal.toStringAsFixed(2)} métal');
      }

      final availableMetal = player.metal;
      final maxUnitsByMetal = metalPerPaperclip > 0
          ? (availableMetal / metalPerPaperclip).floor()
          : 0;

      final actualUnits = min(desiredUnits, maxUnitsByMetal);

      // Sans métal, les automates sont à l'arrêt : ce temps ne se rattrape pas.
      if (actualUnits < desiredUnits) _autoProductionRemainder = 0.0;

      if (actualUnits > 0) {
        final metalUsed = actualUnits * metalPerPaperclip;

        player.updateMetal(player.metal - metalUsed);
        player.updatePaperclips(player.paperclips + actualUnits);

        if (kDebugMode) {
          _logger.debug('[ProductionManager] Production réalisée: +$actualUnits trombones, -${metalUsed.toStringAsFixed(2)} métal');
          _logger.debug('[ProductionManager] État après production: ${player.paperclips.toStringAsFixed(1)} trombones, ${player.metal.toStringAsFixed(1)} métal');
        }

        _statistics.updateProduction(
          paperclipsProduced: actualUnits,
          metalUsed: metalUsed,
          isAuto: true,
        );

        level.addAutomaticProduction(actualUnits);
        _checkMilestones();
      } else {
        if (kDebugMode) _logger.debug('[ProductionManager] Pas de production possible - manque de métal');
      }
    } else {
      if (kDebugMode) _logger.debug('[ProductionManager] Pas de production possible - pas d\'autoclippeuses');
    }

    if (kDebugMode) {
      _logger.debug('===== FIN CYCLE DE PRODUCTION =====');
    }

    notifyListeners();
  }

  /// Vrai si le stock de métal suffit pour fabriquer un trombone
  bool get canProducePaperclip => player.metal >= _metalPerPaperclip();

  /// Production manuelle d'un trombone
  void producePaperclip() {
    final metalPerPaperclip = _metalPerPaperclip();
    if (player.consumeMetal(metalPerPaperclip)) {
      player.updatePaperclips(player.paperclips + 1);
      level.addManualProduction();
      _statistics.updateProduction(
        paperclipsProduced: 1,
        metalUsed: metalPerPaperclip,
        isAuto: false // Production manuelle
      );
      // Mettre à jour le leaderboard tous les 100 trombones produits
      if (_statistics.totalPaperclipsProduced % 100 == 0) {
        _updateLeaderboard();
      }
      
      // MissionSystem (Option A — mise en pause): pas de progression de missions.
      
      notifyListeners();
    }
  }

  /// Méthode officielle pour l'achat d'une autoclippeuse
  /// Retourne true si l'achat a été effectué, false sinon.
  bool buyAutoclipperOfficial() {
    if (!canBuyAutoclipper()) {
      return false;
    }

    final double cost = calculateAutoclipperCost();

    player.updateMoney(player.money - cost);
    player.updateAutoclippers(player.autoClipperCount + 1);
    level.addAutoclipperPurchase();

    // Mise à jour centralisée des statistiques
    _statistics.updateProgression(autoclippersBought: 1);
    _statistics.updateEconomics(moneySpent: cost);

    notifyListeners();
    return true;
  }

  /// Calcule le coût d'achat d'une autoclippeuse supplémentaire
  double calculateAutoclipperCost() {
    final researchDiscount = _researchManager.getResearchBonus('autoclipperDiscount');
    final baseCost = GameConstants.BASE_AUTOCLIPPER_COST;
    final count = player.autoClipperCount;
    return baseCost * pow(GameConstants.AUTOCLIPPER_COST_MULTIPLIER, count) * (1.0 - researchDiscount);
  }

  /// Vérifie si le joueur peut acheter une autoclippeuse
  bool canBuyAutoclipper() {
    return player.money >= calculateAutoclipperCost();
  }

  /// Vérifie si des jalons de production ont été atteints
  void _checkMilestones() {
    // Non implémenté dans la version actuelle (placeholder pour jalons futurs).
  }

  /// Met à jour les classements (pour version en ligne)
  void _updateLeaderboard() {
    // Non implémenté / désactivé dans la version offline actuelle.
  }

  /// Réinitialise les valeurs de production
  void reset() {
    _maintenanceCosts = 0.0;
    _autoProductionRemainder = 0.0;
    _lastUpdateTime = DateTime.now();
    notifyListeners();
  }

  Map<String, dynamic> toJson() {
    return {
      'maintenanceCosts': _maintenanceCosts,
      'lastUpdateTime': _lastUpdateTime?.toIso8601String(),
    };
  }

  void fromJson(Map<String, dynamic> json) {
    _maintenanceCosts = (json['maintenanceCosts'] as num?)?.toDouble() ?? 0.0;
    _lastUpdateTime = json['lastUpdateTime'] != null 
        ? DateTime.parse(json['lastUpdateTime']) 
        : DateTime.now();
  }
}
