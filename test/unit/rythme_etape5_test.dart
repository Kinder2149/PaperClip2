// Refonte ClipFactory, étape 5 « Rythme » :
// un groupe par critère, sur des parties complètes jouées par le vrai moteur.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/controllers/game_session_controller.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/research_node.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/lifecycle/app_lifecycle_handler.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/services/reset/reset_rewards_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'simulateur.dart';
import 'ecran_principal.dart' show DernierMessage, textesHistoire;

/// Partie avancée : vingt automates, du métal, le Marché et les Améliorations ouverts.
GameState partieLancee(HorlogeSimulee horloge, {int automates = 20}) {
  final etat = GameState(clock: horloge, random: Random(1));
  while (etat.levelSystem.level < 20) {
    etat.levelSystem.addExperience(etat.levelSystem.experienceForNextLevel);
  }
  etat.playerManager.updateMoney(1e9);
  for (var i = 0; i < automates; i++) {
    etat.buyAutoclipper();
  }
  for (final id in ['resource_storage_1', 'unlock_agent_metal', 'resource_auto_buy']) {
    expect(etat.purchaseResearch(id), isTrue, reason: id);
  }
  etat.playerManager
    ..updateMoney(10000)
    ..updateMetal(etat.playerManager.maxMetalStorage);
  etat.tick(elapsedSeconds: 1);
  return etat;
}

/// Ferme l'application, attend, puis rouvre la partie enregistrée.
Future<GameState> fermerEtRouvrir(GameState etat, HorlogeSimulee horloge, Duration absence) async {
  etat.markLastActiveAt(horloge.now());
  final json = jsonDecode(jsonEncode(etat.toSnapshot().toJson())) as Map<String, dynamic>;
  horloge.avancer(absence);
  final relance = GameState(clock: horloge, random: Random(1));
  relance.applyLoadedGameDataWithoutSnapshot('Usine Test', <String, dynamic>{});
  relance.applySnapshot(GameSnapshot.fromJson(json));
  await relance.finishLoadGameAfterSnapshot('Usine Test', <String, dynamic>{});
  await rattraper(relance, horloge);
  return relance;
}

/// Le rattrapage de l'application au retour du joueur.
Future<void> rattraper(GameState etat, HorlogeSimulee horloge) => GameRuntimeCoordinator(
      gameState: etat,
      lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
      autoSaveService: etat.autoSaveService,
      gameSessionController: GameSessionController(etat),
      clock: horloge,
    ).recoverOffline();

