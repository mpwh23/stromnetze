# Update 181: exakte Stufenform für Treppen

- Treppen können exakte Trittstufen als Polygone tragen (`strom-stair-treads181:<Treppenraum>`), z. B. aus einem Grundriss-Import.
- Blueprint: Stufen wie im Grundriss sichtbar bis 1 m über bzw. unter dem Fußboden der Ebene, Rest im eigenen
  Treppenraum gestrichelt; Lauflinie mit Antritt und Pfeil. Auch im Treppendurchgang der Nachbarebene.
- 3D und Wanddetail: Stufenkörper aus den Trittflächen; Steigung aus Ebenenhöhe und Bodendicke.
- Treppeneditor: Hinweis, dass exakte Stufen gelten; „Exakte Stufen entfernen“ (mit Rückfrage) schaltet auf die Elemente zurück.
- Formatbeschreibung `docs/STROM_PROJEKTDATEI.md` um den neuen Schlüssel ergänzt. Nur Testumgebung /strom-test/.
