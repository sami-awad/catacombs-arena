import 'dart:math' as math;

import 'level.dart';
import 'physics.dart';
import 'vec.dart';
import 'weapons.dart';

enum GameEventType { shot, hit, explosion, death, pickup, respawn, impact, meleeHit }

class GameEvent {
  final int id;
  final int tick;
  final GameEventType type;
  final Vec2 pos;
  final int a;
  final int b;
  GameEvent(this.id, this.tick, this.type, this.pos, this.a, this.b);
}

class Projectile {
  final int id;
  final int ownerId;
  final WeaponId weapon;
  final Vec2 pos;
  final Vec2 vel;
  double life;
  Projectile(this.id, this.ownerId, this.weapon, this.pos, this.vel, this.life);

  bool get isRocket => weapon == WeaponId.rocket;
}

class Pickup {
  final int index;
  final Vec2 pos;
  final WeaponId? weapon; // null => health pack
  bool active = true;
  double respawnT = 0;
  Pickup(this.index, this.pos, this.weapon);

  bool get isHealth => weapon == null;
}

class SimPlayer {
  final int id;
  String name;
  final int colorIndex;
  final bool isBot;
  final PlayerMotion motion;
  int hp = 100;
  bool alive = true;
  double respawnT = 0;
  WeaponId weapon = WeaponId.pistol;
  int mag = 0;
  int reserve = 0;
  double fireCd = 0;
  double reloadT = 0;
  bool firing = false;
  bool reloading = false;
  double invuln = 0;
  double meleeAnim = 0;
  int score = 0;
  int kills = 0;
  int deaths = 0;
  final PlayerInput input = PlayerInput();
  PlayerInput lastInput = PlayerInput();

  SimPlayer({
    required this.id,
    required this.name,
    required this.colorIndex,
    required Vec2 spawn,
    this.isBot = false,
  }) : motion = PlayerMotion(position: spawn);

  Vec2 get pos => motion.pos;
  double get aim => motion.aim;
  bool get jetting => motion.jetting;
  double get fuel => motion.fuel;
}

class ArenaSim {
  final Level level;
  final Map<int, SimPlayer> players = {};
  final List<Projectile> projectiles = [];
  final List<Pickup> pickups = [];
  final List<GameEvent> events = [];

  Set<WeaponId> enabled;
  int scoreLimit;
  double timeLimit;
  double timeLeft;
  int tick = 0;
  bool ended = false;
  int winnerId = -1;
  int nextProjectileId = 1;
  int nextEventId = 1;
  final math.Random rng;

  ArenaSim({
    required this.level,
    required Set<WeaponId> enabledWeapons,
    this.scoreLimit = 25,
    this.timeLimit = 300,
    int seed = 12345,
    math.Random? random,
  })  : enabled = Set<WeaponId>.from(enabledWeapons),
        timeLeft = timeLimit,
        rng = random ?? math.Random(seed) {
    _buildPickups();
  }

  void rebuildPickups() {
    _buildPickups();
  }

  void resetMatch() {
    ended = false;
    winnerId = -1;
    tick = 0;
    timeLeft = timeLimit;
    projectiles.clear();
    events.clear();
    for (final p in players.values) {
      p.score = 0;
      p.kills = 0;
      p.deaths = 0;
      p.alive = true;
      p.hp = 100;
      p.invuln = 1.0;
      p.respawnT = 0;
      p.meleeAnim = 0;
      p.motion.pos.setFrom(_spawnPoint());
      p.motion.vel.set(0, 0);
      p.motion.fuel = kFuelMax;
      p.motion.onGround = false;
      _giveWeapon(p, defaultWeapon);
    }
    _buildPickups();
  }

  void _buildPickups() {
    pickups.clear();
    var i = 0;
    for (final spot in level.weaponSpots) {
      if (!enabled.contains(spot.weapon)) continue;
      pickups.add(Pickup(i++, spot.pos, spot.weapon));
    }
    for (final spot in level.healthSpots) {
      pickups.add(Pickup(i++, spot, null));
    }
  }

  WeaponId get defaultWeapon {
    for (final w in kWeaponOrder) {
      if (enabled.contains(w)) return w;
    }
    return WeaponId.pistol;
  }

