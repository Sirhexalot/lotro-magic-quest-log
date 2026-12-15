# Magic Quest Log

A standalone LOTRO plugin for quests and deeds. The catalog covers German,
English and French; the plugin follows the client language and falls back to
English.

The repository contains the plugin, the tools and the icons. The generated
catalog (~119 MB unpacked) is **not** in the repository — it ships as a release
archive (about 17 MB).
Your progress never enters it: it lives in the game's own `PluginData` folder.

**Companion site:** the same quests as a map, with your progress, at
<https://llb.sirhexalot.de/> ([source](https://github.com/Sirhexalot/lotro-log-book)).
Its **Progress** page also brings your older progress into the plugin (see below).

## What the plugin does

- **Quests and deeds as docks.** The active tab is a frameless strip on the left
  edge of the window; it moves with the window and stays on screen. Quests and
  deeds each have their own docked tab, tree, filters and counters.
- Three panes: **areas** with progress bars on the left, the area's entries or
  the search hits in the middle, the selected entry on the right. Without a
  selection and without a search the middle pane only explains what to do.
  The tree follows evidenced geography only: **region → zone → optional area**
  (built from the catalogue's `regions`/`zones`/`areas`), with every entry of a
  place in a flat list below it; a multi-zone entry appears in each affected
  zone and counts once per ID. Epic story keeps its own branch by volume/book;
  quests and deeds without a zone sit in flat **Other quests** / **Other deeds**
  branches. Category nodes such as Task, Introduction or Festival are no tree
  levels. Areas start collapsed. Long names wrap and the row grows instead of
  running into the row below.
- **Search** over name, area path and quest giver, ignoring case and accents,
  from two characters and after a short typing pause. The middle pane becomes a
  flat hit list and every hit names its area; clicking an area in the tree ends
  the search.
- **Quick filters** with a hit count each: *not started*, *in progress*,
  *completed* and *all* form one compact segmented group in the header. The
  numbers follow search, level and dialog filters, not the selected status. The
  header stays one row at the default width and in compact mode: narrow windows
  use the short status words (Open/Started/Done/All) and the level band reads
  **Level [ ]–[ ]**, without the from/to words. A level band in the header
  applies on Enter or after a typing pause. The one **Filter …** button opens
  the dialog; with active dialog filters its label names the count (for example
  **Filter (2) …**); status quick switches do not count. *Requirements met* lives
  only in the dialog: open quests whose level, earlier quests and one-of-several
  choice the character satisfies. Group boxes are restrictive (none ticked means
  no narrowing), and the properties the client records (daily, repeatable,
  instance, scaling) narrow the same way. The dialog has two columns: general,
  group size, properties and level on the left; for quests a multi-select
  **Topic** list on the right, for deeds **Deed type** and **Class** multi-select
  lists, each with live hit counts and **Clear all**. Counts follow the search,
  status, level, other filters, chosen area and every group except the option's
  own group; toggling in the dialog updates the numbers without rebuilding the
  list. While the dialog is open, outer changes (status, search, level band,
  chosen area, removing/adding chips or Clear filters) refresh the live numbers
  immediately: pending dialog choices stay selected and the numbers follow the
  list that Apply would build. **Apply** commits and saves every dialog value
  (including topics, deed filters, rewards, level band and requirements);
  **Reset** clears the dialog and only takes effect on Apply. Active filters
  appear as removable chips that clear one at a time immediately. Bounds are
  stored as whole numbers in text, so a German client's decimal comma cannot
  break the settings file.
- **Structure and filter stay apart.** The model always keeps every area; a
  search, level band, dialog filter or a status other than *all* narrows what
  the tree draws. Each visible branch then names its hits alone (no second
  number beside a progress bar), and branches with zero hits are hidden
  automatically — no separate toggle or string is needed. The chosen area and
  the path down to it always stay visible (dimmed when they have no hits); when
  nothing matches, the tree shows no rows and the existing empty line and reset
  actions remain. **Expand all** and **Collapse all** under the tree open or
  close every level; clicking the free space below the last branch returns to
  *All areas*.
- Areas show their **level range** ("Level 9-25", the middle half of their quest
  levels); quests whose level follows the character read "~". Every entry shows
  its level, and names that occur twice show their quest giver.
- On the right, a scrollable list of blocks: **description**, **who and where**
  (area, quest giver, a **Show on map** button with the verified coordinate, or
  an honest note when there is none), **details** (minimum level beside level,
  deed type or quest topic, class, origin, event, and the localized deed-log tab
  where the client enum provides one), **objectives**, **rewards**,
  **requirements**, **chain** and the catalogue address. Empty fields leave no
  line. **No spoilers by
  default:** the objectives and steps stay hidden until "Show objectives" is
  pressed for that entry. Known objective counts read "required: 10"; running
  counters ("44/75") come from the LOTRO Companion import, matched by objective
  and condition number, and say so. Requirements are marked done or open.
- Clicking an area shows its level range and its finished/total count. The footer
  names all three numbers separately: area progress, the **unfiltered** catalogue
  (finished/total) and the matches in the middle pane — a search or level band
  never looks like a smaller catalogue. With no hits at all, the middle pane names
  the filter; in a chosen area it says which area is empty, which other area has
  the next hits, and offers *Reset filters* and *Matches in all areas* without
  silently dropping the choice.
- The counters show what a character can still do, not what merely exists: a
  **session play** is never written to the journal, and of two quests that rule
  each other out only one can be taken. Both are marked in the tree ("session
  play", "not possible") and stay out of the numbers. The details say why.
- **Progress** from two sources: what LOTRO Companion knew, brought in through
  the map site, and the chat for what you finish while playing — quests from the
  quest channel, deeds from the advancement channel. The
  tree and the headline then show "finished / total" (e.g. `(163/276)`) and the
  details a green check. Without an import the totals are labelled as partial
  ("finished (known)"), because a live session cannot know older history — never
  an invented full count.
- **Several characters:** the plugin reads one import per character of this
  server, and the window shows the logged-in character's progress. With more than
  one imported character, a compact character switch sits in the 26 px header
  row: it names the shown character, opens the list of names and switches the
  progress, tree and counters to the chosen character; live completions only ever
  come in for the logged-in character.
- **A map of its own.** The **Show on map** button in "who and where" opens the
  client's own map texture for the entry's game map, with a pin on the quest
  giver and numbered rings on its objectives. One switch toggles the rings; a
  click on a ring closes the map and marks that step in the detail blocks. The
  button appears only for a verified position — without one the pane keeps its
  honest note and opens nothing. No quickslot, no second plugin, no zoom or pan.
- **Inside a room.** A point that lies in an inn, cave, instance or cellar is no
  landscape place: the game gives the room's own coordinate, not one on the
  landscape. Such a point becomes an **entrance** marker — the landscape map
  with an arch instead of a step number, and the row and footer say "Entrance —
  the target lies inside". No coordinate is passed off as the goal inside. The
  room frames come from the same generated index; a record with no placeable
  point at all keeps its honest note and gets no button.
- The detail pane names the catalogue address of the shown entry
  (`llb.sirhexalot.de/de/aufgabe/7000000C`) as selectable text, built from the
  client language, the kind and the id. The client opens no browser, so the line
  is meant to be read off and typed. Previous and next entries of a quest chain
  are buttons that jump within the catalogue.
- **Rewards from the game's own reward table.** Quests and deeds show what they
  grant: items (including "choose one"), titles, virtues, traits and emotes, with
  item quality, item level and binding. Item rewards also carry the game's own
  icon: a quickslot bound to the item id (`ShortcutType.Item`, zero stack
  reference) lets the client draw icon and its own tooltip. If the client refuses
  the shortcut, the plugin falls back to its resource-id texture and a drawn
  tooltip (name in quality colour, item level, minimum level, "choose one"). Names
  and texts are translated;
  nothing is guessed. Quest XP and money are not shown, because the client's default
  calculation is not decoded yet.
- Some defeat-enemy deeds have separately labelled **possible hunting locations**
  from our own game-data exports. Only simple territory/species defeat rules and
  base-world outdoor placements are supported; additional predicates, exclusions,
  item-drop events and other content layers are not guessed. Hints stay behind
  “Show objectives”. They name recorded placements, never a claimed
  hunting-area centre. The companion site groups nearby placements visually.
- Window in the client's own style: title bar, close button, draggable.
- **Start icon** at the right screen edge: a click opens or hides the window, a
  drag moves it. Window and icon position as well as visibility are remembered.
- Test and developer content is hidden, and the tests keep it that way.

Not included: items, crafting, equipment and character export.

**Collecting deeds above all?** Have a look at
[Deed Tracker](https://www.lotrointerface.com/downloads/info1139-DeedTracker.html)
by b414213562 — a mature plugin just for deeds, with LOTRO points, virtue
experience and the resolution of identically named deeds. Magic Quest Log is
mainly about quests; both work side by side.

## Screenshots

Tree by region, zone and area — with the epic story in its own branch. All nodes
start collapsed:

![The tree: regions, epic story and the special branches](docs/screenshots/tree-overview.png)

Description and objectives split into steps, with the verified position and the
map button underneath:

![Quest details with numbered steps and the map button](docs/screenshots/quest-details.jpg)

Progress while playing — every branch counts what you have finished:

![Quests with finished and open entries](docs/screenshots/quest-progress.jpg)

Deeds use the same tree and the same counters:

![Deeds by region and zone with finished entries](docs/screenshots/deed-progress.jpg)

Older progress comes from LOTRO Companion through the map site's Progress page —
read in your browser, nothing is uploaded:

![The Progress page with a loaded character and the export to the plugin](docs/screenshots/progress-characters.jpg)

The same progress on the web map, with a character switch in the menu:

![The web map with progress and the character switch](docs/screenshots/map-character-switch.jpg)

## Using it

- `/mql` opens or hides the window; `/mql show` and `/mql hide` are explicit.
- **Show on map** is a plain button in the detail pane, next to the verified
  coordinate. It opens the plugin's own map window; there is no quickslot and no
  second plugin. The map is drawn from the client's own texture, so it needs no
  add-on and no slash command.
- To pick up a new catalog after a game update, **restart the game**. Unloading
  and loading the plugin again in the same session can fail — the client is
  32-bit and does not manage to import the large catalog a second time; it then
  answers "Laden von 'MagicQuestLog' nicht möglich" and writes nothing to
  `Script.log`. A restart always loads the files from disk. In a **German
  client** every plugin command is called `Zusatzmodule` instead of `/plugins`
  (use `/zusatzmodule manager` for the manager).

## Watching your progress

The client announces a finished quest in the quest channel as a header line plus
the name (`Completed:`, `Abgeschlossen:`, `Terminé :`). Deeds arrive the same way
on some clients; on others a finished deed is one line in the client's own
wording, in the **advancement channel** (also accepted on the standard channel):

| Client | Line |
|---|---|
| English | `You have completed the deed <name>` |
| German | `Ihr habt die Tat <name> vollbracht.` |
| French | `Vous avez accompli la prouesse <name>.` |

The plugin listens on all three, so a quest or deed you finish shows up
immediately — no companion export, no restart.

What that means in practice:

- Ids seen live are stored **per character** in the client's own plugin data
  (`MagicQuestLog_Live_<name>`). A live session never overwrites an import and an
  import never overwrites a live session; both are merged for display.
- The **name** in a deed line is searched in the deed catalog only, so a quest
  that shares the name is never marked from it. A line that only reports progress
  marks nothing, and a deed the catalog replaced is not looked up under its old
  id. The quest channel's plain completed header marks whichever catalog holds
  the name exactly once.
- The message carries a **name, not an id**. 639 quest names and 237 deed names in
  the German catalog belong to more than one entry (race and class variants,
  repeatable lines). A shared name is **never** assigned to a guess: nothing is
  marked and the chat names what could not be assigned. Those stay in a list, so a
  later version or a manual decision can resolve them.
- Because a live session starts at zero, the headline says "finished (known)"
  until an import supplies the older history.

## Licence

The plugin and its tools are MIT licensed; see `LICENSE`. The icons are a
separate case: they come from Lucide under the ISC licence (see
`icon-sources/NOTICE`); the two plugin marks are the project's own wordmark. The
quest and deed texts in the release archive are game content and are not covered
by either licence.

## Icons

The small control icons come from [Lucide](https://lucide.dev) (ISC licence, see
`icon-sources/NOTICE`); the plugin manager and start icons carry the project's
own mark, the open journal and quill of the website's wordmark, and the map's
entrance arch is drawn for this plugin. The client paints no SVG, so they ship as
32-bit Targa textures in `Resources/`. The Lucide SVGs sit unchanged in
`icon-sources/`; `tools/build_icons.py` only recolours and sizes them, and paints
the entrance arch from its three masks (outline, face, gold line).

| Icon | Used for |
|---|---|
| `pluginicon.tga` (`llb-mark`, 64 px, gold #d6b35a) | icon in the client's plugin manager |
| `start.tga` (`llb-mark`, 24 px, gold #d6b35a) | start icon at the screen edge |
| `quests.tga` (`scroll-text`), `deeds.tga` (`trophy`) | quests / deeds tab |
| `search.tga`, `clear.tga` (`x`) | search field and clearing it |
| `closed.tga`, `open.tga` (`chevron-*`) | collapsed / expanded nodes |
| `todo.tga` (`circle`), `done.tga` (`circle-check`) | open / finished in the list |
| `todobig.tga`, `donebig.tga` | the same marks in the detail pane |
| `giver_<state>.tga` (24 px) | quest giver: a ring with a dot, one texture per record state |
| `marker_<state>.tga` (26 px) | target: a ring whose dark core carries the step number |
| `stack_<state>.tga` (26 px) | stack: the same ring doubled, the count in its dark core |
| `entrance.tga`, `entrance_gray.tga` (own arch, 24 px) | a room's point: an arch with a dark outline, a light face and a gold or grey line, so it holds on a light and on a dark map |

The `<state>` part is the companion site's palette: `open` #f0a63c, `running`
#7fa6c9, `done` #7fbb72, `gray` #b3b6b9 (`web/gemeinsam.css`). The markers are
drawn by `tools/build_markers.py`, the arch by `tools/build_icons.py`; every
texture is painted with `BlendMode.AlphaBlend` (see `Texture.lua`), because the
client's default blend mode ignores the alpha channel and would paint the
transparent corners black.

**Every icon is rendered at exactly the pixel size it is drawn at.** The client
samples plugin textures poorly, so a downscaled 32 px icon looks jagged. The size
is therefore stated twice: in `build_icons.py` and in `ICON_SIZE` in
`Window.lua`. Change a size in both.

## Installing

The catalog ships as a release archive because it is about 113 MB unpacked and
thus not in the repository. The archive is ready to install:

```sh
# unpack into the game's Plugins folder, then /mql in game
unzip MagicQuestLog-<version>.zip -d '<Plugins folder>'
```

In game: `/plugins load MagicQuestLog`, then `/mql` — or simply start the game,
which loads it by itself. To fetch a **new** catalog later, restart the game; a
reload in the same session can fail because of the catalog size.

## Building and checking

### Performance and the split catalog (04 November 2026)

`/mql zeit` toggles timing output in the game chat; startup samples are kept even
before the command is enabled (at most 200). The clock is `os.clock` when the
client offers it, else `Turbine.Engine.GetLocalTime`, else `GetGameTime` — the
game clock stands still within a frame and during the whole login, so it cannot
measure the start. Each rebuild also reports the time until the next frame, which
is the stall a player feels.

**The catalog is split.** `Quests_<lang>.lua` holds only what the tree, search,
filters and counters need (id, name, path, level, flags, requirements, quest
giver, giver position, step count, detail block number): **5.1 MB instead of
30.8 MB**. Description, steps and every objective live in
`QuestDetails_<lang>_<n>.lua`, 16 blocks of 1,000 entries by id range, imported
the first time an entry is opened and then kept for the session. A missing block
is reported in the detail pane, never shown as empty content. Deeds stay whole in
their own file (3.7 MB): they are small and have no quest giver.

Measured in the game (64-bit client):

| | before (0.4.0) | after (0.5.0) |
|---|---|---|
| `Quests_de.lua` | 30.8 MB | 5.1 MB |
| plugin load, whole (`Plugin geladen`) | 7,082 ms (first frame) | **2,000 ms** |
| `Model.Build` | — | 2,000 ms (the larger part of it) |
| opening an entry (detail block) | — | under 1 s, then cached |

The clock the client offers is `GetLocalTime`, which counts whole seconds, so the
load figures are coarse; the frame time after a rebuild is exact and reads 0.0 ms
for every rebuild. The login itself (world load) takes far longer than the plugin
and is not affected by it.

### The tree

The geography comes from the catalogue's explicit `regions`/`zones`/`areas`:

```
Eriador · Rhovanion · Rohan · Gondor · Mordor · Haradwaith · Rhûn
  (then regions the game does not name, alphabetically)
Epische Geschichte
Weitere Aufgaben · Weitere Taten
  (flat entries without a zone)
```

Inside a region the zones are alphabetical and an optional area forms the third
level; every entry of a place is listed flat below its node. A multi-zone entry
appears in each affected zone and counts once per id. Category nodes such as
Task, Introduction or Festival are not tree levels; quest `topic` and deed
`type`/`class` are filters instead. Inside the epic story the volumes, the separate starting epic "Vor dem Schatten"
and the flat story arcs form the second level, the book the third. The order is
the one LOTRO Log Book lists (`tools/build_epik.py`, `web/epik-kapitel.js`):
Prolog before chapter 1, books and chapters numerically ("Kapitel 2.2" before
"Kapitel 10"), Zwischenspiel after the books, Epilog last. Inside a book the
chapters come first; chronicle, expedition and instance rows stay behind them,
never between the chapters, as on the website. A prologue stays with its band or
book and reads in the order of the client's own prerequisite chain (never the
alphabet): the foreword that opens a chain stands before the one that needs it,
and an instance row that carries a foreword's title follows that foreword instead
of repeating its name somewhere else in the block.

The examples assume `PLUGIN_DIR` is the game's `Plugins` folder.

```sh
# the shipped path: take the published catalogue, check it, install it
MagicQuestLog/tools/rebuild-from-catalogue.command "<BUILD>" "<PLUGIN_DIR>"

# reward icons, item levels and landmarks for the detail pane (writes Data/)
.venv/bin/python MagicQuestLog/tools/build_plugin_extras.py

# map textures and frames for the map window (writes Data/MapIndex.lua)
.venv/bin/python MagicQuestLog/tools/build_map_index.py

# re-render the icons from the SVGs in icon-sources (read-only)
python3 MagicQuestLog/tools/build_icons.py

# check the shipped textures: 32-bit Targa, alpha corners, mark size and colour
.venv/bin/python MagicQuestLog/tools/test_icons.py

# build the release archive with the catalog (writes only to dist/)
python3 MagicQuestLog/tools/make_release.py
```

Without a build name the newest published build is taken; a build directory
path is accepted as well. `verify_catalog.py` and `test_plugin.py` need a Python
environment with `lupa` (Lua 5.1); the rebuild script creates it under `.venv/`
on first use:

```sh
.venv/bin/python MagicQuestLog/tools/verify_catalog.py   # data: ids, structure, counts
.venv/bin/python MagicQuestLog/tools/test_plugin.py      # plugin logic on real data
```

Developer placeholders (a title with "DNT" or "HIDING CONTENT") are hidden
like test content; the list is in `docs/hidden-placeholders.md`.

`tools/overrides.json` holds manual corrections: `hidden_ids` and different
paths. They are applied on every rebuild and never overwritten. Files carrying
the generator header `-- Generated by Magic Quest Log; do not edit.` are
replaced; anything else is refused.

### Where the catalog comes from

The shipped catalog is the **published neutral catalogue** the website uses, from
[Sirhexalot/lotro-data-catalogue](https://github.com/Sirhexalot/lotro-data-catalogue).
`lotro-dat-exporter` builds it from the client's own DAT files: quests, deeds,
areas, positions, givers, rewards and the map each position lies on are already
resolved there. Nothing reads a raw DAT export, a LOTRO Companion application or
its lore folder to make a release.

A build is pinned by its name and by the size and SHA-256 of every file, so a
changed download is refused instead of shipped. `tools/rebuild-from-catalogue.command`
takes the `quests` group (`catalogue.json` plus the detail file per language),
checks it against the build manifest, unpacks it into `~/.cache/llb-plugin/`
and writes the Lua files with `llb/writers/lua_writer.py` from
`lotro-dat-exporter`. The Lua is only the client's file format: the neutral
catalogue stays the one source for plugin and website. Format, hidden-entry
reasons and acceptance checks are in
[`docs/catalogue-format.md`](docs/catalogue-format.md).

The catalogue carries what the window needs from the map data: each entry's game
map id and its coordinates. The map window turns a position into a pixel through
the frame of that game map, which `tools/build_map_index.py` derives from the
client's own map definitions (`lotro-data/map-definitions.json`). The same file
names the 1324 rooms, caves and instances with their frames, so a point on one
of them is known to be an entrance rather than a landscape place. The plugin
draws the map texture the client already ships, so no second plugin is needed.

```sh
MagicQuestLog/tools/rebuild-from-catalogue.command [BUILD] [PLUGINS_DIR]
```

Further environment variables: `MQL_DATASET` (local checkout of the data
repository, default `~/Developer/Lotro/lotro-data-catalogue`), `MQL_CATALOGUE_URL`
(base URL used when the checkout lacks the build), `MQL_CACHE` (default
`~/.cache/llb-plugin`) and `MQL_EXPORTER` (default
`~/Developer/Lotro/lotro-dat-exporter`). Without a build name the newest one named
by the dataset manifest is used. The script verifies, writes, runs
`verify_catalog.py` and `test_plugin.py`, prints the counts from `manifest.json`
and installs into `PLUGINS_DIR`. A character's own `Data/Progress.lua` is kept;
only files with the generator header are replaced.

Result: 15,128 quests and 5,530 deeds per language, identical ids and identical
tree structure in all three languages (verified). 574 test/developer quests are
hidden (91 of them placeholders) and 6 deeds. The schema-3 build 2026-12-15 also
carries the epic story model: 10 chains, 61 book sections, 908 stations and
1,554 epic quests (1,551 visible plus 3 hidden placeholders), stored as `ep` on
each visible epic Lua quest and checked against the JSON by `verify_catalog.py`.

Some territories used to stand twice in the tree, once as a zone and once as an
area inside a neighbouring zone: `zone:Agarnaith` next to
`area:Mordor:Agarnaith` and the same for Lhingris, Ambarûl, Khûd Zagin, Imhûlar,
Urash Dâr, Lossarnach, Osgiliath, Pinnath Gelin, Anfalas and Ringló Vale. An area
that carries the name of a known zone of the same region is now that zone
(530 quests on 13 category paths). The decision is made on the English keys, so
the tree stays identical in every language, and `verify_catalog.py` refuses a name
that appears both as zone and as area.

Two facts from the game data decide what is still possible. Both are worked out
in the catalogue, so all three languages and every view agree:

- 78 quests are **session plays** (`Quest_IsSessionQuest`): the game plays someone
  else for a while and never records them. None of the 87 session plays in the
  export appears in a played character's journal.
- 521 quests rule out another quest and are ruled out by it: each demands the
  other one "not started and not finished", so whoever took one cannot take the
  other. Which pairs those are is derived from the requirement blobs; the operator
  mapping (2 = not equal, 3 = equal, 0x30000000 = completed) was checked against
  1,886 prerequisites of finished quests, 96 % of whose targets are finished too.
  Missing prerequisite names, class or trait gates are *not* evaluated: the plugin
  cannot know what a character has.

**Known limits, accepted on purpose:**

- The DAT export carries no per-quest map reference. Companion XML has
  `<map mapId=… region=…>`; the DAT has only the category and the target
  coordinates. Where the category is not a zone (e.g. "Introduction" in The
  Shire), the territory is derived from the landblocks of all target positions —
  and only when they all agree. That fallback gives 4,804 quests and 680 deeds a
  zone. A majority decision was considered and rejected as a guess.
- Net effect against the XML: 1,620 quests gain a zone, 556 lose one, 5 switch.
  Two of the switches are Osgiliath → Eastern Gondor, one Ithilien → Anórien, one
  The Shire → Festival Grounds, one Moria → Eregion. These are documented, not
  repaired.
- The upper area comes from an explicit `REGIONS` list in the script, not from
  `geoAreas.parentId` or `Area_Region`: that tree is wrong for the world maps
  (Western Gondor, Mordor and King's Gondor hang under Rhovanion, Osgiliath under
  Eriador). Zones must keep their real accents (`Lothlórien`, `Old Anórien`,
  `Ringló Vale`, `Umbar Baharbêl`, `Haradwaith`, `Rhûn`); ASCII spellings make
  whole zones disappear silently.
- The export writes text markers bare (`PLAYER`, `CLASS`, without the `${…}`
  wrapper) in 14 and 2–18 places per language. The plugin fills them, and
  `test_plugin.py` checks that with a fixture built in the test itself.
- 1,454 quests still sit in the collection node "Ohne Gebiet" (9.6 %).
- Eleven exclusion pairs have both sides finished in the export although the data
  calls them exclusive. A finished entry always counts, so the rule never hides
  something that was done - but it is a reminder that the requirement blobs also
  describe entry points, not only either/or choices.

## Getting your older progress in

The plugin counts what you finish from the moment it is installed. Quests and
deeds from before that are not in the game's chat, so the plugin cannot know them
by itself. **LOTRO Companion** knows them, and the map site hands them over:

1. In **LOTRO Companion** (free, <https://sourceforge.net/projects/lotrocompanion/>)
   import your character: enter the world, then *Misc* → **Import from LOTRO…** →
   *Refresh* → *Start*. On a Mac, Companion runs in the same Wine environment as
   the game; the site has a ready command for that.
2. Open <https://llb.sirhexalot.de/spielstand.html>, choose Companion's
   `characters` folder. It is read **in your browser only** — nothing is uploaded.
3. **Write into the LOTRO folder** (Chrome, Edge) or **download as zip** and unpack
   it into the game's `PluginData` folder.
4. Open the Magic Quest Log window. A new import is read every time the window
   opens; no restart needed.

What gets written, per account and server, below `PluginData/<account>/<server>/AllCharacters/`:

| File | Written by | Holds |
|---|---|---|
| `MagicQuestLog_Import_<name>.plugindata` | the map site | character, server, date, finished ids |
| `MagicQuestLog_Characters.plugindata` | site and plugin | names of the characters with progress |
| `MagicQuestLog_Live_<name>.plugindata` | the plugin | ids seen in the quest and advancement channels |

The plugin never writes an import file, and an import naming another character is
ignored. That the client reads a plugin data file from disk on every `Load` — so a
new import appears without a restart — was checked in the game.

Companion's own format, as the converter reads it: `characters/toon-NNNNN/`
holds `summary.xml` (name, server, account), `questsStatus.xml` and
`deedsStatus.xml`. Keys are **decimal** (`1879048198` = `70000006`); an entry is
finished when `state="COMPLETED"` or `completionCount ≥ 1` (repeatables); only the
top-level entries count, not their nested objective states. The subscription id
and everything else in those files is never read.

**Before 0.2.0** progress came from a separate memory reader that wrote
`Data/Progress.lua`. That reader is gone: it depended on Companion's libraries
and needed an update after every client update. An existing `Data/Progress.lua` is
still honoured for its own character, and live progress stored by older versions
is taken over once.

## Rights, kept apart on purpose

- **The plugin and its tools** are this repository's own work, MIT licensed (see
  `LICENSE`). No third-party code is bundled or linked: reading the game's
  database and reading Companion's status files are both done without foreign
  libraries. An earlier experiment that read the client's memory was dropped for
  this reason — it needed a third-party memory library whose licence is not
  settled.
- **The neutral catalogue** is our own extraction from the client's data files,
  published by `lotro-dat-exporter`. Where that project uses tables and lore
  data prepared by LOTRO Companion (Apache-2.0), no Companion code is copied or
  linked and the extraction work is credited to that project.
- **The quest and deed texts** are game content. They belong to their rights
  holders (Standing Stone Games and the Tolkien rights holders), not to LOTRO
  Companion and not to this project. No licence here covers them.

The generated catalog is therefore *data about the game*, not licensed source
code. It never leaves a machine on its own: it is written into `plugin/…/Data/`
locally, and it is the release archive at the top of this page that hands it to
somebody else. Publishing plugins that carry game text is long-standing practice
in this community, but tolerance is not permission — the only body that can grant
that is the rights holder. `rebuild-from-catalogue.command` exists precisely so
the shipped Lua is written from the public neutral catalogue here, not handed
over as an opaque blob.

## Limitations

- The catalog build needs **a published catalogue build**. It is part of another
  repository, not of this one; without a build the plugin cannot be rebuilt after
  a client update. Producing one needs `lotro-dat-exporter` and the client's own
  data files.
- The catalog is still **one large file per kind**: quests are one file per
  language (~4.8 MB) beside the lazily loaded detail blocks, deeds one file per
  language (~6.5 MB). That costs time when loading. Splitting quests further is
  not planned.
- **The map knows no zoom or pan.** It shows the whole map texture at the one
  size that fits the screen, so a very large map is drawn small. Markers use the
  same scale, so none drifts from its map.
- **Progress** is only as complete as its sources. A Companion import is a
  snapshot from one point in time; live tracking only knows what happened since
  the plugin was loaded with that character. Neither replaces the other.
- **Progress is read per character** of the account and server you are playing
  on — the client gives a plugin no other folders — and the window shows the
  logged-in character.
- **The same name can appear more than once** — hundreds of quests sit twice in
  the same group (for example "Das letzte Wort" or "Einleitung überspringen").
  These are not duplicates from our build: every entry has its own id. They are
  separate quests that share a name, for instance with a different bestower (`7003783D` → Arcil,
  `7003A67E` → Éothain), or one version per race and class. The game only shows
  the applicable one; without prerequisite data the catalog cannot tell them
  apart and therefore keeps both visible. A bestower field in the catalog would
  be the clean distinction and is not implemented yet.
- **Texts and group names are resolved.** Placeholders such as `${PLAYER}`,
  `${CLASS}` or `${PLAYERNAME:A[m]|B[f]}` are replaced; the first with the
  character, the `A / B` form with both alternatives. Counters (`${CURRENT}`)
  stay as "counter in game" because the plugin does not know them. 16 group names
  in the German catalog carry such placeholders and would otherwise show raw.
- **Zone names are translated** as far as the language files provide them
  ("Bree-land" → "Breeland", "The Shire" → "Das Auenland"). The keys
  (`zone:Bree-land`) stay English on purpose, because the tree structure has to
  be identical in every language. Where a translation is missing, the English
  name is shown — never a guess.
- **Stored window positions are text**, not numbers. The client writes numbers
  with the decimal comma of the client language (`239,000000`), which is not
  valid Lua: it made the whole settings file unreadable.
- World regions follow an explicit comparison with the original maps.
  `geoAreas.parentId` is unusable for that: it hangs Gondor and Mordor off
  Rhovanion.
- A position is placed on a game map only when the map's region matches and its
  bounds hold the position (see "Where the catalog comes from"); 12,842 of the
  15,128 quests have at least one evidenced position. The map button appears
  only where the generated map index carries a frame for that map.
- Positions come from the original coordinates of objectives and bestowers.
  They are not always the start of the quest.
- The catalog totals are entries, not "reachable" quests. Class, race,
  alternatives and repeatability are part of them.
- Gender-dependent wording is shown as "mein Freund / meine Freundin"; the public
  player interface exposes no gender.

## Publishing

Ready-to-paste values for a LOTROInterface download — category, description,
changelog and the `.plugincompendium` file for the LOTRO Plugin Compendium — are
in [`packaging/lotrointerface.md`](packaging/lotrointerface.md).

## Checks

The plugin's files and what each one does are listed in
[`docs/struktur.md`](docs/struktur.md) (German).

```sh
.venv/bin/python tools/verify_catalog.py          # ids, tree and flags identical in en/de/fr
.venv/bin/python tools/test_plugin.py             # plugin logic in Lua 5.1 on the real catalog
.venv/bin/python tools/test_map.py                # map window, frames, markers, entrance
.venv/bin/python tools/test_features.py           # search, filters, detail blocks, counters
.venv/bin/python tools/test_struktur.py           # tree and epic order
.venv/bin/python tools/test_character_import.py   # Companion import per character
.venv/bin/python tools/test_icons.py              # shipped textures: 32-bit Targa, alpha, mark
```

The plugin test drives the real window code against stubbed client classes:
collapsed start, accent-insensitive search, the Model.Build call budget for
filter dialog actions, hidden empty branches under narrowing, details without raw placeholders,
wrapped rows, the map button and its one objectives switch, the tree counters and
their hit numbers, settings stored as text, live completion from the quest and
advancement channels, session plays and ruled-out alternatives kept out of the
counters, and several characters (import per character, switch, old live data
taken over, a new import read when the window opens). `tools/test_map.py` checks
the map window itself against the generated index. The browser
converter is tested in the map repository against a real LOTRO Companion folder,
down to the plugin's own loader. What a headless test cannot judge — row heights,
how the list stacks rows — is checked in the game.

## Changes

**0.9.0** — the Epic Story now uses the catalogue's own schema-3 station model.
The plugin reads `ep` from `Quests_*.lua` and evaluates progress once for the
tree, list, filters, details and counters: a raw completed quest fulfils its
station, one fulfilled variant fulfils the same station (variants never become
their own chapters or rows), and a fulfilled station transitively fulfils the
`implies` stations of its chain as *completed by chain* (`aus Kette erledigt`),
never as raw completions. Side content is shown separately and never counted or
fulfilled by a chain; prologue stations stay visible but do not count progress;
`start` marks Before the Shadow as the starting epic; order follows
`chain_order`, `book_order` and station `order`. A station appears once as a
group with its chapters, instances and variants in the details. Countable tree
and epic counters count fulfilled stations; the general quest/deed catalogue
counters stay raw and unchanged. Raw progress, imports and `Data/Progress.lua`
are untouched, and `ep` is preserved on every path. Catalogue schema 3 is
accepted alongside schema 2 by the rebuild tools; `verify_catalog.py` checks the
complete epic model (10 chains, 61 books, 908 stations, 1,554 epic quests
including 3 hidden placeholders, variants, transitive earlier implies, side
rules and exact Lua/JSON equality). Catalogue rebuilt from the published
schema-3 build 2026-12-15. The old name/category/precondition epic heuristic
remains only as a fallback for synthetic data without `ep`. Tests cover the
neutral catalogue-derived regression fixture (762 raw epic quests, 507 direct
stations, 512 fulfilled, the 5 implied stations, 60 station-fulfilled variants),
parallel branches, off-spine chapters, side and prologue handling, sorting,
station details and tree/list/filter/counter consistency.

**0.8.3** — fixed stale filter dialog counts when an outer filter changed while
the dialog was open (for example removing the Not started / × Nicht begonnen
chip with a chosen area). Every outer path now refreshes the open dialog's
counts: status quick switches and status chips, level fields/Apply and the
level chip, search changes/clear, area selection in the tree and All areas,
facet chips and outer Clear filters. Pending dialog selections (topics, deed
types/classes, groups and rewards) survive those outer changes; closing without
Apply still discards the draft, and untouched dialog level fields follow an
outer level change. Geographic facet scopes (region/zone/area) no longer count
epic-story rows that the tree and list place in the epic branch, so dialog
counts equal the list built by Apply. Outer refreshes use one lightweight facet
pass (deed types and classes together), with the 0.8.2 Model.Build budget
unchanged; regression tests cover the reported quest flow, the deeds analogue,
English strings, pending groups/rewards, close/reopen and the outer-change
call budget.

**0.8.2** — filter interactions are fast again and empty branches disappear.
The 0.8.1 dialog recomputed full catalogue passes on every option click (two
per deed update, one for every quest topic toggle) and every `Model.Build`
re-ran area alias/canonicalization and the task-board, chronicle and path
classification over all 15,128 quests and 5,530 deeds. 0.8.2 normalizes area
keys and derives record flags once per dataset, folds accents in one UTF-8
pass, matches filters through one shared routine and counts deed types and
classes together in one lightweight pass (each skipping its own group);
toggling a quest topic now needs no count pass at all. Live counts stay exact
to `FacetCounts`. Under an active narrowing (search, level band, dialog filter
or status other than *all*) branches with 0 hits are hidden automatically; the
chosen area and its ancestor path stay visible (dimmed when empty), and an
empty tree invents no rows. No new toggle or "Hits only" string is added.
Tests cover the hard Model.Build call budget, exact combined facet counts and
the pruned tree.

**0.8.1** — one filter opener and one dialog for quests and deeds. The separate
Topic / Deed type header button and its popup are gone; the **Filter …** button
now names how many dialog filters are active, and the dialog holds the quest
topic list or the deed type and class lists with live hit counts, Clear all,
Apply and Reset. The header stays one row at 1080 and in compact mode (segmented
status group, short status words on narrow windows, `Level [ ]–[ ]`); the
separate **Hits only** control is removed.
Catalogue data rebuilt from the published 2026-12-15 schema-2 build with the
real area tree (638 area nodes, hidden test/placeholder nodes excluded, 21 old
area keys resolved through `area_aliases` for saved state; 527 quests and 12
deeds moved to their canonical places). Catalogue schema 2 is accepted by the
rebuild tools and `verify_catalog.py`; area names repeated across zones are
compared by key and parent, never split at a colon.

**0.8.0** — the Deeds tab is visible again. Tree, filters and detail blocks use
the catalogue's explicit structure fields (`regions`/`zones`/`areas`, deed
`type`/`min_level`, quest `topic`/`event`): region → zone → optional area, with
epic story in its own branch and flat "Other quests"/"Other deeds" branches;
category nodes such as Task, Introduction or Festival are no longer tree
levels. A compact Topic / Deed type button opens a multi-select popup with
current counts; active choices appear as removable chips. Catalogue rebuilt from
the published 2026-12-15 build (15,128 quests, 5,530 deeds per language). The
character switch in the 26 px header row stays.

**0.7.1** — the Deeds view is temporarily hidden so the quest tree stays clear
(deed code, filters and catalogue remain; the view returns once deed areas are
assigned properly). A compact character switch in the header row appears when
more than one character has been imported and switches the shown progress. The
window has one docked tab while deeds are hidden. Only the quests catalogue is
counted in the quests view.

**0.7.0** — docked Quests and Deeds tabs, separate panes for areas, results and
details, status counts and level bounds in the quick-filter bar, and the game's
item icons next to reward names. Area progress stays independent of filters.
The **Show on map** button now opens the plugin's own map window on the client's
map texture, with a giver pin, numbered objective rings and one objectives
switch; a clicked ring marks its step in the detail blocks. The map needs no
second plugin and no quickslot. Tree counters stay on one line, a status without
a selected area lists its entries across all areas, and narrowing the list also
shows each branch's hit count and dims branches without hits. The detail pane
keeps every block in one list — description, who and where, objectives, rewards,
requirements, chain — with Verdana14 section titles and body, a short status word
(Open/Started/Done) on the right and a cut, never wrapped, meta line. Result rows
tell three states with the ring alone: empty, ring plus a Running dot for
"started", green tick for done. Tabs and the plate carry only near-black seams;
the header is one row of 26 px controls; map markers are drawn with the texture's
real alpha (a giver ring with a dot, numbered target rings, a doubled ring for a
stack, the entrance arch), each in the site's state colour and only once its
texture has loaded.

**0.6.0** — deeds come in live, and the catalog has one source.
- A finished deed is recognised from the client's own line (`You have completed
  the deed …`, `Ihr habt die Tat … vollbracht.`, `Vous avez accompli la
  prouesse …`) in the advancement channel and, when the client sends it there,
  the standard channel; the quest channel's plain completed header keeps marking
  names from both catalogs. A new deed is marked immediately, kept per character
  and needs neither a Companion export nor a restart. A line that only reports
  progress marks nothing, and only the deed catalog is searched for a deed line,
  so a quest of the same name is never touched.
- The catalog is now taken from the published neutral catalogue that the website
  reads, pinned by build and SHA-256. `tools/rebuild-from-catalogue.command`
  replaces the old DAT-export build; the counts and positions are the current
  build's, not a separate plugin state.
- `verify_catalog.py` accepts the client's own `${CLASS}`/`${PLAYER}` markers in
  reward names, like the quest names already did.

**0.5.4** — landscapes and thematic quest groups share one task tree.
- The task list now shows landscape groups and thematic groups as equal
  top-level nodes. There is no separate "by landscape/by topic" mode.
- Epic Story, Class Quests, Origin Quests, Festivals and Events, Missions,
  Instances and Battles, Crafting and Other Quests are directly reachable
  beside the landscapes.
- Quest ids, deed ids, imported progress and live completion tracking are
  unchanged.

**0.5.3** — duplicate class deeds are shown once.
- Exact duplicates of class deeds (65 groups, 67 older entries) no longer appear
  twice in the tree or in the counters. The older entry stays in the catalog;
  progress recorded under its old id counts for the current deed. Reported by
  Evereus on LOTROInterface.
- The two unconfirmed duplicates ("Tracking an Old Goat", "Enmity of the Orcs")
  are unchanged; they need an in-game check.
- No other features changed.

**0.5.2** — monster play deeds no longer count.
- Deeds from the old monster-play areas (Angmar, Eregion, Forochel) and every deed
  the game marks as monster play are flagged and kept out of the counters: a normal
  character's journal never contains one. Reported by Evereus on LOTROInterface.
  The tree and the details still show them, with the reason.
- The plugin still carries quests and deeds only.

**0.5.1** — the import keeps its data.
- The client's `PluginData.Load` returns nil at runtime and calls back later; the
  plugin now keeps the old state until the callback arrives. Fixes a vanishing
  character button and a wrongly empty progress display.

**0.5.0** — the tree like the game, and a short login.
- The tree follows the game: landscapes first (Eriador, Rhovanion, Rohan, Gondor,
  Mordor, Haradwaith, Rhûn), then "Weitere Inhalte" with the epic story by volume
  and book, festivals, crafting, instances, missions and "Weitere Aufgaben".
  Books and chapters sort numerically, Prolog first, Epilog last.
- The catalog is split: the core is 5.1 MB instead of 30.8 MB, description, steps
  and objectives are imported when an entry is opened. The plugin's own load went
  from 7.1 s to 2.0 s.
- "Show objectives" sits right under the description, for quests and deeds.
- The MoorMap button works again: the client ignored a reused shortcut object, so
  the slot kept an empty alias.

**0.4.0** — the game's own maps.
- Which map a quest, objective or quest giver is on now comes from the game's map
  data (parchment maps, bounds, links). More of them have a map: 12,519 quests
  with a placed objective (before 12,010), 6,884 quest givers (6,621), 638 deeds
  (561). From MoorMap only its map numbers are used, for the button.
- Developer placeholders ("HIDING CONTENT - DNT …", 91 quests and 6 deeds) are
  hidden, like test content.
- Includes 0.3.1 below, which was not released on its own.

**0.3.1** — faster window, working chat command.
- `/mql` works for the whole session again: the command was only held by a local
  variable and could be collected, after which the client answered "unknown command".
- Opening the window keeps measured row heights and reads the import at most every
  30 seconds; expanding and folding reuse the existing rows; the search waits for a
  pause in typing and ignores a single character; a live completion is added
  directly instead of rereading the import; short names need no row measurement.
- `/mql zeit` shows timing in the chat.

**0.3.0** — what the LOTRO Log Book shows, now in the plugin.
- No spoilers by default: objectives and steps only for the entry on show, after
  "Show objectives"; the next entry starts hidden again. MoorMap points at the
  quest giver, or at the first objective while they are shown.
- The list filter is four buttons: All, Open, Done, Available.
- The character switch appears only with more than one character; a name is shown
  only when it is not the one logged in.
- List sections start folded. Requirements outside the catalogue are left out.
  Small slips in the game text ("Morgul.Ihr", ":-") are fixed for reading.
- Quest giver, requirements with their state, "available" filter with the live
  character level, level ranges per area, "~" for scaling quests.
- Running counters ("44/75") and the character level from the Companion import.
- Search also finds areas; clicking an area shows a summary.
- A tree of three levels: region (or section), area, then group or sub-area.
  Clicking a branch opens it and shows its children; the entries below a group
  are listed under the remaining section headers. Grammar marks such as "[m]" no
  longer show in names.
- Quests whose category has no place are placed by where their giver stands
  (catch-all "No geographic assignment" 1,402 -> 913).
- Facts from the game data: LOTRO points (deeds, mapped from the game's tier and
  checked against 2,606 deeds), daily, repeatable or up to n times, fellowship or
  small fellowship recommended, instance, time limit; the quest chain (what leads
  here, what comes next).
- More places from the client's own geo data: quests with an objective position
  8,403 -> 12,010, quest-giver positions for 6,621 quests.
- Catalogue rebuilt from the 3 November export: German and French names that
  depend on gender ("Bezwinger / Bezwingerin") are whole again.

**0.2.0** — progress from LOTRO Companion, several characters.
- Older progress comes from LOTRO Companion through the map site's Progress page,
  converted in the browser and written to `PluginData`. The separate memory
  reader is gone.
- A character switch in the window; every character of the server with progress.
- A new import is read whenever the window opens.
- Live progress is kept per character in the server scope; older live data and an
  old `Data/Progress.lua` are taken over.

**0.1.2** — counters show only what is still possible (session plays and ruled-out
alternatives are marked and not counted).

**0.1.1** — long names wrap and the row grows; territories no longer appear twice.

**0.1.0** — first release.
