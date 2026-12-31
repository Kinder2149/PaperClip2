import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

/// Service pour tracker la dernière entreprise jouée par l'utilisateur.
/// Permet le smart routing au démarrage de l'application.
class LastPlayedTracker {
  static const String _keyEnterpriseId = 'last_played_enterprise_id';
  static const String _keyTimestamp = 'last_played_at';

  static LastPlayedTracker? _instance;
  static LastPlayedTracker get instance {
    _instance ??= LastPlayedTracker._();
    return _instance!;
  }

  LastPlayedTracker._();

  /// Enregistre la dernière entreprise jouée
  Future<void> setLastPlayed(String enterpriseId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyEnterpriseId, enterpriseId);
      await prefs.setString(_keyTimestamp, DateTime.now().toIso8601String());
      
      if (kDebugMode) {
        print('[LastPlayedTracker] Dernière entreprise enregistrée: $enterpriseId');
      }
    } catch (e) {
      if (kDebugMode) {
        print('[LastPlayedTracker] Erreur lors de l\'enregistrement: $e');
      }
    }
  }

}
