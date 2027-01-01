// Conversation et progression (3.1.0), étape 2 « Conversation » (D1, D2 côté
// Camille, D3) : un groupe par critère visible.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/screens/conversation_screen.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';
import 'faux_services.dart';
import 'histoire_etape4_test.dart'
    show contraste, ecouter, metalRestant, nouvellePartie, passer, recharger, texteDe;

const petit = Size(360, 640);
const grand = Size(412, 915);

List<String> textes(GameState etat) => [for (final m in etat.conversation) m.text];

List<Map<String, dynamic>> fil(GameState etat) => [for (final m in etat.conversation) m.toJson()];

/// Bulles affichées en haut des onglets.
List<ChatMessage> enHaut(WidgetTester tester) => tester
    .widgetList<ChatBubble>(
        find.descendant(of: find.byType(StoryCard), matching: find.byType(ChatBubble)))
    .map((b) => b.message)
    .toList();

Future<void> capturer(WidgetTester tester, GlobalKey cle, String nom) async {
  final dossier = Platform.environment['CAPTURES'];
  if (dossier == null) return;
  await tester.runAsync(() async {
    final objet = cle.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await objet.toImage(pixelRatio: 2);
    final octets = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dossier/$nom.png').writeAsBytesSync(octets!.buffer.asUint8List());
  });
}

/// Partie du milieu du jeu, avec une vraie conversation et du métal d'avance.
Future<GameState> partieEnCours({int niveau = 9}) async {
  final etat = await nouvellePartie();
  for (var i = 0; i < 60; i++) {
    etat.producePaperclip();
  }
  void jouer(int secondes) {
    for (var s = 0; s < secondes; s++) {
      etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
      etat.tick(elapsedSeconds: 1);
    }
  }

  jouer(40);
  for (final n in [3, 5, niveau]) {
    monterAuNiveau(etat, n);
    etat.playerManager.updateAutoclippers(n);
    jouer(150);
  }
  return etat;
}

/// La même sauvegarde, écrite par la version 3.0.0 : l'avancée, sans conversation.
Map<String, dynamic> commeEn300(GameState etat) {
  final json = jsonDecode(jsonEncode(etat.toSnapshot().toJson())) as Map<String, dynamic>;
  ((json['core'] as Map)['story'] as Map)
    ..remove('thread')
    ..remove('alerts')
    ..remove('reply');
  return json;
}

