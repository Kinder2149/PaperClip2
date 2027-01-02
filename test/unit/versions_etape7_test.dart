// 3.1.0, étape 7 : chaque nouvelle version est plus rapide que la précédente.
//
// Dix versions enchaînées, chacune lancée dès que la précédente est finie, sans
// attente, pour plusieurs emplois du temps, ordres d'achat et heures de départ.
//
// Ce qui est comparé : le temps entre le début d'une version et son dernier
// trombone. Le jour de la fin ne se compare pas seul : la scène attend le retour
// du joueur, et une version relancée le soir commence par une nuit. Le dernier
// groupe le compare donc à heure de départ égale.
//
// Toutes les combinaisons (une heure environ), avec le compte des exceptions :
//   VERSIONS_COMPLET=1 flutter test test/unit/versions_etape7_test.dart
// Relevé du 2027-01-01, 1 080 passages d'une version à la suivante : dernier
// trombone plus tôt 862 fois sur 864 (les deux autres : 40 et 70 secondes plus
// tard, version 10) ; joueur distrait, moins de travail 216 fois sur 216 ; à heure
// de départ égale, fin jamais plus tard, sauf 1 fois sur 1 080 (joueur distrait).
// Relancée aussitôt, la fin vue par le joueur recule 95 fois sur 1 080, de 1 à 8 h
// (16 h trois fois) : elle attend son prochain passage.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'simulateur.dart';

const versions = 10;

typedef Cas = (Joueur joueur, Achats achats, int heure);

const _profils = [Joueur.reference, Joueur.leger, Joueur.assidu];

final bool _complet = Platform.environment['VERSIONS_COMPLET'] != null;

/// Chaque profil avec chaque ordre, chaque heure au moins deux fois.
final List<Cas> _suivis = _complet
    ? [
        for (final j in _profils)
          for (final a in Achats.values)
            if (a != Achats.distrait && a != Achats.sansEconomie)
              for (final h in [6, 8, 10, 13, 15, 18, 20, 22]) (j, a, h),
      ]
    : const [
        (Joueur.reference, Achats.auMoinsCher, 18),
        (Joueur.reference, Achats.automatesDAbord, 8),
        (Joueur.reference, Achats.recherchesDAbord, 13),
        (Joueur.leger, Achats.auMoinsCher, 22),
        (Joueur.leger, Achats.automatesDAbord, 13),
        (Joueur.leger, Achats.recherchesDAbord, 8),
        (Joueur.assidu, Achats.auMoinsCher, 8),
        (Joueur.assidu, Achats.automatesDAbord, 18),
        (Joueur.assidu, Achats.recherchesDAbord, 22),
      ];

/// Ne règle jamais le prix, n'ouvre jamais le Labo : ni agent ni recherche
/// permanente, et une usine à sec la nuit.
final List<Cas> _distraits = [
  for (final j in _profils)
    for (final h in _complet ? [6, 8, 10, 13, 15, 18, 20, 22] : [if (j == Joueur.leger) 8 else 18])
      (j, Achats.distrait, h),
];

String _nom(Cas cas) => '${cas.$1.nom}, ${cas.$2.name}, départ ${cas.$3} h 30';

Future<List<Resultat>> _enchainer(Cas cas, {bool memeHeure = false}) async {
  SharedPreferences.setMockInitialValues({});
  final (joueur, achats, heure) = cas;
  final jeu = Simulateur(joueur, achats: achats, depart: DateTime.utc(2027, 1, 4, heure, 30));
  final parties = <Resultat>[];
  while (parties.length < versions) {
    parties.add(jeu.jouer());
    if (memeHeure) {
      final h = jeu.horloge.heure;
      final depart = DateTime.utc(h.year, h.month, h.day, heure, 30);
      jeu.horloge.heure = depart.isBefore(h) ? depart.add(const Duration(days: 1)) : depart;
    }
    await jeu.recommencer();
  }
  jeu.etat.dispose();
  return parties;
}

final Map<String, ({int essais, int exceptions})> _compte = {};

/// Aucune exception dans les cas de la suite ; le relevé complet les compte.
void _verifier(String quoi, bool juste, String detail) {
  if (!_complet) {
    expect(juste, isTrue, reason: '$quoi, $detail');
    return;
  }
  final avant = _compte[quoi] ?? (essais: 0, exceptions: 0);
  _compte[quoi] = (essais: avant.essais + 1, exceptions: avant.exceptions + (juste ? 0 : 1));
  // ignore: avoid_print
  if (!juste) print('$quoi : exception, $detail');
}

void main() {
  void decroit(List<Resultat> parties, Duration Function(Resultat) mesure, String quoi) {
    for (var i = 1; i < parties.length; i++) {
      _verifier(quoi, mesure(parties[i]) < mesure(parties[i - 1]),
          'version ${i + 1} : ${parties.map(mesure).map(lisible).join(' · ')}');
    }
  }

  group('Relancée aussitôt, chaque version fabrique son dernier trombone plus tôt', () {
    for (final cas in _suivis) {
      test(_nom(cas), () async {
        final parties = await _enchainer(cas);
        decroit(parties, (p) => p.usineArretee, 'dernier trombone');
        for (final partie in parties.skip(1)) {
          expect(partie.fin, lessThan(parties.first.fin));
        }
      });
    }
  });

  group('Joueur distrait : chaque version demande moins de travail à l\'usine', () {
    // Sans agent acheteur, l'usine est à sec une partie de chaque absence : l'heure
    // du dernier trombone dépend des nuits, le travail fourni non.
    for (final cas in _distraits) {
      test(_nom(cas), () async {
        final parties = await _enchainer(cas);
        decroit(parties, (p) => p.travail, 'temps de fabrication');
        expect(parties.last.fin, lessThan(parties.first.fin * 0.7));
      });
    }
  });

  group('À heure de départ égale, la fin ne recule jamais', () {
    for (final cas in _complet
        ? [..._suivis, ..._distraits]
        : const <Cas>[
            (Joueur.reference, Achats.automatesDAbord, 18),
            (Joueur.leger, Achats.auMoinsCher, 8),
            (Joueur.assidu, Achats.recherchesDAbord, 13),
            (Joueur.reference, Achats.distrait, 8),
          ]) {
      test(_nom(cas), () async {
        final parties = await _enchainer(cas, memeHeure: true);
        for (var i = 1; i < parties.length; i++) {
          // Deux fins peuvent tomber au même passage du joueur.
          _verifier('fin à heure égale', parties[i].fin <= parties[i - 1].fin,
              'version ${i + 1} : ${parties.map((p) => lisible(p.fin)).join(' · ')}');
        }
      });
    }
  });

  if (_complet) {
    test('moins de 1 % d\'exceptions', () {
      // ignore: avoid_print
      print(_compte);
      for (final MapEntry(:key, :value) in _compte.entries) {
        expect(value.exceptions, lessThan(value.essais * 0.01), reason: key);
      }
    });
  }
}
