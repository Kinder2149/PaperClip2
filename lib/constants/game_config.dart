// lib/models/game_config.dart
import 'package:paperclip2/constants/storage_keys.dart';

/// Classe centrale pour toutes les constantes du jeu
/// Toutes les constantes du projet doivent être définies ici pour éviter les duplications
class GameConstants {
  //======================================================================
  // SECTION: VERSION ET MÉTADONNÉES
  //======================================================================
  static const String VERSION = '1.0.3';
  /// Version affichée au joueur, identique à celle de pubspec.yaml.
  // ignore: constant_identifier_names
  static const String APP_VERSION = '2.3.0';
  static const String AUTHOR = 'Kinder2149';
  static const String LAST_UPDATE = '25/02/2025';
  static const String APP_NAME = 'PaperClip2';
  static const String APP_TITLE = 'ClipFactory Empire';
  static const int CURRENT_BUILD_NUMBER = 3;  // Ajouté depuis UpdateManager

  //======================================================================
  // SECTION: TEXTE D'INTERFACE
  //======================================================================
  static const String DEFAULT_GAME_NAME_PREFIX = 'Partie';
  static const String INTRO_TITLE_1 = "INITIALISATION";
  static const String INTRO_TITLE_2 = "PRODUCTION";
  static const String INTRO_TITLE_3 = "OPTIMISATION";
  static const String INTRO_AUDIO_PATH = "assets/audio/screenmusic.wav";

  //======================================================================
  // SECTION: SAUVEGARDE ET STOCKAGE
  //======================================================================
  // Clés de sauvegarde
  static const String SAVE_KEY = 'paperclip_game_save';
  static const String SAVE_DIR_KEY = 'paperclip_save_directory';
  static const String SAVE_PREFIX = StorageKeys.legacySavePrefix;      // Depuis StorageConstants
  static const String BACKUP_PREFIX = StorageKeys.legacyBackupPrefix;   // Depuis StorageConstants
  static const String CURRENT_SAVE_FORMAT_VERSION = '2.0';  // Depuis StorageConstants
  static const int MAX_BACKUPS = 3;                        // Depuis StorageConstants
  static const String BACKUP_DELIMITER = StorageKeys.backupDelimiter;        // Depuis StorageConstants
  // Rétention backups (Phase 4)
  static const int BACKUP_RETENTION_MAX = 10;              // N = 10 backups par enterpriseId
  static const Duration BACKUP_RETENTION_TTL = Duration(days: 30); // TTL = 30 jours
  // Limite d'entreprises (Phase 1.3)
  static const int MAX_WORLDS = 10;                        // Nombre maximum d'entreprises créables par utilisateur
  static const int MAX_STORAGE_SIZE = 50 * 1024 * 1024;    // Depuis AutoSaveService
  static const Duration MAX_SAVE_AGE = Duration(days: 30); // Depuis AutoSaveService
  static const int MAX_TOTAL_SAVES = 10;                   // Depuis AutoSaveService
  static const int MAX_FAILED_ATTEMPTS = 3;                // Depuis AutoSaveService
  static const Duration CLEANUP_INTERVAL = Duration(hours: 24); // Depuis AutoSaveService
  //======================================================================
  static const Duration AUTO_SAVE_INTERVAL = Duration(minutes: 5);    // Unifié depuis AutoSaveService
  static const Duration MAINTENANCE_INTERVAL = Duration(minutes: 5);  // Unifié depuis GameState
  static const Duration MARKET_UPDATE_INTERVAL = Duration(seconds: 10); // Unifié depuis GameState
  
  //======================================================================
  // SECTION: MARCHÉ ET VENTE
  //======================================================================

