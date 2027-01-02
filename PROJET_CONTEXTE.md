# PROJET_CONTEXTE — PaperClip2

> Emplacement : racine du projet
> Source de vérité absolue — lire EN ENTIER avant toute action.
> Toute décision technique qui contredit ce fichier est interdite.

**Famille** : Perso
**Dernière mise à jour** : 2027-01-02

---

## STATUT — fait foi pour les statuts (lu par Pilotage)

```
STATUT DU PROJET : En production
MISSION : Sauvegarde à deux téléphones (3.1.1) — En chantier (la 3.1.0 reste en attente du test de Kinder)
REPRISE
  Fait : 2.3.0 en production sur le Play Store ; « Refonte ClipFactory » (3.0.0, code 20) fusionnée dans main et close par la validation écrite de Kinder le 2027-01-01 ; paquet et APK 3.0.0 construits le même jour sur le PC fixe
  3.1.0 : étapes 1 à 3 sur 7 faites et contrôlées ; étapes 4 à 7 faites et contrôlées (section 9, suivi)
  Vérification finale réussie le 2027-01-02 (448 essais), documentation à jour ; fusion dans main sur l’accord écrit de Kinder le 2027-01-02 ; paquet signé 3.1.0 (code 21) construit et contrôlé le même jour
  Reste : l'accord de fusion de la 3.1.1, puis l'essai sur téléphone par Kinder (test interne Play Store) et sa validation écrite, pour la 3.1.0 et la 3.1.1. « Sécuriser les comptes de test » reste en attente du test de Kinder : Kinder change le mot de passe de test exposé, puis valide. Les deux défauts de sauvegarde à deux téléphones sont corrigés en 3.1.1 ; deux défauts gênants restent à juger avant la production (section 9). Jamais essayé sur un vrai téléphone
  3.1.1 : plan et critères validés par Kinder le 2027-01-02 (section 9), lancé sans attendre son essai de la 3.1.0 ; 3 étapes faites ; vérification finale réussie le 2027-01-02 (6 critères sur 6 en essais simulés, 487 essais) ; paquet signé 3.1.1 (code 22) construit et contrôlé (build/paquets/)
  Prochaine action : Kinder donne ou refuse son accord écrit de fusion ; puis envoie la 3.1.1 en test interne (elle contient la 3.1.0) et fait les deux essais
  Branche : mission/3.1.1-sauvegarde-deux-telephones (Kinder2149/PaperClip2)
  Date : 2027-01-02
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
│   ├── screens/           # bootstrap, welcome, main (quatre onglets), conversation_screen.dart (historique avec Camille), level_up_screen.dart (écran de niveau), ending (scène de fin), profile, conflict_resolution ; panels/ (production, marché, recherches, lab_panel.dart pour le Labo, progression, statistiques)
│   ├── widgets/           # barre du haut et réglages, cartes communes (design_system/game_cards.dart, design_system/bonus_card.dart pour les bonus actifs), derniers messages (story/), fenêtres (dialogs/), annonces, sauvegarde
│   ├── dialogs/           # confirmation de la nouvelle version
│   ├── theme/             # couleurs (qui s'éteignent : game_tone.dart) et polices
│   ├── models/            # GameState, niveaux, histoire, camille_events.dart (douze événements), ancienne partie, sauvegardes, statistiques, annonces
│   ├── managers/          # joueur, fabrication, marché, métal, recherches, agents, monnaies rares, recommencement
│   ├── gameplay/, agents/ # tour de jeu et actions des agents
│   ├── controllers/       # boucle de jeu
│   ├── services/          # sauvegarde (persistence/, save_system/, cloud/), connexion (auth/), Google Play (google/), progression (dont progression/active_bonuses.dart), son, notifications
│   ├── constants/         # game_config.dart (réglages), story_texts.dart (tous les messages de l'IA), noms de rangement
│   └── domain/, presentation/, core/, utils/
├── functions/             # Backend Firebase Functions (TypeScript) : src/index.ts, GET/PUT/DELETE /enterprise/:uid
├── test/
│   ├── unit/              # Un fichier par étape de la refonte ; 3.1.0 : metal_taux_etape1, conversation_etape2, niveau_etape3, labo_etape4, evenements_etape5, bonus_etape6, textes_etape7 et versions_etape7 (_test.dart) ; parcours_complet_test.dart, corrections_test.dart (un groupe par défaut de la vérification), demarrage_test.dart (démarrage et retour au jeu), deux_telephones_test.dart (3.1.1, sauvegarde à deux téléphones), vraie_application.dart (l'application complète sur un téléphone factice), simulateur.dart, ecran_principal.dart, faux_services.dart, anciennes_parties/
│   └── persistence/       # Tests HTTP multi-appareils
└── PROJET_CONTEXTE.md     # Ce fichier
```

