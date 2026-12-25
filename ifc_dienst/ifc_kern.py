# -*- coding: utf-8 -*-
"""IFC-Kern der Stromnetze-App: lesen, Ansicht, Befehle, Vergleich, Versionen.

Das IFC ist die einzige Datenquelle. Jede Aenderung erzeugt eine neue, vollstaendige Datei; alte Versionen bleiben liegen.
Koordinaten des Hausmodells: x nach Westen, y nach Sueden, z ab OKFF EG, Meter.
"""
import datetime, gzip, hashlib, io, json, math, os, re, tempfile, threading, uuid, zipfile
import ifcopenshell, ifcopenshell.api, ifcopenshell.geom, ifcopenshell.guid, ifcopenshell.validate
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely.geometry import Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

api = ifcopenshell.api.run
SEITE_NAME = {'N': 'Nord', 'NO': 'Nordost', 'O': 'Ost', 'SO': 'Südost', 'S': 'Süd', 'SW': 'Südwest', 'W': 'West', 'NW': 'Nordwest'}
KREIS8 = ('N', 'NO', 'O', 'SO', 'S', 'SW', 'W', 'NW')
def richtungen(nord):
    """Kuerzel -> Einheitsvektor; nord ist die auf die Achsen gerundete Nordrichtung des Modells"""
    a = math.atan2(nord[1], nord[0]); return {k: (round(math.cos(a - i * math.pi / 4), 4) + 0.0, round(math.sin(a - i * math.pi / 4), 4) + 0.0) for i, k in enumerate(KREIS8)}
def himmel(n, nord):
    """Himmelsrichtung einer Normalen, auf 45 Grad gerundet"""
    return KREIS8[round((math.atan2(nord[1], nord[0]) - math.atan2(n[1], n[0])) / (math.pi / 4)) % 8]
MIN_WAND = 0.15

# Typ -> (IFC-Klasse, PredefinedType, Breite, Hoehe, Tiefe in m, Gewerk)
TYPEN = {
    'steckdose': ('IfcOutlet', 'POWEROUTLET', 0.08, 0.08, 0.045, 'EL'),
    'doppelsteckdose': ('IfcOutlet', 'POWEROUTLET', 0.152, 0.08, 0.045, 'EL'),
    'herdanschluss': ('IfcOutlet', 'POWEROUTLET', 0.08, 0.08, 0.045, 'EL'),
    'datendose': ('IfcOutlet', 'DATAOUTLET', 0.08, 0.08, 0.045, 'DA'),
    'schalter': ('IfcSwitchingDevice', 'TOGGLESWITCH', 0.08, 0.08, 0.045, 'EL'),
    'leuchte': ('IfcLightFixture', 'POINTSOURCE', 0.25, 0.25, 0.10, 'EL'),
    'abzweigdose': ('IfcJunctionBox', 'POWER', 0.10, 0.10, 0.05, 'EL'),
    'verteiler': ('IfcElectricDistributionBoard', 'DISTRIBUTIONBOARD', 0.40, 0.60, 0.12, 'EL'),
    'stromzaehler': ('IfcFlowMeter', 'ENERGYMETER', 0.30, 0.45, 0.20, 'EL'),
    'wasserzaehler': ('IfcFlowMeter', 'WATERMETER', 0.20, 0.12, 0.12, 'KW'),
    'absperrhahn': ('IfcValve', 'ISOLATING', 0.08, 0.10, 0.08, 'KW'),
    'heizkoerper': ('IfcSpaceHeater', 'RADIATOR', 1.00, 0.60, 0.10, 'HZ'),
    'speicher': ('IfcTank', 'STORAGE', 0.60, 1.50, 0.60, 'HZ'),
    'waschbecken': ('IfcSanitaryTerminal', 'WASHHANDBASIN', 0.55, 0.20, 0.45, 'KW'),
    # STROM184: Auslaesse und Einlaesse
    'kabelauslass': ('IfcJunctionBox', 'POWER', 0.06, 0.06, 0.04, 'EL'), 'dreifachsteckdose': ('IfcOutlet', 'POWEROUTLET', 0.223, 0.08, 0.045, 'EL'),
    'wechselschalter': ('IfcSwitchingDevice', 'TOGGLESWITCH', 0.08, 0.08, 0.045, 'EL'), 'taster': ('IfcSwitchingDevice', 'MOMENTARYSWITCH', 0.08, 0.08, 0.045, 'EL'), 'dimmer': ('IfcSwitchingDevice', 'DIMMERSWITCH', 0.08, 0.08, 0.045, 'EL'), 'rollladenschalter': ('IfcSwitchingDevice', 'MOMENTARYSWITCH', 0.08, 0.08, 0.045, 'EL'),
    'wandleuchte': ('IfcLightFixture', 'DIRECTIONSOURCE', 0.20, 0.20, 0.12, 'EL'), 'antennendose': ('IfcOutlet', 'AUDIOVISUALOUTLET', 0.08, 0.08, 0.045, 'DA'), 'telefondose': ('IfcOutlet', 'COMMUNICATIONSOUTLET', 0.08, 0.08, 0.045, 'DA'),
    'sprechstelle': ('IfcCommunicationsAppliance', 'NOTDEFINED', 0.10, 0.20, 0.04, 'DA'), 'thermostat': ('IfcUnitaryControlElement', 'THERMOSTAT', 0.08, 0.08, 0.03, 'HZ'), 'rauchmelder': ('IfcSensor', 'SMOKESENSOR', 0.11, 0.11, 0.04, 'EL'), 'bewegungsmelder': ('IfcSensor', 'MOVEMENTSENSOR', 0.08, 0.08, 0.05, 'EL'), 'wallbox': ('IfcElectricAppliance', 'NOTDEFINED', 0.30, 0.45, 0.15, 'EL'),
    'kaltwasser': ('IfcPipeFitting', 'EXIT', 0.05, 0.05, 0.06, 'KW'), 'warmwasser': ('IfcPipeFitting', 'EXIT', 0.05, 0.05, 0.06, 'WW'), 'abfluss': ('IfcPipeFitting', 'ENTRY', 0.06, 0.06, 0.05, 'AW'), 'heizungsanschluss': ('IfcPipeFitting', 'EXIT', 0.10, 0.05, 0.05, 'HZ'),
    # STROM185: Netzplan
    'hausanschluss_strom': ('IfcJunctionBox', 'POWER', 0.30, 0.45, 0.16, 'EL'), 'potentialausgleich': ('IfcJunctionBox', 'POWER', 0.18, 0.06, 0.05, 'EL'), 'motor': ('IfcElectricMotor', 'NOTDEFINED', 0.12, 0.12, 0.12, 'EL'),
    'hausanschluss_wasser': ('IfcPipeFitting', 'ENTRY', 0.12, 0.12, 0.12, 'KW'), 'wasserfilter': ('IfcFilter', 'WATERFILTER', 0.12, 0.32, 0.14, 'KW'), 'druckminderer': ('IfcValve', 'PRESSUREREDUCING', 0.10, 0.14, 0.10, 'KW'), 'rueckschlagventil': ('IfcValve', 'CHECK', 0.08, 0.06, 0.06, 'KW'), 'tstueck': ('IfcPipeFitting', 'JUNCTION', 0.05, 0.05, 0.05, 'KW'), 'wasserverteiler': ('IfcPipeFitting', 'JUNCTION', 0.40, 0.12, 0.10, 'KW'), 'aussenhahn': ('IfcValve', 'DRAWOFFCOCK', 0.06, 0.10, 0.12, 'KW'), 'kanalanschluss': ('IfcPipeFitting', 'EXIT', 0.16, 0.16, 0.10, 'AW'), 'bodenablauf': ('IfcWasteTerminal', 'FLOORTRAP', 0.15, 0.15, 0.03, 'AW'), 'zirkulationspumpe': ('IfcPump', 'CIRCULATOR', 0.12, 0.12, 0.14, 'WW'),
    'hausanschluss_gas': ('IfcPipeFitting', 'ENTRY', 0.12, 0.12, 0.12, 'GA'), 'gaszaehler': ('IfcFlowMeter', 'GASMETER', 0.30, 0.32, 0.18, 'GA'), 'gashahn': ('IfcValve', 'GASCOCK', 0.08, 0.10, 0.08, 'GA'), 'gasregler': ('IfcValve', 'PRESSUREREDUCING', 0.14, 0.12, 0.12, 'GA'), 'gasverteiler': ('IfcPipeFitting', 'JUNCTION', 0.05, 0.05, 0.05, 'GA'), 'gasanschluss': ('IfcPipeFitting', 'EXIT', 0.05, 0.05, 0.06, 'GA'),
    'heizkreisverteiler': ('IfcPipeFitting', 'JUNCTION', 0.60, 0.40, 0.12, 'HZ'), 'umwaelzpumpe': ('IfcPump', 'CIRCULATOR', 0.14, 0.16, 0.16, 'HZ'), 'ausdehnungsgefaess': ('IfcTank', 'EXPANSION', 0.35, 0.45, 0.30, 'HZ'), 'mischventil': ('IfcValve', 'MIXING', 0.10, 0.12, 0.10, 'HZ'),
    'hausanschluss_daten': ('IfcJunctionBox', 'DATA', 0.12, 0.18, 0.05, 'DA'), 'router': ('IfcCommunicationsAppliance', 'ROUTER', 0.25, 0.18, 0.05, 'DA'), 'netzwerkswitch': ('IfcCommunicationsAppliance', 'NETWORKHUB', 0.30, 0.05, 0.12, 'DA'), 'patchfeld': ('IfcJunctionBox', 'DATA', 0.30, 0.05, 0.10, 'DA'), 'accesspoint': ('IfcCommunicationsAppliance', 'NETWORKAPPLIANCE', 0.18, 0.18, 0.04, 'DA'), 'kamera': ('IfcAudioVisualAppliance', 'CAMERA', 0.08, 0.08, 0.12, 'DA'),
    'zuluft': ('IfcAirTerminal', 'DIFFUSER', 0.13, 0.13, 0.03, 'LU'), 'abluft': ('IfcAirTerminal', 'GRILLE', 0.13, 0.13, 0.03, 'LU'), 'durchfuehrung': ('IfcBuildingElementProxy', 'PROVISIONFORVOID', 0.12, 0.12, 0.05, 'EL'),
}
# Typ -> (Name, Gruppe, uebliche Hoehe ueber dem Fussboden)
TYPINFO = {'steckdose': ('Steckdose', 'Strom', .3), 'doppelsteckdose': ('Doppelsteckdose', 'Strom', .3), 'dreifachsteckdose': ('Dreifachsteckdose', 'Strom', .3), 'herdanschluss': ('Herdanschluss', 'Strom', .3), 'kabelauslass': ('Kabelauslass', 'Strom', .3), 'abzweigdose': ('Abzweigdose', 'Strom', 2.1), 'wallbox': ('Wallbox', 'Strom', 1.2),
           'schalter': ('Schalter', 'Schalter', 1.05), 'wechselschalter': ('Wechselschalter', 'Schalter', 1.05), 'taster': ('Taster', 'Schalter', 1.05), 'dimmer': ('Dimmer', 'Schalter', 1.05), 'rollladenschalter': ('Rollladenschalter', 'Schalter', 1.05), 'bewegungsmelder': ('Bewegungsmelder', 'Schalter', 1.1), 'rauchmelder': ('Rauchmelder', 'Schalter', 2.3), 'thermostat': ('Thermostat', 'Schalter', 1.3),
           'leuchte': ('Leuchte', 'Licht', 2.0), 'wandleuchte': ('Wandleuchte', 'Licht', 1.8), 'datendose': ('Datendose', 'Daten', .3), 'antennendose': ('Antennendose', 'Daten', .3), 'telefondose': ('Telefondose', 'Daten', .3), 'sprechstelle': ('Türsprechstelle', 'Daten', 1.4),
           'kaltwasser': ('Kaltwasseranschluss', 'Wasser', .55), 'warmwasser': ('Warmwasseranschluss', 'Wasser', .55), 'abfluss': ('Abfluss', 'Wasser', .5), 'absperrhahn': ('Absperrhahn', 'Wasser', 1.), 'wasserzaehler': ('Wasserzähler', 'Wasser', 1.), 'waschbecken': ('Waschbecken', 'Wasser', .85),
           'heizkoerper': ('Heizkörper', 'Heizung und Luft', .45), 'heizungsanschluss': ('Heizungsanschluss', 'Heizung und Luft', .15), 'speicher': ('Speicher', 'Heizung und Luft', .75), 'zuluft': ('Zuluft', 'Heizung und Luft', 2.2), 'abluft': ('Abluft', 'Heizung und Luft', 2.2),
           'hausanschluss_strom': ('Hausanschluss Strom', 'Verteilung', 1.2), 'potentialausgleich': ('Potentialausgleich', 'Verteilung', .5), 'motor': ('Rollladenmotor', 'Strom', 2.3),
           'hausanschluss_wasser': ('Hausanschluss Wasser', 'Wasser', .6), 'wasserfilter': ('Wasserfilter', 'Wasser', 1.), 'druckminderer': ('Druckminderer', 'Wasser', 1.), 'rueckschlagventil': ('Rückschlagventil', 'Wasser', 1.), 'tstueck': ('T-Stück', 'Wasser', .3), 'wasserverteiler': ('Wasserverteiler', 'Wasser', 1.), 'aussenhahn': ('Außenwasserhahn', 'Wasser', .6), 'kanalanschluss': ('Kanalanschluss', 'Wasser', .2), 'bodenablauf': ('Bodenablauf', 'Wasser', .02), 'zirkulationspumpe': ('Zirkulationspumpe', 'Wasser', 1.),
           'hausanschluss_gas': ('Hausanschluss Gas', 'Gas', .8), 'gaszaehler': ('Gaszähler', 'Gas', 1.4), 'gashahn': ('Gashahn', 'Gas', 1.2), 'gasregler': ('Gasregler', 'Gas', 1.4), 'gasverteiler': ('Gas-T-Stück', 'Gas', 1.), 'gasanschluss': ('Gasanschluss', 'Gas', .8),
           'heizkreisverteiler': ('Heizkreisverteiler', 'Heizung und Luft', .6), 'umwaelzpumpe': ('Umwälzpumpe', 'Heizung und Luft', 1.), 'ausdehnungsgefaess': ('Ausdehnungsgefäß', 'Heizung und Luft', 1.), 'mischventil': ('Mischventil', 'Heizung und Luft', 1.),
           'hausanschluss_daten': ('Hausanschluss Daten', 'Daten', 1.2), 'router': ('Router', 'Daten', 1.4), 'netzwerkswitch': ('Netzwerk-Switch', 'Daten', 1.4), 'patchfeld': ('Patchfeld', 'Daten', 1.4), 'accesspoint': ('WLAN-Accesspoint', 'Daten', 2.3), 'kamera': ('Kamera', 'Daten', 2.4),
           'verteiler': ('Verteiler', 'Verteilung', 1.5), 'stromzaehler': ('Stromzähler', 'Verteilung', 1.5), 'durchfuehrung': ('Durchführung', 'Verteilung', 1.)}
