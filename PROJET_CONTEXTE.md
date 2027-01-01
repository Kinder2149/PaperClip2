# PROJET_CONTEXTE — PaperClip2

> Emplacement : racine du projet
> Source de vérité absolue — lire EN ENTIER avant toute action.
> Toute décision technique qui contredit ce fichier est interdite.

**Famille** : Perso
**Dernière mise à jour** : 2027-01-01

---

## STATUT — fait foi pour les statuts (lu par Pilotage)

```
STATUT DU PROJET : En production
MISSION : Refonte ClipFactory — En cours
REPRISE
  Fait : 2.3.0 en production sur le Play Store ; refonte figée et plan en sept étapes validé par Kinder le 2026-12-31 (sections 6 et 9) ; étape 1 « Réparer les règles », étape 2 « Écran Production et trois onglets », étape 3 « Marché et Améliorations », étape 4 « Histoire », étape 5 « Rythme » (avec ses deux corrections : découverte progressive, parties suivantes plus courtes), étape 6 « Joueurs actuels » et étape 7 « Ménage » faites : les sept étapes sont faites ; première vérification finale passée, ses défauts corrigés (2 bloquants, 7 gênants, 8 mineurs ; version 3.0.0, code 20) ; seconde vérification échouée sur a32b0f7, second tour de corrections fait le 2027-01-01 (un seul chemin de démarrage et de retour au jeu, absences, message de mise à jour, choix entre deux parties, profil, défauts mineurs) ; tout est vérifié par tests automatiques, captures et parties simulées, non essayé sur téléphone
  Reste : fusion sur accord écrit de Kinder, paquet 3.0.0 construit sur le PC fixe, test interne, validation de Kinder. Deux défauts gênants à corriger avant la production (section 9). À part : « Sécuriser les comptes de test » en attente de ton test (Kinder change le mot de passe de test exposé, puis valide)
  Prochaine action : accord écrit de Kinder pour la fusion. Troisième vérification réussie le 2027-01-01 (1604bed3) : bon pour un test sur téléphone, aucun défaut bloquant
  Branche : claude/gracious-hopper-87kqvv (Kinder2149/PaperClip2)
  Date : 2027-01-01
SERVICES : section 2
IDÉES PARQUÉES :
  - Google Play Games (achievements, leaderboards) à tester en production
  - Rafraîchir graphify-out/
```

---

## 1. IDENTITÉ DU PROJET

**Publié : Play Store depuis le 10/04/2025**, sous le nom « ClipFactory Empire » (production ; dernière mise à jour le 04/01/2026 ; Play Console, constat du 2026-11-28)

| Champ | Valeur |
|---|---|
| Nom | PaperClip2 |
| Famille | Perso |
| Type | Application mobile (Flutter / Android) |
| Objectif en 1 phrase | Jeu de gestion incrémental (idle game) où le joueur produit et vend des trombones pour développer son empire industriel, avec sauvegarde cloud multi-appareils |
| Statut | Voir le bloc STATUT en tête de fichier (en production sur le Play Store ; core gameplay stable, cloud stable) |
| Utilisateurs actuels | En production sur le Play Store (constat du 2026-11-28) ; avant, tests internes (1 compte de test) |
| Dernière mise à jour | 2026-12-30 |

---

## 2. STACK TECHNIQUE

**Frontend :**
- Framework : Flutter 3.x
- Langage : Dart
- Composants UI : Material Design (widgets Flutter natifs)
- Gestion de l'affichage dynamique : Provider (ChangeNotifier)

**Backend :**
- Framework : Express 4.x (Node.js 20)
- Langage : TypeScript
- Hébergement : Firebase Functions v2
- Port local : Firebase Emulators (8080 Firestore, 5001 Functions)

**Base de données :**
- Technologie : Cloud Firestore
- Collection principale : `enterprises/{uid}` (une entrée par utilisateur Firebase)
- Lancement en local : `firebase emulators:start` dans /functions

