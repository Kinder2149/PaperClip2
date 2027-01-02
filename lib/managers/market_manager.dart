// lib/managers/market_manager.dart
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart' show EventTarget;
import '../models/statistics_manager.dart';
import 'research_manager.dart';
import 'package:paperclip2/services/runtime/clock.dart';
import 'package:paperclip2/utils/logger.dart';

// ---------------------------------------------------------------------------
// Modèles de données
// ---------------------------------------------------------------------------

class MarketDynamics {
  double marketVolatility = 1.0;
  double marketTrend = 0.0;
  double competitorPressure = 1.0;

  Map<String, dynamic> toJson() => {
    'marketVolatility': marketVolatility,
    'marketTrend': marketTrend,
    'competitorPressure': competitorPressure,
  };

  void fromJson(Map<String, dynamic> json) {
    marketVolatility = (json['marketVolatility'] as num?)?.toDouble() ?? 1.0;
    marketTrend = (json['marketTrend'] as num?)?.toDouble() ?? 0.0;
    competitorPressure = (json['competitorPressure'] as num?)?.toDouble() ?? 1.0;
  }

}

class SaleRecord {
  final DateTime timestamp;
  final int quantity;
  final double price;
  final double revenue;

  SaleRecord({
    required this.timestamp,
    required this.quantity,
    required this.price,
    required this.revenue,
  });

  Map<String, dynamic> toJson() => {
    'timestamp': timestamp.toIso8601String(),
    'quantity': quantity,
    'price': price,
    'revenue': revenue,
  };

}

class MarketSaleResult {
  final int quantity;
  final double unitPrice;
  final double revenue;

  const MarketSaleResult({
    required this.quantity,
    required this.unitPrice,
    required this.revenue,
  });

  static const MarketSaleResult none = MarketSaleResult(
    quantity: 0,
    unitPrice: 0.0,
    revenue: 0.0,
  );
}

// ---------------------------------------------------------------------------
// MarketManager — Marché mondial simulé
// ---------------------------------------------------------------------------

class MarketManager extends ChangeNotifier {
  final Logger _logger = Logger.forComponent('market');
  final Clock _clock;
  final bool Function()? _pauseReader;

  ResearchManager? _researchManager;
  late StatisticsManager _statisticsManager;
  dynamic _levelSystem;

  final Random _random;

  /// Ce que l'événement en cours multiplie.
  double Function(EventTarget) eventFactor = (_) => 1.0;

  // --- Variables marché mondial ---
  double _worldDemand = GameConstants.WORLD_BASE_DEMAND;
  double _competitorPrice = GameConstants.COMPETITOR_BASE_PRICE;
  double _playerMarketShare = GameConstants.MARKET_SHARE_NEUTRAL;
  double _totalGameTime = 0.0; // secondes cumulées depuis début/reset (pour cycles)
  double _tickNoise = 0.0;     // bruit calculé UNE FOIS par tick

  // --- Variables marché existantes conservées ---
  double _marketMetalStock = GameConstants.INITIAL_MARKET_METAL;
  double _currentPrice = GameConstants.INITIAL_PRICE;
  DateTime? _lastMetalPriceUpdateTime;
  double _marketMetalPrice = GameConstants.MIN_METAL_PRICE;
  bool _autoSellEnabled = true; // Active dès le premier trombone
  double _salesRemainder = 0.0;
  double reputation = 1.0;

  // Réputation dynamique
  DateTime _lastReputationUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  int _lowSalesStreak = 0;
  static const Duration _reputationCooldown = Duration(seconds: 10);
  static const Duration _reputationWindow = Duration(seconds: 60);
  static const int _salesPerMinThreshold = 10;
  static const int _lowSalesStreakThreshold = 5;

  // Historique et agrégats
  final List<SaleRecord> salesHistory = [];
  double _totalSales = 0;
  int _totalSalesCount = 0;
  double _averageSalePrice = 0;
  double _highestSalePrice = 0.0;

  // Ventes du dernier tick (pour l'UI temps réel)
  double _lastTickSalesPerSecond = 0.0;
  double _lastTickRevenuePerSecond = 0.0;

  // Marché actif
  List<dynamic> _activeEvents = [];
  final MarketDynamics dynamics = MarketDynamics();
  MarketDynamics _marketDynamics = MarketDynamics();

  // ---------------------------------------------------------------------------
  // Constructeur
  // ---------------------------------------------------------------------------

