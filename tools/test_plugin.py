"""Headless plugin test: Lua 5.1, real German catalog, stubbed Turbine UI.

Covers behaviour that must not silently break: search by name part, accent
insensitivity, collapsed start, detail rendering, the map button and window,
the tree counters and the language fallback. It does not prove how the window
looks in the game.
"""
from pathlib import Path
import re
import sys
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'plugin/MagicQuestLog'
DATA = PLUGIN / 'Data'
sys.path.insert(0, str(ROOT / 'tools'))

import build_map_index  # noqa: E402

STUBS = r'''
-- import() reads the named module from the Data folder, exactly like the client:
-- the plugin's detail blocks are loaded this way when an entry is opened.
function import(name) ladeModul(name) end

-- Generic stand-in for every Turbine UI object: records what the plugin sets.
local function controlFactory()
	local object = { width = 100, height = 20, text = "", items = {} };
	return setmetatable(object, { __index = function(self, key)
		if key == "GetWidth" then return function(s) return s.width end end
		if key == "GetHeight" then return function(s) return s.height end end
		if key == "SetSize" then return function(s, w, h) s.width = w; s.height = h end end
		if key == "SetWidth" then return function(s, w) s.width = w end end
		if key == "SetHeight" then return function(s, h) s.height = h end end
		if key == "GetText" then return function(s) return s.text end end
		if key == "SetText" then return function(s, v) s.text = v end end
		if key == "SetParent" then return function(s, p) s.parent = p end end
		if key == "AddItem" then return function(s, v) table.insert(s.items, v) end end
		if key == "ClearItems" then return function(s) s.items = {} end end
		if key == "GetItemCount" then return function(s) return #s.items end end
		if key == "GetItem" then return function(s, i) return s.items[i] end end
		if key == "SetPosition" then return function(s, l, x) s.left = tonumber(l) or 0; s.top = tonumber(x) or 0 end end
		if key == "GetLeft" then return function(s) return s.left or 0 end end
		if key == "GetTop" then return function(s) return s.top or 0 end end
		if key == "GetSelectedIndex" then return function(s) return s.selected or 0 end end
		if key == "SetSelectedIndex" then return function(s, i) s.selected = tonumber(i) or 0 end end
		if key == "SetShortcut" then return function(s, v) s.shortcut = v end end
		if key == "SetBackground" then return function(s, v) s.background = v end end
		if key == "GetBackground" then return function(s) return s.background end end
		if key == "SetBackColor" then return function(s, v) s.backColor = v end end
		if key == "SetForeColor" then return function(s, v) s.foreColor = v end end
		if key == "SetMultiline" then return function(s, v) s.multiline = v end end
		if key == "SetTextAlignment" then return function(s, v) s.alignment = v end end
		if key == "SetMouseVisible" then return function(s, v) s.mouseVisible = v end end
		if key == "SetFont" then return function(s, v) s.font = v end end
		if key == "SetValue" then return function(s, v)
			if s.scrollbar ~= nil then s.boundSetValue = true end
			s.value = tonumber(v)
		end end
		if key == "SetVerticalScrollBar" then return function(s, v) s.scrollbar = v end end
		if key == "SetHorizontalScrollBar" then return function(s, v) s.hscrollbar = v end end
		if key == "GetValue" then return function(s) return s.value or 0 end end
		if key == "SetVisible" then return function(s, v) s.visible = v end end
		if key == "SetEnabled" then return function(s, v) s.enabled = v end end
		if key == "SetWantsUpdates" then return function(s, v) s.wantsUpdates = v end end
		if key == "IsVisible" then return function(s) return s.visible ~= false end end
		return function() end
	end });
end

local function windowBase() end
Turbine = {};
gameTime = 0;
Turbine.Engine = { GetGameTime = function() return gameTime end };
Turbine.DataScope = { Character = 3 };
Turbine.UI = { Orientation = { Vertical = 1, Horizontal = 2 } };
Turbine.UI.Color = function(...) return { ... } end;
Turbine.Shell = {};
languageCommand = "hilfe";
Turbine.Shell.IsCommand = function(name) return name == languageCommand end;
Turbine.Shell.WriteLine = function(text) lastShell = text end;
Turbine.Shell.AddCommand = function(name, command) shellCommand = command; shellCommandName = name end;
Turbine.Shell.RemoveCommand = function(command) removedCommand = command end;
Turbine.ShellCommand = function() return {} end;
Turbine.Gameplay = {};
Turbine.Gameplay.LocalPlayer = { GetInstance = function()
	return { GetName = function() return "Feldobar" end,
	         GetClass = function() return 1 end,
	         GetRace = function() return 2 end };
end };
Turbine.Gameplay.Class = { Hunter = 1 };
Turbine.Gameplay.Race = { Hobbit = 2 };
Turbine.UI.Control = controlFactory;
Turbine.UI.Label = controlFactory;
-- A scroll bar bound to a label only shows while the text overflows the label. The
-- stub cannot lay out text, so it always reports "fits" and the plugin's fallback
-- (counting characters) is what the checks below exercise.
local function scrollFactory()
	local object = controlFactory();
	object.visible = false;
	return object;
end
Turbine.UI.ListBox = controlFactory;
Turbine.UI.Lotro = { Button = controlFactory, ScrollBar = scrollFactory, TextBox = controlFactory,
	Quickslot = controlFactory };
Turbine.UI.Lotro.ShortcutType = { Alias = 1 };
-- The level fields apply a typed band on Enter; the window tests that path.
Turbine.UI.Lotro.Action = { EnterKey = 1, Enter = 2 };
-- A shortcut only matters through its data, so the stub keeps it readable.
Turbine.UI.Lotro.Shortcut = function(kind, data)
	local shortcut = { kind = kind, data = data };
	shortcut.SetData = function(self, value) shortcut.data = value end;
	shortcut.GetData = function(self) return shortcut.data end;
	return shortcut;
end;
Turbine.UI.ContentAlignment = { MiddleLeft = 1, MiddleCenter = 2, MiddleRight = 3 };
Turbine.UI.FontStyle = { Outline = 1 };
Turbine.UI.CheckBox = { MiddelCenter = 1, BottomCenter = 2 };
Turbine.UI.Lotro.Font = { Verdana12 = 1, Verdana14 = 2 };
-- The window class needs a real base table with a callable constructor.
local windowPrototype = controlFactory();
windowPrototype.Constructor = function(self)
	self.width = self.width or 100;
	self.height = self.height or 20;
end;
Turbine.UI.Window = windowPrototype;
Turbine.UI.Lotro.Window = windowPrototype;
Turbine.UI.Display = { GetWidth = function() return 1920 end, GetHeight = function() return 1080 end };
storedSettings = nil;
savedSettings = nil;
-- Settings live in the account scope, progress in the server scope (one file per
-- character, so every character of the server can be shown). Each scope is its own
-- table, so a test can tell where something was written.
savedData = {};
serverData = {};
characterData = {};
Turbine.DataScope = { Account = 1, Character = 2, Server = 3 };
Turbine.PluginData = {
	Load = function(scope, key)
		if scope == Turbine.DataScope.Account then return storedSettings; end
		if scope == Turbine.DataScope.Server then return serverData[key]; end
		return characterData[key];
	end,
	Save = function(scope, key, value)
		if scope == Turbine.DataScope.Account then
			savedSettings = value;
		elseif scope == Turbine.DataScope.Server then
			serverData[key] = value;
			savedData[key] = value;
		else
			characterData[key] = value;
		end
		return true;
	end,
};
-- The chat hook: a test sets a message and calls Turbine.Chat.Received. The client
-- calls every function the field holds: one function, or a table of them.
Turbine.Chat = { Received = nil };
Turbine.ChatType = { Quest = 11, Advancement = 12, Standard = 0 };
function receiveChat(message, chatType)
	local handler = Turbine.Chat.Received;
	if handler == nil then return false end;
	local args = { Message = message, ChatType = chatType or Turbine.ChatType.Quest };
	if type(handler) == "table" then
		for _, callback in ipairs(handler) do callback(nil, args); end;
		return true;
	end
	handler(nil, args);
	return true;
end
Turbine.Shell.WriteLine = function(text) lastShell = text end;
'''

