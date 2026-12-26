"""Synthesises every sound in the game (original). Run: python3 tools/make_audio.py"""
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


def shot(d, crack, body, tail, seed_pitch):
    a = t(d)
    x = crack * nz(d, 1500, 12000) * np.exp(-a * 90)
    x += body * nz(d, 120, 1400) * np.exp(-a * 28)
    x += body * 1.1 * np.sin(2 * np.pi * (seed_pitch * a + 14 * (1 - np.exp(-a * 30)) / 3)) * np.exp(-a * 22)
    x += tail * nz(d, 150, 2200) * np.exp(-a * 5.5) * (1 - np.exp(-a * 60))
    for delay, g in ((.085, .16), (.19, .10), (.33, .06)):       # slap-back off the yard walls
        k = int(delay * SR)
        x[k:] += g * band(x[:-k], 100, 1800)
    return np.tanh(x * 1.6)


for i, p in enumerate((62, 58, 66)):
    save(f"shot_{i}", shot(.9, 1.0, 1.0, .28, p))
a = t(1.4)
save("shot_far", band(shot(1.4, .3, .8, .5, 50), 60, 1100))


def click(at, d_total, x, g=1., lo=1200, hi=7000, decay=110, ring=2600):
    k = int(at * SR); b = t(.12)
    c = nz(.12, lo, hi) * np.exp(-b * decay) + .4 * np.sin(2 * np.pi * ring * b) * np.exp(-b * 70)
    x[k:k + len(c)] += g * c[:len(x) - k]


def scrape(at, dur, x, g):
    k = int(at * SR); b = nz(dur, 700, 4000) * np.sin(np.pi * np.linspace(0, 1, int(SR * dur))) ** 2
    x[k:k + len(b)] += g * b


x = np.zeros(int(SR * 2.2))
click(.32, 0, x, .7); scrape(.36, .22, x, .25); scrape(1.05, .2, x, .25); click(1.28, 0, x, 1., 500, 5000, 70, 1500)
save("mag_out", x[int(.28 * SR):int(.66 * SR)], .5)
save("mag_in", x[int(1.0 * SR):int(1.45 * SR)], .7)
x = np.zeros(int(SR * 2.8))
click(.32, 0, x, .7); scrape(.36, .22, x, .25); scrape(1.05, .2, x, .25); click(1.28, 0, x, 1., 500, 5000, 70, 1500)
scrape(1.95, .13, x, .4); click(2.12, 0, x, 1., 700, 6000, 60, 1900)
save("rack", x[int(1.9 * SR):int(2.3 * SR)], .7)
x = np.zeros(int(SR * .15)); click(0, 0, x); save("dry", x, .5)
for i in range(4):
    a = t(.22)
    save(f"step_{i}", nz(.22, 90, 900) * np.exp(-a * 32) + .35 * nz(.22, 1500, 6000) * np.exp(-a * 45) * (a > .012), .6)
a = t(.3)
save("land", nz(.3, 50, 500) * np.exp(-a * 18), .7)
a = t(.35)
save("impact_hard", nz(.35, 900, 9000) * np.exp(-a * 55) + .3 * nz(.35, 300, 2500) * np.exp(-a * 14), .6)
save("impact_metal", nz(.35, 1500, 9000) * np.exp(-a * 70) + sum(
    g * np.sin(2 * np.pi * f * a) * np.exp(-a * k) for f, g, k in ((1870, .5, 18), (2930, .35, 24), (4410, .25, 30))), .6)