  MarketManager({
    Clock? clock,
    bool Function()? pauseReader,
    Random? random,
  })  : _clock = (clock ?? SystemClock()),
        _random = random ?? Random(),
        _pauseReader = pauseReader;

  void setManagers(
    StatisticsManager statisticsManager,
    ResearchManager researchManager, {
    dynamic levelSystem,
  }) {
    _statisticsManager = statisticsManager;
    _researchManager = researchManager;
    _levelSystem = levelSystem;
  }

  // ---------------------------------------------------------------------------
  // Getters publics
  // ---------------------------------------------------------------------------

  bool get autoSellEnabled => _autoSellEnabled;
  bool get isPaused => _pauseReader != null ? _pauseReader!.call() : false;

  double get marketMetalPrice => _marketMetalPrice;
  double get marketMetalStock => _marketMetalStock;

  /// Part du métal mondial encore disponible, de 0 à 1 (0 quand plus rien ne s'achète).
  double get remainingMetalRatio => isMetalDepleted
      ? 0.0
      : (_marketMetalStock / GameConstants.INITIAL_MARKET_METAL).clamp(0.0, 1.0);

  /// Même part en pourcentage entier : 0 seulement quand le métal est épuisé.
  int get remainingMetalPercent => isMetalDepleted
      ? 0
      : (_marketMetalStock * 100 / GameConstants.INITIAL_MARKET_METAL).floor().clamp(1, 100);

  /// Vrai quand il ne reste plus de quoi vendre un seul lot de métal.
  bool get isMetalDepleted => _marketMetalStock < GameConstants.METAL_PACK_AMOUNT;

  /// Prix concurrent simulé (affiché dans MarketPanel)
  double get competitorPrice => _competitorPrice;

  /// Part de marché du joueur (0.02 à 0.70)
  double get playerMarketShare => _playerMarketShare;

  /// Ventes réalisées lors du dernier tick (trombones/s affiché dans UI)
  double get lastTickSalesPerSecond => _lastTickSalesPerSecond;

  /// Argent encaissé par seconde lors du dernier tick
  double get lastTickRevenuePerSecond => _lastTickRevenuePerSecond;

  void _clearLastTickSales() {
    _lastTickSalesPerSecond = 0.0;
    _lastTickRevenuePerSecond = 0.0;
  }

  /// Prix réellement encaissé par trombone, bonus de qualité et plafond compris.
  double effectiveSellPrice(double sellPrice) {
    final researchSalePrice = _researchManager?.getResearchBonus('salePrice') ?? 0.0;
    final qualityBonus = 1.0 + researchSalePrice;
    final maxPriceBonus = _researchManager?.getResearchBonus('maxSalePrice') ?? 0.0;
    final effectiveMaxPrice = GameConstants.MAX_PRICE_THRESHOLD * (1.0 + maxPriceBonus);
    return (sellPrice * qualityBonus).clamp(0.0, effectiveMaxPrice);
  }

  int get totalSalesCount => _totalSalesCount;

