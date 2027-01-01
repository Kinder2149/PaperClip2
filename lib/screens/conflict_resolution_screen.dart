// lib/screens/conflict_resolution_screen.dart
import 'package:flutter/material.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/services/persistence/game_snapshot.dart';
import 'package:paperclip2/theme/game_tone.dart';
import 'package:paperclip2/theme/paperclip_colors.dart';
import 'package:paperclip2/widgets/design_system/game_cards.dart';

enum ConflictChoice {
  keepLocal,
  keepCloud,
}

class ConflictResolutionData {
  final GameSnapshot localSnapshot;
  final GameSnapshot cloudSnapshot;
  final String enterpriseId;

  const ConflictResolutionData({
    required this.localSnapshot,
    required this.cloudSnapshot,
    required this.enterpriseId,
  });
}

/// Le téléphone et le service en ligne n'ont pas la même partie : le joueur
/// garde l'une, l'autre est effacée. Aucun retour sans choix.
class ConflictResolutionScreen extends StatelessWidget {
  final ConflictResolutionData data;

  const ConflictResolutionScreen({
    Key? key,
    required this.data,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final tone = GameTone.of(context);
    final phone = _Version.of(data.localSnapshot);
    final online = _Version.of(data.cloudSnapshot);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: tone.background,
        appBar: AppBar(
          title: const Text('Deux parties trouvées'),
          automaticallyImplyLeading: false,
          backgroundColor: tone.bar,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Ton entreprise n\'en est pas au même point sur ce téléphone et en ligne. '
                'Choisis celle que tu continues.',
                style: onCard(context).copyWith(fontSize: 15),
              ),
              const SizedBox(height: 12),
              _comparison(context, phone, online),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: tone.alertText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'L\'autre sera effacée pour toujours.',
                      style: TextStyle(color: tone.alertText, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BuyButton(
                icon: Icons.phone_android,
                label: 'Garder celle du téléphone',
                onPressed: () => _confirm(context, ConflictChoice.keepLocal, lost: online),
              ),
              const SizedBox(height: 10),
              BuyButton(
                icon: Icons.cloud_outlined,
                label: 'Garder celle en ligne',
                onPressed: () => _confirm(context, ConflictChoice.keepCloud, lost: phone),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Le choix est définitif : rappelle ce qui va disparaître.
  Future<void> _confirm(BuildContext context, ConflictChoice choice, {required _Version lost}) async {
    final keepsPhone = choice == ConflictChoice.keepLocal;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(keepsPhone ? 'Garder celle du téléphone ?' : 'Garder celle en ligne ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tu perds pour toujours celle ${keepsPhone ? 'en ligne' : 'du téléphone'} :'),
            const SizedBox(height: 12),
            Text(
              [
                '« ${lost.name} », niveau ${lost.level}',
                '${lost.total} trombones produits',
                lost.money,
                '${lost.playTime} de jeu',
              ].join('\n'),
              style: const TextStyle(fontWeight: FontWeight.bold, height: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: PaperclipColors.alertText),
            child: const Text('Garder et effacer l\'autre'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Revenir au choix'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) Navigator.of(context).pop(choice);
  }

  Widget _comparison(BuildContext context, _Version phone, _Version online) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: GameTone.of(context).card(PaperclipColors.cardStock),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          _row(context, '', 'Ce téléphone', 'En ligne', isHeader: true),
          _row(context, 'Entreprise', phone.name, online.name),
          _row(context, 'Niveau', phone.level, online.level),
          _row(context, 'Trombones produits', phone.total, online.total),
          _row(context, 'Argent', phone.money, online.money),
          _row(context, 'Temps de jeu', phone.playTime, online.playTime),
          _row(context, 'Dernière fois', phone.lastPlayed, online.lastPlayed),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String phone, String online,
      {bool isHeader = false}) {
    // Les grands nombres rétrécissent au lieu d'être coupés.
    Widget value(String text) => Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: onCard(context)
                    .copyWith(fontSize: isHeader ? 14 : 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(label, style: onCardSoft(context))),
          value(phone),
          value(online),
        ],
      ),
    );
  }
}

/// Ce que le joueur reconnaît d'une partie, prêt à afficher.
class _Version {
  final String name;
  final String level;
  final String total;
  final String money;
  final String playTime;
  final String lastPlayed;

  const _Version({
    required this.name,
    required this.level,
    required this.total,
    required this.money,
    required this.playTime,
    required this.lastPlayed,
  });

  factory _Version.of(GameSnapshot snapshot) {
    final player = snapshot.core['playerManager'] as Map? ?? const {};
    final level = snapshot.core['levelSystem'] as Map? ?? const {};
    final stats = snapshot.stats ?? const <String, dynamic>{};
    final played = DateTime.tryParse(
        '${snapshot.metadata['lastActiveAt'] ?? snapshot.metadata['lastModified']}');
    num number(Object? value) => value is num ? value : 0;
    return _Version(
      name: snapshot.metadata['enterpriseName'] as String? ?? 'Sans nom',
      level: '${number(level['level'])}',
      total: GameFormat.intWithSeparators(number(stats['totalPaperclipsProduced']).round()),
      money: GameFormat.money(number(player['money']).toDouble()),
      playTime: GameFormat.duration(Duration(seconds: number(stats['totalGameTimeSec']).round())),
      lastPlayed: played == null ? 'Inconnue' : GameFormat.dateTime(played).replaceFirst(' à ', '\n'),
    );
  }
}