  SimPlayer addPlayer({
    required int id,
    required String name,
    int? colorIndex,
    bool isBot = false,
  }) {
    final used = players.values.map((p) => p.colorIndex).toSet();
    var c = colorIndex ?? 0;
    if (colorIndex == null) {
      while (used.contains(c)) {
        c++;
      }
    }
    final p = SimPlayer(
      id: id,
      name: name,
      colorIndex: c % kPlayerColors.length,
      spawn: _spawnPoint(),
      isBot: isBot,
    );
    _giveWeapon(p, defaultWeapon);
    players[id] = p;
    return p;
  }

  void removePlayer(int id) {
    players.remove(id);
    projectiles.removeWhere((pr) => pr.ownerId == id);
  }

  Vec2 _spawnPoint() {
    if (level.spawns.isEmpty) return Vec2(level.width / 2, level.height / 2);
    var best = level.spawns[rng.nextInt(level.spawns.length)];
    var bestScore = -1.0;
    for (final s in level.spawns) {
      var nearest = double.infinity;
      for (final p in players.values) {
        if (!p.alive) continue;
        final d = p.pos.distanceTo(s);
        if (d < nearest) nearest = d;
      }
      if (nearest.isInfinite) nearest = 1000;
      if (nearest > bestScore) {
        bestScore = nearest;
        best = s;
      }
    }
    return best;
  }

  void setInput(int id, PlayerInput input) {
    final p = players[id];
    if (p == null) return;
    p.input.moveX = input.moveX;
    p.input.moveY = input.moveY;
    p.input.aimX = input.aimX;
    p.input.aimY = input.aimY;
    p.input.fire = input.fire;
    p.input.jet = input.jet;
    p.input.jump = input.jump;
  }

  void _giveWeapon(SimPlayer p, WeaponId w) {
    final spec = kWeapons[w]!;
    p.weapon = w;
    p.mag = spec.isMelee ? 1 : spec.magSize;
    p.reserve = spec.startReserve;
    p.reloadT = 0;
    p.reloading = false;
    p.fireCd = 0;
  }

  void _emit(GameEventType type, Vec2 pos, int a, int b) {
    events.add(GameEvent(nextEventId++, tick, type, pos.clone(), a, b));
    if (events.length > 400) events.removeRange(0, events.length - 400);
  }

  void step(double dt) {
    if (ended) {
      for (final p in players.values) {
        p.input.clear();
        p.motion.step(level, p.input, dt);
      }
      return;
    }
    tick++;
    timeLeft -= dt;
    for (final p in players.values) {
      _stepPlayer(p, dt);
    }
    _stepProjectiles(dt);
    _stepPickups(dt);
    _checkRoundEnd();
  }

  void _stepPlayer(SimPlayer p, double dt) {
    if (p.invuln > 0) p.invuln -= dt;
    if (p.meleeAnim > 0) p.meleeAnim -= dt;
    if (p.fireCd > 0) p.fireCd -= dt;

    if (!p.alive) {
      p.respawnT -= dt;
      if (p.respawnT <= 0) _respawn(p);
      return;
    }

    p.motion.step(level, p.input, dt);
    p.lastInput = PlayerInput.copy(p.input);

    if (p.reloading) {
      p.reloadT -= dt;
      if (p.reloadT <= 0) {
        p.reloading = false;
        final spec = kWeapons[p.weapon]!;
        if (spec.infiniteReserve) {
          p.mag = spec.magSize;
        } else {
          final need = spec.magSize - p.mag;
          final take = math.min(need, p.reserve);
          p.mag += take;
          p.reserve -= take;
        }
      }
      return;
    }

    if (p.input.fire) {
      _tryFire(p);
    } else {
      p.firing = false;
    }
    if (p.mag <= 0 && !p.reloading && p.weapon != WeaponId.sword) {
      final spec = kWeapons[p.weapon]!;
      if (spec.infiniteReserve || p.reserve > 0) {
        _startReload(p);
      }
    }
  }

  void _startReload(SimPlayer p) {
    final spec = kWeapons[p.weapon]!;
    if (spec.reloadTime <= 0) return;
    p.reloading = true;
    p.reloadT = spec.reloadTime;
  }

