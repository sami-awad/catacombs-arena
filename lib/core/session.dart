import 'dart:math' as math;

import 'client.dart';
import 'level.dart';
import 'physics.dart';
import 'protocol.dart';
import 'server.dart';
import 'sim.dart';
import 'vec.dart';
import 'weapons.dart';

class ViewPlayer {
  final int id;
  final String name;
  final int colorIndex;
  final bool isLocal;
  final bool isBot;
  Vec2 pos;
  double aim;
  int hp;
  double fuel;
  bool alive;
  bool jetting;
  bool firing;
  bool reloading;
  bool onGround;
  WeaponId weapon;
  int ammo;
  int score;

  ViewPlayer({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.isLocal,
    required this.isBot,
    required this.pos,
    required this.aim,
    required this.hp,
    required this.fuel,
    required this.alive,
    required this.jetting,
    required this.firing,
    required this.reloading,
    required this.onGround,
    required this.weapon,
    required this.ammo,
    required this.score,
  });
}

class ViewProjectile {
  final int id;
  final Vec2 pos;
  final Vec2 dir;
  final WeaponId weapon;
  ViewProjectile(this.id, this.pos, this.dir, this.weapon);
}

class ViewPickup {
  final Vec2 pos;
  final bool active;
  final bool health;
  final WeaponId? weapon;
  ViewPickup(this.pos, this.active, this.health, this.weapon);
}

class MatchFrame {
  final List<ViewPlayer> players = [];
  final List<ViewProjectile> projectiles = [];
  final List<ViewPickup> pickups = [];
  final List<EventSnap> events = [];
  double timeLeft = 0;
  bool ended = false;
  int winnerId = -1;
  int myId = 0;

  ViewPlayer? get localPlayer {
    for (final p in players) {
      if (p.isLocal) return p;
    }
    return null;
  }
}

abstract class MatchSession {
  Level get level;
  int get myId;
  bool get isHost;
  int get rttMs;
  MatchFrame get frame;
  void setInput(PlayerInput input);
  void update(double dt);
  List<RosterEntry> get roster;
  void dispose();
}

/// Host: owns the authoritative server and the local player.
class HostSession implements MatchSession {
  @override
  final Level level;
  final GameServer server;
  final MatchFrame _frame = MatchFrame();
  int _lastEventId = 0;

  HostSession({required this.level, required this.server});

  @override
  int get myId => kHostPlayerId;

  @override
  bool get isHost => true;

  @override
  int get rttMs => 0;

  @override
  MatchFrame get frame => _frame;

  @override
  List<RosterEntry> get roster => server.roster;

  @override
  void setInput(PlayerInput input) => server.setLocalInput(input);

  @override
  void update(double dt) {
    final sim = server.sim;
    _frame.myId = myId;
    _frame.timeLeft = sim.timeLeft;
    _frame.ended = sim.ended;
    _frame.winnerId = sim.winnerId;
    _frame.players.clear();
    for (final p in sim.players.values) {
      _frame.players.add(ViewPlayer(
        id: p.id,
        name: p.name,
        colorIndex: p.colorIndex,
        isLocal: p.id == myId,
        isBot: p.isBot,
        pos: p.pos.clone(),
        aim: p.aim,
        hp: p.hp,
        fuel: p.fuel,
        alive: p.alive,
        jetting: p.jetting,
        firing: p.firing,
        reloading: p.reloading,
        onGround: p.motion.onGround,
        weapon: p.weapon,
        ammo: p.mag,
        score: p.score,
      ));
    }
    _frame.projectiles.clear();
    for (final pr in sim.projectiles) {
      final n = pr.vel.length;
      _frame.projectiles.add(ViewProjectile(
        pr.id,
        pr.pos.clone(),
        n == 0 ? Vec2(1, 0) : Vec2(pr.vel.x / n, pr.vel.y / n),
        pr.weapon,
      ));
    }
    _frame.pickups.clear();
    for (final pick in sim.pickups) {
      _frame.pickups.add(ViewPickup(
        pick.pos,
        pick.active,
        pick.isHealth,
        pick.weapon,
      ));
    }
    _frame.events.clear();
    for (final e in sim.events) {
      if (e.id <= _lastEventId) continue;
      _frame.events.add(EventSnap()
        ..id = e.id
        ..type = e.type
        ..x = e.pos.x
        ..y = e.pos.y
        ..a = e.a
        ..b = e.b);
    }
    if (sim.events.isNotEmpty) _lastEventId = sim.events.last.id;
  }

  @override
  void dispose() {
    server.dispose();
  }
}

/// Client: interpolates remote players, predicts the local one.
class ClientSession implements MatchSession {
  @override
  final Level level;
  final GameClient client;
  final MatchFrame _frame = MatchFrame();
  PlayerMotion? _predicted;
  int _predictedFuel = 100;
  double _predictedAim = 0;
  final PlayerInput _input = PlayerInput();
  final double _interpDelayMs = 110;
  int _lastEventId = 0;

  ClientSession({required this.level, required this.client});

  @override
  int get myId => client.welcome?.myId ?? -1;

  @override
  bool get isHost => false;

  @override
  int get rttMs => client.rttMs;

  @override
  MatchFrame get frame => _frame;

  @override
  List<RosterEntry> get roster => client.roster;

