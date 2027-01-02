// Conversation et progression (3.1.0), étape 6 « Bonus actifs » (D9) :
// un groupe par critère visible.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/progression/active_bonuses.dart';
import 'package:paperclip2/widgets/design_system/bonus_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_etape2_test.dart' show capturer;
import 'ecran_principal.dart';
import 'evenements_etape5_test.dart';
import 'rythme_etape5_test.dart' show nouvelleHorloge;

/// Achète tout ce qui peut l'être ; des deux choix exclusifs, [refuses] est écarté.
void toutAcquerir(GameState etat, {Set<String> refuses = const {}}) {
  var achat = true;
  while (achat) {
    achat = false;
    etat.playerManager.updateMoney(1e12);
    etat.addQuantum(100000);
    etat.addPointsInnovation(100000);
    for (final n in etat.research.allNodes) {
      if (!refuses.contains(n.id) && etat.purchaseResearch(n.id)) achat = true;
    }
  }
  // La recherche rapporte de l'expérience : des niveaux à ne pas laisser en attente.
  niveauxVus(etat);
}

double _nombre(String texte) => double.parse(texte
    .replaceAll(RegExp(r'[^0-9,−-]'), '')
    .replaceAll('−', '-')
    .replaceAll(',', '.'));

/// Refait chaque calcul à partir des seuls textes affichés.
int verifier(List<BonusRow> lignes) {
  var calculs = 0;
  double? produit;
  double? somme;
  double? facteur;
  var plafonne = false;
  void fermerFacteur() {
    if (somme != null) {
      // Les détails s'ajoutent pour faire leur facteur.
      expect((1 + somme! / 100), closeTo(facteur!, 0.011), reason: '$lignes');
    }
    somme = null;
    facteur = null;
  }

  for (var i = 0; i < lignes.length; i++) {
    final l = lignes[i];
    switch (l.kind) {
      case BonusKind.base:
        produit = _nombre(l.value);
      case BonusKind.factor:
        fermerFacteur();
        facteur = _nombre(l.value);
        produit = produit! * facteur!;
      case BonusKind.source:
        somme = (somme ?? 0) + _nombre(l.value.split('%').first);
      case BonusKind.total:
        fermerFacteur();
        plafonne = i + 1 < lignes.length && lignes[i + 1].label.startsWith('Plafonné');
        final total = _nombre(l.value.split('/').first);
        if (!plafonne) {
          // Chaque valeur est arrondie à l'écran.
          expect(produit, closeTo(total, total * 0.03 + 0.06), reason: '$lignes');
        }
        calculs++;
        produit = null;
      default:
        break;
    }
  }
  return calculs;
}

String texte(List<BonusRow> lignes) => lignes.map((l) => '${l.label} ${l.value}').join('\n');

String total(List<BonusRow> lignes, String libelle) =>
    lignes.firstWhere((l) => l.kind == BonusKind.total && l.label.startsWith(libelle)).value;

