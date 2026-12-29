"""Synthesises the sounds that are not recordings (original): the game's own signals, and a few with
no free recording. tools/make_recordings.py makes the rest. Run: python3 tools/make_audio.py"""
import copy
import os
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t(d):
    return np.arange(int(SR * d)) / SR


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    s = np.fft.rfft(x)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(s * g, len(x))


def nz(d, lo, hi):
    x = band(rng.standard_normal(int(SR * d)), lo, hi)
    return x / np.abs(x).max()


def save(name, x, peak=.9, fade=.01):
    x = np.asarray(x, float)
    if fade:
        k = int(SR * fade)
        x[-k:] *= np.linspace(1, 0, k)
    x = x / np.abs(x).max() * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(name)


a = t(.09)
save("hitmarker", (np.sin(2 * np.pi * 2100 * a) + .5 * nz(.09, 2000, 8000)) * np.exp(-a * 70), .5)
a = t(.2)
save("killmarker", (np.sin(2 * np.pi * 1250 * a) + .6 * np.sin(2 * np.pi * 1880 * a)) * np.exp(-a * 26), .55)
a = t(.25)
whiz = nz(.25, 1200, 6000) * np.exp(-((a - .07) / .035) ** 2)
save("whizz", whiz, .5)
a = t(.5)
save("level_up", sum(np.sin(2 * np.pi * f * np.maximum(a - s, 0)) * np.exp(-np.maximum(a - s, 0) * 11) * (a >= s) for f, s in ((660, 0), (990, .11))), .4)
# a thump under the player's own shots, felt more than heard
a = t(.28)
save("thump", np.sin(2 * np.pi * (46 * a + 3.2 * (1 - np.exp(-a * 26)))) * np.exp(-a * 17), .9)
# hits: a head shot rings higher than one to the body, and has its own kill sound
a = t(.16)
save("hit_head", (np.sin(2 * np.pi * 3150 * a) + .7 * np.sin(2 * np.pi * 4720 * a)) * np.exp(-a * 34) + .4 * nz(.16, 3000, 10000) * np.exp(-a * 130), .5)
d = .34; a = t(d); b = np.maximum(a - .07, 0)
save("kill_head", (np.sin(2 * np.pi * 1250 * a) + .5 * np.sin(2 * np.pi * 1880 * a)) * np.exp(-a * 26)
     + (np.sin(2 * np.pi * 3150 * b) + .5 * np.sin(2 * np.pi * 4720 * b)) * np.exp(-b * 20) * (a >= .07), .6)
for i in range(2):  # a shell case bouncing
    d = .42; a = t(d); x = np.zeros(len(a))
    for at, g in ((0, 1.), (.11 + .02 * i, .55), (.19 + .03 * i, .3), (.25 + .03 * i, .15)):
        b = np.maximum(a - at, 0)
        x += g * (np.sin(2 * np.pi * (5150 + 380 * i) * b) + .6 * np.sin(2 * np.pi * (7420 + 300 * i) * b)) * np.exp(-b * 55) * (a >= at)
    save(f"shell_{i}", x, .4)
d = .6; a = t(d); b = np.maximum(a - .17, 0)
save("heartbeat", np.sin(2 * np.pi * 52 * a) * np.exp(-a * 24) + .7 * np.sin(2 * np.pi * 46 * b) * np.exp(-b * 24) * (a >= .17), .8, .1)
# moving
d = .4; a = t(d)
save("thrust", (nz(d, 500, 6000) + .8 * nz(d, 60, 400)) * (1 - np.exp(-a * 90)) * np.exp(-a * 9), .7, .05)
# support earned by kills in a row
a = t(.9)
save("reward", sum(np.sin(2 * np.pi * f * np.maximum(a - s, 0)) * np.exp(-np.maximum(a - s, 0) * 7) * (a >= s) for f, s in ((523, 0), (784, .10), (1046, .20))), .45)
a = t(.5)
save("radar", np.sin(2 * np.pi * 1320 * a) * np.exp(-a * 13), .5, .05)
a = t(.55)
save("radio", (nz(.55, 500, 3000) * .5 + np.sin(2 * np.pi * 900 * a) * (a < .12)) * np.exp(-a * 5), .45)
a = t(1.2)
save("alarm", np.tanh(3 * np.sin(2 * np.pi * np.where((a * 5).astype(int) % 2, 620, 820) * a)) * np.exp(-a * 1.2), .4, .1)
# smoke and flash grenades: the can hissing, and ears ringing after a flash
d = 2.6; a = t(d)
save("smoke", nz(d, 1500, 9000) * (1 - np.exp(-a * 40)) * np.exp(-a * 1.5) + .8 * nz(d, 80, 500) * np.exp(-a * 9), .6, .4)
d = 3.2; a = t(d)
save("ring", (np.sin(2 * np.pi * 3900 * a) + .5 * np.sin(2 * np.pi * 4130 * a)) * (1 - np.exp(-a * 60)) * np.exp(-a * 1.3), .35, .3)


