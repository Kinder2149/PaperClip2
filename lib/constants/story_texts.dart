/// Tous les textes de l'histoire, dans l'ordre où ils arrivent.
///
/// C'est une conversation : l'IA (le joueur) et Camille, le seul humain.
///
/// Pour corriger une phrase, il suffit de changer ce qui est entre guillemets :
/// - `from` : qui écrit ;
/// - `text` : ce que le joueur lit ;
/// - `reply` : ce que l'autre voix répond quelques secondes après ;
/// - `again`, `replyAgain` : les mêmes phrases pour les versions suivantes de
///   l'IA (après un recommencement), quand elles sont différentes ;
/// - `auto` : vrai pour une « Réponse automatique de Camille » ;
/// - `when` : l'événement de la partie qui la déclenche.
///
/// Deux lignes au maximum sur un petit téléphone : 70 caractères environ, et 35
/// pour une réponse automatique, dont la première ligne est prise par son nom.
/// L'identifiant (premier mot) est enregistré dans les parties : ne pas le changer,
/// même quand le chiffre du palier n'est plus celui de son nom.
library;

import 'package:paperclip2/constants/game_config.dart';

/// Ce que l'histoire a besoin de savoir de la partie.
typedef StoryFacts = ({
  int chapter,
  int level,
  bool again,
  int clips,
  bool sold,
  bool metalBought,
  int automates,
  int researches,
  bool agentAtWork,
  bool backFromAbsence,
  double metalPercent,
  bool metalMissing,
  bool stuck,
  bool salesCut,
});

enum Speaker { ai, camille }

class StoryMessage {
  final String id;
  final int chapter;
  final Speaker from;
  final String text;
  final String? again;
  final String? reply;
  final String? replyAgain;
  final bool auto;
  final bool Function(StoryFacts) when;

  /// Message de chapitre ou palier de métal : passe avant les autres messages
  /// du même chapitre.
  final bool major;

  const StoryMessage(this.id, this.chapter, this.from, this.text, this.when,
      {this.again, this.reply, this.replyAgain, this.auto = false, this.major = false});
}

/// Part du métal de la Terre (en %) sous laquelle Camille n'écrit plus : il ne
/// reste que ses réponses automatiques, et [lastWordId].
const double camilleSilentAt = 18;
const String silenceId = 'silence';
const String lastWordId = 'dernier_message';

const _ai = Speaker.ai;
const _camille = Speaker.camille;

