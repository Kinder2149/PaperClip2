// lib/screens/main_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/widgets/layout/app_scaffold.dart';
import '../models/event_system.dart';
import '../services/theme_service.dart';
import '../services/background_music.dart';
import '../services/notification_manager.dart';
import '../services/offline_progress_service.dart' show OfflineProgressResult;
import 'package:paperclip2/services/runtime/runtime_actions.dart';
import '../widgets/indicators/notification_widgets.dart';
import '../widgets/dialogs/offline_progress_dialog.dart';
import '../widgets/dialogs/old_game_dialog.dart';
import '../services/game_runtime_coordinator.dart';
import '../theme/game_tone.dart';
import '../widgets/design_system/game_cards.dart';
import '../widgets/story/story_card.dart';
import 'ending_screen.dart';
import 'level_up_screen.dart';

import 'panels/production_panel.dart';
import 'panels/market_panel.dart';
import 'panels/research_panel.dart';
import 'panels/lab_panel.dart';
import 'panels/progression_panel.dart';
import 'panels/statistics_panel.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({Key? key}) : super(key: key);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  BackgroundMusicService? _backgroundMusicService;
  /// Messages à montrer, l'un après l'autre.
  final ValueNotifier<List<GameNotification>> _messages = ValueNotifier(const []);
  bool _endingOpen = false;

  /// Bilans d'absence encore à montrer.
  final List<OfflineProgressResult> _absences = [];
  bool _welcoming = false;
  late final GameRuntimeCoordinator _runtime = context.read<GameRuntimeCoordinator>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationManager.instance.gameScreen = _showMessage;
    
    // Configurer le callback pour afficher la notification offline
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      
      _runtime.setOfflineProgressCallback((result) {
        if (mounted) setState(() => _absences.add(result));
      });
      context.read<RuntimeActions>().startSession();
    });
    _playBackgroundMusic();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _backgroundMusicService ??= context.read<BackgroundMusicService>();
  }

  /// Montre au joueur, l'un après l'autre : la mise à jour, « Bon retour », puis
  /// ses nouveaux niveaux. La conversation attend que tout soit fermé.
  void _welcomeWhenDue() {
    if (_welcoming) return;
    _welcoming = true;
    final game = context.read<GameState>()..isStoryHidden = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      while (true) {
        if (!mounted) break;
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) break;
        if (game.oldGameToAnnounce != null) {
          // Fermé sans le joueur : il reste à lire.
          if (!await OldGameDialog.open(context)) break;
        } else if (_absences.isNotEmpty) {
          await OfflineProgressDialog.show(context, _absences.removeAt(0));
        } else if (game.levelUps != null) {
          await LevelUpScreen.open(context);
        } else {
          break;
        }
      }
      game.isStoryHidden = false;
      _welcoming = false;
      if (mounted) setState(() {});
    });
  }

  bool _showMessage(GameNotification message) {
    // Une autre page est ouverte par-dessus : le message s'affiche là-bas.
    if (!mounted || !(ModalRoute.of(context)?.secondaryAnimation?.isDismissed ?? true)) {
      return false;
    }
    if (_messages.value.every((m) => m.message != message.message)) {
      _messages.value = [..._messages.value, message];
    }
    return true;
  }

  Future<void> _playBackgroundMusic() async {
    final backgroundMusicService = context.read<BackgroundMusicService>();
    final enterpriseName = context.read<GameState>().enterpriseName;
    await backgroundMusicService.initialize();
    // Coupée par le joueur, elle le reste.
    if (mounted) await backgroundMusicService.loadGameMusicState(enterpriseName);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // La gestion de l'offline est faite automatiquement par GameRuntimeCoordinator
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _runtime.setOfflineProgressCallback(null);
    final manager = NotificationManager.instance;
    if (manager.gameScreen == _showMessage) manager.gameScreen = null;
    _messages.dispose();
    // Mise en pause seulement : le lecteur resservira en revenant dans le jeu.
    _backgroundMusicService?.pause();
    super.dispose();
  }

  void _openProgression() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const _ProgressionScreen()),
    );
  }

  /// Ouvre la scène de fin d'elle-même, une fois, quand rien d'autre n'est ouvert.
  void _openEndingWhenDue() {
    if (_endingOpen) return;
    _endingOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) await EndingScreen.open(context);
      _endingOpen = false;
    });
  }

  void _openTab(int index, _Locks locks) {
    if (index == 1 && !locks.market) {
      _announceLock('Le Marché s\'ouvre au niveau ${GameConstants.MARKET_UNLOCK_LEVEL}.');
    } else if (index == 2 && !locks.upgrades) {
      _announceLock('Les Améliorations s\'ouvrent au niveau ${GameConstants.UPGRADES_UNLOCK_LEVEL}.');
    } else if (index == 3 && !locks.lab) {
      _announceLock('Le Labo s\'ouvre au niveau ${GameConstants.LAB_UNLOCK_LEVEL}.');
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  void _announceLock(String message) {
    // Réponse à un appui : devant les messages en attente, à la place de la précédente.
    _messages.value = [
      GameNotification(
        message: message,
        level: NotificationLevel.INFO,
        duration: const Duration(seconds: 3),
      ),
      ..._messages.value.where((m) => m.message != message),
    ];
  }

  Widget _buildTab(int index) {
    switch (index) {
      case 1:
        return const ScrollHint(child: MarketPanel());
      case 2:
        return const ScrollHint(child: ResearchPanel());
      case 3:
        return const ScrollHint(child: LabPanel());
      default:
        return const ProductionPanel();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Pas de Consumer<GameState> ici : chaque zone s'abonne à ce qu'elle affiche.
    final locks = context.select<GameState, _Locks>(
      (g) => (market: g.isMarketUnlocked, upgrades: g.isUpgradesUnlocked, lab: g.isLabUnlocked),
    );
    final open = [true, locks.market, locks.upgrades, locks.lab];
    // Onglet refermé par un recommencement : on reste sur Production ensuite.
    if (!open[_selectedIndex]) _selectedIndex = 0;
    final index = _selectedIndex;
    final mood = context.select<GameState, int>((g) => g.storyMood);
    final endingDue = context.select<GameState, bool>((g) => g.isEndingDue);
    final oldGameDue = context.select<GameState, bool>((g) => g.oldGameToAnnounce != null);
    final levelsDue = context.select<GameState, bool>((g) => g.levelUps != null);
    if (ModalRoute.isCurrentOf(context) ?? true) {
      if (oldGameDue || levelsDue || _absences.isNotEmpty) {
        _welcomeWhenDue();
      } else if (endingDue && !_welcoming) {
        _openEndingWhenDue();
      }
    }

    return AnimatedTheme(
      duration: const Duration(seconds: 2),
      data: ThemeService().getGameTheme(GameTone.forMood(mood)),
      // Builder : les réglages ouverts depuis la barre héritent du thème.
      // Messager à part : un message resté d'un autre écran ne couvre pas le jeu.
      child: ScaffoldMessenger(
        child: Builder(builder: (context) {
          return AppScaffold(
            onBadgePressed: _openProgression,
            body: Column(
              children: [
                const StoryCard(),
                Expanded(
                  // Les annonces passent sous le message de l'IA, sans le couvrir.
                  child: Stack(
                    children: [
                      _buildTab(index),
                      _Announcements(_messages),
                    ],
                  ),
                ),
              ],
            ),
            // Quatre onglets : « Améliorations » doit tenir sur une ligne.
            bottomNavigationBar: MediaQuery.withClampedTextScaling(
              maxScaleFactor: (MediaQuery.sizeOf(context).width / 360).clamp(1.0, 1.3),
              child: NavigationBar(
                selectedIndex: index,
                onDestinationSelected: (i) => _openTab(i, locks),
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.factory),
                    label: 'Production',
                  ),
                  _destination(Icons.shopping_cart, 'Marché', locks.market,
                      GameConstants.MARKET_UNLOCK_LEVEL),
                  _destination(Icons.upgrade, 'Améliorations', locks.upgrades,
                      GameConstants.UPGRADES_UNLOCK_LEVEL),
                  _destination(Icons.science, 'Labo', locks.lab, GameConstants.LAB_UNLOCK_LEVEL),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  NavigationDestination _destination(IconData icon, String label, bool open, int level) {
    return NavigationDestination(
      icon: Icon(open ? icon : Icons.lock_outline),
      label: open ? label : 'Niveau $level',
      tooltip: open ? label : '$label : niveau $level',
    );
  }
}

typedef _Locks = ({bool market, bool upgrades, bool lab});

/// Annonces du jeu, une seule à la fois : les événements, puis les messages.
class _Announcements extends StatelessWidget {
  final ValueNotifier<List<GameNotification>> messages;
  static const double _top = 10;

  const _Announcements(this.messages);

  @override
  Widget build(BuildContext context) {
    final events = context.read<EventManager>().notificationStream;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: ListenableBuilder(
        listenable: Listenable.merge([events, messages]),
        builder: (context, _) {
          final event = events.value;
          final message = messages.value.firstOrNull;
          if (event == null && message == null) return const SizedBox.shrink();
          // La clé donne à chaque annonce son propre bandeau, ouvert de zéro.
          return Stack(
            children: [
              if (event != null)
                AnimatedNotificationOverlay(
                  key: ValueKey(event.id),
                  event: event,
                  top: _top,
                  onDismiss: () {
                    if (events.value == event) events.value = null;
                  },
                )
              else
                AnimatedNotificationOverlay(
                  key: ObjectKey(message),
                  event: _asEvent(message!),
                  top: _top,
                  duration: message.duration,
                  onDismiss: () =>
                      messages.value = messages.value.where((m) => m != message).toList(),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Première ligne en titre, le reste en dessous.
  static NotificationEvent _asEvent(GameNotification message) {
    final lines = message.message.split('\n');
    final (priority, icon) = switch (message.level) {
      NotificationLevel.ERROR => (NotificationPriority.CRITICAL, Icons.error_outline),
      NotificationLevel.WARNING => (NotificationPriority.HIGH, Icons.warning_amber),
      NotificationLevel.SUCCESS => (NotificationPriority.MEDIUM, Icons.check_circle_outline),
      NotificationLevel.INFO => (NotificationPriority.MEDIUM, Icons.info_outline),
    };
    return NotificationEvent(
      title: lines.first,
      description: lines.skip(1).join(' '),
      icon: icon,
      priority: priority,
      type: EventType.INFO,
    );
  }
}

/// Ouvert en touchant le badge de niveau.
class _ProgressionScreen extends StatelessWidget {
  const _ProgressionScreen();

  @override
  Widget build(BuildContext context) {
    final mood = context.select<GameState, int>((g) => g.storyMood);
    return Theme(
      // La barre suit l'histoire ; les pages de chiffres restent claires.
      data: ThemeService().getGameTheme(GameTone.forMood(mood)).copyWith(
            scaffoldBackgroundColor: GameTone.bright.background,
          ),
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Mon parcours'),
            bottom: const TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [Tab(text: 'Progression'), Tab(text: 'Statistiques')],
            ),
          ),
          body: const TabBarView(children: [ProgressionPanel(), StatisticsPanel()]),
        ),
      ),
    );
  }
}
