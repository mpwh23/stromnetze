# IFC-Dienst der Stromnetze-App

Hält je Objekt ein Hausmodell als IFC4-Datei. Das IFC ist die einzige Datenquelle für Grundriss, 3D, Wandansicht, Verteiler, Pläne und Listen.
Jede Änderung legt eine neue, vollständige Datei ab. Alte Versionen bleiben liegen.

| Datei | Aufgabe |
|---|---|
| `ifc_kern.py` | Lesen, Befehle (Einbauten, Stromkreise, Schutzgeräte, Leitungen, Türen verschieben), Vergleich, Versionen |
| `ifc_bau.py` | Umbau: Wände verschieben, Dicke, Länge, Höhe, zeichnen, löschen; Türen, Fenster und Durchgänge anlegen, ändern, löschen. Räume, anstoßende Wände und Einbauten gehen mit |
| `ifc_zeichnen.py` | Leeres Modell, Geschosse, Räume, Außenwände, Aussparungen, Treppen, Dachflächen, Räume erkennen |
| `ifc_objekte.py` | Objekttypen, Objekte, Anschlüsse, Verbindungen mit Wegsuche, offene Punkte, Fotos |
| `ifc_bauteil.py` | Bauteile eingelesener Modelle nachbessern (Name, Maß, Lage, löschen), Annahmen bestätigen |
| `ifc_analyse.py` | Fremde IFC einlesen (IFC2x3 nach IFC4, Einheiten, Kürzel, Räume), Bericht, Umwandlung der bisherigen Zeichnung |
| `ifc_plan.py` | Grundriss, Schnitt, Wandansicht als SVG im Maßstab; Raumbuch, Auslässe, Leitungen, Objekte, Stromkreise, offene Punkte als CSV |
| `anmeldung.py` | Sitzungen. Passwort und Objektrechte prüft die vorhandene Stromnetze-API |
| `ifc_dienst.py` | HTTP, nur auf 127.0.0.1 |
| `selbsttest.py` | Kurzer Test nach der Installation, braucht keine Hausdatei |
| `test_ifc_dienst.py` | Alle Tests: `IFC_TESTMODELL=/pfad/haus.ifc python3 -m unittest` |

## Teilmodelle und Netzplan (Update 185)

- Ein Objekt hat einen gemeinsamen Arbeitsstand. Jedes Bauteil gehört zu genau einem Teilmodell. Im IFC ist das eine `IfcGroup` mit ObjectType `TEILMODELL` und dem Eigenschaftssatz `Strom_Teilmodell` (Farbe, Gesperrt, Nimmt, Quelle). Bauteile ohne Gruppe gehören zum Haus.
- `GET /objekte/<id>/ifc?modell=<GUID|haus>` gibt ein Teilmodell als eigenständiges IFC aus, `POST /objekte/<id>/teilmodell?name=…` nimmt eine Datei als neues Teilmodell auf, `…?guid=…` tauscht den Inhalt aus.
- Der Netzplan besteht aus Bauteilen und Leitungen desselben IFC. Noch nicht platziert heißt: ohne ObjectPlacement. Noch nicht verlegt heißt: Kabel- oder Rohrsegment ohne Körper. Die Angaben stehen in `Strom_Netzplan` (Typ, Offen, Art, Von, Nach, Lage_strom …). Beim Platzieren und Verlegen bleibt die GUID.
- Hinter genau einem Leitungsschutzschalter liegende Teile bekommen von selbst dessen Stromkreis (`IfcDistributionCircuit`).

## Auf dem Pi

- Programm `/opt/strom-ifc/app`, Python-Umgebung `/opt/strom-ifc/venv`, Daten `/var/lib/strom-ifc` (nur Benutzer `strom-ifc`)
- Dienst `strom-ifc.service`, Port 8096 auf localhost, nginx-Adresse `/strom-test/ifc-api/`
- Protokoll: `sudo journalctl -u strom-ifc -n 50`
- Sicherung: `/var/lib/strom-ifc` kopieren, oder in der App „Sicherung mit Fotos“. Die Dateien `v000001.ifc` … lassen sich mit jedem IFC-Programm öffnen. Versionen, die mehr als 25 zurückliegen, sind mit gzip gepackt (`.ifc.gz`).

## Zugang

Browser: `POST /anmelden {nutzer, passwort}` setzt ein Cookie (14 Tage, HttpOnly, SameSite=Strict). Schreibende Aufrufe brauchen den Kopf `X-Strom: 1`.
Konten ohne Passwort kommen nur aus dem Heimnetz herein (private Adressen, bei IPv6 dasselbe Netz wie der Pi). Objekte, die nicht zum Konto gehören, bleiben gesperrt. Nach sechs Fehlversuchen gilt eine Sperre von fünf Minuten.
Programme: `IFC_TOKEN` in der Umgebung setzen und als `Authorization: Bearer` mitschicken. Ohne `IFC_TOKEN` ist dieser Weg zu.

## Adressen

`PUT /objekte/{id}` anlegen (IFC, .ifczip oder Sicherung) · `POST …/neu {name}` leeres Modell · `POST …/umwandeln {name, projekt}` · `GET …/stand`, `…/bericht`, `…/sicherung` · `POST|GET …/fotos` · `GET …/ansicht`, `…/ifc`, `…/verlauf`, `…/bauteile/{guid}`, `…/aenderungen?von&bis` · `POST …/befehle {basis, befehle, text, pruefen}` · `POST …/import?basis=N[&pruefen=1]` · `POST …/wiederherstellen {basis, version}` · `GET …/plan/grundriss?geschoss=EG`, `…/plan/schnitt?achse=x&pos=2.4&blick=W`, `…/plan/wand?code=WO-S`, `…/plan/raumbuch.csv`, `…/plan/einbauten.csv`, `…/plan/stromkreise.csv` · `GET|PUT …/ansichten`

`basis` ist die Version, auf der die Änderung beruht. Hat inzwischen jemand anders gespeichert, kommt 409 und nichts wird überschrieben. Mit `mischen: true` wird trotzdem gespeichert, wenn die neuen Befehle nichts betreffen, was seitdem geändert wurde.

## Pakete

ifcopenshell bleibt auf 0.8.5: Die Pakete ab 0.9.0 brauchen auf ARM glibc 2.38, Debian 12 auf dem Pi hat 2.36. Vor einem Wechsel mit `readelf -V` prüfen.

## Baustände und Sicherungen (186)

- Baustand: `IfcGroup` mit ObjectType `BAUSTAND` und `Strom_Baustand`. Am Bauteil `Strom_Bauzeit` mit `Ab`, `Bis`, `Abbruch`. Ohne Angabe gilt ein Bauteil als immer vorhanden.
- `GET /objekte/<id>/ifc?baustand=<guid>` gibt das Haus zu diesem Stand als eigenes IFC aus.
- `POST /sicherung-alle` packt alle Projekte des Nutzers, `/sicherungen` listet, nimmt an und gibt aus, `POST /objekte/<neu>/aus-sicherung` spielt ein Projekt als neues Objekt ein.
- `python sicherung.py auto <Datenordner>` ist der nächtliche Lauf (`strom-sicherung.timer`). Er legt nur dann etwas ab, wenn sich seit dem letzten Mal etwas geändert hat.
- Formen aus 3D-Dateien liegen als `IfcTriangulatedFaceSet` am Objekttyp und werden je Stück über `IfcMappedItem` verwendet.
