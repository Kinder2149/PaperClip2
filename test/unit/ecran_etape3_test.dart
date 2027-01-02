// Refonte ClipFactory, étape 3 « Marché et Améliorations » :
// un groupe par critère visible, sur le vrai écran principal.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/agent.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/progression_system.dart';
import 'package:paperclip2/screens/panels/lab_panel.dart';
import 'package:paperclip2/screens/panels/research_panel.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/resources/resource_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';

Future<GameState> partieAvancee({int niveau = 7}) async {
  final etat = GameState();
  await etat.createNewEnterprise('Usine Test');
  monterAuNiveau(etat, niveau);
  return etat;
}

Future<void> allerA(WidgetTester tester, String onglet) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(onglet)));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Les annonces de niveau couvrent le bas de l'écran quelques secondes.
Future<void> laisserPasserAnnonces(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Familles des cartes affichées, sans leur numéro.
Iterable<String> titres(WidgetTester tester) => tester
    .widgetList<GameCard>(find.byType(GameCard, skipOffstage: false))
    .map((c) => c.title.replaceFirst(RegExp(r' I+$'), ''));

String valeur(WidgetTester tester, String libelle) =>
    tester.widget<ValueCard>(find.widgetWithText(ValueCard, libelle)).value;

/// Une recherche et l'agent qu'elle débloque portent le même nom.
Finder carte(String titre, {Type ecran = ResearchPanel}) => find.descendant(
      of: find.byType(ecran, skipOffstage: false),
      matching: find.byWidgetPredicate((w) => w is GameCard && w.title == titre, skipOffstage: false),
      skipOffstage: false,
    );

GameCard contenuCarte(WidgetTester tester, String titre, {Type ecran = ResearchPanel}) =>
    tester.widget<GameCard>(carte(titre, ecran: ecran));

Finder achat(String titre, {Type ecran = ResearchPanel}) => find.descendant(
    of: carte(titre, ecran: ecran), matching: find.byType(FilledButton), skipOffstage: false);

bool achetable(WidgetTester tester, String titre) =>
    tester.widget<FilledButton>(achat(titre)).onPressed != null;

Future<void> toucher(WidgetTester tester, Finder cible) async {
  await tester.ensureVisible(cible);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(cible);
  await tester.pump();
}

List<String> textesAffiches(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text, skipOffstage: false))
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .toList();

