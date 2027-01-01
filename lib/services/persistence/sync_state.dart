/// États de synchronisation cloud pour GamePersistenceOrchestrator
/// 
/// Cet enum centralise tous les états possibles de la synchronisation cloud
/// pour éviter les incohérences et faciliter la gestion des états dans l'UI.
enum SyncState {
  /// Prêt - Aucune synchronisation en cours
  ready,
  
  /// Synchronisation en cours (upload vers cloud)
  syncing,
  
  /// Téléchargement en cours (download depuis cloud)
  downloading,
  
  /// Erreur de synchronisation
  error,
  
  /// En attente d'identification (utilisateur non connecté)
  pendingIdentity,
}

