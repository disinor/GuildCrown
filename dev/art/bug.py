#!/usr/bin/env python3
"""Draws media/bug.tga: a white beetle with its own transparency, 64x64, like the other glyphs.
Usage: python3 dev/art/bug.py (from the addon folder)."""
import math
import os
import struct

SIZE, SUB = 64, 4
# Legs and feelers: lines of points, right side only; the left side is the mirror.
LINES = [
    [(41, 28), (50, 24), (52, 15)],
    [(43, 38), (56, 38)],
    [(41, 47), (50, 51), (52, 59)],
    [(35, 13), (38, 7), (43, 4)],
]


def near(x, y, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - a[0] - t * dx, y - a[1] - t * dy)


def inside(x, y):
    x = 32 + abs(x - 32)
    head = ((x - 32) / 9) ** 2 + ((y - 18) / 7.5) ** 2 <= 1 and y < 20
    body = ((x - 32) / 13.5) ** 2 + ((y - 39) / 19) ** 2 <= 1 and y > 23
    if body and x - 32 < 1.5 and y > 28:
        return False  # the line between the wings
    if body and math.hypot(x - 38.5, y - 40) < 2.8:
        return False  # spots
    return head or body or any(near(x, y, l[i], l[i + 1]) <= 2 for l in LINES for i in range(len(l) - 1))


def main():
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28))
    for y in range(SIZE):
        for x in range(SIZE):
            n = sum(inside(x + (i + .5) / SUB, y + (j + .5) / SUB) for i in range(SUB) for j in range(SUB))
            out += bytes((255, 255, 255, round(255 * n / SUB ** 2)))
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "media", "bug.tga")
    open(path, "wb").write(out)


main()
