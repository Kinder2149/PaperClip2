// Défauts trouvés par la vérification finale de la refonte ClipFactory :
// un groupe par défaut, chaque test échouait avant sa correction.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/controllers/game_session_controller.dart';
import 'package:paperclip2/managers/market_manager.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/presentation/adapters/event_manager_domain_event_adapter.dart';
import 'package:paperclip2/screens/conflict_resolution_screen.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/screens/main_screen.dart';
import 'package:paperclip2/screens/panels/progression_panel.dart';
import 'package:paperclip2/screens/panels/statistics_panel.dart';
import 'package:paperclip2/screens/profile_screen.dart';
import 'package:paperclip2/screens/welcome_screen.dart';
import 'package:paperclip2/services/background_music.dart';
import 'package:paperclip2/services/backend/protected_http_client.dart';
import 'package:paperclip2/services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/google/google_bootstrap.dart';
import 'package:paperclip2/services/lifecycle/app_lifecycle_handler.dart';
import 'package:paperclip2/services/notification_manager.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/persistence/old_games.dart';
import 'package:paperclip2/services/runtime/runtime_actions.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';
import 'package:paperclip2/widgets/dialogs/offline_progress_dialog.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:paperclip2/models/save_game.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';
import 'faux_services.dart';
import 'histoire_etape4_test.dart' show metalRestant, nouvellePartie, partieFinie, passer, recharger, texteDe;
import 'simulateur.dart';

const petit = Size(360, 640);
const moyen = Size(412, 915);

final _sauvegardes = GamePersistenceOrchestrator.instance;

/// Dossier où ranger les captures ; rien n'est écrit sans lui.
final _dossierCaptures = Platform.environment['CAPTURES'];

Future<void> capturer(WidgetTester tester, GlobalKey cle, String nom) async {
  if (_dossierCaptures == null) return;
  await tester.runAsync(() async {
    final cadre = cle.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await cadre.toImage(pixelRatio: 2);
    final octets = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dossierCaptures/$nom.png').writeAsBytesSync(octets!.buffer.asUint8List());
  });
}

Finder boutonDe(String texte) => find
    .ancestor(of: find.textContaining(texte), matching: find.bySubtype<ButtonStyleButton>())
    .first;

/// Tout ce que contient l'écran, pour savoir si un texte est réellement visible.
bool vraimentVisible(WidgetTester tester, Finder texte) {
  if (texte.evaluate().isEmpty) return false;
  for (final e in find.ancestor(of: texte.first, matching: find.byType(FadeTransition)).evaluate()) {
    if ((e.widget as FadeTransition).opacity.value < 0.95) return false;
  }
  final cadre = tester.getRect(texte.first);
  final zone = Offset.zero & tester.view.physicalSize;
  if (!zone.contains(cadre.topLeft) || !zone.contains(cadre.bottomRight)) return false;
  // Rien ne passe devant : l'appui au milieu du texte atteint bien ce texte.
  return texte.hitTestable().evaluate().isNotEmpty;
}

/// Partie sans métal, sans trombone et sans de quoi racheter un lot.
Future<GameState> partieASec({double argent = 5, double terre = 100}) async {
  final etat = await nouvellePartie(niveau: 6);
  while (etat.playerManager.autoClipperCount < 3) {
    etat.playerManager.updateMoney(etat.effectiveAutoclipperCost);
    etat.buyAutoclipper();
  }
  metalRestant(etat, terre);
  etat.playerManager
    ..updateMetal(0)
    ..updatePaperclips(0)
    ..updateMoney(argent);
  return etat;
}

/// Écran seul, avec les services dont l'accueil et le profil ont besoin.
Future<(GameState, GlobalKey)> ouvrirSeul(
  WidgetTester tester,
  Widget ecran, {
  Size taille = moyen,
  GameState? partie,
}) async {
  Provider.debugCheckInvalidValueType = null;
  await tester.runAsync(chargerPolices);
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final etat = partie ?? GameState();
  final session = GameSessionController(etat);
  final runtime = GameRuntimeCoordinator(
    gameState: etat,
    lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
    autoSaveService: etat.autoSaveService,
    gameSessionController: session,
  );
  _arreter = session.stopSession;
  final google = createGoogleServices(enableOnAndroid: false);
  final cle = GlobalKey();
  final messages = GlobalKey<ScaffoldMessengerState>();
  NotificationManager.instance.setScaffoldMessengerKey(messages);
  await tester.pumpWidget(RepaintBoundary(
    key: cle,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider<GameState>.value(value: etat),
        Provider<GameRuntimeCoordinator>.value(value: runtime),
        Provider<RuntimeActions>(create: (_) => RuntimeActions(runtimeCoordinator: runtime)),
        Provider<BackgroundMusicService>.value(value: BackgroundMusicService()),
        ChangeNotifierProvider<EventManager>.value(value: EventManager.instance),
        Provider<GoogleServicesBundle>.value(value: google),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: messages,
        debugShowCheckedModeBanner: false,
        home: ecran,
      ),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
  return (etat, cle);
}

void Function()? _arreter;

/// Laisse finir les minuteries avant la fin du test.
Future<void> refermer(WidgetTester tester, GameState etat) async {
  _arreter?.call();
  etat.autoSaveService.stop();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 10));
}

Future<List<String>> parties() async => [
      for (final p in await _sauvegardes.listSaves())
        if (!p.name.contains(GameConstants.BACKUP_DELIMITER)) p.id,
    ];

