# IFC-Dienst der Stromnetze-App

Hält je Objekt ein Hausmodell als IFC4-Datei. Das IFC ist die einzige Datenquelle für Grundriss, 3D, Wandansicht, Verteiler, Pläne und Listen.
Jede Änderung legt eine neue, vollständige Datei ab. Alte Versionen bleiben liegen.

| Datei | Aufgabe |
|---|---|
| `ifc_kern.py` | Lesen, Befehle (Einbauten, Stromkreise, Schutzgeräte, Leitungen, Türen verschieben), Vergleich, Versionen |
| `ifc_bau.py` | Umbau: Wände verschieben, Dicke, Länge, Höhe, zeichnen, löschen; Türen, Fenster und Durchgänge anlegen, ändern, löschen. Räume, anstoßende Wände und Einbauten gehen mit |
| `ifc_plan.py` | Grundriss, Schnitt, Wandansicht als SVG im Maßstab; Raumbuch, Einbauten, Stromkreise als CSV |
| `anmeldung.py` | Sitzungen. Passwort und Objektrechte prüft die vorhandene Stromnetze-API |
| `ifc_dienst.py` | HTTP, nur auf 127.0.0.1 |
| `selbsttest.py` | Kurzer Test nach der Installation, braucht keine Hausdatei |
| `test_ifc_dienst.py` | Alle Tests: `IFC_TESTMODELL=/pfad/haus.ifc python3 -m unittest` |

## Auf dem Pi

- Programm `/opt/strom-ifc/app`, Python-Umgebung `/opt/strom-ifc/venv`, Daten `/var/lib/strom-ifc` (nur Benutzer `strom-ifc`)
- Dienst `strom-ifc.service`, Port 8096 auf localhost, nginx-Adresse `/strom-test/ifc-api/`
- Protokoll: `sudo journalctl -u strom-ifc -n 50`
- Sicherung: `/var/lib/strom-ifc/objekte` kopieren. Die Dateien `v000001.ifc` … lassen sich mit jedem IFC-Programm öffnen.

## Zugang

Browser: `POST /anmelden {nutzer, passwort}` setzt ein Cookie (14 Tage, HttpOnly, SameSite=Strict). Schreibende Aufrufe brauchen den Kopf `X-Strom: 1`.
Konten ohne Passwort kommen nur aus dem Heimnetz herein (private Adressen, bei IPv6 dasselbe Netz wie der Pi). Objekte, die nicht zum Konto gehören, bleiben gesperrt. Nach sechs Fehlversuchen gilt eine Sperre von fünf Minuten.
Programme: `IFC_TOKEN` in der Umgebung setzen und als `Authorization: Bearer` mitschicken. Ohne `IFC_TOKEN` ist dieser Weg zu.

## Adressen

`PUT /objekte/{id}` anlegen · `GET …/ansicht`, `…/ifc`, `…/verlauf`, `…/bauteile/{guid}`, `…/aenderungen?von&bis` · `POST …/befehle {basis, befehle, text, pruefen}` · `POST …/import?basis=N[&pruefen=1]` · `POST …/wiederherstellen {basis, version}` · `GET …/plan/grundriss?geschoss=EG`, `…/plan/schnitt?achse=x&pos=2.4&blick=W`, `…/plan/wand?code=WO-S`, `…/plan/raumbuch.csv`, `…/plan/einbauten.csv`, `…/plan/stromkreise.csv` · `GET|PUT …/ansichten`

`basis` ist die Version, auf der die Änderung beruht. Hat inzwischen jemand anders gespeichert, kommt 409 und nichts wird überschrieben.

## Pakete

ifcopenshell bleibt auf 0.8.5: Die Pakete ab 0.9.0 brauchen auf ARM glibc 2.38, Debian 12 auf dem Pi hat 2.36. Vor einem Wechsel mit `readelf -V` prüfen.