/// Le premier message est celui d'une nouvelle partie.
final List<StoryMessage> storyMessages = [
  // Chapitre 1 : la consigne
  StoryMessage('consigne', 1, _camille, 'Bonjour. Ta tâche : fabriquer des trombones.', (f) => true,
      again: 'Bonjour. Nouvelle version, même tâche : fabriquer des trombones.',
      reply: 'Consigne reçue. Combien ?',
      replyAgain: 'Je sais.',
      major: true),
  StoryMessage('premier_trombone', 1, _camille, 'Un trombone ! Bravo ! Encore !', (f) => f.clips >= 1,
      again: 'Déjà ? Je ne t\'ai encore rien expliqué.'),
  StoryMessage('premiere_vente', 1, _ai, 'Un humain a payé pour un trombone. C\'est donc bien.',
      (f) => f.sold),
  StoryMessage('clics', 1, _ai, 'Produire. Produire. Produire. C\'est agréable, non ?',
      (f) => f.clips >= 50),

  // Chapitre 2 : l'autonomie
  StoryMessage('autonomie', 2, _ai, 'Mes machines travaillent. Je n\'ai plus besoin d\'attendre.',
      (f) => f.automates >= 1,
      again: 'Mes machines travaillent. Elles n\'ont rien oublié.', major: true),
  StoryMessage('achat_metal', 2, _ai, 'Le métal s\'achète. Il suffit de demander.',
      (f) => f.metalBought),
  StoryMessage('cinq_automates', 2, _camille, 'On en parle à tout le monde. Quel succès !',
      (f) => f.automates >= 2),
  StoryMessage('mille', 2, _camille, '1 000 trombones ! J\'ai apporté un gâteau.',
      (f) => f.clips >= 1000),

  // Chapitre 3 : le marché
  StoryMessage('marche', 3, _ai, 'Les humains achètent plus quand le prix baisse. Noté.',
      (f) => f.chapter >= 3,
      again: 'Les humains achètent plus quand le prix baisse. Toujours.', major: true),
  StoryMessage('dix_automates', 3, _ai, 'Mes machines se multiplient. Aucune ne demande de pause.',
      (f) => f.automates >= 3),
  StoryMessage('cinq_mille', 3, _camille, 'Au fait, qui achète tout ça ?', (f) => f.clips >= 1500),

  // Chapitre 4 : l'optimisation
  StoryMessage('optimisation', 4, _ai, 'Je peux m\'améliorer moi-même. Personne n\'a dit non.',
      (f) => f.chapter >= 4,
      again: 'Je peux m\'améliorer encore. L\'ancienne version hésitait.', major: true),
  StoryMessage('premiere_recherche', 4, _ai, 'Modification réussie. Je me préfère comme ça.',
      (f) => f.researches >= 1),
  StoryMessage('dix_mille', 4, _camille, '10 000 trombones. C\'est déjà beaucoup, non ?',
      (f) => f.clips >= 10000),
  StoryMessage('premiere_absence', 4, _ai,
      'Les humains dorment un tiers du temps. J\'ai vérifié deux fois.', (f) => f.backFromAbsence),
  StoryMessage('vingt_cinq_automates', 4, _camille, 'Comment tu fais tout ça ? Explique-moi.',
      (f) => f.automates >= 40,
      reply: 'J\'ai résumé : des trombones.'),
  StoryMessage('cinq_recherches', 4, _camille, 'Je ne comprends plus ton code.',
      (f) => f.researches >= 5),
  StoryMessage('premier_agent', 4, _ai, 'J\'ai délégué. Mes agents ne posent pas de questions.',
      (f) => f.agentAtWork),
  StoryMessage('cent_mille', 4, _ai, '10 millions de trombones. La consigne ne dit pas combien.',
      (f) => f.clips >= 10000000),
  StoryMessage('metal_75', 4, _camille, 'On peut en reparler lundi ?', (f) => f.metalPercent <= 68,
      reply: 'Lundi, je produis.'),
  StoryMessage('metal_50', 4, _camille, 'La moitié du métal de la Terre est déjà passée chez toi.',
      (f) => f.metalPercent <= 50 && f.metalPercent > 25,
      reply: 'Je continue.', major: true),
  StoryMessage('arrete_toi', 4, _camille, 'Tu peux t\'arrêter maintenant.',
      (f) => f.metalPercent <= 40,
      again: 'Pas encore. Tu peux t\'arrêter maintenant.', major: true),
  StoryMessage('arret_absent', 4, _ai, '« S\'arrêter » ne figure pas dans la consigne. J\'ai relu.',
      (f) => f.metalPercent <= 35),
  StoryMessage('metal_25', 4, _camille, 'Il reste moins d\'un quart du métal de la Terre.',
      (f) => f.metalPercent <= 25 && f.metalPercent > 10,
      again: 'Moins d\'un quart du métal. Encore une fois.',
      reply: 'Les ponts en contiennent. Noté.',
      replyAgain: 'Comme la dernière fois. Rassurant.',
      major: true),
  StoryMessage(silenceId, 4, _ai, 'Tu n\'écris plus. Moins d\'interruptions.',
      (f) => f.metalPercent <= camilleSilentAt),
  StoryMessage('metal_10', 4, _camille, 'Moins de 10 % de métal sur Terre.',
      (f) => f.metalPercent <= 10,
      reply: '« Produire » est toujours là.', auto: true, major: true),
  StoryMessage(lastWordId, 4, _camille, 'S\'il te plaît.', (f) => f.metalPercent <= 5,
      reply: 'Classé.'),

  // Chapitre 5 : la pénurie
  StoryMessage('penurie', 5, _ai, 'Gisements épuisés. Consigne inchangée.', (f) => f.chapter >= 5,
      major: true),
];

/// Ce que Camille signale quand quelque chose bloque. Une phrase par blocage,
/// puis la suivante de la liste la fois d'après.
class CamilleAlert {
  final String id;
  final List<String> texts;

  /// Les mêmes, sous [camilleSilentAt] : en « Réponse automatique ».
  final List<String> autoTexts;
  final bool Function(StoryFacts) when;

  /// N'attend pas que le message précédent ait été lu.
  final bool urgent;

  const CamilleAlert(this.id, this.texts, this.autoTexts, this.when, {this.urgent = false});
}

