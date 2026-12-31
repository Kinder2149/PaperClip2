// lib/models/game_state.dart
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/runtime/domain_ports.dart';
import '../services/persistence/game_snapshot.dart';
import '../services/persistence/game_persistence_orchestrator.dart';
import '../services/persistence/local_game_persistence.dart';

import 'package:paperclip2/constants/game_config.dart';
import '../managers/player_manager.dart';
import '../managers/market_manager.dart';
import 'progression_system.dart';
import '../managers/resource_manager.dart';
import '../managers/production_manager.dart';
import '../managers/rare_resources_manager.dart';
import '../managers/research_manager.dart';
import '../managers/agent_manager.dart';
import '../managers/reset_manager.dart';
import 'reset_history_entry.dart';
import 'old_game_credit.dart';
import 'statistics_manager.dart';
import '../models/upgrade.dart';

import 'dart:convert';
import '../services/auto_save_service.dart';
import '../services/save_game.dart';
import '../services/offline_progress_service.dart';
import '../ui/utils/ui_formatting_utils.dart';
import '../services/progression/progression_rules_service.dart';
import '../services/upgrades/upgrade_effects_calculator.dart';
import '../services/persistence/game_persistence_mapper.dart';
import '../services/pricing/pricing_advice_service.dart';
import '../gameplay/game_engine.dart';
import '../gameplay/events/bus/game_event_bus.dart';
import '../gameplay/events/game_event.dart';
import '../services/runtime/clock.dart';
import '../core/constants/constantes.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'story.dart';
import 'research_node.dart';

class GameState extends ChangeNotifier implements DomainPorts {
  // Managers coeur de jeu
  late final PlayerManager _playerManager;
  late final MarketManager _marketManager;
  late final ResourceManager _resourceManager;
  late final LevelSystem _levelSystem;
  late final StatisticsManager _statistics;
  late final ProductionManager _productionManager;
  late final ProgressionRulesService _progressionRules;
  late final GameEngine _engine;
  late final GameEventBus _eventBus;
  // CHANTIER-02 : Manager ressources rares
  late final RareResourcesManager _rareResourcesManager;
  // CHANTIER-03 : Manager arbre de recherche
  late final ResearchManager _researchManager;
  // CHANTIER-04 : Manager agents IA
  late final AgentManager _agentManager;
  // CHANTIER-05 : Manager reset progression
  late final ResetManager _resetManager;

  // Services auxiliaires
  late final AutoSaveService _autoSaveService;

  // Ports UI/Navigation retirés du domaine (découplage via GameEventBus)

  // État global
  final Story _story = Story();
  bool _backFromAbsence = false;

  bool _isInitialized = false;
  Object? _initializationError;
  StackTrace? _initializationStackTrace;
  // CHANTIER-01 : Entreprise unique
  String? _enterpriseId; // UUID v4 généré une fois
  String _enterpriseName = 'Mon Entreprise';
  DateTime? _enterpriseCreatedAt;
  
  // CHANTIER-02 : Ressources rares gérées par RareResourcesManager
  
  // CHANTIER-05 : Historique des resets progression
  List<ResetHistoryEntry> _resetHistory = [];
  int _resetCount = 0;

  /// Ce qu'une partie d'avant la refonte a donné à celle-ci.
  OldGameCredit? _oldGame;

  // Suivi interne du temps de jeu et des compteurs globaux
  DateTime? _lastSaveTime;
  DateTime? _lastActiveAt;
  DateTime? _lastOfflineAppliedAt;
  String? _offlineSpecVersion;
  bool _isPaused = false;
  String _storageMode = 'local'; // 'local' | 'cloud'

  void markLastSaveTime(DateTime value) {
    _lastSaveTime = value;
  }


  void markLastActiveAt(DateTime value) {
    _lastActiveAt = value;
  }

  void markLastOfflineAppliedAt(DateTime value) {
    _lastOfflineAppliedAt = value;
  }

  void markOfflineSpecVersion(String value) {
    _offlineSpecVersion = value;
  }

