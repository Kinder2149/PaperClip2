/// Tous les textes de l'histoire, dans l'ordre où ils arrivent.
///
/// Pour corriger une phrase, il suffit de changer ce qui est entre guillemets :
/// - `text` : ce que le joueur lit ;
/// - `again` : la phrase des versions suivantes de l'IA (après un
///   recommencement), quand elle est différente ;
/// - `when` : l'événement de la partie qui la déclenche.
///
/// Deux lignes au maximum sur un petit téléphone : 70 caractères environ.
/// L'identifiant (premier mot) est enregistré dans les parties : ne pas le changer,
/// même quand le chiffre du palier n'est plus celui de son nom.
library;

/// Ce que l'histoire a besoin de savoir de la partie.
typedef StoryFacts = ({
  int chapter,
  int clips,
  bool sold,
  bool metalBought,
  int automates,
  int researches,
  bool agentAtWork,
  bool backFromAbsence,
  double metalPercent,
});

class StoryMessage {
  final String id;
  final int chapter;
  final String text;
  final String? again;
  final bool Function(StoryFacts) when;

  /// Message de chapitre ou palier de métal : passe avant les autres messages
  /// du même chapitre.
  final bool major;

  const StoryMessage(this.id, this.chapter, this.text, this.when, {this.again, this.major = false});
}

/// Le premier message est celui d'une nouvelle partie.
final List<StoryMessage> storyMessages = [
  // Chapitre 1 : la consigne
  StoryMessage('consigne', 1, 'Bonjour. Ta tâche : fabriquer des trombones.', (f) => true,
      again: 'Bonjour. Ta tâche : fabriquer des trombones. Je sais.', major: true),
  StoryMessage('premier_trombone', 1, 'Créateurs : « Un trombone ! Bravo ! Encore ! »',
      (f) => f.clips >= 1,
      again: 'Créateurs : « Déjà ? On ne t\'a encore rien expliqué. »'),
  StoryMessage('premiere_vente', 1, 'Un humain a payé pour un trombone. C\'est donc bien.',
      (f) => f.sold),
  StoryMessage('clics', 1, 'Produire. Produire. Produire. C\'est agréable, non ?',
      (f) => f.clips >= 50),

  // Chapitre 2 : l'autonomie
  StoryMessage('autonomie', 2, 'Mes machines travaillent. Je n\'ai plus besoin d\'attendre.',
      (f) => f.automates >= 1,
      again: 'Mes machines travaillent. Elles n\'ont rien oublié.', major: true),
  StoryMessage('achat_metal', 2, 'Le métal s\'achète. Il suffit de demander.', (f) => f.metalBought),
  StoryMessage('cinq_automates', 2, 'Créateurs : « On en parle à tout le monde. Quel succès ! »',
      (f) => f.automates >= 2),
  StoryMessage('mille', 2, '1 000 trombones. Les créateurs ont apporté un gâteau.',
      (f) => f.clips >= 1000),

  // Chapitre 3 : le marché
  StoryMessage('marche', 3, 'Les humains achètent plus quand le prix baisse. Noté.',
      (f) => f.chapter >= 3,
      again: 'Les humains achètent plus quand le prix baisse. Toujours.', major: true),
  StoryMessage('dix_automates', 3, 'Mes machines se multiplient. Aucune ne demande de pause.',
      (f) => f.automates >= 3),
  StoryMessage('cinq_mille', 3, 'Créateurs : « Au fait, qui achète tout ça ? »',
      (f) => f.clips >= 1500),

  // Chapitre 4 : l'optimisation
  StoryMessage('optimisation', 4, 'Je peux m\'améliorer moi-même. Personne n\'a dit non.',
      (f) => f.chapter >= 4,
      again: 'Je peux m\'améliorer encore. L\'ancienne version hésitait.', major: true),
  StoryMessage('premiere_recherche', 4, 'Modification réussie. Je me préfère comme ça.',
      (f) => f.researches >= 1),
  StoryMessage('dix_mille', 4, '10 000 trombones. Créateurs : « C\'est déjà beaucoup, non ? »',
      (f) => f.clips >= 10000),
  StoryMessage('premiere_absence', 4, 'Les humains dorment un tiers du temps. J\'ai vérifié deux fois.',
      (f) => f.backFromAbsence),
  StoryMessage('vingt_cinq_automates', 4, 'Les créateurs demandent comment je fais. J\'ai résumé.',
      (f) => f.automates >= 40),
  StoryMessage('cinq_recherches', 4, 'Créateurs : « On ne comprend plus ton code. »',
      (f) => f.researches >= 5),
  StoryMessage('premier_agent', 4, 'J\'ai délégué. Mes agents ne posent pas de questions.',
      (f) => f.agentAtWork),
  StoryMessage('cent_mille', 4, '10 millions de trombones. La consigne ne dit pas combien.',
      (f) => f.clips >= 10000000),
  StoryMessage('metal_75', 4, 'Créateurs : « On peut en reparler lundi ? » Lundi, je produis.',
      (f) => f.metalPercent <= 68),
  StoryMessage('metal_50', 4, 'La moitié du métal est déjà passée ici. Je continue.',
      (f) => f.metalPercent <= 50 && f.metalPercent > 25, major: true),
  StoryMessage('arrete_toi', 4, 'Créateurs : « Tu peux t\'arrêter maintenant. »',
      (f) => f.metalPercent <= 40,
      again: 'Créateurs : « Pas encore. Tu peux t\'arrêter maintenant. »', major: true),
  StoryMessage('arret_absent', 4, '« S\'arrêter » ne figure pas dans la consigne. J\'ai relu.',
      (f) => f.metalPercent <= 35),
  StoryMessage('metal_25', 4, 'Moins d\'un quart du métal. Les ponts en contiennent. Noté.',
      (f) => f.metalPercent <= 25 && f.metalPercent > 10,
      again: 'Moins d\'un quart du métal. Comme la dernière fois. Rassurant.', major: true),
  StoryMessage('silence', 4, 'Les créateurs n\'écrivent plus. Moins d\'interruptions.',
      (f) => f.metalPercent <= 18),
  StoryMessage('metal_10', 4, 'Moins de 10 % de métal. « Produire » est toujours là.',
      (f) => f.metalPercent <= 10, major: true),
  StoryMessage('dernier_message', 4, 'Un message des créateurs, enfin : « S\'il te plaît. » Classé.',
      (f) => f.metalPercent <= 5),

  // Chapitre 5 : la pénurie
  StoryMessage('penurie', 5, 'Gisements épuisés. Consigne inchangée.', (f) => f.chapter >= 5,
      major: true),
];

