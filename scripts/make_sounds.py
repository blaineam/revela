#!/usr/bin/env python3
"""Synthesizes Revela's mechanical sound palette into WAV assets.

Every sound is procedural — filtered noise bursts, pings, and AM motors —
so the palette can be regenerated and tuned from code. Run:
    python3 scripts/make_sounds.py Revela/Resources/Sounds
"""
import math
import os
import random
import struct
import sys
import wave

SR = 44100
random.seed(1974)  # instant film year; deterministic assets


def silence(dur):
    return [0.0] * int(SR * dur)


def mix(base, addition, at=0.0):
    start = int(SR * at)
    need = start + len(addition) - len(base)
    if need > 0:
        base.extend([0.0] * need)
    for i, v in enumerate(addition):
        base[start + i] += v
    return base


def env_exp(n, decay):
    """Exponential decay envelope over n samples."""
    return [math.exp(-i / (SR * decay)) for i in range(n)]


def noise(dur):
    return [random.uniform(-1, 1) for _ in range(int(SR * dur))]


def lowpass(samples, cutoff):
    """One-pole lowpass."""
    out = []
    alpha = 1 - math.exp(-2 * math.pi * cutoff / SR)
    y = 0.0
    for x in samples:
        y += alpha * (x - y)
        out.append(y)
    return out


def highpass(samples, cutoff):
    lp = lowpass(samples, cutoff)
    return [x - l for x, l in zip(samples, lp)]


def bandpass(samples, low, high):
    return highpass(lowpass(samples, high), low)


def ping(freq, dur, decay):
    n = int(SR * dur)
    e = env_exp(n, decay)
    return [math.sin(2 * math.pi * freq * i / SR) * e[i] for i in range(n)]


def burst(dur, low, high, decay):
    n = int(SR * dur)
    e = env_exp(n, decay)
    b = bandpass(noise(dur), low, high)
    return [b[i] * e[i] for i in range(n)]


def gain(samples, g):
    return [s * g for s in samples]


def soften(samples, cutoff=4800, attack=0.005):
    """Rounds the whole sound: tame highs, ease the attack."""
    out = lowpass(samples, cutoff)
    n = int(SR * attack)
    for i in range(min(n, len(out))):
        out[i] *= i / n
    return out


def write_wav(path, samples, peak=0.9):
    samples = soften(samples)
    m = max(1e-9, max(abs(s) for s in samples))
    scale = peak / m
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(
            struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767))
            for s in samples
        )
        w.writeframes(frames)
    print("wrote", path)


def click(strength=1.0, tone=1600.0):
    """A mechanical click, rounded: felt more than heard."""
    c = burst(0.014, 500, 3600, 0.005)
    c = mix(c, gain(ping(tone, 0.035, 0.008), 0.3))
    return gain(c, strength * 0.75)


def make_shutter():
    """Cloth shutter thwack with mirror slap: two-part mechanical impact."""
    s = silence(0.16)
    mix(s, click(1.0, 1800), 0.0)                       # curtain release
    mix(s, gain(burst(0.09, 120, 900, 0.02), 1.2), 0.004)  # body thump
    mix(s, gain(ping(140, 0.09, 0.03), 0.5), 0.004)     # low knock
    mix(s, click(0.7, 2600), 0.055)                     # mirror return
    mix(s, gain(burst(0.05, 200, 1200, 0.012), 0.5), 0.055)
    return s


def make_wind_tick():
    """One sprocket detent."""
    s = silence(0.035)
    mix(s, click(0.8, 3000), 0.0)
    mix(s, gain(ping(420, 0.02, 0.008), 0.25), 0.001)
    return s


def make_wind_throw():
    """Full lever throw: accelerating ratchet over gear texture."""
    s = silence(0.4)
    t = 0.0
    step = 0.075
    for i in range(6):
        mix(s, click(0.5 + i * 0.08, 2800 + i * 120), t)
        t += step
        step *= 0.82
    gear = gain(bandpass(noise(0.34), 600, 1800), 0.09)
    am = [gear[i] * (0.6 + 0.4 * math.sin(2 * math.pi * 46 * i / SR)) for i in range(len(gear))]
    mix(s, am, 0.02)
    mix(s, gain(ping(180, 0.06, 0.02), 0.4), 0.34)      # end stop
    return s


