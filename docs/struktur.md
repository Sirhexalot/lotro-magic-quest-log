# Aufbau des Plugins

Stand: 15.12.2026, Version 0.7.1. Diese Seite sagt, welche Datei wofür
zuständig ist, damit eine Änderung an der richtigen Stelle landet.

## Quelldateien in `plugin/MagicQuestLog/`

| Datei | Aufgabe |
|---|---|
| `Main.lua` | Start, Client-Sprache, Katalogimport, `/mql`, Start-Icon, Fensteraufbau |
| `Window.lua` | Fenster, Reiter (Taten derzeit hinter `SHOW_DEEDS = false` ausgeblendet), Baum, Suche, Filterleiste mit Thema-/Taten-Typ-Popup und Chips, Trefferliste, Detailbereich, Charakter-Umschalter im Kopf (bei mehreren Charakteren), Textmessung |
| `Model.lua` | Katalogmodell: Baumaufbau aus `rg`/`zn`/`ar` (Region > Zone > optionales Untergebiet) plus eigener Epik-Zweig und flache Zweige „Weitere Taten/Aufgaben“, Suche, Themen-/Typ-/Klassen-/Belohnungsfilter, epische Reihenfolge, Detailblöcke mit `ml`, `ty`/`tp`, `cl`, `ev`, `dt`/`dg` |
| `Map.lua` | eigenes Kartenfenster: Client-Textur, Kartenrahmen, Markierungen, Eingangsbogen |
| `Frame.lua` | gemeinsamer Fensterrahmen und flache Bedienelemente |
| `Tooltip.lua` | Gegenstands- und Hinweis-Tooltips |
| `Texture.lua` | TGA-Texturen mit echter Alpha-Transparenz zeichnen |
| `Icon.lua` | Start- und Plugin-Symbol (eigene Marke) |
| `Theme.lua` | Farben, Schriftgrößen und feste Maße |
| `Strings.lua` | Oberflächentexte für Englisch, Deutsch und Französisch |
| `Settings.lua` | Einstellungsdatei, Zahlen als Text (kein Dezimalkomma) |
| `Characters.lua` | Charakterliste und Companion-Import je Charakter |
| `Live.lua` | Abschlüsse aus Aufgaben- und Advancement-Kanal |
| `Perf.lua` | Zeitmessung für `/mql zeit` |
| `Class.lua` | Klassennamen für Anzeige und Import |

`Data/` und `Resources/` liegen daneben:

- `Data/` enthält den erzeugten Katalog (`Quests_*.lua`, `Deeds_*.lua`,
  `QuestDetails_*.lua`), die Ortsnamen und Elternbeziehungen aus `area_tree`
  (`Structure.lua`, erzeugt von `tools/build_structure_index.py`), `MapIndex.lua`,
  `ItemIndex.lua`, `Landmarks.lua` und `manifest.json`. Der Ordner ist in git ausgenommen und gehört in das
  Release-Archiv. `Data/Progress.lua` ist persönlicher Altbestand und wird nie
  veröffentlicht oder überschrieben.
- `Resources/` enthält die mitgelieferten 32-Bit-TGA-Symbole und
  Kartenmarkierungen. Erzeugt werden sie aus `icon-sources/` mit
  `tools/build_icons.py` und `tools/build_markers.py`.

## Erzeugung und Prüfung

`tools/rebuild-from-catalogue.command` schreibt den Katalog aus dem
veröffentlichten neutralen Katalog neu und erzeugt dabei auch `Structure.lua`. `tools/make_release.py` baut daraus das
ZIP. Die sieben Suiten stehen im README unter „Checks“; sie brauchen die
`lupa`-Umgebung unter `.venv/`.

## Vorübergehend in 0.7.1

- Der Reiter „Taten“ ist über `SHOW_DEEDS = false` in `Window.lua` ausgeblendet;
  die Tab-Leiste hat einen Aufgaben-Reiter, das Fenster startet auf Aufgaben.
  `SetKind("deeds")` und der Taten-Code bleiben vollständig erhalten.
- Bei mehr als einem bekannten Charakter erscheint im 26-px-Kopf der
  Charakter-Umschalter; die Liste markiert den aktuellen Charakter und meldet die
  Auswahl über `ShowCharacterRequest` an `Main.lua` (`ShowCharacter`).

## Release-Layout

Das Archiv hat genau einen oberen Ordner `MagicQuestLog/` mit den Plugin-Dateien,
`Data/` ohne `Progress.lua`, `Resources/`, `README.md`, `LICENSE.txt`,
`icons-NOTICE.txt` und `docs/screenshots/`.