LEITUNG = {  # Art -> (Klasse, PredefinedType, Durchmesser, Gewerk)
    'kabel': ('IfcCableSegment', 'CABLESEGMENT', 0.010, 'EL'), 'datenkabel': ('IfcCableSegment', 'CABLESEGMENT', 0.007, 'DA'),
    'rohr': ('IfcPipeSegment', 'RIGIDSEGMENT', 0.022, 'KW'), 'warmwasserrohr': ('IfcPipeSegment', 'RIGIDSEGMENT', 0.022, 'WW'), 'heizungsrohr': ('IfcPipeSegment', 'RIGIDSEGMENT', 0.022, 'HZ'), 'gasrohr': ('IfcPipeSegment', 'RIGIDSEGMENT', 0.022, 'GA'), 'abwasserrohr': ('IfcPipeSegment', 'RIGIDSEGMENT', 0.110, 'AW'), 'leerrohr': ('IfcCableCarrierSegment', 'CONDUITSEGMENT', 0.025, 'EL'), 'luftkanal': ('IfcDuctSegment', 'RIGIDSEGMENT', 0.125, 'LU')}
SCHUTZ = {'ls': 'CIRCUITBREAKER', 'fi': 'RESIDUALCURRENTSWITCH', 'fi/ls': 'RESIDUALCURRENTCIRCUITBREAKER', 'sicherung': 'FUSEDISCONNECTOR', 'überspannung': 'VARISTOR', 'hauptschalter': 'NOTDEFINED'}
ART = {v: k.upper() if len(k) < 6 else k.capitalize() for k, v in SCHUTZ.items()}
HERKUNFT = ('gemessen', 'foto', 'plan', 'vermutet')


class Fehler(Exception):
    """Fachlicher Fehler; code = HTTP-Status, daten = Zusatzangaben fuer die Oberflaeche"""
    def __init__(s, text, code=400, **daten):
        super().__init__(text); s.code, s.daten = code, daten


def _einst():
    s = ifcopenshell.geom.settings(); s.set(s.USE_WORLD_COORDS, True); return s

def _netz(e, s):
    k = ifcopenshell.geom.create_shape(s, e); g = k.geometry      # k festhalten, g zeigt in seinen Speicher
    return np.array(g.verts).reshape(-1, 3), np.array(g.faces).reshape(-1, 3)

def _k(v): return f'{v:.2f}'.replace('.', ',')
def _r(v, n=3): return round(float(v), n) + 0.0

def _form(e, s):
    """Netz und Farbe eines Bauteils"""
    k = ifcopenshell.geom.create_shape(s, e); return _aus_form(k)
class Farbe(list):
    """Farbe des Bauteils; teile = [[r, g, b, t, Dreiecke] ...], wenn seine Koerper verschieden gefaerbt sind"""
    teile = None
def _aus_form(k):
    g = k.geometry; f = Farbe([0.75, 0.75, 0.75, 0.0]); alle = []
    for m in g.materials:
        try: t = float(m.transparency)
        except (TypeError, ValueError): t = 0.0
        alle.append([_r(m.diffuse.r()), _r(m.diffuse.g()), _r(m.diffuse.b()), _r(0.0 if math.isnan(t) else t, 2)])
    if alle:
        f = Farbe(alle[0]); ids = list(g.material_ids)
        if len(alle) > 1 and len({tuple(alle[i]) for i in set(ids) if 0 <= i < len(alle)}) > 1:
            f.teile = []; vor = None
            for i in ids:
                c = alle[i] if 0 <= i < len(alle) else alle[0]
                if c is vor: f.teile[-1][4] += 1
                else: f.teile.append([*c, 1]); vor = c
    return np.array(g.verts).reshape(-1, 3), np.array(g.faces).reshape(-1, 3), f


# ---------------------------------------------------------------- Raeume und Wandkuerzel
def raumgrundriss(space, s=None, netz=None):
    v, fc = netz or _netz(space, s or _einst()); z0 = v[:, 2].min(); teile = []; roh = []
    for a, b, c in fc:
        t = v[[a, b, c]]
        if (abs(t[:, 2] - z0) < 1e-4).all():
            p = Polygon(t[:, :2])
            if p.area > 1e-9: roh.append(p); teile.append(p.buffer(0.0025, join_style=2))      # Fugen bis 5 mm schliessen
    g = unary_union(teile).buffer(-0.0025, join_style=2).simplify(0.002)
    if g.is_empty and teile: g = unary_union([p.buffer(0.0025, join_style=3) for p in roh]).buffer(-0.0025, join_style=3).simplify(0.002)      # spitze Dreiecke schraeger Waende
    if g.geom_type != 'Polygon': g = max(g.geoms, key=lambda p: p.area)
    return orient(g, 1.0), float(z0)

def raumwaende(space, s=None, netz=None, nord=(0, 1), code=None):
    """Waende eines Raums mit Kuerzel. Blick auf die Wand: 'links' ist der Anfangspunkt, 'rechts' das Ende."""
    poly, z0 = raumgrundriss(space, s, netz); w = []; code = code or space.Name
    pts = list(poly.exterior.coords)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):       # gegen den Uhrzeigersinn: Raum links, Wand rechts der Laufrichtung
        L = math.hypot(x1 - x0, y1 - y0)
        if L < MIN_WAND: continue
        dx, dy = (x1 - x0) / L, (y1 - y0) / L; n = (dy, -dx)
        if abs(n[0] * n[1]) <= 0.02: n = (float(round(n[0])), float(round(n[1])))
        seite = himmel(n, nord)
        # links beim Blick auf die Wand = Normale um +90 Grad gedreht
        w.append(dict(seite=seite, links=(_r(x1), _r(y1)), rechts=(_r(x0), _r(y0)), laenge=_r(L), normale=(_r(n[0], 5), _r(n[1], 5))))
    aus = []
    for seite in KREIS8:
        k = [q for q in w if q['seite'] == seite]
        if not k: continue
        lx, ly = -k[0]['normale'][1], k[0]['normale'][0]
        k.sort(key=lambda q: (-(q['links'][0] * lx + q['links'][1] * ly), q['links']))
        for i, q in enumerate(k): q['code'] = f"{code}-{seite}{i + 1 if len(k) > 1 else ''}"; aus.append(q)
    return aus, poly, z0


from ifc_bau import Bau, stock_von
from ifc_zeichnen import GEWERKE, Zeichnen, kurz
from ifc_objekte import KAT, Objekte, kategorie
from ifc_bauteil import Bauteil
from ifc_modelle import Modelle
from ifc_netz import Netz
from ifc_stand import Stand

