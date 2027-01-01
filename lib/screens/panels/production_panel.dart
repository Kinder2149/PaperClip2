import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';
import 'package:paperclip2/widgets/resources/resource_widgets.dart';

/// Écran Production : argent, stocks, achats, et « Produire » toujours en bas.
///
/// Chaque bloc s'abonne à ses seules valeurs, pour ne pas tout redessiner à
/// chaque tour de jeu.
class ProductionPanel extends StatelessWidget {
  const ProductionPanel({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Partie terminée : la jauge de la Terre remplace l'argent, comme sur la maquette.
    final over = context.select<GameState, bool>((g) => g.isStoryOver);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = isCompact(constraints);
        final gap = compact ? 6.0 : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16, gap, 16, gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (over)
                      const ResourceStatusWidget()
                    else
                      Center(child: MoneyBadge(compact: compact)),
                    SizedBox(height: gap),
                    CardRow(_TotalCard(compact), _StockCard(compact)),
                    SizedBox(height: gap),
                    CardRow(_MetalCard(compact), _PriceCard(compact)),
                    _MetalPurchase(gap),
                    _Autoclippers(gap, compact),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, gap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hors de la liste : toujours visible en entier.
                  if (over) ...[const _ReopenEnding(), SizedBox(height: gap)],
                  const _ProduceButton(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TotalCard extends StatelessWidget {
  final bool compact;

  const _TotalCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final total = context.select<GameState, int>((g) => g.statistics.totalPaperclipsProduced);
    return ValueCard(
      label: 'Total trombones',
      value: GameFormat.intWithSeparators(total),
      color: PaperclipColors.cardTotal,
      compact: compact,
    );
  }
}

class _StockCard extends StatelessWidget {
  final bool compact;

  const _StockCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final stock = context.select<GameState, int>((g) => g.playerManager.paperclips.floor());
    return ValueCard(
      label: 'En stock',
      value: GameFormat.intWithSeparators(stock),
      color: PaperclipColors.cardStock,
      compact: compact,
    );
  }
}

class _MetalCard extends StatelessWidget {
  final bool compact;

  const _MetalCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final value = context.select<GameState, String>(
      (g) => '${GameFormat.upToOneDecimal(g.playerManager.metal)} / '
          '${GameFormat.upToOneDecimal(g.playerManager.maxMetalStorage)}',
    );
    return ValueCard(
      label: 'Métal',
      value: value,
      color: PaperclipColors.cardMetal,
      compact: compact,
    );
  }
}

class _PriceCard extends StatelessWidget {
  final bool compact;

  const _PriceCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final price = context.select<GameState, String>(
      (g) => GameFormat.money(g.playerManager.sellPrice),
    );
    return ValueCard(
      label: 'Prix de vente',
      value: price,
      color: PaperclipColors.cardMoney,
      compact: compact,
    );
  }
}

/// Achat de métal ; à la place, une explication quand la Terre n'en a plus.
class _MetalPurchase extends StatelessWidget {
  final double gap;

  const _MetalPurchase(this.gap);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({bool visible, bool depleted, bool over, bool enabled, String lot, String price})>(
      (g) => (
        visible: g.isMetalPurchaseVisible,
        depleted: g.marketManager.isMetalDepleted,
        over: g.isStoryOver,
        enabled: g.canBuyMetal(),
        lot: GameFormat.upToOneDecimal(g.metalLot),
        price: GameFormat.money(g.metalLotPrice),
      ),
    );
    if (context.select<GameState, bool>((g) => g.needsRescueMetal)) {
      return Padding(
        padding: EdgeInsets.only(top: gap),
        child: BuyButton(
          icon: Icons.recycling,
          label: RescueTexts.button(GameFormat.upToOneDecimal(GameConstants.RESCUE_METAL)),
          onPressed: () => context.read<GameState>().takeRescueMetal(),
        ),
      );
    }
    if (view.over || (!view.visible && !view.depleted)) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: view.depleted
          ? ConstrainedBox(
              // Même place que le bouton : rien ne bouge en dessous.
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Text(
                  'Il n\'y a plus de métal sur Terre. Tu peux encore utiliser ton stock.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: GameTone.of(context).alertText,
                  ),
                ),
              ),
            )
          : BuyButton(
              icon: Icons.shopping_cart,
              label: 'Acheter ${view.lot} métal · ${view.price}',
              onPressed: view.enabled ? () => context.read<GameState>().purchaseMetal() : null,
            ),
    );
  }
}

class _Autoclippers extends StatelessWidget {
  final double gap;
  final bool compact;

  const _Autoclippers(this.gap, this.compact);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({bool visible, bool over, int count, double rate, bool stopped, bool enabled, String cost})>(
      (g) => (
        visible: g.areAutoclippersVisible,
        over: g.isStoryOver,
        count: g.playerManager.autoClipperCount,
        rate: g.productionManager.currentProductionRatePerSecond,
        stopped: !g.productionManager.canProducePaperclip,
        enabled: g.productionManager.canBuyAutoclipper(),
        cost: GameFormat.money(g.effectiveAutoclipperCost),
      ),
    );
    if (!view.visible) return const SizedBox.shrink();

    final rate = '${GameFormat.upToOneDecimal(view.rate)} '
        '${view.rate >= 2 ? 'trombones' : 'trombone'} par seconde';

    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: GameCard(
        icon: Icons.precision_manufacturing,
        title: 'Automates : ${view.count}',
        subtitle: view.stopped && view.count > 0 ? 'À l\'arrêt' : rate,
        color: PaperclipColors.cardAutomates,
        compact: compact,
        action: BuyButton(
          icon: Icons.add_shopping_cart,
          label: view.over ? 'Automates à l\'arrêt' : 'Acheter un automate · ${view.cost}',
          onPressed: view.enabled && !view.over
              ? () => context.read<GameState>().buyAutoclipper()
              : null,
        ),
      ),
    );
  }
}

class _ReopenEnding extends StatelessWidget {
  const _ReopenEnding();

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    return OutlinedButton(
      onPressed: () => EndingScreen.open(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: tone.storyText,
        side: BorderSide(color: tone.storyText),
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      child: const Text(EndingTexts.reopen, textAlign: TextAlign.center),
    );
  }
}

class _ProduceButton extends StatelessWidget {
  const _ProduceButton();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({bool enabled, bool depleted, double metal})>(
      (g) => (
        enabled: g.productionManager.canProducePaperclip,
        depleted: g.marketManager.isMetalDepleted,
        metal: g.productionManager.metalPerPaperclip,
      ),
    );
    final detail = view.enabled
        ? '${GameFormat.number(view.metal, decimals: 2)} métal'
        : (view.depleted ? 'Plus de métal' : 'Pas assez de métal');

    final tone = GameTone.of(context);
    return FilledButton(
      onPressed: view.enabled ? () => context.read<GameState>().producePaperclip() : null,
      style: FilledButton.styleFrom(
        backgroundColor: tone.action(PaperclipColors.actionProduce),
        foregroundColor: Colors.white,
        disabledBackgroundColor: tone.disabledFill,
        disabledForegroundColor: tone.disabledText,
        minimumSize: const Size.fromHeight(64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_circle_outline, size: 24),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Produire', style: TextStyle(fontSize: 19)),
                Text(detail, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
