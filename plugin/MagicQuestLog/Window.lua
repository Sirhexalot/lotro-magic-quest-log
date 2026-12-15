import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Class";
import "MagicQuestLog.Model";
import "MagicQuestLog.Strings";
import "MagicQuestLog.Settings";
import "MagicQuestLog.Theme";
import "MagicQuestLog.Texture";
import "MagicQuestLog.Frame";
import "MagicQuestLog.Tooltip";

MagicQuestLog = MagicQuestLog or {};

local Model = MagicQuestLog.Model;

-- Icons come from Lucide and are shipped as Targa textures (see
-- MagicQuestLog/icon-sources/NOTICE and tools/build_icons.py). The client paints
-- no SVG, so every icon is a small texture loaded by plugin-relative path.
local ICONS = {
	start = "MagicQuestLog/Resources/start.tga",
	quests = "MagicQuestLog/Resources/quests.tga",
	deeds = "MagicQuestLog/Resources/deeds.tga",
	search = "MagicQuestLog/Resources/search.tga",
	clear = "MagicQuestLog/Resources/clear.tga",
	mappin = "MagicQuestLog/Resources/mappin.tga",
	done = "MagicQuestLog/Resources/done.tga",
	todo = "MagicQuestLog/Resources/todo.tga",
	donebig = "MagicQuestLog/Resources/donebig.tga",
	todobig = "MagicQuestLog/Resources/todobig.tga",
	closed = "MagicQuestLog/Resources/closed.tga",
	open = "MagicQuestLog/Resources/open.tga",
};
-- Each texture is rendered at exactly this size (see tools/build_icons.py); the
-- client resamples plugin textures poorly, so drawing a 24 px icon at 12 px shows.
local ICON_SIZE = { start = 24, quests = 18, deeds = 18, search = 16, clear = 14,
	mappin = 16, closed = 11, open = 11, todo = 12, done = 12, todobig = 18, donebig = 18 };
MagicQuestLog.Icons = ICONS;

-- One type scale for the whole window. Mixing sizes made the same word look
-- different in the toolbar, the list and the footer.
local FONT_TITLE = Turbine.UI.Lotro.Font.TrajanPro16;
local FONT_BODY = Turbine.UI.Lotro.Font.Verdana14;
local FONT_SMALL = Turbine.UI.Lotro.Font.Verdana12;

local function makeImage(parent, name)
	local resource = ICONS[name];
	local size = ICON_SIZE[name];
	assert(resource ~= nil and size ~= nil, "unknown icon: " .. tostring(name));
	local image = Turbine.UI.Control();
	image:SetParent(parent);
	image:SetSize(size, size);
	image:SetMouseVisible(false);
	MagicQuestLog.Texture.Paint(image, resource);
	return image;
end

local function makeStatusMark(parent, size)
	local pair = (size >= 18) and { "todobig", "donebig" } or { "todo", "done" };
	local mark = makeImage(parent, pair[1]);
	function mark:SetDone(done)
		self:SetBackground(ICONS[done == true and pair[2] or pair[1]]);
	end
	mark:SetDone(false);
	return mark;
end

--- A result row's state, told apart without a new texture: an empty ring (open),
--- the same ring with a small Running dot inside (started), a green tick (done).
local function makeRowStatus(parent)
	local mark = makeImage(parent, "todo");
	local dot = Turbine.UI.Control();
	dot:SetParent(mark);
	dot:SetBackColor(MagicQuestLog.Theme.Running);
	dot:SetMouseVisible(false);
	dot:SetSize(6, 6);
	dot:SetPosition(3, 3);
	dot:SetVisible(false);
	mark.dot = dot;
	function mark:SetState(state)
		if state == "done" or state == "implied" then
			self:SetBackground(ICONS.done);
			self.dot:SetVisible(false);
		elseif state == "running" then
			self:SetBackground(ICONS.todo);
			self.dot:SetVisible(true);
		else
			self:SetBackground(ICONS.todo);
			self.dot:SetVisible(false);
		end
		self.state = state;
	end
	mark:SetState("open");
	return mark;
end

local function makeLabel(parent, font, colour, text)
	local label = Turbine.UI.Label();
	label:SetParent(parent);
	label:SetFont(font);
	label:SetForeColor(colour);
	label:SetMouseVisible(false);
	label:SetText(text or "");
	return label;
end

local function Solid(parent, colour)
	local control = Turbine.UI.Control();
	control:SetParent(parent);
	control:SetBackColor(colour);
	control:SetMouseVisible(false);
	return control;
end

--- One separator line, used between sections instead of empty space.
local function rule(parent, colour)
	local line = Solid(parent, colour);
	line:SetHeight(1);
	return line;
end

-- The main window. Frame.lua draws the slate chrome; the standard client window
-- would paint its own silver frame and ignore the palette.
MagicQuestLog.Window = class(MagicQuestLog.Frame);
local Window = MagicQuestLog.Window;
local Theme = MagicQuestLog.Theme;
local FlatButton = MagicQuestLog.FlatButton;
local Tooltip = MagicQuestLog.Tooltip;

local MARGIN = 14;
-- The standard window paints a title bar above its client area; anything at y<30
-- ends up underneath it. Keep the whole header below that bar.
local TITLEBAR = 30;
local ROW = TITLEBAR + 6;
local FOOTER = 26;
local LINE = 20;
-- Character widths of the client's own fonts, only used when no ruler can
-- measure: TitanBar reads Verdana14 at 8 px and Verdana12 at 7 px per character
-- (main.lua). There is no value between them to guess with.
local BODY_CHAR_WIDTH, SMALL_CHAR_WIDTH = 8, 7;

-- Docked tabs on the left edge: tall enough to read, attached to the window.
local TAB_WIDTH = 150;
local TAB_HEIGHT = 34;

-- Deeds share the catalog, the tree and the filters since the structure fields
-- assign their areas. Kept as a switch so the tab can be hidden again without
-- touching the deed code.
local SHOW_DEEDS = true;

-- The four states the window shows. Requirements are a filter setting, not a state.
local STATUSES = { "open", "running", "done", "all" };
-- Entries are added in pages; the rest arrives on request instead of on startup.
local PAGE = 120;
-- The tree counter is a measured column, never a guess: the longest counter in
-- the current view decides its width, kept between 5 and 12 characters. 66 px
-- stays the floor so a four-digit n/total keeps its old room.
local COUNTER = 66;
local COUNTER_MIN_CHARS, COUNTER_MAX_CHARS = 5, 12;
-- Horizontal room a tree row must leave: the 12 px scroll bar and an 8 px edge.
-- The counter itself stops 8 px before the row end, the name 8 px before it.
local SCROLLBAR_WIDTH, ROW_INSET, COUNTER_GAP = 12, 8, 8;
-- A branch's expand arrow owns this strip at the row's left edge.
local MARKER_WIDTH = 18;

--- Characters, not bytes: a cut byte would break an umlaut in half.
local function textCharacters(text)
	return select(2, string.gsub(tostring(text or ""), "[^\128-\191]", ""));
end

--- Byte offset of every character, so a cut prefix never breaks an umlaut in
--- half. Shared by the one-line cut and the line-limited cut.
local function characterStarts(text)
	text = tostring(text or "");
	local starts, index = {}, 1;
	while index <= #text do
		starts[#starts + 1] = index;
		local byte = string.byte(text, index);
		index = index + ((byte >= 240 and 4) or (byte >= 224 and 3) or (byte >= 192 and 2) or 1);
	end
	return starts;
end

--- Docked tab: icon and label, no right edge so it reads as attached to the frame.
local function makeTab(parent, text, icon)
	local root = Turbine.UI.Control();
	root:SetParent(parent);
	root:SetSize(TAB_WIDTH, TAB_HEIGHT);
	root:SetMouseVisible(true);
	local fill = Solid(root, Theme.Surface);
	fill:SetSize(root:GetWidth(), TAB_HEIGHT);
	-- No light frame: the tab is set off from the plate and the window by two
	-- near-black seams only (Theme.EdgeDark), never Border or EdgeLight. The
	-- active tab carries its selection fill and the 3 px accent edge alone.
	local edges = { rule(root, Theme.EdgeDark), rule(root, Theme.EdgeDark) };
	edges[1]:SetPosition(0, TAB_HEIGHT - 1);
	edges[1]:SetSize(TAB_WIDTH, 1);
	edges[2]:SetPosition(TAB_WIDTH - 1, 0);
	edges[2]:SetSize(1, TAB_HEIGHT);
	local bar = Solid(root, Theme.Accent);
	bar:SetPosition(1, 3);
	bar:SetSize(3, TAB_HEIGHT - 6);
	bar:SetVisible(false);
	bar:SetZOrder(2);
	local image = makeImage(root, icon);
	image:SetPosition(11, math.floor((TAB_HEIGHT - ICON_SIZE[icon]) / 2));
	image:SetZOrder(3);
	local label = makeLabel(root, FONT_BODY, Theme.Weak, text);
	label:SetPosition(36, 0);
	label:SetSize(root:GetWidth() - 42, TAB_HEIGHT);
	label:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	label:SetZOrder(4);

	local tab = { root = root, fill = fill, bar = bar, label = label, image = image, edges = edges,
		active = false, hovered = false };
	local function paint()
		local active = tab.active == true;
		local hovered = tab.hovered == true;
		fill:SetBackColor(active and Theme.Selection or (hovered and Theme.SurfaceHigh or Theme.Surface));
		bar:SetVisible(active);
		label:SetForeColor(active and Theme.Accent or (hovered and Theme.Text or Theme.Weak));
	end
	root.MouseEnter = function() tab.hovered = true; paint(); end;
	root.MouseLeave = function() tab.hovered = false; paint(); end;
	root.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		if tab.Click then tab.Click(); end;
	end;
	function tab:SetActive(value)
		self.active = value == true;
		paint();
	end
	function tab:SetVisible(value)
		root:SetVisible(value ~= false);
	end
	function tab:IsVisible() return root:IsVisible(); end
	paint();
	return tab;
end

local Tabs = class(Turbine.UI.Window);
function Tabs:Constructor()
	Turbine.UI.Window.Constructor(self);
end

local SOURCE_SEGMENT = {
	de = { quests = "aufgabe", deeds = "tat" },
	en = { quests = "quest", deeds = "deed" },
	fr = { quests = "quete", deeds = "prouesse" },
};

--- The visible screen in pixels. A client that cannot answer yet (missing,
--- zero or an error) is no screen of no width: nil means "no limit", never 0.
function Window.ScreenSize()
	local display = Turbine.UI.Display;
	if display == nil or display.GetWidth == nil then return nil, nil; end;
	local okWidth, width = pcall(function() return display:GetWidth(); end);
	local okHeight, height = pcall(function() return display:GetHeight(); end);
	width = okWidth and tonumber(width) or nil;
	height = okHeight and tonumber(height) or nil;
	if width ~= nil and width <= 0 then width = nil; end;
	if height ~= nil and height <= 0 then height = nil; end;
	return width, height;
end

--- The widest window that still leaves the docked tabs on screen: the tabs hang
--- left of the frame, so the window starts at TAB_EDGE and must end before the
--- right edge. This is the room the detail column can count on.
function Window.ScreenWidthLimit()
	local screen = Window.ScreenSize();
	if screen == nil then return nil; end;
	local besideTabs = screen - (TAB_WIDTH + 4) - MARGIN;
	return math.max(320, math.min(besideTabs, screen - MARGIN));
end

--- Keep the whole window on screen: a size or position stored on a bigger
--- monitor must not cut the right-hand column at the screen edge.
function Window:FitToScreen()
	local screenW, screenH = Window.ScreenSize();
	if screenW == nil and screenH == nil then return false; end;
	local width, height = self:GetWidth(), self:GetHeight();
	if screenW ~= nil then width = math.min(width, Window.ScreenWidthLimit()); end;
	if screenH ~= nil then height = math.min(height, math.max(160, screenH - MARGIN * 2)); end;
	width = math.max(320, width);
	height = math.max(160, height);
	if width ~= self:GetWidth() or height ~= self:GetHeight() then
		self:SetSize(width, height);
	end
	local left = self:GetLeft();
	local top = self:GetTop();
	if screenW ~= nil then
		left = math.max(0, math.min(left, screenW - width));
		local minimum = rawget(self, "dragLimitLeft");
		if minimum ~= nil and screenW - width >= minimum then left = math.max(minimum, left); end
	end
	if screenH ~= nil then top = math.max(0, math.min(top, screenH - height)); end
	top = math.max(0, top);
	if left ~= self:GetLeft() or top ~= self:GetTop() then
		self:SetPosition(left, top);
	end
	return true;
end

function Window:Constructor(strings, catalogs)
	MagicQuestLog.Frame.Constructor(self, strings.title);
	self.strings = strings;
	self.catalogs = catalogs;
	self.kind = "quests";
	self.query = "";
	self.expanded = {};
	self.searchExpanded = {};
	self.rows = {};
	self.actions = {};
	self.resultActions = {};
	self.areaNodes = {};
	self.areaPath = false;
	self.visibleResults = PAGE;
	self.heights = {};
	self.rowCache = {};
	self.root = nil;
	self.highlightedTree = false;
	self.highlightedResult = false;
	self.building = false;
	self.context = {};
	self.completed = false;
	self.progressExact = false;
	self.running = false;
	self.level = false;
	self.record = false;
	self.showObjectives = false;
	self.stepTarget = nil;
	-- Real values: on a client class an unset field reads back as a method,
	-- which would look like a click already running.
	self.rowClicking = false;
	self.lastTreePath = false;
	self.lastTreeAt = -100;
	self.resultsKey = false;
	self.treeCacheKey = false;
	self.pendingWork = false;
	self.pendingWorkAt = 0;
	self.pendingQuery = false;
	self.pendingQueryAt = 0;
	self.pendingLevel = false;
	self.pendingLevelAt = 0;
	self.rulerWorks = "unknown";
	self.rulerSmallWorks = "unknown";
	self.lineHeight = "unknown";
	self.widths = {};
	self.detailStrings = {};
	self.rewardSlots = {};

	local stored = MagicQuestLog.Settings.Get();
	self.filter = stored.filter or "all";
	-- True while the middle pane shows all areas although none is chosen; the
	-- start hint is only for a fresh window.
	self.allAreas = false;
	self.minLevel = tonumber(stored.minLevel) or false;
	self.maxLevel = tonumber(stored.maxLevel) or false;
	self.questFilters = stored.questFilters or {};
	self.questTopics = stored.questTopics or {};
	self.deedFilters = stored.deedFilters or { types = {}, classes = {}, rewards = {} };
	if type(self.questTopics) ~= "table" then self.questTopics = {}; end
	if type(self.deedFilters.types) ~= "table" then self.deedFilters.types = {}; end
	if type(self.deedFilters.classes) ~= "table" then self.deedFilters.classes = {}; end
	if type(self.deedFilters.rewards) ~= "table" then self.deedFilters.rewards = {}; end

	self.font = FONT_TITLE;
	-- One scale only: the title font for the window and entry titles, Verdana14
	-- for rows, buttons and numbers, Verdana12 for secondary text. Section
	-- headings are body text, never a third size.
	self.sectionFont = FONT_BODY;
	self.body = FONT_BODY;
	self.small = FONT_SMALL;
	self.trim = Theme.Text;
	self.dim = Theme.Weak;
	self.accent = Theme.Accent;
	self.selectedBack = Theme.Selection;

	-- Rulers for text metrics. A label reports no text metrics, but a label bound
	-- to a scroll bar reports overflow: the horizontal bar is visible only while
	-- the text is wider than the label, the vertical bar only while it is taller.
	-- Garan's FontMetric proves the method (AltInventory, MoorMap, TerrainMap):
	-- one label per type size, both bars, and it works without a visible window
	-- (AltInventory/Main.lua measures with no parent at all). Nothing is estimated
	-- unless that turns out to be unavailable; the fields are strings so an unset
	-- value cannot look like a working ruler.
	local function makeRuler(font)
		local ruler = makeLabel(self, font, self.trim);
		ruler:SetMultiline(true);
		ruler:SetPosition(0, 0);
		ruler:SetSize(LINE, LINE);
		ruler:SetOpacity(0);
		local vbar = Turbine.UI.Lotro.ScrollBar();
		vbar:SetOrientation(Turbine.UI.Orientation.Vertical);
		vbar:SetParent(self);
		vbar:SetSize(12, LINE);
		vbar:SetPosition(0, 0);
		vbar:SetOpacity(0);
		ruler:SetVerticalScrollBar(vbar);
		local hbar = Turbine.UI.Lotro.ScrollBar();
		hbar:SetOrientation(Turbine.UI.Orientation.Horizontal);
		hbar:SetParent(self);
		hbar:SetSize(LINE, 12);
		hbar:SetPosition(0, 0);
		hbar:SetOpacity(0);
		ruler:SetHorizontalScrollBar(hbar);
		return ruler, vbar, hbar;
	end
	self.ruler, self.rulerBar, self.rulerHBar = makeRuler(self.body);
	self.rulerSmall, self.rulerSmallBar, self.rulerSmallHBar = makeRuler(self.small);

	-- The default window, never wider than the room beside the docked tabs. A
	-- window that ran past the screen edge used to cut the detail column.
	local width, height = 1080, 660;
	local screenW, screenH = Window.ScreenSize();
	if screenW ~= nil then width = math.min(width, Window.ScreenWidthLimit()); end
	if screenH ~= nil then height = math.min(height, math.max(160, screenH - MARGIN * 2)); end
	width = math.max(320, width);
	height = math.max(160, height);
	-- The docked tabs hang left of the window, so the window starts right of them
	-- whenever the screen is wide enough. On a screen too small for both, the
	-- window wins: it never runs past the right edge.
	self.dragLimitLeft = TAB_WIDTH + 4;
	local left = stored.windowLeft or (screenW ~= nil and math.floor((screenW - width) / 2) or 0);
	local top = stored.windowTop or (screenH ~= nil and math.floor((screenH - height) / 2) or 0);
	if screenW ~= nil then
		left = math.max(0, math.min(left, screenW - width));
		if screenW - width >= self.dragLimitLeft then left = math.max(self.dragLimitLeft, left); end
	end
	if screenH ~= nil then top = math.max(0, math.min(top, screenH - height)); end
	top = math.max(0, top);
	self:SetSize(width, height);
	self:SetPosition(left, top);
	self:SetOpacity(1);
	self:SetMouseVisible(true);
	self:SetVisible(stored.windowVisible);
	MagicQuestLog.Frame.Layout(self);

	-- Docked tabs: their own small window so they can sit outside the frame while
	-- still moving with it. Each visible tab is one tab high.
	local tabCount = SHOW_DEEDS and 2 or 1;
	self.tabs = Tabs();
	self.tabs:SetSize(TAB_WIDTH, TAB_HEIGHT * tabCount);
	self.tabs:SetMouseVisible(false);
	self.tabPlate = Solid(self.tabs, Theme.Background);
	self.tabPlate:SetSize(TAB_WIDTH, TAB_HEIGHT * tabCount);
	local plateEdge = Solid(self.tabPlate, Theme.EdgeDark);
	plateEdge:SetPosition(0, 0);
	plateEdge:SetSize(1, TAB_HEIGHT * tabCount);
	self.tabPlateEdge = plateEdge;
	self.tabQuest = makeTab(self.tabs, strings.quests, "quests");
	self.tabDeed = makeTab(self.tabs, strings.deeds, "deeds");
	self.tabQuest.root:SetPosition(0, 0);
	self.tabDeed.root:SetPosition(0, TAB_HEIGHT);
	self.kindQuest = self.tabQuest;
	self.kindDeed = self.tabDeed;
	self.kindQuestIcon = self.tabQuest.image;
	self.kindDeedIcon = self.tabDeed.image;
	self.tabQuest.Click = function() self:SetKind("quests"); end;
	self.tabDeed.Click = function()
		if SHOW_DEEDS then self:SetKind("deeds"); end
	end;
	if not SHOW_DEEDS then
		self.tabDeed:SetVisible(false);
		self.tabDeed.root:SetMouseVisible(false);
	end
	self:SyncTabs();

	-- Header: one surface for the search row, the filter row and the chips row.
	self.toolbarSurface = Solid(self, Theme.Surface);
	self.toolbarEdge = rule(self, Theme.Border);

	self.searchIcon = makeImage(self, "search");
	self.searchLabel = makeLabel(self, self.body, self.dim, strings.search);

	self.searchBox = Turbine.UI.Lotro.TextBox();
	self.searchBox:SetParent(self);
	self.searchBox:SetFont(self.body);
	self.searchBox:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	self.searchBox:SetMultiline(false);
	self.searchBox:SetMouseVisible(true);
	self.searchBox.TextChanged = function()
		local text = self.searchBox:GetText();
		if text == self.query then
			self.pendingQuery = false;
			return;
		end
		self.pendingQuery = text;
		self.pendingQueryAt = Turbine.Engine.GetGameTime();
		self:SetWantsUpdates(true);
	end

	self.clearButton = FlatButton(strings.clear);
	self.clearButton:SetParent(self);
	self.clearButton:SetSize(80, 24);
	self.clearButton:SetFont(self.body);
	self.clearButton.Click = function()
		self.pendingQuery = false;
		self.searchBox:SetText("");
		self:Search("");
	end
	self.clearIcon = makeImage(self, "clear");

	-- Character switch in the 26 px header row, shown only when more than one
	-- character is known. The click opens a small list of names.
	self.characterButton = FlatButton(strings.character or "Character");
	self.characterButton:SetParent(self);
	self.characterButton:SetSize(140, 26);
	self.characterButton:SetFont(self.small);
	self.characterButton:SetVisible(false);
	self.characterButton.Click = function() self:ToggleCharacterList(); end;
	self.characterNames = {};
	self.characterCount = 0;
	self.characterName = false;

	-- Quick states: one click, no dialog, count on the button. They form one
	-- compact segmented group and switch to short labels on a narrow window.
	self.filterButtons = {};
	self.statusCompact = false;
	for _, name in ipairs(STATUSES) do
		local button = FlatButton(strings["filter" .. name]);
		button:SetParent(self);
		button:SetSize(120, 26);
		button:SetFont(self.small);
		button.statusCount = nil;
		button.statusKnown = name == "all" or name == "running";
		button.Click = function() self:SetFilter(name); end;
		self.filterButtons[name] = button;
	end

	-- Level band, typed; it applies when the fields are left or after a pause.
	-- In the header it reads "Stufe [ ]–[ ]" without the from/to words.
	self.levelLabel = makeLabel(self, self.small, self.dim, strings.filterlevel);
	self.levelOpen = makeLabel(self, self.small, self.dim, "[");
	self.levelSep = makeLabel(self, self.small, self.dim, "]–[");
	self.levelClose = makeLabel(self, self.small, self.dim, "]");
	self.levelFrom = Turbine.UI.Lotro.TextBox();
	self.levelTo = Turbine.UI.Lotro.TextBox();
	for _, field in ipairs({ self.levelFrom, self.levelTo }) do
		field:SetParent(self);
		field:SetFont(self.body);
		field:SetMultiline(false);
		field.TextChanged = function()
			if self.syncingLevel then return; end
			self.pendingLevel = true;
			self.pendingLevelAt = Turbine.Engine.GetGameTime();
			self:SetWantsUpdates(true);
		end;
		field.KeyDown = function(_, args)
			local action = Turbine.UI.Lotro.Action;
			if args and action and args.Action ~= nil
				and (args.Action == action.EnterKey or args.Action == action.Enter) then
				self.pendingLevel = false;
				self:ApplyLevel(self.levelFrom:GetText(), self.levelTo:GetText());
			end
		end;
	end
	-- The one filter opener in the header. The dialog holds every narrowing
	-- filter (including topics, deed types and classes); its label names how
	-- many dialog-controlled filters are active.
	self.questFilterButton = FlatButton(strings.questfilter);
	self.questFilterButton:SetParent(self);
	self.questFilterButton:SetSize(96, 26);
	self.questFilterButton:SetFont(self.body);
	self.questFilterButton.Click = function() self:OpenQuestFilter(); end;

	-- Active filters, one row with its own surface and a label, so a chip never
	-- hangs in the air between the header and the list.
	self.chipSurface = Solid(self, Theme.Inset);
	self.chipSurface:SetVisible(false);
	self.chipLabel = makeLabel(self, self.body, self.dim, strings.activefilters);
	self.chipLabel:SetVisible(false);
	self.chipButtons = {};
	-- Status, level band, group boxes, properties and the deed facets share one
	-- row; the chips wrap, so every narrowing filter can be removed on its own.
	for index = 1, 32 do
		local chip = FlatButton("");
		chip:SetParent(self);
		chip:SetSize(120, 24);
		chip:SetFont(self.body);
		chip:SetVisible(false);
		self.chipButtons[index] = chip;
	end

	-- Area tree. Its rows carry a progress bar, never the status of one entry.
	self.tree = Turbine.UI.ListBox();
	self.tree:SetParent(self);
	self.tree:SetBackColor(Theme.Inset);
	self.tree:SetMouseVisible(true);
	self.treeScroll = Turbine.UI.Lotro.ScrollBar();
	self.treeScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.treeScroll:SetParent(self.tree);
	self.treeScroll:SetBackColor(Theme.Inset);
	self.treeScroll:SetWidth(12);
	self.tree:SetVerticalScrollBar(self.treeScroll);
	self.treeEdge = {};
	for index = 1, 4 do
		local line = Solid(self, Theme.EdgeDark);
		self.treeEdge[index] = line;
	end
	-- A click into the free space below the last branch means "all areas"; the
	-- spacer is sized in Layout and stays invisible while the rows fill the tree.
	self.treeSpacer = Turbine.UI.Control();
	self.treeSpacer:SetParent(self);
	self.treeSpacer:SetMouseVisible(true);
	self.treeSpacer:SetZOrder(50);
	self.treeSpacer.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		self:ShowAllAreas();
	end
	-- The tree's foot: expand or collapse every branch without losing the area.
	self.treeBar = Solid(self, Theme.Surface);
	self.treeBarEdge = rule(self, Theme.EdgeDark);
	self.expandAll = FlatButton(strings.expandall);
	self.collapseAll = FlatButton(strings.collapseall);
	for _, button in ipairs({ self.expandAll, self.collapseAll }) do
		button:SetParent(self);
		button:SetSize(120, 24);
		button:SetFont(self.small);
	end
	self.expandAll.Click = function() self:ExpandAll(); end;
	self.collapseAll.Click = function() self:CollapseAll(); end;
	self.tree.SelectedIndexChanged = function()
		-- The click itself already ran the row action; the selection event that
		-- follows it must not run the same action a second time.
		if self.building or self.rowClicking then return; end
		local index = self.tree:GetSelectedIndex();
		self.tree:SetSelectedIndex(0);
		if index == nil or index == 0 then return; end
		local action = self.actions[index];
		if action ~= nil then action(); end
	end

	-- Entries of the selected area, or the search hits.
	self.resultsHeading = makeLabel(self, self.sectionFont or self.body, self.trim);
	self.results = Turbine.UI.ListBox();
	self.results:SetParent(self);
	self.results:SetBackColor(Theme.Surface);
	self.results:SetMouseVisible(true);
	self.resultsScroll = Turbine.UI.Lotro.ScrollBar();
	self.resultsScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.resultsScroll:SetParent(self.results);
	self.resultsScroll:SetWidth(12);
	self.results:SetVerticalScrollBar(self.resultsScroll);
	self.results.SelectedIndexChanged = function()
		if self.building then return; end
		local index = self.results:GetSelectedIndex();
		self.results:SetSelectedIndex(0);
		if index == nil or index == 0 then return; end
		local action = self.resultActions[index];
		if action ~= nil then action(); end
	end
	self.emptyLabel = makeLabel(self, self.body, self.dim);
	self.emptyLabel:SetMultiline(true);
	self.emptyReset = FlatButton(strings.clearfilters);
	self.emptyReset:SetParent(self);
	self.emptyReset:SetSize(180, 26);
	self.emptyReset:SetFont(self.body);
	self.emptyReset:SetVisible(false);
	self.emptyReset.Click = function() self:ClearFilters(); end;
	-- Second way out of an empty area: drop the area choice and list the hits
	-- across all areas, without a jump that would lose the selection silently.
	self.emptyAllAreas = FlatButton(strings.hitsallareas);
	self.emptyAllAreas:SetParent(self);
	self.emptyAllAreas:SetSize(220, 26);
	self.emptyAllAreas:SetFont(self.body);
	self.emptyAllAreas:SetVisible(false);
	self.emptyAllAreas.Click = function() self:ShowAllAreas(); end;

	-- Detail pane: fixed title and meta line, then a scrollable list of blocks.
	self.detailSurface = Solid(self, Theme.Surface);
	self.detailSurface:SetMouseVisible(false);
	-- Opaque header: a long title and the meta line never let the list show
	-- through, and the list starts below them.
	self.detailHeader = Solid(self, Theme.Surface);
	self.detailHeader:SetMouseVisible(false);
	self.detailTitle = makeLabel(self, self.font, self.trim);
	self.detailTitle:SetSelectable(true);
	self.detailTitle:SetMultiline(true);
	self.detailTitle:SetMouseVisible(true);
	self.detailTitleFull = false;
	self.detailTitleTruncated = false;
	-- A title cut to two lines names its full text on hover.
	self.detailTitle.MouseEnter = function()
		if self.detailTitleTruncated and self.detailTitleFull ~= nil then
			Tooltip:Show(self.detailTitle, { name = self.detailTitleFull }, self.strings);
		end
	end;
	self.detailTitle.MouseLeave = function() Tooltip:Hide(self.detailTitle); end;
	self.detailMeta = makeLabel(self, self.small, self.dim);
	self.detailStatus = makeStatusMark(self, 12);
	self.detailStatus:SetVisible(false);
	self.detailStatusText = makeLabel(self, self.small, self.dim);
	self.detailStatusText:SetVisible(false);
	self.detailList = Turbine.UI.ListBox();
	self.detailList:SetParent(self);
	self.detailList:SetBackColor(Theme.Surface);
	self.detailList:SetMouseVisible(true);
	self.detailScroll = Turbine.UI.Lotro.ScrollBar();
	self.detailScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.detailScroll:SetParent(self.detailList);
	self.detailScroll:SetWidth(12);
	self.detailList:SetVerticalScrollBar(self.detailScroll);

	-- Map row: one real button in the "who and where" block, no quickslot. It
	-- appears only for a proven position (Map.Available) and opens the plugin's
	-- own map window; its coordinate line names the position it will show. The
	-- button stays one line and the coordinate gets its own line below it, so
	-- neither runs into the other or past the pane's edge.
	self.mapRow = Turbine.UI.Control();
	self.mapRow:SetSize(200, 46);
	self.mapRow:SetBackColor(Theme.SurfaceHigh);
	self.mapRow:SetMouseVisible(true);
	-- 16 px pin at the row's left edge, then the button.
	self.mapIcon = makeImage(self.mapRow, "mappin");
	self.mapIcon:SetPosition(0, 4);
	self.mapButton = FlatButton(strings.mapshow);
	self.mapButton:SetParent(self.mapRow);
	self.mapButton:SetSize(140, 24);
	self.mapButton:SetPosition(24, 0);
	self.mapButton:SetFont(self.body);
	-- One line, always: the row gives the button the room its words need.
	self.mapButton.label:SetMultiline(false);
	self.mapButton:SetVisible(false);
	self.mapButton.Click = function() self:ShowMap(); end;
	self.mapInfo = makeLabel(self.mapRow, self.small, self.dim);
	self.mapInfo:SetPosition(0, 28);
	self.mapInfo:SetSize(180, 18);
	self.mapInfo:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);

	-- Chain row: previous and next entry of the quest chain.
	self.chainRow = Turbine.UI.Control();
	self.chainRow:SetSize(200, 24);
	self.chainRow:SetBackColor(Theme.Surface);
	self.chainPrev = FlatButton(strings.before or "before");
	self.chainNext = FlatButton(strings.after or "next");
	for _, button in ipairs({ self.chainPrev, self.chainNext }) do
		button:SetParent(self.chainRow);
		button:SetSize(94, 22);
		button:SetFont(self.body);
		button:SetVisible(false);
	end
	self.chainPrev:SetPosition(0, 0);
	self.chainNext:SetPosition(100, 0);
	self.chainPrev.Click = function() self:JumpTo(self.chainPrevTarget); end;
	self.chainNext.Click = function() self:JumpTo(self.chainNextTarget); end;

	-- Catalogue address: one fixed line at the bottom of the pane, never scrolled.
	self.sourceLabel = makeLabel(self, self.small, Theme.Weak);
	self.sourceLabel:SetSelectable(true);
	self.sourceLabel:SetMultiline(false);
	self.sourceLabel:SetVisible(false);

	self.stepsButton = FlatButton(strings.showsteps);
	self.stepsButton:SetParent(self);
	self.stepsButton:SetSize(170, 26);
	self.stepsButton:SetFont(self.body);
	self.stepsButton.Click = function()
		-- One switch for both directions, shared with the map window.
		self:SetObjectives(not self.showObjectives);
	end
	self.stepsButton:SetVisible(false);

	self.rewardStrip = Turbine.UI.Control();
	self.rewardStrip:SetSize(200, 32);
	self.rewardStrip:SetBackColor(Theme.Surface);
	self.rewardStrip:SetMouseVisible(true);
	self.rewardStrip:SetVisible(false);

	self.busyLabel = makeLabel(self, self.body, self.trim, strings.loading);
	self.busyLabel:SetBackColor(Theme.Surface);
	self.busyLabel:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleCenter);
	self.busyLabel:SetVisible(false);

	-- Footer: three separate numbers, each labelled. Without the labels the
	-- catalogue count and the area count looked like a contradiction.
	self.areaLabel = makeLabel(self, self.small, self.dim);
	self.countLabel = makeLabel(self, self.small, self.trim);
	self.hitsLabel = makeLabel(self, self.small, self.dim);
	self.hitsLabel:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	-- What the catalog counts is not obvious from the number alone (repeatable
	-- and daily entries are in it, chronicles are not). A hover explains it
	-- without widening the footer; the label takes the mouse for that.
	self.countLabel:SetMouseVisible(true);
	self.countLabel.MouseEnter = function() Tooltip:ShowHint(self.countLabel, self.strings.cataloghint); end;
	self.countLabel.MouseLeave = function() Tooltip:HideHint(self.countLabel); end;

	self.Update = function()
		if self.pendingWork then
			if Turbine.Engine.GetGameTime() - self.pendingWorkAt < 0.06 then return; end
			local work = self.pendingWork;
			self.pendingWork = false;
			work();
			if not (self.pendingWork or self.pendingQuery or self.pendingLevel) then
				self.busyLabel:SetVisible(false);
				self:SetWantsUpdates(false);
			end
			return;
		end
		if self.pendingQuery then
			if Turbine.Engine.GetGameTime() - self.pendingQueryAt < 0.35 then return; end
			local text = self.pendingQuery;
			self.pendingQuery = false;
			self.busyLabel:SetVisible(true);
			self.pendingWork = function() self:Search(text); end;
			self.pendingWorkAt = Turbine.Engine.GetGameTime();
			return;
		end
		if self.pendingLevel then
			if Turbine.Engine.GetGameTime() - self.pendingLevelAt < 0.45 then return; end
			self.pendingLevel = false;
			self.busyLabel:SetVisible(true);
			self.pendingWork = function() self:ApplyLevel(self.levelFrom:GetText(), self.levelTo:GetText()); end;
			self.pendingWorkAt = Turbine.Engine.GetGameTime();
			return;
		end
		self:SetWantsUpdates(false);
	end

	self:Layout();
	self.SizeChanged = function()
		local currentWidth, currentHeight = self:GetWidth(), self:GetHeight();
		-- A minimum keeps the three panes readable, but it never overrides the
		-- screen: on a narrow display the window stays inside it.
		local limit = Window.ScreenWidthLimit();
		local maxWidth = limit or currentWidth;
		local screenH = select(2, Window.ScreenSize());
		local maxHeight = screenH ~= nil and math.max(320, screenH - MARGIN * 2) or currentHeight;
		currentWidth = math.max(math.min(900, maxWidth), math.min(currentWidth, maxWidth));
		currentHeight = math.max(math.min(560, maxHeight), math.min(currentHeight, maxHeight));
		if currentWidth ~= self:GetWidth() or currentHeight ~= self:GetHeight() then
			self:SetSize(currentWidth, currentHeight);
		end
		MagicQuestLog.Frame.Layout(self);
		self:Layout();
	end;
	self.PositionChanged = function()
		local settingsNow = MagicQuestLog.Settings.Get();
		settingsNow.windowLeft = self:GetLeft();
		settingsNow.windowTop = self:GetTop();
		MagicQuestLog.Settings.Save();
		self:SyncTabs();
	end;
	self.VisibleChanged = function()
		local settingsNow = MagicQuestLog.Settings.Get();
		settingsNow.windowVisible = self:IsVisible();
		MagicQuestLog.Settings.Save();
		self:SyncTabs();
		if not self:IsVisible() then
			Tooltip:Clear();
			local dialog = rawget(self, "questFilterWindow");
			if dialog then dialog:SetVisible(false); end
			local list = rawget(self, "characterListWindow");
			if list then list:SetVisible(false); end
		else
			-- The ruler may have failed while the window was hidden; ask it again.
			self:PrepareRuler();
			if not self.measuredVisible then
				self.measuredVisible = true;
				self.heights = {};
				self.rowCache = {};
				-- A stored position or size from another monitor is clamped before
				-- anything is measured, so the first look is already complete.
				self:FitToScreen();
				self:Rebuild();
			elseif self.stale then
				self.stale = false;
				self:Rebuild();
			end
		end
		if self:IsVisible() and self.Shown then self.Shown(); end
	end;
	self.measuredVisible = false;
	self.stale = false;

	self:SyncLevel();
	self:SyncTabs();
	self:ShowDetails(nil);
	self:BuildFilterWindow();
	-- The first list comes from SetProgress, once the character is known.
