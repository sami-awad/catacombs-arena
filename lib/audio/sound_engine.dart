import 'dart:math' as math;

import '../core/protocol.dart';
import '../core/sim.dart';
import '../core/vec.dart';
import '../core/weapons.dart';
import 'audio_backend.dart';

/// Turns game events into sound, and owns every mixing decision: how many
/// copies of one sound may overlap, a global ceiling, distance attenuation,
/// and the jetpack loop's fade in and out.
///
/// Pure policy: it talks to an [AudioBackend], so the rules can be tested
/// without a speaker.
class SoundEngine {
  final AudioBackend backend;
  final math.Random _rng;

  /// Total simultaneous one-shots allowed. Above this, new sounds are dropped
  /// rather than letting the mixer sum into clipping.
  static const int globalCap = 16;

  /// How far a sound carries before it is inaudible.
  static const double audibleRange = 2200;

  double master = 0.85;
  bool muted = false;

  final Map<String, List<double>> _active = {};
  int _activeTotal = 0;
  bool _loopOn = false;
  double _loopLevel = 0;
  double _loopTarget = 0;
  double _footTimer = 0;
  bool _footAlt = false;
  bool _roundWasEnded = false;
  bool _roundStartPlayed = false;

  /// Counters for tests and for the HUD.
  int playedOneShots = 0;
  int droppedByCap = 0;

  SoundEngine(this.backend, {math.Random? random})
      : _rng = random ?? math.Random(7);

  Future<void> load() => backend.load();

  bool get loopRunning => _loopOn;

  void setMuted(bool value) {
    muted = value;
    if (muted) {
      _loopTarget = 0;
      _loopLevel = 0;
      if (_loopOn) backend.loopStop();
      _loopOn = false;
    }
  }

  void update(double dt) {
    // Release concurrency budget as sounds finish.
    if (_active.isNotEmpty) {
      for (final entry in _active.entries.toList()) {
        final list = entry.value;
        for (var i = list.length - 1; i >= 0; i--) {
          list[i] -= dt;
          if (list[i] <= 0) {
            list.removeAt(i);
            _activeTotal = math.max(0, _activeTotal - 1);
          }
        }
        if (list.isEmpty) _active.remove(entry.key);
      }
    }

    // Jetpack loop: exponential approach, which is a click-free crossfade.
    if (_loopOn) {
      final k = math.min(1.0, dt * 14);
      _loopLevel += (_loopTarget - _loopLevel) * k;
      backend.loopVolume(_loopLevel * master);
      if (_loopTarget == 0 && _loopLevel < 0.02) {
        backend.loopStop();
        _loopOn = false;
      }
    }
  }

  double gainForDistance(double distance) {
    if (distance <= 0) return 1.0;
    final t = (1.0 - distance / audibleRange).clamp(0.0, 1.0);
    return math.pow(t, 1.4).toDouble();
  }

  void play(String asset, {double volume = 1.0, double distance = 0}) {
    if (muted) return;
    final base = Sfx.gain[asset] ?? 0.4;
    final v = (base * volume * gainForDistance(distance) * master).clamp(0.0, 1.0);
    if (v < 0.02) return;
    final cap = Sfx.maxConcurrent[asset] ?? 2;
    final list = _active.putIfAbsent(asset, () => <double>[]);
    if (list.length >= cap) {
      droppedByCap++;
      return;
    }
    if (_activeTotal >= globalCap) {
      droppedByCap++;
      return;
    }
    list.add(Sfx.duration[asset] ?? 0.2);
    _activeTotal++;
    playedOneShots++;
    backend.oneShot(asset, v);
  }

  /// Sound for the local player's own weapon, always at full level.
  void playLocal(String asset) => play(asset, volume: 1.0);

  /// Feed one frame's worth of events. [myId] lets the engine play the local
  /// player's own gun at full level and everyone else's by distance.
  void frameEvents(
    List<EventSnap> events, {
    required int myId,
    required Vec2 listener,
  }) {
    for (final e in events) {
      final at = Vec2(e.x, e.y);
      final distance = e.a == myId || e.b == myId ? 0.0 : at.distanceTo(listener);
      switch (e.type) {
        case GameEventType.shot:
          final weapon = WeaponId.values[e.b % WeaponId.values.length];
          switch (weapon) {
            case WeaponId.pistol:
              play(Sfx.shotPistol, distance: distance);
            case WeaponId.smg:
              play(Sfx.shotSmg, distance: distance);
            case WeaponId.shotgun:
              play(Sfx.shotShotgun, distance: distance);
            case WeaponId.rocket:
              play(Sfx.rocketLaunch, distance: distance);
            case WeaponId.sword:
              play(Sfx.meleeSwing, distance: distance);
          }
        case GameEventType.hit:
          play(Sfx.playerHurt, distance: distance);
        case GameEventType.meleeHit:
          play(Sfx.meleeHit, distance: distance);
        case GameEventType.impact:
          play(Sfx.impactStone, distance: distance);
        case GameEventType.explosion:
          play(Sfx.explosion, distance: distance);
        case GameEventType.death:
          play(Sfx.playerDeath, distance: distance);
        case GameEventType.pickup:
          if (e.b == 0) {
            play(Sfx.pickupHealth, distance: distance);
          } else {
            play(Sfx.pickupWeapon, distance: distance);
          }
        case GameEventType.respawn:
          play(Sfx.respawn, distance: distance);
      }
    }
  }

  /// The jetpack is a loop. It fades in while thrusting and fades out the
  /// moment fuel runs out, so it never cuts off with a click.
  void jetpack({required bool active}) {
    if (muted) return;
    if (active && !_loopOn) {
      _loopOn = true;
      _loopLevel = 0;
      _loopTarget = 1.0;
      backend.loopStart(Sfx.jetpackLoop, 0.0);
      play(Sfx.jetpackStart, volume: 1.0);
    } else if (!active && _loopOn) {
      _loopTarget = 0;
      play(Sfx.jetpackStop, volume: 1.0);
    }
  }

  /// Footsteps for the local player only: twelve sets of footsteps would turn
  /// the mix into noise, and you cannot hear them over your own jetpack anyway.
  void footsteps(
    double dt, {
    required bool moving,
    required bool onGround,
    required bool alive,
  }) {
    if (!moving || !onGround || !alive) {
      _footTimer = 0;
      return;
    }
    _footTimer -= dt;
    if (_footTimer > 0) return;
    _footAlt = !_footAlt;
    play(_footAlt ? Sfx.footstep1 : Sfx.footstep2, volume: 1.0);
    _footTimer = 0.28 + _rng.nextDouble() * 0.06;
  }

  /// Round start and end, driven by the frame's ended flag.
  void roundState({required bool ended, required bool matchRunning}) {
    if (matchRunning && !_roundStartPlayed) {
      _roundStartPlayed = true;
      play(Sfx.roundStart, volume: 1.0);
    }
    if (ended && !_roundWasEnded) {
      play(Sfx.roundEnd, volume: 1.0);
    }
    _roundWasEnded = ended;
    if (!matchRunning) _roundStartPlayed = false;
  }

  void uiTap() => play(Sfx.uiTap, volume: 1.0);

  void uiToggle() => play(Sfx.uiToggle, volume: 1.0);

  Future<void> dispose() async {
    if (_loopOn) backend.loopStop();
    _loopOn = false;
    await backend.dispose();
  }
}