save("impact_body", nz(.35, 80, 700) * np.exp(-a * 30), .7)
a = t(.09)
save("hitmarker", (np.sin(2 * np.pi * 2100 * a) + .5 * nz(.09, 2000, 8000)) * np.exp(-a * 70), .5)
a = t(.2)
save("killmarker", (np.sin(2 * np.pi * 1250 * a) + .6 * np.sin(2 * np.pi * 1880 * a)) * np.exp(-a * 26), .55)
a = t(.3)
save("hurt", nz(.3, 60, 600) * np.exp(-a * 16), .7)
a = t(.25)
whiz = nz(.25, 1200, 6000) * np.exp(-((a - .07) / .035) ** 2)
save("whizz", whiz, .5)
# looping wind and distant hum: whole number of cycles, and FFT noise is already periodic
d = 8.; a = t(d)
wind = nz(d, 80, 500) * (.6 + .4 * np.sin(2 * np.pi * a / d) * np.sin(4 * np.pi * a / d))
save("ambience", wind + .05 * np.sin(2 * np.pi * 60 * a), .35, 0)
save("shot_heavy", shot(1.5, 1.0, 1.4, .55, 44), .95)
a = t(.35)
save("shot_quiet", nz(.35, 300, 2600) * np.exp(-a * 38) + .5 * nz(.35, 90, 500) * np.exp(-a * 24) + .25 * nz(.35, 2500, 8000) * np.exp(-a * 90), .55)
a = t(.5)
save("level_up", sum(np.sin(2 * np.pi * f * np.maximum(a - s, 0)) * np.exp(-np.maximum(a - s, 0) * 11) * (a >= s) for f, s in ((660, 0), (990, .11))), .4)
# pistol, grenade, melee and changing guns
save("shot_pistol", shot(.7, 1.1, .7, .18, 84), .85)
d = 2.6; a = t(d)
boom = 1.3 * np.sin(2 * np.pi * (38 * a + 5 * (1 - np.exp(-a * 14)))) * np.exp(-a * 5) + 1.2 * nz(d, 40, 700) * np.exp(-a * 6)
boom += .8 * nz(d, 900, 9000) * np.exp(-a * 26) + .5 * nz(d, 60, 900) * np.exp(-a * 1.9) * (1 - np.exp(-a * 30))
save("explosion", np.tanh(boom * 1.8), .95, .2)
x = np.zeros(int(SR * .3)); click(0, 0, x, .8, 2500, 9000, 130, 4200); click(.09, 0, x, 1., 2000, 9000, 60, 5100)
save("pin", x, .45)
a = t(.3)
save("throw", nz(.3, 300, 2600) * np.sin(np.pi * np.linspace(0, 1, len(a))) ** 3, .5)
a = t(.25)
save("grenade_bounce", nz(.25, 400, 5000) * np.exp(-a * 60) + .6 * np.sin(2 * np.pi * 1450 * a) * np.exp(-a * 40) + .3 * np.sin(2 * np.pi * 2380 * a) * np.exp(-a * 55), .6)
a = t(.28)
save("swing", nz(.28, 250, 1800) * np.exp(-((a - .12) / .05) ** 2), .5)
a = t(.3)
save("melee_hit", nz(.3, 60, 900) * np.exp(-a * 26) + .5 * nz(.3, 900, 5000) * np.exp(-a * 70), .8)
x = np.zeros(int(SR * .5)); scrape(0, .2, x, .35); click(.2, 0, x, .5, 900, 5000, 90, 1900); scrape(.24, .16, x, .25); click(.4, 0, x, .35, 1200, 6000, 90, 2300)
save("switch", x, .45)
# shotgun: a deep blast, the pump, a shell pushed into the tube
save("shot_shotgun", shot(1.3, .8, 1.6, .45, 50), .95)
x = np.zeros(int(SR * .42)); scrape(.0, .11, x, .5); click(.10, 0, x, 1., 900, 6000, 80, 1500); scrape(.17, .11, x, .5); click(.27, 0, x, 1.1, 1000, 7000, 90, 1900)
save("pump", x, .75)
x = np.zeros(int(SR * .25)); scrape(.0, .08, x, .35); click(.08, 0, x, .9, 1000, 6000, 100, 2300)
save("shell_in", x, .55)
# layers over every shot from the player's own gun: the action working, a thump felt
# more than heard, and the echo, which depends on whether there is a roof overhead
x = np.zeros(int(SR * .16)); click(0, 0, x, .8, 1800, 8000, 130, 3100); click(.045, 0, x, 1., 1200, 7000, 100, 2300)
save("action", x, .6)
x = np.zeros(int(SR * .22)); click(0, 0, x, .9, 700, 5000, 80, 1300); click(.07, 0, x, 1., 600, 4500, 60, 980)
save("action_heavy", x, .7)
a = t(.28)
save("thump", np.sin(2 * np.pi * (46 * a + 3.2 * (1 - np.exp(-a * 26)))) * np.exp(-a * 17), .9)
d = 1.8; a = t(d)
x = nz(d, 140, 1500) * np.exp(-a * 3.4) * (1 - np.exp(-a * 45))
for delay, g in ((.12, .5), (.21, .35), (.37, .25)):
    k = int(delay * SR); x[k:] += g * band(x[:-k], 100, 900)
save("echo_out", x, .7, .2)
d = .7; a = t(d)
x = nz(d, 220, 3600) * np.exp(-a * 10) * (1 - np.exp(-a * 160))
for delay, g in ((.011, .6), (.019, .5), (.031, .4), (.047, .3)):
    k = int(delay * SR); x[k:] += g * x[:-k].copy()
save("echo_in", x, .75, .1)
# hits: a head shot rings higher than one to the body, and has its own kill sound
a = t(.16)
save("hit_head", (np.sin(2 * np.pi * 3150 * a) + .7 * np.sin(2 * np.pi * 4720 * a)) * np.exp(-a * 34) + .4 * nz(.16, 3000, 10000) * np.exp(-a * 130), .5)
d = .34; a = t(d); b = np.maximum(a - .07, 0)
save("kill_head", (np.sin(2 * np.pi * 1250 * a) + .5 * np.sin(2 * np.pi * 1880 * a)) * np.exp(-a * 26)
     + (np.sin(2 * np.pi * 3150 * b) + .5 * np.sin(2 * np.pi * 4720 * b)) * np.exp(-b * 20) * (a >= .07), .6)
