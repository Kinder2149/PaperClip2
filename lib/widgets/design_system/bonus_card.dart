import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/progression/active_bonuses.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Carte dépliable « bonus actifs » de la Production.
class ProductionBonusCard extends StatelessWidget {
  static const title = 'Bonus actifs';

  const ProductionBonusCard({super.key});

  @override
  Widget build(BuildContext context) {
    return FoldMenus(
      name: 'bonus-production',
      menus: [
        FoldMenu(
          icon: Icons.bolt,
          title: title,
          color: PaperclipColors.cardTotal,
          summary: (game) {
            final n = ActiveBonuses.count(ActiveBonuses.production(game));
            return '${_plural(n)}${_event(game, ActiveBonuses.production(game))}';
          },
          children: const [_Rows(ActiveBonuses.production)],
        ),
      ],
    );
  }
}

/// La même pour les ventes. La demande y est toujours écrite : « Vendus » peut
/// être retenu par la fabrication et cacher un bonus ou un malus.
class SalesBonusCard extends StatelessWidget {
  static const title = 'Bonus actifs sur tes ventes';

  const SalesBonusCard({super.key});

  @override
  Widget build(BuildContext context) {
    return FoldMenus(
      name: 'bonus-ventes',
      menus: [
        FoldMenu(
          icon: Icons.bolt,
          title: title,
          color: PaperclipColors.cardTotal,
          summary: (game) {
            final rows = ActiveBonuses.sales(game);
            final demand = rows.firstWhere((r) => r.kind == BonusKind.total).value;
            return 'Demande : $demand · ${_plural(ActiveBonuses.count(rows))}'
                '${_event(game, rows)}';
          },
          children: const [_Rows(ActiveBonuses.sales)],
        ),
      ],
    );
  }
}

String _plural(int n) => n == 0 ? 'Aucun bonus' : '$n bonus';

/// L'événement en cours, visible sans ouvrir la carte.
String _event(GameState game, List<BonusRow> rows) {
  final left = game.eventLeft();
  if (left == null || !rows.any((r) => r.good != null)) return '';
  return '\n${game.event!.title} · ${GameFormat.countdown(left)}';
}

class _Rows extends StatelessWidget {
  final List<BonusRow> Function(GameState) rowsOf;

  const _Rows(this.rowsOf);

  @override
  Widget build(BuildContext context) {
    final rows = context.select<GameState, List<BonusRow>>(rowsOf);
    final tone = GameTone.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: tone.card(PaperclipColors.cardTotal),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final row in rows) _line(context, tone, row)],
      ),
    );
  }

  /// Une durée (« 2 min 40 ») ne se coupe pas en fin de ligne.
  static String _solid(String label) => label.replaceAllMapped(
      RegExp(r'(\d) (min|h|s)\b( (?=\d))?'),
      (m) => '${m[1]}\u00a0${m[2]}${m[3] == null ? '' : '\u00a0'}');

  Widget _line(BuildContext context, GameTone tone, BonusRow row) {
    var style = onCard(context).copyWith(fontSize: 14);
    final indented = row.kind == BonusKind.source || row.kind == BonusKind.detail;
    if (indented) style = onCardSoft(context);
    if (row.kind == BonusKind.heading || row.kind == BonusKind.total) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    if (row.good != null) {
      style = style.copyWith(
        fontWeight: FontWeight.bold,
        color: row.good! ? tone.goodText : tone.alertText,
      );
    }
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.only(
          top: row.kind == BonusKind.heading ? 8 : 3,
          left: indented ? 14 : 0,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                row.kind == BonusKind.total ? '= ${row.label}' : _solid(row.label),
                style: style,
              ),
            ),
            if (row.value.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(row.value, style: style),
            ],
          ],
        ),
      ),
    );
  }
}
