// STROM183_IFC_BAUEN: Waende, Tueren, Fenster und Durchgaenge anlegen und aendern.
import { useEffect, useMemo, useState } from 'react'
import { gemerkt, KURZ, m2, merken, SEITE, zahl, type Befehl, type Oeffnung, type Punkt2, type Seite, type Sicht, type Stelle, type Wand } from './api'

type Tun = (l: Befehl[], was: string) => Promise<string[] | null>
export type NeueWand = { geschoss: string; von: Punkt2; nach: Punkt2 }
const komma = (v: number) => m2(v).replace('−', '-')
const cm = (v: number) => String(Math.round(v * 1000) / 10).replace('.', ',')
const kennung = () => crypto.randomUUID?.() ?? `${Date.now()}-${Math.random()}`
export const GEGEN: Record<Seite, Seite> = { N: 'S', S: 'N', O: 'W', W: 'O' }

export function WandDialog({ sicht, neu, befehl, arbeitet, onZu, setAuswahl }: { sicht: Sicht; neu: NeueWand; befehl: Tun; arbeitet: boolean; onZu: () => void; setAuswahl: (g: string[]) => void }) {
  const [art, setArt] = useState(gemerkt('wandart') ?? 'leichtbau'); const [d, setD] = useState(gemerkt('wanddicke') ?? '10'); const [h, setH] = useState(''); const [raum, setRaum] = useState(''); const [kz, setKz] = useState(''); const [her, setHer] = useState('gemessen'); const [f, setF] = useState('')
  const la = Math.max(Math.abs(neu.von[0] - neu.nach[0]), Math.abs(neu.von[1] - neu.nach[1])); const [len, setLen] = useState(komma(la)); void sicht
  const los = () => {
    const di = zahl(d); const ho = h.trim() ? zahl(h) : undefined; const l = zahl(len); if (!di || (h.trim() && !ho) || !l) { setF('Bitte die Maße als Zahl eintragen.'); return } setF(''); merken('wandart', art); merken('wanddicke', d)
    const k = l / la; const nach: Punkt2 = Math.abs(l - la) < 0.0006 ? neu.nach : [neu.von[0] + (neu.nach[0] - neu.von[0]) * k, neu.von[1] + (neu.nach[1] - neu.von[1]) * k]
    void befehl([{ befehl: 'wand_anlegen', geschoss: neu.geschoss, von: neu.von, nach, dicke: di / 100, art, herkunft: her, ...(ho ? { hoehe: ho } : {}), ...(raum.trim() ? { raumname: raum.trim() } : {}), ...(kz.trim() ? { raumkuerzel: kz.trim() } : {}), schluessel: kennung() }], 'Wand gezeichnet').then((r) => { if (r) { setAuswahl(r); onZu() } })
  }
  return <div className="ifc-dialog" role="dialog" aria-label="Neue Wand"><header><h3>Neue Wand</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={onZu}>×</button></header>
    <form onSubmit={(e) => { e.preventDefault(); los() }}>
      <div className="ifc-paar"><label>Bauart<select value={art} onChange={(e) => { setArt(e.target.value); setD(e.target.value === 'massiv' ? '11,5' : e.target.value === 'holz' ? '2,5' : '10') }}><option value="leichtbau">Leichtbau</option><option value="massiv">Mauerwerk</option><option value="holz">Holz</option></select></label><label>Dicke (cm)<input inputMode="decimal" value={d} onChange={(e) => setD(e.target.value)} autoFocus /></label></div>
      <div className="ifc-paar"><label>Länge (m)<input inputMode="decimal" value={len} onChange={(e) => setLen(e.target.value)} /></label><label>Höhe (m, leer = bis zur Decke)<input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)} /></label></div>
      <p className="ifc-klein">Die gezeichnete Linie ist die Wandmitte. Endet sie kurz vor einer Wand, schließt sie dort an.</p>
      <div className="ifc-paar"><label>Neuer Raum heißt<input value={raum} maxLength={40} placeholder="z. B. Kammer" onChange={(e) => setRaum(e.target.value)} /></label><label>Kürzel (2 Buchstaben)<input value={kz} maxLength={2} placeholder="automatisch" onChange={(e) => setKz(e.target.value.toUpperCase())} /></label></div>
      <p className="ifc-klein">Nur nötig, wenn die Wand einen Raum teilt.</p>
      <label>Woher<select value={her} onChange={(e) => setHer(e.target.value)}><option>gemessen</option><option>foto</option><option>plan</option><option>vermutet</option></select></label>
      {f && <p className="ifc-fehl" role="alert">{f}</p>}<div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Wand anlegen</button><button type="button" className="leise" onClick={onZu}>Abbrechen</button></div></form></div>
}

