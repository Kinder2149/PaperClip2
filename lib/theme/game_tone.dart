import 'package:flutter/material.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';

/// Couleurs du jeu selon l'histoire : claires, puis froides, puis sombres.
///
/// Les écrans gardent leurs couleurs claires de référence ([PaperclipColors]) ;
/// la teinte les éteint au moment de l'affichage. Elle ne change aucune taille.
@immutable
class GameTone extends ThemeExtension<GameTone> {
  /// De 0 (couleurs d'origine) à 1 (gris bleuté).
  final double cold;

  /// De 0 (écran clair) à 1 (écran sombre de la pénurie).
  final double dark;

  const GameTone({this.cold = 0, this.dark = 0});

  static const GameTone bright = GameTone();
  static const GameTone shortage = GameTone(cold: 1, dark: 1);

  /// Voir GameState.storyMood : 0 claires, 1 à 4 plus froides, 5 sombres.
  factory GameTone.forMood(int mood) =>
      mood >= 5 ? shortage : GameTone(cold: const [0.0, 0.3, 0.5, 0.7, 0.9][mood]);

  static GameTone of(BuildContext context) =>
      Theme.of(context).extension<GameTone>() ?? bright;

  Color _mix(Color base, int coldColor, int darkColor) {
    if (cold == 0 && dark == 0) return base;
    return Color.lerp(Color.lerp(base, Color(coldColor), cold), Color(darkColor), dark)!;
  }

  /// Fond de carte.
  Color card(Color base) => _mix(base, 0xFFD3DADF, 0xFF2A323D);

  /// Bouton d'action, texte blanc.
  Color action(Color base) => _mix(base, 0xFF455A64, 0xFF52657A);

  Color get background => _mix(PaperclipColors.gameBackground, 0xFFEDF0F2, 0xFF161A20);
  Color get text => _mix(PaperclipColors.gameText, 0xFF1C1B1F, 0xFFE8ECF1);
  Color get textSoft => _mix(PaperclipColors.gameTextSoft, 0xFF48525B, 0xFFA3AEBB);
  Color get accentText => _mix(PaperclipColors.gameBar, 0xFF37474F, 0xFFE8ECF1);
  Color get alertText => _mix(PaperclipColors.alertText, 0xFF9B2C2C, 0xFFFFC9C4);

  Color get bar => _mix(PaperclipColors.gameBar, 0xFF3F4D5C, 0xFF232A34);
  Color get badge => _mix(PaperclipColors.gameBadge, 0xFF2B3744, 0xFF13171C);
  Color get ringTrack => _mix(PaperclipColors.gameRingTrack, 0xFF75828F, 0xFF4A535E);
  Color get nav => _mix(PaperclipColors.navBackground, 0xFFE1E6EA, 0xFF1D232B);
  Color get navIndicator => _mix(PaperclipColors.navIndicator, 0xFFC3CDD5, 0xFF3B4654);

  Color get sliderTrack => _mix(PaperclipColors.sliderTrack, 0xFFA3AFB8, 0xFF4A5665);
  Color get gaugeTrack => _mix(PaperclipColors.gaugeTrack, 0xFFB9C2C9, 0xFF13171C);

  Color get storyCard => _mix(PaperclipColors.storyCard, 0xFFDDE3E8, 0xFF3A1D20);
  Color get storyText => _mix(PaperclipColors.storyText, 0xFF27333D, 0xFFFFC9C4);

  /// Bulles de la conversation : l'IA (texte blanc), puis Camille ([text]).
  Color get chatAi => _mix(PaperclipColors.chatAi, 0xFF37474F, 0xFF52657A);
  Color get chatCamille => _mix(Colors.white, 0xFFFFFFFF, 0xFF1F1214);

  Color get chatBonus => _mix(PaperclipColors.cardMoney, 0xFFC9DDD0, 0xFF1F3A2B);
  Color get chatMalus => _mix(PaperclipColors.chatMalus, 0xFFE8D0D3, 0xFF4A2226);
  Color get goodText => _mix(PaperclipColors.goodText, 0xFF1F5130, 0xFFB9E6C0);

  /// Bouton éteint : il dit souvent ce qui manque, il doit rester lisible.
  Color get disabledFill =>
      Color.lerp(text.withValues(alpha: 0.12), const Color(0xFF39424E), dark)!;
  Color get disabledText => Color.lerp(text.withValues(alpha: 0.7), const Color(0xFFA3AEBB), dark)!;

  @override
  GameTone copyWith({double? cold, double? dark}) =>
      GameTone(cold: cold ?? this.cold, dark: dark ?? this.dark);

  @override
  GameTone lerp(GameTone? other, double t) => other == null
      ? this
      : GameTone(
          cold: cold + (other.cold - cold) * t,
          dark: dark + (other.dark - dark) * t,
        );

  @override
  bool operator ==(Object other) => other is GameTone && other.cold == cold && other.dark == dark;

  @override
  int get hashCode => Object.hash(cold, dark);
}