end

--- Keep the docked tabs beside the window, never off screen.
function Window:SyncTabs()
	local left, top = self:GetLeft(), self:GetTop();
	local tabCount = SHOW_DEEDS and 2 or 1;
	local height = TAB_HEIGHT * tabCount;
	self.tabs:SetSize(TAB_WIDTH, height);
	self.tabPlate:SetSize(TAB_WIDTH, height);
	self.tabPlateEdge:SetSize(1, height);
	self.tabs:SetPosition(math.max(0, left - TAB_WIDTH + 1), top + ROW - 6);
	self.tabs:SetVisible(self:IsVisible());
	self.tabQuest:SetActive(self.kind == "quests");
	self.tabDeed:SetActive(self.kind == "deeds");
	if SHOW_DEEDS then
		self.tabDeed:SetVisible(true);
		self.tabDeed.root:SetMouseVisible(true);
	else
		self.tabDeed:SetVisible(false);
		self.tabDeed.root:SetMouseVisible(false);
	end
end

-- ---------------------------------------------------------------- quick filters

function Window:LevelBounds(from, to)
	local low, high = tonumber(from), tonumber(to);
	low = low and low >= 1 and math.floor(low) or false;
	high = high and high >= 1 and math.floor(high) or false;
	if low and high and low > high then low, high = high, low; end
	return low, high;
end

function Window:SyncLevel()
	-- Writing the fields would otherwise trigger their own TextChanged handlers
	-- and schedule the same band again.
	self.syncingLevel = true;
	self.levelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
	self.levelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
	self.syncingLevel = false;
end

function Window:ApplyLevel(from, to)
	local low, high = self:LevelBounds(from, to);
	self.minLevel, self.maxLevel = low, high;
	local settings = MagicQuestLog.Settings.Get();
	settings.minLevel, settings.maxLevel = low or nil, high or nil;
	MagicQuestLog.Settings.Save();
	self:SyncLevel();
	self:SyncFilterDialogLevel();
	self:Rebuild(true);
	self:RefreshOpenFilterCounts();
end

--- Search is a literal name-part search and ignores case and accents. A single
--- character matches most of the catalog, so it counts as no search.
function Window:Search(text)
	text = tostring(text or "");
	local trimmed = string.gsub(text, "^%s+", "");
	trimmed = string.gsub(trimmed, "%s+$", "");
	local characters = select(2, string.gsub(trimmed, "[^\128-\191]", ""));
	text = characters >= 2 and trimmed or "";
	self.pendingQuery = false;
	if text == self.query then return; end
	self.query = text;
	-- A new search starts with collapsed matching branches.
	self.searchExpanded = {};
	self.visibleResults = PAGE;
	self:Rebuild();
	self:RefreshOpenFilterCounts();
end

--- Show the busy line before the frame ends, then run the heavy pass: a client that
--- is working for a second should say so instead of looking frozen.
function Window:RequestRebuild()
	if not self:IsVisible() then
		self.stale = true;
		return;
	end
	self:RefreshOpenFilterCounts();
	self.busyLabel:SetVisible(true);
	self.pendingWork = function() self:Rebuild(true); end;
	self.pendingWorkAt = Turbine.Engine.GetGameTime();
	self:SetWantsUpdates(true);
end

function Window:SetFilter(filter)
	if self.filter == filter then return; end
	self.filter = filter;
	local settingsNow = MagicQuestLog.Settings.Get();
	settingsNow.filter = filter;
	MagicQuestLog.Settings.Save();
	-- A status switch only picks another prepared list; no new catalog pass.
	-- The tree numbers and dimming follow the status, so they are redrawn.
	self.visibleResults = PAGE;
	self:RenderTree();
	self:RenderChips();
	self:RenderResults();
	self:RenderFooter();
	self:Layout();
	self:RefreshOpenFilterCounts();
end

function Window:SetKind(kind)
	if self.kind == kind then return; end
	self.kind = kind;
	self.areaPath = false;
	self.allAreas = false;
	local dialog = rawget(self, "questFilterWindow");
	if dialog then dialog:SetVisible(false); end
	if self.filter == "available" and kind ~= "quests" then self.filter = "all"; end
	self.expanded = {};
	self:UpdateFilterButton();
	self:ShowDetails(nil);
	self:SyncTabs();
	self:Rebuild(true);
end

function Window:Catalog()
	return (self.catalogs or {})[self.kind] or {};
end

-- ---------------------------------------------------------------------- rebuild

