import 'dart:async';

import 'package:paperclip2/services/audio/game_audio_port.dart';
import 'package:paperclip2/services/background_music.dart';

class FlutterGameAudioFacade implements GameAudioPort {
  final BackgroundMusicService _backgroundMusicService;

  FlutterGameAudioFacade(this._backgroundMusicService);

  @override
  Future<void> loadGameMusicState(String gameName) {
    return _backgroundMusicService.loadGameMusicState(gameName);
  }

  @override
  void setInBackground(bool inBackground) =>
      unawaited(_backgroundMusicService.setInBackground(inBackground));

  @override
  Future<void> playSfx(String cue) async {
    // Implémentation minimale: pas de système SFX dédié pour l'instant.
    // No-op pour éviter le couplage; pourra être relié à un AudioCache plus tard.
    return;
  }

}
