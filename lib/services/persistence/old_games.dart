import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/storage_keys.dart';
import 'package:paperclip2/managers/research_manager.dart';
import 'package:paperclip2/managers/player_manager.dart';
import 'package:paperclip2/managers/rare_resources_manager.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/old_game_credit.dart';
import 'package:paperclip2/models/save_game.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/services/persistence/local_game_persistence.dart';
import 'package:paperclip2/services/reset/reset_rewards_calculator.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';

/// L'ancienne partie n'a pas pu être mise à l'abri : rien n'a été changé.
class OldGameNotSecured implements Exception {
  const OldGameNotSecured();

  @override
  String toString() => 'Ton ancienne partie n\'a pas pu être mise à l\'abri. '
      'Rien n\'a été effacé. Libère un peu de place sur ton téléphone, puis réessaie.';
}

/// Parties d'avant la refonte ClipFactory : archivées, puis remplacées par une
/// nouvelle partie qui reçoit un bonus.
///
/// L'ordre protège des coupures : l'archive est écrite et relue, puis la
/// nouvelle partie est écrite en une seule fois avec son bonus, et seulement
/// ensuite le reste est retiré. Chaque étape peut être refaite sans effet.
class OldGames {
  const OldGames._();

  static const String _marker = '"snapshotSchemaVersion":${LocalGamePersistenceService.newGameSchemaVersion}';

  /// Une partie sans la marque du nouveau jeu vient de l'ancien.
  static bool isOld(Map<String, dynamic> snapshot) {
    final metadata = snapshot['metadata'];
    final version = metadata is Map ? metadata['snapshotSchemaVersion'] : null;
    return version is! num || version < LocalGamePersistenceService.newGameSchemaVersion;
  }

  // --- Bonus ---

  /// Ce que vaut une ancienne partie ; le minimum si elle est illisible.
  static OldGameCredit creditFrom(Map<String, dynamic>? snapshot, {DateTime? playedAt}) {
    Map<String, dynamic> section(Object? parent, String key) {
      final value = parent is Map ? parent[key] : null;
      return value is Map ? Map<String, dynamic>.from(value) : const {};
    }

    double number(Map<String, dynamic> from, String key) {
      final value = from[key];
      return value is num && value.isFinite && value > 0 ? value.toDouble() : 0;
    }

    final core = section(snapshot, 'core');
    final metadata = section(snapshot, 'metadata');
    final player = section(core, 'playerManager');
    final rare = section(core, 'rareResourcesManager');
    final stats = section(snapshot, 'stats');

    final research = ResearchManager(RareResourcesManager(), PlayerManager());
    try {
      research.fromJson(section(core, 'researchManager'));
    } catch (_) {}

    final resets = number(core, 'resetCount').toInt();
    final earned = ResetRewardsCalculator.calculateRewards(
      totalPaperclipsProduced:
          number(stats, 'totalPaperclipsProduced') * GameConstants.OLD_GAME_SCALE,
      totalMoneyEarned:
          number(stats, 'totalMoneyEarned') * GameConstants.OLD_GAME_SCALE,
      autoClipperCount: number(player, 'autoClipperCount').toInt(),
      playerLevel:
          (number(section(core, 'levelSystem'), 'level') * GameConstants.OLD_GAME_LEVEL_SCALE).round(),
      resetCount: resets,
      researchesCompleted: research.completedResearchCount,
      quantumResearchBonus: research.getResetBonus('quantum'),
      innovationResearchBonus: research.getResetBonus('innovation'),
    );
    final bonusQuantum = max(earned.quantum, GameConstants.OLD_GAME_MIN_QUANTUM);
    final bonusPoints = max(earned.innovationPoints, GameConstants.OLD_GAME_MIN_INNOVATION);

    return OldGameCredit(
      quantum: number(rare, 'quantum').toInt() + bonusQuantum,
      points: number(rare, 'pointsInnovation').toInt() + bonusPoints,
      bonusQuantum: bonusQuantum,
      bonusPoints: bonusPoints,
      resets: resets,
      researches: research.permanentAmong(research.researchedNodes.map((n) => n.id)),
      playedAt: DateTime.tryParse('${metadata['lastModified'] ?? metadata['savedAt']}') ?? playedAt,
    );
  }

  // --- Nouvelle partie ---

