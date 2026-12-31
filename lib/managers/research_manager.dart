// lib/managers/research_manager.dart
import 'package:flutter/foundation.dart';
import '../models/research_node.dart';
import '../managers/rare_resources_manager.dart';
import '../managers/player_manager.dart';
import '../models/progression_system.dart';
import 'package:paperclip2/constants/game_config.dart';

/// Manager pour l'arbre de recherche
/// 
/// Gère les recherches technologiques achetées avec Points Innovation.
/// Remplace le système d'upgrades (€) par un arbre avec choix exclusifs.
class ResearchManager extends ChangeNotifier {
  final RareResourcesManager _rareResourcesManager;
  final PlayerManager _playerManager;
  LevelSystem? _levelSystem;
  
  // Tous les nœuds de recherche
  final Map<String, ResearchNode> _nodes = {};
  
  // Recherches ouvertes par un seul de leurs prérequis, au choix
  static const Map<String, List<String>> _anyPrerequisite = {
    'unlock_agent_production': ['prod_mass', 'prod_precise'],
    'unlock_agent_market': ['market_domination', 'market_niche'],
  };
  
  // Nœuds recherchés (IDs)
  final List<String> _researchedIds = [];
  
  ResearchManager(this._rareResourcesManager, this._playerManager) {
    _initializeResearchTree();
  }
  
  /// Configure le LevelSystem pour les gains XP
  void setLevelSystem(LevelSystem levelSystem) {
    _levelSystem = levelSystem;
  }
  
  void _initializeResearchTree() {
    // ROOT
    _nodes['root'] = ResearchNode(
      id: 'root',
      name: 'Fondations',
      description: 'Point de départ de l\'arbre de recherche',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_FEATURE,
        params: {'feature': 'research_tree'},
      ),
      isUnlocked: true,
      isResearched: true,
    );
    _researchedIds.add('root');
    
    // ========================================================================
    // BRANCHE PRODUCTION (8 nœuds)
    // ========================================================================
    
