import 'package:flutter/widgets.dart';

import 'package:paperclip2/models/game_state.dart';

typedef AppLifecycleSavePort = Future<void> Function({required String reason});
typedef AppLifecycleResumePort = void Function();

class AppLifecycleHandler with WidgetsBindingObserver {
  GameState? _gameState;
  AppLifecycleSavePort _onLifecycleSave;
  AppLifecycleResumePort _onLifecycleResume;

  AppLifecycleHandler({
    AppLifecycleSavePort? onLifecycleSave,
    AppLifecycleResumePort? onLifecycleResume,
  })  : _onLifecycleSave = onLifecycleSave ?? (({required String reason}) async {}),
        _onLifecycleResume = onLifecycleResume ?? (() {});

  void setOnLifecycleResume(AppLifecycleResumePort cb) {
    _onLifecycleResume = cb;
  }

  void setOnLifecycleSave(AppLifecycleSavePort cb) {
    // Permet au Coordinator de gérer la persistance et les métadonnées runtime
    // sans coupler cette classe au domaine.
    _onLifecycleSave = cb;
  }

  void register(GameState gameState) {
    _gameState = gameState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final gameState = _gameState;
    if (gameState == null || gameState.enterpriseName == null) {
      return;
    }

    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _onLifecycleSave(reason: 'app_lifecycle_${state.name}');
      return;
    }

    if (state == AppLifecycleState.resumed) {
      _onLifecycleResume();
      return;
    }
  }
}
