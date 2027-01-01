// lib/widgets/resources/resource_widgets.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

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
                  child: OneLine(Text('Métal restant sur Terre', style: bold.copyWith(fontSize: 15))),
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

