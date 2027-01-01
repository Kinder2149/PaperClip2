import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:paperclip2/models/game_state.dart';
import '../services/app_bootstrap_controller.dart';
import 'main_screen.dart';
import 'welcome_screen.dart';

class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({Key? key}) : super(key: key);

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  late final AppBootstrapController _bootstrap = context.read<AppBootstrapController>();
  bool _isLeaving = false;

  @override
  void initState() {
    super.initState();
    _bootstrap.addListener(_leaveWhenReady);
    // Démarre après la première construction.
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap.bootstrap());
  }

  @override
  void dispose() {
    _bootstrap.removeListener(_leaveWhenReady);
    super.dispose();
  }

  /// Ouvre l'écran suivant une seule fois : le jeu s'il y a une partie, sinon
  /// l'accueil.
  void _leaveWhenReady() {
    if (_isLeaving || !mounted || !_bootstrap.isReady) return;
    _isLeaving = true;
    final hasGame = (context.read<GameState>().enterpriseId ?? '').isNotEmpty;
    // Prend la place de cet écran-ci, même si un choix est ouvert par-dessus.
    Navigator.of(context).replace(
      oldRoute: ModalRoute.of(context)!,
      newRoute: MaterialPageRoute<void>(
        builder: (_) => hasGame ? const MainScreen() : const WelcomeScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppBootstrapController>(
      builder: (context, bootstrap, _) {
        return Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      bootstrap.hasError
                          ? 'Erreur de démarrage'
                          : bootstrap.isSyncing
                              ? 'Je récupère ta partie en ligne…'
                              : 'Initialisation…',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    if (bootstrap.currentStep != null && !bootstrap.hasError)
                      Text(
                        bootstrap.currentStep!,
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    if (bootstrap.hasError) ...[
                      const SizedBox(height: 12),
                      Text(
                        '${bootstrap.lastError}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () {
                          bootstrap.retry();
                        },
                        child: const Text('Réessayer'),
                      ),
                      if (kDebugMode && bootstrap.lastStackTrace != null) ...[
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          child: Text(
                            bootstrap.lastStackTrace.toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
