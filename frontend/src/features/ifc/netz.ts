// STROM185_NETZ: Rechnen fuer den Netzplan. Knoten und Kanten kommen aus dem IFC, hier entstehen Anordnung, Listen und Pruefungen.
import { GEWERK, LEITUNGSART, TYPNAME, type Punkt2, type Sicht, type Werte } from './api'

export type Blatt = 'strom' | 'wasser' | 'gas' | 'heizung' | 'daten'
export const BLATT: { id: Blatt; name: string; gewerke: string[]; icon: string }[] = [
  { id: 'strom', name: 'Strom', gewerke: ['EL', 'PV'], icon: 'cable' }, { id: 'wasser', name: 'Wasser', gewerke: ['KW', 'WW', 'AW'], icon: 'connect' }, { id: 'gas', name: 'Gas', gewerke: ['GA'], icon: 'connect' }, { id: 'heizung', name: 'Heizung', gewerke: ['HZ'], icon: 'connect' }, { id: 'daten', name: 'Daten', gewerke: ['DA'], icon: 'connect' }]
export const blattVon = (gewerk: string | null | undefined): Blatt => BLATT.find((b) => b.gewerke.includes(gewerk ?? 'EL'))?.id ?? 'strom'
export type Pin = { an: string; guid: string; name: string; gewerk: string; richtung: 'ein' | 'aus' | 'beide' }
export type NKnoten = { guid: string; name: string; typ: string; gruppe: 'verteiler' | 'dose' | 'teil'; ort: string; platziert: boolean; pins: Pin[]; kinder: NKind[]; kreis: string | null; werte: Werte; objekt: boolean; quelle: boolean }
export type NKind = { guid: string; name: string; art: 'schutz' | 'klemme'; text: string; kreis: string | null; werte: Werte; plaetze: number }
export type NKante = { guid: string; name: string; art: string; gewerk: string; von: string; nach: string; vonAn: string | null; nachAn: string | null; verlegt: boolean; laenge: number | null; werte: Werte; kreis: string | null }
export type Netz = { knoten: NKnoten[]; kanten: NKante[]; eltern: Map<string, string>; knotenVon: Map<string, NKnoten> }

export const QUELLEN = ['hausanschluss_strom', 'hausanschluss_wasser', 'hausanschluss_gas', 'hausanschluss_daten']
const MEHR: Record<string, [string, string, Pin['richtung']][]> = {
  waschbecken: [['Kalt', 'KW', 'ein'], ['Warm', 'WW', 'ein'], ['Abfluss', 'AW', 'aus']], speicher: [['Kaltwasser', 'KW', 'ein'], ['Warmwasser', 'WW', 'aus'], ['Vorlauf', 'HZ', 'ein'], ['Rücklauf', 'HZ', 'aus'], ['Strom', 'EL', 'ein']],
  router: [['Netz', 'DA', 'beide'], ['Strom', 'EL', 'ein']], netzwerkswitch: [['Netz', 'DA', 'beide'], ['Strom', 'EL', 'ein']], umwaelzpumpe: [['Wasser', 'HZ', 'beide'], ['Strom', 'EL', 'ein']], zirkulationspumpe: [['Warmwasser', 'WW', 'beide'], ['Strom', 'EL', 'ein']], heizkreisverteiler: [['Heizung', 'HZ', 'beide'], ['Strom', 'EL', 'ein']], thermostat: [['Regelung', 'HZ', 'beide'], ['Strom', 'EL', 'ein']], accesspoint: [['Netz', 'DA', 'ein']],
}
/** Eingelesene Objekte ohne eigene Anschluesse: uebliche Anschluesse nach Art, sie haengen am Objekt selbst */
const NACHART: Record<string, [string, string, Pin['richtung']][]> = { heizung: [['Strom', 'EL', 'ein'], ['Heizung', 'HZ', 'aus']], speicher: [['Vorlauf', 'HZ', 'ein'], ['Kaltwasser', 'KW', 'ein'], ['Warmwasser', 'WW', 'aus'], ['Strom', 'EL', 'ein']], elektro: [['Strom', 'EL', 'beide']], solar: [['Strang', 'PV', 'aus']], sanitaer: [['Kalt', 'KW', 'ein'], ['Warm', 'WW', 'ein'], ['Abfluss', 'AW', 'aus']], lueftung: [['Strom', 'EL', 'ein']] }
export const ENDPUNKTE = ['steckdose', 'doppelsteckdose', 'dreifachsteckdose', 'herdanschluss', 'leuchte', 'wandleuchte', 'rauchmelder', 'wallbox', 'motor', 'kaltwasser', 'warmwasser', 'abfluss', 'waschbecken', 'aussenhahn', 'gasanschluss', 'datendose', 'antennendose', 'telefondose', 'kamera', 'heizkoerper']
export const schutzText = (e: Werte, art = '') => { const a = String(e.Art ?? art); return a === 'LS' || a === 'FI/LS' ? `${e.Kennlinie ?? ''}${e.Nennstrom_A ?? ''}${a === 'FI/LS' && e.Fehlerstrom_mA ? ` ${e.Fehlerstrom_mA} mA` : ''}` : [e.Nennstrom_A ? `${e.Nennstrom_A} A` : '', e.Fehlerstrom_mA ? `${e.Fehlerstrom_mA} mA` : ''].filter(Boolean).join(' ') }

