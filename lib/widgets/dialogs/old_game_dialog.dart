import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/old_game_credit.dart';
import 'package:paperclip2/services/format/game_format.dart';

/// Annonce la mise à jour aux joueurs d'avant la refonte, avec leur bonus.
class OldGameDialog extends StatelessWidget {
  final OldGameCredit credit;

  const OldGameDialog({super.key, required this.credit});

  /// Le bonus est déjà dans la partie : fermer dit seulement que c'est lu.
  /// Seul un geste du joueur compte : le bouton ou le retour d'Android. Faux si
  /// le message a disparu autrement.
  static Future<bool> open(BuildContext context) async {
    final state = context.read<GameState>();
    final credit = state.oldGameToAnnounce;
    if (credit == null) return true;
    final read = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope<bool>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.of(context).pop(true);
        },
        child: OldGameDialog(credit: credit),
      ),
    );
    if (read == true) state.markOldGameAnnounced();
    return read == true;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(
        OldGameTexts.title,
        style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(credit.restarted ? OldGameTexts.restarted : OldGameTexts.found),
            const SizedBox(height: 20),
            Text(OldGameTexts.bonus, style: text.titleSmall),
            const SizedBox(height: 4),
            Text(
              _amount(credit.bonusQuantum, credit.bonusPoints, sign: '+'),
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            if (credit.keptQuantum > 0 || credit.keptPoints > 0 || credit.researches.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(OldGameTexts.kept, style: text.titleSmall),
              const SizedBox(height: 4),
              Text([
                if (credit.keptQuantum > 0 || credit.keptPoints > 0)
                  _amount(credit.keptQuantum, credit.keptPoints),
                if (credit.researches.isNotEmpty) OldGameTexts.researches,
              ].join('\n')),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text(OldGameTexts.close),
        ),
      ],
    );
  }

  static String _amount(int quantum, int points, {String sign = ''}) => [
        if (quantum > 0) '$sign${GameFormat.intWithSeparators(quantum)} quantum',
        if (points > 0) '$sign${GameFormat.intWithSeparators(points)} points d\'innovation',
      ].join('\n');
}
