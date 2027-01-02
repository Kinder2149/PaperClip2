import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:paperclip2/constants/story_texts.dart';
import 'package:paperclip2/dialogs/reset_progression_dialog.dart';
import 'package:paperclip2/models/game_state.dart';
import 'package:paperclip2/services/format/game_format.dart';
import 'package:paperclip2/theme/game_tone.dart';

/// Scène de fin : les lignes arrivent une à une, puis la nouvelle version.
/// Fermer garde la partie terminée ; la scène se rouvre depuis Production.
class EndingScreen extends StatefulWidget {
  const EndingScreen({super.key});

  /// Rend vrai si une nouvelle version a été lancée.
  static Future<bool> open(BuildContext context) async {
    final started = await Navigator.of(context).push<bool>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const EndingScreen()),
    );
    return started ?? false;
  }

  @override
  State<EndingScreen> createState() => _EndingScreenState();
}

class _EndingScreenState extends State<EndingScreen> {
  static const Duration _pause = Duration(milliseconds: 2500);
  static const GameTone _tone = GameTone.shortage;

  /// Les lignes, puis « La suite… », puis la nouvelle version.
  static final int _lastStep = EndingTexts.lines.length + 2;

  late final GameState _game = context.read<GameState>();
  int _step = 1;
  Timer? _timer;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    // Déjà vue : tout s'affiche d'un coup.
    if (_game.isEndingDue) {
      _timer = Timer.periodic(_pause, (_) => _next());
    } else {
      _step = _lastStep;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _next() {
    if (_step < _lastStep) setState(() => _step++);
    if (_step >= _lastStep) _timer?.cancel();
  }

  Future<void> _restart() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const ResetProgressionDialog(),
    );
    if (confirmed != true || !mounted || _starting) return;
    _starting = true;
    final result = await _game.performProgressionReset();
    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(true);
    } else {
      _starting = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La nouvelle version n\'a pas pu démarrer. Réessaie.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = TextStyle(fontSize: 18, height: 1.4, color: _tone.text);
    final finished = _step >= _lastStep;
    return PopScope(
      // Fermée par un bouton ou par le geste retour : elle ne revient plus seule.
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result != true) _game.markEndingSeen();
      },
      child: Scaffold(
        backgroundColor: _tone.background,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: finished ? null : _next,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48,
                    minWidth: double.infinity,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.memory, size: 40, color: _tone.storyText),
                      const SizedBox(height: 28),
                      for (final (i, text) in EndingTexts.lines.indexed)
                        _Reveal(
                          visible: _step > i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(text, textAlign: TextAlign.center, style: line),
                          ),
                        ),
                      _Reveal(
                        visible: _step > EndingTexts.lines.length,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 32),
                          child: Text(
                            EndingTexts.toBeContinued,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 15, color: _tone.textSoft),
                          ),
                        ),
                      ),
                      _Reveal(visible: finished, child: _NewVersion(onRestart: _restart)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Garde sa place avant d'apparaître : les lignes déjà lues ne bougent pas.
class _Reveal extends StatelessWidget {
  final bool visible;
  final Widget child;

  const _Reveal({required this.visible, required this.child});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 700),
          child: child,
        ),
      ),
    );
  }
}

class _NewVersion extends StatelessWidget {
  final VoidCallback onRestart;

  const _NewVersion({required this.onRestart});

  @override
  Widget build(BuildContext context) {
    const tone = GameTone.shortage;
    final manager = context.read<GameState>().resetManager;
    final rewards = manager.calculatePotentialRewards();
    final bonus = TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tone.text);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tone.card(tone.background),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            EndingTexts.newVersion,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.4, color: tone.storyText),
          ),
          const SizedBox(height: 14),
          Text(
            'Bonus gagnés',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tone.textSoft),
          ),
          Text(
            EndingTexts.versionBonus,
            textAlign: TextAlign.center,
            style: bonus,
          ),
          Text(
            '+${GameFormat.intWithSeparators(rewards.quantum)} quantum',
            textAlign: TextAlign.center,
            style: bonus,
          ),
          Text(
            '+${GameFormat.intWithSeparators(rewards.innovationPoints)} points d\'innovation',
            textAlign: TextAlign.center,
            style: bonus,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: manager.canReset() ? onRestart : null,
            style: FilledButton.styleFrom(
              backgroundColor: tone.storyText,
              foregroundColor: tone.storyCard,
              disabledBackgroundColor: tone.disabledFill,
              disabledForegroundColor: tone.disabledText,
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text(EndingTexts.restart, textAlign: TextAlign.center),
          ),
          if (!manager.canReset())
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                manager.missingForReset,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: tone.textSoft),
              ),
            ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: tone.text,
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text(EndingTexts.keep, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
