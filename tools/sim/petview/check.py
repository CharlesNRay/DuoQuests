"""Headless model check: builds every pet (Models.Pet) and monster (Models.Enemy, minions too) with
tools/sim/townview/shim.luau, then looks for parts that float off the body and draws each model from 4 sides.

usage (from tools/sim):  py -3 petview/check.py [pets|enemies|all] [outdir]
Prints one line per model with detached parts ("FLOAT  pet Drake: Wing (0.12 studs from the body)") and writes
outdir/<kind>_<id>.png (front, side, back-3/4, top). Exit code 1 when anything floats.

Shapes as Roblox draws them: a Ball part is always a sphere of the SMALLEST size axis (a long Ball body is round, so
legs/tails/heads placed for the long size float), a Cylinder lies along X with the smaller of Y/Z as diameter, a Block
with a Sphere SpecialMesh is an ellipsoid of its full size. Parts touch when a point of one lies inside the other
(with a small tolerance). Transparent glow shells (Transparency >= 0.7) and parts with the attribute Loose = true
(a floating halo) are left out: they are meant to float.
Needs ~/bin/luau.exe and matplotlib.
"""
import math, os, subprocess, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
WHAT = sys.argv[1] if len(sys.argv) > 1 else "all"
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)
LUAU = os.path.expanduser("~/bin/luau.exe")

def src(rel):
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()

run = [src("tools/sim/townview/shim.luau")]
run.append('''
Color3.fromHSV = function() return Color3.new(1, 1, 1) end
local C3meta = getmetatable(Color3.new())
C3meta.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
''')
for name, rel in [("Economy", "src/shared/Config/Economy.luau"), ("Enemies", "src/shared/Config/Enemies.luau"),
                  ("Minions", "src/shared/Config/Minions.luau"), ("Pets", "src/shared/Config/Pets.luau"),
                  ("PetDrafts", "src/shared/Config/PetDrafts.luau"),
                  ("Creatures", "src/client/Battle/Creatures.luau"), ("Models", "src/client/Battle/Models.luau")]:
    run.append('LOADERS["%s"] = function()\n%s\nend\n' % (name, src(rel)))
run.append('''
local Models = require("Models")
local function f(n) return string.format("%.4f", n) end
local function dump(kind, id, model)
	print("M\t" .. kind .. "\t" .. id)
	local root = model.PrimaryPart
	for _, p in ipairs(model:GetDescendants()) do
		local d = rawget(p, "__d")
		if d.CFrame and d.Size and p:IsA("BasePart") then
			local mesh = ""
			for _, c in ipairs(d.Children) do
				local cd = rawget(c, "__d")
				if cd.ClassName == "SpecialMesh" then mesh = tostring(cd.MeshType or "Enum.MeshType.Head") .. (cd.Scale and (":" .. f(cd.Scale.X) .. "," .. f(cd.Scale.Y) .. "," .. f(cd.Scale.Z)) or "") end
			end
			local c = d.CFrame
			local col = d.Color or Color3.new(0.6, 0.6, 0.6)
			print(table.concat({ "P", d.Name, d.ClassName, d.Shape and tostring(d.Shape) or "", mesh,
				f(c.p.X), f(c.p.Y), f(c.p.Z), f(c.r.X), f(c.r.Y), f(c.r.Z), f(c.u.X), f(c.u.Y), f(c.u.Z), f(c.b.X), f(c.b.Y), f(c.b.Z),
				f(d.Size.X), f(d.Size.Y), f(d.Size.Z), f(d.Transparency or 0), tostring(p == root),
				f(col.R), f(col.G), f(col.B), tostring(p:GetAttribute("Anim") or ""), tostring(p:GetAttribute("Loose") == true) }, "\\t"))
		end
	end
end
local WHAT = "__WHAT__"
if WHAT ~= "enemies" then
	local ids = {}
	for id in pairs(require("Pets").Defs) do table.insert(ids, id) end
	for id in pairs(require("PetDrafts").Defs) do table.insert(ids, id) end -- drafts (not in the game yet) are checked too
	table.sort(ids)
	for _, id in ipairs(ids) do dump("pet", id, Models.Pet(id)) end
end
if WHAT ~= "pets" then
	local ids = {}
	for id, def in pairs(require("Enemies")) do if type(def) == "table" and def.Look then table.insert(ids, id) end end
	for id, def in pairs(require("Minions")) do if type(def) == "table" and def.Look then table.insert(ids, id) end end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local ok, model = pcall(Models.Enemy, id)
		if ok then dump("enemy", id, model) else print("E\\t" .. id .. "\\t" .. tostring(model)) end
	end
end
'''.replace("__WHAT__", WHAT))
path = os.path.join(OUT, "run.luau")
open(path, "w", encoding="utf-8").write("\n".join(run))
res = subprocess.run([LUAU, path], capture_output=True, text=True, encoding="utf-8")
if res.returncode != 0:
    print(res.stdout[-3000:], res.stderr[-3000:])
    sys.exit(2)

