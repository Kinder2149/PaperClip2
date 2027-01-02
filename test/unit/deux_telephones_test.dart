// Deux téléphones, un seul compte : aucune partie en ligne n'est remplacée sans
// le choix du joueur. La vraie application, sur un service de remplacement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/models/event_system.dart' show EventManager;
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';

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
}
