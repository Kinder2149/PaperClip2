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
  static const String APP_VERSION = '3.1.1';

  /// Lettres accentuées comprises, chiffres, espaces, tirets, points, apostrophes.
  // ignore: non_constant_identifier_names
  static final RegExp ENTERPRISE_NAME_PATTERN =
      RegExp(r"^[\p{L}\p{M}\p{N}\s\-_.'’]+$", unicode: true);

  static const String CURRENT_SAVE_FORMAT_VERSION = '2.0';  // Depuis StorageConstants
  static const String BACKUP_DELIMITER = StorageKeys.backupDelimiter;        // Depuis StorageConstants
  // Rétention backups (Phase 4)
  static const int BACKUP_RETENTION_MAX = 5;               // N = 5 backups par enterpriseId
  static const Duration BACKUP_RETENTION_TTL = Duration(days: 30); // TTL = 30 jours
  static const int MAX_STORAGE_SIZE = 50 * 1024 * 1024;    // Depuis AutoSaveService
  static const int MAX_FAILED_ATTEMPTS = 3;                // Depuis AutoSaveService
  //======================================================================
  static const Duration AUTO_SAVE_INTERVAL = Duration(minutes: 5);    // Unifié depuis AutoSaveService
  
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
  /// Quantités au choix du joueur ; 0 veut dire « Plein ».
  // ignore: constant_identifier_names
  static const List<int> METAL_LOT_CHOICES = [100, 1000, 10000, 0];
  // Secours gratuit quand plus rien n'est possible : 200 trombones, de quoi
  // racheter un lot même au prix du métal le plus haut.
  // ignore: constant_identifier_names
  static const double RESCUE_METAL = 20.0;
  // ignore: constant_identifier_names
  static const double METAL_PACK_STORAGE_SHARE = 0.10; // Un lot suit la place : dix achats la remplissent
  // ignore: constant_identifier_names
  static const double STORAGE_PER_AUTOCLIPPER = 3000.0; // Place gagnée avec chaque automate
  static const double INITIAL_STORAGE_CAPACITY = 1000.0;

  //======================================================================
  // SECTION: MÉTAL DE LA TERRE
  //======================================================================
  // Avec les recherches d'économie de métal (research_manager.dart), c'est ce qui
  // règle la durée d'une partie : passé le premier jour, la production ne monte
  // presque plus et la Terre se vide à vitesse constante.
  static const double INITIAL_MARKET_METAL = 17500000.0;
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
  static const double BASE_AUTOCLIPPER_PRODUCTION = 1.0; // Production de base des autoclippers
  
  static const double REPUTATION_BONUS_PER_LEVEL = 0.10; // +10% de réputation par niveau
  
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
  static const int LAB_UNLOCK_LEVEL = 12; // Onglet Labo
  
  // Expérience demandée : 100 + 50 par niveau, multipliée à chaque niveau par
  // EARLY_GROWTH jusqu'aux Améliorations, puis par LEVEL_XP_GROWTH.
  // ignore: constant_identifier_names
  static const double LEVEL_XP_EARLY_GROWTH = 1.6;
  // ignore: constant_identifier_names
  static const double LEVEL_XP_GROWTH = 1.35;
  // ignore: constant_identifier_names
  static const double PRODUCTION_BONUS_PER_LEVEL = 0.05;
  /// Place pour le métal gagnée à chaque niveau, à partir du deuxième.
  // ignore: constant_identifier_names
  static const double STORAGE_BONUS_PER_LEVEL = 0.05;

  // Prime de niveau : LEVEL_PRIME_BASE au niveau 2, puis LEVEL_PRIME_GROWTH fois
  // plus à chaque niveau. Le niveau 3 donne le prix du premier automate.
  // ignore: constant_identifier_names
  static const double LEVEL_PRIME_BASE = 10.0;
  // ignore: constant_identifier_names
  static const double LEVEL_PRIME_GROWTH = 1.35;

  /// Points gagnés en atteignant ces niveaux, à chaque partie. Aucun avant
  /// l'ouverture du Labo, où ils servent.
  // ignore: constant_identifier_names
  static const Map<int, ({int innovation, int quantum})> LEVEL_REWARDS = {
    LAB_UNLOCK_LEVEL: (innovation: 25, quantum: 15),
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

  /// Production, demande et place pour le métal gagnées à chaque nouvelle version,
  /// sans rien acheter, et multipliées d'une version à l'autre (×1,12 puis ×1,25) :
  /// c'est ce qui rend chaque partie plus rapide que la précédente, même quand
  /// aucune recherche permanente n'a pu être achetée entre-temps.
  // ignore: constant_identifier_names
  static const double VERSION_BONUS = 0.12;

  // Joueurs d'avant la refonte : leur ancienne partie est comptée comme un
  // recommencement. L'ancien monde donnait 125 fois moins de trombones et ses
  // niveaux montaient 5 fois plus vite ; ramenée à l'échelle du nouveau jeu, une ancienne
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
  // Un complément : l'essentiel vient de VERSION_BONUS, versé à tous les joueurs.
  // ignore: constant_identifier_names
  static const int HERITAGE_LEVELS = 10;
  // ignore: constant_identifier_names
  static const int HERITAGE_BASE_COST = 200;
  // ignore: constant_identifier_names
  static const int HERITAGE_COST_STEP = 10;
  // ignore: constant_identifier_names
  static const double HERITAGE_BONUS = 0.06;

  // Événements annoncés par Camille : secondes de jeu entre deux débuts.
  // ignore: constant_identifier_names
  static const int EVENT_MIN_LEVEL = MARKET_UNLOCK_LEVEL;
  // ignore: constant_identifier_names
  static const double EVENT_INTERVAL_MIN = 300.0;
  // ignore: constant_identifier_names
  static const double EVENT_INTERVAL_MAX = 480.0;
  /// Au moins ce temps entre le niveau d'ouverture et le premier.
  // ignore: constant_identifier_names
  static const double EVENT_FIRST_DELAY = 60.0;
  /// Au retour d'une absence, ou quand aucun ne convenait.
  // ignore: constant_identifier_names
  static const double EVENT_RETRY_DELAY = 30.0;

  // Prix optimaux
  static const double OPTIMAL_PRICE_LOW = 0.25;
  static const double OPTIMAL_PRICE_HIGH = 0.35;
  // Durée déjà définie plus haut
  static const Duration PRODUCTION_INTERVAL = Duration(seconds: 1);
  static const Duration OFFLINE_MAX_DURATION = Duration(hours: 12);
  /// Pas de calcul d'une absence.
  // ignore: constant_identifier_names
  static const double OFFLINE_STEP_SECONDS = 10.0;

  // AUTOMATION_DISCOUNT_BASE déjà défini plus haut (valeur 0.05)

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

}

enum UnlockableFeature {
  MANUAL_PRODUCTION,
  METAL_PURCHASE,
  MARKET_SALES,
  MARKET_SCREEN,
  AUTOCLIPPERS,
  UPGRADES,
  LAB,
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
