// STROM182_IFC: Verbindung zum IFC-Dienst. Das IFC ist die Datenquelle, der Dienst rechnet und speichert.
export const IFC_BASIS = `${import.meta.env.BASE_URL.replace(/\/$/, '')}/ifc-api`

export const IFC_EREIGNIS = 'strom-ifc-sitzung'
import type { Treppenmass } from './geo'
export type Punkt2 = [number, number]
export type Punkt3 = [number, number, number]
export type Werte = Record<string, string | number | boolean | null>
export type Seite = 'N' | 'NO' | 'O' | 'SO' | 'S' | 'SW' | 'W' | 'NW'
export type Wand = { seite: Seite; code: string; links: Punkt2; rechts: Punkt2; laenge: number; normale: Punkt2; profil: Punkt2[]; oeffnungen: { guid: string; u0: number; u1: number; h0: number; h1: number }[] }
export type Raum = { fertig: string[]; guid: string; code: string; name: string; geschoss: string; z0: number; flaeche: number; umriss: Punkt2[]; waende: Wand[]; hoehe: number; treppe: boolean }
export type Geschoss = { guid: string; name: string; kurz: string; okff: number; hoehe: number; boden: number; auto: boolean }
export type WandTeil = { guid: string; name: string; geschoss: string; umriss: Punkt2[]; laengs: 'x' | 'y'; dicke: number; laenge: number; hoehe: number; fest: boolean; aussen: Seite[]; oeffnungen: string[] } // STROM183_IFC_BAUEN
export type Oeffnung = { guid: string; art: 'tuer' | 'fenster' | 'durchgang'; name: string; geschoss: string; min: Punkt3; max: Punkt3; loch?: [Punkt3, Punkt3]; inwand?: boolean; anschlag?: Punkt2; offen?: Punkt2 }
export type Einbau = { guid: string; klasse: string; name: string; lage: Punkt3; eigenschaften: Werte; stromkreis: string | null; gewerk: string | null; seite: Seite | null; punkte: Punkt3[] | null }
export type Kreis = { guid: string; name: string; eigenschaften: Werte; bauteile: string[]; schutz: string | null }
export type Geraet = { guid: string; name: string; art: string; eigenschaften: Werte }
export type Verteilung = { guid: string; name: string; geschoss: string; geraete: Geraet[] }
export type Koerper = { guid: string; klasse: string; name: string; geschoss: string | null; herkunft: string | null; annahme: string | null; gruppen: string[]; farbe: [number, number, number, number]; farben?: [number, number, number, number, number][]; einbau: boolean; kat: Kategorie; wirt: string | null; fein?: boolean; v: number[]; f: number[] }
// STROM184_IFC: Kategorien, Treppen, Dach, Objekte, offene Punkte, Fotos
export type Kategorie = 'waende' | 'decken' | 'dach' | 'treppen' | 'tueren' | 'fenster' | 'tragwerk' | 'raeume' | 'gelaende' | 'verteiler' | 'auslaesse' | 'leitungen' | 'objekte' | 'punkte'
export type Treppe = { guid: string; name: string; geschoss: string | null; stufen: { z: number; umriss: Punkt2[] }[]; eigen: boolean; mass: (Partial<Treppenmass> & { offen?: boolean }) | null }
export type Dach = { guid: string; name: string; geschoss: string | null; x: number; y: number; laenge: number; richtung: number; neigung: number; hoehe: number; dicke: number; raeume: string }
export type Grundteil = { guid: string; klasse: string; name: string; geschoss: string | null; von: number; bis: number; grund: Punkt2[][] }
export type Anschluss = { name: string; gewerk: string; x: number; y: number; z: number; richtung: 'ein' | 'aus' | 'beide' }
export type ObjektTeil = { x: number; y: number; z: number; breite: number; tiefe: number; hoehe: number; form?: 'quader' | 'zylinder'; farbe?: string; glas?: boolean }
export type Definition = { name: string; kategorie: string; breite: number; tiefe: number; hoehe: number; unterkante?: number; form?: 'quader' | 'zylinder'; hersteller?: string; modell?: string; notiz?: string; farbe?: string; teile?: ObjektTeil[]; netze?: Netzform[]; netz?: string; netzmass?: number[]; dreiecke?: number; anschluesse?: Anschluss[] }
export type Objekttyp = { guid: string; anzahl: number; definition: Definition }
export type Objekt = { guid: string; klasse: string; name: string; geschoss: string | null; kategorie: string; typ: string | null; x: number; y: number; z: number; ueber: number; breite: number; tiefe: number; hoehe: number; drehung: number; eigen: boolean; grund: Punkt2[][]; anschluesse: { guid: string; name: string; gewerk: string; richtung: string; lage: Punkt3 }[] }
export type Punkt = { guid: string; titel: string; text: string; art: string; status: string; antwort: string; angelegt: string; bezug: string | null; lage: Punkt3 | null; geschoss: string | null; kamera: unknown }
export type Entzerrung = { ecken: Punkt2[]; b: number; h: number; bilder?: Punkt2[]; wand?: Punkt2[] }
export type Foto = { id: string; datei: string; name: string; guid: string; ort: string | null; entzerrung: Entzerrung | null; notiz: string | null; datum: string | null }
export type Bericht = { schema: string; programm: string; projekt: string; zahlen: { kategorie: Kategorie; name: string; anzahl: number }[]; schritte: string[]; hinweise: { art: 'fehler' | 'warnung' | 'info'; text: string; guids: string[] }[] }
export type Annahme = { guid: string; name: string; klasse: string; geschoss: string | null; text: string }
// STROM185: Teilmodelle und Netzplan
export type Teilmodell = { guid: string; name: string; farbe: string; gesperrt: boolean; nimmt: string[]; anzahl: number; quelle: string | null }
export type NetzOffen = { guid: string; name: string; typ: string | null; objekt: boolean; gewerk: string | null; typguid: string | null; definition: Definition | null; eigenschaften: Werte; stromkreis: string | null }
export type NetzKante = { guid: string; name: string; art: string; gewerk: string | null; von: string; nach: string; von_an: string | null; nach_an: string | null; eigenschaften: Werte; stromkreis: string | null }
export type NetzKlemme = { guid: string; name: string; plaetze: number; in: string | null; stromkreis: string | null }
export type NetzStand = { offen: NetzOffen[]; klemmen: NetzKlemme[]; kanten: NetzKante[]; lagen: Record<string, Record<string, Punkt2>> }
export type Zeigart = 'an' | 'blass' | 'aus'
// STROM186: Baustaende, Formen aus Dateien, Sicherungen
export type Baustand = { guid: string; name: string; jahr: number | null; geplant: boolean; notiz: string; neu: number; weg: number }
export type Bauzeit = { ab?: string; bis?: string; abbruch?: string[] }
export type Netzform = { farbe?: string; durchsichtig?: number; v: number[]; f: number[] }
export type Sicherung = { datei: string; zeit: string; groesse: number; art: 'auto' | 'hand' | 'hoch'; objekte: { id: string; name: string; art: 'ifc' | 'zeichnung'; version?: number; fotos?: number }[] }
export type Sicht = { staende: Baustand[]; zeiten: Record<string, Bauzeit>; modelle: Teilmodell[]; zuteil: Record<string, string>; netz: NetzStand; annahmen: Annahme[]; objekt: string; version: number; geschosse: Geschoss[]; raeume: Raum[]; oeffnungen: Oeffnung[]; waende: WandTeil[]; einbauten: Einbau[]; gewerke: { guid: string; kuerzel: string; name: string }[]; stromkreise: Kreis[]; verteiler: Verteilung[]; koerper: Koerper[]; name: string | null; nord: Punkt2; eigen: boolean; treppen: Treppe[]; dach: Dach[]; bauteile: Grundteil[]; objekte: Objekt[]; objekttypen: Objekttyp[]; punkte: Punkt[]; fotos: Foto[] }
export type Bauteil = { guid: string; klasse: string; name: string; beschreibung: string | null; geschoss: string | null; material: string | null; lang: string | null; gruppen: string[]; einbau: Einbau | null; masse: Record<string, number> | null; eigenschaften: Record<string, Werte> }
export type Version = { version: number; zeit: string; wer: string; was: string; aenderungen: Record<string, number> }
export type Aenderung = { guid: string; klasse: string; name: string; was?: string[] }
export type Aenderungen = { neu: Aenderung[]; geaendert: Aenderung[]; geloescht: Aenderung[] }
export type Typ = { typ: string; name: string; gruppe: string; hoehe_vorgabe: number; breite: number; hoehe: number; tiefe: number; gewerk: string }
export type Typen = { typen: Typ[]; leitungen: string[]; schutz: string[]; herkunft: string[]; objektarten: string[] }
export type Befehl = { befehl: string } & Record<string, unknown>
export type Vorschau = { nr: number; ok: boolean; fehler?: string; moeglich?: string[] | null; einbau?: Einbau | null }
export type Sitzung = { id: string; name: string }

