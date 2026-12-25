// STROM185_PLATZIEREN: Was im Netzplan angelegt wurde und noch keinen Platz im Haus hat, dazu Leitungen ohne Weg.
import { useMemo } from 'react'
import { Bildchen } from './Zeichen'
import { innen, netzAus } from './netz'
import { GEWERK, TYPNAME, type Befehl, type NetzOffen, type Sicht } from './api'

export type Vorgabe = { guid: string; name: string; typ: string | null; nr: number }
export const gewerkVon = (n: NetzOffen) => n.gewerk ?? n.definition?.anschluesse?.[0]?.gewerk ?? 'EL'
export default function Platzieren({ sicht, vorgabe, nimm, befehl, arbeitet, onZu, zumNetz }: { sicht: Sicht; vorgabe: Vorgabe | null; nimm: (n: NetzOffen) => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>; arbeitet: boolean; onZu: () => void; zumNetz: (g: string) => void }) {
  const n = useMemo(() => netzAus(sicht), [sicht]); const lt = n.kanten.filter((k) => !k.verlegt && !innen(n, k)); const bereit = lt.filter((k) => n.knotenVon.get(k.von)?.platziert && n.knotenVon.get(k.nach)?.platziert); const l = sicht.netz.offen
  return <div className="ifc-dialog pz" role="dialog" aria-label="Zu platzieren"><header><h3>Zu platzieren ({l.length})</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={onZu}>×</button></header>
    <p className="ifc-klein">Diese Teile kommen aus dem Netzplan. Eintrag anklicken, dann die Stelle an der Wand oder im Raum. Name und Verbindungen bleiben erhalten.</p>
    <ul className="np-liste">{l.map((x) => <li key={x.guid} className={vorgabe?.guid === x.guid ? 'an' : ''}><button type="button" onClick={() => nimm(x)}><Bildchen typ={x.typ ?? 'objekt'} farbe={GEWERK[gewerkVon(x)]} gr={24} /><span>{x.name}<small>{[x.typ ? TYPNAME[x.typ] ?? x.typ : 'Gerät', x.stromkreis ? `Kreis ${x.stromkreis}` : ''].filter(Boolean).join(' · ')}</small></span></button><button type="button" className="ifc-mini" title="Im Netzplan zeigen" onClick={() => zumNetz(x.guid)}>Plan</button></li>)}</ul>{!l.length && <p className="ifc-klein">Alles hat seinen Platz.</p>}
    {lt.length > 0 && <><h4>Zu verlegen ({lt.length})</h4><p className="ifc-klein">{bereit.length ? `${bereit.length} davon können schon durchs Haus geführt werden, weil beide Enden sitzen. Der Weg folgt den Wänden und lässt sich danach ändern.` : 'Sobald beide Enden einer Leitung sitzen, lässt sie sich verlegen.'}</p>{bereit.length > 0 && <button type="button" disabled={arbeitet} onClick={() => void befehl([{ befehl: 'netz_verlegen', guids: bereit.map((k) => k.guid) }], `${bereit.length} Leitungen verlegt`)}>{bereit.length === 1 ? 'Leitung verlegen' : `${bereit.length} Leitungen verlegen`}</button>}</>}</div>
}
/** Luftlinien: Leitungen aus dem Netzplan, deren Enden sitzen, die aber noch keinen Weg haben */
export function luftlinien(s: Sicht) {
  const lage = new Map<string, [number, number, number]>(s.einbauten.filter((e) => !e.punkte).map((e) => [e.guid, e.lage])); for (const o of s.objekte) { lage.set(o.guid, [o.x, o.y, o.z + o.hoehe / 2]); for (const a of o.anschluesse) lage.set(a.guid, a.lage) } const wirt = new Map<string, string>(); for (const v of s.verteiler) for (const g of v.geraete) wirt.set(g.guid, v.guid); for (const k of s.netz.klemmen) if (k.in) wirt.set(k.guid, k.in)
  const w = (g: string) => wirt.get(g) ?? g; return s.netz.kanten.flatMap((k) => { const [a, b] = [w(k.von), w(k.nach)]; const [p, q] = [lage.get(a), lage.get(b)]; return a !== b && p && q ? [{ guid: k.guid, a: p, b: q, farbe: GEWERK[k.gewerk ?? 'EL'] ?? '#475569', name: k.name }] : [] })
}