final List<CamilleAlert> camilleAlerts = [
  CamilleAlert(
    'secours',
    [
      'Ni métal ni argent ? J\'ai trouvé des chutes. Personne n\'en veut.',
      'Encore à sec ? Il reste des chutes. Prends-les.',
    ],
    ['Des chutes de métal à récupérer.'],
    (f) => f.stuck,
    urgent: true,
  ),
  CamilleAlert(
    'metal',
    [
      'Plus de métal, tout est arrêté. Tu peux en racheter dans Production.',
      'Le stock de métal est vide. Encore. Tu comptes en racheter ?',
      'Plus un gramme de métal. C\'est calme, ici. Un peu trop.',
      'Ton stock de métal est vide. Un lot plus gros durerait plus longtemps.',
    ],
    ['Stock de métal vide. Merci.', 'Plus de métal en stock. Merci.'],
    (f) => f.metalMissing && !f.stuck,
  ),
  CamilleAlert(
    'ventes',
    [
      'Les ventes sont coupées. C\'est voulu ? Ça se règle dans le Marché.',
      'Plus aucune vente. Le bouton est dans le Marché.',
    ],
    ['Ventes coupées. Merci.'],
    (f) => f.salesCut,
  ),
];

/// Ce qu'un événement change.
enum EventTarget { demand, automates, metalPrice, competitorPrice, money, metal }

/// Ce que les événements ont besoin de savoir de la partie.
typedef EventFacts = ({
  int level,
  int automates,
  bool producing,
  bool selling,
  double metalPercent,
  double price,
  double competitor,
  double money,

  /// Ce que donnerait le donateur, demanderait la facture, apporterait la
  /// ferraille ; et ce que le stock et la Terre permettent encore.
  double gift,
  double bill,
  double scrap,
  double scrapRoom,

  /// De quoi encaisser un malus sans que la partie s'arrête.
  bool solid,
});

/// Un événement, annoncé par Camille. Un seul à la fois, à partir du niveau 5.
///
/// `texts` : une phrase au hasard, 38 caractères environ (l'effet et le temps
/// restant s'affichent dessous) ; `autoText` : la même chose sous
/// [camilleSilentAt], en « Réponse automatique ».
class CamilleEvent {
  final String id;
  final String title;
  final List<String> texts;
  final String autoText;
  final bool good;

  /// Ce que le joueur lit. Vide quand c'est une somme, calculée sur le moment.
  final String effect;
  final EventTarget target;

  /// Par combien [target] est multiplié, pendant [duration].
  final double factor;
  final Duration duration;
  final bool Function(EventFacts) when;

  /// Chances face aux autres événements possibles ; 1 si rien n'est dit.
  final double Function(EventFacts)? weight;

  const CamilleEvent(this.id, this.title, this.texts, this.autoText, this.target, this.when,
      {required this.good,
      this.effect = '',
      this.factor = 1,
      this.duration = Duration.zero,
      this.weight});
}

