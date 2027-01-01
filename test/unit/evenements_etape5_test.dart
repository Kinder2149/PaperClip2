// Conversation et progression (3.1.0), étape 5 « Événements » (D12) :
// un groupe par critère visible.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/camille_events.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/widgets/story/story_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_etape2_test.dart' show capturer;
import 'ecran_principal.dart';
import 'histoire_etape4_test.dart' show contraste, metalRestant, passer;
import 'rythme_etape5_test.dart' show fermerEtRouvrir, nouvelleHorloge, rattraper;
import 'simulateur.dart';

/// Partie sans rien en attente dans l'histoire, au métal et à l'argent suffisants.
Future<GameState> partie(HorlogeSimulee horloge,
    {int niveau = 20, int automates = 20, int graine = 1, double metal = 100}) async {
  final etat = GameState(clock: horloge, random: Random(graine));
  await etat.createNewEnterprise('Usine Test');
  monterAuNiveau(etat, niveau);
  etat.playerManager
    ..updateAutoclippers(automates)
    ..updateMoney(100000)
    ..updateMetal(etat.playerManager.maxMetalStorage / 2);
  metalRestant(etat, metal);
  return etat;
}

/// Joue, sans manquer de métal. L'horloge avance avec le jeu.
void jouer(GameState etat, HorlogeSimulee horloge, int secondes) {
  for (var s = 0; s < secondes; s++) {
    horloge.avancer(const Duration(seconds: 1));
    if (etat.playerManager.metal < 1000) {
      etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage / 2);
    }
    etat.tick(elapsedSeconds: 1);
  }
}

List<ChatMessage> annonces(GameState etat) =>
    [for (final m in etat.conversation) if (m.title != null) m];

CamilleEvent evenement(String id) => camilleEvents.firstWhere((e) => e.id == id);

/// Place la partie juste avant un événement, le dernier ayant été [apres].
void bientot(GameState etat, {String? apres}) {
  final photo = etat.toSnapshot();
  photo.core['events'] = {'current': null, 'until': null, 'wait': 0.5, 'last': apres};
  etat.applySnapshot(photo);
}

