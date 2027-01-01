// Étape 6 de la refonte : les joueurs actuels passent au nouveau jeu.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/persistence/old_games.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';

import 'ecran_principal.dart';
import 'faux_services.dart';
import 'simulateur.dart';

final _jeu = GamePersistenceOrchestrator.instance;
const _compte = 'compte-essai';
const _types = ['debutant', 'moyen', 'vente_coupee', 'bloquee', 'avance'];

/// Sans les traces de mise au point.
Future<T> _muet<T>(Future<T> Function() action) =>
    runZoned(action, zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}));

/// Lance le jeu comme l'application : connexion d'abord s'il y a un compte,
/// vérification des sauvegardes, puis chargement de la partie proposée.
Future<GameState?> _lancer(Telephone telephone, {FauxServiceEnLigne? enLigne}) => _muet(() async {
      telephone.ouvrir();
      if (enLigne != null) {
        _jeu.setCloudPort(enLigne);
        await _jeu.onPlayerConnected(playerId: _compte);
      } else {
        _jeu.setCloudPort(FauxServiceEnLigne()..enPanne = true);
      }
      await _jeu.checkAndRestoreLastSaveFromBackupIfNeeded();
      final parties = await _jouables();
      if (parties.isEmpty) return null;
      final etat = GameState();
      await _jeu.loadGameById(etat, parties.first);
      await pumpEventQueue();
      return etat;
    });

Future<List<String>> _jouables() async => [
      for (final p in await _jeu.listSaves())
        if (!p.name.contains(GameConstants.BACKUP_DELIMITER)) p.id,
    ];

Future<void> _connecter(FauxServiceEnLigne enLigne, GameState etat) => _muet(() async {
      _jeu.setCloudPort(enLigne);
      final resultat = await _jeu.onPlayerConnected(playerId: _compte, state: etat);
      expect(resultat.isSuccess, isTrue);
    });

Future<void> _produire(GameState etat, int trombones) => _muet(() async {
      etat.playerManager.updateMetal(etat.playerManager.maxMetalStorage);
      for (var i = 0; i < trombones; i++) {
        etat.producePaperclip();
      }
      await _jeu.saveGameById(etat);
    });

