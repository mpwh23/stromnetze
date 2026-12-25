// STROM186_DREIDATEI: 3D-Datei waehlen, ansehen, ausrichten und als Objekt uebergeben.
import { useEffect, useRef, useState } from 'react'
import { KATEGORIEN } from './katalog'
import { FINGER, m2, zahl, type Definition } from './api'
import type { Einheit, Form, Rohform, Stufe } from './dreidatei'

const werkzeug = () => import('./dreidatei')
export default function DreiDatei({ fertig, onZu }: { fertig: (d: Definition) => void; onZu: () => void }) {
  const [roh, setRoh] = useState<Rohform | null>(null); const [ein, setEin] = useState<Einheit>('m'); const [stufe, setStufe] = useState<Stufe>('mittel'); const [form, setForm] = useState<Form | null>(null); const [f, setF] = useState(''); const [l, setL] = useState(''); const [name, setName] = useState(''); const [kat, setKat] = useState('moebel'); const [unten, setUnten] = useState('0'); const [m, setM] = useState<[string, string, string]>(['', '', '']); const [fest, setFest] = useState(true); const nr = useRef(0)
  const waehle = async (d: File[]) => { if (!d.length) return; setF(''); setL('Datei wird gelesen …'); try { const r = await (await werkzeug()).lesen(d); setRoh(r); setEin(r.einheit); setName(r.name.charAt(0).toUpperCase() + r.name.slice(1)) } catch (e) { setF((e as Error).message) } finally { setL('') } }
  useEffect(() => { if (!roh) return; const n = nr.current += 1; setL('Form wird vorbereitet …'); const t = window.setTimeout(() => { void werkzeug().then((w) => w.machen(roh, ein, stufe)).then((x) => { if (n !== nr.current) return; setF(''); setForm(x); setM(x.mass.map((v) => m2(v)) as [string, string, string]) }, (e: Error) => { if (n === nr.current) { setF(e.message); setForm(null) } }).finally(() => { if (n === nr.current) setL('') }) }, 30); return () => window.clearTimeout(t) }, [roh, ein, stufe])
  const mass = (i: number, t: string) => { const v = zahl(t); const n = [...m] as typeof m; n[i] = t; if (fest && v && form) form.mass.forEach((q, k) => { if (k !== i) n[k] = m2(q * v / form.mass[i]) }); setM(n) }
  const drehen = async (was: 'kippen' | 'drehen') => { const w = await werkzeug(); setRoh((r) => (r ? w.gedreht(r, was) : r)) }
  const los = () => { const [b, t, h] = m.map(zahl); const u = zahl(unten.replace('−', '-')); if (!form || !b || !t || !h || u === null || !name.trim()) { setF('Bitte Name und alle Maße in Metern angeben.'); return } fertig({ name: name.trim(), kategorie: kat, breite: b, tiefe: t, hoehe: h, unterkante: u, netze: form.netze, farbe: form.netze[0]?.farbe ?? '#c9ced6' }) }
  return <aside className="ifc-eigen dd" aria-label="3D-Datei laden"><header><h3>3D-Datei laden</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={onZu}>×</button></header>
    {!roh && <><p>Möbel und Geräte als 3D-Modell, zum Beispiel vom Hersteller, aus einer Modellsammlung oder aus Blender.</p><p className="ifc-klein">Formate: GLB, glTF, OBJ und STL. Bei glTF und OBJ die zugehörigen Dateien (.bin, .mtl, Bilder) gleich mit auswählen.</p></>}
    <label className={`knopf${roh ? ' leise' : ''}${l ? ' aus' : ''}`} onDragOver={(e) => e.preventDefault()} onDrop={(e) => { e.preventDefault(); void waehle([...e.dataTransfer.files]) }}>{l || (roh ? 'Andere Datei' : 'Datei wählen')}<input type="file" multiple hidden {...(FINGER ? {} : { accept: '.glb,.gltf,.obj,.stl,.mtl,.bin,.png,.jpg,.jpeg,.webp' })} onChange={(e) => { const d = [...(e.target.files ?? [])]; e.target.value = ''; void waehle(d) }} /></label>
    {f && <p className="ifc-fehl" role="alert">{f}</p>}
    {roh && <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); los() }}>{form && <Vorschau form={form} mass={m.map((x, i) => zahl(x) || form.mass[i]) as [number, number, number]} />}
      <div className="ifc-knoepfe"><button type="button" className="leise" onClick={() => void drehen('drehen')}>Drehen 90°</button><button type="button" className="leise" onClick={() => void drehen('kippen')}>Kippen 90°</button></div>
      <label className="ifc-feld">Name<input value={name} maxLength={80} onChange={(e) => setName(e.target.value)} /></label>
      <div className="ifc-paar"><label className="ifc-feld">Art<select value={kat} onChange={(e) => setKat(e.target.value)}>{Object.entries(KATEGORIEN).map(([k, n]) => <option key={k} value={k}>{n}</option>)}</select></label><label className="ifc-feld">Maße in der Datei<select value={ein} onChange={(e) => setEin(e.target.value as Einheit)}><option value="m">Meter</option><option value="cm">Zentimeter</option><option value="mm">Millimeter</option><option value="zoll">Zoll</option></select></label></div>
      <div className="bt-drei">{(['Breite (m)', 'Tiefe (m)', 'Höhe (m)'] as const).map((t, i) => <label className="ifc-feld" key={t}>{t}<input inputMode="decimal" value={m[i]} onChange={(e) => mass(i, e.target.value)} /></label>)}</div>
      <label className="ifc-haken"><input type="checkbox" checked={fest} onChange={(e) => setFest(e.target.checked)} />Proportionen beibehalten</label>
      <div className="ifc-paar"><label className="ifc-feld">Unterkante über Boden (m)<input inputMode="decimal" value={unten} onChange={(e) => setUnten(e.target.value)} /></label><label className="ifc-feld">Genauigkeit<select value={stufe} onChange={(e) => setStufe(e.target.value as Stufe)}><option value="fein">Fein</option><option value="mittel">Mittel</option><option value="grob">Grob, schnell</option></select></label></div>
      {form && <p className="ifc-klein">{form.dreiecke.toLocaleString('de-DE')} Dreiecke{form.dreiecke < roh.dreiecke * 0.97 ? `, vereinfacht aus ${roh.dreiecke.toLocaleString('de-DE')}` : ''}{form.netze.length > 1 ? ` · ${form.netze.length} Farben` : ''}. Muster und Bilder werden zu Flächenfarben. Anschlüsse lassen sich nach dem Platzieren ergänzen.</p>}
      <div className="ifc-knoepfe"><button type="submit" disabled={!form || Boolean(l)}>Weiter zum Platzieren</button></div></form>}
  </aside>
}

