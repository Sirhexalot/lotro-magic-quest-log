# Katalogformat: `catalogue.json`

Stand: 15.12.2026 (Schema 3). Der neutrale Katalog ist die gemeinsame Bau-Eingabe für
Plugin und Website. Der Builder entscheidet einmal, was die Daten sagen; die
beiden Konsumenten formatieren daraus nur noch ihre eigene Datei.

```
DAT-Export  →  Builder  →  catalogue.json + details + edges
                             ├─ Lua-Writer  → Quests_/Deeds_/QuestDetails_*.lua
                             └─ Web-Leser   → web/daten-*.js
```

## Dateien

| Datei | Inhalt |
|---|---|
| `catalogue.json` | Kern: Aufgaben, Taten, Gebietsbaum, Name-Map, Quellen-Hashes, Zähler |
| `catalogue-details-<lang>.json` | Beschreibung, Schritte, Ziele, Belohnungen je Eintrag (eine Datei je Sprache, **kein** 1.000er-Schnitt) |
| `edges-<lang>.json` | Projektion der fertigen Felder als Kanten (siehe unten) |

Der 1.000er-Schnitt der Detailblöcke, die kurzen Lua-Schlüssel (`n`, `vl`, `v`)
und `blk` stehen **nicht** im Katalog: Sie entstehen erst im Lua-Writer, weil
sie nur dem Client-Format dienen.

## Felder eines Eintrags

Aufgaben (`quests`):

`id`, `name`, `level`, `path` (`key`/`label`), `monster_play`, `step_count`,
`scaling`, `giver_position`, `next_quest`, `previous_quests`, `repeatable`,
`daily_reset`, `time_limit`, `fellowship`, `instance`, `lotro_points`,
`reputation` (`faction_id`/`tier`), `giver`, `requires_quests`, `requires_any`,
`min_level`, `requires_other`, `session_play`, `mutually_exclusive`, und bei
Epik-Quests `epic` (Schema 3, siehe unten).

Taten (`deeds`) haben denselben Kern ohne die aufgaben-spezifischen Felder,
zusätzlich `replaced_by`.

Details (je Sprache, für Aufgaben und Taten gleich):

`description`, `steps` (`index`, `text`, `goals`: `text`, `condition`, `count`),
`targets` (`map_id`, `moormap`, `latitude`, `longitude`, `step`),
`rewards` (`kind`, `name`, `quality`, `level`, `count`, `bound`, `item_id`),
`hunting_hints`, `quest_hints`.

Positionen behalten ihre Schlüsselreihenfolge aus den Spieldaten; Jagdhinweise
tragen zusätzlich `did`, `territory`, `species`, `source`.

## Versteckte Einträge

Test- und Entwicklerinhalte werden **nicht** vom Builder gelöscht. Sie stehen im
Katalog mit `"hidden": true` und `"hidden_reason"`:

| Grund | Regel |
|---|---|
| `filtered` | `overrides.json` → `hidden_ids` oder Kategorie `Test`/`Level Up` |
| `placeholder` | Titel enthält `DNT` oder `HIDING CONTENT` |
| `zone` | Gebiet in `HIDDEN_ZONES` oder Gebietsname in `HIDDEN_AREA_WORDS` |

Lua-Writer und Web-Leser filtern genau diese Einträge. Die Daten sind damit
vollständig, und „warum fehlt Eintrag X“ hat eine Antwort in den Daten statt nur
in einer Filterregel. Die Zähler im Manifest zählen wie bisher nur sichtbare
Einträge.

## Gebietsbaum

`area_tree` enthält die benutzten Pfadknoten mit stabilen Schlüsseln
(`region:Eriador`, `zone:The Shire`, `area:The Shire:Bree`), Namen in DE/EN/FR
und dem Elternknoten. `area_names` bildet den englischen Gebietsnamen auf die
drei Sprachen ab (dieselbe Zuordnung, die die Website vorher aus `areas.json`
gelesen hat).

## Schema 3: Epische Ketten und Stationen

Schema 3 ist additiv gegenüber Schema 2; `catalogue.json` und die Detail-/
Edges-Dateien tragen `schema: 3`. Neu sind:

- `epic_chains`: 10 Ketten `{id, order, start, books:[{id, order, kind, stations:[id…]}]}`
  mit `order` 1–10, Startkette `epic:before-the-shadow` (`start: true`) und
  insgesamt 61 Buchabschnitten (inklusive leerer Bücher).
- `epic_stations`: 908 Stationen `{id, chain, chain_order, book, book_order,
  book_kind, chapter, kind, order, members:[quest_id…], implies:[station_id…],
  counts_progress}`. `order` läuft je Kette 1..n; `implies` nennt nur streng
  frühere Stationen derselben Kette und ist transitiv.
- optionales Quest-Feld `epic` nur an Epik-Quests, identisch in DE/EN/FR und
  auch an den 3 versteckten Platzhaltern: `chain`, `chain_order`,
  `start?: true`, `book`, `book_order`, `book_kind`, `role` (`chapter`/`instance`/
  `side`), bei Side `side_kind`, `station`, `chapter`, `order`,
  `counts_progress`, `variants?: [quest_id…]` (alle anderen IDs derselben
  Station) und `implies?: [station_id…]`. Side-Quests tragen keine
  Stations-/Fortschrittsfelder und nie `counts_progress: true`.
- Lua: `Quests_<lang>.lua` trägt pro Epik-Quest ein kompaktes `ep` (`c`, `co`,
  `st`, `b`, `bo`, `bk`, `r`, `sk`, `s`, `ch`, `o`, `cp`, `v`, `i`; leere Listen
  weggelassen). Die versteckten 3 Platzhalter bleiben wie alle versteckten
  Einträge aus Lua heraus; die 1.551 sichtbaren `ep` stimmen Feld für Feld mit
  dem JSON überein.

