import { useRef, useState } from 'react'
import type { Szene } from './Szene'
import type { Punkt3 } from './api'

// STROM189_WUERFEL: Navigationswuerfel nach dem Vorbild von Fusion. Flaechen, Kanten, Ecken, Pfeile fuer 90 Grad, Rollen, Ausgangsansicht, Projektion.
type Flaeche = 'oben' | 'unten' | 'nord' | 'sued' | 'ost' | 'west'
/** Achsen jeder Flaeche im Modell: nach rechts, nach unten, nach aussen (passend zu den Matrizen in ifc.css) */
export const FLAECHEN: Record<Flaeche, [Punkt3, Punkt3, Punkt3]> = {
  oben: [[1, 0, 0], [0, -1, 0], [0, 0, 1]], unten: [[1, 0, 0], [0, 1, 0], [0, 0, -1]], sued: [[-1, 0, 0], [0, 0, -1], [0, 1, 0]],
  nord: [[1, 0, 0], [0, 0, -1], [0, -1, 0]], west: [[0, 1, 0], [0, 0, -1], [1, 0, 0]], ost: [[0, -1, 0], [0, 0, -1], [-1, 0, 0]],
}
/** Blickrichtung eines Feldes: Mitte, Kante (zwei Flaechen) oder Ecke (drei Flaechen) */
export const feldrichtung = (f: Flaeche, x: number, y: number): Punkt3 => { const [r, u, n] = FLAECHEN[f]; return [0, 1, 2].map((i) => n[i] + x * r[i] + y * u[i] + 0) as Punkt3 }
const RAND = ([-1, 0, 1] as const).flatMap((y) => ([-1, 0, 1] as const).map((x) => [x, y] as const)).filter(([x, y]) => x || y)
const DREH = [['hoch', 'nach oben'], ['runter', 'nach unten'], ['links', 'nach links'], ['rechts', 'nach rechts']] as const

export default function Wuerfel({ szene, dreher, huelle, namen, ortho, setOrtho, geht, onMenue }: { szene: React.RefObject<Szene | null>; dreher: React.Ref<HTMLDivElement>; huelle: React.Ref<HTMLDivElement>; namen: Record<Flaeche, string>; ortho: boolean; setOrtho: (v: boolean) => void; geht: boolean; onMenue: () => void }) {
  const [ueber, setUeber] = useState(''); const zug = useRef<{ x: number; y: number; gezogen: boolean } | null>(null); const war = useRef(false)
  const wort = (d: Punkt3) => (Object.keys(FLAECHEN) as Flaeche[]).filter((f) => FLAECHEN[f][2].some((v, i) => v !== 0 && v === d[i])).map((f) => namen[f][0] + namen[f].slice(1).toLowerCase()).join(', ')
  const klick = (f: () => void) => () => { if (war.current) { war.current = false; return } f() }
  const feld = (f: Flaeche, x: number, y: number) => {
    const d = feldrichtung(f, x, y); const k = d.join(); const rand = Boolean(x || y)
    return <button type="button" key={k} data-richtung={k} tabIndex={rand ? -1 : 0} className={`${rand ? `rand x${x + 1} y${y + 1}` : 'mitte'}${ueber === k ? ' ueber' : ''}`} aria-label={rand ? wort(d) : undefined} title={rand ? `Blick auf ${x && y ? 'die Ecke' : 'die Kante'} ${wort(d)}` : `Blick auf ${wort(d)}`} onPointerEnter={() => setUeber(k)} onPointerLeave={() => setUeber('')} onClick={klick(() => (rand ? szene.current?.ansichtAus(d) : szene.current?.ansicht(f)))}>{rand ? null : namen[f]}</button>
  }
  return (
    <div className="ifc-wuerfel" ref={huelle} role="group" aria-label="Blickrichtung" data-tipp-an onContextMenu={(e) => { e.preventDefault(); onMenue() }}>
      <div className="w-flaeche"
        onPointerDown={(e) => { if (e.button === 0) { zug.current = { x: e.clientX, y: e.clientY, gezogen: false }; war.current = false } }}
        onPointerMove={(e) => { const z = zug.current; if (!z) return; if (!(e.buttons & 1)) { zug.current = null; return } const dx = e.clientX - z.x; const dy = e.clientY - z.y; if (!z.gezogen && Math.hypot(dx, dy) < 4) return; if (!z.gezogen) { z.gezogen = true; war.current = true; e.currentTarget.setPointerCapture(e.pointerId) } z.x = e.clientX; z.y = e.clientY; szene.current?.schwenken(dx, dy) }}
        onPointerUp={() => { if (zug.current?.gezogen) window.setTimeout(() => { war.current = false }, 0); zug.current = null }} onPointerCancel={() => { zug.current = null; war.current = false }}>
        <div ref={dreher}>{(Object.keys(FLAECHEN) as Flaeche[]).map((f) => <div key={f} className={`seite ${f}`}>{feld(f, 0, 0)}{RAND.map(([x, y]) => feld(f, x, y))}</div>)}</div>
      </div>
      <button type="button" className="w-heim" aria-label="Ausgangsansicht" title="Ausgangsansicht (0)" onClick={() => szene.current?.ansicht('iso')}><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2 8l6-5.500L14 8M4 7v6.500h8V7" /></svg></button>
      {DREH.map(([k, t]) => <button type="button" key={k} className={`w-pfeil ${k}`} aria-label={`90° ${t} drehen`} title={`90° ${t} drehen`} onClick={() => szene.current?.drehen(k)}><svg viewBox="0 0 16 16" aria-hidden="true"><path className="voll" d="M8 4l6 8H2z" /></svg></button>)}
      {([['rollLinks', 'gegen den Uhrzeigersinn'], ['rollRechts', 'im Uhrzeigersinn']] as const).map(([k, t]) => <button type="button" key={k} className={`w-roll ${k}`} aria-label={`90° ${t} drehen`} title={`Bild 90° ${t} drehen`} onClick={() => szene.current?.drehen(k)}><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M3 12.500A6.500 6.500 0 0 1 12.500 6" /><path className="voll" d="M10.500 2.500l5 3-4.500 4z" /></svg></button>)}
      <div className="w-art" role="group" aria-label="Projektion">
        <button type="button" className={ortho ? '' : 'an'} aria-pressed={!ortho} disabled={geht} title="Mit Tiefenwirkung: Entferntes wird kleiner (O)" onClick={() => setOrtho(false)}>Perspektive</button>
        <button type="button" className={ortho ? 'an' : ''} aria-pressed={ortho} disabled={geht} title="Ohne Tiefenwirkung: gleiche Maße bleiben gleich groß (O)" onClick={() => setOrtho(true)}>Parallel</button>
      </div>
    </div>
  )
}
