import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';

/// Briques communes aux onglets du jeu (maquette 2026-12-31).

TextStyle onCard(BuildContext context) => TextStyle(color: GameTone.of(context).text);
TextStyle onCardSoft(BuildContext context) =>
    TextStyle(fontSize: 13, color: GameTone.of(context).textSoft);

/// Petit écran : la hauteur manque, les cartes se resserrent.
bool isCompact(BoxConstraints constraints) => constraints.maxHeight < 560;

/// Argent du joueur.
class MoneyBadge extends StatelessWidget {
  final bool compact;

  const MoneyBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final money = context.select<GameState, String>(
      (g) => GameFormat.money(g.playerManager.money),
    );
    return Semantics(
      label: 'Argent',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 26, vertical: compact ? 2 : 8),
        decoration: BoxDecoration(
          color: GameTone.of(context).card(PaperclipColors.cardMoney),
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            money,
            style: onCard(context).copyWith(fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}

/// Deux cartes côte à côte, de même hauteur.
class CardRow extends StatelessWidget {
  final Widget left;
  final Widget right;

  const CardRow(this.left, this.right, {super.key});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      ),
    );
  }
}

/// Un libellé et sa valeur.
class ValueCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;
  /// Petite ligne sous la valeur : un taux, un total.
  final String? detail;

  const ValueCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.detail,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 2 : 12),
        decoration: BoxDecoration(
          color: GameTone.of(context).card(color),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Petit écran : le libellé grandit moins, pour garder les achats à portée.
            if (compact)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1, style: onCard(context).copyWith(fontSize: 14)),
                ),
              )
            else
              Text(label, textAlign: TextAlign.center, style: onCard(context).copyWith(fontSize: 14)),
            SizedBox(height: compact ? 0 : 4),
            // Les grands nombres rétrécissent au lieu de passer à la ligne.
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: onCard(context).copyWith(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            if (detail != null)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: compact ? 1.2 : double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(detail!, maxLines: 1, style: onCardSoft(context)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Une flèche en bas de la page tant qu'il reste quelque chose à faire défiler.
class ScrollHint extends StatefulWidget {
  /// Fond de la page et couleur de la flèche ; ceux du jeu par défaut.
  final Color? background;
  final Color? arrow;
  final Widget child;

  const ScrollHint({super.key, this.background, this.arrow, required this.child});

  @override
  State<ScrollHint> createState() => _ScrollHintState();
}

class _ScrollHintState extends State<ScrollHint> {
  bool _more = false;

  bool _update(ScrollMetrics metrics) {
    final more = metrics.axis == Axis.vertical && metrics.extentAfter > 12;
    if (more != _more && mounted) setState(() => _more = more);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    final background = widget.background ?? tone.background;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _update(n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _update(n.metrics),
            child: widget.child,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _more ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                height: 20,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [background.withValues(alpha: 0), background],
                    stops: const [0, 0.7],
                  ),
                ),
                child: Icon(Icons.keyboard_arrow_down, size: 20, color: widget.arrow ?? tone.text),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Une seule ligne : le texte rétrécit au lieu de passer à la ligne.
class OneLine extends StatelessWidget {
  final Widget child;

  const OneLine(this.child, {super.key});

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child);
}

/// Bouton d'achat vert, sans contour.
class BuyButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool compact;

  const BuyButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    // Petit écran et texte agrandi : toute la largeur au texte.
    final bare = compact && MediaQuery.textScalerOf(context).scale(10) > 12;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: tone.action(PaperclipColors.actionBuy),
        foregroundColor: Colors.white,
        disabledBackgroundColor: tone.disabledFill,
        disabledForegroundColor: tone.disabledText,
        minimumSize: Size.fromHeight(compact ? 44 : 48),
        padding: EdgeInsets.symmetric(horizontal: bare ? 10 : 16, vertical: compact ? 4 : 10),
        tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (!bare) ...[Icon(icon, size: 22), const SizedBox(width: 10)],
          Flexible(
            child: compact
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, textAlign: TextAlign.center),
                  )
                : DottedText(label, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

/// Texte « … · … » : faute de place, il passe à la ligne au point, pas au milieu
/// d'un prix ou d'une durée.
class DottedText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  const DottedText(this.text, {super.key, this.style, this.textAlign});

  @override
  Widget build(BuildContext context) {
    final full = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      );
      final lines = [
        for (final line in text.split('\n'))
          (painter
                    ..text = TextSpan(text: line, style: full)
                    ..layout())
                      .width <=
                  constraints.maxWidth
              ? line
              : line.replaceAll(' · ', '\n'),
      ];
      painter.dispose();
      return Text(lines.join('\n'), style: style, textAlign: textAlign);
    });
  }
}