export class IfcFehler extends Error {
  code: number
  daten: Record<string, unknown>
  constructor(text: string, code: number, daten: Record<string, unknown> = {}) { super(text); this.code = code; this.daten = daten }
}

let gemeldet = 0
async function ruf(pfad: string, init: RequestInit = {}, still = false): Promise<Response> {
  let r: Response
  try {
    r = await fetch(`${IFC_BASIS}${pfad}`, { credentials: 'same-origin', ...init, headers: { 'X-Strom': '1', ...(init.headers ?? {}) } })
  } catch { throw new IfcFehler('Der Modelldienst ist nicht erreichbar.', 0) }
  // Fehlt die Weiterleitung auf dem Server, kommt die Startseite zurueck: das ist kein Modell
  if (r.ok && (r.headers.get('Content-Type') ?? '').includes('text/html')) throw new IfcFehler('Der Modelldienst ist hier noch nicht eingerichtet.', 0)
  if (r.ok) return r
  // Sitzung abgelaufen: neu anmelden lassen, hoechstens alle 5 s
  if (r.status === 401 && !still && pfad !== '/ich' && pfad !== '/anmelden' && Date.now() - gemeldet > 5000) { gemeldet = Date.now(); window.setTimeout(() => window.dispatchEvent(new Event(IFC_EREIGNIS)), 0) }
  let d: Record<string, unknown> = {}
  try { d = await r.json() as Record<string, unknown> } catch { /* keine JSON-Antwort */ }
  throw new IfcFehler(typeof d.fehler === 'string' ? d.fehler : r.status === 413 ? 'Die Datei ist zu groß.' : `Der Modelldienst antwortet nicht richtig (${r.status}).`, r.status, d)
}
const js = async <T,>(pfad: string, init?: RequestInit) => (await ruf(pfad, init)).json() as Promise<T>
const senden = (methode: string, d: unknown): RequestInit => ({ method: methode, body: JSON.stringify(d), headers: { 'Content-Type': 'application/json' } })
const O = (id: string) => `/objekte/${encodeURIComponent(id)}`

