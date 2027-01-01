import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

import './screens/bootstrap_screen.dart';
// Imports des modèles et services
import './models/game_state.dart';
import './models/event_system.dart';
import 'package:paperclip2/constants/game_config.dart';
import './services/background_music.dart';
import './services/audio/flutter_game_audio_facade.dart';
import './services/theme_service.dart';
import './controllers/game_session_controller.dart';
import './services/ui/flutter_game_ui_facade.dart';
import './services/lifecycle/app_lifecycle_handler.dart';
import './services/navigation_service.dart';
import './services/notification_manager.dart';
import './services/app_bootstrap_controller.dart';
import './services/game_runtime_coordinator.dart';
import './presentation/adapters/event_manager_domain_event_adapter.dart';
import './services/google/google_bootstrap.dart';
import './services/google/achievements/achievements_event_adapter.dart';
import './services/google/leaderboards/leaderboards_event_adapter.dart';
// Cloud ports legacy retirés
import 'services/google/identity/google_identity_service.dart';
import 'services/google/identity/identity_status.dart';

// Adapters UI/Audio (hors domaine)
import './services/ui/game_ui_event_adapter.dart';
import './services/audio/audio_event_adapter.dart';
import './services/analytics/analytics_event_adapter.dart';
import './services/analytics/analytics_port.dart';
// HTTP analytics retiré (Firebase-only Callable): utiliser NoOp ou Callable ultérieurement
import 'services/runtime/runtime_actions.dart' as runtime_facade;
import 'services/runtime/clock.dart';
import 'package:paperclip2/services/cloud/cloud_port_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Auth Firebase utilisée directement par le client HTTP (pas de JWT backend dédié)
import 'services/auth/firebase_auth_service.dart';
// HTTP analytics désactivé (NoOp)
import 'utils/logger.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Tout le jeu, monté une fois par lancement : la partie, les services et l'écran.
class Application {
  final GameState gameState;
  final BackgroundMusicService backgroundMusicService = BackgroundMusicService();
  final ThemeService themeService = ThemeService();
  final EventManager eventManager = EventManager.instance;
  final NavigationService navigationService = NavigationService(navigatorKey);

  // CORRECTION: Désactiver Google Play Games sur Web (non supporté)
  final GoogleServicesBundle googleServices = createGoogleServices(enableOnAndroid: !kIsWeb);

  late final GameSessionController gameSessionController;
  late final FlutterGameAudioFacade _gameAudioFacade;
  late final AppLifecycleHandler _appLifecycleHandler;
  late final GameRuntimeCoordinator runtimeCoordinator;

  /// [clock] : l'heure du téléphone, réglable dans les essais.
  Application({Clock? clock}) : gameState = GameState(clock: clock) {
    gameSessionController = GameSessionController(gameState, clock: clock);
    _gameAudioFacade = FlutterGameAudioFacade(backgroundMusicService);
    _appLifecycleHandler = AppLifecycleHandler();
    runtimeCoordinator = GameRuntimeCoordinator(
      gameState: gameState,
      lifecycleHandler: _appLifecycleHandler,
      autoSaveService: gameState.autoSaveService,
      gameSessionController: gameSessionController,
      clock: clock,
    );
  }

