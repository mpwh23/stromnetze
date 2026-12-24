# -*- coding: utf-8 -*-
"""Plaene und Listen aus dem Modell: Grundriss, Schnitt, Wandansicht (SVG im Massstab), Raumbuch, Einbauten, Stromkreise (CSV/JSON).

Papiermass in mm. Grundriss: rechts = Westen, oben = Sueden (Garten), wie in den bisherigen Plaenen."""
import csv, datetime, io, json, math
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import linemerge, polygonize, polylabel, unary_union
from ifc_kern import Fehler, zahl

from ifc_zeichnen import KURZ, kurz
GEWERK = {'EL': '#c81e1e', 'PV': '#b45309', 'DA': '#6d28d9', 'KW': '#1d4ed8', 'WW': '#be185d', 'AW': '#57534e', 'HZ': '#c2410c', 'LU': '#0f766e'}
SCHNITT = {'IfcWall': '#aeb6c1', 'IfcBeam': '#c98a80', 'IfcSlab': '#c3c8cf', 'IfcRoof': '#c9a694', 'IfcCovering': '#e8e2d2', 'IfcChimney': '#b58a7c', 'IfcStair': '#cdb08c'}
BLICK = {'IfcWindow': '#dcecf7', 'IfcDoor': '#efe3d3', 'IfcStair': '#f4ecdf', 'IfcSolarDevice': '#cfd8e6'}
STIL = ('.s{stroke:#111;stroke-width:.35;stroke-linejoin:round}.v{stroke:#6b7280;stroke-width:.13;stroke-linejoin:round}.v2{fill:none;stroke:#6b7280;stroke-width:.18}.d{fill:none;stroke:#6b7280;stroke-width:.15;stroke-dasharray:1.2 .8}'
        '.m{fill:none;stroke:#374151;stroke-width:.13}.mt{font-size:2.1px;fill:#111}.r{font-size:2.9px;font-weight:700;fill:#111}.r2{font-size:2.1px;fill:#374151}.e{fill:none;stroke-width:.3;stroke-linecap:round}.et{font-size:1.7px}'
        '.k{fill:none;stroke-width:.3;stroke-dasharray:1.6 .7}.t{font-size:3.6px;font-weight:700}.t2{font-size:2.3px;fill:#374151}text{font-family:Helvetica,Arial,sans-serif}')

FARBE = {'tuer': BLICK['IfcDoor'], 'fenster': BLICK['IfcWindow']}
def esc(t): return str(t).replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('"', '&quot;')
def mass(v):
    t = f'{abs(v):.3f}'; t = t[:-1] if t.endswith('0') else t
    return ('-' if v < 0 and float(t) else '') + t.replace('.', ',')
def n2(v): return f'{v:.2f}'.rstrip('0').rstrip('.') if '.' in f'{v:.2f}' else f'{v:.2f}'
def polys(g):
    if g.is_empty: return []
    if g.geom_type == 'Polygon': return [g]
    return [p for q in getattr(g, 'geoms', ()) for p in polys(q)]

def schnittflaeche(v, f, h):
    """Schnitt eines geschlossenen Netzes (Spalten u, w, d) mit der Ebene d = h"""
    d = v[:, 2] - h; d = np.where(abs(d) < 1e-6, 1e-6, d); S = []
    for t in f[(d[f] > 0).any(1) & (d[f] < 0).any(1)]:
        p = []
        for i, j in ((0, 1), (1, 2), (2, 0)):
            a, b = sorted((t[i], t[j]))
            if (d[a] > 0) != (d[b] > 0): k = d[a] / (d[a] - d[b]); q = v[a] + (v[b] - v[a]) * k; p.append((round(q[0], 5), round(q[1], 5)))
        if len(p) == 2 and p[0] != p[1]: S.append(LineString(p))
    if not S: return Polygon()
    # innen = ungerade Zahl von Umrisslinien ueber dem Pruefpunkt
    K = np.array([c for l in S for c in l.coords]).reshape(-1, 2, 2); innen = []
    for p in polygonize(unary_union(S)):
        if p.area < 1e-8: continue
        c = p.representative_point(); a, b = K[:, 0], K[:, 1]; k = (a[:, 0] > c.x) != (b[:, 0] > c.x)
        if (a[k, 1] + (c.x - a[k, 0]) * (b[k, 1] - a[k, 1]) / (b[k, 0] - a[k, 0]) > c.y).sum() % 2: innen.append(p)
    return unary_union(innen).buffer(0) if innen else Polygon()

def flaechen(v, f, ab=None):
    """Zum Betrachter (Richtung +d) zeigende ebene Flaechen hinter der Ebene ab: [(Tiefe, Polygon)]"""
    t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); gr = []
    for i in np.nonzero(L > 1e-9)[0]:
        m = n[i] / L[i]
        if abs(m[2]) < 0.02: continue
        p = t[i]
        if ab is not None:
            q = []
            for a, b in zip(p, np.roll(p, -1, 0)):
                if a[2] >= ab: q.append(a)
                if (a[2] >= ab) != (b[2] >= ab): q.append(a + (b - a) * (ab - a[2]) / (b[2] - a[2]))
            if len(q) < 3: continue
            p = np.array(q)
        g = Polygon(p[:, :2])
        if g.area <= 1e-7: continue
        m = m * (1 if m[2] > 0 else -1); c = float(m @ p[0])
        for mm, cc, l in gr:
            if abs(mm - m).max() < 0.004 and abs(cc - c) < 0.006: break
        else: l = []; gr.append((m, c, l))
        l.append((g.buffer(5e-4, join_style=2), float(p[:, 2].min()), float(p[:, 2].mean())))
    return [(sum(q[2] for q in l) / len(l), unary_union([q[0] for q in l]).buffer(-5e-4, join_style=2).buffer(0)) for _, _, l in gr]


