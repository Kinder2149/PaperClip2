// Deux téléphones, un seul compte : aucune partie en ligne n'est remplacée sans
// le choix du joueur, et ce qui a été fait sur l'un se retrouve sur l'autre. La
// vraie application, sur un service de remplacement.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';

import 'faux_services.dart';
import 'vraie_application.dart';

final _jeu = GamePersistenceOrchestrator.instance;

String idDe(Telephone telephone) => instantaneDe(telephone)['metadata']['enterpriseId'] as String;
int trombonesDe(Telephone telephone) =>
    (instantaneDe(telephone)['stats']['totalPaperclipsProduced'] as num).toInt();

void main() {
  setUp(() {
    EventManager.instance.notificationStream.value = null;
    VraieApplication.simulerAndroid();
  });

  /// Le joueur joue, et le jeu enregistre comme à chaque achat ou départ.
  Future<void> jouer(VraieApplication app, {int fois = 4}) async {
    for (var i = 0; i < fois; i++) {
      await sansTraces(() => _jeu.requestManualSave(app.etat));
      await app.passer(5);
    }
  }

  /// Le téléphone A a déjà mis sa partie en ligne ; B a la sienne.
  Future<(VraieApplication, FauxCompte, String)> deuxEntreprises(
    WidgetTester tester, {
    required int avanceA,
    bool connecte = false,
  }) async {
    final compte = await FauxCompte.installer(connecte: connecte);
    final horloge = HorlogeReglable(tester);
    final a = await telephoneEnCours(tester, horloge, avance: avanceA);
    final service = FauxServiceEnLigne()
      ..recevoirAnciennePartie(instantaneDe(a), quand: horloge.now())
      ..delai = const Duration(seconds: 1);
    service.recues.clear();
    final b = await telephoneEnCours(tester, horloge, avance: 5000);
    final app = VraieApplication(tester, horloge: horloge, telephone: b, enLigne: service);
    return (app, compte, idDe(a));
  }

  /// Rien n'a touché à la partie de A, et B continue d'enregistrer chez lui.
  void rienDePerdu(VraieApplication app, String idA, int avanceA) {
    expect(app.enLigne.recues, isEmpty, reason: 'aucun envoi sans réponse');
    expect(app.enLigne.entreprise, idA);
    expect(app.enLigne.trombones, avanceA);
  }

  group('Se connecter en pleine partie, compte ayant déjà une autre entreprise', () {
    for (final avanceA in [300, 900000]) {
      for (final enLigne in [false, true]) {
        testWidgets(
            'en ligne ${avanceA < 5000 ? 'moins' : 'plus'} avancée : question, fermeture, question, '
            'puis celle ${enLigne ? 'en ligne' : 'du téléphone'} s\'ouvre', (tester) async {
          final (app, compte, idA) = await deuxEntreprises(tester, avanceA: avanceA);
          await app.lancer(secondes: 10);
          final idB = app.etat.enterpriseId!;
          expect(idB, isNot(idA));
          app.enLigne.delai = const Duration(seconds: 8);
          await sansTraces(() async => compte.connecter());
          // La comparaison n'est pas finie : le jeu enregistre, rien ne part.
          await jouer(app, fois: 2);
          rienDePerdu(app, idA, avanceA);
          app.enLigne.delai = const Duration(seconds: 1);
          await app.passer(20);
          expect(app.choix, findsOneWidget);
          expect(find.text('Deux parties trouvées'), findsOneWidget);

          // Pas de réponse : la sauvegarde du téléphone, elle, continue.
          final avant = trombonesDe(app.telephone);
          await jouer(app);
          expect(trombonesDe(app.telephone), greaterThan(avant));
          rienDePerdu(app, idA, avanceA);

          for (final reseau in [1, 15]) {
            await app.etats(Suites.depart);
            await app.tuer();
            app.enLigne.delai = Duration(seconds: reseau);
            await app.lancer(secondes: 60);
            expect(app.choix, findsOneWidget, reason: 'toujours proposées, réseau $reseau s');
            expect(idDe(app.telephone), idB);
            rienDePerdu(app, idA, avanceA);
          }

          app.enLigne.delai = const Duration(seconds: 1);
          await app.choisir(enLigne: enLigne);
          await app.passer(10);
          expect(app.choix, findsNothing);
          expect(app.ecransDeJeu, 1);
          expect(app.etat.enterpriseId, enLigne ? idA : idB);
          final choisie = enLigne ? avanceA : 5000;
          expect(app.trombones, inInclusiveRange(choisie, choisie + 5000));
          await jouer(app);
          expect(app.choix, findsNothing);
          expect(app.enLigne.entreprise, enLigne ? idA : idB, reason: 'la sauvegarde en ligne reprend');
          expect(app.enLigne.recues, isNotEmpty);
          expect(app.enLigne.trombones, closeTo(app.trombones, 200));

          await app.etats(Suites.depart);
          await app.tuer();
          await app.lancer(secondes: 15);
          expect(app.choix, findsNothing, reason: 'une seule réponse suffit');
          expect(app.etat.enterpriseId, enLigne ? idA : idB);
          await app.ranger();
        });
      }
    }

    testWidgets('service en panne à la connexion : la question vient quand il répond', (tester) async {
      final (app, compte, idA) = await deuxEntreprises(tester, avanceA: 300);
      await app.lancer(secondes: 10);
      app.enLigne.enPanne = true;
      await sansTraces(() async => compte.connecter());
      await app.passer(5);
      await jouer(app);
      expect(app.choix, findsNothing);
      app.enLigne.enPanne = false;
      await jouer(app);
      expect(app.choix, findsOneWidget);
      rienDePerdu(app, idA, 300);
      await app.ranger();
    });

    testWidgets('choix reporté faute d\'écran : aucun envoi, et la question revient', (tester) async {
      final (app, _, idA) = await deuxEntreprises(tester, avanceA: 300, connecte: true);
      app.enLigne.delai = null;
      final etat = (await tester.runAsync(() => sansTraces(() async {
        app.telephone.ouvrir();
        _jeu.setCloudPort(app.enLigne);
        final etat = GameState();
        await _jeu.loadGameById(etat, idDe(app.telephone));
        await _jeu.onPlayerConnected(playerId: 'compte-test', state: etat);
        await _jeu.requestManualSave(etat);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await _jeu.pushCloudById(
            enterpriseId: etat.enterpriseId!, state: etat, uid: 'compte-test', reason: 'sign_out');
        return etat;
      })))!;
      rienDePerdu(app, idA, 300);
      etat.dispose();
      await app.lancer(secondes: 10);
      expect(app.choix, findsOneWidget);
      rienDePerdu(app, idA, 300);
      await app.ranger();
    });
  });

  testWidgets('Même entreprise, avance et date contraires : sans réponse, la question reste après fermeture',
      (tester) async {
    await FauxCompte.installer(connecte: true);
    final horloge = HorlogeReglable(tester);
    final b = await telephoneEnCours(tester, horloge, avance: 5000);
    final service = FauxServiceEnLigne()
      ..recevoirAnciennePartie(instantaneDe(b)..['stats']['totalPaperclipsProduced'] = 300,
          quand: DateTime.now().add(const Duration(hours: 1)));
    service.recues.clear();
    final app = VraieApplication(tester, horloge: horloge, telephone: b, enLigne: service);
    await app.lancer(secondes: 10);
    expect(app.choix, findsOneWidget);
    await app.tuer();
    // Réseau lent : la partie du téléphone s'ouvre et se redate avant la réponse.
    service.delai = const Duration(seconds: 10);
    await app.lancer(secondes: 15);
    await jouer(app);
    expect(app.choix, findsOneWidget);
    expect(service.recues, isEmpty);
    expect(service.trombones, 300);
    service.delai = null;
    await app.choisir(enLigne: false);
    await app.passer(5);
    await jouer(app);
    expect(service.trombones, greaterThanOrEqualTo(5000));
    await app.tuer();
    await app.lancer(secondes: 10);
    expect(app.choix, findsNothing);
    await app.ranger();
  });

  testWidgets('A continue pendant que B réfléchit : B reprend la dernière version en ligne', (tester) async {
    final (app, _, idA) = await deuxEntreprises(tester, avanceA: 300, connecte: true);
    await app.lancer(secondes: 10);
    expect(app.choix, findsOneWidget);
    final suite = Map<String, dynamic>.from(app.enLigne.emplacement!)
      ..['stats'] = {...app.enLigne.emplacement!['stats'] as Map, 'totalPaperclipsProduced': 70000};
    app.enLigne.recevoirAnciennePartie(suite);
    await app.choisir(enLigne: true);
    await app.passer(10);
    expect(app.etat.enterpriseId, idA);
    expect(app.trombones, greaterThanOrEqualTo(70000));
    await app.ranger();
  });

  testWidgets('Réseau coupé au moment de la réponse : les deux parties restent, la question revient',
      (tester) async {
    for (final enLigne in [false, true]) {
      final (app, _, idA) = await deuxEntreprises(tester, avanceA: 300, connecte: true);
      await app.lancer(secondes: 10);
      app.enLigne.enPanne = true;
      await app.choisir(enLigne: enLigne);
      await app.passer(10);
      expect(app.ecransDeJeu, 1, reason: 'le jeu s\'ouvre quand même');
      rienDePerdu(app, idA, 300);
      app.enLigne.enPanne = false;
      await jouer(app);
      expect(app.choix, findsOneWidget);
      rienDePerdu(app, idA, 300);
      await app.ranger();
    }
  });

  testWidgets('A change d\'entreprise pendant que B joue : B pose la question, sans rien écraser',
      (tester) async {
    await FauxCompte.installer(connecte: true);
    final horloge = HorlogeReglable(tester);
    final app = VraieApplication(tester,
        horloge: horloge, telephone: await telephoneEnCours(tester, horloge, avance: 5000));
    await app.lancer(secondes: 10);
    await jouer(app);
    expect(app.enLigne.entreprise, app.etat.enterpriseId);

    final actif = app.telephone;
    final a = await telephoneEnCours(tester, horloge, avance: 300);
    // Fabriquer le téléphone A a fermé le jeu de B : il se rouvre, hors réseau.
    await app.tuer();
    app.enLigne.enPanne = true;
    await app.lancer(secondes: 10);
    expect(app.telephone, same(actif));
    app.enLigne.enPanne = false;
    await jouer(app);
    expect(app.choix, findsNothing);
    app.enLigne
      ..emplacement = null
      ..recevoirAnciennePartie(instantaneDe(a))
      ..recues.clear();
    await jouer(app);
    expect(app.choix, findsOneWidget);
    rienDePerdu(app, idDe(a), 300);
    await app.ranger();
  });

  testWidgets('Créer une autre entreprise n\'efface pas celle, inconnue ici, qui est en ligne',
      (tester) async {
    final (app, _, idA) = await deuxEntreprises(tester, avanceA: 300, connecte: true);
    app.enLigne.enPanne = true;
    await app.lancer(secondes: 15);
    await app.toucher(find.byIcon(Icons.settings));
    await app.passer(1);
    await app.toucher(find.text('Retour au menu principal'));
    await app.passer(1);
    app.enLigne.enPanne = false;
    await app.toucher(find.text('Créer une autre entreprise'));
    await sansTraces(() => tester.enterText(find.byType(TextField), 'Usine Deux'));
    await tester.ensureVisible(find.text('CRÉER MON ENTREPRISE'));
    await app.toucher(find.text('CRÉER MON ENTREPRISE'));
    await app.toucher(find.text('Remplacer'));
    await app.passer(5);
    // Rien n'a encore été joué dans la nouvelle : celle en ligne revient.
    expect(app.enLigne.entreprise, idA);
    expect(app.enLigne.trombones, 300);
    expect(app.etat.enterpriseId, idA);
    await app.ranger();
  });

  group('Un seul téléphone : jamais de question, toujours une sauvegarde en ligne', () {
    testWidgets('compte neuf relié en pleine partie, pannes et fermetures', (tester) async {
      final compte = await FauxCompte.installer();
      final horloge = HorlogeReglable(tester);
      final app = VraieApplication(tester,
          horloge: horloge, telephone: await telephoneEnCours(tester, horloge, avance: 5000));
      app.enLigne.delai = const Duration(seconds: 2);
      await app.lancer(secondes: 10);
      await sansTraces(() async => compte.connecter());
      await app.passer(5);
      Future<void> aJour(String quand) async {
        await jouer(app);
        expect(app.choix, findsNothing, reason: quand);
        expect(app.enLigne.emplacement, isNotNull, reason: quand);
        expect(app.enLigne.entreprise, app.etat.enterpriseId, reason: quand);
        expect(app.enLigne.trombones, closeTo(app.trombones, 200), reason: quand);
      }

      await aJour('après la connexion');
      for (final panne in [false, true, false, true]) {
        await app.etats(Suites.depart);
        await app.tuer();
        horloge.sauter(const Duration(hours: 1));
        app.enLigne.enPanne = panne;
        await app.lancer(secondes: 15);
        final envois = app.enLigne.envois;
        if (panne) {
          await jouer(app);
          expect(app.enLigne.envois, envois);
          app.enLigne.enPanne = false;
        }
        await aJour('réouverture${panne ? ' hors réseau, puis réseau' : ''}');
      }

      // Déconnexion, jeu sans compte, puis reconnexion.
      await sansTraces(compte.signOut);
      await jouer(app);
      await sansTraces(() async => compte.connecter());
      await app.passer(5);
      await aJour('reconnexion');
      await app.ranger();
    });

    testWidgets('première lecture en échec, compte vide : l\'envoi reprend', (tester) async {
      await FauxCompte.installer(connecte: true);
      final horloge = HorlogeReglable(tester);
      final app = VraieApplication(tester,
          horloge: horloge, telephone: await telephoneEnCours(tester, horloge, avance: 5000));
      app.enLigne.enPanne = true;
      await app.lancer(secondes: 15);
      await jouer(app);
      expect(app.enLigne.emplacement, isNull);
      app.enLigne.enPanne = false;
      await jouer(app);
      expect(app.choix, findsNothing);
      expect(app.enLigne.trombones, greaterThanOrEqualTo(5000));
      await app.ranger();
    });
  });

  // ---------------------------------------------------------------------------
  // Étape 2 : la même entreprise, continuée sur un autre téléphone.
  // B est la vraie application ; A, l'autre téléphone, agit entre-temps.
  // ---------------------------------------------------------------------------

  /// A ouvre la partie en ligne, y joue, la renvoie, puis se ferme. Le retour :
  /// ce qu'elle contient alors.
  Future<GameState> surA(VraieApplication app, void Function(GameState a) jouer) async =>
      (await app.tester.runAsync(() => sansTraces(() async {
            final a = GameState(clock: app.horloge);
            final enLigne = GameSnapshot.fromJson(app.enLigne.emplacement!);
            a.applyLoadedGameDataWithoutSnapshot('Usine Test', {});
            a.applySnapshot(enLigne);
            await a.finishLoadGameAfterSnapshot('Usine Test', {});
            jouer(a);
            app.enLigne.recevoirAnciennePartie(a.toSnapshot().toJson());
            addTearDown(a.dispose);
            return a;
          })))!;

  void acheter(GameState etat) {
    final avant = etat.playerManager.autoClipperCount;
    etat.playerManager.updateMoney(etat.effectiveAutoclipperCost);
    etat.buyAutoclipper();
    expect(etat.playerManager.autoClipperCount, avant + 1);
  }

  int automates(GameState etat) => etat.playerManager.autoClipperCount;

  /// B connecté, sa partie ouverte et déjà en ligne.
  Future<VraieApplication> surB(WidgetTester tester, {Duration? delai}) async {
    await FauxCompte.installer(connecte: true);
    final horloge = HorlogeReglable(tester);
    final app = VraieApplication(tester,
        horloge: horloge, telephone: await telephoneEnCours(tester, horloge, avance: 5000));
    app.enLigne.delai = const Duration(milliseconds: 300);
    await app.lancer(secondes: 10);
    expect(app.ecransDeJeu, 1);
    await app.passer(20);
    app.enLigne.delai = delai ?? app.enLigne.delai;
    return app;
  }

  Future<void> quitter(VraieApplication app, {bool fermer = false}) async {
    await app.etats(Suites.depart);
    await app.passer(5);
    if (fermer) await app.tuer();
  }

  Future<void> revenir(VraieApplication app, {bool ferme = false, int secondes = 5}) async {
    if (ferme) return app.lancer(secondes: secondes);
    await app.etats(Suites.retour);
    await app.passer(secondes);
  }

  group('Achat sur A, retour sur B', () {
    for (final ferme in [false, true]) {
      // Court, lent, et plus long que la patience du jeu.
      for (final reseau in [300, 1500, 8000]) {
        testWidgets(
            'B ${ferme ? 'fermé' : 'resté ouvert'}, réseau $reseau ms : l\'achat est là, sans question, '
            'absence comptée une fois', (tester) async {
          final app = await surB(tester);
          await quitter(app, fermer: ferme);
          final trombones = app.enLigne.trombones;
          final a = await surA(app, acheter);
          expect(app.enLigne.trombones, trombones, reason: 'aucun nouveau trombone');
          final attendu = await siOnEtaitReste(a, const Duration(hours: 1));

          app.horloge.sauter(const Duration(hours: 1));
          app.enLigne.delai = Duration(milliseconds: reseau);
          final debut = app.horloge.now();
          await revenir(app, ferme: ferme, secondes: reseau == 8000 ? 40 : 8);
          final depuis = app.horloge.now().difference(debut).inSeconds;
          expect(app.choix, findsNothing);
          expect(automates(app.etat), automates(a), reason: 'l\'achat de A');
          expect(app.etat.playerManager.autoClipperCount, 2);
          final vitesse = app.etat.productionManager.currentProductionRatePerSecond;
          expect(app.trombones - trombones,
              closeTo(attendu.trombones + depuis * vitesse, attendu.trombones * 0.03 + 30),
              reason: 'une heure, pas deux, pas zéro');
          if (reseau == 300) {
            expect(app.bilans, hasLength(1));
            expect(app.bilans.single.paperclipsProduced,
                closeTo(attendu.trombones, attendu.trombones * 0.03));
          }

          // Et il y reste, sur le téléphone comme en ligne.
          app.enLigne.delai = null;
          for (var i = 0; i < 3; i++) {
            await jouer(app, fois: 2);
            await quitter(app, fermer: true);
            await app.lancer(secondes: 10);
            expect(app.choix, findsNothing);
            expect(automates(app.etat), 2);
          }
          expect(app.enLigne.emplacement!['core']['playerManager']['autoClipperCount'], 2);
          expect(app.enLigne.trombones, closeTo(app.trombones, 200));
          await app.ranger();
        });
      }
    }

    testWidgets('plusieurs allers-retours entre les deux, sans jamais de question', (tester) async {
      final app = await surB(tester);
      for (var tour = 1; tour <= 4; tour++) {
        await quitter(app, fermer: tour == 3);
        await surA(app, acheter);
        app.horloge.sauter(const Duration(minutes: 10));
        await revenir(app, ferme: tour == 3, secondes: 8);
        expect(app.choix, findsNothing, reason: 'tour $tour');
        expect(automates(app.etat), 2 * tour, reason: 'tour $tour');
        // B achète à son tour.
        await sansTraces(() async => acheter(app.etat));
        await jouer(app, fois: 1);
      }
      await app.ranger();
    });

    testWidgets('les heures des deux téléphones ne comptent pas', (tester) async {
      for (final decalage in [const Duration(hours: -5), const Duration(hours: 5)]) {
        final app = await surB(tester);
        await quitter(app);
        await surA(app, acheter);
        // A écrit ses propres dates, fausses.
        app.enLigne.metadata['lastModified'] =
            DateTime.now().toUtc().add(decalage).toIso8601String();
        await revenir(app);
        expect(app.choix, findsNothing, reason: '$decalage');
        expect(automates(app.etat), 2, reason: '$decalage');
        await app.ranger();
      }
    });

    testWidgets('le joueur agit sur B avant une réponse lente : rien n\'est effacé, la question vient',
        (tester) async {
      final app = await surB(tester);
      await quitter(app);
      await surA(app, acheter);
      app.enLigne.delai = const Duration(seconds: 10);
      await revenir(app);
      expect(app.choix, findsNothing);
      await sansTraces(() async => app.etat.setSellPrice(0.31));
      await app.passer(10);
      expect(app.choix, findsOneWidget);
      expect(app.enLigne.trombones, lessThanOrEqualTo(app.trombones));
      await app.ranger();
    });

    testWidgets('première ouverture après la mise à jour, à trombones égaux : la plus récente gagne',
        (tester) async {
      for (final lent in [false, true]) {
        final app = await surB(tester);
        await quitter(app, fermer: true);
        app.telephone.oublierReperes();
        await surA(app, acheter);
        app.enLigne.delai = Duration(seconds: lent ? 8 : 0);
        await app.lancer(secondes: 30);
        expect(app.choix, findsNothing, reason: 'lent : $lent');
        expect(automates(app.etat), 2, reason: 'lent : $lent');
        await app.ranger();
      }
    });
  });

  group('B a joué hors connexion pendant que A jouait : la question est posée', () {
    for (final ferme in [false, true]) {
      for (final enLigne in [false, true]) {
        testWidgets(
            'B ${ferme ? 'fermé puis rouvert' : 'resté ouvert'}, le joueur garde celle '
            '${enLigne ? 'en ligne' : 'du téléphone'}', (tester) async {
          final app = await surB(tester);
          app.enLigne.enPanne = true;
          await sansTraces(() async => app.etat.setSellPrice(0.31));
          await jouer(app);
          await quitter(app, fermer: ferme);
          final surLeTelephone = trombonesDe(app.telephone);
          app.enLigne.enPanne = false;
          await surA(app, acheter);
          app.enLigne.recues.clear();
          app.horloge.sauter(const Duration(hours: 1));
          await revenir(app, ferme: ferme, secondes: 10);
          expect(app.choix, findsOneWidget);
          expect(app.enLigne.recues, isEmpty);
          expect(app.enLigne.emplacement!['core']['playerManager']['autoClipperCount'], 2);
          expect(trombonesDe(app.telephone), greaterThanOrEqualTo(surLeTelephone));
          expect(app.bilans, isEmpty, reason: 'l\'absence attend le choix');

          await app.choisir(enLigne: enLigne);
          await app.passer(8);
          expect(app.choix, findsNothing);
          expect(automates(app.etat), enLigne ? 2 : 1);
          expect(app.etat.playerManager.sellPrice, enLigne ? isNot(0.31) : 0.31);
          expect(app.bilans, hasLength(1));
          expect(app.bilans.single.absenceDuration.inMinutes, closeTo(60, 1));
          await app.fermerBilan();
          await jouer(app);
          await quitter(app, fermer: true);
          await app.lancer(secondes: 10);
          expect(app.choix, findsNothing, reason: 'une seule réponse suffit');
          expect(automates(app.etat), enLigne ? 2 : 1);
          expect(app.enLigne.emplacement!['core']['playerManager']['autoClipperCount'], enLigne ? 2 : 1);
          await app.ranger();
        });
      }
    }

    testWidgets('le réseau revient sans quitter le jeu, même sans un geste : la question vient',
        (tester) async {
      final app = await surB(tester);
      app.enLigne.enPanne = true;
      await quitter(app);
      await revenir(app);
      await app.passer(60);
      app.enLigne.enPanne = false;
      await surA(app, acheter);
      await jouer(app, fois: 2);
      expect(app.choix, findsOneWidget);
      await app.ranger();
    });

    testWidgets('les deux ouverts en même temps : question en pleine partie, rien de perdu',
        (tester) async {
      final app = await surB(tester);
      await app.passer(200);
      await surA(app, acheter);
      await jouer(app, fois: 1);
      expect(app.choix, findsOneWidget);
      final avant = app.trombones;
      await app.passer(20);
      await quitter(app);
      app.horloge.sauter(const Duration(minutes: 30));
      await revenir(app);
      expect(app.choix, findsOneWidget, reason: 'toujours une seule question');
      await app.choisir(enLigne: false);
      await app.passer(5);
      expect(app.trombones, greaterThan(avant));
      expect(automates(app.etat), 1);
      expect(app.bilans, hasLength(1));
      await jouer(app);
      expect(app.choix, findsNothing);
      expect(app.enLigne.trombones, closeTo(app.trombones, 200));
      await app.ranger();
    });
  });

  group('Un seul téléphone : la question n\'apparaît jamais', () {
    /// Ouvertures, fermetures, pannes, réponses perdues et réseau lent, au hasard
    /// mais toujours pareil pour un même tirage.
    for (var tirage = 0; tirage < 6; tirage++) {
      testWidgets('fermetures et coupures réseau, tirage $tirage', (tester) async {
        final hasard = Random(tirage);
        final app = await surB(tester);
        var ouverte = true;
        var produits = 0;
        for (var i = 0; i < 25; i++) {
          app.enLigne
            ..enPanne = hasard.nextInt(4) == 0
            ..perdReponse = hasard.nextInt(3) == 0
            ..delai = Duration(milliseconds: [0, 300, 2000, 9000][hasard.nextInt(4)]);
          switch (hasard.nextInt(5)) {
            case 0:
              await jouer(app, fois: 2);
            case 1:
              await sansTraces(() async => acheter(app.etat));
              await app.passer(3);
            case 2:
              await app.etats(Suites.depart);
              await app.passer(hasard.nextInt(6));
              app.horloge.sauter(Duration(minutes: hasard.nextInt(90)));
              await app.etats(Suites.retour);
              await app.passer(hasard.nextInt(6));
            case 3:
              if (hasard.nextBool()) await app.etats(Suites.depart);
              await app.passer(hasard.nextInt(3));
              await app.tuer();
              ouverte = false;
            case 4:
              await app.passer(15);
          }
          if (!ouverte) {
            app.horloge.sauter(Duration(minutes: hasard.nextInt(90)));
            await app.lancer(secondes: 10 + hasard.nextInt(10));
            ouverte = true;
          }
          expect(app.choix, findsNothing, reason: 'tirage $tirage, pas $i');
          expect(app.trombones, greaterThanOrEqualTo(produits), reason: 'rien ne recule, pas $i');
          produits = app.telephone.cles('save_data_').isEmpty ? produits : trombonesDe(app.telephone);
        }
        app.enLigne
          ..enPanne = false
          ..perdReponse = false
          ..delai = null;
        await app.passer(70);
        await jouer(app);
        expect(app.choix, findsNothing);
        expect(app.enLigne.trombones, closeTo(app.trombones, 400), reason: 'la sauvegarde en ligne suit');
        await app.ranger();
      });
    }

    testWidgets('après la mise à jour depuis la 3.1.0, quelle que soit l\'heure du téléphone',
        (tester) async {
      for (final decalage in [Duration.zero, const Duration(hours: 3), const Duration(hours: -3)]) {
        for (final panne in [false, true]) {
          for (final lent in [false, true]) {
            final cas = 'décalage ${decalage.inHours} h, panne $panne, lent $lent';
            final app = await surB(tester);
            // Joué après le dernier envoi, puis mis à jour.
            app.enLigne.enPanne = true;
            await sansTraces(() async => acheter(app.etat));
            await jouer(app, fois: 1);
            await quitter(app, fermer: true);
            app.telephone.oublierReperes();
            app.enLigne.modifie = app.enLigne.modifie.add(decalage);
            final trombones = trombonesDe(app.telephone);
            if (panne) {
              await app.lancer(secondes: 10);
              await jouer(app, fois: 1);
              await quitter(app, fermer: true);
            }
            app.enLigne.enPanne = false;
            app.enLigne.delai = lent ? const Duration(seconds: 8) : null;
            await app.lancer(secondes: 30);
            app.enLigne.delai = null;
            await jouer(app, fois: 2);
            expect(app.choix, findsNothing, reason: cas);
            expect(automates(app.etat), 2, reason: cas);
            expect(app.trombones, greaterThanOrEqualTo(trombones), reason: cas);
            expect(app.enLigne.trombones, closeTo(app.trombones, 200), reason: cas);
            await app.ranger();
          }
        }
      }
    });

    testWidgets('réponse perdue au départ, puis retour : son propre envoi est reconnu', (tester) async {
      final app = await surB(tester);
      for (var i = 0; i < 5; i++) {
        app.enLigne.perdReponse = true;
        await sansTraces(() async => acheter(app.etat));
        final recues = app.enLigne.recues.length;
        await quitter(app, fermer: i.isOdd);
        expect(app.enLigne.recues.length, greaterThan(recues), reason: 'l\'envoi est bien arrivé');
        await revenir(app, ferme: i.isOdd, secondes: 8);
        expect(app.choix, findsNothing);
        expect(automates(app.etat), 2 + i);
      }
      await app.ranger();
    });

    testWidgets('un envoi lent, arrivé après le suivant, est encore reconnu', (tester) async {
      final app = await surB(tester);
      final ancien = jsonDecode(jsonEncode(app.enLigne.emplacement)) as Map<String, dynamic>;
      await sansTraces(() async => acheter(app.etat));
      await jouer(app);
      app.enLigne.emplacement = ancien;
      await jouer(app);
      expect(app.choix, findsNothing);
      expect(app.enLigne.emplacement!['core']['playerManager']['autoClipperCount'], 2);
      await app.ranger();
    });

    testWidgets('repère impossible à écrire : rien ne part sans lui', (tester) async {
      final app = await surB(tester);
      app.telephone.refuse = (cle) => cle.startsWith('online_known_');
      final envois = app.enLigne.envois;
      await jouer(app);
      expect(app.enLigne.envois, envois);
      app.telephone.refuse = null;
      await jouer(app);
      expect(app.enLigne.envois, greaterThan(envois));
      expect(app.choix, findsNothing);
      await app.ranger();
    });
  });
}
