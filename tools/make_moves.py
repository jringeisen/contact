"""Turns recordings of real people into the way soldiers move: data/moves.json.

    python3 tools/make_moves.py <folder with the CMU recordings as .bvh>

The recordings are from the Carnegie Mellon motion capture database (mocap.cs.cmu.edu), free to
use, change and pass on. Their BVH versions by Bruce Hahne are at github.com/una-dinosauria/cmu-mocap;
the files named below are all that is needed. Needs numpy.

Lengths are written as shares of the leg (hip to ankle), so that they fit SoldierBody whatever
the size of the person recorded. Axes are the game's: -z is ahead, x is right, y is up. Turns are
rotation vectors, small enough to be mixed by adding.

Every stride is one full cycle, from the left foot furthest along to the same again:
    "way"     where the body goes, in degrees to the left of where it faces
    "stride"  how far it gets in one cycle
    "pace"    how fast the person went, in legs per second
    "lean"    how far the body leans forward
    "rest"    where each foot is on average, left and right, in the body's own frame
    "body"    [pelvis place, pelvis turn, chest turn] for each step of the cycle; turns are around their mean
    "feet"    [left foot away from its rest, right foot, left turn, right turn]; the turns are
              [toe up, toe to the left, knee to the left]
"""
import json, os, sys
import numpy as np

METRES = .0254 / .45  # the database's unit
STEPS = 32
BOOT = (.10, .115)  # from under the ankle to the heel, and to the ball of the foot, in metres
LEG = .785  # SoldierBody.THIGH + SHIN

# name: (recording, way, from second, to second)
STRIDES = {
    "walk": ("07_01", 0, 0, 9), "jog": ("16_35", 0, 0, 9), "run": ("16_46", 0, 0, 9), "sprint": ("78_12", 0, 0, 9),
    "back": ("113_01", 180, 1.5, 5), "back_fast": ("141_31", 180, 0, 9),
    "right": ("141_33", -90, .6, 8),
    "crouch": ("136_09", 0, 3, 9), "crouch_back": ("136_11", 180, 1.5, 8), "crouch_right": ("143_41", -90, 1.6, 8),
}


# These people were recorded at 60 pictures a second, but their files say 120. (When they jump, they
# seem to fall four times too fast.)
HALF_SPEED = (139, 141, 143)


def turn(axis, degrees):
    c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
    o, z = np.ones_like(c), np.zeros_like(c)
    rows = {"X": [[o, z, z], [z, c, -s], [z, s, c]], "Y": [[c, z, s], [z, o, z], [-s, z, c]], "Z": [[c, -s, z], [s, c, z], [z, z, o]]}
    return np.moveaxis(np.array(rows[axis]), (0, 1), (-2, -1))


def load(folder, name):
    """Joint -> places and turns, frame by frame, in metres and the game's axes; and seconds per frame."""
    lines = open(os.path.join(folder, "data", "%03d" % int(name.split("_")[0]), name + ".bvh")).read().split("\n")
    joints, stack, tip, i = [], [], False, 0
    while not lines[i].startswith("MOTION"):
        w = lines[i].split()
        i += 1
        if not w:
            continue
        if w[0] in ("ROOT", "JOINT"):
            joints.append({"name": w[1], "parent": stack[-1] if stack else None})
        elif w[0] == "End":
            tip = True
        elif w[0] == "{":
            stack.append(None if tip else len(joints) - 1)
        elif w[0] == "}":
            tip = False
            stack.pop()
        elif w[0] == "OFFSET" and not tip:
            joints[-1]["offset"] = np.array([float(x) for x in w[1:]])
        elif w[0] == "CHANNELS":
            joints[-1]["channels"] = w[2:]
    count, step = int(lines[i + 1].split()[1]), float(lines[i + 2].split()[-1])
    if int(name.split("_")[0]) in HALF_SPEED:
        step *= 2
    data = np.array([[float(x) for x in l.split()] for l in lines[i + 3:i + 3 + count]])[1:]  # the first frame is a T-pose
    place, turned, k = {}, {}, 0
    half = turn("Y", 180.0)  # they face +z
    for j in joints:
        at = np.tile(j["offset"], (len(data), 1))
        r = np.tile(np.eye(3), (len(data), 1, 1))
        for c in j["channels"]:
            if c.endswith("position"):
                at[:, "XYZ".index(c[0])] = data[:, k]
            else:
                r = r @ turn(c[0], data[:, k])
            k += 1
        if j["parent"] is None:
            place[j["name"]], turned[j["name"]] = at, r
        else:
            p = joints[j["parent"]]["name"]
            place[j["name"]] = place[p] + np.einsum("nij,nj->ni", turned[p], at)
            turned[j["name"]] = turned[p] @ r
    return {n: p @ half.T * METRES for n, p in place.items()}, {n: half @ r @ half.T for n, r in turned.items()}, step


