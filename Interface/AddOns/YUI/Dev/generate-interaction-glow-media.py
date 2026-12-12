"""Rebuild the original InteractionGlow alpha masks.

Run with Python 3.10+ from any directory. Pass --check to compare the generated
bytes with the Media directory. The generator uses only the standard library.
Coordinates are in UI units with Y increasing down, independent of resolution.
"""

import argparse
import math
from pathlib import Path
import struct


MEDIA = Path(__file__).resolve().parents[1] / "Components" / "InteractionGlow" / "Media"


def clamp(value):
    return max(0.0, min(1.0, value))


def gaussian(value, sigma):
    return math.exp(-0.5 * (value / sigma) ** 2)


def line_distance(x, y, start, end):
    dx = end[0] - start[0]
    dy = end[1] - start[1]
    length_squared = dx * dx + dy * dy
    px, py = x - start[0], y - start[1]
    t = clamp((px * dx + py * dy) / length_squared) if length_squared else 0.0
    return math.hypot(px - dx * t, py - dy * t)


class Mask:
    def __init__(self, pixels, units, *, rgb_from_alpha=False):
        self.width, self.height = pixels
        self.unit_x, self.unit_y = units
        self.step_x = self.unit_x / self.width
        self.step_y = self.unit_y / self.height
        self.alpha = [0.0] * (self.width * self.height)
        self.edge = (self.step_x + self.step_y) / 4
        self.rgb_from_alpha = rgb_from_alpha

    def sample(self, bounds):
        left, top, right, bottom = bounds
        x0 = max(0, math.floor((left + self.unit_x / 2) / self.step_x))
        x1 = min(self.width, math.ceil((right + self.unit_x / 2) / self.step_x))
        y0 = max(0, math.floor((top + self.unit_y / 2) / self.step_y))
        y1 = min(self.height, math.ceil((bottom + self.unit_y / 2) / self.step_y))
        for row in range(y0, y1):
            y = (row + 0.5) * self.step_y - self.unit_y / 2
            for column in range(x0, x1):
                x = (column + 0.5) * self.step_x - self.unit_x / 2
                yield row * self.width + column, x, y

    def apply(self, profile):
        bounds = (-self.unit_x / 2, -self.unit_y / 2, self.unit_x / 2, self.unit_y / 2)
        for index, x, y in self.sample(bounds):
            self.alpha[index] = clamp(self.alpha[index] + profile(x, y))

    def path(self, points, width, light, halo=0.0, softness=1.0):
        # Resolve joins within one stroke before combining it with other details.
        stroke = {}
        radius = width / 2
        margin = radius + (3.3 * softness if halo else self.edge)
        for start, end in zip(points, points[1:]):
            bounds = (min(start[0], end[0]) - margin, min(start[1], end[1]) - margin,
                      max(start[0], end[0]) + margin, max(start[1], end[1]) + margin)
            for index, x, y in self.sample(bounds):
                distance = line_distance(x, y, start, end) - radius
                core = light * clamp((self.edge - distance) / (2 * self.edge))
                bloom = halo * gaussian(max(0, distance), softness) if halo else 0
                opacity = core + bloom
                if opacity > stroke.get(index, 0):
                    stroke[index] = opacity
        for index, opacity in stroke.items():
            self.alpha[index] = min(1.0, self.alpha[index] + opacity)

    def arc(self, rx, ry, start, end, width, light, halo=0.0, softness=1.0, x=0, y=0):
        steps = max(8, math.ceil(max(rx, ry) * (end - start) / 2))
        points = []
        for index in range(steps + 1):
            angle = start + (end - start) * index / steps
            points.append((x + rx * math.cos(angle), y + ry * math.sin(angle)))
        self.path(points, width, light, halo, softness)

    def diamond(self, radius, width, light, halo, softness):
        self.path([(0, -radius), (radius, 0), (0, radius), (-radius, 0), (0, -radius)],
                  width, light, halo, softness)

    def tga(self):
        # TGA type 2, 32-bit BGRA, eight attribute bits, lower-left origin.
        header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0,
                             self.width, self.height, 32, 8)
        pixels = bytearray()
        for row in range(self.height - 1, -1, -1):
            offset = row * self.width
            for value in self.alpha[offset:offset + self.width]:
                alpha = round(255 * value)
                rgb = alpha if self.rgb_from_alpha else 255
                pixels.extend((rgb, rgb, rgb, alpha))
        return header + pixels


