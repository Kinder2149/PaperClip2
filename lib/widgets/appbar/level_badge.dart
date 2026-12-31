// lib/widgets/appbar/level_badge.dart

import 'package:flutter/material.dart';
import '../../models/progression_system.dart';
import '../../theme/game_tone.dart';
import '../../theme/paperclip_colors.dart';

/// Niveau entouré de son anneau de progression.
class LevelBadge extends StatelessWidget {
  final LevelSystem levelSystem;
  final VoidCallback? onTap;

  const LevelBadge({
    Key? key,
    required this.levelSystem,
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    return ListenableBuilder(
      listenable: levelSystem,
      builder: (context, _) => Tooltip(
        message: 'Progression et statistiques',
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: SizedBox.square(
            dimension: 44,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: levelSystem.experienceProgress.clamp(0.0, 1.0),
                  strokeWidth: 4,
                  backgroundColor: tone.ringTrack,
                  color: PaperclipColors.gameRing,
                ),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tone.badge,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${levelSystem.level}',
                        // Taille fixe : le chiffre doit rester dans son anneau.
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
