// lib/services/runtime/runtime_actions.dart

import 'package:paperclip2/services/game_runtime_coordinator.dart';

/// Façade légère exposant uniquement des intentions runtime à l'UI.
/// - Ne divulgue pas le GameRuntimeCoordinator
/// - Pas d'état interne brut; expose seulement un état dérivé minimal
class RuntimeActions {
  final GameRuntimeCoordinator _runtime;

  RuntimeActions({
    required GameRuntimeCoordinator runtimeCoordinator,
  }) : _runtime = runtimeCoordinator;

  // Intentions runtime
  void startSession() => _runtime.startSession();
  void stopSession() => _runtime.stopSession();

  Future<void> loadGameByIdAndStartAutoSave(String enterpriseId) =>
      _runtime.loadGameByIdAndStartAutoSave(enterpriseId);

  // CHANTIER-01: Créer une nouvelle entreprise
  Future<void> createNewEnterpriseAndStartAutoSave(String enterpriseName) =>
      _runtime.createNewEnterpriseAndStartAutoSave(enterpriseName);

}