class Blatt:
    """u nach rechts, w nach oben, beides in Metern"""
    def __init__(s, m, u0, w0, u1, w1, rand=(14, 14, 14, 24)):
        s.m, s.u0, s.w1, s.w0, s.u1 = m, u0, w1, w0, u1; s.k = 1000 / m; s.l, s.o, s.r, s.un = rand; s.t = []
        s.b, s.h = s.l + s.r + (u1 - u0) * s.k, s.o + s.un + (w1 - w0) * s.k
    def p(s, u, w): return s.l + (u - s.u0) * s.k, s.o + (s.w1 - w) * s.k
    def weg(s, g):
        a = []
        for q in polys(g):
            for r in [q.exterior, *q.interiors]: a.append('M' + 'L'.join('%s %s' % tuple(map(n2, s.p(*c))) for c in list(r.coords)[:-1]) + 'Z')
        return ''.join(a)
    def flaeche(s, g, kl, fill, guid=None, extra=''):
        d = s.weg(g)
        if d: s.t.append(f'<path class="{kl}" fill="{fill}" fill-rule="evenodd"' + (f' data-guid="{guid}"' if guid else '') + f'{extra} d="{d}"/>')
    def linie(s, pts, kl, extra=''): s.t.append(f'<path class="{kl}"{extra} d="M' + 'L'.join('%s %s' % tuple(map(n2, s.p(*c))) for c in pts) + '"/>')
    def text(s, u, w, t, kl='mt', dx=0, dy=0, an='middle', dreh=0, extra=''):
        x, y = s.p(u, w); x += dx; y += dy
        s.t.append(f'<text class="{kl}" x="{n2(x)}" y="{n2(y)}" text-anchor="{an}"' + (f' transform="rotate({dreh} {n2(x)} {n2(y)})"' if dreh else '') + f'{extra}>{esc(t)}</text>')
    def kette(s, werte, ab, waagrecht=True):
        """Masskette; ab = Abstand in Papier-mm vom Blattinhalt (+ unten/rechts, - oben/links)"""
        w = sorted({round(x, 3) for x in werte}); w = [x for i, x in enumerate(w) if i == 0 or x - w[i - 1] > 0.004]
        if len(w) < 2: return
        if waagrecht: y = s.h - s.un + ab if ab > 0 else s.o + ab; P = [s.p(x, 0)[0] for x in w]
        else: y = s.b - s.r + ab if ab > 0 else s.l + ab; P = [s.p(0, x)[1] for x in w]
        z = lambda a, b: f'{n2(a)} {n2(b)}' if waagrecht else f'{n2(b)} {n2(a)}'
        s.t.append(f'<path class="m" d="M{z(P[0], y)}L{z(P[-1], y)}' + ''.join(f'M{z(a, y - 1.3)}L{z(a, y + 1.3)}M{z(a - .7, y + .7 if waagrecht else y - .7)}L{z(a + .7, y - .7 if waagrecht else y + .7)}' for a in P) + '"/>')
        eng = 0
        for a, b, pa, pb in zip(w, w[1:], P, P[1:]):
            t = mass(b - a); br = len(t) * 1.15; c = (pa + pb) / 2; dy = -0.7
            if abs(pb - pa) < br + .4: dy = 2.6 if eng % 2 == 0 else 4.7; eng += 1
            else: eng = 0
            if waagrecht: s.t.append(f'<text class="mt" x="{n2(c)}" y="{n2(y + dy)}" text-anchor="middle">{t}</text>')
            else: s.t.append(f'<text class="mt" x="{n2(y + dy)}" y="{n2(c)}" text-anchor="middle" transform="rotate(-90 {n2(y + dy)} {n2(c)})">{t}</text>')
    haus = None                                 # Ausschnitt, der zuerst gezeigt wird
    def fertig(s, titel, unter, art):
        y = s.h - 7; s.t += [f'<text class="t" x="{n2(s.l)}" y="{n2(y)}">{esc(titel)}</text>', f'<text class="t2" x="{n2(s.l)}" y="{n2(y + 3.8)}">{esc(unter)}</text>']
        x = s.b - s.r - 1000 / s.m * (1 if s.m > 30 else .5); L = 1000 / s.m * (1 if s.m > 30 else .5)
        s.t.append(f'<path class="m" d="M{n2(x)} {n2(y + 1)}h{n2(L)}M{n2(x)} {n2(y)}v2M{n2(x + L)} {n2(y)}v2"/><text class="mt" x="{n2(x + L / 2)}" y="{n2(y + .3)}" text-anchor="middle">{"1 m" if s.m > 30 else "0,5 m"}</text>')
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{n2(s.b)}mm" height="{n2(s.h)}mm" viewBox="0 0 {n2(s.b)} {n2(s.h)}" data-art="{art}" data-u0="{s.u0:.4f}" data-w1="{s.w1:.4f}" data-l="{s.l}" data-o="{s.o}" data-k="{s.k:.5f}"' + (f' data-haus="{" ".join(map(n2, s.haus))}"' if s.haus else '') + '>'
                f'<style>{STIL}</style><rect class="blatt" width="{n2(s.b)}" height="{n2(s.h)}" fill="#fff"/>' + ''.join(s.t) + '</svg>')


