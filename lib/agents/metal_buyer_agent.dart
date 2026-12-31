// lib/agents/metal_buyer_agent.dart

import 'base_agent_executor.dart';
import '../models/agent.dart';
import 'package:paperclip2/models/game_state.dart';

/// Agent acheteur : à chaque action, refait le plein de métal si le stock est
/// bas, tant que l'argent suit.
class MetalBuyerAgent implements BaseAgentExecutor {
  @override
  bool execute(Agent agent, GameState gameState) {
    if (!canExecute(agent, gameState)) return false;
    var bought = false;
    while (gameState.purchaseMetal()) {
      bought = true;
    }
    return bought;
  }

  @override
  bool canExecute(Agent agent, GameState gameState) =>
      agent.isActive && gameState.isMetalLow && gameState.canBuyMetal();

  @override
  String getActionDescription(Agent agent) => 'Achat automatique de métal si le stock est bas';
}
