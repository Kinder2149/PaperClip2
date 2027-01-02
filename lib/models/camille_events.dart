import 'dart:math';

import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/constants/story_texts.dart';

/// Les événements annoncés par Camille : lequel est en cours, et quand vient le
/// suivant. L'attente se compte en temps de jeu ; la fin est une heure, pour que
/// l'événement s'arrête aussi pendant une absence.
class EventSchedule {
  final Random _random;

  CamilleEvent? _current;
  DateTime? _until;

  /// Secondes de jeu avant le prochain.
  double? _wait;
  CamilleEvent? _last;

  EventSchedule(this._random);

  CamilleEvent? get current => _current;
  DateTime? get until => _until;

  void reset() {
    _current = null;
    _until = null;
    _wait = null;
    _last = null;
  }

  /// Ce que l'événement en cours multiplie, ou 1.
  double factor(EventTarget target) => _current?.target == target ? _current!.factor : 1.0;

  void endIfOver(DateTime now) {
    final until = _until;
    if (until == null) return;
    // Horloge du téléphone reculée : pas d'événement sans fin.
    final tooFar = until.difference(now) > _current!.duration + const Duration(minutes: 1);
    if (!now.isBefore(until) || tooFar) {
      _current = null;
      _until = null;
    }
  }

  /// Fait passer l'attente. Vrai quand un événement peut commencer.
  bool elapse(double seconds, int level) {
    final wait = (_wait ?? _nextWait()) - seconds;
    // Le premier laisse le temps de découvrir le Marché.
    final least = level < GameConstants.EVENT_MIN_LEVEL ? GameConstants.EVENT_FIRST_DELAY : 0.0;
    _wait = max(least, wait);
    return _wait == 0 && _current == null;
  }

  /// Le joueur revient : il retrouve sa partie avant que quelque chose arrive.
  void afterAbsence() => _wait = max(GameConstants.EVENT_RETRY_DELAY, _wait ?? _nextWait());

  double _nextWait() =>
      GameConstants.EVENT_INTERVAL_MIN +
      _random.nextDouble() * (GameConstants.EVENT_INTERVAL_MAX - GameConstants.EVENT_INTERVAL_MIN);

  /// Tire le prochain événement : le premier est un bonus, jamais deux malus de
  /// suite, jamais un malus à un joueur à sec. Rien ne convient : à revoir bientôt.
  CamilleEvent? pick(EventFacts facts) {
    final bonusOnly = _last == null || !_last!.good || !facts.solid;
    final fitting =
        camilleEvents.where((e) => (e.good || !bonusOnly) && e.when(facts)).toList();
    if (fitting.length > 1) fitting.remove(_last);
    if (fitting.isEmpty) {
      _wait = GameConstants.EVENT_RETRY_DELAY;
      return null;
    }
    double weight(CamilleEvent e) => e.weight?.call(facts) ?? 1;
    var draw = _random.nextDouble() * fitting.fold(0.0, (sum, e) => sum + weight(e));
    return fitting.firstWhere((e) => (draw -= weight(e)) < 0, orElse: () => fitting.last);
  }

  /// Fait commencer [event] ; rend l'heure de sa fin, s'il dure.
  DateTime? start(CamilleEvent event, DateTime now) {
    _last = event;
    _wait = _nextWait();
    if (event.duration == Duration.zero) return null;
    _current = event;
    return _until = now.add(event.duration);
  }

  String text(CamilleEvent event, {required bool auto}) =>
      auto ? event.autoText : event.texts[_random.nextInt(event.texts.length)];

  /// Toutes les clés, même vides : la sauvegarde en ligne garderait sinon celles
  /// d'avant.
  Map<String, dynamic> toJson() => {
        'current': _current?.id,
        'until': _until?.toUtc().toIso8601String(),
        'wait': _wait,
        'last': _last?.id,
      };

  void fromJson(Object? json) {
    reset();
    if (json is! Map) return;
    CamilleEvent? find(Object? id) => camilleEvents.where((e) => e.id == id).firstOrNull;
    final until = DateTime.tryParse('${json['until']}');
    final current = find(json['current']);
    if (until != null && current != null) {
      _current = current;
      _until = until;
    }
    final wait = json['wait'];
    if (wait is num && wait.isFinite) {
      _wait = wait.toDouble().clamp(0, GameConstants.EVENT_INTERVAL_MAX).toDouble();
    }
    _last = find(json['last']);
  }
}
