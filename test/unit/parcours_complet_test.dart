// Parcours complet, de la nouvelle partie à la nouvelle version de l'IA, sur le
// vrai écran principal et la vraie sauvegarde. Les attentes (argent, niveaux,
// métal mondial) sont raccourcies ; les gestes sont ceux du joueur.
import 'package:flutter_test/flutter_test.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/screens/panels/lab_panel.dart';
import 'package:paperclip2/screens/ending_screen.dart';
import 'package:paperclip2/services/persistence/game_persistence_orchestrator.dart';

import 'ecran_etape3_test.dart' show achat, allerA, laisserPasserAnnonces, toucher;
import 'ecran_principal.dart';
import 'faux_services.dart';
import 'histoire_etape4_test.dart' show metalRestant, passer;

void main() {
  testWidgets('de la première minute à la nouvelle version', (tester) async {
    final jeu0 = GamePersistenceOrchestrator.instance;
    final telephone = Telephone();
    telephone.ouvrir();
    jeu0.setCloudPort(FauxServiceEnLigne()..enPanne = true);

    // Nouvelle partie, premier trombone.
    var jeu = await ouvrirEcranPrincipal(tester);
    var etat = jeu.etat;
    await tester.tap(find.text('Produire'));
    await tester.pump();
    expect(etat.statistics.totalPaperclipsProduced, greaterThan(0));

    // Premier automate.
    etat.playerManager.updateMoney(200);
    await rafraichir(tester, etat);
    await toucher(tester, find.textContaining('Acheter un automate'));
    expect(etat.playerManager.autoClipperCount, 1);

    // Marché.
    monterAuNiveau(etat, GameConstants.MARKET_UNLOCK_LEVEL);
    await rafraichir(tester, etat);
    await laisserPasserAnnonces(tester);
    await allerA(tester, 'Marché');
    expect(find.textContaining('Métal restant sur Terre'), findsOneWidget);

    // Améliorations, puis un agent.
    monterAuNiveau(etat, GameConstants.UPGRADES_UNLOCK_LEVEL);
    etat.playerManager.updateMoney(100000);
    etat.addPointsInnovation(1000);
    etat.addQuantum(1000);
    await rafraichir(tester, etat);
    await laisserPasserAnnonces(tester);
    await allerA(tester, 'Améliorations');
    await ouvrirMenu(tester, 'Métal');
    await toucher(tester, achat('Stockage I'));
    await passer(tester, 1);
    await allerA(tester, 'Labo');
    await toucher(tester, achat('Agent acheteur', ecran: LabPanel));
    expect(etat.research.isAgentUnlocked('metal_buyer'), isTrue);
    expect(etat.activateAgent('metal_buyer'), isTrue);
    await passer(tester, 3);

    // Sauvegarde, fermeture, rechargement.
    await tester.runAsync(() => jeu0.saveGameById(etat));
    final id = etat.enterpriseId!;
    final trombones = etat.statistics.totalPaperclipsProduced;
    final quantum = etat.quantum;
    await jeu.fermer(tester);
    telephone.ouvrir();
    etat = GameState();
    await tester.runAsync(() => jeu0.loadGameById(etat, id));
    expect(etat.statistics.totalPaperclipsProduced, greaterThanOrEqualTo(trombones));
    expect(etat.playerManager.autoClipperCount, greaterThanOrEqualTo(1));
    expect(etat.quantum, quantum);
    expect(etat.research.isAgentUnlocked('metal_buyer'), isTrue);
    jeu = await ouvrirEcranPrincipal(tester, partie: etat);

    // Pénurie, puis scène de fin.
    etat.deactivateAgent('metal_buyer');
    monterAuNiveau(etat, 30);
    etat.statistics.setTotalPaperclipsProduced(800000);
    metalRestant(etat, 0);
    etat.playerManager.updateMetal(0);
    await rafraichir(tester, etat);
    await passer(tester, 30);
    expect(find.byType(EndingScreen), findsOneWidget);

    // Nouvelle version.
    await passer(tester, 13);
    await toucher(tester, find.text('Lancer la nouvelle version'));
    await passer(tester, 1);
    await tester.tap(find.text('Lancer'));
    await passer(tester, 3);
    expect(etat.resetCount, 1);
    expect(etat.statistics.totalPaperclipsProduced, 0);
    expect(etat.playerManager.autoClipperCount, 0);
    expect(find.byType(EndingScreen), findsNothing);
    expect(find.text('Produire'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await jeu.fermer(tester);
  });
}
