// lib/models/progression_system.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math' show pow, max, min, log, ln10;
import 'package:paperclip2/utils/logger.dart';
import 'package:paperclip2/constants/game_config.dart';
import '../services/xp/xp_config.dart';
import 'package:paperclip2/domain/events/domain_event.dart';
import 'package:paperclip2/domain/events/domain_event_type.dart';
import 'package:paperclip2/domain/ports/domain_event_sink.dart';
import 'package:paperclip2/domain/ports/no_op_domain_event_sink.dart';

class UnlockDetails {
  final String name;
  final String description;
  final String howToUse;
  final List<String> benefits;
  final List<String> tips;
  final IconData icon;

  UnlockDetails({
    required this.name,
    required this.description,
    required this.howToUse,
    required this.benefits,
    required this.tips,
    required this.icon,
  });
}

/// Système de bonus de progression
class ProgressionBonus {
  static double calculateLevelBonus(int level) {
    if (level < 15) {
      return 1.0 + (level * 0.03);  // Bonus plus progressif
    } else if (level < 25) {
      return 1.45 + ((level - 15) * 0.04);
    } else if (level < 35) {
      return 1.85 + ((level - 25) * 0.05);
    } else {
      return 2.35 + ((level - 35) * 0.03);
    }
  }

  static double getMilestoneBonus(int level) {
    Map<int, double> milestones = {
      5: 1.1,   // Premier palier important
      10: 1.2,  // Accès au marché
      15: 1.3,  // Maîtrise de la production
      25: 1.4,  // Maîtrise commerciale
      35: 1.5,  // Excellence industrielle
    };
    return milestones[level] ?? 1.0;
  }

  static double getTotalBonus(int level) {
    return calculateLevelBonus(level) * getMilestoneBonus(level);
  }
}

/// Système de combo XP
class XPComboSystem {
  int _comboCount = 0;
  Timer? _comboTimer;

  int get comboCount => _comboCount;
  int get currentCombo => _comboCount;
  set currentCombo(int value) => _comboCount = value;
  
  double _comboMultiplierValue = 1.0;
  double get comboMultiplier => _comboMultiplierValue;
  set comboMultiplier(double value) => _comboMultiplierValue = value;

  void setComboCount(int count) {
    _comboCount = count;
  }

  double getComboMultiplier() {
    return 1.0 + (_comboCount * XPConfig.COMBO_INCREMENT);
  }

  void incrementCombo() {
    _comboCount = (_comboCount + 1).clamp(0, XPConfig.COMBO_MAX);
    _resetComboTimer();
  }

  void _resetComboTimer() {
    _comboTimer?.cancel();
    _comboTimer = Timer(const Duration(seconds: 5), () {
      _comboCount = 0;
    });
  }

  void dispose() {
    _comboTimer?.cancel();
  }
}

/// Système de bonus quotidien
class DailyXPBonus {
  bool _claimed = false;
  Timer? _resetTimer;
  DateTime? _lastClaimDate;
  int _streakDays = 0;

  bool get claimed => _claimed;
  bool get hasClaimedToday => _claimed;
  set hasClaimedToday(bool value) => _claimed = value;
  
  DateTime? get lastClaimDate => _lastClaimDate;
  set lastClaimDate(DateTime? date) => _lastClaimDate = date;
  
  int get streakDays => _streakDays;
  set streakDays(int days) => _streakDays = days;

  void setClaimed(bool value) {
    _claimed = value;
    if (value) {
      _scheduleReset();
    }
  }

  void _scheduleReset() {
    _resetTimer?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final timeUntilMidnight = tomorrow.difference(now);

    _resetTimer = Timer(timeUntilMidnight, () {
      _claimed = false;
    });
  }

  void dispose() {
    _resetTimer?.cancel();
  }
}

