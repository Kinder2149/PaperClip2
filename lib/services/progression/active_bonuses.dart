import '../../constants/game_config.dart';
import '../../constants/story_texts.dart';
import '../../models/agent.dart';
import '../../models/game_state.dart';
import '../../models/research_node.dart';
import '../format/game_format.dart';

/// [heading] ouvre un calcul : [base], multiplié par chaque [factor], donne
/// [total]. Les [source] détaillent le facteur au-dessus d'elles : elles
/// s'ajoutent entre elles. [other] : un bonus hors de ces calculs.
enum BonusKind { heading, base, factor, source, total, note, other }

/// Une ligne de la carte « bonus actifs ». [good] ne vaut que pour un événement.
typedef BonusRow = ({BonusKind kind, String label, String value, bool? good});

/// Les bonus de la partie, source par source, pour Production et Marché.
class ActiveBonuses {
  final GameState game;
  final List<BonusRow> rows = [];

  ActiveBonuses._(this.game);

  /// Automates, métal, et tout ce qui ne touche pas aux ventes.
  static List<BonusRow> production(GameState game) {
    final b = ActiveBonuses._(game);
    b
      .._automates()
      .._metalUse()
      .._metalPrice()
      .._others();
    return b.rows;
  }

  /// Demande et prix encaissé.
  static List<BonusRow> sales(GameState game) {
    final b = ActiveBonuses._(game);
    b
      .._demand()
      .._salePrice()
      .._salesOthers();
    return b.rows;
  }

  /// Ce que compte le résumé : les facteurs sans détail, les détails et le reste.
  static int count(List<BonusRow> rows) {
    var n = 0;
    for (var i = 0; i < rows.length; i++) {
      final detailed = i + 1 < rows.length && rows[i + 1].kind == BonusKind.source;
      if (rows[i].kind == BonusKind.source ||
          rows[i].kind == BonusKind.other ||
          (rows[i].kind == BonusKind.factor && !detailed)) {
        n++;
      }
    }
    return n;
  }

  void _add(BonusKind kind, String label, [String value = '', bool? good]) =>
      rows.add((kind: kind, label: label, value: value, good: good));

  static String _times(double factor) => '×${GameFormat.number(factor, decimals: 2)}';

  static String _percent(double share) =>
      '${share < 0 ? '−' : '+'}${GameFormat.upToOneDecimal(share.abs() * 100)} %';

  static String _left(Duration left) =>
      'encore ${left.inHours >= 1 ? GameFormat.duration(left) : GameFormat.countdown(left)}';

  Duration? _agentLeft(Agent agent) {
    final left = agent.expiresAt?.difference(game.now);
    return agent.isActive && left != null && left > Duration.zero ? left : null;
  }

  static double _stat(ResearchNode node, String stat) {
    final params = node.effect.params;
    if (node.effect.type != ResearchEffectType.PASSIVE_BONUS) return 0;
    if (params['stat'] == stat) return (params['value'] as num).toDouble();
    var total = 0.0;
    for (final bonus in params['bonuses'] as List? ?? const []) {
      if (bonus['stat'] == stat) total += (bonus['value'] as num).toDouble();
    }
    return total;
  }

  /// Les recherches achetées qui agissent sur [stat] ; les achats répétés d'une
  /// même recherche sont réunis.
  List<({String name, double value})> _research(String stat) {
    final found = <String, ({int times, double value})>{};
    for (final node in game.research.researchedNodes) {
      final value = _stat(node, stat);
      if (value == 0) continue;
      final before = found[node.name];
      found[node.name] = (times: (before?.times ?? 0) + 1, value: (before?.value ?? 0) + value);
    }
    return [
      for (final e in found.entries)
        (name: e.value.times > 1 ? '${e.key} (${e.value.times} fois)' : e.key, value: e.value.value),
    ];
  }

