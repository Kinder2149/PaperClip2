import 'package:paperclip2/constants/story_texts.dart';

/// Un message de la conversation, tel qu'il a été écrit : corriger un texte du
/// jeu ne change pas l'historique des parties en cours.
class ChatMessage {
  final Speaker from;
  final String text;

  /// « Réponse automatique de Camille ».
  final bool auto;

  /// Niveau du joueur à ce moment ; inconnu pour un message reconstitué.
  final int? level;

  /// Premier message d'une nouvelle version de l'IA.
  final bool opensVersion;

  /// Pour un message qui annonce un effet sur la partie : son nom, ce qu'il
  /// change, et l'instant où il s'arrête.
  final String? title;
  final String? effect;
  final DateTime? until;

  /// Cet effet est un bonus, ou un malus.
  final bool? good;

  const ChatMessage(
    this.from,
    this.text, {
    this.auto = false,
    this.level,
    this.opensVersion = false,
    this.title,
    this.effect,
    this.until,
    this.good,
  });

  Map<String, dynamic> toJson() => {
        'from': from.name,
        'text': text,
        if (auto) 'auto': true,
        if (level != null) 'level': level,
        if (opensVersion) 'opensVersion': true,
        if (title != null) 'title': title,
        if (effect != null) 'effect': effect,
        if (until != null) 'until': until!.toUtc().toIso8601String(),
        if (good != null) 'good': good,
      };

  /// Rien si l'élément est abîmé.
  static ChatMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Speaker.values.where((s) => s.name == json['from']).firstOrNull;
    final text = json['text'];
    if (from == null || text is! String) return null;
    final level = json['level'];
    final title = json['title'];
    final effect = json['effect'];
    final good = json['good'];
    return ChatMessage(
      from,
      text,
      auto: json['auto'] == true,
      level: level is num ? level.toInt() : null,
      opensVersion: json['opensVersion'] == true,
      title: title is String ? title : null,
      effect: effect is String ? effect : null,
      until: DateTime.tryParse('${json['until']}'),
      good: good is bool ? good : null,
    );
  }
}

/// Avancée de l'histoire et conversation : un message après l'autre, jamais rejoué.
class Story {
  /// Temps minimum laissé à un message avant le suivant.
  static const double minSeconds = 10;

  /// Même chose pour les messages rattrapés au retour d'une absence.
  static const double catchUpSeconds = 5;

  /// Temps avant la réponse de l'autre voix.
  static const double replySeconds = 5;

  /// Temps de jeu minimum entre deux alertes identiques.
  static const double alertSeconds = 600;

  /// Au-delà, les plus anciens messages sont oubliés : la partie doit rester
  /// légère à enregistrer et à envoyer en ligne.
  static const int maxThread = 200;

  final Set<String> _seen = {};
  late StoryMessage _current;
  double _shownFor = 0;

  List<ChatMessage> _thread = const [];

  /// Réponse de l'autre voix à [_current], tant qu'elle n'est pas écrite.
  String? _reply;

  /// Alertes déjà données, par identifiant : combien de fois, temps avant de
  /// pouvoir recommencer, et si le blocage signalé dure encore.
  final Map<String, ({int count, double wait, bool on})> _alerts = {};

  /// Messages du métal sautés pendant une absence, à lire avant la pénurie.
  /// Le premier est celui affiché une fois le rattrapage commencé.
  final List<String> _missed = [];

  /// La scène de fin a déjà été montrée : elle ne s'ouvre plus toute seule.
  bool endingSeen = false;

  Story() {
    restart();
  }

  List<ChatMessage> get thread => _thread;

  bool get isCatchingUp => _missed.isNotEmpty;

  /// Rien d'autre que le premier message n'a encore été écrit.
  bool get isAtStart => _seen.length == 1 && _thread.length <= 2;

  void restart({bool again = false, bool keepThread = false}) {
    _clear();
    if (!keepThread) _thread = const [];
    _show(storyMessages.first, again: again, level: 1);
  }

  void _clear() {
    _seen.clear();
    _missed.clear();
    _reply = null;
    _alerts
      ..clear()
      ..addEntries(camilleAlerts.map((a) => MapEntry(a.id, (count: 0, wait: 0, on: false))));
    endingSeen = false;
  }

  /// Le dernier message a eu le temps d'être lu, [elapsedSeconds] plus tard.
  bool isRead(double elapsedSeconds) => !isCatchingUp && _shownFor + elapsedSeconds >= minSeconds;