**Services externes :**
- Comptes utilisateurs : Firebase Auth (Google Sign-In)
- Sauvegarde cloud : Cloud Firestore via Firebase Functions REST API
- Stockage local : SharedPreferences (Flutter)
- Mise en ligne : Google Play Store (APK/AAB)

---

**Services** (R84 ; aucun service = écrire « aucun ». Jamais de clé ni de mot de passe ici)

| Service | À quoi il sert | Outil d'accès (ligne de commande, Kinder, Chrome en lecture) | État de connexion (connecté, à connecter, à vérifier) et date |
|---|---|---|---|
| Google Play Console | Publication sur le Play Store (cible Android 16) | Kinder | à vérifier (constat du 2026-11-28) |
| Google Play Games (succès, classements) | Succès et classements à tester en production | Kinder | à vérifier |

---

## 3. ARCHITECTURE

```
PaperClip2/
├── lib/
│   ├── main.dart          # Démarrage et branchement des services
│   ├── screens/           # bootstrap, welcome, main (trois onglets), ending (scène de fin), profile, conflict_resolution ; panels/ (production, marché, recherches, agents, progression, statistiques)
│   ├── widgets/           # barre du haut et réglages, cartes communes (design_system/game_cards.dart), message de l'IA (story/), fenêtres (dialogs/), annonces, sauvegarde
│   ├── dialogs/           # confirmation de la nouvelle version
│   ├── theme/             # couleurs (qui s'éteignent : game_tone.dart) et polices
│   ├── models/            # GameState, niveaux, histoire, ancienne partie, sauvegardes, statistiques, annonces
│   ├── managers/          # joueur, fabrication, marché, métal, recherches, agents, monnaies rares, recommencement
│   ├── gameplay/, agents/ # tour de jeu et actions des agents
│   ├── controllers/       # boucle de jeu
│   ├── services/          # sauvegarde (persistence/, save_system/, cloud/), connexion (auth/), Google Play (google/), son, notifications
│   ├── constants/         # game_config.dart (réglages), story_texts.dart (tous les messages de l'IA), noms de rangement
│   └── domain/, presentation/, core/, utils/
├── functions/             # Backend Firebase Functions (TypeScript) : src/index.ts, GET/PUT/DELETE /enterprise/:uid
├── test/
│   ├── unit/              # Un fichier par étape de la refonte, parcours_complet_test.dart, corrections_test.dart (un groupe par défaut de la vérification), demarrage_test.dart (démarrage et retour au jeu), vraie_application.dart (l'application complète sur un téléphone factice), simulateur.dart, ecran_principal.dart, faux_services.dart, anciennes_parties/
│   └── persistence/       # Tests HTTP multi-appareils
└── PROJET_CONTEXTE.md     # Ce fichier
```

**Nombre de services :** 79 fichiers de services et de gestionnaires (100 avant le ménage de la refonte), au-dessus de la limite de 20. Les regrouper serait une mission à part (voir section 9).

**Flux principal :**
```
Démarrage → BootstrapScreen → AppBootstrapController
  → lire la partie du téléphone (convertie si elle est ancienne)
  → décider avec la version en ligne (6 secondes au plus, sauf choix demandé au joueur)
  → ouvrir la partie et compter l'absence, une seule fois
  → une entreprise : MainScreen ; aucune : WelcomeScreen
  → messages l'un après l'autre : mise à jour, « Bon retour », histoire
Retour d'arrière-plan → GameRuntimeCoordinator : même calcul d'absence, au même endroit
```

---

## 4. FONCTIONNALITÉS

### ✅ Stables (ne pas toucher sans raison)

- Le joueur est l'IA : histoire en cinq chapitres, messages en haut de l'écran, couleurs qui s'éteignent
- Trois onglets : Production au départ ; Marché (prix, concurrent, ventes, métal restant sur Terre) au niveau 5 ; Améliorations (recherches, Réputation, agents) au niveau 7
- Progression et statistiques derrière le badge de niveau, réglages derrière la roue dentée
- Fin provisoire à la pénurie de métal, puis nouvelle version de l'IA avec des bonus (recherches permanentes, quantum, points d'innovation)
- Les absences comptent jusqu'à 12 heures
- Anciens joueurs : ancienne partie archivée, nouvelle partie avec bonus et message
  (refonte complète : faite, non publiée, non essayée sur téléphone)
