// lib/widgets/appbar/game_appbar.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'level_badge.dart';
import 'sections/settings_action.dart';

/// Barre du jeu : badge de niveau, nom de l'entreprise, roue dentée.
class GameAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double height = 68;

  final VoidCallback? onBadgePressed;
  final VoidCallback? onSettingsPressed;

  const GameAppBar({
    Key? key,
    this.onBadgePressed,
    this.onSettingsPressed,
  }) : super(key: key);

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final name = context.select<GameState, String>((g) => g.enterpriseName);
    return AppBar(
      toolbarHeight: height,
      automaticallyImplyLeading: false,
      leadingWidth: 72,
      leading: Center(
        child: LevelBadge(
          levelSystem: context.read<GameState>().levelSystem,
          onTap: onBadgePressed,
        ),
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      centerTitle: true,
      actions: [
        SizedBox(width: 72, child: Center(child: SettingsAction(onPressed: onSettingsPressed))),
      ],
    );
  }
}