/// Système de niveaux
class LevelSystem with ChangeNotifier {
  double _experience = 0;
  int _level = 1;
  ProgressionPath _currentPath = ProgressionPath.PRODUCTION;
  final GameFeatureUnlocker _featureUnlocker = GameFeatureUnlocker();
  final XPComboSystem comboSystem = XPComboSystem();
  final DailyXPBonus dailyBonus = DailyXPBonus();
  DomainEventSink _eventSink = const NoOpDomainEventSink();
  double _xpMultiplier = 1.0;
  double _xpBoostSeconds = 0;
  Map<ProgressionPath, double> _pathProgress = {};
  Map<String, bool> _unlockedMilestones = {};

  int? _pendingPathChoiceLevel;
  List<PathOption>? _pendingPathOptions;

  Function(int level, List<UnlockableFeature> newFeatures)? onLevelUp;
  Function(int level, List<PathOption> options)? onPathChoiceRequired;

  void setDomainEventSink(DomainEventSink sink) {
    _eventSink = sink;
  }

  // Getters
  double get experience => _experience;
  int get level => _level;
  int get currentLevel => _level;

  double get currentComboMultiplier => comboSystem.getComboMultiplier();
  double get totalXpMultiplier => _xpMultiplier * currentComboMultiplier;
  double get productionMultiplier => 1.0 + (level * GameConstants.PRODUCTION_BONUS_PER_LEVEL);
  double get salesMultiplier =>
      pow(GameConstants.SALES_GROWTH_PER_LEVEL, level - 1).toDouble();
  double get storageMultiplier => 1.0 + (level - 1) * GameConstants.STORAGE_BONUS_PER_LEVEL;

  /// Temps restant du bonus d'expérience ; zéro s'il n'y en a pas.
  Duration get xpBoostLeft =>
      _xpMultiplier > 1 ? Duration(seconds: _xpBoostSeconds.ceil()) : Duration.zero;

  double get experienceForNextLevel => calculateExperienceRequirement(_level + 1);
  double get experienceProgress => _experience / experienceForNextLevel;
  final Map<int, LevelUnlock> _levelUnlocks = {
    // Phase d'Introduction
    1: LevelUnlock(
        description: "Début de l'aventure - Production manuelle",
        unlockedFeatures: ['manual_production'],
        initialExperienceRequirement: 155
    ),
    2: LevelUnlock(
        description: "Gestion des ressources - Achat de métal",
        unlockedFeatures: ['metal_purchase'],
        pathOptions: [
          PathOption(ProgressionPath.PRODUCTION, 0.3),
          PathOption(ProgressionPath.EFFICIENCY, 0.2)
        ],
        initialExperienceRequirement: 205
    ),
    3: LevelUnlock(
        description: "Automatisation - Premier automate",
        unlockedFeatures: ['first_autoclipper'],
        pathOptions: [
          PathOption(ProgressionPath.PRODUCTION, 0.4),
          PathOption(ProgressionPath.EFFICIENCY, 0.3)
        ],
        initialExperienceRequirement: 260
    ),
    5: LevelUnlock(
        description: "Interface du marché débloquée",
        unlockedFeatures: ['market_screen'],
        pathOptions: [
          PathOption(ProgressionPath.EFFICIENCY, 0.4),
          PathOption(ProgressionPath.INNOVATION, 0.3)
        ],
        initialExperienceRequirement: 366
    ),
    7: LevelUnlock(
        description: "Améliorations débloquées : recherches et agents",
        unlockedFeatures: ['upgrades'],
        pathOptions: [
          PathOption(ProgressionPath.MARKETING, 0.5),
          PathOption(ProgressionPath.EFFICIENCY, 0.3)
        ],
        initialExperienceRequirement: 520
    ),
    15: LevelUnlock(
        description: "Optimisation de la production",
        unlockedFeatures: ['production_mastery'],
        pathOptions: [
          PathOption(ProgressionPath.PRODUCTION, 0.5),
          PathOption(ProgressionPath.EFFICIENCY, 0.5)
        ],
        initialExperienceRequirement: 1050
    ),
    25: LevelUnlock(
        description: "Maîtrise commerciale",
        unlockedFeatures: ['market_mastery'],
        pathOptions: [
          PathOption(ProgressionPath.MARKETING, 0.7),
          PathOption(ProgressionPath.INNOVATION, 0.6)
        ],
        initialExperienceRequirement: 1892
    ),
    35: LevelUnlock(
        description: "Excellence industrielle",
        unlockedFeatures: ['industry_mastery'],
        pathOptions: [
          PathOption(ProgressionPath.INNOVATION, 0.8),
          PathOption(ProgressionPath.EFFICIENCY, 0.7)
        ],
        initialExperienceRequirement: 3751
    )
  };