def player_cutout():
    mask = Mask((128, 128), (2, 2), rgb_from_alpha=True)

    def coverage(x, y):
        edge = clamp((math.hypot(x, y) - 0.54) / 0.25)
        # Keep the cue faintly visible even when the cutout covers it completely.
        return (42 + 213 * edge * edge * (3 - 2 * edge)) / 255

    mask.apply(coverage)
    return mask


def reticle():
    # Center the stroke with 6.5 units of offset on each axis so the entire halo fits.
    mask = Mask((128, 128), (38, 38))
    mask.path([(-7.6, 7.5), (-7.6, -1.4), (-1.7, -7.8), (7.5, -7.8)],
              3.0, 0.92, 0.45, 2.8)
    mask.path([(-2.5, -0.4), (1.2, -3.7), (5.6, -3.7)], 1.35, 0.52, 0.19, 1.7)
    return mask


def ring():
    mask = Mask((256, 256), (102, 102))
    mask.arc(38, 38, 0, math.tau, 2.25, 0.91, 0.48, 2.6)
    return mask


def pillar():
    mask = Mask((64, 256), (110, 300))

    def body(x, y):
        # The last ten units extend below the landing point and disappear into it.
        travel = clamp((y + 150) / 290)
        fade = 0.0 if y <= -147 else travel ** 1.65 * clamp((150 - y) / 10)
        width = 0.73 + 0.27 * travel
        return fade * (0.87 * gaussian(x, 2.5 * width)
                       + 0.37 * gaussian(x, 6.4 * width)
                       + 0.16 * gaussian(x, 14 * width))

    mask.apply(body)
    return mask


def pillar_landing():
    mask = Mask((256, 128), (135, 92))
    mask.apply(lambda x, y: (
        0.37 * gaussian(x, 22) * gaussian(y, 14.0)
        + 0.67 * gaussian(x, 7.2) * gaussian(y, 5.1)
        + 0.83 * gaussian(x, 2.3) * gaussian(y, 2.0)
        + 0.40 * gaussian(x, 17.5) * gaussian(y, 1.15)
    ) * clamp((67.5 - abs(x)) / 8) * clamp((46 - abs(y)) / 8))
    mask.arc(24, 8.4, 0, math.tau, 1.40, 0.42, 0.15, 2.15, y=2.2)
    return mask


def pillar_wisp():
    mask = Mask((32, 128), (16, 61))

    def thread(x, y):
        travel = clamp((y + 30.5) / 61)
        curve = 3.1 * math.sin(math.pi * travel) - 0.65 + 0.95 * travel
        weight = math.sin(math.pi * travel) ** 1.4
        return 0.72 * weight * gaussian(x - curve, 0.8 + 0.92 * travel)

    mask.apply(thread)
    return mask


def star():
    mask = Mask((128, 128), (62, 62))

    def sparkle(x, y):
        horizontal = gaussian(y, 1.05) * clamp(1 - abs(x) / 15) ** 0.85
        vertical = gaussian(x, 0.84) * clamp(1 - abs(y) / 20) ** 0.90
        bloom = 0.49 * gaussian(x, 7.3) * gaussian(y, 8.8)
        core = 0.88 * gaussian(x, 2.35) * gaussian(y, 2.60)
        light = 0.76 * horizontal + 0.86 * vertical + bloom + core
        return light * clamp((31 - abs(x)) / 5) * clamp((31 - abs(y)) / 5)

    mask.apply(sparkle)
    return mask


def star_haze():
    mask = Mask((128, 128), (108, 104))
    mask.apply(lambda x, y: 0.25 * gaussian(x, 19) * gaussian(y, 20)
               * clamp((54 - abs(x)) / 11) * clamp((52 - abs(y)) / 11))
    return mask


def pin_diamond():
    mask = Mask((128, 128), (39, 39))
    mask.diamond(9.8, 1.85, 0.94, 0.47, 2.25)
    mask.apply(lambda x, y: 0.96 * gaussian(x, 1.45) * gaussian(y, 1.45))
    return mask


def pin_tail():
    mask = Mask((32, 64), (15, 23))
    # The centerline remains luminous up to the bottom edge (the fixed tip).
    mask.apply(lambda x, y: clamp((y + 11.5) / 1.4)
               * (0.81 * gaussian(x, 0.81) + 0.38 * gaussian(x, 2.02)))
    return mask


