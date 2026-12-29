"""Runs tests/together.tscn (or another, named in SCENE, such as together_royale) as a host and a joiner, with a pretend internet between them.

    python3 tests/together.py [delay each way in ms] [jitter in ms] [share of packets lost] [godot]
"""
import heapq, os, random, select, socket, subprocess, sys, tempfile, time

delay, jitter, loss = (float(x) for x in (sys.argv[1:4] + ["0", "0", "0"][len(sys.argv[1:4]):]))
godot = sys.argv[4] if len(sys.argv) > 4 else "godot"
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
shared = tempfile.mkdtemp()


def start(role, *more):
    env = dict(os.environ, XDG_DATA_HOME=os.path.join(shared, role + "_data"))
    log = open(os.path.join(shared, role + ".log"), "w")
    return subprocess.Popen([godot, "--headless", "--path", root, "res://tests/%s.tscn" % os.environ.get("SCENE", "together"), "--", role, shared, *more], env=env, stdout=log, stderr=log)


front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
front.bind(("127.0.0.1", 0))
players = [start("host"), start("join", "127.0.0.1", str(front.getsockname()[1]))]
backs, waiting, count = {}, [], 0
stop = time.time() + 240
while any(p.poll() is None for p in players) and time.time() < stop:
    ready, _, _ = select.select([front, *backs.values()], [], [], .001)
    for s in ready:
        data, source = s.recvfrom(65536)
        if random.random() < loss:
            continue
        if s is front:
            if source not in backs:
                backs[source] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                backs[source].bind(("127.0.0.1", 0))
            out, to = backs[source], ("127.0.0.1", int(open(os.path.join(shared, "port")).read()))
        else:
            out, to = front, next(a for a, b in backs.items() if b is s)
        count += 1
        heapq.heappush(waiting, (time.time() + (delay + random.random() * jitter) / 1000, count, out, to, data))
    while waiting and waiting[0][0] <= time.time():
        _, _, out, to, data = heapq.heappop(waiting)
        out.sendto(data, to)
for p in players:
    if p.poll() is None:
        p.kill()
        print("FAIL  took too long")
bad = any(p.returncode for p in players)
for role in ["host", "join"]:
    text = open(os.path.join(shared, role + ".log")).read()
    print("\n".join(l for l in text.splitlines() if l.startswith(("ok ", "FAIL", role))))
    if "SCRIPT ERROR" in text:
        bad = True
        print("FAIL ", text[text.index("SCRIPT ERROR"):][:900])
sys.exit(bad)
