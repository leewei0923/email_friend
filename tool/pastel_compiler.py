"""Generate Laixin's pastel SVGs using only the Python standard library.

The supplied asset pack omits its referenced compiler. This project-local
implementation follows its 48-unit geometry and baked, deterministic texture
rules; it is not the original intobrand compiler. Existing artwork is copied
verbatim or adapted from its compiled paths, never traced from raster images.
Run from any directory: python tool/pastel_compiler.py
"""

import hashlib
import json
import math
from pathlib import Path
import random
import re
import shutil
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "tool/pastel_sources"
OUTPUT = ROOT / "assets/icons"
PALETTE = {
    "charcoal": "#171717",
    "cobalt": "#2347B8",
    "marigold": "#F4C44E",
    "rose": "#EA83A8",
    "pine": "#215C33",
    "vermilion": "#DB5A2A",
}
COPIES = {
    "mail": "mail-contact",
    "penpals": "users-community",
    "pen": "pen-craft",
    "search": "search-discovery",
    "starFill": "star-review",
}


def add(a, b):
    return a[0] + b[0], a[1] + b[1]


def unit(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    if length < 1e-8:
        raise ValueError("Consecutive skeleton points must be distinct")
    return dx / length, dy / length


def sample(points, closed=False, step=0.62):
    result = []
    pairs = list(zip(points, points[1:] + (points[:1] if closed else [])))
    for a, b in pairs:
        count = max(1, math.ceil(math.dist(a, b) / step))
        result.extend(
            (a[0] + (b[0] - a[0]) * i / count,
             a[1] + (b[1] - a[1]) * i / count)
            for i in range(count)
        )
    if not closed:
        result.append(tuple(points[-1]))
    return result


def loop(points):
    return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Z"


def grain(points, rng, roughness, wobble):
    """Sample the actual outline, then add bounded tooth along its normal."""
    points = sample(points, closed=True)
    result = []
    for i, p in enumerate(points):
        tangent = unit(points[i - 1], points[(i + 1) % len(points)])
        offset = rng.uniform(-roughness / 2, roughness / 2)
        offset += wobble * math.sin(i * 0.31) * 0.5
        result.append((p[0] - tangent[1] * offset,
                       p[1] + tangent[0] * offset))
    return result


def skeleton(value):
    if isinstance(value, list):
        return [tuple(p) for p in value]
    if value["type"] == "arc":
        start, end = map(math.radians, (value["start"], value["end"]))
        count = max(12, math.ceil(abs(end - start) * value["r"] / 1.2))
        return [(value["cx"] + value["r"] * math.cos(start + (end-start)*i/count),
                 value["cy"] + value["r"] * math.sin(start + (end-start)*i/count))
                for i in range(count + 1)]
    if value["type"] == "cubic":
        a, b, c, d = value["controls"]
        return [tuple((1-t)**3*a[k] + 3*(1-t)**2*t*b[k]
                      + 3*(1-t)*t*t*c[k] + t**3*d[k] for k in (0, 1))
                for t in (i / 48 for i in range(49))]
    raise ValueError(f"Unknown skeleton: {value}")


def stroke_outline(points, width, closed):
    """Offset sparse vertices before texturing, avoiding sharp inner loops."""
    sides = [[], []]
    for i, p in enumerate(points):
        before = unit(points[i - 1], p) if (closed or i) else unit(p, points[1])
        after = (unit(p, points[(i + 1) % len(points)])
                 if closed or i < len(points) - 1 else before)
        nx, ny = -before[1] - after[1], before[0] + after[0]
        length = math.hypot(nx, ny)
        if length < 1e-8:
            raise ValueError("Split reversing strokes into separate shapes")
        nx, ny = nx / length, ny / length
        denominator = max(0.67, nx * -after[1] + ny * after[0])
        distance = width / 2 / denominator
        for side, sign in zip(sides, (1, -1)):
            side.append((p[0] + sign * nx * distance,
                         p[1] + sign * ny * distance))
    if closed:
        return sides
    # Blunt, rounded wax-stick ends rather than triangular end caps.
    def cap(center, direction):
        angle = math.atan2(direction[1], direction[0])
        return [(center[0] + width/2*math.cos(angle + math.pi/2 - math.pi*i/8),
                 center[1] + width/2*math.sin(angle + math.pi/2 - math.pi*i/8))
                for i in range(1, 8)]
    end = cap(points[-1], unit(points[-2], points[-1]))
    start = cap(points[0], unit(points[1], points[0]))
    return [sides[0] + end + list(reversed(sides[1])) + start]


def compile_shape(shape, rng):
    points = skeleton(shape["pts"])
    width = shape.get("width", 3.8)
    closed = shape.get("closed", False)
    contours = stroke_outline(points, width, closed)
    data = "".join(loop(grain(p, rng, shape.get("roughness", 0.58),
                              shape.get("wobble", 0.25))) for p in contours)
    # Tiny transparent pores stay safely inside the stroke, away from corners.
    line = sample(points, closed)
    for _ in range(shape.get("pores", 2)):
        cx, cy = line[rng.randrange(len(line) // 5, len(line) * 4 // 5)]
        radius = rng.uniform(0.18, 0.30)
        pore = [(cx + radius*math.cos(i*math.tau/6),
                 cy + radius*math.sin(i*math.tau/6)) for i in range(6)]
        data += loop(pore)
    return data


def source_paths(slug):
    return [p.attrib.copy() for p in ET.parse(SOURCE / f"{slug}.svg").getroot()]


def transform(data, fn):
    # Bundled compiled paths use absolute M/L/Z exclusively.
    if re.search(r"[A-KN-Yac-z]", data):
        raise ValueError("Only compiled absolute polygon paths are supported")
    def replace(match):
        x, y = fn(float(match[1]), float(match[2]))
        return f"{x:.1f} {y:.1f}"
    return re.sub(r"(-?\d+(?:\.\d+)?) (-?\d+(?:\.\d+)?)", replace, data)


def write_svg(name, paths):
    for p in paths:
        p["fill-rule"] = "evenodd"
        coords = [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?", p["d"])]
        if not all(4.15 <= value <= 43.85 for value in coords):
            raise ValueError(f"{name} exceeds the safe live area")
    body = "\n".join("  <path " + " ".join(f'{k}="{v}"' for k, v in p.items())
                     + "/>" for p in paths)
    (OUTPUT / f"{name}.svg").write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" '
        'viewBox="0 0 48 48" fill="none">\n' + body + "\n</svg>\n",
        encoding="utf-8", newline="\n")


def main():
    # Check every required input before replacing any app assets.
    specs = json.loads((ROOT / "tool/pastel_icons.json").read_text("utf-8"))
    for slug in set(COPIES.values()) | {"arrow-forward"}:
        if not (SOURCE / f"{slug}.svg").is_file():
            raise FileNotFoundError(SOURCE / f"{slug}.svg")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, slug in COPIES.items():
        shutil.copyfile(SOURCE / f"{slug}.svg", OUTPUT / f"{name}.svg")

    person = source_paths("users-community")
    person = [person[0], person[2]]
    for p in person:
        p["d"] = transform(p["d"], lambda x, y: (
            24 + (x - 18.15) * 1.18, 24 + (y - 23.45) * 1.18))
        p["fill"] = PALETTE["rose"]
    write_svg("me", person)

    back = source_paths("arrow-forward")
    for p in back:
        p["d"] = transform(p["d"], lambda x, y: (48 - x, y))
    write_svg("back", back)
    chevron = source_paths("arrow-forward")[1:]
    for p in chevron:
        p["d"] = transform(p["d"], lambda x, y: (x - 9, y))
    write_svg("chev", chevron)

    star = source_paths("star-review")
    outline = star[0]["d"].split("Z")[0] + "Z"
    star[0]["d"] = outline + transform(
        outline, lambda x, y: (24+(x-24)*0.55, 24+(y-24)*0.55))
    write_svg("star", star)

    for icon in specs:
        seed = int.from_bytes(hashlib.sha256(icon["slug"].encode()).digest()[:8], "big")
        rng = random.Random(seed)
        paths = [{"d": compile_shape(s, rng), "fill": PALETTE[icon["color"]]}
                 for s in icon["shapes"]]
        write_svg(icon["slug"], paths)
    print(f"Generated {len(COPIES)} unchanged copies, 4 adaptations, {len(specs)} new icons.")


if __name__ == "__main__":
    main()
