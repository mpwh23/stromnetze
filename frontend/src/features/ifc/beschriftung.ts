// STROM186_BESCHRIFTUNG: Beschriftungsstreifen und Belegungsplan eines Verteilers. Nur Rechnen und Text, damit es sich pruefen laesst.
import { m2, TYPNAME, type Geraet, type Sicht, type Verteilung } from './api'
import { netzAus, schutzText, type Netz } from './netz'

export type Feld = { guid: string | null; reihe: number; platz: number; te: number; text: string; auto: string; schutz: string; fi: string | null; art: string }
export type Streifenmass = { te: number; hoehe: number; plaetze: number; schutz: boolean; nummer: boolean; fi: boolean }
export const MASS: Streifenmass = { te: 17.5, hoehe: 14, plaetze: 12, schutz: true, nummer: true, fi: true }
const N = (g: Geraet, k: string, d = 1) => Number(g.eigenschaften[k] ?? d) || d
const LANG0: Record<string, string> = { FI: 'Fehlerstromschutz', 'ÜBERSPANNUNG': 'Überspannungsschutz', HAUPTSCHALTER: 'Hauptschalter' }; const lang = (a: string): string | undefined => LANG0[a.toUpperCase()]
export const artVon = (g: Geraet) => { const a = String(g.eigenschaften.Art ?? g.art); return a.length > 5 ? a.charAt(0) + a.slice(1).toLowerCase() : a }
const FARBE = ['#2563eb', '#16a34a', '#ea580c', '#9333ea', '#0891b2', '#ca8a04']

/** Der FI, hinter dem ein Geraet im Netzplan haengt */
export function fiVor(n: Netz, guid: string): string | null {
  const art = (g: string) => String(n.knotenVon.get(g)?.kinder.find((c) => c.guid === g)?.werte.Art ?? '').toUpperCase(); if (art(guid) === 'FI/LS' || art(guid) === 'FI') return guid
  const da = new Set([guid]); let l = [guid]; for (let t = 0; t < 6 && l.length; t += 1) { const v: string[] = []; for (const g of l) for (const k of n.kanten) if (k.nach === g && !da.has(k.von)) { if (art(k.von) === 'FI') return k.von; da.add(k.von); v.push(k.von) } l = v } return null
}
export function felder(s: Sicht, v: Verteilung, plaetze = 12): Feld[][] {
  const n = netzAus(s); const kreis = new Map(s.stromkreise.filter((k) => k.schutz).map((k) => [k.schutz!, k])); const reihen = Math.max(1, ...v.geraete.map((g) => N(g, 'Reihe'))); const aus: Feld[][] = []
  for (let r = 1; r <= reihen; r += 1) {
    const l: Feld[] = []; for (let i = 1; i <= plaetze; i += 1) {
      const g = v.geraete.find((x) => N(x, 'Reihe') === r && N(x, 'Platz') === i); if (!g) { l.push({ guid: null, reihe: r, platz: i, te: 1, text: '', auto: '', schutz: '', fi: null, art: '' }); continue }
      const te = Math.min(N(g, 'Breite_TE'), plaetze - i + 1); const a = artVon(g); const auto = kreis.get(g.guid)?.name ?? lang(a) ?? g.name; const eigen = String(g.eigenschaften.Beschriftung ?? '').trim(); l.push({ guid: g.guid, reihe: r, platz: i, te, text: eigen || auto, auto, schutz: [a === 'LS' || lang(a) === auto && a !== 'FI' ? '' : a, schutzText(g.eigenschaften, g.art)].filter(Boolean).join(' '), fi: fiVor(n, g.guid), art: a }); i += te - 1
    } aus.push(l)
  } return aus
}

