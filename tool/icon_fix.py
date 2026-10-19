# -*- coding: utf-8 -*-
"""launcher icon glyph re-center + monochrome notification icon generator"""
from PIL import Image
import os
from collections import deque

BASE = r"C:\Users\langwei\Documents\deepseek-harness\default-workspace\qianji_local\android\app\src\main\res"
DIRS = ["mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi"]

def white_pixels(im):
    w, h = im.size
    px = im.load()
    out = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a > 32 and r > 232 and g > 232 and b > 232 and max(r, g, b) - min(r, g, b) < 18:
                out[y][x] = True
    return out

def glyph_mask(im):
    # white pixels minus components touching the canvas border (opaque white corners)
    w, h = im.size
    wp = white_pixels(im)
    seen = [[False] * w for _ in range(h)]
    mask = Image.new("L", (w, h), 0)
    mp = mask.load()
    for sy in range(h):
        for sx in range(w):
            if not wp[sy][sx] or seen[sy][sx]:
                continue
            q = deque([(sx, sy)])
            seen[sy][sx] = True
            comp = []
            touches = False
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                if x == 0 or y == 0 or x == w - 1 or y == h - 1:
                    touches = True
                for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                    if 0 <= nx < w and 0 <= ny < h and wp[ny][nx] and not seen[ny][nx]:
                        seen[ny][nx] = True
                        q.append((nx, ny))
            if not touches:
                for x, y in comp:
                    mp[x, y] = 255
    return mask

def base_color(im):
    small = im.resize((64, 64))
    counter = {}
    for r, g, b, a in small.getdata():
        if a > 200 and b > r:
            key = (r // 8 * 8, g // 8 * 8, b // 8 * 8)
            counter[key] = counter.get(key, 0) + 1
    if not counter:
        return (120, 165, 245, 255)
    key = max(counter, key=counter.get)
    return (key[0] + 4, key[1] + 4, key[2] + 4, 255)

for d in DIRS:
    p = os.path.join(BASE, d, "ic_launcher.png")
    im = Image.open(p).convert("RGBA")
    w, h = im.size
    mask = glyph_mask(im)
    bbox = mask.getbbox()
    if bbox is None:
        print(d, im.size, "NO GLYPH")
        continue
    cx = (bbox[0] + bbox[2]) / 2.0
    cy = (bbox[1] + bbox[3]) / 2.0
    dx = int(round(w / 2.0 - cx))
    dy = int(round(h / 2.0 - cy))
    print(d, im.size, "glyph bbox", bbox, "center offset", (round(cx - w/2.0, 1), round(cy - h/2.0, 1)), "-> shift", (dx, dy))
    if dx == 0 and dy == 0:
        continue
    bc = base_color(im)
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    canvas.paste(im, (0, 0))
    ex = (max(bbox[0] - 3, 0), max(bbox[1] - 3, 0), min(bbox[2] + 3, w), min(bbox[3] + 3, h))
    erase = Image.new("RGBA", (ex[2] - ex[0], ex[3] - ex[1]), bc)
    canvas.paste(erase, (ex[0], ex[1]))
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    layer.paste(im, (0, 0), mask)
    canvas.paste(layer, (dx, dy), layer)
    canvas.save(p)
    m2 = glyph_mask(canvas)
    b2 = m2.getbbox()
    ncx = (b2[0] + b2[2]) / 2.0
    ncy = (b2[1] + b2[3]) / 2.0
    print("   after: bbox", b2, "center offset", (round(ncx - w / 2.0, 1), round(ncy - h / 2.0, 1)))

for d in DIRS:
    p = os.path.join(BASE, d, "ic_launcher.png")
    im = Image.open(p).convert("RGBA")
    w, h = im.size
    mask = glyph_mask(im)
    notif = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    white = Image.new("RGBA", (w, h), (255, 255, 255, 255))
    notif.paste(white, (0, 0), mask)
    notif.save(os.path.join(BASE, d, "ic_notification.png"))
print("notification icons regenerated")
