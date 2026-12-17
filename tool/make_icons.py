#!/usr/bin/env python3
"""Draws the KeepMe icon once and writes every Android and store version.

Run from the project folder:  python3 tool/make_icons.py   (needs Pillow)
All shapes use the 108 x 108 grid of Android adaptive icons.
"""
import math
import os
import re

from PIL import Image, ImageDraw, ImageFont

RES = 'android/app/src/main/res'
TOP, BOTTOM = '#4A2388', '#2A0E57'  # dark purple background
CREAM, INK, PINK = '#FFF4E4', '#2E1160', '#FF9EC4'
YELLOW, MINT, LILAC = '#FFD166', '#8FE3C0', '#CDB4F6'


def squircle(x0, y0, x1, y1, r):
    k = r * 0.28  # tighter handles than a circle give the squircle look
    return (f'M{x0+r},{y0} L{x1-r},{y0} C{x1-k},{y0} {x1},{y0+k} {x1},{y0+r} '
            f'L{x1},{y1-r} C{x1},{y1-k} {x1-k},{y1} {x1-r},{y1} '
            f'L{x0+r},{y1} C{x0+k},{y1} {x0},{y1-k} {x0},{y1-r} '
            f'L{x0},{y0+r} C{x0},{y0+k} {x0+k},{y0} {x0+r},{y0} Z')


def ellipse(cx, cy, rx, ry=None):
    ry = ry or rx
    a, b = rx * 0.5523, ry * 0.5523
    return (f'M{cx-rx},{cy} C{cx-rx},{cy-b} {cx-a},{cy-ry} {cx},{cy-ry} '
            f'C{cx+a},{cy-ry} {cx+rx},{cy-b} {cx+rx},{cy} '
            f'C{cx+rx},{cy+b} {cx+a},{cy+ry} {cx},{cy+ry} '
            f'C{cx-a},{cy+ry} {cx-rx},{cy+b} {cx-rx},{cy} Z')


def turned(path, cx, cy, degrees):
    t = math.radians(degrees)

    def f(m):
        x, y = float(m[1]) - cx, float(m[2]) - cy
        return (f'{cx + x*math.cos(t) - y*math.sin(t):.2f},'
                f'{cy + x*math.sin(t) + y*math.cos(t):.2f}')
    return re.sub(r'(-?[\d.]+),(-?[\d.]+)', f, path)


# (path, fill, stroke, stroke width, part of the one-colour icon)
PENCIL = [(turned(p, 68, 34, 14), c, None, 0, mono) for p, c, mono in [
    ('M64,27 L68,19.5 L72,27 Z', CREAM, False),
    ('M66.2,22.9 L68,19.5 L69.8,22.9 Z', PINK, False),
    ('M64,27 L72,27 L72,44 L64,44 Z', YELLOW, True),
]]
SHAPES = [
    (turned(squircle(39, 23, 56, 46, 5), 47, 34, -9), MINT, None, 0, True),
    (turned('M43.3,30.2 L46,32.9 L51.2,27.4', 47, 34, -9),
     None, INK, 2.4, False),
    *PENCIL,
    ('M25.5,35.5 L29.5,35.5 C32.5,35.5 33.5,37 34.2,39.5 L37,49',
     None, LILAC, 4.4, True),
    (ellipse(46, 75, 5.2), PINK, None, 0, True),
    (ellipse(68, 75, 5.2), PINK, None, 0, True),
    (ellipse(46, 76.2, 1.7), CREAM, None, 0, False),
    (ellipse(68, 76.2, 1.7), CREAM, None, 0, False),
    (squircle(33.5, 37, 80.5, 71, 13), CREAM, None, 0, True),
]
FACE = [
    (ellipse(48, 51.5, 3, 3.5), INK, None, 0),
    (ellipse(66, 51.5, 3, 3.5), INK, None, 0),
    (ellipse(49.1, 50.2, 1.1), '#FFFFFF', None, 0),
    (ellipse(67.1, 50.2, 1.1), '#FFFFFF', None, 0),
    (ellipse(42.3, 58, 3.3, 2.2), PINK, None, 0),
    (ellipse(71.7, 58, 3.3, 2.2), PINK, None, 0),
    ('M52.5,56.5 C53.5,61.5 60.5,61.5 61.5,56.5', None, INK, 2.3),
]
SMILE_HOLE = ('M51.4,56.5 C52.4,63.4 61.6,63.4 62.6,56.5 L60.4,56.5 '
              'C59.6,60.2 54.4,60.2 53.6,56.5 Z')


def fit(path):
    """Shrinks into the circle that every launcher mask leaves visible."""
    return re.sub(
        r'(-?[\d.]+),(-?[\d.]+)',
        lambda m: f'{54 + (float(m[1]) - 55) * FIT:.2f},'
                  f'{54 + (float(m[2]) - 50.5) * FIT:.2f}', path)


FIT = 0.86
SHAPES = [(fit(p), f, s, round(w * FIT, 2), m) for p, f, s, w, m in SHAPES]
FACE = [(fit(p), f, s, round(w * FIT, 2)) for p, f, s, w in FACE]
SMILE_HOLE = fit(SMILE_HOLE)
ART = [s[:4] for s in SHAPES] + FACE


