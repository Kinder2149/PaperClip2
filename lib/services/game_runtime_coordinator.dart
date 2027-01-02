import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:paperclip2/models/game_state.dart';
import 'auto_save_service.dart';
import '../controllers/game_session_controller.dart';
import 'lifecycle/app_lifecycle_handler.dart';
import '../gameplay/events/bus/game_event_bus.dart';
import '../gameplay/events/game_event.dart';
import 'persistence/game_persistence_orchestrator.dart';
import 'metrics/runtime_metrics.dart';
import 'metrics/runtime_watchdog.dart';
import 'audio/game_audio_port.dart';
import 'runtime/clock.dart';
import 'offline_progress_service.dart';
import '../utils/logger.dart';
import 'auth/firebase_auth_service.dart';
import 'persistence/last_played_tracker.dart';

class GameRuntimeCoordinator {
  final GameState _gameState;
  final AppLifecycleHandler _lifecycleHandler;
  final AutoSaveService _autoSaveService;
  final GameSessionController _gameSessionController;
  final Clock _clock;
  final Logger _logger = Logger.forComponent('runtime');
  GameEventListener? _eventListener;
  GameAudioPort? _audioPort;
  void Function(OfflineProgressResult)? _onOfflineProgressCallback;
  final List<OfflineProgressResult> _unannounced = [];

  /// Temps laissé au service en ligne, au retour, avant que le jeu reparte.
  static const Duration returnPatience = Duration(seconds: 2);

  bool _hasLeft = false;

  /// Départs et retours, pour reconnaître le dernier.
  int _moves = 0;

  GameRuntimeCoordinator({
    required GameState gameState,
    required AppLifecycleHandler lifecycleHandler,
    required AutoSaveService autoSaveService,
    required GameSessionController gameSessionController,
    Clock? clock,
  })  : _gameState = gameState,
        _lifecycleHandler = lifecycleHandler,
        _autoSaveService = autoSaveService,
        _gameSessionController = gameSessionController,
        _clock = clock ?? SystemClock();

  /// À faire avant d'ouvrir une partie : c'est d'ici que l'absence est comptée.
  void register() {
    _lifecycleHandler.register(
      onSave: ({required String reason}) => _save(reason),
      onLeave: _onLeave,
      onReturn: _onReturn,
    );
    _gameSessionController
      ..isAway = (() => _lifecycleHandler.isAway)
      ..hasFocus = (() => _lifecycleHandler.hasFocus);
    if (_eventListener == null) {
      _eventListener = _onGameEvent;
      _gameState.addEventListener(_eventListener!);
    }
  }

  void startSession() {
    if (_gameSessionController.isRunning) return;
    if (_hasGame) _countAbsence();
    _gameSessionController.startSession();
  }

  void stopSession() {
    _gameSessionController.stopSession();
  }

  Future<void> recoverOffline() async => _countAbsence();

  Future<void> _save(String reason) =>
      GamePersistenceOrchestrator.instance.requestLifecycleSave(_gameState, reason: reason);

  /// L'application quitte l'écran. L'heure de départ n'est pas touchée : c'est
  /// celle du dernier instant joué.
  void _onLeave() {
    _hasLeft = true;
    _moves++;
    _audioPort?.setInBackground(true);
    _gameSessionController.pauseSession();
    if (!_hasGame) return;
    unawaited(_saveBeforeClosing());
  }

  /// Android peut arrêter l'application à tout moment : d'abord le téléphone,
  /// sans attendre un envoi en ligne déjà commencé.
  Future<void> _saveBeforeClosing() async {
    try {
      await GamePersistenceOrchestrator.instance.saveGameById(_gameState);
    } catch (e) {
      _logger.warn('Sauvegarde au départ refusée: $e', code: 'leave_save_failed');
    }
    await _save('app_lifecycle_away');
  }

  void _onReturn() {
    _audioPort?.setInBackground(false);
    // Un volet refermé n'est pas un retour : le jeu n'a pas cessé de tourner.
    final online = _hasLeft && _hasGame
        ? GamePersistenceOrchestrator.instance.compareOnReturn(_gameState)
        : null;
    _hasLeft = false;
    online == null ? _playAgain() : unawaited(_playAgainAfter(online));
  }