def symbol(typ, menge=None):
    """Schaltzeichen: Wand unten bei y=0, Raum nach oben (-y), Groesse in Papier-mm"""
    if typ in ('steckdose', 'doppelsteckdose', 'herdanschluss'):
        return '<path d="M0 0V-1.1M-1.3 -2.4A1.3 1.3 0 0 1 1.3 -2.4M-1.3 -1.1H1.3"/>'.replace('M-1.3 -2.4A1.3 1.3 0 0 1 1.3 -2.4', 'M-1.3 -2.4A1.3 1.3 0 0 0 1.3 -2.4') + ('<path d="M1.5 -.5L2.3 -1.3M1.9 -.5L2.7 -1.3"/>' if typ == 'doppelsteckdose' else '<path d="M-.5 -3.1H.5"/>' if typ == 'herdanschluss' else '')
    if typ == 'schalter': return '<circle cx="0" cy="-.8" r=".7"/><path d="M.4 -1.3L1.6 -3.1L2.3 -2.6"/>'
    if typ == 'leuchte': return '<circle cx="0" cy="-1.4" r="1.4"/><path d="M-1 -2.4L1 -.4M1 -2.4L-1 -.4"/>'
    if typ == 'abzweigdose': return '<circle cx="0" cy="-1" r="1"/><circle cx="0" cy="-1" r=".3" fill="currentColor"/>'
    if typ == 'datendose': return '<path d="M-1.3 0H1.3L0 -2.2Z"/>'
    if typ == 'verteiler': return '<rect x="-2.4" y="-2" width="4.8" height="2"/><path d="M-2.4 0L2.4 -2V0Z" fill="currentColor"/>'
    t = {'stromzaehler': 'kWh', 'wasserzaehler': 'm³', 'heizkoerper': 'HK', 'speicher': 'Sp', 'waschbecken': 'WB', 'absperrhahn': 'V'}.get(typ, '?')
    return f'<rect x="-1.9" y="-2.4" width="3.8" height="2.4"/><text x="0" y="-.6" text-anchor="middle" font-size="1.7" fill="currentColor" stroke="none">{t}</text>'

def _einbau(b, e, u, w, dreh, kreis=True):
    c = GEWERK.get(e['gewerk'], '#111'); x, y = b.p(u, w); p = e['eigenschaften']
    b.t.append(f'<g class="e eb" data-guid="{e["guid"]}" stroke="{c}" color="{c}" transform="translate({n2(x)} {n2(y)}) rotate({dreh})"><title>{esc(e["name"])}</title><circle class="griff" r="2.6" cy="-1.2" fill="#fff" fill-opacity=".01" stroke="none"/>{symbol(p.get("Typ"))}</g>')
    if kreis and e['stromkreis']:
        a = math.radians(dreh); b.t.append(f'<text class="et" fill="{c}" x="{n2(x + 4.4 * math.sin(a))}" y="{n2(y - 4.4 * math.cos(a) + .6)}" text-anchor="middle">{esc(e["stromkreis"][:14])}</text>')


def _geschoss(m, g):
    G = m.sicht()['geschosse']; k = [x for x in G if g in (x['name'], kurz(x['name']), x['guid'])]
    if not k: raise Fehler(f'Geschoss „{g}“ gibt es nicht', moeglich=[kurz(x['name']) for x in G])
    return k[0]

def _netze(m):
    if not hasattr(m, '_netze'): m._netze = [(k, np.array(k['v']).reshape(-1, 3), np.array(k['f']).reshape(-1, 3)) for k in m.sicht()['koerper']]
    return m._netze

def _fuss(version, extra=''): return f'Modell Version {version} · {datetime.date.today():%d.%m.%Y}' + (f' · {extra}' if extra else '')

