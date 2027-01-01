import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/agent.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/panels/research_panel.dart' show QuantumCard;
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Agents : débloqués par une recherche, activés quelques heures contre du quantum.
class AgentsPanel extends StatefulWidget {
  const AgentsPanel({super.key});

  @override
  State<AgentsPanel> createState() => _AgentsPanelState();
}

class _AgentsPanelState extends State<AgentsPanel> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final agents = context.read<GameState>().agents.allAgents;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardRow(QuantumCard(), _Slots()),
          const SizedBox(height: 8),
          Text(
            'Un agent travaille seul pendant ${GameConstants.AGENT_DURATION_HOURS} heures, même en ton absence, '
            'contre du quantum. Le quantum se gagne en recommençant une partie, et à certains niveaux.',
            style: onCardSoft(context),
          ),
          for (final agent in agents)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _AgentCard(agent.id),
            ),
        ],
      ),
    );
  }
}

class _Slots extends StatelessWidget {
  const _Slots();

  @override
  Widget build(BuildContext context) {
    final slots = context.select<GameState, String>(
      (g) => '${g.agents.activeCount} / ${g.agents.maxSlots}',
    );
    return ValueCard(label: 'Agents au travail', value: slots, color: PaperclipColors.cardTotal);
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

class _AgentCard extends StatelessWidget {
  final String id;

  const _AgentCard(this.id);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({bool unlocked, bool active, int minutes, bool slotFree, int missing})>((g) {
      final agent = g.agents.getAgent(id)!;
      return (
        unlocked: agent.isUnlocked,
        active: agent.isActive,
        minutes: ((agent.remainingTime?.inSeconds ?? 0) / 60).ceil(),
        slotFree: g.agents.availableSlots > 0,
        missing: agent.activationCost - g.quantum,
      );
    });
    final agent = context.read<GameState>().agents.getAgent(id)!;

    String? note;
    Widget? action;
    if (!view.unlocked) {
      note = 'À débloquer dans Recherche';
    } else if (view.active) {
      note = 'Au travail, encore ${_timeLeft(view.minutes)}';
      action = OutlinedButton(
        onPressed: () => context.read<GameState>().deactivateAgent(id),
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
            ? () => context.read<GameState>().activateAgent(id)
            : null,
      );
    }

    return GameCard(
      icon: view.unlocked ? _icon(agent.type) : Icons.lock_outline,
      title: agent.name,
      subtitle: agent.description,
      note: note,
      color: !view.unlocked
          ? PaperclipColors.cardMetal
          : (view.active ? PaperclipColors.cardMoney : PaperclipColors.cardAutomates),
      action: action,
    );
  }
}
