// STROM182_IFC_SZENE: 3D-Szene des IFC-Viewers. Weltkoordinaten = IFC: x nach Westen, y nach Sueden, z nach oben, Meter.
import * as THREE from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js'
import { m2, type Koerper, type Punkt3, type Raum, type Sicht } from './api'

export type Darstellung = 'schattiert' | 'flaechen' | 'transparent' | 'draht' | 'weiss'
export type Schnitt = { id: number; n: Punkt3; pos: number; aktiv: boolean; gruppe?: 'box' }
export type Werkzeug = 'auswahl' | 'abstand' | 'laser' | 'winkel' | 'flaeche' | 'schnittflaeche' | 'setzen'
export type Messung = { id: number; art: string; punkte: Punkt3[]; text: string; linie: Punkt3[]; ort: Punkt3 }
export type Treffer = { guid: string; punkt: Punkt3; normale: Punkt3 }
export type Kamera = { p: number[]; z: number[]; ortho: boolean; zoom: number; oben?: number[] }
export type Drehung = 'links' | 'rechts' | 'hoch' | 'runter' | 'rollLinks' | 'rollRechts'
const HOCH = new THREE.Vector3(0, 0, 1)
/** naechste Hauptachse */
const achse = (v: THREE.Vector3) => { const a = [Math.abs(v.x), Math.abs(v.y), Math.abs(v.z)]; const i = a.indexOf(Math.max(...a)); return new THREE.Vector3().setComponent(i, Math.sign(v.getComponent(i)) || 1) }
export type Rueckruf = {
  auswahl: (guid: string | null, mehr: boolean) => void
  doppel: (guid: string) => void
  messungen: (m: Messung[]) => void
  hinweis: (t: string) => void
  schnitte: (s: Schnitt[]) => void
  setzen: (t: Treffer) => void
  gehen: (an: boolean) => void
  kontext?: (t: Treffer | null, x: number, y: number) => void
  marke?: (guid: string) => void
}
/** Vollstaendige Kameralage: Blickpunkt, Drehung, sichtbare Hoehe am Blickpunkt (m), Oeffnungswinkel, Raum davor (m, davor abgeschnitten) */
export type Pose = { m: THREE.Vector3; q: THREE.Quaternion; h: number; fov: number; vor: number; rand: number }
export type Fahrt = { von: Pose; bis: Pose; dauer: number; wuchs: [number, number]; blende: [number, number]; geschoss: string | null; fertig: () => void }
type Teil = { k: Koerper; netz: THREE.Mesh<THREE.BufferGeometry, THREE.MeshLambertMaterial>; kanten: THREE.LineSegments<THREE.EdgesGeometry, THREE.LineBasicMaterial>; mitte: THREE.Vector3; box: THREE.Box3 }

const V = (p: ArrayLike<number>) => new THREE.Vector3(p[0], p[1], p[2])
const A = (v: THREE.Vector3): Punkt3 => [v.x, v.y, v.z]
const WAHL = new THREE.Color('#f97316')
const glatt = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2)
export const ANSICHT: Record<string, Punkt3> = { oben: [0, 0, 1], unten: [0, 0, -1], nord: [0, -1, 0], sued: [0, 1, 0], ost: [-1, 0, 0], west: [1, 0, 0], iso: [-0.8, 1, 0.75], iso2: [0.8, -1, 0.75] }

export class Szene {
  private r: THREE.WebGLRenderer
  private s = new THREE.Scene()
  private persp = new THREE.PerspectiveCamera(50, 1, 0.05, 400)
  private orth = new THREE.OrthographicCamera(-5, 5, 5, -5, -200, 400)
  private kam: THREE.PerspectiveCamera | THREE.OrthographicCamera = this.persp
  private o: OrbitControls
  private teile = new Map<string, Teil>()
  private wurzel = new THREE.Group()
  private stirn = new THREE.DirectionalLight('#ffffff', 0.9)
  private deckel = new THREE.Group()
  private hilfe = new THREE.Group()
  private griffe = new THREE.Group()
  private marke: THREE.Mesh
  private schilder: HTMLDivElement
  private etiketten: { el: HTMLDivElement; ort: THREE.Vector3; art: 'raum' | 'mass' | 'punkt'; guid?: string }[] = []
  private bild = 0
  private ende = false
  private flug: { t0: number; dauer: number; von: THREE.Vector3; bis: THREE.Vector3; zv: THREE.Vector3; zb: THREE.Vector3; zoomV: number; zoomB: number; q?: { von: THREE.Quaternion; bis: THREE.Quaternion; oben: THREE.Vector3 } } | null = null
  private parallel = false      // gewuenschte Projektion; Kamerafahrt und Begehen brauchen zwischendurch die perspektivische Kamera
  private wahl = new Set<string>()
  private unter: string | null = null
  private sichtbar: (k: Koerper) => boolean = () => true
  private versatz: (g: string | null) => number = () => 0
  private darst: Darstellung = 'schattiert'
  private farbe: (k: Koerper) => string | null = () => null
  private schnitte: Schnitt[] = []
  private ebenen: THREE.Plane[] = []
  private werkzeug: Werkzeug = 'auswahl'
  private messpunkte: Punkt3[] = []
  private messungen: Messung[] = []
  private zaehler = 1
  private zeigen = { raumnamen: false, kanten: true, deckel: true, fang: true }
  private raeume: Raum[] = []
  private drueck: { x: number; y: number; t: number; griff: Schnitt | null; start: number } | null = null
  private geht: { tasten: Set<string>; yaw: number; pitch: number; t: number; boden: number } | null = null
  private beob: ResizeObserver
  private box = new THREE.Box3()
  onKamera: ((q: THREE.Quaternion, p: THREE.Vector3) => void) | null = null
  private fahrt: (Fahrt & { t0: number }) | null = null
  private wuchs = 1
  private blende = 1
  private nurGeschoss: string | null = null
  private okff = new Map<string, number>()
  private marken: { guid: string; ort: Punkt3; text: string; art: string }[] = []
  private rechts: { x: number; y: number } | null = null
  private nord: [number, number] = [0, -1]
  private rand = 0      // Breite des Baums links, das Bild rueckt um die Haelfte nach rechts
  private randAnteil = 1
  private gesehen = false

