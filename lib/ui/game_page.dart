import 'dart:async';

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/app_audio.dart';
import '../core/server.dart';
import '../core/session.dart';
import '../game/arena_game.dart';
import '../game/control_state.dart';
import 'controls.dart';
import 'hud.dart';
import 'theme.dart';

class GamePage extends StatefulWidget {
  final MatchSession session;
  final GameServer? server;
  const GamePage({super.key, required this.session, this.server});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  final ControlState _controls = ControlState();
  late final ArenaGame _game;
  Timer? _uiTimer;

  @override
  void initState() {
    super.initState();
    _game = ArenaGame(
      session: widget.session,
      controls: _controls,
      sound: appAudio,
    );
    _uiTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    widget.session.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1714),
        title: const Text('تخرج من الماتش؟', style: TextStyle(color: kSand)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _rematch() {
    widget.server?.beginMatch();
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.session.frame;
    final waiting = !widget.session.isHost && frame.players.isEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        backgroundColor: kBackdrop,
        body: Stack(
          children: [
            Positioned.fill(child: GameWidget(game: _game)),
            Positioned(
              left: 10,
              right: 10,
              top: 6,
              child: IgnorePointer(child: HudBar(session: widget.session)),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 10,
              child: IgnorePointer(child: HudStatus(session: widget.session)),
            ),
            Positioned.fill(child: StickPad(state: _controls)),
            Positioned(
              right: 6,
              top: 84,
              child: GestureDetector(
                onTap: () {
                  appAudio.uiTap();
                  setState(() => appAudio.setMuted(!appAudio.muted));
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: kPanel,
                    shape: BoxShape.circle,
                    border: Border.all(color: kPanelEdge),
                  ),
                  child: Icon(
                    appAudio.muted ? Icons.volume_off : Icons.volume_up,
                    color: appAudio.muted ? kBlood : kSand,
                    size: 18,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 6,
              top: 44,
              child: GestureDetector(
                onTap: _confirmExit,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: kPanel,
                    shape: BoxShape.circle,
                    border: Border.all(color: kPanelEdge),
                  ),
                  child: const Icon(Icons.close, color: kSand, size: 18),
                ),
              ),
            ),
            if (frame.ended)
              Positioned.fill(
                child: Container(
                  color: const Color(0xAA000000),
                  child: ScoreboardPanel(
                    session: widget.session,
                    onRematch: widget.server != null ? _rematch : null,
                    onExit: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            if (waiting && !frame.ended)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 90,
                child: Center(
                  child: Text(
                    'مستنيين الهوست يبدأ الماتش...',
                    style: TextStyle(color: kSand, fontSize: 14),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
