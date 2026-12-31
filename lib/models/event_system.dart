// lib/models/event_system.dart
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:paperclip2/constants/game_config.dart';
import 'game_state.dart'; // Importer GameState
import 'package:flutter/foundation.dart';
import '../utils/logger.dart';
import 'progression_system.dart';

import 'package:paperclip2/services/notification_storage_service.dart';

/// Définition des priorités de notification
enum NotificationPriority { LOW, MEDIUM, HIGH, CRITICAL }

/// Classe représentant un événement de notification
class NotificationEvent {
  final String id;
  final String title;
  final String description;
  final String? detailedDescription;
  final IconData icon;
  final DateTime timestamp;
  final NotificationPriority priority;
  final Map<String, dynamic>? additionalData;
  final bool canBeSuppressed;
  final Duration? suppressionDuration;
  final EventType? type;
  int occurrences; // Pour compter les occurrences similaires
  String? groupId;

  NotificationEvent({
    required this.title,
    required this.description,
    this.detailedDescription,
    required this.icon,
    DateTime? timestamp,
    this.priority = NotificationPriority.MEDIUM,
    this.additionalData,
    this.canBeSuppressed = true,
    this.suppressionDuration = const Duration(minutes: 5),
    this.type,
    String? groupId,
    this.occurrences = 1,
  }) :
        this.id = '${DateTime.now().millisecondsSinceEpoch}_${title.hashCode}',
        this.timestamp = DateTime.now(),

        this.groupId = groupId ?? '${type}_${title.toLowerCase().replaceAll(' ', '_')}';

  // Méthode pour incrémenter le compteur d'occurrences
  void incrementOccurrences() {
    occurrences++;
  }
  bool isSimilarTo(NotificationEvent other) {
    return groupId == other.groupId;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'detailedDescription': detailedDescription,
    'icon': icon.codePoint,
    'timestamp': timestamp.toIso8601String(),
    'priority': priority.index,
    'additionalData': additionalData,
    'canBeSuppressed': canBeSuppressed,
    'suppressionDuration': suppressionDuration?.inSeconds,
    'occurrences': occurrences,
    'groupId': groupId,
  };

}

/// Classe représentant un événement du jeu
class GameEvent {
  final EventType type;
  final String title;
  final String description;
  final EventImportance importance;
  final DateTime timestamp;
  final Map<String, dynamic> data;

  GameEvent({
    required this.type,
    required this.title,
    required this.description,
    this.importance = EventImportance.LOW,
    Map<String, dynamic>? data,
  })
      : timestamp = DateTime.now(),
        this.data = data ?? {};

  Map<String, dynamic> toJson() =>
      {
        'type': type.index,
        'title': title,
        'description': description,
        'importance': importance.index,
        'timestamp': timestamp.toIso8601String(),
        'data': data,
      };

}

/// Gestionnaire principal des événements
class EventManager extends ChangeNotifier {
  static final EventManager _instance = EventManager._internal();

  // Référence vers GameState pour accéder au nom de la partie
  GameState? _gameState;

  static EventManager get instance => _instance;
  final ValueNotifier<NotificationEvent?> notificationStream = ValueNotifier(null);
  final List<NotificationEvent> _notifications = [];
  final Set<String> _unreadNotificationIds = {};

  final Map<String, DateTime> _lastShownTimes = {};

  static const Duration _minimumInterval = Duration(seconds: 30);
  static const int _maxNotifications = 100;

  // Getter pour le nom de l'entreprise actuelle
  String get _currentGameName => _gameState?.enterpriseName ?? 'default';

  EventManager._internal();

