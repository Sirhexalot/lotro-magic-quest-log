import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Class";
import "MagicQuestLog.Theme";
import "MagicQuestLog.Frame";
import "MagicQuestLog.Texture";

-- The map window: the client's own map texture, drawn by resource id, with
-- markers on a layer above it. The picture and the markers live in ONE space:
-- the texture's own pixels, 1:1, no factor anywhere. A position becomes such a
-- pixel through the map's frame, a linear form
-- (X = lon * hf + ho, Y = lat * vf + vo). The frame table comes from
-- Data/MapIndex.lua, built by tools/build_map_index.py from the game data.
--
-- Why no scaling: Turbine.UI.Control does not resize a control's background to
-- the control. Stretch mode 0 (the default) draws at natural size and is
-- "properly bounded by parent"; mode 3 is the same without the bounding; only
-- mode 1 scales, by the size the control had when the mode was assigned
-- (LOTRO Lua API reference, StretchMode table). MoorMap relies on exactly that
-- order (GaranStuff/MoorMap/Main.lua):
--   4941 mapWindow.Map:SetSize(native w, native h)
--   4945 SetBackground, then 4951 SetStretchMode(1), then 4952 SetSize(window)
--   3805 MovingIcon:SetStretchMode(1); -- allows it to display past the parent's bounds
-- Our earlier code set the shrunken size and then stretch mode 1 before the
-- background, so the picture stayed at 1024 x 768 while the markers were
-- multiplied by the fit factor: every marker sat (1 - factor) * pixel too far
-- up and left. A viewport with a native-size picture removes the factor from
-- the arithmetic instead of trying to balance one.
--
-- A map only opens for a proven position. Without one there is no button, no
-- link and no window: Map.Available(record) is the guard the detail pane uses.
MagicQuestLog = MagicQuestLog or {};

local Theme = MagicQuestLog.Theme;
local Frame = MagicQuestLog.Frame;

local Map = {};
MagicQuestLog.Map = Map;

local TITLE = Theme.TitleBar;
local FOOT = 46;

local MAX_MARKERS = 250;
local EDGE = 0.06;  -- the site's edge tolerance: 6 % of the frame
-- One 26 px ring for a target and a 24 px ring-with-dot for the giver, each at
-- exactly the size the client shows: it resamples plugin textures poorly. The
-- control carries no back colour and is painted with BlendMode.AlphaBlend (see
-- Texture.lua), so the transparent corners stay transparent and no square shows.
local MARKER = 26;
local GIVER_MARKER = 24;
-- The site's state palette (web/gemeinsam.css): gold = open, blue = started,
-- green = done, grey = not counted. One baked texture per role and state, so the
-- client needs no tint and the colour cannot drift from the site.
local ROLES = { "giver", "marker", "stack" };
local STATES = { "open", "running", "done", "gray" };
local TEXTURE = {};
for _, role in ipairs(ROLES) do
	TEXTURE[role] = {};
	for _, state in ipairs(STATES) do
		TEXTURE[role][state] = "MagicQuestLog/Resources/" .. role .. "_" .. state .. ".tga";
	end
end
-- A room's door: its own 24 px arch, a dark outline, a near-white body and a
-- coloured line. Gold names an entrance, grey marks one on a record that is not
-- counted. Never a ring, so it cannot be mistaken for a target.
local ENTRANCE_TEXTURE = {
	gold = "MagicQuestLog/Resources/entrance.tga",
	gray = "MagicQuestLog/Resources/entrance_gray.tga",
};