  /// Nouvelle partie de la même entreprise, avec tout ce que donne l'ancienne.
  static Future<Map<String, dynamic>> startOver({
    required String enterpriseId,
    required String? name,
    required Map<String, dynamic>? old,
    required List<OldGameCredit> credits,
  }) async {
    final state = GameState();
    for (final credit in credits) {
      state.receiveOldGame(credit, restarted: true);
    }
    final snapshot = state.toSnapshot().toJson();
    state.dispose();

    final metadata = snapshot['metadata'] as Map<String, dynamic>;
    final oldMetadata = old?['metadata'];
    metadata['enterpriseId'] = enterpriseId;
    final oldName = oldMetadata is Map ? oldMetadata['enterpriseName'] : null;
    metadata['enterpriseName'] = oldName is String && oldName.isNotEmpty
        ? oldName
        : (name != null && name != enterpriseId ? name : metadata['enterpriseName']);
    (snapshot['core'] as Map)['game'] = {'enterpriseName': metadata['enterpriseName']};
    if (oldMetadata is Map && oldMetadata['createdAt'] is String) {
      metadata['createdAt'] = oldMetadata['createdAt'];
    }
    return _withHistory(snapshot, old);
  }

  /// Reprend les recommencements passés, s'ils sont lisibles.
  static Map<String, dynamic> _withHistory(Map<String, dynamic> snapshot, Map<String, dynamic>? old) {
    try {
      final oldCore = old!['core'] as Map;
      final oldRare = oldCore['rareResourcesManager'] as Map;
      final core = Map<String, dynamic>.from(snapshot['core'] as Map);
      core['resetHistory'] = oldCore['resetHistory'] ?? [];
      core['rareResourcesManager'] = {
        ...core['rareResourcesManager'] as Map<String, dynamic>,
        'totalResets': oldRare['totalResets'],
        'resetHistory': oldRare['resetHistory'],
      };
      final complete = {...snapshot, 'core': core};
      final probe = GameState();
      try {
        // Aller-retour par le texte : exactement ce qui sera relu.
        probe.applySnapshot(GameSnapshot.fromJsonString(jsonEncode(complete)));
      } finally {
        probe.dispose();
      }
      return complete;
    } catch (_) {
      return snapshot;
    }
  }

  /// Verse à une partie enregistrée du nouveau jeu ce que donnent d'anciennes parties.
  static Future<Map<String, dynamic>> withCredits(
    Map<String, dynamic> snapshot,
    List<OldGameCredit> credits,
  ) async {
    if (credits.isEmpty) return snapshot;
    final state = GameState();
    try {
      state.applySnapshot(GameSnapshot.fromJson(snapshot));
      for (final credit in credits) {
        state.receiveOldGame(credit);
      }
      final credited = state.toSnapshot().toJson();
      final createdAt = (snapshot['metadata'] as Map)['createdAt'];
      if (createdAt != null) (credited['metadata'] as Map)['createdAt'] = createdAt;
      return credited;
    } finally {
      state.dispose();
    }
  }

  // --- Comparaison de deux parties du nouveau jeu ---

  /// Positif si [a] est plus avancée que [b]. Seul compte ce qui a été joué
  /// dans le nouveau jeu : les recommencements d'abord, les trombones ensuite.
  static int compareProgress(Map<String, dynamic> a, Map<String, dynamic> b) {
    final (resetsA, clipsA) = _progress(a);
    final (resetsB, clipsB) = _progress(b);
    return resetsA != resetsB ? resetsA.compareTo(resetsB) : clipsA.compareTo(clipsB);
  }

  static bool isUntouched(Map<String, dynamic> snapshot) => _progress(snapshot) == (0, 0);

  static (int, int) _progress(Map<String, dynamic> snapshot) {
    final core = snapshot['core'] as Map? ?? const {};
    final stats = snapshot['stats'] as Map? ?? const {};
    return (
      ((core['resetCount'] as num?)?.toInt() ?? 0) - (creditIn(snapshot)?.resets ?? 0),
      (stats['totalPaperclipsProduced'] as num?)?.toInt() ?? 0,
    );
  }

  /// Changent toutes seules, même jeu en pause : au bout de 5 s, et à minuit.
  static const _timedKeys = {'comboCount', 'dailyBonusClaimed'};

