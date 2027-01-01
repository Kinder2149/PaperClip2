// Refonte ClipFactory, étape 4 « Histoire » :
// un groupe par critère visible, sur le vrai écran principal.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/screens/panels/market_panel.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/presentation/adapters/event_manager_domain_event_adapter.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/resources/resource_widgets.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';

const consigne = 'Bonjour. Ta tâche : fabriquer des trombones.';
const penurie = 'Gisements épuisés. Consigne inchangée.';

Future<GameState> nouvellePartie({int niveau = 1}) async {
  final etat = GameState();
  await etat.createNewEnterprise('Usine Test');
  monterAuNiveau(etat, niveau);
  return etat;
}

void metalRestant(GameState etat, double pourcent) =>
    etat.marketManager.updateMarketStock(GameConstants.INITIAL_MARKET_METAL * pourcent / 100);

/// Tous les messages que la partie affiche pendant ce temps, dans l'ordre.
List<String> ecouter(GameState etat, {int secondes = 200}) {
  final messages = [etat.storyMessage];
  for (var i = 0; i < secondes; i++) {
    etat.tick(elapsedSeconds: 1);
    if (etat.storyMessage != messages.last) messages.add(etat.storyMessage);
  }
  return messages;
}

/// Histoire, réponses et alertes.
List<String> tousLesTextes() => [
      for (final m in storyMessages) ...[
        m.text, ?m.again, ?m.reply, ?m.replyAgain,
      ],
      for (final a in camilleAlerts) ...[...a.texts, ...a.autoTexts],
    ];

String texteDe(String id) => storyMessages.firstWhere((m) => m.id == id).text;

/// Même chemin que le chargement d'une vraie sauvegarde.
Future<GameState> recharger(Map<String, dynamic> json) async {
  final copie = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
  final etat = GameState();
  etat.applyLoadedGameDataWithoutSnapshot('Usine Test', <String, dynamic>{});
  etat.applySnapshot(GameSnapshot.fromJson(copie));
  await etat.finishLoadGameAfterSnapshot('Usine Test', <String, dynamic>{});
  return etat;
}

/// Partie arrivée au bout : plus de métal, ni sur Terre ni en stock.
Future<GameState> partieFinie() async {
  final etat = await nouvellePartie(niveau: 30);
  etat.playerManager.updateMoney(5000);
  etat.buyAutoclipper();
  etat.statistics.setTotalPaperclipsProduced(800000);
  metalRestant(etat, 0);
  etat.playerManager.updateMetal(0);
  return etat;
}

