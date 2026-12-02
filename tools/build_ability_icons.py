#!/usr/bin/env python3
"""Erzeugt die Fähigkeiten-Icons (SVG) für alle Helden.

Ausgabe: assets/icons/abilities/<held>_<art>.svg mit art = passive | ability |
dash | ult. Gleicher Rahmen für alle (dunkler Verlauf in Heldenfarbe, Rand je
nach Art), darin ein eigenes Symbol pro Fähigkeit.

Start: python3 tools/build_ability_icons.py
Neuer Held: Farbe in HERO_COLORS und vier Einträge in GLYPHS ergänzen.
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "icons", "abilities")

HERO_COLORS = {
    "ignis": (1.0, 0.4, 0.2),
    "volt": (1.0, 0.9, 0.2),
    "spore": (0.4, 0.9, 0.3),
    "nova": (0.6, 0.4, 1.0),
    "klinge": (1.0, 0.3, 0.5),
    "bastion": (0.3, 0.9, 0.7),
    "phantom": (0.62, 0.62, 0.85),
    "druid": (0.50, 0.72, 0.36),
    "vampire": (0.85, 0.12, 0.22),
    "vampire_melee": (0.88, 0.12, 0.24),
    "zeitschlaeger": (0.86, 0.68, 0.30),
    "flocke": (0.55, 0.86, 1.0),
}

W = "#ffffff"
INK = "#10121c"


def hexc(c, k=1.0):
    r, g, b = [max(0, min(255, int(round(v * k * 255)))) for v in c]
    return "#%02x%02x%02x" % (r, g, b)


def mix(c, d, t):
    return tuple(c[i] * (1 - t) + d[i] * t for i in range(3))


# --- Bausteine ---------------------------------------------------------

def path(d, fill="none", stroke=W, sw=5, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round" {extra}/>'


def circle(cx, cy, r, fill="none", stroke=W, sw=5, extra=""):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" {extra}/>'


def poly(points, fill, stroke=W, sw=4):
    pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polygon points="{pts}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round"/>'


def line(x1, y1, x2, y2, stroke=W, sw=5, extra=""):
    # Als Pfad statt <line>: ThorVG (Godot) verliert <line> innerhalb von clip-path.
    return f'<path d="M{x1:.1f},{y1:.1f} L{x2:.1f},{y2:.1f}" fill="none" stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round" {extra}/>'


def speed_lines(x, y, n=3, length=22, gap=10, color=W, sw=4):
    out = []
    for i in range(n):
        yy = y + (i - (n - 1) / 2) * gap
        ll = length * (1.0 - 0.2 * abs(i - (n - 1) / 2))
        out.append(line(x, yy, x + ll, yy, color, sw, 'opacity="0.8"'))
    return "".join(out)


def flame(cx, cy, s, fill, inner):
    d = (f"M{cx},{cy - 22 * s} C{cx + 6 * s},{cy - 10 * s} {cx + 16 * s},{cy - 4 * s} {cx + 14 * s},{cy + 8 * s} "
         f"C{cx + 12 * s},{cy + 20 * s} {cx - 12 * s},{cy + 20 * s} {cx - 14 * s},{cy + 8 * s} "
         f"C{cx - 15 * s},{cy - 2 * s} {cx - 6 * s},{cy - 4 * s} {cx - 4 * s},{cy - 12 * s} "
         f"C{cx - 1 * s},{cy - 8 * s} {cx},{cy - 14 * s} {cx},{cy - 22 * s}Z")
    d2 = (f"M{cx},{cy - 4 * s} C{cx + 6 * s},{cy + 2 * s} {cx + 7 * s},{cy + 8 * s} {cx + 5 * s},{cy + 12 * s} "
          f"C{cx + 2 * s},{cy + 16 * s} {cx - 5 * s},{cy + 16 * s} {cx - 6 * s},{cy + 11 * s} C{cx - 7 * s},{cy + 6 * s} {cx - 2 * s},{cy + 2 * s} {cx},{cy - 4 * s}Z")
    return path(d, fill, W, 3) + path(d2, inner, "none", 0)


def bolt(cx, cy, s, fill):
    pts = [(4, -26), (-12, 2), (0, 2), (-6, 26), (14, -4), (2, -4), (8, -26)]
    return poly([(cx + x * s, cy + y * s) for x, y in pts], fill, W, 3)


def drop(cx, cy, s, fill, stroke=W, sw=3):
    d = (f"M{cx},{cy - 16 * s} C{cx + 4 * s},{cy - 8 * s} {cx + 11 * s},{cy - 1 * s} {cx + 11 * s},{cy + 6 * s} "
         f"A{11 * s},{11 * s} 0 0 1 {cx - 11 * s},{cy + 6 * s} C{cx - 11 * s},{cy - 1 * s} {cx - 4 * s},{cy - 8 * s} {cx},{cy - 16 * s}Z")
    return path(d, fill, stroke, sw)


def snowflake(cx, cy, r, color=W, sw=4):
    out = []
    for i in range(6):
        a = math.pi / 3 * i - math.pi / 2
        x2, y2 = cx + math.cos(a) * r, cy + math.sin(a) * r
        out.append(line(cx, cy, x2, y2, color, sw))
        for side in (-1, 1):
            b = a + side * 0.7
            mx, my = cx + math.cos(a) * r * 0.6, cy + math.sin(a) * r * 0.6
            out.append(line(mx, my, mx + math.cos(b) * r * 0.32, my + math.sin(b) * r * 0.32, color, sw * 0.8))
    return "".join(out)


def shield(cx, cy, s, fill, sw=4):
    d = (f"M{cx},{cy - 24 * s} L{cx + 20 * s},{cy - 16 * s} L{cx + 18 * s},{cy + 4 * s} "
         f"C{cx + 15 * s},{cy + 16 * s} {cx + 6 * s},{cy + 22 * s} {cx},{cy + 26 * s} "
         f"C{cx - 6 * s},{cy + 22 * s} {cx - 15 * s},{cy + 16 * s} {cx - 18 * s},{cy + 4 * s} L{cx - 20 * s},{cy - 16 * s}Z")
    return path(d, fill, W, sw)


def sword(x1, y1, x2, y2, fill, sw=4, width=7):
    # Klinge von (x1,y1) Griff zu (x2,y2) Spitze.
    dx, dy = x2 - x1, y2 - y1
    ln = math.hypot(dx, dy)
    ux, uy = dx / ln, dy / ln
    nx, ny = -uy, ux
    gx, gy = x1 + ux * ln * 0.28, y1 + uy * ln * 0.28
    blade = [(gx + nx * width / 2, gy + ny * width / 2), (x2 - ux * 8 + nx * width / 2, y2 - uy * 8 + ny * width / 2),
             (x2, y2), (x2 - ux * 8 - nx * width / 2, y2 - uy * 8 - ny * width / 2), (gx - nx * width / 2, gy - ny * width / 2)]
    out = poly(blade, fill, W, 3)
    out += line(gx + nx * 11, gy + ny * 11, gx - nx * 11, gy - ny * 11, W, sw)
    out += line(x1, y1, gx, gy, W, sw + 1)
    return out


def pig_silhouette(cx, cy, s, fill, stroke=W, sw=3, extra=""):
    d = (f"M{cx - 14 * s},{cy + 14 * s} L{cx - 14 * s},{cy - 2 * s} C{cx - 14 * s},{cy - 16 * s} {cx + 14 * s},{cy - 16 * s} {cx + 14 * s},{cy - 2 * s} "
         f"L{cx + 14 * s},{cy + 14 * s} Z M{cx - 10 * s},{cy - 11 * s} L{cx - 13 * s},{cy - 20 * s} L{cx - 4 * s},{cy - 14 * s} "
         f"M{cx + 10 * s},{cy - 11 * s} L{cx + 13 * s},{cy - 20 * s} L{cx + 4 * s},{cy - 14 * s}")
    return path(d, fill, stroke, sw, extra)


def arc_path(cx, cy, r, a0, a1):
    x0, y0 = cx + math.cos(a0) * r, cy + math.sin(a0) * r
    x1, y1 = cx + math.cos(a1) * r, cy + math.sin(a1) * r
    large = 1 if (a1 - a0) % (2 * math.pi) > math.pi else 0
    return f"M{x0:.1f},{y0:.1f} A{r},{r} 0 {large} 1 {x1:.1f},{y1:.1f}"


def arrow_head(x, y, ang, size=9, color=W, sw=5):
    a1, a2 = ang + 2.5, ang - 2.5
    return path(f"M{x + math.cos(a1) * size:.1f},{y + math.sin(a1) * size:.1f} L{x},{y} L{x + math.cos(a2) * size:.1f},{y + math.sin(a2) * size:.1f}", "none", color, sw)


def clock(cx, cy, r, fill, hands=(-90, 0)):
    out = circle(cx, cy, r, fill, W, 4)
    for i in range(12):
        a = math.pi / 6 * i
        out += line(cx + math.cos(a) * r * 0.78, cy + math.sin(a) * r * 0.78, cx + math.cos(a) * r * 0.9, cy + math.sin(a) * r * 0.9, W, 2)
    for deg, ln in zip(hands, (0.55, 0.75)):
        a = math.radians(deg)
        out += line(cx, cy, cx + math.cos(a) * r * ln, cy + math.sin(a) * r * ln, W, 4)
    return out


def bat(cx, cy, s, fill):
    d = (f"M{cx},{cy - 4 * s} C{cx + 4 * s},{cy - 10 * s} {cx + 12 * s},{cy - 12 * s} {cx + 22 * s},{cy - 8 * s} "
         f"C{cx + 18 * s},{cy - 4 * s} {cx + 18 * s},{cy + 2 * s} {cx + 20 * s},{cy + 6 * s} C{cx + 14 * s},{cy + 2 * s} {cx + 10 * s},{cy + 4 * s} {cx + 7 * s},{cy + 8 * s} "
         f"C{cx + 4 * s},{cy + 4 * s} {cx + 2 * s},{cy + 4 * s} {cx},{cy + 8 * s} C{cx - 2 * s},{cy + 4 * s} {cx - 4 * s},{cy + 4 * s} {cx - 7 * s},{cy + 8 * s} "
         f"C{cx - 10 * s},{cy + 4 * s} {cx - 14 * s},{cy + 2 * s} {cx - 20 * s},{cy + 6 * s} C{cx - 18 * s},{cy + 2 * s} {cx - 18 * s},{cy - 4 * s} {cx - 22 * s},{cy - 8 * s} "
         f"C{cx - 12 * s},{cy - 12 * s} {cx - 4 * s},{cy - 10 * s} {cx},{cy - 4 * s}Z")
    return path(d, fill, W, 2.5)


def cloud(cx, cy, s, fill, sw=3):
    d = (f"M{cx - 22 * s},{cy + 10 * s} C{cx - 32 * s},{cy + 10 * s} {cx - 32 * s},{cy - 6 * s} {cx - 20 * s},{cy - 5 * s} "
         f"C{cx - 20 * s},{cy - 18 * s} {cx - 2 * s},{cy - 22 * s} {cx + 2 * s},{cy - 10 * s} C{cx + 8 * s},{cy - 20 * s} {cx + 26 * s},{cy - 14 * s} {cx + 22 * s},{cy - 2 * s} "
         f"C{cx + 34 * s},{cy - 2 * s} {cx + 32 * s},{cy + 12 * s} {cx + 22 * s},{cy + 10 * s} Z")
    return path(d, fill, W, sw)


# --- Symbole je Fähigkeit -------------------------------------------------
# Jede Funktion bekommt (c = Heldenfarbe hell, d = Heldenfarbe dunkel) als Hex.

def g_ignis_passive(c, d):
    return speed_lines(16, 60, 3, 24, 10) + flame(62, 52, 1.05, c, "#ffe27a")


def g_ignis_ability(c, d):
    out = path("M18,80 C30,70 40,52 54,40", "none", W, 4, 'stroke-dasharray="3 7" opacity="0.85"')
    # Rakete schräg nach oben rechts
    out += '<g transform="translate(64,34) rotate(45)">'
    out += path("M0,-22 C8,-14 9,-2 8,12 L-8,12 C-9,-2 -8,-14 0,-22Z", c, W, 3.5)
    out += poly([(-8, 4), (-15, 16), (-8, 12)], d, W, 2.5) + poly([(8, 4), (15, 16), (8, 12)], d, W, 2.5)
    out += circle(0, -6, 3.5, "#ffe27a", W, 2)
    out += path("M-5,14 C-4,22 0,28 0,30 C0,28 4,22 5,14Z", "#ffe27a", "none", 0)
    out += "</g>"
    for i in range(6):
        a = math.pi / 3 * i
        out += line(24 + math.cos(a) * 9, 82 + math.sin(a) * 6, 24 + math.cos(a) * 16, 82 + math.sin(a) * 11, "#ffe27a", 3)
    return out


def g_ignis_dash(c, d):
    out = ""
    for i, x in enumerate((20, 34, 48)):
        out += flame(x, 70, 0.45 + 0.1 * i, c, "#ffe27a")
    out += path("M30,40 L78,40 M62,28 L80,40 L62,52", "none", W, 7)
    return out


def g_ignis_ult(c, d):
    out = ""
    for (x, y, s) in ((30, 30, 0.7), (56, 44, 1.0), (78, 22, 0.6)):
        out += line(x - 16 * s, y - 16 * s, x - 34 * s, y - 34 * s, c, 9 * s, 'opacity="0.7"')
        out += line(x - 10 * s, y - 10 * s, x - 22 * s, y - 22 * s, "#ffe27a", 5 * s)
        out += circle(x, y, 11 * s, c, W, 3)
        out += circle(x + 3 * s, y - 3 * s, 3.5 * s, "#ffe27a", "none", 0)
    out += path("M14,86 Q50,72 86,86", "none", c, 5)
    for x in (30, 50, 70):
        out += flame(x, 80, 0.32, c, "#ffe27a")
    return out


def g_volt_passive(c, d):
    return (path("M28,62 L50,42 L72,62", "none", W, 7) + path("M28,82 L50,62 L72,82", "none", c, 7)
            + bolt(50, 26, 0.42, c))


def g_volt_ability(c, d):
    out = circle(50, 50, 16, c, W, 4) + circle(46, 46, 6, "#fffbe0", "none", 0)
    for i in range(6):
        a = math.pi / 3 * i + 0.3
        x1, y1 = 50 + math.cos(a) * 20, 50 + math.sin(a) * 20
        xm, ym = 50 + math.cos(a + 0.25) * 28, 50 + math.sin(a + 0.25) * 28
        x2, y2 = 50 + math.cos(a - 0.05) * 38, 50 + math.sin(a - 0.05) * 38
        out += path(f"M{x1:.1f},{y1:.1f} L{xm:.1f},{ym:.1f} L{x2:.1f},{y2:.1f}", "none", c, 3.5)
    return out


def g_volt_dash(c, d):
    out = pig_silhouette(26, 58, 0.8, "none", W, 3, 'stroke-dasharray="4 5" opacity="0.7"')
    out += pig_silhouette(74, 58, 0.8, d, W, 3)
    out += bolt(50, 52, 0.62, c)
    return out


def g_volt_ult(c, d):
    out = ""
    for i in range(12):
        a = math.pi / 6 * i
        out += line(50 + math.cos(a) * 30, 50 + math.sin(a) * 30, 50 + math.cos(a) * 42, 50 + math.sin(a) * 42, c, 4)
    out += circle(50, 50, 26, d, c, 3)
    out += bolt(50, 50, 0.95, c)
    return out


def g_spore_passive(c, d):
    out = drop(50, 50, 1.9, c)
    for (x, y, r) in ((40, 58, 4), (56, 52, 3), (50, 66, 3.5), (60, 64, 2.5)):
        out += circle(x, y, r, d, "none", 0)
    return out


def g_spore_ability(c, d):
    out = path("M18,52 C18,22 82,22 82,52 Z", c, W, 4)
    for (x, y, r) in ((36, 40, 5), (56, 34, 6), (68, 46, 4)):
        out += circle(x, y, r, "#e8ffd8", "none", 0)
    out += path("M40,52 L38,80 C44,84 56,84 62,80 L60,52", "#e8e1c8", W, 4)
    out += circle(22, 82, 4, c, "none", 0) + circle(80, 80, 3, c, "none", 0) + circle(74, 88, 2.5, c, "none", 0)
    return out


def g_spore_dash(c, d):
    out = cloud(30, 62, 0.8, c)
    out += path("M44,42 L84,42 M70,30 L86,42 L70,54", "none", W, 7)
    out += circle(22, 40, 3, c, "none", 0) + circle(14, 50, 2.5, c, "none", 0)
    return out


def g_spore_ult(c, d):
    out = cloud(50, 50, 1.35, c)
    # Totenkopf
    out += path("M40,52 C40,38 60,38 60,52 L58,58 L42,58 Z", "#f4ffe8", INK, 2.5)
    out += circle(45, 50, 3.4, INK, "none", 0) + circle(55, 50, 3.4, INK, "none", 0)
    out += line(46, 58, 46, 62, "#f4ffe8", 3) + line(50, 58, 50, 62, "#f4ffe8", 3) + line(54, 58, 54, 62, "#f4ffe8", 3)
    return out


def g_nova_passive(c, d):
    out = path(arc_path(50, 56, 30, math.radians(200), math.radians(340)), "none", c, 4, 'stroke-dasharray="6 6"')
    out += path("M50,84 L50,24 M36,38 L50,22 L64,38", "none", W, 7)
    out += circle(80, 30, 5, c, "none", 0) + circle(22, 40, 3.5, c, "none", 0)
    return out


def g_nova_ability(c, d):
    out = circle(20, 50, 9, c, W, 3)
    for i, r in enumerate((24, 40, 56)):
        out += path(arc_path(20, 50, r, -0.7, 0.7), "none", W if i == 0 else c, 6 - i)
    out += arrow_head(86, 50, 0.0, 10, W, 5) + line(70, 50, 86, 50, W, 5)
    return out


def g_nova_dash(c, d):
    out = path("M14,70 C28,40 40,80 54,50 S76,34 86,40", "none", c, 6)
    out += arrow_head(86, 40, math.atan2(6, 10), 11, W, 5)
    out += pig_silhouette(32, 34, 0.55, "none", W, 2.5, 'opacity="0.6"')
    for (x, y) in ((22, 26), (70, 70), (80, 60)):
        out += circle(x, y, 2.5, W, "none", 0)
    return out


def g_nova_ult(c, d):
    out = circle(50, 50, 34, d, c, 3)
    for k in range(4):
        a0 = k * math.pi / 2
        pts = []
        for t in range(0, 22):
            tt = t / 21.0
            r = 32 - 26 * tt
            a = a0 + tt * 3.2
            pts.append(f"{50 + math.cos(a) * r:.1f},{50 + math.sin(a) * r:.1f}")
        out += path("M" + " L".join(pts), "none", W if k % 2 == 0 else c, 3.5)
    out += circle(50, 50, 7, INK, W, 2.5)
    return out


def g_klinge_passive(c, d):
    return sword(24, 78, 70, 22, c) + sword(76, 78, 30, 22, "#ffffff")


def g_klinge_ability(c, d):
    out = path(arc_path(50, 50, 32, math.radians(-160), math.radians(120)), "none", c, 5, 'stroke-dasharray="7 6"')
    out += arrow_head(50 + math.cos(math.radians(120)) * 32, 50 + math.sin(math.radians(120)) * 32, math.radians(120 + 90), 10, c, 5)
    out += sword(36, 64, 66, 34, W.replace("#ffffff", "#e8eef8"))
    return out


def g_klinge_dash(c, d):
    out = speed_lines(12, 50, 3, 26, 12, c, 4)
    out += sword(30, 50, 88, 50, "#e8eef8", 4, 9)
    return out


def g_klinge_ult(c, d):
    out = circle(50, 50, 34, "none", c, 3, 'stroke-dasharray="5 6" opacity="0.8"')
    for i in range(4):
        a = math.pi / 2 * i + 0.3
        x1, y1 = 50 + math.cos(a) * 8, 50 + math.sin(a) * 8
        x2, y2 = 50 + math.cos(a + 0.5) * 38, 50 + math.sin(a + 0.5) * 38
        out += sword(x1, y1, x2, y2, c if i % 2 else "#e8eef8", 3, 7)
    out += circle(50, 50, 6, W, "none", 0)
    return out


def g_bastion_passive(c, d):
    out = shield(50, 52, 1.25, d)
    out += path("M50,36 L50,66 M35,51 L65,51", "none", c, 8)
    out += path(arc_path(50, 52, 42, math.radians(200), math.radians(250)), "none", W, 3) + path(arc_path(50, 52, 42, math.radians(290), math.radians(340)), "none", W, 3)
    return out


def g_bastion_ability(c, d):
    out = path("M18,54 L44,54", "none", W, 3, 'stroke-dasharray="4 4"')
    out += '<g transform="translate(64,50) rotate(90)">'
    out += path("M-16,-14 L-16,4 A16,16 0 0 0 16,4 L16,-14 L6,-14 L6,4 A6,6 0 0 1 -6,4 L-6,-14 Z", c, W, 3.5)
    out += f'<rect x="-16" y="-20" width="10" height="7" fill="{W}"/><rect x="6" y="-20" width="10" height="7" fill="{W}"/>'
    out += "</g>"
    for i in range(3):
        out += path(arc_path(88, 50, 6 + i * 6, math.radians(140), math.radians(220)), "none", c, 3)
    out += pig_silhouette(16, 74, 0.45, "none", W, 2.5)
    return out


def g_bastion_dash(c, d):
    out = speed_lines(10, 50, 3, 24, 12, W, 4)
    out += '<g transform="translate(58,50)">' + shield(0, 0, 1.15, c) + path("M-8,-6 L8,-6 M-8,4 L8,4", "none", W, 3) + "</g>"
    out += path("M84,32 L88,22 M86,50 L96,50 M84,68 L88,78", "none", c, 4)
    return out


def g_bastion_ult(c, d):
    out = path("M14,78 A36,36 0 0 1 86,78 Z", d, c, 4)
    out += path("M26,78 A24,24 0 0 1 74,78", "none", c, 2.5, 'opacity="0.7"')
    out += path("M50,42 L50,78 M24,60 Q50,48 76,60", "none", c, 2.5, 'opacity="0.7"')
    out += path("M50,58 L50,70 M44,64 L56,64", "none", W, 4)
    out += line(10, 80, 90, 80, W, 4)
    out += arrow_head(14, 34, math.radians(225), 8, W, 4) + line(14, 34, 26, 44, W, 4)
    return out


def g_phantom_passive(c, d):
    out = pig_silhouette(36, 56, 1.0, "none", W, 3, 'stroke-dasharray="4 4" opacity="0.7"')
    out += sword(80, 84, 56, 42, c, 4, 7)
    return out


def g_phantom_ability(c, d):
    out = pig_silhouette(30, 58, 1.0, "none", W, 3, 'stroke-dasharray="4 5" opacity="0.55"')
    out += pig_silhouette(66, 58, 1.0, c, W, 3)
    out += speed_lines(84, 58, 2, 10, 10, W, 3)
    return out


def g_phantom_dash(c, d):
    out = ""
    for i, op in enumerate((0.25, 0.5, 0.8)):
        out += pig_silhouette(24 + i * 20, 58, 0.75, "none", W, 3, f'opacity="{op}"')
    out += path("M70,58 L90,58 M80,48 L92,58 L80,68", "none", c, 6)
    return out


def g_phantom_ult(c, d):
    out = path("M60,16 A34,34 0 1 0 84,70 A28,28 0 1 1 60,16 Z", c, W, 3.5)
    out += path("M26,56 Q38,46 50,56 Q38,66 26,56 Z", "#ffffff", W, 2.5)
    out += circle(38, 56, 4, INK, "none", 0)
    for (x, y) in ((72, 30), (80, 44), (66, 86)):
        out += path(f"M{x},{y - 4} L{x + 1.2},{y - 1.2} L{x + 4},{y} L{x + 1.2},{y + 1.2} L{x},{y + 4} L{x - 1.2},{y + 1.2} L{x - 4},{y} L{x - 1.2},{y - 1.2}Z", W, "none", 0)
    return out


def g_druid_passive(c, d):
    out = path("M24,76 C20,40 50,18 80,20 C82,50 60,80 24,76 Z", c, W, 4)
    out += path("M24,76 C40,58 54,44 70,30", "none", W, 3)
    out += path("M74,62 L74,86 M62,74 L86,74", "none", W, 7)
    return out


def g_druid_ability(c, d):
    out = ""
    for x in (34, 50, 66):
        out += path(f"M{x},86 C{x - 8},70 {x + 8},58 {x},44 C{x - 6},34 {x + 4},24 {x},16", "none", "#8a5a2b", 9)
        out += path(f"M{x},86 C{x - 8},70 {x + 8},58 {x},44 C{x - 6},34 {x + 4},24 {x},16", "none", c, 4)
    for (x, y, f) in ((26, 40, 1), (58, 30, -1), (42, 62, 1), (74, 56, -1)):
        out += path(f"M{x},{y} q{8 * f},-10 {16 * f},-4 q-6,8 -{16 * f},4z", c, W, 2)
    out += line(14, 88, 86, 88, W, 4)
    return out


def g_druid_dash(c, d):
    out = line(84, 12, 84, 40, W, 4) + line(76, 14, 92, 14, W, 4)
    out += path("M28,74 C30,40 60,24 82,20", "none", "#8a5a2b", 8) + path("M28,74 C30,40 60,24 82,20", "none", c, 4)
    for (x, y) in ((36, 50), (52, 32)):
        out += path(f"M{x},{y} q8,-10 16,-4 q-6,8 -16,4z", c, W, 2)
    out += pig_silhouette(26, 80, 0.55, d, W, 2.5)
    return out


def g_druid_ult(c, d):
    # Keilerkopf von vorn
    out = path("M20,40 L30,18 L40,34 L60,34 L70,18 L80,40 C86,56 76,80 50,84 C24,80 14,56 20,40 Z", "#8a5a2b", W, 4)
    out += path("M34,64 C34,54 66,54 66,64 C66,74 34,74 34,64 Z", "#e9b3a0", W, 3)
    out += circle(44, 64, 3, INK, "none", 0) + circle(56, 64, 3, INK, "none", 0)
    out += path("M34,70 C26,68 22,58 26,50", "none", "#fff6dc", 5) + path("M66,70 C74,68 78,58 74,50", "none", "#fff6dc", 5)
    out += circle(38, 46, 4, "#ffcf40", INK, 1.5) + circle(62, 46, 4, "#ffcf40", INK, 1.5)
    out += path("M44,24 L50,14 L56,24", "none", c, 4)
    return out


def g_vampire_passive(c, d):
    out = circle(50, 50, 30, "none", W, 2.5, 'stroke-dasharray="4 6" opacity="0.7"')
    for i in range(4):
        a = math.pi / 2 * i + 0.4
        out += circle(50 + math.cos(a) * 30, 50 + math.sin(a) * 30, 6, c, W, 2)
    out += drop(50, 50, 1.2, c)
    return out


def g_vampire_ability(c, d):
    out = ""
    for (x, y, ang) in ((28, 30, 25), (24, 58, 0), (34, 80, -25)):
        out += path(f"M{x - 12},{y + 10} Q{x - 2},{y} {x + 20},{y}", "none", c, 3, 'opacity="0.7"')
        out += f'<g transform="translate({x + 28},{y}) rotate({ang - 90})">' + drop(0, 0, 0.75, c, W, 2.5) + "</g>"
    out += circle(86, 54, 8, "none", W, 3) + line(86, 42, 86, 66, W, 2) + line(74, 54, 98, 54, W, 2)
    return out


def g_vampire_dash(c, d):
    out = speed_lines(10, 50, 3, 26, 12, c, 4)
    out += drop(64, 52, 1.5, c)
    out += path("M86,38 L94,50 L86,62", "none", W, 5)
    return out


def g_vampire_ult(c, d):
    return bat(50, 36, 1.4, "#2a1420") + bat(26, 70, 0.8, c) + bat(74, 72, 0.8, c) + bat(50, 86, 0.5, "#2a1420")


def g_vampire_melee_passive(c, d):
    out = shield(50, 50, 1.4, d)
    out += drop(50, 52, 1.2, c, W, 2.5)
    return out


def g_vampire_melee_ability(c, d):
    pts = []
    for i in range(16):
        a = math.pi / 8 * i - math.pi / 2
        r = 40 if i % 2 == 0 else 22
        pts.append((50 + math.cos(a) * r, 50 + math.sin(a) * r))
    out = poly(pts, c, W, 3)
    out += shield(50, 50, 0.6, d, 3)
    return out


def g_vampire_melee_dash(c, d):
    out = drop(20, 56, 0.9, c)
    out += path("M36,52 L84,52 M70,38 L86,52 L70,66", "none", W, 7)
    out += speed_lines(38, 74, 2, 20, 8, c, 3)
    return out


def g_vampire_melee_ult(c, d):
    out = pig_silhouette(50, 54, 0.75, d, W, 3)
    for i in range(5):
        a = math.pi * 2 / 5 * i - math.pi / 2
        x, y = 50 + math.cos(a) * 36, 54 + math.sin(a) * 32
        out += f'<g transform="translate({x:.1f},{y:.1f}) rotate({math.degrees(a) - 90:.1f})">' + drop(0, 0, 0.55, c, W, 2) + "</g>"
        out += line(50 + math.cos(a) * 28, 54 + math.sin(a) * 25, 50 + math.cos(a) * 20, 54 + math.sin(a) * 18, W, 2.5, 'opacity="0.7"')
    return out


def g_zeit_passive(c, d):
    out = path("M30,86 L40,22 L60,22 L70,86 Z", d, W, 4)
    out += line(50, 74, 64, 34, c, 4) + circle(60, 46, 6, c, W, 2.5)
    out += path(arc_path(50, 74, 34, math.radians(-125), math.radians(-55)), "none", W, 3, 'stroke-dasharray="4 5"')
    return out


def g_zeit_ability(c, d):
    out = path("M12,80 A38,38 0 0 1 88,80 Z", d, c, 4)
    out += clock(50, 60, 17, "none", (-60, 30))
    out += line(8, 82, 92, 82, W, 4)
    return out


def g_zeit_dash(c, d):
    out = clock(50, 50, 22, d, (-90, 200))
    out += path(arc_path(50, 50, 34, math.radians(-60), math.radians(200)), "none", c, 5)
    a = math.radians(-60)
    out += arrow_head(50 + math.cos(a) * 34, 50 + math.sin(a) * 34, math.radians(-150), 11, c, 5)
    return out


def g_zeit_ult(c, d):
    out = path("M30,16 L70,16 M30,84 L70,84", "none", W, 6)
    out += path("M34,18 C34,40 48,44 48,50 C48,56 34,60 34,82 L66,82 C66,60 52,56 52,50 C52,44 66,40 66,18 Z", d, W, 4)
    out += path("M40,30 L60,30 C58,40 52,44 50,48 C48,44 42,40 40,30 Z", c, "none", 0)
    out += path("M38,80 C42,68 58,68 62,80 Z", c, "none", 0)
    out += snowflake(80, 70, 10, W, 2.5)
    return out


def g_flocke_passive(c, d):
    return snowflake(50, 50, 30, W, 4.5) + circle(50, 50, 7, c, W, 2.5)


def g_flocke_ability(c, d):
    out = poly([(14, 62), (64, 40), (90, 26), (70, 52), (20, 72)], c, W, 3.5)
    out += line(22, 66, 74, 42, W, 2.5, 'opacity="0.7"')
    out += snowflake(80, 72, 12, W, 3)
    return out


def g_flocke_dash(c, d):
    out = path("M10,74 L90,74", "none", c, 9) + path("M14,74 L86,74", "none", W, 2.5, 'opacity="0.8"')
    out += path("M34,58 L70,58 M58,46 L74,58 L58,70", "none", W, 6)
    out += speed_lines(12, 52, 2, 16, 10, c, 3)
    out += snowflake(84, 30, 8, W, 2.5)
    return out


def g_flocke_ult(c, d):
    out = path(arc_path(50, 50, 36, math.radians(-30), math.radians(110)), "none", c, 5)
    out += path(arc_path(50, 50, 36, math.radians(150), math.radians(290)), "none", c, 5)
    out += arrow_head(50 + math.cos(math.radians(110)) * 36, 50 + math.sin(math.radians(110)) * 36, math.radians(200), 9, c, 5)
    out += arrow_head(50 + math.cos(math.radians(290)) * 36, 50 + math.sin(math.radians(290)) * 36, math.radians(20), 9, c, 5)
    out += snowflake(50, 50, 22, W, 4)
    return out


GLYPHS = {}
for hero in HERO_COLORS:
    key = "zeit" if hero == "zeitschlaeger" else hero
    for kind in ("passive", "ability", "dash", "ult"):
        GLYPHS[(hero, kind)] = globals()[f"g_{key}_{kind}"]

# Rand je Art: Fähigkeit in Heldenfarbe, Dash hell, Ulti gold, Passiv grau.
KIND_BORDER = {"ability": None, "dash": "#dfe6f2", "ult": "#ffcf40", "passive": "#8a93a6"}


def build(hero, kind):
    col = HERO_COLORS[hero]
    c = hexc(col)
    d = hexc(col, 0.42)
    bg_top = hexc(mix(col, (0.05, 0.06, 0.10), 0.62))
    bg_bot = hexc(mix(col, (0.02, 0.02, 0.05), 0.86))
    border = KIND_BORDER[kind] or c
    glyph = GLYPHS[(hero, kind)](c, d)
    ult_glow = ""
    if kind == "ult":
        ult_glow = '<rect x="7" y="7" width="86" height="86" rx="13" fill="none" stroke="#ffcf40" stroke-width="1.5" opacity="0.55"/>'
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 100 100">
<defs>
<radialGradient id="bg" cx="50%" cy="35%" r="75%">
<stop offset="0" stop-color="{bg_top}"/>
<stop offset="1" stop-color="{bg_bot}"/>
</radialGradient>
<clipPath id="frame"><rect x="2" y="2" width="96" height="96" rx="16"/></clipPath>
</defs>
<rect x="2" y="2" width="96" height="96" rx="16" fill="url(#bg)"/>
<g clip-path="url(#frame)">{glyph}</g>
<rect x="2.5" y="2.5" width="95" height="95" rx="16" fill="none" stroke="{border}" stroke-width="4"/>
{ult_glow}
</svg>
'''


def main():
    os.makedirs(OUT, exist_ok=True)
    count = 0
    for (hero, kind) in GLYPHS:
        with open(os.path.join(OUT, f"{hero}_{kind}.svg"), "w", encoding="utf-8") as f:
            f.write(build(hero, kind))
        count += 1
    print(f"{count} Icons geschrieben nach {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
