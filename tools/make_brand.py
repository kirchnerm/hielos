#!/usr/bin/env python3
"""Zeichnet die Markengrafiken als SVG: Cubito in fünf Stimmungen, Wortmarke „eis gude!“, App-Icon.

Aufruf im Ordner app/:

    python3 tools/make_brand.py
    swift tools/make_icon.swift build/brand/icon.svg Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png

Der erste Befehl schreibt die Bildsätze nach Shared/Brand.xcassets (für App und Widget) und
alle Grafiken zusätzlich nach build/brand/ (für alles außerhalb der App); der zweite macht aus
dem Icon das deckende PNG, das der App Store verlangt.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, 'Shared', 'Brand.xcassets')
EXPORT = os.path.join(ROOT, 'build', 'brand')

NACHT = "#0B1D3F"
FRONT = "#D4EEFB"
TOP = "#F4FBFF"
SIDE = "#9FD3F2"
ROT = "#E23D4B"
ROT2 = "#B92C3A"
GELB = "#FFC93C"
WEISS = "#FFFFFF"
CHEEK = "#FF9C8F"
HALO = 7


def f(v):
    if isinstance(v, str):
        return v
    return ('%.2f' % v).rstrip('0').rstrip('.')


def pts(ps):
    return ' '.join('%s,%s' % (f(float(x)), f(float(y))) for x, y in ps)


class Pen:
    """Sammelt SVG-Elemente. Im Halo-Durchgang wird alles weiß und dicker gezeichnet (Sticker-Rand)."""

    def __init__(self, halo):
        self.halo = halo
        self.o = []

    def add(self, tag, fill=None, stroke=None, sw=0, halo=True, **a):
        if self.halo:
            if not halo:
                return
            fill = WEISS if fill else None
            stroke = WEISS
            sw = sw + 2 * HALO
        attrs = ' '.join('%s="%s"' % (k, f(v)) for k, v in a.items())
        s = '<%s %s fill="%s"' % (tag, attrs, fill or 'none')
        if stroke:
            s += ' stroke="%s" stroke-width="%s"' % (stroke, f(float(sw)))
        self.o.append(s + '/>')

    def open(self, transform):
        self.o.append('<g transform="%s">' % transform)

    def close(self):
        self.o.append('</g>')


# --- Körper: Würfel in 3/4-Ansicht ------------------------------------------------------
FX, FY, S, R, D = 50, 86, 120, 22, 22
K = R / math.sqrt(2)
P1 = (FX + R - K, FY + R - K)
P2 = (P1[0] + D, P1[1] - D)
FTR = (FX + S - R + K, FY + R - K)
BTR = (FTR[0] + D, FTR[1] - D)
P4 = (FX + S - R + K, FY + S - R + K)
P3 = (P4[0] + D, P4[1] - D)


def body(p):
    hull = pts([P1, P2, P3, P4])
    back = dict(x=FX + D, y=FY - D, width=S, height=S, rx=R)
    front = dict(x=FX, y=FY, width=S, height=S, rx=R)
    p.add('rect', fill=NACHT, stroke=NACHT, sw=12, **back)
    p.add('polygon', fill=NACHT, stroke=NACHT, sw=12, points=hull)
    p.add('rect', fill=NACHT, stroke=NACHT, sw=12, **front)
    p.add('rect', fill=SIDE, halo=False, **back)
    p.add('polygon', fill=SIDE, halo=False, points=hull)
    p.add('polygon', fill=TOP, halo=False, points=pts([
        P1, P2, (FX + D + R, FY - D), (FX + D + S - R, FY - D), BTR, FTR, (FX + S - R, FY), (FX + R, FY)]))
    # Kanten: die Linie liegt überall außen um die Vorderseite, so breit wie der Umriss.
    p.add('path', stroke=NACHT, sw=6, halo=False, d='M%s %sL%s %s' % (f(FTR[0]), f(FTR[1]), f(BTR[0]), f(BTR[1])))
    p.add('rect', fill=NACHT, stroke=NACHT, sw=12, halo=False, **front)
    p.add('rect', fill=FRONT, halo=False, **front)
    # Glanz und Frost
    p.add('path', stroke=WEISS, sw=7, halo=False, d='M64 123V109Q64 100 73 100H90')
    p.add('circle', fill=WEISS, halo=False, cx=153, cy=192, r=3.5)
    p.add('circle', fill=WEISS, halo=False, cx=142, cy=197, r=2)


def scarf(p, tail):
    p.add('polygon', fill=ROT2, stroke=NACHT, sw=5, points=pts([(174, 160), (196, 138), (196, 158), (174, 180)]))
    if tail == 'fly':
        p.add('path', fill=ROT, stroke=NACHT, sw=5, d='M52 163C38 154 24 170 8 159L11 181C26 191 38 174 52 185Z')
    else:
        p.add('path', fill=ROT, stroke=NACHT, sw=5, d='M50 176L45 212H66L64 176Z')
    p.add('rect', fill=ROT, stroke=NACHT, sw=5, x=46, y=160, width=128, height=20, rx=3)
    p.add('rect', fill=ROT2, stroke=NACHT, sw=5, x=44, y=157, width=17, height=26, rx=6)


def skate(p, x, y=220):
    p.add('path', fill=WEISS, stroke=NACHT, sw=5, d='M%d %dH%dV%dH%dQ%d %d %d %dV%dH%dZ' % (
        x - 9, y, x + 7, y + 8, x + 15, x + 22, y + 8, x + 22, y + 14, y + 18, x - 9))
    p.add('path', stroke=NACHT, sw=4, d='M%d %dV%dM%d %dV%d' % (x - 3, y + 18, y + 26, x + 14, y + 18, y + 26))
    p.add('path', stroke=NACHT, sw=4.5, d='M%d %dH%dQ%d %d %d %d' % (x - 13, y + 26, x + 21, x + 28, y + 26, x + 28, y + 20))


def legs(p):
    for x in (86, 134):
        p.add('path', stroke=NACHT, sw=7, d='M%d 200V222' % x)
        skate(p, x)


def arm(p, x1, y1, x2, y2, mitten=True):
    p.add('path', stroke=NACHT, sw=7, d='M%d %dL%d %d' % (x1, y1, x2, y2))
    if mitten:
        p.add('circle', fill=ROT, stroke=NACHT, sw=5, cx=x2, cy=y2, r=9)


def eye(p, cx, cy, r=7.5, second=False):
    p.add('circle', fill=NACHT, halo=False, cx=cx, cy=cy, r=r)
    p.add('circle', fill=WEISS, halo=False, cx=cx - r * 0.33, cy=cy - r * 0.35, r=r * 0.32)
    if second:
        p.add('circle', fill=WEISS, halo=False, cx=cx + r * 0.36, cy=cy + r * 0.38, r=r * 0.17)


def cheeks(p):
    for cx in (77, 143):
        p.add('ellipse', fill=CHEEK, halo=False, cx=cx, cy=143, rx=8, ry=5)


def laugh(p):
    p.add('path', fill=NACHT, halo=False, d='M97 139H123Q123 154 110 154Q97 154 97 139Z')
    p.add('ellipse', fill=ROT, halo=False, cx=110, cy=150, rx=5, ry=2.6)


def star(p, cx, cy, a):
    ps = []
    for i in range(8):
        r = a if i % 2 == 0 else a * 0.42
        ang = math.pi / 4 * i - math.pi / 2
        ps.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    p.add('polygon', fill=GELB, stroke=NACHT, sw=4, points=pts(ps))


def drop(p, cx, cy, r, rot):
    p.open('rotate(%d %d %d)' % (rot, cx, cy))
    p.add('path', fill="#BFE6FB", stroke=NACHT, sw=4, d='M%s %sL%s %sA%s %s 0 1 1 %s %sZ' % (
        f(float(cx)), f(cy - 1.9 * r), f(cx + 0.866 * r), f(cy - 0.5 * r), f(float(r)), f(float(r)),
        f(cx - 0.866 * r), f(cy - 0.5 * r)))
    p.close()


def draw(p, mood):
    if mood == 'offen':
        p.open('rotate(-4 120 150)')
        arm(p, 58, 146, 26, 124)
        arm(p, 186, 128, 216, 104)
        legs(p)
        body(p)
        scarf(p, 'fly')
        eye(p, 92, 127)
        eye(p, 128, 127)
        cheeks(p)
        laugh(p)
        p.close()
        star(p, 34, 62, 13)
        star(p, 228, 58, 10)
        star(p, 206, 28, 6)
    elif mood == 'letzte-runde':
        p.open('rotate(8 120 230)')
        arm(p, 58, 142, 28, 128)
        arm(p, 186, 132, 218, 138)
        legs(p)
        body(p)
        scarf(p, 'fly')
        eye(p, 92, 128)
        eye(p, 128, 128)
        cheeks(p)
        p.add('path', stroke=NACHT, sw=4.5, halo=False, d='M83 113L100 117M120 117L137 113')
        p.add('ellipse', fill=NACHT, halo=False, cx=110, cy=146, rx=5.5, ry=6.5)
        p.close()
        drop(p, 46, 52, 9, 40)
        drop(p, 22, 88, 6, 40)
        p.add('path', stroke=NACHT, sw=5, d='M4 206H34M12 226H46M2 246H38')
    elif mood == 'gleich':
        arm(p, 58, 146, 26, 126)
        arm(p, 186, 128, 215, 104, mitten=False)
        legs(p)
        body(p)
        scarf(p, 'fly')
        eye(p, 92, 127, 9, True)
        eye(p, 128, 127, 9, True)
        cheeks(p)
        p.add('path', stroke=NACHT, sw=5, halo=False, d='M100 142Q110 152 120 142')
        # Glocke hängt an der Hand
        p.open('translate(218 126)')
        p.add('path', fill=GELB, stroke=NACHT, sw=4.5, d='M-13 9C-13 -7 -9 -16 0 -16C9 -16 13 -7 13 9L17 14H-17Z')
        p.add('circle', fill=NACHT, stroke=NACHT, sw=1, cx=0, cy=19, r=4)
        p.close()
        p.add('circle', fill=ROT, stroke=NACHT, sw=5, cx=216, cy=103, r=9)
        p.add('path', stroke=NACHT, sw=4.5, d='M239 112L247 108M241 126H250M239 140L247 144')
    elif mood == 'kein-plan':
        p.open('rotate(-5 120 160)')
        arm(p, 58, 146, 30, 138)
        arm(p, 186, 130, 212, 124, mitten=False)
        legs(p)
        body(p)
        scarf(p, 'hang')
        eye(p, 92, 128, 8.5)
        eye(p, 128, 129, 6)
        cheeks(p)
        p.add('path', stroke=NACHT, sw=4.5, halo=False, d='M83 112Q92 106 101 112M121 118H136')
        p.add('path', stroke=NACHT, sw=4.5, halo=False, d='M99 146q3.7 -6 7.3 0t7.3 0t7.3 0')
        p.open('translate(224 102) rotate(14)')
        p.add('rect', fill=WEISS, stroke=NACHT, sw=4.5, x=-15, y=-21, width=30, height=42, rx=3)
        p.add('path', stroke="#8AA0C4", sw=3.5, halo=False, d='M-8 -11H8M-8 -3H8M-8 5H2')
        p.close()
        p.add('circle', fill=ROT, stroke=NACHT, sw=5, cx=212, cy=124, r=9)
        p.close()
        q = 'M26 46Q26 26 42 26Q58 26 58 40Q58 50 42 54V60'
        p.add('path', stroke=NACHT, sw=13, d=q)
        p.add('circle', fill=NACHT, stroke=NACHT, sw=4, cx=42, cy=78, r=5.5)
        p.add('path', stroke=GELB, sw=6, halo=False, d=q)
        p.add('circle', fill=GELB, halo=False, cx=42, cy=78, r=4.5)
    elif mood == 'zu':
        p.open('translate(0 26)')
        body(p)
        scarf(p, 'hang')
        p.add('path', stroke=NACHT, sw=5, halo=False, d='M84 127Q92 134 100 127M120 127Q128 134 136 127')
        cheeks(p)
        p.add('path', stroke=NACHT, sw=4.5, halo=False, d='M104 143Q110 148 116 143')
        for x in (78, 122):
            p.add('rect', fill=WEISS, stroke=NACHT, sw=5, x=x, y=190, width=22, height=30, rx=9)
            p.add('path', stroke=NACHT, sw=4.5, d='M%d 197V226' % (x + 11))
        p.close()
        for x, y, a in ((198, 84, 9), (212, 54, 13), (224, 16, 18)):
            p.add('path', stroke=NACHT, sw=5, d='M%d %dh%dl%d %dh%d' % (x, y, a, -a, a, a))
    elif mood == 'kopf':
        body(p)
        scarf(p, 'fly')
        eye(p, 92, 127)
        eye(p, 128, 127)
        cheeks(p)
        laugh(p)


def figure(mood, halo=True):
    out = []
    if halo:
        h = Pen(True)
        draw(h, mood)
        out += h.o
    ink = Pen(False)
    draw(ink, mood)
    return ''.join(out + ink.o)


def svg(viewbox, inner):
    """Ganzes SVG. Der Ausschnitt beginnt bei 0/0 und hat feste Maße – so liest ihn auch Xcode sicher."""
    x, y, w, h = viewbox
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'
            '<g transform="translate(%d %d)" fill="none" stroke-linecap="round" stroke-linejoin="round">'
            '%s</g></svg>\n' % (w, h, w, h, -x, -y, inner))


# --- Wortmarke „eis gude!“: eine Kufenspur, überall gleich breit -----------------------------
# Kleinbuchstaben auf einer Grundlinie bei 196, Mittellänge ab 96, Oberlänge ab 24; Bögen mit Radius 50.
# Der i-Punkt ist ein gekippter Würfel (bzw. Cubito), der Punkt des Ausrufezeichens ein runder Tropfen.
I_X = 181
LETTERS = ('M27 146H127A50 50 0 1 0 112.4 181.4'                       # e
           'M%d 96V196' % I_X +                                         # i ohne Punkt
           'M287 108A30 25 0 1 0 261 146A30 25 0 1 1 235 184'          # s
           'M405 146A50 50 0 1 0 505 146A50 50 0 1 0 405 146Z'         # g: Bauch
           'M505 96V211A45 45 0 0 1 460 256H430'                        # g: Stamm mit Bogen
           'M559 96V151A45 45 0 0 0 649 151M649 96V196'                 # u
           'M703 146A50 50 0 1 0 803 146A50 50 0 1 0 703 146ZM803 24V196'  # d
           'M857 146H957A50 50 0 1 0 942.4 181.4'                       # e
           'M1011 24V146')                                               # ! ohne Punkt
BANG_DOT = (1011, 196)


def wordmark(color, dot):
    s = '<path d="%s" stroke="%s" stroke-width="26"/>' % (LETTERS, color)
    s += '<circle cx="%d" cy="%d" r="14" fill="%s"/>' % (BANG_DOT[0], BANG_DOT[1], color)
    if dot == 'cubito':
        s += '<g transform="translate(%d 72) rotate(-8) scale(0.4) translate(-110 -206)">%s</g>' % (I_X, figure('kopf'))
    else:
        s += '<rect x="%d" y="25" width="38" height="38" rx="9" fill="%s" transform="rotate(-12 %d 44)"/>' % (
            I_X - 19, dot, I_X)
    return svg((0, -8, 1038, 286), s)


# --- App-Icon ---------------------------------------------------------------------------
TRACES = 'M-20 236C260 110 520 320 1044 170M-20 850C300 750 640 950 1044 810M-20 898C320 792 660 992 1044 862'


def icon(bg, disc, trace, trace_opacity):
    s = '<rect width="1024" height="1024" fill="%s"/>' % bg
    s += '<path d="%s" stroke="%s" stroke-width="10" opacity="%s"/>' % (TRACES, trace, trace_opacity)
    s += '<circle cx="512" cy="512" r="384" fill="%s"/>' % disc
    s += '<g transform="translate(520 528) rotate(-7) scale(4) translate(-121 -135)">%s</g>' % figure('kopf', halo=False)
    return svg((0, 0, 1024, 1024), s)


# --- Ausgabe ----------------------------------------------------------------------------
INFO = {"author": "xcode", "version": 1}


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as fh:
        fh.write(text)
    print(os.path.relpath(path, ROOT))


def imageset(name, light, dark=None):
    """Bildsatz im Asset-Katalog. `light` und `dark` sind Paare aus Dateiname und SVG."""
    folder = os.path.join(CATALOG, name + '.imageset')
    images = [{"filename": light[0], "idiom": "universal"}]
    write(os.path.join(folder, light[0]), light[1])
    if dark:
        images.append({"appearances": [{"appearance": "luminosity", "value": "dark"}],
                       "filename": dark[0], "idiom": "universal"})
        write(os.path.join(folder, dark[0]), dark[1])
    contents = {"images": images, "info": INFO, "properties": {"preserves-vector-representation": True}}
    write(os.path.join(folder, 'Contents.json'), json.dumps(contents, indent=2) + '\n')


MOODS = {
    'offen': 'CubitoOffen',
    'letzte-runde': 'CubitoLetzteRunde',
    'gleich': 'CubitoGleich',
    'zu': 'CubitoZu',
    'kein-plan': 'CubitoKeinPlan',
}

write(os.path.join(CATALOG, 'Contents.json'), json.dumps({"info": INFO}, indent=2) + '\n')
for mood, name in MOODS.items():
    art = svg((-12, -4, 272, 272), figure(mood))
    imageset(name, ('cubito-%s.svg' % mood, art))
    write(os.path.join(EXPORT, 'cubito-%s.svg' % mood), art)
imageset('Wordmark', ('wordmark-hell.svg', wordmark(NACHT, ROT)), ('wordmark-dunkel.svg', wordmark(WEISS, ROT)))

write(os.path.join(EXPORT, 'cubito-kopf.svg'), svg((-6, 27, 216, 216), figure('kopf')))
write(os.path.join(EXPORT, 'logo-nacht.svg'), wordmark(NACHT, ROT))
write(os.path.join(EXPORT, 'logo-weiss.svg'), wordmark(WEISS, ROT))
write(os.path.join(EXPORT, 'logo-cubito-nacht.svg'), wordmark(NACHT, 'cubito'))
write(os.path.join(EXPORT, 'logo-cubito-weiss.svg'), wordmark(WEISS, 'cubito'))
write(os.path.join(EXPORT, 'icon.svg'), icon(NACHT, GELB, '#7FB2E5', '0.35'))
write(os.path.join(ROOT, 'web', 'static', 'icons', 'icon.svg'), icon(NACHT, GELB, '#7FB2E5', '0.35'))
write(os.path.join(EXPORT, 'icon-flutlicht.svg'), icon(GELB, '#FFE9A6', WEISS, '0.7'))