export function OeffnungDialog({ sicht, start, befehl, arbeitet, onZu, setAuswahl }: { sicht: Sicht; start: Stelle; befehl: Tun; arbeitet: boolean; onZu: () => void; setAuswahl: (g: string[]) => void }) {
  const [art, setArt] = useState<'tuer' | 'fenster' | 'durchgang'>((gemerkt('oeffart') as 'tuer') ?? 'tuer'); const V = { tuer: ['0,80', '1,98', '0'], fenster: ['1,00', '1,20', '0,90'], durchgang: ['0,90', '2,00', '0'] } as const
  const [b, setB] = useState<string>(V[art][0]); const [h, setH] = useState<string>(V[art][1]); const [u, setU] = useState<string>(V[art][2]); const [l, setL] = useState(komma(Math.max(start.links - (zahl(V[art][0]) ?? 0) / 2, 0))); const [band, setBand] = useState('links'); const [auf, setAuf] = useState('raum'); const [name, setName] = useState(''); const [her, setHer] = useState('gemessen'); const [f, setF] = useState('')
  useEffect(() => { setL(komma(Math.max(start.links - (zahl(b) ?? 0) / 2, 0))) }, [start]); void sicht
  const waehle = (a: 'tuer' | 'fenster' | 'durchgang') => { const mitte = (zahl(l) ?? 0) + (zahl(b) ?? 0) / 2; setArt(a); setB(V[a][0]); setH(V[a][1]); setU(V[a][2]); setL(komma(Math.max(mitte - (zahl(V[a][0]) ?? 0) / 2, 0))) }
  const los = () => { const [x, y, z, w] = [b, h, u, l].map(zahl); if (x === null || y === null || z === null || w === null) { setF('Bitte alle Maße als Zahl in Metern eintragen.'); return } setF(''); merken('oeffart', art)
    void befehl([{ befehl: 'oeffnung_anlegen', art, ort: start.wand.code, links: w, breite: x, hoehe: y, bruestung: z, herkunft: her, ...(name.trim() ? { name: name.trim() } : {}), ...(art === 'tuer' ? { band, oeffnet: auf } : {}), schluessel: kennung() }], art === 'tuer' ? 'Tür eingesetzt' : art === 'fenster' ? 'Fenster eingesetzt' : 'Durchgang angelegt').then((r) => { if (r) { setAuswahl(r); onZu() } }) }
  return <div className="ifc-dialog" role="dialog" aria-label="Neue Öffnung"><header><h3>Tür, Fenster oder Durchgang</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={onZu}>×</button></header>
    <div className="ifc-wahl">{([['tuer', 'Tür'], ['fenster', 'Fenster'], ['durchgang', 'Durchgang']] as const).map(([k, t]) => <button type="button" key={k} className={art === k ? 'an' : ''} aria-pressed={art === k} onClick={() => waehle(k)}>{t}</button>)}</div>
    <form onSubmit={(e) => { e.preventDefault(); los() }}><p><b>{start.wand.code}</b> · {start.raum.name}, Wand {SEITE[start.wand.seite]}, {m2(start.wand.laenge)} m lang</p>
      <div className="ifc-paar"><label>Von links bis zur Öffnung (m)<input inputMode="decimal" value={l} onChange={(e) => setL(e.target.value)} autoFocus /></label><label>Breite (m)<input inputMode="decimal" value={b} onChange={(e) => setB(e.target.value)} /></label></div>
      <div className="ifc-paar"><label>Höhe (m)<input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)} /></label><label>{art === 'fenster' ? 'Brüstung (m)' : 'Schwelle (m)'}<input inputMode="decimal" value={u} onChange={(e) => setU(e.target.value)} /></label></div>
      {art === 'tuer' && <Anschlag band={band} auf={auf} setBand={setBand} setAuf={setAuf} raum={start.raum.name} />}
      <div className="ifc-paar">{art !== 'durchgang' && <label>Name (leer = nächste Nummer)<input value={name} maxLength={40} onChange={(e) => setName(e.target.value)} /></label>}<label>Woher<select value={her} onChange={(e) => setHer(e.target.value)}><option>gemessen</option><option>foto</option><option>plan</option><option>vermutet</option></select></label></div>
      {f && <p className="ifc-fehl" role="alert">{f}</p>}<div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Einsetzen</button><button type="button" className="leise" onClick={onZu}>Abbrechen</button></div></form></div>
}
function Anschlag(p: { band: string; auf: string; setBand: (v: string) => void; setAuf: (v: string) => void; raum: string }) { return <div className="ifc-paar"><label className="ifc-feld">Bänder (Blick aus {p.raum})<select value={p.band} onChange={(e) => p.setBand(e.target.value)}><option value="links">links</option><option value="rechts">rechts</option></select></label><label className="ifc-feld">Geht auf<select value={p.auf} onChange={(e) => p.setAuf(e.target.value)}><option value="raum">nach {p.raum}</option><option value="hinaus">zur anderen Seite</option></select></label></div> }

