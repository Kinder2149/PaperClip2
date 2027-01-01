// Lance la vraie application, du premier écran au jeu, sur un téléphone, un
// compte et un service en ligne de remplacement, avec une horloge réglable.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:paperclip2/main.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/conflict_resolution_screen.dart';
import 'package:paperclip2/screens/main_screen.dart';
import 'package:paperclip2/services/cloud/cloud_port_manager.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/runtime/clock.dart';
import 'package:paperclip2/widgets/dialogs/offline_progress_dialog.dart';
import 'package:paperclip2/widgets/dialogs/old_game_dialog.dart';
import 'package:provider/provider.dart';

import 'ecran_principal.dart';
import 'faux_services.dart';
import 'histoire_etape4_test.dart' show recharger;

/// Suit le temps du test, et saute en avant quand le téléphone est resté posé.
class HorlogeReglable implements Clock {
  final DateTime _depart = DateTime.now();
  final DateTime _debut;
  final WidgetTester _tester;
  Duration _saut = Duration.zero;

  HorlogeReglable(this._tester) : _debut = _tester.binding.clock.now();

  /// Le temps passe sans que l'application tourne.
  void sauter(Duration duree) => _saut += duree;

  @override
  DateTime now() => _depart.add(_saut + _tester.binding.clock.now().difference(_debut));
}

/// Ce qu'Android envoie, relevé selon les versions.
abstract final class Suites {
  static const depart = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
  static const retour = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];
  static const departAncien = [AppLifecycleState.inactive, AppLifecycleState.paused];
  static const retourAncien = [AppLifecycleState.inactive, AppLifecycleState.resumed];
  static const retourDirect = [AppLifecycleState.resumed];
}

class VraieApplication {
  final WidgetTester tester;
  final Telephone telephone;
  final FauxServiceEnLigne enLigne;
  final HorlogeReglable horloge;
  final lecteurs = FauxLecteurs();
  final cadre = GlobalKey();
  late Application _application;
  bool _ouverte = false;

  /// Bilans d'absence réellement affichés, dans l'ordre.
  final List<OfflineProgressDialog> bilans = [];
  final Set<Element> _dejaVus = {};

  VraieApplication(this.tester, {required this.telephone, FauxServiceEnLigne? enLigne, HorlogeReglable? horloge})
      : enLigne = enLigne ?? FauxServiceEnLigne(),
        horloge = horloge ?? HorlogeReglable(tester);

  GameState get etat => _application.gameState;
  int get trombones => etat.statistics.totalPaperclipsProduced;
  int get ecransDeJeu => find.byType(MainScreen, skipOffstage: false).evaluate().length;
  Finder get bilan => find.byType(OfflineProgressDialog);
  Finder get miseAJour => find.byType(OldGameDialog);
  Finder get choix => find.byType(ConflictResolutionScreen);

  /// Garde une des deux versions, et confirme.
  Future<void> choisir({required bool enLigne}) async {
    final bouton = find.text(enLigne ? 'Garder celle en ligne' : 'Garder celle du téléphone');
    await tester.ensureVisible(bouton);
    await toucher(bouton);
    await passer(1);
    await toucher(find.text('Garder et effacer l\'autre'));
  }