-- Words for the window itself. Strings.lua belongs to the window, not to this
-- module; the map carries its own three languages.
local TEXTS = {
	de = { giver = "Questgeber", objectives = "Ziele anzeigen",
		giverLine = "%d Questgeber", targetLine = "%d Ziele", targetOne = "%d Ziel",
		entranceLine = "%d Eingang", entranceLines = "%d Eingänge",
		outsideOne = "%d Ziel außerhalb des Kartenbilds",
		outsideLines = "%d Ziele außerhalb des Kartenbilds",
		offmapGiver = "Questgeber außerhalb des Kartenbilds",
		step = "Schritt %d", more = "+%d weitere", other = "%d Ziele auf anderen Karten",
		entrance = "Eingang — das Ziel liegt innen", entranceword = "Eingang",
		nogiver = "Kein Questgeber verzeichnet", noposition = "Keine Position belegt",
		unnamed = "Unbenannte Karte" },
	en = { giver = "Quest giver", objectives = "Show objectives",
		giverLine = "%d quest giver", targetLine = "%d objectives", targetOne = "%d objective",
		entranceLine = "%d entrance", entranceLines = "%d entrances",
		outsideOne = "%d objective outside the map image",
		outsideLines = "%d objectives outside the map image",
		offmapGiver = "Quest giver outside the map image",
		step = "Step %d", more = "+%d more", other = "%d objectives on other maps",
		entrance = "Entrance — the target lies inside", entranceword = "Entrance",
		nogiver = "No quest giver recorded", noposition = "No position recorded",
		unnamed = "Unnamed map" },
	fr = { giver = "Donneur de quête", objectives = "Afficher les objectifs",
		giverLine = "%d donneur de quête", targetLine = "%d objectifs", targetOne = "%d objectif",
		entranceLine = "%d entrée", entranceLines = "%d entrées",
		outsideOne = "%d objectif hors de l'image de la carte",
		outsideLines = "%d objectifs hors de l'image de la carte",
		offmapGiver = "Donneur de quête hors de l'image de la carte",
		step = "Étape %d", more = "+%d autres", other = "%d objectifs sur d'autres cartes",
		entrance = "Entrée — l'objectif se trouve à l'intérieur", entranceword = "Entrée",
		nogiver = "Aucun donneur de quête enregistré", noposition = "Aucune position enregistrée",
		unnamed = "Carte sans nom" },
};

local function solid(parent, colour)
	local control = Turbine.UI.Control();
	control:SetParent(parent);
	control:SetBackColor(colour);
	control:SetMouseVisible(false);
	return control;
end

--- Is the marker texture really on the control? A background that did not load
--- comes back empty; an empty 24 px square would be worse than no marker. A
--- client without the getter keeps the old behaviour and is not blocked.
local function textureLoaded(control)
	local ok, value = pcall(function() return control:GetBackground(); end);
	if not ok then return true; end
	return value ~= nil and value ~= false and value ~= 0 and value ~= "";
end

local function label(parent, font, colour, text)
	local control = Turbine.UI.Label();
	control:SetParent(parent);
	control:SetFont(font);
	control:SetForeColor(colour);
	control:SetMouseVisible(false);
	control:SetText(text or "");
	return control;
end

local function languageOf(options)
	local language = options and options.language or MagicQuestLog.language;
	if language ~= "de" and language ~= "fr" then language = "en"; end
	return language;
end

--- The index table, imported once. A missing file is not an error: the map then
--- reports every record as without position instead of drawing a guess.
function Map.Index()
	if Map.index == nil then
		local data = MagicQuestLog.Data;
		if type(data) ~= "table" or data.mapIndex == nil then
			pcall(function() import("MagicQuestLog.Data.MapIndex"); end);
			data = MagicQuestLog.Data;
		end
		Map.index = (type(data) == "table" and data.mapIndex) or false;
	end
	return Map.index or {};
end

--- The frame of a game map, or nil when its frame cannot place points (the
--- overviews apart from Eriador, and Middle-earth itself).
function Map.Entry(gm)
	gm = tonumber(gm);
	if gm == nil then return nil; end
	local entry = Map.Index()[gm];
	if entry == nil or entry.f ~= 1 then return nil; end
	if type(entry.hf) ~= "number" or type(entry.ho) ~= "number"
		or type(entry.vf) ~= "number" or type(entry.vo) ~= "number" then
		return nil;
	end
	return entry;
end

--- Image pixel of a position on a map frame. X rightwards, Y downwards.
function Map.Project(entry, lat, lon)
	if entry == nil then return nil; end
	lat, lon = tonumber(lat), tonumber(lon);
	if lat == nil or lon == nil then return nil; end
	return lon * entry.hf + entry.ho, lat * entry.vf + entry.vo;
end

function Map.Name(entry, language)
	local names = entry and entry.n or nil;
	if type(names) ~= "table" then return ""; end
	local index = language == "de" and 1 or (language == "fr" and 3 or 2);
	return names[index] or names[2] or names[1] or "";
end

