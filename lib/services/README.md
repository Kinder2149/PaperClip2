# PaperClip2 - Dossier Services

## Objectif

Le dossier `services` contient les services qui interagissent avec des systèmes externes ou fournissent des fonctionnalités transversales à l'application. Ces services sont généralement des singletons qui peuvent être accédés depuis différents points de l'application.

## Composants Principaux

- **auto_save_service.dart** : Service responsable de la sauvegarde automatique périodique de l'état du jeu (timer) et du déclenchement des sauvegardes.
- **persistence/game_persistence_orchestrator.dart** : Orchestrateur de persistance (save/load/backup + snapshot). Centralise la logique hors de `GameState`.
- **save_system/local_save_game_manager.dart** : Stockage local (SharedPreferences), métadonnées, opérations primitives (save/load/list/delete).
- **ui/game_ui_port.dart** + **ui/flutter_game_ui_facade.dart** : Port UI (interface) + implémentation Flutter (notifications, navigation, etc.).
- **audio/game_audio_port.dart** + **audio/flutter_game_audio_facade.dart** : Port audio (interface) + implémentation Flutter.
- **lifecycle/app_lifecycle_handler.dart** : Branche le cycle de vie Flutter et déclenche des sauvegardes/backup via l’orchestrateur.
- **notification_manager.dart** + **notification_storage_service.dart** : Notifications in-app et persistance associée.
- **navigation_service.dart** : Service de navigation (wrapper autour du `Navigator`).
- **theme_service.dart** : Gestion du thème clair/sombre.
- **progression/progression_rules_service.dart** : Règles de progression (service transverse).

## Persistance & auto-save (doctrine)

### Principes

- **Auto-save périodique (Timer)** : exclusivement géré par `AutoSaveService`.
- **Orchestration de persistance** (save/load/snapshot) : centralisée dans `GamePersistenceOrchestrator`.
- **SaveSystem** (`LocalSaveGameManager`) : responsable uniquement du stockage local (IO) et des opérations primitives (save/load/list/delete). Il ne doit pas porter de logique d'auto-save périodique.

### Schéma (flux)

`UI / GameState` → `GamePersistenceOrchestrator` → `LocalSaveGameManager` (+ snapshots via `GamePersistenceService`)

## Ports (UI / Audio)

Objectif : découpler la logique métier (`GameState`, managers) de Flutter.

- **UI**
  - **Port** : `ui/game_ui_port.dart`
  - **Impl Flutter** : `ui/flutter_game_ui_facade.dart`
- **Audio**
  - **Port** : `audio/game_audio_port.dart`
  - **Impl Flutter** : `audio/flutter_game_audio_facade.dart`

`main.dart` branche les implémentations Flutter sur `GameState` au boot.

## Événements & notifications (EventManager)

### Point d'entrée canonique

- **Canonique** : `models/event_system.dart` (classe `EventManager`, `NotificationEvent`, `GameEvent`).
- **notification_storage_service.dart** : Persistance des messages/notifications in-app.
- **notification_manager.dart** : Affichage des notifications (UI).

## Anciennes parties

`persistence/old_games.dart` archive les parties d'avant la refonte et crée la nouvelle avec son bonus.