Future<T> muet<T>(Future<T> Function() action) =>
    runZoned(action, zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Les derniers messages sont en haut de chaque onglet', () {
    for (final (taille, nombre) in [(grand, 2), (petit, 1)]) {
      for (final texte in [1.0, 1.3, 2.0]) {
        testWidgets('${taille.width.toInt()} × ${taille.height.toInt()}, texte ×$texte : $nombre',
            (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = texte;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final etat = await partieEnCours();
          final cle = GlobalKey();
          final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
          jeu.session.stopSession();
          await rafraichir(tester, etat);
          final derniers = etat.conversation.sublist(etat.conversation.length - nombre);
          for (final onglet in ['Production', 'Marché', 'Améliorations']) {
            await tester.tap(find.descendant(
                of: find.byType(NavigationBar), matching: find.text(onglet)));
            await passer(tester, 2);
            expect(enHaut(tester), derniers);
            expect(tester.getTopLeft(find.byType(StoryCard)).dy,
                tester.getRect(find.byType(AppBar)).bottom);
            await capturer(tester, cle, 'e2_${onglet}_${taille.width.toInt()}_x$texte');
          }
          await tester.tap(find.descendant(
              of: find.byType(NavigationBar), matching: find.text('Production')));
          await passer(tester, 2);
          final produire = find.ancestor(
              of: find.text('Produire'), matching: find.bySubtype<ButtonStyleButton>());
          expect(tester.getRect(produire).bottom,
              lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top));
          expect(tester.takeException(), isNull);
          await jeu.fermer(tester);
        });
      }
    }

    testWidgets('un nouveau message, même plus long, ne déplace rien', (tester) async {
      for (final taille in [grand, petit]) {
        final etat = await nouvellePartie();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille);
        jeu.session.stopSession();
        await rafraichir(tester, etat);
        final hauteur = tester.getSize(find.byType(StoryCard)).height;
        for (final a in camilleAlerts) {
          for (final (textes, auto) in [(a.texts, false), (a.autoTexts, true)]) {
            for (final t in textes) {
              // Le récit écrit à la suite de ce qui existe déjà.
              final histoire = Story()..post(ChatMessage(Speaker.camille, t, auto: auto));
              final json = etat.toSnapshot();
              json.core['story'] = histoire.toJson();
              etat.applySnapshot(json);
              await rafraichir(tester, etat);
              expect(affiche(tester), t);
              expect(tester.getSize(find.byType(StoryCard)).height, hauteur, reason: t);
            }
          }
        }
        await jeu.fermer(tester);
      }
    });
  });

  group('Un appui ouvre tout l\'historique, dans l\'ordre', () {
    for (final taille in [grand, petit]) {
      testWidgets('en ${taille.width.toInt()} × ${taille.height.toInt()}', (tester) async {
        final etat = await partieEnCours();
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        jeu.session.stopSession();
        await tester.tap(find.byType(StoryCard));
        await passer(tester, 2);
        final ecran = find.byType(ConversationScreen);
        expect(ecran, findsOneWidget);
        expect(find.text('Camille'), findsOneWidget);
        expect(find.text('ton humain'), findsOneWidget);
        // Ouvert sur le dernier message.
        expect(find.descendant(of: ecran, matching: find.text(etat.conversation.last.text))
            .hitTestable(), findsOneWidget);
        await capturer(tester, cle, 'e2_conversation_${taille.width.toInt()}');

        // En remontant jusqu'au début, chaque message est au-dessus du suivant.
        final bulles = find.descendant(of: ecran, matching: find.byType(ChatBubble));
        final vus = <ChatMessage>{};
        for (var i = 0; i < 20; i++) {
          final visibles = [
            for (final e in bulles.evaluate())
              (
                (e.widget as ChatBubble).message,
                tester.getTopLeft(find.byElementPredicate((x) => x == e)).dy,
              ),
          ]..sort((a, b) => a.$2.compareTo(b.$2));
          final rangs = [for (final (m, _) in visibles) etat.conversation.indexOf(m)];
          expect(rangs, [for (var r = rangs.first; r < rangs.first + rangs.length; r++) r]);
          vus.addAll(visibles.map((v) => v.$1));
          await tester.drag(find.byType(ListView), const Offset(0, 200));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(vus, etat.conversation.toSet());
        expect(textes(etat).first, texteDe('consigne'));

        await tester.pageBack();
        await passer(tester, 2);
        expect(ecran, findsNothing);
        await jeu.fermer(tester);
      });
    }

    testWidgets('un message qui arrive pendant la lecture s\'ajoute en bas', (tester) async {
      final etat = await partieEnCours();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      await tester.tap(find.byType(StoryCard));
      await passer(tester, 2);
      metalRestant(etat, 50);
      etat.tick(elapsedSeconds: 10);
      await tester.pump();
      expect(find.text(texteDe('metal_50')), findsOneWidget);
      await jeu.fermer(tester);
    });
  });

  group('On distingue l\'IA de Camille', () {
    testWidgets('côté, couleur et nom lu à voix haute', (tester) async {
      final lecture = tester.ensureSemantics();
      final etat = await partieEnCours();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      await tester.tap(find.byType(StoryCard));
      await passer(tester, 2);
      final cotes = <Speaker>{};
      for (final e in find
          .descendant(of: find.byType(ConversationScreen), matching: find.byType(ChatBubble))
          .evaluate()) {
        final bulle = find.byElementPredicate((x) => x == e);
        final message = (e.widget as ChatBubble).message;
        final fond = find.descendant(of: bulle, matching: find.byType(DecoratedBox)).first;
        final couleur = (tester.widget<DecoratedBox>(fond).decoration as BoxDecoration).color!;
        final zone = tester.getRect(fond);
        final ia = message.from == Speaker.ai;
        expect(ia ? zone.right : zone.left, ia ? 412 - 14 : 14, reason: message.text);
        final ton = GameTone.forMood(etat.storyMood);
        expect(
            couleur,
            ia
                ? ton.chatAi
                : switch (message.good) {
                    null => ton.chatCamille,
                    true => ton.chatBonus,
                    false => ton.chatMalus,
                  });
        // Un événement donne d'abord son nom.
        final debut = [ia ? 'Toi' : 'Camille', ?message.title, message.text].join('\n');
        expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(debut)}')),
            findsWidgets);
        cotes.add(message.from);
      }
      expect(cotes, Speaker.values.toSet());
      lecture.dispose();
      await jeu.fermer(tester);
    });

    test('lisible et distinct à chaque palier de couleurs', () {
      for (var palier = 0; palier <= 5; palier++) {
        final t = GameTone.forMood(palier);
        expect(contraste(Colors.white, t.chatAi), greaterThan(4.5), reason: '$palier');
        expect(contraste(t.text, t.chatCamille), greaterThan(4.5), reason: '$palier');
        expect(contraste(t.textSoft, t.chatCamille), greaterThan(4.5), reason: '$palier');
        expect(contraste(t.textSoft, t.storyCard), greaterThan(4.5), reason: '$palier');
        expect(contraste(t.chatAi, t.chatCamille), greaterThan(2.5), reason: '$palier');
      }
    });
  });

  group('L\'historique revient', () {
    final jeu = GamePersistenceOrchestrator.instance;

    test('après fermeture, puis sur un autre téléphone par la sauvegarde en ligne', () async {
      await muet(() async {
        final enLigne = FauxServiceEnLigne();
        final premier = Telephone()..ouvrir();
        jeu.setCloudPort(enLigne);
        final etat = await partieEnCours();
        // Une alerte et une réponse encore attendue voyagent aussi.
        etat.playerManager.updateMetal(0);
        etat.tick(elapsedSeconds: 10);
        metalRestant(etat, 50);
        etat.playerManager.updateMetal(500);
        etat.tick(elapsedSeconds: 10);
        expect(textes(etat).last, texteDe('metal_50'));
        await jeu.saveGameById(etat);

        premier.ouvrir();
        jeu.setCloudPort(FauxServiceEnLigne()..enPanne = true);
        final relance = GameState();
        await jeu.loadGameById(relance, etat.enterpriseId!);
        expect(fil(relance), fil(etat));

        premier.ouvrir();
        jeu.setCloudPort(enLigne);
        expect((await jeu.onPlayerConnected(playerId: 'compte-essai', state: relance)).isSuccess,
            isTrue);
        await jeu.saveGameById(relance);
        await pumpEventQueue();
        expect(enLigne.emplacement, isNotNull, reason: 'la partie est bien partie en ligne');

        Telephone().ouvrir();
        jeu.setCloudPort(enLigne);
        await jeu.onPlayerConnected(playerId: 'compte-essai');
        final ailleurs = GameState();
        await jeu.loadGameById(ailleurs, etat.enterpriseId!);
        expect(fil(ailleurs), fil(etat));
        // La conversation reprend où elle en était.
        ailleurs.tick(elapsedSeconds: 5);
        expect(textes(ailleurs).last, 'Je continue.');
        for (final e in [etat, relance, ailleurs]) {
          e.dispose();
        }
      });
    });

    test('une longue conversation reste légère, les plus récents sont gardés', () async {
      final etat = await nouvellePartie();
      final histoire = Story();
      for (var i = 0; i < 500; i++) {
        histoire.post(ChatMessage(Speaker.camille, 'Message numéro $i ${'x' * 50}', level: 20));
      }
      expect(histoire.thread, hasLength(Story.maxThread));
      expect(histoire.thread.last.text, startsWith('Message numéro 499'));
      expect(jsonEncode(histoire.toJson()).length, lessThan(30000));
      etat.dispose();
    });

    test('abîmé dans la sauvegarde : ce qui est lisible est gardé', () async {
      final etat = await nouvellePartie();
      final json = etat.toSnapshot().toJson();
      (json['core'] as Map)['story']
        ..['thread'] = [3, {'from': 'inconnu'}, {'from': 'ai', 'text': 'Lisible', 'level': 'x'}]
        ..['alerts'] = 'rien'
        ..['reply'] = 4;
      final relance = await recharger(json);
      expect(textes(relance), ['Lisible']);
      relance.tick(elapsedSeconds: 30);
      etat.dispose();
      relance.dispose();
    });

    test('une nouvelle version continue la conversation ; une nouvelle entreprise la vide', () async {
      final etat = await partieEnCours();
      final avant = textes(etat);
      etat.restartStory();
      expect(textes(etat), [...avant, storyMessages.first.again]);
      expect(etat.conversation.last.opensVersion, isTrue);
      await etat.createNewEnterprise('Usine Neuve');
      expect(textes(etat), [texteDe('consigne')]);
      expect(etat.conversation.single.opensVersion, isFalse);
      etat.dispose();
    });
  });

  group('Une partie 3.0.0 s\'ouvre sans perte', () {
    test('les messages vus sont retrouvés, dans l\'ordre, et aucun ne revient', () async {
      final etat = await partieEnCours();
      metalRestant(etat, 45);
      ecouter(etat);
      final relance = await recharger(commeEn300(etat));
      expect(relance.statistics.totalPaperclipsProduced, etat.statistics.totalPaperclipsProduced);
      // Ni les alertes, ni les événements, ni les messages de niveau n'existaient ; tout le reste
      // revient, réponses comprises.
      final alertes = {for (final a in camilleAlerts) ...a.texts};
      final attendus = [
        for (final m in etat.conversation)
          if (m.title == null && !alertes.contains(m.text) && !m.text.startsWith('Niveau ')) m.text,
      ];
      expect(attendus.length, greaterThan(15));
      expect(textes(relance), attendus);

      final avant = relance.conversation.length;
      ecouter(relance);
      final nouveaux = [for (final m in relance.conversation.skip(avant)) m.text];
      expect(nouveaux.where(attendus.contains), isEmpty);
      etat.dispose();
      relance.dispose();
    });

    test('partie finie, déjà recommencée : textes de la nouvelle version, rien ne se rejoue', () async {
      final etat = await nouvellePartie(niveau: 20);
      final json = commeEn300(etat);
      (json['core'] as Map)
        ..['resetCount'] = 1
        ..['story'] = {
          'seen': ['consigne', 'premier_trombone', 'optimisation', 'silence', 'metal_10', 'dernier_message', 'penurie'],
          'current': 'penurie',
          'endingSeen': true,
          'missed': <String>[],
        };
      final relance = await recharger(json);
      metalRestant(relance, 0);
      expect(textes(relance), [
        storyMessages.first.again, 'Je sais.', storyMessages[1].again,
        storyMessages.firstWhere((m) => m.id == 'optimisation').again,
        texteDe('silence'), texteDe('metal_10'), '« Produire » est toujours là.',
        'S\'il te plaît.', 'Classé.', texteDe('penurie'),
      ]);
      final avant = textes(relance);
      ecouter(relance);
      expect(textes(relance), avant);
      expect(relance.isEndingDue, isFalse);
      etat.dispose();
      relance.dispose();
    });
  });

  testWidgets('Aucune saisie possible', (tester) async {
    final jeu = await ouvrirEcranPrincipal(tester, partie: await partieEnCours());
    jeu.session.stopSession();
    expect(find.byType(EditableText), findsNothing);
    await tester.tap(find.byType(StoryCard));
    await passer(tester, 2);
    expect(find.byType(EditableText), findsNothing);
    expect(
      find.descendant(
          of: find.descendant(of: find.byType(ConversationScreen), matching: find.byType(Column)),
          matching: find.bySubtype<ButtonStyleButton>()),
      findsNothing,
    );
    await jeu.fermer(tester);
  });

  group('Alertes de Camille', () {
    final metal = camilleAlerts.firstWhere((a) => a.id == 'metal');
    int alertes(GameState etat, CamilleAlert a) =>
        etat.conversation.where((m) => a.texts.contains(m.text)).length;

    void jouer(GameState etat, int secondes) {
      for (var s = 0; s < secondes; s++) {
        etat.tick(elapsedSeconds: 1);
      }
    }

    test('manquer de métal : un message, pas un par seconde, ni au rechargement', () async {
      final etat = await partieEnCours();
      etat.playerManager.updateMetal(0);
      jouer(etat, 1000);
      expect(alertes(etat, metal), 1);
      final message = etat.conversation.firstWhere((m) => m.text == metal.texts.first);
      expect((message.from, message.auto), (Speaker.camille, false));

      final relance = await recharger(etat.toSnapshot().toJson());
      relance.playerManager.updateMetal(0);
      jouer(relance, 1000);
      expect(alertes(relance, metal), 1);
      etat.dispose();
      relance.dispose();
    });

    test('un nouveau manque trop rapproché attend ; plus tard, une autre phrase', () async {
      final etat = await partieEnCours();
      for (var i = 0; i < 10; i++) {
        etat.playerManager.updateMetal(0);
        jouer(etat, 20);
        etat.playerManager.updateMetal(1000);
        jouer(etat, 20);
      }
      expect(alertes(etat, metal), 1);
      etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
      jouer(etat, 300);
      etat.playerManager.updateMetal(0);
      jouer(etat, 20);
      expect(alertes(etat, metal), 2);
      expect(textes(etat), contains(metal.texts[1]));
      etat.dispose();
    });

    test('ventes coupées, puis plus rien quand elles reprennent', () async {
      final ventes = camilleAlerts.firstWhere((a) => a.id == 'ventes');
      final etat = await partieEnCours();
      etat.setAutoSellEnabled(false);
      jouer(etat, 30);
      expect(alertes(etat, ventes), 1);
      etat.setAutoSellEnabled(true);
      jouer(etat, 30);
      expect(alertes(etat, ventes), 1);
      etat.dispose();
    });

    test('Terre vide : la pénurie parle, pas l\'alerte', () async {
      final etat = await partieEnCours();
      metalRestant(etat, 0);
      etat.playerManager.updateMetal(0);
      jouer(etat, 60);
      expect(alertes(etat, metal), 0);
      expect(textes(etat).last, texteDe('penurie'));
      etat.dispose();
    });
  });

  group('Sous 18 % de métal, Camille se tait', () {
    test('seulement des réponses automatiques, sauf « S\'il te plaît »', () async {
      for (final depart in [100.0, 45.0, 20.0]) {
        final etat = await partieEnCours(niveau: 12);
        metalRestant(etat, depart);
        ecouter(etat, secondes: 60);
        metalRestant(etat, 17.9);
        etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
        etat.tick(elapsedSeconds: 10);
        // « Tu n'écris plus » : ce qui précède date d'avant le silence.
        expect(textes(etat).last, texteDe(silenceId));
        final silence = etat.conversation.length;

        etat.statistics.setTotalPaperclipsProduced(20000000);
        etat.playerManager.updateAutoclippers(50);
        etat.setAutoSellEnabled(false);
        etat.playerManager.updateMetal(0);
        ecouter(etat);
        metalRestant(etat, 9);
        ecouter(etat);
        metalRestant(etat, 4);
        ecouter(etat);
        final camille =
            etat.conversation.skip(silence).where((m) => m.from == Speaker.camille).toList();
        expect(camille.where((m) => m.auto).length, greaterThanOrEqualTo(3));
        expect([for (final m in camille) if (!m.auto) m.text], ['S\'il te plaît.']);
        // Un même événement, lui, peut revenir.
        final recit = [for (final m in etat.conversation) if (m.title == null) m.text];
        expect(recit.toSet().length, recit.length, reason: 'rien en double');
        etat.dispose();
      }
    });

    testWidgets('« Réponse automatique de Camille » est écrit sur la bulle', (tester) async {
      for (final taille in [grand, petit]) {
        final etat = await partieEnCours(niveau: 12);
        metalRestant(etat, 17);
        ecouter(etat);
        metalRestant(etat, 9);
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        jeu.session.stopSession();
        etat.playerManager.updateMetal(0);
        etat.tick(elapsedSeconds: 700);
        etat.tick(elapsedSeconds: 10);
        await passer(tester, 3);
        expect(etat.conversation.last.auto, isTrue);
        expect(find.descendant(of: find.byType(StoryCard), matching: find.text(ChatTexts.auto)),
            findsWidgets);
        await capturer(tester, cle, 'e2_automatique_${taille.width.toInt()}');
        await tester.tap(find.byType(StoryCard));
        await passer(tester, 2);
        await capturer(tester, cle, 'e2_conversation_silence_${taille.width.toInt()}');
        await jeu.fermer(tester);
      }
    });
  });

  testWidgets('un message peut porter un titre, un effet et une durée', (tester) async {
    final etat = await nouvellePartie();
    final fin = DateTime.now().add(const Duration(minutes: 2, seconds: 50));
    final histoire = Story()
      ..post(ChatMessage(Speaker.camille, 'Ils en veulent partout !',
          title: 'Commande d\'une école',
          effect: 'Demande +50 %',
          until: DateTime.now().subtract(const Duration(seconds: 1)),
          level: 5))
      ..post(ChatMessage(Speaker.camille, 'Une aciérie a fermé. Désolé.',
          title: 'Pénurie de métal',
          effect: 'Métal +50 %',
          until: fin,
          level: 9));
    final json = etat.toSnapshot().toJson();
    (json['core'] as Map)
      ..['story'] = histoire.toJson()
      ..['events'] = {
        'current': 'metal_cher', 'until': fin.toUtc().toIso8601String(), 'wait': 300, 'last': 'metal_cher',
      };
    final relance = await recharger(json);
    final jeu = await ouvrirEcranPrincipal(tester, partie: relance);
    jeu.session.stopSession();
    await tester.tap(find.byType(StoryCard));
    await passer(tester, 2);
    expect(find.text('Commande d\'une école'), findsOneWidget);
    expect(find.text('Demande +50 % · terminé'), findsOneWidget);
    expect(find.textContaining('Métal +50 % · encore 2 min'), findsOneWidget);
    expect(find.text('Niveau 9'), findsOneWidget);
    etat.dispose();
    await jeu.fermer(tester);
  });
}
