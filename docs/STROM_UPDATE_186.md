# Update 186: Baustände, Beschriftung, Bohrhilfe, 3D-Dateien, Datensicherung

- **Baustand** (Knopf oben): das Haus früher, heute und nach einem geplanten Umbau, in allen Rubriken. Bisherige Stände entstehen aus den Angaben zur Herkunft. In einem geplanten Stand lassen sich Wände, Türen und Einrichtung abbrechen, neue Wände zeichnen und Teile versetzen, ohne das heutige Haus zu ändern. „Unterschied“ färbt neu rot und Abbruch gelb. „Umbau ist fertig“ macht daraus das heutige Haus. Jeder Stand geht als eigenes IFC hinaus.
- **Beschriften** (Leitungen, Sicherungen und Stromkreise; Netzplan, Verteiler): Streifen in echter Größe und Belegungsplan, zum Drucken, als PDF oder SVG.
- **Bohren** (Wanddetail): zeigt zu einer Stelle Leitungen und Auslässe in und hinter der Wand, Installationszonen nach DIN 18015-3 und die nächste Stelle ohne Eintrag.
- **3D-Datei laden** (Objekte, Neu platzieren): GLB, glTF, OBJ und STL mit Vorschau, Einheit, Drehung und Vereinfachung.
- **Sicherungen** (Nutzer & Objekt): alle Projekte in eine Datei, auf dem Server ablegen, hochladen und zurückholen. Zurückgeholtes kommt immer als neues Objekt.
- Auf dem Pi: `strom-sicherung.timer` sichert jede Nacht um 3:17 Uhr Hausmodelle und Datenbank nach `/var/backups/strom`. Ein zweites Ziel lässt sich in `/etc/strom/sicherung.conf` eintragen (`ZWEITZIEL=/mnt/usb/strom`).

Setzt mindestens Update 181 voraus. 182b bis 185 sind enthalten. Nur Testumgebung /strom-test/, /strom/ bleibt unverändert.