/// La partie est neuve, avec exactement un bonus.
void _verifierNouvellePartie(GameState etat, String type) {
  final credit = enSilence(() => OldGames.creditFrom(ancienInstantane(type)));
  expect(etat.statistics.totalPaperclipsProduced, 0, reason: type);
  expect(etat.playerManager.autoClipperCount, 0, reason: type);
  expect(etat.levelSystem.level, 1, reason: type);
  expect(etat.marketManager.marketMetalStock, GameConstants.INITIAL_MARKET_METAL, reason: type);
  expect(etat.storyChapter, 1, reason: type);
  expect(etat.quantum, credit.quantum, reason: type);
  expect(etat.pointsInnovation, credit.points, reason: type);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Critère 1 : une ancienne partie ouvre le nouveau jeu avec son bonus', () {
    for (final type in _types) {
      test('$type : partie neuve, bonus, acquis et entreprise conservés', () async {
        final avant = ancienInstantane(type);
        final telephone = Telephone.avecAnciennePartie(type);
        final etat = (await _lancer(telephone))!;

        _verifierNouvellePartie(etat, type);
        expect(etat.oldGameToAnnounce, isNotNull);
        expect(etat.oldGameToAnnounce!.restarted, isTrue);
        expect(etat.enterpriseId, avant['metadata']['enterpriseId']);
        expect(etat.enterpriseName, avant['metadata']['enterpriseName']);

        final rare = avant['core']['rareResourcesManager'] as Map;
        expect(etat.oldGame!.keptQuantum, rare['quantum']);
        expect(etat.oldGame!.keptPoints, rare['pointsInnovation']);
        expect(etat.resetCount, avant['core']['resetCount']);
        expect(etat.totalResets, rare['totalResets']);
        expect(etat.resetHistory.length, (avant['core']['resetHistory'] as List).length);

        final anciennes = List<String>.from(avant['core']['researchManager']['researchedIds']);
        final permanentes = etat.research.permanentAmong(anciennes);
        for (final id in permanentes) {
          expect(etat.research.getNode(id)!.isResearched, isTrue, reason: id);
        }
        expect(etat.research.completedResearchCount, permanentes.toSet().length + 1);

        // Minimum pour tous : de quoi avoir un premier agent.
        expect(etat.oldGame!.bonusQuantum, greaterThanOrEqualTo(GameConstants.AGENT_COST_QUANTUM));
        expect(etat.oldGame!.bonusPoints,
            greaterThanOrEqualTo(etat.research.getNode('unlock_agent_metal')!.innovationPointsCost));
      });
    }

    test('le bonus suit la progression réelle', () {
      final bonus = [
        for (final t in ['debutant', 'moyen', 'bloquee'])
          enSilence(() => OldGames.creditFrom(ancienInstantane(t)))
      ];
      expect(bonus[0].bonusQuantum, GameConstants.OLD_GAME_MIN_QUANTUM);
      expect(bonus[1].bonusQuantum, greaterThan(bonus[0].bonusQuantum * 2));
      expect(bonus[2].bonusQuantum, greaterThan(bonus[1].bonusQuantum * 2));
    });

    test('sauvegarde abîmée sans copie : minimum, et le texte abîmé est archivé', () async {
      final telephone = Telephone.avecAnciennePartie('moyen');
      final id = ancienInstantane('moyen')['metadata']['enterpriseId'];
      for (final cle in telephone.cles('save_').toList()) {
        if (!cle.endsWith(id)) telephone.contenu.remove('flutter.$cle');
      }
      final abime = telephone.texte('save_data_$id')!.substring(0, 9000);
      telephone.contenu['flutter.save_data_$id'] = abime;

      final etat = (await _lancer(telephone))!;
      expect(etat.enterpriseId, id);
      expect(etat.enterpriseName, 'Usine Moyenne');
      expect(etat.quantum, GameConstants.OLD_GAME_MIN_QUANTUM);
      expect(etat.pointsInnovation, GameConstants.OLD_GAME_MIN_INNOVATION);
      expect(telephone.texte('old_game_archive_$id'), abime);
    });

    test('sauvegarde abîmée avec une copie lisible : bonus de la copie, les deux archivées', () async {
      final telephone = Telephone.avecAnciennePartie('avance');
      final id = ancienInstantane('avance')['metadata']['enterpriseId'];
      telephone.contenu['flutter.save_data_$id'] =
          telephone.texte('save_data_$id')!.substring(0, 9000);
      final etat = (await _lancer(telephone))!;
      _verifierNouvellePartie(etat, 'avance');
      expect(telephone.cles('old_game_archive_'), hasLength(2));
    });

    test('format très ancien, sans instantané : reconnu, archivé, minimum', () async {
      final telephone = Telephone.avecAnciennePartie('debutant');
      final id = ancienInstantane('debutant')['metadata']['enterpriseId'];
      telephone.contenu['flutter.save_data_$id'] = jsonEncode({
        'id': id,
        'version': '2.0',
        'timestamp': '2025-05-01T10:00:00.000',
        'gameData': {'playerManager': {'money': 12.5, 'paperclips': 40}},
      });
      final etat = (await _lancer(telephone))!;
      expect(etat.quantum, GameConstants.OLD_GAME_MIN_QUANTUM);
      expect(etat.playerManager.money, isNot(12.5));
      expect(telephone.cles('old_game_archive_'), isNotEmpty);
    });

    test('plusieurs anciennes parties : une seule continue, le meilleur bonus, pas la somme', () async {
      final telephone = Telephone({
        ...Telephone.avecAnciennePartie('moyen').contenu,
        ...Telephone.avecAnciennePartie('avance').contenu,
      });
      final etat = (await _lancer(telephone))!;
      final credit = enSilence(() => OldGames.creditFrom(ancienInstantane('avance')));
      expect(etat.quantum, credit.quantum);
      expect(etat.pointsInnovation, credit.points);
      expect(await _jouables(), hasLength(1));
      expect(telephone.cles('old_game_archive_'), hasLength(2));
    });

    test('durée de la première partie : au moins 3 jours (moyen), 2 jours environ (avancé)', () {
      for (final (type, minimum) in [('debutant', 3.5), ('moyen', 3.0), ('bloquee', 3.0), ('avance', 2.0)]) {
        final s = Simulateur(Joueur.reference);
        enSilence(() => s.etat.receiveOldGame(OldGames.creditFrom(ancienInstantane(type))));
        final r = s.jouer();
        expect(r.jours, inInclusiveRange(minimum, 5), reason: type);
        expect(r.etapes['premier agent'], isNotNull, reason: type);
      }
    });
  });

  group('Critère 1 : le message', () {
    testWidgets('s\'affiche une fois, chiffré, et revient s\'il n\'a pas été fermé', (tester) async {
      final telephone = Telephone.avecAnciennePartie('avance');
      Future<GameState> lancer() async => (await tester.runAsync(() => _lancer(telephone)))!;

      var jeu = await ouvrirEcranPrincipal(tester, partie: await lancer());
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(OldGameTexts.title), findsOneWidget);
      expect(find.text(OldGameTexts.restarted), findsOneWidget);
      expect(find.text('+174 quantum\n+100 points d\'innovation'), findsOneWidget);
      expect(find.textContaining('440 quantum\n15 points d\'innovation\n'), findsOneWidget);
      final quantum = jeu.etat.quantum;
      await jeu.fermer(tester);

      // Fermé par l'arrêt du jeu : il revient, sans second bonus.
      jeu = await ouvrirEcranPrincipal(tester, partie: await lancer());
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(OldGameTexts.title), findsOneWidget);
      expect(jeu.etat.quantum, quantum);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(OldGameTexts.title), findsNothing);
      expect(jeu.etat.oldGameToAnnounce, isNull);
      await tester.runAsync(() => _muet(() => _jeu.saveGameById(jeu.etat)));
      await jeu.fermer(tester);

      jeu = await ouvrirEcranPrincipal(tester, partie: await lancer());
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(OldGameTexts.title), findsNothing);
      expect(jeu.etat.quantum, quantum);
      await jeu.fermer(tester);
    });

    testWidgets('tient sur un petit téléphone, et absent d\'une partie du nouveau jeu', (tester) async {
      final etat = (await tester.runAsync(() => _lancer(Telephone.avecAnciennePartie('avance'))))!;
      var jeu = await ouvrirEcranPrincipal(tester, partie: etat, taille: const Size(320, 568));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text(OldGameTexts.title), findsOneWidget);
      await jeu.fermer(tester);

      jeu = await ouvrirEcranPrincipal(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(OldGameTexts.title), findsNothing);
      await jeu.fermer(tester);
    });

    testWidgets('capture', (tester) async {
      final sortie = Platform.environment['CAPTURE_MESSAGE'];
      if (sortie == null) return;
      final etat = (await tester.runAsync(() => _lancer(Telephone.avecAnciennePartie('avance'))))!;
      final cle = GlobalKey();
      final jeu = await ouvrirEcranPrincipal(tester, partie: etat, capture: cle);
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() async {
        final cadre = cle.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await cadre.toImage(pixelRatio: 2);
        final octets = await image.toByteData(format: ui.ImageByteFormat.png);
        File(sortie).writeAsBytesSync(octets!.buffer.asUint8List());
      });
      await jeu.fermer(tester);
    });
  });

  group('Critère 2 : le bonus est donné une seule fois', () {
    test('relancer le jeu dix fois ne change rien', () async {
      final telephone = Telephone.avecAnciennePartie('moyen');
      for (var i = 0; i < 10; i++) {
        _verifierNouvellePartie((await _lancer(telephone))!, 'moyen');
      }
      expect(telephone.cles('old_game_archive_'), hasLength(1));
    });

    test('coupure à chaque écriture : ancienne partie jamais perdue, bonus jamais doublé', () async {
      for (final depart in [
        Telephone.avecAnciennePartie('avance'),
        Telephone({
          ...Telephone.avecAnciennePartie('moyen').contenu,
          ...Telephone.avecAnciennePartie('avance').contenu,
        }),
      ]) {
        final textes = [
          for (final cle in depart.cles('save_data_'))
            if (depart.texte('save_data_${cle.substring(10)}')!.contains('"enterpriseId":"${cle.substring(10)}"'))
              depart.texte(cle)!,
        ];
        expect(textes, isNotEmpty);
        var coupures = 0;
        for (var n = 0;; n++) {
          final telephone = Telephone(depart.contenu)..coupureApres = n;
          var coupe = false;
          try {
            await _muet(() async {
              telephone.ouvrir();
              await OldGames.convertLocalGames();
            });
          } catch (_) {
            coupe = true;
          }
          // À cet instant précis, chaque ancienne partie existe encore quelque part.
          for (final texte in textes) {
            expect(telephone.contenu.values, contains(texte), reason: 'coupure $n');
          }
          telephone.coupureApres = null;
          _verifierNouvellePartie((await _lancer(telephone))!, 'avance');
          final archives = telephone.cles('old_game_archive_').map(telephone.texte);
          expect(archives, containsAll(textes), reason: 'coupure $n');
          expect(archives.toSet(), hasLength(archives.length), reason: 'archive en double, coupure $n');
          if (!coupe && telephone.ecritures > 0 && n > 20) break;
          coupures++;
          expect(n, lessThan(60));
        }
        expect(coupures, greaterThan(4));
      }
    });

    test('un recommencement dans le nouveau jeu garde la trace du bonus', () async {
      final telephone = Telephone.avecAnciennePartie('moyen');
      final etat = (await _lancer(telephone))!;
      monterAuNiveau(etat, 20);
      etat.statistics.updateProduction(isManual: true, amount: 200000, metalUsed: 1);
      final resultat = await _muet(etat.performProgressionReset);
      expect(resultat.success, isTrue, reason: resultat.error);
      final quantum = etat.quantum;
      await _muet(() => _jeu.saveGameById(etat));
      expect((await _lancer(telephone))!.quantum, quantum);
    });
  });

  group('Critère 3 : l\'ancienne partie est archivée', () {
    test('mot pour mot, hors de toute liste jouable et du nettoyage automatique', () async {
      final telephone = Telephone.avecAnciennePartie('avance');
      final id = ancienInstantane('avance')['metadata']['enterpriseId'];
      final texte = telephone.texte('save_data_$id');
      final etat = (await _lancer(telephone))!;
      expect(telephone.texte('old_game_archive_$id'), texte);
      expect(await _jouables(), [id]);

      // Beaucoup de copies de secours, puis le nettoyage hebdomadaire.
      await _muet(() async {
        final gestion = await LocalSaveGameManager.getInstance();
        for (var i = 0; i < 15; i++) {
          await _jeu.saveGame(etat, '$id${GameConstants.BACKUP_DELIMITER}${1000 + i}');
        }
        await gestion.applyBackupRetention(enterpriseId: id);
        telephone.contenu.remove('flutter.last_saves_cleanup_timestamp');
      });
      await _lancer(telephone);
      expect(telephone.texte('old_game_archive_$id'), texte);
      for (final p in await _jeu.listSaves()) {
        expect(telephone.texte('save_data_${p.id}'), isNot(texte));
      }
    });

    test('archivage impossible : rien n\'est écrasé, explication simple, puis reprise', () async {
      final telephone = Telephone.avecAnciennePartie('moyen')
        ..refuse = (cle) => cle.startsWith('old_game_archive_');
      final avant = {...telephone.contenu};
      await expectLater(
        _lancer(telephone),
        throwsA(isA<OldGameNotSecured>().having((e) => '$e', 'texte', contains('Rien n\'a été effacé'))),
      );
      for (final cle in avant.keys) {
        expect(telephone.contenu[cle], avant[cle], reason: cle);
      }
      telephone.refuse = null;
      _verifierNouvellePartie((await _lancer(telephone))!, 'moyen');
    });

    test('nouvelle partie impossible à écrire : l\'ancienne reste en place', () async {
      final telephone = Telephone.avecAnciennePartie('moyen')
        ..refuse = (cle) => cle.startsWith('save_data_');
      final id = ancienInstantane('moyen')['metadata']['enterpriseId'];
      final texte = telephone.texte('save_data_$id');
      await expectLater(_lancer(telephone), throwsA(isA<OldGameNotSecured>()));
      expect(telephone.texte('save_data_$id'), texte);
    });

    test('supprimer son entreprise ou son compte supprime aussi l\'archive', () async {
      final telephone = Telephone.avecAnciennePartie('avance');
      await _lancer(telephone);
      expect(telephone.cles('old_game_archive_'), isNotEmpty);
      await _muet(_jeu.deleteAllLocalSaves);
      expect(telephone.cles('old_game_archive_'), isEmpty);
      expect(telephone.cles('save_'), isEmpty);
      expect(await _lancer(telephone), isNull);
    });
  });

  group('Critère 4 : elle ne revient ni en ligne, ni par une copie de secours', () {
    test('la marque du nouveau jeu traverse un aller-retour en ligne', () async {
      final enLigne = FauxServiceEnLigne();
      final premier = Telephone.avecAnciennePartie('avance');
      final etat = (await _lancer(premier, enLigne: enLigne))!;
      await _produire(etat, 40);
      etat.markOldGameAnnounced();
      await _muet(() => _jeu.pushCloudById(enterpriseId: etat.enterpriseId!, state: etat, uid: _compte));
      expect(enLigne.metadata['version'], 3);
      expect(enLigne.metadata['snapshotSchemaVersion'], 4);
      expect(OldGames.isOld(enLigne.emplacement!), isFalse);

      final second = (await _lancer(Telephone(), enLigne: enLigne))!;
      expect(second.statistics.totalPaperclipsProduced, 40);
      expect(second.quantum, etat.quantum);
      expect(second.pointsInnovation, etat.pointsInnovation);
      expect(second.enterpriseId, etat.enterpriseId);
      expect(second.oldGameToAnnounce, isNull);
    });

    test('ancienne partie en ligne, nouvelle sur le téléphone', () async {
      final enLigne = FauxServiceEnLigne();
      final telephone = Telephone.avecAnciennePartie('moyen');
      final etat = (await _lancer(telephone))!;
      await _produire(etat, 50);
      // L'ancienne est plus récente en date et bien plus grosse.
      enLigne.recevoirAnciennePartie(ancienInstantane('moyen'), quand: DateTime.now().add(const Duration(hours: 2)));

      final apres = (await _lancer(telephone, enLigne: enLigne))!;
      expect(apres.statistics.totalPaperclipsProduced, 50);
      expect(apres.quantum, etat.quantum);
      expect(OldGames.isOld(enLigne.emplacement!), isFalse);
      expect(enLigne.trombones, 50);
      expect(telephone.cles('old_game_archive_'), hasLength(2), reason: 'téléphone et en ligne');
    });

    test('ancienne en ligne, rien sur le téléphone : archivée, convertie, remplacée', () async {
      final enLigne = FauxServiceEnLigne()..recevoirAnciennePartie(ancienInstantane('avance'));
      final telephone = Telephone();
      final etat = (await _lancer(telephone, enLigne: enLigne))!;
      _verifierNouvellePartie(etat, 'avance');
      expect(etat.enterpriseName, 'Grande Usine');
      expect(etat.oldGameToAnnounce!.restarted, isTrue);
      expect(telephone.cles('old_game_archive_'), hasLength(1));
      expect(OldGames.isOld(enLigne.emplacement!), isFalse);
      expect(enLigne.trombones, 0);
    });

    test('ancienne des deux côtés : un seul bonus, le meilleur des deux', () async {
      for (final (local, distante) in [('moyen', 'moyen'), ('debutant', 'avance'), ('avance', 'debutant')]) {
        final enLigne = FauxServiceEnLigne()
          ..recevoirAnciennePartie(ancienInstantane(distante), quand: DateTime.utc(2026, 12, 20));
        final telephone = Telephone.avecAnciennePartie(local);
        final etat = (await _lancer(telephone, enLigne: enLigne))!;
        _verifierNouvellePartie(etat, distante == 'avance' ? 'avance' : local);
        expect(OldGames.isOld(enLigne.emplacement!), isFalse);
        expect(await _jouables(), hasLength(1));
        final encore = (await _lancer(telephone, enLigne: enLigne))!;
        expect(encore.quantum, etat.quantum);
      }
    });

    test('un second téléphone resté sur l\'ancienne version renvoie son ancienne partie', () async {
      final enLigne = FauxServiceEnLigne();
      final telephone = Telephone.avecAnciennePartie('moyen');
      final etat = (await _lancer(telephone, enLigne: enLigne))!;
      await _produire(etat, 60);
      final quantum = etat.quantum;
      // Il a continué à jouer : plus riche, et après le bonus.
      final suite = ancienInstantane('avance')
        ..['metadata']['enterpriseId'] = etat.enterpriseId;
      enLigne.recevoirAnciennePartie(suite, quand: DateTime.now().add(const Duration(minutes: 30)));
      expect(OldGames.isOld(enLigne.emplacement!), isTrue, reason: 'l\'ancien jeu réécrit sa marque');

      // Pendant la partie, par l'envoi automatique…
      await _muet(() => _jeu.pushCloudById(enterpriseId: etat.enterpriseId!, state: etat, uid: _compte));
      expect(OldGames.isOld(enLigne.emplacement!), isFalse);
      expect(enLigne.trombones, 60);
      expect(etat.quantum, quantum, reason: 'jouée après le bonus : rien de plus');

      // … ou au lancement suivant.
      enLigne.recevoirAnciennePartie(suite, quand: DateTime.now().add(const Duration(hours: 1)));
      final apres = (await _lancer(telephone, enLigne: enLigne))!;
      expect(apres.statistics.totalPaperclipsProduced, 60);
      expect(apres.quantum, quantum);
      expect(enLigne.trombones, 60);
    });

    test('ce second téléphone, mis à jour ensuite, rejoint la nouvelle partie sans autre bonus', () async {
      final enLigne = FauxServiceEnLigne();
      final etat = (await _lancer(Telephone.avecAnciennePartie('moyen'), enLigne: enLigne))!;
      await _produire(etat, 60);
      await _muet(() => _jeu.pushCloudById(enterpriseId: etat.enterpriseId!, state: etat, uid: _compte));

      final second = Telephone.avecAnciennePartie('moyen');
      final apres = (await _lancer(second, enLigne: enLigne))!;
      expect(apres.statistics.totalPaperclipsProduced, 60);
      expect(apres.quantum, etat.quantum);
      expect(second.cles('old_game_archive_'), hasLength(1));
      expect(await _jouables(), hasLength(1));
    });

    test('pas de réseau au premier lancement, puis réseau', () async {
      final enLigne = FauxServiceEnLigne()
        ..recevoirAnciennePartie(ancienInstantane('moyen'), quand: DateTime.utc(2026, 12, 20))
        ..enPanne = true;
      final telephone = Telephone.avecAnciennePartie('moyen');
      final etat = (await _lancer(telephone, enLigne: enLigne))!;
      _verifierNouvellePartie(etat, 'moyen');
      await _produire(etat, 30);
      enLigne.enPanne = false;
      final apres = (await _lancer(telephone, enLigne: enLigne))!;
      expect(apres.statistics.totalPaperclipsProduced, 30);
      expect(apres.quantum, etat.quantum);
      expect(OldGames.isOld(enLigne.emplacement!), isFalse);
    });

    test('réseau coupé pendant l\'envoi : rien n\'est écrasé à l\'aveugle', () async {
      final enLigne = FauxServiceEnLigne()..recevoirAnciennePartie(ancienInstantane('moyen'));
      final telephone = Telephone.avecAnciennePartie('moyen');
      final etat = (await _lancer(telephone))!;
      _jeu.setCloudPort(enLigne..enPanne = true);
      await _muet(() => _jeu.pushCloudById(enterpriseId: etat.enterpriseId!, state: etat, uid: _compte));
      expect(enLigne.envois, 1);
      expect(OldGames.isOld(enLigne.emplacement!), isTrue);
    });

    test('archive impossible : l\'ancienne partie en ligne n\'est pas remplacée', () async {
      final enLigne = FauxServiceEnLigne()..recevoirAnciennePartie(ancienInstantane('moyen'));
      final telephone = Telephone()..refuse = (cle) => cle.startsWith('old_game_archive_');
      expect(await _lancer(telephone, enLigne: enLigne), isNull);
      expect(OldGames.isOld(enLigne.emplacement!), isTrue);
      telephone.refuse = null;
      _verifierNouvellePartie((await _lancer(telephone, enLigne: enLigne))!, 'moyen');
    });

    test('coupure à chaque écriture avec une ancienne partie en ligne seulement', () async {
      for (var n = 0; n < 12; n++) {
        final enLigne = FauxServiceEnLigne()..recevoirAnciennePartie(ancienInstantane('avance'));
        final telephone = Telephone()..coupureApres = n;
        try {
          await _lancer(telephone, enLigne: enLigne);
        } catch (_) {}
        expect(
          OldGames.isOld(enLigne.emplacement!) || telephone.cles('old_game_archive_').isNotEmpty,
          isTrue,
          reason: 'coupure $n : toujours en ligne ou déjà archivée',
        );
        telephone.coupureApres = null;
        _verifierNouvellePartie((await _lancer(telephone, enLigne: enLigne))!, 'avance');
      }
    });

    test('connexion plus tard, en pleine partie convertie', () async {
      final enLigne = FauxServiceEnLigne()
        ..recevoirAnciennePartie(ancienInstantane('moyen'), quand: DateTime.utc(2026, 12, 20));
      final etat = (await _lancer(Telephone.avecAnciennePartie('moyen')))!;
      await _produire(etat, 45);
      final quantum = etat.quantum;
      await _connecter(enLigne, etat);
      expect(etat.statistics.totalPaperclipsProduced, 45);
      expect(etat.quantum, quantum);
      expect(enLigne.trombones, 45);
    });

    test('partie du nouveau jeu créée puis reliée à un compte : jamais convertie, bonus versé une fois', () async {
      final enLigne = FauxServiceEnLigne()..recevoirAnciennePartie(ancienInstantane('avance'));
      final telephone = Telephone()..ouvrir();
      final etat = enSilence(GameState.new);
      await _muet(() => etat.createNewEnterprise('Usine Neuve'));
      await _produire(etat, 70);
      final credit = enSilence(() => OldGames.creditFrom(ancienInstantane('avance')));

      await _connecter(enLigne, etat);
      expect(etat.statistics.totalPaperclipsProduced, 70, reason: 'la partie continue');
      expect(etat.enterpriseName, 'Usine Neuve');
      expect(etat.quantum, credit.quantum);
      expect(etat.oldGameToAnnounce!.restarted, isFalse);
      expect(enLigne.trombones, 70);
      await _connecter(enLigne, etat);
      expect(etat.quantum, credit.quantum);

      final apres = (await _lancer(telephone, enLigne: enLigne))!;
      expect(apres.statistics.totalPaperclipsProduced, 70);
      expect(apres.quantum, credit.quantum);
    });

    test('partie du nouveau jeu sans ancienne : ni archive, ni bonus, ni message', () async {
      final telephone = Telephone()..ouvrir();
      final etat = enSilence(GameState.new);
      await _muet(() => etat.createNewEnterprise('Usine Neuve'));
      await _produire(etat, 20);
      final apres = (await _lancer(telephone, enLigne: FauxServiceEnLigne()))!;
      expect(apres.statistics.totalPaperclipsProduced, 20);
      expect(apres.oldGame, isNull);
      expect(apres.quantum, 0);
      expect(telephone.cles('old_game_archive_'), isEmpty);
    });

    test('la partie en ligne plus avancée remplace la partie juste convertie, chargée aussitôt', () async {
      final enLigne = FauxServiceEnLigne();
      final premier = (await _lancer(Telephone.avecAnciennePartie('moyen'), enLigne: enLigne))!;
      await _produire(premier, 80);
      await _muet(() => _jeu.pushCloudById(enterpriseId: premier.enterpriseId!, state: premier, uid: _compte));

      final etat = (await _lancer(Telephone.avecAnciennePartie('moyen')))!;
      await _connecter(enLigne, etat);
      expect(etat.statistics.totalPaperclipsProduced, 80);
      expect(etat.quantum, premier.quantum);
      expect(enLigne.trombones, 80);
    });

    test('l\'envoi automatique ne remplace pas une nouvelle partie plus avancée', () async {
      final enLigne = FauxServiceEnLigne();
      final premier = (await _lancer(Telephone.avecAnciennePartie('moyen'), enLigne: enLigne))!;
      await _produire(premier, 80);
      await _muet(() => _jeu.pushCloudById(enterpriseId: premier.enterpriseId!, state: premier, uid: _compte));
      final etat = (await _lancer(Telephone.avecAnciennePartie('moyen')))!;
      _jeu.setCloudPort(enLigne);
      await _muet(() => _jeu.pushCloudById(enterpriseId: etat.enterpriseId!, state: etat, uid: _compte));
      expect(enLigne.trombones, 80);
    });

    test('une copie de secours ne ramène jamais l\'ancienne partie', () async {
      final telephone = Telephone.avecAnciennePartie('avance');
      final etat = (await _lancer(telephone))!;
      final id = etat.enterpriseId!;
      for (final p in await _jeu.listSaves()) {
        expect(telephone.texte('save_data_${p.id}'), contains('"snapshotSchemaVersion":4'));
      }
      // Nouvelle partie abîmée : la restauration retrouve la nouvelle, pas l'ancienne.
      await _produire(etat, 25);
      await _muet(() => _jeu.saveGame(etat, '$id${GameConstants.BACKUP_DELIMITER}${DateTime.now().millisecondsSinceEpoch}'));
      telephone.contenu['flutter.save_data_$id'] =
          telephone.texte('save_data_$id')!.substring(0, 9000);
      final apres = await _lancer(telephone);
      expect(apres?.statistics.totalPaperclipsProduced, 25);
      expect(apres?.quantum, etat.quantum);
      expect(telephone.cles('old_game_archive_'), hasLength(1));
    });
  });
}