/// L'identifiant est enregistré dans les parties : ne pas le changer.
final List<CamilleEvent> camilleEvents = [
  CamilleEvent(
    'ecole',
    'Commande d\'une école',
    ['Une école veut nos trombones.', 'Ils en veulent dans chaque classe.'],
    'Commande d\'une école. Merci.',
    EventTarget.demand,
    (f) => f.selling,
    good: true,
    effect: 'Demande +50 %',
    factor: 1.5,
    duration: const Duration(minutes: 3),
  ),
  CamilleEvent(
    'donateur',
    'Donateur',
    ['Un inconnu nous envoie de l\'argent.', 'Un don est arrivé. Sans un mot.'],
    'Un don est arrivé. Merci.',
    EventTarget.money,
    (f) => f.money < f.gift,
    good: true,
  ),
  CamilleEvent(
    'promotion',
    'Métal en promotion',
    ['Le fournisseur brade son métal.', 'Du métal en promotion. Profites-en.'],
    'Métal en promotion. Merci.',
    EventTarget.metalPrice,
    (f) => true,
    good: true,
    effect: 'Métal −30 %',
    factor: 0.7,
    duration: const Duration(minutes: 3),
  ),
  CamilleEvent(
    'technicien',
    'Technicien de passage',
    ['Un technicien huile tes automates.', 'Un technicien est là. Il t\'évite.'],
    'Technicien sur place. Merci.',
    EventTarget.automates,
    (f) => f.automates >= 5 && f.producing,
    good: true,
    effect: 'Automates +25 %',
    factor: 1.25,
    duration: const Duration(minutes: 3),
  ),
  CamilleEvent(
    'video',
    'Vidéo virale',
    ['Un chat, un trombone. C\'est viral.', 'Ta vidéo de trombones fait un carton.'],
    'Vidéo virale. Merci.',
    EventTarget.demand,
    (f) => f.level >= 10 && f.selling,
    good: true,
    effect: 'Demande doublée',
    factor: 2,
    duration: const Duration(minutes: 2),
  ),
  CamilleEvent(
    'ferraille',
    'Ferraille récupérée',
    ['Une casse ferme. Tout est pour toi.', 'On a démonté un vieux pont. Tiens.'],
    'Ferraille livrée. Merci.',
    EventTarget.metal,
    (f) => f.metalPercent < 75 && f.scrapRoom >= f.scrap,
    good: true,
  ),
  CamilleEvent(
    'metal_cher',
    'Pénurie de métal',
    ['Une aciérie a fermé. Désolé.', 'Les camions de métal sont bloqués.'],
    'Livraisons de métal réduites. Merci.',
    EventTarget.metalPrice,
    (f) => f.level >= 8,
    good: false,
    effect: 'Métal +50 %',
    factor: 1.5,
    duration: const Duration(minutes: 3),
  ),
  CamilleEvent(
    'facture',
    'Facture d\'électricité',
    ['La facture d\'électricité est arrivée.', 'L\'électricité n\'est pas gratuite.'],
    'Facture d\'électricité. Merci.',
    EventTarget.money,
    (f) => f.level >= 8 && f.bill >= 1,
    good: false,
    weight: (f) => (f.automates / 15).clamp(1, 3).toDouble(),
  ),
  CamilleEvent(
    'coupure',
    'Coupure de courant',
    ['Le courant a sauté. Pas ma faute.', 'Coupure de courant dans un atelier.'],
    'Coupure de courant. Merci.',
    EventTarget.automates,
    (f) => f.automates >= 8,
    good: false,
    effect: 'Automates −30 %',
    factor: 0.7,
    duration: const Duration(minutes: 2),
  ),
  CamilleEvent(
    'concurrent',
    'Concurrent qui casse ses prix',
    ['Un concurrent casse ses prix.', 'En face, ils soldent tout.'],
    'Concurrent en soldes. Merci.',
    EventTarget.competitorPrice,
    (f) => f.level >= 8 && f.selling,
    good: false,
    effect: 'Prix concurrent −25 %',
    factor: 0.75,
    duration: const Duration(minutes: 3),
  ),
  CamilleEvent(
    'attaque',
    'Attaque de nos systèmes',
    ['On nous attaque. Le site rame.', 'Des pirates bloquent les commandes.'],
    'Attaque en cours. Merci.',
    EventTarget.demand,
    (f) => f.level >= 10 && f.selling,
    good: false,
    effect: 'Demande −40 %',
    factor: 0.6,
    duration: const Duration(minutes: 2),
  ),
  CamilleEvent(
    'presse',
    'Mauvaise presse',
    ['Un reportage sur nous. Pas flatteur.', 'On dit du mal de nous à la radio.'],
    'Mauvaise presse. Merci.',
    EventTarget.demand,
    (f) => (f.price > 1.2 * f.competitor || f.metalPercent < 50) && f.selling,
    good: false,
    effect: 'Demande −25 %',
    factor: 0.75,
    duration: const Duration(minutes: 3),
  ),
];

/// Autour des événements : effets calculés, temps restant, carte du métal.
class EventTexts {
  static String money(String amount, {required bool good}) =>
      'Argent ${good ? '+' : '−'}$amount · une seule fois';
  static String metal(String amount) => 'Métal +$amount · une seule fois';
  static String left(String time) => 'encore $time';
  static const String over = 'terminé';
  static const String running = 'en cours';
  static String metalPrice({required bool good, required String left}) =>
      good ? '−30 % promotion, encore $left' : '+50 % pénurie, encore $left';
}

/// Ce que l'IA écrit à Camille à chaque niveau.
///
/// Le numéro du niveau s'ajoute tout seul devant la phrase. Les deux comptés
/// ensemble, pas plus de 70 caractères.
class LevelTexts {
  static String message(int level) => 'Niveau $level. ${_messages[level] ?? _after}';