  /// Branche les services entre eux. Aucune attente du réseau.
  Future<void> prepare() async {
    // Clean Architecture: injection des ports (domain -> presentation)
    final domainEventSink = EventManagerDomainEventAdapter(eventManager: eventManager);
    gameState.levelSystem.setDomainEventSink(domainEventSink);
    gameState.autoSaveService.setDomainEventSink(domainEventSink);

    // Raccordement explicite au runtime maître (pause autoritaire)
    gameState.productionManager.setPauseBridges(
      reader: () => gameState.isPaused,
    );

    // Init audio (chargement asset / loop) avant démarrage des adapters
    await backgroundMusicService.initialize();

    // Wiring des adapters événementiels (écoute des événements du domaine)
    GameUiEventAdapter.withListeners(
      addListener: gameState.addEventListener,
      removeListener: gameState.removeEventListener,
      ui: FlutterGameUiFacade(navigationService),
    ).start();
    AudioEventAdapter.withListeners(
      addListener: gameState.addEventListener,
      audioPort: _gameAudioFacade,
    ).start();
    AnalyticsEventAdapter.withListeners(
      addListener: gameState.addEventListener,
      // HTTP supprimé: par défaut NoOp (remplaçable par une version Callable ultérieurement)
      port: const NoOpAnalyticsPort(),
    ).start();
    AchievementsEventAdapter.withListeners(
      addListener: gameState.addEventListener,
      removeListener: gameState.removeEventListener,
      service: googleServices.achievements,
    ).start();
    LeaderboardsEventAdapter.withListeners(
      addListener: gameState.addEventListener,
      removeListener: gameState.removeEventListener,
      service: googleServices.leaderboards,
    ).start();

    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    if (kDebugMode) {
      appLogger.debug('Orientation set to portrait');
    }

    NotificationManager.instance.setScaffoldMessengerKey(scaffoldMessengerKey);

    // Initialisation du port Cloud selon la préférence persistée + auto-activation si Firebase déjà signé
    try {
      final prefs = await SharedPreferences.getInstance();
      // SavesFacade supprimé - utilisation directe GamePersistenceOrchestrator

      // Vérifier si l'utilisateur est connecté à Firebase Auth
      final firebaseUser = FirebaseAuthService.instance.currentUser;
      final isFirebaseSignedIn = firebaseUser != null;

      // Filtre mission depuis préférences utilisateur (priorité aux prefs si activées)
      try {
        final missionPref = prefs.getBool('mission_logging');
        if (missionPref != null) {
          Logger.enableMissionMode(missionPref == true);
        }
      } catch (_) {}
      
      // CORRECTION AUTH-CLOUD-FIABILISATION: CloudPort activé automatiquement si utilisateur Firebase connecté
      // Plus de préférence cloud_enabled - la présence d'un utilisateur Firebase suffit
      print('🔥🔥🔥 [MAIN] CloudPort activation | isFirebaseSignedIn=$isFirebaseSignedIn uid=${firebaseUser?.uid} 🔥🔥🔥');
      
      if (isFirebaseSignedIn) {
        final activated = await CloudPortManager.instance.activate(reason: 'boot_firebase_user_authenticated');
        print('🔥🔥🔥 [MAIN] CloudPort.activate() result: $activated 🔥🔥🔥');
      } else {
        print('🔥🔥🔥 [MAIN] CloudPort NOT activated (no Firebase user) 🔥🔥🔥');
        await CloudPortManager.instance.deactivate(reason: 'boot_no_firebase_user');
      }
      
      // P0-1: Provider playerId SUPPRIMÉ - utiliser directement FirebaseAuthService.instance.currentUser?.uid
      // Firebase UID = identité canonique unique (source de vérité)
      print('🔥🔥🔥 [MAIN] Firebase Auth configured 🔥🔥🔥');
      
      if (kDebugMode) {
        final user = FirebaseAuthService.instance.currentUser;
        if (user != null) {
          appLogger.info('[INIT] Firebase user ready | uid=${user.uid}', code: 'init_firebase_ready');
        } else {
          appLogger.warn('[INIT] Firebase user not authenticated', code: 'init_firebase_no_user');
        }
      }
      
      // 2) Listener Google Play Games pour achievements uniquement (pas pour identité cloud)
      // L'identité cloud est gérée exclusivement par Firebase UID
      googleServices.identity.addListener(() async {
        try {
          final status = googleServices.identity.status;
          if (status == IdentityStatus.signedIn) {
            if (kDebugMode) { appLogger.debug('[GPG] Google Play Games connecté (achievements disponibles)'); }
            // Note: La sync cloud est déclenchée par le listener Firebase dans AppBootstrapController
          }
        } catch (_) {}
      });
      
      // CORRECTION CRITIQUE: Le listener Firebase Auth est maintenant installé DANS AppBootstrapController
      // Ceci garantit que la sync cloud démarre AVANT l'affichage de WorldsScreen
      // Voir: lib/services/app_bootstrap_controller.dart:_installFirebaseAuthListener()
    } catch (_) {
      // En cas d'erreur de prefs, désactiver par défaut
      // SavesFacade supprimé - CloudPortManager utilisé directement
    }
  }

  /// Arrête tout ce qui tourne, comme la fin du processus.
  @visibleForTesting
  void stop() {
    gameSessionController.stopSession();
    gameState.autoSaveService.stop();
    _appLifecycleHandler.unregister();
  }

  Widget build() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: gameState),
        ChangeNotifierProvider.value(value: gameSessionController),
        // Exposer l'identité comme ChangeNotifier pour propager les changements de connexion à l'UI
        ChangeNotifierProvider<GoogleIdentityService>.value(value: googleServices.identity),
        Provider<GameRuntimeCoordinator>.value(value: runtimeCoordinator),
        Provider<runtime_facade.RuntimeActions>(
          create: (_) => runtime_facade.RuntimeActions(
            runtimeCoordinator: runtimeCoordinator,
          ),
        ),
        // SavesFacade supprimé - plus nécessaire
        Provider<NavigationService>.value(value: navigationService),
        Provider<BackgroundMusicService>.value(value: backgroundMusicService),
        ChangeNotifierProvider.value(value: themeService),
        ChangeNotifierProvider.value(value: EventManager.instance),
        Provider<GoogleServicesBundle>.value(value: googleServices),
        ChangeNotifierProvider<AppBootstrapController>(
          create: (_) => AppBootstrapController(
            gameState: gameState,
            audioPort: _gameAudioFacade,
            backgroundMusicService: backgroundMusicService,
            themeService: themeService,
            runtimeCoordinator: runtimeCoordinator,
          ),
        ),
      ],
      child: const MyApp(),
    );
  }
}

