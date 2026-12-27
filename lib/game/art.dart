import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/level.dart';
import '../core/sim.dart';
import '../core/vec.dart';
import '../core/weapons.dart';

/// All art is drawn in code: no image assets, nothing licensed. Stone blocks,
/// stick figures and crates are procedural doodles.

const Color kInk = Color(0xFF12100E);
const Color kRock = Color(0xFF4A4238);
const Color kRockDark = Color(0xFF3A342C);
const Color kRockLight = Color(0xFF4A443C);
const Color kMoss = Color(0xFF47543C);
const Color kBoneTint = Color(0xFFC9C0A6);
const Color kBackdrop = Color(0xFF14120F);

double _hash01(int x, int y, [int salt = 0]) {
  var h = (x * 374761393 + y * 668265263 + salt * 2246822519) & 0x7FFFFFFF;
  h = (h ^ (h >> 13)) * 1274126177 & 0x7FFFFFFF;
  return (h % 10000) / 10000.0;
}

/// Pre-render the whole cave to one image so the frame loop only blits.
Future<ui.Image> renderLevelImage(Level level) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = level.width;
  final h = level.height;
  final ts = level.tileSize;

  // Backdrop.
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = kBackdrop,
  );
  // Faint depth wash so the halls read as one cave.
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.5, h * 0.35),
        w * 0.75,
        [const Color(0x14FFFFFF), const Color(0x00000000)],
      ),
  );

  // Faint grit across the open cave: without it the halls read as pure void.
  for (var i = 0; i < 5200; i++) {
    final gx = _hash01(i, 7, 3) * w;
    final gy = _hash01(i, 11, 5) * h;
    if (level.isSolidAt(gx, gy)) continue;
    canvas.drawCircle(
      Offset(gx, gy),
      0.8 + _hash01(i, 13, 9) * 1.6,
      Paint()..color = const Color(0x14E8DFC8),
    );
  }

  final fill = Paint()..style = PaintingStyle.fill;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..color = kInk;

  for (var y = 0; y < level.rows; y++) {
    for (var x = 0; x < level.cols; x++) {
      final t = level.tileAt(x, y);
      if (t == kEmpty) continue;
      final rect = Rect.fromLTWH(x * ts, y * ts, ts, ts);
      switch (t) {
        case kMoss:
          fill.color = kMoss;
        case kBone:
          fill.color = const Color(0xFF4A443B);
        case kStoneDark:
          fill.color = kRockDark;
        default:
          fill.color = kRock;
      }
      canvas.drawRect(rect, fill);

      // Only outline tiles whose neighbour is open, so walls read as edges.
      final openAbove = level.tileAt(x, y - 1) == kEmpty;
      final openBelow = level.tileAt(x, y + 1) == kEmpty;
      final openLeft = level.tileAt(x - 1, y) == kEmpty;
      final openRight = level.tileAt(x + 1, y) == kEmpty;
      if (openAbove || openBelow || openLeft || openRight) {
        final path = Path();
        if (openAbove) {
          path.moveTo(rect.left, rect.top);
          path.lineTo(rect.right, rect.top);
        }
        if (openBelow) {
          path.moveTo(rect.left, rect.bottom);
          path.lineTo(rect.right, rect.bottom);
        }
        if (openLeft) {
          path.moveTo(rect.left, rect.top);
          path.lineTo(rect.left, rect.bottom);
        }
        if (openRight) {
          path.moveTo(rect.right, rect.top);
          path.lineTo(rect.right, rect.bottom);
        }
        canvas.drawPath(path, stroke);
      }
      // Lit top face, so ledges read as ledges.
      if (openAbove) {
        canvas.drawLine(
          Offset(rect.left + 1, rect.top + 1.5),
          Offset(rect.right - 1, rect.top + 1.5),
          Paint()
            ..strokeWidth = 2.6
            ..color = const Color(0xFF6E6454),
        );
      }

      // Brick seams and the odd doodle detail.
      final r1 = _hash01(x, y, 1);
      final detail = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0x22FFFFFF);
      if (r1 < 0.55) {
        canvas.drawLine(
          Offset(rect.left + 3, rect.top + ts * 0.5),
          Offset(rect.right - 3, rect.top + ts * 0.5),
          detail,
        );
      }
      if (r1 > 0.85) {
        // a little skull-ish doodle on some blocks
        final c = rect.center;
        canvas.drawCircle(c, 3.2, Paint()..color = const Color(0x33FFFFFF));
        canvas.drawCircle(
            c.translate(-1.1, -0.6), 0.9, Paint()..color = kBackdrop);
        canvas.drawCircle(
            c.translate(1.1, -0.6), 0.9, Paint()..color = kBackdrop);
      } else if (r1 < 0.12) {
        final c = rect.center;
        canvas.drawCircle(
          c,
          4.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0x33FFFFFF),
        );
      }
      if (t == kBone) {
        canvas.drawLine(
          Offset(rect.left + 6, rect.bottom - 6),
          Offset(rect.right - 6, rect.bottom - 6),
          Paint()
            ..strokeWidth = 2.4
            ..color = const Color(0x33C9C0A6),
        );
      }
    }
  }
  final picture = recorder.endRecording();
  return picture.toImage(w.toInt(), h.toInt());
}

