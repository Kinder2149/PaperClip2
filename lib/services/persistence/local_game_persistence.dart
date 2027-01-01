import 'package:paperclip2/constants/game_config.dart';

import 'game_persistence_service.dart';
import 'game_snapshot.dart';

/// Implémentation locale de [GamePersistenceService] adossée au
/// système de sauvegarde existant (SaveManagerAdapter / LocalSaveGameManager).
///
/// - `slotId` correspond au nom de sauvegarde (save name).
/// - Le `GameSnapshot` est stocké dans `SaveGame.gameData['gameSnapshot']`.
class LocalGamePersistenceService implements GamePersistenceService {
  /// Clé utilisée dans le gameData pour stocker le snapshot sérialisé.
  static const String snapshotKey = 'gameSnapshot';

  /// À partir de cette version, la partie vient du nouveau jeu (refonte
  /// ClipFactory). Les versions publiées avant refusent de la charger.
  static const int newGameSchemaVersion = 4;

  static const int _latestSupportedSchemaVersion = newGameSchemaVersion;

  const LocalGamePersistenceService();

  @override
  Future<GameSnapshot> migrateSnapshot(GameSnapshot snapshot) async {
    final migratedMetadata = Map<String, dynamic>.from(snapshot.metadata);
    final migratedCore = Map<String, dynamic>.from(snapshot.core);

    // v1 minimal: metadata.schemaVersion + lastActiveAt
    final schemaVersionRaw =
        migratedMetadata['snapshotSchemaVersion'] ?? migratedMetadata['schemaVersion'];
    final schemaVersion = (schemaVersionRaw is num) ? schemaVersionRaw.toInt() : 0;

    // Si on rencontre un snapshot plus récent que ce que l'app sait gérer,
    // on échoue explicitement afin de permettre une restauration backup (sinon erreur).
    if (schemaVersion > _latestSupportedSchemaVersion) {
      throw FormatException(
        'GameSnapshot.schemaVersion=$schemaVersion non supporté (max=$_latestSupportedSchemaVersion)',
      );
    }

    if (schemaVersion < 1) {
      migratedMetadata['schemaVersion'] = 1;
      migratedMetadata['snapshotSchemaVersion'] = 1;
    } else {
      migratedMetadata['schemaVersion'] = schemaVersion;
      migratedMetadata['snapshotSchemaVersion'] = schemaVersion;
    }

    migratedMetadata['appVersion'] ??= GameConstants.VERSION;
    migratedMetadata['saveFormatVersion'] ??= GameConstants.CURRENT_SAVE_FORMAT_VERSION;

    if (migratedMetadata['lastActiveAt'] == null) {
      migratedMetadata['lastActiveAt'] =
          (migratedMetadata['savedAt'] as String?) ?? DateTime.now().toIso8601String();
    }

    if (migratedMetadata['lastOfflineAppliedAt'] == null) {
      migratedMetadata['lastOfflineAppliedAt'] = migratedMetadata['lastActiveAt'];
    }

    // Normaliser les champs de temps au format ISO si possible.
    final lastActiveAtRaw = migratedMetadata['lastActiveAt'];
    if (lastActiveAtRaw is! String || DateTime.tryParse(lastActiveAtRaw) == null) {
      migratedMetadata['lastActiveAt'] = DateTime.now().toIso8601String();
    }
    final lastOfflineAppliedAtRaw = migratedMetadata['lastOfflineAppliedAt'];
    if (lastOfflineAppliedAtRaw is! String || DateTime.tryParse(lastOfflineAppliedAtRaw) == null) {
      migratedMetadata['lastOfflineAppliedAt'] = migratedMetadata['lastActiveAt'];
    }

    return GameSnapshot(
      metadata: migratedMetadata,
      core: migratedCore,
      market: snapshot.market,
      production: snapshot.production,
      stats: snapshot.stats,
    );
  }

}