HorlogeSimulee nouvelleHorloge() => HorlogeSimulee(DateTime.utc(2027, 1, 4, 23));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late Map<Achats, Resultat> reference;
  late Map<Achats, Resultat> leger;
  late Map<Achats, Resultat> assidu;
  late List<Resultat> suite;
  late List<({int quantum, int innovation})> bonus;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    const ordres = [Achats.auMoinsCher, Achats.automatesDAbord, Achats.recherchesDAbord];
    Map<Achats, Resultat> jouer(Joueur joueur) =>
        {for (final a in ordres) a: Simulateur(joueur, achats: a).jouer()};
    reference = jouer(Joueur.reference);
    leger = jouer(Joueur.leger);
    assidu = jouer(Joueur.assidu);

    final joueur = Simulateur(Joueur.reference);
    suite = [];
    bonus = [];
    for (var partie = 1; partie <= 10; partie++) {
      suite.add(joueur.jouer());
      bonus.add(await joueur.recommencer());
    }
  });

  group('Critère 1 : une partie dure 3 à 5 jours', () {
    test('joueur de référence, quel que soit l\'ordre des achats', () {
      for (final MapEntry(key: ordre, value: partie) in reference.entries) {
        expect(partie.jours, inInclusiveRange(3, 5), reason: ordre.name);
        expect(partie.etapes, contains('pénurie'));
      }
    });

    test('assidu : pas en quelques heures ; léger : pas des semaines', () {
      for (final partie in assidu.values) {
        expect(partie.jours, greaterThan(2.5));
      }
      for (final partie in leger.values) {
        expect(partie.jours, lessThan(7));
      }
    });

    test('même graine, même partie', () {
      final autre = Simulateur(Joueur.reference).jouer();
      expect(autre.fin, reference[Achats.auMoinsCher]!.fin);
      expect(autre.trombones, reference[Achats.auMoinsCher]!.trombones);
    });

    test('la jauge et la pénurie suivent le stock de départ du réglage', () {
      final etat = GameState();
      expect(etat.marketManager.remainingMetalPercent, 100);
      etat.marketManager.updateMarketStock(GameConstants.INITIAL_MARKET_METAL / 4);
      expect(etat.marketManager.remainingMetalPercent, closeTo(25, 0.001));
      etat.dispose();
    });
  });

  test('Critère 2 : le premier automate arrive en une à deux minutes', () {
    for (final partie in [...reference.values, ...leger.values]) {
      expect(partie.etapes['premier automate']!.inSeconds, inInclusiveRange(60, 120));
    }
    for (final partie in assidu.values) {
      expect(partie.etapes['premier automate']!.inSeconds, inInclusiveRange(45, 120));
    }
  });

  group('Critère 3 : le Marché dans le premier quart d\'heure', () {
    test('puis les Améliorations et un agent, dès le premier jour', () {
      for (final partie in [...reference.values, ...leger.values, ...assidu.values]) {
        expect(partie.etapes['Marché']!.inMinutes, lessThan(15));
        expect(partie.etapes['Améliorations']!.inHours, lessThan(24));
        expect(partie.etapes['Labo']!.inHours, lessThan(24));
        expect(partie.etapes['premier agent']!.inHours, lessThan(24));
      }
    });

    test('joueur de référence : le Marché vers 5 à 8 minutes, les Améliorations au 2e passage', () {
      for (final partie in reference.values) {
        expect(partie.etapes['Marché']!.inSeconds, inInclusiveRange(5 * 60, 8 * 60));
        final ouverture = partie.etapes['Améliorations']!;
        // Deuxième passage : après la première absence, avant la suivante.
        final retour = partie.absences.first.duree;
        expect(ouverture, greaterThan(retour));
        expect(ouverture, lessThan(retour + const Duration(minutes: 30)));
        expect(partie.etapes['première recherche']! - ouverture, lessThan(const Duration(minutes: 1)));
      }
    });

    test('tous les messages des chapitres 1 à 3, dans l\'ordre, au moins 10 secondes chacun', () {
      final attendus = [
        for (final m in storyMessages)
          if (m.chapter <= 3) m.text,
      ];
      for (final partie in [...reference.values, ...leger.values, ...assidu.values]) {
        final lus = partie.messages.take(attendus.length + 1).toList();
        expect([for (final (_, texte) in lus.take(attendus.length)) texte], attendus);
        for (var i = 1; i < lus.length; i++) {
          expect(lus[i].$1 - lus[i - 1].$1, greaterThanOrEqualTo(const Duration(seconds: 10)),
              reason: lus[i - 1].$2);
        }
      }
    });

    test('un nouveau chapitre ne fait disparaître aucun message', () {
      // Tout arrive d'un coup : les trois premiers chapitres défilent quand même.
      final histoire = Story();
      const faits = (
        chapter: 4,
        level: 8,
        again: false,
        clips: 5000,
        sold: true,
        metalBought: true,
        automates: 8,
        researches: 0,
        agentAtWork: false,
        backFromAbsence: false,
        metalPercent: 100.0,
        metalMissing: false,
        stuck: false,
        salesCut: false,
      );
      for (var s = 0; s < 200; s++) {
        histoire.advance(faits, 1);
      }
      expect(histoire.thread.map((m) => m.text).where(textesHistoire.contains), [
        for (final m in storyMessages)
          if (m.chapter <= 3 || m.id == 'optimisation') m.text,
      ]);
    });

    test('le prix est vite un vrai choix : trop cher, tout ne se vend plus', () {
      var verifie = false;
      Simulateur(Joueur.reference).jouer(
        joursMax: 0,
        aChaquePassage: (jeu) {
          if (verifie) return;
          verifie = true;
          final marche = jeu.etat.marketManager;
          final production = jeu.etat.productionManager.currentProductionRatePerSecond;
          expect(production, greaterThan(0));
          expect(marche.calculateDemand(GameConstants.MAX_PRICE, 0), lessThan(production));
          final meilleur = jeu.meilleurPrix();
          expect(meilleur, greaterThan(GameConstants.MIN_PRICE));
          expect(meilleur, lessThan(GameConstants.MAX_PRICE));
        },
      );
      expect(verifie, isTrue);
    });
  });

  group('Critère 4 : une nuit d\'absence rapporte nettement', () {
    test('chaque nuit de 8 heures vaut au moins 80 % de la production quittée', () {
      for (final partie in reference.values) {
        final nuits = partie.absences.where((a) => a.duree.inHours == 8).toList();
        expect(nuits.length, greaterThanOrEqualTo(3));
        for (final nuit in nuits) {
          expect(nuit.trombones, greaterThan(0.8 * nuit.tauxAvant * nuit.duree.inSeconds));
          expect(nuit.gains, greaterThan(0));
        }
      }
    });

    test('application fermée : 8 heures rapportent bien plus que 2 heures', () async {
      Future<(int, double)> gagner(Duration absence) async {
        final horloge = nouvelleHorloge();
        final etat = partieLancee(horloge);
        final trombones = etat.statistics.totalPaperclipsProduced;
        final gains = etat.statistics.totalMoneyEarned;
        final relance = await fermerEtRouvrir(etat, horloge, absence);
        final resultat = (
          relance.statistics.totalPaperclipsProduced - trombones,
          relance.statistics.totalMoneyEarned - gains,
        );
        etat.dispose();
        relance.dispose();
        return resultat;
      }

      final court = await gagner(const Duration(hours: 2));
      final nuit = await gagner(const Duration(hours: 8));
      expect(court.$1, greaterThan(0));
      expect(nuit.$1, greaterThan(3.5 * court.$1));
      expect(nuit.$2, greaterThan(2.5 * court.$2));
    });

    test('sans métal, rien ne s\'accumule pour sortir d\'un coup', () {
      final etat = partieLancee(nouvelleHorloge());
      etat.marketManager.updateMarketStock(0);
      etat.playerManager.updateMetal(0);
      for (var i = 0; i < 3600; i++) {
        etat.tick(elapsedSeconds: 1);
      }
      final avant = etat.statistics.totalPaperclipsProduced;
      etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
      etat.tick(elapsedSeconds: 1);
      expect(
        etat.statistics.totalPaperclipsProduced - avant,
        lessThanOrEqualTo(etat.productionManager.currentProductionRatePerSecond.ceil() + 1),
      );
      etat.dispose();
    });

    test('le retour ne fige pas le jeu', () {
      for (final partie in [...reference.values, ...leger.values, ...assidu.values, ...suite]) {
        expect(partie.calculAbsenceMaxMs, lessThan(2000));
      }
    });

    test('pénurie pendant l\'absence : la scène de fin attend le retour', () async {
      final horloge = nouvelleHorloge();
      final etat = partieLancee(horloge);
      etat.marketManager.updateMarketStock(1000);
      // Pleine, la réserve tiendrait plus que la nuit.
      etat.playerManager.updateMetal(100);
      expect(etat.isEndingDue, isFalse);
      final relance = await fermerEtRouvrir(etat, horloge, const Duration(hours: 11));
      expect(relance.marketManager.isMetalDepleted, isTrue);
      // Les derniers messages, sautés pendant l'absence, sont lus avant la fin.
      expect(relance.isEndingDue, isFalse);
      for (var s = 0; s < 60 && !relance.isEndingDue; s++) {
        relance.tick(elapsedSeconds: 1);
      }
      expect(relance.isEndingDue, isTrue);
      expect(relance.storyMessage, storyMessages.last.text);
      etat.dispose();
      relance.dispose();
    });

    test('une horloge reculée ou avancée ne casse rien', () async {
      final horloge = nouvelleHorloge();
      final etat = partieLancee(horloge);
      await rattraper(etat, horloge);
      final depart = etat.statistics.totalPaperclipsProduced;

      horloge.avancer(const Duration(days: -400));
      await rattraper(etat, horloge);
      etat.tick(elapsedSeconds: 1);
      expect(etat.statistics.totalPaperclipsProduced - depart, lessThan(1000));

      // L'absence suivante compte normalement.
      final avant = etat.statistics.totalPaperclipsProduced;
      horloge.avancer(const Duration(hours: 1));
      await rattraper(etat, horloge);
      final uneHeure = etat.statistics.totalPaperclipsProduced - avant;
      expect(uneHeure, greaterThan(10000));

      // Dix ans d'un coup : pas plus que la limite.
      horloge.avancer(const Duration(days: 3650));
      final avantSaut = etat.statistics.totalPaperclipsProduced;
      await rattraper(etat, horloge);
      final limite = GameConstants.OFFLINE_MAX_DURATION.inHours;
      expect(etat.statistics.totalPaperclipsProduced - avantSaut, lessThan(uneHeure * limite * 2));
      expect(etat.playerManager.money.isFinite, isTrue);
      expect(etat.playerManager.metal, greaterThanOrEqualTo(0));
      etat.dispose();
    });
  });

  group('Critère 5 : la partie suivante est plus rapide', () {
    test('les parties 2 à 10 sont toutes plus courtes que la première', () {
      for (final partie in suite.skip(1)) {
        expect(partie.fin, lessThan(suite.first.fin));
        expect(partie.jours, greaterThan(1), reason: 'plus rapide, mais encore une vraie partie');
      }
    });

    test('chaque nouvelle version vide la Terre plus tôt que la précédente', () {
      for (var i = 1; i < suite.length; i++) {
        final nom = 'partie ${i + 1}';
        expect(suite[i].vide!, lessThan(suite[i - 1].vide!), reason: nom);
        // La fin se voit au retour du joueur : deux parties peuvent finir au même passage.
        expect(suite[i].fin, lessThanOrEqualTo(suite[i - 1].fin), reason: nom);
      }
    });

    test('les parties 2, 5 et 10 sont de plus en plus courtes', () {
      expect(suite[1].jours, greaterThan(2.9));
      expect(suite[4].jours, lessThan(2.8));
      expect(suite[4].fin, lessThan(suite[1].fin));
      expect(suite[9].fin, lessThan(suite[4].fin));
    });

    test('les points servent : recherches permanentes de plus en plus chères, gardées', () async {
      final etat = partieLancee(nouvelleHorloge());
      etat
        ..addPointsInnovation(10000)
        ..addQuantum(10000);
      for (final famille in ['heritage_production', 'heritage_demand']) {
        ResearchNode recherche(int n) => etat.research.getNode('${famille}_$n')!;
        int cout(int n) => recherche(n).quantumCost + recherche(n).innovationPointsCost;
        final production = etat.productionManager.currentProductionRatePerSecond;
        final demande = etat.marketManager.calculateDemand(0.25, 0);
        expect(etat.purchaseResearch('${famille}_2'), isFalse, reason: 'dans l\'ordre');
        for (var n = 1; n <= GameConstants.HERITAGE_LEVELS; n++) {
          if (n > 1) expect(cout(n), greaterThan(cout(n - 1)));
          expect(etat.purchaseResearch('${famille}_$n'), isTrue);
        }
        if (famille == 'heritage_production') {
          expect(etat.productionManager.currentProductionRatePerSecond, greaterThan(production * 1.5));
        } else {
          expect(etat.marketManager.calculateDemand(0.25, 0), greaterThan(demande * 1.5));
        }
      }
      etat.marketManager.updateMarketStock(0);
      etat.statistics.setTotalPaperclipsProduced(2000000);
      expect((await etat.performProgressionReset()).success, isTrue);
      expect(etat.research.getNode('heritage_production_10')!.isResearched, isTrue);
      expect(etat.research.getNode('heritage_demand_10')!.isResearched, isTrue);
      etat.dispose();
    });

    test('dix parties enchaînées sans explosion des points', () {
      for (final gain in bonus) {
        expect(gain.quantum, inInclusiveRange(50, 350));
        expect(gain.innovation, inInclusiveRange(30, 100));
      }
      expect(bonus.last.quantum, lessThanOrEqualTo(bonus.first.quantum));
    });

    test('fabriquer mille fois plus ne multiplie pas les points par mille', () {
      int gain(double facteur) => ResetRewardsCalculator.calculateQuantumReward(
            totalPaperclipsProduced: 2e8 * facteur,
            totalMoneyEarned: 7e7 * facteur,
            autoClipperCount: 90,
            playerLevel: 42,
            resetCount: 1,
            researchBonus: 0,
          );
      expect(gain(1000), greaterThan(gain(1)));
      expect(gain(1000), lessThan(gain(1) * 2));
    });
  });

  group('Histoire et agents suivent la nouvelle durée', () {
    test('joueur de référence : jamais une journée sans nouveau message', () {
      for (final MapEntry(key: ordre, value: partie) in reference.entries) {
        expect(partie.plusLongSilence, lessThan(const Duration(hours: 24)), reason: ordre.name);
      }
    });

    test('le chiffre cité est celui du palier', () {
      bool declenche(String id, int trombones) =>
          storyMessages.firstWhere((m) => m.id == id).when((
            chapter: 4,
            level: 8,
            again: false,
            clips: trombones,
            sold: false,
            metalBought: false,
            automates: 0,
            researches: 0,
            agentAtWork: false,
            backFromAbsence: false,
            metalPercent: 100,
            metalMissing: false,
            stuck: false,
            salesCut: false,
          ));
      for (final (id, chiffre, texte) in [
        ('mille', 1000, '1 000 trombones'),
        ('dix_mille', 10000, '10 000 trombones'),
        ('cent_mille', 10000000, '10 millions de trombones'),
      ]) {
        expect(storyMessages.firstWhere((m) => m.id == id).text, startsWith(texte));
        expect(declenche(id, chiffre - 1), isFalse);
        expect(declenche(id, chiffre), isTrue);
      }
    });

    test('l\'agent quantique rapporte plus qu\'il ne coûte', () {
      final horloge = nouvelleHorloge();
      final etat = partieLancee(horloge);
      etat.addQuantum(100);
      etat.playerManager.updateMoney(1e9);
      for (final id in ['quantum_amplifier', 'innovation_catalyst', 'meta_researcher']) {
        expect(etat.purchaseResearch(id), isTrue, reason: id);
      }
      final agent = etat.agents.allAgents.firstWhere((a) => a.id == 'quantum_researcher');
      expect(agent.isUnlocked, isTrue);
      final avant = etat.quantum;
      expect(etat.activateAgent(agent.id), isTrue);
      for (var s = 0; s <= GameConstants.AGENT_DURATION_HOURS * 360; s++) {
        horloge.avancer(const Duration(seconds: 10));
        etat.tick(elapsedSeconds: 10);
      }
      expect(etat.quantum, greaterThan(avant));
      expect(agent.isActive, isFalse, reason: 'fini après sa durée');
      etat.dispose();
    });

    test('la formation profite à l\'agent de production', () {
      final etat = partieLancee(nouvelleHorloge());
      etat.playerManager.updateMoney(1e9);
      etat
        ..addPointsInnovation(500)
        ..addQuantum(100);
      for (final id in [
        'prod_efficiency_1', 'prod_efficiency_2', 'prod_speed_1', 'prod_speed_2',
        'prod_precise', 'unlock_agent_production', 'agent_slot_2',
      ]) {
        expect(etat.purchaseResearch(id), isTrue, reason: id);
      }
      final sansAgent = etat.productionManager.currentProductionRatePerSecond;
      expect(etat.activateAgent('production_optimizer'), isTrue);
      final avecAgent = etat.productionManager.currentProductionRatePerSecond;
      expect(etat.purchaseResearch('agent_training_1'), isTrue);
      final forme = etat.productionManager.currentProductionRatePerSecond;
      expect(avecAgent, greaterThan(sansAgent));
      expect(forme, greaterThan(avecAgent));
      etat.dispose();
    });

    test('une partie d\'avant l\'étape 5 se charge sans erreur', () async {
      final horloge = nouvelleHorloge();
      final etat = partieLancee(horloge, automates: 40);
      final json = jsonDecode(jsonEncode(etat.toSnapshot().toJson())) as Map<String, dynamic>;
      ((json['core'] as Map)['marketManager'] as Map)['marketMetalStock'] = 40000.0;
      final relance = GameState(clock: horloge);
      relance.applyLoadedGameDataWithoutSnapshot('Usine Test', <String, dynamic>{});
      relance.applySnapshot(GameSnapshot.fromJson(json));
      await relance.finishLoadGameAfterSnapshot('Usine Test', <String, dynamic>{});
      expect(relance.marketManager.marketMetalStock, 40000);
      expect(relance.marketManager.remainingMetalPercent, lessThanOrEqualTo(1));
      for (var i = 0; i < 60; i++) {
        relance.tick(elapsedSeconds: 1);
      }
      expect(relance.playerManager.autoClipperCount, 40);
      etat.dispose();
      relance.dispose();
    });
  });
}
