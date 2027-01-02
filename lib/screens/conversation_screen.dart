import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/services/theme_service.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/widgets/story/story_card.dart';

/// Toute la conversation avec Camille, à lire seulement.
class ConversationScreen extends StatelessWidget {
  const ConversationScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ConversationScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final mood = context.select<GameState, int>((g) => g.storyMood);
    final thread = context.select<GameState, List<ChatMessage>>((g) => g.conversation);
    final tone = GameTone.forMood(mood);
    final soft = TextStyle(fontSize: 13, color: tone.textSoft);
    return Theme(
      data: ThemeService().getGameTheme(tone).copyWith(scaffoldBackgroundColor: tone.storyCard),
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          title: const Text(ChatTexts.human),
          actions: const [
            Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(child: Text(ChatTexts.humanRole, style: TextStyle(fontSize: 14))),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  // À l'envers : l'écran s'ouvre sur le dernier message.
                  child: ListView.builder(
                    reverse: true,
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: thread.length,
                    itemBuilder: (context, fromEnd) {
                      final i = thread.length - 1 - fromEnd;
                      final heading = _heading(thread[i], i == 0 ? null : thread[i - 1]);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (heading != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4, bottom: 8),
                                child: Text(heading, textAlign: TextAlign.center, style: soft),
                              ),
                            ChatBubble(thread[i]),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(ChatTexts.footer, textAlign: TextAlign.center, style: soft),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Repère au-dessus d'un message : nouvelle version, ou niveau qui a changé.
  static String? _heading(ChatMessage message, ChatMessage? before) {
    if (message.opensVersion) return ChatTexts.newVersion;
    final level = message.level;
    return level == null || level <= 1 || level == before?.level ? null : ChatTexts.level(level);
  }
}
