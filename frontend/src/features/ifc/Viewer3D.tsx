// STROM182_IFC_VIEWER: Bedienoberflaeche des IFC-Viewers (Baum, Darstellung, Schnitte, Messen, Begehen, Blickwinkel).
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import StromIcon from '../../components/StromIcon'
import Wuerfel from './Wuerfel' // STROM189_WUERFEL
import { ANSICHT, Szene, type Darstellung, type Kamera, type Messung, type Schnitt, type Treffer, type Werkzeug } from './Szene'
import { hinweistext, ansichten as ladeAnsichten, ansichtenSpeichern, BAUFARBE, GEWERK, gemerkt, KATEGORIE, klasseName, m2, merken, modellVon, SEITE, stelleFinden, type Kategorie, type Punkt, type Aenderungen, type Ansicht, type Koerper, type Punkt3, type Sicht, type Stelle } from './api'

type Props = {
  sicht: Sicht; aktiv: boolean; auswahl: string[]; setAuswahl: (g: string[]) => void; vergleich: { von: number; d: Aenderungen } | null; onVergleichEnde: () => void
  onStelle: (s: Stelle) => void; onFehler: (t: string) => void; zeigGuid: { guid: string[]; nr: number } | null; rechts: React.ReactNode; rechtsAuf: () => void; onSzene: (s: Szene | null) => void; still: boolean; onPunkt: (p: { lage: Punkt3; guid?: string; kamera: Kamera }) => void; onMarke: (g: string) => void; zeigPunkt: { p: Punkt; nr: number } | null; zurWand: (c: string) => void; zumPlan: (g: string) => void
  bauvergleich: { neu: Set<string>; weg: Set<string> } | null; blass: Set<string>; luft: { guid: string; a: Punkt3; b: Punkt3; farbe: string }[]      // STROM185
}
type BaumArt = 'geschoss' | 'klasse' | 'raum' | 'gewerk' | 'modell'
type Farbe = 'material' | 'klasse' | 'geschoss' | 'gewerk' | 'herkunft' | 'modell' | 'vergleich'
type Knoten = { id: string; name: string; guids: string[]; kinder?: Knoten[]; blatt?: boolean; info?: string }

const PALETTE = ['#4e79a7', '#f28e2b', '#59a14f', '#b07aa1', '#e15759', '#76b7b2', '#edc948', '#9c755f', '#ff9da7', '#6b7280', '#2f6f4f', '#8c6bb1', '#c2410c', '#0e7490', '#a16207', '#be185d']
const HERKUNFT: Record<string, string> = { 'mit Annahme': '#f59e0b', gemessen: '#16a34a', foto: '#0ea5e9', plan: '#6366f1', vermutet: '#ef4444', Aufmaß: '#94a3b8' }
const herkunftVon = (k: Koerper) => k.annahme ? 'mit Annahme' : k.herkunft && k.herkunft in HERKUNFT ? k.herkunft : k.herkunft?.includes('vermutet') ? 'vermutet' : 'Aufmaß'
const ACHSEN: { n: Punkt3; name: string; kurz: string }[] = [{ n: [0, 0, 1], name: 'waagrecht (Höhe)', kurz: 'Höhe' }, { n: [1, 0, 0], name: 'quer (Ost–West)', kurz: 'Ost–West' }, { n: [0, 1, 0], name: 'längs (Nord–Süd)', kurz: 'Nord–Süd' }]
const achsName = (n: Punkt3) => Math.abs(n[2]) > 0.99 ? 'Höhe' : Math.abs(n[0]) > 0.99 ? 'Ost–West' : Math.abs(n[1]) > 0.99 ? 'Nord–Süd' : 'schräg'
const WERKZEUGE: { id: Werkzeug; name: string; hilfe: string }[] = [
  { id: 'abstand', name: 'Abstand', hilfe: 'Zwei Punkte anklicken. Rot = Ecke, orange = Kante, grün = Fläche.' }, { id: 'laser', name: 'Lichtes Maß', hilfe: 'Eine Fläche anklicken: Gemessen wird senkrecht bis zur gegenüberliegenden Fläche, wie mit dem Laser.' },
  { id: 'winkel', name: 'Winkel', hilfe: 'Drei Punkte anklicken, der zweite ist der Scheitel.' }, { id: 'flaeche', name: 'Fläche', hilfe: 'Eine Fläche anklicken.' }]

function baum(a: Sicht, art: BaumArt): Knoten[] {
  const blatt = (k: Koerper): Knoten => ({ id: k.guid, name: k.name || klasseName(k.klasse), guids: [k.guid], blatt: true })
  const nach = (l: Koerper[], f: (k: Koerper) => string) => { const m = new Map<string, Koerper[]>(); for (const k of l) { const s = f(k); m.set(s, [...(m.get(s) ?? []), k]) } return m }
  const gruppe = (id: string, name: string, l: Koerper[], kinder?: Knoten[]): Knoten => ({ id, name, guids: l.map((k) => k.guid), kinder: kinder ?? l.map(blatt).sort((x, y) => x.name.localeCompare(y.name, 'de', { numeric: true })) })
  const klassen = (vor: string, l: Koerper[]) => [...nach(l, (k) => klasseName(k.klasse))].sort((x, y) => x[0].localeCompare(y[0], 'de')).map(([n, q]) => gruppe(`${vor}/${n}`, n, q))
  const g = [...a.geschosse].reverse()
  if (art === 'klasse') return klassen('k', a.koerper)
  if (art === 'modell') return a.modelle.map((m) => { const l = a.koerper.filter((k) => k.klasse !== 'IfcSpace' && modellVon(a, k.guid) === m.guid); return gruppe(`m/${m.guid}`, m.name, l, klassen(m.guid, l)) })
  if (art === 'gewerk') {
    const kreise = a.stromkreise.map((s) => gruppe(`kr/${s.guid}`, `Stromkreis ${s.name}`, a.koerper.filter((k) => s.bauteile.includes(k.guid))))
    return [...a.gewerke.map((w) => gruppe(`w/${w.guid}`, w.name, a.koerper.filter((k) => k.gruppen.includes(w.guid)))), ...kreise]
  }
  if (art === 'raum') {
    const raumVon = new Map(a.einbauten.map((e) => [e.guid, String(e.eigenschaften.Raum ?? '')]))
    return g.map((s) => { const rs = a.raeume.filter((r) => r.geschoss === s.name); const l = a.koerper.filter((k) => k.geschoss === s.name && (k.klasse === 'IfcSpace' || k.einbau))
      return gruppe(`g/${s.name}`, s.name, l, rs.map((r) => { const e = a.koerper.filter((k) => raumVon.get(k.guid) === r.code); const rk = a.koerper.filter((k) => k.guid === r.guid); return { ...gruppe(`r/${r.guid}`, `${r.code} ${r.name}`, [...rk, ...e], [...rk, ...e].map(blatt)), info: `${m2(r.flaeche, 2)} m²` } })) })
  }
  return g.map((s) => { const l = a.koerper.filter((k) => k.geschoss === s.name); return { ...gruppe(`g/${s.name}`, s.name, l, klassen(s.name, l)), info: `${s.okff >= 0 ? '+' : ''}${m2(s.okff)}` } })
}