class Modell(Zeichnen, Objekte, Bauteil, Modelle, Netz, Stand, Bau):
    def __init__(s, pfad=None, daten=None, ifc=None):
        try:
            s.f = ifc or (ifcopenshell.open(pfad) if pfad else ifcopenshell.file.from_string(daten.decode('utf-8', 'replace') if isinstance(daten, bytes) else daten))
        except Exception as e:
            raise Fehler(f'Datei ist kein lesbares IFC: {str(e)[:120]}', 422)
        try: gut = s.f.schema in ('IFC4', 'IFC4X3') and bool(s.f.by_type('IfcProject'))
        except Exception: gut = False
        if not gut: raise Fehler('Erwartet wird eine IFC4-Datei mit Projekt', 422)
        s.geo = _einst(); s._raeume = None; s._formen = {}
        s.P = 'Haus415' if any((p.Name or '').startswith('Haus415') for p in s.f.by_type('IfcPropertySet')) else 'Strom'; s.PSET = s.P + '_Einbau'
        nr = next((c.TrueNorth.DirectionRatios for c in s.f.by_type('IfcGeometricRepresentationContext', include_subtypes=False) if c.TrueNorth), (0., 1.))
        s.nord = (0, 1 if nr[1] >= 0 else -1) if abs(nr[1]) >= abs(nr[0]) else (1 if nr[0] > 0 else -1, 0)

    # ---- lesen
    def form(s, e):
        """Netz und Farbe, je Bauteil nur einmal gerechnet"""
        if e.GlobalId not in s._formen: s._formen[e.GlobalId] = _form(e, s.geo)
        return s._formen[e.GlobalId]
    def vorrechnen(s):
        """Fehlende Netze auf allen Prozessorkernen rechnen; lohnt beim ersten Oeffnen grosser Modelle"""
        l = [e for k in ('IfcElement', 'IfcSpace') for e in s.f.by_type(k) if e.Representation and e.GlobalId not in s._formen and not e.is_a('IfcOpeningElement')]
        if len(l) < 40 or (os.cpu_count() or 1) < 2: return
        try:
            it = ifcopenshell.geom.iterator(s.geo, s.f, min(os.cpu_count(), 4), include=l)
            if it.initialize():
                while True:
                    k = it.get(); s._formen[k.guid] = _aus_form(k)
                    if not it.next(): break
        except Exception as e: print('Vorrechnen übersprungen:', e, flush=True)
    def _treppenmass(s, e):
        try: return json.loads((U.get_pset(e, 'Strom_Treppe') or {}).get('Mass') or 'null')
        except ValueError: return None
    def heil(s, e):
        """Hat das Bauteil einen darstellbaren Koerper?"""
        if not getattr(e, 'Representation', None): return False
        try: return len(s.form(e)[1]) > 0
        except RuntimeError: return False
    def netz(s, e): return s.form(e)[:2]
    def code_von(s, sp):
        n = sp.Name or ''
        return n if re.fullmatch('[A-ZÄÖÜ][A-ZÄÖÜ0-9]', n) else U.get_pset(sp, s.P, 'Kuerzel') or n
    @property
    def richt(s): return richtungen(s.nord)

    @property
    def raeume(s):
        if s._raeume is None:
            s._raeume = {}
            for sp in s.f.by_type('IfcSpace'):
                st = U.get_aggregate(sp) or stock_von(sp)
                if not sp.Representation or not st or not st.is_a('IfcBuildingStorey'): continue
                c = s.code_von(sp)
                try: w, poly, z0 = raumwaende(sp, netz=s.netz(sp), nord=s.nord, code=c)
                except (ValueError, RuntimeError, TypeError): continue            # Raum ohne brauchbaren Koerper
                if c in s._raeume: continue
                s._raeume[c] = dict(ifc=sp, code=c, name=sp.LongName or sp.Name or c, waende=w, poly=poly, z0=z0, geschoss=st.Name)
        return s._raeume

    def im_raum(s, code, p):
        """Liegt der Punkt im Raumkoerper? Beruecksichtigt Dachschraegen."""
        v, fc = s.netz(s.raeume[code]['ifc'])      # Lot: tiefste und hoechste getroffene Flaeche
        hits = []
        for a, b, c in fc:
            A, B, C = v[a], v[b], v[c]; d = (B[0] - A[0]) * (C[1] - A[1]) - (C[0] - A[0]) * (B[1] - A[1])
            if abs(d) < 1e-12: continue
            u = ((p[0] - A[0]) * (C[1] - A[1]) - (C[0] - A[0]) * (p[1] - A[1])) / d; t = ((B[0] - A[0]) * (p[1] - A[1]) - (p[0] - A[0]) * (B[1] - A[1])) / d
            if u >= -1e-9 and t >= -1e-9 and u + t <= 1 + 1e-9: hits.append(A[2] + u * (B[2] - A[2]) + t * (C[2] - A[2]))
        return bool(hits) and min(hits) - 1e-3 <= p[2] <= max(hits) + 1e-3

    def wand(s, ort):
        m = re.fullmatch(r'([A-ZÄÖÜ][A-ZÄÖÜ0-9])-([NOSW]{1,2})(\d*)', ort.strip().upper())
        if not m: raise Fehler(f'Ort „{ort}“ nicht verstanden, erwartet z. B. HK-N oder WO-S1')
        r = s.raeume.get(m[1])
        if not r: raise Fehler(f'Raum {m[1]} gibt es nicht', raeume=sorted(s.raeume))
        k = [w for w in r['waende'] if w['code'] == ort.strip().upper()]
        if k: return r, k[0]
        moegl = [w['code'] for w in r['waende'] if w['seite'] == m[2]]
        raise Fehler(f'{ort} ist nicht eindeutig oder nicht vorhanden' + (f', möglich: {", ".join(moegl)}' if moegl else ''), moeglich=moegl)

    def punkt(s, ort, links, hoehe, fest=False):
        r, w = s.wand(ort)
        if not 0 <= links <= w['laenge'] + 0.005: raise Fehler(f'{ort} ist nur {_k(w["laenge"])} m lang, angegeben sind {_k(links)} m', laenge=w['laenge'])
        n = np.array(w['normale'], float); re_ = np.array([n[1], -n[0]])      # nach rechts beim Blick auf die Wand
        q = np.array(w['links']) + re_ * links; p = np.array([q[0], q[1], r['z0'] + hoehe])
        innen = p.copy(); innen[:2] -= n * 0.02; innen[:2] += re_ * (0.004 if links < 0.004 else -0.004 if links > w['laenge'] - 0.004 else 0)
        if not s.im_raum(r['code'], innen): raise Fehler(f'Höhe {_k(hoehe)} m liegt bei {ort} außerhalb des Raums (Decke oder Dachschräge)')
        if fest and not any(s.wand_da(r, p + np.array([n[0], n[1], 0]) * t) for t in (0.02, 0.045)): raise Fehler(f'{ort} hat bei {_k(links)} m / {_k(hoehe)} m keine Wand, dort ist eine Öffnung')
        m = np.eye(4); m[:3, 0] = [re_[0], re_[1], 0]; m[:3, 1] = [n[0], n[1], 0]; m[:3, 2] = [0, 0, 1]; m[:3, 3] = p
        return r, w, m

    def wand_da(s, r, p):
        """Ist am Punkt p (knapp hinter der Raumoberflaeche) wirklich Wand, oder Tuer, Fenster, Durchgang?"""
        if not hasattr(s, '_wn'): s._wn = {}
        el = [e for k in ('IfcWall', 'IfcBeam', 'IfcChimney', 'IfcRoof', 'IfcCovering', 'IfcSlab') for e in s.f.by_type(k) if s.heil(e)]; hier = lambda e: getattr(stock_von(e), 'Name', None) == r['geschoss']
        for e in [x for x in el if hier(x)] + [x for x in el if not hier(x)]:
            if e.GlobalId not in s._wn: s._wn[e.GlobalId] = s.netz(e)
            v, fc = s._wn[e.GlobalId]
            if (v.min(0) > p).any() or (v.max(0) < p).any(): continue
            A, B, C = v[fc[:, 0]], v[fc[:, 1]], v[fc[:, 2]]; q = p[:2] + np.array([1.3e-5, 2.1e-5]); d = (B[:, 0] - A[:, 0]) * (C[:, 1] - A[:, 1]) - (C[:, 0] - A[:, 0]) * (B[:, 1] - A[:, 1]); k = abs(d) > 1e-12; A, B, C, d = A[k], B[k], C[k], d[k]
            u = ((q[0] - A[:, 0]) * (C[:, 1] - A[:, 1]) - (C[:, 0] - A[:, 0]) * (q[1] - A[:, 1])) / d; t = ((B[:, 0] - A[:, 0]) * (q[1] - A[:, 1]) - (q[0] - A[:, 0]) * (B[:, 1] - A[:, 1])) / d
            if ((u >= 0) & (t >= 0) & (u + t <= 1) & (A[:, 2] + u * (B[:, 2] - A[:, 2]) + t * (C[:, 2] - A[:, 2]) > p[2])).sum() % 2: return True
        return False

    def einbau(s, e):
        p = U.get_psets(e).get(s.PSET)
        if not p: return None
        p = {k: v for k, v in p.items() if k != 'id'}
        o = PL.get_local_placement(e.ObjectPlacement)[:3, 3]
        gr = [r.RelatingGroup for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup')]
        ws = re.sub('[^A-Z]', '', p.get('Ort', '').rsplit('-', 1)[-1]) if 'Abstand_links' in p else None
        pts = next(([[_r(x) for x in q.Coordinates] for q in i.Directrix.Points] for w in (e.Representation.Representations if e.Representation else ()) for i in w.Items if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline')), None)
        return dict(guid=e.GlobalId, klasse=e.is_a(), name=e.Name, lage=[_r(x) for x in o], eigenschaften=p, seite=ws, punkte=pts,
                    stromkreis=next((g.Name for g in gr if g.is_a('IfcDistributionCircuit')), None), gewerk=next((g.ObjectType for g in gr if g.is_a() == 'IfcDistributionSystem'), None))

    def ansicht(s, koerper=True):
        """Alles, was Blueprint, 3D- und Wandansicht brauchen"""
        a = dict(geschosse=[dict(guid=x.GlobalId, name=x.Name, kurz=kurz(x.Name), okff=_r(x.Elevation), **{k: (_r(q) if k != 'auto' else q) for k, q in s._gw(x).items()}) for x in sorted(s.f.by_type('IfcBuildingStorey'), key=lambda q: q.Elevation)],
                 raeume=[dict(guid=r['ifc'].GlobalId, code=c, name=r['name'], geschoss=r['geschoss'], z0=_r(r['z0']), flaeche=_r(r['poly'].area, 2), umriss=[[_r(x), _r(y)] for x, y in r['poly'].exterior.coords[:-1]], hoehe=_r(float(s.netz(r['ifc'])[0][:, 2].max()) - r['z0']), treppe=bool((U.get_pset(r['ifc'], s.P) or {}).get('Treppenraum')), fertig=s._aufgenommen(r), waende=[dict(w, profil=s.wandprofil(r, w), oeffnungen=s.wandoeffnungen(r, w)) for w in r['waende']]) for c, r in s.raeume.items()],
                 name=next((x.Name or x.LongName for x in s.f.by_type('IfcProject')), None), nord=list(s.nord), eigen=s.P == 'Strom', treppen=[], dach=[], bauteile=[],
                 oeffnungen=[], einbauten=[q for q in (s.einbau(e) for e in s.f.by_type('IfcElement')) if q],
                 gewerke=[dict(guid=g.GlobalId, kuerzel=g.ObjectType, name=g.Name) for g in s.f.by_type('IfcDistributionSystem') if g.is_a() == 'IfcDistributionSystem'],
                 stromkreise=[s.kreis(k) for k in s.f.by_type('IfcDistributionCircuit')], verteiler=s.verteiler(), koerper=[], objekte=s._objektliste(), objekttypen=[dict(guid=x.GlobalId, anzahl=len(U.get_types(x)), definition=s._typdef(x)) for x in s._objekttypen()], punkte=s._punkteliste(), fotos=s._fotoliste(), annahmen=s._annahmenliste(), modelle=s._modellliste(), zuteil=s._zuteil(), netz=s._netzsicht(), staende=s._standliste(), zeiten=s._zeiten())
        for e in s.f.by_type('IfcDoor') + s.f.by_type('IfcWindow'):
            if not s.heil(e): continue
            v, _ = s.netz(e); lo, hi = v.min(0), v.max(0); c = stock_von(e)
            q = dict(guid=e.GlobalId, art='tuer' if e.is_a('IfcDoor') else 'fenster', name=e.Name, geschoss=c.Name if c else None, min=[_r(x) for x in lo], max=[_r(x) for x in hi])
            for r in getattr(e, 'FillsVoids', ()):
                vo, _ = _netz(r.RelatingOpeningElement, s.geo); q['loch'] = [[_r(x) for x in vo.min(0)], [_r(x) for x in vo.max(0)]]
                q['inwand'] = bool(r.RelatingOpeningElement.VoidsElements) and r.RelatingOpeningElement.VoidsElements[0].RelatingBuildingElement.is_a('IfcWall')
            p = U.get_psets(e).get(s.P, {})
            if 'Anschlag_X' in p: q['anschlag'], q['offen'] = [p['Anschlag_X'], p['Anschlag_Y']], [p['Offen_X'], p['Offen_Y']]
            a['oeffnungen'].append(q)
        a['waende'] = []; je = {}
        for w in s.f.by_type('IfcWall'): je.setdefault(getattr(stock_von(w), 'GlobalId', None), []).append(w)
        for w in s.f.by_type('IfcWall'):
            c = stock_von(w)
            for h in w.HasOpenings:
                o = h.RelatedOpeningElement
                if not o.HasFillings:
                    v, _ = _netz(o, s.geo); L = [[_r(x) for x in v.min(0)], [_r(x) for x in v.max(0)]]; a['oeffnungen'].append(dict(guid=o.GlobalId, art='durchgang', name=o.Name if (o.Name or '').startswith('Durchgang') else 'Durchgang', geschoss=c.Name if c else None, min=L[0], max=L[1], loch=L, inwand=True))
            try: p, z0, zo = s._umriss(w)
            except (Fehler, RuntimeError, ValueError, TypeError): continue
            la = s._laengs(p); bl = s._breite(p); aus = s._aussen(w, p, c, je[c.GlobalId]) if c else set()
            fest = not s.auto(c) and bool(aus & s._quer(la)) or (w.Name or '').lower().startswith(('fassade', 'haustrennwand', 'kniestock'))
            a['waende'].append(dict(guid=w.GlobalId, name=w.Name, geschoss=c.Name if c else None, umriss=[[_r(x), _r(y)] for x, y in p.exterior.coords[:-1]], laengs='x' if la == 0 else 'y', dicke=_r(bl[0]), laenge=_r(bl[1]), hoehe=_r(zo - z0), fest=fest, aussen=sorted(aus), oeffnungen=[(next((x.RelatedBuildingElement for x in h.RelatedOpeningElement.HasFillings), h.RelatedOpeningElement)).GlobalId for h in w.HasOpenings]))
        for e in s.f.by_type('IfcStair'):
            if s.heil(e): c = stock_von(e); a['treppen'].append(dict(guid=e.GlobalId, name=e.Name, geschoss=c.Name if c else None, stufen=[dict(z=z, umriss=u) for z, u in s._stufen(e)], eigen=bool((U.get_pset(e, s.P) or {}).get('Stufen')), mass=s._treppenmass(e)))
        for e in s.f.by_type('IfcRoof'):
            p = U.get_pset(e, 'Strom_Dach')
            if p: c = stock_von(e); a['dach'].append(dict(guid=e.GlobalId, name=e.Name, geschoss=c.Name if c else None, **{k.lower(): v for k, v in p.items() if k != 'id'}))
        for e in s.f.by_type('IfcElement'):                                     # uebrige Bauteile fuer den Grundriss
            if e.is_a() in ('IfcChimney', 'IfcColumn', 'IfcRailing', 'IfcMember', 'IfcBeam', 'IfcRoof', 'IfcSlab', 'IfcCurtainWall', 'IfcFooting') and s.heil(e):
                c = stock_von(e); v, _ = s.netz(e); a['bauteile'].append(dict(guid=e.GlobalId, klasse=e.is_a(), name=e.Name, geschoss=c.Name if c else None, von=_r(v[:, 2].min()), bis=_r(v[:, 2].max()), grund=s._grund(e)))
        if koerper:
            for e in s.f.by_type('IfcElement'):
                if not e.is_a('IfcOpeningElement') and s.heil(e):
                    v, fc = s.netz(e); c = stock_von(e)
                    p = U.get_psets(e, psets_only=True); gr = [r.RelatingGroup for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup')]
                    wirt = next((r.RelatingOpeningElement.VoidsElements[0].RelatingBuildingElement.GlobalId for r in getattr(e, 'FillsVoids', ()) if r.RelatingOpeningElement.VoidsElements), None)
                    a['koerper'].append(dict(guid=e.GlobalId, klasse=e.is_a(), name=e.Name, geschoss=c.Name if c else None, herkunft=(p.get(s.P) or p.get(s.PSET) or {}).get('Herkunft'), annahme=(p.get(s.P) or {}).get('Annahme'),
                                             gruppen=[g.GlobalId for g in gr], farbe=s.form(e)[2], **({'farben': s.form(e)[2].teile} if getattr(s.form(e)[2], 'teile', None) else {}), **({'fein': True} if len(fc) > 1500 else {}), einbau=s.PSET in p, kat=kategorie(e, s.PSET in p and not e.is_a('IfcFlowSegment')), wirt=wirt, v=[_r(x) for x in v.ravel()], f=[int(i) for i in fc.ravel()]))
            for r in s.raeume.values():
                v, fc = s.netz(r['ifc'])
                a['koerper'].append(dict(guid=r['ifc'].GlobalId, klasse='IfcSpace', name=f"{r['code']} {r['name']}", geschoss=r['geschoss'], herkunft=None, annahme=None, gruppen=[], farbe=[0.95, 0.85, 0.45, 0.75], einbau=False, kat='raeume', wirt=None, v=[_r(x) for x in v.ravel()], f=[int(i) for i in fc.ravel()]))
        return a

    def wandoeffnungen(s, r, w):
        """Tueren, Fenster und Durchgaenge in dieser Wand: von links, bis, unten, oben"""
        if getattr(s, '_olag', None) is None:                                  # Eckpunkte aller Oeffnungen in Waenden, einmal je Stand
            s._olag = {}
            for o in s.f.by_type('IfcOpeningElement'):
                if not o.VoidsElements or not o.VoidsElements[0].RelatingBuildingElement.is_a('IfcWall'): continue
                try: v = s.netz(o)[0]
                except RuntimeError: continue
                c = stock_von(o.VoidsElements[0].RelatingBuildingElement); s._olag.setdefault(c.Name if c else None, []).append((next((x.RelatedBuildingElement for x in o.HasFillings), o).GlobalId, v))
        n = np.array(w['normale'], float); t = np.array([n[1], -n[0]]); L = np.array(w['links']); aus = []
        for g, v in s._olag.get(r['geschoss'], ()):
            d = (v[:, :2] - L) @ n; u = (v[:, :2] - L) @ t
            if d.min() > 0.08 or d.max() < 0.0 or u.max() < 0.02 or u.min() > w['laenge'] - 0.02 or (np.ptp(u) < 0.15 and np.ptp(d) > np.ptp(u)): continue
            aus.append(dict(guid=g, u0=_r(max(u.min(), 0)), u1=_r(min(u.max(), w['laenge'])), h0=_r(v[:, 2].min() - r['z0']), h1=_r(v[:, 2].max() - r['z0'])))
        return aus
    def wandprofil(s, r, w):
        """Umriss der Wandflaeche beim Blick auf die Wand: [[Abstand von links, Hoehe ueber Fussboden]]"""
        v, fc = s.netz(r['ifc']); n = np.array([*w['normale'], 0.]); re_ = np.array([n[1], -n[0], 0.]); L = np.array([*w['links'], r['z0']]); d = (v - L) @ n; t = fc[(abs(d[fc]) < 0.004).all(1)]
        u, h = (v - L) @ re_, v[:, 2] - r['z0']; t = [Polygon([(u[i], h[i]) for i in q]) for q in t]; g = unary_union([q.buffer(1e-3, join_style=2) for q in t if q.area > 1e-6]) if t else Polygon()
        g = g.intersection(Polygon([(-.002, -1), (w['laenge'] + .002, -1), (w['laenge'] + .002, 50), (-.002, 50)]))
        if g.is_empty: H = float(v[:, 2].max()) - r['z0']; return [[0, 0], [w['laenge'], 0], [w['laenge'], _r(H)], [0, _r(H)]]
        if g.geom_type != 'Polygon': g = max(g.geoms, key=lambda q: q.area)
        return [[_r(min(max(a, 0), w['laenge'])), _r(max(b, 0))] for a, b in orient(g.simplify(0.004), 1.0).exterior.coords[:-1]]

    def sicht(s):
        """ansicht() einmal rechnen; nur fuer unveraenderte Lesemodelle"""
        if getattr(s, '_sicht', None) is None: s._olag = None; s.vorrechnen(); s._sicht = s.ansicht()
        return s._sicht

    def bauteil(s, guid):
        e = s.hole(guid)
        if not e.is_a('IfcObject'): raise Fehler(f'Bauteil {guid} gibt es nicht', 404)
        c = stock_von(e); mt = U.get_material(e); masse = None
        if e.is_a('IfcProduct') and s.heil(e):
            v, fc = s.netz(e); lo, hi = v.min(0), v.max(0); t = v[fc]; vol = abs(float(np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum()) / 6)
            masse = dict(X=_r(hi[0] - lo[0]), Y=_r(hi[1] - lo[1]), Hoehe=_r(hi[2] - lo[2]), Unterkante=_r(lo[2]), Oberkante=_r(hi[2]), Volumen=_r(vol, 4))
        return dict(guid=guid, klasse=e.is_a(), name=e.Name, beschreibung=getattr(e, 'Description', None), geschoss=c.Name if c else None, material=getattr(mt, 'Name', None), masse=masse, lang=getattr(e, 'LongName', None),
                    gruppen=[r.RelatingGroup.Name for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup')], einbau=s.einbau(e) if e.is_a('IfcElement') else None,
                    eigenschaften={k: {a: b for a, b in v.items() if a != 'id'} for k, v in U.get_psets(e).items()})

    def hole(s, guid):
        try: e = s.f.by_guid(str(guid))
        except Exception: e = None
        if e is None: raise Fehler(f'Bauteil {guid} gibt es nicht', 404)
        return e

    def kreis(s, k):
        p = {a: b for a, b in U.get_psets(k).get(s.P + '_Stromkreis', {}).items() if a != 'id'}
        o = [o for r in k.IsGroupedBy for o in r.RelatedObjects]
        return dict(guid=k.GlobalId, name=k.Name, eigenschaften=p, bauteile=[x.GlobalId for x in o if not x.is_a('IfcProtectiveDevice')], schutz=next((x.GlobalId for x in o if x.is_a('IfcProtectiveDevice')), None))

    def verteiler(s):
        aus = []
        for b in s.f.by_type('IfcElectricDistributionBoard'):
            g = [dict(guid=x.GlobalId, name=x.Name, art=ART.get(x.PredefinedType, x.PredefinedType), eigenschaften={a: w for a, w in U.get_psets(x).get(s.P + '_Schutz', {}).items() if a != 'id'}) for r in b.IsDecomposedBy for x in r.RelatedObjects if not x.is_a('IfcCableFitting')]      # Klemmen stehen im Netzplan
            g.sort(key=lambda q: (q['eigenschaften'].get('Reihe', 1), q['eigenschaften'].get('Platz', 1))); c = stock_von(b)
            aus.append(dict(guid=b.GlobalId, name=b.Name, geschoss=c.Name if c else None, geraete=g))
        return aus

    # ---- schreiben
    def _body(s):
        c = next((c for c in s.f.by_type('IfcGeometricRepresentationSubContext') if c.ContextIdentifier == 'Body'), None)
        if c: return c                                                           # manche Programme schreiben nur den Hauptkontext
        k = [c for c in s.f.by_type('IfcGeometricRepresentationContext', include_subtypes=False)]; h = next((c for c in k if c.ContextType == 'Model'), k[0] if k else None) or api('context.add_context', s.f, context_type='Model')
        return api('context.add_context', s.f, context_type='Model', context_identifier='Body', target_view='MODEL_VIEW', parent=h)
    def _system(s, kz):
        g = [x for x in s.f.by_type('IfcDistributionSystem') if x.is_a() == 'IfcDistributionSystem' and x.ObjectType == kz]
        if not g:
            q = next((x for x in GEWERKE if x[0] == kz), None)
            if not q: raise Fehler(f'Gewerk {kz} unbekannt', moeglich=[x[0] for x in GEWERKE])
            e = s._neu('IfcDistributionSystem', q[1], q[2], None); e.ObjectType = kz; return e
        return g[0]
    def _pset(s, e, name, werte):
        da = [q for q in e.HasPropertySets or () if q.is_a('IfcPropertySet')] if e.is_a('IfcTypeObject') else [r.RelatingPropertyDefinition for r in getattr(e, 'IsDefinedBy', ()) if r.is_a('IfcRelDefinesByProperties')]
        alt = next((q for q in da if q.Name == name), None); werte = {k: s.f.createIfcText(v) if isinstance(v, str) and len(v) > 250 else v for k, v in werte.items()}      # lange Texte sind kein IfcLabel
        api('pset.edit_pset', s.f, pset=alt or api('pset.add_pset', s.f, product=e, name=name), properties=werte)
    def _neu(s, klasse, name, pt, schluessel):
        e = api('root.create_entity', s.f, ifc_class=klasse, name=name, predefined_type=pt)
        if schluessel:
            g = ifcopenshell.guid.compress(uuid.uuid5(uuid.NAMESPACE_URL, 'strom:' + str(schluessel)).hex)
            try: s.f.by_guid(g)
            except Exception: e.GlobalId = g
            else: raise Fehler('Dieser Eintrag ist schon gespeichert', 409, guid=g)
        return e
    def _merken(s, b, ort, extra=None):
        h = str(b.get('herkunft', 'gemessen')).lower()
        if h not in HERKUNFT: raise Fehler(f'Herkunft „{h}“ unbekannt', moeglich=list(HERKUNFT))
        w = dict(Ort=ort, Herkunft=h, Montage=str(b.get('montage', 'unbekannt')), Erfasst_am=datetime.date.today().isoformat(), **(extra or {}))
        if b.get('notiz'): w['Notiz'] = str(b['notiz'])
        for k, v in (b.get('eigenschaften') or {}).items():
            if isinstance(v, (str, int, float, bool)): w[str(k)] = v
        return w

    def einbau_anlegen(s, b):
        typ = str(b.get('typ', '')).lower()
        if typ not in TYPEN: raise Fehler(f'Typ „{typ}“ unbekannt', moeglich=sorted(TYPEN))
        kl, pt, br, ho, ti, gw = TYPEN[typ]
        ort = str(b.get('ort', '')).strip().upper(); m0 = re.fullmatch(r'([A-ZÄÖÜ][A-ZÄÖÜ0-9])-(DECKE|BODEN)', ort)
        if m0:
            r = s.raeume.get(m0[1])
            if not r: raise Fehler(f'Raum {m0[1]} gibt es nicht', raeume=sorted(s.raeume))
            x0, y0, x1, y1 = r['poly'].bounds
            if b.get('x') is not None: p = np.array([zahl(b['x'], 'x', -1e4, 1e4), zahl(b.get('y'), 'y', -1e4, 1e4), r['z0'] + 0.01]); von_n, von_w = s.abstand_nw(r, p)
            else: von_n, von_w = zahl(b.get('von_n'), 'von_n', 0, 60), zahl(b.get('von_w'), 'von_w', 0, 60); p = np.array([*s.punkt_nw(r, von_n, von_w), r['z0'] + 0.01])
            if not s.im_raum(r['code'], p): raise Fehler(f'Der Punkt liegt nicht im Raum {m0[1]} ({_k(x1 - x0)} × {_k(y1 - y0)} m)')
            if m0[2] == 'DECKE':
                v, _ = s.netz(r['ifc']); lo, hi = r['z0'], float(v[:, 2].max())
                for _ in range(30):
                    mid = (lo + hi) / 2; lo, hi = (mid, hi) if s.im_raum(r['code'], [p[0], p[1], mid]) else (lo, mid)
                p[2] = lo - ti
            else: p[2] = r['z0']
            m = np.eye(4); m[:3, 3] = p; extra = dict(Abstand_Nord=von_n, Abstand_West=von_w); flach = True
        else:
            links, hoehe = zahl(b.get('links'), 'links', 0, 20), zahl(b.get('hoehe'), 'hoehe', 0, 5)
            r, w, m = s.punkt(ort, links, hoehe, True); extra = dict(Abstand_links=links, Hoehe=hoehe); flach = False
        e = s._neu(kl, str(b.get('name') or s._frei_name(f'{ort} {TYPINFO[typ][0]}')), pt, b.get('schluessel')); e.ObjectType = typ
        api('geometry.edit_object_placement', s.f, product=e, matrix=m)
        f = s.f; g = s._groesse(b, typ, (br, ho, ti)); extra.update({k: v for k, v in zip(('Breite', 'Hoch', 'Tiefe'), g) if g != (br, ho, ti)}); s._einbauform(e, typ, flach, g)
        api('spatial.assign_container', f, products=[e], relating_structure=U.get_aggregate(r['ifc']))
        s._pset(e, s.PSET, s._merken(b, ort, dict(Typ=typ, Raum=r['code'], **extra)))
        s._ins_system(e, s._system(str(b.get('gewerk') or gw)))
        if b.get('stromkreis'): s.kreis_zuordnen(dict(guid=e.GlobalId, kreis=b['stromkreis']))
        return e.GlobalId

    def _frei_name(s, n):
        """Gleichnamige Teile durchnummerieren: Steckdose, Steckdose 2, Steckdose 3"""
        da = {e.Name for e in s.f.by_type('IfcElement')}; k = 2
        if n not in da: return n
        while f'{n} {k}' in da: k += 1
        return f'{n} {k}'
    def _groesse(s, b, typ, vor):
        """Eigene Masse: breite, hoch, tiefe; bei Durchfuehrungen genuegt durchmesser"""
        b = {**b, 'hoch': b.get('hoch', b.get('objekthoehe'))}; d = b.get('durchmesser'); d = None if d in (None, '') else zahl(d, 'durchmesser', .005, 1.5)
        return tuple(round(zahl(b[k], k, .003, 5), 4) if b.get(k) not in (None, '') else (d if d and i < 2 else v) for i, (k, v) in enumerate(zip(('breite', 'hoch', 'tiefe'), vor)))
    def _einbauform(s, e, typ, flach, g):
        f = s.f; br, ho, ti = g; P = lambda *p: f.createIfcCartesianPoint(tuple(map(float, p))); D = lambda *p: f.createIfcDirection(tuple(map(float, p)))
        if typ == 'durchfuehrung' and not flach:                                 # rund oder eckig durch die ganze Wand
            m = PL.get_local_placement(e.ObjectPlacement); n = m[:3, 1]; p = U.get_psets(e).get(s.PSET) or {}; r = s.raeume.get(p.get('Raum') or getattr(e, '_raum', None) or ''); dick = 0.0
            for q in sorted(s.raeume.values(), key=lambda q: q is not r):
                if q['poly'].buffer(.03).contains(Point(*m[:2, 3])) and q['z0'] - .05 < m[2, 3] < q['z0'] + 6:
                    while dick < .8 and s.wand_da(q, m[:3, 3] + n * (dick + .01)): dick += .01
                    break
            tief = max(dick, .02) + .01; prof = f.createIfcCircleProfileDef('AREA', None, None, br / 2) if abs(br - ho) < 1e-6 else f.createIfcRectangleProfileDef('AREA', None, None, br, ho)
            k = f.createIfcExtrudedAreaSolid(prof, f.createIfcAxis2Placement3D(P(0, -.005, 0), D(0, 1, 0), D(1, 0, 0)), D(0, 0, 1), float(tief))
        else: k = f.createIfcExtrudedAreaSolid(f.createIfcRectangleProfileDef('AREA', None, None, br, ho if flach else ti), f.createIfcAxis2Placement3D(P(0, 0, 0) if flach else P(0, -ti / 2, -ho / 2), None, None), D(0, 0, 1), ti if flach else ho)
        alt = e.Representation; e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'SweptSolid', [k])])
        if alt: U.remove_deep2(f, alt)
    def einbau_mass(s, b):
        """Groesse eines Auslasses aendern"""
        e = s._erfasst(b.get('guid')); p = U.get_psets(e)[s.PSET]; typ = p.get('Typ')
        if typ not in TYPEN or e.is_a('IfcFlowSegment'): raise Fehler('Die Größe lässt sich hier nicht ändern')
        _, _, br, ho, ti, _ = TYPEN[typ][:6]; vor = (p.get('Breite', br), p.get('Hoch', ho), p.get('Tiefe', ti)); g = s._groesse(b, typ, vor); flach = 'Abstand_links' not in p
        s._einbauform(e, typ, flach, g); s._pset(e, s.PSET, dict(Breite=g[0], Hoch=g[1], Tiefe=g[2])); s._veraendert(e); s._leitungen_nachziehen(e.GlobalId); return e.GlobalId
    def _ins_system(s, e, k):
        """Gewerk oder Stromkreis; Durchfuehrungen sind keine Technikbauteile und kommen als einfache Gruppe hinein"""
        if e.is_a('IfcDistributionElement'): api('system.assign_system', s.f, products=[e], system=k)
        else: api('group.assign_group', s.f, products=[e], group=k)

    def abstand_nw(s, r, p):
        """Abstand eines Punkts von der nördlichsten und der westlichsten Raumkante"""
        c = np.array(r['poly'].exterior.coords)[:, :2]; return tuple(_r(float((c @ np.array(s.richt[k])).max() - np.array(p[:2]) @ np.array(s.richt[k]))) for k in 'NW')
    def punkt_nw(s, r, von_n, von_w):
        c = np.array(r['poly'].exterior.coords)[:, :2]; n, w = (np.array(s.richt[k]) for k in 'NW'); return n * ((c @ n).max() - von_n) + w * ((c @ w).max() - von_w)
    def _erfasst(s, guid):
        e = s.hole(guid)
        if not U.get_psets(e).get(s.PSET): raise Fehler('Nur selbst erfasste Einbauten lassen sich hier ändern, nicht das Gebäude', 403)
        return e

    def einbau_verschieben(s, b):
        e = s._erfasst(b.get('guid')); p = U.get_psets(e)[s.PSET]
        if 'Abstand_Nord' in p:
            r = s.raeume.get(p['Raum']); o = PL.get_local_placement(e.ObjectPlacement); x, y = zahl(b.get('x', o[0, 3]), 'x', -1e4, 1e4), zahl(b.get('y', o[1, 3]), 'y', -1e4, 1e4); st = r['geschoss']
            r = next((q for q in s.raeume.values() if q['geschoss'] == st and q['poly'].buffer(0.001).contains(Point(x, y))), None)
            if not r: raise Fehler('Der Punkt liegt in keinem Raum')
            o[0, 3], o[1, 3] = x, y
            if p['Ort'].endswith('DECKE'): v, _ = s.netz(e); o[2, 3] = s._oben(r, x, y) - float(np.ptp(v[:, 2]))
            api('geometry.edit_object_placement', s.f, product=e, matrix=o); n, w = s.abstand_nw(r, o[:3, 3]); s._pset(e, s.PSET, dict(Raum=r['code'], Ort=f"{r['code']}-{p['Ort'].rsplit('-', 1)[-1]}", Abstand_Nord=n, Abstand_West=w)); s._veraendert(e); s._leitungen_nachziehen(e.GlobalId); return e.GlobalId
        if 'Abstand_links' not in p: raise Fehler('Dieser Einbau lässt sich nicht verschieben')
        ort = str(b.get('ort', p['Ort'])).upper(); links, hoehe = zahl(b.get('links', p['Abstand_links']), 'links', 0, 20), zahl(b.get('hoehe', p['Hoehe']), 'hoehe', 0, 5)
        r, w, m = s.punkt(ort, links, hoehe, True); api('geometry.edit_object_placement', s.f, product=e, matrix=m)
        api('spatial.assign_container', s.f, products=[e], relating_structure=U.get_aggregate(r['ifc']))
        if ort != p['Ort'] and p.get('Typ') in TYPINFO and re.fullmatch(re.escape(f"{p['Ort']} {TYPINFO[p['Typ']][0]}") + r'( \d+)?', e.Name or ''): e.Name = s._frei_name(f"{ort} {TYPINFO[p['Typ']][0]}")      # selbst vergebener Name zieht mit um
        s._pset(e, s.PSET, dict(Ort=ort, Raum=r['code'], Abstand_links=links, Hoehe=hoehe)); s._veraendert(e); s._leitungen_nachziehen(e.GlobalId); return e.GlobalId

    def einbau_aendern(s, b):
        e = s._erfasst(b.get('guid'))
        if b.get('name'): e.Name = str(b['name'])
        gesperrt = {'Ort', 'Raum', 'Abstand_links', 'Hoehe', 'Typ'}; w = {k: v for k, v in (b.get('eigenschaften') or {}).items() if isinstance(v, (str, int, float, bool))}
        if gesperrt & set(w): raise Fehler('Lage und Typ ändern über Verschieben oder neu anlegen')
        if w: s._pset(e, s.PSET, w)
        return e.GlobalId

    def einbau_loeschen(s, b):
        e = s._erfasst(b.get('guid')); g = e.GlobalId; an = [q for q in s._an(g) if q != e]
        if an and not b.get('leitungen'): raise Fehler(f'An „{e.Name}“ hängen noch {len(an)} Verbindungen', anzahl=len(an))
        for q in an: s._veraendert(q); api('root.remove_product', s.f, product=q)
        for x in [x for r in e.IsDecomposedBy for x in r.RelatedObjects]: api('root.remove_product', s.f, product=x)
        api('root.remove_product', s.f, product=e); return g

    def kreis_anlegen(s, b):
        name = str(b.get('name') or '').strip()
        if not name: raise Fehler('Stromkreis braucht einen Namen')
        if any(k.Name == name for k in s.f.by_type('IfcDistributionCircuit')): raise Fehler(f'Stromkreis „{name}“ gibt es schon', 409)
        k = s._neu('IfcDistributionCircuit', name, None, b.get('schluessel')); k.PredefinedType = 'ELECTRICAL'
        w = {a: v for a, v in (b.get('eigenschaften') or {}).items() if isinstance(v, (str, int, float, bool))}
        if w: s._pset(k, s.P + '_Stromkreis', w)
        if b.get('schutz'): s.kreis_aendern(dict(guid=k.GlobalId, schutz=b['schutz']))
        return k.GlobalId

    def kreis_zuordnen(s, b):
        e = s.hole(b.get('guid')); z = str(b.get('kreis') or '')
        k = next((x for x in s.f.by_type('IfcDistributionCircuit') if z in (x.Name, x.GlobalId)), None)
        if not k: raise Fehler(f'Stromkreis „{z}“ gibt es nicht', moeglich=[x.Name for x in s.f.by_type('IfcDistributionCircuit')])
        for r in list(e.HasAssignments):
            if r.is_a('IfcRelAssignsToGroup') and r.RelatingGroup.is_a('IfcDistributionCircuit'): api('system.unassign_system', s.f, products=[e], system=r.RelatingGroup)
        s._ins_system(e, k); return e.GlobalId

    def leitung_anlegen(s, b):
        art = str(b.get('art', 'kabel')).lower()
        if art not in LEITUNG: raise Fehler(f'Leitungsart „{art}“ unbekannt', moeglich=sorted(LEITUNG))
        kl, pt, d, gw = LEITUNG[art]; d = zahl(b.get('durchmesser') or d, 'durchmesser', 0.001, 0.5); P = []; orte = []; r0 = None
        for q in b.get('punkte') or []:
            if 'ort' in q:
                r, w, m = s.punkt(str(q['ort']).upper(), zahl(q.get('links'), 'links', 0, 20), zahl(q.get('hoehe'), 'hoehe', 0, 5)); r0 = r0 or r
                P.append([float(x) for x in m[:3, 3]]); orte.append(f"{str(q['ort']).upper()} {q['links']}/{q['hoehe']}")
            elif 'xyz' in q and len(q['xyz']) == 3: P.append([zahl(x, 'xyz', -1e4, 1e4) for x in q['xyz']]); orte.append('frei')
            else: raise Fehler('Jeder Punkt braucht ort/links/hoehe oder xyz')
        P = [p for i, p in enumerate(P) if i == 0 or math.dist(p, P[i - 1]) > 0.005]
        if len(P) < 2: raise Fehler('Eine Leitung braucht mindestens zwei verschiedene Punkte')
        r0 = r0 or s.raeume.get(str((b.get('eigenschaften') or {}).get('Raum')))
        f = s.f; e = s._neu(kl, str(b.get('name') or art.capitalize()), pt, b.get('schluessel')); api('geometry.edit_object_placement', f, product=e, matrix=np.eye(4))
        k = f.createIfcSweptDiskSolid(f.createIfcPolyline([f.createIfcCartesianPoint(tuple(p)) for p in P]), d / 2, None, None, None)
        e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'AdvancedSweptSolid', [k])])
        st = U.get_aggregate(r0['ifc']) if r0 else max(f.by_type('IfcBuildingStorey'), key=lambda q: (q.Elevation <= P[0][2] + 0.05, q.Elevation if q.Elevation <= P[0][2] + 0.05 else -q.Elevation))
        api('spatial.assign_container', f, products=[e], relating_structure=st)
        s._pset(e, s.PSET, s._merken(b, str(b.get('verlauf') or ' > '.join(orte))[:250], dict(Typ=art, Durchmesser=d, Laenge=_r(sum(math.dist(p, q) for p, q in zip(P, P[1:]))))))
        s._ins_system(e, s._system(str(b.get('gewerk') or gw))); s._pruefe_form(e)
        if b.get('stromkreis'): s.kreis_zuordnen(dict(guid=e.GlobalId, kreis=b['stromkreis']))
        return e.GlobalId

    def kreis_aendern(s, b):
        k = s.hole(b.get('guid'))
        if not k.is_a('IfcDistributionCircuit'): raise Fehler('Das ist kein Stromkreis')
        n = str(b.get('name') or '').strip()
        if n and n != k.Name:
            if any(x.Name == n for x in s.f.by_type('IfcDistributionCircuit')): raise Fehler(f'Stromkreis „{n}“ gibt es schon', 409)
            k.Name = n
        w = {a: v for a, v in (b.get('eigenschaften') or {}).items() if isinstance(v, (str, int, float, bool))}
        if w: s._pset(k, s.P + '_Stromkreis', w)
        if 'schutz' in b:
            for r in list(k.IsGroupedBy):
                for o in list(r.RelatedObjects):
                    if o.is_a('IfcProtectiveDevice'): api('system.unassign_system', s.f, products=[o], system=k)
            if b['schutz']:
                g = s.hole(b['schutz'])
                if not g.is_a('IfcProtectiveDevice'): raise Fehler('Das ist kein Schutzgerät')
                s._ins_system(g, k)
        return k.GlobalId

    def kreis_loeschen(s, b):
        k = s.hole(b.get('guid'))
        if not k.is_a('IfcDistributionCircuit'): raise Fehler('Das ist kein Stromkreis')
        g = k.GlobalId; api('system.remove_system', s.f, system=k); return g

    def schutz_anlegen(s, b):
        v = s.hole(b.get('verteiler'))
        if not v.is_a('IfcElectricDistributionBoard'): raise Fehler('Schutzgeräte gehören in einen Verteiler')
        art = str(b.get('art', '')).lower()
        if art not in SCHUTZ: raise Fehler(f'Schutzgerät „{art}“ unbekannt', moeglich=sorted(SCHUTZ))
        re_, pl, te = int(zahl(b.get('reihe', 1), 'reihe', 1, 12)), int(zahl(b.get('platz', 1), 'platz', 1, 36)), int(zahl(b.get('breite_te', {'fi': 4}.get(art, 1)), 'breite_te', 1, 12))
        for q in next(x for x in s.verteiler() if x['guid'] == v.GlobalId)['geraete']:
            e = q['eigenschaften']
            if e.get('Reihe') == re_ and pl < e['Platz'] + e['Breite_TE'] and e['Platz'] < pl + te: raise Fehler(f'Reihe {re_}, Platz {pl} ist schon belegt ({q["name"]})', 409)
        g = s._neu('IfcProtectiveDevice', str(b.get('name') or f'{art.upper()} {re_}.{pl}'), SCHUTZ[art], b.get('schluessel'))
        api('aggregate.assign_object', s.f, products=[g], relating_object=v)
        w = dict(Art=art.upper(), Reihe=re_, Platz=pl, Breite_TE=te, **{k: x for k, x in (b.get('eigenschaften') or {}).items() if isinstance(x, (str, int, float, bool))})
        s._pset(g, s.P + '_Schutz', w)
        if b.get('kreis'): s.kreis_aendern(dict(guid=b['kreis'], schutz=g.GlobalId))
        return g.GlobalId

    def schutz_loeschen(s, b):
        g = s.hole(b.get('guid'))
        if not g.is_a('IfcProtectiveDevice'): raise Fehler('Das ist kein Schutzgerät')
        i = g.GlobalId; api('root.remove_product', s.f, product=g); return i

    def leitung_auto(s, b):
        """Leitung zwischen zwei Einbauten im selben Raum: senkrecht hoch zur Installationszone, an der Wand entlang, senkrecht hinunter"""
        P = []
        for k in ('von', 'nach'):
            e = s._erfasst(b.get(k)); p = U.get_psets(e)[s.PSET]
            if 'Abstand_links' not in p: raise Fehler(f'{e.Name} sitzt nicht an einer Wand')
            P.append((e, p, PL.get_local_placement(e.ObjectPlacement)[:3, 3]))
        if P[0][1]['Raum'] != P[1][1]['Raum']: raise Fehler('Der automatische Weg geht nur innerhalb eines Raums. Bitte Punkte einzeln setzen.')
        r = s.raeume[P[0][1]['Raum']]; v, _ = s.netz(r['ifc']); z = r['z0'] + zahl(b.get('zone', float(v[:, 2].max()) - r['z0'] - 0.30), 'zone', 0.05, 5)
        from shapely.geometry import LineString
        ring = LineString(r['poly'].exterior.coords); L = ring.length; t = [ring.project(Point(p[2][:2])) for p in P]
        def weg(a, e):                              # Ecken zwischen a und e in Umlaufrichtung
            d = (e - a) % L; ec = sorted(((ring.project(Point(c)) - a) % L, c) for c in list(ring.coords)[:-1]); return d, [c for q, c in ec if 1e-6 < q < d - 1e-6]
        d1, w1 = weg(t[0], t[1]); d2, w2 = weg(t[1], t[0]); ecken = w1 if d1 <= d2 else w2[::-1]
        a, e = P[0][2], P[1][2]; pts = [list(a), [a[0], a[1], z]] + [[c[0], c[1], z] for c in ecken] + [[e[0], e[1], z], list(e)]
        for q in pts:
            i = np.array(q[:2]); m = np.array(r['poly'].representative_point().coords[0]); i = i + (m - i) / max(np.linalg.norm(m - i), 1e-6) * 0.03
            if not s.im_raum(r['code'], [i[0], i[1], q[2]]): raise Fehler('Der Weg läge außerhalb des Raums (Dachschräge). Bitte eine niedrigere Zone wählen oder Punkte einzeln setzen.')
        return s.leitung_anlegen(dict(art=b.get('art', 'kabel'), name=b.get('name') or f'Leitung {P[0][0].Name} – {P[1][0].Name}', punkte=[dict(xyz=[_r(x) for x in q]) for q in pts], stromkreis=b.get('stromkreis'),
                                      herkunft=b.get('herkunft', 'vermutet'), verlauf=f"{P[0][1]['Ort']} > Zone {_k(z - r['z0'])} m > {P[1][1]['Ort']}", eigenschaften=dict(b.get('eigenschaften') or {}, Raum=r['code'], Von=P[0][0].GlobalId, Nach=P[1][0].GlobalId), schluessel=b.get('schluessel')))

    def raum_aendern(s, b):
        r = s.raeume.get(str(b.get('code', '')).upper()); n = str(b.get('name') or '').strip()
        if not r or not n: raise Fehler('Raumkürzel und Name angeben')
        r['ifc'].LongName = n; r['name'] = n; k = str(b.get('neu') or '').strip().upper()
        if k and k != r['code']:                                               # neues Kuerzel: Einbauten nennen Raum und Wand mit
            k = s._kuerzel(k, n); eb = s._einbauten_bei(s._stock(r['ifc'])); alt = r['code']
            if re.fullmatch('[A-ZÄÖÜ][A-ZÄÖÜ0-9]', r['ifc'].Name or ''): r['ifc'].Name = k
            s._pset(r['ifc'], s.P, dict(Kuerzel=k)); s._veraendert(r['ifc'])
            for e, p in eb:
                if p.get('Raum') == alt: s._pset(e, s.PSET, dict(Raum=k, **({'Ort': k + p['Ort'][len(alt):]} if str(p.get('Ort', '')).startswith(alt + '-') else {})))
        return r['ifc'].GlobalId

    def notiz_setzen(s, b):
        """Bemerkung oder bestätigte Angabe an ein beliebiges Bauteil"""
        e = s.hole(b.get('guid'))
        if not e.is_a('IfcProduct'): raise Fehler('Kein Bauteil')
        s._pset(e, s.P + '_Notiz', dict(Notiz=str(b.get('notiz') or '')[:1000], Datum=datetime.date.today().isoformat())); return e.GlobalId

    def oeffnung_verschieben(s, b):
        """Tuer oder Fenster entlang der Wand verschieben; Groesse und Hoehe bleiben"""
        e = s.hole(b.get('guid')); fv = [e] if e.is_a('IfcOpeningElement') else [r.RelatingOpeningElement for r in getattr(e, 'FillsVoids', ())]
        if not fv or not fv[0].VoidsElements: raise Fehler('Verschieben geht nur bei Türen und Fenstern in Wänden')
        op = fv[0]; w = op.VoidsElements[0].RelatingBuildingElement
        if not w.is_a('IfcWall'): raise Fehler('Dachfenster lassen sich hier nicht verschieben')
        um = zahl(b.get('um'), 'um', 0.001, 10); ri = str(b.get('richtung', '')).upper(); d = s.richt.get(ri) if len(ri) == 1 else None
        if not d: raise Fehler('Richtung N, O, S oder W angeben')
        st = _einst(); st.set('disable-opening-subtractions', True); vo, _ = _netz(op, s.geo); lo, hi = vo.min(0), vo.max(0); ax = 0 if hi[0] - lo[0] >= hi[1] - lo[1] else 1
        if d[ax] == 0: raise Fehler('Die Wand läuft quer zu dieser Richtung', moeglich=[k for k in 'NOSW' if s.richt[k][ax]])
        t = np.array([d[0] * um, d[1] * um, 0.0]); neu = Polygon([(lo[0] + t[0], lo[1] + t[1]), (hi[0] + t[0], lo[1] + t[1]), (hi[0] + t[0], hi[1] + t[1]), (lo[0] + t[0], hi[1] + t[1])])
        vw, fw = _netz(w, st); z = vw[:, 2].min(); grund = unary_union([Polygon(vw[f][:, :2]).buffer(1e-4) for f in fw if (abs(vw[f][:, 2] - z) < 1e-3).all() and Polygon(vw[f][:, :2]).area > 1e-9])
        alt = Polygon([(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])])
        if grund.intersection(neu).area < 0.97 * grund.intersection(alt).area: raise Fehler('Dort endet die Wand')
        for r in w.HasOpenings:
            o = r.RelatedOpeningElement
            if o != op:
                q, _ = _netz(o, s.geo); a, c = q.min(0), q.max(0)
                if (lo + t < c - 0.02).all() and (a < hi + t - 0.02).all(): raise Fehler('Dort sitzt schon eine andere Öffnung')
        s._veraendert(w, op, e)
        for q_, x_ in s._einbauten_bei(s._stock(w)):
            if 'Abstand_links' in x_:
                c = PL.get_local_placement(q_.ObjectPlacement)[:3, 3]
                if (c > lo + t - 0.045).all() and (c < hi + t + 0.045).all(): raise Fehler(f'Dort sitzt „{q_.Name}“. Bitte zuerst versetzen.', einbau=q_.GlobalId)
        for x in dict.fromkeys((op, e)):
            m = PL.get_local_placement(x.ObjectPlacement); m[:3, 3] += t; api('geometry.edit_object_placement', s.f, product=x, matrix=m, should_transform_children=False)
        p = U.get_psets(e).get(s.P, {})
        if 'Anschlag_X' in p: s._pset(e, s.P, {k: _r(p[k] + t[0 if k.endswith('X') else 1]) for k in ('Anschlag_X', 'Anschlag_Y', 'Offen_X', 'Offen_Y')})
        s._pset(e, s.P + '_Notiz', dict(Notiz=f'verschoben um {um:.3f} m nach {SEITE_NAME[ri]}', Datum=datetime.date.today().isoformat())); return e.GlobalId

    BEFEHLE = (*Bau.BAU, *Zeichnen.ZEICHNEN, *Objekte.OBJEKTE, *Bauteil.BAUTEIL, *Modelle.MODELLE, *Netz.NETZ, *Stand.STAND, 'kreis_aendern', 'kreis_loeschen', 'schutz_anlegen', 'schutz_loeschen', 'leitung_auto', 'raum_aendern', 'notiz_setzen', 'oeffnung_verschieben', 'einbau_anlegen', 'einbau_verschieben', 'einbau_aendern', 'einbau_mass', 'einbau_loeschen', 'kreis_anlegen', 'kreis_zuordnen', 'leitung_anlegen')
    def befehl(s, b):
        if not isinstance(b, dict) or b.get('befehl') not in s.BEFEHLE: raise Fehler('Befehl unbekannt', moeglich=list(s.BEFEHLE))
        s._gesperrt(b); vor = {e.id() for e in s.f.by_type('IfcElement')}; fertig, g = s._im_stand(b) if b.get('baustand') else (False, None); g = g if fertig else getattr(s, b['befehl'])(b); s._netz_aufraeumen(); s._neue_zuordnen(vor, b); b.get('baustand') and s._neue_im_stand(vor, b); s._formen.pop(g, None); s._sicht = None; s._warte = []; return g

    def pruefen(s):
        lg = ifcopenshell.validate.json_logger(); ifcopenshell.validate.validate(s.f, lg)
        return [str(x.get('message', x))[:300] if isinstance(x, dict) else str(x)[:300] for x in lg.statements]

    def abdruecke(s):
        """Kennwert je Bauteil: aendert sich genau dann, wenn Name, Lage, Form, Eigenschaften, Raum oder Gruppe sich aendern"""
        aus = {}
        for e in s.f.by_type('IfcObject'):
            t = dict(klasse=e.is_a(), name=e.Name, lang=getattr(e, 'LongName', None), text=e.Description, psets={k: {a: (_r(b, 6) if isinstance(b, float) else b) for a, b in sorted(v.items()) if a != 'id'} for k, v in sorted(U.get_psets(e, psets_only=True).items())},
                     gruppen=sorted(r.RelatingGroup.GlobalId for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup')))
            if e.is_a('IfcProduct'):
                c = stock_von(e) or U.get_aggregate(e); t['ort'] = c.GlobalId if c else None
                if s.heil(e):
                    v, fc = s.netz(e); q = np.round(v, 3) + 0.0; t['form'] = hashlib.sha1(repr(sorted(set(map(tuple, q.tolist())))).encode()).hexdigest()
            aus[e.GlobalId] = (hashlib.sha1(json.dumps(t, sort_keys=True, ensure_ascii=False, default=str).encode()).hexdigest(), e.is_a(), e.Name, t)
        return aus


def zahl(v, name, lo, hi):
    if isinstance(v, str): v = v.strip().replace(',', '.')
    try: v = float(v)
    except (TypeError, ValueError): raise Fehler(f'Angabe „{name}“ fehlt oder ist keine Zahl')
    if not math.isfinite(v) or not lo <= v <= hi: raise Fehler(f'„{name}“ = {v:g} liegt nicht zwischen {lo:g} und {hi:g}'.replace('.', ','))
    return v


def vergleich(alt, neu):
    """Aenderungsliste je GUID"""
    a, b = alt.abdruecke(), neu.abdruecke(); d = dict(neu=[], geaendert=[], geloescht=[])
    for g in sorted(b.keys() - a.keys()): d['neu'].append(dict(guid=g, klasse=b[g][1], name=b[g][2]))
    for g in sorted(a.keys() - b.keys()): d['geloescht'].append(dict(guid=g, klasse=a[g][1], name=a[g][2]))
    for g in sorted(a.keys() & b.keys()):
        if a[g][0] != b[g][0]:
            d['geaendert'].append(dict(guid=g, klasse=b[g][1], name=b[g][2], was=[k for k in b[g][3] if a[g][3].get(k) != b[g][3].get(k)] or ['entfernt']))
    return d


_T = {'doppelsteckdose': 'doppelsteckdose', 'zweifachsteckdose': 'doppelsteckdose', 'steckdose': 'steckdose', 'lichtschalter': 'schalter', 'schalter': 'schalter', 'netzwerkdose': 'datendose', 'datendose': 'datendose',
      'lampe': 'leuchte', 'leuchte': 'leuchte', 'abzweigdose': 'abzweigdose', 'unterverteilung': 'verteiler', 'verteiler': 'verteiler', 'stromzähler': 'stromzaehler', 'wasserzähler': 'wasserzaehler',
      'absperrhahn': 'absperrhahn', 'heizkörper': 'heizkoerper', 'waschbecken': 'waschbecken', 'speicher': 'speicher', 'herdanschluss': 'herdanschluss',
      'verteilung': 'verteiler', 'sicherungskasten': 'verteiler', 'zählerschrank': 'stromzaehler', 'dose': 'steckdose', '2er steckdose': 'doppelsteckdose', 'deckenleuchte': 'leuchte', 'wandleuchte': 'leuchte', 'taster': 'schalter', 'wechselschalter': 'schalter'}
def aus_text(zeile):
    """'HK-N · Doppelsteckdose · 1,20 von links · Höhe 1,10 · Aufputz' -> Befehl"""
    teile = [t.strip() for t in re.split(r'[·;|]', zeile) if t.strip()]
    if len(teile) < 3: raise Fehler('Zeile braucht mindestens Ort, Objekt und Lage, getrennt durch ·')
    b = dict(befehl='einbau_anlegen', ort=teile[0].upper()); rest = []
    for t in teile[1:]:
        k = t.lower(); z = re.search(r'(\d+(?:[.,]\d+)?)\s*(cm|mm|m)?\b', k)
        wert = float(z[1].replace(',', '.')) * {'cm': 0.01, 'mm': 0.001}.get(z[2], 1) if z else None
        if 'typ' not in b and k in _T: b['typ'] = _T[k]
        elif z and 'link' in k: b['links'] = round(wert, 4)
        elif z and ('höhe' in k or 'hoehe' in k or 'über' in k): b['hoehe'] = round(wert, 4)
        elif z and re.search(r'\bnord', k): b['von_n'] = round(wert, 4)
        elif z and re.search(r'\bwest', k): b['von_w'] = round(wert, 4)
        elif k in ('aufputz', 'unterputz'): b['montage'] = t
        elif k in HERKUNFT: b['herkunft'] = k
        elif k.startswith(('stromkreis', 'kreis')): b['stromkreis'] = t.split(None, 1)[-1]
        else: rest.append(t)
    if 'typ' not in b: raise Fehler(f'Objekt in „{zeile}“ nicht erkannt', moeglich=sorted(_T))
    if rest: b['notiz'] = ' · '.join(rest)
    return b


class Ablage:
    """Ein Ordner je Objekt: v000001.ifc, v000002.ifc … und verlauf.jsonl"""
    def __init__(s, wurzel): s.w = os.path.abspath(wurzel); os.makedirs(s.w, exist_ok=True); s._sperren = {}; s._g = threading.Lock(); s._mg = threading.RLock(); s._cache = {}; s._modelle = {}
    def _o(s, objekt):
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,63}', objekt or ''): raise Fehler('Ungültiger Objektname')
        return os.path.join(s.w, objekt)
    def sperre(s, objekt):
        with s._g: return s._sperren.setdefault(objekt, threading.RLock())
    def objekte(s): return sorted(d for d in os.listdir(s.w) if os.path.isfile(os.path.join(s.w, d, 'verlauf.jsonl')))
    def verlauf(s, objekt):
        p = os.path.join(s._o(objekt), 'verlauf.jsonl')
        if not os.path.isfile(p): raise Fehler(f'Objekt {objekt} gibt es nicht', 404)
        with open(p, encoding='utf-8') as h: return [json.loads(z) for z in h if z.strip()]
    def aktuell(s, objekt): return s.verlauf(objekt)[-1]['version']
    def pfad(s, objekt, version):
        p = os.path.join(s._o(objekt), f'v{int(version):06d}.ifc')
        if not any(e['version'] == int(version) for e in s.verlauf(objekt)): raise Fehler(f'Version {version} gibt es nicht', 404)
        return p
    def datei(s, objekt, version):
        """Inhalt einer Version; aeltere liegen gepackt"""
        p = s.pfad(objekt, version)
        if os.path.isfile(p):
            with open(p, 'rb') as h: return h.read()
        with gzip.open(p + '.gz', 'rb') as h: return h.read()
    def _packen(s, o, version, frei=25, hoechstens=6):
        """Versionen, die mehr als 25 zurueckliegen, auf rund ein Zehntel packen. Inhalt bleibt gleich."""
        try:
            for n in sorted(x for x in os.listdir(o) if re.fullmatch(r'v\d{6}\.ifc', x) and int(x[1:7]) <= version - frei)[:hoechstens]:
                p = os.path.join(o, n)
                with open(p, 'rb') as h: d = h.read()
                with open(p + '.gz.tmp', 'wb') as h: h.write(gzip.compress(d, 6, mtime=0)); h.flush(); os.fsync(h.fileno())
                with gzip.open(p + '.gz.tmp', 'rb') as h: gleich = h.read() == d
                if not gleich: os.unlink(p + '.gz.tmp'); continue
                os.replace(p + '.gz.tmp', p + '.gz'); os.unlink(p)
        except OSError: pass                         # Platz sparen ist nie wichtiger als Speichern
    def modell(s, objekt, version=None, frisch=False):
        """frisch=True: eigene Kopie zum Aendern, sonst gemeinsames Lesemodell"""
        v = int(version or s.aktuell(objekt)); s.pfad(objekt, v)
        if frisch: return Modell(daten=s.datei(objekt, v))
        with s._mg:
            if (objekt, v) not in s._modelle:
                while len(s._modelle) >= 2: s._modelle.pop(next(iter(s._modelle)))
                s._modelle[(objekt, v)] = Modell(daten=s.datei(objekt, v))
            return s._modelle[(objekt, v)]
    def wiederherstellen(s, objekt, basis, version, wer=None):
        with s.sperre(objekt):
            v, b = s._basis(objekt, basis)
            if b != v: raise Fehler(f'Das Modell ist inzwischen bei Version {v}', 409, aktuell=v)
            if not 1 <= int(version) < v: raise Fehler('Ältere Version angeben')
            return s._schreiben(objekt, s.modell(objekt, version, frisch=True), v + 1, wer, f'Stand von Version {int(version)} wiederhergestellt')
    def ansichten(s, objekt, neu=None):
        """Gemerkte Blickwinkel, unabhaengig von den Versionen"""
        s.verlauf(objekt); p = os.path.join(s._o(objekt), 'ansichten.json')
        if neu is not None:
            if not isinstance(neu, list) or len(neu) > 60 or len(json.dumps(neu)) > 200000: raise Fehler('Ansichten ungültig')
            with s.sperre(objekt):
                with open(p + '.tmp', 'w', encoding='utf-8') as h: json.dump(neu, h, ensure_ascii=False)
                os.replace(p + '.tmp', p)
        if not os.path.isfile(p): return []
        with open(p, encoding='utf-8') as h: return json.load(h)
    def foto(s, objekt, name=None, daten=None):
        """Bilddatei ablegen (Name = Pruefsumme) oder lesen"""
        s.verlauf(objekt); o = os.path.join(s._o(objekt), 'fotos')
        if daten is None:
            if not re.fullmatch(r'[0-9a-f]{16,64}\.(jpg|png|webp)', name or '') or not os.path.isfile(os.path.join(o, name)): raise Fehler('Foto fehlt', 404)
            with open(os.path.join(o, name), 'rb') as h: return h.read()
        art = 'jpg' if daten[:3] == b'\xff\xd8\xff' else 'png' if daten[:8] == b'\x89PNG\r\n\x1a\n' else 'webp' if daten[:4] == b'RIFF' and daten[8:12] == b'WEBP' else None
        if not art: raise Fehler('Nur Bilder im Format JPG, PNG oder WebP')
        os.makedirs(o, exist_ok=True); n = f'{hashlib.sha256(daten).hexdigest()[:32]}.{art}'; p = os.path.join(o, n)
        if not os.path.isfile(p):
            with open(p + '.tmp', 'wb') as h: h.write(daten); h.flush(); os.fsync(h.fileno())
            os.replace(p + '.tmp', p)
        return n
    def ansicht(s, objekt, version=None):
        v = int(version or s.aktuell(objekt)); k = (objekt, v)
        if k not in s._cache:
            if len(s._cache) > 4: s._cache.clear()
            s._cache[k] = json.dumps(dict(objekt=objekt, version=v, **s.modell(objekt, v).sicht()), ensure_ascii=False, separators=(',', ':')).encode()
        return s._cache[k]
    def _schreiben(s, objekt, m, version, wer, was, aend=None, geprueft=False):
        o = s._o(objekt); os.makedirs(o, exist_ok=True); vor = getattr(m, 'alt_befunde', None) or s._befunde(objekt); bef = [] if geprueft else [b for b in m.pruefen() if re.sub(r'#\d+', '#', b) not in vor]
        if bef: raise Fehler('Ergebnis wäre kein gültiges IFC, nichts gespeichert', 422, befunde=bef[:10])
        if getattr(m, 'alt_befunde', None):
            bekannt = sorted(m.alt_befunde | s._befunde(objekt))
            with open(os.path.join(o, 'befunde.json'), 'w', encoding='utf-8') as h: json.dump(bekannt, h, ensure_ascii=False)
        fd, tmp = tempfile.mkstemp(dir=o, suffix='.tmp')
        try:
            with os.fdopen(fd, 'w', encoding='utf-8') as h: h.write(m.f.to_string()); h.flush(); os.fsync(h.fileno())
            os.replace(tmp, os.path.join(o, f'v{version:06d}.ifc'))
        finally:
            if os.path.exists(tmp): os.unlink(tmp)
        e = dict(version=version, zeit=datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds'), wer=str(wer or 'unbekannt')[:80], was=str(was or '')[:300], aenderungen=aend or {})
        with open(os.path.join(o, 'verlauf.jsonl'), 'a', encoding='utf-8') as h: h.write(json.dumps(e, ensure_ascii=False) + '\n'); h.flush(); os.fsync(h.fileno())
        s._packen(o, version); return e
    def sicherung(s, objekt):
        """ZIP mit der neuesten IFC-Datei, allen Fotos und gemerkten Ansichten"""
        v = s.aktuell(objekt); o = s._o(objekt); b = io.BytesIO()
        with zipfile.ZipFile(b, 'w', zipfile.ZIP_DEFLATED) as z:
            z.writestr('Hausmodell.ifc', s.datei(objekt, v)); z.writestr('ansichten.json', json.dumps(s.ansichten(objekt), ensure_ascii=False)); z.writestr('verlauf.txt', '\n'.join(f"V{e['version']}  {e['zeit']}  {e['wer']}: {e['was']}" for e in s.verlauf(objekt)))
            for n in sorted(os.listdir(os.path.join(o, 'fotos')) if os.path.isdir(os.path.join(o, 'fotos')) else []):
                if n.endswith(('.jpg', '.png', '.webp')): z.write(os.path.join(o, 'fotos', n), 'fotos/' + n, zipfile.ZIP_STORED)
        return b.getvalue(), v
    @staticmethod
    def _auspacken(daten):
        """Sicherung oder .ifczip: (ifc, fotos, ansichten)"""
        if not isinstance(daten, bytes) or daten[:4] != b'PK\x03\x04': return daten, [], None
        try:
            with zipfile.ZipFile(io.BytesIO(daten)) as z:
                l = z.infolist()
                if len(l) > 5000 or sum(i.file_size for i in l) > 600 * 1024 * 1024: raise Fehler('Das Archiv ist zu groß', 413)
                n = [i for i in l if i.filename.lower().endswith('.ifc')]
                if any(i.filename == 'inhalt.json' for i in l): raise Fehler('Das ist eine Sicherung mehrerer Projekte. Bitte unter „Sicherungen“ einspielen.', 422)
                if not n: raise Fehler('Im Archiv ist keine IFC-Datei', 422)
                a = next((i for i in l if i.filename == 'ansichten.json'), None)
                return z.read(max(n, key=lambda i: i.file_size)), [z.read(i) for i in l if re.fullmatch(r'fotos/[0-9a-f]{16,64}\.(jpg|png|webp)', i.filename)], json.loads(z.read(a)) if a else None
        except (zipfile.BadZipFile, ValueError, RuntimeError, NotImplementedError): raise Fehler('Das Archiv ist beschädigt', 422)
    def _beigaben(s, objekt, fotos, ansichten):
        for d in fotos: s.foto(objekt, daten=d)
        if isinstance(ansichten, list) and ansichten and not s.ansichten(objekt): s.ansichten(objekt, ansichten)
    def anlegen(s, objekt, daten, wer=None, was=None):
        with s.sperre(objekt):
            if os.path.isfile(os.path.join(s._o(objekt), 'verlauf.jsonl')): raise Fehler('Objekt gibt es schon', 409)
            fotos, an = [], None
            if not isinstance(daten, tuple): daten, fotos, an = s._auspacken(daten)
            import ifc_analyse
            m, tat = daten if isinstance(daten, tuple) else ifc_analyse.aufbereiten(daten); s._bereit(m)
            e = dict(s._schreiben(objekt, m, 1, wer, was or 'angelegt'), schritte=tat); s._beigaben(objekt, fotos, an); s._weiter(objekt, 1, m); return e
    def _bereit(s, m):
        """Schon vorhandene Schemafehler der Datei duerfen bleiben, neue nicht"""
        m.alt_befunde = {re.sub(r'#\d+', '#', b) for b in m.pruefen()}
    def _befunde(s, objekt):
        """Schemafehler, die schon in der hochgeladenen Datei standen (ohne Nummern)"""
        p = os.path.join(s._o(objekt), 'befunde.json')
        if not os.path.isfile(p): return set()
        with open(p, encoding='utf-8') as h: return set(json.load(h))
    def _basis(s, objekt, basis):
        v = s.aktuell(objekt)
        if basis is None: raise Fehler('Basisversion fehlt', 428, aktuell=v)
        return v, int(basis)
    def _mischbar(s, objekt, basis, v, liste):
        """Zwei Geraete zugleich: geht, wenn die neuen Befehle nichts betreffen, was seit der Basis geaendert wurde"""
        if not 1 <= basis < v or v - basis > 200: return None
        neu = s.modell(objekt, v); d = vergleich(s.modell(objekt, basis), neu); fremd = {q['guid'] for k in ('geaendert', 'geloescht') for q in d[k] if q.get('was') != ['lang'] and not (q['klasse'] == 'IfcSpace' and q.get('was') == ['psets'])}; raeume = {x.Name for x in neu.f.by_type('IfcSpace') if x.GlobalId in fremd}
        def worte(x):
            if isinstance(x, dict):
                for w in x.values(): yield from worte(w)
            elif isinstance(x, (list, tuple)):
                for w in x: yield from worte(w)
            elif isinstance(x, str): yield x
        if any(w in fremd or w in raeume or w.split('-')[0] in raeume for w in worte(liste)): return None
        return sorted({e['wer'] for e in s.verlauf(objekt) if e['version'] > basis})
    def _weiter(s, objekt, v, m):
        """Geaendertes Modell gleich weiterverwenden, statt es neu zu lesen"""
        with s._mg:
            while len(s._modelle) >= 2: s._modelle.pop(next(iter(s._modelle)))
            s._modelle[(objekt, v)] = m
    def befehle(s, objekt, basis, liste, wer=None, was=None, nur_pruefen=False, mischen=False):
        """Alles oder nichts"""
        with s.sperre(objekt):
            v, b = s._basis(objekt, basis)
            if not liste: raise Fehler('Keine Befehle')
            mit = s._mischbar(objekt, b, v, liste) if mischen and b != v else None
            if b != v and mit is None: raise Fehler(f'Das Modell ist inzwischen bei Version {v}, deine Änderung beruht auf {b}', 409, aktuell=v)
            m = s.modell(objekt, v, frisch=True); alt = s.modell(objekt, v); m._formen = dict(alt._formen); m._gr = dict(getattr(alt, '_gr', {})); m._vn, m._um = dict(getattr(alt, '_vn', {})), dict(getattr(alt, '_um', {})); erg = []; vor = [] if nur_pruefen else None
            for i, q in enumerate(liste):
                try:
                    erg.append(m.befehl(q))
                    if nur_pruefen: vor.append(dict(nr=i + 1, ok=True, einbau=m.einbau(m.f.by_guid(erg[-1])) if q['befehl'].startswith(('einbau_a', 'leitung')) else None))
                except Fehler as e:
                    m._warte = []
                    if not nur_pruefen: e.daten['befehl_nr'] = i + 1; raise
                    vor.append(dict(nr=i + 1, ok=False, fehler=str(e), **{k: w for k, w in e.daten.items() if k == 'moeglich'}))
            if nur_pruefen: return dict(version=v, gespeichert=False, vorschau=vor)
            m.boden_nachfuehren()
            e = s._schreiben(objekt, m, v + 1, wer, was or ', '.join(sorted({q['befehl'] for q in liste})), dict(befehle=len(liste)), geprueft=all(q['befehl'] == 'netz_lage' for q in liste))      # nur Lage im Netzplan: am Bau aendert sich nichts
            s._weiter(objekt, v + 1, m); return dict(e, ergebnis=erg, **(dict(gemischt=mit) if mit is not None else {}))
    def teilmodell(s, objekt, daten, name=None, guid=None, nur=None, lage=None, quelle=None, wer=None):
        """Zweite IFC-Datei neben das Haus legen (name) oder ein Teilmodell durch eine neue Fassung ersetzen (guid)"""
        import ifc_analyse, math
        with s.sperre(objekt):
            v = s.aktuell(objekt); daten, fotos, _ = s._auspacken(daten); f, tat = ifc_analyse.lesen(daten); q = Modell(ifc=f); m = s.modell(objekt, v, frisch=True); alt = s.modell(objekt, v)
            fremd = {re.sub(r'#\d+', '#', b) for b in q.pruefen()}; q.vorrechnen(); T = np.eye(4); l = lage or {}; w = math.radians(zahl(l.get('drehung') or 0, 'drehung', -360, 360)); T[:2, :2] = [[math.cos(w), -math.sin(w)], [math.sin(w), math.cos(w)]]; T[:3, 3] = [zahl(l.get(k) or 0, k, -1e4, 1e4) for k in ('dx', 'dy', 'dz')]
            P = [PL.get_local_placement(e.ObjectPlacement)[:2, 3] for e in f.by_type('IfcElement') if e.ObjectPlacement]
            if P and not l:                                                      # Landeskoordinaten: Mitte auf das Haus legen
                c = np.median(np.array(P), axis=0)
                if math.hypot(*c) > 1000: h = np.median(np.array([PL.get_local_placement(e.ObjectPlacement)[:2, 3] for e in m.f.by_type('IfcElement') if e.ObjectPlacement] or [[0, 0]]), axis=0); T[:2, 3] = h - c; tat.append('Lage in Landeskoordinaten: Mitte auf das Haus gelegt')
            if guid: g = m._modell(guid); m._leeren(g, kabel=False) if g is not None else None; m._pset(g, 'Strom_Teilmodell', dict(Quelle=str(quelle or '')[:200])) if g is not None else None
            else: g = m.hole(m.modell_anlegen(dict(name=name or 'Teilmodell', quelle=quelle)))
            if g is None: raise Fehler('Das Haus selbst lässt sich hier nicht ersetzen. Dafür gibt es „IFC laden“.')
            r = m.teil_einlesen(q, g, nur=set(nur) if nur else None, T=T); da = {e.GlobalId for e in m.f.by_type('IfcObjectDefinition')}
            m._alleweg([e.GlobalId for e in m.f.by_type('IfcFlowSegment') if any(x and x not in da for x in m._kabelpsets(e)[:2])]); n = g.Name; gg = g.GlobalId
            m = Modell(daten=m.f.to_string()); m._formen = {k: x for k, x in alt._formen.items() if k in da and k not in {o.GlobalId for t in m._tm() if t.GlobalId == gg for o in m._tminhalt(t)}}; m.alt_befunde = s._befunde(objekt) | fremd
            z = sum(r['zahl'].values()); e = s._schreiben(objekt, m, v + 1, wer, f'Teilmodell „{n}“ {"ersetzt" if guid else "geladen"}: {z} Bauteile'); s._beigaben(objekt, fotos, None); s._weiter(objekt, v + 1, m)
            return dict(e, guid=gg, zahl=r['zahl'], ohne_form=r['ohne_form'], schritte=tat)
    def importieren(s, objekt, daten, basis, wer=None, nur_pruefen=False):
        """Extern geaenderte Datei zurueckspielen. Nur wenn seit der Basis niemand anders gespeichert hat, sonst Konfliktliste."""
        with s.sperre(objekt):
            v, b = s._basis(objekt, basis); import ifc_analyse; daten, fotos, an = s._auspacken(daten); neu, tat = ifc_analyse.aufbereiten(daten); s._bereit(neu); alt = s.modell(objekt, b); d = vergleich(alt, neu)
            anz = {k: len(x) for k, x in d.items()}
            if b != v:
                hier = vergleich(alt, s.modell(objekt, v)); g = lambda x: {q['guid'] for l in x.values() for q in l}
                raise Fehler(f'Seit Version {b} gab es weitere Änderungen (aktuell {v})', 409, aktuell=v, von_aussen=d, inzwischen=hier, konflikte=sorted(g(d) & g(hier)))
            if nur_pruefen: return dict(version=v, aenderungen=d, gespeichert=False)
            if not any(anz.values()): return dict(version=v, aenderungen=d, gespeichert=False)
            e = s._schreiben(objekt, neu, v + 1, wer, 'Import', anz); s._beigaben(objekt, fotos, an); s._weiter(objekt, v + 1, neu); return dict(e, aenderungen=d, gespeichert=True, schritte=tat)
