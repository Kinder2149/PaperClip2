import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/widgets/design_system/bonus_card.dart';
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
        final gap = compact ? 4.0 : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ScrollHint(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, gap, 16, gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (over) ...[
                        const ResourceStatusWidget(),
                        SizedBox(height: gap),
                        _StockCard(compact),
                      ] else
                        CardRow(_MoneyCard(compact), _StockCard(compact)),
                      SizedBox(height: gap),
                      _MetalCard(gap, compact),
                      _Autoclippers(gap, compact),
                      const ProductionBonusCard(),
                    ],
                  ),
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

class _MoneyCard extends StatelessWidget {
  final bool compact;

  const _MoneyCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({String money, String earned})>(
      (g) => (
        money: GameFormat.money(g.playerManager.money),
        earned: GameFormat.money(g.rates.earned),
      ),
    );
    return ValueCard(
      label: 'Argent',
      value: view.money,
      detail: '+${view.earned} / s',
      color: PaperclipColors.cardMoney,
      compact: compact,
    );
  }
}

class _StockCard extends StatelessWidget {
  final bool compact;

  const _StockCard(this.compact);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState, ({int stock, int total})>(
      (g) => (
        stock: g.playerManager.paperclips.floor(),
        total: g.statistics.totalPaperclipsProduced,
      ),
    );
    return ValueCard(
      label: 'Trombones en stock',
      value: GameFormat.intWithSeparators(view.stock),
      detail: 'Total ${GameFormat.intWithSeparators(view.total)}',
      color: PaperclipColors.cardStock,
      compact: compact,
    );
  }
}

/// Métal : stock, consommation, prix et sa raison, quantité au choix et achat.
class _MetalCard extends StatelessWidget {
  final double gap;
  final bool compact;

  const _MetalCard(this.gap, this.compact);

  @override
  Widget build(BuildContext context) {
    final view = context.select<GameState,
        ({String stock, String use, String? price, String? event, bool good, bool buying, bool rescue, bool depleted})>(
      (g) {
        final depleted = g.marketManager.isMetalDepleted;
        return (
          stock: '${GameFormat.upToOneDecimal(g.playerManager.metal)} / '
              '${GameFormat.upToOneDecimal(g.playerManager.maxMetalStorage)}',
          use: _use(g),
          price: depleted || g.isStoryOver ? null : _price(g),
          event: _priceEvent(g),
          good: g.event?.good ?? false,
          buying: !depleted && !g.isStoryOver && g.isMetalPurchaseVisible,
          rescue: g.needsRescueMetal,
          depleted: depleted && !g.isStoryOver,
        );
      },
    );
    final tone = GameTone.of(context);
    final stock = Text(
      'Métal : ${view.stock}',
      style: onCard(context).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
    );
    final use = Text(view.use, style: onCardSoft(context));
    // Petit écran : chaque ligne tient en largeur, l'achat reste au-dessus de « Produire ».
    Widget line(Widget text) => compact ? OneLine(text) : text;

    return Container(
      padding: compact ? const EdgeInsets.fromLTRB(12, 4, 12, 4) : const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.card(PaperclipColors.cardMetal),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.inventory_2, size: 20, color: tone.text),
                          const SizedBox(width: 8),
                          Flexible(child: OneLine(stock)),
                        ],
                      ),
                      OneLine(use),
                    ],
                  )
                : Row(
                    children: [
                      Icon(Icons.inventory_2, color: tone.text),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [stock, use],
                        ),
                      ),
                    ],
                  ),
          ),
          if (view.price != null) ...[
            SizedBox(height: compact ? 0 : 4),
            line(
              Text.rich(
                TextSpan(text: view.price, children: [
                  if (view.event != null)
                    TextSpan(
                      text: view.event,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: view.good ? tone.goodText : tone.alertText,
                      ),
                    ),
                ]),
                style: onCardSoft(context),
              ),
            ),
          ],
          if (view.depleted) ...[
            const SizedBox(height: 6),
            Text(
              'Il n\'y a plus de métal sur Terre. Tu peux encore utiliser ton stock.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tone.alertText),
            ),
          ],
          if (view.rescue) ...[
            SizedBox(height: gap),
            BuyButton(
              icon: Icons.recycling,
              label: RescueTexts.button(GameFormat.upToOneDecimal(GameConstants.RESCUE_METAL)),
              onPressed: () => context.read<GameState>().takeRescueMetal(),
            ),
          ] else if (view.buying) ...[
            SizedBox(height: compact ? 2 : 8),
            _LotChoices(compact),
            SizedBox(height: compact ? 2 : 8),
            _BuyMetal(compact),
          ],
        ],
      ),
    );
  }

  static String _use(GameState g) {
    final rates = g.rates;
    if (rates.metalLasts != null) {
      return '−${GameFormat.upToOneDecimal(rates.metalUsed)} / s · '
          'de quoi tenir ${GameFormat.duration(rates.metalLasts!)}';
    }
    if (g.playerManager.autoClipperCount == 0) return 'Aucun automate n\'en consomme';
    return 'Automates à l\'arrêt : plus de métal';
  }

  static String? _priceEvent(GameState g) {
    final event = g.event;
    final left = g.eventLeft();
    if (left == null || event?.target != EventTarget.metalPrice) return null;
    return EventTexts.metalPrice(good: event!.good, left: GameFormat.countdown(left));
  }

  static String _price(GameState g) {
    final price = GameFormat.money(GameConstants.METAL_PACK_AMOUNT * g.effectiveMetalUnitPrice);
    // L'événement explique alors le prix, à la place de la Terre.
    if (_priceEvent(g) != null) return '$price les 100 · ';
    final rise =
        ((g.marketManager.marketMetalPrice / GameConstants.MIN_METAL_PRICE - 1) * 100).round();
    return rise > 0
        ? '$price les 100 · +$rise % : la Terre se vide'
        : '$price les 100 · monte si la Terre se vide';
  }
}

