// lib/models/game_state.dart
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'dart:math';
import '../services/persistence/game_snapshot.dart';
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

import '../services/auto_save_service.dart';
import '../services/save_game.dart';
import '../services/offline_progress_service.dart';
import '../services/format/game_format.dart';
import '../services/progression/progression_rules_service.dart';
import '../services/persistence/game_persistence_mapper.dart';
import '../services/pricing/pricing_advice_service.dart';
import '../gameplay/game_engine.dart';
import '../gameplay/events/bus/game_event_bus.dart';
import '../gameplay/events/game_event.dart';
import '../services/runtime/clock.dart';
import '../core/constants/constantes.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'camille_events.dart';
import 'story.dart';
import 'research_node.dart';

/// Ce qui empêche l'achat de métal.
enum MetalBlock { money, full, earth }

typedef MetalOffer = ({double amount, double price, MetalBlock? block, double missing});

typedef GameRates = ({
  double made,
  double metalUsed,
  Duration? metalLasts,
  double demand,
  double sold,
  double stockChange,
  double earned,
});

class GameState extends ChangeNotifier {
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
  late final EventSchedule _events = EventSchedule(_random ?? Random());
  bool _backFromAbsence = false;
  LevelUps? _levelUps;

  bool _isInitialized = false;
  Object? _initializationError;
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
  DateTime? _lastActiveAt;
  DateTime? _lastOfflineAppliedAt;
  String? _offlineSpecVersion;
  bool _isPaused = false;
  final String _storageMode = 'local'; // 'local' | 'cloud'

  void markLastActiveAt(DateTime value) {
    _lastActiveAt = value;
  }

  void markLastOfflineAppliedAt(DateTime value) {
    _lastOfflineAppliedAt = value;
  }

  void markOfflineSpecVersion(String value) {
    _offlineSpecVersion = value;
  }

  /// Demande au runtime de compter l'absence : à chaque partie ouverte, ou
  /// remplacée par la version en ligne.
  void requestAbsence() {
    if (!_isInitialized) return;
    _eventBus.emit(
      GameEvent(
        type: GameEventType.importantEventOccurred,
        source: 'GameState',
        severity: GameEventSeverity.info,
        data: {'reason': 'offline_progress_request'},
      ),
    );
  }

  AutoSaveService get autoSaveService => _autoSaveService;

  // Accès lecture aux métadonnées offline (pour Coordinator)
  DateTime? get lastActiveAt => _lastActiveAt;
  DateTime? get lastOfflineAppliedAt => _lastOfflineAppliedAt;

  // Getters publics
  StatisticsManager get statistics => _statistics;
  bool get isInitialized => _isInitialized;
  Object? get initializationError => _initializationError;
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