def make_film_load():
    """Foil crinkle, canister drop, leader thunk."""
    s = silence(0.8)
    crinkle = silence(0.3)
    for _ in range(26):                                  # random micro-crackles
        at = random.uniform(0, 0.26)
        mix(crinkle, gain(burst(0.014, 900, 4200, 0.004), random.uniform(0.15, 0.5)), at)
    mix(s, crinkle, 0.0)
    mix(s, gain(ping(110, 0.12, 0.04), 0.9), 0.34)      # canister drop
    mix(s, gain(burst(0.06, 100, 700, 0.02), 0.8), 0.34)
    mix(s, click(0.9, 1400), 0.52)                       # leader catch
    mix(s, gain(burst(0.09, 400, 2000, 0.03), 0.35), 0.55)  # first wind
    return s


def make_rewind(dur=1.4):
    """Crank whir, unhurried, then the tail slips free. Duration scales with
    how much film is on the spool."""
    n = int(SR * dur)
    out = silence(dur)
    base = bandpass(noise(dur), 350, 1100)
    for i in range(n):
        f = 26 + 22 * (i / n)                            # gently quickening crank
        out[i] = base[i] * (0.55 + 0.45 * math.sin(2 * math.pi * f * i * (1 / SR))) * min(1, i / (SR * 0.12))
    fade = int(SR * 0.22)
    for i in range(fade):
        out[n - 1 - i] *= i / fade
    mix(out, click(0.5, 1100), dur - 0.1)                # tail slips free
    mix(out, gain(ping(130, 0.08, 0.025), 0.4), dur - 0.095)
    return out


def make_fan_hum():
    """Projector fan bed — loopable (matched ends)."""
    dur = 2.4
    n = int(SR * dur)
    base = lowpass(noise(dur), 700)
    out = []
    for i in range(n):
        wob = 0.85 + 0.15 * math.sin(2 * math.pi * 23 * i / SR)
        hum = 0.25 * math.sin(2 * math.pi * 118 * i / SR)
        out.append(base[i] * 0.6 * wob + hum)
    # Crossfade tail into head so the loop is seamless
    xf = int(SR * 0.12)
    for i in range(xf):
        t = i / xf
        out[n - xf + i] = out[n - xf + i] * (1 - t) + out[i] * t
    return out


def make_kachunk():
    """Slide carousel advance: lift, drop, settle."""
    s = silence(0.42)
    mix(s, gain(burst(0.05, 200, 1400, 0.015), 0.7), 0.0)     # lift
    mix(s, gain(ping(95, 0.1, 0.035), 1.1), 0.13)             # drop
    mix(s, gain(burst(0.06, 120, 900, 0.02), 0.9), 0.13)
    mix(s, click(0.5, 900), 0.3)                              # settle
    return s


def make_stamp():
    """Rubber date stamp onto the mailer."""
    s = silence(0.22)
    mix(s, gain(ping(85, 0.1, 0.03), 1.2), 0.0)
    mix(s, gain(burst(0.05, 120, 800, 0.015), 0.9), 0.0)
    mix(s, gain(burst(0.08, 300, 1400, 0.03), 0.25), 0.05)
    return s


def make_mail_whoosh():
    """The mailer leaves your hands."""
    dur = 0.6
    n = int(SR * dur)
    sw = bandpass(noise(dur), 400, 1800)
    out = []
    for i in range(n):
        p = i / n
        e = math.sin(math.pi * min(1, p * 1.05)) ** 2 * (1 - p * 0.3)
        out.append(sw[i] * e)
    return out


def make_cine_run():
    """Camera running: soft 18 fps claw rattle — loopable."""
    dur = 1.0
    s = silence(dur)
    period = 1.0 / 18.0
    t = 0.0
    while t < dur - 0.02:
        mix(s, click(0.3, 1000), t)
        t += period
    bed = gain(bandpass(noise(dur), 500, 1500), 0.05)
    mix(s, bed, 0.0)
    n = len(s)
    xf = int(SR * 0.05)
    for i in range(xf):
        tt = i / xf
        s[n - xf + i] = s[n - xf + i] * (1 - tt) + s[i] * tt
    return s


