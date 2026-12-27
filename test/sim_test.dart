import 'dart:math' as math;

import 'package:catacombs_arena/core/level.dart';
import 'package:catacombs_arena/core/physics.dart';
import 'package:catacombs_arena/core/protocol.dart';
import 'package:catacombs_arena/core/sim.dart';
import 'package:catacombs_arena/core/weapons.dart';
import 'package:flutter_test/flutter_test.dart';

const double kDt = 1 / 30;

ArenaSim makeSim({Set<WeaponId>? weapons, int scoreLimit = 25}) {
  final level = Level.catacombs();
  return ArenaSim(
    level: level,
    enabledWeapons: weapons ?? kWeaponOrder.toSet(),
    scoreLimit: scoreLimit,
    seed: 7,
  );
}

void run(ArenaSim sim, int ticks) {
  for (var i = 0; i < ticks; i++) {
    sim.step(kDt);
  }
}


/// Place a player on the centre of a tile that must be open.
void place(ArenaSim sim, int id, int cx, int cy) {
  final ts = sim.level.tileSize;
  final p = sim.players[id]!;
  assert(!sim.level.isSolidTile(cx, cy), 'tile $cx,$cy is rock');
  p.motion.pos.set(cx * ts + ts / 2, cy * ts + ts / 2);
  p.motion.vel.set(0, 0);
}

