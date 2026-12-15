#!/usr/bin/env python3
"""0.3.0 features against the real catalogue, headless (lupa, Lua 5.1):
filter, area search, level ranges, requirements, spoiler-free details, counters
from the import, area summary. Run with the plugin venv."""
import sys
from pathlib import Path
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent / 'plugin' / 'MagicQuestLog'
lua = LuaRuntime(unpack_returned_tuples=True)
for name in ('Model.lua', 'Strings.lua', 'Data/Structure.lua', 'Data/Quests_de.lua', 'Data/Deeds_de.lua'):
    lua.execute((ROOT / name).read_text(encoding='utf-8'))
lua.execute('MagicQuestLog.language = "de"')
lua.execute("Turbine = {}; MagicQuestLog.Characters = nil")
lua.execute((ROOT / 'Characters.lua').read_text(encoding='utf-8'))

lua.execute(r'''
local M, S = MagicQuestLog.Model, MagicQuestLog.Strings.de
local quests, deeds = MagicQuestLog.Data.quests_de, MagicQuestLog.Data.deeds_de
local byId = {}
for _, r in ipairs(quests) do byId[r.id] = r end
-- A small progress set: the first required quest of some record is done.
local sample, need
for _, r in ipairs(quests) do
	if r.v ~= nil and #r.v == 1 and r.vb == nil and r.x == nil and byId[r.v[1]] ~= nil and r.vl == nil then sample, need = r, r.v[1]; break end
end
assert(sample ~= nil, "a quest with one plain requirement")
local completed = { [need] = true }
local all = M.Build(quests, "", S, completed, {}, { filter = "all", level = 150 })
local avail = M.Build(quests, "", S, completed, {}, { filter = "available", level = 150 })
assert(avail.total > 0 and avail.total < all.total, "available is a real subset")
assert(M.Available(sample, completed, 150), "requirement met -> available")
assert(not M.Available(sample, {}, 150), "requirement open -> not available")
-- Content filters are independent from the old status filter. Their group is
-- ANDed with quest type, while several choices inside one section are ORed.
local filterRecords = {
	{ id = "70000011", name = "normal", tp = "regional", p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000012", name = "small", gr = 1, tp = "regional", p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000013", name = "epic", tp = "epic", p = { { k = "theme:epic", n = "@story" } } },
	{ id = "70000014", name = "task", tp = "task", p = { { k = "region:Eriador", n = "Eriador" },
		{ k = "category:112", n = "Aufgabe" } } },
	{ id = "70000015", name = "daily", dy = 1, tp = "regional", p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000016", name = "repeatable", rp = -1, tp = "regional", p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000017", name = "scaled", ls = 1, tp = "regional", p = { { k = "region:Eriador", n = "Eriador" } } },
}
assert(M.QuestGroup(filterRecords[2]) == "small", "small fellowship classification")
assert(M.QuestType(filterRecords[3]) == "epic", "epic classification")
assert(M.QuestType(filterRecords[4]) == "task", "task-board classification")
local onlyTasks = M.Build(filterRecords, "", S, nil, {}, {
	questFilters = {
		groupNone = true, groupSmall = true, groupFellowship = true,
		typeNormal = false, typeTask = true, typeInstance = false, typeMission = false,
		typeSkirmish = false, typeFestival = false, typeEpic = false, typeCraft = false,
		typeClass = false, typeRace = false, typeOther = false,
	},
})
assert(onlyTasks.total == 1, "task filter")
-- Merkmale are requirements: only a ticked box narrows the list.
-- A level band needs a known level and keeps only what lies inside.
local banded = M.Build(filterRecords, "", S, nil, {}, { minLevel = 10, maxLevel = 20 })
assert(banded.total == 0, "the synthetic records carry no level yet")
local levelRecords = {
	{ id = "70000031", name = "acht", l = 8, p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000032", name = "zwoelf", l = 12, p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000033", name = "zwanzig", l = 20, p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000034", name = "ohne", p = { { k = "region:Eriador", n = "Eriador" } } },
}
local band = M.Build(levelRecords, "", S, nil, {}, { minLevel = 10, maxLevel = 20 })
assert(band.total == 2, "level band 10-20: " .. tostring(band.total))
local lower = M.Build(levelRecords, "", S, nil, {}, { maxLevel = 8 })
assert(lower.total == 1, "upper bound only: " .. tostring(lower.total))
local onlyDaily = M.Build(filterRecords, "", S, nil, {}, {
	questFilters = { groupNone = true, groupSmall = true, groupFellowship = true,
		typeNormal = true, typeTask = true, typeInstance = true, typeMission = true,
		typeSkirmish = true, typeFestival = true, typeEpic = true, typeCraft = true,
		typeClass = true, typeRace = true, typeOther = true, mDaily = true } })
assert(onlyDaily.total == 1, "daily merit: " .. tostring(onlyDaily.total))
assert(M.IsTaskBoard(filterRecords[4]) == true, "task-board detector")
local onlyTopic = M.Build(filterRecords, "", S, nil, {}, { questTopics = { task = true } })
assert(onlyTopic.total == 1, "task topic filter: " .. tostring(onlyTopic.total))
local onlyEvent = M.Build(filterRecords, "", S, nil, {}, { questTopics = { event = true } })
assert(onlyEvent.total == 0, "event topic filter")
local twoTopics = M.Build(filterRecords, "", S, nil, {}, { questTopics = { task = true, epic = true } })
assert(twoTopics.total == 2, "multi-select topics: " .. tostring(twoTopics.total))
-- A running entry is started, not "not started", and the status filters separate them.
local stateRecords = {
	{ id = "70000021", name = "laeuft", p = { { k = "region:Eriador", n = "Eriador" } } },
	{ id = "70000022", name = "offen", p = { { k = "region:Eriador", n = "Eriador" } } },
}
local underway = { ["70000021"] = true }
assert(M.Build(stateRecords, "", S, {}, {}, { filter = "running", running = underway }).total == 1,
	"running shows exactly the started entry")
assert(M.Build(stateRecords, "", S, {}, {}, { filter = "open", running = underway }).total == 1,
	"not started excludes the running entry")
assert(M.Build(stateRecords, "", S, {}, {}, { filter = "done", running = underway }).total == 0,
	"done shows nothing unchecked")
local done = M.Build(quests, "", S, completed, {}, { filter = "done" })
assert(done.total == 1, "done shows exactly the finished entry, got " .. done.total)
-- A replaced duplicate leaves the tree; an old completion counts for the new id.
local mini = {
	{ id = "70000001", name = "Doppelt", p = { { k = "region:Eriador", n = "Eriador" } }, replaced_by = "70000002" },
	{ id = "70000002", name = "Doppelt", p = { { k = "region:Eriador", n = "Eriador" } } },
}
local miniAll = M.Build(mini, "", S, { ["70000001"] = true }, {}, {})
assert(miniAll.total == 1, "old duplicate leaves the tree")
assert(miniAll.done == 1, "old progress counts for the replacement")
local miniDone = M.Build(mini, "", S, { ["70000001"] = true }, {}, { filter = "done" })
assert(miniDone.total == 1, "done shows the replacement once")
-- Area search: the area name finds its entries.
local area = M.Build(quests, "Breeland", S, nil, {}, {})
local byName = M.Build(quests, "Abgetragen", S, nil, {}, {})
assert(area.total > 400, "area name finds the area's entries: " .. area.total)
assert(byName.total >= 2 and byName.total < 20, "a quest name still finds the quest")
-- Level range on areas, ~ on scaling ones.
local function find(node, name)
	for _, c in ipairs(node.order) do
		if c.name == name then return c end
		local hit = find(c, name); if hit then return hit end
	end
end
local bree = find(all, "Breeland")
assert(bree and bree.range and string.find(bree.range, "-"), "Breeland has a range: " .. tostring(bree and bree.range))
local scaling
for _, r in ipairs(quests) do if r.ls == 1 and r.l == 1 then scaling = r break end end
assert(M.LevelText(scaling) == "~", "scaling level reads ~")
-- Details: giver, requirement state, steps hidden by default.
local text = M.Detail(sample, S, {}, { completed = completed, byId = all.byId, level = 150 })
assert(string.find(text, S.requirements, 1, true), "requirements block")
assert(string.find(text, "(" .. S.reqdone .. ")", 1, true), "requirement state shown")
if sample.s and #sample.s > 0 then
	assert(not string.find(text, S.step .. " ", 1, true), "steps hidden by default")
	local open = M.Detail(sample, S, {}, { completed = completed, byId = all.byId, showSteps = true })
	assert(string.find(open, S.step .. " ", 1, true), "steps on request")
end
-- Counters from the import, matched by objective and condition number.
local running = MagicQuestLog.Characters.Running({ ["70000CFB"] = "1:0:1:1;2:0:0:44" })
local deed
for _, r in ipairs(deeds) do if r.id == "70000CFB" then deed = r end end
local deedText = M.Detail(deed, S, {}, { running = running["70000CFB"], deed = true, showSteps = true })
assert(not string.find(M.Detail(deed, S, {}, { deed = true }), "[44/75", 1, true), "deed objectives hidden until asked")
assert(string.find(deedText, "[44/75", 1, true), "counter 44/75 in the deed text")
-- Facts and chain from the game data.
local chained, daily, deedLp
for _, r in ipairs(quests) do
	if not chained and r.nq ~= nil and byId[r.nq] ~= nil then chained = r end
	if not daily and r.dy == 1 then daily = r end
end
for _, r in ipairs(deeds) do if not deedLp and r.lp ~= nil then deedLp = r end end
local chainText = M.Detail(chained, S, {}, { byId = all.byId })
assert(string.find(chainText, S.chain, 1, true) and string.find(chainText, S.after .. ": ", 1, true), "quest chain shown")
local nextRecord = byId[chained.nq]
local found = false
for _, id in ipairs(nextRecord.pq or {}) do if id == chained.id then found = true end end
assert(found, "next quest names this one as previous")
assert(string.find(M.Detail(daily, S, {}, {}), S.daily, 1, true), "daily shown")
assert(string.find(M.Detail(deedLp, S, {}, { deed = true }), string.format(S.lp, deedLp.lp), 1, true), "LOTRO points shown")
-- Three tree levels; nothing deeper, and deeper path parts stay list sections.
for _, region in ipairs(all.order) do
	for _, area in ipairs(region.order) do
		for _, group in ipairs(area.order) do
			assert(#group.order == 0, "no fourth tree level under " .. group.name)
		end
	end
end
local morgul = find(all, "Imlad Morgul")
local cirith = nil
for _, child in ipairs(morgul.order) do
	if child.name == "Cirith Ungol" then cirith = child end
end
assert(cirith ~= nil, "Cirith Ungol is a third-level node")
local sections = {}
for _, r in ipairs(morgul.items) do sections[r.section] = r.sectionKind end
for _, child in ipairs(morgul.order) do
	for _, r in ipairs(child.items) do sections[r.section] = r.sectionKind end
end
assert(sections[""] ~= nil, "direct entries carry no section")
for name in pairs(sections) do assert(not string.find(name, "Imlad Morgul:", 1, true), "area prefix left in " .. name) end
-- Requirements outside the catalogue are left out; text slips are fixed.
local unknown
for _, r in ipairs(quests) do
	for _, id in ipairs(r.v or {}) do if byId[id] == nil then unknown = r end end
	if unknown then break end
end
local reqText = M.Detail(unknown, S, {}, { byId = all.byId })
assert(not string.find(reqText, "7%x%x%x%x%x%x%x"), "no raw id for a requirement outside the catalogue")
for _, r in ipairs(quests) do
	assert(not string.find(r.name, ":-", 1, true), "':-' left in " .. r.name)
end
-- Area summary.
local barghest
for _, r in ipairs(deeds) do if r.id == "70005BD2" then barghest = r end end
assert(barghest and barghest.h and #barghest.h > 0, "Barghest has hunting hints")
assert(#(barghest.t or {}) == 0, "enemy hints are not exact objectives")
for _, p in ipairs(barghest.h) do
	assert(p.source == "dat-enemy-base-world" and p.species == 57 and p.territory == 1879049792 and p.did, "hint provenance")
end
assert(not string.find(M.Detail(barghest, S, {}, { deed = true }), S.huntinghint, 1, true), "hunting hints hidden by default")
assert(string.find(M.Detail(barghest, S, {}, { deed = true, showSteps = true }), S.huntinghint, 1, true), "hunting hints labelled when disclosed")
-- Rewards from the game's own reward table: visible without disclosing objectives.
local advanced
for _, r in ipairs(deeds) do if r.id == "70005BD3" then advanced = r end end
assert(advanced and advanced.rw and #advanced.rw > 0, "advanced slayer deed carries rewards")
local rewardText = M.Detail(advanced, S, {}, { deed = true })
assert(string.find(rewardText, S.rewards, 1, true), "rewards block shown")
assert(string.find(rewardText, "Entschlossenheit", 1, true), "virtue named")
assert(not string.find(rewardText, S.step .. " ", 1, true), "objectives still hidden")
local sample = M.Detail({ id = "70000000", name = "Probe",
	rw = { { "i", "Zeichen", 2, 1, 30, 1 }, { "c", "Klinge", 4, 9, 1, 1 },
		{ "t", "Warg-Jäger" }, { "v", "Eifer" }, { "tr", "Aufwärtshaken" }, { "e", "Erster Zwergentanz" } } },
	S, {}, {})
for _, wanted in ipairs({ "30 × Zeichen", S.choice .. ": Klinge", S.rewardtitle .. ": Warg-Jäger",
	S.virtue .. ": Eifer", S.trait .. ": Aufwärtshaken", S.emote .. ": Erster Zwergentanz" }) do
	assert(string.find(sample, wanted, 1, true), "reward line missing: " .. wanted)
end
-- Deed facets come from ty and cl; the old path kinds table is ignored.
local drecs = {
	{ id = "70003001", name = "class hunter", ty = "class", cl = "Hunter", l = "10" },
	{ id = "70003002", name = "class burglar", ty = "class", cl = "Burglar", l = "10" },
	{ id = "70003003", name = "slayer", ty = "slayer", cl = nil, l = "10" },
}
local function dfilter(types, classes, rewards, kinds)
	return M.Build(drecs, "", S, nil, {}, { kind = "deeds",
		deedFilters = { types = types or {}, classes = classes or {}, rewards = rewards or {}, kinds = kinds } }).total
end
assert(dfilter({ ["class"] = true }) == 2, "deed type filter")
assert(dfilter({ ["class"] = true }, { Hunter = true }) == 1, "class facet ANDs the selected type")
assert(dfilter({ slayer = true, ["class"] = true }) == 3, "selected deed types ORed")
assert(dfilter({ slayer = true }, { Burglar = true }) == 0, "class facet excludes deeds without that class")
assert(dfilter(nil, nil, nil, { ["category:9"] = true }) == 3, "old kinds table is not a filter")
-- 0.8.2: one combined facet pass returns exactly the separate single-facet counts.
local function sameFacetCounts(left, right, label)
	local seen = {};
	for key, value in pairs(left) do
		assert(right[key] == value, label .. " " .. tostring(key) .. ": " .. tostring(value)
			.. " vs " .. tostring(right[key]));
		seen[key] = true;
	end
	for key, value in pairs(right) do
		assert(left[key] == value, label .. " " .. tostring(key) .. ": " .. tostring(value)
			.. " vs " .. tostring(left[key]));
	end
end
local function checkCombinedFacets(types, classes, rewards)
	local filters = { types = types or {}, classes = classes or {}, rewards = rewards or {} };
	local typeCounts, classCounts = {}, {};
	M.Build(drecs, "", S, nil, {}, { kind = "deeds", deedFilters = filters,
		facets = { { skip = "types", field = "ty", counts = typeCounts },
			{ skip = "classes", field = "cl", counts = classCounts } } });
	local singleType, singleClass = {}, {};
	M.Build(drecs, "", S, nil, {}, { kind = "deeds", deedFilters = filters,
		facet = { skip = "types", field = "ty", counts = singleType } });
	M.Build(drecs, "", S, nil, {}, { kind = "deeds", deedFilters = filters,
		facet = { skip = "classes", field = "cl", counts = singleClass } });
	sameFacetCounts(typeCounts, singleType, "deed type facet");
	sameFacetCounts(classCounts, singleClass, "deed class facet");
end
checkCombinedFacets({}, {});
checkCombinedFacets({ ["class"] = true }, {});
checkCombinedFacets({}, { Hunter = true });
checkCombinedFacets({ ["class"] = true }, { Hunter = true });
local probeTypes, probeClasses = {}, {};
M.Build(drecs, "", S, nil, {}, { kind = "deeds",
	deedFilters = { types = {}, classes = { Hunter = true }, rewards = {} },
	facets = { { skip = "types", field = "ty", counts = probeTypes },
		{ skip = "classes", field = "cl", counts = probeClasses } } });
assert(probeTypes["class"] == 1 and probeTypes["slayer"] == nil, "class selection narrows type counts");
assert(probeClasses.Hunter == 1 and probeClasses.Burglar == 1, "own class group is skipped");
assert(M.Normalize("Kêr Izel") == "ker izel" and M.Normalize("ÄÖÜßéèêëîïíìçœæñ") == "aousseeeeiiiicoeaen",
	"single-pass accent folding keeps search normalization exact")
-- New detail fields come from the explicit structure keys.
local anchor = M.Parts({ id = "700001DA", name = "Die Klingenkunde", l = 44, ml = 39,
	ty = "class", cl = "Lore-master", dt = 9, dg = 7 }, S, {})
assert(anchor.minLevel == 39 and anchor.deedTypeText == S.deedTypeNames["class"]
	and anchor.classText == S.classNames["Lore-master"] and anchor.deedTabText == S.deedTabs[9]
	and anchor.deedGroupText == nil, "deed detail parts")
local summary = M.NodeSummary(bree, S, completed, 150, {})
assert(string.find(summary, S.available .. ":", 1, true), "summary lists available")
-- Schema 2: hidden area keys are dropped, aliases resolve, and colon/multi-zone
-- keys follow the parent table rather than a naive colon split.
local miniParents = {
	["zone:Zone"] = "region:R", ["area:Zone:A"] = "zone:Zone", ["zone:Other"] = "region:R",
	["area:Other:A"] = "zone:Other",
	["zone:Tales of Yore: Azanulbizar"] = "region:R",
	["area:Tales of Yore: Azanulbizar:Sub"] = "zone:Tales of Yore: Azanulbizar",
};
local miniLabels = {};
for key in pairs(miniParents) do miniLabels[key] = key; end
miniLabels["region:R"] = "R"; miniLabels["zone:Zone"] = "Zone"; miniLabels["area:Zone:A"] = "A";
miniLabels["zone:Other"] = "Other"; miniLabels["area:Other:A"] = "A";
miniLabels["zone:Tales of Yore: Azanulbizar"] = "Tales";
miniLabels["area:Tales of Yore: Azanulbizar:Sub"] = "Sub";
local miniStructure = { parents = miniParents, labels = { en = miniLabels, de = miniLabels, fr = miniLabels },
	hidden = { ["area:Zone:Test"] = true },
	aliases = { ["area:Old:A"] = "area:Zone:A" } };
local miniRecords = {
	{ id = "70004001", name = "hidden area", l = "10", ty = "explorer",
		p = { { k = "region:R", n = "R" }, { k = "zone:Zone", n = "Zone" } },
		rg = { "region:R" }, zn = { "zone:Zone" }, ar = { "area:Zone:Test" } },
	{ id = "70004002", name = "old alias", l = "10", ty = "explorer",
		p = { { k = "region:R", n = "R" }, { k = "zone:Zone", n = "Zone" } },
		rg = { "region:R" }, zn = { "zone:Zone" }, ar = { "area:Old:A" } },
	{ id = "70004003", name = "colon zone", l = "10", ty = "explorer",
		p = { { k = "region:R", n = "R" }, { k = "zone:Tales of Yore: Azanulbizar", n = "Tales" } },
		rg = { "region:R" }, zn = { "zone:Tales of Yore: Azanulbizar" },
		ar = { "area:Tales of Yore: Azanulbizar:Sub" } },
};
local miniRoot = M.Build(miniRecords, "", S, {}, {}, { kind = "deeds", structure = miniStructure });
local zoneZone = miniRoot.children["region:R"].children["zone:Zone"];
assert(zoneZone.children["area:Zone:Test"] == nil, "hidden area node must not be built");
local fallbackFound = false;
for _, record in ipairs(zoneZone.items or {}) do if record.id == "70004001" then fallbackFound = true; end end
assert(fallbackFound, "hidden-area entry sits directly in its zone");
local aliasNode = zoneZone.children["area:Zone:A"];
assert(aliasNode ~= nil and aliasNode.items[1].id == "70004002", "old area key resolved through aliases");
local colonZone = miniRoot.children["region:R"].children["zone:Tales of Yore: Azanulbizar"];
assert(colonZone ~= nil and colonZone.children["area:Tales of Yore: Azanulbizar:Sub"] ~= nil,
	"zone and area key containing a colon stays intact");
assert(M.CanonicalPlaceKey("area:Old:A", miniStructure.aliases) == "area:Zone:A", "canonical key helper")
-- 0.8.3: a geographic facet scope counts only rows the tree puts in that place;
-- epic rows live in the epic story branch even when they name the zone.
local scopeRecords = {
	{ id = "70004101", name = "geo", l = "10", ty = "explorer",
		p = { { k = "region:R", n = "R" }, { k = "zone:Zone", n = "Zone" } },
		rg = { "region:R" }, zn = { "zone:Zone" }, ar = {} },
	{ id = "70004102", name = "epic in zone", l = "10", ty = "slayer",
		p = { { k = "theme:epic", n = "@themeEpic" }, { k = "volume:I", n = "Band I" } },
		rg = { "region:R" }, zn = { "zone:Zone" }, ar = {} },
};
local scopeRoot = M.Build(scopeRecords, "", S, nil, {}, { kind = "deeds", structure = miniStructure,
	capture = true, navigation = true });
assert(scopeRoot.children["theme:epic"] ~= nil, "epic branch built");
local zoneItems = scopeRoot.children["region:R"].children["zone:Zone"].items;
assert(#zoneItems == 1 and zoneItems[1].id == "70004101", "tree zone keeps only geographic row");
local zoneFacet, regionFacet = {}, {};
M.Build(scopeRecords, "", S, nil, {}, { kind = "deeds", structure = miniStructure,
	facet = { skip = "types", field = "ty", counts = zoneFacet, scopeKey = "zone:Zone" } });
M.Build(scopeRecords, "", S, nil, {}, { kind = "deeds", structure = miniStructure,
	facet = { skip = "types", field = "ty", counts = regionFacet, scopeKey = "region:R" } });
assert(zoneFacet.explorer == 1 and zoneFacet.slayer == nil, "zone facet excludes epic row: "
	.. tostring(zoneFacet.explorer) .. "/" .. tostring(zoneFacet.slayer));
assert(regionFacet.explorer == 1 and regionFacet.slayer == nil, "region facet excludes epic row");
print("PASS: schema 2 hidden/alias/colon keys in Model.Build")
print("PASS: filter (" .. avail.total .. " available of " .. all.total .. "), area search, level range "
	.. bree.range .. ", requirements, spoiler-free details, counter 44/75, chain, daily, LOTRO points, three tree levels with list sections, unknown requirements left out, area summary")
''')