export type Messen = (text: string, fett: boolean) => number      // Breite in em
/** Groesste Schrift, mit der der Text in das Feld passt; Umbruch an Leerzeichen, notfalls im Wort */
export function einpassen(text: string, b: number, h: number, messen: Messen, max = 3, min = 1.2): { gr: number; zeilen: string[] } {
  const w = text.trim().split(/\s+/).filter(Boolean); if (!w.length) return { gr: max, zeilen: [] }
  for (let gr = max; ; gr = Math.round((gr - 0.1) * 10) / 10) {
    const letzte = gr <= min + 1e-6; const z: string[] = []; let geht = true
    for (let x of w) {
      const v = z[z.length - 1]; if (v !== undefined && messen(`${v} ${x}`, true) * gr <= b) { z[z.length - 1] = `${v} ${x}`; continue }
      if (messen(x, true) * gr > b) { if (!letzte && gr > 1.6) { geht = false; break } while (messen(x, true) * gr > b && x.length > 1) { let k = x.length - 1; while (k > 1 && messen(`${x.slice(0, k)}-`, true) * gr > b) k -= 1; z.push(`${x.slice(0, k)}-`); x = x.slice(k) } }
      z.push(x)
    }
    if (geht && z.length * gr * 1.14 <= h) return { gr, zeilen: z }
    if (letzte) { const m = Math.max(1, Math.floor(h / gr / 1.14)); const k = z.slice(0, m); if (z.length > m) k[m - 1] = `${k[m - 1].replace(/-$/, '').slice(0, -1)}…`; return { gr, zeilen: k } }
  }
}
export const sauber = (t: string) => t.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!)
const r2 = (v: number) => Math.round(v * 100) / 100
/** Seiten A4 quer in echter Groesse, 1 Einheit = 1 mm */
export function streifen(l: { name: string; reihen: Feld[][] }[], m: Streifenmass, messen: Messen): string[] {
  const B = m.te * m.plaetze; const X = Math.max((297 - B) / 2, 5); const seiten: string[] = []; let inhalt = ''; let y = 14
  const kopf = `<text x="${r2(X)}" y="8" font-size="2.6" fill="#64748b">Beim Drucken „Tatsächliche Größe“ oder 100 % wählen. Diese Linie ist 100 mm lang:</text><path d="M${r2(X + 118)} 7.2h100M${r2(X + 118)} 6v2.4M${r2(X + 218)} 6v2.4" stroke="#64748b" stroke-width=".2" fill="none"/>`
  const ab = () => { if (inhalt) seiten.push(`<svg xmlns="http://www.w3.org/2000/svg" width="297mm" height="210mm" viewBox="0 0 297 210" font-family="Arial, Helvetica, sans-serif">${kopf}${inhalt}</svg>`); inhalt = ''; y = 14 }
  for (const v of l) v.reihen.forEach((felder0, nr) => {
    if (y + m.hoehe + 8 > 204) ab(); const o = y + 4; const fis = [...new Set(v.reihen.flat().map((f) => f.fi).filter(Boolean))]; inhalt += `<text x="${r2(X)}" y="${r2(y + 2.6)}" font-size="2.4" fill="#64748b">${sauber(v.name)}, Reihe ${nr + 1}</text><g><rect x="${r2(X)}" y="${r2(o)}" width="${r2(B)}" height="${r2(m.hoehe)}" fill="#fff" stroke="#111" stroke-width=".15"/>`
    for (const f of felder0) {
      const x = X + (f.platz - 1) * m.te; const b = f.te * m.te; if (f.platz > 1) inhalt += `<path d="M${r2(x)} ${r2(o)}v${r2(m.hoehe)}" stroke="#111" stroke-width=".15"/>`; if (!f.guid) continue
      const oben = m.nummer ? 2.5 : 0.8; const unten = (m.schutz && f.schutz ? 2.7 : 0.6) + (m.fi && f.fi ? 1 : 0); const h = m.hoehe - oben - unten; const t = einpassen(f.text, b - 1.4, h, messen, Math.min(3.2, h)); const z = t.gr * 1.14; const y0 = o + oben + (h - z * t.zeilen.length) / 2
      if (m.nummer) inhalt += `<text x="${r2(x + 0.7)}" y="${r2(o + 2.1)}" font-size="1.7" fill="#475569">${f.reihe}.${f.platz}</text>`
      t.zeilen.forEach((q, i) => { inhalt += `<text x="${r2(x + b / 2)}" y="${r2(y0 + z * i + t.gr * 0.86)}" font-size="${t.gr}" font-weight="700" text-anchor="middle">${sauber(q)}</text>` })
      if (m.schutz && f.schutz) inhalt += `<text x="${r2(x + b / 2)}" y="${r2(o + m.hoehe - (m.fi && f.fi ? 1.7 : 0.8))}" font-size="1.9" text-anchor="middle" fill="#334155">${sauber(f.schutz)}</text>`
      if (m.fi && f.fi) inhalt += `<rect x="${r2(x + 0.2)}" y="${r2(o + m.hoehe - 1)}" width="${r2(b - 0.4)}" height=".9" fill="${FARBE[fis.indexOf(f.fi) % FARBE.length]}"/>`
    }
    inhalt += '</g>'; y = o + m.hoehe + 6
  }); ab(); return seiten
}

