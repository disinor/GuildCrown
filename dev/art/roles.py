#!/usr/bin/env python3
"""Draws media/roles.tga: four round badges 64x64 in a row (tank, healer, melee, ranged) for the
boss fight picture. Usage: python3 dev/art/roles.py (from the addon folder)."""
import math
import os
import struct

SIZE, SUB = 64, 4
COLORS = [(89, 153, 255), (64, 200, 95), (240, 165, 60), (165, 120, 240)]


def bar(x, y, x1, y1, x2, y2, w):
    dx, dy = x2 - x1, y2 - y1
    t = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - x1 - t * dx, y - y1 - t * dy) <= w


def glyph(kind, x, y):
    if kind == 0:  # shield
        half = 12 if y < 32 else 12 * math.sqrt(max(0, 1 - ((y - 32) / 17) ** 2))
        return 18 <= y <= 49 and abs(x - 32) <= half
    if kind == 1:  # cross
        return (abs(x - 32) <= 4.5 and abs(y - 32) <= 14) or (abs(y - 32) <= 4.5 and abs(x - 32) <= 14)
    if kind == 2:  # sword
        return bar(x, y, 45, 18, 26, 37, 2.8) or bar(x, y, 21, 33, 31, 43, 2.2) or bar(x, y, 25, 39, 19, 45, 2.2)
    d = math.hypot(x - 32, y - 32)  # a four-pointed star
    a = math.atan2(y - 32, x - 32)
    return d <= 5 + 11 * abs(math.cos(2 * a)) ** 5


def main():
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE * 4, SIZE, 32, 0x28))
    for y in range(SIZE):
        for kind in range(4):
            for px in range(SIZE):
                c, n = [0, 0, 0], 0
                for i in range(SUB):
                    for j in range(SUB):
                        sx, sy = px + (i + .5) / SUB, y + (j + .5) / SUB
                        d = math.hypot(sx - 32, sy - 32)
                        if d > 31:
                            continue
                        p = (20, 16, 12) if d > 27 else (255, 255, 255) if glyph(kind, sx, sy) else COLORS[kind]
                        n += 1
                        c = [a + b for a, b in zip(c, p)]
                r, g, b = [round(v / n) if n else 0 for v in c]
                out += bytes((b, g, r, round(255 * n / SUB ** 2)))
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "media", "roles.tga")
    open(path, "wb").write(out)


main()
