import 'game_snapshot.dart';

/// Interface de service de persistance pour l'état du jeu.
///
/// Cette abstraction permet de brancher différentes implémentations
/// (stockage local, cloud, etc.) tout en gardant un contrat unique.
abstract class GamePersistenceService {

  /// Applique les migrations nécessaires pour amener le snapshot
  /// au dernier format supporté par l'application.
  Future<GameSnapshot> migrateSnapshot(GameSnapshot snapshot);
}
