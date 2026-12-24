// STROM182_IFC_DATEN: Plaene drucken, Listen, Versionen, IFC hoch- und herunterladen.
import { useEffect, useRef, useState } from 'react'
import { adresse, aenderungen, bericht, IfcFehler, importieren, klasseName, liste, m2, planSvg, verlauf, wiederherstellen, zahl, type Aenderungen, type Bericht, type Sicht, type Version, type Werte } from './api'

type Props = { sicht: Sicht; laden: () => Promise<void>; onFehler: (t: string) => void; onGut: (t: string) => void; vergleiche: (von: number, d: Aenderungen) => void; zeig: (g: string[]) => void }
const summe = (a: Aenderungen) => a.neu.length + a.geaendert.length + a.geloescht.length

export function drucken(svg: string) {
  const m = /<svg[^>]*width="([\d.]+)mm" height="([\d.]+)mm"/.exec(svg); if (!m) return; const b = Number(m[1]); const h = Number(m[2])
  const p = [[210, 297], [297, 210], [297, 420], [420, 297], [420, 594], [594, 420]].find(([x, y]) => b <= x - 6 && h <= y - 6) ?? [Math.ceil(b) + 10, Math.ceil(h) + 10]
  const f = document.createElement('iframe'); f.setAttribute('aria-hidden', 'true'); f.style.cssText = 'position:fixed;right:0;bottom:0;width:1px;height:1px;border:0;opacity:0'
  f.srcdoc = `<!doctype html><title>Plan</title><style>@page{size:${p[0]}mm ${p[1]}mm;margin:0}html,body{margin:0}body{display:grid;place-items:center;height:${p[1] - 1}mm}</style>${svg}`
  f.onload = () => { f.contentWindow?.focus(); f.contentWindow?.print(); window.setTimeout(() => f.remove(), 60000) }; document.body.appendChild(f)
}

