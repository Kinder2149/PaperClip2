// Conversation et progression (3.1.0), étape 3 « Écran de niveau » (D2 côté IA,
// D4, D5, D6) : un groupe par critère visible.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/progression_system.dart';
import 'package:paperclip2/screens/conversation_screen.dart';
import 'package:paperclip2/screens/level_up_screen.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_etape2_test.dart' show capturer, grand, petit, textes;
import 'ecran_principal.dart';
import 'histoire_etape4_test.dart' show nouvellePartie, passer, recharger;

final ecran = find.byType(LevelUpScreen);
final continuer = find.widgetWithText(FilledButton, 'Continuer');

/// Une montée que le joueur n'a pas encore vue.
void gagner(GameState etat, int niveau) {
  final niveaux = etat.levelSystem;
  while (niveaux.level < niveau) {
    niveaux.addExperience(niveaux.calculateExperienceRequirement(niveaux.level) / 10);
  }
}

/// La même, à l'écran : le jeu qui avance la prévient.
void monter(GameState etat, int niveau) {
  gagner(etat, niveau);
  etat.tick(elapsedSeconds: 0);
}

Future<void> fermerEcran(WidgetTester tester) async {
  await tester.tap(continuer);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Usine laissée seule toute une nuit, du niveau 6 à bien plus haut.
Future<GameState> usineDuSoir() async {
  final etat = await nouvellePartie(niveau: 6);
  etat.playerManager
    ..updateAutoclippers(25)
    ..enableAutoMetalBuyer()
    ..updateMetal(1e9);
  return etat;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Prime et augmentations', () {
    test('10 € au niveau 2, 45 € au niveau 3, puis ×1,35 arrondi', () {
      expect([for (var n = 2; n <= 12; n++) LevelUps.primeFor(n)],
          [10, 45, 18, 25, 33, 45, 61, 82, 110, 150, 200]);
      for (var n = 5; n <= 45; n++) {
        expect(LevelUps.primeFor(n) / LevelUps.primeFor(n - 1), closeTo(1.35, 0.07), reason: '$n');
      }
    });

    test('ce qui est annoncé est ce qui est reçu et appliqué', () async {
      final etat = await nouvellePartie();
      etat.playerManager.updateAutoclippers(5);
      for (final (de, a) in [(2, 2), (3, 3), (4, 4), (5, 5), (6, 6), (7, 7), (8, 12), (13, 45)]) {
        final argent = etat.playerManager.money;
        final place = etat.playerManager.maxMetalStorage / etat.levelSystem.storageMultiplier;
        final placeAvant = etat.levelSystem.storageMultiplier;
        final production = etat.levelSystem.productionMultiplier;
        final demande = etat.levelSystem.salesMultiplier;
        final (points, quantum) = (etat.pointsInnovation, etat.quantum);
        gagner(etat, a);
        final gagne = etat.levelUps!;
        expect((gagne.from, gagne.to), (de, a));
        expect(etat.playerManager.money - argent, closeTo(gagne.prime, 0.01));
        expect(gagne.prime, [for (var n = de; n <= a; n++) LevelUps.primeFor(n)].reduce((x, y) => x + y));
        expect((etat.levelSystem.productionMultiplier - production) * 100,
            closeTo(gagne.productionGain, 0.001));
        expect((etat.levelSystem.salesMultiplier / demande - 1) * 100, closeTo(gagne.demandGain, 0.51));
        expect((etat.playerManager.maxMetalStorage / place - placeAvant) * 100,
            closeTo(gagne.storageGain, 0.001));
        expect(etat.pointsInnovation - points, gagne.innovation);
        expect(etat.quantum - quantum, gagne.quantum);
        etat.markLevelUpsSeen(gagne);
        expect(etat.levelUps, isNull);
      }
      etat.dispose();
    });

    test('au niveau 1, la place pour le métal ne change pas', () async {
      final etat = await nouvellePartie();
      expect(etat.playerManager.maxMetalStorage, GameConstants.INITIAL_STORAGE_CAPACITY);
      etat.dispose();
    });
  });

  group('Chaque niveau montre son écran', () {
    for (final taille in [petit, grand]) {
      testWidgets('des niveaux 2 à 20, $taille', (tester) async {
        final cle = GlobalKey();
        final etat = await nouvellePartie();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        jeu.session.stopSession();
        for (var niveau = 2; niveau <= 20; niveau++) {
          final argent = etat.playerManager.money;
          gagner(etat, niveau);
          final recu = etat.playerManager.money - argent;
          await rafraichir(tester, etat);
          await passer(tester, 3);
          Finder dans(String t) => find.descendant(of: ecran, matching: find.text(t));
          expect(dans('Niveau atteint'), findsOneWidget);
          expect(dans('$niveau'), findsOneWidget);
          expect(dans('+ ${GameFormat.money(recu, decimals: 0)}'), findsOneWidget);
          expect(dans('+5 %'), findsNWidgets(2), reason: 'production et place');
          expect(dans('+10 %'), findsOneWidget);
          expect(dans(LevelTexts.message(niveau)), findsOneWidget);
          expect(dans('Nouveau'), const [2, 3, 5, 7, 12].contains(niveau) ? findsOneWidget : findsNothing);
          expect(dans('×2'), niveau % 5 == 0 ? findsOneWidget : findsNothing);
          expect(continuer.hitTestable(), findsOneWidget);
          if (const [3, 7, 12].contains(niveau)) {
            await capturer(tester, cle, 'etape3-niveau$niveau-${taille.width.toInt()}');
          }
          await fermerEcran(tester);
          expect(ecran, findsNothing, reason: 'niveau $niveau : un seul écran');
          etat.levelSystem.elapse(300); // Fin du bonus d'expérience.
        }
        await jeu.fermer(tester);
      });
    }

    testWidgets('un niveau gagné pendant la lecture a son écran ensuite', (tester) async {
      final etat = await nouvellePartie(niveau: 7);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      monter(etat, 8);
      await passer(tester, 3);
      monter(etat, 9);
      await passer(tester, 1);
      expect(find.descendant(of: ecran, matching: find.text('8')), findsOneWidget);
      await fermerEcran(tester);
      await passer(tester, 1);
      expect(find.descendant(of: ecran, matching: find.text('9')), findsOneWidget);
      expect(find.text('+ ${GameFormat.money(LevelUps.primeFor(9), decimals: 0)}'), findsOneWidget);
      await fermerEcran(tester);
      expect(ecran, findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('une autre page ouverte : il attend le retour', (tester) async {
      final etat = await nouvellePartie(niveau: 7);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.tap(find.byType(StoryCard));
      await passer(tester, 1);
      monter(etat, 8);
      await passer(tester, 3);
      expect(ecran, findsNothing);
      await tester.pageBack();
      await passer(tester, 3);
      expect(ecran, findsOneWidget);
      await fermerEcran(tester);
      await jeu.fermer(tester);
    });

    for (final (taille, texte) in [(petit, 1.0), (petit, 2.0), (grand, 2.0)]) {
      testWidgets('cinq messages, $taille, texte x $texte : tout se lit', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final cle = GlobalKey();
        final etat = await nouvellePartie();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        monter(etat, 12);
        await passer(tester, 3);
        expect(find.text('2 à 12'), findsOneWidget);
        await passer(tester, 1);
        await capturer(tester, cle, 'etape3-2a12-${taille.width.toInt()}-x${texte.toInt()}');
        expect(tester.takeException(), isNull);
        expect(continuer.hitTestable(), findsOneWidget);
        await tester.scrollUntilVisible(find.text(LevelTexts.message(12)), 80,
            scrollable: find.descendant(of: ecran, matching: find.byType(Scrollable)).first);
        expect(find.text(LevelTexts.message(12)).hitTestable(), findsOneWidget);
        await fermerEcran(tester);
        await jeu.fermer(tester);
      });
    }
  });

  testWidgets('une nuit d\'absence : « Bon retour », puis un seul écran', (tester) async {
    final cle = GlobalKey();
    final etat = await usineDuSoir();
    etat.markLastActiveAt(DateTime.now().subtract(const Duration(hours: 9)));
    final fil = etat.conversation.length;
    final jeu = await ouvrirEcranPrincipal(tester, partie: etat, capture: cle);
    jeu.session.stopSession();
    await passer(tester, 1);
    final gagnes = etat.levelUps!;
    expect(gagnes.from, 7);
    expect(gagnes.to, greaterThan(9));
    expect(gagnes.prime,
        [for (var n = 7; n <= gagnes.to; n++) LevelUps.primeFor(n)].reduce((a, b) => a + b));

    expect(find.text('Bon retour !'), findsOneWidget);
    expect(ecran, findsNothing);
    await tester.tap(find.text('Reprendre'));
    await passer(tester, 3);
    Finder dans(String t) => find.descendant(of: ecran, matching: find.text(t));
    expect(dans('Niveaux'), findsOneWidget);
    expect(dans('7 à ${gagnes.to}'), findsOneWidget);
    expect(dans('+ ${GameFormat.money(gagnes.prime, decimals: 0)}'), findsOneWidget);
    expect(find.descendant(of: ecran, matching: find.byType(ChatBubble)), findsNWidgets(gagnes.messages.length));
    expect(dans(LevelTexts.message(7)), findsOneWidget);
    expect(dans(LevelTexts.message(gagnes.to)), findsOneWidget);
    await passer(tester, 1);
    await capturer(tester, cle, 'etape3-nuit-412');
    final ecrits = textes(etat).skip(fil).where((t) => t.startsWith('Niveau '));
    expect(ecrits, gagnes.messages.map(LevelTexts.message));

    await fermerEcran(tester);
    await passer(tester, 3);
    expect(ecran, findsNothing);
    expect(find.text('Bon retour !'), findsNothing);
    await jeu.fermer(tester);
  });

  group('Recharger ne redonne aucune prime', () {
    test('écran vu ou non, autant de fois qu\'on veut', () async {
      for (final vu in [true, false]) {
        var etat = await nouvellePartie();
        monterAuNiveau(etat, 9, vu: vu);
        final argent = etat.playerManager.money;
        final quantum = etat.quantum;
        for (var i = 0; i < 3; i++) {
          final suite = await recharger(etat.toSnapshot().toJson());
          etat.dispose();
          etat = suite;
          expect(etat.playerManager.money, argent);
          expect(etat.quantum, quantum);
          expect(etat.levelUps == null, vu);
        }
        if (!vu) {
          expect((etat.levelUps!.from, etat.levelUps!.to, etat.levelUps!.prime), (2, 9, argent));
        }
        expect(textes(etat).where((t) => t.startsWith('Niveau 9.')), hasLength(1));
        etat.dispose();
      }
    });

    test('une partie 3.0.0 ne reçoit rien pour ses niveaux passés', () async {
      final etat = await nouvellePartie(niveau: 20);
      etat.playerManager.updateMoney(12);
      final json = etat.toSnapshot().toJson();
      (json['core'] as Map).remove('levelUps');
      final reprise = await recharger(json);
      expect(reprise.playerManager.money, 12);
      expect(reprise.levelUps, isNull);
      etat.dispose();
      reprise.dispose();
    });

    test('la rubrique garde toutes ses clés, même vide ou abîmée', () async {
      expect(LevelUps.toJson(null).keys, LevelUps.toJson(const LevelUps(from: 2, to: 3, prime: 55)).keys);
      for (final abime in [null, 3, {'from': 'x'}, {'from': 5, 'to': 2}, LevelUps.toJson(null)]) {
        expect(LevelUps.fromJson(abime), isNull);
      }
    });

    test('ni une nouvelle version ni une nouvelle partie n\'héritent de l\'écran', () async {
      final etat = await nouvellePartie();
      monter(etat, 4);
      etat.restartStory();
      expect(etat.levelUps, isNull);
      monter(etat, 5);
      await etat.createNewEnterprise('Autre usine');
      expect(etat.levelUps, isNull);
      etat.dispose();
    });

    test('rien ne s\'enregistre au milieu d\'une absence', () async {
      final etat = await usineDuSoir();
      var demandes = 0;
      etat.addEventListener((e) {
        if (e.data['reason'] == 'game_state_saveOnImportantEvent') demandes++;
      });
      final maintenant = DateTime.now();
      final niveau = etat.levelSystem.level;
      etat.applyOfflineWithService(
          now: maintenant, lastActiveAt: maintenant.subtract(const Duration(hours: 1)));
      expect(etat.levelSystem.level, greaterThan(niveau));
      expect(demandes, lessThanOrEqualTo(1), reason: 'seulement la conversation, à la fin');
      etat.dispose();
    });
  });

  testWidgets('taper vite sur « Produire » ne ferme pas l\'écran', (tester) async {
    final etat = await nouvellePartie();
    final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
    final produire = tester.getCenter(find.text('Produire'));
    etat.levelSystem.addExperience(
        etat.levelSystem.calculateExperienceRequirement(1) / 1.2 / 1.1 - 1);
    expect(etat.levelSystem.level, 1);
    for (var i = 0; i < 100 && ecran.evaluate().isEmpty; i++) {
      await tester.tapAt(produire);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(etat.levelSystem.level, 2);
    for (var i = 0; i < 8; i++) {
      await tester.tapAt(produire);
      await tester.tap(continuer, warnIfMissed: false);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(ecran, findsOneWidget);
    }
    expect(tester.widget<FilledButton>(continuer).onPressed, isNull);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<FilledButton>(continuer).onPressed, isNotNull);
    await fermerEcran(tester);
    expect(ecran, findsNothing);
    await jeu.fermer(tester);
  });

  testWidgets('le message envoyé se retrouve dans la conversation', (tester) async {
    final cle = GlobalKey();
    final etat = await nouvellePartie(niveau: 7);
    final jeu = await ouvrirEcranPrincipal(tester, partie: etat, capture: cle);
    monter(etat, 8);
    await passer(tester, 3);
    expect(find.descendant(of: ecran, matching: find.text(LevelTexts.message(8))), findsOneWidget);
    await fermerEcran(tester);
    expect(affiche(tester), LevelTexts.message(8), reason: 'en haut des onglets');
    await tester.tap(find.byType(StoryCard));
    await passer(tester, 3);
    expect(
        find.descendant(
            of: find.byType(ConversationScreen), matching: find.text(LevelTexts.message(8))),
        findsOneWidget);
    expect(find.text('Niveau 8'), findsOneWidget);
    await capturer(tester, cle, 'etape3-conversation-412');
    await jeu.fermer(tester);
  });

  test('chaque niveau de 2 à 45 a son propre message', () {
    final messages = {for (var n = 2; n <= 45; n++) LevelTexts.message(n).split('. ').skip(1).join('. ')};
    expect(messages, hasLength(44));
    expect(messages, isNot(contains(LevelTexts.message(46).split('. ').skip(1).join('. '))));
    for (var n = 2; n <= 46; n++) {
      expect(LevelTexts.message(n), startsWith('Niveau $n. '));
      expect(LevelTexts.message(n).length, lessThanOrEqualTo(72), reason: LevelTexts.message(n));
    }
    // Aucune phrase déjà dite ailleurs.
    final ailleurs = {for (final m in storyMessages) ...[m.text, ?m.again, ?m.reply, ?m.replyAgain]};
    expect(messages.intersection(ailleurs), isEmpty);
  });
}
