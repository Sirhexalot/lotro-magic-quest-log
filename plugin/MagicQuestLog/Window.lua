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

--- A texture, optionally clickable. Text stays a Label: no font glyph is used for
--- a symbol, so nothing depends on what the client font happens to contain.
--- Every image is drawn at its own texture size, never scaled.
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

-- Status mark: a texture, not a font glyph and not a pixel mosaic. The client's
-- Verdana prints Unicode check and circle marks as a question mark, so the two
-- states come from Lucide's circle and circle-check.
local function makeStatusMark(parent, size)
	local pair = (size >= 18) and { "todobig", "donebig" } or { "todo", "done" };
	local mark = makeImage(parent, pair[1]);
	function mark:SetDone(done)
		self:SetBackground(ICONS[done == true and pair[2] or pair[1]]);
	end
	mark:SetDone(false);
	return mark;
end

local function makeLabel(parent, font, colour)
	local label = Turbine.UI.Label();
	label:SetParent(parent);
	label:SetFont(font);
	label:SetForeColor(colour);
	label:SetMouseVisible(false);
	return label;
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
local HEADER = ROW + 28;
local FOOTER = 16;

-- Row heights in whole lines. A name that does not fit the tree column must not
-- run into the row below it, so the row grows instead of clipping: one line, then
-- one more line for each 20 px, at most four lines. The longest catalog name is 95
-- characters, so that is more than enough.
local LINE = 20;

-- The five states the companion site uses, in its order. "Available" depends on
-- known progress; the others are honest without it.
local FILTER_ORDER = { "open", "running", "done", "all" };
local TAB_WIDTH = 112;
local RESULT_PAGE = 120;
local Tabs = class(Turbine.UI.Window);
function Tabs:Constructor()
	Turbine.UI.Window.Constructor(self);
