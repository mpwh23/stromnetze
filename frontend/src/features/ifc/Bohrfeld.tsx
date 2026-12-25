// STROM186_BOHREN: Feld neben der Wand: Stelle eintragen, Ampel, Gruende, naechste freie Stelle.
import Wandmass from './Bezug'
import { m2, zahl, type Sicht } from './api'
import type { Stufe, Urteil, Wandlage } from './bohren'

export type Loch = { u: string; h: string; tiefe: string; mm: string }
export const TON: Record<Stufe, string> = { rot: '#dc2626', gelb: '#d97706', frei: '#16a34a' }
const TITEL: Record<Stufe, string> = { rot: 'Hier nicht bohren', gelb: 'Vorsicht', frei: 'Nichts eingetragen' }
export default function Bohrfeld({ sicht, lage, loch, setLoch, urteil, weiter, zeigTeil, onZu }: { sicht: Sicht; lage: Wandlage; loch: Loch; setLoch: (l: Loch) => void; urteil: Urteil | null; weiter: { u: number; h: number; stufe: Stufe } | null; zeigTeil: (g: string) => void; onZu: () => void }) {
  const da = zahl(loch.u) !== null && zahl(loch.h) !== null
  return <aside className="ifc-eigen bo" aria-label="Bohrhilfe"><header><h3>Bohrhilfe</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={onZu}>×</button></header>
    {!urteil && <p>Stelle auf der Wand antippen oder das Maß eintragen.</p>}
    <p className="bs-legende"><span><i style={{ background: '#dc2626' }} />in dieser Wand</span><span><i style={{ background: '#7c3aed' }} />andere Seite</span><span><i style={{ background: '#fde3b0' }} />Installationszone</span></p>
    {urteil && <div className={`bo-ampel ${urteil.stufe === 'frei' && !lage.fertig ? 'offen' : urteil.stufe}`} role="status"><b>{TITEL[urteil.stufe]}</b><ul>{urteil.gruende.map((g, i) => <li key={i}><i style={{ background: TON[g.stufe] }} />{g.guid ? <button type="button" className="ifc-alles" onClick={() => zeigTeil(g.guid!)}>{g.text}</button> : <span>{g.text}</span>}</li>)}{!urteil.gruende.length && <li><i style={{ background: lage.fertig ? TON.frei : '#94a3b8' }} /><span>Im Umkreis von 15 cm steht im Modell keine Leitung und kein Auslass.</span></li>}</ul>{!lage.fertig && <p>Diese Wand ist noch nicht als „fertig“ aufgenommen. Es können Leitungen fehlen, die hier niemand eingetragen hat.</p>}</div>}
    {weiter && <button type="button" className="bo-weiter" onClick={() => setLoch({ ...loch, u: m2(weiter.u), h: m2(weiter.h) })}>{weiter.stufe === 'frei' ? 'Nächste Stelle ohne Eintrag' : 'Bessere Stelle'}: {m2(weiter.u)} von links, {m2(weiter.h)} hoch</button>}
    <div className="ifc-form"><Wandmass sicht={sicht} wand={lage.w} raumhoehe={lage.hoch} links={loch.u} hoehe={loch.h} setLinks={(u) => setLoch({ ...loch, u })} setHoehe={(h) => setLoch({ ...loch, h })} /><div className="ifc-paar"><label className="ifc-feld">Bohrtiefe (cm)<input inputMode="decimal" value={loch.tiefe} onChange={(e) => setLoch({ ...loch, tiefe: e.target.value })} /></label><label className="ifc-feld">Durchmesser (mm)<input inputMode="decimal" value={loch.mm} onChange={(e) => setLoch({ ...loch, mm: e.target.value })} /></label></div></div>
    {da && urteil?.dicke ? <p className="ifc-klein">Wanddicke hier {m2(urteil.dicke * 100, 1)} cm.</p> : null}
    <p className="bo-warn">Die Bohrhilfe kennt nur, was im Modell steht. In älteren Häusern laufen Leitungen auch schräg. Vor dem Bohren immer mit einem Leitungssucher prüfen und den Stromkreis abschalten.</p></aside>
}