**Nombre de services :** 81 fichiers de services et de gestionnaires (100 avant le ménage de la refonte), au-dessus de la limite de 20. Les regrouper serait une mission à part (voir section 9).

**Flux principal :**
```
Démarrage → BootstrapScreen → AppBootstrapController
  → lire la partie du téléphone (convertie si elle est ancienne)
  → décider avec la version en ligne (6 secondes au plus, sauf choix demandé au joueur)
  → ouvrir la partie et compter l'absence, une seule fois
  → une entreprise : MainScreen ; aucune : WelcomeScreen
  → messages l'un après l'autre : mise à jour, « Bon retour », histoire
Retour d'arrière-plan → GameRuntimeCoordinator : relire la partie en ligne (2 s au plus), puis même calcul d'absence, au même endroit
```

---

## 4. FONCTIONNALITÉS

### ✅ Stables (ne pas toucher sans raison)

- Le joueur est l'IA : histoire en cinq chapitres, couleurs qui s'éteignent
- Quatre onglets : Production au départ ; Marché (prix, concurrent, ventes, métal restant sur Terre) au niveau 5 ; Améliorations (recherches en euros, Réputation) au niveau 7 ; Labo (points d'innovation, quantum, agents, formation, recherches permanentes) au niveau 12, ou dès le départ pour qui a déjà recommencé (3.1.0, non publiée)
- Conversation avec Camille : derniers messages en haut des onglets, historique complet d'un appui, sans saisie (3.1.0)
- Écran de niveau plein écran : nouveauté, prime, augmentations, message à Camille (3.1.0)
- Douze événements annoncés par Camille, un seul à la fois (3.1.0)
- Carte « bonus actifs » dépliable dans Production et Marché (3.1.0)
- Quantité de métal choisie par le joueur (100, 1 000, 10 000, Plein), taux affichés (3.1.0)
- Progression et statistiques derrière le badge de niveau, réglages derrière la roue dentée
- Fin provisoire à la pénurie de métal, puis nouvelle version de l'IA avec des bonus (recherches permanentes, quantum, points d'innovation)
- Les absences comptent jusqu'à 12 heures
- Anciens joueurs : ancienne partie archivée, nouvelle partie avec bonus et message
  (refonte complète : faite, non publiée, non essayée sur téléphone)
- Sauvegarde locale (SharedPreferences) avec système de backup automatique
- Sauvegarde cloud Firebase (push/pull) via Cloud Functions
- Authentification Google (Firebase Auth + google_sign_in v7)
- Sync multi-appareils au login (onPlayerConnected)
- Deux téléphones sur le même compte : rien n'est remplacé sans le choix du joueur, et ce qui a été fait sur l'autre téléphone est repris au retour dans le jeu (3.1.1, non publiée ; les deux téléphones doivent avoir cette version)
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
| 2027-01-01 | D1, Conversation : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D2, Qui parle quand : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D3, Silence de Camille : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D4, Écran de niveau : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D5, Prime : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D6, Augmentations : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D7, Métal : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D8, Taux : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D9, Bonus actifs : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D10, Améliorations : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D11, Labo : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | D12, Événements : détail en section 9 | Conversation et progression, figée par Kinder le 2027-01-01 |
| 2027-01-01 | Modifie trois décisions du 2026-12-31 : quatre onglets au lieu de trois ; agents dans le Labo ; conversation avec historique à la place des messages courts en haut | Conversation et progression, figée par Kinder le 2027-01-01 |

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