/// A stick-figure soldier drawn straight onto the canvas.
void drawPlayer(
  Canvas canvas, {
  required Vec2 pos,
  required double aim,
  required Color color,
  required bool alive,
  required bool jetting,
  required bool firing,
  required double walkPhase,
  required WeaponId weapon,
  required bool isLocal,
  String? label,
  int hp = 100,
  double scale = 1,
  bool showName = true,
}) {
  canvas.save();
  canvas.translate(pos.x, pos.y);
  canvas.scale(scale);

  if (!alive) {
    // A little grave cross instead of the body.
    final p = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0, -6), const Offset(0, 10), p);
    canvas.drawLine(const Offset(-6, 0), const Offset(6, 0), p);
    canvas.restore();
    return;
  }

  final ink = Paint()
    ..color = kInk
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final body = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.4
    ..strokeCap = StrokeCap.round;
  final skin = Paint()..color = const Color(0xFFF3E7D3);

  final dir = Vec2(math.cos(aim), math.sin(aim));
  final facing = dir.x >= 0 ? 1.0 : -1.0;
  final swing = math.sin(walkPhase) * 6;
  final air = jetting;

  // Jetpack flames first (behind the body).
  if (jetting) {
    final flame = Path()
      ..moveTo(-4, 4)
      ..lineTo(0, 22 + math.sin(walkPhase * 3) * 4)
      ..lineTo(4, 4)
      ..close();
    canvas.drawPath(flame, Paint()..color = const Color(0xFFF2A03D));
    final flame2 = Path()
      ..moveTo(-2, 4)
      ..lineTo(0, 14 + math.sin(walkPhase * 3) * 3)
      ..lineTo(2, 4)
      ..close();
    canvas.drawPath(flame2, Paint()..color = const Color(0xFFFFE08A));
  }

  // Legs.
  final legY = air ? 8.0 : 10.0;
  canvas.drawLine(Offset(0, 2), Offset(-3 + swing * 0.5, legY), ink);
  canvas.drawLine(Offset(0, 2), Offset(4 - swing * 0.5, legY), ink);
  // Torso.
  canvas.drawLine(const Offset(0, -6), const Offset(0, 2), body);
  // Backpack.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(-facing * 8 - 2, -6, 5, 9),
      const Radius.circular(1.5),
    ),
    Paint()..color = const Color(0xFF5A5A5A),
  );
  // Head.
  canvas.drawCircle(const Offset(0, -11), 5.2, skin);
  canvas.drawCircle(const Offset(0, -11), 5.2, ink);
  // Helmet strap / goggles hint.
  canvas.drawLine(
    Offset(-4 * facing, -12.5),
    Offset(2 * facing, -12.5),
    Paint()
      ..color = kInk
      ..strokeWidth = 1.6,
  );

  // Arms point along the aim.
  final shoulder = const Offset(0, -4);
  final hand = Offset(dir.x * 13, -4 + dir.y * 11);
  canvas.drawLine(shoulder, hand, ink);

  // Weapon in hand.
  _drawWeapon(canvas, weapon, hand, aim, ink);

  if (firing) {
    final flash = Offset(
      hand.dx + dir.x * 12,
      hand.dy + dir.y * 12,
    );
    canvas.drawCircle(
      flash,
      4.5 + math.sin(walkPhase * 9).abs() * 2,
      Paint()..color = const Color(0xFFFFD766),
    );
  }

  // Local player marker: a small arrow above the head.
  if (isLocal) {
    final marker = Path()
      ..moveTo(0, -26)
      ..lineTo(-4, -21)
      ..lineTo(4, -21)
      ..close();
    canvas.drawPath(marker, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawPath(
      marker,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = kInk,
    );
  }

  if (showName && label != null) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Color(0xFFEDE6D6),
          fontSize: 9,
          fontWeight: FontWeight.w600,
          shadows: [Shadow(color: kInk, blurRadius: 2)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, -40));
    // Health bar.
    final barW = 26.0;
    final barBg = Rect.fromLTWH(-barW / 2, -30, barW, 3.2);
    canvas.drawRect(barBg, Paint()..color = const Color(0xCC000000));
    canvas.drawRect(
      Rect.fromLTWH(-barW / 2, -30, barW * (hp.clamp(0, 100) / 100), 3.2),
      Paint()
        ..color = hp > 55
            ? const Color(0xFF6FD37A)
            : (hp > 25 ? const Color(0xFFE8C15A) : const Color(0xFFE2574C)),
    );
  }
  canvas.restore();
}

