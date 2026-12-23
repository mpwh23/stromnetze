// STROM182_IFC: Verbindung zum IFC-Dienst. Das IFC ist die Datenquelle, der Dienst rechnet und speichert.
export const IFC_BASIS = `${import.meta.env.BASE_URL.replace(/\/$/, '')}/ifc-api`

export const IFC_EREIGNIS = 'strom-ifc-sitzung'
export type Punkt2 = [number, number]
export type Punkt3 = [number, number, number]
export type Werte = Record<string, string | number | boolean | null>
export type Seite = 'N' | 'O' | 'S' | 'W'
export type Wand = { seite: Seite; code: string; links: Punkt2; rechts: Punkt2; laenge: number; normale: Punkt2 }
export type Raum = { guid: string; code: string; name: string; geschoss: string; z0: number; flaeche: number; umriss: Punkt2[]; waende: Wand[] }
export type Geschoss = { guid: string; name: string; okff: number }
export type WandTeil = { guid: string; name: string; geschoss: string; umriss: Punkt2[]; laengs: 'x' | 'y'; dicke: number; laenge: number; hoehe: number; fest: boolean; aussen: Seite[]; oeffnungen: string[] } // STROM183_IFC_BAUEN
export type Oeffnung = { guid: string; art: 'tuer' | 'fenster' | 'durchgang'; name: string; geschoss: string; min: Punkt3; max: Punkt3; loch?: [Punkt3, Punkt3]; inwand?: boolean }
export type Einbau = { guid: string; klasse: string; name: string; lage: Punkt3; eigenschaften: Werte; stromkreis: string | null; gewerk: string | null; seite: Seite | null; punkte: Punkt3[] | null }
export type Kreis = { guid: string; name: string; eigenschaften: Werte; bauteile: string[]; schutz: string | null }
export type Geraet = { guid: string; name: string; art: string; eigenschaften: Werte }
export type Verteilung = { guid: string; name: string; geschoss: string; geraete: Geraet[] }
export type Koerper = { guid: string; klasse: string; name: string; geschoss: string | null; herkunft: string | null; annahme: string | null; gruppen: string[]; farbe: [number, number, number, number]; einbau: boolean; wirt: string | null; v: number[]; f: number[] }
export type Sicht = { objekt: string; version: number; geschosse: Geschoss[]; raeume: Raum[]; oeffnungen: Oeffnung[]; waende: WandTeil[]; einbauten: Einbau[]; gewerke: { guid: string; kuerzel: string; name: string }[]; stromkreise: Kreis[]; verteiler: Verteilung[]; koerper: Koerper[] }
export type Bauteil = { guid: string; klasse: string; name: string; beschreibung: string | null; geschoss: string | null; material: string | null; lang: string | null; gruppen: string[]; einbau: Einbau | null; masse: Record<string, number> | null; eigenschaften: Record<string, Werte> }
export type Version = { version: number; zeit: string; wer: string; was: string; aenderungen: Record<string, number> }
export type Aenderung = { guid: string; klasse: string; name: string; was?: string[] }
export type Aenderungen = { neu: Aenderung[]; geaendert: Aenderung[]; geloescht: Aenderung[] }
export type Typ = { typ: string; breite: number; hoehe: number; tiefe: number; gewerk: string }
export type Typen = { typen: Typ[]; leitungen: string[]; schutz: string[]; herkunft: string[] }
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
/** true = Modell vorhanden, false = keins, null = nicht angemeldet oder Dienst nicht da */
export async function hatModell(id: string): Promise<boolean | null> {
  try { await ruf(`${O(id)}/verlauf`, {}, true); return true } catch (e) { return e instanceof IfcFehler && e.code === 404 ? false : null }
}
export const verlauf = (id: string) => js<Version[]>(`${O(id)}/verlauf`)
export const sicht = (id: string, version?: number) => js<Sicht>(`${O(id)}/ansicht${version ? `?version=${version}` : ''}`)
export const bauteil = (id: string, guid: string) => js<Bauteil>(`${O(id)}/bauteile/${encodeURIComponent(guid)}`)
export const aenderungen = (id: string, von: number, bis: number) => js<Aenderungen>(`${O(id)}/aenderungen?von=${von}&bis=${bis}`)
export const befehle = (id: string, basis: number, liste: Befehl[], was?: string) => js<Version & { ergebnis: string[] }>(`${O(id)}/befehle`, senden('POST', { basis, befehle: liste, was }))
export const listePruefen = (id: string, basis: number, text: string) => js<{ vorschau: Vorschau[] }>(`${O(id)}/befehle`, senden('POST', { basis, text, pruefen: true }))
export const listeSpeichern = (id: string, basis: number, text: string) => js<Version & { ergebnis: string[] }>(`${O(id)}/befehle`, senden('POST', { basis, text, was: 'Liste erfasst' }))
export const wiederherstellen = (id: string, basis: number, version: number) => js<Version>(`${O(id)}/wiederherstellen`, senden('POST', { basis, version }))
export const anlegen = (id: string, datei: Blob) => js<Version>(O(id), { method: 'PUT', body: datei })
export const importieren = (id: string, basis: number, datei: Blob, pruefen: boolean) => js<{ version: number; gespeichert: boolean; aenderungen: Aenderungen }>(`${O(id)}/import?basis=${basis}${pruefen ? '&pruefen=1' : ''}`, { method: 'POST', body: datei })
export const planSvg = async (id: string, was: string, q: Record<string, string>) => (await ruf(`${O(id)}/plan/${was}?${new URLSearchParams(q)}`)).text()
export const liste = (id: string, name: string) => js<Werte[]>(`${O(id)}/plan/${name}.json`)
export const adresse = (id: string, rest: string) => `${IFC_BASIS}${O(id)}/${rest}`
export type Ansicht = { name: string; kamera: { p: number[]; z: number[]; ortho: boolean; zoom: number }; schnitte: unknown[]; verborgen: string[]; geschosse: string[] | null; darstellung: string; farbe: string; raeume: boolean }
export const ansichten = (id: string) => js<Ansicht[]>(`${O(id)}/ansichten`)
export const ansichtenSpeichern = (id: string, a: Ansicht[]) => js<Ansicht[]>(`${O(id)}/ansichten`, senden('PUT', a))

