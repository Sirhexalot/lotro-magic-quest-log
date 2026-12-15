#!/usr/bin/env python3
"""0.5.0 structure and detail loading, against the real catalogue (lupa, Lua 5.1).

Checks what the split catalog and the new tree order must guarantee:
- the core carries no description or steps, every entry names its detail block,
- a detail block is imported exactly once, a missing block is reported,
- the first level is the game's region order with "Weitere Inhalte" last,
- books sort numerically (roman and arabic), Prolog first, Epilog last,
- the epic story is ordered like the website: volumes, the separate starting
  epic, the story arcs; inside a book chapters first, side content behind them.
"""
from pathlib import Path
import sys
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent / 'plugin' / 'MagicQuestLog'
DATA = ROOT / 'Data'

STUBS = r'''
Turbine = {};
Turbine.Engine = { GetGameTime = function() return 0 end };
Turbine.UI = { Orientation = { Vertical = 1 } };
Turbine.UI.Color = function(...) return { ... } end;
Turbine.Shell = { IsCommand = function() return false end, WriteLine = function() end };
Turbine.DataScope = { Character = 2, Server = 3 };
Turbine.PluginData = { Load = function() return nil end, Save = function() return true end };
imports = {};
function import(name) if string.find(name, "MagicQuestLog.Data.", 1, true) then imports[#imports + 1] = name; end end
'''


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STUBS)
    for name in ('Model.lua', 'Strings.lua', 'Data/Structure.lua'):
        lua.execute((ROOT / name).read_text(encoding='utf-8'))
    lua.execute('MagicQuestLog.language = "de"')
    lua.execute(r'''
local S = MagicQuestLog.Strings.de;
-- A small catalog in the shape the generator produces: core plus detail blocks.
local function core(id, name, path, extra)
	local record = { id = id, name = name, p = path, l = "10", sc = 1, blk = 1,
		rg = {}, zn = {}, ar = {}, tp = "regional" };
	for key, value in pairs(extra or {}) do record[key] = value; end
	return record;
end
local function geo(region, zone, area)
	local path = { { k = region, n = region }, { k = zone, n = zone } };
	local areas = {};
	if area ~= nil then
		path[#path + 1] = { k = area, n = area };
		areas[1] = area;
	end
	return path, { rg = { region }, zn = { zone }, ar = areas };
end
local function epic(volume, book, label)
	return { { k = "theme:epic", n = "@themeEpic" }, { k = volume, n = "@volume:" .. string.sub(volume, 8) },
		{ k = book, n = label } };
end
local r1path, r1extra = geo("region:Eriador", "zone:Bree-land");
local r6path, r6extra = geo("region:Haradwaith", "zone:Umbar");
local r7path, r7extra = geo("region:Mordor", "zone:Gorgoroth");
local r9path, r9extra = geo("region:Rhovanion", "zone:Moria");
local records = {
	core("70000001", "Test 1", r1path, r1extra),
	core("70000002", "Buch 10: Ende", epic("volume:II", "category:1", "Buch 10: Ende"), { tp = "epic" }),
	core("70000003", "Buch 9: Zurück", epic("volume:II", "category:2", "Buch 9: Zurück"), { tp = "epic" }),
	core("70000004", "Prolog: Anfang", epic("volume:I", "category:3", "Prolog: Anfang"), { tp = "epic" }),
	core("70000005", "Epilog", epic("volume:II", "category:4", "Epilog"), { tp = "epic" }),
	core("70000006", "Test 6", r6path, r6extra),
	core("70000007", "Test 7", r7path, r7extra),
	core("70000008", "Einleitung", { { k = "theme:other", n = "@themeOther" },
		{ k = "category:35", n = "Einleitung" } }),
	core("70000009", "Test 9", r9path, r9extra),
};
local root = MagicQuestLog.Model.Build(records, "", S, {}, { kind = "quests" });
order = {};
for _, node in ipairs(root.order) do order[#order + 1] = node.name; end
local function children(id)
	for _, node in ipairs(root.order) do
		if node.name == id then
			local names = {};
			for _, child in ipairs(node.order) do names[#names + 1] = child.name; end
			return names;
		end
	end
	return {};
end
insideMore = children(S.otherQuests);
-- The epic story has volumes as a third tree level; their lists order Prolog,
-- Buch 9, Buch 10, Epilog numerically.
local story = root.children["theme:epic"];
volumes = {};
volumeSections = {};
for _, child in ipairs(story.order) do
	volumes[#volumes + 1] = child.name;
	local names = {};
	for _, book in ipairs(child.order) do
		for _, record in ipairs(book.items) do names[#names + 1] = record.displayName; end
	end
	for _, record in ipairs(child.items) do names[#names + 1] = record.displayName; end
	volumeSections[#volumeSections + 1] = table.concat(names, " | ");
end
''')
    order = [str(value) for value in lua.eval('order').values()]
    inside = [str(value) for value in lua.eval('insideMore').values()]
    volumes = [str(value) for value in lua.eval('volumes').values()]
    sections = [str(value) for value in lua.eval('volumeSections').values()]
    print('PASS: first level: ' + ' · '.join(order))
    print('PASS: inside "Weitere Aufgaben": ' + (' · '.join(inside) or '(flach)'))
    print('PASS: epic story volumes: ' + ' · '.join(volumes) + ' / ' + ' · '.join(sections))
    expected = ['Eriador', 'Rhovanion', 'Mordor', 'Haradwaith', 'Epische Geschichte', 'Weitere Aufgaben']
    assert order == expected, order
    assert inside == [], inside
    assert volumes == ['Band I', 'Band II'], volumes
    assert sections[0] == 'Prolog: Anfang', sections
    assert sections[1].startswith('Buch 9') and 'Buch 10' in sections[1], sections
    assert sections[1].rstrip().endswith('Epilog'), sections
    print('PASS: region order follows the game, epic own branch, "Weitere Aufgaben" last and flat; books numeric, Prolog first, Epilog last')

    # A prologue block is one story: the client's prerequisite edges order it, a
    # row without one keeps the catalogue's order (never the alphabet), and an
    # instance row that carries a foreword's title sits directly behind it.
    lua.execute(r'''
local M = MagicQuestLog.Model;
local function block(name)
	return { { k = "theme:epic", n = "@themeEpic" }, { k = "volume:II", n = "@volume:II" },
		{ k = "category:52", n = name } };
end
local rows = {
	{ id = "A0000004", name = "Vorwort: Drei Wege", p = block("Prolog") },
	{ id = "A0000001", name = "Vorwort: Bollwerk", p = block("Prolog") },
	{ id = "A0000002", name = "Vorwort: Die Gefährten brechen auf", p = block("Prolog"),
	  vo = { "A0000001" } },
	{ id = "A0000003", name = "Instanz: Die Gefährten brechen auf", p = block("Prolog"), ix = 1 },
	{ id = "A0000005", name = "Vorwort: Doppelt", p = block("Prolog") },
	{ id = "A0000006", name = "Prolog: Doppelt", p = block("Prolog") },
	{ id = "A0000007", name = "Instanz: Doppelt", p = block("Prolog"), ix = 1 },
};
local root = M.Build(rows, "", MagicQuestLog.Strings.de, nil, {});
local book = root.children["theme:epic"].children["volume:II"].children["category:52"];
chainRows = {};
for _, record in ipairs(book.items) do chainRows[#chainRows + 1] = record.displayName; end
''')
    chain = [str(value) for value in lua.eval('chainRows').values()]
    assert chain == ['Vorwort: Drei Wege', 'Vorwort: Bollwerk', 'Vorwort: Doppelt',
                     'Prolog: Doppelt', 'Vorwort: Die Gefährten brechen auf',
                     'Instanz: Die Gefährten brechen auf', 'Instanz: Doppelt'], chain
    print('PASS: a prologue block reads along its prerequisites (the two free forewords in '
          'catalogue order, then the one that needs them), an instance follows its '
          'foreword, and a title that names two rows stays a row of its own')

    # Detail loading: once per block, honest when the block is missing.
    lua.execute(r'''
MagicQuestLog.Data = MagicQuestLog.Data or {};
local M = MagicQuestLog.Model;
local a = { id = "70000001", name = "A", blk = 1 };
local b = { id = "70000002", name = "B", blk = 1 };
MagicQuestLog.Data.questDetails_de_1 = {
	["70000001"] = { d = "Beschreibung A", s = { { i = "1", n = { "Zeile" }, g = {} } }, t = {} },
	["70000002"] = { d = "Beschreibung B", s = {}, t = {} },
};
MagicQuestLog.language = "de";
imports = {};
M.Details(a); M.Details(b); M.Details(a);
importCount = #imports;
loadedA = a.d;
loadedB = b.d;
local missing = { id = "70999999", name = "C", blk = 42 };
M.Details(missing);
missingFlag = missing.detailMissing == true and missing.d == nil;
noBlock = { id = "70000001", name = "D" };
M.Details(noBlock);
noBlockFlag = noBlock.detailMissing == nil and noBlock.d == nil;
''')
    assert lua.eval('importCount') == 1, 'one import per block, not per entry'
    assert lua.eval('loadedA') == 'Beschreibung A' and lua.eval('loadedB') == 'Beschreibung B'
    assert lua.eval('missingFlag') is True, 'a missing block must be reported, not shown as empty'
    assert lua.eval('noBlockFlag') is True
    print('PASS: details import once per block, are attached to the entry, and a '
          'missing block is reported')

    # The real catalog: core without description/steps, each entry with a block.
    lua.execute((DATA / 'Quests_de.lua').read_text(encoding='utf-8'))
    lua.execute(r'''
local quests = MagicQuestLog.Data.quests_de;
checked, withDetail, withBlock = 0, 0, 0;
for _, record in ipairs(quests) do
	checked = checked + 1;
	assert(record.d == nil, "description must not be in the core: " .. record.id);
	assert(record.s == nil, "steps must not be in the core: " .. record.id);
	assert(type(record.blk) == "number", "every entry needs a detail block: " .. record.id);
	withBlock = withBlock + 1;
	if (record.sc or 0) > 0 then withDetail = withDetail + 1; end
end
local thematic = MagicQuestLog.Model.Build(quests, "", MagicQuestLog.Strings.de, nil, {});
themeOrder = {};
for _, node in ipairs(thematic.order) do themeOrder[#themeOrder + 1] = node.name; end
-- The epic story follows the website (lotro-log-book, tools/build_epik.py and
-- web/epik-kapitel.js): the volumes, then the separate starting epic, then the
-- flat story arcs; inside a volume the prologue, the books numerically, an
-- interlude after them; inside a book the chapters first, side content behind
-- them and a prologue before chapter 1.
local epic = nil;
for _, node in ipairs(thematic.order) do
	if node.key == "theme:epic" then epic = node; end
end
assert(epic ~= nil, "the epic story must be a root node");
epicGroups, epicBooks = {}, {};
for _, group in ipairs(epic.order) do
	epicGroups[#epicGroups + 1] = group.name;
	local names = {};
	for _, book in ipairs(group.order) do names[#names + 1] = book.name; end
	epicBooks[#epicBooks + 1] = table.concat(names, " | ");
end
local function rowNames(node)
	local names = {};
	for _, record in ipairs(node.items) do names[#names + 1] = record.displayName; end
	return table.concat(names, " | ");
end
epicRows = {
	moria = rowNames(epic.children["volume:II"].children["category:72"]),
	vorwort = rowNames(epic.children["volume:II"].children["category:73"]),
	arc = rowNames(epic.children["category:270"]),
	firstBook = rowNames(epic.children["volume:I"].children["category:32"]),
	firstPrologue = rowNames(epic.children["volume:I"].children["category:29"]),
	secondPrologue = rowNames(epic.children["volume:II"].children["category:52"]),
	nazgul = rowNames(epic.children["volume:II"].children["category:104"]),
};
-- No row of a prologue block may name a prerequisite that stands behind it, and a
-- block may not collect rows of another volume. An instance of a foreword has to
-- follow that foreword.
prologueFaults = {};
local function prologueCheck(node, volume, unique)
	if node == nil then prologueFaults[#prologueFaults + 1] = "missing " .. volume; return; end
	local place, position = {}, {};
	for index, record in ipairs(node.items) do
		position[record.id] = index;
		local here = "";
		for _, part in ipairs(record.p or {}) do here = here .. tostring(part.k) .. " "; end
		if not string.find(here, volume, 1, true) then
			prologueFaults[#prologueFaults + 1] = record.displayName .. " from " .. here;
		end
	end
	for index, record in ipairs(node.items) do
		for _, list in ipairs({ record.v or {}, record.pq or {} }) do
			for _, id in ipairs(list) do
				if position[id] ~= nil and position[id] > index then
					prologueFaults[#prologueFaults + 1] = "chain " .. record.displayName;
				end
			end
		end
		if record.nq ~= nil and position[record.nq] ~= nil and position[record.nq] < index then
			prologueFaults[#prologueFaults + 1] = "next " .. record.displayName;
		end
	end
	-- A prologue may hold class and race variants of one step under one name (the
	-- starting epic does); the volume's foreword block may not name a row twice.
	if unique then
		local seen = {};
		for _, record in ipairs(node.items) do
			if seen[record.displayName] ~= nil then
				prologueFaults[#prologueFaults + 1] = "twice " .. record.displayName;
			end
			seen[record.displayName] = true;
		end
	end
end
prologueCheck(epic.children["volume:I"].children["category:29"], "volume:I", false);
prologueCheck(epic.children["volume:II"].children["category:52"], "volume:II", true);
prologueCheck(epic.children["volume:III"].children["category:109"], "volume:III", false);
prologueCheck(epic.children["story:shadow"].children["category:389"], "story:shadow", false);
''')
    print('PASS: %s core entries carry no description or steps, all name their detail block '
           '(%s with steps)' % (lua.eval('checked'), lua.eval('withDetail')))
    themes = [str(value) for value in lua.eval('themeOrder').values()]
    assert themes == ['Eriador', 'Rhovanion', 'Rohan', 'Gondor', 'Mordor',
                      'Haradwaith', 'Rhûn', 'Alte Geschichten',
                      'Epische Geschichte', 'Weitere Aufgaben'], themes
    print('PASS: one task tree combines landscapes, epic own branch and a flat "Weitere Aufgaben"; no category tree nodes')

    groups = [str(value) for value in lua.eval('epicGroups').values()]
    books = [str(value).split(' | ') for value in lua.eval('epicBooks').values()]
    rows = {key: [name for name in str(value).split(' | ')]
            for key, value in lua.eval('epicRows').items()}
    assert groups == ['Band I', 'Band II', 'Band III', 'Band IV', 'Band V',
                      'Vor dem Schatten', 'Das Schwarze Buch von Mordor',
                      'Das Vermächtnis von Durins Volk & Die Prüfung der Zwerge',
                      'Das Lied von Wellen und Wind', '... und die Verse des Sieges'], groups
    assert books[0][0] == 'Prolog' and books[0][-1].startswith('Buch 15'), books[0]
    assert books[2][0] == 'Prolog: Botschaften aus Lórien', books[2]
    assert books[2][11] == 'Buch 11: Die Goldene Halle', books[2]
    assert books[2][-1] == 'Zwischenspiel: Die Graue Schar', books[2]
    assert books[5] == ['Prolog', 'Buch 1', 'Buch 2', 'Buch 3', 'Nachwort'], books[5]
    moria = rows['moria']
    assert len(moria) == 39, len(moria)
    assert moria[0] == 'Buch 1 - Kapitel 1: Fremde in Hulsten', moria[0]
    assert moria[27] == 'Kapitel 13: Endlich in Khazad-dûm!', moria[27]
    assert moria[28] == 'Chronik: Der Untergang Morias', moria[28]
    assert moria[-1] == 'Instanz: Vor den Türen von Durin', moria[-1]
    assert not any(name.startswith('Kapitel') for name in moria[28:]), moria[28:]
    assert rows['vorwort'][0].startswith('Vorwort - Buch 2'), rows['vorwort'][0]
    assert rows['arc'][0].startswith('Kapitel 1.1'), rows['arc'][0]
    chapter = [i for i, name in enumerate(rows['arc']) if name.startswith('Kapitel')]
    side = [i for i, name in enumerate(rows['arc'])
            if name.startswith(('Instanz:', 'Chronik:', 'Expedition:'))]
    assert chapter and side and max(chapter) < min(side), 'side content stays behind the chapters'
    print('PASS: the epic story is grouped and ordered like the website: volumes, the '
          'starting epic and the story arcs; Prolog first, books numeric, interlude and '
          'epilogue at the end; chapters before chronicle, expedition and instance')

    # A prologue stays with its volume, reads along the client's prerequisites and
    # keeps its foreword and the foreword's instance together.
    faults = lua.eval('prologueFaults')
    faults = [] if faults is None else [str(value) for value in faults.values()]
    assert faults == [], faults
    first = rows['firstPrologue']
    assert first[0] == 'Prolog: Auf Geheiß Unnarrs', first[0]
    assert first[-1] == 'Prolog: Der Mann, der Streicher genannt wird', first[-1]
    assert first.index('Prolog: Das Versteck') + 1 == first.index('Instanz: Das Versteck'), first
    assert first.index('Prolog: Unter dem Grünfeld') + 1 == first.index('Instanz: Unter dem Grünfeld')
    second = rows['secondPrologue']
    assert len(second) == 12, len(second)
    assert second[-2:] == ['Vorwort: Die Gefährten brechen auf',
                           'Instanz: Die Gefährten brechen auf'], second[-2:]
    assert second.index('Vorwort: Bollwerk des Westens') < second.index(
        'Vorwort: Die Gefährten brechen auf'), second
    assert 'Vorwort: Welcher Weg für die Elben?' in second, second
    assert not any(name.startswith('Vorwort: Der Abgesandte') for name in second), second
    print('PASS: every prologue stays in its volume (%s rows in Band I, %s in Band II), '
          'reads in the order of its prerequisites, and its instance follows its '
          'foreword' % (len(first), len(second)))

    # A book keeps its own foreword at the top: the volume's before chapter 1 (the
    # book label in the name is no chapter marker) and Band I Book 1 as the site
    # counts it: one foreword, 12 chapters, 3 instances.
    firstbook = rows['firstBook']
    assert len(firstbook) == 16, len(firstbook)
    assert firstbook[0] == 'Vorwort: Ein unerwünschter Gast', firstbook[0]
    chapters = [name for name in firstbook if 'Kapitel' in name]
    assert len(chapters) == 12, chapters
    assert firstbook[-3:] == ['Instanz: Das Dunkel lichtet sich',
                              'Instanz: Niederlage der Schwarzwolds',
                              'Instanz: Othrongroth'], firstbook[-3:]
    moriaChapters = [name for name in moria if 'Kapitel' in name]
    assert len(moriaChapters) == 28, len(moriaChapters)
    nazgul = rows['nazgul']
    assert nazgul[0] == 'Buch 9, Vorwort: Das dunkle Ufer', nazgul[0]
    forewords = [i for i, name in enumerate(nazgul) if 'Vorwort' in name]
    assert len(forewords) == 8, forewords
    assert max(forewords) < nazgul.index('Kapitel 1: Die Pläne des Goldenen Heeres'), nazgul[:10]
    assert nazgul.index('Vorwort: Angriff auf dem Hügel') + 1 == nazgul.index(
        'Instanz: Angriff auf dem Hügel'), nazgul[:10]
    print('PASS: a book keeps its foreword before its chapters (Band I Book 1: %s '
          'foreword, %s chapters, %s instances; Band II Book 1: %s chapters; Book 9: '
          '%s forewords with their instance before chapter 1)'
          % (1, len(chapters), 3, len(moriaChapters), len(forewords)))
    # 2026-12-15: explicit structure keys build the tree; new detail fields.
    lua.execute((DATA / 'Deeds_de.lua').read_text(encoding='utf-8'))
    lua.execute(r"""
local M, S = MagicQuestLog.Model, MagicQuestLog.Strings.de;
local quests, deeds = MagicQuestLog.Data.quests_de, MagicQuestLog.Data.deeds_de;
local function byId(list, id) for _, r in ipairs(list) do if r.id == id then return r end end end
local function findNode(node, key)
	if node.key == key then return node end
	for _, child in ipairs(node.order or {}) do
		local hit = findNode(child, key); if hit ~= nil then return hit end
	end
end
local function hasItem(node, id)
	for _, record in ipairs(node.items or {}) do if record.id == id then return true end end
	for _, child in ipairs(node.order or {}) do if hasItem(child, id) then return true end end
	return false
end
local function countItems(node, id)
	local count = 0;
	for _, record in ipairs(node.items or {}) do if record.id == id then count = count + 1; end end
	for _, child in ipairs(node.order or {}) do count = count + countItems(child, id); end
	return count;
end
-- Anchors: new keys in the generated Lua records.
local anchorDeed = byId(deeds, "700624DE");
assert(anchorDeed.ty == "reputation" and anchorDeed.ml == 1 and anchorDeed.dt == 71 and anchorDeed.dg == 4
	and anchorDeed.rg[1] == "region:Eriador" and anchorDeed.zn[1] == "zone:Swanfleet");
local anchorClass = byId(deeds, "700001DA");
assert(anchorClass.ty == "class" and anchorClass.cl == "Lore-master" and anchorClass.ml == 39
	and anchorClass.l == 44 and anchorClass.df == "lore" and anchorClass.dt == 9 and anchorClass.dg == 7);
local anchorNoGeo = byId(deeds, "70000E38");
assert(anchorNoGeo.ty == "class" and anchorNoGeo.cl == "Burglar" and anchorNoGeo.ml == 10
	and anchorNoGeo.rg == nil and anchorNoGeo.zn == nil and anchorNoGeo.ar == nil);
local anchorQuest = byId(quests, "7000C71D");
assert(anchorQuest.tp == "event" and anchorQuest.ev == "yule" and anchorQuest.ci == 59
	and anchorQuest.rg[1] == "region:Eriador" and anchorQuest.zn[1] == "zone:The Shire"
	and anchorQuest.ar[1] == "area:The Shire:The Delving Fields");

-- Deed tree: region > zone > optional area; no category nodes; flat "Weitere Taten".
local dr = M.Build(deeds, "", S, nil, {}, { kind = "deeds" });
local otherDeeds = dr.children["section:other"];
assert(otherDeeds ~= nil and otherDeeds.name == S.otherDeeds and #otherDeeds.order == 0,
	"flat other deeds branch");
assert(hasItem(otherDeeds, "70000E38"), "deed without zone sits in Weitere Taten");
local swanfleet = findNode(dr, "zone:Swanfleet");
assert(swanfleet ~= nil and countItems(swanfleet, "700624DE") == 7,
	"deed with seven areas appears in each area of its zone");
assert(countItems(dr, "7000B063") >= 2, "multi-zone deed appears in every affected zone");
local function assertGeoOnly(node, depth)
	for _, child in ipairs(node.order) do
		local head = string.match(tostring(child.key), "^(%w+):");
		local childDepth = depth + 1;
		assert(head ~= "category", "no category tree node under deeds: " .. tostring(child.key));
		if head == "region" then assert(childDepth == 0, "region at root"); end
		if head == "zone" then assert(childDepth == 1, "zone below region"); end
		if head == "area" then assert(childDepth == 2, "area below zone"); end
		assert(childDepth <= 2, "no fourth tree level");
		assertGeoOnly(child, childDepth);
	end
end
for _, root in ipairs(dr.order) do
	if root.key ~= "section:other" then assertGeoOnly(root, 0); end
end
-- Multi-zone synthetic: counts once per ID in root and region, once per zone.
local multi = {
	{ id = "70001001", name = "Multi", l = "10", ty = "explorer",
		rg = { "region:Eriador" }, zn = { "zone:The Lone-lands", "zone:The Shire" },
		ar = { "area:The Lone-lands:Nain Enidh", "area:The Shire:Sandson's Farm" } },
	{ id = "70001002", name = "One", l = "10", ty = "explorer",
		rg = { "region:Eriador" }, zn = { "zone:The Lone-lands" } },
};
local mr = M.Build(multi, "", S, {}, {}, { kind = "deeds", navigation = true, capture = true });
assert(mr.total == 2 and #mr.lists.all == 2, "root total counts an ID once");
local eriador = mr.children["region:Eriador"];
assert(eriador.total == 2 and eriador.progress.total == 2 and eriador.hits.all == 2,
	"region counts multi-zone entry once: " .. tostring(eriador.total) .. "/" .. tostring(eriador.progress.total));
assert(eriador.children["zone:The Lone-lands"].total == 2
	and eriador.children["zone:The Shire"].total == 1, "each zone lists the multi-zone entry");
assert(eriador.children["zone:The Lone-lands"].children["area:The Lone-lands:Nain Enidh"].total == 1
	and eriador.children["zone:The Shire"].children["area:The Shire:Sandson's Farm"].total == 1,
	"multi-zone entry appears in each affected area");

-- Quest tree: geographic zones from rg/zn/ar, epic stays own branch, no categories.
local qr = M.Build(quests, "", S, nil, {}, { kind = "quests" });
local otherQuests = qr.children["section:other"];
assert(otherQuests ~= nil and otherQuests.name == S.otherQuests and #otherQuests.order == 0,
	"flat other quests branch");
assert(qr.children["theme:epic"] ~= nil and qr.children["theme:class"] == nil
	and qr.children["theme:origin"] == nil and qr.children["section:more"] == nil,
	"epic is its own branch, old thematic roots are gone");
local delving = qr.children["region:Eriador"].children["zone:The Shire"].children["area:The Shire:The Delving Fields"];
assert(delving ~= nil and #delving.order == 0 and hasItem(delving, "7000C71D"),
	"anchor quest sits in its area node");
local function assertNoCategory(node)
	for _, child in ipairs(node.order) do
		assert(string.match(tostring(child.key), "^category:") == nil,
			"no category node outside the epic branch: " .. tostring(child.key));
		assertNoCategory(child);
	end
end
for _, rootNode in ipairs(qr.order) do
	if rootNode.key ~= "theme:epic" then assertNoCategory(rootNode); end
end
for _, rootNode in ipairs(qr.order) do
	assert(rootNode.key == "section:other" or rootNode.key == "theme:epic" or rootNode.key:sub(1, 7) == "region:",
		"unexpected root: " .. tostring(rootNode.key));
end

-- Detail fields from Parts.
local p1 = M.Parts(anchorClass, S, {});
assert(p1.minLevel == 39 and p1.deedType == "class" and p1.deedTypeText == S.deedTypeNames["class"]
	and p1.classText == S.classNames["Lore-master"] and p1.deedTab == 9 and p1.deedTabText == S.deedTabs[9]
	and p1.deedGroup == 7 and p1.deedGroupText == nil, "deed detail fields");
local p2 = M.Parts(anchorQuest, S, {});
assert(p2.topic == "event" and p2.topicText == S.topicNames.event and p2.event == "yule"
	and p2.eventText == S.eventNames.yule and p2.minLevel == nil, "quest detail fields");
local p3 = M.Parts(anchorNoGeo, S, {});
assert(p3.minLevel == 10 and p3.deedTypeText == S.deedTypeNames["class"]
	and p3.classText == S.classNames["Burglar"], "anchor detail fields");
local detailText = M.Detail(anchorQuest, S, {});
assert(string.find(detailText, S.topiclabel .. ": " .. S.topicNames.event, 1, true) ~= nil
	and string.find(detailText, S.eventlabel .. ": " .. S.eventNames.yule, 1, true) ~= nil,
	"Detail text carries new classification fields");

-- Schema 2 / area migration: hidden nodes, aliases, colon/multi-zone keys,
-- moved entries and self-merged zone nodes.
local structure = MagicQuestLog.Data.structure;
local function contains(values, wanted)
	for _, value in ipairs(values or {}) do if value == wanted then return true end end
	return false;
end
local hiddenCount = 0;
for key in pairs(structure.hidden or {}) do
	hiddenCount = hiddenCount + 1;
	assert(structure.labels.de[key] == nil and structure.labels.en[key] == nil
		and structure.labels.fr[key] == nil, "hidden key has a label: " .. key);
	assert(structure.parents[key] == nil, "hidden key has a parent: " .. key);
end
assert(hiddenCount == 8, "expected 8 hidden area-tree keys, got " .. hiddenCount);
local aliasCount = 0;
for old, newKey in pairs(structure.aliases or {}) do
	aliasCount = aliasCount + 1;
	assert(structure.labels.de[old] == nil and structure.parents[old] == nil,
		"aliased old key is still in the tree index: " .. old);
	assert(structure.labels.de[newKey] ~= nil and structure.parents[newKey] ~= nil,
		"alias target missing: " .. tostring(newKey));
end
assert(aliasCount == 21, "expected 21 area aliases, got " .. aliasCount);
local oldArea = "area:Central Gondor:Lower Lebennin";
local newArea = "area:Lebennin:Lower Lebennin";
assert(structure.aliases[oldArea] == newArea, "Lower Lebennin alias");
assert(M.CanonicalPlaceKey(oldArea, structure.aliases) == newArea, "alias resolution helper");
-- A zone name with a colon keeps its colon in the key and parent relation.
local colonZone = "zone:Tales of Yore: Azanulbizar";
local colonArea = "area:Tales of Yore: Azanulbizar:Azanulbizar, T.A. 2790";
assert(structure.labels.de[colonZone] ~= nil and structure.parents[colonArea] == colonZone,
	"colon zone/area keys and parent relation");
local azan = qr.children["region:Tales of Yore"].children[colonZone];
assert(azan ~= nil and azan.children[colonArea] ~= nil, "colon area node built under colon zone");
assert(hasItem(azan.children[colonArea], "7005A2EC"), "record under colon area key");
-- Hidden client areas referenced in a record's ar list never become tree nodes;
-- the entry falls back to its visible zone.
local hiddenQuest = byId(quests, "7001B574");
assert(hiddenQuest ~= nil and hiddenQuest.ar ~= nil, "hidden-area anchor present");
assert(not contains(hiddenQuest.ar, "area:Bree-land:Eyes and Guard Tavern"), "hidden ar key filtered from records");
local bree = qr.children["region:Eriador"].children["zone:Bree-land"];
assert(bree ~= nil and bree.children["area:Bree-land:Eyes and Guard Tavern"] == nil,
	"hidden area node must not exist");
assert(hasItem(bree, "7001B574"), "quest with only a hidden area sits in its zone");
-- A name may be both a zone and an area in another zone; parents decide.
local osgArea = qr.children["region:Gondor"].children["zone:Eastern Gondor"].children["area:Eastern Gondor:Osgiliath"];
local osgZone = qr.children["region:Gondor"].children["zone:Osgiliath"];
assert(osgArea ~= nil and osgZone ~= nil, "Osgiliath area and zone coexist");
assert(hasItem(osgArea, "70043405") and hasItem(osgZone, "70042F56"),
	"each Osgiliath entry sits under its own key");
assert(osgZone.children["area:Eastern Gondor:Osgiliath"] == nil,
	"area key from another zone is not attached by a naive suffix");
-- Self-merged client area: records sit directly in the zone node, no own area.
local agarnaith = qr.children["region:Mordor"].children["zone:Agarnaith"];
assert(agarnaith ~= nil and agarnaith.children["area:Agarnaith:Agarnaith"] == nil,
	"self-merged zone has no duplicate area node");
assert(hasItem(agarnaith, "70048B11"), "self-merged zone holds its entries directly");
-- Moved entries (schema 2 migration): 527 quests / 12 deeds follow canonical keys.
local movedQuest = byId(quests, "70041858");
assert(movedQuest ~= nil and contains(movedQuest.zn, "zone:Lebennin")
	and contains(movedQuest.ar, "area:Lebennin:Lower Lebennin")
	and not contains(movedQuest.zn, "zone:Central Gondor"), "moved quest uses canonical places");
assert(hasItem(qr.children["region:Gondor"].children["zone:Lebennin"].children[newArea], "70041858"),
	"moved quest in its new tree node");
local movedDeed = byId(deeds, "7005A6C5");
assert(movedDeed ~= nil and contains(movedDeed.zn, "zone:Anórien")
	and contains(movedDeed.zn, "zone:Far Anórien")
	and contains(movedDeed.ar, "area:Anórien:Beacon Hills")
	and not contains(movedDeed.ar, "area:Far Anórien:Beacon Hills"), "moved deed uses canonical areas");
assert(hasItem(dr, "7005A6C5") and findNode(dr, "zone:Anórien").children["area:Anórien:Beacon Hills"] ~= nil,
	"moved deed in its new area node");
""")
    print('PASS: structure keys and anchors; tree from rg/zn/ar with multi-zone, flat Weitere Taten/Aufgaben, '
          'no category nodes; detail fields min_level/type/topic/class/event/tab')
    print('PASS: schema 2 area migration: 8 hidden keys excluded, 21 aliases, colon/multi-zone keys, '
          'moved quests/deeds and self-merged zones')
    return 0


if __name__ == '__main__':
    sys.exit(main())
