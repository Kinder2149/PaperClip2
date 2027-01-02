// lib/screens/welcome_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import '../services/runtime/runtime_actions.dart';
import '../services/app_bootstrap_controller.dart';
import '../services/persistence/game_persistence_orchestrator.dart';
import 'package:paperclip2/constants/game_config.dart';
import '../services/save_game.dart';
import '../models/game_state.dart';
import 'main_screen.dart';
import 'profile_screen.dart';
import '../services/google/google_bootstrap.dart';
import '../services/auth/firebase_auth_service.dart';
import '../utils/logger.dart';

/// Écran d'accueil — s'adapte selon l'état de l'utilisateur :
/// - Entreprise sur ce téléphone → bouton "Reprendre"
/// - Sinon                       → formulaire de création
/// Dans les deux cas : connexion Google, ou le profil si le joueur est connecté.
class WelcomeScreen extends StatefulWidget {
  /// Ouvre directement le formulaire, même si une entreprise existe.
  final bool startOver;

  const WelcomeScreen({Key? key, this.startOver = false}) : super(key: key);

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final Logger _logger = Logger.forComponent('ui-welcome');
  final TextEditingController _enterpriseNameController =
      TextEditingController();
  String? _enterpriseNameError;
  bool _isCreating = false;
  late bool _startOver = widget.startOver;