  static void simulerAndroid() {
    final messager = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final canal in [
      'com.ryanheise.audio_session',
      'plugins.flutter.io/path_provider',
      'games_services',
    ]) {
      messager.setMockMethodCallHandler(MethodChannel(canal),
          (_) async => canal.endsWith('path_provider') ? Directory.systemTemp.path : null);
    }
  }

  /// Lance l'application. [secondes] : le temps laissé au démarrage.
  Future<void> lancer({int secondes = 3, Size taille = const Size(412, 915)}) async {
    Provider.debugCheckInvalidValueType = null;
    await tester.runAsync(chargerPolices);
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(_arreter);
    telephone.ouvrir();
    // Les lectures gardées par un essai précédent ne finiraient jamais.
    rootBundle.clear();
    JustAudioPlatform.instance = lecteurs;
    CloudPortManager.instance.createPort = () => enLigne;
    await sansTraces(() async {
      _application = Application(clock: horloge);
      _ouverte = true;
      // Le lecteur de musique se prépare hors du temps du test.
      await tester.runAsync(_application.prepare);
      await tester.pumpWidget(RepaintBoundary(key: cadre, child: _application.build()));
    });
    await passer(secondes);
  }

  /// Le temps passe, l'application au premier plan ou non.
  Future<void> passer(int secondes) => sansTraces(() async {
        for (var i = 0; i < secondes * 2; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          if (i < 20) await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          _regarder();
        }
      });

  void _regarder() {
    for (final e in find.byType(OfflineProgressDialog).evaluate()) {
      if (_dejaVus.add(e)) bilans.add(e.widget as OfflineProgressDialog);
    }
  }

  Future<void> etats(List<AppLifecycleState> suite) => sansTraces(() async {
        for (final etat in suite) {
          tester.binding.handleAppLifecycleStateChanged(etat);
          // Chaque état laisse le jeu travailler avant le suivant.
          await tester.pump(const Duration(milliseconds: 20));
          _regarder();
        }
      });

  /// Android arrête l'application sans prévenir : plus rien ne tourne.
  Future<void> tuer() => sansTraces(() async {
        if (!_ouverte) return;
        _arreter();
        await tester.pumpWidget(const SizedBox());
      });

  void _arreter() {
    if (!_ouverte) return;
    _ouverte = false;
    _application.stop();
    // Un champ de saisie refuse les suites d'états qu'Android n'envoie jamais.
    if (tester.binding.lifecycleState != AppLifecycleState.resumed) {
      Suites.retour.forEach(tester.binding.handleAppLifecycleStateChanged);
    }
  }

  /// Éteint tout à la fin du test.
  Future<void> ranger() async {
    await tuer();
    await sansTraces(() => tester.pump(const Duration(minutes: 10)));
  }

  Future<void> toucher(Finder cible) => sansTraces(() async {
        await tester.tap(cible);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        _regarder();
      });

  Future<void> fermerBilan() =>
      toucher(find.descendant(of: bilan, matching: find.bySubtype<ButtonStyleButton>()));

  Future<void> fermerMiseAJour() =>
      toucher(find.descendant(of: miseAJour, matching: find.bySubtype<ButtonStyleButton>()));

  Future<void> capturer(String nom) async {
    final dossier = Platform.environment['CAPTURES'];
    if (dossier == null) return;
    await tester.runAsync(() async {
      final objet = cadre.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await objet.toImage(pixelRatio: 2);
      final octets = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dossier/$nom.png').writeAsBytesSync(octets!.buffer.asUint8List());
    });
  }
}

/// De quoi produire et vendre pendant huit heures sans manquer de métal, ce qui
/// cacherait une absence comptée deux fois.
void equiper(GameState etat) {
  monterAuNiveau(etat, 8);
  etat.playerManager.updateMoney(etat.effectiveAutoclipperCost);
  etat.buyAutoclipper();
  etat.playerManager
    ..updateMetal(etat.playerManager.maxMetalStorage)
    ..enableAutoMetalBuyer()
    ..updateMoney(10);
}

/// Ce que la même partie aurait produit et gagné si elle avait tourné devant le
/// joueur, seconde par seconde. La recherche « Travail en ton absence », que
/// certains anciens joueurs gardent, allonge le temps compté.
Future<({int trombones, double argent})> siOnEtaitReste(GameState etat, Duration duree) => sansTraces(() async {
      final temoin = await recharger(etat.toSnapshot().toJson());
      final trombones = temoin.statistics.totalPaperclipsProduced;
      final argent = temoin.statistics.totalMoneyEarned;
      final bonus = temoin.research.getResearchBonus('offlineProduction');
      for (var s = 0; s < duree.inSeconds * (1 + bonus); s++) {
        temoin.tick(elapsedSeconds: 1);
      }
      final gains = (
        trombones: temoin.statistics.totalPaperclipsProduced - trombones,
        argent: temoin.statistics.totalMoneyEarned - argent,
      );
      temoin.dispose();
      return gains;
    });

/// Une partie de la nouvelle version, qui produit et vend, écrite sur un téléphone.
/// [avance] : trombones déjà produits.
Future<Telephone> telephoneEnCours(WidgetTester tester, HorlogeReglable horloge, {int? avance}) async =>
    (await tester.runAsync(() => sansTraces(() async {
      final telephone = Telephone()..ouvrir();
      final etat = GameState(clock: horloge);
      await etat.createNewEnterprise('Usine Test');
      equiper(etat);
      etat.statistics.setTotalPaperclipsProduced(avance ?? 1000);
      await GamePersistenceOrchestrator.instance.saveGameById(etat);
      etat.dispose();
      return telephone;
    })))!;

/// La partie écrite sur ce téléphone, sans ses copies de secours.
Map<String, dynamic> instantaneDe(Telephone telephone) {
  for (final cle in telephone.cles('save_data_')) {
    final partie = (jsonDecode(telephone.texte(cle)!) as Map)['gameData']['gameSnapshot'] as Map<String, dynamic>;
    if (cle == 'save_data_${partie['metadata']['enterpriseId']}') return partie;
  }
  throw StateError('aucune partie');
}

Future<T> sansTraces<T>(Future<T> Function() action) =>
    runZoned(action, zoneSpecification: ZoneSpecification(print: (_, _, _, ligne) {
      if (Platform.environment['TRACES'] != null) stdout.writeln(ligne);
    }));
