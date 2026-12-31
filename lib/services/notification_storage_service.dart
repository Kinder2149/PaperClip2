// lib/services/notification_storage_service.dart
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/event_system.dart';
import '../utils/logger.dart';
// Ajout pour EventType
import '../constants/storage_keys.dart';
// Pour utiliser des icônes constantes (déplacé depuis utilities)

class NotificationStorageService {
  static final Logger _logger = Logger.forComponent('notif-storage');

  // Méthode pour générer une clé unique par sauvegarde
  static String _getStorageKey(String gameName) {
    return StorageKeys.notificationsKey(gameName);
  }

  static Future<void> saveImportantNotification(NotificationEvent notification, String gameName) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String storageKey = _getStorageKey(gameName);
      final List<String> savedNotifications = prefs.getStringList(storageKey) ?? [];

      final notificationJson = {
        'id': notification.id,
        'title': notification.title,
        'description': notification.description,
        'timestamp': DateTime.now().toIso8601String(),
        'priority': notification.priority.toString(),
        'type': notification.type.toString(),
        'detailedDescription': notification.detailedDescription,
        'icon': notification.icon.codePoint, // Sauvegarde du code point de l'icône
        'gameName': gameName, // Ajout du nom de la partie
      };

      savedNotifications.add(jsonEncode(notificationJson));

      if (savedNotifications.length > 50) {
        savedNotifications.removeRange(0, savedNotifications.length - 50);
      }

      await prefs.setStringList(storageKey, savedNotifications);
    } catch (e) {
      _logger.warn('Erreur lors de la sauvegarde de la notification: $e', code: 'save_error');
    }
  }

}