  // --- Marché Mondial (nouveau système) ---
  static const double WORLD_BASE_DEMAND = 35.0;           // Demande mondiale de base (trombones/s)
  // ignore: constant_identifier_names
  static const double SALES_GROWTH_PER_LEVEL = 1.10;      // Chaque niveau : +10 % de demande sur le précédent
  static const double WORLD_DEMAND_MIN_FACTOR = 0.7;      // Facteur minimum du cycle économique
  static const double WORLD_DEMAND_CYCLE_SECONDS = 300.0; // Durée du cycle économique (5 min)
  static const double COMPETITOR_BASE_PRICE = 0.30;       // Prix concurrent de base
  static const double COMPETITOR_PRICE_AMPLITUDE = 0.20;  // Amplitude de variation ±20%
  static const double COMPETITOR_PRICE_CYCLE_SECONDS = 360.0; // Durée du cycle concurrent (6 min)
  static const double COMPETITOR_PRICE_NOISE = 0.03;      // Bruit aléatoire ±3% par tick
  static const double MARKET_SHARE_MIN = 0.02;            // Part de marché minimum (joueur très cher)
  static const double MARKET_SHARE_NEUTRAL = 0.20;        // Part de marché au prix neutre
  static const double MARKET_SHARE_MAX = 0.70;            // Part de marché maximum (joueur très compétitif)
  static const double MARKET_SATURATION_THRESHOLD = 0.45; // Début de la saturation de demande
  static const double MARKET_SATURATION_MAX_PENALTY = 0.30; // Pénalité max à part de marché maximale
  static const double MARKETING_BOOST_PER_LEVEL = 0.15;   // Boost de demande par niveau de marketing
  static const int MAX_SALES_HISTORY = 10;                // Nombre maximal d'entrées dans l'historique des ventes

  // --- Anciens paramètres de saturation (conservés pour compatibilité JSON) ---
  static const double SATURATION_DECAY_RATE = 0.0;        // Désactivé — remplacé par part de marché
  static const double SATURATION_IMPACT_PER_SALE = 0.0;   // Désactivé
  static const double MIN_MARKET_SATURATION = 1.0;        // Neutralisé
  static const double DEFAULT_MARKET_SATURATION = 1.0;    // Neutralisé
  static const double BASE_DEMAND = WORLD_BASE_DEMAND;    // Alias pour compatibilité
  static const double MAX_PRICE_THRESHOLD = 0.50;         // Conservé pour compatibilité (prix max slider)
  // Ces constantes sont déjà définies dans la section "DURÉES ET INTERVALLES DE TEMPS" ci-dessus
  // static const Duration PRODUCTION_INTERVAL = Duration(seconds: 1);
  // static const Duration METAL_PRICE_UPDATE_INTERVAL = Duration(seconds: 6);
  // static const Duration EVENT_MAX_AGE = Duration(days: 1);
  // static const Duration GAME_LOOP_INTERVAL = Duration(milliseconds: 100);

  //======================================================================
  // SECTION: CONSTANTES DE BASE ET RESSOURCES
  //======================================================================
  static const double INITIAL_METAL = 100.0;
  static const double INITIAL_MONEY = 0.0;
  static const double INITIAL_PRICE = 0.25;
  static const double METAL_PER_PAPERCLIP = 0.1;
  static const double METAL_PACK_AMOUNT = 100.0; // Plus petit lot de métal
  // ignore: constant_identifier_names
  static const double METAL_PACK_STORAGE_SHARE = 0.10; // Un lot suit la place : dix achats la remplissent
  // ignore: constant_identifier_names
  static const double STORAGE_PER_AUTOCLIPPER = 3000.0; // Place gagnée avec chaque automate
  static const double METAL_EFFICIENCY_BASE = 1.0;
  static const double METAL_EFFICIENCY_INCREMENT = 0.1;
  static const double INITIAL_STORAGE_CAPACITY = 1000.0;
  static const double BASE_EFFICIENCY = 1.0;
  static const double RESOURCE_DECAY_RATE = 0.01;
  
  // Maintenance et stockage des ressources
  static const double STORAGE_MAINTENANCE_RATE = 0.01;  // Unifié depuis GameStateResource
  static const double MIN_METAL_CONSUMPTION = 0.1;      // Unifié depuis GameStateResource
  