def points(path):
    out, cur = [], None
    for cmd, args in re.findall(r'([MLCZ])([^MLCZ]*)', path):
        n = [float(v) for v in re.findall(r'-?[\d.]+', args)]
        p = list(zip(n[::2], n[1::2]))
        if cmd in 'ML':
            out += p
        elif cmd == 'C':
            a = cur
            for i in range(1, 25):
                t = i / 24
                out.append(tuple(
                    (1-t)**3*a[j] + 3*(1-t)**2*t*p[0][j]
                    + 3*(1-t)*t*t*p[1][j] + t**3*p[2][j] for j in (0, 1)))
        if p:
            cur = p[-1]
    return out


def draw(img, shapes, scale, dx=0.0, dy=0.0):
    d = ImageDraw.Draw(img)
    for path, fill, stroke, width in shapes:
        pts = [((x + dx) * scale, (y + dy) * scale) for x, y in points(path)]
        if fill:
            d.polygon(pts, fill=fill)
        else:
            w = width * scale
            d.line(pts, fill=stroke, width=round(w), joint='curve')
            for x, y in pts:  # round ends and joins
                d.ellipse([x-w/2, y-w/2, x+w/2, y+w/2], fill=stroke)


def gradient(w, h):
    a, b = ([int(c[i:i+2], 16) for i in (1, 3, 5)] for c in (TOP, BOTTOM))
    strip = Image.new('RGB', (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        strip.putpixel((0, y), tuple(round(p+(q-p)*t) for p, q in zip(a, b)))
    return strip.resize((w, h)).convert('RGBA')


def icon(size, masked):
    """The middle 72 units of the grid, as launchers show it."""
    big = size * 4
    view = 72
    img = gradient(big, big)
    off = -(108 - view) / 2
    draw(img, ART, big / view, off, off)
    if masked:
        mask = Image.new('L', (big, big), 0)
        m = big * 0.04
        ImageDraw.Draw(mask).polygon(
            points(squircle(m, m, big-m, big-m, big*0.36)), fill=255)
        img.putalpha(mask)
    return img.resize((size, size), Image.LANCZOS)


def vector(name, shapes, size=108, comment=''):
    body = ''
    for path, fill, stroke, width in shapes:
        paint = (f'android:fillColor="{fill}"' if fill else
                 f'android:strokeColor="{stroke}" '
                 f'android:strokeWidth="{width}" '
                 'android:strokeLineCap="round" '
                 'android:strokeLineJoin="round"')
        body += f'    <path {paint}\n        android:pathData="{path}"/>\n'
    write(f'{RES}/drawable/{name}.xml',
          f'<!-- Made by tool/make_icons.py. {comment}-->\n'
          '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
          f'    android:width="{size}dp"\n    android:height="{size}dp"\n'
          '    android:viewportWidth="108"\n    android:viewportHeight="108">\n'
          f'{body}</vector>\n')


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)


def main():
    vector('ic_launcher_foreground', ART)
    # One colour for themed icons: the outline with the face cut out of it.
    black = '#FF000000'
    body = SHAPES[-1][0]
    holes = ' '.join(f[0] for f in FACE[:2])
    mono = [(p, black if f else None, black if s else None, w)
            for p, f, s, w, keep in SHAPES[:-1] if keep]
    vector('ic_launcher_monochrome', mono)
    path = f'{RES}/drawable/ic_launcher_monochrome.xml'
    text = open(path).read().replace('</vector>', (
        f'    <path android:fillColor="{black}" android:fillType="evenOdd"\n'
        f'        android:pathData="{body} {holes} '
        f'{SMILE_HOLE}"/>\n</vector>'))
    write(path, text)
    write(f'{RES}/drawable/ic_launcher_background.xml',
          '<!-- Made by tool/make_icons.py. -->\n'
          '<shape xmlns:android="http://schemas.android.com/apk/res/android">\n'
          f'    <gradient android:angle="270" android:startColor="{TOP}"\n'
          f'        android:endColor="{BOTTOM}"/>\n</shape>\n')
    write(f'{RES}/mipmap-anydpi-v26/ic_launcher.xml',
          '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
          '    <background android:drawable="@drawable/ic_launcher_background"/>\n'
          '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
          '    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>\n'
          '</adaptive-icon>\n')
    for density, size in dict(mdpi=48, hdpi=72, xhdpi=96, xxhdpi=144,
                              xxxhdpi=192).items():
        icon(size, True).save(f'{RES}/mipmap-{density}/ic_launcher.png')
    os.makedirs('assets', exist_ok=True)
    os.makedirs('store/graphics', exist_ok=True)
    icon(256, True).save('assets/icon.png')
    icon(512, False).convert('RGB').save('store/graphics/icon-512.png')

    w, h = 1024, 500
    big = gradient(w * 2, h * 2)
    draw(big, ART, 2 * 7, -15, -18.5)
    d = ImageDraw.Draw(big)
    fonts = os.environ.get('ROBOTO_DIR', os.path.expanduser(
        '~/development/flutter/bin/cache/artifacts/material_fonts'))
    title = ImageFont.truetype(f'{fonts}/Roboto-Bold.ttf', 208)
    small = ImageFont.truetype(f'{fonts}/Roboto-Medium.ttf', 64)
    d.text((1010, 330), 'KeepMe', font=title, fill=CREAM)
    d.text((1018, 580), 'Shopping lists, notes\nand doodles', font=small,
           fill=LILAC, spacing=16)
    big.resize((w, h), Image.LANCZOS).convert('RGB').save(
        'store/graphics/feature-1024x500.png')


if __name__ == '__main__':
    main()