const melden = () => window.dispatchEvent(new Event(IFC_EREIGNIS))
export async function ifcAnmelden(nutzer: string, passwort: string) { const s = await js<Sitzung>('/anmelden', senden('POST', { nutzer, passwort })); melden(); return s }
/** Konten ohne Passwort im Heimnetz: ohne Rueckfrage herein */
export const ifcOhnePasswort = async (nutzer: string) => { try { await js<Sitzung>('/anmelden', senden('POST', { nutzer, passwort: '' })); return '' } catch (e) { return e instanceof IfcFehler && e.code !== 401 ? e.message : 'passwort' } }
export async function ifcAbmelden() { try { await ruf('/abmelden', senden('POST', {})) } catch { /* war nicht angemeldet */ } melden() }
export const ich = () => js<Sitzung>('/ich')
export const typen = () => js<Typen>('/typen')
/** 'da' = Modell vorhanden, 'leer' = keins, 'anmelden' = Sitzung fehlt, 'weg' = Dienst nicht erreichbar */
export async function modellstand(id: string): Promise<'da' | 'leer' | 'anmelden' | 'weg'> {
  try { await ruf(`${O(id)}/verlauf`, {}, true); return 'da' } catch (e) { const c = e instanceof IfcFehler ? e.code : 0; return c === 404 ? 'leer' : c === 401 || c === 403 ? 'anmelden' : 'weg' }
}
export const verlauf = (id: string) => js<Version[]>(`${O(id)}/verlauf`)
export const sicht = async (id: string, version?: number): Promise<Sicht> => ({ ...({ staende: [], zeiten: {} }), ...(await js<Sicht>(`${O(id)}/ansicht${version ? `?version=${version}` : ''}`)) })
export const bauteil = (id: string, guid: string) => js<Bauteil>(`${O(id)}/bauteile/${encodeURIComponent(guid)}`)
export const aenderungen = (id: string, von: number, bis: number) => js<Aenderungen>(`${O(id)}/aenderungen?von=${von}&bis=${bis}`)
export const befehle = (id: string, basis: number, liste: Befehl[], was?: string) => js<Version & { ergebnis: string[]; gemischt?: string[] }>(`${O(id)}/befehle`, senden('POST', { basis, befehle: liste, was, mischen: true }))
/** Juengste Version, ohne das Modell zu laden */
export const stand = (id: string) => js<Version>(`${O(id)}/stand`)
export const listePruefen = (id: string, basis: number, text: string) => js<{ vorschau: Vorschau[] }>(`${O(id)}/befehle`, senden('POST', { basis, text, pruefen: true }))
export const listeSpeichern = (id: string, basis: number, text: string) => js<Version & { ergebnis: string[] }>(`${O(id)}/befehle`, senden('POST', { basis, text, was: 'Liste erfasst' }))
export const wiederherstellen = (id: string, basis: number, version: number) => js<Version>(`${O(id)}/wiederherstellen`, senden('POST', { basis, version }))
export const anlegen = (id: string, datei: Blob) => js<Version>(O(id), { method: 'PUT', body: datei })
export const neuesModell = (id: string, name: string) => js<Version>(`${O(id)}/neu`, senden('POST', { name }))
export const umwandeln = (id: string, name: string, projekt: unknown) => js<Version & { schritte: string[] }>(`${O(id)}/umwandeln`, senden('POST', { name, projekt }))
export const bericht = (id: string) => js<Bericht>(`${O(id)}/bericht`)
export const fotoHochladen = (id: string, datei: Blob) => js<{ datei: string }>(`${O(id)}/fotos`, { method: 'POST', body: datei })
export const importieren = (id: string, basis: number, datei: Blob, pruefen: boolean) => js<{ version: number; gespeichert: boolean; aenderungen: Aenderungen }>(`${O(id)}/import?basis=${basis}${pruefen ? '&pruefen=1' : ''}`, { method: 'POST', body: datei })
export const teilmodellLaden = (id: string, datei: Blob, q: Record<string, string>) => js<Version & { guid: string; zahl: Record<string, number>; ohne_form: number; schritte: string[] }>(`${O(id)}/teilmodell?${new URLSearchParams(q)}`, { method: 'POST', body: datei })
export const planSvg = async (id: string, was: string, q: Record<string, string>) => (await ruf(`${O(id)}/plan/${was}?${new URLSearchParams(q)}`)).text()
export const liste = (id: string, name: string) => js<Werte[]>(`${O(id)}/plan/${name}.json`)
export const adresse = (id: string, rest: string) => `${IFC_BASIS}${O(id)}/${rest}`
export type Ansicht = { name: string; kamera: { p: number[]; z: number[]; ortho: boolean; zoom: number; oben?: number[] }; schnitte: unknown[]; verborgen: string[]; geschosse: string[] | null; darstellung: string; farbe: string; raeume: boolean; kategorien?: string[] }
export const ansichten = (id: string) => js<Ansicht[]>(`${O(id)}/ansichten`)
export const ansichtenSpeichern = (id: string, a: Ansicht[]) => js<Ansicht[]>(`${O(id)}/ansichten`, senden('PUT', a))

