import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../core/physics.dart';
import '../core/session.dart';
import '../core/sim.dart';
import '../core/vec.dart';
import '../audio/sound_engine.dart';
import 'art.dart';
import 'control_state.dart';

/// The Flame game: fixed loop, camera follow, effects, and the single
/// procedural renderer for the whole arena.
class ArenaGame extends FlameGame {
  final MatchSession session;
  final ControlState controls;
  final SoundEngine? sound;
  late ArenaRenderer renderer;
  final ValueNotifier<int> hudTick = ValueNotifier<int>(0);
  int _hudCounter = 0;

  ArenaGame({required this.session, required this.controls, this.sound});

  @override
  Color backgroundColor() => kBackdrop;

  @override
  Future<void> onLoad() async {
    final levelImage = await renderLevelImage(session.level);
    renderer = ArenaRenderer(
      session: session,
      controls: controls,
      levelImage: levelImage,
    );
    add(renderer);
  }

  @override
  void update(double dt) {
    controls.refresh();
    final input = PlayerInput()
      ..moveX = controls.moveX
      ..moveY = controls.moveY
      ..aimX = controls.aimX
      ..aimY = controls.aimY
      ..fire = controls.fire
      ..jet = controls.jet
      ..jump = controls.jump;
    session.setInput(input);
    session.update(dt);
    final frame = session.frame;
    final local = frame.localPlayer;
    final engine = sound;
    if (engine != null) {
      engine.update(dt);
      engine.frameEvents(
        frame.events,
        myId: session.myId,
        listener: local?.pos ?? Vec2.zero(),
      );
      engine.jetpack(active: local != null && local.jetting && local.fuel > 0.5);
      if (local != null) {
        engine.footsteps(
          dt,
          moving: controls.moveX.abs() > 0.12,
          onGround: local.onGround,
          alive: local.alive,
        );
      }
      engine.roundState(
        ended: frame.ended,
        matchRunning: frame.timeLeft > 0 && !frame.ended,
      );
    }
    renderer.syncFrame(dt);
    _hudCounter++;
    if (_hudCounter % 3 == 0) hudTick.value++;
    super.update(dt);
  }
}

class ArenaRenderer extends PositionComponent {
  final MatchSession session;
  final ControlState controls;
  final ui.Image levelImage;
  final List<Splat> _splats = [];
  final List<_Ring> _rings = [];
  double _shake = 0;
  double _camX = 0;
  double _camY = 0;
  double _zoom = 0.7;
  bool _camInit = false;
  final math.Random _rng = math.Random(99);
  double _walkPhase = 0;