  // Ces constantes sont déjà définies ailleurs dans le fichier
  static const double MAINTENANCE_EFFICIENCY_MULTIPLIER = 0.1;
  static const double EFFICIENCY_MAX_REDUCTION = 0.85;
  static const double EFFICIENCY_UPGRADE_BASE = 45.0;
  static const double EFFICIENCY_UPGRADE_MULTIPLIER = 0.1;

  //======================================================================
  // SECTION: MÉTAL DE LA TERRE
  //======================================================================
  static const double INITIAL_MARKET_METAL = 10000000.0;
  //======================================================================
  // SECTION: COÛTS ET LIMITES DU JEU
  //======================================================================
  // Coûts de production et limites
  static const double BASE_AUTOCLIPPER_COST = 45.0;
  static const double MIN_PRICE = 0.01;
  static const double MAX_PRICE = 0.50;

  // Constantes de métal définies plus haut :
  // - METAL_PER_PAPERCLIP = 0.1
  // - METAL_PACK_AMOUNT = 10.0
  // - METAL_EFFICIENCY_BASE = 1.0
  // - METAL_EFFICIENCY_INCREMENT = 0.1
  static const double AUTOCLIPPER_COST_MULTIPLIER = 1.15; // Multiplicateur de coût pour les autoclippers
  static const double STORAGE_UPGRADE_MULTIPLIER = 0.5; // Multiplicateur pour l'amélioration de stockage
  static const double QUALITY_UPGRADE_BASE = 0.1; // Amélioration de base de la qualité
  static const double AUTOMATION_DISCOUNT_BASE = 0.1; // Réduction de base pour l'automatisation
  static const double STORAGE_MULTIPLIER = 1.2; // Multiplicateur pour l'amélioration de stockage
  static const double BASE_AUTOCLIPPER_PRODUCTION = 1.0; // Production de base des autoclippers
  static const int MAX_EFFICIENCY_LEVEL = 10; // Niveau maximal d'efficacité
  
  // Améliorations Marché
  static const double MARKETING_UPGRADE_BONUS = 0.15; // +15% de demande par niveau de marketing (en plus du boost de base si utilisé)
  static const double REPUTATION_BONUS_PER_LEVEL = 0.10; // +10% de réputation par niveau
  static const double REPUTATION_BONUS_CAP = 0.5;        // +50% max
  static const double VOLATILITY_REDUCTION_PER_LEVEL = 0.08; // -8% d'impact de volatilité par niveau
  static const double VOLATILITY_REDUCTION_CAP = 0.5;        // -50% max
  static const double METAL_DISCOUNT_PER_LEVEL = 0.04;  // -4% sur le prix d'achat du métal par niveau
  static const double METAL_DISCOUNT_CAP = 0.2;         // -20% max
  
  // Prix du métal sur le marché
  static const double MIN_METAL_PRICE = 0.10; // Prix minimum du métal
  static const double MAX_METAL_PRICE = 0.50; // Prix maximum du métal
  // Achat automatique et agent acheteur : sous cette part de la place, ils achètent.
  // ignore: constant_identifier_names
  static const double METAL_AUTO_BUY_STOCK_SHARE = 0.30;

  // Niveaux de déblocage
  // Niveaux d'ouverture : source unique, à régler ici (LevelSystem, annonces,
  // écran Production et onglets lisent ces valeurs).
  // ignore: constant_identifier_names
  static const int METAL_PURCHASE_UNLOCK_LEVEL = 2;
  // ignore: constant_identifier_names
  static const int AUTOCLIPPERS_UNLOCK_LEVEL = 3;
  static const int MARKET_UNLOCK_LEVEL = 5; // Onglet Marché
  static const int UPGRADES_UNLOCK_LEVEL = 7; // Onglet Améliorations
  
