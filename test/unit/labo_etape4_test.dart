// Conversation et progression (3.1.0), étape 4 « Améliorations et Labo » (D10, D11) :
// un groupe par critère visible, sur le vrai écran principal.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/old_game_credit.dart';
import 'package:paperclip2/screens/level_up_screen.dart';
import 'package:paperclip2/screens/panels/lab_panel.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'corrections_test.dart' show capturer;
import 'ecran_etape3_test.dart' show achat, allerA, carte, partieAvancee, toucher;
import 'ecran_principal.dart';

const _menus = ['Marché', 'Production', 'Métal'];

String resume(WidgetTester tester, String titre) =>
    tester.widget<FoldCard>(menu(titre)).subtitle;

List<String> ouverts(WidgetTester tester) => [
      for (final m in tester.widgetList<FoldCard>(find.byType(FoldCard, skipOffstage: false)))
        if (m.open) m.title,
    ];

final _points = RegExp(r'quantum|innovation', caseSensitive: false);

void aucunPoint(WidgetTester tester, String ou) {
  final vus = tester
      .widgetList<Text>(find.byType(Text, skipOffstage: false))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .where(_points.hasMatch);
  expect(vus, isEmpty, reason: ou);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('D10 : Améliorations', () {
    testWidgets('trois menus avec icône, un seul ouvert, compteurs à jour', (tester) async {
      final etat = await partieAvancee(niveau: 9);
      etat.playerManager.updateMoney(620);
      etat.purchaseResearch('market_reputation');
      etat.playerManager.updateMoney(620);
      final cle = GlobalKey();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat, capture: cle);
      jeu.session.stopSession();
      await allerA(tester, 'Améliorations');
      await capturer(tester, cle, 'etape4-ameliorations-fermees');

      expect(tester.widgetList<FoldCard>(find.byType(FoldCard)).map((m) => m.title), _menus);
      expect(ouverts(tester), isEmpty);
      expect(resume(tester, 'Marché'), startsWith('1 acquise sur 8 · '));
      expect(resume(tester, 'Production'), '0 acquise sur 7 · 2 à ta portée');
      expect(resume(tester, 'Métal'), startsWith('0 acquise sur 5 · '));

      for (final titre in _menus) {
        await ouvrirMenu(tester, titre);
        expect(ouverts(tester), [titre]);
      }
      await ouvrirMenu(tester, 'Production');
      await capturer(tester, cle, 'etape4-ameliorations-production');
      await toucher(tester, achat('Automates rapides I'));
      await capturer(tester, cle, 'etape4-ameliorations-achetee');
      expect(resume(tester, 'Production'), '1 acquise sur 7 · 0 à ta portée');

      // Le menu choisi reste ouvert en changeant d'onglet, puis se referme d'un appui.
      await allerA(tester, 'Marché');
      await allerA(tester, 'Améliorations');
      expect(ouverts(tester), ['Production']);
      await tester.tap(menu('Production'));
      await tester.pump();
      expect(ouverts(tester), isEmpty);
      await jeu.fermer(tester);
    });

    testWidgets('l\'achat automatique renvoie au Labo', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee(niveau: 9));
      await allerA(tester, 'Améliorations');
      await ouvrirMenu(tester, 'Métal');
      expect(tester.widget<GameCard>(carte('Achat automatique')).note,
          'Après « Agent acheteur », dans le Labo');
      await jeu.fermer(tester);
    });
  });

  group('D11 : Labo', () {
    testWidgets('fermé au niveau 11, sans aucun point nulle part, ouvert au 12', (tester) async {
      final etat = await partieAvancee(niveau: 10);
      expect((etat.pointsInnovation, etat.quantum), (0, 0));
      final cle = GlobalKey();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat, capture: cle);
      for (final onglet in ['Production', 'Marché', 'Améliorations']) {
        await allerA(tester, onglet);
        aucunPoint(tester, onglet);
      }
      for (final titre in _menus) {
        await ouvrirMenu(tester, titre);
        aucunPoint(tester, 'menu $titre');
      }
      await allerA(tester, 'Niveau 12');
      expect(find.byType(LabPanel), findsNothing);
      expect(find.byIcon(Icons.lock_outline).hitTestable(), findsWidgets);
      expect(find.text('Le Labo s\'ouvre au niveau 12.'), findsOneWidget);
      await capturer(tester, cle, 'etape4-labo-ferme');

      // Mon parcours : progression et statistiques.
      await tester.tap(find.byTooltip('Progression et statistiques'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('Mon parcours'), findsOneWidget);
      aucunPoint(tester, 'Progression');
      await tester.tap(find.text('Statistiques'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      aucunPoint(tester, 'Statistiques');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> passerEcran(int niveau) async {
        monterAuNiveau(etat, niveau, vu: false);
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 600));
        }
        expect(find.byType(LevelUpScreen), findsOneWidget);
      }

      Future<void> continuer() async {
        await tester.tap(find.text('Continuer'));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await passerEcran(11);
      aucunPoint(tester, 'écran du niveau 11');
      await continuer();
      await passerEcran(12);
      await capturer(tester, cle, 'etape4-niveau12');
      expect(find.text('Le Labo est ouvert'), findsOneWidget);
      expect(find.text('+25'), findsOneWidget);
      expect(find.text('+15'), findsOneWidget);
      await continuer();

      await allerA(tester, 'Labo');
      await capturer(tester, cle, 'etape4-labo');
      expect(find.byType(LabPanel), findsOneWidget);
      expect((etat.pointsInnovation, etat.quantum), (25, 15));
      expect(ouverts(tester), ['Agents']);
      expect(resume(tester, 'Former et agrandir l\'équipe'), startsWith('0 acquise sur 5'));
      await jeu.fermer(tester);
    });

    testWidgets('un agent se débloque puis travaille, depuis sa carte', (tester) async {
      final etat = await partieAvancee(niveau: 12);
      etat.playerManager.updateMoney(1000000);
      etat.purchaseResearch('resource_storage_1');
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      await allerA(tester, 'Labo');
      GameCard agent(String nom) => tester.widget(carte(nom, ecran: LabPanel));
      expect(agent('Agent de marché').note, contains('Après « Domination du marché »'));
      expect(find.text('Débloquer · 15 points d\'innovation'), findsOneWidget);
      await toucher(tester, achat('Agent acheteur', ecran: LabPanel));
      expect(find.text('10'), findsOneWidget);
      await toucher(tester, achat('Agent acheteur', ecran: LabPanel));
      expect(resume(tester, 'Agents'), '1 au travail sur 2 places');
      expect(etat.quantum, 10);
      await jeu.fermer(tester);
    });

    testWidgets('ouvert dès le départ après un recommencement', (tester) async {
      final etat = await partieAvancee(niveau: 1);
      etat.rareResources.recordReset(
        quantumGained: 40,
        innovationPointsGained: 20,
        levelReached: 20,
        paperclipsProduced: 1000000,
        moneyEarned: 10000,
        autoclippersOwned: 20,
        playTimeHours: 10,
      );
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      expect(etat.levelSystem.level, 1);
      await allerA(tester, 'Labo');
      expect(find.byType(LabPanel), findsOneWidget);

      // Le niveau 12 n'annonce pas ce qui était déjà ouvert.
      monterAuNiveau(etat, 11);
      monterAuNiveau(etat, 12, vu: false);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 600));
      }
      expect(find.byType(LevelUpScreen), findsOneWidget);
      expect(find.text('Le Labo est ouvert'), findsNothing);
      await jeu.fermer(tester);
    });

    test('ouvert dès le départ avec le bonus d\'ancien joueur, même relu d\'une sauvegarde',
        () async {
      final etat = await partieAvancee(niveau: 1);
      expect(etat.isLabUnlocked, isFalse);
      etat.receiveOldGame(OldGameCredit.fromJson(const {
        'quantum': GameConstants.OLD_GAME_MIN_QUANTUM,
        'points': GameConstants.OLD_GAME_MIN_INNOVATION,
        'bonusQuantum': GameConstants.OLD_GAME_MIN_QUANTUM,
        'bonusPoints': GameConstants.OLD_GAME_MIN_INNOVATION,
      })!);
      expect(etat.isLabUnlocked, isTrue);
      final relue = GameState();
      relue.applySnapshot(etat.toSnapshot());
      expect(relue.isLabUnlocked, isTrue);
      etat.dispose();
      relue.dispose();
    });

    test('une partie 3.0.0 qui a déjà ses points de niveau 7 garde ses agents', () async {
      final etat = await partieAvancee(niveau: 9);
      expect(etat.isLabUnlocked, isFalse);
      etat
        ..addPointsInnovation(15)
        ..addQuantum(10);
      expect(etat.isLabUnlocked, isTrue);
      etat.rareResources.spendPointsInnovation(15);
      etat.rareResources.spendQuantum(10);
      expect(etat.isLabUnlocked, isTrue);
      etat.dispose();
    });
  });

  for (final texte in [1.0, 2.0]) {
    testWidgets('petit écran 360 x 640, texte x $texte : tout s\'ouvre', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = texte;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final etat = await partieAvancee(niveau: 12);
      etat.playerManager.updateMoney(123456789.12);
      final cle = GlobalKey();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(360, 640), capture: cle);
      for (final (onglet, menus) in [
        ('Améliorations', _menus),
        ('Labo', ['Former et agrandir l\'équipe', 'Recherches permanentes', 'Agents']),
      ]) {
        await allerA(tester, onglet);
        final libelle = find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Améliorations'));
        expect(tester.getSize(libelle).height, lessThan(24), reason: 'sur une seule ligne');
        for (final titre in menus) {
          await ouvrirMenu(tester, titre);
          expect(menu(titre).hitTestable(), findsOneWidget, reason: '$titre reste en vue');
          expect(tester.takeException(), isNull, reason: titre);
          await capturer(tester, cle, 'etape4-petit-$onglet-${menus.indexOf(titre)}-x${texte.toInt()}');
        }
      }
      await jeu.fermer(tester);
    });
  }
}