  /// Empreinte de tout ce que contient une partie, sans ses dates d'envoi : la
  /// même avant et après un passage par le service en ligne.
  static String contentOf(Map<String, dynamic> snapshot) {
    Object? plain(Object? value) => switch (value) {
          Map() => {
              for (final key in value.keys.map((k) => '$k').toList()..sort())
                if (!_timedKeys.contains(key)) key: plain(value[key]),
            },
          List() => value.map(plain).toList(),
          // Le service en ligne rend 5 pour 5.0.
          double() when value == value.roundToDouble() && value.abs() < 1e15 => value.toInt(),
          _ => value,
        };
    final text = jsonEncode([plain(snapshot['core']), plain(snapshot['stats'])]);
    var a = 7;
    var b = 13;
    for (final unit in text.codeUnits) {
      a = (a * 31 + unit) & 0x3fffffff;
      b = (b * 131 + unit) & 0x3fffffff;
    }
    return '$a.$b.${text.length}';
  }

  /// Ce que seul un geste du joueur change. Identique avant et après une absence
  /// ou quelques secondes de production automatique.
  static String choicesOf(Map<String, dynamic> snapshot) {
    final core = snapshot['core'] as Map? ?? const {};
    final stats = snapshot['stats'] as Map? ?? const {};
    Map section(String key) => core[key] as Map? ?? const {};
    num number(Object? value) => value is num ? value.toDouble() : 0;
    final player = section('playerManager');
    final rare = section('rareResourcesManager');
    return jsonEncode([
      (snapshot['metadata'] as Map?)?['enterpriseId'],
      number(core['resetCount']),
      number(stats['manualPaperclipsProduced']),
      number(player['autoClipperCount']),
      number(player['sellPrice']),
      number(player['metalLotChoice']),
      // L'achat automatique en fait autant sans le joueur.
      if (player['autoMetalBuyerEnabled'] != true) number(stats['totalMetalPurchased']),
      section('marketManager')['autoSellEnabled'],
      section('researchManager')['researchedIds'],
      number(rare['quantumSpent']),
      number(rare['innovationPointsSpent']),
      for (final agent in (section('agentManager')['agents'] as Map? ?? const {}).values)
        (agent as Map)['activatedAt'],
    ]);
  }

  /// Ce qu'une partie du nouveau jeu a déjà reçu d'une ancienne.
  static OldGameCredit? creditIn(Map<String, dynamic> snapshot) =>
      OldGameCredit.fromJson((snapshot['core'] as Map?)?['oldGame']);

  // --- Archives ---