export default function Daten(p: Props) {
  const { sicht } = p; const [v, setV] = useState<Version[]>([]); const [tab, setTab] = useState<'pruefung' | 'plan' | 'liste' | 'version'>('pruefung'); const [datei, setDatei] = useState<{ f: File; basis: number; d: Aenderungen; spaeter?: { inzwischen: Aenderungen; konflikte: string[] } } | null>(null); const [laeuft, setLaeuft] = useState(''); const wahl = useRef<HTMLInputElement>(null)
  useEffect(() => { verlauf(sicht.objekt).then(setV, (e: Error) => p.onFehler(e.message)) }, [sicht])
  const da = useRef(true); useEffect(() => { da.current = true; return () => { da.current = false } }, [])
  const tun = async (t: string, f: () => Promise<void>) => { setLaeuft(t); try { await f() } catch (e) { p.onFehler((e as Error).message) } finally { setLaeuft('') } }
  const pruefe = (f: File, basis: number) => tun('Vergleiche …', async () => {
    try { const r = await importieren(sicht.objekt, basis, f, true); if (!summe(r.aenderungen)) { setDatei(null); p.onGut('Die Datei enthält keine Änderungen.') } else setDatei({ f, basis, d: r.aenderungen }) } catch (e) {
      const d = e instanceof IfcFehler && e.code === 409 ? e.daten as { von_aussen?: Aenderungen; inzwischen?: Aenderungen; konflikte?: string[] } : null; if (!d?.von_aussen) throw e
      if (!summe(d.von_aussen)) { setDatei(null); p.onGut(`Die Datei entspricht Version ${basis}, es gibt nichts zu übernehmen.`) } else setDatei({ f, basis, d: d.von_aussen, spaeter: { inzwischen: d.inzwischen!, konflikte: d.konflikte ?? [] } }) } })
  return (
    <div className="ifc-daten">
      <div className="ifc-wahl gross"><button type="button" className={tab === 'pruefung' ? 'an' : ''} onClick={() => setTab('pruefung')}>Inhalt und Prüfung</button><button type="button" className={tab === 'plan' ? 'an' : ''} onClick={() => setTab('plan')}>Pläne</button><button type="button" className={tab === 'liste' ? 'an' : ''} onClick={() => setTab('liste')}>Listen</button><button type="button" className={tab === 'version' ? 'an' : ''} onClick={() => setTab('version')}>Datei und Versionen</button></div>
      {tab === 'pruefung' && <Pruefung {...p} />}
      {tab === 'plan' && <Plaene {...p} />}
      {tab === 'liste' && <Listen {...p} />}
      {tab === 'version' && <div className="ifc-versionen">
        <section className="ifc-karte"><h4>IFC-Datei</h4><p>Version {sicht.version} · {sicht.koerper.filter((k) => k.klasse !== 'IfcSpace').length} Bauteile · {sicht.raeume.length} Räume · {sicht.einbauten.length} Einbauten</p>
          <div className="ifc-knoepfe"><a className="knopf" href={adresse(sicht.objekt, 'ifc')} download={`Hausmodell_v${sicht.version}.ifc`}>IFC herunterladen</a><a className="knopf leise" href={adresse(sicht.objekt, 'sicherung')} download={`Hausmodell_v${sicht.version}.zip`} title="IFC, Fotos und gemerkte Ansichten in einem Archiv">Sicherung mit Fotos</a><button type="button" className="leise" disabled={Boolean(laeuft)} onClick={() => wahl.current?.click()}>{laeuft || 'Geänderte IFC-Datei einspielen'}</button></div>
          <p className="ifc-klein">Zum Bearbeiten in Bonsai (Blender) herunterladen und danach wieder einspielen. Vor dem Übernehmen siehst du, was sich geändert hat.</p>
          <input ref={wahl} type="file" accept=".ifc" hidden onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) { const n = Number(/_v(\d+)/.exec(f.name)?.[1] ?? sicht.version); void pruefe(f, n >= 1 && n <= sicht.version ? n : sicht.version) } }} />
          {datei && <div className="ifc-diff"><b>{datei.f.name}</b><label className="ifc-feld">Die Datei beruht auf<select value={datei.basis} disabled={Boolean(laeuft)} onChange={(e) => void pruefe(datei.f, Number(e.target.value))}>{[...v].reverse().map((x) => <option key={x.version} value={x.version}>Version {x.version}</option>)}</select></label><Diff d={datei.d} />
            {datei.spaeter && <><p className="ifc-fehl">Seit Version {datei.basis} wurde hier weitergearbeitet. Diese {summe(datei.spaeter.inzwischen)} späteren Änderungen fehlen in der Datei und gehen beim Übernehmen verloren{datei.spaeter.konflikte.length ? `, ${datei.spaeter.konflikte.length} Bauteile wurden auf beiden Seiten geändert` : ''}. Der jetzige Stand bleibt als Version {sicht.version} erhalten.</p><Diff d={datei.spaeter.inzwischen} /></>}
            <div className="ifc-knoepfe"><button type="button" disabled={Boolean(laeuft)} onClick={() => { if (datei.spaeter && !window.confirm('Datei übernehmen und die späteren Änderungen verwerfen?')) return; void tun('Speichere …', async () => { await importieren(sicht.objekt, sicht.version, datei.f, false); setDatei(null); await p.laden(); p.onGut('Datei übernommen.') }) }}>{datei.spaeter ? 'Trotzdem übernehmen' : 'Übernehmen'}</button><button type="button" className="leise" onClick={() => setDatei(null)}>Verwerfen</button></div></div>}</section>
        <section className="ifc-karte"><h4>Versionen</h4><p className="ifc-klein">Jede Änderung legt eine vollständige Datei ab. Nichts geht verloren.</p><ol className="ifc-verlauf">{[...v].reverse().map((x) => <li key={x.version}><div><b>V{x.version}</b> {x.was}<small>{new Date(x.zeit).toLocaleString('de-DE', { dateStyle: 'medium', timeStyle: 'short' })} · {x.wer}</small></div><span>{x.version < sicht.version && <><button type="button" className="ifc-alles" onClick={() => void tun('Vergleiche …', async () => { const d = await aenderungen(sicht.objekt, x.version, sicht.version); if (da.current) p.vergleiche(x.version, d) })}>vergleichen</button><button type="button" className="ifc-alles" disabled={Boolean(laeuft)} onClick={() => { if (window.confirm(`Den Stand von Version ${x.version} zurückholen? Er wird als neue Version gespeichert.`)) void tun('Stelle wieder her …', async () => { await wiederherstellen(sicht.objekt, sicht.version, x.version); await p.laden(); p.onGut(`Stand von Version ${x.version} ist wieder aktuell.`) }) }}>zurückholen</button></>}<a href={adresse(sicht.objekt, `ifc?version=${x.version}`)} download={`Hausmodell_v${x.version}.ifc`}>IFC</a></span></li>)}</ol></section>
      </div>}
    </div>
  )
}