# the helicopter's minigun: the recorded rifle shot, fired so fast that it becomes one roar. Both loop.
def recorded(name):
    with wave.open(os.path.join(OUT, name + ".wav")) as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768


rng = np.random.default_rng(11)  # its own, so that the sounds above stay as they are
long, rate = 1.2, 50
x = np.zeros(int(SR * long))
takes = [band(recorded(f"shot_556_{i}")[:int(SR * .16)], 70, 9000) for i in range(4)]
for i in range(round(long * rate)):
    shot = takes[i % 4] * np.exp(-np.arange(len(takes[i % 4])) / SR * 26) * rng.uniform(.85, 1)
    at = int((i + rng.uniform(-.04, .04)) / rate * SR)
    x[(at + np.arange(len(shot))) % len(x)] += shot  # what runs over the end comes in at the beginning
save("minigun", np.tanh(x / np.abs(x).max() * 1.6), .8, 0)
a = t(.5)  # whole turns only, so that it loops
save("minigun_spin", sum(g * np.sin(2 * np.pi * f * a + p) for f, g, p in ((50, .5, 0), (300, 1, .4), (600, .5, 1.1), (900, .3, 2), (1500, .16, .7), (2100, .08, 0)))
     * (1 + .15 * np.sin(2 * np.pi * 12 * a)), .4, 0)
kept = copy.deepcopy(rng)  # so that the sounds after these stay as they are
# Closing Ground: an engine that is played faster as the car goes faster, the air rushing past
# someone falling, a parachute opening, and the area starting to close
d = 2.0; a = t(d); x = np.zeros(len(a))
for k in range(1, 26):  # a whole number of turns, so that it can be repeated
    x += np.sin(2 * np.pi * 15 * k * a + rng.uniform(0, 6)) * (1.0 if k % 2 == 0 else .45) / (1 + (k / 7) ** 2) * (1 + .25 * np.sin(2 * np.pi * 7.5 * a))
hiss = np.fft.irfft(np.fft.rfft(rng.standard_normal(len(a))) * (np.fft.rfftfreq(len(a), 1 / SR) < 1800), len(a))
save("engine", x / np.abs(x).max() + .10 * hiss / np.abs(hiss).max() * (1 + .6 * np.sin(2 * np.pi * 30 * a)), .8, 0)
d = 4.0; a = t(d)
f = np.fft.rfftfreq(len(a), 1 / SR)
gust = np.fft.irfft(np.fft.rfft(rng.standard_normal(len(a))) / (1 + (120 / np.maximum(f, 1)) ** 4) / (1 + (f / 750) ** 2), len(a))
save("air_rush", gust * (1 + .22 * np.sin(2 * np.pi * .5 * a) + .15 * np.sin(2 * np.pi * 1.25 * a + 1)), .8, 0)
d = .9; a = t(d)
save("canopy", nz(d, 150, 2400) * (np.exp(-((a - .05) / .03) ** 2) * .5 + np.exp(-((a - .24) / .07) ** 2) + .5 * np.exp(-np.maximum(a - .3, 0) * 7) * (a > .3) * (1 + .7 * np.sin(2 * np.pi * 17 * a)))
     + .8 * np.sin(2 * np.pi * 62 * a) * np.exp(-((a - .25) / .06) ** 2), .85)
d = 1.6; a = t(d); x = np.zeros(len(a))
for s in (0, .5, 1.0):
    b = np.maximum(a - s, 0)
    x += (np.sin(2 * np.pi * 440 * b) + .5 * np.sin(2 * np.pi * 587 * b)) * (a >= s) * np.exp(-b * 6) * np.minimum(1, b * 60)
save("closing", x, .4)
rng = kept


# the ship's engines, heard below deck: slow strokes over a hum, whole periods so that it loops
d = 4.0; a = t(d)
beat = (np.maximum(0, np.sin(2 * np.pi * 3.5 * a)) ** 3 + .6 * np.maximum(0, np.sin(2 * np.pi * 3.5 * a + 2.1)) ** 3)
x = nz(d, 40, 260) * (.35 + beat) + sum(g * np.sin(2 * np.pi * f * a) for f, g in ((29, .30), (58, .22), (87.5, .12), (175, .05))) + .10 * nz(d, 700, 3000) * (.4 + beat)
save("engines", x, .7, 0)


