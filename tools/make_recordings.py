"""Cuts the game's recorded sounds out of three free libraries, all released as CC0 1.0.

  FFL  The Free Firearm Sound Effects Library, Still North Media
       https://archive.org/details/the-free-firearm-sound-effects-library-by-still-north-media
  RED  The Red Library, from the USC Cinema and Sunset Editorial collections
       https://archive.org/details/Red_Library_Explosions and its sister pages
  SSE  The SSE Library, from the same collections, for the crashes, wind and birds
       https://archive.org/details/SSE_Library_METAL and its pages VEHICLES, DESTRUCTION, GLASS, WIND, BIRDS and CHAINS

They are too large to keep here. Download the files named below into one folder, in any
subfolders, then run: python3 tools/make_recordings.py <folder>   (needs numpy and scipy)
Run tools/make_audio.py first if the generated sounds are missing: it makes those with no recording.
A name with a number at the end is a take; Sfx.take picks between them.
"""
import os
import sys
import warnings
import wave
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, resample_poly, sosfilt

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "audio"
warnings.simplefilter("ignore", wavfile.WavFileWarning)
rng = np.random.default_rng(5)
_files, _loaded = {}, {}


def source(name):
    """A whole recording at the game's sample rate, one column for each microphone."""
    if name not in _loaded:
        rate, x = wavfile.read(_files[name])
        x = x.astype(np.float32) / (2 ** 31 if x.dtype == np.int32 else 2 ** 15)
        x = x.reshape(len(x), -1)
        g = np.gcd(SR, rate)
        _loaded[name] = resample_poly(x, SR // g, rate // g, axis=0) if rate != SR else x
    return _loaded[name]


def cut(name, at, long, mic=None, pitch=1.0):
    """A piece of a recording. `mic` 0 or 1, or the louder of the two. A lower pitch is also slower."""
    x = source(name)[int(at * SR):int((at + long * pitch) * SR)]
    x = x[:, np.abs(x).max(0).argmax() if mic is None else mic].astype(float)
    if pitch != 1.0:
        x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x)
    return x


def onset(name, near, lead=.002, mic=None):
    """The moment a sound begins, looked for from just before to just after `near`."""
    start = max(0, near - .06)
    x = np.abs(cut(name, start, .16, mic))
    return max(0, start + np.argmax(x > x.max() * .2) / SR - lead)


def band(x, lo=None, hi=None, order=2):
    if lo:
        x = sosfilt(butter(order, lo, "highpass", fs=SR, output="sos"), x)
    if hi:
        x = sosfilt(butter(order, hi, "lowpass", fs=SR, output="sos"), x)
    return x


def fade(x, out=.03, into=.001):
    x = x.copy()
    a, b = int(into * SR), min(len(x), int(out * SR))
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return x


def dense(x, amount=.45, most=16.0):
    """Lifts the quiet part of a sound towards the loud part. A real shot is a spike a
    thousandth of a second long; without this it is a tick on headphones."""
    step = 32
    level = np.abs(np.pad(x, (0, -len(x) % step))).reshape(-1, step).max(1)
    fall = np.exp(-step / (.05 * SR))
    env, e = np.empty(len(level)), 0.0
    for i, v in enumerate(level):
        e = max(v, e * fall)
        env[i] = e
    env = np.interp(np.arange(len(x)) / step, np.arange(len(env)) + .5, env)
    env /= env.max()
    return x * np.minimum(np.maximum(env, 1e-5) ** -amount, 10 ** (most / 20))


def mix(*layers):
    """Layers as (sound, gain, seconds late), each first brought to the same peak."""
    long = max(len(x) + int(late * SR) for x, _, late in layers)
    y = np.zeros(long)
    for x, gain, late in layers:
        k = int(late * SR)
        y[k:k + len(x)] += x / np.abs(x).max() * gain
    return y


def loop(x, over=.5):
    """Laps the end over the beginning, so that it goes round without a seam."""
    k = int(over * SR)
    s = np.sin(np.linspace(0, np.pi / 2, k))
    y = x[k:].copy()
    y[-k:] = y[-k:] * s[::-1] + x[:k] * s
    return y


def loudness(x):
    """How loud the loudest fifth of a second is, in dB, weighed roughly as an ear does."""
    y = band(x, 60) + .6 * band(x, 1500, order=1)
    k = min(len(y), int(.2 * SR))
    power = np.convolve(y * y, np.ones(k) / k, "valid")[::64]
    return 10 * np.log10(power.max() + 1e-12)


