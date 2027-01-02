// lib/services/persistence/game_persistence_orchestrator.dart
import 'dart:async';
import 'dart:convert';
// Service d'orchestration de la persistance de l'état de jeu.
//
// Ce service centralise la logique de sauvegarde/chargement/backup
// et délègue au système existant (SaveManagerAdapter, GamePersistenceService),
// afin de garder GameState focalisé sur la logique métier et la sérialisation.

import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/save_game.dart';
import 'package:paperclip2/models/old_game_credit.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';
import 'package:paperclip2/services/cloud/cloud_persistence_port.dart';
import 'package:paperclip2/services/cloud/cloud_persistence_adapter.dart';
import 'package:paperclip2/services/cloud/models/cloud_world_detail.dart';
import 'package:paperclip2/services/auth/firebase_auth_service.dart';
import 'package:paperclip2/services/persistence/game_persistence_service.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/services/persistence/local_game_persistence.dart';
import 'package:paperclip2/services/persistence/old_games.dart';
import 'package:paperclip2/constants/storage_keys.dart';
import 'package:paperclip2/services/persistence/snapshot_validator.dart';
import 'package:paperclip2/services/persistence/sync_result.dart';
import 'package:paperclip2/services/persistence/sync_state.dart';
import 'package:paperclip2/services/save_system/save_validator.dart';
import 'package:paperclip2/services/save_game.dart';
import 'package:paperclip2/models/save_metadata.dart';
import 'package:paperclip2/services/notification_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:paperclip2/utils/logger.dart';
import 'package:paperclip2/screens/conflict_resolution_screen.dart';

// CORRECTION AUDIT P2 #5: Timeouts standardisés et documentés
// 
// Ces timeouts sont différenciés selon le type d'opération pour optimiser
// le compromis entre UX (réactivité) et fiabilité (connexions lentes).

/// Timeout pour sauvegarde locale (écriture disque)
/// Valeur: 10 secondes
/// Justification: Écriture disque rapide, même sur appareils anciens
const Duration kLocalSaveTimeout = Duration(seconds: 10);

/// Timeout pour push cloud (requête HTTP PUT)
/// Valeur: 60 secondes
/// Justification: Connexion 3G lente possible, snapshots volumineux
const Duration kCloudPushTimeout = Duration(seconds: 60);

/// Timeout pour matérialisation cloud (requête HTTP GET + écriture locale)
/// Valeur: 30 secondes
/// Justification: Compromis entre UX (pas trop long) et fiabilité (connexion lente)
const Duration kCloudMaterializeTimeout = Duration(seconds: 30);

enum SaveTrigger {
  autosave,
  importantEvent,
  manual,
  lifecycle,
  backup,
}

enum SavePriority {
  low,
  normal,
  high,
  critical,
}

class SaveRequest {
  final SaveTrigger trigger;
  final SavePriority priority;
  final String slotId;
  final bool isBackup;
  final DateTime requestedAt;
  final String? reason;

  const SaveRequest({
    required this.trigger,
    required this.priority,
    required this.slotId,
    required this.isBackup,
    required this.requestedAt,
    this.reason,
  });
}

const bool _isDebug = !bool.fromEnvironment('dart.vm.product');

/// Service d'orchestration de la persistance pour GameState.
class GamePersistenceOrchestrator {
  GamePersistenceOrchestrator._();

  static final GamePersistenceOrchestrator instance = GamePersistenceOrchestrator._();
  static final Logger _logger = Logger.forComponent('persist');

  final GamePersistenceService _persistence = const LocalGamePersistenceService();
  // Port cloud optionnel (injecté depuis le bootstrap ou un service)
  CloudPersistencePort? _cloudPort;
  // Où afficher l'écran de choix entre deux parties, demandé au moment voulu
  BuildContext? Function()? _navigationContext;
  
  /// IDENTITÉ CANONIQUE (CRITIQUE):
  /// - uid Firebase = identité technique backend (SOURCE DE VÉRITÉ)
  /// - playerId Google Play = identité cosmétique (affichage UI uniquement)
  /// - RÈGLE: Toute logique métier DOIT utiliser uid, JAMAIS playerId
  /// - Backend isole données par uid: players/{uid}/saves/{enterpriseId}
  /// 
  /// Utiliser FirebaseAuthService.instance.currentUser?.uid pour obtenir l'identité
  
  // Mission: mémoire de première sauvegarde par monde pour snapshot "après première save"
  final Set<String> _firstSaveLogged = <String>{};

  static const Duration _backupCooldown = Duration(minutes: 10);
  static const Duration _importantEventCoalesceWindow = Duration(seconds: 2);
  static const Duration _autoSaveDebounceWindow = Duration(seconds: 10);

  final List<SaveRequest> _queue = <SaveRequest>[];
  bool _isPumping = false;
  bool _signInSuggested = false;
  // ZONE D'OMBRE #4: Backup cooldown par enterpriseId au lieu de global
  final Map<String, DateTime> _lastBackupAtByPartie = <String, DateTime>{};
  DateTime? _lastImportantEventEnqueuedAt;
  final Map<String, DateTime> _lastAutoSaveAtBySlot = <String, DateTime>{};
  final Map<String, DateTime> _lastImportantEventAtBySlot = <String, DateTime>{};

  // Etat de synchronisation applicatif
  final ValueNotifier<SyncState> syncState = ValueNotifier<SyncState>(SyncState.ready);

  /// L'écran de choix entre deux versions est ouvert : le démarrage l'attend.
  bool get isAskingPlayer => _isAskingPlayer;
  bool _isAskingPlayer = false;

  /// Compte pour lequel le téléphone et le service en ligne se sont mis
  /// d'accord depuis l'ouverture ou la connexion. Pour tout autre compte, la
  /// comparaison n'a pas abouti ou le joueur n'a pas répondu : rien ne part.
  String? _agreedAccount;

  /// Comparaison en cours, et son compte. Une seule à la fois.
  Completer<SyncResult>? _comparison;
  String? _comparedAccount;

  /// Une sauvegarde faite pendant la comparaison attend encore de partir.
  bool _pushWaiting = false;

  /// La partie telle qu'elle était à son ouverture ou au retour du joueur, avant
  /// son absence. Sert à une réponse en ligne tardive.
  ({Map<String, dynamic> game, DateTime at})? _opening;

  /// La dernière comparaison a échoué : ce qui suit est joué hors connexion.
  bool _isOffline = false;

  /// Passé ce temps, même la production automatique compte comme jouée ici.
  static const Duration _openingWindow = Duration(minutes: 2);

  /// Le compte se ferme : une comparaison encore en cours ne compte plus.
  void forgetAccount() {
    _agreedAccount = null;
    _comparison = null;
    _comparedAccount = null;
  }

  void _checkStillWanted(Object? comparison) {
    if (comparison != null && !identical(comparison, _comparison)) {
      throw StateError('Compte fermé pendant la comparaison');
    }
  }

  /// Question posée et restée sans réponse : elle survit à la fermeture, car les
  /// dates et l'avance des deux parties changent si le joueur continue.
  static String _openChoiceKey(String uid) => 'online_choice_open_$uid';

  // --- Repère : ce que ce téléphone sait de la partie en ligne ---

  static const String _knownPrefix = 'online_known_';
  static const String _sentPrefix = 'online_sent_';
  static const int _knownLimit = 30;

  /// Une version en ligne se reconnaît aux dates écrites par le téléphone qui
  /// l'a envoyée. Elles ne sont jamais comparées à l'heure d'ici, et reviennent
  /// telles quelles du service, contrairement à la date qu'il ajoute lui-même.
  static String _markOf(Map<String, dynamic> snapshot) {
    final metadata = snapshot['metadata'] as Map;
    return '${metadata['enterpriseId']}/${metadata['lastModified']}/${metadata['savedAt']}';
  }

  /// Retient une version en ligne qui n'a plus à être départagée : envoyée d'ici,
  /// reprise ici, ou écartée. [content] : son contenu, s'il est aussi ici.
  ///
  /// Les précédentes sont gardées : un envoi que l'on croyait perdu peut arriver
  /// après le suivant.
  Future<void> _remember(String uid, Map<String, dynamic> online, {String content = '-'}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_knownPrefix$uid';
    final known = [...?prefs.getStringList(key), '${_markOf(online)} $content'];
    final kept = known.skip(known.length > _knownLimit ? known.length - _knownLimit : 0).toList();
    if (!await prefs.setStringList(key, kept)) throw StateError('Repère non enregistré');
  }

  /// Le contenu de cette version en ligne si ce téléphone la connaît ; rien si
  /// un autre l'a écrite depuis.
  static String? _knownContent(SharedPreferences prefs, String uid, Map<String, dynamic> online) {
    final mark = '${_markOf(online)} ';
    return prefs
        .getStringList('$_knownPrefix$uid')
        ?.where((k) => k.startsWith(mark))
        .lastOrNull
        ?.substring(mark.length);
  }

  /// Le dernier contenu d'ici dont on est sûr qu'il est arrivé en ligne.
  static Future<void> _noteSent(String uid, String content) async =>
      (await SharedPreferences.getInstance()).setString('$_sentPrefix$uid', content);

  /// Envoie une partie. Le repère est noté avant : si la réponse se perd, ce
  /// téléphone reconnaîtra quand même son propre envoi.
  Future<void> _send(
    CloudPersistencePort port, {
    required String uid,
    required String enterpriseId,
    required Map<String, dynamic> snapshot,
    required Map<String, dynamic> metadata,
  }) async {
    final content = OldGames.contentOf(snapshot);
    await _remember(uid, snapshot, content: content);
    await port.pushById(enterpriseId: enterpriseId, snapshot: snapshot, metadata: metadata);
    await _noteSent(uid, content);
  }

  /// Ce qui est en ligne maintenant. Android peut figer le jeu entre la demande
  /// et la réponse : une réponse trop ancienne est redemandée.
  Future<CloudWorldDetail?> _readOnline(CloudPersistencePort port, String enterpriseId) async {
    while (true) {
      final asked = DateTime.now();
      final online = await port.pullById(enterpriseId: enterpriseId).timeout(kCloudPushTimeout);
      if (DateTime.now().difference(asked) < kCloudPushTimeout) return online;
    }
  }

  /// Une copie : un instantané partage des listes avec la partie, qui continue.
  void _noteOpening(GameSnapshot game, GameState state) => _opening = (
        game: jsonDecode(jsonEncode(game.toJson())) as Map<String, dynamic>,
        at: state.now,
      );

  /// La partie du téléphone à comparer : celle d'avant l'absence si, depuis
  /// qu'elle est ouverte, le joueur n'a encore rien fait.
  Map<String, dynamic> _beforeOpening(Map<String, dynamic> local, GameState? live) {
    final opening = _opening;
    if (opening == null || live == null) return local;
    return live.now.difference(opening.at) < _openingWindow &&
            OldGames.choicesOf(opening.game) == OldGames.choicesOf(local)
        ? opening.game
        : local;
  }

  /// Ouverture ou remplacement en cours, s'il y en a un.
  Future<void>? _turn;

  /// Ouvrir une partie et la remplacer par la version en ligne se font l'un
  /// après l'autre : sinon l'une effacerait l'autre.
  Future<T> _oneAtATime<T>(Future<T> Function() action) async {
    final before = _turn;
    final done = Completer<void>();
    final mine = _turn = done.future;
    if (before != null) await before;
    try {
      return await action();
    } finally {
      if (identical(_turn, mine)) _turn = null;
      done.complete();
    }
  }

  void resetForTesting() {
    _turn = null;
    _isAskingPlayer = false;
    forgetAccount();
    _pushWaiting = false;
    _opening = null;
    _isOffline = false;
    _navigationContext = null;
    _signInSuggested = false;
    _queue.clear();
    _isPumping = false;
    _lastBackupAtByPartie.clear();
    _lastImportantEventEnqueuedAt = null;
    _lastAutoSaveAtBySlot.clear();
    _lastImportantEventAtBySlot.clear();
  }

  /// Seule forme de date acceptée par le service en ligne : heure universelle,
  /// à la milliseconde. Toute autre fait refuser la sauvegarde entière.
  static String _onlineDate(DateTime date) =>
      DateTime.fromMillisecondsSinceEpoch(date.millisecondsSinceEpoch, isUtc: true).toIso8601String();

  // Assure les champs contractuels requis par le backend et le validateur
  GameSnapshot _normalizeSnapshotContract(GameSnapshot snapshot) {
    final meta = Map<String, dynamic>.from(snapshot.metadata);
    // createdAt: si absent/invalide → savedAt → maintenant
    meta['createdAt'] = _onlineDate(DateTime.tryParse('${meta['createdAt']}') ??
        DateTime.tryParse('${meta['savedAt']}') ??
        DateTime.now());
    // lastModified: toujours présent
    meta['lastModified'] = _onlineDate(DateTime.now());
    // version (contrat): int
    final contractVersion = meta['version'];
    if (contractVersion is! int) {
      // Fixer une valeur entière canonique pour le contrat de snapshot
      meta['version'] = 2;
    }
    return GameSnapshot(
      metadata: meta,
      core: snapshot.core,
      market: snapshot.market,
      production: snapshot.production,
      stats: snapshot.stats,
    );
  }
  /// Supprime l'entrée cloud pour une partie (cloud-only ou non).
  /// Sans [evenIfOther], une autre entreprise que [partieId] reste en ligne : la
  /// comparaison la proposera au joueur.
  Future<void> deleteCloudById({
    required String partieId,
    bool evenIfOther = true,
  }) async {
    final port = _cloudPort;
    if (port == null) {
      throw StateError('Cloud port not configured');
    }
    if (!evenIfOther) {
      final online = await port.pullById(enterpriseId: partieId);
      if (online != null && online.enterpriseId != partieId) return;
    }
    await port.deleteById(enterpriseId: partieId);
  }