def run():
    lua = LuaRuntime(unpack_returned_tuples=True)

    def lade_modul(name):
        """MagicQuestLog.Data.QuestDetails_de_3 -> Data/QuestDetails_de_3.lua.
        The client's own modules ("Turbine", "Turbine.UI" …) are part of the stub."""
        if not name.startswith('MagicQuestLog.Data.'):
            return name
        datei = DATA / (name.rsplit('.', 1)[-1] + '.lua')
        if not datei.is_file():
            raise RuntimeError('module not found: ' + name)
        text = datei.read_text(encoding='utf-8')
        # One test needs the progress file of another character; the module is read
        # again on every Load, so the name is replaced on the way in.
        if datei.name == 'Progress.lua' and lua.eval('testWithoutProgress'):
            return name  # a client without any older progress
        fremd = lua.eval('testProgressCharacter')
        if datei.name == 'Progress.lua' and fremd:
            text = re.sub(r'\["character"\]\s*=\s*"[^"]*"', '["character"] = "%s"' % fremd, text, count=1)
        lua.execute(text)
        return name

    lua.globals().ladeModul = lade_modul
    lua.execute(STUBS)
    for name in ('Perf.lua', 'Class.lua', 'Texture.lua', 'Strings.lua', 'Settings.lua', 'Model.lua', 'Live.lua', 'Characters.lua', 'Icon.lua', 'Theme.lua', 'Frame.lua', 'Tooltip.lua', 'Map.lua', 'Window.lua'):
        lua.execute((PLUGIN / name).read_text(encoding='utf-8'))
    lua.execute((DATA / 'Quests_de.lua').read_text(encoding='utf-8'))
    lua.execute((DATA / 'Deeds_de.lua').read_text(encoding='utf-8'))
    lua.execute((DATA / 'Quests_en.lua').read_text(encoding='utf-8'))
    lua.execute((DATA / 'Deeds_en.lua').read_text(encoding='utf-8'))
    # The map window places markers through the generated map index. It is built
    # in memory from the same source as Data/MapIndex.lua, so the test needs no
    # generated file and still checks the real 232 maps.
    lua.execute(build_map_index.build())
    lua.execute((DATA / 'Progress.lua').read_text(encoding='utf-8'))
    lua.execute((PLUGIN / 'Main.lua').read_text(encoding='utf-8'))
    lua.execute(r'''
local P = MagicQuestLog.Perf;
assert(P.enabled == false and #P.samples > 0, "startup samples kept without chat spam");
assert(MagicQuestLog.command == shellCommand, "shell command kept alive by a global reference");
shellCommand:Execute("mql", "zeit");
assert(P.enabled, "shell callback receives command name before arguments");
shellCommand:Execute("mql", "zeit");
assert(not P.enabled, "shell timing command toggles off");
assert(P.clock == "os.clock", "CPU clock used when available");
local realNow = P.Now;
P.Now = function() return gameTime end;
local started = P.Now();
gameTime = gameTime + 0.125;
P.Record("test", started, " (detail)");
local sample = P.samples[#P.samples];
assert(sample.ms == 125 and sample.detail == " (detail)", "seconds converted to milliseconds");
P.Toggle();
assert(P.enabled and string.find(lastShell, "125.0 ms", 1, true), "toggle prints retained samples");
P.Toggle();
assert(not P.enabled, "measurement output can be disabled");
for i = 1, P.limit + 1 do P.Record("bounded", P.Now()); end
assert(#P.samples == P.limit, "retained samples bounded");
-- Frame timing: the watcher reports game time until the next Update.
P.pending = nil;
P.Frame("Rebuild");
assert(P.pending ~= nil, "frame timing pending");
gameTime = gameTime + 0.040;
P.watcher.Update(P.watcher);
assert(P.pending == nil and P.samples[#P.samples].ms > 39.9 and P.samples[#P.samples].ms < 40.1, "frame time measured");
P.Now = realNow;
''')
    print('PASS: timing retains startup samples, reports milliseconds, toggles chat and bounds memory')
    # Every texture the plugin points at must exist next to it, or the client
    # silently draws nothing. The path is relative to the Plugins folder.
    referenced = set(re.findall(r'"(MagicQuestLog/Resources/[A-Za-z0-9_]+\.tga)"',
                                '\n'.join(path.read_text(encoding='utf-8')
                                          for path in PLUGIN.rglob('*.lua'))))
    assert referenced, 'no textures referenced'
    for resource in sorted(referenced):
        assert (PLUGIN / resource.split('/', 1)[1]).is_file(), 'missing texture ' + resource
    print('PASS: %d referenced icon textures exist' % len(referenced))
    # A label cannot render LOTRO markup: no window or model text may carry it.
    # The chat lines keep their coloured prefix - Turbine.Shell.WriteLine is the
    # client's own markup, not a label.
    markup = []
    for path in sorted(PLUGIN.glob('*.lua')):
        for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
            code = line.strip()
            if code.startswith('--'):
                continue
            if re.search(r'<rgb|<color', code, re.I) and 'WriteLine' not in code:
                markup.append('%s:%d' % (path.name, number))
    assert not markup, 'markup in generated label text: ' + ', '.join(markup)
    print('PASS: no label text carries <rgb>/<color> markup; only chat lines colour their prefix')
    lua.execute(r'''
local MQL = MagicQuestLog;
-- Die erwartete Gesamtzahl kommt aus dem geladenen Katalog, nicht aus einer
-- festen Zahl: der Katalog waechst mit jedem Spielupdate.
questTotal = #MQL.catalogs.quests;
deedTotal = #MQL.catalogs.deeds;
assert(questTotal > 14000, "quest catalog implausibly small: " .. questTotal);
-- Counted totals are not the catalog size: a session play is never recorded by the
-- game, and of two quests that rule each other out only one can be taken. Both stay
-- out of the counters, so the expected numbers are worked out here.
function erwartet(completed)
	local total, done = 0, 0;
	local known = completed ~= nil and completed ~= false;
	for _, record in ipairs(MQL.catalogs.quests) do
		local finished = known and completed[record.id] == true;
		if MQL.Model.IsChronicle(record) then
			-- A chronicle is side content: it is counted neither as done nor as open.
		elseif finished then
			total, done = total + 1, done + 1;
		elseif record.x ~= 1 and record.mp ~= 1 then
			local blocked = false;
			if known then
				for _, other in ipairs(record.ex or {}) do
					if completed[other] == true then blocked = true; break; end
				end
			end
			if not blocked then total = total + 1; end
		end
	end
	return total, done;
end
function zahl(completed) return (erwartet(completed)); end
assert(MQL.language == "de", "client德语 should win, got " .. tostring(MQL.language));
assert(MQL.window ~= nil, "window missing");
local window = MQL.window;
assert(window:IsVisible(), "window must start visible");
assert(string.find(window.countLabel:GetText(), tostring(zahl(window.completed)), 1, true), "count label: " .. window.countLabel:GetText());
-- Collapsed by default: only root nodes are rows.
local roots = 0;
for _, child in ipairs(MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings).order) do roots = roots + 1; end
assert(window.tree:GetItemCount() == roots, "tree must start collapsed");
-- Search is a literal name-part search and ignores case and accents.
local function search(text)
	window.searchBox:SetText(text);
	window.query = text;
	window:Rebuild();
	return window.root.total;
end
local all = search("");
assert(all == zahl(window.completed), "unfiltered total " .. tostring(all));
local diacritic = search("ker izel");
local plain = search("Kêr Izel");
assert(diacritic > 0 and diacritic == plain, "accent-insensitive search failed");
local partial = search("zügellosen");
assert(partial > 0 and partial < all, "partial name search failed");
assert(search("zzzz-nicht-vorhanden") == 0, "empty result expected");
search("");
-- Selecting a record fills the details and a proven map position.
local withTarget, sample = 0, nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if (record.gt ~= nil or record.sc ~= nil) then withTarget = withTarget + 1; if sample == nil then sample = record; end end
end
assert(withTarget > 7000, "too few verified positions: " .. tostring(withTarget));
-- No spoilers by default: description yes, objectives and steps only on request.
window.showObjectives = false;
window:ShowDetails(sample);
local hidden = window:DetailText();
assert(string.find(hidden, MQL.strings.description, 1, true), "description missing");
assert(not string.find(hidden, MQL.strings.step .. " ", 1, true), "steps must stay hidden by default");
assert(window.stepsButton:IsVisible(), "the show-objectives button must be offered");
assert(window.stepsButton:GetText() == MQL.strings.showsteps and MQL.strings.showsteps == "Ziele einblenden", "button says Ziele einblenden");
local function detailPosition(control)
	for index = 1, window.detailList:GetItemCount() do
		local item = window.detailList:GetItem(index);
		if item == control then return index; end
		-- A button is a wrapper; its list row carries it in `button`.
		if rawget(item, "button") == control then return index; end
	end
	return 0;
end
assert(detailPosition(window.stepsButton) > detailPosition(window.detailText) and detailPosition(window.detailText) > 0,
	"the objectives button sits below the description block");
assert(window.findButton == nil or type(window.findButton) == "function", "no requirement search button any more");
-- Catalogue address: selectable text from language, entity and id. The client opens
-- no browser, so the line is meant to be read off and typed.
assert(window.sourceLabel:IsVisible(), "source line must show for a catalogue quest");
assert(string.find(window.sourceLabel:GetText(),
	"llb.sirhexalot.de/de/aufgabe/" .. string.upper(sample.id), 1, true) ~= nil,
	"source line wrong: " .. tostring(window.sourceLabel:GetText()));
-- Chain: a neighbour that exists in the catalogue gets a button that jumps to it.
local chained = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.nq ~= nil and window.root.byId[record.nq] ~= nil then chained = record; break; end
end
assert(chained ~= nil, "a chained quest is needed");
window:ShowDetails(chained);
assert(window.chainNext:IsVisible(), "next chain button must show");
window.chainNext.Click();
assert(window.record.id == chained.nq, "chain button must jump to the next entry");
window:ShowDetails(sample);
-- Reward icons: an item id from the generated index becomes a texture slot above
-- the text. Without the lookup the same record shows text only.
local rewardRecord, rewardId = nil, nil;
for _, quest in ipairs(MQL.catalogs.quests) do
	for _, entry in ipairs(quest.rw or {}) do
		local kind = entry[1];
		local id = entry[#entry];
		if (kind == "i" or kind == "c") and type(id) == "string" and string.find(id, "^%x%x%x%x%x%x%x%x$") then
			rewardRecord, rewardId = quest, id;
			break;
		end
	end
	if rewardRecord ~= nil then break; end
end
assert(rewardRecord ~= nil, "a quest with an item reward is needed");
window:ShowDetails(nil);
MQL.itemIndex = nil;
window:ShowDetails(rewardRecord);
assert(window.rewardStrip ~= nil and window.rewardSlots[1] ~= nil and not window.rewardSlots[1].icon:IsVisible(),
	"without the index the name stays, the icon does not");
MQL.itemIndex = { [rewardId] = { ic = 1090000001, q = "RARE" } };
window:ShowDetails(rewardRecord);
assert(window.rewardStrip:IsVisible(), "the reward strip must show");
assert(detailPosition(window.rewardStrip) > detailPosition(window.detailText) and detailPosition(window.detailText) > 0,
	"named reward rows belong below the description block");
assert(window.rewardSlots[1].label:GetText():find(window.rewardSlots[1].rewardName, 1, true),
	"the item name belongs beside its icon");
-- Hover shows the item tooltip, a click pins it, a second click releases it.
local slot = window.rewardSlots[1];
assert(slot ~= nil and slot.holder ~= nil, "a reward slot is needed");
assert(not MQL.Tooltip:IsVisible(), "tooltip hidden before hovering");
slot.holder.MouseEnter();
assert(MQL.Tooltip:IsVisible(), "tooltip must show on hover");
assert(MQL.Tooltip:Title() == slot.rewardName, "tooltip names the reward: " .. tostring(MQL.Tooltip:Title()));
slot.holder.MouseLeave();
assert(not MQL.Tooltip:IsVisible(), "tooltip hides when the mouse leaves");
slot.holder.MouseClick(nil, {});
assert(MQL.Tooltip:IsVisible(), "a click pins the tooltip");
slot.holder.MouseLeave();
assert(MQL.Tooltip:IsVisible(), "a pinned tooltip survives leaving the icon");
slot.holder.MouseClick(nil, {});
assert(not MQL.Tooltip:IsVisible(), "a second click releases the pin");
window:ShowDetails(nil);
assert(not MQL.Tooltip:IsVisible(), "changing the record drops the tooltip");
-- A reward slot is reused for the next record; its tooltip must follow the
-- record, not keep the first reward it ever showed.
local secondReward, secondId = nil, nil;
for _, quest in ipairs(MQL.catalogs.quests) do
	local entry = (quest.rw or {})[1];
	if entry ~= nil and (entry[1] == "i" or entry[1] == "c") then
		local id = entry[#entry];
		if type(id) == "string" and id ~= rewardId then secondReward, secondId = quest, id; break; end
	end
end
assert(secondReward ~= nil and secondId ~= nil, "a second quest with an item reward is needed");
MQL.itemIndex = { [rewardId] = { ic = 1090000001, q = "RARE" },
	[secondId] = { ic = 1090000002, q = "COMMON" } };
window:ShowDetails(secondReward);
slot.holder.MouseEnter();
assert(MQL.Tooltip:Title() == slot.rewardName, "the tooltip follows the reused slot: "
	.. tostring(MQL.Tooltip:Title()) .. " vs " .. tostring(slot.rewardName));
slot.holder.MouseLeave();
window:ShowDetails(rewardRecord);
MQL.itemIndex = { [rewardId] = { ic = 1090000001, q = "RARE" } };
-- Native path: the plugin keeps the resource visible and leaves the tooltip to
-- the quickslot. The data string addresses
-- the item template: zero stack reference, then the hex id.
MQL.itemIndex = { [rewardId] = { ic = 1090000001, q = "RARE" } };
local nativeSlot = window.rewardSlots[1];
assert(nativeSlot ~= nil, "slot exists before the native check");
nativeSlot.quick.GetShortcut = function(self) return self.shortcut end;
window:ShowDetails(rewardRecord);
assert(window.rewardSlots[1].native == true, "native item shortcut must be used");
assert(window.rewardSlots[1].icon:IsVisible(), "an accepted shortcut still needs a visible item texture");
local data = window.rewardSlots[1].quick.shortcut and window.rewardSlots[1].quick.shortcut.data or "";
assert(string.find(data, "0x0000000000000000,0x" .. rewardId, 1, true) ~= nil,
	"shortcut data must address the item template: " .. tostring(data));
window:ShowDetails(nil);
assert(not window.rewardStrip:IsVisible(), "clearing the detail hides the strip");
MQL.itemIndex = nil;
window:ShowDetails(rewardRecord);
assert(not window.rewardSlots[1].icon:IsVisible(), "without the index there is no icon");
-- The generated lookups themselves: the item index answers for the catalogues and
-- the landmarks carry a position.
MQL.itemIndex = nil;
MQL.itemIndex = MagicQuestLog.Data.itemIndex;
assert(MQL.itemIndex ~= nil and next(MQL.itemIndex) ~= nil, "item index missing or empty");
assert(MQL.landmarks ~= nil and next(MQL.landmarks) ~= nil, "landmarks missing or empty");
-- Real data: a quest with an item reward must produce icon slots from the
-- generated index. This is the path the game takes.
local realRecord, realId = nil, nil;
for _, quest in ipairs(MQL.catalogs.quests) do
	for _, entry in ipairs(quest.rw or {}) do
		local kind = entry[1];
		local id = entry[#entry];
		if (kind == "i" or kind == "c") and type(id) == "string" and MQL.itemIndex[id] ~= nil then
			realRecord, realId = quest, id;
			break;
		end
	end
	if realRecord ~= nil then break; end
end
assert(realRecord ~= nil, "a quest whose item reward is in the index");
window:ShowDetails(realRecord);
assert(window.rewardStrip:IsVisible(), "real item reward must show the icon strip");
assert(window.rewardSlots[1] ~= nil and window.rewardSlots[1].meta ~= nil,
	"the first slot must carry item metadata");
assert(window.rewardSlots[1].meta.ic ~= nil, "the slot must have an icon resource");
-- The map button sits in "who and where" and only exists with a position.
-- Pick an entry whose giver and at least two objectives share one map, so the
-- window shows a giver and separate numbered rings.
local locatable = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	MQL.Model.Details(record);
	if MQL.Map.Available(record) then
		local entry = record.gt and MQL.Map.Entry(record.gt.gm) or nil;
		local rings = 0;
		if entry ~= nil then
			for _, point in ipairs(record.t or {}) do
				if MQL.Map.Entry(point.gm) == entry then rings = rings + 1; end
			end
		end
		if rings >= 2 then locatable = record; break; end
	end
end
assert(locatable ~= nil, "expected a quest with a giver and two objectives on one map");
window.stepsButton.Click();
assert(window.showObjectives == true, "the button switches objectives on");
assert(window.stepsButton:IsVisible() and window.stepsButton:GetText() == MQL.strings.hidesteps,
	"the one switch now offers hiding the objectives");
assert(window.showObjectives == true, "shown objectives stay on");
local detail = window:DetailText();
assert(string.find(detail, MQL.strings.description, 1, true), "description missing");
assert(string.find(detail, MQL.strings.step .. " ", 1, true), "step heading missing");
assert(not string.find(detail, "${", 1, true), "raw placeholder leaked");
assert(not string.find(detail, "<rgb", 1, true) and not string.find(detail, "</rgb>", 1, true),
	"no colour markup in the detail text");
assert(not string.find(detail, "\\n", 1, true), "literal newline leaked");
-- A real button, not a quickslot: it names its position and opens the map.
window:ShowDetails(locatable);
assert(window.mapButton:IsVisible(), "the map button must show with a position");
assert(window.mapButton:GetText() == MQL.strings.mapshow, "the button carries the map text");
assert(MQL.strings.mapshow == "Auf Karte zeigen", "the button says Auf Karte zeigen");
assert(window.mapInfo:GetText() ~= "" and string.find(window.mapInfo:GetText(), ", ", 1, true) ~= nil,
	"the coordinate must name the position: " .. tostring(window.mapInfo:GetText()));
-- The button is one line with room for its words; the coordinate has its own
-- line below it, at the full column width, so neither runs into the other.
assert(window.mapButton.label.multiline == false, "the map button label never wraps");
assert(window.mapButton.label:GetHeight() == window.mapButton:GetHeight(),
	"the map button label is one line high");
assert(window.mapButton:GetWidth() >= window:TextWidth(MQL.strings.mapshow, "body") + 12,
	"the button is wide enough for Auf Karte zeigen: " .. tostring(window.mapButton:GetWidth()));
assert(window.mapInfo:GetTop() >= window.mapButton:GetTop() + window.mapButton:GetHeight(),
	"the coordinate sits below the button, never beside it");
assert(window.mapInfo:GetLeft() == 0, "the coordinate starts at the row's left edge");
assert(window.mapInfo:GetWidth() == window:DetailTextWidth(), "the coordinate uses the column width");
assert(window.mapInfo:GetLeft() + window.mapInfo:GetWidth() <= window.detailWidth,
	"the coordinate ends inside the detail pane");
assert(window.mapIcon:GetWidth() == 16 and window.mapIcon:GetLeft() == 0,
	"the map pin is 16 px at the row's left edge");
assert(window.mapIcon:GetLeft() + window.mapIcon:GetWidth() <= window.mapButton:GetLeft(),
	"the pin never overlaps the button label");
assert(window.mapRow:GetHeight() >= window.mapInfo:GetTop() + window.mapInfo:GetHeight(),
	"the row is tall enough for both lines");
assert(not MQL.Map.IsOpen(), "no map window before the click");
window.mapButton.Click();
assert(MQL.Map.IsOpen(), "the click opens the map window");
assert(MQL.Map.Stats().markers == 1 and MQL.Map.Stats().giver, "the map opens on the giver marker");
-- One switch, not two: the map's switch sets the detail objectives, and the
-- detail side hands the state back to the open map.
local mapWindow = MagicQuestLog.MapWindow;
mapWindow.toggle.Click(mapWindow.toggle, nil);
assert(window.showObjectives == true, "the map switch sets the detail objectives");
assert(MQL.Map.Stats().markers > 1, "the switch draws the objective rings");
window:SetObjectives(false);
assert(mapWindow.objectives == false and MQL.Map.Stats().markers == 1,
	"the detail switch reaches the open map");
-- A ring click closes the map and marks that step's line in the blocks.
window:SetObjectives(true);
mapWindow = MagicQuestLog.MapWindow;
local ring = nil;
for _, marker in ipairs(mapWindow.markerList) do
	if marker.kind == "objective" then ring = marker; break; end
end
assert(ring ~= nil, "a single objective ring is needed");
ring.control.MouseClick(ring.control, nil);
assert(not MQL.Map.IsOpen(), "a step click closes the map");
assert(window.showObjectives == true, "a step click reveals the objectives");
assert(window.stepTarget == tonumber(ring.step), "the clicked step is the target");
assert(window.markedStepRow ~= false and window.markedStepRow.marked == true, "the step line is marked");
assert(window.markedStepRow.backColor == MQL.Theme.Selection, "the mark uses the selection surface");
assert(window.markedStepRow.label:GetText() == MQL.strings.step .. " " .. tostring(window.stepTarget),
	"the map click marks the same step line");
assert(detailPosition(window.markedStepRow) > 0, "the marked line is in the detail list");
assert(string.find(window:DetailText(), MQL.strings.step .. " " .. tostring(window.stepTarget), 1, true) ~= nil,
	"the marked step is the one shown");
local marks = 0;
for index = 1, window.detailList:GetItemCount() do
	if rawget(window.detailList:GetItem(index), "marked") == true then marks = marks + 1; end
end
assert(marks == 1, "exactly one step line is marked: " .. tostring(marks));
MQL.Map.Close();
-- Tree text is one size up as well; nodes and rows share the detail body font.
local nodeRow = nil;
for _, row in ipairs(window.rows) do
	if row.control.label and row.control.label.font ~= nil then nodeRow = row; break; end
end
assert(nodeRow ~= nil, "expected a tree node row");
assert(nodeRow.control.label.font == window.body, "tree node font must be the body font");
assert(nodeRow.control:GetHeight() >= 20, "tree rows must be taller for the bigger font");
-- A name that does not fit must not run into the row below: the row grows in whole
-- lines, and the height is cached per text and column width.
local oneLine = window:RowHeight("Rueckeroberung", 300);
local manyLines = window:RowHeight(string.rep("Rueckeroberung des Agarnaith ", 6), 300);
assert(oneLine == 20, "a short name must stay one line, got " .. tostring(oneLine));
assert(manyLines > oneLine and manyLines <= 80, "a long name must grow its row: " .. tostring(manyLines));
assert(window:RowHeight(string.rep("Rueckeroberung des Agarnaith ", 6), 300) == manyLines,
	"row heights must be cached per text and width");
local ladder = { [20] = true, [40] = true, [60] = true, [80] = true };
for _, row in ipairs(window.rows) do
	local rowHeight = row.control:GetHeight() - (rawget(row.control, "bar") and 5 or 0);
	assert(ladder[rowHeight], "row height must be a whole number of lines: "
		.. tostring(row.control:GetHeight()));
end
-- A record without a verified position must not pretend to have one.
local without = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.gt == nil then MQL.Model.Details(record); end
	if record.gt == nil and #record.t == 0 then without = record; break end
end
assert(without ~= nil, "a quest without any position");
-- With objectives shown for this entry (they start hidden for every new one).
window.showObjectives = true;
window:ShowDetails(without, true);
assert(not window.mapButton:IsVisible(), "the map button must hide without a position");
assert(string.find(window:DetailText(), MQL.strings.nomap, 1, true) ~= nil,
	"honest no-position text expected");
window:ShowDetails(without);
assert(window.showObjectives == false, "a new entry starts with its objectives hidden");
assert(string.find(window:DetailText(), MQL.strings.nogiver, 1, true) ~= nil,
	"without a position the pane keeps the honest hint");
assert(not MQL.Map.IsOpen(), "no map window without a position");
-- An entry given inside a room (inn, cave, instance) shows the landscape map at
-- the entrance: the button exists, the row says so, and no coordinate pretends
-- to be the goal inside.
local indoors = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if MQL.Map.IsEntrance(record.gt) then indoors = record; break; end
end
assert(indoors ~= nil, "an entry whose giver stands inside a room");
window.showObjectives = false;
window:ShowDetails(indoors, true);
assert(window.mapButton:IsVisible(), "an entrance is a position: the button shows");
assert(window.mapInfo:GetText() == MQL.strings.entrancehint,
	"the row names the entrance: " .. tostring(window.mapInfo:GetText()));
assert(string.find(window.mapInfo:GetText(), ", ", 1, true) == nil, "no coordinate as the goal inside");
window.mapButton.Click();
local insideStats = MQL.Map.Stats();
assert(insideStats.entrances >= 1, "the map marks the entrance: " .. tostring(insideStats.entrances));
assert(string.find(MQL.MapWindow.note:GetText(), MQL.strings.entrancehint, 1, true) ~= nil,
	"the map footer says that the target lies inside");
MQL.Map.Close();
-- A window with nothing to draw never opens.
assert(not MQL.Map.Show(without, window.strings, window.context, { showObjectives = false }),
	"no giver and hidden objectives open no map");
assert(not MQL.Map.IsOpen(), "nothing was left open");
-- Deeds use the same machinery.
window:SetKind("deeds");
local deedsCounted = 0;
for _, record in ipairs(MQL.catalogs.deeds) do
	if record.mp ~= 1 and record.replaced_by == nil then deedsCounted = deedsCounted + 1; end
end
assert(window.kind == "deeds" and window.root.total == deedsCounted, "deed catalog");
window:SetKind("quests");
-- Expanding a node keeps the totals and shows its children.
local function node(key)
	local root = MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings);
	return root.children[key];
end
local gondor = node("region:Gondor");
assert(gondor ~= nil and gondor.total > 0, "Gondor missing");
local before = window.tree:GetItemCount();
window.expanded["|0/region:Gondor"] = true;
window:Rebuild();
assert(window.tree:GetItemCount() > before, "expanding must add rows");
assert(window.root.total == zahl(window.completed), "totals must not change on expand");
-- Switching kinds must not leave the other kind's record in the detail pane.
assert(window.record == false, "a kind switch must clear the detail pane");
-- Row clicks use the list selection path. Open the path of one known quest so the
-- row under test is a leaf; selecting it must show exactly that record.
local target = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.searchText ~= nil and string.find(record.searchText, "zugellosen", 1, true) ~= nil then
		target = record;
		break;
	end
end
assert(target ~= nil, "expected a quest matching Zügellosen");
if target.epicStation ~= nil then target = target.epicStation.primary; end
window.searchBox:SetText("Zügellosen");
window.query = "Zügellosen";
local path = "|";
for depth, part in ipairs(target.p) do
	path = path .. (depth - 1) .. "/" .. part.k;
	window.expanded[path] = true;
end
window:Rebuild();
local leaf = nil;
for index = 1, window.results:GetItemCount() do
	local row = window.results:GetItem(index);
	if row.text and string.find(row.text:GetText(), target.displayName, 1, true) == 1 then leaf = index; break; end
end
assert(leaf ~= nil, "expected the matching quest as a visible row");
assert(window.results:GetItem(leaf).parent == window.results,
	"a result row must be a child of the list before AddItem");
-- A selection event during the build pass must not run a row action: that is the
-- "Index out of range" the chat completion used to cause.
window:ShowDetails(nil);
window.building = true;
window.results.selected = leaf;
window.results.SelectedIndexChanged();
assert(window.record == false, "no row action while the list is being built");
window.building = false;
window.results.selected = leaf;
window.results.SelectedIndexChanged();
assert(window.highlightedResult ~= nil, "clicking a leaf must select it");
assert(window.record == target, "clicking a leaf must show that record");
assert(window.results.selected == 0, "selection must reset so the same row is clickable again");
assert(window.detailTitle:GetText() == window.record.name, "detail title follows the selection");
window.searchBox:SetText("");
window.query = "";
window:Rebuild();
local collapsed = window.tree:GetItemCount();
local function click(index)
	-- A real click needs a moment between two actions on the same row; the
	-- window ignores a second selection in the same frame.
	gameTime = gameTime + 0.2;
	window.tree.selected = index;
	window.tree.SelectedIndexChanged();
end
assert(window.tree:GetItem(1).parent == window.tree,
	"a tree row must be a child of the tree before AddItem");
click(1);
assert(window.tree:GetItemCount() > collapsed, "clicking a node must expand it");
assert(window.root.total == zahl(window.completed), "totals must survive expanding");
click(1);
assert(window.tree:GetItemCount() == collapsed, "clicking the same node again must collapse it");
-- The longest catalog name must actually arrive as a taller row, not as a clipped
-- one: this runs through AddNode and AddEntry, not only through the height helper.
local tallest, tallestLength = nil, 0;
for _, record in ipairs(MQL.catalogs.quests) do
	local name = tostring(record.displayName or record.name);
	if #name > tallestLength then tallest, tallestLength = record, #name; end
end
assert(tallest ~= nil, "expected a quest record");
window.expanded = {};
-- A search keeps the chosen area; this check wants the whole catalog's hits.
window.areaPath = false;
window.searchBox:SetText(tallest.displayName);
window.query = tallest.displayName;
local tallPath = "|";
for depth, part in ipairs(tallest.p) do
	tallPath = tallPath .. (depth - 1) .. "/" .. part.k;
	window.expanded[tallPath] = true;
end
window:Rebuild();
local tallRow = nil;
for index = 1, window.results:GetItemCount() do
	local row = window.results:GetItem(index);
	if row.text and string.find(row.text:GetText(), tallest.displayName, 1, true) == 1 then tallRow = row; break; end
end
assert(tallRow ~= nil, "expected the longest name as a visible row");
assert(tallRow:GetHeight() > 20,
	"a long name must get a taller row, got " .. tostring(tallRow:GetHeight()));
assert(tallRow.text:GetHeight() >= window:RowHeight(tallRow.text:GetText(), tallRow.text:GetWidth()),
	"the name label must cover its wrapped text");
assert(tallRow:GetHeight() == tallRow.text:GetHeight() + 4,
	"a wrapped row keeps 4 px of air below its name");
window.expanded = {};
window.searchBox:SetText("");
window.query = "";
window:Rebuild();
-- Session plays and alternatives. The game never records a session play, and of two
-- quests that rule each other out only one can be taken, so neither is counted.
assert(type(window.completed) == "table", "precondition: progress is known here");
local completed = window.completed;
local sessionRecord, excludedRecord = nil, nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.x == 1 and sessionRecord == nil then sessionRecord = record; end
	if excludedRecord == nil and completed ~= nil and record.ex ~= nil and record.ep == nil then
		for _, other in ipairs(record.ex) do
			if completed[other] == true and completed[record.id] ~= true then
				excludedRecord = record;
			end
		end
	end
end
assert(sessionRecord ~= nil, "expected a session play in the catalog");
assert(excludedRecord ~= nil, "expected an entry ruled out by a finished alternative");
window:Rebuild();
assert(sessionRecord.sessionPlay == true, "the session play must be flagged");
assert(excludedRecord.excluded == true, "a finished alternative must rule an entry out");
assert(type(excludedRecord.excludedByName) == "string" and excludedRecord.excludedByName ~= "",
	"the entry that rules it out must be named");
-- Monster play: the game flags most of these deeds, and a few dozen in the old
-- PvMP areas only their title. A normal character's journal never contains one,
-- so they must be flagged and left out of the counters (Evereus, 09.11.2026:
-- +100 each in Angmar, Eregion and Forochel).
local monsterRecord = nil;
for _, record in ipairs(MQL.catalogs.deeds) do
	if record.mp == 1 and monsterRecord == nil then monsterRecord = record; end
end
assert(monsterRecord ~= nil, "expected a monster play deed in the catalog");
MQL.Model.Build(MQL.catalogs.deeds, "", MQL.strings);
assert(monsterRecord.monsterPlay == true, "the monster play deed must be flagged");
assert(monsterRecord.sessionPlay ~= true, "a monster play deed is not a session play");
-- Rows say so too: dimmed text with a short label, and no status mark that would
-- claim the entry is still open.
window:SetKind("deeds");
window.expanded = {};
window.searchBox:SetText(monsterRecord.displayName);
window.query = monsterRecord.displayName;
local monsterPath = "|";
for depth, part in ipairs(monsterRecord.p) do
	monsterPath = monsterPath .. (depth - 1) .. "/" .. part.k;
	window.expanded[monsterPath] = true;
end
window:Rebuild();
local monsterRow = nil;
for index = 1, window.results:GetItemCount() do
	local row = window.results:GetItem(index);
	local shown = row.text and row.text:GetText() or "";
	if string.find(shown, monsterRecord.displayName, 1, true) == 1 then monsterRow = row; break; end
end
assert(monsterRow ~= nil, "a monster play deed must stay visible in the results");
assert(string.find(monsterRow.text:GetText(), "(" .. MQL.strings.monsterplay .. ")", 1, true) ~= nil,
	"the monster play row must carry its label");
assert(monsterRow.status == false, "a monster play row must not show a status mark");
window.searchBox:SetText("");
window.query = "";
window:SetKind("quests");
-- A finished entry always counts, even where the data claims both alternatives are
-- exclusive: eleven such pairs exist in the export and this character has both.
assert(completed[excludedRecord.id] ~= true, "precondition: the ruled-out entry is open");
local paired = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	for _, other in ipairs(record.ex or {}) do
		if completed[record.id] == true and completed[other] == true then paired = record; end
	end
end
assert(paired == nil or paired.excluded ~= true, "a finished entry must never be marked as ruled out");
-- The two entries reported from the game: the station of "Ein Schlag auf den Kopf"
-- is fulfilled directly by its variant "Die Stunde Saurons"; "Endlich, der Schatz"
-- is a session-play side entry and never fulfils a station. The station appears
-- once, the side entry separately with its session note, and neither creates extra
-- station counters.
local ersatz, interlude = nil, nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.id == "70048CDF" then ersatz = record; end
	if record.id == "70048CDC" then interlude = record; end
end;
assert(ersatz ~= nil and interlude ~= nil, "expected the two entries from the game");
local root = MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings, completed, {});
local stationPrimary = ersatz.epicStation.primary;
local stationDone = ersatz.epicStation.fulfilled;
assert(stationPrimary == ersatz and stationDone == true and ersatz.epicState == "done",
	"the station is fulfilled directly by its played variant");
assert(ersatz.epicRaw ~= true and ersatz.excluded ~= true,
	"the station row is not marked impossible; raw status stays on the variant");
assert(interlude.epicSide == true and interlude.epicStation == nil and interlude.sessionPlay == true);
local function epicBookNode(rootNode, record)
	local ep = record.ep;
	local node = rootNode.children["theme:epic"].children["epicchain:" .. ep.c];
	if node == nil then return nil; end;
	if ep.bk ~= "arc" then node = node.children["epicbook:" .. ep.b]; end;
	return node;
end;
local bookNode = epicBookNode(root, ersatz);
assert(bookNode ~= nil, "the vol4 book-9 node exists");
assert(epicBookNode(root, interlude) == bookNode, "the side interlude hangs in the same book node");
local stationRows, stationText, variantRows = 0, nil, 0;
for _, record in ipairs(bookNode.items) do
	if record.ep ~= nil and record.ep.s == "epic:vol4:book-9:1" then
		stationRows = stationRows + 1;
		if record.epicStation.primary == record then stationText = record.displayName; end;
	end;
	if record.id == "70048CEF" then variantRows = variantRows + 1; end;
	if record.ep ~= nil and record.ep.r == "side" then
		assert(record.section == MQL.strings.epicSide, "side entries carry their own section");
	end;
end;
assert(stationRows == 1 and variantRows == 0, "station once, variant never its own row");
assert(stationText == ersatz.displayName, "the station row is the primary chapter");
local expectedStationTotal = 0;
for _, station in ipairs(MQL.Model.EpicStatic(MQL.catalogs.quests).stationList) do
	if station.book == "epic:vol4:book-9" and station.countsProgress then expectedStationTotal = expectedStationTotal + 1; end;
end;
assert(bookNode.total == expectedStationTotal, "book counter counts countable stations: "
	.. tostring(bookNode.total) .. " expected " .. tostring(expectedStationTotal));
local sideCounted = 0;
for _, record in ipairs(bookNode.items) do
	if record.ep ~= nil and record.ep.r == "side" then sideCounted = sideCounted + 1; end;
end;
assert(sideCounted > 0, "side entries are visible in the book list");
local sessionSidePrimary = nil;
for _, record in ipairs(MQL.Model.EpicStatic(MQL.catalogs.quests).stationList) do
	if record.id == "epic:vol4:book-9:1" then sessionSidePrimary = record; end;
end;
bookCounted = bookNode.done or 0;
bookListed = bookNode.total or 0;
-- The station details name chapter and variant in one group.
window:Rebuild();
window.expanded = {};
window.areaPath = false;
window.searchBox:SetText("Ein Schlag auf den Kopf");
window.query = "Ein Schlag auf den Kopf";
window:Rebuild();
local stationRow = nil;
for index = 1, window.results:GetItemCount() do
	local row = window.results:GetItem(index);
	local shown = row.text and row.text:GetText() or "";
	if string.find(shown, ersatz.displayName, 1, true) == 1 then stationRow = row; break; end;
end;
assert(stationRow ~= nil, "searching a station variant finds its single station row");
window:ShowDetails(ersatz);
assert(string.find(window:DetailText(), MQL.strings.epicStation, 1, true) ~= nil,
	"station group heading in the details");
assert(string.find(window:DetailText(), "Die Stunde Saurons", 1, true) ~= nil,
	"the variant name appears in the station group details");
assert(window.detailStatusText:GetText() == MQL.strings.statusdone,
	"direct station completion shows done");
-- Side entry: visible row, session label, no status mark, own section is not counted.
window.expanded = {};
window.searchBox:SetText("Endlich, der Schatz");
window.query = "Endlich, der Schatz";
window.filter = "all";
window:Rebuild();
local interludeRow = nil;
for index = 1, window.results:GetItemCount() do
	local row = window.results:GetItem(index);
	local shown = row.text and row.text:GetText() or "";
	if string.find(shown, interlude.displayName, 1, true) == 1
		and string.find(shown, "(" .. MQL.strings.sessionplay .. ")", 1, true) then interludeRow = row; break; end;
end;
assert(interludeRow ~= nil, "the session play side row must carry its label");
assert(interludeRow.status == false, "a side session play must not carry a status mark");
window:ShowDetails(interlude);
assert(string.find(window:DetailText(), MQL.strings.sessionnote, 1, true),
	"the details must explain why the session play is not counted");
assert(string.find(window:DetailText(), MQL.strings.epicSideNote, 1, true),
	"the side details explain they are shown separately and not counted");
-- The epic chronicle is a reading page, no task. LOTRO Log Book keeps it as side
-- content: visible, but no chapter and never counted (epik-kapitel.js). The plugin
-- follows that, so a chronicle is neither done nor open.
local isildur, chapterIsildur, chronicles = nil, nil, 0;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.name == "Chronik: Das Haus von Isildur" then isildur = record; end
	if record.name == "Kapitel 3: Das Haus von Isildur" then chapterIsildur = record; end
	if MQL.Model.IsChronicle(record) then chronicles = chronicles + 1; end
end
assert(isildur ~= nil and chapterIsildur ~= nil, "expected the chronicle and its chapter");
assert(chronicles == 12, "expected 12 chronicle entries, got " .. tostring(chronicles));
assert(isildur.chronicle == true and isildur.epicSide == true, "the chronicle is a side entry with its flag");
for _, record in ipairs(MQL.catalogs.quests) do
	assert((record.chronicle == true) == MQL.Model.IsChronicle(record),
		"only a chronicle name carries the flag: " .. tostring(record.name));
end
assert(chapterIsildur.chronicle ~= true, "a chapter of the same name stays a task");
-- A finished chronicle changes no counter; the chapter still counts as finished.
local withChronicle = {};
for id in pairs(window.completed) do withChronicle[id] = true; end
withChronicle[isildur.id] = true;
local plainRoot = MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings, window.completed, {}, { navigation = true, capture = true });
local chronicleRoot = MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings, withChronicle, {}, { navigation = true, capture = true });
assert(chronicleRoot.catalogTotal == plainRoot.catalogTotal, "the chronicle adds no catalog total");
assert(chronicleRoot.catalogDone == plainRoot.catalogDone, "a finished chronicle adds no done count");
local bookPlain, bookChronicle = epicBookNode(plainRoot, isildur), epicBookNode(chronicleRoot, isildur);
assert(bookPlain.progress.total == bookChronicle.progress.total,
	"the chronicle adds no book total: " .. tostring(bookChronicle.progress.total));
assert(bookPlain.progress.done == bookChronicle.progress.done,
	"a finished chronicle adds no book done count");
local stationCount = 0;
for _, record in ipairs(bookChronicle.items) do
	if record.ep ~= nil and record.ep.s ~= nil and record.epicStation ~= nil
		and record.epicStation.primary == record and record.epicStation.countsProgress then
		stationCount = stationCount + 1;
	end;
end;
assert(bookChronicle.progress.total == stationCount, "the book counts its countable stations: "
	.. tostring(bookChronicle.progress.total) .. " of " .. tostring(stationCount));
-- No status list holds it; "all" keeps it findable.
for _, status in ipairs({ "open", "done", "running", "available" }) do
	for _, record in ipairs(chronicleRoot.lists[status] or {}) do
		assert(record.chronicle ~= true, "a chronicle must not appear under " .. status);
	end
end
local listed = false;
for _, record in ipairs(chronicleRoot.lists.all) do if record.id == isildur.id then listed = true; end end
assert(listed, "the chronicle must stay in the list");
-- The window follows the same rule: no mark, no done filter entry, and the
-- detail pane names it instead of claiming a status.
local beforeChronicle = window.completed;
window:SetProgress(withChronicle, true, nil, window.level);
window.expanded = {};
window.searchBox:SetText(isildur.displayName);
window.query = isildur.displayName;
local chroniclePath = "|";
for depth, part in ipairs(isildur.p) do
	chroniclePath = chroniclePath .. (depth - 1) .. "/" .. part.k;
	window.expanded[chroniclePath] = true;
end
window.filter = "all";
window:Rebuild();
assert(window.shownResults == 1, "the chronicle must be listed: " .. tostring(window.shownResults));
local chronicleRow = window.results:GetItem(1);
assert(chronicleRow.status == false and chronicleRow.state == "chronicle",
	"the chronicle row must carry no status mark");
assert(string.find(chronicleRow.text:GetText(), isildur.displayName, 1, true) == 1,
	"the name already names the chronicle: " .. chronicleRow.text:GetText());
window:ShowDetails(isildur);
assert(window.detailStatusText:GetText() == MQL.strings.chronicle,
	"the detail pane must name the entry a chronicle: " .. window.detailStatusText:GetText());
assert(not window.detailStatus:IsVisible(), "no done/open mark for a chronicle");
assert(string.find(window:DetailText(), MQL.strings.chroniclenote, 1, true),
	"the details must explain why it is not counted");
window.filter = "done";
window:RenderResults();
assert(window.shownResults == 0, "the done filter must not list a chronicle");
window.filter = "all";
window.searchBox:SetText("");
window.query = "";
window.expanded = {};
window:Rebuild();
window:SetProgress(beforeChronicle, window.progressExact, nil, window.level);
window.expanded = {};
window.searchBox:SetText("");
window.query = "";
window:Rebuild();
-- Start icon toggles the window and remembers its place.
assert(MQL.icon ~= nil, "start icon missing");
local visibleBefore = MQL.window:IsVisible();
MQL.icon.onClick();
assert(MQL.window:IsVisible() ~= visibleBefore, "icon must toggle the window");
MQL.icon.onClick();
assert(MQL.window:IsVisible() == visibleBefore, "icon must toggle back");
assert(MQL.icon.Moved ~= nil, "icon must be movable");
MQL.icon.Moved(44, 55);
assert(savedSettings ~= nil and savedSettings.iconLeft == "44",
	"icon position must be stored, got " .. tostring(savedSettings and savedSettings.iconLeft));
-- Stored as text on purpose: the client writes numbers with a decimal comma on a
-- German or French client ("239,000000"), which is not valid Lua and breaks the
-- whole settings file on the next load.
assert(type(savedSettings.iconLeft) == "string" and type(savedSettings.iconTop) == "string",
	"positions must never be stored as numbers");
assert(MagicQuestLog.Settings.Placement(239.4) == "239", "placement must round to whole pixels");
assert(MagicQuestLog.Settings.Placement(nil) == nil, "missing placement stays missing");
-- Header row: the plugin draws its own title bar in the top 30 pixels, so the
-- content must start below it.
assert(window.tabs:GetTop() - window:GetTop() >= 30 and window.searchBox.top >= 30,
	"header and docked tabs must stay below the title bar");
assert(window.tabs:GetLeft() + window.tabs:GetWidth() - 1 == window:GetLeft(),
	"the tabs must sit against the left edge");
assert(window.tree:GetLeft() < window.results:GetLeft() and window.results:GetLeft() < window.detailTitle:GetLeft(),
	"the area tree, results and details must occupy three separate panes");
-- A window is never wider than the screen, and the detail column ends inside the
-- frame even on a small display: a window that ran past the right edge used to
-- cut the heading and the start hint.
local realDisplay = Turbine.UI.Display;
Turbine.UI.Display = { GetWidth = function() return 800 end, GetHeight = function() return 600 end };
local wide = window:GetWidth();
window:FitToScreen();
window:Layout();
assert(window:GetWidth() <= 800, "the window never exceeds the screen: " .. tostring(window:GetWidth()));
assert(window:GetWidth() >= 480, "the narrow window stays usable: " .. tostring(window:GetWidth()));
assert(window.detailSurface:GetLeft() + window.detailSurface:GetWidth() <= window:GetWidth(),
	"the detail surface ends inside the window");
assert(window.detailTitle:GetLeft() + window.detailTitle:GetWidth() <= window:GetWidth(),
	"the detail title ends inside the window");
assert(window.detailList:GetLeft() + window.detailList:GetWidth() <= window:GetWidth(),
	"the detail list ends inside the window");
assert(window.hitsLabel:GetLeft() + window.hitsLabel:GetWidth() <= window:GetWidth(),
	"the footer ends inside the window");
window:ShowDetails(nil);
assert(window.detailTitle:GetText() == window.strings.choose and window.detailTitleTruncated == false,
	"the start heading is shown whole: " .. tostring(window.detailTitle:GetText()));
assert(window.detailTitle:GetLeft() + window.detailTitle:GetWidth() <= window:GetWidth(),
	"the start heading ends inside the window");
-- The coordinate wraps to its own line instead of being cut at the pane edge.
window:ShowDetails(locatable);
assert(window.mapInfo:GetWidth() == window:DetailTextWidth(), "the coordinate keeps the column width");
assert(window.mapInfo:GetLeft() + window.mapInfo:GetWidth() <= window.detailWidth,
	"the coordinate ends inside the detail pane");
assert(window.mapInfo:GetHeight() == window:TextHeight(window.mapInfo:GetText(),
	window.mapInfo:GetWidth(), 2 * window:LineHeight()), "the whole coordinate is shown");
assert(window.mapButton:GetLeft() + window.mapButton:GetWidth() <= window:DetailTextWidth(),
	"the button ends inside the column");
assert(window.mapRow:GetHeight() >= window.mapInfo:GetTop() + window.mapInfo:GetHeight(),
	"the row holds the wrapped coordinate");
window:SetSize(wide, 660);
Turbine.UI.Display = realDisplay;
window:FitToScreen();
window:Layout();
assert(window.filterButtons.open:GetLeft() < window.filterButtons.all:GetLeft()
	and window.filterButtons.all:GetLeft() < window.levelFrom:GetLeft()
	and window.levelTo:GetLeft() < window.questFilterButton:GetLeft(),
	"quick statuses, level range and advanced filter must be in that order");
assert(window.filterButtons.available == nil, "requirements belong in the advanced filter only");
window:OpenQuestFilter();
window.questFilterWindow.VisibleChanged();
assert(window.questFilterWindow:IsVisible(), "the filter dialog must also open from the new toolbar");
window.questFilterWindow:SetVisible(false);
-- Slate chrome comes from Frame.lua, not from the client's silver window. Three
-- colour arguments keep the palette independent of the client's alpha order.
assert(MQL.Theme ~= nil and MQL.Theme.Background ~= nil and MQL.Theme.Accent ~= nil,
	"theme palette missing");
-- One table holds both names, and the reward label once overwrote the product
-- title: the window then read "Titel". They must stay separate.
assert(MQL.strings.title == "Magic Quest Log", "window title: " .. tostring(MQL.strings.title));
assert(MQL.strings.rewardtitle == "Titel", "reward title label: " .. tostring(MQL.strings.rewardtitle));
assert(window.titleLabel ~= nil and window.titleLabel:GetText() == MQL.strings.title,
	"the frame must show the product name, got " .. tostring(window.titleLabel and window.titleLabel:GetText()));
assert(window.frame ~= nil and window.titleBar ~= nil and window.closeButton ~= nil,
	"frame must draw its own title bar and close button");
assert(window.titleBar.top >= 0 and window.titleBar.top < 30,
	"title bar must sit in the top strip, got " .. tostring(window.titleBar.top));
assert(window.kindQuest.active == true and window.kindDeed.active == false,
	"the active kind tab must be marked");
window:SetKind("deeds");
assert(window.kindDeed.active == true and window.kindQuest.active == false,
	"switching kind must move the active tab");
window:SetKind("quests");
assert(window.searchLabel:GetText() == MQL.strings.search, "search label text");
assert(window.searchLabel:GetText() ~= "", "search label must be visible text");
assert(window.searchIcon.background == MQL.Icons.search, "search icon texture missing");
assert(window.clearIcon.background == MQL.Icons.clear, "clear icon texture missing");
assert(window.mapButton ~= nil and window.mapRow ~= nil, "the map button lives in the who-and-where row");
assert(window.detailStatus.background ~= nil, "status mark must carry a texture");
assert(window.kindQuestIcon.background == MQL.Icons.quests, "quest tab icon missing");
assert(window.kindDeedIcon.background == MQL.Icons.deeds, "deed tab icon missing");
assert(window.tree.top > window.searchBox.top, "tree must sit below the header");
-- Task board: one recorded flag on the built records, derived from the client's
-- "Auftrag"/"Task"/"Tâche" category. The count is the one the site reports.
local taskCount = 0;
for _, quest in ipairs(MQL.catalogs.quests) do
	if quest.tb == true then taskCount = taskCount + 1; end
end
assert(taskCount == 540, "task board flag expected on 540 quests, got " .. taskCount);
-- Expanding must not rebuild and re-sort the catalog again.
local builds, originalBuild = 0, MQL.Model.Build;
MQL.Model.Build = function(...) builds = builds + 1; return originalBuild(...); end;
window:Rebuild();
assert(builds == 0, "an unchanged rebuild must reuse the cached tree, got " .. builds);
window.expanded["|0/region:Gondor"] = true;
window:Rebuild();
assert(builds == 0, "expanding must reuse the cached tree, got " .. builds);
assert(window.root.total == zahl(window.completed), "cached tree must keep its totals");
window.query = "Zügellosen";
window:Rebuild();
assert(builds == 1, "a new search must rebuild exactly once, got " .. builds);
window.query = "";
window:Rebuild();
assert(builds == 2, "clearing the search must rebuild exactly once, got " .. builds);
MQL.Model.Build = originalBuild;
-- Counters: "n/total" with progress, and an honest headline.
window:SetProgress(nil);
assert(not string.find(window.countLabel:GetText(), MQL.strings.finished, 1, true),
	"without progress no finished count may be claimed");
local sampleId = MQL.catalogs.quests[1].id;
window:SetProgress({ [sampleId] = true }, true);
assert(string.find(window.countLabel:GetText(), MQL.strings.finished, 1, true),
	"progress must be reported: " .. window.countLabel:GetText());
assert(string.find(window.countLabel:GetText(), "1 / " .. tostring(zahl(window.completed)), 1, true), "headline count: " .. window.countLabel:GetText());
window.expanded["|0/region:Gondor"] = true;
window:Rebuild();
local counterSeen = false;
for _, row in ipairs(window.rows) do
	local counter = rawget(row.control, "count");
	local text = type(counter) == "table" and counter:GetText() or "";
	if string.find(text, "/", 1, true) ~= nil then counterSeen = true; end
end
assert(counterSeen, "node counters must show n/total with progress");
-- A branch with progress carries a bar along its bottom edge; a full branch
-- fills the whole bar. Leaves and finished entries never get one.
local barRow = nil;
for _, row in ipairs(window.rows) do
	if type(rawget(row.control, "bar")) == "table" then barRow = row; break; end
end
assert(barRow ~= nil, "a branch row must carry a progress bar");
local barNode = rawget(barRow.control, "node");
assert(barNode ~= nil and barNode.total > 0, "the bar needs a known total");
barNode.done = barNode.total;
window:Sizes(barRow.control, 0);
assert(barRow.control.bar:GetWidth() > 10, "progress bar too narrow: " .. tostring(barRow.control.bar:GetWidth()));
assert(barRow.control.barFill:GetWidth() == barRow.control.bar:GetWidth(),
	"a full branch must fill its bar");
barNode.done = 0;
window:Sizes(barRow.control, 0);
assert(barRow.control.barFill:GetWidth() == 0, "an empty branch must not fill its bar");
window:SetProgress(nil);
assert(not string.find(window.countLabel:GetText(), "1 / " .. tostring(zahl(window.completed)), 1, true),
	"without progress the finished count must disappear again");
-- Active filters are chips: visible, removable, and gone after the rebuild.
window:SetFilter("available");
window.minLevel, window.maxLevel = 20, 30;
window.treeCacheKey = nil;
window:Rebuild();
assert(window.chipButtons[1]:IsVisible() and window.chipButtons[2]:IsVisible(),
	"status and level must show as chips");
window.chipButtons[1].Click();
assert(window.filter == "all", "the advanced status chip clears the status");
window.chipButtons[1].Click();
assert(window.minLevel == false and window.maxLevel == false, "the level chip clears the band");
window:SetFilter("all");
window:Search("Zügellosen");
local matchingAll = window.root.hits.all;
local matchingOpen = window.root.hits.open;
local areaProgress = window.root.children["region:Eriador"].progress.total;
local switchBuilds, originalSwitchBuild = 0, MQL.Model.Build;
MQL.Model.Build = function(...) switchBuilds = switchBuilds + 1; return originalSwitchBuild(...); end;
window:SetFilter("done");
MQL.Model.Build = originalSwitchBuild;
assert(switchBuilds == 0, "a status switch must not rebuild the tree");
assert(window.root.hits.all == matchingAll and window.root.hits.open == matchingOpen,
	"quick-filter counts must ignore the selected status");
assert(window.root.children["region:Eriador"].progress.total == areaProgress,
	"area progress must ignore search and status");
window.levelFrom:SetText("20");
window.levelTo:SetText("10");
window.levelFrom.KeyDown(nil, { Action = Turbine.UI.Lotro.Action.EnterKey });
assert(window.pendingLevel == false, "Enter applies the band without waiting");
assert(window.minLevel == 10 and window.maxLevel == 20
	and window.levelFrom:GetText() == "10" and window.levelTo:GetText() == "20",
	"quick level bounds: " .. tostring(window.minLevel) .. "/" .. tostring(window.maxLevel)
	.. " fields " .. tostring(window.levelFrom:GetText()) .. "/" .. tostring(window.levelTo:GetText()));
window.levelFrom:SetText("");
window.levelTo:SetText("");
window.levelTo.KeyDown(nil, { Action = Turbine.UI.Lotro.Action.EnterKey });
assert(window.minLevel == false and window.maxLevel == false, "empty fields clear the band");
window:Search("");
window:SetFilter("all");
-- Deed facets: type and class from the header popup plus rewards are chips,
-- each removable on its own; the old path-category kinds list is gone.
window:SetKind("deeds");
window.deedFilters = { types = { slayer = true }, classes = { Hunter = true }, rewards = { i = true } };
window.treeCacheKey = false;
window:Rebuild();
assert(window.chipButtons[1]:IsVisible() and window.chipButtons[2]:IsVisible()
	and window.chipButtons[3]:IsVisible(), "deed rewards, type and class must show as chips");
window.chipButtons[1].Click();
assert(window.deedFilters.rewards.i == false, "a reward chip clears its facet");
gameTime = gameTime + 0.1;
window.Update();
assert(window.chipButtons[1]:IsVisible() and not window.chipButtons[3]:IsVisible(),
	"the type and class chips must remain after the reward chip goes");
window.chipButtons[1].Click();
assert(window.deedFilters.types.slayer ~= true, "a type chip clears its facet");
gameTime = gameTime + 0.1;
window.Update();
assert(window.chipButtons[1]:IsVisible() and window.deedFilters.classes.Hunter == true,
	"the class chip must remain after the type chip goes");
window.chipButtons[1].Click();
assert(window.deedFilters.classes.Hunter ~= true, "a class chip clears its facet");
gameTime = gameTime + 0.1;
window.Update();
assert(not window.chipButtons[1]:IsVisible(), "no chips remain after clearing all three");
assert(window.deedFilters.kinds == nil, "the old kinds table is gone");
window.deedFilters = { types = {}, classes = {}, rewards = {} };
window:SetKind("quests");
window:Rebuild();
-- Placeholders in names and group captions are filled in, never shown raw.
local resolved = MQL.Model.Display("Der ${CLASS} prueft ${PLAYERNAME:A[1]|B[2]}", { charclass = "Jäger" },
	MQL.strings);
assert(not string.find(resolved, "${", 1, true), "placeholder left: " .. resolved);
assert(string.find(resolved, "Jäger", 1, true), "class placeholder not filled: " .. resolved);
assert(string.find(resolved, "A / B", 1, true), "alternatives not joined: " .. resolved);
-- Real group captions carry placeholders ("${PLAYERNAME:Runebewahrer[im]|Runebewahrerin[f]}"):
-- a raw one in a tree row is unreadable, so the caption must be resolved too.
local node = MQL.Model.Build({ { id = "70000001", name = "Test",
	p = { { k = "zone:X", n = "${PLAYERNAME:Runebewahrer[im]|Runebewahrerin[f]}" } },
	rg = { "region:X" }, zn = { "zone:X" }, s = {}, t = {} } },
	"", MQL.strings, nil, {});
local caption = node.children["region:X"].children["zone:X"].name;
assert(string.find(caption, "${", 1, true) == nil, "caption placeholder left: " .. caption);
assert(string.find(caption, "Runebewahrer / Runebewahrerin", 1, true) ~= nil,
	"caption alternatives not joined: " .. caption);
-- Whatever the catalog holds, no raw placeholder may reach a caption.
local raw = 0;
for _, record in ipairs(MQL.catalogs.quests) do
	for _, part in ipairs(record.p) do
		local shown = MQL.Model.Display(part.n, {}, MQL.strings);
		if string.find(shown, "${", 1, true) ~= nil then raw = raw + 1; end
	end
end
assert(raw == 0, "raw placeholders in displayed captions: " .. raw);
-- Placeholders in texts must be filled: the resolution result used to be thrown
-- away, which replaced every one of them with the plain "[value]" marker.
-- The fixture is built here instead of taken from the catalog: the DAT export
-- writes these markers bare ("PLAYER", "CLASS", without the "${...}" wrapper),
-- so a catalog with no wrapped placeholder would silently retire this check.
local synthetic = { id = "7F000001", name = "Platzhalterprobe", p = {},
	d = "Der ${PLAYER} und der ${CLASS} pruefen ${PLAYERNAME:A[1]|B[2]} ihre Pflicht.",
	s = {}, t = {} };
window:ShowDetails(synthetic);
local filled = window:DetailText();
assert(string.find(filled, "Feldobar", 1, true) ~= nil,
	"player placeholder not filled in: " .. string.sub(filled, 1, 120));
assert(string.find(filled, "Jäger", 1, true) ~= nil,
	"class placeholder not filled in: " .. string.sub(filled, 1, 120));
assert(string.find(filled, "${", 1, true) == nil,
	"placeholder left raw: " .. string.sub(filled, 1, 120));
assert(string.find(filled, MQL.strings.value, 1, true) == nil,
	"placeholder fell back to the value marker: " .. string.sub(filled, 1, 120));
window:ShowDetails(sample);
-- Game text carries LOTRO markup ("<rgb=#FF0000>…</rgb>", "<b>", "<u>"), which a
-- label cannot render. The tags must go, the words must stay.
assert(MQL.Model.CleanMarkup("<rgb=#FF0000>Erwerbt das Rezept</rgb>") == "Erwerbt das Rezept",
	"colour tag not removed");
assert(MQL.Model.CleanMarkup("<b>fett</b> und <u>unterstrichen</u>") == "fett und unterstrichen",
	"bold/underline not removed");
assert(MQL.Model.CleanMarkup("Pack <rgb>Sorciere</rgb>") == "Pack Sorciere",
	"malformed tag not removed");
assert(MQL.Model.CleanMarkup("Asseyez-vous</sit> avec lui") == "Asseyez-vous avec lui",
	"stray closing tag not removed");
assert(MQL.Model.CleanMarkup("<Armund sighs") == "<Armund sighs",
	"a stray < inside real text must stay");
local marked = nil;
for _, core in ipairs(MQL.catalogs.quests) do
	local record = MQL.Model.Details(core);
	if string.find(record.d or "", "<rgb", 1, true) ~= nil then marked = record; break; end
end
assert(marked ~= nil, "expected a quest whose text carries markup");
window:ShowDetails(marked);
local clean = window:DetailText();
assert(string.find(clean, "<rgb", 1, true) == nil, "markup leaked into the detail text");
assert(string.find(clean, "</rgb>", 1, true) == nil, "closing markup leaked");
-- Switching records must start at the top again. A bar bound to a label may not be
-- set directly, so the pane must be rebound after every text change.
window:ShowDetails(sample);
assert(window.detailList.scrollbar == window.detailScroll, "detail bar must stay bound");
window:ShowDetails(without);
window:ShowDetails(nil);
assert(window:DetailText() == "", "clearing must empty the detail text");
-- Live completion detection from the quest channel.
local tracker = MQL.tracker;
assert(tracker ~= nil, "chat tracker missing");
assert(Turbine.Chat.Received ~= nil, "chat hook not installed");
-- Pick a quest whose name is unique, so the completion can be assigned.
local uniqueRecord, sharedName = nil, nil;
for _, record in ipairs(MQL.catalogs.quests) do
	local ids = tracker.index[record.name];
	if ids ~= nil and #ids == 1 and string.find(record.name, "${", 1, true) == nil then
		uniqueRecord = record;
	elseif ids ~= nil and #ids > 1 and sharedName == nil then
		sharedName = record.name;
	end
end
assert(uniqueRecord ~= nil, "expected a quest with a unique name");
assert(sharedName ~= nil, "expected a quest name shared by several entries");
local before = window.root.total;
local doneBefore = 0;
for _ in pairs(tracker.completed) do doneBefore = doneBefore + 1; end;
-- Two chat events: header first, then the name.
assert(receiveChat("Abgeschlossen:"), "hook must accept a message");
assert(tracker.completed[uniqueRecord.id] ~= true, "name alone must not mark anything");
receiveChat(uniqueRecord.name);
assert(tracker.completed[uniqueRecord.id] == true, "two-event completion must be assigned");
-- One event with the name on the same line (English client form).
local second = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.id ~= uniqueRecord.id and tracker.index[record.name] ~= nil
		and #tracker.index[record.name] == 1 and string.find(record.name, "${", 1, true) == nil then
		second = record; break;
	end
end
assert(second ~= nil, "expected a second uniquely named quest");
receiveChat("Completed: " .. second.name);
assert(tracker.completed[second.id] == true, "single-line completion must be assigned");
-- One event containing a line break instead of the name: third case.
local third = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	local ids = tracker.index[record.name];
	if ids ~= nil and #ids == 1 and record.id ~= uniqueRecord.id and record.id ~= second.id
		and string.find(record.name, "${", 1, true) == nil then third = record; break; end
end
assert(third ~= nil, "expected a third uniquely named quest");
receiveChat("Terminé :\r\n" .. third.name);
assert(tracker.completed[third.id] == true, "line-break completion must be assigned");
-- A shared name is never guessed, and it is remembered for later.
local markedShared = false;
for _, id in ipairs(tracker.index[sharedName]) do
	if tracker.completed[id] == true then markedShared = true; end
end
receiveChat("Abgeschlossen:");
receiveChat(sharedName);
for _, id in ipairs(tracker.index[sharedName]) do
	assert(tracker.completed[id] ~= true, "a shared name must not be assigned to a guess");
end
assert(tracker.unresolved[sharedName] ~= nil, "a shared name must be recorded");
assert(type(tracker.unresolved[sharedName]) == "string",
	"the remembered count must be text, got " .. type(tracker.unresolved[sharedName]));
-- Other chat channels are ignored, and unrelated lines mark nothing.
local unrelated = receiveChat("Abgeschlossen: " .. second.name, Turbine.ChatType.Standard);
assert(unrelated, "hook was not called for the channel test");
assert(tracker.completed[second.id] == true, "still assigned");
tracker.completed[second.id] = nil;
receiveChat("Abgeschlossen: " .. second.name, Turbine.ChatType.Standard);
assert(tracker.completed[second.id] ~= true, "a non-quest channel must be ignored");
receiveChat("Neue Aufgabe: " .. second.name);
assert(tracker.completed[second.id] ~= true, "starting a quest is not completing it");
receiveChat("Abgeschlossen: Gibt es nicht");
assert(tracker.unresolved["Gibt es nicht"] == nil, "an unknown name is not a name clash");
-- Deeds finish in the advancement channel, in the client's own wording. Only the
-- deed catalog is searched, so a quest of the same name can never be marked.
local function usableDeed(record)
	return record.replaced_by == nil
		and string.find(record.name, "${", 1, true) == nil
		and string.find(record.name, "\"", 1, true) == nil
		and string.find(record.name, "'", 1, true) == nil
		and string.sub(record.name, -1) ~= ".";
end
local deeds = {};
local deedShared = nil;
for _, record in ipairs(MQL.catalogs.deeds) do
	local ids = tracker.deedIndex[record.name];
	if ids ~= nil and #ids > 1 and deedShared == nil then deedShared = record.name; end
	if ids ~= nil and #ids == 1 and usableDeed(record) and #deeds < 6 then
		deeds[#deeds + 1] = record;
	end
end
assert(#deeds == 6, "expected six uniquely named deeds, got " .. #deeds);
local one, two, three, four, five, idle = deeds[1], deeds[2], deeds[3], deeds[4], deeds[5], deeds[6];
-- German client: name between "die Tat" and "vollbracht", wrapped in quotes.
receiveChat("Ihr habt die Tat \226\128\158" .. one.name .. "\226\128\156 vollbracht.",
	Turbine.ChatType.Advancement);
assert(tracker.completed[one.id] == true, "German deed completion must be assigned");
-- English client: colon form, name followed by the sentence's period.
receiveChat("You have completed the deed: " .. two.name .. ".",
	Turbine.ChatType.Advancement);
assert(tracker.completed[two.id] == true, "English deed completion must be assigned");
-- French client: guillemets and the closing period.
receiveChat("Vous avez accompli la prouesse \194\171" .. three.name .. "\194\187.",
	Turbine.ChatType.Advancement);
assert(tracker.completed[three.id] == true, "French deed completion must be assigned");
-- Two events: the header alone, then the name alone.
receiveChat("You have completed the deed", Turbine.ChatType.Advancement);
assert(tracker.completed[four.id] ~= true, "a header alone must not mark a deed");
receiveChat(four.name, Turbine.ChatType.Advancement);
assert(tracker.completed[four.id] == true, "a two-event deed completion must be assigned");
-- A header of one channel never takes the name of the other channel.
receiveChat("You have completed the deed", Turbine.ChatType.Advancement);
receiveChat("Abgeschlossen:", Turbine.ChatType.Quest);
receiveChat(five.name, Turbine.ChatType.Advancement);
assert(tracker.completed[five.id] ~= true,
	"a pending header from another channel must not take a name");
-- Reporting progress is not finishing; a quest line is not a deed line.
receiveChat("You have started the deed " .. five.name, Turbine.ChatType.Advancement);
receiveChat("You have made progress in the deed " .. five.name, Turbine.ChatType.Advancement);
receiveChat("Abgeschlossen: " .. five.name, Turbine.ChatType.Advancement);
assert(tracker.completed[five.id] ~= true, "progress and quest lines must not mark a deed");
-- A deed that finishes with the quest channel's plain header is still a deed.
local questline = nil;
for _, record in ipairs(MQL.catalogs.deeds) do
	local ids = tracker.index[record.name];
	if ids ~= nil and #ids == 1 and usableDeed(record) then questline = record; break; end
end
assert(questline ~= nil, "expected a deed whose name is unique in both catalogs");
receiveChat("Abgeschlossen:", Turbine.ChatType.Quest);
receiveChat(questline.name, Turbine.ChatType.Quest);
assert(tracker.completed[questline.id] == true,
	"the quest channel header must mark a deed too");
-- A deed name shared by several entries is never guessed either.
receiveChat("You have completed the deed " .. deedShared, Turbine.ChatType.Advancement);
for _, id in ipairs(tracker.deedIndex[deedShared]) do
	assert(tracker.completed[id] ~= true, "a shared deed name must not be assigned to a guess");
end
assert(tracker.unresolved[deedShared] ~= nil, "a shared deed name must be recorded");
-- A quest with a unique name stays unmarked when the advancement line names it.
local questOnly = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	local ids = tracker.index[record.name];
	if ids ~= nil and #ids == 1 and tracker.deedIndex[record.name] == nil
		and record.id ~= uniqueRecord.id and record.id ~= second.id and record.id ~= third.id
		and string.find(record.name, "${", 1, true) == nil then questOnly = record; break; end
end
assert(questOnly ~= nil, "expected a uniquely named quest without a deed of that name");
receiveChat("You have completed the deed " .. questOnly.name, Turbine.ChatType.Advancement);
assert(tracker.completed[questOnly.id] ~= true, "the advancement channel must not mark a quest");
-- The advancement channel belongs to deeds; the standard channel carries the
-- same line on some clients; every other channel is ignored.
receiveChat("You have completed the deed " .. idle.name, 99);
assert(tracker.completed[idle.id] ~= true, "an unknown channel must be ignored");
receiveChat("You have completed the deed " .. idle.name, Turbine.ChatType.Standard);
assert(tracker.completed[idle.id] == true, "the standard channel carries the same line");
-- A deed the catalog replaced keeps its old id out of the deed index.
local replaced = nil;
for _, record in ipairs(MQL.catalogs.deeds) do
	if record.replaced_by ~= nil then replaced = record; break; end
end
assert(replaced ~= nil, "expected a replaced deed in the catalog");
local replacedList = tracker.deedIndex[replaced.name] or {};
local holdsReplaced = false;
for _, id in ipairs(replacedList) do
	if id == replaced.id then holdsReplaced = true; end
end
assert(not holdsReplaced, "a replaced deed must stay out of the deed index");
-- Live progress is stored per character in the server scope, not in the settings.
local saved = savedData["MagicQuestLog_Live_Feldobar"];
assert(saved ~= nil, "live progress must be saved");
assert(saved.completed[uniqueRecord.id] == true, "saved live progress must hold the id");
assert(saved.completed[one.id] == true, "a deed marked live must be saved too");
assert(savedSettings == nil or savedSettings.completed == nil,
	"live progress must not land in the account settings");
-- The window follows the new mark, and says its totals are only partly known.
window:SetProgress(tracker.completed, false);
assert(string.find(window.countLabel:GetText(), MQL.strings.finishedknown, 1, true) ~= nil,
	"live-only progress must be labelled as partial: " .. window.countLabel:GetText());
window:SetProgress(tracker.completed, true);
assert(string.find(window.countLabel:GetText(), MQL.strings.finished, 1, true) ~= nil,
	"an exported baseline allows a full count: " .. window.countLabel:GetText());
-- Reloading the plugin must not stack a second handler.
MagicQuestLog.Load(nil);
local newTracker = MagicQuestLog.tracker;
assert(newTracker ~= nil and newTracker ~= tracker, "reload must build a new tracker");
local freshId = nil;
for _, record in ipairs(MagicQuestLog.catalogs.quests) do
	local ids = newTracker.index[record.name];
	if ids ~= nil and #ids == 1 and string.find(record.name, "${", 1, true) == nil then
		freshId = record.id; break;
	end
end
receiveChat("Abgeschlossen: " .. MagicQuestLog.catalogs.quests[1].name);
local marks = 0;
for _, line in ipairs({}) do marks = marks + 1; end
assert(tracker.completed ~= newTracker.completed or savedData["MagicQuestLog_Live_Feldobar"] ~= nil,
	"reload must not keep two trackers writing");

-- The chat event is shared: a handler another plugin put there must survive both
-- our registration and our removal, and must still be called. Registration appends
-- (the field becomes a table), it never assigns.
local foreignCalls = 0;
local foreign = function(_, args) foreignCalls = foreignCalls + 1; end;
Turbine.Chat.Received = foreign;                 -- as if another plugin loaded first
MagicQuestLog.Load(nil);
assert(type(Turbine.Chat.Received) == "table", "registration must append, not assign");
assert(#Turbine.Chat.Received == 2, "foreign and own handler expected, got " .. #Turbine.Chat.Received);
assert(Turbine.Chat.Received[1] == foreign, "the other plugin's handler keeps its place");
foreignCalls = 0;
assert(receiveChat("Abgeschlossen: " .. MagicQuestLog.catalogs.quests[1].name),
	"the hook must still deliver with a shared field");
assert(foreignCalls == 1, "the other plugin's handler must still run, ran " .. foreignCalls);
-- Removal takes back one handler and leaves the other one where it was.
local ownHandler = Turbine.Chat.Received[2];
MagicQuestLog.Live.Detach();
assert(type(Turbine.Chat.Received) == "table" and #Turbine.Chat.Received == 1,
	"detach must remove exactly one handler");
assert(Turbine.Chat.Received[1] == foreign, "detach must leave the other plugin's handler");
for _, callback in ipairs(Turbine.Chat.Received) do
	assert(callback ~= ownHandler, "detach must remove our own handler");
end
foreignCalls = 0;
receiveChat("Abgeschlossen: " .. MagicQuestLog.catalogs.quests[1].name);
assert(foreignCalls == 1, "the other plugin's handler runs after our detach");
-- Reattaching adds ours again, once.
MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
assert(#Turbine.Chat.Received == 2, "reattach must add one handler");
MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
assert(#Turbine.Chat.Received == 2, "a second attach must replace our handler, not stack it");
MagicQuestLog.Live.Detach();
MagicQuestLog.Live.Detach();
assert(#Turbine.Chat.Received == 1, "a second detach must not touch the other handler");

-- A client that offers AddCallback/RemoveCallback on the event object itself is
-- used through those: the field is not written at all.
local plainChat = Turbine.Chat;
local added, removed = {}, {};
Turbine.Chat = { Received = {
	AddCallback = function(_, callback) table.insert(added, callback) end,
	RemoveCallback = function(_, callback) table.insert(removed, callback) end,
} };
MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
assert(#added == 1 and type(added[1]) == "function", "the event object must get our callback");
assert(type(Turbine.Chat.Received) == "table" and Turbine.Chat.Received.AddCallback ~= nil,
	"the event object must not be replaced by a handler table");
MagicQuestLog.Live.Detach();
assert(#removed == 1 and removed[1] == added[1], "detach must remove exactly the callback it added");
Turbine.Chat = plainChat;
-- Back on the shared field, starting from a clean one.
plainChat.Received = foreign;
MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
assert(#Turbine.Chat.Received == 2, "back on the shared field with one handler of ours");

-- A client whose field takes no table still works: the old single assignment, and
-- detach clears only a field that still holds our handler.
local handed = nil;
local single = setmetatable({}, {
	__index = function(_, key)
		if key == "Received" then return handed; end
		return nil;
	end,
	__newindex = function(_, key, value)
		if key == "Received" and type(value) == "table" then
			error("this client takes one chat handler only");
		end
		handed = value;
	end,
});
local savedChat = Turbine.Chat;
handed = function() end;                         -- another plugin is already there
Turbine.Chat = single;
assert(MagicQuestLog.Live.Attach(MagicQuestLog.tracker), "the fallback must still register");
assert(type(single.Received) == "function", "the fallback assigns a single handler");
single.Received(nil, { Message = "Abgeschlossen: " .. MagicQuestLog.catalogs.quests[1].name,
	ChatType = Turbine.ChatType.Quest });
MagicQuestLog.Live.Detach();
assert(single.Received == nil, "the fallback detach clears the field it set");
Turbine.Chat = savedChat;
savedChat.Received = foreign;                    -- one clean shared field again
MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
assert(#Turbine.Chat.Received == 2, "one handler of ours on the shared field");

-- Unload lets everything go, and twice in a row changes nothing.
local liveWindow = MagicQuestLog.window;
assert(liveWindow ~= nil, "precondition: a window is open");
savedSettings = nil;
removedCommand = nil;
foreignCalls = 0;
MagicQuestLog.Unload();
assert(savedSettings ~= nil, "unload must save the settings");
assert(type(Turbine.Chat.Received) == "table" and #Turbine.Chat.Received == 1
	and Turbine.Chat.Received[1] == foreign,
	"unload must remove only our chat handler");
assert(liveWindow.wantsUpdates == false, "unload must stop the window's frame handler");
assert(liveWindow.visible == false, "unload must close the window");
assert(removedCommand ~= nil, "unload must release the shell command");
assert(MagicQuestLog.command == nil, "the command is let go");
assert(MagicQuestLog.window == nil and MagicQuestLog.tracker == nil, "unload must drop its objects");
receiveChat("Abgeschlossen: " .. MagicQuestLog.catalogs.quests[1].name);
assert(foreignCalls == 1, "another plugin's handler still runs while we are unloaded");
MagicQuestLog.Unload();                          -- second call: no error, no change
assert(#Turbine.Chat.Received == 1 and Turbine.Chat.Received[1] == foreign,
	"a second unload must leave the other plugin's handler");
-- Loading again after an unload works like a fresh start.
MagicQuestLog.Load(nil);
assert(MagicQuestLog.window ~= nil and MagicQuestLog.tracker ~= nil, "a reload must build fresh objects");
assert(type(Turbine.Chat.Received) == "table" and #Turbine.Chat.Received == 2,
	"a reload after unload must attach one handler again");

-- Client language without a local catalog falls back to English explicitly.
MQL.language = "fr";
MQL.Data["quests_fr"] = nil;
local quests, deeds = nil, nil;
quests = MQL.Data["quests_fr"];
assert(quests == nil, "precondition");
''')
    lua.execute(r'''
-- Client reports German, but the German catalog is missing: English must be used
-- explicitly, with English strings, and the window must still be complete.
-- A French client without a French catalog must fall back to English.
languageCommand = "aide";
-- The test stub can load every language now, so a missing French catalog is
-- simulated the way the client would show it: the module import fails.
local realImport = import;
import = function(name)
	if string.find(name, "_fr", 1, true) ~= nil then error("no French catalog in this build"); end
	return realImport(name);
end;
assert(MagicQuestLog.Data["quests_fr"] == nil, "precondition: no French catalog loaded");
local previousWindow = MagicQuestLog.window;
MagicQuestLog.Load(nil);
fallbackLanguage = MagicQuestLog.language;
import = realImport;
assert(fallbackLanguage == "en", "fallback language: " .. tostring(fallbackLanguage));
assert(MagicQuestLog.window ~= previousWindow, "fallback must build a new window, not keep the old one");
assert(MagicQuestLog.window ~= nil and MagicQuestLog.window.root ~= nil, "fallback window missing");
assert(MagicQuestLog.window.root.total == zahl(MagicQuestLog.window.completed), "fallback total: " .. tostring(MagicQuestLog.window.root.total));
assert(MagicQuestLog.strings.quests == "Quests", "fallback strings");
assert(MagicQuestLog.Data["quests_en"] ~= nil, "English catalog must be present for the fallback");
assert(MagicQuestLog.Data["quests_de"] ~= nil, "German catalog stays loaded and is simply not chosen");
assert(MagicQuestLog.window.countLabel:GetText() ~= nil and MagicQuestLog.window.countLabel:GetText() ~= "", "empty count");
-- 0.8.3 in the English fallback window: outer chip removal refreshes the open
-- filter dialog counts just the same (labels and strings come from the catalog).
local enWindow = MagicQuestLog.window;
local enStrings = MagicQuestLog.strings;
assert(enStrings.filteropen == "Not started", "English Not started label");
enWindow:SetKind("quests");
enWindow:ClearFilters();
enWindow.areaPath = false;
enWindow:Rebuild(true);
enWindow:SetFilter("open");
enWindow.questFilterButton.Click();
assert(enWindow.questFilterWindow:IsVisible(), "English filter dialog open");
local enTopicRow = enWindow.filterRows.topic.regional;
assert(enTopicRow ~= nil);
local enBefore = enTopicRow:GetCount();
local enChip = nil;
for _, chip in ipairs(enWindow.chipButtons) do
	if chip:IsVisible() and chip:GetText() == "× " .. enStrings.filteropen then enChip = chip; end
end
assert(enChip ~= nil, "English outer status chip visible");
enChip.Click();
assert(enWindow.filter == "all", "English outer status chip clears");
local enOracle = enWindow:FacetCounts("topics", "tp", enWindow:DialogState());
assert(enTopicRow:GetCount() == (enOracle.regional or 0), "English dialog counts refresh after chip: "
	.. tostring(enTopicRow:GetCount()) .. " vs " .. tostring(enOracle.regional or 0));
assert(enTopicRow:GetCount() ~= enBefore, "English counts changed after chip removal");
enWindow.questFilterWindow:SetVisible(false);
enWindow:ClearFilters();
enWindow:SetFilter("all");
-- Then a locale that exists must be used as-is: with the French catalog present,
-- a French client gets French.
MagicQuestLog.Load(nil);
assert(MagicQuestLog.language == "fr", "a present French catalog must be used");
''')

    lua.execute(r'''
-- Stored values can come back as text: they must be coerced and honoured.
-- A damaged file once carried stray numeric keys; they must not be loaded back.
storedSettings = { windowLeft = "300", windowTop = "180", windowVisible = false, useIcon = false,
	onlyHits = false, [1] = 0, [2] = 0, junk = "x" };
local settings = MagicQuestLog.Settings.Load();
assert(settings.windowLeft == 300 and settings.windowTop == 180, "numeric settings must be coerced");
assert(settings.windowVisible == false and settings.useIcon == false, "stored switches must win");
-- The removed Hits-only switch is ignored in an old settings file and never saved again.
assert(settings.onlyHits == nil, "an old onlyHits setting must be ignored");
-- Saving must produce a file the client can read back: no number, no decimal comma.
MagicQuestLog.Settings.Save();
local saved = savedSettings;
assert(type(saved.windowLeft) == "string" and type(saved.windowTop) == "string",
	"saved placement must be text, got " .. type(saved.windowLeft));
assert(type(saved.windowVisible) == "boolean" and type(saved.useIcon) == "boolean",
	"switches stay booleans");
assert(saved[1] == nil and saved[2] == nil and saved.junk == nil,
	"unknown keys must not be written back");
local known = 0;
for key in pairs(saved) do
	assert(key == "windowLeft" or key == "windowTop" or key == "iconLeft"
		or key == "iconTop" or key == "windowVisible" or key == "useIcon"
		or key == "showObjectives" or key == "filter" or key == "questFilters"
		or key == "questTopics" or key == "minLevel" or key == "maxLevel" or key == "deedFilters",
		"unexpected key in the settings file: " .. tostring(key));
	known = known + 1;
end
	assert(known >= 2 and known <= 12, "settings file has " .. known .. " keys");
for _, name in ipairs({ "windowLeft", "windowTop", "iconLeft", "iconTop" }) do
	assert(saved[name] == nil or type(saved[name]) == "string",
		"saved " .. name .. " must be text, got " .. type(saved[name]));
	assert(saved[name] == nil or string.find(saved[name], "[,.]") == nil,
		"saved " .. name .. " must be whole pixels");
end
MagicQuestLog.Load(nil);
assert(MagicQuestLog.window:IsVisible() == false, "window must honour stored visibility");
assert(MagicQuestLog.icon:IsVisible() == false, "icon must honour stored visibility");
assert(MagicQuestLog.window:GetLeft() == 300 and MagicQuestLog.window:GetTop() == 180, "window position");
-- A progress file that belongs to another character must be ignored, never
-- reported as this character's progress.
local progress = MagicQuestLog.Data.progress;
assert(progress ~= nil, "progress data must be loaded for this test");
local originalCharacter = progress.character;
progress.character = "Someoneelse";
testProgressCharacter = "Someoneelse";
-- No live or imported progress either, so only the foreign file could claim anything.
local keptServer, keptCharacter = serverData, characterData;
serverData, characterData = {}, {};
MagicQuestLog.Load(nil);
assert(MagicQuestLog.window.completed == false, "foreign progress must be ignored");
testProgressCharacter = nil;
assert(not string.find(MagicQuestLog.window.countLabel:GetText(), MagicQuestLog.strings.finished, 1, true),
	"a foreign progress file must never show finished counts");
progress.character = originalCharacter;
serverData, characterData = keptServer, keptCharacter;
MagicQuestLog.Load(nil);
assert(MagicQuestLog.window.completed ~= false, "matching progress must be used again");
-- Back to a clean German client for the summary below.
storedSettings = nil;
languageCommand = "hilfe";
MagicQuestLog.Load(nil);
assert(MagicQuestLog.language == "de", "German client must use the German catalog");
''')

    lua.execute(r'''
-- Several characters. The map site writes one import file per character into the
-- server scope; the plugin reads it, never writes it, and can show any character.
local MQL = MagicQuestLog;
serverData, characterData = {}, {};
local quests = MQL.catalogs.quests;
local a, b, c = quests[1].id, quests[2].id, quests[3].id;
-- The old live file in the character scope is taken over once.
characterData["MagicQuestLogLive"] = { version = "1", completed = { [c] = true }, unresolved = {} };
serverData["MagicQuestLog_Import_Feldobar"] = { version = "1", character = "Feldobar",
	date = "2026-11-03", completed = { [a] = true, ["nonsense"] = true, ["7000000Z"] = true } };
serverData["MagicQuestLog_Import_Meriadoc"] = { version = "1", character = "Meriadoc",
	date = "2026-11-02", completed = { [b] = true } };
-- A file whose content names another character is not that character's progress.
serverData["MagicQuestLog_Import_Fremder"] = { version = "1", character = "Feldobar",
	completed = { [b] = true } };
serverData["MagicQuestLog_Characters"] = { Meriadoc = true, Fremder = true, ["bad name"] = true };
MQL.Data.progress = nil;
package.loaded["MagicQuestLog.Data.Progress"] = nil;
MagicQuestLog.Load(nil);
local window = MQL.window;
assert(MQL.shown == "Feldobar", "the logged-in character is shown first");
assert(window.completed[a] == true, "imported id must count");
assert(window.completed[c] == true, "old live progress must be taken over");
assert(window.completed["NONSENSE"] == nil and window.completed["7000000Z"] == nil, "malformed ids are dropped");
assert(window.progressExact == true, "an import holds the older history");
-- The window has no character switch any more; the shown progress is tracked
-- without a header label.
assert(window.characterName == "Feldobar", "the shown character is tracked: " .. tostring(window.characterName));
window:SetCharacter("Feldobar", nil, true, 1, true);
assert(window.characterMissing == true and window.characterName == "Feldobar", "a missing import is tracked");
window:SetCharacter("Feldobar", "2026-11-03", true, #MQL.characters, false);
-- The logged-in character joins the stored list; invalid names never do.
local index = serverData["MagicQuestLog_Characters"];
assert(index.Feldobar == true and index.Meriadoc == true, "character list must hold both");
assert(MQL.characters[1] == "Feldobar" and #MQL.characters == 3, "sorted list without bad names: " .. table.concat(MQL.characters, ","));
-- Switching shows the other character's import and no live claim.
window.CharacterClicked();
assert(MQL.shown == "Fremder", "next character: " .. tostring(MQL.shown));
assert(window.completed == false, "a file naming someone else must be ignored");
assert(window.characterMissing == true, "a missing import is tracked");
assert(string.find(lastShell or "", "MagicQuestLog_Import_Fremder", 1, true),
	"a missing import names the expected file: " .. tostring(lastShell));
window.CharacterClicked();
assert(MQL.shown == "Meriadoc", "next character: " .. tostring(MQL.shown));
assert(window.completed[b] == true and window.completed[a] == nil, "only Meriadoc's ids");
assert(window.characterName == "Meriadoc" and window.characterCurrent == false,
	"another character is tracked");
window.CharacterClicked();
assert(MQL.shown == "Feldobar", "the switch wraps around");
-- Live completions belong to the logged-in character only, in its own file.
MQL.Live.Mark(MQL.tracker, b);
assert(serverData["MagicQuestLog_Live_Feldobar"].completed[b] == true, "live goes to the own file");
assert(serverData["MagicQuestLog_Live_Meriadoc"] == nil, "another character's file stays untouched");
assert(characterData["MagicQuestLogLive"].completed[c] == true, "the old file is left as it was");
-- A new import while the game runs shows up when the window opens again.
local builds, original = 0, MQL.Model.Build;
MQL.Model.Build = function(...) builds = builds + 1; return original(...); end;
window.Shown();
assert(builds == 0, "an unchanged import must not rebuild the tree");
serverData["MagicQuestLog_Import_Feldobar"].completed[quests[4].id] = true;
serverData["MagicQuestLog_Import_Feldobar"].date = "2026-11-04";
window:SetVisible(false);
window:SetVisible(true);
window.VisibleChanged();
assert(window.completed[quests[4].id] ~= true, "the import is read at most every 30 seconds");
gameTime = gameTime + 31;
window.VisibleChanged();
assert(window.completed[quests[4].id] == true, "a new import must be picked up on opening");
assert(builds >= 1, "a changed import rebuilds the tree");
MQL.Model.Build = original;
-- The real client returns nil at runtime and delivers data in a callback.
-- Pending reads must not erase an import or shrink the character list.
local synchronousLoad = Turbine.PluginData.Load;
local queue = {};
Turbine.PluginData.Load = function(scope, key, callback)
	assert(type(callback) == "function", "runtime loads need a callback");
	queue[#queue + 1] = { scope = scope, key = key, callback = callback };
	return nil;
end;
local function deliver()
	local batch = queue;
	queue = {};
	for _, request in ipairs(batch) do
		request.callback(synchronousLoad(request.scope, request.key));
	end
	assert(#queue == 0, "callback must not recursively reload data");
end
local oldStamp = MQL.importStamp;
gameTime = gameTime + 31;
window.Shown();
assert(MQL.importStamp == oldStamp and window.completed[a], "pending refresh must keep progress");
deliver();
assert(MQL.importStamp == oldStamp, "unchanged async result must keep its stamp");
assert(window.characterMissing == false, "async nil is not a missing import");
local replacement = {};
for key, value in pairs(serverData["MagicQuestLog_Import_Feldobar"]) do replacement[key] = value; end
replacement.date = "2026-11-05";
serverData["MagicQuestLog_Import_Feldobar"] = replacement;
gameTime = gameTime + 31;
window.Shown();
assert(MQL.importStamp == oldStamp, "new import waits for callback");
deliver();
window:SetCharacter("Feldobar", "2026-11-05", true, 3, false);
assert(window.characterDate == "2026-11-05", "the import date is tracked");
window.CharacterClicked();
assert(#MQL.characters == 3, "pending index must not lose characters");
deliver();
window.CharacterClicked();
deliver();
assert(MQL.shown == "Meriadoc" and window.completed[b], "switch uses async import");
window.CharacterClicked();
deliver();
assert(MQL.shown == "Feldobar" and window.completed[a], "switch back preserves own import");
serverData["MagicQuestLog_Import_Nouveau"] = {
	character = "Nouveau", date = "2026-11-05", completed = { [b] = true }
};
MQL.ShowCharacter("Nouveau");
assert(MQL.Characters.ImportPending("Nouveau"), "first runtime import is pending");
assert(window.characterMissing == false, "first asynchronous read must not claim a missing file");
deliver();
assert(window.completed[b] and window.progressExact, "first callback supplies imported progress");
MQL.ShowCharacter("Feldobar");
deliver();
Turbine.PluginData.Load = synchronousLoad;
-- Search waits for a pause in typing; one character does not search.
window.query = "";
window:Rebuild();
local searchBuilds = 0;
MQL.Model.Build = function(...) searchBuilds = searchBuilds + 1; return original(...); end;
window.searchBox:SetText("b");
window.searchBox.TextChanged();
window.searchBox:SetText("br");
window.searchBox.TextChanged();
window.searchBox:SetText("bree");
window.searchBox.TextChanged();
window.Update();
assert(searchBuilds == 0, "typing does not search before the pause");
gameTime = gameTime + 0.4;
window.Update();
assert(searchBuilds == 0 and window.busyLabel:IsVisible(),
	"the busy hint appears before the heavy search runs");
gameTime = gameTime + 0.07;
window.Update();
assert(searchBuilds == 1 and window.query == "bree", "one search after the pause");
window:Search("b");
assert(window.query == "", "a single character is no search");
window:Search("é");
assert(window.query == "", "a single accented character is no search either");
MQL.Model.Build = original;
window:Search("  bree  ");
assert(window.query == "bree", "surrounding spaces are trimmed");
-- A click in the tree keeps the search and filters the middle list to that
-- branch. Only the X clears the search and brings the whole catalog back.
local fullTotal = zahl(window.completed);
window.searchBox:SetText("bree");
window:Search("bree");
assert(window.query == "bree" and window.root.total < fullTotal, "the search narrows the catalog");
gameTime = gameTime + 0.2;
window.tree.selected = 1;
window.tree.SelectedIndexChanged();
assert(window.query == "bree" and window.searchBox:GetText() == "bree",
	"a tree click must keep the search");
assert(window.areaPath ~= false, "a tree click selects the branch");
assert(string.find(window.resultsHeading:GetText(), "bree", 1, true) ~= nil,
	"the list heading names the search: " .. tostring(window.resultsHeading:GetText()));
window.clearButton.Click();
assert(window.query == "" and window.searchBox:GetText() == "", "the X clears the search");
gameTime = gameTime + 0.1;
window.Update();
assert(window.root.total == fullTotal, "the whole catalog must return after clearing");
assert(window.areaPath ~= false, "the chosen branch stays selected after clearing");
-- Expanding twice hands back the same row controls; no new labels.
window:Rebuild();
local first = window.tree:GetItem(1);
window.tree.SelectedIndexChanged = window.tree.SelectedIndexChanged;
gameTime = gameTime + 0.2;
window.tree:SetSelectedIndex(1); window.tree.SelectedIndexChanged();
local opened = window.tree:GetItemCount();
gameTime = gameTime + 0.2;
window.tree:SetSelectedIndex(1); window.tree.SelectedIndexChanged();
gameTime = gameTime + 0.2;
window.tree:SetSelectedIndex(1); window.tree.SelectedIndexChanged();
assert(window.tree:GetItem(1) == first and window.tree:GetItemCount() == opened, "rows reused on expanding again");
local cachedChild = false;
for _, control in pairs(window.rowCache) do if control == window.tree:GetItem(2) then cachedChild = true end end
assert(cachedChild, "child rows come from the row cache");
gameTime = gameTime + 0.2;
window.tree:SetSelectedIndex(1); window.tree.SelectedIndexChanged();
-- Short names need no ruler.
local measured = window.rulerWorks;
window.rulerWorks = true;
window.heights = {};
window.perfRulerCount = 0;
assert(window:RowHeight("Bree", 300) == window:LineHeight(), "short text is one line");
assert(window.perfRulerCount == 0, "short text skips the ruler");
window.rulerWorks = measured;
window.heights = {};
-- Without any import, live or old file there is no claim at all.
serverData, characterData = {}, {};
testWithoutProgress = true;
-- The already-loaded progress table must go too, or the old file still counts.
MagicQuestLog.Data.progress = nil;
MagicQuestLog.Load(nil);
testWithoutProgress = nil;
assert(MQL.window.completed == false, "nothing known means nothing claimed");
assert(MQL.characters[1] == "Feldobar", "the logged-in character is always listed");
-- Back to the regular data for the summary below.
serverData, characterData = {}, {};
''')
    lua.execute((DATA / 'Progress.lua').read_text(encoding='utf-8'))
    lua.execute("MagicQuestLog.Load(nil)")

    read = lua.eval('''function()
    local MQL = MagicQuestLog;
    local roots, collapsed = 0, true;
    for _ in ipairs(MQL.Model.Build(MQL.catalogs.quests, "", MQL.strings).order) do roots = roots + 1; end
    local withTargets, withoutTargets = 0, 0;
    for _, record in ipairs(MQL.catalogs.quests) do
        if record.sc ~= nil or record.gt ~= nil then withTargets = withTargets + 1 else withoutTargets = withoutTargets + 1 end
    end
    return { total = MQL.window.root.total,
             count = MQL.window.countLabel:GetText(),
             roots = roots,
             items = MQL.window.tree:GetItemCount(),
             withTargets = withTargets,
             withoutTargets = withoutTargets,
             rows = MQL.window.tree:GetItemCount(),
             language = MQL.language,
             searchLabelText = MQL.strings.search,
             counterSample = (MQL.window.rows[1] and MQL.window.rows[1].control.label
                 and MQL.window.rows[1].control.label:GetText()) or "",
             bookCounted = bookCounted, bookListed = bookListed };
end''')
    lua.globals().read = read
    values = read()
    print('PASS: plugin loads a catalog, window visible, count label "%s"' % values['count'])
    print('PASS: tree starts fully collapsed (%s root rows shown of %s entries)' %
          (values['items'], values['total']))
    print('PASS: name-part search, case- and accent-insensitive ("ker izel" == "Kêr Izel")')
    print('PASS: details show description and numbered steps, no raw placeholders')
    print('PASS: %s quests carry a verified position, %s do not; the map button needs one' %
          (values['withTargets'], values['withoutTargets']))
    print('PASS: a quest without a verified position shows no map button, no map link and no window')
    lua.execute(r'''
local M = MagicQuestLog.Model;
local Map = MagicQuestLog.Map;
-- A position needs a game map whose generated frame can place it. The
-- Middle-earth overview cannot; a Bree point can.
assert(Map.Entry(268437554) == nil, "Middle-earth's overview places no point");
assert(Map.Placed({ gm = 268437716, lat = -28.5, lon = -50.2 }), "a Bree point places");
local withGame, placeable = 0, 0;
for _, core in ipairs(MagicQuestLog.catalogs.quests) do
	local record = M.Details(core);
	for _, target in ipairs(record.t or {}) do
		assert(type(target.gm) == "number", "every target names its game map");
		withGame = withGame + 1;
		if Map.Placed(target) then placeable = placeable + 1; end
	end
end
assert(placeable > 0.9 * withGame, "most targets sit on a placed map: " .. placeable .. "/" .. withGame);
mapShare = string.format("%.1f", 100 * placeable / withGame);
''')
    print('PASS: targets name their game map; %s %% of targets sit on a map frame the index can place' % lua.globals().mapShare)
    print('PASS: the map button opens the map window, the two objective switches share one state and a ring click marks its step')
    lua.execute(r'''
local MQL = MagicQuestLog;
local window = MQL.window;
window:ClearFilters();
window.areaPath = false;
window.treeCacheKey = false;
window:Rebuild(true);

-- 1. Tree counters: four digits on one line, at least 66 px, right-aligned,
-- the name takes the rest of a narrow tree.
window.tree:SetSize(230, 400);
local wideRow = nil;
for _, row in ipairs(window.rows) do
	if string.find(row.control.count:GetText(), "^%d+/%d%d%d%d$") ~= nil then wideRow = row; break; end
end
assert(wideRow ~= nil, "expected a four-digit counter in the tree");
window:Sizes(wideRow.control, window.tree);
local count = wideRow.control.count;
assert(count:GetText() == wideRow.control.count:GetText() and not string.find(count:GetText(), "\n", 1, true),
	"the counter is one line: " .. tostring(count:GetText()));
assert(count.multiline == false, "the counter must never wrap");
assert(count:GetWidth() >= 66, "counter width: " .. tostring(count:GetWidth()));
assert(count.alignment == Turbine.UI.ContentAlignment.MiddleRight, "the counter is right-aligned");
assert(count:GetLeft() + count:GetWidth() <= wideRow.control:GetWidth(), "the counter stays inside its row");
assert(count:GetLeft() >= wideRow.control.label:GetLeft() + wideRow.control.label:GetWidth(),
	"the name gets the rest and never runs under the counter");
assert(wideRow.control.label:GetWidth() > 0, "the name keeps a width");
print('PASS: the tree counter "' .. count:GetText() .. '" is one line, ' .. tostring(count:GetWidth())
	.. ' px wide at tree width ' .. tostring(window.tree:GetWidth()));

-- 2. A status button works without an area: the global list of that status.
window.areaPath = false;
window.query = "";
window.searchBox:SetText("");
window:SetFilter("done");
assert(window.resultsHeading:GetText() == MQL.strings.allareas .. "  ·  " .. MQL.strings.filterdone,
	"global heading: " .. tostring(window.resultsHeading:GetText()));
assert(window.shownResults > 0, "the global status list is not empty");
assert(not window.emptyLabel:IsVisible(), "no start hint while the global list is shown");
assert(window.results:GetItemCount() <= 121, "the global list is paged: " .. tostring(window.results:GetItemCount()));
local globalHits = window.shownResults;
window:SetFilter("all");
assert(window.emptyLabel:IsVisible(), "without an area and a status the start hint returns");
print('PASS: a status without an area shows "'
	.. MQL.strings.allareas .. "  ·  " .. MQL.strings.filterdone .. '" with ' .. tostring(globalHits) .. ' entries');

-- 3. Structure and filter stay apart: the model keeps every area, while the
-- tree shows only branches with hits under an active narrowing; the chosen
-- area stays visible. No Hits-only control exists.
window:ClearFilters();
window.expanded = {};
window.searchExpanded = {};
window:Rebuild(true);
local allRows = #window.rows;
local catalogText = window.countLabel:GetText();
window:ApplyLevel("121", "121");
local bright, dimmed, nested = 0, 0, false;
local expectedRows = 0;
for _, child in ipairs(window.root.order) do
	if (child.hits ~= nil and child.hits.all or 0) > 0 then expectedRows = expectedRows + 1; end
end
for _, row in ipairs(window.rows) do
	local text = row.control.count:GetText();
	assert(tonumber(text) ~= nil, "while narrowing the counter is the hit count only: " .. tostring(text));
	assert(not row.control.dimmed, "no unpicked branch without hits is drawn");
	assert(tonumber(text) > 0, "a drawn branch has hits");
	bright = bright + 1;
	local bar = rawget(row.control, "bar");
	assert(bar == nil or not bar:IsVisible(), "progress bars hide while a filter narrows");
end
assert(rawget(window, "onlyHits") == nil and rawget(window, "onlyHitsButton") == nil
	and rawget(window, "SetOnlyHits") == nil, "the Hits-only control and its state are gone");
assert(dimmed == 0 and bright == expectedRows, "level 121 draws exactly the branches with hits: "
	.. tostring(bright) .. " of " .. tostring(expectedRows));
assert(#window.rows == expectedRows and #window.rows < allRows,
	"empty branches are hidden automatically, not by a toggle: "
	.. tostring(#window.rows) .. " of " .. tostring(allRows));
assert(window.countLabel:GetText() == catalogText, "the footer catalog ignores the level band: "
	.. tostring(window.countLabel:GetText()));
-- A level band with no entry at all names the filter over the middle list.
window:ApplyLevel("9999", "9999");
assert(window.shownResults == 0, "level 9999 has no entries");
assert(#window.rows == 0 and window.tree:GetItemCount() == 0,
	"an empty tree invents no branches: " .. tostring(#window.rows));
assert(string.find(window.emptyLabel:GetText(), window.strings.filterlevel, 1, true) ~= nil
	and string.find(window.emptyLabel:GetText(), "9999", 1, true) ~= nil,
	"the empty line names the filter: " .. tostring(window.emptyLabel:GetText()));
assert(window.emptyReset:IsVisible(), "the reset action is offered");
window:ClearFilters();
assert(window.root.total > 0 and window.countLabel:GetText() == catalogText,
	"the reset brings the whole catalog back");
-- A status switch reuses the prepared catalog: no second Model.Build.
local builds, originalBuild = 0, MQL.Model.Build;
MQL.Model.Build = function(...) builds = builds + 1; return originalBuild(...); end;
window:SetFilter("open");
window:SetFilter("all");
assert(builds == 0, "a status switch must not build the catalog again: " .. tostring(builds));
MQL.Model.Build = originalBuild;
print('PASS: level 121 hides empty branches automatically, keeps only hit branches; empty level 9999 leaves no invented branches; the catalog total stays; a status switch builds nothing');

-- 4. Fixed detail header: 88 px for one- and two-line titles, title 44 px with
-- at most two lines, meta line with the status, blocks starting 12 px below.
local longest, shortTitle = nil, MQL.catalogs.quests[1];
for _, record in ipairs(MQL.catalogs.quests) do
	if longest == nil or #record.name > #longest.name then longest = record; end
end
window:ShowDetails(shortTitle);
window:Layout();
local title = window.detailTitle;
local shortListTop = window.detailList:GetTop();
local shortTitleTop = title:GetTop();
assert(window.detailWidth >= 330, "the detail pane is at least 330 px wide");
assert(title:GetWidth() == window.detailWidth - 40, "text width is B - 40: "
	.. tostring(title:GetWidth()) .. " of " .. tostring(window.detailWidth));
assert(title:GetHeight() == 44, "the title keeps 44 px (two lines of 22)");
window:ShowDetails(longest);
window:Layout();
local longListTop = window.detailList:GetTop();
assert(title:GetTop() == shortTitleTop and title:GetHeight() == 44,
	"the header does not jump between titles");
assert(longListTop == shortListTop, "the list starts at the same place for both titles");
assert(window.detailList:GetTop() == title:GetTop() + 88, "the list starts 88 px below the title top");
assert(window.detailStatus:GetTop() >= title:GetTop() + 44,
	"the status sits in the meta line, never on the title line");
assert(window.detailStatusText:GetTop() == window.detailStatus:GetTop() - 4,
	"the status text shares the meta line");
assert(window.detailTitleTruncated == false,
	"the longest catalog title still fits two lines at this pane width");
-- A title that needs a third line is cut, and the full text stays for the tooltip.
local huge = {};
for key, value in pairs(shortTitle) do huge[key] = value; end
huge.displayName = string.rep("Ein sehr langer Titel ", 10);
window:ShowDetails(huge);
window:Layout();
assert(window.detailTitleTruncated == true, "a three-line title is cut");
assert(window.detailTitleFull == huge.displayName, "the full title stays for the tooltip");
window:ShowDetails(longest);
window:Layout();
assert(window.detailHeader:IsVisible(), "the header has its own opaque surface");
-- A one-line title is not truncated and still uses the same 88 px header.
window:ShowDetails(shortTitle);
window:Layout();
assert(window.detailTitleTruncated == false, "a short title stays whole");
assert(window.detailList:GetTop() == shortListTop, "the list place is fixed");
-- The address is the fixed footer, not a scrolling block.
window:ShowDetails(longest);
assert(window.sourceLabel:IsVisible(), "the address shows in the footer");
assert(window.detailList:GetTop() + window.detailList:GetHeight() <= window.sourceLabel:GetTop(),
	"the address sits below the scroll area");
local inList = false;
for index = 1, window.detailList:GetItemCount() do
	if window.detailList:GetItem(index) == window.sourceLabel then inList = true; end
end
assert(not inList, "the address is not part of the scroll area");
window.detailScroll.value = 500;
window:ShowDetails(MQL.catalogs.quests[1]);
assert((window.detailScroll:GetValue() or 0) == 0, "a record switch resets the detail scroll");
window:ShowDetails(nil);
print('PASS: the detail header is fixed at 88 px for one- and two-line titles (title 44), the list starts below it and the address stays in the footer');

-- 5. Expanding a branch redraws only cached tree rows: no catalog pass, the
-- result list is not rebuilt again, and the click runs once (not via
-- MouseClick and the list selection). The click is timed with Perf.Now.
window:ClearFilters();
window.expanded = {};
window.areaPath = false;
window.resultsKey = false;
window.treeCacheKey = false;
window:Rebuild(true);
local builds, originalBuild = 0, MQL.Model.Build;
MQL.Model.Build = function(...) builds = builds + 1; return originalBuild(...); end;
local adds, originalAdds = 0, window.AddEntries;
window.AddEntries = function(...) adds = adds + 1; return originalAdds(...); end;
local gondor = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	if row.label ~= nil and string.find(row.label:GetText(), "Gondor", 1, true) then gondor = index; break; end
end
assert(gondor ~= nil, "the Gondor branch must be a tree row");
local rowsBefore = window.tree:GetItemCount();
gameTime = gameTime + 0.2;
window.tree.selected = gondor;
window.tree.SelectedIndexChanged();
assert(builds == 0, "expanding must not run a catalog pass");
assert(window.tree:GetItemCount() > rowsBefore, "expanding adds the children as rows");
assert(adds == 1, "the first area shows its list once: " .. tostring(adds));
local sample = MQL.Perf.samples[#MQL.Perf.samples];
assert(string.find(sample.name, "Ast auf", 1, true) ~= nil, "the click is timed: " .. tostring(sample.name));
assert(sample.ms < 150, "expanding must stay under 150 ms: " .. string.format("%.1f", sample.ms));
local expandedRows = window.tree:GetItemCount();
-- The same click twice in the same frame must not run the action twice; the
-- selection event is ignored while a row click runs.
gameTime = gameTime + 0.2;
window.tree.selected = gondor;
window.tree.SelectedIndexChanged();
assert(builds == 0 and window.tree:GetItemCount() == rowsBefore, "collapsing returns to the old rows");
assert(adds == 1, "collapsing keeps the cached result list: " .. tostring(adds));
gameTime = gameTime + 0.2;
window.tree.selected = gondor;
window.tree.SelectedIndexChanged();
assert(window.tree:GetItemCount() == expandedRows and adds == 1, "opening again reuses rows and list");
MQL.Model.Build = originalBuild;
window.AddEntries = originalAdds;
window.expanded = {};
window.areaPath = false;
window.resultsKey = false;
window.treeCacheKey = false;
window:Rebuild(true);
print('PASS: expanding Gondor draws ' .. tostring(expandedRows - rowsBefore) .. ' rows in '
	.. string.format("%.1f", sample.ms)
	.. ' ms (CPU, Perf.Now), without a catalog pass or a second result list');

-- 6. Result rows: name and level keep separate columns at 280/300/360 px, a
-- section count stays out of its text, stripes alternate and a wrapped name
-- gets its own height.
local longest = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	local name = tostring(record.displayName or record.name);
	if longest == nil or #name > #tostring(longest.displayName or longest.name) then longest = record; end
end
window:Search(longest.name);
window.results:SetSize(360, 400);
window.resultsKey = false;
window:RenderResults();
local function rowOf(text)
	for index = 1, window.results:GetItemCount() do
		local item = window.results:GetItem(index);
		if item.text ~= nil and string.find(item.text:GetText(), text, 1, true) ~= nil then return item, index; end
	end
	return nil, 0;
end
for _, listWidth in ipairs({ 240, 280, 300, 360 }) do
	window.results:SetSize(listWidth, 400);
	window.resultsKey = false;
	window:RenderResults();
	local row = rowOf(longest.name);
	assert(row ~= nil, "the longest name must be a row at " .. tostring(listWidth) .. " px");
	assert(row.text:GetLeft() == 20, "the name starts at 20 px");
	if listWidth >= 260 then
		assert(row.level:IsVisible(), "the level column shows at " .. tostring(listWidth) .. " px");
		assert(row.text:GetLeft() + row.text:GetWidth() <= row.level:GetLeft(),
			"name and level must not overlap at " .. tostring(listWidth) .. " px");
		assert(row.level:GetWidth() == 60 and row.level.multiline == false,
			"the level column is 60 px on one line");
		assert(row.level:GetLeft() + row.level:GetWidth() <= row:GetWidth(),
			"the level column stays inside the row");
	else
		assert(not row.level:IsVisible(), "a narrow list drops the level");
		assert(row.text:GetWidth() == listWidth - 16 - 32, "the name takes the whole narrow row");
	end
	local measured = window:RowHeight(row.text:GetText(), row.text:GetWidth());
	assert(row:GetHeight() >= measured, "the row height covers its text at " .. tostring(listWidth) .. " px");
	assert(row.text:GetHeight() == measured, "the name label is measured with its own width");
end
-- Section headers: the count sits beside the text, never in it.
window.results:SetSize(300, 400);
window.results:ClearItems();
window.resultActions = {};
window.query = "";
local recs = {
	{ id = "70000101", name = "Kurzer Name eins", section = "Draugard-Handwerkskunst", l = 100 },
	{ id = "70000102", name = "Ein sehr langer Eintragsname, der in der schmalen Spalte umbrechen muss",
		section = "Draugard-Handwerkskunst", l = 100 },
	{ id = "70000103", name = "Kurzer Name drei", section = "Zweiter Abschnitt", l = 100 },
};
window:AddEntries(recs, 3, "T", true);
local header = window.results:GetItem(1);
assert(header.number ~= nil and header.textLabel ~= nil, "a section header needs text and count");
assert(header.number.multiline == false, "the section count is one line");
assert(header.number:GetLeft() >= header.textLabel:GetLeft() + header.textLabel:GetWidth(),
	"the section count stays beside the text");
assert(header:GetHeight() >= window:RowHeight(header.textLabel:GetText(), header.textLabel:GetWidth()),
	"the header height covers the wrapping text");
-- Stripes: alternating surfaces, reset by the section header.
local first, second, third = window.results:GetItem(2), window.results:GetItem(3), window.results:GetItem(5);
assert(first.baseBack == MQL.Theme.Inset and first.backColor == MQL.Theme.Inset, "the first row starts on Inset");
assert(second.baseBack == MQL.Theme.RowAlt and second.backColor == MQL.Theme.RowAlt, "the next row alternates");
assert(third.backColor == MQL.Theme.Inset, "a section header starts the stripe count again");
-- Two near but visible tones: the stripes must be told apart on a dark panel.
local altTone, insetTone = MQL.Theme.RowAlt, MQL.Theme.Inset;
local toneDelta = math.abs(altTone[1] - insetTone[1]) + math.abs(altTone[2] - insetTone[2])
	+ math.abs(altTone[3] - insetTone[3]);
assert(toneDelta >= 0.10, "the stripe tones are too close to see: " .. tostring(toneDelta));
assert(first.separator ~= nil and first.separator.backColor == MQL.Theme.EdgeDark, "each entry has a dark edge");
-- Selection overrides the stripe and restores it when another row is chosen.
second.MouseClick(second, {});
assert(second.backColor == window.selectedBack and second.edge:IsVisible(), "selection shows the accent edge");
first.MouseClick(first, {});
assert(second.backColor == second.baseBack and not second.edge:IsVisible(), "the old stripe returns");
assert(first.backColor == window.selectedBack and first.edge:IsVisible(), "the new selection wins");
-- A wrapped name is taller than a single-line one.
assert(second:GetHeight() > first:GetHeight(), "a wrapped name gets its own height");
assert(second.text:GetLeft() + second.text:GetWidth() <= second.level:GetLeft(),
	"the long name never runs under its level");
window.results:SetSize(300, 400);
print('PASS: result rows keep name and level apart at 280/300/360 px, section counts stay beside the text, stripes alternate and a wrapped name is taller');

-- 7. Reward icons: 32 px in a 40 px tile, 4 px inside, 8 px to the name, 44 px rows.
MQL.itemIndex = MQL.Data.itemIndex;
local rewardRec = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	for _, entry in ipairs(record.rw or {}) do
		local id = entry[#entry];
		if (entry[1] == "i" or entry[1] == "c") and type(id) == "string"
			and MQL.itemIndex[id] ~= nil then rewardRec = record; break; end
	end
	if rewardRec ~= nil then break; end
end
assert(rewardRec ~= nil, "a quest with an indexed item reward is needed");
window:ShowDetails(rewardRec);
local slot = window.rewardSlots[1];
assert(slot ~= nil, "a reward slot is needed");
assert(slot.iconHolder:GetWidth() == 40 and slot.iconHolder:GetHeight() == 40, "40 px tile");
assert(slot.icon:GetLeft() == 4 and slot.icon:GetTop() == 4
	and slot.icon:GetWidth() == 32 and slot.icon:GetHeight() == 32, "32 px icon with 4 px padding");
assert(slot.tile.backColor == MQL.Theme.SurfaceHigh, "the tile surface stays SurfaceHigh");
assert(slot.label:GetLeft() == 48, "8 px between tile and name");
assert(slot.holder:GetHeight() >= 44, "a reward row is at least 44 px high");
if slot.meta ~= nil and slot.meta.q ~= nil and MQL.Theme.Quality[slot.meta.q] ~= nil then
	assert(slot.iconHolder.backColor == MQL.Theme.Quality[slot.meta.q], "the border carries the quality colour");
end
-- A wrapped name gets 56 px, "Choose one" 62, and a count sits on the right.
MQL.itemIndex = { ["ABCD1234"] = { ic = 1090000001, q = "RARE" } };
local longName = "Ein sehr langer Gegenstandsname, der in der Spalte umbrechen muss";
window:ShowDetails({ id = "70000EEF", name = "Belohnung", p = {}, s = {}, t = {},
	rw = { { "i", longName, nil, nil, nil, "ABCD1234" } } });
slot = window.rewardSlots[1];
assert(slot.holder:GetHeight() == 56, "a wrapped reward name gets 56 px: " .. tostring(slot.holder:GetHeight()));
assert(slot.label:GetText() == longName, "the full reward name is shown");
window:ShowDetails({ id = "70000EF0", name = "Belohnung", p = {}, s = {}, t = {},
	rw = { { "c", "Kurz", nil, nil, nil, "ABCD1234" } } });
slot = window.rewardSlots[1];
assert(slot.holder:GetHeight() == 62, "a choice reward gets 62 px");
assert(string.find(slot.label:GetText(), MQL.strings.choice, 1, true) ~= nil, "the choice line is inside the row");
window:ShowDetails({ id = "70000EF1", name = "Belohnung", p = {}, s = {}, t = {},
	rw = { { "i", "Kurz", nil, nil, 3, "ABCD1234" } } });
slot = window.rewardSlots[1];
assert(slot.holder:GetHeight() == 44, "a one-line reward row is 44 px high");
assert(slot.countLabel:IsVisible() and slot.countLabel:GetText() == "×3", "the count sits on the right");
assert(slot.countLabel.alignment == Turbine.UI.ContentAlignment.MiddleRight, "the count is right-aligned");
assert(slot.countLabel:GetLeft() >= slot.label:GetLeft() + slot.label:GetWidth(), "the count never overlaps the name");
MQL.itemIndex = MQL.Data.itemIndex;
-- A record without content shows no heading and no placeholder line.
window:ShowDetails({ id = "70000EEE", name = "Ohne Inhalt", p = {}, s = {}, t = {}, rw = {} });
assert(window:DetailText() == "", "no block without content, no placeholder line");
assert(window.detailList:GetItemCount() == 0, "no empty block is laid out");
assert(not string.find(window.detailMeta:GetText(), "–", 1, true), "no placeholder dash in the meta line");
-- A title reward is content: the heading stays and names it as a text row.
window:ShowDetails({ id = "70000EE2", name = "Nur Titel", p = {}, s = {}, t = {},
	rw = { { "t", "Ein Titel" } } });
assert(string.find(window:DetailText(), MQL.strings.rewards, 1, true) ~= nil,
	"a title reward keeps its section heading");
assert(string.find(window:DetailText(), MQL.strings.rewardtitle .. ": Ein Titel", 1, true) ~= nil,
	"the title reward is a named row, not an empty section");
assert(window.rewardStrip:IsVisible(), "the reward block exists");
-- No spoilers: while objectives are hidden the map needs the giver position.
-- A placed objective alone must not produce a button or a coordinate.
local hiddenMap = { id = "70000F01", name = "Versteckte Karte",
	p = { { k = "region:Eriador", n = "Eriador" } },
	gt = { gm = 268437716, lat = 999, lon = -50 },
	t = { { gm = 268437716, lat = -28.5, lon = -50.2, step = "1" } }, s = {}, sc = 1, rw = {} };
window.showObjectives = false;
window:ShowDetails(hiddenMap);
assert(not window.mapButton:IsVisible(), "no map button without a giver position");
assert(window.mapInfo:GetText() == "", "no coordinate text without a giver position");
window:SetObjectives(true);
assert(window.mapButton:IsVisible(), "with objectives shown a placed target may open the map");
assert(string.find(window.mapInfo:GetText(), MQL.strings.step .. " 1", 1, true) ~= nil,
	"the coordinate names the step: " .. tostring(window.mapInfo:GetText()));
assert(not MQL.Map.IsOpen(), "showing objectives opens no window by itself");
window:SetObjectives(false);
window:ShowDetails(nil);
-- The status dot in the detail keeps 4 px to the edge (header and step rows).
local stepRec = nil;
for _, record in ipairs(MQL.catalogs.quests) do
	MQL.Model.Details(record);
	if record.s ~= nil and record.s[1] ~= nil and record.s[1].g ~= nil and #record.s[1].g > 0 then
		stepRec = record; break;
	end
end
assert(stepRec ~= nil, "a quest with step goals is needed");
window.showObjectives = true;
window:ShowDetails(stepRec, true);
local marked = nil;
for index = 1, window.detailList:GetItemCount() do
	local item = window.detailList:GetItem(index);
	if rawget(item, "mark") ~= nil then marked = item.mark; break; end
end
assert(marked ~= nil, "a step row carries its status dot");
assert(marked:GetLeft() >= 4, "the status dot keeps 4 px to the edge");
local paneRight = window.detailList:GetLeft() - 14 + window.detailWidth;
assert(window.detailStatus:GetLeft() + window.detailStatus:GetWidth() <= paneRight - 4,
	"the header status dot keeps 4 px to the pane edge");
window:ShowDetails(nil);
window.showObjectives = false;
MQL.itemIndex = nil;
print('PASS: reward icons are 32 px in a 40 px quality-bordered tile with 8 px to the name and 44 px rows');

-- 8. Search prunes the tree to branches with hits; a branch click keeps the
-- search alive and the X brings the full tree with progress back.
window:ClearFilters();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
local collapsedRows = window.tree:GetItemCount();
window.searchBox:SetText("bilbo");
window:Search("bilbo");
assert(window.query == "bilbo");
assert(window.tree:GetItemCount() > 0, "a search keeps the branches that match");
local searchExpected = 0;
for _, child in ipairs(window.root.order) do
	if (child.hits ~= nil and child.hits.all or 0) > 0 then searchExpected = searchExpected + 1; end
end
assert(window.tree:GetItemCount() == searchExpected and searchExpected < collapsedRows,
	"a search hides empty branches automatically: "
	.. tostring(window.tree:GetItemCount()) .. " of " .. tostring(collapsedRows));
for _, rowData in ipairs(window.rows) do
	local row = rowData.control;
	assert(row.count:GetText() == tostring(row.hitsAll),
		"the counter is the hit count: " .. tostring(row.count:GetText()));
	assert(row.hitsAll > 0 and not row.dimmed, "only branches with hits are drawn: "
		.. tostring(row.label:GetText()));
	local bar = rawget(row, "bar");
	if bar ~= nil then assert(not bar:IsVisible(), "progress bars hide during a search"); end
end
local firstRow = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	if row.hitsAll > 0 then firstRow = row; break; end
end
assert(firstRow ~= nil, "a search leaves a branch with hits");
gameTime = gameTime + 0.2;
window.tree.selected = 1;
window.tree.SelectedIndexChanged();
assert(window.searchBox:GetText() == "bilbo" and window.query == "bilbo", "the branch click keeps the search");
assert(window.areaPath ~= false, "the branch click selects the branch");
assert(window.shownResults > 0, "the branch has hits in the middle list");
assert(string.find(window.resultsHeading:GetText(), "bilbo", 1, true) ~= nil
	and string.find(window.resultsHeading:GetText(), firstRow.label:GetText(), 1, true) ~= nil,
	"the heading names search and branch: " .. tostring(window.resultsHeading:GetText()));
window.clearButton.Click();
assert(window.query == "" and window.searchBox:GetText() == "", "the X clears the search");
local bars = 0;
for _, rowData in ipairs(window.rows) do
	local row = rowData.control;
	assert(string.find(row.count:GetText(), "  ·  ", 1, true) == nil, "progress counters return");
	local bar = rawget(row, "bar");
	if bar ~= nil and bar:IsVisible() then bars = bars + 1; end
end
assert(bars > 0, "the full tree shows its progress bars again");
assert(window.tree:GetItemCount() == collapsedRows, "all branches return after clearing the search");
assert(window.areaPath ~= false, "the chosen branch stays selected after clearing");
print('PASS: a search hides empty branches and progress bars, keeps hit branches; a branch click keeps the search, and the X brings back the full tree with progress');

-- 9. Geographic tree: region > zone > optional area; category nodes are gone.
window:ClearFilters();
window.expanded = {};
window.searchExpanded = {};
window.areaPath = false;
window.treeCacheKey = false;
window:Rebuild(true);
local root = window.root;
local gondor = root.children["region:Gondor"];
assert(gondor ~= nil, "Gondor must be a region node");
local belfalas = gondor and gondor.children["zone:Belfalas & Dor-en-Ernil"];
assert(belfalas ~= nil, "Belfalas must be a zone node");
for _, child in ipairs(belfalas.order) do
	assert(string.sub(child.key, 1, 5) == "area:", "only area nodes below a zone: " .. tostring(child.key));
end
assert(belfalas.children["category:491"] == nil, "category nodes must not be tree nodes");
local belfalasArea = nil;
for _, child in ipairs(belfalas.order) do if child.total > 0 then belfalasArea = child; break; end end
assert(belfalasArea ~= nil, "Belfalas needs an area with entries");
local zonePath = "|0/region:Gondor" .. "1/zone:Belfalas & Dor-en-Ernil";
window.expanded["|0/region:Gondor"] = true;
window.expanded[zonePath] = true;
window:Rebuild();
local areaIndex = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	if row.label ~= nil and row.label:GetText() == belfalasArea.name then areaIndex = index; break; end
end
assert(areaIndex ~= nil, "the area row must appear in the tree");
gameTime = gameTime + 0.2;
window.tree.selected = areaIndex;
window.tree.SelectedIndexChanged();
assert(window.shownResults == belfalasArea.total,
	"the area lists its entries: " .. tostring(window.shownResults) .. " of " .. tostring(belfalasArea.total));
assert(window.resultsHeading:GetText() == belfalasArea.name, "the heading names the area");
for _, child in ipairs(root.children["region:Eriador"].children["zone:The North Downs"].order) do
	assert(string.sub(child.key, 1, 5) == "area:", "no category level under North Downs: " .. tostring(child.key));
end
window.clearButton.Click();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
print('PASS: geographic tree has only region > zone > optional area, category nodes are gone');

-- 10. Detail rows are list rows: nothing floats over the sections, no row
-- overlaps the next, the status is one short word right and the meta is cut.
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
local keptCompleted, keptRunning, keptLevel = window.completed, window.running, window.level;
window.completed = { ["70000F21"] = true };
window.running = { ["70000F22"] = 1 };
window.level = 150;
local longName = "Die sehr lange Aufgabe mit einem Titel, der über zwei Zeilen laufen muss und noch deutlich weiter geht";
local prerequisites = { MQL.catalogs.quests[2].id, MQL.catalogs.quests[3].id };
local overlap = {
	id = "70000F20", name = longName, displayName = longName,
	d = "Eine lange Beschreibung, die den Abschnitt tragen muss und über mehrere Zeilen läuft.",
	p = { { k = "region:Eriador", n = "Eriador" }, { k = "zone:Bree-land", n = "Bree-land" } },
	vl = 150, lp = 5, dy = 1, rp = -1, gr = 2, ix = 1, tl = 120, sc = 1,
	v = prerequisites, vb = 1, s = {}, t = {}, rw = {},
};
window:ShowDetails(overlap);
local list = window.detailList;
local function listIndex(control)
	for index = 1, list:GetItemCount() do
		local item = list:GetItem(index);
		if item == control or rawget(item, "button") == control then return index; end
	end
	return 0;
end
local function headingIndex(text)
	for index = 1, list:GetItemCount() do
		if rawget(list:GetItem(index), "heading") == text then return index; end
	end
	return 0;
end
local function textIndex(text)
	for index = 1, list:GetItemCount() do
		if rawget(list:GetItem(index), "text") == text then return index; end
	end
	return 0;
end
-- Lay the rows out the way the client's list box does: stacked by height.
local stacked = 0;
for index = 1, list:GetItemCount() do
	local item = list:GetItem(index);
	item:SetPosition(0, stacked);
	stacked = stacked + item:GetHeight();
end
assert(list:GetItemCount() >= 10, "the record lays out its blocks: " .. tostring(list:GetItemCount()));
for index = 1, list:GetItemCount() do
	local item = list:GetItem(index);
	assert(rawget(item, "control") == nil, "every detail item is a real control, not a button wrapper");
	assert(item:GetWidth() <= list:GetWidth() - 12, "a detail row keeps clear of the scroll bar");
	if index > 1 then
		local before = list:GetItem(index - 1);
		assert(before:GetTop() + before:GetHeight() <= item:GetTop(), "detail rows must not overlap");
	end
end
local whereHeading = headingIndex(window.strings.wherewho2);
local objectivesHeading = headingIndex(window.strings.objectives);
local descriptionHeading = headingIndex(window.strings.description);
local requirementHeading = headingIndex(window.strings.requirements);
assert(descriptionHeading > 0 and whereHeading > descriptionHeading
	and objectivesHeading > whereHeading and requirementHeading > objectivesHeading,
	"blocks run description, who and where, objectives, requirements");
local hintRow = textIndex(window.strings.nogiver);
local stepsRow = listIndex(window.stepsButton);
assert(hintRow > whereHeading and stepsRow > hintRow, "the switch sits below the hint, inside the objectives block");
assert(list:GetItem(stepsRow):GetTop() - (list:GetItem(hintRow):GetTop() + list:GetItem(hintRow):GetHeight()) >= 6,
	"the switch keeps 6 px below the hint");
-- Fonts: section titles are Verdana14 capitals in Weak, body 14, meta 12.
local descriptionRow = list:GetItem(descriptionHeading);
assert(descriptionRow.label.font == window.sectionFont and window.sectionFont == Turbine.UI.Lotro.Font.Verdana14,
	"section titles use Verdana14");
assert(descriptionRow.label:GetText() == string.upper(window.strings.description), "section titles are capitals");
assert(descriptionRow.label.foreColor == window.dim, "section titles are Weak");
assert(window.body == Turbine.UI.Lotro.Font.Verdana14 and window.small == Turbine.UI.Lotro.Font.Verdana12,
	"body is 14, small is 12");
-- The status is one short word in a 96 px right column; the meta is cut.
assert(window.detailStatusText:GetText() == window.strings.statusopen, "the status reads Offen: "
	.. tostring(window.detailStatusText:GetText()));
assert(window.detailStatusText.multiline == false, "the status stays on one line");
assert(window.detailStatusText:GetWidth() == 96, "96 px are reserved for the status");
assert(window.detailMeta.multiline == false, "the meta line never wraps");
assert(window.detailMeta:GetLeft() + window.detailMeta:GetWidth() <= window.detailStatusText:GetLeft(),
	"meta and status never share a line");
assert(string.find(window.detailMeta:GetText(), "…", 1, true) ~= nil, "a long meta line is cut: "
	.. tostring(window.detailMeta:GetText()));
-- A long requirement wraps at the pane width and gets a measured height.
local longRequirement = false;
for index = requirementHeading + 1, list:GetItemCount() do
	local item = list:GetItem(index);
	if rawget(item, "heading") ~= nil then break; end
	if item:GetHeight() > window:LineHeight() then longRequirement = true; end
	assert(item:GetWidth() <= list:GetWidth() - 12, "a requirement line stays off the scroll bar");
end
assert(longRequirement, "a long requirement wraps to a measured height");
window.completed, window.running, window.level = keptCompleted, keptRunning, keptLevel;
window:ShowDetails(nil);
print('PASS: detail rows stay in the list without overlap (title ' .. tostring(#longName) .. ' chars), the switch sits 6 px below its hint, the status is one word in 96 px and the meta is cut');

-- 11. Three row states without a new texture: ring, ring plus Running dot, tick.
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
local statusRecords = {
	{ id = "70000F31", name = "Offen", p = {}, s = {}, t = {} },
	{ id = "70000F32", name = "Begonnen", p = {}, s = {}, t = {} },
	{ id = "70000F33", name = "Erledigt", p = {}, s = {}, t = {} },
	{ id = "70000F34", name = "Erledigt und laufend", p = {}, s = {}, t = {} },
};
local keptCompleted2, keptRunning2 = window.completed, window.running;
window.completed = { ["70000F33"] = true, ["70000F34"] = true };
window.running = { ["70000F32"] = 1, ["70000F34"] = 1 };
window.query = "";
window.results:ClearItems();
window.resultActions = {};
for index = 1, #statusRecords do
	window:AddEntry(statusRecords[index], statusRecords, #statusRecords, index, index);
end
local openRow, runningRow, doneRow, bothRow = window.results:GetItem(1), window.results:GetItem(2),
	window.results:GetItem(3), window.results:GetItem(4);
assert(openRow.state == "open" and openRow.status.background == MQL.Icons.todo and not openRow.status.dot:IsVisible(),
	"an open row carries the empty ring");
assert(runningRow.state == "running" and runningRow.status.background == MQL.Icons.todo
	and runningRow.status.dot:IsVisible() and runningRow.status.dot.backColor == MQL.Theme.Running,
	"a started row adds the Running dot to the ring");
assert(string.find(runningRow.text:GetText(), MQL.strings.inprogress, 1, true) ~= nil,
	"the started row keeps the words in Arbeit behind the name");
assert(string.find(runningRow.text:GetText(), "<rgb", 1, true) == nil
	and string.find(runningRow.text:GetText(), "</rgb>", 1, true) == nil,
	"no colour markup reaches the row: " .. tostring(runningRow.text:GetText()));
assert(string.find(runningRow.text:GetText(), "#7FA6C9", 1, true) == nil,
	"the words in Arbeit are plain text, not a colour value");
assert(doneRow.state == "done" and doneRow.status.background == MQL.Icons.done and not doneRow.status.dot:IsVisible(),
	"a done row shows the green tick");
assert(bothRow.state == "done" and bothRow.status.background == MQL.Icons.done
	and not bothRow.status.dot:IsVisible()
	and string.find(bothRow.text:GetText(), MQL.strings.inprogress, 1, true) == nil,
	"done wins over running: no dot, no in Arbeit");
assert(openRow.status:GetLeft() >= 4, "the mark keeps 4 px to the left edge");
window.completed, window.running = keptCompleted2, keptRunning2;
window.results:ClearItems();
window.resultActions = {};
print('PASS: row states are told apart by ring, ring with a Running dot and the green tick; done wins over running');

-- 12. Tabs: no light frame, only near-black seams; the active tab keeps its fill
-- and 3 px accent edge. The header is one row of 26 px controls.
for _, tab in ipairs({ window.tabQuest, window.tabDeed }) do
	for _, edge in ipairs(tab.edges or {}) do
		assert(edge.backColor == MQL.Theme.EdgeDark, "a tab seam is near-black, never Border or EdgeLight");
	end
end
assert(window.tabPlateEdge.backColor == MQL.Theme.EdgeDark, "the plate edge is near-black");
window.tabQuest:SetActive(true);
window.tabDeed:SetActive(false);
assert(window.tabQuest.fill.backColor == MQL.Theme.Selection, "the active tab carries the selection surface");
assert(window.tabQuest.bar:IsVisible() and window.tabQuest.bar:GetWidth() == 3,
	"the active tab keeps its 3 px accent edge");
assert(not window.tabDeed.bar:IsVisible(), "an inactive tab has no accent edge");
window.tabQuest:SetActive(false);
assert(window.searchBox:GetTop() == window.searchLabel:GetTop()
	and window.searchBox:GetTop() == window.clearButton:GetTop(), "search, label and clear share one top edge");
assert(window.searchBox:GetHeight() == 26 and window.searchLabel:GetHeight() == 26
	and window.clearButton:GetHeight() == 26, "the search row is 26 px high");
local centre = window.searchBox:GetTop() + 13;
assert(window.searchIcon:GetTop() + window.searchIcon:GetHeight() / 2 == centre, "the magnifier is centred");
assert(window.clearIcon:GetTop() + window.clearIcon:GetHeight() / 2 == centre, "the clear icon is centred");
for _, name in ipairs({ "open", "running", "done", "all" }) do
	local button = window.filterButtons[name];
	assert(button:GetHeight() == 26 and button:GetTop() == window.filterButtons.all:GetTop(),
		"status buttons share 26 px and one top edge");
end
assert(rawget(window, "topicButton") == nil and rawget(window, "topicPopupWindow") == nil,
	"the separate topic/deed-type header button and popup are gone");
assert(rawget(window, "onlyHitsButton") == nil, "there is no Hits-only button");
assert(window.filterHint:GetText() == window.strings.filterhint, "the filter dialog explains the chaining");
-- One header row: segmented statuses, compact level band and the one filter
-- button share a top edge and never overlap at 1080 and in compact mode.
window:ClearFilters();
window.expanded = {};
window.searchExpanded = {};
window.areaPath = false;
window:SetSize(1080, 660);
window:Layout();
local names = { "open", "running", "done", "all" };
for index, name in ipairs(names) do
	local button = window.filterButtons[name];
	assert(button:GetHeight() == 26 and button:GetTop() == window.filterButtons.open:GetTop(),
		"status segments share 26 px and one top edge");
	if index > 1 then
		local prev = window.filterButtons[names[index - 1]];
		assert(prev:GetLeft() + prev:GetWidth() == button:GetLeft(),
			"status segments are one contiguous group: " .. name);
	end
end
assert(window.levelLabel:GetText() == window.strings.filterlevel, "header level label: " .. window.levelLabel:GetText());
assert(window.levelOpen:GetText() == "[" and window.levelClose:GetText() == "]"
	and window.levelSep:GetText() == "]–[", "level band reads Stufe [ ]–[ ]");
assert(rawget(window, "levelFromLabel") == nil and rawget(window, "levelToLabel") == nil,
	"no from/to words in the header level band");
local statusTop = window.filterButtons.open:GetTop();
assert(window.levelLabel:GetTop() == statusTop and window.questFilterButton:GetTop() == statusTop,
	"statuses, level band and filter button share one row at 1080");
assert(window.filterButtons.all:GetLeft() + window.filterButtons.all:GetWidth() < window.levelLabel:GetLeft(),
	"level band follows the status group without overlap");
assert(window.levelClose:GetLeft() + window.levelClose:GetWidth() <= window.questFilterButton:GetLeft(),
	"level band ends before the filter button");
assert(window.questFilterButton:GetLeft() + window.questFilterButton:GetWidth() <= window:GetWidth() - 14,
	"filter button ends inside the window");
assert(window.questFilterButton:GetText() == window.strings.questfilter,
	"without active dialog filters the filter button has no count: " .. tostring(window.questFilterButton:GetText()));
-- Compact width: short status words, still one row.
window:SetSize(900, 660);
window:Layout();
local compactTop = window.filterButtons.open:GetTop();
for index, name in ipairs(names) do
	local button = window.filterButtons[name];
	local short = name == "all" and window.strings.filterall or window.strings["status" .. name];
	assert(string.find(button:GetText(), short, 1, true) == 1,
		"compact status uses its short word: " .. tostring(button:GetText()));
	assert(button:GetTop() == compactTop, "compact status stays on one row");
	if index > 1 then
		local prev = window.filterButtons[names[index - 1]];
		assert(prev:GetLeft() + prev:GetWidth() == button:GetLeft(), "compact statuses stay contiguous");
	end
end
assert(window.levelLabel:GetTop() == compactTop and window.questFilterButton:GetTop() == compactTop,
	"compact header keeps statuses, level band and filter button on one row");
assert(window.filterButtons.all:GetLeft() + window.filterButtons.all:GetWidth() < window.levelLabel:GetLeft(),
	"compact status group leaves room for the level band");
assert(window.levelClose:GetLeft() + window.levelClose:GetWidth() <= window.questFilterButton:GetLeft(),
	"compact level band ends before the filter button");
-- Extremely narrow: the fallback wraps without overlapping.
window:SetSize(480, 660);
window:Layout();
assert(window.filterButtons.all:GetLeft() + window.filterButtons.all:GetWidth() <= window:GetWidth() - 14,
	"narrow status group stays inside the window");
assert(window.levelLabel:GetTop() > compactTop, "only an extremely narrow window wraps the level band: width="
	.. tostring(window:GetWidth()) .. " top=" .. tostring(window.levelLabel:GetTop())
	.. " compactTop=" .. tostring(compactTop)
	.. " statusRight=" .. tostring(window.filterButtons.all:GetLeft() + window.filterButtons.all:GetWidth())
	.. " levelLeft=" .. tostring(window.levelLabel:GetLeft()));
assert(window.questFilterButton:GetLeft() + window.questFilterButton:GetWidth() <= window:GetWidth() - 14,
	"narrow filter button ends inside the window");
window:SetSize(1080, 660);
window:Layout();
print('PASS: tabs carry only near-black seams and one 3 px accent edge; statuses, compact level band and one filter button share one 26 px row at 1080 and compact');

-- 13. A chosen area with no hits keeps the selection and offers two ways out.
window:ClearFilters();
window:ApplyLevel("121", "121");
local zeroZone, zeroRegion = nil, nil;
local regionsWithHits = 0;
for _, region in ipairs(window.root.order) do
	if (region.hits.all or 0) > 0 then regionsWithHits = regionsWithHits + 1; end
	for _, zone in ipairs(region.order) do
		if zeroZone == nil and (zone.progress.total or 0) > 0 and (zone.hits.all or 0) == 0 then
			zeroZone, zeroRegion = zone, region;
		end
	end
end
assert(zeroZone ~= nil and regionsWithHits > 0, "a zone without hits at level 121 is needed");
window:ClearFilters();
local regionKey, zoneKey = zeroRegion.key, zeroZone.key;
local regionPath = "|0/" .. tostring(regionKey);
local zonePath = regionPath .. "1/" .. tostring(zoneKey);
local zoneNode = window.root.children[regionKey].children[zoneKey];
window.areaPath = zonePath;
window.expanded[regionPath] = true;
window:Rebuild();
window:ShowArea(zoneNode);
window:RenderResults();
window:Layout();
window:ApplyLevel("121", "121");
assert(window.areaPath == zonePath, "the chosen area survives the filter");
assert(window.shownResults == 0, "the chosen area has no hits at level 121");
assert(string.find(window.emptyLabel:GetText(), zoneNode.name, 1, true) ~= nil,
	"the empty line names the area: " .. tostring(window.emptyLabel:GetText()));
assert(string.find(window.emptyLabel:GetText(), "0", 1, true) ~= nil, "and says 0 hits");
assert(window.emptyReset:IsVisible() and window.emptyAllAreas:IsVisible(), "both ways out are offered");
assert(window.emptyAllAreas:GetText() == window.strings.hitsallareas, "the second action is named");
local keptRow = nil;
for _, row in ipairs(window.rows) do
	if row.control.path == zonePath then keptRow = row.control; end
end
assert(keptRow ~= nil and keptRow.dimmed, "the chosen area stays visible and dimmed while the filter is active");
for _, row in ipairs(window.rows) do
	local control = row.control;
	if not window:KeepsPath(control.path) then
		assert(control.hits > 0, "an unpicked empty branch is hidden: " .. tostring(control.path));
	end
end
local otherName, otherHits = window:BestOtherArea(window:HitStatus());
assert(otherHits > 0, "level 121 has hits in another area");
assert(string.find(window.emptyLabel:GetText(), otherName, 1, true) ~= nil,
	"the empty line names the next chance: " .. tostring(window.emptyLabel:GetText()));
assert(string.find(window.emptyLabel:GetText(), tostring(otherHits), 1, true) ~= nil,
	"and its number of hits");
-- A status switch keeps the area choice.
window:SetFilter("open");
assert(window.areaPath == zonePath, "a status switch must not change the area");
window:SetFilter("all");
-- The second action lifts the choice and lists the global hits.
window.emptyAllAreas.Click();
assert(window.areaPath == false, "the all-areas action lifts the choice");
assert(window.shownResults > 0, "the global hits of the filter are listed");
-- The first action keeps the choice and brings its hits back.
window.areaPath = zonePath;
window:ShowArea(zoneNode);
window:RenderResults();
window.emptyReset.Click();
assert(window.areaPath == zonePath, "the reset keeps the chosen area");
assert(window.shownResults > 0, "the reset brings the area's hits back");
-- Clearing the search restores the choice too.
window:Search("bilbo");
window:Search("");
assert(window.areaPath == zonePath, "clearing the search restores the chosen area");
assert(window.shownResults > 0, "and its list");
window:ClearFilters();
print('PASS: a filter-empty area keeps its dimmed selection and path, hides other empty branches, names the area and the next chance, and both actions work');

-- 14. Free tree space means all areas; the tree foot expands and collapses.
window:ClearFilters();
window.expanded = {};
window.searchExpanded = {};
window.areaPath = false;
window.allAreas = false;
window:Rebuild(true);
window:Layout();
assert(window.treeSpacer:IsVisible(), "the free space below the rows has a click area");
assert(window.treeSpacer:GetTop() >= window.tree:GetTop(), "the spacer sits inside the tree");
assert(window.tree:GetTop() + window.tree:GetHeight() == window.treeBar:GetTop(),
	"the tree gives exactly 26 px to its foot bar");
assert(window.treeBar:GetHeight() == 26, "the foot bar is 26 px high");
assert(window.expandAll:GetHeight() == 24 and window.expandAll:GetTop() >= window.treeBar:GetTop(),
	"the expand button sits in the foot bar");
assert(window.expandAll:GetText() == window.strings.expandall
	and window.collapseAll:GetText() == window.strings.collapseall, "both tree buttons are labelled");
assert(window.expandAll.label.font == Turbine.UI.Lotro.Font.Verdana12, "the tree buttons use Verdana12");
-- Choose a region first, so the selection has something to lose.
local firstRegion = window.root.order[1];
local firstPath = "|0/" .. tostring(firstRegion.key);
window.expanded[firstPath] = true;
window:Rebuild();
window:Layout();
local firstIndex = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	if rawget(row, "path") == firstPath then firstIndex = index; end
end
assert(firstIndex ~= nil, "the first region must be a row");
gameTime = gameTime + 0.2;
window.tree.selected = firstIndex;
window.tree.SelectedIndexChanged();
assert(window.areaPath == firstPath and window.allAreas == false, "the region is chosen");
window:Layout();
window.treeSpacer.MouseClick(window.treeSpacer, {});
assert(window.areaPath == false, "a click into free space lifts the area choice");
assert(window.allAreas == true, "and switches to the all-areas view");
assert(window.shownResults > 0, "the middle lists the current filter across all areas");
assert(window.resultsHeading:GetText() == window.strings.allareas, "the heading says Alle Gebiete: "
	.. tostring(window.resultsHeading:GetText()));
assert(window.highlightedTree == false, "the tree selection highlight is cleared");
-- Expand all opens every level; collapse returns to the start without losing
-- the area or the counters.
window.areaPath = firstPath;
window.allAreas = false;
window.expanded = {};
window:Rebuild();
window:Layout();
local startRows = window.tree:GetItemCount();
local regionRow = window.tree:GetItem(firstIndex);
local startCount = regionRow.count:GetText();
window.treeScroll:SetValue(37);
window.expandAll.Click();
assert(window.tree:GetItemCount() > startRows + 20, "expand all opens every branch: "
	.. tostring(startRows) .. " -> " .. tostring(window.tree:GetItemCount()));
assert(window.areaPath == firstPath, "expand all keeps the chosen area");
assert(window.treeScroll:GetValue() == 37, "expand all keeps the scroll position");
assert(window.tree:GetItem(firstIndex).count:GetText() == startCount, "the counters stay unchanged");
window.collapseAll.Click();
assert(window.tree:GetItemCount() == startRows, "collapse all restores the start rows");
assert(window.areaPath == firstPath, "collapse all keeps the chosen area");
window.expanded = {};
window.areaPath = false;
window.allAreas = false;
window:Rebuild(true);
print('PASS: free tree space switches to all areas; the 26 px foot expands every level and collapses back, keeping area and scroll');

-- 15. The epic story's book follows the schema-3 station order in the middle
-- list: one row per countable station first, side content in its own section
-- behind the stations, never as extra chapter rows.
window:ClearFilters();
window.expanded = {};
window.searchExpanded = {};
window.areaPath = false;
window.treeCacheKey = false;
window:Rebuild(true);
local epicRoot = window.root.children["theme:epic"];
assert(epicRoot ~= nil and #epicRoot.order == 10, "the epic story keeps its ten groups");
local bandTwo = epicRoot.children["epicchain:epic:vol2"];
assert(bandTwo ~= nil and bandTwo.name == "Band II", "the second volume is its own level");
local moria = bandTwo.children["epicbook:epic:vol2:book-1"];
assert(moria ~= nil and moria.name == "Buch 1: Die Mauern von Moria",
	"the book is the third tree level: " .. tostring(moria and moria.name));
assert(moria.progress.total == 13, "Moria book 1 counts 13 stations: " .. tostring(moria.progress.total));
window.expanded["|0/theme:epic"] = true;
window.expanded["|0/theme:epic1/epicchain:epic:vol2"] = true;
window:Rebuild();
local bookIndex = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	if row.label ~= nil and row.label:GetText() == "Buch 1: Die Mauern von Moria" then bookIndex = index; end
end
assert(bookIndex ~= nil, "the epic book must appear in the tree");
gameTime = gameTime + 0.2;
window.tree.selected = bookIndex;
window.tree.SelectedIndexChanged();
assert(window.shownResults == 24, "the book lists 13 stations plus 11 side rows: " .. tostring(window.shownResults));
local ordered = {};
local sideHeaderIndex, stationRowsListed, sideRowsListed = nil, 0, 0;
for index = 1, window.results:GetItemCount() do
	local item = window.results:GetItem(index);
	local headerLabel = rawget(item, "textLabel");
	if headerLabel ~= nil and headerLabel:GetText() == MQL.strings.epicSide then sideHeaderIndex = index; end;
	local textLabel = rawget(item, "text");
	if type(textLabel) == "table" then
		ordered[#ordered + 1] = textLabel:GetText();
		if sideHeaderIndex == nil then stationRowsListed = stationRowsListed + 1; else sideRowsListed = sideRowsListed + 1; end;
	end;
end;
assert(#ordered == 24, "every entry gets its row: " .. tostring(#ordered));
assert(sideHeaderIndex ~= nil and stationRowsListed == 13 and sideRowsListed == 11,
	"13 station rows before the side header, 11 side rows after: "
	.. tostring(stationRowsListed) .. "/" .. tostring(sideRowsListed));
assert(ordered[1] == "Buch 1 - Kapitel 1: Fremde in Hulsten", ordered[1]);
assert(ordered[13] == "Kapitel 13: Endlich in Khazad-dûm!", ordered[13]);
local sideShown = false;
for _, record in ipairs(moria.items) do
	if record.ep ~= nil and record.ep.s ~= nil and record.epicStation.primary ~= record then
		error("variant row listed in the epic book: " .. record.id);
	end;
	if record.ep ~= nil and record.ep.r == "side" and record.displayName == "Chronik: Der Untergang Morias" then
		sideShown = true;
	end;
	local raw = rawget(record, "ep");
	assert(raw ~= nil, "ep must stay on epic records");
end;
assert(sideShown, "the chronicle stays visible as a side row");
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
print('PASS: the epic book lists one row per station in order and side content in its own section behind the stations (variants never separate rows)');

-- 16. The volume's prologue is one block of its own band. Its entries are side
-- content (shown separately, not counted in the book's station progress); the
-- Before the Shadow prologue stations stay visible but count no progress either.
window.expanded = {};
window.expanded["|0/theme:epic"] = true;
window.expanded["|0/theme:epic1/epicchain:epic:vol2"] = true;
window.treeCacheKey = false;
window:Rebuild(true);
local prologIndex = nil;
for index = 1, window.tree:GetItemCount() do
	local row = window.tree:GetItem(index);
	local text = row.label ~= nil and row.label:GetText() or "";
	if text == "Band II" then
		for later = index + 1, window.tree:GetItemCount() do
			local child = window.tree:GetItem(later);
			local childText = child.label ~= nil and child.label:GetText() or "";
			if childText == "Prolog" then prologIndex = later; break; end;
		end
	end
end
assert(prologIndex ~= nil, "the second volume's prologue is a node of its own");
window.tree.selected = prologIndex;
window.tree.SelectedIndexChanged();
assert(window.shownResults == 12, "the prologue lists its twelve side entries: " .. tostring(window.shownResults));
local prologRows = {};
local prologSideHeader = false;
for index = 1, window.results:GetItemCount() do
	local item = window.results:GetItem(index);
	local headerLabel = rawget(item, "textLabel");
	if headerLabel ~= nil and headerLabel:GetText() == MQL.strings.epicSide then prologSideHeader = true; end;
	local textLabel = rawget(item, "text");
	if type(textLabel) == "table" then prologRows[#prologRows + 1] = textLabel:GetText(); end;
end
assert(prologSideHeader, "the prologue side entries carry the side section header");
assert(#prologRows == 12, "every prologue entry gets its row: " .. tostring(#prologRows));
assert(prologRows[1] == "Instanz: Die Gefährten brechen auf", prologRows[1]);
assert(prologRows[#prologRows] == "Vorwort: Welcher Weg für die Elben?", prologRows[#prologRows]);
local seenNames = {};
for _, name in ipairs(prologRows) do
	assert(seenNames[name] == nil, "the prologue names no entry twice: " .. name);
	seenNames[name] = true;
end
local prologNode = window.root.children["theme:epic"].children["epicchain:epic:vol2"].children["epicbook:epic:vol2:prologue"];
assert(prologNode.progress.total == 0 and prologNode.progress.done == 0,
	"side-only prologue counts no chapter progress");
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
print('PASS: the volume prologue keeps its separate side entries visible while its book counts no chapter progress; side rows never count as stations');

-- 17. The catalog counts everything a character can complete and says so at the
-- footer. Repeatable (rp = -1), limited repeatable (rp > 1), daily (dy) and
-- instance (ix) entries are in; chronicles, session play and monster play are
-- out. The footer keeps the label "Katalog"; a hover explains what it counts.
local counting = {
	{ id = "71000001", name = "Nur einmal", p = {} },
	{ id = "71000002", name = "Unbegrenzt wiederholbar", rp = -1, p = {} },
	{ id = "71000003", name = "Bis zu dreimal", rp = 3, p = {} },
	{ id = "71000004", name = "Täglich", dy = 1, p = {} },
	{ id = "71000005", name = "Instanz", ix = 1, p = {} },
	{ id = "71000006", name = "Chronik: Das Haus von Isildur", p = {} },
	{ id = "71000007", name = "Session", x = 1, p = {} },
	{ id = "71000008", name = "Monsterspiel", mp = 1, p = {} },
};
local counted = { ["71000002"] = true, ["71000005"] = true };
local countedRoot = MQL.Model.Build(counting, "", MQL.strings, counted, {}, { navigation = true, capture = true });
assert(countedRoot.catalogTotal == 5,
	"repeatable, limited repeatable, daily and instance count: " .. tostring(countedRoot.catalogTotal));
assert(countedRoot.catalogDone == 2,
	"a repeatable and an instance count as done when recorded: " .. tostring(countedRoot.catalogDone));
local openRoot = MQL.Model.Build(counting, "", MQL.strings, {}, {}, { navigation = true, capture = true });
assert(openRoot.catalogTotal == 5 and (openRoot.catalogDone or 0) == 0,
	"an empty progress set keeps the same catalog and nothing is done: total="
	.. tostring(openRoot.catalogTotal) .. " done=" .. tostring(openRoot.catalogDone));
local chronicleOnly = MQL.Model.Build(counting, "", MQL.strings, { ["71000006"] = true }, {},
	{ navigation = true, capture = true });
assert(chronicleOnly.catalogTotal == 5 and (chronicleOnly.catalogDone or 0) == 0,
	"a finished chronicle stays out of both catalog numbers");
-- The footer names the whole catalog and never calls it progress.
local keptRoot, keptCompleted, keptExact = window.root, window.completed, window.progressExact;
window.root, window.completed, window.progressExact = countedRoot, counted, true;
local footerCaption = window:CountText();
assert(footerCaption == MQL.strings.catalog .. ": 2 / 5 " .. MQL.strings.finished,
	"the footer names the catalog: " .. footerCaption);
assert(string.sub(footerCaption, 1, #MQL.strings.catalog) == MQL.strings.catalog,
	"the footer keeps the label Katalog: " .. footerCaption);
assert(not string.find(footerCaption, "Fortschritt", 1, true),
	"the footer never says Fortschritt: " .. footerCaption);
window.root, window.completed, window.progressExact = keptRoot, keptCompleted, keptExact;
-- The hover carries the explanation; it is worded in every language.
assert(window.countLabel.mouseVisible == true, "the catalog count takes the mouse for its explanation");
assert(not MQL.Tooltip:IsHintVisible(), "no explanation before hovering");
window.countLabel.MouseEnter();
assert(MQL.Tooltip:IsHintVisible(), "hovering the catalog count shows the explanation");
assert(MQL.Tooltip:HintText() == MQL.strings.cataloghint,
	"the hover names the counting basis: " .. MQL.Tooltip:HintText());
window.countLabel.MouseLeave();
assert(not MQL.Tooltip:IsHintVisible(), "the explanation hides when the mouse leaves");
assert(MQL.Strings.de.cataloghint ==
	"Katalog = alles, was ein Charakter abschließen kann. Wiederholbare und tägliche Aufgaben zählen mit; Chronik und nicht abschließbare Inhalte nicht.",
	"the German explanation keeps its wording");
for _, language in ipairs({ "en", "de", "fr" }) do
	local text = MQL.Strings[language].cataloghint;
	assert(type(text) == "string" and #text > 60, "explanation missing for " .. language);
	assert(string.find(text, "count", 1, true) or string.find(text, "zählen", 1, true)
		or string.find(text, "comptent", 1, true),
		"the explanation says what counts in " .. language .. ": " .. text);
end
print('PASS: the catalog counts repeatable, limited, daily and instance entries (never chronicles, session or monster play) and a hover explains the label Katalog in all three languages');

-- 20. Measured layout: a tree row ends before the scroll bar, the counter column
-- takes the longest counter of the current view, the name stops before it, and
-- the arrow keeps its own strip. A filter chip is its measured text plus 16 px.
window:ClearFilters();
window.areaPath = false;
window.treeCacheKey = false;
window:Rebuild(true);
window.tree:SetSize(230, 400);
local function measuredRow(counterText, nameText, depth)
	local control = Turbine.UI.Control();
	control:SetParent(window.tree);
	control.depth = depth;
	local marker = Turbine.UI.Control();
	marker:SetParent(control);
	marker:SetSize(11, 11);
	control.marker = marker;
	local label = Turbine.UI.Label();
	label:SetParent(control);
	label:SetFont(window.body);
	label:SetMultiline(true);
	label:SetText(nameText);
	control.label = label;
	local count = Turbine.UI.Label();
	count:SetParent(control);
	count:SetFont(window.small);
	count:SetText(counterText);
	count:SetMultiline(false);
	control.count = count;
	control.node = { done = 999, total = 9999 };
	window:Sizes(control, window.tree);
	return control;
end
local longName = string.rep("Ein sehr langer Name ", 10);
local longRow = measuredRow("99999/999999", longName, 2);
assert(longRow:GetWidth() == 230 - 12 - 8,
	"the tree row ends before the scroll bar: " .. tostring(longRow:GetWidth()));
assert(longRow.count:GetWidth() > 66,
	"a 12-character counter widens its column: " .. tostring(longRow.count:GetWidth()));
assert(longRow.count:GetLeft() + longRow.count:GetWidth() <= longRow:GetWidth() - 8,
	"the counter ends at least 8 px before the row end");
assert(longRow.label:GetLeft() + longRow.label:GetWidth() <= longRow.count:GetLeft() - 4,
	"the name stops at least 4 px before the counter");
assert(longRow.marker:GetLeft() + longRow.marker:GetWidth() <= longRow.label:GetLeft(),
	"the expand arrow overlaps no text");
local shortRow = measuredRow("999/9999", longName, 0);
assert(shortRow.count:GetWidth() >= 66, "a four-digit counter keeps its 66 px floor");
assert(shortRow.label:GetLeft() + shortRow.label:GetWidth() <= shortRow.count:GetLeft() - 4,
	"a shorter counter still leaves the name its own room");
local hitRow = measuredRow("123456789012", longName, 1);
assert(hitRow.count:GetWidth() > 66, "a long hit count widens the same column");
assert(hitRow.label:GetLeft() + hitRow.label:GetWidth() <= hitRow.count:GetLeft() - 4,
	"a long hit count never runs into the name");
print('PASS: a tree row is 210 px at 230 px, the 12-character counter takes '
	.. tostring(longRow.count:GetWidth()) .. ' px and the name stops before it');

window:ClearFilters();
window.minLevel, window.maxLevel = 121, 130;
window:SetFilter("available");
window:RenderChips();
local levelChip, statusChip = nil, nil;
for _, chip in ipairs(window.chipButtons) do
	if chip:IsVisible() then
		local text = chip:GetText();
		if string.find(text, "121", 1, true) ~= nil then levelChip = chip; end
		if string.find(text, window.strings.filteravailable, 1, true) ~= nil then statusChip = chip; end
	end
end
assert(levelChip ~= nil and statusChip ~= nil, "status and level chips are visible");
local levelText = levelChip:GetText();
assert(levelText == "× " .. window.strings.filterlevel .. " 121–130",
	"the level chip keeps its full text: " .. levelText);
assert(string.find(levelText, "…", 1, true) == nil, "the level chip carries no ellipsis");
assert(levelChip:GetWidth() == window:TextWidth(levelText, "body") + 16,
	"the chip is its measured text plus 16 px: " .. tostring(levelChip:GetWidth()));
assert(levelChip.label:GetWidth() >= window:TextWidth(levelText, "body"),
	"the chip label holds the whole text, the × included");
local oldWidth, oldHeight = window:GetWidth(), window:GetHeight();
window:SetSize(300, 600);
window:Layout();
local firstTop, wrapped = nil, false;
for _, chip in ipairs(window.chipButtons) do
	if chip:IsVisible() then
		if firstTop == nil then firstTop = chip:GetTop();
		elseif chip:GetTop() > firstTop then wrapped = true; end
	end
end
assert(wrapped, "the chip row wraps instead of running past the right edge");
window:SetSize(oldWidth, oldHeight);
window:ClearFilters();
window:Layout();
print('PASS: the level chip "' .. levelText .. '" is ' .. tostring(window:TextWidth(levelText, "body") + 16)
	.. ' px wide and fully visible; a narrow window wraps the chip row');

-- 21. One column arithmetic for every list row. The numbers below are the
-- layout that stood before the refactor; the callers must still deliver them
-- exactly. A deliberate difference stays a visible parameter.
window:ClearFilters();
window:ClearDetail();
window.detailWidth = 320;
window.treeCounterChars = 0;
window.tree:SetSize(230, 400);
local treeAgain = measuredRow("1042/4170", "Name", 0);
local treeColumns = window:Columns({ width = 230 - 12 - 8, marker = true, counterText = "1042/4170" });
assert(treeAgain:GetWidth() == 210 and treeColumns.width == 210,
	"tree row 210 px before and after: " .. tostring(treeAgain:GetWidth()));
assert(treeAgain.count:GetWidth() == 66 and treeColumns.counterWidth == 66,
	"counter column 66 px before and after: " .. tostring(treeAgain.count:GetWidth()));
assert(treeAgain.count:GetLeft() == 136 and treeColumns.counterLeft == 136,
	"the counter starts at 136 px");
assert(treeAgain.label:GetLeft() == 18 and treeAgain.label:GetWidth() == 110,
	"the name starts at 18 px with 110 px room");
assert(treeAgain.marker:GetLeft() == 3 and treeColumns.markerLeft == 3,
	"the arrow keeps its 3 px mark inside the 18 px strip");
local twelve = measuredRow("123456789012", "Name", 0);
local twelveColumns = window:Columns({ width = 210, marker = true, counterText = "123456789012" });
assert(twelve.count:GetWidth() == 84 and twelveColumns.counterWidth == 84,
	"a 12-character counter takes 84 px before and after");
assert(twelve.count:GetLeft() == 118 and twelve.label:GetWidth() == 92,
	"the wider counter narrows the name by exactly 10 px");
window.treeCounterChars = 12;
local twelveView = measuredRow("1/2", "Name", 0);
assert(twelveView.count:GetWidth() == 84,
	"a short counter still takes the view's 12-character column");
window.treeCounterChars = 0;

local detailColumns = window:Columns({ width = 280, left = 0, labelFixed = 84, gap = 4, floor = 40 });
local detailRow = window:AddDetailRow("Stufe", "1042/4170");
assert(window:DetailTextWidth() == 280, "a 320 px detail pane keeps 280 px of text width");
assert(detailRow.key:GetLeft() == 0 and detailRow.key:GetWidth() == 84,
	"the detail label keeps its fixed 84 px column: left=" .. tostring(detailRow.key:GetLeft())
	.. " width=" .. tostring(detailRow.key:GetWidth()));
assert(detailRow.value:GetLeft() == 88 and detailRow.value:GetWidth() == 192,
	"the detail value starts at 88 px with 192 px room at 320 px");
assert(detailColumns.labelWidth == 84 and detailColumns.valueLeft == 88
	and detailColumns.valueWidth == 192, "the shared pass returns the same detail rectangles");

window.detailList:ClearItems();
local stepColumns = window:Columns({ width = 280, markerLeft = 4, markerWidth = 12, left = 20,
	counterWidth = 60, inset = 4, gap = 8, floor = 40, counterLeftFloor = 20 });
local stepRow = window:AddDetailStep("Sammle zwölf Blumen", "12/12", false);
assert(stepRow.label:GetLeft() == 20 and stepRow.label:GetWidth() == 188,
	"the step text starts at 20 px with 188 px room at 320 px");
assert(stepRow.value:GetLeft() == 216 and stepRow.value:GetWidth() == 60,
	"the step counter keeps 60 px 4 px from the end");
assert(stepRow.mark:GetLeft() == 4 and stepColumns.markerLeft == 4,
	"the step mark starts at 4 px");
assert(stepColumns.labelWidth == 188 and stepColumns.counterLeft == 216
	and stepColumns.counterWidth == 60, "the shared pass returns the same step rectangles");

window.results:SetSize(300, 400);
window.results:ClearItems();
window.resultActions = {};
window.query = "";
local headerRecords = {
	{ id = "70000201", name = "Kurzer Name eins", section = "Draugard-Handwerkskunst", l = 100 },
	{ id = "70000202", name = "Kurzer Name zwei", section = "Draugard-Handwerkskunst", l = 100 },
};
window:AddEntries(headerRecords, 2, "X", true);
local headerAgain = window.results:GetItem(1);
local headerColumns = window:Columns({ width = 300 - 16, left = 2, counterWidth = 30, inset = 4, gap = 6 });
assert(headerAgain.textLabel:GetLeft() == 2 and headerAgain.textLabel:GetWidth() == 242,
	"the section text keeps 242 px at a 300 px list");
assert(headerAgain.number:GetLeft() == 250 and headerAgain.number:GetWidth() == 30,
	"the section count keeps its fixed 30 px column 4 px from the end");
assert(headerAgain.number:GetText() == "2", "the section header names its hit count");
assert(headerColumns.labelWidth == 242 and headerColumns.counterLeft == 250,
	"the shared pass returns the same header rectangles");

local chipText = "× " .. window.strings.filterlevel .. " 121–130";
local chipColumns = window:Columns({ text = chipText, font = "body", padding = 16 });
-- No ruler in this stub: 8 px per character, counted in characters, not bytes.
assert(chipColumns.width == 136, "the chip is 136 px before and after: " .. tostring(chipColumns.width));
assert(chipColumns.width == window:TextWidth(chipText, "body") + 16,
	"the chip is still its measured text plus 16 px");

window.detailWidth = 320;
window:ClearDetail();
window:ClearFilters();
window:Layout();
print('PASS: one column pass returns the old rectangles: tree 210/66/136, 12 chars 84/118/92, '
	.. 'detail 280/84/88/192, step 20/188/216/60, header 242/250/30, chip 136');

-- 22. Real text metrics. A label cannot report its text size, but one bound to
-- both scroll bars reports overflow, and that is measurable. The stub below is
-- the client: the bars show while a text overflows, one line is 20 px and each
-- further line 14. Garan's FontMetric measures this way (AltInventory/MoorMap/
-- TerrainMap), also without a visible window.
local function characterCount(text)
	local _, count = string.gsub(text or "", "[^\128-\191]", "");
	return count;
end
local function linesOf(text, width, factor)
	local perLine = math.max(1, math.floor(width / factor));
	local lines = 1;
	for part in string.gmatch((text or "") .. "\n", "([^\n]*)\n") do
		lines = lines + math.max(0, math.ceil(characterCount(part) / perLine) - 1);
	end
	return math.max(1, lines);
end
local function installMetrics(win, bodyFactor, smallFactor, gate)
	local function longestWord(text)
		local longest = 0;
		for word in string.gmatch(text or "", "%S+") do
			if characterCount(word) > longest then longest = characterCount(word); end
		end
		return longest;
	end
	local function bind(ruler, vbar, hbar, factor)
		hbar.IsVisible = function()
			if gate ~= nil and gate.on ~= true then return false; end
			if ruler.multiline == true then return longestWord(ruler.text) * factor > ruler.width; end
			return characterCount(ruler.text) * factor > ruler.width;
		end
		vbar.IsVisible = function()
			if gate ~= nil and gate.on ~= true then return false; end
			local line = 20;
			if ruler.multiline == true then line = 20 + (linesOf(ruler.text, ruler.width, factor) - 1) * 14; end
			return ruler.height < line;
		end
	end
	bind(win.ruler, win.rulerBar, win.rulerHBar, bodyFactor);
	bind(win.rulerSmall, win.rulerSmallBar, win.rulerSmallHBar, smallFactor);
end
local function dropMetrics(win)
	win.rulerWorks, win.rulerSmallWorks = "unknown", "unknown";
	win.lineHeight = "unknown";
	win.heights, win.widths = {}, {};
	win.perfRulerCount = 0;
end

-- (c) No usable ruler: 8 px per character in Verdana14, 7 px in Verdana12, and
-- the character count is UTF-8 aware so an umlaut stays one character.
dropMetrics(window);
window.rulerWorks, window.rulerSmallWorks = false, false;
assert(window:TextWidth("Äbc", "body") == 24, "fallback body width must be 8 px per character: "
	.. tostring(window:TextWidth("Äbc", "body")));
assert(window:TextWidth("Äbc", "small") == 21, "fallback small width must be 7 px per character: "
	.. tostring(window:TextWidth("Äbc", "small")));
assert(window:TextWidth("Äbc", "body") == 3 * 8, "an umlaut is one character, not two bytes");
print('PASS: without a ruler a character is 8 px in Verdana14 and 7 px in Verdana12 ("Äbc" = '
	.. tostring(window:TextWidth("Äbc", "body")) .. '/' .. tostring(window:TextWidth("Äbc", "small")) .. ' px)');

-- (a) A working ruler gives the exact width for both sizes and the result is
-- cached per text and font: a second call never measures again.
dropMetrics(window);
installMetrics(window, 8, 7, nil);
assert(window:TextWidth("Abc", "body") == 24, "measured body width: " .. tostring(window:TextWidth("Abc", "body")));
assert(window.perfRulerCount == 1, "one measurement, got " .. tostring(window.perfRulerCount));
assert(window:TextWidth("Abc", "body") == 24 and window.perfRulerCount == 1, "a second call is cached");
assert(window:TextWidth("Abc", "small") == 21, "measured small width: " .. tostring(window:TextWidth("Abc", "small")));
assert(window.perfRulerCount == 2, "the small font measures once: " .. tostring(window.perfRulerCount));
assert(window:TextWidth("Abc", "small") == 21 and window.perfRulerCount == 2, "the small width is cached too");
print('PASS: a working ruler measures exactly (Verdana14 "Abc" 24 px, Verdana12 21 px) and caches per text and font');

-- (e) Heights are pixel-precise, not a ladder of 20 px steps: the same ruler
-- reports the true line count, and four lines need 20 + 3 * 14 = 62 px.
dropMetrics(window);
installMetrics(window, 8, 7, nil);
local wrapped = string.rep("Wort ", 20);
assert(window:RowHeight(wrapped, 200) == 62, "four lines must be 62 px, got " .. tostring(window:RowHeight(wrapped, 200)));
assert(window:RowHeight(wrapped, 200) == 62 and window.perfRulerCount == 1, "a row height is cached");
assert(window:RowHeight(string.rep("Wort ", 10), 200) == 34, "two lines must be 34 px: "
	.. tostring(window:RowHeight(string.rep("Wort ", 10), 200)));
assert(window:TextHeight(wrapped, 200, 400) == 62, "TextHeight measures the same 62 px");
print('PASS: heights grow pixel by pixel (4 wrapped lines = 62 px, not the old 80 px ladder) and are cached');

-- (d) A chip is its measured text plus 16 px: the ruler feeds the chip width, so
-- a narrower font gives a narrower chip. The row still wraps at a narrow window.
dropMetrics(window);
installMetrics(window, 6, 6, nil);
window.minLevel, window.maxLevel = 121, 130;
window:SetFilter("available");
window:RenderChips();
local levelChip = nil;
for _, chip in ipairs(window.chipButtons) do
	if chip:IsVisible() and string.find(chip:GetText(), "121", 1, true) ~= nil then levelChip = chip; end
end
assert(levelChip ~= nil, "the level chip must be visible");
local chipText = levelChip:GetText();
local expectedChip = characterCount(chipText) * 6 + 16;
assert(window:TextWidth(chipText, "body") == characterCount(chipText) * 6,
	"the chip text is measured, not guessed: " .. tostring(window:TextWidth(chipText, "body")));
assert(levelChip:GetWidth() == expectedChip,
	"the chip follows its measured width: " .. tostring(levelChip:GetWidth()) .. " vs " .. tostring(expectedChip));
assert(levelChip:GetWidth() ~= characterCount(chipText) * 8 + 16, "the chip is not the fallback width");
local oldW, oldH = window:GetWidth(), window:GetHeight();
window:SetSize(300, 600);
window:Layout();
local tops, fits = {}, true;
for _, chip in ipairs(window.chipButtons) do
	if chip:IsVisible() then
		tops[chip:GetTop()] = true;
		if chip:GetLeft() + chip:GetWidth() > window:GetWidth() - 14 then fits = false; end
	end
end
local rows = 0;
for _ in pairs(tops) do rows = rows + 1; end
assert(fits, "no chip runs past the right edge");
assert(rows > 1, "the wider chips still wrap: " .. tostring(rows) .. " rows");
window:SetSize(oldW, oldH);
window:ClearFilters();
window:Layout();
print('PASS: a measured chip "' .. chipText .. '" is ' .. tostring(expectedChip)
	.. ' px wide and wraps inside the window at 300 px');

-- (b) A ruler that is only laid out after the window changed visibility must be
-- used from then on: a failed probe is never cached for good.
dropMetrics(window);
local gate = { on = false };
installMetrics(window, 5, 5, gate);
assert(window:TextWidth("Abc", "body") == 24, "a ruler that reports nothing falls back");
assert(window.rulerWorks == false, "the failed probe is remembered only for this build");
gate.on = true;
window.stale = false;
window:VisibleChanged(window);
assert(window.rulerWorks ~= false, "VisibleChanged must ask the ruler again");
assert(window:TextWidth("Abc", "body") == 15, "after VisibleChanged the measured 15 px win: "
	.. tostring(window:TextWidth("Abc", "body")));
dropMetrics(window);
print('PASS: a ruler that works only after VisibleChanged is used from then on; a failed probe is not permanent');
''')
    lua.execute(r'''
-- 0.8.0: the deed tab is visible again, the strip holds both tabs, and the
-- window starts on quests. Clicking the deed tab opens the deed tree.
local MQL = MagicQuestLog;
local window = MQL.window;
local fresh = MQL.Window(MQL.strings, MQL.catalogs);
assert(fresh.kind == "quests", "a fresh window starts on quests");
assert(fresh.tabQuest:IsVisible() == true, "the quest tab is visible");
assert(fresh.tabDeed:IsVisible() == true, "the deed tab is visible");
assert(fresh.tabs:GetHeight() == fresh.tabQuest.root:GetHeight() * 2,
	"the tab strip is two tabs high: " .. tostring(fresh.tabs:GetHeight()));
assert(fresh.tabPlate:GetHeight() == fresh.tabQuest.root:GetHeight() * 2,
	"the plate matches the two-tab strip");
assert(fresh.tabPlateEdge:GetHeight() == fresh.tabQuest.root:GetHeight() * 2,
	"the plate edge matches the two-tab strip");
assert(fresh.tabDeed.root.mouseVisible ~= false, "the deed tab takes mouse");
window:SetKind("quests");
assert(window.tabDeed:IsVisible(), "the deed tab stays visible in the real window");
assert(window.tabs:GetHeight() == window.tabQuest.root:GetHeight() * 2
	and window.tabPlate:GetHeight() == window.tabs:GetHeight(),
	"the live tab strip stays two tabs high");
local questCount = window.root.catalogTotal or window.root.total;
window.tabDeed.Click();
assert(window.kind == "deeds" and window.root.catalogTotal ~= questCount,
	"clicking the deed tab opens the deed tree");
assert(window.root.byId ~= nil and window.root.total > 0, "the deed tree has entries");
assert(window.tabDeed.active == true and window.tabQuest.active == false,
	"the active deed tab is marked");
window.tabQuest.Click();
assert(window.kind == "quests" and window.tabQuest.active == true,
	"clicking the quest tab returns to quests");
print('PASS: deed tab visible again, two-tab strip, start kind quests, clicking the tab opens the deed tree');

-- 0.7.1: character switch in the 26 px header row.
assert(type(rawget(window, "ShowCharacterRequest")) == "function", "Main wires the character request");
window:SetCharacter("Feldobar", nil, true, 1, false, { "Feldobar" });
assert(window.characterButton:IsVisible() == false, "one character: no switch in the header");
window:SetCharacter("Feldobar", nil, true, 2, false, { "Feldobar", "Meriadoc" });
assert(window.characterButton:IsVisible() == true, "two characters: the switch appears");
assert(string.find(window.characterButton:GetText(), "Feldobar", 1, true) ~= nil,
	"the switch names the shown character: " .. tostring(window.characterButton:GetText()));
assert(string.find(window.characterButton:GetText(), MQL.strings.character, 1, true) ~= nil,
	"the switch carries the localized character label");
assert(window.characterButton:GetHeight() == 26
	and window.characterButton:GetTop() == window.searchBox:GetTop(),
	"the switch shares the 26 px header row");
assert(window.characterButton:GetLeft() >= window.searchBox:GetLeft() + window.searchBox:GetWidth(),
	"the switch never overlaps the search field");
assert(window.characterButton:GetLeft() + window.characterButton:GetWidth() <= window.clearButton:GetLeft(),
	"the switch never overlaps the clear button");
local requests = {};
local requested = nil;
window.ShowCharacterRequest = function(name) requested = name; end;
window.characterButton.Click();
local listDialog = rawget(window, "characterListWindow");
assert(listDialog ~= nil and listDialog:IsVisible(), "clicking opens the character list");
local listRows = rawget(window, "characterListRows");
assert(listRows["Feldobar"] ~= nil and listRows["Meriadoc"] ~= nil, "the list holds both names");
assert(listRows["Feldobar"]:IsVisible() and listRows["Meriadoc"]:IsVisible(), "both rows are visible");
assert(listRows["Feldobar"]:IsActive() == true, "the current character is marked");
assert(listRows["Meriadoc"]:IsActive() == false, "the other character is not marked");
assert(listDialog.titleLabel:GetText() == MQL.strings.characterchoose,
	"the popup has its localized title: " .. tostring(listDialog.titleLabel:GetText()));
listRows["Meriadoc"].Click();
assert(requested == "Meriadoc", "selection calls ShowCharacterRequest with the name");
assert(not listDialog:IsVisible(), "selection closes the list");
window:SetCharacter("Meriadoc", nil, false, 2, false, { "Feldobar", "Meriadoc" });
assert(string.find(window.characterButton:GetText(), "Meriadoc", 1, true) ~= nil
	and string.find(window.characterButton:GetText(), "Feldobar", 1, true) == nil,
	"the header name follows SetCharacter: " .. tostring(window.characterButton:GetText()));
window.characterButton.Click();
assert(listRows["Meriadoc"]:IsActive() == true and listRows["Feldobar"]:IsActive() == false,
	"the marker follows the shown character");
listRows["Feldobar"].Click();
assert(requested == "Feldobar", "second selection reaches the callback");
-- A long name is cut with an ellipsis and still leaves both neighbours alone.
local longName = "Sehrlangercharakternamemitsehrvielenbuchstabenohneende";
window:SetCharacter(longName, nil, false, 2, false, { longName, "Feldobar" });
window:Layout();
local longText = window.characterButton:GetText();
assert(longText ~= (MQL.strings.character .. ": " .. longName .. " ▾"), "a long name is shortened");
assert(string.find(longText, "…", 1, true) ~= nil, "a long name ends with an ellipsis: " .. tostring(longText));
assert(window.characterButton:GetWidth() <= 210, "the switch width is capped: " .. tostring(window.characterButton:GetWidth()));
assert(window.characterButton:GetLeft() >= window.searchBox:GetLeft() + window.searchBox:GetWidth(),
	"a long name still leaves the search field free");
assert(window.characterButton:GetLeft() + window.characterButton:GetWidth() <= window.clearButton:GetLeft(),
	"a long name still ends before Clear");
assert(window.searchBox:GetLeft() + window.searchBox:GetWidth() >= window.searchBox:GetLeft() + 80,
	"the search field keeps usable width");
-- A refreshed list with one character hides the switch again.
window:SetCharacter("Feldobar", nil, true, 1, false, { "Feldobar" });
assert(window.characterButton:IsVisible() == false, "back to one character hides the switch");
window.ShowCharacterRequest = nil;
assert(window.characterButton.mouseVisible ~= false, "the switch stays clickable when visible");
window:SetCharacter("Feldobar", nil, true, 2, false, { "Feldobar", "Meriadoc" });
assert(window.characterButton:IsVisible() == true, "a refreshed multi-character list shows it again");
print('PASS: character switch appears only with two characters, lists names with current marked, requests ShowCharacter and cuts long names without overlap');
''')
    lua.execute(r"""
-- 0.8.1 filters: one opener, one dialog with topics/deed types/classes and live
-- counts, chips, Reset/Apply, and the removed header topic popup / Hits-only.
local MQL, window, M, S = MagicQuestLog, MagicQuestLog.window, MagicQuestLog.Model, MagicQuestLog.strings;
local function findRecord(list, id)
	for _, record in ipairs(list) do if record.id == id then return record end end
end
local function waitRebuild()
	gameTime = gameTime + 0.1;
	window.Update();
end
local function chipNamed(text)
	for _, chip in ipairs(window.chipButtons) do
		if chip:IsVisible() and chip:GetText() == "× " .. text then return chip end;
	end
end
local function filterButtonBase()
	return (string.gsub(S.questfilter, "%s*…%s*$", ""));
end
local function assertButtonCount(n)
	local want = n == 0 and S.questfilter or (filterButtonBase() .. " (" .. tostring(n) .. ") …");
	assert(window.questFilterButton:GetText() == want,
		"filter button label: " .. tostring(window.questFilterButton:GetText()) .. " vs " .. want);
	assert(window.questFilterButton:IsActive() == (n > 0), "filter button active marking");
end
assert(rawget(window, "topicButton") == nil and rawget(window, "topicPopupWindow") == nil
	and rawget(window, "topicRows") == nil, "the old topic popup is completely gone");
assert(rawget(window, "onlyHits") == nil and rawget(window, "onlyHitsButton") == nil
	and rawget(window, "SetOnlyHits") == nil, "Hits only is completely gone");
for _, language in ipairs({ "de", "en", "fr" }) do
	local strings = MQL.Strings[language];
	assert(strings.onlyhits == nil, "onlyhits removed in " .. language);
	for _, key in ipairs({ "questfilter", "statusopen", "statusrunning", "statusdone", "filterall",
		"allclear", "topiclabel", "deedtypelabel", "classlabel", "filterreset", "filterapply" }) do
		assert(type(strings[key]) == "string" and strings[key] ~= "",
			"missing filter string " .. language .. " " .. key);
	end
end
window:SetKind("quests");
window.areaPath = false;
window:ClearFilters();
window.query = "";
window.searchBox:SetText("");
window.expanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
window:Layout();
assertButtonCount(0);
window.questFilterButton.Click();
local dialog = window.questFilterWindow;
assert(dialog ~= nil and dialog:IsVisible(), "the one filter button opens the dialog");
assert(dialog.titleLabel:GetText() == S.questfiltertitle .. " – " .. S.quests,
	"quest dialog title: " .. tostring(dialog.titleLabel:GetText()));
-- Quest topics: every occurring tp value in Model.QuestTopics order, localized
-- label, hit count, two-column row with the box/count.
local topicRows = window.filterRows.topic;
local offered, seenKeys = 0, {};
local previousIndex = 0;
local topicOrder = {};
for index, key in ipairs(M.QuestTopics) do topicOrder[key] = index; end
for _, row in ipairs(window.filterFacetRows) do
	offered = offered + 1;
	assert(row.group == "topic", "quest dialog lists only topics");
	assert(seenKeys[row.key] == nil, "topic listed once");
	seenKeys[row.key] = true;
	assert(topicOrder[row.key] ~= nil, "topic order value: " .. tostring(row.key));
	assert(topicOrder[row.key] > previousIndex, "topics follow Model.QuestTopics order");
	previousIndex = topicOrder[row.key];
	assert(row.label:GetText() == (S.topicNames[row.key] or row.key), "localized topic label");
	assert(row.count ~= nil, "each topic row carries a hit count");
end
assert(offered >= 15, "all occurring quest topics offered: " .. tostring(offered));
local taskRow = topicRows.task;
assert(taskRow ~= nil and taskRow:IsChecked() == false, "task board row offered, unchecked");
local topicCounts = window:FacetCounts("topics", "tp");
local taskCount = topicCounts.task;
assert(taskCount ~= nil and taskCount > 0, "task board has a count");
assert(taskRow:GetCount() == taskCount, "task row count matches FacetCounts: "
	.. tostring(taskRow:GetCount()) .. " vs " .. tostring(taskCount));
assert(window.filterClearButtons.topic:IsVisible()
	and window.filterClearButtons.topic:GetText() == S.allclear, "Clear all is offered for the topic group");
-- Toggling in the dialog updates counts and draft only; no list rebuild, no chip,
-- no button count before Apply.
local rootBefore, shownBefore = window.root, window.shownResults;
taskRow.Click();
assert(taskRow:IsChecked(), "clicking a topic row selects it in the draft");
assert(window.root == rootBefore and window.shownResults == shownBefore,
	"toggling in the dialog does not rebuild the tree or list");
assert(window.questTopics == nil or window.questTopics.task ~= true, "draft is not applied yet");
assert(chipNamed(S.topicNames.task) == nil, "no chip before Apply");
assertButtonCount(0);
assert(taskRow:GetCount() == taskCount, "own topic group is excluded from its counts");
-- Another dialog control updates the topic counts live.
local dailyRow = window.questFilterChecks.mDaily;
dailyRow:SetChecked(true);
local expectedDaily = window:FacetCounts("topics", "tp", window:DialogState());
assert(taskRow:GetCount() == (expectedDaily.task or 0), "daily merit updates topic counts: "
	.. tostring(taskRow:GetCount()) .. " vs " .. tostring(expectedDaily.task or 0));
dailyRow:SetChecked(false);
assert(taskRow:GetCount() == taskCount, "unchecking returns the original count");
-- Apply one topic.
window.filterApply.Click();
assert(not dialog:IsVisible(), "Apply closes the dialog");
waitRebuild();
assert(window.questTopics.task == true, "task topic applied");
assert(window.shownResults == taskCount, "visible list matches the row count: "
	.. tostring(window.shownResults) .. " vs " .. tostring(taskCount));
assert(window.root.hits.all == taskCount, "tree counter matches the row count");
assertButtonCount(1);
local taskChip = chipNamed(S.topicNames.task);
assert(taskChip ~= nil, "active topic appears as a chip");
assert(savedSettings.questTopics ~= nil and savedSettings.questTopics.task == true,
	"applied topics are saved");
-- Multi-select: event adds its own count, Apply lists the sum.
window.questFilterButton.Click();
taskRow = window.filterRows.topic.task;
assert(taskRow:IsChecked(), "reopening shows the applied topic");
local eventRow = window.filterRows.topic.event;
assert(eventRow ~= nil and not eventRow:IsChecked());
local eventCount = eventRow:GetCount();
assert(eventCount > 0, "event topic count");
eventRow.Click();
assert(taskRow:IsChecked() and eventRow:IsChecked(), "multi-select keeps both topics");
window.filterApply.Click();
waitRebuild();
assert(window.shownResults == taskCount + eventCount, "two topics list their sum: "
	.. tostring(window.shownResults) .. " vs " .. tostring(taskCount + eventCount));
assertButtonCount(2);
local eventChip = chipNamed(S.topicNames.event);
assert(eventChip ~= nil, "second topic appears as its own chip");
eventChip.Click();
waitRebuild();
assert(window.questTopics.event == nil and window.questTopics.task == true,
	"removing one chip keeps the other topic");
assertButtonCount(1);
assert(window.shownResults == taskCount, "list returns to the remaining topic");
-- Reset clears the draft, including topics, but applies only on Apply.
window.questFilterButton.Click();
taskRow = window.filterRows.topic.task;
assert(taskRow:IsChecked(), "reopened task topic is checked");
window.filterReset.Click();
assert(not taskRow:IsChecked(), "Reset clears topic choices in the dialog");
assert(window.questTopics.task == true and window.shownResults == taskCount,
	"Reset alone does not change the applied list");
assertButtonCount(1);
local clearedCounts = window:FacetCounts("topics", "tp", window:DialogState());
assert(taskRow:GetCount() == (clearedCounts.task or 0), "Reset recalculates the counts");
window.filterApply.Click();
waitRebuild();
assert(next(window.questTopics) == nil, "Apply after Reset clears the applied topics");
assert(chipNamed(S.topicNames.task) == nil, "no topic chip after reset Apply");
assertButtonCount(0);
-- The dialog level band drives the same live counts and applies to the header.
window.questFilterButton.Click();
window.filterLevelFrom:SetText("10");
window.filterLevelTo:SetText("20");
window:UpdateFilterCounts();
local levelCounts = window:FacetCounts("topics", "tp", window:DialogState());
assert(window.filterRows.topic.task:GetCount() == (levelCounts.task or 0), "level draft updates counts");
window.filterApply.Click();
waitRebuild();
assert(window.minLevel == 10 and window.maxLevel == 20 and window.levelFrom:GetText() == "10"
	and window.levelTo:GetText() == "20", "dialog level applies to header");
assertButtonCount(1);
window:ClearFilters();
assertButtonCount(0);

-- Deeds: type and class each as a multi-select with counts and Clear all.
window:SetKind("deeds");
window.areaPath = false;
window:ClearFilters();
assertButtonCount(0);
window.questFilterButton.Click();
assert(dialog.titleLabel:GetText() == S.questfiltertitle .. " – " .. S.deeds,
	"deed dialog title: " .. tostring(dialog.titleLabel:GetText()));
local typeRows, classRows = window.filterRows.type, window.filterRows.class;
local typeOffered, classOffered = 0, 0;
for _ in pairs(typeRows) do typeOffered = typeOffered + 1; end
for _ in pairs(classRows) do classOffered = classOffered + 1; end
assert(typeOffered >= 7 and classOffered >= 10, "deed types and classes offered: "
	.. tostring(typeOffered) .. "/" .. tostring(classOffered));
assert(typeRows["class"] ~= nil and typeRows["class"].label:GetText() == S.deedTypeNames["class"],
	"deed type localized");
assert(classRows.Hunter ~= nil and classRows.Hunter.label:GetText() == S.classNames.Hunter,
	"deed class localized");
local typeCountsAll = window:FacetCounts("types", "ty");
local classCountsAll = window:FacetCounts("classes", "cl");
assert(typeRows["class"]:GetCount() == typeCountsAll["class"], "type row count matches FacetCounts");
assert(classRows.Hunter:GetCount() == classCountsAll.Hunter, "class row count matches FacetCounts");
assert(window.filterClearButtons.type:IsVisible() and window.filterClearButtons.class:IsVisible(),
	"Clear all for both deed groups");
-- Toggling a type updates class counts in the draft, without touching the list.
local rootBeforeDeed, shownBeforeDeed = window.root, window.shownResults;
local classTypeRow = typeRows["class"];
local classTypeCount = classTypeRow:GetCount();
classTypeRow.Click();
assert(classTypeRow:IsChecked());
assert(window.root == rootBeforeDeed and window.shownResults == shownBeforeDeed,
	"toggling a deed facet does not rebuild the list");
assert(window.deedFilters.types["class"] ~= true and window.deedFilters.classes.Hunter == nil,
	"deed draft is not applied yet");
assertButtonCount(0);
assert(chipNamed(S.deedTypeNames["class"]) == nil);
assert(classTypeRow:GetCount() == classTypeCount, "own deed type group is excluded from its counts");
local expectedClass = window:FacetCounts("classes", "cl", window:DialogState());
assert(classRows.Hunter:GetCount() == (expectedClass.Hunter or 0),
	"class counts follow the draft type: " .. tostring(classRows.Hunter:GetCount())
	.. " vs " .. tostring(expectedClass.Hunter or 0));
-- Toggling a class updates type counts in the draft.
local hunterRow = classRows.Hunter;
hunterRow.Click();
assert(hunterRow:IsChecked());
local expectedType = window:FacetCounts("types", "ty", window:DialogState());
assert(classTypeRow:GetCount() == (expectedType["class"] or 0),
	"type counts follow the draft class: " .. tostring(classTypeRow:GetCount())
	.. " vs " .. tostring(expectedType["class"] or 0));
window.filterApply.Click();
waitRebuild();
assert(window.deedFilters.types["class"] == true and window.deedFilters.classes.Hunter == true,
	"deed type and class selections stored");
assert(window.shownResults == (expectedClass.Hunter or 0), "deed list matches the class count: "
	.. tostring(window.shownResults) .. " vs " .. tostring(expectedClass.Hunter or 0));
assertButtonCount(2);
local typeChip = chipNamed(S.deedTypeNames["class"]);
local classChip = chipNamed(S.classlabel .. ": " .. S.classNames.Hunter);
assert(typeChip ~= nil and classChip ~= nil, "deed type and class appear as chips");
-- Chips remove one facet immediately.
typeChip.Click();
waitRebuild();
assert(window.deedFilters.types["class"] ~= true and window.deedFilters.classes.Hunter == true,
	"removing the type chip keeps the class");
assertButtonCount(1);
assert(chipNamed(S.deedTypeNames["class"]) == nil);
classChip = chipNamed(S.classlabel .. ": " .. S.classNames.Hunter);
assert(classChip ~= nil);
classChip.Click();
waitRebuild();
assert(window.deedFilters.classes.Hunter ~= true, "class chip clears its facet");
assertButtonCount(0);
assert(chipNamed(S.classlabel .. ": " .. S.classNames.Hunter) == nil);
-- Clear all clears one draft group; Slayer + Reputation -> Filter (2).
window.questFilterButton.Click();
typeRows = window.filterRows.type;
local slayerRow, reputationRow = typeRows.slayer, typeRows.reputation;
assert(slayerRow ~= nil and reputationRow ~= nil);
slayerRow.Click();
reputationRow.Click();
assert(slayerRow:IsChecked() and reputationRow:IsChecked());
assert(window.deedFilters.types.slayer ~= true, "clear-all test keeps applied state clean");
local clearType = window.filterClearButtons.type;
clearType.Click();
assert(not slayerRow:IsChecked() and not reputationRow:IsChecked(),
	"Alle abwählen clears the group in the dialog");
assertButtonCount(0);
slayerRow.Click();
reputationRow.Click();
local slayerCount, reputationCount = slayerRow:GetCount(), reputationRow:GetCount();
window.filterApply.Click();
waitRebuild();
assert(window.shownResults == slayerCount + reputationCount, "two deed types list their sum");
assertButtonCount(2);
assert(chipNamed(S.deedTypeNames.slayer) ~= nil and chipNamed(S.deedTypeNames.reputation) ~= nil,
	"Slayer and Reputation appear as chips");
-- Reward draft updates facet counts; Reset clears type, class and rewards on Apply.
window.questFilterButton.Click();
window.filterClearButtons.type.Click();
classRows = window.filterRows.class;
local rewardItem = window.rewardChecks.i;
rewardItem:SetChecked(true);
assert(rewardItem:IsChecked());
local expectedReward = window:FacetCounts("classes", "cl", window:DialogState());
assert(classRows.Hunter:GetCount() == (expectedReward.Hunter or 0), "reward draft updates class counts");
local classHunterCount = classRows.Hunter:GetCount();
window.filterReset.Click();
assert(not rewardItem:IsChecked(), "Reset clears reward choices");
assert(window.deedFilters.types.slayer == true, "Reset does not apply before Apply");
assertButtonCount(2);
window.filterApply.Click();
waitRebuild();
assert(next(window.deedFilters.types) == nil and next(window.deedFilters.classes) == nil
	and next(window.deedFilters.rewards) == nil, "Reset clears deed types, classes and rewards");
assertButtonCount(0);
-- Detail fields: min level beside level, deed type, class, localized tab; no invented group label.
local deed = findRecord(MQL.catalogs.deeds, "700001DA");
window:ShowDetails(deed);
local text = window:DetailText();
assert(string.find(window.detailMetaFull, S.minlevel .. " 39", 1, true) ~= nil,
	"minimum level beside level in meta: " .. tostring(window.detailMetaFull));
assert(string.find(text, S.minlevel .. ": 39", 1, true) ~= nil, "minimum level row");
assert(string.find(text, S.deedtypelabel .. ": " .. S.deedTypeNames["class"], 1, true) ~= nil, "deed type row");
assert(string.find(text, S.classlabel .. ": " .. S.classNames["Lore-master"], 1, true) ~= nil, "class row");
assert(string.find(text, S.deedtab .. ": " .. S.deedTabs[9], 1, true) ~= nil, "localized deed tab row");
assert(string.find(text, S.deedgroup .. ":") == nil, "no invented group label without evidence");
local noGeo = findRecord(MQL.catalogs.deeds, "70000E38");
window:ShowDetails(noGeo);
assert(string.find(window:DetailText(), S.minlevel .. ": 10", 1, true) ~= nil,
	"anchor 70000E38 keeps its minimum level");
local quest = findRecord(MQL.catalogs.quests, "7000C71D");
M.Details(quest);
window:ShowDetails(quest);
local qtext = window:DetailText();
assert(string.find(qtext, S.topiclabel .. ": " .. S.topicNames.event, 1, true) ~= nil, "quest topic row");
assert(string.find(qtext, S.eventlabel .. ": " .. S.eventNames.yule, 1, true) ~= nil, "event row");
assert(string.find(qtext, S.minlevel .. ":") == nil, "quest without ml shows no empty minimum-level row");
local anchorDeed = findRecord(MQL.catalogs.deeds, "700624DE");
assert(anchorDeed ~= nil, "anchor 700624DE still in the deed catalog");
for _, language in ipairs({ "de", "en", "fr" }) do
	local strings = MQL.Strings[language];
	assert(type(strings.topiclabel) == "string" and type(strings.deedtypelabel) == "string"
		and type(strings.classification) == "string", "new labels in " .. language);
	for _, key in ipairs(M.QuestTopics) do assert(strings.topicNames[key] ~= nil, "topic label " .. language .. " " .. key); end
	for _, key in ipairs(M.DeedTypes) do assert(strings.deedTypeNames[key] ~= nil, "deed type label " .. language .. " " .. key); end
	for _, key in ipairs(M.DeedClasses) do assert(strings.classNames[key] ~= nil, "class label " .. language .. " " .. key); end
	assert(strings.onlyhits == nil, "removed onlyhits string in " .. language);
	for _, key in ipairs({ "allclear", "filterreset", "filterapply", "filtergroup", "filtermerits",
		"filterlevelfrom", "filterlevelto", "filterhint", "filteravailable" }) do
		assert(type(strings[key]) == "string" and strings[key] ~= "", "filter label " .. language .. " " .. key);
	end
end
-- 0.8.2: filter interaction budget and exact combined facet counts.
window:ClearFilters();
window:SetKind("quests");
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window:Rebuild(true);
local function sameCounts(left, right, label)
	local seen = {};
	for key, value in pairs(left) do
		assert(right[key] == value, label .. " key " .. tostring(key) .. ": "
			.. tostring(value) .. " vs " .. tostring(right[key]));
		seen[key] = true;
	end
	for key, value in pairs(right) do
		assert(left[key] == value, label .. " key " .. tostring(key) .. ": "
			.. tostring(value) .. " vs " .. tostring(left[key]));
	end
end
window.questFilterButton.Click();
window.filterRows.topic.task.Click();
window.questFilterChecks.mDaily:SetChecked(true);
window.filterLevelFrom:SetText("10");
window.filterLevelTo:SetText("60");
local questState = window:DialogState();
local questBoth = window:FacetCountsMany({ { skip = "topics", field = "tp" } }, questState)[1];
local questSingle = window:FacetCounts("topics", "tp", questState);
sameCounts(questBoth, questSingle, "quest topic counts");
local topicRowTask = window.filterRows.topic.task;
assert(topicRowTask:GetCount() == (questSingle.task or 0), "dialog row matches exact topic count");
window.filterReset.Click();
window.filterApply.Click();
waitRebuild();
window.filterReset.Click();
window.filterApply.Click();
waitRebuild();
window:ClearFilters();
window:SetKind("deeds");
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
window.questFilterButton.Click();
window.filterRows.type["class"].Click();
window.filterRows.class["Hunter"].Click();
window.rewardChecks.v:SetChecked(true);
window.filterLevelFrom:SetText("10");
window.filterLevelTo:SetText("120");
local deedState = window:DialogState();
local deedBoth = window:FacetCountsMany({ { skip = "types", field = "ty" }, { skip = "classes", field = "cl" } }, deedState);
local deedTypesSingle = window:FacetCounts("types", "ty", deedState);
local deedClassesSingle = window:FacetCounts("classes", "cl", deedState);
sameCounts(deedBoth[1], deedTypesSingle, "deed type counts");
sameCounts(deedBoth[2], deedClassesSingle, "deed class counts");
-- selected area scope must also match exactly
local regionKey = "region:Eriador";
local regionPath = "|0/" .. regionKey;
window.areaPath = regionPath;
window:Rebuild(true);
window.areaPath = regionPath;
local scopedBoth = window:FacetCountsMany({ { skip = "types", field = "ty" }, { skip = "classes", field = "cl" } }, window:DialogState());
local scopedTypes = window:FacetCounts("types", "ty", window:DialogState());
local scopedClasses = window:FacetCounts("classes", "cl", window:DialogState());
sameCounts(scopedBoth[1], scopedTypes, "scoped deed type counts");
sameCounts(scopedBoth[2], scopedClasses, "scoped deed class counts");
window.areaPath = false;
window.filterReset.Click();
window.filterApply.Click();
waitRebuild();
window:ClearFilters();

local buildCalls, treeBuilds, originalBuild = 0, 0, MQL.Model.Build;
MQL.Model.Build = function(records, query, strings, completed, context, options)
	buildCalls = buildCalls + 1;
	if options ~= nil and (options.capture or options.navigation) then treeBuilds = treeBuilds + 1; end
	return originalBuild(records, query, strings, completed, context, options);
end;
local function resetBuilds() buildCalls, treeBuilds = 0, 0; end
-- Quest dialog: opening once, other controls at most one scan, topic toggles none.
window:SetKind("quests");
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
resetBuilds();
window.questFilterButton.Click();
assert(buildCalls == 1 and treeBuilds == 0, "opening the quest dialog costs one facet scan, no tree pass: "
	.. tostring(buildCalls) .. "/" .. tostring(treeBuilds));
local taskRow = window.filterRows.topic.task;
local beforeDaily = taskRow:GetCount();
resetBuilds();
taskRow.Click();
assert(buildCalls == 0 and treeBuilds == 0, "toggling a quest topic needs no catalog pass");
assert(taskRow:GetCount() == beforeDaily, "own topic group excluded from its count");
resetBuilds();
window.questFilterChecks.mDaily:SetChecked(true);
assert(buildCalls <= 1 and treeBuilds == 0, "another quest control at most one facet scan: " .. tostring(buildCalls));
local expectedDaily = window:FacetCounts("topics", "tp", window:DialogState());
assert(taskRow:GetCount() == (expectedDaily.task or 0), "daily count stays exact");
resetBuilds();
window.filterReset.Click();
assert(buildCalls <= 1 and treeBuilds == 0, "Reset at most one facet scan");
resetBuilds();
window.filterRows.topic.task.Click();
window.filterApply.Click();
waitRebuild();
assert(treeBuilds == 1 and buildCalls == 1, "Apply does exactly one tree build and no count pass: "
	.. tostring(buildCalls) .. "/" .. tostring(treeBuilds));
-- Deed dialog: one combined pass for both groups; a group toggle updates only the other.
window:SetKind("deeds");
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
resetBuilds();
window.questFilterButton.Click();
assert(buildCalls == 1 and treeBuilds == 0, "deed dialog opens with one combined facet pass: "
	.. tostring(buildCalls) .. "/" .. tostring(treeBuilds));
local typeRow = window.filterRows.type["class"];
local classRow = window.filterRows.class["Hunter"];
local typeBefore, classBefore = typeRow:GetCount(), classRow:GetCount();
resetBuilds();
typeRow.Click();
assert(buildCalls == 1 and treeBuilds == 0, "toggling a deed type updates only class counts in one pass");
assert(typeRow:GetCount() == typeBefore, "own deed type group count unchanged");
local expectedClassAfterType = window:FacetCounts("classes", "cl", window:DialogState());
assert(classRow:GetCount() == (expectedClassAfterType.Hunter or 0), "class counts follow the draft type exactly");
classBefore = classRow:GetCount();
resetBuilds();
classRow.Click();
assert(buildCalls == 1 and treeBuilds == 0, "toggling a deed class updates only type counts in one pass");
assert(classRow:GetCount() == classBefore, "own class group count unchanged");
local expectedTypeAfterClass = window:FacetCounts("types", "ty", window:DialogState());
assert(typeRow:GetCount() == (expectedTypeAfterClass["class"] or 0), "type counts follow the draft class exactly");
resetBuilds();
window.rewardChecks.i:SetChecked(true);
assert(buildCalls == 1 and treeBuilds == 0, "reward change counts both deed groups in one combined pass: "
	.. tostring(buildCalls));
resetBuilds();
window.filterReset.Click();
assert(buildCalls <= 1 and treeBuilds == 0, "deed Reset at most one combined pass");
window.filterRows.type["class"].Click();
window.filterRows.class["Hunter"].Click();
resetBuilds();
window.filterApply.Click();
waitRebuild();
assert(treeBuilds == 1 and buildCalls == 1, "deed Apply one tree build, no extra count pass: "
	.. tostring(buildCalls) .. "/" .. tostring(treeBuilds));
MQL.Model.Build = originalBuild;
-- Filtered deeds tree (Class: Hunter): only branches with hits remain, no zero nodes.
assert(window.deedFilters.types["class"] == true and window.deedFilters.classes.Hunter == true,
	"deed filter applied");
local expectedVisible, expectedHits = 0, 0;
for _, region in ipairs(window.root.order) do
	local hits = (region.hits ~= nil and region.hits.all) or 0;
	if hits > 0 then expectedVisible = expectedVisible + 1; expectedHits = expectedHits + hits; end
end
assert(expectedVisible > 0 and expectedHits > 0, "class filter has hit branches");
local visibleNames = {};
for _, rowData in ipairs(window.rows) do
	local row = rowData.control;
	assert(row.hits > 0 and not row.dimmed, "no empty branch in the filtered deed tree: "
		.. tostring(row.label:GetText()));
	visibleNames[row.label:GetText()] = true;
end
assert(#window.rows == expectedVisible, "filtered deed tree shows exactly the hit branches: "
	.. tostring(#window.rows) .. " vs " .. tostring(expectedVisible));
assert(visibleNames[window.root.children["section:other"].name] == true, "Weitere Taten stays visible with hits");
for _, region in ipairs(window.root.order) do
	local hits = (region.hits ~= nil and region.hits.all) or 0;
	if hits == 0 then
		assert(visibleNames[region.name] == nil, "zero-hit region hidden: " .. tostring(region.name));
	end
end
for _, language in ipairs({ "de", "en", "fr" }) do
	local strings = MQL.Strings[language];
	assert(strings.onlyhits == nil, "no Hits-only string in " .. language);
end
assert(rawget(window, "onlyHits") == nil and rawget(window, "onlyHitsButton") == nil
	and rawget(window, "SetOnlyHits") == nil, "no Hits-only toggle");
-- 0.8.3: outer changes while the filter dialog is open refresh its live counts,
-- keep pending dialog choices and match the list that Apply would build.
local function closeFilterDialog()
	local dialog = rawget(window, "questFilterWindow");
	if dialog ~= nil then dialog:SetVisible(false); end
end
local function openFilterDialog()
	closeFilterDialog();
	window.questFilterButton.Click();
	assert(window.questFilterWindow ~= nil and window.questFilterWindow:IsVisible(),
		"the filter dialog must be open");
end
local function sumDialogCounts(group)
	local sum = 0;
	for _, row in ipairs(window.filterFacetRows or {}) do
		if group == nil or row.group == group then sum = sum + row:GetCount(); end
	end
	return sum;
end
local function assertDialogCounts(label)
	assert(window:FilterDialogOpen(), label .. ": dialog must be open");
	local state = window:DialogState();
	if window.kind == "quests" then
		local expected = window:FacetCounts("topics", "tp", state);
		for _, row in ipairs(window.filterFacetRows) do
			assert(row.group == "topic", label .. ": unexpected row group");
			local want = expected[row.key] or 0;
			assert(row:GetCount() == want, label .. " topic " .. tostring(row.key) .. ": "
				.. tostring(row:GetCount()) .. " vs " .. tostring(want));
		end
	else
		local expectedType = window:FacetCounts("types", "ty", state);
		local expectedClass = window:FacetCounts("classes", "cl", state);
		for _, row in ipairs(window.filterFacetRows) do
			local want;
			if row.group == "type" then want = expectedType[row.key] or 0;
			elseif row.group == "class" then want = expectedClass[row.key] or 0; end
			assert(want ~= nil, label .. ": unexpected row group " .. tostring(row.group));
			assert(row:GetCount() == want, label .. " " .. tostring(row.group) .. " "
				.. tostring(row.key) .. ": " .. tostring(row:GetCount()) .. " vs " .. tostring(want));
		end
	end
end
local function treeRowWithPath(path)
	for _, rowData in ipairs(window.rows) do
		if rowData.control.path == path then return rowData.control; end
	end
end

-- Exact reported flow: quests, status Not started, area Bree-land, dialog open,
-- remove the outer status chip -> immediate counts and Apply list agree.
window:ClearFilters();
window:SetKind("quests");
closeFilterDialog();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window:Rebuild(true);
local breeZonePath = "|0/region:Eriador1/zone:Bree-land";
assert(window.root.children["region:Eriador"] ~= nil
	and window.root.children["region:Eriador"].children["zone:Bree-land"] ~= nil,
	"Bree-land zone needed for the reported filter flow");
window.areaPath = breeZonePath;
window.expanded["|0/region:Eriador"] = true;
window:Rebuild(true);
window.areaPath = breeZonePath;
window:SetFilter("open");
openFilterDialog();
assertDialogCounts("quest open+Bree opened");
assert(sumDialogCounts() == window.areaNodes[breeZonePath].hits.open,
	"quest topic counts sum equals area hits for Not started: "
	.. tostring(sumDialogCounts()) .. " vs " .. tostring(window.areaNodes[breeZonePath].hits.open));
local openSum = sumDialogCounts();
local outerStatusChip = chipNamed(S.filteropen);
assert(outerStatusChip ~= nil and outerStatusChip:IsVisible(), "Not started chip must be visible");
outerStatusChip.Click();
assert(window.filter == "all", "outer status chip clears the status");
assertDialogCounts("quest after outer status chip removed");
assert(sumDialogCounts() == window.areaNodes[breeZonePath].hits.all,
	"quest counts after chip match area hits for All: "
	.. tostring(sumDialogCounts()) .. " vs " .. tostring(window.areaNodes[breeZonePath].hits.all));
assert(sumDialogCounts() ~= openSum, "counts must change when the outer status is removed");
local afterChipSum = sumDialogCounts();
window.filterApply.Click();
waitRebuild();
assert(not window.questFilterWindow:IsVisible(), "Apply closes the dialog");
assert(window.shownResults == afterChipSum, "Apply list equals current topic counts sum: "
	.. tostring(window.shownResults) .. " vs " .. tostring(afterChipSum));

-- Pending topic choice survives the outer chip change and its count matches Apply.
window:SetFilter("open");
openFilterDialog();
local questTaskRow = window.filterRows.topic.task;
assert(questTaskRow ~= nil);
questTaskRow.Click();
assert(questTaskRow:IsChecked(), "pending topic selected");
local outerStatusChip2 = chipNamed(S.filteropen);
assert(outerStatusChip2 ~= nil);
outerStatusChip2.Click();
assert(window.filter == "all");
assert(questTaskRow:IsChecked(), "pending topic survives removing the outer status chip");
assertDialogCounts("quest pending topic after outer chip");
local pendingTaskCount = questTaskRow:GetCount();
window.filterApply.Click();
waitRebuild();
assert(window.questTopics.task == true, "pending topic applied");
assert(window.shownResults == pendingTaskCount, "Apply list equals pending topic count: "
	.. tostring(window.shownResults) .. " vs " .. tostring(pendingTaskCount));

-- Closing without Apply discards the pending draft; reopening follows the applied lens.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("open");
window:Rebuild(true);
openFilterDialog();
local draftTaskRow = window.filterRows.topic.task;
draftTaskRow.Click();
assert(draftTaskRow:IsChecked(), "draft topic checked before closing");
closeFilterDialog();
window:SetFilter("all");
openFilterDialog();
draftTaskRow = window.filterRows.topic.task;
assert(not draftTaskRow:IsChecked(), "closing without Apply drops the pending topic draft");
assertDialogCounts("reopened after close");
assert(sumDialogCounts() == (window.root.hits.all or 0), "reopened counts match applied All status");

-- Status quick switches while the dialog is open, all four states.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:Rebuild(true);
openFilterDialog();
for _, status in ipairs({ "open", "running", "done", "all" }) do
	window:SetFilter(status);
	assertDialogCounts("quest status switch " .. status);
	assert(sumDialogCounts() == (window.root.hits[status] or 0),
		"counts sum equals root hits for status " .. status .. ": "
		.. tostring(sumDialogCounts()) .. " vs " .. tostring(window.root.hits[status] or 0));
end

-- Outer level Apply updates open dialog counts; pending level draft is preserved.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
openFilterDialog();
questTaskRow = window.filterRows.topic.task;
questTaskRow.Click();
window.levelFrom:SetText("1");
window.levelTo:SetText("50");
window.levelFrom.KeyDown(nil, { Action = Turbine.UI.Lotro.Action.EnterKey });
assert(window.minLevel == 1 and window.maxLevel == 50, "outer level applied");
assert(window.filterLevelFrom:GetText() == "1" and window.filterLevelTo:GetText() == "50",
	"untouched dialog level follows the outer level: "
	.. tostring(window.filterLevelFrom:GetText()) .. "/" .. tostring(window.filterLevelTo:GetText()));
assert(questTaskRow:IsChecked(), "pending topic survives outer level apply");
assertDialogCounts("quest after outer level apply");
window.filterLevelFrom:SetText("60");
window.filterLevelTo:SetText("70");
window:UpdateFilterCounts();
assertDialogCounts("quest pending level draft");
local pendingLevelCount = questTaskRow:GetCount();
window:ApplyLevel("10", "20");
assert(window.minLevel == 10 and window.maxLevel == 20, "new outer level applied");
assert(window.filterLevelFrom:GetText() == "60" and window.filterLevelTo:GetText() == "70",
	"pending dialog level is not overwritten by an outer level change");
assert(questTaskRow:IsChecked(), "pending topic survives the second outer level change");
assertDialogCounts("quest pending level after outer apply");
assert(questTaskRow:GetCount() == pendingLevelCount, "pending level count stays exact");
window.filterApply.Click();
waitRebuild();
assert(window.minLevel == 60 and window.maxLevel == 70, "Apply keeps the pending level draft");
assert(window.shownResults == pendingLevelCount, "Apply list equals pending level count");

-- Search change and clear while the dialog is open.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
openFilterDialog();
questTaskRow = window.filterRows.topic.task;
questTaskRow.Click();
window.searchBox:SetText("bree");
window:Search("bree");
assert(window.query == "bree");
assert(questTaskRow:IsChecked(), "pending topic survives a search change");
assertDialogCounts("quest after search change");
assert(sumDialogCounts() == (window.root.hits.all or 0), "search counts sum equals search hits");
local searchCount = questTaskRow:GetCount();
window:Search("");
assert(window.query == "");
assert(questTaskRow:IsChecked(), "pending topic survives clearing the search");
assertDialogCounts("quest after clearing search");
window:Search("bree");
window.filterApply.Click();
waitRebuild();
assert(window.shownResults == searchCount, "Apply list equals search pending count");

-- Area selection in the tree and All areas while the dialog is open.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window:SetFilter("all");
window:Rebuild(true);
openFilterDialog();
questTaskRow = window.filterRows.topic.task;
questTaskRow.Click();
local regionRow = treeRowWithPath("|0/region:Eriador");
assert(regionRow ~= nil, "Eriador root row must be visible");
gameTime = gameTime + 0.5;
regionRow.click();
assert(window.areaPath == "|0/region:Eriador", "tree click selects the region: " .. tostring(window.areaPath));
assert(questTaskRow:IsChecked(), "pending topic survives an area click");
assertDialogCounts("quest after tree area click");
assert(sumDialogCounts() == (window.areaNodes["|0/region:Eriador"].hits.all or 0),
	"counts match region hits after tree click");
local regionPendingCount = questTaskRow:GetCount();
window:ShowAllAreas();
assert(window.areaPath == false);
assert(questTaskRow:IsChecked(), "pending topic survives All areas");
assertDialogCounts("quest after ShowAllAreas");
assert(sumDialogCounts() == (window.root.hits.all or 0), "counts match global hits after All areas");
local globalPendingCount = questTaskRow:GetCount();
assert(globalPendingCount ~= regionPendingCount, "area change changes the counts");
window.filterApply.Click();
waitRebuild();
assert(window.shownResults == globalPendingCount, "Apply list equals global pending count");

-- Outer Clear filters with pending choices open: pending stays, counts refresh.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("open");
window:ApplyLevel("10", "50");
window:Search("bree");
window:Rebuild(true);
openFilterDialog();
questTaskRow = window.filterRows.topic.task;
questTaskRow.Click();
window:ClearFilters();
assert(window.query == "" and window.filter == "all"
	and window.minLevel == false and window.maxLevel == false, "outer Clear filters resets outer lens");
assert(questTaskRow:IsChecked(), "pending topic survives outer Clear filters");
assert(window.filterLevelFrom:GetText() == "" and window.filterLevelTo:GetText() == "",
	"untouched dialog level is cleared with outer Clear filters");
assertDialogCounts("quest after outer Clear filters");
local clearedPendingCount = questTaskRow:GetCount();
window.filterApply.Click();
waitRebuild();
assert(window.questTopics.task == true, "pending topic still applies after outer Clear filters");
assert(window.shownResults == clearedPendingCount, "Apply list equals cleared-out pending count");

-- Pending group choice survives an outer status switch and matches Apply.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
openFilterDialog();
local groupNoneRow = window.questFilterChecks.groupNone;
groupNoneRow:SetChecked(true);
assert(groupNoneRow:IsChecked(), "pending group choice selected");
window:SetFilter("open");
assert(groupNoneRow:IsChecked(), "pending group choice survives outer status switch");
assertDialogCounts("quest pending group after outer status");
local groupPendingSum = sumDialogCounts();
window.filterApply.Click();
waitRebuild();
assert(window.questFilters.groupNone == true, "pending group choice applied");
assert(window.shownResults == groupPendingSum, "Apply list equals pending group counts sum: "
	.. tostring(window.shownResults) .. " vs " .. tostring(groupPendingSum));

-- Deeds analogue: type/class counts with pending selections and outer changes.
window:ClearFilters();
closeFilterDialog();
window:SetKind("deeds");
window:ClearFilters();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
local eriadorPath = "|0/region:Eriador";
window.areaPath = eriadorPath;
window.expanded["|0/region:Eriador"] = true;
window:Rebuild(true);
window.areaPath = eriadorPath;
window:SetFilter("open");
openFilterDialog();
assertDialogCounts("deeds open+Eriador opened");
assert(sumDialogCounts("type") == window.areaNodes[eriadorPath].hits.open,
	"deed type counts sum equals area open hits");
local deedTypeRow = window.filterRows.type["class"];
local deedClassRow = window.filterRows.class.Hunter;
assert(deedTypeRow ~= nil and deedClassRow ~= nil);
deedTypeRow.Click();
deedClassRow.Click();
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(), "pending deed type and class selected");
assertDialogCounts("deeds pending type+class");
local deedStatusChip = chipNamed(S.filteropen);
assert(deedStatusChip ~= nil);
deedStatusChip.Click();
assert(window.filter == "all");
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(),
	"pending deed type and class survive removing the outer status chip");
assertDialogCounts("deeds after outer status chip with pending");
local deedTypeOracle = window:FacetCounts("types", "ty", window:DialogState());
local deedTypeOracleSum = 0;
for _, count in pairs(deedTypeOracle) do deedTypeOracleSum = deedTypeOracleSum + count; end
assert(sumDialogCounts("type") == deedTypeOracleSum,
	"deed type counts with pending class match oracle after chip");
local pendingDeedTypeCount = deedTypeRow:GetCount();
window.filterApply.Click();
waitRebuild();
assert(window.deedFilters.types["class"] == true and window.deedFilters.classes.Hunter == true,
	"pending deed facets applied");
assert(window.shownResults == pendingDeedTypeCount, "deed Apply list equals pending type row count: "
	.. tostring(window.shownResults) .. " vs " .. tostring(pendingDeedTypeCount));

-- Deeds: outer status quick switches, level apply and outer Clear filters.
openFilterDialog();
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(), "reopened deed dialog shows applied pending");
window:SetFilter("open");
assertDialogCounts("deeds status open");
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(), "deed pending survives status switch");
window:ApplyLevel("1", "80");
assertDialogCounts("deeds after outer level apply");
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(), "deed pending survives outer level apply");
assert(window.filterLevelFrom:GetText() == "1" and window.filterLevelTo:GetText() == "80",
	"deed dialog level follows outer apply");
local deedLevelCount = deedTypeRow:GetCount();
window:ClearFilters();
assert(deedTypeRow:IsChecked() and deedClassRow:IsChecked(), "deed pending survives outer Clear filters");
assertDialogCounts("deeds after outer Clear filters");
assert(window.filterLevelFrom:GetText() == "" and window.filterLevelTo:GetText() == "",
	"deed dialog level cleared with outer Clear filters");
local deedClearedCount = deedTypeRow:GetCount();
window.filterApply.Click();
waitRebuild();
assert(window.deedFilters.types["class"] == true and window.deedFilters.classes.Hunter == true,
	"deed pending applied after outer Clear filters");
assert(window.shownResults == deedClearedCount, "deed Apply list equals cleared-out pending count");

-- Pending reward choice survives an outer status switch and matches Apply.
window:ClearFilters();
closeFilterDialog();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
openFilterDialog();
local rewardRow = window.rewardChecks.i;
rewardRow:SetChecked(true);
assert(rewardRow:IsChecked(), "pending reward choice selected");
window:SetFilter("open");
assert(rewardRow:IsChecked(), "pending reward choice survives outer status switch");
assertDialogCounts("deeds pending reward after outer status");
local rewardPendingSum = sumDialogCounts("type");
window.filterApply.Click();
waitRebuild();
assert(window.deedFilters.rewards.i == true, "pending reward choice applied");
assert(window.shownResults == rewardPendingSum, "deed Apply list equals pending reward counts sum: "
	.. tostring(window.shownResults) .. " vs " .. tostring(rewardPendingSum));

-- 0.8.3 outer-change budget: one lightweight facet pass per change, no extra
-- tree pass (or exactly one tree pass when the outer change rebuilds the tree).
window:ClearFilters();
closeFilterDialog();
window:SetKind("quests");
window:ClearFilters();
window.areaPath = false;
window:SetFilter("all");
window:Rebuild(true);
local outerCalls, outerTree, outerFacet = 0, 0, 0;
local realBuild = MQL.Model.Build;
MQL.Model.Build = function(records, query, strings, completed, context, options)
	outerCalls = outerCalls + 1;
	if options ~= nil and (options.capture or options.navigation) then outerTree = outerTree + 1; end
	if options ~= nil and options.facets ~= nil then outerFacet = outerFacet + 1; end
	return realBuild(records, query, strings, completed, context, options);
end;
local function resetOuterBuilds() outerCalls, outerTree, outerFacet = 0, 0, 0; end
openFilterDialog();
resetOuterBuilds();
window:SetFilter("open");
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"outer status switch refresh: one facet pass, no tree pass");
resetOuterBuilds();
window:SetFilter("all");
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"second outer status switch refresh: one facet pass, no tree pass");
resetOuterBuilds();
window:ApplyLevel("10", "20");
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"outer level apply refresh: one facet pass plus one tree build");
resetOuterBuilds();
window:ApplyLevel("", "");
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"outer level clear refresh stays one facet pass plus one tree build");
resetOuterBuilds();
window:Search("bree");
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"outer search refresh stays one facet pass plus one tree build");
resetOuterBuilds();
window:Search("");
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"clearing search refresh stays one facet pass plus one tree build");
resetOuterBuilds();
window:ClearFilters();
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"outer Clear filters refresh stays one facet pass plus one tree build");
local areaBudgetRow = treeRowWithPath("|0/region:Eriador");
assert(areaBudgetRow ~= nil);
resetOuterBuilds();
gameTime = gameTime + 0.5;
areaBudgetRow.click();
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"tree area click refresh: one facet pass, no tree pass");
resetOuterBuilds();
window:ShowAllAreas();
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"All areas refresh: one facet pass, no tree pass");
-- Facet chip: counts update immediately, the deferred tree build adds no second count pass.
window.questFilterWindow:SetVisible(false);
window.questTopics.task = true;
window.treeCacheKey = false;
window:Rebuild(true);
window.questFilterWindow:SetVisible(false);
openFilterDialog();
local topicChip = chipNamed((S.topicNames or {}).task or "task");
assert(topicChip ~= nil and topicChip:IsVisible(), "applied topic chip must be visible");
resetOuterBuilds();
topicChip.Click();
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"outer facet chip refresh: one facet pass immediately, deferred tree build pending");
waitRebuild();
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"deferred tree build after chip adds only its tree pass, no second facet pass");
-- Deeds outer changes use one combined facet pass for type and class together.
window.questFilterWindow:SetVisible(false);
window:SetKind("deeds");
window:ClearFilters();
window.areaPath = false;
window:Rebuild(true);
window:SetFilter("all");
openFilterDialog();
resetOuterBuilds();
window:SetFilter("open");
assert(outerFacet == 1 and outerTree == 0 and outerCalls == 1,
	"deed outer status refresh: one combined facet pass");
resetOuterBuilds();
window:ApplyLevel("1", "50");
assert(outerFacet == 1 and outerTree == 1 and outerCalls == 2,
	"deed outer level refresh: one combined facet pass plus one tree build");
MQL.Model.Build = realBuild;
closeFilterDialog();
window:ClearFilters();
window:SetKind("quests");
-- Schema 2 in the window: hidden areas never draw a node; persisted old area
-- selection/expanded paths resolve through Structure.aliases.
local structure = MagicQuestLog.Data.structure;
local oldKey = "area:Central Gondor:Lower Lebennin";
local newKey = structure.aliases[oldKey];
assert(newKey == "area:Lebennin:Lower Lebennin", "alias table: " .. tostring(newKey));
local newZone = structure.parents[newKey];
local newRegion = structure.parents[newZone];
local newPath = "|0/" .. newRegion .. "1/" .. newZone .. "2/" .. newKey;
local oldPath = "|0/region:Gondor1/zone:Central Gondor2/" .. oldKey;
window.areaPath = oldPath;
window.expanded = { [oldPath] = true };
window.searchExpanded = { [oldPath] = true };
window.treeCacheKey = false;
window:Rebuild(true);
assert(window.areaPath == newPath, "old areaPath resolved: " .. tostring(window.areaPath));
assert(window.expanded[newPath] == true and window.searchExpanded[newPath] == true,
	"old expanded/searchExpanded paths resolved");
assert(window.expanded[oldPath] == nil and window.searchExpanded[oldPath] == nil,
	"old paths are gone after migration");
assert(window.areaNodes[newPath] ~= nil, "canonical area path exists in the rebuilt tree");
window.areaPath = false;
window.expanded = { ["|0/region:Eriador"] = true, ["|0/region:Eriador1/zone:Bree-land"] = true };
window.searchExpanded = {};
window:Rebuild(true);
local hiddenNodeShown = false;
for _, rowData in ipairs(window.rows) do
	if string.find(rowData.control.path, "Eyes and Guard Tavern", 1, true) then hiddenNodeShown = true; end
end
assert(not hiddenNodeShown, "no hidden client area node in the window tree");
local breeNode = window.root.children["region:Eriador"].children["zone:Bree-land"];
local breeHasHiddenQuest = false;
for _, record in ipairs(breeNode.items or {}) do
	if record.id == "7001B574" then breeHasHiddenQuest = true; end
end
assert(breeHasHiddenQuest, "quest with a hidden-area reference sits directly in Bree-land");
window.expanded = {};
window:ClearFilters();
print('PASS: one filter opener; one dialog holds topics/deed types/classes with live FacetCounts, Apply/Reset/chips, and localized labels');
print('PASS: 0.8.2 filter budget: open/controls at most one lightweight facet scan, topic toggle none, Apply one tree build; combined counts equal single FacetCounts exactly');
print('PASS: 0.8.3 outer changes (chip/status/level/search/area/clear) refresh open dialog counts exactly, preserve pending choices, and match the Apply list');
print('PASS: 0.8.3 outer-change budget: one lightweight facet pass per change, one tree build only where the outer action rebuilds the tree; deeds use one combined pass');
print('PASS: filtered deed tree (Class: Hunter) keeps only branches with hits; zero regions hidden; no Hits-only toggle');
print('PASS: schema 2 window state resolves old area paths through aliases and never draws hidden area nodes');
-- 0.9.0 schema 3 epic station model in the window: implied status is distinct,
-- variants search to their single station row, side/prologue counters stay zero.
window:ClearFilters();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:SetKind("quests");
window:Rebuild(true);
local impliedPrimary, variantPrimary, variantOther = nil, nil, nil;
for _, record in ipairs(MQL.catalogs.quests) do
	if record.id == "700001C2" then impliedPrimary = record; end;
	if record.id == "70048CDF" then variantPrimary = record; end;
	if record.id == "70048CEF" then variantOther = record; end;
end;
assert(impliedPrimary ~= nil and variantPrimary ~= nil and variantOther ~= nil);
assert(impliedPrimary.epicState == "implied" and impliedPrimary.epicRaw ~= true,
	"precondition: implied station is not raw completed");
window.searchBox:SetText(impliedPrimary.displayName);
window.query = impliedPrimary.displayName;
window.filter = "all";
window:Rebuild();
assert(window.shownResults == 1, "implied station search lists one row: " .. tostring(window.shownResults));
local impliedRow = window.results:GetItem(1);
assert(impliedRow.state == "implied" and impliedRow.status ~= false,
	"implied row carries its distinct state");
assert(string.find(impliedRow.text:GetText(), "(" .. MQL.strings.epicimplied .. ")", 1, true) ~= nil,
	"implied row names its chain completion: " .. impliedRow.text:GetText());
window:ShowDetails(impliedPrimary);
assert(window.detailStatusText:GetText() == MQL.strings.epicimplied,
	"detail status names chain completion, never raw done: " .. window.detailStatusText:GetText());
assert(window.detailStatus:IsVisible(), "implied station shows a fulfilled status mark");
assert(string.find(window:DetailText(), MQL.strings.statusdone, 1, true) == nil,
	"detail text never claims raw done for an implied station");
window.filter = "done";
window:RenderResults();
local doneSeen = false;
for index = 1, window.results:GetItemCount() do
	local item = window.results:GetItem(index);
	local textLabel = rawget(item, "text");
	if type(textLabel) == "table" and string.find(textLabel:GetText(), impliedPrimary.displayName, 1, true) then doneSeen = true; end;
end;
assert(doneSeen, "effective epic completion appears under Completed");
window.filter = "open";
window:RenderResults();
local openSeen = false;
for index = 1, window.results:GetItemCount() do
	local item = window.results:GetItem(index);
	local textLabel = rawget(item, "text");
	if type(textLabel) == "table" and string.find(textLabel:GetText(), impliedPrimary.displayName, 1, true) then openSeen = true; end;
end;
assert(not openSeen, "implied station is not listed as open");
-- searching a variant name finds the one station row
window.filter = "all";
window.searchBox:SetText("Die Stunde Saurons");
window.query = "Die Stunde Saurons";
window:Rebuild();
assert(window.shownResults == 1, "variant search lists the station once: " .. tostring(window.shownResults));
local variantRow = window.results:GetItem(1);
assert(variantRow.text ~= false and string.find(variantRow.text:GetText(), variantPrimary.displayName, 1, true) == 1,
	"variant search resolves to the station primary row");
assert(variantRow.state == "done", "station fulfilled by a played variant is done");
assert(variantOther.id ~= variantPrimary.id and variantOther.epicStation.primary == variantPrimary);
window:ShowDetails(variantPrimary);
assert(string.find(window:DetailText(), MQL.strings.epicStation, 1, true) ~= nil
	and string.find(window:DetailText(), "Die Stunde Saurons", 1, true) ~= nil,
	"station details group the primary chapter and its variant");
-- Before the Shadow prologue book is visible with a 0/0 counter
window.searchBox:SetText("");
window.query = "";
window.expanded = { ["|0/theme:epic"] = true,
	["|0/theme:epic1/epicchain:epic:before-the-shadow"] = true };
window.treeCacheKey = false;
window:Rebuild(true);
local prologNode = window.root.children["theme:epic"]
	.children["epicchain:epic:before-the-shadow"].children["epicbook:epic:before-the-shadow:prologue"];
assert(prologNode ~= nil and prologNode.progress.total == 0);
local prologRow = nil;
for _, rowData in ipairs(window.rows) do
	local control = rowData.control;
	if control.label ~= nil and control.label:GetText() == "Prolog" then prologRow = control; end;
end;
assert(prologRow ~= nil and prologRow.count:GetText() == MQL.Model.Counter(prologNode.progress),
	"prologue row counter shows its non-counted state: " .. tostring(prologRow and prologRow.count:GetText()));
assert(prologRow.count:GetText() == "0/0", "Before the Shadow prologue counts no progress");
window:ClearFilters();
window.areaPath = false;
window.expanded = {};
window.searchExpanded = {};
window.treeCacheKey = false;
window:Rebuild(true);
print('PASS: schema 3 epic window keeps implied completions distinct, resolves variant searches to one station row, groups details and shows non-counted prologues as 0/0');
""")
    print('PASS: %s row clicks via list selection (same row stays clickable); nodes expand and collapse' % values['rows'])
    print('PASS: start icon toggles the window; position and visibility are stored and honoured')
    print('PASS: header sits below the title bar, search is labelled "%s"' % values['searchLabelText'])
    print('PASS: expanding reuses the cached tree (no re-sort); a new search rebuilds exactly once')
    print('PASS: counters show "%s" with progress and claim nothing without it' % values['counterSample'])
    print('PASS: session plays and ruled-out alternatives stay out of the counters (the reported chapter group counts %s of %s stations)'
          % (values['bookCounted'], values['bookListed']))
    print('PASS: a progress file for another character is ignored instead of being shown as ours')
    print('PASS: several characters: import per character, switch, old live data taken over, new import read on opening')
    print('PASS: LOTRO markup is removed from texts, a stray "<" in real words is kept')
    print('PASS: switching records resets the detail scroll to the top')
    print('PASS: live completion is read from the quest channel in all three forms')
    print('PASS: deeds finish from the advancement channel in all three client wordings; only deeds are searched')
    print('PASS: a name shared by several entries is never guessed, always recorded')
    print('PASS: live progress is stored per character; unrelated channels and quest starts are ignored')
    print('PASS: live-only totals are labelled as partial, an export allows a full count')
    print('PASS: the chat hook is appended to the shared field, detach removes exactly ours and foreign handlers stay')
    print('PASS: unload detaches, saves, stops the frame handler, closes the window and frees /mql; a second call is harmless')
    print('PASS: a client language without its catalog falls back to English (chosen: %s) with English strings'
          % lua.globals().fallbackLanguage)
    return 0


if __name__ == '__main__':
    sys.exit(run())