// STROM186: Sicherungen
export const sicherungen = () => js<Sicherung[]>('/sicherungen')
export const sicherungAblegen = (b: Blob) => js<{ datei: string }>('/sicherungen', { method: 'PUT', body: b })
export const sicherungAlle = async (zeichnungen: Record<string, unknown>) => (await ruf('/sicherung-alle', senden('POST', { zeichnungen }))).blob()
export const sicherungJetzt = (zeichnungen: Record<string, unknown>) => js<{ datei: string }>('/sicherung-alle', senden('POST', { zeichnungen, ablegen: true }))
export const sicherungLaden = (datei: string) => laden(`/sicherungen/${encodeURIComponent(datei)}`, datei)
export const sicherungZeichnung = (datei: string, objekt: string) => js<unknown>(`/sicherungen/${encodeURIComponent(datei)}?objekt=${encodeURIComponent(objekt)}`)
export const ausSicherung = (neu: string, sicherung: string, objekt: string) => js<Version>(`${O(neu)}/aus-sicherung`, senden('POST', { sicherung, objekt }))

// ---- gemeinsame Helfer
export const KATEGORIE: [Kategorie, string, string][] = [['waende', 'Wände', '#9aa3af'], ['fenster', 'Fenster', '#60a5fa'], ['tueren', 'Türen', '#a16207'], ['decken', 'Decken und Bekleidungen', '#cbd5e1'], ['dach', 'Dach', '#9a5b4b'], ['treppen', 'Treppen und Geländer', '#b45309'], ['tragwerk', 'Tragwerk und Schornstein', '#7c6f64'], ['raeume', 'Räume', '#eab308'], ['objekte', 'Objekte', '#0f766e'], ['auslaesse', 'Auslässe', '#c81e1e'], ['verteiler', 'Verteiler', '#7c3aed'], ['leitungen', 'Leitungen', '#ea580c'], ['gelaende', 'Gelände', '#65a30d'], ['punkte', 'Offene Punkte', '#db2777']]
export const KLASSE: Record<string, string> = {
  IfcWall: 'Wände', IfcSlab: 'Decken und Böden', IfcRoof: 'Dach', IfcDoor: 'Türen', IfcWindow: 'Fenster', IfcStair: 'Treppen', IfcBeam: 'Stürze und Träger', IfcChimney: 'Schornstein', IfcCovering: 'Bekleidungen', IfcRailing: 'Geländer',
  IfcPipeFitting: 'Rohranschlüsse', IfcAirTerminal: 'Luftauslässe', IfcSensor: 'Melder', IfcUnitaryControlElement: 'Regler', IfcCommunicationsAppliance: 'Sprechstellen', IfcElectricAppliance: 'Elektrogeräte', IfcCableCarrierSegment: 'Leerrohre', IfcDuctSegment: 'Lüftungsrohre', IfcAnnotation: 'Offene Punkte',
  IfcSpace: 'Räume', IfcBuildingElementProxy: 'Sonstiges', IfcSolarDevice: 'Solarmodule', IfcUnitaryEquipment: 'Geräte', IfcPipeSegment: 'Rohrleitungen', IfcCableSegment: 'Kabel', IfcOutlet: 'Steck- und Datendosen', IfcSwitchingDevice: 'Schalter',
  IfcLightFixture: 'Leuchten', IfcJunctionBox: 'Abzweigdosen', IfcElectricDistributionBoard: 'Verteiler', IfcFlowMeter: 'Zähler', IfcValve: 'Absperrhähne', IfcSpaceHeater: 'Heizkörper', IfcTank: 'Speicher', IfcSanitaryTerminal: 'Sanitärobjekte', IfcProtectiveDevice: 'Schutzgeräte', IfcColumn: 'Stützen', IfcFurniture: 'Möbel', IfcFilter: 'Filter', IfcPump: 'Pumpen', IfcElectricMotor: 'Motoren', IfcWasteTerminal: 'Abläufe', IfcAudioVisualAppliance: 'Kameras', IfcCableFitting: 'Klemmen',
}
export const klasseName = (k: string) => KLASSE[k] ?? k.replace(/^Ifc/, '')
export const TYPNAME: Record<string, string> = { kabel: 'Stromkabel', datenkabel: 'Datenkabel', rohr: 'Kaltwasserrohr', warmwasserrohr: 'Warmwasserrohr', heizungsrohr: 'Heizungsrohr', abwasserrohr: 'Abwasserrohr', gasrohr: 'Gasrohr', leerrohr: 'Leerrohr', luftkanal: 'Lüftungsrohr' }
/** Uebliche Hoehen als Vorgabe im Formular; Namen und Hoehen kommen vom Dienst */
export const HOEHE: Record<string, number> = {}
export function typenMerken(t: Typen) { for (const x of t.typen) { TYPNAME[x.typ] = x.name; HOEHE[x.typ] = x.hoehe_vorgabe } }
/** Gewerk -> passende Leitungsart */
export const LEITUNGSART: Record<string, string> = { EL: 'kabel', PV: 'kabel', DA: 'datenkabel', KW: 'rohr', WW: 'warmwasserrohr', HZ: 'heizungsrohr', AW: 'abwasserrohr', LU: 'luftkanal', GA: 'gasrohr' }
export const GEWERK: Record<string, string> = { EL: '#c81e1e', PV: '#b45309', DA: '#6d28d9', KW: '#1d4ed8', WW: '#be185d', AW: '#57534e', HZ: '#c2410c', LU: '#0f766e', GA: '#a16207' }
export const m2 = (v: number, n = 3) => { let t = Math.abs(v).toFixed(n); if (n === 3 && t.endsWith('0')) t = t.slice(0, -1); return `${v < 0 && Number(t) !== 0 ? '−' : ''}${t.replace('.', ',')}` }
export const zahl = (t: string): number | null => { const v = Number(t.trim().replace(',', '.')); return t.trim() !== '' && Number.isFinite(v) ? v : null }
export const SEITE: Record<Seite, string> = { N: 'Nord', NO: 'Nordost', O: 'Ost', SO: 'Südost', S: 'Süd', SW: 'Südwest', W: 'West', NW: 'Nordwest' }
export const kennung = () => crypto.randomUUID?.() ?? `${Date.now()}-${Math.random()}`