// ---- gemeinsame Helfer
export const KURZ: Record<string, string> = { Kellergeschoss: 'KG', Erdgeschoss: 'EG', Obergeschoss: 'OG', Dachgeschoss: 'DG', Spitzboden: 'SP' }
export const KLASSE: Record<string, string> = {
  IfcWall: 'Wände', IfcSlab: 'Decken und Böden', IfcRoof: 'Dach', IfcDoor: 'Türen', IfcWindow: 'Fenster', IfcStair: 'Treppen', IfcBeam: 'Stürze und Träger', IfcChimney: 'Schornstein', IfcCovering: 'Bekleidungen', IfcRailing: 'Geländer',
  IfcSpace: 'Räume', IfcBuildingElementProxy: 'Sonstiges', IfcSolarDevice: 'Solarmodule', IfcUnitaryEquipment: 'Geräte', IfcPipeSegment: 'Rohrleitungen', IfcCableSegment: 'Kabel', IfcOutlet: 'Steck- und Datendosen', IfcSwitchingDevice: 'Schalter',
  IfcLightFixture: 'Leuchten', IfcJunctionBox: 'Abzweigdosen', IfcElectricDistributionBoard: 'Verteiler', IfcFlowMeter: 'Zähler', IfcValve: 'Absperrhähne', IfcSpaceHeater: 'Heizkörper', IfcTank: 'Speicher', IfcSanitaryTerminal: 'Sanitärobjekte', IfcProtectiveDevice: 'Schutzgeräte', IfcColumn: 'Stützen', IfcFurniture: 'Möbel',
}
export const klasseName = (k: string) => KLASSE[k] ?? k.replace(/^Ifc/, '')
export const TYPNAME: Record<string, string> = {
  steckdose: 'Steckdose', doppelsteckdose: 'Doppelsteckdose', herdanschluss: 'Herdanschluss', datendose: 'Datendose', schalter: 'Schalter', leuchte: 'Leuchte', abzweigdose: 'Abzweigdose', verteiler: 'Verteiler', stromzaehler: 'Stromzähler', wasserzaehler: 'Wasserzähler', absperrhahn: 'Absperrhahn', heizkoerper: 'Heizkörper', speicher: 'Speicher', waschbecken: 'Waschbecken',
  kabel: 'Stromkabel', datenkabel: 'Datenkabel', rohr: 'Wasserrohr', abwasserrohr: 'Abwasserrohr',
}
/** Uebliche Hoehen als Vorgabe im Formular */
export const HOEHE: Record<string, number> = { steckdose: 0.3, doppelsteckdose: 0.3, herdanschluss: 0.3, datendose: 0.3, schalter: 1.05, leuchte: 2.0, abzweigdose: 2.1, verteiler: 1.5, stromzaehler: 1.5, wasserzaehler: 1.0, absperrhahn: 1.0, heizkoerper: 0.45, speicher: 0.75, waschbecken: 0.85 }
export const GEWERK: Record<string, string> = { EL: '#c81e1e', PV: '#b45309', DA: '#6d28d9', KW: '#1d4ed8', WW: '#be185d', AW: '#57534e', HZ: '#c2410c', LU: '#0f766e' }
export const m2 = (v: number, n = 3) => { let t = Math.abs(v).toFixed(n); if (n === 3 && t.endsWith('0')) t = t.slice(0, -1); return `${v < 0 && Number(t) !== 0 ? '−' : ''}${t.replace('.', ',')}` }
export const zahl = (t: string): number | null => { const v = Number(t.trim().replace(',', '.')); return t.trim() !== '' && Number.isFinite(v) ? v : null }
export const SEITE: Record<Seite, string> = { N: 'Nord', O: 'Ost', S: 'Süd', W: 'West' }

export type Stelle = { raum: Raum; wand: Wand; links: number; hoehe: number }
/** Naechste Raumwand zu einem Punkt; n = Richtung in die Wand (optional) */
export function stelleFinden(raeume: Raum[], x: number, y: number, z: number | null, geschoss: string | null, n: Punkt2 | null, weite: number): Stelle | null {
  let best: Stelle | null = null; let d0 = weite
  for (const raum of raeume) {
    if (geschoss && raum.geschoss !== geschoss) continue
    if (z !== null && (z < raum.z0 - 0.05 || z > raum.z0 + 2.75)) continue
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