  /// Ajoute un message à la conversation, et lui laisse le temps d'être lu.
  void post(ChatMessage message) {
    _writeReply(level: message.level);
    _append(message);
    _shownFor = 0;
  }

  /// Une réponse en attente passe avant la suite, sans la retarder.
  bool _writeReply({int? level}) {
    final reply = _reply;
    if (reply == null) return false;
    _reply = null;
    _append(ChatMessage(_current.from == Speaker.ai ? Speaker.camille : Speaker.ai, reply,
        level: level));
    return true;
  }

  void _append(ChatMessage message) {
    final kept = [..._thread];
    while (kept.length >= maxThread) {
      // Les annonces passées d'abord : l'histoire reste entière plus longtemps.
      final oldEvent = kept.indexWhere((m) => m.title != null);
      kept.removeAt(oldEvent < 0 ? 0 : oldEvent);
    }
    _thread = List.unmodifiable([...kept, message]);
  }

  /// Le métal s'est épuisé pendant l'absence : garde les messages qui devaient
  /// l'annoncer. Un palier dépassé (« la moitié ») reste sauté.
  void catchUp(StoryFacts facts) {
    if (facts.chapter < 5 || _missed.isNotEmpty || storyMessages.any(
        (m) => m.chapter == 5 && _seen.contains(m.id))) {
      return;
    }
    if (!_seen.contains(silenceId)) _fallSilent(facts);
    _missed.addAll(storyMessages
        .skipWhile((m) => m.id != silenceId)
        .where((m) => m.chapter == 4 && !_seen.contains(m.id) && m.when(facts))
        .map((m) => m.id));
  }

  /// Camille cesse d'écrire. Ce qu'elle a envoyé avant, encore en attente (une
  /// absence a fait chuter le métal), rejoint l'historique à sa place.
  void _fallSilent(StoryFacts facts) {
    for (final m in storyMessages.takeWhile((m) => m.id != silenceId).toList()) {
      if (!_seen.contains(m.id) && m.when(facts)) _show(m, again: facts.again, level: facts.level);
    }
    _show(storyMessages.firstWhere((m) => m.id == silenceId),
        again: facts.again, level: facts.level);
  }

  /// Fait avancer la conversation. Vrai si un message vient d'être écrit.
  bool advance(StoryFacts facts, double elapsedSeconds) {
    _updateAlerts(facts, elapsedSeconds);
    // Partie bloquée : seul compte le message qui dit comment en sortir.
    if (facts.stuck) return _alert(facts, urgentOnly: true);

    _shownFor += elapsedSeconds;
    final replied = _shownFor >= replySeconds && _writeReply(level: facts.level);
    if (isCatchingUp) {
      if (_current.id == _missed.first) {
        if (_shownFor < catchUpSeconds) return replied;
        _missed.removeAt(0);
      }
      if (isCatchingUp) {
        _show(storyMessages.firstWhere((m) => m.id == _missed.first),
            again: facts.again, level: facts.level);
        return true;
      }
    }

    final waiting = storyMessages.where((m) =>
        !_seen.contains(m.id) &&
        (facts.chapter < 5 || m.chapter == 5) &&
        m.when(facts) &&
        // Sous ce seuil, Camille n'écrit plus elle-même, sauf son dernier mot.
        (facts.metalPercent > camilleSilentAt ||
            m.from == Speaker.ai ||
            m.auto ||
            m.id == lastWordId));
    var next = waiting.where((m) => m.chapter == 5).firstOrNull;
    // La pénurie n'attend pas ; tout le reste laisse le temps de lire.
    if (next == null) {
      if (_shownFor < minSeconds) return replied;
      if (_alert(facts)) return true;
      if (facts.chapter == 4 &&
          facts.metalPercent <= camilleSilentAt &&
          !_seen.contains(silenceId)) {
        _fallSilent(facts);
        return true;
      }
      // Un nouveau chapitre ne fait disparaître aucun message du précédent.
      next = waiting.where((m) => m.chapter < facts.chapter).firstOrNull ??
          waiting.where((m) => m.major).firstOrNull ??
          waiting.where((m) => m.chapter == facts.chapter).firstOrNull;
    }
    if (next == null) return replied;
    _show(next, again: facts.again, level: facts.level);
    return true;
  }