/** Teilmodell eines Bauteils; ohne Eintrag gehoert es zum Haus */
export const modellVon = (s: Sicht, g: string) => s.zuteil[g] ?? 'haus'
/** Sicht auf einen Teil des Modells. Raeume bleiben immer, sie geben allen Bereichen die Orte. */
export function auszug(s: Sicht, zeigt: (guid: string) => boolean): Sicht {
  const w = (l: { guid: string }[]) => l.filter((x) => zeigt(x.guid)); const f = <T extends { guid: string }>(l: T[]) => w(l) as T[]
  const auf = new Map(s.koerper.map((k) => [k.guid, k.wirt])); const offen = (g: string) => zeigt(g) && zeigt(auf.get(g) ?? g)
  return { ...s, koerper: s.koerper.filter((k) => k.klasse === 'IfcSpace' || zeigt(k.guid)), einbauten: f(s.einbauten), objekte: f(s.objekte), waende: f(s.waende), oeffnungen: s.oeffnungen.filter((o) => offen(o.guid)), treppen: f(s.treppen), dach: f(s.dach), bauteile: f(s.bauteile) }
}

/** STROM186: Gibt es dieses Bauteil in diesem Baustand? wann leer = heute. Dieselbe Regel wie im Dienst (ifc_stand._da). */
export function daIn(s: Sicht, wann: string): (guid: string) => boolean {
  if (!s.staende.length) return () => true
  const gebaut = s.staende.filter((x) => !x.geplant).map((x) => x.guid); const nr = new Map(gebaut.map((g, i) => [g, i])); const plan = new Set(s.staende.filter((x) => x.geplant).map((x) => x.guid)); const i = nr.get(wann) ?? gebaut.length - 1; const p = plan.has(wann)
  return (g) => { const q = s.zeiten[g]; if (!q) return true; if (p && q.ab === wann) return true; if (q.ab && (plan.has(q.ab) || (nr.get(q.ab) ?? -1) > i)) return false; if (q.bis && (nr.get(q.bis) ?? 1e9) <= i) return false; return !(p && q.abbruch?.includes(wann)) }
}
/** Das Haus zu einem Zeitpunkt, fuer alle Rubriken gleich */
export function nurDie(s: Sicht, da: (guid: string) => boolean): Sicht {
  const f = <T extends { guid: string }>(l: T[]) => l.filter((x) => da(x.guid)); const x = auszug(s, da); const wirt = new Map(s.koerper.map((k) => [k.guid, k.wirt])); const teile = new Set(s.verteiler.filter((v) => da(v.guid)).flatMap((v) => v.geraete.filter((g) => da(g.guid)).map((g) => g.guid)))
  return { ...x, koerper: f(s.koerper), raeume: f(s.raeume), oeffnungen: s.oeffnungen.filter((o) => da(wirt.get(o.guid) ?? o.guid)).map((o) => (da(o.guid) ? o : { ...o, art: 'durchgang' as const, name: `Lücke (${o.name})` })), verteiler: f(s.verteiler).map((v) => ({ ...v, geraete: v.geraete.filter((g) => teile.has(g.guid)) })), netz: { ...s.netz, offen: f(s.netz.offen), kanten: f(s.netz.kanten).filter((k) => da(k.von) && da(k.nach)), klemmen: f(s.netz.klemmen) }, stromkreise: s.stromkreise.map((k) => (k.bauteile.every(da) ? k : { ...k, bauteile: k.bauteile.filter(da) })) }
}
export const imStand = (s: Sicht, wann: string): Sicht => { if (!Object.keys(s.zeiten).length) return s; const da = daIn(s, wann); return Object.keys(s.zeiten).every(da) ? s : nurDie(s, da) }
/** Womit ein Stand verglichen wird: geplante mit heute, gebaute mit dem davor. null = erster Stand */
export function davor(s: Sicht, wann: string): string | null { const x = s.staende.find((q) => q.guid === wann); if (x?.geplant) return ''; const l = s.staende.filter((q) => !q.geplant); const i = x ? l.indexOf(x) : l.length - 1; return i > 0 ? l[i - 1].guid : null }
export const BAUFARBE = { neu: '#dc2626', weg: '#eab308', da: '#dfe3e8' }

