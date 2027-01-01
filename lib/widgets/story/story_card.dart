import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/screens/conversation_screen.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';

/// Les derniers messages de la conversation, en haut des onglets : deux, ou un
/// seul sur petit écran. Un appui ouvre tout l'historique.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final thread = context.select<GameState, List<ChatMessage>>((g) => g.conversation);
    final small = MediaQuery.sizeOf(context).height < 700;
    final last = thread.skip(max(0, thread.length - (small ? 1 : 2)));
    final tone = GameTone.of(context);
    // Texte agrandi : le cadre laisse toujours de la place au reste de l'écran.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    // Deux lignes par bulle : un nouveau message ne déplace pas les boutons.
    final bubble = ChatBubble.heightOf(scaler, lines: 2, tight: small);
    final hint = TextStyle(fontSize: 12, height: 1.3, color: tone.textSoft);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: scaler),
        child: Semantics(
          liveRegion: true,
          button: true,
          child: Material(
            color: tone.storyCard,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => ConversationScreen.open(context),
              child: Padding(
                padding: small ? const EdgeInsets.all(6) : const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: small
                    ? ConstrainedBox(
                        constraints: BoxConstraints(minHeight: bubble),
                        child: Center(
                          heightFactor: 1,
                          child: Stack(
                            alignment: last.single.from == Speaker.ai
                                ? Alignment.centerLeft
                                : Alignment.centerRight,
                            children: [
                              // Sans place pour la phrase : l'icône dit qu'il y a une suite.
                              Icon(Icons.forum_outlined, size: 18, color: tone.textSoft),
                              ChatBubble(last.single, tight: true, short: true),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(ChatTexts.open, style: hint),
                          const SizedBox(height: 4),
                          ConstrainedBox(
                            constraints: BoxConstraints(minHeight: 2 * bubble + 6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 6,
                              children: [for (final m in last) ChatBubble(m, short: true)],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une bulle : l'IA à droite, en violet ; Camille à gauche, en clair.
class ChatBubble extends StatelessWidget {
  static const double _fontSize = 14;
  static const double _lineHeight = 1.3;

  final ChatMessage message;

  /// Petit écran : marges réduites.
  final bool tight;

  /// En haut des onglets, deux lignes au plus : un événement y perd son nom, et sa
  /// phrase si c'est une réponse automatique, jamais son effet.
  final bool short;

  const ChatBubble(this.message, {super.key, this.tight = false, this.short = false});

  static double heightOf(TextScaler scaler, {required int lines, required bool tight}) =>
      2 * (tight ? 3 : 5) + lines * scaler.scale(_fontSize) * _lineHeight;

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    final mine = message.from == Speaker.ai;
    final text = TextStyle(
        fontSize: _fontSize, height: _lineHeight, color: mine ? Colors.white : tone.text);
    final soft = TextStyle(
        fontSize: 12, height: 1.3, color: mine ? Colors.white : tone.textSoft);
    final effect = message.effect;
    final left = switch (message.until) {
      final until? => context.select<GameState, String>((g) => switch (g.eventLeft(until)) {
            final left? => EventTexts.left(GameFormat.countdown(left)),
            null => EventTexts.over,
          }),
      null => null,
    };
    final effectOnly = short && message.auto && effect != null;
    const round = Radius.circular(12);
    const corner = Radius.circular(3);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      heightFactor: 1,
      child: Container(
        margin: mine ? const EdgeInsets.only(left: 28) : const EdgeInsets.only(right: 28),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: tight ? 3 : 5),
        decoration: BoxDecoration(
          color: mine
              ? tone.chatAi
              : switch (message.good) {
                  null => tone.chatCamille,
                  true => tone.chatBonus,
                  false => tone.chatMalus,
                },
          borderRadius: BorderRadius.only(
            topLeft: round,
            topRight: round,
            bottomLeft: mine ? round : corner,
            bottomRight: mine ? corner : round,
          ),
        ),
        child: MergeSemantics(
          child: Semantics(
            label: mine ? ChatTexts.you : ChatTexts.human,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.auto)
                  Text(ChatTexts.auto, style: soft.copyWith(fontStyle: FontStyle.italic)),
                if (!short && message.title != null)
                  Text(message.title!, style: text.copyWith(fontWeight: FontWeight.bold)),
                if (!effectOnly) Text(message.text, style: text),
                if (effect != null)
                  Text(
                    [effect, ?left].join(' · '),
                    // En haut des onglets, chaque changement est lu à voix haute :
                    // le décompte n'y est pas.
                    semanticsLabel: short && left != null
                        ? '$effect · ${left == EventTexts.over ? left : EventTexts.running}'
                        : null,
                    style: effectOnly ? text : soft,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
