# Aufbau des Plugins

Stand: 12.12.2026, Version 0.7.0. Diese Seite sagt, welche Datei wofür
zuständig ist, damit eine Änderung an der richtigen Stelle landet.

## Quelldateien in `plugin/MagicQuestLog/`

| Datei | Aufgabe |
|---|---|
| `Main.lua` | Start, Client-Sprache, Katalogimport, `/mql`, Start-Icon, Fensteraufbau |
| `Window.lua` | Fenster, Reiter, Baum, Suche, Filterleiste, Trefferliste, Detailbereich, Textmessung |
| `Model.lua` | Katalogmodell: Baumaufbau, Suche, Filter, epische Reihenfolge, Detailblöcke |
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
  `QuestDetails_*.lua`), `MapIndex.lua`, `ItemIndex.lua`, `Landmarks.lua` und
  `manifest.json`. Der Ordner ist in git ausgenommen und gehört in das
  Release-Archiv. `Data/Progress.lua` ist persönlicher Altbestand und wird nie
  veröffentlicht oder überschrieben.
- `Resources/` enthält die mitgelieferten 32-Bit-TGA-Symbole und
  Kartenmarkierungen. Erzeugt werden sie aus `icon-sources/` mit
  `tools/build_icons.py` und `tools/build_markers.py`.

## Erzeugung und Prüfung

`tools/rebuild-from-catalogue.command` schreibt den Katalog aus dem
veröffentlichten neutralen Katalog neu. `tools/make_release.py` baut daraus das
ZIP. Die sieben Suiten stehen im README unter „Checks“; sie brauchen die
`lupa`-Umgebung unter `.venv/`.

## Release-Layout

Das Archiv hat genau einen oberen Ordner `MagicQuestLog/` mit den Plugin-Dateien,
`Data/` ohne `Progress.lua`, `Resources/`, `README.md`, `LICENSE.txt`,
`icons-NOTICE.txt` und `docs/screenshots/`.