/// Écrans et mots disparus avec la refonte.
final interdits = RegExp(
  r'tableau de bord|autoclip|milestone|upgrade|optimizer|analyst|buyer|researcher'
  r'|section améliorations|matières premières',
  caseSensitive: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Critère 1 : l\'onglet Marché', () {
    testWidgets('montre la jauge, le prix, le concurrent, les ventes, les gains et l\'interrupteur',
        (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee());
      final etat = jeu.etat;
      etat.marketManager.updateMarketStock(GameConstants.INITIAL_MARKET_METAL * 0.97);
      etat.playerManager.updatePaperclips(100000);
      await allerA(tester, 'Marché');
      etat.tick(elapsedSeconds: 1);
      await tester.pump();

      expect(find.text('Métal restant sur Terre'), findsOneWidget);
      expect(find.text('97\u00a0%'), findsOneWidget);
      expect(find.text('Ton prix de vente'), findsOneWidget);
      expect(find.text(GameFormat.money(etat.playerManager.sellPrice)), findsOneWidget);
      expect(
        find.text('Concurrent : ${GameFormat.money(etat.marketManager.competitorPrice)}'),
        findsOneWidget,
      );
      expect(etat.marketManager.lastTickSalesPerSecond, greaterThan(0));
      expect(valeur(tester, 'Vendus'), '${GameFormat.upToOneDecimal(etat.rates.sold)} / s');
      expect(valeur(tester, 'Gains'), '${GameFormat.money(etat.rates.earned)} / s');
      expect(find.text('Vente automatique'), findsOneWidget);

      // Ordre de la maquette, de haut en bas.
      final hauteurs = [
        'Métal restant sur Terre',
        'Vendus',
        'Ton prix de vente',
        'Vente automatique',
      ].map((t) => tester.getTopLeft(find.text(t)).dy).toList();
      expect(hauteurs, orderedEquals([...hauteurs]..sort()));
      await jeu.fermer(tester);
    });

    testWidgets('la jauge suit le vrai stock, jusqu\'à l\'épuisement', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee());
      await allerA(tester, 'Marché');
      for (final (part, texte) in [(1.0, '100'), (0.5, '50'), (0.002, '1'), (0.0, '0')]) {
        jeu.etat.marketManager.updateMarketStock(GameConstants.INITIAL_MARKET_METAL * part);
        await rafraichir(tester, jeu.etat);
        expect(find.text('$texte\u00a0%'), findsOneWidget);
        final barre = tester.widget<LinearProgressIndicator>(find.descendant(
          of: find.byType(ResourceStatusWidget),
          matching: find.byType(LinearProgressIndicator),
        ));
        expect(barre.value, closeTo(part, 0.001));
        expect(barre.color, PaperclipColors.gameBar);
      }
      await jeu.fermer(tester);
    });

    testWidgets('le curseur change le prix, l\'interrupteur arrête les ventes', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee());
      final etat = jeu.etat;
      etat.playerManager.updatePaperclips(100000);
      await allerA(tester, 'Marché');
      await laisserPasserAnnonces(tester);

      await tester.drag(find.byType(Slider), const Offset(-60, 0));
      await tester.pump();
      expect(etat.playerManager.sellPrice, lessThan(GameConstants.INITIAL_PRICE));
      expect(find.text(GameFormat.money(etat.playerManager.sellPrice)), findsOneWidget);

      etat.tick(elapsedSeconds: 1);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(etat.autoSellEnabled, isFalse);
      expect(valeur(tester, 'Vendus'), '0 / s');
      expect(valeur(tester, 'Gains'), '${GameFormat.money(0)} / s');
      expect(find.text('Coupée : rien ne se vend'), findsOneWidget);
      await jeu.fermer(tester);
    });
  });

  group('Critère 2 : l\'onglet Améliorations', () {
    testWidgets('regroupe recherches, Réputation et agents, avec leurs monnaies', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee(niveau: 12));
      await allerA(tester, 'Améliorations');
      expect(find.byType(ResearchPanel), findsOneWidget);
      expect(find.text('Points d\'innovation'), findsNothing);
      await ouvrirMenu(tester, 'Marché');
      expect(contenuCarte(tester, 'Réputation').color, insideMenu(PaperclipColors.cardMoney));

      final vues = <String>{...titres(tester)};
      await ouvrirMenu(tester, 'Production');
      vues.addAll(titres(tester));
      await ouvrirMenu(tester, 'Métal');
      vues.addAll(titres(tester));

      await allerA(tester, 'Labo');
      final gagnes = GameConstants.LEVEL_REWARDS[GameConstants.LAB_UNLOCK_LEVEL]!;
      expect(valeur(tester, 'Points d\'innovation'), '${gagnes.innovation}');
      expect(valeur(tester, 'Quantum'), '${gagnes.quantum}');
      expect(find.textContaining('Gagnés à certains niveaux'), findsOneWidget);
      expect(find.text('0 au travail sur 2 places'), findsOneWidget);
      for (final agent in jeu.etat.agents.allAgents) {
        expect(carte(agent.name, ecran: LabPanel), findsOneWidget);
      }
      vues.addAll(titres(tester));
      await ouvrirMenu(tester, 'Former et agrandir l\'équipe');
      vues.addAll(titres(tester));
      await ouvrirMenu(tester, 'Recherches permanentes');
      vues.addAll(titres(tester));

      // Chaque recherche du jeu a sa carte : une par famille de niveaux.
      final familles = jeu.etat.research.allNodes
          .where((n) => n.id != 'root')
          .map((n) => n.name.replaceFirst(RegExp(r' I+$'), ''))
          .toSet();
      expect(vues, familles);
      await jeu.fermer(tester);
    });

    test('la Réputation augmente la demande, comme les neuf autres améliorations', () async {
      final etat = await partieAvancee();
      final avant = etat.marketManager.calculateDemand(0.25, 0);
      etat.playerManager.updateMoney(100);
      expect(etat.purchaseResearch('market_reputation'), isTrue);
      expect(etat.marketManager.calculateDemand(0.25, 0), closeTo(avant * 1.1, avant * 0.001));

      final effets = etat.research.allNodes
          .expand((n) => [
                n.effect.params['stat'],
                ...n.effect.params.keys,
              ])
          .toSet();
      expect(
        effets,
        containsAll(<String>[
          'metalEfficiency', 'productionSpeed', 'productionBulk', 'metalStorage', 'salePrice',
          'autoclipperDiscount', 'marketDemand', 'volatilityReduction', 'metalPurchaseDiscount',
          'reputationBonus',
        ]),
      );
      etat.dispose();
    });

    test('chaque « Équipe élargie » ajoute une place, jusqu\'aux cinq agents', () async {
      final etat = await partieAvancee();
      etat.playerManager.updateMoney(1000000);
      expect(etat.agents.maxSlots, 2);
      for (final (id, places) in [('agent_slot_2', 3), ('agent_slot_3', 4), ('agent_slot_4', 5)]) {
        expect(etat.purchaseResearch(id), isTrue);
        expect(etat.agents.maxSlots, places);
      }
      etat.dispose();
    });

    test('chaque agent se débloque par une recherche', () async {
      final etat = await partieAvancee();
      final debloques = etat.research.allNodes.map((n) => n.effect.params['agentId']).toSet();
      expect(debloques, containsAll(etat.agents.allAgents.map((a) => a.id)));
      etat.dispose();
    });

    test('une ancienne sauvegarde garde ses recherches et reçoit la Réputation', () async {
      final ancienne = await partieAvancee();
      ancienne.playerManager.updateMoney(1000000);
      ancienne.rareResources.addPointsInnovation(100);
      for (final id in [
        'market_marketing_1', 'market_marketing_2', 'market_quality_1', 'market_quality_2',
        'market_domination', 'unlock_agent_market', 'agent_slot_2',
      ]) {
        expect(ancienne.purchaseResearch(id), isTrue, reason: id);
      }
      final json = jsonDecode(jsonEncode(ancienne.toSnapshot().toJson())) as Map<String, dynamic>;
      ancienne.dispose();

      // Comme avant l'étape 3 : pas de Réputation, agent de marché resté fermé.
      final core = json['core'] as Map<String, dynamic>;
      ((core['researchManager'] as Map)['nodes'] as Map?)?.remove('market_reputation');
      final agents = core['agentManager'] as Map;
      agents['maxSlots'] = 2;
      ((agents['agents'] as Map)['market_analyst'] as Map)['status'] = AgentStatus.LOCKED.toString();

      final etat = GameState();
      etat.applyLoadedGameDataWithoutSnapshot('Usine Test', <String, dynamic>{});
      etat.applySnapshot(GameSnapshot.fromJson(json));
      await etat.finishLoadGameAfterSnapshot('Usine Test', <String, dynamic>{});
      expect(etat.research.getNode('market_domination')!.isResearched, isTrue);
      expect(etat.agents.maxSlots, 3);
      expect(etat.agents.getAgent('market_analyst')!.isUnlocked, isTrue);
      expect(etat.purchaseResearch('market_reputation'), isTrue);
      etat.dispose();
    });
  });

  group('Critère 3 : rien ne renvoie à un écran absent', () {
    testWidgets('dans les trois onglets, au départ et en partie avancée', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee(niveau: 12));
      for (final onglet in ['Production', 'Marché', 'Améliorations', 'Labo']) {
        await allerA(tester, onglet);
        for (final texte in textesAffiches(tester)) {
          expect(texte, isNot(matches(interdits)));
        }
      }
      await jeu.fermer(tester);
    });

    test('ni les annonces ni leurs explications', () {
      for (final element in UnlockableFeature.values) {
        final d = LevelSystem.getUnlockDetails(element);
        for (final texte in [d.name, d.description, d.howToUse, ...d.benefits, ...d.tips]) {
          expect(texte, isNot(matches(interdits)));
        }
      }
    });
  });

  group('Critère 4 : un achat s\'affiche aussitôt', () {
    testWidgets('une recherche, sans attendre le tour de jeu', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester, partie: await partieAvancee());
      jeu.session.stopSession();
      final etat = jeu.etat;
      etat.playerManager.updateMoney(599);
      await allerA(tester, 'Améliorations');
      await laisserPasserAnnonces(tester);
      await rafraichir(tester, etat);
      await ouvrirMenu(tester, 'Production');
      expect(achetable(tester, 'Automates rapides I'), isTrue);

      await ouvrirMenu(tester, 'Marché');
      expect(achetable(tester, 'Réputation'), isTrue);
      await toucher(tester, achat('Réputation'));
      expect(contenuCarte(tester, 'Réputation').trailing, 'Acquis');
      expect(achat('Réputation'), findsNothing);
      expect(find.text(GameFormat.money(499), skipOffstage: false), findsOneWidget);
      await ouvrirMenu(tester, 'Production');
      expect(achetable(tester, 'Automates rapides I'), isFalse);
      expect(contenuCarte(tester, 'Automates rapides I').note, 'Il manque ${GameFormat.money(1)}');

      etat.playerManager.updateMoney(1000);
      await rafraichir(tester, etat);
      await toucher(tester, achat('Automates rapides I'));
      expect(contenuCarte(tester, 'Automates rapides II').trailing, '1 / 2');
      await jeu.fermer(tester);
    });

    testWidgets('un choix définitif est annoncé, puis ferme l\'autre', (tester) async {
      final etat = await partieAvancee();
      etat.playerManager.updateMoney(1000000);
      for (final id in ['prod_efficiency_1', 'prod_efficiency_2', 'prod_speed_1', 'prod_speed_2']) {
        etat.purchaseResearch(id);
      }
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      await allerA(tester, 'Améliorations');
      await laisserPasserAnnonces(tester);
      await ouvrirMenu(tester, 'Production');
      expect(contenuCarte(tester, 'Production de masse').note,
          'Choix définitif : ferme « Production précise »');
      await toucher(tester, achat('Production de masse'));
      expect(contenuCarte(tester, 'Production précise').note,
          'Fermée : tu as choisi « Production de masse »');
      expect(achat('Production précise'), findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('un agent activé, puis arrêté', (tester) async {
      final etat = await partieAvancee();
      etat.playerManager.updateMoney(1000000);
      etat.rareResources.addPointsInnovation(100);
      for (final id in [
        'prod_efficiency_1', 'prod_efficiency_2', 'prod_speed_1', 'prod_speed_2',
        'prod_precise', 'unlock_agent_production',
      ]) {
        expect(etat.purchaseResearch(id), isTrue, reason: id);
      }
      // Les niveaux gagnés en chemin rapportent aussi du quantum.
      etat.rareResources.spendQuantum(etat.quantum);
      etat.rareResources.addQuantum(6);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      jeu.session.stopSession();
      await allerA(tester, 'Labo');
      await laisserPasserAnnonces(tester);

      await toucher(tester, achat('Agent de production', ecran: LabPanel));
      expect(contenuCarte(tester, 'Agent de production', ecran: LabPanel).note, 'Au travail, encore 8 h 00');
      expect(valeur(tester, 'Quantum'), '1');
      expect(find.text('1 au travail sur 2 places'), findsOneWidget);

      await toucher(tester, find.text('Arrêter, sans remboursement'));
      expect(find.text('0 au travail sur 2 places'), findsOneWidget);
      expect(contenuCarte(tester, 'Agent de production', ecran: LabPanel).note, 'Il manque 4 quantum');
      await jeu.fermer(tester);
    });
  });

  group('Lisible sur petit écran', () {
    for (final agrandi in [1.0, 1.5, 2.0]) {
      testWidgets('360 x 640, texte x $agrandi', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = agrandi;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final etat = await partieAvancee();
        etat.playerManager.updateMoney(123456789.12);
        etat.rareResources.addQuantum(1234);
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(360, 640));
        for (final onglet in ['Marché', 'Améliorations', 'Labo']) {
          await allerA(tester, onglet);
          expect(tester.takeException(), isNull, reason: onglet);
        }
        await jeu.fermer(tester);
      });
    }
  });
}
