import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

/// Écran Production : argent, stocks, achats, et « Produire » toujours en bas.
///
/// Chaque bloc s'abonne à ses seules valeurs, pour ne pas tout redessiner à
/// chaque tour de jeu.
class ProductionPanel extends StatelessWidget {
  const ProductionPanel({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: MoneyBadge()),
                SizedBox(height: 12),
                CardRow(_TotalCard(), _StockCard()),
                SizedBox(height: 12),
                CardRow(_MetalCard(), _PriceCard()),
                _MetalPurchase(),
                _DepletionNotice(),
                _Autoclippers(),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: _ProduceButton(),
        ),
      ],
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard();

  @override
  Widget build(BuildContext context) {
    final total = context.select<GameState, int>((g) => g.statistics.totalPaperclipsProduced);
    return ValueCard(
      label: 'Total trombones',
      value: GameFormat.intWithSeparators(total),
      color: PaperclipColors.cardTotal,
    );
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard();

  @override
  Widget build(BuildContext context) {
    final stock = context.select<GameState, int>((g) => g.playerManager.paperclips.floor());
    return ValueCard(
      label: 'En stock',
      value: GameFormat.intWithSeparators(stock),
      color: PaperclipColors.cardStock,
    );
  }
}

class _MetalCard extends StatelessWidget {
  const _MetalCard();

  @override
  Widget build(BuildContext context) {
    final value = context.select<GameState, String>(
      (g) => '${GameFormat.upToOneDecimal(g.playerManager.metal)} / '
          '${GameFormat.upToOneDecimal(g.playerManager.maxMetalStorage)}',
    );
    return ValueCard(label: 'Métal', value: value, color: PaperclipColors.cardMetal);
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard();

  @override
  Widget build(BuildContext context) {
    final price = context.select<GameState, String>(
      (g) => GameFormat.money(g.playerManager.sellPrice),
    );
    return ValueCard(label: 'Prix de vente', value: price, color: PaperclipColors.cardMoney);
  }
}

class _MetalPurchase extends StatelessWidget {
  const _MetalPurchase();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({bool visible, bool enabled, String price})>(
      (g) => (
        visible: g.isMetalPurchaseVisible,
        enabled: g.canBuyMetal(),
        price: GameFormat.money(GameConstants.METAL_PACK_AMOUNT * g.effectiveMetalUnitPrice),
      ),
    );
    if (!view.visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: BuyButton(
        icon: Icons.shopping_cart,
        label: 'Acheter ${GameConstants.METAL_PACK_AMOUNT.toStringAsFixed(0)} métal · ${view.price}',
        onPressed: view.enabled ? () => context.read<GameState>().purchaseMetal() : null,
      ),
    );
  }
}

class _DepletionNotice extends StatelessWidget {
  const _DepletionNotice();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({bool depleted, bool canProduce})>(
      (g) => (
        depleted: g.marketManager.isMetalDepleted,
        canProduce: g.productionManager.canProducePaperclip,
      ),
    );
    if (!view.depleted) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        view.canProduce
            ? 'Il n\'y a plus de métal sur Terre. Vous pouvez encore utiliser votre stock.'
            : 'Il n\'y a plus de métal sur Terre et votre stock est vide : la production s\'arrête ici.',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: PaperclipColors.alertText,
        ),
      ),
    );
  }
}

class _Autoclippers extends StatelessWidget {
  const _Autoclippers();

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({bool visible, int count, double rate, bool stopped, bool enabled, String cost})>(
      (g) => (
        visible: g.areAutoclippersVisible,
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
      padding: const EdgeInsets.only(top: 12),
      child: GameCard(
        icon: Icons.precision_manufacturing,
        title: 'Automates : ${view.count}',
        subtitle: view.stopped && view.count > 0 ? 'À l\'arrêt' : rate,
        color: PaperclipColors.cardAutomates,
        action: BuyButton(
          icon: Icons.add_shopping_cart,
          label: 'Acheter un automate · ${view.cost}',
          onPressed: view.enabled ? () => context.read<GameState>().buyAutoclipper() : null,
        ),
      ),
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

    return FilledButton(
      onPressed: view.enabled ? () => context.read<GameState>().producePaperclip() : null,
      style: FilledButton.styleFrom(
        backgroundColor: PaperclipColors.actionProduce,
        foregroundColor: Colors.white,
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
