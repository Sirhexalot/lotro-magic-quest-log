# Aufbau des Plugins

Stand: 15.12.2026, Version 0.9.0. Diese Seite sagt, welche Datei wofür
zuständig ist, damit eine Änderung an der richtigen Stelle landet.

## Quelldateien in `plugin/MagicQuestLog/`

| Datei | Aufgabe |
|---|---|
| `Main.lua` | Start, Client-Sprache, Katalogimport, `/mql`, Start-Icon, Fensteraufbau |
| `Window.lua` | Fenster, Reiter Aufgaben und Taten (`SHOW_DEEDS = true`), Baum, Suche, einzeilige Filterleiste mit einem Filterknopf und Chips, ein Filterdialog (Allgemein/Stufe/Thema bzw. Belohnungen/Taten-Typ/Klasse mit Trefferzahlen), Trefferliste, Detailbereich, Charakter-Umschalter im Kopf (bei mehreren Charakteren), Textmessung, Auflösen alter Area-Pfade über `area_aliases` |
| `Model.lua` | Katalogmodell: Baumaufbau aus `rg`/`zn`/`ar` (Region > Zone > optionales Untergebiet) plus eigener Epik-Zweig (Schema-3-Ketten/Bücher/Stationen aus `ep`) und flache Zweige „Weitere Taten/Aufgaben“, Suche, Themen-/Typ-/Klassen-/Belohnungsfilter, gemeinsame Epik-Fortschrittsauswertung (Stationen, Varianten, transitive `implies`, Side/Prolog), Detailblöcke mit `ml`, `ty`/`tp`, `cl`, `ev`, `dt`/`dg`; löst `area_aliases` auf und filtert `hidden`-Keys, Elternbeziehung statt Doppelpunkt-Zerlegung |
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
  `QuestDetails_*.lua`), die Ortsnamen, Elternbeziehungen, `hidden`-Keys und
  `aliases` aus `area_tree`/`area_aliases` (`Structure.lua`, erzeugt von
  `tools/build_structure_index.py`), `MapIndex.lua`, `ItemIndex.lua`,
  `Landmarks.lua` und `manifest.json`. Der Ordner ist in git ausgenommen und
  gehört in das Release-Archiv. `Data/Progress.lua` ist persönlicher Altbestand
  und wird nie veröffentlicht oder überschrieben.
- `Resources/` enthält die mitgelieferten 32-Bit-TGA-Symbole und
  Kartenmarkierungen. Erzeugt werden sie aus `icon-sources/` mit
  `tools/build_icons.py` und `tools/build_markers.py`.

## Erzeugung und Prüfung

`tools/rebuild-from-catalogue.command` schreibt den Katalog aus dem
veröffentlichten neutralen Katalog (Schema 3 additiv neben Schema 2) neu,
prüft Manifest, Größe und SHA-256 jeder Datei und erzeugt dabei auch
`Structure.lua`. `tools/build_structure_index.py` akzeptiert Schema 1/2/3,
lässt hidden Knoten aus `labels`/`parents` heraus und schreibt `hidden` und
`aliases` in `Structure.lua`. `tools/verify_catalog.py` prüft das Manifest,
hidden Keys außerhalb des sichtbaren Index, Alias-Ziele und Area-Eltern; bei
Schema-3-Daten zusätzlich das vollständige Epikmodell (10 Ketten, 61
Buchabschnitte, 908 Stationen, 1.554 Epik-Quests inklusive 3 versteckter
Platzhalter, identische `ep`-Felder in DE/EN/FR, Rollen/Reihenfolgen/Buch- und
Stationszugehörigkeit, Varianten, transitive frühere `implies`, Side ohne
Stationsfortschritt und exakte Gleichheit von Lua-`ep` und JSON). Es verlangt
nicht, dass Area- und Zonennamen global eindeutig sind. `tools/make_release.py`
baut daraus das ZIP. Die sieben Suiten stehen im README unter „Checks“; sie
brauchen die `lupa`-Umgebung unter `.venv/`.

## Epik-Kettenmodell und Schema 3 (0.9.0)

- `ep` bleibt auf jedem Aufgaben-Datensatz unverändert erhalten; der Plugin-
  Fortschritt wird ausschließlich daraus abgeleitet (`Model.EpicStatic`,
  `Model.EpicEvaluate`) und nie in Rohprogress oder Importsätze geschrieben.
- Eine roh erledigte Quest erfüllt ihre Station (`ep.s`); eine erfüllte Variante
  erfüllt dieselbe Station, Varianten erscheinen nie als eigene Zeilen/Kapitel.
  Eine erfüllte Station erfüllt alle Stationen aus `ep.i` (bereits transitiv) als
  „aus Kette erledigt“ (`epicState == "implied"`), getrennt von rohem „Erledigt“.
