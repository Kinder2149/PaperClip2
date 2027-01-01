import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';

/// Briques communes aux trois onglets du jeu (maquette 2026-12-31).

TextStyle onCard(BuildContext context) => TextStyle(color: GameTone.of(context).text);
TextStyle onCardSoft(BuildContext context) =>
    TextStyle(fontSize: 13, color: GameTone.of(context).textSoft);

/// Petit écran : la hauteur manque, les cartes se resserrent.
bool isCompact(BoxConstraints constraints) => constraints.maxHeight < 560;

/// Argent du joueur.
class MoneyBadge extends StatelessWidget {
  final bool compact;

  const MoneyBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final money = context.select<GameState, String>(
      (g) => GameFormat.money(g.playerManager.money),
    );
    return Semantics(
      label: 'Argent',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 26, vertical: compact ? 2 : 8),
        decoration: BoxDecoration(
          color: GameTone.of(context).card(PaperclipColors.cardMoney),
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            money,
            style: onCard(context).copyWith(fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}

/// Deux cartes côte à côte, de même hauteur.
class CardRow extends StatelessWidget {
  final Widget left;
  final Widget right;

  const CardRow(this.left, this.right, {super.key});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      ),
    );
  }
}

/// Un libellé et sa valeur.
class ValueCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;
  /// Petite ligne sous la valeur : un taux, un total.
  final String? detail;

  const ValueCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.detail,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 2 : 12),
        decoration: BoxDecoration(
          color: GameTone.of(context).card(color),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Petit écran : le libellé rétrécit aussi, pour garder les achats à portée.
            if (compact)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: onCard(context).copyWith(fontSize: 14)),
              )
            else
              Text(label, textAlign: TextAlign.center, style: onCard(context).copyWith(fontSize: 14)),
            SizedBox(height: compact ? 0 : 4),
            // Les grands nombres rétrécissent au lieu de passer à la ligne.
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: onCard(context).copyWith(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            if (detail != null)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(detail!, maxLines: 1, style: onCardSoft(context)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bouton d'achat vert, sans contour.
class BuyButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool compact;

  const BuyButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: tone.action(PaperclipColors.actionBuy),
        foregroundColor: Colors.white,
        disabledBackgroundColor: tone.disabledFill,
        disabledForegroundColor: tone.disabledText,
        minimumSize: Size.fromHeight(compact ? 40 : 48),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 4 : 10),
        tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 10),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// Carte pastel : une icône, un titre, une explication et, au besoin, une action.
class GameCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final String subtitle;
  final Color color;
  final String? note;
  final Widget? action;
  final bool compact;

  const GameCard({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    required this.subtitle,
    required this.color,
    this.note,
    this.action,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: compact ? const EdgeInsets.fromLTRB(12, 4, 12, 4) : const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GameTone.of(context).card(color),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                Icon(icon, color: GameTone.of(context).text),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: onCard(context).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(subtitle, style: onCardSoft(context)),
                      if (note != null)
                        Text(note!, style: onCardSoft(context).copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Text(trailing!, style: onCardSoft(context)),
                ],
              ],
            ),
          ),
          if (action != null) ...[
            SizedBox(height: compact ? 2 : 10),
            action!,
          ],
        ],
      ),
    );
  }
}