**2027-01-02, clôture de la 3.1.1** : vérification finale réussie par une session neuve (6 critères sur 6 en essais simulés, aucun défaut bloquant) ; paquet signé 3.1.1 (code 22) et APK construits et contrôlés, dans `build/paquets/` avec le 3.1.0 conservé ; documentation à jour. Non publiée, non essayée sur téléphone, non fusionnée.

**Session précédente (2027-01-02), documentation de la 3.1.0** : vérification finale réussie (448 essais, construction d'essai 3.1.0+21) ; fiche, README, CHANGELOG, notes de version (`play-store/notes-3.1.0.txt`) et carte du code mis à jour. Non publiée, non essayée sur téléphone, en attente de l'accord de fusion.

**Session précédente (2026-08-06)**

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

- Corrigés en 3.1.1 (essais simulés) : les deux défauts de sauvegarde (achats d'un téléphone remplacés par la partie de l'autre ; partie en ligne remplacée avant la réponse à « Deux parties trouvées »).
- Gênant (3.1.1) : sur réseau lent avec deux téléphones, deux « Bon retour » possibles, le premier montrant des gains abandonnés (`game_runtime_coordinator.dart`, vers les lignes 121-129).
- Gênant (3.1.1) : après « Créer une autre entreprise », une entreprise en ligne inconnue de ce téléphone peut revenir à la place de la nouvelle, sans message.
- Mineurs (3.1.1) : « Supprimer l'entreprise » efface aussi en ligne une entreprise jamais montrée à ce téléphone ; un second message « Erreur réseau » peut suivre « Pas de connexion ».
- Sans essai (3.1.1) : recommencement repris par l'autre téléphone, suppression d'entreprise, texte « Pas de connexion ».
- Mineurs : nom d'entreprise long illisible sur l'écran de choix ; nom avec « & » refusé sans explication.
- Paquet 3.0.0 (code 20) : construit le 2027-01-01 depuis `main` avec un `.env` de production, ainsi qu'un APK ; vérifiés : version, cible Android 16, signature. Non essayé sur téléphone. Reste F6 et F7.

### Conversation et progression (3.1.0) : plan validé par Kinder le 2027-01-01

> Écrit le 2027-01-01 à partir des retours de Kinder. Maquette : `media/2027-01-01_maquette-conversation.png`. Lancé sans attendre « Sécuriser les comptes de test », qui reste ouverte. Une étape par session neuve, dans l'ordre.

**Constats mesurés (simulateur, joueur de référence, partie de 4 jours)**
- La quantité de métal proposée change 132 fois par partie : elle suit la place disponible et retombe à 100 dès que l'argent manque. C'est la cause de la confusion.
- Le prix du métal n'est pas aléatoire : il monte de 10 € à 50 € les 100 à mesure que la Terre se vide, mais rien ne le dit.
- Une absence fait gagner jusqu'à 11 niveaux d'un coup ; la partie finit au niveau 42. Le temps réellement joué est d'environ 2 h 15, par passages de 5 à 10 minutes.
- Base saine : 276 tests réussis avec Flutter 3.41.4. Avec Flutter 3.50.3, 8 tests échouent sans que le jeu soit modifié : ne pas utiliser cette version.

**Décisions (figées le 2027-01-01)**

| N° | Sujet | Décision |
|---|---|---|
| D1 | Conversation | Fil du jeu entre l'IA (le joueur) et un seul humain, Camille, qui remplace « les créateurs ». Les deux derniers messages en haut des onglets (un seul sur petit écran) ; un appui ouvre tout l'historique, gardé dans la sauvegarde. Aucun champ de saisie. Les messages existants sont répartis entre les deux voix |
| D2 | Qui parle quand | L'IA : un message par niveau, affiché sur l'écran de niveau. Camille : réactions, alertes (plus de métal, ventes coupées, paliers de métal de la Terre) et événements |
| D3 | Silence de Camille | L'histoire figée est gardée : Camille cesse d'écrire sous 18 % de métal. Ensuite, alertes et événements arrivent en « Réponse automatique de Camille » ; le « S'il te plaît » reste son dernier vrai message |
| D4 | Écran de niveau | Plein écran à chaque niveau : nouveauté s'il y en a une, prime, augmentations, message à Camille. Plusieurs niveaux d'un coup : un seul écran (« Niveaux 7 à 17 »), primes additionnées, messages des niveaux qui ouvrent quelque chose et du dernier. Après « Bon retour ». « Continuer » s'active après une seconde, contre les appuis involontaires. Il remplace les annonces de niveau |
| D5 | Prime | 10 € au niveau 2, puis ×1,35 par niveau, arrondie ; 45 € au niveau 3 (premier automate, comme aujourd'hui) |
| D6 | Augmentations | Par niveau : production +5 points et demande +10 % (déjà en place, invisibles), place pour le métal +5 points (nouveau) |
| D7 | Métal | La quantité est choisie par le joueur (100, 1 000, 10 000, Plein) et ne change jamais seule ; le choix est gardé. « Plein » remplit la place, dans la limite de l'argent et du métal restant. Argent insuffisant : bouton grisé et « Il manque … ». Prix aux 100 et raison de sa hausse toujours affichés. Achat automatique et agent acheteur gardent leur calcul actuel |
| D8 | Taux | Production : trombones par seconde, métal consommé par seconde, durée restante du stock, gains par seconde. Marché : fabriqués, vendus, stock et sa variation, gains, et une phrase de conseil |
| D9 | Bonus actifs | Carte dépliable dans Production et Marché : chaque source (niveau, recherches, permanentes, agents, événement) avec sa valeur, et le temps restant quand elle est temporaire |
| D10 | Améliorations | Seulement les recherches en euros, en trois menus déroulants avec icône : Marché, Production, Métal. Chacun affiche les recherches acquises et celles à portée. Un seul ouvert à la fois |
| D11 | Labo | Quatrième onglet : points d'innovation, quantum, agents, formation, recherches permanentes. Ouvert au niveau 12, avec les points de l'ancien niveau 7 ajoutés à ceux du niveau 12 (25 et 15). Ouvert dès le départ pour qui a déjà recommencé ou reçu le bonus d'ancien joueur. Points et quantum n'apparaissent nulle part avant |
| D12 | Événements | Un seul à la fois, à partir du niveau 5, toutes les 5 à 8 minutes de jeu réel, 2 à 3 minutes chacun. Le premier est un bonus ; jamais deux malus de suite ; jamais de malus qui bloque une partie. Aucun ne commence pendant une absence ; celui en cours s'y termine |

**Les douze événements (D12)**

| Événement | Effet | Arrive quand |
|---|---|---|
| Commande d'une école | demande +50 %, 3 min | niveau 5 |
| Donateur | 2 minutes de gains, 20 € au moins | niveau 5, peu d'argent |
| Métal en promotion | métal −30 %, 3 min | niveau 5 |
| Technicien de passage | automates +25 %, 3 min | 5 automates |
| Vidéo virale | demande doublée, 2 min | niveau 10 |
| Ferraille récupérée | 10 % de la place en métal, pris sur la Terre | moins de 75 % de métal sur Terre |
| Pénurie de métal | métal +50 %, 3 min | niveau 8 |
| Facture d'électricité | 1 minute de gains, 10 % de l'argent au plus | niveau 8, plus probable avec beaucoup d'automates |
| Coupure de courant | automates −30 %, 2 min | 8 automates |
| Concurrent qui casse ses prix | prix concurrent −25 %, 3 min | niveau 8 |
| Attaque de nos systèmes | demande −40 %, 2 min | niveau 10 |
| Mauvaise presse | demande −25 %, 3 min | prix trop haut, ou moins de 50 % de métal sur Terre |

**Décisions figées du 2026-12-31 modifiées par ce plan** : trois onglets → quatre ; agents dans Améliorations → Labo ; messages courts en haut → conversation avec historique. Tout le reste est gardé : cinq chapitres, fin, couleurs qui s'éteignent, « Produire » toujours visible, partie de 3 à 5 jours, aucun nouveau paquet.

**Hors du plan** : les deux défauts de sauvegarde à plusieurs téléphones (liste « reste à faire avant la production »), Google Play Games, le regroupement des 79 services.

| N° | Étape | Décisions | Niveau de modèle | Critères visibles |
|---|---|---|---|---|
| 1 | Métal clair et taux | D7, D8 | moyen | la quantité ne change que si le joueur la change, et reste après fermeture ; le prix aux 100 et la raison de sa hausse sont lisibles ; Production et Marché montrent tous les taux de D8 ; les chiffres affichés correspondent à ce qui se passe en une minute de jeu ; « Produire » reste visible sur petit écran |
| 2 | Conversation | D1, D2 (Camille), D3 | fort | les derniers messages sont en haut de chaque onglet ; un appui ouvre tout l'historique, dans l'ordre ; on distingue au premier regard l'IA de Camille ; l'historique revient après fermeture et après passage par la sauvegarde en ligne ; une partie 3.0.0 s'ouvre sans perte ; aucune saisie possible ; manquer de métal déclenche un message de Camille, sans répétition ; sous 18 % de métal, seules des réponses automatiques arrivent, sauf le « S'il te plaît » |
| 3 | Écran de niveau | D2 (IA), D4, D5, D6 | fort | chaque niveau montre son écran, sa prime réellement reçue et ses augmentations réellement appliquées ; une nuit d'absence donne un seul écran ; recharger la partie ne redonne aucune prime ; taper vite sur « Produire » ne ferme pas l'écran ; le message envoyé se retrouve dans la conversation ; chaque niveau de 2 à 45 a son propre message |
| 4 | Améliorations et Labo | D10, D11 | fort | trois menus déroulants avec icône ; une recherche achetée met à jour les compteurs ; le Labo affiche « Niveau 12 » avec un cadenas puis s'ouvre ; aucun point ni quantum visible avant ; un joueur qui a recommencé y accède dès le départ ; tous les agents et recherches d'aujourd'hui restent accessibles |
| 5 | Événements | D12 | fort | chaque événement arrive par un message de Camille avec effet et durée ; son effet se voit sur les taux et s'arrête à l'heure dite ; premier événement favorable ; jamais deux malus de suite ; aucun malus ne bloque une partie ; fermer puis rouvrir le jeu ne relance ni n'efface l'événement ; aucun ne commence pendant une absence |
| 6 | Bonus actifs | D9 | moyen | acheter une recherche l'ajoute aussitôt à la liste ; un agent ou un événement y apparaît avec son temps restant puis disparaît ; les valeurs affichées, combinées, donnent le taux affiché |
| 7 | Rythme et textes | toutes | fort | joueur de référence : fin en 3 à 5 jours, premier automate en 1 à 2 minutes, Marché dans le premier quart d'heure, Labo le premier jour ; chaque nouvelle version plus rapide que la précédente ; une partie complète jouée sans erreur ; tous les textes relus ensemble : tutoiement, ton de l'histoire, fin non dévoilée, rien de coupé sur petit écran |

**Suivi des étapes**

| N° | Résultat | Note |
|---|---|---|
| 1 | Réussie au contrôle le 2027-01-01 | Petits défauts pour l'étape 7 : petit écran en texte agrandi, bouton d'achat de métal à faire défiler ; coupures de ligne maladroites ; boutons un peu bas pour le doigt ; « Il manque » peu contrasté ; icône du métal absente en petit écran ; ventes annoncées 8 % sous le réel quand le prix est trop haut. Un test de persistance échoue faute de compte de test sur ce poste (attendu) ; un autre échec vu une seule fois, non identifié |
| 2 | Réussie au contrôle le 2027-01-01 (8 critères sur 8) | Sauvegarde en ligne et partie 3.0.0 prouvées par des essais simulés, pas avec le vrai service ni un vrai fichier. Petits défauts pour l'étape 7 : en petit écran avec texte agrandi, achats et améliorations à faire défiler ; la mention « toucher pour tout lire » disparaît sur petit écran |
| 3 | Réussie au contrôle le 2027-01-01 (6 critères sur 6) | Pour l'étape 7 : joueurs les plus rapides à 3,17 jours (seuil d'essai abaissé de 3,3 à 3,1) ; en texte agrandi, rien n'indique qu'il faut faire défiler ; les messages des niveaux 38 et 39 laissent deviner la suite, à juger par Kinder. Le niveau 12 n'annonce pas encore le Labo (étape 4) |
| 4 | Réussie au contrôle le 2027-01-01 (tous les critères, dont les 60 recherches et 5 agents accessibles) | Ajout à D11 à signaler à Kinder : le Labo est aussi ouvert à une partie 3.0.0 qui a déjà gagné ses points au niveau 7 (elle reçoit quand même 25 et 15 au niveau 12). Profil modifié sans essai. Nouveaux fichiers : lib/screens/panels/lab_panel.dart (ex agents_panel.dart), test/unit/labo_etape4_test.dart |
| 5 | Réussie au contrôle le 2027-01-01 (7 critères sur 7) | À signaler à Kinder : bulles colorées aussi en haut des onglets ; pendant un événement sur le métal, sa raison remplace « la Terre se vide ». Un bonus ou malus de demande peut ne changer aucun chiffre au Marché (à rendre visible à l'étape 6). Étape 7 : un concurrent peut casser ses prix après le niveau 29, qui annonce leur fermeture. Nouveaux fichiers : lib/models/camille_events.dart, test/unit/evenements_etape5_test.dart |
| 6 | Réussie au contrôle le 2027-01-01 (4 critères sur 4 ; 411 essais réussis) | Petits défauts : liste « Et aussi » redondante qui gonfle le compte ; « Par trombone » arrondi à 2 décimales masque un bonus ; liste longue quand tout est acquis. Nouveaux fichiers : lib/services/progression/active_bonuses.dart, lib/widgets/design_system/bonus_card.dart, test/unit/bonus_etape6_test.dart |
| 7 | Réussie au second contrôle le 2027-01-02 | Premier contrôle échoué sur « chaque nouvelle version plus rapide », corrigé : +12 % de production, demande et place par version, Mémoires de 10 à 6 %, métal de la Terre de 16,5 à 17,5 M. À signaler à Kinder : la fin vue par le joueur peut tomber plus tard selon l'heure où il relance ; une partie 3.0.0 affiche environ 6 points de métal en moins ; nouveaux messages des niveaux 29, 38 et 39. Petit écran en texte agrandi : l'achat d'automate reste à faire défiler. Nouveaux fichiers : test/unit/textes_etape7_test.dart, test/unit/versions_etape7_test.dart |


**Livraison (2027-01-02)** : paquet 3.0.0 remplacé par le paquet 3.1.0 (code 21, cible Android 16, signature PaperClip2), `build/app/outputs/bundle/release/app-release.aab` sur le PC fixe. Essai du téléphone à faire : reprise de la vraie partie et sauvegarde en ligne, vraie nuit d'absence, événement avec fermeture du jeu, taille des boutons.

**Consignes de la conversation mère**
1. Elle ne code pas : elle confie chaque étape à un sous-agent neuf, une à la fois, dans l'ordre. Niveau « fort » : Opus ; « moyen » : Sonnet.
2. Chaque sous-agent reçoit : cette section, la maquette, son étape, ses critères, le bilan des étapes précédentes. Il lit la section 5 et la section 6, modifie l'existant avant de créer, garde tous les tests verts et ajoute ceux de son étape.
3. Après chaque étape : un second sous-agent neuf, qui n'a pas vu le travail, contrôle chaque critère sur des captures de l'écran (360×640 et 412×915, textes normaux et agrandis). Échec : correction, puis nouveau contrôle.
4. Étape réussie : la mère enregistre, envoie la branche, note le résultat ici et passe à la suivante sans attendre Kinder.
5. Arrêts autorisés seulement : contradiction grave avec une décision figée ; clé, paiement ou conditions ; action irréversible ; deux échecs de suite au contrôle d'une même étape.
6. Après l'étape 7 : vérification finale par un sous-agent neuf sur tous les critères, documentation, version 3.1.0 (code 21), bilan en langage fonctionnel (critère, réussi ou échoué) avec captures. Puis demande à Kinder de son accord écrit pour fusionner. Jamais de fusion avant.
7. Outils : Flutter 3.41.4 (à installer), copie de `env.example` en `.env`, `flutter pub get`, `dart run build_runner build`. Ne pas enregistrer les fichiers modifiés par ces commandes. Le paquet signé se construit sur le PC fixe.

### Sauvegarde à deux téléphones (3.1.1, code 22) : plan validé par Kinder le 2027-01-02

> Corrige les deux défauts de la liste « reste à faire avant la production ». Lancé sans attendre l'essai de la 3.1.0 (dérogation de Kinder à R29) ; pas de relais à 120 000 jetons (dérogation). Une étape par session neuve, dans l'ordre.

| N° | Étape | Niveau | Critères visibles | Preuve | Périmètre (lib/) |
|---|---|---|---|---|---|
| 1 | Rien n'est remplacé sans le choix du joueur | Opus | se connecter en pleine partie, compte ayant déjà une autre entreprise : « Deux parties trouvées » s'affiche ; sans réponse, fermer puis rouvrir : les deux parties sont toujours proposées ; la partie choisie est celle qui s'ouvre | N1, essais à deux téléphones simulés | services/persistence/game_persistence_orchestrator.dart, services/app_bootstrap_controller.dart, test/unit/ |
| 2 | Retrouver ce qui a été fait sur l'autre téléphone | Opus | achat sur A (même sans nouveau trombone), retour sur B resté ouvert : l'achat est là, sans question ; B a joué hors connexion pendant que A jouait : la question est posée ; avec un seul téléphone, après mise à jour, fermetures et coupures réseau : la question n'apparaît jamais | N1, idem | étape 1 + services/persistence/old_games.dart, services/game_runtime_coordinator.dart |
| 3 | Clôture | Sonnet | tout le banc vert, vérification finale par session neuve, paquet signé 3.1.1 construit | N3 + vérificateur | documentation, pubspec.yaml |

**Suivi** — étape 1 : réussie en essais simulés le 2027-01-02 (461 essais). Nouveau fichier : test/unit/deux_telephones_test.dart. Élargissement : une ligne dans screens/welcome_screen.dart (« Créer une autre entreprise » effaçait la partie en ligne). Nouveau message « Pas de connexion : les deux parties sont gardées. Je te redemanderai. » Essai instable antérieur à la mission : histoire_etape4_test « un message à chaque palier » (événement tiré au hasard).

**Suivi** — étape 2 : réussie en essais simulés le 2027-01-02 (487 essais). Limites : certains achats ne partent qu'au départ du jeu ou toutes les 5 minutes ; à la première ouverture après mise à jour (sans repère), la partie qui a plus de trombones et la date la plus récente gagne sans question ; question possible par prudence si un envoi n'a pas été confirmé ; au retour, production figée 2 s au plus.

**Suivi** — étape 3 : vérification finale réussie le 2027-01-02 (6 critères sur 6 en essais simulés) ; paquet signé 3.1.1 (code 22, cible Android 16, signature PaperClip2), `build/paquets/paperclip2-3.1.1-22.aab` et `.apk` sur le PC fixe.

**Conception (pour les exécutants)** — côté téléphone seulement, aucune mise en ligne du service (il reste une fenêtre de quelques secondes entre lecture et envoi, acceptée).
- Repère gardé sur le téléphone : date `updated_at` et entreprise de la dernière partie en ligne connue (après envoi réussi ou reprise), et « tout ce que ce téléphone a joué est-il parti ? ». Noter le repère de l'envoi (date propre de l'instantané) AVANT d'envoyer, pour qu'une réponse perdue ne fasse pas prendre son propre envoi pour celui d'un autre téléphone.
- Avant chaque envoi (`_prepareOnlineSlot`) : autre entreprise en ligne, ou repère différent → ne pas envoyer, passer par la comparaison.
- Repère changé et rien de non envoyé ici → reprendre la partie en ligne sans question ; avec du non envoyé → « Deux parties trouvées ».
- Tant que la comparaison après connexion n'est pas faite ou que la question n'a pas de réponse (même reportée) : aucun envoi en ligne.
- Sans repère (première ouverture après mise à jour) : règle actuelle, mais à trombones égaux la date décide ; si avance et date se contredisent, demander.
- Retour d'arrière-plan : relire toujours, sans le réglage `FEATURE_CLOUD_PER_PARTIE` (`game_runtime_coordinator.dart`), AVANT de compter l'absence, et poser la question si besoin.
- `screens/conflict_resolution_screen.dart` seulement si un texte change (alors « design touché »).

**À savoir** : les deux téléphones doivent avoir la nouvelle version ; ouverts en même temps, le second pose la question en pleine partie ; choisir une partie efface l'autre pour toujours. Hors plan : une entreprise supprimée sur un téléphone peut être recréée par l'autre.

### Publication de ClipFactory : marche à suivre (écrite le 2026-12-29)

**Sur le portable, sans attendre le PC fixe**
- Fait le 2026-12-29 : version montée à 2.3.0+19 ; construction réussie avec Flutter 3.50.3 et Java 21.
- Reste possible : ouvrir le jeu sur émulateur, relever les défauts, rédiger les notes de version. `google-services.json` est en place sur le portable ; le `.env` d'essai a été retiré.
- Si la Play Console refuse le code 19 (déjà utilisé) : passer au nombre suivant dans `pubspec.yaml` et reconstruire.
- À savoir : la nouvelle version demande Android 7 au minimum (Android 6 pour la 2.2.0). Les téléphones sous Android 6 garderont l'ancienne.

**Sur le PC fixe**
- F1 : dans `V:\DEV\PROJETS\applications_mobile\PaperClip2`, lancer `git status`. S'il y a du travail non enregistré : s'arrêter et le montrer à Kinder (il peut manquer dans la version en ligne).
- F2 : `git fetch`, `git switch main`, puis `git pull --ff-only`.
- F3 : vérifier la présence, sans lire leur contenu, de `.env`, `android/app/google-services.json`, `android/key.properties` et de la clé de signature dans `V:\DEV\keys\`. Attention : sans `key.properties`, le paquet se construit quand même, mais avec une signature d'essai que Google refuse. L'emplacement exact de `key.properties` sur le PC fixe est à vérifier : il n'est cité dans aucune liste de transfert.
- F4 : `flutter pub get`, puis `dart run build_runner build` (1 fichier `.g.dart` hors dépôt, nécessaire à l'application), puis `flutter build appbundle --release`. Si « Unsupported class file major version » apparaît, Java est trop récent : `flutter config --jdk-dir` vers un Java 21 (ou 17), puis relancer.
  Sur le PC fixe (constat du 2026-12-30) : la construction demande le Flutter 3.41.4 (`G:\DEV_RAPIDE\flutter-3.41.4\flutter\bin\flutter`), le 3.50.1 par défaut refusant Gradle 8.7 ; `JAVA_HOME` = `C:\Program Files\Android\Android Studio\jbr`. Les fichiers `windows/flutter/generated_*` modifiés par la construction sont à remettre en l'état (`git checkout -- windows/flutter`).
- F5 : contrôler le paquet `build/app/outputs/bundle/release/app-release.aab` : numéro de version, cible Android 16 (API 36), signature autre que celle d'essai.
- F6 (Kinder) : envoyer d'abord le paquet en **test interne** dans la Play Console, installer depuis le Play Store sur un téléphone qui a la version 2.2.0 avec une partie en cours, et vérifier : la partie est retrouvée, la connexion Google et la sauvegarde en ligne fonctionnent. Un paquet installé à la main ne peut pas remplacer la version du Play Store : seul ce passage teste la vraie mise à jour.
- F7 (Kinder) : passer en production.

**Pour rapporter les clés sur le portable** : `transfert_usb.ps1 -Cle E:` sur le PC fixe, puis `-Cle E: -Restaurer` sur le portable. Il ne copie ni `V:\DEV\keys\` ni le `key.properties` de PaperClip2, et ne remplace jamais un fichier déjà présent (retirer avant un `.env` d'essai).

## 10. AUDIT DE REPRISE (2026-08-06)
**Constat :** ce fichier et `CHANGELOG.md` viennent d'être mis à jour aujourd'hui (session close, validée par Kinder). `graphify-out/GRAPH_REPORT.md` existe (234 fichiers, 2257 nœuds, 81 communautés) mais date de la veille (2026-08-05) — cohérent avec la note « Graphe mis à jour : non » en section 8. Aucun écart supplémentaire trouvé entre la doc et l'état du code lors de cet audit ; le projet est le mieux tenu du périmètre audité jusqu'ici (méthode déjà respectée : graphify actif, backlog priorisé, décisions figées à jour).