end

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
	self.areaPath = false;
	self.areaNodes = {};
	self.visibleResults = RESULT_PAGE;
	-- Row height per text and column width, so expanding or resizing does not ask
	-- the client for the same measurement twice.
	self.heights = {};
	-- Last highlighted tree row. A real value, not nil: a class whose unknown
	-- fields resolve to methods would hand back a function here.
	self.highlighted = false;
	self.context = {};
	-- Finished ids for the logged-in character. false means "not known", which is
	-- never the same as "nothing done". A real value is used, not nil: a class
	-- whose unknown fields resolve to methods must not be asked about nil.
	self.completed = false;
	self.progressExact = false;
	-- Running counters from the import and the character's level, both false when
	-- unknown. Settings decide the list filter and whether objectives show.
	self.running = false;
	self.level = false;
	local stored = MagicQuestLog.Settings.Get();
	self.areaFilters = stored.areaFilters;
	self.deedFilters = stored.deedFilters;
	self.filter = stored.filter or "all";
	self.minLevel = tonumber(stored.minLevel) or false;
	self.maxLevel = tonumber(stored.maxLevel) or false;
	self.questFilters = stored.questFilters or {};
	self.showObjectives = false;
	-- The built tree is cached; expanding a node must not rebuild and re-sort
	-- 15k records again.
	self.treeCacheKey = nil;
	self.root = nil;
	-- Finished row controls by tree path. Expanding, collapsing and folding put
	-- the same controls back into the list instead of creating labels again.
	self.rowCache = {};
	-- Set when progress changed while the window was closed: the next opening
	-- rebuilds once instead of every completion rebuilding a hidden window.
	self.stale = false;
	self.measuredVisible = false;
	self.pendingQuery = false;
	self.pendingAt = 0;
	-- Real values, not nil: on this class an unset field reads back as a method.
	self.fitWatcher = false;
	self.fitButton = false;

	-- The description was too small at Verdana12. Title leads, body follows.
	self.font = Turbine.UI.Lotro.Font.Verdana16;
	self.body = Turbine.UI.Lotro.Font.Verdana14;
	self.small = Turbine.UI.Lotro.Font.Verdana12;
	self.back = Theme.Background;
	self.panel = Theme.Surface;
	self.trim = Theme.Text;
	self.dim = Theme.Weak;
	self.gold = Theme.Gold;
	self.accent = Theme.Accent;
	self.selectedBack = Theme.Selection;
	self.headerBack = Theme.Surface;
	-- Folded list sections, by node path and section name.
	self.folded = {};

	-- Ruler for wrapped tree text. A label reports no text metrics, but a label
	-- bound to a vertical scroll bar reports overflow: the bar is visible only while
	-- the text is taller than the label. MoorMap's FontMetric measures the same way.
	-- Nothing is estimated unless that report turns out to be unavailable. The value
	-- is a real string, never nil: on this class an unset field reads back as a
	-- method, which would look like a working ruler.
	self.rulerWorks = "unknown";
	-- Height of a single line, measured once: a client with a larger font scale needs
	-- taller rows, and an assumed 20 px would make every name look wrapped.
	self.lineHeight = "unknown";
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

	local settings = MagicQuestLog.Settings.Get();
	local width, height = 1020, 640;
	local display = Turbine.UI.Display;
	self.dragLimitLeft = TAB_WIDTH - 1;
	width = math.min(width, display:GetWidth() - self.dragLimitLeft);
	height = math.min(height, display:GetHeight() - 40);
	local left = settings.windowLeft or math.floor((display:GetWidth() - width) / 2);
	local top = settings.windowTop or math.floor((display:GetHeight() - height) / 2);
	self:SetSize(width, height);
	self:SetPosition(math.max(self.dragLimitLeft, math.min(left, display:GetWidth() - width)),
		math.max(0, math.min(top, display:GetHeight() - height)));
	self:SetOpacity(1);
	self:SetMouseVisible(true);
	self:SetVisible(settings.windowVisible);
	MagicQuestLog.Frame.Layout(self);

	self.kindQuest = FlatButton(strings.quests, true);
	self.kindDeed = FlatButton(strings.deeds, false);
	self.tabs = Tabs();
	self.tabs:SetSize(TAB_WIDTH, 52);
	self.tabs:SetMouseVisible(false);
	for _, button in ipairs({ self.kindQuest, self.kindDeed }) do
		button:SetParent(self.tabs);
		button:SetSize(TAB_WIDTH, 24);
		button:SetFont(self.small);
		button:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
		button.label:SetPosition(27, 0);
		button.label:SetSize(TAB_WIDTH - 30, 24);
	end
	self.kindQuest:SetText(strings.quests);
	self.kindDeed:SetText(strings.deeds);
	self.kindQuest.Click = function() self:SetKind("quests"); end;
	self.kindDeed.Click = function() self:SetKind("deeds"); end;
	self.kindQuestIcon = makeImage(self.tabs, "quests");
	self.kindDeedIcon = makeImage(self.tabs, "deeds");
	self.kindQuestIcon:SetZOrder(1);
	self.kindDeedIcon:SetZOrder(1);
	self:SyncTabs();

	self.toolbarSurface = Turbine.UI.Control();
	self.toolbarSurface:SetParent(self);
	self.toolbarSurface:SetBackColor(Theme.Surface);
	self.toolbarSurface:SetMouseVisible(false);
	self.searchIcon = makeImage(self, "search");
	self.searchLabel = makeLabel(self, self.body, self.trim);
	self.searchLabel:SetText(strings.search);

	self.searchBox = Turbine.UI.Lotro.TextBox();
	self.searchBox:SetParent(self);
	self.searchBox:SetFont(self.small);
	self.searchBox:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);
	self.searchBox:SetMultiline(false);
	self.searchBox:SetMouseVisible(true);
	-- Typing only notes the text; Update searches 0.35 s after the last key. A single
	-- character matches too much to be worth a rebuild.
	self.searchBox.TextChanged = function()
		local text = self.searchBox:GetText();
		if text == self.query then
			self.pendingQuery = false;
			return;
		end
		self.pendingQuery = text;
		self.pendingAt = Turbine.Engine.GetGameTime();
		self:SetWantsUpdates(true);
	end
	self.Update = function()
		if self.pendingQuery == false then
			self:SetWantsUpdates(false);
			return;
		end
		if Turbine.Engine.GetGameTime() - self.pendingAt < 0.35 then return; end
		self:SetWantsUpdates(false);
		self:Search(self.pendingQuery);
	end

	self.clearButton = FlatButton(strings.clear);
	self.clearButton:SetParent(self);
	self.clearButton:SetSize(80, 22);
	self.clearButton:SetFont(self.small);
	self.clearButton.Click = function()
		self.pendingQuery = false;
		self.searchBox:SetText("");
		self:Search("");
	end
	self.clearIcon = makeImage(self, "clear");

	self.countLabel = makeLabel(self, self.body, self.trim);

	-- Active filters as removable chips, in one row under the header. The bar keeps
	-- its space even when empty, so the body never jumps.
	self.chipButtons = {};
	self.chipExtra = 0;
	self.facetCache = {};

	-- Character switch: any character of this server that has progress. A click
	-- moves to the next one; the label says whose numbers are shown and how old the
	-- import is.
	self.characterButton = FlatButton(strings.character);
	self.characterButton:SetParent(self);
	self.characterButton:SetSize(150, 20);
	self.characterButton:SetFont(self.small);
	self.characterButton.Click = function()
		if self.CharacterClicked then self.CharacterClicked(); end
	end
	self.characterLabel = makeLabel(self, self.body, self.trim);
	self.characterLabel:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleRight);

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
	-- A dark inset edge around the list, so it reads as a recessed panel.
	self.treeEdge = {};
	for index = 1, 4 do
		local line = Turbine.UI.Control();
		line:SetParent(self);
		line:SetBackColor(Theme.EdgeDark);
		line:SetMouseVisible(false);
		self.treeEdge[index] = line;
	end
	-- List selection is the click path the client already uses elsewhere.
	self.tree.SelectedIndexChanged = function()
		local index = self.tree:GetSelectedIndex();
		self.tree:SetSelectedIndex(0);
		if index == nil or index == 0 then return; end
		local action = self.actions[index];
		if action ~= nil then action(); end
	end
	self.results = Turbine.UI.ListBox();
	self.results:SetParent(self);
	self.results:SetBackColor(Theme.Surface);
	self.results:SetMouseVisible(true);
	self.resultsScroll = Turbine.UI.Lotro.ScrollBar();
	self.resultsScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.resultsScroll:SetParent(self.results);
	self.resultsScroll:SetWidth(12);
	self.results:SetVerticalScrollBar(self.resultsScroll);
	self.resultsHeading = makeLabel(self, self.small, self.trim);
	self.results.SelectedIndexChanged = function()
		local index = self.results:GetSelectedIndex();
		self.results:SetSelectedIndex(0);
		local action = index and self.resultActions[index];
		if action then action(); end
	end

	self.detailSurface = Turbine.UI.Control();
	self.detailSurface:SetParent(self);
	self.detailSurface:SetBackColor(Theme.Surface);
	self.detailSurface:SetMouseVisible(false);
	self.detailTitle = makeLabel(self, self.font, self.trim);
	self.detailTitle:SetSelectable(true);
	self.detailTitle:SetMultiline(true);
	-- One shared status mark for the shown record (the tree uses its own marks).
	self.detailStatus = makeStatusMark(self, 18);
	self.detailStatus:SetVisible(false);
	self.rewardStrip = Turbine.UI.ListBox();
	self.rewardStrip:SetParent(self);
	self.rewardStrip:SetMouseVisible(true);
	self.rewardStrip:SetBackColor(Theme.Surface);
	self.rewardStrip:SetVisible(false);
	self.rewardScroll = Turbine.UI.Lotro.ScrollBar();
	self.rewardScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.rewardScroll:SetParent(self.rewardStrip);
	self.rewardScroll:SetWidth(12);
	self.rewardStrip:SetVerticalScrollBar(self.rewardScroll);
	self.rewardHeading = makeLabel(self, self.body, self.trim);
	self.rewardHeading:SetText(strings.rewards);
	self.rewardHeading:SetVisible(false);
	self.rewardSlots = {};
	-- Item rewards are drawn by the client: a quickslot bound to the item id shows
	-- the game's own icon and tooltip. The plugin's own texture and tooltip are the
	-- fallback for an id the client refuses.
	self.nativeRewards = true;
	self.detailText = makeLabel(self, self.body, self.trim);
	self.detailText:SetSelectable(true);
	self.detailText:SetMultiline(true);
	self.detailScroll = Turbine.UI.Lotro.ScrollBar();
	self.detailScroll:SetOrientation(Turbine.UI.Orientation.Vertical);
	self.detailScroll:SetParent(self);
	self.detailScroll:SetBackColor(self.back);
	self.detailScroll:SetWidth(12);
	self.detailText:SetVerticalScrollBar(self.detailScroll);

	-- The pin sits on top of the quickslot as a click-through cover: the slot has to
	-- stay clickable (it is what fires MoorMap), but it also prints the alias text
	-- inside itself, which looks like a broken button. Both cover and icon ignore
	-- the mouse, so the click reaches the slot underneath.
	self.mapSlot = Turbine.UI.Lotro.Quickslot();
	self.mapSlot:SetParent(self);
	self.mapSlot:SetSize(22, 22);
	self.mapSlot:SetAllowDrop(false);
	self.mapSlot:SetVisible(false);
	self.mapShortcut = Turbine.UI.Lotro.Shortcut(Turbine.UI.Lotro.ShortcutType.Alias, "");
	self.mapShortcut:SetData("");
	self.mapSlot:SetShortcut(self.mapShortcut);
	self.mapCommand = false;
	self.mapSlot.DragDrop = function() self.mapSlot:SetShortcut(self.mapShortcut); end;
	self.mapCover = Turbine.UI.Control();
	self.mapCover:SetParent(self);
	self.mapCover:SetSize(22, 22);
	self.mapCover:SetBackColor(self.back);
	self.mapCover:SetMouseVisible(false);
	self.mapCover:SetVisible(false);
	self.mapIcon = makeImage(self.mapCover, "mappin");
	self.mapIcon:SetPosition(2, 2);
	self.mapLabel = makeLabel(self, self.body, self.gold);
	self.mapLabel:SetText(strings.showmap);
	self.mapInfo = makeLabel(self, self.body, self.trim);
	-- Chain jumps and the catalogue address sit under the map row.
	self.chainPrev = FlatButton("");
	self.chainNext = FlatButton("");
	for _, button in ipairs({ self.chainPrev, self.chainNext }) do
		button:SetParent(self);
		button:SetSize(94, 18);
		button:SetFont(self.small);
		button:SetVisible(false);
	end
	self.chainPrev.Click = function() self:JumpTo(self.chainPrevTarget); end;
	self.chainNext.Click = function() self:JumpTo(self.chainNextTarget); end;
	self.sourceLabel = makeLabel(self, self.small, Theme.Weak);
	self.sourceLabel:SetSelectable(true);
	self.sourceLabel:SetMultiline(true);
	self.sourceLabel:SetVisible(false);

	-- List filter: four buttons side by side, the active one marked.
	self.filterButtons = {};
	for _, name in ipairs(FILTER_ORDER) do
		local button = FlatButton(strings["filter" .. name]);
		button:SetParent(self);
		button:SetSize(86, 20);
		button:SetFont(self.small);
		button.Click = function() self:SetFilter(name); end
		self.filterButtons[name] = button;
	end
	self.questFilterButton = FlatButton(strings.questfilter);
	self.questFilterButton:SetParent(self);
	self.questFilterButton:SetSize(112, 20);
	self.questFilterButton:SetFont(self.small);
	self.questFilterButton.Click = function() self:OpenQuestFilter(); end;
	self.quickLevelLabel = makeLabel(self, self.small, self.trim);
	self.quickLevelLabel:SetText(strings.filterlevel);
	self.quickLevelFromLabel = makeLabel(self, self.small, self.dim);
	self.quickLevelFromLabel:SetText(strings.filterlevelfrom);
	self.quickLevelDivider = makeLabel(self, self.small, self.dim);
	self.quickLevelDivider:SetText(strings.filterlevelto);
	self.quickSeparator = makeLabel(self, self.small, self.dim);
	self.quickSeparator:SetText("|");
	self.quickLevelFrom = Turbine.UI.Lotro.TextBox();
	self.quickLevelTo = Turbine.UI.Lotro.TextBox();
	for _, field in ipairs({ self.quickLevelFrom, self.quickLevelTo }) do
		field:SetParent(self);
		field:SetFont(self.small);
		field:SetMultiline(false);
		field.KeyDown = function(_, args)
			local action = Turbine.UI.Lotro.Action;
			if args and action and args.Action ~= nil
				and (args.Action == action.EnterKey or args.Action == action.Enter) then
				self:ApplyLevel(self.quickLevelFrom:GetText(), self.quickLevelTo:GetText());
			end
		end;
	end
	self.quickLevelApply = FlatButton(strings.levelapply);
	self.quickLevelApply:SetParent(self);
	self.quickLevelApply.Click = function()
		self:ApplyLevel(self.quickLevelFrom:GetText(), self.quickLevelTo:GetText());
	end;
	self.quickLevelClear = FlatButton("×");
	self.quickLevelClear:SetParent(self);
	self.quickLevelClear.Click = function() self:ApplyLevel("", ""); end;
	self:SyncLevel();

	-- Objectives and steps stay hidden until asked for, so the solution is not in
	-- view right away. The choice is kept.
	self.stepsButton = FlatButton("");
	self.stepsButton:SetParent(self);
	self.stepsButton:SetSize(160, 20);
	self.stepsButton:SetFont(self.small);
	self.stepsButton.Click = function()
		-- Only for the entry on show; the next one starts hidden again.
		self.showObjectives = true;
		if self.record then self:ShowDetails(self.record, true); end
	end

	self:Layout();
	self.SizeChanged = function()
		MagicQuestLog.Frame.Layout(self);
		self:Layout();
	end;
	self.PositionChanged = function()
		self:SyncTabs();
		local settingsNow = MagicQuestLog.Settings.Get();
		settingsNow.windowLeft = self:GetLeft();
		settingsNow.windowTop = self:GetTop();
		MagicQuestLog.Settings.Save();
	end;
	self.VisibleChanged = function()
		self:SyncTabs();
		local settingsNow = MagicQuestLog.Settings.Get();
		settingsNow.windowVisible = self:IsVisible();
		MagicQuestLog.Settings.Save();
		if not self:IsVisible() then
			Tooltip:Clear();
			local dialog = rawget(self, "questFilterWindow");
			if dialog then dialog:SetVisible(false); end
		end
		if self:IsVisible() then
			-- A hidden window cannot measure wrapped text; the first time it is on
			-- screen the rows are measured for real. Later openings keep the heights.
			if not self.measuredVisible then
				self.measuredVisible = true;
				self:Remeasure();
			elseif self.stale then
				self.stale = false;
				self:Rebuild();
			end
			-- A new import may have arrived while the window was closed.
			if self.Shown then self.Shown(); end
		end
	end;
	self:ShowDetails(nil);
	self:BuildQuestFilterWindow();
	-- No tree here: the first build comes from ShowCharacter with the progress.
end

