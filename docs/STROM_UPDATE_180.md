# Update 180: Objekt (Projekt) als Datei exportieren und importieren

- Seitenleiste „Nutzer & Objekt“: neue Knöpfe **Objekt exportieren** und **Objekt importieren**.
- Export: lädt `<Objektname>_<JJJJMMTT-hhmm>.strom.json` herunter mit Räumen, Türen/Fenstern/Steckdosen,
  älteren Öffnungen sowie Ebenen-, Treppen-, Dach-, Nullhöhen- und Ansichtsdaten aus dem Browser.
- Import: legt immer ein **neues** Objekt beim angemeldeten Nutzer an (bei gleichem Namen „(Import)“),
  vergibt neue IDs und schlüsselt die Browser-Daten um. Vorhandene Objekte bleiben unverändert;
  bei einem Fehler wird das halb angelegte Objekt wieder entfernt.
- Formatbeschreibung: `docs/STROM_PROJEKTDATEI.md`.
- Nur Frontend; Backend und Datenbank unverändert. Nur Testumgebung /strom-test/.