void main() {
  group('level data', () {
    test('spawns and pickups sit in open space', () {
      final level = Level.catacombs();
      expect(level.spawns.length, greaterThanOrEqualTo(12));
      for (final s in level.spawns) {
        expect(level.isSolidAt(s.x, s.y), isFalse, reason: 'spawn $s is inside rock');
        expect(level.isSolidAt(s.x, s.y + 40), isFalse, reason: 'spawn $s has no room');
      }
      for (final w in level.weaponSpots) {
        expect(level.isSolidAt(w.pos.x, w.pos.y), isFalse, reason: 'weapon spot ${w.pos} in rock');
      }
      for (final h in level.healthSpots) {
        expect(level.isSolidAt(h.x, h.y), isFalse, reason: 'health spot $h in rock');
      }
    });

    test('open space is one connected cave system', () {
      final level = Level.catacombs();
      final seen = List<bool>.filled(level.cols * level.rows, false);
      final start = level.spawns.first;
      final stack = <int>[
        (start.y / level.tileSize).floor() * level.cols +
            (start.x / level.tileSize).floor()
      ];
      var open = 0;
      for (var i = 0; i < level.tiles.length; i++) {
        if (level.tiles[i] == kEmpty) open++;
      }
      var reached = 0;
      while (stack.isNotEmpty) {
        final i = stack.removeLast();
        if (i < 0 || i >= seen.length || seen[i]) continue;
        final cx = i % level.cols;
        final cy = i ~/ level.cols;
        if (level.isSolidTile(cx, cy)) continue;
        seen[i] = true;
        reached++;
        stack.add(i + 1);
        stack.add(i - 1);
        stack.add(i + level.cols);
        stack.add(i - level.cols);
      }
      // Every open tile must be reachable from a spawn, otherwise a part of the
      // map is sealed off by accident.
      expect(reached, open, reason: 'sealed-off cave tiles: ${open - reached}');
    });
  });

  group('movement and jetpack', () {
    test('player falls, lands and stays out of the rock', () {
      final sim = makeSim();
      final p = sim.addPlayer(id: 0, name: 'a');
      run(sim, 120);
      expect(p.motion.onGround, isTrue);
      expect(sim.level.isSolidAt(p.pos.x, p.pos.y), isFalse);
    });

    test('run speed is capped near kRunSpeed', () {
      final sim = makeSim();
      final p = sim.addPlayer(id: 0, name: 'a');
      place(sim, 0, 30, 21);
      run(sim, 40);
      final input = PlayerInput()..moveX = 1;
      var fastest = 0.0;
      for (var i = 0; i < 30; i++) {
        sim.setInput(0, input);
        sim.step(kDt);
        if (p.motion.vel.x.abs() > fastest) fastest = p.motion.vel.x.abs();
      }
      expect(fastest, closeTo(kRunSpeed, 25));
    });

    test('jetpack climbs, drains fuel, then regenerates on the ground', () {
      final sim = makeSim();
      final p = sim.addPlayer(id: 0, name: 'a');
      place(sim, 0, 30, 22);
      run(sim, 30);
      final startY = p.pos.y;
      final jet = PlayerInput()..jet = true;
      for (var i = 0; i < 45; i++) {
        sim.setInput(0, jet);
        sim.step(kDt);
      }
      expect(p.pos.y, lessThan(startY - 100), reason: 'jetpack should gain height');
      expect(p.fuel, lessThan(kFuelMax));
      final climbed = startY - p.pos.y;
      // Full tank must not fly across the whole map.
      expect(climbed, lessThan(900));
      final idle = PlayerInput();
      for (var i = 0; i < 200; i++) {
        sim.setInput(0, idle);
        sim.step(kDt);
      }
      expect(p.fuel, closeTo(kFuelMax, 1));
    });
  });

  group('weapons', () {
    test('pistol damages a target and spends ammo', () {
      final sim = makeSim(weapons: {WeaponId.pistol});
      final a = sim.addPlayer(id: 0, name: 'a');
      final b = sim.addPlayer(id: 1, name: 'b');
      place(sim, 0, 20, 20);
      place(sim, 1, 26, 20);
      expect(PlayerMotion.hasLineOfSight(sim.level, a.pos, b.pos), isTrue,
          reason: 'duel needs a clear lane');
      a.motion.aim = 0;
      b.invuln = 0;
      final hp0 = b.hp;
      final ammo0 = a.mag;
      final input = PlayerInput()
        ..aimX = 1
        ..aimY = 0
        ..fire = true;
      for (var i = 0; i < 6; i++) {
        sim.setInput(0, input);
        sim.step(kDt);
      }
      expect(a.mag, lessThan(ammo0));
      expect(b.hp, lessThan(hp0));
    });

    test('every enabled weapon spawns its own projectiles or melee', () {
      for (final w in kWeaponOrder) {
        final sim = makeSim(weapons: {w});
        final a = sim.addPlayer(id: 0, name: 'a');
        place(sim, 0, 20, 20);
        final spec = kWeapons[w]!;
        final input = PlayerInput()..fire = true..aimX = 1;
        sim.setInput(0, input);
        sim.step(kDt);
        if (spec.isMelee) {
          expect(a.meleeAnim, greaterThan(0), reason: 'melee swing');
        } else {
          expect(sim.projectiles.length, spec.pellets, reason: '$w pellets');
        }
      }
    });

    test('shotgun spread covers more than one direction', () {
      final sim = makeSim(weapons: {WeaponId.shotgun});
      final a = sim.addPlayer(id: 0, name: 'a');
      place(sim, 0, 20, 20);
      a.motion.aim = 0;
      sim.setInput(0, PlayerInput()..fire = true..aimX = 1);
      sim.step(kDt);
      final angles = sim.projectiles.map((p) => p.vel.angle).toSet();
      expect(angles.length, greaterThan(1));
    });

    test('rocket splash hurts a second player nearby', () {
      final sim = makeSim(weapons: {WeaponId.rocket});
      final a = sim.addPlayer(id: 0, name: 'a');
      final b = sim.addPlayer(id: 1, name: 'b');
      place(sim, 0, 20, 20);
      place(sim, 1, 22, 20);
      b.invuln = 0;
      a.motion.aim = 0;
      sim.setInput(0, PlayerInput()..fire = true..aimX = 1);
      for (var i = 0; i < 30; i++) {
        sim.step(kDt);
      }
      expect(b.hp, lessThan(100), reason: 'splash should reach a nearby player');
    });

    test('empty magazine triggers a reload that refills from reserve', () {
      final sim = makeSim(weapons: {WeaponId.smg});
      final a = sim.addPlayer(id: 0, name: 'a');
      place(sim, 0, 20, 20);
      a.motion.aim = 0;
      final spec = kWeapons[WeaponId.smg]!;
      final input = PlayerInput()..fire = true..aimX = 1;
      var ticks = 0;
      while (a.mag > 0 && ticks < 400) {
        sim.setInput(0, input);
        sim.step(kDt);
        ticks++;
      }
      expect(a.mag, 0);
      final reserve0 = a.reserve;
      for (var i = 0; i < 80; i++) {
        sim.setInput(0, PlayerInput());
        sim.step(kDt);
      }
      expect(a.reserve, lessThan(reserve0));
      expect(a.mag, greaterThan(0));
      expect(a.mag, lessThanOrEqualTo(spec.magSize));
    });
  });

  group('match flow', () {
    test('kills score, dead players respawn', () {
      final sim = makeSim(weapons: {WeaponId.pistol});
      final a = sim.addPlayer(id: 0, name: 'a');
      final b = sim.addPlayer(id: 1, name: 'b');
      place(sim, 0, 20, 20);
      place(sim, 1, 23, 20);
      b.hp = 10;
      b.invuln = 0;
      a.motion.aim = 0;
      sim.setInput(0, PlayerInput()..fire = true..aimX = 1);
      for (var i = 0; i < 10; i++) {
        sim.step(kDt);
      }
      expect(b.alive, isFalse);
      expect(a.score, 1);
      expect(a.kills, 1);
      for (var i = 0; i < 120; i++) {
        sim.step(kDt);
      }
      expect(b.alive, isTrue);
      expect(b.hp, 100);
    });

    test('round ends at the score limit', () {
      final sim = makeSim(scoreLimit: 2);
      final a = sim.addPlayer(id: 0, name: 'a');
      sim.addPlayer(id: 1, name: 'b');
      a.score = 2;
      sim.step(kDt);
      expect(sim.ended, isTrue);
      expect(sim.winnerId, 0);
    });

    test('round ends when the clock runs out, highest score wins', () {
      final sim = ArenaSim(
        level: Level.catacombs(),
        enabledWeapons: kWeaponOrder.toSet(),
        scoreLimit: 0,
        timeLimit: 0.2,
      );
      final a = sim.addPlayer(id: 0, name: 'a');
      final b = sim.addPlayer(id: 1, name: 'b');
      a.score = 3;
      b.score = 1;
      run(sim, 30);
      expect(sim.ended, isTrue);
      expect(sim.winnerId, 0);
    });

    test('disabled weapons never spawn as pickups', () {
      final sim = makeSim(weapons: {WeaponId.pistol, WeaponId.sword});
      final kinds = sim.pickups.where((p) => !p.isHealth).map((p) => p.weapon).toSet();
      expect(kinds, {WeaponId.pistol, WeaponId.sword});
    });

    test('dropping a player mid match does not stop the others', () {
      final sim = makeSim();
      for (var i = 0; i < 6; i++) {
        sim.addPlayer(id: i, name: 'p$i');
      }
      run(sim, 10);
      sim.removePlayer(3);
      run(sim, 60);
      expect(sim.players.length, 5);
      expect(sim.tick, greaterThan(50));
    });
  });

  group('twelve players', () {
    test('12-player simulation holds its tick budget and snapshot size', () {
      final sim = makeSim();
      for (var i = 0; i < 12; i++) {
        sim.addPlayer(id: i, name: 'p$i');
      }
      final rng = math.Random(3);
      final sw = Stopwatch()..start();
      const ticks = 600; // 20 seconds of match time
      for (var t = 0; t < ticks; t++) {
        for (var i = 0; i < 12; i++) {
          final p = sim.players[i]!;
          sim.setInput(
            i,
            PlayerInput()
              ..moveX = math.sin((t + i * 7) / 11)
              ..moveY = 0
              ..aimX = math.cos(t / 13 + i)
              ..aimY = math.sin(t / 13 + i)
              ..fire = rng.nextDouble() < 0.5
              ..jet = rng.nextDouble() < 0.2
              ..jump = rng.nextDouble() < 0.05,
          );
          expect(p.id, i);
        }
        sim.step(kDt);
      }
      sw.stop();
      final perTick = sw.elapsedMicroseconds / ticks;
      // 33 ms is the tick budget; the simulation itself must use a fraction.
      expect(perTick, lessThan(8000),
          reason: 'sim used ${perTick.toStringAsFixed(0)} us per tick');
      final snap = encodeSnapshot(sim, 0);
      // 12 players + projectiles + events in one packet, well inside one MTU.
      expect(snap.length, lessThan(1400));
      // ignore: avoid_print
      print('12p: ${perTick.toStringAsFixed(0)} us/tick, snapshot ${snap.length} B, '
          'projectiles ${sim.projectiles.length}');
    });
  });
}