  /// D'abord la version en ligne, qu'un autre téléphone a pu continuer, puis
  /// l'absence. Passé le délai, la réponse s'appliquera à la partie en cours.
  /// Seul un choix demandé au joueur fait attendre plus longtemps.
  Future<void> _playAgainAfter(Future<void> online) async {
    final move = ++_moves;
    var done = false;
    final answered = online.whenComplete(() => done = true);
    do {
      final patience = Completer<void>();
      final timer = Timer(returnPatience, patience.complete);
      await Future.any([answered, patience.future]);
      timer.cancel();
      // Reparti entre-temps : le prochain retour s'en chargera.
      if (move != _moves) return;
    } while (!done && GamePersistenceOrchestrator.instance.isAskingPlayer);
    _playAgain();
  }

  void _playAgain() {
    _gameState.resume();
    if (_hasGame) _countAbsence();
    if (_gameSessionController.isRunning) _gameSessionController.startGameLoop();
  }

  bool get _hasGame => (_gameState.enterpriseId ?? '').isNotEmpty;

  // Legacy supprimé: loadGameAndStartAutoSave(name) retiré (ID-first uniquement)

  Future<void> loadGameByIdAndStartAutoSave(String id) async {
    _unannounced.clear();
    // CORRECTION BUG: Arrêter proprement la session en cours avant le switch
    stopSession();
    _autoSaveService.stop();
    try {
      // [WORLD-SWITCH] before loading new world
      final prevId = _gameState.enterpriseId ?? '';
      _logger.info('[WORLD-SWITCH] before', code: 'world_switch_before', ctx: {
        'from': prevId,
        'to': id,
        'reason': 'user_load',
      });
    } catch (_) {}
    
    try {
      await GamePersistenceOrchestrator.instance.loadGameById(_gameState, id);
    } catch (e, stack) {
      // CORRECTION: Gestion d'erreur complète avec logs détaillés
      _logger.error('[WORLD-SWITCH] Échec chargement', code: 'world_switch_load_error', ctx: {
        'enterpriseId': id,
        'error': e.toString(),
        'stack': stack.toString().substring(0, stack.toString().length > 300 ? 300 : stack.toString().length),
      });
      
      // Log [WORLD-SWITCH] after même en cas d'erreur pour traçabilité
      try {
        _logger.info('[WORLD-SWITCH] after (failed)', code: 'world_switch_after', ctx: {
          'to': id,
          'reason': 'user_load',
          'success': false,
        });
      } catch (_) {}
      
      rethrow;
    }
    
    await _autoSaveService.start();
    
    // Enregistrer comme dernière partie jouée
    try {
      await LastPlayedTracker.instance.setLastPlayed(id);
    } catch (_) {}
    
    final audio = _audioPort;
    if (audio != null) {
      // Charger l'état audio associé à l'entreprise (utiliser le nom résolu après chargement)
      final name = _gameState.enterpriseName ?? '';
      if (name.isNotEmpty) {
        unawaited(audio.loadGameMusicState(name));
      }
    }
    try {
      // [WORLD-SWITCH] after loading new world
      final newId = _gameState.enterpriseId ?? id;
      _logger.info('[WORLD-SWITCH] after', code: 'world_switch_after', ctx: {
        'to': newId,
        'reason': 'user_load',
        'success': true,
      });
    } catch (_) {}
    
    // Enregistrer comme dernière partie jouée
    try {
      await LastPlayedTracker.instance.setLastPlayed(id);
    } catch (_) {}
  }