--- The game's rooms, caves and dungeons (inns, instances, cellars): name and
--- frame only, no texture. Built once into a grid by whole degrees, so a lookup
--- reads a handful of boxes instead of all 1324.
function Map.Interiors()
	if Map.interiors == nil then
		local data = MagicQuestLog.Data;
		if type(data) ~= "table" or data.mapInteriors == nil then
			pcall(function() import("MagicQuestLog.Data.MapIndex"); end);
			data = MagicQuestLog.Data;
		end
		local rooms, grid = {}, {};
		local list = type(data) == "table" and data.mapInteriors or nil;
		if type(list) == "table" then
			for key, row in pairs(list) do
				if type(row) == "table" and type(row.w) == "number" and type(row.s) == "number"
					and type(row.e) == "number" and type(row.n) == "number"
					and row.e > row.w and row.n > row.s then
					local room = { id = tonumber(key) or key, n = row.nm,
						west = row.w, south = row.s, east = row.e, north = row.n,
						cx = (row.w + row.e) / 2, cy = (row.s + row.n) / 2 };
					rooms[#rooms + 1] = room;
					for x = math.floor(room.west), math.floor(room.east) do
						for y = math.floor(room.south), math.floor(room.north) do
							local cell = grid[x .. ":" .. y];
							if cell == nil then cell = {}; grid[x .. ":" .. y] = cell; end
							cell[#cell + 1] = room;
						end
					end
				end
			end
		end
		Map.interiors = rooms;
		Map.interiorGrid = grid;
	end
	return Map.interiors;
end

--- The room a position lies in, or nil on a landscape. Nested boxes resolve to
--- the smallest one, so a cellar inside a house stays the cellar.
function Map.InteriorAt(lat, lon)
	lat, lon = tonumber(lat), tonumber(lon);
	if lat == nil or lon == nil then return nil; end
	Map.Interiors();
	local grid = Map.interiorGrid or {};
	local cell = grid[math.floor(lon) .. ":" .. math.floor(lat)];
	if cell == nil then return nil; end
	local best, bestArea = nil, nil;
	for _, room in ipairs(cell) do
		if lon >= room.west and lon <= room.east and lat >= room.south and lat <= room.north then
			local area = (room.east - room.west) * (room.north - room.south);
			if bestArea == nil or area < bestArea then best, bestArea = room, area; end
		end
	end
	return best;
end

--- Name of a room in the client language.
function Map.RoomName(room, language)
	if type(room) ~= "table" then return ""; end
	return Map.Name({ n = room.n }, language);
end

-- A room's frame reaches far wider than the room itself: the widest covers
-- dozens of map pixels around it. A landscape point inside such a box is still
-- outside, so only a point near the room's own centre counts as inside.
local ENTRANCE_RADIUS = 2;

--- The room a position belongs to, on this landscape map, or nil. Containment
--- alone is not enough (see ENTRANCE_RADIUS); nested boxes resolve to the
--- smallest one that passes.
function Map.RoomAt(lat, lon, entry)
	lat, lon = tonumber(lat), tonumber(lon);
	if lat == nil or lon == nil or entry == nil then return nil; end
	Map.Interiors();
	local cell = (Map.interiorGrid or {})[math.floor(lon) .. ":" .. math.floor(lat)];
	if cell == nil then return nil; end
	local x, y = Map.Project(entry, lat, lon);
	if x == nil then return nil; end
	local best, bestArea = nil, nil;
	for _, room in ipairs(cell) do
		if lon >= room.west and lon <= room.east and lat >= room.south and lat <= room.north then
			local cx, cy = Map.Project(entry, room.cy, room.cx);
			if cx ~= nil and math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) <= ENTRANCE_RADIUS then
				local area = (room.east - room.west) * (room.north - room.south);
				if bestArea == nil or area < bestArea then best, bestArea = room, area; end
			end
		end
	end
	return best;
end


--- A position the window can place: a game map with a frame, both coordinates,
--- and inside the frame (with the site's 6 % edge tolerance). Nil when any of
--- that is missing; nothing is invented to fill a gap.
local function place(point)
	if type(point) ~= "table" then return nil; end
	local entry = Map.Entry(point.gm);
	if entry == nil then return nil; end
	local lat, lon = tonumber(point.lat), tonumber(point.lon);
	if lat == nil or lon == nil then return nil; end
	local x, y = Map.Project(entry, lat, lon);
	if x == nil or y == nil then return nil; end
	local mx, my = entry.w * EDGE, entry.h * EDGE;
	if x < -mx or x > entry.w + mx or y < -my or y > entry.h + my then return nil; end
	local placed = { x = x, y = y, entry = entry, gm = tonumber(point.gm), step = point.step };
	-- A point on a room is no landscape place: the game gives only the room's own
	-- coordinate, which sits on the room. The marker then stands for the entrance,
	-- and every caller must say so instead of claiming a target position.
	local room = Map.RoomAt(lat, lon, entry);
	if room ~= nil then
		placed.entrance = true;
		placed.room = room.id;
		placed.roomName = room.n;
	end
	return placed;
end

--- Whether a placed point is an entrance marker (inside a room, cave, instance).
function Map.IsEntrance(point)
	if type(point) ~= "table" then return false; end
	if point.entrance == true then return true; end
	local placed = place(point);
	return placed ~= nil and placed.entrance == true;
end

--- Whether a record has any proven position. The detail pane must not offer the
--- map, and this module must not open a window, when this is false.
function Map.Available(record)
	if type(record) ~= "table" then return false; end
	if place(record.gt) ~= nil then return true; end
	local targets = record.t;
	if type(targets) == "table" then
		for _, point in ipairs(targets) do
			if place(point) ~= nil then return true; end
		end
	end
	return false;
end

--- Whether one point can be placed, by the same rule as Available. The detail
--- pane names a coordinate only for a point this returns true for.
function Map.Placed(point)
	return place(point) ~= nil;
end

local function stepOf(point, fallback)
	local value = tonumber(point.step);
	if value == nil then value = fallback; end
	return value;
end

function Map.Stats()
	local window = MagicQuestLog.MapWindow;
	if window == nil then
		return { markers = 0, stacks = 0, hidden = 0, objectives = 0, other = 0,
			outside = 0, giver = false };
	end
	return window.stats;
end

function Map.IsOpen()
	local window = MagicQuestLog.MapWindow;
	return window ~= nil and window:IsVisible() == true;
end

function Map.Reason()
	return Map.lastReason or "";
end

--- Let the window that owns the detail pane set the one objectives switch. The
--- map window is the only owner of its markers; this just hands the state over.
function Map.SetObjectives(show)
	local window = MagicQuestLog.MapWindow;
	if window == nil or window.applyObjectives == nil then return false; end
	return window.applyObjectives(show == true);
end

--- Close the map. Every marker belongs to the record that opened the window, so
--- the next Show builds a fresh one instead of reusing stale points.
function Map.Close()
	local window = MagicQuestLog.MapWindow;
	MagicQuestLog.MapWindow = nil;
	Map.markerList = {};
	if window ~= nil then
		if window.stack then window.stack:SetVisible(false); end
		window:SetVisible(false);
	end
end

--- Open the map for a record. options:
---   showObjectives     draw the numbered objective rings
---   done               colour the giver marker green instead of gold
---   onStep(step)       a ring was clicked; the window closes first
---   onToggleObjectives(show)  the one switch on the map was used
---   language           override the client language for titles and words
---   givers             reserved: additional quest givers of the current result
---                      list (stacks with a count). Not drawn yet; it waits for
---                      a decision, so the map stays one record at a time.
--- Returns false and opens nothing when the record has no proven position.
function Map.Show(record, strings, context, options)
	options = options or {};
	if type(record) ~= "table" then
		Map.lastReason = "norecord";
		return false;
	end
	if not Map.Available(record) then
		Map.lastReason = "noposition";
		return false;
	end
	Map.Close();
	Map.lastReason = "";
	local language = languageOf(options);
	local texts = TEXTS[language];
	local showObjectives = options.showObjectives == true;
	-- Gold = open, green = done, blue = in progress, grey = not counted.
	local state = options.state;
	if state ~= "done" and state ~= "running" and state ~= "gray" then
		state = options.done == true and "done" or "open";
	end

	local giver = place(record.gt);
	local background = giver and giver.entry or nil;
	if background == nil then
		for _, point in ipairs(record.t or {}) do
			local placed = place(point);
			if placed ~= nil then background = placed.entry; break; end
		end
	end
	if background == nil then
		Map.lastReason = "noposition";
		return false;
	end

	local objectives, other, outside = {}, 0, 0;
	-- Is a projected pixel inside the picture? The 6 % edge tolerance still lets
	-- such a point choose the map, but it is never pinned into the frame: a marker
	-- outside the picture is counted and left out, so nothing lands where it is not.
	local function onImage(placed)
		local x, y = math.floor(placed.x + 0.5), math.floor(placed.y + 0.5);
		return x >= 0 and x <= placed.entry.w and y >= 0 and y <= placed.entry.h;
	end
	-- An off-image giver is still a proven position: the window opens on its map
	-- and the footer says why no giver ring is on it. Only its marker is left out,
	-- and it is not folded into the objective count, which has its own sentence.
	local giverOnImage = giver ~= nil and onImage(giver);
	local giverOutside = giver ~= nil and not giverOnImage;
	for _, point in ipairs(record.t or {}) do
		local placed = place(point);
		if placed ~= nil then
			if placed.entry == background then
				if onImage(placed) then
					objectives[#objectives + 1] = placed;
				else
					outside = outside + 1;
				end
			else
				other = other + 1;
			end
		end
	end

	-- A window with nothing on it is worse than no window. Without objectives the
	-- giver is all there is; if that is missing too, nothing can be shown.
	if giver == nil and (not showObjectives or #objectives == 0) then
		Map.lastReason = "nomarker";
		return false;
	end

	-- The picture keeps its own pixels. If it does not fit the screen, a viewport
	-- shows a crop and dragging moves the picture under it; no factor ever enters
	-- the marker arithmetic, so a marker cannot drift from its place on the map.
	local display = Turbine.UI.Display;
	local imageW, imageH = background.w, background.h;
	local viewW = math.min(imageW, math.max(160, display:GetWidth() - 80));
	local viewH = math.min(imageH, math.max(120, display:GetHeight() - 140));
	-- The picture may be larger than the view; it is then clipped by the viewport
	-- and dragged under it. The offset never leaves a gap at an edge. Declared
	-- here because the stack panel and the pan handlers both read it.
	local panX = math.floor((viewW - imageW) / 2);
	local panY = math.floor((viewH - imageH) / 2);
	local width = viewW + 2;
	local height = TITLE + viewH + FOOT;

	local mapName = Map.Name(background, language);
	if mapName == "" then mapName = texts.unnamed; end
	local window = Frame(mapName);
	MagicQuestLog.MapWindow = window;
	-- Real values, never nil: an unset field on a client class reads back as a
	-- method, which would look like a live stack or layer.
	window.stack = false;
	window.stackOwner = false;
	window.layer = false;
	window.markerList = {};
	window.objectives = showObjectives;
	window.stats = { markers = 0, stacks = 0, hidden = 0, objectives = 0, other = 0,
		outside = outside, giver = false, entrances = 0 };
	window:SetSize(width, height);
	window:SetPosition(math.max(0, math.floor((display:GetWidth() - width) / 2)),
		math.max(0, math.floor((display:GetHeight() - height) / 2)));
	window.Close = function() Map.Close(); end;
	window:SetVisible(true);
	if window.SetZOrder ~= nil then pcall(function() window:SetZOrder(200); end); end

	-- The view: a fixed rectangle on the window. The picture is a child of it at
	-- its native size, so the viewport crops (stretch mode 0 bounds its children)
	-- and dragging only moves the offset. Markers belong to the picture control,
	-- never to the viewport, so they share its pixel space and crop with it.
	local viewport = Turbine.UI.Control();
	viewport:SetParent(window);
	viewport:SetPosition(1, TITLE);
	viewport:SetSize(viewW, viewH);
	viewport:SetBackColor(Theme.Background);
	viewport:SetMouseVisible(true);
	viewport:SetZOrder(10);
	window.viewport = viewport;

	local canvas = Turbine.UI.Control();
	canvas:SetParent(viewport);
	canvas:SetSize(imageW, imageH);
	canvas:SetMouseVisible(false);
	window.canvas = canvas;
	-- No SetStretchMode anywhere: the default mode 0 draws the texture at its own
	-- size and crops it to the parent, which is exactly the space Map.Project uses.
	pcall(function() canvas:SetBackground(background.im); end);
	if canvas.GetBackground == nil or canvas:GetBackground() == nil then
		-- A client that refused the texture cannot show a map. Do not keep an
		-- empty window with markers that no longer sit on anything.
		Map.lastReason = "notexture";
		Map.Close();
		return false;
	end

	-- Footer: the legend, the one switch, and the honest notes that belong to
	-- this record (hidden markers, objectives on other maps, no giver).
	local footerTop = TITLE + viewH;
	local separator = solid(window, Theme.EdgeLight);
	separator:SetPosition(1, footerTop);
	separator:SetSize(viewW, 1);

	-- The legend names every role on the map in words and carries the same
	-- texture as the marker ("1 Questgeber · 3 Ziele · 1 Eingang"). The slots are
	-- built once and placed left to right by drawMarkers, because which roles are
	-- on this map changes with the switch and with the record.
	local function legendSlot(font, size)
		local icon = Turbine.UI.Control();
		icon:SetParent(window);
		icon:SetSize(size, size);
		icon:SetMouseVisible(false);
		icon:SetVisible(false);
		local text = label(window, font, Theme.Weak, "");
		text:SetSize(160, 18);
		text:SetVisible(false);
		return { icon = icon, label = text, size = size };
	end

	local giverSlot = legendSlot(Turbine.UI.Lotro.Font.Verdana12, GIVER_MARKER);
	local ringSlot = legendSlot(Turbine.UI.Lotro.Font.Verdana12, MARKER);
	local entranceSlot = legendSlot(Turbine.UI.Lotro.Font.Verdana12, GIVER_MARKER);
	window.giverLegend = giverSlot.label;
	window.giverIcon = giverSlot.icon;
	window.ringLegend = ringSlot.label;
	window.ringIcon = ringSlot.icon;
	window.entranceLegend = entranceSlot.label;
	window.entranceIcon = entranceSlot.icon;

	local note = label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Gold, "");
	note:SetPosition(10, footerTop + 26);
	note:SetSize(math.max(120, viewW - 170), 18);
	window.note = note;

	local toggle = MagicQuestLog.FlatButton(texts.objectives, showObjectives);
	toggle:SetParent(window);
	toggle:SetSize(150, 22);
	toggle:SetFont(Turbine.UI.Lotro.Font.Verdana12);
	toggle:SetPosition(math.max(1, width - 156), footerTop + 6);
	window.toggle = toggle;

	local function closeStack()
		if window.stack then
			window.stack:SetVisible(false);
			window.stack = false;
			window.stackOwner = false;
		end
	end

	local function jump(step)
		Map.Close();
		if options.onStep ~= nil then options.onStep(step); end
	end

	local function openStack(group, marker)
		closeStack();
		local rows = #group.items;
		local panel = Turbine.UI.Control();
		panel:SetParent(canvas);
		panel:SetSize(154, rows * 18 + 8);
		panel:SetBackColor(Theme.SurfaceHigh);
		panel:SetMouseVisible(true);
		panel:SetZOrder(60);
		panel:SetPosition(
			math.min(math.max(-panX + 2, group.sx + 18), math.max(-panX + 2, viewW - panX - 156)),
			math.min(math.max(-panY + 2, group.sy - 10),
				math.max(-panY + 2, viewH - panY - (rows * 18 + 10))));
		panel.rows = {};
		for index, item in ipairs(group.items) do
			local text = item.kind == "giver" and texts.giver
				or string.format(texts.step, stepOf(item.point, index));
			if item.entrance then text = text .. " · " .. texts.entranceword; end
			local row = label(panel, Turbine.UI.Lotro.Font.Verdana12,
				item.kind == "giver" and Theme.Gold or Theme.Text, text);
			row:SetPosition(6, 4 + (index - 1) * 18);
			row:SetSize(142, 18);
			panel.rows[#panel.rows + 1] = row;
			if item.kind == "objective" or item.entrance then
				row:SetMouseVisible(true);
				row.MouseEnter = function() row:SetForeColor(Theme.Accent); end;
				row.MouseLeave = function() row:SetForeColor(Theme.Text); end;
				row.MouseClick = function()
					closeStack();
					jump(stepOf(item.point, index));
				end;
			end
		end
		window.stack = panel;
		window.stackOwner = marker;
	end

	--- Draw the markers that belong to the current switch. A group at the same
	--- pixel becomes one stack with its count; the first 250 stacks are drawn and
	--- the rest are named in the footer.

	-- The picture may be larger than the view; it is then clipped by the viewport
	-- and dragged under it. The offset never leaves a gap at an edge.
	local function clampPan(x, y)
		local minX, minY = math.min(0, viewW - imageW), math.min(0, viewH - imageH);
		if x > 0 then x = 0 elseif x < minX then x = minX end;
		if y > 0 then y = 0 elseif y < minY then y = minY end;
		return x, y;
	end
	local function inView(x, y)
		return x >= -panX and x <= viewW - panX and y >= -panY and y <= viewH - panY;
	end
	local function applyPan()
		canvas:SetPosition(panX, panY);
		-- A marker outside the visible crop is not drawn and never pushed to the
		-- edge: its control keeps the pixel the frame gave it.
		for _, entry in ipairs(window.markerList) do
			entry.control:SetVisible(inView(entry.x, entry.y));
		end
	end
	local dragging, dragMouseX, dragMouseY, dragStartX, dragStartY;
	local function dragStart(sender, args)
		if args ~= nil and args.Button ~= nil
			and args.Button ~= Turbine.UI.MouseButton.Left then return; end
		local ok, mx, my = pcall(function() return Turbine.UI.Display.GetMousePosition(); end);
		if not ok or type(mx) ~= "number" or type(my) ~= "number" then return; end
		-- A stack belongs to one spot on the picture; once the picture moves it is
		-- closed instead of drifting away from its marker.
		if window.stack then closeStack(); end
		dragging, dragMouseX, dragMouseY = true, mx, my;
		dragStartX, dragStartY = panX, panY;
	end
	local function dragMove()
		if not dragging then return; end
		local ok, mx, my = pcall(function() return Turbine.UI.Display.GetMousePosition(); end);
		if not ok or type(mx) ~= "number" or type(my) ~= "number" then return; end
		panX, panY = clampPan(dragStartX + mx - dragMouseX, dragStartY + my - dragMouseY);
		applyPan();
	end
	local function dragStop() dragging = false; end
	viewport.MouseDown = dragStart;
	viewport.MouseMove = dragMove;
	viewport.MouseUp = dragStop;
	window.dragStart = dragStart;
	window.dragMove = dragMove;
	window.dragStop = dragStop;

	local function drawMarkers()
		closeStack();
		if window.layer then window.layer:SetVisible(false); end
		local layer = Turbine.UI.Control();
		layer:SetParent(canvas);
		layer:SetPosition(0, 0);
		layer:SetSize(imageW, imageH);
		layer:SetMouseVisible(false);
		window.layer = layer;
		window.markerList = {};
		Map.markerList = window.markerList;
		local stats = { markers = 0, stacks = 0, hidden = 0, objectives = 0,
			other = other, outside = outside, giver = giverOnImage, entrances = 0 };
		window.stats = stats;

		local groups, order = {}, {};
		local function add(point, kind, step)
			local sx = math.floor(point.x + 0.5);
			local sy = math.floor(point.y + 0.5);
			-- Outside the picture is outside: it was counted already and is not
			-- pinned to the frame, so no marker lands where the place is not.
			if sx < 0 or sx > imageW or sy < 0 or sy > imageH then return; end
			local key = sx .. ":" .. sy;
			local group = groups[key];
			if group == nil then
				group = { sx = sx, sy = sy, items = {} };
				groups[key] = group;
				order[#order + 1] = group;
			end
			group.items[#group.items + 1] = { point = point, kind = kind, step = step,
				entrance = point.entrance == true };
		end
		if giverOnImage then add(giver, "giver"); end
		if showObjectives then
			for index, point in ipairs(objectives) do
				add(point, point.entrance and "entrance" or "objective", stepOf(point, index));
			end
			stats.objectives = #objectives;
		end
		for _, group in ipairs(order) do
			for _, item in ipairs(group.items) do
				if item.entrance then stats.entrances = stats.entrances + 1; end
			end
		end

		for index, group in ipairs(order) do
			if index > MAX_MARKERS then
				stats.hidden = stats.hidden + 1;
			else
				local door = #group.items == 1 and group.items[1].kind == "entrance";
				local onlyGiver = #group.items == 1 and group.items[1].kind == "giver";
				-- The role picks the form, the record's state picks the baked colour:
				-- a giver is a ring with a dot, a target a ring with its step number,
				-- a stack the same ring doubled, an entrance the arch.
				local role, texture;
				if door then
					role = "entrance";
					texture = state == "gray" and ENTRANCE_TEXTURE.gray or ENTRANCE_TEXTURE.gold;
				elseif onlyGiver then
					role = "giver";
					texture = TEXTURE.giver[state];
				elseif #group.items > 1 then
					role = "stack";
					texture = TEXTURE.stack[state];
				else
					role = "objective";
					texture = TEXTURE.marker[state];
				end
				local size = MARKER;
				if role == "giver" or role == "entrance" then size = GIVER_MARKER; end
				local marker = Turbine.UI.Control();
				marker:SetParent(layer);
				marker:SetMouseVisible(true);
				marker:SetSize(size, size);
				-- No back colour and an alpha blend: a colour behind the texture, or
				-- a blend mode that ignores alpha, is the dark square the game showed.
				-- Without a loaded texture there is nothing to draw, so it stays hidden.
				MagicQuestLog.Texture.Paint(marker, texture);
				if not textureLoaded(marker) then
					marker:SetVisible(false);
					stats.hidden = stats.hidden + 1;
				else
					-- Exactly the projected pixel, no clamp: a ring at the frame's
					-- edge keeps half of itself outside, and the viewport crops it.
					marker:SetPosition(group.sx - size / 2, group.sy - size / 2);
					local entry = { control = marker, items = group.items, count = #group.items,
						x = group.sx, y = group.sy, state = state, texture = texture };
					local step = group.items[1].step;
					if onlyGiver then
						entry.kind = "giver";
						if group.items[1].entrance then entry.entrance = true; end
					elseif door then
						-- A room's door: the arch texture, no step number. The marker
						-- names the entrance, never the target inside.
						entry.kind = "entrance";
						entry.entrance = true;
						entry.step = step;
						marker.MouseClick = function() jump(step); end;
					else
						local caption = #group.items > 1 and tostring(#group.items) or tostring(step);
						-- The number sits in the dark core the texture leaves open, so
						-- it reads on a light Shire map and on a dark hall alike.
						local number = label(marker, Turbine.UI.Lotro.Font.Verdana12,
							Theme.EntranceFace, caption);
						number:SetPosition(0, 0);
						number:SetSize(size, size);
						number:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleCenter);
						entry.label = number;
						if #group.items == 1 then
							entry.kind = "objective";
							entry.step = step;
							marker.MouseClick = function() jump(step); end;
						else
							entry.kind = "stack";
							stats.stacks = stats.stacks + 1;
							local groupRef = group;
							marker.MouseClick = function()
								if window.stackOwner == marker then
									closeStack();
								else
									openStack(groupRef, marker);
								end
							end;
						end
					end
					window.markerList[#window.markerList + 1] = entry;
					stats.markers = stats.markers + 1;
				end
			end
		end

		-- The offset and which markers the crop shows belong together: the layer
		-- was just rebuilt, so both are set once here.
		applyPan();

		local notes = {};
		local entranceText = "";
		if stats.entrances > 0 then
			entranceText = string.format(stats.entrances == 1 and texts.entranceLine or texts.entranceLines,
				stats.entrances);
			notes[#notes + 1] = texts.entrance;
		end
		-- The legend names every role that is on this map, in words and with the
		-- same texture as the marker: "1 Questgeber · 3 Ziele · 1 Eingang". On a
		-- narrow map the entrance count moves into the note instead of running
		-- under the objectives switch.
		local legendRoom = width - 156 >= 500;
		local showEntrance = entranceText ~= "" and legendRoom;
		if entranceText ~= "" and not showEntrance then table.insert(notes, 1, entranceText); end
		local parts = {};
		if stats.giver then
			parts[#parts + 1] = { slot = giverSlot, texture = TEXTURE.giver[state],
				text = string.format(texts.giverLine, 1) };
		end
		if stats.objectives > 0 then
			parts[#parts + 1] = { slot = ringSlot, texture = TEXTURE.marker[state],
				text = string.format(stats.objectives == 1 and texts.targetOne or texts.targetLine,
					stats.objectives) };
		end
		if showEntrance then
			parts[#parts + 1] = { slot = entranceSlot,
				texture = state == "gray" and ENTRANCE_TEXTURE.gray or ENTRANCE_TEXTURE.gold,
				text = entranceText };
		end
		local cursor = 6;
		for slotIndex, part in ipairs(parts) do
			local slot = part.slot;
			local caption = part.text .. (slotIndex < #parts and " ·" or "");
			MagicQuestLog.Texture.Paint(slot.icon, part.texture);
			slot.icon:SetSize(slot.size, slot.size);
			slot.icon:SetPosition(cursor, footerTop + 1);
			slot.icon:SetVisible(true);
			slot.label:SetText(caption);
			slot.label:SetPosition(cursor + slot.size + 4, footerTop + 5);
			slot.label:SetVisible(true);
			cursor = cursor + slot.size + 4 + #caption * 7 + 14;
		end
		for _, slot in ipairs({ giverSlot, ringSlot, entranceSlot }) do
			local shown = false;
			for _, part in ipairs(parts) do
				if part.slot == slot then shown = true; end
			end
			if not shown then
				slot.icon:SetVisible(false);
				slot.label:SetVisible(false);
				slot.label:SetText("");
			end
		end
		if stats.hidden > 0 then notes[#notes + 1] = string.format(texts.more, stats.hidden); end
		if stats.other > 0 then notes[#notes + 1] = string.format(texts.other, stats.other); end
		if stats.outside > 0 then
			notes[#notes + 1] = string.format(
				stats.outside == 1 and texts.outsideOne or texts.outsideLines, stats.outside);
		end
		if not giverOnImage then
			notes[#notes + 1] = giverOutside and texts.offmapGiver or texts.nogiver;
		end
		note:SetText(table.concat(notes, "  ·  "));
		note:SetForeColor((stats.hidden > 0 or stats.entrances > 0 or stats.outside > 0)
			and Theme.Gold or Theme.Weak);
	end

	--- The single switch. A caller (the detail pane) can hand the same state in
	--- through Map.SetObjectives; an unchanged value redraws nothing.
	local function applyObjectives(show)
		show = show == true;
		if window.objectives == show then return false; end
		window.objectives = show;
		showObjectives = show;
		toggle:SetActive(show);
		if not show and not giverOnImage then
			-- Only objectives were on this map; hiding them leaves nothing to show.
			Map.lastReason = "nomarker";
			Map.Close();
			return true;
		end
		drawMarkers();
		return true;
	end
	window.applyObjectives = applyObjectives;

	toggle.Click = function()
		applyObjectives(not window.objectives);
		if options.onToggleObjectives ~= nil then options.onToggleObjectives(window.objectives); end
	end;

	drawMarkers();
	return true;
end

return Map;
