// Joue des parties complètes avec le vrai moteur du jeu, sans écran ni attente.
//
// Un joueur suit un emploi du temps (passages dans la journée), clique, achète
// et règle son prix ; entre deux passages, l'application reçoit les vrais états
// d'Android et compte elle-même l'absence. Même graine, même partie.
import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart' show TestWidgetsFlutterBinding;
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/controllers/game_session_controller.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/research_node.dart';
import 'package:paperclip2/services/cloud/cloud_persistence_adapter.dart';
import 'package:paperclip2/services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/lifecycle/app_lifecycle_handler.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/runtime/clock.dart';
import 'ecran_principal.dart' show DernierMessage;

class HorlogeSimulee implements Clock {
  DateTime heure;
  HorlogeSimulee(this.heure);

  @override
  DateTime now() => heure;

  void avancer(Duration duree) => heure = heure.add(duree);
}

/// Ordre d'achat d'un joueur raisonnable.
enum Achats {
  /// Le moins cher d'abord, automate ou recherche.
  auMoinsCher,

  /// Un automate dès que possible, les recherches quand elles deviennent bon marché.
  automatesDAbord,

  /// Économise pour la prochaine recherche.
  recherchesDAbord,

  /// Ne touche jamais au prix et n'utilise aucun agent.
  distrait,

  /// Au moins cher aussi, mais avec « Production de masse », et tous ses agents
  /// au travail en permanence.
  gourmand,

  /// Comme le gourmand, mais refuse toute recherche d'économie de métal.
  sansEconomie,
}

/// Emploi du temps : (heure, minute, durée en minutes) de chaque passage.
typedef Passage = (int heure, int minute, int duree);

class Joueur {
  final String nom;
  final List<Passage> passages;
  final double clicsParSeconde;

  /// Part de chaque passage passée à cliquer.
  final double partDeClics;

  const Joueur(this.nom, this.passages, {this.clicsParSeconde = 2.5, this.partDeClics = 0.5});

  /// 4 passages de 5 à 10 minutes, une nuit de 8 heures.
  static const reference = Joueur('référence', [(7, 45, 5), (12, 30, 8), (18, 30, 10), (23, 35, 10)]);

  /// 2 passages par jour.
  static const leger = Joueur('léger', [(12, 30, 5), (20, 30, 10)], clicsParSeconde: 2);

  /// 1 h 30 par jour en six passages.
  static const assidu = Joueur(
    'assidu',
    [(7, 30, 15), (10, 30, 10), (12, 30, 15), (16, 30, 10), (18, 30, 15), (22, 30, 25)],
    clicsParSeconde: 3,
  );

  /// Ne lâche pas le jeu : 8 heures par jour.
  static const acharne = Joueur(
    'acharné',
    [(8, 0, 120), (12, 0, 120), (16, 0, 120), (21, 0, 120)],
    clicsParSeconde: 3,
  );

  /// Six passages répartis sur la journée, [heures] de jeu au total. L'écran
  /// reste allumé, avec des clics un quart du temps.
  static Joueur tresActif(int heures, {int passages = 6}) => Joueur(
        '$heures h en $passages passages',
        [
          for (var i = 0; i < passages; i++)
            (
              (7 * 60 + i * (17 * 60 ~/ passages)) ~/ 60,
              (7 * 60 + i * (17 * 60 ~/ passages)) % 60,
              heures * 60 ~/ passages,
            ),
        ],
        clicsParSeconde: 4,
        partDeClics: 0.25,
      );
}

class Resultat {
  final Map<String, Duration> etapes = {};
  final List<(Duration, String)> messages = [];
  final List<({Duration duree, int trombones, double gains, double tauxAvant})> absences = [];
  late Duration fin;

  /// Instant où le dernier trombone est sorti, même pendant une absence. [fin]
  /// attend le retour du joueur, et ne tombe donc qu'aux heures de ses passages.
  late Duration usineArretee;

  /// Temps pendant lequel l'usine a fabriqué : présence, et absences dans la limite
  /// que le jeu compte, bonus d'absence compris, sans les arrêts faute de métal.
  /// Ni les nuits ni les heures de passage n'y comptent.
  late Duration travail;
  Duration enJeu = Duration.zero;
  int calculAbsenceMaxMs = 0;
  int trombones = 0;
  int niveau = 0;
  int automates = 0;
  double gains = 0;
  int quantum = 0;
  int innovation = 0;