  void _tryFire(SimPlayer p) {
    final spec = kWeapons[p.weapon]!;
    if (p.fireCd > 0) return;
    if (!spec.automatic && p.firing) return;
    p.firing = true;
    if (spec.isMelee) {
      _melee(p, spec);
      p.fireCd = spec.fireInterval;
      return;
    }
    if (p.mag <= 0) return;
    p.mag--;
    p.fireCd = spec.fireInterval;
    final muzzle = Vec2(
      p.pos.x + math.cos(p.aim) * 22,
      p.pos.y + math.sin(p.aim) * 22 - 2,
    );
    for (var i = 0; i < spec.pellets; i++) {
      final spread = spec.spreadRad == 0
          ? 0.0
          : (rng.nextDouble() * 2 - 1) * spec.spreadRad;
      final a = p.aim + spread;
      final speed = spec.projectileSpeed * (0.94 + rng.nextDouble() * 0.12);
      projectiles.add(Projectile(
        nextProjectileId++,
        p.id,
        p.weapon,
        muzzle.clone(),
        Vec2.fromAngle(a, speed),
        spec.projectileLife,
      ));
    }
    _emit(GameEventType.shot, muzzle, p.id, p.weapon.index);
  }

  void _melee(SimPlayer p, WeaponSpec spec) {
    p.meleeAnim = 0.22;
    final dir = Vec2.fromAngle(p.aim);
    final hitPoint = Vec2(
      p.pos.x + dir.x * spec.meleeRange * 0.6,
      p.pos.y + dir.y * spec.meleeRange * 0.6,
    );
    _emit(GameEventType.shot, hitPoint, p.id, WeaponId.sword.index);
    for (final other in players.values) {
      if (other.id == p.id || !other.alive) continue;
      final to = other.pos - p.pos;
      final dist = to.length;
      if (dist > spec.meleeRange + kPlayerHalfW) continue;
      final dot = (to.x * dir.x + to.y * dir.y) / (dist == 0 ? 1 : dist);
      if (dot < 0.35) continue;
      _damage(other, spec.damage, p.id);
      _emit(GameEventType.hit, other.pos, other.id, p.id);
      _emit(GameEventType.meleeHit, other.pos, other.id, p.id);
    }
  }

  void _stepProjectiles(double dt) {
    final dead = <Projectile>[];
    for (final pr in projectiles) {
      final spec = kWeapons[pr.weapon]!;
      pr.life -= dt;
      if (pr.life <= 0) {
        dead.add(pr);
        if (pr.isRocket) _explode(pr, pr.pos);
        continue;
      }
      final travel = pr.vel.length * dt;
      final steps = math.max(1, (travel / 10).ceil());
      final sdt = dt / steps;
      var removed = false;
      for (var s = 0; s < steps && !removed; s++) {
        pr.pos.x += pr.vel.x * sdt;
        pr.pos.y += pr.vel.y * sdt;
        if (level.isSolidAt(pr.pos.x, pr.pos.y)) {
          if (pr.isRocket) {
            _explode(pr, pr.pos);
          } else {
            _emit(GameEventType.impact, pr.pos, pr.ownerId, 0);
          }
          dead.add(pr);
          removed = true;
          break;
        }
        for (final p in players.values) {
          if (!p.alive) continue;
          if (p.id == pr.ownerId) continue;
          if ((p.pos.x - pr.pos.x).abs() < kPlayerHalfW + 3 &&
              (p.pos.y - pr.pos.y).abs() < kPlayerHalfH + 3) {
            if (pr.isRocket) {
              _explode(pr, pr.pos);
            } else {
              _damage(p, spec.damage, pr.ownerId);
              _emit(GameEventType.hit, pr.pos, p.id, pr.ownerId);
            }
            dead.add(pr);
            removed = true;
            break;
          }
        }
      }
    }
    if (dead.isNotEmpty) {
      projectiles.removeWhere(dead.contains);
    }
  }

