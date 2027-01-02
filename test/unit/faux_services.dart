// Téléphone et service en ligne de remplacement, pour les essais de sauvegarde.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:paperclip2/services/cloud/cloud_persistence_port.dart';
import 'package:paperclip2/services/cloud/models/cloud_world_detail.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class Coupure implements Exception {}

/// Mémoire d'un téléphone. Elle survit aux fermetures du jeu et peut s'arrêter
/// net à la n-ième écriture, ou refuser certaines écritures.
class Telephone extends SharedPreferencesStorePlatform {
  final Map<String, Object> contenu;
  int ecritures = 0;
  int? coupureApres;
  bool Function(String cle)? refuse;

  Telephone([Map<String, Object>? contenu]) : contenu = {...?contenu};

  /// Sauvegardes écrites par le vrai jeu 2.3.0 (voir anciennes_parties).
  factory Telephone.avecAnciennePartie(String nom) => Telephone({
        for (final MapEntry(:key, :value) in anciennePartie(nom).entries) key: value as Object,
      });

  /// Ouvre le jeu sur ce téléphone : rien ne reste en mémoire d'avant.
  void ouvrir() {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = this;
    LocalSaveGameManager.resetForTesting();
    GamePersistenceOrchestrator.instance.resetForTesting();
  }

  Iterable<String> cles(String prefixe) =>
      contenu.keys.map((c) => c.replaceFirst('flutter.', '')).where((c) => c.startsWith(prefixe));

  String? texte(String cle) => contenu['flutter.$cle'] as String?;

  /// Comme après une mise à jour depuis la 3.1.0 : la partie, sans repère.
  void oublierReperes() => contenu.removeWhere((cle, _) => cle.contains('online_'));

  Future<bool> _ecrire(String cle, void Function() action) async {
    if (coupureApres != null && ecritures >= coupureApres!) throw Coupure();
    if (refuse?.call(cle.replaceFirst('flutter.', '')) ?? false) return false;
    ecritures++;
    action();
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      _ecrire(key, () => contenu[key] = value);

  @override
  Future<bool> remove(String key) => _ecrire(key, () => contenu.remove(key));

  @override
  Future<bool> clear() => _ecrire('', contenu.clear);

  @override
  Future<Map<String, Object>> getAll() async => {...contenu};

  @override
  Future<Map<String, Object>> getAllWithParameters(dynamic parameters) async => {...contenu};
}

Map<String, dynamic> anciennePartie(String nom) => {
      for (final MapEntry(:key, :value)
          in (jsonDecode(File('test/unit/anciennes_parties/$nom.json').readAsStringSync()) as Map).entries)
        'flutter.$key': value,
    };

/// L'instantané de la partie elle-même, sans ses copies de secours.
Map<String, dynamic> ancienInstantane(String nom) {
  final sauvegardes = anciennePartie(nom)
      .entries
      .where((e) => e.key.startsWith('flutter.save_data_'))
      .map((e) => (e.key.substring('flutter.save_data_'.length),
          (jsonDecode(e.value as String) as Map)['gameData']['gameSnapshot'] as Map<String, dynamic>));
  return sauvegardes.firstWhere((s) => s.$2['metadata']['enterpriseId'] == s.$1).$2;
}

/// Mêmes règles que functions/src/index.ts : un emplacement par compte, mêmes
/// refus, et fusion rubrique par rubrique avec ce qui s'y trouve déjà.
class FauxServiceEnLigne implements CloudPersistencePort {
  Map<String, dynamic>? emplacement;
  String? _id;
  DateTime modifie = DateTime.now().toUtc();
  bool enPanne = false;
  int envois = 0;

  /// Vrai : l'envoi arrive, mais le téléphone ne le saura pas.
  bool perdReponse = false;

  /// Entreprise écrite à chaque envoi accepté, dans l'ordre.
  final List<String> recues = [];
  String? get entreprise => emplacement == null ? null : _id;

  /// Temps de réponse du service : zéro, quelques secondes, ou jamais.
  Duration? delai;

  Map<String, dynamic> get metadata => emplacement!['metadata'] as Map<String, dynamic>;
  Map<String, dynamic> get core => emplacement!['core'] as Map<String, dynamic>;
  int get trombones => (emplacement!['stats']['totalPaperclipsProduced'] as num).toInt();

