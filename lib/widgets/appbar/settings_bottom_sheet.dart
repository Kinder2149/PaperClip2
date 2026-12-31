// lib/widgets/appbar/settings_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/constants/game_config.dart';
import 'package:paperclip2/services/background_music.dart';
import 'package:paperclip2/screens/welcome_screen.dart';
import 'package:paperclip2/screens/profile_screen.dart';
import 'package:paperclip2/services/save_system/local_save_game_manager.dart';
import 'package:paperclip2/services/auth/firebase_auth_service.dart';
import 'package:paperclip2/widgets/save_button.dart';
import 'package:paperclip2/services/app_bootstrap_controller.dart';
import 'package:paperclip2/services/google/google_bootstrap.dart';
import 'package:paperclip2/services/notification_manager.dart';

// Bottom sheet Paramètres réutilisable pour l'interface principale
Future<void> showSettingsBottomSheet(BuildContext context) async {
  final gameState = context.read<GameState>();
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: const [
                        Icon(Icons.settings, size: 24),
                        SizedBox(width: 8),
                        Text(
                          'Paramètres',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  _MusicSwitch(enterpriseName: gameState.enterpriseName),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 0,
                    color: Colors.grey[50],
                    child: ExpansionTile(
                      leading: const Icon(Icons.save_outlined),
                      title: const Text('Sauvegardes'),
                      initiallyExpanded: true,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.refresh),
                          title: const Text('Nouvelle partie'),
                          onTap: () => _showNewGameConfirmation(context),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.save),
                          title: const Text('Sauvegarder'),
                          subtitle: Builder(builder: (context) {
                            final enterpriseId = gameState.enterpriseId;
                            if (enterpriseId == null || enterpriseId.isEmpty) {
                              return const Text('Dernière sauvegarde: Jamais');
                            }
                            return FutureBuilder(
                              future: LocalSaveGameManager.getInstance().then((mgr) => mgr.loadSave(enterpriseId)),
                              builder: (context, snapshot) {
                                if (snapshot.connectionState == ConnectionState.waiting) {
                                  return const Text('Dernière sauvegarde: …');
                                }
                                final save = snapshot.data;
                                if (save == null) {
                                  return const Text('Dernière sauvegarde: Jamais');
                                }
                                final dt = save.lastSaveTime;
                                final diff = DateTime.now().difference(dt);
                                String humanized;
                                if (diff.inSeconds < 60) {
                                  humanized = 'il y a ${diff.inSeconds}s';
                                } else if (diff.inMinutes < 60) {
                                  humanized = 'il y a ${diff.inMinutes}m';
                                } else if (diff.inHours < 24) {
                                  humanized = 'il y a ${diff.inHours}h';
                                } else {
                                  final d = dt.toLocal();
                                  humanized = '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')} ${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
                                }
                                return Text('Dernière sauvegarde: $humanized');
                              },
                            );
                          }),
                          onTap: () {
                            Navigator.pop(context);
                            SaveButton.saveGame(context);
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.home),
                          title: const Text('Retour au menu principal'),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(builder: (context) => const WelcomeScreen()),
                              (route) => false,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Section Compte (visible si connecté)
                  StreamBuilder(
                    stream: FirebaseAuthService.instance.authStateChanges(),
                    builder: (context, snapshot) {
                      final isConnected = FirebaseAuthService.instance.currentUser != null;
                      
                      if (!isConnected) {
                        return Card(
                          elevation: 0,
                          color: Colors.deepPurple[50],
                          child: ListTile(
                            leading: const Icon(Icons.login, color: Colors.deepPurple),
                            title: const Text(
                              'Se connecter avec Google',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: const Text('Pour retrouver ton entreprise sur un autre téléphone'),
                            onTap: () => _signInWithGoogle(context),
                          ),
                        );
                      }
                      
                      return Column(
                        children: [
                          Card(
                            elevation: 0,
                            color: Colors.deepPurple[50],
                            child: ListTile(
                              leading: const Icon(Icons.person, color: Colors.deepPurple),
                              title: const Text(
                                'Mon Profil',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                FirebaseAuthService.instance.currentUser?.email ?? '',
                                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                              ),
                              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      );
                    },
                  ),
                  Card(
                    elevation: 0,
                    color: Colors.grey[50],
                    child: ExpansionTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('Informations'),
                      children: [
                        ListTile(
                          leading: const Icon(Icons.business_outlined),
                          title: const Text('Entreprise'),
                          subtitle: Text([
                            gameState.enterpriseName,
                            if (gameState.enterpriseCreatedAt != null)
                              'créée le ${gameState.enterpriseCreatedAt!.toString().split(' ')[0]}',
                            if (gameState.enterpriseId != null) 'ID ${gameState.enterpriseId}',
                          ].join('\n')),
                        ),
                        ListTile(
                          leading: const Icon(Icons.timer_outlined),
                          title: const Text('Temps de jeu'),
                          subtitle: Text(gameState.formattedPlayTime),
                        ),
                        ListTile(
                          leading: const Icon(Icons.stars_outlined),
                          title: const Text('Niveau'),
                          subtitle: Text('${gameState.level.level}'),
                        ),
                        const ListTile(
                          leading: Icon(Icons.info),
                          title: Text('Version ${GameConstants.APP_VERSION}'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _signInWithGoogle(BuildContext context) async {
  final bootstrap = context.read<AppBootstrapController>();
  final google = context.read<GoogleServicesBundle>();
  Navigator.pop(context);
  try {
    await bootstrap.requestGoogleSignIn();
  } catch (_) {
    NotificationManager.instance.showNotification(
      message: 'La connexion à Google n\'a pas abouti. Réessaie.',
      level: NotificationLevel.WARNING,
    );
    return;
  }
  try {
    await google.identity.signIn();
  } catch (_) {} // Facultatif : ne sert qu'à l'affichage du profil.
  NotificationManager.instance.showNotification(
    message: 'Connecté avec Google',
    level: NotificationLevel.SUCCESS,
  );
}

class _MusicSwitch extends StatefulWidget {
  final String enterpriseName;

  const _MusicSwitch({required this.enterpriseName});

  @override
  State<_MusicSwitch> createState() => _MusicSwitchState();
}

class _MusicSwitchState extends State<_MusicSwitch> {
  @override
  Widget build(BuildContext context) {
    final music = context.read<BackgroundMusicService>();
    return SwitchListTile(
      secondary: Icon(music.isPlaying ? Icons.volume_up : Icons.volume_off),
      title: const Text('Musique'),
      value: music.isPlaying,
      onChanged: (value) async {
        await music.setPlayingState(value);
        await music.saveGameMusicState(widget.enterpriseName, value);
        if (mounted) setState(() {});
      },
    );
  }
}

void _showNewGameConfirmation(BuildContext context) {
  final enterpriseName = context.read<GameState>().enterpriseName;
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.warning),
          SizedBox(width: 8),
          Text('Nouvelle partie'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Veux-tu vraiment créer une nouvelle partie ?'),
          const SizedBox(height: 8),
          Text(
            'Ta nouvelle entreprise remplacera « $enterpriseName ». '
            'Rien n\'est effacé avant ta confirmation à l\'écran suivant.',
            style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.red),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context); // ferme le dialogue
            Navigator.pop(context); // ferme la bottom sheet
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (context) => const WelcomeScreen(startOver: true)),
              (route) => false,
            );
          },
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Nouvelle partie'),
        ),
      ],
    ),
  );
}
