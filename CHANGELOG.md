# CHANGELOG — PaperClip2

> Une ligne par mission terminée. Format : `[date] | [type] | [description]`

---

| Date | Type | Description |
| --- | --- | --- |
| 2026-12-31 | Refonte ClipFactory, étape 5 | Rythme : première partie de 4 jours environ pour le joueur de référence (52 minutes de jeu avant), mesurée sur des parties complètes simulées ; stock mondial de 10 millions ; les absences comptent jusqu'à 12 heures, même application fermée, métal compris ; lots de métal et stockage qui grandissent avec les automates ; plus d'accumulation quand le métal manque ; points d'innovation et quantum gagnés à certains niveaux, agents utilisables dès la première partie et au travail 8 heures ; une seule formule de bonus au recommencement ; paliers de l'histoire répartis sur la partie ; tests dans test/unit/rythme_etape5_test.dart, simulateur dans test/unit/simulateur.dart ; non publiée |
| 2026-12-31 | Refonte ClipFactory, étape 4 | Histoire : l'IA parle dans un cadre unique en haut du jeu (28 messages en cinq chapitres, 7 variantes pour une nouvelle version, tous dans `lib/constants/story_texts.dart`), avancée enregistrée avec la partie ; couleurs qui refroidissent puis s'assombrissent ; scène de fin, partie terminée conservée et rouvrable, puis nouvelle version (le bouton de recommencement ne faisait rien, il fonctionne ; calcul des bonus inchangé) ; ancien mode crise retiré, sauvegardes comprises ; tutoiement dans les textes affichés |
| 2026-12-31 | Refonte ClipFactory, étape 3 | Marché conforme à la maquette (jauge « Métal restant sur Terre », prix, concurrent, ventes, gains, vente automatique) ; Améliorations redessinées : recherches, Réputation ajoutée (45 €, +10 % de demande) et agents, monnaies visibles et noms en français ; « Équipe élargie I » donne une vraie troisième place d'agent ; l'agent de marché se débloque enfin ; textes renvoyant à d'anciens écrans corrigés ; tests dans test/unit/ecran_etape3_test.dart ; non publiée |
| 2026-12-31 | Refonte ClipFactory, étape 2 | Écran Production conforme à la maquette et trois onglets (Production, Marché au niveau 5, Améliorations au niveau 7, recherches et agents) ; « Produire » toujours visible ; tableau de bord retiré ; progression et statistiques derrière le badge de niveau, réglages derrière la roue dentée ; prestige proposé seulement quand le métal mondial est épuisé ; tests dans test/unit/ecran_etape2_test.dart ; non publiée |
| 2026-12-31 | Refonte ClipFactory, étape 1 | Règles réparées : vente automatique active dès le départ, achat d'automate affiché aussitôt, prix qui agit sur les ventes, annonces de niveau rétablies, métal acheté jamais perdu, nouvelle entreprise vraiment à zéro (le prestige garde ses bonus), sauvegarde périodique relancée après un rechargement, épuisement du métal mondial annoncé ; tests dans test/unit/regles_etape1_test.dart ; non publiée |
| 2026-12-31 | 2.3.0 en production | Dit par Kinder ; branche Android 16 fusionnée dans main. Reste : changer les mots de passe de test exposés (geste de Kinder) |
| 2026-12-30 | Version 2.3.0, paquet signé produit | Paquet 2.3.0 (19), cible Android 16, signature identique à `paperclip2-upload.pem` (Flutter 3.41.4) ; version de livraison ouverte sur émulateur et partie lancée ; non envoyé à Google |
| 2026-12-30 | Version 2.3.0, paquet signé non produit | Construction avec le Flutter 3.41.4 (le 3.50.1 refuse Gradle 8.7) jusqu'à la signature, refusée : le nom de clé saisi n'existe pas dans le fichier de clés |
| 2026-12-29 | Version 2.3.0 (code 19) | Numéro monté pour publier les changements d'avril à août ; construction réparée (Java imposé retiré) ; cible Android 16 vérifiée sur un paquet d'essai ; non publiée |
| 2026-11-28 | Branche | Branche Android 16 : main repris (plus d'identifiant des tests dans les fichiers) ; « Sécuriser les comptes de test » passée « En attente de ma capture » |
| 2026-11-28 | Tests | Identifiants des tests cloud lus dans un fichier local non suivi (voir test/integration_test/env.test.example) ; documents alignés |
| 2026-11-28 | Statuts à jour (chantier final, étape 1) | Build release fait (production sur le Play Store, constat Play Console) : REPRISE, idée « Build release » et ligne Publié corrigées |
| 2026-11-24 | Mise à plat | Mise à plat (v7.7, lot 3) : statut unique En pause |
| 2026-11-10 | Rangement (tri des projets, lot 3) | Pause propre : statut En pause, ligne de reprise écrite (version Play Store + Google Play Games) ; 9 rapports et guides de test rangés de test\ vers docs\tests\ (aucun supprimé) |
| 2026-08-06 | Bug fix UI Settings | Interrupteurs `settings_panel.dart` câblés à un vrai état — Musique reliée à `BackgroundMusicService` (effet réel play/pause + persistance `SharedPreferences` par partie), interrupteurs Sons et Notifications retirés (aucun service réel activable derrière : `playSfx()` stub no-op, `NotificationManager` sans toggle), 6 TODO supprimés ; validé manuellement par Kinder |
| 2026-08-06 | Refactor Imports | Uniformisation des imports `game_config.dart`/`game_state.dart` en style absolu (`package:paperclip2/...`) — 48 fichiers `lib/` modifiés (60 lignes), plus aucun import relatif vers ces 2 fichiers, `flutter analyze` sans régression (comparé par `git stash`) |
| 2026-08-06 | Doc | Référence fantôme corrigée dans `lib/models/README.md` — ne mentionne plus `resource_manager_legacy.dart` (fichier supprimé), remplacé par une mention du vrai fichier `lib/managers/resource_manager.dart` |
[2025-01-17] | Film Tracker - Page statique | Création de page web statique avec formulaire (titre, genre, statut), liste vide par défaut, design sombre avec cartes blanches et bordures colorées, typographie Inter, aucun JavaScript. | index.html, style.css
- 2026-05-16 : CADRAGE — J'ai un projet web "Film Tracker" pour suivre les ... (réflexion #12, livrable mission_code) — en attente d'exécution
- 2026-05-16 : CADRAGE — J'ai un projet web "Film Tracker" pour suivre les ... (réflexion #11, livrable mission_code) — en attente d'exécution
- 2026-05-16 : CADRAGE — j'aimerais réfléchir à comment ajouter une nouvell... (réflexion #2, livrable mission_code) — en attente d'exécution
| 2026-04-14 | Outillage | Initialisation Graphify — création `.graphifyignore`, activation hook always-on via `graphify claude install` (fichiers `.claude/settings.json` et `CLAUDE.md` vérifiés), génération `graphify-out/GRAPH_REPORT.md` + `graphify-out/graph.json` + `graphify-out/graph.html`, ajout `graphify-out/` dans `.gitignore`, mise à jour `PROJET_CONTEXTE.md` (règles, décision figée, statut session) |
| 2026-04-13 | Gameplay Marché | CONNECT-MARKET — branchement des upgrades `reputation` (bonus demande ligne 312-314), `marketResearch` (réduction volatilité lignes 264-267), `quality` (bonus prix effectif lignes 369-372) au runtime de `MarketManager`, application des bonus niveau joueur `productionMultiplier` (+5%/niveau lignes 62-63, 179-181) et `salesMultiplier` (+3%/niveau lignes 325-326) depuis `LevelSystem.productionMultiplier/salesMultiplier`; build debug APK validé |
| 2026-04-13 | Gameplay Production | CONNECT-PRODUCTION — branchement des upgrades `speed`/`bulk`/`efficiency` au runtime de production (`ProductionManager.processProduction()` et `currentProductionRatePerSecond`), combinaison multiplicative des bonus recherche + upgrade pour éviter dépassement 100%, utilisation de `GameConstants.AUTOCLIPPER_COST_MULTIPLIER` au lieu du `1.15` hardcodé (ligne 300), passage de `_autoSellEnabled` à `false` par défaut avec sérialisation JSON ajoutée; build debug APK validé |
| 2026-04-13 | Gameplay Auto Metal | AUTO-METAL-PURCHASE — câblage `UNLOCK_FEATURE` pour `auto_metal_purchase` vers `PlayerManager.enableAutoMetalBuyer()`, ajout de l'achat auto passif dans `GameState.tick()` (stock < 30%, argent > 100€, prix effectif < `METAL_AUTO_BUY_PRICE_MAX`), ajout constante `GameConstants.METAL_AUTO_BUY_PRICE_MAX = 0.40`; build debug APK validé |
| 2026-04-13 | Corrections techniques | CORRECTIONS-TECHNIQUES-V1 — migration des usages combo XP vers `XPConfig` (`COMBO_MAX`, `COMBO_INCREMENT`) et suppression des constantes XP redondantes de `GameConstants`; alignement de `ResourceManager.canPurchaseMetal()` sur la formule de prix effective (discount upgrade procurement + research) identique à `GameState.effectiveMetalUnitPrice`; build debug APK validé |
| 2026-04-13 | Gameplay Agents | CHANTIER-04-AGENT-EFFICIENCY — synchronisation immédiate des déblocages agents/slots après achat de recherche via écoute des changements `ResearchManager` dans `AgentManager`, et application du bonus `agentEfficiency` sur l'intervalle effectif d'exécution des agents (`actionIntervalMinutes * (1.0 - efficiency)`); build debug APK validé |
| 2026-04-13 | Gameplay Reset | CHANTIER-05-RESET-COMPLETION — flux prestige complété : reset arbre recherche via `researchManager.resetForProgression()` (conservation META), enregistrement `recordReset(...)` pour incrément `totalResets` + historique, application bonus META Quantum/Innovation via `getResetBonus('quantum'/'innovation')`; build debug APK validé |
| 2026-04-13 | Refactor Architecture | CLEANUP-ARCHITECTURE-V1 — suppression code legacy (14 fichiers supprimés), retrait références StartScreen/MissionSystem/compétitif obsolète, nettoyage imports et constantes mortes, build debug APK validé |
| 2026-04-12 | Correction bug Données | Suppression entreprise cloud fiabilisée pour IDs legacy (suppression validation UUID au delete), purge Firestore `enterprises` exécutée pour repartir à zéro, fichier modifié : `lib/services/cloud/cloud_persistence_adapter.dart` |
| 2026-04-12 | UI Navigation | Navigation mobile simplifiée — barre du bas en icônes seules (`NavigationDestinationLabelBehavior.alwaysHide`) en mode normal et crise avec hauteur 52, ajout d'une 3e ligne subtile dans l'AppBar mobile affichant le nom du panel actif, hauteur AppBar mobile alignée à 124 (`GameAppBar` + `AppScaffold`) |
| 2026-04-12 | UI/UX Texte | Nettoyage StartScreen & traces mondes — bouton `Créer une entreprise` masqué si sauvegarde existante, overflow du libellé `Continuer` corrigé avec ellipsis, textes UI `Nouveau monde/mondes` remplacés par `Nouvelle partie/entreprise`, message orchestrator aligné sur entreprise |
| 2026-04-12 | Gameplay UI/Core | Finition cohérence prix — MetalBuyer passe par `GameState.purchaseMetal()` avec comparaison du prix effectif, ajout de `productionBulk` dans `activeProductionBonuses`, masquage des lignes bonus à `0%` dans les panels Production/Marché avec message neutre en absence de bonus |
| 2026-04-12 | Gameplay UI/Core | Cohérence prix & effets recherche — centralisation des prix effectifs dans `GameState` (`effectiveMetalUnitPrice`, `effectiveAutoclipperCost`), unification coût autoclipper dans `ProductionManager` (upgrade automation + recherche), affichage des bonus actifs dans panels Production/Marché/Recherche, suppression écrans morts (`production_screen.dart`, `market_screen.dart`, `upgrades_screen.dart`) |
| 2026-04-10 | Reprise projet | Nettoyage et alignement sur METHODO — création PROJET_CONTEXTE.md, archivage documentation |
| 2026-04-10 | Nettoyage worldId | 0 occurrence `worldId` dans lib/ — 30 occurrences remplacées par `enterpriseId` dans `game_persistence_orchestrator.dart` |
| 2026-04-10 | Auth & Cloud | Fiabilisation flux auth/cloud — suppression `cloud_enabled` (cloud automatique si Firebase connecté), centralisation appels auth via `AppBootstrapController.requestGoogleSignIn()`, déclencheur sync unique (listener Firebase Auth), 9 fichiers modifiés |
| 2026-04-10 | Bug fix Android | AUTH-ANDROID-FIX — Google Sign-In `clientConfigurationError` corrigé : `GoogleSignIn.instance` → instance statique avec `serverClientId` explicite (google_sign_in v7+ ne lit plus google-services.json automatiquement), 1 fichier modifié |

## 2026-11-30 — Fiche remise d'aplomb (accord de Kinder : « Oui, corrige les fiches »)

- « En production » (Play Store depuis le 10/04/2025). Idée « Build release » retirée (faite). Constat : aucun code dans la branche Android 16 ; le code suit la version de Flutter, qui vise déjà Android 16 (API 36) sur ce poste ; non essayé. Type écrit devant 3 lignes d'idées (décision 46 de Pilotage).

## 2026-11-28 — Mission ajoutée : cibler Android 16
- Problème de règles Google Play constaté (lecture seule), mission mise en attente.

## 2026-12-16 — Remise à plat de la fiche (mission « Remise à plat des fiches »)

Ligne Famille (Perso) ajoutée, statut d'identité corrigé (en production), branche relevée dans git (claude/mise-a-niveau-android-16), mission « Cibler Android 16 » passée en section 9, « Sécuriser les comptes de test » : « En attente de ma capture » lu « En attente de ton test ». Ancien bloc STATUT retiré de la fiche, conservé ici mot pour mot :

```
STATUT DU PROJET : En production
MISSION : Trois corrections du 2026-08-06 (README fantôme, imports, interrupteurs de réglages) — Close
MISSION : Cibler Android 16 pour pouvoir publier à nouveau (problème de règles Google Play) — En attente (1)
  Détail : Play Console, constat du 2026-11-28 : « L'appli doit cibler Android 16 (niveau d'API 36) ou une version ultérieure » ; avertissement du 21/07/2026, appliqué le 31/08/2026 ; les mises à jour avec ce problème sont refusées ; publication par Kinder ; constat du 2026-11-30 : aucun code dans cette branche, le code suit la version de Flutter qui vise déjà l'API 36 sur le PC fixe (recompilation non essayée)
MISSION : Sécuriser les comptes de test — En attente de ma capture
  Détail : ajoutée le 2026-11-28 sur décision de Kinder ; identifiants retirés des fichiers et fusionnés dans main le 2026-11-28 (a3d1fc1) ; reste la validation finale de Kinder ; les anciennes valeurs restent dans l'historique public : mots de passe à changer par Kinder
EXCEPTION : functions\README.md et integration_test\README.md sont des README de sous-dossiers de code (comme ceux de lib\ et test\) et ne comptent pas dans la limite de 5 .md — précision du 2026-11-10 (à valider par Kinder)
REPRISE : l'application est en production sur le Play Store ; reste à tester les succès et classements Google Play Games
IDÉES PARQUÉES :
  - [À faire] Google Play Games (achievements, leaderboards) à tester en production
  - Onboarding utilisateur (tutoriel de première utilisation)
  - [À faire] Rafraîchir graphify-out/
  - [À faire] Traiter ou supprimer les fichiers morts hors lib/ (constants/game_config.dart, game_state.dart)
```
