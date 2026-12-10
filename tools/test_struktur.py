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
    for name in ('Model.lua', 'Strings.lua'):
        lua.execute((ROOT / name).read_text(encoding='utf-8'))
    lua.execute(r'''
local S = MagicQuestLog.Strings.de;
-- A small catalog in the shape the generator produces: core plus detail blocks.
local function core(id, path, sc, blk)
	return { id = id, name = "Test " .. id, p = path, l = "10", sc = sc, blk = blk };
end
local paths = {
	{ { k = "region:Eriador", n = "Eriador" }, { k = "zone:Breeland", n = "Breeland" } },
	{ { k = "section:more", n = "@more" }, { k = "section:story", n = "@story" },
	  { k = "volume:II", n = "@volume:II" }, { k = "category:1", n = "Buch 10: Ende" } },
	{ { k = "section:more", n = "@more" }, { k = "section:story", n = "@story" },
	  { k = "volume:II", n = "@volume:II" }, { k = "category:2", n = "Buch 9: Zurück" } },
	{ { k = "section:more", n = "@more" }, { k = "section:story", n = "@story" },
	  { k = "volume:I", n = "@volume:I" }, { k = "category:3", n = "Prolog: Anfang" } },
	{ { k = "section:more", n = "@more" }, { k = "section:story", n = "@story" },
	  { k = "volume:II", n = "@volume:II" }, { k = "category:4", n = "Epilog" } },
	{ { k = "region:Haradwaith", n = "Haradwaith" }, { k = "zone:Umbar", n = "Umbar" } },
	{ { k = "region:Mordor", n = "Mordor" }, { k = "zone:Gorgoroth", n = "Gorgoroth" } },
	{ { k = "section:more", n = "@more" }, { k = "section:festivals", n = "@festivals" } },
	{ { k = "region:Rhovanion", n = "Rhovanion" }, { k = "zone:Moria", n = "Moria" } },
};
local records = {};
for index, path in ipairs(paths) do records[index] = core(string.format("7000000%d", index), path, 1, 1); end
local root = MagicQuestLog.Model.Build(records, "", S, {}, {});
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
insideMore = children(S.more);
-- The epic story has volumes as a third tree level; their lists order Prolog,
-- Buch 9, Buch 10, Epilog numerically.
local story = nil;
for _, node in ipairs(root.order) do
	if node.name == S.more then
		for _, child in ipairs(node.order) do if child.name == S.story then story = child; end end
	end
end
volumes = {};
volumeSections = {};
for _, child in ipairs(story.order) do
	volumes[#volumes + 1] = child.name;
	local names = {};
	for _, record in ipairs(child.items) do names[#names + 1] = record.section; end
	volumeSections[#volumeSections + 1] = table.concat(names, " | ");
end
''')
    order = [str(value) for value in lua.eval('order').values()]
    inside = [str(value) for value in lua.eval('insideMore').values()]
    volumes = [str(value) for value in lua.eval('volumes').values()]
    sections = [str(value) for value in lua.eval('volumeSections').values()]
    print('PASS: first level: ' + ' · '.join(order))
    print('PASS: inside "Weitere Inhalte": ' + ' · '.join(inside))
    print('PASS: epic story volumes: ' + ' · '.join(volumes) + ' / ' + ' · '.join(sections))
    expected = ['Eriador', 'Rhovanion', 'Mordor', 'Haradwaith', 'Weitere Inhalte']
    assert order == expected, order
    assert inside == ['Epische Geschichte', 'Feste und Ereignisse'], inside
    assert volumes == ['Band I', 'Band II'], volumes
    assert sections[0].startswith('Prolog'), sections
    assert 'Buch 9' in sections[1] and 'Buch 10' in sections[1], sections
    assert sections[1].rstrip().endswith('Epilog'), sections
    print('PASS: region order follows the game, "Weitere Inhalte" last; books and '
          'chapters numeric, Prolog first, Epilog last')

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
                      'Epische Geschichte', 'Klassenaufgaben', 'Herkunftsaufgaben',
                      'Feste und Ereignisse', 'Missionen', 'Instanzen und Schlachten',
                      'Handwerk', 'Weitere Aufgaben'], themes
    print('PASS: one task tree combines landscapes and thematic roots')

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
    return 0


if __name__ == '__main__':
    sys.exit(main())
