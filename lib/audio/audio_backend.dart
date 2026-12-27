import 'dart:async';

import 'package:flame_audio/flame_audio.dart';

/// Every sound in the game, as the asset file it plays.
class Sfx {
  static const String shotPistol = 'shot_pistol.wav';
  static const String shotSmg = 'shot_smg.wav';
  static const String shotShotgun = 'shot_shotgun.wav';
  static const String rocketLaunch = 'rocket_launch.wav';
  static const String explosion = 'explosion.wav';
  static const String meleeSwing = 'melee_swing.wav';
  static const String meleeHit = 'melee_hit.wav';
  static const String impactStone = 'impact_stone.wav';
  static const String playerHurt = 'player_hurt.wav';
  static const String playerDeath = 'player_death.wav';
  static const String respawn = 'respawn.wav';
  static const String pickupWeapon = 'pickup_weapon.wav';
  static const String pickupHealth = 'pickup_health.wav';
  static const String jetpackLoop = 'jetpack_loop.wav';
  static const String jetpackStart = 'jetpack_start.wav';
  static const String jetpackStop = 'jetpack_stop.wav';
  static const String footstep1 = 'footstep_1.wav';
  static const String footstep2 = 'footstep_2.wav';
  static const String roundStart = 'round_start.wav';
  static const String roundEnd = 'round_end.wav';
  static const String uiTap = 'ui_tap.wav';
  static const String uiToggle = 'ui_toggle.wav';

  /// How many copies of each sound may overlap before the engine refuses more.
  /// This is what keeps a 12-player firefight from turning into clipping mush.
  static const Map<String, int> maxConcurrent = {
    shotPistol: 5,
    shotSmg: 5,
    shotShotgun: 4,
    rocketLaunch: 3,
    explosion: 3,
    meleeSwing: 3,
    meleeHit: 3,
    impactStone: 4,
    playerHurt: 4,
    playerDeath: 2,
    respawn: 2,
    pickupWeapon: 2,
    pickupHealth: 2,
    jetpackStart: 1,
    jetpackStop: 1,
    footstep1: 2,
    footstep2: 2,
    roundStart: 1,
    roundEnd: 1,
    uiTap: 1,
    uiToggle: 1,
  };

  /// Per-sound level, before distance attenuation. Kept low on purpose: the
  /// mixer sums these, so the headroom is chosen here, not by ear on a phone.
  static const Map<String, double> gain = {
    shotPistol: 0.42,
    shotSmg: 0.34,
    shotShotgun: 0.55,
    rocketLaunch: 0.55,
    explosion: 0.70,
    meleeSwing: 0.38,
    meleeHit: 0.50,
    impactStone: 0.26,
    playerHurt: 0.45,
    playerDeath: 0.55,
    respawn: 0.40,
    pickupWeapon: 0.42,
    pickupHealth: 0.40,
    jetpackLoop: 0.26,
    jetpackStart: 0.26,
    jetpackStop: 0.22,
    footstep1: 0.22,
    footstep2: 0.22,
    roundStart: 0.50,
    roundEnd: 0.50,
    uiTap: 0.30,
    uiToggle: 0.30,
  };

  /// Rough length of each sound, used by the engine to know when a copy has
  /// finished so the concurrency budget is released. Measured from the files.
  static const Map<String, double> duration = {
    shotPistol: 0.13,
    shotSmg: 0.09,
    shotShotgun: 0.28,
    rocketLaunch: 0.52,
    explosion: 0.90,
    meleeSwing: 0.20,
    meleeHit: 0.17,
    impactStone: 0.11,
    playerHurt: 0.20,
    playerDeath: 0.52,
    respawn: 0.29,
    pickupWeapon: 0.19,
    pickupHealth: 0.36,
    jetpackLoop: 1.00,
    jetpackStart: 0.24,
    jetpackStop: 0.30,
    footstep1: 0.09,
    footstep2: 0.08,
    roundStart: 0.50,
    roundEnd: 0.64,
    uiTap: 0.055,
    uiToggle: 0.095,
  };

  static const List<String> oneShots = [
    shotPistol,
    shotSmg,
    shotShotgun,
    rocketLaunch,
    explosion,
    meleeSwing,
    meleeHit,
    impactStone,
    playerHurt,
    playerDeath,
    respawn,
    pickupWeapon,
    pickupHealth,
    jetpackStart,
    jetpackStop,
    footstep1,
    footstep2,
    roundStart,
    roundEnd,
    uiTap,
    uiToggle,
  ];
}

/// The seam between the game and real audio. Tests swap in a fake.
abstract class AudioBackend {
  Future<void> load();
  void oneShot(String asset, double volume);
  void loopStart(String asset, double volume);
  void loopVolume(double volume);
  void loopStop();
  Future<void> dispose();
}

/// Real backend: pooled low-latency players for one-shots, one looping player
/// for the jetpack.
class FlameAudioBackend implements AudioBackend {
  final Map<String, AudioPool> _pools = {};
  AudioPlayer? _loopPlayer;
  bool _loopPlaying = false;

  @override
  Future<void> load() async {
    for (final asset in Sfx.oneShots) {
      try {
        _pools[asset] = await FlameAudio.createPool(
          asset,
          maxPlayers: Sfx.maxConcurrent[asset] ?? 2,
          minPlayers: 1,
        );
      } catch (_) {
        // A missing or unplayable asset must not take the game down.
      }
    }
    _loopPlayer = AudioPlayer();
    await _loopPlayer!.setReleaseMode(ReleaseMode.loop);
    await _loopPlayer!.setPlayerMode(PlayerMode.lowLatency);
  }

  @override
  void oneShot(String asset, double volume) {
    final pool = _pools[asset];
    if (pool == null) return;
    unawaited(pool.start(volume: volume.clamp(0.0, 1.0)));
  }

  @override
  void loopStart(String asset, double volume) {
    final player = _loopPlayer;
    if (player == null || _loopPlaying) return;
    _loopPlaying = true;
    unawaited(() async {
      try {
        await player.setVolume(volume.clamp(0.0, 1.0));
        await player.play(AssetSource('audio/$asset'));
      } catch (_) {}
    }());
  }

  @override
  void loopVolume(double volume) {
    final player = _loopPlayer;
    if (player == null) return;
    unawaited(player.setVolume(volume.clamp(0.0, 1.0)).catchError((_) {}));
  }

  @override
  void loopStop() {
    final player = _loopPlayer;
    if (player == null || !_loopPlaying) return;
    _loopPlaying = false;
    unawaited(player.stop().catchError((_) {}));
  }

  @override
  Future<void> dispose() async {
    for (final pool in _pools.values) {
      try {
        await pool.dispose();
      } catch (_) {}
    }
    _pools.clear();
    try {
      await _loopPlayer?.dispose();
    } catch (_) {}
    _loopPlayer = null;
  }
}
