import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/research_node.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Recherches en euros, en trois menus. Celles qui demandent des points, du quantum
/// ou qui servent aux agents sont dans le Labo.
class ResearchPanel extends StatelessWidget {
  const ResearchPanel({super.key});

  static const _menus = [
    (ResearchCategory.MARKET, 'Marché', Icons.shopping_cart, PaperclipColors.cardMoney),
    (ResearchCategory.PRODUCTION, 'Production', Icons.precision_manufacturing,
        PaperclipColors.cardAutomates),
    (ResearchCategory.RESOURCES, 'Métal', Icons.inventory_2, PaperclipColors.cardStock),
  ];

  @override
  Widget build(BuildContext context) {
    final nodes = context.read<GameState>().research.allNodes;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: MoneyBadge()),
          FoldMenus(
            name: 'Améliorations',
            menus: [
              for (final (category, title, icon, color) in _menus)
                researchMenu(
                  title: title,
                  icon: icon,
                  color: color,
                  nodes: nodes.where((n) => n.category == category),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Menu de recherches : « Marketing I » et « Marketing II » partagent une carte.
FoldMenu researchMenu({
  required String title,
  required IconData icon,
  required Color color,
  required Iterable<ResearchNode> nodes,
  String? detail,
}) {
  final ids = [for (final node in nodes) node.id];
  final families = <String, List<String>>{};
  for (final node in nodes) {
    families.putIfAbsent(node.name.replaceFirst(_level, ''), () => []).add(node.id);
  }
  // La Réputation, la moins chère, passe en tête.
  final ordered = families.values.toList();
  final first = ordered.indexWhere((ids) => ids.contains('market_reputation'));
  if (first > 0) ordered.insert(0, ordered.removeAt(first));

  return FoldMenu(
    icon: icon,
    title: title,
    color: color,
    summary: (g) {
      final done = ids.where((id) => g.research.getNode(id)!.isResearched).length;
      final reachable = ids.where(g.research.canResearch).length;
      return [
        '$done ${done > 1 ? 'acquises' : 'acquise'} sur ${ids.length}',
        '$reachable à ta portée',
        ?detail,
      ].join(' · ');
    },
    children: [for (final ids in ordered) _ResearchCard(ids: ids, icon: icon, color: color)],
  );
}

final RegExp _level = RegExp(r' I+$');

/// Fond d'une carte à l'intérieur d'un menu, plus clair que le menu.
Color insideMenu(Color menu) => Color.lerp(menu, Colors.white, 0.5)!;

String _points(int n) => '$n ${n > 1 ? 'points' : 'point'} d\'innovation';

String researchCost(ResearchNode node) => [
      if (node.moneyCost > 0) GameFormat.money(node.moneyCost.toDouble()),
      if (node.innovationPointsCost > 0) _points(node.innovationPointsCost),
      if (node.quantumCost > 0) '${node.quantumCost} quantum',
    ].join(' et ');

/// Une recherche, ou la prochaine d'une famille à plusieurs niveaux.
class _ResearchCard extends StatelessWidget {
  final List<String> ids;
  final IconData icon;
  final Color color;

  const _ResearchCard({required this.ids, required this.icon, required this.color});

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
        note: node.isResearched ? null : researchNote(g, node),
      );
    });
    final node = context.read<GameState>().research.getNode(view.id)!;
    final complete = view.done == ids.length;

    return GameCard(
      icon: complete ? Icons.check_circle : (view.open ? icon : Icons.lock_outline),
      title: node.name,
      trailing: complete ? 'Acquis' : (ids.length > 1 ? '${view.done} / ${ids.length}' : null),
      subtitle: node.description,
      note: view.note,
      color: complete || !view.open ? PaperclipColors.cardMetal : insideMenu(color),
      action: view.open
          ? BuyButton(
              icon: Icons.science,
              label: 'Rechercher · ${researchCost(node)}',
              onPressed: view.buyable
                  ? () => context.read<GameState>().purchaseResearch(node.id)
                  : null,
            )
          : null,
    );
  }
}

/// Ce qui manque pour l'acheter, ou le choix qu'elle impose.
String? researchNote(GameState g, ResearchNode node) {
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
    // Un agent se débloque dans le Labo, pas à côté de cette recherche.
    final elsewhere = node.category == ResearchCategory.RESOURCES &&
        g.research.prerequisitesOf(node).any((n) => n.category == ResearchCategory.AGENTS);
    return 'Après $names${elsewhere ? ', dans le Labo' : ''}';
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
