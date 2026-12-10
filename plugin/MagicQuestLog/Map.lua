import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Class";
import "MagicQuestLog.Theme";
import "MagicQuestLog.Frame";

-- The map window: the client's own map texture, drawn by resource id, with
-- markers on a layer above it. Nothing is scaled by the player: no zoom, no pan.
-- A position becomes a pixel through the map's frame, a linear form
-- (X = lon * hf + ho, Y = lat * vf + vo). The frame table comes from
-- Data/MapIndex.lua, built by tools/build_map_index.py from the game data.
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
-- One ring texture for every marker, drawn at 24 px exactly (the client samples
-- plugin textures poorly). The control carries no back colour: a colour behind
-- the transparent corners would paint the dark square the game showed.
local MARKER = 24;
local GIVER_DOT = 6;
-- A room's door: a 16 px light square with a 2 px dark edge (20 px in all),
-- inside the 24 px hit area. Square, never a ring, so it cannot be mistaken
-- for a target ring; the dark edge keeps it readable on light and on dark maps.
local ENTRANCE_SIZE = 16;
local ENTRANCE_EDGE = 2;
local ENTRANCE_BOX = ENTRANCE_SIZE + ENTRANCE_EDGE * 2;
local RING_TEXTURE = "MagicQuestLog/Resources/marker.tga";
local DOT_COLOUR = {
	open = Theme.Gold,
	done = Theme.Done,
	running = Theme.Running,
	gray = Theme.Weak,
};