# what is underfoot, and what a bullet meets
for i in range(2):
    a = t(.24)
    save(f"step_dirt_{i}", nz(.24, 120, 1400) * np.exp(-a * 24) + .5 * nz(.24, 2500, 8000) * np.exp(-((a - .05) / .035) ** 2), .55)
    save(f"step_metal_{i}", nz(.24, 150, 1200) * np.exp(-a * 34) + sum(
        g * np.sin(2 * np.pi * f * (1 + .04 * i) * a) * np.exp(-a * k) for f, g, k in ((310, .5, 17), (742, .35, 22), (1390, .2, 30))), .6)
    save(f"step_wood_{i}", nz(.24, 90, 1100) * np.exp(-a * 36) + .6 * np.sin(2 * np.pi * (178 + 14 * i) * a) * np.exp(-a * 30), .6)
a = t(.35)
save("impact_dirt", nz(.35, 90, 1500) * np.exp(-a * 26) + .3 * nz(.35, 2000, 7000) * np.exp(-a * 18) * (1 - np.exp(-a * 80)), .6)
save("impact_wood", nz(.35, 300, 3500) * np.exp(-a * 48) + .7 * np.sin(2 * np.pi * 410 * a) * np.exp(-a * 38), .6)
for i in range(2):  # a shell case bouncing
    d = .42; a = t(d); x = np.zeros(len(a))
    for at, g in ((0, 1.), (.11 + .02 * i, .55), (.19 + .03 * i, .3), (.25 + .03 * i, .15)):
        b = np.maximum(a - at, 0)
        x += g * (np.sin(2 * np.pi * (5150 + 380 * i) * b) + .6 * np.sin(2 * np.pi * (7420 + 300 * i) * b)) * np.exp(-b * 55) * (a >= at)
    save(f"shell_{i}", x, .4)
d = .6; a = t(d); b = np.maximum(a - .17, 0)
save("heartbeat", np.sin(2 * np.pi * 52 * a) * np.exp(-a * 24) + .7 * np.sin(2 * np.pi * 46 * b) * np.exp(-b * 24) * (a >= .17), .8, .1)
# moving
a = t(.2)
save("jump", nz(.2, 200, 1800) * np.exp(-((a - .05) / .04) ** 2), .5)
d = .6; a = t(d)
save("slide", nz(d, 250, 3200) * (1 - np.exp(-a * 50)) * np.exp(-a * 4.5), .55, .1)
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
d = 1.5; a = t(d); f = 1500 - 850 * a / d
save("incoming", (np.sin(2 * np.pi * np.cumsum(f) / SR) + .35 * nz(d, 600, 3500)) * (a / d) ** 1.6, .7, .02)
d = 5.2; a = t(d); near = np.exp(-((a - 1.9) / .55) ** 2) + .55 * np.exp(-np.maximum(a - 1.9, 0) * 1.1) * (a > 1.9)
save("jet", np.tanh(1.5 * (nz(d, 70, 900) + .5 * nz(d, 900, 6000) * np.exp(-((a - 1.85) / .5) ** 2)) * near), .95, .4)
d = 1.0; a = t(d); beat = (a * 18) % 1  # eighteen blades pass in a second, so it loops without a seam
save("rotor", (nz(d, 40, 420) * np.exp(-beat * 5) * 1.3 + .22 * nz(d, 900, 4000) * np.exp(-beat * 3) + .12 * np.sin(2 * np.pi * 410 * a)), .8, 0)

# A fire that burns on: a low roar and random crackles. It meets its own start when looped.
x = .55 * nz(5, 40, 380) + .16 * nz(5, 700, 3500) * (.6 + .4 * np.sin(2 * np.pi * .4 * t(5)))
for at in np.random.default_rng(12).uniform(0, 4.8, 90):
    b = t(.05); k = int(at * SR)
    x[k:k + len(b)] += rng.uniform(.15, .9) * nz(.05, 1200, 9000) * np.exp(-b * rng.uniform(90, 260))
save("fire", x, .7, 0)

# A rocket: the charge that throws it out, the motor lighting a moment later, and its roar as it goes by.
d = 1.9; a = t(d); b = np.maximum(a - .10, 0)
x = 1.2 * nz(d, 60, 1600) * np.exp(-a * 24) + .9 * nz(d, 1500, 11000) * np.exp(-a * 60) + np.sin(2 * np.pi * (52 * a + 4 * (1 - np.exp(-a * 24)))) * np.exp(-a * 14)
x += .9 * nz(d, 300, 5200) * (1 - np.exp(-b * 40)) * np.exp(-b * 3.6) + .4 * nz(d, 60, 500) * (1 - np.exp(-b * 30)) * np.exp(-b * 2.4)
save("launch", np.tanh(x * 1.6), .95, .2)
d = 1.0; a = t(d)  # looped: the noise already meets its own start
save("rocket", nz(d, 180, 3800) + .6 * nz(d, 50, 260), .8, 0)
x = np.zeros(int(SR * .5)); scrape(0, .34, x, .7); click(.33, 0, x, 1., 400, 3500, 60, 820); click(.42, 0, x, .5, 900, 5000, 90, 1500)
save("rocket_in", x, .7)