def grundriss(m, q, version):
    g = _geschoss(m, q.get('geschoss', 'EG')); M = zahl(q.get('massstab', 50), 'massstab', 5, 500); hh = zahl(q.get('hoehe', 1.0), 'hoehe', 0.05, 4); z = g['okff'] + hh; a = m.sicht(); N = _netze(m)
    ein, ma = q.get('einbauten', '1') == '1', q.get('masse', '1') == '1'
    hier = [(k, v, f) for k, v, f in N if not k['einbau'] and k['klasse'] != 'IfcSpace' and v[:, 2].min() < z]
    cut = [(k, schnittflaeche(v, f, z)) for k, v, f in hier if v[:, 2].max() > z and k['klasse'] not in ('IfcDoor', 'IfcStair', 'IfcWindow')]; cut = [(k, c) for k, c in cut if not c.is_empty]
    huelle = unary_union([c for k, c in cut] + [Polygon(v[t][:, :2]) for k, v, f in hier if k['geschoss'] == g['name'] and k['klasse'] in ('IfcSlab',) for t in f if Polygon(v[t][:, :2]).area > 1e-6])
    if huelle.is_empty: raise Fehler('In dieser Höhe gibt es nichts zu schneiden')
    waende = unary_union([c for k, c in cut if k['klasse'] in ('IfcWall', 'IfcChimney', 'IfcBeam', 'IfcRoof', 'IfcCovering')]); ux0, uy0, ux1, uy1 = huelle.bounds
    rest = [(k, v, f) for k, v, f in hier if k['geschoss'] == g['name'] and v[:, 2].max() > g['okff'] - 0.5 and k['klasse'] in ('IfcSlab', 'IfcRailing', 'IfcBuildingElementProxy', 'IfcUnitaryEquipment', 'IfcSolarDevice', 'IfcPipeSegment')]
    for k, v, f in rest: ux0, uy0, ux1, uy1 = min(ux0, v[:, 0].min()), min(uy0, v[:, 1].min()), max(ux1, v[:, 0].max()), max(uy1, v[:, 1].max())
    b = Blatt(M, ux0, uy0, ux1, uy1, (26, 24, 26, 40) if ma else (8, 8, 8, 20))
    for k, v, f in sorted(rest, key=lambda x: x[1][:, 2].max()):
        u = unary_union([Polygon(p).buffer(1e-4) for p in v[f][:, :, :2] if Polygon(p).area > 1e-8]).buffer(-1e-4); b.flaeche(u, 'v', '#fafafa' if k['klasse'] == 'IfcSlab' else '#eef1f4', k['guid'])
    for r in a['raeume']:
        if r['geschoss'] == g['name']: b.flaeche(Polygon(r['umriss']), 'raum', '#fffdf5', r['guid'], f' data-raum="{esc(r["code"])}"')
    # Treppen: eigener Lauf bis zur Schnitthoehe, darueber gestrichelt, darunter der Lauf aus dem Geschoss darunter
    eigen = Polygon()
    for k, v, f in sorted((x for x in N if x[0]['klasse'] == 'IfcStair'), key=lambda x: x[0]['geschoss'] != g['name']):
        if k['geschoss'] != g['name'] and abs(v[:, 2].max() - g['okff']) > 0.45: continue
        t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); st = {}
        for i in np.nonzero(n[:, 2] > 1e-7)[0]:
            if n[i, 2] / np.linalg.norm(n[i]) > 0.99: st.setdefault(round(float(t[i, 0, 2]), 3), []).append(Polygon(t[i][:, :2]).buffer(1e-4))
        for h, l in sorted(st.items()):
            p = unary_union(l).buffer(-1e-4)
            if k['geschoss'] == g['name']:
                if h <= z: b.flaeche(p, 'v', '#f6efe3', k['guid']); eigen = eigen.union(p.buffer(0.002))
                else: b.flaeche(p.difference(eigen), 'd', 'none', k['guid'])
            else: b.flaeche(p.difference(eigen), 'v', '#efe9df', k['guid'])
    drin = [o for o in a['objekte'] if o['geschoss'] == g['name'] and any(r['geschoss'] == g['name'] and Polygon(r['umriss']).contains(Point(o['x'], o['y'])) for r in a['raeume'])]
    for o in drin:                                                               # Moebel, Geraete, Speicher in den Raeumen
        for p in o['grund']:
            if len(p) > 2: b.flaeche(Polygon(p).buffer(0), 'v2', '#e3f1ee' if o['ueber'] < 1.2 else 'none', o['guid'])
    dg = {o['guid'] for o in drin}
    for k, c in cut:
        if k['guid'] not in dg: b.flaeche(c, 's', SCHNITT.get(k['klasse'], '#dfe3e8'), k['guid'])
    for o in a['oeffnungen']:
        if o['geschoss'] != g['name'] or 'loch' not in o: continue
        (x0, y0, z0), (x1, y1, z1) = o['loch']; w = o['inwand']; r = box(x0, y0, x1, y1)
        if not w: b.flaeche(box(o['min'][0], o['min'][1], o['max'][0], o['max'][1]), 'd', 'none', o['guid']); continue
        if z0 < z < z1: b.flaeche(r, 'oeff', '#fff', o['guid'], f' data-oeffnung="{o["art"]}"')
        elif o['art'] == 'durchgang': b.flaeche(r, 'd', 'none', o['guid'], ' data-oeffnung="durchgang"')
        if o['art'] == 'fenster':
            kl = 'v2' if z0 < z < z1 else 'd'; b.flaeche(r, kl, 'none', o['guid'], ' data-oeffnung="fenster"')
            if z0 < z < z1: b.linie([(x0, (o['min'][1] + o['max'][1]) / 2), (x1, (o['min'][1] + o['max'][1]) / 2)] if x1 - x0 > y1 - y0 else [((o['min'][0] + o['max'][0]) / 2, y0), ((o['min'][0] + o['max'][0]) / 2, y1)], 'v2')
        elif 'anschlag' in o:
            A, O = o['anschlag'], o['offen']; R = math.dist(A, O); mx, my = (o['min'][0] + o['max'][0]) / 2, (o['min'][1] + o['max'][1]) / 2
            zu = (A[0] + math.copysign(R, mx - A[0]), A[1]) if x1 - x0 > y1 - y0 else (A[0], A[1] + math.copysign(R, my - A[1]))
            (ax, ay), (ox, oy), (cx, cy) = b.p(*A), b.p(*O), b.p(*zu); sw = 1 if (ox - ax) * (cy - ay) - (oy - ay) * (cx - ax) > 0 else 0
            b.t.append(f'<path class="v2" d="M{n2(ax)} {n2(ay)}L{n2(ox)} {n2(oy)}" style="stroke-width:.35;stroke:#7c4a1e"/><path class="v2" d="M{n2(ox)} {n2(oy)}A{n2(R * b.k)} {n2(R * b.k)} 0 0 {sw} {n2(cx)} {n2(cy)}"/>')
            b.text(mx, my, o['name'], 'r2', dy=.7)
    for r in a['raeume']:
        if r['geschoss'] != g['name']: continue
        p = Polygon(r['umriss']); v, f = next((v, f) for k, v, f in N if k['guid'] == r['guid'])
        l2 = schnittflaeche(v, f, r['z0'] + 2.0)
        if not l2.is_empty and l2.area < p.area - 0.05 and v[:, 2].max() - r['z0'] > 2.05:
            kn = [LineString([c0, c1]) for w in polys(l2) for c0, c1 in zip(w.exterior.coords, list(w.exterior.coords)[1:]) if Point((c0[0] + c1[0]) / 2, (c0[1] + c1[1]) / 2).distance(p.exterior) > 0.05]
            zu = (linemerge(kn) if len(kn) > 1 else kn[0]) if kn else None; zu = sorted(getattr(zu, 'geoms', [zu]) if zu is not None and not zu.is_empty else [], key=lambda l: -l.length)
            for i, l in enumerate(zu):
                b.linie(list(l.coords), 'd')
                if i == 0: q = l.interpolate(0.25, True); b.text(q.x, q.y, '2,00 m', 'r2', dy=-.5)
        c = polylabel(p.buffer(0), 0.05); R = c.distance(p.exterior) * b.k; x0, y0, x1, y1 = p.bounds
        if R < 3.5: b.text(c.x, c.y, r['code'], 'r2', dy=.7); continue
        z4 = [('r', f"{r['code']} · {r['name']}" if R > 9 else r['code']), ('r2', mass(r['flaeche']) + ' m²')] + ([('r2', f'{mass(x1 - x0)} × {mass(y1 - y0)}'), ('r2', 'LH ' + mass(float(v[:, 2].max()) - r['z0']))] if R > 9 else [])
        for i, (kl, t) in enumerate(z4): b.text(c.x, c.y, t, kl, dy=(i - (len(z4) - 1) / 2) * 3.1 + .8)
    for o in drin:
        xs, ys = [q[0] for p in o['grund'] for q in p], [q[1] for p in o['grund'] for q in p]
        if not xs: continue
        z8, n8 = [], (max(xs) - min(xs)) * b.k / .95
        for w8 in o['name'].split():
            if z8 and len(z8[-1]) + 1 + len(w8) <= n8: z8[-1] += ' ' + w8
            else: z8.append(w8)
        if max(map(len, z8)) <= n8 and len(z8) * 2.6 <= (max(ys) - min(ys)) * b.k:
            for i, w8 in enumerate(z8): b.text((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, w8, 'r2', dy=(i - (len(z8) - 1) / 2) * 2.6 + .7)
    if ein:
        for e in a['einbauten']:
            if e['punkte']:
                zs = [p[2] for p in e['punkte']]
                if max(zs) > g['okff'] - 0.05 and min(zs) < g['okff'] + 2.7: b.linie([p[:2] for p in e['punkte']], 'k', f' data-guid="{e["guid"]}" stroke="{GEWERK.get(e["gewerk"], "#111")}"')
        d = {k: -(math.degrees(math.atan2(v[1], v[0])) + 90) for k, v in m.richt.items()}      # Symbol zeigt von der Wand in den Raum
        for e in a['einbauten']:
            r = next((r for r in a['raeume'] if r['code'] == e['eigenschaften'].get('Raum')), None)
            if not e['punkte'] and r and r['geschoss'] == g['name']: _einbau(b, e, e['lage'][0], e['lage'][1], d.get(e['seite'], 0))
    if ma:
        hx0, hy0, hx1, hy1 = waende.bounds; (px, py), (qx, qy) = b.p(hx0, hy1), b.p(hx1, hy0); b.haus = (px - 22, py - 22, qx - px + 44, qy - py + 34)
        for y, ab, richt in ((hy1, -1, 'S'), (hy0, 1, 'N')):
            k = [hx0, hx1]
            for o in a['oeffnungen']:
                if o['geschoss'] == g['name'] and o.get('inwand') and o['loch'][0][1] - 0.02 <= y <= o['loch'][1][1] + 0.02: k += [o['loch'][0][0], o['loch'][1][0]]
            b.kette(k, 8 * ab)
            if len(k) > 2: b.kette([hx0, hx1], 15 * ab)
        for x, ab in ((hx0 + 0.8, -1), (hx1 - 0.8, 1)):
            l = LineString([(x, hy0 - 1), (x, hy1 + 1)]).intersection(waende); k = [hy0, hy1]
            for w in getattr(l, 'geoms', [l]):
                if not w.is_empty: k += [w.bounds[1], w.bounds[3]]
            b.kette(k, 8 * ab, False); b.kette([hy0, hy1], 15 * ab, False)
    x, y = b.b - 8, 12; b.t.append(f'<g transform="translate({n2(x)} {n2(y)})"><path class="m" d="M0 -5V5M-1.5 2.5L0 5L1.5 2.5"/><text class="mt" y="8" text-anchor="middle">N</text></g>')
    return f"Grundriss_{kurz(g['name'])}.svg", b.fertig(f"Grundriss {g['name']}", f'M 1:{n2(M)} · Schnitt {mass(hh)} m über Fußboden · ' + _fuss(version), 'grundriss')


def schnitt(m, q, version):
    achse = q.get('achse', 'x'); M = zahl(q.get('massstab', 50), 'massstab', 5, 500); blick = q.get('blick', next(k for k in 'WN' if m.richt[k]['xy'.index(achse)] if True) if achse in ('x', 'y') else 'N').upper(); a = m.sicht()
    if achse not in ('x', 'y') or blick not in [k for k in 'NOSW' if m.richt[k]['xy'.index(achse)]]: raise Fehler('Achse x oder y und eine Blickrichtung quer dazu angeben')
    pos = zahl(q.get('pos', 2.9 if achse == 'x' else 5.0), 'pos', -20, 30); d = np.array([*m.richt[blick], 0.0]); re_ = np.cross(d, [0, 0, 1.0]); R = np.stack([re_, [0, 0, 1.0], d], 1); h = pos * (d[0] + d[1])
    N = [(k, v @ R, f) for k, v, f in _netze(m) if not k['einbau']]; geb = [x for x in N if x[0]['klasse'] != 'IfcSpace']; cut, hint = [], []
    for k, v, f in geb:
        if v[:, 2].max() < h: continue
        if v[:, 2].min() < h:
            c = schnittflaeche(v, f, h)
            if not c.is_empty: cut.append((k, c))
        hint += [(t, p, k) for t, p in flaechen(v, f, h)]
    if not cut: raise Fehler('An dieser Stelle gibt es nichts zu schneiden')
    B = np.array([c.bounds for k, c in cut] + [p.bounds for t, p, k in hint if not p.is_empty]); u0, w0 = B[:, :2].min(0); u1, w1 = B[:, 2:].max(0); b = Blatt(M, u0, w0, u1, w1, (30, 10, 22, 34))
    for t, p, k in sorted(hint, key=lambda x: -x[0]): b.flaeche(p, 'v', BLICK.get(k['klasse'], '#fbfbfb' if t - h < 2 else '#f3f4f6'), k['guid'])
    for k, c in sorted(cut, key=lambda x: x[0]['klasse'] == 'IfcWall'): b.flaeche(c, 's', SCHNITT.get(k['klasse'], '#dfe3e8'), k['guid'])
    for k, v, f in N:
        if k['klasse'] == 'IfcSpace' and v[:, 2].min() < h < v[:, 2].max():
            for p in polys(schnittflaeche(v, f, h)):
                if p.area < 0.6: continue
                c = polylabel(p, 0.05); x0, z0, x1, z1 = p.bounds; b.text(c.x, c.y, k['name'] if (x1 - x0) * b.k > 24 else k['name'].split()[0], 'r'); b.text(c.x, c.y, f'{mass(x1 - x0)} · LH {mass(z1 - z0)}' if (x1 - x0) * b.k > 24 else mass(z1 - z0), 'r2', dy=3.2)
    ok = [g['okff'] for g in a['geschosse']]
    for g in a['geschosse']:
        x, y = b.l - 2, b.p(0, g['okff'])[1]; b.t.append(f'<path class="m" d="M{n2(x)} {n2(y)}h-14M{n2(x - 11)} {n2(y)}l-1.3 -2.2h2.6z"/><text class="mt" x="{n2(x - 14)}" y="{n2(y - 3)}">{("±" if abs(g["okff"]) < 1e-6 else "+" if g["okff"] > 0 else "−") + mass(abs(g["okff"]))}</text><text class="mt" x="{n2(x - 14)}" y="{n2(y + 2.6)}">{KURZ.get(g["name"], "")}</text>')
    b.kette(ok + [w1], 9, False)
    ws = unary_union([c for k, c in cut if k['klasse'] == 'IfcWall'])
    if not ws.is_empty: b.kette([ws.bounds[0], ws.bounds[2]], 9)
    n = {'N': 'Norden', 'S': 'Süden', 'O': 'Osten', 'W': 'Westen'}[blick]
    return f'Schnitt_{achse}{pos:.2f}_Blick_{blick}.svg', b.fertig(f'Schnitt, Blick nach {n}', f'M 1:{n2(M)} · Schnittebene {achse} = {mass(pos)} m · ' + _fuss(version), 'schnitt')


def wandansicht(m, q, version):
    code = q.get('code', ''); M = zahl(q.get('massstab', 20), 'massstab', 2, 200); r, w = m.wand(code); a = m.sicht()
    n = np.array([*w['normale'], 0.0]); re_ = np.array([n[1], -n[0], 0.0]); L0 = np.array([*w['links'], r['z0']]); R = np.stack([re_, [0, 0, 1.0], n], 1)
    v, f = next((v, f) for k, v, f in _netze(m) if k['guid'] == r['ifc'].GlobalId); g = schnittflaeche((v - L0) @ R, f, -0.01).intersection(box(-0.001, -0.05, w['laenge'] + 0.001, 9)); g = max(polys(g), key=lambda p: p.area) if polys(g) else box(0, 0, w['laenge'], 2.4)
    H = g.bounds[3]; b = Blatt(M, 0, 0, w['laenge'], H, (20, 12, 12, 36)); b.flaeche(g, 's', '#fffdf5'); loch = []; kx = [0, w['laenge']]; ky = [0, H]
    b.t[-1] = b.t[-1].replace('<path ', '<path data-wand="1" ')
    for o in a['oeffnungen']:
        if 'loch' not in o or not o['inwand']: continue
        p = (np.array(o['loch']) - L0) @ R; lo, hi = p.min(0), p.max(0)
        if lo[2] > 0.06 or hi[2] < -0.06 or hi[2] > 0.9 or hi[0] < 0.02 or lo[0] > w['laenge'] - 0.02 or hi[0] - lo[0] < 0.2: continue
        loch.append((lo[0], lo[1], hi[0], hi[1])); k = box(*loch[-1]).intersection(g)
        if k.is_empty: continue
        b.flaeche(k, 'v2', FARBE.get(o['art'], '#e5e7eb'), o['guid'], f' data-oeffnung="{o["art"]}" style="fill:{FARBE.get(o["art"], "#e5e7eb")}"')
        x0, y0, x1, y1 = k.bounds; b.text((x0 + x1) / 2, (y0 + y1) / 2, o['name'], 'r'); b.text((x0 + x1) / 2, (y0 + y1) / 2, f'{mass(x1 - x0)} × {mass(y1 - y0)}', 'r2', dy=3.2); kx += [x0, x1]
        if y0 > 0.05 and not any(abs(y0 - q) < 0.02 for q in ky): ky += [y0, y1]
    da = unary_union([schnittflaeche((v_ - L0) @ R, f_, 0.05) for k_, v_, f_ in _netze(m) if not k_['einbau'] and k_['klasse'] in ('IfcWall', 'IfcBeam', 'IfcChimney', 'IfcRoof', 'IfcCovering', 'IfcSlab')] + [box(*o_) for o_ in loch]).buffer(0.004)
    for k in polys(g.difference(da).buffer(-0.05, join_style=2).buffer(0.05, join_style=2)):
        if k.area < 0.05: continue
        b.flaeche(k, 'd', 'none', extra=' style="fill:#e5e7eb"'); x0, y0, x1, y1 = k.bounds; b.text((x0 + x1) / 2, (y0 + y1) / 2, 'offen', 'r2'); b.text((x0 + x1) / 2, (y0 + y1) / 2, f'{mass(x1 - x0)} × {mass(y1 - y0)}', 'r2', dy=3); kx += [x0, x1]
    for e in a['einbauten']:
        if e['punkte'] and e['eigenschaften'].get('Raum', r['code']) == r['code']:
            p = (np.array(e['punkte']) - L0) @ R
            for i in range(len(p) - 1):
                if abs(p[i, 2]) < 0.08 and abs(p[i + 1, 2]) < 0.08: b.linie([p[i, :2], p[i + 1, :2]], 'k', f' data-guid="{e["guid"]}" stroke="{GEWERK.get(e["gewerk"], "#111")}"')
    ex = []
    for e in a['einbauten']:
        p = e['eigenschaften']
        if p.get('Ort') != w['code'] or e['punkte']: continue
        kb = next(k for k, _, _ in _netze(m) if k['guid'] == e['guid']); vv = (np.array(kb['v']).reshape(-1, 3) - L0) @ R; lo, hi = vv.min(0), vv.max(0); c = GEWERK.get(e['gewerk'], '#111'); u, h = p['Abstand_links'], p['Hoehe']; x, y = b.p(u, h); ex.append(u)
        bw, bh = max((hi[0] - lo[0]) * b.k, 1.6), max((hi[1] - lo[1]) * b.k, 1.6)
        b.t.append(f'<g class="e eb" data-guid="{e["guid"]}" stroke="{c}" color="{c}" transform="translate({n2(x)} {n2(y)})"><title>{esc(e["name"])}</title><rect class="griff" x="{n2(-max(bw, 5) / 2)}" y="{n2(-max(bh, 5) / 2)}" width="{n2(max(bw, 5))}" height="{n2(max(bh, 5))}" fill="#fff" fill-opacity=".01" stroke="none"/><rect x="{n2(-bw / 2)}" y="{n2(-bh / 2)}" width="{n2(bw)}" height="{n2(bh)}" fill="#fff"/>'
                   + (f'<circle r="{n2(min(bw, bh) * .32)}"/>' if p.get('Typ') in ('steckdose', 'herdanschluss') else f'<circle cx="{n2(-bw / 4)}" r="{n2(bh * .32)}"/><circle cx="{n2(bw / 4)}" r="{n2(bh * .32)}"/>' if p.get('Typ') == 'doppelsteckdose' else f'<path d="M{n2(-bw / 2)} {n2(bh / 2)}L{n2(bw / 2)} {n2(-bh / 2)}"/>') + '</g>')
        t = [typname(p.get('Typ')) + (f' · {e["stromkreis"]}' if e['stromkreis'] else ''), f'{mass(u)} / {mass(h)}'] ; ob = h + 0.3 < H
        for i, s_ in enumerate(t): b.t.append(f'<text class="et" fill="{c}" x="{n2(x)}" y="{n2(y - bh / 2 - 2.9 + i * 2 if ob else y + bh / 2 + 2.2 + i * 2)}" text-anchor="middle">{esc(s_)}</text>')
    b.kette(kx, 7); b.kette(ky, -8, False)
    if ex: b.kette([0, *ex, w['laenge']], 15)
    return f"Wand_{w['code']}.svg", b.fertig(f"Wandansicht {w['code']} · {r['name']}", f'M 1:{n2(M)} · Maße der Einbauten: von links / Höhe über Fußboden (Mitte) · ' + _fuss(version), 'wand')


# ---------------------------------------------------------------- Listen
def raumbuch(m):
    a = m.sicht(); aus = []
    for r in a['raeume']:
        k, v, f = next(x for x in _netze(m) if x[0]['guid'] == r['guid']); t = v[f]; vol = abs(float(np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum()) / 6); p = Polygon(r['umriss']); x0, y0, x1, y1 = p.bounds; tu, fe, ff = [], [], 0.0
        for o in a['oeffnungen']:
            if 'loch' not in o or o['geschoss'] != r['geschoss'] or o['art'] == 'durchgang': continue
            (ax, ay, az), (bx, by, bz) = o['loch']
            if box(ax - .05, ay - .05, bx + .05, by + .05).intersection(p).area > 0.004: (tu if o['art'] == 'tuer' else fe).append(o['name'])
            if o['name'] in fe and o['art'] == 'fenster': ff += max(bx - ax, by - ay) * (bz - az if o['inwand'] else min(bx - ax, by - ay))
        E = [e for e in a['einbauten'] if e['eigenschaften'].get('Raum') == r['code']]; z = {}
        for e in E: z[e['eigenschaften'].get('Typ')] = z.get(e['eigenschaften'].get('Typ'), 0) + 1
        aus.append({'Raum': r['code'], 'Name': r['name'], 'Geschoss': r['geschoss'], 'Fläche m²': r['flaeche'], 'Umfang m': round(p.length, 2), 'Breite m': round(x1 - x0, 3), 'Tiefe m': round(y1 - y0, 3), 'Lichte Höhe max m': round(float(v[:, 2].max()) - r['z0'], 3), 'Volumen m³': round(vol, 2),
                    'Türen': ', '.join(tu), 'Fenster': ', '.join(fe), 'Fensterfläche m²': round(ff, 2), 'Einbauten': ', '.join(f'{n}× {typname(t)}' for t, n in sorted(z.items()))})
    return aus

NAMEN = {'stromzaehler': 'Stromzähler', 'wasserzaehler': 'Wasserzähler', 'heizkoerper': 'Heizkörper', 'kabel': 'Stromkabel', 'rohr': 'Wasserrohr'}
def typname(t):
    from ifc_kern import TYPINFO
    return TYPINFO[t][0] if t in TYPINFO else NAMEN.get(t, str(t or '').capitalize())

def einbautenliste(m):
    a = m.sicht(); G = {r['code']: r['geschoss'] for r in a['raeume']}; aus = []
    for e in a['einbauten']:
        p = e['eigenschaften']
        aus.append({'Name': e['name'], 'Typ': typname(p.get('Typ')), 'Geschoss': G.get(p.get('Raum'), ''), 'Raum': p.get('Raum', ''), 'Ort': p.get('Ort', ''), 'von links m': p.get('Abstand_links', ''), 'Höhe m': p.get('Hoehe', ''), 'Länge m': p.get('Laenge', ''), 'Gewerk': e['gewerk'] or '', 'Stromkreis': e['stromkreis'] or '', 'Montage': p.get('Montage', ''), 'Herkunft': p.get('Herkunft', ''), 'Erfasst am': p.get('Erfasst_am', ''), 'Notiz': p.get('Notiz', ''), 'GUID': e['guid']})
    return sorted(aus, key=lambda x: (x['Geschoss'], x['Raum'], x['Ort'], x['Name']))

def kreisliste(m):
    a = m.sicht(); S = {g['guid']: (v['name'], g) for v in a['verteiler'] for g in v['geraete']}; E = {e['guid']: e for e in a['einbauten']}; aus = []
    for k in a['stromkreise']:
        v, g = S.get(k['schutz'], ('', None)); b = [E[x] for x in k['bauteile'] if x in E]; p = k['eigenschaften']
        aus.append({'Stromkreis': k['name'], 'Verteiler': v, 'Schutzgerät': g['name'] if g else '', 'Platz': f"{g['eigenschaften'].get('Reihe')}.{g['eigenschaften'].get('Platz')}" if g else '', 'Leitung': p.get('Leitung', ''), 'Räume': ', '.join(sorted({e['eigenschaften'].get('Raum', '') for e in b} - {''})), 'Anzahl': len([e for e in b if not e['punkte']]), 'Einbauten': ', '.join(e['name'] for e in b if not e['punkte']), 'Notiz': p.get('Notiz', '')})
    offen = [e for e in a['einbauten'] if e['gewerk'] == 'EL' and not e['stromkreis'] and not e['punkte'] and e['eigenschaften'].get('Typ') not in ('verteiler', 'stromzaehler')]
    if offen: aus.append({'Stromkreis': '(ohne Stromkreis)', 'Verteiler': '', 'Schutzgerät': '', 'Platz': '', 'Leitung': '', 'Räume': ', '.join(sorted({e['eigenschaften'].get('Raum', '') for e in offen})), 'Anzahl': len(offen), 'Einbauten': ', '.join(e['name'] for e in offen), 'Notiz': ''})
    return aus

def als_csv(l):
    h = io.StringIO(); w = csv.writer(h, delimiter=';', lineterminator='\r\n')
    def z(x):
        if isinstance(x, (int, float)) and not isinstance(x, bool): return str(x).replace('.', ',')
        x = str(x); return "'" + x if x[:1] in '=+-@\t' and x else x       # keine Formeln beim Oeffnen in Excel
    if l: w.writerow(l[0].keys()); w.writerows([z(x) for x in r.values()] for r in l)
    return '\ufeff' + h.getvalue()

def leitungsliste(m):
    """Kabel und Rohre mit Anfang, Ende und Laenge"""
    a = m.sicht(); N = {e['guid']: e['name'] for e in a['einbauten']}; aus = []
    for o in a['objekte']:
        N[o['guid']] = o['name']; N.update({q['guid']: f"{o['name']}, {q['name']}" for q in o['anschluesse']})
    for e in a['einbauten']:
        if not e['punkte']: continue
        p = e['eigenschaften']; h = [q[2] for q in e['punkte']]
        aus.append({'Name': e['name'], 'Art': typname(p.get('Typ')), 'Von': N.get(p.get('Von'), ''), 'Nach': N.get(p.get('Nach'), ''), 'Länge m': p.get('Laenge', ''), 'Querschnitt': p.get('Querschnitt', p.get('Leitungstyp', '')) or '', 'Stromkreis': e['stromkreis'] or '', 'Gewerk': e['gewerk'] or '', 'tiefster Punkt m': round(min(h), 3), 'höchster Punkt m': round(max(h), 3), 'Herkunft': p.get('Herkunft', ''), 'Notiz': p.get('Notiz', ''), 'GUID': e['guid']})
    return sorted(aus, key=lambda x: (x['Gewerk'], x['Stromkreis'], x['Name']))
def objektliste(m):
    a = m.sicht(); T = {t['guid']: t['definition'] for t in a['objekttypen']}; aus = []
    for o in a['objekte']:
        d = T.get(o['typ']) or {}; r = next((r['code'] for r in a['raeume'] if r['geschoss'] == o['geschoss'] and Polygon(r['umriss']).contains(Point(o['x'], o['y']))), '')
        aus.append({'Name': o['name'], 'Art': o['kategorie'].capitalize(), 'Geschoss': o['geschoss'] or '', 'Raum': r, 'Breite m': o['breite'], 'Tiefe m': o['tiefe'], 'Höhe m': o['hoehe'], 'Unterkante m': o['ueber'], 'Hersteller': d.get('hersteller', ''), 'Modell': d.get('modell', ''), 'Anschlüsse': ', '.join(q['name'] for q in o['anschluesse']), 'GUID': o['guid']})
    return sorted(aus, key=lambda x: (x['Geschoss'], x['Raum'], x['Name']))
def punkteliste(m):
    a = m.sicht(); return [{'Was': p['titel'], 'Art': p['art'].capitalize(), 'Status': p['status'], 'Geschoss': p['geschoss'] or '', 'Beschreibung': p['text'], 'Ergebnis': p['antwort']} for p in a['punkte']] + [{'Was': f"Annahme bestätigen: {x['name']}", 'Art': 'Annahme', 'Status': 'offen', 'Geschoss': x['geschoss'] or '', 'Beschreibung': x['text'], 'Ergebnis': ''} for x in a['annahmen']]
LISTEN = {'raumbuch': raumbuch, 'einbauten': einbautenliste, 'stromkreise': kreisliste, 'leitungen': leitungsliste, 'objekte': objektliste, 'punkte': punkteliste}
def ausgeben(m, was, q, version):
    if was in ('grundriss', 'schnitt', 'wand'):
        n, d = dict(grundriss=grundriss, schnitt=schnitt, wand=wandansicht)[was](m, q, version); return n, 'image/svg+xml; charset=utf-8', d
    n, _, e = was.partition('.')
    if n in LISTEN and e == 'csv': return n.capitalize() + '.csv', 'text/csv; charset=utf-8', als_csv(LISTEN[n](m))
    if n in LISTEN and e == 'json': return n + '.json', 'application/json; charset=utf-8', json.dumps(LISTEN[n](m), ensure_ascii=False)
    raise Fehler('Plan unbekannt', 404, moeglich=['grundriss', 'schnitt', 'wand', *[f'{x}.csv' for x in LISTEN]])