def vector(r):
    """Rotation matrices as rotation vectors."""
    angle = np.arccos(np.clip((np.trace(r, axis1=-2, axis2=-1) - 1) / 2, -1, 1))
    axis = np.stack([r[..., 2, 1] - r[..., 1, 2], r[..., 0, 2] - r[..., 2, 0], r[..., 1, 0] - r[..., 0, 1]], -1)
    return axis * (angle / np.maximum(2 * np.sin(angle), 1e-6))[..., None]


def heading(v):
    """Degrees to the left of straight ahead."""
    return np.degrees(np.arctan2(-v[..., 0], -v[..., 2]))


def nearest(a):
    return (a + 180) % 360 - 180


def leg_length(p):
    return np.mean([np.linalg.norm(p[s + "UpLeg"][0] - p[s + "Leg"][0]) + np.linalg.norm(p[s + "Leg"][0] - p[s + "Foot"][0]) for s in ("Left", "Right")])


def smooth(x, width):
    if width < 2:
        return x
    pad = np.concatenate([np.repeat(x[:1], width, 0), x, np.repeat(x[-1:], width, 0)])
    window = np.hanning(width * 2 + 1)
    out = np.stack([np.convolve(c, window / window.sum(), "same") for c in pad.reshape(len(pad), -1).T], -1)
    return out[width:-width].reshape(x.shape)


def toes(p, side):
    """How far the toes point up, and to the left, in degrees."""
    v = p[side + "ToeBase"] - p[side + "Foot"]
    return np.degrees(np.arctan2(v[:, 1], np.hypot(v[:, 0], v[:, 2]))), heading(v)


def around(x, n):
    """Takes n steps out of a cycle whose ends do not quite meet, and makes them meet."""
    t = np.linspace(0, 1, len(x))
    x = x - (x[-1] - x[0])[None] * (t - .5).reshape(-1, *[1] * (x.ndim - 1))
    at = np.arange(n) / n * (len(x) - 1)
    low = at.astype(int)
    share = (at - low).reshape(-1, *[1] * (x.ndim - 1))
    return x[low] * (1 - share) + x[np.minimum(low + 1, len(x) - 1)] * share


