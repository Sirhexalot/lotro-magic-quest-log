import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Class";
import "MagicQuestLog.Model";
import "MagicQuestLog.Strings";
import "MagicQuestLog.Settings";
import "MagicQuestLog.Theme";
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
	mappin = 18, closed = 11, open = 11, todo = 12, done = 12, todobig = 18, donebig = 18 };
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
	image:SetBackground(resource);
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

-- Docked tabs on the left edge: tall enough to read, attached to the window.
local TAB_WIDTH = 150;
local TAB_HEIGHT = 34;
local TAB_PAD = 5;

-- The four states the window shows. Requirements are a filter setting, not a state.
local STATUSES = { "open", "running", "done", "all" };
-- Entries are added in pages; the rest arrives on request instead of on startup.
local PAGE = 120;

--- Docked tab: icon and label, no right edge so it reads as attached to the frame.
local function makeTab(parent, text, icon)
	local root = Turbine.UI.Control();
	root:SetParent(parent);
	root:SetSize(TAB_WIDTH, TAB_HEIGHT);
	root:SetMouseVisible(true);
	local fill = Solid(root, Theme.Surface);
	fill:SetSize(root:GetWidth(), TAB_HEIGHT);
	local edges = {};
	for index = 1, 3 do
		edges[index] = rule(root, Theme.Border);
		if index == 3 then edges[index]:SetWidth(1); edges[index]:SetHeight(TAB_HEIGHT); end
	end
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

	local tab = { root = root, fill = fill, bar = bar, label = label, image = image, active = false, hovered = false };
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

function Window:Constructor(strings, catalogs)
	MagicQuestLog.Frame.Constructor(self, strings.title);
	self.strings = strings;
	self.catalogs = catalogs;
	self.kind = "quests";
	self.query = "";
	self.expanded = {};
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
	self.command = false;
	self.showObjectives = false;
	self.treeCacheKey = false;
	self.pendingWork = false;
	self.pendingWorkAt = 0;
	self.pendingQuery = false;
	self.pendingQueryAt = 0;
	self.pendingLevel = false;
	self.pendingLevelAt = 0;
	self.rulerWorks = "unknown";
	self.lineHeight = "unknown";
	self.detailStrings = {};
	self.rewardSlots = {};

	local stored = MagicQuestLog.Settings.Get();
	self.filter = stored.filter or "all";
	self.minLevel = tonumber(stored.minLevel) or false;
	self.maxLevel = tonumber(stored.maxLevel) or false;
	self.questFilters = stored.questFilters or {};
	self.deedFilters = stored.deedFilters or { kinds = {}, rewards = {} };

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

	-- Ruler for wrapped text. A label reports no text metrics, but a label bound to
	-- a vertical scroll bar reports overflow: the bar is visible only while the
	-- text is taller than the label. Nothing is estimated unless that turns out to
	-- be unavailable, and the field is a string so an unset value cannot look like
	-- a working ruler.
	self.ruler = makeLabel(self, self.body, self.trim);
	self.ruler:SetMultiline(true);
	self.ruler:SetPosition(0, 0);
	self.ruler:SetSize(LINE, LINE);
	self.ruler:SetOpacity(0);
	self.rulerBar = Turbine.UI.Lotro.ScrollBar();
	self.rulerBar:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.rulerBar:SetParent(self);
	self.rulerBar:SetSize(12, LINE);
	self.rulerBar:SetPosition(0, 0);
	self.rulerBar:SetOpacity(0);
	self.ruler:SetVerticalScrollBar(self.rulerBar);

	local width, height = 1080, 660;
	local display = Turbine.UI.Display;
	width = math.min(width, display:GetWidth() - 40);
	height = math.min(height, display:GetHeight() - 40);
	local left = stored.windowLeft or math.floor((display:GetWidth() - width) / 2);
	local top = stored.windowTop or math.floor((display:GetHeight() - height) / 2);
	-- The docked tabs hang left of the window, so the window never moves so far
	-- left that they would leave the screen.
	self.dragLimitLeft = TAB_WIDTH + 4;
	left = math.max(self.dragLimitLeft, math.min(left, display:GetWidth() - width));
	top = math.max(0, math.min(top, display:GetHeight() - height));
	self:SetSize(width, height);
	self:SetPosition(left, top);
	self:SetOpacity(1);
	self:SetMouseVisible(true);
	self:SetVisible(stored.windowVisible);
	MagicQuestLog.Frame.Layout(self);

	-- Docked tabs: their own small window so they can sit outside the frame while
	-- still moving with it.
	self.tabs = Tabs();
	self.tabs:SetSize(TAB_WIDTH, TAB_HEIGHT * 2);
	self.tabs:SetMouseVisible(false);
	self.tabPlate = Solid(self.tabs, Theme.Background);
	self.tabPlate:SetSize(TAB_WIDTH, TAB_HEIGHT * 2);
	local plateEdge = Solid(self.tabPlate, Theme.Border);
	plateEdge:SetPosition(0, 0);
	plateEdge:SetSize(1, TAB_HEIGHT * 2);
	self.tabQuest = makeTab(self.tabs, strings.quests, "quests");
	self.tabDeed = makeTab(self.tabs, strings.deeds, "deeds");
	self.tabQuest.root:SetPosition(0, 0);
	self.tabDeed.root:SetPosition(0, TAB_HEIGHT);
	self.kindQuest = self.tabQuest;
	self.kindDeed = self.tabDeed;
	self.kindQuestIcon = self.tabQuest.image;
	self.kindDeedIcon = self.tabDeed.image;
	self.tabQuest.Click = function() self:SetKind("quests"); end;
	self.tabDeed.Click = function() self:SetKind("deeds"); end;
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

	-- Quick states: one click, no dialog, count on the button.
	self.filterButtons = {};
	for _, name in ipairs(STATUSES) do
		local button = FlatButton(strings["filter" .. name]);
		button:SetParent(self);
		button:SetSize(120, 26);
		button:SetFont(self.body);
		button.Click = function() self:SetFilter(name); end;
		self.filterButtons[name] = button;
	end

	-- Level band, typed; it applies when the fields are left or after a pause.
	self.levelLabel = makeLabel(self, self.small, self.dim, strings.filterlevel);
	self.levelFromLabel = makeLabel(self, self.small, self.dim, strings.filterlevelfrom);
	self.levelToLabel = makeLabel(self, self.small, self.dim, strings.filterlevelto);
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
	for index = 1, 24 do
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
	self.tree.SelectedIndexChanged = function()
		if self.building then return; end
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
	self.emptyReset = FlatButton(strings.clearfilters);
	self.emptyReset:SetParent(self);
	self.emptyReset:SetSize(180, 26);
	self.emptyReset:SetFont(self.body);
	self.emptyReset:SetVisible(false);
	self.emptyReset.Click = function() self:ClearFilters(); end;

	-- Detail pane: fixed title and meta line, then a scrollable list of blocks.
	self.detailSurface = Solid(self, Theme.Surface);
	self.detailSurface:SetMouseVisible(false);
	self.detailTitle = makeLabel(self, self.font, self.trim);
	self.detailTitle:SetSelectable(true);
	self.detailTitle:SetMultiline(true);
	self.detailMeta = makeLabel(self, self.small, self.dim);
	self.detailStatus = makeStatusMark(self, 18);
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

	-- Map row: the pin is a quickslot with a MoorMap alias, exactly as before.
	self.mapRow = Turbine.UI.Control();
	self.mapRow:SetSize(200, 28);
	self.mapRow:SetBackColor(Theme.SurfaceHigh);
	self.mapRow:SetMouseVisible(true);
	self.mapSlot = Turbine.UI.Lotro.Quickslot();
	self.mapSlot:SetParent(self.mapRow);
	self.mapSlot:SetPosition(1, 1);
	self.mapSlot:SetSize(26, 26);
	self.mapSlot:SetAllowDrop(false);
	self.mapSlot:SetVisible(false);
	self.mapShortcut = Turbine.UI.Lotro.Shortcut(Turbine.UI.Lotro.ShortcutType.Alias, "");
	self.mapShortcut:SetData("");
	self.mapSlot:SetShortcut(self.mapShortcut);
	self.mapCommand = false;
	self.mapSlot.DragDrop = function() self.mapSlot:SetShortcut(self.mapShortcut); end;
	self.mapCover = Solid(self.mapRow, Theme.SurfaceHigh);
	self.mapCover:SetPosition(1, 1);
	self.mapCover:SetSize(26, 26);
	self.mapIcon = makeImage(self.mapCover, "mappin");
	self.mapIcon:SetPosition(4, 4);
	self.mapLabel = makeLabel(self.mapRow, self.body, self.accent, strings.mapshow);
	self.mapLabel:SetPosition(36, 1);
	self.mapLabel:SetSize(110, 26);
	self.mapInfo = makeLabel(self.mapRow, self.small, self.dim);
	self.mapInfo:SetPosition(150, 0);
	self.mapInfo:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);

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

	-- Catalogue address, selectable text in two lines.
	self.sourceLabel = makeLabel(self, self.small, Theme.Weak);
	self.sourceLabel:SetSelectable(true);
	self.sourceLabel:SetMultiline(true);
	self.sourceLabel:SetVisible(false);

	self.stepsButton = FlatButton(strings.showsteps);
	self.stepsButton:SetParent(self);
	self.stepsButton:SetSize(170, 24);
	self.stepsButton:SetFont(self.body);
	self.stepsButton.Click = function()
		self.showObjectives = true;
		if self.record then self:ShowDetails(self.record, true); end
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
		currentWidth = math.max(900, currentWidth);
		currentHeight = math.max(560, currentHeight);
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
		elseif not self.measuredVisible then
			self.measuredVisible = true;
			self.heights = {};
			self.rowCache = {};
			self:Rebuild();
		elseif self.stale then
			self.stale = false;
			self:Rebuild();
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
	self.tabs:SetPosition(math.max(0, left - TAB_WIDTH + 1), top + ROW - 6);
	self.tabs:SetVisible(self:IsVisible());
	self.tabQuest:SetActive(self.kind == "quests");
	self.tabDeed:SetActive(self.kind == "deeds");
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
	self:Rebuild(true);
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
	self.visibleResults = PAGE;
	self:Rebuild();
