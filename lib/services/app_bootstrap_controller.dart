import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../utils/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:paperclip2/services/cloud/cloud_port_manager.dart';
import 'package:paperclip2/services/notification_manager.dart';

import 'package:paperclip2/constants/game_config.dart';
import '../env_config.dart';
import 'package:paperclip2/models/game_state.dart';
import '../screens/main_screen.dart';
import '../services/background_music.dart';
import '../services/game_runtime_coordinator.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/services/persistence/sync_result.dart';
import '../services/save_system/local_save_game_manager.dart';
import '../services/theme_service.dart';
import '../services/audio/game_audio_port.dart';
import '../services/auth/firebase_auth_service.dart';
import '../main.dart' show navigatorKey;

enum AppBootstrapStatus {
  idle,
  bootstrapping,
  ready,
  error,
}

/// Le seul chemin de démarrage, connecté ou non : lire la partie, décider avec
/// la version en ligne, compter l'absence, puis ouvrir l'écran.
class AppBootstrapController extends ChangeNotifier {
  final GameState _gameState;
  final GameAudioPort _audioPort;
  final BackgroundMusicService _backgroundMusicService;
  final ThemeService _themeService;
  final GameRuntimeCoordinator _runtimeCoordinator;

  /// Temps laissé au service en ligne avant d'ouvrir la partie du téléphone.
  static const Duration onlinePatience = Duration(seconds: 6);

  String? _lastSyncedUid;
  Future<void>? _sync;
  StreamSubscription<dynamic>? _authSubscription;

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  AppBootstrapStatus _status = AppBootstrapStatus.idle;
  String? _currentStep;
  Object? _lastError;
  StackTrace? _lastStack;

  DateTime? _bootStartedAt;
  Duration? _lastBootDuration;
  final Map<String, int> _lastStepDurationsMs = <String, int>{};

  final Completer<void> _ready = Completer<void>();

  AppBootstrapController({
    required GameState gameState,
    required GameAudioPort audioPort,
    required BackgroundMusicService backgroundMusicService,
    required ThemeService themeService,
    required GameRuntimeCoordinator runtimeCoordinator,
  })  : _gameState = gameState,
        _audioPort = audioPort,
        _backgroundMusicService = backgroundMusicService,
        _themeService = themeService,
        _runtimeCoordinator = runtimeCoordinator;

  AppBootstrapStatus get status => _status;
  String? get currentStep => _currentStep;
  Object? get lastError => _lastError;
  StackTrace? get lastStackTrace => _lastStack;

  bool get isReady => _status == AppBootstrapStatus.ready;
  bool get hasError => _status == AppBootstrapStatus.error;

  Future<void> bootstrap() async {
    if (_status == AppBootstrapStatus.bootstrapping || _status == AppBootstrapStatus.ready) return;

    _status = AppBootstrapStatus.bootstrapping;
    _currentStep = 'bootstrap_start';
    _lastError = null;
    _lastStack = null;
    _bootStartedAt = DateTime.now();
    _lastBootDuration = null;
    _lastStepDurationsMs.clear();
    notifyListeners();

    try {
      await _step('env_config', () async {
        try {
          await EnvConfig.load();
        } catch (e) {
          if (kDebugMode) {
            appLogger.warn('[STATE] Warning: could not load all environment variables: $e');
          }
        }
      });
      await _step('game_state_healthcheck', () async {
        final err = _gameState.initializationError;
        if (!_gameState.isInitialized || err != null) {
          throw StateError('GameState non initialisé${err != null ? ": $err" : ""}');
        }
      });
      await _step('register_lifecycle', () async {
        _runtimeCoordinator
          ..setAudioPort(_audioPort)
          ..register();
      });
      await _step('theme_init', _themeService.initialize);
      await _step('background_music', _startMusic);
      await _step('read_game', () async {
        try {
          await LocalSaveGameManager.getInstance();
        } catch (_) {}
        await GamePersistenceOrchestrator.instance.checkAndRestoreLastSaveFromBackupIfNeeded();
      });
      await _step('online_game', _agreeWithOnlineGame);
      await _step('open_game', _openGame);

      _status = AppBootstrapStatus.ready;
      _currentStep = 'ready';
      if (!_ready.isCompleted) _ready.complete();
    } catch (e, st) {
      _status = AppBootstrapStatus.error;
      _lastError = e;
      _lastStack = st;
    }
    _lastBootDuration = DateTime.now().difference(_bootStartedAt!);
    if (kDebugMode) {
      appLogger.debug('[STATE] [AppBootstrap] ${_status.name} step=$_currentStep '
          'totalMs=${_lastBootDuration?.inMilliseconds} stepDurationsMs=$_lastStepDurationsMs'
          '${_lastError == null ? '' : ' error=$_lastError'}');
    }
    notifyListeners();
  }

