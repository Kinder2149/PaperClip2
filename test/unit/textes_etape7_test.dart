// Conversation et progression (3.1.0), étape 7 « Rythme et textes » :
// petit écran, textes, et une partie complète à l'écran.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/screens/level_up_screen.dart';
import 'package:paperclip2/services/offline_progress_service.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/bonus_card.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/dialogs/offline_progress_dialog.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_etape2_test.dart' show capturer, partieEnCours;
import 'ecran_principal.dart';
import 'histoire_etape4_test.dart' show contraste, passer;
import 'simulateur.dart';

const petit = Size(360, 640);

/// Aucun texte n'est tronqué ni ne sort de l'écran par le côté.
void rienDeCoupe(WidgetTester tester, String ou) {
  final largeur = tester.view.physicalSize.width;
  for (final element in find.byType(RichText).evaluate()) {
    final texte = element.renderObject! as RenderParagraph;
    final mots = texte.text.toPlainText();
    final cadre = MatrixUtils.transformRect(
        texte.getTransformTo(null), Offset.zero & texte.size);
    expect(texte.didExceedMaxLines, isFalse, reason: '$ou : « $mots » tronqué');
    expect(cadre.left, greaterThanOrEqualTo(-0.5), reason: '$ou : « $mots »');
    expect(cadre.right, lessThanOrEqualTo(largeur + 0.5), reason: '$ou : « $mots »');
  }
  expect(tester.takeException(), isNull, reason: ou);
}

void texteAgrandi(WidgetTester tester, double texte) {
  tester.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> onglet(WidgetTester tester, String nom) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(nom)));
  await passer(tester, 3);
}

Finder bouton(String texte) => find.ancestor(
    of: find.textContaining(texte), matching: find.bySubtype<ButtonStyleButton>());