def jade_segment():
    mask = Mask((128, 128), (50, 50))
    start, end = -math.pi / 2 - 0.35, -math.pi / 2 + 0.35
    mask.arc(46.5, 46.5, start, end, 6.0, 0.75, 0.45, 2.4, y=46.5)
    mask.arc(48.65, 48.65, start + 0.033, end - 0.033, 1.3, 0.70, 0.15, 1.1, y=46.5)
    return mask


def cubic_path(start, sections):
    points = [start]
    for a, b, end in sections:
        for index in range(1, 13):
            t = index / 12
            u = 1 - t
            points.append(tuple(u ** 3 * p + 3 * u * u * t * q + 3 * u * t * t * r + t ** 3 * s
                                for p, q, r, s in zip(start, a, b, end)))
        start = end
    return points


def cloud_motifs():
    mask = Mask((256, 256), (133, 133))
    curl = cubic_path((-16, 8), [
        ((-13, 1), (-7, -2), (-0.8, 0.3)),
        ((-2, -5), (3, -12), (9, -8.8)),
        ((17, -5), (14, 4), (8.1, 2.2)),
        ((4.1, 1.5), (4.9, -3.4), (8.4, -2.8)),
    ])
    wake = cubic_path((-12.8, 9), [
        ((-7.2, 5.9), (-2.7, 8.2), (5.0, 5.5)),
    ])
    for index in range(4):
        angle = math.pi / 4 + index * math.pi / 2
        cx, cy = math.cos(angle), math.sin(angle)
        size = 1 if index % 2 == 0 else 0.76
        light = 0.96 if index % 2 == 0 else 0.59

        def place(points):
            return [(cx * (46 - y * size) - cy * x * size,
                     cy * (46 - y * size) + cx * x * size) for x, y in points]

        mask.path(place(curl), 3.25 * size, light, 0.35 * light, 2.05)
        mask.path(place(wake), 1.2, 0.50 * light, 0.14, 1.55)
    return mask


def twin_arcs():
    mask = Mask((256, 256), (134, 134))
    for center in (0, math.pi):
        mask.arc(51, 43.5, center - 0.64, center + 0.64, 2.95, 0.95, 0.42, 2.5)
    return mask


def scope_frame():
    mask = Mask((256, 256), (143, 143))
    for side in (-1, 1):
        center = 0 if side == 1 else math.pi
        mask.arc(53.4, 53.4, center - 0.66, center + 0.66, 1.18, 0.33, 0.19, 2.45)
        for sign in (-1, 1):
            reach = 57 if sign < 0 else 54
            points = [(side * 17, sign * 47), (side * 34, sign * 47),
                      (side * reach, sign * 24), (side * reach, sign * 14)]
            mask.path(points, 2.45, 0.92, 0.39, 2.25)
            mask.path([(side * 21, sign * 41), (side * 32, sign * 41),
                       (side * (reach - 9), sign * 26)], 3.8, 0.17, 0.11, 2.05)
            mask.path([(side * 39, sign * 44), (side * (reach - 5), sign * 33)],
                      1.48, 0.68, 0.25, 1.65)
    return mask


def scope_ticks():
    mask = Mask((256, 256), (112, 112))
    for side in (-1, 1):
        mask.path([(side * 37, 0), (side * 47, 0)], 1.35, 0.84, 0.26, 1.8)
        mask.path([(side * 42, -4), (side * 42, 4)], 1.22, 0.74, 0.25, 1.7)
        mask.path([(side * 10, 38), (side * 13, 38)], 1.45, 0.71, 0.19, 1.55)
        mask.path([(side * 5, 38), (side * 7, 38)], 1.45, 0.58, 0.15, 1.35)
    return mask


def scope_cursor():
    mask = Mask((64, 128), (30, 40))
    mask.path([(3.5, -11), (-3.5, -5.8), (-3.5, 5.8), (3.5, 11)],
              2.18, 0.94, 0.40, 1.85)
    return mask


def scope_mark():
    mask = Mask((32, 32), (18, 18))
    mask.diamond(2.9, 1.39, 0.99, 0.37, 1.15)
    return mask