/// Une partie où [id] vient de commencer : on retire tant qu'un autre sort.
Future<GameState> avec(String id, HorlogeSimulee horloge,
    {double metal = 100, void Function(GameState)? avant, void Function(GameState)? juste}) async {
  for (var graine = 0; graine < 400; graine++) {
    final etat = await partie(horloge, graine: graine, metal: metal);
    avant?.call(etat);
    bientot(etat, apres: evenement(id).good ? 'coupure' : 'ecole');
    // L'histoire laisse lire son dernier message avant l'annonce.
    for (var s = 0; s < 9; s++) {
      etat.isStoryHidden = false;
      horloge.avancer(const Duration(seconds: 1));
      if (annonces(etat).isEmpty) juste?.call(etat);
      etat.tick(elapsedSeconds: 1);
    }
    juste?.call(etat);
    horloge.avancer(const Duration(seconds: 1));
    etat.tick(elapsedSeconds: 1);
    if (annonces(etat).lastOrNull?.title == evenement(id).title) return etat;
    etat.dispose();
  }
  throw StateError('$id ne sort jamais');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Chaque événement arrive par un message de Camille, avec effet et durée', () {
    for (final e in camilleEvents) {
      test(e.title, () async {
        final horloge = nouvelleHorloge();
        final etat = await avec(e.id, horloge,
            metal: e.id == 'ferraille' ? 70 : 100,
            avant: (p) {
              if (e.id == 'presse') p.setSellPrice(GameConstants.MAX_PRICE);
            },
            juste: (p) {
              if (e.id == 'donateur') p.playerManager.updateMoney(1);
            });
        final message = annonces(etat).single;
        expect(message, same(etat.conversation.last));
        expect(message.from, Speaker.camille);
        expect(e.texts, contains(message.text));
        expect((message.auto, message.good, message.level),
            (false, e.good, etat.levelSystem.level));
        if (e.duration == Duration.zero) {
          expect(message.until, isNull);
          expect(message.effect, endsWith('une seule fois'));
          expect(etat.event, isNull);
        } else {
          expect(message.effect, e.effect);
          expect(etat.eventLeft(message.until), e.duration);
        }
        etat.dispose();
      });
    }

    test('les effets écrits sont ceux appliqués, et les durées sont de 2 à 3 minutes', () {
      expect(camilleEvents, hasLength(12));
      expect(camilleEvents.map((e) => e.id).toSet(), hasLength(12));
      for (final e in camilleEvents.where((e) => e.duration > Duration.zero)) {
        expect(e.duration.inMinutes, inInclusiveRange(2, 3));
        final ecart = ((e.factor - 1) * 100).round();
        expect(e.effect,
            e.id == 'video' ? 'Demande doublée' : endsWith('${ecart > 0 ? '+' : '−'}${ecart.abs()} %'));
      }
      expect(evenement('video').factor, 2);
    });

    test('conditions du tableau', () {
      const base = (
        level: 5,
        automates: 0,
        producing: true,
        selling: true,
        metalPercent: 100.0,
        price: 0.25,
        competitor: 0.30,
        money: 1000.0,
        gift: 20.0,
        bill: 10.0,
        scrap: 100.0,
        scrapRoom: 100.0,
        solid: true,
      );
      EventFacts faits({int? niveau, int? automates, double? terre, double? prix, double? argent}) => (
            level: niveau ?? base.level,
            automates: automates ?? base.automates,
            producing: true,
            selling: true,
            metalPercent: terre ?? base.metalPercent,
            price: prix ?? base.price,
            competitor: base.competitor,
            money: argent ?? base.money,
            gift: base.gift,
            bill: base.bill,
            scrap: base.scrap,
            scrapRoom: base.scrapRoom,
            solid: true,
          );
      Set<String> possibles(EventFacts f) =>
          {for (final e in camilleEvents) if (e.when(f)) e.id};
      expect(possibles(faits()), {'ecole', 'promotion'});
      expect(possibles(faits(argent: 5)), {'ecole', 'promotion', 'donateur'});
      expect(possibles(faits(automates: 5)), {'ecole', 'promotion', 'technicien'});
      expect(possibles(faits(automates: 8)), {'ecole', 'promotion', 'technicien', 'coupure'});
      expect(possibles(faits(niveau: 8)),
          {'ecole', 'promotion', 'metal_cher', 'facture', 'concurrent'});
      expect(possibles(faits(niveau: 10)),
          {'ecole', 'promotion', 'metal_cher', 'facture', 'concurrent', 'video', 'attaque'});
      expect(possibles(faits(terre: 74)), {'ecole', 'promotion', 'ferraille'});
      expect(possibles(faits(terre: 49)), {'ecole', 'promotion', 'ferraille', 'presse'});
      expect(possibles(faits(prix: 0.45)), {'ecole', 'promotion', 'presse'});
      final facture = evenement('facture').weight!;
      expect(facture(faits(automates: 60)), greaterThan(facture(faits(automates: 8))));
    });

    test('sous 18 % de métal : en réponse automatique', () async {
      final horloge = nouvelleHorloge();
      final etat = await partie(horloge, metal: 15);
      jouer(etat, horloge, 200);
      bientot(etat);
      jouer(etat, horloge, 30);
      final message = annonces(etat).last;
      expect(message.auto, isTrue);
      expect(camilleEvents.map((e) => e.autoText), contains(message.text));
      etat.dispose();
    });
  });

  group('L\'effet se voit sur les taux et s\'arrête à l\'heure dite', () {
    for (final (id, taux) in <(String, double Function(GameState))>[
      ('ecole', (p) => p.rates.demand),
      ('video', (p) => p.rates.demand),
      ('attaque', (p) => p.rates.demand),
      ('technicien', (p) => p.rates.made),
      ('coupure', (p) => p.rates.made),
      ('promotion', (p) => p.effectiveMetalUnitPrice / p.marketManager.marketMetalPrice),
      ('metal_cher', (p) => p.effectiveMetalUnitPrice / p.marketManager.marketMetalPrice),
    ]) {
      test(evenement(id).title, () async {
        final e = evenement(id);
        final horloge = nouvelleHorloge();
        var normal = 0.0;
        final etat = await avec(id, horloge, juste: (p) => normal = taux(p));
        expect(taux(etat) / normal, closeTo(e.factor, 0.02));

        // Jusqu'à la dernière seconde, puis plus rien.
        final reste = e.duration.inSeconds;
        jouer(etat, horloge, reste - 1);
        expect(etat.event, same(e));
        final dernier = taux(etat);
        jouer(etat, horloge, 1);
        expect(etat.event, isNull);
        expect(etat.eventLeft(annonces(etat).last.until), isNull);
        expect(dernier / taux(etat), closeTo(e.factor, 0.02));
        etat.dispose();
      });
    }

    test('ce qui est fabriqué et vendu suit les taux', () async {
      final horloge = nouvelleHorloge();
      for (final (id, ventes) in [('coupure', false), ('attaque', true)]) {
        final etat = await avec(id, horloge, avant: (p) => p.playerManager.updatePaperclips(1e7));
        int compte() => ventes
            ? etat.marketManager.totalSalesCount
            : etat.statistics.totalPaperclipsProduced;
        int minute() {
          final avant = compte();
          jouer(etat, horloge, 60);
          return compte() - avant;
        }

        final niveau = etat.levelSystem.level;
        final pendant = minute();
        jouer(etat, horloge, 300);
        if (etat.event == null && etat.levelSystem.level == niveau) {
          expect(pendant / minute(), closeTo(evenement(id).factor, 0.2));
        } else {
          expect(pendant, lessThan(minute()));
        }
        etat.dispose();
      }
    });

    test('le concurrent baisse son prix, donc tes ventes', () async {
      final horloge = nouvelleHorloge();
      var prix = 0.0;
      var demande = 0.0;
      final etat = await avec('concurrent', horloge, juste: (p) {
        prix = p.marketManager.competitorPrice;
        demande = p.rates.demand;
      });
      expect(etat.rates.demand, lessThan(demande));
      jouer(etat, horloge, 1);
      expect(etat.marketManager.competitorPrice, lessThan(prix * 0.95));
      etat.dispose();
    });

    test('dons, factures et ferraille : la somme écrite est la somme reçue', () async {
      final horloge = nouvelleHorloge();
      for (final id in ['donateur', 'facture', 'ferraille']) {
        var argent = 0.0;
        var metal = 0.0;
        var terre = 0.0;
        final etat = await avec(id, horloge, metal: 70, juste: (p) {
          if (id == 'donateur') p.playerManager.updateMoney(1);
          // Ventes et automates arrêtés : seul l'événement change les comptes.
          argent = p.playerManager.money;
          metal = p.playerManager.metal;
          terre = p.marketManager.marketMetalStock;
        });
        final effet = annonces(etat).last.effect!;
        if (id == 'ferraille') {
          final pris = terre - etat.marketManager.marketMetalStock;
          expect(pris, (etat.playerManager.maxMetalStorage * 0.1).floorToDouble());
          expect(effet, startsWith('Métal +${GameFormat.upToOneDecimal(pris)} '));
          expect(etat.playerManager.metal - metal, closeTo(pris, 20));
        } else {
          final gagne = etat.marketManager.lastTickRevenuePerSecond;
          final ecart = etat.playerManager.money - argent - gagne;
          expect(effet, startsWith(
              'Argent ${ecart > 0 ? '+' : '−'}${GameFormat.money(ecart.abs())} '));
          id == 'donateur'
              ? expect(ecart, greaterThanOrEqualTo(20))
              : expect(-ecart, inInclusiveRange(1, argent * 0.1));
        }
        etat.dispose();
      }
    });
  });

  group('Ordre et rythme', () {
    test('avant le niveau 5, rien ; ensuite le premier est un bonus, puis toutes les 5 à 8 minutes',
        () async {
      for (var graine = 0; graine < 12; graine++) {
        final horloge = nouvelleHorloge();
        final etat = await partie(horloge, niveau: 4, automates: 0, graine: graine);
        for (var s = 0; s < 900; s++) {
          horloge.avancer(const Duration(seconds: 1));
          etat.tick(elapsedSeconds: 1);
        }
        expect(annonces(etat), isEmpty);
        monterAuNiveau(etat, 15);
        etat.playerManager.updateAutoclippers(20);
        final debuts = <int>[];
        for (var s = 0; s < 3600; s++) {
          final avant = annonces(etat).length;
          jouer(etat, horloge, 1);
          if (annonces(etat).length > avant) debuts.add(s);
        }
        expect(debuts.first, inInclusiveRange(55, 120));
        for (var i = 1; i < debuts.length; i++) {
          expect(debuts[i] - debuts[i - 1], inInclusiveRange(300, 500));
        }
        final sens = [for (final m in annonces(etat)) m.good!];
        expect(sens.first, isTrue);
        for (var i = 1; i < sens.length; i++) {
          expect(sens[i] || sens[i - 1], isTrue, reason: 'deux malus de suite');
        }
        etat.dispose();
      }
    });

    test('nouvelle version : plus d\'événement en cours, et le premier est de nouveau un bonus',
        () async {
      final horloge = nouvelleHorloge();
      final etat = await avec('metal_cher', horloge);
      etat.restartStory();
      expect(etat.event, isNull);
      expect(etat.toSnapshot().core['events'],
          {'current': null, 'until': null, 'wait': null, 'last': null});
      etat.dispose();
    });
  });

  group('Aucun malus ne bloque une partie', () {
    test('joueur à sec : seulement des bonus', () {
      for (var graine = 0; graine < 200; graine++) {
        final tirage = EventSchedule(Random(graine))
          ..start(evenement('ecole'), DateTime(2027));
        final tire = tirage.pick((
          level: 30,
          automates: 50,
          producing: true,
          selling: true,
          metalPercent: 40,
          price: 0.5,
          competitor: 0.3,
          money: 30,
          gift: 20,
          bill: 3,
          scrap: 10,
          scrapRoom: 0,
          solid: false,
        ));
        expect(tire!.good, isTrue);
      }
    });

    test('parties complètes : rien de bloqué, tous les événements vus, aucun en absence', () {
      final vus = <String>{};
      for (final (joueur, achats) in [
        (Joueur.reference, Achats.auMoinsCher),
        (Joueur.leger, Achats.distrait),
        (Joueur.assidu, Achats.recherchesDAbord),
        (Joueur.tresActif(8), Achats.gourmand),
      ]) {
        var malus = 0;
        var total = 0;
        final jeu = Simulateur(joueur, achats: achats);
        ChatMessage? dernier;
        jeu.etat.addListener(() {
          final m = jeu.etat.conversation.last;
          if (m.title == null || identical(m, dernier)) return;
          if (!m.good!) {
            malus++;
            expect(dernier?.good, isTrue, reason: 'premier, ou deux malus de suite');
            expect(jeu.etat.needsRescueMetal, isFalse);
          }
          dernier = m;
          total++;
          vus.add(m.title!);
        });
        final fin = jeu.jouer();
        // ignore: avoid_print
        print('${joueur.nom} ${achats.name} : ${fin.jours.toStringAsFixed(2)} j, '
            '${lisible(fin.enJeu)} en jeu, $total événements dont $malus malus');
        expect(fin.etapes, contains('pénurie'));
        expect(total, greaterThan(fin.enJeu.inMinutes / 12));
        jeu.etat.dispose();
      }
      expect(vus, {for (final e in camilleEvents) e.title});
    });
  });

  group('Fermer, rouvrir, s\'absenter', () {
    test('rouvrir ne relance ni n\'efface l\'événement', () async {
      final horloge = nouvelleHorloge();
      final etat = await avec('metal_cher', horloge);
      jouer(etat, horloge, 30);
      final relance = await fermerEtRouvrir(etat, horloge, const Duration(seconds: 45));
      expect(relance.event, same(evenement('metal_cher')));
      expect(annonces(relance), hasLength(1));
      expect(relance.eventLeft(), const Duration(seconds: 105));
      expect(relance.eventLeft(annonces(relance).single.until), const Duration(seconds: 105));
      jouer(relance, horloge, 104);
      expect(relance.event, isNotNull);
      jouer(relance, horloge, 1);
      expect(relance.event, isNull);
      expect(annonces(relance), hasLength(1));
      etat.dispose();
      relance.dispose();
    });

    test('un don ne se touche pas deux fois', () async {
      final horloge = nouvelleHorloge();
      final etat = await avec('donateur', horloge,
          juste: (p) => p.playerManager.updateMoney(1));
      final relance = await fermerEtRouvrir(etat, horloge, const Duration(seconds: 1));
      jouer(relance, horloge, 240);
      expect(annonces(relance), hasLength(1));
      etat.dispose();
      relance.dispose();
    });

    test('celui en cours se termine pendant l\'absence, aucun n\'y commence', () async {
      final horloge = nouvelleHorloge();
      final etat = await avec('coupure', horloge);
      final relance = await fermerEtRouvrir(etat, horloge, const Duration(hours: 8));
      expect(relance.event, isNull);
      expect(annonces(relance), hasLength(1));
      jouer(relance, horloge, 29);
      expect(annonces(relance), hasLength(1), reason: 'rien dès l\'ouverture');
      // La plus longue absence possible, au moment où un événement est dû.
      bientot(relance, apres: 'coupure');
      await rattraper(relance, horloge..avancer(const Duration(hours: 12)));
      expect(annonces(relance), hasLength(1));
      etat.dispose();
      relance.dispose();
    });

    test('l\'absence ne subit l\'effet que jusqu\'à son heure de fin', () async {
      Future<int> nuit(bool coupure) async {
        final horloge = nouvelleHorloge();
        final etat = await avec('coupure', horloge);
        final photo = etat.toSnapshot();
        if (!coupure) {
          photo.core['events'] = {'current': null, 'until': null, 'wait': 400.0, 'last': null};
          etat.applySnapshot(photo);
        }
        final avant = etat.statistics.totalPaperclipsProduced;
        etat.markLastActiveAt(horloge.now());
        horloge.avancer(const Duration(minutes: 10));
        await rattraper(etat, horloge);
        final faits = etat.statistics.totalPaperclipsProduced - avant;
        etat.dispose();
        return faits;
      }

      // 30 % de moins pendant 2 minutes sur 10 : 6 %.
      expect(await nuit(true) / await nuit(false), closeTo(0.94, 0.01));
    });

    test('pendant un écran de niveau ou une partie bloquée, il attend', () async {
      final horloge = nouvelleHorloge();
      final etat = await partie(horloge);
      jouer(etat, horloge, 20);
      bientot(etat);
      etat.isStoryHidden = true;
      jouer(etat, horloge, 120);
      expect(annonces(etat), isEmpty);
      etat.isStoryHidden = false;
      jouer(etat, horloge, 12);
      expect(annonces(etat), hasLength(1));
      etat.dispose();
    });

    test('horloge du téléphone reculée : pas d\'événement sans fin', () async {
      final horloge = nouvelleHorloge();
      final etat = await avec('metal_cher', horloge);
      horloge.avancer(const Duration(days: -30));
      etat.tick(elapsedSeconds: 1);
      expect(etat.event, isNull);
      etat.dispose();
    });

    test('partie 3.0.0 ou sauvegarde abîmée : la partie s\'ouvre, le premier est un bonus', () async {
      for (final abime in [null, 'rien', {'current': 'inconnu', 'until': 3, 'wait': 'x', 'last': 1}]) {
        final horloge = nouvelleHorloge();
        final etat = await partie(horloge);
        final json = jsonDecode(jsonEncode(etat.toSnapshot().toJson())) as Map<String, dynamic>;
        abime == null
            ? (json['core'] as Map).remove('events')
            : (json['core'] as Map)['events'] = abime;
        final relance = GameState(clock: horloge, random: Random(3))
          ..applySnapshot(GameSnapshot.fromJson(json));
        jouer(relance, horloge, 500);
        expect(annonces(relance).first.good, isTrue);
        etat.dispose();
        relance.dispose();
      }
    });
  });

  group('À l\'écran', () {
    test('décompte', () {
      for (final (secondes, texte) in [
        (160, '2 min 40'), (180, '3 min'), (65, '1 min 05'), (59, '59 s'), (1, '1 s'),
      ]) {
        expect(GameFormat.countdown(Duration(seconds: secondes)), texte);
      }
      expect(GameFormat.countdown(const Duration(milliseconds: 400)), '1 s');
    });

    test('vert et rouge lisibles à chaque palier de couleurs', () {
      for (var palier = 0; palier <= 5; palier++) {
        final t = GameTone.forMood(palier);
        for (final fond in [t.chatBonus, t.chatMalus]) {
          expect(contraste(t.text, fond), greaterThan(4.5), reason: '$palier');
          expect(contraste(t.textSoft, fond), greaterThan(4.5), reason: '$palier');
        }
      }
    });

    testWidgets('en haut des onglets, chaque annonce tient sans rien déplacer', (tester) async {
      final tropLongs = <String>{};
      for (final taille in const [Size(412, 915), Size(360, 640)]) {
        final horloge = nouvelleHorloge();
        final etat = await partie(horloge);
        final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille);
        jeu.session.stopSession();
        final hauteur = tester.getSize(find.byType(StoryCard)).height;
        for (final e in camilleEvents) {
          for (final auto in [false, true]) {
            for (final texte in auto ? [e.autoText] : e.texts) {
              final histoire = Story();
              for (var i = 0; i < 2; i++) {
                histoire.post(ChatMessage(Speaker.camille, texte,
                    auto: auto,
                    good: e.good,
                    title: e.title,
                    effect: e.effect.isEmpty ? 'Argent −1 234 567,00 € · une seule fois' : e.effect,
                    until: e.effect.isEmpty ? null : DateTime(2020)));
              }
              final photo = etat.toSnapshot();
              photo.core['story'] = histoire.toJson();
              etat.applySnapshot(photo);
              await tester.pump();
              if (tester.getSize(find.byType(StoryCard)).height != hauteur) {
                tropLongs.add('$texte (${taille.width.toInt()})');
              }
              if (!auto) expect(find.text(texte), findsWidgets);
            }
          }
        }
        await jeu.fermer(tester);
      }
      expect(tropLongs, isEmpty);
    });

    testWidgets('décompte, bulles et carte du métal, puis « terminé »', (tester) async {
      for (final (nom, taille, zoom) in const [
        ('412', Size(412, 915), 1.0),
        ('360', Size(360, 640), 1.0),
        ('360x1.3', Size(360, 640), 1.3),
      ]) {
        tester.platformDispatcher.textScaleFactorTestValue = zoom;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final (id, prix) in [
          ('metal_cher', '+50 % pénurie, encore 2 min 40'),
          ('promotion', '−30 % promotion, encore 2 min 40'),
        ]) {
          final horloge = nouvelleHorloge();
          final etat = await avec(id, horloge, metal: 90);
          final cle = GlobalKey();
          final jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: taille, capture: cle);
          jeu.session.stopSession();
          horloge.avancer(const Duration(seconds: 20));
          etat.tick(elapsedSeconds: 1);
          await tester.pump();
          final effet = evenement(id).effect;
          expect(find.textContaining(prix), findsOneWidget);
          expect(find.text('$effet · encore 2 min 40'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await capturer(tester, cle, 'e5_${id}_production_$nom');
          await tester.tap(find.byType(StoryCard));
          await passer(tester, 2);
          expect(find.text(evenement(id).title), findsOneWidget);
          expect(find.text('$effet · encore 2 min 40'), findsOneWidget);
          final bulle = find.ancestor(
              of: find.text(evenement(id).title), matching: find.byType(DecoratedBox)).first;
          final ton = GameTone.forMood(etat.storyMood);
          expect((tester.widget<DecoratedBox>(bulle).decoration as BoxDecoration).color,
              evenement(id).good ? ton.chatBonus : ton.chatMalus);
          await capturer(tester, cle, 'e5_${id}_conversation_$nom');
          horloge.avancer(const Duration(seconds: 160));
          etat.tick(elapsedSeconds: 1);
          await tester.pump();
          expect(find.text('$effet · terminé'), findsOneWidget);
          await tester.pageBack();
          await passer(tester, 2);
          expect(find.textContaining('pénurie, encore'), findsNothing);
          expect(find.textContaining('promotion, encore'), findsNothing);
          await jeu.fermer(tester);
        }
      }
    });
  });
}
