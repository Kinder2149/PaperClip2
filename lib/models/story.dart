import 'package:paperclip2/constants/story_texts.dart';

/// Avancée de l'histoire : un seul message à la fois, jamais rejoué.
class Story {
  /// Temps minimum laissé à un message avant le suivant.
  static const double minSeconds = 10;

  final Set<String> _seen = {};
  late StoryMessage _current;
  double _shownFor = 0;

  /// La scène de fin a déjà été montrée : elle ne s'ouvre plus toute seule.
  bool endingSeen = false;

  Story() {
    restart();
  }

  Set<String> get seen => Set.unmodifiable(_seen);

  String text({required bool again}) => (again ? _current.again : null) ?? _current.text;

  void restart() {
    _seen.clear();
    endingSeen = false;
    _show(storyMessages.first);
  }

  /// Passe au message suivant si la partie en a déclenché un.
  bool advance(StoryFacts facts, double elapsedSeconds) {
    _shownFor += elapsedSeconds;
    final next = _next(facts);
    if (next == null) return false;
    _show(next);
    return true;
  }

  StoryMessage? _next(StoryFacts facts) {
    final waiting = storyMessages.where((m) =>
        !_seen.contains(m.id) && (facts.chapter < 5 || m.chapter == 5) && m.when(facts));
    // La pénurie n'attend pas ; tout le reste laisse le temps de lire.
    if (_shownFor < minSeconds) return waiting.where((m) => m.chapter == 5).firstOrNull;
    // Un nouveau chapitre ne fait disparaître aucun message du précédent.
    return waiting.where((m) => m.chapter < facts.chapter).firstOrNull ??
        waiting.where((m) => m.major).firstOrNull ??
        waiting.where((m) => m.chapter == facts.chapter).firstOrNull;
  }

  /// Partie enregistrée avant l'histoire : au bon chapitre, sans rejouer le passé.
  void placeAt(StoryFacts facts) {
    restart();
    _seen.addAll(storyMessages
        .where((m) => m.chapter < facts.chapter || m.when(facts))
        .map((m) => m.id));
    _show(storyMessages.firstWhere((m) => m.major && m.chapter == facts.chapter));
  }

  void _show(StoryMessage message) {
    _current = message;
    _seen.add(message.id);
    _shownFor = 0;
  }

  Map<String, dynamic> toJson() => {
        'seen': _seen.toList(),
        'current': _current.id,
        'endingSeen': endingSeen,
      };

  void fromJson(Map<String, dynamic> json) {
    restart();
    final seen = json['seen'];
    if (seen is List) _seen.addAll(seen.whereType<String>());
    final current = storyMessages.where((m) => m.id == json['current']).firstOrNull;
    if (current != null) _show(current);
    endingSeen = json['endingSeen'] == true;
  }
}
