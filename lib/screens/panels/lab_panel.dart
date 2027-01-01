import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/agent.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/research_node.dart';
import 'package:paperclip2/screens/panels/research_panel.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Labo : points d'innovation, quantum, agents, formation et recherches permanentes.
class LabPanel extends StatelessWidget {
  const LabPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final game = context.read<GameState>();
    // Tout ce qui n'est pas dans les Améliorations, sauf ce qui débloque un agent :
    // c'est sur la carte de l'agent.
    final nodes = game.research.allNodes.where((n) =>
        n.id != 'root' &&
        n.effect.params['agentId'] == null &&
        (n.category == ResearchCategory.AGENTS || n.category == ResearchCategory.META));
    bool isTeam(ResearchNode n) => n.category == ResearchCategory.AGENTS || n.id.startsWith('agent_');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardRow(_InnovationPoints(), _Quantum()),
          const SizedBox(height: 8),
          Text(
            'Gagnés à certains niveaux, et en lançant une nouvelle version. '
            'Les points débloquent, le quantum fait travailler les agents.',
            style: onCardSoft(context),
          ),
          FoldMenus(
            name: 'Labo',
            initiallyOpen: 'Agents',
            menus: [
              FoldMenu(
                icon: Icons.smart_toy,
                title: 'Agents',
                color: PaperclipColors.cardAutomates,
                summary: (g) => '${g.agents.activeCount} au travail sur ${g.agents.maxSlots} places',
                children: [
                  Text(
                    'Un agent travaille seul pendant ${GameConstants.AGENT_DURATION_HOURS} heures, '
                    'même en ton absence.',
                    style: onCardSoft(context),
                  ),
                  for (final agent in game.agents.allAgents)
                    _AgentCard(
                      agent.id,
                      game.research.allNodes
                          .firstWhere((n) => n.effect.params['agentId'] == agent.id)
                          .id,
                    ),
                ],
              ),
              researchMenu(
                title: 'Former et agrandir l\'équipe',
                icon: Icons.school,
                color: PaperclipColors.cardMoney,
                nodes: nodes.where(isTeam),
              ),
              researchMenu(
                title: 'Recherches permanentes',
                icon: Icons.all_inclusive,
                color: PaperclipColors.cardTotal,
                nodes: nodes.where((n) => !isTeam(n)),
                detail: 'gardées d\'une version à l\'autre',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InnovationPoints extends StatelessWidget {
  const _InnovationPoints();

  @override
  Widget build(BuildContext context) {
    final points = context.select<GameState, int>((g) => g.pointsInnovation);
    return ValueCard(
      label: 'Points d\'innovation',
      value: GameFormat.intWithSeparators(points),
      color: PaperclipColors.cardTotal,
    );
  }
}

class _Quantum extends StatelessWidget {
  const _Quantum();

  @override
  Widget build(BuildContext context) {
    final quantum = context.select<GameState, int>((g) => g.quantum);
    return ValueCard(
      label: 'Quantum',
      value: GameFormat.intWithSeparators(quantum),
      color: PaperclipColors.cardStock,
    );
  }
}

IconData _icon(AgentType type) => switch (type) {
      AgentType.PRODUCTION => Icons.precision_manufacturing,
      AgentType.MARKET => Icons.trending_up,
      AgentType.RESOURCE => Icons.inventory_2,
      AgentType.INNOVATION => Icons.lightbulb,
    };

String _timeLeft(int minutes) =>
    minutes >= 60 ? '${minutes ~/ 60} h ${'${minutes % 60}'.padLeft(2, '0')}' : '$minutes min';

/// Un agent : à débloquer avec des points, puis à mettre au travail.
class _AgentCard extends StatelessWidget {
  final String id;
  /// Recherche qui le débloque.
  final String researchId;

  const _AgentCard(this.id, this.researchId);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({
          bool unlocked,
          bool active,
          int minutes,
          bool slotFree,
          int missing,
          bool open,
          bool buyable,
          String? note,
        })>((g) {
      final agent = g.agents.getAgent(id)!;
      final research = g.research.getNode(researchId)!;
      return (
        unlocked: agent.isUnlocked,
        active: agent.isActive,
        minutes: ((agent.remainingTime?.inSeconds ?? 0) / 60).ceil(),
        slotFree: g.agents.availableSlots > 0,
        missing: agent.activationCost - g.quantum,
        open: agent.isUnlocked || research.isAvailable,
        buyable: g.research.canResearch(researchId),
        note: agent.isUnlocked ? null : researchNote(g, research),
      );
    });
    final game = context.read<GameState>();
    final agent = game.agents.getAgent(id)!;

    String? note;
    Widget? action;
    if (!view.unlocked) {
      note = view.note;
      if (view.open) {
        action = BuyButton(
          icon: Icons.lock_open,
          label: 'Débloquer · ${researchCost(game.research.getNode(researchId)!)}',
          onPressed: view.buyable ? () => game.purchaseResearch(researchId) : null,
        );
      }
    } else if (view.active) {
      note = 'Au travail, encore ${_timeLeft(view.minutes)}';
      action = OutlinedButton(
        onPressed: () => game.deactivateAgent(id),
        style: OutlinedButton.styleFrom(
          foregroundColor: GameTone.of(context).text,
          side: BorderSide(color: GameTone.of(context).textSoft),
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          textStyle: Theme.of(context).textTheme.labelLarge,
        ),
        child: const Text('Arrêter, sans remboursement', textAlign: TextAlign.center),
      );
    } else {
      if (!view.slotFree) {
        note = 'Toutes les places sont prises';
      } else if (view.missing > 0) {
        note = 'Il manque ${view.missing} quantum';
      }
      action = BuyButton(
        icon: Icons.play_arrow,
        label: 'Activer ${GameConstants.AGENT_DURATION_HOURS} heures · ${agent.activationCost} quantum',
        onPressed: view.slotFree && view.missing <= 0
            ? () => game.activateAgent(id)
            : null,
      );
    }

    return GameCard(
      icon: view.open ? _icon(agent.type) : Icons.lock_outline,
      title: agent.name,
      subtitle: agent.description,
      note: note,
      color: !view.open
          ? PaperclipColors.cardMetal
          : (view.active ? PaperclipColors.cardMoney : insideMenu(PaperclipColors.cardAutomates)),
      action: action,
    );
  }
}