  Future<void> retry() async {
    _status = AppBootstrapStatus.idle;
    await bootstrap();
  }

  Future<void> _step(String stepName, Future<void> Function() fn) async {
    _currentStep = stepName;
    notifyListeners();
    final sw = Stopwatch()..start();
    await fn();
    _lastStepDurationsMs[stepName] = sw.elapsedMilliseconds;
  }

  Future<void> _startMusic() async {
    await _backgroundMusicService.initialize();
    final prefs = await SharedPreferences.getInstance();
    var enabled = prefs.getBool('global_music_enabled');
    if (enabled == null) {
      // Sur le web, rien ne joue sans un geste du joueur.
      enabled = !kIsWeb;
      await prefs.setBool('global_music_enabled', enabled);
    }
    unawaited(_backgroundMusicService.setPlayingState(enabled));
  }

  /// Décide avec la version en ligne, sans jamais attendre le réseau
  /// indéfiniment. Passé le délai, la réponse s'appliquera à la partie ouverte.
  /// Seul un choix demandé au joueur fait attendre plus longtemps.
  Future<void> _agreeWithOnlineGame() async {
    var done = false;
    GamePersistenceOrchestrator.instance
        .setNavigationContext(() => navigatorKey.currentContext);
    final agreed = () async {
      _listenToAccount();
      await FirebaseAuthService.instance.ensureUserReady();
      final uid = FirebaseAuthService.instance.currentUser?.uid;
      if (uid != null) await _syncOnce(uid);
    }()
        .catchError((Object e) {
      appLogger.warn('[BOOTSTRAP] Service en ligne indisponible: $e', code: 'bootstrap_online_error');
    }).whenComplete(() => done = true);
    do {
      final patience = Completer<void>();
      final timer = Timer(onlinePatience, patience.complete);
      await Future.any([agreed, patience.future]);
      timer.cancel();
    } while (!done && !_isDisposed && GamePersistenceOrchestrator.instance.isAskingPlayer);
  }

