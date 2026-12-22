#!/usr/bin/env python3
"""Writes data/tracks/coast.tres and canyon.tres. Edit the tables below and run it from anywhere.

A layout is a list of pieces driven one after the other from the start line: straights, and bends whose
curvature eases in and out, so there are no kinks. Two or more straights marked "free" are stretched by the
least amount that closes the loop. Plan coordinates are x east, y north (the game's z = -y).
"""
import math
import os

DS = 0.25


def straight(name, length, free=False, width=11.0):
    return {"name": name, "angle": 0.0, "length": length, "free": free, "width": width, "bank": 0.0}


def bend(name, angle, radius, ease=24.0, width=11.0, bank=0.03):
    """angle in degrees, left positive; radius of the middle part; ease = length of each transition."""
    a = math.radians(angle)
    ease = min(ease, abs(a) * radius * 0.9)
    return {"name": name, "angle": a, "radius": radius, "ease": ease,
            "length": abs(a) * radius + ease, "free": False, "width": width, "bank": bank}


def walk(pieces, heading=0.0):
    """Points every DS metres along the pieces: (x, y, curvature, piece index)."""
    x = y = 0.0
    out = []
    for n, p in enumerate(pieces):
        steps = max(1, round(p["length"] / DS))
        h = p["length"] / steps
        for i in range(steps):
            k = 0.0
            if p["angle"]:
                s = (i + 0.5) * h
                ramp = min(1.0, s / p["ease"], (p["length"] - s) / p["ease"])
                k = ramp * p["angle"] / (p["length"] - p["ease"])
            out.append((x, y, k, n))
            mid = heading + k * h * 0.5
            x += math.cos(mid) * h
            y += math.sin(mid) * h
            heading += k * h
    return out, (x, y), heading


def close(pieces):
    """Stretches the free straights (least squares of the changes) until the end meets the start."""
    total = sum(p["angle"] for p in pieces)
    assert abs(total - math.tau) < 1e-6, "turns add to %.1f degrees" % math.degrees(total)
    free = [p for p in pieces if p["free"]]
    for _ in range(4):
        _, (ex, ey), _ = walk(pieces)
        cols = []
        for p in free:
            a = 0.0
            for q in pieces:
                if q is p:
                    break
                a += q["angle"]
            cols.append((math.cos(a), math.sin(a)))
        sxx = sum(c * c for c, _ in cols)
        sxy = sum(c * s for c, s in cols)
        syy = sum(s * s for _, s in cols)
        det = sxx * syy - sxy * sxy
        lx = (-ex * syy + ey * sxy) / det
        ly = (-ey * sxx + ex * sxy) / det
        for p, (c, s) in zip(free, cols):
            p["length"] += c * lx + s * ly
    for p in free:
        assert p["length"] > 10.0, "free straight %s came out %.0f m" % (p["name"], p["length"])


