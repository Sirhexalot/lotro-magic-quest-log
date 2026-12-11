"""Headless map window test: Lua 5.1, generated map index, stubbed Turbine UI.

Covers what the map module promises without a game client: the projection against
the frame line on three maps, the completeness of the generated index, opening and
closing, the giver marker, the one objectives switch, numbered rings, stacks, the
250-marker cap, native pixels in a crop (no fit factor, no clamp at the edge) and
the empty cases. It says nothing about how the texture looks in the client.
"""
from pathlib import Path
import sys

from lupa.lua51 import LuaRuntime
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'plugin/MagicQuestLog'
sys.path.insert(0, str(ROOT / 'tools'))

import build_map_index  # noqa: E402

STUBS = r'''
-- Modules are executed explicitly by the test; import() only has to exist.
imports = {};
function import(name) imports[#imports + 1] = name; return name end

local function controlFactory()
	local object = { width = 100, height = 20, text = "", visible = true };
	return setmetatable(object, { __index = function(self, key)
		if key == "GetWidth" then return function(s) return s.width end end
		if key == "GetHeight" then return function(s) return s.height end end
		if key == "SetSize" then return function(s, w, h) s.width = w; s.height = h end end
		if key == "SetWidth" then return function(s, w) s.width = w end end
		if key == "SetHeight" then return function(s, h) s.height = h end end
		if key == "GetText" then return function(s) return s.text end end
		if key == "SetText" then return function(s, v) s.text = v end end
		if key == "SetParent" then return function(s, p) s.parent = p end end
		if key == "GetParent" then return function(s) return s.parent end end
		if key == "SetPosition" then return function(s, l, t) s.left = tonumber(l) or 0; s.top = tonumber(t) or 0 end end
		if key == "GetLeft" then return function(s) return s.left or 0 end end
		if key == "GetTop" then return function(s) return s.top or 0 end end
		if key == "SetBackground" then return function(s, v)
			-- missingTexture simulates a texture the client could not load. The stub
			-- stores 0 (not nil), because an absent field would answer with the
			-- generic fallback function instead of an empty texture.
			if missingTexture then s.background = 0 else s.background = v end
		end end
		if key == "GetBackground" then return function(s) return s.background end end
		if key == "SetBackColor" then return function(s, v) s.backColor = v end end
		if key == "SetBlendMode" then return function(s, v) s.blendMode = v end end
		if key == "SetBackColorBlendMode" then return function(s, v) s.backColorBlendMode = v end end
		if key == "SetForeColor" then return function(s, v) s.foreColor = v end end
		if key == "SetFont" then return function(s, v) s.font = v end end
		if key == "SetMouseVisible" then return function(s, v) s.mouseVisible = v end end
		if key == "SetVisible" then return function(s, v) s.visible = v ~= false end end
		if key == "IsVisible" then return function(s) return s.visible ~= false end end
		if key == "SetTextAlignment" then return function(s, v) s.alignment = v end end
		if key == "SetZOrder" then return function(s, v) s.zOrder = v end end
		if key == "SetOpacity" then return function(s, v) s.opacity = v end end
		if key == "SetStretchMode" then return function(s, v) s.stretchMode = v end end
		return function() end
	end });
end

Turbine = {};
Turbine.Engine = { GetGameTime = function() return 0 end };
Turbine.UI = { Orientation = { Vertical = 1 }, ContentAlignment = { MiddleCenter = 2 } };
Turbine.UI.BlendMode = { AlphaBlend = 2, None = 5 };
Turbine.UI.Color = function(...) return { ... } end;
Turbine.UI.MouseButton = { Left = 1 };
Turbine.UI.Lotro = {};
Turbine.UI.Lotro.Font = { Verdana12 = 1, Verdana14 = 2, Verdana16 = 3, TrajanPro16 = 4 };
Turbine.UI.Control = controlFactory;
Turbine.UI.Label = controlFactory;
local windowPrototype = controlFactory();
windowPrototype.Constructor = function(self)
	self.width = self.width or 100;
	self.height = self.height or 20;
end;
Turbine.UI.Window = windowPrototype;
Turbine.UI.Lotro.Window = windowPrototype;
Turbine.UI.Display = { GetWidth = function() return 1920 end, GetHeight = function() return 1080 end };
Turbine.Shell = { IsCommand = function() return false end, WriteLine = function() end };
'''