/** Alles, was zu einem Netz gehoeren kann, unabhaengig vom Blatt */
export function netzAus(s: Sicht): Netz {
  const kinder = new Map<string, NKind[]>(); const dazu = (g: string, k: NKind) => kinder.set(g, [...(kinder.get(g) ?? []), k]); const kreisZu = new Map<string, string>(); s.stromkreise.forEach((k) => { if (k.schutz) kreisZu.set(k.schutz, k.name) })
  for (const v of s.verteiler) for (const g of v.geraete) dazu(v.guid, { guid: g.guid, name: g.name, art: 'schutz', text: schutzText(g.eigenschaften, g.art), kreis: kreisZu.get(g.guid) ?? null, werte: { Art: g.art, ...g.eigenschaften }, plaetze: 99 })
  for (const k of s.netz.klemmen) if (k.in) dazu(k.in, { guid: k.guid, name: k.name, art: 'klemme', text: `${k.plaetze}-fach`, kreis: k.stromkreis, werte: {}, plaetze: k.plaetze })
  const raum = new Map(s.raeume.map((r) => [r.code, r.name])); const knoten: NKnoten[] = []
  const pins = (guid: string, typ: string, gewerk: string | null): Pin[] => MEHR[typ]?.map(([name, gw, richtung]) => ({ an: '', guid, name, gewerk: gw, richtung })) ?? [{ an: '', guid, name: '', gewerk: gewerk ?? 'EL', richtung: 'beide' }]
  const gruppe = (typ: string, g: string): NKnoten['gruppe'] => typ === 'verteiler' ? 'verteiler' : typ === 'abzweigdose' || kinder.has(g) ? 'dose' : 'teil'
  for (const e of s.einbauten) { if (e.punkte) continue; const typ = String(e.eigenschaften.Typ ?? ''); if (typ === 'durchfuehrung') continue; const c = String(e.eigenschaften.Raum ?? ''); knoten.push({ guid: e.guid, name: e.name, typ, gruppe: gruppe(typ, e.guid), ort: raum.get(c) ?? c, platziert: true, pins: pins(e.guid, typ, e.gewerk), kinder: kinder.get(e.guid) ?? [], kreis: e.stromkreis, werte: e.eigenschaften, objekt: false, quelle: QUELLEN.includes(typ) }) }
  for (const o of s.objekte) { const art = o.anschluesse.length ? null : NACHART[o.kategorie]; if (!o.anschluesse.length && !art) continue; const k = s.stromkreise.find((x) => x.bauteile.includes(o.guid))?.name ?? null; knoten.push({ guid: o.guid, name: o.name, typ: '', gruppe: 'teil', ort: o.geschoss ?? '', platziert: true, pins: art ? art.map(([name, gewerk, richtung]) => ({ an: '', guid: o.guid, name, gewerk, richtung })) : o.anschluesse.map((a) => ({ an: a.name, guid: a.guid, name: a.name, gewerk: a.gewerk, richtung: (a.richtung as Pin['richtung']) ?? 'beide' })), kinder: [], kreis: k, werte: {}, objekt: true, quelle: false }) }
  for (const n of s.netz.offen) { const typ = n.typ ?? ''; knoten.push({ guid: n.guid, name: n.name, typ, gruppe: gruppe(typ, n.guid), ort: '', platziert: false, pins: n.objekt ? (n.definition?.anschluesse ?? []).map((a) => ({ an: a.name, guid: n.guid, name: a.name, gewerk: a.gewerk, richtung: a.richtung })) : pins(n.guid, typ, n.gewerk), kinder: kinder.get(n.guid) ?? [], kreis: n.stromkreis, werte: n.eigenschaften, objekt: n.objekt, quelle: QUELLEN.includes(typ) }) }
  const da = new Set(knoten.map((k) => k.guid)); for (const v of s.verteiler) if (!da.has(v.guid)) knoten.push({ guid: v.guid, name: v.name, typ: 'verteiler', gruppe: 'verteiler', ort: v.geschoss ?? '', platziert: s.koerper.some((k) => k.guid === v.guid), pins: pins(v.guid, 'verteiler', 'EL'), kinder: kinder.get(v.guid) ?? [], kreis: null, werte: {}, objekt: false, quelle: false })
  const eltern = new Map<string, string>(); const knotenVon = new Map<string, NKnoten>()
  for (const k of knoten) { knotenVon.set(k.guid, k); for (const c of k.kinder) { eltern.set(c.guid, k.guid); knotenVon.set(c.guid, k) } for (const p of k.pins) if (p.guid !== k.guid) { eltern.set(p.guid, k.guid); knotenVon.set(p.guid, k) } }
  const kanten: NKante[] = []; const gw = (art: string, g: string | null) => g ?? Object.entries(LEITUNGSART).find(([, a]) => a === art)?.[0] ?? 'EL'
  for (const e of s.einbauten) { const { Von, Nach, Typ } = e.eigenschaften; if (e.punkte && Von && Nach) kanten.push({ guid: e.guid, name: e.name, art: String(Typ), gewerk: gw(String(Typ), e.gewerk), von: String(Von), nach: String(Nach), vonAn: null, nachAn: null, verlegt: true, laenge: Number(e.eigenschaften.Laenge) || null, werte: e.eigenschaften, kreis: e.stromkreis }) }
  for (const e of s.netz.kanten) kanten.push({ guid: e.guid, name: e.name, art: e.art, gewerk: gw(e.art, e.gewerk), von: e.von, nach: e.nach, vonAn: e.von_an, nachAn: e.nach_an, verlegt: false, laenge: null, werte: e.eigenschaften, kreis: e.stromkreis })
  // Kabel, die am Verteiler statt an der Sicherung enden: ueber den Stromkreis die Sicherung zeigen
  for (const k of kanten) { if (!k.kreis) continue; const s0 = s.stromkreise.find((x) => x.name === k.kreis)?.schutz; if (!s0) continue; const v = eltern.get(s0); if (k.von === v) k.von = s0; else if (k.nach === v) k.nach = s0 }
  return { knoten, kanten: kanten.filter((k) => knotenVon.has(k.von) && knotenVon.has(k.nach)), eltern, knotenVon }
}
export const innen = (n: Netz, k: NKante) => n.knotenVon.get(k.von) === n.knotenVon.get(k.nach)
export const zuVerlegen = (n: Netz) => n.kanten.filter((k) => !k.verlegt && !innen(n, k))
export const zuPlatzieren = (s: Sicht) => s.netz.offen