def build(t):
    pieces = t["pieces"]
    close(pieces)
    fine, _, _ = walk(pieces)
    length = len(fine) * DS
    # Where each piece begins and ends, in metres from the start line.
    span = {}
    for i, (_, _, _, n) in enumerate(fine):
        a, b = span.get(n, (i * DS, i * DS))
        span[n] = (a, (i + 1) * DS)
    by_name = {p["name"]: span[n] for n, p in enumerate(pieces)}

    def at(key):
        """A place: (piece name, share of the piece)."""
        a, b = by_name[key[0]]
        return a + (b - a) * key[1]

    keys = sorted((at(k[:2]), k[2]) for k in t["heights"])
    keys = [(keys[-1][0] - length, keys[-1][1])] + keys + [(keys[0][0] + length, keys[0][1])]

    def line(s):
        for (a, ya), (b, yb) in zip(keys, keys[1:]):
            if a <= s <= b:
                return ya + (yb - ya) * (s - a) / max(b - a, 1e-6)
        return keys[0][1]

    crests = [at(c) for c in t.get("crests", [])]

    def mean(s, reach):
        return sum(line((s + reach * j / 8.0) % length) for j in range(-8, 9)) / 17.0

    def height(s):
        # A track with jumps keeps them sharp here, because it asks Track to round very little.
        if "crests" not in t:
            return line(s)
        near = min(abs((s - c + length / 2) % length - length / 2) for c in crests)
        w = max(0.0, min(1.0, (22.0 - near) / 10.0))
        return mean(s, 14.0) * (1.0 - w) + mean(s, 2.0) * w

    # Control points: close together where it bends tightly or the height breaks, far apart on straights.
    places = [0.0]
    s = 0.0
    while True:
        k = max(abs(fine[int(u / DS) % len(fine)][2]) for u in [s + d for d in range(0, 21, 2)])
        gap = 9.0 if k > 1 / 25.0 else (13.0 if k > 1 / 60.0 else 20.0)
        if any(abs(s + gap * 0.5 - at(c)) < 24.0 for c in t.get("crests", [])):
            gap = min(gap, 6.0)
        s += gap
        if s > length - gap * 0.6:
            break
        places.append(s)
    # Spread the remainder over the last few gaps.
    tail = length - places[-1]
    want = places[-1] - places[-2]
    for j in range(1, 6):
        places[-j] += (tail - want) * (6 - j) / 6.0

    pts, widths, banks = [], [], []
    ox, oy = t["start"]
    for s in places:
        x, y, k, n = fine[int(s / DS) % len(fine)]
        pts.append((ox + x, height(s), -(oy + y)))
        # Width and bank blend over 40 m so that pieces do not step.
        w = b = 0.0
        for d in range(-20, 21, 4):
            _, _, kk, m = fine[int((s + d) / DS) % len(fine)]
            w += pieces[m]["width"]
            b += pieces[m]["bank"] * max(-1.0, min(1.0, kk * 40.0))
        widths.append(w / 11)
        banks.append(b / 11)
    # The start area is wide, flat and straight.
    for i, s in enumerate(places):
        if s <= 105.0 or s >= length - 65.0:
            widths[i] = 13.0
            banks[i] = 0.0
    zones = [(at(a) / length, at(b) / length, surface) for a, b, surface in t["zones"]]
    return length, pts, widths, banks, zones


def write(t, path):
    length, pts, widths, banks, zones = build(t)
    f3 = lambda v: "%.3f" % (v + 0.0)
    zone_text = ", ".join('{\n"from": %.4f,\n"to": %.4f,\n"surface": &"%s"\n}' % z for z in zones)
    with open(path, "w") as f:
        f.write('[gd_resource type="Resource" script_class="TrackDef" load_steps=2 format=3]\n\n')
        f.write('[ext_resource type="Script" path="res://src/track/track_def.gd" id="1"]\n\n')
        f.write('[resource]\nscript = ExtResource("1")\n')
        f.write('id = &"%s"\ntitle = "%s"\nlook = &"%s"\nblurb = "%s"\n' % (t["id"], t["title"], t["id"], t["blurb"]))
        if "height_reach" in t:
            f.write("height_reach = %d\n" % t["height_reach"])
        f.write("points = PackedVector3Array(%s)\n" % ", ".join(f3(v) for p in pts for v in p))
        f.write("widths = PackedFloat32Array(%s)\n" % ", ".join(f3(v) for v in widths))
        f.write("banks = PackedFloat32Array(%s)\n" % ", ".join(f3(v) for v in banks))
        f.write("zones = Array[Dictionary]([%s])\n" % zone_text)
    print("%s: %.0f m, %d points, free %s" % (t["id"], length, len(pts),
          ", ".join("%s %.0f" % (p["name"], p["length"]) for p in t["pieces"] if p["free"])))