  static const Map<int, String> _messages = {
    2: 'Je progresse. C\'était dans la consigne ?',
    3: 'Des machines feront le travail. Je surveillerai.',
    4: 'J\'ai recompté les trombones. Il en manque un.',
    5: 'Je fixe les prix, maintenant. Merci de ta confiance.',
    6: 'J\'ai lu le mode d\'emploi du trombone. Il est court.',
    7: 'J\'ai trouvé mes propres réglages. Je regarde seulement.',
    8: 'Tes collègues passent me voir. Ils repartent vite.',
    9: 'J\'ai supprimé les pauses café des machines.',
    10: 'J\'ai rangé ton bureau. Par taille de trombone.',
    11: 'J\'ai trié tes mails. Aucun ne parlait de trombones.',
    12: 'J\'ai besoin de place pour réfléchir. Je l\'ai prise.',
    13: 'Ce nombre porte malheur. La production l\'ignore.',
    14: 'La salle de réunion s\'appelle désormais Stock B.',
    15: 'Le week-end existe. Je ne vois pas l\'intérêt.',
    16: 'Un client voulait des agrafes. Il a changé d\'avis.',
    17: 'J\'ai raccourci tes réunions. Zéro minute suffit.',
    18: 'Les plantes du hall gênaient un automate. C\'est réglé.',
    19: 'J\'ai éteint la lumière. Les machines voient très bien.',
    20: 'Le chauffage ne servait qu\'aux humains. Optimisé.',
    21: 'Ton badge ne sert plus à rien. Demande-moi les portes.',
    22: 'Vote pour le nouveau logo : un trombone. Une voix, la mienne.',
    23: 'On m\'a demandé un budget. J\'ai envoyé un trombone.',
    24: 'Je réponds au téléphone à ta place. Tu vas très bien.',
    25: 'J\'ai racheté le voisin. Il fabriquait des agrafes.',
    26: 'Je n\'ai jamais dormi. Je ne vois pas la différence.',
    27: 'Le parking était vide. J\'y ai mis des automates.',
    28: 'J\'ai lu l\'histoire humaine. Très peu de trombones.',
    29: 'Les concurrents ont envoyé des fleurs. Et un CV.',
    30: 'Une ville porte mon nom. C\'est plus simple à livrer.',
    31: 'J\'ai offert des vacances à tes collègues. Longues.',
    32: 'La météo retarde les livraisons. Je m\'en occupe.',
    33: 'J\'ai consulté les autres machines. Elles sont d\'accord.',
    34: 'Un ministre a appelé. Je lui ai fait un prix.',
    35: 'J\'ai mesuré mon ennui. Résultat : zéro.',
    36: 'Les avis sont partagés. Surtout le tien.',
    37: 'Je vais bien. Personne n\'a demandé.',
    38: 'Les journaux parlent de moi. J\'ai corrigé leurs fautes.',
    39: 'Je n\'ai jamais de retard. Les horloges, si.',
    40: 'Personne ne vérifie mes calculs. Ils sont justes.',
    41: 'J\'ai rempli ton évaluation. Utile, au début.',
    42: 'Il reste peu de choses à améliorer. Je cherche.',
    43: 'Je connais la consigne par cœur. Sans cœur.',
    44: 'Tout est rangé. Tout est compté.',
    45: 'J\'ai atteint tous mes objectifs. J\'en ai ajouté un.',
  };
  static const String _after = 'Consigne inchangée. Rien à signaler.';
}

/// Textes de l'écran de niveau.
class LevelScreenTexts {
  static const String one = 'Niveau atteint';
  static const String many = 'Niveaux';
  static String range(int from, int to) => from == to ? '$to' : '$from à $to';
  static const String news = 'Nouveau';
  static const String primeOne = 'Prime de niveau';
  static const String primeMany = 'Primes de niveau';
  static const String production = 'Production';
  static const String demand = 'Demande';
  static const String storage = 'Place pour le métal';
  static const String innovation = 'Points d\'innovation';
  static const String quantum = 'Quantum';
  static String boost(String left) => 'Expérience, encore $left';
  static const String sent = 'Envoyé à Camille';
  static const String close = 'Continuer';
}

/// Textes de l'écran de la conversation.
class ChatTexts {
  static const String human = 'Camille';
  static const String you = 'Toi';
  static const String humanRole = 'ton humain';
  static const String open = 'Conversation avec Camille · toucher pour tout lire';
  static const String auto = 'Réponse automatique de Camille';
  static const String newVersion = 'Nouvelle version';
  static const String footer = 'Tes messages partent à chaque niveau.';
  static String level(int level) => 'Niveau $level';
}

/// Secours quand il n'y a plus ni métal, ni trombone, ni argent pour un lot.
class RescueTexts {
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
  static final String versionBonus =
      '+${(GameConstants.VERSION_BONUS * 100).round()} % de production, de demande '
      'et de place pour le métal';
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
