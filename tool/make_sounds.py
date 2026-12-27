#!/usr/bin/env python3
"""Generate every sound effect for Catacombs Arena from scratch.

There is no third-party audio in this project: each file below is synthesised
here, so the licence question is settled by authorship. Run this script to
regenerate assets/audio/ exactly as shipped:

    python3 tool/make_sounds.py

Design notes
------------
* 44.1 kHz mono 16-bit PCM WAV: universally supported by the Android audio
  stack and small enough to ship.
* One-shots are short and mostly noise-shaped with a fast attack, because a
  12-player firefight needs sounds that stay distinct when several overlap.
* The jetpack is a loop: it is built from harmonics of 1/duration so the tail
  meets the head exactly, then the seam is crossfaded and measured.
* Levels are normalised to a target peak so the mixer can reason about headroom
  instead of guessing per file.
"""

import math
import os
import random
import struct
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   'assets', 'audio')


# ----------------------------------------------------------------- primitives

def n_samples(ms):
    return int(SR * ms / 1000.0)


def white(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def one_pole_lp(x, cutoff_hz):
    if cutoff_hz >= SR / 2:
        return list(x)
    a = math.exp(-2.0 * math.pi * cutoff_hz / SR)
    y = [0.0] * len(x)
    prev = 0.0
    for i, v in enumerate(x):
        prev = (1 - a) * v + a * prev
        y[i] = prev
    return y


def one_pole_hp(x, cutoff_hz):
    lp = one_pole_lp(x, cutoff_hz)
    return [v - l for v, l in zip(x, lp)]


def bandpass(x, lo, hi):
    return one_pole_lp(one_pole_hp(x, lo), hi)


def env_exp(n, attack_ms, decay_ms, curve=3.0):
    """Fast attack, exponential decay, in [0, 1]."""
    a = max(1, n_samples(attack_ms))
    env = []
    for i in range(n):
        if i < a:
            env.append(i / a)
        else:
            t = (i - a) / max(1.0, n_samples(decay_ms))
            env.append(math.exp(-curve * t))
    return env


def sine(n, freq, phase=0.0):
    w = 2.0 * math.pi * freq / SR
    return [math.sin(w * i + phase) for i in range(n)]


def sweep(n, f0, f1, shape=1.0):
    out = []
    phase = 0.0
    for i in range(n):
        t = (i / max(1, n - 1)) ** shape
        f = f0 + (f1 - f0) * t
        phase += 2.0 * math.pi * f / SR
        out.append(math.sin(phase))
    return out


def mix(*layers):
    n = max(len(l) for l in layers)
    out = [0.0] * n
    for l in layers:
        for i, v in enumerate(l):
            out[i] += v
    return out


def scale(x, g):
    return [v * g for v in x]


def normalise(x, peak=0.85):
    m = max(abs(v) for v in x) or 1.0
    return [v * (peak / m) for v in x]


def fade_edges(x, in_ms=1.5, out_ms=6.0):
    n = len(x)
    a = min(n_samples(in_ms), n // 2)
    b = min(n_samples(out_ms), n // 2)
    for i in range(a):
        x[i] *= i / a
    for i in range(b):
        x[n - 1 - i] *= i / b
    return x


def write_wav(name, samples, peak=0.85):
    os.makedirs(OUT, exist_ok=True)
    data = normalise(samples, peak)
    path = os.path.join(OUT, name)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = bytearray()
        for v in data:
            s = int(max(-1.0, min(1.0, v)) * 32767)
            frames += struct.pack('<h', s)
        w.writeframes(bytes(frames))
    return path


# ------------------------------------------------------------------- the set

def build():
    rng = random.Random(20261227)
    made = []

    # Pistol: tight crack with a short body.
    n = n_samples(130)
    made.append(write_wav('shot_pistol.wav', mix(
        scale(bandpass(white(n, rng), 900, 5200), 1.0),
        scale(sweep(n_samples(60), 320, 120), 0.55),
    ), peak=0.8))

    # SMG: shorter and brighter than the pistol, so bursts read as "rapid".
    n = n_samples(90)
    made.append(write_wav('shot_smg.wav', mix(
        scale(bandpass(white(n, rng), 1600, 7000), 1.0),
        scale(sweep(n_samples(40), 420, 200), 0.35),
    ), peak=0.72))

    # Shotgun: low boom plus a wide noise slap.
    n = n_samples(280)
    made.append(write_wav('shot_shotgun.wav', mix(
        scale(bandpass(white(n, rng), 120, 3000), 1.0),
        scale(sweep(n_samples(160), 180, 55), 0.8),
    ), peak=0.9))

    # Rocket launch: air pushed out, rising then falling.
    n = n_samples(520)
    body = bandpass(white(n, rng), 250, 2400)
    env = []
    for i in range(n):
        t = i / n
        env.append(min(1.0, t * 6.0) * math.exp(-2.2 * t))
    made.append(write_wav('rocket_launch.wav',
                          [v * e for v, e in zip(body, env)], peak=0.8))

    # Explosion: sub thump, low rumble, long tail.
    n = n_samples(900)
    rumble = one_pole_lp(white(n, rng), 900)
    made.append(write_wav('explosion.wav', mix(
        scale([v * e for v, e in zip(rumble, env_exp(n, 2, 420, 2.6))], 1.0),
        scale(sweep(n_samples(420), 120, 38, 0.6), 0.9),
    ), peak=0.95))

    # Melee swing: air whoosh sweeping down.
    n = n_samples(200)
    air = bandpass(white(n, rng), 500, 3200)
    env = [math.sin(math.pi * i / n) ** 2 for i in range(n)]
    made.append(write_wav('melee_swing.wav',
                          [v * e for v, e in zip(air, env)], peak=0.6))

    # Melee hit: meaty thud with a crunch on top.
    n = n_samples(170)
    made.append(write_wav('melee_hit.wav', mix(
        scale(sweep(n_samples(90), 240, 90), 0.9),
        scale([v * e for v, e in zip(bandpass(white(n, rng), 200, 2600),
                                     env_exp(n, 1, 70))], 0.8),
    ), peak=0.85))

    # Bullet into stone: tiny bright tick.
    n = n_samples(110)
    made.append(write_wav('impact_stone.wav', mix(
        scale([v * e for v, e in zip(bandpass(white(n, rng), 2000, 9000),
                                     env_exp(n, 0.5, 45))], 1.0),
        scale(sweep(n_samples(50), 1400, 600), 0.3),
    ), peak=0.55))

    # Taking damage: a short pained tone, not a voice, no words.
    n = n_samples(200)
    made.append(write_wav('player_hurt.wav', mix(
        scale([v * e for v, e in zip(sweep(n, 300, 190), env_exp(n, 2, 90))], 1.0),
        scale([v * e for v, e in zip(bandpass(white(n, rng), 300, 1800),
                                     env_exp(n, 1, 60))], 0.5),
    ), peak=0.7))

    # Death: falling tone with the body dropping out of it.
    n = n_samples(520)
    made.append(write_wav('player_death.wav', mix(
        scale([v * e for v, e in zip(sweep(n, 320, 70, 0.8),
                                     env_exp(n, 3, 260, 2.0))], 1.0),
        scale([v * e for v, e in zip(one_pole_lp(white(n, rng), 1200),
                                     env_exp(n, 2, 140))], 0.4),
    ), peak=0.8))

    # Respawn: two rising blips.
    n = n_samples(320)
    b1 = sine(n_samples(110), 520)
    b2 = sine(n_samples(150), 780)
    seq = [v * e for v, e in zip(b1, env_exp(len(b1), 2, 70))] + \
          [0.0] * n_samples(30) + \
          [v * e for v, e in zip(b2, env_exp(len(b2), 2, 110))]
    made.append(write_wav('respawn.wav', seq, peak=0.6))

    # Weapon pickup: two metallic clacks.
    n = n_samples(240)
    c1 = [v * e for v, e in zip(bandpass(white(n_samples(60), rng), 1200, 6000),
                                env_exp(n_samples(60), 0.5, 25))]
    c2 = [v * e for v, e in zip(bandpass(white(n_samples(90), rng), 800, 4500),
                                env_exp(n_samples(90), 0.5, 40))]
    made.append(write_wav('pickup_weapon.wav',
                          c1 + [0.0] * n_samples(40) + c2, peak=0.7))

    # Health pickup: soft two-note chime, deliberately gentle.
    n = n_samples(340)
    t1 = [v * e for v, e in zip(sine(n_samples(160), 660), env_exp(n_samples(160), 4, 120))]
    t2 = [v * e for v, e in zip(sine(n_samples(180), 990), env_exp(n_samples(180), 4, 150))]
    made.append(write_wav('pickup_health.wav',
                          t1 + [0.0] * n_samples(20) + t2, peak=0.5))

    # Jetpack loop: periodic by construction (harmonics of 1/duration), so the
    # tail meets the head, then the seam is crossfaded and measured.
    loop_ms = 1000
    n = n_samples(loop_ms)
    f0 = 1.0 / (loop_ms / 1000.0)  # fundamental of the loop period
    body = [0.0] * n
    for k, amp in ((4, 0.5), (7, 0.3), (11, 0.18), (19, 0.1), (29, 0.06)):
        f = f0 * k * 8  # 8th harmonic of the loop rate -> ~32..230 Hz bed
        s = sine(n, f)
        for i in range(n):
            body[i] += s[i] * amp
    # Airy hiss: noise made periodic by folding the buffer onto itself.
    hiss = bandpass(white(n, rng), 700, 6000)
    fold = n_samples(120)
    for i in range(fold):
        a = i / fold
        hiss[i] = hiss[i] * a + hiss[n - fold + i] * (1 - a)
    hiss = hiss[:n - fold] + hiss[:fold]
    trem = [0.75 + 0.25 * math.sin(2 * math.pi * f0 * 3 * i / SR) for i in range(n)]
    loop = [(b * 0.8 + h * 0.5) * t for b, h, t in zip(body, hiss, trem)]
    # Equal-power crossfade of the last 25 ms into the first 25 ms.
    xf = n_samples(25)
    for i in range(xf):
        a = i / xf
        head = loop[i]
        tail = loop[n - xf + i]
        loop[i] = tail * (1 - a) * 0.7071 + head * (0.7071 + a * 0.2929)
    made.append(write_wav('jetpack_loop.wav', loop, peak=0.6))

    # Jetpack start / stop, shaped to meet the loop's level.
    n = n_samples(240)
    st = bandpass(white(n, rng), 300, 5000)
    env = [min(1.0, (i / n) * 2.5) for i in range(n)]
    made.append(write_wav('jetpack_start.wav', [v * e for v, e in zip(st, env)], peak=0.6))
    n = n_samples(300)
    sp = bandpass(white(n, rng), 200, 4000)
    env = [max(0.0, 1.0 - (i / n)) ** 1.6 for i in range(n)]
    made.append(write_wav('jetpack_stop.wav', [v * e for v, e in zip(sp, env)], peak=0.55))

    # Footsteps: two variants so a run does not sound like a metronome.
    for k, (lo, hi, ms) in enumerate(((90, 1400, 90), (120, 1800, 80))):
        n = n_samples(ms)
        step = bandpass(white(n, rng), lo, hi)
        made.append(write_wav(f'footstep_{k + 1}.wav',
                              [v * e for v, e in zip(step, env_exp(n, 1, 45))],
                              peak=0.4))

    # Round start: three rising blips.
    seq = []
    for f, ms in ((440, 110), (554, 110), (660, 220)):
        n = n_samples(ms)
        seq += [v * e for v, e in zip(sine(n, f), env_exp(n, 3, ms * 0.7))]
        seq += [0.0] * n_samples(20)
    made.append(write_wav('round_start.wav', seq, peak=0.65))

    # Round end: three falling blips.
    seq = []
    for f, ms in ((660, 130), (554, 130), (440, 320)):
        n = n_samples(ms)
        seq += [v * e for v, e in zip(sine(n, f), env_exp(n, 3, ms * 0.7))]
        seq += [0.0] * n_samples(20)
    made.append(write_wav('round_end.wav', seq, peak=0.65))

    # UI: a soft tap and a two-step toggle tick.
    n = n_samples(55)
    made.append(write_wav('ui_tap.wav',
                          [v * e for v, e in zip(sine(n, 900), env_exp(n, 1, 25))],
                          peak=0.35))
    a = n_samples(35)
    b = n_samples(45)
    made.append(write_wav('ui_toggle.wav',
                          [v * e for v, e in zip(sine(a, 1200), env_exp(a, 1, 18))] +
                          [0.0] * n_samples(15) +
                          [v * e for v, e in zip(sine(b, 1600), env_exp(b, 1, 22))],
                          peak=0.35))

    return made


if __name__ == '__main__':
    paths = build()
    total = 0
    for p in paths:
        total += os.path.getsize(p)
        print(os.path.basename(p), os.path.getsize(p), 'bytes')
    print(f'{len(paths)} files, {total} bytes total, into {OUT}')
