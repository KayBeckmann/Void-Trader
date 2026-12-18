import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../game/save_game.dart';
import '../game/void_trader_game.dart';
import '../ui/design_tokens.dart';
import '../ui/game_hud.dart';
import '../ui/widgets/hud_panel.dart';

class VoidTraderApp extends StatefulWidget {
  VoidTraderApp({super.key, SaveStore? store}) : store = store ?? PreferencesSaveStore();

  /// Ablage des Spielstands — in Tests austauschbar.
  final SaveStore store;

  @override
  State<VoidTraderApp> createState() => _VoidTraderAppState();
}

class _VoidTraderAppState extends State<VoidTraderApp> {
  // Bewusst als Feld statt in build() erzeugt: build() kann mehrfach laufen
  // — ein neues VoidTraderGame() pro Rebuild würde den Spielstand jedes Mal
  // zurücksetzen.
  final VoidTraderGame game = VoidTraderGame();

  /// Gefundener Spielstand, über den der Startdialog entscheidet.
  Map<String, dynamic>? _pendingSave;

  @override
  void initState() {
    super.initState();
    game.onAutosave = _save;
    _lookForSave();
  }

  Future<void> _lookForSave() async {
    try {
      final raw = await widget.store.load();
      if (raw == null) return;
      final json = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (!SaveGame.supportsVersion(json['version']) || json['seed'] != game.seed) return;
      if (!mounted) return;
      setState(() => _pendingSave = json);
      // Die Zeit läuft erst, wenn entschieden ist, welcher Stand gilt.
      game.pauseEngine();
    } on Object {
      // Kaputter oder fremder Spielstand: einfach neu beginnen.
    }
  }

  void _save() {
    if (_pendingSave != null) return; // Noch nicht entschieden — nichts überschreiben.
    widget.store.save(jsonEncode(SaveGame.capture(game)));
  }

  Future<void> _resume() async {
    final save = _pendingSave;
    if (save == null) return;
    await game.loaded;
    SaveGame.restore(game, save);
    game.feedbackMessage.value = 'Spielstand geladen — ${SaveGame.summary(save)}.';
    _closeResumeDialog();
  }

  Future<void> _newGame() async {
    await widget.store.clear();
    _closeResumeDialog();
  }

  void _closeResumeDialog() {
    setState(() => _pendingSave = null);
    game.resumeEngine();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Void Trader',
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            GameWidget(
              game: game,
              overlayBuilderMap: {'hud': (context, _) => GameHud(game: game)},
              initialActiveOverlays: const ['hud'],
            ),
            if (_pendingSave != null)
              _ResumeDialog(
                summary: SaveGame.summary(_pendingSave!),
                onResume: _resume,
                onNewGame: _newGame,
              ),
          ],
        ),
      ),
    );
  }
}

class _ResumeDialog extends StatelessWidget {
  final String summary;
  final VoidCallback onResume;
  final VoidCallback onNewGame;

  const _ResumeDialog({required this.summary, required this.onResume, required this.onNewGame});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xB0070B14),
      child: Center(
        child: HudPanel(
          child: Padding(
            padding: const EdgeInsets.all(VtSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/app_icon.png', width: 96, height: 96, filterQuality: FilterQuality.none),
                const SizedBox(height: VtSpacing.sm),
                const Text(
                  'Void Trader',
                  style: TextStyle(color: VtColors.accentAmber, fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: VtSpacing.sm),
                Text(
                  'Gespeicherter Spielstand gefunden: $summary',
                  style: const TextStyle(color: VtColors.textPrimary, fontSize: 14),
                ),
                const SizedBox(height: VtSpacing.lg),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(onPressed: onResume, child: const Text('Weiterspielen')),
                    const SizedBox(width: VtSpacing.md),
                    OutlinedButton(onPressed: onNewGame, child: const Text('Neues Spiel')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