  /// Ouvre la partie du téléphone, s'il y en a une. L'absence est comptée au
  /// chargement. Une partie illisible laisse la place à l'accueil.
  Future<void> _openGame() async {
    if (_hasGame || _isDisposed) return;
    try {
      final saves = await GamePersistenceOrchestrator.instance.listSaves();
      final games = saves.where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER));
      if (games.isEmpty || _hasGame) return;
      await _runtimeCoordinator.loadGameByIdAndStartAutoSave(games.first.id);
    } catch (e) {
      appLogger.warn('[BOOTSTRAP] Partie non ouverte: $e', code: 'bootstrap_open_error');
    }
  }

  bool get _hasGame => (_gameState.enterpriseId ?? '').isNotEmpty;

  /// Connexion ou déconnexion pendant que l'application tourne.
  void _listenToAccount() {
    _authSubscription ??= FirebaseAuthService.instance.authStateChanges().listen((user) {
      final uid = user?.uid;
      if (uid == null) {
        _lastSyncedUid = null;
        GamePersistenceOrchestrator.instance.forgetAccount();
      } else {
        unawaited(_syncOnce(uid));
      }
    });
  }

  /// Une seule synchronisation par connexion, quel que soit qui la demande.
  Future<void> _syncOnce(String uid) {
    if (uid == _lastSyncedUid) return _sync ?? Future<void>.value();
    _lastSyncedUid = uid;
    final sync = _sync = _syncUser(uid);
    unawaited(sync.then((_) => _openGameFromWelcome()));
    return sync;
  }

  /// Le joueur attendait à l'accueil et sa partie vient d'arriver.
  Future<void> _openGameFromWelcome() async {
    await _ready.future;
    if (_hasGame) return;
    await _openGame();
    final navigator = navigatorKey.currentState;
    if (!_hasGame || navigator == null) return;
    unawaited(navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainScreen()),
      (_) => false,
    ));
  }

  Future<void> _syncUser(String uid) async {
    _isSyncing = true;
    notifyListeners();
    final games = GamePersistenceOrchestrator.instance;
    try {
      if (!await CloudPortManager.instance.activate(reason: 'sync_uid=$uid')) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!await CloudPortManager.instance.activate(reason: 'sync_retry_uid=$uid')) {
          NotificationManager.instance.showNotification(
            message: 'La sauvegarde en ligne ne répond pas. Réessaie.',
            level: NotificationLevel.ERROR,
            duration: const Duration(seconds: 5),
          );
          return;
        }
      }
      // Service muet : le joueur est prévenu, la réponse reste attendue.
      final slow = Timer(const Duration(seconds: 30), () {
        if (!games.isAskingPlayer) _showOfflineNotification();
      });
      final SyncResult result;
      try {
        result = await games.onPlayerConnected(playerId: uid, state: _gameState);
      } finally {
        slow.cancel();
      }
      if (result.isSuccess) {
        if (result.syncedCount > 0) {
          unawaited(_showNotificationWhenReady(
            message: 'Ta partie est enregistrée en ligne',
            level: NotificationLevel.SUCCESS,
            source: 'SYNC',
          ));
        }
      } else if (const {
        SyncStatus.networkError,
        SyncStatus.authenticationError,
        SyncStatus.partialSuccess,
      }.contains(result.status)) {
        NotificationManager.instance.showNotification(
          message: result.userMessage,
          level: NotificationLevel.WARNING,
          duration: const Duration(seconds: 5),
        );
      }
    } catch (e) {
      appLogger.error('[SYNC] Synchronisation impossible: $e', code: 'sync_error');
      _showOfflineNotification();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Affiche une notification avec retry automatique si ScaffoldMessengerKey pas disponible
  /// Utilise un délai progressif (200ms, 400ms, 600ms, 800ms, 1000ms)
  Future<void> _showNotificationWhenReady({
    required String message,
    required NotificationLevel level,
    required String source,
    int maxRetries = 5,
  }) async {
    for (int i = 0; i < maxRetries; i++) {
      // Délai progressif: 200ms * (i + 1)
      final delayMs = 200 * (i + 1);
      await Future.delayed(Duration(milliseconds: delayMs));
      
      try {
        NotificationManager.instance.showNotification(
          message: message,
          level: level,
          duration: const Duration(seconds: 3),
        );
        print('🔥🔥🔥 [$source] Notification displayed successfully (attempt ${i + 1}/$maxRetries, delay=${delayMs}ms) 🔥🔥🔥');
        return; // Succès - sortir
      } catch (e) {
        if (i < maxRetries - 1) {
          print('🔥🔥🔥 [$source] Notification retry ${i + 1}/$maxRetries (delay=${delayMs}ms) - ScaffoldMessengerKey not ready 🔥🔥🔥');
        } else {
          print('🔥🔥🔥 [$source] Notification FAILED after $maxRetries retries - giving up 🔥🔥🔥');
          appLogger.warn('[$source] Failed to show notification after $maxRetries retries', 
            code: 'notification_failed');
        }
      }
    }
  }

  void _showOfflineNotification() {
    _showNotificationWhenReady(
      message: 'Pas de connexion : ta partie reste sur ce téléphone',
      level: NotificationLevel.WARNING,
      source: 'OFFLINE',
    );
  }

  /// Point d'entrée UI pour déclencher Google Sign-In.
  /// La sync cloud sera déclenchée automatiquement par le listener Firebase Auth.
  Future<void> requestGoogleSignIn() async {
    try {
      appLogger.info('[BOOTSTRAP] Google Sign-In requested from UI', code: 'auth_ui_request');
      await FirebaseAuthService.instance.signInWithGoogle();
      appLogger.info('[BOOTSTRAP] Google Sign-In successful', code: 'auth_ui_success');
    } catch (e) {
      appLogger.error('[BOOTSTRAP] Google Sign-In failed: $e', code: 'auth_ui_error');
      rethrow;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }

  bool _isDisposed = false;

  /// Une réponse en ligne peut arriver après la fermeture.
  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }
}
