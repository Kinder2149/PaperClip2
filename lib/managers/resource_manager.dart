// lib/managers/resource_manager.dart
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'package:paperclip2/constants/game_config.dart' show GameConstants; // Import explicite de la classe GameConstants
import '../models/json_loadable.dart';
import 'player_manager.dart';
import 'market_manager.dart';
import '../models/statistics_manager.dart';

/// Manager responsable de la gestion des ressources et des actions liées à ces ressources
class ResourceManager extends ChangeNotifier implements JsonLoadable {
  late PlayerManager _playerManager;
  late MarketManager _marketManager;
  late StatisticsManager _statisticsManager;
  
  // États des ressources
  double _metalToClipRatio = GameConstants.METAL_PER_PAPERCLIP; // Métal nécessaire par trombone
  double _clipPerSecond = 0.0; // Vitesse de production
  bool _metalPurchaseEnabled = false; // Autorisation d'achat de métal
  // Ancienne capacité de stockage de fil fusionnée avec la capacité de stockage de métal
  double _maxPaperclipStorage = 1000.0; // Capacité max de stockage de trombones
  bool _metalPurchaseAutomated = false; // Automatisation de l'achat de métal
  double _metalAutoBuyLevel = 0.0; // Niveau d'achat auto de métal
  // Ancienne efficacité de fil fusionnée avec l'efficacité du métal
  double _metalEfficiency = GameConstants.BASE_EFFICIENCY; // Efficacité du métal par trombone
  double _clipSpeed = GameConstants.BASE_EFFICIENCY; // Vitesse de production
  
  // Getters
  double get metalToClipRatio => _metalToClipRatio;
  double get clipPerSecond => _clipPerSecond;
  bool get metalPurchaseEnabled => _metalPurchaseEnabled;
  double get maxPaperclipStorage => _maxPaperclipStorage;
  bool get metalPurchaseAutomated => _metalPurchaseAutomated;
  double get metalAutoBuyLevel => _metalAutoBuyLevel;
  double get clipSpeed => _clipSpeed;
  double get metalEfficiency => _metalEfficiency;
  
  // Getters qui délèguent au PlayerManager
  double get metal => _playerManager.metal;
  double get maxStorageCapacity => _playerManager.maxMetalStorage;
  double get maxClips => _maxPaperclipStorage;
  
  // Getter qui délègue au MarketManager
  double get marketMetalStock => _marketManager.marketMetalStock;
  
  // Constructeur
  ResourceManager() {
    _clipPerSecond = 0.0;
    _metalPurchaseEnabled = false;
    _maxPaperclipStorage = 1000.0; // En attendant l'ajout de la constante INITIAL_MAX_PAPERCLIPS
  }
  
  /// Configure le PlayerManager associé
  void setPlayerManager(PlayerManager playerManager) {
    _playerManager = playerManager;
  }
  
  /// Configure le MarketManager associé
  void setMarketManager(MarketManager marketManager) {
    _marketManager = marketManager;
  }

  /// Configure le StatisticsManager associé pour la centralisation des métriques
  void setStatisticsManager(StatisticsManager manager) {
    _statisticsManager = manager;
  }
  
  /// Métal du prochain achat. Le lot grandit avec la place disponible ; s'il est
  /// trop cher ou trop gros, le plus petit lot reste proposé.
  double metalLot(double unitPrice) {
    final share = _playerManager.maxMetalStorage * GameConstants.METAL_PACK_STORAGE_SHARE;
    final step = GameConstants.METAL_PACK_AMOUNT;
    final lot = min((share / step).floor() * step, _marketManager.marketMetalStock.floorToDouble());
    return lot > step && _canPurchase(lot, unitPrice) ? lot : step;
  }

  bool _canPurchase(double amount, double unitPrice) =>
      _playerManager.money >= amount * unitPrice &&
      _playerManager.metal + amount <= _playerManager.maxMetalStorage &&
      _marketManager.marketMetalStock >= amount;

  bool canPurchaseMetal(double unitPrice) => _canPurchase(metalLot(unitPrice), unitPrice);

  /// Achète un lot de métal et rend la quantité achetée (0 si l'achat est refusé).
  double purchaseMetal(double unitPrice) {
    final double amount = metalLot(unitPrice);
    if (!_canPurchase(amount, unitPrice)) return 0;
    final double price = amount * unitPrice;

    _playerManager.updateMoney(_playerManager.money - price);
    _playerManager.updateMetal(_playerManager.metal + amount);
    _marketManager.updateMarketStock(_marketManager.marketMetalStock - amount);

    // Mise à jour centralisée des statistiques
    _statisticsManager.updateEconomics(moneySpent: price);
    _statisticsManager.updateResources(metalPurchased: amount);

    return amount;
  }

  /// Réinitialisation des ressources
  void resetResources() {
    _metalToClipRatio = GameConstants.METAL_PER_PAPERCLIP;
    _clipPerSecond = 0.0;
    _metalPurchaseEnabled = false;
    _maxPaperclipStorage = 1000.0;
    _metalPurchaseAutomated = false;
    _metalAutoBuyLevel = 0.0;
    notifyListeners();
  }
  
  // Méthode calculateWireConsumption supprimée - migration wire vers metal complète
  
  /// Sérialisation en JSON
  @override
  Map<String, dynamic> toJson() => {
    'metalToClipRatio': _metalToClipRatio,
    'clipPerSecond': _clipPerSecond,
    'metalPurchaseEnabled': _metalPurchaseEnabled,
    'maxPaperclipStorage': _maxPaperclipStorage,
    'metalPurchaseAutomated': _metalPurchaseAutomated,
    'metalAutoBuyLevel': _metalAutoBuyLevel,
  };
  
  /// Désérialisation depuis JSON
  @override
  void fromJson(Map<String, dynamic> json) {
    _metalToClipRatio = (json['metalToClipRatio'] as num?)?.toDouble() ?? 
                    GameConstants.METAL_PER_PAPERCLIP;
                    
    _clipPerSecond = (json['clipPerSecond'] as num?)?.toDouble() ?? 0.0;
    
    _metalPurchaseEnabled = json['metalPurchaseEnabled'] as bool? ?? false;
                       
    _maxPaperclipStorage = (json['maxPaperclipStorage'] as num?)?.toDouble() ?? 
                      GameConstants.INITIAL_STORAGE_CAPACITY;
                      
    _metalPurchaseAutomated = json['metalPurchaseAutomated'] as bool? ?? false;
                         
    _metalAutoBuyLevel = (json['metalAutoBuyLevel'] as num?)?.toDouble() ?? 0.0;
    notifyListeners();
  }
}