- Sauvegarde locale (SharedPreferences) avec système de backup automatique
- Sauvegarde cloud Firebase (push/pull) via Cloud Functions
- Authentification Google (Firebase Auth + google_sign_in v7)
- Sync multi-appareils au login (onPlayerConnected)
- Navigation dynamique WelcomeScreen : bouton "Reprendre" si entreprise existante
- Navigation post-reconnexion automatique vers MainScreen (loadGameByIdAndStartAutoSave)
- ProfileScreen : affichage stats, déconnexion (avec reset GameState), suppression entreprise (local + cloud + compte Firebase)
- Tests de persistance multi-appareils (test/persistence/) : 5/5 ✅

### 🚧 En cours / À améliorer

- Notifications utilisateur après sync : correction partielle (false errors supprimées)
- Google Play Games (achievements, leaderboards) : câblé mais pas testé en production

### ❌ Bugs connus

- Aucun bug bloquant connu à ce jour
- Si `requires-recent-login` lors de la suppression du compte Firebase : message informatif affiché, suppression manuelle via Firebase Console requise

### 🔒 Hors scope (ne jamais implémenter sans décision explicite)

- Multi-entreprises par compte (architecture entreprise unique décidée)
- Supabase (remplacé par Firebase)
- Système de monde / WorldsScreen (remplacé par entreprise unique)
- Backend HTTP dédié autre que Firebase Functions
- iOS / Web (Android uniquement pour l'instant)

---

## 5. RÈGLES STRICTES DU PROJET

- GRAPHIFY ACTIF : Lire graphify-out/GRAPH_REPORT.md en début de chaque session.
  Si absent → le regénérer avant tout autre travail (graphify claude install + graphify .)
- Ne modifier QUE les fichiers concernés par la mission en cours
- Ne créer aucun nouveau fichier sans le lister ici après création
- Ne pas ajouter de dépendance sans demande explicite
- Modifier l'existant avant d'en créer du nouveau
- Zéro structure vide créée "pour le futur"
- L'identité utilisateur = Firebase UID (source de vérité unique)
- Le GameState doit TOUJOURS être réinitialisé (deleteEnterprise) avant toute déconnexion

---

## 6. DÉCISIONS FIGÉES

| Date | Décision | Raison |
|---|---|---|
| 2026-04-14 | graphify initialisé | Réduction tokens, carte persistante entre sessions |
| 2026-01 | Entreprise unique par compte (pas multi-monde) | Simplification architecture, UX plus claire |
| 2026-01 | Firebase UID = identité canonique (pas Google Play ID) | Firebase Auth est la source de vérité |
| 2026-01 | google_sign_in v7 : GoogleSignIn.instance.initialize(serverClientId) | Constructeur privé depuis v7 |
| 2026-01 | Snapshot v3 format avec dates ISO à 3 décimales | Compatibilité backend JS Date.toISOString() |
| 2026-01 | Tests de persistance = HTTP pur (pas SDK Flutter) | Fonctionne en VM Dart sans platform channels |
| 2026-04 | loadGameByIdAndStartAutoSave(id) vs loadEnterpriseAndStartAutoSave() | Évite le deadlock enterpriseId==null |
| 2026-08-06 | Imports internes en style absolu (`package:paperclip2/...`) | Convention Dart/Flutter officielle, cohérence du projet (52 fichiers absolus vs 96 relatifs avant uniformisation) |
| 2026-08-06 | Interrupteurs Sons et Notifications retirés du panel Paramètres | Aucun service réel activable derrière (`playSfx()` stub no-op, `NotificationManager` sans notion ON/OFF) — à réintroduire si ces services sont construits un jour |
| 2026-12-31 | Le joueur est l'IA ; sa seule consigne est de fabriquer des trombones | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Histoire en cinq chapitres (consigne, autonomie, marché, optimisation, pénurie), en messages courts en haut de l'écran | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Fin provisoire à la pénurie : « Métal détecté : partout », puis « La suite dans les prochaines versions » | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Prestige à la fin seulement : une nouvelle version de l'IA repart avec des bonus | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Première partie de 3 à 5 jours ; les absences comptent plus de 2 heures (limite fixée par simulation) | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | « Métal restant sur Terre » visible dès l'ouverture du Marché | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Trois onglets : Production au départ, Marché au chapitre 3, Améliorations (recherches et agents) au chapitre 4. Statistiques et progression derrière le badge de niveau, paramètres derrière la roue dentée | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Design de la maquette (`media/2026-12-31_maquette-refonte.png`) : barre violette, cartes pastel, « Produire » en bleu et toujours visible sur Production, achats en vert ; couleurs qui s'éteignent jusqu'à un écran sombre à la pénurie | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Joueurs actuels : nouvelle partie, bonus calculé comme un prestige avec un minimum pour tous, bonus déjà gagnés conservés, ancienne partie archivée (pas effacée, plus jouable), message au premier lancement | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Un seul système d'améliorations : l'arbre de recherche, avec la Réputation en plus | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Les huit problèmes graves de l'audit et la latence à l'achat d'un automate sont corrigés ; code inutile retiré en dernier | Refonte ClipFactory, figée par Kinder le 2026-12-31 |
| 2026-12-31 | Hors de cette version : récupération du métal déjà transformé, succès et classements Google Play, tout nouveau paquet | Refonte ClipFactory, figée par Kinder le 2026-12-31 |

---

## 7. FICHIERS DE DOCUMENTATION AUTORISÉS

| Fichier | Rôle |
|---|---|
| PROJET_CONTEXTE.md | Source de vérité (ce fichier) |
| README.md | Guide démarrage rapide |
| docs/01-architecture/architecture-globale.md | Architecture technique détaillée |
| docs/02-guides-developpeur/api-backend.md | API Cloud Functions |

Tout autre fichier .md → archive/.

Exception : `functions\README.md` et `integration_test\README.md` sont des README de sous-dossiers de code (comme ceux de `lib\` et `test\`) et ne comptent pas dans la limite de 5 .md — précision du 2026-11-10 (à valider par Kinder).

---





## 8. SESSION EN COURS

Graphify : ✅ COMPLÉTÉ (à rafraîchir — imports modifiés depuis la dernière génération)
Objectif de la session : 3 corrections préparées via Brain (chaîne "bug") et exécutées par Claude Code — README.md fantôme, incohérence de style d'imports, interrupteurs settings_panel.dart non câblés.
Fichiers concernés : lib/models/README.md, 48 fichiers lib/ (imports game_config.dart/game_state.dart), lib/screens/panels/settings_panel.dart
Hors scope cette session : services Sons/Notifications (inexistants, non construits), fichiers dupliqués constants/game_config.dart et game_state.dart à la racine (hors lib/, morts, signalés mais non traités)
Résultat fin de session : 3 missions closes et validées (flutter analyze sans régression, test manuel de l'interrupteur Musique validé par Kinder).
Graphe mis à jour : non — à relancer (graphify claude install / graphify .) avant la prochaine analyse d'architecture

## 9. BACKLOG (missions suivantes)

> Missions à venir, numérotées dans l'ordre où elles passeront.

1. Cibler Android 16 (API 36) pour pouvoir publier à nouveau (problème de règles Google Play) — Fait : 2.3.0 en production (dit par Kinder le 2026-12-31). 
   Détail : Play Console, constat du 2026-11-28 : « L'appli doit cibler Android 16 (niveau d'API 36) ou une version ultérieure » ; avertissement du 21/07/2026, appliqué le 31/08/2026 ; les mises à jour avec ce problème sont refusées ; publication par Kinder ; constat du 2026-11-30 : aucun code dans cette branche, le code suit la version de Flutter qui vise déjà l'API 36 sur le PC fixe (recompilation non essayée)
2. Google Play Games achievements/leaderboards — tester en production
3. Build release (APK signé) — préparation Google Play Store
4. (retiré le 2026-12-31 : la découverte progressive et les messages de l'IA remplacent le tutoriel)
5. Rafraîchir `graphify-out/` (`graphify .`) — le graphe actuel date du 2026-08-05, avant l'uniformisation des imports du 2026-08-06 ; ses "God Nodes" montrent encore `../../constants/game_config.dart` (32 edges) et `package:paperclip2/constants/game_config.dart` (16 edges) comme deux nœuds séparés, résidu de l'ancien mélange relatif/absolu.
6. Regrouper les services par sujet (sauvegarde, connexion, Google Play, son, annonces, règles) pour approcher la limite de 20 ; à décider par Kinder.

### Refonte ClipFactory : plan (validé par Kinder le 2026-12-31)

> Lancé le 2026-12-31 à la demande de Kinder, sans attendre « Sécuriser les comptes de test », qui reste ouverte. Une étape par session neuve. Rien n'est publié avant la fin des sept étapes.

| N° | Étape | Niveau de modèle | Critères visibles |
|---|---|---|---|
| 1 | Réparer les règles | fort | un nouveau joueur gagne de l'argent dès ses premiers trombones ; l'achat d'un automate s'affiche aussitôt ; baisser le prix fait vendre plus ; les annonces de niveau apparaissent ; un achat ne perd jamais de métal ; une nouvelle entreprise repart de zéro ; la sauvegarde périodique reprend après un rechargement |
| 2 | Écran Production et trois onglets | moyen | le jeu s'ouvre sur Production ; « Produire » reste visible ; métal et automates s'achètent sur le même écran ; Marché et Améliorations montrent un cadenas et leur condition ; l'écran correspond à la maquette |
| 3 | Marché et Améliorations | fort | la jauge de métal et le prix sont dans Marché ; recherches, Réputation et agents sont dans Améliorations ; aucun bouton ne mène à un écran absent |
| 4 | Histoire | fort | l'IA parle au début ; chaque chapitre a son message et ouvre son contenu ; elle réagit à 50 %, 25 % et 10 % de métal ; les couleurs s'éteignent ; la scène de fin s'affiche, puis propose la nouvelle version |
| 5 | Rythme | fort | la simulation de parties complètes donne 3 à 5 jours ; premier automate en une à deux minutes ; Marché ouvert dans le premier quart d'heure ; une nuit d'absence rapporte ; la partie suivante est plus rapide |
| 6 | Joueurs actuels | fort | une ancienne partie ouvre le nouveau jeu avec le message et le bonus, donné une seule fois ; l'ancienne partie est archivée ; elle ne revient pas par la sauvegarde en ligne |
| 7 | Ménage | moyen | le code jamais utilisé est retiré ; tous les parcours des étapes 1 à 6 marchent encore ; le nombre de services restants est annoncé |

Ensuite : vérification finale par une session neuve, documentation, fusion sur accord écrit de Kinder, paquet construit sur le PC fixe sans réglages de développement, test interne Play Store par Kinder, puis sa validation écrite.

### Refonte ClipFactory : reste à faire avant la production

- Deux téléphones sur le même compte : des achats faits sur l'un peuvent être remplacés par la partie de l'autre (l'avance se juge sur les seuls trombones et le retour d'arrière-plan ne relit pas la partie en ligne).
- Connexion Google en pleine partie, quand le compte a déjà une autre entreprise moins avancée : la partie en ligne peut être remplacée avant la réponse du joueur à « Deux parties trouvées ».
- Mineurs : nom d'entreprise long illisible sur l'écran de choix ; nom avec « & » refusé sans explication.
- Paquet 3.0.0 (code 20) : suivre les étapes F1 à F7 ci-dessous depuis `main`, avec un `.env` de production (celui du 2026-12-30 était en mode développement). Construction Android jamais essayée depuis la refonte.

### Publication de ClipFactory : marche à suivre (écrite le 2026-12-29)

**Sur le portable, sans attendre le PC fixe**
- Fait le 2026-12-29 : version montée à 2.3.0+19 ; construction réussie avec Flutter 3.50.3 et Java 21.
- Reste possible : ouvrir le jeu sur émulateur, relever les défauts, rédiger les notes de version. `google-services.json` est en place sur le portable ; le `.env` d'essai a été retiré.
- Si la Play Console refuse le code 19 (déjà utilisé) : passer au nombre suivant dans `pubspec.yaml` et reconstruire.
- À savoir : la nouvelle version demande Android 7 au minimum (Android 6 pour la 2.2.0). Les téléphones sous Android 6 garderont l'ancienne.

**Sur le PC fixe**
- F1 : dans `V:\DEV\PROJETS\applications_mobile\PaperClip2`, lancer `git status`. S'il y a du travail non enregistré : s'arrêter et le montrer à Kinder (il peut manquer dans la version en ligne).
- F2 : `git fetch`, `git switch claude/mise-a-niveau-android-16`, puis `git pull --ff-only`.
- F3 : vérifier la présence, sans lire leur contenu, de `.env`, `android/app/google-services.json`, `android/key.properties` et de la clé de signature dans `V:\DEV\keys\`. Attention : sans `key.properties`, le paquet se construit quand même, mais avec une signature d'essai que Google refuse. L'emplacement exact de `key.properties` sur le PC fixe est à vérifier : il n'est cité dans aucune liste de transfert.
- F4 : `flutter pub get`, puis `dart run build_runner build` (1 fichier `.g.dart` hors dépôt, nécessaire à l'application), puis `flutter build appbundle --release`. Si « Unsupported class file major version » apparaît, Java est trop récent : `flutter config --jdk-dir` vers un Java 21 (ou 17), puis relancer.
  Sur le PC fixe (constat du 2026-12-30) : la construction demande le Flutter 3.41.4 (`G:\DEV_RAPIDE\flutter-3.41.4\flutter\bin\flutter`), le 3.50.1 par défaut refusant Gradle 8.7 ; `JAVA_HOME` = `C:\Program Files\Android\Android Studio\jbr`. Les fichiers `windows/flutter/generated_*` modifiés par la construction sont à remettre en l'état (`git checkout -- windows/flutter`).
- F5 : contrôler le paquet `build/app/outputs/bundle/release/app-release.aab` : numéro de version, cible Android 16 (API 36), signature autre que celle d'essai.
- F6 (Kinder) : envoyer d'abord le paquet en **test interne** dans la Play Console, installer depuis le Play Store sur un téléphone qui a la version 2.2.0 avec une partie en cours, et vérifier : la partie est retrouvée, la connexion Google et la sauvegarde en ligne fonctionnent. Un paquet installé à la main ne peut pas remplacer la version du Play Store : seul ce passage teste la vraie mise à jour.
- F7 (Kinder) : passer en production.

**Pour rapporter les clés sur le portable** : `transfert_usb.ps1 -Cle E:` sur le PC fixe, puis `-Cle E: -Restaurer` sur le portable. Il ne copie ni `V:\DEV\keys\` ni le `key.properties` de PaperClip2, et ne remplace jamais un fichier déjà présent (retirer avant un `.env` d'essai).

## 10. AUDIT DE REPRISE (2026-08-06)
**Constat :** ce fichier et `CHANGELOG.md` viennent d'être mis à jour aujourd'hui (session close, validée par Kinder). `graphify-out/GRAPH_REPORT.md` existe (234 fichiers, 2257 nœuds, 81 communautés) mais date de la veille (2026-08-05) — cohérent avec la note « Graphe mis à jour : non » en section 8. Aucun écart supplémentaire trouvé entre la doc et l'état du code lors de cet audit ; le projet est le mieux tenu du périmètre audité jusqu'ici (méthode déjà respectée : graphify actif, backlog priorisé, décisions figées à jour).