import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/models/progression_system.dart';
import 'package:paperclip2/models/story.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/theme_service.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/story/story_card.dart';

/// Plein écran à chaque niveau, ou un seul pour plusieurs niveaux d'un coup :
/// ce qui s'ouvre, la prime, les augmentations et le message à Camille.
///
/// Tout est déjà versé et envoyé quand il s'ouvre : il ne fait que le montrer.
class LevelUpScreen extends StatefulWidget {
  /// Temps pendant lequel l'écran ne se ferme pas : le joueur tapait peut-être
  /// sur « Produire », qui est au même endroit.
  static const Duration lock = Duration(seconds: 1);

  const LevelUpScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const LevelUpScreen()),
      );

  @override
  State<LevelUpScreen> createState() => _LevelUpScreenState();
}

class _LevelUpScreenState extends State<LevelUpScreen> {
  late final GameState _game = context.read<GameState>();

  /// Un niveau gagné pendant la lecture aura son propre écran ensuite.
  late final LevelUps? _ups = _game.levelUps;
  late final Duration _boost = _game.levelSystem.xpBoostLeft;
  late final List<UnlockableFeature> _features = [
    for (final feature in _ups?.features ?? const <UnlockableFeature>[])
      if (feature != UnlockableFeature.LAB || !_game.hadLabBefore(_ups)) feature,
  ];
  bool _ready = false;
  late final Timer _timer = Timer(LevelUpScreen.lock, () => setState(() => _ready = true));

  @override
  void initState() {
    super.initState();
    _timer;
    _features;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ups = _ups;
    final tone = GameTone.forMood(context.select<GameState, int>((g) => g.storyMood));
    final theme = ThemeService().getGameTheme(tone);
    final compact = MediaQuery.sizeOf(context).height < 700;
    return PopScope(
      canPop: _ready,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && ups != null) _game.markLevelUpsSeen(ups);
      },
      child: Theme(
        data: theme,
        child: Scaffold(
          backgroundColor: tone.bar,
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ScrollHint(
                    background: tone.bar,
                    arrow: Colors.white,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(22, compact ? 10 : 24, 22, 8),
                      child: ups == null
                          ? const SizedBox.shrink()
                          : _Content(ups, features: _features, boost: _boost, compact: compact),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(22, 8, 22, compact ? 12 : 24),
                  child: FilledButton(
                    onPressed: _ready ? () => Navigator.of(context).pop() : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: tone.badge,
                      disabledBackgroundColor: Colors.white38,
                      disabledForegroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      textStyle: theme.textTheme.labelLarge
                          ?.copyWith(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    child: const Text(LevelScreenTexts.close),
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

class _Content extends StatelessWidget {
  final LevelUps ups;
  final List<UnlockableFeature> features;
  final Duration boost;
  final bool compact;

  const _Content(
    this.ups, {
    required this.features,
    required this.boost,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    final text = TextStyle(color: tone.text);
    final soft = TextStyle(fontSize: 13, color: tone.textSoft);
    final news = features.map(_news).nonNulls.toList();
    final one = ups.count == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: compact ? 8 : 14,
      children: [
        MergeSemantics(
          child: Column(
            children: [
              Text(
                one ? LevelScreenTexts.one : LevelScreenTexts.many,
                style: const TextStyle(fontSize: 18, color: Colors.white),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  LevelScreenTexts.range(ups.from, ups.to),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: compact ? 48 : 68,
                    height: 1.15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (news.isNotEmpty)
          _Card(
            color: tone.card(Colors.white),
            compact: compact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Text(LevelScreenTexts.news, style: soft),
                for (final (:icon, :title, :detail) in news)
                  MergeSemantics(
                    child: Row(
                      children: [
                        Icon(icon, color: tone.text),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: text.copyWith(fontSize: 16, fontWeight: FontWeight.bold)),
                              Text(detail, style: text.copyWith(fontSize: 14)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        _Card(
          color: tone.card(PaperclipColors.cardMoney),
          compact: compact,
          child: MergeSemantics(
            child: Column(
              children: [
                Text(one ? LevelScreenTexts.primeOne : LevelScreenTexts.primeMany, style: text),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '+ ${GameFormat.money(ups.prime, decimals: 0)}',
                    style: text.copyWith(
                        fontSize: compact ? 22 : 28, height: 1.2, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Card(
          color: Colors.white.withValues(alpha: 0.16),
          compact: compact,
          child: Column(
            spacing: compact ? 4 : 10,
            children: [
              _Gain(Icons.precision_manufacturing, LevelScreenTexts.production,
                  '+${ups.productionGain} %'),
              _Gain(Icons.trending_up, LevelScreenTexts.demand,
                  '+${GameFormat.intWithSeparators(ups.demandGain)} %'),
              _Gain(Icons.inventory_2, LevelScreenTexts.storage, '+${ups.storageGain} %'),
              if (ups.innovation > 0)
                _Gain(Icons.lightbulb, LevelScreenTexts.innovation, '+${ups.innovation}'),
              if (ups.quantum > 0) _Gain(Icons.bolt, LevelScreenTexts.quantum, '+${ups.quantum}'),
              if (boost > Duration.zero)
                _Gain(Icons.star, LevelScreenTexts.boost(GameFormat.duration(boost)), '×2'),
            ],
          ),
        ),
        _Card(
          color: tone.storyCard,
          compact: compact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(LevelScreenTexts.sent, style: soft),
              for (final level in ups.messages)
                ChatBubble(ChatMessage(Speaker.ai, LevelTexts.message(level), level: level)),
            ],
          ),
        ),
      ],
    );
  }

  static ({IconData icon, String title, String detail})? _news(UnlockableFeature feature) =>
      switch (feature) {
        UnlockableFeature.METAL_PURCHASE => (
            icon: Icons.shopping_cart,
            title: 'L\'achat de métal est ouvert',
            detail: 'Dans Production, avant d\'en manquer',
          ),
        UnlockableFeature.AUTOCLIPPERS => (
            icon: Icons.precision_manufacturing,
            title: 'Les automates sont arrivés',
            detail: 'Ils fabriquent des trombones sans toi',
          ),
        UnlockableFeature.MARKET_SCREEN => (
            icon: Icons.shopping_cart,
            title: 'Le Marché est ouvert',
            detail: 'Ton prix de vente et tes ventes',
          ),
        UnlockableFeature.UPGRADES => (
            icon: Icons.upgrade,
            title: 'Les Améliorations sont ouvertes',
            detail: 'Des recherches pour vendre et fabriquer plus',
          ),
        UnlockableFeature.LAB => (
            icon: Icons.science,
            title: 'Le Labo est ouvert',
            detail: 'Points d\'innovation, quantum et agents',
          ),
        // Acquis dès le premier trombone.
        UnlockableFeature.MANUAL_PRODUCTION || UnlockableFeature.MARKET_SALES => null,
      };
}

class _Card extends StatelessWidget {
  final Color color;
  final bool compact;
  final Widget child;

  const _Card({required this.color, required this.compact, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 8 : 12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: child,
      );
}

/// Une augmentation : son nom et sa valeur.
class _Gain extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _Gain(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        children: [
          Icon(icon, size: 22, color: Colors.white),
          const SizedBox(width: 14),
          Expanded(
            child: OneLine(
              Text(label, style: const TextStyle(fontSize: 15, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