  // CHANTIER-01: Créer une nouvelle entreprise
  Future<void> createNewEnterpriseAndStartAutoSave(String enterpriseName) async {
    _autoSaveService.stop();
    _unannounced.clear();
    
    try {
      _logger.info('Creating new enterprise', code: 'enterprise_create_start', ctx: {
        'name': enterpriseName,
      });
      
      // Créer l'entreprise dans GameState
      await _gameState.createNewEnterprise(enterpriseName);
      
      final enterpriseId = _gameState.enterpriseId;
      if (enterpriseId == null || enterpriseId.isEmpty) {
        throw StateError('Enterprise ID missing after creation');
      }
      
      _logger.info('Enterprise created', code: 'enterprise_created', ctx: {
        'enterpriseId': enterpriseId,
        'enterpriseName': enterpriseName,
      });
      
      // Sauvegarde locale immédiate
      await GamePersistenceOrchestrator.instance.saveGameById(_gameState);
      
    } catch (e, stack) {
      _logger.error('Failed to create enterprise', code: 'enterprise_create_failed', ctx: {
        'error': e.toString(),
        'stack': stack.toString(),
      });
      rethrow;
    }
    
    await _autoSaveService.start();
    
    final audio = _audioPort;
    if (audio != null && enterpriseName.isNotEmpty) {
      unawaited(audio.loadGameMusicState(enterpriseName));
    }
    
    // Cloud push si connecté
    try {
      final firebaseUser = FirebaseAuthService.instance.currentUser;
      if (firebaseUser != null) {
        _logger.debug('[Runtime] Pushing new enterprise to cloud');
        unawaited(
          GamePersistenceOrchestrator.instance.saveOnImportantEvent(_gameState),
        );
      }
    } catch (_) {}
  }

  // Legacy supprimé: manualSave(name) retiré (ID-first uniquement)

  // Injection tardive du port audio depuis le bootstrap
  void setAudioPort(GameAudioPort port) {
    _audioPort = port;
  }

  /// L'écran de jeu annonce les absences ; sans lui, elles l'attendent.
  void setOfflineProgressCallback(void Function(OfflineProgressResult)? callback) {
    _onOfflineProgressCallback = callback;
    if (callback == null) return;
    final waiting = [..._unannounced];
    _unannounced.clear();
    waiting.forEach(callback);
  }

  void _onGameEvent(GameEvent event) {
    switch (event.type) {
      case GameEventType.autoclipperPurchased:
        // Post-frame + coalescing: déclenche une autosave légère pour éviter un freeze UI au clic
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(
            GamePersistenceOrchestrator.instance.requestAutoSave(
              _gameState,
              reason: 'autoclipper_purchased',
            ),
          );
        });
        return;
      case GameEventType.importantEventOccurred:
        final reason = event.data['reason'] as String?;
        if (reason == 'offline_progress_request') {
          _countAbsence();
        } else {
          // Déclenche l'autosave via l'orchestrateur (fire-and-forget) + métriques
          final sw = Stopwatch()..start();
          RuntimeMetrics.recordAutosaveTriggered();
          unawaited(
            GamePersistenceOrchestrator.instance
                .saveOnImportantEvent(_gameState, always: event.data['always'] == true)
                .then((_) {
              sw.stop();
              final dur = sw.elapsedMilliseconds;
              RuntimeMetrics.recordAutosaveCompleted(durationMs: dur, success: true);
              RuntimeWatchdog.evaluateAutosave(durationMs: dur, success: true);
            }).catchError((_) {
              sw.stop();
              final dur = sw.elapsedMilliseconds;
              RuntimeMetrics.recordAutosaveCompleted(durationMs: dur, success: false);
              RuntimeWatchdog.evaluateAutosave(durationMs: dur, success: false);
            }),
          );
        }
        return;
      default:
        return;
    }
  }

  /// Le seul endroit où une absence est comptée : du dernier instant joué à
  /// maintenant. Le calcul avance cet instant, donc rien n'est compté deux fois.
  void _countAbsence() {
    // Encore en arrière-plan : le retour s'en chargera.
    if (_lifecycleHandler.isAway) return;
    // En pause, les automates ne produiraient rien.
    _gameState.resume();
    final watch = Stopwatch()..start();
    final result = _gameState.applyOfflineWithService(
      now: _clock.now(),
      lastActiveAt: _gameState.lastActiveAt,
      lastOfflineAppliedAt: _gameState.lastOfflineAppliedAt,
    );
    _gameState
      ..markLastActiveAt(result.lastActiveAt)
      ..markLastOfflineAppliedAt(result.lastOfflineAppliedAt)
      ..markOfflineSpecVersion(result.offlineSpecVersion);
    RuntimeMetrics.recordRecoverOffline(
      durationMs: watch.elapsedMilliseconds,
      didSimulate: result.didSimulate,
    );
    if (result.absenceDuration.inMinutes < 1) return;

    unawaited(GamePersistenceOrchestrator.instance.saveOnImportantEvent(_gameState));
    final announce = _onOfflineProgressCallback;
    announce == null ? _unannounced.add(result) : announce(result);
  }
}
