import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';

/// Briques communes aux trois onglets du jeu (maquette 2026-12-31).

const TextStyle onPastel = TextStyle(color: PaperclipColors.gameText);
const TextStyle onPastelSoft = TextStyle(fontSize: 13, color: PaperclipColors.gameTextSoft);

/// Argent du joueur.
class MoneyBadge extends StatelessWidget {
  const MoneyBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final money = context.select<GameState, String>(
      (g) => GameFormat.money(g.playerManager.money),
    );
    return Semantics(
      label: 'Argent',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
        decoration: BoxDecoration(
          color: PaperclipColors.cardMoney,
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            money,
            style: onPastel.copyWith(fontSize: 24, fontWeight: FontWeight.bold),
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

  const ValueCard({super.key, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, textAlign: TextAlign.center, style: onPastel.copyWith(fontSize: 14)),
            const SizedBox(height: 4),
            // Les grands nombres rétrécissent au lieu de passer à la ligne.
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: onPastel.copyWith(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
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

  const BuyButton({super.key, required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: PaperclipColors.actionBuy,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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

  const GameCard({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    required this.subtitle,
    required this.color,
    this.note,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                Icon(icon, color: PaperclipColors.gameText),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: onPastel.copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(subtitle, style: onPastelSoft),
                      if (note != null)
                        Text(note!, style: onPastelSoft.copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Text(trailing!, style: onPastelSoft),
                ],
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            action!,
          ],
        ],
      ),
    );
  }
}