void _drawWeapon(Canvas canvas, WeaponId weapon, Offset hand, double aim, Paint ink) {
  canvas.save();
  canvas.translate(hand.dx, hand.dy);
  canvas.rotate(aim);
  final steel = Paint()..color = const Color(0xFF2B2B2B);
  switch (weapon) {
    case WeaponId.pistol:
      canvas.drawRect(const Rect.fromLTWH(-2, -1.6, 12, 3.2), steel);
      canvas.drawRect(const Rect.fromLTWH(-1, 1.4, 3, 4.5), steel);
    case WeaponId.smg:
      canvas.drawRect(const Rect.fromLTWH(-4, -2, 18, 3.4), steel);
      canvas.drawRect(const Rect.fromLTWH(0, 1.2, 4, 6), steel);
    case WeaponId.shotgun:
      canvas.drawRect(const Rect.fromLTWH(-4, -2.6, 22, 2.6), steel);
      canvas.drawRect(const Rect.fromLTWH(-4, 0.2, 22, 2.4), steel);
    case WeaponId.rocket:
      canvas.drawRect(const Rect.fromLTWH(-6, -3.4, 24, 6.6), steel);
      canvas.drawRect(
        const Rect.fromLTWH(18, -2.4, 4, 4.6),
        Paint()..color = const Color(0xFFB24A2E),
      );
    case WeaponId.sword:
      final blade = Path()
        ..moveTo(0, -1.6)
        ..lineTo(22, -0.8)
        ..lineTo(26, 0)
        ..lineTo(22, 1.0)
        ..lineTo(0, 1.8)
        ..close();
      canvas.drawPath(blade, Paint()..color = const Color(0xFFD8DEE6));
      canvas.drawPath(
        blade,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = kInk,
      );
      canvas.drawRect(const Rect.fromLTWH(-4, -3, 4, 6), steel);
  }
  canvas.restore();
}

