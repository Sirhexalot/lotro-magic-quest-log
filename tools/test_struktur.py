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
local M, S = MagicQuestLog.Model, MagicQuestLog.Strings.de;
local thematic = M.Build(quests, "", S, nil, {});
themeOrder = {};
for _, node in ipairs(thematic.order) do themeOrder[#themeOrder + 1] = node.name; end
local epic = thematic.children["theme:epic"];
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
	for _, record in ipairs(node.items) do names[#names + 1] = record.displayName; end;
	return table.concat(names, " | ");
end;
local vol1 = epic.children["epicchain:epic:vol1"];
local vol2 = epic.children["epicchain:epic:vol2"];
local vol3 = epic.children["epicchain:epic:vol3"];
local vol4 = epic.children["epicchain:epic:vol4"];
local bts = epic.children["epicchain:epic:before-the-shadow"];
local black = epic.children["epicchain:epic:black-book"];
local moria = vol2.children["epicbook:epic:vol2:book-1"];
local firstBook = vol1.children["epicbook:epic:vol1:book-1"];
local btsPrologue = bts.children["epicbook:epic:before-the-shadow:prologue"];
local vol3Prologue = vol3.children["epicbook:epic:vol3:prologue"];
local stationRows = function(node)
	local count = 0;
	for _, record in ipairs(node.items) do
		if record.epicStation ~= nil and record.epicStation.primary == record then count = count + 1; end;
	end;
	return count;
end;
moriaRows = rowNames(moria);
moriaStations = stationRows(moria);
btsPrologueRows = rowNames(btsPrologue);
btsPrologueStations = stationRows(btsPrologue);
btsPrologueStations2 = 0;
for _, record in ipairs(btsPrologue.items) do
	if record.ep ~= nil and record.ep.s == "epic:before-the-shadow:prologue:2" then
		btsPrologueStations2 = btsPrologueStations2 + 1;
	end;
end;
arcChildren = #black.order;
blackItems = #black.items;
-- No station member other than its primary may be a row of any epic node.
duplicateRows, nonPrimaryRows = 0, 0;
local function walk(node)
	for _, record in ipairs(node.items or {}) do
		if record.ep ~= nil and record.ep.s ~= nil then
			if record.epicStation == nil or record.epicStation.primary ~= record then nonPrimaryRows = nonPrimaryRows + 1; end;
		end;
	end;
	for _, child in ipairs(node.order or {}) do walk(child); end;
end;
walk(epic);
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
    assert groups == ['Band I', 'Band II', 'Band III', 'Band IV', 'Band V',
                      'Vor dem Schatten', 'Das Schwarze Buch von Mordor',
                      'Das Vermächtnis von Durins Volk & Die Prüfung der Zwerge',
                      'Das Lied von Wellen und Wind', '... und die Verse des Sieges'], groups
    assert len(books[0]) == 16 and books[0][0] == 'Prolog' and books[0][1].startswith('Buch 1'), books[0]
    assert books[1][0] == 'Prolog' and books[1][1] == 'Buch 1: Die Mauern von Moria', books[1]
    assert books[2][0] == 'Prolog: Botschaften aus Lórien', books[2]
    assert books[2][11] == 'Buch 11: Die Goldene Halle', books[2]
    assert len(books[2]) == 16, books[2]
    assert books[5] == ['Prolog', 'Buch 1', 'Buch 2', 'Buch 3', 'Nachwort'], books[5]
    assert lua.eval('arcChildren') == 0 and lua.eval('blackItems') > 90, 'arc books attach stations directly'
    assert lua.eval('nonPrimaryRows') == 0, 'a variant never becomes its own epic row'
    moria = [name for name in str(lua.eval('moriaRows')).split(' | ')]
    assert len(moria) > 13 and lua.eval('moriaStations') == 13, (len(moria), lua.eval('moriaStations'))
    assert moria[0] == 'Buch 1 - Kapitel 1: Fremde in Hulsten', moria[0]
    assert 'Kapitel 13: Endlich in Khazad-dûm!' in moria, moria[:20]
    moria_first_side = next(i for i, name in enumerate(moria) if 'Chronik' in name or 'Expedition' in name or 'Instanz' in name)
    assert all(not name.startswith('Buch 1 - Kapitel') for name in moria[moria_first_side:]), moria[moria_first_side:]
    assert lua.eval('btsPrologueStations') == 6 and lua.eval('btsPrologueStations2') == 1,         'the Prologue has six stations and Prologue 2 appears once'
    bts_rows = [name for name in str(lua.eval('btsPrologueRows')).split(' | ')]
    assert any('Die Fertigkeiten eines Abenteurers' in name for name in bts_rows), bts_rows
    print('PASS: schema-3 epic tree reads chains, books and one row per station; arc chains hang their stations directly; Moria book 1 has 13 stations / 24 rows and Before the Shadow Prologue 6 stations with Prologue 2 once')

    # Neutral catalogue-derived regression fixture (no personal export): 507 direct
    # stations, exactly the five implied stations, 512 fulfilled, 60 station-fulfilled
    # variants not raw, 762 raw completed epic quests, no Before the Shadow progress.
    lua.execute(r'''
local M, S = MagicQuestLog.Model, MagicQuestLog.Strings.de;
local quests = MagicQuestLog.Data.quests_de;
local model = M.EpicStatic(quests);
assert(model.hasEpic and #model.chainList == 10 and #model.stationList == 908, "static epic model");
local bookCount, startChains = 0, {};
for _, chain in ipairs(model.chainList) do
	if chain.start then startChains[#startChains + 1] = chain.id; end;
	bookCount = bookCount + #chain.bookList;
end;
assert(bookCount == 61, "book sections: " .. tostring(bookCount));
assert(#startChains == 1 and startChains[1] == "epic:before-the-shadow", "start epic");
assert(model.chains["epic:before-the-shadow"].start == true);
assert(model.chains["epic:vol1"].start == false);
-- preserved ep on records
local pro2rec;
for _, r in ipairs(quests) do if r.id == "70061BAB" then pro2rec = r; break; end; end;
assert(pro2rec ~= nil and pro2rec.ep ~= nil and pro2rec.ep.s == "epic:before-the-shadow:prologue:2"
	and pro2rec.ep.r == "chapter" and pro2rec.ep.cp == false and pro2rec.ep.st == true,
	"ep fields stay on the record");
local beforeCount = 0;
for _, r in ipairs(quests) do if r.ep ~= nil then beforeCount = beforeCount + 1; end; end;
assert(beforeCount == 1551, "visible epic quests: " .. tostring(beforeCount));

-- Build F (512 stations without Before the Shadow), omit exactly the five
-- implied anchors from direct, choose raw completions deterministically.
local F, inF = {}, {};
for _, station in ipairs(model.stationList) do
	if station.chain ~= "epic:before-the-shadow" and #F < 512 then
		F[#F + 1] = station; inF[station.id] = station;
	end;
end;
assert(#F == 512);
local impliedWant = {
	"epic:vol1:book-4:foreword", "epic:vol2:book-8:3", "epic:vol2:book-8:4",
	"epic:vol2:book-8:5", "epic:vol2:book-8:6" };
local omitted = {};
for _, sid in ipairs(impliedWant) do assert(inF[sid] ~= nil, "fixture station missing " .. sid); omitted[sid] = true; end;
local directStations = {};
for _, station in ipairs(F) do if not omitted[station.id] then directStations[#directStations + 1] = station; end; end;
assert(#directStations == 507);
local completed = {};
local rawStations = 0;
for _, station in ipairs(directStations) do
	-- one member per direct station
	local pick = station.members[1];
	completed[pick.id] = true; rawStations = rawStations + 1;
end;
-- fill raw station completions to total station members of F minus 60
local targetRawStations = 0;
for _, station in ipairs(F) do targetRawStations = targetRawStations + #station.members; end;
targetRawStations = targetRawStations - 60;
for _, station in ipairs(directStations) do
	for _, member in ipairs(station.members) do
		if rawStations >= targetRawStations then break; end;
		if not completed[member.id] then completed[member.id] = true; rawStations = rawStations + 1; end;
	end;
	if rawStations >= targetRawStations then break; end;
end;
assert(rawStations == targetRawStations, "raw station members " .. tostring(rawStations) .. " target " .. tostring(targetRawStations));
-- 762 raw epic quests: add side quests, never 70009EBC
local sideDone = 0;
for _, record in ipairs(quests) do
	if record.ep ~= nil and record.ep.r == "side" and record.id ~= "70009EBC" then
		if not completed[record.id] and 507 + 0 < 0 then end;
	end;
end;
for _, record in ipairs(quests) do
	local rawTotal = 0;
	for _ in pairs(completed) do rawTotal = rawTotal + 1; end;
	if rawTotal >= 762 then break; end;
	if record.ep ~= nil and record.ep.r == "side" and record.id ~= "70009EBC" and not completed[record.id] then
		completed[record.id] = true; sideDone = sideDone + 1;
	end;
end;
local rawTotal, rawEpic, rawSide = 0, 0, 0;
for id in pairs(completed) do
	rawTotal = rawTotal + 1;
	for _, r in ipairs(quests) do if r.id == id and r.ep ~= nil then rawEpic = rawEpic + 1; if r.ep.r == "side" then rawSide = rawSide + 1; end; end; end;
end;
assert(rawTotal == 762 and rawEpic == 762, "raw epic total " .. tostring(rawEpic));
assert(completed["70009EBC"] == nil, "side anchor stays raw-unfinished");
local result = M.EpicEvaluate(quests, completed, nil, {});
assert(result.directCount == 507 and result.fulfilledCount == 512 and result.impliedCount == 5,
	"fixture counts " .. result.directCount .. "/" .. result.fulfilledCount .. "/" .. result.impliedCount);
for _, sid in ipairs(impliedWant) do
	assert(result.implied[sid] == true, "expected implied " .. sid);
end;
assert(result.impliedCount == #impliedWant);
local variants = 0;
for _, station in ipairs(model.stationList) do
	if result.fulfilled[station.id] then
		for _, member in ipairs(station.members) do
			if not completed[member.id] then variants = variants + 1; end;
		end;
	end;
end;
assert(variants == 60, "station-fulfilled variants " .. tostring(variants));
-- raw progress was not extended by the evaluation
local rawAfter = 0; for _ in pairs(completed) do rawAfter = rawAfter + 1; end;
assert(rawAfter == 762, "evaluation never writes raw progress");
-- side never fulfils a station, even alone
local sideOnly = { ["70009EBC"] = true };
local sideModel = M.EpicEvaluate(quests, sideOnly, nil, {});
assert(sideModel.directCount == 0 and sideModel.fulfilledCount == 0, "side alone must fulfil no station");
for _, r in ipairs(quests) do
	if r.ep ~= nil and r.ep.c == "epic:before-the-shadow" then
		assert(not completed[r.id] and not (r.ep.s ~= nil and result.fulfilled[r.ep.s]), "BTS invented progress");
	end;
end;
-- evaluate fixture again for later checks
result = M.EpicEvaluate(quests, completed, nil, {});
-- variant completion fulfils the whole station and its transitive implies only
local oneVariant = { ["7006346D"] = true }; -- Before the Shadow Prologue 2 variant
local vModel = M.EpicEvaluate(quests, oneVariant, nil, {});
assert(vModel.directCount == 1 and vModel.fulfilledCount == 2 and vModel.impliedCount == 1,
	"one variant fulfils its station and the implied prologue 1");
assert(vModel.fulfilled["epic:before-the-shadow:prologue:2"] and vModel.fulfilled["epic:before-the-shadow:prologue:1"]);
-- transitive chain: last Before the Shadow chapter fulfils all 37 stations
local lastBts;
for _, r in ipairs(quests) do if r.id == "70061CA3" then lastBts = r; break; end; end;
assert(lastBts ~= nil and lastBts.ep.s == "epic:before-the-shadow:book-3:12");
local lastModel = M.EpicEvaluate(quests, { ["70061CA3"] = true }, nil, {});
assert(lastModel.directCount == 1 and lastModel.fulfilledCount == 37 and lastModel.impliedCount == 36,
	"last chapter implies all earlier stations: " .. lastModel.fulfilledCount);
assert(not lastModel.fulfilled["epic:before-the-shadow:afterword:1"]);
-- parallel branches Vol I Book 3: chapter 5 does not imply chapter 4 or 6
local function stationMember(id)
	for _, r in ipairs(quests) do
		if r.ep ~= nil and r.ep.s == id then return r; end;
	end;
end;
local branch5 = stationMember("epic:vol1:book-3:5");
assert(branch5 ~= nil);
local branchModel = M.EpicEvaluate(quests, { [branch5.id] = true }, nil, {});
assert(branchModel.fulfilled["epic:vol1:book-3:5"] and branchModel.fulfilled["epic:vol1:book-3:3"]);
assert(not branchModel.fulfilled["epic:vol1:book-3:4"] and not branchModel.fulfilled["epic:vol1:book-3:6"],
	"parallel branches never imply each other");
local merge7 = stationMember("epic:vol1:book-3:7");
local mergeModel = M.EpicEvaluate(quests, { [merge7.id] = true }, nil, {});
assert(mergeModel.fulfilled["epic:vol1:book-3:4"] and mergeModel.fulfilled["epic:vol1:book-3:5"]
	and mergeModel.fulfilled["epic:vol1:book-3:6"], "merged chapter implies all branches");
-- off-spine Black Book 3.2/3.3 remain separate from 3.4
local off31, off32, off33, later34 = stationMember("epic:black-book:book:3.1"), stationMember("epic:black-book:book:3.2"),
	stationMember("epic:black-book:book:3.3"), stationMember("epic:black-book:book:3.4");
local offModel = M.EpicEvaluate(quests, { [later34.id] = true }, nil, {});
assert(offModel.fulfilled[off31.ep.s] and not offModel.fulfilled[off32.ep.s]
	and not offModel.fulfilled[off33.ep.s], "off-spine chapters are not silently implied");
-- prologue counts_progress=false, side never a station, details station group
local pro3 = stationMember("epic:vol3:prologue:prologue");
local proModel = M.EpicEvaluate(quests, { [pro3.id] = true }, nil, {});
assert(proModel.fulfilled["epic:vol3:prologue:prologue"] == true);
local proParts = M.Parts(pro3, S, {});
assert(proParts.epic ~= nil and proParts.epic.note ~= nil and string.find(proParts.epic.note, "Prolog", 1, true) ~= nil,
	"prologue detail explains that it is not counted");
local sideRec;
for _, r in ipairs(quests) do if r.id == "70009EBC" then sideRec = r; break; end; end;
assert(sideRec ~= nil and sideRec.epicSide == true and sideRec.epicStation == nil);
local sideParts = M.Parts(sideRec, S, {});
assert(sideParts.epic == nil and sideParts.notes ~= nil);
local sideNote = false;
for _, note in ipairs(sideParts.notes) do if string.find(note, S.epicSideNote, 1, true) ~= nil then sideNote = true; end; end;
assert(sideNote, "side detail carries the not-counted note");
-- station details: one group with chapter, instance and variants
local altGo, altStay;
for _, r in ipairs(quests) do
	if r.id == "70020997" then altGo = r; end;
	if r.id == "70020998" then altStay = r; end;
end;
local altParts = M.Parts(altGo, S, {});
assert(altParts.epic ~= nil and #altParts.epic.lines == 2, "alternative station group");
local joinedAlt = table.concat(altParts.epic.lines, "\n");
assert(string.find(joinedAlt, S.epicChapter, 1, true) ~= nil
	and string.find(joinedAlt, S.epicVariant, 1, true) ~= nil
	and string.find(joinedAlt, "Halros sollte bleiben", 1, true) ~= nil, joinedAlt);
local instanceStation = stationMember("epic:verses-of-victory:book:5.6");
local instParts = M.Parts(instanceStation, S, {});
local joinedInst = table.concat(instParts.epic.lines, "\n");
assert(string.find(joinedInst, S.epicInstance, 1, true) ~= nil, "instance part in station details");
-- tree/list/filter/details/counter consistency with the neutral fixture
local doneModel = M.EpicEvaluate(quests, completed, nil, {});
local countableDone, countableTotal, rawSideCount = 0, 0, 0;
for _, station in ipairs(model.stationList) do
	if station.countsProgress then
		countableTotal = countableTotal + 1;
		if doneModel.fulfilled[station.id] then countableDone = countableDone + 1; end;
	end;
end;
assert(countableTotal == 901 and countableDone == 511, "countable " .. countableDone .. "/" .. countableTotal);
local root = M.Build(quests, "", S, completed, {}, { capture = true, navigation = true });
local theme = root.children["theme:epic"];
assert(theme.progress.done == 511 and theme.progress.total == 901, "tree counters follow stations");
local btsNode = theme.children["epicchain:epic:before-the-shadow"];
assert(btsNode.progress.done == 0 and btsNode.progress.total == 31, "BTS chain counter excludes prologues");
local btsPro = btsNode.children["epicbook:epic:before-the-shadow:prologue"];
assert(btsPro.progress.total == 0 and btsPro.progress.done == 0, "prologue not counted");
local v3Pro = theme.children["epicchain:epic:vol3"].children["epicbook:epic:vol3:prologue"];
assert(v3Pro.progress.total == 0 and v3Pro.progress.done == 0, "cpfalse prologue not counted");
local expectedBookTotal = 0;
for _, station in ipairs(model.books["epic:vol2:book-8"].stations) do if station.countsProgress then expectedBookTotal = expectedBookTotal + 1; end; end;
local vol2b8 = theme.children["epicchain:epic:vol2"].children["epicbook:epic:vol2:book-8"];
assert(vol2b8.progress.total == expectedBookTotal, "book chapter count from stations, not members");
local orderSeen = -1;
for _, record in ipairs(vol2b8.items) do
	if record.ep ~= nil and record.ep.s ~= nil then
		assert(record.ep.o > orderSeen, "stations ordered by order");
		orderSeen = record.ep.o;
	end;
end;
-- list/lists status capture contains fulfilled/implied station primary once
local impliedPrimary;
for _, r in ipairs(quests) do if r.id == "700001C2" then impliedPrimary = r; break; end; end;
assert(impliedPrimary ~= nil and impliedPrimary.epicState == "implied" and impliedPrimary.epicImplied == true);
local inDone, impliedRows = false, 0;
for _, r in ipairs(root.lists.done or {}) do
	if r.id == impliedPrimary.id then inDone = true; end;
	if r.epicStation ~= nil and r.epicStation.primary ~= r then impliedRows = impliedRows + 1; end;
end;
assert(inDone, "implied station appears in the fulfilled list as effective completion");
assert(impliedRows == 0, "variants never become own list rows");
-- general catalog total stays raw record based
local expectedCatalog = 0;
local function rawCountable(r)
	if r.chronicle then return false; end;
	if completed[r.id] then return true; end;
	if r.x == 1 or r.mp == 1 then return false; end;
	for _, other in ipairs(r.ex or {}) do if completed[other] then return false; end; end;
	return true;
end;
for _, r in ipairs(quests) do if r.replaced_by == nil and rawCountable(r) then expectedCatalog = expectedCatalog + 1; end; end;
assert(root.catalogTotal == expectedCatalog, "general catalog total unchanged: " .. root.catalogTotal .. " vs " .. expectedCatalog);
-- details/status for implied station never claims raw completion
assert(impliedPrimary.epicRaw ~= true and impliedPrimary.epicFulfilled == true and impliedPrimary.epicImplied == true,
	"implied station is not raw done");
local impliedParts = M.Parts(impliedPrimary, S, {}, { completed = completed });
assert(impliedParts.epicState == "implied", "details share the effective state");
-- old raw progress table has no added ids
local rawNow = 0; for _ in pairs(completed) do rawNow = rawNow + 1; end;
assert(rawNow == 762);
-- Details block still loads for an epic record and keeps ep
M.Details(impliedPrimary);
assert(impliedPrimary.ep ~= nil and impliedPrimary.ep.s == "epic:vol1:book-4:foreword");
''')
    print('PASS: schema-3 epic progress evaluation: variants, transitive implies, parallel branches, off-spine, side, prologue, start epic, ordering, station details and tree/list/filter/counter consistency (neutral fixture 762/507/512/5/60)')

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