end

--- Show the busy line before the frame ends, then run the heavy pass: a client that
--- is working for a second should say so instead of looking frozen.
function Window:RequestRebuild()
	if not self:IsVisible() then
		self.stale = true;
		return;
	end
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
	self.visibleResults = PAGE;
	self:RenderChips();
	self:RenderResults();
	self:RenderFooter();
	self:Layout();
end

function Window:SetKind(kind)
	if self.kind == kind then return; end
	self.kind = kind;
	self.areaPath = false;
	if self.filter == "available" and kind ~= "quests" then self.filter = "all"; end
	self.expanded = {};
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

function Window:Rebuild(force)
	-- A direct rebuild makes a queued one redundant; it must not run a second
	-- catalog pass after this one.
	self.pendingWork = false;
	local perf = MagicQuestLog.Perf;
	local started = perf.Now();
	perf.Frame("Rebuild");
	self.perfRulerCount, self.perfRulerSeconds = 0, 0;
	if self:IsVisible() then self.measuredVisible = true; end
	local deedKey = "";
	if self.kind == "deeds" then
		deedKey = facetKey(self.deedFilters.kinds) .. "|" .. facetKey(self.deedFilters.rewards);
	end
	local key = self.kind .. "\1" .. tostring(self.query) .. "\1" .. (self.completed and "known" or "?")
		.. "\1" .. Model.ContextKey(self.context) .. "\1" .. tostring(self.level)
		.. "\1" .. tostring(self.running and "live" or "?")
		.. "\1" .. tostring(self.minLevel) .. "-" .. tostring(self.maxLevel)
		.. "\1" .. facetKey(self.questFilters) .. "\1" .. deedKey;
	if force or self.treeCacheKey ~= key or self.root == nil then
		local buildStarted = perf.Now();
		self.root = Model.Build(self:Catalog(), self.query, self.strings, self.completed or nil, self.context, {
			capture = true, navigation = true, level = self.level or nil, running = self.running or nil,
			minLevel = self.minLevel or nil, maxLevel = self.maxLevel or nil,
			questFilters = self.kind == "quests" and self.questFilters or nil,
			deedFilters = self.kind == "deeds" and self.deedFilters or nil,
		});
		perf.Record("Model.Build", buildStarted);
		self.treeCacheKey = key;
		self.rowCache = {};
		if self.areaPath and self.areaNodes[self.areaPath] == nil then self.areaPath = false; end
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
		button:SetText(self.strings["filter" .. name] .. (count ~= nil and ("  " .. tostring(count)) or ""));
		button:SetActive(name == self.filter);
		button:SetEnabled(known);
	end
end