def save(name, x, loud, tail=.03, into=.001):
    """Writes a sound at a given loudness. Peaks that would not fit are rounded off."""
    x = fade(x, tail, into) if tail else x
    x = x / np.abs(x).max()
    gain = 10 ** ((loud - loudness(x)) / 20)
    for _ in range(12):  # rounding the peaks takes a little loudness away
        y = np.tanh(x * gain) if gain > .9 else x * gain
        gain *= 10 ** ((loud - loudness(y)) / 40)
    y = y * min(1.0, .97 / np.abs(y).max())
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())
    made.append(name)
    print(f"{name:18s} {len(y) / SR:5.2f} s   {loudness(y):6.1f} dB   peak {np.abs(y).max():.2f}   driven {20 * np.log10(gain):5.1f} dB")


made = []

# ---- Guns: which recording stands for which gun in the game is in Sfx.VOICES. -------------

SHOTS = {  # name: loudness, seconds, [(recording, where, microphone, pitch)]
    "shot_556": (-11.5, 1.0, [("D_32P", .70, 0, 1), ("D_32P", 5.64, 1, 1), ("D_32P", .70, 1, 1), ("D_32P", 5.64, 0, 1)]),       # AR-15
    "shot_ak": (-11.0, 1.1, [("C_28P", t, i % 2, 1) for i, t in enumerate((.61, 3.25, 6.02, 9.15))]),                            # AK-47
    "shot_308": (-10.5, 1.3, [("W_29P", .57, 0, 1), ("W_29P", 5.67, 1, 1), ("E_25P", .53, 0, 1), ("E_25P", 4.03, 1, 1)]),        # Tikka T3 and Arisaka, .30-06
    "shot_54r": (-10.5, 1.4, [("M_21P", t, i % 2, 1) for i, t in enumerate((1.03, 5.02, 9.15, 14.13))]),                         # Mosin, the Dragunov's round
    "shot_9mm": (-12.5, .8, [("X_39P", t, i % 2, 1) for i, t in enumerate((1.41, 6.45, 10.66))]),                                # Walther PPQ
    "shot_smg": (-12.5, .8, [("G_31P", t, i % 2, 1) for i, t in enumerate((.31, 3.50, 6.72))]),                                  # Carl Gustav M45
    "shot_mag": (-11.0, 1.1, [("A_42P", .94, 0, .86), ("A_42P", 5.00, 1, .86)]),                                                 # 1911 .45, lowered
    "shot_12": (-10.0, 1.3, [("H_21P", .46, 0, 1), ("H_21P", 3.08, 1, 1), ("K_22P", .84, 0, 1), ("K_22P", 7.45, 1, 1)]),         # Charles Daly and Winchester 12
    "shot_benelli": (-10.0, 1.2, [("O_21P", .43, 0, 1), ("O_21P", 3.46, 1, 1)]),                                                 # Benelli Nova
}


def guns():
    for name, (loud, long, takes) in SHOTS.items():
        for i, (rec, at, mic, pitch) in enumerate(takes):
            x = cut(rec, onset(rec, at, mic=mic), long, mic, pitch)
            save(f"{name}_{i}", dense(band(x, 35), .6, 24), loud, long * .35)
    # No .50 rifle in the library: a Mosin lowered by a third, with a shotgun's low end under it.
    for i, (at, low) in enumerate(((1.03, .46), (9.15, 3.08))):
        top = cut("M_21P", onset("M_21P", at, mic=0), 1.9, 0, .68)
        under = band(cut("H_21P", onset("H_21P", low, mic=i), 1.9, i, .6), hi=400)
        save(f"shot_50_{i}", dense(mix((top, 1, 0), (under, .8, 0)), .65, 26), -8.5, .8)
    # A suppressor takes the crack and most of the boom, and leaves the bolt.
    for i, (at, mic) in enumerate(((.95, 0), (4.96, 1), (.95, 1))):
        gas = band(cut("T_27P", onset("T_27P", at, mic=mic), .4, mic), 180, 2400)
        bolt = cut("D_12", onset("D_12", .33, mic=mic), .2, mic)
        save(f"shot_quiet_{i}", mix((dense(gas, .3) * np.exp(-np.arange(len(gas)) / SR * 14), 1, 0), (bolt, .3, .012)), -21.5, .1)
    # Shots recorded from further off, as heard across the map, with the top lost on the way.
    for i, (rec, at) in enumerate((("C_31P", .34), ("D_24P", .55), ("M_26P", 1.14))):
        save(f"shot_far_{i}", dense(band(cut(rec, onset(rec, at), 2.0), 60, 1400), .4), -12.5, .9)
    # What comes back after the shot: outdoors as recorded, and in a small hard room made for it.
    for i, (rec, at) in enumerate((("U_19P", 2.61), ("M_26P", 6.10), ("C_31P", 4.40))):
        k = np.arange(int(2.0 * SR)) / SR
        x = cut(rec, onset(rec, at) + .07, 2.0)
        save(f"echo_out_{i}", dense(band(x, 90, 3500), .35) * np.minimum(1, k / .03)[:len(x)], -15.0, 1.0, .02)
    k = np.arange(int(.6 * SR)) / SR
    room = band(rng.standard_normal(len(k)), 200, 5000) * np.exp(-k * 11) * np.minimum(1, k / .008)
    save("echo_in", dense(fftconvolve(cut("D_32P", onset("D_32P", .70), .25), room)[:int(.7 * SR)], .2), -14.0, .3, .004)


