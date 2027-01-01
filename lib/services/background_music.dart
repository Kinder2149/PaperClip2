import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service de musique de fond avec logs complètement mutés
class BackgroundMusicService {
  AudioPlayer? _audioPlayer;
  Future<void>? _preparation;
  bool _inBackground = false;

  /// En arrière-plan : la musique doit-elle reprendre au retour ?
  bool _playOnReturn = false;
  
  // Clé pour stocker l'état du son par partie dans les préférences
  static const String _gameMusicStatePrefix = 'game_music_state_';

  /// Une seule préparation, même demandée par plusieurs écrans.
  Future<void> initialize() => _preparation ??= _prepare();

  Future<void> _prepare() async {
    final player = AudioPlayer(
      // Désactiver tous les logs internes de just_audio
      audioPipeline: AudioPipeline(
        androidAudioEffects: [],
      ),
    );
    try {
      await player.setAsset('assets/audio/screenmusic.wav');
      await player.setLoopMode(LoopMode.one);
      _audioPlayer = player;
    } catch (e) {
      // Silencieux - pas de log pour les erreurs audio ; un autre essai reste possible.
      _preparation = null;
    }
  }

  Future<void> setInBackground(bool inBackground) async {
    if (inBackground == _inBackground) return;
    _inBackground = inBackground;
    if (inBackground) {
      final wasPlaying = isPlaying;
      final paused = pause();
      _playOnReturn = wasPlaying;
      await paused;
    } else if (_playOnReturn) {
      await play();
    }
  }

  Future<void> play() async {
    if (_inBackground) {
      _playOnReturn = true;
      return;
    }
    final player = _audioPlayer;
    if (player == null || player.playing) return;
    // En boucle, la lecture ne « finit » jamais : ne pas l'attendre.
    unawaited(player.play().catchError((_) {}));
  }

  Future<void> pause() async {
    _playOnReturn = false;
    try {
      await _audioPlayer?.pause();
    } catch (e) {
      // Silencieux
    }
  }

  /// Ce que fait vraiment le lecteur.
  bool get isPlaying => _audioPlayer?.playing ?? false;

  void dispose() {
    _audioPlayer?.dispose();
    _audioPlayer = null;
    _preparation = null;
  }
  
  // Méthode pour définir directement l'état de lecture
  Future<void> setPlayingState(bool playing) async {
    if (playing && !isPlaying) {
      await play();
    } else if (!playing) {
      await pause();
    }
    // Si l'état actuel correspond déjà à l'état demandé, ne rien faire
  }
  
  // Sauvegarde l'état du son pour une partie spécifique
  Future<void> saveGameMusicState(String gameName, bool isPlaying) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_gameMusicStatePrefix + gameName, isPlaying);
  }
  
  // Charge l'état du son pour une partie spécifique
  Future<void> loadGameMusicState(String gameName) async {
    final prefs = await SharedPreferences.getInstance();
    // Obtient l'état de la musique pour cette partie, ou true par défaut
    bool shouldPlay = prefs.getBool(_gameMusicStatePrefix + gameName) ?? true;
    await setPlayingState(shouldPlay);
  }
}