export default function Viewer3D(p: Props) {
  const { sicht, auswahl, setAuswahl } = p
  const halter = useRef<HTMLDivElement>(null); const szene = useRef<Szene | null>(null); const wuerfel = useRef<HTMLDivElement>(null); const erst = useRef(true)
  const [ausfall, setAusfall] = useState(''); const [verborgen, setVerborgen] = useState<Set<string>>(new Set()); const [isoliert, setIsoliert] = useState<Set<string> | null>(null); const [geschosse, setGeschosse] = useState<string[] | null>(null)
  const [raeumeAn, setRaeumeAn] = useState(false); const [namen, setNamen] = useState(false); const [darst, setDarst] = useState<Darstellung>('schattiert'); const [farbe, setFarbe] = useState<Farbe>('material'); const [explosion, setExplosion] = useState(0)
  const [schnitte, setSchnitte] = useState<Schnitt[]>([]); const [deckel, setDeckel] = useState(true); const [werkzeug, setWerkzeug] = useState<Werkzeug>('auswahl'); const [messungen, setMessungen] = useState<Messung[]>([]); const [fang, setFang] = useState(true)
  const [hinweis, setHinweis] = useState(''); const [ortho, setOrtho] = useState(gemerkt('3d-parallel') === '1'); const huelle = useRef<HTMLDivElement>(null); const [geht, setGeht] = useState(false); const [menue, setMenue] = useState<'' | 'darstellung' | 'schnitt' | 'messen' | 'blick' | 'hilfe' | 'filter'>(''); const [aus, setAus] = useState<Set<string>>(() => new Set((gemerkt('kategorien-aus') ?? 'raeume').split(',').filter(Boolean))); const [kontext, setKontext] = useState<{ t: Treffer | null; x: number; y: number } | null>(null); const [nadeln, setNadeln] = useState(true); const [regel, setRegel] = useState<{ feld: string; wert: string }>({ feld: '', wert: '' }); const karte = useRef<SVGGElement>(null); const [karteAn, setKarteAn] = useState(false); const [reiter, setReiter] = useState<'kat' | 'baum'>('kat')
  const [baumAn, setBaumAn] = useState(() => window.innerWidth > 820 && gemerkt('baum') !== '0'); const [art, setArt] = useState<BaumArt>('geschoss'); const [suche, setSuche] = useState(''); const [offen, setOffen] = useState<Set<string>>(new Set()); const [blicke, setBlicke] = useState<Ansicht[]>([])
  const nach = useRef(p); nach.current = p; const wahlRef = useRef(auswahl); wahlRef.current = auswahl; const wz = useRef(werkzeug); wz.current = werkzeug
  const teil = useMemo(() => new Map(sicht.koerper.map((k) => [k.guid, k])), [sicht])
  const einbauName = useMemo(() => new Map(sicht.einbauten.map((e) => [e.guid, e])), [sicht])

  const sichtbar = useCallback((k: Koerper) => {
    if (geschosse && k.geschoss && !geschosse.includes(k.geschoss)) return false
    if (k.klasse === 'Raumname') return !isoliert || isoliert.has(k.guid)
    if (isoliert) return isoliert.has(k.guid) && !verborgen.has(k.guid)
    if (k.klasse === 'IfcSpace' && !raeumeAn && !auswahl.includes(k.guid)) return false
    if (k.klasse !== 'IfcSpace' && aus.has(k.kat) && !auswahl.includes(k.guid)) return false
    return !verborgen.has(k.guid)
  }, [geschosse, isoliert, verborgen, raeumeAn, auswahl, aus])
  const kategorie = (k: Kategorie, an: boolean) => { if (k === 'raeume') setRaeumeAn(an); if (k === 'punkte') setNadeln(an); setAus((v) => { const n = new Set(v); if (an) n.delete(k); else n.add(k); merken('kategorien-aus', [...n].join(',')); return n }) }
  const nurKat = (l: Kategorie[]) => { const n = new Set(KATEGORIE.map(([k]) => k as string).filter((k) => !l.includes(k as Kategorie))); setAus(n); merken('kategorien-aus', [...n].join(',')); setRaeumeAn(l.includes('raeume')); setNadeln(l.includes('punkte')) }
  const zahlen = useMemo(() => { const m = new Map<string, number>(); for (const k of sicht.koerper) m.set(k.kat, (m.get(k.kat) ?? 0) + 1); m.set('punkte', sicht.punkte.filter((q) => q.status !== 'erledigt').length); return m }, [sicht])

  const legende = useMemo(() => {
    const l = new Map<string, string>(); const setze = (f: (k: Koerper) => string | null) => { for (const k of sicht.koerper) { if (k.klasse === 'IfcSpace') continue; const n = f(k); if (n && !l.has(n)) l.set(n, PALETTE[l.size % PALETTE.length]) } }
    if (farbe === 'klasse') setze((k) => klasseName(k.klasse)); else if (farbe === 'geschoss') setze((k) => k.geschoss); else if (farbe === 'modell') sicht.modelle.forEach((m) => l.set(m.name, m.farbe))
    else if (farbe === 'gewerk') { for (const w of sicht.gewerke) if (sicht.koerper.some((k) => k.gruppen.includes(w.guid))) l.set(w.name, GEWERK[w.kuerzel] ?? '#111827') } else if (farbe === 'herkunft') { for (const k of sicht.koerper) if (k.klasse !== 'IfcSpace') l.set(herkunftVon(k), HERKUNFT[herkunftVon(k)]) } else if (farbe === 'vergleich') { l.set('neu', '#16a34a'); l.set('geändert', '#f59e0b') }
    return l
  }, [farbe, sicht])
  const farbeVon = useCallback((k: Koerper): string | null => {
    if (p.bauvergleich) return p.bauvergleich.neu.has(k.guid) ? BAUFARBE.neu : p.bauvergleich.weg.has(k.guid) ? BAUFARBE.weg : BAUFARBE.da      // STROM186
    if (farbe === 'material') return null
    if (farbe === 'vergleich') { const d = p.vergleich?.d; return d?.neu.some((x) => x.guid === k.guid) ? '#16a34a' : d?.geaendert.some((x) => x.guid === k.guid) ? '#f59e0b' : '#dfe3e8' }
    if (k.klasse === 'IfcSpace') return '#cbd5e1'
    if (farbe === 'gewerk') { const w = sicht.gewerke.find((g) => k.gruppen.includes(g.guid)); return w ? GEWERK[w.kuerzel] ?? '#111827' : '#e5e7eb' }
    if (farbe === 'modell') return sicht.modelle.find((m) => m.guid === modellVon(sicht, k.guid))?.farbe ?? '#e5e7eb'
    return legende.get(farbe === 'klasse' ? klasseName(k.klasse) : farbe === 'geschoss' ? k.geschoss ?? '' : herkunftVon(k)) ?? '#e5e7eb'
  }, [farbe, legende, sicht, p.vergleich, p.bauvergleich])

  useEffect(() => {
    if (!halter.current) return
    let s: Szene
    const setzen = (t: Treffer) => { const a = nach.current.sicht; const st = stelleFinden(a.raeume, t.punkt[0], t.punkt[1], t.punkt[2], null, [-t.normale[0], -t.normale[1]], 0.1); if (st) nach.current.onStelle(st); else setHinweis('Bitte eine Wand in einem Raum anklicken.') }
    try {
      s = new Szene(halter.current, {
        auswahl: (g, mehr) => { const a = wahlRef.current; nach.current.setAuswahl(!g ? (mehr ? a : []) : mehr ? (a.includes(g) ? a.filter((x) => x !== g) : [...a, g]) : [g]) },
        doppel: (g) => s.einpassen([g]), messungen: setMessungen, hinweis: setHinweis, schnitte: (q) => { setSchnitte(q); if (wz.current === 'schnittflaeche') setWerkzeug('auswahl') }, setzen, gehen: setGeht, kontext: (t, x, y) => { const b = halter.current!.getBoundingClientRect(); setKontext({ t, x: x - b.left, y: y - b.top }) }, marke: (g) => nach.current.onMarke(g),
      })
    } catch { setAusfall('Dieser Browser stellt kein WebGL bereit. Grundriss, Wandansicht und Listen funktionieren trotzdem.'); return }
    s.onKamera = (q, pos) => { karte.current?.setAttribute('transform', `translate(${pos.x} ${pos.y}) rotate(${Math.atan2(2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z)) * 180 / Math.PI})`); if (!wuerfel.current) return; const { x, y, z, w } = q.clone().invert(); wuerfel.current.style.transform = matrix(x, y, z, w); huelle.current?.classList.toggle('gerade', s.gerade()) }
    szene.current = s; (window as unknown as { stromIfcSzene?: Szene }).stromIfcSzene = s
    nach.current.onSzene(s); return () => { nach.current.onSzene(null); s.zerstoeren(); szene.current = null }
  }, [])
  useEffect(() => { const s = szene.current; if (!s) return; s.laden(sicht); if (erst.current) { erst.current = false; if (!nach.current.still) s.ansicht('iso') } }, [sicht])
  useEffect(() => { ladeAnsichten(sicht.objekt).then(setBlicke, () => undefined) }, [sicht.objekt])
  useEffect(() => {
    const o = new Map(sicht.geschosse.map((g, i) => [g.name, i * explosion]))
    szene.current?.setzeAnzeige({ sichtbar, versatz: (g) => (g ? o.get(g) ?? 0 : 0), darstellung: darst, farbe: farbeVon, raumnamen: namen, deckel, fang })
  }, [sichtbar, darst, farbeVon, namen, deckel, fang, explosion, sicht])
  useEffect(() => { szene.current?.setzeBlass(p.blass) }, [p.blass, sicht]); useEffect(() => { szene.current?.setzeLuftlinien(p.luft) }, [p.luft])
  useEffect(() => { szene.current?.setzeAuswahl(auswahl); setKontext(null) }, [auswahl])
  useEffect(() => { szene.current?.setzeMarken(nadeln ? sicht.punkte.filter((q) => q.lage && q.status !== 'erledigt' && (!geschosse || !q.geschoss || geschosse.includes(q.geschoss))).map((q) => ({ guid: q.guid, ort: q.lage!, text: q.titel, art: q.art })) : []) }, [sicht, nadeln, geschosse])
  useEffect(() => { const z = p.zeigPunkt?.p; if (!z?.lage) return; setNadeln(true); setIsoliert(null); setGeschosse(null); window.setTimeout(() => { const s = szene.current; if (!s) return; const k = z.kamera as Kamera | null; if (k?.p) { setOrtho(k.ortho); s.setzeKamera(k) } else if (z.bezug) { if (s.verdeckt([z.bezug])) setDarst('transparent'); s.einpassen([z.bezug]) } else { if (s.verdeckt([], z.lage!)) setDarst('transparent'); const n = s.kamera(); s.setzeKamera({ ...n, p: [z.lage![0] + (n.p[0] - n.z[0]) * 0.4, z.lage![1] + (n.p[1] - n.z[1]) * 0.4, z.lage![2] + (n.p[2] - n.z[2]) * 0.4], z: z.lage! }) } }, 60) }, [p.zeigPunkt?.nr])
  useEffect(() => { szene.current?.schnitteSetzen(schnitte) }, [schnitte, sicht])
  useEffect(() => { szene.current?.setzeWerkzeug(werkzeug); const w = WERKZEUGE.find((q) => q.id === werkzeug); setHinweis(w?.hilfe ?? (werkzeug === 'schnittflaeche' ? 'Eine Fläche anklicken: Der Schnitt liegt parallel dazu.' : werkzeug === 'setzen' ? 'Die Stelle an der Wand anklicken, an der etwas sitzt.' : '')) }, [werkzeug])
  useEffect(() => { szene.current?.orthogonal(ortho) }, [ortho]); useEffect(() => { szene.current?.setzeRand(baumAn && (halter.current?.clientWidth ?? 0) > 700 ? 270 : 0) }, [baumAn, p.aktiv])
  useEffect(() => { if (!p.aktiv) szene.current?.gehenEnde() }, [p.aktiv])
  useEffect(() => { if (p.vergleich) setFarbe('vergleich'); else setFarbe((f) => (f === 'vergleich' ? 'material' : f)) }, [p.vergleich])
  useEffect(() => { if (!p.zeigGuid) return; const z = p.zeigGuid.guid; setIsoliert(null); setGeschosse(null); setVerborgen((v) => new Set([...v].filter((g) => !z.includes(g)))); setAus((v) => { const n = new Set(v); for (const g of z) { const k = teil.get(g)?.kat; if (k) n.delete(k) } return n }); if (z.some((g) => einbauName.has(g))) setDarst('transparent'); window.setTimeout(() => { if (szene.current?.verdeckt(z)) setDarst('transparent'); szene.current?.einpassen(z) }, 30) }, [p.zeigGuid?.nr])

  const ausblenden = (g: string[]) => { if (!g.length) return; setVerborgen((v) => new Set([...v, ...g])); setAuswahl(auswahl.filter((x) => !g.includes(x))) }
  const einblenden = (g: string[]) => { setVerborgen((v) => { const n = new Set(v); g.forEach((x) => n.delete(x)); return n }); if (g.some((x) => teil.get(x)?.klasse === 'IfcSpace')) setRaeumeAn(true) }
  const isolieren = (g: string[]) => { if (g.length) { setIsoliert(new Set(g)); setGeschosse(null) } }
  const allesZeigen = () => { setAus(new Set(['raeume'])); merken('kategorien-aus', 'raeume'); setVerborgen(new Set()); setIsoliert(null); setGeschosse(null) }
  const schnittDazu = (n0: Punkt3) => { const n = n0[2] ? n0 : szene.current!.zuMir(n0); const b = szene.current!.grenzen(); const c = [(b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, (b.min.z + b.max.z) / 2]; const g = geschosse?.length === 1 ? sicht.geschosse.find((x) => x.name === geschosse[0]) : null; setSchnitte((s) => [...s, { id: szene.current!.neueId(), n, pos: Math.round((n[2] ? (g ? g.okff + 1 : Math.min(c[2], 3.8)) : n[0] * c[0] + n[1] * c[1]) * 100) / 100, aktiv: true }]) }
  const boxUm = () => { const b = szene.current!.grenzen(auswahl.length ? auswahl : undefined); const r = 0.25; const f = (n: Punkt3, pos: number): Schnitt => ({ id: szene.current!.neueId(), n, pos: Math.round(pos * 100) / 100, aktiv: true, gruppe: 'box' }); setSchnitte([f([1, 0, 0], b.max.x + r), f([-1, 0, 0], -(b.min.x - r)), f([0, 1, 0], b.max.y + r), f([0, -1, 0], -(b.min.y - r)), f([0, 0, 1], b.max.z + r), f([0, 0, -1], -(b.min.z - r))]) }
  const geschossSchnitt = (g: string) => { const s = sicht.geschosse.find((x) => x.name === g)!; setGeschosse(null); setIsoliert(null); setExplosion(0); setSchnitte([{ id: szene.current!.neueId(), n: [0, 0, 1], pos: Math.round((s.okff + 1) * 1000) / 1000, aktiv: true }, { id: szene.current!.neueId(), n: [0, 0, -1], pos: Math.round(-(s.okff - 0.05) * 1000) / 1000, aktiv: true }]); setOrtho(true); window.setTimeout(() => szene.current?.ansicht('oben'), 40) }
  const ganzZurueck = () => { allesZeigen(); setSchnitte([]); setRaeumeAn(false); setNamen(false); setDarst('schattiert'); setFarbe('material'); setExplosion(0); setOrtho(false); setWerkzeug('auswahl'); szene.current?.messungLoeschen(); setAuswahl([]); p.onVergleichEnde(); window.setTimeout(() => szene.current?.ansicht('iso'), 40) }
  const seite = (x: number, y: number) => { const n = sicht.nord; const a = x * n[0] + y * n[1]; const o = x * n[1] - y * n[0]; return SEITE[Math.abs(a) > 0.5 ? (a > 0 ? 'N' : 'S') : o > 0 ? 'O' : 'W'].toUpperCase() }
  const projektion = (an: boolean) => { merken('3d-parallel', an ? '1' : '0'); setOrtho(an) }
  const foto = () => { const a = document.createElement('a'); a.href = szene.current!.foto(); a.download = `Hausmodell_v${sicht.version}.png`; a.click() }
  const gehen = () => { setMenue(''); if (geht) { szene.current?.gehenEnde(); return } const g = auswahl[0]; const e = g ? einbauName.get(g) : undefined; const r = sicht.raeume.find((x) => x.guid === g) ?? sicht.raeume.find((x) => x.code === e?.eigenschaften.Raum) ?? [...sicht.raeume].filter((x) => Math.abs(x.z0) < 0.5).sort((a, b) => b.flaeche - a.flaeche)[0] ?? sicht.raeume[0]; szene.current?.gehen(r) }
  const blickSpeichern = () => { const name = window.prompt('Name für diesen Blickwinkel', `Blick ${blicke.length + 1}`)?.trim(); if (!name || !szene.current) return; const n: Ansicht = { name: name.slice(0, 60), kamera: szene.current.kamera(), schnitte, verborgen: [...verborgen], geschosse, darstellung: darst, farbe: farbe === 'vergleich' ? 'material' : farbe, raeume: raeumeAn, kategorien: [...aus] }; const l = [...blicke.filter((b) => b.name !== n.name), n]; ansichtenSpeichern(sicht.objekt, l).then(setBlicke, (e: Error) => p.onFehler(e.message)) }
  const blickZeigen = (b: Ansicht) => { setSchnitte(b.schnitte as Schnitt[]); setVerborgen(new Set(b.verborgen)); setIsoliert(null); setGeschosse(b.geschosse); setDarst(b.darstellung as Darstellung); setFarbe(b.farbe as Farbe); setRaeumeAn(b.raeume); if (b.kategorien) setAus(new Set(b.kategorien)); setOrtho(b.kamera.ortho); window.setTimeout(() => szene.current?.setzeKamera(b.kamera as Kamera), 40) }

  useEffect(() => {
    const t = (e: KeyboardEvent) => {
      if (!p.aktiv || e.ctrlKey || e.metaKey || e.altKey || (e.target as HTMLElement)?.closest?.('input,textarea,select,[role=dialog]')) return
      if (e.key === 'Escape') { if (geht) szene.current?.gehenEnde(); else if (menue) setMenue(''); else if (werkzeug !== 'auswahl') setWerkzeug('auswahl'); else if (auswahl.length) setAuswahl([]); else setIsoliert(null); return }
      if (geht) return
      const k = e.key.toLowerCase(); const f: Record<string, () => void> = { f: () => szene.current?.einpassen(auswahl), h: () => (e.shiftKey ? allesZeigen() : ausblenden(auswahl)), i: () => isolieren(auswahl), m: () => setWerkzeug(werkzeug === 'abstand' ? 'auswahl' : 'abstand'), l: () => setWerkzeug('laser'), o: () => projektion(!ortho), x: () => setDarst((v) => (v === 'transparent' ? 'schattiert' : 'transparent')), b: () => gehen(), '0': () => szene.current?.ansicht('iso'), '1': () => szene.current?.ansicht('oben'), '2': () => szene.current?.ansicht('sued'), '3': () => szene.current?.ansicht('nord'), '4': () => szene.current?.ansicht('ost'), '5': () => szene.current?.ansicht('west') }
      if (f[k]) { e.preventDefault(); f[k]() }
    }
    window.addEventListener('keydown', t); return () => window.removeEventListener('keydown', t)
  })

  const knoten = useMemo(() => baum(sicht, art), [sicht, art])
  const gefiltert = useMemo(() => {
    const q = suche.trim().toLowerCase(); if (!q) return knoten
    const passt = (g: string) => { const k = teil.get(g); const e = einbauName.get(g); return [k?.name, k && klasseName(k.klasse), k?.klasse, k?.geschoss, k?.herkunft, k?.annahme && 'annahme', e?.stromkreis, ...Object.values(e?.eigenschaften ?? {})].some((x) => String(x ?? '').toLowerCase().includes(q)) || g.toLowerCase() === q }
    const f = (n: Knoten): Knoten | null => { if (n.blatt) return passt(n.id) ? n : null; const k = (n.kinder ?? []).map(f).filter((x): x is Knoten => Boolean(x)); return k.length ? { ...n, kinder: k, guids: k.flatMap((x) => x.guids) } : null }
    return knoten.map(f).filter((x): x is Knoten => Boolean(x))
  }, [knoten, suche, teil, einbauName])
  const trefferzahl = suche.trim() ? new Set(gefiltert.flatMap((k) => k.guids)).size : 0
  useEffect(() => { if (!auswahl.length || suche) return; const pfad: string[] = []; const f = (n: Knoten): boolean => { if (n.blatt) return n.id === auswahl[auswahl.length - 1]; if (!n.guids.includes(auswahl[auswahl.length - 1])) return false; pfad.push(n.id); return (n.kinder ?? []).some(f) }; knoten.some(f); setOffen((o) => (pfad.every((x) => o.has(x)) ? o : new Set([...o, ...pfad]))); window.setTimeout(() => document.querySelector('.ifc-baum .gewaehlt')?.scrollIntoView({ block: 'nearest' }), 60) }, [auswahl, knoten])

  const zeile = (n: Knoten, tiefe: number): React.ReactNode => {
    const auf = Boolean(suche.trim()) || offen.has(n.id); const zu = n.guids.length > 0 && n.guids.every((g) => { const k = teil.get(g); return k && !sichtbar(k) }); const gew = n.blatt && auswahl.includes(n.id)
    return (
      <li key={n.id} role="treeitem" aria-expanded={n.blatt ? undefined : auf} aria-selected={gew}>
        <div className={`ifc-zeile${gew ? ' gewaehlt' : ''}${zu ? ' aus' : ''}`} style={{ paddingLeft: 6 + tiefe * 14 }}>
          {n.blatt ? <span className="ifc-luecke" /> : <button type="button" className="ifc-pfeil" title={auf ? 'Zuklappen' : 'Aufklappen'} aria-label={auf ? 'Zuklappen' : 'Aufklappen'} onClick={() => setOffen((o) => { const q = new Set(o); if (q.has(n.id)) q.delete(n.id); else q.add(n.id); return q })}><StromIcon name={auf ? 'chevron-down' : 'chevron-right'} size={14} /></button>}
          <button type="button" className="ifc-name" title={n.blatt ? `${n.name} – Doppelklick zeigt es groß` : `${n.guids.length} Bauteile auswählen`} onClick={(e) => { if (n.blatt) setAuswahl(e.ctrlKey || e.metaKey || e.shiftKey ? (gew ? auswahl.filter((x) => x !== n.id) : [...auswahl, n.id]) : [n.id]); else setAuswahl(n.guids) }} onDoubleClick={() => { if (zu) einblenden(n.guids); szene.current?.einpassen(n.guids) }}>{n.name}</button>
          <small>{n.info ?? (n.blatt ? '' : n.guids.length)}</small>
          <button type="button" className="ifc-mini" title={zu ? 'Einblenden' : 'Ausblenden'} aria-label={`${n.name} ${zu ? 'einblenden' : 'ausblenden'}`} onClick={() => { if (zu) { if (isoliert) setIsoliert(new Set([...isoliert, ...n.guids])); einblenden(n.guids) } else ausblenden(n.guids) }}><StromIcon name={zu ? 'eye-off' : 'eye'} size={15} /></button>
          <button type="button" className="ifc-mini" title="Nur das zeigen" aria-label={`Nur ${n.name} zeigen`} onClick={() => isolieren(n.guids)}><StromIcon name="target" size={15} /></button>
        </div>
        {!n.blatt && auf && <ul role="group">{(n.kinder ?? []).map((k) => zeile(k, tiefe + 1))}</ul>}
      </li>
    )
  }
  const knopf = (id: typeof menue, icon: string, text: string, an = false) => <button type="button" className={menue === id || an ? 'an' : ''} aria-expanded={menue === id} title={MENUEHILFE[id] ?? text} onClick={() => setMenue(menue === id ? '' : id)}><StromIcon name={icon} size={18} /><span>{text}</span></button>
  const wahlliste = <T extends string>(wert: T, setze: (v: T) => void, l: [T, string][]) => <div className="ifc-wahl">{l.map(([v, n]) => <button type="button" key={v} className={wert === v ? 'an' : ''} aria-pressed={wert === v} onClick={() => setze(v)}>{n}</button>)}</div>
  const haken = (an: boolean, setze: (v: boolean) => void, t: string) => <label className="ifc-haken"><input type="checkbox" checked={an} onChange={(e) => setze(e.target.checked)} />{t}</label>
  const grenze = (s: Schnitt): [number, number] => { const b = szene.current?.grenzen(); if (!b) return [-10, 15]; const e = [b.min.x, b.min.y, b.min.z].map((v, i) => [v * s.n[i], [b.max.x, b.max.y, b.max.z][i] * s.n[i]]); return [Math.floor(e.reduce((q, x) => q + Math.min(...x), 0) * 10) / 10 - 0.3, Math.ceil(e.reduce((q, x) => q + Math.max(...x), 0) * 10) / 10 + 0.3] }

  return (
    <div className={`ifc-3d${baumAn ? '' : ' ohne-baum'}`}>
      <div className="ifc-leiste" role="toolbar" aria-label="3D-Werkzeuge">
        <button type="button" className={baumAn ? 'an' : ''} aria-pressed={baumAn} title="Bauteile als Liste: suchen, auswählen, ein- und ausblenden" onClick={() => { merken('baum', baumAn ? '0' : '1'); setBaumAn(!baumAn) }}><StromIcon name="layers-all" size={18} /><span>Baum</span></button>
        <i />
        <button type="button" title="Alles einpassen, mit Auswahl: darauf zoomen (F)" onClick={() => szene.current?.einpassen(auswahl)}><StromIcon name="fit" size={18} /><span>Einpassen</span></button>
        {knopf('blick', 'rotate-view', 'Blick')}
        <button type="button" className={geht ? 'an' : ''} aria-pressed={geht} title="Durch das Haus gehen (B)" onClick={gehen}><StromIcon name="stair-up" size={18} /><span>Begehen</span></button>
        <button type="button" className={karteAn ? 'an' : ''} title="Übersichtskarte mit Standort" aria-label="Übersichtskarte" onClick={() => setKarteAn(!karteAn)}><StromIcon name="blueprint" size={18} /></button>
        <i />
        {knopf('darstellung', 'walls-transparent', 'Darstellung')}
        {knopf('filter', 'select-all', 'Filter')}
        {knopf('schnitt', 'cutout', 'Schnitt', schnitte.some((s) => s.aktiv))}
        {knopf('messen', 'measure', 'Messen', werkzeug !== 'auswahl' && werkzeug !== 'setzen' && werkzeug !== 'schnittflaeche')}
        <i />
        <button type="button" className={werkzeug === 'setzen' ? 'an' : ''} aria-pressed={werkzeug === 'setzen'} title="Einbau an einer Wand setzen" onClick={() => setWerkzeug(werkzeug === 'setzen' ? 'auswahl' : 'setzen')}><StromIcon name="electrical-socket" size={18} /><span>Einbau setzen</span></button>
        <button type="button" title="Bild speichern" aria-label="Bild speichern" onClick={foto}><StromIcon name="view-2d3d" size={18} /></button>
        <button type="button" title="Alles zurücksetzen" aria-label="Alles zurücksetzen" onClick={ganzZurueck}><StromIcon name="reset-camera" size={18} /></button>
        <button type="button" className={menue === 'hilfe' ? 'an' : ''} aria-label="Tastenkürzel" title="Bedienung und Tasten" onClick={() => setMenue(menue === 'hilfe' ? '' : 'hilfe')}>?</button>
      </div>
      {baumAn && <aside className="ifc-baum" aria-label="Objektbaum">
        {wahlliste(reiter, setReiter, [['kat', 'Kategorien'], ['baum', 'Bauteile']])}
        {reiter === 'kat' && <><ul className="kat-liste">{KATEGORIE.filter(([k]) => zahlen.get(k)).map(([k, n, f]) => { const an = k === 'raeume' ? raeumeAn : k === 'punkte' ? nadeln : !aus.has(k); return <li key={k} className={an ? '' : 'aus'}><label><input type="checkbox" checked={an} onChange={(e) => kategorie(k, e.target.checked)} /><i style={{ background: f }} />{n}</label><small>{zahlen.get(k)}</small><button type="button" className="ifc-mini" title={`Nur ${n} zeigen`} aria-label={`Nur ${n} zeigen`} onClick={() => nurKat([k])}><StromIcon name="target" size={15} /></button></li> })}</ul>
          <h4>Schnellwahl</h4><div className="ifc-wahl kat-schnell"><button type="button" onClick={allesZeigen}>Alles</button><button type="button" onClick={() => nurKat(['waende', 'decken', 'treppen', 'tueren', 'fenster', 'tragwerk', 'dach'])}>Nur Gebäude</button><button type="button" onClick={() => { nurKat(['waende', 'treppen', 'tueren', 'fenster', 'objekte', 'auslaesse', 'verteiler', 'leitungen', 'punkte']); setDarst('transparent') }}>Technik im Haus</button><button type="button" onClick={() => nurKat(['objekte', 'auslaesse', 'verteiler', 'leitungen'])}>Nur Technik</button><button type="button" onClick={() => nurKat(['waende', 'decken', 'treppen', 'tueren', 'fenster', 'tragwerk', 'objekte'])}>Ohne Dach</button></div>
          <h4>Leitungen nach Gewerk</h4><div className="ifc-wahl kat-schnell">{sicht.gewerke.filter((w) => sicht.koerper.some((k) => k.gruppen.includes(w.guid))).map((w) => <button type="button" key={w.guid} onClick={() => { const g = sicht.koerper.filter((k) => k.gruppen.includes(w.guid)).map((k) => k.guid); setAuswahl(g); setAus((v) => { const n = new Set(v); g.forEach((x) => n.delete(teil.get(x)?.kat ?? '')); return n }) }}><i style={{ background: GEWERK[w.kuerzel] }} />{w.name}</button>)}{!sicht.gewerke.some((w) => sicht.koerper.some((k) => k.gruppen.includes(w.guid))) && <small>Noch keine.</small>}</div></>}
        {reiter === 'baum' && <><div className="ifc-suche"><input type="search" value={suche} placeholder="Suchen: Name, Art, Raum, Kreis …" aria-label="Bauteile suchen" onChange={(e) => setSuche(e.target.value)} /></div>
        {suche.trim() !== '' && <div className="ifc-fund"><span>{trefferzahl} Treffer</span>{trefferzahl > 0 && <><button type="button" onClick={() => setAuswahl([...new Set(gefiltert.flatMap((k) => k.guids))])}>auswählen</button><button type="button" onClick={() => isolieren(gefiltert.flatMap((k) => k.guids))}>nur diese</button></>}</div>}
        {wahlliste(art, setArt, [['geschoss', 'Geschoss'], ['klasse', 'Art'], ['raum', 'Raum'], ['gewerk', 'Gewerk'], ...(sicht.modelle.length > 1 ? [['modell', 'Modell'] as [BaumArt, string]] : [])])}
        <ul role="tree" aria-label="Bauteile">{gefiltert.map((k) => zeile(k, 0))}</ul>
        {gefiltert.length === 0 && <p className="ifc-leer">Nichts gefunden.</p>}</>}
        {(verborgen.size > 0 || isoliert || geschosse) && <button type="button" className="ifc-alles" onClick={allesZeigen}>Alles wieder zeigen</button>}
      </aside>}
      <div className="ifc-buehne" ref={halter} onPointerDownCapture={(e) => { if (kontext && !(e.target as Element).closest('.ifc-kontext')) setKontext(null) }}>
        {ausfall && <div className="ifc-ausfall">{ausfall}</div>}
        <div className="ifc-geschosse" role="group" aria-label="Geschosse">
          <button type="button" className={!geschosse ? 'an' : ''} onClick={() => setGeschosse(null)}>Alle</button>
          {[...sicht.geschosse].reverse().map((g) => <button type="button" key={g.guid} className={geschosse?.includes(g.name) ? 'an' : ''} title={`${g.name} – mit Umschalt mehrere`} onClick={(e) => setGeschosse(e.shiftKey && geschosse ? (geschosse.includes(g.name) ? geschosse.filter((x) => x !== g.name) : [...geschosse, g.name]) : geschosse?.length === 1 && geschosse[0] === g.name ? null : [g.name])}>{g.kurz}</button>)}
        </div>
        <Wuerfel szene={szene} dreher={wuerfel} huelle={huelle} namen={{ oben: 'OBEN', unten: 'UNTEN', nord: seite(0, -1), sued: seite(0, 1), ost: seite(-1, 0), west: seite(1, 0) }} ortho={ortho} setOrtho={projektion} geht={geht} onMenue={() => setMenue('blick')} />
        {menue && <div className="ifc-menue">
          <button type="button" className="ifc-zu" title="Schließen (Esc)" aria-label="Schließen" onClick={() => setMenue('')}><StromIcon name="close" size={16} /></button>
          {menue === 'darstellung' && <><h4>Flächen</h4>{wahlliste(darst, setDarst, [['schattiert', 'Schattiert'], ['flaechen', 'Ohne Kanten'], ['transparent', 'Durchsichtig'], ['weiss', 'Weißmodell'], ['draht', 'Drahtmodell']])}
            <h4>Farben nach</h4>{wahlliste(farbe, setFarbe, [['material', 'Material'], ['klasse', 'Art'], ['geschoss', 'Geschoss'], ['gewerk', 'Gewerk'], ['modell', 'Teilmodell'], ['herkunft', 'Sicherheit der Angabe'], ...(p.vergleich ? [['vergleich', `Änderungen seit V${p.vergleich.von}`] as [Farbe, string]] : [])])}
            {haken(raeumeAn, setRaeumeAn, 'Räume als Körper')}{haken(namen, setNamen, 'Raumnamen und Flächen')}
            <label className="ifc-regler">Geschosse auseinanderziehen<input type="range" min={0} max={4} step={0.1} value={explosion} onChange={(e) => setExplosion(Number(e.target.value))} /></label></>}
          {menue === 'schnitt' && <><h4>Schnittebene hinzufügen</h4><div className="ifc-wahl">{ACHSEN.map((a) => <button type="button" key={a.kurz} title={a.name} onClick={() => schnittDazu(a.n)}>{a.kurz}</button>)}<button type="button" className={werkzeug === 'schnittflaeche' ? 'an' : ''} onClick={() => setWerkzeug('schnittflaeche')}>an Fläche</button><button type="button" onClick={boxUm}>{auswahl.length ? 'Box um Auswahl' : 'Box um alles'}</button></div>
            <h4>Geschoss aufschneiden</h4><div className="ifc-wahl">{[...sicht.geschosse].reverse().map((g) => <button type="button" key={g.guid} onClick={() => geschossSchnitt(g.name)}>{g.kurz}</button>)}</div>
            {schnitte.map((s) => { const [a, b] = grenze(s); const setze = (q: Partial<Schnitt>) => setSchnitte((l) => l.map((x) => (x.id === s.id ? { ...x, ...q } : x))); const v = s.n[0] + s.n[1] + s.n[2] < 0 ? -1 : 1; return <div className="ifc-schnitt" key={s.id}><div><label><input type="checkbox" checked={s.aktiv} onChange={(e) => setze({ aktiv: e.target.checked })} />{achsName(s.n)}</label><Zahlfeld wert={s.pos * v} setze={(z) => setze({ pos: z * v })} /><button type="button" className="ifc-mini" title="Andere Seite zeigen" onClick={() => setze({ n: s.n.map((x) => -x + 0) as Punkt3, pos: -s.pos })}><StromIcon name="mirror" size={16} /></button><button type="button" className="ifc-mini" title="Schnitt entfernen" onClick={() => setSchnitte((l) => l.filter((x) => x.id !== s.id))}><StromIcon name="trash" size={16} /></button></div><input type="range" aria-label={`Lage ${achsName(s.n)}`} min={a} max={b} step={0.01} value={s.pos} onChange={(e) => setze({ pos: Number(e.target.value) })} /></div> })}
            {schnitte.length > 0 && <>{haken(deckel, setDeckel, 'Schnittflächen füllen')}<button type="button" className="ifc-alles" onClick={() => setSchnitte([])}>Alle Schnitte entfernen</button><p className="ifc-klein">Die blauen Pfeile im Modell lassen sich ziehen.</p></>}</>}
          {menue === 'messen' && <><h4>Messen</h4><div className="ifc-wahl">{WERKZEUGE.map((w) => <button type="button" key={w.id} className={werkzeug === w.id ? 'an' : ''} aria-pressed={werkzeug === w.id} onClick={() => setWerkzeug(werkzeug === w.id ? 'auswahl' : w.id)}>{w.name}</button>)}</div>{haken(fang, setFang, 'Auf Ecken und Kanten einrasten')}
            {messungen.length > 0 && <ul className="ifc-messungen">{messungen.map((m) => <li key={m.id}><span><b>{m.art}</b> {m.text}</span><button type="button" className="ifc-mini" title="Messung löschen" aria-label="Messung löschen" onClick={() => szene.current?.messungLoeschen(m.id)}><StromIcon name="trash" size={15} /></button></li>)}</ul>}
            {messungen.length > 0 && <button type="button" className="ifc-alles" onClick={() => szene.current?.messungLoeschen()}>Alle Messungen löschen</button>}</>}
          {menue === 'filter' && <Filter sicht={sicht} regel={regel} setRegel={setRegel} waehle={setAuswahl} isoliere={isolieren} />}
          {menue === 'blick' && <><h4>Standardansichten</h4><div className="ifc-wahl">{([['iso', 'Schräg von Süden'], ['iso2', 'Schräg von Norden'], ['oben', 'Oben'], ['sued', ''], ['nord', ''], ['ost', ''], ['west', '']] as const).filter(([k]) => k in ANSICHT).map(([k, t0]) => [k, t0 || (([w]) => w[0] + w.slice(1).toLowerCase())([seite(...({ sued: [0, 1], nord: [0, -1], ost: [-1, 0], west: [1, 0] } as Record<string, [number, number]>)[k] ?? [0, 1])])] as const).map(([k, t]) => <button type="button" key={k} onClick={() => szene.current?.ansicht(k)}>{t}</button>)}</div>
            {haken(ortho, projektion, 'Parallelprojektion (ohne Fluchtpunkt)')}
            <h4>Gemerkte Blickwinkel</h4>{blicke.length === 0 && <p className="ifc-klein">Noch keine. Kamera, Schnitte und Ausblendungen werden zusammen gemerkt.</p>}
            <ul className="ifc-messungen">{blicke.map((b) => <li key={b.name}><button type="button" className="ifc-name" onClick={() => blickZeigen(b)}>{b.name}</button><button type="button" className="ifc-mini" title={`${b.name} löschen`} aria-label={`${b.name} löschen`} onClick={() => { if (window.confirm(`Blickwinkel „${b.name}“ löschen?`)) ansichtenSpeichern(sicht.objekt, blicke.filter((x) => x !== b)).then(setBlicke, (e: Error) => p.onFehler(e.message)) }}><StromIcon name="trash" size={15} /></button></li>)}</ul>
            <button type="button" className="ifc-alles" onClick={blickSpeichern}>Diesen Blick merken</button></>}
          {menue === 'hilfe' && <><h4>Bedienung</h4><dl className="ifc-tasten"><dt>Ziehen</dt><dd>drehen (ein Finger)</dd><dt>Rechte Taste, Umschalt</dt><dd>verschieben (zwei Finger)</dd><dt>Mausrad</dt><dd>zoomen zum Zeiger</dd><dt>Klick, Strg+Klick</dt><dd>auswählen, mehrere</dd><dt>Doppelklick</dt><dd>darauf zoomen</dd><dt>F</dt><dd>einpassen</dd><dt>0 bis 5</dt><dd>schräg, oben, Süd, Nord, Ost, West</dd><dt>H, Umschalt+H</dt><dd>ausblenden, alles zeigen</dd><dt>I</dt><dd>nur Auswahl zeigen</dd><dt>X</dt><dd>durchsichtig</dd><dt>O</dt><dd>Perspektive an, aus</dd><dt>Würfel</dt><dd>Fläche, Kante oder Ecke anklicken, ziehen dreht, Pfeile drehen um 90°</dd><dt>M, L</dt><dd>Abstand, lichtes Maß</dd><dt>B</dt><dd>begehen</dd><dt>Rechtsklick</dt><dd>Menü zum Bauteil</dd><dt>Esc</dt><dd>abbrechen</dd></dl></>}
        </div>}
        {farbe !== 'material' && legende.size > 0 && <div className="ifc-legende">{[...legende].map(([n, f]) => <span key={n}><i style={{ background: f }} />{n}</span>)}{farbe === 'vergleich' && <button type="button" onClick={p.onVergleichEnde}>Vergleich beenden</button>}</div>}
        {!baumAn && !hinweis && (verborgen.size > 0 || isoliert) && <button type="button" className="ifc-chip" onClick={allesZeigen}>Alles wieder zeigen</button>}
        {hinweis && <div className="ifc-hinweis" role="status">{hinweistext(hinweis)}</div>}
        {karteAn && <Karte sicht={sicht} zeiger={karte} geschoss={geschosse?.[0] ?? sicht.geschosse.find((g) => Math.abs(g.okff) < 0.3)?.name ?? sicht.geschosse[0]?.name ?? ''} />}
        {kontext && <div className="ifc-kontext" style={{ left: Math.min(kontext.x, (halter.current?.clientWidth ?? 400) - 230), top: Math.min(kontext.y, (halter.current?.clientHeight ?? 400) - 300) }} role="menu" onPointerLeave={(e) => { if (e.pointerType === 'mouse') setKontext(null) }}>{(() => { const t = kontext.t; const k = t ? teil.get(t.guid) : undefined; const zu = (f: () => void) => () => { setKontext(null); f() }; const st = t ? stelleFinden(sicht.raeume, t.punkt[0], t.punkt[1], t.punkt[2], null, [-t.normale[0], -t.normale[1]], 0.15) : null
          return <>{k && <b>{k.name || klasseName(k.klasse)}</b>}{t && <><button type="button" onClick={zu(() => { setAuswahl([t.guid]); p.rechtsAuf() })}>Eigenschaften</button><button type="button" onClick={zu(() => szene.current?.einpassen([t.guid]))}>Darauf zoomen</button><button type="button" onClick={zu(() => isolieren([t.guid]))}>Nur das zeigen</button><button type="button" onClick={zu(() => ausblenden([t.guid]))}>Ausblenden</button>{k && <button type="button" onClick={zu(() => { const l = sicht.koerper.filter((x) => x.klasse === k.klasse && x.kat === k.kat); setAuswahl(l.map((x) => x.guid)) })}>Alle „{klasseName(k.klasse)}“ auswählen</button>}{k && <button type="button" onClick={zu(() => kategorie(k.kat, false))}>{KATEGORIE.find(([x]) => x === k.kat)?.[1]} ausblenden</button>}<button type="button" onClick={zu(() => { const n = V3(t.normale); setSchnitte((s) => [...s, { id: szene.current!.neueId(), n: n.map((x) => -x + 0) as Punkt3, pos: -(n[0] * t.punkt[0] + n[1] * t.punkt[1] + n[2] * t.punkt[2]) + 0.02, aktiv: true }]) })}>Hier schneiden</button>{st && <button type="button" onClick={zu(() => p.zurWand(st.wand.code))}>Wand {st.wand.code} öffnen</button>}{k?.geschoss && <button type="button" onClick={zu(() => { setAuswahl([t.guid]); p.zumPlan(k.geschoss!) })}>Im Blueprint zeigen</button>}<button type="button" onClick={zu(() => p.onPunkt({ lage: t.punkt.map((x, i) => Math.round((x + t.normale[i] * 0.02) * 1000) / 1000) as Punkt3, guid: t.guid, kamera: szene.current!.kamera() }))}>Offenen Punkt setzen</button></>}<button type="button" onClick={zu(allesZeigen)}>Alles zeigen</button></> })()}</div>}
        {geht && <div className="ifc-gehen" aria-label="Begehen">{([['arrowup', '▲', 'vor'], ['q', '↶', 'links drehen'], ['s', '▼', 'zurück'], ['e', '↷', 'rechts drehen']] as const).map(([k, t, n]) => <button type="button" key={k} aria-label={n} className={`g-${n.split(' ')[0]}`} onPointerDown={(e) => { e.currentTarget.setPointerCapture(e.pointerId); szene.current?.gehTaste(k, true) }} onPointerUp={() => szene.current?.gehTaste(k, false)} onPointerCancel={() => szene.current?.gehTaste(k, false)}>{t}</button>)}<button type="button" className="g-hoch" onClick={() => szene.current?.etage(1)}>Etage +</button><button type="button" className="g-runter" onClick={() => szene.current?.etage(-1)}>Etage −</button><button type="button" className="g-ende" onClick={() => szene.current?.gehenEnde()}>Beenden</button></div>}
        {auswahl.length > 0 && !geht && <div className="ifc-auswahl"><b>{auswahl.length === 1 ? teil.get(auswahl[0])?.name ?? '1 Bauteil' : `${auswahl.length} Bauteile`}</b><button type="button" onClick={() => szene.current?.einpassen(auswahl)}>Zoomen</button><button type="button" onClick={() => isolieren(auswahl)}>Nur das</button><button type="button" onClick={() => ausblenden(auswahl)}>Ausblenden</button><button type="button" onClick={p.rechtsAuf}>Eigenschaften</button></div>}
      </div>
      {p.rechts}
    </div>
  )
}

function Zahlfeld({ wert, setze }: { wert: number; setze: (v: number) => void }) {
  const [t, setT] = useState<string | null>(null)
  return <input className="ifc-zahl" inputMode="decimal" aria-label="Lage in Metern" value={t ?? m2(wert)} onFocus={() => setT(m2(wert).replace('−', '-'))} onChange={(e) => setT(e.target.value)} onBlur={() => { const v = Number((t ?? '').replace(',', '.')); if (t !== null && t.trim() !== '' && Number.isFinite(v)) setze(v); setT(null) }} onKeyDown={(e) => { if (e.key === 'Enter') e.currentTarget.blur() }} />
}
const MENUEHILFE: Record<string, string> = {'blick': 'Standardansichten, Parallelprojektion und gemerkte Blickwinkel', 'darstellung': 'Flächen, Farben, Raumnamen, Geschosse auseinanderziehen', 'filter': 'Bauteile nach Eigenschaften finden', 'schnitt': 'Haus aufschneiden: Ebenen, Geschosse, Box', 'messen': 'Abstände, lichte Maße, Winkel und Flächen messen (M)'}
/** Drehung der Kamera als CSS-Matrix; CSS: y nach unten */
function matrix(x: number, y: number, z: number, w: number) {
  const a = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]].map((r) => r.map((v) => Number(v.toFixed(5))))
  return `matrix3d(${a[0][0]},${-a[1][0]},${a[2][0]},0,${a[0][1]},${-a[1][1]},${a[2][1]},0,${a[0][2]},${-a[1][2]},${a[2][2]},0,0,0,0,1)`
}