# ---- Working the guns. Sounds begin a hundredth of a second in, so they meet the picture. --

HANDLING = {  # name: loudness, seconds, recording, where, seconds before it
    "mag_out": (-23, .35, "D_3", 1.46, .02), "mag_in": (-19, .32, "D_4", 1.26, .01), "rack": (-18, .45, "D_14", .55, .02),
    "mag_out_ak": (-21, .35, "C_11", .30, .02), "mag_in_ak": (-19, .35, "C_10", .30, .02), "rack_ak": (-18, .50, "C_14", .37, .02),
    "mag_out_smg": (-21, .35, "G_9", .47, .02), "mag_in_smg": (-19, .35, "G_8", .53, .02), "rack_smg": (-18, .45, "G_10", .28, .02),
    "mag_out_pistol": (-22, .30, "X_3", .82, .02), "mag_in_pistol": (-19, .30, "X_4", .89, .01), "rack_pistol": (-18, .40, "A_26", .20, .02),
    # Only the part going forward again, for guns that stay open on an empty magazine.
    "close": (-18, .30, "D_13", .39, .01), "close_pistol": (-18, .30, "X_17", 1.17, .01),
    "pump_0": (-16, .55, "H_6", 1.34, .02), "pump_1": (-16, .55, "O_6", 1.12, .02), "pump_2": (-16, .55, "H_2", 1.01, .02),
    "shell_in_0": (-20, .28, "H_3", .92, .02), "shell_in_1": (-20, .28, "O_3", 1.55, .02), "shell_in_2": (-20, .28, "K_3", 4.12, .02),
    "dry_0": (-24, .15, "D_16", .38, .003), "dry_1": (-24, .15, "C_7", .34, .003), "dry_2": (-24, .15, "A_19", .70, .003),
    "action_0": (-19, .16, "D_12", .33, .002), "action_1": (-19, .16, "D_11", .42, .002),
    "action_heavy_0": (-17, .22, "U_4", 1.76, .002), "action_heavy_1": (-17, .22, "C_13", .21, .002),
}


def handling():
    for name, (loud, long, rec, at, lead) in HANDLING.items():
        save(name, dense(band(cut(rec, onset(rec, at, lead), long), 80), .2), loud, .08)
    # A bolt lifted, drawn, pushed home and turned down, at the moments FirstPersonView._pose_bolt shows.
    for i, (rec, times) in enumerate((("W_15", (.55, .84, 1.14, 1.34)), ("W_16", (.42, .69, .88, 1.17)))):
        parts = [(fade(cut(rec, onset(rec, t, .01), .17), .05) * g, shown) for t, shown, g in zip(times, (.0, .17, .36, .50), (.8, 1, 1, .8))]
        y = np.zeros(int(.75 * SR))
        for x, shown in parts:
            k = int(shown * SR)
            y[k:k + len(x)] += x
        save(f"bolt_{i}", dense(band(y, 80), .2), -18, .08)
    for i, at in enumerate((1.15, 2.92, 4.89)):
        save(f"switch_{i}", dense(band(cut("R28-36", at - .03, .5), 100), .2), -20.5, .12, .01)
    for i, (rec, at) in enumerate((("C_6", .36), ("A_31", 1.17))):
        save(f"pin_{i}", band(cut(rec, onset(rec, at, .01), .25), 500), -23, .08)


# ---- Steps. Every step in a recording is found, and the most typical ones are kept. --------

STEPS = {"step": ("R27-45", -20.3), "step_dirt": ("R19-19", -20.0), "step_metal": ("R11-41", -19.0), "step_wood": ("R10-09", -21.0)}