models, cur = [], None
for line in res.stdout.splitlines():
    t = line.split("\t")
    if t[0] == "M":
        cur = {"kind": t[1], "id": t[2], "parts": []}
        models.append(cur)
    elif t[0] == "E":
        print("ERROR  %s: %s" % (t[1], t[2]))
    elif t[0] == "P" and cur is not None:
        v = [float(x) for x in t[5:20]]
        p = {"name": t[1], "cls": t[2], "shape": t[3].split(".")[-1] if t[3] else "Block", "mesh": t[4],
             "pos": np.array(v[0:3]), "R": np.array([v[3:6], v[6:9], v[9:12]]).T, "size": np.array(v[12:15]),
             "transp": float(t[20]), "root": t[21] == "true", "color": (float(t[22]), float(t[23]), float(t[24])),
             "anim": t[25] if len(t) > 25 else "", "loose": len(t) > 26 and t[26] == "true"}
        cur["parts"].append(p)

def kind_of(p):
    """(form, half extents) as Roblox draws it"""
    s = p["size"]
    mesh = p["mesh"]
    if mesh.startswith("Enum.MeshType.Sphere"):
        return "ellipsoid", s / 2
    if p["shape"] == "Ball":
        r = min(s) / 2
        return "ellipsoid", np.array([r, r, r])
    if p["shape"] == "Cylinder":
        r = min(s[1], s[2]) / 2
        return "cylinder", np.array([s[0] / 2, r, r])
    if p["cls"] == "WedgePart":
        return "wedge", s / 2
    return "box", s / 2

def inside(p, pts, tol):
    """which world points lie inside part p (grown by tol studs)"""
    local = (pts - p["pos"]) @ p["R"]  # columns of R are the part's axes
    form, h = p["form"], p["half"]
    if form == "box":
        return np.all(np.abs(local) <= h + tol, axis=1)
    if form == "wedge":
        ok = np.all(np.abs(local) <= h + tol, axis=1)
        # slope: from bottom-back to top-front; inside when z/hz >= y/hy roughly (y up, -z front)
        return ok & ((local[:, 1] / max(h[1], 1e-6)) <= (local[:, 2] / max(h[2], 1e-6)) + 1 + tol / max(min(h[1], h[2]), 1e-6))
    if form == "ellipsoid":
        g = h + tol
        return np.sum((local / g) ** 2, axis=1) <= 1
    if form == "cylinder":
        g = h + tol
        return (np.abs(local[:, 0]) <= g[0]) & ((local[:, 1] / g[1]) ** 2 + (local[:, 2] / g[2]) ** 2 <= 1)
    return np.zeros(len(pts), bool)

def samples(p, n=7):
    """points filling part p (surface and inside)"""
    form, h = p["form"], p["half"]
    g = np.linspace(-1, 1, n)
    grid = np.array(np.meshgrid(g, g, g)).reshape(3, -1).T
    if form in ("ellipsoid",):
        grid = grid[np.sum(grid ** 2, axis=1) <= 1.0001]
    elif form == "cylinder":
        grid = grid[grid[:, 1] ** 2 + grid[:, 2] ** 2 <= 1.0001]
    local = grid * h
    return local @ p["R"].T + p["pos"]

def gap(a, b):
    """rough distance between two parts (0 when they touch)"""
    pa, pb = a["pts"], b["pts"]
    d = np.sqrt(((pa[:, None, :] - pb[None, :, :]) ** 2).sum(-1)).min()
    return d