  // Ajoute de l'expérience au joueur - méthode principale
  void addExperience(double amount, [ExperienceType type = ExperienceType.GENERAL]) {
    // Vérifie que le montant est positif
    if (amount <= 0) return;
    
    if (kDebugMode) { appLogger.debug('[STATE] Gaining experience: '+amount.toString()+' (type: '+type.toString()+')'); }
    
    // Applique les multiplicateurs
    double baseAmount = amount * totalXpMultiplier;
    final double levelScale = 1.0 + ((_level - 1) * 0.04);
    double adjustedAmount = baseAmount / levelScale;
    
    // Bonus pour les bas niveaux
    if (_level < 35) {
      adjustedAmount *= 1.1;
    }
    
    // Ajout d'un bonus supplémentaire si l'activité correspond au chemin de progression actuel
    adjustedAmount *= _currentPathBonusMultiplier(type);

    // Tracking de progression par chemin (en XP ajustée).
    final path = _mapExperienceTypeToPath(type);
    _pathProgress[path] = (_pathProgress[path] ?? 0.0) + adjustedAmount;
    _checkPathMilestones(path);
    
    if (kDebugMode) { appLogger.debug('[STATE] Adjusted experience: '+adjustedAmount.toString()); }
    
    // Ajout de l'expérience avec un minimum garanti
    _experience += max(adjustedAmount, 0.05);
    
    if (kDebugMode) { appLogger.debug('[STATE] Current experience: '+_experience.toString()); }
    if (kDebugMode) { appLogger.debug('[STATE] Experience for next level: '+calculateExperienceRequirement(_level + 1).toString()); }
    
    // Met à jour le combo si applicable
    if (type != ExperienceType.DAILY_BONUS && type != ExperienceType.COMBO_BONUS) {
      comboSystem.incrementCombo();
    }
    
    // Vérifie si le joueur peut monter de niveau
    _checkLevelUp();
    
    // Notifie les écouteurs
    notifyListeners();
  }

  // Vérifie si le type d'expérience correspond au chemin de progression
  bool _experienceTypeMatchesPath(ExperienceType type, ProgressionPath path) {
    switch (path) {
      case ProgressionPath.PRODUCTION:
        return type == ExperienceType.PRODUCTION;
      case ProgressionPath.MARKETING:
        return type == ExperienceType.SALE;
      case ProgressionPath.EFFICIENCY:
        return type == ExperienceType.GENERAL || type == ExperienceType.DAILY_BONUS;
      case ProgressionPath.INNOVATION:
        return type == ExperienceType.UPGRADE || type == ExperienceType.COMBO_BONUS;
      default:
        return false;
    }
  }

  ProgressionPath _mapExperienceTypeToPath(ExperienceType type) {
    switch (type) {
      case ExperienceType.PRODUCTION:
        return ProgressionPath.PRODUCTION;
      case ExperienceType.SALE:
        return ProgressionPath.MARKETING;
      case ExperienceType.UPGRADE:
      case ExperienceType.COMBO_BONUS:
        return ProgressionPath.INNOVATION;
      case ExperienceType.GENERAL:
      case ExperienceType.DAILY_BONUS:
      default:
        return ProgressionPath.EFFICIENCY;
    }
  }