def stride(folder, name, way, start, end):
    p, r, step = load(folder, name)
    p = {k: smooth(v, 3) for k, v in p.items()}
    leg = leg_length(p)
    a, b = int(start / step), min(int(end / step), len(p["Hips"]) - 1)
    middle = (p["LeftUpLeg"] + p["RightUpLeg"]) / 2
    # The left foot furthest along, once a cycle.
    span = max(4, int(.3 / step))
    going = (p["Hips"][b] - p["Hips"][a]) * [1, 0, 1]
    going /= np.linalg.norm(going)
    lead = (p["LeftFoot"] - middle) @ going
    peaks = [i for i in range(a, b) if lead[i] == lead[max(a, i - span):min(b, i + span) + 1].max() and lead[i] > lead[a:b].mean()]
    joints = ["LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "Spine1", "LeftToeBase", "RightToeBase"]
    best = None
    for i, j in zip(peaks, peaks[1:]):
        if min(i - a, b - j) < 1 and len(peaks) > 2:
            continue
        gap = sum(np.linalg.norm((p[n][i] - middle[i]) - (p[n][j] - middle[j])) for n in joints)
        if best is None or gap < best[0]:
            best = (gap, i, j)
    if best is None:  # too short for two peaks: any two moments that look alike
        for i in range(a, b - span):
            for j in range(i + int(.5 / step), min(b, i + int(.95 / step))):
                gap = sum(np.linalg.norm((p[n][i] - middle[i]) - (p[n][j] - middle[j])) for n in joints)
                if best is None or gap < best[0]:
                    best = (gap, i, j)
    gap, i, j = best
    cut = slice(i, j + 1)
    gone = (p["Hips"][j] - p["Hips"][i]) * [1, 0, 1]
    across = p["RightUpLeg"][cut] - p["LeftUpLeg"][cut]
    faces = heading(np.stack([across[:, 2], 0 * across[:, 0], -across[:, 0]], -1).mean(0))
    real_way = nearest(heading(gone) - faces)
    frame = turn("Y", heading(gone) - way)  # turned a little, so that it goes exactly `way`
    root = middle[cut] * [1, 0, 1]
    line = root[0] + (root[-1] - root[0]) * np.linspace(0, 1, j + 1 - i)[:, None]
    line += (root - line).mean(0)
    body = np.zeros((STEPS, 3, 3))
    floor = min(np.percentile(p[s + "Foot"][:, 1], 5) for s in ("Left", "Right"))
    pelvis = ((middle[cut] - line) - [0, floor, 0]) @ frame / leg
    body[:, 0] = around(pelvis, STEPS)
    body[:, 1] = around(vector(frame.T @ r["Hips"][cut]), STEPS)
    chest = vector(frame.T @ r["Spine1"][cut])
    body[:, 1] -= body[:, 1].mean(0)
    # How far it leans is measured from the hips to the neck: a recording's own zero is a guess.
    up = ((p["Neck"][cut] - p["Hips"][cut]) @ frame).mean(0)
    lean = float(np.arctan2(-up[2], up[1]))
    body[:, 2] = around(chest - chest.mean(0), STEPS)
    rest, feet = [], np.zeros((STEPS, 4, 3))
    for k, side in enumerate(("Left", "Right")):
        foot = ((p[side + "Foot"][cut] - line) - [0, floor, 0]) @ frame / leg
        up, left = toes(p, side)
        low = np.argsort(p[side + "Foot"][:, 1])[:max(5, len(up) // 8)]
        pitch = around(np.radians(up - np.median(up[low]))[cut], STEPS)
        yaw = around(np.radians(nearest(left[cut] - heading(frame @ [0, 0, -1.0]))), STEPS)
        knee = around(np.radians(nearest(heading(r[side + "UpLeg"][cut] @ [0, 0, -1.0]) - heading(frame @ [0, 0, -1.0]))), STEPS)
        foot = around(foot, STEPS)
        mean = foot.mean(0) * [1, 0, 1]
        rest.append(mean)
        pitch = np.clip(pitch, -.95, .6)
        # A boot does not bend, so the ankle goes up until neither end is in the ground.
        need = np.maximum(-BOOT[1] * np.sin(pitch), BOOT[0] * np.sin(pitch)) / LEG
        foot[:, 1] = np.maximum(foot[:, 1], need)
        feet[:, k] = foot - mean
        feet[:, 2 + k] = np.stack([pitch, yaw, np.clip(knee, yaw.mean() - .4, yaw.mean() + .4)], -1)
    long = np.linalg.norm(gone) / leg
    # Phase nought is the left foot furthest along.
    along = feet[:, 0] @ (turn("Y", float(way)) @ [0, 0, -1.0])
    first = int(np.argmax(along))
    body, feet = np.roll(body, -first, 0), np.roll(feet, -first, 0)
    print("%-13s %-7s %.2f s, %.2f m/s in the game, way %4d (was %4d), stride %.2f, ends %.2f m apart, hips %.2f-%.2f, lean %.0f, chest yaw +-%.0f, pelvis yaw +-%.0f" % (
        "", name, (j - i) * step, long * LEG / ((j - i) * step), way, real_way, long, gap / len(joints), body[:, 0, 1].min(), body[:, 0, 1].max(),
        np.degrees(lean), np.degrees(np.ptp(body[:, 2, 1])) / 2, np.degrees(np.ptp(body[:, 1, 1])) / 2))
    return {"from": name, "way": way, "stride": long, "pace": long / ((j - i) * step), "lean": lean, "rest": np.array(rest), "body": body, "feet": feet}


def tidy(x):
    if isinstance(x, dict):
        return {k: tidy(v) for k, v in x.items()}
    if isinstance(x, (list, tuple)):
        return [tidy(v) for v in x]
    if isinstance(x, np.ndarray):
        return tidy(x.tolist())
    return round(x, 4) if isinstance(x, float) else x


def backwards(s):
    """The same stride the other way in time: running backwards, which nobody was recorded doing fast."""
    out = dict(s, way=(s["way"] + 180) % 360)
    first = int(np.argmin(s["feet"][:, 0] @ (turn("Y", float(s["way"])) @ [0, 0, -1.0])))
    order = (first - np.arange(STEPS)) % STEPS
    out["body"], out["feet"] = s["body"][order], s["feet"][order]
    return out


def mirrored(s):
    """The same stride by someone the other way round: the right foot does what the left did."""
    flip, turned = np.array([-1.0, 1, 1]), np.array([1.0, -1, -1])
    out = dict(s, way=-s["way"], rest=s["rest"][::-1] * flip)
    body = np.stack([s["body"][:, 0] * flip, s["body"][:, 1] * turned, s["body"][:, 2] * turned], 1)
    feet = np.stack([s["feet"][:, 1] * flip, s["feet"][:, 0] * flip, s["feet"][:, 3] * turned, s["feet"][:, 2] * turned], 1)
    first = int(np.argmax(feet[:, 0] @ (turn("Y", float(out["way"])) @ [0, 0, -1.0])))
    out["body"], out["feet"] = np.roll(body, -first, 0), np.roll(feet, -first, 0)
    return out


def standing(folder, name, seconds, steps):
    """Someone shifting their weight, as [pelvis place, pelvis turn, chest turn] away from their usual."""
    p, r, step = load(folder, name)
    middle = (p["LeftUpLeg"] + p["RightUpLeg"]) / 2
    leg, n = leg_length(p), int(seconds / step)
    across = p["RightUpLeg"] - p["LeftUpLeg"]
    frame = turn("Y", heading(np.stack([across[:, 2], 0 * across[:, 0], -across[:, 0]], -1).mean(0)))
    x = np.stack([middle @ frame / leg, vector(frame.T @ r["Hips"]), vector(frame.T @ r["Spine1"])], 1)
    i = min(range(len(x) - n), key=lambda k: np.abs(x[k] - x[k + n]).sum())
    x = around(smooth(x[i:i + n + 1], 6), steps)
    x -= x.mean(0)
    print("standing: %.1f s, moves %s of a leg, turns %s deg" % (seconds, np.ptp(x[:, 0], 0).round(3), np.degrees(np.ptp(x[:, 2], 0)).round(1)))
    return {"from": name, "seconds": seconds, "body": x}


def shooting(folder, name):
    """How someone stands with a long gun at the shoulder, seen along the gun, and how a shot goes through them."""
    p, r, step = load(folder, name)
    leg = leg_length(p)
    hold = slice(int(2.3 / step), int(3.2 / step))
    frame = turn("Y", float(heading((p["LeftHand"] - p["RightHand"])[hold].mean(0))))
    middle = (p["LeftUpLeg"] + p["RightUpLeg"]) / 2
    mean = lambda x: x[hold].mean(0)
    look = lambda n: vector(frame.T @ r[n][hold]).mean(0)
    pole = lambda s: mean((p[s + "ForeArm"] - (p[s + "Arm"] + p[s + "Hand"]) / 2) @ frame)
    unit = lambda v: v / np.linalg.norm(v)
    chest = smooth(vector(frame.T @ r["Spine1"]), 4)
    # The first shot throws them back at 1.6 s, and by 2.2 s they are where they were.
    kick = around(chest[int(1.55 / step):int(2.25 / step)], 20)
    kick -= kick[0]
    out = {
        "from": name, "pelvis_yaw": look("Hips")[1], "chest_yaw": look("Spine1")[1], "head": look("Head"),
        "feet": [mean((p[s + "Foot"] - middle) @ frame) / leg * [1, 0, 1] for s in ("Left", "Right")],
        "feet_yaw": [np.radians(nearest(mean(toes(p, s)[1]) - heading(frame @ [0, 0, -1.0]))) for s in ("Left", "Right")],
        "elbows": [unit(pole("Left")), unit(pole("Right"))],
        "kick": kick[:, 0], "kick_seconds": .7,
    }
    print("shooting:", {k: np.round(v, 2).tolist() for k, v in out.items() if k != "from"})
    return out


def belt(folder, name):
    """A hand going to the belt and coming up again in front, in the chest's space. It was the right
    hand, drawing a pistol; written as a left hand, fetching a magazine."""
    p, r, step = load(folder, name)
    inside = lambda n: smooth(np.einsum("ni,nij->nj", p[n] - p["Spine1"], r["Spine1"]), 3) * [-1, 1, 1]
    hand, elbow = inside("RightHand"), inside("RightForeArm")
    out = {"from": name}
    for way, (a, b) in {"down": (5.15, 6.2), "up": (1.95, 2.85)}.items():
        at = np.linspace(a, b, 16) / step
        out[way] = [hand[at.astype(int)], elbow[at.astype(int)]]
        print("belt", way, hand[int(a / step)].round(2), hand[int(b / step)].round(2))
    return out


if __name__ == "__main__":
    folder = sys.argv[1]
    strides = {}
    for name, spec in STRIDES.items():
        print(name, end="")
        strides[name] = stride(folder, *spec)
    strides["back_run"] = backwards(strides["jog"])
    strides["left"], strides["crouch_left"] = mirrored(strides["right"]), mirrored(strides["crouch_right"])
    data = {
        "note": "Made by tools/make_moves.py from the Carnegie Mellon motion capture database, mocap.cs.cmu.edu. Do not edit by hand.",
        "strides": strides, "stand": standing(folder, "139_02", 9.0, 48), "shoot": shooting(folder, "80_03"), "belt": belt(folder, "139_05"),
    }
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "moves.json")
    open(out, "w").write(json.dumps(tidy(data), separators=(",", ":")) + "\n")
    print(os.path.getsize(out) // 1024, "KB")
