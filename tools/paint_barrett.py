"""Paints the Barrett and the RPG-7, whose source models have shape but no textures: unwraps them, then works out where
corners collect dirt, where edges wear to bare metal, and rounds the edges off in the normal map."""
import numpy as np
import trimesh
import xatlas
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

SIZE = 2048
# colour, metalness, roughness, colour where worn, how easily it wears
FINISH = {
    "receiver": ((44, 45, 47), .55, .56, (128, 126, 122), 1.0),
    "steel": ((34, 34, 36), .75, .42, (150, 148, 144), .8),
    "polymer": ((27, 27, 28), 0.0, .74, (52, 51, 50), .5),
    "scope": ((25, 25, 27), .45, .40, (112, 110, 108), .5),
    "glass": ((16, 18, 34), .85, .10, (16, 18, 34), 0.0),
    "wood": ((72, 46, 28), 0.0, .56, (104, 74, 48), .7),
    "bakelite": ((52, 27, 20), 0.0, .44, (78, 46, 34), .5),
    "olive": ((60, 64, 42), 0.0, .62, (112, 110, 98), .6),
    "brass": ((120, 98, 58), .85, .38, (170, 146, 96), .6),
}


def finish(node, tri):
    lo, hi = tri.reshape(-1, 8)[:, :3].min(0), tri.reshape(-1, 8)[:, :3].max(0)
    if node == "scope" and hi[2] - lo[2] < .0005:
        return "glass"
    if node == "scope":
        return "scope"
    if node in ("barrel", "device", "bolt", "magazine"):
        return "steel"
    # pistol grip, trigger guard side and shoulder pad
    if (hi[1] < -.055 and lo[2] > .015) or lo[2] > .385:
        return "polymer"
    return "receiver"


def rocket_finish(node, source):
    """By the source's own materials: wood, grips, warhead and fuse. The rest is blackened steel."""
    if node == "magazine" and source != "Material.006":
        return "brass"
    return {"Material.003": "wood", "Material.004": "bakelite", "Material.006": "olive"}.get(source, "steel")


def rounded(tri):
    """The source draws its tubes with six or eight flat sides. Splits those finer and bows them out to a true circle."""
    v = tri.reshape(-1, 8)[:, :3]
    middle = (v.min(0) + v.max(0)) / 2
    if abs(middle[0]) > .001 or np.hypot(*(v[:, :2] - middle[:2]).T).max() < .005:
        return tri
    x, y = v[:, 0] - middle[0], v[:, 1] - middle[1]
    a = np.arctan2(y, x)[np.hypot(x, y) > .004]
    for n in (6, 8):
        turn = np.angle(np.exp(1j * n * a).mean())
        tight = np.abs(np.exp(1j * n * a).mean()) > .985
        if tight and len(np.unique(np.round((a * n - turn) / (2 * np.pi)) % n)) == n:
            break
    else:
        return tri
    for _ in range(2):
        m = [(tri[:, i] + tri[:, (i + 1) % 3]) / 2 for i in range(3)]
        tri = np.concatenate([np.stack(c, 1) for c in ((tri[:, 0], m[0], m[2]), (m[0], tri[:, 1], m[1]), (m[2], m[1], tri[:, 2]), tuple(m))])
    v = tri.reshape(-1, 8).copy()
    a = np.arctan2(v[:, 1] - middle[1], v[:, 0] - middle[0]) - turn / n
    from_flat = (a * n / (2 * np.pi)) % 1 * 2 * np.pi / n - np.pi / n
    v[:, :2] = middle[:2] + (v[:, :2] - middle[:2]) * (np.cos(from_flat) / np.cos(np.pi / n))[:, None]
    return v.reshape(-1, 3, 8)


def noise(rng, points, scale, layers=3):
    """Smooth noise in space, so the pattern runs across seams."""
    out = np.zeros(len(points), np.float32)
    for k in range(layers):
        grid = rng.random((32, 32, 32)).astype(np.float32)
        p = points / scale * 2 ** k + 7.3 * k
        i = np.floor(p).astype(int)
        f = (p - i).astype(np.float32)
        f = f * f * (3 - 2 * f)
        for c in range(8):
            o = np.array([c & 1, c >> 1 & 1, c >> 2])
            w = np.prod(np.where(o, f, 1 - f), axis=1)
            j = (i + o) % 32
            out += w * grid[j[:, 0], j[:, 1], j[:, 2]] / 2 ** k
    return out / (2 - 2 ** (1 - layers))