  set autoSellEnabled(bool value) {
    if (_autoSellEnabled == value) return;
    _autoSellEnabled = value;
    if (!value) _clearLastTickSales();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Cycle marché mondial — calculé à chaque tick
  // ---------------------------------------------------------------------------

  /// Met à jour les 3 variables mondiales : _worldDemand, _competitorPrice, _playerMarketShare
  void _updateWorldMarket(double elapsedSeconds, double playerSellPrice) {
    _totalGameTime += elapsedSeconds;

    // Équation A — Demande Mondiale
    _worldDemand = _worldDemandAt(_totalGameTime);

    // Équation B — Prix Concurrent (calculé UNE FOIS par tick, bruit fixé)
    _tickNoise = (_random.nextDouble() * 2 - 1) *
        GameConstants.COMPETITOR_PRICE_NOISE *
        (1.0 - _volatilityReduction);
    _competitorPrice = _competitorPriceAt(_totalGameTime, _tickNoise);

    // Équation C — Part de Marché Joueur
    _playerMarketShare = _marketShareForPrice(playerSellPrice);
  }

  /// Varie entre 70 % et 100 % de la demande de base.
  double _worldDemandAt(double time) {
    final ecoSine = sin(2 * pi * time / GameConstants.WORLD_DEMAND_CYCLE_SECONDS);
    return GameConstants.WORLD_BASE_DEMAND *
        (GameConstants.WORLD_DEMAND_MIN_FACTOR +
            (1.0 - GameConstants.WORLD_DEMAND_MIN_FACTOR) * (ecoSine + 1) / 2);
  }

  double get _volatilityReduction =>
      _researchManager?.getResearchBonus('volatilityReduction') ?? 0.0;

  double _competitorPriceAt(double time, [double noise = 0.0]) {
    final amplitude =
        GameConstants.COMPETITOR_PRICE_AMPLITUDE * (1.0 - _volatilityReduction);
    final priceSine = sin(2 * pi * time / GameConstants.COMPETITOR_PRICE_CYCLE_SECONDS);
    return (GameConstants.COMPETITOR_BASE_PRICE * (1.0 + amplitude * priceSine) + noise)
            .clamp(0.12, 0.50) *
        eventFactor(EventTarget.competitorPrice);
  }

  /// Part de marché obtenue à ce prix face au prix concurrent courant.
  double _marketShareForPrice(double price, [double? competitor]) {
    final rival = competitor ?? _competitorPrice;
    if (rival <= 0) return _playerMarketShare;
    final playerPrice = price.clamp(GameConstants.MIN_PRICE, GameConstants.MAX_PRICE);
    final delta = (rival - playerPrice) / rival;
    if (delta >= 0) {
      // Joueur moins cher ou au même prix → attractif
      return (GameConstants.MARKET_SHARE_NEUTRAL + 0.50 * delta)
          .clamp(GameConstants.MARKET_SHARE_NEUTRAL, GameConstants.MARKET_SHARE_MAX);
    }
    // Joueur plus cher → perd des parts de marché
    // (1+delta)², nul dès le double du prix concurrent : au-delà, le carré remonterait.
    final factor = pow(max(0.0, 1.0 + delta), 2);
    return (GameConstants.MARKET_SHARE_NEUTRAL * factor)
        .clamp(GameConstants.MARKET_SHARE_MIN, GameConstants.MARKET_SHARE_NEUTRAL);
  }

  // ---------------------------------------------------------------------------
  // Calcul de la demande
  // ---------------------------------------------------------------------------

  /// Retourne la demande par seconde pour un prix donné.
  /// Utilisé par processSales et par l'agent MarketAnalyst.
  double calculateDemand(double playerPrice, int marketingLevel) {
    final share = _saturatedShare(playerPrice, _competitorPrice, _saturationRelief);
    return _worldDemand * share * _demandMultiplier(marketingLevel);
  }

  double get _saturationRelief =>
      _researchManager?.getResearchBonus('marketSaturation') ?? 0.0;

  /// Tout ce qui multiplie la demande sans dépendre du prix.
  double _demandMultiplier(int marketingLevel) {
    // Bonus marketing (recherche)
    final extraMarketing = _researchManager?.getResearchBonus('marketDemand') ?? 0.0;
    final marketingMultiplier = (1.0 + marketingLevel * GameConstants.MARKETING_BOOST_PER_LEVEL) *
        (1.0 + extraMarketing) *
        (1.0 + (_researchManager?.getResearchBonus('heritageDemand') ?? 0.0)) *
        (_researchManager?.versionMultiplier ?? 1.0);

    // Bonus réputation : dynamique + recherche
    final reputationExtra = _researchManager?.getResearchBonus('reputationBonus') ?? 0.0;
    final reputationFactor = reputation.clamp(0.5, 1.5) * (1.0 + reputationExtra);

    // Plus le niveau monte, plus le monde veut de trombones
    final levelSalesMultiplier = _levelSystem?.salesMultiplier ?? 1.0;

    return marketingMultiplier *
        reputationFactor *
        levelSalesMultiplier *
        eventFactor(EventTarget.demand);
  }

  /// Part de marché à ce prix, pénalité de saturation comprise ([relief] : la
  /// part de la pénalité que la recherche enlève).
  double _saturatedShare(double playerPrice, double competitor, double relief) {
    // Pénalité de saturation du marché (atténuée par recherche)
    final effectivePenalty = GameConstants.MARKET_SATURATION_MAX_PENALTY * (1.0 - relief);
    final saturationSlope = effectivePenalty /
        (GameConstants.MARKET_SHARE_MAX - GameConstants.MARKET_SATURATION_THRESHOLD);
    var marketShare = _marketShareForPrice(playerPrice, competitor);
    if (saturationSlope > 0) {
      // Au-delà de cette part, la saturation ferait reculer les ventes quand le
      // prix baisse : la demande plafonne au lieu de diminuer.
      final peakShare =
          (1.0 / saturationSlope + GameConstants.MARKET_SATURATION_THRESHOLD) / 2;
      marketShare = min(marketShare, peakShare);
    }
    final saturationFactor = 1.0 -
        max(0.0, marketShare - GameConstants.MARKET_SATURATION_THRESHOLD) * saturationSlope;
    return marketShare * saturationFactor;
  }

  /// La demande attendue, découpée pour les « bonus actifs » : ce que le monde
  /// achèterait à ce prix sans rien, puis ce que font la recherche sur la
  /// saturation et un concurrent bousculé par un événement. Les autres
  /// multiplicateurs sont ceux de [calculateDemand].
  ({double base, double saturation, double competitor}) expectedDemandParts(double playerPrice) {
    final usual = eventFactor(EventTarget.competitorPrice);
    final plain = _expectedShare(playerPrice, 0, rivalScale: 1 / usual);
    final relieved = _expectedShare(playerPrice, _saturationRelief, rivalScale: 1 / usual);
    return (
      base: _worldDemandAt(_nextMinute) * plain,
      saturation: relieved / plain,
      competitor: _expectedShare(playerPrice, _saturationRelief) / relieved,
    );
  }

  double get _nextMinute => _totalGameTime + 30;

  /// Part de marché moyenne attendue face à un concurrent dont le prix tremble :
  /// trop cher, le joueur vend surtout pendant ses hausses.
  double _expectedShare(double playerPrice, double relief, {double rivalScale = 1}) {
    const steps = [-0.8, -0.4, 0.0, 0.4, 0.8];
    final noise = GameConstants.COMPETITOR_PRICE_NOISE * (1.0 - _volatilityReduction);
    var sum = 0.0;
    for (final step in steps) {
      final rival = _competitorPriceAt(_nextMinute, step * noise) * rivalScale;
      sum += _saturatedShare(playerPrice, rival, relief);
    }
    return sum / steps.length;
  }

  /// Demande moyenne par seconde attendue à ce prix pendant la minute qui
  /// vient : sans les à-coups d'un tour à l'autre, cycles pris en son milieu.
  double expectedDemandPerSecond(double playerPrice) =>
      _worldDemandAt(_nextMinute) *
      _expectedShare(playerPrice, _saturationRelief) *
      _demandMultiplier(0);

  // ---------------------------------------------------------------------------
  // Traitement des ventes
  // ---------------------------------------------------------------------------

  MarketSaleResult processSales({
    required double playerPaperclips,
    required double sellPrice,
    required void Function(double paperclipsDelta) updatePaperclips,
    required void Function(double moneyDelta) updateMoney,
    double elapsedSeconds = 1.0,
    bool updateMarketState = true,
    bool requireAutoSellEnabled = true,
    bool verboseLogs = false,
  }) {
    if (isPaused) return MarketSaleResult.none;
    if (requireAutoSellEnabled && !_autoSellEnabled) return MarketSaleResult.none;

    final elapsed = (elapsedSeconds.isFinite && elapsedSeconds > 0) ? elapsedSeconds : 1.0;

    // Mise à jour du marché mondial (inclut worldDemand, competitorPrice, marketShare)
    if (updateMarketState) {
      _updateWorldMarket(elapsed, sellPrice);
      _updateMetalPrice();
    }

    // Calcul de la demande avec le nouveau système
    final demandPerSecond = calculateDemand(sellPrice, 0);

    final unitPrice = effectiveSellPrice(sellPrice);

    // Accumulation fractionnaire pour éviter la perte d'unités
    final desiredDouble = (demandPerSecond * elapsed) + _salesRemainder;
    final int demandUnits = max(0, desiredDouble.floor());
    _salesRemainder = desiredDouble - demandUnits;

    // Ventes réelles limitées par le stock
    _clearLastTickSales();
    if (playerPaperclips > 0 && demandUnits > 0) {
      final int sold = min(demandUnits, playerPaperclips.floor());
      if (sold > 0) {
        final revenue = sold * unitPrice;

        updatePaperclips(-sold.toDouble());
        updateMoney(revenue);
        recordSale(sold, unitPrice);
        _statisticsManager.updateEconomics(moneyEarned: revenue);

        _lastTickSalesPerSecond = sold / elapsed;
        _lastTickRevenuePerSecond = revenue / elapsed;
        _maybeUpdateReputation(sellPrice: sellPrice, elapsedSeconds: elapsed);

        if (kDebugMode && verboseLogs) {
          _logger.debug('[Market] Vendu: $sold × ${unitPrice.toStringAsFixed(3)}€'
              ' = ${revenue.toStringAsFixed(2)}€'
              ' | Concurrent: ${_competitorPrice.toStringAsFixed(3)}€'
              ' | Part: ${(_playerMarketShare * 100).toStringAsFixed(1)}%'
              ' | Demande: ${demandPerSecond.toStringAsFixed(1)}/s');
        }

        return MarketSaleResult(
          quantity: sold,
          unitPrice: unitPrice,
          revenue: revenue,
        );
      }
    }

    return MarketSaleResult.none;
  }

  // ---------------------------------------------------------------------------
  // Mise à jour état marché (appelée depuis game_engine via tick)
  // ---------------------------------------------------------------------------

  /// Fait vivre le marché quand la vente automatique est coupée
  /// (sinon, c'est processSales qui s'en charge).
  void updateMarketState({required double elapsedSeconds, required double sellPrice}) {
    if (isPaused) return;
    _updateWorldMarket(elapsedSeconds, sellPrice);
    _updateMetalPrice();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Prix du métal
  // ---------------------------------------------------------------------------

  void _updateMetalPrice() {
    final stockRatio = _marketMetalStock / GameConstants.INITIAL_MARKET_METAL;
    final priceRange = GameConstants.MAX_METAL_PRICE - GameConstants.MIN_METAL_PRICE;
    _marketMetalPrice = (GameConstants.MAX_METAL_PRICE - (stockRatio * priceRange))
        .clamp(GameConstants.MIN_METAL_PRICE, GameConstants.MAX_METAL_PRICE);
    _lastMetalPriceUpdateTime = _clock.now();
  }

  void updateMarketStock(double newStock) {
    _marketMetalStock = newStock;
    _updateMetalPrice();
    notifyListeners();
  }

  String getPriceRecommendation() {
    return "Prix optimal : ${GameConstants.OPTIMAL_PRICE_LOW}€ – ${GameConstants.OPTIMAL_PRICE_HIGH}€. "
        "Prix concurrent actuel : ${_competitorPrice.toStringAsFixed(2)}€.";
  }

  // ---------------------------------------------------------------------------
  // Réputation
  // ---------------------------------------------------------------------------

  double _computeRecentSalesPerMin() {
    if (salesHistory.isEmpty) return 0.0;
    final cutoff = _clock.now().subtract(_reputationWindow);
    int qty = 0;
    for (int i = salesHistory.length - 1; i >= 0; i--) {
      if (salesHistory[i].timestamp.isBefore(cutoff)) break;
      qty += salesHistory[i].quantity;
    }
    return qty / _reputationWindow.inSeconds * 60.0;
  }

  void _maybeUpdateReputation({
    required double sellPrice,
    required double elapsedSeconds,
  }) {
    final now = _clock.now();
    if (now.difference(_lastReputationUpdate) < _reputationCooldown) return;

    final recentPerMin = _computeRecentSalesPerMin();
    final inOptimalRange =
        sellPrice >= GameConstants.OPTIMAL_PRICE_LOW && sellPrice <= GameConstants.OPTIMAL_PRICE_HIGH;
    final priceExcessive = sellPrice > GameConstants.MAX_PRICE_THRESHOLD;

    bool adjusted = false;
    if (inOptimalRange && recentPerMin >= _salesPerMinThreshold) {
      reputation = (reputation + 0.01).clamp(0.5, 1.5);
      _lowSalesStreak = 0;
      adjusted = true;
    } else if (priceExcessive) {
      _lowSalesStreak += 1;
      if (_lowSalesStreak >= _lowSalesStreakThreshold) {
        reputation = (reputation - 0.01).clamp(0.5, 1.5);
        _lowSalesStreak = 0;
        adjusted = true;
      }
    } else {
      _lowSalesStreak = 0;
    }

    if (adjusted) {
      _lastReputationUpdate = now;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Historique ventes
  // ---------------------------------------------------------------------------

  void recordSale(int amount, double price) {
    if (amount <= 0) return;
    final revenue = amount * price;
    salesHistory.add(SaleRecord(
      timestamp: _clock.now(),
      quantity: amount,
      price: price,
      revenue: revenue,
    ));
    if (salesHistory.length > GameConstants.MAX_SALES_HISTORY) {
      salesHistory.removeAt(0);
    }
    _totalSales += revenue;
    _totalSalesCount += amount;
    _averageSalePrice = _totalSalesCount > 0 ? _totalSales / _totalSalesCount : 0.0;
    if (price > _highestSalePrice) _highestSalePrice = price;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Reset
  // ---------------------------------------------------------------------------

  void reset() {
    _marketMetalStock = GameConstants.INITIAL_MARKET_METAL;
    _currentPrice = GameConstants.INITIAL_PRICE;
    _marketMetalPrice = GameConstants.MIN_METAL_PRICE;
    _lastMetalPriceUpdateTime = _clock.now();
    _activeEvents.clear();
    _salesRemainder = 0.0;
    _totalGameTime = 0.0;
    _worldDemand = GameConstants.WORLD_BASE_DEMAND;
    _competitorPrice = GameConstants.COMPETITOR_BASE_PRICE;
    _playerMarketShare = GameConstants.MARKET_SHARE_NEUTRAL;
    _clearLastTickSales();
    _autoSellEnabled = true;
    reputation = 1.0;
    _lastReputationUpdate = DateTime.fromMillisecondsSinceEpoch(0);
    _lowSalesStreak = 0;
    _totalSales = 0.0;
    _totalSalesCount = 0;
    _averageSalePrice = 0.0;
    _highestSalePrice = 0.0;
    salesHistory.clear();
    _marketDynamics = MarketDynamics();
    notifyListeners();
  }

  /// Reset pour progression (prestige) : garde le choix de vente automatique du joueur.
  void resetForProgression() {
    final autoSell = _autoSellEnabled;
    reset();
    _autoSellEnabled = autoSell;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Sérialisation JSON
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'marketMetalStock': _marketMetalStock,
    'currentPrice': _currentPrice,
    'marketMetalPrice': _marketMetalPrice,
    'lastMetalPriceUpdateTime': _lastMetalPriceUpdateTime?.toIso8601String(),
    'autoSellEnabled': _autoSellEnabled,
    'totalSales': _totalSales,
    'totalSalesCount': _totalSalesCount,
    'averageSalePrice': _averageSalePrice,
    'reputation': reputation,
    'totalGameTime': _totalGameTime,
    'worldDemand': _worldDemand,
    'competitorPrice': _competitorPrice,
    'playerMarketShare': _playerMarketShare,
    'marketDynamics': _marketDynamics.toJson(),
    // Champs legacy conservés pour ne pas casser d'anciennes sauvegardes
    'currentMarketSaturation': 1.0,
  };

  void fromJson(Map<String, dynamic> json) {
    _marketMetalStock =
        (json['marketMetalStock'] as num?)?.toDouble() ?? GameConstants.INITIAL_MARKET_METAL;
    _currentPrice =
        (json['currentPrice'] as num?)?.toDouble() ?? GameConstants.INITIAL_PRICE;
    _marketMetalPrice =
        (json['marketMetalPrice'] as num?)?.toDouble() ?? GameConstants.MIN_METAL_PRICE;
    _autoSellEnabled = json['autoSellEnabled'] as bool? ?? true;
    _totalSales = (json['totalSales'] as num?)?.toDouble() ?? 0.0;
    _totalSalesCount = (json['totalSalesCount'] as num?)?.toInt() ?? 0;
    _averageSalePrice = (json['averageSalePrice'] as num?)?.toDouble() ?? 0.0;
    reputation = (json['reputation'] as num?)?.toDouble() ?? 1.0;
    _totalGameTime = (json['totalGameTime'] as num?)?.toDouble() ?? 0.0;
    _worldDemand = (json['worldDemand'] as num?)?.toDouble() ?? GameConstants.WORLD_BASE_DEMAND;
    _competitorPrice =
        (json['competitorPrice'] as num?)?.toDouble() ?? GameConstants.COMPETITOR_BASE_PRICE;
    _playerMarketShare =
        (json['playerMarketShare'] as num?)?.toDouble() ?? GameConstants.MARKET_SHARE_NEUTRAL;

    if (json['lastMetalPriceUpdateTime'] != null) {
      try {
        _lastMetalPriceUpdateTime =
            DateTime.parse(json['lastMetalPriceUpdateTime'].toString());
      } catch (_) {
        _lastMetalPriceUpdateTime = _clock.now();
      }
    }
    if (json['marketDynamics'] != null) {
      _marketDynamics.fromJson(json['marketDynamics'] as Map<String, dynamic>);
    }
  }
}