/// Les valeurs affichées ailleurs dans le jeu, à comparer aux totaux.
void verifierTaux(GameState etat) {
  final production = ActiveBonuses.production(etat);
  final ventes = ActiveBonuses.sales(etat);
  verifier(production);
  verifier(ventes);
  expect(_nombre(total(production, 'Fabriqués').split('/').first),
      closeTo(etat.productionManager.currentProductionRatePerSecond, 0.051));
  expect(
      _nombre(total(ventes, 'Demande').split('/').first),
      closeTo(
          etat.marketManager.expectedDemandPerSecond(etat.playerManager.sellPrice), 0.051));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Acheter une recherche l\'ajoute aussitôt à la liste', () {
    test('chaque recherche apparaît dans Production ou Marché dès l\'achat', () async {
      for (final refuses in [
        {'prod_precise', 'market_niche'},
        {'prod_mass', 'market_domination'},
      ]) {
        final etat = await partie(nouvelleHorloge());
        var achats = 0;
        var achat = true;
        while (achat) {
          achat = false;
          etat.playerManager.updateMoney(1e12);
          etat.addQuantum(100000);
          etat.addPointsInnovation(100000);
          for (final n in etat.research.allNodes) {
            if (refuses.contains(n.id)) continue;
            String liste() =>
                texte([...ActiveBonuses.production(etat), ...ActiveBonuses.sales(etat)]);
            final avant = liste();
            if (!etat.purchaseResearch(n.id)) continue;
            achat = true;
            achats++;
            expect(liste(), isNot(avant), reason: n.id);
            expect(liste(), contains(n.name), reason: n.id);
            verifierTaux(etat);
          }
        }
        expect(achats, greaterThan(40));
        etat.dispose();
      }
    });
  });

  group('Un agent ou un événement apparaît avec son temps restant puis disparaît', () {
    test('agents', () async {
      final horloge = nouvelleHorloge();
      final etat = await partie(horloge);
      toutAcquerir(etat, refuses: {'prod_precise', 'market_niche'});
      for (final a in etat.agents.allAgents) {
        etat.agents.deactivateAgent(a.id);
      }
      for (final a in etat.agents.allAgents) {
        expect(etat.activateAgent(a.id), isTrue, reason: a.id);
        final ou = a.id == 'market_analyst' ? ActiveBonuses.sales : ActiveBonuses.production;
        expect(texte(ou(etat)), contains('${a.name}, encore 8 h 00'), reason: a.id);
        horloge.avancer(const Duration(hours: 7, minutes: 58));
        expect(texte(ou(etat)), contains('${a.name}, encore 2 min'));
        verifierTaux(etat);
        horloge.avancer(const Duration(minutes: 3));
        etat.tick(elapsedSeconds: 1);
        expect(texte(ou(etat)), isNot(contains('${a.name}, encore')), reason: a.id);
      }
      etat.dispose();
    });

    // Les dons et les factures sont versés d'un coup : ils n'ont rien à décompter.
    for (final e in camilleEvents.where((e) => e.duration > Duration.zero)) {
      test(e.title, () async {
        final horloge = nouvelleHorloge();
        final etat = await avec(e.id, horloge, avant: (p) {
          if (e.id == 'presse') p.setSellPrice(GameConstants.MAX_PRICE);
        });
        final ou = e.target == EventTarget.demand || e.target == EventTarget.competitorPrice
            ? ActiveBonuses.sales
            : ActiveBonuses.production;
        final ligne = ou(etat).singleWhere((l) => l.good != null);
        expect(ligne.label, startsWith('${e.title}, encore '));
        expect(ligne.good, e.good);
        verifierTaux(etat);
        if (e.target == EventTarget.metalPrice) {
          expect(_nombre(total(ou(etat), 'Tu paies')),
              closeTo(100 * etat.effectiveMetalUnitPrice, 0.006));
        }
        horloge.avancer(e.duration);
        etat.tick(elapsedSeconds: 1);
        expect(ou(etat).where((l) => l.good != null), isEmpty);
        verifierTaux(etat);
        etat.dispose();
      });
    }
  });

  group('Les valeurs affichées, combinées, donnent le taux affiché', () {
    for (final niveau in [1, 5, 12, 30]) {
      for (final prix in [GameConstants.MIN_PRICE, 0.25, GameConstants.MAX_PRICE]) {
        test('niveau $niveau, prix $prix', () async {
          final etat = await partie(nouvelleHorloge(), niveau: niveau, automates: niveau);
          etat.setSellPrice(prix);
          verifierTaux(etat);
          etat.dispose();
        });
      }
    }

    for (final id in ['ecole', 'coupure', 'concurrent']) {
      for (final refuses in [
        {'prod_precise', 'market_niche'},
        {'prod_mass', 'market_domination'},
      ]) {
        test('tout acquis, agents au travail, événement $id, sans ${refuses.first}', () async {
          final etat = await avec(id, nouvelleHorloge(), avant: (p) {
            toutAcquerir(p, refuses: refuses);
            p.activateAgent('production_optimizer');
            p.marketManager.reputation = 1.23;
          });
          expect(etat.event, isNotNull);
          for (final prix in [0.10, 0.25, 0.50]) {
            etat.setSellPrice(prix);
            verifierTaux(etat);
          }
          final production = ActiveBonuses.production(etat);
          final ventes = ActiveBonuses.sales(etat);
          expect(verifier(production), 4); // Le quatrième : la place pour le métal.
          expect(texte(ventes), contains('Mémoire des clients (10 fois)'));
          expect(
              _nombre(total(production, 'Par trombone')),
              closeTo(etat.productionManager.metalPerPaperclip, 0.006));
          expect(_nombre(total(ventes, 'Encaissé')),
              closeTo(etat.marketManager.effectiveSellPrice(0.5), 0.006));
          etat.dispose();
        });
      }
    }
  });

  test('le bonus des nouvelles versions est compté et affiché, même après rechargement', () async {
    final horloge = nouvelleHorloge();
    final etat = await partie(horloge, niveau: 20, automates: 90);
    final production = etat.productionManager.currentProductionRatePerSecond;
    final demande = etat.marketManager.calculateDemand(0.25, 0);
    final place = etat.playerManager.maxMetalStorage;
    expect(texte(ActiveBonuses.production(etat)), isNot(contains('Nouvelles versions')));

    etat.statistics.setTotalPaperclipsProduced(200000000);
    for (var version = 1; version <= 2; version++) {
      monterAuNiveau(etat, 20);
      expect((await etat.performProgressionReset()).success, isTrue);
      etat.statistics.setTotalPaperclipsProduced(200000000);
    }
    monterAuNiveau(etat, 20);
    etat.playerManager.updateAutoclippers(90);
    for (final jeu in [etat, GameState(clock: horloge)..applySnapshot(etat.toSnapshot())]) {
      expect(jeu.totalResets, 2);
      expect(jeu.productionManager.currentProductionRatePerSecond,
          closeTo(production * 1.12 * 1.12, production * 1e-6));
      expect(jeu.playerManager.maxMetalStorage, closeTo(place * 1.12 * 1.12, place * 1e-6));
      if (identical(jeu, etat)) {
        expect(jeu.marketManager.calculateDemand(0.25, 0),
            closeTo(demande * 1.12 * 1.12, demande * 1e-6));
      }
      for (final (liste, fois) in [
        (ActiveBonuses.production(jeu), 2), // Automates, puis place pour le métal.
        (ActiveBonuses.sales(jeu), 1),
      ]) {
        final lignes = liste.where((l) => l.label == 'Nouvelles versions : 2');
        expect(lignes.map((l) => l.value), List.filled(fois, '×1,25'));
      }
      verifierTaux(jeu);
      jeu.dispose();
    }
  });

  group('À l\'écran', () {
    for (final taille in [const Size(360, 640), const Size(412, 915)]) {
      testWidgets('cartes dépliables, demande visible, ${taille.width.round()}', (tester) async {
        final horloge = nouvelleHorloge();
        late GameState etat;
        await tester.runAsync(() async {
          etat = await avec('ecole', horloge, avant: (p) {
            p.playerManager.updateAutoclippers(1);
            p.setSellPrice(GameConstants.MIN_PRICE);
          });
          etat.playerManager.updatePaperclips(0);
        });
        final cle = GlobalKey();
        final jeu =
            await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);

        Future<void> photo(String nom) async {
          if (Platform.environment['CAPTURES'] != null) {
            await capturer(tester, cle, '$nom-${taille.width.round()}');
          }
        }

        expect(find.text('Produire').hitTestable(), findsOneWidget);
        await ouvrirMenu(tester, ProductionBonusCard.title);
        expect(find.textContaining('Fabrication des automates'), findsOneWidget);
        expect(find.text('Produire').hitTestable(), findsOneWidget);
        await photo('production');

        await tester.tap(find.text('Marché'));
        await tester.pump(const Duration(seconds: 1));
        // « Vendus » est retenu par l'unique automate : la demande se lit, carte fermée.
        expect(etat.rates.sold, lessThan(etat.rates.demand));
        final resume = find.textContaining('Demande : ');
        await tester.ensureVisible(resume);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.widget<Text>(resume).data, contains('Commande d’une école'.substring(0, 8)));
        await photo('marche-ferme');
        await ouvrirMenu(tester, SalesBonusCard.title);
        final bonus = find.textContaining('${etat.event!.title}, encore ');
        expect(bonus, findsOneWidget);
        await tester.ensureVisible(bonus);
        await tester.pump(const Duration(milliseconds: 300));
        await photo('marche-ouvert');
        expect(tester.takeException(), isNull);
        await jeu.fermer(tester);
      });
    }
  });
}