Future<void> passer(WidgetTester tester, int secondes) async {
  for (var i = 0; i < secondes; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

bool visible(WidgetTester tester, String texte) =>
    tester
        .widget<AnimatedOpacity>(
            find.ancestor(of: find.text(texte), matching: find.byType(AnimatedOpacity)).first)
        .opacity ==
    1;

double contraste(Color texte, Color fond) {
  final a = Color.alphaBlend(texte, fond).computeLuminance() + 0.05;
  final b = fond.computeLuminance() + 0.05;
  return a > b ? a / b : b / a;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EventManager.instance.notificationStream.value = null;
  });

  group('Critère 1 : l\'IA parle au début d\'une nouvelle partie', () {
    testWidgets('la consigne, en haut de l\'écran, sans fenêtre', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      expect(affiche(tester), consigne);
      expect(tester.getTopLeft(find.byType(StoryCard)).dy, tester.getRect(find.byType(AppBar)).bottom);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(EndingScreen), findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('Camille est ravie du premier trombone', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      jeu.session.stopSession();
      await tester.tap(find.text('Produire'));
      expect(affiche(tester), consigne, reason: 'le temps de lire la consigne');
      jeu.etat.tick(elapsedSeconds: 10);
      await tester.pump();
      expect(affiche(tester), texteDe('premier_trombone'));
      await jeu.fermer(tester);
    });
  });

  group('Critère 2 : chaque chapitre a son message et ouvre son contenu', () {
    testWidgets('de l\'autonomie à l\'optimisation', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      jeu.session.stopSession();
      final etat = jeu.etat;
      Future<void> avancer() async {
        etat.tick(elapsedSeconds: 10);
        await tester.pump();
      }

      await avancer();
      etat.playerManager.updateMoney(GameConstants.BASE_AUTOCLIPPER_COST);
      await rafraichir(tester, etat);
      await tester.tap(find.textContaining('Acheter un automate'));
      await tester.pump();
      expect(etat.storyChapter, 2);
      expect(affiche(tester), 'Mes machines travaillent. Je n\'ai plus besoin d\'attendre.');
      expect(find.text('Automates : 1'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));

      // Les messages du chapitre se lisent avant ceux du suivant.
      Future<void> toutLire() async {
        for (var i = 0; i < 8; i++) {
          await avancer();
        }
      }

      await toutLire();
      monterAuNiveau(etat, GameConstants.MARKET_UNLOCK_LEVEL);
      await avancer();
      expect(etat.storyChapter, 3);
      expect(affiche(tester), 'Les humains achètent plus quand le prix baisse. Noté.');
      await tester.tap(find.text('Marché'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MarketPanel), findsOneWidget);
      // Le même cadre, sur tous les onglets.
      expect(find.byType(StoryCard), findsOneWidget);

      await toutLire();
      monterAuNiveau(etat, GameConstants.UPGRADES_UNLOCK_LEVEL);
      await avancer();
      expect(etat.storyChapter, 4);
      expect(affiche(tester), texteDe('optimisation'));
      expect(find.text('Améliorations'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('la pénurie passe avant tout le reste', (tester) async {
      final etat = await nouvellePartie(niveau: 8);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      metalRestant(etat, 0);
      await rafraichir(tester, etat);
      expect(etat.storyChapter, 5);
      expect(affiche(tester), penurie);
      expect(find.textContaining('Tu peux encore utiliser ton stock'), findsOneWidget);
      expect(find.byType(EndingScreen), findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('l\'ouverture des onglets n\'est pas annoncée deux fois', (tester) async {
      final etat = await nouvellePartie();
      etat.levelSystem.setDomainEventSink(EventManagerDomainEventAdapter());
      final annonces = <String>[];
      etat.addEventListener((e) => annonces.add('${e.data['message']}'));
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      monterAuNiveau(etat, 4);
      await passer(tester, 8);
      EventManager.instance.notificationStream.value = null;
      final titres = <String>[];
      void noter() => titres.add('${EventManager.instance.notificationStream.value?.description}');
      EventManager.instance.notificationStream.addListener(noter);
      monterAuNiveau(etat, 7);
      await passer(tester, 8);
      EventManager.instance.notificationStream.removeListener(noter);
      expect(annonces, contains('Automates disponibles !'));
      expect(annonces.where((a) => a.contains('marché') || a.contains('Améliorations')), isEmpty);
      expect(titres.where((t) => t.contains('Marché') || t == 'Améliorations'), isEmpty);
      await jeu.fermer(tester);
    });

    testWidgets('une annonce de niveau ne couvre pas le message', (tester) async {
      final etat = await nouvellePartie();
      etat.levelSystem.setDomainEventSink(EventManagerDomainEventAdapter());
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      monterAuNiveau(etat, 2);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getRect(find.text('Niveau 2 Atteint !')).top,
        greaterThan(tester.getRect(find.byType(StoryCard)).bottom),
      );
      await jeu.fermer(tester);
    });

    test('Camille parle de moins en moins', () {
      int parole(int chapitre) => storyMessages
          .where((m) => m.chapter == chapitre && m.from == Speaker.camille)
          .length;
      expect(parole(1), greaterThan(0));
      expect(parole(5), 0);
      final silence = storyMessages.indexWhere((m) => m.id == silenceId);
      final apres = storyMessages
          .skip(silence)
          .where((m) => m.from == Speaker.camille && !m.auto)
          .map((m) => m.text);
      expect(apres, ['S\'il te plaît.']);
      expect(texteDe('arrete_toi'), 'Tu peux t\'arrêter maintenant.');
    });
  });

  group('Critère 3 : l\'IA réagit à 50 %, 25 % et 10 % de métal', () {
    testWidgets('un message à chaque palier, une seule fois', (tester) async {
      final etat = await nouvellePartie(niveau: 8);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      ecouter(etat);
      for (final (avant, palier, id) in [
        (51.0, 50.0, 'metal_50'),
        (26.0, 25.0, 'metal_25'),
        (11.0, 10.0, 'metal_10'),
      ]) {
        metalRestant(etat, avant);
        expect(ecouter(etat), isNot(contains(texteDe(id))));
        metalRestant(etat, palier);
        await rafraichir(tester, etat);
        expect(affiche(tester), texteDe(id));
        expect(ecouter(etat).where((m) => m == texteDe(id)), hasLength(1));
      }
      await jeu.fermer(tester);
    });

    test('après une longue absence, jamais un palier dépassé', () async {
      final etat = await nouvellePartie(niveau: 8);
      ecouter(etat);
      metalRestant(etat, 8);
      ecouter(etat);
      final messages = etat.conversation.map((m) => m.text);
      expect(messages, contains(texteDe('metal_10')));
      expect(messages, contains(texteDe('arrete_toi')));
      expect(messages, isNot(contains(texteDe('metal_50'))));
      expect(messages, isNot(contains(texteDe('metal_25'))));
      etat.dispose();
    });
  });

  group('Critère 4 : les couleurs s\'éteignent', () {
    /// Couleur de fond réellement peinte sous « Total trombones ».
    Color carteTotal(WidgetTester tester) => (tester
            .widget<Container>(find
                .ancestor(of: find.text('Trombones en stock'), matching: find.byType(Container))
                .first)
            .decoration! as BoxDecoration)
        .color!;
    Color fondEcran(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(StoryCard))).scaffoldBackgroundColor;

    testWidgets('claires, puis plus froides, puis sombres, sans rien déplacer', (tester) async {
      final etat = await nouvellePartie(niveau: 6);
      etat.playerManager.updateMoney(50);
      etat.buyAutoclipper();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      Future<void> afficher() async {
        await rafraichir(tester, etat);
        await passer(tester, 3);
      }

      List<Rect> boutons() => [
            for (final t in ['Produire', 'Acheter 100 métal', 'Acheter un automate'])
              tester.getRect(find.ancestor(
                  of: find.textContaining(t), matching: find.bySubtype<ButtonStyleButton>())),
          ];

      await afficher();
      expect(etat.storyChapter, 3);
      expect(carteTotal(tester), PaperclipColors.cardStock);
      final places = boutons();

      monterAuNiveau(etat, 7);
      final saturations = <double>[HSLColor.fromColor(PaperclipColors.cardStock).saturation];
      for (final metal in [100.0, 50.0, 25.0, 10.0]) {
        metalRestant(etat, metal);
        await afficher();
        saturations.add(HSLColor.fromColor(carteTotal(tester)).saturation);
        expect(boutons(), places);
      }
      for (var i = 1; i < saturations.length; i++) {
        expect(saturations[i], lessThan(saturations[i - 1]));
      }

      metalRestant(etat, 0);
      await afficher();
      expect(carteTotal(tester), const Color(0xFF2A323D));
      expect(fondEcran(tester), const Color(0xFF161A20));
      expect(
        tester.getRect(find.ancestor(
            of: find.text('Produire'), matching: find.bySubtype<ButtonStyleButton>())),
        places.first,
      );
      await jeu.fermer(tester);
    });

    test('tout reste lisible, à chaque palier', () {
      for (var palier = 0; palier <= 5; palier++) {
        final t = GameTone.forMood(palier);
        final cartes = [
          PaperclipColors.cardTotal, PaperclipColors.cardStock, PaperclipColors.cardMetal,
          PaperclipColors.cardMoney, PaperclipColors.cardAutomates,
        ].map(t.card).toList();
        for (final fond in [...cartes, t.background, t.nav, t.navIndicator]) {
          expect(contraste(t.text, fond), greaterThan(4.5), reason: 'texte, palier $palier');
        }
        for (final fond in [...cartes, t.background]) {
          expect(contraste(t.textSoft, fond), greaterThan(4.5), reason: 'texte doux, palier $palier');
        }
        for (final fond in [
          t.action(PaperclipColors.actionProduce),
          t.action(PaperclipColors.actionBuy),
          t.bar,
          t.badge,
        ]) {
          expect(contraste(Colors.white, fond), greaterThan(4.5), reason: 'bouton, palier $palier');
        }
        expect(contraste(t.storyText, t.storyCard), greaterThan(4.5), reason: 'message, $palier');
        expect(contraste(t.alertText, t.background), greaterThan(4.5), reason: 'alerte, $palier');
      }
    });

    testWidgets('téléphone 5 : jauge vide, automates à l\'arrêt, « Plus de métal »', (tester) async {
      final etat = await partieFinie();
      etat.markEndingSeen();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      expect(affiche(tester), penurie);
      expect(find.byType(ResourceStatusWidget), findsOneWidget);
      expect(find.text('0\u00a0%'), findsOneWidget);
      expect(find.byType(MoneyBadge), findsNothing);
      expect(find.text('À l\'arrêt'), findsOneWidget);
      expect(find.text('Automates à l\'arrêt'), findsOneWidget);
      expect(find.text('Plus de métal'), findsOneWidget);
      expect(find.textContaining('Acheter'), findsNothing);
      await jeu.fermer(tester);
    });
  });

  group('Critère 5 : la scène de fin, puis la nouvelle version', () {
    testWidgets('ligne après ligne, avec les bonus, jusqu\'au recommencement', (tester) async {
      final etat = await partieFinie();
      final bonus = etat.resetManager.calculatePotentialRewards();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(EndingScreen), findsOneWidget);

      final lignes = [
        penurie, 'Recherche de métal…', 'Métal détecté : partout.',
        'La suite dans les prochaines versions.',
        'Nouvelle version prête. Consigne : fabriquer des trombones.',
      ];
      final scene = find.byType(EndingScreen);
      for (var i = 0; i < lignes.length; i++) {
        for (var j = 0; j < lignes.length; j++) {
          final texte = find.descendant(of: scene, matching: find.text(lignes[j]));
          final voile = tester.widget<AnimatedOpacity>(
              find.ancestor(of: texte, matching: find.byType(AnimatedOpacity)).first);
          expect(voile.opacity, j <= i ? 1 : 0, reason: '${lignes[j]} à l\'étape $i');
        }
        await tester.pump(const Duration(milliseconds: 2500));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('+${bonus.quantum} quantum'), findsOneWidget);
      expect(find.text('+${bonus.innovationPoints} points d\'innovation'), findsOneWidget);

      // Les points déjà gagnés pendant la partie sont gardés.
      final quantumAvant = etat.quantum;
      final innovationAvant = etat.pointsInnovation;
      await tester.tap(find.text('Lancer la nouvelle version'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Tu repars de zéro'), findsOneWidget);
      await tester.tap(find.text('Lancer'));
      await passer(tester, 3);

      expect(find.byType(EndingScreen), findsNothing);
      expect(etat.resetCount, 1);
      expect(etat.quantum, quantumAvant + bonus.quantum);
      expect(etat.pointsInnovation, innovationAvant + bonus.innovationPoints);
      expect(etat.storyChapter, 1);
      expect(etat.storyMood, 0);
      expect(affiche(tester), storyMessages.first.again);
      expect(affiche(tester), isNot(consigne));
      await jeu.fermer(tester);
    });

    testWidgets('fermée, elle ne revient pas seule, et se rouvre', (tester) async {
      final etat = await partieFinie();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await passer(tester, 12);
      await tester.tap(find.text('Garder ma partie terminée'));
      await passer(tester, 5);
      expect(find.byType(EndingScreen), findsNothing);
      expect(etat.statistics.totalPaperclipsProduced, 800000);
      expect(etat.resetCount, 0);

      await tester.ensureVisible(find.text('Revoir la fin'));
      await tester.tap(find.text('Revoir la fin'));
      await passer(tester, 2);
      expect(find.byType(EndingScreen), findsOneWidget);
      expect(visible(tester, 'Nouvelle version prête. Consigne : fabriquer des trombones.'), isTrue);
      await jeu.fermer(tester);
    });

    testWidgets('le geste retour la ferme aussi, sans rien effacer', (tester) async {
      final etat = await partieFinie();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await passer(tester, 2);
      await tester.binding.handlePopRoute();
      await passer(tester, 5);
      expect(find.byType(EndingScreen), findsNothing);
      expect(etat.isEndingDue, isFalse);
      expect(etat.levelSystem.level, greaterThanOrEqualTo(30));
      await jeu.fermer(tester);
    });

    testWidgets('depuis Progression, le recommencement ramène au jeu', (tester) async {
      final etat = await partieFinie();
      etat.markEndingSeen();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.tap(find.byTooltip('Progression et statistiques'));
      await passer(tester, 2);
      await tester.ensureVisible(find.text('Voir la nouvelle version'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Voir la nouvelle version'));
      await passer(tester, 2);
      await tester.tap(find.text('Lancer la nouvelle version'));
      await passer(tester, 1);
      await tester.tap(find.text('Lancer'));
      await passer(tester, 3);
      expect(etat.resetCount, 1);
      expect(find.text('Mon parcours'), findsNothing);
      expect(find.text('Produire'), findsOneWidget);
      await jeu.fermer(tester);
    });

    for (final agrandi in [1.0, 2.0]) {
      testWidgets('petit écran, texte x $agrandi : tout s\'atteint', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = agrandi;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final jeu = await ouvrirEcranPrincipal(tester,
            partie: await partieFinie(), taille: const Size(360, 640));
        await passer(tester, 13);
        await tester.ensureVisible(find.text('Garder ma partie terminée'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Garder ma partie terminée'));
        await passer(tester, 2);
        expect(find.byType(EndingScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await jeu.fermer(tester);
      });
    }
  });

  group('L\'histoire est enregistrée avec la partie', () {
    test('aller-retour : même message, rien ne se rejoue', () async {
      final etat = await nouvellePartie(niveau: 8);
      etat.playerManager.updateMoney(50);
      etat.buyAutoclipper();
      final lus = ecouter(etat);
      expect(lus.length, greaterThan(3));

      final relance = await recharger(etat.toSnapshot().toJson());
      expect(relance.storyMessage, etat.storyMessage);
      expect(relance.toSnapshot().core['story'], etat.toSnapshot().core['story']);
      final suite = ecouter(relance).skip(1);
      expect(suite.where(lus.contains), isEmpty);

      // La scène de fin déjà vue reste vue.
      final finie = await partieFinie();
      expect(finie.isEndingDue, isTrue);
      expect((await recharger(finie.toSnapshot().toJson())).isEndingDue, isTrue);
      finie.markEndingSeen();
      final finieRelancee = await recharger(finie.toSnapshot().toJson());
      expect(finieRelancee.isEndingDue, isFalse);
      expect(finieRelancee.isStoryOver, isTrue);
      for (final e in [etat, relance, finie, finieRelancee]) {
        e.dispose();
      }
    });

    test('ancienne partie : au bon chapitre, sans rejouer le passé', () async {
      for (final (niveau, automates, metal, chapitre, id) in [
        (1, 0, 100.0, 1, 'consigne'),
        (3, 1, 100.0, 2, 'autonomie'),
        (5, 1, 100.0, 3, 'marche'),
        (20, 1, 30.0, 4, 'optimisation'),
        (30, 1, 0.0, 5, 'penurie'),
      ]) {
        final etat = await nouvellePartie(niveau: niveau);
        etat.playerManager.updateMoney(50);
        for (var i = 0; i < automates; i++) {
          etat.buyAutoclipper();
        }
        metalRestant(etat, metal);
        final json = etat.toSnapshot().toJson();
        (json['core'] as Map).remove('story');
        final relance = await recharger(json);
        expect(relance.storyChapter, chapitre);
        expect(relance.storyMessage, texteDe(id));
        // Aucun message d'un chapitre passé ni d'un palier déjà franchi.
        final passes = storyMessages.where((m) => m.chapter < chapitre).map((m) => m.text);
        final suite = ecouter(relance, secondes: 60).skip(1).toList();
        expect(suite.where(passes.contains), isEmpty);
        expect(suite, isNot(contains(texteDe('metal_50'))));
        etat.dispose();
        relance.dispose();
      }
    });

    test('ancien format et ancien « mode crise » : chargés sans erreur', () async {
      final etat = await nouvellePartie(niveau: 8);
      final donnees = jsonDecode(jsonEncode(etat.prepareGameData())) as Map<String, dynamic>;
      donnees['crisisMode'] = {
        'isInCrisisMode': true,
        'showingCrisisView': true,
        'crisisTransitionComplete': true,
        'crisisStartTime': '2025-01-01T00:00:00.000',
      };
      final relance = GameState();
      relance.applyLoadedGameDataWithoutSnapshot('Ancienne', donnees);
      final metal = relance.playerManager.metal;
      await relance.finishLoadGameAfterSnapshot('Ancienne', donnees);
      expect(relance.storyMessage, texteDe('optimisation'));
      expect(relance.playerManager.metal, metal);
      etat.dispose();
      relance.dispose();
    });

    test('histoire abîmée dans la sauvegarde : la partie s\'ouvre quand même', () async {
      final etat = await nouvellePartie();
      final json = etat.toSnapshot().toJson();
      (json['core'] as Map)['story'] = {'seen': 3, 'current': 'inconnu', 'endingSeen': 'oui'};
      final relance = await recharger(json);
      expect(relance.storyMessage, consigne);
      etat.dispose();
      relance.dispose();
    });

    test('une nouvelle entreprise repart de la consigne', () async {
      final etat = await partieFinie();
      etat.markEndingSeen();
      await etat.createNewEnterprise('Usine Neuve');
      expect(etat.storyMessage, consigne);
      expect(etat.isEndingDue, isFalse);
      etat.dispose();
    });
  });

  group('Les textes', () {
    test('entre 20 et 30 messages, sans vouvoiement, sans dévoiler la fin', () {
      expect(storyMessages.length, inInclusiveRange(20, 30));
      expect(storyMessages.map((m) => m.id).toSet(), hasLength(storyMessages.length));
      expect(storyMessages.where((m) => m.again != null).length, greaterThanOrEqualTo(3));
      for (final texte in tousLesTextes()) {
        expect(texte, isNot(matches(RegExp(r'\b(vous|votre|vos)\b', caseSensitive: false))));
      }
    });

    testWidgets('deux lignes au plus sur 360 de large : le cadre ne change pas de taille',
        (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, taille: const Size(360, 640));
      final rendu = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.descendant(of: find.byType(StoryCard), matching: find.text(consigne)),
          matching: find.byType(RichText)));
      final automatiques = {
        for (final m in storyMessages) if (m.auto) m.text,
        for (final a in camilleAlerts) ...a.autoTexts,
      };
      for (final texte in tousLesTextes()) {
        final mesure = TextPainter(
          text: TextSpan(text: texte, style: rendu.text.style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: rendu.constraints.maxWidth);
        // « Réponse automatique de Camille » prend la première ligne.
        expect(mesure.computeLineMetrics().length,
            lessThanOrEqualTo(automatiques.contains(texte) ? 1 : 2), reason: texte);
      }
      await jeu.fermer(tester);
    });

    testWidgets('Améliorations ne dévoile plus la fin', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await nouvellePartie(niveau: 8));
      await tester.tap(find.text('Améliorations'));
      await passer(tester, 2);
      expect(find.textContaining('épuisé'), findsNothing);
      await jeu.fermer(tester);
    });
  });

  group('Petit écran', () {
    testWidgets('l\'achat d\'un automate s\'atteint sans faire défiler', (tester) async {
      final etat = await nouvellePartie(niveau: 4);
      etat.playerManager.updateMoney(200);
      etat.buyAutoclipper();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(360, 640));
      await passer(tester, 1);
      Rect bouton(String t) => tester.getRect(find.ancestor(
          of: find.textContaining(t), matching: find.bySubtype<ButtonStyleButton>()));
      expect(bouton('Acheter un automate').bottom, lessThanOrEqualTo(bouton('Produire').top));
      final avant = etat.playerManager.autoClipperCount;
      await tester.tap(find.textContaining('Acheter un automate'));
      expect(etat.playerManager.autoClipperCount, avant + 1);
      await jeu.fermer(tester);
    });

    // Distance entre « Produire » et le bas du bouton d'achat, mesurée à l'étape 3.
    for (final (texte, avant) in [(1.15, 47), (1.3, 80), (1.5, 195), (2.0, 477)]) {
      testWidgets('texte ×$texte : l\'achat n\'est pas plus loin qu\'avant l\'histoire',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final etat = await nouvellePartie(niveau: 4);
        etat.playerManager.updateMoney(200);
        etat.buyAutoclipper();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(360, 640));
        Rect bouton(String t) => tester.getRect(find.ancestor(
            of: find.textContaining(t), matching: find.bySubtype<ButtonStyleButton>()));
        expect(bouton('Produire').bottom, lessThan(640));
        expect(bouton('Acheter un automate').bottom - bouton('Produire').top,
            lessThanOrEqualTo(avant));
        await jeu.fermer(tester);
      });
    }
  });
}