export function Diff({ d }: { d: Aenderungen }) { return <>{([['neu', d.neu], ['geändert', d.geaendert], ['gelöscht', d.geloescht]] as const).filter(([, l]) => l.length).map(([n, l]) => <details key={n} open={l.length < 12}><summary>{l.length} {n}</summary><ul>{l.slice(0, 200).map((x) => <li key={x.guid}>{x.name || klasseName(x.klasse)} <small>{klasseName(x.klasse)}{x.was ? ` · ${x.was.join(', ')}` : ''}</small></li>)}</ul></details>)}</> }

function Plaene({ sicht, onFehler }: Props) {
  const [art, setArt] = useState('grundriss'); const [g, setG] = useState(sicht.geschosse.find((x) => Math.abs(x.okff) < 0.3)?.kurz ?? sicht.geschosse[0]?.kurz ?? 'EG'); const [achse, setAchse] = useState('x'); const [pos, setPos] = useState('2,4'); const [blick, setBlick] = useState('W'); const [wand, setWand] = useState(sicht.raeume[0]?.waende[0]?.code ?? ''); const [m, setM] = useState('50'); const [masse, setMasse] = useState(true); const [ein, setEin] = useState(true); const [svg, setSvg] = useState('')
  const b = [0, 1].map((i) => { const l = sicht.koerper.filter((k) => k.klasse === 'IfcWall').flatMap((k) => k.v.filter((_, j) => j % 3 === i)); return [l.reduce((a, x) => Math.min(a, x), 1e9), l.reduce((a, x) => Math.max(a, x), -1e9)] }); const gr = b[achse === 'x' ? 0 : 1]
  const q: Record<string, string> = { massstab: m, version: String(sicht.version), ...(art === 'grundriss' ? { geschoss: g, masse: masse ? '1' : '0', einbauten: ein ? '1' : '0' } : art === 'schnitt' ? { achse, blick, pos: String(zahl(pos) ?? 0) } : { code: wand }) }; const k = JSON.stringify([art, q])
  useEffect(() => { let da = true; const t = window.setTimeout(() => { planSvg(sicht.objekt, art, q).then((x) => { if (da) setSvg(x) }, (e: Error) => { if (da) onFehler(e.message) }) }, 200); return () => { da = false; window.clearTimeout(t) } }, [k])
  const wechsel = (a: string) => { setArt(a); setM(a === 'wand' ? '20' : '50') }
  return <div className="ifc-plaene"><div className="ifc-karte"><label className="ifc-feld">Plan<select value={art} onChange={(e) => wechsel(e.target.value)}><option value="grundriss">Grundriss</option><option value="schnitt">Schnitt</option><option value="wand">Wandansicht</option></select></label>
    {art === 'grundriss' && <><label className="ifc-feld">Geschoss<select value={g} onChange={(e) => setG(e.target.value)}>{sicht.geschosse.map((x) => <option key={x.guid} value={x.kurz}>{x.name}</option>)}</select></label><label className="ifc-haken"><input type="checkbox" checked={masse} onChange={(e) => setMasse(e.target.checked)} />Maßketten</label><label className="ifc-haken"><input type="checkbox" checked={ein} onChange={(e) => setEin(e.target.checked)} />Einbauten und Leitungen</label></>}
    {art === 'schnitt' && <><label className="ifc-feld">Richtung<select value={achse} onChange={(e) => { setAchse(e.target.value); setBlick(e.target.value === 'x' ? 'W' : 'N'); setPos(e.target.value === 'x' ? '2,4' : '5,0') }}><option value="x">längs (quer zur X-Achse)</option><option value="y">quer (quer zur Y-Achse)</option></select></label><label className="ifc-feld">{achse === 'x' ? 'Lage X' : 'Lage Y'} <span>{m2(zahl(pos) ?? 0)} m</span><input type="range" min={Math.ceil(gr[0] * 20) / 20 + 0.05} max={Math.floor(gr[1] * 20) / 20 - 0.05} step={0.05} value={zahl(pos) ?? 0} onChange={(e) => setPos(e.target.value)} /></label><label className="ifc-feld">Blick nach<select value={blick} onChange={(e) => setBlick(e.target.value)}>{(achse === 'x' ? [['W', 'Westen'], ['O', 'Osten']] : [['N', 'Norden (Eingang)'], ['S', 'Süden (Garten)']]).map(([w, t]) => <option key={w} value={w}>{t}</option>)}</select></label></>}
    {art === 'wand' && <label className="ifc-feld">Wand<select value={wand} onChange={(e) => setWand(e.target.value)}>{sicht.raeume.map((r) => <optgroup key={r.code} label={`${r.code} ${r.name}`}>{r.waende.map((w) => <option key={w.code}>{w.code}</option>)}</optgroup>)}</select></label>}
    <label className="ifc-feld">Maßstab<select value={m} onChange={(e) => setM(e.target.value)}>{['10', '20', '25', '50', '75', '100'].map((x) => <option key={x} value={x}>1:{x}</option>)}</select></label>
    <div className="ifc-knoepfe"><button type="button" disabled={!svg} onClick={() => drucken(svg)}>Drucken oder PDF</button><a className="knopf leise" href={adresse(sicht.objekt, `plan/${art}?${new URLSearchParams({ ...q, laden: '1' })}`)}>SVG laden</a></div><p className="ifc-klein">Beim Drucken „Tatsächliche Größe“ oder 100 % wählen, dann stimmt der Maßstab.</p></div>
    <div className="ifc-vorschaublatt" dangerouslySetInnerHTML={{ __html: svg }} /></div>
}

