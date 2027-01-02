```
PROMPT DE VÉRIFICATION — Sauvegarde à deux téléphones (3.1.1) — projet PaperClip2
TYPE : finale

Tu es le vérificateur. Tu n'as pas codé cette mission. Tu ne modifies aucun fichier et tu ne corriges rien.

CRITÈRES DE FIN DE MISSION (écrits par l'IA au plan, validés par Kinder) :
Étape 1 « Rien n'est remplacé sans le choix du joueur »
1. se connecter en pleine partie, compte ayant déjà une autre entreprise : « Deux parties trouvées » s'affiche
2. sans réponse, fermer puis rouvrir : les deux parties sont toujours proposées
3. la partie choisie est celle qui s'ouvre
Étape 2 « Retrouver ce qui a été fait sur l'autre téléphone »
4. achat sur A (même sans nouveau trombone), retour sur B resté ouvert : l'achat est là, sans question
5. B a joué hors connexion pendant que A jouait : la question est posée
6. avec un seul téléphone, après mise à jour, fermetures et coupures réseau : la question n'apparaît jamais
Le critère de l'étape 3 « paquet signé 3.1.1 construit » vient après ta vérification : ne le juge pas.

CONTRÔLE RAPIDE : 1. le projet se lance et l'écran d'arrivée s'affiche ; 2. l'écran d'accueil avec « Créer une autre entreprise » (voisin le plus proche).

CE QUI A ÉTÉ FAIT ET TESTÉ (essais de test/unit/deux_telephones_test.dart, la vraie application sur un service en ligne de remplacement) :
- Étape 1 — critères 1 à 3 — réussi. Preuves : groupe « Se connecter en pleine partie, compte ayant déjà une autre entreprise » (en ligne moins ou plus avancée, question, fermeture, question, puis la partie choisie s'ouvre ; « service en panne à la connexion ») ; « choix reporté faute d'écran : aucun envoi, et la question revient » ; « Même entreprise, avance et date contraires » ; « A continue pendant que B réfléchit » ; « Réseau coupé au moment de la réponse » ; « A change d'entreprise pendant que B joue » ; « Créer une autre entreprise n'efface pas celle, inconnue ici, qui est en ligne » ; groupe « Un seul téléphone : jamais de question, toujours une sauvegarde en ligne ».
- Étape 2 — critère 4 : groupe « Achat sur A, retour sur B » (B ouvert ou fermé, réseaux court à très lent, absence comptée une fois ; allers-retours ; heures différentes ; action avant une réponse lente ; première ouverture après mise à jour).
- Critère 5 : groupe « B a joué hors connexion pendant que A jouait : la question est posée » (dont retour du réseau sans quitter le jeu, deux téléphones ouverts en même temps).
- Critère 6 : groupe « Un seul téléphone : la question n'apparaît jamais » (tirages de fermetures et coupures, mise à jour depuis la 3.1.0, réponse perdue, envoi lent, repère impossible à écrire).

NOUVEAUTÉS À VÉRIFIER EN PRIORITÉ :
- Aucun envoi en ligne tant que les parties ne sont pas comparées et que le joueur n'a pas répondu.
- Retour dans le jeu : la partie en ligne est relue avant de compter l'absence (2 s au plus) ; l'absence n'est comptée qu'une fois.
- Voisins : recommencement (nouvelle version de l'usine, qui a moins de trombones : vérifier dans le code qu'un autre téléphone la reprend bien) ; suppression d'entreprise ; « Créer une autre entreprise » ; choix reporté ; joueur avec un seul téléphone (jamais de question) ; message « Pas de connexion : les deux parties sont gardées. Je te redemanderai. »
- Base de données ou migration touchée : non (aucune mise en ligne du service ; un repère nouveau est gardé sur le téléphone).

PREUVES À LIRE :
- Code : lib/services/persistence/game_persistence_orchestrator.dart, lib/services/persistence/old_games.dart, lib/services/app_bootstrap_controller.dart, lib/services/game_runtime_coordinator.dart, lib/screens/welcome_screen.dart (une ligne)
- Essais : test/unit/deux_telephones_test.dart, test/unit/faux_services.dart, test/unit/simulateur.dart
- Résumé du banc (N3), code 3.1.1+22 sur la branche mission/3.1.1-sauvegarde-deux-telephones : 487 essais de test/unit réussis (420 hors corrections_test.dart, puis 67 de corrections_test.dart) ; construction d'essai Android (debug) réussie ; analyse : 355 remarques, préexistantes ; test/persistence non lancé (il appelle le vrai service en ligne) ; test/integration_test désactivé (.skip).
- Résultat du contrôle rapide : non fait à part ; les essais ouvrent l'application complète sur un téléphone factice.
- Design touché : non
- Comment lancer le projet (pour une preuve à demander) : G:\DEV_RAPIDE\flutter-3.41.4\flutter\bin\flutter test test/unit/deux_telephones_test.dart ; construction : même Flutter, `flutter build apk --debug`, JAVA_HOME = C:\Program Files\Android\Android Studio\jbr, puis `git checkout -- windows/flutter`.

LIMITES CONNUES :
- Aucun essai sur de vrais téléphones ni avec le vrai service.
- Certains achats ne partent en ligne qu'au départ du jeu ou toutes les 5 minutes.
- Première ouverture après la mise à jour (sans repère) : la partie qui a plus de trombones et la date la plus récente gagne sans question.
- Question possible par prudence si un envoi n'a pas été confirmé ; au retour, production figée 2 s au plus.
- Fenêtre de quelques secondes entre lecture et envoi, acceptée.
- Les deux téléphones doivent avoir la nouvelle version ; choisir une partie efface l'autre.
- Hors plan : une entreprise supprimée sur un téléphone peut être recréée par l'autre.
- Aucun essai à deux téléphones ne vise le recommencement ni la suppression d'entreprise ; le texte du message « Pas de connexion » n'est vérifié par aucun essai.
- Essai instable antérieur à la mission : histoire_etape4_test « un message à chaque palier » (réussi à ce passage).

TON TRAVAIL :
1. Juge chaque critère à partir du critère, du code et des résultats des parcours. Pas de capture par défaut.
2. Design non touché : pas de capture.
3. Ne rejoue pas les tests des étapes.
4. Un critère que tu n'as pas pu constater n'est jamais « réussi » : « non vérifié », avec la raison.

RENDU :
- Tableau : critère | verdict (réussi / échoué / non vérifié) | ce qui a été constaté, en français
- Contrôle rapide : fait, avec ce qui a été constaté
- L'écran exact que Kinder doit utiliser pour son test, et ce qu'il doit y voir
- Puis le bilan au format R15
```