problems = 0
for m in models:
    parts = [p for p in m["parts"] if p["transp"] < 0.7 and not p["loose"]]  # Loose attribute = meant to float
    for p in m["parts"]:
        p["form"], p["half"] = kind_of(p)
        p["pts"] = samples(p)
    scale = max(1e-3, max(float(np.max(p["half"])) for p in m["parts"]))
    tol = max(0.02, scale * 0.04)
    n = len(parts)
    adj = [set() for _ in range(n)]
    for i in range(n):
        for j in range(i + 1, n):
            a, b = parts[i], parts[j]
            if inside(b, a["pts"], tol).any() or inside(a, b["pts"], tol).any():
                adj[i].add(j)
                adj[j].add(i)
    rootIdx = next((i for i, p in enumerate(parts) if p["root"]), 0)
    seen, stack = {rootIdx}, [rootIdx]
    while stack:
        i = stack.pop()
        for j in adj[i]:
            if j not in seen:
                seen.add(j)
                stack.append(j)
    loose = [i for i in range(n) if i not in seen]
    m["loose"] = set()
    if loose:
        body = [parts[i] for i in seen]
        lines = []
        for i in loose:
            p = parts[i]
            d = min(gap(p, b) for b in body)
            m["loose"].add(id(p))
            lines.append("%s%s %.2f" % (p["name"], ("/" + p["anim"]) if p["anim"] else "", d))
        problems += 1
        print("FLOAT  %s %s (size %.1f): %s" % (m["kind"], m["id"], scale * 2, ", ".join(lines)))
    # below the ground: a walking model should stand on y = 0 (pets are placed by their lowest point anyway)
    low = min(float((p["pts"][:, 1]).min()) for p in m["parts"])
    m["low"] = low

print("checked %d models, %d with loose parts" % (len(models), problems))

# pictures: 4 views, parts drawn as projected sample hulls, far parts first; loose parts outlined red
try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Polygon
    from scipy.spatial import ConvexHull  # noqa
    HAVE_HULL = True
except Exception:
    HAVE_HULL = False

def hull2d(xy):
    # monotone chain
    pts = sorted(set(map(tuple, np.round(xy, 4))))
    if len(pts) < 3:
        return np.array(pts)
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return np.array(lower[:-1] + upper[:-1])

def surface(p, n=14):
    form, h = p["form"], p["half"]
    if form == "box" or form == "wedge":
        g = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
    else:
        u = np.linspace(0, 2 * math.pi, n)
        v = np.linspace(-math.pi / 2, math.pi / 2, n // 2)
        if form == "ellipsoid":
            g = np.array([[math.cos(a) * math.cos(b), math.sin(b), math.sin(a) * math.cos(b)] for a in u for b in v])
        else:
            g = np.array([[x, math.cos(a), math.sin(a)] for x in (-1, 1) for a in u])
    return (g * h) @ p["R"].T + p["pos"]

VIEWS = [("front", 0), ("side", 90), ("back 3/4", 145), ("top", None)]
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon
only = os.environ.get("ONLY")
for m in models:
    if only and m["id"] not in only.split(","):
        continue
    if os.environ.get("PICS", "loose") == "loose" and not m["loose"]:
        continue
    fig, axes = plt.subplots(1, 4, figsize=(12, 3.4))
    for ax, (title, yaw) in zip(axes, VIEWS):
        polys = []
        for p in m["parts"]:
            s = surface(p)
            if yaw is None:  # top: x right, -z up the page
                xy = np.c_[s[:, 0], -s[:, 2]]
                depth = s[:, 1].mean()
            else:
                a = math.radians(yaw)
                # camera in front (-Z side) turned by yaw round the model
                right = np.array([math.cos(a), 0, math.sin(a)])
                toward = np.array([math.sin(a), 0, -math.cos(a)])
                xy = np.c_[s @ right, s[:, 1]]
                depth = -(s @ toward).mean()
            polys.append((depth, hull2d(xy), p))
        polys.sort(key=lambda t: t[0])
        for _, h, p in polys:
            if len(h) >= 3:
                loose = id(p) in m["loose"]
                ax.add_patch(Polygon(h, closed=True, facecolor=p["color"], alpha=max(0.15, 1 - p["transp"]),
                                     edgecolor="red" if loose else (0, 0, 0, 0.35), linewidth=2 if loose else 0.4))
        ax.set_title(title, fontsize=9)
        ax.set_aspect("equal")
        ax.autoscale_view()
        ax.axhline(0, color="#8a6", linewidth=0.6) if yaw is not None else None
        ax.set_xticks([]); ax.set_yticks([])
    fig.suptitle("%s %s%s" % (m["kind"], m["id"], "  (red = not touching the body)" if m["loose"] else ""), fontsize=10)
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, "%s_%s.png" % (m["kind"], m["id"])), dpi=90)
    plt.close(fig)

sys.exit(1 if problems else 0)