/** Knoten dieses Blatts: mit Lage, mit Verbindung oder als Quelle; der Rest steht unter "zu verbinden" */
export function blattInhalt(s: Sicht, n: Netz, b: Blatt) {
  const gw = BLATT.find((x) => x.id === b)!.gewerke; const kanten = n.kanten.filter((k) => gw.includes(k.gewerk)); const an = new Set(kanten.flatMap((k) => [k.von, k.nach])); const hat = (k: NKnoten) => an.has(k.guid) || k.kinder.some((c) => an.has(c.guid)) || k.pins.some((p) => an.has(p.guid))
  const alle = n.knoten.filter((k) => k.pins.some((p) => gw.includes(p.gewerk))); const da: NKnoten[] = []; const offen: NKnoten[] = []
  for (const k of alle) { const h = hat(k); if (h || s.netz.lagen[k.guid]?.[b] || k.quelle || k.gruppe === 'verteiler') da.push(k); if (!h && !(k.quelle && alle.length === 1)) offen.push(k) }
  return { knoten: da, kanten, offen }
}

// ---- Anordnung
export const RASTER = 10; export const KW = 196; export const KH = 58; const ZW = 134; const ZH = 34
export type Kasten = { x: number; y: number; w: number; h: number; kinder: Map<string, { x: number; y: number; w: number; h: number }> }
export const pinsVon = (k: NKnoten, gw: string[]) => { const l = k.pins.filter((p) => gw.includes(p.gewerk)); return { links: l.filter((p) => p.richtung !== 'aus'), rechts: l.filter((p) => p.richtung === 'aus') } }
/** Groesse eines Knotens und Lage der Teile darin */
export function kastenVon(k: NKnoten, gw: string[], kanten: NKante[]): Omit<Kasten, 'x' | 'y'> {
  const kinder: Kasten['kinder'] = new Map(); const pin = pinsVon(k, gw)
  if (!k.kinder.length) { const n = Math.max(pin.links.length, pin.rechts.length, 1); return { w: k.gruppe === 'teil' ? KW : 200, h: k.gruppe === 'teil' ? Math.max(KH, 26 + n * 20) : 92, kinder } }
  const ids = new Set(k.kinder.map((c) => c.guid)); const vor = new Map<string, string[]>(); for (const e of kanten) if (ids.has(e.von) && ids.has(e.nach)) vor.set(e.nach, [...(vor.get(e.nach) ?? []), e.von])
  const rang = (c: NKind) => { const a = String(c.werte.Art ?? '').toUpperCase(); return c.art === 'klemme' ? 0 : a === 'HAUPTSCHALTER' || a === 'ÜBERSPANNUNG' ? 0 : a === 'FI' ? 1 : 2 }
  const tief = new Map<string, number>(); const tiefe = (g: string, weg: string[] = []): number => { if (tief.has(g)) return tief.get(g)!; const v = (vor.get(g) ?? []).filter((x) => !weg.includes(x)); const t = v.length ? Math.max(...v.map((x) => tiefe(x, [...weg, g]))) + 1 : 0; tief.set(g, t); return t }
  const sp = new Map<string, number>(); const stufen = [...new Set(k.kinder.map(rang))].sort(); for (const c of k.kinder) sp.set(c.guid, Math.max(tiefe(c.guid), stufen.indexOf(rang(c))))
  const spalten = [...new Set(sp.values())].sort((a, b) => a - b); const ord = new Map(k.kinder.map((c, i) => [c.guid, i])); const yVon = new Map<string, number>(); let hoch = 0
  spalten.forEach((s, i) => { const l = k.kinder.filter((c) => sp.get(c.guid) === s).sort((a, b) => { const m = (c: NKind) => { const v = (vor.get(c.guid) ?? []).map((x) => yVon.get(x) ?? 0); return v.length ? v.reduce((q, w) => q + w, 0) / v.length : 1e6 }; return m(a) - m(b) || ord.get(a.guid)! - ord.get(b.guid)! }); l.forEach((c, j) => { const y = 44 + j * (ZH + 10); yVon.set(c.guid, y); kinder.set(c.guid, { x: 26 + i * (ZW + 58), y, w: ZW, h: ZH }); hoch = Math.max(hoch, y + ZH) }) })
  return { w: 26 * 2 + spalten.length * ZW + (spalten.length - 1) * 58, h: hoch + 16, kinder }
}
/** Lage aller Knoten: gespeicherte bleiben, neue kommen von der Quelle zum Verbraucher nach rechts */
export function anordnen(l: NKnoten[], kanten: NKante[], n: Netz, gw: string[], fest: Record<string, Punkt2 | undefined>, alles = false): Map<string, Kasten> {
  const gr = new Map(l.map((k) => [k.guid, kastenVon(k, gw, kanten)])); const aus = new Map<string, Kasten>(); const nach = new Map<string, Set<string>>(); const ein = new Map<string, Set<string>>()
  for (const e of kanten) { const a = n.knotenVon.get(e.von)?.guid; const b = n.knotenVon.get(e.nach)?.guid; if (!a || !b || a === b || !gr.has(a) || !gr.has(b)) continue; nach.set(a, (nach.get(a) ?? new Set()).add(b)); nach.set(b, (nach.get(b) ?? new Set()).add(a)); ein.set(b, (ein.get(b) ?? new Set()).add(a)) }
  const stufe = new Map<string, number>(); let reihe = l.filter((k) => k.quelle).map((k) => k.guid); if (!reihe.length) reihe = l.filter((k) => k.gruppe === 'verteiler' || (!ein.get(k.guid)?.size && nach.has(k.guid))).map((k) => k.guid); reihe.forEach((g) => stufe.set(g, 0))
  const lauf = () => { while (reihe.length) { const q = reihe.shift()!; for (const x of nach.get(q) ?? []) if (!stufe.has(x)) { stufe.set(x, stufe.get(q)! + 1); reihe.push(x) } } }; lauf(); for (const k of l) if (!stufe.has(k.guid)) { stufe.set(k.guid, k.gruppe === 'verteiler' ? 2 : nach.has(k.guid) ? 0 : 1); reihe = [k.guid]; lauf() }
  const eigen = (g: string) => (alles ? undefined : fest[g]); const von = new Map(l.map((k) => [k.guid, k]))
  // Jeder Zweig bekommt sein eigenes Band, der Ausgang liegt in der Mitte seiner Abnehmer
  const kinder = new Map<string, string[]>(); const drin = new Set<string>(); const folge: string[] = []; const wurzeln = [...l].sort((a, b) => stufe.get(a.guid)! - stufe.get(b.guid)! || Number(b.quelle) - Number(a.quelle) || a.name.localeCompare(b.name, 'de', { numeric: true })).map((k) => k.guid)
  const hoehe = (a: string, b: string) => { const k = von.get(a)!; const g = gr.get(a)!; for (const e of kanten) for (const [x, y] of [[e.von, e.nach], [e.nach, e.von]]) if (n.knotenVon.get(x) === k && n.knotenVon.get(y)?.guid === b) return g.kinder.get(x)?.y ?? 0; return 0 }
  const ast = (g: string) => { drin.add(g); folge.push(g); const q = [...(nach.get(g) ?? [])].filter((x) => !drin.has(x) && stufe.get(x) === stufe.get(g)! + 1).sort((a, b) => hoehe(g, a) - hoehe(g, b) || von.get(a)!.name.localeCompare(von.get(b)!.name, 'de', { numeric: true })); q.forEach((x) => drin.add(x)); kinder.set(g, q); q.forEach(ast) }; const start = wurzeln.filter((g) => { if (drin.has(g)) return false; ast(g); return true })
  const band = new Map<string, number>(); for (const g of [...folge].reverse()) band.set(g, Math.max(gr.get(g)!.h + 22, (kinder.get(g) ?? []).reduce((a, x) => a + band.get(x)!, 0)))
  const spalte = new Map<number, number>(); let x = 40; for (const s of [...new Set(l.map((k) => stufe.get(k.guid)!))].sort((a, b) => a - b)) { spalte.set(s, x); x += Math.max(...l.filter((k) => stufe.get(k.guid) === s).map((k) => gr.get(k.guid)!.w)) + 72 }
  const setze = (g: string, oben: number) => { const k = gr.get(g)!; const f = eigen(g); const summe = kinder.get(g)!.reduce((a, q) => a + band.get(q)!, 0); aus.set(g, { ...k, x: f ? f[0] : spalte.get(stufe.get(g)!)!, y: f ? f[1] : Math.round((oben + (band.get(g)! - k.h) / 2) / RASTER) * RASTER }); let y = oben + (band.get(g)! - summe) / 2; for (const q of kinder.get(g)!) { setze(q, y); y += band.get(q)! }
    const gross = [...kinder.get(g)!].sort((a, b) => band.get(b)! - band.get(a)!)[0]; if (!gross || eigen(gross)) return; let hoch = aus.get(gross)!.y; for (const q of [...kinder.get(g)!].reverse()) if (q !== gross && !eigen(q) && !kinder.get(q)!.length && band.get(gross)! > band.get(q)! * 3) { const b = aus.get(q)!; b.y = Math.round((hoch - b.h - 22) / RASTER) * RASTER; hoch = b.y } }
  let oben = 40; for (const g of start) { setze(g, oben); oben += band.get(g)! }
  if (!alles) for (const k of l) { if (eigen(k.guid)) continue; const b = aus.get(k.guid)!; let v = 0; while (v++ < 200 && [...aus].some(([g, o]) => g !== k.guid && (eigen(g) || g < k.guid) && b.x < o.x + o.w + 10 && b.x + b.w + 10 > o.x && b.y < o.y + o.h + 10 && b.y + b.h + 10 > o.y)) b.y += RASTER * 2 }
  return aus
}

