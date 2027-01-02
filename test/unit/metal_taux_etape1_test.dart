// Conversation et progression (3.1.0), étape 1 « Métal clair et taux » (D7, D8) :
// un groupe par critère visible.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ecran_principal.dart';

Future<GameState> partie({int niveau = 25, int automates = 10}) async {
  final etat = GameState(random: Random(7));
  await etat.createNewEnterprise('Usine Test');
  monterAuNiveau(etat, niveau);
  etat.playerManager.updateAutoclippers(automates);
  etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
  return etat;
}

Finder bouton(String texte) => find.ancestor(
      of: find.textContaining(texte),
      matching: find.bySubtype<ButtonStyleButton>(),
    );

bool actif(WidgetTester tester, String texte) =>
    tester.widget<ButtonStyleButton>(bouton(texte)).onPressed != null;

Future<void> toucher(WidgetTester tester, Finder cible) async {
  await tester.ensureVisible(cible);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(cible);
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('La quantité ne change que si le joueur la change', () {
    test('ni l\'argent, ni la place, ni les automates ne la changent', () async {
      final etat = await partie();
      etat.setMetalLotChoice(1000);
      for (final argent in [0.0, 5.0, 1000000.0]) {
        etat.playerManager.updateMoney(argent);
        etat.playerManager.updateMetal(0);
        expect(etat.metalOffer.amount, 1000);
      }
      etat.playerManager.updateAutoclippers(40);
      expect(etat.metalOffer.amount, 1000);

      etat.playerManager.updateMoney(1000);
      etat.playerManager.updateMetal(0);
      expect(etat.buyChosenMetal(), isTrue);
      expect(etat.playerManager.metal, 1000);
      expect(etat.metalLotChoice, 1000);
    });

    test('« Plein » remplit dans la limite de la place, de l\'argent et de la Terre', () async {
      final etat = await partie(automates: 1);
      etat.setMetalLotChoice(0);
      etat.playerManager.updateMetal(0);
      etat.playerManager.updateMoney(1000000);
      expect(etat.metalOffer.amount, etat.playerManager.maxMetalStorage.floorToDouble());

      etat.playerManager.updateMoney(250 * etat.effectiveMetalUnitPrice);
      expect(etat.metalOffer.amount, 250);

      etat.playerManager.updateMoney(1000000);
      etat.marketManager.updateMarketStock(300);
      expect(etat.metalOffer.amount, 300);
      expect(etat.buyChosenMetal(), isTrue);
      expect(etat.playerManager.metal, 300);
    });

    test('argent insuffisant : rien n\'est acheté et la somme manquante est connue', () async {
      final etat = await partie();
      etat.playerManager.updateMetal(0);
      etat.playerManager.updateMoney(4);
      expect(etat.metalOffer.block, MetalBlock.money);
      expect(etat.metalOffer.missing, closeTo(etat.metalOffer.price - 4, 0.011));
      expect(etat.buyChosenMetal(), isFalse);
      expect(etat.playerManager.money, 4);
    });

    test('l\'achat automatique garde son calcul', () async {
      final etat = await partie();
      etat.setMetalLotChoice(100);
      etat.playerManager.updateMetal(0);
      etat.playerManager.updateMoney(1000000);
      final lot = etat.metalLot;
      expect(lot, greaterThan(100));
      expect(etat.purchaseMetal(), isTrue);
      expect(etat.playerManager.metal, lot);
    });

    test('le choix revient après fermeture ; une partie 3.0.0 part de 100', () async {
      final etat = await partie();
      etat.setMetalLotChoice(0);
      final texte = jsonEncode(etat.toSnapshot().toJson());

      final rouvert = GameState()
        ..applySnapshot(GameSnapshot.fromJson(jsonDecode(texte) as Map<String, dynamic>));
      expect(rouvert.metalLotChoice, 0);

      final ancien = jsonDecode(texte) as Map<String, dynamic>;
      (ancien['core']['playerManager'] as Map).remove('metalLotChoice');
      final repris = GameState()..applySnapshot(GameSnapshot.fromJson(ancien));
      expect(repris.metalLotChoice, 100);
    });
  });

  group('Les chiffres affichés correspondent à une minute de jeu', () {
    for (final cas in [
      (nom: 'on vend tout', automates: 2, prix: 0.10, stock: 0),
      (nom: 'on fabrique plus qu\'on ne vend', automates: 20, prix: 0.30, stock: 500),
      (nom: 'on écoule un stock', automates: 2, prix: 0.20, stock: 100000),
    ]) {
      test(cas.nom, () async {
        final etat = await partie(automates: cas.automates);
        etat.setSellPrice(cas.prix);
        etat.playerManager.updatePaperclips(cas.stock.toDouble());
        etat.tick(elapsedSeconds: 1);

        final taux = etat.rates;
        final niveau = etat.levelSystem.level;
        final metal = etat.playerManager.metal;
        final stock = etat.playerManager.paperclips;
        final argent = etat.playerManager.money;
        final produits = etat.statistics.totalPaperclipsProduced;
        for (var i = 0; i < 60; i++) {
          etat.tick(elapsedSeconds: 1);
        }
        expect(etat.levelSystem.level, niveau, reason: 'un niveau changerait les taux');

        final fabriques = etat.statistics.totalPaperclipsProduced - produits;
        final vendus = fabriques - (etat.playerManager.paperclips - stock);
        expect(fabriques, closeTo(taux.made * 60, 1.5));
        expect(metal - etat.playerManager.metal, closeTo(taux.metalUsed * 60, 0.5));
        expect(vendus, closeTo(taux.sold * 60, taux.sold * 60 * 0.10 + 2));
        expect(etat.playerManager.paperclips - stock,
            closeTo(taux.stockChange * 60, taux.sold * 60 * 0.10 + 2));
        expect(etat.playerManager.money - argent,
            closeTo(taux.earned * 60, taux.earned * 60 * 0.10 + 1));
        expect(taux.metalLasts!.inSeconds,
            closeTo(metal / (etat.productionManager.metalPerPaperclip * taux.made), 1));
      });
    }

    test('sans métal ou sans vente automatique, les taux sont nuls', () async {
      final etat = await partie();
      etat.playerManager.updateMetal(0);
      etat.setAutoSellEnabled(false);
      expect(etat.rates.made, 0);
      expect(etat.rates.metalUsed, 0);
      expect(etat.rates.metalLasts, isNull);
      expect(etat.rates.sold, 0);
      expect(etat.rates.earned, 0);
    });
  });

  group('À l\'écran', () {
    testWidgets('prix, raison, quantités, « Il manque » et taux sur Production', (tester) async {
      final etat = await partie();
      etat.playerManager.updateMoney(4);
      etat.marketManager.updateMarketStock(GameConstants.INITIAL_MARKET_METAL * 0.5);
      etat.playerManager.updateMetal(2000);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await rafraichir(tester, etat);

      expect(find.textContaining('les 100 · +200 % : la Terre se vide'),
          findsOneWidget);
      expect(find.textContaining('de quoi tenir'), findsOneWidget);
      expect(find.textContaining('par seconde'), findsOneWidget);
      expect(find.text('+${GameFormat.money(etat.rates.earned)} / s'), findsOneWidget);
      for (final choix in ['100', GameFormat.intWithSeparators(1000), 'Plein']) {
        expect(find.text(choix), findsOneWidget);
      }
      expect(find.textContaining('Il manque'), findsOneWidget);
      expect(actif(tester, 'Acheter 100 métal'), isFalse);

      await toucher(tester, find.text(GameFormat.intWithSeparators(1000)));
      expect(etat.metalLotChoice, 1000);
      etat.playerManager.updateMoney(100000);
      await rafraichir(tester, etat);
      final achat = 'Acheter ${GameFormat.intWithSeparators(1000)} métal';
      final avant = etat.playerManager.metal;
      await toucher(tester, bouton(achat));
      expect(etat.playerManager.metal, closeTo(avant + 1000, 30));
      await jeu.fermer(tester);
    });

    testWidgets('le Marché montre fabriqués, vendus, stock, gains et un conseil', (tester) async {
      final etat = await partie(automates: 20);
      etat.setSellPrice(0.45);
      etat.playerManager.updatePaperclips(500);
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat);
      await tester.tap(find.text('Marché'));
      await tester.pump(const Duration(seconds: 1));
      await rafraichir(tester, etat);

      final taux = etat.rates;
      for (final texte in [
        'Fabriqués',
        'Vendus',
        'En stock',
        'Gains',
        '${GameFormat.upToOneDecimal(taux.made)} / s',
        '${GameFormat.upToOneDecimal(taux.sold)} / s',
        '+${GameFormat.upToOneDecimal(taux.stockChange)} / s',
        '${GameFormat.money(taux.earned)} / s',
        'Tu fabriques plus que tu ne vends. Baisse ton prix pour tout vendre.',
      ]) {
        expect(find.text(texte), findsOneWidget, reason: texte);
      }
      await jeu.fermer(tester);
    });

    for (final texte in [1.0, 1.5, 2.0]) {
      testWidgets('360×640, texte ×$texte : « Produire » visible, rien ne déborde', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final etat = await partie();
        etat.playerManager.updateMoney(4);
        etat.setMetalLotChoice(10000);
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(360, 640));
        await rafraichir(tester, etat);

        expect(bouton('Produire').hitTestable(), findsOneWidget);
        expect(tester.getRect(bouton('Produire')).bottom,
            lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top));
        await tester.tap(find.text('Marché'));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await jeu.fermer(tester);
      });
    }
  });
}