  // Expérience demandée : 100 + 50 par niveau, multipliée à chaque niveau par
  // EARLY_GROWTH jusqu'aux Améliorations, puis par LEVEL_XP_GROWTH.
  // ignore: constant_identifier_names
  static const double LEVEL_XP_EARLY_GROWTH = 1.6;
  // ignore: constant_identifier_names
  static const double LEVEL_XP_GROWTH = 1.35;
  // ignore: constant_identifier_names
  static const double PRODUCTION_BONUS_PER_LEVEL = 0.05;

  /// Points gagnés en atteignant ces niveaux, à chaque partie.
  // ignore: constant_identifier_names
  static const Map<int, ({int innovation, int quantum})> LEVEL_REWARDS = {
    UPGRADES_UNLOCK_LEVEL: (innovation: 15, quantum: 10),
    12: (innovation: 10, quantum: 5),
    18: (innovation: 15, quantum: 10),
    24: (innovation: 15, quantum: 10),
    30: (innovation: 20, quantum: 15),
  };

  // Nouvelle version : quantum et points d'innovation gagnés en recommençant.
  // « ORDER » : gagné à chaque fois que le total est multiplié par dix.
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_BASE = 20.0;
  // ignore: constant_identifier_names
  static const double RESET_CLIPS_THRESHOLD = 1000000.0;
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_PER_CLIPS_ORDER = 15.0;
  // ignore: constant_identifier_names
  static const double RESET_MONEY_THRESHOLD = 10000.0;
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_PER_MONEY_ORDER = 8.0;
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_PER_AUTOCLIPPER = 0.2;
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_PER_LEVEL = 0.5;
  // ignore: constant_identifier_names
  static const double RESET_FIRST_BONUS = 1.5;
  // ignore: constant_identifier_names
  static const double RESET_QUANTUM_MAX = 500.0;
  // ignore: constant_identifier_names
  static const double RESET_INNOVATION_BASE = 10.0;
  // ignore: constant_identifier_names
  static const double RESET_INNOVATION_PER_RESEARCH = 2.0;
  // ignore: constant_identifier_names
  static const double RESET_INNOVATION_PER_LEVEL = 0.5;
  // ignore: constant_identifier_names
  static const double RESET_INNOVATION_PER_QUANTUM = 0.1;
  // ignore: constant_identifier_names
  static const double RESET_INNOVATION_MAX = 100.0;

  // Joueurs d'avant la refonte : leur ancienne partie est comptée comme un
  // recommencement. L'ancien monde avait 125 fois moins de métal et ses niveaux
  // montaient 5 fois plus vite ; ramenée à l'échelle du nouveau jeu, une ancienne
  // partie complète vaut une nouvelle partie complète.
  // ignore: constant_identifier_names
  static const double OLD_GAME_SCALE = 125.0;
  // ignore: constant_identifier_names
  static const double OLD_GAME_LEVEL_SCALE = 0.2;

  /// Minimum pour tous : débloquer l'agent acheteur (15 points) et le mettre
  /// plusieurs fois au travail (5 quantum).
  // ignore: constant_identifier_names
  static const int OLD_GAME_MIN_QUANTUM = 30;
  // ignore: constant_identifier_names
  static const int OLD_GAME_MIN_INNOVATION = 15;

  // Recherches permanentes achetables plusieurs fois : c'est là que servent les
  // points gagnés d'une partie à l'autre. Chaque achat coûte plus que le précédent.
  // ignore: constant_identifier_names
  static const int HERITAGE_LEVELS = 10;
  // ignore: constant_identifier_names
  static const int HERITAGE_BASE_COST = 200;
  // ignore: constant_identifier_names
  static const int HERITAGE_COST_STEP = 10;
  // ignore: constant_identifier_names
  static const double HERITAGE_BONUS = 0.10;

  // Marché et progression (DEFAULT_MARKET_SATURATION défini dans la section MARCHÉ ET VENTE)
  static const double BASE_DIFFICULTY = 1.0; // Difficulté de base
  static const double WARNING_THRESHOLD = 30.0; // Seuil d'avertissement pour les ressources
  static const double CRITICAL_THRESHOLD = 10.0; // Seuil critique pour les ressources
  static const double GLOBAL_PROGRESS_TARGET = 100000.0; // Objectif global de progression

