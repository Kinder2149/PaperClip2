import 'package:flutter/material.dart';

/// Dernière confirmation avant la nouvelle version : ce qui reste, ce qui repart à zéro.
/// Rend vrai si le joueur confirme.
class ResetProgressionDialog extends StatelessWidget {
  const ResetProgressionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Lancer la nouvelle version ?'),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tu gardes', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Quantum, points d\'innovation, recherches permanentes, '
                'agents débloqués et leurs places, bonus des versions.'),
            SizedBox(height: 16),
            Text('Tu repars de zéro', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Niveau, argent, trombones, automates, autres recherches '
                'et agents au travail.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Lancer'),
        ),
      ],
    );
  }
}