  /// Plus long moment sans nouveau message, hors scène de fin.
  Duration get plusLongSilence {
    var max = Duration.zero;
    var avant = Duration.zero;
    for (final (instant, _) in [...messages, (fin, '')]) {
      if (instant - avant > max) max = instant - avant;
      avant = instant;
    }
    return max;
  }

  double get jours => fin.inMinutes / 1440;
}

String lisible(Duration d) => d.inHours >= 24
    ? '${d.inDays} j ${d.inHours % 24} h'
    : d.inMinutes >= 60
        ? '${d.inHours} h ${'${d.inMinutes % 60}'.padLeft(2, '0')}'
        : '${d.inMinutes} min ${'${d.inSeconds % 60}'.padLeft(2, '0')}';

/// Exécute sans les traces de mise au point du jeu.
T enSilence<T>(T Function() action) => runZoned(
      action,
      zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
    );

class Simulateur {
  final Joueur joueur;
  final Achats achats;
  final HorlogeSimulee horloge;
  late final GameState etat;
  final _android = AppLifecycleHandler();
  late DateTime _debut;
  late Resultat _r;
  double _clics = 0;
  int _message = 0;
  String _dernierMessage = '';

  Simulateur(this.joueur, {this.achats = Achats.auMoinsCher, int graine = 1, DateTime? depart})
      : horloge = HorlogeSimulee(depart ?? DateTime.utc(2027, 1, 4, 18, 30)) {
    TestWidgetsFlutterBinding.ensureInitialized();
    etat = enSilence(() {
      final partie = GameState(clock: horloge, random: Random(graine));
      unawaited(partie.createNewEnterprise('Usine Test'));
      return partie;
    });
    // Aucun compte ici : un essai précédent a pu en laisser un, qui ferait attendre.
    GamePersistenceOrchestrator.instance.setCloudPort(NoopCloudPersistenceAdapter());
    GameRuntimeCoordinator(
      gameState: etat,
      lifecycleHandler: _android,
      autoSaveService: etat.autoSaveService,
      gameSessionController: GameSessionController(etat, clock: horloge),
      clock: horloge,
    ).register();
    _android.unregister();
  }

  Duration get _ecoule => horloge.heure.difference(_debut);

  /// Joue jusqu'à la scène de fin.
  Resultat jouer({int joursMax = 40, void Function(Simulateur)? aChaquePassage}) => enSilence(() {
        _r = Resultat();
        _debut = horloge.heure;
        _arretee = false;
        _travail = 0;
        _mesure = _tempsMarche;
        _fabriques = 0;
        etat.productionManager.addListener(_compterLeTravail);
        etat.playerManager.addListener(_surveillerLUsine);
        _message = 0;
        _dernierMessage = '';
        _noter();
        // Le premier passage commence tout de suite ; les suivants à leur heure.
        var duree = joueur.passages.map((p) => p.$3).reduce(max);
        while (!etat.isStoryOver) {
          _passage(Duration(minutes: duree));
          aChaquePassage?.call(this);
          if (etat.isStoryOver) break;
          if (_ecoule.inDays >= joursMax) break;
          final (depart, minutes) = _prochainPassage();
          _absence(depart.difference(horloge.heure));
          duree = minutes;
        }
        etat.playerManager.removeListener(_surveillerLUsine);
        etat.productionManager.removeListener(_compterLeTravail);
        _r
          ..fin = _ecoule
          ..travail = Duration(seconds: _travail.round())
          ..trombones = etat.statistics.totalPaperclipsProduced
          ..niveau = etat.levelSystem.level
          ..automates = etat.playerManager.autoClipperCount
          ..gains = etat.statistics.totalMoneyEarned
          ..quantum = etat.quantum
          ..innovation = etat.pointsInnovation;
        return _r;
      });

  /// Temps de marché, en secondes : il avance aussi pendant le calcul d'une absence.
  double get _tempsMarche => etat.marketManager.toJson()['totalGameTime'] as double;
  double _marcheAuDepart = 0;

  double _travail = 0;
  double _mesure = 0;
  int _fabriques = 0;

  void _compterLeTravail() {
    final temps = _tempsMarche;
    final fabriques = etat.statistics.totalPaperclipsProduced;
    if (fabriques > _fabriques) _travail += temps - _mesure;
    _mesure = temps;
    _fabriques = fabriques;
  }

  bool _arretee = false;

  void _surveillerLUsine() {
    if (_arretee || !etat.isStoryOver) return;
    _arretee = true;
    // Pendant une absence, l'horloge est déjà au retour.
    final depart = _departAbsence;
    _r.usineArretee = depart == null
        ? _ecoule
        : depart +
            Duration(
                seconds: (_tempsMarche - _marcheAuDepart) ~/
                    (1 + etat.research.getResearchBonus('offlineProduction')));
  }

