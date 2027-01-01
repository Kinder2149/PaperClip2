import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/research_node.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Recherches : le seul système d'améliorations du jeu.
class ResearchPanel extends StatefulWidget {
  const ResearchPanel({super.key});

  @override
  State<ResearchPanel> createState() => _ResearchPanelState();
}

class _ResearchPanelState extends State<ResearchPanel> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final nodes = context.read<GameState>().research.allNodes;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: MoneyBadge()),
          const SizedBox(height: 12),
          const CardRow(_InnovationPoints(), QuantumCard()),
          const SizedBox(height: 8),
          Text(
            'Points d\'innovation et quantum se gagnent en recommençant une partie, '
            'et à certains niveaux.',
            style: onCardSoft(context),
          ),
          for (final section in _sections) ..._buildSection(section, nodes),
        ],
      ),
    );
  }

  List<Widget> _buildSection(_Section section, List<ResearchNode> nodes) {
    // « Marketing I » et « Marketing II » partagent une seule carte.
    final families = <String, List<String>>{};
    for (final node in nodes) {
      if (node.category != section.category || node.id == 'root') continue;
      families.putIfAbsent(node.name.replaceFirst(_level, ''), () => []).add(node.id);
    }
    // La Réputation, la moins chère, passe en tête.
    final ordered = families.values.toList();
    final first = ordered.indexWhere((ids) => ids.contains('market_reputation'));
    if (first > 0) ordered.insert(0, ordered.removeAt(first));

    return [
      Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Semantics(
          header: true,
          child: Text(
            section.title,
            style: onCard(context).copyWith(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
      ),
      if (section.detail != null) Text(section.detail!, style: onCardSoft(context)),
      for (final ids in ordered)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _ResearchCard(ids: ids, section: section),
        ),
    ];
  }
}

final RegExp _level = RegExp(r' I+$');

class _Section {
  final ResearchCategory category;
  final String title;
  final String? detail;
  final IconData icon;
  final Color color;

  const _Section(this.category, this.title, this.icon, this.color, {this.detail});
}

const List<_Section> _sections = [
  _Section(ResearchCategory.MARKET, 'Marché', Icons.shopping_cart, PaperclipColors.cardMoney),
  _Section(ResearchCategory.PRODUCTION, 'Production', Icons.precision_manufacturing,
      PaperclipColors.cardAutomates),
  _Section(ResearchCategory.RESOURCES, 'Métal', Icons.inventory_2, PaperclipColors.cardStock),
  _Section(ResearchCategory.AGENTS, 'Débloquer et former les agents', Icons.smart_toy,
      PaperclipColors.cardTotal),
  _Section(ResearchCategory.META, 'Recherches permanentes', Icons.all_inclusive,
      PaperclipColors.cardTotal,
      detail: 'Gardées quand tu recommences une partie : c\'est là que servent ton quantum '
          'et tes points d\'innovation.'),
];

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

class QuantumCard extends StatelessWidget {
  const QuantumCard({super.key});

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

String _points(int n) => '$n ${n > 1 ? 'points' : 'point'} d\'innovation';

String _cost(ResearchNode node) => [
      if (node.moneyCost > 0) GameFormat.money(node.moneyCost.toDouble()),
      if (node.innovationPointsCost > 0) _points(node.innovationPointsCost),
      if (node.quantumCost > 0) '${node.quantumCost} quantum',
    ].join(' et ');

/// Une recherche, ou la prochaine d'une famille à plusieurs niveaux.
class _ResearchCard extends StatelessWidget {
  final List<String> ids;
  final _Section section;

  const _ResearchCard({required this.ids, required this.section});

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({String id, int done, bool open, bool buyable, String? note})>((g) {
      final nodes = [for (final id in ids) g.research.getNode(id)!];
      final done = nodes.where((n) => n.isResearched).length;
      final node = nodes.firstWhere((n) => !n.isResearched, orElse: () => nodes.last);
      return (
        id: node.id,
        done: done,
        open: node.isAvailable,
        buyable: g.research.canResearch(node.id),
        note: node.isResearched ? null : _note(g, node),
      );
    });
    final node = context.read<GameState>().research.getNode(view.id)!;
    final complete = view.done == ids.length;

    return GameCard(
      icon: complete ? Icons.check_circle : (view.open ? section.icon : Icons.lock_outline),
      title: node.name,
      trailing: complete ? 'Acquis' : (ids.length > 1 ? '${view.done} / ${ids.length}' : null),
      subtitle: node.description,
      note: view.note,
      color: complete || !view.open ? PaperclipColors.cardMetal : section.color,
      action: view.open
          ? BuyButton(
              icon: Icons.science,
              label: 'Rechercher · ${_cost(node)}',
              onPressed: view.buyable
                  ? () => context.read<GameState>().purchaseResearch(node.id)
                  : null,
            )
          : null,
    );
  }

  /// Ce qui manque pour l'acheter, ou le choix qu'elle impose.
  static String? _note(GameState g, ResearchNode node) {
    final rivals = [for (final id in node.exclusiveWith) g.research.getNode(id)!];
    for (final rival in rivals) {
      if (rival.isResearched) return 'Fermée : tu as choisi « ${rival.name} »';
    }

    if (!node.isUnlocked) {
      final any = g.research.acceptsAnyPrerequisite(node.id);
      final names = g.research
          .prerequisitesOf(node)
          .where((n) => !n.isResearched)
          .map((n) => '« ${n.name} »')
          .join(any ? ' ou ' : ' et ');
      return 'Après $names';
    }

    final missingMoney = node.moneyCost - g.playerManager.money;
    final missingPoints = node.innovationPointsCost - g.pointsInnovation;
    final missingQuantum = node.quantumCost - g.quantum;
    final missing = [
      // Au centime supérieur : jamais « Il manque 0,00 € ».
      if (missingMoney > 0) GameFormat.money((missingMoney * 100).ceil() / 100),
      if (missingPoints > 0) _points(missingPoints),
      if (missingQuantum > 0) '$missingQuantum quantum',
    ];
    final lines = [
      if (rivals.isNotEmpty) 'Choix définitif : ferme « ${rivals.map((r) => r.name).join(', ')} »',
      if (missing.isNotEmpty) 'Il manque ${missing.join(' et ')}',
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }
}