/// Carte pastel : une icône, un titre, une explication et, au besoin, une action.
class GameCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final String subtitle;
  final Color color;
  final String? note;
  final Widget? action;
  final bool compact;

  const GameCard({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    required this.subtitle,
    required this.color,
    this.note,
    this.action,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: compact ? const EdgeInsets.fromLTRB(12, 4, 12, 4) : const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GameTone.of(context).card(color),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                Icon(icon, color: GameTone.of(context).text),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: onCard(context).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(subtitle, style: onCardSoft(context)),
                      if (note != null)
                        Text(note!, style: onCardSoft(context).copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Text(trailing!, style: onCardSoft(context)),
                ],
              ],
            ),
          ),
          if (action != null) ...[
            SizedBox(height: compact ? 2 : 10),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Carte d'un menu déroulant : une icône, un titre, un résumé et un chevron.
class FoldCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool open;
  final VoidCallback onTap;

  const FoldCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.open,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: open,
        child: Material(
          color: tone.card(color),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(icon, color: tone.text),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: onCard(context).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        DottedText(subtitle, style: onCardSoft(context)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(open ? Icons.expand_less : Icons.expand_more, color: tone.text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un menu de [FoldMenus] ; son résumé suit la partie.
class FoldMenu {
  final IconData icon;
  final String title;
  final Color color;
  final String Function(GameState game) summary;
  final List<Widget> children;

  const FoldMenu({
    required this.icon,
    required this.title,
    required this.color,
    required this.summary,
    required this.children,
  });
}

/// Menus déroulants, un seul ouvert à la fois. Le choix du joueur est gardé en
/// changeant d'onglet.
class FoldMenus extends StatefulWidget {
  /// Nom sous lequel le choix est gardé.
  final String name;
  final List<FoldMenu> menus;
  final String? initiallyOpen;

  const FoldMenus({super.key, required this.name, required this.menus, this.initiallyOpen});

  @override
  State<FoldMenus> createState() => _FoldMenusState();
}

class _FoldMenusState extends State<FoldMenus> {
  late final PageStorageBucket? _storage = PageStorage.maybeOf(context);
  late String? _open = switch (_storage?.readState(context, identifier: widget.name)) {
    final String kept => kept.isEmpty ? null : kept,
    _ => widget.initiallyOpen,
  };
  late final Map<String, GlobalKey> _keys = {for (final m in widget.menus) m.title: GlobalKey()};

  void _toggle(String title) {
    setState(() => _open = _open == title ? null : title);
    _storage?.writeState(context, _open ?? '', identifier: widget.name);
    if (_open == null) return;
    // Un menu qui se referme au-dessus déplace celui-ci : il reste en vue.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final opened = _keys[title]!.currentContext;
      if (opened != null && opened.mounted) {
        Scrollable.ensureVisible(opened, duration: const Duration(milliseconds: 200));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final menu in widget.menus) ...[
          Padding(
            key: _keys[menu.title],
            padding: const EdgeInsets.only(top: 10),
            child: Builder(
              builder: (context) => FoldCard(
                icon: menu.icon,
                title: menu.title,
                subtitle: context.select<GameState, String>(menu.summary),
                color: menu.color,
                open: _open == menu.title,
                onTap: () => _toggle(menu.title),
              ),
            ),
          ),
          if (_open == menu.title)
            for (final child in menu.children)
              Padding(padding: const EdgeInsets.only(top: 10, left: 16), child: child),
        ],
      ],
    );
  }
}