  Duration? _departAbsence;

  /// Lance la nouvelle version aussitôt, comme à la fin de la scène : elle commence
  /// à l'heure où la précédente a fini.
  Future<({int quantum, int innovation})> recommencer() async {
    final resultat = await runZoned(
      etat.performProgressionReset,
      zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
    );
    if (!resultat.success) throw StateError(resultat.error!);
    return (quantum: resultat.rewards!.quantum, innovation: resultat.rewards!.innovationPoints);
  }

  (DateTime, int) _prochainPassage() {
    final h = horloge.heure;
    for (var jour = 0;; jour++) {
      for (final (heure, minute, duree) in joueur.passages) {
        final depart = DateTime.utc(h.year, h.month, h.day + jour, heure, minute);
        if (depart.difference(h).inMinutes >= 30) return (depart, duree);
      }
    }
  }

  void _passage(Duration duree) {
    final secondes = duree.inSeconds;
    final clicsJusque = secondes * joueur.partDeClics;
    for (var s = 0; s < secondes && !etat.isStoryOver; s++) {
      // Sans automate, on clique tout le temps : il n'y a rien d'autre à faire.
      if (s < clicsJusque || etat.playerManager.autoClipperCount == 0) {
        _clics += joueur.clicsParSeconde;
        for (; _clics >= 1; _clics--) {
          etat.producePaperclip();
        }
      }
      horloge.avancer(const Duration(seconds: 1));
      etat.tick(elapsedSeconds: 1);
      if (s % 30 == 0) _reglerPrix();
      if (s % 60 == 0 && _agentsEnPermanence) _activerAgents();
      // Un achat toutes les deux secondes au plus : le temps de lire et de toucher.
      if (s.isEven) _acheter();
      _noter();
      _r.enJeu += const Duration(seconds: 1);
    }
    _avantDePartir();
    _noter();
  }