  constructor(private halter: HTMLElement, private cb: Rueckruf) {
    this.r = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'low-power' })
    this.r.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2)); this.r.localClippingEnabled = true; this.r.setClearColor('#eef3f8')
    this.r.domElement.className = 'ifc-bild'; this.r.domElement.tabIndex = 0; halter.appendChild(this.r.domElement)
    this.schilder = document.createElement('div'); this.schilder.className = 'ifc-schilder'; halter.appendChild(this.schilder)
    for (const k of [this.persp, this.orth]) { k.up.set(0, 0, 1); k.position.set(-10, 22, 12) }
    this.s.add(new THREE.HemisphereLight('#ffffff', '#b8c2cf', 1.9)); const l = new THREE.DirectionalLight('#ffffff', 1.0); l.position.set(-6, 9, 14); this.s.add(l); const l2 = new THREE.DirectionalLight('#ffffff', 0.5); l2.position.set(8, -12, 5); this.s.add(l2)
    this.s.add(this.stirn, this.stirn.target, this.wurzel, this.deckel, this.hilfe, this.griffe)
    this.marke = new THREE.Mesh(new THREE.SphereGeometry(1, 12, 8), new THREE.MeshBasicMaterial({ color: '#16a34a', depthTest: false })); this.marke.renderOrder = 20; this.marke.visible = false; this.s.add(this.marke)
    this.o = new OrbitControls(this.kam, this.r.domElement); this.o.zoomToCursor = true; this.o.enableDamping = false; this.o.screenSpacePanning = true; this.o.minDistance = 0.3; this.o.maxDistance = 120
    this.o.mouseButtons = { LEFT: THREE.MOUSE.ROTATE, MIDDLE: THREE.MOUSE.PAN, RIGHT: THREE.MOUSE.PAN }
    this.o.addEventListener('change', this.neu)
    const c = this.r.domElement
    c.addEventListener('pointerdown', this.runter, true); c.addEventListener('pointermove', this.bewegt); c.addEventListener('pointerup', this.hoch); c.addEventListener('dblclick', this.doppelt); c.addEventListener('pointerleave', this.weg); c.addEventListener('contextmenu', (e) => { e.preventDefault(); const d = this.rechts; this.rechts = null; if (d && Math.hypot(e.clientX - d.x, e.clientY - d.y) < 5 && !this.geht && this.werkzeug === 'auswahl') this.cb.kontext?.(this.treffer(this.strahl(e)), e.clientX, e.clientY) })
    window.addEventListener('keydown', this.taste); window.addEventListener('keyup', this.tasteHoch)
    this.beob = new ResizeObserver(this.groesse); this.beob.observe(halter); this.groesse()
  }

  zerstoeren() {
    this.ende = true; cancelAnimationFrame(this.bild); this.beob.disconnect(); this.o.dispose(); window.removeEventListener('keydown', this.taste); window.removeEventListener('keyup', this.tasteHoch)
    this.leeren(this.luftgruppe); this.leeren(this.wurzel); this.leeren(this.deckel); this.leeren(this.hilfe); this.leeren(this.griffe); this.r.dispose(); this.r.forceContextLoss(); this.r.domElement.remove(); this.schilder.remove()
  }
  private leeren(g: THREE.Group) { g.traverse((o) => { const q = o as THREE.Mesh; q.geometry?.dispose(); const mt = q.material; if (Array.isArray(mt)) mt.forEach((x) => x.dispose()); else mt?.dispose() }); g.clear() }
  private groesse = () => {
    const b = Math.max(this.halter.clientWidth, 10); const h = Math.max(this.halter.clientHeight, 10); this.r.setSize(b, h, false)
    this.persp.aspect = b / h; this.persp.updateProjectionMatrix(); const s = (this.orth.top - this.orth.bottom) / 2; this.orth.left = -s * b / h; this.orth.right = s * b / h; this.orth.updateProjectionMatrix(); this.schub(); this.neu()
  }
  private schub() { const b = Math.max(this.halter.clientWidth, 10); const h = Math.max(this.halter.clientHeight, 10); const x = -this.rand / 2 * this.randAnteil; for (const k of [this.persp, this.orth]) { if (Math.abs(x) < 0.5) k.clearViewOffset(); else k.setViewOffset(b, h, x, 0, b, h) } }
  setzeRand(px: number) { if (this.rand === px) return; this.rand = px; this.schub(); this.neu() }
  private breitenanteil() { const b = Math.max(this.halter.clientWidth, 10); return Math.max(1 - this.rand / b, 0.35) }

  // ---- Modell
  laden(a: Sicht) {
    const alt = new Set(this.teile.keys()); this.raeume = a.raeume; this.okff = new Map(a.geschosse.map((g) => [g.name, g.okff])); this.nord = a.nord
    for (const k of a.koerper) {
      const v = this.teile.get(k.guid)
      if (v && v.k.v.length === k.v.length && v.k.v.every((x, i) => x === k.v[i]) && JSON.stringify(v.k.farben) === JSON.stringify(k.farben)) { v.k = k; alt.delete(k.guid); continue }   // unveraendert: Netz behalten
      if (v) this.raus(k.guid)
      alt.delete(k.guid)
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(k.v, 3)); g.setIndex(k.f)
      const flach = g.toNonIndexed(); g.dispose(); flach.computeVertexNormals(); flach.computeBoundingBox(); flach.computeBoundingSphere()
      if (k.farben) { const c = new Float32Array(k.f.length * 4); const q = new THREE.Color(); let i = 0; for (const [r, gr, bl, t, n] of k.farben) { q.setRGB(r, gr, bl, THREE.SRGBColorSpace); for (let v = 0; v < n * 3 && i < c.length; v += 1) { c.set([q.r, q.g, q.b, 1 - t], i); i += 4 } } flach.setAttribute('color', new THREE.BufferAttribute(c, 4)) }      // STROM185: eigene Farbe je Teil
      const netz = new THREE.Mesh(flach, new THREE.MeshLambertMaterial({ side: THREE.DoubleSide, clippingPlanes: this.ebenen, polygonOffset: true, polygonOffsetFactor: 1, polygonOffsetUnits: 1 })); netz.userData.guid = k.guid
      const kanten = new THREE.LineSegments(new THREE.EdgesGeometry(flach, k.fein ? 55 : 25), new THREE.LineBasicMaterial({ color: '#334155', transparent: true, opacity: 0.55, clippingPlanes: this.ebenen })); netz.add(kanten); this.wurzel.add(netz)
      const b = flach.boundingBox!.clone(); this.teile.set(k.guid, { k, netz, kanten, box: b, mitte: b.getCenter(new THREE.Vector3()) })
    }
    for (const g of alt) this.raus(g)
    this.box.makeEmpty(); for (const t of this.teile.values()) if (t.k.klasse !== 'IfcSpace') this.box.union(t.box)
    this.zeichnen()
  }
  private raus(g: string) { const t = this.teile.get(g); if (!t) return; this.wurzel.remove(t.netz); t.netz.geometry.dispose(); t.netz.material.dispose(); t.kanten.geometry.dispose(); t.kanten.material.dispose(); this.teile.delete(g) }
  grenzen(guids?: string[]): THREE.Box3 {
    const b = new THREE.Box3()
    for (const t of this.teile.values()) if (guids ? guids.includes(t.k.guid) : t.netz.visible) { const q = t.box.clone(); q.translate(t.netz.position); b.union(q) }
    return b.isEmpty() ? this.box.clone() : b
  }

  setzeAnzeige(p: { sichtbar: (k: Koerper) => boolean; versatz: (g: string | null) => number; darstellung: Darstellung; farbe: (k: Koerper) => string | null; raumnamen: boolean; deckel: boolean; fang: boolean }) {
    this.sichtbar = p.sichtbar; this.versatz = p.versatz; this.darst = p.darstellung; this.farbe = p.farbe; this.zeigen = { ...this.zeigen, raumnamen: p.raumnamen, deckel: p.deckel, fang: p.fang }; this.zeichnen()
  }
  private blassTeile = new Set<string>()
  setzeBlass(g: Set<string>) { this.blassTeile = g; this.zeichnen() }
  private luftgruppe = new THREE.Group()
  /** Leitungen aus dem Netzplan, die noch keinen Weg haben */
  setzeLuftlinien(l: { a: Punkt3; b: Punkt3; farbe: string }[]) {
    this.leeren(this.luftgruppe); if (!this.luftgruppe.parent) this.s.add(this.luftgruppe)
    for (const q of l) { const g = new THREE.BufferGeometry().setFromPoints([V(q.a), V(q.b)]); const m = new THREE.LineDashedMaterial({ color: q.farbe, dashSize: 0.12, gapSize: 0.1, depthTest: false, transparent: true, opacity: 0.9 }); const z = new THREE.Line(g, m); z.computeLineDistances(); z.renderOrder = 6; this.luftgruppe.add(z) }
    this.neu()
  }
  setzeAuswahl(g: string[]) { this.wahl = new Set(g); this.zeichnen(false) }
  /** Hoehe des Bauteils (Wandwachstum beim Flug) und Abstand der Geschosse */
  private stellen(t: Teil) { const v = this.versatz(t.k.geschoss); const w = this.wuchs; if (w >= 1) { if (t.netz.scale.z !== 1) t.netz.scale.z = 1; t.netz.position.z = v; return } const b = this.okff.get(t.k.geschoss ?? '') ?? 0; t.netz.scale.z = Math.max(w, 0.004); t.netz.position.z = b * (1 - t.netz.scale.z) + v * w }
  private anstrich(t: Teil) {
    const w = this.wahl.has(t.k.guid); const u = this.unter === t.k.guid; const mt = t.netz.material; const raum = t.k.klasse === 'IfcSpace'; const f = this.farbe(t.k)
    mt.color.set(this.darst === 'weiss' && !f ? '#f4f5f7' : f ?? new THREE.Color().setRGB(t.k.farbe[0], t.k.farbe[1], t.k.farbe[2], THREE.SRGBColorSpace))
    let d = 1 - t.k.farbe[3]; if (raum) d = 0.22; else if (this.darst === 'transparent') d = t.k.einbau ? 0.95 : 0.16; else if (this.darst === 'draht') d = 0.02; else if (t.k.klasse === 'IfcRoof' || t.k.klasse === 'IfcCovering') d = 1
    const geist = this.blassTeile.has(t.k.guid); if (geist) d = Math.min(d, this.darst === 'draht' ? 0.02 : 0.13); const bunt = Boolean(t.k.farben) && !f && !w && this.darst !== 'weiss'; if (mt.vertexColors !== bunt) { mt.vertexColors = bunt; mt.needsUpdate = true } if (bunt) mt.color.set('#ffffff')
    if (w) { mt.color.lerp(WAHL, 0.75); d = Math.max(d, 0.55) }
    if (this.nurGeschoss !== null && (t.k.geschoss !== this.nurGeschoss || t.k.klasse === 'IfcRoof')) { d *= this.blende; t.netz.visible = this.blende > 0.02 && this.sichtbar(t.k) }
    mt.emissive.set(w ? '#7c2d12' : u ? '#334155' : '#000000'); mt.emissiveIntensity = w ? 0.35 : u ? 0.45 : 0
    mt.opacity = d; const tr = d < 0.99 || (bunt && t.k.farben!.some((q) => q[3] > 0.01)); if (mt.transparent !== tr) { mt.transparent = tr; mt.needsUpdate = true } mt.depthWrite = d > 0.5
    t.kanten.visible = this.darst !== 'flaechen' || w; t.kanten.material.color.set(w ? '#c2410c' : '#334155'); t.kanten.material.opacity = (w ? 1 : this.darst === 'draht' ? 0.8 : raum ? 0.25 : geist ? 0.16 : 0.55) * (this.nurGeschoss !== null && t.k.geschoss !== this.nurGeschoss ? this.blende : 1)
    t.netz.renderOrder = tr ? 2 : 0
  }
  private zeichnen(allesNeu = true) {
    for (const t of this.teile.values()) { t.netz.visible = this.sichtbar(t.k); this.stellen(t); this.anstrich(t) }
    if (allesNeu) this.raumnamen()
    this.schnittdeckel(); this.neu()
  }

  // ---- Bildschleife: nur zeichnen, wenn sich etwas aendert
  neu = () => { if (!this.bild && !this.ende) this.bild = requestAnimationFrame(this.malen) }
  private malen = (t: number) => {
    this.bild = 0; if (this.ende) return
    if (this.fahrt) this.fahren(t)
    if (this.flug) {
      const f = this.flug; const q = Math.min(Math.max((t - f.t0) / f.dauer, 0), 1); const e = q < 0.5 ? 2 * q * q : 1 - (-2 * q + 2) ** 2 / 2
      // Abstand und Richtung getrennt, damit der Flug nicht durch das Haus geht
      const z = f.zv.clone().lerp(f.zb, e); const a = f.von.clone().sub(f.zv); const b = f.bis.clone().sub(f.zb); const L = THREE.MathUtils.lerp(a.length(), b.length(), e); const r = a.normalize().lerp(b.normalize(), e); if (r.lengthSq() < 1e-4) r.set(0.01, 0.01, 1)
      if (f.q) { this.kam.quaternion.slerpQuaternions(f.q.von, f.q.bis, e); r.set(0, 0, 1).applyQuaternion(this.kam.quaternion) }
      this.kam.position.copy(z).addScaledVector(r.normalize(), L); this.o.target.copy(z); if (this.kam === this.orth) { this.orth.zoom = THREE.MathUtils.lerp(f.zoomV, f.zoomB, e); this.orth.updateProjectionMatrix() }
      if (q >= 1) { this.flug = null; if (f.q) this.setzeOben(f.q.oben); this.kam.position.copy(f.bis); this.o.target.copy(f.zb) } else this.neu()
      if (!f.q || q >= 1) this.o.update()
    }
    if (this.geht) this.schritt(t)
    this.stirn.position.copy(this.kam.position); this.stirn.target.position.copy(this.o.target); if (this.geht) this.stirn.target.position.copy(this.kam.position).add(this.kam.getWorldDirection(new THREE.Vector3())); this.stirn.target.updateMatrixWorld()
    for (const g of this.griffe.children) if (g.userData.griff) g.scale.setScalar(this.pixelmass(g.position) * 62)
    this.r.render(this.s, this.kam); this.etikettenSetzen(); this.onKamera?.(this.kam.quaternion, this.kam.position)
  }

  // ---- STROM184_KAMERAFLUG: Blueprint <-> Wanddetail <-> 3D. Zeiten wie bisher: Kamera ease-out, Wandhoehe ease-in-out
  poseJetzt(): Pose {
    const d = Math.max(this.kam.position.distanceTo(this.o.target), 0.05); const h = this.kam === this.orth ? (this.orth.top - this.orth.bottom) / this.orth.zoom : 2 * d * Math.tan(this.persp.fov * Math.PI / 360)
    return { m: this.o.target.clone(), q: this.kam.quaternion.clone(), h, fov: this.kam === this.orth ? 3 : this.persp.fov, vor: 60, rand: 1 }
  }
  /** Senkrechte Draufsicht; oben = Richtung im Modell, die im Bild nach oben zeigt */
  poseOben(x: number, y: number, z: number, hoehe: number, dreh: number): Pose { const oben = new THREE.Vector3(Math.sin(dreh), Math.cos(dreh), 0); return { m: new THREE.Vector3(x, y, z), q: new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(oben.clone().cross(new THREE.Vector3(0, 0, 1)), oben, new THREE.Vector3(0, 0, 1))), h: hoehe, fov: 3, vor: 60, rand: 0 } }
  /** Frontal auf eine Wand; n zeigt in die Wand */
  poseWand(p: Punkt3, n: [number, number], hoehe: number, tiefe: number): Pose { const z = new THREE.Vector3(-n[0], -n[1], 0); const o = new THREE.Vector3(0, 0, 1); return { m: V(p), q: new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(o.clone().cross(z), o, z)), h: hoehe, fov: 3, vor: tiefe, rand: 0 } }
  /** Gemerkte oder schraege Gesamtansicht */
  poseHaus(k: Kamera | null, fov = (k ? k.ortho : this.parallel) ? 3 : 50): Pose {
    if (k) { const m = V(k.z); const p = V(k.p); const d = p.distanceTo(m); return { m, q: new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(p, m, k.oben ? V(k.oben) : HOCH)), h: k.ortho ? (this.orth.top - this.orth.bottom) / k.zoom : 2 * d * Math.tan(25 * Math.PI / 180), fov, vor: 60, rand: 1 } }
    const b = this.box; const m = b.getCenter(new THREE.Vector3()); const r = this.richtung('iso').normalize(); const d = this.abstand50(b); return { m, q: new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(m.clone().add(r), m, new THREE.Vector3(0, 0, 1))), h: 2 * d * Math.tan(25 * Math.PI / 180), fov, vor: 60, rand: 1 }
  }
  private abstand50(b: THREE.Box3) { const r = Math.max(b.getSize(new THREE.Vector3()).length() / 2, 0.6); return r / Math.sin(Math.min(25 * Math.PI / 180, Math.atan(Math.tan(25 * Math.PI / 180) * this.persp.aspect * this.breitenanteil()))) }
  setzePose(p: Pose) {
    if (this.kam !== this.persp) { this.kam = this.persp; this.o.object = this.persp }
    const d = p.h / 2 / Math.tan(p.fov * Math.PI / 360); this.persp.fov = p.fov; this.persp.quaternion.copy(p.q); this.persp.position.copy(p.m).add(new THREE.Vector3(0, 0, d).applyQuaternion(p.q)); this.persp.near = Math.max(0.05, d - p.vor); this.persp.far = d + 220; if (this.randAnteil !== p.rand) { this.randAnteil = p.rand; this.schub() } this.persp.updateProjectionMatrix(); this.persp.updateMatrixWorld(); this.o.target.copy(p.m)
  }
  /** Zustand ohne Bewegung zeigen: flacher Grundriss oder volles Haus */
  stelle(p: Pose, wuchs: number, blende: number, geschoss: string | null) { this.gehenEnde(); this.flug = null; this.fahrt = null; this.o.enabled = false; this.wuchs = wuchs; this.blende = blende; this.nurGeschoss = geschoss; this.setzePose(p); this.zeichnen(false); this.malen(performance.now()) }
  fahre(f: Fahrt) { this.gehenEnde(); this.flug = null; this.o.enabled = false; this.nurGeschoss = f.geschoss; this.fahrt = { ...f, t0: performance.now() }; if (f.dauer <= 0) this.fahrtEnde(); else this.neu() }
  faehrt() { return this.fahrt !== null }
  private zustand(f: Fahrt, k: number, w: number) {
    const a = f.von; const b = f.bis; const H = Math.exp(THREE.MathUtils.lerp(Math.log(a.h), Math.log(b.h), k)); const V1 = Math.exp(THREE.MathUtils.lerp(Math.log(a.vor), Math.log(b.vor), k)); const fov = Math.exp(THREE.MathUtils.lerp(Math.log(a.fov), Math.log(b.fov), k))
    this.setzePose({ m: a.m.clone().lerp(b.m, k), q: a.q.clone().slerp(b.q, k), h: H, fov, vor: V1, rand: THREE.MathUtils.lerp(a.rand, b.rand, k) }); const wu = THREE.MathUtils.lerp(f.wuchs[0], f.wuchs[1], w); const bl = THREE.MathUtils.lerp(f.blende[0], f.blende[1], w)
    if (Math.abs(wu - this.wuchs) > 1e-4 || Math.abs(bl - this.blende) > 1e-3) { const an = Math.abs(bl - this.blende) > 1e-3; this.wuchs = wu; this.blende = bl; for (const t of this.teile.values()) { this.stellen(t); if (an) this.anstrich(t) } }
  }
  private fahren(jetzt: number) { const f = this.fahrt!; const t = Math.min(Math.max((jetzt - f.t0) / f.dauer, 0), 1); if (t >= 1) { this.fahrtEnde(); return } const vor = f.wuchs[1] >= f.wuchs[0]; this.zustand(f, vor ? 1 - (1 - t) ** 3 : t ** 3, vor ? glatt(t) : 1 - glatt(1 - t)); this.neu() }
  /** Sprung ans Ende, auch bei Klick waehrend des Flugs */
  fahrtEnde() { const f = this.fahrt; if (!f) return; this.fahrt = null; this.wuchs = f.wuchs[1]; this.blende = f.blende[1]; this.setzePose(f.bis); this.zeichnen(false); f.fertig(); this.neu() }
  /** Freie Bedienung wieder einschalten */
  frei(k?: Kamera | null) { this.flug = null; if (this.kam !== this.persp) { this.kam = this.persp; this.o.object = this.persp } this.randAnteil = 1; this.schub(); this.wuchs = 1; this.blende = 1; this.nurGeschoss = null; this.persp.near = 0.05; this.persp.far = 400; if (k) { this.o.target.copy(V(k.z)); this.persp.position.copy(V(k.p)) } else if (this.persp.fov < 45 || !this.gesehen) { const p = this.poseHaus(null, 50); this.setzePose(p) } this.setzeOben(k?.oben ? V(k.oben) : HOCH); this.persp.fov = 50; this.persp.near = 0.05; this.persp.far = 400; this.persp.updateProjectionMatrix(); this.gesehen = true; this.o.enabled = true; this.o.object = this.kam; this.o.update(); if (this.parallel) { this.projektion(true); if (k?.ortho) { this.orth.position.copy(V(k.p)); this.orth.zoom = k.zoom; this.orth.updateProjectionMatrix(); this.o.update() } } this.zeichnen(); }
  bereit() { return this.teile.size > 0 }
  rect() { return this.r.domElement.getBoundingClientRect() }

  // ---- Kamera
  /** Blickrichtung einer Standardansicht; Sueden ist die Seite gegenueber der Nordrichtung */
  private richtung(name: string): THREE.Vector3 { const s: [number, number] = [-this.nord[0], -this.nord[1]]; const q: [number, number] = [-s[1], s[0]]; if (name === 'iso') return new THREE.Vector3(s[0] + 0.8 * q[0], s[1] + 0.8 * q[1], 0.75); if (name === 'iso2') return new THREE.Vector3(-s[0] - 0.8 * q[0], -s[1] - 0.8 * q[1], 0.75); return V(ANSICHT[name] ?? ANSICHT.iso) }
  /** Oben-Richtung der Kamera. Nur eine gerollte Seitenansicht weicht von der Senkrechten ab; OrbitControls merkt sich die Richtung beim Anlegen. */
  private setzeOben(v: THREE.Vector3) {
    if (v.distanceToSquared(this.persp.up) < 1e-10) return
    this.persp.up.copy(v); this.orth.up.copy(v); const o = this.o as unknown as { _quat: THREE.Quaternion; _quatInverse: THREE.Quaternion }; o._quat.setFromUnitVectors(v, new THREE.Vector3(0, 1, 0)); o._quatInverse.copy(o._quat).invert()
  }
  private flieg(p: THREE.Vector3, z: THREE.Vector3, zoom = this.orth.zoom, oben = HOCH, drehend = false) {
    this.gesehen = true; const gekippt = drehend || oben.distanceToSquared(HOCH) > 1e-10 || this.persp.up.distanceToSquared(HOCH) > 1e-10
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) { this.flug = null; this.setzeOben(oben); this.kam.position.copy(p); this.o.target.copy(z); this.orth.zoom = zoom; this.orth.updateProjectionMatrix(); this.o.update(); this.neu(); return }
    this.flug = { t0: performance.now(), dauer: 420, von: this.kam.position.clone(), bis: p, zv: this.o.target.clone(), zb: z, zoomV: this.orth.zoom, zoomB: zoom, ...(gekippt ? { q: { von: this.kam.quaternion.clone(), bis: new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().lookAt(p, z, oben)), oben: oben.clone() } } : {}) }; this.neu()
  }
  private abstand(b: THREE.Box3) { const r = Math.max(b.getSize(new THREE.Vector3()).length() / 2, 0.6); return r / Math.sin(Math.min(this.persp.fov * Math.PI / 360, Math.atan(Math.tan(this.persp.fov * Math.PI / 360) * this.persp.aspect * this.breitenanteil()))) }
  private zoomFuer(b: THREE.Box3, richtung?: THREE.Vector3) {
    const g = b.getSize(new THREE.Vector3()); let h = g.length(); let w = h
    if (richtung) { const r = richtung.clone().normalize(); if (Math.abs(r.z) > 0.99) { w = g.x; h = g.y } else if (Math.abs(r.z) < 0.01) { h = g.z; w = Math.abs(r.y) > 0.9 ? g.x : Math.abs(r.x) > 0.9 ? g.y : w } }
    const H = this.orth.top - this.orth.bottom; const B = (this.orth.right - this.orth.left) * this.breitenanteil(); return Math.min(H / Math.max(h, 0.5), B / Math.max(w, 0.5)) * 0.9
  }
  ansicht(name: string) { this.zeigeAus(this.richtung(name)) }
  /** Blick auf eine Kante (45 Grad) oder Ecke des Wuerfels */
  ansichtAus(d: Punkt3) { this.zeigeAus(V(d)) }
  private zeigeAus(richtung: THREE.Vector3) {
    this.gehenEnde(); const b = this.grenzen(); const z = b.getCenter(new THREE.Vector3()); const r = richtung.normalize()
    // von oben: Sueden (Garten) oben im Bild wie in den Plaenen
    const q = r.clone(); if (Math.abs(q.z) > 0.99) q.y -= 1e-4 * Math.sign(q.z); this.flieg(z.clone().addScaledVector(q.normalize(), this.abstand(b)), z, this.zoomFuer(b, r))
  }
  /** Blickt die Kamera genau entlang einer Hauptachse? */
  gerade() { const d = new THREE.Vector3(0, 0, 1).applyQuaternion(this.kam.quaternion); return Math.max(Math.abs(d.x), Math.abs(d.y), Math.abs(d.z)) > 0.99999 }
  /** Laufenden Flug sofort beenden, damit schnelle Klicks sich addieren */
  private flugEnde() { const f = this.flug; if (!f) return; this.flug = null; if (f.q) this.setzeOben(f.q.oben); this.kam.position.copy(f.bis); this.o.target.copy(f.zb); this.orth.zoom = f.zoomB; this.orth.updateProjectionMatrix(); this.o.update() }
  /** Pfeile am Wuerfel: 90 Grad um die senkrechte, die waagerechte oder die Blickachse. Ziel und Abstand bleiben. */
  drehen(w: Drehung) {
    this.gehenEnde(); this.flugEnde(); const z = this.o.target.clone(); const L = this.kam.position.distanceTo(z); const q = this.kam.quaternion
    let d = new THREE.Vector3(0, 0, 1).applyQuaternion(q); let o = new THREE.Vector3(0, 1, 0).applyQuaternion(q); const rollt = w === 'rollLinks' || w === 'rollRechts'
    if (this.gerade()) {
      const a = achse(d); o.addScaledVector(a, -o.dot(a)); const u = achse(o); const r = u.clone().cross(a)
      if (rollt) { d = a; o = w === 'rollRechts' ? r.negate() : r }
      else if (w === 'links' || w === 'rechts') { d = w === 'rechts' ? r : r.negate(); o = u }
      else { d = w === 'hoch' ? u : u.clone().negate(); o = w === 'hoch' ? a.clone().negate() : a }
    } else if (rollt) return
    else if (this.persp.up.distanceToSquared(HOCH) > 1e-10) { const x = new THREE.Vector3(1, 0, 0).applyQuaternion(q); const m = new THREE.Quaternion().setFromAxisAngle(w === 'links' || w === 'rechts' ? o : x, (w === 'rechts' || w === 'runter' ? 1 : -1) * Math.PI / 2); d.applyQuaternion(m) }
    else if (w === 'links' || w === 'rechts') d.applyAxisAngle(HOCH, (w === 'rechts' ? 1 : -1) * Math.PI / 2)
    else {
      // aus der Schraege zur naechsten Stufe: von unten, waagerecht, von oben
      const n = Math.asin(THREE.MathUtils.clamp(d.z, -1, 1)) * 180 / Math.PI; const h = new THREE.Vector3(d.x, d.y, 0).normalize(); const s = w === 'hoch' ? (n > -1 ? 1 : 0) : n < 1 ? -1 : 0
      if (s) { d = new THREE.Vector3(0, 0, s); o = achse(h).multiplyScalar(-s) } else d = h
    }
    d.normalize(); let kipp = HOCH
    if (Math.abs(d.z) > 0.9999) d.addScaledVector(o, -1e-4 * Math.sign(d.z)).normalize()      // senkrecht: die Oben-Richtung steckt in einer winzigen Neigung
    else if (rollt && Math.abs(o.z) < 0.5) kipp = o
    else if (rollt && o.z < 0) kipp = new THREE.Vector3(0, 0, -1)
    this.flieg(z.clone().addScaledVector(d, L), z, this.orth.zoom, kipp, true)
  }
  /** Ziehen am Wuerfel, Bildpunkte */
  schwenken(dx: number, dy: number) {
    this.gehenEnde(); this.flugEnde(); const u = this.kam.up; const d = this.kam.position.clone().sub(this.o.target); const f = 0.013; d.applyAxisAngle(u, -dx * f)
    const w = d.angleTo(u); const n = THREE.MathUtils.clamp(w - dy * f, 1e-4, Math.PI - 1e-4); const x = u.clone().cross(d); if (x.lengthSq() > 1e-12) d.applyAxisAngle(x.normalize(), n - w)
    this.kam.position.copy(this.o.target).add(d); this.o.update(); this.neu()
  }
  einpassen(guids?: string[]) {
    this.gehenEnde(); const b = this.grenzen(guids?.length ? guids : undefined); const z = b.getCenter(new THREE.Vector3()); const r = this.kam.position.clone().sub(this.o.target).normalize()
    const d = guids?.length ? Math.max(this.abstand(b) * 1.6, 4) : this.abstand(b); this.flieg(z.clone().addScaledVector(r, d), z, guids?.length ? Math.min(this.zoomFuer(b) * 0.6, 20) : this.zoomFuer(b, r))
  }
  /** Liegt etwas zwischen der kuenftigen Kamera und dem Ziel? Dann hilft nur die durchsichtige Darstellung. */
  verdeckt(guids: string[], punkt?: Punkt3): boolean {
    const b = this.grenzen(guids.length ? guids : undefined); const z = punkt ? V(punkt) : b.getCenter(new THREE.Vector3()); const r = this.kam.position.clone().sub(this.o.target).normalize(); const d = guids.length ? Math.max(this.abstand(b) * 1.6, 4) : 6
    const c = new THREE.Raycaster(z.clone().addScaledVector(r, d), r.clone().negate(), 0, d); const o: THREE.Object3D[] = []; for (const t of this.teile.values()) if (t.netz.visible && t.k.klasse !== 'IfcSpace') o.push(t.netz)
    for (const h of c.intersectObjects(o, false)) { if (this.ebenen.some((p) => p.distanceToPoint(h.point) < -1e-4)) continue; if (guids.includes(h.object.userData.guid as string)) return false; if (h.distance < d - 0.12) return true }
    return false
  }
  orthogonal(an: boolean) { this.parallel = an; if (this.geht) this.gehenEnde(); else if (!this.fahrt && this.o.enabled) { this.flugEnde(); this.projektion(an) } }
  private projektion(an: boolean) {
    const neu = an ? this.orth : this.persp; if (neu === this.kam) return
    const d = this.kam.position.distanceTo(this.o.target)
    if (an) { this.orth.zoom = (this.orth.top - this.orth.bottom) / (2 * d * Math.tan(this.persp.fov * Math.PI / 360)); this.orth.position.copy(this.kam.position) }
    else { const h = (this.orth.top - this.orth.bottom) / this.orth.zoom; const r = this.kam.position.clone().sub(this.o.target).normalize(); this.persp.position.copy(this.o.target).addScaledVector(r, h / (2 * Math.tan(this.persp.fov * Math.PI / 360))) }
    this.kam = neu; this.kam.updateProjectionMatrix(); this.o.object = neu; this.o.update(); this.neu()
  }
  /** Schnittnormale so drehen, dass die Schnittflaeche zum Betrachter zeigt */
  zuMir(n: Punkt3): Punkt3 { return V(n).dot(this.kam.position.clone().sub(this.o.target)) >= 0 ? n : n.map((x) => -x + 0) as Punkt3 }
  kamera(): Kamera { return { p: this.kam.position.toArray(), z: this.o.target.toArray(), ortho: this.kam === this.orth, zoom: this.orth.zoom, ...(this.kam.up.distanceToSquared(HOCH) > 1e-10 ? { oben: this.kam.up.toArray() } : {}) } }
  setzeKamera(k: Kamera) { this.gehenEnde(); this.orthogonal(k.ortho); this.flieg(V(k.p), V(k.z), k.zoom, k.oben ? V(k.oben) : HOCH) }

  // ---- Begehen
  gehen(raum?: Raum) {
    const r = raum ?? this.raeume[0]; if (!r) return
    this.flug = null; this.setzeOben(HOCH); this.projektion(false)
    let x = 0; let y = 0; for (const p of r.umriss) { x += p[0] / r.umriss.length; y += p[1] / r.umriss.length }
    this.persp.position.set(x, y, r.z0 + 1.6); this.persp.fov = 70; this.persp.updateProjectionMatrix(); this.o.enabled = false
    const w = [...r.waende].sort((a, b) => b.laenge - a.laenge)[0]; const yaw = w ? Math.atan2((w.links[1] + w.rechts[1]) / 2 - y, (w.links[0] + w.rechts[0]) / 2 - x) : 0
    this.geht = { tasten: new Set(), yaw, pitch: -0.08, t: 0, boden: r.z0 }; this.blick(); this.cb.gehen(true); this.cb.hinweis('Begehen: ziehen = umsehen, W A S D oder Pfeile = gehen, Bild auf/ab = Geschoss wechseln, Esc = beenden'); this.r.domElement.focus(); this.neu()
  }
  gehenEnde() {
    if (!this.geht) return
    this.geht = null; this.persp.fov = 50; this.persp.updateProjectionMatrix(); const d = this.persp.getWorldDirection(new THREE.Vector3()); this.o.target.copy(this.persp.position).addScaledVector(d, 2.5); this.o.enabled = true; this.o.update()
    // Parallel gibt es keinen Standpunkt im Raum: das ganze Haus aus der letzten Blickrichtung zeigen
    if (this.parallel) { const b = this.grenzen(); const z = b.getCenter(new THREE.Vector3()); this.persp.position.copy(z).addScaledVector(new THREE.Vector3(-d.x, -d.y, 0).normalize().setZ(0.7).normalize(), this.abstand(b)); this.o.target.copy(z); this.o.update(); this.projektion(true) }
    this.cb.gehen(false); this.cb.hinweis(''); this.neu()
  }
  gehTaste(t: string, an: boolean) { if (!this.geht) return; if (an) this.geht.tasten.add(t); else this.geht.tasten.delete(t); this.geht.t = 0; this.neu() }
  etage(schritt: number) {
    if (!this.geht) return
    const z = [...new Set(this.raeume.map((r) => Math.round(r.z0 * 1000) / 1000))].sort((a, b) => a - b); const i = z.findIndex((q) => Math.abs(q - this.geht!.boden) < 0.2); const n = z[Math.min(Math.max(i + schritt, 0), z.length - 1)]
    if (n !== undefined) { this.geht.boden = n; this.persp.position.z = n + 1.6; this.neu() }
  }
  private blick() { const g = this.geht!; this.persp.lookAt(this.persp.position.clone().add(new THREE.Vector3(Math.cos(g.yaw) * Math.cos(g.pitch), Math.sin(g.yaw) * Math.cos(g.pitch), Math.sin(g.pitch)))) }
  private schritt(t: number) {
    const g = this.geht!; if (!g.tasten.size) { g.t = 0; return }
    const dt = g.t ? Math.min((t - g.t) / 1000, 0.1) : 0.016; g.t = t; const v = 1.8 * dt; const h = (k: string) => g.tasten.has(k); const p = this.persp.position
    const vor = (h('w') || h('arrowup') ? 1 : 0) - (h('s') || h('arrowdown') ? 1 : 0); const quer = (h('d') ? 1 : 0) - (h('a') ? 1 : 0); const dreh = (h('arrowleft') || h('q') ? 1 : 0) - (h('arrowright') || h('e') ? 1 : 0)
    g.yaw += dreh * 1.6 * dt; p.x += (Math.cos(g.yaw) * vor + Math.sin(g.yaw) * quer) * v; p.y += (Math.sin(g.yaw) * vor - Math.cos(g.yaw) * quer) * v; this.blick(); this.neu()
  }

  // ---- Zeiger
  private strahl(e: { clientX: number; clientY: number }) {
    const b = this.r.domElement.getBoundingClientRect(); const c = new THREE.Raycaster(); c.setFromCamera(new THREE.Vector2(((e.clientX - b.left) / b.width) * 2 - 1, -((e.clientY - b.top) / b.height) * 2 + 1), this.kam); if (this.kam === this.orth) c.ray.origin.addScaledVector(c.ray.direction, -100); return c
  }
  private treffer(c: THREE.Raycaster, ohneRaum = true, ungeschnitten = false): (Treffer & { flaeche: THREE.Vector3[] }) | null {
    const o: THREE.Object3D[] = []; for (const t of this.teile.values()) if (t.netz.visible && !this.blassTeile.has(t.k.guid) && !(ohneRaum && t.k.klasse === 'IfcSpace')) o.push(t.netz)
    for (const h of c.intersectObjects([...o, ...(ungeschnitten ? [] : this.deckel.children.filter((q) => (q as THREE.Mesh).isMesh))], false)) {
      if (!ungeschnitten && this.ebenen.some((p) => p.distanceToPoint(h.point) < -1e-4)) continue
      if (!h.object.userData.guid || !h.face) continue
      const n = h.face.normal.clone(); if (n.dot(c.ray.direction) > 0) n.negate(); const g = (h.object as THREE.Mesh).geometry.attributes.position
      return { guid: h.object.userData.guid as string, punkt: A(h.point), normale: A(n), flaeche: [h.face.a, h.face.b, h.face.c].map((i) => new THREE.Vector3().fromBufferAttribute(g, i).add(h.object.position)) }
    }
    return ohneRaum && !ungeschnitten ? this.treffer(c, false) : null
  }
  private pixel(p: THREE.Vector3) { const q = p.clone().project(this.kam); return new THREE.Vector2((q.x + 1) / 2 * this.r.domElement.clientWidth, (1 - q.y) / 2 * this.r.domElement.clientHeight) }
  /** Auf Ecke, sonst Kante, sonst Flaeche einrasten */
  private fang(t: Treffer): { p: THREE.Vector3; art: 'ecke' | 'kante' | 'flaeche' } {
    const p = V(t.punkt); const teil = this.teile.get(t.guid); if (!teil || !this.zeigen.fang) return { p, art: 'flaeche' }
    const m = this.pixel(p); const a = teil.kanten.geometry.attributes.position; let be = 13; let bk = 8; let ecke: THREE.Vector3 | null = null; let kante: THREE.Vector3 | null = null; const x = new THREE.Vector3(); const y = new THREE.Vector3(); const l = new THREE.Line3(); const q = new THREE.Vector3()
    for (let i = 0; i < a.count; i += 2) {
      x.fromBufferAttribute(a, i).add(teil.netz.position); y.fromBufferAttribute(a, i + 1).add(teil.netz.position)
      for (const e of [x, y]) { if (this.ebenen.some((b) => b.distanceToPoint(e) < -1e-4)) continue; const d = this.pixel(e).distanceTo(m); if (d < be) { be = d; ecke = e.clone() } }
      l.set(x, y).closestPointToPoint(p, true, q); if (q.distanceTo(p) > 1) continue; const d = this.pixel(q).distanceTo(m); if (d < bk) { bk = d; kante = q.clone() }
    }
    return ecke ? { p: ecke, art: 'ecke' } : kante ? { p: kante, art: 'kante' } : { p, art: 'flaeche' }
  }
  private runter = (e: PointerEvent) => {
    if (this.fahrt) { this.fahrtEnde(); return }
    if (e.button === 2) this.rechts = { x: e.clientX, y: e.clientY }
    this.flug = null; this.r.domElement.focus({ preventScroll: true }); let griff: Schnitt | null = null; let start = 0
    if (e.button === 0 && this.griffe.children.length) {
      const h = this.strahl(e).intersectObjects(this.griffe.children.filter((q) => q.userData.griff), false)[0]
      if (h) { griff = this.schnitte.find((q) => q.id === h.object.userData.griff) ?? null; if (griff) { start = this.aufAchse(e, griff) - griff.pos; this.o.enabled = false; this.r.domElement.setPointerCapture(e.pointerId); e.stopImmediatePropagation() } }
    }
    this.drueck = { x: e.clientX, y: e.clientY, t: performance.now(), griff, start }
    window.clearTimeout(this.lang); if (e.pointerType === 'touch' && e.isPrimary && !griff && !this.geht && this.werkzeug === 'auswahl') this.lang = window.setTimeout(() => { const d = this.drueck; if (!d) return; this.drueck = null; this.cb.kontext?.(this.treffer(this.strahl({ clientX: d.x, clientY: d.y })), d.x, d.y) }, 550)
    if (this.geht) this.r.domElement.setPointerCapture(e.pointerId)
  }
  /** Lage des Zeigers entlang der Schnittnormalen */
  private aufAchse(e: PointerEvent, s: Schnitt) {
    const r = this.strahl(e).ray; const n = V(s.n); const o = this.griffort(s).addScaledVector(n, -s.pos); const w = r.origin.clone().sub(o); const b = r.direction.dot(n); const d = 1 - b * b
    return d < 1e-3 ? s.pos : (w.dot(n) - b * w.dot(r.direction)) / d
  }
  private lang = 0
  private bewegt = (e: PointerEvent) => {
    const d = this.drueck; if (d && Math.hypot(e.clientX - d.x, e.clientY - d.y) > 8) window.clearTimeout(this.lang)
    if (d?.griff) { const p = this.aufAchse(e, d.griff) - d.start; d.griff.pos = Math.round(p * 200) / 200; this.schnitteSetzen(this.schnitte); this.cb.schnitte(this.schnitte.map((q) => ({ ...q }))); return }
    if (d && this.geht) { this.geht.yaw -= (e.clientX - d.x) * 0.0045; this.geht.pitch = THREE.MathUtils.clamp(this.geht.pitch - (e.clientY - d.y) * 0.0045, -1.4, 1.4); if (Math.hypot(e.clientX - d.x, e.clientY - d.y) > 0) { d.x = e.clientX; d.y = e.clientY; d.t = 0 } this.blick(); this.neu(); return }
    if (d || e.pointerType === 'touch') return
    const t = this.treffer(this.strahl(e)); const messen = this.werkzeug !== 'auswahl'
    if (messen && t) { const f = this.werkzeug === 'abstand' || this.werkzeug === 'winkel' ? this.fang(t) : { p: V(t.punkt), art: 'flaeche' as const }; this.marke.visible = true; this.marke.position.copy(f.p); this.marke.scale.setScalar(this.pixelmass(f.p) * 5); (this.marke.material as THREE.MeshBasicMaterial).color.set(f.art === 'ecke' ? '#dc2626' : f.art === 'kante' ? '#d97706' : '#16a34a'); this.neu() } else if (this.marke.visible) { this.marke.visible = false; this.neu() }
    const u = !messen && t ? t.guid : null; if (u !== this.unter) { const a = this.unter; this.unter = u; for (const g of [a, u]) { const q = g ? this.teile.get(g) : null; if (q) this.anstrich(q) } this.r.domElement.title = u ? this.teile.get(u)?.k.name ?? '' : ''; this.neu() }
  }
  private weg = () => { if (this.marke.visible || this.unter) { this.marke.visible = false; const q = this.unter ? this.teile.get(this.unter) : null; this.unter = null; if (q) this.anstrich(q); this.neu() } }
  private pixelmass(p: THREE.Vector3) { return this.kam === this.orth ? (this.orth.top - this.orth.bottom) / this.orth.zoom / this.r.domElement.clientHeight : 2 * this.kam.position.distanceTo(p) * Math.tan(this.persp.fov * Math.PI / 360) / this.r.domElement.clientHeight }
  private hoch = (e: PointerEvent) => {
    window.clearTimeout(this.lang); const d = this.drueck; this.drueck = null; if (!d) return
    if (d.griff) { this.o.enabled = true; return }
    if (e.button !== 0 || Math.hypot(e.clientX - d.x, e.clientY - d.y) > 5 || (this.geht && d.t === 0) || performance.now() - d.t > 700) return
    const t = this.treffer(this.strahl(e))
    if (this.werkzeug === 'auswahl') { this.cb.auswahl(t?.guid ?? null, e.ctrlKey || e.metaKey || e.shiftKey); return }
    if (t) this.klick(t)
  }
  private doppelt = (e: MouseEvent) => { if (this.werkzeug !== 'auswahl' || this.geht) return; const t = this.treffer(this.strahl(e)); if (t) this.cb.doppel(t.guid) }

  // ---- Tastatur
  private taste = (e: KeyboardEvent) => {
    if (!this.geht || e.ctrlKey || e.metaKey || e.altKey || (e.target as HTMLElement)?.closest?.('input,textarea,select')) return
    const k = e.key.toLowerCase(); if (k === 'pageup' || k === 'pagedown') { e.preventDefault(); this.etage(k === 'pageup' ? 1 : -1); return }
    if (['w', 'a', 's', 'd', 'q', 'e', 'arrowup', 'arrowdown', 'arrowleft', 'arrowright'].includes(k)) { e.preventDefault(); if (!this.geht.tasten.has(k)) this.gehTaste(k, true) }
  }
  private tasteHoch = (e: KeyboardEvent) => { if (this.geht) this.gehTaste(e.key.toLowerCase(), false) }

  // ---- Messen
  setzeWerkzeug(w: Werkzeug) { this.werkzeug = w; this.messpunkte = []; this.marke.visible = false; this.r.domElement.style.cursor = w === 'auswahl' ? '' : 'crosshair'; this.unter = null; this.hilfslinien(); this.zeichnen(false) }
  private klick(t: Treffer & { flaeche: THREE.Vector3[] }) {
    if (this.werkzeug === 'setzen') { this.cb.setzen(t); return }
    if (this.werkzeug === 'schnittflaeche') { const n = V(t.normale); this.cb.schnitte([...this.schnitte, { id: this.neueId(), n: [-n.x + 0, -n.y + 0, -n.z + 0] as Punkt3, pos: -n.dot(V(t.punkt)) + 0.02, aktiv: true }]); return }
    if (this.werkzeug === 'laser') {
      const n = V(t.normale); const p = V(t.punkt); const c = new THREE.Raycaster(p.clone().addScaledVector(n, 0.003), n, 0, 60); const z = this.treffer(c, true, true)   // auch bis zur weggeschnittenen Decke
      if (!z) { this.cb.hinweis('Gegenüber liegt keine Fläche.'); return }
      const q = V(z.punkt); this.merke('Lichtes Maß', [t.punkt, z.punkt], `${m2(p.distanceTo(q))} m`, [t.punkt, z.punkt], A(p.clone().lerp(q, 0.5))); return
    }
    if (this.werkzeug === 'flaeche') { const f = this.ebeneFlaeche(t); this.merke('Fläche', [t.punkt], `${m2(f, 2)} m²`, [], t.punkt); return }
    const p = A(this.fang(t).p); this.messpunkte.push(p); const m = this.messpunkte
    if (this.werkzeug === 'abstand' && m.length === 2) {
      const a = V(m[0]); const b = V(m[1]); const d = b.clone().sub(a); const h = Math.hypot(d.x, d.y); const L = d.length(); if (L < 1e-4) { m.pop(); return }
      const teil = [h > 0.0005 && Math.abs(d.z) > 0.0005 ? `waagrecht ${m2(h)}` : '', h > 0.0005 && Math.abs(d.z) > 0.0005 ? `senkrecht ${m2(Math.abs(d.z))}` : '', Math.abs(d.x) > 0.0005 && Math.abs(d.y) > 0.0005 ? `Ost–West ${m2(Math.abs(d.x))} · Nord–Süd ${m2(Math.abs(d.y))}` : ''].filter(Boolean).join(' · ')
      this.merke('Abstand', [...m], `${m2(L)} m${teil ? ` (${teil})` : ''}`, [...m], A(a.lerp(b, 0.5))); this.messpunkte = []
    } else if (this.werkzeug === 'winkel' && m.length === 3) {
      const a = V(m[0]).sub(V(m[1])); const b = V(m[2]).sub(V(m[1])); this.merke('Winkel', [...m], `${m2(THREE.MathUtils.radToDeg(a.angleTo(b)), 1)}°`, [...m], m[1]); this.messpunkte = []
    }
    this.hilfslinien()
  }
  private ebeneFlaeche(t: Treffer) {
    const teil = this.teile.get(t.guid)!; const g = teil.netz.geometry.attributes.position; const n = V(t.normale); const c = n.dot(V(t.punkt).sub(teil.netz.position)); const a = new THREE.Vector3(); const b = new THREE.Vector3(); const d = new THREE.Vector3(); let f = 0
    for (let i = 0; i < g.count; i += 3) { a.fromBufferAttribute(g, i); b.fromBufferAttribute(g, i + 1); d.fromBufferAttribute(g, i + 2); if (Math.max(Math.abs(n.dot(a) - c), Math.abs(n.dot(b) - c), Math.abs(n.dot(d) - c)) < 0.002) f += b.sub(a).cross(d.sub(a)).length() / 2 }
    return f
  }
  private merke(art: string, punkte: Punkt3[], text: string, linie: Punkt3[], ort: Punkt3) { this.messungen = [...this.messungen, { id: this.neueId(), art, punkte, text, linie, ort }]; this.cb.messungen(this.messungen); this.cb.hinweis(''); this.hilfslinien() }
  messungLoeschen(id?: number) { this.messungen = id === undefined ? [] : this.messungen.filter((q) => q.id !== id); this.messpunkte = []; this.cb.messungen(this.messungen); this.hilfslinien() }
  neueId() { this.zaehler += 1; return Date.now() * 100 + (this.zaehler % 100) }
  private hilfslinien() {
    this.leeren(this.hilfe); this.etiketten = this.etiketten.filter((e) => { if (e.art === 'mass') e.el.remove(); return e.art !== 'mass' })
    const zug = (p: Punkt3[], f: string) => { const l = new THREE.Line(new THREE.BufferGeometry().setFromPoints(p.map(V)), new THREE.LineBasicMaterial({ color: f, depthTest: false })); l.renderOrder = 19; this.hilfe.add(l) }
    const punkt = (p: Punkt3, f: string) => { const g = new THREE.Points(new THREE.BufferGeometry().setFromPoints([V(p)]), new THREE.PointsMaterial({ color: f, size: 7, sizeAttenuation: false, depthTest: false })); g.renderOrder = 19; this.hilfe.add(g) }
    for (const m of this.messungen) { if (m.linie.length > 1) zug(m.linie, '#dc2626'); m.punkte.forEach((p) => punkt(p, '#dc2626')); this.etikett(m.text.split(' (')[0], m.ort, 'mass') }
    if (this.messpunkte.length > 1) zug(this.messpunkte, '#f97316'); this.messpunkte.forEach((p) => punkt(p, '#f97316')); this.neu()
  }

  // ---- Beschriftung als HTML ueber dem Bild
  private etikett(text: string, ort: Punkt3, art: 'raum' | 'mass', guid?: string) { const el = document.createElement('div'); el.className = `ifc-schild ${art}`; el.textContent = text; this.schilder.appendChild(el); this.etiketten.push({ el, ort: V(ort), art, guid }) }
  private raumnamen() {
    this.etiketten = this.etiketten.filter((e) => { if (e.art === 'raum') e.el.remove(); return e.art !== 'raum' }); if (!this.zeigen.raumnamen) return
    for (const r of this.raeume) { const t = this.teile.get(r.guid); if (!t || !this.sichtbar({ ...t.k, klasse: 'Raumname' })) continue; const c = this.mittelpunkt(r); this.etikett(`${r.code} ${r.name} · ${m2(r.flaeche, 2)} m²`, [c[0], c[1], r.z0 + 1.1 + this.versatz(r.geschoss)], 'raum', r.guid) }
  }
  setzeMarken(m: { guid: string; ort: Punkt3; text: string; art: string }[]) {
    this.marken = m; this.etiketten = this.etiketten.filter((e) => { if (e.art === 'punkt') e.el.remove(); return e.art !== 'punkt' })
    for (const p of this.marken) { const el = document.createElement('div'); el.className = 'ifc-nadel'; el.title = p.text; el.textContent = '!'; el.addEventListener('click', () => this.cb.marke?.(p.guid)); this.schilder.appendChild(el); this.etiketten.push({ el, ort: V(p.ort), art: 'punkt', guid: p.guid }) }
    this.neu()
  }
  private mittelpunkt(r: Raum): [number, number] { let f = 0; let x = 0; let y = 0; const u = r.umriss; for (let i = 0; i < u.length; i += 1) { const a = u[i]; const b = u[(i + 1) % u.length]; const c = a[0] * b[1] - b[0] * a[1]; f += c; x += (a[0] + b[0]) * c; y += (a[1] + b[1]) * c } return [x / (3 * f), y / (3 * f)] }
  private etikettenSetzen() {
    const b = this.halter.clientWidth; const h = this.halter.clientHeight; const p = new THREE.Vector3()
    for (const e of this.etiketten) { p.copy(e.ort).project(this.kam); const aus = p.z > 1 || p.z < -1 || Math.abs(p.x) > 1.05 || Math.abs(p.y) > 1.05 || (e.art === 'raum' && this.ebenen.some((q) => q.distanceToPoint(e.ort) < -0.6)); e.el.style.display = aus || this.fahrt || this.nurGeschoss !== null ? 'none' : ''; if (!aus) e.el.style.transform = `translate(-50%,-50%) translate(${((p.x + 1) / 2 * b).toFixed(1)}px,${((1 - p.y) / 2 * h).toFixed(1)}px)` }
  }

  // ---- Schnittebenen: sichtbar bleibt n·p <= pos
  schnitteSetzen(s: Schnitt[]) {
    this.schnitte = s.map((q) => ({ ...q })); const akt = this.schnitte.filter((q) => q.aktiv); this.ebenen.length = 0; for (const q of akt) this.ebenen.push(new THREE.Plane(V(q.n).negate(), q.pos))
    for (const t of this.teile.values()) { t.netz.material.needsUpdate = true; t.kanten.material.needsUpdate = true }
    if (this.drueck?.griff) this.drueck.griff = this.schnitte.find((q) => q.id === this.drueck!.griff!.id) ?? null
    this.schnittdeckel(); this.griffeBauen(); this.neu()
  }
  private griffort(s: Schnitt) { const c = this.box.getCenter(new THREE.Vector3()); const n = V(s.n); return c.addScaledVector(n, s.pos - c.dot(n)) }
  private griffeBauen() {
    this.leeren(this.griffe); const g = this.box.getSize(new THREE.Vector3())
    for (const s of this.schnitte) {
      if (!s.aktiv) continue
      const n = V(s.n); const c = this.griffort(s); const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 0, 1), n)
      if (s.gruppe !== 'box') {
        const u = new THREE.Vector3(1, 0, 0).applyQuaternion(q); const v = new THREE.Vector3(0, 1, 0).applyQuaternion(q); const a = (Math.abs(u.x) * g.x + Math.abs(u.y) * g.y + Math.abs(u.z) * g.z) / 2 + 0.4; const b = (Math.abs(v.x) * g.x + Math.abs(v.y) * g.y + Math.abs(v.z) * g.z) / 2 + 0.4
        const l = new THREE.LineLoop(new THREE.BufferGeometry().setFromPoints([[1, 1], [-1, 1], [-1, -1], [1, -1]].map(([i, k]) => c.clone().addScaledVector(u, a * i).addScaledVector(v, b * k))), new THREE.LineBasicMaterial({ color: '#2563eb' })); this.griffe.add(l)
        c.addScaledVector(u, a)
      }
      const p = new THREE.Mesh(new THREE.ConeGeometry(0.13, 0.42, 16), new THREE.MeshBasicMaterial({ color: '#2563eb', depthTest: false, transparent: true, opacity: 0.9 })); p.position.copy(c).addScaledVector(n, 0.2); p.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), n); p.renderOrder = 18; p.userData.griff = s.id; this.griffe.add(p)
    }
  }
  /** Schnittflaechen schliessen: Umrisse je Bauteil verketten und fuellen */
  private schnittdeckel() {
    this.leeren(this.deckel); if (!this.zeigen.deckel || !this.ebenen.length || this.darst === 'draht') return
    const akt = this.schnitte.filter((q) => q.aktiv)
    akt.forEach((s, i) => {
      const n = V(s.n); const q = new THREE.Quaternion().setFromUnitVectors(n, new THREE.Vector3(0, 0, 1)); const zurueck = q.clone().invert(); const andere = this.ebenen.filter((_, k) => k !== i); const linien: number[] = []
      for (const t of this.teile.values()) {
        if (!t.netz.visible || t.k.klasse === 'IfcSpace' || this.blassTeile.has(t.k.guid)) continue
        const ringe = this.umrisse(t, n, s.pos, q); if (!ringe.length) continue
        for (const r of ringe) for (let k = 0; k < r.length; k += 1) { const a = r[k]; const b = r[(k + 1) % r.length]; for (const p of [a, b]) { const w = new THREE.Vector3(p.x, p.y, s.pos + 0.0015).applyQuaternion(zurueck); linien.push(w.x, w.y, w.z) } }
        // aussen/innen nach Schachtelungstiefe
        const tief = ringe.map((r, a) => ringe.filter((x, b) => a !== b && innen(r[0], x)).length); const formen: THREE.Shape[] = []
        ringe.forEach((r, a) => { if (tief[a] % 2) return; const f = new THREE.Shape(r); ringe.forEach((x, b) => { if (tief[b] === tief[a] + 1 && innen(x[0], r)) f.holes.push(new THREE.Path(x)) }); formen.push(f) })
        const g = new THREE.ShapeGeometry(formen); g.translate(0, 0, s.pos + 0.001); g.applyQuaternion(zurueck); const c = t.netz.material.vertexColors ? new THREE.Color().setRGB(t.k.farbe[0], t.k.farbe[1], t.k.farbe[2], THREE.SRGBColorSpace) : t.netz.material.color.clone(); if (!this.wahl.has(t.k.guid)) c.lerp(new THREE.Color('#1f2937'), 0.22)
        const d = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: c, side: THREE.DoubleSide, clippingPlanes: andere })); d.userData.guid = t.k.guid; this.deckel.add(d)
      }
      if (linien.length) { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(linien, 3)); const l = new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: '#0f172a', clippingPlanes: andere })); l.renderOrder = 1; this.deckel.add(l) }
    })
  }
  private umrisse(t: Teil, n: THREE.Vector3, pos: number, q: THREE.Quaternion): THREE.Vector2[][] {
    const z = pos - n.dot(t.netz.position); let lo = 0; let hi = 0; for (const [c, a, b] of [[n.x, t.box.min.x, t.box.max.x], [n.y, t.box.min.y, t.box.max.y], [n.z, t.box.min.z, t.box.max.z]]) { lo += Math.min(c * a, c * b); hi += Math.max(c * a, c * b) }
    if (z <= lo || z >= hi) return []
    const g = t.netz.geometry.attributes.position; const p = [new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3()]; const nach = new Map<string, { p: THREE.Vector2; z: string[] }>(); const w = new THREE.Vector3()
    const knoten = (a: THREE.Vector3, b: THREE.Vector3, da: number, db: number) => { w.copy(a).lerp(b, da / (da - db)).add(t.netz.position).applyQuaternion(q); const k = `${Math.round(w.x * 1e4)},${Math.round(w.y * 1e4)}`; if (!nach.has(k)) nach.set(k, { p: new THREE.Vector2(w.x, w.y), z: [] }); return k }
    for (let i = 0; i < g.count; i += 3) {
      const d = p.map((v, k) => { v.fromBufferAttribute(g, i + k); const e = n.dot(v) - z; return Math.abs(e) < 1e-6 ? 1e-6 : e }); const e: string[] = []
      for (const [a, b] of [[0, 1], [1, 2], [2, 0]]) if (d[a] > 0 !== d[b] > 0) { const u = d[a] > d[b]; e.push(u ? knoten(p[a], p[b], d[a], d[b]) : knoten(p[b], p[a], d[b], d[a])) }
      if (e.length === 2 && e[0] !== e[1]) { nach.get(e[0])!.z.push(e[1]); nach.get(e[1])!.z.push(e[0]) }
    }
    const ringe: THREE.Vector2[][] = []
    for (const [k0, k] of nach) while (k.z.length) {
      const r: THREE.Vector2[] = []; let k1 = k0
      for (let i = 0; i < 20000; i += 1) { const a = nach.get(k1)!; r.push(a.p); const b = a.z.pop(); if (!b) break; const c = nach.get(b)!; const j = c.z.indexOf(k1); if (j >= 0) c.z.splice(j, 1); k1 = b; if (k1 === k0) break }
      const f = r.filter((x, i) => { const a = r[(i + r.length - 1) % r.length]; const b = r[(i + 1) % r.length]; return Math.abs((x.x - a.x) * (b.y - a.y) - (x.y - a.y) * (b.x - a.x)) > 1e-7 }); if (f.length > 2) ringe.push(f)
    }
    return ringe
  }

  foto(): string {
    const a = this.r.getPixelRatio(); this.r.setPixelRatio(Math.max(a, 2)); this.groesse(); const g = this.griffe.visible; this.griffe.visible = false; this.r.render(this.s, this.kam)
    const c = document.createElement('canvas'); const q = this.r.domElement; c.width = q.width; c.height = q.height; const x = c.getContext('2d')!; x.drawImage(q, 0, 0); const f = q.width / this.halter.clientWidth; x.font = `600 ${12 * f}px Helvetica, Arial, sans-serif`; x.textAlign = 'center'; x.textBaseline = 'middle'
    for (const e of this.etiketten) if (e.el.style.display !== 'none') { const p = e.ort.clone().project(this.kam); const X = (p.x + 1) / 2 * c.width; const Y = (1 - p.y) / 2 * c.height; const t = e.el.textContent ?? ''; const b = x.measureText(t).width + 12 * f; x.fillStyle = e.art === 'mass' ? '#dc2626' : 'rgba(255,255,255,.9)'; x.fillRect(X - b / 2, Y - 9 * f, b, 18 * f); x.fillStyle = e.art === 'mass' ? '#fff' : '#172033'; x.fillText(t, X, Y) }
    const u = c.toDataURL('image/png'); this.griffe.visible = g; this.r.setPixelRatio(a); this.groesse(); return u
  }
}
function innen(p: THREE.Vector2, r: THREE.Vector2[]) { let w = false; for (let i = 0, j = r.length - 1; i < r.length; j = i, i += 1) { const a = r[i]; const b = r[j]; if (a.y > p.y !== b.y > p.y && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) w = !w } return w }
