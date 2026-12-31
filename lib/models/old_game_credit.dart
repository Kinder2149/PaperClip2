/// Ce qu'une partie d'avant la refonte a donné à la nouvelle.
///
/// Enregistré dans la nouvelle partie, il suit donc le joueur en ligne : c'est
/// lui qui empêche de donner deux fois.
class OldGameCredit {
  /// Totaux versés : ce que l'ancienne partie possédait, plus le bonus.
  final int quantum;
  final int points;
  final int bonusQuantum;
  final int bonusPoints;

  /// Recommencements faits dans l'ancien jeu.
  final int resets;

  /// Recherches permanentes et agents déjà acquis.
  final List<String> researches;

  /// Dernière sauvegarde de l'ancienne partie.
  final DateTime? playedAt;
  final DateTime? givenAt;

  /// Vrai si la partie repart du début, faux si une partie du nouveau jeu
  /// était déjà commencée quand l'ancienne a été retrouvée.
  final bool restarted;

  /// Le joueur a fermé le message.
  final bool read;

  const OldGameCredit({
    required this.quantum,
    required this.points,
    required this.bonusQuantum,
    required this.bonusPoints,
    required this.resets,
    required this.researches,
    this.playedAt,
    this.givenAt,
    this.restarted = false,
    this.read = false,
  });

  int get keptQuantum => quantum - bonusQuantum;
  int get keptPoints => points - bonusPoints;

  OldGameCredit copyWith({DateTime? givenAt, bool? restarted, bool? read}) => OldGameCredit(
        quantum: quantum,
        points: points,
        bonusQuantum: bonusQuantum,
        bonusPoints: bonusPoints,
        resets: resets,
        researches: researches,
        playedAt: playedAt,
        givenAt: givenAt ?? this.givenAt,
        restarted: restarted ?? this.restarted,
        read: read ?? this.read,
      );

  /// Deux copies d'une ancienne partie : la meilleure valeur, jamais la somme.
  OldGameCredit mergedWith(OldGameCredit other) => OldGameCredit(
        quantum: other.quantum > quantum ? other.quantum : quantum,
        points: other.points > points ? other.points : points,
        bonusQuantum: other.quantum > quantum ? other.bonusQuantum : bonusQuantum,
        bonusPoints: other.points > points ? other.bonusPoints : bonusPoints,
        resets: other.resets > resets ? other.resets : resets,
        researches: {...researches, ...other.researches}.toList(),
        playedAt: playedAt,
        givenAt: givenAt,
        restarted: restarted,
        read: read,
      );

  // Les champs vides sont écrits aussi : le service en ligne garde sinon
  // l'ancienne valeur.
  Map<String, dynamic> toJson() => {
        'quantum': quantum,
        'points': points,
        'bonusQuantum': bonusQuantum,
        'bonusPoints': bonusPoints,
        'resets': resets,
        'researches': researches,
        'playedAt': playedAt?.toUtc().toIso8601String(),
        'givenAt': givenAt?.toUtc().toIso8601String(),
        'restarted': restarted,
        'read': read,
      };

  static OldGameCredit? fromJson(Object? json) {
    if (json is! Map) return null;
    int number(String key) => (json[key] as num?)?.toInt() ?? 0;
    return OldGameCredit(
      quantum: number('quantum'),
      points: number('points'),
      bonusQuantum: number('bonusQuantum'),
      bonusPoints: number('bonusPoints'),
      resets: number('resets'),
      researches: [...(json['researches'] as List? ?? const []).whereType<String>()],
      playedAt: DateTime.tryParse('${json['playedAt']}'),
      givenAt: DateTime.tryParse('${json['givenAt']}'),
      restarted: json['restarted'] == true,
      read: json['read'] == true,
    );
  }
}