  /// Un facteur fait de recherches qui s'ajoutent. [sign] : −1 quand le bonus
  /// retire (métal). Rien à montrer sans recherche.
  void _researchFactor(String title, String stat,
      {double sign = 1, List<({String name, String value})> extra = const [], double more = 0}) {
    final sources = _research(stat);
    if (sources.isEmpty && extra.isEmpty) return;
    final total = sources.fold(0.0, (sum, s) => sum + s.value) + more;
    _add(BonusKind.factor, title, _times(1 + sign * total));
    for (final s in sources) {
      _add(BonusKind.source, s.name, _percent(sign * s.value));
    }
    for (final s in extra) {
      _add(BonusKind.source, s.name, s.value);
    }
  }

  void _event(EventTarget target, double factor) {
    final event = game.event;
    final left = game.eventLeft();
    if (left == null || event!.target != target) return;
    _add(BonusKind.factor, '${event.title}, ${_left(left)}', _times(factor), event.good);
  }

  void _automates() {
    final count = game.playerManager.autoClipperCount;
    _add(BonusKind.heading, 'Fabrication des automates');
    _add(
      BonusKind.base,
      count > 1 ? '$count automates' : '$count automate',
      '${GameFormat.number(count * GameConstants.BASE_AUTOCLIPPER_PRODUCTION, decimals: 2)} / s',
    );
    _add(BonusKind.factor, 'Niveau ${game.levelSystem.level}',
        _times(game.levelSystem.productionMultiplier));

    final agent = game.agents.getAgent('production_optimizer');
    final agentLeft = agent == null ? null : _agentLeft(agent);
    final agentBonus = game.agents.getProductionSpeedBonus();
    _researchFactor(
      'Vitesse',
      'productionSpeed',
      more: agentBonus,
      extra: [
        if (agentBonus > 0)
          (
            name: agentLeft == null ? agent!.name : '${agent!.name}, ${_left(agentLeft)}',
            value: _percent(agentBonus),
          ),
      ],
    );
    _researchFactor('Lots', 'productionBulk');
    _researchFactor('Recherche permanente', 'heritageProduction');
    _event(EventTarget.automates, game.event?.factor ?? 1);
    _add(
      BonusKind.total,
      game.productionManager.canProducePaperclip ? 'Fabriqués' : 'Fabriqués avec du métal',
      '${GameFormat.upToOneDecimal(game.productionManager.currentProductionRatePerSecond)} / s',
    );
  }

  void _metalUse() {
    if (_research('metalEfficiency').isEmpty) return;
    _add(BonusKind.heading, 'Métal par trombone');
    _add(BonusKind.base, 'Sans bonus',
        GameFormat.number(GameConstants.METAL_PER_PAPERCLIP, decimals: 2));
    _researchFactor('Économie', 'metalEfficiency', sign: -1);
    _add(BonusKind.total, 'Par trombone',
        GameFormat.number(game.productionManager.metalPerPaperclip, decimals: 2));
  }

  void _metalPrice() {
    final event = game.event?.target == EventTarget.metalPrice && game.eventLeft() != null;
    if (!event && _research('metalPurchaseDiscount').isEmpty) return;
    const pack = GameConstants.METAL_PACK_AMOUNT;
    _add(BonusKind.heading, 'Prix de 100 métal');
    _add(BonusKind.base, 'Sur le marché',
        GameFormat.money(pack * game.marketManager.marketMetalPrice));
    _researchFactor('Approvisionnement', 'metalPurchaseDiscount', sign: -1);
    _event(EventTarget.metalPrice, game.event?.factor ?? 1);
    _add(BonusKind.total, 'Tu paies', GameFormat.money(pack * game.effectiveMetalUnitPrice));
  }

  /// Recherches déjà comptées dans un calcul, ici ou sur le Marché.
  static const _counted = [
    'productionSpeed',
    'productionBulk',
    'heritageProduction',
    'metalEfficiency',
    'metalPurchaseDiscount',
  ];