def make_fridge_open():
    """Magnetic seal pop and a breath of suction."""
    s = silence(0.4)
    mix(s, gain(ping(70, 0.12, 0.05), 1.0), 0.0)
    mix(s, gain(burst(0.05, 150, 900, 0.02), 0.8), 0.005)
    mix(s, gain(burst(0.25, 300, 1400, 0.1), 0.18), 0.05)  # suction breath
    return s


def make_fridge_close():
    s = silence(0.35)
    mix(s, gain(burst(0.05, 100, 700, 0.015), 1.0), 0.0)
    mix(s, gain(ping(60, 0.16, 0.05), 1.1), 0.005)
    mix(s, gain(burst(0.09, 500, 2500, 0.03), 0.25), 0.03)  # shelf rattle
    return s


def make_photo_flip():
    """A print sliding across the stack."""
    dur = 0.22
    n = int(SR * dur)
    swoosh = bandpass(noise(dur), 500, 2000)
    out = []
    for i in range(n):
        p = i / n                                        # swell then release
        e = math.sin(math.pi * min(1, p * 1.1)) ** 2
        out.append(swoosh[i] * e)
    mix(out, click(0.1, 1200), dur - 0.03)               # landing tick
    return out


def make_envelope():
    """Prints sliding out of the lab envelope."""
    s = silence(0.55)
    mix(s, gain(burst(0.3, 700, 3000, 0.12), 0.6), 0.0)
    mix(s, gain(burst(0.18, 900, 3400, 0.06), 0.4), 0.28)
    mix(s, click(0.3, 2800), 0.46)
    return s


def make_box_open():
    """Photo box opening: the lid drags against the box, releases with a
    soft pop of air, and the prints inside settle with a paper sigh."""
    s = silence(0.95)
    # Cardboard friction — a slow rising drag
    drag = bandpass(noise(0.42), 260, 1300)
    shaped = []
    for i, v in enumerate(drag):
        p2 = i / len(drag)
        shaped.append(v * (0.25 + 0.75 * p2) * math.sin(math.pi * min(1, p2 * 1.15)))
    mix(s, gain(shaped, 0.55), 0.0)
    # Lid releases: a hollow pop
    mix(s, gain(ping(150, 0.09, 0.03), 0.8), 0.4)
    mix(s, gain(burst(0.05, 120, 700, 0.018), 0.7), 0.4)
    # Prints settle: two soft paper taps and a rustle
    mix(s, gain(burst(0.16, 700, 2600, 0.06), 0.3), 0.52)
    mix(s, gain(burst(0.05, 500, 1800, 0.02), 0.25), 0.72)
    mix(s, gain(burst(0.04, 500, 1600, 0.015), 0.18), 0.84)
    return s


def midi(m):
    return 440.0 * (2.0 ** ((m - 69) / 12.0))


def pad_note(freq, dur, amp):
    """A breathy sustained voice: fundamental + soft octave, slow swell."""
    n = int(SR * dur)
    out = []
    attack = SR * 0.9
    release = SR * 1.2
    for i in range(n):
        env = min(1.0, i / attack) * min(1.0, (n - i) / release)
        v = math.sin(2 * math.pi * freq * i / SR)
        v += 0.35 * math.sin(2 * math.pi * freq * 2 * i / SR)
        v += 0.12 * math.sin(2 * math.pi * freq * 3 * i / SR)
        out.append(v * env * amp)
    return out


def pluck_note(freq, dur, amp):
    """A round music-box pluck."""
    n = int(SR * dur)
    e = env_exp(n, dur * 0.28)
    out = []
    for i in range(n):
        v = math.sin(2 * math.pi * freq * i / SR)
        v += 0.4 * math.sin(2 * math.pi * freq * 2 * i / SR) * e[i]
        out.append(v * e[i] * amp)
    return out


