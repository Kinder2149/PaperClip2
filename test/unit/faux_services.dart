// Téléphone et service en ligne de remplacement, pour les essais de sauvegarde.
import 'dart:convert';
import 'dart:io';

import 'package:paperclip2/services/cloud/cloud_persistence_port.dart';
import 'package:paperclip2/services/cloud/models/cloud_world_detail.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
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

  void _reseau() {
    if (enPanne) throw StateError('pull_failed_503');
  }

  @override
  Future<void> pushById({
    required String enterpriseId,
    required Map<String, dynamic> snapshot,
    required Map<String, dynamic> metadata,
  }) async {
    _reseau();
    _recevoir(enterpriseId, snapshot);
  }

  @override
  Future<CloudWorldDetail?> pullById({required String enterpriseId}) async {
    _reseau();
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
  Future<CloudStatus> statusById({required String enterpriseId}) async =>
      CloudStatus(exists: !enPanne && emplacement != null, lastSavedAt: modifie);

  @override
  Future<List<CloudIndexEntry>> listParties() async {
    _reseau();
    return [
      if (emplacement != null)
        CloudIndexEntry(enterpriseId: _id!, remoteVersion: 1, lastPushAt: modifie, lastPullAt: null),
    ];
  }

  @override
  Future<void> deleteById({required String enterpriseId}) async {
    _reseau();
    emplacement = null;
  }
}
