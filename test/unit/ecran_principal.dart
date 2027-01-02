// Montage du vrai écran principal pour les tests, avec la police d'Android.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/controllers/game_session_controller.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/main_screen.dart';
import 'package:paperclip2/services/background_music.dart';
import 'package:paperclip2/services/runtime/clock.dart';
import 'package:paperclip2/services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/lifecycle/app_lifecycle_handler.dart';
import 'package:paperclip2/services/notification_manager.dart';
import 'package:paperclip2/services/runtime/runtime_actions.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:provider/provider.dart';

/// Polices fournies avec Flutter : la police factice des tests est bien plus
/// large que celle d'Android.
Future<void> chargerPolices() async {
  final dossier = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> charger(String famille, List<String> fichiers) async {
    final chargeur = FontLoader(famille);
    for (final fichier in fichiers) {
      final octets = File('$dossier/$fichier').readAsBytesSync();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }

  await charger('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  await charger('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

/// Tous les textes de l'histoire, sans les réponses ni les alertes de Camille.
final textesHistoire = {for (final m in storyMessages) ...[m.text, if (m.again != null) m.again!]};

extension DernierMessage on GameState {
  /// Dernier message de l'histoire dans la conversation.
  String get storyMessage =>
      conversation.lastWhere((m) => textesHistoire.contains(m.text)).text;
}

/// Dernier message affiché en haut des onglets.
String affiche(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(StoryCard), matching: find.byType(Text)))
    .last
    .data!;

/// Menu déroulant des Améliorations ou du Labo.
Finder menu(String titre) =>
    find.byWidgetPredicate((w) => w is FoldCard && w.title == titre, skipOffstage: false);

/// Ouvre ce menu s'il est fermé.
Future<void> ouvrirMenu(WidgetTester tester, String titre) async {
  if (tester.widget<FoldCard>(menu(titre)).open) return;
  await tester.ensureVisible(menu(titre));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(menu(titre));
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Redessine après une modification faite directement dans le jeu.
Future<void> rafraichir(WidgetTester tester, GameState etat) async {
  etat.tick(elapsedSeconds: 0);
  await tester.pump();
}

/// [vu] : le joueur a déjà fermé les écrans de ces niveaux.
void monterAuNiveau(GameState etat, int niveau, {bool vu = true}) {
  while (etat.levelSystem.level < niveau) {
    etat.levelSystem.addExperience(20);
  }
  if (vu) niveauxVus(etat);
}

/// Le joueur a déjà fermé l'écran des niveaux gagnés jusqu'ici.
void niveauxVus(GameState etat) {
  if (etat.levelUps case final gagnes?) etat.markLevelUpsSeen(gagnes);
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

/// Le temps des tests est simulé : sans cette horloge, le jeu compterait les
/// quelques millisecondes réelles entre deux tours, au lieu d'une seconde.
class _HorlogeArretee implements Clock {
  final DateTime _heure = DateTime.now();

  @override
  DateTime now() => _heure;
}

class JeuAffiche {
  final GameState etat;
  final GameSessionController session;

  JeuAffiche(this.etat, this.session);

  Future<void> fermer(WidgetTester tester) async {
    session.stopSession();
    await tester.pumpWidget(const SizedBox());
    // Le bonus d'expérience des niveaux multiples de 5 dure cinq minutes : on le
    // laisse finir avant de détruire la partie.
    await tester.pump(const Duration(minutes: 10));
    session.dispose();
    etat.dispose();
    await tester.pump(const Duration(minutes: 1));
  }
}

Future<JeuAffiche> ouvrirEcranPrincipal(
  WidgetTester tester, {
  GameState? partie,
  Size taille = const Size(412, 915),
  GlobalKey? capture,
  BackgroundMusicService? musique,
}) async {
  Provider.debugCheckInvalidValueType = null;
  await tester.runAsync(chargerPolices);
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final etat = partie ?? GameState();
  niveauxVus(etat);
  if (partie == null) await etat.createNewEnterprise('Usine Test');
  // Les messages du jeu arrivent à l'écran comme dans `main.dart`.
  final messages = GlobalKey<ScaffoldMessengerState>();
  NotificationManager.instance.setScaffoldMessengerKey(messages);
  final session = GameSessionController(etat, clock: _HorlogeArretee());
  final runtime = GameRuntimeCoordinator(
    gameState: etat,
    lifecycleHandler: AppLifecycleHandler(onLifecycleSave: ({required String reason}) async {}),
    autoSaveService: etat.autoSaveService,
    gameSessionController: session,
  );
  await tester.pumpWidget(RepaintBoundary(
    key: capture,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider<GameState>.value(value: etat),
        Provider<GameRuntimeCoordinator>.value(value: runtime),
        Provider<RuntimeActions>(create: (_) => RuntimeActions(runtimeCoordinator: runtime)),
        Provider<BackgroundMusicService>.value(value: musique ?? _MusiqueMuette()),
        ChangeNotifierProvider<EventManager>.value(value: EventManager.instance),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: messages,
        debugShowCheckedModeBanner: false,
        home: const MainScreen(),
      ),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
  return JeuAffiche(etat, session);
}