  /// Écrit l'ancienne partie telle quelle, puis la relit. Une archive n'est
  /// jamais remplacée : un contenu différent prend une autre place.
  static Future<void> archive(String enterpriseId, String content) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final base = '${StorageKeys.oldGameArchivePrefix}$enterpriseId';
      var key = base;
      for (var i = 2; prefs.getString(key) != null; i++) {
        if (prefs.getString(key) == content) return;
        key = '${base}_$i';
      }
      final written = await prefs.setString(key, content);
      await prefs.reload();
      if (written && prefs.getString(key) == content) return;
    } catch (_) {}
    throw const OldGameNotSecured();
  }

  // --- Téléphone ---

  /// Convertit toute ancienne partie présente sur le téléphone. Sans effet
  /// quand il n'y en a pas. Lève [OldGameNotSecured] sans rien avoir écrasé.
  static Future<void> convertLocalGames() async {
    final prefs = await SharedPreferences.getInstance();
    final all = <_StoredGame>[
      for (final key in prefs.getKeys())
        if (key.startsWith(StorageKeys.saveDataPrefix))
          _StoredGame.read(prefs, key.substring(StorageKeys.saveDataPrefix.length)),
    ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));

    final games = all.where((g) => g.backupOf == null && g.isGame).toList();
    final backups = all.where((g) => g.backupOf != null).toList();
    final oldBackups = backups.where((b) => b.isOld).toList();
    // Une partie illisible du nouveau jeu reste à la restauration habituelle.
    final oldGames = games
        .where((g) =>
            g.isOld &&
            (g.snapshot != null || !backups.any((b) => b.backupOf == g.id && !b.isOld)))
        .toList();
    if (oldGames.isEmpty && oldBackups.isEmpty) return;

    _StoredGame? bestBackup(String id) =>
        oldBackups.where((b) => b.backupOf == id && b.snapshot != null).firstOrNull;

    // 1. Mettre à l'abri.
    for (final game in oldGames) {
      await archive(game.id, game.raw);
      final backup = bestBackup(game.id);
      if (game.snapshot == null && backup != null) await archive(game.id, backup.raw);
    }
    final orphans = oldBackups.map((b) => b.backupOf!).toSet()..removeAll(games.map((g) => g.id));
    for (final id in orphans) {
      final backup = bestBackup(id);
      if (backup != null) await archive(id, backup.raw);
    }

    final manager = await LocalSaveGameManager.getInstance();
    if (oldGames.isNotEmpty) {
      // 2. Écrire la nouvelle partie et son bonus, en une fois.
      final credits = [
        for (final game in oldGames)
          creditFrom(game.snapshot ?? bestBackup(game.id)?.snapshot, playedAt: game.savedAt),
      ];
      final current =
          games.where((g) => !oldGames.contains(g) && g.snapshot != null).firstOrNull;
      final source = current ?? oldGames.first;
      final snapshot = current != null
          ? await withCredits(current.snapshot!, credits)
          : await startOver(
              enterpriseId: source.id,
              name: source.name,
              old: source.snapshot ?? bestBackup(source.id)?.snapshot,
              credits: credits,
            );
      final saved = await manager.saveGame(SaveGame(
        id: source.id,
        name: source.name ?? (snapshot['metadata'] as Map)['enterpriseName'] as String,
        lastSaveTime: DateTime.now(),
        gameData: {LocalGamePersistenceService.snapshotKey: snapshot},
        version: GameConstants.VERSION,
      ));
      if (!saved) throw const OldGameNotSecured();

      // 3. Retirer le reste, déjà archivé.
      for (final game in oldGames) {
        if (game.id != source.id) await manager.deleteSave(game.id);
      }
    }
    for (final backup in oldBackups) {
      await manager.deleteSave(backup.id);
    }
  }
}

/// Une sauvegarde du téléphone, lue directement dans le stockage : la liste
/// habituelle s'arrête à 50 et masque les sauvegardes abîmées.
class _StoredGame {
  final String id;
  final String raw;
  final String? name;
  final DateTime savedAt;
  final Map<String, dynamic>? snapshot;

  _StoredGame._(this.id, this.raw, this.name, this.savedAt, this.snapshot);

  factory _StoredGame.read(SharedPreferences prefs, String id) {
    final raw = prefs.getString(StorageKeys.saveDataKey(id)) ?? '';
    Map<String, dynamic>? listed;
    try {
      listed = jsonDecode(prefs.getString(StorageKeys.saveMetadataKey(id)) ?? '') as Map<String, dynamic>;
    } catch (_) {}
    return _StoredGame._(
      id,
      raw,
      listed?['name'] as String?,
      DateTime.tryParse('${listed?['lastModified']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      _snapshotIn(raw),
    );
  }

  /// Entreprise dont cette sauvegarde est une copie de secours.
  String? get backupOf {
    final at = name?.indexOf(GameConstants.BACKUP_DELIMITER) ?? -1;
    return at < 0 ? null : name!.substring(0, at);
  }

  /// Faux pour un reste sans nom ni identité, qui n'apparaît dans aucune liste.
  bool get isGame => name != null || (snapshot?['metadata'] as Map?)?['enterpriseId'] == id;

  bool get isOld => snapshot != null ? OldGames.isOld(snapshot!) : !raw.contains(OldGames._marker);

  static Map<String, dynamic>? _snapshotIn(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final gameData = data['gameData'] is Map ? data['gameData'] as Map : data;
      final stored = gameData[LocalGamePersistenceService.snapshotKey];
      if (stored == null) {
        // Format d'avant les instantanés : mêmes rubriques, sans marque.
        return {'metadata': <String, dynamic>{}, 'core': gameData, 'stats': gameData['statistics']};
      }
      final snapshot = (stored is String ? jsonDecode(stored) : stored) as Map<String, dynamic>;
      return snapshot['metadata'] is Map && snapshot['core'] is Map ? snapshot : null;
    } catch (_) {
      return null;
    }
  }
}
