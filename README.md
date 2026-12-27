# Catacombs Arena

Local-network 2D arena shooter prototype in the spirit of Mini Militia.
One phone hosts, 2-12 players join over the same Wi-Fi. No internet, no
accounts, no external services.

## What is in it

- **Flutter + Flame**, all art drawn procedurally in code (stone tiles, stick
  figures, weapons, crates, sparks). No image assets, nothing licensed.
- **Host authoritative netcode**: 30 Hz fixed tick on the host, binary
  snapshots at 20 Hz, client interpolation plus local prediction for the
  player's own body. TCP with length-framed packets.
- **One map, built as data** (`lib/core/level.dart`): a four-way catacomb hub,
  three stacked levels, tight lower corridors, an undercroft. A second map is
  another builder function, nothing else changes.
- **Host picks the weapons** before the match: pistol, SMG, shotgun, rocket,
  blade. Disabled weapons never spawn and cannot be picked up.
- **Controls**: left stick moves, right stick aims and fires, jetpack button
  (fuel drains, refills on the ground), jump button.
- **Bots** run server-side through the same input path as phones, so a single
  player can test alone.
- **Round** ends on the score limit or the clock, with a rematch button for the
  host and a scoreboard for everyone.

## Measured (not claimed)

`flutter test` covers the simulation and the network path:

- 12 players in the simulation: ~60 us per tick (33 ms budget), snapshot 552 B,
  2.9 KB/s per client.
- 11 real TCP clients plus the host on real sockets: every client receives
  snapshots for all 12 players, and dropping one mid-match leaves the others
  playing.
- 12-player bot match: 243 ticks, 31 shots, 2 kills, round ends on the clock.
- Map: every open tile is reachable from a single spawn (no sealed caves), no
  spawn point or pickup sits inside rock.

Not verified: anything on a real phone (touch feel, frame rate, a real
two-phone match).

## Build

CI builds it (`.github/workflows/android-apk.yml`): analyze, tests, then a
release APK for arm64 and arm32, verified with `aapt2`, published as a GitHub
release.

Locally:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64,android-arm --split-per-abi
```

The release build is signed with the debug key, which is fine for a prototype
that is installed by hand.

## Layout

```
lib/core/     pure Dart, no Flutter imports: level, physics, weapons,
              simulation, protocol, host server, client, bots, sessions
lib/game/     Flame game loop, camera, procedural art
lib/ui/       home, host lobby (QR + weapon toggles), join (QR scan), game page
test/         simulation tests and a real-socket 12-player test
```