  @override
  void setInput(PlayerInput input) {
    _input.moveX = input.moveX;
    _input.moveY = input.moveY;
    _input.aimX = input.aimX;
    _input.aimY = input.aimY;
    _input.fire = input.fire;
    _input.jet = input.jet;
    _input.jump = input.jump;
    client.setInput(input);
  }

  @override
  void update(double dt) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final snaps = client.snapshots;
    _frame.myId = myId;
    _frame.ended = client.ended;
    _frame.winnerId = client.winnerId;
    if (snaps.isEmpty) return;

    _frame.events.clear();
    final latest = snaps.last;
    for (final e in latest.events) {
      if (e.id <= _lastEventId) continue;
      _frame.events.add(e);
      _lastEventId = math.max(_lastEventId, e.id);
    }
    _frame.timeLeft = latest.timeLeft;

    final renderTime = now - _interpDelayMs;
    var s0 = snaps.last;
    var s1 = snaps.last;
    var alpha = 1.0;
    for (var i = snaps.length - 1; i >= 0; i--) {
      final t = client.snapshotRecvMs[i];
      if (t <= renderTime) {
        s0 = snaps[i];
        if (i + 1 < snaps.length) {
          s1 = snaps[i + 1];
          final span = client.snapshotRecvMs[i + 1] - t;
          alpha = span <= 0 ? 1 : ((renderTime - t) / span).clamp(0.0, 1.0);
        } else {
          s1 = snaps[i];
          alpha = 1;
        }
        break;
      }
      s0 = snaps[i];
      s1 = snaps[i];
      alpha = 1;
    }

    final names = <int, RosterEntry>{for (final r in client.roster) r.id: r};
    final map0 = <int, PlayerSnap>{for (final p in s0.players) p.id: p};
    final map1 = <int, PlayerSnap>{for (final p in s1.players) p.id: p};

    _frame.players.clear();
    for (final entry in map1.entries) {
      final p1 = entry.value;
      final p0 = map0[entry.key] ?? p1;
      final isLocal = entry.key == myId;
      var x = p0.x + (p1.x - p0.x) * alpha;
      var y = p0.y + (p1.y - p0.y) * alpha;
      var aim = Vec2.lerpAngle(p0.aim, p1.aim, alpha);
      if (isLocal) {
        _reconcile(p1, dt);
        x = _predicted!.pos.x;
        y = _predicted!.pos.y;
        aim = _predictedAim;
      }
      final entryName = names[entry.key];
      _frame.players.add(ViewPlayer(
        id: entry.key,
        name: entryName?.name ?? 'P${entry.key}',
        colorIndex: entryName?.colorIndex ?? entry.key % kPlayerColors.length,
        isLocal: isLocal,
        isBot: entryName?.isBot ?? false,
        pos: Vec2(x, y),
        aim: aim,
        hp: p1.hp,
        fuel: isLocal ? _predictedFuel.toDouble() : p1.fuel.toDouble(),
        alive: p1.alive,
        jetting: p1.jetting,
        firing: p1.firing,
        reloading: p1.reloading,
        onGround: p1.onGround,
        weapon: p1.weapon,
        ammo: p1.ammo,
        score: p1.score,
      ));
    }

    _frame.projectiles.clear();
    for (final pr in latest.projectiles) {
      _frame.projectiles.add(ViewProjectile(
        pr.id,
        Vec2(pr.x, pr.y),
        Vec2(pr.dirX, pr.dirY),
        pr.weapon,
      ));
    }

    _frame.pickups.clear();
    var idx = 0;
    final mask = latest.pickupMask;
    for (final spot in level.weaponSpots) {
      final active = idx < 16 ? (mask & (1 << idx)) != 0 : true;
      _frame.pickups.add(ViewPickup(spot.pos, active, false, spot.weapon));
      idx++;
    }
    for (final spot in level.healthSpots) {
      final active = idx < 16 ? (mask & (1 << idx)) != 0 : true;
      _frame.pickups.add(ViewPickup(spot, active, true, null));
      idx++;
    }
  }

  void _reconcile(PlayerSnap snap, double dt) {
    final predicted = _predicted;
    if (predicted == null) {
      _predicted = PlayerMotion(position: Vec2(snap.x, snap.y))
        ..aim = snap.aim
        ..fuel = snap.fuel.toDouble();
    } else {
      final err = predicted.pos.distanceTo(Vec2(snap.x, snap.y));
      if (err > 90) {
        predicted.pos.set(snap.x, snap.y);
        predicted.vel.set(0, 0);
      } else if (err > 1.5) {
        predicted.pos.x += (snap.x - predicted.pos.x) * 0.25;
        predicted.pos.y += (snap.y - predicted.pos.y) * 0.25;
      }
      predicted.fuel = predicted.fuel * 0.85 + snap.fuel * 0.15;
    }
    if (_input.aimX.abs() < 0.05 && _input.aimY.abs() < 0.05) {
      _predictedAim = _predicted!.aim;
    } else {
      _predictedAim = math.atan2(_input.aimY, _input.aimX);
    }
    _predicted!.step(level, _input, dt);
    _predictedFuel = _predicted!.fuel.round();
  }

  @override
  void dispose() {
    client.dispose();
  }
}