/** Was die Analyse im IFC gefunden hat */
function Pruefung({ sicht, onFehler, zeig }: Props) {
  const [b, setB] = useState<Bericht | null>(null); useEffect(() => { let da = true; bericht(sicht.objekt).then((x) => { if (da) setB(x) }, (e: Error) => { if (da) onFehler(e.message) }); return () => { da = false } }, [sicht])
  if (!b) return <div className="ifc-mitte"><span className="ifc-dreher" /></div>
  return <div className="ifc-versionen"><section className="ifc-karte"><h4>Inhalt</h4><p className="ifc-klein">{b.projekt} · {b.schema}{b.programm ? ` · erstellt mit ${b.programm.slice(0, 90)}` : ''}</p><ul className="ifc-messungen">{b.zahlen.map((z) => <li key={z.kategorie}><button type="button" className="ifc-name" onClick={() => zeig(sicht.koerper.filter((k) => k.kat === z.kategorie).map((k) => k.guid))}>{z.name}</button><b>{z.anzahl}</b></li>)}</ul>{b.schritte.length > 0 && <><h4>Beim Einlesen angepasst</h4><ul className="ifc-prot">{b.schritte.map((x, i) => <li key={i}>{x}</li>)}</ul></>}</section>
    <section className="ifc-karte"><h4>Prüfung</h4>{!b.hinweise.length && <p className="ifc-gut">Keine Auffälligkeiten.</p>}<ul className="ifc-hin">{b.hinweise.map((h, i) => <li key={i} className={h.art}><span>{h.text}</span>{h.guids.some((g) => sicht.koerper.some((k) => k.guid === g)) && <button type="button" className="ifc-alles" onClick={() => zeig(h.guids)}>zeigen</button>}</li>)}</ul></section></div>
}

const LISTE = [['raumbuch', 'Raumbuch'], ['einbauten', 'Auslässe'], ['leitungen', 'Leitungen'], ['objekte', 'Objekte'], ['stromkreise', 'Stromkreise'], ['punkte', 'Offene Punkte']] as const
function Listen({ sicht, onFehler }: Props) {
  const [n, setN] = useState<string>('raumbuch'); const [l, setL] = useState<Werte[] | null>(null)
  useEffect(() => { let da = true; setL(null); liste(sicht.objekt, n).then((x) => { if (da) setL(x) }, (e: Error) => { if (da) onFehler(e.message) }); return () => { da = false } }, [n, sicht])
  const k = l?.length ? Object.keys(l[0]).filter((x) => x !== 'GUID') : []
  return <div><div className="ifc-kopf"><div className="ifc-wahl">{LISTE.map(([w, t]) => <button type="button" key={w} className={n === w ? 'an' : ''} onClick={() => setN(w)}>{t}</button>)}</div><a className="knopf leise" href={adresse(sicht.objekt, `plan/${n}.csv?laden=1`)}>Als CSV für Excel</a></div>
    {l && !l.length && <p className="ifc-leer">Noch nichts erfasst.</p>}
    {l && l.length > 0 && <div className="ifc-tabelle"><table><thead><tr>{k.map((x) => <th key={x}>{x}</th>)}</tr></thead><tbody>{l.map((z, i) => <tr key={i}>{k.map((x) => <td key={x} className={typeof z[x] === 'number' ? 'zahl' : ''}>{typeof z[x] === 'number' ? m2(z[x] as number) : String(z[x] ?? '')}</td>)}</tr>)}</tbody></table></div>}</div>
}