  // Injection du port cloud (GPG, HTTP, etc.)
  void setCloudPort(CloudPersistencePort port) {
    final portType = port.runtimeType.toString();
    final isNoop = portType.contains('Noop');
    
    _logger.info('[cloud][config] setCloudPort', code: 'cloud_config', ctx: {
      'portType': portType,
      'isNoop': isNoop,
    });
    _cloudPort = port;
  }

  /// Définit où afficher l'écran de résolution de conflits
  void setNavigationContext(BuildContext? Function() context) {
    _navigationContext = context;
  }

  /// Affiche l'écran de résolution de conflits et retourne le choix de l'utilisateur
  Future<ConflictChoice?> _showConflictResolution({
    required GameSnapshot localSnapshot,
    required GameSnapshot cloudSnapshot,
    required String enterpriseId,
  }) async {
    final context = _navigationContext?.call();
    if (context == null || !context.mounted) {
      _logger.warn('[CONFLICT] Pas de contexte de navigation', code: 'conflict_no_context');
      return null;
    }

    _isAskingPlayer = true;
    try {
      final choice = await Navigator.of(context).push<ConflictChoice>(
        MaterialPageRoute(
          builder: (context) => ConflictResolutionScreen(
            data: ConflictResolutionData(
              localSnapshot: localSnapshot,
              cloudSnapshot: cloudSnapshot,
              enterpriseId: enterpriseId,
            ),
          ),
        ),
      );
      
      _logger.info('[CONFLICT] Choix utilisateur', code: 'conflict_choice', ctx: {
        'choice': choice?.toString() ?? 'null',
        'enterpriseId': enterpriseId,
      });
      
      return choice;
    } catch (e) {
      _logger.error('[CONFLICT] Erreur affichage écran', code: 'conflict_error', ctx: {
        'error': e.toString(),
      });
      return null;
    } finally {
      _isAskingPlayer = false;
    }
  }

  // --- Wrappers locaux (unifié, sans SaveManagerAdapter) ---
  Future<List<SaveGameInfo>> _listSavesViaLocalManager() async {
    final mgr = await LocalSaveGameManager.getInstance();
    final metas = await mgr.listSaves();
    // Construire une vue SaveGameInfo minimale à partir des métadonnées
    return metas
        .map((m) => SaveGameInfo.fromMetadata(m, isBackup: m.name.contains(GameConstants.BACKUP_DELIMITER)))
        .toList();
  }

