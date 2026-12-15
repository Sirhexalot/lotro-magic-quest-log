# Publishing notes (author only)

Not for the download page. The text that goes there is in
[lotrointerface.md](lotrointerface.md).

Current prepared upload description (0.8.3): [lotrointerface-0.8.3.bbcode](lotrointerface-0.8.3.bbcode),
identical to [lotrointerface.bbcode](lotrointerface.bbcode). The 0.6.0 and 0.5.5
files are historical. The 0.8.3 description is ready for the form, but nothing
has been uploaded or published yet. The 0.9.0 archive is built below; no new
LOTROInterface BBCode was created for it, the 0.8.3 description/BBCode stays the
prepared historical version.

The 0.6.0 archive is built, not yet uploaded:
`dist/MagicQuestLog-0.6.0.zip`, 87 files, 16.4 MiB, SHA-256
`ec9494361fe18b6fe528abd41df68e250271f595ced8e3ae839ad0d2124b4722`.
Its catalog comes from the published build 2026-12-07 (15,118 quests,
5,528 deeds, 7,810 quest givers with a position). `Data/Progress.lua` is left
out.

The 0.8.0 archive is built, not uploaded (15 December 2026):
`dist/MagicQuestLog-0.8.0.zip`, 113 files, 17.0 MiB (17,789,830 bytes), SHA-256
`6b4a6c03815e3ab6fd646132dca2308b37d5aa8553d3b1b0fb1fbb174d28a5f0`.
Its catalog comes from the published build 2026-12-15 (15,128 quests and 5,530
deeds per language, `Structure.lua` included). `Data/Progress.lua` is left out.
The Deeds tab is visible again. The public description was still 0.6.0 at that
time; nothing has been uploaded or published.

The 0.8.1 archive is built, not uploaded (15 December 2026):
`dist/MagicQuestLog-0.8.1.zip`, 113 files, 17.0 MiB (17,800,510 bytes), SHA-256
`2c941981738b84f527d11684e3598f838d21fdf1f5a51f0e9eb30cd81524471c`.
Its catalog comes from the published schema-2 build 2026-12-15 (15,128 quests
and 5,530 deeds per language, 724 area-tree keys with 8 hidden client nodes
filtered, 21 `area_aliases`; `Structure.lua` included). The filter redesign has
one Filter button and one dialog with live topic/deed-type/class counts.
`Data/Progress.lua` is left out. Nothing has been uploaded or published; the
public description was still 0.6.0 at that time.

The 0.8.2 archive is built, not uploaded (15 December 2026):
`dist/MagicQuestLog-0.8.2.zip`, 113 files, 17.0 MiB (17,802,668 bytes), SHA-256
`1e329871a7b2663d54a33cd4fb914d4e54a515a5e0c0a94deb3fd6ee36f0ea30`.
Catalog unchanged from 0.8.1 (schema-2 build 2026-12-15, 15,128 quests and 5,530
deeds per language, `Structure.lua` included, 21 `area_aliases`, 8 hidden client
area keys filtered through the structure index). Filter actions now reuse
dataset-level normalization/flags and one combined facet pass per update;
empty branches with 0 hits are hidden automatically when narrowed, while the
chosen area and its path stay visible. `Data/Progress.lua` is left out; its
installed hash is unchanged (`0fb7f4448964eb715295d258714cdfb0175af4d1c305ab7e61e972d3865b10e2`).
Nothing has been uploaded or published; the public description was still 0.6.0
at that time.