def paint(nodes, save, gun="m82", names=()):
    """Returns the nodes with new texture places, and the names of their pictures."""
    import make_guns
    rng = np.random.default_rng(5)
    tris, owner, kind = [], [], []
    for n, mats in nodes.items():
        for m, tri in mats.items():
            which = make_guns.pieces(tri.reshape(-1, 8)[:, :3], np.arange(len(tri) * 3).reshape(-1, 3))
            for k in range(which.max() + 1):
                part = tri[which == k]
                if n in ("scope", "barrel") or gun == "rpg7":
                    part = rounded(part)
                tris.append(part)
                owner += [n] * len(part)
                kind += [rocket_finish(n, names[m]) if gun == "rpg7" else finish(n, part)] * len(part)
    tris = np.concatenate(tris)
    owner, kind = np.array(owner), np.array(kind)
    size = np.linalg.norm(np.cross(tris[:, 1, :3] - tris[:, 0, :3], tris[:, 2, :3] - tris[:, 0, :3]), axis=1)
    tris, owner, kind = tris[size > 1e-10], owner[size > 1e-10], kind[size > 1e-10]
    flat = tris.reshape(-1, 8)
    P, at = np.unique(flat[:, :3].round(6), axis=0, return_inverse=True)
    F = at.reshape(-1, 3)

    atlas = xatlas.Atlas()
    atlas.add_mesh(P.astype(np.float32), F.astype(np.uint32))
    pack = xatlas.PackOptions()
    pack.resolution = SIZE
    pack.padding = 6
    atlas.generate(pack_options=pack)
    vmap, fnew, uv = atlas[0]
    uv = uv * [atlas.width, atlas.height] / max(atlas.width, atlas.height)
    corner_uv = uv[fnew]

    # Which triangle and which point of the gun each texel shows.
    face = np.full((SIZE, SIZE), -1, np.int32)
    where = np.zeros((SIZE, SIZE, 3), np.float32)
    for t in range(len(F)):
        q = corner_uv[t] * SIZE - .5
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 1, SIZE)
        if x1 <= x0 or y1 <= y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
        (ax, ay), (bx, by), (cx, cy) = q
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-9:
            continue
        u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
        v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
        inside = (u >= -.02) & (v >= -.02) & (u + v <= 1.02)
        face[y0:y1, x0:x1][inside] = t
        bary = np.stack([u, v, 1 - u - v], -1)[inside].astype(np.float32)
        where[y0:y1, x0:x1][inside] = bary @ P[F[t]].astype(np.float32)
    on = face >= 0
    pts, f = where[on], face[on]

    mesh = trimesh.Trimesh(P, F, process=False)
    normal = mesh.face_normals
    # Smooth round things, keep flat things flat.
    corner_n = _corner_normals(mesh)
    # Convex edges: sample them and round off everything within reach.
    pair, angle, convex = mesh.face_adjacency, mesh.face_adjacency_angles, mesh.face_adjacency_convex
    sharp = (angle > np.radians(32)) & convex
    ends = P[mesh.face_adjacency_edges[sharp]]
    long = np.linalg.norm(ends[:, 1] - ends[:, 0], axis=1)
    count = np.maximum((long / .0006).astype(int), 1) + 1
    which = np.repeat(np.arange(len(count)), count)
    step = np.concatenate([np.linspace(0, 1, c) for c in count])[:, None]
    samples = ends[which, 0] * (1 - step) + ends[which, 1] * step
    middle = normal[pair[sharp]].sum(1)
    middle /= np.maximum(np.linalg.norm(middle, axis=1, keepdims=True), 1e-9)
    gap, nearest = cKDTree(samples).query(pts, distance_upper_bound=.006, workers=-1)
    hit = np.isfinite(gap)
    edge_n = np.zeros((len(pts), 3), np.float32)
    edge_n[hit] = middle[which[nearest[hit]]]
    same = np.einsum("ij,ij->i", edge_n, normal[f]) > .2
    gap = np.where(hit & same, gap, 1.0)

    # Shade under and between parts, at quarter size: open sky seen from each point.
    q = slice(None, None, 4)
    low = on[q, q]
    lp, lf = where[q, q][low], face[q, q][low]
    n = normal[lf]
    rays = 40
    seen = np.zeros(len(lp), np.float32)
    caster = trimesh.ray.ray_pyembree.RayMeshIntersector(mesh)
    for k in range(rays):
        d = rng.normal(size=(len(lp), 3))
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        d = d + n * 1.001
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        far = caster.intersects_location(lp + n * .0002, d, multiple_hits=False)
        blocked = np.zeros(len(lp), np.float32)
        reach = np.linalg.norm(far[0] - lp[far[1]], axis=1)
        blocked[far[1]] = np.clip(1 - reach / .05, 0, 1)
        seen += 1 - blocked
    small = np.ones(low.shape, np.float32)
    small[low] = seen / rays
    small = small[tuple(distance_transform_edt(~low, return_distances=False, return_indices=True))]
    ao = gaussian_filter(np.asarray(Image.fromarray(small).resize((SIZE, SIZE), Image.BILINEAR)), 2)[on]

    # Paint.
    fine = noise(rng, pts, .0016)
    broad = noise(rng, pts, .030)
    streak = noise(rng, pts * [1, 1, .12], .0011)
    table = {k: i for i, k in enumerate(FINISH)}
    grain = noise(rng, pts * [1, 1, .045], .0030)
    row = np.array([table[k] for k in kind])[f]
    col = np.array([v[0] for v in FINISH.values()], np.float32)[row]
    worn = np.array([v[3] for v in FINISH.values()], np.float32)[row]
    metal = np.array([v[1] for v in FINISH.values()], np.float32)[row]
    rough = np.array([v[2] for v in FINISH.values()], np.float32)[row]
    easy = np.array([v[4] for v in FINISH.values()], np.float32)[row]
    wear = np.clip(1.25 - gap / (.0002 + .0012 * broad ** 2), 0, 1) * np.clip((broad + fine * .6 - .62) * 3.2, 0, 1) * easy
    scratch = np.clip((streak - .80) * 9, 0, 1) * np.clip((broad - .52) * 5, 0, 1) * easy * .35
    wear = np.maximum(wear, scratch)[:, None]
    col = col * (.86 + .28 * broad[:, None]) * (.93 + .14 * fine[:, None])
    dust = np.clip(1 - ao, 0, 1)[:, None] * np.clip(broad[:, None] * 1.6 - .4, 0, 1)
    col = col * (1 - wear) + worn * wear
    col = (col * (1 - dust * .25) + np.float32([74, 66, 54]) * dust * .25) * (.35 + .65 * ao[:, None])
    col = np.where((row == table["wood"])[:, None], col * (.66 + .68 * grain[:, None]), col)
    rough = rough + (broad - .5) * .22 + (fine - .5) * .10 - wear[:, 0] * .16 + dust[:, 0] * .15
    metal = metal + (.95 - metal) * wear[:, 0]

    # Rounded edges, smooth cylinders and a fine cast grain, in each triangle's own texture axes.
    uvq = corner_uv
    e1, e2 = P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]
    d1, d2 = uvq[:, 1] - uvq[:, 0], uvq[:, 2] - uvq[:, 0]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    det = np.where(np.abs(det) < 1e-14, 1e-14, det)[:, None]
    T = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) / det
    T -= normal * np.einsum("ij,ij->i", T, normal)[:, None]
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    side = np.where(det[:, 0] < 0, -1.0, 1.0)[:, None]  # mirrored charts
    B = np.cross(normal, T) * side
    round_off = np.clip(1 - gap / .0011, 0, 1)[:, None] ** 1.5 * .85
    bent = normal[f] * (1 - round_off) + edge_n * round_off
    bent /= np.linalg.norm(bent, axis=1, keepdims=True)
    tx, ty, tz = (np.einsum("ij,ij->i", bent, a[f]) for a in (T, B, normal))
    bump = np.zeros((SIZE, SIZE), np.float32)
    bump[on] = (fine - .5) * .5 - wear[:, 0] * .35
    bump = gaussian_filter(bump, .7)
    gy, gx = np.gradient(bump)
    tx, ty = tx - gx[on] * .55, ty - gy[on] * .55
    n3 = np.stack([tx, ty, np.maximum(tz, .05)], 1)
    n3 /= np.linalg.norm(n3, axis=1, keepdims=True)

    def sheet(values, blank):
        im = np.full((SIZE, SIZE, 3), blank, np.uint8)
        im[on] = np.clip(values, 0, 255).astype(np.uint8)
        near = distance_transform_edt(~on, return_distances=False, return_indices=True)
        return Image.fromarray(im[near[0], near[1]])

    n3[:, 1] *= -1  # texture rows run down, the green channel points up
    save(0, sheet(col, 40), sheet(np.stack([np.full(len(f), 255), rough * 255, np.clip(metal, 0, 1) * 255], 1), 128), sheet(n3 * 127.5 + 127.5, 128))

    built = {}
    for name in dict.fromkeys(owner):
        pick = owner == name
        v = np.concatenate([P[F[pick]], corner_n[pick], corner_uv[pick]], 2)
        built[name] = {0: v}
    return built, [gun]


def _corner_normals(mesh, limit=32):
    """Averaged across shallow angles, so tubes shade round and boxes stay flat."""
    n, area = mesh.face_normals, mesh.area_faces
    around = [[] for _ in mesh.vertices]
    for t, tri in enumerate(mesh.faces):
        for v in tri:
            around[v].append(t)
    out = np.zeros((len(mesh.faces), 3, 3))
    least = np.cos(np.radians(limit))
    for t, tri in enumerate(mesh.faces):
        for c, v in enumerate(tri):
            near = np.array(around[v])
            near = near[n[near] @ n[t] > least]
            s = (n[near] * area[near, None]).sum(0)
            out[t, c] = s / max(np.linalg.norm(s), 1e-12)
    return out