  /// Un blocage levé pourra être signalé de nouveau, après un temps de jeu.
  void _updateAlerts(StoryFacts facts, double elapsedSeconds) {
    for (final alert in camilleAlerts) {
      final state = _alerts[alert.id]!;
      if (state.count == 0) continue;
      final wait = state.wait - elapsedSeconds;
      _alerts[alert.id] =
          (count: state.count, wait: wait < 0 ? 0 : wait, on: state.on && alert.when(facts));
    }
  }

  bool _alert(StoryFacts facts, {bool urgentOnly = false}) {
    for (final alert in camilleAlerts) {
      final state = _alerts[alert.id]!;
      if (state.on || state.wait > 0 || (urgentOnly && !alert.urgent) || !alert.when(facts)) {
        continue;
      }
      final auto = facts.metalPercent <= camilleSilentAt;
      final texts = auto ? alert.autoTexts : alert.texts;
      post(ChatMessage(Speaker.camille, texts[state.count % texts.length],
          auto: auto, level: facts.level));
      _alerts[alert.id] = (count: state.count + 1, wait: alertSeconds, on: true);
      return true;
    }
    return false;
  }

  /// Partie enregistrée avant l'histoire : au bon chapitre, sans rejouer le passé.
  void placeAt(StoryFacts facts) {
    final passed = storyMessages.where((m) => m.chapter < facts.chapter && m.when(facts));
    final chapter = storyMessages.firstWhere((m) => m.major && m.chapter == facts.chapter);
    _clear();
    _seen.addAll(storyMessages
        .where((m) => m.chapter < facts.chapter || m.when(facts))
        .map((m) => m.id));
    _rebuild([...passed, chapter], again: facts.again);
  }

  /// Retrouve la conversation d'une partie qui n'enregistrait que l'avancée.
  void _rebuild(Iterable<StoryMessage> messages, {required bool again}) {
    _thread = const [];
    for (final m in messages) {
      _show(m, again: again);
    }
    _writeReply();
  }

  void _show(StoryMessage message, {required bool again, int? level}) {
    post(ChatMessage(
      message.from,
      (again ? message.again : null) ?? message.text,
      auto: message.auto,
      level: level,
      opensVersion: message == storyMessages.first && _thread.isNotEmpty,
    ));
    _current = message;
    _seen.add(message.id);
    _reply = (again ? message.replyAgain : null) ?? message.reply;
  }

  Map<String, dynamic> toJson() => {
        'seen': _seen.toList(),
        'current': _current.id,
        'endingSeen': endingSeen,
        'missed': _missed,
        'reply': _reply,
        'alerts': {
          for (final MapEntry(:key, :value) in _alerts.entries)
            key: {'count': value.count, 'wait': value.wait.ceil(), 'on': value.on},
        },
        'thread': [for (final m in _thread) m.toJson()],
      };

  /// [again] : la partie a déjà recommencé au moins une fois.
  void fromJson(Map<String, dynamic> json, {required bool again}) {
    _clear();
    _seen.add(storyMessages.first.id);
    final seen = json['seen'];
    if (seen is List) _seen.addAll(seen.whereType<String>());
    _current = storyMessages.where((m) => m.id == json['current']).firstOrNull ??
        storyMessages.first;
    _seen.add(_current.id);

    final thread = json['thread'];
    final written = [
      if (thread is List) ...thread.map(ChatMessage.fromJson).whereType<ChatMessage>(),
    ];
    if (written.isNotEmpty) {
      _thread = List.unmodifiable(written);
      final reply = json['reply'];
      if (reply is String) _reply = reply;
    } else {
      // Partie 3.0.0 : les messages vus sont enregistrés dans leur ordre d'arrivée.
      _rebuild([
        for (final id in [..._seen.where((id) => id != _current.id), _current.id])
          ...storyMessages.where((m) => m.id == id),
      ], again: again);
    }
    _shownFor = 0;

    final alerts = json['alerts'];
    if (alerts is Map) {
      for (final alert in camilleAlerts) {
        final state = alerts[alert.id];
        if (state is! Map) continue;
        final count = state['count'];
        final wait = state['wait'];
        _alerts[alert.id] = (
          count: count is num ? count.toInt() : 0,
          wait: wait is num ? wait.toDouble() : 0,
          on: state['on'] == true,
        );
      }
    }
    final missed = json['missed'];
    if (missed is List) {
      _missed.addAll(storyMessages.map((m) => m.id).where(missed.contains));
    }
    endingSeen = json['endingSeen'] == true;
  }
}