  // Sauvegardes locales — chargées au montage du widget
  List<SaveGameInfo> _localSaves = [];
  bool _savesLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadLocalSaves();
  }

  @override
  void dispose() {
    _enterpriseNameController.dispose();
    super.dispose();
  }

  /// Charge la liste des sauvegardes locales non-backup.
  Future<void> _loadLocalSaves() async {
    try {
      final all = await GamePersistenceOrchestrator.instance.listSaves();
      final nonBackup = all
          .where((m) => !m.name.contains(GameConstants.BACKUP_DELIMITER))
          .toList();
      if (mounted) {
        setState(() {
          _localSaves = nonBackup;
          _savesLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _savesLoaded = true);
    }
  }

  /// Reprend l'entreprise existante et navigue vers MainScreen.
  Future<void> _handleResumeEnterprise() async {
    if (_localSaves.isEmpty || _isCreating) return;
    setState(() => _isCreating = true);
    try {
      final runtimeActions = context.read<RuntimeActions>();
      // Encore en mémoire après un passage par ce menu : la recharger ferait
      // perdre ce qui n'est pas encore enregistré.
      if (context.read<GameState>().enterpriseId != _localSaves.first.id) {
        await runtimeActions.loadGameByIdAndStartAutoSave(_localSaves.first.id);
      }
      runtimeActions.startSession();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const MainScreen()));
    } catch (e) {
      if (kDebugMode) _logger.debug('Erreur reprise entreprise: $e');
      if (!mounted) return;
      setState(() => _isCreating = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Ta partie ne s\'est pas ouverte. Réessaie.')));
    }
  }

  Future<void> _handleCreateEnterprise() async {
    final name = _enterpriseNameController.text.trim();

    if (name.isEmpty) {
      setState(() => _enterpriseNameError = "Donne un nom à ton entreprise");
      return;
    }
    if (name.length < 3) {
      setState(
        () =>
            _enterpriseNameError = "Le nom doit contenir au moins 3 caractères",
      );
      return;
    }
    if (name.length > 30) {
      setState(
        () =>
            _enterpriseNameError = "Le nom ne peut pas dépasser 30 caractères",
      );
      return;
    }
    if (!GameConstants.ENTERPRISE_NAME_PATTERN.hasMatch(name)) {
      setState(
        () => _enterpriseNameError =
            "Le nom contient des caractères non autorisés",
      );
      return;
    }

    setState(() {
      _isCreating = true;
      _enterpriseNameError = null;
    });

    try {
      final runtimeActions = context.read<RuntimeActions>();
      final game = context.read<GameState>();
      if (_localSaves.isNotEmpty && !await _confirmReplacement(name)) {
        if (mounted) setState(() => _isCreating = false);
        return;
      }
      await runtimeActions.createNewEnterpriseAndStartAutoSave(name);
      if (_localSaves.isNotEmpty) {
        await GamePersistenceOrchestrator.instance.deleteOtherEnterprises(
          game.enterpriseId!,
        );
      }
      runtimeActions.startSession();
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const MainScreen()));
    } catch (e) {
      if (kDebugMode) _logger.debug('Erreur création entreprise: $e');
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _enterpriseNameError = "Ton entreprise n'a pas pu être créée. Réessaie.";
      });
    }
  }

  /// Une seule entreprise par joueur : la nouvelle remplace l'ancienne, en
  /// ligne aussi. Faux si le joueur garde la sienne, ou si ce n'est pas possible.
  Future<bool> _confirmReplacement(String name) async {
    final current = _localSaves.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remplacer ton entreprise ?'),
        content: Text(
          'Tu ne peux avoir qu\'une entreprise. « $name » remplacera « ${current.name} », '
          'et sa progression sera effacée définitivement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remplacer'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Garder mon entreprise'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    if (FirebaseAuthService.instance.currentUser == null) return true;
    try {
      // Sinon l'entreprise en ligne, plus avancée, reviendrait à la prochaine ouverture.
      await GamePersistenceOrchestrator.instance.deleteCloudById(
        partieId: current.id,
        evenIfOther: false,
      );
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Le service en ligne ne répond pas. '
              'Ton entreprise est toujours là : réessaie plus tard.',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _handleGoogleSignIn() async {
    try {
      if (kDebugMode) {
        _logger.debug('[WelcomeScreen] Connexion Google demandée');
      }
      await context.read<AppBootstrapController>().requestGoogleSignIn();

      try {
        final google = context.read<GoogleServicesBundle>();
        await google.identity.signIn();
        if (kDebugMode) {
          _logger.debug('[WelcomeScreen] GPG connecté avec succès');
        }
      } catch (e) {
        if (kDebugMode) {
          _logger.debug('[WelcomeScreen] GPG échec (non bloquant): $e');
        }
      }

      // Recharger les sauvegardes locales après connexion
      await _loadLocalSaves();

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Connecté avec succès')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('La connexion à Google n\'a pas abouti. Réessaie.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tout tient sur un petit téléphone ; au-delà (clavier, texte agrandi), on défile.
    final height = MediaQuery.sizeOf(context).height;
    final roomy = ((height - 560) / 340).clamp(0.2, 1.0);
    double gap(double size) => size * roomy;
    return Scaffold(
      body: Container(
        constraints: const BoxConstraints.expand(),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.deepPurple[900]!,
              Colors.deepPurple[700]!,
              Colors.purple[500]!,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: height < 720 ? 28 : 40,
                vertical: 16,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo
                  Icon(
                    Icons.business,
                    size: height < 720 ? 64 : 100,
                    color: Colors.white.withOpacity(0.9),
                  ),
                  SizedBox(height: gap(40)),

                  // Titre
                  Text(
                    "BIENVENUE",
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: 3,
                      shadows: [
                        Shadow(
                          blurRadius: 10,
                          color: Colors.black.withOpacity(0.3),
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: gap(20)),

                  // Contenu conditionnel : Reprendre ou Créer
                  StreamBuilder(
                    stream: FirebaseAuthService.instance.authStateChanges(),
                    builder: (context, snapshot) {
                      final isConnected =
                          FirebaseAuthService.instance.currentUser != null;
                      if (!_savesLoaded) {
                        return const CircularProgressIndicator(
                          color: Colors.white,
                        );
                      }
                      final hasEnterprise = _localSaves.isNotEmpty;
                      final enterpriseName = _localSaves.isNotEmpty
                          ? _localSaves.first.name
                          : '';
                      final googleIdentity = context
                          .watch<GoogleServicesBundle>()
                          .identity;
                      final avatarUrl = googleIdentity.avatarUrl;

                      if (hasEnterprise && !_startOver) {
                        // ── Mode REPRISE ───────────────────────────────────────
                        return Column(
                          children: [
                            Text(
                              "Ton empire t'attend",
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.white.withOpacity(0.9),
                                height: 1.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: gap(60)),

                            // Bouton REPRENDRE
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _isCreating
                                    ? null
                                    : _handleResumeEnterprise,
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 16,
                                  ),
                                  backgroundColor: Colors.white.withOpacity(
                                    0.9,
                                  ),
                                  foregroundColor: Colors.deepPurple[900],
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  elevation: 5,
                                ),
                                child: _isCreating
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.play_arrow,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'REPRENDRE — $enterpriseName',
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 1,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                            SizedBox(height: gap(30)),

                            // Séparateur OU
                            _buildSeparator(),
                            SizedBox(height: gap(30)),

                            _buildAccountButton(
                              context,
                              isConnected,
                              avatarUrl,
                            ),
                            SizedBox(height: gap(20)),

                            _buildNote(
                              isConnected
                                  ? "Ouvre ton profil pour gérer ton compte"
                                  : "Pour retrouver ton entreprise\nsur un autre téléphone",
                            ),
                            _buildLink(
                              'Créer une autre entreprise',
                              () => setState(() => _startOver = true),
                            ),
                          ],
                        );
                      } else {
                        // ── Mode CRÉATION ──────────────────────────────────────
                        return Column(
                          children: [
                            Text(
                              "Crée ton empire de trombones",
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.white.withOpacity(0.9),
                                height: 1.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: gap(60)),

                            // Champ de saisie du nom
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.9),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: TextField(
                                controller: _enterpriseNameController,
                                enabled: !_isCreating,
                                decoration: InputDecoration(
                                  hintText: "Nom de ton entreprise",
                                  border: InputBorder.none,
                                  errorText: _enterpriseNameError,
                                  prefixIcon: const Icon(Icons.business_center),
                                ),
                                style: const TextStyle(
                                  fontSize: 18,
                                  color: Colors.black87,
                                ),
                                textAlign: TextAlign.center,
                                onChanged: (value) {
                                  if (_enterpriseNameError != null) {
                                    setState(() => _enterpriseNameError = null);
                                  }
                                },
                                onSubmitted: (_) => _handleCreateEnterprise(),
                              ),
                            ),
                            const SizedBox(height: 15),

                            Text(
                              "Exemples : PaperClip Corp, TromboTech, ClipMaster Inc.",
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.7),
                                fontStyle: FontStyle.italic,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: gap(40)),

                            // Bouton CRÉER MON ENTREPRISE
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _isCreating
                                    ? null
                                    : _handleCreateEnterprise,
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 16,
                                  ),
                                  backgroundColor: Colors.white.withOpacity(
                                    0.9,
                                  ),
                                  foregroundColor: Colors.deepPurple[900],
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  elevation: 5,
                                ),
                                child: _isCreating
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(
                                        'CRÉER MON ENTREPRISE',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1,
                                        ),
                                      ),
                              ),
                            ),
                            SizedBox(height: gap(30)),

                            // Séparateur OU
                            _buildSeparator(),
                            SizedBox(height: gap(30)),

                            _buildAccountButton(
                              context,
                              isConnected,
                              avatarUrl,
                            ),
                            SizedBox(height: gap(20)),

                            _buildNote(
                              isConnected
                                  ? "Ouvre ton profil pour gérer ton compte"
                                  : "La connexion Google n'est pas obligatoire\npour commencer à jouer",
                            ),
                            if (hasEnterprise)
                              _buildLink(
                                'Reprendre « $enterpriseName »',
                                () => setState(() => _startOver = false),
                              ),
                          ],
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNote(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        color: Colors.white.withOpacity(0.8),
        fontStyle: FontStyle.italic,
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildLink(String text, VoidCallback onPressed) {
    return TextButton(
      onPressed: _isCreating ? null : onPressed,
      style: TextButton.styleFrom(foregroundColor: Colors.white),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          decoration: TextDecoration.underline,
          decorationColor: Colors.white,
        ),
      ),
    );
  }

  /// Le profil si le joueur est connecté, sinon la connexion Google.
  Widget _buildAccountButton(
    BuildContext context,
    bool isConnected,
    String? avatarUrl,
  ) {
    if (isConnected) return _buildProfileButton(context, avatarUrl);
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _isCreating ? null : _handleGoogleSignIn,
        icon: const Icon(Icons.login, color: Colors.white),
        label: const Text(
          'SE CONNECTER AVEC GOOGLE',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
            color: Colors.white,
          ),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          side: BorderSide(color: Colors.white.withOpacity(0.5), width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
  }

  Widget _buildSeparator() {
    return Row(
      children: [
        Expanded(
          child: Divider(color: Colors.white.withOpacity(0.3), thickness: 1),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            "OU",
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Divider(color: Colors.white.withOpacity(0.3), thickness: 1),
        ),
      ],
    );
  }

  Widget _buildProfileButton(BuildContext context, String? avatarUrl) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isCreating
            ? null
            : () {
                Navigator.of(context)
                    .push(
                      MaterialPageRoute(builder: (_) => const ProfileScreen()),
                    )
                    .then((_) {
                      // Recharger les saves au retour du profil (ex: après suppression)
                      _loadLocalSaves();
                    });
              },
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          backgroundColor: Colors.white.withOpacity(0.9),
          foregroundColor: Colors.deepPurple[900],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          elevation: 5,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.deepPurple[100],
              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                  ? NetworkImage(avatarUrl)
                  : null,
              child: avatarUrl == null || avatarUrl.isEmpty
                  ? Icon(Icons.person, size: 16, color: Colors.deepPurple[900])
                  : null,
            ),
            const SizedBox(width: 12),
            const Text(
              'MON PROFIL',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