export type Stelle = { raum: Raum; wand: Wand; links: number; hoehe: number }
/** Naechste Raumwand zu einem Punkt; n = Richtung in die Wand (optional) */
export function stelleFinden(raeume: Raum[], x: number, y: number, z: number | null, geschoss: string | null, n: Punkt2 | null, weite: number): Stelle | null {
  let best: Stelle | null = null; let d0 = weite
  for (const raum of raeume) {
    if (geschoss && raum.geschoss !== geschoss) continue
    if (z !== null && (z < raum.z0 - 0.05 || z > raum.z0 + raum.hoehe + 0.1)) continue
    for (const wand of raum.waende) {
      if (n && wand.normale[0] * n[0] + wand.normale[1] * n[1] < 0.9) continue
      const rx = (wand.rechts[0] - wand.links[0]) / wand.laenge; const ry = (wand.rechts[1] - wand.links[1]) / wand.laenge
      const px = x - wand.links[0]; const py = y - wand.links[1]; const t = px * rx + py * ry; const q = Math.abs(px * wand.normale[0] + py * wand.normale[1])
      if (t < -0.02 || t > wand.laenge + 0.02 || q >= d0) continue
      d0 = q; best = { raum, wand, links: Math.min(Math.max(t, 0), wand.laenge), hoehe: z === null ? 0 : z - raum.z0 }
    }
  }
  return best
}
export function merken(k: string, v: string) { try { window.localStorage.setItem(`strom-ifc-${k}`, v) } catch { /* Speicher gesperrt */ } }
export function gemerkt(k: string): string | null { try { return window.localStorage.getItem(`strom-ifc-${k}`) } catch { return null } }

