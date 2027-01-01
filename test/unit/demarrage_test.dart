// Démarrage et retour au jeu : la vraie application, les vraies suites d'états
// d'Android et une horloge réglable.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/screens/main_screen.dart';

import 'ecran_principal.dart' show monterAuNiveau;
import 'faux_services.dart';
import 'vraie_application.dart';

enum Reseau { normal, lent, absent }

typedef Gains = ({int trombones, double argent});

const _nuit = Duration(hours: 8);

void main() {
  setUp(() {
    EventManager.instance.notificationStream.value = null;
    VraieApplication.simulerAndroid();
  });

  /// Ni moins que si le jeu avait tourné, ni deux fois.
  void verifierGains(VraieApplication app, int avant, Gains attendu, {Duration absence = _nuit}) {
    expect(app.bilans, hasLength(1), reason: 'un seul bilan');
    final bilan = app.bilans.single;
    expect(bilan.absenceDuration.inMinutes, closeTo(absence.inMinutes, 1));
    expect(bilan.paperclipsProduced, closeTo(attendu.trombones, attendu.trombones * 0.03));
    expect(bilan.moneyEarned, closeTo(attendu.argent, attendu.argent * 0.1));
    expect(app.trombones - avant, closeTo(attendu.trombones, attendu.trombones * 0.03 + 60),
        reason: 'aucun double gain');
  }

  group('Absence de 8 h', () {
    for (final connecte in [false, true]) {
      for (final ferme in [false, true]) {
        for (final reseau in Reseau.values) {
          for (final ancienne in [false, true]) {
            final cas = [
              connecte ? 'connecté' : 'sans compte',
              ferme ? 'application fermée' : 'arrière-plan',
              'réseau ${reseau.name}',
              ancienne ? 'ancienne partie' : 'nouvelle partie',
            ].join(', ');
            testWidgets(cas, (tester) async {
              final compte = await FauxCompte.installer(connecte: connecte);
              final horloge = HorlogeReglable(tester);
              final app = VraieApplication(
                tester,
                horloge: horloge,
                telephone: ancienne
                    ? Telephone.avecAnciennePartie('avance')
                    : await telephoneEnCours(tester, horloge),
              );
              switch (reseau) {
                case Reseau.normal:
                  app.enLigne.delai = const Duration(milliseconds: 300);
                case Reseau.lent:
                  app.enLigne.delai = const Duration(seconds: 25);
                  compte.delaiJeton = const Duration(seconds: 25);
                case Reseau.absent:
                  app.enLigne.enPanne = true;
              }
              await app.lancer(secondes: 15);
              expect(app.ecransDeJeu, 1);
              if (ancienne) {
                expect(app.miseAJour, findsOneWidget);
                equiper(app.etat);
              }
              await app.passer(120);
              final avant = app.trombones;
              final attendu = await siOnEtaitReste(app.etat, _nuit);
              expect(app.bilans, isEmpty);

              await app.etats(Suites.depart);
              if (ferme) await app.tuer();
              horloge.sauter(_nuit);
              if (ferme) {
                await app.lancer(secondes: 15);
              } else {
                await app.etats(Suites.retour);
                await app.passer(3);
              }
              expect(app.ecransDeJeu, 1);

              if (ancienne) {
                // D'abord la mise à jour, toujours là ; puis le bilan.
                expect(app.miseAJour, findsOneWidget);
                expect(app.bilan, findsNothing);
                expect(app.etat.oldGameToAnnounce, isNotNull);
                await app.fermerMiseAJour();
                await app.passer(1);
                expect(app.etat.oldGameToAnnounce, isNull);
              }
              expect(app.bilan, findsOneWidget);
              verifierGains(app, avant, attendu);
              // ignore: avoid_print
              print('GAINS | $cas | ${app.bilans.single.paperclipsProduced.round()} trombones'
                  ' | ${app.bilans.single.moneyEarned.toStringAsFixed(2)} €');
              await app.fermerBilan();
              final reste = app.trombones;
              final vitesse = app.etat.productionManager.currentProductionRatePerSecond;

              // Le service finit par répondre : rien ne se recompte ni ne se perd.
              await app.passer(90);
              expect(app.bilan, findsNothing);
              expect(app.bilans, hasLength(1));
              expect(app.trombones - reste, closeTo(vitesse * 90, vitesse * 15));
              expect(app.ecransDeJeu, 1);
              await app.ranger();
            });
          }
        }
      }
    }
  });

  /// Ouvre une partie en cours sur un téléphone, prête à mesurer.
  Future<VraieApplication> enJeu(
    WidgetTester tester, {
    bool connecte = false,
    void Function(VraieApplication)? avant,
  }) async {
    await FauxCompte.installer(connecte: connecte);
    final horloge = HorlogeReglable(tester);
    final app = VraieApplication(tester,
        horloge: horloge, telephone: await telephoneEnCours(tester, horloge));
    avant?.call(app);
    await app.lancer(secondes: 10);
    expect(app.ecransDeJeu, 1);
    return app;
  }

  group('N1 : toutes les suites d\'états d\'Android', () {
    final suites = {
      'versions récentes': (Suites.depart, Suites.retour),
      'versions plus anciennes': (Suites.departAncien, Suites.retourAncien),
      'retour direct': (Suites.depart, Suites.retourDirect),
    };
    for (final MapEntry(key: nom, value: (depart, retour)) in suites.entries) {
      testWidgets('$nom : 8 h comptées une fois', (tester) async {
        final app = await enJeu(tester);
        final avant = app.trombones;
        final attendu = await siOnEtaitReste(app.etat, _nuit);
        await app.etats(depart);
        app.horloge.sauter(_nuit);
        await app.etats(retour);
        await app.passer(3);
        verifierGains(app, avant, attendu);
        await app.ranger();
      });
    }

    testWidgets('le moteur ne tourne pas en arrière-plan, même si Android le laisse faire',
        (tester) async {
      final app = await enJeu(tester);
      await app.etats(Suites.depart);
      final depart = app.trombones;
      final heure = app.etat.lastActiveAt;
      final attendu = await siOnEtaitReste(app.etat, const Duration(hours: 1));
      await app.passer(3600);
      expect(app.trombones, depart);
      expect(app.etat.lastActiveAt, heure, reason: 'l\'heure du départ ne bouge pas');
      await app.etats(Suites.retour);
      await app.passer(3);
      verifierGains(app, depart, attendu, absence: const Duration(hours: 1));
      await app.ranger();
    });

    testWidgets('volet de notifications ou appel : le jeu continue, sans bilan', (tester) async {
      final app = await enJeu(tester);
      final avant = app.trombones;
      final attendu = await siOnEtaitReste(app.etat, const Duration(minutes: 5));
      await app.etats([AppLifecycleState.inactive]);
      await app.passer(300);
      await app.etats([AppLifecycleState.resumed]);
      await app.passer(2);
      expect(app.bilans, isEmpty);
      expect(app.trombones - avant, closeTo(attendu.trombones, attendu.trombones * 0.03));
      await app.ranger();
    });

    for (final moteurDabord in [false, true]) {
      testWidgets(
          'figé derrière un appel de 8 h, ${moteurDabord ? 'le moteur se réveille avant' : 'le retour arrive avant'}',
          (tester) async {
        final app = await enJeu(tester);
        final avant = app.trombones;
        final attendu = await siOnEtaitReste(app.etat, _nuit);
        await app.etats([AppLifecycleState.inactive]);
        app.horloge.sauter(_nuit);
        if (moteurDabord) await app.passer(2);
        await app.etats([AppLifecycleState.resumed]);
        await app.passer(3);
        verifierGains(app, avant, attendu);
        await app.ranger();
      });
    }

    testWidgets('allers-retours rapides : rien de perdu, rien en double, pas de bilan', (tester) async {
      final app = await enJeu(tester);
      final avant = app.trombones;
      final depart = app.horloge.now();
      final temoin = await siOnEtaitReste(app.etat, const Duration(minutes: 10));
      while (app.horloge.now().difference(depart) < const Duration(minutes: 10)) {
        await app.etats(Suites.depart);
        app.horloge.sauter(const Duration(milliseconds: 700));
        await app.etats(Suites.retour);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(app.bilans, isEmpty);
      expect(app.trombones - avant, closeTo(temoin.trombones, temoin.trombones * 0.03));
      await app.ranger();
    });

    testWidgets('deux absences sans lire le premier bilan : deux bilans, l\'un après l\'autre',
        (tester) async {
      final app = await enJeu(tester);
      for (var i = 0; i < 2; i++) {
        await app.etats(Suites.depart);
        app.horloge.sauter(Duration(hours: i + 1));
        await app.etats(Suites.retour);
        await app.passer(2);
        expect(app.bilan, findsOneWidget, reason: 'un seul à la fois');
      }
      await app.fermerBilan();
      await app.passer(1);
      expect(app.bilan, findsOneWidget);
      await app.fermerBilan();
      await app.passer(2);
      expect(app.bilan, findsNothing);
      expect(app.bilans.map((b) => b.absenceDuration.inHours), [1, 2]);
      await app.ranger();
    });

    testWidgets('processus tué en arrière-plan pendant un envoi lent : tout était enregistré',
        (tester) async {
      final app = await enJeu(tester, connecte: true);
      app.enLigne.delai = const Duration(seconds: 50);
      await app.passer(40);
      // Un envoi est en cours, qui n'aboutira jamais.
      await app.etats(Suites.depart);
      final avant = app.trombones;
      final attendu = await siOnEtaitReste(app.etat, _nuit);
      await app.tuer();
      app.horloge.sauter(_nuit);
      await app.lancer(secondes: 10);
      verifierGains(app, avant, attendu);
      await app.ranger();
    });

    testWidgets('départ pendant le démarrage : comptée une fois, au retour', (tester) async {
      await FauxCompte.installer(connecte: true);
      final horloge = HorlogeReglable(tester);
      final app = VraieApplication(tester,
          horloge: horloge, telephone: await telephoneEnCours(tester, horloge));
      app.enLigne.delai = const Duration(seconds: 25);
      await app.lancer(secondes: 2);
      expect(app.ecransDeJeu, 0);
      await app.etats(Suites.depart);
      await app.passer(20);
      horloge.sauter(_nuit);
      await app.etats(Suites.retour);
      await app.passer(3);
      expect(app.ecransDeJeu, 1);
      expect(app.bilans, hasLength(1));
      expect(app.bilans.single.absenceDuration.inMinutes, closeTo(480, 1));
      await app.ranger();
    });

    testWidgets('absence au menu principal : le bilan attend la reprise', (tester) async {
      final app = await enJeu(tester);
      await app.toucher(find.byIcon(Icons.settings));
      await app.passer(1);
      await app.toucher(find.text('Retour au menu principal'));
      await app.passer(1);
      final avant = app.trombones;
      final attendu = await siOnEtaitReste(app.etat, _nuit);
      await app.etats(Suites.depart);
      app.horloge.sauter(_nuit);
      await app.etats(Suites.retour);
      await app.passer(2);
      expect(app.bilans, isEmpty);
      await app.toucher(find.textContaining('REPRENDRE'));
      await app.passer(3);
      expect(app.ecransDeJeu, 1);
      verifierGains(app, avant, attendu);
      await app.ranger();
    });
  });

  group('N3 : le message de mise à jour', () {
    for (final connecte in [false, true]) {
      testWidgets(
          '${connecte ? 'connecté' : 'sans compte'} : ouvert une fois, lu seulement par un geste',
          (tester) async {
        await FauxCompte.installer(connecte: connecte);
        final app = VraieApplication(tester, telephone: Telephone.avecAnciennePartie('avance'));
        app.enLigne.delai = const Duration(milliseconds: 300);
        await app.lancer(secondes: 60);
        expect(app.ecransDeJeu, 1, reason: 'un seul écran de jeu');
        expect(app.miseAJour, findsOneWidget);
        expect(app.etat.oldGameToAnnounce, isNotNull);

        // Toucher à côté n'est pas l'avoir lu.
        await tester.tapAt(const Offset(5, 5));
        await app.passer(1);
        expect(app.miseAJour, findsOneWidget);

        // Fermée sans l'avoir lu : il revient.
        await app.etats(Suites.depart);
        await app.tuer();
        await app.lancer(secondes: 10);
        expect(app.miseAJour, findsOneWidget);
        // Le bouton « retour » d'Android est aussi un geste.
        await sansTraces(() => tester.binding.handlePopRoute());
        await app.passer(1);
        expect(app.miseAJour, findsNothing);
        expect(app.etat.oldGameToAnnounce, isNull);

        await app.etats(Suites.depart);
        await app.tuer();
        await app.lancer(secondes: 10);
        expect(app.miseAJour, findsNothing);
        await app.ranger();
      });
    }
  });

  group('La version en ligne', () {
    /// Une autre partie, jouée ailleurs et quittée il y a huit heures.
    Future<FauxServiceEnLigne> enLigneDepuisHuitHeures(WidgetTester tester, HorlogeReglable horloge,
        {int? avance}) async {
      final ailleurs = await telephoneEnCours(tester, horloge, avance: avance);
      final service = FauxServiceEnLigne()
        ..recevoirAnciennePartie(instantaneDe(ailleurs), quand: horloge.now());
      horloge.sauter(_nuit);
      return service;
    }

    for (final lent in [false, true]) {
      testWidgets('nouveau téléphone, réseau ${lent ? 'lent' : 'normal'} : la partie en ligne s\'ouvre, '
          'avec son absence', (tester) async {
        final compte = await FauxCompte.installer(connecte: lent);
        final horloge = HorlogeReglable(tester);
        final service = await enLigneDepuisHuitHeures(tester, horloge);
        final app = VraieApplication(tester,
            horloge: horloge, telephone: Telephone(), enLigne: service);
        service.delai = Duration(seconds: lent ? 10 : 1);
        await app.lancer(secondes: 8);
        expect(app.ecransDeJeu, 0);
        expect(find.text('CRÉER MON ENTREPRISE'), findsOneWidget, reason: 'l\'accueil n\'attend pas');
        if (!lent) await sansTraces(() async => compte.connecter());
        await app.passer(40);
        expect(app.ecransDeJeu, 1);
        expect(app.bilans, hasLength(1));
        expect(app.bilans.single.absenceDuration.inMinutes, closeTo(480, 2));
        await app.ranger();
      });
    }

    testWidgets('plus avancée, réponse tardive : elle remplace la partie ouverte, avec son absence',
        (tester) async {
      await FauxCompte.installer(connecte: true);
      final horloge = HorlogeReglable(tester);
      final telephone = await telephoneEnCours(tester, horloge);
      final service = FauxServiceEnLigne()
        ..recevoirAnciennePartie(instantaneDe(telephone)..['stats']['totalPaperclipsProduced'] = 900000,
            quand: DateTime.now().add(const Duration(hours: 1)));
      horloge.sauter(const Duration(hours: 1));
      service.delai = const Duration(seconds: 12);
      final app = VraieApplication(tester, horloge: horloge, telephone: telephone, enLigne: service);
      await app.lancer(secondes: 10);
      expect(app.trombones, lessThan(100000));
      await app.passer(60);
      expect(app.trombones, inInclusiveRange(905000, 909000), reason: 'une heure, pas deux');
      expect(app.ecransDeJeu, 1);
      await app.ranger();
    });

    testWidgets('deux parties différentes : le choix attend le joueur, puis tout s\'ouvre une fois',
        (tester) async {
      await FauxCompte.installer(connecte: true);
      final horloge = HorlogeReglable(tester);
      final telephone = await telephoneEnCours(tester, horloge);
      final service = await enLigneDepuisHuitHeures(tester, horloge, avance: 500000);
      final app = VraieApplication(tester, horloge: horloge, telephone: telephone, enLigne: service);
      service.delai = const Duration(milliseconds: 300);
      await app.lancer(secondes: 60);
      expect(app.choix, findsOneWidget);
      expect(app.ecransDeJeu, 0);
      await app.choisir(enLigne: true);
      await app.passer(5);
      expect(app.choix, findsNothing);
      expect(app.ecransDeJeu, 1);
      expect(app.trombones, greaterThan(500000));
      expect(app.bilans, hasLength(1));
      await app.ranger();
    });
  });

  testWidgets('La musique se coupe en arrière-plan et reprend si elle jouait', (tester) async {
    final app = await enJeu(tester);
    Future<void> allerRetour(bool attendue) async {
      await app.etats([AppLifecycleState.inactive]);
      expect(app.lecteurs.onEntendLaMusique, attendue, reason: 'un volet ne coupe rien');
      await app.etats([AppLifecycleState.hidden, AppLifecycleState.paused]);
      await app.passer(1);
      expect(app.lecteurs.onEntendLaMusique, isFalse);
      await app.etats(Suites.retour);
      await app.passer(1);
      expect(app.lecteurs.onEntendLaMusique, attendue);
    }

    expect(app.lecteurs.onEntendLaMusique, isTrue);
    await allerRetour(true);
    await app.toucher(find.byIcon(Icons.settings));
    await app.passer(1);
    await app.toucher(find.byType(Switch));
    await app.passer(1);
    expect(app.lecteurs.onEntendLaMusique, isFalse);
    await allerRetour(false);
    await app.ranger();
  });

  testWidgets('« Temps de jeu » : ni l\'absence, ni l\'arrière-plan', (tester) async {
    final app = await enJeu(tester);
    final avant = app.etat.statistics.totalGameTimeSec;
    await app.passer(60);
    await app.etats(Suites.depart);
    app.horloge.sauter(_nuit);
    await app.passer(30);
    await app.etats(Suites.retour);
    await app.passer(60);
    expect(app.etat.statistics.totalGameTimeSec - avant, closeTo(120, 3));
    // Le bonus de recommencement ne dépend pas de ce temps : il ne bouge pas.
    ({int quantum, int points}) bonus() {
      final b = app.etat.resetManager.calculatePotentialRewards();
      return (quantum: b.quantum, points: b.innovationPoints);
    }
    final bonusAvant = bonus();
    app.etat.statistics.updateGameTime(8 * 3600);
    expect(bonus(), bonusAvant);
    await app.ranger();
  });

  group('Se déconnecter', () {
    Future<VraieApplication> auProfil(WidgetTester tester) async {
      final app = await enJeu(tester, connecte: true);
      await app.toucher(find.byIcon(Icons.settings));
      await app.passer(1);
      await app.toucher(find.text('Mon Profil'));
      await app.passer(1);
      // Produit depuis la dernière sauvegarde.
      await sansTraces(() async {
        for (var i = 0; i < 500; i++) {
          app.etat.producePaperclip();
        }
      });
      await tester.scrollUntilVisible(find.text('Se déconnecter'), 200,
          scrollable: find.byType(Scrollable).first);
      await app.toucher(find.text('Se déconnecter'));
      return app;
    }

    for (final lent in [false, true]) {
      testWidgets('enregistre d\'abord, service ${lent ? 'muet' : 'normal'}', (tester) async {
        final app = await auProfil(tester);
        if (lent) app.enLigne.delai = const Duration(seconds: 40);
        final trombones = app.trombones;
        await app.toucher(find.text('Déconnexion').last);
        await app.passer(15);
        expect(find.byType(MainScreen, skipOffstage: false), findsNothing);
        expect(find.textContaining('REPRENDRE'), findsOneWidget);
        expect(app.etat.enterpriseId, isNull);
        expect(instantaneDe(app.telephone)['stats']['totalPaperclipsProduced'],
            greaterThanOrEqualTo(trombones));
        final enLigne = app.enLigne.emplacement == null ? null : app.enLigne.trombones;
        if (!lent) expect(enLigne, greaterThanOrEqualTo(trombones));
        // Une réponse tardive n'écrit pas une partie vide à la place.
        await app.passer(120);
        expect(app.enLigne.emplacement == null ? null : app.enLigne.trombones, enLigne);
        expect(app.etat.enterpriseId, isNull);
        await app.ranger();
      });
    }

    testWidgets('sauvegarde impossible : le joueur reste connecté, rien n\'est perdu', (tester) async {
      final app = await auProfil(tester);
      app.telephone.refuse = (cle) => cle.startsWith('save_data_');
      final trombones = app.trombones;
      await app.toucher(find.text('Déconnexion').last);
      await app.passer(3);
      expect(app.trombones, greaterThanOrEqualTo(trombones));
      expect(find.textContaining('REPRENDRE'), findsNothing);
      expect(find.textContaining('pas pu être enregistrée'), findsOneWidget);
      await app.ranger();
    });
  });

  for (final taille in const [Size(360, 640), Size(412, 915)]) {
    testWidgets('L\'ouverture de l\'onglet Améliorations est annoncée en ${taille.width.toInt()}',
        (tester) async {
      await FauxCompte.installer(connecte: false);
      final app = VraieApplication(tester, telephone: Telephone());
      await app.lancer(secondes: 5, taille: taille);
      await sansTraces(() => app.etat.createNewEnterprise('Usine Test'));
      await app.etats(Suites.depart);
      await app.passer(1);
      await app.tuer();
      await app.lancer(secondes: 5, taille: taille);
      monterAuNiveau(app.etat, 6);
      await app.passer(60);
      expect(find.text('Niveau 7'), findsOneWidget);
      monterAuNiveau(app.etat, 7, vu: false);
      var annonce = false, histoire = false;
      for (var i = 0; i < 60; i++) {
        await app.passer(1);
        final premiere = !annonce;
        annonce |= find.text('Les Améliorations sont ouvertes').evaluate().isNotEmpty;
        histoire |= find.textContaining('Je peux m\'améliorer moi-même').evaluate().isNotEmpty;
        if (premiere && annonce) {
          await app.passer(2);
          await app.capturer('ameliorations_${taille.width.toInt()}');
          await tester.tap(find.text('Continuer'));
        }
      }
      expect((annonce, histoire), (true, true));
      expect(find.text('Améliorations'), findsOneWidget);
      await app.capturer('ameliorations_apres_${taille.width.toInt()}');
      await app.ranger();
    });

    testWidgets('Mise à jour puis « Bon retour », entiers en ${taille.width.toInt()}', (tester) async {
      await FauxCompte.installer(connecte: false);
      final app = VraieApplication(tester, telephone: Telephone.avecAnciennePartie('avance'));
      await app.lancer(secondes: 5, taille: taille);
      await app.capturer('mise_a_jour_${taille.width.toInt()}');
      await app.fermerMiseAJour();
      await app.passer(1);
      equiper(app.etat);
      await app.etats(Suites.depart);
      app.horloge.sauter(_nuit);
      await app.etats(Suites.retour);
      await app.passer(2);
      expect(app.bilan, findsOneWidget);
      await app.capturer('bilan_${taille.width.toInt()}');
      expect(tester.takeException(), isNull);
      await app.ranger();
    });
  }
}