  int _countUnlockedMilestonesForPath(ProgressionPath path) {
    final prefix = '${path.index}_';
    return _unlockedMilestones.keys.where((k) => k.startsWith(prefix)).length;
  }

  String _pathLabel(ProgressionPath path) => switch (path) {
        ProgressionPath.PRODUCTION => 'Production',
        ProgressionPath.MARKETING => 'Ventes',
        ProgressionPath.EFFICIENCY => 'Achats',
        ProgressionPath.INNOVATION => 'Recherches',
      };

  void _checkPathMilestones(ProgressionPath path) {
    const thresholds = <double>[250.0, 1000.0, 3000.0];
    final progress = _pathProgress[path] ?? 0.0;

    for (var i = 0; i < thresholds.length; i++) {
      final key = '${path.index}_$i';
      if (progress >= thresholds[i] && _unlockedMilestones[key] != true) {
        _unlockedMilestones[key] = true;
        _eventSink.publish(
          DomainEvent(
            type: DomainEventType.milestoneUnlocked,
            data: <String, Object?>{
              'title': 'Palier de progression atteint !',
              'description': '${_pathLabel(path)} : palier ${i + 1}',
              'path': path.index,
              'tier': i + 1,
            },
          ),
        );
      }
    }
  }

  double _currentPathBonusMultiplier(ExperienceType type) {
    if (!_experienceTypeMatchesPath(type, _currentPath)) {
      return 1.0;
    }

    // Bonus de base du chemin + bonus par milestone débloqué sur ce chemin.
    final milestoneBonus = 0.05 * _countUnlockedMilestonesForPath(_currentPath);
    return 1.2 + milestoneBonus;
  }

  static UnlockDetails getUnlockDetails(UnlockableFeature feature) {
    switch (feature) {
      case UnlockableFeature.MANUAL_PRODUCTION:
        return UnlockDetails(
          name: 'Production manuelle',
          description: 'Lance ton empire de trombones en produisant à la main !',
          howToUse: '''
1. Touche « Produire » dans l'onglet Production
2. Chaque clic transforme du métal en trombone
3. Surveille ton stock de métal pour une production continue''',
          benefits: [
            'Production immédiate de trombones',
            'Gain d\'expérience à chaque production',
            'Contrôle total sur la production',
            'Apprentissage des mécaniques de base'
          ],
          tips: [
            'Garde un stock de métal suffisant',
            'Produis régulièrement pour gagner de l\'expérience',
            'Observe l\'évolution de ton efficacité'
          ],
          icon: Icons.touch_app,
        );

      case UnlockableFeature.METAL_PURCHASE:
        return UnlockDetails(
          name: 'Achat de Métal',
          description: 'Achète du métal pour ne jamais arrêter la production !',
          howToUse: '''
1. Ouvre l'onglet Production
2. Touche le bouton d'achat de métal
3. Le prix monte quand le métal se fait rare sur Terre''',
          benefits: [
            'La production ne s\'arrête plus faute de métal'
          ],
          tips: [
            'Garde une réserve de métal'
          ],
          icon: Icons.shopping_cart,
        );

      case UnlockableFeature.MARKET_SALES:
        return UnlockDetails(
          name: 'Ventes sur le Marché',
          description: 'Vends tes trombones sur le marché mondial !',
          howToUse: '''
1. Les trombones se vendent tout seuls
2. Le prix de vente se règle dans l'onglet Marché''',
          benefits: [
            'De l\'argent à chaque trombone vendu'
          ],
          tips: [
            'Un prix plus bas fait vendre plus'
          ],
          icon: Icons.store,
        );

      case UnlockableFeature.MARKET_SCREEN:
        return UnlockDetails(
          name: 'Écran de Marché',
          description: 'Règle ton prix et suis le métal restant sur Terre !',
          howToUse: '''
1. Ouvre l'onglet Marché
2. Règle ton prix de vente
3. Compare avec le prix du concurrent''',
          benefits: [
            'Ventes et gains visibles en direct'
          ],
          tips: [
            'Surveille le prix du concurrent'
          ],
          icon: Icons.analytics,
        );

      case UnlockableFeature.AUTOCLIPPERS:
        return UnlockDetails(
          name: 'Automates',
          description: 'Les automates fabriquent des trombones sans toi !',
          howToUse: '''
1. Ouvre l'onglet Production
2. Touche « Acheter un automate »
3. Surveille ton stock de métal''',
          benefits: [
            'Production automatique continue',
            'Augmentation significative de la production',
            'Libération de temps pour la stratégie',
            'Production même hors ligne'
          ],
          tips: [
            'Surveille leur consommation de métal'
          ],
          icon: Icons.precision_manufacturing,
        );

      case UnlockableFeature.UPGRADES:
        return UnlockDetails(
          name: 'Améliorations',
          description: 'Des recherches pour aller plus loin !',
          howToUse: '''
1. Ouvre l'onglet Améliorations
2. Choisis Marché, Production ou Métal
3. Achète des recherches''',
          benefits: [
            'Production, ventes et stockage améliorés'
          ],
          tips: [
            'Certaines recherches en ferment une autre : lis avant d\'acheter'
          ],
          icon: Icons.upgrade,
        );

      case UnlockableFeature.LAB:
        return UnlockDetails(
          name: 'Labo',
          description: 'Points d\'innovation, quantum et agents',
          howToUse: '''
1. Ouvre l'onglet Labo
2. Débloque un agent avec des points d'innovation
3. Mets-le au travail avec du quantum''',
          benefits: [
            'Des agents travaillent seuls, même en ton absence'
          ],
          tips: [
            'Les recherches permanentes restent d\'une version à l\'autre'
          ],
          icon: Icons.science,
        );

      default:
        throw ArgumentError('Détails de déverrouillage non trouvés pour $feature');
    }
  }