LUA = r'''
local M = MagicQuestLog.Map;
local index = MagicQuestLog.Data.mapIndex;
MagicQuestLog.language = "de";
assert(M ~= nil and index ~= nil, "map module and index loaded");

-- ---- Index completeness -------------------------------------------------
local count, usable = 0, 0;
for key, entry in pairs(index) do
	count = count + 1;
	assert(entry.im == entry.imd, "image resource id in both forms: " .. tostring(key));
	assert(type(entry.n) == "table" and #entry.n == 3, "three names: " .. tostring(key));
	local named = 0;
	for slot = 1, 3 do if entry.n[slot] ~= "" then named = named + 1; end end
	assert(named == 0 or named == 3, "all names filled or none, never half: " .. tostring(key));
	assert(entry.w > 0 and entry.h > 0, "image size: " .. tostring(key));
	assert(entry.p == 0 or index[entry.p] ~= nil, "parent in the table: " .. tostring(key));
	if entry.f == 1 then
		usable = usable + 1;
		assert(type(entry.hf) == "number" and type(entry.ho) == "number"
			and type(entry.vf) == "number" and type(entry.vo) == "number",
			"frame numbers: " .. tostring(key));
	end
end
assert(count == 232, "all 232 maps in the index: " .. count);
assert(usable == 226, "226 maps place points: " .. usable);
-- The rooms, caves and dungeons sit in the same generated file, name and frame.
local rooms = MagicQuestLog.Data.mapInteriors;
local roomCount = 0;
for id, room in pairs(rooms) do
	roomCount = roomCount + 1;
	assert(type(room.nm) == "table" and #room.nm == 3, "three room names: " .. tostring(id));
	assert(room.e > room.w and room.n > room.s, "a room frame has a positive size: " .. tostring(id));
	assert(room.e - room.w <= 25 and room.n - room.s <= 25, "a room stays room-sized: " .. tostring(id));
end
assert(roomCount == 1324, "all 1324 rooms in the index: " .. tostring(roomCount));
assert(M.InteriorAt(0, 0) == nil, "open sea is no room");
assert(index[268437557].f == 1, "Eriador gets its fitted overview frame");
assert(index[268437554].f == 0, "Middle-earth has no frame that places points");
assert(M.Entry(268437554) == nil, "Middle-earth must not place a marker");
assert(M.Entry(nil) == nil and M.Entry("x") == nil, "malformed map id is no map");
assert(index[268451286].n[1] == "", "the game data leaves some maps unnamed");

-- ---- Projection, against MoorMap's known Bree row ------------------------
-- MoorMap 9 (Bree): HFactor 150, HOffset 8194, VFactor -150, VOffset -4210.
-- /moormap ping 9:-28.5:-50.2 lands near (664, 65). Our own frame differs by
-- a couple of pixels because it comes from the current game data, not MoorMap.
local bree = index[268437716];
local x, y = M.Project(bree, -28.5, -50.2);
assert(math.abs(x - 664) <= 3, "Bree X matches MoorMap: " .. tostring(x));
assert(math.abs(y - 65) <= 3, "Bree Y matches MoorMap: " .. tostring(y));
local west = -bree.ho / bree.hf;
local north = -bree.vo / bree.vf;
local east = (bree.w - bree.ho) / bree.hf;
local south = (bree.h - bree.vo) / bree.vf;
local x0, y0 = M.Project(bree, north, west);
local x1, y1 = M.Project(bree, south, east);
assert(math.abs(x0) < 0.01 and math.abs(y0) < 0.01, "west/north corner is pixel 0,0");
assert(math.abs(x1 - bree.w) < 0.01 and math.abs(y1 - bree.h) < 0.01, "east/south corner is the image corner");
assert(M.Project(bree, nil, 0) == nil, "a missing coordinate projects to nothing");

-- ---- Records used below --------------------------------------------------
local BREE, SHIRE = 268437716, 268437678;
local record = { id = "q1", name = "Test", gt = { gm = BREE, map = 9, lat = -28.5, lon = -50.2 },
	t = { { gm = BREE, map = 9, lat = -28.6, lon = -50.1, step = "1" },
	      { gm = BREE, map = 9, lat = -28.5, lon = -50.2, step = "2" },
	      { gm = BREE, map = 9, lat = -28.7, lon = -50.3, step = "3" } } };
assert(M.Available(record), "a giver with a frame makes the map available");

-- ---- Open, title, texture, giver marker ---------------------------------
local steps, toggles = {}, {};
assert(M.Show(record, nil, nil, { showObjectives = false,
	onStep = function(n) steps[#steps + 1] = n end,
	onToggleObjectives = function(v) toggles[#toggles + 1] = v end }), "map opens");
assert(M.IsOpen(), "window is open");
local window = MagicQuestLog.MapWindow;
assert(window.titleLabel:GetText() == "Bree", "the title is the map name: " .. tostring(window.titleLabel:GetText()));
assert(window.canvas.background == bree.im, "the client map texture is loaded by resource id");
local stats = M.Stats();
assert(stats.markers == 1 and stats.giver, "only the quest giver is drawn by default: " .. tostring(stats.markers));
assert(#window.markerList == 1 and window.markerList[1].kind == "giver", "the giver is the one marker");
-- The marker is the 24 px giver texture, drawn with a real alpha blend and
-- without a back colour: a colour behind the texture, or the client's default
-- blend mode (which ignores alpha), paints the dark square the game showed.
local giver = window.markerList[1];
local control = giver.control;
assert(control:GetWidth() == 24 and control:GetHeight() == 24, "the giver is drawn at 24 px");
assert(control.background == "MagicQuestLog/Resources/giver_open.tga",
	"the open giver texture, not a ring plus a control dot: " .. tostring(control.background));
assert(control.blendMode == Turbine.UI.BlendMode.AlphaBlend,
	"the marker blends with the texture's alpha: " .. tostring(control.blendMode));
assert(control.backColorBlendMode == Turbine.UI.BlendMode.None,
	"the back colour stays out of the blend: " .. tostring(control.backColorBlendMode));
assert(rawget(control, "backColor") == nil, "no back colour can paint a box behind the marker");
assert(math.abs(control:GetLeft() + 12 - giver.x) <= 1
	and math.abs(control:GetTop() + 12 - giver.y) <= 1, "the marker sits centred on its point");
assert(giver.state == "open" and giver.dot == nil and giver.texture == control.background,
	"the open giver carries its state in the texture");
assert(window.giverLegend:GetText() == "1 Questgeber", "the legend names the giver in words: "
	.. tostring(window.giverLegend:GetText()));
assert(not window.ringLegend:IsVisible(), "no target entry while no ring is on the map: "
	.. tostring(window.ringLegend:GetText()));

-- ---- The one switch shows objectives and rings ---------------------------
window.toggle.Click(window.toggle, nil);
assert(toggles[1] == true, "switch reports its new state");
assert(window.giverLegend:GetText() == "1 Questgeber ·", "the legend stays a sentence: "
	.. tostring(window.giverLegend:GetText()));
assert(window.ringLegend:GetText() == "3 Ziele", "the legend follows the switch: "
	.. tostring(window.ringLegend:GetText()));
stats = M.Stats();
assert(stats.markers == 3, "three marker groups: " .. tostring(stats.markers));
assert(stats.stacks == 1 and stats.objectives == 3, "giver and step 2 share one stack");
local stack, ring;
for _, marker in ipairs(window.markerList) do
	if marker.kind == "stack" then stack = marker; end
	if marker.kind == "objective" and marker.step == 1 then ring = marker; end
end
assert(stack ~= nil and stack.count == 2, "one stack of two points");
assert(stack.control.background == "MagicQuestLog/Resources/stack_open.tga",
	"a stack has its own doubled ring: " .. tostring(stack.control.background));
assert(ring ~= nil and ring.control.background == "MagicQuestLog/Resources/marker_open.tga",
	"a target has the ring with the step number: " .. tostring(ring and ring.control.background));
assert(stack.control.background ~= ring.control.background, "a stack never reads as a single step");
assert(stack.control:GetWidth() == 26 and ring.control:GetWidth() == 26,
	"rings are drawn at 26 px in a 26 px hit area");
assert(stack.label:GetText() == "2", "the stack marker shows its count");
stack.control.MouseClick(stack.control, nil);
assert(window.stack ~= nil and window.stack:IsVisible(), "clicking a stack unfolds it");
assert(#window.stack.rows == 2, "the stack lists both points");
assert(window.stack.rows[1].text ~= window.stack.rows[2].text, "giver and step are named apart");
window.stack.rows[2].MouseClick(window.stack.rows[2], nil);
assert(steps[1] == 2, "clicking a target jumps to its step: " .. tostring(steps[1]));
assert(not M.IsOpen(), "the map closes before the step is shown");

-- A single ring carries its step number and jumps there.
assert(M.Show(record, nil, nil, { showObjectives = true,
	onStep = function(n) steps[#steps + 1] = n end,
	onToggleObjectives = function(v) toggles[#toggles + 1] = v end }), "map reopens with objectives");
local single;
for _, marker in ipairs(MagicQuestLog.MapWindow.markerList) do
	if marker.kind == "objective" and marker.step == 1 then single = marker; end
end
assert(single ~= nil, "the step 1 ring exists");
assert(single.label:GetText() == "1", "the ring shows its step number as text");
assert(single.label.alignment == Turbine.UI.ContentAlignment.MiddleCenter, "the number sits inside the ring");
assert(single.label.foreColor == MagicQuestLog.Theme.EntranceFace,
	"the number is light, so it reads in the ring's dark core");
assert(rawget(single.control, "backColor") == nil, "objective rings carry no back colour either");
assert(single.control.blendMode == Turbine.UI.BlendMode.AlphaBlend, "objective rings blend by alpha");
assert(single.control.backColorBlendMode == Turbine.UI.BlendMode.None, "and keep the colour out of it");
single.control.MouseClick(single.control, nil);
assert(steps[#steps] == 1, "the ring jumps to its own step");
assert(not M.IsOpen(), "a target click closes the map");
M.Close();
assert(not M.IsOpen(), "Close is idempotent");

-- ---- The switch hides objectives again -----------------------------------
assert(M.Show(record, nil, nil, { showObjectives = true,
	onToggleObjectives = function(v) toggles[#toggles + 1] = v end }), "map opens with rings");
MagicQuestLog.MapWindow.toggle.Click(MagicQuestLog.MapWindow.toggle, nil);
assert(toggles[#toggles] == false, "switch turns objectives off");
assert(M.Stats().markers == 1, "rings disappear with the switch: " .. tostring(M.Stats().markers));
M.Close();

-- ---- A deed has no giver; objectives alone carry the map -----------------
local deed = { id = "d1", name = "Deed", t = {
	{ gm = SHIRE, map = 26, lat = -34.2, lon = -75.1, step = "1" },
	{ gm = SHIRE, map = 26, lat = -34.3, lon = -75.2, step = "2" } } };
assert(M.Available(deed), "objectives alone make the map available");
-- Nothing to draw without the objectives: no window rather than an empty map.
assert(not M.Show(deed, nil, nil, { showObjectives = false }), "no giver and hidden objectives open nothing");
assert(not M.IsOpen() and M.Reason() == "nomarker", "the reason is that nothing could be shown");
assert(M.Show(deed, nil, nil, { showObjectives = true }), "the shown objectives open the map");
assert(MagicQuestLog.MapWindow.titleLabel:GetText() == "Das Auenland", "the objective map becomes the background");
assert(M.Stats().markers == 2, "both objective rings appear");
-- Hiding them leaves nothing: the window closes instead of showing an empty map.
MagicQuestLog.MapWindow.toggle.Click(MagicQuestLog.MapWindow.toggle, nil);
assert(not M.IsOpen(), "a map with no giver closes when the objectives hide");
assert(M.Reason() == "nomarker", "the closed map says why");
M.Close();

-- ---- Objectives on another map are named, never drawn on this one --------
local mixed = { gt = { gm = BREE, lat = -28.5, lon = -50.2 },
	t = { { gm = SHIRE, lat = -34.2, lon = -75.1, step = "1" } } };
assert(M.Available(mixed));
assert(M.Show(mixed, nil, nil, { showObjectives = true }));
assert(M.Stats().markers == 1 and M.Stats().other == 1, "the other-map objective is not drawn here");
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "1 Ziele auf anderen Karten", 1, true) ~= nil,
	"the footer names the other map");
M.Close();

-- ---- A room's door: landscape map, entrance marker, honest note ---------
local inn = nil;
for id, room in pairs(rooms) do
	if room.nm[2] == "The Bird and Baby Inn" then inn = room; end
end
assert(inn ~= nil, "the inn is part of the generated rooms");
local inside = { lat = (inn.s + inn.n) / 2, lon = (inn.w + inn.e) / 2 };
assert(M.InteriorAt(inside.lat, inside.lon) ~= nil, "a point inside the inn box resolves to its room");
-- The box is wider than the room: a landscape point at its edge is no entrance.
local edge = { lat = inside.lat, lon = inn.w + 0.08 * (inn.e - inn.w) };
assert(M.InteriorAt(edge.lat, edge.lon) ~= nil, "the edge point is still in the box");
assert(M.RoomAt(edge.lat, edge.lon, M.Entry(SHIRE)) == nil,
	"but a point beside the room is no entrance");
assert(M.RoomAt(inside.lat, inside.lon, M.Entry(SHIRE)) ~= nil, "the room's centre is the entrance");
-- Without a landscape frame there is nothing to show: no map, no button.
local frameless = { t = { { gm = 268437554, lat = inside.lat, lon = inside.lon, step = "1" } } };
assert(not M.Available(frameless), "a room on a frame-less map is no position");
assert(not M.Show(frameless, nil, nil, { showObjectives = true }), "and opens no window");
local innRecord = { id = "q-room", name = "Im Gasthaus", t = {
	{ gm = SHIRE, lat = inside.lat, lon = inside.lon, step = "1" } } };
assert(M.Available(innRecord), "an interior objective is still a placeable point");
assert(M.IsEntrance(innRecord.t[1]), "the point is marked as an entrance");
assert(M.Show(innRecord, nil, nil, { showObjectives = true,
	onStep = function(n) steps[#steps + 1] = n end }), "the entrance map opens");
stats = M.Stats();
assert(stats.entrances == 1 and stats.markers == 1 and stats.objectives == 1,
	"one entrance marker, counted apart: " .. tostring(stats.entrances));
local door = MagicQuestLog.MapWindow.markerList[1];
assert(door.kind == "entrance" and door.entrance == true, "the marker is an entrance");
assert(door.label == nil, "an entrance carries no step number: " .. tostring(door.label));
-- A door is its own arch texture, drawn at 24 px in a 24 px hit area: an arch
-- with a dark outline, a light body and a gold line, so it holds on a light
-- Shire map and on a dark hall, and it never reads as a target ring.
assert(door.texture == "MagicQuestLog/Resources/entrance.tga",
	"the entrance names its own texture: " .. tostring(door.texture));
assert(rawget(door.control, "background") == door.texture,
	"the marker draws the entrance texture, not the ring");
local face = MagicQuestLog.Theme.EntranceFace;
assert(math.abs(face[1] * 255 - 246) < 0.6 and math.abs(face[2] * 255 - 240) < 0.6
	and math.abs(face[3] * 255 - 224) < 0.6,
	"Theme.EntranceFace is the tone the texture is painted in: " .. tostring(face[1]));
assert(door.control:GetWidth() == 24 and door.control:GetHeight() == 24,
	"the entrance keeps a 24 px hit area: " .. tostring(door.control:GetWidth()));
assert(door.control.blendMode == Turbine.UI.BlendMode.AlphaBlend,
	"the arch blends by alpha like every marker");
assert(door.control.backColorBlendMode == Turbine.UI.BlendMode.None
	and rawget(door.control, "backColor") == nil, "the area around the arch stays transparent");
assert(door.square == nil and door.edge == nil, "no square is drawn any more");
assert(MagicQuestLog.MapWindow.entranceLegend:GetText() == "1 Eingang",
	"the legend names the entrance: " .. tostring(MagicQuestLog.MapWindow.entranceLegend:GetText()));
assert(MagicQuestLog.MapWindow.ringLegend:GetText() == "1 Ziel ·",
	"the legend speaks of one target in the singular: "
	.. tostring(MagicQuestLog.MapWindow.ringLegend:GetText()));
assert(MagicQuestLog.MapWindow.entranceIcon:IsVisible(), "the legend shows the entrance arch");
assert(rawget(MagicQuestLog.MapWindow.entranceIcon, "background") == door.texture,
	"the legend uses the same texture as the marker");
-- The marker carries the room's own spot on the landscape, not a door in
-- another coordinate space.
local frame = M.Entry(SHIRE);
local insideX, insideY = M.Project(frame, inside.lat, inside.lon);
local drawScale = MagicQuestLog.MapWindow.canvas:GetWidth() / frame.w;
assert(door.x == math.floor(insideX * drawScale + 0.5)
	and door.y == math.floor(insideY * drawScale + 0.5),
	"the entrance marker sits on the room: " .. tostring(door.x) .. "/" .. tostring(door.y));
assert(MagicQuestLog.MapWindow.titleLabel:GetText() == "Das Auenland", "the landscape map stays the background");
door.control.MouseClick(door.control, nil);
assert(steps[#steps] == 1, "the entrance marker jumps to its step");
M.Close();

-- ---- The legend names every role in words -------------------------------
-- Giver on the landscape, a target inside the inn, and the door: all three
-- roles on one map, each with its own texture.
local outsideGiver = { lat = -33.9, lon = -75.6 };
assert(M.RoomAt(outsideGiver.lat, outsideGiver.lon, M.Entry(SHIRE)) == nil,
	"the giver stands on the landscape, not in a room");
local allRoles = { gt = { gm = SHIRE, lat = outsideGiver.lat, lon = outsideGiver.lon },
	t = { { gm = SHIRE, lat = inside.lat, lon = inside.lon, step = "1" } } };
assert(M.Show(allRoles, nil, nil, { showObjectives = true }), "the map with all three roles opens");
local legendWindow = MagicQuestLog.MapWindow;
assert(legendWindow.giverLegend:GetText() == "1 Questgeber ·",
	"the legend starts with the giver: " .. tostring(legendWindow.giverLegend:GetText()));
assert(legendWindow.ringLegend:GetText() == "1 Ziel ·",
	"then the one target in the singular: " .. tostring(legendWindow.ringLegend:GetText()));
assert(legendWindow.entranceLegend:GetText() == "1 Eingang",
	"and ends with the entrance: " .. tostring(legendWindow.entranceLegend:GetText()));
assert(legendWindow.giverIcon:IsVisible() and legendWindow.ringIcon:IsVisible()
	and legendWindow.entranceIcon:IsVisible(), "every named role shows its mark");
assert(legendWindow.giverIcon.background ~= legendWindow.ringIcon.background
	and legendWindow.ringIcon.background ~= legendWindow.entranceIcon.background
	and legendWindow.giverIcon.background ~= legendWindow.entranceIcon.background,
	"no two roles share a legend texture");
assert(legendWindow.giverIcon.blendMode == Turbine.UI.BlendMode.AlphaBlend
	and legendWindow.entranceIcon.blendMode == Turbine.UI.BlendMode.AlphaBlend,
	"the legend marks blend by alpha like the markers");
-- The icons sit left to right without overlapping, in the order of the sentence.
assert(legendWindow.giverIcon:GetLeft() < legendWindow.giverLegend:GetLeft()
	and legendWindow.giverLegend:GetLeft() < legendWindow.ringIcon:GetLeft()
	and legendWindow.ringIcon:GetLeft() < legendWindow.ringLegend:GetLeft()
	and legendWindow.ringLegend:GetLeft() < legendWindow.entranceIcon:GetLeft()
	and legendWindow.entranceIcon:GetLeft() < legendWindow.entranceLegend:GetLeft(),
	"the legend runs giver, target, entrance");
M.Close();

-- On a map too narrow for a third legend entry the note names the count instead
-- of running under the objectives switch.
local realDisplay = Turbine.UI.Display;
Turbine.UI.Display = { GetWidth = function() return 640 end, GetHeight = function() return 480 end };
assert(M.Show(innRecord, nil, nil, { showObjectives = true }), "the small map opens");
assert(not MagicQuestLog.MapWindow.entranceLegend:IsVisible(), "no legend entry without room");
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "1 Eingang", 1, true) ~= nil,
	"the note names the entrance count: " .. tostring(MagicQuestLog.MapWindow.note:GetText()));
M.Close();
Turbine.UI.Display = realDisplay;

-- ---- Marker colour follows the record state ------------------------------
M.Close();
assert(M.Show(record, nil, nil, { showObjectives = false, state = "done" }), "done map opens");
local doneGiver = MagicQuestLog.MapWindow.markerList[1];
assert(doneGiver.state == "done"
	and doneGiver.control.background == "MagicQuestLog/Resources/giver_done.tga",
	"a done marker is green: " .. tostring(doneGiver.control.background));
M.Close();
assert(M.Show(record, nil, nil, { showObjectives = false, state = "running" }));
assert(MagicQuestLog.MapWindow.markerList[1].control.background
	== "MagicQuestLog/Resources/giver_running.tga", "a running marker is blue");
M.Close();
assert(M.Show(record, nil, nil, { showObjectives = false, state = "gray" }));
assert(MagicQuestLog.MapWindow.markerList[1].control.background
	== "MagicQuestLog/Resources/giver_gray.tga", "an uncounted marker is grey");
M.Close();
-- The state reaches every role, and the entrance keeps its gold line unless the
-- record is not counted.
assert(M.Show(record, nil, nil, { showObjectives = true, state = "done" }));
local doneRoles = {};
for _, marker in ipairs(MagicQuestLog.MapWindow.markerList) do
	doneRoles[marker.kind] = marker.control.background;
end
assert(doneRoles.objective == "MagicQuestLog/Resources/marker_done.tga", "done targets are green too");
assert(doneRoles.stack == "MagicQuestLog/Resources/stack_done.tga", "a done stack is green too");
M.Close();
assert(M.Show(innRecord, nil, nil, { showObjectives = true, state = "gray" }));
assert(MagicQuestLog.MapWindow.markerList[1].control.background
	== "MagicQuestLog/Resources/entrance_gray.tga",
	"an uncounted entrance takes the grey arch: "
	.. tostring(MagicQuestLog.MapWindow.markerList[1].control.background));
M.Close();

-- ---- Empty cases: no window without a proven position --------------------
local empty = { id = "x", name = "Nothing" };
assert(not M.Available(empty), "no giver, no targets: not available");
assert(not M.Show(empty, nil, nil, {}), "no map window is opened");
assert(not M.IsOpen(), "the empty call leaves nothing open");
assert(M.Reason() == "noposition", "the reason is the missing position");
assert(not M.Available({ gt = { gm = 268437554, lat = -30, lon = -60 } }),
	"Middle-earth's frame does not place points");
assert(not M.Available({ gt = { gm = 12345, lat = -30, lon = -60 } }), "unknown map id");
assert(not M.Available({ gt = { gm = BREE, lat = nil, lon = -50 } }), "missing latitude");
assert(not M.Available({ t = { { gm = BREE, lat = 999, lon = -50, step = "1" } } }),
	"a target far outside the frame is not a position");

-- A map without a name shows an honest placeholder, not an invented name.
local unnamed = { t = { { gm = 268451286, lat = 22, lon = -18, step = "1" } } };
assert(M.Show(unnamed, nil, nil, { showObjectives = true }), "an unnamed map still opens");
assert(MagicQuestLog.MapWindow.titleLabel:GetText() == "Unbenannte Karte", "the title says the map is unnamed");
M.Close();

-- 6 % edge tolerance: a point just outside the frame is still placed, far
-- outside is rejected. A placed point beyond the picture is counted, never
-- pinned to the edge.
local near = { t = { { gm = BREE, lat = north + 0.1, lon = west - 0.05 * (east - west), step = "1" } } };
local far = { t = { { gm = BREE, lat = north + 0.1, lon = west - 0.20 * (east - west), step = "1" } } };
assert(M.Available(near), "a point 5 % outside the edge is tolerated");
assert(not M.Available(far), "a point 20 % outside is rejected");

-- ---- Projection on three maps: the frame is the straight line -------------
-- X = lon * hf + ho, Y = lat * vf + vo, within one pixel. The image corners
-- must land on the image corners, or the texture and the markers would part.
for _, gm in ipairs({ BREE, SHIRE, 268437592 }) do
	local e = index[gm];
	assert(e ~= nil and e.f == 1, "a framed map: " .. tostring(gm));
	local w3 = -e.ho / e.hf;
	local n3 = -e.vo / e.vf;
	local e3 = (e.w - e.ho) / e.hf;
	local s3 = (e.h - e.vo) / e.vf;
	local ax, ay = M.Project(e, n3, w3);
	local bx, by = M.Project(e, s3, e3);
	assert(math.abs(ax) <= 1 and math.abs(ay) <= 1,
		"north-west corner is pixel 0,0: " .. tostring(gm));
	assert(math.abs(bx - e.w) <= 1 and math.abs(by - e.h) <= 1,
		"south-east corner is the image corner: " .. tostring(gm));
	local lat3, lon3 = n3 + (s3 - n3) * 0.37, w3 + (e3 - w3) * 0.62;
	local px, py = M.Project(e, lat3, lon3);
	assert(math.abs(px - (lon3 * e.hf + e.ho)) <= 1
		and math.abs(py - (lat3 * e.vf + e.vo)) <= 1,
		"a frame point projects to its own pixel: " .. tostring(gm));
end

-- ---- A marker beyond the picture is counted, never clamped ---------------
-- The giver sits 5 px from the corner, so its 24 px ring must keep half of
-- itself outside (-7), not be pushed to 0. The objective lies 4 % past the
-- east edge: still inside the 6 % tolerance, but off the picture, so it is
-- counted and no control is drawn for it.
local cornerGiver = { gm = BREE, lat = (5 - bree.vo) / bree.vf, lon = (5 - bree.ho) / bree.hf };
local beyondX = bree.w + 0.04 * bree.w;
local beyondLon = (beyondX - bree.ho) / bree.hf;
local beyondLat = (bree.h / 2 - bree.vo) / bree.vf;
local beyondRecord = { gt = cornerGiver, t = {
	{ gm = BREE, lat = beyondLat, lon = beyondLon, step = "1" } } };
assert(M.Available(beyondRecord), "the off-image objective is inside the tolerance");
assert(M.Show(beyondRecord, nil, nil, { showObjectives = true }), "giver inside, objective outside, window opens");
local beyondStats = M.Stats();
assert(beyondStats.giver == true and beyondStats.outside == 1 and beyondStats.markers == 1,
	"only the giver is drawn, the outside objective is counted: "
	.. tostring(beyondStats.markers) .. "/" .. tostring(beyondStats.outside));
assert(#MagicQuestLog.MapWindow.markerList == 1, "no control exists for the off-image objective");
local corner = MagicQuestLog.MapWindow.markerList[1].control;
assert(corner:GetLeft() == -7 and corner:GetTop() == -7,
	"the edge ring keeps its exact pixel, no clamp: " .. tostring(corner:GetLeft()));
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "1 Ziel außerhalb", 1, true) ~= nil,
	"the footer counts the off-image objective: " .. tostring(MagicQuestLog.MapWindow.note:GetText()));
M.Close();
-- Only an off-image point: no giver, no shown objective, no window.
local onlyOutside = { t = { { gm = BREE, lat = beyondLat, lon = beyondLon, step = "1" } } };
assert(M.Available(onlyOutside), "the point is placeable");
assert(not M.Show(onlyOutside, nil, nil, { showObjectives = true }),
	"an off-image only objective opens no window");
assert(not M.IsOpen() and M.Reason() == "nomarker", "the rule stays: nothing shown, nothing opened");
M.Close();
-- The giver can be off the picture while the objective is on it: the footer
-- names the giver, and the objective count stays at zero.
local offGiver = { gt = { gm = BREE, lat = beyondLat, lon = beyondLon }, t = {
	{ gm = BREE, lat = (400 - bree.vo) / bree.vf, lon = (500 - bree.ho) / bree.hf, step = "1" } } };
assert(M.Show(offGiver, nil, nil, { showObjectives = true }), "an off-image giver opens the objective map");
assert(M.Stats().outside == 0 and M.Stats().giver == false and M.Stats().markers == 1,
	"the giver is not counted as an objective, the objective is drawn");
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "Questgeber außerhalb", 1, true) ~= nil,
	"the footer names the off-image giver: " .. tostring(MagicQuestLog.MapWindow.note:GetText()));
M.Close();
-- The giver alone is still a proven position: the window opens on its map,
-- names the off-image giver and draws no ring. The detail pane's map button
-- therefore never leads nowhere.
assert(M.Show(offGiver, nil, nil, { showObjectives = false }), "a giver off the picture still opens");
assert(M.Stats().markers == 0 and M.Stats().giver == false, "no ring is drawn off the picture");
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "Questgeber außerhalb", 1, true) ~= nil,
	"the note explains the missing giver: " .. tostring(MagicQuestLog.MapWindow.note:GetText()));
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "Kein Questgeber", 1, true) == nil,
	"it is not reported as no giver at all");
M.Close();

-- ---- Native pixels in a crop: no factor on the picture or the marker ------
-- A small screen shows a crop of the 1024 x 768 picture. The canvas keeps
-- 1024 x 768; the marker keeps the projected pixel; a marker outside the
-- visible crop is not drawn. Nothing is multiplied by the crop ratio.
local realDisplay = Turbine.UI.Display;
Turbine.UI.Display = { GetWidth = function() return 640 end, GetHeight = function() return 480 end };
local cropLon = (950 - bree.ho) / bree.hf;
local cropLat = (400 - bree.vo) / bree.vf;
local cropRecord = { gt = { gm = BREE, lat = -28.5, lon = -50.2 }, t = {
	{ gm = BREE, lat = cropLat, lon = cropLon, step = "1" } } };
assert(M.Show(cropRecord, nil, nil, { showObjectives = true }), "the cropped map opens");
local cropWindow = MagicQuestLog.MapWindow;
local cropW = math.min(bree.w, 640 - 80);
local cropH = math.min(bree.h, 480 - 140);
assert(cropWindow:GetWidth() == cropW + 2
	and cropWindow:GetHeight() == MagicQuestLog.Theme.TitleBar + cropH + 46,
	"the window is the crop, not the picture: "
	.. tostring(cropWindow:GetWidth()) .. "x" .. tostring(cropWindow:GetHeight()));
assert(cropWindow.viewport:GetWidth() == cropW and cropWindow.viewport:GetHeight() == cropH,
	"the viewport is the crop size");
assert(cropWindow.canvas:GetWidth() == bree.w and cropWindow.canvas:GetHeight() == bree.h,
	"the picture keeps its own pixels, no fit factor: " .. tostring(cropWindow.canvas:GetWidth()));
local giverX, giverY = M.Project(bree, -28.5, -50.2);
local cropGiver = cropWindow.markerList[1];
assert(cropGiver.x == math.floor(giverX + 0.5) and cropGiver.y == math.floor(giverY + 0.5),
	"the marker keeps the projected pixel: " .. tostring(cropGiver.x) .. "/" .. tostring(cropGiver.y));
assert(cropGiver.control:GetLeft() == cropGiver.x - 12 and cropGiver.control:GetWidth() == 24,
	"the marker is not scaled and sits centred on that pixel");
local offCrop = nil;
for _, marker in ipairs(cropWindow.markerList) do
	if marker.x > 800 then offCrop = marker; end
end
assert(offCrop ~= nil and offCrop.control:IsVisible() == false,
	"a marker outside the visible crop is not drawn");
assert(offCrop.x == math.floor(950 + 0.5), "it still holds its exact pixel, not the crop edge");
M.Close();
Turbine.UI.Display = realDisplay;

-- ---- A missing index is an honest "no position", not a guess -------------
local saved = MagicQuestLog.Data.mapIndex;
MagicQuestLog.Data.mapIndex = nil;
M.index = nil;
assert(not M.Available(record), "without the index no record is available");
assert(not M.Show(record, nil, nil, {}), "without the index no map opens");
assert(not M.IsOpen());
MagicQuestLog.Data.mapIndex = saved;
M.index = nil;
assert(M.Available(record), "the restored index works again");

-- ---- 250 markers at most; the rest is named ------------------------------
local capTargets = {};
for row = 0, 14 do
	for column = 0, 19 do
		local lon = west + (east - west) * (0.03 + 0.94 * column / 19);
		local lat = north + (south - north) * (0.03 + 0.94 * row / 14);
		capTargets[#capTargets + 1] = { gm = BREE, lat = lat, lon = lon, step = tostring(#capTargets + 1) };
	end
end
assert(#capTargets == 300, "300 distinct objectives");
local cap = { t = capTargets };
assert(M.Available(cap), "300 targets place the map");
assert(M.Show(cap, nil, nil, { showObjectives = true }), "the capped map opens");
stats = M.Stats();
assert(stats.markers == 250, "at most 250 marker groups: " .. tostring(stats.markers));
assert(stats.hidden == 50, "the remaining 50 are counted: " .. tostring(stats.hidden));
assert(#MagicQuestLog.MapWindow.markerList == 250, "only 250 marker controls exist");
assert(string.find(MagicQuestLog.MapWindow.note:GetText(), "+50 weitere", 1, true) ~= nil,
	"the footer names what was left out");
M.Close();
assert(not M.IsOpen(), "the capped map closes");

-- ---- No loaded ring, no marker: an empty square is worse than none --------
missingTexture = true;
assert(M.Show(record, nil, nil, {}), "the map still opens without the ring texture");
stats = M.Stats();
assert(stats.markers == 0 and #MagicQuestLog.MapWindow.markerList == 0,
	"without the ring texture no marker is drawn");
assert(MagicQuestLog.MapWindow.markerList[1] == nil, "no control was left on the layer as a square");
M.Close();
missingTexture = false;
assert(M.Show(record, nil, nil, {}), "the map opens again with the texture");
assert(M.Stats().markers == 1, "the giver ring returns once the texture loads");
M.Close();

-- A missing entrance texture draws no entrance marker either.
missingTexture = true;
assert(M.Show(innRecord, nil, nil, { showObjectives = true }),
	"the entrance map still opens without its texture");
stats = M.Stats();
assert(stats.markers == 0 and stats.entrances == 1,
	"without the entrance texture no marker is drawn: " .. tostring(stats.markers));
assert(#MagicQuestLog.MapWindow.markerList == 0, "no empty control is left on the layer");
M.Close();
missingTexture = false;

return "map checks passed";
'''


