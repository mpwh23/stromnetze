# Update 182: Hausmodell aus der IFC-Datei

Je Objekt lässt sich eine IFC-Datei hochladen. Danach kommen alle Ansichten aus dieser Datei; sie ist die einzige Datenquelle.

- **3D Haus** ist ein IFC-Viewer: Objektbaum (nach Geschoss, Art, Raum, Gewerk) mit Suche, Ein- und Ausblenden, Eigenschaften, fünf Darstellungen, Farben nach Art, Geschoss, Gewerk oder Sicherheit der Angabe, frei liegende Schnittebenen und Schnittbox, Messen, Begehen, gemerkte Blickwinkel, Bild speichern.
- **Blueprint** zeigt den Grundriss aus dem Modell. Einbauten setzen und verschieben, Türen und Fenster verschieben, Räume umbenennen, messen.
- **Wanddetail** zeigt jede Wand mit Maßen. Einbauten setzen und ziehen, Leitungen zeichnen.
- **Verteiler**: Reihen, Schutzgeräte, Stromkreise, Zuordnung, Leitungen zwischen Einbauten.
- **IFC-Modell**: Pläne im Maßstab, Raumbuch, Einbauten- und Stromkreisliste, Versionen, IFC herunterladen und wieder einspielen.
- Die bisherige Zeichnung bleibt über „Bisherige Zeichnung“ erreichbar. Objekte ohne IFC-Datei verhalten sich wie vorher.
- Konten ohne Passwort öffnen das Hausmodell ohne Rückfrage, aber nur aus dem Heimnetz.
- 182b: ifcopenshell 0.8.5 statt 0.9.0 (0.9.0 läuft auf ARM nicht unter Debian 12); Pakete werden mit Prüfsumme und Wiederaufnahme geladen, notfalls über den Mac.
- Neuer Dienst `strom-ifc.service` (Quelle `ifc_dienst/`, Beschreibung `ifc_dienst/LIESMICH.md`). Go-Backend und Datenbank sind unverändert.

Nur Testumgebung /strom-test/.