  double calculateExperienceRequirement(int level) {
    final late = max(0, level - GameConstants.UPGRADES_UNLOCK_LEVEL);
    final base = 100.0 + level * 50.0;
    // Le début laisse le temps de découvrir chaque onglet ; ce palier est
    // ensuite rejoint, puis dépassé, par la montée normale.
    final early = min(level, GameConstants.UPGRADES_UNLOCK_LEVEL - 1);
    final xp = max(
      (100.0 + early * 50.0) * pow(GameConstants.LEVEL_XP_EARLY_GROWTH, early - 1),
      base * pow(GameConstants.LEVEL_XP_GROWTH, late),
    );
    // Arrondi à 1 décimale pour plus de clarté
    return double.parse(xp.toStringAsFixed(1));
  }

  // La définition de gainExperience a été déplacée en haut de la classe pour éviter les duplications
  void reset() {
    // Réinitialisation des valeurs de base
    _experience = 0;
    _level = 1;
    _currentPath = ProgressionPath.PRODUCTION;
    _xpMultiplier = 1.0;

    // Réinitialisation des systèmes
    comboSystem.setComboCount(0);
    dailyBonus.setClaimed(false);
    _featureUnlocker.reset();  // Utiliser _featureUnlocker au lieu de featureUnlocker

    dailyBonus.lastClaimDate = null;
    dailyBonus.streakDays = 0;
    _pathProgress = {};
    _unlockedMilestones = {};
    _pendingPathChoiceLevel = null;
    _pendingPathOptions = null;

    // Les abonnements (onLevelUp, onPathChoiceRequired) sont conservés : ils sont
    // branchés une seule fois, à la création de GameState.
    notifyListeners();
  }
  
  /// Reset pour progression (prestige)
  /// 
  /// Réinitialise le niveau et l'XP mais conserve les recherches
  void resetForProgression() {
    _experience = 0;
    _level = 1;
    _currentPath = ProgressionPath.PRODUCTION;
    _xpMultiplier = 1.0;
    
    // Réinitialisation des systèmes
    comboSystem.setComboCount(0);
    dailyBonus.setClaimed(false);
    _featureUnlocker.reset();
    
    notifyListeners();
  }