-- Words for the window itself. Strings.lua belongs to the window, not to this
-- module; the map carries its own three languages.
local TEXTS = {
	de = { giver = "Questgeber", objectives = "Ziele anzeigen", target = "Ziel (Schrittnummer)",
		giverLine = "%d Questgeber", targetLine = "%d Ziele",
		entranceLine = "%d Eingang", entranceLines = "%d Eingänge",
		step = "Schritt %d", more = "+%d weitere", other = "%d Ziele auf anderen Karten",
		entrance = "Eingang — das Ziel liegt innen", entranceword = "Eingang",
		nogiver = "Kein Questgeber verzeichnet", noposition = "Keine Position belegt",
		unnamed = "Unbenannte Karte" },
	en = { giver = "Quest giver", objectives = "Show objectives", target = "Objective (step number)",
		giverLine = "%d quest giver", targetLine = "%d objectives",
		entranceLine = "%d entrance", entranceLines = "%d entrances",
		step = "Step %d", more = "+%d more", other = "%d objectives on other maps",
		entrance = "Entrance — the target lies inside", entranceword = "Entrance",
		nogiver = "No quest giver recorded", noposition = "No position recorded",
		unnamed = "Unnamed map" },
	fr = { giver = "Donneur de quête", objectives = "Afficher les objectifs", target = "Objectif (numéro d'étape)",
		giverLine = "%d donneur de quête", targetLine = "%d objectifs",
		entranceLine = "%d entrée", entranceLines = "%d entrées",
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
local function ringLoaded(control)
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
		return { markers = 0, stacks = 0, hidden = 0, objectives = 0, other = 0, giver = false };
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

	local objectives, other = {}, 0;
	for _, point in ipairs(record.t or {}) do
		local placed = place(point);
		if placed ~= nil then
			if placed.entry == background then
				objectives[#objectives + 1] = placed;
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

	-- Fit the map on screen without zoom controls. The texture is drawn at this
	-- one size; markers use the same scale, so a marker never drifts from its map.
	local display = Turbine.UI.Display;
	local fitWidth = (display:GetWidth() - 80) / background.w;
	local fitHeight = (display:GetHeight() - 140) / background.h;
	local scale = math.min(1, fitWidth, fitHeight);
	if scale < 0.25 then scale = 0.25; end
	local mapW = math.floor(background.w * scale + 0.5);
	local mapH = math.floor(background.h * scale + 0.5);
	local width = mapW + 2;
	local height = TITLE + mapH + FOOT;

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
		giver = false, entrances = 0 };
	window:SetSize(width, height);
	window:SetPosition(math.max(0, math.floor((display:GetWidth() - width) / 2)),
		math.max(0, math.floor((display:GetHeight() - height) / 2)));
	window.Close = function() Map.Close(); end;
	window:SetVisible(true);
	if window.SetZOrder ~= nil then pcall(function() window:SetZOrder(200); end); end

	local canvas = Turbine.UI.Control();
	canvas:SetParent(window);
	canvas:SetPosition(1, TITLE);
	canvas:SetSize(mapW, mapH);
	canvas:SetMouseVisible(true);
	window.canvas = canvas;
	-- The client resamples plugin textures poorly; a map texture is a client
	-- resource and may be stretched to the window size, so stretch mode 1 is set
	-- inside pcall (older clients differ here).
	pcall(function() canvas:SetStretchMode(1); end);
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
	local footerTop = TITLE + mapH;
	local separator = solid(window, Theme.EdgeLight);
	separator:SetPosition(1, footerTop);
	separator:SetSize(mapW, 1);

	local giverIcon = Turbine.UI.Control();
	giverIcon:SetParent(window);
	giverIcon:SetSize(MARKER, MARKER);
	giverIcon:SetPosition(6, footerTop + 1);
	giverIcon:SetMouseVisible(false);
	giverIcon:SetBackground(RING_TEXTURE);
	local legendDot = solid(giverIcon, Theme.Gold);
	legendDot:SetPosition(math.floor((MARKER - GIVER_DOT) / 2), math.floor((MARKER - GIVER_DOT) / 2));
	legendDot:SetSize(GIVER_DOT, GIVER_DOT);
	local giverLabel = label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Weak, texts.giver);
	giverLabel:SetPosition(36, footerTop + 5);
	giverLabel:SetSize(150, 18);
	window.giverLegend = giverLabel;

	local ringIcon = Turbine.UI.Control();
	ringIcon:SetParent(window);
	ringIcon:SetSize(MARKER, MARKER);
	ringIcon:SetPosition(190, footerTop + 1);
	ringIcon:SetMouseVisible(false);
	ringIcon:SetBackground(RING_TEXTURE);
	local ringLabel = label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Weak, texts.target);
	ringLabel:SetPosition(220, footerTop + 5);
	ringLabel:SetSize(120, 18);
	window.ringLegend = ringLabel;

	-- Legend for the entrance square. It appears only while an entrance is on the
	-- map and only when the footer has the room; otherwise the note names it.
	local entranceIcon = Turbine.UI.Control();
	entranceIcon:SetParent(window);
	entranceIcon:SetSize(MARKER, MARKER);
	entranceIcon:SetPosition(346, footerTop + 1);
	entranceIcon:SetMouseVisible(false);
	entranceIcon:SetVisible(false);
	local legendEdge = solid(entranceIcon, Theme.EdgeDark);
	legendEdge:SetPosition(math.floor((MARKER - ENTRANCE_BOX) / 2), math.floor((MARKER - ENTRANCE_BOX) / 2));
	legendEdge:SetSize(ENTRANCE_BOX, ENTRANCE_BOX);
	local legendFill = solid(legendEdge, Theme.Gold);
	legendFill:SetPosition(ENTRANCE_EDGE, ENTRANCE_EDGE);
	legendFill:SetSize(ENTRANCE_SIZE, ENTRANCE_SIZE);
	local entranceLabel = label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Weak, "");
	entranceLabel:SetPosition(376, footerTop + 5);
	entranceLabel:SetSize(130, 18);
	entranceLabel:SetVisible(false);
	window.entranceLegend = entranceLabel;
	window.entranceIcon = entranceIcon;

	local note = label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Gold, "");
	note:SetPosition(10, footerTop + 26);
	note:SetSize(math.max(120, mapW - 170), 18);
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
			math.min(math.max(2, group.sx + 18), math.max(2, mapW - 156)),
			math.min(math.max(2, group.sy - 10), math.max(2, mapH - (rows * 18 + 10))));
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
	local function drawMarkers()
		closeStack();
		if window.layer then window.layer:SetVisible(false); end
		local layer = Turbine.UI.Control();
		layer:SetParent(canvas);
		layer:SetPosition(0, 0);
		layer:SetSize(mapW, mapH);
		layer:SetMouseVisible(false);
		window.layer = layer;
		window.markerList = {};
		Map.markerList = window.markerList;
		local stats = { markers = 0, stacks = 0, hidden = 0, objectives = 0,
			other = other, giver = giver ~= nil, entrances = 0 };
		window.stats = stats;

		local groups, order = {}, {};
		local function add(point, kind, step)
			local sx = math.max(0, math.min(mapW, math.floor(point.x * scale + 0.5)));
			local sy = math.max(0, math.min(mapH, math.floor(point.y * scale + 0.5)));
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
		if giver ~= nil then add(giver, "giver"); end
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
				local marker = Turbine.UI.Control();
				marker:SetParent(layer);
				marker:SetMouseVisible(true);
				marker:SetSize(MARKER, MARKER);
				-- An entrance is a square, not a ring: it must never read as a
				-- target. It carries its own edge and fill and needs no texture.
				if not door then marker:SetBackground(RING_TEXTURE); end
				-- A control paints its own surface behind the texture, and its
				-- transparent corners then show as a dark square. The colour is
				-- explicitly transparent (r, g, b, a: alpha last). Without a loaded
				-- ring there is nothing to draw, so the marker stays hidden.
				marker:SetBackColor(Turbine.UI.Color(0, 0, 0, 0));
				if not door and not ringLoaded(marker) then
					marker:SetVisible(false);
					stats.hidden = stats.hidden + 1;
				else
					marker:SetPosition(math.max(0, math.min(mapW - MARKER, group.sx - MARKER / 2)),
						math.max(0, math.min(mapH - MARKER, group.sy - MARKER / 2)));
					local entry = { control = marker, items = group.items, count = #group.items,
						x = group.sx, y = group.sy };
					local step = group.items[1].step;
					if #group.items == 1 and group.items[1].kind == "giver" then
						-- Ring plus a filled dot in the status colour.
						local dot = solid(marker, DOT_COLOUR[state] or Theme.Gold);
						dot:SetPosition(math.floor((MARKER - GIVER_DOT) / 2), math.floor((MARKER - GIVER_DOT) / 2));
						dot:SetSize(GIVER_DOT, GIVER_DOT);
						entry.kind = "giver";
						entry.state = state;
						entry.dot = dot;
						if group.items[1].entrance then entry.entrance = true; end
					elseif door then
						-- A room's door: a 16 px light square with a 2 px dark edge,
						-- no step number. The marker names the entrance, never the
						-- target inside.
						local box = solid(marker, Theme.EdgeDark);
						box:SetPosition(math.floor((MARKER - ENTRANCE_BOX) / 2),
							math.floor((MARKER - ENTRANCE_BOX) / 2));
						box:SetSize(ENTRANCE_BOX, ENTRANCE_BOX);
						local square = solid(box, DOT_COLOUR[state] or Theme.Gold);
						square:SetPosition(ENTRANCE_EDGE, ENTRANCE_EDGE);
						square:SetSize(ENTRANCE_SIZE, ENTRANCE_SIZE);
						entry.kind = "entrance";
						entry.entrance = true;
						entry.step = step;
						entry.square = square;
						entry.edge = box;
						marker.MouseClick = function() jump(step); end;
					else
						local caption = #group.items > 1 and tostring(#group.items) or tostring(step);
						local number = label(marker, Turbine.UI.Lotro.Font.Verdana12,
							Theme.Background, caption);
						number:SetPosition(0, 0);
						number:SetSize(MARKER, MARKER);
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

		local notes = {};
		local entranceText = "";
		if stats.entrances > 0 then
			entranceText = string.format(stats.entrances == 1 and texts.entranceLine or texts.entranceLines,
				stats.entrances);
			notes[#notes + 1] = texts.entrance;
		end
		-- The entrance has its own legend entry while the footer has the room; on
		-- a narrow map the note names the count instead of running under the switch.
		local legendRoom = width - 156 >= 500;
		if window.entranceLegend ~= nil then
			local show = entranceText ~= "" and legendRoom;
			window.entranceLegend:SetText(show and entranceText or "");
			window.entranceLegend:SetVisible(show);
			if window.entranceIcon ~= nil then window.entranceIcon:SetVisible(show); end
			if not show and entranceText ~= "" then table.insert(notes, 1, entranceText); end
		elseif entranceText ~= "" then
			table.insert(notes, 1, entranceText);
		end
		if stats.hidden > 0 then notes[#notes + 1] = string.format(texts.more, stats.hidden); end
		if stats.other > 0 then notes[#notes + 1] = string.format(texts.other, stats.other); end
		if giver == nil then notes[#notes + 1] = texts.nogiver; end
		note:SetText(table.concat(notes, "  ·  "));
		note:SetForeColor((stats.hidden > 0 or stats.entrances > 0) and Theme.Gold or Theme.Weak);
		-- The legend says what is actually on the map.
		if window.giverLegend ~= nil then
			window.giverLegend:SetText(string.format(texts.giverLine, stats.giver and 1 or 0));
		end
		if window.ringLegend ~= nil then
			window.ringLegend:SetText(string.format(texts.targetLine, stats.objectives));
		end
	end

	--- The single switch. A caller (the detail pane) can hand the same state in
	--- through Map.SetObjectives; an unchanged value redraws nothing.
	local function applyObjectives(show)
		show = show == true;
		if window.objectives == show then return false; end
		window.objectives = show;
		showObjectives = show;
		toggle:SetActive(show);
		if not show and giver == nil then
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