def strikes(name, apart=.3):
    x = np.abs(cut(name, 0, 1e4))
    h = SR // 200
    r = x[:len(x) // h * h].reshape(-1, h).max(1)
    found, i = [], 0
    while i < len(r) - 60:
        if r[i] > r.max() * .18 and r[i] > 2.2 * np.median(r[max(0, i - 8):i + 1]):
            found.append(i / 200)
            i += int(apart * 200)
        i += 1
    return found


def steps(count=6):
    for name, (rec, loud) in STEPS.items():
        all_of = [cut(rec, onset(rec, t, .008), .30) for t in strikes(rec) if t > .1]
        levels = np.array([loudness(x) for x in all_of])
        color = np.array([np.log(np.abs(np.fft.rfft(x, 16384)).reshape(-1)[:8192].reshape(32, -1).mean(1) + 1e-9) for x in all_of])
        color -= color.mean(1, keepdims=True)
        odd = np.abs(levels - np.median(levels)) / 3 + np.abs(color - np.median(color, 0)).mean(1)
        for i, k in enumerate(np.sort(np.argsort(odd)[:count])):
            save(f"{name}_{i}", band(all_of[k], 60), loud, .2, .003)  # a long fade, so that no hiss of the old film is heard


# ---- Water. A leg pushed through it is a splash slowed down, without the spray on top. ---------

def water():
    for i, at in enumerate((4.62, 6.72, 7.82, 10.50, 11.66, 14.12)):
        at = onset("R23-10", at, .05)
        x = band(cut("R23-10", at, .5, None, .72), 90, 4200)
        save(f"step_water_{i}", dense(x, .3), -18.5, .25, .02)
    for i, (rec, at) in enumerate((("R18-22", 1.44), ("R18-22", 5.30), ("R23-15", 8.90))):
        save(f"splash_{i}", dense(band(cut(rec, onset(rec, at, .01), .8, None, .85), 70, 7000), .3), -16.0, .4, .005)


# ---- Hits, bodies, blasts, aircraft, wind and fire. ----------------------------------------

def one(name, rec, at, long, loud, lo=50, tail=.12, lift=.2, pitch=1.0, lead=.003):
    save(name, dense(band(cut(rec, onset(rec, at, lead), long, None, pitch), lo), lift), loud, tail)


def world():
    crack = lambda i: band(cut("K_22P", onset("K_22P", (.84, 7.45, 7.45)[i], mic=i % 2), .09, i % 2), 2500)
    for i, at in enumerate((.23, 2.25, 3.56)):  # stone and concrete: a hit with debris, and the bullet's own snap
        x = band(cut("R15-18", onset("R15-18", at), .5), 200)
        save(f"impact_hard_{i}", dense(mix((x, 1, 0), (fade(crack(i), .04), .7, 0)), .2), -21.5, .25)
    for i, at in enumerate((15.04, 6.42, 10.02, 17.38)):
        x = band(cut("R19-46", onset("R19-46", at), .5), 300)
        if i == 3:  # now and then one flies off
            x = mix((x, 1, 0), (band(cut("R18-10", .47, .8), 600), .45, .02))
        save(f"impact_metal_{i}", dense(x, .1), -19, .25)
    for i, at in enumerate((1.26, 11.62, 8.02)):
        one(f"impact_wood_{i}", "R27-18", at, .35, -19.6, 120)
    for i, at in enumerate((1.31, 6.42, 10.62)):
        one(f"impact_dirt_{i}", "R28-56", at, .35, -20)
    for i, at in enumerate((3.15, 4.97, 8.74)):
        one(f"impact_body_{i}", "R15-20", at, .3, -20.5)
    for i, at in enumerate((10.73, 12.54)):
        one(f"hurt_{i}", "R15-20", at, .3, -16, pitch=.85)
    for i, at in enumerate((.79, 3.12, 5.51)):
        one(f"melee_hit_{i}", "R19-27", at, .35, -17)
    one("land_0", "R09-81", .64, .35, -20)
    one("land_1", "R15-19", 1.96, .35, -20)
    for i, at in enumerate((6.58, 11.56)):
        one(f"slide_{i}", "R10-10", at, .65, -16, 120, .3, .3)
    for i, at in enumerate((.59, 6.08, 9.05)):
        one(f"jump_{i}", "R26-10", at, .3, -21.5, 150)
        one(f"throw_{i}", "R26-10", at + 1.2 if i else 2.44, .35, -17, 150)
    for i, at in enumerate((4.7, 8.51)):
        one(f"swing_{i}", "R24-18", at, .35, -18.4, 120, lead=.05)
    for i, at in enumerate((.47, 1.86, 3.50)):
        one(f"grenade_bounce_{i}", "R27-39", at, .22, -20, 300)
    for i, (rec, at, long) in enumerate((("R30-06", 3.17, 2.9), ("R30-07", 4.22, 2.1), ("R28-38", 2.22, 3.0))):
        x = band(cut(rec, onset(rec, at), long), 28)
        blast = dense(cut("K_22P", onset("K_22P", (.84, 7.45, .84)[i]), .6, None, .55), .4)
        save(f"explosion_{i}", dense(mix((x, 1, .004), (band(x, hi=110), .8, .004), (blast, .8, 0)), .25), -6.0, 1.0)
    # The jet is over the listener 1.9 s in, as AirView flies it.
    x = cut("R03-01", 3.6, 5.2)
    k = np.arange(len(x)) / SR
    save("jet", dense(band(x, 40), .2) * (np.exp(-((k - 1.9) / .7) ** 2) * (k < 1.9) + (k >= 1.9) * np.exp(-(k - 1.9) * .8)), -6.5, .6)
    x = cut("R12-27", 9.6, 1.6)
    late = np.linspace(0, 1, int(1.5 * SR))  # falls in pitch and swells as it comes down
    x = np.interp(np.cumsum(1.15 - .35 * late), np.arange(len(x)), x, right=0)
    save("incoming", band(x, 300) * (.05 + late ** 1.6), -8.5, .02)
    save("rotor", loop(band(cut("R03-02", 12.0, 4.4), 35), .4), -17, 0)
    save("fire", loop(dense(band(cut("R09-66", 6.0, 8.6), 50), .1), .6), -18, 0)
    save("ambience", loop(band(cut("R22-11", 14.0, 17.0), 60), 1.0), -20, 0)


def storm():
    """For the cargo ship. The steady part of the rain, and thunder from its first moment on."""
    save("rain", loop(mix((band(cut("R30-25", 6.0, 16.0), 90, 9000), 1, 0), (band(cut("R23-35", 10.0, 16.0), 60, 5000), .5, 0)), 1.5), -20, 0)
    for i, (rec, long, after) in enumerate((("R22-13", 6.5, 13.0), ("R30-28", 6.0, 0), ("R30-29", 3.6, 0), ("R30-30", 6.5, 0))):
        at = strike(rec, after)
        x = band(cut(rec, at, long), 28)
        k = np.arange(len(x)) / SR
        save(f"thunder_{i}", dense(x * np.exp(-np.maximum(k - 1.5, 0) * .45), .5), -6.5, 1.5, .02)


def strike(rec, after):
    """Where a clap of thunder first gets loud, from `after` seconds on."""
    x = np.abs(source(rec)).max(1)[int(after * SR):int((after + 5) * SR)]
    k = int(.05 * SR)
    level = np.sqrt(np.convolve(x * x, np.ones(k) / k, "same"))
    return max(0, np.argmax(level > level.max() * .3) / SR - .08) + after


# ---- The rocket launcher. No free recording of one being fired was found: a shotgun lowered by
# half and a blast stand for the charge, and a real rocket going away for the motor. -----------

def launcher():
    for i, (away, at, boom) in enumerate((("R19-41", .25, 3.17), ("R19-38", 2.45, 9.74))):
        charge = dense(cut("R11-48", onset("R11-48", .24), 1.0, None, (.55, .60)[i]), .4)
        low = band(cut("R30-06", onset("R30-06", boom), 1.2), 30, 260)
        motor = band(cut(away, at, 2.0), 90)
        k = np.arange(len(motor)) / SR
        motor *= np.minimum(1, k / .06) * np.exp(-k * 1.6)
        save(f"launch_{i}", dense(mix((fade(charge, .85), 1, 0), (fade(low, .9), .7, 0), (motor, .55, .07)), .3), -8.5, .8)
    save("rocket", loop(dense(band(cut("R19-38", 1.9, 1.7), 90), .1), .4), -14, 0)
    # Slid down the tube, and home at the moment FirstPersonView._pose_rocket shows.
    slide = band(cut("R28-36", 9.3, .5), 250, 5000)
    slide *= np.linspace(.4, 1, len(slide))
    home = cut("R12-32", onset("R12-32", 6.22, .004), .3)
    save("rocket_in", dense(mix((fade(slide, .1, .05), .3, 0), (home, 1, .46)), .2), -18, .1)


# ---- The train in Nightjar Junction: RED's Trains page, and Bells, Horns, Whistles for the crossing. --

def train():
    # Six strokes, .565 s apart, before anything else is heard in the recording.
    save("train_bell", loop(band(cut("R04-63", .57, 6 * .565 + .12), 900), .12), -15, 0)
    save("train_horn", band(cut("R20-24", 10.02, 1.95), 90), -7, .25, .02)
    save("train_wheels", loop(dense(band(cut("R16-20", 3.0, 13.0), 60), .15), 1.0), -11, 0)
    save("train_engine", loop(band(cut("R29-12", 2.0, 9.0, None, .72), 35, 900), .8), -11, 0)


# ---- Jeeps running into things: SSE, whose recordings are named here by what they are called. ---------

def named(words):
    """The key of the one recording with these words in its name."""
    return next(k for k in _files if words in k)


def crashes():
    hood, sand = named("Man falling on car hood"), "R28-56"
    for i, (at, low) in enumerate(((6.2, 6.42), (10.3, 1.31), (13.4, 10.62), (31.6, 6.42))):  # someone on the hood, and the weight of them
        x = band(cut(hood, loudest(hood, at, .8), .75), 70)
        under = band(cut(sand, onset(sand, low), .4, None, .8), 40, 900)
        save(f"crash_body_{i}", dense(mix((x, 1, 0), (fade(under, .2), .9, .004)), .3), -13.0, .3)
    crunch = named("Car Crashes; four versions")
    for i, (words, at, long) in enumerate((("crashes into tree", 8.0, 1.9), ("hits lumber pile", 8.8, 2.0), ("crashes into tree", 8.9, 1.7))):
        rec = named(words)
        axe = cut("R27-18", onset("R27-18", (1.26, 11.62, 8.02)[i]), .5, None, .62)  # the crack of the trunk
        save(f"crash_wood_{i}", dense(mix((band(cut(rec, loudest(rec, at, .5), long), 45), 1, 0), (band(axe, 70), .8, .002)), .25), -9.0, .9)
    for i, (words, at, long) in enumerate((("Heavy short car crash", .3, 1.9), ("Big heavy car crash", .25, 1.9), ("Car crash; no motor sound", .3, 2.0))):
        rec = named(words)
        rubble = band(cut("R15-18", onset("R15-18", (.23, 2.25, 3.56)[i]), .5, None, .7), 150)
        save(f"crash_concrete_{i}", dense(mix((band(cut(rec, loudest(rec, at, .5), long), 45), 1, 0), (rubble, .45, .05)), .25), -8.5, .9)
    for i, (rec, at, long) in enumerate(((named("good metallic bump"), .3, 1.1), (crunch, 6.0, 1.7), (crunch, 12.0, 1.7))):
        save(f"crash_metal_{i}", dense(band(cut(rec, loudest(rec, at, .5), long), 45), .25), -9.5, .7)
    fender = named("sideswiping fender")
    for i, (rec, at, long) in enumerate(((fender, .2, .55), (fender, 1.25, .6), (named("crash metal sweetener"), .3, .7), (named("much crunching"), .45, .6))):
        save(f"crash_light_{i}", dense(band(cut(rec, loudest(rec, at, .3), long), 60), .2), -15.0, .3)
    for i, (rec, at, long) in enumerate((("R28-11", .9, 1.5), ("R28-11", 4.6, 1.4), ("R28-13", .45, 1.0))):
        save(f"glass_{i}", dense(band(cut(rec, loudest(rec, at, .4), long), 300), .2), -14.0, .5)
    for i, (words, at) in enumerate((("wooden fence", 4.4), ("hits three news stands", 2.2))):  # crates and stalls
        rec = named(words)
        save(f"crash_crate_{i}", dense(band(cut(rec, loudest(rec, at, .5), 1.2), 90), .2), -12.0, .6)
    rub = mix((band(cut("R16-42", 21.5, 5.0), 120), 1, 0), (band(cut(named("Sliding metal"), 9.4, .75), 500), .35, 1.2))[:int(4.9 * SR)]
    save("crash_scrape", loop(dense(rub, .3), .6), -14.0, 0)
    # The jeep's own engine, missing beats and knocking.
    with wave.open(str(OUT / "engine.wav")) as w:
        run = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0
        rate = w.getframerate()
    run = np.tile(resample_poly(run, SR // np.gcd(SR, rate), rate // np.gcd(SR, rate)), 12)[:int(3.6 * SR)]
    beat = np.repeat(np.where(rng.random(60) < .38, .22, 1.0), int(.06 * SR))[:len(run)]
    k = int(.012 * SR)
    beat = np.convolve(np.pad(beat, k, "edge"), np.ones(k) / k, "same")[k:-k]
    knock = np.zeros(len(run))
    tick = fade(band(cut("R19-46", onset("R19-46", 6.42), .09), 500), .07)
    for at in np.arange(.1, 3.3, .24):
        a = int((at + rng.uniform(-.03, .03)) * SR)
        knock[a:a + len(tick)] += tick * rng.uniform(.4, 1)
    save("engine_bad", loop(mix((run * beat, 1, 0), (knock, .5, 0)), .3), -14.0, 0)
    never = named("tries to start; never does")
    save("engine_dead", dense(band(cut(never, .1, 2.6), 90), .1), -17.0, .5, .02)


# ---- Gannet Island: what its ground sounds like, and the air over it. ------------------------------

def rustle(long, per_second, lo, hi):
    """Dry leaves: many tiny ticks, each a moment of hiss. No recording of them alone was to be had."""
    x = np.zeros(int(long * SR))
    k = int(.006 * SR)
    fall = np.exp(-np.arange(k) / (.0011 * SR))
    for at in rng.integers(0, len(x) - k, int(per_second * long)):
        x[at:at + k] += rng.normal(size=k) * fall * rng.pareto(2.5)
    return band(x, lo, hi)


def swell(long, rise, fall):
    t = np.arange(int(long * SR)) / SR
    return np.minimum(t / rise, 1) * np.exp(-np.maximum(t - rise, 0) / fall)


def typical(rec, count, lo=60, hi=None, long=.32):
    """The most usual of the steps in a recording."""
    all_of = [band(cut(rec, onset(rec, t, .008), long), lo, hi) for t in strikes(rec) if t > .1]
    levels = np.array([loudness(x) for x in all_of])
    return [all_of[k] for k in np.sort(np.argsort(np.abs(levels - np.median(levels)))[:count])]


def island():
    for i, x in enumerate(typical("R11-03", 6, 90, None, .34)):
        save(f"step_gravel_{i}", x, -20.0, .2, .003)
    for i, x in enumerate(typical("R25-21", 6, 60, 2600, .36)):  # what is above is the bridle
        save(f"step_mud_{i}", dense(x, .15), -20.0, .2, .004)
    soft = typical("R11-11", 6, 50, 900, .3)
    dry = typical("R10-18", 6, 700, 9000, .3)
    for i in range(6):  # a soft thud, and blades brushed aside or needles and twigs giving way
        long = len(soft[i]) / SR
        brush = band(rng.normal(size=len(soft[i])), 1300, 6500) * swell(long, .05, .07)
        save(f"step_grass_{i}", mix((soft[i], 1, 0), (dry[i], .35, 0), (brush, .22, .01)), -20.0, .2, .003)
        crisp = rustle(long, 260, 900, 7500) * swell(long, .03, .08)
        save(f"step_leaves_{i}", mix((soft[i], .8, 0), (crisp, .75, .004), (dry[i], .3, 0)), -20.0, .2, .003)
    for i, hard in enumerate(typical("R11-01", 3, 250, None, .4)):  # small stones thrown about
        x = mix((hard, 1, 0), (rustle(.4, 180, 1200, 8000) * swell(.4, .01, .09), .5, .01))
        save(f"impact_gravel_{i}", dense(x, .2), -15.5, .25)
    # The air. Each goes round without a seam, and IslandAir decides how much of it is heard.
    save("air_open", loop(band(cut(named("prairie wind"), 20, 24), 60, 3000), 3.0), -20.0, 0)
    long = 21.0
    t = np.arange(int(long * SR)) / SR
    slow = np.interp(t, np.linspace(0, long, 30), rng.uniform(.45, 1.0, 30))
    leaves = band(rng.normal(size=len(t)), 450, 4200) * slow
    ticks = rustle(long, 700, 1500, 8000) * slow
    save("air_woods", loop(mix((leaves, 1, 0), (ticks, .35, 0), (band(cut("R22-15", 5, long), 80, 700), .5, 0)), 3.0), -20.0, 0)
    save("air_surf", loop(band(cut("R23-19", .2, 17.0), 50), 3.0), -20.0, 0)
    save("air_breakers", loop(band(cut("R23-14", .1, 16.8), 90), 3.0), -20.0, 0)
    # Neither gulls nor small birds of the north could be downloaded: an eagle and birds from an aviary stand in.
    eagle = named("Eagle squawks")
    for i, at in enumerate((10.2, 19.6, 23.9, 32.3, 38.2)):
        save(f"gull_stand_in_{i}", band(cut(eagle, at - .03, 1.0, None, 1.0 + .04 * i), 600), -20.0, .15, .02)
    raven = named("Raven scolding")
    for i, (at, long) in enumerate(((7.45, 1.2), (8.75, 1.25), (11.15, .55), (25.05, .6))):
        save(f"raven_{i}", band(cut(raven, at, long), 350), -20.0, .12, .02)
    aviary, wings = named("Screaming tropical"), named("Birds lightly flying")
    for i, (rec, at, long) in enumerate(((wings, 42.05, .36), (aviary, 55.35, 1.6), (aviary, 48.95, .75), (aviary, 62.45, .5))):
        save(f"bird_stand_in_{i}", band(cut(rec, at, long), 2600), -20.0, .1, .02)


def coast():
    """What stands in the wind on Gannet Island, and its beaches."""
    for i, (at, long) in enumerate(((3.0, 2.4), (17.5, 2.0), (33.0, 2.6), (52.0, 2.2))):
        save(f"creak_boat_{i}", dense(band(cut("R28-03", loudest("R28-03", at, 3.0) - .2, long), 90, 4500), .15), -20.0, .6, .15)
    steel = named("Steel girders wrench")
    for i, (at, long) in enumerate(((4.0, 1.9), (16.0, 2.2), (30.4, 1.5))):
        save(f"creak_crane_{i}", band(cut(steel, loudest(steel, at, 2.5) - .15, long, None, .62), 110, 2600), -20.0, .8, .15)
    for i, (at, long) in enumerate(((3.76, .5), (5.95, .9), (7.30, .95))):
        save(f"creak_sign_{i}", band(cut("R18-51", at, long), 350, 6000), -20.0, .15, .02)
    for i, at in enumerate((.65, 2.90, 3.75, 6.25)):
        save(f"shutter_{i}", band(cut("R09-14", onset("R09-14", at), .45), 90, 5000), -20.0, .2)
    for i, at in enumerate((13.75, 19.20, 21.55, 24.75)):  # deeper than it was, as a buoy's is a large one
        bell = band(cut("R25-20", onset("R25-20", at), 1.0, None, .52), 180, 5000)
        save(f"buoy_bell_{i}", bell * np.exp(-np.arange(len(bell)) / SR * 1.6), -20.0, .7)
    links = named("high metal clinks")
    for i, at in enumerate((5.10, 11.50, 18.40, 28.10)):  # a rope's shackle against a hollow pole
        x = band(cut(links, onset(links, at), .3), 1100)
        t = np.arange(int(.5 * SR)) / SR
        ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in ((905 + 9 * i, 11), (2210, 16), (3890, 24)))
        save(f"halyard_{i}", mix((x, .5, 0), (ring, 1, .001)), -20.0, .15)
    for i, at in enumerate((4.90, 6.05, 25.75, 29.75)):
        save(f"flap_{i}", band(cut("R26-10", onset("R26-10", at, .03), .5), 120, 5000), -20.0, .2, .02)
    save("lapping", loop(band(cut("R23-11", 5.8, 8.4), 90, 6000), 1.2), -20.0, 0)
    t = np.arange(int(2.0 * SR)) / SR  # a transformer: twice the 60 beats of its current, and what they make ring
    hum = sum(a * np.sin(2 * np.pi * f * t + f) for f, a in ((120, 1), (240, .55), (360, .35), (480, .16), (600, .12), (720, .05)))
    save("hum", hum, -24.0, 0)
    for i, at in enumerate((.02, 2.55, 9.65, 14.70)):  # someone pushing through a bush, or a bullet
        save(f"bush_{i}", band(cut("R22-38", at, (.75, .8, .7, .8)[i]), 300, 9000), -20.0, .3, .03)
    for i, x in enumerate(typical("R19-19", 6, 50, 1500, .34)):  # sand gives way, and runs back
        grit = band(rng.normal(size=len(x)), 2200, 8500) * swell(len(x) / SR, .05, .06)
        save(f"step_sand_{i}", mix((x, 1, 0), (grit, .22, .012)), -20.0, .2, .004)
    for i, at in enumerate((1.31, 6.42, 10.62)):
        x = band(cut("R28-56", onset("R28-56", at), .4), 60, 1800)
        spray = band(rng.normal(size=int(.4 * SR)), 1800, 8000) * swell(.4, .015, .07)
        save(f"impact_sand_{i}", mix((x, 1, 0), (spray, .4, .01)), -20.0, .2)


def loudest(name, near, within):
    """Where the hardest blow begins within so many seconds after a moment."""
    x = band(cut(name, near, within), 60)
    k = int(.01 * SR)
    level = np.sqrt(np.convolve(x * x, np.ones(k) / k, "same"))
    return max(0, near + np.argmax(level > level.max() * .5) / SR - .012)


if __name__ == "__main__":
    for path in Path(sys.argv[1]).rglob("*.wav"):
        key = path.stem.split("__")[-1]
        _files[key[:6] if key[0] == "R" and key[3:4] == "-" else key] = path
    part = {"guns": guns, "handling": handling, "steps": steps, "water": water, "world": world, "launcher": launcher, "train": train, "storm": storm, "crashes": crashes, "island": island, "coast": coast}
    for name in sys.argv[2:] or part:
        part[name]()