- Side-Quests (`ep.r == "side"`) werden im Abschnitt „Nebeninhalt“ getrennt
  gezeigt, nie gezählt und nie über eine Kette erfüllt. Stationen mit
  `counts_progress == false` (Prologe) bleiben sichtbar, zählen aber nicht.
  `start: true` markiert die Startkette Before the Shadow. Die Reihenfolge folgt
  `chain_order`, `book_order` und Station-`order`; Buchzähler zählen Stationen,
  nicht Mitglieder. Eine Station erscheint einmal als Gruppe, ihre Details
  nennen Kapitel, Instanzen und Varianten.
- Allgemeine Aufgaben-/Tatenzähler (Fußzeile „Katalog“, nicht-epische Zweige)
  bleiben roh und unverändert; Baum und Epikfilter zählen erfüllte zählbare
  Stationen. Die alte Namens-/Kategorien-/Voraussetzungsheuristik
  (`M.EpicChains`) läuft nur noch für synthetische Daten ohne `ep`.
- Tests: `tools/test_struktur.py` (Epikmodell, neutraler Katalog-Teststand
  762/507/512/5/60, Varianten, Transitivität, parallele Zweige, Side/Prolog,
  Startkette, Stationsdetails, Sortierung, Konsistenz),
  `tools/test_plugin.py` (Fenster, implizite Statusanzeige, Variantensuche,
  Stationsdetails, 0/0-Prolog, Filterlisten).


## Filterdialog (0.8.1)

- Die Kopfzeile hat genau einen Filteröffner (`questFilterButton`): „Filter …“
  bzw. „Filter (n) …“, wobei `n` aktive Dialogfilter zählt; Status-Schnellschalter
  (Offen/Begonnen/Erledigt) zählen nicht. Der frühere Thema-/Taten-Typ-Knopf und
  sein Popup sowie „Nur Treffer“ sind entfernt (`onlyHits` wird aus alten
  Einstellungen ignoriert).
- Status bilden eine zusammenhängende Segmentgruppe mit kleinen Zahlen; schmale
  Fenster nutzen die kurzen Statuswörter. Stufe steht kompakt als
  „Stufe [ ]–[ ]“ in derselben Zeile wie Status und Filterknopf; nur bei extrem
  schmalem Fenster bricht die Zeile um.
- `Window:BuildFilterWindow`, `PrepareFilterDialog`, `LayoutFilterDialog`,
  `UpdateFilterCounts`, `DialogState` und `DialogFacetValues` bauen den einen
  Dialog für Aufgaben und Taten. Thema (Aufgaben) bzw. Taten-Typ und Klasse
  (Taten) sind zweispaltige Auswahlzeilen mit Kästchen und Trefferzahl; die
  Zahlen nutzen `FacetCounts` mit Suchbegriff, Status, Stufe, übrigen Filtern,
  Gebiet und ohne die eigene Gruppe. Umschalten berechnet nur die Zahlen neu;
  erst Übernehmen wendet an und speichert, Zurücksetzen leert die
  Dialogauswahl bis zum Übernehmen. Chips entfernen weiterhin sofort einzeln.
- Leere Zweige mit 0 Treffern werden bei aktivem Narrowing (Suche, Filter,
  Status, Stufe u. ä.) automatisch ausgeblendet; das gewählte Gebiet und sein
  Pfad bleiben sichtbar (gedimmt, wenn es keine Treffer hat). Ist der Baum
  leer, werden keine Zweige erfunden; der bisherige Leer-Hinweis mit
  Zurücksetzen und „Alle Gebiete“ bleibt. Es gibt keinen „Nur Treffer“-Schalter
  und keinen solchen String.

## Filterleistung (0.8.2)

- `Model.Build` berechnet die Kanonisierung der Orts-Keys (`rg`/`zn`/`ar`
  über `area_aliases`/`hidden`) und die abgeleiteten Datensatzflags (`tb`,
  `epic`, `chronicle`, Quest-Gruppe/-Typ) einmal je Datensatz statt bei jedem
  Such-, Filter- oder Baumdurchlauf; `M.Normalize` faltet Akzente in einem
  UTF-8-Durchlauf. Die Filterprüfung liegt in einer gemeinsamen Funktion für
  Baum und Zähler.
- `Window:FacetCountsMany` lässt Aufgaben-Themen bzw. Taten-Typ und -Klasse in
  einem leichten `Model.Build`-Durchlauf zählen (mehrere Facetten mit je
  eigener `skip`-Gruppe). `UpdateFilterCounts` zählt nur die tatsächlich
  betroffene Gruppe: ein Taten-Typ-Klick aktualisiert nur die Klassenzahlen,
  ein Klassen-Klick nur die Typzahlen, ein Thema-Klick auf Aufgaben gar nichts
  (die eigene Gruppe wird ohnehin übersprungen); mehrere Gruppen teilen einen
  Durchlauf. Übernehmen und Chips bauen einmal den Baum. Der Regressionstest
  in `tools/test_plugin.py` prüft das harte `Model.Build`-Aufrufbudget und die
  exakte Gleichheit der kombinierten Zählung mit `FacetCounts`.

