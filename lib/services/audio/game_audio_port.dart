abstract class GameAudioPort {
  /// Charge l'état musical (BGM) lié à une partie (lecture/pause mémorisée)
  Future<void> loadGameMusicState(String gameName);

  /// Coupe la musique en arrière-plan, et la rend au retour si elle jouait.
  void setInBackground(bool inBackground);

  /// Joue un effet sonore court identifié par un cue logique (ex: 'unlock', 'warning')
  Future<void> playSfx(String cue);

}