/// La flèche « il y a une suite » est montrée.
bool suite(WidgetTester tester) => tester
    .widgetList<AnimatedOpacity>(find.descendant(
        of: find.byType(ScrollHint), matching: find.byType(AnimatedOpacity)))
    .any((o) => o.opacity == 1);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Rien de coupé, tout à portée', () {
    for (final (taille, texte) in [(petit, 1.0), (petit, 1.5), (const Size(412, 915), 1.0)]) {
      final nom = '${taille.width.toInt()}_x$texte';
      testWidgets('écrans $nom', (tester) async {
        texteAgrandi(tester, texte);
        final cle = GlobalKey();
        Future<void> photo(String quoi) async {
          rienDeCoupe(tester, quoi);
          await capturer(tester, cle, 'e7_${quoi}_$nom');
        }

        final etat = await partieEnCours(niveau: 13);
        etat.playerManager.updateMetal(2000);
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
        jeu.session.stopSession();
        await rafraichir(tester, etat);
        // Après le dernier tour de jeu : un événement pourrait donner de l'argent.
        etat.playerManager.updateMoney(4);
        etat.setMetalLotChoice(100);
        await passer(tester, 3);

        // Sans défiler : le métal s'achète, et on sait qu'il y a une suite.
        final produire = tester.getRect(bouton('Produire'));
        final achat = tester.getRect(bouton('Acheter 100 métal'));
        expect(achat.bottom, lessThanOrEqualTo(produire.top));
        expect(achat.height, greaterThanOrEqualTo(44));
        expect(find.textContaining('Il manque'), findsOneWidget);
        expect(find.textContaining('toucher pour tout lire'), findsOneWidget);
        expect(find.byIcon(Icons.inventory_2), findsOneWidget);
        // Une flèche quand, et seulement quand, il y a une suite.
        final reste = tester
            .state<ScrollableState>(find.descendant(
                of: find.byType(ScrollHint), matching: find.byType(Scrollable)).first)
            .position
            .extentAfter;
        expect(suite(tester), reste > 12);
        if (taille == petit) expect(suite(tester), isTrue);
        await photo('1production');
        await ouvrirMenu(tester, ProductionBonusCard.title);
        await photo('2bonus');
        await onglet(tester, 'Marché');
        await photo('3marche');
        await onglet(tester, 'Améliorations');
        await ouvrirMenu(tester, 'Marché');
        await photo('4ameliorations');
        await onglet(tester, 'Labo');
        await photo('5labo');
        await onglet(tester, 'Production');
        monterAuNiveau(etat, etat.levelSystem.level + 1, vu: false);
        await rafraichir(tester, etat);
        await passer(tester, 3);
        await photo('6niveau');
        await tester.tap(find.text('Continuer'));
        await passer(tester, 2);
        await tester.tap(find.byType(StoryCard));
        await passer(tester, 2);
        await photo('7conversation');
        await jeu.fermer(tester);
      });

      testWidgets('« Bon retour » $nom', (tester) async {
        texteAgrandi(tester, texte);
        final cle = GlobalKey();
        final jeu = await ouvrirEcranPrincipal(tester, taille: taille, capture: cle);
        OfflineProgressDialog.show(
          tester.element(find.byType(StoryCard)),
          OfflineProgressResult(
            lastActiveAt: DateTime(2027),
            lastOfflineAppliedAt: DateTime(2027),
            offlineSpecVersion: 'v2',
            didSimulate: true,
            absenceDuration: const Duration(hours: 14, minutes: 5),
            paperclipsProduced: 123456789,
            moneyEarned: 98765432.10,
            wasCapped: true,
          ),
        );
        await passer(tester, 2);
        rienDeCoupe(tester, 'Bon retour');
        await capturer(tester, cle, 'e7_8retour_$nom');
        await tester.ensureVisible(find.text('Reprendre'));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Reprendre'));
        await passer(tester, 2);
        expect(find.text('Bon retour !'), findsNothing);
        await jeu.fermer(tester);
      });
    }

    testWidgets('écran de niveau trop long : une flèche, jusqu\'au bout', (tester) async {
      texteAgrandi(tester, 1.5);
      final jeu = await ouvrirEcranPrincipal(tester, taille: petit);
      monterAuNiveau(jeu.etat, 12, vu: false);
      await rafraichir(tester, jeu.etat);
      await passer(tester, 3);
      expect(find.byType(LevelUpScreen), findsOneWidget);
      expect(suite(tester), isTrue);
      await tester.ensureVisible(find.text(LevelTexts.message(12)));
      await tester.drag(
          find.descendant(of: find.byType(LevelUpScreen), matching: find.byType(Scrollable)),
          const Offset(0, -3000));
      await passer(tester, 2);
      expect(suite(tester), isFalse);
      await tester.tap(find.text('Continuer'));
      await passer(tester, 2);
      await jeu.fermer(tester);
    });

    test('un bouton éteint se lit : « Il manque … »', () {
      for (var humeur = 0; humeur <= 5; humeur++) {
        final ton = GameTone.forMood(humeur);
        for (final carte in [PaperclipColors.cardMetal, PaperclipColors.cardAutomates]) {
          final fond = Color.alphaBlend(ton.disabledFill, ton.card(carte));
          expect(contraste(Color.alphaBlend(ton.disabledText, fond), fond),
              greaterThanOrEqualTo(4.5), reason: 'humeur $humeur');
        }
      }
    });
  });

  group('La vente annoncée est celle qui arrive', () {
    for (final prix in [0.10, 0.25, 0.35, 0.42, 0.50]) {
      test('à $prix €, sur vingt minutes', () async {
        final etat = GameState(random: Random(3));
        await etat.createNewEnterprise('Usine Test');
        monterAuNiveau(etat, 20);
        etat.setSellPrice(prix);
        var annonce = 0.0;
        final avant = etat.marketManager.totalSalesCount;
        for (var minute = 0; minute < 20; minute++) {
          etat.playerManager.updatePaperclips(1e9);
          annonce += etat.marketManager.expectedDemandPerSecond(prix) * 60;
          for (var s = 0; s < 60; s++) {
            etat.marketManager.processSales(
              playerPaperclips: 1e9,
              sellPrice: prix,
              updatePaperclips: (_) {},
              updateMoney: (_) {},
            );
          }
        }
        final ventes = etat.marketManager.totalSalesCount - avant;
        expect(annonce, closeTo(ventes, ventes * 0.03));
        etat.dispose();
      });
    }
  });

  group('Textes', () {
    final textes = [
      for (final m in storyMessages) ...[m.text, ?m.again, ?m.reply, ?m.replyAgain],
      for (final a in camilleAlerts) ...[...a.texts, ...a.autoTexts],
      for (final e in camilleEvents) ...[e.title, ...e.texts, e.autoText, e.effect],
      for (var n = 2; n <= 46; n++) LevelTexts.message(n),
    ];

    test('jamais de « vous », ni à Camille, ni au joueur', () {
      final vous = RegExp(r'\b(vous|votre|vos|veuillez)\b', caseSensitive: false);
      expect(textes.where(vous.hasMatch), isEmpty);
      // Tout ce que les écrans affichent, sans les commentaires.
      for (final dossier in ['lib/screens', 'lib/widgets', 'lib/dialogs', 'lib/constants']) {
        for (final f in Directory(dossier).listSync(recursive: true).whereType<File>()) {
          for (final ligne in f.readAsLinesSync().where((l) => !l.trim().startsWith('//'))) {
            expect(vous.hasMatch(ligne), isFalse, reason: '${f.path} : $ligne');
          }
        }
      }
    });

    test('deux lignes au plus', () {
      for (final t in textes) {
        expect(t.length, lessThanOrEqualTo(72), reason: t);
      }
    });

    test('la fin ne se devine pas avant la scène de fin', () {
      final fin = EndingTexts.lines.last;
      expect(textes, isNot(contains(fin)));
      for (final t in textes) {
        for (final mot in ['partout', 'détecté', 'ne paraissent plus', 'moins de bruit']) {
          expect(t.toLowerCase(), isNot(contains(mot)), reason: t);
        }
      }
    });

    test('un concurrent peut casser ses prix à tout niveau : aucun message ne les dit fermés', () {
      for (var n = 2; n <= 45; n++) {
        final t = LevelTexts.message(n);
        if (t.toLowerCase().contains('concurrent')) expect(t, isNot(contains('fermé')));
      }
    });
  });

  group('Une partie complète, de la création à la nouvelle version', () {
    late Simulateur jeu;
    late Resultat partie;
    final passages = <(DateTime, String)>[];

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      jeu = Simulateur(Joueur.reference);
      void garder(Simulateur s) {
        passages.add((s.horloge.heure, jsonEncode(s.etat.toSnapshot().toJson())));
        niveauxVus(s.etat);
      }

      partie = jeu.jouer(aChaquePassage: garder);
      // Le métal s'épuise pendant une absence : la fin attend le retour.
      garder(jeu);
      await jeu.recommencer();
      garder(jeu);
    });

    test('niveaux, Labo, événements et fin sont tous passés', () {
      final avant = GameState(clock: jeu.horloge)
        ..applySnapshot(GameSnapshot.fromJson(
            jsonDecode(passages[passages.length - 2].$2) as Map<String, dynamic>));
      expect(avant.isStoryOver, isTrue);
      expect(partie.niveau, greaterThanOrEqualTo(40));
      for (final etape in ['premier automate', 'Marché', 'Améliorations', 'Labo', 'pénurie']) {
        expect(partie.etapes, contains(etape));
      }
      final fil = avant.conversation;
      expect(fil.where((m) => m.title != null).length, greaterThan(5), reason: 'événements');
      expect(fil.where((m) => m.text.startsWith('Niveau ')).length, greaterThan(10));
      expect(avant.playerManager.money.isFinite, isTrue);
      avant.dispose();
      // La nouvelle version repart, avec ses points.
      expect(jeu.etat.resetCount, 1);
      expect(jeu.etat.statistics.totalPaperclipsProduced, 0);
      expect(jeu.etat.quantum, greaterThan(0));
    });

    for (final texte in [1.0, 1.5]) {
      testWidgets('chaque passage revu sur petit écran, texte ×$texte', (tester) async {
        texteAgrandi(tester, texte);
        var fins = 0;
        for (final (i, (heure, photo)) in passages.indexed) {
          final etat = GameState(clock: HorlogeSimulee(heure));
          etat.applySnapshot(
              GameSnapshot.fromJson(jsonDecode(photo) as Map<String, dynamic>));
          final affiche = await ouvrirEcranPrincipal(tester, partie: etat, taille: petit);
          affiche.session.stopSession();
          final ou = 'passage ${i + 1}, niveau ${etat.levelSystem.level}';
          for (final (nom, ouvert) in [
            ('Production', true),
            ('Marché', etat.isMarketUnlocked),
            ('Améliorations', etat.isUpgradesUnlocked),
            ('Labo', etat.isLabUnlocked),
          ]) {
            if (!ouvert || find.byType(NavigationBar).hitTestable().evaluate().isEmpty) continue;
            await onglet(tester, nom);
            rienDeCoupe(tester, '$ou, $nom');
          }
          // Les derniers messages se lisent avant la scène de fin.
          for (var s = 0; s < 60 && etat.isStoryOver && !etat.isEndingDue; s++) {
            etat.tick(elapsedSeconds: 1);
          }
          if (etat.isEndingDue) {
            await rafraichir(tester, etat);
            await passer(tester, 15);
            expect(find.byType(EndingScreen), findsOneWidget);
            expect(find.text(EndingTexts.restart), findsOneWidget);
            fins++;
          }
          rienDeCoupe(tester, ou);
          await affiche.fermer(tester);
        }
        expect(fins, 1);
      });
    }
  });
}