  void addAutomaticProduction(int amount) {
    double baseXP = 0.15 * amount;
    double bonusXP = ProgressionBonus.getTotalBonus(level);
    addExperience(baseXP * bonusXP, ExperienceType.PRODUCTION);
  }

  /// Ajoute de l'expérience pour la production manuelle de trombones
  void addManualProduction() {
    // Production manuelle = 1 trombone, mais avec un bonus XP plus élevé
    double baseXP = 0.25; // Un peu plus élevé que la production automatique
    double bonusXP = ProgressionBonus.getTotalBonus(level);
    // Incrémenter le compteur de combo
    comboSystem.incrementCombo();
    // Appliquer le multiplicateur de combo
    double comboMultiplier = comboSystem.getComboMultiplier();
    addExperience(baseXP * bonusXP * comboMultiplier, ExperienceType.PRODUCTION);
  }

  void addSale(int quantity, double price) {
    double baseXP = 0.4 * quantity * (1 + (price - 0.25) * 2);
    double bonusXP = ProgressionBonus.getTotalBonus(level);
    addExperience(baseXP * bonusXP, ExperienceType.SALE);
  }

  void addAutoclipperPurchase() {
    addExperience(4, ExperienceType.UPGRADE);
  }

  void addUpgradePurchase(int upgradeLevel) {
    addExperience(2.5 * upgradeLevel, ExperienceType.UPGRADE);
  }

  void applyXPBoost(double multiplier, Duration duration) {
    _xpMultiplier = multiplier;
    _xpBoostSeconds = duration.inSeconds.toDouble();
  }

  /// Temps de jeu écoulé, en jeu comme en absence : fait finir le bonus d'XP.
  void elapse(double seconds) {
    if (_xpBoostSeconds <= 0) return;
    _xpBoostSeconds -= seconds;
    if (_xpBoostSeconds > 0) return;
    _xpMultiplier = 1.0;
    notifyListeners();
  }

  void _checkLevelUp() {
    while (_experience >= calculateExperienceRequirement(_level)) {
      double requiredExperience = calculateExperienceRequirement(_level);

      // Subtract required experience before incrementing level
      _experience -= requiredExperience;
      _level++;

      List<UnlockableFeature> newFeatures =
      _featureUnlocker.getNewlyUnlockedFeatures(_level - 1, _level);


      final unlock = _levelUnlocks[_level];
      final options = unlock?.pathOptions;
      if (options != null && options.isNotEmpty) {
        _pendingPathChoiceLevel = _level;
        _pendingPathOptions = List<PathOption>.from(options);
        onPathChoiceRequired?.call(_level, List<PathOption>.from(options));
      }

      if (onLevelUp != null) {
        onLevelUp!(_level, newFeatures);
      }
    }

    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'experience': _experience,
    'level': _level,
    'currentPath': _currentPath.index,
    'xpMultiplier': _xpMultiplier,
    'comboCount': comboSystem.comboCount,
    'dailyBonusClaimed': dailyBonus.claimed,
    'pathProgress': _pathProgress.map(
      (key, value) => MapEntry(key.index.toString(), value),
    ),
    'unlockedMilestones': _unlockedMilestones,
    'pendingPathChoiceLevel': _pendingPathChoiceLevel,
    'pendingPathOptions': (_pendingPathOptions ?? const <PathOption>[])
        .map((o) => {
              'path': o.path.index,
              'probability': o.probability,
            })
        .toList(),
  };

