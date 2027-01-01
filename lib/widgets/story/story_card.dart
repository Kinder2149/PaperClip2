import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/theme/game_tone.dart';

/// Le message de l'IA, en haut des trois onglets.
class StoryCard extends StatelessWidget {
  static const double _fontSize = 15;
  static const double _lineHeight = 1.3;

  const StoryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final message = context.select<GameState, String>((g) => g.storyMessage);
    final tone = GameTone.of(context);
    // Texte agrandi : le cadre laisse toujours de la place au reste de l'écran.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          // Toujours deux lignes : un nouveau message ne déplace pas les boutons.
          constraints: BoxConstraints(
            minHeight: 16 + 2 * scaler.scale(_fontSize) * _lineHeight,
          ),
          decoration: BoxDecoration(
            color: tone.storyCard,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(Icons.memory, size: 22, color: tone.storyText),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  textScaler: scaler,
                  style: TextStyle(fontSize: _fontSize, height: _lineHeight, color: tone.storyText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
