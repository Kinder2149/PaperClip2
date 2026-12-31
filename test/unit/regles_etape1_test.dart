// Refonte ClipFactory, étape 1 « Réparer les règles » :
// un groupe par critère visible, sur le vrai code du jeu.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/controllers/game_session_controller.dart';
import 'package:paperclip2/gameplay/events/game_event.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/progression_system.dart';
import 'package:paperclip2/presentation/adapters/event_manager_domain_event_adapter.dart';
import 'package:paperclip2/screens/main_screen.dart';
import 'package:paperclip2/screens/panels/market_panel.dart';
import 'package:paperclip2/screens/panels/production_panel.dart';
import 'package:paperclip2/services/auto_save_service.dart';
import 'package:paperclip2/services/background_music.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/lifecycle/app_lifecycle_handler.dart';
import 'package:paperclip2/services/navigation_service.dart';
import 'package:paperclip2/services/notification_manager.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/services/runtime/runtime_actions.dart';
import 'package:paperclip2/services/ui/flutter_game_ui_facade.dart';
import 'package:paperclip2/services/ui/game_ui_event_adapter.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La police factice des tests est bien plus large que celle d'Android et fait
/// déborder l'écran principal : on charge la vraie, fournie avec Flutter.
Future<void> chargerPoliceAndroid() async {
  final octets = File('${Platform.environment['FLUTTER_ROOT']}'
          '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
      .readAsBytesSync();
  await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(octets)))).load();
}

Future<GameState> nouvellePartie() async {
  final etat = GameState();
  await etat.createNewEnterprise('Usine Test');
  return etat;
}

/// Passe par le même chemin que le chargement d'une sauvegarde.
Future<void> charger(GameState etat, Map<String, dynamic> snapshotJson) async {
  // Aller-retour texte, comme une vraie sauvegarde.
  final json = jsonDecode(jsonEncode(snapshotJson)) as Map<String, dynamic>;
  etat.applyLoadedGameDataWithoutSnapshot('Usine Test', <String, dynamic>{});
  etat.applySnapshot(GameSnapshot.fromJson(json));
  await etat.finishLoadGameAfterSnapshot('Usine Test', <String, dynamic>{});
}

/// Contenu de la partie, sans les horodatages.
Object? sansDates(Object? valeur) {
  const dates = {'lastUpdateTime', 'lastMetalPriceUpdateTime', 'gameStartTime'};
  if (valeur is Map) {
    return {
      for (final e in valeur.entries)
        if (!dates.contains(e.key)) e.key.toString(): sansDates(e.value),
    };
  }
  if (valeur is List) return valeur.map(sansDates).toList();
  return valeur;
}

Map<String, dynamic> contenu(GameState etat) {
  final snapshot = etat.toSnapshot();
  return {
    'core': sansDates(jsonDecode(jsonEncode(snapshot.core))),
    'stats': sansDates(jsonDecode(jsonEncode(snapshot.stats))),
  };
}

Future<void> afficher(
  WidgetTester tester,
  GameState etat,
  Widget ecran, {
  GlobalKey<ScaffoldMessengerState>? messages,
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<GameState>.value(
      value: etat,
      child: MaterialApp(
        scaffoldMessengerKey: messages,
        home: Scaffold(body: ecran),
      ),
    ),
  );
}

/// Branche les annonces du jeu sur l'écran comme le fait `main.dart`.
GlobalKey<ScaffoldMessengerState> brancherAnnonces(GameState etat) {
  final messages = GlobalKey<ScaffoldMessengerState>();
  NotificationManager.instance.setScaffoldMessengerKey(messages);
  final adapter = GameUiEventAdapter.withListeners(
    addListener: etat.addEventListener,
    removeListener: etat.removeEventListener,
    ui: FlutterGameUiFacade(NavigationService(GlobalKey<NavigatorState>())),
  )..start();
  addTearDown(adapter.stop);
  return messages;
}

