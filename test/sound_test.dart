import 'dart:io';

import 'package:catacombs_arena/audio/audio_backend.dart';
import 'package:catacombs_arena/audio/sound_engine.dart';
import 'package:catacombs_arena/core/protocol.dart';
import 'package:catacombs_arena/core/sim.dart';
import 'package:catacombs_arena/core/vec.dart';
import 'package:catacombs_arena/core/weapons.dart';
import 'package:flutter_test/flutter_test.dart';

class _Played {
  final String asset;
  final double volume;
  _Played(this.asset, this.volume);
}

class FakeBackend implements AudioBackend {
  final List<_Played> shots = [];
  final List<double> loopVolumes = [];
  int loopStarts = 0;
  int loopStops = 0;
  bool loaded = false;
  bool disposed = false;

  @override
  Future<void> load() async {
    loaded = true;
  }

  @override
  void oneShot(String asset, double volume) =>
      shots.add(_Played(asset, volume));

  @override
  void loopStart(String asset, double volume) {
    loopStarts++;
  }

  @override
  void loopVolume(double volume) => loopVolumes.add(volume);

  @override
  void loopStop() {
    loopStops++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  List<String> get assets => shots.map((s) => s.asset).toList();
  int countOf(String asset) => shots.where((s) => s.asset == asset).length;
}

EventSnap ev(
  GameEventType type, {
  double x = 0,
  double y = 0,
  int a = 1,
  int b = 0,
}) {
  return EventSnap()
    ..id = 1
    ..type = type
    ..x = x
    ..y = y
    ..a = a
    ..b = b;
}

void main() {
  late FakeBackend backend;
  late SoundEngine engine;

  setUp(() {
    backend = FakeBackend();
    engine = SoundEngine(backend);
  });

  test('loads the backend', () async {
    await engine.load();
    expect(backend.loaded, isTrue);
  });

  test('every weapon has its own shot sound', () {
    final expected = {
      WeaponId.pistol: Sfx.shotPistol,
      WeaponId.smg: Sfx.shotSmg,
      WeaponId.shotgun: Sfx.shotShotgun,
      WeaponId.rocket: Sfx.rocketLaunch,
      WeaponId.sword: Sfx.meleeSwing,
    };
    for (final entry in expected.entries) {
      backend.shots.clear();
      engine.frameEvents(
        [ev(GameEventType.shot, a: 9, b: entry.key.index)],
        myId: 9,
        listener: Vec2.zero(),
      );
      expect(backend.assets, contains(entry.value),
          reason: '${entry.key} should play ${entry.value}');
    }
  });

  test('your own gun is loud, a distant one is quiet, a far one is silent', () {
    engine.frameEvents(
      [ev(GameEventType.shot, a: 1, b: WeaponId.pistol.index)],
      myId: 1,
      listener: Vec2.zero(),
    );
    final own = backend.shots.single.volume;

    backend.shots.clear();
    engine.frameEvents(
      [ev(GameEventType.shot, a: 2, b: WeaponId.pistol.index, x: 1600, y: 0)],
      myId: 1,
      listener: Vec2.zero(),
    );
    final distant = backend.shots.single.volume;
    expect(distant, lessThan(own));

    backend.shots.clear();
    engine.frameEvents(
      [ev(GameEventType.shot, a: 2, b: WeaponId.pistol.index, x: 5000, y: 0)],
      myId: 1,
      listener: Vec2.zero(),
    );
    expect(backend.shots, isEmpty, reason: 'out of earshot, so no player');
  });

  test('no more than maxConcurrent copies of one sound', () {
    final events = List.generate(
      40,
      (_) => ev(GameEventType.shot, a: 1, b: WeaponId.smg.index),
    );
    engine.frameEvents(events, myId: 1, listener: Vec2.zero());
    final cap = Sfx.maxConcurrent[Sfx.shotSmg]!;
    expect(backend.countOf(Sfx.shotSmg), cap);
    expect(engine.droppedByCap, greaterThan(0));
  });

  test('the global ceiling holds across different sounds', () {
    final events = <EventSnap>[
      for (var i = 0; i < 8; i++)
        ev(GameEventType.shot, a: 1, b: WeaponId.pistol.index),
      for (var i = 0; i < 8; i++) ev(GameEventType.hit, a: 1),
      for (var i = 0; i < 8; i++) ev(GameEventType.impact, a: 1),
      for (var i = 0; i < 4; i++) ev(GameEventType.explosion, a: 1),
    ];
    engine.frameEvents(events, myId: 1, listener: Vec2.zero());
    expect(backend.shots.length, lessThanOrEqualTo(SoundEngine.globalCap));
  });

  test('the budget comes back as sounds finish', () {
    final cap = Sfx.maxConcurrent[Sfx.shotSmg]!;
    engine.frameEvents(
      List.generate(20, (_) => ev(GameEventType.shot, a: 1, b: WeaponId.smg.index)),
      myId: 1,
      listener: Vec2.zero(),
    );
    expect(backend.countOf(Sfx.shotSmg), cap);
    // A pistol shot is blocked by the same ceiling only while copies live.
    engine.update(1.0);
    engine.frameEvents(
      List.generate(20, (_) => ev(GameEventType.shot, a: 1, b: WeaponId.smg.index)),
      myId: 1,
      listener: Vec2.zero(),
    );
    expect(backend.countOf(Sfx.shotSmg), cap * 2);
  });

  test('jetpack loop starts once, fades out and stops', () {
    engine.jetpack(active: true);
    engine.jetpack(active: true);
    engine.jetpack(active: true);
    expect(backend.loopStarts, 1, reason: 'a held jetpack must not restart the loop');
    expect(backend.countOf(Sfx.jetpackStart), 1);

    for (var i = 0; i < 12; i++) {
      engine.update(1 / 60);
    }
    expect(engine.loopRunning, isTrue);
    final loud = backend.loopVolumes.last;
    expect(loud, greaterThan(0.0));

    engine.jetpack(active: false);
    expect(backend.countOf(Sfx.jetpackStop), 1);
    for (var i = 0; i < 60; i++) {
      engine.update(1 / 60);
    }
    expect(engine.loopRunning, isFalse);
    expect(backend.loopStops, 1);
    expect(backend.loopVolumes.last, lessThan(0.02),
        reason: 'the loop must fade to silence before it stops');
  });

  test('fuel running out stops the loop without a click', () {
    engine.jetpack(active: true);
    for (var i = 0; i < 10; i++) {
      engine.update(1 / 60);
    }
    final whileThrusting = backend.loopVolumes.last;
    expect(whileThrusting, greaterThan(0.0));
    // The renderer passes active:false the moment fuel hits zero.
    engine.jetpack(active: false);
    engine.update(1 / 60);
    expect(backend.loopVolumes.last, lessThan(whileThrusting),
        reason: 'volume must already be falling one frame after fuel out');
    expect(backend.loopStops, 0, reason: 'a fade, not an instant cut');
  });

  test('muting silences one-shots and kills the loop', () {
    engine.jetpack(active: true);
    engine.setMuted(true);
    expect(engine.loopRunning, isFalse);
    engine.frameEvents(
      [ev(GameEventType.explosion, a: 1)],
      myId: 1,
      listener: Vec2.zero(),
    );
    engine.update(0.1);
    expect(backend.countOf(Sfx.explosion), 0);
    engine.setMuted(false);
    engine.frameEvents(
      [ev(GameEventType.explosion, a: 1)],
      myId: 1,
      listener: Vec2.zero(),
    );
    expect(backend.countOf(Sfx.explosion), 1);
  });

  test('footsteps need ground and movement, and are throttled', () {
    engine.footsteps(1 / 60, moving: false, onGround: true, alive: true);
    expect(backend.assets, isEmpty);

    engine.footsteps(1 / 60, moving: true, onGround: false, alive: true);
    expect(backend.assets, isEmpty);

    engine.footsteps(1 / 60, moving: true, onGround: true, alive: false);
    expect(backend.assets, isEmpty);

    // One step, then silence until the step interval has passed.
    engine.footsteps(1 / 60, moving: true, onGround: true, alive: true);
    expect(backend.shots.length, 1);
    engine.footsteps(1 / 60, moving: true, onGround: true, alive: true);
    expect(backend.shots.length, 1, reason: 'not a machine gun of footsteps');
    engine.footsteps(0.3, moving: true, onGround: true, alive: true);
    expect(backend.shots.length, 2);
  });

  test('round start plays once and round end once', () {
    engine.roundState(ended: false, matchRunning: true);
    engine.roundState(ended: false, matchRunning: true);
    expect(backend.countOf(Sfx.roundStart), 1);
    engine.roundState(ended: true, matchRunning: true);
    engine.roundState(ended: true, matchRunning: true);
    expect(backend.countOf(Sfx.roundEnd), 1);
  });

  test('the rest of the events map to their sounds', () {
    engine.frameEvents(
      [
        ev(GameEventType.impact, a: 1),
        ev(GameEventType.meleeHit, a: 1, b: 2),
        ev(GameEventType.death, a: 1),
        ev(GameEventType.respawn, a: 1),
        ev(GameEventType.pickup, a: 1, b: 0),
        ev(GameEventType.pickup, a: 1, b: WeaponId.smg.index),
      ],
      myId: 1,
      listener: Vec2.zero(),
    );
    expect(backend.assets, contains(Sfx.impactStone));
    expect(backend.assets, contains(Sfx.meleeHit));
    expect(backend.assets, contains(Sfx.playerDeath));
    expect(backend.assets, contains(Sfx.respawn));
    expect(backend.assets, contains(Sfx.pickupHealth));
    expect(backend.assets, contains(Sfx.pickupWeapon));
  });

  test('every sound asset named by the engine exists on disk', () async {
    // The pubspec ships assets/audio/ as a directory, so a typo in a file name
    // is silent on a phone. Check the files are really there.
    final dir = Directory('assets/audio');
    expect(dir.existsSync(), isTrue);
    final present = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .toSet();
    for (final asset in Sfx.oneShots) {
      expect(present, contains(asset), reason: '$asset is missing');
    }
    expect(present, contains(Sfx.jetpackLoop));
    // One-shot tables plus the loop.
    expect(Sfx.duration.length, Sfx.oneShots.length + 1);
    expect(Sfx.gain.length, Sfx.oneShots.length + 1);
    expect(Sfx.maxConcurrent.length, Sfx.oneShots.length);
  });
}