void drawPickup(Canvas canvas, Vec2 pos, bool health, WeaponId? weapon) {
  canvas.save();
  canvas.translate(pos.x, pos.y);
  final bob = math.sin(pos.x * 0.05 + pos.y * 0.03) * 2;
  canvas.translate(0, bob);
  if (health) {
    canvas.drawCircle(Offset.zero, 11, Paint()..color = const Color(0xFFE8F1E2));
    canvas.drawCircle(
      Offset.zero,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = kInk,
    );
    final cross = Paint()
      ..color = const Color(0xFFC23B2E)
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-5, 0), const Offset(5, 0), cross);
    canvas.drawLine(const Offset(0, -5), const Offset(0, 5), cross);
  } else {
    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-12, -10, 24, 20),
      const Radius.circular(3),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xFF7A6A46));
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = kInk,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: _weaponGlyph(weapon ?? WeaponId.pistol),
        style: const TextStyle(fontSize: 11, color: Color(0xFF201D18)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
  }
  canvas.restore();
}

String _weaponGlyph(WeaponId w) {
  switch (w) {
    case WeaponId.pistol:
      return 'P';
    case WeaponId.smg:
      return 'S';
    case WeaponId.shotgun:
      return 'G';
    case WeaponId.rocket:
      return 'R';
    case WeaponId.sword:
      return 'B';
  }
}

void drawProjectile(Canvas canvas, Vec2 pos, Vec2 dir, WeaponId weapon) {
  final angle = math.atan2(dir.y, dir.x);
  canvas.save();
  canvas.translate(pos.x, pos.y);
  canvas.rotate(angle);
  switch (weapon) {
    case WeaponId.rocket:
      canvas.drawRect(
        const Rect.fromLTWH(-9, -2.6, 18, 5.2),
        Paint()..color = const Color(0xFF3A3A3A),
      );
      canvas.drawCircle(
        const Offset(-11, 0),
        3.4,
        Paint()..color = const Color(0xFFF2A03D),
      );
    case WeaponId.shotgun:
      canvas.drawRect(
        const Rect.fromLTWH(-3, -1.2, 6, 2.4),
        Paint()..color = const Color(0xFFF0D9A0),
      );
    default:
      canvas.drawRect(
        const Rect.fromLTWH(-5, -1.1, 10, 2.2),
        Paint()..color = const Color(0xFFFFE9A8),
      );
  }
  canvas.restore();
}

/// Small ink-splat particle used for hits and explosions.
class Splat {
  Vec2 pos;
  Vec2 vel;
  double life;
  double maxLife;
  double radius;
  Color color;
  Splat(this.pos, this.vel, this.life, this.radius, this.color)
      : maxLife = life;

  void step(double dt) {
    pos.x += vel.x * dt;
    pos.y += vel.y * dt;
    vel.y += 260 * dt;
    vel.x *= 0.98;
    life -= dt;
  }
}

void drawSplat(Canvas canvas, Splat s) {
  final t = (s.life / s.maxLife).clamp(0.0, 1.0);
  canvas.drawCircle(
    Offset(s.pos.x, s.pos.y),
    s.radius * (0.4 + t * 0.8),
    Paint()..color = s.color.withValues(alpha: t * 0.85),
  );
}

void drawExplosionRing(Canvas canvas, Vec2 pos, double t, double radius) {
  final a = (1 - t).clamp(0.0, 1.0);
  canvas.drawCircle(
    Offset(pos.x, pos.y),
    radius * (0.35 + t * 0.9),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 + (1 - t) * 6
      ..color = const Color(0xFFFFB347).withValues(alpha: a * 0.9),
  );
  canvas.drawCircle(
    Offset(pos.x, pos.y),
    radius * 0.45 * (0.5 + t),
    Paint()..color = const Color(0xFFFFE08A).withValues(alpha: a * 0.5),
  );
}

Color playerColor(int index) =>
    Color(kPlayerColors[index % kPlayerColors.length]);