  void _explode(Projectile pr, Vec2 at) {
    final spec = kWeapons[pr.weapon]!;
    _emit(GameEventType.explosion, at, pr.ownerId, 0);
    for (final p in players.values) {
      if (!p.alive) continue;
      final d = p.pos.distanceTo(at);
      if (d > spec.splashRadius) continue;
      final falloff = 1 - (d / spec.splashRadius);
      final dmg = (spec.splashDamage * falloff).round();
      if (dmg <= 0) continue;
      _damage(p, dmg, pr.ownerId);
      final push = (p.pos - at).normalized;
      p.motion.vel.x += push.x * 320 * falloff;
      p.motion.vel.y += push.y * 320 * falloff - 60 * falloff;
      _emit(GameEventType.hit, p.pos, p.id, pr.ownerId);
    }
  }

  void _damage(SimPlayer target, int amount, int attackerId) {
    if (!target.alive || target.invuln > 0) return;
    target.hp -= amount;
    if (target.hp <= 0) {
      target.hp = 0;
      _kill(target, attackerId);
    }
  }

  void _kill(SimPlayer victim, int attackerId) {
    victim.alive = false;
    victim.deaths++;
    victim.respawnT = 2.5;
    victim.firing = false;
    victim.reloading = false;
    victim.reloadT = 0;
    _emit(GameEventType.death, victim.pos, victim.id, attackerId);
    final killer = players[attackerId];
    if (killer != null && killer.id != victim.id) {
      killer.kills++;
      killer.score++;
    } else if (killer != null) {
      victim.score = math.max(0, victim.score - 1);
    }
  }

  void _respawn(SimPlayer p) {
    p.alive = true;
    p.hp = 100;
    p.invuln = 1.2;
    p.motion.pos.setFrom(_spawnPoint());
    p.motion.vel.set(0, 0);
    p.motion.fuel = kFuelMax;
    p.motion.onGround = false;
    _giveWeapon(p, defaultWeapon);
    _emit(GameEventType.respawn, p.pos, p.id, 0);
  }

  void _stepPickups(double dt) {
    for (final pick in pickups) {
      if (!pick.active) {
        pick.respawnT -= dt;
        if (pick.respawnT <= 0) pick.active = true;
        continue;
      }
      for (final p in players.values) {
        if (!p.alive) continue;
        if (p.pos.distanceTo(pick.pos) > 26) continue;
        if (pick.isHealth) {
          if (p.hp >= 100) continue;
          p.hp = math.min(100, p.hp + 45);
          _emit(GameEventType.pickup, pick.pos, p.id, 0);
        } else {
          final w = pick.weapon!;
          if (!enabled.contains(w)) continue;
          if (p.weapon == w) {
            final spec = kWeapons[w]!;
            if (!spec.infiniteReserve) p.reserve += spec.magSize;
          } else {
            _giveWeapon(p, w);
          }
          _emit(GameEventType.pickup, pick.pos, p.id, w.index);
        }
        pick.active = false;
        pick.respawnT = pick.isHealth ? 20 : 14;
        break;
      }
    }
  }

  void _checkRoundEnd() {
    if (scoreLimit > 0) {
      for (final p in players.values) {
        if (p.score >= scoreLimit) {
          ended = true;
          winnerId = p.id;
          return;
        }
      }
    }
    if (timeLeft <= 0) {
      timeLeft = 0;
      ended = true;
      var best = -1;
      var bestScore = -1;
      var tie = false;
      for (final p in players.values) {
        if (p.score > bestScore) {
          bestScore = p.score;
          best = p.id;
          tie = false;
        } else if (p.score == bestScore) {
          tie = true;
        }
      }
      winnerId = tie ? -1 : best;
    }
  }

  List<SimPlayer> get sortedPlayers {
    final list = players.values.toList();
    list.sort((a, b) {
      final s = b.score.compareTo(a.score);
      if (s != 0) return s;
      return a.id.compareTo(b.id);
    });
    return list;
  }
}

const List<int> kPlayerColors = [
  0xFFE2574C,
  0xFF4C9FE2,
  0xFF57C785,
  0xFFE2B84C,
  0xFFB75CE2,
  0xFF4CE2D9,
  0xFFE27AB4,
  0xFF9EE24C,
  0xFFE2904C,
  0xFF6C7CE2,
  0xFFE24C6C,
  0xFF4CE27A,
];