  /// Envoi d'un téléphone resté sur l'ancienne version, avec une date acceptée.
  void recevoirAnciennePartie(Map<String, dynamic> instantane, {DateTime? quand}) {
    final copie = jsonDecode(jsonEncode(instantane)) as Map<String, dynamic>;
    final date = (quand ?? DateTime.now()).toUtc();
    final iso = DateTime.fromMillisecondsSinceEpoch(date.millisecondsSinceEpoch, isUtc: true).toIso8601String();
    copie['metadata']['createdAt'] = iso;
    copie['metadata']['lastModified'] = iso;
    _recevoir(copie['metadata']['enterpriseId'] as String, copie);
    modifie = date;
  }

  void _recevoir(String id, Map<String, dynamic> snapshot) {
    final meta = snapshot['metadata'];
    void exiger(bool condition, String regle) {
      if (!condition) throw StateError('push_failed_400 $regle');
    }

    bool dateValide(Object? d) =>
        d is String && RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$').hasMatch(d);
    exiger(meta is Map && snapshot['core'] is Map && snapshot['stats'] is Map, 'rubriques');
    exiger(meta['version'] == 3, 'version');
    exiger(meta['enterpriseId'] == id, 'identifiant');
    exiger(dateValide(meta['createdAt']), 'createdAt');
    exiger(dateValide(meta['lastModified']), 'lastModified');

    emplacement = _fusionner(emplacement, _commeJavaScript(jsonDecode(jsonEncode(snapshot))) as Map);
    _id = id;
    recues.add(id);
    modifie = DateTime.now().toUtc();
    envois++;
  }

  static Map<String, dynamic> _fusionner(Map? avant, Map apres) => {
        ...?avant?.cast<String, dynamic>(),
        for (final MapEntry(:key, :value) in apres.entries)
          key as String: value is Map && value.isNotEmpty
              ? _fusionner(avant?[key] is Map ? avant![key] as Map : null, value)
              : value,
      };

  /// En JavaScript, 5.0 devient 5.
  static Object? _commeJavaScript(Object? v) => switch (v) {
        Map() => {for (final e in v.entries) e.key as String: _commeJavaScript(e.value)},
        List() => v.map(_commeJavaScript).toList(),
        double() when v == v.roundToDouble() && v.abs() < 1e15 => v.toInt(),
        _ => v,
      };

  Future<void> _reseau() async {
    if (delai case final d?) await Future<void>.delayed(d);
    if (enPanne) throw StateError('pull_failed_503');
  }

  @override
  Future<void> pushById({
    required String enterpriseId,
    required Map<String, dynamic> snapshot,
    required Map<String, dynamic> metadata,
  }) async {
    await _reseau();
    _recevoir(enterpriseId, snapshot);
    if (perdReponse) throw StateError('réponse perdue');
  }

  @override
  Future<CloudWorldDetail?> pullById({required String enterpriseId}) async {
    await _reseau();
    if (emplacement == null) return null;
    return CloudWorldDetail.fromJson({
      'enterprise_id': _id,
      'version': 1,
      'snapshot': jsonDecode(jsonEncode(emplacement)),
      'updated_at': modifie.toIso8601String(),
      'name': metadata['enterpriseName'],
      'game_version': metadata['gameVersion'],
      'game_mode': null,
    });
  }

  @override
  Future<CloudStatus> statusById({required String enterpriseId}) async {
    if (delai case final d?) await Future<void>.delayed(d);
    return CloudStatus(exists: !enPanne && emplacement != null, lastSavedAt: modifie);
  }

  @override
  Future<List<CloudIndexEntry>> listParties() async {
    await _reseau();
    return [
      if (emplacement != null)
        CloudIndexEntry(enterpriseId: _id!, remoteVersion: 1, lastPushAt: modifie, lastPullAt: null),
    ];
  }

  @override
  Future<void> deleteById({required String enterpriseId}) async {
    await _reseau();
    emplacement = null;
  }
}

/// Compte de connexion de remplacement : aucun vrai service n'est joint.
class FauxCompte extends FirebaseAuthPlatform {
  final _changements = StreamController<UserPlatform?>.broadcast();
  UserPlatform? _utilisateur;
  int suppressions = 0;

  /// Vrai : Google demande de se reconnecter avant de supprimer le compte.
  bool refuseSuppression = false;

  /// Attente avant que Google confirme la connexion.
  Duration? delaiJeton;

  FauxCompte._();

  static FauxCompte? _seul;

