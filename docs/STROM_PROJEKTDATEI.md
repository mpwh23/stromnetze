# strom-Projektdatei (`.strom.json`), Version 1

Eine Projektdatei enthält genau ein Objekt (in der App „Objekt“, hier „Projekt“) mit allem, was zum
Wiederherstellen nötig ist. Sie entsteht in der Seitenleiste unter **Nutzer & Objekt → Objekt exportieren**
und wird mit **Objekt importieren** wieder eingelesen. Eingeführt mit Update 180.

## Grundregeln

- Kodierung UTF-8, Inhalt ist ein JSON-Objekt (RFC 8259). Dateiname beim Export:
  `<Objektname>_<JJJJMMTT-hhmm>.strom.json`. Höchstens 25 MB.
- Längen in **Metern**, Winkel in **Grad**, Zeitpunkte als ISO-8601 (UTC).
- Koordinaten im Grundriss: `x` nach rechts, `y` nach unten (wie im Blueprint), Ursprung frei.
- IDs sind Texte (beim Export UUIDs). Sie müssen innerhalb der Datei eindeutig sein und dienen nur als
  Verweise innerhalb der Datei. Beim Import vergibt der Server neue IDs.
- Die Datei enthält keine Nutzer, Passwörter oder Einstellungen der App.
- Unbekannte zusätzliche Felder werden beim Import ignoriert.

## Aufbau

```json
{
  "format": "strom-projekt",
  "version": 1,
  "exportedAt": "2026-12-02T09:30:00.000Z",
  "app": { "name": "strom", "update": 180 },
  "object": { "id": "…", "name": "Wohnhaus" },
  "floor": { "id": "F1", "name": "EG", "levelIndex": 0, "elevationM": 0, "heightM": 2.5 },
  "rooms": [ … ],
  "openings": [ … ],
  "wallObjects": [ … ],
  "browserData": [ … ]
}
```

| Feld | Typ | Pflicht | Bedeutung |
|---|---|---|---|
| `format` | Text | ja | immer `"strom-projekt"` |
| `version` | ganze Zahl | ja | Formatversion, derzeit `1`; höhere Versionen lehnt die App ab |
| `exportedAt` | Text | nein | Zeitpunkt des Exports |
| `app` | Objekt | nein | `name` und `update` (Stand der App beim Export), nur zur Information |
| `object.name` | Text | ja | Name; gibt es ihn beim Nutzer schon, wird `(Import)` bzw. `(Import 2)` … angehängt |
| `object.id` | Text | nein | alte ID, nur zur Information |
| `floor.id` | Text | ja | ID der Server-Etage; Verweisziel in `browserData` |
| `floor.heightM` | Zahl | nein | Höhe der Server-Etage (Standard 2,5). Weicht sie von der beim Import angelegten Etage ab, wird sie als Wandhöhe übernommen (und für Ebenen ohne eigene Höhe), damit Tür- und Fenstermaße gleich bleiben |
| `floor.name`, `levelIndex`, `elevationM` | | nein | nur zur Information; der Import legt die Standard-Etage an (EG). Die eigentlichen Ebenen stehen in `browserData` |
| `rooms` | Liste | ja* | Räume, Außenwände und Treppenräume |
| `openings` | Liste | ja* | ältere Türen/Fenster im Grundriss (meist leer) |
| `wallObjects` | Liste | ja* | Türen, Fenster und Steckdosen an Wänden |
| `browserData` | Liste | ja* | Ebenen-, Treppen-, Dach- und Ansichtsdaten |

\* darf fehlen oder leer sein.

### `rooms[]`

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | Text | Verweisziel für `openings`, `wallObjects`, `browserData` |
| `name` | Text | Raumname (leer → `Raum <n>`) |
| `shapeType` | `"rectangle"` \| `"polygon"` | Zeichenart (Standard `polygon`) |
| `roomType` | `"room"` \| `"stair"` | normaler Raum oder Treppenraum (Standard `room`) |
| `wallThicknessM` | Zahl > 0 | Wandstärke (Standard 0,115) |
| `vertices` | Liste von `{ "x": Zahl, "y": Zahl }` | Eckpunkte in Reihenfolge, mindestens 3, nicht geschlossen; der Server rundet auf mm |

Die Reihenfolge der Eckpunkte bestimmt die Wandnummern: Wand `k` verläuft von `vertices[k]` nach `vertices[k+1]`
(die letzte zurück zum ersten Punkt). Die Reihenfolge der Räume bleibt beim Import erhalten.

### `wallObjects[]`