function Window:SyncTabs()
	local left, top = self:GetLeft(), self:GetTop();
	self.tabs:SetPosition(math.max(0, left - TAB_WIDTH + 1), top + ROW);
	self.tabs:SetVisible(self:IsVisible());
end

function Window:LevelBounds(from, to)
	local low, high = tonumber(from), tonumber(to);
	low = low and low >= 1 and math.floor(low) or false;
	high = high and high >= 1 and math.floor(high) or false;
	if low and high and low > high then low, high = high, low; end
	return low, high;
end

function Window:SyncLevel()
	self.quickLevelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
	self.quickLevelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
end

function Window:ApplyLevel(from, to)
	self.minLevel, self.maxLevel = self:LevelBounds(from, to);
	local settings = MagicQuestLog.Settings.Get();
	settings.minLevel, settings.maxLevel = self.minLevel or nil, self.maxLevel or nil;
	self:SyncLevel();
	MagicQuestLog.Settings.Save();
	self:Rebuild();
end

function Window:BuildQuestFilterWindow()
	-- Same slate frame as the main window, so the dialog does not fall back to the
	-- client's silver skin. Its content starts below the drawn title bar.
	local dialog = MagicQuestLog.Frame(self.strings.questfiltertitle);
	dialog:SetSize(664, 362);
	dialog:SetOpacity(1);
	dialog:SetMouseVisible(true);
	dialog:SetZOrder(300);
	dialog:SetVisible(false);
	local TOP = 14;
	self.questFilterWindow = dialog;
	self.questFilterChecks = {};

	local function checkbox(key, text, left, top, width, parent)
		local checkboxOk, control = pcall(function() return Turbine.UI.Lotro.CheckBox(); end);
		if not checkboxOk then
			control = Turbine.UI.Control();
			control.checked = false;
			control.SetChecked = function(self, value) self.checked = value == true; end;
			control.IsChecked = function(self) return self.checked == true; end;
		end
		control:SetParent(parent or dialog);
		control:SetPosition(left, top + TOP);
		control:SetSize(width, 22);
		control:SetFont(self.small);
		control:SetText(text);
		if key then
			control:SetChecked(self.questFilters[key] == true);
			self.questFilterChecks[key] = control;
		end
		return control;
	end
	local function label(text, top)
		local control = makeLabel(dialog, self.small, self.trim);
		control:SetPosition(18, top + TOP);
		control:SetSize(390, 20);
		control:SetText(text);
		return control;
	end

	local groupLabel = label(self.strings.filtergroup, 42);
	checkbox("groupNone", self.strings.filtergroupnone, 18, 38, 390);
	checkbox("groupSmall", self.strings.filtersmall, 18, 62, 190);
	checkbox("groupFellowship", self.strings.filterfellowship, 218, 62, 190);

	-- Merkmale replace the old eleven-type list: content lives in the tree, the
	-- filter only answers what a quest itself is.
	local meritsLabel = label(self.strings.filtermerits, 116);
	local merits = {
		{ "mDaily", self.strings.daily },
		{ "mRepeatable", self.strings.repeatable },
		{ "mInstance", self.strings.instance },
		{ "mScaling", self.strings.scaled },
		{ "mTaskboard", self.strings.filtertask },
	};
	for index, entry in ipairs(merits) do
		local column = (index - 1) % 2;
		local row = math.floor((index - 1) / 2);
		checkbox(entry[1], entry[2], 18 + column * 200, 138 + row * 24, 198);
	end
	self.questFilterChecks.groupNone:SetPosition(18, 78);
	self.questFilterChecks.groupSmall:SetPosition(18, 102);
	self.questFilterChecks.groupFellowship:SetPosition(218, 102);
	local requirements = checkbox(nil, self.strings.filteravailable, 18, 20, 380);
	local heading = label(self.strings.areas, 20);
	heading:SetPosition(432, 34);
	heading:SetSize(220, 22);
	local function choiceList(left, top, width, height)
		local list = Turbine.UI.ListBox();
		list:SetParent(dialog);
		list:SetPosition(left, top);
		list:SetSize(width, height);
		list:SetBackColor(Theme.Inset);
		local scroll = Turbine.UI.Lotro.ScrollBar();
		scroll:SetOrientation(Turbine.UI.Orientation.Vertical);
		scroll:SetParent(list);
		scroll:SetPosition(width - 13, 0);
		scroll:SetSize(12, height);
		list:SetVerticalScrollBar(scroll);
		return list;
	end
	local areas = choiceList(432, 59, 214, 235);
	local deedHeading = label(self.strings.deedtypes, 20);
	local deedTypes = choiceList(18, 59, 386, 112);
	local rewardHeading = label(self.strings.rewards, 162);
	local rewardChecks = {};
	for index, item in ipairs({ { "lp", self.strings.rewardpoints }, { "v", self.strings.virtue },
		{ "t", self.strings.rewardtitle }, { "i", self.strings.rewarditem } }) do
		rewardChecks[item[1]] = checkbox(nil, item[2], 18 + (index - 1) % 2 * 200,
			186 + math.floor((index - 1) / 2) * 24, 198);
	end
	local areaChecks, typeChecks = {}, {};
	local function fill(list, entries, enabled)
		list:ClearItems();
		local sorted, controls = {}, {};
		for _, entry in pairs(entries) do sorted[#sorted + 1] = entry; end
		table.sort(sorted, function(a, b) return a.sortKey < b.sortKey; end);
		for _, entry in ipairs(sorted) do
			local control = checkbox(nil, entry.name, 0, -TOP, list:GetWidth() - 15, list);
			control:SetChecked(enabled[entry.key] == true);
			list:AddItem(control);
			controls[entry.key] = control;
		end
		return controls;
	end
	local function selected(controls)
		local values = {};
		for key, control in pairs(controls) do
			if control:IsChecked() then values[key] = true; end
		end
		return values;
	end

	label(self.strings.filterlevel, 246);
	self.levelFrom = Turbine.UI.Lotro.TextBox();
	self.levelFrom:SetParent(dialog);
	self.levelFrom:SetPosition(188, 246 + TOP);
	self.levelFrom:SetSize(56, 20);
	self.levelFrom:SetFont(self.small);
	self.levelTo = Turbine.UI.Lotro.TextBox();
	self.levelTo:SetParent(dialog);
	self.levelTo:SetPosition(282, 246 + TOP);
	self.levelTo:SetSize(56, 20);
	self.levelTo:SetFont(self.small);
	local toLabel = makeLabel(dialog, self.small, self.trim);
	toLabel:SetPosition(252, 246 + TOP);
	toLabel:SetSize(28, 20);
	toLabel:SetText(self.strings.filterlevelto or "bis");
	local preview = label("", 283);
	preview:SetSize(380, 18);
	local updatingDraft = false;
	local function draft()
		local low, high = self:LevelBounds(self.levelFrom:GetText(), self.levelTo:GetText());
		local quests = self.kind == "quests";
		local status = self.filter;
		local questFilters, deedFilters;
		if quests then
			questFilters = {};
			for key, enabled in pairs(self.questFilters) do questFilters[key] = enabled; end
			for key, control in pairs(self.questFilterChecks) do
				questFilters[key] = control:IsChecked() == true;
			end
			if requirements:IsChecked() and self.completed then status = "available";
			elseif status == "available" then status = "all"; end
		else
			deedFilters = { kinds = selected(typeChecks), rewards = selected(rewardChecks) };
		end
		return { filter = status, minLevel = low, maxLevel = high, questFilters = questFilters,
			deedFilters = deedFilters, areas = selected(areaChecks) };
	end
	local function updatePreview()
		if updatingDraft or not dialog:IsVisible() then return; end
		local options = draft();
		options.countOnly = true;
		options.level = self.level or nil;
		options.running = self.running or nil;
		local total = Model.Build(self:Catalog(), self.query, self.strings, self.completed or nil, self.context, options);
		preview:SetText(tostring(total) .. " " .. self.strings.results);
	end
	requirements.CheckedChanged = updatePreview;
	for _, controls in ipairs({ self.questFilterChecks, rewardChecks }) do
		for _, control in pairs(controls) do control.CheckedChanged = updatePreview; end
	end
	self.levelFrom.TextChanged = updatePreview;
	self.levelTo.TextChanged = updatePreview;

	local reset = FlatButton(self.strings.filterreset);
	reset:SetParent(dialog);
	reset:SetSize(110, 22);
	reset:SetPosition(18, 315);
	reset:SetFont(self.small);
	reset.Click = function()
		updatingDraft = true;
		-- Group boxes allow; merit boxes require. Resetting means "no narrowing":
		-- every group allowed, no merit required.
		for key, control in pairs(self.questFilterChecks) do
			control:SetChecked(string.sub(tostring(key), 1, 1) ~= "m");
		end
		self.levelFrom:SetText("");
		self.levelTo:SetText("");
		requirements:SetChecked(false);
		for _, controls in ipairs({ areaChecks, typeChecks, rewardChecks }) do
			for _, control in pairs(controls) do control:SetChecked(false); end
		end
		updatingDraft = false;
		updatePreview();
	end;
	local apply = FlatButton(self.strings.filterapply);
	apply:SetParent(dialog);
	apply:SetSize(110, 22);
	apply:SetPosition(536, 315);
	apply:SetFont(self.small);
	apply.Click = function()
		local settingsNow = MagicQuestLog.Settings.Get();
		local values = draft();
		if self.kind == "quests" then
			for key in pairs(self.questFilterChecks) do
				self.questFilters[key] = values.questFilters[key] == true;
				settingsNow.questFilters[key] = self.questFilters[key];
			end
		else
			self.deedFilters = values.deedFilters;
			settingsNow.deedFilters = self.deedFilters;
		end
		self.filter = values.filter;
		self.areaFilters[self.kind] = values.areas;
		if next(self.areaFilters[self.kind]) then self.areaPath = false; end
		settingsNow.areaFilters = self.areaFilters;
		settingsNow.filter = self.filter;
		dialog:SetVisible(false);
		self.treeCacheKey = nil;
		self:ApplyLevel(values.minLevel, values.maxLevel);
	end;
	dialog.VisibleChanged = function()
		if not dialog:IsVisible() then return; end
		updatingDraft = true;
		local quests = self.kind == "quests";
		dialog:SetTitle(self.strings.questfilter .. " – " .. self.strings[self.kind]);
		requirements:SetVisible(quests and self.completed ~= false);
		requirements:SetChecked(self.filter == "available");
		groupLabel:SetVisible(quests);
		meritsLabel:SetVisible(quests);
		for key, control in pairs(self.questFilterChecks) do
			control:SetVisible(quests);
			control:SetChecked(self.questFilters[key] == true);
		end
		deedHeading:SetVisible(not quests);
		deedTypes:SetVisible(not quests);
		rewardHeading:SetVisible(not quests);
		for key, control in pairs(rewardChecks) do
			control:SetVisible(not quests);
			control:SetChecked(self.deedFilters.rewards[key] == true);
		end
		local areaOptions, typeOptions = self:FacetOptions();
		areaChecks = fill(areas, areaOptions, self.areaFilters[self.kind]);
		typeChecks = fill(deedTypes, typeOptions, self.deedFilters.kinds);
		for _, controls in ipairs({ areaChecks, typeChecks }) do
			for _, control in pairs(controls) do control.CheckedChanged = updatePreview; end
		end
		self.levelFrom:SetText(self.minLevel and tostring(self.minLevel) or "");
		self.levelTo:SetText(self.maxLevel and tostring(self.maxLevel) or "");
		updatingDraft = false;
		updatePreview();
	end;
end

function Window:FacetOptions()
	local cached = self.facetCache[self.kind];
	if cached then return cached.areas, cached.types; end
	local areas, types = {}, {};
	local function collect(destination, part)
		if part and not destination[part.k] then
			local name = Model.Display(part.n, self.context, self.strings);
			destination[part.k] = { key = part.k, name = name, sortKey = Model.SortKey(name) };
		end
	end
	for _, record in ipairs(self:Catalog()) do
		local path = record.p or {};
		collect(areas, path[2] or path[1]);
		if self.kind == "deeds" then
			for _, part in ipairs(path) do
				if string.sub(part.k, 1, 9) == "category:" then collect(types, part); end
			end
		end
	end
	self.facetCache[self.kind] = { areas = areas, types = types };
	return areas, types;
end

function Window:OpenQuestFilter()
	if self.questFilterWindow == nil then self:BuildQuestFilterWindow(); end
	local dialog = self.questFilterWindow;
	local display = Turbine.UI.Display;
	local left = self:GetLeft() + math.floor((self:GetWidth() - dialog:GetWidth()) / 2);
	local top = self:GetTop() + 52;
	left = math.max(10, math.min(left, display:GetWidth() - dialog:GetWidth() - 10));
	top = math.max(35, math.min(top, display:GetHeight() - dialog:GetHeight() - 10));
	dialog:SetPosition(left, top);
	dialog:SetVisible(true);
	-- A second plugin window opens behind the first unless it is activated.
	pcall(function() dialog:Activate(); end);
end

--- Run a search now. A single character would match most of the catalog, so it
--- counts as no search.
function Window:Search(text)
	text = tostring(text or "");
	local trimmed = string.gsub(text, "^%s+", "");
	trimmed = string.gsub(trimmed, "%s+$", "");
	local characters = select(2, string.gsub(trimmed, "[^\128-\191]", ""));
	if characters < 2 then text = ""; end
	self.pendingQuery = false;
	if text == self.query then return; end
	self.query = text;
	self:Rebuild();
end

function Window:Layout()
	local width, height = self:GetWidth(), self:GetHeight();
	self.toolbarSurface:SetPosition(2, ROW - 4);
	self.toolbarSurface:SetSize(width - 4, width < 900 and 82 or 56);
	self.kindQuestIcon:SetPosition(5, 3);
	self.kindQuest:SetPosition(0, 0);
	self.kindDeedIcon:SetPosition(5, 31);
	self.kindDeed:SetPosition(0, 28);
	local labelLeft = MARGIN;
	self.searchIcon:SetPosition(labelLeft, ROW + 2);
	self.searchLabel:SetPosition(labelLeft + 22, ROW + 2);
	self.searchLabel:SetSize(145, 20);
	local boxLeft = labelLeft + 172;
	local searchEnd = math.floor(width * 0.63);
	self.clearButton:SetPosition(searchEnd, ROW);
	self.clearIcon:SetPosition(searchEnd + 8, ROW + 4);
	self.searchBox:SetPosition(boxLeft, ROW);
	self.searchBox:SetSize(math.max(50, searchEnd - 6 - boxLeft), 20);
	local filterLeft = MARGIN;
	local filterTop = ROW + 27;
	local levelWidth = 379;
	local levelLeft = width - MARGIN - levelWidth;
	local statusWidth = width < 900 and width - MARGIN * 2 or levelLeft - MARGIN;
	local buttonScale = math.min(1, (statusWidth - 20) / 508);
	for _, name in ipairs(FILTER_ORDER) do
		local buttonWidth = math.floor((name == "open" and 148 or 120) * buttonScale);
		self.filterButtons[name]:SetSize(buttonWidth, 22);
		self.filterButtons[name]:SetPosition(filterLeft, filterTop);
		filterLeft = filterLeft + buttonWidth + 4;
	end
	self.quickSeparator:SetPosition(levelLeft, filterTop);
	self.quickSeparator:SetSize(12, 22);
	self.quickLevelLabel:SetPosition(levelLeft + 15, filterTop);
	self.quickLevelLabel:SetSize(45, 22);
	self.quickLevelFromLabel:SetPosition(levelLeft + 62, filterTop);
	self.quickLevelFromLabel:SetSize(28, 22);
	self.quickLevelFrom:SetPosition(levelLeft + 90, filterTop);
	self.quickLevelFrom:SetSize(42, 22);
	self.quickLevelDivider:SetPosition(levelLeft + 135, filterTop);
	self.quickLevelDivider:SetSize(23, 22);
	self.quickLevelTo:SetPosition(levelLeft + 158, filterTop);
	self.quickLevelTo:SetSize(32, 22);
	self.quickLevelApply:SetPosition(levelLeft + 194, filterTop);
	self.quickLevelApply:SetSize(53, 22);
	self.quickLevelClear:SetPosition(levelLeft + 251, filterTop);
	self.quickLevelClear:SetSize(24, 22);
	self.questFilterButton:SetPosition(width - MARGIN - 112, filterTop);
	if width < 900 then
		-- Small displays keep the status strip intact and put the trailing controls
		-- on a continuation line instead of drawing them over the status buttons.
		local continuation = filterTop + 26;
		self.quickSeparator:SetPosition(MARGIN, continuation);
		self.quickLevelLabel:SetPosition(MARGIN + 15, continuation);
		self.quickLevelFromLabel:SetPosition(MARGIN + 62, continuation);
		self.quickLevelFrom:SetPosition(MARGIN + 90, continuation);
		self.quickLevelDivider:SetPosition(MARGIN + 135, continuation);
		self.quickLevelTo:SetPosition(MARGIN + 158, continuation);
		self.quickLevelApply:SetPosition(MARGIN + 194, continuation);
		self.quickLevelClear:SetPosition(MARGIN + 251, continuation);
		self.questFilterButton:SetPosition(width - MARGIN - 112, continuation);
	end
	self.characterButton:SetPosition(width - MARGIN - 150, ROW);
	local characterLeft = searchEnd + 85;
	self.characterLabel:SetPosition(characterLeft, ROW);
	self.characterLabel:SetSize(math.max(0, width - MARGIN - 155 - characterLeft), 20);

	self.chipTop = HEADER + (width < 900 and 41 or 15);
	local bodyTop = self.chipTop + 27 + self.chipExtra;
	local bodyHeight = math.max(120, height - bodyTop - MARGIN - FOOTER);
	local treeWidth = math.floor((width - MARGIN * 4) * 0.26);
	self.tree:SetPosition(MARGIN, bodyTop);
	local treeHeight = math.max(80, bodyHeight - 30);
	self.tree:SetSize(treeWidth, treeHeight);
	self.treeEdge[1]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[1]:SetSize(treeWidth + 2, 1);
	self.treeEdge[2]:SetPosition(MARGIN - 1, bodyTop + treeHeight); self.treeEdge[2]:SetSize(treeWidth + 2, 1);
	self.treeEdge[3]:SetPosition(MARGIN - 1, bodyTop - 1); self.treeEdge[3]:SetSize(1, treeHeight + 1);
	self.treeEdge[4]:SetPosition(MARGIN + treeWidth, bodyTop - 1); self.treeEdge[4]:SetSize(1, treeHeight + 1);
	self.treeScroll:SetPosition(treeWidth - 14, 0);
	self.treeScroll:SetHeight(treeHeight - 2);
	self.countLabel:SetPosition(MARGIN, bodyTop + treeHeight + 5);
	self.countLabel:SetSize(treeWidth + 190, 20);

	local resultLeft = MARGIN * 2 + treeWidth;
	local resultWidth = math.floor((width - MARGIN * 4) * 0.27);
	self.resultsHeading:SetPosition(resultLeft, bodyTop);
	self.resultsHeading:SetSize(resultWidth, 20);
	self.results:SetPosition(resultLeft, bodyTop + 22);
	self.results:SetSize(resultWidth, treeHeight - 22);
	self.resultsScroll:SetPosition(resultWidth - 13, 0);
	self.resultsScroll:SetHeight(treeHeight - 24);
	local detailLeft = resultLeft + resultWidth + MARGIN;
	local detailWidth = math.max(200, width - detailLeft - MARGIN);
	self.detailSurface:SetPosition(detailLeft - 7, bodyTop - 2);
	self.detailSurface:SetSize(detailWidth + 7, bodyHeight);
	self.detailTitle:SetPosition(detailLeft, bodyTop);
	self.detailTitle:SetSize(detailWidth - 30, 46);
	self.detailStatus:SetPosition(detailLeft + detailWidth - 24, bodyTop + 2);
	self.detailButtonTop = bodyTop + bodyHeight - 92;
	self.detailLeft = detailLeft;
	self.detailWidth = detailWidth;
	self.detailBaseTop = bodyTop + 52;
	self:PlaceDetail(self.rewardStrip:IsVisible());
	self.mapSlot:SetPosition(detailLeft, self.detailButtonTop);
	self.mapCover:SetPosition(detailLeft, self.detailButtonTop);
	self.mapIcon:SetPosition(2, 2);
	self.mapLabel:SetPosition(detailLeft + 30, self.detailButtonTop + 5);
	self.mapLabel:SetSize(150, 20);
	self.mapInfo:SetPosition(detailLeft + 186, self.detailButtonTop + 4);
	self.chainPrev:SetPosition(detailLeft, self.detailButtonTop + 28);
	self.chainNext:SetPosition(detailLeft + 100, self.detailButtonTop + 28);
	self.sourceLabel:SetPosition(detailLeft, self.detailButtonTop + 50);
	self.sourceLabel:SetSize(math.max(60, detailWidth - 14), 38);
	self.mapInfo:SetSize(math.max(60, detailWidth - 186), 20);
	for _, row in ipairs(self.rows) do self:Sizes(row.control, row.depth, row.list); end
end

function Window:PlaceDetail(withIcons)
	if self.detailLeft == nil then return; end
	local top, bottom = self.detailBaseTop, self.detailButtonTop;
	local rewardWidth = math.max(60, self.detailWidth - 14);
	if withIcons then
		local count = self.rewardStrip:GetItemCount();
		local rewardHeight = math.min(count * 31, 93);
		bottom = bottom - rewardHeight - 24;
		self.rewardHeading:SetPosition(self.detailLeft, bottom);
		self.rewardHeading:SetSize(rewardWidth, 20);
		self.rewardStrip:SetPosition(self.detailLeft, bottom + 21);
		self.rewardStrip:SetSize(rewardWidth, rewardHeight);
		self.rewardScroll:SetPosition(rewardWidth - 13, 0);
		self.rewardScroll:SetHeight(rewardHeight);
		for index = 1, count do
			local slot = self.rewardSlots[index];
			slot.row:SetSize(rewardWidth - 14, 31);
			slot.label:SetSize(math.max(20, rewardWidth - 52), 30);
		end
	end
	self.detailText:SetPosition(self.detailLeft, top);
	local textHeight = math.max(20, bottom - top - 8);
	self.detailText:SetSize(math.max(60, self.detailWidth - 14), textHeight);
	self.detailScroll:SetPosition(self.detailLeft + self.detailWidth - 14, top);
	self.detailScroll:SetHeight(textHeight);
	self.detailTop, self.detailMax = top, textHeight;
end

local SOURCE_SEGMENT = {
	de = { quests = "aufgabe", deeds = "tat" },
	en = { quests = "quest", deeds = "deed" },
	fr = { quests = "quete", deeds = "prouesse" },
};

--- The catalogue address of the shown entry, as selectable text. The client opens no
--- browser, so this is meant to be read off and typed; it uses the id, not a slug.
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
	self.sourceLabel:SetVisible(true);
end

--- Previous and next entry of the quest chain as buttons. Deeds have no chain, and
--- an unknown neighbour (not in this catalogue) gets no button.
function Window:ShowChain(record)
	local byId = (self.root and self.root.byId) or {};
	local previous = nil;
	for _, id in ipairs((record and record.pq) or {}) do
		if byId[id] ~= nil then previous = byId[id]; break; end
	end
	local following = byId[(record and record.nq) or ""] or nil;
	self.chainPrevTarget, self.chainNextTarget = previous and previous.id or false, following and following.id or false;
	self.chainPrev:SetText("‹ " .. tostring(self.strings.before or "davor"));
	self.chainNext:SetText(tostring(self.strings.after or "danach") .. " ›");
	self.chainPrev:SetVisible(previous ~= nil);
	self.chainNext:SetVisible(following ~= nil);
end

--- Jump to a chained entry. The tree keeps its selection; the details follow the id.
function Window:JumpTo(id)
	if not id then return; end;
	local byId = (self.root and self.root.byId) or {};
	local target = byId[id];
	if target ~= nil then
		self:ShowDetails(target);
	end
end

--- Icons for the item rewards of the shown record. The client's item textures are
--- addressed by resource id, so nothing has to be shipped for them.
function Window:ShowRewardIcons(record)
	local index = MagicQuestLog.itemIndex or {};
	local items, separated = {}, {};
	for _, entry in ipairs((record and record.rw) or {}) do
		local kind = entry[1];
		if kind == "i" or kind == "c" then
			local id = entry[#entry];
			local meta = (type(id) == "string") and index[id] or nil;
			if meta ~= nil and meta.ic ~= nil then
				items[#items + 1] = {
					id = id,
					meta = meta,
					name = MagicQuestLog.Model.Resolve(entry[2], self.context or {}, self.strings),
					choice = kind == "c",
					count = kind == "i" and tonumber(entry[5]) or nil,
				};
				separated[entry] = true;
			end
		end
	end
	local shown = #items;
	self.rewardStrip:ClearItems();
	for _, slot in ipairs(self.rewardSlots) do slot.row:SetVisible(false); end
	for index2 = 1, shown do
		local slot = self.rewardSlots[index2];
		if slot == nil then
			local row = Turbine.UI.Control();
			row:SetParent(self.rewardStrip);
			row:SetSize(250, 31);
			row:SetBackColor(Theme.SurfaceHigh);
			local label = makeLabel(row, self.small, self.trim);
			label:SetPosition(34, 0);
			label:SetMultiline(true);
			local holder = Turbine.UI.Control();
			holder:SetParent(row);
			holder:SetPosition(1, 1);
			holder:SetSize(29, 29);
			holder:SetMouseVisible(false);
			local icon = Turbine.UI.Control();
			icon:SetParent(holder);
			icon:SetPosition(1, 1);
			icon:SetSize(27, 27);
			icon:SetZOrder(3);
			icon:SetMouseVisible(false);
			local quick = Turbine.UI.Lotro.Quickslot();
			quick:SetParent(holder);
			quick:SetPosition(1, 1);
			quick:SetSize(27, 27);
			quick:SetZOrder(2);
			quick:SetAllowDrop(false);
			quick:SetMouseVisible(true);
			holder:SetMouseVisible(true);
			holder.MouseEnter = function()
				Tooltip:Show(slot, { name = slot.rewardName, meta = slot.meta, choice = slot.choice }, self.strings);
			end;
			holder.MouseLeave = function() Tooltip:Hide(slot); end;
			holder.MouseClick = function(_, args)
				if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
				Tooltip:Click(slot, { name = slot.rewardName, meta = slot.meta, choice = slot.choice }, self.strings);
			end;
			slot = { holder = holder, icon = icon, quick = quick, row = row, label = label };
			self.rewardSlots[index2] = slot;
		end
		local item = items[index2];
		slot.rewardName, slot.meta, slot.choice, slot.id = item.name, item.meta, item.choice, item.id;
		local prefix = item.count and item.count > 1 and (tostring(item.count) .. " × ") or "";
		slot.label:SetText(prefix .. item.name .. (item.choice and ("\n" .. self.strings.choice) or ""));
		slot.row:SetVisible(true);
		self.rewardStrip:AddItem(slot.row);
		slot.holder:SetBackColor(Theme.Quality[item.meta.q or ""] or Theme.Border);
		local native = false;
		if self.nativeRewards and slot.id ~= nil then
			local ok = pcall(function()
				local data = string.format("0x%016X,0x%s", 0, slot.id);
				local shortcut = Turbine.UI.Lotro.Shortcut(
					Turbine.UI.Lotro.ShortcutType.Item or 2,
					data);
				slot.quick:SetShortcut(shortcut);
				local assigned = slot.quick:GetShortcut();
				if not assigned or type(assigned:GetData()) ~= "string" then return; end
				native = string.lower(assigned:GetData()) == string.lower(data);
			end);
			native = ok and native;
		end
		slot.native = native;
		-- An accepted shortcut does not prove that the client painted its icon.
		-- Keep the resource texture above it and let the mouse reach the shortcut.
		slot.icon:SetVisible(true);
		slot.icon:SetBackground(item.meta.ic);
		slot.quick:SetVisible(native);
		slot.quick:SetMouseVisible(native);
		slot.holder:SetMouseVisible(not native);
	end
	self.rewardStrip:SetVisible(shown > 0);
	self.rewardHeading:SetVisible(shown > 0);
	self:PlaceDetail(shown > 0);
	return separated;
end

function Window:SetFilter(filter)
	self.filter = filter;
	local settingsNow = MagicQuestLog.Settings.Get();
	settingsNow.filter = filter;
	MagicQuestLog.Settings.Save();
	self:Rebuild();
end

function Window:SetKind(kind)
	if self.kind == kind then return; end
	self.kind = kind;
	self.areaPath = false;
	self.kindQuest:SetActive(kind == "quests");
	self.kindDeed:SetActive(kind == "deeds");
	if self.filter == "available" and kind ~= "quests" then self.filter = "all"; end
	self.expanded = {};
	-- The right pane belonged to the other kind: a quest left open next to a deed
	-- tree reads like a wrong entry, so it goes back to the prompt.
	self:ShowDetails(nil);
	self:Rebuild();
end

function Window:Catalog()
	return (self.catalogs or {})[self.kind] or {};
end

function Window:Rebuild(force)
	local perf = MagicQuestLog.Perf;
	local started = perf.Now();
	perf.Frame("Rebuild");
	self.perfRulerCount, self.perfRulerSeconds = 0, 0;
	-- Heights measured on screen are real; a later opening needs no new ruler pass.
	if self:IsVisible() then self.measuredVisible = true; end
	-- Only kind, query or progress change the tree. Expanding is a display
	-- change, so it must not rebuild and re-sort the whole catalog.
	local filterKey = {};
	for _, name in ipairs({ "groupNone", "groupSmall", "groupFellowship", "typeNormal", "typeTask",
		"typeInstance", "typeMission", "typeSkirmish", "typeFestival", "typeEpic", "typeCraft",
		"typeClass", "typeRace", "typeOther", "mDaily", "mRepeatable", "mInstance", "mScaling",
		"mTaskboard" }) do
		filterKey[#filterKey + 1] = self.questFilters[name] and "1" or "0";
	end
	local key = self.kind .. "\1" .. tostring(self.query) .. "\1" .. (self.completed and "known" or "?")
		.. "\1" .. Model.ContextKey(self.context) .. "\1" .. self.filter .. "\1" .. tostring(self.level)
		.. "\1" .. table.concat(filterKey) .. "\1" .. (self.running and "live" or "?")
		.. "\1" .. tostring(self.minLevel) .. "-" .. tostring(self.maxLevel);
	if force or self.treeCacheKey ~= key or self.root == nil then
		local buildStarted = perf.Now();
		self.root = Model.Build(self:Catalog(), self.query, self.strings, self.completed or nil, self.context,
			{ filter = self.filter, level = self.level or nil, running = self.running or nil,
				minLevel = self.minLevel or nil, maxLevel = self.maxLevel or nil,
				questFilters = self.kind == "quests" and self.questFilters or nil,
				deedFilters = self.kind == "deeds" and self.deedFilters or nil,
				areas = self.areaFilters[self.kind], navigation = true });
		perf.Record("Model.Build", buildStarted);
		self.treeCacheKey = key;
		-- New counts and names: rows made for the old tree are stale.
		self.rowCache = {};
		self.visibleResults = RESULT_PAGE;
	end
	local fillStarted = perf.Now();
	self:RenderChips();
	self.tree:SetSelectedIndex(0);
	self.tree:ClearItems();
	self.rows = {};
	self.actions = {};
	self.areaNodes = {};
	self.countLabel:SetText(self:CountText());
	for _, child in ipairs(self.root.order) do self:AddNode(child, 0, "|"); end
	self:RenderResults();
	perf.Record("ClearItems + AddItem", fillStarted, " (" .. #self.rows .. " Zeilen)");
	perf.Record("Rebuild gesamt", started, " (Lineal: " .. self.perfRulerCount .. " / "
		.. string.format("%.1f ms", self.perfRulerSeconds * 1000) .. ")");
end

--- Headline count. With progress it reports finished of total, and says so. A set
--- that only holds live completions cannot know older history, so it is labelled
--- as partial instead of claiming a full count.
--- What narrows the list right now, as removable chips. The filter row shows the
--- state buttons; this row says which of them and which dialog settings are on.
function Window:RenderChips()
	local chips = {};
	if self.filter == "available" then
		local caption = self.strings["filter" .. tostring(self.filter)] or tostring(self.filter);
		chips[#chips + 1] = { label = caption, clear = function() self:SetFilter("all"); end };
	end
	if self.minLevel or self.maxLevel then
		local low = self.minLevel and tostring(self.minLevel) or "…";
		local high = self.maxLevel and tostring(self.maxLevel) or "…";
		chips[#chips + 1] = { label = (self.strings.filterlevel or "Stufe") .. " " .. low .. "–" .. high,
			clear = function() self:ApplyLevel("", ""); end };
	end
	local merits = {
		{ key = "mDaily", label = self.strings.daily },
		{ key = "mRepeatable", label = self.strings.repeatable },
		{ key = "mInstance", label = self.strings.instance },
		{ key = "mScaling", label = self.strings.scaled },
		{ key = "mTaskboard", label = self.strings.filtertask },
	};
	if self.kind == "quests" then
		for _, group in ipairs({ { "groupNone", self.strings.filtergroupnone },
			{ "groupSmall", self.strings.filtersmall }, { "groupFellowship", self.strings.filterfellowship } }) do
			local key = group[1];
			if not self.questFilters[key] then
				chips[#chips + 1] = { label = "− " .. group[2], clear = function()
					self.questFilters[key] = true;
					MagicQuestLog.Settings.Save();
					self:Rebuild();
				end };
			end
		end
	end
	for _, merit in ipairs(merits) do
		if self.kind == "quests" and self.questFilters[merit.key] == true then
			local key = merit.key;
			chips[#chips + 1] = { label = tostring(merit.label), clear = function()
				self.questFilters[key] = false;
				local settingsNow = MagicQuestLog.Settings.Get();
				settingsNow.questFilters[key] = false;
				MagicQuestLog.Settings.Save();
				self.treeCacheKey = nil;
				self:Rebuild();
			end };
		end
	end
	local function facetChip(values, labels, group)
		if not next(values) then return; end
		local names = {};
		for key in pairs(values) do
			if labels[key] then names[#names + 1] = labels[key].name; end
		end
		table.sort(names);
		local label = #names == 1 and names[1] or (group .. ": " .. tostring(#names));
		chips[#chips + 1] = { label = label, clear = function()
			for key in pairs(values) do values[key] = nil; end
			self.treeCacheKey = nil;
			MagicQuestLog.Settings.Save();
			self:Rebuild();
		end };
	end
	local areas, types = self:FacetOptions();
	facetChip(self.areaFilters[self.kind], areas, self.strings.areas);
	if self.kind == "deeds" then
		facetChip(self.deedFilters.kinds, types, self.strings.deedtypes);
		facetChip(self.deedFilters.rewards, {
			lp = { name = self.strings.rewardpoints }, v = { name = self.strings.virtue },
			t = { name = self.strings.rewardtitle }, i = { name = self.strings.rewarditem },
		}, self.strings.rewards);
	end
	local left, row = MARGIN, 0;
	for index, chip in ipairs(chips) do
		local button = self.chipButtons[index];
		if button == nil then
			button = FlatButton("");
			button:SetParent(self);
			button:SetFont(self.small);
			self.chipButtons[index] = button;
		end
		button:SetText("× " .. chip.label);
		local width = math.min(250, 26 + #chip.label * 6);
		if left > MARGIN and left + width > self:GetWidth() - MARGIN then
			row, left = row + 1, MARGIN;
		end
		button:SetSize(width, 18);
		button:SetPosition(left, self.chipTop + row * 20);
		button:SetVisible(true);
		button.Click = chip.clear;
		left = left + width + 4;
	end
	if self.chipExtra ~= row * 20 then
		self.chipExtra = row * 20;
		self:Layout();
	end
	for index = #chips + 1, #self.chipButtons do
		self.chipButtons[index]:SetVisible(false);
		self.chipButtons[index].Click = nil;
	end
end

function Window:CountText()
	local finished = self.completed and self.root.done or nil;
	if finished == nil then
		return self.strings.results .. ": " .. tostring(self.root.total);
	end
	local label = self.progressExact and self.strings.finished or self.strings.finishedknown;
	return label .. ": " .. tostring(finished) .. " / " .. tostring(self.root.total)
		.. " " .. self.strings.results;
end

--- Finished ids of the logged-in character. false means unknown, never "none done".
--- "exact" tells whether that set can be complete; a live session alone cannot.
function Window:SetProgress(completed, exact, running, level)
	self.completed = completed or false;
	self.progressExact = exact == true;
	self.running = running or false;
	self.level = tonumber(level) or false;
	-- Running quests come from the live quest log, so that state stands without an
	-- import; the other states need one.
	if not self.completed and self.filter ~= "all" and self.filter ~= "running" then
		self.filter = "all";
	end
	self.treeCacheKey = nil;
	if self:IsVisible() then
		self.stale = false;
		self:Rebuild();
	else
		-- Built when the window opens; a closed window does not need a tree.
		self.stale = true;
	end
end

--- Can this client report wrapped text at all? The scroll bar bound to the ruler is
--- the only available answer. A hidden window cannot answer, so the question stays
--- open until it is on screen.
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

--- Height of one line of tree text, measured once with a word that cannot wrap.
--- A client whose font needs more than the assumed LINE gets taller rows from the
--- start instead of every row being judged as two lines.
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

--- Height one tree row needs for this text in this column. The client wraps the real
--- text with the real font, so nothing about the break is guessed. Without a working
--- ruler the length is counted instead: 9 px per character is above the average
--- glyph width of Verdana14, so the estimate errs towards a taller row, never a
--- clipped name.
function Window:RowHeight(text, width)
	text = tostring(text or "");
	width = math.max(LINE, tonumber(width) or LINE);
	local key = text .. "\1" .. tostring(width);
	local known = self.heights[key];
	if known ~= nil then return known; end
	local base = self:LineHeight();
	local height = base;
	-- Shorter than one column of 9 px characters: certainly one line, no ruler.
	local characters = select(2, string.gsub(text, "[^\128-\191]", ""));
	if characters < math.floor(width / 9) and not string.find(text, "\n", 1, true) then
		self.heights[key] = base;
		return base;
	end
	if self:RulerWorks() then
		local measureStarted = MagicQuestLog.Perf.Now();
		self.ruler:SetWidth(width);
		self.ruler:SetText(text);
		for step = 0, 3 do
			height = base + step * LINE;
			self.ruler:SetHeight(height);
			if not self.rulerBar:IsVisible() then break; end
		end
		self.ruler:SetText("");
		self.perfRulerCount = (tonumber(self.perfRulerCount) or 0) + 1;
		self.perfRulerSeconds = (tonumber(self.perfRulerSeconds) or 0)
			+ MagicQuestLog.Perf.Now() - measureStarted;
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

--- Rows measured while the window was hidden used the fallback; once it is visible
--- the real ruler decides, so the cached heights are dropped and rebuilt.
function Window:Remeasure()
	self.heights = {};
	self.rowCache = {};
	self.stale = false;
	self:Rebuild();
end

function Window:Sizes(control, depth, list)
	local width = math.max(80, (list or self.tree):GetWidth() - 16);
	local indent = depth * 14;
	local markerLeft = 3 + indent;
	local labelLeft = (control.marker and 18 or 6) + indent;
	local textLeft = 20 + indent;
	local height = control:GetHeight();
	-- A wrapped name needs a taller row; a row that stays one line high would let
	-- the second line run into the row below it.
	if control.label then
		height = self:RowHeight(control.label:GetText(), math.max(20, width - labelLeft - 6));
	end
	if control.text then
		height = self:RowHeight(control.text:GetText(), math.max(20, width - textLeft - 6));
	end
	if type(rawget(control, "bar")) == "table" then height = height + 5; end
	control:SetSize(width, height);
	if control.marker then
		control.marker:SetPosition(markerLeft, 5);
	end
	-- rawget: on this class an unset field reads back as a method, so a plain
	-- lookup would treat every row as if it had a bar.
	local bar = rawget(control, "bar");
	local barNode = rawget(control, "node");
	local hasBar = type(bar) == "table";
	if hasBar then
		local barWidth = math.max(10, width - 12);
		bar:SetPosition(6, height - 4);
		bar:SetSize(barWidth, 3);
		local ratio = 0;
		if barNode ~= nil and (barNode.total or 0) > 0 then
			ratio = (barNode.done or 0) / barNode.total;
		end
		ratio = math.max(0, math.min(1, ratio));
		control.barFill:SetSize(math.max(0, math.floor(barWidth * ratio)), 3);
		control.barFill:SetBackColor(ratio >= 1 and Theme.Done or Theme.Accent);
	end
	if control.label then
		control.label:SetPosition(labelLeft, 0);
		control.label:SetSize(math.max(20, width - labelLeft - 6), height - (hasBar and 5 or 0));
	end
	if control.status then
		control.status:SetPosition(markerLeft, 3);
	end
	if control.text then
		control.text:SetPosition(textLeft, 0);
		control.text:SetSize(math.max(20, width - textLeft - 6), height);
	end
end

function Window:AddRow(control, depth, action, list, actions)
	-- Size first: the list box stacks its items by the height they already have.
	list, actions = list or self.tree, actions or self.actions;
	self:Sizes(control, depth, list);
	self.rows[#self.rows + 1] = { control = control, depth = depth, list = list };
	list:AddItem(control);
	actions[list:GetItemCount()] = action;
end

function Window:AddNode(node, depth, parentPath)
	local path = parentPath .. depth .. "/" .. tostring(node.key);
	local hasChildren = #node.order > 0;
	self.areaNodes[path] = node;
	local open = self.expanded[path] == true;
	local row = self.rowCache[path];
	if row == nil then
	row = Turbine.UI.Control();
	row:SetSize(1, LINE);
	row:SetBackColor(Theme.Inset);
	row:SetMouseVisible(true);
	-- The expander is a chevron texture instead of "[+]"/"[-]" text.
	if hasChildren then
		row.marker = makeImage(row, "closed");
	else
		row.marker = false;
	end
	local label = makeLabel(row, self.body, self.trim);
	label:SetMultiline(true);
	local progress = node.progress or node;
	local caption = node.name .. "   (" .. Model.Counter(progress) .. ")";
	-- Level range on areas (second level) only; deeper rows would double the tree.
	if depth == 1 and node.range ~= nil then
		local level = self.strings.level .. " " .. node.range;
		local width = math.max(20, math.max(80, self.tree:GetWidth() - 16) - (18 + depth * 14) - 6);
		-- A row that wraps anyway puts the whole range on its own line, instead of
		-- the client breaking "112-122" at the hyphen.
		if self:RowHeight(caption .. "   " .. level, width) > self:LineHeight() then
			caption = caption .. "\n" .. level;
		else
			caption = caption .. "   " .. level;
		end
	end
	label:SetText(caption);
	label:SetSize(1, LINE);
	row.label = label;
	row.status, row.text = false, false;
	-- A branch carries its share as a two-pixel bar along the row's bottom edge.
	-- Filled entries and leaves never get one: a bar would suggest progress there.
	if progress.done ~= nil and progress.total > 0 then
		row.node = progress;
		row.bar = Turbine.UI.Control();
		row.bar:SetParent(row);
		row.bar:SetBackColor(Theme.Border);
		row.bar:SetMouseVisible(false);
		row.barFill = Turbine.UI.Control();
		row.barFill:SetParent(row.bar);
		row.barFill:SetPosition(0, 0);
		row.barFill:SetBackColor(Theme.Accent);
		row.barFill:SetMouseVisible(false);
	end
	self.rowCache[path] = row;
	end
	row:SetBackColor(self.areaPath == path and self.selectedBack or Theme.Inset);
	if row.marker then row.marker:SetBackground(ICONS[open and "open" or "closed"]); end
	self:AddRow(row, depth, function()
		self.areaPath = path;
		self.visibleResults = RESULT_PAGE;
		self:ShowDetails(nil);
		if hasChildren then self.expanded[path] = not open; end
		self:Rebuild();
	end);
	if not open then return; end
	for _, child in ipairs(node.order) do self:AddNode(child, depth + 1, path); end
end

function Window:RenderResults()
	local node = self.areaPath and self.areaNodes[self.areaPath];
	local global = self.query ~= "" or not node;
	node = global and self.root or node;
	self.resultsHeading:SetText(global and self.strings.results or node.name);
	self.results:SetSelectedIndex(0);
	self.results:ClearItems();
	self.resultActions = {};
	self.highlighted = false;
	for _, name in ipairs(FILTER_ORDER) do
		local known = name == "all" or (name == "running" and self.running ~= false)
			or ((name == "open" or name == "done") and self.completed ~= false);
		local button = self.filterButtons[name];
		button:SetText(self.strings["filter" .. name] .. (known and ("  " .. node.hits[name]) or ""));
		button:SetActive(name == self.filter);
		button:SetEnabled(known);
	end
	-- Browse the selected branch, or show search hits in one flat list.
	local records = node.results;
	if not records then
		records = {};
		local function collect(branch)
			for _, record in ipairs(branch.items) do records[#records + 1] = record; end
			for _, child in ipairs(branch.order) do collect(child); end
		end
		collect(node);
		if global then
			table.sort(records, function(a, b)
				if a.sortKey == b.sortKey then return tostring(a.id) < tostring(b.id); end
				return a.sortKey < b.sortKey;
			end);
		end
		node.results = records;
	end
	local count = math.min(#records, self.visibleResults);
	self:AddEntries(records, global, count);
	if count == 0 or count < #records then
		local more = Turbine.UI.Control();
		local label = makeLabel(more, self.small, self.trim);
		label:SetMultiline(true);
		label:SetText(count == 0 and self.strings.emptyresults or self.strings.moreresults);
		more.marker, more.text, more.label, more.status = false, false, label, false;
		self:AddRow(more, 0, count < #records and function()
			self.visibleResults = self.visibleResults + RESULT_PAGE;
			self:Rebuild();
		end or nil, self.results, self.resultActions);
	end
end

function Window:AddEntries(records, flat, limit)
	local depth, path = 0, "R" .. tostring(self.areaPath) .. (flat and "F" or "G");
	-- Section headers inside an area: "General" for its own entries, then
	-- sub-areas and quest groups. A click folds a section.
	local counts, sectioned = {}, false;
	for _, record in ipairs(records) do
		counts[record.section or ""] = (counts[record.section or ""] or 0) + 1;
		if (record.section or "") ~= "" then sectioned = true; end
	end
	if flat then sectioned = false; end
	local current = nil;
	for index = 1, limit do
		local record = records[index];
		local section = record.section or "";
		local key = path .. "#" .. section;
		if sectioned and section ~= current then
			current = section;
			if self.folded[key] == nil then
				local sections = 0;
				for _ in pairs(counts) do sections = sections + 1; end
				self.folded[key] = sections > 1;
			end
			local header = self.rowCache["H" .. key];
			if header == nil then
			header = Turbine.UI.Control();
			header:SetSize(1, LINE);
			header:SetBackColor(self.headerBack);
			header:SetMouseVisible(true);
			header.marker = makeImage(header, "closed");
			local caption = section == "" and self.strings.general or section;
			local label = makeLabel(header, self.body, self.gold);
			label:SetMultiline(true);
			label:SetText(caption .. "   (" .. tostring(counts[section]) .. ")");
			label:SetSize(1, LINE);
			header.label = label;
			header.status, header.text = false, false;
			self.rowCache["H" .. key] = header;
			end
			header.marker:SetBackground(ICONS[self.folded[key] and "closed" or "open"]);
			self:AddRow(header, depth, function()
				self.folded[key] = not self.folded[key];
				self:Rebuild();
			end, self.results, self.resultActions);
		end
		if not (sectioned and self.folded[key]) then
		local itemKey = key .. "@" .. tostring(record.id);
		local item = self.rowCache[itemKey];
		if item == nil then
		item = Turbine.UI.Control();
		item:SetSize(1, LINE);
		item:SetBackColor(Theme.Inset);
		item:SetMouseVisible(true);
		-- A status mark only exists when progress is known: without it every row
		-- would carry a grey circle that says nothing. Entries that are not counted
		-- get no mark at all - a circle would claim they are still open.
		if self.completed and not record.sessionPlay and not record.excluded
			and not record.monsterPlay then
			local mark = makeImage(item, self.completed[record.id] == true and "done" or "todo");
			mark:SetPosition(3, 1);
			item.status = mark;
		else
			item.status = false;
		end
		item.label = false;
		item.marker = false;
		local text = makeLabel(item, self.body, self.trim);
		text:SetMultiline(true);
		-- An entry that cannot be counted says so next to its name: a session play
		-- the game never records, a monster-play entry the creep side fights, or
		-- one the finished alternative rules out. All are dimmed so the eye skips
		-- them when reading the numbers.
		local name = record.displayName or record.name;
		if record.twin and record.g ~= nil then name = name .. "  –  " .. record.g; end
		local levelText = Model.LevelText(record);
		if levelText ~= nil then name = name .. "   · " .. levelText; end
		if self.running and self.running[record.id] ~= nil and not (self.completed and self.completed[record.id]) then
			name = name .. "   (" .. self.strings.inprogress .. ")";
		end
		if record.sessionPlay then
			text:SetForeColor(self.dim);
			name = name .. "   (" .. self.strings.sessionplay .. ")";
		elseif record.monsterPlay then
			text:SetForeColor(self.dim);
			name = name .. "   (" .. self.strings.monsterplay .. ")";
		elseif record.excluded then
			text:SetForeColor(self.dim);
			name = name .. "   (" .. self.strings.alternative .. ")";
		end
		text:SetText(name);
		text:SetSize(1, LINE);
		item.text = text;
		self.rowCache[itemKey] = item;
		end
		if self.record and self.record.id == record.id then
			item:SetBackColor(self.selectedBack);
			self.highlighted = item;
		else
			item:SetBackColor(Theme.Inset);
		end
		self:AddRow(item, sectioned and 1 or 0, function()
			if self.highlighted then self.highlighted:SetBackColor(self.back); end
			item:SetBackColor(self.selectedBack);
			self.highlighted = item;
			self:ShowDetails(record);
		end, self.results, self.resultActions);
		end
	end
end

--- Set the detail text and put the pane back at the top.
--- A scroll bar bound to a label is driven by the label; the client rejects
--- SetValue on it. Unbinding, setting and rebinding resets the offset instead.
function Window:SetDetailText(text)
	self.detailText:SetVerticalScrollBar(nil);
	self.detailText:SetText(text);
	self.detailText:SetVerticalScrollBar(self.detailScroll);
end

function Window:ShowDetails(record, keepObjectives)
	-- Every field gets a real value: leaving a key unset would fall through to the
	-- object's own lookup and could look like a set value.
	if not keepObjectives then self.showObjectives = false; end
	self.record = record or false;
	Tooltip:Clear();
	if record == nil then
		self.detailTitle:SetText(self.strings.choose);
		self.detailStatus:SetVisible(false);
		self:SetDetailText("");
		self.mapSlot:SetVisible(false);
		self.mapCover:SetVisible(false);
		self.mapLabel:SetVisible(false);
		self.mapInfo:SetText("");
		self.command = false;
		self.stepsButton:SetVisible(false);
		self.chainPrev:SetVisible(false);
		self.chainNext:SetVisible(false);
		self.sourceLabel:SetVisible(false);
		self:ShowRewardIcons(nil);
		self:FitDetail(false);
		return;
	end
	self.detailTitle:SetText(record.displayName or record.name);
	self:ShowSource(record);
	self:ShowChain(record);
	if self.completed then
		self.detailStatus:SetVisible(true);
		self.detailStatus:SetDone(self.completed[record.id] == true);
	else
		self.detailStatus:SetVisible(false);
	end
	-- Unbinding, setting and rebinding is how a scrolled label is reset to the top.
	-- SetValue on a bound scroll bar is refused by the client and threw an error.
	local deed = self.kind == "deeds";
	local showSteps = self.showObjectives;
	-- Description, steps and all objectives come from the entry's detail block, which
	-- is imported on first opening (once per block and session).
	Model.Details(record);
	local rewardItems = self:ShowRewardIcons(record);
	local text = Model.Detail(record, self.strings, self.context, {
		completed = self.completed or nil, level = self.level or nil,
		byId = self.root and self.root.byId or nil,
		running = self.running and self.running[record.id] or nil,
		showSteps = showSteps, deed = deed, rewardItems = rewardItems, organized = true });
	if record.detailMissing then text = text .. "\n\n" .. self.strings.detailmissing; end
	self:SetDetailText(text);
	-- Objectives on request, for quests and deeds: a button right under the
	-- description. Once shown, the pane uses its full height again.
	local hasSteps = (record.s ~= nil and #record.s > 0) or (record.sc or 0) > 0;
	self.stepsButton:SetText(self.strings.showsteps);
	self.stepsButton:SetVisible(hasSteps and not showSteps);
	self:FitDetail(hasSteps and not showSteps);
	-- By default MoorMap points at the quest giver, not at the objective.
	local target, which = nil, nil;
	if showSteps or (deed and record.gt == nil) then
		-- A deed has no giver; its first objective places it, as on the map site.
		target, which = (record.t or {})[1], self.strings.targetpos;
	elseif record.gt ~= nil then
		target, which = record.gt, self.strings.giverpos;
	end
	local command = Model.MapCommand(target, record.displayName or record.name);
	if target == nil and showSteps and record.h ~= nil then
		target, which = record.h[1], self.strings.hunting;
		command = Model.MapCommand(target, record.displayName or record.name);
	end
	self.command = command or false;
	if command ~= nil then
		-- A fresh Shortcut object per command: the client ignores SetShortcut with the
		-- same object, so a reused one kept the empty alias and the click did nothing.
		if self.mapCommand ~= command then
			self.mapCommand = command;
			self.mapShortcut = Turbine.UI.Lotro.Shortcut(Turbine.UI.Lotro.ShortcutType.Alias, command);
			self.mapShortcut:SetData(command);
			self.mapSlot:SetShortcut(self.mapShortcut);
		end
		self.mapSlot:SetVisible(true);
		self.mapCover:SetVisible(true);
		self.mapLabel:SetVisible(true);
		self.mapInfo:SetText(which .. ": " .. Model.Coordinate(target));
	else
		self.mapSlot:SetVisible(false);
		self.mapCover:SetVisible(false);
		self.mapLabel:SetVisible(false);
		self.mapInfo:SetText(showSteps and self.strings.nomap or self.strings.nogiver);
	end
end

--- With "button" the text shrinks to its content and the objectives button sits
--- right under the description; otherwise the text gets the whole pane. The
--- scroll bar bound to the text shows only while it overflows, which measures it.
function Window:FitDetail(button)
	local top, max = self.detailTop, self.detailMax;
	if top == nil then return; end
	self.fitButton = button;
	if not button then
		self.detailText:SetHeight(max);
		self.detailScroll:SetHeight(max);
		return;
	end
	-- Measured with the ruler, not with the text label: a label reports no metrics,
	-- and its scroll bar only settles after the client has laid the text out. The
	-- ruler is the same proven mechanism the tree rows use for wrapped names.
	local room = math.max(40, max - 28);
	local height = self:TextHeight(self.detailText:GetText(), math.max(20, self.detailText:GetWidth()), room);
	self.detailText:SetHeight(height);
	self.detailScroll:SetHeight(height);
	self.stepsButton:SetPosition(self.detailLeft, top + height + 6);
end

--- Height a block of text needs in a column of this width, capped. Measured with the
--- hidden ruler label; without a working ruler, 9 px per character is used.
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

--- Whose progress is shown. "date" is the day of the Companion import, if any;
--- "current" says whether this is the logged-in character, the only one whose
--- completions come in live. "missing" says no import file was found: without it
--- the window would show no progress and no reason.
function Window:SetCharacter(name, date, current, count, missing)
	self.characterName = name or false;
	-- Keep the control in place if the index is missing or has only one name.
	-- A disabled switch is clearer than a button disappearing after its click.
	self.characterButton:SetVisible(true);
	self.characterButton:SetEnabled((tonumber(count) or 1) > 1);
	self.characterButton:SetText(self.strings.character);
	local parts = {};
	if not current and name ~= nil then parts[#parts + 1] = string.format(self.strings.viewing, name); end
	if missing and name ~= nil then parts[#parts + 1] = string.format(self.strings.noimport, name); end
	self.characterLabel:SetText(table.concat(parts, " · "));
end

function Window:SetContext(context)
	self.context = context or {};
	self.facetCache = {};
	-- Character, class and race change the display text, so the cache must go.
	self.treeCacheKey = nil;
end
