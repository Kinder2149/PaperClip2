import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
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
          _SellPrice(),
          SizedBox(height: 12),
          CardRow(_Sales(), _Earnings()),
          SizedBox(height: 4),
          _AutoSell(),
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

class _Sales extends StatelessWidget {
  const _Sales();

  @override
  Widget build(BuildContext context) {
    final sales = context.select<GameState, String>(
      (g) => GameFormat.upToOneDecimal(g.marketManager.lastTickSalesPerSecond),
    );
    return ValueCard(label: 'Ventes', value: '$sales / s', color: PaperclipColors.cardStock);
  }
}

class _Earnings extends StatelessWidget {
  const _Earnings();

  @override
  Widget build(BuildContext context) {
    final earnings = context.select<GameState, String>(
      (g) => GameFormat.money(g.marketManager.lastTickRevenuePerSecond),
    );
    return ValueCard(label: 'Gains', value: '$earnings / s', color: PaperclipColors.cardMoney);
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