  /// À appeler au début du test. Personne n'est connecté.
  static Future<FauxCompte> installer({bool connecte = false}) async {
    if (_seul == null) {
      setupFirebaseCoreMocks();
      await Firebase.initializeApp();
      FirebaseAuthPlatform.instance = _seul = FauxCompte._();
      GoogleSignInPlatform.instance = _FauxGoogle(_seul!);
    }
    _seul!
      ..suppressions = 0
      ..refuseSuppression = false
      ..delaiJeton = null
      .._utilisateur = connecte ? _FauxUtilisateur(_seul!) : null;
    return _seul!;
  }

  void connecter() {
    _utilisateur = _FauxUtilisateur(this);
    _changements.add(_utilisateur);
  }

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({PigeonUserDetails? currentUser, String? languageCode}) => this;

  @override
  UserPlatform? get currentUser => _utilisateur;

  @override
  Stream<UserPlatform?> authStateChanges() => _changements.stream;

  @override
  Future<void> signOut() async {
    _utilisateur = null;
    _changements.add(null);
  }
}

/// Aucun compte Google déjà autorisé sur ce téléphone.
class _FauxGoogle extends GoogleSignInPlatform {
  final FauxCompte _compte;
  _FauxGoogle(this._compte);

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(
      AttemptLightweightAuthenticationParameters params) async {
    if (_compte.delaiJeton case final d?) await Future<void>.delayed(d);
    return null;
  }

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) =>
      throw const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);

  @override
  bool authorizationRequiresUserInteraction() => true;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
          ClientAuthorizationTokensForScopesParameters params) async =>
      null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
          ServerAuthorizationTokensForScopesParameters params) async =>
      null;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

class _FauxMultiFactor extends MultiFactorPlatform {
  _FauxMultiFactor(super.auth);
}

class _FauxUtilisateur extends UserPlatform {
  final FauxCompte _compte;

  _FauxUtilisateur(this._compte)
      : super(
          _compte,
          _FauxMultiFactor(_compte),
          PigeonUserDetails(
            userInfo: PigeonUserInfo(uid: 'compte-test', isAnonymous: false, isEmailVerified: true),
            providerData: [],
          ),
        );

  @override
  Future<String?> getIdToken(bool forceRefresh) async {
    if (_compte.delaiJeton case final d?) await Future<void>.delayed(d);
    return 'jeton-de-test';
  }

  @override
  Future<void> delete() async {
    if (_compte.refuseSuppression) throw StateError('requires-recent-login');
    _compte
      ..suppressions += 1
      .._utilisateur = null;
  }
}

/// Lecteur audio de remplacement : comme le vrai, une lecture en boucle ne
/// « finit » jamais.
class FauxLecteurs extends JustAudioPlatform {
  final List<FauxLecteur> crees = [];

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final lecteur = FauxLecteur(request.id);
    crees.add(lecteur);
    return lecteur;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) async =>
      DisposePlayerResponse();

  bool get onEntendLaMusique => crees.any((l) => l.joue);
}

class FauxLecteur extends AudioPlayerPlatform {
  bool joue = false;
  Completer<PlayResponse>? _lecture;
  final _evenements = StreamController<PlaybackEventMessage>.broadcast();

  FauxLecteur(super.id);

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _evenements.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    const duree = Duration(minutes: 1);
    _evenements.add(PlaybackEventMessage(
      processingState: ProcessingStateMessage.ready,
      updateTime: DateTime.now(),
      updatePosition: Duration.zero,
      bufferedPosition: duree,
      duration: duree,
      icyMetadata: null,
      currentIndex: 0,
      androidAudioSessionId: null,
    ));
    return LoadResponse(duration: duree);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) {
    joue = true;
    return (_lecture = Completer<PlayResponse>()).future;
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    joue = false;
    _lecture?.complete(PlayResponse());
    _lecture = null;
    return PauseResponse();
  }

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async {
    joue = false;
    return DisposeResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async => SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async => SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async => SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(SetSkipSilenceRequest request) async =>
      SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async => SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(SetShuffleModeRequest request) async =>
      SetShuffleModeResponse();
  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
          SetAndroidAudioAttributesRequest request) async =>
      SetAndroidAudioAttributesResponse();
  @override
  Future<SetPreferredPeakBitRateResponse> setPreferredPeakBitRate(
          SetPreferredPeakBitRateRequest request) async =>
      SetPreferredPeakBitRateResponse();
}