  //======================================================================
  // SECTION: AMÉLIORATIONS ET BONUS
  //======================================================================
  static const double SPEED_BONUS_PER_LEVEL = 0.2; // Bonus de vitesse par niveau
  static const double BULK_BONUS_PER_LEVEL = 0.35; // Bonus de quantité par niveau
  
  // Facteurs de réputation
  static const double REPUTATION_DECAY_RATE = 0.95;
  static const double REPUTATION_GROWTH_RATE = 1.01;
  static const double REPUTATION_PENALTY_RATE = 0.95;
  static const double REPUTATION_BONUS_RATE = 1.01;
  static const double MAX_REPUTATION = 2.0;
  static const double MIN_REPUTATION = 0.1;
  
  // Prix optimaux
  static const double OPTIMAL_PRICE_LOW = 0.25;
  static const double OPTIMAL_PRICE_HIGH = 0.35;
  // Durée déjà définie plus haut
  static const Duration PRODUCTION_INTERVAL = Duration(seconds: 1);
  static const Duration METAL_PRICE_UPDATE_INTERVAL = Duration(seconds: 6);
  static const Duration EVENT_MAX_AGE = Duration(days: 1);
  static const Duration OFFLINE_MAX_DURATION = Duration(hours: 12);
  /// Pas de calcul d'une absence.
  // ignore: constant_identifier_names
  static const double OFFLINE_STEP_SECONDS = 10.0;
  static const Duration GAME_LOOP_INTERVAL = Duration(milliseconds: 100);
  static const double TICKS_PER_SECOND = 10.0; // 1000ms / 100ms
  static const double BASE_PRODUCTION_PER_SECOND = 1.0; // 1 trombone par seconde
  static const double BASE_PRODUCTION_PER_TICK = BASE_PRODUCTION_PER_SECOND / TICKS_PER_SECOND; // 0.1 par tick
  // Limites système
  static const int MAX_STORED_EVENTS = 100;
  static const double MIN_MARKET_SATURATION_LEGACY = 50.0; // Renommé pour éviter le conflit avec la nouvelle constante
  static const double MAX_MARKET_SATURATION = 150.0;
  static const double COMPETITION_PRICE_VARIATION = 0.2;

  // Constantes pour les améliorations
  // STORAGE_UPGRADE_MULTIPLIER déjà défini plus haut (valeur 0.5)
  // EFFICIENCY_UPGRADE_MULTIPLIER déjà défini plus haut (valeur 0.1)
  // EFFICIENCY_UPGRADE_BASE déjà défini plus haut
  static const double BULK_UPGRADE_BASE = 0.25;            
  static const double MARKETING_UPGRADE_BASE = 0.1;        
  // QUALITY_UPGRADE_BASE déjà défini plus haut
  static const double SPEED_UPGRADE_BASE = 0.2;            
  // AUTOMATION_DISCOUNT_BASE déjà défini plus haut (valeur 0.05)

  // Niveaux maximum des améliorations
  static const int MAX_STORAGE_LEVEL = 20;
  // MAX_EFFICIENCY_LEVEL déjà défini plus haut
  static const int MAX_BULK_LEVEL = 20;
  static const int MAX_MARKETING_LEVEL = 20;

  // Bonus quotidiens
  static const double DAILY_BONUS_AMOUNT = 10.0;
  // REPUTATION_BONUS_RATE déjà défini plus haut
  
  //======================================================================
  // SECTION: AGENTS
  //======================================================================
  // ignore: constant_identifier_names
  static const int AGENT_COST_QUANTUM = 5;
  // ignore: constant_identifier_names
  static const int AGENT_DURATION_HOURS = 8;
  // ignore: constant_identifier_names
  static const double AGENT_PRODUCTION_BONUS = 0.25;
  // Minutes entre deux actions, avant formation
  // ignore: constant_identifier_names
  static const int AGENT_MARKET_INTERVAL = 5;
  // ignore: constant_identifier_names
  static const int AGENT_METAL_INTERVAL = 10;
  // ignore: constant_identifier_names
  static const int AGENT_INNOVATION_INTERVAL = 60;
  // ignore: constant_identifier_names
  static const int AGENT_QUANTUM_INTERVAL = 60;