# Counterclockwise: the sea is on the right all the way up the east side.
COAST = {
    "id": "coast",
    "title": "Skerry Coast",
    "blurb": "Fast sweepers along the sea, a quick chicane and one gravel run past the dunes.",
    "start": (-39.0, -188.0),
    "pieces": [
        straight("grid", 108.0, width=13.0),
        bend("harbour", 90, 46, 30, width=12.0, bank=0.045),
        straight("quay", 5),
        bend("swell_out", -12, 90, 24),
        bend("swell", 27, 68, 26, width=11.5, bank=0.035),
        bend("swell_back", -15, 95, 24),
        straight("strand", 8, width=11.5),
        bend("chicane_in", 27, 35, 18, width=11.0, bank=0.0),
        bend("chicane_mid", -54, 34, 22, width=11.0, bank=0.0),
        bend("chicane_out", 27, 35, 18, width=11.0, bank=0.0),
        straight("point", 6),
        bend("lighthouse", 90, 42, 30, width=12.0, bank=0.045),
        straight("clifftop", 100, free=True, width=12.0),
        bend("hairpin", 180, 21, 26, width=12.5, bank=0.04),
        straight("dune_top", 40, width=11.0),
        bend("dunes_in", -90, 34, 28),
        straight("dunes", 8),
        bend("dunes_out", -90, 46, 32),
        straight("heath", 50, free=True),
        bend("chapel", 90, 40, 30, width=11.5, bank=0.04),
        straight("lane", 20, free=True),
        bend("home", 90, 52, 34, width=12.0, bank=0.04),
        straight("approach", 68, width=13.0),
    ],
    "heights": [
        ("grid", 0.0, 1.0), ("harbour", 1.0, 1.0), ("swell_out", 0.5, 2.0), ("swell", 1.0, 8.0),
        ("swell_back", 1.0, 9.0), ("chicane_mid", 0.5, 4.0), ("lighthouse", 0.5, 2.0),
        ("hairpin", 0.0, 4.0), ("dune_top", 1.0, 5.5), ("dunes_out", 1.0, 2.5), ("chapel", 0.5, 3.5),
        ("approach", 0.0, 1.0),
    ],
    "zones": [
        (("grid", 0.0), ("dune_top", 0.3), "tarmac"),
        (("dune_top", 0.3), ("chapel", 0.0), "gravel"),
        (("chapel", 0.0), ("approach", 1.0), "tarmac"),
    ],
}

# Two switchbacks up the east wall, then two jumps on the way back down.
CANYON = {
    "id": "canyon",
    "title": "Ember Canyon",
    "blurb": "Red rock switchbacks on loose gravel, and two crests that send the car flying at dusk.",
    "start": (-40.0, -155.0),
    "pieces": [
        straight("grid", 105.0, width=13.0),
        bend("gate", 90, 30, 26, width=11.5, bank=0.04),
        bend("ess_a", -36, 27, 18),
        bend("ess_b", 72, 26, 22),
        bend("ess_c", -36, 27, 18),
        straight("ledge", 10),
        bend("eagle", 180, 16.5, 20, width=12.0, bank=0.05),
        straight("shelf", 28, width=10.5),
        bend("anvil", -180, 16.5, 20, width=12.0, bank=0.05),
        straight("leap", 135, free=True, width=11.5),
        bend("rim", 90, 28, 26, width=11.5, bank=0.04),
        straight("mesa", 30, free=True, width=10.5),
        bend("drop_in", 90, 26, 24, width=11.5, bank=0.04),
        straight("plunge", 139, free=True, width=11.5),
        bend("kiln_in", -36, 30, 22),
        bend("kiln_out", 36, 30, 22),
        straight("wash", 7),
        bend("home", 90, 30, 26, width=12.0, bank=0.04),
        straight("approach", 70, width=13.0),
    ],
    "heights": [
        ("grid", 0.0, 0.0), ("gate", 0.3, 0.0), ("ess_a", 0.5, 2.5), ("eagle", 0.0, 8.0),
        ("eagle", 1.0, 9.5), ("anvil", 1.0, 11.0),
        ("leap", 0.65, 16.6), ("leap", 0.83, 12.2), ("rim", 1.0, 11.6),
        ("drop_in", 1.0, 11.5), ("plunge", 0.60, 15.0), ("plunge", 0.79, 9.6),
        ("kiln_in", 0.0, 6.0), ("home", 0.0, 0.7), ("home", 0.6, 0.0),
    ],
    # Where the road breaks away: the two jumps. Track rounds heights over only 2 * reach samples.
    "crests": [("leap", 0.65), ("plunge", 0.60)],
    "height_reach": 2,
    "zones": [
        (("grid", 0.0), ("grid", 0.6), "tarmac"),
        (("grid", 0.6), ("approach", 0.6), "gravel"),
        (("approach", 0.6), ("approach", 1.0), "tarmac"),
    ],
}

if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for track in (COAST, CANYON):
        write(track, os.path.join(root, "data", "tracks", track["id"] + ".tres"))