/// Les quatre quantités ; seul un appui du joueur change la sélection.
class _LotChoices extends StatelessWidget {
  final bool compact;

  const _LotChoices(this.compact);

  @override
  Widget build(BuildContext context) {
    final selected = context.select<GameState, int>((g) => g.metalLotChoice);
    final tone = GameTone.of(context);
    return Row(
      children: [
        for (final choice in GameConstants.METAL_LOT_CHOICES) ...[
          if (choice != GameConstants.METAL_LOT_CHOICES.first) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              selected: choice == selected,
              child: OutlinedButton(
                onPressed: () => context.read<GameState>().setMetalLotChoice(choice),
                style: OutlinedButton.styleFrom(
                  foregroundColor: tone.text,
                  backgroundColor: choice == selected
                      ? PaperclipColors.gameBar.withValues(alpha: 0.22)
                      : null,
                  side: BorderSide(
                    color: choice == selected ? PaperclipColors.gameBar : tone.textSoft,
                    width: choice == selected ? 2 : 1,
                  ),
                  minimumSize: Size(0, compact ? 40 : 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                  textStyle: Theme.of(context).textTheme.labelLarge,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  shape: const StadiumBorder(),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    choice == 0 ? 'Plein' : GameFormat.intWithSeparators(choice),
                    style: TextStyle(
                      fontWeight: choice == selected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _BuyMetal extends StatelessWidget {
  final bool compact;

  const _BuyMetal(this.compact);

  @override
  Widget build(BuildContext context) {
    final label = context.select<GameState, ({String text, bool enabled})>((g) {
      final offer = g.metalOffer;
      final amount = GameFormat.intWithSeparators(offer.amount.round());
      final buy = 'Acheter $amount métal · ${GameFormat.money(offer.price)}';
      final text = switch (offer.block) {
        null => buy,
        MetalBlock.money => g.metalLotChoice == 0
            ? 'Il manque ${GameFormat.money(offer.missing)}'
            : '$buy\nIl manque ${GameFormat.money(offer.missing)}',
        MetalBlock.full => g.metalLotChoice == 0
            ? 'Ton stock de métal est plein'
            : 'Pas assez de place pour $amount métal',
        MetalBlock.earth => 'Il ne reste pas $amount métal sur Terre',
      };
      return (text: text, enabled: offer.block == null);
    });
    return BuyButton(
      compact: compact,
      icon: Icons.shopping_cart,
      label: label.text,
      onPressed: label.enabled ? () => context.read<GameState>().buyChosenMetal() : null,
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
          compact: compact,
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
        ? '${GameFormat.metalPerClip(view.metal)} métal'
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