  //======================================================================
  // SECTION: PRIX DES RECHERCHES
  //======================================================================
  /// En euros. Les recherches absentes d'ici se paient seulement en points.
  // ignore: constant_identifier_names
  static const Map<String, int> RESEARCH_MONEY_COST = {
    // Production
    'prod_efficiency_1': 500,
    'prod_speed_1': 500,
    'prod_bulk': 5000,
    'prod_efficiency_2': 10000,
    'prod_speed_2': 10000,
    'prod_mass': 150000,
    'prod_precise': 150000,
    // Marché
    'market_reputation': 100,
    'market_marketing_1': 1500,
    'market_quality_1': 1500,
    'market_research': 8000,
    'market_marketing_2': 25000,
    'market_quality_2': 25000,
    'market_domination': 200000,
    'market_niche': 200000,
    // Métal
    'resource_storage_1': 600,
    'resource_procurement_1': 4000,
    'resource_auto_buy': 20000,
    'resource_storage_2': 40000,
    'resource_procurement_2': 40000,
    // Permanentes
    'innovation_catalyst': 2000,
    'agent_slot_2': 10000,
    'autoclipper_discount': 15000,
    'innovation_bonus_1': 20000,
    'innovation_mastery': 50000,
    'offline_production': 60000,
    'reset_bonus_1': 100000,
    'innovation_bonus_2': 100000,
    'meta_researcher': 100000,
    'agent_slot_3': 150000,
    'reset_bonus_2': 500000,
    'agent_slot_4': 600000,
  };

  //======================================================================
  // SECTION: MÉTHODES D'UTILITAIRES
  //======================================================================
  
}

/// Énumérations de jeu
enum ProgressionPath {
  PRODUCTION,
  MARKETING,
  EFFICIENCY,
  INNOVATION
}

enum ExperienceType {
  GENERAL,
  PRODUCTION,
  SALE,
  UPGRADE,
  DAILY_BONUS,
  COMBO_BONUS
}

enum MissionType {
  PRODUCE_PAPERCLIPS,
  SELL_PAPERCLIPS,
  BUY_AUTOCLIPPERS,
  UPGRADE_PURCHASE,
  EARN_MONEY
}

enum MarketEvent {
  PRICE_WAR,
  DEMAND_SPIKE,
  MARKET_CRASH,
  QUALITY_CONCERNS
}

enum EventType {
  LEVEL_UP,
  MARKET_CHANGE,
  RESOURCE_DEPLETION,
  UPGRADE_AVAILABLE,
  SPECIAL_ACHIEVEMENT,
  XP_BOOST,
  INFO,
  CRISIS_MODE,
  UI_CHANGE,
  SYSTEM,
}

enum EventImportance {
  LOW(0),
  MEDIUM(1),
  HIGH(2),
  CRITICAL(3);

  final int value;
  const EventImportance(this.value);

  bool operator >=(EventImportance other) {
    return value >= other.value;
  }
}

enum UnlockableFeature {
  MANUAL_PRODUCTION,
  METAL_PURCHASE,
  MARKET_SALES,
  MARKET_SCREEN,
  AUTOCLIPPERS,
  UPGRADES,
}

/// Classes de configuration
class PathOption {
  final ProgressionPath path;
  final double probability;

  PathOption(this.path, this.probability);
}

class LevelUnlock {
  final String description;
  final List<String> unlockedFeatures;
  final List<PathOption>? pathOptions;
  final double initialExperienceRequirement;

  LevelUnlock({
    required this.description,
    this.unlockedFeatures = const [],
    this.pathOptions,
    required this.initialExperienceRequirement
  });
}