## Offener Filterdialog und äußere Änderungen (0.8.3)

- Solange der Filterdialog sichtbar ist (`Window:FilterDialogOpen`), aktualisiert
  `Window:RefreshOpenFilterCounts` die Trefferzahlen nach jeder äußeren
  Filteränderung: Status-Schnellschalter und Status-Chips (`SetFilter`), Stufe
  anwenden/leeren und der Stufen-Chip (`ApplyLevel`), Suche/Suche leeren
  (`Search`), Gebietswahl im Baum (Zeilenklick) und „Alle Gebiete“
  (`ShowAllAreas`), Filter-Chips (`RequestRebuild` sofort), außen
  „Filter zurücksetzen“ (`ClearFilters`) sowie Fortschritts-/Kontextwechsel
  (`SetProgress`, `SetContext`). Der Dialog bleibt offen, die pending Auswahl
  in seinen Controls bleibt erhalten.
- `DialogState` liest die pending Facetten/Gruppen/Belohnungen weiter aus den
  Dialog-Controls; die äußere Lage kommt aus Status, Suche, Gebiet und Stufe.
  `SyncFilterDialogLevel` übernimmt eine äußere Stufenänderung in die
  Dialog-Stufenfelder, solange diese nicht als pending bearbeitet wurden; eine
  pending Stufe bleibt stehen und gilt beim Übernehmen. Schließen ohne
  Übernehmen verwirft den Entwurf wie bisher.
- Geografische Facettenbereiche (`region:`/`zone:`/`area:`) zählen keine
  Epik-Zeilen, weil diese im Baum und in der Liste unter „Epische Geschichte“
  hängen; damit entsprechen die Dialogzahlen der Liste, die Übernehmen baut.
- Die Aktualisierung löst keinen zusätzlichen Baum-Build aus: eine äußere
  Status-/Gebiets-/Chip-Änderung kostet einen leichten Facetten-Durchlauf
  (Aufgaben-Thema bzw. Taten-Typ und -Klasse kombiniert); Suche, Stufe und
  äußeres Zurücksetzen bauen wie bisher einmal den Baum. Tests:
  `tools/test_plugin.py`, `tools/test_features.py`.

## Katalog-Schema 2 und Area-Migration (0.8.1)

- Die generierten Lua-Daten stammen aus dem Schema-2-Build 2026-12-15 (638
  sichtbare Area-Knoten plus 8 hidden Knoten in `area_tree`, 679 Client-Areas in
  `areas.json`). Hidden Client-Test-/Platzhalter-Areas werden im Baum nicht
  gezeichnet; Quest-Datensätze, die eine solche Area in `ar` nennen, fallen auf
  ihre sichtbare Zone zurück.
- 21 alte Area-Keys sind nicht mehr im Baum. `Structure.aliases` enthält die
  Zuordnung aus `catalogue.area_aliases`; `Window:ResolveStateAliases` löst alte
  Pfade in `areaPath`, `expanded` und `searchExpanded` vor dem Aufbau auf und
  bildet den kanonischen Pfad aus der Elternkette. Alte Keys werden nie an
  Doppelpunkten zerlegt; Zonennamen wie `Tales of Yore: Azanulbizar` bleiben
  intakt, Mehrzonen-Areas hängen über `parents` an jeder Zone.
- Das Plugin nutzt keine Area-Client-IDs und keine Area-Icons aus `areas.json`
  oder `area_tree`: Baum und Detailansicht verwenden weiterhin nur die Keys
  `rg`/`zn`/`ar` mit `Structure.labels`/`Structure.parents`; die Karte nutzt
  `MapIndex.lua` aus den Map-Definitionen.

## Taten und Charakter-Umschalter (0.8.0)

- Der Reiter „Taten“ ist über `SHOW_DEEDS = true` in `Window.lua` sichtbar;
  die Tab-Leiste hält Aufgaben- und Taten-Reiter, das Fenster startet auf
  Aufgaben. Der Wechsel baut den Taten-Baum aus `rg`/`zn`/`ar` und `ty`/`cl`
  und schaltet die Filterleiste auf Taten-Typ und Klassen um; `SetKind("deeds")`
  und der Taten-Code bleiben vollständig erhalten.
- Bei mehr als einem bekannten Charakter erscheint im 26-px-Kopf der
  Charakter-Umschalter; die Liste markiert den aktuellen Charakter und meldet die
  Auswahl über `ShowCharacterRequest` an `Main.lua` (`ShowCharacter`).

## Release-Layout

Das Archiv hat genau einen oberen Ordner `MagicQuestLog/` mit den Plugin-Dateien,
`Data/` ohne `Progress.lua`, `Resources/`, `README.md`, `LICENSE.txt`,
`icons-NOTICE.txt` und `docs/screenshots/`.