  void setEnterpriseName(String name) {
    final trimmed = name.trim();
    if (trimmed.length < 3) {
      throw ArgumentError('Enterprise name must be at least 3 characters');
    }
    if (trimmed.length > 30) {
      throw ArgumentError('Enterprise name cannot exceed 30 characters');
    }
    final validChars = GameConstants.ENTERPRISE_NAME_PATTERN;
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

  // CHANTIER-05 : Méthodes historique resets
  void addResetEntry(ResetHistoryEntry entry) {
    _resetHistory.add(entry);
    _resetCount++;
    notifyListeners();
  }
  
  PlayerManager get playerManager => _playerManager;
  MarketManager get marketManager => _marketManager;
  LevelSystem get levelSystem => _levelSystem;
  bool get isPaused => _isPaused;
  ProductionManager get productionManager => _productionManager;

  double get effectiveMetalUnitPrice {
    final researchDiscount = _researchManager.getResearchBonus('metalPurchaseDiscount');
    return _marketManager.marketMetalPrice *
        (1.0 - researchDiscount) *
        _events.factor(EventTarget.metalPrice);
  }

  double get effectiveAutoclipperCost => _productionManager.calculateAutoclipperCost();

  bool get autoSellEnabled => _marketManager.autoSellEnabled;

  // Ouverture des onglets et des achats. Les niveaux sont dans GameConstants.

  /// La vente automatique coupée ne se réactive que dans le Marché : il reste
  /// ouvert dans ce cas, pour ne jamais bloquer une partie.
  bool get isMarketUnlocked =>
      _levelSystem.level >= GameConstants.MARKET_UNLOCK_LEVEL || !autoSellEnabled;

  bool get isUpgradesUnlocked => _levelSystem.level >= GameConstants.UPGRADES_UNLOCK_LEVEL;

  /// Points d'innovation, quantum et agents : rien n'en est montré avant.
  bool get isLabUnlocked =>
      _levelSystem.level >= GameConstants.LAB_UNLOCK_LEVEL || hadLabBefore(null);

  /// Le Labo était déjà ouvert avant ces niveaux : le joueur a recommencé, reçu le
  /// bonus d'ancien joueur, ou gagné des points quand ils venaient plus tôt. Il ne
  /// perd alors ni ses points ni ses agents de vue.
  bool hadLabBefore(LevelUps? ups) =>
      totalResets > 0 ||
      _oldGame != null ||
      _rareResourcesManager.innovationPointsLifetime > (ups?.innovation ?? 0) ||
      _rareResourcesManager.quantumLifetime > (ups?.quantum ?? 0);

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

  /// Tout ce que l'IA et Camille se sont écrit, du plus ancien au plus récent.
  /// Une nouvelle liste à chaque message.
  List<ChatMessage> get conversation => _story.thread;

  /// Plus ni métal, ni trombone, ni de quoi acheter un lot : sans aide, la partie
  /// s'arrêterait là. Jamais quand la Terre est vide, où c'est la fin qui s'ouvre.
  bool get needsRescueMetal =>
      !_marketManager.isMetalDepleted &&
      !_productionManager.canProducePaperclip &&
      _playerManager.paperclips < 1 &&
      _playerManager.money < GameConstants.METAL_PACK_AMOUNT * effectiveMetalUnitPrice;

  /// Donne un peu de métal, pris sur ce qui reste sur Terre.
  bool takeRescueMetal() {
    if (!needsRescueMetal) return false;
    const amount = GameConstants.RESCUE_METAL;
    _playerManager.updateMetal(_playerManager.metal + amount);
    _marketManager.updateMarketStock(_marketManager.marketMetalStock - amount);
    notifyListeners();
    saveOnImportantEvent();
    return true;
  }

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
    // L'accueil d'une nouvelle version, tant que rien d'autre ne s'est dit.
    if (_resetCount > 0 && _story.isAtStart) _story.restart(again: true);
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
  bool get isEndingDue => isStoryOver && !_story.endingSeen && !_story.isCatchingUp;

  void markEndingSeen() {
    if (_story.endingSeen) return;
    _story.endingSeen = true;
    notifyListeners();
    saveOnImportantEvent();
  }

  /// Nouvelle version de l'IA : l'histoire repart du début, à la suite de la
  /// conversation.
  void restartStory() {
    _story.restart(again: true, keepThread: true);
    _events.reset();
    _levelUps = null;
    _backFromAbsence = false;
  }

  /// Niveaux gagnés que le joueur n'a pas encore vus. Leur prime est déjà versée.
  LevelUps? get levelUps => _levelUps;

  /// Le joueur a fermé l'écran qui montrait [seen].
  void markLevelUpsSeen(LevelUps seen) {
    if (_levelUps == null) return;
    _levelUps = _levelUps!.without(seen);
    notifyListeners();
    saveOnImportantEvent();
  }

  /// Écrit à Camille ce qu'affichera l'écran de niveau.
  void _sendLevelMessages(int from, int to) {
    for (final level in LevelUps.messagesBetween(from, to)) {
      _story.post(ChatMessage(Speaker.ai, LevelTexts.message(level), level: level));
    }
  }

  StoryFacts get _storyFacts => (
        chapter: storyChapter,
        level: _levelSystem.level,
        again: _resetCount > 0,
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
        metalMissing: !_marketManager.isMetalDepleted && !_productionManager.canProducePaperclip,
        stuck: needsRescueMetal,
        salesCut: !autoSellEnabled && !isStoryOver,
      );

  /// Le bilan d'absence est ouvert par-dessus les messages de l'IA.
  bool isStoryHidden = false;
  bool _isAbsent = false;

  /// À appeler après ce qui fait avancer la partie.
  void _advanceStory([double elapsedSeconds = 0]) {
    // Un message qu'on ne peut pas lire attend.
    if (_isAbsent || isStoryHidden) return;
    if (_story.advance(_storyFacts, elapsedSeconds)) saveOnImportantEvent();
  }

  // ---------------------------------------------------------------------------
  // Événements annoncés par Camille
  // ---------------------------------------------------------------------------

  /// Celui dont l'effet dure encore.
  CamilleEvent? get event => _events.current;

  /// Temps restant à l'événement qui s'arrête à [until], par défaut celui en
  /// cours ; rien s'il est terminé.
  Duration? eventLeft([DateTime? until]) {
    final end = _events.until;
    if (end == null || (until != null && !until.isAtSameMomentAs(end))) return null;
    final left = end.difference(now);
    return left > Duration.zero ? left : null;
  }

  EventFacts get _eventFacts {
    final earned = rates.earned;
    final money = _playerManager.money;
    final metal = _playerManager.metal;
    const pack = GameConstants.METAL_PACK_AMOUNT;
    return (
      level: _levelSystem.level,
      automates: _playerManager.autoClipperCount,
      producing: _productionManager.canProducePaperclip,
      selling: autoSellEnabled,
      metalPercent: _marketManager.remainingMetalRatio * 100,
      price: _playerManager.sellPrice,
      competitor: _marketManager.competitorPrice,
      money: money,
      gift: max(20.0, (earned * 120).roundToDouble()),
      bill: min(earned * 60, money * 0.10).floorToDouble(),
      scrap: (_playerManager.maxMetalStorage * 0.10).floorToDouble(),
      // Sans vider la Terre : c'est au joueur de le faire.
      scrapRoom: min(_playerManager.maxMetalStorage - metal, _marketManager.marketMetalStock - pack),
      // Il fabrique encore, et pourrait racheter du métal même plus cher.
      solid: _productionManager.canProducePaperclip &&
          (metal >= pack || money * 0.90 >= 1.5 * pack * effectiveMetalUnitPrice),
    );
  }

  void _startEventWhenDue(double elapsedSeconds) {
    if (!_events.elapse(elapsedSeconds, _levelSystem.level)) return;
    // Il attend qu'on puisse le lire, et que la partie ne soit ni bloquée ni finie.
    if (isStoryHidden ||
        needsRescueMetal ||
        _marketManager.isMetalDepleted ||
        !_story.isRead(elapsedSeconds)) {
      return;
    }
    final facts = _eventFacts;
    final event = _events.pick(facts);
    if (event == null) return;
    final until = _events.start(event, now);
    final auto = facts.metalPercent <= camilleSilentAt;
    _story.post(ChatMessage(
      Speaker.camille,
      _events.text(event, auto: auto),
      auto: auto,
      level: facts.level,
      title: event.title,
      effect: switch (event.target) {
        EventTarget.money => _applyMoney(event.good ? facts.gift : -facts.bill),
        EventTarget.metal => _applyScrap(facts.scrap),
        _ => event.effect,
      },
      until: until,
      good: event.good,
    ));
    saveOnImportantEvent(always: true);
  }

  String _applyMoney(double amount) {
    _playerManager.updateMoney(_playerManager.money + amount);
    return EventTexts.money(GameFormat.money(amount.abs()), good: amount > 0);
  }

  String _applyScrap(double amount) {
    _playerManager.updateMetal(_playerManager.metal + amount);
    _marketManager.updateMarketStock(_marketManager.marketMetalStock - amount);
    return EventTexts.metal(GameFormat.upToOneDecimal(amount));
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

  // ---------------------------------------------------------------------------
  // Métal choisi par le joueur
  // ---------------------------------------------------------------------------

  int get metalLotChoice => _playerManager.metalLotChoice;

  void setMetalLotChoice(int choice) {
    _playerManager.setMetalLotChoice(choice);
    notifyListeners();
    saveOnImportantEvent();
  }

  /// Ce que ferait un appui sur le bouton d'achat. La quantité suit le seul
  /// choix du joueur ; « Plein » prend ce que permettent la place, l'argent et
  /// le métal restant sur Terre.
  MetalOffer get metalOffer {
    final unit = effectiveMetalUnitPrice;
    final choice = _playerManager.metalLotChoice;
    final room = (_playerManager.maxMetalStorage - _playerManager.metal + 1e-6).floorToDouble();
    final earth = _marketManager.marketMetalStock.floorToDouble();
    final money = _playerManager.money;

    var amount = choice.toDouble();
    MetalBlock? block;
    if (choice == 0) {
      final affordable = (money / unit + 1e-6).floorToDouble();
      amount = max(0.0, min(min(room, earth), affordable));
      if (room < 1) {
        block = MetalBlock.full;
      } else if (earth < 1) {
        block = MetalBlock.earth;
      } else if (affordable < 1) {
        block = MetalBlock.money;
        amount = 1;
      }
    } else if (amount > earth) {
      block = MetalBlock.earth;
    } else if (amount > room) {
      block = MetalBlock.full;
    } else if (money < amount * unit) {
      block = MetalBlock.money;
    }
    final price = amount * unit;
    return (
      amount: amount,
      price: price,
      block: block,
      // Arrondi au centime supérieur : « il manque 0,00 € » ne veut rien dire.
      missing: block == MetalBlock.money ? ((price - money) * 100 - 1e-6).ceil() / 100 : 0.0,
    );
  }

  /// Achat au bouton : la quantité choisie, ni plus ni moins.
  bool buyChosenMetal() {
    final offer = metalOffer;
    return offer.block == null && purchaseMetal(lot: offer.amount);
  }

  // ---------------------------------------------------------------------------
  // Taux affichés
  // ---------------------------------------------------------------------------

  /// Ce qui se passe par seconde au rythme actuel, hors appuis sur « Produire ».
  GameRates get rates {
    final perClip = _productionManager.metalPerPaperclip;
    final made = _productionManager.canProducePaperclip
        ? _productionManager.currentProductionRatePerSecond
        : 0.0;
    final metalUsed = made * perClip;
    final price = _playerManager.sellPrice;
    final demand = autoSellEnabled ? _marketManager.expectedDemandPerSecond(price) : 0.0;
    // Sur une minute, on vend la demande, dans la limite du stock et de ce qui
    // sort des automates.
    final sold = min(demand, made + _playerManager.paperclips.floor() / 60);
    return (
      made: made,
      metalUsed: metalUsed,
      metalLasts: metalUsed > 0 ? Duration(seconds: (_playerManager.metal / metalUsed).floor()) : null,
      demand: demand,
      sold: sold,
      stockChange: made - sold,
      earned: sold * _marketManager.effectiveSellPrice(price),
    );
  }

  /// Achat automatique et agent acheteur : sans [lot], le lot suit la place.
  bool purchaseMetal({double? lot}) {
    final researchDiscount = _researchManager.getResearchBonus('metalPurchaseDiscount');
    final appliedUnitPrice = effectiveMetalUnitPrice;
    final amount = _resourceManager.purchaseMetal(appliedUnitPrice, lot: lot);
    final success = amount > 0;
    if (success) {
      // Émission d'un événement analytics/jeu: achat de métal
      final double discountPct = researchDiscount * 100.0;

      _eventBus.emit(
        GameEvent(
          type: GameEventType.metalPurchased,
          data: {
            'amount': amount,
            'unitPrice': appliedUnitPrice,
            'totalSpent': amount * appliedUnitPrice,
            'discountPct': discountPct,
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

  /// L'heure du jeu, pour afficher un temps restant.
  DateTime get now => _clock.now();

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
        clock: _clock,
      );

      _progressionRules = ProgressionRulesService(
        levelSystem: _levelSystem,
        playerManager: _playerManager,
      );

      _playerManager.setLevelSystem(_levelSystem);
      _levelSystem.onLevelUp = (level, newFeatures) {
        final gained = _progressionRules.handleLevelUp(level);
        _rareResourcesManager.addPointsInnovation(gained.innovation, source: 'niveau $level');
        _rareResourcesManager.addQuantum(gained.quantum, source: 'niveau $level');
        _levelUps = _levelUps?.followedBy(gained) ?? gained;
        if (!_isAbsent) _sendLevelMessages(level, level);
        saveOnImportantEvent();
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

      _marketManager.eventFactor = _events.factor;
      _productionManager.eventFactor = _events.factor;

      // Lier les managers entre eux
      _resourceManager.setPlayerManager(_playerManager);
      _resourceManager.setMarketManager(_marketManager);
      _resourceManager.setStatisticsManager(_statistics);
      _marketManager.setManagers(_statistics, _researchManager, levelSystem: _levelSystem);
    } catch (e) {
      print('Erreur lors de la création des managers: $e');
      rethrow;
    }
  }

  /// Un pas de jeu, à l'écran comme pendant une absence.
  ///
  /// [seconds] : temps vécu par l'usine ; [at] : instant simulé d'une absence.
  void _playStep(double seconds, {DateTime? at}) {
    _events.endIfOver(at ?? now);
    _engine.tick(elapsedSeconds: seconds, autoSellEnabled: autoSellEnabled);
    _agentManager.tick(seconds, gameState: this, at: at);
    if (_playerManager.autoMetalBuyerEnabled && isMetalLow) purchaseMetal();
  }

  double _playedSeconds = 0;

  void tick({required double elapsedSeconds}) {
    if (!_isInitialized || _isPaused) return;
    try {
      _playStep(elapsedSeconds);
      // Temps réellement joué : l'absence calculée ne passe pas par ici.
      _playedSeconds += elapsedSeconds;
      _statistics.updateGameTime(_playedSeconds.floor());
      _playedSeconds -= _playedSeconds.floor();
      _lastActiveAt = _clock.now();
      _startEventWhenDue(elapsedSeconds);
      _advanceStory(elapsedSeconds);
    } catch (e) {
      if (kDebugMode) {
        print('GameState: erreur lors du tick unifié: $e');
      }
    }

    notifyListeners();
  }

  OfflineProgressResult applyOfflineWithService({
    required DateTime now,
    DateTime? lastActiveAt,
    DateTime? lastOfflineAppliedAt,
  }) {
    // Personne ne lit pendant l'absence : l'histoire reprend au retour.
    _isAbsent = true;
    final levelBefore = _levelSystem.level;
    final OfflineProgressResult result;
    try {
      result = OfflineProgressService.apply(
        playStep: (seconds, at) => _playStep(seconds, at: at),
        statistics: _statistics,
        lastActiveAt: lastActiveAt,
        lastOfflineAppliedAt: lastOfflineAppliedAt,
        nowOverride: now,
        researchManager: _researchManager,
      );
    } finally {
      _isAbsent = false;
    }
    if (result.didSimulate) {
      _sendLevelMessages(levelBefore + 1, _levelSystem.level);
      if (result.absenceDuration.inHours >= 1) _backFromAbsence = true;
      // Quelques secondes dans un autre écran ne font sauter aucun message.
      if (result.absenceDuration.inMinutes >= 1) {
        _story.catchUp(_storyFacts);
        _events.afterAbsence();
      }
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

    _story.restart();
    _events.reset();
    _levelUps = null;
    _backFromAbsence = false;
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
    _playerManager.updateMaxMetalStorage(GameConstants.INITIAL_STORAGE_CAPACITY);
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
      'lastActiveAt': (_lastActiveAt ?? now).toUtc().toIso8601String(),
      if (_lastOfflineAppliedAt != null)
        'lastOfflineAppliedAt': _lastOfflineAppliedAt!.toUtc().toIso8601String(),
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
      'events': _events.toJson(),
      'levelUps': LevelUps.toJson(_levelUps),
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
        : null;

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
    _enterpriseCreatedAt = DateTime.tryParse('${metadata['createdAt']}')?.toLocal();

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

    _events.fromJson(core['events']);
    _levelUps = LevelUps.fromJson(core['levelUps']);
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
      _story.fromJson(Map<String, dynamic>.from(story), again: _resetCount > 0);
    } else {
      _story.placeAt(_storyFacts);
    }

    notifyListeners();
  }

  /// [always] : même si une autre sauvegarde vient d'avoir lieu.
  Future<void> saveOnImportantEvent({bool always = false}) async {
    // Une absence s'enregistre une fois comptée, jamais à moitié.
    if (_isAbsent) return;
    try {
      // Émission d'un événement pour orchestration externe (autosave, télémétrie, etc.)
      _eventBus.emit(
        GameEvent(
          type: GameEventType.importantEventOccurred,
          source: 'GameState',
          severity: GameEventSeverity.info,
          data: {
            'reason': 'game_state_saveOnImportantEvent',
            'always': always,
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

  @override
  void dispose() {
    _autoSaveService.dispose();
    _playerManager.dispose();
    _productionManager.dispose();
    _levelSystem.dispose();
    super.dispose();
  }
}