  ArenaRenderer({
    required this.session,
    required this.controls,
    required this.levelImage,
  });

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
    _zoom = (size.y / 460).clamp(0.55, 1.3);
  }

  void syncFrame(double dt) {
    final frame = session.frame;
    final local = frame.localPlayer;
    if (local != null && local.alive) {
      _walkPhase += dt * (4 + 6 * controls.moveX.abs());
    }
    for (final e in frame.events) {
      final p = Vec2(e.x, e.y);
      switch (e.type) {
        case GameEventType.hit:
          _burst(p, 5, const Color(0xFFE2574C), 120);
          break;
        case GameEventType.explosion:
          _rings.add(_Ring(p, 0.45, 92));
          _burst(p, 12, const Color(0xFFF2A03D), 220);
          _shake = math.min(9, _shake + 6);
          break;
        case GameEventType.death:
          _burst(p, 14, const Color(0xFF8B2C2C), 200);
          _shake = math.min(7, _shake + 3);
          break;
        case GameEventType.pickup:
          _burst(p, 4, const Color(0xFFE8F1E2), 70);
          break;
        case GameEventType.impact:
          _burst(p, 2, const Color(0xFFB9AE93), 70);
          break;
        case GameEventType.meleeHit:
          _burst(p, 4, const Color(0xFFE2574C), 90);
          break;
        case GameEventType.shot:
        case GameEventType.respawn:
          break;
      }
    }
    for (final s in _splats) {
      s.step(dt);
    }
    _splats.removeWhere((s) => s.life <= 0);
    for (final r in _rings) {
      r.t += dt;
    }
    _rings.removeWhere((r) => r.t >= r.duration);
    _shake = math.max(0, _shake - dt * 22);
  }

  void _burst(Vec2 at, int count, Color color, double speed) {
    for (var i = 0; i < count; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      final v = speed * (0.35 + _rng.nextDouble());
      _splats.add(Splat(
        at.clone(),
        Vec2(math.cos(a) * v, math.sin(a) * v),
        0.25 + _rng.nextDouble() * 0.35,
        2 + _rng.nextDouble() * 3,
        color,
      ));
    }
  }

  @override
  void render(Canvas canvas) {
    final frame = session.frame;
    final level = session.level;
    final w = size.x;
    final h = size.y;
    final local = frame.localPlayer;

    final targetX = local?.pos.x ?? level.width / 2;
    final targetY = local?.pos.y ?? level.height / 2;
    final halfW = w / (2 * _zoom);
    final halfH = h / (2 * _zoom);
    final wantX = targetX
        .clamp(
          math.min(halfW, level.width / 2),
          math.max(level.width - halfW, level.width / 2),
        )
        .toDouble();
    final wantY = targetY
        .clamp(
          math.min(halfH, level.height / 2),
          math.max(level.height - halfH, level.height / 2),
        )
        .toDouble();
    if (!_camInit) {
      _camX = wantX;
      _camY = wantY;
      _camInit = true;
    } else {
      _camX += (wantX - _camX) * 0.22;
      _camY += (wantY - _camY) * 0.22;
    }
    final shakeX = (_rng.nextDouble() - 0.5) * _shake;
    final shakeY = (_rng.nextDouble() - 0.5) * _shake;

    canvas.save();
    canvas.translate(w / 2 + shakeX, h / 2 + shakeY);
    canvas.scale(_zoom);
    canvas.translate(-_camX, -_camY);

    canvas.drawImage(levelImage, Offset.zero, Paint());

    for (final pick in frame.pickups) {
      if (!pick.active) continue;
      drawPickup(canvas, pick.pos, pick.health, pick.weapon);
    }

    final players = [...frame.players]
      ..sort((a, b) {
        if (a.isLocal != b.isLocal) return a.isLocal ? 1 : -1;
        return a.pos.y.compareTo(b.pos.y);
      });
    for (final p in players) {
      drawPlayer(
        canvas,
        pos: p.pos,
        aim: p.aim,
        color: playerColor(p.colorIndex),
        alive: p.alive,
        jetting: p.jetting,
        firing: p.firing,
        walkPhase: _walkPhase + p.id,
        weapon: p.weapon,
        isLocal: p.isLocal,
        label: p.name,
        hp: p.hp,
      );
    }

    for (final pr in frame.projectiles) {
      drawProjectile(canvas, pr.pos, pr.dir, pr.weapon);
    }

    for (final s in _splats) {
      drawSplat(canvas, s);
    }
    for (final r in _rings) {
      drawExplosionRing(canvas, r.pos, r.t / r.duration, r.radius);
    }
    canvas.restore();

    _drawOffscreenMarkers(canvas, frame, w, h);
  }

  void _drawOffscreenMarkers(Canvas canvas, MatchFrame frame, double w, double h) {
    final halfW = w / (2 * _zoom);
    final halfH = h / (2 * _zoom);
    for (final p in frame.players) {
      if (p.isLocal || !p.alive) continue;
      final dx = p.pos.x - _camX;
      final dy = p.pos.y - _camY;
      if (dx.abs() < halfW - 30 && dy.abs() < halfH - 30) continue;
      final angle = math.atan2(dy, dx);
      final rx = math.cos(angle);
      final ry = math.sin(angle);
      final px = w / 2 + rx * (halfW * _zoom - 22);
      final py = h / 2 + ry * (halfH * _zoom - 22);
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(angle);
      final path = Path()
        ..moveTo(9, 0)
        ..lineTo(-5, 5)
        ..lineTo(-5, -5)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = playerColor(p.colorIndex).withValues(alpha: 0.85),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = kInk,
      );
      canvas.restore();
    }
  }
}

class _Ring {
  final Vec2 pos;
  double t = 0;
  final double duration;
  final double radius;
  _Ring(this.pos, this.duration, this.radius);
}
