// lib/widgets/resources/resource_widgets.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import '../../services/format/game_format.dart';

class MoneyDisplay extends StatelessWidget {
  const MoneyDisplay({super.key});

  static String formatNumber(dynamic number, {bool isInteger = false, bool showExactCount = false}) {
    // Convertir en double si c'est un int
    double value = number is int ? number.toDouble() : number;
    // Si showExactCount est true, on affiche le nombre exact sans formatage
    if (showExactCount) {
      if (isInteger) {
        return value.toStringAsFixed(0);
      }
      return value.toString();
    }

    if (value < 1000) {
      return GameFormat.money(
        value,
        decimals: isInteger ? 0 : 2,
      );
    }

    return '${GameFormat.quantityCompact(value, decimals: 3)} €';
  }

  @override
  Widget build(BuildContext context) {
    return Selector<GameState, double>(
      selector: (context, gameState) => gameState.player.money,
      builder: (context, money, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          decoration: BoxDecoration(
            color: Colors.green.shade100,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(25),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.euro, size: 20),
              const SizedBox(width: 8),
              Text(
                formatNumber(money),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Jauge « Métal restant sur Terre ».
class ResourceStatusWidget extends StatelessWidget {
  const ResourceStatusWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({double ratio, int percent})>(
      (g) => (
        ratio: g.marketManager.remainingMetalRatio,
        percent: g.marketManager.remainingMetalPercent,
      ),
    );
    final tone = GameTone.of(context);
    final bold = TextStyle(color: tone.text, fontWeight: FontWeight.bold);
    final empty = view.percent == 0;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.card(PaperclipColors.cardMetal),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Métal restant sur Terre', style: bold.copyWith(fontSize: 15)),
                ),
                const SizedBox(width: 8),
                Text('${view.percent}\u00a0%', style: bold.copyWith(fontSize: 20)),
              ],
            ),
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: Container(
                // Jauge vide : cernée de rouge, à la même taille.
                foregroundDecoration: empty
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: PaperclipColors.gaugeEmpty, width: 1.5),
                      )
                    : null,
                child: LinearProgressIndicator(
                  value: view.ratio,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(5),
                  color: PaperclipColors.gameBar,
                  backgroundColor: tone.gaugeTrack,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResourceOverviewView {
  final double money;
  final double paperclips;
  final double metal;
  final double maxMetalStorage;

  const _ResourceOverviewView({
    required this.money,
    required this.paperclips,
    required this.metal,
    required this.maxMetalStorage,
  });

  @override
  bool operator ==(Object other) {
    return other is _ResourceOverviewView &&
        other.money == money &&
        other.paperclips == paperclips &&
        other.metal == metal &&
        other.maxMetalStorage == maxMetalStorage;
  }

  @override
  int get hashCode => Object.hash(money, paperclips, metal, maxMetalStorage);
}

class ResourceOverview extends StatelessWidget {
  const ResourceOverview({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<GameState, _ResourceOverviewView>(
      selector: (context, gameState) {
        final player = gameState.player;
        return _ResourceOverviewView(
          money: player.money,
          paperclips: player.paperclips,
          metal: player.metal,
          maxMetalStorage: player.maxMetalStorage,
        );
      },
      builder: (context, view, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ressources',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _ResourceItem(
                      icon: Icons.euro,
                      label: 'Argent',
                      value: GameFormat.money(view.money, decimals: 2),
                      color: Colors.green,
                    ),
                    _ResourceItem(
                      icon: Icons.link,
                      label: 'Trombones',
                      value: GameFormat.intWithSeparators(view.paperclips.floor()),
                      color: Colors.blue,
                    ),
                    _ResourceItem(
                      icon: Icons.straighten,
                      label: 'Métal',
                      value: '${GameFormat.number(view.metal, decimals: 1)}/${GameFormat.number(view.maxMetalStorage, decimals: 0)}',
                      color: Colors.grey,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ResourceItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _ResourceItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ],
    );
  }
}