| Feld | Typ | Bedeutung |
|---|---|---|
| `id` | Text | eindeutig |
| `roomId` | Text | ID eines Raums dieser Datei |
| `edgeIndex` | ganze Zahl ≥ 0 | Wandnummer im Raum (siehe oben) |
| `objectType` | `"door"` \| `"window"` \| `"socket"` | Art |
| `x` | 0…1 | Mitte als Anteil der Wandlänge |
| `y` | 0…1 | Mitte als Anteil der Wandhöhe, von oben gemessen |
| `w`, `h` | 0,01…1 | Breite und Höhe als Anteil von Wandlänge bzw. Wandhöhe |
| `groupId` | Text | zusammengehörige Objekte (z. B. dieselbe Tür von beiden Wandseiten); leer = keine Gruppe |

Höhe in Metern = `h × Wandhöhe`, Brüstungshöhe = `(1 − (y + h/2)) × Wandhöhe`. Wandhöhe ist der Eintrag
`strom.wall.height.<floor>` in `browserData`, sonst `floor.heightM`. Werte außerhalb der Bereiche begrenzt der Server.

### `openings[]`

`id`, `roomId` (Raum der Datei oder leer), `name`, `openingType` (`"door"` \| `"window"`),
`x`, `y` (Position in m), `widthM` (Breite in m), `angleDeg` (Drehung in Grad).

### `browserData[]`

Daten, die die App nur im Browser (localStorage) speichert. Jeder Eintrag ist
`{ "key": Text, "json": beliebiger JSON-Wert }` oder `{ "key": Text, "text": Text }` (wenn der Wert kein JSON war).
Exportiert werden alle Einträge, deren Schlüssel mit `strom.` oder `strom-` beginnt und eine ID der Datei
enthält (`floor.id`, Raum-, Öffnungs- oder Wandobjekt-ID). Derzeit:

| Schlüssel | Inhalt |
|---|---|
| `strom.floorplan.layers.<floor>.list` | Ebenen: `[{ id, name, visible, heightM, slabThicknessM }]`, Index 0 = oberste Ebene |
| `….active` | ID der aktiven Ebene |
| `….roomAssignments` | `{ Raum-ID: Ebenen-ID }` |
| `….visibilityMode` | Sichtbarkeits-Voreinstellung (Solo/Nachbar/Alle) |
| `….zeroLevel151` | ID der Ebene mit Nullhöhe |
| `….stairDirections147` | `{ Raum-ID: "up" \| "down" }` Treppenrichtung |
| `….stairPairs148` | `{ Raum-ID: Raum-ID }` gepaarte Treppenräume über Ebenen |
| `….stairFlights171` | `{ gekoppelter Raum-ID: Eigentümer-Raum-ID }` |
| `….snapVisibleNeighbors143` | Andocken an sichtbare Nachbarebenen |
| `strom.floorplan.roofSlopes148.<floor>` | Dachschrägen: `[{ id, roomId, levelId, … }]` |
| `strom.floorplan.titleOffsets.<floor>` | Verschiebung der Raumbeschriftungen |
| `strom.floorplan.viewport.<floor>` | Zoom und Ausschnitt des Blueprints |
| `strom.wall.rotation.<floor>`, `strom.wall.height.<floor>` | Wandansicht: Drehung, Wandhöhe |
| `strom-stair-layout:<Raum>` | Stufen eines Treppenraums |
| `strom-stair-edge-assignments:<Raum>` | Kantenzuordnung eines Treppenraums |
| `strom-stair-treads181:<Raum>` | exakte Stufen (ab 181): `{ risers, riseM, treads: [{ step, points }], walkline: [{ x, y, s }] }`; Trittfläche `step` liegt auf `step × riseM`, `s` = Höhe der Lauflinie in Steigungen. Geht den Rechteck-Elementen vor |

Die Liste kann mit neuen App-Ständen wachsen; der Import übernimmt jeden passenden Eintrag unverändert.

## Import

1. Datei prüfen (Format, Version, Typen, eindeutige IDs, Verweise). Bei einem Fehler wird nichts angelegt.
2. Neues Objekt beim angemeldeten Nutzer anlegen, danach Räume, Öffnungen und Wandobjekte in Dateireihenfolge.
3. In jedem `browserData`-Eintrag wird jede alte ID (in Schlüssel und Wert) durch die neue ersetzt, dann in den
   localStorage geschrieben. Einträge ohne ID der Datei oder ohne `strom`-Präfix werden übersprungen.
   Danach ggf. Wandhöhe aus `floor.heightM` setzen (siehe oben).
4. Scheitert ein Schritt am Server, wird das neue Objekt wieder gelöscht. Vorhandene Objekte werden nie verändert.

Hinweis: localStorage gehört zum Browser. Ein Import auf einem anderen Rechner bringt Ebenen, Treppen und Dach
dorthin mit; Objekte, die dort nicht importiert wurden, haben dort weiterhin keine Ebenendaten.