  final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);

  Future<void> addNotification(NotificationEvent newNotification) async {
    // Sauvegarder les notifications importantes avec le nom de la partie
    if (newNotification.priority == NotificationPriority.HIGH ||
        newNotification.priority == NotificationPriority.CRITICAL ||
        newNotification.type == EventType.LEVEL_UP) {
      await NotificationStorageService.saveImportantNotification(newNotification, _currentGameName);
    }

    // Vérifier si une notification similaire a été montrée récemment
    final lastShownTime = _lastShownTimes[newNotification.groupId ?? newNotification.title];
    if (lastShownTime != null &&
        DateTime.now().difference(lastShownTime) < _minimumInterval &&
        newNotification.type != EventType.LEVEL_UP) {  // Ne pas appliquer l'intervalle minimum pour les montées de niveau
      return;
    }

    // Mettre à jour le temps de dernière apparition
    _lastShownTimes[newNotification.groupId ?? newNotification.title] = DateTime.now();

    try {
      // Pour les notifications de niveau, toujours ajouter une nouvelle entrée
      if (newNotification.type == EventType.LEVEL_UP) {
        _notifications.add(newNotification);
        _unreadNotificationIds.add(newNotification.id);
      } else {
        // Pour les autres types, chercher une notification similaire existante
        var existingIndex = _notifications.indexWhere((n) => n.isSimilarTo(newNotification));

        if (existingIndex != -1) {
          // Mettre à jour la notification existante
          var existing = _notifications[existingIndex];
          existing.incrementOccurrences();
          _notifications.removeAt(existingIndex);
          _notifications.add(existing);
        } else {
          // Ajouter la nouvelle notification
          _notifications.add(newNotification);
        }
      }

      // Limiter le nombre de notifications
      if (_notifications.length > _maxNotifications) {
        _notifications.removeRange(0, _notifications.length - _maxNotifications);
      }

      // Marquer comme non lue
      _unreadNotificationIds.add(newNotification.id);
      unreadCount.value = _unreadNotificationIds.length;

      // Mettre à jour le compteur
      notifyListeners();

      // Afficher la notification
      notificationStream.value = newNotification;

      // Programmer la disparition de la notification
      Future.delayed(const Duration(seconds: 3), () {
        if (notificationStream.value?.id == newNotification.id) {
          notificationStream.value = null;
        }
      });

    } catch (e) {
      appLogger.warn('[STATE] Erreur lors de l\'ajout de la notification: '+e.toString());
    }
  }

  void addEvent(EventType type,
      String title, {
        required String description,
        String? detailedDescription,
        required EventImportance importance,
        Map<String, dynamic>? additionalData,
      }) {
    final unlockedFeature = type == EventType.LEVEL_UP
        ? _parseUnlockedFeature(additionalData?['unlockedFeature'])
        : null;
    if (unlockedFeature != null) {
      // Use the method from LevelSystem
      final unlockDetails = LevelSystem.getUnlockDetails(unlockedFeature);

      additionalData = {
        ...?additionalData,
        'Fonctionnalité': unlockDetails.name,
        'Comment utiliser': unlockDetails.howToUse,
        'Avantages': unlockDetails.benefits.join('\n'),
        'Conseils': unlockDetails.tips.join('\n'),
      };

      detailedDescription = '''
${unlockDetails.description}

📋 Comment utiliser :
${unlockDetails.howToUse}

✨ Avantages :
${unlockDetails.benefits.map((b) => '• $b').join('\n')}

💡 Conseils :
${unlockDetails.tips.map((t) => '• $t').join('\n')}
''';
    }

    final notification = NotificationEvent(
      title: title,
      description: description,
      detailedDescription: detailedDescription,
      icon: unlockedFeature != null
          ? _getUnlockFeatureIcon(unlockedFeature)
          : _getEventTypeIcon(type),
      priority: _importanceToPriority(importance),
      additionalData: additionalData,
      type: type,
    );

    addNotification(notification);
  }

  /// LevelSystem transmet la fonctionnalité sous forme de texte
  /// (« UnlockableFeature.AUTOCLIPPERS »).
  UnlockableFeature? _parseUnlockedFeature(Object? value) {
    for (final feature in UnlockableFeature.values) {
      if (value == feature || value == feature.toString()) return feature;
    }
    return null;
  }

  IconData _getUnlockFeatureIcon(UnlockableFeature feature) {
    switch (feature) {
      case UnlockableFeature.MANUAL_PRODUCTION:
        return Icons.touch_app;
      case UnlockableFeature.METAL_PURCHASE:
        return Icons.shopping_cart;
      case UnlockableFeature.MARKET_SALES:
        return Icons.store;
      case UnlockableFeature.MARKET_SCREEN:
        return Icons.analytics;
      case UnlockableFeature.AUTOCLIPPERS:
        return Icons.precision_manufacturing;
      case UnlockableFeature.UPGRADES:
        return Icons.upgrade;
    }
  }

  IconData _getEventTypeIcon(EventType type) {
    switch (type) {
      case EventType.RESOURCE_DEPLETION:
        return Icons.warning;
      case EventType.MARKET_CHANGE:
        return Icons.trending_up;
      case EventType.SPECIAL_ACHIEVEMENT:
        return Icons.star;
      case EventType.XP_BOOST:
        return Icons.emoji_events;
      default:
        return Icons.notifications;
    }
  }

  NotificationPriority _importanceToPriority(EventImportance importance) {
    switch (importance) {
      case EventImportance.LOW:
        return NotificationPriority.LOW;
      case EventImportance.MEDIUM:
        return NotificationPriority.MEDIUM;
      case EventImportance.HIGH:
        return NotificationPriority.HIGH;
      case EventImportance.CRITICAL:
        return NotificationPriority.CRITICAL;
    }
  }

  final Map<MarketEvent, CrisisGuide> _crisisGuides = {
    MarketEvent.MARKET_CRASH: CrisisGuide(
      title: "Guide : Gérer un Krach du Marché",
      description: "Le marché s'effondre, voici comment réagir",
      steps: [
        "1. Réduisez votre production de 50%",
        "2. Conservez vos ressources",
        "3. Attendez que les prix remontent",
        "4. Profitez des bas prix pour stocker"
      ],
      icon: Icons.trending_down,
      color: Colors.red.shade700,
    ),
    MarketEvent.PRICE_WAR: CrisisGuide(
      title: "Guide : Survivre à une Guerre des Prix",
      description: "Les concurrents baissent agressivement leurs prix",
      steps: [
        "1. Maintenez des prix compétitifs",
        "2. Focalisez sur l'efficacité",
        "3. Améliorez votre marketing",
        "4. Surveillez vos concurrents"
      ],
      icon: Icons.currency_exchange,
      color: Colors.orange.shade800,
    ),
    MarketEvent.DEMAND_SPIKE: CrisisGuide(
      title: "Guide : Profiter d'un Pic de Demande",
      description: "La demande explose soudainement",
      steps: [
        "1. Augmentez votre production",
        "2. Ajustez vos prix à la hausse",
        "3. Constituez des stocks",
        "4. Optimisez vos ventes"
      ],
      icon: Icons.trending_up,
      color: Colors.green.shade700,
    ),
    MarketEvent.QUALITY_CONCERNS: CrisisGuide(
      title: "Guide : Résoudre les Problèmes de Qualité",
      description: "La qualité de vos produits est remise en question",
      steps: [
        "1. Investissez dans la qualité",
        "2. Baissez temporairement les prix",
        "3. Améliorez votre réputation",
        "4. Communiquez sur vos améliorations"
      ],
      icon: Icons.warning,
      color: Colors.purple.shade700,
    ),
  };

  CrisisGuide? getGuideForCrisis(MarketEvent event) {
    return _crisisGuides[event];
  }

}

class CrisisGuide {
  final String title;
  final String description;
  final List<String> steps;
  final IconData icon;
  final Color color;

  const CrisisGuide({
    required this.title,
    required this.description,
    required this.steps,
    required this.icon,
    required this.color,
  });
}