    // P1: Efficacité Métal I
    _nodes['prod_efficiency_1'] = ResearchNode(
      id: 'prod_efficiency_1',
      name: 'Économie de métal I',
      description: 'Chaque trombone demande 10 % de métal en moins',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_efficiency_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalEfficiency', 'value': 0.10},
      ),
    );
    
    // P2: Vitesse Production I
    _nodes['prod_speed_1'] = ResearchNode(
      id: 'prod_speed_1',
      name: 'Automates rapides I',
      description: 'Les automates vont 15 % plus vite',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_speed_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'productionSpeed', 'value': 0.15},
      ),
    );
    
    // P3: Efficacité Métal II
    _nodes['prod_efficiency_2'] = ResearchNode(
      id: 'prod_efficiency_2',
      name: 'Économie de métal II',
      description: 'Encore 20 % de métal en moins par trombone',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_efficiency_2']!,
      prerequisites: ['prod_efficiency_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalEfficiency', 'value': 0.20},
      ),
    );
    
    // P4: Vitesse Production II
    _nodes['prod_speed_2'] = ResearchNode(
      id: 'prod_speed_2',
      name: 'Automates rapides II',
      description: 'Les automates gagnent encore 30 % de vitesse',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_speed_2']!,
      prerequisites: ['prod_speed_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'productionSpeed', 'value': 0.30},
      ),
    );
    
    // P5: Production de Masse (EXCLUSIF avec P6)
    _nodes['prod_mass'] = ResearchNode(
      id: 'prod_mass',
      name: 'Production de masse',
      description: '+30 % de vitesse, mais chaque trombone demande plus de métal',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_mass']!,
      prerequisites: ['prod_efficiency_2', 'prod_speed_2'],
      exclusiveWith: ['prod_precise'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {
          'bonuses': [
            {'stat': 'productionSpeed', 'value': 0.30},
            {'stat': 'metalEfficiency', 'value': -0.15},
          ],
        },
      ),
    );
    
    // P6: Production Précise (EXCLUSIF avec P5)
    _nodes['prod_precise'] = ResearchNode(
      id: 'prod_precise',
      name: 'Production précise',
      description: '20 % de métal en moins, mais 10 % de vitesse en moins',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_precise']!,
      prerequisites: ['prod_efficiency_2', 'prod_speed_2'],
      exclusiveWith: ['prod_mass'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {
          'bonuses': [
            {'stat': 'metalEfficiency', 'value': 0.20},
            {'stat': 'productionSpeed', 'value': -0.10},
          ],
        },
      ),
    );
    
    // P7: Débloquer Agent Production
    _nodes['unlock_agent_production'] = ResearchNode(
      id: 'unlock_agent_production',
      name: 'Agent de production',
      description: 'Débloque l\'agent de production',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 40,
      prerequisites: ['prod_mass'], // OU prod_precise (géré dans canResearch)
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_AGENT,
        params: {'agentId': 'production_optimizer'},
      ),
    );
    
    // P8: Production Bulk
    _nodes['prod_bulk'] = ResearchNode(
      id: 'prod_bulk',
      name: 'Production en lots',
      description: 'Les automates fabriquent 35 % de trombones en plus',
      category: ResearchCategory.PRODUCTION,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['prod_bulk']!,
      prerequisites: ['prod_speed_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'productionBulk', 'value': 0.35},
      ),
    );
    
    // ========================================================================
    // BRANCHE MARCHÉ (10 nœuds)
    // ========================================================================
    
    // M1: Marketing I
    _nodes['market_marketing_1'] = ResearchNode(
      id: 'market_marketing_1',
      name: 'Marketing I',
      description: '+15 % de demande',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_marketing_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'marketDemand', 'value': 0.15},
      ),
    );
    
    // M2: Qualité I
    _nodes['market_quality_1'] = ResearchNode(
      id: 'market_quality_1',
      name: 'Qualité I',
      description: 'Chaque vente rapporte 10 % de plus',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_quality_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'salePrice', 'value': 0.10},
      ),
    );
    
    // M3: Marketing II
    _nodes['market_marketing_2'] = ResearchNode(
      id: 'market_marketing_2',
      name: 'Marketing II',
      description: 'Encore +30 % de demande',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_marketing_2']!,
      prerequisites: ['market_marketing_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'marketDemand', 'value': 0.30},
      ),
    );
    
    // M4: Qualité II
    _nodes['market_quality_2'] = ResearchNode(
      id: 'market_quality_2',
      name: 'Qualité II',
      description: 'Chaque vente rapporte encore 20 % de plus',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_quality_2']!,
      prerequisites: ['market_quality_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'salePrice', 'value': 0.20},
      ),
    );
    
    // M5: Domination Marché (EXCLUSIF avec M6)
    _nodes['market_domination'] = ResearchNode(
      id: 'market_domination',
      name: 'Domination du marché',
      description: '+40 % de demande, et le marché sature moins vite',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_domination']!,
      prerequisites: ['market_marketing_2', 'market_quality_2'],
      exclusiveWith: ['market_niche'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {
          'bonuses': [
            {'stat': 'marketDemand', 'value': 0.40},
            {'stat': 'marketSaturation', 'value': 0.25},
          ],
        },
      ),
    );
    
    // M6: Marché de Niche (EXCLUSIF avec M5)
    _nodes['market_niche'] = ResearchNode(
      id: 'market_niche',
      name: 'Marché de niche',
      description: 'Prix maximum encaissé relevé de 60 %, mais 35 % de demande en moins',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_niche']!,
      prerequisites: ['market_marketing_2', 'market_quality_2'],
      exclusiveWith: ['market_domination'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {
          'bonuses': [
            {'stat': 'maxSalePrice', 'value': 0.60},
            {'stat': 'marketDemand', 'value': -0.35},
          ],
        },
      ),
    );
    
    // M7: Débloquer Agent Marché
    _nodes['unlock_agent_market'] = ResearchNode(
      id: 'unlock_agent_market',
      name: 'Agent de marché',
      description: 'Débloque l\'agent de marché',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 30,
      prerequisites: ['market_domination'], // OU market_niche
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_AGENT,
        params: {'agentId': 'market_analyst'},
      ),
    );
    
    // M8: Étude de Marché
    _nodes['market_research'] = ResearchNode(
      id: 'market_research',
      name: 'Étude de marché',
      description: 'Le prix du concurrent varie 20 % de moins',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_research']!,
      prerequisites: ['market_marketing_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'volatilityReduction', 'value': 0.20},
      ),
    );
    
    // M10: Réputation, reprise de l'ancienne amélioration (même coût, même effet par niveau)
    _nodes['market_reputation'] = ResearchNode(
      id: 'market_reputation',
      name: 'Réputation',
      description: 'Les clients te font confiance : +10 % de demande',
      category: ResearchCategory.MARKET,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['market_reputation']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'reputationBonus', 'value': GameConstants.REPUTATION_BONUS_PER_LEVEL},
      ),
    );
    
    // M9: Négociation - SUPPRIMÉ (doublon avec R2/R4 Approvisionnement)
    
    // ========================================================================
    // BRANCHE RESSOURCES (6 nœuds)
    // ========================================================================
    
    // R1: Stockage I
    _nodes['resource_storage_1'] = ResearchNode(
      id: 'resource_storage_1',
      name: 'Stockage I',
      description: '+50 % de place pour le métal',
      category: ResearchCategory.RESOURCES,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['resource_storage_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalStorage', 'value': 0.50},
      ),
    );
    
    // R2: Approvisionnement I
    _nodes['resource_procurement_1'] = ResearchNode(
      id: 'resource_procurement_1',
      name: 'Approvisionnement I',
      description: 'Le métal coûte 10 % de moins',
      category: ResearchCategory.RESOURCES,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['resource_procurement_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalPurchaseDiscount', 'value': 0.10},
      ),
    );
    
    // R3: Stockage II
    _nodes['resource_storage_2'] = ResearchNode(
      id: 'resource_storage_2',
      name: 'Stockage II',
      description: 'Encore +100 % de place pour le métal',
      category: ResearchCategory.RESOURCES,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['resource_storage_2']!,
      prerequisites: ['resource_storage_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalStorage', 'value': 1.00},
      ),
    );
    
    // R4: Approvisionnement II
    _nodes['resource_procurement_2'] = ResearchNode(
      id: 'resource_procurement_2',
      name: 'Approvisionnement II',
      description: 'Le métal coûte encore 20 % de moins',
      category: ResearchCategory.RESOURCES,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['resource_procurement_2']!,
      prerequisites: ['resource_procurement_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'metalPurchaseDiscount', 'value': 0.20},
      ),
    );
    
    // R5: Débloquer Agent Métal
    _nodes['unlock_agent_metal'] = ResearchNode(
      id: 'unlock_agent_metal',
      name: 'Agent acheteur',
      description: 'Débloque l\'agent acheteur de métal',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 15,
      prerequisites: ['resource_storage_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_AGENT,
        params: {'agentId': 'metal_buyer'},
      ),
    );
    
    // R6: Automatisation Achat
    _nodes['resource_auto_buy'] = ResearchNode(
      id: 'resource_auto_buy',
      name: 'Achat automatique',
      description: 'Le métal s\'achète tout seul quand le stock est bas',
      category: ResearchCategory.RESOURCES,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['resource_auto_buy']!,
      prerequisites: ['unlock_agent_metal'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_FEATURE,
        params: {'feature': 'auto_metal_purchase'},
      ),
    );
    
    // ========================================================================
    // BRANCHE AGENTS (5 nœuds)
    // ========================================================================
    
    // A1: Expansion RH I
    _nodes['agent_slot_2'] = ResearchNode(
      id: 'agent_slot_2',
      name: 'Équipe élargie I',
      description: 'Un agent de plus en même temps : 3 au lieu de 2',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['agent_slot_2']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_SLOT,
        params: {'slotNumber': 3},
      ),
    );
    
    // A2: Expansion RH II
    _nodes['agent_slot_3'] = ResearchNode(
      id: 'agent_slot_3',
      name: 'Équipe élargie II',
      description: 'Un agent de plus en même temps : 4 au lieu de 3',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['agent_slot_3']!,
      prerequisites: ['agent_slot_2'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_SLOT,
        params: {'slotNumber': 4},
      ),
    );
    
    // A3: Formation Agents I
    _nodes['agent_training_1'] = ResearchNode(
      id: 'agent_training_1',
      name: 'Formation des agents I',
      description: 'Les agents attendent 15 % de moins, celui de production accélère plus',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 20,
      prerequisites: ['agent_slot_2'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'agentEfficiency', 'value': 0.15},
      ),
    );
    
    // A4: Formation Agents II
    _nodes['agent_training_2'] = ResearchNode(
      id: 'agent_training_2',
      name: 'Formation des agents II',
      description: 'Encore 30 % d\'attente en moins, et une production plus rapide',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 25,
      prerequisites: ['agent_training_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'agentEfficiency', 'value': 0.30},
      ),
    );
    
    // A5: Expansion RH III
    _nodes['agent_slot_4'] = ResearchNode(
      id: 'agent_slot_4',
      name: 'Équipe élargie III',
      description: 'Un agent de plus en même temps : les 5 ensemble',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['agent_slot_4']!,
      prerequisites: ['agent_slot_3'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_SLOT,
        params: {'slotNumber': 5},
      ),
    );
    
    // A6: Débloquer Agent Innovation
    _nodes['unlock_agent_innovation'] = ResearchNode(
      id: 'unlock_agent_innovation',
      name: 'Agent d\'innovation',
      description: 'Débloque l\'agent d\'innovation',
      category: ResearchCategory.AGENTS,
      innovationPointsCost: 50,
      prerequisites: ['agent_slot_3'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_AGENT,
        params: {'agentId': 'innovation_researcher'},
      ),
    );
    
    // ========================================================================
    // BRANCHE MÉTA (7 nœuds)
    // ========================================================================
    
    // Achetables plusieurs fois : une seule carte, dont le prix augmente.
    for (var i = 0; i < GameConstants.HERITAGE_LEVELS; i++) {
      final cost = GameConstants.HERITAGE_BASE_COST + i * GameConstants.HERITAGE_COST_STEP;
      final percent = (GameConstants.HERITAGE_BONUS * 100).round();
      _nodes['heritage_production_${i + 1}'] = ResearchNode(
        id: 'heritage_production_${i + 1}',
        name: 'Mémoire des machines',
        description: '+$percent % de production dans toutes tes parties, à chaque achat',
        category: ResearchCategory.META,
        innovationPointsCost: 0,
        quantumCost: cost,
        prerequisites: [i == 0 ? 'root' : 'heritage_production_$i'],
        effect: ResearchEffect(
          type: ResearchEffectType.PASSIVE_BONUS,
          params: {'stat': 'heritageProduction', 'value': GameConstants.HERITAGE_BONUS},
        ),
      );
      _nodes['heritage_demand_${i + 1}'] = ResearchNode(
        id: 'heritage_demand_${i + 1}',
        name: 'Mémoire des clients',
        description: '+$percent % de demande dans toutes tes parties, à chaque achat',
        category: ResearchCategory.META,
        innovationPointsCost: cost,
        prerequisites: [i == 0 ? 'root' : 'heritage_demand_$i'],
        effect: ResearchEffect(
          type: ResearchEffectType.PASSIVE_BONUS,
          params: {'stat': 'heritageDemand', 'value': GameConstants.HERITAGE_BONUS},
        ),
      );
    }
    
    // META1: Reset Optimisé I
    _nodes['reset_bonus_1'] = ResearchNode(
      id: 'reset_bonus_1',
      name: 'Héritage quantique I',
      description: '+15 % de quantum gagné en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['reset_bonus_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'quantumBonus': 0.15},
      ),
    );
    
    // META2: Reset Optimisé II
    _nodes['reset_bonus_2'] = ResearchNode(
      id: 'reset_bonus_2',
      name: 'Héritage quantique II',
      description: 'Encore +30 % de quantum en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['reset_bonus_2']!,
      prerequisites: ['reset_bonus_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'quantumBonus': 0.30},
      ),
    );
    
    // META3: Innovation I
    _nodes['innovation_bonus_1'] = ResearchNode(
      id: 'innovation_bonus_1',
      name: 'Héritage d\'innovation I',
      description: '+10 % de points d\'innovation en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['innovation_bonus_1']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'innovationBonus': 0.10},
      ),
    );
    
    // META4: Innovation II
    _nodes['innovation_bonus_2'] = ResearchNode(
      id: 'innovation_bonus_2',
      name: 'Héritage d\'innovation II',
      description: 'Encore +20 % de points d\'innovation en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['innovation_bonus_2']!,
      prerequisites: ['innovation_bonus_1'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'innovationBonus': 0.20},
      ),
    );
    
    // META5: Autoclippers Avancés
    _nodes['autoclipper_discount'] = ResearchNode(
      id: 'autoclipper_discount',
      name: 'Automates moins chers',
      description: 'Les automates coûtent 20 % de moins',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['autoclipper_discount']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'autoclipperDiscount', 'value': 0.20},
      ),
    );
    
    // META6: Production Passive
    _nodes['offline_production'] = ResearchNode(
      id: 'offline_production',
      name: 'Travail en ton absence',
      description: '+50 % de production pendant tes absences',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['offline_production']!,
      prerequisites: ['autoclipper_discount'],
      effect: ResearchEffect(
        type: ResearchEffectType.PASSIVE_BONUS,
        params: {'stat': 'offlineProduction', 'value': 0.50},
      ),
    );
    
    // ========================================================================
    // CHANTIER-06 : Recherches META avancées (coût Quantum/PI)
    // ========================================================================
    
    // META7: Quantum Amplifier
    _nodes['quantum_amplifier'] = ResearchNode(
      id: 'quantum_amplifier',
      name: 'Amplificateur quantique',
      description: '+10 % de quantum gagné en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      quantumCost: 5,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'quantumBonus': 0.10},
      ),
    );
    
    // META8: Innovation Catalyst
    _nodes['innovation_catalyst'] = ResearchNode(
      id: 'innovation_catalyst',
      name: 'Catalyseur d\'innovation',
      description: '+10 % de points d\'innovation en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['innovation_catalyst']!,
      prerequisites: ['root'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'innovationBonus': 0.10},
      ),
    );
    
    // META9: Quantum Researcher (débloque agent)
    _nodes['meta_researcher'] = ResearchNode(
      id: 'meta_researcher',
      name: 'Agent quantique',
      description: 'Débloque l\'agent quantique',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['meta_researcher']!,
      quantumCost: 10,
      prerequisites: ['quantum_amplifier', 'innovation_catalyst'],
      effect: ResearchEffect(
        type: ResearchEffectType.UNLOCK_AGENT,
        params: {'agentId': 'quantum_researcher'},
      ),
    );
    
    // META10: Quantum Efficiency
    _nodes['quantum_efficiency'] = ResearchNode(
      id: 'quantum_efficiency',
      name: 'Rendement quantique',
      description: '+15 % de quantum gagné en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      quantumCost: 15,
      prerequisites: ['quantum_amplifier'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'quantumBonus': 0.15},
      ),
    );
    
    // META11: Innovation Mastery
    _nodes['innovation_mastery'] = ResearchNode(
      id: 'innovation_mastery',
      name: 'Maîtrise de l\'innovation',
      description: '+15 % de points d\'innovation en recommençant une partie',
      category: ResearchCategory.META,
      innovationPointsCost: 0,
      moneyCost: GameConstants.RESEARCH_MONEY_COST['innovation_mastery']!,
      prerequisites: ['innovation_catalyst'],
      effect: ResearchEffect(
        type: ResearchEffectType.MODIFY_RESET,
        params: {'innovationBonus': 0.15},
      ),
    );
    
    // Débloquer nœuds accessibles depuis ROOT
    _updateUnlockedNodes();
  }
  
  // Getters
  List<ResearchNode> get allNodes => _nodes.values.toList();
  List<ResearchNode> get researchedNodes => 
      _researchedIds.map((id) => _nodes[id]!).toList();
  List<ResearchNode> get availableNodes => 
      _nodes.values.where((n) => n.isAvailable).toList();
  int get completedResearchCount => _researchedIds.length;
  
  ResearchNode? getNode(String nodeId) => _nodes[nodeId];
  
  /// Vrai si un seul des prérequis suffit.
  bool acceptsAnyPrerequisite(String nodeId) => _anyPrerequisite.containsKey(nodeId);
  
  /// Recherches qui ouvrent celle-ci.
  List<ResearchNode> prerequisitesOf(ResearchNode node) => [
        for (final id in _anyPrerequisite[node.id] ?? node.prerequisites)
          if (_nodes[id] != null) _nodes[id]!,
      ];
  
  bool _prerequisitesMet(ResearchNode node) {
    final anyOf = _anyPrerequisite[node.id];
    if (anyOf != null) return anyOf.any(_researchedIds.contains);
    return node.prerequisites.every(_researchedIds.contains);
  }
  
  /// Vérifier si recherche possible
  bool canResearch(String nodeId) {
    final node = _nodes[nodeId];
    if (node == null || node.isResearched || !node.isUnlocked) return false;
    
    // Vérifier coût argent
    if (node.moneyCost > 0) {
      if (_playerManager.money < node.moneyCost) {
        return false;
      }
    }
    
    // Vérifier coût Points Innovation
    if (node.innovationPointsCost > 0) {
      if (_rareResourcesManager.pointsInnovation < node.innovationPointsCost) {
        return false;
      }
    }
    
    // Vérifier coût Quantum
    if (node.quantumCost > 0) {
      if (_rareResourcesManager.quantum < node.quantumCost) {
        return false;
      }
    }
    
    if (!_prerequisitesMet(node)) return false;
    
    // Vérifier exclusivités
    for (var exclusiveId in node.exclusiveWith) {
      if (_researchedIds.contains(exclusiveId)) {
        return false; // Un choix exclusif a déjà été fait
      }
    }
    
    return true;
  }
  
  /// Rechercher un nœud
  bool research(String nodeId) {
    if (!canResearch(nodeId)) return false;
    
    final node = _nodes[nodeId]!;
    
    // Dépenser argent si nécessaire
    if (node.moneyCost > 0) {
      if (!_playerManager.spendMoney(node.moneyCost.toDouble())) {
        return false;
      }
    }
    
    // Dépenser Points Innovation si nécessaire
    if (node.innovationPointsCost > 0) {
      if (!_rareResourcesManager.spendPointsInnovation(
        node.innovationPointsCost,
        purpose: 'Research ${node.name}',
      )) {
        return false;
      }
    }
    
    // Dépenser Quantum si nécessaire
    if (node.quantumCost > 0) {
      if (!_rareResourcesManager.spendQuantum(
        node.quantumCost,
        purpose: 'Research ${node.name}',
      )) {
        return false;
      }
    }
    
    // Marquer comme recherché
    node.isResearched = true;
    node.researchedAt = DateTime.now();
    _researchedIds.add(nodeId);
    
    // Appliquer effet
    _applyResearchEffect(node);
    
    // Gain XP basé sur le coût total de la recherche
    _grantResearchExperience(node);
    
    // Mettre à jour nœuds débloqués
    _updateUnlockedNodes();
    
    notifyListeners();
    return true;
  }
  
  /// Calcule et attribue l'XP pour une recherche achetée
  void _grantResearchExperience(ResearchNode node) {
    if (_levelSystem == null) return;
    
    // Calcul XP basé sur les coûts
    double xp = 0.0;
    
    // XP pour coût en argent (1€ = 0.5 XP)
    if (node.moneyCost > 0) {
      xp += node.moneyCost * 0.5;
    }
    
    // XP pour coût en Points Innovation (1 PI = 10 XP)
    if (node.innovationPointsCost > 0) {
      xp += node.innovationPointsCost * 10.0;
    }
    
    // XP pour coût en Quantum (1 Quantum = 15 XP)
    if (node.quantumCost > 0) {
      xp += node.quantumCost * 15.0;
    }
    
    // Minimum 5 XP par recherche
    if (xp < 5.0) xp = 5.0;
    
    _levelSystem!.addExperience(xp, ExperienceType.UPGRADE);
    
    if (kDebugMode) {
      print('[ResearchManager] Recherche "${node.name}" : +${xp.toStringAsFixed(1)} XP');
    }
  }
  
  void _applyResearchEffect(ResearchNode node) {
    switch (node.effect.type) {
      case ResearchEffectType.UNLOCK_AGENT:
        // CHANTIER-04 : Déblocage agents
        if (kDebugMode) {
          print('[ResearchManager] Agent unlocked: ${node.effect.params['agentId']}');
        }
        break;
        
      case ResearchEffectType.UNLOCK_SLOT:
        // CHANTIER-04 : Déblocage slots agents
        if (kDebugMode) {
          print('[ResearchManager] Slot unlocked: ${node.effect.params['slotNumber']}');
        }
        break;
        
      case ResearchEffectType.PASSIVE_BONUS:
        // Bonus appliqués via getters dans managers
        if (kDebugMode) {
          print('[ResearchManager] Passive bonus applied: ${node.effect.params}');
        }
        break;
        
      case ResearchEffectType.MODIFY_RESET:
        // CHANTIER-05 : Bonus appliqué dans WorldResetManager.calculateRewards()
        if (kDebugMode) {
          print('[ResearchManager] Reset modifier applied: ${node.effect.params}');
        }
        break;
        
      case ResearchEffectType.UNLOCK_FEATURE:
        final feature = node.effect.params['feature'];
        if (feature == 'auto_metal_purchase') {
          _playerManager.enableAutoMetalBuyer();
        }
        if (kDebugMode) {
          print('[ResearchManager] Feature unlocked: $feature');
        }
        break;
    }
  }
  
  void _updateUnlockedNodes() {
    for (var node in _nodes.values) {
      if (node.isResearched) continue;
      
      // Vérifier qu'aucun exclusif n'est recherché
      bool noExclusiveResearched = !node.exclusiveWith.any(
        (exclusiveId) => _researchedIds.contains(exclusiveId)
      );
      
      node.isUnlocked = _prerequisitesMet(node) && noExclusiveResearched;
    }
  }
  
  /// Obtenir bonus total d'un stat
  double getResearchBonus(String stat) {
    double total = 0.0;
    
    for (var nodeId in _researchedIds) {
      final node = _nodes[nodeId]!;
      
      if (node.effect.type == ResearchEffectType.PASSIVE_BONUS) {
        // Bonus simple
        if (node.effect.params['stat'] == stat) {
          total += (node.effect.params['value'] as num).toDouble();
        }
        
        // Bonus multiples
        if (node.effect.params.containsKey('bonuses')) {
          final bonuses = node.effect.params['bonuses'] as List;
          for (var bonus in bonuses) {
            if (bonus['stat'] == stat) {
              total += (bonus['value'] as num).toDouble();
            }
          }
        }
      }
    }
    
    return total;
  }
  
  /// Obtenir bonus reset (Quantum ou Innovation)
  double getResetBonus(String type) {
    double total = 0.0;
    
    for (var nodeId in _researchedIds) {
      final node = _nodes[nodeId]!;
      
      if (node.effect.type == ResearchEffectType.MODIFY_RESET) {
        if (type == 'quantum' && node.effect.params.containsKey('quantumBonus')) {
          total += (node.effect.params['quantumBonus'] as num).toDouble();
        } else if (type == 'innovation' && node.effect.params.containsKey('innovationBonus')) {
          total += (node.effect.params['innovationBonus'] as num).toDouble();
        }
      }
    }
    
    return total;
  }
  
  /// Vérifier si un agent est débloqué
  bool isAgentUnlocked(String agentId) {
    for (var nodeId in _researchedIds) {
      final node = _nodes[nodeId]!;
      if (node.effect.type == ResearchEffectType.UNLOCK_AGENT &&
          node.effect.params['agentId'] == agentId) {
        return true;
      }
    }
    return false;
  }
  
  /// Vérifier si une feature est débloquée
  bool isFeatureUnlocked(String feature) {
    for (var nodeId in _researchedIds) {
      final node = _nodes[nodeId]!;
      if (node.effect.type == ResearchEffectType.UNLOCK_FEATURE &&
          node.effect.params['feature'] == feature) {
        return true;
      }
    }
    return false;
  }
  
  /// Recherches gardées quand la partie recommence.
  List<String> permanentAmong(Iterable<String> ids) => [
        for (final id in ids)
          // Un agent débloqué le reste : sa recherche aussi, pour ne pas la payer deux fois.
          if (id != 'root' &&
              _nodes[id] != null &&
              (_nodes[id]!.category == ResearchCategory.META ||
                  _nodes[id]!.effect.type == ResearchEffectType.UNLOCK_AGENT))
            id,
      ];

  /// Redonne, sans les faire payer, des recherches permanentes déjà acquises.
  void grantPermanent(Iterable<String> ids) {
    for (final id in permanentAmong(ids)) {
      final node = _nodes[id]!;
      if (node.isResearched) continue;
      node.isResearched = true;
      node.isUnlocked = true;
      node.researchedAt = DateTime.now();
      _researchedIds.add(id);
    }
    _updateUnlockedNodes();
    notifyListeners();
  }

  /// Reset pour progression : conserve les recherches META et les agents débloqués
  /// 
  /// CHANTIER-06 : Les recherches META sont conservées lors du reset progression
  /// car elles sont achetées avec Quantum/PI (ressources rares conservées)
  void resetForProgression() {
    if (kDebugMode) {
      print('[ResearchManager] Reset progression - Conservation recherches META');
    }
    
    // Sauvegarder les recherches META
    final metaResearchIds = permanentAmong(_researchedIds);
    
    // Réinitialiser tous les nœuds
    for (var node in _nodes.values) {
      if (node.id != 'root' && !metaResearchIds.contains(node.id)) {
        node.isResearched = false;
        node.researchedAt = null;
        node.isUnlocked = false;
      }
    }
    
    // Conserver uniquement root + recherches META
    _researchedIds.clear();
    _researchedIds.add('root');
    _researchedIds.addAll(metaResearchIds);
    
    // Mettre à jour les nœuds débloqués
    _updateUnlockedNodes();
    
    if (kDebugMode) {
      print('[ResearchManager] ${metaResearchIds.length} recherches META conservées');
    }
    
    notifyListeners();
  }
  
  /// Remise à zéro complète de l'arbre, recherches META comprises (nouvelle entreprise)
  void resetAll() {
    _nodes.clear();
    _researchedIds.clear();
    _initializeResearchTree();
    notifyListeners();
  }
  
  // Sérialisation
  Map<String, dynamic> toJson() => {
    'nodes': _nodes.map((id, node) => MapEntry(id, node.toJson())),
    // Copie : une remise à zéro ne doit pas vider une sauvegarde gardée en mémoire
    'researchedIds': List<String>.from(_researchedIds),
  };
  
  /// La sauvegarde dit seulement ce qui est recherché. Textes, coûts et effets
  /// viennent toujours du jeu : une recherche ajoutée ou corrigée vaut aussi
  /// pour les parties déjà commencées.
  void fromJson(Map<String, dynamic> json) {
    _nodes.clear();
    _researchedIds.clear();
    _initializeResearchTree();
    
    final savedNodes = json['nodes'] as Map? ?? const {};
    for (final id in List<String>.from(json['researchedIds'] ?? [])) {
      final node = _nodes[id];
      if (node == null || node.isResearched) continue;
      _researchedIds.add(id);
      node.isUnlocked = true;
      node.isResearched = true;
      node.researchedAt = DateTime.tryParse('${(savedNodes[id] as Map?)?['researchedAt']}');
    }
    
    _updateUnlockedNodes();
    notifyListeners();
  }
}