const V3 = (v: Punkt3): Punkt3 => v
/** Bauteile nach einer Eigenschaft finden */
function Filter({ sicht, regel, setRegel, waehle, isoliere }: { sicht: Sicht; regel: { feld: string; wert: string }; setRegel: (r: { feld: string; wert: string }) => void; waehle: (g: string[]) => void; isoliere: (g: string[]) => void }) {
  const daten = useMemo(() => { const eb = new Map(sicht.einbauten.map((e) => [e.guid, e])); const wt = new Map(sicht.waende.map((w) => [w.guid, w])); const ob = new Map(sicht.objekte.map((o) => [o.guid, o])); return sicht.koerper.map((k) => { const e = eb.get(k.guid); const w = wt.get(k.guid); const o = ob.get(k.guid); const v: Record<string, string> = { Kategorie: KATEGORIE.find(([x]) => x === k.kat)?.[1] ?? k.kat, Klasse: k.klasse, Geschoss: k.geschoss ?? '', Herkunft: k.herkunft ?? '', Annahme: k.annahme ? 'ja' : 'nein' }; if (w) { v['Wanddicke (cm)'] = m2(w.dicke * 100, 1); v.Außenwand = w.aussen.length ? 'ja' : 'nein' } if (e) { v.Raum = String(e.eigenschaften.Raum ?? ''); v.Montage = String(e.eigenschaften.Montage ?? ''); v.Stromkreis = e.stromkreis ?? 'offen' } if (o) v.Objektart = o.kategorie; return { g: k.guid, v } }) }, [sicht])
  const felder = [...new Set(daten.flatMap((d) => Object.keys(d.v)))]; const feld = regel.feld || felder[0]; const m = new Map<string, string[]>(); for (const d of daten) if (d.v[feld]) m.set(d.v[feld], [...(m.get(d.v[feld]) ?? []), d.g])
  return <><h4>Nach Eigenschaft filtern</h4><label className="ifc-feld">Eigenschaft<select value={feld} onChange={(e) => setRegel({ feld: e.target.value, wert: '' })}>{felder.map((f) => <option key={f}>{f}</option>)}</select></label><ul className="ifc-messungen">{[...m].sort((a, b) => b[1].length - a[1].length).map(([w, g]) => <li key={w}><button type="button" className="ifc-name" onClick={() => waehle(g)}>{w}</button><small>{g.length}</small><button type="button" className="ifc-mini" title="Nur diese zeigen" aria-label={`Nur ${w} zeigen`} onClick={() => isoliere(g)}><StromIcon name="target" size={15} /></button></li>)}</ul></>
}
/** Uebersichtskarte: Raeume eines Geschosses und die Kamera als Pfeil */
function Karte({ sicht, geschoss, zeiger }: { sicht: Sicht; geschoss: string; zeiger: React.Ref<SVGGElement> }) {
  const r = sicht.raeume.filter((x) => x.geschoss === geschoss); const w = sicht.waende.filter((x) => x.geschoss === geschoss); const l = [...r, ...w].flatMap((x) => x.umriss); if (!l.length) return null
  const x0 = Math.min(...l.map((q) => q[0])) - 1.5; const x1 = Math.max(...l.map((q) => q[0])) + 1.5; const y0 = Math.min(...l.map((q) => q[1])) - 1.5; const y1 = Math.max(...l.map((q) => q[1])) + 1.5
  return <div className="ifc-karte2" aria-label={`Übersicht ${geschoss}`}><svg viewBox={`${x0} ${-y1} ${x1 - x0} ${y1 - y0}`}><g transform="scale(1 -1)">{r.map((x) => <path key={x.guid} d={`M${x.umriss.map((q) => q.join(' ')).join('L')}Z`} fill="#fffdf6" />)}{w.map((x) => <path key={x.guid} d={`M${x.umriss.map((q) => q.join(' ')).join('L')}Z`} fill="#64748b" />)}<g ref={zeiger}><path d="M0 .75L.45 -.5L0 -.2L-.45 -.5Z" fill="#ea580c" stroke="#fff" strokeWidth=".08" /></g></g></svg><small>{geschoss}</small></div>
}