/** Bedienhinweise auf Fingergeraeten: ohne Tastatur, "antippen" statt "anklicken" */
export const FINGER = typeof window !== 'undefined' && Boolean(window.matchMedia?.('(hover: none)').matches)
export const hinweistext = (t: string, finger = FINGER): string => !finger ? t : (t.match(/[^.!?]+[.!?]*/g) ?? [t]).map((s) => s.trim()).map((s) => s.replace(/,\s*[^,.]*\b(Alt|Esc|Enter|Umschalt|Strg)\b[^,.]*/g, '')).filter((s) => !/\b(Alt|Esc|Enter|Umschalt|Strg)\b/.test(s)).join(' ').replace(/anklicken/g, 'antippen').replace(/Klicks/g, 'Berührungen').replace(/klicken/g, 'tippen')

/** Datei auf dem Geraet speichern */
export async function laden(pfad: string, name: string) { const b = await (await ruf(pfad)).blob(); const a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = name; document.body.append(a); a.click(); a.remove(); window.setTimeout(() => URL.revokeObjectURL(a.href), 20000) }
const dateiname = (n: string) => n.replace(/[^\p{L}\p{N} ._-]+/gu, ' ').replace(/\s+/g, ' ').trim() || 'Hausmodell'
/** Seitenleiste "Objekt exportieren": die IFC-Datei, mit Fotos als ZIP */
export async function exportieren184(id: string, name: string): Promise<string> { const s = await stand(id); const fotos = (await sicht(id)).fotos.length; const n = `${dateiname(name)}_v${s.version}.${fotos ? 'zip' : 'ifc'}`; await laden(`${O(id)}/${fotos ? 'sicherung' : 'ifc'}`, n); return `Gespeichert: ${n}${fotos ? ` (IFC und ${fotos === 1 ? '1 Foto' : `${fotos} Fotos`})` : ''}` }