// ---- Kabel und Pruefungen
export const KABEL = ['NYM-J 3×1,5', 'NYM-J 3×2,5', 'NYM-J 5×1,5', 'NYM-J 5×2,5', 'NYM-J 5×4', 'NYM-J 5×6', 'NYM-J 5×10', 'NYM-J 5×16', 'NYY-J 3×1,5', 'NYY-J 5×2,5', 'NYY-J 5×10', 'H07V-K 1×6', 'H07V-K 1×16', 'NYCWY 4×16/16', 'Solarkabel 1×6']
export const ROHR: Record<string, string[]> = { rohr: ['Kupfer 15×1', 'Kupfer 18×1', 'Kupfer 22×1', 'Kupfer 28×1,5', 'Mehrschichtverbund 16×2', 'Mehrschichtverbund 20×2', 'Mehrschichtverbund 26×3', 'PE 32×3'], warmwasserrohr: ['Kupfer 15×1', 'Kupfer 18×1', 'Kupfer 22×1', 'Mehrschichtverbund 16×2', 'Mehrschichtverbund 20×2'], heizungsrohr: ['Kupfer 15×1', 'Kupfer 18×1', 'Kupfer 22×1', 'Kupfer 28×1,5', 'Mehrschichtverbund 16×2'], abwasserrohr: ['HT DN 40', 'HT DN 50', 'HT DN 75', 'HT DN 110', 'KG DN 110', 'KG DN 125'], gasrohr: ['Stahl DN 15', 'Stahl DN 20', 'Stahl DN 25', 'Kupfer 18×1', 'Kupfer 22×1'], datenkabel: ['Cat 6A', 'Cat 7', 'Cat 7A', 'Koax', 'J-Y(ST)Y 2×2×0,8', 'Glasfaser', 'KNX 2×2×0,8'] }
export const auswahlArt = (art: string) => (art === 'kabel' ? KABEL : ROHR[art] ?? [])
/** Querschnitt aus "NYM-J 3×1,5": 1,5 */
export const querschnitt = (t: unknown): number | null => { const m = /[×x]\s*(\d+(?:[.,]\d+)?)/i.exec(String(t ?? '')); return m ? Number(m[1].replace(',', '.')) : null }
export const kabelVorschlag = (strom: number | null, typ: string, zuleitung: boolean) => (typ === 'herdanschluss' ? 'NYM-J 5×2,5' : typ === 'wallbox' ? 'NYM-J 5×6' : zuleitung ? 'NYM-J 5×10' : strom && strom > 16 ? 'NYM-J 5×4' : 'NYM-J 3×1,5')
const HOECHST: [number, number][] = [[1.5, 16], [2.5, 20], [4, 25], [6, 35], [10, 50], [16, 63]]          // vorsichtige Richtwerte fuer feste Verlegung im Haus
export type Befund = { art: 'fehler' | 'warnung' | 'info'; text: string; guids: string[] }
export function pruefen(s: Sicht, n: Netz, b: Blatt): Befund[] {
  const { knoten, kanten, offen } = blattInhalt(s, n, b); const aus: Befund[] = []; const B = (art: Befund['art'], text: string, guids: string[]) => aus.push({ art, text, guids }); if (!knoten.length && !offen.length) return aus
  const quelle = knoten.some((k) => k.quelle); if (!quelle) B('warnung', b === 'heizung' ? 'Noch kein Wärmeerzeuger verbunden.' : `Es fehlt ein Hausanschluss für ${BLATT.find((x) => x.id === b)!.name}.`, []); if (b === 'heizung' && kanten.length) aus.shift()
  const an = (g: string) => kanten.filter((k) => k.von === g || k.nach === g)
  for (const k of knoten) for (const c of k.kinder) if (c.art === 'klemme') { const l = an(c.guid).length; if (l > c.plaetze) B('fehler', `${k.name}, ${c.name}: ${l} Leitungen an ${c.plaetze} Plätzen.`, [c.guid]); else if (l === 1) B('info', `${k.name}, ${c.name}: nur eine Leitung angeschlossen.`, [c.guid]) }
  for (const k of knoten) if (k.quelle && !an(k.guid).length && knoten.length > 1) B('warnung', `${k.name} ist mit nichts verbunden.`, [k.guid])
  if (b === 'strom') {
    if (!knoten.some((k) => k.typ === 'potentialausgleich') && !offen.some((k) => k.typ === 'potentialausgleich') && knoten.length > 4) B('info', 'Im Plan gibt es noch keinen Potentialausgleich.', [])
    const nachbar = new Map<string, NKante[]>(); for (const k of kanten) for (const g of [k.von, k.nach]) { const w = n.knotenVon.get(g); const id = w?.objekt || w?.guid === g ? w.guid : g; nachbar.set(id, [...(nachbar.get(id) ?? []), k]) }
    const andere = (k: NKante, g: string) => { const f = (x: string) => { const w = n.knotenVon.get(x)!; return w.objekt ? w.guid : x }; return f(k.von) === g ? f(k.nach) : f(k.von) }
    for (const k of knoten) for (const c of k.kinder) {
      if (c.art !== 'schutz') continue; const a = String(c.werte.Art).toUpperCase(); if (!['LS', 'FI/LS', 'SICHERUNG'].includes(a)) continue; const strom = Number(c.werte.Nennstrom_A) || null; const weg = new Set([c.guid]); const reihe = [c.guid]; const teile = new Set<string>(); const schwach = new Map<string, string[]>(); let speist = false
      while (reihe.length) { const g = reihe.pop()!; for (const e of nachbar.get(g) ?? []) { const z = andere(e, g); const w = n.knotenVon.get(z); if (w && e.von === g && w.kinder.find((x) => x.guid === z)?.art === 'schutz') speist = true; if (!w || (w.kinder.find((x) => x.guid === z)?.art === 'schutz') || z === w.guid && (w.gruppe === 'verteiler' || w.quelle || w.typ === 'stromzaehler')) continue; const q = querschnitt(e.werte.Kabel); const hoch = q ? [...HOECHST].reverse().find(([m]) => q >= m)?.[1] ?? 10 : null; if (strom && hoch && strom > hoch) { const t = `${c.name} (${strom} A) ist zu groß für ${String(e.werte.Kabel)}. Üblich sind höchstens ${hoch} A.`; const v = schwach.get(t) ?? [c.guid]; if (!v.includes(e.guid)) v.push(e.guid); schwach.set(t, v) } if (!weg.has(z)) { weg.add(z); reihe.push(z); teile.add(w.guid) } } }
      schwach.forEach((g, t) => B('fehler', t, g)); if (teile.size > 12) B('info', `${c.name} versorgt ${teile.size} Teile. Üblich sind bis zu 10 bis 12.`, [c.guid])
      const zu = [...teile].some((g) => /steckdose/.test(n.knotenVon.get(g)?.typ ?? '') || String(n.knotenVon.get(g)?.werte.Ort ?? '').startsWith('BD')); const vorn = new Set<string>(); const suche = (g: string): boolean => { if (vorn.has(g)) return false; vorn.add(g); return (nachbar.get(g) ?? []).some((e) => { const z = andere(e, g); const x = n.knotenVon.get(z)?.kinder.find((q) => q.guid === z); const y = String(x?.werte.Art ?? '').toUpperCase(); return y === 'FI' || y === 'FI/LS' || (y === 'HAUPTSCHALTER' ? suche(z) : false) }) }
      if (a !== 'FI/LS' && zu && !suche(c.guid)) B('fehler', `${c.name} versorgt Steckdosen, davor ist kein FI eingezeichnet.`, [c.guid])
      if (!teile.size && !speist) B('info', `${c.name} hat noch keinen Verbraucher.`, [c.guid])
    }
    const oben = new Set<string>(); const start = [...knoten.filter((k) => k.quelle).map((k) => k.guid)]; while (start.length) { const g = start.pop()!; if (oben.has(g)) continue; oben.add(g); const w = n.knotenVon.get(g); if (w?.gruppe === 'verteiler') { oben.add(w.guid); if (g === w.guid) w.kinder.filter((c) => String(c.werte.Art).toUpperCase() === 'HAUPTSCHALTER' || !kanten.some((e) => (e.nach === c.guid) && n.knotenVon.get(e.von) === w)).forEach((c) => start.push(c.guid)) } for (const e of nachbar.get(g) ?? []) start.push(andere(e, g)) }
    if (quelle) for (const k of knoten) if (!oben.has(k.guid) && !k.kinder.some((c) => oben.has(c.guid)) && k.gruppe !== 'verteiler' && !offen.includes(k)) B('warnung', `${k.name} hängt nicht am Hausanschluss.`, [k.guid])
    if (quelle) for (const k of knoten) if (k.gruppe === 'verteiler' && !oben.has(k.guid) && !k.kinder.some((c) => oben.has(c.guid))) B('warnung', `${k.name} hat keine Zuleitung.`, [k.guid])
  }
  const o = { fehler: 0, warnung: 1, info: 2 }; return aus.sort((x, y) => o[x.art] - o[y.art])
}
export const farbeVon = (gewerk: string) => GEWERK[gewerk] ?? '#475569'
export const typname = (t: string) => TYPNAME[t] ?? t
