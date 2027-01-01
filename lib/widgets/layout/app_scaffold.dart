import 'package:flutter/material.dart';
import 'package:paperclip2/widgets/appbar/game_appbar.dart';
import 'package:paperclip2/widgets/appbar/settings_bottom_sheet.dart';

class AppScaffold extends StatelessWidget {
  final Widget body;
  final Widget? bottomNavigationBar;
  final VoidCallback? onBadgePressed;

  const AppScaffold({
    super.key,
    required this.body,
    this.bottomNavigationBar,
    this.onBadgePressed,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GameAppBar(
        onBadgePressed: onBadgePressed,
        onSettingsPressed: () => showSettingsBottomSheet(context),
      ),
      body: body,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
