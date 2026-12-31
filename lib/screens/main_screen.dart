// lib/screens/main_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/widgets/layout/app_scaffold.dart';
import '../models/event_system.dart';
import '../services/theme_service.dart';
import '../services/background_music.dart';
import 'package:paperclip2/services/runtime/runtime_actions.dart';
import '../widgets/indicators/notification_widgets.dart';
import '../widgets/dialogs/offline_progress_dialog.dart';
import '../widgets/dialogs/old_game_dialog.dart';
import '../services/game_runtime_coordinator.dart';
import '../theme/game_tone.dart';
import '../widgets/story/story_card.dart';
import 'ending_screen.dart';

import 'panels/production_panel.dart';
import 'panels/market_panel.dart';
import 'panels/research_panel.dart';
import 'panels/agents_panel.dart';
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
  bool _endingOpen = false;
  bool _oldGameOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // Configurer le callback pour afficher la notification offline
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      
      try {
        final coordinator = context.read<GameRuntimeCoordinator>();
        coordinator.setOfflineProgressCallback((result) {
          // Seuil minimum: 60 secondes d'absence
          if (result.absenceDuration.inSeconds >= 60) {
            if (!mounted) return;
            OfflineProgressDialog.show(context, result);
          }
        });
      } catch (_) {}
      
      context.read<RuntimeActions>().startSession();
    });
    _playBackgroundMusic();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _backgroundMusicService ??= context.read<BackgroundMusicService>();
  }

  Future<void> _playBackgroundMusic() async {
    final backgroundMusicService = context.read<BackgroundMusicService>();
    await backgroundMusicService.initialize();
    await backgroundMusicService.play();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // La gestion de l'offline est faite automatiquement par GameRuntimeCoordinator
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backgroundMusicService?.dispose();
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

  /// Une fois pour les joueurs d'avant la refonte. Il revient tant qu'il n'a pas été fermé.
  void _openOldGameWhenDue() {
    if (_oldGameOpen) return;
    _oldGameOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) await OldGameDialog.open(context);
      _oldGameOpen = false;
    });
  }

  void _openTab(int index, _Locks locks) {
    if (index == 1 && !locks.market) {
      _announceLock('Le Marché s\'ouvre au niveau ${GameConstants.MARKET_UNLOCK_LEVEL}.');
    } else if (index == 2 && !locks.upgrades) {
      _announceLock('Les Améliorations s\'ouvrent au niveau ${GameConstants.UPGRADES_UNLOCK_LEVEL}.');
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  void _announceLock(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildTab(int index) {
    switch (index) {
      case 1:
        return const MarketPanel();
      case 2:
        return const _UpgradesTab();
      default:
        return const ProductionPanel();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Pas de Consumer<GameState> ici : chaque zone s'abonne à ce qu'elle affiche.
    final locks = context.select<GameState, _Locks>(
      (g) => (market: g.isMarketUnlocked, upgrades: g.isUpgradesUnlocked),
    );
    final open = [true, locks.market, locks.upgrades];
    // Onglet refermé par un recommencement : on reste sur Production ensuite.
    if (!open[_selectedIndex]) _selectedIndex = 0;
    final index = _selectedIndex;
    final mood = context.select<GameState, int>((g) => g.storyMood);
    final endingDue = context.select<GameState, bool>((g) => g.isEndingDue);
    final oldGameDue = context.select<GameState, bool>((g) => g.oldGameToAnnounce != null);
    if (oldGameDue) _openOldGameWhenDue();
    if (endingDue && (ModalRoute.isCurrentOf(context) ?? true)) _openEndingWhenDue();

    return AnimatedTheme(
      duration: const Duration(seconds: 2),
      data: ThemeService().getGameTheme(GameTone.forMood(mood)),
      // Builder : les réglages ouverts depuis la barre héritent du thème.
      child: Builder(
        builder: (context) {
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
                      Consumer<EventManager>(
                        builder: (context, eventManager, _) {
                          final notification = eventManager.notificationStream.value;
                          if (notification == null) return const SizedBox.shrink();
                          return AnimatedNotificationOverlay(
                            event: notification,
                            onDismiss: () {
                              eventManager.notificationStream.value = null;
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: NavigationBar(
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
              ],
            ),
          );
        },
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

typedef _Locks = ({bool market, bool upgrades});

/// Recherches et agents.
class _UpgradesTab extends StatelessWidget {
  const _UpgradesTab();

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(tabs: [Tab(text: 'Recherche'), Tab(text: 'Agents')]),
          Expanded(child: TabBarView(children: [ResearchPanel(), AgentsPanel()])),
        ],
      ),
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