export function WandForm({ sicht, guid, befehl, arbeitet, setAuswahl }: { sicht: Sicht; guid: string; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void }) {
  const w = sicht.waende.find((x) => x.guid === guid)!; const quer: Seite[] = w.laengs === 'x' ? ['N', 'S'] : ['O', 'W']; const laengs: Seite[] = w.laengs === 'x' ? ['O', 'W'] : ['N', 'S']; const frei = quer.filter((s) => !w.aussen.includes(s))
  const [um, setUm] = useState('5'); const [d, setD] = useState(cm(w.dicke)); const [seite, setSeite] = useState<string>(frei.length === 2 ? 'mitte' : frei[0] ?? 'mitte'); const [en, setEn] = useState('10'); const [h, setH] = useState(m2(w.hoehe)); const [f, setF] = useState('')
  const zahlCm = (t: string) => { const v = zahl(t); if (!v || v <= 0) { setF('Bitte ein Maß in cm eintragen.'); return null } setF(''); return Math.round(v * 10) / 1000 }
  const tueren = w.oeffnungen.length
  return <div className="ifc-form"><p className="ifc-klein">{m2(w.laenge)} m lang · {cm(w.dicke)} cm dick · {m2(w.hoehe)} m hoch{tueren ? ` · ${tueren} Öffnung${tueren > 1 ? 'en' : ''}` : ''}</p>
    {w.fest ? <p className="ifc-klein">Außenwand: Verschieben und Löschen sind gesperrt, weil Decken und Dach daran hängen. Türen und Fenster lassen sich einsetzen.</p> : <><label className="ifc-feld">Verschieben um (cm)<input inputMode="decimal" value={um} onChange={(e) => setUm(e.target.value)} /></label><div className="ifc-knoepfe">{quer.map((s) => <button type="button" key={s} className="leise" disabled={arbeitet} onClick={() => { const v = zahlCm(um); if (v) void befehl([{ befehl: 'wand_verschieben', guid, um: v, richtung: s }], `Wand um ${um} cm nach ${SEITE[s]} verschoben`) }}>nach {SEITE[s]}</button>)}</div></>}
    {frei.length > 0 && <div className="ifc-paar"><label className="ifc-feld">Dicke (cm)<input inputMode="decimal" value={d} onChange={(e) => setD(e.target.value)} /></label><label className="ifc-feld">Es bewegt sich<select value={seite} onChange={(e) => setSeite(e.target.value)}>{frei.length === 2 && <option value="mitte">beide Seiten</option>}{frei.map((s) => <option key={s} value={s}>Seite {SEITE[s]}</option>)}</select></label></div>}
    {d !== cm(w.dicke) && <div className="ifc-knoepfe"><button type="button" disabled={arbeitet} onClick={() => { const v = zahlCm(d); if (v) void befehl([{ befehl: 'wand_dicke', guid, dicke: v, seite }], `Wanddicke auf ${d} cm geändert`) }}>Dicke übernehmen</button></div>}
    {!w.fest && <details><summary>Länge und Höhe</summary><label className="ifc-feld">Freies Ende um (cm)<input inputMode="decimal" value={en} onChange={(e) => setEn(e.target.value)} /></label><div className="ifc-knoepfe">{laengs.flatMap((s) => [1, -1].map((v) => <button type="button" key={s + v} className="leise" disabled={arbeitet} onClick={() => { const x = zahlCm(en); if (x) void befehl([{ befehl: 'wand_ende', guid, seite: s, um: x * v }], `Wandende ${SEITE[s]} ${v > 0 ? 'verlängert' : 'gekürzt'}`) }}>{SEITE[s]} {v > 0 ? '+' : '−'}</button>))}</div>
      <label className="ifc-feld">Höhe (m)<input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)} /></label>{h !== m2(w.hoehe) && <div className="ifc-knoepfe"><button type="button" disabled={arbeitet} onClick={() => { const v = zahl(h); if (v) void befehl([{ befehl: 'wand_hoehe', guid, hoehe: v }], 'Wandhöhe geändert') }}>Höhe übernehmen</button></div>}</details>}
    {f && <p className="ifc-fehl">{f}</p>}
    {!w.fest && <div className="ifc-knoepfe"><button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${w.name}“ löschen?${tueren ? ` ${tueren} Öffnung${tueren > 1 ? 'en gehen' : ' geht'} mit.` : ''} Trennt sie zwei Räume, werden diese zusammengelegt. Ob die Wand trägt, prüft die App nicht.`)) void befehl([{ befehl: 'wand_loeschen', guid }], `${w.name} gelöscht`).then((r) => { if (r) setAuswahl([]) }) }}>Wand löschen</button></div>}
  </div>
}

/** Raumwaende, in denen eine Oeffnung liegt, mit Abstand von links */
export function raumseiten(sicht: Sicht, o: Oeffnung): { wand: Wand; raum: string; links: number }[] {
  const [a, b] = o.loch ?? [o.min, o.max]; const aus: { wand: Wand; raum: string; links: number }[] = []
  for (const r of sicht.raeume) {
    if (r.geschoss !== o.geschoss) continue
    for (const w of r.waende) {
      const k = w.normale[0] ? 0 : 1; const c = w.links[k]; const flaeche = w.normale[k] > 0 ? a[k] : b[k]; if (Math.abs(c - flaeche) > 0.07) continue
      const rx = (w.rechts[1 - k] - w.links[1 - k]) / w.laenge; const u = [a[1 - k], b[1 - k]].map((v) => (v - w.links[1 - k]) * rx); const l = Math.min(...u); if (l < -0.05 || Math.max(...u) > w.laenge + 0.05) continue
      aus.push({ wand: w, raum: r.name, links: Math.max(l, 0) })
    }
  }
  return aus
}

export function OeffnungForm({ sicht, guid, befehl, arbeitet, setAuswahl, zurWand }: { sicht: Sicht; guid: string; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void; zurWand: (c: string) => void }) {
  const o = sicht.oeffnungen.find((x) => x.guid === guid)!; const seiten = useMemo(() => raumseiten(sicht, o), [sicht, o]); const [i, setI] = useState(0); const s = seiten[i]; const [a, e] = o.loch ?? [o.min, o.max]; const quer = e[0] - a[0] >= e[1] - a[1]; const okff = sicht.geschosse.find((g) => g.name === o.geschoss)?.okff ?? 0
  const alt = { b: m2(quer ? e[0] - a[0] : e[1] - a[1]), h: m2(e[2] - a[2]), u: komma(Math.round((a[2] - okff) * 1000) / 1000), l: s ? komma(s.links) : '' }
  const [b, setB] = useState(alt.b); const [h, setH] = useState(alt.h); const [u, setU] = useState(alt.u); const [l, setL] = useState(alt.l); const [name, setName] = useState(o.name); const [band, setBand] = useState('links'); const [auf, setAuf] = useState('raum'); const [dreh, setDreh] = useState(false); const [f, setF] = useState('')
  useEffect(() => { setL(alt.l) }, [i])
  const anders = b !== alt.b || h !== alt.h || u !== alt.u || l !== alt.l || dreh || (o.art !== 'durchgang' && name.trim() !== o.name)
  const los = () => { const [x, y, z] = [b, h, u].map(zahl); const v = zahl(l); if (x === null || y === null || z === null || (s && v === null)) { setF('Bitte die Maße als Zahl in Metern eintragen.'); return } setF(''); const q: Befehl = { befehl: 'oeffnung_aendern', guid }; if (b !== alt.b) q.breite = x; if (h !== alt.h) q.hoehe = y; if (u !== alt.u) q.bruestung = z; if (s && (l !== alt.l || dreh)) { q.ort = s.wand.code; if (l !== alt.l) q.links = v } if (dreh) { q.band = band; q.oeffnet = auf } if (o.art !== 'durchgang' && name.trim() && name.trim() !== o.name) q.name = name.trim(); void befehl([q], `${o.name} geändert`) }
  const nach: Seite[] = quer ? ['O', 'W'] : ['N', 'S']; const [um, setUm] = useState('1')
  return <form className="ifc-form" onSubmit={(x) => { x.preventDefault(); los() }}>
    {o.art !== 'durchgang' && <label className="ifc-feld">Name<input value={name} maxLength={40} onChange={(x) => setName(x.target.value)} /></label>}
    <div className="ifc-paar"><label className="ifc-feld">Öffnung breit (m)<input inputMode="decimal" value={b} onChange={(x) => setB(x.target.value)} /></label><label className="ifc-feld">Hoch (m)<input inputMode="decimal" value={h} onChange={(x) => setH(x.target.value)} /></label></div>
    <div className="ifc-paar"><label className="ifc-feld">{o.art === 'fenster' ? 'Brüstung (m)' : 'Schwelle (m)'}<input inputMode="decimal" value={u} onChange={(x) => setU(x.target.value)} /></label>{s && <label className="ifc-feld">Von links (m)<input inputMode="decimal" value={l} onChange={(x) => setL(x.target.value)} /></label>}</div>
    {seiten.length > 0 && <label className="ifc-feld">Gesehen aus<select value={i} onChange={(x) => setI(Number(x.target.value))}>{seiten.map((q, k) => <option key={q.wand.code} value={k}>{q.raum} ({q.wand.code})</option>)}</select></label>}
    {o.art === 'tuer' && s && (dreh ? <Anschlag band={band} auf={auf} setBand={setBand} setAuf={setAuf} raum={s.raum} /> : <button type="button" className="ifc-alles" onClick={() => setDreh(true)}>Anschlag ändern</button>)}
    {f && <p className="ifc-fehl">{f}</p>}
    {anders && <div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Übernehmen</button></div>}
    <div className="ifc-paar"><label className="ifc-feld">Verschieben um (cm)<input inputMode="decimal" value={um} onChange={(x) => setUm(x.target.value)} /></label><div className="ifc-knoepfe unten">{nach.map((r) => <button type="button" key={r} className="leise" disabled={arbeitet} onClick={() => { const v = zahl(um); if (!v || v <= 0) { setF('Bitte ein Maß in cm eintragen.'); return } setF(''); void befehl([{ befehl: 'oeffnung_verschieben', guid, um: Math.round(v * 10) / 1000, richtung: r }], `${o.name} um ${um} cm nach ${SEITE[r]} verschoben`) }}>{SEITE[r]}</button>)}</div></div>
    <div className="ifc-knoepfe">{s && <button type="button" className="leise" onClick={() => zurWand(s.wand.code)}>Wandansicht</button>}<button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${o.name}“ löschen und die Wand schließen?`)) void befehl([{ befehl: 'oeffnung_loeschen', guid }], `${o.name} gelöscht`).then((r) => { if (r) setAuswahl([]) }) }}>Löschen</button></div>
  </form>
}
export const kurz = (g: string) => KURZ[g] ?? g
