import 'package:flutter/material.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/widgets/design_system/design_system.dart';

/// Panel progression - Système de reset et méta-progression
class ProgressionPanel extends StatefulWidget {
  const ProgressionPanel({Key? key}) : super(key: key);

  @override
  State<ProgressionPanel> createState() => _ProgressionPanelState();
}

class _ProgressionPanelState extends State<ProgressionPanel> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    
    return Consumer<GameState>(
      builder: (context, gameState, child) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(gameState),
              DesignTokens.sectionGap,
              _buildLevel(gameState),
              DesignTokens.sectionGap,
              _buildLifetimeStats(gameState),
              // Le prestige n'est proposé qu'à la fin : métal mondial épuisé.
              if (gameState.marketManager.isMetalDepleted) ...[
                DesignTokens.sectionGap,
                _buildResetSection(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(GameState gameState) {
    return PanelHeader(
      emoji: '📈',
      title: 'Progression',
      metrics: !gameState.isLabUnlocked ? null : [
        MetricData(
          label: 'Quantum',
          value: GameFormat.intWithSeparators(gameState.rareResources.quantum),
          color: Colors.cyan,
        ),
        MetricData(
          label: 'Points d\'innovation',
          value: GameFormat.intWithSeparators(gameState.rareResources.pointsInnovation),
          color: Colors.purple,
        ),
      ],
    );
  }

  Widget _buildLevel(GameState gameState) {
    final level = gameState.levelSystem;
    return Card(
      child: Padding(
        padding: DesignTokens.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(emoji: '⭐', title: 'Niveau ${level.level}'),
            DesignTokens.sectionGap,
            LinearProgressIndicator(
              value: level.experienceProgress.clamp(0.0, 1.0),
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
            ),
            DesignTokens.smallGap,
            Text('Expérience : ${GameFormat.number(level.experience, decimals: 0)} / '
                '${GameFormat.number(level.experienceForNextLevel, decimals: 0)}'),
          ],
        ),
      ),
    );
  }

  Widget _buildLifetimeStats(GameState gameState) {
    return Card(
      child: Padding(
        padding: DesignTokens.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle(
              emoji: '📊',
              title: 'Depuis le début',
            ),
            DesignTokens.sectionGap,
            _buildStatRow(
              'Nouvelles versions',
              '${gameState.rareResources.totalResets}',
              Icons.refresh,
            ),
            if (gameState.isLabUnlocked) ...[
              _buildStatRow(
              'Quantum au total',
              GameFormat.intWithSeparators(gameState.rareResources.quantumLifetime),
              Icons.flash_on,
            ),
            _buildStatRow(
              'Points d\'innovation au total',
              GameFormat.intWithSeparators(gameState.rareResources.innovationPointsLifetime),
              Icons.lightbulb,
            ),
            ],
            const Divider(height: 24),
            _buildStatRow(
              'Trombones de cette partie',
              GameFormat.intWithSeparators(gameState.statistics.totalPaperclipsProduced),
              Icons.attach_file,
            ),
            _buildStatRow(
              'Temps de jeu',
              GameFormat.duration(Duration(seconds: gameState.statistics.totalGameTimeSec)),
              Icons.timer,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetSection() {
    return Card(
      child: Padding(
        padding: DesignTokens.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle(emoji: '🔁', title: 'Nouvelle version'),
            DesignTokens.smallGap,
            const Text('Il n\'y a plus de métal sur Terre. '
                'Une nouvelle version peut prendre la suite, avec tes bonus.'),
            DesignTokens.sectionGap,
            FilledButton(
              onPressed: _openEnding,
              child: const Text('Voir la nouvelle version', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEnding() async {
    final started = await EndingScreen.open(context);
    // Nouvelle partie lancée : retour à l'écran de jeu.
    if (started && mounted) Navigator.of(context).pop();
  }
}
