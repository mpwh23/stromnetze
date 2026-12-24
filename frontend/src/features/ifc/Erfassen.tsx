// STROM182_IFC_ERFASSEN: Einbauten einzeln per Formular oder als Liste vom Aufnahmeblatt.
import { useEffect, useMemo, useState } from 'react'
import Wandmass from './Bezug'
import { gemerkt, HOEHE, listePruefen, m2, merken, SEITE, TYPNAME, zahl, type Befehl, type Sicht, type Stelle, type Typen, type Vorschau } from './api'

type Props = { sicht: Sicht; typen: Typen; start: Stelle | null; onZu: () => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>; listeSpeichern: (t: string) => Promise<boolean>; arbeitet: boolean; setAuswahl: (g: string[]) => void }
const komma = (v: number) => m2(v).replace('−', '-')

export default function Erfassen(p: Props) {
  const { sicht, typen } = p
  const [seite, setSeite] = useState<'einzeln' | 'liste'>('einzeln'); const [typ, setTyp] = useState(() => gemerkt('typ') ?? 'steckdose'); const [raum, setRaum] = useState(p.start?.raum.code ?? gemerkt('raum') ?? sicht.raeume[0]?.code ?? ''); const [ort, setOrt] = useState(p.start?.wand.code ?? '')
  const [links, setLinks] = useState(p.start ? komma(p.start.links) : ''); const [hoehe, setHoehe] = useState(p.start && p.start.hoehe > 0 ? komma(p.start.hoehe) : komma(HOEHE[typ] ?? 1)); const [hSelbst, setHSelbst] = useState(Boolean(p.start && p.start.hoehe > 0))
  const [montage, setMontage] = useState(gemerkt('montage') ?? 'Unterputz'); const [herkunft, setHerkunft] = useState(gemerkt('herkunft') ?? 'gemessen'); const [kreis, setKreis] = useState(''); const [name, setName] = useState(''); const [notiz, setNotiz] = useState(''); const [meldung, setMeldung] = useState(''); const [gut, setGut] = useState('')
  const [text, setText] = useState(() => gemerkt(`liste-${sicht.objekt}`) ?? ''); const [vor, setVor] = useState<Vorschau[] | null>(null); const [prueft, setPrueft] = useState(false)
  const r = sicht.raeume.find((x) => x.code === raum); const flach = ort.endsWith('-DECKE') || ort.endsWith('-BODEN'); const w = r?.waende.find((x) => x.code === ort)
  useEffect(() => { const s = p.start; if (!s) return; setSeite('einzeln'); setRaum(s.raum.code); setOrt(s.wand.code); setLinks(komma(s.links)); if (s.hoehe > 0) { setHoehe(komma(s.hoehe)); setHSelbst(true) } else setHSelbst(false); setGut(''); setMeldung('') }, [p.start])
  useEffect(() => { if (r && !flach && !r.waende.some((x) => x.code === ort)) setOrt([...r.waende].sort((a, b) => b.laenge - a.laenge)[0]?.code ?? '') }, [raum, r, ort, flach])
  useEffect(() => { if (!hSelbst) setHoehe(komma(HOEHE[typ] ?? 1)) }, [typ, hSelbst])
  useEffect(() => { merken(`liste-${sicht.objekt}`, text); setVor(null) }, [text, sicht.objekt])
  const zeilen = useMemo(() => text.split('\n').map((t) => t.trim()).filter((t) => t && !t.startsWith('#')), [text])

  const speichern = async (weiter: boolean) => {
    const a = zahl(links); const b = zahl(hoehe); setGut(''); if (a === null || b === null) { setMeldung('Bitte beide Maße als Zahl in Metern eintragen, zum Beispiel 1,20.'); return }
    if (w && a > w.laenge + 0.005) { setMeldung(`Die Wand ist nur ${m2(w.laenge)} m lang.`); return }
    setMeldung(''); merken('typ', typ); merken('raum', raum); merken('montage', montage); merken('herkunft', herkunft)
    const e = await p.befehl([{ befehl: 'einbau_anlegen', typ, ort, ...(flach ? { von_w: a, von_n: b } : { links: a, hoehe: b }), montage, herkunft, ...(name.trim() ? { name: name.trim() } : {}), ...(kreis ? { stromkreis: kreis } : {}), ...(notiz.trim() ? { notiz: notiz.trim() } : {}), schluessel: crypto.randomUUID?.() ?? `${Date.now()}-${Math.random()}` }], `${TYPNAME[typ]} in ${raum} erfasst`)
    if (!e) return
    p.setAuswahl(e); if (!weiter) { p.onZu(); return } setGut(`${TYPNAME[typ]} bei ${ort} gespeichert.`); setLinks(''); setName(''); setNotiz(''); setHSelbst(false)
  }
  const pruefen = async () => { setPrueft(true); setMeldung(''); try { setVor((await listePruefen(sicht.objekt, sicht.version, text)).vorschau) } catch (e) { setMeldung((e as Error).message) } finally { setPrueft(false) } }
  const falsch = vor?.filter((v) => !v.ok).length ?? 0

  return (
    <div className="ifc-dialog" role="dialog" aria-label="Einbauten erfassen">
      <header><h3>Einbauten erfassen</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={p.onZu}>×</button></header>
      <div className="ifc-wahl"><button type="button" className={seite === 'einzeln' ? 'an' : ''} onClick={() => setSeite('einzeln')}>Einzeln</button><button type="button" className={seite === 'liste' ? 'an' : ''} onClick={() => setSeite('liste')}>Ganze Liste</button></div>
      {seite === 'einzeln' ? <form onSubmit={(e) => { e.preventDefault(); void speichern(true) }}>
        <label>Was<select value={typ} onChange={(e) => setTyp(e.target.value)}>{typen.typen.map((t) => <option key={t.typ} value={t.typ}>{TYPNAME[t.typ] ?? t.typ}</option>)}</select></label>
        <div className="ifc-paar"><label>Raum<select value={raum} onChange={(e) => { setRaum(e.target.value); setOrt('') }}>{sicht.raeume.map((x) => <option key={x.code} value={x.code}>{x.code} {x.name}</option>)}</select></label>
          <label>Wand<select value={ort} onChange={(e) => setOrt(e.target.value)}>{r?.waende.map((x) => <option key={x.code} value={x.code}>{x.code} · {SEITE[x.seite]} · {m2(x.laenge)} m</option>)}<option value={`${raum}-DECKE`}>Decke</option><option value={`${raum}-BODEN`}>Boden</option></select></label></div>
        {!flach && w && r ? <Wandmass key={ort} sicht={sicht} wand={w} raumhoehe={r.hoehe} links={links} hoehe={hoehe} setLinks={setLinks} setHoehe={(t) => { setHoehe(t); setHSelbst(true) }} fokus={!p.start} /> : <div className="ifc-paar"><label>Abstand von der Westwand (m)<input inputMode="decimal" value={links} placeholder="1,20" onChange={(e) => setLinks(e.target.value)} autoFocus={!p.start} /></label>
          <label>Abstand von der Nordwand (m)<input inputMode="decimal" value={hoehe} onChange={(e) => { setHoehe(e.target.value); setHSelbst(true) }} /></label></div>}
        {!flach && <p className="ifc-klein">„Links“ gilt beim Blick auf die Wand, Höhe ab fertigem Fußboden.</p>}
        <div className="ifc-paar"><label>Montage<select value={montage} onChange={(e) => setMontage(e.target.value)}><option>Unterputz</option><option>Aufputz</option><option>unbekannt</option></select></label>
          <label>Woher<select value={herkunft} onChange={(e) => setHerkunft(e.target.value)}>{typen.herkunft.map((h) => <option key={h}>{h}</option>)}</select></label></div>
        <label>Stromkreis<select value={kreis} onChange={(e) => setKreis(e.target.value)}><option value="">noch offen</option>{sicht.stromkreise.map((k) => <option key={k.guid}>{k.name}</option>)}</select></label>
        <label>Name (leer = automatisch)<input value={name} maxLength={80} onChange={(e) => setName(e.target.value)} /></label>
        <label>Notiz<input value={notiz} maxLength={300} onChange={(e) => setNotiz(e.target.value)} /></label>
        {meldung && <p className="ifc-fehl" role="alert">{meldung}</p>}{gut && <p className="ifc-gut" role="status">{gut}</p>}
        <div className="ifc-knoepfe"><button type="submit" disabled={p.arbeitet}>Speichern und nächster</button><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void speichern(false)}>Speichern und schließen</button></div>
      </form> : <div className="ifc-liste">
        <p className="ifc-klein">Eine Zeile je Einbau, Angaben durch · oder ; getrennt. Reihenfolge: Wand, Objekt, von links, Höhe. Dahinter wahlweise Aufputz oder Unterputz, „Kreis …“ und Notizen.</p>
        <textarea rows={9} value={text} spellCheck={false} aria-label="Liste" placeholder={'HK-N · Doppelsteckdose · 1,20 von links · Höhe 1,10 · Aufputz\nHK-O ; Schalter ; 0,25 links ; Höhe 1,05\nVR-Decke · Leuchte · 1,50 von Nord · 1,20 von West'} onChange={(e) => setText(e.target.value)} />
        {meldung && <p className="ifc-fehl" role="alert">{meldung}</p>}
        {vor && <ol className="ifc-vorschau">{vor.map((v, i) => <li key={v.nr} className={v.ok ? 'ok' : 'falsch'}><span>{zeilen[i]}</span>{!v.ok && <b>{v.fehler}</b>}</li>)}</ol>}
        <div className="ifc-knoepfe"><button type="button" className="leise" disabled={!zeilen.length || prueft || p.arbeitet} onClick={() => void pruefen()}>{prueft ? 'Prüfe …' : 'Prüfen'}</button><button type="button" disabled={!vor || falsch > 0 || p.arbeitet} onClick={async () => { if (await p.listeSpeichern(text)) { setText(''); p.onZu() } }}>{vor && !falsch ? `${vor.length} übernehmen` : falsch ? `${falsch} Zeile${falsch > 1 ? 'n' : ''} korrigieren` : 'Übernehmen'}</button></div>
      </div>}
    </div>
  )
}