  void fromJson(Map<String, dynamic> json) {
    try {
      _experience = (json['experience'] as num?)?.toDouble() ?? 0;
      _level = (json['level'] as num?)?.toInt() ?? 1;
      _currentPath = ProgressionPath.values[json['currentPath'] ?? 0];
      // Le bonus d'XP est temporaire et sa minuterie n'est pas sauvegardée :
      // le restaurer le rendrait permanent.
      _xpMultiplier = 1.0;
      comboSystem.setComboCount(json['comboCount'] ?? 0);
      dailyBonus.setClaimed(json['dailyBonusClaimed'] ?? false);

      _pathProgress = {};
      final rawPathProgress = json['pathProgress'];
      if (rawPathProgress is Map) {
        for (final entry in rawPathProgress.entries) {
          final key = int.tryParse(entry.key.toString());
          if (key == null || key < 0 || key >= ProgressionPath.values.length) {
            continue;
          }
          final value = (entry.value as num?)?.toDouble() ?? 0.0;
          _pathProgress[ProgressionPath.values[key]] = value;
        }
      }

      _unlockedMilestones = {};
      final rawMilestones = json['unlockedMilestones'];
      if (rawMilestones is Map) {
        rawMilestones.forEach((k, v) {
          _unlockedMilestones[k.toString()] = v == true;
        });
      }

      _pendingPathChoiceLevel = (json['pendingPathChoiceLevel'] as num?)?.toInt();
      _pendingPathOptions = null;
      final rawPendingOptions = json['pendingPathOptions'];
      if (rawPendingOptions is List) {
        final options = <PathOption>[];
        for (final item in rawPendingOptions) {
          if (item is Map) {
            final pathIndex = (item['path'] as num?)?.toInt();
            if (pathIndex == null || pathIndex < 0 || pathIndex >= ProgressionPath.values.length) {
              continue;
            }
            final probability = (item['probability'] as num?)?.toDouble() ?? 0.0;
            options.add(PathOption(ProgressionPath.values[pathIndex], probability));
          }
        }
        if (options.isNotEmpty) {
          _pendingPathOptions = options;
        }
      }

      _checkLevelUp();
    } catch (e, stack) {
      appLogger.error('[STATE] Error loading level system: '+e.toString(), ctx: {'stack': stack.toString()});
      _resetToDefaults();
    }
    notifyListeners();
  }

  /// Réinitialise les valeurs par défaut
  void _resetToDefaults() {
    _experience = 0;
    _level = 1;
    _currentPath = ProgressionPath.values[0];
    _xpMultiplier = 1.0;
    comboSystem.setComboCount(0);
    dailyBonus.setClaimed(false);
    _pathProgress = {};
    _unlockedMilestones = {};
    _pendingPathChoiceLevel = null;
    _pendingPathOptions = null;
  }

  @override
  void dispose() {
    comboSystem.dispose();
    dailyBonus.dispose();
    super.dispose();
  }
}

/// Niveaux gagnés et ce qu'ils ont donné : ce que montre l'écran de niveau.
@immutable
class LevelUps {
  final int from;
  final int to;
  final double prime;
  final int innovation;
  final int quantum;

  const LevelUps({
    required this.from,
    required this.to,
    required this.prime,
    this.innovation = 0,
    this.quantum = 0,
  });

  /// 10 € au niveau 2, puis ×1,35, avec deux chiffres qui comptent (201 € : 200 €).
  static double primeFor(int level) {
    if (level < 2) return 0;
    if (level == GameConstants.AUTOCLIPPERS_UNLOCK_LEVEL) return GameConstants.BASE_AUTOCLIPPER_COST;
    final exact =
        GameConstants.LEVEL_PRIME_BASE * pow(GameConstants.LEVEL_PRIME_GROWTH, level - 2);
    final unit = pow(10, max(0, (log(exact) / ln10 + 1e-9).floor() - 1));
    return ((exact / unit).round() * unit).toDouble();
  }

  /// Ce qui s'ouvre entre ces deux niveaux, le premier compris.
  static List<UnlockableFeature> featuresBetween(int from, int to) =>
      GameFeatureUnlocker().getNewlyUnlockedFeatures(from - 1, to);

  /// Niveaux dont le message est envoyé : ceux qui ouvrent quelque chose, et le
  /// dernier.
  static List<int> messagesBetween(int from, int to) => [
        for (var level = from; level <= to; level++)
          if (level == to || featuresBetween(level, level).isNotEmpty) level,
      ];