def run():
    text = build_map_index.build()
    again = build_map_index.build()
    assert text == again, 'map index build is not deterministic'
    assert '232 maps, 226 with a frame' in text, 'index header names the totals'
    assert 'sha256 ' + build_map_index.source_hash() in text, 'index names its source'
    assert text.count('im=0x') == 232 and text.count('imd=') == 232, 'every map names its texture in hex and decimal'
    assert text.count(',f=1,') == 226, 'exactly 226 rows carry a usable frame'
    # Every marker texture must be a 32-bit Targa whose transparent corners really
    # are transparent: the client draws a control's background image without its
    # alpha unless BlendMode.AlphaBlend is set, and a missing alpha channel would
    # paint a dark square in the game.
    states = {'open': (240, 166, 60), 'running': (127, 166, 201),
              'done': (127, 187, 114), 'gray': (179, 182, 185)}
    expected = {'giver': 24, 'marker': 26, 'stack': 26}
    for role, size in sorted(expected.items()):
        for state, colour in sorted(states.items()):
            path = PLUGIN / ('Resources/%s_%s.tga' % (role, state))
            assert path.is_file(), 'missing marker texture ' + path.name
            raw = path.read_bytes()
            assert raw[2] == 2, '%s is uncompressed true colour' % path.name
            assert raw[16] == 32 and raw[17] & 0x0F == 8, '%s is 32-bit with 8 alpha bits' % path.name
            with Image.open(path) as image:
                rgba = image.convert('RGBA')
                assert rgba.size == (size, size), '%s is %dx%d, not %d px' % (
                    path.name, rgba.width, rgba.height, size)
                alpha = rgba.getchannel('A')
                for corner in ((0, 0), (size - 1, 0), (0, size - 1), (size - 1, size - 1)):
                    assert alpha.getpixel(corner) == 0, '%s paints its corner' % path.name
                assert alpha.getextrema()[1] == 255, '%s has no opaque pixel' % path.name
                pixels = rgba.load()
                counts = {}
                for y in range(size):
                    for x in range(size):
                        if pixels[x, y][3] > 200:
                            counts[pixels[x, y][:3]] = counts.get(pixels[x, y][:3], 0) + 1
                assert counts.get(colour, 0) >= 20, '%s lacks its state colour %s: %s' % (
                    path.name, colour, sorted(counts)[:3])
                assert counts.get((33, 26, 18), 0) >= 20, '%s lacks the site\'s dark contour' % path.name
    # The three roles are different drawings, not one texture under three names.
    for state in sorted(states):
        slides = [(PLUGIN / ('Resources/%s_%s.tga' % (role, state))).read_bytes()
                  for role in ('giver', 'marker', 'stack')]
        assert len(set(slides)) == 3, 'the %s roles share a texture' % state

    # The entrance mark: a 24 px arch with a transparent opening, drawn in the
    # three tones Theme and build_icons.py agree on.
    entrance = (PLUGIN / 'Resources/entrance.tga').read_bytes()
    assert entrance[2] == 2, 'entrance.tga is uncompressed true colour'
    assert entrance[16] == 32 and entrance[17] & 0x0F == 8, 'entrance.tga is 32-bit with 8 alpha bits'
    with Image.open(PLUGIN / 'Resources/entrance.tga') as image:
        rgba = image.convert('RGBA')
        assert rgba.size == (24, 24), 'entrance.tga is drawn at 24 px: %s' % (rgba.size,)
        alpha = rgba.getchannel('A')
        for corner in ((0, 0), (23, 0), (0, 23), (23, 23)):
            assert alpha.getpixel(corner) == 0, 'outside the arch is transparent'
        solid = alpha.point(lambda value: 255 if value > 127 else 0)
        box = solid.getbbox()
        assert box is not None, 'the arch is drawn'
        width, height = box[2] - box[0], box[3] - box[1]
        assert 18 <= width <= 20 and 18 <= height <= 20, 'the drawing is 18-20 px: %dx%d' % (width, height)
        assert alpha.getpixel((12, 10)) < 20, 'the archway is open, not a filled block'
        pixels = rgba.load()
        counts = {}
        for y in range(24):
            for x in range(24):
                if pixels[x, y][3] > 200:
                    counts[pixels[x, y][:3]] = counts.get(pixels[x, y][:3], 0) + 1
        for name, colour in (('outline', (11, 12, 13)), ('face', (246, 240, 224)),
                             ('gold', (214, 179, 90))):
            assert counts.get(colour, 0) >= 10, 'the %s tone is missing: %s' % (name, counts)
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STUBS)
    for name in ('Class.lua', 'Texture.lua', 'Theme.lua', 'Frame.lua', 'Map.lua'):
        lua.execute((PLUGIN / name).read_text(encoding='utf-8'))
    lua.execute(text)
    lua.execute(LUA)
    print('PASS: map index is complete and deterministic (232 maps, 226 frames), header names source and totals')
    print('PASS: projection matches the frame line on three maps within 1 px and puts the corners on the image')
    print('PASS: the window opens on the giver map and texture, shows the giver, and closes')
    print('PASS: one switch shows and hides numbered objective rings; a ring jumps to its step after closing')
    print('PASS: points at the same spot stack; the stack unfolds and each row jumps to its step')
    print('PASS: no giver, 6 % edge tolerance and objectives on other maps are handled honestly')
    print('PASS: an off-image marker is counted, not clamped; a native-size picture is cropped with no factor')
    print('PASS: empty records, unknown maps and a missing index open no window at all')
    print('PASS: a room point opens the landscape map with an entrance arch, no step number, and the honest note')
    print('PASS: the legend names giver, target and entrance in words, each with its own mark')
    print('PASS: at most 250 marker groups are drawn, the rest is named in the footer')
    print('PASS: marker textures are 32-bit Targa with alpha: giver 24 px, target and stack 26 px, three distinct forms')
    print('PASS: markers blend by AlphaBlend with no back colour, so no square can sit behind the form')
    return 0


if __name__ == '__main__':
    sys.exit(run())