# snow underfoot: the recorded steps on earth, muffled, with many small grains giving way. As loud as those steps.
rng = np.random.default_rng(17)
for i in range(6):
    dirt = recorded(f"step_dirt_{i}")
    n = len(dirt)
    crunch = np.zeros(n)
    for _ in range(150):
        when = abs(rng.normal(0, .035)) if rng.random() < .55 else .09 + abs(rng.normal(0, .035))  # heel, then toe
        long = int(SR * rng.uniform(.002, .008))
        at = int(when * SR)
        if at + long < n:
            crunch[at:at + long] += rng.standard_normal(long) * np.hanning(long) * rng.uniform(.2, 1) ** 2
    crunch = band(crunch, 900, 5200)
    x = band(dirt, 60, 900) / np.abs(dirt).max() * .5 + crunch / np.abs(crunch).max() * .8
    loud = lambda y: np.sqrt(np.convolve(y ** 2, np.ones(2205) / 2205, "valid").max())
    x *= loud(dirt) / loud(x)
    save(f"step_snow_{i}", x, np.abs(x).max(), .08)

# a cable car under way: the rope's hum and the wheels on it. Whole turns only, so that it loops.
long = 2.0
a = t(long)
hum = sum(g * np.sin(2 * np.pi * f * a + p) for f, g, p in ((46, .8, 0), (92, .5, 1), (138, .3, 2), (231, .22, .3), (462, .10, 1.2), (693, .05, .4)))
roll = band(np.tile(rng.standard_normal(len(a)), 3), 90, 1400)[len(a):2 * len(a)]
save("cable", (hum * (1 + .12 * np.sin(2 * np.pi * 3 * a)) + 1.1 * roll / np.abs(roll).max() * (1 + .35 * np.sin(2 * np.pi * 6 * a))), .5, 0)


# the missile silo: blast doors, their alarm, the last seconds of the countdown, and drones
rng = np.random.default_rng(23)


def hum(a, *parts):
    return sum(g * np.sin(2 * np.pi * f * a + k) for k, (f, g) in enumerate(parts))


for name, d, up in (("door_up", 2.3, 1), ("door_down", 3.1, -1)):
    a = t(d)
    turn = 2 * np.pi * np.cumsum(46 + up * 10 * np.minimum(a / .8, 1)) / SR  # the motor, running up or down
    motor = np.tanh(2 * (np.sin(turn) + .6 * np.sin(2 * turn + 1) + .35 * np.sin(5 * turn)))
    grind = nz(d, 180, 1600) * (.6 + .4 * np.sin(2 * np.pi * 9 * a) ** 2)
    x = (.5 * motor + .9 * grind + .25 * nz(d, 2500, 7000)) * np.minimum(a / .12, 1) * np.minimum((d - a) / .3, 1)
    x += 1.6 * nz(d, 90, 900) * np.exp(-a * 18) + .5 * hum(a, (212, 1), (347, .6), (561, .4)) * np.exp(-a * 9)  # the bolts let go
    save(name, x, .8, .05)
d = 1.9; a = t(d)
save("door_shut", 1.8 * np.sin(2 * np.pi * (38 * a + 1.6 * (1 - np.exp(-a * 22)))) * np.exp(-a * 5) + 1.3 * nz(d, 80, 1800) * np.exp(-a * 15)
     + .5 * hum(a, (131, 1), (203, .8), (318, .6), (497, .4), (811, .2)) * np.exp(-a * 3.2), .9, .2)
d = 1.3; a = t(d)
f = 330 + 150 * np.minimum(a / .75, 1)
save("klaxon", band(np.tanh(4 * np.sin(2 * np.pi * np.cumsum(f) / SR)), 250, 2600) * np.minimum(a / .03, 1) * np.where(a < .85, 1, np.exp(-(a - .85) * 9)), .5, .1)
a = t(.16)
save("count", (np.sin(2 * np.pi * 980 * a) + .3 * np.sin(2 * np.pi * 1960 * a)) * np.minimum(a / .004, 1) * np.exp(-a * 16), .45)
a = t(1.0)  # whole turns only, so that it loops
save("drone", sum(np.tanh(1.5 * np.sin(2 * np.pi * f * a)) + .5 * np.sin(4 * np.pi * f * a + 1) + .3 * np.sin(10 * np.pi * f * a) for f in (171, 176, 183, 190)), .5, 0)
