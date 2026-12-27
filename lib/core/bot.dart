import 'dart:math' as math;

import 'physics.dart';
import 'sim.dart';
import 'vec.dart';
import 'weapons.dart';

/// Server-side bot. Produces the same [PlayerInput] a phone would send, so
/// bots exercise exactly the code path real clients use.
class BotBrain {
  final int playerId;
  final math.Random rng;
  int targetId = -1;
  double retargetT = 0;
  double strafeDir = 1;
  double strafeT = 0;
  double jumpT = 0;
  double stuckT = 0;
  final PlayerInput out = PlayerInput();

  BotBrain(this.playerId, {math.Random? random})
      : rng = random ?? math.Random(playerId * 7919 + 13);

  PlayerInput think(ArenaSim sim, double dt) {
    final me = sim.players[playerId];
    out.clear();
    if (me == null || !me.alive) return out;

    retargetT -= dt;
    strafeT -= dt;
    jumpT -= dt;
    if (retargetT <= 0 || sim.players[targetId] == null || !sim.players[targetId]!.alive) {
      targetId = _pickTarget(sim, me);
      retargetT = 1.2 + rng.nextDouble() * 1.6;
    }
    if (strafeT <= 0) {
      strafeDir = rng.nextBool() ? 1 : -1;
      strafeT = 0.6 + rng.nextDouble() * 1.2;
    }

    final target = sim.players[targetId];
    if (target == null) {
      // Wander.
      out.moveX = strafeDir * 0.6;
      out.aimX = strafeDir;
      out.aimY = 0;
      if (me.motion.onGround && rng.nextDouble() < 0.01) out.jump = true;
      return out;
    }

    final spec = kWeapons[me.weapon]!;
    final to = target.pos - me.pos;
    final dist = to.length;
    final los = PlayerMotion.hasLineOfSight(sim.level, me.pos, target.pos);

    // Aim with a little lead and a little error.
    final flight = spec.isMelee ? 0.0 : dist / math.max(200.0, spec.projectileSpeed);
    final aimPoint = Vec2(
      target.pos.x + target.motion.vel.x * flight,
      target.pos.y + target.motion.vel.y * flight,
    );
    final aimVec = (aimPoint - me.pos).normalized;
    final err = (rng.nextDouble() - 0.5) * (los ? 0.06 : 0.02);
    final a = aimVec.angle + err;
    out.aimX = math.cos(a);
    out.aimY = math.sin(a);

    final wantRange = spec.isMelee ? 40.0 : (spec.id == WeaponId.shotgun ? 180.0 : 420.0);
    if (dist > wantRange) {
      out.moveX = to.x.sign * (los ? 0.9 : 1.0);
    } else if (dist < wantRange * 0.5) {
      out.moveX = -to.x.sign * 0.8;
    } else {
      out.moveX = strafeDir * 0.8;
    }

    // Vertical handling: jet up if the target is above or a gap is ahead.
    final dy = target.pos.y - me.pos.y;
    if (dy < -70 && los) {
      out.jet = true;
    } else if (me.motion.vel.y > 40 && dy < 0) {
      out.jet = true;
    } else if (me.motion.onGround && !los && dist < 400 && rng.nextDouble() < 0.02) {
      out.jump = true;
    }

    // Unstick: if we want to move but are not moving, hop and burn fuel.
    if (out.moveX.abs() > 0.3 && me.motion.vel.x.abs() < 20 && me.motion.onGround) {
      stuckT += dt;
      if (stuckT > 0.35) {
        out.jump = true;
        out.jet = true;
        stuckT = 0;
        strafeDir = -strafeDir;
      }
    } else {
      stuckT = 0;
    }

    // Shoot when roughly on target.
    final aimError = (out.aimX * to.normalized.x + out.aimY * to.normalized.y);
    final inRange = dist < (spec.isMelee ? spec.meleeRange : 620);
    if (los && inRange && aimError > 0.965) {
      out.fire = true;
    } else if (los && inRange && spec.automatic && aimError > 0.93) {
      out.fire = true;
    }
    if (jumpT <= 0 && me.motion.onGround && rng.nextDouble() < 0.004) {
      out.jump = true;
      jumpT = 1.0;
    }
    return out;
  }

  int _pickTarget(ArenaSim sim, SimPlayer me) {
    SimPlayer? best;
    var bestScore = double.infinity;
    for (final p in sim.players.values) {
      if (p.id == me.id || !p.alive) continue;
      var d = p.pos.distanceTo(me.pos);
      if (!PlayerMotion.hasLineOfSight(sim.level, me.pos, p.pos)) d += 400;
      if (d < bestScore) {
        bestScore = d;
        best = p;
      }
    }
    return best?.id ?? -1;
  }
}