/// Une entreprise déjà enregistrée sur ce téléphone.
Future<(Telephone, String)> telephoneAvecPartie(WidgetTester tester, {String nom = 'Usine Une'}) async {
  final telephone = Telephone()..ouvrir();
  _sauvegardes.setCloudPort(FauxServiceEnLigne()..enPanne = true);
  final etat = GameState();
  await tester.runAsync(() async {
    await etat.createNewEnterprise(nom);
    for (var i = 0; i < 12; i++) {
      etat.producePaperclip();
    }
    await _sauvegardes.saveGameById(etat);
  });
  final id = etat.enterpriseId!;
  etat.dispose();
  return (telephone, id);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EventManager.instance.notificationStream.value = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.audio_session'),
      (_) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  group('B1 : une partie n\'est jamais bloquée tant qu\'il reste du métal sur Terre', () {
    for (final taille in [petit, moyen]) {
      testWidgets('tout dépensé : le secours s\'affiche et relance la partie, $taille',
          (tester) async {
        final etat = await partieASec();
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        await passer(tester, 2);
        final secours = boutonDe('métal · gratuit');
        expect(secours.hitTestable(), findsOneWidget, reason: 'visible sans défiler');
        final phrase = tester
            .widget<Text>(find.descendant(of: find.byType(StoryCard), matching: find.byType(Text)))
            .data!;
        expect(storyMessages.map((m) => m.text), isNot(contains(phrase)));
        await capturer(tester, cle, 'secours_${taille.width.toInt()}');

        final terre = etat.marketManager.marketMetalStock;
        final argent = etat.playerManager.money;
        await tester.tap(secours);
        await tester.pump();
        final donne = etat.playerManager.metal;
        expect(donne, greaterThan(0));
        expect(etat.marketManager.marketMetalStock, terre - donne, reason: 'pris sur la Terre');
        expect(etat.playerManager.money, argent);
        expect(find.textContaining('métal · gratuit'), findsNothing, reason: 'une fois à la fois');

        // Au prix de vente et au prix du métal les pires du début, la partie repart.
        await passer(tester, 120);
        expect(etat.canBuyMetal(), isTrue);
        await jeu.fermer(tester);
      });
    }

    testWidgets('pas de métal gratuit quand la partie peut continuer', (tester) async {
      final etat = await partieASec();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      Future<void> pasDeSecours(String cas) async {
        await rafraichir(tester, etat);
        expect(find.textContaining('métal · gratuit'), findsNothing, reason: cas);
      }

      etat.playerManager.updateMetal(1);
      await pasDeSecours('encore du métal');
      etat.setAutoSellEnabled(false);
      etat.playerManager
        ..updateMetal(0)
        ..updatePaperclips(3);
      await pasDeSecours('des trombones à vendre');
      etat.playerManager
        ..updatePaperclips(0)
        ..updateMoney(GameConstants.METAL_PACK_AMOUNT * etat.effectiveMetalUnitPrice);
      await pasDeSecours('de quoi acheter un lot');
      await jeu.fermer(tester);
    });

    testWidgets('le prix du métal monte : le secours arrive aussi', (tester) async {
      // 20 € suffisaient au prix de départ, plus au prix de fin.
      final etat = await partieASec(argent: 20, terre: 8);
      for (var i = 0; i < 30; i++) {
        etat.tick(elapsedSeconds: 1);
      }
      expect(etat.canBuyMetal(), isFalse);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await passer(tester, 1);
      expect(boutonDe('métal · gratuit').hitTestable(), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('vente automatique coupée avec du stock : elle se rallume', (tester) async {
      final etat = await nouvellePartie();
      etat.setAutoSellEnabled(false);
      etat.playerManager
        ..updateMetal(0)
        ..updatePaperclips(200)
        ..updateMoney(0);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.tap(find.text('Marché'));
      await passer(tester, 1);
      await tester.tap(find.byType(Switch));
      await passer(tester, 60);
      expect(etat.playerManager.money, greaterThan(10));
      await jeu.fermer(tester);
    });

    testWidgets('au retour d\'une absence et après rechargement', (tester) async {
      final etat = await partieASec();
      final relance = await recharger(etat.toSnapshot().toJson());
      relance.applyOfflineWithService(
        now: DateTime.now().add(const Duration(hours: 8)),
        lastActiveAt: DateTime.now(),
      );
      final jeu = await ouvrirEcranPrincipal(tester, partie: relance);
      expect(boutonDe('métal · gratuit').hitTestable(), findsOneWidget);
      await jeu.fermer(tester);
      etat.dispose();
    });

    testWidgets('Terre vide : pas de secours, la scène de fin s\'ouvre', (tester) async {
      final etat = await partieASec(terre: 0);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await passer(tester, 1);
      expect(find.byType(EndingScreen), findsOneWidget);
      expect(find.textContaining('métal · gratuit', skipOffstage: false), findsNothing);
      await jeu.fermer(tester);
    });
  });

  group('B2 : chaque annonce de niveau se voit', () {
    for (final taille in [petit, moyen]) {
      testWidgets('des niveaux 2 à 15, espacés de 30 secondes, $taille', (tester) async {
        final etat = await nouvellePartie();
        etat.levelSystem.setDomainEventSink(EventManagerDomainEventAdapter());
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        jeu.session.stopSession();
        for (var niveau = 2; niveau <= 15; niveau++) {
          monterAuNiveau(etat, niveau);
          final annonce = find.textContaining(RegExp('Niveau $niveau [Aa]tteint'));
          var vue = 0;
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 500));
            if (vraimentVisible(tester, annonce)) vue++;
            if (niveau == 3 && i == 3) await capturer(tester, cle, 'niveau_${taille.width.toInt()}');
          }
          if (const [2, 3, 5, 7, 15].contains(niveau)) {
            expect(vue, greaterThanOrEqualTo(6), reason: 'niveau $niveau : au moins 3 secondes');
          }
          expect(vraimentVisible(tester, annonce), isFalse, reason: 'niveau $niveau : se referme');
          await passer(tester, 15);
        }
        await jeu.fermer(tester);
      });
    }

    testWidgets('même quand une annonce remplace la précédente', (tester) async {
      final etat = await nouvellePartie();
      etat.levelSystem.setDomainEventSink(EventManagerDomainEventAdapter());
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      monterAuNiveau(etat, 2);
      await passer(tester, 1);
      monterAuNiveau(etat, 3);
      await passer(tester, 3);
      expect(vraimentVisible(tester, find.textContaining(RegExp('Niveau 3 [Aa]tteint'))), isTrue);
      await jeu.fermer(tester);
    });
  });

  group('G1 : aucun message ne couvre « Produire » ni les onglets', () {
    const long = 'Un message du jeu assez long pour prendre deux lignes entières\n'
        'Et une deuxième partie, elle aussi plutôt longue, pour prendre toute la place';

    for (final (taille, texte) in [(petit, 1.0), (petit, 2.0), (moyen, 1.0)]) {
      testWidgets('dans les trois onglets, $taille, texte x $texte', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final etat = await nouvellePartie(niveau: 8);
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille);
        for (final onglet in ['Marché', 'Améliorations', 'Production']) {
          await tester.tap(find.descendant(
              of: find.byType(NavigationBar), matching: find.text(onglet)));
          await passer(tester, 1);
          for (final niveau in NotificationLevel.values) {
            NotificationManager.instance.showNotification(message: '$niveau $long', level: niveau);
            await passer(tester, 2);
            final message = find.textContaining('$niveau Un message');
            expect(vraimentVisible(tester, message), isTrue, reason: '$onglet : $niveau se lit');
            expect(find.byType(NavigationBar).hitTestable(at: Alignment.topCenter), findsOneWidget);
            expect(find.byType(NavigationBar).hitTestable(at: Alignment.center), findsOneWidget);
            if (onglet == 'Améliorations') {
              expect(find.text('Agents').hitTestable(), findsOneWidget);
            }
            if (onglet == 'Production') {
              for (final point in [Alignment.topCenter, Alignment.center, Alignment.bottomCenter]) {
                expect(boutonDe('Produire').hitTestable(at: point * 0.95), findsOneWidget);
              }
              final avant = etat.statistics.manualPaperclipsProduced;
              await tester.tap(boutonDe('Produire'));
              expect(etat.statistics.manualPaperclipsProduced, avant + 1);
            }
            await passer(tester, 12);
            expect(message, findsNothing, reason: 'il se referme seul');
          }
        }
        await jeu.fermer(tester);
      });
    }

    testWidgets('onglet verrouillé : expliqué sans gêner', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, taille: petit);
      await tester.tap(find.text('Niveau 5'));
      await passer(tester, 2);
      expect(vraimentVisible(tester, find.text('Le Marché s\'ouvre au niveau 5.')), isTrue);
      expect(boutonDe('Produire').hitTestable(), findsOneWidget);
      expect(find.text('Niveau 5').hitTestable(), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('un message d\'un autre écran ne suit pas le joueur dans le jeu', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      await tester.tap(find.byTooltip('Progression et statistiques'));
      await passer(tester, 2);
      NotificationManager.instance
          .showNotification(message: 'Message du parcours', duration: const Duration(minutes: 1));
      await passer(tester, 2);
      expect(find.text('Message du parcours').hitTestable(), findsOneWidget);
      await tester.pageBack();
      await passer(tester, 2);
      expect(boutonDe('Produire').hitTestable(), findsOneWidget);
      expect(boutonDe('Produire').hitTestable(at: Alignment.bottomCenter * 0.95), findsOneWidget);
      await jeu.fermer(tester);
    });

    for (final taille in [petit, moyen]) {
      testWidgets('l\'invitation à se connecter : une seule fois, discrète, $taille',
          (tester) async {
        await FauxCompte.installer();
        Telephone().ouvrir();
        _sauvegardes.setCloudPort(FauxServiceEnLigne()..enPanne = true);
        final etat = await nouvellePartie();
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        var fois = 0, secondes = 0;
        var avant = false;
        for (var minute = 0; minute < 7; minute++) {
          await _sauvegardes.requestManualSave(etat, reason: 'essai');
          for (var s = 0; s < 60; s++) {
            await tester.pump(const Duration(seconds: 1));
            final la = vraimentVisible(tester, find.textContaining('Google'));
            if (la && !avant) fois++;
            if (la) {
              secondes++;
              if (secondes == 2) await capturer(tester, cle, 'invitation_${taille.width.toInt()}');
              expect(boutonDe('Produire').hitTestable(), findsOneWidget);
            }
            avant = la;
          }
        }
        expect(fois, 1);
        expect(secondes, lessThanOrEqualTo(6));
        await jeu.fermer(tester);
      });
    }
  });

  group('G2 : les derniers messages sont lus avant la pénurie', () {
    /// Partie à 16 % de métal, que la nuit suivante épuise.
    GameState avantLaDerniereNuit(HorlogeSimulee horloge) {
      final etat = GameState(clock: horloge, random: Random(1));
      while (etat.levelSystem.level < 30) {
        etat.levelSystem.addExperience(etat.levelSystem.experienceForNextLevel);
      }
      for (var i = 0; i < 350; i++) {
        etat.playerManager.updateMoney(1e30);
        etat.buyAutoclipper();
      }
      for (final id in ['resource_storage_1', 'unlock_agent_metal', 'resource_auto_buy']) {
        etat.purchaseResearch(id);
      }
      etat.playerManager.updateMoney(1e9);
      metalRestant(etat, 16);
      etat.markLastActiveAt(horloge.now());
      return etat;
    }

    void dormir(GameState etat, HorlogeSimulee horloge) {
      horloge.avancer(const Duration(hours: 11));
      etat.applyOfflineWithService(now: horloge.now(), lastActiveAt: etat.lastActiveAt);
      expect(etat.isStoryOver, isTrue);
    }

    /// Lit toute l'histoire jusqu'à l'instant présent.
    void toutLire(GameState etat) {
      for (var i = 0; i < 400; i++) {
        etat.tick(elapsedSeconds: 1);
        metalRestant(etat, 16);
      }
    }

    test('dans l\'ordre, sans attente pénible, puis la fin', () {
      final horloge = HorlogeSimulee(DateTime.utc(2027, 1, 4, 23));
      final etat = avantLaDerniereNuit(horloge);
      toutLire(etat);
      dormir(etat, horloge);
      final lus = <String>[etat.storyMessage];
      var attente = 0;
      while (etat.storyMessage != texteDe('penurie') && attente < 120) {
        expect(etat.isEndingDue, isFalse, reason: 'la fin attend les messages');
        etat.tick(elapsedSeconds: 1);
        attente++;
        if (etat.storyMessage != lus.last) lus.add(etat.storyMessage);
      }
      expect(lus, [texteDe('metal_10'), texteDe('dernier_message'), texteDe('penurie')]);
      expect(attente, inInclusiveRange(6, 15));
      expect(etat.isEndingDue, isTrue);
      etat.dispose();
    });

    test('fermer l\'application au milieu ne fait rien perdre', () async {
      final horloge = HorlogeSimulee(DateTime.utc(2027, 1, 4, 23));
      final etat = avantLaDerniereNuit(horloge);
      toutLire(etat);
      dormir(etat, horloge);
      expect(etat.storyMessage, texteDe('metal_10'));
      final relance = await recharger(etat.toSnapshot().toJson());
      final lus = <String>[relance.storyMessage];
      for (var i = 0; i < 60; i++) {
        relance.tick(elapsedSeconds: 1);
        if (relance.storyMessage != lus.last) lus.add(relance.storyMessage);
      }
      expect(lus, [texteDe('metal_10'), texteDe('dernier_message'), texteDe('penurie')]);
      expect(relance.isEndingDue, isTrue);
      etat.dispose();
      relance.dispose();
    });

    test('tant que le bilan d\'absence cache l\'histoire, elle attend', () {
      final horloge = HorlogeSimulee(DateTime.utc(2027, 1, 4, 23));
      final etat = avantLaDerniereNuit(horloge);
      toutLire(etat);
      dormir(etat, horloge);
      etat.isStoryHidden = true;
      for (var i = 0; i < 120; i++) {
        etat.tick(elapsedSeconds: 1);
      }
      expect(etat.storyMessage, texteDe('metal_10'));
      expect(etat.isEndingDue, isFalse);
      etat.isStoryHidden = false;
      for (var i = 0; i < 30; i++) {
        etat.tick(elapsedSeconds: 1);
      }
      expect(etat.storyMessage, texteDe('penurie'));
      etat.dispose();
    });
  });

  group('G3 : l\'interrupteur « Musique » dit vrai', () {
    testWidgets('allumé quand la musique joue, un seul appui la coupe', (tester) async {
      await FauxCompte.installer();
      final lecteurs = FauxLecteurs();
      JustAudioPlatform.instance = lecteurs;
      final musique = BackgroundMusicService();
      // Comme l'application : préparée au lancement, puis encore par l'écran de jeu.
      await tester.runAsync(() async {
        await musique.initialize();
        unawaited(musique.play());
      });
      final jeu = await ouvrirEcranPrincipal(tester, musique: musique);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await passer(tester, 2);
      expect(lecteurs.onEntendLaMusique, isTrue);

      Future<bool> interrupteur() async => tester.widget<Switch>(find.byType(Switch)).value;
      await tester.tap(find.byIcon(Icons.settings));
      await passer(tester, 2);
      expect(await interrupteur(), isTrue);
      await tester.tap(find.byType(Switch));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await passer(tester, 1);
      expect(await interrupteur(), isFalse);
      expect(lecteurs.onEntendLaMusique, isFalse);

      // Coupée, elle le reste en revenant dans le jeu.
      await tester.tap(find.byType(Switch));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await passer(tester, 1);
      expect(await interrupteur(), isTrue);
      expect(lecteurs.onEntendLaMusique, isTrue);
      await jeu.fermer(tester);
    });

    testWidgets('coupée par le joueur, elle ne se relance pas à l\'ouverture', (tester) async {
      await FauxCompte.installer();
      SharedPreferences.setMockInitialValues({'game_music_state_Usine Test': false});
      final lecteurs = FauxLecteurs();
      JustAudioPlatform.instance = lecteurs;
      final jeu = await ouvrirEcranPrincipal(tester, musique: BackgroundMusicService());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await passer(tester, 2);
      expect(lecteurs.onEntendLaMusique, isFalse);
      await jeu.fermer(tester);
    });
  });

  group('G4 et G5 : l\'accueil sans compte', () {
    testWidgets('« Reprendre » dès qu\'une partie existe, sans être connecté', (tester) async {
      await FauxCompte.installer();
      final (_, id) = await telephoneAvecPartie(tester);
      final (etat, cle) = await ouvrirSeul(tester, const WelcomeScreen(), taille: petit);
      await capturer(tester, cle, 'accueil_reprendre_360');
      expect(find.textContaining('REPRENDRE'), findsOneWidget);
      expect(find.textContaining('AVEC GOOGLE').hitTestable(), findsOneWidget);
      await tester.tap(find.textContaining('REPRENDRE'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await passer(tester, 2);
      expect(find.byType(MainScreen), findsOneWidget);
      expect(etat.enterpriseId, id);
      expect(etat.statistics.totalPaperclipsProduced, 12);
      await refermer(tester, etat);
    });

    testWidgets('partie encore en mémoire : rien n\'est perdu en revenant du menu', (tester) async {
      await FauxCompte.installer();
      final (_, id) = await telephoneAvecPartie(tester);
      final partie = GameState();
      await tester.runAsync(() => _sauvegardes.loadGameById(partie, id));
      partie.producePaperclip(); // pas encore enregistré
      final (etat, _) = await ouvrirSeul(tester, const WelcomeScreen(), partie: partie);
      await tester.tap(find.textContaining('REPRENDRE'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await passer(tester, 2);
      expect(find.byType(MainScreen), findsOneWidget);
      expect(etat.statistics.totalPaperclipsProduced, greaterThanOrEqualTo(13));
      await refermer(tester, etat);
    });

    testWidgets('créer une autre entreprise demande une confirmation claire', (tester) async {
      await FauxCompte.installer();
      final (_, id) = await telephoneAvecPartie(tester);
      final (etat, _) = await ouvrirSeul(tester, const WelcomeScreen());
      await tester.tap(find.text('Créer une autre entreprise'));
      await passer(tester, 1);
      Future<void> creer() async {
        await tester.enterText(find.byType(TextField), 'Usine Deux');
        await tester.ensureVisible(find.text('CRÉER MON ENTREPRISE'));
        await tester.tap(find.text('CRÉER MON ENTREPRISE'));
        await passer(tester, 1);
      }

      await creer();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('Usine Une'), findsWidgets);
      await tester.tap(find.text('Garder mon entreprise'));
      await passer(tester, 1);
      expect(await tester.runAsync(parties), [id]);
      expect(etat.enterpriseId, isNull);

      await creer();
      await tester.tap(find.text('Remplacer'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await passer(tester, 2);
      expect(find.byType(MainScreen), findsOneWidget);
      expect(etat.enterpriseName, 'Usine Deux');
      expect(await tester.runAsync(parties), [etat.enterpriseId], reason: 'une seule entreprise');
      await refermer(tester, etat);
    });

    for (final panne in [false, true]) {
      testWidgets(
          panne
              ? 'connecté, service en panne : l\'entreprise est gardée et le joueur prévenu'
              : 'connecté : l\'ancienne entreprise ne revient pas du service en ligne',
          (tester) async {
        await FauxCompte.installer(connecte: true);
        final (_, id) = await telephoneAvecPartie(tester);
        final enLigne = FauxServiceEnLigne();
        _sauvegardes.setCloudPort(enLigne);
        await tester.runAsync(() async {
          final partie = GameState();
          await _sauvegardes.loadGameById(partie, id);
          await _sauvegardes.pushCloudById(enterpriseId: id, state: partie, uid: 'compte-test');
          partie.dispose();
        });
        enLigne.enPanne = panne;
        final (etat, _) = await ouvrirSeul(tester, const WelcomeScreen());
        await tester.tap(find.text('Créer une autre entreprise'));
        await passer(tester, 1);
        await tester.enterText(find.byType(TextField), 'Usine Deux');
        await tester.ensureVisible(find.text('CRÉER MON ENTREPRISE'));
        await tester.tap(find.text('CRÉER MON ENTREPRISE'));
        await passer(tester, 1);
        await tester.tap(find.text('Remplacer'));
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await passer(tester, 1);
        }
        if (panne) {
          expect(find.textContaining('Ton entreprise est toujours là'), findsOneWidget);
          expect(await tester.runAsync(parties), [id]);
          expect(etat.enterpriseId, isNull);
        } else {
          expect(find.byType(MainScreen), findsOneWidget);
          expect(await tester.runAsync(parties), [etat.enterpriseId]);
          expect(enLigne.emplacement.toString(), isNot(contains(id)));
        }
        await refermer(tester, etat);
      });
    }

    testWidgets('la connexion Google s\'atteint aussi depuis les réglages', (tester) async {
      await FauxCompte.installer();
      final jeu = await ouvrirEcranPrincipal(tester, taille: petit);
      await tester.tap(find.byIcon(Icons.settings));
      await passer(tester, 2);
      await tester.scrollUntilVisible(find.text('Se connecter avec Google'), 100,
          scrollable: find.byType(Scrollable).last);
      await passer(tester, 1);
      expect(find.text('Se connecter avec Google').hitTestable(), findsOneWidget);
      await jeu.fermer(tester);
    });

    for (final taille in [petit, moyen]) {
      testWidgets('première ouverture : tout tient à l\'écran, $taille', (tester) async {
        await FauxCompte.installer();
        Telephone().ouvrir();
        final (etat, cle) = await ouvrirSeul(tester, const WelcomeScreen(), taille: taille);
        await capturer(tester, cle, 'accueil_${taille.width.toInt()}');
        expect(tester.takeException(), isNull, reason: 'rien ne dépasse');
        expect(find.text('CRÉER MON ENTREPRISE').hitTestable(), findsOneWidget);
        expect(vraimentVisible(tester, find.text('SE CONNECTER AVEC GOOGLE')), isTrue);
        await refermer(tester, etat);
      });
    }

    testWidgets('texte agrandi et clavier ouvert : tout s\'atteint en défilant', (tester) async {
      await FauxCompte.installer();
      Telephone().ouvrir();
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (etat, _) = await ouvrirSeul(tester, const WelcomeScreen(), taille: petit);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await passer(tester, 1);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('SE CONNECTER AVEC GOOGLE'));
      await passer(tester, 1);
      expect(find.text('SE CONNECTER AVEC GOOGLE').hitTestable(), findsOneWidget);
      await refermer(tester, etat);
    });
  });

  group('G6 : suppression refusée par le service en ligne', () {
    for (final compteRefuse in [false, true]) {
      testWidgets(
          'le joueur est prévenu, rien n\'est effacé, il peut réessayer'
          '${compteRefuse ? ' ; compte pas supprimé : il le sait' : ''}', (tester) async {
        final compte = await FauxCompte.installer(connecte: true);
        final (telephone, id) = await telephoneAvecPartie(tester);
        final enLigne = FauxServiceEnLigne();
        _sauvegardes.setCloudPort(enLigne);
        final partie = GameState();
        await tester.runAsync(() async {
          await _sauvegardes.loadGameById(partie, id);
          await _sauvegardes.pushCloudById(enterpriseId: id, state: partie, uid: 'compte-test');
        });
        expect(enLigne.emplacement, isNotNull);
        enLigne.enPanne = true;
        final (etat, _) = await ouvrirSeul(tester, const ProfileScreen(),
            partie: partie, taille: const Size(800, 1200));

        await tester.ensureVisible(find.text('Supprimer mon entreprise'));
        await passer(tester, 1);
        await tester.tap(find.text('Supprimer mon entreprise'));
        await passer(tester, 1);
        await tester.tap(find.text('Continuer'));
        await passer(tester, 1);
        await tester.tap(find.text('Supprimer définitivement'));
        await passer(tester, 5);
        expect(find.textContaining('supprimés définitivement'), findsNothing);
        expect(find.text('Suppression impossible pour l\'instant'), findsOneWidget);
        expect(telephone.texte('save_data_$id'), isNotNull);
        expect(etat.enterpriseId, id);
        expect(compte.suppressions, 0);

        enLigne.enPanne = false;
        compte.refuseSuppression = compteRefuse;
        await tester.tap(find.text('Réessayer'));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await passer(tester, 2);
        expect(find.textContaining('pas encore ton compte'),
            compteRefuse ? findsOneWidget : findsNothing);
        expect(enLigne.emplacement, isNull);
        expect(telephone.cles('save_data_'), isEmpty);
        expect(etat.enterpriseId, isNull);
        expect(compte.suppressions, compteRefuse ? 0 : 1);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        await refermer(tester, etat);
      });
    }
  });

  group('G7 : la première partie ne passe jamais sous 3 jours', () {
    final joueurs = [
      Joueur.assidu,
      Joueur.acharne,
      Joueur.tresActif(3),
      Joueur.tresActif(16),
      Joueur.tresActif(2, passages: 12),
      Joueur.tresActif(16, passages: 12),
    ];
    for (final joueur in joueurs) {
      test('${joueur.nom}, façons de jouer les plus rapides', () {
        for (final achats in [Achats.gourmand, Achats.sansEconomie]) {
          final partie = Simulateur(joueur, achats: achats).jouer();
          expect(partie.etapes, contains('pénurie'));
          // Marge : la cible est 3 jours.
          expect(partie.jours, inInclusiveRange(3.3, 5), reason: achats.name);
        }
      });
    }

    test('référence entre 3 et 5 jours, léger sous 6 jours, toutes façons de jouer', () {
      for (final achats in Achats.values) {
        if (achats == Achats.distrait) continue;
        expect(Simulateur(Joueur.reference, achats: achats).jouer().jours,
            inInclusiveRange(3.3, 5), reason: achats.name);
        expect(Simulateur(Joueur.leger, achats: achats).jouer().jours, lessThan(6),
            reason: achats.name);
      }
    });
  });

  group('M1 : plus cher ne fait jamais vendre plus', () {
    test('sur toute la réglette, quel que soit le prix du concurrent', () {
      final marche = MarketManager(random: Random(3));
      final etat = GameState();
      marche.setManagers(etat.statistics, etat.researchManager, levelSystem: etat.levelSystem);
      var plusBas = 1.0;
      for (var i = 0; i < 2000; i++) {
        marche.updateMarketState(elapsedSeconds: 1, sellPrice: 0.25);
        plusBas = min(plusBas, marche.competitorPrice);
        var avant = double.infinity;
        for (var c = 1; c <= 50; c++) {
          final ventes = marche.calculateDemand(c / 100, 0);
          expect(ventes, lessThanOrEqualTo(avant + 1e-9),
              reason: '$c centimes face à ${marche.competitorPrice}');
          avant = ventes;
        }
      }
      expect(plusBas, lessThan(0.25), reason: 'le cas du défaut est bien atteint');
      etat.dispose();
    });
  });

  testWidgets('M2 : le profil affiche le niveau', (tester) async {
    await FauxCompte.installer(connecte: true);
    Telephone().ouvrir();
    final (etat, _) = await ouvrirSeul(tester, const ProfileScreen(),
        partie: await nouvellePartie(niveau: 6), taille: const Size(800, 1200));
    expect(find.textContaining('Instance of'), findsNothing);
    expect(find.text('6'), findsOneWidget);
    await refermer(tester, etat);
  });

  group('M3 : les noms avec accents', () {
    const noms = ['Café', 'L’Écrou d\'Été', 'Œuvre Noël-Çà', 'Ünïon Ñandú 2'];

    for (final nom in noms) {
      testWidgets('« $nom » : créée à l\'accueil, puis retrouvée partout', (tester) async {
        await FauxCompte.installer();
        final telephone = Telephone()..ouvrir();
        final enLigne = FauxServiceEnLigne();
        _sauvegardes.setCloudPort(enLigne);
        final (etat, _) = await ouvrirSeul(tester, const WelcomeScreen());
        await tester.enterText(find.byType(TextField), nom);
        await tester.tap(find.text('CRÉER MON ENTREPRISE'));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await passer(tester, 2);
        expect(etat.enterpriseName, nom);
        await tester.runAsync(() async {
          await _sauvegardes.saveGameById(etat);
          await _sauvegardes.pushCloudById(
              enterpriseId: etat.enterpriseId!, state: etat, uid: 'compte-test');
        });
        await refermer(tester, etat);

        telephone.ouvrir();
        final relance = GameState();
        await tester.runAsync(() => _sauvegardes.loadGameById(relance, etat.enterpriseId!));
        expect(relance.enterpriseName, nom);
        expect(enLigne.metadata['enterpriseName'], nom);
      });
    }

    test('l\'envoi en ligne garde les accents, à l\'aller et au retour', () async {
      late String recu;
      final client = ProtectedHttpClient(
        tokenProvider: () async => 'jeton-de-test',
        inner: MockClient((requete) async {
          recu = utf8.decode(requete.bodyBytes);
          return http.Response.bytes(requete.bodyBytes, 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );
      for (final nom in noms) {
        final reponse = await client.put(Uri.parse('http://localhost.invalid/'), body: {'nom': nom});
        expect(jsonDecode(recu)['nom'], nom);
        expect(reponse.body['nom'], nom);
      }
    });

    test('ce qui n\'est pas un nom reste refusé', () {
      final etat = GameState();
      for (final nom in ['ab', 'a' * 31, 'Usine <b>', 'Usine|Une', 'a/b/c', '😀😀😀']) {
        expect(() => etat.setEnterpriseName(nom), throwsArgumentError, reason: nom);
      }
      etat.dispose();
    });
  });

  test('M4 : le message des machines reste vrai avec cinq ou cinquante machines', () {
    final texte = texteDe('dix_automates');
    expect(texte, isNot(matches(RegExp(r'\b(trois|quatre|cinq|\d+)\b', caseSensitive: false))));
  });

  testWidgets('M5 : un recommencement est toujours enregistré', (tester) async {
    await FauxCompte.installer();
    final telephone = Telephone()..ouvrir();
    _sauvegardes.setCloudPort(FauxServiceEnLigne()..enPanne = true);
    final etat = await nouvellePartie(niveau: 25);
    etat.statistics.setTotalPaperclipsProduced(900000);
    final runtime = GameRuntimeCoordinator(
      gameState: etat,
      lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
      autoSaveService: etat.autoSaveService,
      gameSessionController: GameSessionController(etat),
    );
    await tester.runAsync(() async {
      runtime.register();
      // Une autre sauvegarde importante juste avant.
      await etat.saveOnImportantEvent();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((await etat.performProgressionReset()).success, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    final ecrit = jsonDecode(telephone.texte('save_data_${etat.enterpriseId}')!);
    expect(ecrit['gameData']['gameSnapshot']['core']['resetCount'], 1);
    await tester.pump(const Duration(minutes: 10));
    etat.dispose();
  });

  test('M6 : la date de création survit au rechargement', () async {
    final horloge = HorlogeSimulee(DateTime.utc(2027, 1, 4, 18, 30));
    final etat = GameState(clock: horloge);
    await etat.createNewEnterprise('Usine Test');
    horloge.avancer(const Duration(days: 3));
    var relance = await recharger(etat.toSnapshot().toJson());
    expect(relance.enterpriseCreatedAt?.toUtc(), DateTime.utc(2027, 1, 4, 18, 30));
    relance = await recharger(relance.toSnapshot().toJson());
    expect(relance.enterpriseCreatedAt?.toUtc(), DateTime.utc(2027, 1, 4, 18, 30));
  });

  group('M7 : un petit nombre de copies de secours', () {
    test('après trente ouvertures, et l\'archive de l\'ancienne partie intacte', () async {
      await FauxCompte.installer();
      final telephone = Telephone.avecAnciennePartie('avance');
      String? archive;
      late String id;
      for (var i = 0; i < 30; i++) {
        telephone.ouvrir();
        _sauvegardes.setCloudPort(FauxServiceEnLigne()..enPanne = true);
        await _sauvegardes.checkAndRestoreLastSaveFromBackupIfNeeded();
        final etat = GameState();
        id = (await parties()).single;
        await _sauvegardes.loadGameById(etat, id);
        await _sauvegardes.requestLifecycleSave(etat);
        await pumpEventQueue();
        etat.dispose();
        archive ??= telephone.texte(telephone.cles('old_game_archive_').single);
      }
      final copies = [
        for (final p in await _sauvegardes.listSaves())
          if (p.name.contains(GameConstants.BACKUP_DELIMITER)) p.name,
      ];
      expect(copies.length, inInclusiveRange(1, 5));
      expect(copies, everyElement(startsWith(id)), reason: 'la restauration les cherche ainsi');
      expect(telephone.cles('save_data_').length, copies.length + 1);
      expect(telephone.texte(telephone.cles('old_game_archive_').single), archive);
    });

    test('les copies déjà accumulées, par dizaines, sont nettoyées', () async {
      await FauxCompte.installer();
      Telephone().ouvrir();
      _sauvegardes.setCloudPort(FauxServiceEnLigne()..enPanne = true);
      final etat = GameState();
      await etat.createNewEnterprise('Usine Une');
      await _sauvegardes.saveGameById(etat);
      final id = etat.enterpriseId!;
      final telephone = await LocalSaveGameManager.getInstance();
      final modele = (await telephone.loadSave(id))!;
      String copie(int n) => '$id${GameConstants.BACKUP_DELIMITER}${1700000000000 + n}';
      for (var n = 0; n < 80; n++) {
        await telephone.saveGame(SaveGame(
          id: copie(n),
          name: copie(n),
          lastSaveTime: DateTime.fromMillisecondsSinceEpoch(1700000000000 + n),
          gameData: modele.gameData,
          version: modele.version,
        ));
      }
      await _sauvegardes.loadGameById(etat, id);
      final noms = [for (final p in await _sauvegardes.listSaves()) p.name];
      final copies = noms.where((n) => n.contains(GameConstants.BACKUP_DELIMITER)).toList();
      expect(copies.length, inInclusiveRange(1, 5));
      expect(copies, contains(copie(79)), reason: 'les plus récentes restent');
      expect(await parties(), [id]);
      etat.dispose();
    });
  });

  testWidgets('M8 : les grands nombres des statistiques se lisent', (tester) async {
    final etat = await nouvellePartie();
    etat.statistics
      ..setTotalPaperclipsProduced(1234567)
      ..updateEconomics(moneyEarned: 98765.4)
      ..updateResources(metalPurchased: 54321.5);
    final (_, _) = await ouvrirSeul(tester, const Scaffold(body: StatisticsPanel()), partie: etat);
    final textes = [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        t.data!.replaceAll(RegExp(r'[\u00a0\u202f]'), ' '),
    ];
    expect(textes, contains('1 234 567'));
    expect(textes, contains('98 765,40 €'));
    expect(textes, contains('54 321,5'));
    expect(textes.where((t) => RegExp(r'\d\.\d').hasMatch(t)), isEmpty);
    await refermer(tester, etat);
  });

  test('Version 3.0.0 : seules les parties d\'avant la refonte sont reconnues comme anciennes',
      () async {
    expect(GameConstants.APP_VERSION, '3.0.0');
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: 3.0.0+20'));
    for (final type in ['debutant', 'moyen', 'avance', 'bloquee', 'vente_coupee']) {
      expect(OldGames.isOld(ancienInstantane(type)), isTrue, reason: type);
    }
    final etat = await nouvellePartie();
    expect(OldGames.isOld(etat.toSnapshot().toJson()), isFalse);
    etat.dispose();
  });

  group('Second tour : rien de coupé, des nombres écrits en français', () {
    /// Les textes à l'écran, espaces normales.
    List<String> textes(WidgetTester tester) => [
          for (final r in tester.allRenderObjects.whereType<RenderParagraph>())
            r.text.toPlainText().replaceAll(RegExp(r'[\u00a0\u202f]'), ' '),
        ];

    void toutSeLit(WidgetTester tester) {
      expect(tester.takeException(), isNull, reason: 'aucun débordement');
      for (final r in tester.allRenderObjects.whereType<RenderParagraph>()) {
        expect(r.didExceedMaxLines, isFalse, reason: r.text.toPlainText());
      }
      final faux = RegExp(r'\d\s?[KMBT]\b|\$|\d\.\d|(?<!/)\b\d{4,}|\d(h|m|s)\b');
      expect(textes(tester).where(faux.hasMatch), isEmpty);
    }

    Future<GameState> grandeEntreprise() async {
      final etat = await nouvellePartie(niveau: 27);
      etat.playerManager
        ..updateMoney(74123456.78)
        ..updatePaperclips(1741234);
      etat.statistics
        ..setTotalPaperclipsProduced(174123456)
        ..updateGameTime(45296);
      etat.rareResources
        ..spendQuantum(etat.quantum)
        ..spendPointsInnovation(etat.pointsInnovation)
        ..addQuantum(12345)
        ..addPointsInnovation(6789);
      etat.levelSystem.addExperience(20);
      return etat;
    }

    for (final taille in [petit, moyen]) {
      final largeur = taille.width.toInt();

      testWidgets('N5 : le profil en $largeur', (tester) async {
        await FauxCompte.installer(connecte: true);
        final (etat, cle) = await ouvrirSeul(tester, const ProfileScreen(),
            partie: await grandeEntreprise(), taille: taille);
        await capturer(tester, cle, 'profil_haut_$largeur');
        toutSeLit(tester);
        await tester.scrollUntilVisible(find.text('Se déconnecter'), 200,
            scrollable: find.byType(Scrollable).first);
        await passer(tester, 1);
        await capturer(tester, cle, 'profil_bas_$largeur');
        toutSeLit(tester);
        expect(textes(tester), containsAll(['12 345', '6 789', '1 741 234']));
        await refermer(tester, etat);
      });

      for (final choix in ConflictChoice.values) {
        testWidgets('N4 : le choix entre deux parties en $largeur, ${choix.name}', (tester) async {
          final telephone = await grandeEntreprise();
          final ailleurs = await nouvellePartie(niveau: 12);
          ailleurs.statistics
            ..setTotalPaperclipsProduced(654321)
            ..updateGameTime(7500);
          ailleurs.playerManager
            ..updateMoney(1234.5)
            ..updatePaperclips(42);
          ConflictChoice? reponse;
          final ecran = ConflictResolutionScreen(
            data: ConflictResolutionData(
              localSnapshot: telephone.toSnapshot(),
              cloudSnapshot: ailleurs.toSnapshot(),
              enterpriseId: telephone.enterpriseId!,
            ),
          );
          final (etat, cle) = await ouvrirSeul(
            tester,
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async => reponse = await Navigator.of(context)
                      .push<ConflictChoice>(MaterialPageRoute(builder: (_) => ecran)),
                  child: const Text('ouvrir'),
                ),
              ),
            ),
            taille: taille,
          );
          await tester.tap(find.text('ouvrir'));
          await passer(tester, 2);
          await capturer(tester, cle, 'choix_$largeur');
          toutSeLit(tester);
          expect(textes(tester),
              containsAll(['174 123 456', '654 321', '74 123 456,78 €', '1 234,50 €', '12 h 34', '2 h 05']));

          final garder = find.text(choix == ConflictChoice.keepLocal
              ? 'Garder celle du téléphone'
              : 'Garder celle en ligne');
          Future<void> demander() async {
            await tester.scrollUntilVisible(garder, 100, scrollable: find.byType(Scrollable).last);
            await tester.tap(garder);
            await passer(tester, 2);
          }

          await demander();
          await capturer(tester, cle, 'choix_confirmation_${choix.name}_$largeur');
          toutSeLit(tester);
          // Ce qui sera perdu, c'est l'autre.
          final perdu = choix == ConflictChoice.keepLocal ? '654 321' : '174 123 456';
          expect(textes(tester).where((t) => t.contains('$perdu trombones')), isNotEmpty);
          await tester.tap(find.text('Revenir au choix'));
          await passer(tester, 2);
          expect(reponse, isNull);
          await demander();
          await tester.tap(find.text('Garder et effacer l\'autre'));
          await passer(tester, 1);
          expect(reponse, choix);
          await refermer(tester, etat);
        });
      }

      testWidgets('tous les onglets en $largeur', (tester) async {
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester,
            partie: await grandeEntreprise(), taille: taille, capture: cle);
        jeu.session.stopSession();
        for (final onglet in ['Production', 'Marché', 'Améliorations']) {
          await tester.tap(find.text(onglet).last);
          await passer(tester, 1);
          final nombre = find.byType(Tab).evaluate().length;
          for (var i = 0; i < max(1, nombre); i++) {
            if (nombre > 0) {
              await tester.tap(find.byType(Tab).at(i), warnIfMissed: false);
              await passer(tester, 1);
            }
            await capturer(tester, cle, 'onglet_${onglet}_${i}_$largeur');
            final faux = RegExp(r'\d\s?[KMBT]\b|\$|\d\.\d|(?<!/)\b\d{4,}|\d(h|m|s)\b');
            expect(textes(tester).where(faux.hasMatch), isEmpty, reason: '$onglet $i');
          }
        }
        await jeu.fermer(tester);
      });

      testWidgets('« Mon parcours » en $largeur', (tester) async {
        final (etat, cle) = await ouvrirSeul(tester, const Scaffold(body: ProgressionPanel()),
            partie: await grandeEntreprise(), taille: taille);
        await capturer(tester, cle, 'parcours_$largeur');
        toutSeLit(tester);
        await tester.scrollUntilVisible(find.text('Temps de jeu'), 200,
            scrollable: find.byType(Scrollable).first);
        await capturer(tester, cle, 'parcours_bas_$largeur');
        toutSeLit(tester);
        expect(textes(tester), containsAll(['174 123 456', '12 h 34']));
        await refermer(tester, etat);
      });

      testWidgets('« Bon retour » en $largeur', (tester) async {
        final (etat, cle) = await ouvrirSeul(
          tester,
          const OfflineProgressDialog(
            absenceDuration: Duration(hours: 8, minutes: 5),
            paperclipsProduced: 176432,
            moneyEarned: 44108.5,
            wasCapped: false,
          ),
          taille: taille,
        );
        toutSeLit(tester);
        expect(textes(tester).join(' '), contains('176 432'));
        await capturer(tester, cle, 'bilan_grand_$largeur');
        await refermer(tester, etat);
      });

      testWidgets('« Revoir la fin » est visible en entier en $largeur', (tester) async {
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester,
            partie: await partieFinie(), taille: taille, capture: cle);
        await passer(tester, 15);
        await tester.ensureVisible(find.text('Garder ma partie terminée'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Garder ma partie terminée'));
        await passer(tester, 6);
        await capturer(tester, cle, 'penurie_$largeur');
        final bouton = tester.getRect(boutonDe('Revoir la fin'));
        expect(bouton.bottom, lessThanOrEqualTo(tester.getRect(boutonDe('Produire')).top));
        expect(vraimentVisible(tester, find.text('Revoir la fin')), isTrue);
        await jeu.fermer(tester);
      });
    }
  });
}