def shuffle():
    mask = Mask((64, 64), (32, 32))
    mask.path([(-12, -6), (-7, -6), (5, 6), (11, 6)], 2.2, 0.93, 0.28, 1.4)
    mask.path([(7, 2), (11, 6), (7, 10)], 2.0, 0.92, 0.24, 1.2)
    mask.path([(-12, 6), (-7, 6), (-3.5, 2.5)], 2.2, 0.93, 0.28, 1.4)
    mask.path([(2.5, -3.5), (5, -6), (11, -6)], 2.2, 0.93, 0.28, 1.4)
    mask.path([(7, -10), (11, -6), (7, -2)], 2.0, 0.92, 0.24, 1.2)
    return mask


def style_thumbnails():
    sheet = Mask((128, 128), (128, 128))

    def stamp(builder, width=32, height=32, offset_x=0, offset_y=0, flip_x=False, flip_y=False):
        return (builder, width, height, offset_x, offset_y, flip_x, flip_y)

    patterns = [
        [stamp(reticle, 11, 10, 7 * side_x, 7 * side_y, side_x > 0, side_y > 0)
         for side_x in (-1, 1) for side_y in (-1, 1)],
        [stamp(ring)],
        [stamp(pillar, 10, 26, 0, -2), stamp(pillar_landing, 23, 12, 0, 9)],
        [stamp(star, 20, 20, 1, -3), stamp(star, 12, 12, -8, 7), stamp(star, 10, 10, 8, 6)],
        [stamp(pin_diamond, 17, 17, 0, -6), stamp(pin_tail, 5, 13, 0, 7)],
        [stamp(ring, 20, 20), stamp(ring)],
        [stamp(ring, 26, 26), stamp(jade_segment, 14, 14, 0, -9), stamp(jade_segment, 14, 14, 0, 9, flip_y=True)],
        [stamp(ring, 27, 27), stamp(cloud_motifs)],
        [stamp(twin_arcs)],
        [stamp(scope_frame), stamp(scope_mark, 8, 8)],
        [stamp(shuffle)],
    ]
    sources = {}
    for index, layers in enumerate(patterns):
        cell_x, cell_y = (index % 4) * 32, (index // 4) * 32
        for builder, width, height, x, y, flip_x, flip_y in layers:
            if builder not in sources:
                sources[builder] = builder()
            source = sources[builder]
            for row in range(height):
                sy = min(source.height - 1, int((row + 0.5) * source.height / height))
                if flip_y:
                    sy = source.height - 1 - sy
                for column in range(width):
                    sx = min(source.width - 1, int((column + 0.5) * source.width / width))
                    if flip_x:
                        sx = source.width - 1 - sx
                    px, py = 16 - width // 2 + x + column, 16 - height // 2 + y + row
                    if 0 < px < 31 and 0 < py < 31:
                        target = (cell_y + py) * sheet.width + cell_x + px
                        sheet.alpha[target] = clamp(sheet.alpha[target] + source.alpha[sy * source.width + sx])
    return sheet


ASSETS = {
    "player-cutout": player_cutout,
    "reticle-corner": reticle,
    "ring": ring,
    "pillar": pillar,
    "pillar-landing": pillar_landing,
    "pillar-wisp": pillar_wisp,
    "starlight-star": star,
    "starlight-haze": star_haze,
    "pin-diamond": pin_diamond,
    "pin-tail": pin_tail,
    "jade-segment": jade_segment,
    "cloud-motifs": cloud_motifs,
    "twin-arcs": twin_arcs,
    "scope-frame": scope_frame,
    "scope-ticks": scope_ticks,
    "scope-cursor": scope_cursor,
    "scope-mark": scope_mark,
    "style-thumbnails": style_thumbnails,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check generated assets without writing")
    args = parser.parse_args()
    if not args.check:
        MEDIA.mkdir(parents=True, exist_ok=True)

    failures = []
    size = 0
    for name, draw in ASSETS.items():
        file = MEDIA / (name + ".tga")
        data = draw().tga()
        size += len(data) - 18
        if args.check:
            if not file.is_file() or file.read_bytes() != data:
                failures.append(file.name)
        else:
            file.write_bytes(data)
    if failures:
        parser.exit(1, "Missing or stale assets: " + ", ".join(failures) + "\n")
    action = "Verified" if args.check else "Generated"
    print(f"{action} {len(ASSETS)} original TGA textures ({size:,} RGBA bytes)")


if __name__ == "__main__":
    main()
