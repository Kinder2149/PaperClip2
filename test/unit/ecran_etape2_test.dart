// Refonte ClipFactory, étape 2 « Écran Production et trois onglets » :
// un groupe par critère visible, sur le vrai écran principal.
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/panels/lab_panel.dart';
import 'package:paperclip2/screens/panels/market_panel.dart';
import 'package:paperclip2/screens/panels/progression_panel.dart';
import 'package:paperclip2/screens/panels/research_panel.dart';
import 'package:paperclip2/screens/panels/statistics_panel.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';

Finder bouton(String texte) => find.ancestor(
      of: find.textContaining(texte),
      matching: find.bySubtype<ButtonStyleButton>(),
    );

/// Le bouton est entier à l'écran, entre la barre du haut et les onglets.
void attendreProduireVisible(WidgetTester tester) {
  final produire = tester.getRect(bouton('Produire'));
  final onglets = tester.getRect(find.byType(NavigationBar));
  final barre = tester.getRect(find.byType(AppBar));
  expect(produire.top, greaterThanOrEqualTo(barre.bottom));
  expect(produire.bottom, lessThanOrEqualTo(onglets.top));
  expect(bouton('Produire').hitTestable(), findsOneWidget);
}

/// Couleur du fond qui porte ce texte.
Color fond(WidgetTester tester, String texte) {
  final boite = tester.widget<Container>(
    find.ancestor(of: find.text(texte), matching: find.byType(Container)).first,
  );
  return (boite.decoration! as BoxDecoration).color!;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Critère 1 : le jeu s\'ouvre sur Production', () {
    testWidgets('premier onglet, sans tableau de bord', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);

      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text('Production'), findsOneWidget);
      expect(find.text('Produire'), findsOneWidget);
      expect(find.text('Tableau de Bord'), findsNothing);
      await jeu.fermer(tester);
    });
  });

  group('Critère 2 : « Produire » reste visible sans faire défiler', () {
    for (final cas in [
      (nom: 'téléphone courant', taille: const Size(412, 915), texte: 1.0),
      (nom: 'petit écran', taille: const Size(360, 640), texte: 1.0),
      (nom: 'petit écran, texte agrandi', taille: const Size(360, 640), texte: 1.5),
      (nom: 'petit écran, texte doublé', taille: const Size(360, 640), texte: 2.0),
    ]) {
      testWidgets(cas.nom, (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = cas.texte;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final jeu = await ouvrirEcranPrincipal(tester, taille: cas.taille);
        attendreProduireVisible(tester);

        // Écran le plus chargé : argent, métal, automates, pénurie.
        jeu.etat.playerManager.updateMoney(1234567.89);
        jeu.etat.playerManager.updatePaperclips(987654321);
        monterAuNiveau(jeu.etat, 7);
        jeu.etat.buyAutoclipper();
        jeu.etat.marketManager.updateMarketStock(0);
        jeu.etat.producePaperclip();
        await rafraichir(tester, jeu.etat);

        attendreProduireVisible(tester);
        final avant = jeu.etat.statistics.totalPaperclipsProduced;
        await tester.tap(bouton('Produire'));
        expect(jeu.etat.statistics.totalPaperclipsProduced, avant + 1);
        expect(tester.takeException(), isNull);
        await jeu.fermer(tester);
      });
    }
  });

  group('Critère 3 : métal et automates s\'achètent sur le même écran', () {
    testWidgets('les deux achats, sans quitter Production', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      jeu.etat.playerManager.updateMoney(100);
      jeu.etat.setSellPrice(0.25);
      await tester.pump();

      final metal = jeu.etat.playerManager.metal;
      await tester.tap(bouton('Acheter 100 métal'));
      await tester.pump();
      expect(jeu.etat.playerManager.metal, metal + 100);

      await tester.tap(bouton('Acheter un automate'));
      await tester.pump();
      expect(find.text('Automates : 1'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      await jeu.fermer(tester);
    });

    testWidgets('un nouveau joueur à court de métal voit l\'achat, sans blocage', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      expect(bouton('Acheter 100 métal'), findsNothing);

      jeu.etat.playerManager.updateMetal(0);
      jeu.etat.playerManager.updateMoney(20);
      await rafraichir(tester, jeu.etat);
      expect(find.text('Pas assez de métal'), findsOneWidget);
      await tester.tap(bouton('Acheter 100 métal'));
      await tester.pump();
      expect(jeu.etat.playerManager.metal, 100);
      await jeu.fermer(tester);
    });

    testWidgets('l\'automate apparaît dès qu\'il peut être payé', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      expect(find.textContaining('Automates'), findsNothing);
      jeu.etat.playerManager.updateMoney(GameConstants.BASE_AUTOCLIPPER_COST);
      await rafraichir(tester, jeu.etat);
      expect(find.text('Automates : 0'), findsOneWidget);
      await jeu.fermer(tester);
    });
  });

  group('Critère 4 : Marché et Améliorations montrent un cadenas et leur condition', () {
    testWidgets('fermés au départ, puis ouverts aux niveaux 5 et 7', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(3));
      expect(find.text('Niveau 5'), findsOneWidget);
      expect(find.text('Niveau 7'), findsOneWidget);

      await tester.tap(find.text('Niveau 5'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MarketPanel), findsNothing);
      expect(find.text('Le Marché s\'ouvre au niveau 5.'), findsOneWidget);

      monterAuNiveau(jeu.etat, 5);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));
      await tester.tap(find.text('Marché'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MarketPanel), findsOneWidget);

      monterAuNiveau(jeu.etat, 7);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await tester.tap(find.text('Améliorations'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 30));
      expect(find.byType(ResearchPanel), findsOneWidget);
      monterAuNiveau(jeu.etat, 12);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      await tester.tap(find.text('Labo'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LabPanel), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('une partie déjà avancée voit les onglets ouverts', (tester) async {
      final etat = GameState();
      await etat.createNewEnterprise('Usine Test');
      monterAuNiveau(etat, 12);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.text('Marché'), findsOneWidget);
      expect(find.text('Améliorations'), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('vente automatique coupée : le Marché reste accessible', (tester) async {
      final etat = GameState();
      await etat.createNewEnterprise('Usine Test');
      etat.setAutoSellEnabled(false);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.tap(find.text('Marché'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MarketPanel), findsOneWidget);
      await jeu.fermer(tester);
    });

    test('les annonces et les onglets lisent les mêmes niveaux', () async {
      final etat = GameState();
      await etat.createNewEnterprise('Usine Test');
      final annonces = <int, List<String>>{};
      final origine = etat.levelSystem.onLevelUp!;
      etat.levelSystem.onLevelUp = (niveau, ouvertures) {
        annonces[niveau] = ouvertures.map((o) => o.name).toList();
        origine(niveau, ouvertures);
      };
      monterAuNiveau(etat, 8);
      expect(annonces[GameConstants.MARKET_UNLOCK_LEVEL], contains('MARKET_SCREEN'));
      expect(annonces[GameConstants.UPGRADES_UNLOCK_LEVEL], contains('UPGRADES'));
      etat.dispose();
    });
  });

  group('Critère 5 : l\'écran correspond à la maquette', () {
    testWidgets('téléphone 1 : argent, quatre cartes, « Produire », aucun achat', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);

      expect(tester.widget<AppBar>(find.byType(AppBar)).toolbarHeight, 68);
      expect(find.text('Usine Test'), findsOneWidget);
      expect(find.byIcon(Icons.settings), findsOneWidget);
      // Maquette 3.1.0 : argent et stock, puis le métal ; le prix est au Marché.
      expect(find.text(GameFormat.money(0)), findsOneWidget);
      expect(fond(tester, 'Argent'), PaperclipColors.cardMoney);
      expect(fond(tester, 'Trombones en stock'), PaperclipColors.cardStock);
      expect(fond(tester, 'Métal : 100 / 1\u202f000'), PaperclipColors.cardMetal);
      expect(find.text('Prix de vente'), findsNothing);
      expect(find.text('0,10 métal'), findsOneWidget);
      expect(bouton('Acheter'), findsNothing);

      // Ordre de haut en bas, deux cartes sur la première ligne.
      final argent = tester.getTopLeft(find.text('Argent'));
      final stock = tester.getTopLeft(find.text('Trombones en stock'));
      final metal = tester.getTopLeft(find.textContaining('Métal :'));
      expect(stock.dy, argent.dy);
      expect(stock.dx, greaterThan(argent.dx));
      expect(metal.dy, greaterThan(argent.dy));
      await jeu.fermer(tester);
    });

    testWidgets('téléphone 2 : achats verts et carte des automates', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      monterAuNiveau(jeu.etat, 4);
      jeu.etat.playerManager.updateMoney(94.5);
      jeu.etat.buyAutoclipper();
      await tester.pump(const Duration(seconds: 1));

      // La quantité reste celle du joueur, même avec plus de place.
      const achatMetal = 'Acheter 100 métal';
      for (final achat in [achatMetal, 'Acheter un automate']) {
        final style = tester.widget<FilledButton>(bouton(achat)).style!;
        expect(style.backgroundColor!.resolve({}), PaperclipColors.actionBuy);
        expect(style.side, isNull);
      }
      expect(tester.widget<FilledButton>(bouton('Produire')).style!.backgroundColor!.resolve({}),
          PaperclipColors.actionProduce);
      expect(find.textContaining('par seconde'), findsOneWidget);
      expect(
        tester.getTopLeft(bouton(achatMetal)).dy,
        lessThan(tester.getTopLeft(find.textContaining('Automates :')).dy),
      );
      await jeu.fermer(tester);
    });
  });

  group('Rien ne devient introuvable', () {
    testWidgets('la roue dentée ouvre les réglages', (tester) async {
      // La feuille de réglages interroge le compte : Firebase simulé.
      setupFirebaseCoreMocks();
      await tester.runAsync(() => Firebase.initializeApp());
      final jeu = await ouvrirEcranPrincipal(tester);
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pump(const Duration(seconds: 1));
      for (final entree in ['Musique', 'Nouvelle partie', 'Sauvegarder', 'Retour au menu principal']) {
        expect(find.text(entree), findsOneWidget, reason: entree);
      }
      await tester.drag(find.text('Retour au menu principal'), const Offset(0, -500));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Informations'));
      await tester.pump(const Duration(seconds: 1));
      await tester.drag(find.text('Informations'), const Offset(0, -500));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Entreprise'), findsOneWidget);
      expect(find.text('Version ${GameConstants.APP_VERSION}'), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('le badge ouvre Progression et Statistiques', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      await tester.tap(find.byTooltip('Progression et statistiques'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 30));
      expect(find.byType(ProgressionPanel), findsOneWidget);
      expect(find.textContaining('Expérience :'), findsOneWidget);
      await tester.tap(find.text('Statistiques').first);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StatisticsPanel), findsOneWidget);
      await jeu.fermer(tester);
    });

    testWidgets('le prestige n\'est proposé que métal mondial épuisé', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      await tester.tap(find.byTooltip('Progression et statistiques'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Voir la nouvelle version'), findsNothing);

      jeu.etat.marketManager.updateMarketStock(0);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Voir la nouvelle version', skipOffstage: false), findsOneWidget);
      await jeu.fermer(tester);
    });

    test('la version affichée est celle du paquet', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('version: ${GameConstants.APP_VERSION}+'));
    });
  });

  group('Fluidité', () {
    testWidgets('un tour de jeu ne redessine ni la barre ni les onglets', (tester) async {
      final jeu = await ouvrirEcranPrincipal(tester);
      final barre = tester.widget(find.byType(AppBar));
      final onglets = tester.widget(find.byType(NavigationBar));

      jeu.etat.tick(elapsedSeconds: 1);
      await tester.pump();

      expect(tester.widget(find.byType(AppBar)), same(barre));
      expect(tester.widget(find.byType(NavigationBar)), same(onglets));
      await jeu.fermer(tester);
    });
  });
}