Konsumregel: Roh erledigte Quest mit `station` erfüllt diese Station; eine
erfüllte Variante erfüllt dieselbe Station, nie eigene Kapitel; erfüllte Station
erfüllt alle `implies`-Stationen (transitiv) als „aus Kette erledigt“; Side
getrennt und nie über Kette erfüllt; `counts_progress: false` (Prologe)
sichtbar, nicht gezählt; `start: true` = Startkette Before the Shadow; Ordnung
nach `chain_order`/`book_order`/`order`. Der vollständige Vertrag und die
Quellen staan in `lotro-dat-exporter/docs/catalogue-epic.md`.

## Kanten

`edges-<lang>.json` ist eine reine Projektion, keine zweite Wahrheit: dieselben
Felder, eine Richtung, `source` nennt das Herkunftsfeld. Vokabular (geschlossen):

`prerequisite · reward · ingredient · sold_by · member_of · located_in ·
detects · grants · result · dropped_in · bartered_for · part_of · same_as ·
requires_class · requires_level`

Der Aufgaben-/Taten-Builder erzeugt derzeit:

| `kind` | von | nach | `source` | Attribute |
|---|---|---|---|---|
| `prerequisite` | Aufgabe | Aufgabe | `v` / `vo` | `operator`: `and` / `or` |
| `reward` | Aufgabe, Tat | Gegenstand | `rw` | `quantity`, `selectable` |
| `located_in` | Aufgabe, Tat | Gebiet | `p` | `level`: `region`/`zone`/`area` |

`ingredient`, `sold_by`, `detects` und die Gegenstands-Kanten kommen mit den
Gegenstands-, Rezept- und Händler-Generatoren; das Vokabular steht schon jetzt
fest, damit später keine Kante bricht. Eine Kante je (`from`, `to`, `kind`);
wiederholte Belohnungen summieren `quantity`. Kanten entstehen nur für sichtbare
Einträge.

## Befehle

```sh
# Builder: DAT-Export → catalogue.json (+ details, edges) und Lua
cd lotro-dat-exporter
python3 -m llb.catalogue --no-lua \
  --export ../lotro-data/full-dat-en-de-fr-2026-11-03 \
  --enums ../lotro-data/enums/enum-names.json \
  --moormap ../lotro-data/moormap/Defaults.lua --landblocks ../lotro-data/landblock-areas.json \
  --map-definitions ../lotro-data/map-definitions.json \
  --npcs ../lotro-data/npcs-2026-11-03 \
  --did-positions ../lotro-data/did-positions-2026-11-03/positions.jsonl \
  --placed-entities ../lotro-data/placed-2026-11-03/raw.jsonl \
  --rewards ../lotro-data/rewards-2026-12-07/rewards.json \
  --catalogue ~/.cache/llb-catalogue

# nur der Lua-Writer (aus einem vorhandenen Katalog)
(cd ../lotro-dat-exporter && python3 -m llb.writers.lua_writer \
  --catalogue ~/.cache/llb-catalogue --output ../MagicQuestLog/plugin/MagicQuestLog/Data)

# Plugin aus dem veröffentlichten Katalog bauen, prüfen und installieren
MagicQuestLog/tools/rebuild-from-catalogue.command

# Website
cd ../lotro-log-book && python3 build_daten.py --sprache de --katalog ~/.cache/llb-catalogue

# Feldvergleich zweier Builds
MagicQuestLog/.venv/bin/python MagicQuestLog/tools/compare_catalogue.py \
  --catalogue <alt> <neu>
MagicQuestLog/.venv/bin/python MagicQuestLog/tools/compare_catalogue.py \
  --lua <alt> <neu>
```

Ein bequemer Komplettlauf für das Plugin ist `tools/rebuild-from-catalogue.command`:
Er holt die neue Katalogdatei samt Prüfsummen, schreibt die Lua-Dateien und führt
`verify_catalog.py` und `test_plugin.py` aus. Der Website-Bau liest denselben
Katalog aus `~/.cache/llb-catalogue`.

## Abnahme (05.12.2026)

- `Quests_*.lua`, `Deeds_*.lua`, `QuestDetails_*.lua` und `manifest.json`
  byte-identisch zum eingefrorenen Stand (Referenz:
  `~/.cache/llb-catalogue-reference`, gebaut aus `full-dat-en-de-fr-2026-11-03`
  und `rewards-2026-11-06`).
- `web/daten-<lang>.js` und `web/daten-taten-<lang>.js` für DE/EN/FR identisch
  zur alten Lua-Pipeline (6 von 6 Dateien).
- Feldvergleich über `compare_catalogue.py`: keine Unterschiede.

## Offene Punkte

- **Paket statt `sys.path`:** `lotro-dat-exporter` soll ein Python-Paket werden;
  Website und Plugin importieren dann. Der Builder liegt bis dahin im
  Plugin-Repo.
- **`rewards-stats-*`:** Der Zusatzexport enthält Statistikfelder, vier weitere
  Rahmen und vier andere deutsche Gegenstandsnamen. Der Katalog nutzt bewusst
  den Basisexport; eine Übernahme ist eine eigene Datenentscheidung, keine
  Formatfrage.
- **Volle Abdeckung:** Gegenstände, Rezepte, Händler, Sets, Instanzen usw.
  folgen nach Beziehungsdichte; Kantenvokabular und `docs/sources.md` wachsen
  dort weiter.
