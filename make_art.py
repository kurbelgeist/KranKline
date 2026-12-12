#!/usr/bin/env python3
"""Launcher art for KranKline: card (350x155), icon (32x32), launch image
(400x240). Pure 1-bit, drawn in the game's own iso-city style.

    python3 make_art.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "source", "images", "launcher")
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"

# one shipped Town solution, so the card shows a real block
SOL = [int(c) for c in "4352134152123452541351234"]
N = 5



def checker(img, poly):
    m = Image.new("1", img.size, 0)
    ImageDraw.Draw(m).polygon(poly, fill=1)
    px, mp = img.load(), m.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if mp[x, y]:
                px[x, y] = 255 if (x + y) % 2 == 0 else 0


def city(img, n, heights, X0, Y0, a, fh, lights=True):
    d = ImageDraw.Draw(img)
    hb = a // 2
    order = sorted(range(n * n), key=lambda c: (c // n + c % n))
    for cell in order:
        i, j = divmod(cell, n)
        bx = X0 + (j - i) * a
        by = Y0 + (i + j) * hb + hb
        hp = heights[cell] * fh
        Wp, S, E, Np = (bx - a, by), (bx, by + hb), (bx + a, by), (bx, by - hb)
        up = lambda p: (p[0], p[1] - hp)
        checker(img, [up(Wp), up(S), S, Wp])
        d.polygon([up(S), up(E), E, S], fill=0)
        d.polygon([up(Np), up(E), up(S), up(Wp)], fill=255)
        for p in (Wp, S, E):
            d.line([up(p), p], fill=255)
        d.line([Wp, S, E], fill=255)
        d.line([up(Wp), up(S), up(E)], fill=0)
        if lights:
            for f in range(heights[cell]):
                fy = S[1] - (f + 0.5) * fh
                for k in range(1, 3):
                    t = k / 3
                    wx = S[0] + t * (E[0] - S[0])
                    wy = fy + t * (E[1] - S[1])
                    if (f * 7 + k * 3) % 5 < 3:
                        d.rectangle([wx - 1, wy - 1, wx, wy], fill=255)


def stars(d, w, h, count=30):
    for i in range(1, count):
        d.point(((i * 97) % w, (i * 53) % (h // 2)), fill=255)


def moon(d, x, y, r):
    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    d.ellipse([x - r + r // 2, y - r - r // 3, x + r + r // 2, y + r - r // 3], fill=0)


def card():
    img = Image.new("L", (350, 155), 0)
    d = ImageDraw.Draw(img)
    stars(d, 350, 155)
    moon(d, 320, 26, 10)
    city(img, N, SOL, 250, 54, 17, 10)
    f = ImageFont.truetype(FONT, 34)
    d.text((14, 52), "KranKline", font=f, fill=255)
    d.rectangle([14, 100, 150, 102], fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def launch():
    img = Image.new("L", (400, 240), 0)
    d = ImageDraw.Draw(img)
    stars(d, 400, 240)
    moon(d, 352, 34, 14)
    city(img, N, SOL, 200, 112, 26, 15)
    f = ImageFont.truetype(FONT, 30)
    d.rectangle([0, 8, 229, 51], fill=0)
    d.rectangle([0, 50, 229, 51], fill=255)
    d.text((14, 10), "KranKline", font=f, fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def icon():
    img = Image.new("L", (32, 32), 255)
    d = ImageDraw.Draw(img)
    # three towers of rising height, black on white, the shortest in front
    for x, h in ((3, 12), (12, 20), (21, 28)):
        d.rectangle([x, 31 - h, x + 7, 31], fill=0)
        for y in range(31 - h + 3, 29, 4):
            d.rectangle([x + 2, y, x + 3, y + 1], fill=255)
            d.rectangle([x + 5, y, x + 5, y + 1], fill=255)
    return img.convert("1")


def main():
    os.makedirs(OUT, exist_ok=True)
    card().save(os.path.join(OUT, "card.png"))
    launch().save(os.path.join(OUT, "launchImage.png"))
    icon().save(os.path.join(OUT, "icon.png"))
    print("launcher art ->", OUT)


if __name__ == "__main__":
    main()