  // Mission: log un snapshot des mondes (IDs non-backup) pour visibilité A->B
  Future<void> _logWorldsSnapshot({required String codeTag}) async {
    try {
      final metas = await _listSavesViaLocalManager();
      final ids = metas
          .where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER))
          .map((m) => m.id)
          .toList();
      _logger.info('📃 WORLDS-SNAPSHOT', code: codeTag, ctx: {
        'count': ids.length,
        'ids': ids.join(','),
      });
    } catch (_) {}
  }

  Future<SaveGame?> _loadSaveByIdViaLocalManager(String id) async {
    final mgr = await LocalSaveGameManager.getInstance();
    return mgr.loadSave(id);
  }

  Future<SaveMetadata?> _getSaveMetadataByIdViaLocalManager(String id) async {
    final mgr = await LocalSaveGameManager.getInstance();
    return mgr.getSaveMetadata(id);
  }

  Future<SaveGame?> _getLastSaveViaLocalManager() async {
    final mgr = await LocalSaveGameManager.getInstance();
    final metas = await mgr.listSaves();
    if (metas.isEmpty) return null;
    // Préférer la plus récente non-backup si possible
    final regular = metas.where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER)).toList();
    final first = (regular.isNotEmpty ? regular.first : metas.first);
    return mgr.loadSave(first.id);
  }

  Future<void> _deleteSaveByIdViaLocalManager(String id) async {
    final mgr = await LocalSaveGameManager.getInstance();
    await mgr.deleteSave(id);
  }

  /// Boot: vérifie la dernière sauvegarde (si elle existe) et tente une restauration
  /// depuis le backup le plus récent si la sauvegarde semble invalide.
  ///
  /// Note: cette méthode n'applique rien dans le GameState; elle ne fait qu'assurer
  /// que la sauvegarde principale est saine avant d'entrer dans l'UI.
  Future<void> checkAndRestoreLastSaveFromBackupIfNeeded() async {
    // Avant toute restauration : aucune copie de l'ancien jeu ne doit revenir.
    // Un échec arrête le démarrage, avec son explication.
    await OldGames.convertLocalGames();
    try {
      final lastSave = await _getLastSaveViaLocalManager();
      if (lastSave == null) {
        return;
      }
      
      // Utiliser l'ID unique comme base key pour les backups (ID-first)
      final baseKey = lastSave.id;

      ValidationResult validation;
      try {
        final data = lastSave.gameData;
        final snapshotKey = LocalGamePersistenceService.snapshotKey;
        if (!data.containsKey(snapshotKey)) {
          validation = ValidationResult(
            isValid: false,
            errors: ['Snapshot manquant dans la sauvegarde'],
            severity: ValidationSeverity.critical,
          );
        } else {
          final rawSnapshot = data[snapshotKey];
          GameSnapshot? snapshot;
          if (rawSnapshot is Map<String, dynamic>) {
            final snapshotMap = rawSnapshot;
            snapshot = GameSnapshot.fromJson(snapshotMap);
          } else if (rawSnapshot is Map) {
            final snapshotMap = Map<String, dynamic>.from(rawSnapshot);
            snapshot = GameSnapshot.fromJson(snapshotMap);
          } else if (rawSnapshot is String) {
            snapshot = GameSnapshot.fromJsonString(rawSnapshot);
          }

          if (snapshot == null) {
            validation = ValidationResult(
              isValid: false,
              errors: ['Snapshot illisible (format inattendu)'],
              severity: ValidationSeverity.critical,
            );
          } else {
            await _persistence.migrateSnapshot(snapshot);
            validation = ValidationResult(
              isValid: true,
              errors: const [],
              severity: ValidationSeverity.none,
            );
          }
        }
      } catch (e) {
        validation = ValidationResult(
          isValid: false,
          errors: ['Erreur lors de la validation rapide: $e'],
          severity: ValidationSeverity.critical,
        );
      }

      if (validation.severity != ValidationSeverity.critical) {
        return;
      }

      _logger.info(
        'checkAndRestoreLastSaveFromBackupIfNeeded: sauvegarde invalide, tentative de restauration',
        code: 'restore_attempt',
        ctx: {'name': lastSave.name, 'errors': validation.errors.length},
      );

      final saves = await _listSavesViaLocalManager();
      final backups = saves
          .where((save) => save.name.startsWith('$baseKey${GameConstants.BACKUP_DELIMITER}'))
          .toList();

      if (backups.isEmpty) {
        _logger.debug(
          'checkAndRestoreLastSaveFromBackupIfNeeded: aucun backup trouvé',
          code: 'no_backup',
          ctx: {'baseKey': baseKey},
        );
        return;
      }

      backups.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final latestBackupName = backups.first.name;

      try {
        // Résoudre le backup par nom vers son ID, puis charger par ID (ID-first)
        final allMetas = await _listSavesViaLocalManager();
        final match = allMetas.where((m) => m.name == latestBackupName).toList()
          ..sort((a,b)=>b.timestamp.compareTo(a.timestamp));
        if (match.isEmpty) {
          return;
        }
        final backupSave = await _loadSaveByIdViaLocalManager(match.first.id);
        if (backupSave == null) {
          return;
        }

        final restoredSave = SaveGame(
          // Écraser la sauvegarde existante en conservant exactement le même identifiant
          id: lastSave.id,
          name: lastSave.name,
          lastSaveTime: DateTime.now(),
          gameData: backupSave.gameData,
          version: backupSave.version,
          isRestored: true,
        );

        final mgr = await LocalSaveGameManager.getInstance();
        final ok = await mgr.saveGame(restoredSave);
        _logger.info(
          'Restauration depuis backup',
          code: 'restore_result',
          ctx: {'backup': latestBackupName, 'name': lastSave.name, 'ok': ok},
        );
      } catch (e) {
        _logger.warn(
          'Echec restauration depuis backup',
          code: 'restore_fail',
          ctx: {'backup': latestBackupName, 'err': e.toString()},
        );
      }
    } catch (e) {
      _logger.warn('checkAndRestoreLastSaveFromBackupIfNeeded: erreur', code: 'restore_error', ctx: {'err': e.toString()});
    }
  }

  Future<void> requestAutoSave(GameState state, {String? reason}) async {
    if (!state.isInitialized) return;
    // ID-first: utiliser l'identité technique de la partie pour le keying/coalescing
    final pid = state.enterpriseId;
    if (pid == null || pid.isEmpty) return;
    // Anti-rafale: ignorer si une autosave récente a déjà été enfilée pour ce slot
    final now = DateTime.now();
    final lastAuto = _lastAutoSaveAtBySlot[pid];
    if (lastAuto != null && now.difference(lastAuto) < _autoSaveDebounceWindow) {
      return;
    }
    _lastAutoSaveAtBySlot[pid] = now;
    await _enqueue(
      state,
      SaveRequest(
        trigger: SaveTrigger.autosave,
        priority: SavePriority.low,
        slotId: pid,
        isBackup: false,
        requestedAt: now,
        reason: reason,
      ),
    );
  }

  Future<void> requestImportantSave(
    GameState state, {
    String? reason,
    bool always = false,
  }) async {
    if (!state.isInitialized) return;
    final pid = state.enterpriseId;
    if (pid == null || pid.isEmpty) return;

    final now = DateTime.now();
    _lastImportantEventEnqueuedAt ??= now;
    // Anti-rafale: limiter les événements importants par slot sur une fenêtre courte
    final lastImp = _lastImportantEventAtBySlot[pid];
    if (!always &&
        lastImp != null &&
        now.difference(lastImp) < _importantEventCoalesceWindow) {
      return;
    }
    _lastImportantEventAtBySlot[pid] = now;

    await _enqueue(
      state,
      SaveRequest(
        trigger: SaveTrigger.importantEvent,
        priority: SavePriority.normal,
        slotId: pid,
        isBackup: false,
        requestedAt: now,
        reason: reason,
      ),
    );
  }

  Future<void> requestManualSave(
    GameState state, {
    String? slotId,
    String? reason,
  }) async {
    if (!state.isInitialized) return;
    // ID-first: force l'utilisation du enterpriseId, ignore un slotId textuel si fourni
    final pid = state.enterpriseId;
    if (pid == null || pid.isEmpty) return;
    await _enqueue(
      state,
      SaveRequest(
        trigger: SaveTrigger.manual,
        priority: SavePriority.high,
        slotId: pid,
        isBackup: false,
        requestedAt: DateTime.now(),
        reason: reason,
      ),
    );
  }

  Future<void> requestLifecycleSave(GameState state, {String? reason}) async {
    if (!state.isInitialized) return;
    final pid = state.enterpriseId;
    if (pid == null || pid.isEmpty) return;

    final now = DateTime.now();

    await _enqueue(
      state,
      SaveRequest(
        trigger: SaveTrigger.lifecycle,
        // Phase 4: priorité intermédiaire (manual > lifecycle > autosave)
        priority: SavePriority.normal,
        slotId: pid,
        isBackup: false,
        requestedAt: now,
        reason: reason,
      ),
    );

    // ZONE D'OMBRE #4: Vérifier cooldown par enterpriseId
    final baseKey = state.enterpriseId;
    if (baseKey == null || baseKey.isEmpty) {
      // Pas d'ID -> pas de backup (on n'autorise pas de backup sans identifiant)
      return;
    }
    
    final lastBackup = _lastBackupAtByPartie[baseKey];
    final shouldBackup = lastBackup == null || now.difference(lastBackup) >= _backupCooldown;
    if (shouldBackup) {
      final backupName = '$baseKey${GameConstants.BACKUP_DELIMITER}${now.millisecondsSinceEpoch}';
      _lastBackupAtByPartie[baseKey] = now;
      await _enqueue(
        state,
        SaveRequest(
          trigger: SaveTrigger.backup,
          priority: SavePriority.high,
          slotId: backupName,
          isBackup: true,
          requestedAt: now,
          reason: 'lifecycle_backup',
        ),
      );
    }
  }

  Future<void> requestBackup(
    GameState state, {
    required String backupName,
    String? reason,
    bool bypassCooldown = false,
  }) async {
    if (!state.isInitialized || state.enterpriseName == null) return;
    // Identité stricte: refuser les backups si l'ID de partie est absent
    if (state.enterpriseId == null || state.enterpriseId!.isEmpty) return;

    final now = DateTime.now();
    // ZONE D'OMBRE #4: Vérifier cooldown par enterpriseId
    final baseKey = state.enterpriseId;
    if (baseKey == null || baseKey.isEmpty) return;
    
    final lastBackup = _lastBackupAtByPartie[baseKey];
    if (!bypassCooldown && lastBackup != null && now.difference(lastBackup) < _backupCooldown) {
      return;
    }
    _lastBackupAtByPartie[baseKey] = now;

    await _enqueue(
      state,
      SaveRequest(
        trigger: SaveTrigger.backup,
        priority: SavePriority.high,
        slotId: backupName,
        isBackup: true,
        requestedAt: now,
        reason: reason,
      ),
    );
  }

  Future<void> _enqueue(GameState state, SaveRequest request) async {
    // Coalescing autosave: 1 seule autosave en attente par slot.
    if (request.trigger == SaveTrigger.autosave) {
      _queue.removeWhere((r) => r.trigger == SaveTrigger.autosave && r.slotId == request.slotId);
    }

    // Coalescing important events: 1 seule en attente par slot.
    if (request.trigger == SaveTrigger.importantEvent) {
      _queue.removeWhere(
        (r) => r.trigger == SaveTrigger.importantEvent && r.slotId == request.slotId,
      );
    }

    // CORRECTION: Coalescing lifecycle: 1 seule en attente par slot pour éviter tempête de requêtes
    if (request.trigger == SaveTrigger.lifecycle) {
      _queue.removeWhere(
        (r) => r.trigger == SaveTrigger.lifecycle && r.slotId == request.slotId,
      );
    }

    // Anti-rafale complémentaire: si un manual est déjà en file pour ce slot,
    // on peut ignorer les autosave/importantEvent plus faibles.
    final hasManualForSlot = _queue.any((r) => r.slotId == request.slotId && r.trigger == SaveTrigger.manual);
    if (hasManualForSlot && (request.trigger == SaveTrigger.autosave || request.trigger == SaveTrigger.importantEvent)) {
      return;
    }

    _queue.add(request);

    _logger.info(
      '[SAVE-QUEUE] enqueue',
      code: 'save_queue_enqueue',
      ctx: {
        'trigger': request.trigger.toString(),
        'priority': request.priority.toString(),
        'enterpriseId': request.slotId,
        'backup': request.isBackup,
        'queue': _queue.length,
      },
    );

    // Ne pas bloquer le thread appelant: lancer la pompe en tâche de fond
    Future.microtask(() => _pump(state));
  }

  SaveRequest _pickNext() {
    // Priorité puis ancienneté.
    _queue.sort((a, b) {
      final p = b.priority.index.compareTo(a.priority.index);
      if (p != 0) return p;
      return a.requestedAt.compareTo(b.requestedAt);
    });
    return _queue.removeAt(0);
  }

  Future<void> _pump(GameState state) async {
    if (_isPumping) return;
    _isPumping = true;
    try {
      syncState.value = SyncState.syncing;
      while (_queue.isNotEmpty) {
        final next = _pickNext();
        try {
          _logger.info(
            '[SAVE-PUMP] pump_start',
            code: 'save_pump_start',
            ctx: {
              'trigger': next.trigger.toString(),
              'enterpriseId': next.slotId,
              'backup': next.isBackup,
            },
          );
          // ID-first: pour les sauvegardes non-backup, interpréter slotId comme enterpriseId
          final isBackupName = next.isBackup || next.slotId.contains(GameConstants.BACKUP_DELIMITER);
          // Sécurité monde courant: si l'utilisateur a changé de monde entre l'enqueue et l'exécution,
          // éviter toute écriture sur un monde non courant. On ne traite que si l'identité correspond.
          if (!isBackupName) {
            final currentPid = state.enterpriseId;
            if (currentPid == null || currentPid.isEmpty || currentPid != next.slotId) {
              _logger.warn('[SAVE-PUMP] Skip request: monde courant différent', code: 'save_skip_world_mismatch', ctx: {
                'requestedWorldId': next.slotId,
                'currentWorldId': currentPid ?? '',
                'trigger': next.trigger.toString(),
              });
              // On ignore cette requête pour éviter une confusion entre mondes
              continue;
            }
          }
          // CORRECTION #7: Séparer timeouts local (10s) et cloud (60s)
          // Sauvegarde locale doit être rapide, push cloud peut être lent sur connexion 3G
          try {
            if (isBackupName) {
              // Backup : timeout court (local only)
              await saveGame(state, next.slotId).timeout(
                kLocalSaveTimeout,
                onTimeout: () {
                  _logger.error('[SAVE-PUMP] Timeout backup', code: 'save_timeout_backup', ctx: {
                    'slotId': next.slotId,
                    'timeout': kLocalSaveTimeout.inSeconds,
                  });
                  throw TimeoutException('Backup timeout après ${kLocalSaveTimeout.inSeconds}s');
                },
              );
            } else {
              // Sauvegarde normale : timeout local court (10s)
              // Le push cloud sera fait séparément avec timeout long (60s)
              await saveGameById(state).timeout(
                kLocalSaveTimeout,
                onTimeout: () {
                  _logger.error('[SAVE-PUMP] Timeout local save', code: 'save_timeout_local', ctx: {
                    'enterpriseId': state.enterpriseId,
                    'timeout': kLocalSaveTimeout.inSeconds,
                  });
                  throw TimeoutException('Local save timeout après ${kLocalSaveTimeout.inSeconds}s');
                },
              );
            }
          } on TimeoutException catch (e) {
            _logger.error('[SAVE-PUMP] Save timeout détecté', code: 'save_timeout_caught', ctx: {
              'error': e.toString(),
              'slotId': next.slotId,
            });
            rethrow;
          }
          try {
            _logger.info('[WORLD-SAVE] done', code: 'world_save_done', ctx: {
              'enterpriseId': isBackupName ? next.slotId : next.slotId,
              'type': next.trigger.toString(),
              'backup': isBackupName,
            });
          } catch (_) {}
          // CORRECTION: Push cloud centralisé ici après chaque save réussie (sauf backups)
          if (!isBackupName) {
            try {
              final pid = next.slotId;
              if (pid != null && pid.isNotEmpty) {
                // P0-1: Utiliser uid Firebase comme identité canonique
                final uid = FirebaseAuthService.instance.currentUser?.uid;
                if (uid != null && uid.isNotEmpty) {
                  // CORRECTION #7: Timeout cloud long (60s) pour connexions lentes
                  if (_agreedAccount == uid) {
                    await pushCloudById(
                      enterpriseId: pid,
                      state: state,
                      uid: uid, // ✅ Identité Firebase canonique
                      reason: 'pump_auto_push_${next.trigger.toString()}',
                    ).timeout(
                      kCloudPushTimeout,
                      onTimeout: () {
                        _logger.warn('[PUMP] Timeout cloud push - marquage pending', code: 'pump_cloud_timeout', ctx: {
                          'enterpriseId': pid,
                          'timeout': kCloudPushTimeout.inSeconds,
                        });
                        throw TimeoutException('Cloud push timeout après ${kCloudPushTimeout.inSeconds}s');
                      },
                    );
                  }
                  // Pas encore d'accord, ou plus : comparer d'abord, sans
                  // retenir les sauvegardes du téléphone.
                  if (_agreedAccount != uid) _compareAgain(uid, state);
                } else {
                  // P0-1: uid Firebase manquant (utilisateur non connecté)
                  _logger.warn('[PUMP] uid Firebase manquant, marquage pending', code: 'pump_no_uid', ctx: {
                    'enterpriseId': pid,
                  });
                  
                  // Marquer comme pending pour retry au prochain login
                  try {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('pending_identity_$pid', DateTime.now().toIso8601String());
                  } catch (_) {}
                  
                  // P0-1: Notification utilisateur (uid Firebase requis)
                  // Une seule fois par ouverture : la partie est déjà en sécurité ici.
                  if (!_signInSuggested) {
                    _signInSuggested = true;
                    NotificationManager.instance.showNotification(
                      message: 'Partie enregistrée sur ce téléphone\n'
                               'Pour la retrouver ailleurs : connexion Google, dans les réglages.',
                      level: NotificationLevel.INFO,
                    );
                  }
                }
              }
            } on TimeoutException catch (e) {
              // CORRECTION #7: Gérer timeout cloud spécifiquement
              _logger.warn('[PUMP] Timeout cloud push (60s)', code: 'pump_cloud_timeout', ctx: {
                'error': e.toString(),
                'enterpriseId': next.slotId,
              });
              
              // Marquer comme pending pour retry
              try {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('pending_identity_${next.slotId}', DateTime.now().toIso8601String());
              } catch (_) {}
              
              // Notification timeout spécifique
              NotificationManager.instance.showNotification(
                message: 'Partie gardée sur ce téléphone\nElle partira en ligne à ta prochaine connexion.',
                level: NotificationLevel.INFO,
                duration: const Duration(seconds: 5),
              );
            } catch (e) {
              // CORRECTION #6: Logger et notifier au lieu d'avaler l'exception
              _logger.error('[PUMP] Push cloud échoué', code: 'pump_push_error', ctx: {
                'error': e.toString(),
                'enterpriseId': next.slotId,
              });
              
              // Marquer comme pending pour retry
              try {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('pending_identity_${next.slotId}', DateTime.now().toIso8601String());
              } catch (_) {}
              
              // Notification contextuelle selon le type d'erreur
              final errorMsg = e.toString().toLowerCase();
              String userMessage = 'La sauvegarde en ligne n\'a pas abouti\nTa partie est gardée sur ce téléphone.';
              
              if (errorMsg.contains('network') || errorMsg.contains('socket')) {
                userMessage = 'Partie gardée sur ce téléphone\nElle partira en ligne à ta prochaine connexion.';
              } else if (errorMsg.contains('auth') || errorMsg.contains('token') || errorMsg.contains('unauthorized')) {
                userMessage = 'Reconnecte-toi pour enregistrer ta partie en ligne';
              } else if (errorMsg.contains('cloud_disabled') || errorMsg.contains('noop')) {
                userMessage = 'La sauvegarde en ligne est indisponible\nTa partie est gardée sur ce téléphone.';
              }
              
              NotificationManager.instance.showNotification(
                message: userMessage,
                level: NotificationLevel.WARNING,
                duration: const Duration(seconds: 5),
              );
            }
          }
          // Mission: après la toute première sauvegarde d'un monde, logguer le snapshot des mondes
          try {
            if (!isBackupName) {
              final wid = state.enterpriseId ?? next.slotId;
              if (wid.isNotEmpty && !_firstSaveLogged.contains(wid)) {
                _firstSaveLogged.add(wid);
                await _logWorldsSnapshot(codeTag: 'worlds_snapshot_after_first_save');
              }
            }
          } catch (_) {}
        } catch (e) {
          _logger.warn('pump: erreur', code: 'pump_error', ctx: {'err': e.toString()});
          if (next.trigger == SaveTrigger.lifecycle) {
            try {
              final now = DateTime.now();
              final baseKey = state.enterpriseId ?? (state.enterpriseName ?? 'default');
              final backupName =
                  '$baseKey${GameConstants.BACKUP_DELIMITER}${now.millisecondsSinceEpoch}';
              await saveGame(state, backupName);
            } catch (_) {
              // Best-effort seulement.
            }
          }
        }
      }
    } finally {
      _isPumping = false;
      // Revenir en état prêt si file vidée
      if (_queue.isEmpty) {
        // Si une erreur globale est détectée précédemment on ne la conserve pas bloquante
        syncState.value = SyncState.ready;
      }
    }
  }

  /// Sauvegarde complète de l'état de jeu courant.
  /// ID-first: utilise `state.enterpriseId` si présent; sinon fallback legacy par nom.
  /// MISSION STABILISATION: Push cloud automatique pour toutes les sauvegardes (cloud-first strict).
  Future<void> saveGame(GameState state, String name) async {
    if (!state.isInitialized) {
      throw SaveError('NOT_INITIALIZED', "Le jeu n'est pas initialisé");
    }

    try {
      // PR3 (A2): écriture snapshot-only.
      // On n'écrit plus le payload legacy complet (prepareGameData) afin d'éviter
      // les divergences + faciliter l'évolution de schéma.
      final snapshot = state.toSnapshot();
      // Cohérence identité: pour les sauvegardes non-backup, enterpriseId du snapshot doit correspondre
      final bool isBackupName = name.contains(GameConstants.BACKUP_DELIMITER);
      if (!isBackupName) {
        final snapPartieId = snapshot.metadata['enterpriseId'];
        if (snapPartieId is! String || snapPartieId.isEmpty) {
          throw SaveError('PARTIE_ID_MISSING', 'Snapshot sans metadata.enterpriseId');
        }
        if (state.enterpriseId != null && state.enterpriseId!.isNotEmpty && snapPartieId != state.enterpriseId) {
          throw SaveError('PARTIE_ID_MISMATCH', 'metadata.enterpriseId ne correspond pas à la partie courante');
        }
      }
      // Normalisation contrat (timestamps/version)
      final normalized = _normalizeSnapshotContract(snapshot);
      // Validation stricte du snapshot avant toute persistance
      final snapValidationSaveGame = SnapshotValidator.validate(normalized);
      if (!snapValidationSaveGame.isValid) {
        final msg = snapValidationSaveGame.errors.map((e) => e.toString()).join('; ');
        throw SaveError('SNAPSHOT_INVALID', 'Snapshot invalide: ' + msg);
      }
      final gameData = <String, dynamic>{
        LocalGamePersistenceService.snapshotKey: normalized.toJson(),
      };

      // Identité stricte: l'ID technique de la partie est obligatoire pour toute sauvegarde non-backup
      String? existingId = state.enterpriseId;
      if (isBackupName) {
        // Backups: toujours une nouvelle entrée indépendante de l'ID de la partie
        existingId = null;
      } else {
        if (existingId == null || existingId.isEmpty) {
          throw SaveError('MISSING_ID', 'ID de partie absent: impossible de sauvegarder sans identifiant technique');
        }
      }

      final saveData = SaveGame(
        id: existingId,
        name: name,
        lastSaveTime: DateTime.now(),
        gameData: gameData,
        version: GameConstants.VERSION,
      );

      final mgr = await LocalSaveGameManager.getInstance();
      await mgr.saveGame(saveData);
      if (isBackupName) await _pruneBackups({name.split(GameConstants.BACKUP_DELIMITER).first});
      // CORRECTION: Push cloud supprimé ici - géré uniquement par la queue via _pump()
      // pour éviter les cascades de requêtes simultanées
    } catch (e) {
      if (_isDebug) {
        _logger.warn('saveGame: ERREUR: $e', code: 'save_error');
      }
      rethrow;
    }
  }

  /// Ne garde que les dernières copies de secours. Les archives d'avant la
  /// refonte ne font pas partie de cette liste.
  Future<void> _pruneBackups(Set<String> keys) async {
    try {
      final mgr = await LocalSaveGameManager.getInstance();
      for (final key in keys) {
        await mgr.applyBackupRetention(enterpriseId: key);
      }
    } catch (_) {}
  }

  /// Une seule entreprise par joueur : retire celles que [keepId] remplace, et
  /// leurs copies de secours. L'archive d'avant la refonte reste.
  Future<void> deleteOtherEnterprises(String keepId) async {
    final prefs = await SharedPreferences.getInstance();
    for (final save in await _listSavesViaLocalManager()) {
      if (save.id == keepId || save.name.startsWith('$keepId${GameConstants.BACKUP_DELIMITER}')) {
        continue;
      }
      await _deleteSaveByIdViaLocalManager(save.id);
      await prefs.remove('pending_identity_${save.id}');
      await prefs.remove('pending_cloud_push_${save.id}');
    }
  }

  /// Nouvelle API ID-first: sauvegarder la partie courante par identifiant technique.
  /// Conserve le nom affichable actuel via `state.enterpriseName`.
  /// MISSION STABILISATION: Push cloud automatique pour toutes les sauvegardes (cloud-first strict).
  /// Faux si le téléphone refuse l'écriture.
  Future<bool> saveGameById(GameState state) async {
    if (!state.isInitialized) {
      throw SaveError('NOT_INITIALIZED', "Le jeu n'est pas initialisé");
    }
    // ID obligatoire pour toute sauvegarde standard
    final existingId = state.enterpriseId;
    if (existingId == null || existingId.isEmpty) {
      throw SaveError('MISSING_ID', 'ID de partie absent: impossible de sauvegarder sans identifiant technique');
    }
    try {
      final snapshot = state.toSnapshot();
      // Cohérence identité (ID-first): enterpriseId du snapshot doit correspondre
      final snapPartieId = snapshot.metadata['enterpriseId'];
      if (snapPartieId is! String || snapPartieId.isEmpty) {
        throw SaveError('PARTIE_ID_MISSING', 'Snapshot sans metadata.enterpriseId');
      }
      if (snapPartieId != existingId) {
        throw SaveError('PARTIE_ID_MISMATCH', 'metadata.enterpriseId ne correspond pas à la partie courante');
      }
      // Normalisation contrat (timestamps/version)
      final normalized = _normalizeSnapshotContract(snapshot);
      final snapValidationSaveById = SnapshotValidator.validate(normalized);
      if (!snapValidationSaveById.isValid) {
        final msg = snapValidationSaveById.errors.map((e) => e.toString()).join('; ');
        throw SaveError('SNAPSHOT_INVALID', 'Snapshot invalide: ' + msg);
      }
      final gameData = <String, dynamic>{
        LocalGamePersistenceService.snapshotKey: normalized.toJson(),
      };
      final saveData = SaveGame(
        id: existingId,
        name: state.enterpriseName ?? existingId,
        lastSaveTime: DateTime.now(),
        gameData: gameData,
        version: GameConstants.VERSION,
      );

      final mgr = await LocalSaveGameManager.getInstance();
      return await mgr.saveGame(saveData);
      // CORRECTION: Push cloud supprimé ici - géré uniquement par la queue via _pump()
      // pour éviter les cascades de requêtes simultanées
    } catch (e) {
      if (_isDebug) {
        _logger.warn('saveGameById: ERREUR: $e', code: 'save_by_id_error');
      }
      rethrow;
    }
  }

  /// Sauvegarde automatique déclenchée lors d'événements importants.
  Future<void> saveOnImportantEvent(GameState state, {bool always = false}) async {
    await requestImportantSave(state, reason: 'legacy_saveOnImportantEvent', always: always);
  }

  // Chargement par nom supprimé: utiliser loadGameById(state, id)

  Future<GameSnapshot?> _loadSnapshotIfPresent(
    GameState state,
    String name,
    Map<String, dynamic> gameData,
  ) async {
    try {
      final snapshotKey = LocalGamePersistenceService.snapshotKey;
      if (!gameData.containsKey(snapshotKey)) {
        return null;
      }

      final rawSnapshot = gameData[snapshotKey];
      GameSnapshot? snapshot;

      if (rawSnapshot is Map<String, dynamic>) {
        snapshot = GameSnapshot.fromJson(rawSnapshot);
      } else if (rawSnapshot is Map) {
        snapshot = GameSnapshot.fromJson(Map<String, dynamic>.from(rawSnapshot));
      } else if (rawSnapshot is String) {
        snapshot = GameSnapshot.fromJsonString(rawSnapshot);
      }

      if (snapshot == null) {
        throw FormatException(
          'GameSnapshot illisible: type inattendu (${rawSnapshot.runtimeType})',
        );
      }

      try {
        final now = DateTime.now();
        // L'identifiant écrit dans la partie : c'est lui que la restauration cherche.
        final savedId = snapshot.metadata['enterpriseId'];
        final baseKey = savedId is String && savedId.isNotEmpty ? savedId : (state.enterpriseId ?? name);
        final backupName = '$baseKey${GameConstants.BACKUP_DELIMITER}${now.millisecondsSinceEpoch}';
        final backupData = <String, dynamic>{
          LocalGamePersistenceService.snapshotKey: rawSnapshot,
        };
        final backupSave = SaveGame(
          name: backupName,
          lastSaveTime: now,
          gameData: backupData,
          version: GameConstants.VERSION,
        );
        final mgr = await LocalSaveGameManager.getInstance();
        await mgr.saveGame(backupSave);
      } catch (_) {}

      final migrated = await _persistence.migrateSnapshot(snapshot);
      // Partie lisible : les copies en trop peuvent partir, y compris celles
      // rangées sous le nom de l'entreprise par les versions précédentes.
      await _pruneBackups({'${snapshot.metadata['enterpriseId']}', name});
      if (_isDebug) {
        _logger.debug('loadGame: GameSnapshot appliqué avec succès', code: 'load_ok', ctx: {'name': name});
      }
      return migrated;
    } catch (e) {
      if (_isDebug) {
        _logger.warn('loadGame: erreur lors du chargement du GameSnapshot: $e', code: 'load_error');
      }

      // PR3 (B2/X): snapshot présent mais invalide -> pas de fallback legacy.
      // On remonte l'erreur pour déclencher une tentative de restauration depuis backup.
      if (e is Exception) {
        rethrow;
      }
    }

    return null;
  }

  Future<bool> _tryRestoreFromBackupsAndLoad(GameState state, String baseName) async {
    try {
      // Utiliser en priorité l'identifiant technique connu sur l'état; sinon
      // retomber sur le nom/baseName fourni par l'appelant (id quand disponible).
      final pid = (state.enterpriseId == null || state.enterpriseId!.isEmpty) ? baseName : state.enterpriseId!;
      if (pid.isEmpty) {
        // Sans identité exploitable on ne peut pas cibler les backups
        return false;
      }
      final saves = await _listSavesViaLocalManager();
      final backups = saves
          .where((save) => save.name.startsWith('$pid${GameConstants.BACKUP_DELIMITER}'))
          .toList();

      List<SaveGameInfo> candidateBackups = backups;

      if (candidateBackups.isEmpty) {
        return false;
      }

      candidateBackups.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      for (final backup in candidateBackups) {
        try {
          // Résoudre l'ID réel du backup à partir de son nom
          final metas = await _listSavesViaLocalManager();
          final match = metas.where((m) => m.name == backup.name).toList()
            ..sort((a,b)=>b.timestamp.compareTo(a.timestamp));
          if (match.isEmpty) continue;
          final bSave = await _loadSaveByIdViaLocalManager(match.first.id);
          if (bSave == null) continue;
          // Extraire le snapshot du backup et vérifier sa migrabilité
          final data = bSave.gameData;
          final key = LocalGamePersistenceService.snapshotKey;
          if (!data.containsKey(key)) continue;
          Map<String, dynamic>? snapJson;
          final raw = data[key];
          if (raw is Map) {
            snapJson = Map<String, dynamic>.from(raw as Map);
          } else if (raw is String) {
            final snap = GameSnapshot.fromJsonString(raw);
            if (snap != null) snapJson = snap.toJson();
          }
          if (snapJson == null) continue;
          // Tester migration; si échec → passer au backup suivant
          try {
            final migrated = await _persistence.migrateSnapshot(GameSnapshot.fromJson(snapJson));
            snapJson = migrated.toJson();
          } catch (_) {
            continue;
          }
          // Écrire le contenu validé du backup sous l'identifiant technique cible (pid)
          final restored = SaveGame(
            id: pid,
            name: pid,
            lastSaveTime: DateTime.now(),
            gameData: { LocalGamePersistenceService.snapshotKey: snapJson },
            version: bSave.version,
            isRestored: true,
          );
          final mgr = await LocalSaveGameManager.getInstance();
          final ok = await mgr.saveGame(restored);
          if (!ok) continue;
          // Charger strictement par identifiant technique
          await _loadGame(state, pid, allowRestore: false);
          return true;
        } catch (_) {
          // On essaie le backup suivant.
        }
      }

      return false;
    } catch (_) {
      return false;
    }
  }

  Future<List<SaveGameInfo>> listSaves() {
    return _listSavesViaLocalManager();
  }

  // Legacy supprimé: deleteSaveByName(name)

  // --- ID-first wrappers (compatibilité ascendante conservée) ---
  Future<void> deleteSaveById(String id) {
    return _deleteSaveByIdViaLocalManager(id);
  }

  /// Supprime TOUTES les sauvegardes locales (entreprises, backups et archives).
  /// À utiliser lors d'un reset complet — garantit l'absence de résidus
  /// d'anciens formats (ex: saves "monde" migrées avec un UUID différent).
  Future<void> deleteAllLocalSaves() async {
    final mgr = await LocalSaveGameManager.getInstance();
    final metas = await mgr.listSaves();
    for (final meta in metas) {
      try {
        await mgr.deleteSave(meta.id);
      } catch (_) {}
    }
    // Ce que la liste ne montre pas : archives d'avant la refonte et restes.
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      if (key.startsWith(StorageKeys.saveDataPrefix) ||
          key.startsWith(StorageKeys.saveMetadataPrefix) ||
          key.startsWith(StorageKeys.oldGameArchivePrefix) ||
          key.startsWith(_knownPrefix) ||
          key.startsWith(_sentPrefix)) {
        await prefs.remove(key);
      }
    }
    _logger.info('[DELETE-ALL] Toutes les sauvegardes locales supprimées',
        code: 'delete_all_local', ctx: {'count': metas.length});
  }

  // Legacy supprimé: saveExists(name)

  /// Chargement complet d'une partie par identifiant technique (ID-first).
  ///
  /// Cette méthode sélectionne la sauvegarde par `id` puis applique le même
  /// pipeline de chargement que `loadGame`, y compris le traitement snapshot-first
  /// et la migration. Elle évite d'utiliser un nom arbitraire comme clé de lookup.
  Future<void> loadGameById(GameState state, String id) =>
      _oneAtATime(() => _loadGame(state, id));

  Future<void> _loadGame(GameState state, String id, {bool allowRestore = true}) async {
    await OldGames.convertLocalGames();
    // CORRECTION POST-AUDIT: Matérialisation automatique des mondes cloud-only
    // Vérifier si le monde existe localement avant de tenter le chargement
    final localMeta = await _getSaveMetadataByIdViaLocalManager(id);
    
    if (localMeta == null) {
      // Monde absent localement → tenter matérialisation depuis cloud
      // CORRECTION: Indicateur téléchargement cloud + notification utilisateur
      print('🔥🔥🔥 [LOAD] Monde absent localement, tentative matérialisation | enterpriseId=$id 🔥🔥🔥');
      
      try {
        syncState.value = SyncState.downloading;
      } catch (_) {}
      
      // CORRECTION: Notification utilisateur visible
      NotificationManager.instance.showNotification(
        message: 'Je récupère ta partie en ligne…',
        level: NotificationLevel.INFO,
        duration: const Duration(seconds: 2),
      );
      
      _logger.info('[LOAD] Monde absent localement, tentative matérialisation cloud', code: 'load_materialize_attempt', ctx: {
        'enterpriseId': id,
      });
      
      try {
        // CORRECTION: Timeout de 30 secondes pour éviter blocage indéfini
        final materialized = await materializeFromCloud(enterpriseId: id).timeout(
          kCloudMaterializeTimeout,
          onTimeout: () {
            _logger.error('[LOAD] Timeout matérialisation cloud', code: 'load_materialize_timeout', ctx: {
              'enterpriseId': id,
              'timeout': kCloudMaterializeTimeout.inSeconds,
            });
            throw TimeoutException('Téléchargement trop long (${kCloudMaterializeTimeout.inSeconds}s) - vérifie ta connexion');
          },
        );
        
        if (!materialized) {
          throw StateError('Monde introuvable (local et cloud): $id');
        }
        
        _logger.info('[LOAD] Monde matérialisé depuis cloud avec succès', code: 'load_materialize_success', ctx: {
          'enterpriseId': id,
        });
        
        // CORRECTION: Notification succès
        NotificationManager.instance.showNotification(
          message: 'Ta partie est retrouvée',
          level: NotificationLevel.SUCCESS,
          duration: const Duration(seconds: 2),
        );
        
        // Remettre en état ready après téléchargement
        try {
          syncState.value = SyncState.ready;
        } catch (_) {}
      } on TimeoutException catch (e) {
        _logger.error('[LOAD] Timeout matérialisation cloud', code: 'load_materialize_timeout_caught', ctx: {
          'enterpriseId': id,
          'error': e.toString(),
        });
        
        // Notification erreur timeout
        NotificationManager.instance.showNotification(
          message: 'Ta partie en ligne n\'arrive pas\nVérifie ta connexion.',
          level: NotificationLevel.ERROR,
          duration: const Duration(seconds: 5),
        );
        
        try {
          syncState.value = SyncState.error;
        } catch (_) {}
        rethrow;
      } catch (e) {
        print('🔥🔥🔥 [LOAD] EXCEPTION matérialisation: ${e.toString()} 🔥🔥🔥');
        
        _logger.error('[LOAD] Échec matérialisation cloud', code: 'load_materialize_error', ctx: {
          'enterpriseId': id,
          'error': e.toString(),
        });
        
        // CORRECTION: Notification erreur avec message contextuel
        final errorStr = e.toString().toLowerCase();
        String userMessage = '❌ Échec téléchargement de la partie';
        
        if (errorStr.contains('network') || errorStr.contains('connection')) {
          userMessage = '📡 Erreur réseau - vérifie ta connexion';
        } else if (errorStr.contains('cloud_disabled')) {
          userMessage = '☁️ Cloud désactivé - active-le dans les paramètres';
        } else if (errorStr.contains('not_found')) {
          userMessage = '🔍 Partie introuvable dans le cloud';
        }
        
        NotificationManager.instance.showNotification(
          message: userMessage,
          level: NotificationLevel.ERROR,
          duration: const Duration(seconds: 5),
        );
        
        // Remettre en état error
        try {
          syncState.value = SyncState.error;
        } catch (_) {}
        rethrow;
      }
    }
    
    try {
      var save = await _loadSaveByIdViaLocalManager(id);
      
      // CORRECTION CRITIQUE: Fallback cloud si sauvegarde absente localement
      // Scénario: monde créé sur appareil A, login sur appareil B → local vide mais cloud contient le monde
      if (save == null) {
        // Présente mais illisible : la dernière copie de secours d'abord.
        if (allowRestore && await _tryRestoreFromBackupsAndLoad(state, id)) return;
        _logger.warn('[LOAD] Sauvegarde locale absente, tentative matérialisation cloud', 
          code: 'load_fallback_cloud', ctx: {'enterpriseId': id});
        
        // Vérifier état du CloudPort avant tentative
        final port = _cloudPort;
        if (port == null || port is NoopCloudPersistenceAdapter) {
          _logger.error('[LOAD] CloudPort inactif - impossible de matérialiser', 
            code: 'load_cloud_disabled', ctx: {
              'enterpriseId': id,
              'portType': port?.runtimeType.toString() ?? 'null',
            });
          throw StateError(
            'CLOUD_DISABLED: Cette partie existe uniquement dans le cloud. '
            'Active la synchronisation cloud dans les paramètres pour y accéder.'
          );
        }
        
        try {
          final materialized = await materializeFromCloud(enterpriseId: id);
          if (materialized) {
            _logger.info('[LOAD] Matérialisation cloud réussie, rechargement local',
              code: 'load_cloud_success', ctx: {'enterpriseId': id});
            save = await _loadSaveByIdViaLocalManager(id);
          } else {
            _logger.error('[LOAD] Matérialisation échouée - partie introuvable cloud', 
              code: 'load_cloud_not_found', ctx: {'enterpriseId': id});
            throw StateError(
              'WORLD_NOT_FOUND: Cette partie n\'existe ni localement ni dans le cloud. '
              'Elle a peut-être été supprimée sur un autre appareil.'
            );
          }
        } catch (e) {
          // Analyser le type d'erreur pour message approprié
          final errorStr = e.toString().toLowerCase();
          
          if (errorStr.contains('cloud_disabled')) {
            rethrow; // Message déjà clair
          } else if (errorStr.contains('world_not_found')) {
            rethrow; // Message déjà clair
          } else if (errorStr.contains('socketexception') || 
                     errorStr.contains('timeoutexception') ||
                     errorStr.contains('network') ||
                     errorStr.contains('connection')) {
            _logger.error('[LOAD] Erreur réseau lors matérialisation', 
              code: 'load_network_error', ctx: {
                'enterpriseId': id,
                'error': e.toString(),
              });
            throw StateError(
              'NETWORK_ERROR: Impossible de télécharger cette partie depuis le cloud. '
              'Vérifie ta connexion internet et réessaie.'
            );
          } else if (errorStr.contains('not_authenticated') || 
                     errorStr.contains('token_unavailable') ||
                     errorStr.contains('unauthorized')) {
            _logger.error('[LOAD] Erreur authentification lors matérialisation', 
              code: 'load_auth_error', ctx: {
                'enterpriseId': id,
                'error': e.toString(),
              });
            throw StateError(
              'AUTH_ERROR: Ta session a expiré. '
              'Reconnecte-toi pour accéder à tes parties cloud.'
            );
          } else {
            _logger.error('[LOAD] Erreur inconnue lors matérialisation', 
              code: 'load_unknown_error', ctx: {
                'enterpriseId': id,
                'error': e.toString(),
              });
            throw StateError(
              'SYNC_ERROR: Impossible de charger cette partie (${e.toString().split(':').first}). '
              'Réessaie ou contacte le support si le problème persiste.'
            );
          }
        }
      }
      
      if (save == null) {
        _logger.error('[LOAD] Sauvegarde toujours null après matérialisation', 
          code: 'load_still_null', ctx: {'enterpriseId': id});
        throw StateError(
          'LOAD_ERROR: Échec du chargement de la partie après téléchargement. '
          'Réessaie ou vérifie l\'espace de stockage disponible.'
        );
      }
      final String name = save.name;
      final Map<String, dynamic> gameData = save.gameData;

      // Snapshot-first identique à loadGame()
      final snapshot = await _loadSnapshotIfPresent(state, name, gameData);
      if (snapshot != null) {
        state.applyLoadedGameDataWithoutSnapshot(name, <String, dynamic>{});
        state.applySnapshot(snapshot);
        await state.finishLoadGameAfterSnapshot(name, <String, dynamic>{});
        if (!_isOffline) _noteOpening(snapshot, state);
        state.requestAbsence();
        try {
          await saveGame(state, name);
        } catch (_) {}
        return;
      }

      // Migration depuis legacy si aucun snapshot trouvé
      state.applyLoadedGameDataWithoutSnapshot(name, gameData);
      await state.finishLoadGameAfterSnapshot(name, gameData);
      try {
        await saveGame(state, name);
      } catch (_) {}
    } catch (e) {
      // Aligner le comportement de fallback de loadGame()
      if (allowRestore && e is FormatException) {
        // En cas de snapshot corrompu, tenter restauration en utilisant l'identité
        // fournie à l'appel (id) comme baseName si l'état ne possède pas encore enterpriseId.
        final restored = await _tryRestoreFromBackupsAndLoad(state, id);
        if (restored) return;
      }
      if (_isDebug) {
        _logger.error('[SAVE] loadGameById: ERREUR: '+e.toString());
      }
      rethrow;
    }
    
    // CORRECTION: Vérification d'intégrité post-chargement
    final loadedId = state.enterpriseId;
    if (loadedId != id) {
      _logger.error('[LOAD] ⚠️ INCOHÉRENCE CRITIQUE: enterpriseId ne correspond pas', 
        code: 'load_id_mismatch', ctx: {
          'expected': id,
          'actual': loadedId,
        });
      throw StateError(
        'LOAD_ID_MISMATCH: L\'identité de la partie chargée ne correspond pas.\n'
        'Attendu: $id\n'
        'Obtenu: $loadedId\n'
        'Cela indique une corruption des données ou un bug dans le système de sauvegarde.'
      );
    }
    
    _logger.info('[LOAD] ✅ Vérification d\'intégrité réussie', code: 'load_integrity_ok', ctx: {
      'enterpriseId': id,
      'gameName': state.enterpriseName,
    });
  }

  // --- Cloud (Option A: cloud par partie) ---
  
  /// NOUVEAU: Retry automatique avec backoff exponentiel sur erreur réseau
  Future<void> _retryWithBackoff({
    required Future<void> Function() operation,
    required String operationName,
    int maxRetries = 3,
    Duration initialDelay = const Duration(seconds: 2),
  }) async {
    int attempt = 0;
    Duration delay = initialDelay;
    
    while (attempt < maxRetries) {
      try {
        await operation();
        return; // Succès
      } catch (e) {
        attempt++;
        
        if (attempt >= maxRetries) {
          _logger.error('[RETRY] $operationName échoué après $maxRetries tentatives', 
            code: 'retry_exhausted', ctx: {'error': e.toString()});
          rethrow;
        }
        
        // Vérifier si erreur réseau temporaire
        final errorStr = e.toString().toLowerCase();
        final isNetworkError = errorStr.contains('socketexception') ||
                              errorStr.contains('timeoutexception') ||
                              errorStr.contains('httpexception') ||
                              errorStr.contains('network') ||
                              errorStr.contains('connection');
        
        if (!isNetworkError) {
          rethrow; // Erreur non réseau, ne pas retry
        }
        
        _logger.warn('[RETRY] $operationName tentative $attempt/$maxRetries échouée, retry dans ${delay.inSeconds}s',
          code: 'retry_attempt', ctx: {'error': e.toString()});
        
        await Future.delayed(delay);
        delay *= 2; // Backoff exponentiel
      }
    }
  }
  
  /// Push snapshot vers le cloud
  /// 
  /// [uid] : Identité Firebase canonique (source de vérité)
  /// [enterpriseId] : UUID v4 de la partie
  /// [state] : État complet du jeu à sauvegarder
  /// [reason] : Raison du push (pour logs/debug)
  ///
  /// Sans effet tant que le téléphone et le service en ligne ne se sont pas mis
  /// d'accord pour ce compte ([onPlayerConnected]).
  Future<void> pushCloudById({
    required String enterpriseId,
    required GameState state,
    required String uid, // ✅ Identité Firebase canonique
    String? reason,
  }) async {
    final port = _cloudPort;
    if (port == null) {
      throw StateError('Cloud port not configured');
    }
    if (_isDebug) {
      _logger.info('[cloud][start] pushCloudById', code: 'cloud_start', ctx: {
        'enterpriseId': enterpriseId,
        if (reason != null) 'reason': reason,
      });
    }
    // P0-1: Vérification stricte uid Firebase - lever exception si manquant
    if (uid.isEmpty) {
      _logger.error('[cloud][error] pushCloudById - uid Firebase manquant', code: 'cloud_no_uid', ctx: {
        'enterpriseId': enterpriseId,
        'uid': uid,
      });
      
      // CORRECTION AUDIT #2: Marquer comme pending avec timestamp pour TTL (7 jours)
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('pending_identity_'+enterpriseId, DateTime.now().toIso8601String());
      } catch (_) {}
      
      try {
        syncState.value = SyncState.pendingIdentity;
      } catch (_) {}
      
      // P0-1: LEVER UNE EXCEPTION au lieu de return silencieux
      throw StateError('UID_REQUIRED: Utilisateur non authentifié (uid Firebase manquant) pour enterpriseId=$enterpriseId');
    }
    if (_agreedAccount != uid) {
      _logger.info('[cloud] Comparaison pas encore faite, rien n\'est envoyé', code: 'cloud_not_agreed', ctx: {
        'enterpriseId': enterpriseId,
      });
      return;
    }
    String displayName = state.enterpriseName;
    try {
      final metaLocal = await _getSaveMetadataByIdViaLocalManager(enterpriseId);
      if (metaLocal != null && (metaLocal.name).isNotEmpty) {
        displayName = metaLocal.name;
      }
    } catch (_) {}
    if (displayName.isEmpty) displayName = enterpriseId;
    // P2-1: Métadonnées minimales - timestamps gérés server-side
    final meta = <String, dynamic>{
      'enterpriseId': enterpriseId,
      'gameVersion': GameConstants.VERSION,
      // P2-1: savedAt supprimé - backend génère updated_at server-side
      'name': displayName,
      // P0-1: Attachement obligatoire au joueur cloud (uid Firebase)
      'uid': uid, // Identité Firebase canonique
      if (reason != null) 'reason': reason,
    };
    // Le joueur a pu se déconnecter pendant un envoi lent : une partie fermée
    // n'écrase pas celle en ligne. La copie du téléphone partira à la prochaine
    // connexion.
    void checkStillOpen() {
      if (state.enterpriseId != enterpriseId) throw StateError('Partie fermée pendant l\'envoi');
      if (_agreedAccount != uid) throw StateError('Nouvelle comparaison pendant l\'envoi');
    }

    try {
      // NOUVEAU: Retry automatique avec backoff exponentiel
      await _retryWithBackoff(
        operation: () async {
          final allowed = await _prepareOnlineSlot(
            port,
            uid: uid,
            enterpriseId: enterpriseId,
            snapshot: state.toSnapshot().toJson(),
            onOldGame: (credit) async {
              checkStillOpen();
              state.receiveOldGame(credit);
              await saveGameById(state);
            },
          );
          if (!allowed) return;
          checkStillOpen();
          final snap = _normalizeSnapshotContract(state.toSnapshot()).toJson();
          await _send(port, uid: uid, enterpriseId: enterpriseId, snapshot: snap, metadata: meta);
        },
        operationName: 'pushCloudById($enterpriseId)',
      );
      
      // Succès: nettoyer les flags de pending
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('pending_cloud_push_'+enterpriseId);
        await prefs.remove('pending_identity_'+enterpriseId);
      } catch (_) {}
      // TOUJOURS logger le succès, même en production
      _logger.info('[cloud][success] pushCloudById', code: 'cloud_success', ctx: {
        'enterpriseId': enterpriseId,
      });
    } catch (e, stackTrace) {
      // TOUJOURS logger les erreurs, même en production
      _logger.error('[cloud][error] pushCloudById failed', code: 'cloud_error', ctx: {
        'enterpriseId': enterpriseId,
        'error': e.toString(),
        'stackTrace': stackTrace.toString().split('\n').take(5).join('\n'),
      });
      try {
        syncState.value = SyncState.error;
      } catch (_) {}
      // Ne pas rethrow pour éviter de crasher l'app
    }
  }

  /// Regarde l'unique emplacement en ligne avant d'y écrire. Une ancienne partie
  /// y est d'abord archivée, et ce qu'elle vaut est versé par [onOldGame].
  /// Faux s'il contient une partie du nouveau jeu plus avancée : elle reste, et
  /// la prochaine synchronisation décide. Faux aussi pour une autre entreprise,
  /// ou pour une version qu'un autre téléphone a écrite, quelle que soit son
  /// avance : il faut à nouveau comparer.
  Future<bool> _prepareOnlineSlot(
    CloudPersistencePort port, {
    required String uid,
    required String enterpriseId,
    required Map<String, dynamic> snapshot,
    required Future<void> Function(OldGameCredit credit) onOldGame,
  }) async {
    final online = await _readOnline(port, enterpriseId);
    if (online == null || online.snapshot.isEmpty) return true;
    if (OldGames.isOld(online.snapshot)) {
      await onOldGame(await _archiveOnlineGame(online));
      return true;
    }
    final known = _knownContent(await SharedPreferences.getInstance(), uid, online.snapshot) != null;
    if (online.enterpriseId != enterpriseId || !(known || OldGames.isUntouched(online.snapshot))) {
      _logger.warn('[cloud] Partie en ligne venue d\'ailleurs, non remplacée', code: 'cloud_kept_other', ctx: {
        'enterpriseId': enterpriseId,
        'onlineId': online.enterpriseId,
      });
      _agreedAccount = null;
      return false;
    }
    final allowed = OldGames.compareProgress(online.snapshot, snapshot) <= 0;
    if (!allowed) {
      _logger.warn('[cloud] Partie en ligne plus avancée, non remplacée', code: 'cloud_kept_ahead', ctx: {
        'enterpriseId': enterpriseId,
      });
    }
    return allowed;
  }

  Future<OldGameCredit> _archiveOnlineGame(CloudWorldDetail online) async {
    await OldGames.archive(online.enterpriseId, jsonEncode(online.snapshot));
    return OldGames.creditFrom(online.snapshot);
  }

  /// CORRECTION CRITIQUE: Hook pour déclencher la synchronisation complète post-connexion
  /// Cette méthode est appelée par le listener Firebase dans main.dart après login réussi.
  /// 
  /// Flux complet:
  /// 1. Sync toutes les parties depuis le cloud (téléchargement)
  /// 2. Retry des pushes en attente (parties créées hors-ligne)
  /// 
  /// P0-1: Le paramètre [playerId] est DEPRECATED, il contient uid Firebase
  /// Retourne SyncResult pour permettre feedback utilisateur et retry si nécessaire.
  /// [state] : la partie en cours, si le joueur se connecte en jouant.
  ///
  /// Une comparaison déjà en cours pour ce compte est partagée. Tant qu'elle n'a
  /// pas abouti, rien n'est envoyé.
  Future<SyncResult> onPlayerConnected({required String playerId, GameState? state}) =>
      _compareOnce(playerId, state,
          (comparison) => _compareAndRetry(comparison, playerId: playerId, state: state));

  /// [compare] ne lève jamais.
  Future<SyncResult> _compareOnce(
    String uid,
    GameState? state,
    Future<SyncResult> Function(Completer<SyncResult> comparison) compare,
  ) async {
    final running = _comparison;
    if (running != null && _comparedAccount == uid) return running.future;
    final mine = _comparison = Completer<SyncResult>();
    _comparedAccount = uid;
    _agreedAccount = null;
    _pushWaiting = false;
    final result = await compare(mine);
    if (identical(_comparison, mine)) {
      _comparison = null;
      _opening = null;
      _isOffline = _agreedAccount != uid;
      if (_pushWaiting && !_isOffline && state != null) {
        unawaited(requestImportantSave(state, reason: 'after_comparison', always: true));
      }
    }
    mine.complete(result);
    return result;
  }

  /// Téléphone et service en ligne sont d'accord pour ce compte.
  Future<void> _agree(String uid, Object? comparison) async {
    _checkStillWanted(comparison);
    _agreedAccount = uid;
    try {
      await (await SharedPreferences.getInstance()).remove(_openChoiceKey(uid));
    } catch (_) {}
  }

  /// La comparaison n'a pas abouti (réseau, écran absent) ou n'est plus valable :
  /// chaque sauvegarde la retente, sans l'attendre.
  void _compareAgain(String uid, GameState state) {
    final port = _cloudPort;
    if (_comparison != null) _pushWaiting = true;
    if (port == null || port is NoopCloudPersistenceAdapter || _comparison != null) return;
    unawaited(onPlayerConnected(playerId: uid, state: state));
  }

  /// Ne lève jamais.
  Future<SyncResult> _compareAndRetry(
    Completer<SyncResult> comparison, {
    required String playerId,
    GameState? state,
  }) async {
    if (kDebugMode) {
      _logger.info('[PLAYER-CONNECTED] Début synchronisation complète | playerId=$playerId', 
        code: 'player_connected_start');
    }
    
    try {
      // 1. Synchronisation complète depuis le cloud (télécharge toutes les parties)
      if (kDebugMode) {
        _logger.info('[PLAYER-CONNECTED] Calling syncAllWorldsFromCloud() | playerId=$playerId', 
          code: 'player_connected_sync_call');
      }
      final syncResult = await syncAllWorldsFromCloud(
        playerId: playerId,
        state: state,
        comparison: comparison,
      );
      
      if (kDebugMode) {
        _logger.info('[PLAYER-CONNECTED] syncAllWorldsFromCloud() returned | result=${syncResult.status} isSuccess=${syncResult.isSuccess}', 
          code: 'player_connected_sync_returned');
      }
      
      _logger.info('[PLAYER-CONNECTED] Sync cloud terminée', code: 'player_connected_sync_done', ctx: {
        'result': syncResult.name,
        'isSuccess': syncResult.isSuccess,
      });
      
      // 2. Retry des pushes en attente (parties créées hors-ligne)
      try {
        await retryPendingCloudPushes();
        _logger.info('[PLAYER-CONNECTED] Retry pushes terminé', code: 'player_connected_retry_done');
      } catch (e) {
        _logger.warn('[PLAYER-CONNECTED] Erreur retry pushes (non bloquant)', code: 'player_connected_retry_error', ctx: {
          'error': e.toString(),
        });
        // Erreur non bloquante, on continue
      }
      
      _logger.info('[PLAYER-CONNECTED] Synchronisation complète terminée', code: 'player_connected_complete', ctx: {
        'finalResult': syncResult.name,
      });
      
      return syncResult;
    } catch (e) {
      _logger.error('[PLAYER-CONNECTED] Erreur critique synchronisation', code: 'player_connected_error', ctx: {
        'error': e.toString(),
      });
      return SyncResult.networkError;
    }
  }

  /// Le joueur revient dans sa partie : relit celle en ligne, qu'un autre
  /// téléphone a pu continuer. À appeler avant de compter l'absence, et avant que
  /// le jeu reparte. Rien ne part en ligne d'ici la réponse.
  ///
  /// Rien s'il n'y a pas de compte relié. Ne lève jamais.
  Future<void>? compareOnReturn(GameState state) {
    final port = _cloudPort;
    final enterpriseId = state.enterpriseId ?? '';
    if (port == null || port is NoopCloudPersistenceAdapter || enterpriseId.isEmpty) return null;
    String? uid;
    try {
      uid = FirebaseAuthService.instance.currentUser?.uid;
    } catch (_) {
      // Service de connexion jamais démarré : le jeu repart sans lui.
    }
    if (uid == null || uid.isEmpty) return null;
    final account = uid;
    if (_comparison == null) _noteOpening(state.toSnapshot(), state);
    return _compareOnce(account, state, (comparison) async {
      try {
        final agreed = await _syncWithOnlineGame(
          enterpriseId: enterpriseId,
          playerId: account,
          state: state,
          comparison: comparison,
        );
        if (agreed) await _agree(account, comparison);
        return const SyncResult(status: SyncStatus.success);
      } catch (e) {
        _logger.warn('[SYNC] Relecture au retour impossible', code: 'sync_return_error', ctx: {
          'enterpriseId': enterpriseId,
          'error': e.toString(),
        });
        return SyncResult.networkError;
      }
    });
  }

  /// Met d'accord le téléphone et l'unique emplacement en ligne.
  ///
  /// - Une ancienne partie en ligne est archivée, jamais reprise ; ce qu'elle
  ///   vaut est versé une seule fois à la partie du nouveau jeu.
  /// - Même entreprise : si personne d'autre n'a écrit en ligne, le téléphone
  ///   continue. Sinon la partie en ligne est reprise quand tout ce qui a été joué
  ///   ici y était déjà arrivé, et le joueur choisit dans le cas contraire.
  /// - Même entreprise, mais aucun repère (première ouverture après la mise à
  ///   jour) : la plus avancée gagne, la plus récente à égalité ; le joueur choisit
  ///   quand l'avance et la date se contredisent.
  /// - Entre deux entreprises commencées, le joueur choisit toujours.
  ///
  /// Faux si les deux parties restent à départager.
  ///
  /// [playerId] : identité Firebase.
  /// [state] : la partie en cours, s'il y en a une.
  /// [comparison] : la comparaison servie, abandonnée si le compte se ferme.
  Future<bool> _syncWithOnlineGame({
    required String enterpriseId,
    required String playerId,
    GameState? state,
    Object? comparison,
  }) async {
    final port = _cloudPort;
    if (port == null) return false;

    final online = await _readOnline(port, enterpriseId);
    // Relu à chaque fois : la partie peut s'ouvrir pendant que le joueur choisit.
    GameState? inPlay() => (state?.enterpriseId ?? '').isNotEmpty ? state : null;
    await _turn;
    _checkStillWanted(comparison);
    final local = inPlay()?.toSnapshot().toJson() ?? await _latestLocalGame();
    final localId = (local?['metadata'] as Map?)?['enterpriseId'] as String?;

    Future<void> keepLocal(OldGameCredit? credit, {bool freeSlot = false}) async {
      await _oneAtATime(() async {
        final live = inPlay();
        if (credit != null) {
          if (live != null) {
            live.receiveOldGame(credit);
          } else {
            await _storeGame(await OldGames.withCredits(local!, [credit]));
          }
        }
        if (live != null) await saveGameById(live);
      });
      // Départagée : elle ne sera pas prise pour une nouvelle version d'ailleurs.
      if (online != null && !OldGames.isOld(online.snapshot)) {
        await _remember(playerId, online.snapshot);
      }
      if (freeSlot) await port.deleteById(enterpriseId: enterpriseId).timeout(kCloudPushTimeout);
      await pushCloudFromSaveId(enterpriseId: localId!, uid: playerId, reason: 'sync_keep_local')
          .timeout(kCloudPushTimeout);
    }

    if (online == null || online.snapshot.isEmpty) {
      if (local != null) await keepLocal(null);
      return true;
    }

    if (OldGames.isOld(online.snapshot)) {
      if (local != null) {
        await keepLocal(await _archiveOnlineGame(online));
        return true;
      }
      await _storeGame(await _newGameFromOnline(online));
      await pushCloudFromSaveId(
          enterpriseId: online.enterpriseId, uid: playerId, reason: 'sync_old_game_replaced');
      return true;
    }

    Future<bool> keepOnline(CloudWorldDetail online) async {
      final credit = local == null ? null : OldGames.creditIn(local);
      await _oneAtATime(() async {
        await _storeGame(
          credit == null ? online.snapshot : await OldGames.withCredits(online.snapshot, [credit]),
          live: inPlay(),
        );
        final content = OldGames.contentOf(online.snapshot);
        await _remember(playerId, online.snapshot, content: content);
        await _noteSent(playerId, content);
        if (localId != null && localId != online.enterpriseId) {
          await _deleteSaveByIdViaLocalManager(localId);
        }
      });
      return true;
    }

    if (local == null) return keepOnline(online);

    final prefs = await SharedPreferences.getInstance();
    final played = _beforeOpening(local, inPlay());
    final progress = OldGames.compareProgress(online.snapshot, played);
    final onlineCredit = OldGames.creditIn(online.snapshot);
    final sameEnterprise = localId == online.enterpriseId;
    final content = OldGames.contentOf(played);
    if (sameEnterprise) {
      final known = _knownContent(prefs, playerId, online.snapshot);
      if (known != null) {
        // Personne d'autre n'a écrit. Arrivée en ligne, même sans réponse.
        await _noteSent(playerId, known);
        if (progress > 0) return keepOnline(online);
        if (known != OldGames.contentOf(local)) await keepLocal(onlineCredit);
        return true;
      }
      if (OldGames.contentOf(online.snapshot) == content) {
        await _remember(playerId, online.snapshot, content: content);
        await _noteSent(playerId, content);
        return true;
      }
    }
    if (OldGames.isUntouched(online.snapshot)) {
      await keepLocal(onlineCredit, freeSlot: !sameEnterprise);
      return true;
    }
    if (OldGames.isUntouched(local)) return keepOnline(online);

    final openChoiceKey = _openChoiceKey(playerId);
    final hasMark = prefs
            .getStringList('$_knownPrefix$playerId')
            ?.any((known) => known.startsWith('${online.enterpriseId}/')) ??
        false;
    if (sameEnterprise && hasMark) {
      // Écrite par un autre téléphone, après avoir reçu tout ce qui a été joué ici.
      if (content == prefs.getString('$_sentPrefix$playerId')) return keepOnline(online);
    } else if (sameEnterprise && !(prefs.getBool(openChoiceKey) ?? false)) {
      DateTime? writtenAt(Map<String, dynamic> game) =>
          DateTime.tryParse('${(game['metadata'] as Map)['lastModified']}');
      final localAt = writtenAt(played);
      final onlineAt = writtenAt(online.snapshot);
      Duration lead(DateTime? at) =>
          at == null || localAt == null ? Duration.zero : at.difference(localAt);
      bool contradicts(Duration lead) =>
          lead.abs() > const Duration(minutes: 5) && lead.isNegative != progress < 0;
      // L'heure du téléphone qui a envoyé et celle du service doivent toutes deux
      // contredire l'avance : sinon, c'est l'heure d'un téléphone qui est fausse.
      if (progress == 0 ||
          !contradicts(lead(onlineAt)) ||
          !contradicts(lead(online.updatedAtDateTime))) {
        if (progress > 0 || (progress == 0 && lead(onlineAt) > Duration.zero)) {
          return keepOnline(online);
        }
        await keepLocal(onlineCredit);
        return true;
      }
    }

    await prefs.setBool(openChoiceKey, true);
    final choice = await _showConflictResolution(
      localSnapshot: GameSnapshot.fromJson(local),
      cloudSnapshot: GameSnapshot.fromJson(online.snapshot),
      enterpriseId: enterpriseId,
    );
    if (choice == null) {
      NotificationManager.instance.showNotification(
        message: 'Choix reporté : les deux parties sont gardées pour l\'instant.',
        level: NotificationLevel.WARNING,
        duration: const Duration(seconds: 3),
      );
      return false;
    }
    // La partie en ligne a pu changer pendant que le joueur réfléchissait.
    final CloudWorldDetail? current;
    try {
      _checkStillWanted(comparison);
      current = await _readOnline(port, enterpriseId);
      _checkStillWanted(comparison);
      if (current != null &&
          (current.enterpriseId != online.enterpriseId || OldGames.isOld(current.snapshot))) {
        return _syncWithOnlineGame(
          enterpriseId: current.enterpriseId,
          playerId: playerId,
          state: state,
          comparison: comparison,
        );
      }
      if (choice == ConflictChoice.keepLocal) {
        // Libérer l'emplacement : sinon la partie plus avancée y resterait.
        await port.deleteById(enterpriseId: enterpriseId).timeout(kCloudPushTimeout);
      }
    } catch (_) {
      NotificationManager.instance.showNotification(
        message: 'Pas de connexion : les deux parties sont gardées.\nJe te redemanderai.',
        level: NotificationLevel.WARNING,
        duration: const Duration(seconds: 5),
      );
      rethrow;
    }
    if (choice == ConflictChoice.keepLocal) {
      await keepLocal(onlineCredit);
    } else {
      await keepOnline(current ?? online);
    }
    NotificationManager.instance.showNotification(
      message: choice == ConflictChoice.keepLocal
          ? 'C\'est noté : tu continues la partie du téléphone.'
          : 'C\'est noté : tu continues la partie en ligne.',
      level: NotificationLevel.SUCCESS,
      duration: const Duration(seconds: 5),
    );
    return true;
  }

  /// Nouvelle partie d'un joueur dont l'ancienne n'existait plus qu'en ligne.
  Future<Map<String, dynamic>> _newGameFromOnline(CloudWorldDetail online) async => OldGames.startOver(
        enterpriseId: online.enterpriseId,
        name: online.name,
        old: online.snapshot,
        credits: [await _archiveOnlineGame(online)],
      );

  /// La partie du téléphone : la dernière enregistrée, hors copies de secours.
  Future<Map<String, dynamic>?> _latestLocalGame() async {
    final metas = (await _listSavesViaLocalManager())
        .where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER));
    for (final meta in metas) {
      final raw = (await _loadSaveByIdViaLocalManager(meta.id))
          ?.gameData[LocalGamePersistenceService.snapshotKey];
      if (raw is Map) return Map<String, dynamic>.from(raw);
      if (raw is String) return GameSnapshot.fromJsonString(raw).toJson();
    }
    return null;
  }

  /// Enregistre une partie sur le téléphone et, si [live] est en train d'être
  /// jouée, l'y charge aussitôt : elle réécrirait sinon la précédente.
  Future<void> _storeGame(Map<String, dynamic> snapshot, {GameState? live}) async {
    final metadata = snapshot['metadata'] as Map;
    final id = metadata['enterpriseId'] as String;
    final name = metadata['enterpriseName'] as String? ?? id;
    if (live != null) {
      final game = GameSnapshot.fromJson(snapshot);
      live.applyLoadedGameDataWithoutSnapshot(name, <String, dynamic>{});
      live.applySnapshot(game);
      await live.finishLoadGameAfterSnapshot(name, <String, dynamic>{});
      live.requestAbsence();
      await saveGameById(live);
      return;
    }
    final mgr = await LocalSaveGameManager.getInstance();
    final saved = await mgr.saveGame(SaveGame(
      id: id,
      name: name,
      lastSaveTime: DateTime.now(),
      gameData: {LocalGamePersistenceService.snapshotKey: snapshot},
      version: GameConstants.VERSION,
    ));
    if (!saved) throw StateError('Sauvegarde locale refusée pour $id');
  }

  /// Pousse au cloud le snapshot stocké pour une sauvegarde identifiée, sans charger l'UI
  /// - Lit la sauvegarde locale (par ID)
  /// - Extrait `gameSnapshot` depuis le `gameData`
  /// - Envoie via le port cloud avec des métadonnées minimales
  Future<void> pushCloudFromSaveId({
    required String enterpriseId,
    required String uid,
    String? reason,
  }) async {
    final port = _cloudPort;
    if (port == null) {
      throw StateError('Cloud port not configured');
    }
    if (_isDebug) {
      _logger.info('[cloud][start] pushCloudFromSaveId', code: 'cloud_start', ctx: {
        'enterpriseId': enterpriseId,
        if (reason != null) 'reason': reason,
      });
    }
    // P0-1: Vérification stricte uid Firebase - lever exception si manquant
    // L'UI DOIT savoir que la sauvegarde a échoué pour informer l'utilisateur
    if (uid.isEmpty) {
      _logger.error('[cloud][error] pushCloudFromSaveId - uid Firebase manquant', code: 'cloud_no_uid', ctx: {
        'enterpriseId': enterpriseId,
        'uid': uid,
      });
      
      // CORRECTION AUDIT #2: Marquer comme pending avec timestamp pour TTL (7 jours)
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('pending_identity_'+enterpriseId, DateTime.now().toIso8601String());
      } catch (_) {}
      
      try {
        syncState.value = SyncState.pendingIdentity;
      } catch (_) {}
      
      // P0-1: LEVER UNE EXCEPTION au lieu de return silencieux
      throw StateError('UID_REQUIRED: Utilisateur non authentifié (uid Firebase manquant) pour enterpriseId=$enterpriseId');
    }
    final save = await _loadSaveByIdViaLocalManager(enterpriseId);
    if (save == null) {
      throw StateError('Sauvegarde introuvable pour id=$enterpriseId');
    }
    final data = save.gameData;
    final key = LocalGamePersistenceService.snapshotKey;
    if (!data.containsKey(key)) {
      throw StateError('Snapshot absent dans la sauvegarde id=$enterpriseId');
    }
    Map<String, dynamic>? snapshot;
    final raw = data[key];
    if (raw is Map) {
      snapshot = Map<String, dynamic>.from(raw as Map);
    } else if (raw is String) {
      final snap = GameSnapshot.fromJsonString(raw);
      if (snap != null) snapshot = snap.toJson();
    }
    if (snapshot == null) {
      throw StateError('Snapshot illisible pour id=$enterpriseId');
    }
    // P2-1: Métadonnées minimales - timestamps gérés server-side
    final meta = <String, dynamic>{
      'enterpriseId': enterpriseId,
//       'gameMode': save.gameMode == GameMode.COMPETITIVE ? 'COMPETITIVE' : 'INFINITE',
      'gameVersion': save.version,
      // P2-1: savedAt supprimé - backend génère updated_at server-side
      'name': save.name,
      // P0-1: Attachement obligatoire au joueur cloud (uid Firebase)
      'uid': uid, // ✅ Identité Firebase canonique
      if (reason != null) 'reason': reason,
    };
    // Télémétrie: tentative
    final sw = Stopwatch()..start();
    try {
      _logger.info('worlds_put_attempt', code: 'worlds_put_attempt', ctx: {
        'enterpriseId': enterpriseId,
        'reason': reason ?? 'unspecified',
      });
      var toSend = snapshot;
      if (OldGames.isOld(toSend)) throw StateError('Ancienne partie : jamais envoyée en ligne');
      final allowed = await _prepareOnlineSlot(
        port,
        uid: uid,
        enterpriseId: enterpriseId,
        snapshot: toSend,
        onOldGame: (credit) async {
          toSend = await OldGames.withCredits(toSend, [credit]);
          await _storeGame(toSend);
        },
      );
      if (!allowed) return;
      await _send(
        port,
        uid: uid,
        enterpriseId: enterpriseId,
        snapshot: _normalizeSnapshotContract(GameSnapshot.fromJson(toSend)).toJson(),
        metadata: meta,
      );
      // Succès: nettoyer le flag pending_identity
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('pending_identity_'+enterpriseId);
      } catch (_) {}
      sw.stop();
      _logger.info('worlds_put_success', code: 'worlds_put_success', ctx: {
        'enterpriseId': enterpriseId,
        'latency_ms': sw.elapsedMilliseconds,
      });
      if (_isDebug) {
        _logger.info('[cloud][success] pushCloudFromSaveId', code: 'cloud_success', ctx: {
          'enterpriseId': enterpriseId,
          'latency_ms': sw.elapsedMilliseconds,
        });
      }
    } catch (e) {
      // Notifier l'UI d'un état d'erreur pour surfacing non silencieux
      try {
        syncState.value = SyncState.error;
      } catch (_) {}
      sw.stop();
      // Extraire un code HTTP s'il est présent dans le message d'erreur de l'adaptateur
      int? httpCode;
      String cause = 'unknown';
      try {
        final msg = e.toString();
        final m = RegExp(r'push_failed_(\\d{3})').firstMatch(msg);
        if (m != null) {
          httpCode = int.tryParse(m.group(1) ?? '');
          cause = (httpCode == 401) ? 'auth' : 'server';
        }
      } catch (_) {}
      
      _logger.error('[cloud] pushCloudFromSaveId failed', code: 'worlds_put_failure', ctx: {
        'enterpriseId': enterpriseId,
        'latency_ms': sw.elapsedMilliseconds,
        if (httpCode != null) 'http_code': httpCode,
        'cause_category': cause,
        'error': e.toString(),
      });
      if (_isDebug) {
        _logger.warn('[cloud][backoff] pushCloudFromSaveId', code: 'cloud_backoff', ctx: {
          'enterpriseId': enterpriseId,
          if (httpCode != null) 'http_code': httpCode,
        });
      }
      rethrow;
    }
  }

  /// Matérialise localement une partie à partir du cloud (écrit snapshot-only sous l'ID)
  Future<bool> materializeFromCloud({required String enterpriseId}) async {
    _logger.info('[MATERIALIZE] START', code: 'materialize_start', ctx: {'enterpriseId': enterpriseId});
    
    final port = _cloudPort;
    if (port == null) {
      _logger.error('[MATERIALIZE] Cloud port null', code: 'materialize_no_port');
      throw StateError('Cloud port not configured');
    }
    
    _logger.info('[MATERIALIZE] Calling pullById', code: 'materialize_pull');
    final detail = await port.pullById(enterpriseId: enterpriseId);
    
    if (detail == null) {
      _logger.warn('[MATERIALIZE] World not found in cloud', code: 'materialize_not_found', ctx: {
        'enterpriseId': enterpriseId,
      });
      return false;
    }
    
    if (detail.snapshot.isEmpty) {
      _logger.error('[MATERIALIZE] Empty snapshot', code: 'materialize_empty_snapshot', ctx: {
        'enterpriseId': enterpriseId,
      });
      return false;
    }
    final snapshot = OldGames.isOld(detail.snapshot) ? await _newGameFromOnline(detail) : detail.snapshot;
    
    final name = detail.name ?? enterpriseId;
    final version = detail.gameVersion ?? GameConstants.VERSION;
    
    _logger.info('[MATERIALIZE] Creating SaveGame', code: 'materialize_create_save', ctx: {
      'enterpriseId': enterpriseId,
      'name': name,
      'version': version,
    });
    
    final save = SaveGame(
      id: enterpriseId,
      name: name,
      lastSaveTime: DateTime.now(),
      gameData: {LocalGamePersistenceService.snapshotKey: snapshot},
      version: version,
    );
    
    final mgr = await LocalSaveGameManager.getInstance();
    final result = await mgr.saveGame(save);
    
    _logger.info('[MATERIALIZE] Result', code: 'materialize_result', ctx: {
      'enterpriseId': enterpriseId,
      'success': result,
    });
    
    return result;
  }

  /// MISSION STABILISATION: Retente les pushes cloud pour les mondes marqués pending_identity.
  /// Utilisé après reconnexion pour pousser les mondes créés hors-ligne.
  /// 
  /// CORRECTION AUDIT #2: Implémente TTL (7 jours) et limite de retry (3 tentatives).
  Future<void> retryPendingCloudPushes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // P0-1: Utiliser uid Firebase comme identité canonique
      final uid = FirebaseAuthService.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        _logger.warn('[RETRY] uid Firebase manquant, skip retry', code: 'retry_no_uid');
        return;
      }
      if (_agreedAccount != uid) return;
      
      final metas = await _listSavesViaLocalManager();
      int successCount = 0;
      int failureCount = 0;
      int expiredCount = 0;
      int limitReachedCount = 0;
      
      for (final m in metas.where((e) => !e.isBackup)) {
        final keyIdentity = 'pending_identity_'+m.id;
        final keyRetryCount = 'pending_identity_retry_'+m.id;
        
        // CORRECTION AUDIT #2: Vérifier si le flag existe (maintenant String avec timestamp)
        final pendingTimestamp = prefs.getString(keyIdentity);
        if (pendingTimestamp == null) continue;
        
        // CORRECTION AUDIT #2: Vérifier TTL (7 jours)
        try {
          final createdAt = DateTime.parse(pendingTimestamp);
          final age = DateTime.now().difference(createdAt);
          if (age.inDays > 7) {
            _logger.warn('[RETRY] Flag expiré (${age.inDays} jours) pour ${m.id}', code: 'retry_expired');
            await prefs.remove(keyIdentity);
            await prefs.remove(keyRetryCount);
            expiredCount++;
            continue;
          }
        } catch (_) {
          // Timestamp invalide, nettoyer
          await prefs.remove(keyIdentity);
          await prefs.remove(keyRetryCount);
          continue;
        }
        
        // CORRECTION AUDIT #2: Vérifier limite de retry (3 tentatives)
        final retryCount = prefs.getInt(keyRetryCount) ?? 0;
        if (retryCount >= 3) {
          _logger.warn('[RETRY] Limite de retry atteinte (3/3) pour ${m.id}', code: 'retry_limit_reached');
          await prefs.remove(keyIdentity);
          await prefs.remove(keyRetryCount);
          limitReachedCount++;
          continue;
        }
        
        // Tenter le push
        try {
          await pushCloudFromSaveId(enterpriseId: m.id, uid: uid); // ✅ uid Firebase
          await prefs.remove(keyIdentity);
          await prefs.remove(keyRetryCount);
          successCount++;
          _logger.info('[RETRY] Succès pour ${m.id}', code: 'retry_success');
        } catch (e) {
          final errorStr = e.toString();
          // Erreur de validation (format incompatible) : inutile de réessayer, nettoyer immédiatement
          if (errorStr.contains('push_failed_400') || errorStr.contains('invalid_snapshot') ||
              errorStr.contains('missing_data') || errorStr.contains('invalid_enterprise_id')) {
            _logger.warn('[RETRY] Format invalide pour ${m.id} — entrée supprimée',
              code: 'retry_invalid_format', ctx: {'error': errorStr});
            await prefs.remove(keyIdentity);
            await prefs.remove(keyRetryCount);
            continue;
          }
          // Incrémenter le compteur de retry (erreur réseau ou serveur)
          await prefs.setInt(keyRetryCount, retryCount + 1);
          failureCount++;
          _logger.warn('[RETRY] Échec pour ${m.id} (tentative ${retryCount + 1}/3)',
            code: 'retry_failure', ctx: {'error': errorStr});
        }
      }
      
      _logger.info('[RETRY] Terminé: $successCount succès, $failureCount échecs, $expiredCount expirés, $limitReachedCount limites atteintes', 
        code: 'retry_complete');
      
      // P1-2: Notification utilisateur du résultat de la réconciliation
      if (successCount > 0) {
        NotificationManager.instance.showNotification(
          message: 'Ta partie est enregistrée en ligne',
          level: NotificationLevel.SUCCESS,
          duration: const Duration(seconds: 5),
        );
      }
      
      if (failureCount > 0 && successCount == 0) {
        NotificationManager.instance.showNotification(
          message: 'La sauvegarde en ligne n\'a pas abouti\nElle sera tentée à nouveau plus tard.',
          level: NotificationLevel.WARNING,
          duration: const Duration(seconds: 5),
        );
      }
      
      if (limitReachedCount > 0) {
        NotificationManager.instance.showNotification(
          message: 'La sauvegarde en ligne n\'a pas abouti\nTa partie est gardée sur ce téléphone.',
          level: NotificationLevel.WARNING,
          duration: const Duration(seconds: 7),
        );
      }
    } catch (e) {
      _logger.error('[RETRY] Erreur globale: $e', code: 'retry_error');
    }
  }

  /// MISSION STABILISATION: Synchronisation obligatoire de tous les mondes depuis le cloud au login.
  /// Cette méthode garantit que tous les mondes cloud sont matérialisés localement et synchronisés.
  /// 
  /// CORRECTION AUDIT #5: Retourne SyncResult au lieu de void pour permettre feedback utilisateur.
  /// 
  /// Règles:
  /// - Cloud = source de vérité au login
  /// - Tous les mondes cloud sont matérialisés localement
  /// - L'arbitrage de fraîcheur s'applique pour chaque monde
  /// - Aucun monde n'est supprimé (mondes locaux orphelins sont poussés au cloud)
  /// 
  /// P0-1: Le paramètre [playerId] est DEPRECATED, il contient uid Firebase
  /// Appelée depuis le bootstrap après confirmation que l'utilisateur est connecté et prêt.
  /// [state] : la partie en cours, si le joueur se connecte en jouant.
  /// [comparison] : voir [onPlayerConnected].
  Future<SyncResult> syncAllWorldsFromCloud({
    String? playerId,
    GameState? state,
    Object? comparison,
  }) async {
    if (kDebugMode) {
      _logger.info('[SYNC-LOGIN] syncAllWorldsFromCloud() called | playerId=${playerId ?? "null"}', 
        code: 'sync_login_entry');
    }
    
    final port = _cloudPort;
    if (kDebugMode) {
      _logger.info('[SYNC-LOGIN] Checking cloud port | port=${port?.runtimeType ?? "null"}', 
        code: 'sync_login_port_check');
    }
    
    if (port == null) {
      _logger.warn('[SYNC-LOGIN] Cloud port non configuré', code: 'sync_login_no_port');
      return SyncResult.noCloudPort;
    }

    // CORRECTION CRITIQUE: Vérifier que le port n'est pas NOOP
    if (port is NoopCloudPersistenceAdapter) {
      _logger.warn('[SYNC-LOGIN] CloudPort NOOP détecté - sync annulée', code: 'sync_login_noop_port', ctx: {
        'portType': port.runtimeType.toString(),
      });
      return SyncResult.noCloudPort;
    }

    if (kDebugMode) {
      _logger.info('[SYNC-LOGIN] Cloud port is active | portType=${port.runtimeType}', 
        code: 'sync_login_port_active');
    }

    // P0-1: Respecter l'invariant - ne jamais contacter le cloud sans uid Firebase
    final ensuredUid = playerId ?? FirebaseAuthService.instance.currentUser?.uid;
    if (kDebugMode) {
      _logger.info('[SYNC-LOGIN] UID Firebase resolved | uid=${ensuredUid ?? "null"}', 
        code: 'sync_login_uid_resolved');
    }
    
    if (ensuredUid == null || ensuredUid.isEmpty) {
      _logger.warn('[SYNC-LOGIN] UID Firebase manquant, sync annulée', code: 'sync_login_no_uid');
      try { syncState.value = SyncState.pendingIdentity; } catch (_) {}
      return SyncResult.noUid;
    }

    _logger.info('[SYNC-LOGIN] Début synchronisation au login', code: 'sync_login_start', ctx: {
      'uid': ensuredUid,
    });

    try {
      syncState.value = SyncState.syncing;
      await OldGames.convertLocalGames();

      // 1. Récupérer la liste des mondes depuis le cloud
      List<CloudIndexEntry> cloudWorlds = [];
      try {
        cloudWorlds = await port.listParties().timeout(kCloudPushTimeout);
        _logger.info('[SYNC-LOGIN] Mondes cloud récupérés', code: 'sync_login_cloud_list', ctx: {
          'count': cloudWorlds.length,
        });
      } catch (e) {
        _logger.error('[SYNC-LOGIN] Échec récupération liste cloud', code: 'sync_login_list_error', ctx: {
          'error': e.toString(),
        });
        syncState.value = SyncState.error;
        return SyncResult.networkError;
      }

      // 2. Récupérer la liste des mondes locaux (non-backup)
      final localMetas = await _listSavesViaLocalManager();
      final localWorldIds = localMetas
          .where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER))
          .map((m) => m.id)
          .toSet();

      _logger.info('[SYNC-LOGIN] Mondes locaux identifiés', code: 'sync_login_local_list', ctx: {
        'count': localWorldIds.length,
      });

      // 3. Pour chaque monde cloud, appliquer l'arbitrage de fraîcheur
      int syncedCount = 0;
      int errorCount = 0;
      bool undecided = false;
      final List<String> failedEnterpriseIds = [];

      for (final cloudEntry in cloudWorlds) {
        final enterpriseId = cloudEntry.enterpriseId;
        if (enterpriseId.isEmpty) continue;

        try {
          _logger.info('[SYNC-LOGIN] Synchronisation monde', code: 'sync_login_world_start', ctx: {
            'enterpriseId': enterpriseId,
            'hasLocal': localWorldIds.contains(enterpriseId),
          });

          final agreed = await _syncWithOnlineGame(
            enterpriseId: enterpriseId,
            playerId: ensuredUid,
            state: state,
            comparison: comparison,
          );
          if (!agreed) {
            undecided = true;
            continue;
          }

          syncedCount++;
          _logger.info('[SYNC-LOGIN] Monde synchronisé', code: 'sync_login_world_ok', ctx: {
            'enterpriseId': enterpriseId,
          });
        } catch (e) {
          errorCount++;
          failedEnterpriseIds.add(enterpriseId);
          _logger.warn('[SYNC-LOGIN] Échec sync monde', code: 'sync_login_world_error', ctx: {
            'enterpriseId': enterpriseId,
            'error': e.toString(),
          });
          // Continuer avec les autres mondes même en cas d'erreur
        }
      }

      // 4. Pousser les mondes locaux orphelins vers le cloud (cloud-first)
      final cloudWorldIds = cloudWorlds.map((e) => e.enterpriseId).toSet();
      final orphanLocalIds = localWorldIds.difference(cloudWorldIds);

      if (orphanLocalIds.isNotEmpty && cloudWorlds.isEmpty) {
        _logger.info('[SYNC-LOGIN] Mondes locaux orphelins détectés', code: 'sync_login_orphans', ctx: {
          'count': orphanLocalIds.length,
        });

        // Un seul emplacement en ligne : la partie la plus récente, celle qui s'ouvre.
        for (final orphanId in orphanLocalIds.take(1)) {
          _checkStillWanted(comparison);
          try {
            _logger.info('[SYNC-LOGIN] Push monde orphelin vers cloud', code: 'sync_login_orphan_push', ctx: {
              'enterpriseId': orphanId,
            });

            await pushCloudFromSaveId(
              enterpriseId: orphanId,
              uid: ensuredUid,
              reason: 'sync_login_orphan',
            ).timeout(kCloudPushTimeout);

            syncedCount++;
          } catch (e) {
            errorCount++;
            _logger.warn('[SYNC-LOGIN] Échec push orphelin', code: 'sync_login_orphan_error', ctx: {
              'enterpriseId': orphanId,
              'error': e.toString(),
            });
          }
        }
      }

      // 5. Finaliser
      if (errorCount == 0 && !undecided) {
        await _agree(ensuredUid, comparison);
      }
      final totalWorlds = cloudWorlds.length + orphanLocalIds.length;
      syncState.value = errorCount > 0 ? SyncState.error : SyncState.ready;

      _logger.info('[SYNC-LOGIN] Synchronisation terminée', code: 'sync_login_complete', ctx: {
        'cloudWorlds': cloudWorlds.length,
        'localWorlds': localWorldIds.length,
        'synced': syncedCount,
        'errors': errorCount,
        'orphans': orphanLocalIds.length,
        'failedEnterpriseIds': failedEnterpriseIds.join(','),
      });
      
      // CORRECTION AUDIT #5: Retourner statut approprié avec détails
      if (errorCount > 0 && syncedCount > 0) {
        return SyncResult.partialSuccess(
          failedEnterpriseIds: failedEnterpriseIds,
          syncedCount: syncedCount,
          totalCount: totalWorlds,
          errorDetails: '${failedEnterpriseIds.length} entreprise(s) non synchronisée(s)',
        );
      } else if (errorCount > 0) {
        return SyncResult(
          status: SyncStatus.networkError,
          failedEnterpriseIds: failedEnterpriseIds,
          syncedCount: syncedCount,
          totalCount: totalWorlds,
          errorDetails: 'Échec synchronisation de l\'entreprise',
        );
      } else {
        return SyncResult(
          status: SyncStatus.success,
          syncedCount: syncedCount,
          totalCount: totalWorlds,
        );
      }
    } catch (e) {
      _logger.error('[SYNC-LOGIN] Erreur critique synchronisation', code: 'sync_login_critical_error', ctx: {
        'error': e.toString(),
      });
      syncState.value = SyncState.error;
      return SyncResult.networkError;
    }
  }

}