  void _absence(Duration duree) {
    final avant = etat.statistics.totalPaperclipsProduced;
    final gains = etat.statistics.totalMoneyEarned;
    final taux = etat.productionManager.currentProductionRatePerSecond;
    const depart = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    const retour = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];
    depart.forEach(_android.didChangeAppLifecycleState);
    _departAbsence = _ecoule;
    _marcheAuDepart = _tempsMarche;
    horloge.avancer(duree);
    final chrono = Stopwatch()..start();
    retour.forEach(_android.didChangeAppLifecycleState);
    _departAbsence = null;
    _r.calculAbsenceMaxMs = max(_r.calculAbsenceMaxMs, chrono.elapsedMilliseconds);
    _r.absences.add((
      duree: duree,
      trombones: etat.statistics.totalPaperclipsProduced - avant,
      gains: etat.statistics.totalMoneyEarned - gains,
      tauxAvant: taux,
    ));
    _noter();
  }

  void _noter() {
    void etape(String nom, bool atteinte) {
      if (atteinte) _r.etapes.putIfAbsent(nom, () => _ecoule);
    }

    etape('premier automate', etat.playerManager.autoClipperCount > 0);
    etape('Marché', etat.isMarketUnlocked);
    etape('Améliorations', etat.isUpgradesUnlocked);
    etape('Labo', etat.isLabUnlocked);
    etape('première recherche', etat.research.completedResearchCount > 1);
    etape('premier agent', etat.agents.activeCount > 0);
    etape('achat automatique', etat.playerManager.autoMetalBuyerEnabled);
    final metal = etat.marketManager.remainingMetalPercent;
    etape('75 % de métal', metal <= 75);
    etape('50 % de métal', metal <= 50);
    etape('25 % de métal', metal <= 25);
    etape('10 % de métal', metal <= 10);
    etape('pénurie', etat.marketManager.isMetalDepleted);
    if (etat.storyMessage != _dernierMessage) {
      _dernierMessage = etat.storyMessage;
      _message++;
      _r.messages.add((_ecoule, _dernierMessage));
    }
  }

  int get messagesLus => _message;

  /// Prix qui rapporte le plus, au centime, d'après les ventes et la production.
  double meilleurPrix() {
    final marche = etat.marketManager;
    final offre = etat.productionManager.currentProductionRatePerSecond +
        etat.playerManager.paperclips / 600;
    var meilleur = GameConstants.MIN_PRICE;
    var gain = 0.0;
    for (var c = 1; c <= (GameConstants.MAX_PRICE * 100).round(); c++) {
      final g = marche.effectiveSellPrice(c / 100) *
          min(offre, marche.calculateDemand(c / 100, 0));
      if (g > gain) {
        gain = g;
        meilleur = c / 100;
      }
    }
    return meilleur;
  }

  void _reglerPrix() {
    if (achats == Achats.distrait || !etat.isMarketUnlocked) return;
    if (etat.playerManager.autoClipperCount > 0) etat.setSellPrice(meilleurPrix());
  }

  /// Choix définitifs : production précise et domination du marché.
  Set<String> get _refusees => switch (achats) {
        Achats.gourmand => const {'prod_precise', 'market_niche'},
        Achats.sansEconomie => const {
            'prod_precise',
            'prod_efficiency_1',
            'prod_efficiency_2',
            'market_niche',
          },
        _ => const {'prod_mass', 'market_niche'},
      };

  /// Remet ses agents au travail dès qu'ils ont fini.
  bool get _agentsEnPermanence =>
      achats == Achats.gourmand || achats == Achats.sansEconomie;

  void _acheter() {
    etat.takeRescueMetal(); // Sans effet si la partie n'est pas bloquée.
    // Le métal d'abord : sans lui, tout s'arrête.
    if (etat.playerManager.metal < etat.playerManager.maxMetalStorage * 0.3) {
      if (etat.purchaseMetal()) return;
    }
    final reserve = etat.playerManager.metal < GameConstants.METAL_PACK_AMOUNT / 2
        ? GameConstants.METAL_PACK_AMOUNT * etat.effectiveMetalUnitPrice
        : 0.0;
    final argent = etat.playerManager.money - reserve;
    final prixAutomate = etat.effectiveAutoclipperCost;

    if (etat.isUpgradesUnlocked) {
      if (etat.isLabUnlocked) _rechercherEnPoints();
      final recherches = etat.research.availableNodes
          .where((n) =>
              n.moneyCost > 0 &&
              // Les recherches permanentes et l'équipe sont dans le Labo.
              (etat.isLabUnlocked ||
                  (n.category != ResearchCategory.META && n.category != ResearchCategory.AGENTS)) &&
              n.innovationPointsCost == 0 &&
              n.quantumCost <= etat.quantum &&
              !_refusees.contains(n.id))
          .toList()
        ..sort((a, b) => a.moneyCost.compareTo(b.moneyCost));
      if (recherches.isNotEmpty) {
        final ResearchNode choix = recherches.first;
        final accepte = switch (achats) {
          Achats.auMoinsCher ||
          Achats.distrait ||
          Achats.gourmand ||
          Achats.sansEconomie =>
            choix.moneyCost <= prixAutomate,
          Achats.automatesDAbord => choix.moneyCost <= prixAutomate / 3,
          Achats.recherchesDAbord => choix.moneyCost <= prixAutomate * 5,
        };
        if (accepte) {
          if (argent >= choix.moneyCost) etat.purchaseResearch(choix.id);
          return;
        }
      }
    }
    if (etat.areAutoclippersVisible && argent >= prixAutomate) etat.buyAutoclipper();
  }

  void _rechercherEnPoints() {
    if (achats == Achats.distrait) return;
    for (final id in const [
      'unlock_agent_metal', 'unlock_agent_production', 'unlock_agent_market',
      'quantum_amplifier', 'agent_training_1', 'agent_training_2', 'unlock_agent_innovation',
    ]) {
      if (etat.research.canResearch(id)) etat.purchaseResearch(id);
    }
    // Le reste sert aux recherches permanentes, en gardant de quoi payer les agents.
    for (final n in etat.research.availableNodes) {
      if (n.id.startsWith('heritage_') &&
          etat.quantum - n.quantumCost >= 20 &&
          (n.innovationPointsCost == 0 || etat.research.isAgentUnlocked('innovation_researcher')) &&
          etat.research.canResearch(n.id)) {
        etat.purchaseResearch(n.id);
      }
    }
  }

  /// Plein de métal, prix réglé et agents au travail avant de poser le téléphone.
  void _avantDePartir() {
    _reglerPrix();
    for (var i = 0; i < 10 && etat.purchaseMetal(); i++) {}
    _activerAgents();
  }

  void _activerAgents() {
    if (achats == Achats.distrait) return;
    for (final id in [
      if (!etat.playerManager.autoMetalBuyerEnabled) 'metal_buyer',
      'production_optimizer', 'quantum_researcher', 'market_analyst', 'innovation_researcher',
    ]) {
      final agent = etat.agents.getAgent(id)!;
      if (agent.isUnlocked && !agent.isActive) etat.activateAgent(id);
    }
  }
}
