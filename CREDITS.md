# Credits

## Sound effects

Every sound in `assets/audio/` is synthesised from scratch by
`tool/make_sounds.py`, which is part of this repository. There is no
third-party audio in this project, so there is nothing to license in: no
recordings, no sample packs, no material taken from a game, a film or a stock
site.

The generated files are released with the project under CC0 1.0 (public
domain dedication). Regenerate them byte-for-byte with:

    python3 tool/make_sounds.py

| File | What it is | Duration |
| --- | --- | --- |
| shot_pistol.wav | pistol crack, bright and short | 0.13 s |
| shot_smg.wav | SMG tick, brighter and shorter than the pistol | 0.09 s |
| shot_shotgun.wav | shotgun boom with a wide noise slap | 0.28 s |
| rocket_launch.wav | rocket leaving the tube | 0.52 s |
| explosion.wav | sub thump plus low rumble | 0.90 s |
| melee_swing.wav | blade sweeping through air | 0.20 s |
| melee_hit.wav | blade landing on a body | 0.17 s |
| impact_stone.wav | bullet striking rock | 0.11 s |
| player_hurt.wav | taking damage | 0.20 s |
| player_death.wav | death, falling tone | 0.52 s |
| respawn.wav | respawn, two rising blips | 0.29 s |
| pickup_weapon.wav | weapon crate, two metallic clacks | 0.19 s |
| pickup_health.wav | health pack, soft chime | 0.36 s |
| jetpack_loop.wav | jetpack thrust, seamless 1 s loop | 1.00 s |
| jetpack_start.wav | jetpack igniting | 0.24 s |
| jetpack_stop.wav | jetpack cutting out | 0.30 s |
| footstep_1.wav, footstep_2.wav | two footstep variants | 0.09 s, 0.08 s |
| round_start.wav | round start, three rising notes | 0.50 s |
| round_end.wav | round end, three falling notes | 0.64 s |
| ui_tap.wav | menu tap | 0.06 s |
| ui_toggle.wav | lobby toggle | 0.10 s |

There is deliberately no music track.

## Art

All art is drawn in code (`lib/game/art.dart`): stone tiles, stick figures,
weapons, crates, sparks. No image assets, nothing licensed.

## Code

Flutter, Flame, flame_audio (audioplayers), qr_flutter, mobile_scanner. The map
is original geometry inspired by how Mini Militia's Catacombs map plays (tight
underground corridors, a four-way hub, close-quarter ambushes); it is not a
trace or a copy of that map.
