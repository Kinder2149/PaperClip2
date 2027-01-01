import 'package:flutter/widgets.dart';

/// Ce que fait le joueur avec l'application, d'après les états d'Android.
///
/// Selon les versions, un départ donne « inactive, paused » ou « inactive,
/// hidden, paused », et un retour repasse par « hidden, inactive » avant
/// « resumed ». Un volet ouvert ou un appel donne seulement « inactive ».
class AppLifecycleHandler with WidgetsBindingObserver {
  Future<void> Function({required String reason}) _onSave;
  VoidCallback _onLeave = () {};
  VoidCallback _onReturn = () {};
  bool _isAway = false;
  bool _hasFocus = true;

  AppLifecycleHandler({Future<void> Function({required String reason})? onLifecycleSave})
      : _onSave = onLifecycleSave ?? (({required String reason}) async {});

  /// L'application n'est plus à l'écran, jusqu'au vrai retour.
  bool get isAway => _isAway;

  /// Rien ne cache l'application, même en partie.
  bool get hasFocus => _hasFocus;

  /// [onSave] : simple perte de focus, le jeu continue.
  void register({
    required Future<void> Function({required String reason}) onSave,
    required VoidCallback onLeave,
    required VoidCallback onReturn,
  }) {
    _onSave = onSave;
    _onLeave = onLeave;
    _onReturn = onReturn;
    unregister();
    WidgetsBinding.instance.addObserver(this);
  }

  void unregister() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _hasFocus = state == AppLifecycleState.resumed;
    switch (state) {
      case AppLifecycleState.inactive:
        if (!_isAway) _onSave(reason: 'app_lifecycle_inactive');
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (_isAway) return;
        _isAway = true;
        _onLeave();
      case AppLifecycleState.resumed:
        _isAway = false;
        _onReturn();
    }
  }
}
