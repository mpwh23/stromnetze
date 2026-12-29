// STROM189_TIPP: Hinweise beim Ueberfahren mit der Maus, einheitlich in der ganzen App.
// Quelle ist data-tipp, title, aria-label oder der <title> im SVG. Die langsame Anzeige des Browsers wird solange ausgesetzt. Touch bleibt ohne Hinweise.
import './tipp.css'
const WARTEN = 280; const NACH = 500
let feld: HTMLDivElement | null = null; let ziel: Element | null = null; let uhr = 0; let zuletzt = -1e9; let zurueck: (() => void)[] = []; let maus = { x: 0, y: 0 }
const KNOPF = 'button,[role=button],[role=tab],a,summary,label'

export type Fund = { el: Element; text: string }
const kindtitel = (e: Element) => (e instanceof SVGElement ? [...e.children].find((k) => k.tagName.toLowerCase() === 'title') : undefined)
/** Naechstes Element mit einem Hinweis, vom Ziel nach aussen */
export function finde(t: Element | null): Fund | null {
  for (let e = t; e && e !== document.body; e = e.parentElement) {
    const eigen = e.getAttribute('data-tipp'); if (eigen !== null) return eigen ? { el: e, text: eigen } : null
    const st = kindtitel(e)?.textContent?.trim(); if (st) return { el: e.closest(KNOPF) ?? e, text: e.closest(KNOPF)?.getAttribute('title')?.trim() || st }
    const ti = e.getAttribute('title')?.trim(); if (ti) return { el: e, text: ti }
    if (e.matches(KNOPF)) { const a = e.getAttribute('aria-label')?.trim(); if (a) return { el: e, text: a }; if (e.querySelector('svg')) { const x = (e.textContent ?? '').replace(/\s+/g, ' ').trim(); if (x) return { el: e, text: x } } }
  }
  return null
}
/** Titel im Umfeld stilllegen, damit der Browser keinen zweiten Hinweis zeigt; Ruecknahme beim Verlassen */
function stille(t: Element) {
  for (let e: Element | null = t; e && e !== document.body; e = e.parentElement) {
    const el = e; const v = el.getAttribute('title')
    if (v) { const name = !el.hasAttribute('aria-label') && !(el.textContent ?? '').trim(); if (name) el.setAttribute('aria-label', v); el.removeAttribute('title'); zurueck.push(() => { if (!el.hasAttribute('title')) el.setAttribute('title', v); if (name && el.getAttribute('aria-label') === v) el.removeAttribute('aria-label') }) }
    const k = kindtitel(el); if (k) for (const n of [...k.childNodes]) if (n.nodeType === 3 && n.nodeValue) { const w = n.nodeValue; n.nodeValue = ''; zurueck.push(() => { if (n.nodeValue === '') n.nodeValue = w }) }
  }
}
function weg() { window.clearTimeout(uhr); if (feld?.classList.contains('da')) { feld.classList.remove('da'); zuletzt = performance.now() } ziel = null; const l = zurueck; zurueck = []; l.forEach((f) => f()) }
function zeige(el: Element, text: string) {
  if (!el.isConnected) { weg(); return }
  if (!feld) { feld = document.createElement('div'); feld.className = 'strom-tipp'; feld.setAttribute('role', 'tooltip'); document.body.appendChild(feld) }
  feld.textContent = text; const an = el.closest('[data-tipp-an]') ?? el; let r = an.getBoundingClientRect()
  if (an instanceof SVGElement && (r.width > 90 || r.height > 90)) r = new DOMRect(maus.x - 6, maus.y - 6, 12, 22)
  const w = feld.offsetWidth; const h = feld.offsetHeight; const y = r.bottom + 7 + h <= window.innerHeight - 4 ? r.bottom + 7 : r.top - 7 - h
  feld.style.left = `${Math.round(Math.max(6, Math.min(r.left + r.width / 2 - w / 2, window.innerWidth - w - 6)))}px`; feld.style.top = `${Math.round(Math.max(4, y))}px`; feld.classList.add('da')
}
export function tippStarten() {
  const w = window as unknown as { stromTipp189?: boolean }; if (w.stromTipp189) return; w.stromTipp189 = true
  // Rutscht etwas unter die ruhende Maus (Drehen, neue Liste), kommt der Hinweis erst mit der naechsten Bewegung
  let ruht = false
  const ueber = (e: PointerEvent) => {
    if (e.pointerType === 'touch' || e.buttons) return
    if (e.type === 'pointerover' && e.clientX === maus.x && e.clientY === maus.y) { weg(); ruht = true; return }
    ruht = false; maus = { x: e.clientX, y: e.clientY }; const t = e.target instanceof Element ? e.target : null
    if (ziel && t && ziel.contains(t)) { const n = finde(t); if (!n || n.el === ziel || !ziel.contains(n.el)) return }
    weg(); const f = finde(t); if (!f || !t) return
    ziel = f.el; stille(t); uhr = window.setTimeout(() => zeige(f.el, f.text), performance.now() - zuletzt < NACH ? 40 : WARTEN)
  }
  document.addEventListener('pointerover', ueber, true)
  document.addEventListener('pointermove', (e) => { if (ruht && e.pointerType !== 'touch' && (e.clientX !== maus.x || e.clientY !== maus.y)) ueber(e); maus = { x: e.clientX, y: e.clientY } }, { capture: true, passive: true })
  document.documentElement.addEventListener('pointerleave', weg)
  for (const n of ['pointerdown', 'keydown', 'wheel', 'scroll']) document.addEventListener(n, weg, { capture: true, passive: true })
  window.addEventListener('blur', weg)
}
tippStarten()
