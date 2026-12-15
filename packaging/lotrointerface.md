# Text for the LOTROInterface download (archive 0.9.0; description/BBCode still 0.8.3)

Everything here is meant to be pasted into the download form - nothing else.
Author-only notes live in [publish-notes.md](publish-notes.md).

The 0.9.0 archive is built but not uploaded; its prepared description and
BBCode remain the historical 0.8.3 text, and no new 0.9.0 BBCode was created.
The formatted text for 0.8.3 is [lotrointerface-0.8.3.bbcode](lotrointerface-0.8.3.bbcode);
the current copy to paste is [lotrointerface.bbcode](lotrointerface.bbcode).
The final 0.8.3 BBCode is the text supplied by Adrian, saved unchanged ("so
gespeichert"): three blocks English, Deutsch, Français with centered headers,
yellow headings, [list] features, [list=1] installation and each block's own
"What's new?" changelog. It is 6,912 characters (UTF-8 file 6,963 bytes,
Latin-1 6,912 bytes) in 126 lines. The UTF-8 file is fully encodable as
Latin-1 (ISO-8859-1); normal German umlauts/ß and French accents only (no
characters outside Latin-1, no em dashes or typographic quotes).
Older releases keep their own files (`lotrointerface-0.6.0.bbcode`,
`lotrointerface-0.5.5.bbcode`, ...).

## Fields

| Field | Value |
|---|---|
| Category | LotRO Stand-Alone Plugins → Other |
| Name | **Magic Quest Log** (must match the `.plugin` file exactly) |
| Version | 0.9.0 |
| File | `~/.cache/llb-dist/MagicQuestLog-0.9.0.zip` (built, not uploaded; 113 files, 18,021,267 bytes, SHA-256 `bb8585abc7cc8672dfc17d08a6ec551d5fb701af4201c97975cc1b0f839aea33`) |
| Description/BBCode | historical 0.8.3 text, unchanged; no 0.9.0 BBCode created |
| Author | Sirhexalot |
| Homepage | https://github.com/Sirhexalot/lotro-magic-quest-log |

## Description - short version

> Quest and deed atlas for Middle-earth: browse 15,128 quests and 5,530 deeds in
> English, German and French, sorted by region, zone and optional area with the
> Epic Story in its own branch, read details without spoilers, follow your
> progress, and show verified places on the plugin's own map - all inside the
> game.

## Description - full version

### What is this?

Magic Quest Log is a quest and deed companion that runs inside the game. It shows
quests and deeds in Middle-earth with clear geography - region > zone > optional
area, with flat lists below a place - plus the Epic Story by volume and book and
flat **Other quests** / **Other deeds** branches. Quests and deeds each have
their own docked tab, tree, filters and counters. The catalog contains 15,128
quests and 5,530 deeds per language and 638 visible area nodes in 78 zones. No
browser tab, no second monitor, no outside program: one window in the game.

### What it does

- **Three panes and two tabs.** Areas with progress bars on the left, entries or
  search hits in the middle, the selected entry on the right. Category nodes
  such as Task, Introduction or Festival are no longer tree levels.
- **Search** for part of a name, area path or quest giver. Case and accents do
  not matter; two characters start the search after a short typing pause.
- **Status quick filters** in one compact segmented row: Not started, In
  progress, Completed and All, each with a hit count. A compact level band sits
  beside them and applies on Enter or after a typing pause.
- **One Filter button, one dialog.** Active dialog filters are counted in the
  label (for example **Filter (2) ...**); status quick switches do not count.
  General options, group size, properties and level sit on the left; for quests
  a multi-select **Topic** list, for deeds **Deed type** and **Class**
  multi-select lists with live hit counts sit on the right. **Clear all**,
  **Apply** and **Reset** are included, and active choices appear as removable
  chips.
- **Counts stay live and exact.** They follow search, status, level, the chosen
  area and every other filter except the option's own group. Pending dialog
  choices survive outer changes, and counts refresh immediately when outer
  status, search, level, area or chips change while the dialog is open. The
  numbers match the list built by Apply; geographic scopes exclude Epic Story
  rows that the tree keeps in the Epic branch.
- **No spoilers by default.** Description, quest giver, requirements, chain and
  details come first; objectives and steps stay hidden until **Show objectives**
  is clicked for that entry.
- **Details from the game data.** Minimum level beside level, deed type or quest
  topic, class, origin, event and the localized deed-log tab where the client
  provides one. Rewards show items, titles, virtues, traits and emotes from the
  game's own reward table.
- **A map of its own.** A verified position opens the plugin's own map window on
  the client's map texture, with a quest-giver pin and numbered objective rings;
  an objectives switch and ring clicks mark steps. Points inside an inn, cave,
  instance or cellar become an entrance marker instead of a guessed landscape
  coordinate. No second plugin or quickslot is needed.
- **Progress while playing.** Quests and deeds finish live from the quest and
  advancement channels, stored per character, with no export or restart.
- **Older progress through LOTRO Companion.** Imports written through the LOTRO
  Log Book progress page include old completions; several characters can be
  switched in the header.
- **Honest counters.** Session plays and one side of mutually exclusive quests
  are marked and excluded; missing imports are labelled as partial instead of
  claiming a full total.
- **German, English and French.** The plugin follows the client language and
  falls back to English.

Not included: items, crafting recipes, equipment and character export.

### Companion site

Open [LOTRO Log Book](https://llb.sirhexalot.de) alongside the game for
interactive maps, quest givers, landmarks, items, recipes, factions, instances,
adventures and a travel planner. Start with the
[quest map](https://llb.sirhexalot.de/en/map/); progress import instructions
are on the [progress page](https://llb.sirhexalot.de/en/progress/).

### Installing or updating

1. Close LOTRO before replacing plugin files.
2. Open `Documents/The Lord of the Rings Online/Plugins`.
3. Extract `MagicQuestLog-0.8.3.zip` into `Plugins`; replace old plugin files.
4. Check that `Plugins\MagicQuestLog\MagicQuestLog.plugin` exists (not another
   nested `MagicQuestLog` folder).
5. Start LOTRO and type `/plugins load MagicQuestLog` (German:
   `/zusatzmodule laden MagicQuestLog`).
6. Type `/mql` to open the window.

Keep `PluginData` when updating - it holds saved settings and progress. After a
game update, restart the game to load a new catalog.

### Older quests and deeds - LOTRO Companion

1. Log in with your character in LOTRO; in LOTRO Companion (free,
   [lotrocompanion.sourceforge.net](https://sourceforge.net/projects/lotrocompanion/))
   open **Misc > Import from LOTRO...**, refresh and start.
2. Open the [progress page](https://llb.sirhexalot.de/en/progress/) and choose
   Companion's `characters` folder. It is read only in your browser; nothing is
   uploaded.
3. Click **Write into the LOTRO folder** in Chrome/Edge, or download the zip and
   unpack it into the game's `PluginData` folder.
4. Open the Magic Quest Log window again; the import is picked up without a
   restart.

Several imported characters appear in the header switch. Without an import the
plugin still works and marks totals as known only partially.

### Screenshots

Files in `docs/screenshots/` available for the download page:

1. `tree-overview.png` - tree with regions, zones and areas, Epic Story in its
   own branch, all collapsed at first.
2. `quest-details.jpg` - quest details with numbered steps and map button.
3. `quest-progress.jpg` - quests with finished and open entries and counters.
4. `deed-progress.jpg` - deeds by region and zone with finished entries.
5. `progress-characters.jpg` - LOTRO Log Book progress page with character and
   export to the plugin.
6. `map-character-switch.jpg` - web map with progress and character switch.

### Good to know

- Window and start icon remember placement and visibility; clicking the icon
  opens or hides the window.
- If the plugin does not appear, use `/plugins refresh` (German:
  `/zusatzmodule aktualisieren`) and load it again.
- The unpacked catalog with three languages is about 119 MB; the release archive
  is about 17 MB. Detail blocks load when an entry is opened.
- The map uses the client's own map textures; no MoorMap installation or second
  plugin is needed.
- Progress and settings stay in the game's `PluginData` folder and are never in
  the download archive.

### Changes

**0.8.3** - filter dialog counts stay correct when outer filters change while
the dialog is open. Status quick switches and status chips, level fields/Apply
and the level chip, search changes/clear, area selection in the tree and All
areas, facet chips and outer Clear filters refresh the live numbers immediately.
Pending dialog selections (topics, deed types/classes, groups, rewards) survive
outer changes and match the list built by Apply; closing without Apply discards
the draft; untouched dialog level fields follow an outer level change.
Geographic facet scopes exclude Epic Story rows so counts equal the tree/list.
Outer refreshes use one lightweight facet pass, with the 0.8.2 and per-option
model-call budgets respected.

**0.8.2** - filter interactions are fast again: area canonicalization and
derived record flags are computed once per dataset, accents fold in one pass,
and live facet counts share lightweight match passes (deed types and classes
together, topic toggles need no pass). Under an active narrowing (search, level
band, dialog filter or a status other than All), branches with 0 hits are hidden
automatically; the chosen area and path stay visible (dimmed when empty). No
Hits only toggle or extra tree build is added.

**0.8.1** - one Filter button opens one dialog for quests and deeds with live
Topic, Deed type and Class counts, Clear all, Apply and Reset; the separate
header Topic/Deed-type popup and Hits only toggle are gone. The header stays one
row with segmented statuses, compact level band and removable chips. Catalog
rebuilt from the 2026-12-15 schema-2 build: 15,128 quests and 5,530 deeds per
language, 638 visible area nodes in 78 zones, 8 hidden client test/placeholder
nodes filtered, 21 old area keys resolved through area aliases (527 quests and
12 deeds moved to canonical places); repeated area names are compared by key and
parent, never split at a colon.

**0.8.0** - the Deeds tab is visible again; tree and filters use explicit
structure fields: region > zone > optional area, Epic Story in its own branch,
flat Other quests / Other deeds branches, no category nodes. Catalog rebuilt
from the 2026-12-15 build (15,128 quests, 5,530 deeds per language); character
switch in the compact header row.

**0.7.x** - 0.7.0 docked Quests/Deeds tabs, three panes, status counts and level
bounds, reward item icons, own map window with entrance markers, detail blocks
and automatic hiding of empty branches while narrowing. 0.7.1 character switch
in the header; deeds temporarily hidden until areas were assigned.

**0.6.0** - live deeds from advancement-channel messages; catalog from the
published pinned source; shared names never guessed.

**Earlier** - 0.5.5 quest type/group filter; 0.5.4 shared area/topic tree; 0.5.3
duplicate class deeds once; 0.5.2 monster-play deeds excluded; 0.5.1 import and
accented-name fixes; 0.5.0 landscape navigation, Epic volumes/books, split
catalog and objectives on request; 0.1.0-0.4.0 first releases.