/** Kleine Ansicht ohne WebGL: Dreiecke nach Tiefe sortiert, mit dem Finger drehbar */
function Vorschau({ form, mass }: { form: Form; mass: [number, number, number] }) {
  const c = useRef<HTMLCanvasElement>(null); const [w, setW] = useState<[number, number]>([0.6, 0.45]); const zug = useRef<{ x: number; y: number; w: [number, number] } | null>(null)
  useEffect(() => {
    const k = c.current; if (!k) return; const dpr = Math.min(window.devicePixelRatio || 1, 2); const B = k.clientWidth || 260; const H = 190; k.width = B * dpr; k.height = H * dpr; const x = k.getContext('2d')!; x.setTransform(dpr, 0, 0, dpr, 0, 0); x.clearRect(0, 0, B, H)
    const f = mass.map((q, i) => q / form.mass[i] / 1000); const [ca, sa, ce, se] = [Math.cos(w[0]), Math.sin(w[0]), Math.cos(w[1]), Math.sin(w[1])]; const R = Math.hypot(...mass) / 2; const s = Math.min(B, H) / 2 / R * 0.95
    const P = (a: number, b: number, z: number): [number, number, number] => { const X = a * f[0]; const Y = b * f[1]; const Z = z * f[2] - mass[2] / 2; const u = X * ca + Y * sa; const v = -X * sa + Y * ca; return [B / 2 + u * s, H / 2 - (Z * ce + v * se) * s, v * ce - Z * se] }
    const L: { t: number; q: number[]; h: number; c: number[]; d: number }[] = []
    for (const n of form.netze) { const rgb = [1, 3, 5].map((i) => parseInt((n.farbe ?? '#c9ced6').slice(i, i + 2), 16)); const V: [number, number, number][] = []; for (let i = 0; i < n.v.length; i += 3) V.push(P(n.v[i], n.v[i + 1], n.v[i + 2])); for (let i = 0; i < n.f.length; i += 3) { const [a, b, d] = [V[n.f[i]], V[n.f[i + 1]], V[n.f[i + 2]]]; const e = [b[0] - a[0], b[1] - a[1], (b[2] - a[2]) * s]; const g = [d[0] - a[0], d[1] - a[1], (d[2] - a[2]) * s]; const m = [e[1] * g[2] - e[2] * g[1], e[2] * g[0] - e[0] * g[2], e[0] * g[1] - e[1] * g[0]]; const l = Math.hypot(...m) || 1; L.push({ t: a[2] + b[2] + d[2], q: [a[0], a[1], b[0], b[1], d[0], d[1]], h: 0.5 + 0.5 * Math.min(1, Math.abs(m[2] * 0.6 + m[1] * 0.55 + m[0] * 0.25) / l), c: rgb, d: n.durchsichtig ?? 0 }) } }
    L.sort((a, b) => b.t - a.t); x.lineWidth = 0.6; x.lineJoin = 'round'
    for (const t of L) { const r = `rgba(${t.c.map((q) => Math.round(q * t.h)).join(',')},${1 - t.d})`; x.fillStyle = r; x.strokeStyle = r; x.beginPath(); x.moveTo(t.q[0], t.q[1]); x.lineTo(t.q[2], t.q[3]); x.lineTo(t.q[4], t.q[5]); x.closePath(); x.fill(); if (!t.d) x.stroke() }
    const v = P(0, -form.mass[1] * 500 - 60 / f[1] / 1000 * mass[1], 0); x.fillStyle = '#c2410c'; x.font = '600 11px system-ui'; x.textAlign = 'center'; x.fillText('vorne', v[0], Math.min(v[1] + 12, H - 4))
  }, [form, w, mass.join()])
  return <canvas ref={c} className="dd-bild" title="Ziehen dreht die Ansicht" onPointerDown={(e) => { zug.current = { x: e.clientX, y: e.clientY, w }; e.currentTarget.setPointerCapture(e.pointerId) }} onPointerMove={(e) => { const z = zug.current; if (z) setW([z.w[0] - (e.clientX - z.x) / 90, Math.min(Math.max(z.w[1] + (e.clientY - z.y) / 120, -0.4), 1.5)]) }} onPointerUp={() => { zug.current = null }} onPointerCancel={() => { zug.current = null }} />
}
