import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/bonus_card.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/resources/resource_widgets.dart';

/// Écran Marché : métal restant sur Terre, prix de vente, ventes et gains.
class MarketPanel extends StatelessWidget {
  const MarketPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResourceStatusWidget(),
          SizedBox(height: 12),
          _Flows(),
          SizedBox(height: 12),
          _Advice(),
          SizedBox(height: 12),
          _SellPrice(),
          SizedBox(height: 4),
          _AutoSell(),
          SalesBonusCard(),
        ],
      ),
    );
  }
}

class _SellPrice extends StatelessWidget {
  const _SellPrice();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({double price, String competitor, String? cashed})>(
      (g) {
        final price = g.playerManager.sellPrice;
        final cashed = GameFormat.money(g.marketManager.effectiveSellPrice(price));
        return (
          price: price,
          competitor: GameFormat.money(g.marketManager.competitorPrice),
          cashed: cashed == GameFormat.money(price) ? null : cashed,
        );
      },
    );
    final price = GameFormat.money(view.price);
    final tone = GameTone.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.card(PaperclipColors.cardMoney),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Ton prix de vente', style: onCard(context).copyWith(fontSize: 14)),
          const SizedBox(height: 4),
          Text(price, style: onCard(context).copyWith(fontSize: 26, fontWeight: FontWeight.bold)),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              trackShape: const _EvenTrack(),
              activeTrackColor: tone.sliderTrack,
              inactiveTrackColor: tone.sliderTrack,
              thumbColor: tone.action(PaperclipColors.actionBuy),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 0),
              tickMarkShape: SliderTickMarkShape.noTickMark,
              padding: EdgeInsets.zero,
            ),
            child: SizedBox(
              height: 48,
              child: Slider(
                value: view.price.clamp(GameConstants.MIN_PRICE, GameConstants.MAX_PRICE),
                min: GameConstants.MIN_PRICE,
                max: GameConstants.MAX_PRICE,
                divisions: 49, // paliers de 0,01 €
                semanticFormatterCallback: GameFormat.money,
                onChanged: (value) => context
                    .read<GameState>()
                    .setSellPrice(double.parse(value.toStringAsFixed(2))),
              ),
            ),
          ),
          Text('Concurrent : ${view.competitor}', style: onCard(context).copyWith(fontSize: 14)),
          if (view.cashed != null)
            Text(
              'Encaissé par trombone, qualité comprise : ${view.cashed}',
              style: onCardSoft(context),
            ),
        ],
      ),
    );
  }
}

/// Piste de même épaisseur des deux côtés du bouton.
class _EvenTrack extends RoundedRectSliderTrackShape {
  const _EvenTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: 0,
    );
  }
}

/// Fabriqués, vendus, stock et gains, par seconde.
class _Flows extends StatelessWidget {
  const _Flows();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({String made, String sold, String stock, String change, String earned})>(
      (g) {
        final rates = g.rates;
        final change = (rates.stockChange * 10).round() / 10;
        return (
          made: GameFormat.upToOneDecimal(rates.made),
          sold: GameFormat.upToOneDecimal(rates.sold),
          stock: GameFormat.intWithSeparators(g.playerManager.paperclips.floor()),
          change: change == 0
              ? 'stable'
              : '${change > 0 ? '+' : '−'}${GameFormat.upToOneDecimal(change.abs())} / s',
          earned: GameFormat.money(rates.earned),
        );
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardRow(
          ValueCard(
            label: 'Fabriqués',
            value: '${view.made} / s',
            color: PaperclipColors.cardAutomates,
          ),
          ValueCard(label: 'Vendus', value: '${view.sold} / s', color: PaperclipColors.cardStock),
        ),
        const SizedBox(height: 12),
        CardRow(
          ValueCard(
            label: 'En stock',
            value: view.stock,
            detail: view.change,
            color: PaperclipColors.cardMetal,
          ),
          ValueCard(label: 'Gains', value: '${view.earned} / s', color: PaperclipColors.cardMoney),
        ),
      ],
    );
  }
}

/// Une phrase pour savoir quoi faire.
class _Advice extends StatelessWidget {
  const _Advice();

  @override
  Widget build(BuildContext context) {
    final advice = context.select<GameState, String>(_text);
    final tone = GameTone.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.card(PaperclipColors.cardTotal),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: tone.text),
            const SizedBox(width: 14),
            Expanded(child: Text(advice, style: onCard(context).copyWith(fontSize: 14))),
          ],
        ),
      ),
    );
  }

  static String _text(GameState g) {
    if (!g.autoSellEnabled) return 'La vente automatique est coupée : rien ne se vend.';
    final rates = g.rates;
    final price = g.playerManager.sellPrice;
    if (rates.made == 0) {
      if (g.playerManager.paperclips >= 1) return 'Tu vends ton stock.';
      return g.playerManager.autoClipperCount > 0
          ? 'Tes automates sont à l\'arrêt : il te faut du métal.'
          : 'Fabrique des trombones pour avoir de quoi vendre.';
    }
    if (rates.demand < rates.made * 0.95) {
      return price > GameConstants.MIN_PRICE
          ? 'Tu fabriques plus que tu ne vends. Baisse ton prix pour tout vendre.'
          : 'Tu fabriques plus que le monde n\'en achète.';
    }
    if (rates.demand > rates.made * 1.25 && price < GameConstants.MAX_PRICE) {
      return 'On t\'en demande plus que tu n\'en fabriques. Tu peux monter ton prix.';
    }
    return 'Tu vends à peu près tout ce que tu fabriques.';
  }
}

class _AutoSell extends StatelessWidget {
  const _AutoSell();

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<GameState, bool>((g) => g.autoSellEnabled);
    return SwitchListTile(
      value: enabled,
      onChanged: (value) => context.read<GameState>().setAutoSellEnabled(value),
      activeTrackColor: GameTone.of(context).action(PaperclipColors.gameBar),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        'Vente automatique',
        style: onCard(context).copyWith(fontSize: 15, fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        enabled ? 'Vend selon la demande' : 'Coupée : rien ne se vend',
        style: onCardSoft(context),
      ),
    );
  }
}