export type Zeile = { platz: string; geraet: string; fi: string; kreis: string; raeume: string; teile: string; leitung: string }
const MEHRZAHL: Record<string, string> = { steckdose: 'Steckdosen', doppelsteckdose: 'Doppelsteckdosen', dreifachsteckdose: 'Dreifachsteckdosen', leuchte: 'Leuchten', wandleuchte: 'Wandleuchten', schalter: 'Schalter', wechselschalter: 'Wechselschalter', rauchmelder: 'Rauchmelder', abzweigdose: 'Abzweigdosen' }
export function belegungsplan(s: Sicht, v: Verteilung): Zeile[] {
  const l = felder(s, v, 48).flat().filter((f) => f.guid); const platz = new Map(l.map((f) => [f.guid!, `${f.reihe}.${f.platz}`])); const raum = new Map(s.raeume.map((r) => [r.code, r.name]))
  return l.map((f) => {
    const g = v.geraete.find((x) => x.guid === f.guid)!; const k = s.stromkreise.find((x) => x.schutz === f.guid); const e = k ? s.einbauten.filter((x) => k.bauteile.includes(x.guid)) : []; const da = e.filter((x) => !x.punkte); const z = new Map<string, number>(); da.forEach((x) => { const t = String(x.eigenschaften.Typ); z.set(t, (z.get(t) ?? 0) + 1) }); const ob = k ? s.objekte.filter((x) => k.bauteile.includes(x.guid)) : []
    const lang = e.filter((x) => x.punkte).reduce((a, x) => a + (Number(x.eigenschaften.Laenge) || 0), 0); const fi = f.fi && f.fi !== f.guid ? platz.get(f.fi) ?? '' : ''
    return { platz: `${f.reihe}.${f.platz}`, geraet: [artVon(g), schutzText(g.eigenschaften, g.art)].filter(Boolean).join(' '), fi, kreis: k ? (f.text !== f.auto ? `${k.name} (${f.text})` : k.name) : f.text, raeume: [...new Set(da.map((x) => raum.get(String(x.eigenschaften.Raum)) ?? ''))].filter(Boolean).join(', '), teile: [...[...z].map(([t, n]) => (n > 1 ? `${n} ${MEHRZAHL[t] ?? `× ${TYPNAME[t] ?? t}`}` : TYPNAME[t] ?? t)), ...ob.map((x) => x.name)].join(', '), leitung: [String(k?.eigenschaften.Leitung ?? '') || [...new Set(e.filter((x) => x.punkte && x.eigenschaften.Kabel).map((x) => String(x.eigenschaften.Kabel)))].join(', '), lang ? `${m2(lang, 1)} m` : ''].filter(Boolean).join(', ') }
  })
}
export function planHtml(s: Sicht, projekt: string, l: Verteilung[], datum: string): string {
  return l.map((v) => { const z = belegungsplan(s, v); const ort = s.einbauten.find((e) => e.guid === v.guid); const r = s.raeume.find((x) => x.code === ort?.eigenschaften.Raum)?.name; return `<section><header><div><h1>Belegungsplan ${sauber(v.name)}</h1><p>${sauber([projekt, r, v.geschoss].filter(Boolean).join(' · '))}</p></div><p class="r">Stand ${sauber(datum)}<br>Modell Version ${s.version}</p></header><table><thead><tr><th>Platz</th><th>Gerät</th><th>FI</th><th>Stromkreis</th><th>Räume</th><th>Angeschlossen</th><th>Leitung</th></tr></thead><tbody>${z.map((q) => `<tr><td>${q.platz}</td><td>${sauber(q.geraet)}</td><td>${q.fi}</td><td><b>${sauber(q.kreis)}</b></td><td>${sauber(q.raeume)}</td><td>${sauber(q.teile)}</td><td>${sauber(q.leitung).replace(/ (?=\d)/g, '\u00a0')}</td></tr>`).join('')}</tbody></table>${z.length ? '' : '<p>In diesem Verteiler sitzt noch kein Gerät.</p>'}<footer>Platz = Reihe.Stelle, von oben und von links gezählt. Spalte FI: Platz des Fehlerstromschutzschalters davor, wie im Netzplan eingezeichnet.</footer></section>` }).join('')
}
export const PLANSTIL = '@page{size:210mm 297mm;margin:14mm 13mm}body{font:9.5pt/1.35 Arial,Helvetica,sans-serif;color:#111;margin:0}section+section{break-before:page}header{display:flex;justify-content:space-between;align-items:flex-end;border-bottom:.5mm solid #111;padding-bottom:2mm;margin-bottom:3mm}h1{font-size:15pt;margin:0}p{margin:1mm 0 0;color:#444}.r{text-align:right;font-size:8pt}table{border-collapse:collapse;width:100%}th{text-align:left;font-size:8pt;color:#444;border-bottom:.3mm solid #111;padding:1mm 1.5mm}td{border-bottom:.15mm solid #bbb;padding:1.3mm 1.5mm;vertical-align:top}tr{break-inside:avoid}thead{display:table-header-group}td:first-child{white-space:nowrap;font-weight:700}footer{margin-top:4mm;font-size:7.5pt;color:#555}'
export const streifenHtml = (seiten: string[]) => `<style>@page{size:297mm 210mm;margin:0}html,body{margin:0}svg{display:block;break-after:page}svg:last-child{break-after:auto}</style>${seiten.join('')}`