local function facetKey(filters)
	if filters == nil then return ""; end
	local keys = {};
	for key, value in pairs(filters) do if value == true then keys[#keys + 1] = tostring(key); end end
	table.sort(keys);
	return table.concat(keys, ",");
end

--- Resolve persisted old area keys (selection, expanded paths) through the
--- catalogue's area_aliases. Paths are rebuilt from the canonical key's parent
--- chain; key names are never split at a colon.
function Window:ResolveStateAliases()
	local structure = MagicQuestLog.Data and MagicQuestLog.Data.structure or {};
	local aliases = structure.aliases or {};
	if next(aliases) == nil then return; end
	local parents = structure.parents or {};
	local function canonical(key)
		local seen = 0;
		while type(key) == "string" and aliases[key] ~= nil and seen < 16 do
			key = aliases[key];
			seen = seen + 1;
		end
		return key;
	end
	local function canonicalPath(path)
		if type(path) ~= "string" then return path; end
		if string.sub(path, 1, 1) ~= "|" then
			local key = canonical(path);
			if key == path then return path; end
			return key;
		end
		local matchedOld = nil;
		for old in pairs(aliases) do
			if #path > #old and string.sub(path, -#old) == old
				and string.sub(path, #path - #old, #path - #old) == "/" then
				if matchedOld == nil or #old > #matchedOld then matchedOld = old; end
			end
		end
		if matchedOld == nil then return path; end
		local newKey = canonical(matchedOld);
		local zone = parents[newKey];
		local region = zone and parents[zone];
		if string.sub(newKey, 1, 5) == "area:" and zone ~= nil and region ~= nil then
			return "|0/" .. region .. "1/" .. zone .. "2/" .. newKey;
		end
		return string.sub(path, 1, #path - #matchedOld) .. newKey;
	end
	if type(self.areaPath) == "string" then
		self.areaPath = canonicalPath(self.areaPath);
	end
	for _, field in ipairs({ "expanded", "searchExpanded" }) do
		local current = self[field];
		if type(current) == "table" then
			local mapped, changed = {}, false;
			for path, value in pairs(current) do
				local resolved = canonicalPath(path);
				if resolved ~= path then changed = true; end
				mapped[resolved] = mapped[resolved] or value;
			end
			if changed then self[field] = mapped; end
		end
	end
end

function Window:Rebuild(force)
	-- A direct rebuild makes a queued one redundant; it must not run a second
	-- catalog pass after this one.
	self.pendingWork = false;
	self:ResolveStateAliases();
	local perf = MagicQuestLog.Perf;
	local started = perf.Now();
	perf.Frame("Rebuild");
	self.perfRulerCount, self.perfRulerSeconds = 0, 0;
	-- A ruler that failed while the window was hidden is asked again on a rebuild.
	self:PrepareRuler();
	if self:IsVisible() then self.measuredVisible = true; end
	local deedKey = "";
	if self.kind == "deeds" then
		deedKey = facetKey(self.deedFilters.types) .. "|" .. facetKey(self.deedFilters.classes)
			.. "|" .. facetKey(self.deedFilters.rewards);
	end
	local topicKey = self.kind == "quests" and facetKey(self.questTopics) or "";
	local key = self.kind .. "\1" .. tostring(self.query) .. "\1" .. (self.completed and "known" or "?")
		.. "\1" .. Model.ContextKey(self.context) .. "\1" .. tostring(self.level)
		.. "\1" .. tostring(self.running and "live" or "?")
		.. "\1" .. tostring(self.minLevel) .. "-" .. tostring(self.maxLevel)
		.. "\1" .. facetKey(self.questFilters) .. "\1" .. topicKey .. "\1" .. deedKey
		-- The available list is built only when that filter is on, so the cache
		-- key must say whether it is.
		.. "\1" .. tostring(self.filter == "available");
	if force or self.treeCacheKey ~= key or self.root == nil then
		local buildStarted = perf.Now();
		self.root = Model.Build(self:Catalog(), self.query, self.strings, self.completed or nil, self.context, {
			capture = true, navigation = true, level = self.level or nil, running = self.running or nil,
			minLevel = self.minLevel or nil, maxLevel = self.maxLevel or nil,
			kind = self.kind,
			questFilters = self.kind == "quests" and self.questFilters or nil,
			questTopics = self.kind == "quests" and self.questTopics or nil,
			deedFilters = self.kind == "deeds" and self.deedFilters or nil,
			available = self.filter == "available",
		});
		perf.Record("Model.Build", buildStarted);
		self.treeCacheKey = key;
		self.rowCache = {};
		self.resultsKey = false;
		-- The chosen area is kept: a filter that leaves it without hits must not
		-- quietly drop the selection. The tree draws it dimmed instead.
	end
	self:RenderChips();
	self:RenderTree();
	self:RenderResults();
	self:RenderFooter();
	self.busyLabel:SetVisible(false);
	self:Layout();
	perf.Record("Rebuild gesamt", started, " (" .. #self.rows .. " Zeilen)");
end

--- The tree depends on the catalog and the search, never on the status filter.
function Window:RenderTree()
	self.building = true;
	self.tree:ClearItems();
	self.rows = {};
	self.actions = {};
	self.areaNodes = {};
	self.highlightedTree = false;
	-- The counter column is measured from this view's counters, not from the
	-- widest counter ever seen; a new build starts the measurement again.
	self.treeCounterChars = 0;
	for _, child in ipairs(self.root.order) do self:AddNode(child, 0, "|"); end
	self.building = false;
end

--- Status buttons carry the number of hits a click would leave. The count does not
--- depend on the status itself, only on search, level and the dialog filters.
function Window:RenderStatusButtons(node)
	local hits = (node and node.hits) or {};
	for _, name in ipairs(STATUSES) do
		local button = self.filterButtons[name];
		local known = name == "all" or name == "running"
			or ((name == "open" or name == "done") and self.completed ~= false);
		local count = known and hits[name] or nil;
		button.statusCount = count;
		button.statusKnown = known;
		button:SetActive(name == self.filter);
		button:SetEnabled(known);
	end
	self:FormatStatusButtons();
end

--- Label of one status segment: long wording at 1080, short wording when the
--- window is narrow, with the hit count in the small font beside it.
function Window:StatusLabel(name, compact)
	local label;
	if compact then
		label = name == "all" and self.strings.filterall
			or self.strings["status" .. name] or self.strings["filter" .. name];
	else
		label = self.strings["filter" .. name];
	end
	return label or "";
end

function Window:FormatStatusButtons()
	local compact = self.statusCompact == true;
	for _, name in ipairs(STATUSES) do
		local button = self.filterButtons[name];
		local count = button.statusCount;
		local text = self:StatusLabel(name, compact)
			.. (count ~= nil and ((compact and " " or "  ") .. tostring(count)) or "");
		button:SetText(text);
		button:SetFont(self.small);
	end
end

function Window:RenderResults()
	local status = self:HitStatus();
	local searching = self.query ~= "";
	local node = self.areaPath and self.areaNodes[self.areaPath] or nil;
	local global = false;
	if searching then
		-- A branch chosen during the search keeps the search and shows its own
		-- hits; without one the whole catalogue's hits are listed.
		if node == nil then node, global = self.root, true; end
	elseif node == nil and (status ~= "all" or self:HasNarrowing() or self.allAreas) then
		-- No area picked: a status button or any other narrowing shows its list
		-- across all areas instead of doing nothing. The heading says so.
		node, global = self.root, true;
	end
	if node == nil then
		self.building = true;
		self.results:ClearItems();
		self.resultActions = {};
		self.highlightedResult = false;
		self.resultsHeading:SetText("");
		if self:HasNarrowing() then
			-- The filter leaves nothing anywhere: name it over the empty list
			-- instead of pretending the window has just been opened.
			self:EmptyHint(nil, status);
		else
			self.emptyLabel:SetText(self.strings.startguide);
			self.emptyLabel:SetVisible(true);
			self.emptyReset:SetVisible(false);
			self.emptyAllAreas:SetVisible(false);
		end
		self.shownResults = 0;
		self:RenderStatusButtons(nil);
		self.building = false;
		self:RenderFooter();
		return;
	end
	self:RenderStatusButtons(node);
	local list = (node.lists or {})[status] or (node.lists or {}).all or {};
	if searching then
		if global then
			self.resultsHeading:SetText(string.format("%s %s  ·  %d %s",
				self.strings.searchresults, self.query, #list, self.strings.results));
		else
			self.resultsHeading:SetText(string.format("%s %s  ·  %s  ·  %d %s",
				self.strings.searchresults, self.query, Model.CleanMarkup(node.name), #list, self.strings.results));
		end
	elseif global then
		-- Name what narrows the list, not only the status button; without any
		-- narrowing the heading is just "All areas".
		local summary = self:FilterSummary();
		self.resultsHeading:SetText(summary == ""
			and self.strings.allareas or (self.strings.allareas .. "  ·  " .. summary));
	else
		self.resultsHeading:SetText(Model.CleanMarkup(node.name));
	end
	-- Expanding or collapsing a branch must not rebuild the same list of rows:
	-- the key names everything the middle pane shows. A new area, status, search
	-- or page changes it; a click that only toggles a branch does not.
	local cacheKey = table.concat({ tostring(self.areaPath), self.query, status,
		tostring(self.visibleResults), tostring(global), tostring(#list) }, "\1");
	if self.resultsKey == cacheKey then return; end
	self.resultsKey = cacheKey;
	self.building = true;
	self.results:ClearItems();
	self.resultActions = {};
	self.highlightedResult = false;
	self.emptyLabel:SetVisible(false);
	if node.sorted == nil then node.sorted = {}; end
	local sorted = node.sorted[status];
	if sorted == nil then
		sorted = {};
		for _, record in ipairs(list) do sorted[#sorted + 1] = record; end
		if searching or global then
			table.sort(sorted, function(a, b)
				if a.sortKey == b.sortKey then return tostring(a.id) < tostring(b.id); end
				return a.sortKey < b.sortKey;
			end);
		else
			table.sort(sorted, function(a, b)
				if a.sectionKey ~= b.sectionKey then return a.sectionKey < b.sectionKey; end
				return a.sortKey < b.sortKey;
			end);
		end
		node.sorted[status] = sorted;
	end
	self.shownResults = #sorted;
	if #sorted == 0 then
		self:EmptyHint(node, status);
		self.shownResults = 0;
		self.building = false;
		self:RenderFooter();
		return;
	end
	self.emptyLabel:SetVisible(false);
	self.emptyReset:SetVisible(false);
	self.emptyAllAreas:SetVisible(false);
	local limited = math.min(#sorted, self.visibleResults);
	if searching then
		self:AddEntries(sorted, limited, "S" .. tostring(self.query), false);
	elseif global then
		self:AddEntries(sorted, limited, "G", false);
	else
		self:AddEntries(sorted, limited, "A" .. tostring(self.areaPath), true);
	end
	if limited < #sorted then
		local more = Turbine.UI.Control();
		more:SetParent(self.results);
		more:SetSize(200, 24);
		more:SetBackColor(Theme.Surface);
		more:SetMouseVisible(true);
		local label = makeLabel(more, self.small, self.accent, self.strings.moreresults);
		label:SetPosition(8, 0);
		label:SetSize(180, 24);
		more.label, more.text, more.status, more.marker = false, false, false, false;
		more.MouseClick = function()
			self.visibleResults = self.visibleResults + PAGE;
			self:RenderResults();
			self:Layout();
		end;
		self:AddResultRow(more, nil);
	elseif not searching then
		-- Nothing more to load: no stray row.
	end
	self.building = false;
	self:RenderFooter();
end

--- True when anything beyond the area selection narrows the list.
function Window:HasNarrowing()
	if self.query ~= "" or self.filter ~= "all" or self.minLevel or self.maxLevel then return true; end
	for key, flag in pairs(self.questFilters or {}) do
		local prefix = string.sub(key, 1, 4);
		-- Groups and properties narrow when ticked; the legacy type flags are an
		-- allowed list and narrow when unticked.
		if (string.sub(key, 1, 1) == "g" or string.sub(key, 1, 1) == "m") and flag == true then return true; end
		if prefix == "type" and flag ~= true then return true; end
	end
	for _, flag in pairs(self.questTopics or {}) do if flag == true then return true; end; end
	local deedFilters = self.deedFilters or {};
	for _, flag in pairs(deedFilters.types or {}) do if flag == true then return true; end; end
	for _, flag in pairs(deedFilters.classes or {}) do if flag == true then return true; end; end
	for _, flag in pairs(deedFilters.rewards or {}) do if flag == true then return true; end; end
	return false;
end

--- What narrows the view, in a few words for the empty line.
function Window:FilterSummary()
	local parts = {};
	if self.query ~= "" then
		parts[#parts + 1] = self.strings.searchresults .. " " .. self.query;
	end
	if self.minLevel or self.maxLevel then
		local low = self.minLevel and tostring(self.minLevel) or "…";
		local high = self.maxLevel and tostring(self.maxLevel) or "…";
		parts[#parts + 1] = self.strings.filterlevel .. " " .. low .. "–" .. high;
	end
	if self.filter ~= "all" then
		parts[#parts + 1] = self.strings["filter" .. tostring(self.filter)] or tostring(self.filter);
	end
	return table.concat(parts, "  ·  ");
end

--- The region with the most hits beside the chosen one: named as the next
--- chance, never used to jump there behind the player's back.
function Window:BestOtherArea(status)
	local bestName, bestHits = nil, 0;
	for _, child in ipairs((self.root and self.root.order) or {}) do
		local hits = (child.hits ~= nil and child.hits[status or self:HitStatus()]) or 0;
		if hits > bestHits then bestName, bestHits = child.name, hits; end
	end
	return bestName, bestHits;
end

--- The middle pane's empty line: which area has no hits, and the next chance.
--- The area choice is never dropped here; the two buttons below offer the way out.
function Window:EmptyHint(node, status)
	local narrowing = self:HasNarrowing();
	-- The root means the global list across all areas, not a chosen area.
	if node == self.root then node = nil; end
	local text = nil;
	if node ~= nil then
		text = string.format(self.strings.noareahits, node.name);
		local name, hits = self:BestOtherArea(status);
		if hits > 0 and name ~= nil then
			text = text .. "\n" .. string.format(self.strings.hitselsewhere, hits, name);
		end
	else
		local summary = self:FilterSummary();
		if summary == "" then summary = self.strings.questfiltertitle; end
		text = string.format(self.strings.nohitsfilter, summary);
	end
	self.emptyLabel:SetText(text);
	self.emptyLabel:SetVisible(true);
	self.emptyReset:SetVisible(self.query ~= "" or narrowing);
	self.emptyAllAreas:SetVisible(node ~= nil);
end

--- The status the tree counts against: the one the middle list shows.
function Window:HitStatus()
	local status = self.filter;
	if status == "available" and self.completed == false then status = "all"; end
	return status;
end

--- Remove the search, the level band, the status and every dialog facet.
function Window:ClearFilters()
	self.query = "";
	self.searchBox:SetText("");
	self.filter = "all";
	self.minLevel, self.maxLevel = false, false;
	for key in pairs(self.questFilters) do
		local prefix = string.sub(key, 1, 1);
		if prefix == "g" or prefix == "m" then self.questFilters[key] = false; end
		-- The type flags are an allowed list with every entry allowed by default.
		if string.sub(key, 1, 4) == "type" then self.questFilters[key] = true; end
	end
	self.questTopics = {};
	self.deedFilters = { types = {}, classes = {}, rewards = {} };
	local settingsNow = MagicQuestLog.Settings.Get();
	settingsNow.filter = "all";
	settingsNow.minLevel, settingsNow.maxLevel = nil, nil;
	settingsNow.questFilters = self.questFilters;
	settingsNow.questTopics = self.questTopics;
	settingsNow.deedFilters = self.deedFilters;
	MagicQuestLog.Settings.Save();
	self:UpdateFilterButton();
	self:SyncLevel();
	self:SyncFilterDialogLevel();
	self.treeCacheKey = false;
	self:Rebuild(true);
	self:RefreshOpenFilterCounts();
end

function Window:AddResultRow(control, action)
	self:Sizes(control, self.results);
	self.results:AddItem(control);
	self.resultActions[self.results:GetItemCount()] = action;
end

function Window:AddEntries(records, limit, prefix, sectioned)
	local current, key = nil, nil;
	local stripe = 0;
	for index = 1, limit do
		local record = records[index];
		if sectioned then
			local section = record.section or "";
			local sectionKey = prefix .. "#" .. section;
			local changed = section ~= current;
			if changed then
				current, key = section, sectionKey;
				-- Only a node that still has deeper path parts gets a section
				-- header; a plain group lists its entries without one.
				if section ~= "" then stripe = 0; end
			end
			if changed and section ~= "" then
				local counts = 0;
				for later = index, #records do
					if (records[later].section or "") ~= section then break; end
					counts = counts + 1;
				end
				-- Header: wrapping text gets the room beside a right-aligned count.
				-- The count is a fixed 30 px column, 4 px from the row end.
				local width = math.max(80, self.results:GetWidth() - 2 * ROW_INSET);
				local columns = self:Columns({ width = width, left = 2, counterWidth = 30, inset = 4, gap = 6 });
				local textWidth, numberWidth = columns.labelWidth, columns.counterWidth;
				local title = section ~= "" and section or self.strings.general;
				local height = math.max(26, self:RowHeight(title, textWidth));
				local header = Turbine.UI.Control();
				header:SetParent(self.results);
				header:SetSize(width, height);
				header:SetBackColor(Theme.Background);
				header:SetMouseVisible(false);
				local line = rule(header, Theme.Border);
				line:SetPosition(0, 0);
				line:SetSize(width, 1);
				local label = makeLabel(header, self.body, self.trim, title);
				label:SetMultiline(true);
				label:SetPosition(columns.labelLeft, 0);
				label:SetSize(textWidth, height);
				local count = makeLabel(header, self.small, self.dim, tostring(counts));
				count:SetMultiline(false);
				count:SetPosition(columns.counterLeft, 0);
				count:SetSize(numberWidth, LINE);
				count:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
				header.textLabel, header.number = label, count;
				header.label, header.text, header.status, header.marker = false, false, false, false;
				self:AddResultRow(header, nil);
			end
		end
		stripe = stripe + 1;
		self:AddEntry(record, records, limit, index, stripe);
	end
end

function Window:AddEntry(record, records, limit, index, stripe)
	local row = Turbine.UI.Control();
	-- Result rows are always new controls and the list box expects its items as
	-- children; the parent is set before AddItem, never during it.
	row:SetParent(self.results);
	-- Zebra stripes keep a wrapped name from melting into its neighbour; the
	-- section header starts the count again.
	row.baseBack = (stripe == nil or stripe % 2 == 1) and Theme.Inset or Theme.RowAlt;
	row:SetBackColor(row.baseBack);
	row:SetMouseVisible(true);
	if record.chronicle then
		-- A chronicle is a reading page, not a task: no status mark, so it can
		-- never look done or open. The name already says "Chronik".
		row.status = false;
		row.state = "chronicle";
	elseif self.completed and not record.sessionPlay and not record.excluded and not record.monsterPlay then
		local state = "open";
		if record.epicStation ~= nil or record.epicSide then
			if record.epicState == "done" then state = "done";
			elseif record.epicState == "implied" then state = "implied";
			elseif record.epicState == "running" then state = "running"; end
		else
			if self.completed[record.id] == true then state = "done";
			elseif self.running and self.running[record.id] ~= nil then state = "running"; end
		end
		local mark = makeRowStatus(row);
		mark:SetState(state);
		row.status = mark;
		row.state = state;
	else
		row.status = false;
		row.state = "unknown";
	end
	local label = makeLabel(row, self.body, self.trim);
	label:SetMultiline(true);
	-- Game text can carry markup the client label does not understand; it is
	-- removed here, so no "<rgb=…>" ever reaches the list.
	local name = Model.CleanMarkup(record.displayName or record.name);
	if self.query ~= "" then
		local path = record.p or {};
		local place = path[2] or path[1];
		if place ~= nil then name = name .. "   · " .. Model.Display(place.n, self.context, self.strings); end
	end
	if record.twin and record.g ~= nil then name = name .. "  –  " .. Model.CleanMarkup(record.g); end
	if self.completed and record.epicState == "implied" then
		name = name .. "   (" .. (self.strings.epicimplied or "completed by chain") .. ")";
	end
	if self.running and self.running[record.id] ~= nil
		and not (self.completed and (self.completed[record.id] or record.epicFulfilled)) then
		-- Still behind the name, never a column of its own; the word is plain text,
		-- the ring and its dot already carry the state.
		name = name .. "   (" .. self.strings.inprogress .. ")";
	end
	if record.chronicle then label:SetForeColor(self.dim)
	elseif record.sessionPlay then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.sessionplay .. ")";
	elseif record.monsterPlay then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.monsterplay .. ")";
	elseif record.excluded then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.alternative .. ")";
	elseif self.completed and record.epicState == "implied" then label:SetForeColor(Theme.Accent); end
	label:SetText(name);
	row.label, row.text = false, label;
	local level = makeLabel(row, self.small, self.dim, self.strings.level .. " " .. (Model.LevelText(record) or "–"));
	level:SetMultiline(false);
	level:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	-- A narrow list shows the name only; the level is in the detail pane.
	level:SetVisible(self.results:GetWidth() >= 260);
	row.level, row.marker = level, false;
	-- A dark edge under every entry, so two rows of the same stripe stay apart.
	row.separator = Solid(row, Theme.EdgeDark);
	row.separator:SetMouseVisible(false);
	row.edge = Solid(row, Theme.Accent);
	row.edge:SetMouseVisible(false);
	row.edge:SetVisible(false);
	self:Sizes(row, self.results);
	self.results:AddItem(row);
	local function select()
		if self.highlightedResult then
			self.highlightedResult:SetBackColor(self.highlightedResult.baseBack or Theme.Inset);
			if self.highlightedResult.edge then self.highlightedResult.edge:SetVisible(false); end
		end
		row:SetBackColor(self.selectedBack);
		if row.edge then row.edge:SetVisible(true); end
		self.highlightedResult = row;
		self:ShowDetails(record);
	end
	self.resultActions[self.results:GetItemCount()] = select;
	row.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		select();
	end;
end

--- Is this path the chosen area or one of its ancestors? A child path extends
--- its parent by the depth digit, so a prefix followed by a digit is a match.
function Window:KeepsPath(path)
	local area = self.areaPath;
	if not area then return false; end
	if area == path then return true; end
	if string.sub(area, 1, #path) ~= path then return false; end
	return string.match(string.sub(area, #path + 1, #path + 1), "^%d$") ~= nil;
end

--- A branch row: name left, finished/total right, bar underneath.
function Window:AddNode(node, depth, parentPath)
	local path = parentPath .. depth .. "/" .. tostring(node.key);
	local hasChildren = #node.order > 0;
	local searching = self.query ~= "";
	-- While anything narrows the list, branches without hits disappear (the
	-- filter/suche/stufe/status owns the visible tree). The chosen area and the
	-- path down to it always stay visible, so the window's state never goes
	-- away; the chosen empty branch stays dimmed.
	local narrowing = self:HasNarrowing();
	local hits = (node.hits ~= nil and node.hits[self:HitStatus()]) or 0;
	local keep = self:KeepsPath(path);
	if narrowing and hits == 0 and not keep then return; end
	local dimmed = narrowing and hits == 0;
	self.areaNodes[path] = node;
	-- An empty branch is collapsed; only a branch with content opens on a click.
	local open = false;
	if not dimmed then
		open = searching and (self.searchExpanded[path] == true)
			or (not searching and self.expanded[path] == true);
	end
	local row = self.rowCache[path];
	if row == nil then
		row = Turbine.UI.Control();
		row:SetParent(self.tree);
		row:SetBackColor(Theme.Inset);
		row:SetMouseVisible(true);
		row.depth = depth;
		row.path = path;
		if hasChildren then
			row.marker = makeImage(row, "closed");
		else
			row.marker = false;
		end
		local label = makeLabel(row, self.body, self.trim);
		label:SetMultiline(true);
		label:SetText(Model.CleanMarkup(node.name));
		row.label = label;
		row.status, row.text = false, false;
		local progress = node.progress or node;
		local count = makeLabel(row, self.small, Theme.Weak, Model.Counter(progress));
		count:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
		row.count = count;
		if progress.done ~= nil and (progress.total or 0) > 0 then
			row.node = progress;
			row.bar = Solid(row, Theme.Border);
			row.barFill = Solid(row.bar, Theme.Accent);
		end
		self.rowCache[path] = row;
	end
	-- While anything narrows the list (search, level, dialog facets or a status
	-- other than "all"), each branch names how many hits the click would leave,
	-- and the progress bar steps aside: never two numbers side by side.
	local progress = node.progress or node;
	local counter = Model.Counter(progress);
	if narrowing then counter = tostring(hits); end
	row.count:SetText(counter);
	row.count:SetMultiline(false);
	self.treeCounterChars = math.max(self.treeCounterChars or 0, textCharacters(counter));
	row.hitsAll = (node.hits ~= nil and node.hits.all) or 0;
	row.hits = hits;
	row.label:SetForeColor(dimmed and self.dim or self.trim);
	row.dimmed = dimmed;
	local bar = rawget(row, "bar");
	if bar ~= nil then bar:SetVisible(not narrowing); end
	row:SetBackColor(self.areaPath == path and self.selectedBack or Theme.Inset);
	if row.marker then row.marker:SetBackground(ICONS[open and "open" or "closed"]); end
	row.click = function()
		-- A row click reaches this through MouseClick and, in the client, again
		-- through the list box's selection. One click expands once, not twice.
		local now = Turbine.Engine.GetGameTime();
		if self.rowClicking then return; end;
		if self.lastTreePath == path and (now - (self.lastTreeAt or -100)) < 0.15 then return; end;
		self.rowClicking = true;
		self.lastTreePath, self.lastTreeAt = path, now;
		local started = MagicQuestLog.Perf.Now();
		local searching = self.query ~= "";
		self.areaPath = path;
		self.allAreas = false;
		self.visibleResults = PAGE;
		-- A click during a search filters the list to this branch and keeps the
		-- search alive; only the X clears it.
		if hasChildren then
			if searching then
				self.searchExpanded[path] = not open;
			else
				self.expanded[path] = not open;
			end
		end
		if self.highlightedTree then self.highlightedTree:SetBackColor(Theme.Inset); end
		row:SetBackColor(self.selectedBack);
		self.highlightedTree = row;
		if hasChildren then self:RenderTree(); end
		self:ShowArea(node);
		self:RenderResults();
		self:Layout();
		self:RefreshOpenFilterCounts();
		self.rowClicking = false;
		-- Time from the click to the drawn tree.
		MagicQuestLog.Perf.Record("Ast " .. (open and "zu" or "auf"), started,
			" (" .. tostring(#self.rows) .. " Zeilen)");
	end;
	row.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		row.click();
	end;
	self.tree:AddItem(row);
	self.actions[self.tree:GetItemCount()] = row.click;
	self.rows[#self.rows + 1] = { control = row, list = self.tree };
	self:Sizes(row, self.tree);
	-- An empty branch stays closed, but the way down to the chosen area is
	-- opened far enough that its dimmed row is actually visible.
	local descend = open or (keep and self.areaPath ~= path);
	if not descend then return; end
	for _, child in ipairs(node.order) do self:AddNode(child, depth + 1, path); end
end

--- The tree's scroll position, kept across a redraw of the same view.
local function treeScrollValue(self)
	local value = 0;
	pcall(function() value = self.treeScroll:GetValue() or 0; end);
	return value;
end
local function restoreTreeScroll(self, value)
	if value == nil or value <= 0 then return; end
	pcall(function() self.treeScroll:SetValue(value); end);
end

--- Every path that has children, all three levels, opened at once.
function Window:ExpandAll()
	local scroll = treeScrollValue(self);
	local function walk(node, depth, parentPath)
		local path = parentPath .. depth .. "/" .. tostring(node.key);
		if #node.order == 0 then return; end
		self.expanded[path] = true;
		for _, child in ipairs(node.order) do walk(child, depth + 1, path); end
	end
	for _, region in ipairs((self.root and self.root.order) or {}) do walk(region, 0, "|"); end
	self:RenderTree();
	self:RenderResults();
	self:RenderFooter();
	self:Layout();
	restoreTreeScroll(self, scroll);
end

--- Back to the start: no branch is open, the area choice and counters stay.
function Window:CollapseAll()
	local scroll = treeScrollValue(self);
	self.expanded = {};
	self.searchExpanded = {};
	self:RenderTree();
	self:RenderResults();
	self:RenderFooter();
	self:Layout();
	restoreTreeScroll(self, scroll);
end

--- Lift the area choice and list the current filter across all areas. Used by
--- the free space under the last branch and by the empty area's second action.
function Window:ShowAllAreas()
	self.areaPath = false;
	self.allAreas = true;
	self.visibleResults = PAGE;
	if self.highlightedTree then
		self.highlightedTree:SetBackColor(Theme.Inset);
		self.highlightedTree = false;
	end
	self:RenderResults();
	self:RenderFooter();
	self:ShowDetails(nil);
	self:Layout();
	self:RefreshOpenFilterCounts();
	return true;
end

function Window:RenderFooter()
	local node = self.areaPath and self.areaNodes[self.areaPath] or nil;
	if node ~= nil then
		self.areaLabel:SetText(self.strings.arealabel .. ": " .. Model.Counter(node.progress or node));
	else
		self.areaLabel:SetText(self.strings.nogeo);
	end
	self.countLabel:SetText(self:CountText());
	local shown = tonumber(self.shownResults) or 0;
	self.hitsLabel:SetText(self.strings.hitslabel .. ": " .. tostring(shown));
end

--- The middle footer number is always the whole catalog, never the filtered
--- set: a search or a level band must not look like a smaller catalog.
function Window:CountText()
	local root = self.root;
	if root == nil then
		return self.strings.catalog .. ": 0 " .. self.strings.results;
	end
	local total = root.catalogTotal or root.total or 0;
	local finished = self.completed and (root.catalogDone or root.done) or nil;
	if finished == nil then
		return self.strings.catalog .. ": " .. tostring(total) .. " " .. self.strings.results;
	end
	local label = self.progressExact and self.strings.finished or self.strings.finishedknown;
	return self.strings.catalog .. ": " .. tostring(finished) .. " / " .. tostring(total) .. " " .. label;
end

-- ---------------------------------------------------------------------- layout

function Window:Layout()
	local width, height = self:GetWidth(), self:GetHeight();
	self:UpdateFilterButton();
	-- One row height for the header: the search row and the filter row share
	-- 26 px, and every control of a row shares its top edge.
	local BAR_H = 26;
	local ROW_GAP = 8;
	local statusTop = ROW + BAR_H + ROW_GAP;
	local innerLeft, innerRight = MARGIN, width - MARGIN;
	local innerWidth = math.max(1, innerRight - innerLeft);
	-- Narrow windows use the short status words (Offen/Begonnen/Erledigt/Alle)
	-- so the status group, the level band and the one filter button stay on one
	-- line. Only an extremely narrow window falls back to a second row.
	local compact = width < 1010;
	self.statusCompact = compact;
	self:FormatStatusButtons();

	local filterWidth = math.max(96, 24 + self:TextWidth(self.questFilterButton:GetText(), "body"));
	local levelLabelText = self.strings.filterlevel;
	local levelLabelW = math.max(24, math.ceil(self:TextWidth(levelLabelText, "small")) + 2);
	local bracketW = math.max(6, math.ceil(self:TextWidth("[", "small")));
	local sepW = math.max(14, math.ceil(self:TextWidth("]–[", "small")));
	local fieldW = 42;
	local function levelWidthFor(field)
		return levelLabelW + 2 + bracketW + field + sepW + field + bracketW;
	end
	local function statusWidthsFor()
		local natural, minimum = {}, {};
		local total, minTotal = 0, 0;
		for _, name in ipairs(STATUSES) do
			local button = self.filterButtons[name];
			local textWidth = self:TextWidth(button:GetText(), "small");
			local width = math.max(56, math.ceil(textWidth) + 16);
			local minWidth = math.max(40, math.ceil(textWidth) + 10);
			natural[name], minimum[name] = width, minWidth;
			total = total + width;
			minTotal = minTotal + minWidth;
		end
		return natural, minimum, total, minTotal;
	end
	local statusNatural, statusMin, statusTotal, statusMinTotal = statusWidthsFor();
	local levelWidth = levelWidthFor(fieldW);
	local statusAvail = innerWidth - filterWidth - 8 - levelWidth - 8;
	if statusTotal > statusAvail and not compact then
		compact = true;
		self.statusCompact = true;
		self:FormatStatusButtons();
		statusNatural, statusMin, statusTotal, statusMinTotal = statusWidthsFor();
	end
	local wrap = false;
	if statusTotal > statusAvail then
		if statusAvail >= statusMinTotal then
			local extra = statusAvail - statusMinTotal;
			local naturalExtra = math.max(1, statusTotal - statusMinTotal);
			for _, name in ipairs(STATUSES) do
				local extraRoom = statusNatural[name] - statusMin[name];
				statusNatural[name] = statusMin[name] + math.floor(extra * extraRoom / naturalExtra);
			end
		else
			wrap = true;
		end
	end
	local headerBottom;
	local filterTop, levelTop, levelLeft;
	if not wrap then
		local left = innerLeft;
		for _, name in ipairs(STATUSES) do
			local button = self.filterButtons[name];
			button:SetSize(statusNatural[name], BAR_H);
			button:SetPosition(left, statusTop);
			left = left + statusNatural[name];
		end
		levelLeft = left + 8;
		levelTop = statusTop;
		self.questFilterButton:SetSize(filterWidth, BAR_H);
		self.questFilterButton:SetPosition(innerRight - filterWidth, statusTop);
		headerBottom = statusTop + BAR_H;
	else
		-- Only an extremely narrow window: statuses keep their own row, the level
		-- band and the filter button follow below without overlapping.
		local widths = {};
		local sum = 0;
		for _, name in ipairs(STATUSES) do
			widths[name] = statusNatural[name];
			sum = sum + statusNatural[name];
		end
		if sum > innerWidth then
			local scale = innerWidth / math.max(1, sum);
			for _, name in ipairs(STATUSES) do
				widths[name] = math.max(24, math.floor(statusMin[name] * scale));
			end
			local total = 0;
			for _, name in ipairs(STATUSES) do total = total + widths[name]; end
			while total > innerWidth do
				local widest, widestName = 0, nil;
				for _, name in ipairs(STATUSES) do
					if widths[name] > widest then widest, widestName = widths[name], name; end
				end
				widths[widestName] = widest - 1;
				total = total - 1;
			end
		end
		local left = innerLeft;
		for _, name in ipairs(STATUSES) do
			local button = self.filterButtons[name];
			button:SetSize(widths[name], BAR_H);
			button:SetPosition(left, statusTop);
			left = left + widths[name];
		end
		local secondTop = statusTop + BAR_H + 6;
		local availableLevel = innerWidth - 8 - filterWidth;
		local field = fieldW;
		if levelWidthFor(field) > availableLevel then
			field = math.max(20, math.floor((availableLevel - (levelLabelW + 2 + bracketW + sepW + bracketW)) / 2));
			field = math.min(fieldW, field);
		end
		local totalLevel = levelWidthFor(field);
		levelTop = secondTop;
		if totalLevel + 8 + filterWidth <= innerWidth then
			levelLeft = innerLeft;
			self.questFilterButton:SetPosition(innerRight - filterWidth, secondTop);
			headerBottom = secondTop + BAR_H;
		else
			levelLeft = innerLeft;
			local thirdTop = secondTop + BAR_H + 6;
			self.questFilterButton:SetPosition(innerRight - filterWidth, thirdTop);
			headerBottom = thirdTop + BAR_H;
		end
		fieldW = field;
	end
	-- Place the level band as "Stufe [ ]–[ ]", without the from/to words.
	local levelX = levelLeft;
	self.levelLabel:SetPosition(levelX, levelTop);
	self.levelLabel:SetSize(levelLabelW, BAR_H);
	levelX = levelX + levelLabelW + 2;
	self.levelOpen:SetPosition(levelX, levelTop);
	self.levelOpen:SetSize(bracketW, BAR_H);
	levelX = levelX + bracketW;
	self.levelFrom:SetPosition(levelX, levelTop + 1);
	self.levelFrom:SetSize(fieldW, BAR_H - 2);
	levelX = levelX + fieldW;
	self.levelSep:SetPosition(levelX, levelTop);
	self.levelSep:SetSize(sepW, BAR_H);
	levelX = levelX + sepW;
	self.levelTo:SetPosition(levelX, levelTop + 1);
	self.levelTo:SetSize(fieldW, BAR_H - 2);
	levelX = levelX + fieldW;
	self.levelClose:SetPosition(levelX, levelTop);
	self.levelClose:SetSize(bracketW, BAR_H);
	self.questFilterButton:SetSize(filterWidth, BAR_H);

	local chipsTop = headerBottom + 6;
	-- The chips wrap instead of running past the right edge; the body moves down
	-- by exactly the number of rows the row needs.
	local chipList = {};
	for _, chip in ipairs(self.chipButtons) do if chip:IsVisible() then chipList[#chipList + 1] = chip; end; end
	local chipStart = MARGIN + 60;
	local chipLimit = width - MARGIN;
	local chipRows, chipPlan = 0, {};
	if #chipList > 0 then
		chipRows = 1;
		local left = chipStart;
		for _, chip in ipairs(chipList) do
			-- The chip is as wide as its measured text plus 16 px, never wider than
			-- the row it stands on. The text already carries its own "×".
			local chipWidth = self:Columns({ text = chip:GetText(), font = "body", padding = 16 }).width;
			if left + chipWidth > chipLimit and left > chipStart then
				chipRows = chipRows + 1;
				left = chipStart;
			end
			chipWidth = math.min(chipWidth, math.max(40, chipLimit - left));
			chipPlan[#chipPlan + 1] = { control = chip, left = left, row = chipRows, width = chipWidth };
			left = left + chipWidth + 6;
		end
	end
	local chipBlock = chipRows > 0 and (chipRows * 26 + 2) or 0;
	local bodyTop = chipsTop + (chipRows > 0 and (chipBlock + 6) or 8);

self.toolbarSurface:SetPosition(2, ROW - 5);
	self.toolbarSurface:SetSize(width - 4, (bodyTop - ROW) + 3);
	self.toolbarEdge:SetPosition(2, bodyTop - 3);
	self.toolbarEdge:SetSize(width - 4, 1);

	self.searchIcon:SetPosition(MARGIN, ROW + math.floor((BAR_H - ICON_SIZE.search) / 2));
	self.searchLabel:SetPosition(MARGIN + 22, ROW);
	self.searchLabel:SetSize(190, BAR_H);
	self.searchLabel:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	local boxLeft = MARGIN + 216;
	local clearLeft = width - MARGIN - 80;
	self.clearButton:SetPosition(clearLeft, ROW);
	self.clearButton:SetSize(80, BAR_H);
	self.clearIcon:SetPosition(width - MARGIN - 72, ROW + math.floor((BAR_H - ICON_SIZE.clear) / 2));
	local boxRight = width - MARGIN - 88;
	-- The character switch sits between the search field and Clear, is fitted
	-- to its text and never overlaps either control. One character: hidden.
	if self.characterCount > 1 and self.characterName then
		local text = self:CharacterButtonText();
		local wanted = math.max(88, self:TextWidth(text, "small") + 24);
		local available = clearLeft - 16 - boxLeft - 80;
		local charWidth = math.floor(math.min(210, wanted, available));
		if charWidth >= 48 then
			local charLeft = clearLeft - 8 - charWidth;
			self.characterButton:SetSize(charWidth, BAR_H);
			self.characterButton:SetPosition(charLeft, ROW);
			self.characterButton:SetText(self:FitText(text, math.max(20, charWidth - 14), "small"));
			self.characterButton:SetVisible(true);
			boxRight = charLeft - 8;
		else
			self.characterButton:SetVisible(false);
		end
	else
		self.characterButton:SetVisible(false);
	end
	self.searchBox:SetPosition(boxLeft, ROW);
	self.searchBox:SetSize(math.max(80, boxRight - boxLeft), BAR_H);

	self.chipSurface:SetPosition(MARGIN, chipsTop);
	self.chipSurface:SetSize(width - MARGIN * 2, math.max(1, chipBlock));
	self.chipSurface:SetVisible(chipRows > 0);
	self.chipLabel:SetPosition(MARGIN + 8, chipsTop);
	self.chipLabel:SetSize(52, 26);
	self.chipLabel:SetVisible(chipRows > 0);
	for _, entry in ipairs(chipPlan) do
		entry.control:SetSize(entry.width, 24);
		entry.control:SetPosition(entry.left, chipsTop + (entry.row - 1) * 26 + 2);
	end

	local bodyHeight = math.max(140, height - bodyTop - FOOTER - MARGIN);
	local inner = width - MARGIN * 2;
	-- The three panes share the inner width. The tree and the list give way when
	-- the window is narrow; the detail pane keeps its readable minimum and, above
	-- all, always ends at the window's inner edge. Nothing is ever drawn outside
	-- the frame, whatever the screen size.
	local TREE_MIN, RESULTS_MIN, DETAIL_MIN = 170, 170, 220;
	local treeWidth = math.max(TREE_MIN, math.floor(inner * 0.29));
	local resultsWidth = math.max(RESULTS_MIN, math.floor(inner * 0.30));
	-- Below a 520 px inner width the three floors no longer fit; the panes then
	-- share the room proportionally instead of pushing the detail pane out.
	if inner < 520 then
		treeWidth = math.max(60, math.floor(inner * 0.30));
		resultsWidth = math.max(60, math.floor(inner * 0.30));
	end
	local detailWidth = inner - treeWidth - resultsWidth - MARGIN * 2;
	if detailWidth < DETAIL_MIN then
		local need = DETAIL_MIN - detailWidth;
		local take = math.min(need, math.max(0, resultsWidth - RESULTS_MIN));
		resultsWidth = resultsWidth - take;
		need = need - take;
		take = math.min(need, math.max(0, treeWidth - TREE_MIN));
		treeWidth = treeWidth - take;
	end
	local resultsLeft = MARGIN + treeWidth + MARGIN;
	local detailLeft = resultsLeft + resultsWidth + MARGIN;
	detailWidth = width - MARGIN - detailLeft;

	-- The tree gives 26 px to its foot bar; everything else keeps its place.
	local TREE_BAR = 26;
	local treeHeight = math.max(80, bodyHeight - TREE_BAR);
	self.treeHeight = treeHeight;
	self.tree:SetPosition(MARGIN, bodyTop);
	self.tree:SetSize(treeWidth, treeHeight);
	self.treeEdge[1]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[1]:SetSize(treeWidth + 2, 1);
	self.treeEdge[2]:SetPosition(MARGIN - 1, bodyTop + treeHeight); self.treeEdge[2]:SetSize(treeWidth + 2, 1);
	self.treeEdge[3]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[3]:SetSize(1, treeHeight + 1);
	self.treeEdge[4]:SetPosition(MARGIN + treeWidth, bodyTop - 1); self.treeEdge[4]:SetSize(1, treeHeight + 1);
	self.treeScroll:SetPosition(treeWidth - 13, 0);
	self.treeScroll:SetHeight(treeHeight - 2);
	self.treeBar:SetPosition(MARGIN, bodyTop + treeHeight);
	self.treeBar:SetSize(treeWidth, TREE_BAR);
	self.treeBarEdge:SetPosition(MARGIN, bodyTop + treeHeight - 1);
	self.treeBarEdge:SetSize(treeWidth, 1);
	local half = math.max(60, math.floor((treeWidth - 6) / 2));
	self.expandAll:SetPosition(MARGIN + 3, bodyTop + treeHeight + 1);
	self.expandAll:SetSize(half, 24);
	self.collapseAll:SetPosition(MARGIN + 3 + half + 2, bodyTop + treeHeight + 1);
	self.collapseAll:SetSize(math.max(60, treeWidth - 6 - half), 24);

	self.resultsHeading:SetPosition(resultsLeft, bodyTop - 2);
	self.resultsHeading:SetSize(resultsWidth, 24);
	self.results:SetPosition(resultsLeft, bodyTop + 24);
	self.results:SetSize(resultsWidth, math.max(60, bodyHeight - 24));
	self.resultsScroll:SetPosition(resultsWidth - 13, 0);
	self.resultsScroll:SetHeight(math.max(40, bodyHeight - 26));
	self.emptyLabel:SetPosition(resultsLeft + 8, bodyTop + 40);
	self.emptyLabel:SetSize(resultsWidth - 16, 46);
	self.emptyReset:SetPosition(resultsLeft + 8, bodyTop + 92);
	self.emptyReset:SetSize(math.min(220, resultsWidth - 16), 26);
	self.emptyAllAreas:SetPosition(resultsLeft + 8, bodyTop + 124);
	self.emptyAllAreas:SetSize(math.min(220, resultsWidth - 16), 26);

	self.detailSurface:SetPosition(detailLeft - 1, bodyTop);
	self.detailSurface:SetSize(detailWidth + 2, bodyHeight);
	-- Fixed detail header: 12 + title 44 (two lines of 22) + meta 20 + 12 = 88,
	-- also for a one-line title, so nothing jumps between records. Blocks scroll
	-- below it; the catalogue address is a fixed footer.
	local PAD_X, PAD_Y = 14, 12;
	local headerHeight, footerHeight = 88, 24;
	local textWidth = math.max(80, detailWidth - 40);
	self.detailHeaderHeight = headerHeight;
	self.detailHeader:SetPosition(detailLeft, bodyTop);
	self.detailHeader:SetSize(detailWidth, headerHeight);
	self.detailTitle:SetPosition(detailLeft + PAD_X, bodyTop + PAD_Y);
	self.detailTitle:SetSize(textWidth, 44);
	local metaTop = bodyTop + PAD_Y + 44;
	-- The status word owns a fixed 96 px column on the right, the dot sits at the
	-- edge, and the meta line takes the rest on one line: it is cut, never wrapped.
	local STATUS_WIDTH, STATUS_MARK, STATUS_GAP = 96, 12, 4;
	local textRight = detailLeft + PAD_X + textWidth;
	local metaWidth = math.max(40, textWidth - STATUS_WIDTH - STATUS_MARK - STATUS_GAP * 2);
	self.detailMeta:SetPosition(detailLeft + PAD_X, metaTop);
	self.detailMeta:SetSize(metaWidth, 20);
	self.detailMeta:SetMultiline(false);
	self.detailMeta:SetText(self:FitText(self.detailMetaFull or "", metaWidth, "small"));
	self.detailStatusText:SetPosition(textRight - STATUS_MARK - STATUS_GAP - STATUS_WIDTH, metaTop);
	self.detailStatusText:SetSize(STATUS_WIDTH, 20);
	self.detailStatusText:SetMultiline(false);
	self.detailStatusText:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	self.detailStatus:SetPosition(textRight - STATUS_MARK, metaTop + 4);
	self.detailList:SetPosition(detailLeft + PAD_X, bodyTop + headerHeight + 12);
	self.detailList:SetSize(math.max(80, detailWidth - PAD_X * 2),
		math.max(60, bodyHeight - headerHeight - 12 - footerHeight - 12));
	self.detailScroll:SetPosition(math.max(0, self.detailList:GetWidth() - 12), 0);
	self.detailScroll:SetHeight(self.detailList:GetHeight());
	self.sourceLabel:SetPosition(detailLeft + PAD_X, bodyTop + bodyHeight - footerHeight);
	self.sourceLabel:SetSize(math.max(80, detailWidth - 40), footerHeight);
	-- At most two lines of title; the full text stays in the tooltip.
	local fullTitle = self.detailTitleFull;
	if type(fullTitle) == "string" then
		local cut = self:FitLines(fullTitle, textWidth, 2);
		self.detailTitle:SetText(cut);
		self.detailTitleTruncated = cut ~= fullTitle;
	end
	local widthChanged = self.detailWidth ~= nil and self.detailWidth ~= detailWidth;
	self.detailWidth = detailWidth;

	self.areaLabel:SetPosition(MARGIN, height - FOOTER + 4);
	self.areaLabel:SetSize(math.floor(width * 0.26), 18);
	self.countLabel:SetPosition(MARGIN + math.floor(width * 0.27), height - FOOTER + 4);
	self.countLabel:SetSize(math.floor(width * 0.45), 18);
	self.hitsLabel:SetPosition(width - MARGIN - 200, height - FOOTER + 4);
	self.hitsLabel:SetSize(196, 18);

	self.busyLabel:SetPosition(resultsLeft + 6, bodyTop + math.floor((bodyHeight - 24) / 2));
	self.busyLabel:SetSize(resultsWidth - 12, 24);

	for _, row in ipairs(self.rows) do self:Sizes(row.control, row.list); end
	-- Free space below the last branch: one invisible control that means
	-- "all areas" when clicked. It never covers a row.
	local used = 0;
	for _, row in ipairs(self.rows) do used = used + (row.control:GetHeight() or 0); end
	local free = treeHeight - used;
	self.treeSpacer:SetPosition(MARGIN, bodyTop + used);
	self.treeSpacer:SetSize(math.max(1, treeWidth - 12), math.max(1, free));
	self.treeSpacer:SetVisible(free > 4);
	-- Detail blocks are measured against the pane width. A resized window rebuilds
	-- them, so no line keeps the old width and overlaps its neighbour.
	if widthChanged and not self.refreshingDetail then self:RefreshDetail(); end
end

--- Cut a one-line text to a pixel width with an ellipsis. The meta line never
--- wraps: a long property list would otherwise push into the status column.
--- The cut itself is measured, so a string of wide letters is cut earlier than
--- a string of narrow ones; the binary search keeps the number of ruler calls
--- small, and every prefix is cached like any other text.
function Window:FitText(text, width, which)
	text = tostring(text or "");
	width = math.max(1, tonumber(width) or 1);
	if text == "" then return text; end
	if self:TextWidth(text, which) <= width then return text; end
	local ellipsis = self:TextWidth("…", which);
	local limit = width - ellipsis;
	if limit <= 0 then return "…"; end
	-- Characters, not bytes: a cut byte would break an umlaut in half. The list
	-- holds the byte offset of every character, so a prefix can be cut cleanly.
	local starts = characterStarts(text);
	local function prefix(count)
		if count >= #starts then return text; end
		return string.sub(text, 1, starts[count + 1] - 1);
	end
	-- Largest character count whose prefix still fits beside the ellipsis.
	local low, high = 0, #starts;
	while low < high do
		local middle = math.floor((low + high + 1) / 2);
		if self:TextWidth(prefix(middle), which) <= limit then low = middle else high = middle - 1; end
	end
	if low == 0 then return "…"; end
	return prefix(low) .. "…";
end

--- Cut a wrapped text to at most `lines` lines at a width. The same measurement
--- as FitText decides how far the first lines reach, so the cut title really
--- ends inside two lines instead of at a guessed character count.
function Window:FitLines(text, width, lines)
	text = tostring(text or "");
	local maxHeight = math.max(1, math.floor(tonumber(lines) or 1)) * self:LineHeight();
	if self:RowHeight(text, width) <= maxHeight then return text; end
	-- Characters, not bytes: a cut byte would break an umlaut in half.
	local starts = characterStarts(text);
	local function prefix(count)
		if count >= #starts then return text; end
		return string.sub(text, 1, starts[count + 1] - 1);
	end
	local low, high = 0, #starts - 1;
	while low < high do
		local middle = math.floor((low + high + 1) / 2);
		if self:RowHeight(prefix(middle), width) <= maxHeight then low = middle else high = middle - 1; end
	end
	if low == 0 then return "…"; end
	return prefix(low) .. "…";
end

function Window:TextWidth(text, which)
	text = tostring(text or "");
	local font = (which == "small") and "small" or "body";
	local key = font .. "\1" .. text;
	local known = self.widths[key];
	if known ~= nil then return known; end
	local width = self:MeasureWidth(text, font);
	if width == nil then
		-- No ruler: the client's own font widths, character by character.
		width = textCharacters(text) * ((font == "small") and SMALL_CHAR_WIDTH or BODY_CHAR_WIDTH);
	end
	self.widths[key] = width;
	return width;
end

-- ------------------------------------------------------------- row measurement

--- The label and its two bars for one type size. The small ruler is a second
--- label because a label holds one font at a time.
function Window:Ruler(which)
	if which == "small" then return self.rulerSmall, self.rulerSmallBar, self.rulerSmallHBar; end
	return self.ruler, self.rulerBar, self.rulerHBar;
end

--- Forget what was measured without a ruler. A working ruler stays known: a
--- layout cannot stop working, so only a failed probe is asked again. The
--- visibility change and every rebuild call this, as the client may only lay
--- out labels once the window is on screen.
function Window:ResetRuler()
	self.rulerWorks = (self.rulerWorks == true) and true or "unknown";
	self.rulerSmallWorks = (self.rulerSmallWorks == true) and true or "unknown";
end

--- Probe both rulers before a build. Estimates cached while no ruler worked
--- are dropped the moment a ruler starts to work, never the other way round:
--- then a rebuild costs one label pass, not a fresh measurement of every row.
function Window:PrepareRuler()
	local bodyWas, smallWas = self.rulerWorks == true, self.rulerSmallWorks == true;
	self:ResetRuler();
	local body, small = self:RulerWorks("body"), self:RulerWorks("small");
	if (body and not bodyWas) or (small and not smallWas) then
		self.heights = {};
		self.widths = {};
		self.lineHeight = "unknown";
	end
end

--- Probe one ruler: a long text in a narrow, one-line label must show its
--- horizontal bar. A bar that never shows means the client does not lay this
--- label out, and the estimates take over. No visibility check: the label is
--- measured while hidden too (AltInventory measures without any parent).
function Window:RulerWorks(which)
	local state = (which == "small") and self.rulerSmallWorks or self.rulerWorks;
	if state ~= "unknown" then return state == true; end
	local ruler, vbar, hbar = self:Ruler(which);
	ruler:SetMultiline(false);
	ruler:SetText(string.rep("Schatzsuche ", 8));
	ruler:SetWidth(40);
	ruler:SetHeight(LINE);
	local works = hbar:IsVisible() == true and vbar:IsVisible() ~= true;
	ruler:SetText("");
	if which == "small" then self.rulerSmallWorks = works; else self.rulerWorks = works; end
	return works;
end

--- The smallest width at which the horizontal bar disappears. Garam's method:
--- one line, start at string.len, grow one pixel at a time. Returns nil when the
--- bar never clears, so a broken ruler never turns into an endless loop.
function Window:MeasureWidth(text, which)
	if text == "" then return 0; end
	if not self:RulerWorks(which) then return nil; end
	local ruler, _, hbar = self:Ruler(which);
	local started = MagicQuestLog.Perf.Now();
	ruler:SetMultiline(false);
	ruler:SetText(text);
	local width = #text;
	ruler:SetWidth(width);
	local limit = #text * 16 + 64;
	while hbar:IsVisible() and width < limit do
		width = width + 1;
		ruler:SetWidth(width);
	end
	local overflow = hbar:IsVisible();
	ruler:SetText("");
	self.perfRulerCount = (self.perfRulerCount or 0) + 1;
	self.perfRulerSeconds = (self.perfRulerSeconds or 0) + (MagicQuestLog.Perf.Now() - started);
	if overflow then return nil; end
	return width;
end

--- The shortest height at which both bars disappear, grown one pixel at a time
--- from the line height. The bar can lag one frame behind the layout; Garan's
--- PopUpDialog resets the text for exactly this reason, so it is done here too
--- while the text still overflows. Returns nil when the ruler cannot tell.
function Window:MeasureHeight(text, width, maxHeight)
	if not self:RulerWorks("body") then return nil; end
	local ruler, vbar, hbar = self:Ruler("body");
	local started = MagicQuestLog.Perf.Now();
	local limit = math.max(self:LineHeight(), tonumber(maxHeight) or self:LineHeight());
	ruler:SetMultiline(true);
	ruler:SetWidth(math.max(1, math.floor(width)));
	ruler:SetText(text);
	local height = math.min(limit, self:LineHeight());
	ruler:SetHeight(height);
	while (vbar:IsVisible() or hbar:IsVisible()) and height < limit do
		height = height + 1;
		ruler:SetHeight(height);
		ruler:SetText(text);
	end
	local overflow = vbar:IsVisible() or hbar:IsVisible();
	ruler:SetText("");
	self.perfRulerCount = (self.perfRulerCount or 0) + 1;
	self.perfRulerSeconds = (self.perfRulerSeconds or 0) + (MagicQuestLog.Perf.Now() - started);
	if overflow then return nil; end
	return height;
end

function Window:LineHeight()
	if self.lineHeight ~= "unknown" then return self.lineHeight; end
	if not self:RulerWorks("body") then return LINE; end
	local ruler, vbar, hbar = self:Ruler("body");
	ruler:SetMultiline(true);
	ruler:SetWidth(400);
	ruler:SetText("Agarnaith");
	local height = LINE;
	for candidate = 8, 4 * LINE do
		height = candidate;
		ruler:SetHeight(candidate);
		if not (vbar:IsVisible() or hbar:IsVisible()) then break; end
	end
	ruler:SetText("");
	-- A row never gets shorter than LINE, whatever the font's own box reports.
	self.lineHeight = math.max(LINE, height);
	return self.lineHeight;
end

function Window:RowHeight(text, width)
	text = tostring(text or "");
	width = math.max(LINE, tonumber(width) or LINE);
	local key = "R\1" .. text .. "\1" .. tostring(width);
	local known = self.heights[key];
	if known ~= nil then return known; end
	local base = self:LineHeight();
	local characters = textCharacters(text);
	-- Eight pixels per character is the widest the client's body font gets, so a
	-- text that fits by that count needs no ruler at all.
	if characters < math.floor(width / BODY_CHAR_WIDTH) and not string.find(text, "\n", 1, true) then
		self.heights[key] = base;
		return base;
	end
	-- At most four lines, as before: a longer name is clipped rather than
	-- pushing its neighbours off the list.
	local height = self:MeasureHeight(text, width, base + 3 * LINE);
	if height == nil then
		local perLine = math.max(8, math.floor(width / BODY_CHAR_WIDTH));
		local lines = 0;
		for part in string.gmatch(text .. "\n", "([^\n]*)\n") do
			lines = lines + math.max(1, math.ceil(textCharacters(part) / perLine));
		end
		lines = math.min(4, math.max(1, lines));
		height = base + (lines - 1) * LINE;
	end
	self.heights[key] = height;
	return height;
end

function Window:TextHeight(text, width, maxHeight)
	text = tostring(text or "");
	width = math.max(1, tonumber(width) or 1);
	local base = self:LineHeight();
	maxHeight = math.max(base, tonumber(maxHeight) or base);
	local key = "H\1" .. text .. "\1" .. tostring(width) .. "\1" .. tostring(maxHeight);
	local known = self.heights[key];
	if known ~= nil then return known; end
	local height = self:MeasureHeight(text, width, maxHeight);
	if height == nil then
		local perLine = math.max(8, math.floor(width / BODY_CHAR_WIDTH));
		local lines = 1;
		for part in string.gmatch(text .. "\n", "([^\n]*)\n") do
			lines = lines + math.max(0, math.ceil(textCharacters(part) / perLine) - 1);
		end
		height = math.min(maxHeight, base * math.max(1, lines));
	end
	height = math.min(height, maxHeight);
	self.heights[key] = height;
	return height;
end

--- The one column arithmetic of every list row. It takes a row width and what
--- the row carries and returns all horizontal edges, so no caller repeats a
--- formula. Defaults are the tree and result row; every deliberate difference
--- stays a visible parameter (the 30 px section count, the fixed 84 px detail
--- label, the 60 px step counter). Heights stay with RowHeight/TextHeight.
---   width        row width in px (always)
---   text         measure one block instead: its width plus `padding`
---   depth        tree depth; each level adds 14 px
---   marker       the row carries an expand arrow
---   markerLeft   x of the arrow/mark (default 3 + indent)
---   markerWidth  width of the arrow/mark strip
---   left         label/text start (default 18 with marker, 4 without)
---   counterText  the row's counter text; nil means no counter column
---   counterChars widest counter in the view, widens the column like text
---   counterWidth fixed counter width (section 30, step 60)
---   counterFloor counter floor in px (66 for the tree)
---   counterFont  font used to measure the counter (small)
---   counterLeft  fixed left edge of the counter
---   counterLeftFloor smallest left edge of the counter (step 20)
---   inset        distance from the counter's right edge to the row end (8)
---   gap          gap between label and counter (8)
---   labelFixed   fixed label width (84 in the detail row)
---   floor        minimum label width (20, 40 in the detail pane)
---   rightPad     room right of a label without a counter (4)
---   level        the row draws the right-hand level column
---   levelWidth / levelInset   width and right inset of that column (60 / 6)
---   nameLeft / nameGap / nameRightPad   result name start, gap to the level,
---                and right pad without a level (20 / 8 / 12)
function Window:Columns(spec)
	spec = spec or {};
	local columns = { indent = (tonumber(spec.depth) or 0) * 14 };
	if spec.text ~= nil then
		-- A single measured block, such as a filter chip: its text plus padding.
		columns.width = self:TextWidth(spec.text, spec.font or "body")
			+ (tonumber(spec.padding) or 16);
		return columns;
	end
	local width = math.max(20, tonumber(spec.width) or 80);
	columns.width, columns.right = width, width;
	local marker = spec.marker == true;
	if marker or spec.markerLeft ~= nil then
		columns.markerLeft = tonumber(spec.markerLeft) or (3 + columns.indent);
		columns.markerWidth = tonumber(spec.markerWidth) or MARKER_WIDTH;
	end
	columns.labelLeft = tonumber(spec.left) or ((marker and MARKER_WIDTH or 4) + columns.indent);
	local floor = tonumber(spec.floor) or 20;
	local gap = tonumber(spec.gap) or COUNTER_GAP;
	local counterWidth = tonumber(spec.counterWidth);
	if counterWidth == nil and spec.counterText ~= nil then
		local longest = textCharacters(spec.counterText);
		if spec.counterChars ~= nil then longest = math.max(longest, tonumber(spec.counterChars) or 0); end
		longest = math.max(COUNTER_MIN_CHARS, math.min(COUNTER_MAX_CHARS, longest));
		counterWidth = math.max(tonumber(spec.counterFloor) or COUNTER,
			self:TextWidth(string.rep("0", longest), spec.counterFont or "small"));
	end
	if counterWidth ~= nil then
		columns.counterWidth = counterWidth;
		columns.counterLeft = tonumber(spec.counterLeft)
			or (width - (tonumber(spec.inset) or ROW_INSET) - counterWidth);
		if spec.counterLeftFloor ~= nil then
			columns.counterLeft = math.max(tonumber(spec.counterLeftFloor) or 0, columns.counterLeft);
		end
	end
	local labelWidth = tonumber(spec.labelFixed);
	if labelWidth == nil then
		if columns.counterLeft ~= nil then
			labelWidth = columns.counterLeft - gap - columns.labelLeft;
		else
			labelWidth = width - columns.labelLeft - (tonumber(spec.rightPad) or 4);
		end
	end
	columns.labelWidth = math.max(floor, labelWidth);
	columns.valueLeft = columns.labelLeft + columns.labelWidth + gap;
	columns.valueWidth = math.max(floor, width - columns.valueLeft);
	if spec.level ~= nil then
		local levelWidth = tonumber(spec.levelWidth) or 60;
		columns.levelWidth = levelWidth;
		columns.levelLeft = width - levelWidth - (tonumber(spec.levelInset) or 6);
		columns.nameLeft = tonumber(spec.nameLeft) or 20;
		if spec.level == true then
			columns.nameWidth = math.max(floor,
				columns.levelLeft - (tonumber(spec.nameGap) or 8) - columns.nameLeft);
		else
			columns.nameWidth = math.max(floor,
				width - columns.nameLeft - (tonumber(spec.nameRightPad) or 12));
		end
	end
	return columns;
end

function Window:Sizes(control, list)
	-- Older callers pass a depth instead of the list; numbers mean the tree.
	if type(list) == "number" then
		control.depth = list;
		list = self.tree;
	end
	list = list or self.tree;
	-- Tree rows stop before the 12 px scroll bar plus an 8 px edge. Result rows
	-- have their own inset; it already keeps them clear of their scroll bar.
	local width;
	if list == self.results then
		width = math.max(80, list:GetWidth() - 2 * ROW_INSET);
	else
		width = math.max(80, list:GetWidth() - SCROLLBAR_WIDTH - ROW_INSET);
	end
	-- rawget everywhere: on this class an unset field reads back as a method, so a
	-- plain lookup would pretend every row has a count, a level or a bar.
	local marker = rawget(control, "marker");
	local labelControl = rawget(control, "label");
	local textControl = rawget(control, "text");
	local countControl = rawget(control, "count");
	local levelControl = rawget(control, "level");
	local statusControl = rawget(control, "status");
	local bar = rawget(control, "bar");
	local node = rawget(control, "node");
	local height = control:GetHeight();
	local line = self:LineHeight();
	-- One column pass for every row: marker strip, label/name width, the counter
	-- column and, on result rows, the right-hand level column.
	local levelVisible = type(levelControl) == "table" and levelControl:IsVisible() ~= false;
	local columns = self:Columns({
		width = width,
		depth = rawget(control, "depth"),
		marker = type(marker) == "table",
		counterText = type(countControl) == "table" and countControl:GetText() or nil,
		counterChars = list == self.tree and (self.treeCounterChars or 0) or nil,
		level = levelVisible,
	});
	if type(labelControl) == "table" then
		height = self:RowHeight(labelControl:GetText(), columns.labelWidth);
	end
	local textHeight = nil;
	if type(textControl) == "table" then
		textHeight = self:RowHeight(textControl:GetText(), columns.nameWidth);
		height = textHeight;
		-- Wrapped names get 4 px of air, so the next row is visibly apart.
		if textHeight > line then height = textHeight + 4; end
	end
	if type(bar) == "table" then height = height + 5; end
	control:SetSize(width, height);
	if type(marker) == "table" then
		marker:SetPosition(columns.markerLeft, 5);
	end
	if type(labelControl) == "table" then
		labelControl:SetPosition(columns.labelLeft, 0);
		labelControl:SetSize(columns.labelWidth, height - (type(bar) == "table" and 5 or 0));
	end
	if type(countControl) == "table" then
		countControl:SetMultiline(false);
		countControl:SetPosition(columns.counterLeft, 0);
		countControl:SetSize(columns.counterWidth, height - 4);
		countControl:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
		countControl:SetForeColor((node ~= nil and (node.total or 0) > 0 and (node.done or 0) >= node.total)
			and Theme.Done or Theme.Weak);
	end
	if type(textControl) == "table" then
		textControl:SetPosition(columns.nameLeft, 0);
		textControl:SetSize(columns.nameWidth, textHeight or height);
	end
	if type(levelControl) == "table" then
		levelControl:SetMultiline(false);
		levelControl:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
		levelControl:SetPosition(columns.levelLeft, 0);
		levelControl:SetSize(columns.levelWidth, line);
	end
	if type(statusControl) == "table" then
		-- The mark belongs to the first name line, also when the name wraps.
		statusControl:SetPosition(4, math.max(0, math.floor((line - 12) / 2)));
	end
	local separator = rawget(control, "separator");
	if type(separator) == "table" then
		separator:SetPosition(0, math.max(0, height - 1));
		separator:SetSize(width, 1);
	end
	local edge = rawget(control, "edge");
	if type(edge) == "table" then
		edge:SetPosition(0, 0);
		edge:SetSize(2, height);
	end
	if type(bar) == "table" then
		local barWidth = math.max(10, width - 8);
		bar:SetPosition(4, height - 4);
		bar:SetSize(barWidth, 3);
		local ratio = 0;
		if node ~= nil and (node.total or 0) > 0 then ratio = (node.done or 0) / node.total; end
		ratio = math.max(0, math.min(1, ratio));
		control.barFill:SetPosition(0, 0);
		control.barFill:SetSize(math.max(0, math.floor(barWidth * ratio)), 3);
		control.barFill:SetBackColor(ratio >= 1 and Theme.Done or Theme.Accent);
	end
end

-- ---------------------------------------------------------------- detail blocks

function Window:ClearDetail()
	self.detailList:ClearItems();
	-- ClearItems alone can leave the old scroll value behind; the next record
	-- starts at the top.
	pcall(function() self.detailScroll:SetValue(0); end);
	self.detailStrings = {};
	self.detailText = false;
	self.shownRewards = 0;
	self.markedStepRow = false;
	self.mapButton:SetVisible(false);
	self.mapInfo:SetText("");
	self.mapRow:SetVisible(false);
	self.rewardStrip:SetVisible(false);
	self.chainRow:SetVisible(false);
	self.sourceLabel:SetVisible(false);
	self.stepsButton:SetVisible(false);
end

function Window:AddDetailItem(control)
	-- A list box expects its items as children; a reused block (map row, rewards,
	-- chain) moves between records, so the parent is set here every time.
	if control ~= nil and control.SetParent ~= nil then control:SetParent(self.detailList); end
	self.detailList:AddItem(control);
end

--- An empty control of the given height: the only separator between blocks.
function Window:AddDetailGap(height)
	if height == nil or height <= 0 then return; end
	local gap = Turbine.UI.Control();
	gap:SetSize(1, height);
	gap:SetBackColor(Theme.Surface);
	gap:SetMouseVisible(false);
	self:AddDetailItem(gap);
end

--- One width for every detail line: the pane column minus 40 px, so the scroll
--- bar and both margins stay free.
function Window:DetailTextWidth()
	return math.max(40, (self.detailWidth or 320) - 40);
end

--- A button as its own list row. A list box positions real controls only: the
--- FlatButton wrapper is a table, and handing it to AddItem left it floating at
--- the list origin, over the first heading.
function Window:AddDetailButton(button)
	local total = self:DetailTextWidth();
	local row = Turbine.UI.Control();
	row:SetSize(total, 26);
	row:SetBackColor(Theme.Surface);
	row:SetMouseVisible(true);
	button:SetParent(row);
	button:SetPosition(0, 0);
	button:SetSize(math.min(190, total), 26);
	button:SetVisible(true);
	row.button = button;
	self:AddDetailItem(row);
	return row;
end

--- Section title: 1 px line, 6 px air, one line of Verdana14 capitals in Weak,
--- 24 px in all. It is a body line, never a smaller third size.
function Window:AddDetailHeading(text)
	local width = self:DetailTextWidth();
	local heading = Turbine.UI.Control();
	heading:SetSize(width, 24);
	heading:SetBackColor(Theme.Surface);
	heading:SetMouseVisible(false);
	heading.heading = text;
	local line = rule(heading, Theme.Border);
	line:SetPosition(0, 0);
	line:SetSize(width, 1);
	local label = makeLabel(heading, self.sectionFont, self.dim, string.upper(text));
	label:SetPosition(2, 1);
	label:SetSize(math.max(20, width - 4), 22);
	label:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	heading.label = label;
	self:AddDetailItem(heading);
	self.detailStrings[#self.detailStrings + 1] = text;
	return heading;
end

function Window:AddDetailText(text, colour, font, silent, maxLines, minHeight)
	local width = self:DetailTextWidth();
	local limit = (tonumber(maxLines) or 60) * self:LineHeight();
	local label = makeLabel(self.detailList, font or self.body, colour or self.trim);
	label:SetMultiline(true);
	label:SetSelectable(true);
	label:SetText(text);
	label:SetSize(width, math.max(tonumber(minHeight) or 0, self:TextHeight(text, width, limit)));
	self:AddDetailItem(label);
	if silent ~= true then self.detailStrings[#self.detailStrings + 1] = text; end
	return label;
end

--- Caption of one step. The step a player picked on the map is marked with the
--- selection surface and an accent edge; the rest stay plain. Nothing scrolls.
function Window:AddDetailStepHeading(text, marked)
	local width = self:DetailTextWidth();
	local row = Turbine.UI.Control();
	row:SetSize(width, 24);
	row:SetBackColor(marked and Theme.Selection or Theme.Surface);
	row:SetMouseVisible(false);
	row.marked = marked == true;
	if marked then
		local edge = Solid(row, Theme.Accent);
		edge:SetPosition(0, 0);
		edge:SetSize(3, 24);
		row.edge = edge;
	end
	local label = makeLabel(row, self.sectionFont, marked and self.accent or self.dim, text);
	label:SetPosition(8, 1);
	label:SetSize(math.max(40, width - 10), 22);
	label:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	row.label = label;
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = text;
	if marked then self.markedStepRow = row; end
	return row;
end

function Window:AddDetailRow(labelText, valueText)
	local total = self:DetailTextWidth();
	-- The label column is deliberately fixed at 84 px; the value starts at 88.
	local columns = self:Columns({ width = total, left = 0, labelFixed = 84, gap = 4, floor = 40 });
	local width = columns.valueWidth;
	local height = math.max(22, self:RowHeight(tostring(valueText or ""), width));
	local row = Turbine.UI.Control();
	row:SetSize(total, height);
	row:SetBackColor(Theme.Surface);
	row:SetMouseVisible(false);
	local key = makeLabel(row, self.small, self.dim, labelText);
	key:SetPosition(columns.labelLeft, 2);
	key:SetSize(columns.labelWidth, height - 2);
	local value = makeLabel(row, self.body, self.trim, valueText);
	value:SetMultiline(true);
	value:SetPosition(columns.valueLeft, 0);
	value:SetSize(width, height);
	row.key, row.value = key, value;
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = labelText .. ": " .. tostring(valueText);
	return row
end

function Window:AddDetailStep(text, counter, done)
	local total = self:DetailTextWidth();
	-- A 12 px mark at 4 px, text at 20 px, a fixed 60 px counter 4 px from the end.
	local columns = self:Columns({ width = total, markerLeft = 4, markerWidth = 12, left = 20,
		counterWidth = 60, inset = 4, gap = 8, floor = 40, counterLeftFloor = 20 });
	local width = columns.labelWidth;
	local row = Turbine.UI.Control();
	row:SetSize(total, 22);
	-- The goal list is the Inset surface; its rows are not framed.
	row:SetBackColor(Theme.Inset);
	row:SetMouseVisible(false);
	local mark = makeStatusMark(row, 12);
	mark:SetDone(done == true);
	-- At least 4 px to the edge, with the same gap between mark and text.
	mark:SetPosition(columns.markerLeft, 5);
	row.mark = mark;
	local label = makeLabel(row, self.body, done and self.dim or self.trim, text);
	label:SetMultiline(true);
	label:SetPosition(columns.labelLeft, 0);
	label:SetSize(width, 22);
	local value = makeLabel(row, self.small, self.dim, counter or "");
	value:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	value:SetPosition(columns.counterLeft, 0);
	value:SetSize(columns.counterWidth, 22);
	row.label, row.value = label, value;
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = "- " .. text .. (counter and ("  [" .. counter .. "]") or "");
	local height = math.max(22, self:TextHeight(text, width, 400));
	row:SetSize(total, height);
	label:SetSize(width, height);
	mark:SetPosition(columns.markerLeft, math.max(0, math.floor(height / 2) - 6));
	value:SetSize(columns.counterWidth, height);
	return row
end

--- One requirement: body text (14) wrapping to the full pane width, with its
--- state in a small right-hand column. The height is measured, so a long line
--- never runs into its neighbour or the scroll bar.
function Window:AddDetailRequirement(text)
	local total = self:DetailTextWidth();
	local body, state = string.match(text, "^(.-)%s+%(([^()]+)%)$");
	local row = Turbine.UI.Control();
	row:SetBackColor(Theme.Surface);
	row:SetMouseVisible(false);
	local stateText = nil;
	if state ~= nil and (body or "") ~= "" then stateText = "(" .. state .. ")"; end
	local stateWidth = 0;
	if stateText ~= nil then
		stateWidth = math.min(120, math.max(44, self:TextWidth(stateText, "small") + 6));
	end
	local bodyWidth = math.max(40, total - stateWidth - (stateText ~= nil and 8 or 0));
	local height = math.max(22, self:TextHeight(body or text, bodyWidth, 400));
	row:SetSize(total, height);
	local label = makeLabel(row, self.body, self.trim, body or text);
	label:SetMultiline(true);
	label:SetPosition(0, 0);
	label:SetSize(bodyWidth, height);
	if stateText ~= nil then
		local suffix = makeLabel(row, self.small, self.dim, stateText);
		suffix:SetMultiline(false);
		suffix:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
		suffix:SetPosition(total - stateWidth, 0);
		suffix:SetSize(stateWidth, math.min(height, 20));
	end
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = text;
	return row;
end

--- Rewards as one section: icon, name, optional count and "choose one" line.
--- Title, virtue, trait and emote rewards have no item icon; they are named as
--- text rows so a "Rewards" heading never stands over nothing.
function Window:BuildRewards(rewards)
	local width = self:DetailTextWidth();
	local rows = {};
	for _, item in ipairs(rewards) do
		if (item.kind == "i" or item.kind == "c") and item.id ~= nil then rows[#rows + 1] = item; end
	end
	if #rows == 0 and #rewards == 0 then return false; end
	-- Icon tile: 40 x 40 with a 1 px quality border, the icon 32 x 32 inside,
	-- 8 px to the name, at least 44 px per line. The strip is the Inset surface.
	local TILE, ICON, GAP, COUNT = 40, 32, 8, 36;
	self.rewardStrip:SetBackColor(Theme.Inset);
	self.rewardStrip:SetSize(width, math.max(1, #rewards * (TILE + 6)));
	local top = 0;
	for index, item in ipairs(rewards) do
		local slot = self.rewardSlots[index];
		if slot == nil then
			local holder = Turbine.UI.Control();
			holder:SetParent(self.rewardStrip);
			holder:SetSize(width, TILE + 4);
			holder:SetMouseVisible(#rows > 0);
			-- The holder's colour is the quality border; the tile sits one pixel in.
			local iconHolder = Solid(holder, Theme.Border);
			iconHolder:SetPosition(0, 0);
			iconHolder:SetSize(TILE, TILE);
			local tile = Solid(iconHolder, Theme.SurfaceHigh);
			tile:SetPosition(1, 1);
			tile:SetSize(TILE - 2, TILE - 2);
			local icon = Turbine.UI.Control();
			icon:SetParent(holder);
			icon:SetPosition(4, 4);
			icon:SetSize(ICON, ICON);
			icon:SetMouseVisible(false);
			local quick = Turbine.UI.Lotro.Quickslot();
			quick:SetParent(holder);
			quick:SetPosition(4, 4);
			quick:SetSize(ICON, ICON);
			quick:SetAllowDrop(false);
			quick:SetZOrder(2);
			local label = makeLabel(holder, self.body, self.trim);
			label:SetPosition(TILE + GAP, 0);
			label:SetMultiline(true);
			label:SetSize(math.max(20, width - TILE - GAP - COUNT), TILE);
			local count = makeLabel(holder, self.small, self.dim);
			count:SetMultiline(false);
			count:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
			count:SetPosition(math.max(20, width - COUNT), 0);
			count:SetSize(COUNT, 22);
			count:SetVisible(false);
			slot = { holder = holder, icon = icon, quick = quick, label = label,
				iconHolder = iconHolder, tile = tile, countLabel = count };
			self.rewardSlots[index] = slot;
		end
		slot.item = item;
		local text = item.name;
		local prefix = nil;
		if item.kind == "t" then prefix = self.strings.rewardtitle;
		elseif item.kind == "v" then prefix = self.strings.virtue;
		elseif item.kind == "tr" then prefix = self.strings.trait;
		elseif item.kind == "e" then prefix = self.strings.emote; end
		if prefix ~= nil then text = prefix .. ": " .. text; end
		local textWidth = math.max(20, width - TILE - GAP - COUNT);
		if item.kind == "c" then text = text .. "\n" .. self.strings.choice; end
		-- 44 px for one line, 56 for a wrapped name, 62 with "Choose one".
		local rowHeight = 44;
		if self:TextHeight(text, textWidth, 200) > self:LineHeight() then rowHeight = 56; end
		if item.kind == "c" then rowHeight = 62; end
		slot.holder:SetPosition(0, top);
		slot.holder:SetSize(width, rowHeight);
		slot.label:SetPosition(TILE + GAP, 0);
		slot.label:SetSize(textWidth, rowHeight);
		slot.holder:SetVisible(true);
		top = top + rowHeight + 6;
		slot.label:SetText(text);
		slot.label:SetForeColor(self.trim);
		local count = (item.kind == "i" and item.count and item.count > 1) and item.count or false;
		slot.countLabel:SetText(count and ("×" .. tostring(count)) or "");
		slot.countLabel:SetVisible(count ~= false);
		slot.rewardName, slot.meta, slot.choice, slot.id = item.name, nil, item.choice, item.id;
		local meta = item.id and (MagicQuestLog.itemIndex or {})[item.id] or nil;
		slot.meta = meta;
		if meta ~= nil and meta.ic ~= nil then
			slot.icon:SetBackground(meta.ic);
			slot.icon:SetVisible(true);
			slot.iconHolder:SetBackColor(Theme.Quality[meta.q or ""] or Theme.Border);
		else
			slot.icon:SetVisible(false);
			slot.iconHolder:SetBackColor(Theme.Border);
		end
		local native = false;
		if meta ~= nil and item.id ~= nil then
			pcall(function()
				local data = string.format("0x%016X,0x%s", 0, item.id);
				local shortcut = Turbine.UI.Lotro.Shortcut(Turbine.UI.Lotro.ShortcutType.Item or 2, data);
				slot.quick:SetShortcut(shortcut);
				local assigned = slot.quick:GetShortcut();
				if not assigned or type(assigned:GetData()) ~= "string" then return; end
				native = string.lower(assigned:GetData()) == string.lower(data);
			end);
		end
		slot.native = native;
		slot.quick:SetVisible(native);
		slot.quick:SetMouseVisible(native);
		slot.holder:SetMouseVisible(meta ~= nil);
		if meta ~= nil then
			-- The slot outlives this record. Read the current item from the slot, or
			-- the tooltip would keep showing the first record's reward.
			slot.holder.MouseEnter = function()
				Tooltip:Show(slot, { name = slot.item.name, meta = slot.meta, choice = slot.item.choice }, self.strings);
			end;
			slot.holder.MouseLeave = function() Tooltip:Hide(slot); end;
			slot.holder.MouseClick = function(_, args)
				if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
				Tooltip:Click(slot, { name = slot.item.name, meta = slot.meta, choice = slot.item.choice }, self.strings);
			end;
		end
		self.detailStrings[#self.detailStrings + 1] = text;
	end
	for index = #rewards + 1, #self.rewardSlots do self.rewardSlots[index].holder:SetVisible(false); end
	self.rewardStrip:SetSize(width, math.max(1, top - 6));
	self.rewardStrip:SetVisible(#rewards > 0);
	if #rewards > 0 then self:AddDetailItem(self.rewardStrip); end
	return #rewards > 0;
end

function Window:ShowSource(record)
	local language = MagicQuestLog.language or "de";
	local segments = SOURCE_SEGMENT[language] or SOURCE_SEGMENT.de;
	local entity = segments[self.kind];
	local id = tostring((record and record.id) or "");
	if entity == nil or string.find(id, "^%x%x%x%x%x%x%x%x$") == nil then
		self.sourceLabel:SetVisible(false);
		self.sourceLabel:SetText("");
		return;
	end
	-- One fixed line in the footer, never scrolled with the blocks.
	self.sourceLabel:SetText(string.format("llb.sirhexalot.de/%s/%s/%s",
		language, entity, string.upper(id)));
	self.sourceLabel:SetSize(self:DetailTextWidth(), 24);
	self.sourceLabel:SetVisible(true);
end

function Window:ShowChain(record)
	local byId = (self.root and self.root.byId) or {};
	self.chainPrevTarget, self.chainNextTarget = false, false;
	self.chainPrev:SetVisible(false);
	self.chainNext:SetVisible(false);
	local previous = (record.pq or {})[1];
	if previous ~= nil and byId[previous] ~= nil then
		self.chainPrevTarget = previous;
		self.chainPrev:SetText(self.strings.before);
		self.chainPrev:SetVisible(true);
	end
	if record.nq ~= nil and byId[record.nq] ~= nil then
		self.chainNextTarget = record.nq;
		self.chainNext:SetText(self.strings.after);
		self.chainNext:SetVisible(true);
	end
	self.chainRow:SetVisible(self.chainPrev:IsVisible() or self.chainNext:IsVisible());
	-- Chain buttons sit on SurfaceHigh, 24 px high, inside the pane width.
	local total = self:DetailTextWidth();
	local chainWidth = math.max(60, math.floor((total - 6) / 2));
	for _, button in ipairs({ self.chainPrev, self.chainNext }) do
		if button.fill ~= nil then button.fill:SetBackColor(Theme.SurfaceHigh); end
		button:SetSize(chainWidth, 24);
	end
	self.chainNext:SetPosition(chainWidth + 6, 0);
	self.chainRow:SetSize(total, 24);
end

function Window:JumpTo(id)
	if not id then return; end;
	local byId = (self.root and self.root.byId) or {};
	local target = byId[id];
	if target ~= nil then self:ShowDetails(target); end
end

--- The catalogue address for the shown entry, as text the player can type.
function Window:ShowDetails(record, keepObjectives)
	if not keepObjectives then
		self.showObjectives = false;
		self.stepTarget = nil;
	end
	-- A step mark belongs to the record that was open when it was clicked.
	if self.record ~= record then self.stepTarget = nil; end
	self.areaShown = false;
	if self.detailWidth == nil then
		self.detailWidth = math.max(220, math.floor((self:GetWidth() - MARGIN * 2) * 0.40));
	end
	self.record = record or false;
	Tooltip:Clear();
	self:ClearDetail();
	if record == nil then
		self.detailTitleFull = self.strings.choose;
		self.detailTitle:SetText(self.strings.choose);
		self.detailMetaFull = "";
		self.detailMeta:SetText("");
		self.detailStatus:SetVisible(false);
		self.detailStatusText:SetVisible(false);
		self:AddDetailText(self.strings.detailhint, self.dim, nil, true);
		self:Layout();
		return;
	end
	self.detailTitleFull = Model.CleanMarkup(record.displayName or record.name);
	self.detailTitle:SetText(self.detailTitleFull);
	-- Status is only claimed when progress is known. The word is short so the
	-- fixed right-hand column never wraps: Offen / Begonnen / Erledigt.
	local chronicle = record.chronicle == true or Model.IsChronicle(record);
	local epicState = nil;
	if self.completed and (record.epicStation ~= nil or record.epicSide) then epicState = record.epicState; end
	local implied = epicState == "implied";
	local done = self.completed and (epicState == "done"
		or (epicState == nil and self.completed[record.id] == true)) and true or false;
	local running = self.running and self.running[record.id] ~= nil and not done and not implied;
	if record.epicStation ~= nil and self.completed and not done and not implied and epicState == "running" then
		running = true;
	end
	-- A chronicle carries no status: neither "Erledigt" nor "Offen" would be true
	-- for a reading page. The word names what the entry is.
	self.detailStatus:SetVisible(self.completed ~= false and not chronicle);
	self.detailStatus:SetDone(done or implied);
	self.detailStatusText:SetVisible(self.completed ~= false);
	self.detailStatusText:SetText(chronicle and self.strings.chronicle
		or (implied and (self.strings.epicimplied or "completed by chain")
			or (done and self.strings.statusdone
				or (running and self.strings.statusrunning or self.strings.statusopen))));
	self.detailStatusText:SetForeColor(chronicle and self.dim
		or (implied and Theme.Accent
			or (done and Theme.Done or (running and Theme.Running or Theme.Weak))));

	Model.Details(record);
	local parts = Model.Parts(record, self.strings, self.context, {
		completed = self.completed or nil, level = self.level or nil,
		byId = self.root and self.root.byId or nil,
		running = self.running and self.running[record.id] or nil,
		showSteps = self.showObjectives,
	});
	local meta = {};
	if parts.level ~= nil then meta[#meta + 1] = self.strings.level .. " " .. parts.level; end
	if parts.minLevel ~= nil then meta[#meta + 1] = self.strings.minlevel .. " " .. tostring(parts.minLevel); end
	if parts.facts ~= "" then meta[#meta + 1] = parts.facts; end
	-- One line only; Layout cuts it to the room beside the status column.
	self.detailMetaFull = table.concat(meta, "  ·  ");
	self.detailMeta:SetText(self.detailMetaFull);

	-- Blocks in the order of the detail spec. A block without content keeps its
	-- heading away too; gaps are the only separators.
	local function heading(text)
		self:AddDetailGap(16);
		self:AddDetailHeading(text);
		self:AddDetailGap(6);
	end
	local function close(gap) self:AddDetailGap(gap or 12); end

	if parts.description ~= nil then
		heading(self.strings.description);
		self.detailText = self:AddDetailText(parts.description, nil, nil, false, 8);
		close(12);
	end
	if parts.where.giver ~= nil or parts.where.area ~= nil then
		heading(self.strings.wherewho2);
		if parts.where.area ~= nil then self:AddDetailRow(self.strings.area, parts.where.area); end
		if parts.where.giver ~= nil then self:AddDetailRow(self.strings.giver, parts.where.giver); end
		-- The map button is the whole link: no position, no button, no window.
		local target, which = nil, nil;
		if MagicQuestLog.Map.Available(record) then target, which = self:MapPoint(record); end
		if target ~= nil then
			local total = self:DetailTextWidth();
			-- One line for the label, sized to the words and never wrapped; the
			-- icon sits 16 px at the left edge, 8 px before the button.
			local buttonWidth = math.min(math.max(60, total - ICON_SIZE.mappin - 8),
				math.max(110, self:TextWidth(self.strings.mapshow, "body") + 24));
			self.mapButton:SetText(self.strings.mapshow);
			self.mapButton:SetVisible(true);
			self.mapButton:SetSize(buttonWidth, 24);
			self.mapButton:SetPosition(ICON_SIZE.mappin + 8, 0);
			-- Inside a room the game gives no landscape target position, only the
			-- entrance: the row says so and never prints a coordinate as the goal.
			local line = nil;
			if MagicQuestLog.Map.IsEntrance(target) then
				line = self.strings.entrancehint;
			else
				line = which .. ": " .. Model.Coordinate(target);
			end
			-- The coordinate gets its own line under the button, at the full column
			-- width: it wraps instead of being cut at the pane's right edge.
			local infoHeight = math.max(18, self:TextHeight(line, total, 2 * self:LineHeight()));
			self.mapInfo:SetText(line);
			self.mapInfo:SetSize(total, infoHeight);
			self.mapInfo:SetPosition(0, 28);
			self.mapInfo:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
			self.mapRow:SetSize(total, 28 + infoHeight + 4);
			self.mapRow:SetVisible(true);
			self:AddDetailGap(4);
			self:AddDetailItem(self.mapRow);
			close(12);
		else
			self.mapButton:SetVisible(false);
			self.mapInfo:SetText("");
			self:AddDetailText(self.showObjectives and self.strings.nomap or self.strings.nogiver, self.dim, self.small);
			close(12);
		end
	end
	-- Classification fields from the explicit structure data: only rows that
	-- carry a value are built; a missing field never leaves an empty line.
	local facts = {};
	if parts.minLevel ~= nil then facts[#facts + 1] = { self.strings.minlevel, tostring(parts.minLevel) }; end
	if parts.deedTypeText ~= nil then facts[#facts + 1] = { self.strings.deedtypelabel, parts.deedTypeText }; end
	if parts.topicText ~= nil then facts[#facts + 1] = { self.strings.topiclabel, parts.topicText }; end
	if parts.classText ~= nil then facts[#facts + 1] = { self.strings.classlabel, parts.classText }; end
	if parts.originText ~= nil then facts[#facts + 1] = { self.strings.originlabel, parts.originText }; end
	if parts.eventText ~= nil then facts[#facts + 1] = { self.strings.eventlabel, parts.eventText }; end
	if parts.deedTabText ~= nil then facts[#facts + 1] = { self.strings.deedtab, parts.deedTabText }; end
	if parts.deedGroupText ~= nil then facts[#facts + 1] = { self.strings.deedgroup, parts.deedGroupText }; end
	if #facts > 0 then
		heading(self.strings.classification);
		for _, row in ipairs(facts) do self:AddDetailRow(row[1], row[2]); end
		close(12);
	end
	if parts.epic ~= nil then
		heading(self.strings.epicStation or "Epic station");
		for _, line in ipairs(parts.epic.lines) do
			self:AddDetailText(line, nil, nil, false, 4, 22);
		end
		if parts.epic.note ~= nil then
			self:AddDetailGap(4);
			self:AddDetailText(parts.epic.note, self.dim, self.small);
		end
		close(12);
	end
	-- Objectives: hidden until asked for; the switch is shared with the map.
	local offers = (record.s ~= nil and #record.s > 0) or (record.sc or 0) > 0;
	if self.showObjectives or offers or hasHunting(record) then
		heading(self.strings.objectives);
		if self.showObjectives then
			self.stepsButton:SetText(self.strings.hidesteps);
			self:AddDetailButton(self.stepsButton);
			self:AddDetailGap(6);
			local shown = 0;
			for _, step in ipairs(parts.steps or {}) do
				if #step.lines > 0 or #step.goals > 0 then
					if shown > 0 then self:AddDetailGap(8); end
					shown = shown + 1;
					local marked = self.stepTarget ~= nil and tonumber(step.number) == self.stepTarget;
					self:AddDetailStepHeading(self.strings.step .. " " .. tostring(step.number), marked);
					for _, line in ipairs(step.lines) do self:AddDetailText(line); end
					for _, goal in ipairs(step.goals) do self:AddDetailStep(goal.text, goal.counter, goal.done); end
				end
			end
			if shown == 0 then self:AddDetailText(self.strings.noobjectives, self.dim); end
			if hasHunting(record) then
				self:AddDetailText(self.strings.hunting .. " (" .. tostring(#record.h) .. ")\n" .. self.strings.huntinghint, self.dim, self.small);
			end
			if shown > 0 then self:AddDetailGap(2); end
		else
			-- The hint comes first, the switch six pixels below it: the button
			-- never covers the sentence that explains it.
			self:AddDetailText(self.strings.stepshidden, self.dim, self.small);
			self:AddDetailGap(6);
			self.stepsButton:SetText(self.strings.showsteps);
			self:AddDetailButton(self.stepsButton);
		end
		close(12);
	end
	-- A section heading stays whenever its content exists; rewards without an
	-- item icon (title, virtue, trait, emote) are text rows, never nothing.
	if #parts.rewards > 0 then
		heading(self.strings.rewards);
		self:BuildRewards(parts.rewards);
		close(6);
	end
	if #parts.requirements > 0 then
		heading(self.strings.requirements);
		for _, line in ipairs(parts.requirements) do self:AddDetailRequirement(line); end
		close(12);
	end
	if #parts.chain > 0 then
		heading(self.strings.chain);
		for _, line in ipairs(parts.chain) do self:AddDetailText(line, nil, nil, false, 4, 22); end
	end
	self:ShowChain(record);
	if self.chainRow:IsVisible() then self:AddDetailItem(self.chainRow); end
	if #parts.chain > 0 or self.chainRow:IsVisible() then close(12); end
	for _, note in ipairs(parts.notes) do
		self:AddDetailGap(6);
		self:AddDetailText(note, self.dim);
	end
	self:ShowSource(record);
	self:Layout();
end

function hasHunting(record)
	return record.h ~= nil and #record.h > 0;
end

--- The proven position the detail row names: the quest giver by default, the
--- first placeable objective while objectives are shown (and for deeds without
--- a giver). A point counts only when the map can place it; nil otherwise.
function Window:MapPoint(record)
	local Map = MagicQuestLog.Map;
	local giver, points = record.gt, record.t or {};
	if not self.showObjectives then
		-- No spoilers: while the objectives are hidden the map may only use the
		-- quest giver. Without a giver position there is no map at all.
		if Map.Placed(giver) then return giver, self.strings.giverpos; end
		return nil, nil;
	end
	for _, point in ipairs(points) do
		if Map.Placed(point) then
			local step = tonumber(point.step);
			return point, (step ~= nil and (self.strings.step .. " " .. tostring(step)) or self.strings.targetpos);
		end
	end
	if Map.Placed(giver) then return giver, self.strings.giverpos; end
	return nil, nil;
end

--- Open the map for the shown entry. The map window guards itself the same
--- way: Map.Available must hold, or no window appears.
function Window:ShowMap()
	local record = self.record;
	if record == nil or record == false then return false; end
	local state = "open";
	if record.chronicle then
		-- Side content: the map shows no done ring for a reading page.
		state = "gray";
	elseif self.completed and (record.epicStation ~= nil or record.epicSide) and record.epicState ~= nil then
		if record.epicState == "done" then state = "done";
		elseif record.epicState == "implied" then state = "gray";
		elseif record.epicState == "running" then state = "running";
		else state = "open"; end;
		if record.sessionPlay or record.monsterPlay then state = "gray"; end;
	elseif self.completed and self.completed[record.id] == true then
		state = "done";
	elseif record.sessionPlay or record.excluded or record.monsterPlay then
		state = "gray";
	elseif self.running and self.running[record.id] ~= nil then
		state = "running";
	end
	return MagicQuestLog.Map.Show(record, self.strings, self.context, {
		showObjectives = self.showObjectives,
		state = state,
		onToggleObjectives = function(show) self:SetObjectives(show); end,
		onStep = function(step) self:ShowStep(record, step); end,
	});
end

--- The one objectives switch: the detail blocks follow it, and an open map
--- window takes the same state instead of keeping a second one.
function Window:SetObjectives(show)
	self.showObjectives = show == true;
	MagicQuestLog.Map.SetObjectives(self.showObjectives);
	if self.record then self:ShowDetails(self.record, true); end
	return self.showObjectives;
end

--- A step clicked on the map: reveal the objectives, re-render the blocks and
--- mark that step's line in place.
function Window:ShowStep(record, step)
	if record == nil or record == false then return false; end
	self.showObjectives = true;
	self.stepTarget = tonumber(step);
	self:ShowDetails(record, true);
	return true;
end

--- The text of every detail block, in order. Used by the tests; the visible pane
--- itself is built from controls.
function Window:DetailText()
	return table.concat(self.detailStrings, "\n\n");
end

--- Re-render the shown record or area after the pane width changed.
function Window:RefreshDetail()
	if self.refreshingDetail then return; end
	self.refreshingDetail = true;
	if self.record then
		self:ShowDetails(self.record, true);
	elseif self.areaShown then
		self:ShowArea(self.areaShown, true);
	else
		self:ShowDetails(nil);
	end
	self.refreshingDetail = false;
end

--- Area summary in the detail pane when a branch is selected instead of an entry.
function Window:ShowArea(node, path, keep)
	if keep ~= true then self.areaShown = node; end
	self.record = false;
	self.stepTarget = nil;
	self:ClearDetail();
	self.detailTitleFull = Model.CleanMarkup(node.name);
	self.detailTitle:SetText(self.detailTitleFull);
	local progress = node.progress or node;
	self.detailStatus:SetVisible(false);
	self.detailStatusText:SetVisible(false);
	self.detailMetaFull = "";
	self.detailMeta:SetText("");
	self:AddDetailHeading(self.strings.arealabel);
	local lines = {};
	if node.range ~= nil then lines[#lines + 1] = self.strings.level .. " " .. node.range; end
	lines[#lines + 1] = self.strings.finished .. ": " .. tostring(progress.done or 0) .. " / " .. tostring(progress.total or 0);
	self:AddDetailText(table.concat(lines, "\n"));
	self:Layout();
end

-- ---------------------------------------------------------------------- switch

function Window:SetProgress(completed, exact, running, level)
	self.completed = completed or false;
	self.progressExact = exact == true;
	self.running = running or false;
	self.level = tonumber(level) or false;
	if not self.completed and self.filter ~= "all" and self.filter ~= "running" then
		self.filter = "all";
	end
	self.treeCacheKey = false;
	if self:IsVisible() then
		self.stale = false;
		self:Rebuild();
		self:RefreshOpenFilterCounts();
	else
		self.stale = true;
	end
end

--- The visible text of the character switch. The small downward triangle marks
--- it as a list opener without adding another texture.
function Window:CharacterButtonText()
	if not self.characterName then return ""; end
	return tostring(self.strings.character or "Character") .. ": " .. tostring(self.characterName) .. " ▾";
end

--- Name of the shown character plus the known list; the switch is visible only
--- while more than one character is known. Refresh passes the new list each time.
function Window:SetCharacter(name, date, current, count, missing, names)
	self.characterName = name or false;
	self.characterDate = date or false;
	self.characterCurrent = current == true;
	self.characterMissing = missing == true;
	self.characterCount = tonumber(count) or 0;
	if type(names) == "table" then
		local list = {};
		for _, entry in ipairs(names) do
			if type(entry) == "string" and entry ~= "" then list[#list + 1] = entry; end
		end
		self.characterNames = list;
	elseif type(rawget(self, "characterNames")) ~= "table" then
		self.characterNames = self.characterName and { self.characterName } or {};
	end
	if self.characterButton ~= nil then self:Layout(); end
	local list = rawget(self, "characterListWindow");
	if list ~= nil and list:IsVisible() then
		self:FillCharacterList();
	end
end

function Window:BuildCharacterList()
	local dialog = MagicQuestLog.Frame(self.strings.characterchoose or self.strings.character);
	dialog:SetSize(240, 140);
	dialog:SetOpacity(1);
	dialog:SetMouseVisible(true);
	dialog:SetZOrder(320);
	dialog:SetVisible(false);
	self.characterListWindow = dialog;
	self.characterListRows = {};
	self.characterListOrder = {};
end

--- Fill the popup with one row per known name; the current one is marked.
function Window:FillCharacterList()
	if rawget(self, "characterListWindow") == nil then self:BuildCharacterList(); end
	local dialog = rawget(self, "characterListWindow");
	local names = {};
	for _, entry in ipairs(rawget(self, "characterNames") or {}) do names[#names + 1] = entry; end
	if #names == 0 and self.characterName then names[1] = self.characterName; end
	local rowHeight, gap, top = 24, 4, 34;
	dialog:SetSize(240, top + #names * (rowHeight + gap) + 8);
	local rows = rawget(self, "characterListRows");
	local used = {};
	for index, name in ipairs(names) do
		local row = rows[name];
		if row == nil then
			row = FlatButton(name);
			row:SetParent(dialog);
			row:SetFont(self.body);
			row:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
			row.Click = function()
				self:CloseCharacterList();
				local request = rawget(self, "ShowCharacterRequest");
				if type(request) == "function" then request(name); end
			end;
			rows[name] = row;
		end
		used[name] = true;
		row:SetText(name);
		row:SetSize(212, rowHeight);
		row:SetPosition(14, top + (index - 1) * (rowHeight + gap));
		row:SetActive(name == self.characterName);
		row:SetVisible(true);
	end
	for name, row in pairs(rows) do
		if not used[name] then row:SetVisible(false); end
	end
	self.characterListOrder = names;
end

function Window:OpenCharacterList()
	if self.characterCount <= 1 or not self.characterName then return; end
	self:FillCharacterList();
	local dialog = rawget(self, "characterListWindow");
	local display = Turbine.UI.Display;
	local left = self:GetLeft() + self.characterButton:GetLeft() + self.characterButton:GetWidth() - dialog:GetWidth();
	local top = self:GetTop() + ROW + 26 + 4;
	if display ~= nil and display.GetWidth ~= nil then
		left = math.min(left, display:GetWidth() - dialog:GetWidth() - 10);
		top = math.max(35, math.min(top, display:GetHeight() - dialog:GetHeight() - 10));
	end
	left = math.max(10, left);
	dialog:SetPosition(left, top);
	dialog:SetVisible(true);
	pcall(function() dialog:Activate(); end);
end

function Window:CloseCharacterList()
	local list = rawget(self, "characterListWindow");
	if list ~= nil then list:SetVisible(false); end
end

function Window:ToggleCharacterList()
	local list = rawget(self, "characterListWindow");
	if list ~= nil and list:IsVisible() then
		self:CloseCharacterList();
	else
		self:OpenCharacterList();
	end
end

function Window:SetContext(context)
	self.context = context or {};
	self.treeCacheKey = false;
	self:RefreshOpenFilterCounts();
end

-- ------------------------------------------------------------------ filter UI

--- How many dialog-controlled filters are active. The quick status switch
--- (open/running/done/all) is not one of them and never counts.
function Window:ActiveFilterCount()
	local count = 0;
	if self.filter == "available" then count = count + 1; end
	if self.minLevel or self.maxLevel then count = count + 1; end
	local questFilters = self.questFilters or {};
	if self.kind == "quests" then
		for _, key in ipairs({ "groupNone", "groupSmall", "groupFellowship" }) do
			if questFilters[key] == true then count = count + 1; end
		end
		for _, key in ipairs({ "mDaily", "mRepeatable", "mInstance", "mScaling" }) do
			if questFilters[key] == true then count = count + 1; end
		end
		for _, key in ipairs(Model.QuestTopics) do
			if (self.questTopics or {})[key] == true then count = count + 1; end
		end
	else
		local rewards = (self.deedFilters or {}).rewards or {};
		for _, key in ipairs({ "lp", "v", "t", "i" }) do
			if rewards[key] == true then count = count + 1; end
		end
		for _, key in ipairs(Model.DeedTypes) do
			if ((self.deedFilters or {}).types or {})[key] == true then count = count + 1; end
		end
		for _, key in ipairs(Model.DeedClasses) do
			if ((self.deedFilters or {}).classes or {})[key] == true then count = count + 1; end
		end
	end
	return count;
end

--- Label of the one header opener: "Filter …" or "Filter (n) …".
function Window:UpdateFilterButton()
	local button = rawget(self, "questFilterButton");
	if button == nil then return; end
	local count = self:ActiveFilterCount();
	local text = self.strings.questfilter or "Filter …";
	if count > 0 then
		local base = string.gsub(text, "%s*…%s*$", "");
		text = base .. " (" .. tostring(count) .. ") …";
	end
	button:SetText(text);
	button:SetActive(count > 0);
end

function Window:FacetSelected(group, key)
	if group == "topic" then return (self.questTopics or {})[key] == true; end
	if group == "type" then return (self.deedFilters.types or {})[key] == true; end
	if group == "class" then return (self.deedFilters.classes or {})[key] == true; end
	return false;
end

function Window:SetFacetSelected(group, key, value)
	local target;
	if group == "topic" then
		if type(self.questTopics) ~= "table" then self.questTopics = {}; end
		target = self.questTopics;
	elseif group == "type" then
		if type(self.deedFilters.types) ~= "table" then self.deedFilters.types = {}; end
		target = self.deedFilters.types;
	elseif group == "class" then
		if type(self.deedFilters.classes) ~= "table" then self.deedFilters.classes = {}; end
		target = self.deedFilters.classes;
	else
		return;
	end
	if value == true then target[key] = true; else target[key] = nil; end
end

function Window:SaveFacetSettings()
	local settingsNow = MagicQuestLog.Settings.Get();
	settingsNow.questTopics = self.questTopics;
	settingsNow.deedFilters = self.deedFilters;
	MagicQuestLog.Settings.Save();
end

--- Options offered by the filter dialog: every value occurring in the loaded
--- catalog from tp (quests), ty and cl (deeds), each with its localized label
--- and in the order Model.QuestTopics / DeedTypes / DeedClasses define.
function Window:FacetOptions()
	local options = {};
	local records = self:Catalog();
	if self.kind == "quests" then
		local present = {};
		for _, record in ipairs(records) do if record.tp ~= nil then present[record.tp] = true; end end
		for _, key in ipairs(Model.QuestTopics) do
			if present[key] then
				options[#options + 1] = { group = "topic", key = key,
					label = (self.strings.topicNames or {})[key] or key };
			end
		end
	else
		local presentType, presentClass = {}, {};
		for _, record in ipairs(records) do
			if record.ty ~= nil then presentType[record.ty] = true; end
			if type(record.cl) == "string" and record.cl ~= "" then presentClass[record.cl] = true; end
		end
		for _, key in ipairs(Model.DeedTypes) do
			if presentType[key] then
				options[#options + 1] = { group = "type", key = key,
					label = (self.strings.deedTypeNames or {})[key] or key };
			end
		end
		for _, key in ipairs(Model.DeedClasses) do
			if presentClass[key] then
				options[#options + 1] = { group = "class", key = key,
					label = (self.strings.classNames or {})[key] or key };
			end
		end
	end
	return options;
end

--- Counts for one facet group with every other active filter, status, search
--- and the selected tree branch applied. The group's own selection is skipped
--- so each option counts the entries it would show. An optional state table
--- carries the dialog's draft values for the dialog's live counts; without it
--- the applied window state is used, exactly as before.
function Window:FacetCountsMany(specs, state)
	local state = state or {};
	local function value(key, fallback)
		local found = state[key];
		if found == nil then return fallback; end
		return found;
	end
	local scopeNode = self.areaPath and self.areaNodes[self.areaPath] or nil;
	local scopeKey = scopeNode and scopeNode.key or nil;
	local facets, results = {}, {};
	for index, spec in ipairs(specs) do
		local counts = {};
		facets[index] = { skip = spec.skip, field = spec.field, counts = counts, scopeKey = scopeKey };
		results[index] = counts;
	end
	local kind = value("kind", self.kind);
	local filter = value("filter", self.filter);
	local questFilters = value("questFilters", self.kind == "quests" and self.questFilters or nil);
	local questTopics = value("questTopics", self.kind == "quests" and self.questTopics or nil);
	local deedFilters = value("deedFilters", self.kind == "deeds" and self.deedFilters or nil);
	Model.Build(self:Catalog(), value("query", self.query), self.strings,
		value("completed", self.completed or nil), value("context", self.context), {
		filter = filter, level = value("level", self.level or nil), running = value("running", self.running or nil),
		minLevel = value("minLevel", self.minLevel or nil), maxLevel = value("maxLevel", self.maxLevel or nil),
		kind = kind,
		questFilters = kind == "quests" and questFilters or nil,
		questTopics = kind == "quests" and questTopics or nil,
		deedFilters = kind == "deeds" and deedFilters or nil,
		available = value("available", filter == "available") == true,
		facets = facets,
	});
	return results;
end

function Window:FacetCounts(skip, field, state)
	local results = self:FacetCountsMany({ { skip = skip, field = field } }, state);
	return results[1];
end

--- One clickable check row of the filter dialog: a drawn box, the localized
--- label and, for a facet option, a right-aligned hit count.
function Window:MakeFilterCheckRow(dialog, text, width, withCount, onChange)
	local root = Turbine.UI.Control();
	root:SetParent(dialog);
	root:SetSize(width, 22);
	root:SetMouseVisible(true);
	local box = Solid(root, Theme.EdgeLight);
	box:SetPosition(0, 4);
	box:SetSize(13, 13);
	local fill = Solid(box, Theme.Accent);
	fill:SetPosition(2, 2);
	fill:SetSize(9, 9);
	fill:SetVisible(false);
	local countWidth = withCount and 52 or 0;
	local label = makeLabel(root, self.small, Theme.Text, text);
	label:SetPosition(19, 0);
	label:SetSize(math.max(20, width - 19 - countWidth), 22);
	label:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	label:SetMultiline(false);
	root.label, root.box, root.boxFill = label, box, fill;
	root.countWidth = countWidth;
	if withCount then
		local count = makeLabel(root, self.small, Theme.Weak, "0");
		count:SetPosition(width - countWidth, 0);
		count:SetSize(countWidth, 22);
		count:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
		count:SetMultiline(false);
		root.count = count;
	end
	root.checked = false;
	local function paint()
		fill:SetVisible(root.checked == true);
		label:SetForeColor(root.checked and Theme.Accent or Theme.Text);
	end
	function root:SetChecked(checked, silent)
		self.checked = checked == true;
		paint();
		if not silent and onChange ~= nil and not self.filterPreparing then onChange(self); end
	end
	function root:IsChecked() return self.checked == true; end
	function root:SetText(value) label:SetText(value or ""); end
	function root:GetText()
		local base = label:GetText();
		if self.count ~= nil then return base .. "   " .. tostring(self.count:GetText()); end
		return base;
	end
	function root:SetCount(number)
		number = tonumber(number) or 0;
		self.countValue = number;
		if self.count ~= nil then self.count:SetText(tostring(number)); end
	end
	function root:GetCount() return self.countValue end
	root.Click = function() root:SetChecked(not root.checked); end;
	root.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		root.Click();
	end;
	root.filterPreparing = false;
	paint();
	return root;
end

function Window:BuildFilterWindow()
	local dialog = MagicQuestLog.Frame(self.strings.questfiltertitle);
	dialog:SetSize(720, 420);
	dialog:SetOpacity(1);
	dialog:SetMouseVisible(true);
	dialog:SetZOrder(300);
	dialog:SetVisible(false);
	self.questFilterWindow = dialog;
	self.filterDialog = dialog;
	self.questFilterChecks = {};
	self.rewardChecks = {};
	self.filterFacetRows = {};
	self.filterFacetRowPool = {};
	self.filterRows = { topic = {}, type = {}, class = {} };
	self.filterClearButtons = {};
	self.filterPreparing = false;

	local function heading(text, left, top, width)
		local control = makeLabel(dialog, self.body, self.trim, text);
		control:SetPosition(left, top);
		control:SetSize(width, 20);
		control:SetMultiline(false);
		return control;
	end
	local function smallLabel(text, left, top, width)
		local control = makeLabel(dialog, self.small, self.dim, text);
		control:SetPosition(left, top);
		control:SetSize(width, 22);
		control:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
		control:SetMultiline(false);
		return control;
	end
	local function changed()
		if self.filterPreparing then return; end
		self:UpdateFilterCounts();
	end
	local function checkRow(text, width)
		return self:MakeFilterCheckRow(dialog, text, width, false, changed);
	end

	local LEFT = 18;
	local LEFT_W = 310;
	local RIGHT_X = 346;
	local RIGHT_W = 356;
	local TOP = 34;
	self.filterLayout = { left = LEFT, leftWidth = LEFT_W, right = RIGHT_X, rightWidth = RIGHT_W, top = TOP };

	self.filterGeneralHeading = heading(self.strings.general, LEFT, TOP, LEFT_W);
	self.filterRequirements = checkRow(self.strings.filteravailable, LEFT_W);
	self.filterGroupHeading = heading(self.strings.filtergroup, LEFT, TOP, LEFT_W);
	local groups = {
		{ "groupNone", self.strings.filtergroupnone },
		{ "groupSmall", self.strings.filtersmall },
		{ "groupFellowship", self.strings.filterfellowship },
	};
	self.filterGroupOrder = {};
	for _, entry in ipairs(groups) do
		local row = checkRow(entry[2], LEFT_W);
		self.questFilterChecks[entry[1]] = row;
		self.filterGroupOrder[#self.filterGroupOrder + 1] = { key = entry[1], row = row };
	end
	self.filterMeritHeading = heading(self.strings.filtermerits, LEFT, TOP, LEFT_W);
	self.filterMeritOrder = {};
	for _, entry in ipairs({
		{ "mDaily", self.strings.daily }, { "mRepeatable", self.strings.repeatable },
		{ "mInstance", self.strings.instance }, { "mScaling", self.strings.scaled },
	}) do
		local row = checkRow(entry[2], LEFT_W);
		self.questFilterChecks[entry[1]] = row;
		self.filterMeritOrder[#self.filterMeritOrder + 1] = { key = entry[1], row = row };
	end
	self.filterLevelHeading = heading(self.strings.filterlevel, LEFT, TOP, LEFT_W);
	self.filterLevelFromLabel = smallLabel(self.strings.filterlevelfrom, LEFT, TOP, 32);
	self.filterLevelFrom = Turbine.UI.Lotro.TextBox();
	self.filterLevelFrom:SetParent(dialog);
	self.filterLevelFrom:SetFont(self.body);
	self.filterLevelFrom:SetMultiline(false);
	self.filterLevelToLabel = smallLabel(self.strings.filterlevelto, LEFT, TOP, 26);
	self.filterLevelTo = Turbine.UI.Lotro.TextBox();
	self.filterLevelTo:SetParent(dialog);
	self.filterLevelTo:SetFont(self.body);
	self.filterLevelTo:SetMultiline(false);
	for _, field in ipairs({ self.filterLevelFrom, self.filterLevelTo }) do
		field.TextChanged = function()
			if self.filterPreparing or self.filterLevelSyncing then return; end
			self:UpdateFilterCounts();
		end;
	end

	self.filterRewardHeading = heading(self.strings.rewards, LEFT, TOP, LEFT_W);
	self.filterRewardOrder = {};
	for _, entry in ipairs({ { "lp", self.strings.rewardpoints }, { "v", self.strings.virtue },
		{ "t", self.strings.rewardtitle }, { "i", self.strings.rewarditem } }) do
		local row = checkRow(entry[2], LEFT_W);
		self.rewardChecks[entry[1]] = row;
		self.filterRewardOrder[#self.filterRewardOrder + 1] = { key = entry[1], row = row };
	end

	self.filterTopicHeading = heading(self.strings.topiclabel, RIGHT_X, TOP, RIGHT_W - 116);
	self.filterTypeHeading = heading(self.strings.deedtypelabel, RIGHT_X, TOP, RIGHT_W - 116);
	self.filterClassHeading = heading(self.strings.classlabel, RIGHT_X, TOP, RIGHT_W - 116);
	for _, group in ipairs({ "topic", "type", "class" }) do
		local clear = FlatButton(self.strings.allclear or "Clear all");
		clear:SetParent(dialog);
		clear:SetSize(110, 22);
		clear:SetFont(self.small);
		self.filterClearButtons[group] = clear;
		clear.Click = function()
			self.filterPreparing = true;
			for _, row in ipairs(self.filterFacetRows) do
				if row.group == group then row:SetChecked(false, true); end
			end
			self.filterPreparing = false;
			self:UpdateFilterCounts(group);
		end;
	end

	self.filterReset = FlatButton(self.strings.filterreset);
	self.filterReset:SetParent(dialog);
	self.filterReset:SetSize(110, 24);
	self.filterReset:SetFont(self.body);
	self.filterApply = FlatButton(self.strings.filterapply);
	self.filterApply:SetParent(dialog);
	self.filterApply:SetSize(110, 24);
	self.filterApply:SetFont(self.body);
	self.filterHint = makeLabel(dialog, self.small, self.dim, self.strings.filterhint);
	self.filterHint:SetMultiline(true);

	self.filterReset.Click = function()
		self.filterPreparing = true;
		self.filterRequirements:SetChecked(false, true);
		for _, control in pairs(self.questFilterChecks) do control:SetChecked(false, true); end
		for _, control in pairs(self.rewardChecks) do control:SetChecked(false, true); end
		for _, row in ipairs(self.filterFacetRows) do row:SetChecked(false, true); end
		self.filterLevelSyncing = true;
		self.filterLevelFrom:SetText("");
		self.filterLevelTo:SetText("");
		self.filterLevelSyncing = false;
		self.filterPreparing = false;
		self:UpdateFilterCounts();
	end;
	self.filterApply.Click = function()
		local settingsNow = MagicQuestLog.Settings.Get();
		if self.kind == "quests" then
			for key, control in pairs(self.questFilterChecks) do
				self.questFilters[key] = control:IsChecked() == true;
				settingsNow.questFilters[key] = self.questFilters[key];
			end
			local topics = {};
			for _, row in ipairs(self.filterFacetRows) do
				if row.group == "topic" and row:IsChecked() then topics[row.key] = true; end
			end
			self.questTopics = topics;
			settingsNow.questTopics = topics;
			if self.filterRequirements:IsChecked() and self.completed then self.filter = "available";
			elseif self.filter == "available" then self.filter = "all"; end
		else
			local rewards = {};
			for key, control in pairs(self.rewardChecks) do
				if control:IsChecked() then rewards[key] = true; end
			end
			self.deedFilters.rewards = rewards;
			self.deedFilters.types = self:DialogFacetValues("type");
			self.deedFilters.classes = self:DialogFacetValues("class");
			settingsNow.deedFilters = self.deedFilters;
		end
		settingsNow.filter = self.filter;
		self.minLevel, self.maxLevel = self:LevelBounds(self.filterLevelFrom:GetText(), self.filterLevelTo:GetText());
		settingsNow.minLevel = self.minLevel or nil;
		settingsNow.maxLevel = self.maxLevel or nil;
		MagicQuestLog.Settings.Save();
		self:SyncLevel();
		dialog:SetVisible(false);
		self.treeCacheKey = false;
		self:RequestRebuild();
	end;

	dialog.VisibleChanged = function()
		if not dialog:IsVisible() then return; end
		if self.filterDialogPreparing then return; end
		self:PrepareFilterDialog();
	end;
end

--- Values currently ticked in one dialog facet group.
function Window:DialogFacetValues(group)
	local values = {};
	for _, row in ipairs(self.filterFacetRows or {}) do
		if row.group == group and row:IsChecked() then values[row.key] = true; end
	end
	return values;
end

--- The dialog's draft state for live counts: everything the dialog controls
--- is read from its controls, while search, status, character context and the
--- selected area stay the applied window state.
function Window:DialogState()
	local state = {
		query = self.query, level = self.level or false, running = self.running or false,
		completed = self.completed or nil, context = self.context, kind = self.kind,
	};
	local requirements = self.filterRequirements ~= nil and self.filterRequirements:IsChecked() == true;
	local available = self.kind == "quests" and requirements and self.completed ~= false and self.completed ~= nil;
	local filter = self.filter;
	if filter == "available" then
		filter = available and "available" or "all";
	elseif available then
		filter = "available";
	end
	state.filter = filter;
	state.available = filter == "available";
	if self.kind == "quests" then
		local questFilters = {};
		for key, flag in pairs(self.questFilters or {}) do questFilters[key] = flag; end
		for key, control in pairs(self.questFilterChecks or {}) do
			questFilters[key] = control:IsChecked() == true;
		end
		state.questFilters = questFilters;
		state.questTopics = self:DialogFacetValues("topic");
		state.deedFilters = nil;
	else
		local rewards = {};
		for key, control in pairs(self.rewardChecks or {}) do
			if control:IsChecked() then rewards[key] = true; end
		end
		state.deedFilters = {
			types = self:DialogFacetValues("type"),
			classes = self:DialogFacetValues("class"),
			rewards = rewards,
		};
		state.questFilters = nil;
		state.questTopics = nil;
	end
	local low, high = self:LevelBounds(
		self.filterLevelFrom ~= nil and self.filterLevelFrom:GetText() or "",
		self.filterLevelTo ~= nil and self.filterLevelTo:GetText() or "");
	state.minLevel = low or false;
	state.maxLevel = high or false;
	return state;
end

--- True while the filter dialog is visible. Outer state changes (status,
--- search, level, area, chips) refresh its live numbers from the draft controls,
--- so pending choices survive and the counts always match the current lens.
function Window:FilterDialogOpen()
	local dialog = rawget(self, "questFilterWindow");
	return dialog ~= nil and dialog:IsVisible() == true;
end

function Window:RefreshOpenFilterCounts()
	if not self:FilterDialogOpen() then return; end
	if self.filterPreparing or self.filterDialogPreparing then return; end
	self:UpdateFilterCounts();
end

--- Keep the dialog's level draft in line with an outer level change unless the
--- player edited those fields to a pending value.
function Window:SyncFilterDialogLevel()
	local low, high = self:LevelBounds(
		self.filterLevelFrom ~= nil and self.filterLevelFrom:GetText() or "",
		self.filterLevelTo ~= nil and self.filterLevelTo:GetText() or "");
	local baseLow = self.filterDialogLevelBaseLow or false;
	local baseHigh = self.filterDialogLevelBaseHigh or false;
	if self:FilterDialogOpen() and low == baseLow and high == baseHigh then
		self.filterLevelSyncing = true;
		self.filterLevelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
		self.filterLevelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
		self.filterLevelSyncing = false;
	end
	self.filterDialogLevelBaseLow = self.minLevel or false;
	self.filterDialogLevelBaseHigh = self.maxLevel or false;
end

--- Recalculate the facet hit numbers from the dialog's draft without touching
--- the tree or the middle list; only "Apply" rebuilds.
function Window:UpdateFilterCounts(changedGroup)
	if self.filterPreparing then return; end
	local state = self:DialogState();
	if self.kind == "quests" then
		-- Topic counts skip the topic group itself, so ticking a topic row cannot
		-- change any number in the dialog. Other controls still recalculate once.
		if changedGroup == "topic" then return; end
		local counts = self:FacetCounts("topics", "tp", state);
		for _, row in ipairs(self.filterFacetRows or {}) do
			if row.group == "topic" then row:SetCount(counts[row.key] or 0); end
		end
	else
		-- Deed type counts skip the type group and class counts skip the class
		-- group: toggling one group only changes the other group's numbers.
		-- When both need new numbers, one combined pass counts both groups.
		local wantTypes = changedGroup ~= "type";
		local wantClasses = changedGroup ~= "class";
		if not wantTypes and not wantClasses then return; end
		local specs = {};
		if wantTypes then specs[#specs + 1] = { skip = "types", field = "ty" }; end
		if wantClasses then specs[#specs + 1] = { skip = "classes", field = "cl" }; end
		local results = self:FacetCountsMany(specs, state);
		local typeCounts, classCounts = {}, {};
		local position = 0;
		if wantTypes then position = position + 1; typeCounts = results[position] or {}; end
		if wantClasses then position = position + 1; classCounts = results[position] or {}; end
		for _, row in ipairs(self.filterFacetRows or {}) do
			if row.group == "type" and wantTypes then row:SetCount(typeCounts[row.key] or 0);
			elseif row.group == "class" and wantClasses then row:SetCount(classCounts[row.key] or 0); end
		end
	end
end

--- Reuse or create one option row; rows beyond the current kind are hidden.
function Window:EnsureFilterFacetRow(index)
	local pool = self.filterFacetRowPool;
	local row = pool[index];
	if row == nil then
		row = self:MakeFilterCheckRow(self.questFilterWindow, "", self.filterLayout.rightWidth, true, function(changed)
			if changed.filterPreparing then return; end
			self:UpdateFilterCounts(changed.group);
		end);
		pool[index] = row;
	end
	return row;
end

function Window:PrepareFilterDialog()
	local dialog = rawget(self, "questFilterWindow");
	if dialog == nil then return; end
	self.filterPreparing = true;
	local quests = self.kind == "quests";
	dialog:SetTitle(self.strings.questfiltertitle .. " – " .. self.strings[self.kind]);
	self.filterGeneralHeading:SetVisible(true);
	self.filterRequirements:SetVisible(quests and self.completed ~= false);
	self.filterRequirements:SetChecked(quests and self.completed ~= false and self.filter == "available", true);
	self.filterGroupHeading:SetVisible(quests);
	for _, entry in ipairs(self.filterGroupOrder) do
		entry.row:SetVisible(quests);
		entry.row:SetChecked(quests and self.questFilters[entry.key] == true, true);
	end
	self.filterMeritHeading:SetVisible(quests);
	for _, entry in ipairs(self.filterMeritOrder) do
		entry.row:SetVisible(quests);
		entry.row:SetChecked(quests and self.questFilters[entry.key] == true, true);
	end
	self.filterLevelHeading:SetVisible(true);
	self.filterRewardHeading:SetVisible(not quests);
	for _, entry in ipairs(self.filterRewardOrder) do
		entry.row:SetVisible(not quests);
		entry.row:SetChecked(not quests and (self.deedFilters.rewards or {})[entry.key] == true, true);
	end
	self.filterLevelSyncing = true;
	self.filterLevelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
	self.filterLevelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
	self.filterLevelSyncing = false;
	self.filterDialogLevelBaseLow = self.minLevel or false;
	self.filterDialogLevelBaseHigh = self.maxLevel or false;

	self.filterFacetRows = {};
	self.filterRows = { topic = {}, type = {}, class = {} };
	local options = self:FacetOptions();
	local pool = self.filterFacetRowPool;
	for index, option in ipairs(options) do
		local row = self:EnsureFilterFacetRow(index);
		row.group, row.key = option.group, option.key;
		row:SetText(option.label);
		row:SetCount(0);
		row:SetChecked(self:FacetSelected(option.group, option.key), true);
		row:SetVisible(true);
		self.filterFacetRows[#self.filterFacetRows + 1] = row;
		self.filterRows[option.group][option.key] = row;
	end
	for index = #options + 1, #pool do
		pool[index]:SetVisible(false);
	end
	local groupCounts = { topic = 0, type = 0, class = 0 };
	for _, row in ipairs(self.filterFacetRows) do
		groupCounts[row.group] = (groupCounts[row.group] or 0) + 1;
	end
	for group, clear in pairs(self.filterClearButtons) do
		clear:SetVisible((groupCounts[group] or 0) > 0);
	end
	self.filterTopicHeading:SetVisible(quests and groupCounts.topic > 0);
	self.filterTypeHeading:SetVisible(not quests and groupCounts.type > 0);
	self.filterClassHeading:SetVisible(not quests and groupCounts.class > 0);
	self.filterPreparing = false;
	self:LayoutFilterDialog();
	self:UpdateFilterCounts();
end

--- Lay out the dialog for the current kind and the number of options, growing
--- its height with the content so DE/EN/FR labels keep their room.
function Window:LayoutFilterDialog()
	local dialog = self.questFilterWindow;
	if dialog == nil then return; end
	local L = self.filterLayout;
	local LEFT, LEFT_W, RIGHT_X, RIGHT_W, TOP = L.left, L.leftWidth, L.right, L.rightWidth, L.top;
	local W = 720;
	local quests = self.kind == "quests";
	local STEP, ROW_H = 23, 22;
	local contentBottom = TOP;

	-- Left column: general heading, requirements, groups, merits, level band.
	local y = TOP;
	self.filterGeneralHeading:SetPosition(LEFT, y);
	self.filterGeneralHeading:SetSize(LEFT_W, 20);
	y = y + 22;
	self.filterRequirements:SetPosition(LEFT, y);
	self.filterRequirements:SetSize(LEFT_W, ROW_H);
	y = y + ROW_H + 12;
	if quests then
		self.filterGroupHeading:SetPosition(LEFT, y);
		self.filterGroupHeading:SetSize(LEFT_W, 20);
		y = y + 22;
		for _, entry in ipairs(self.filterGroupOrder) do
			entry.row:SetPosition(LEFT, y);
			entry.row:SetSize(LEFT_W, ROW_H);
			y = y + STEP;
		end
		y = y + 10;
		self.filterMeritHeading:SetPosition(LEFT, y);
		self.filterMeritHeading:SetSize(LEFT_W, 20);
		y = y + 22;
		for _, entry in ipairs(self.filterMeritOrder) do
			entry.row:SetPosition(LEFT, y);
			entry.row:SetSize(LEFT_W, ROW_H);
			y = y + STEP;
		end
		y = y + 10;
	end
	self.filterLevelHeading:SetPosition(LEFT, y);
	self.filterLevelHeading:SetSize(LEFT_W, 20);
	y = y + 24;
	self.filterLevelFromLabel:SetPosition(LEFT, y);
	self.filterLevelFromLabel:SetSize(32, ROW_H);
	self.filterLevelFrom:SetPosition(LEFT + 34, y - 1);
	self.filterLevelFrom:SetSize(56, ROW_H + 2);
	self.filterLevelToLabel:SetPosition(LEFT + 100, y);
	self.filterLevelToLabel:SetSize(26, ROW_H);
	self.filterLevelTo:SetPosition(LEFT + 128, y - 1);
	self.filterLevelTo:SetSize(56, ROW_H + 2);
	y = y + ROW_H;
	if not quests then
		y = y + 16;
		self.filterRewardHeading:SetPosition(LEFT, y);
		self.filterRewardHeading:SetSize(LEFT_W, 20);
		y = y + 22;
		for _, entry in ipairs(self.filterRewardOrder) do
			entry.row:SetPosition(LEFT, y);
			entry.row:SetSize(LEFT_W, ROW_H);
			y = y + STEP;
		end
	end
	contentBottom = math.max(contentBottom, y);

	-- Right column: topic (quests) or deed type and class, each with its
	-- heading and "Clear all" in the heading row.
	local rightY = TOP;
	local function placeGroup(rows, headingControl, clearKey, list)
		if #list == 0 then return rightY; end
		headingControl:SetPosition(RIGHT_X, rightY);
		headingControl:SetSize(RIGHT_W - 116, 20);
		local clear = self.filterClearButtons[clearKey];
		clear:SetPosition(RIGHT_X + RIGHT_W - 110, rightY - 1);
		clear:SetSize(110, ROW_H);
		rightY = rightY + 24;
		for _, row in ipairs(list) do
			row:SetPosition(RIGHT_X, rightY);
			row:SetSize(RIGHT_W, ROW_H);
			rightY = rightY + STEP;
		end
		return rightY;
	end
	if quests then
		local topicRows = {};
		for _, row in ipairs(self.filterFacetRows) do topicRows[#topicRows + 1] = row; end
		rightY = placeGroup("topic", self.filterTopicHeading, "topic", topicRows);
	else
		local typeRows, classRows = {}, {};
		for _, row in ipairs(self.filterFacetRows) do
			if row.group == "type" then typeRows[#typeRows + 1] = row;
			elseif row.group == "class" then classRows[#classRows + 1] = row; end
		end
		rightY = placeGroup("type", self.filterTypeHeading, "type", typeRows);
		if #classRows > 0 then rightY = rightY + 10; end
		rightY = placeGroup("class", self.filterClassHeading, "class", classRows);
	end
	contentBottom = math.max(contentBottom, rightY);

	local hintY = contentBottom + 10;
	local hintW = W - 36;
	local hintH = self:TextHeight(self.strings.filterhint, hintW, 96);
	self.filterHint:SetPosition(18, hintY);
	self.filterHint:SetSize(hintW, hintH);
	local buttonY = hintY + hintH + 10;
	self.filterReset:SetPosition(18, buttonY);
	self.filterReset:SetSize(110, 24);
	self.filterApply:SetPosition(W - 18 - 110, buttonY);
	self.filterApply:SetSize(110, 24);
	local dialogHeight = buttonY + 24 + 16;
	dialog:SetSize(W, dialogHeight);
end

function Window:OpenQuestFilter()
	if self.questFilterWindow == nil then self:BuildFilterWindow(); end
	self.filterDialogPreparing = true;
	self:PrepareFilterDialog();
	local dialog = self.questFilterWindow;
	local display = Turbine.UI.Display;
	local left = self:GetLeft() + math.floor((self:GetWidth() - dialog:GetWidth()) / 2);
	local top = self:GetTop() + 52;
	left = math.max(10, math.min(left, display:GetWidth() - dialog:GetWidth() - 10));
	top = math.max(35, math.min(top, display:GetHeight() - dialog:GetHeight() - 10));
	dialog:SetPosition(left, top);
	dialog:SetVisible(true);
	self.filterDialogPreparing = false;
	pcall(function() dialog:Activate(); end);
end

--- The chips row names what narrows the list, each removable on its own.
function Window:RenderChips()
	local chips = {};
	if self.filter == "available" then
		chips[#chips + 1] = { label = self.strings.filteravailable,
			clear = function() self:SetFilter("all"); end };
	elseif self.filter ~= "all" then
		chips[#chips + 1] = { label = self.strings["filter" .. tostring(self.filter)] or tostring(self.filter),
			clear = function() self:SetFilter("all"); end };
	end
	if self.minLevel or self.maxLevel then
		local low = self.minLevel and tostring(self.minLevel) or "…";
		local high = self.maxLevel and tostring(self.maxLevel) or "…";
		chips[#chips + 1] = { label = (self.strings.filterlevel or "Stufe") .. " " .. low .. "–" .. high,
			clear = function() self:ApplyLevel("", ""); end };
	end
	local function facetChip(group, key, label)
		chips[#chips + 1] = { label = label, clear = function()
			self:SetFacetSelected(group, key, false);
			self:SaveFacetSettings();
			self.treeCacheKey = false;
			self:RequestRebuild();
		end };
	end
	if self.kind == "quests" then
		for _, group in ipairs({ { "groupNone", self.strings.filtergroupnone },
			{ "groupSmall", self.strings.filtersmall }, { "groupFellowship", self.strings.filterfellowship } }) do
			local key = group[1];
			if self.questFilters[key] then
				chips[#chips + 1] = { label = group[2], clear = function()
					self.questFilters[key] = false;
					MagicQuestLog.Settings.Save();
					self.treeCacheKey = false;
					self:RequestRebuild();
				end };
			end
		end
		for _, merit in ipairs({
			{ key = "mDaily", label = self.strings.daily }, { key = "mRepeatable", label = self.strings.repeatable },
			{ key = "mInstance", label = self.strings.instance }, { key = "mScaling", label = self.strings.scaled },
		}) do
			if self.questFilters[merit.key] == true then
				local key = merit.key;
				chips[#chips + 1] = { label = tostring(merit.label), clear = function()
					self.questFilters[key] = false;
					MagicQuestLog.Settings.Save();
					self.treeCacheKey = false;
					self:RequestRebuild();
				end };
			end
		end
		for _, key in ipairs(Model.QuestTopics) do
			if self.questTopics[key] == true then
				facetChip("topic", key, (self.strings.topicNames or {})[key] or key);
			end
		end
	end
	if self.kind == "deeds" then
		local rewards = self.deedFilters.rewards or {};
		local rewardLabels = { lp = self.strings.rewardpoints, v = self.strings.virtue,
			t = self.strings.rewardtitle, i = self.strings.rewarditem };
		local keys = {};
		for key, flag in pairs(rewards) do if flag == true then keys[#keys + 1] = tostring(key); end end
		table.sort(keys);
		for _, key in ipairs(keys) do
			chips[#chips + 1] = { label = rewardLabels[key] or key, clear = function()
				rewards[key] = false;
				MagicQuestLog.Settings.Save();
				self.treeCacheKey = false;
				self:RequestRebuild();
			end };
		end
		for _, key in ipairs(Model.DeedTypes) do
			if (self.deedFilters.types or {})[key] == true then
				facetChip("type", key, (self.strings.deedTypeNames or {})[key] or key);
			end
		end
		for _, key in ipairs(Model.DeedClasses) do
			if (self.deedFilters.classes or {})[key] == true then
				local label = (self.strings.classNames or {})[key] or key;
				facetChip("class", key, (self.strings.classlabel or "Class") .. ": " .. label);
			end
		end
	end
	for index, chip in ipairs(chips) do
		local button = self.chipButtons[index];
		if button == nil then break; end;
		button:SetText("× " .. chip.label);
		button:SetVisible(true);
		button.Click = chip.clear;
	end
	for index = #chips + 1, #self.chipButtons do
		local button = self.chipButtons[index];
		button:SetVisible(false);
		button.Click = nil;
	end
	self:UpdateFilterButton();
	self:Layout();
end
