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
};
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
    return 0


if __name__ == '__main__':
    sys.exit(main())