function Window:RenderResults()
	self.building = true;
	self.results:ClearItems();
	self.resultActions = {};
	self.highlightedResult = false;
	self.emptyLabel:SetVisible(false);
	local node = self.areaPath and self.areaNodes[self.areaPath] or nil;
	local searching = self.query ~= "";
	if searching then node = self.root; end
	if node == nil then
		self.resultsHeading:SetText("");
		self.emptyLabel:SetText(self.strings.startguide);
		self.emptyLabel:SetVisible(true);
		self.emptyReset:SetVisible(false);
		self.shownResults = 0;
		self:RenderStatusButtons(nil);
		self.building = false;
		self:RenderFooter();
		return;
	end
	self:RenderStatusButtons(node);
	self.resultsHeading:SetText(node.name);
	local status = self.filter;
	if status == "available" and self.completed == false then status = "all"; end
	local list = (node.lists or {})[status] or (node.lists or {}).all or {};
	if node.sorted == nil then node.sorted = {}; end
	local sorted = node.sorted[status];
	if sorted == nil then
		sorted = {};
		for _, record in ipairs(list) do sorted[#sorted + 1] = record; end
		if searching then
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
	if searching then
		self.resultsHeading:SetText(string.format("%s %s  ·  %d %s",
			self.strings.searchresults, self.query, #sorted, self.strings.results));
	end
	if #sorted == 0 then
		self.emptyLabel:SetText(self.strings.emptyresults);
		self.emptyLabel:SetVisible(true);
		self.emptyReset:SetVisible(self.query ~= "" or self:HasNarrowing());
		self.shownResults = 0;
		self.building = false;
		self:RenderFooter();
		return;
	end
	self.emptyLabel:SetVisible(false);
	self.emptyReset:SetVisible(false);
	local limited = math.min(#sorted, self.visibleResults);
	if searching then
		self:AddEntries(sorted, limited, "S" .. tostring(self.query));
	else
		self:AddEntries(sorted, limited, "A" .. tostring(self.areaPath));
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
	for _, flag in pairs((self.deedFilters or {}).kinds or {}) do if flag == true then return true; end; end
	for _, flag in pairs((self.deedFilters or {}).rewards or {}) do if flag == true then return true; end; end
	return false;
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
	self.deedFilters = { kinds = {}, rewards = {} };
	local settingsNow = MagicQuestLog.Settings.Get();
	settingsNow.filter = "all";
	settingsNow.minLevel, settingsNow.maxLevel = nil, nil;
	settingsNow.questFilters = self.questFilters;
	settingsNow.deedFilters = self.deedFilters;
	MagicQuestLog.Settings.Save();
	self:SyncLevel();
	self.treeCacheKey = false;
	self:Rebuild(true);
end

function Window:AddResultRow(control, action)
	self:Sizes(control, self.results);
	self.results:AddItem(control);
	self.resultActions[self.results:GetItemCount()] = action;
end

function Window:AddEntries(records, limit, prefix)
	local sectioned = not string.find(prefix, "^S", 1, true);
	local current, key = nil, nil;
	for index = 1, limit do
		local record = records[index];
		if sectioned then
			local section = record.section or "";
			local sectionKey = prefix .. "#" .. section;
			if section ~= current then
				current, key = section, sectionKey;
				local counts = 0;
				for later = index, #records do
					if (records[later].section or "") ~= section then break; end
					counts = counts + 1;
				end
				local header = Turbine.UI.Control();
				header:SetParent(self.results);
				header:SetSize(200, 26);
				header:SetBackColor(Theme.Background);
				header:SetMouseVisible(false);
				local line = rule(header, Theme.Border);
				line:SetPosition(0, 0);
				line:SetSize(200, 1);
				local label = makeLabel(header, self.body, self.trim, section ~= "" and section or self.strings.general);
				label:SetPosition(2, 4);
				label:SetSize(160, 22);
				local count = makeLabel(header, self.small, self.dim, tostring(counts));
				count:SetPosition(164, 4);
				count:SetSize(30, 22);
				count:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
				header.label, header.text, header.status, header.marker = false, false, false, false;
				self:AddResultRow(header, nil);
			end
		end
		self:AddEntry(record, records, limit, index);
	end
end

function Window:AddEntry(record, records, limit, index)
	local row = Turbine.UI.Control();
	-- Result rows are always new controls and the list box expects its items as
	-- children; the parent is set before AddItem, never during it.
	row:SetParent(self.results);
	row:SetBackColor(Theme.Inset);
	row:SetMouseVisible(true);
	if self.completed and not record.sessionPlay and not record.excluded and not record.monsterPlay then
		local mark = makeStatusMark(row, 12);
		mark:SetDone(self.completed[record.id] == true);
		row.status = mark;
	else
		row.status = false;
	end
	local label = makeLabel(row, self.body, self.trim);
	label:SetMultiline(true);
	local name = record.displayName or record.name;
	if self.query ~= "" then
		local path = record.p or {};
		local place = path[2] or path[1];
		if place ~= nil then name = name .. "   · " .. Model.Display(place.n, self.context, self.strings); end
	end
	if record.twin and record.g ~= nil then name = name .. "  –  " .. record.g; end
	if self.running and self.running[record.id] ~= nil and not (self.completed and self.completed[record.id]) then
		name = name .. "   (" .. self.strings.inprogress .. ")";
	end
	if record.sessionPlay then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.sessionplay .. ")";
	elseif record.monsterPlay then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.monsterplay .. ")";
	elseif record.excluded then label:SetForeColor(self.dim); name = name .. "   (" .. self.strings.alternative .. ")"; end
	label:SetText(name);
	row.label, row.text = false, label;
	local level = makeLabel(row, self.small, self.dim, self.strings.level .. " " .. (Model.LevelText(record) or "–"));
	level:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	row.level, row.marker = level, false;
	self:Sizes(row, self.results);
	self.results:AddItem(row);
	self.resultActions[self.results:GetItemCount()] = function()
		if self.highlightedResult then self.highlightedResult:SetBackColor(Theme.Inset); end
		row:SetBackColor(self.selectedBack);
		self.highlightedResult = row;
		self:ShowDetails(record);
	end;
	row.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		if self.highlightedResult then self.highlightedResult:SetBackColor(Theme.Inset); end
		row:SetBackColor(self.selectedBack);
		self.highlightedResult = row;
		self:ShowDetails(record);
	end;
end

--- A branch row: name left, finished/total right, bar underneath.
function Window:AddNode(node, depth, parentPath)
	local path = parentPath .. depth .. "/" .. tostring(node.key);
	local hasChildren = #node.order > 0;
	self.areaNodes[path] = node;
	local open = self.expanded[path] == true;
	local row = self.rowCache[path];
	if row == nil then
		row = Turbine.UI.Control();
		row:SetParent(self.tree);
		row:SetBackColor(Theme.Inset);
		row:SetMouseVisible(true);
		row.depth = depth;
		if hasChildren then
			row.marker = makeImage(row, "closed");
		else
			row.marker = false;
		end
		local label = makeLabel(row, self.body, self.trim);
		label:SetMultiline(true);
		label:SetText(node.name);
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
	row:SetBackColor(self.areaPath == path and self.selectedBack or Theme.Inset);
	if row.marker then row.marker:SetBackground(ICONS[open and "open" or "closed"]); end
	row.click = function()
		local wasSearching = self.query ~= "";
		if wasSearching then
			self.query = "";
			if self.searchBox ~= nil then self.searchBox:SetText(""); end
		end
		self.areaPath = path;
		self.visibleResults = PAGE;
		if hasChildren then self.expanded[path] = not open; end
		if self.highlightedTree then self.highlightedTree:SetBackColor(Theme.Inset); end
		row:SetBackColor(self.selectedBack);
		self.highlightedTree = row;
		if wasSearching then
			-- The tree in view was pruned by the search. Build the whole one again
			-- and then show the branch; the busy line covers the catalog pass.
			self.treeCacheKey = false;
			self.busyLabel:SetVisible(true);
			self.pendingWork = function()
				self.treeCacheKey = false;
				self:Rebuild(true);
				local restored = self.areaNodes[path];
				if restored ~= nil then self:ShowArea(restored); self:Layout(); end
			end;
			self.pendingWorkAt = Turbine.Engine.GetGameTime();
			self:SetWantsUpdates(true);
			return;
		end
		if hasChildren then self:RenderTree(); end
		self:ShowArea(node);
		self:RenderResults();
		self:Layout();
	end;
	row.MouseClick = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		row.click();
	end;
	self.tree:AddItem(row);
	self.actions[self.tree:GetItemCount()] = row.click;
	self.rows[#self.rows + 1] = { control = row, list = self.tree };
	self:Sizes(row, self.tree);
	if not open then return; end
	for _, child in ipairs(node.order) do self:AddNode(child, depth + 1, path); end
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

function Window:CountText()
	local total = self.root and self.root.total or 0;
	local finished = self.completed and self.root and self.root.done or nil;
	if self.query ~= "" then
		local line = self.strings.searchresults .. " " .. tostring(total) .. " " .. self.strings.results;
		if finished ~= nil then line = line .. "  ·  " .. self.strings.filterdone .. " " .. tostring(finished); end
		return line;
	end
	if finished == nil then
		return self.strings.catalog .. ": " .. tostring(total) .. " " .. self.strings.results;
	end
	local label = self.progressExact and self.strings.finished or self.strings.finishedknown;
	return self.strings.catalog .. ": " .. tostring(finished) .. " / " .. tostring(total) .. " " .. label;
end

-- ---------------------------------------------------------------------- layout

function Window:Layout()
	local width, height = self:GetWidth(), self:GetHeight();
	local compact = width < 1010;
	local statusTop = ROW + 32;
	local levelTop = compact and (statusTop + 30) or statusTop;
	-- The chips wrap instead of running past the right edge; the body moves down
	-- by exactly the number of rows the row needs.
	local chipList = {};
	for _, chip in ipairs(self.chipButtons) do if chip:IsVisible() then chipList[#chipList + 1] = chip; end; end
	local chipsTop = levelTop + 30;
	local chipStart = MARGIN + 60;
	local chipLimit = width - MARGIN;
	local chipRows, chipPlan = 0, {};
	if #chipList > 0 then
		chipRows = 1;
		local left = chipStart;
		for _, chip in ipairs(chipList) do
			local chipWidth = math.min(300, 30 + self:TextWidth(chip:GetText(), "body"));
			if left + chipWidth > chipLimit and left > chipStart then
				chipRows = chipRows + 1;
				left = chipStart;
			end
			chipWidth = math.max(80, math.min(chipWidth, chipLimit - left));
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

	self.searchIcon:SetPosition(MARGIN, ROW + 6);
	self.searchLabel:SetPosition(MARGIN + 22, ROW);
	self.searchLabel:SetSize(190, 28);
	local boxLeft = MARGIN + 216;
	self.clearButton:SetPosition(width - MARGIN - 80, ROW);
	self.clearIcon:SetPosition(width - MARGIN - 72, ROW + 7);
	self.searchBox:SetPosition(boxLeft, ROW + 2);
	self.searchBox:SetSize(math.max(80, width - MARGIN - 88 - boxLeft), 24);

	local filterWidth = 96;
	local levelWidth = 250;
	local filterLeft = MARGIN;
	local statusRoom = compact and (width - MARGIN * 2) or (width - MARGIN * 2 - levelWidth - filterWidth - 16);
	local total = 0;
	for _, name in ipairs(STATUSES) do
		total = total + math.max(70, 24 + self:TextWidth(self.filterButtons[name]:GetText(), "body"));
	end
	total = total + (#STATUSES - 1) * 6;
	local scale = math.min(1, statusRoom / math.max(1, total));
	for _, name in ipairs(STATUSES) do
		local button = self.filterButtons[name];
		local buttonWidth = math.floor(math.max(70, 24 + self:TextWidth(button:GetText(), "body")) * scale);
		button:SetSize(buttonWidth, 26);
		button:SetPosition(filterLeft, statusTop);
		filterLeft = filterLeft + buttonWidth + 6;
	end
	local levelLeft = compact and MARGIN or (filterLeft + 8);
	self.levelLabel:SetPosition(levelLeft, levelTop);
	self.levelLabel:SetSize(44, 26);
	self.levelFromLabel:SetPosition(levelLeft + 46, levelTop);
	self.levelFromLabel:SetSize(30, 26);
	self.levelFrom:SetPosition(levelLeft + 78, levelTop + 1);
	self.levelFrom:SetSize(44, 24);
	self.levelToLabel:SetPosition(levelLeft + 128, levelTop);
	self.levelToLabel:SetSize(26, 26);
	self.levelTo:SetPosition(levelLeft + 156, levelTop + 1);
	self.levelTo:SetSize(44, 24);
	self.questFilterButton:SetPosition(width - MARGIN - filterWidth, levelTop);
	self.questFilterButton:SetSize(filterWidth, 26);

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
	local treeWidth = math.max(230, math.floor(inner * 0.29));
	local resultsWidth = math.max(250, math.floor(inner * 0.30));
	local detailed = inner - treeWidth - resultsWidth - MARGIN * 2;
	if detailed < 240 then
		resultsWidth = math.max(220, resultsWidth - (240 - detailed));
		detailed = inner - treeWidth - resultsWidth - MARGIN * 2;
	end
	local resultsLeft = MARGIN + treeWidth + MARGIN;
	local detailLeft = resultsLeft + resultsWidth + MARGIN;
	local detailWidth = math.max(220, width - MARGIN - detailLeft);

	self.tree:SetPosition(MARGIN, bodyTop);
	self.tree:SetSize(treeWidth, bodyHeight);
	self.treeEdge[1]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[1]:SetSize(treeWidth + 2, 1);
	self.treeEdge[2]:SetPosition(MARGIN - 1, bodyTop + bodyHeight); self.treeEdge[2]:SetSize(treeWidth + 2, 1);
	self.treeEdge[3]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[3]:SetSize(1, bodyHeight + 1);
	self.treeEdge[4]:SetPosition(MARGIN + treeWidth, bodyTop - 1); self.treeEdge[4]:SetSize(1, bodyHeight + 1);
	self.treeScroll:SetPosition(treeWidth - 13, 0);
	self.treeScroll:SetHeight(bodyHeight - 2);

	self.resultsHeading:SetPosition(resultsLeft, bodyTop - 2);
	self.resultsHeading:SetSize(resultsWidth, 24);
	self.results:SetPosition(resultsLeft, bodyTop + 24);
	self.results:SetSize(resultsWidth, math.max(60, bodyHeight - 24));
	self.resultsScroll:SetPosition(resultsWidth - 13, 0);
	self.resultsScroll:SetHeight(math.max(40, bodyHeight - 26));
	self.emptyLabel:SetPosition(resultsLeft + 8, bodyTop + 40);
	self.emptyLabel:SetSize(resultsWidth - 16, 60);
	self.emptyReset:SetPosition(resultsLeft + 8, bodyTop + 104);
	self.emptyReset:SetSize(math.min(200, resultsWidth - 16), 26);

	self.detailSurface:SetPosition(detailLeft - 7, bodyTop - 2);
	self.detailSurface:SetSize(detailWidth + 7, bodyHeight + 2);
	local titleWidth = detailWidth - 32;
	self.detailHeaderHeight = math.max(40, self:TextHeight(self.detailTitle:GetText(), titleWidth, 60) + 20);
	self.detailTitle:SetPosition(detailLeft, bodyTop);
	self.detailTitle:SetSize(titleWidth, self.detailHeaderHeight - 16);
	self.detailStatus:SetPosition(detailLeft + detailWidth - 22, bodyTop + 2);
	self.detailStatusText:SetPosition(detailLeft + detailWidth - 116, bodyTop + 2);
	self.detailStatusText:SetSize(90, 18);
	self.detailStatusText:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	self.detailMeta:SetPosition(detailLeft, bodyTop + self.detailHeaderHeight - 16);
	self.detailMeta:SetSize(titleWidth, 18);
	self.detailList:SetPosition(detailLeft, bodyTop + self.detailHeaderHeight + 4);
	self.detailList:SetSize(detailWidth, math.max(60, bodyHeight - self.detailHeaderHeight - 4));
	self.detailScroll:SetPosition(detailWidth - 13, 0);
	self.detailScroll:SetHeight(math.max(60, bodyHeight - self.detailHeaderHeight - 4));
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
	-- Detail blocks are measured against the pane width. A resized window rebuilds
	-- them, so no line keeps the old width and overlaps its neighbour.
	if widthChanged and not self.refreshingDetail then self:RefreshDetail(); end
end

function Window:TextWidth(text, which)
	text = tostring(text or "");
	local factor = (which == "small") and 6.3 or 7.5;
	return math.ceil(#text * factor);
end

-- ------------------------------------------------------------- row measurement

function Window:RulerWorks()
	if self.rulerWorks ~= "unknown" then return self.rulerWorks == true; end
	if not self:IsVisible() then return false; end
	self.ruler:SetWidth(40);
	self.ruler:SetHeight(LINE);
	self.ruler:SetText(string.rep("Schatzsuche ", 8));
	self.rulerWorks = self.rulerBar:IsVisible() == true;
	self.ruler:SetText("");
	return self.rulerWorks;
end

function Window:LineHeight()
	if self.lineHeight ~= "unknown" then return self.lineHeight; end
	if not self:RulerWorks() then return LINE; end
	self.ruler:SetWidth(400);
	self.ruler:SetText("Agarnaith");
	local height = LINE;
	for candidate = 8, 80, 2 do
		height = candidate;
		self.ruler:SetHeight(candidate);
		if not self.rulerBar:IsVisible() then break; end
	end
	self.ruler:SetText("");
	self.lineHeight = math.max(LINE, height);
	return self.lineHeight;
end

function Window:RowHeight(text, width)
	text = tostring(text or "");
	width = math.max(LINE, tonumber(width) or LINE);
	local key = text .. "\1" .. tostring(width);
	local known = self.heights[key];
	if known ~= nil then return known; end
	local base = self:LineHeight();
	local height = base;
	local characters = select(2, string.gsub(text, "[^\128-\191]", ""));
	if characters < math.floor(width / 9) and not string.find(text, "\n", 1, true) then
		self.heights[key] = base;
		return base;
	end
	if self:RulerWorks() then
		self.ruler:SetWidth(width);
		self.ruler:SetText(text);
		for step = 0, 3 do
			height = base + step * LINE;
			self.ruler:SetHeight(height);
			if not self.rulerBar:IsVisible() then break; end
		end
		self.ruler:SetText("");
	else
		local perLine = math.max(8, math.floor(width / 9));
		local lines = 0;
		for part in string.gmatch(text .. "\n", "([^\n]*)\n") do
			lines = lines + math.max(1, math.ceil(#part / perLine));
		end
		lines = math.min(4, math.max(1, lines));
		height = base + (lines - 1) * LINE;
	end
	self.heights[key] = height;
	return height;
end

function Window:TextHeight(text, width, maxHeight)
	text = tostring(text or "");
	local base = self:LineHeight();
	maxHeight = math.max(base, tonumber(maxHeight) or base);
	if not self:RulerWorks() then
		local perLine = math.max(8, math.floor(width / 9));
		local lines = 1;
		for part in string.gmatch(text .. "\n", "([^\n]*)\n") do
			lines = lines + math.max(0, math.ceil(#part / perLine) - 1);
		end
		return math.min(maxHeight, base * math.max(1, lines));
	end
	self.ruler:SetWidth(width);
	self.ruler:SetText(text);
	local height = base;
	for candidate = base, maxHeight, LINE do
		height = candidate;
		self.ruler:SetHeight(candidate);
		if not self.rulerBar:IsVisible() then break; end
	end
	self.ruler:SetText("");
	return math.min(height, maxHeight);
end

function Window:Sizes(control, list)
	-- Older callers pass a depth instead of the list; numbers mean the tree.
	if type(list) == "number" then
		control.depth = list;
		list = self.tree;
	end
	list = list or self.tree;
	local width = math.max(80, list:GetWidth() - 16);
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
	local indent = (tonumber(rawget(control, "depth")) or 0) * 14;
	local height = control:GetHeight();
	if type(labelControl) == "table" then
		local left = (type(marker) == "table" and 18 or 4) + indent;
		height = self:RowHeight(labelControl:GetText(), math.max(20, width - left - (type(countControl) == "table" and 54 or 0) - 4));
	end
	if type(textControl) == "table" then
		height = self:RowHeight(textControl:GetText(), math.max(20, width - 72));
	end
	if type(bar) == "table" then height = height + 5; end
	control:SetSize(width, height);
	if type(marker) == "table" then
		marker:SetPosition(3 + indent, 5);
	end
	if type(labelControl) == "table" then
		local left = (type(marker) == "table" and 18 or 4) + indent;
		labelControl:SetPosition(left, 0);
		labelControl:SetSize(math.max(20, width - left - (type(countControl) == "table" and 54 or 0) - 4),
			height - (type(bar) == "table" and 5 or 0));
	end
	if type(countControl) == "table" then
		countControl:SetPosition(width - 52, 0);
		countControl:SetSize(48, height - 4);
		countControl:SetForeColor((node ~= nil and (node.total or 0) > 0 and (node.done or 0) >= node.total)
			and Theme.Done or Theme.Weak);
	end
	if type(textControl) == "table" then
		textControl:SetPosition(20, 0);
		textControl:SetSize(math.max(20, width - 72), height);
	end
	if type(levelControl) == "table" then
		levelControl:SetPosition(width - 62, 0);
		levelControl:SetSize(52, height);
	end
	if type(statusControl) == "table" then
		statusControl:SetPosition(4, math.floor((height - 12) / 2));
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
	self.detailStrings = {};
	self.detailText = false;
	self.shownRewards = 0;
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

function Window:AddDetailHeading(text)
	local heading = Turbine.UI.Control();
	heading:SetSize(200, 26);
	heading:SetBackColor(Theme.Surface);
	heading:SetMouseVisible(false);
	local line = rule(heading, Theme.Border);
	line:SetPosition(0, 0);
	line:SetSize(200, 1);
	local label = makeLabel(heading, self.sectionFont, self.dim, string.upper(text));
	label:SetPosition(2, 6);
	label:SetSize(180, 20);
	self:AddDetailItem(heading);
	self.detailStrings[#self.detailStrings + 1] = text;
	return heading;
end

function Window:AddDetailText(text, colour, font, silent)
	local label = makeLabel(self.detailList, font or self.body, colour or self.trim);
	label:SetMultiline(true);
	label:SetSelectable(true);
	label:SetText(text);
	label:SetSize(math.max(40, (self.detailWidth or 320) - 18), self:LineHeight());
	label:SetSize(math.max(40, (self.detailWidth or 320) - 18),
		self:TextHeight(text, math.max(40, (self.detailWidth or 320) - 18), 1200));
	self:AddDetailItem(label);
	if silent ~= true then self.detailStrings[#self.detailStrings + 1] = text; end
	return label;
end

function Window:AddDetailRow(labelText, valueText)
	local width = math.max(40, (self.detailWidth or 320) - 96);
	local height = math.max(22, self:RowHeight(tostring(valueText or ""), width));
	local row = Turbine.UI.Control();
	row:SetSize(200, height);
	row:SetBackColor(Theme.Surface);
	row:SetMouseVisible(false);
	local key = makeLabel(row, self.small, self.dim, labelText);
	key:SetPosition(2, 2);
	key:SetSize(78, 18);
	local value = makeLabel(row, self.body, self.trim, valueText);
	value:SetMultiline(true);
	value:SetPosition(84, 0);
	value:SetSize(width, height);
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = labelText .. ": " .. tostring(valueText);
	return row
end

function Window:AddDetailStep(text, counter, done)
	local row = Turbine.UI.Control();
	row:SetSize(200, LINE);
	row:SetBackColor(Theme.Surface);
	row:SetMouseVisible(false);
	local mark = makeStatusMark(row, 12);
	mark:SetDone(done == true);
	mark:SetPosition(2, 4);
	local label = makeLabel(row, self.body, done and self.dim or self.trim, text);
	label:SetMultiline(true);
	label:SetPosition(20, 0);
	label:SetSize(math.max(40, (self.detailWidth or 320) - 100), LINE);
	local value = makeLabel(row, self.small, self.dim, counter or "");
	value:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
	value:SetPosition(math.max(40, (self.detailWidth or 320) - 82), 0);
	value:SetSize(60, LINE);
	self:AddDetailItem(row);
	self.detailStrings[#self.detailStrings + 1] = "- " .. text .. (counter and ("  [" .. counter .. "]") or "");
	local width = math.max(40, (self.detailWidth or 320) - 100);
	local height = self:TextHeight(text, width, 400);
	row:SetSize(math.max(120, (self.detailWidth or 320) - 18), height);
	label:SetSize(width, height);
	mark:SetPosition(2, math.floor((height - 12) / 2));
	value:SetSize(60, height);
	return row
end

--- Rewards as one section: icon, name, optional count and "choose one" line.
function Window:BuildRewards(rewards)
	local width = math.max(120, (self.detailWidth or 320) - 18);
	local rows = {};
	for _, item in ipairs(rewards) do
		if (item.kind == "i" or item.kind == "c") and item.id ~= nil then rows[#rows + 1] = item; end
	end
	if #rows == 0 and #rewards == 0 then return false; end
	self.rewardStrip:SetSize(width, math.max(1, #rewards * 32));
	local top = 0;
	for index, item in ipairs(rewards) do
		local slot = self.rewardSlots[index];
		if slot == nil then
			local holder = Turbine.UI.Control();
			holder:SetParent(self.rewardStrip);
			holder:SetSize(width - 6, 30);
			holder:SetMouseVisible(#rows > 0);
			local iconHolder = Solid(holder, Theme.Border);
			iconHolder:SetPosition(1, 1);
			iconHolder:SetSize(28, 28);
			local icon = Turbine.UI.Control();
			icon:SetParent(holder);
			icon:SetPosition(2, 2);
			icon:SetSize(26, 26);
			icon:SetMouseVisible(false);
			local quick = Turbine.UI.Lotro.Quickslot();
			quick:SetParent(holder);
			quick:SetPosition(2, 2);
			quick:SetSize(26, 26);
			quick:SetAllowDrop(false);
			quick:SetZOrder(2);
			local label = makeLabel(holder, self.small, self.trim);
			label:SetPosition(36, 0);
			label:SetMultiline(true);
			label:SetSize(math.max(20, width - 46), 30);
			slot = { holder = holder, icon = icon, quick = quick, label = label, iconHolder = iconHolder };
			self.rewardSlots[index] = slot;
		end
		slot.item = item;
		local text = item.name;
		if item.kind == "i" and item.count and item.count > 1 then text = tostring(item.count) .. " × " .. text; end
		if item.kind == "c" then text = text .. "\n" .. self.strings.choice; end
		local textWidth = math.max(20, width - 46);
		local rowHeight = math.max(30, self:TextHeight(text, textWidth, 48));
		slot.holder:SetPosition(0, top);
		slot.holder:SetSize(width - 6, rowHeight);
		slot.label:SetSize(textWidth, rowHeight);
		slot.holder:SetVisible(true);
		top = top + rowHeight + 2;
		slot.label:SetText(text);
		slot.label:SetForeColor(self.trim);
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
	self.rewardStrip:SetSize(width, math.max(1, top - 2));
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
	self.sourceLabel:SetText(string.format("%s\nllb.sirhexalot.de/%s/%s/%s",
		self.kind == "deeds" and self.strings.sourcedeed or self.strings.sourcetask,
		language, entity, string.upper(id)));
	self.sourceLabel:SetSize(math.max(80, (self.detailWidth or 320) - 18), 40);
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
end

function Window:JumpTo(id)
	if not id then return; end;
	local byId = (self.root and self.root.byId) or {};
	local target = byId[id];
	if target ~= nil then self:ShowDetails(target); end
end

--- The catalogue address for the shown entry, as text the player can type.
function Window:ShowDetails(record, keepObjectives)
	if not keepObjectives then self.showObjectives = false; end
	self.areaShown = false;
	if self.detailWidth == nil then
		self.detailWidth = math.max(220, math.floor((self:GetWidth() - MARGIN * 2) * 0.40));
	end
	self.record = record or false;
	Tooltip:Clear();
	self:ClearDetail();
	if record == nil then
		self.detailTitle:SetText(self.strings.choose);
		self.detailMeta:SetText("");
		self.detailStatus:SetVisible(false);
		self.detailStatusText:SetVisible(false);
		self:AddDetailText(self.strings.detailhint, self.dim, nil, true);
		self:Layout();
		return;
	end
	self.detailTitle:SetText(record.displayName or record.name);
	-- Status is only claimed when progress is known.
	local done = self.completed and self.completed[record.id] == true;
	local running = self.running and self.running[record.id] ~= nil and not done;
	self.detailStatus:SetVisible(self.completed ~= false);
	self.detailStatus:SetDone(done);
	self.detailStatusText:SetVisible(self.completed ~= false);
	self.detailStatusText:SetText(done and self.strings.filterdone or (running and self.strings.filterrunning or self.strings.filteropen));
	self.detailStatusText:SetForeColor(done and Theme.Done or (running and Theme.Running or Theme.Weak));

	Model.Details(record);
	local parts = Model.Parts(record, self.strings, self.context, {
		completed = self.completed or nil, level = self.level or nil,
		byId = self.root and self.root.byId or nil,
		running = self.running and self.running[record.id] or nil,
		showSteps = self.showObjectives,
	});
	local meta = {};
	if parts.level ~= nil then meta[#meta + 1] = self.strings.level .. " " .. parts.level; end
	if parts.facts ~= "" then meta[#meta + 1] = parts.facts; end
	self.detailMeta:SetText(table.concat(meta, "  ·  "));

	if parts.description ~= nil then
		self:AddDetailHeading(self.strings.description);
		self.detailText = self:AddDetailText(parts.description);
	end
	if parts.where.giver ~= nil or parts.where.area ~= nil then
		self:AddDetailHeading(self.strings.wherewho2);
		if parts.where.area ~= nil then self:AddDetailRow(self.strings.area, parts.where.area); end
		if parts.where.giver ~= nil then self:AddDetailRow(self.strings.giver, parts.where.giver); end
		local target, which = nil, nil;
		if self.showObjectives or (self.kind == "deeds" and record.gt == nil) then
			target, which = (record.t or {})[1], self.strings.targetpos;
		elseif record.gt ~= nil then
			target, which = record.gt, self.strings.giverpos;
		end
		local command = Model.MapCommand(target, record.displayName or record.name);
		if target == nil and self.showObjectives and record.h ~= nil then
			target, which = record.h[1], self.strings.hunting;
			command = Model.MapCommand(target, record.displayName or record.name);
		end
		self.command = command or false;
		if command ~= nil then
			if self.mapCommand ~= command then
				self.mapCommand = command;
				self.mapShortcut = Turbine.UI.Lotro.Shortcut(Turbine.UI.Lotro.ShortcutType.Alias, command);
				self.mapShortcut:SetData(command);
				self.mapSlot:SetShortcut(self.mapShortcut);
			end
			self.mapSlot:SetVisible(true);
			self.mapCover:SetVisible(true);
			self.mapLabel:SetVisible(true);
			self.mapLabel:SetText(self.strings.mapshow);
			self.mapInfo:SetText(which .. ": " .. Model.Coordinate(target));
			self.mapInfo:SetSize(math.max(40, (self.detailWidth or 320) - 160), 26);
			self.mapInfo:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);
			self.mapInfo:SetPosition(150, 0);
			self.mapRow:SetSize(math.max(120, (self.detailWidth or 320) - 18), 28);
			self.mapRow:SetVisible(true);
			self:AddDetailItem(self.mapRow);
		else
			self.mapSlot:SetVisible(false);
			self.mapCover:SetVisible(false);
			self.mapLabel:SetVisible(false);
			self.mapInfo:SetText(self.showObjectives and self.strings.nomap or self.strings.nogiver);
			self:AddDetailText(self.mapInfo:GetText(), self.dim, self.small);
		end
	end
	-- Objectives: hidden until asked for, with the hint from the data.
	self:AddDetailHeading(self.strings.objectives);
	if self.showObjectives then
		if parts.steps ~= nil and #parts.steps > 0 then
			for _, step in ipairs(parts.steps) do
				if #step.lines > 0 or #step.goals > 0 then
					self:AddDetailText(self.strings.step .. " " .. tostring(step.number), self.dim, self.small);
					for _, line in ipairs(step.lines) do self:AddDetailText(line); end
					for _, goal in ipairs(step.goals) do self:AddDetailStep(goal.text, goal.counter, goal.done); end
				end
			end
		else
			self:AddDetailText(self.strings.noobjectives, self.dim);
		end
		if hasHunting(record) then
			self:AddDetailText(self.strings.hunting .. " (" .. tostring(#record.h) .. ")\n" .. self.strings.huntinghint, self.dim, self.small);
		end
	else
		local offers = (record.s ~= nil and #record.s > 0) or (record.sc or 0) > 0;
		if offers then
			self:AddDetailText(self.strings.stepshidden, self.dim);
			self.stepsButton:SetText(self.strings.showsteps);
			self.stepsButton:SetVisible(true);
			self:AddDetailItem(self.stepsButton);
		else
			self:AddDetailText(self.strings.noobjectives, self.dim);
		end
	end
	if #parts.rewards > 0 then
		self:AddDetailHeading(self.strings.rewards);
		self:BuildRewards(parts.rewards);
	end
	if #parts.requirements > 0 then
		self:AddDetailHeading(self.strings.requirements);
		for _, line in ipairs(parts.requirements) do self:AddDetailText("- " .. line); end
	end
	if #parts.chain > 0 then
		self:AddDetailHeading(self.strings.chain);
		for _, line in ipairs(parts.chain) do self:AddDetailText("- " .. line); end
	end
	self:ShowChain(record);
	if self.chainRow:IsVisible() then self:AddDetailItem(self.chainRow); end
	for _, note in ipairs(parts.notes) do self:AddDetailText(note, self.dim); end
	self:ShowSource(record);
	if self.sourceLabel:IsVisible() then self:AddDetailItem(self.sourceLabel); end
	self:Layout();
end

function hasHunting(record)
	return record.h ~= nil and #record.h > 0;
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
	self.command = false;
	self:ClearDetail();
	self.detailTitle:SetText(node.name);
	local progress = node.progress or node;
	self.detailStatus:SetVisible(false);
	self.detailStatusText:SetVisible(false);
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
	else
		self.stale = true;
	end
end

--- Kept for callers that track whose progress is shown. The window has no
--- character switch of its own any more; a name is not worth a toolbar button.
function Window:SetCharacter(name, date, current, count, missing)
	self.characterName = name or false;
	self.characterDate = date or false;
	self.characterCurrent = current == true;
	self.characterMissing = missing == true;
end

function Window:SetContext(context)
	self.context = context or {};
	self.treeCacheKey = false;
end

-- ------------------------------------------------------------------ filter UI

function Window:BuildFilterWindow()
	local dialog = MagicQuestLog.Frame(self.strings.questfiltertitle);
	dialog:SetSize(560, 372);
	dialog:SetOpacity(1);
	dialog:SetMouseVisible(true);
	dialog:SetZOrder(300);
	dialog:SetVisible(false);
	self.questFilterWindow = dialog;
	self.questFilterChecks = {};
	local TOP = 14;

	local function checkbox(text, left, top, width, parent)
		local ok, control = pcall(function() return Turbine.UI.Lotro.CheckBox(); end);
		if not ok then
			control = Turbine.UI.Control();
			control.checked = false;
			control.SetChecked = function(self, value) self.checked = value == true; end;
			control.IsChecked = function(self) return self.checked == true; end;
		end
		control:SetParent(parent or dialog);
		control:SetPosition(left, top + (parent and 0 or TOP));
		control:SetSize(width, 22);
		control:SetFont(self.body);
		control:SetText(text);
		control:SetChecked(false);
		return control;
	end
	local function label(text, left, top)
		local control = makeLabel(dialog, self.small, self.dim, text);
		control:SetPosition(left, top + TOP);
		control:SetSize(240, 20);
		return control;
	end
	local requirements = checkbox(self.strings.filteravailable, 18, 18, 240);
	local groupHeading = label(self.strings.filtergroup, 18, 48);
	local groups = {
		{ "groupNone", self.strings.filtergroupnone },
		{ "groupSmall", self.strings.filtersmall },
		{ "groupFellowship", self.strings.filterfellowship },
	};
	for index, entry in ipairs(groups) do
		self.questFilterChecks[entry[1]] = checkbox(entry[2], 18 + (index - 1) % 2 * 270,
			68 + math.floor((index - 1) / 2) * 24, 250);
	end
	local meritHeading = label(self.strings.filtermerits, 18, 126);
	for index, entry in ipairs({
		{ "mDaily", self.strings.daily }, { "mRepeatable", self.strings.repeatable },
		{ "mInstance", self.strings.instance }, { "mScaling", self.strings.scaled },
		{ "mTaskboard", self.strings.filtertask },
	}) do
		self.questFilterChecks[entry[1]] = checkbox(entry[2], 18 + (index - 1) % 2 * 270,
			144 + math.floor((index - 1) / 2) * 24, 250);
	end
	local levelHeading = label(self.strings.filterlevel, 18, 220);
	self.filterLevelFrom = Turbine.UI.Lotro.TextBox();
	self.filterLevelFrom:SetParent(dialog);
	self.filterLevelFrom:SetPosition(18, 240 + TOP);
	self.filterLevelFrom:SetSize(54, 22);
	self.filterLevelFrom:SetFont(self.body);
	self.filterLevelTo = Turbine.UI.Lotro.TextBox();
	self.filterLevelTo:SetParent(dialog);
	self.filterLevelTo:SetPosition(110, 240 + TOP);
	self.filterLevelTo:SetSize(54, 22);
	self.filterLevelTo:SetFont(self.body);
	local toLabel = makeLabel(dialog, self.small, self.dim, self.strings.filterlevelto);
	toLabel:SetPosition(78, 240 + TOP);
	toLabel:SetSize(30, 22);

	-- Deed-only facets: type and reward.
	local typeHeading = label(self.strings.deedtypes, 300, 48);
	local typeChecks, rewardChecks = {}, {};
	local typeList = Turbine.UI.ListBox();
	typeList:SetParent(dialog);
	typeList:SetPosition(300, 70 + TOP);
	typeList:SetSize(238, 132);
	typeList:SetBackColor(Theme.Inset);
	local typeScroll = Turbine.UI.Lotro.ScrollBar();
	typeScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	typeScroll:SetParent(typeList);
	typeScroll:SetPosition(226, 0);
	typeScroll:SetSize(12, 132);
	typeList:SetVerticalScrollBar(typeScroll);
	local rewardHeading = label(self.strings.rewards, 300, 210);
	for index, entry in ipairs({ { "lp", self.strings.rewardpoints }, { "v", self.strings.virtue },
		{ "t", self.strings.rewardtitle }, { "i", self.strings.rewarditem } }) do
		rewardChecks[entry[1]] = checkbox(entry[2], 300 + (index - 1) % 2 * 120,
			230 + math.floor((index - 1) / 2) * 24, 118);
	end
	local reset = FlatButton(self.strings.filterreset);
	reset:SetParent(dialog);
	reset:SetSize(110, 24);
	reset:SetPosition(18, 300);
	reset:SetFont(self.body);
	local apply = FlatButton(self.strings.filterapply);
	apply:SetParent(dialog);
	apply:SetSize(110, 24);
	apply:SetPosition(432, 300);
	apply:SetFont(self.body);

	local function selected(controls)
		local values = {};
		for key, control in pairs(controls) do
			if control:IsChecked() then values[key] = true; end
		end
		return values;
	end
	local function fillTypes()
		typeList:ClearItems();
		typeChecks = {};
		if self.kind ~= "deeds" then return; end
		local options, seen = {}, {};
		for _, record in ipairs(self:Catalog()) do
			for _, part in ipairs(record.p or {}) do
				if string.sub(part.k, 1, 9) == "category:" and not seen[part.k] then
					seen[part.k] = true;
					options[#options + 1] = { key = part.k, name = Model.Display(part.n, self.context, self.strings) };
				end
			end
		end
		table.sort(options, function(a, b) return a.name < b.name; end);
		for _, entry in ipairs(options) do
			local control = checkbox(entry.name, 0, -TOP, 222, typeList);
			control:SetChecked(self.deedFilters.kinds[entry.key] == true);
			typeList:AddItem(control);
			typeChecks[entry.key] = control;
		end
	end
	reset.Click = function()
		requirements:SetChecked(false);
		for _, control in pairs(self.questFilterChecks) do control:SetChecked(false); end;
		for _, control in pairs(rewardChecks) do control:SetChecked(false); end;
		for _, control in pairs(typeChecks) do control:SetChecked(false); end;
		self.filterLevelFrom:SetText("");
		self.filterLevelTo:SetText("");
	end;
	apply.Click = function()
		local settingsNow = MagicQuestLog.Settings.Get();
		if self.kind == "quests" then
			for key, control in pairs(self.questFilterChecks) do
				self.questFilters[key] = control:IsChecked() == true;
				settingsNow.questFilters[key] = self.questFilters[key];
			end
			if requirements:IsChecked() and self.completed then self.filter = "available";
			elseif self.filter == "available" then self.filter = "all"; end
		else
			self.deedFilters = { kinds = selected(typeChecks), rewards = selected(rewardChecks) };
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
		local quests = self.kind == "quests";
		dialog:SetTitle(self.strings.questfiltertitle .. " – " .. self.strings[self.kind]);
		requirements:SetVisible(quests and self.completed ~= false);
		requirements:SetChecked(self.filter == "available");
		groupHeading:SetVisible(quests);
		meritHeading:SetVisible(quests);
		levelHeading:SetText(self.strings.filterlevel);
		for key, control in pairs(self.questFilterChecks) do
			control:SetVisible(quests);
			control:SetChecked(self.questFilters[key] == true);
		end
		typeHeading:SetVisible(not quests);
		typeList:SetVisible(not quests);
		rewardHeading:SetVisible(not quests);
		for key, control in pairs(rewardChecks) do
			control:SetVisible(not quests);
			control:SetChecked(self.deedFilters.rewards[key] == true);
		end
		fillTypes();
		self.filterLevelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
		self.filterLevelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
	end;
end

function Window:OpenQuestFilter()
	if self.questFilterWindow == nil then self:BuildFilterWindow(); end
	local dialog = self.questFilterWindow;
	local display = Turbine.UI.Display;
	local left = self:GetLeft() + math.floor((self:GetWidth() - dialog:GetWidth()) / 2);
	local top = self:GetTop() + 52;
	left = math.max(10, math.min(left, display:GetWidth() - dialog:GetWidth() - 10));
	top = math.max(35, math.min(top, display:GetHeight() - dialog:GetHeight() - 10));
	dialog:SetPosition(left, top);
	dialog:SetVisible(true);
	pcall(function() dialog:Activate(); end);
end

--- The localized name of a deed category, looked up once from the catalog.
function Window:DeedName(key)
	-- rawget: an unset field reads back as a method on this class, never as nil.
	local cache = rawget(self, "deedNames");
	if cache == nil then cache = {}; self.deedNames = cache; end
	local known = cache[key];
	if known ~= nil then return known; end
	local name = tostring(key);
	for _, record in ipairs(self:Catalog()) do
		for _, part in ipairs(record.p or {}) do
			if part.k == key then
				local shown = Model.Display(part.n, self.context, self.strings);
				if shown ~= nil and shown ~= "" then name = shown; end
				break;
			end
		end
		if name ~= tostring(key) then break; end
	end
	cache[key] = name;
	return name;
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
			{ key = "mTaskboard", label = self.strings.filtertask },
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
		local kinds = {};
		for key, flag in pairs(self.deedFilters.kinds or {}) do if flag == true then kinds[#kinds + 1] = tostring(key); end end
		table.sort(kinds);
		for _, key in ipairs(kinds) do
			chips[#chips + 1] = { label = self:DeedName(key), clear = function()
				self.deedFilters.kinds[key] = false;
				MagicQuestLog.Settings.Save();
				self.treeCacheKey = false;
				self:RequestRebuild();
			end };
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
	self:Layout();
end