void main() async {
  print('🔥🔥🔥 [MAIN] Application starting... 🔥🔥🔥');
  
  try {
    print('🔥🔥🔥 [MAIN] Initializing Flutter binding 🔥🔥🔥');
    WidgetsFlutterBinding.ensureInitialized();
    
    print('🔥🔥🔥 [MAIN] Initializing Firebase 🔥🔥🔥');
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    
    print('🔥🔥🔥 [MAIN] Loading .env file 🔥🔥🔥');
    await dotenv.load(fileName: '.env');
    
    // Log de démarrage propre
    appLogger.info('Application démarrée', code: 'app_start', ctx: {
      'version': GameConstants.APP_VERSION,
      'environment': kReleaseMode ? 'production' : 'debug',
    });
    final _functionsApiBase = dotenv.env['FUNCTIONS_API_BASE'] ?? '';
    
    if (_functionsApiBase.isEmpty) {
      throw Exception('Configuration manquante: FUNCTIONS_API_BASE');
    }
    // Activer le filtre de logs mission par défaut en debug, sauf opt-out explicite
    try {
      bool enableMission = kDebugMode; // défaut: ON en debug
      final missionEnv = (dotenv.env['MISSION_LOG'] ?? '').toLowerCase();
      if (missionEnv == 'off' || missionEnv == 'false' || missionEnv == '0') {
        enableMission = false;
      } else if (missionEnv == 'on' || missionEnv == 'true' || missionEnv == '1') {
        enableMission = true;
      }
      if (enableMission) {
        Logger.enableMissionMode(true);
        // Filtrer au maximum les sorties Dart: ne laisser passer que les logs "mission"
        try {
          final original = debugPrint;
          debugPrint = (String? message, {int? wrapWidth}) {
            if (message == null) return;
            final m = message;
            final hasEmoji = m.startsWith('🆕') || m.startsWith('🔀') || m.startsWith('🧳') || m.startsWith('▶️') || m.startsWith('💾') || m.startsWith('☁️') || m.startsWith('🌐') || m.startsWith('📃') || m.startsWith('🚀') || m.startsWith('⚠️') || m.startsWith('❌') || m.startsWith('✅') || m.startsWith('🗄️') || m.startsWith('🧹') || m.startsWith('🩹') || m.startsWith('📤') || m.startsWith('📥') || m.startsWith('🔥') || m.startsWith('🔐');
            final hasTag = m.contains('[runtime]') || m.contains('[persist]') || m.contains('[cloud-http]');
            if (hasEmoji || hasTag) {
              original(message, wrapWidth: wrapWidth);
            }
          };
        } catch (_) {}
      }
    } catch (_) {}
    FlutterError.onError = (FlutterErrorDetails details) {
      appLogger.error(
        'Flutter error: ${details.exceptionAsString()}',
        code: 'flutter_error',
        ctx: {'stack': kReleaseMode ? '<hidden>' : (details.stack?.toString() ?? '')},
      );
    };
    if (kDebugMode) {
      appLogger.debug('Flutter binding initialized');
    }

    final application = Application();
    await application.prepare();
    runApp(application.build());
  } catch (e, stackTrace) {
    if (kDebugMode) {
      appLogger.error('Fatal error during initialization: $e', code: 'init_fatal', ctx: {
        'stack': stackTrace.toString(),
      });
    }
    rethrow;
  }
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (kDebugMode) {
      print('🔥🔥🔥 [MyApp] build() called 🔥🔥🔥');
    }
    
    try {
      final themeServiceProvider = Provider.of<ThemeService>(context);
      
      if (kDebugMode) {
        print('🔥🔥🔥 [MyApp] Got ThemeService, building MaterialApp 🔥🔥🔥');
      }

      return MaterialApp(
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        title: 'PaperClip Game',
        theme: themeServiceProvider.getLightTheme(),
        darkTheme: themeServiceProvider.getDarkTheme(),
        themeMode: themeServiceProvider.themeMode,
        home: const BootstrapScreen(),
        debugShowCheckedModeBanner: false,
      );
    } catch (e, st) {
      if (kDebugMode) {
        print('🔥🔥🔥 [MyApp] ERROR in build(): $e 🔥🔥🔥');
        print('Stack: $st');
      }
      rethrow;
    }
  }
}