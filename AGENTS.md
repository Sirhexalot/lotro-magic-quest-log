# Magic Quest Log

Aktiver lokaler Projektordner: `/Users/adrian/Developer/Lotro/MagicQuestLog`.
Der bisherige Ordner unter `/Users/adrian/Documents/07_Hobbys/Lotro/MagicQuestLog` ist ab 05.12.2026 nur noch Archiv und wird nicht weiterbearbeitet. Die DAT-Exporte liegen lokal unter `/Users/adrian/Developer/Lotro/lotro-data`; iCloud bleibt unangetastet.

## Umfang und Schutz persönlicher Daten

- Plugin ausschließlich für Aufgaben und Taten. Keine eigenständigen Gegenstands-, Titel-, Tugend- oder Rezeptbereiche ergänzen.
- Website `lotro-log-book` und andere Projekte sind getrennt und bei Plugin-Arbeiten nicht zu verändern.
- Vorhandene lokale Änderungen bewahren. Persönliche Fortschrittsdaten, insbesondere `Data/Progress.lua` und PluginData, weder überschreiben noch veröffentlichen.
- Ausgeschlossene Katalogeinträge nicht mit verlorenem Charakterfortschritt verwechseln. Bereits erledigte Einträge haben bei der Zählbarkeit Vorrang.

## Client-Verhalten

`Turbine.PluginData.Load(scope, key, callback)` liefert Daten nur beim Plugin-Start direkt. Zur Laufzeit kommt zunächst `nil`, danach der Callback. Alten Zustand behalten, bis der Callback neue Daten liefert. `nil` nicht als fehlende Datei behandeln. Regression: `tools/test_plugin.py`; Bericht: `docs/import-fix-0.5.1-2026-11-07.md`.

- Deutscher Client: `/zusatzmodule` statt `/plugins`.
- Verlässliche Prüfung aktualisierter Plugin-Dateien erfordert einen Client-Neustart; Entladen und Neuladen in derselben Sitzung ist nicht verlässlich.
- Bei Fernsteuerung des Spiels nur Einfügen (`paste`), niemals `type` verwenden.
- Kopierte Python-Umgebungen können absolute alte Pfade enthalten. Vor Nutzung prüfen, nötigenfalls lokal neu erstellen.
- Live-Abschlüsse kommen aus drei Kanälen: Aufgaben (und je nach Client auch Taten) aus dem Quest-Kanal als Kopfzeile plus Name; eine beendete Tat zusätzlich als Advancement-Zeile in der Client-Formulierung (`You have completed the deed …`, `Ihr habt die Tat … vollbracht.`, `Vous avez accompli la prouesse …`), dieselbe Zeile wird auch im Standard-Kanal angenommen. Eine solche Tat-Zeile wird ausschließlich im Tatenkatalog aufgelöst; Fortschrittsmeldungen markieren nichts, und Taten mit `replaced_by` bleiben aus dem Namensindex. Rückfalltest: `tools/test_plugin.py`.
- `Turbine.Chat.Received` ist ein geteiltes Ereignis ohne eigene Registrierungsmethode im Client. Das Feld hält eine Funktion **oder** eine Tabelle von Funktionen, und der Client ruft jede davon (`AddCallback`/`RemoveCallback` sind Helfer der Plugin-Autoren, keine Client-API; belegt in LotroCompanion, SequenceBars, Item Links Decoding). Nie direkt zuweisen: `Live.Attach` hängt an und `Live.Detach` nimmt genau einen Eintrag zurück. Die Objekt-API (`:AddCallback`) wird genutzt, wenn ein Client sie doch anbietet; die Einzelzuweisung bleibt nur Rückfall. Test: `tools/test_plugin.py`.
- Innenziele: ein Punkt in einem Innenraum (Gasthaus, Höhle, Instanz, Keller) ist kein Landschaftsort; die Spieldaten geben nur die Raumkoordinate. Map.lua erkennt den Raum über `Data.mapInteriors` (Name und Rahmen, erzeugt von `tools/build_map_index.py` aus `map-definitions.json`) und zeichnet die Landschaftskarte mit einem Eingangsbogen ohne Schrittnummer — eigene Textur `Resources/entrance.tga` mit dunkler Kontur, heller Fläche und goldener Linie, 19 × 20 px in der 24 px Trefferfläche; Detailzeile wie Fußnote sagen „Eingang — das Ziel liegt innen“. Keine Koordinate als Ziel, kein Knopf und kein Fenster ohne zeigbaren Punkt; bei ausgeblendeten Zielen schließt die Karte, wenn kein Geber bleibt. Test: `tools/test_map.py`, `tools/test_plugin.py`.
- Unload-Handler: während `Main.lua` gelesen wird, benennt die temporäre Variable `plugin` das Plugin (`plugin.Unload = …`). Ältere Clients kennen sie nicht, dort erscheint `Plugins["Magic Quest Log"]` erst nach dem Laden; dafür wird der Handler im ersten Frame gesetzt. `Turbine.Plugin.Unload` nicht überschreiben (geteilt im Apartment). `MagicQuestLog.Unload` ist idempotent und gibt Chat-Callback, Einstellungen, Frame-Handler, Fenster und `/mql` frei.
- Reihenfolge der epischen Geschichte: Vorbild ist die Website (`../lotro-log-book/tools/build_epik.py`, `web/epik-kapitel.js`). Erst die Bände, dann „Vor dem Schatten“, dann die flachen Erzählbögen (Kategorien 270, 346, 407, 481); im Band Prolog, Bücher numerisch, Zwischenspiel, Epilog. Im Buch stehen die Kapitel zuerst; Chronik, Expedition und Instanz folgen dahinter, nie dazwischen. Buchlabels werden von „Episch - Band …,“ und „Vor dem Schatten,“ befreit. Vorworte bleiben bei ihrem Band bzw. Buch und lesen sich in der Reihenfolge der Voraussetzungskette (`v`, `vo`, `pq`, `nq`), nie alphabetisch; ein Zeilenname mit Buchlabel („Buch 9, Vorwort: …“) zählt wie auf der Website als Vorwort. Eine Instanzzeile mit dem Titel eines Vorworts steht direkt dahinter, bleibt aber eine eigene Zeile (ein Aufgabenbuch versteckt keine Aufgabe). Modell: `M.EpicChains`/`M.EpicOrderKey`/`M.EpicNodeRank`/`M.EpicLabel`; Test: `tools/test_struktur.py`, `tools/test_plugin.py`.

## Quellen und Bau

README und `packaging/publish-notes.md` vor Build oder Veröffentlichung lesen. Die DAT-Exporte liegen unter `/Users/adrian/Developer/Lotro/lotro-data` (`MQL_DATA`); iCloud ist nur Archiv. Companion-Lore liegt weiterhin unter `~/Applications/LOTRO-Companion-Test`. Ein Spieltest darf nicht aus einem Stub-Test abgeleitet werden.

Für einen Plugin-Bau wird kein DAT-Export gelesen: `tools/rebuild-from-catalogue.command` nimmt den veröffentlichten neutralen Katalog aus dem lokalen Checkout `../lotro-data-catalogue` (sonst https://raw.githubusercontent.com/Sirhexalot/lotro-data-catalogue/main), prüft jede Datei gegen die Größe und SHA-256 im Build-Manifest, entpackt sie nach `~/.cache/llb-plugin` und schreibt daraus mit `llb/writers/lua_writer.py` aus `../lotro-dat-exporter` die Lua-Dateien. Nur wer den Katalog selbst neu erzeugen will, braucht den Client-Export und `python3 -m llb.catalogue` (siehe `docs/catalogue-format.md`).

