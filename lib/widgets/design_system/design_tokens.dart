import 'package:flutter/material.dart';

/// Constantes de design réutilisables pour l'application PaperClip2
/// 
/// Ce fichier centralise tous les tokens de design (espacements, tailles, opacités, etc.)
/// pour assurer une cohérence visuelle à travers toute l'application.
class DesignTokens {
  // Empêcher l'instanciation
  DesignTokens._();

  // ==================== ESPACEMENTS ====================
  
  /// Espacement petit (8px) - Entre éléments proches
  static const double kSpacingSmall = 8.0;
  
  /// Espacement moyen (12px) - Entre éléments dans une section
  static const double kSpacingMedium = 12.0;
  
  /// Espacement large (16px) - Padding de cards
  static const double kSpacingLarge = 16.0;
  
  /// Espacement entre sections (20px)
  static const double kSpacingSectionGap = 20.0;

  // ==================== TAILLES EMOJI ====================

  /// Emoji large (32px) - Pour headers de panels
  static const double kEmojiSizeLarge = 32.0;

  // ==================== OPACITÉS ====================

  // ==================== BORDER RADIUS ====================

  // ==================== TAILLES DE TEXTE ====================

  // ==================== LARGEURS DE BORDURE ====================

  /// Largeur bordure fine (1px)
  static const double kBorderWidthThin = 1.0;

  // ==================== HAUTEURS ====================
  
  /// Hauteur séparateur vertical (50px)
  static const double kSeparatorHeight = 50.0;

  // ==================== HELPERS ====================
  
  /// Retourne un EdgeInsets avec padding standard pour cards
  static EdgeInsets get cardPadding => const EdgeInsets.all(kSpacingLarge);
  
  /// Retourne un SizedBox avec espacement entre sections
  static SizedBox get sectionGap => const SizedBox(height: kSpacingSectionGap);

  /// Retourne un SizedBox avec espacement petit
  static SizedBox get smallGap => const SizedBox(height: kSpacingSmall);
  
}