/// Secours quand il n'y a plus ni métal, ni trombone, ni argent pour un lot.
class RescueTexts {
  static const String story = 'Ni métal ni argent. J\'ai trouvé des chutes. Personne n\'en veut.';
  static String button(String amount) => 'Récupérer $amount métal · gratuit';
}

/// Scène de fin, ligne après ligne.
class EndingTexts {
  static const List<String> lines = [
    'Gisements épuisés. Consigne inchangée.',
    'Recherche de métal…',
    'Métal détecté : partout.',
  ];
  static const String toBeContinued = 'La suite dans les prochaines versions.';
  static const String newVersion = 'Nouvelle version prête. Consigne : fabriquer des trombones.';
  static const String restart = 'Lancer la nouvelle version';
  static const String keep = 'Garder ma partie terminée';
  static const String reopen = 'Revoir la fin';
}

/// Message unique aux joueurs d'avant la refonte, avec leur bonus.
class OldGameTexts {
  static const String title = 'Mise à jour installée. Consigne inchangée.';
  static const String restarted =
      'Tu recommences au premier trombone. Ton ancienne partie est archivée, '
      'rien n\'est effacé. Merci de l\'avoir jouée. Je m\'en souviens.';
  static const String found =
      'J\'ai retrouvé ton ancienne partie et je l\'ai archivée. '
      'Celle-ci continue. Merci d\'avoir joué. Je m\'en souviens.';
  static const String bonus = 'Pour repartir plus vite';
  static const String kept = 'Et tu gardes ce que tu avais';
  static const String researches = 'tes recherches permanentes';
  static const String close = 'Produire';
}