def make_kitchen_radio():
    """The kitchen radio: a slow, warm progression — Cmaj7 · Am7 · Fmaj7 ·
    G7 — with a music-box melody over it, voiced through a small speaker.
    Loopable."""
    chord_dur = 4.0
    chords = [
        [60, 64, 67, 71],   # Cmaj7
        [57, 60, 64, 67],   # Am7
        [53, 57, 60, 64],   # Fmaj7
        [55, 59, 62, 65],   # G7
    ]
    melodies = [
        [(0.5, 79), (1.6, 76), (2.6, 72)],
        [(0.4, 76), (1.5, 72), (2.8, 69)],
        [(0.5, 72), (1.4, 76), (2.4, 81)],
        [(0.6, 79), (1.8, 74), (2.7, 71)],
    ]
    total = chord_dur * len(chords)
    s = silence(total)
    for ci, chord in enumerate(chords):
        t0 = ci * chord_dur
        for m in chord:
            mix(s, pad_note(midi(m) / 2, chord_dur + 0.6, 0.05), t0)
        for (beat, m) in melodies[ci]:
            mix(s, pluck_note(midi(m), 1.4, 0.075), t0 + beat)
    # Small-speaker voicing + a whisper of dust
    s = lowpass(s, 1600)
    for i in range(0, len(s), SR // 3):
        if random.random() < 0.25:
            e = random.uniform(0.008, 0.02)
            for j in range(min(40, len(s) - i)):
                s[i + j] += random.uniform(-1, 1) * e * (1 - j / 40)
    # Seamless loop: crossfade tail into head
    n = len(s)
    xf = int(SR * 0.6)
    for i in range(xf):
        t = i / xf
        s[n - xf + i] = s[n - xf + i] * (1 - t) + s[i] * t
    return s


def make_clink():
    """Ceramic mug tap."""
    s = silence(0.18)
    mix(s, gain(ping(2450, 0.1, 0.02), 0.7), 0.0)
    mix(s, gain(ping(3600, 0.06, 0.01), 0.3), 0.0)
    mix(s, gain(burst(0.02, 900, 3200, 0.006), 0.4), 0.0)
    return s


def make_jar_rattle():
    """Cookie jar lid dancing on the rim."""
    s = silence(0.5)
    t = 0.0
    for i in range(4):
        mix(s, gain(ping(1750 + i * 90, 0.06, 0.012), 0.55 - i * 0.08), t)
        mix(s, gain(burst(0.02, 700, 2400, 0.006), 0.3), t)
        t += 0.09 + i * 0.02
    mix(s, gain(ping(2300, 0.08, 0.02), 0.35), t)
    return s


def make_book_thump():
    """A book falling back against its neighbors."""
    s = silence(0.22)
    mix(s, gain(ping(120, 0.1, 0.03), 1.0), 0.0)
    mix(s, gain(burst(0.06, 100, 600, 0.02), 0.8), 0.0)
    mix(s, gain(burst(0.08, 500, 1800, 0.03), 0.25), 0.05)
    return s


def make_book_open():
    """Picking a booklet up off the fridge and opening it: a soft slide of
    paper against enamel, a gentle cover lift, then one page settling."""
    s = silence(0.85)
    # the slide off the fridge top: broadband hiss swept quiet-to-present
    slide = bandpass(noise(0.22), 900, 3200)
    n = len(slide)
    slide = [v * math.sin(math.pi * i / n) ** 1.4 for i, v in enumerate(slide)]
    mix(s, gain(slide, 0.5), 0.0)
    # the cover coming up: a low soft flex, felt more than heard
    mix(s, gain(ping(160, 0.09, 0.05), 0.5), 0.24)
    mix(s, gain(burst(0.05, 250, 1200, 0.03), 0.35), 0.24)
    # one page turning and settling
    page = bandpass(noise(0.16), 1400, 5200)
    n2 = len(page)
    page = [v * math.sin(math.pi * min(1, i / n2 * 1.1)) ** 2 for i, v in enumerate(page)]
    mix(s, gain(page, 0.42), 0.5)
    mix(s, gain(click(0.68, 900), 0.5), 0.66)
    return s


def make_foil_tear():
    """Foil giving way, the SATISFYING kind: a soft notch-pop, then a
    rounded crinkle that swells across three gentle pulls. Mid-band and
    smooth — no hissy top end, no startle."""
    dur = 0.65
    n = int(SR * dur)
    base = bandpass(noise(dur), 900, 4200)
    out = []
    for i in range(n):
        p = i / n
        # crinkle: micro-bursts, but the "off" floor is high enough that
        # the texture reads as paper-soft rather than static
        crinkle = 1.0 if (i * 7919) % 97 < (30 + 40 * p) else 0.45
        # three pulls, wide and gentle — a swell, not a jerk
        pull = 1.0 + 0.35 * math.exp(-((p % 0.34 - 0.1) / 0.11) ** 2)
        env = math.sin(math.pi * min(1, p * 1.05)) ** 1.2
        out.append(base[i] * crinkle * pull * env)
    # the notch giving way: a soft, rounded pop
    snap = bandpass(noise(0.025), 1200, 3800)
    for i, v in enumerate(snap):
        out[i] += v * (1 - i / len(snap)) * 0.55
    return out


def make_slosh():
    """Developer swirling in the tray: low water-noise undulating through
    two gentle glugs."""
    dur = 0.55
    n = int(SR * dur)
    base = bandpass(noise(dur), 180, 950)
    out = []
    for i in range(n):
        p = i / n
        # the swirl: two slow amplitude waves chasing each other
        swirl = 0.55 + 0.45 * math.sin(2 * math.pi * (p * 2.2 + 0.2))
        glug = 1.0 + 0.8 * math.exp(-((p - 0.32) / 0.05) ** 2) \
                   + 0.6 * math.exp(-((p - 0.68) / 0.06) ** 2)
        env = math.sin(math.pi * min(1, p * 1.08)) ** 0.9
        out.append(base[i] * swirl * glug * env)
    return out


def make_wind_soft():
    """The faintest breath of air through the darkroom — barely there."""
    dur = 1.3
    n = int(SR * dur)
    base = bandpass(noise(dur), 260, 900)
    out = []
    for i in range(n):
        p = i / n
        swell = math.sin(math.pi * p) ** 1.6 * (0.7 + 0.3 * math.sin(2 * math.pi * p * 1.7))
        out.append(base[i] * swell)
    return out


def make_clock_tick():
    """Tick, tock."""
    s = silence(0.5)
    mix(s, click(0.5, 2100), 0.0)
    mix(s, click(0.42, 1600), 0.33)
    return s


def make_rustle():
    """Leaves murmuring, soft as a curtain."""
    dur = 0.55
    n = int(SR * dur)
    base = bandpass(noise(dur), 700, 2200)
    out = []
    for i in range(n):
        p2 = i / n
        am = 0.65 + 0.35 * math.sin(2 * math.pi * 7 * p2)
        out.append(base[i] * am * math.sin(math.pi * min(1, p2 * 1.05)) ** 1.6)
    return out


def make_dog_pant():
    """A happy dog, up close: soft fur ruffle, then two warm breaths."""
    s = silence(1.05)
    # Fur under a hand
    fur = bandpass(noise(0.3), 300, 1400)
    shaped = []
    for i, v in enumerate(fur):
        p2 = i / len(fur)
        shaped.append(v * math.sin(math.pi * min(1, p2 * 1.1)) ** 1.4)
    mix(s, gain(shaped, 0.4), 0.0)
    # Two breaths: hah... hah...
    for k, t0 in enumerate([0.34, 0.68]):
        breath = bandpass(noise(0.26), 250, 1100)
        shaped = []
        for i, v in enumerate(breath):
            p2 = i / len(breath)
            env = math.sin(math.pi * min(1, p2 * 1.05)) ** 1.8
            shaped.append(v * env)
        mix(s, gain(shaped, 0.55 - k * 0.1), t0)
    return s


def make_dog_jingle():
    """Collar tags shimmering as the dog trots."""
    s = silence(0.4)
    t = 0.0
    for i in range(3):
        f = [4100, 4900, 4400][i]
        mix(s, gain(ping(f, 0.09, 0.02), 0.4), t)
        mix(s, gain(ping(f * 1.34, 0.06, 0.012), 0.2), t)
        t += 0.08
    return s


def make_gears():
    """Clock winding: a flurry of escapement ticks that races up and eases
    back down, over a soft gear-train whir."""
    dur = 1.4
    s = silence(dur)
    t = 0.06
    step = 0.14
    # accelerate…
    for i in range(5):
        mix(s, click(0.4 + i * 0.05, 2000 + i * 150), t)
        t += step
        step *= 0.72
    # …spin…
    for _ in range(6):
        mix(s, click(0.6, 2600), t)
        t += step
    # …and ease down
    for i in range(4):
        step *= 1.5
        mix(s, click(0.55 - i * 0.09, 2400 - i * 200), t)
        t += step
    whir = gain(bandpass(noise(dur - 0.1), 800, 2200), 0.07)
    am = [whir[i] * (0.6 + 0.4 * math.sin(2 * math.pi * 30 * i / SR)) for i in range(len(whir))]
    mix(s, am, 0.05)
    mix(s, gain(ping(160, 0.08, 0.025), 0.5), dur - 0.12)   # settles home
    return s


def make_cat_meow():
    """A polite little meow: rise, hold, fall, with a touch of vibrato."""
    dur = 0.42
    n = int(SR * dur)
    out = []
    for i in range(n):
        p2 = i / n
        if p2 < 0.35:
            f = 520 + (p2 / 0.35) * 300
        else:
            f = 820 - ((p2 - 0.35) / 0.65) * 380
        f *= 1 + 0.02 * math.sin(2 * math.pi * 26 * p2 * dur)
        env = math.sin(math.pi * min(1, p2 * 1.12)) ** 1.2
        ph = 2 * math.pi * f * i / SR
        v = math.sin(ph) + 0.28 * math.sin(ph * 2) + 0.08 * math.sin(ph * 3.1)
        v += random.uniform(-1, 1) * 0.18                   # breath
        out.append(v * env)
    return out


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "Revela/Resources/Sounds"
    os.makedirs(out, exist_ok=True)
    write_wav(f"{out}/shutter.wav", make_shutter(), peak=0.62)
    write_wav(f"{out}/wind_tick.wav", make_wind_tick(), peak=0.3)
    write_wav(f"{out}/wind_throw.wav", make_wind_throw(), peak=0.5)
    write_wav(f"{out}/film_load.wav", make_film_load(), peak=0.6)
    write_wav(f"{out}/rewind_short.wav", make_rewind(dur=0.8), peak=0.4)
    write_wav(f"{out}/rewind_med.wav", make_rewind(dur=1.6), peak=0.4)
    write_wav(f"{out}/rewind_long.wav", make_rewind(dur=2.6), peak=0.4)
    write_wav(f"{out}/fan_hum.wav", make_fan_hum(), peak=0.3)
    write_wav(f"{out}/kachunk.wav", make_kachunk(), peak=0.55)
    write_wav(f"{out}/stamp.wav", make_stamp(), peak=0.55)
    write_wav(f"{out}/mail_whoosh.wav", make_mail_whoosh(), peak=0.4)
    write_wav(f"{out}/cine_run.wav", make_cine_run(), peak=0.35)
    write_wav(f"{out}/kitchen_radio.wav", make_kitchen_radio(), peak=0.5)
    write_wav(f"{out}/clink.wav", make_clink(), peak=0.4)
    write_wav(f"{out}/jar_rattle.wav", make_jar_rattle(), peak=0.4)
    write_wav(f"{out}/book_thump.wav", make_book_thump(), peak=0.5)
    write_wav(f"{out}/book_open.wav", make_book_open(), peak=0.4)
    write_wav(f"{out}/foil_tear.wav", make_foil_tear(), peak=0.35)
    write_wav(f"{out}/clock_tick.wav", make_clock_tick(), peak=0.32)
    write_wav(f"{out}/slosh.wav", make_slosh(), peak=0.34)
    write_wav(f"{out}/wind_soft.wav", make_wind_soft(), peak=0.12)
    write_wav(f"{out}/rustle.wav", make_rustle(), peak=0.17)
    write_wav(f"{out}/dog_pant.wav", make_dog_pant(), peak=0.34)
    write_wav(f"{out}/dog_jingle.wav", make_dog_jingle(), peak=0.3)
    write_wav(f"{out}/gears.wav", make_gears(), peak=0.4)
    write_wav(f"{out}/cat_meow.wav", make_cat_meow(), peak=0.34)
    write_wav(f"{out}/fridge_open.wav", make_fridge_open(), peak=0.55)
    write_wav(f"{out}/fridge_close.wav", make_fridge_close(), peak=0.6)
    write_wav(f"{out}/photo_flip.wav", make_photo_flip(), peak=0.2)
    write_wav(f"{out}/envelope.wav", make_envelope(), peak=0.42)
    write_wav(f"{out}/box_open.wav", make_box_open(), peak=0.42)


if __name__ == "__main__":
    main()
