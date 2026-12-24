// STROM184_FLUG: Ablauf der Uebergaenge zwischen Blueprint, Wanddetail und 3D Haus. Blende 0,75 s, Flug 2,5 s, Rueckflug 1,25 s, Blende 0,375 s.
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import type { Kamera, Pose, Szene } from './Szene'
import { innen, zuModell } from './geo'
import type { PlanGriff } from './Blueprint'
import type { WandGriff } from './Wandblatt'
import { gemerkt, merken, type Punkt2, type Sicht } from './api'

export type Gruppe = 'plan' | 'wand' | '3d' | 'andere'
export type Blende = { plan: number; wand: number; raum: boolean; ms: number }
export type Tempo = 'normal' | 'schnell' | 'aus'
const T = { ein: 750, flug: 2500, zurueck: 1250, aus: 375 }; const FLACH = 0.004
const warte = (ms: number) => new Promise<void>((r) => window.setTimeout(r, ms)); const bild = () => new Promise<void>((r) => requestAnimationFrame(() => requestAnimationFrame(() => r())))
export const flugTempo = (): Tempo => (gemerkt('flug') as Tempo) ?? 'normal'; export const setzeFlugTempo = (t: Tempo) => merken('flug', t)

export function useUebergang(ziel: Gruppe, sicht: Sicht | null, geschoss: string, wand: string, szene: React.RefObject<Szene | null>, plan: React.RefObject<PlanGriff | null>, blatt: React.RefObject<WandGriff | null>) {
  const [schau, setSchau] = useState<Gruppe>(ziel); const [blende, setBlende] = useState<Blende | null>(null); const lauf = useRef(0); const letzte = useRef<Kamera | null>(null); const jetzt = useRef({ sicht, geschoss, wand }); jetzt.current = { sicht, geschoss, wand }; const schauRef = useRef(schau)
  const poseOben = useCallback((s: Szene): Pose | null => { const g = plan.current; const r = g?.rect(); const { sicht: a, geschoss: n } = jetzt.current; const okff = a?.geschosse.find((x) => x.name === n)?.okff ?? 0; if (!g || !r || r.width < 20) return null; const l = g.lage(); const c = s.rect(); const m = zuModell(l, c.left + c.width / 2 - r.left, c.top + c.height / 2 - r.top); return s.poseOben(m[0], m[1], okff, c.height / l.s, l.dreh) }, [])
  const poseWand = useCallback((s: Szene): Pose | null => {
    const { sicht: a, wand: code } = jetzt.current; const raum = a?.raeume.find((x) => x.waende.some((w) => w.code === code)); const w = raum?.waende.find((x) => x.code === code); if (!raum || !w) return null; const g = blatt.current; const r = g?.rect(); const c = s.rect(); let u = w.laenge / 2; let h = raum.hoehe / 2; let hoehe = raum.hoehe + 1.1
    if (g && r && r.width > 20) { const l = g.lage(); u = l.cu + (c.left + c.width / 2 - r.left - l.w / 2) / l.s; h = l.ch - (c.top + c.height / 2 - r.top - l.h / 2) / l.s; hoehe = c.height / l.s }
    const k = u / w.laenge; const p: Punkt2 = [w.links[0] + (w.rechts[0] - w.links[0]) * k, w.links[1] + (w.rechts[1] - w.links[1]) * k]; let tief = 1.6      // freie Raumtiefe vor der Wand, sonst verdeckt z. B. der Schornstein die Sicht
    for (let i = 1; i < 10; i++) { const q: Punkt2 = [w.links[0] + (w.rechts[0] - w.links[0]) * i / 10, w.links[1] + (w.rechts[1] - w.links[1]) * i / 10]; let d = 0.3; while (d < tief && innen([q[0] - w.normale[0] * (d + 0.1), q[1] - w.normale[1] * (d + 0.1)], raum.umriss)) d += 0.1; tief = Math.min(tief, d) }
    return s.poseWand([p[0], p[1], raum.z0 + h], w.normale, hoehe, Math.max(tief - 0.05, 0.5))
  }, [])
  useLayoutEffect(() => {
    const von = schauRef.current; if (von === ziel) return; const nr = lauf.current += 1; const gilt = () => nr === lauf.current; const t = flugTempo(); const f = t === 'schnell' ? 0.45 : 1; const ruhig = t === 'aus' || window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    const s0 = szene.current; if (von === '3d' && s0 && !s0.faehrt()) letzte.current = s0.kamera()
    const fest = () => { schauRef.current = ziel; setSchau(ziel); setBlende(null); if (ziel === '3d') szene.current?.frei(letzte.current) }
    if (ruhig || von === 'andere' || ziel === 'andere' || !jetzt.current.sicht) { if (ziel === '3d' && s0 && (von === 'plan' || von === 'wand')) s0.frei(letzte.current); fest(); return }
    void (async () => {
      const decke = von === 'plan' ? { plan: 1, wand: 0 } : von === 'wand' ? { plan: 0, wand: 1 } : { plan: 0, wand: 0 }; setBlende({ ...decke, raum: true, ms: 0 }); const t0 = performance.now(); while (gilt() && !szene.current?.bereit() && performance.now() - t0 < 6000) await warte(40); await bild(); if (!gilt()) return
      const s = szene.current; if (!s?.bereit()) { fest(); return } const g = jetzt.current.geschoss
      const a = von === 'plan' ? poseOben(s) : von === 'wand' ? poseWand(s) : s.poseJetzt(); const b = ziel === 'plan' ? poseOben(s) : ziel === 'wand' ? poseWand(s) : s.poseHaus(letzte.current); if (!a || !b) { fest(); return }
      const wa = von === 'plan' ? FLACH : 1; const wb = ziel === 'plan' ? FLACH : 1; const ba = von === '3d' ? 1 : 0; const bb = ziel === '3d' ? 1 : 0; const vor = ziel === '3d' || von === 'plan'
      if (von !== '3d') { s.stelle(a, wa, ba, g); setBlende({ plan: 0, wand: 0, raum: true, ms: (von === 'plan' ? T.ein : T.aus) * f }); await warte((von === 'plan' ? T.ein : T.aus) * f); if (!gilt()) return }
      await new Promise<void>((ok) => s.fahre({ von: a, bis: b, dauer: (vor ? T.flug : T.zurueck) * f, wuchs: [wa, wb], blende: [ba, bb], geschoss: g, fertig: ok })); if (!gilt()) return
      if (ziel !== '3d') { setBlende({ plan: ziel === 'plan' ? 1 : 0, wand: ziel === 'wand' ? 1 : 0, raum: true, ms: T.aus * f }); await warte(T.aus * f + 30); if (!gilt()) return }
      schauRef.current = ziel; setSchau(ziel); setBlende(null); if (ziel === '3d') { s.frei(letzte.current) }
    })()
  }, [ziel])
  useEffect(() => () => { lauf.current += 1 }, [])
  return { schau, blende, abkuerzen: () => szene.current?.fahrtEnde() }
}