/// Les annonces passent l'une après l'autre (4 s chacune) : laisse défiler la file.
Future<void> attendreAnnonce(WidgetTester tester, String texte) async {
  for (var i = 0; i < 40 && find.text(texte).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(find.text(texte), findsOneWidget);
}

/// Valeur de la carte qui porte ce libellé.
String valeurAffichee(WidgetTester tester, String libelle) =>
    tester.widget<ValueCard>(find.widgetWithText(ValueCard, libelle)).value;

double nombre(String texte) =>
    double.parse(RegExp(r'[\d,]+').firstMatch(texte)!.group(0)!.replaceAll(',', '.'));

class _SauvegardesComptees implements AutoSaveOrchestratorPort {
  int periodiques = 0;

  @override
  Future<void> requestAutoSave(GameState state, {String? reason}) async {
    periodiques++;
  }

  @override
  Future<void> requestBackup(
    GameState state, {
    required String backupName,
    String? reason,
    bool bypassCooldown = false,
  }) async {}

  @override
  Future<void> requestLifecycleSave(GameState state, {String? reason}) async {}
}

/// Pas de lecteur audio dans les tests.
class _MusiqueMuette extends BackgroundMusicService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> play() async {}

  @override
  void dispose() {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Critère 1 : un nouveau joueur gagne de l\'argent dès ses premiers trombones', () {
    test('trois trombones fabriqués sont vendus sans aucun réglage', () async {
      final etat = await nouvellePartie();
      for (var i = 0; i < 3; i++) {
        etat.producePaperclip();
      }
      etat.tick(elapsedSeconds: 1);

      expect(etat.playerManager.paperclips, 0);
      expect(etat.playerManager.money, closeTo(3 * GameConstants.INITIAL_PRICE, 0.001));
      etat.dispose();
    });

    testWidgets('l\'écran montre l\'argent gagné', (tester) async {
      final etat = await nouvellePartie();
      await afficher(
        tester,
        etat,
        const Column(children: [
          Expanded(child: ProductionPanel()),
          Expanded(child: MarketPanel()),
        ]),
      );
      final argent = find.descendant(of: find.byType(MoneyBadge), matching: find.byType(Text));
      expect(tester.widget<Text>(argent).data, GameFormat.money(0));

      await tester.tap(find.text('Produire'));
      etat.tick(elapsedSeconds: 1);
      await tester.pump();

      expect(tester.widget<Text>(argent).data, GameFormat.money(0.25));
      etat.dispose();
    });

    test('l\'expérience d\'une vente n\'est comptée qu\'une fois', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updatePaperclips(5);
      etat.tick(elapsedSeconds: 1);

      final reference = LevelSystem()..addSale(5, GameConstants.INITIAL_PRICE);
      expect(etat.marketManager.totalSalesCount, 5);
      expect(etat.levelSystem.experience, closeTo(reference.experience, 0.001));
      reference.dispose();
      etat.dispose();
    });
  });

  group('Critère 2 : l\'achat d\'un automate s\'affiche aussitôt', () {
    testWidgets('le compteur, l\'argent et le prix suivent sans attendre le tour de jeu', (tester) async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(GameConstants.BASE_AUTOCLIPPER_COST);
      final achats = <GameEvent>[];
      etat.addEventListener((e) {
        if (e.type == GameEventType.autoclipperPurchased) achats.add(e);
      });
      await afficher(tester, etat, const ProductionPanel());
      expect(find.text('Automates : 0'), findsOneWidget);

      await tester.tap(find.textContaining('Acheter un automate · 45,00'));
      await tester.pump();

      expect(find.text('Automates : 1'), findsOneWidget);
      expect(find.textContaining('Acheter un automate · 51,75'), findsOneWidget);
      // C'est cet événement qui déclenche la sauvegarde : une fois par achat.
      expect(achats, hasLength(1));
      etat.dispose();
    });
  });

  group('Critère 3 : baisser le prix fait vendre plus', () {
    Future<int> ventesAuPrix(double prix) async {
      final etat = await nouvellePartie();
      etat.playerManager.updatePaperclips(100000);
      etat.setSellPrice(prix);
      for (var i = 0; i < 20; i++) {
        etat.tick(elapsedSeconds: 1);
      }
      final ventes = etat.marketManager.totalSalesCount;
      etat.dispose();
      return ventes;
    }

    test('en jeu, les ventes montent quand le prix baisse', () async {
      final cher = await ventesAuPrix(0.45);
      final moyen = await ventesAuPrix(0.30);
      final bas = await ventesAuPrix(0.15);
      expect(moyen, greaterThan(cher));
      expect(bas, greaterThan(moyen));
    });

    test('aucune baisse de prix ne fait reculer la demande, sur toute la réglette', () async {
      final etat = await nouvellePartie();
      double? precedente;
      for (var centimes = 50; centimes >= 1; centimes--) {
        final demande = etat.marketManager.calculateDemand(centimes / 100, 0);
        if (precedente != null) {
          expect(demande, greaterThanOrEqualTo(precedente - 1e-9), reason: '$centimes centimes');
        }
        precedente = demande;
      }
      etat.dispose();
    });

    testWidgets('l\'écran du marché montre les ventes monter', (tester) async {
      final etat = await nouvellePartie();
      etat.playerManager.updatePaperclips(100000);
      etat.setSellPrice(0.45);
      etat.tick(elapsedSeconds: 1);
      await afficher(tester, etat, const MarketPanel());
      final ventesCher = nombre(valeurAffichee(tester, 'Ventes'));
      final partCher = etat.marketManager.playerMarketShare;

      await tester.drag(find.byType(Slider), const Offset(-500, 0));
      expect(etat.playerManager.sellPrice, lessThan(0.45));
      etat.tick(elapsedSeconds: 1);
      await tester.pump();

      expect(nombre(valeurAffichee(tester, 'Ventes')), greaterThan(ventesCher));
      expect(etat.marketManager.playerMarketShare, greaterThan(partCher));
      etat.dispose();
    });

    test('vente automatique coupée : le marché vit et rien ne se vend', () async {
      final etat = await nouvellePartie();
      etat.setAutoSellEnabled(false);
      etat.playerManager.updatePaperclips(100);
      etat.setSellPrice(0.10);
      etat.tick(elapsedSeconds: 1);
      expect(etat.playerManager.paperclips, 100);
      expect(etat.marketManager.playerMarketShare, greaterThan(GameConstants.MARKET_SHARE_NEUTRAL));
      etat.dispose();
    });
  });

  group('Critère 4 : les annonces de niveau apparaissent', () {
    testWidgets('dans une nouvelle entreprise, avec les 15 € du premier automate', (tester) async {
      final etat = await nouvellePartie();
      final messages = brancherAnnonces(etat);
      await afficher(tester, etat, const ProductionPanel(), messages: messages);

      etat.levelSystem.addExperience(150);
      expect(etat.levelSystem.level, 2);
      await attendreAnnonce(tester, 'Achat de métal débloqué !');

      messages.currentState!.clearSnackBars();
      await tester.pumpAndSettle();
      while (etat.levelSystem.level < 3) {
        etat.levelSystem.addExperience(20);
      }
      await attendreAnnonce(tester, 'Automates disponibles !');
      expect(etat.playerManager.money, GameConstants.BASE_AUTOCLIPPER_COST);
      messages.currentState!.clearSnackBars();
      await tester.pumpAndSettle();
      etat.dispose();
    });

    testWidgets('sur l\'écran principal complet, branché comme l\'application', (tester) async {
      Provider.debugCheckInvalidValueType = null;
      await tester.runAsync(chargerPoliceAndroid);
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final etat = await nouvellePartie();
      etat.levelSystem.setDomainEventSink(EventManagerDomainEventAdapter());
      final messages = brancherAnnonces(etat);
      final session = GameSessionController(etat);
      final runtime = GameRuntimeCoordinator(
        gameState: etat,
        lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
        autoSaveService: etat.autoSaveService,
        gameSessionController: session,
      );
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<GameState>.value(value: etat),
          Provider<GameRuntimeCoordinator>.value(value: runtime),
          Provider<RuntimeActions>(create: (_) => RuntimeActions(runtimeCoordinator: runtime)),
          Provider<BackgroundMusicService>.value(value: _MusiqueMuette()),
          ChangeNotifierProvider<EventManager>.value(value: EventManager.instance),
        ],
        child: MaterialApp(scaffoldMessengerKey: messages, home: const MainScreen()),
      ));
      await tester.pump(const Duration(seconds: 1));

      etat.levelSystem.addExperience(150);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Niveau 2 Atteint !'), findsOneWidget);
      await attendreAnnonce(tester, 'Achat de métal débloqué !');

      session.stopSession();
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      etat.dispose();
      await tester.pump(const Duration(minutes: 1));
    });

    testWidgets('après le rechargement d\'une partie', (tester) async {
      final etat = await nouvellePartie();
      await charger(etat, etat.toSnapshot().toJson());
      final messages = brancherAnnonces(etat);
      await afficher(tester, etat, const ProductionPanel(), messages: messages);

      etat.levelSystem.addExperience(150);
      await attendreAnnonce(tester, 'Achat de métal débloqué !');
      messages.currentState!.clearSnackBars();
      await tester.pumpAndSettle();
      etat.dispose();
    });

    test('un bonus d\'expérience temporaire ne devient pas permanent au rechargement', () async {
      final etat = await nouvellePartie();
      final json = etat.toSnapshot().toJson();
      ((json['core'] as Map)['levelSystem'] as Map)['xpMultiplier'] = 2.0;
      await charger(etat, json);
      final reference = LevelSystem()..addExperience(10);
      etat.levelSystem.addExperience(10);
      expect(etat.levelSystem.experience, closeTo(reference.experience, 0.001));
      reference.dispose();
      etat.dispose();
    });

    test('une recherche donne de l\'expérience', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(100000);
      etat.addPointsInnovation(1000);
      final noeud = etat.research.availableNodes.first;
      final avant = etat.levelSystem.experience;
      expect(etat.research.research(noeud.id), isTrue);
      expect(etat.levelSystem.experience, greaterThan(avant));
      etat.dispose();
    });
  });

  group('Critère 5 : un achat ne perd jamais de métal', () {
    /// Partie dont les recherches de stockage portent la capacité au-delà de 1000.
    Future<GameState> partieAvecStockage() async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(1e6);
      etat.addPointsInnovation(10000);
      while (etat.playerManager.maxMetalStorage < 1500) {
        final noeud = etat.research.availableNodes.firstWhere(
          (n) =>
              etat.research.canResearch(n.id) &&
              jsonEncode(n.effect.params).contains('metalStorage'),
          orElse: () => etat.research.availableNodes.firstWhere(
            (n) => etat.research.canResearch(n.id) && n.category.name == 'RESOURCES',
          ),
        );
        etat.research.research(noeud.id);
      }
      return etat;
    }

    test('950 de stock + 100 achetés = 1050', () async {
      final etat = await partieAvecStockage();
      etat.playerManager.updateMetal(950);
      expect(etat.purchaseMetal(), isTrue);
      expect(etat.playerManager.metal, 1050);
      etat.dispose();
    });

    test('le métal acheté survit à une sauvegarde rechargée', () async {
      final etat = await partieAvecStockage();
      etat.playerManager.updateMetal(950);
      etat.purchaseMetal();
      final json = etat.toSnapshot().toJson();

      final relance = GameState();
      await charger(relance, json);
      expect(relance.playerManager.metal, 1050);
      relance.dispose();
      etat.dispose();
    });

    test('stock plein : l\'achat est refusé et rien n\'est payé', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(100);
      etat.playerManager.updateMetal(950);
      expect(etat.purchaseMetal(), isFalse);
      expect(etat.playerManager.money, 100);
      expect(etat.playerManager.metal, 950);
      etat.dispose();
    });
  });

  group('Critère 6 : une nouvelle entreprise repart de zéro', () {
    Future<GameState> partieAvancee() async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(1e6);
      etat.addPointsInnovation(10000);
      etat.addQuantum(1000);
      etat.levelSystem.addExperience(400);
      for (var i = 0; i < 5; i++) {
        etat.buyAutoclipper();
      }
      etat.playerManager.upgrades['marketing']!.level = 3;
      etat.playerManager.upgrades['storage']!.level = 2;
      for (var i = 0; i < 40; i++) {
        final libres = etat.research.availableNodes.where((n) => etat.research.canResearch(n.id));
        if (libres.isEmpty) break;
        etat.research.research(libres.first.id);
      }
      for (final agent in etat.agents.allAgents) {
        etat.agents.activateAgent(agent.id);
      }
      etat.setSellPrice(0.42);
      etat.setAutoSellEnabled(false);
      etat.tick(elapsedSeconds: 1);
      etat.purchaseMetal();
      etat.marketManager.reputation = 1.3;
      return etat;
    }

    test('en créant une entreprise par-dessus une partie avancée', () async {
      final etat = await partieAvancee();
      await etat.createNewEnterprise('Usine Neuve');

      final neuf = GameState();
      await neuf.createNewEnterprise('Usine Neuve');
      expect(contenu(etat), contenu(neuf));
      expect(etat.playerManager.sellPrice, GameConstants.INITIAL_PRICE);
      expect(etat.playerManager.autoClipperCount, 0);
      expect(etat.autoSellEnabled, isTrue);
      neuf.dispose();
      etat.dispose();
    });

    test('après une suppression', () async {
      final etat = await partieAvancee();
      await etat.deleteEnterprise();
      final neuf = GameState();
      expect(contenu(etat), contenu(neuf));
      expect(etat.enterpriseId, isNull);
      neuf.dispose();
      etat.dispose();
    });

    test('le prestige garde ses bonus permanents', () async {
      final etat = await partieAvancee();
      // Conditions du prestige : niveau 20 et 100 000 trombones.
      final json = etat.toSnapshot().toJson();
      ((json['core'] as Map)['levelSystem'] as Map)['level'] = 20;
      await charger(etat, json);
      etat.statistics.setTotalPaperclipsProduced(200000);
      final meta = etat.research.researchedNodes
          .where((n) => n.category.name == 'META' && n.id != 'root')
          .map((n) => n.id)
          .toSet();
      expect(meta, isNotEmpty);
      final quantumAvant = etat.quantum;

      final resultat = await etat.performProgressionReset();

      expect(resultat.success, isTrue);
      expect(etat.quantum, quantumAvant + resultat.rewards!.quantum);
      expect(etat.research.researchedNodes.map((n) => n.id).toSet(), containsAll(meta));
      expect(etat.resetCount, 1);
      expect(etat.playerManager.autoClipperCount, 0);
      expect(etat.levelSystem.level, 1);
      expect(etat.levelSystem.onLevelUp, isNotNull);
      etat.dispose();
    });
  });

  group('Critère 7 : la sauvegarde périodique reprend après un rechargement', () {
    testWidgets('arrêt puis reprise du service', (tester) async {
      final etat = await nouvellePartie();
      final port = _SauvegardesComptees();
      final service = AutoSaveService(etat, orchestrator: port, postFrame: (cb) => cb());

      await service.start();
      await tester.pump(GameConstants.AUTO_SAVE_INTERVAL);
      expect(port.periodiques, 1);

      service.stop();
      await tester.pump(GameConstants.AUTO_SAVE_INTERVAL);
      expect(port.periodiques, 1);

      await service.start();
      await tester.pump(GameConstants.AUTO_SAVE_INTERVAL);
      expect(port.periodiques, 2);

      service.dispose();
      etat.dispose();
    });

    testWidgets('par le vrai chemin : créer, sauvegarder, recharger', (tester) async {
      final etat = GameState();
      final port = _SauvegardesComptees();
      final service = AutoSaveService(etat, orchestrator: port, postFrame: (cb) => cb());
      final session = GameSessionController(etat);
      final runtime = GameRuntimeCoordinator(
        gameState: etat,
        lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
        autoSaveService: service,
        gameSessionController: session,
      );

      await runtime.createNewEnterpriseAndStartAutoSave('Usine Test');
      etat.playerManager.updateMoney(100000);
      final recherche = etat.research.availableNodes.firstWhere((n) => etat.research.canResearch(n.id)).id;
      etat.research.research(recherche);
      await GamePersistenceOrchestrator.instance.saveGameById(etat);

      await runtime.loadGameByIdAndStartAutoSave(etat.enterpriseId!);
      expect(etat.research.researchedNodes.map((n) => n.id), contains(recherche));
      await tester.pump(GameConstants.AUTO_SAVE_INTERVAL);
      expect(port.periodiques, 1);

      service.dispose();
      session.dispose();
      etat.dispose();
      await tester.pump(const Duration(minutes: 1));
    });
  });

  group('Pénurie : l\'épuisement du métal mondial est annoncé', () {
    testWidgets('une annonce, puis une explication qui reste à l\'écran', (tester) async {
      final etat = await nouvellePartie();
      final messages = brancherAnnonces(etat);
      etat.playerManager.updateMoney(1000);
      // Reste moins de deux lots : après un achat, plus aucun lot n'est disponible.
      etat.marketManager.updateMarketStock(150);
      await afficher(tester, etat, const ProductionPanel(), messages: messages);
      expect(find.textContaining('métal sur Terre'), findsNothing);

      await tester.tap(find.textContaining('Acheter 100 métal'));
      await tester.pump();
      // Depuis l'étape 4, l'annonce est le message de l'IA, sans bandeau en double.
      expect(etat.storyMessage, 'Gisements épuisés. Consigne inchangée.');
      expect(find.textContaining('métal sur Terre'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      // Ni l'une ni l'autre ne change ou ne se répète à chaque tour de jeu.
      messages.currentState!.clearSnackBars();
      await tester.pumpAndSettle();
      etat.tick(elapsedSeconds: 1);
      await tester.pumpAndSettle();
      expect(etat.storyMessage, 'Gisements épuisés. Consigne inchangée.');
      expect(find.textContaining('métal sur Terre'), findsOneWidget);
      etat.dispose();
    });

    test('une partie déjà épuisée l\'annonce au rechargement', () async {
      final etat = await nouvellePartie();
      etat.marketManager.updateMarketStock(0);
      final json = etat.toSnapshot().toJson();
      final relance = GameState();
      await charger(relance, json);
      // Une seule annonce, quel que soit le nombre de tours : le message de l'IA.
      final annonces = <String>[relance.storyMessage];
      for (var i = 0; i < 60; i++) {
        relance.tick(elapsedSeconds: 1);
        if (relance.storyMessage != annonces.last) annonces.add(relance.storyMessage);
      }
      expect(annonces.where((m) => m == 'Gisements épuisés. Consigne inchangée.'), hasLength(1));
      expect(annonces.last, 'Gisements épuisés. Consigne inchangée.');
      relance.dispose();
      etat.dispose();
    });
  });

  group('Les parties existantes se chargent sans erreur', () {
    test('sauvegarde récente : tout est retrouvé, choix de vente compris', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(500);
      etat.buyAutoclipper();
      etat.setSellPrice(0.33);
      etat.setAutoSellEnabled(false);
      final json = etat.toSnapshot().toJson();
      final relance = GameState();
      await charger(relance, json);
      expect(contenu(relance), contenu(etat));
      expect(relance.autoSellEnabled, isFalse);
      relance.dispose();
      etat.dispose();
    });

    test('sauvegarde ancienne, sans recherches, agents ni vente automatique', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(42);
      final json = etat.toSnapshot().toJson();
      final core = json['core'] as Map<String, dynamic>;
      core
        ..remove('researchManager')
        ..remove('agentManager')
        ..remove('rareResourcesManager')
        ..remove('resetHistory')
        ..remove('resetCount');
      (core['marketManager'] as Map).remove('autoSellEnabled');
      (core['playerManager'] as Map).remove('upgrades');
      final relance = GameState();
      await charger(relance, json);
      expect(relance.playerManager.money, 42);
      expect(relance.autoSellEnabled, isTrue);
      relance.dispose();
      etat.dispose();
    });

    test('ancien format, sans instantané', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateMoney(42);
      final donnees = jsonDecode(jsonEncode(etat.prepareGameData())) as Map<String, dynamic>;
      final relance = GameState();
      relance.applyLoadedGameDataWithoutSnapshot('Ancienne', donnees);
      await relance.finishLoadGameAfterSnapshot('Ancienne', donnees);
      relance.tick(elapsedSeconds: 1);
      expect(relance.playerManager.money, 42);
      relance.dispose();
      etat.dispose();
    });
  });
}