  int get count => to - from + 1;
  List<UnlockableFeature> get features => featuresBetween(from, to);
  List<int> get messages => messagesBetween(from, to);

  /// Ce que ces niveaux ajoutent, en pour cent.
  int get productionGain => (count * GameConstants.PRODUCTION_BONUS_PER_LEVEL * 100).round();
  int get storageGain => (count * GameConstants.STORAGE_BONUS_PER_LEVEL * 100).round();
  int get demandGain => ((pow(GameConstants.SALES_GROWTH_PER_LEVEL, count) - 1) * 100).round();

  /// Avec les niveaux gagnés ensuite.
  LevelUps followedBy(LevelUps next) => LevelUps(
        from: from,
        to: next.to,
        prime: prime + next.prime,
        innovation: innovation + next.innovation,
        quantum: quantum + next.quantum,
      );

  /// Sans les niveaux que le joueur vient de voir ; rien s'il a tout vu.
  LevelUps? without(LevelUps seen) {
    if (seen.to >= to) return null;
    if (seen.from != from) return this;
    return LevelUps(
      from: seen.to + 1,
      to: to,
      prime: prime - seen.prime,
      innovation: innovation - seen.innovation,
      quantum: quantum - seen.quantum,
    );
  }

  /// Toutes les clés, même sans niveau à montrer : en ligne, une clé absente
  /// garderait son ancienne valeur.
  static Map<String, dynamic> toJson(LevelUps? ups) => {
        'from': ups?.from ?? 0,
        'to': ups?.to ?? 0,
        'prime': ups?.prime ?? 0.0,
        'innovation': ups?.innovation ?? 0,
        'quantum': ups?.quantum ?? 0,
      };

  static LevelUps? fromJson(Object? json) {
    if (json is! Map) return null;
    num read(String key) => json[key] is num ? json[key] as num : 0;
    final from = read('from').toInt();
    final to = read('to').toInt();
    if (from < 2 || to < from) return null;
    return LevelUps(
      from: from,
      to: to,
      prime: read('prime').toDouble(),
      innovation: read('innovation').toInt(),
      quantum: read('quantum').toInt(),
    );
  }
}

/// Gestionnaire des fonctionnalités débloquables
class GameFeatureUnlocker {
  // Map pour stocker l'état des fonctionnalités
  final Map<UnlockableFeature, bool> _featureStates = {};

  // Map des niveaux requis pour chaque fonctionnalité
  final Map<UnlockableFeature, int> _featureLevelRequirements = {
    // Phase d'Introduction (1-5)
    UnlockableFeature.MANUAL_PRODUCTION: 1,    // Production de base
    UnlockableFeature.METAL_PURCHASE: GameConstants.METAL_PURCHASE_UNLOCK_LEVEL,
    UnlockableFeature.AUTOCLIPPERS: GameConstants.AUTOCLIPPERS_UNLOCK_LEVEL,
    // Les ventes sont actives dès le niveau 1 (désactivables via l'UI).
    UnlockableFeature.MARKET_SALES: 1,
    UnlockableFeature.MARKET_SCREEN: GameConstants.MARKET_UNLOCK_LEVEL,
    UnlockableFeature.UPGRADES: GameConstants.UPGRADES_UNLOCK_LEVEL,

    // Phase de Développement (6-15)
    UnlockableFeature.LAB: GameConstants.LAB_UNLOCK_LEVEL,
  };
  List<UnlockableFeature> getNewlyUnlockedFeatures(int previousLevel, int newLevel) {
    return _featureLevelRequirements.entries
        .where((entry) =>
    entry.value > previousLevel &&
        entry.value <= newLevel)
        .map((entry) => entry.key)
        .toList();
  }

  void reset() {
    // Réinitialiser tous les états des fonctionnalités
    for (var feature in UnlockableFeature.values) {
      _featureStates[feature] = false;
    }
  }

}
