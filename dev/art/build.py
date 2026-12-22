#!/usr/bin/env python3
"""Draws the window's pictures (needs Google Chrome):
  media/side_*.tga  the side menu, media/bg_*.tga  the emblem behind the pages.
"""
import os, random, struct, subprocess, sys, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "..", "media")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def read_png(path):
    data = open(path, "rb").read()
    pos, idat = 8, b""
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, color = struct.unpack(">IIBB", body[:10])
        elif kind == b"IDAT":
            idat += body
        pos += n + 12
    assert depth == 8 and color in (2, 6), (depth, color)
    bpp = 4 if color == 6 else 3
    raw, out, prev = zlib.decompress(idat), bytearray(), bytearray(w * bpp)
    for y in range(h):
        start = y * (w * bpp + 1)
        f, line = raw[start], bytearray(raw[start + 1:start + 1 + w * bpp])
        for i in range(len(line)):
            a = line[i - bpp] if i >= bpp else 0
            b, c = prev[i], prev[i - bpp] if i >= bpp else 0
            if f == 1: p = a
            elif f == 2: p = b
            elif f == 3: p = (a + b) >> 1
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                p = a if pa <= pb and pa <= pc else b if pb <= pc else c
            else: p = 0
            line[i] = (line[i] + p) & 255
        prev = line
        for i in range(0, len(line), bpp):
            out += line[i:i + 3] + (line[i + 3:i + 4] if bpp == 4 else b"\xff")
    return w, h, out


def write_tga(path, w, h, rgba):
    bgra = bytearray(rgba)
    bgra[0::4], bgra[2::4] = rgba[2::4], rgba[0::4]
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    open(path, "wb").write(head + bgra)


def shot(page, png, profile, w, h, extra=()):
    """One picture of a page. Chrome does not always start on a busy computer:
    a short wait and another try with a fresh profile."""
    for attempt in range(4):
        proc = subprocess.Popen([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
                                 "--user-data-dir=%s_%d_%d" % (profile, os.getpid(), attempt), "--window-size=%d,%d" % (w, h),
                                 "--default-background-color=00000000", "--screenshot=" + png, *extra, "file://" + page],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for _ in range(100):
                if os.path.exists(png) and open(png, "rb").read()[-8:-4] == b"IEND":
                    return
                time.sleep(0.1)
        finally:
            proc.terminate()  # it keeps running after the picture is written
            proc.wait(10)
    raise SystemExit("no picture from Chrome: " + page)


# The side menu: 190 x 616 on the screen, 256 x 1024 in the texture.
SIDE = """<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="256" height="1024" viewBox="0 0 190 616" preserveAspectRatio="none">
<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset=".45" stop-color="{mid}"/><stop offset=".85" stop-color="{low}"/><stop offset="1" stop-color="{low}"/></linearGradient>
<radialGradient id="fire" gradientUnits="userSpaceOnUse" cx="95" cy="590" r="210"><stop offset="0" stop-color="{fire}" stop-opacity=".95"/><stop offset=".45" stop-color="{fire}" stop-opacity=".35"/><stop offset="1" stop-color="{fire}" stop-opacity="0"/></radialGradient>
<radialGradient id="edge" gradientUnits="userSpaceOnUse" cx="95" cy="400" r="330"><stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".6"/></radialGradient>
<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency=".035 .02" numOctaves="4" seed="3"/><feColorMatrix type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -1.6 1.05"/></filter>
</defs>
<rect width="190" height="616" fill="url(#sky)"/>
<rect width="190" height="616" fill="url(#fire)"/>
<rect width="190" height="616" filter="url(#grain)" opacity=".55"/>
<g opacity=".46"><svg x="1" y="262" width="188" height="188" viewBox="-256 -256 512 512">{emblem}</svg></g>
{sparks}
<path d="M0,560 Q30,538 62,556 T120,566 T190,548 V616 H0Z" fill="{hill}" opacity=".75"/>
<path d="M0,584 Q40,566 84,586 T190,576 V616 H0Z" fill="#050403"/>
<rect width="190" height="616" fill="url(#edge)"/>
</svg>"""

SIDE_COLORS = {
    "horde": dict(top="#0d0604", mid="#260806", low="#4a0f08", fire="#e2491a", hill="#160504"),
    "alliance": dict(top="#04070f", mid="#07142e", low="#0d2858", fire="#3b83e6", hill="#040a18"),
}


def side(name):
    svg = open(os.path.join(HERE, name + ".svg")).read()
    emblem = svg[svg.index(">", svg.index("<svg")) + 1:svg.rindex("</svg>")]
    rnd, spark = random.Random(5), "#ffb45a" if name == "horde" else "#a9d0ff"
    sparks = "".join('<circle cx="%.1f" cy="%.1f" r="%.2f" fill="%s" opacity="%.2f"/>' % (
        rnd.uniform(4, 186), 556 - 330 * rnd.random() ** 1.6, rnd.uniform(.4, 1.1), spark, rnd.uniform(.35, .9)) for _ in range(46))
    return SIDE.format(emblem=emblem, sparks=sparks, **SIDE_COLORS[name])


def draw(work, name, svg, w, h):
    page, png = os.path.join(work, name + ".html"), os.path.join(work, name + ".png")
    if os.path.exists(png):
        os.remove(png)
    with open(page, "w") as f:
        f.write("<style>body{margin:0}svg{display:block}</style>" + svg)
    shot(page, png, os.path.join(work, "profile_" + name), w, h)
    pw, ph, px = read_png(png)
    assert (pw, ph) == (w, h), (pw, ph)
    write_tga(os.path.join(MEDIA, name + ".tga"), w, h, px)


def main():
    if len(sys.argv) < 2:
        raise SystemExit("usage: build.py WORK_FOLDER [side_horde ...] (Chrome writes nothing into the system's temporary one)")
    work = os.path.abspath(sys.argv[1])
    for name in ("alliance", "horde"):
        for kind, svg, w, h in (("bg_", open(os.path.join(HERE, name + ".svg")).read(), 512, 512), ("side_", side(name), 256, 1024)):
            if len(sys.argv) == 2 or kind + name in sys.argv[2:]:
                draw(work, kind + name, svg, w, h)


if __name__ == "__main__":
    main()
