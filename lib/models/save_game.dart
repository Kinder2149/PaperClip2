import 'package:uuid/uuid.dart';
import 'package:paperclip2/constants/game_config.dart'; // Importé depuis constants au lieu de models

/// Modèle principal de sauvegarde pour PaperClip2.
/// 
/// Ce modèle représente une sauvegarde complète d'un monde/partie, incluant :
/// - Un identifiant technique unique (UUID v4) utilisé pour le stockage local et cloud
/// - Un nom affichable pour l'utilisateur
/// - Les données de jeu complètes (incluant le GameSnapshot)
/// - Les métadonnées de sauvegarde (mode de jeu, version, timestamps)
/// 
/// **Architecture :**
/// - `SaveGame` est le modèle de persistance unifié utilisé par tous les services
/// - Le modèle `Enterprise` existe comme wrapper utilitaire mais `SaveGame` reste la source de vérité
/// - L'identifiant `id` correspond à l'`enterpriseId` dans l'architecture cloud
/// 
/// **Identité stricte (ID-first) :**
/// - Chaque sauvegarde possède un `id` UUID v4 unique généré à la création
/// - Cet ID est utilisé comme clé de stockage local et cloud (`/enterprise/:uid`)
/// - Le `name` est purement affichable et peut être modifié sans impact sur l'identité
/// 
/// **Limite :** Un utilisateur peut créer jusqu'à `GameConstants.MAX_WORLDS` mondes.
class SaveGame {
  final String id;
  final String name;
  final Map<String, dynamic> gameData;
  final DateTime lastSaveTime;
  final String version;
  final bool isRestored;
  
  SaveGame({
    String? id,
    required this.name,
    required this.gameData,
    required this.lastSaveTime,
    String? version,
    bool isRestored = false,
  }) : 
    this.id = id ?? const Uuid().v4(),
    this.version = version ?? GameConstants.VERSION,
    this.isRestored = isRestored;

  // Méthode pour convertir en JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'gameData': gameData,
      'lastSaveTime': lastSaveTime.toIso8601String(),
      'version': version,
      'isRestored': isRestored,
    };
  }

}