  void applyOfflineProgressV2({DateTime? nowOverride}) {
    if (!_isInitialized || isPaused) return;
    // PR3: déporté vers GameRuntimeCoordinator via événement
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'offline_progress_request',
          if (nowOverride != null) 'nowOverride': nowOverride.toIso8601String(),
        },
      ),
    );
  }

  // Getters complémentaires utilisés par l'UI
  DateTime? get lastSaveTime => _lastSaveTime;

  int get totalTimePlayed => _statistics.totalGameTimeSec;
  int get totalPaperclipsProduced => _statistics.totalPaperclipsProduced;
  double get maintenanceCosts => 0.0; // La maintenance est désactivée pour le moment.
  ResourceManager get resources => _resourceManager;
  AutoSaveService get autoSaveService => _autoSaveService;

  // Accès lecture aux métadonnées offline (pour Coordinator)
  DateTime? get lastActiveAt => _lastActiveAt;
  DateTime? get lastOfflineAppliedAt => _lastOfflineAppliedAt;
  String? get offlineSpecVersion => _offlineSpecVersion;

  // Getters publics
  StatisticsManager get statistics => _statistics;
  bool get isInitialized => _isInitialized;
  Object? get initializationError => _initializationError;
  StackTrace? get initializationStackTrace => _initializationStackTrace;
  // CHANTIER-01 : Getters entreprise
  String? get enterpriseId => _enterpriseId;
  String get enterpriseName => _enterpriseName;
  DateTime? get enterpriseCreatedAt => _enterpriseCreatedAt;
  
  // CHANTIER-02 : Getters ressources rares (délégation vers RareResourcesManager)
  int get quantum => _rareResourcesManager.quantum;
  int get pointsInnovation => _rareResourcesManager.pointsInnovation;
  int get totalResets => _rareResourcesManager.totalResets;
  
  // CHANTIER-05 : Getters historique resets
  List<ResetHistoryEntry> get resetHistory => List.unmodifiable(_resetHistory);
  int get resetCount => _resetCount;
  
  // Accès direct au manager pour fonctionnalités avancées
  RareResourcesManager get rareResources => _rareResourcesManager;
  ResearchManager get research => _researchManager;
  ResearchManager get researchManager => _researchManager;
  AgentManager get agents => _agentManager;
  ResetManager get resetManager => _resetManager;
  
  String get storageMode => _storageMode;
  
  // CHANTIER-01 : Setters entreprise
  void setEnterpriseId(String id) {
    final uuidV4 = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-4[0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$');
    if (!uuidV4.hasMatch(id)) {
      throw ArgumentError('enterpriseId must be a valid UUID v4');
    }
    _enterpriseId = id;
    notifyListeners();
  }
  
  void setEnterpriseName(String name) {
    final trimmed = name.trim();
    if (trimmed.length < 3) {
      throw ArgumentError('Enterprise name must be at least 3 characters');
    }
    if (trimmed.length > 30) {
      throw ArgumentError('Enterprise name cannot exceed 30 characters');
    }
    final validChars = RegExp(r"^[a-zA-Z0-9\s\-_.\']+$");
    if (!validChars.hasMatch(trimmed)) {
      throw ArgumentError('Enterprise name contains invalid characters');
    }
    _enterpriseName = trimmed;
    notifyListeners();
  }
  
  // CHANTIER-02 : Méthodes ressources rares (délégation vers RareResourcesManager)
  void addQuantum(int amount) {
    _rareResourcesManager.addQuantum(amount);
  }
  
  void addPointsInnovation(int amount) {
    _rareResourcesManager.addPointsInnovation(amount);
  }
  
  bool spendQuantum(int amount) {
    return _rareResourcesManager.spendQuantum(amount);
  }
  
  bool spendPointsInnovation(int amount) {
    return _rareResourcesManager.spendPointsInnovation(amount);
  }
  
  // CHANTIER-05 : Méthodes historique resets
  void addResetEntry(ResetHistoryEntry entry) {
    _resetHistory.add(entry);
    _resetCount++;
    notifyListeners();
  }
  
  PlayerManager get playerManager => _playerManager;
  MarketManager get marketManager => _marketManager;
  ResourceManager get resourceManager => _resourceManager;
  LevelSystem get levelSystem => _levelSystem;
  bool get isPaused => _isPaused;
  ProductionManager get productionManager => _productionManager;


  // Alias de compatibilité
  int get totalTimePlayedInSeconds => _statistics.totalGameTimeSec;
  double get autocliperCost => effectiveAutoclipperCost;

  double get effectiveMetalUnitPrice {
    final procurementLevel = _playerManager.upgrades['procurement']?.level ?? 0;
    final upgradeDiscount = UpgradeEffectsCalculator.metalDiscount(level: procurementLevel);
    final researchDiscount = _researchManager.getResearchBonus('metalPurchaseDiscount');
    return _marketManager.marketMetalPrice * (1.0 - upgradeDiscount) * (1.0 - researchDiscount);
  }

  double get effectiveAutoclipperCost => _productionManager.calculateAutoclipperCost();

  Map<String, double> get activeProductionBonuses {
    final procurementLevel = _playerManager.upgrades['procurement']?.level ?? 0;
    final upgradeDiscount = UpgradeEffectsCalculator.metalDiscount(level: procurementLevel);
    final researchMetalDiscount = _researchManager.getResearchBonus('metalPurchaseDiscount');
    final combinedMetalDiscount = 1.0 - ((1.0 - upgradeDiscount) * (1.0 - researchMetalDiscount));

    return {
      'metalEfficiency': _researchManager.getResearchBonus('metalEfficiency'),
      'productionSpeed': _researchManager.getResearchBonus('productionSpeed'),
      'productionBulk': _researchManager.getResearchBonus('productionBulk'),
      'metalPurchaseDiscount': combinedMetalDiscount,
    };
  }

  Map<String, double> get activeMarketBonuses {
    return {
      'volatilityReduction': _researchManager.getResearchBonus('volatilityReduction'),
      'maxSalePriceBonus': _researchManager.getResearchBonus('maxSalePrice'),
      'marketSaturationRisk': _researchManager.getResearchBonus('marketSaturation'),
    };
  }

  bool get autoSellEnabled => _marketManager.autoSellEnabled;

  // Ouverture des onglets et des achats. Les niveaux sont dans GameConstants.

  /// La vente automatique coupée ne se réactive que dans le Marché : il reste
  /// ouvert dans ce cas, pour ne jamais bloquer une partie.
  bool get isMarketUnlocked =>
      _levelSystem.level >= GameConstants.MARKET_UNLOCK_LEVEL || !autoSellEnabled;

  bool get isUpgradesUnlocked => _levelSystem.level >= GameConstants.UPGRADES_UNLOCK_LEVEL;

  /// Dès le niveau prévu, ou plus tôt si le joueur peut payer ou manque de métal.
  bool get isMetalPurchaseVisible =>
      _levelSystem.level >= GameConstants.METAL_PURCHASE_UNLOCK_LEVEL ||
      _playerManager.money >= GameConstants.METAL_PACK_AMOUNT * effectiveMetalUnitPrice ||
      _playerManager.metal < GameConstants.METAL_PACK_AMOUNT / 5;

  bool get areAutoclippersVisible =>
      _levelSystem.level >= GameConstants.AUTOCLIPPERS_UNLOCK_LEVEL ||
      _playerManager.autoClipperCount > 0 ||
      _playerManager.money >= effectiveAutoclipperCost;

  // ============================================================================
  // Histoire
  // ============================================================================

  int get storyChapter {
    if (_marketManager.isMetalDepleted) return 5;
    if (isUpgradesUnlocked) return 4;
    if (_levelSystem.level >= GameConstants.MARKET_UNLOCK_LEVEL) return 3;
    return _playerManager.autoClipperCount > 0 ? 2 : 1;
  }

  /// Dernier message de l'IA. Une nouvelle version a quelques textes différents.
  String get storyMessage => _story.text(again: _resetCount > 0);

  // ============================================================================
  // Joueurs d'avant la refonte
  // ============================================================================

  OldGameCredit? get oldGame => _oldGame;

  /// Bonus dont le joueur n'a pas encore fermé le message.
  OldGameCredit? get oldGameToAnnounce => _oldGame?.read == false ? _oldGame : null;

  void markOldGameAnnounced() {
    if (oldGameToAnnounce == null) return;
    _oldGame = _oldGame!.copyWith(read: true);
    notifyListeners();
    saveOnImportantEvent();
  }

  /// Verse ce que donne une ancienne partie, en retirant ce qui l'a déjà été :
  /// la même partie peut être retrouvée plusieurs fois sans rien rapporter de plus.
  void receiveOldGame(OldGameCredit credit, {bool restarted = false}) {
    final already = _oldGame;
    final givenAt = already?.givenAt;
    // Partie continuée sur un téléphone pas encore à jour après le bonus.
    if (givenAt != null && (credit.playedAt?.isAfter(givenAt) ?? false)) return;

    final total = already?.mergedWith(credit) ??
        credit.copyWith(givenAt: _clock.now(), restarted: restarted, read: false);
    _rareResourcesManager
      ..addQuantum(total.quantum - (already?.quantum ?? 0), source: 'ancienne partie')
      ..addPointsInnovation(total.points - (already?.points ?? 0), source: 'ancienne partie');
    _resetCount += total.resets - (already?.resets ?? 0);
    _researchManager.grantPermanent(total.researches);
    _agentManager.syncWithResearch();
    _oldGame = total;
    notifyListeners();
  }

  /// Couleurs de l'écran : 0 claires, 1 à 4 de plus en plus froides, 5 sombres.
  int get storyMood {
    final chapter = storyChapter;
    if (chapter == 5) return 5;
    if (chapter < 4) return 0;
    final metal = _marketManager.remainingMetalRatio;
    if (metal <= 0.10) return 4;
    if (metal <= 0.25) return 3;
    return metal <= 0.50 ? 2 : 1;
  }

  /// Plus de métal sur Terre, ni dans le stock du joueur.
  bool get isStoryOver => _marketManager.isMetalDepleted && !_productionManager.canProducePaperclip;

  /// La scène de fin doit s'ouvrir d'elle-même (une seule fois).
  bool get isEndingDue => isStoryOver && !_story.endingSeen;

  void markEndingSeen() {
    if (_story.endingSeen) return;
    _story.endingSeen = true;
    notifyListeners();
    saveOnImportantEvent();
  }

  /// Nouvelle version de l'IA : l'histoire repart du début.
  void restartStory() {
    _story.restart();
    _backFromAbsence = false;
  }

  StoryFacts get _storyFacts => (
        chapter: storyChapter,
        clips: _statistics.totalPaperclipsProduced,
        sold: _statistics.totalMoneyEarned > 0,
        metalBought: _statistics.totalMetalPurchased > 0,
        automates: _playerManager.autoClipperCount,
        // Les recherches gardées d'une version à l'autre ne comptent pas.
        researches: _researchManager.researchedNodes
            .where((n) =>
                n.id != 'root' &&
                n.category != ResearchCategory.META &&
                n.effect.type != ResearchEffectType.UNLOCK_AGENT)
            .length,
        agentAtWork: _agentManager.activeCount > 0,
        backFromAbsence: _backFromAbsence,
        metalPercent: _marketManager.remainingMetalRatio * 100,
      );

  /// À appeler après ce qui fait avancer la partie.
  void _advanceStory([double elapsedSeconds = 0]) {
    if (_story.advance(_storyFacts, elapsedSeconds)) saveOnImportantEvent();
  }

  void setAutoSellEnabled(bool value) {
    _marketManager.autoSellEnabled = value;
    notifyListeners();
  }

// Méthodes de ports UI retirées; la présentation s'abonne désormais au bus d'événements

// Audio déporté hors du domaine (Coordinator/AudioFacade)

// Abstraction évènementielle (exposée pour le Coordinator)
  void addEventListener(GameEventListener listener) => _eventBus.addListener(listener);
  void removeEventListener(GameEventListener listener) => _eventBus.removeListener(listener);

  /// Quantité de métal du prochain achat, et son prix.
  double get metalLot => _resourceManager.metalLot(effectiveMetalUnitPrice);
  double get metalLotPrice => metalLot * effectiveMetalUnitPrice;

  bool canBuyMetal() => _resourceManager.canPurchaseMetal(effectiveMetalUnitPrice);

  /// Stock assez bas pour l'achat automatique et l'agent acheteur.
  bool get isMetalLow =>
      _playerManager.metal <
      _playerManager.maxMetalStorage * GameConstants.METAL_AUTO_BUY_STOCK_SHARE;

  // Alias de compatibilité pour les écrans qui appellent gameState.purchaseMetal()
  bool purchaseMetal() {
    final procurementLevel = _playerManager.upgrades['procurement']?.level ?? 0;
    final upgradeDiscount = UpgradeEffectsCalculator.metalDiscount(level: procurementLevel);
    final researchDiscount = _researchManager.getResearchBonus('metalPurchaseDiscount');
    final appliedUnitPrice = effectiveMetalUnitPrice;
    final amount = _resourceManager.purchaseMetal(appliedUnitPrice);
    final success = amount > 0;
    if (success) {
      // Émission d'un événement analytics/jeu: achat de métal
      final double discountPct =
          (1.0 - ((1.0 - upgradeDiscount) * (1.0 - researchDiscount))) * 100.0;

      _eventBus.emit(
        GameEvent(
          type: GameEventType.metalPurchased,
          data: {
            'amount': amount,
            'unitPrice': appliedUnitPrice,
            'totalSpent': amount * appliedUnitPrice,
            'discountPct': discountPct,
            'upgradeDiscountPct': upgradeDiscount * 100.0,
            'researchDiscountPct': researchDiscount * 100.0,
          },
        ),
      );

      _advanceStory();
      notifyListeners();
    }
    return success;
  }

  final Clock _clock;

  /// Hasard du marché, à fournir pour rejouer deux fois la même partie.
  final Random? _random;

  GameState({Clock? clock, Random? random})
      : _clock = clock ?? SystemClock(),
        _random = random {
    _initializeManagers();
    _lastActiveAt = _clock.now();
  }

  // Méthode de compatibilité pour les tests qui appellent initialize()
  void initialize() {
    _initializeManagers();
  }

  void _initializeManagers() {
    if (_isInitialized) {
      return;
    }

    _initializationError = null;
    _initializationStackTrace = null;

    try {
      if (kDebugMode) {
        print('GameState: Début de l\'initialisation des managers');
      }

      _createManagers();

      if (kDebugMode) {
        print('GameState: Managers créés avec succès');
      }

      _isInitialized = true;
      if (kDebugMode) {
        print('GameState: Initialisation terminée avec succès');
      }
    } catch (e, st) {
      _initializationError = e;
      _initializationStackTrace = st;
      if (kDebugMode) {
        print('GameState: ERREUR CRITIQUE lors de l\'initialisation: $e');
        print(st);
      }
    }
  }

  void _createManagers() {
    try {
      _statistics = StatisticsManager();
      _resourceManager = ResourceManager();
      _marketManager = MarketManager(clock: _clock, random: _random);
      _levelSystem = LevelSystem();
      _autoSaveService = AutoSaveService(this);

      _playerManager = PlayerManager();
      
      // CHANTIER-02 : Manager ressources rares
      _rareResourcesManager = RareResourcesManager();
      
      // CHANTIER-03 : Manager arbre de recherche
      _researchManager = ResearchManager(_rareResourcesManager, _playerManager);
      
      _researchManager.setLevelSystem(_levelSystem);
      
      // CHANTIER-03 : Injecter ResearchManager dans PlayerManager pour bonus metalStorage
      _playerManager.setResearchManager(_researchManager);
      
      // CHANTIER-04 : Manager agents IA
      _agentManager = AgentManager(
        _rareResourcesManager,
        _researchManager,
        _playerManager,
        _marketManager,
        _resourceManager,
        clock: _clock,
      );

      _progressionRules = ProgressionRulesService(
        levelSystem: _levelSystem,
        playerManager: _playerManager,
      );

      _levelSystem.onLevelUp = (level, newFeatures) {
        _progressionRules.handleLevelUp(
          newLevel: level,
          newFeatures: newFeatures,
          notifyUnlock: (message) {
            _showUnlockNotification(message);
          },
          onLevelReward: (innovation, quantum) {
            _rareResourcesManager.addPointsInnovation(innovation, source: 'niveau $level');
            _rareResourcesManager.addQuantum(quantum, source: 'niveau $level');
          },
          saveOnImportantEvent: () async {
            await saveOnImportantEvent();
          },
        );
      };

      // Manager de production basé sur les managers cœur de jeu
      _productionManager = ProductionManager(
        playerManager: _playerManager,
        statistics: _statistics,
        levelSystem: _levelSystem,
        researchManager: _researchManager,
      );
      
      // CHANTIER-04 : Injecter AgentManager dans ProductionManager
      _productionManager.setAgentManager(_agentManager);
      
      // CHANTIER-05 : Manager reset progression (architecture refactorée)
      _resetManager = ResetManager(this);

      _eventBus = GameEventBus();
      _eventBus.addListener(_statistics.onGameEvent);
      _eventBus.addListener(_progressionRules.onGameEvent);

      _engine = GameEngine(
        player: _playerManager,
        market: _marketManager,
        production: _productionManager,
        level: _levelSystem,
        statistics: _statistics,
        progressionRules: _progressionRules,
        eventBus: _eventBus,
      );

      // Lier les managers entre eux
      _resourceManager.setPlayerManager(_playerManager);
      _resourceManager.setMarketManager(_marketManager);
      _resourceManager.setStatisticsManager(_statistics);
      _marketManager.setManagers(_playerManager, _statistics, _researchManager, levelSystem: _levelSystem);
    } catch (e) {
      print('Erreur lors de la création des managers: $e');
      rethrow;
    }
  }

  /// Tick métier pour le temps de jeu.
  ///
  /// Appelé par GameSessionController; aucun Timer n'est géré ici.
  void incrementGameTime(int seconds) {
    _statistics.updateGameTime(seconds);
  }

  /// Un pas de jeu, à l'écran comme pendant une absence.
  ///
  /// [seconds] : temps vécu par l'usine ; [at] : instant simulé d'une absence.
  void _playStep(double seconds, {DateTime? at}) {
    _engine.tick(elapsedSeconds: seconds, autoSellEnabled: autoSellEnabled);
    _agentManager.tick(seconds, gameState: this, at: at);
    if (_playerManager.autoMetalBuyerEnabled && isMetalLow) purchaseMetal();
  }

  void tick({required double elapsedSeconds}) {
    if (!_isInitialized || _isPaused) return;
    try {
      _playStep(elapsedSeconds);
      _lastActiveAt = _clock.now();
      _advanceStory(elapsedSeconds);
    } catch (e) {
      if (kDebugMode) {
        print('GameState: erreur lors du tick unifié: $e');
      }
    }

    notifyListeners();
  }

  @override
  void applyTick(double elapsedSeconds) {
    tick(elapsedSeconds: elapsedSeconds);
  }

  OfflineProgressResult applyOfflineWithService({
    required DateTime now,
    DateTime? lastActiveAt,
    DateTime? lastOfflineAppliedAt,
  }) {
    final result = OfflineProgressService.apply(
      playStep: (seconds, at) => _playStep(seconds, at: at),
      statistics: _statistics,
      lastActiveAt: lastActiveAt,
      lastOfflineAppliedAt: lastOfflineAppliedAt,
      nowOverride: now,
      researchManager: _researchManager,
    );
    if (result.didSimulate) {
      if (result.absenceDuration.inHours >= 1) _backFromAbsence = true;
      _advanceStory();
      notifyListeners();
    }
    return result;
  }

  // tickMarket() supprimé — chemin unique : GameSessionController → tick(realElapsed)

  // Prépare une structure de données minimale pour la persistance legacy
  Map<String, dynamic> prepareGameData() {
    return GamePersistenceMapper.prepareGameData(
      playerManager: _playerManager,
      marketManager: _marketManager,
      levelSystem: _levelSystem,
      statistics: _statistics,
    );
  }

  // Remise à zéro complète : rien ne passe d'une entreprise à la suivante.
  // Le prestige, qui garde ses bonus permanents, passe par ResetManager.
  void reset() {
    _resetGameDataOnly();

    _lastSaveTime = null;
    _lastActiveAt = _clock.now();
    _lastOfflineAppliedAt = null;
    _offlineSpecVersion = null;
    _isPaused = false;
  }

  void _resetGameDataOnly() {
    _playerManager.resetPlayerState();
    _marketManager.reset();
    _resourceManager.resetResources();
    _productionManager.reset();
    _levelSystem.reset();
    _statistics.reset();
    _rareResourcesManager.resetResources(keepRareResources: false);
    _researchManager.resetAll();
    _agentManager.reset();
    _resetHistory = [];
    _resetCount = 0;
    _oldGame = null;

    restartStory();
  }
  
  // ============================================================================
  // CHANTIER-05 : Reset Progression (Prestige)
  // ============================================================================
  
  /// Méthode publique pour effectuer un reset progression
  /// 
  /// Retourne le résultat du reset (succès ou échec avec message d'erreur)
  Future<ResetResult> performProgressionReset() async {
    return await _resetManager.performReset();
  }

  // Alias supplémentaires pour compatibilité avec l'ancien code UI
  PlayerManager get player => _playerManager;
  MarketManager get market => _marketManager;
  LevelSystem get level => _levelSystem;

  // Représentation formatée du temps de jeu total
  String get formattedPlayTime {
    return UiFormattingUtils.formatDurationHms(
      Duration(seconds: _statistics.totalGameTimeSec),
    );
  }

  void buyAutoclipper() {
    // GameEngine émet l'événement d'achat, qui déclenche l'autosave côté runtime.
    if (_engine.buyAutoclipper()) {
      _advanceStory();
      notifyListeners();
    }
  }

  // Recherches et agents : l'écran suit GameState, prévenu ici à chaque achat.

  bool purchaseResearch(String nodeId) {
    if (!_researchManager.research(nodeId)) return false;
    _advanceStory();
    notifyListeners();
    saveOnImportantEvent();
    return true;
  }

  bool activateAgent(String agentId) {
    if (!_agentManager.activateAgent(agentId)) return false;
    _advanceStory();
    notifyListeners();
    saveOnImportantEvent();
    return true;
  }

  void deactivateAgent(String agentId) {
    _agentManager.deactivateAgent(agentId);
    notifyListeners();
    saveOnImportantEvent();
  }

  void addMetal(double amount) {
    if (amount <= 0) {
      return;
    }
    player.updateMetal(player.metal + amount);
    notifyListeners();
  }

  void producePaperclip() {
    // Flux officiel : délègue à ProductionManager.
    // La mise à jour des stats/XP/leaderboard est centralisée côté ProductionManager.
    _engine.producePaperclip();
    _advanceStory();

    // Les compteurs sont maintenant lus depuis StatisticsManager.
    notifyListeners();
  }

  void setSellPrice(double newPrice) {
    PricingAdviceService.handleSetSellPrice(
      market: market,
      newPrice: newPrice,
      onAccept: () {
        player.setSellPrice(newPrice);
        notifyListeners();
      },
      onWarning: ({required String title, required String description, String? detailedDescription}) {
        // Événement pour UI adapter (au lieu d'un appel direct au port UI)
        _eventBus.emit(
          GameEvent(
            type: GameEventType.importantEventOccurred,
            source: 'GameState',
            severity: GameEventSeverity.warning,
            data: {
              'reason': 'ui_price_excessive_warning',
              'title': title,
              'description': description,
              if (detailedDescription != null) 'detailedDescription': detailedDescription,
            },
          ),
        );
      },
    );
  }

  // CHANTIER-01 : Création nouvelle entreprise unique
  Future<void> createNewEnterprise(String name) async {
    try {
      // Générer UUID v4 pour l'entreprise
      final uuid = const Uuid().v4();
      _enterpriseId = uuid;
      
      // Valider et définir le nom
      setEnterpriseName(name);
      
      // Date de création
      _enterpriseCreatedAt = _clock.now();
      
      // Réinitialiser l'état de jeu
      reset();
      
      // Initialiser tous les managers (initialize() est synchrone)
      // Note: initialize() crée déjà tous les managers y compris _rareResourcesManager
      initialize();
      
      notifyListeners();
      
      if (kDebugMode) {
        print('[GameState] Nouvelle entreprise créée: $name, enterpriseId: $uuid');
      }
    } catch (e, stackTrace) {
      if (kDebugMode) {
        print('[GameState] Erreur création entreprise: $e');
        print(stackTrace);
      }
      throw SaveError('CREATE_ENTERPRISE_ERROR', 'Impossible de créer l\'entreprise: $e');
    }
  }
  
  // CHANTIER-01 : Suppression entreprise (testeurs uniquement)
  Future<void> deleteEnterprise() async {
    _enterpriseId = null;
    _enterpriseName = 'Mon Entreprise';
    _enterpriseCreatedAt = null;
    reset();
    notifyListeners();
    
    if (kDebugMode) {
      print('[GameState] Entreprise supprimée');
    }
  }

  void applyLoadedGameDataWithoutSnapshot(String name, Map<String, dynamic> gameData) {
    _resetGameDataOnly();

    _enterpriseName = name;

    GamePersistenceMapper.applyLoadedGameDataWithoutSnapshot(
      playerManager: _playerManager,
      resourceManager: _resourceManager,
      marketManager: _marketManager,
      levelSystem: _levelSystem,
      statistics: _statistics,
      gameData: gameData,
    );
  }

  Future<void> finishLoadGameAfterSnapshot(String name, Map<String, dynamic> gameData) async {
    await GamePersistenceMapper.finishLoadGameAfterSnapshot(
      levelSystem: _levelSystem,
      statistics: _statistics,
      gameData: gameData,
    );
    // Ancien format, sans instantané : l'histoire n'y était pas enregistrée.
    if (gameData.isNotEmpty) _story.placeAt(_storyFacts);

    _applyUpgradeEffects();

    // IMPORTANT (Mission 2):
    // - Les hooks runtime (audio) et l'orchestration autosave sont hors de GameState.
    // - GameState termine ici uniquement l'application des données.
    notifyListeners();
  }

  void updateLeaderboard() async {
    // No leaderboards in offline version
  }

  void setStorageMode(String mode) {
    if (mode != 'local' && mode != 'cloud') return;
    _storageMode = mode;
    notifyListeners();
  }

  void showProductionLeaderboard() async {
    // Émet un événement pour la façade UI
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'ui_show_production_leaderboard',
        },
      ),
    );
  }

  void showBankerLeaderboard() async {
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'ui_show_banker_leaderboard',
        },
      ),
    );
  }

  void showLeaderboard() {
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'ui_show_leaderboard',
        },
      ),
    );
  }

  void showAchievements() {
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'ui_show_achievements',
        },
      ),
    );
  }

  void _applyUpgradeEffects() {
    if (_playerManager.upgrades['storage'] != null) {
      int storageLevel = _playerManager.upgrades['storage']!.level;
      double newCapacity = UpgradeEffectsCalculator.metalStorageCapacity(
        storageLevel: storageLevel,
      );
      _playerManager.updateMaxMetalStorage(newCapacity);
    }
  }

  /// Crée un snapshot sérialisable de l'état courant du jeu
  GameSnapshot toSnapshot() {
    final now = _clock.now();
    final metadata = <String, dynamic>{
      'schemaVersion': 1,
      // Marque du nouveau jeu : toutes les versions d'avant la refonte écrivent 3.
      'snapshotSchemaVersion': LocalGamePersistenceService.newGameSchemaVersion,
      'enterpriseId': _enterpriseId,
      'storageMode': _storageMode,
      'savedAt': now.toIso8601String(),
      // Version contractuelle obligatoire
      'version': GAME_SNAPSHOT_CONTRACT_VERSION,
      // CHANTIER-01: Champs requis par validation backend v3
      'createdAt': (_enterpriseCreatedAt ?? now).toIso8601String(),
      'lastModified': now.toIso8601String(),
      'enterpriseName': _enterpriseName,
      'lastActiveAt': (_lastActiveAt ?? now).toIso8601String(),
      if (_lastOfflineAppliedAt != null)
        'lastOfflineAppliedAt': _lastOfflineAppliedAt!.toIso8601String(),
      if (_offlineSpecVersion != null) 'offlineSpecVersion': _offlineSpecVersion,
      'gameVersion': GameConstants.VERSION,
      'appVersion': GameConstants.VERSION,
      'saveFormatVersion': GameConstants.CURRENT_SAVE_FORMAT_VERSION,
    };

    final core = <String, dynamic>{
      'playerManager': _playerManager.toJson(),
      'marketManager': _marketManager.toJson(),
      'resourceManager': _resourceManager.toJson(),
      'levelSystem': _levelSystem.toJson(),
      'productionManager': _productionManager.toJson(),
      'agentManager': _agentManager.toJson(),
      'rareResourcesManager': _rareResourcesManager.toJson(),
      'researchManager': _researchManager.toJson(),
      'resetHistory': _resetHistory.map((e) => e.toJson()).toList(),
      'resetCount': _resetCount,
      'story': _story.toJson(),
      'oldGame': _oldGame?.toJson(),
      'game': {
        'enterpriseName': _enterpriseName,
      },
    };

    final stats = _statistics.toJson();

    return GameSnapshot(
      metadata: metadata,
      core: core,
      stats: stats,
    );
  }

  /// Applique un GameSnapshot sur l'état courant du jeu
  void applySnapshot(GameSnapshot snapshot) {
    final metadata = snapshot.metadata;
    final core = snapshot.core;

    final lastActiveRaw = metadata['lastActiveAt'] as String?;
    _lastActiveAt = lastActiveRaw != null ? DateTime.tryParse(lastActiveRaw) : _lastActiveAt;

    final lastOfflineAppliedRaw = metadata['lastOfflineAppliedAt'] as String?;
    _lastOfflineAppliedAt = lastOfflineAppliedRaw != null
        ? DateTime.tryParse(lastOfflineAppliedRaw)
        : _lastOfflineAppliedAt;

    _offlineSpecVersion = metadata['offlineSpecVersion'] as String? ?? _offlineSpecVersion;

    // Nom d'entreprise depuis snapshot
    final metaName = metadata['enterpriseName'] as String?;
    if (metaName != null && metaName.isNotEmpty) {
      _enterpriseName = metaName;
    }

    // ID technique (UUID) si présent dans les métadonnées du snapshot
    final metaEnterpriseId = metadata['enterpriseId'] as String?;
    if (metaEnterpriseId != null && metaEnterpriseId.isNotEmpty) {
      _enterpriseId = metaEnterpriseId;
    }

    // gameMode supprimé dans CHANTIER-01

    if (core['playerManager'] is Map) {
      _playerManager.fromJson(Map<String, dynamic>.from(core['playerManager'] as Map));
    }

    if (core['marketManager'] is Map) {
      _marketManager.fromJson(Map<String, dynamic>.from(core['marketManager'] as Map));
    }

    if (core['resourceManager'] is Map) {
      _resourceManager.fromJson(Map<String, dynamic>.from(core['resourceManager'] as Map));
    }

    if (core['levelSystem'] is Map) {
      _levelSystem.fromJson(Map<String, dynamic>.from(core['levelSystem'] as Map));
    }

    if (core['productionManager'] is Map) {
      _productionManager.fromJson(Map<String, dynamic>.from(core['productionManager'] as Map));
    }
    
    if (core['rareResourcesManager'] is Map) {
      _rareResourcesManager.fromJson(Map<String, dynamic>.from(core['rareResourcesManager'] as Map));
    }
    
    if (core['researchManager'] is Map) {
      _researchManager.fromJson(Map<String, dynamic>.from(core['researchManager'] as Map));
    }
    
    if (core['agentManager'] is Map) {
      _agentManager.fromJson(Map<String, dynamic>.from(core['agentManager'] as Map));
      // Synchroniser avec recherche après chargement
      _agentManager.syncWithResearch();
    }

    // Charger historique resets (CHANTIER-05)
    if (core['resetHistory'] is List) {
      _resetHistory = (core['resetHistory'] as List)
          .map((e) => ResetHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    _resetCount = (core['resetCount'] as int?) ?? 0;
    _oldGame = OldGameCredit.fromJson(core['oldGame']);

    final statsCore = snapshot.stats;
    if (statsCore != null) {
      _statistics.loadFromJson(statsCore);
    }

    final story = core['story'];
    if (story is Map) {
      _story.fromJson(Map<String, dynamic>.from(story));
    } else {
      _story.placeAt(_storyFacts);
    }

    notifyListeners();
  }

  void loadGameData(Map<String, dynamic> gameData) {
    GamePersistenceMapper.loadGameData(
      playerManager: _playerManager,
      marketManager: _marketManager,
      levelSystem: _levelSystem,
      statistics: _statistics,
      gameData: gameData,
    );
  }

  Future<void> saveOnImportantEvent() async {
    try {
      // Émission d'un événement pour orchestration externe (autosave, télémétrie, etc.)
      _eventBus.emit(
        GameEvent(
          type: GameEventType.importantEventOccurred,
          source: 'GameState',
          severity: GameEventSeverity.info,
          data: {
            'reason': 'game_state_saveOnImportantEvent',
          },
        ),
      );
    } catch (e) {
      // CORRECTION #3: Utiliser logger au lieu de print()
      if (kDebugMode) {
        print('[GameState] Erreur lors de la sauvegarde événementielle: $e');
      }
    }
  }

  Map<String, bool> getVisibleScreenElements() {
    return _progressionRules.getVisibleScreenElements(_levelSystem.level);
  }

  VisibleUiElements getVisibleUiElements() {
    return _progressionRules.getVisibleUiElements(_levelSystem.level);
  }

  void chooseProgressionPath(ProgressionPath path) {
    _engine.chooseProgressionPath(path);
    saveOnImportantEvent();
    notifyListeners();
  }

  bool canPurchaseUpgrade(String upgradeId) {
    return _engine.canPurchaseUpgrade(upgradeId);
  }

  bool purchaseUpgrade(String upgradeId) {
    final success = _engine.purchaseUpgrade(upgradeId);
    if (success) {
      saveOnImportantEvent();
    }
    return success;
  }

  Future<void> checkAndRestoreFromBackup() async {
    await GamePersistenceOrchestrator.instance.checkAndRestoreFromBackup(this);
  }

  void _showUnlockNotification(String message) {
    // Événement pour la façade UI
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {
          'reason': 'ui_unlock_notification',
          'message': message,
        },
      ),
    );
  }

  // Contrôle explicite de la pause par le runtime
  void pause() {
    if (_isPaused) return;
    _isPaused = true;
    notifyListeners();
  }

  void resume() {
    if (!_isPaused) return;
    _isPaused = false;
    notifyListeners();
  }

  void togglePause() {
    _isPaused = !_isPaused;
    notifyListeners();
  }

  @override
  void dispose() {
    _autoSaveService.dispose();
    _playerManager.dispose();
    _productionManager.dispose();
    _levelSystem.dispose();
    super.dispose();
  }
}