  void _others() {
    final before = rows.length;
    _add(BonusKind.heading, 'Et aussi');
    final level = game.levelSystem;
    if (level.level > 1) {
      _add(BonusKind.other, 'Niveau ${level.level} : place pour le métal',
          _percent(level.storageMultiplier - 1));
    }
    if (level.xpBoostLeft > Duration.zero) {
      _add(BonusKind.other, 'Expérience gagnée plus vite, ${_left(level.xpBoostLeft)}');
    }
    for (final node in game.research.researchedNodes) {
      if (node.id == 'root' ||
          node.category == ResearchCategory.MARKET ||
          _counted.any((s) => _stat(node, s) != 0) ||
          _stat(node, 'heritageDemand') != 0) {
        continue;
      }
      _add(BonusKind.other, '${node.name} : ${node.description}');
    }
    if (game.isLabUnlocked) {
      for (final agent in game.agents.activeAgents) {
        final left = _agentLeft(agent);
        // L'agent de production est dans la vitesse, celui de marché au Marché.
        if (left == null || agent.id == 'production_optimizer' || agent.id == 'market_analyst') {
          continue;
        }
        _add(BonusKind.other, '${agent.name}, ${_left(left)}');
      }
    }
    if (rows.length == before + 1) rows.removeLast();
  }

  void _demand() {
    final market = game.marketManager;
    final price = game.playerManager.sellPrice;
    final parts = market.expectedDemandParts(price);
    _add(BonusKind.heading, 'Demande');
    _add(BonusKind.base, 'Le monde, à ton prix',
        '${GameFormat.number(parts.base, decimals: 3)} / s');
    _add(BonusKind.factor, 'Niveau ${game.levelSystem.level}',
        _times(game.levelSystem.salesMultiplier));
    _researchFactor('Recherches', 'marketDemand');
    _researchFactor('Recherche permanente', 'heritageDemand');
    final reputation = market.reputation.clamp(0.5, 1.5).toDouble();
    if ((reputation - 1).abs() >= 0.005) {
      _add(BonusKind.factor, 'Réputation auprès des clients', _times(reputation));
    }
    _researchFactor('Recherche de réputation', 'reputationBonus');
    if ((parts.saturation - 1).abs() >= 0.005) {
      _add(BonusKind.factor, 'Le marché sature moins vite', _times(parts.saturation));
    }
    _event(EventTarget.demand, game.event?.factor ?? 1);
    _event(EventTarget.competitorPrice, parts.competitor);
    _add(BonusKind.total, 'Demande',
        '${GameFormat.upToOneDecimal(market.expectedDemandPerSecond(price))} / s');
    if (!game.autoSellEnabled) _add(BonusKind.note, 'Vente coupée : rien ne se vend.');
  }

  void _salePrice() {
    if (_research('salePrice').isEmpty && _research('maxSalePrice').isEmpty) return;
    final price = game.playerManager.sellPrice;
    final cashed = game.marketManager.effectiveSellPrice(price);
    _add(BonusKind.heading, 'Prix encaissé par trombone');
    _add(BonusKind.base, 'Ton prix', GameFormat.money(price));
    _researchFactor('Qualité', 'salePrice');
    _add(BonusKind.total, 'Encaissé', GameFormat.money(cashed));
    final quality = 1 + game.research.getResearchBonus('salePrice');
    if (price * quality > cashed + 1e-9) {
      _add(BonusKind.note, 'Plafonné à ${GameFormat.money(cashed)}.');
    }
    for (final s in _research('maxSalePrice')) {
      _add(BonusKind.other, '${s.name} : plafond ${_percent(s.value)}');
    }
  }

  void _salesOthers() {
    final before = rows.length;
    _add(BonusKind.heading, 'Et aussi');
    for (final node in game.research.researchedNodes) {
      if (_stat(node, 'volatilityReduction') != 0) {
        _add(BonusKind.other, '${node.name} : ${node.description}');
      }
    }
    final agent = game.agents.getAgent('market_analyst');
    final left = agent == null || !game.isLabUnlocked ? null : _agentLeft(agent);
    if (left != null) _add(BonusKind.other, '${agent!.name}, ${_left(left)}');
    if (rows.length == before + 1) rows.removeLast();
  }
}