The 0.8.3 archive is built, not uploaded (15 December 2026):
`dist/MagicQuestLog-0.8.3.zip`, 113 files, 17.0 MiB (17,804,261 bytes), SHA-256
`c942a15abf73bd524fe48ea21c38b8c4b839f36f0095c5d3b051de4b9f96a63c`.
Catalog unchanged from 0.8.2 (schema-2 build 2026-12-15, 15,128 quests and 5,530
deeds per language, `Structure.lua` included, 21 `area_aliases`, 8 hidden client
area keys filtered through the structure index). The filter dialog now refreshes
its live counts whenever an outer filter changes while the dialog is open
(status/chips, level, search, area selection/All areas, outer Clear filters);
pending dialog choices survive and match the list built by Apply. Geographic
facet scopes exclude epic-story rows so counts equal the tree/list. `Data/Progress.lua`
is left out; its installed hash is unchanged
(`0fb7f4448964eb715295d258714cdfb0175af4d1c305ab7e61e972d3865b10e2`).
The 0.8.3 LOTROInterface BBCode is prepared at
`packaging/lotrointerface-0.8.3.bbcode` (mirrored as
`packaging/lotrointerface.bbcode`), with `lotrointerface.md` updated to version
0.8.3. The final BBCode is the text supplied by Adrian, saved unchanged ("so
gespeichert"): three blocks English, Deutsch, Français with centered headers,
yellow headings, [list] features, [list=1] installation and changelogs. It is
6,912 characters (UTF-8 file 6,963 bytes, Latin-1 6,912 bytes) / 126 lines.
Fully Latin-1/ISO-8859-1 encodable with normal German umlauts/ß and French
accents (no characters outside Latin-1, no em dashes/typographic quotes). The
archive remains built, not uploaded; nothing has been uploaded or published.
The 0.9.0 archive is built, not uploaded (15 December 2026):
`~/.cache/llb-dist/MagicQuestLog-0.9.0.zip`, 113 files, 17.2 MiB
(18,021,267 bytes), SHA-256
`bb8585abc7cc8672dfc17d08a6ec551d5fb701af4201c97975cc1b0f839aea33`.
Catalog rebuilt from the published schema-3 build 2026-12-15 (15,128 quests and
5,530 deeds per language; 10 epic chains, 61 book sections, 908 stations and
1,554 epic quests including 3 hidden placeholders; `ep` in `Quests_*.lua`
matches the 1,551 visible JSON epic records per language; `Structure.lua` has
8 hidden keys excluded and 21 area aliases). The plugin implements the schema-3
epic station model (variants, transitive implies, side separated and uncounted,
prologues visible but uncounted, Before the Shadow start chain, station groups),
keeps raw progress unchanged, and keeps `ep` on every path. `Data/Progress.lua`
is left out of the archive; the installed/main `Data/Progress.lua` SHA-256 stays
`0fb7f4448964eb715295d258714cdfb0175af4d1c305ab7e61e972d3865b10e2`.
Nothing has been uploaded or published; no 0.9.0 LOTROInterface BBCode was
created and the game playtest remains open.
The 0.6.0 and 0.5.5 BBCode files and the older Markdown below are historical, not the current upload source.
On 7 November 2026 the description alone was updated with `fileaction=keep`:
separate Companion, website and plugin steps, explicit Plugins/PluginData paths,
two ZIP destinations and troubleshooting. The public page was fetched again and
confirmed to contain the revised instructions. Version and archive were unchanged;
0.5.1 still awaited file-admin approval. The description is ASCII-only. Remaining
mojibake observed in the site's cookie dialog belongs to LOTROInterface, not this description.

## Upload mechanics

- The archive must contain **one top-level folder** holding the `.plugin` file.
  It does: `MagicQuestLog/MagicQuestLog.plugin`.
- The archive contains only the plugin. Older progress comes from LOTRO Companion
  through the map site (0.2.0); the journal reader shipped in 0.1.x is gone.
- The name in `.plugin` and in the download title must match character for
  character, otherwise the client and the Plugin Compendium show two entries.
- New uploads are invisible until staff approve them. While waiting, LPC
  downloads a broken zip; that is a known LPC bug, not ours.
- Precedent for shipping game text: LOTRO Compendium (id 526) carries the whole
  quest and deed database. Rights position: “Where the catalog data comes from”
  in the README.

## Submission state

Submitted on 2 November 2026 through `downloads/upload.php?op=fileupload&catid=29`
(LotRO Stand-Alone Plugins → Other), version 0.1.0, with all four screenshots.
The site answered: "Your interface or update has been submitted to our database
and is now awaiting approval from one of our file administrators." Nothing is
public until that approval.

Next once approved: take the numeric id from the download URL and add the
`.plugincompendium` file with the next upload.

## Updating an existing entry

File id **1346**: `downloads/editfile.php?id=1346` (only while logged in). The form
has `ftitle`, `version`, `fileaction` (`keep`/`replace`), `replacementfile`,
the description as `message`, `deletearchives` (left unchecked, as the form had it),
`allowpa`, `securitytoken`, `op=editfile`, `id`, `type`, `sbutton=Update`.
An update keeps the entry and goes back into the approval queue: the version and
the changes are visible at once, the download keeps serving the old archive until
a file admin approves it.

- 2 November 2026, evening: 0.1.2 uploaded (long names wrap, duplicate area gone,
  counters show only what is still possible). Page shows "awaiting approval";
  the download link still serves 0.1.0.
- 3 November 2026: 0.2.0 uploaded (progress from LOTRO Companion through the map
  site, character switch, journal reader removed, Deed Tracker recommended for
  deeds). Description replaced in full. Again "awaiting approval".
- 4 November 2026: 0.5.0 uploaded (tree like the game, split catalog, objectives
  button under the description, MoorMap button fixed). Description replaced in
  full, numbers updated to 15,118 quests / 5,528 deeds. "The file has been
  updated", awaiting approval.
- 13 November 2026: 0.5.3 prepared (exact duplicate class deeds shown once; 65
  groups, 67 older entries). Archive: `dist/MagicQuestLog-0.5.3.zip`. Upload
  pending; no approval claimed.
- 15 November 2026: 0.5.4 prepared. Landscapes and thematic quest groups now
  share one task tree; the old export instructions were removed from the public
  description. Archive: `dist/MagicQuestLog-0.5.4.zip`.

## Uploading without a browser

The form can be posted directly; no browser needed. Login is vBulletin's
`forums/login.php?do=login` with `vb_login_md5password` and
`vb_login_md5password_utf` (md5 of the password, `vb_login_password` empty) plus
the `securitytoken` and `s` from the download page. Then
`downloads/editfile.php?id=1346` gives the form's own token; post it as
multipart with `ftitle`, `version`, `fileaction=replace`, `replacementfile`,
`message` (the bbcode), `allowpa=1`, `op=editfile`, `id=1346`, `type=0`,
`sbutton=Update`. The answer is a redirect page saying "The file has been
updated." The password is never written into the repository.

## After the first upload

1. **`.plugincompendium`** so LPC can install and update. Needs the numeric id
   from the download URL, so it can only be added with the next upload:

   ```xml
   <?xml version="1.0" encoding="utf-8"?>
   <PluginConfig xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
                 xmlns:xsd="http://www.w3.org/2001/XMLSchema">
     <Id>FILL_IN</Id>
     <Name>Magic Quest Log</Name>
     <Version>0.2.0</Version>
     <Author>Adrian</Author>
     <InfoUrl>https://www.lotrointerface.com/downloads/infoFILL_IN</InfoUrl>
     <DownloadUrl>https://www.lotrointerface.com/downloads/downloadFILL_IN</DownloadUrl>
     <Descriptors>
       <descriptor>MagicQuestLog\MagicQuestLog.plugin</descriptor>
     </Descriptors>
     <Dependencies />
   </PluginConfig>
   ```

   Case sensitive, name must match, raise the version with every upload. Ask for
   inclusion in the LPC list in the comments on the LPC download page (id 663).

2. **Screenshots**: two are enough — the tree with the detail pane, and a quest
   whose objectives show counts.

## The old-progress question

The plugin needs nothing but its own files. Older progress can only be read with
software that knows the client's memory, and that is not ours:

| Option | Cost |
|---|---|
| ship the memory library (`delta-lotro-memory`) | needs the author's permission; his `delta-*` repositories carry no licence file |
| require a local LOTRO Companion | works today, but a store page that says so loses most players |
| no import at all | plugin is complete in itself; only quests from install time on are counted |

Decided for 0.2.0 (on advice from Damien, LOTRO Companion's author): the plugin
uses **LOTRO Companion's own character files**, as Deed Tracker does. Companion
keeps its memory access current after every client update; its output format is
stable. The conversion runs in the browser on the map site (no upload), which
writes one plugin data file per character into `PluginData`. The journal reader
from 0.1.x is gone.

Why not rebuild it ourselves: LOTRO's Lua API has no quest access at all — the
only gameplay objects it exposes are `LocalPlayer`, `Class`, `Race` and
`Alignment`, so a plugin cannot see the journal. The past therefore only exists
in the client's memory, and reading it means re-deriving the object model: the
reference table, the class layouts from the database and the internal hash maps.
That is exactly what the third-party library already does, it breaks with game
patches, and asking its author is one email.

## Before uploading

- Play-test the current build: open, search, details, MoorMap.
- Raise the version in `plugin/MagicQuestLog/MagicQuestLog.plugin` **and** here,
  then rebuild the archive so they cannot drift apart.
- LPC currently reports 403 errors for many users because of Cloudflare on
  lotrointerface.com; that is outside this project.
