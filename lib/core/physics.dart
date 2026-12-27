import 'dart:math' as math;

import 'level.dart';
import 'vec.dart';

/// Input a player produces for one tick. Shared by the host simulation,
/// the client's local prediction and the bots.
class PlayerInput {
  double moveX = 0;
  double moveY = 0;
  double aimX = 1;
  double aimY = 0;
  bool fire = false;
  bool jet = false;
  bool jump = false;

  PlayerInput();

  PlayerInput.copy(PlayerInput o)
      : moveX = o.moveX,
        moveY = o.moveY,
        aimX = o.aimX,
        aimY = o.aimY,
        fire = o.fire,
        jet = o.jet,
        jump = o.jump;

  void clear() {
    moveX = 0;
    moveY = 0;
    fire = false;
    jet = false;
    jump = false;
  }
}

// Movement tuning. Tuned for a Mini Militia-ish feel: fast run, floaty
// jetpack bursts with limited fuel, gravity that pulls you down fast.
const double kGravity = 1500;
const double kRunSpeed = 300;
const double kGroundAccel = 2600;
const double kAirAccel = 1500;
const double kGroundFriction = 2600;
const double kJumpVel = 540;
const double kMaxFall = 900;
const double kJetAccel = 2100;
const double kMaxRise = 330;
const double kFuelMax = 100;
const double kFuelDrain = 40;
const double kFuelRegenGround = 40;
const double kFuelRegenAir = 8;
const double kPlayerHalfW = 10;
const double kPlayerHalfH = 20;

/// Position, velocity and fuel for one character. The host simulation owns
/// one of these per player; a client owns one for local prediction.
class PlayerMotion {
  final Vec2 pos;
  final Vec2 vel;
  double fuel;
  double aim;
  bool onGround = false;
  bool jetting = false;
  double halfW;
  double halfH;
  bool _prevJump = false;

  PlayerMotion({
    required Vec2 position,
    this.fuel = kFuelMax,
    this.aim = 0,
    this.halfW = kPlayerHalfW,
    this.halfH = kPlayerHalfH,
  })  : pos = position.clone(),
        vel = Vec2.zero();

  void step(Level level, PlayerInput input, double dt) {
    // Aim follows the stick direction when there is one.
    final ax = input.aimX;
    final ay = input.aimY;
    if (ax * ax + ay * ay > 0.04) {
      aim = math.atan2(ay, ax);
    }

    // Horizontal.
    final wantVx = clampd(input.moveX, -1, 1) * kRunSpeed;
    final accel = onGround ? kGroundAccel : kAirAccel;
    if (input.moveX.abs() > 0.06) {
      vel.x += clampd(wantVx - vel.x, -accel * dt, accel * dt);
    } else if (onGround) {
      final f = kGroundFriction * dt;
      if (vel.x.abs() <= f) {
        vel.x = 0;
      } else {
        vel.x -= vel.x.sign * f;
      }
    }

    // Jump (edge triggered so holding the button does not pogo).
    if (input.jump && !_prevJump && onGround) {
      vel.y = -kJumpVel;
      onGround = false;
    }
    _prevJump = input.jump;

    // Jetpack.
    jetting = false;
    if (input.jet && fuel > 0.01) {
      jetting = true;
      vel.y -= kJetAccel * dt;
      if (vel.y < -kMaxRise) vel.y = -kMaxRise;
      fuel = math.max(0, fuel - kFuelDrain * dt);
    } else {
      fuel = math.min(
        kFuelMax,
        fuel + (onGround ? kFuelRegenGround : kFuelRegenAir) * dt,
      );
    }

    // Gravity.
    vel.y += kGravity * dt;
    if (vel.y > kMaxFall) vel.y = kMaxFall;

    _integrate(level, dt);
  }

  void _integrate(Level level, double dt) {
    final steps = math.max(
      1,
      (math.max(vel.x.abs(), vel.y.abs()) * dt / (level.tileSize * 0.6)).ceil(),
    );
    final sdt = dt / steps;
    for (var i = 0; i < steps; i++) {
      _moveAxis(level, vel.x * sdt, true);
      _moveAxis(level, vel.y * sdt, false);
    }
  }

  void _moveAxis(Level level, double delta, bool horizontal) {
    if (delta == 0) return;
    final ts = level.tileSize;
    if (horizontal) {
      pos.x += delta;
    } else {
      pos.y += delta;
    }
    final l = pos.x - halfW;
    final r = pos.x + halfW;
    final tp = pos.y - halfH;
    final bt = pos.y + halfH;
    final cx0 = (l / ts).floor();
    final cx1 = ((r - 0.001) / ts).floor();
    final cy0 = (tp / ts).floor();
    final cy1 = ((bt - 0.001) / ts).floor();
    for (var cy = cy0; cy <= cy1; cy++) {
      for (var cx = cx0; cx <= cx1; cx++) {
        if (!level.isSolidTile(cx, cy)) continue;
        if (horizontal) {
          if (delta > 0) {
            pos.x = cx * ts - halfW - 0.01;
          } else {
            pos.x = (cx + 1) * ts + halfW + 0.01;
          }
          vel.x = 0;
        } else {
          if (delta > 0) {
            pos.y = cy * ts - halfH - 0.01;
            onGround = true;
          } else {
            pos.y = (cy + 1) * ts + halfH + 0.01;
          }
          vel.y = 0;
        }
        return;
      }
    }
    if (!horizontal && delta > 0) onGround = false;
  }

  /// True when the body is standing on something (used to refresh onGround
  /// between steps without moving).
  void probeGround(Level level) {
    final ts = level.tileSize;
    final footY = pos.y + halfH + 1.5;
    final cx0 = ((pos.x - halfW) / ts).floor();
    final cx1 = ((pos.x + halfW - 0.001) / ts).floor();
    final cy = (footY / ts).floor();
    for (var cx = cx0; cx <= cx1; cx++) {
      if (level.isSolidTile(cx, cy)) {
        onGround = true;
        return;
      }
    }
    onGround = false;
  }

  /// Line of sight over the tile grid (used by bots and hit feedback).
  static bool hasLineOfSight(Level level, Vec2 a, Vec2 b) {
    final ts = level.tileSize;
    var dx = b.x - a.x;
    var dy = b.y - a.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1) return true;
    dx /= dist;
    dy /= dist;
    var x = a.x;
    var y = a.y;
    final stepLen = ts * 0.35;
    var travelled = 0.0;
    while (travelled < dist) {
      x += dx * stepLen;
      y += dy * stepLen;
      travelled += stepLen;
      if (level.isSolidAt(x, y)) return false;
    }
    return true;
  }
}
