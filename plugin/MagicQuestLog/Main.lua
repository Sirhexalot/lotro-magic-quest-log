import "Turbine";
import "Turbine.Gameplay";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Perf";
import "MagicQuestLog.Class";
import "MagicQuestLog.Texture";
import "MagicQuestLog.Strings";
import "MagicQuestLog.Settings";
import "MagicQuestLog.Model";
import "MagicQuestLog.Live";
import "MagicQuestLog.Characters";
import "MagicQuestLog.Icon";
import "MagicQuestLog.Window";
import "MagicQuestLog.Map";

MagicQuestLog = MagicQuestLog or {};

--- The catalog language follows the client language. English is the explicit fallback.
local function clientLanguage()
	if Turbine.Shell ~= nil and Turbine.Shell.IsCommand("hilfe") then return "de"; end
	if Turbine.Shell ~= nil and Turbine.Shell.IsCommand("aide") then return "fr"; end
	return "en";
end

local function playerContext()
	local ok, player = pcall(function() return Turbine.Gameplay.LocalPlayer.GetInstance(); end);
	if not ok then player = nil; end
	return MagicQuestLog.Model.Context(player, Turbine.Gameplay.Class, Turbine.Gameplay.Race);
end

--- A present table is the only reliable success signal for import().
--- Small lookups built from the neutral catalogue: item icons and landmarks.
--- Missing files are not an error; the window then shows no icons and no places.
local function loadExtras()
	pcall(function()
		import("MagicQuestLog.Data.ItemIndex");
		import("MagicQuestLog.Data.Landmarks");
		import("MagicQuestLog.Data.Structure");
	end);
	local data = MagicQuestLog.Data or {};
	return data.itemIndex or {}, data.landmarks or {};
end

local function loadCatalog(language)
	local started = MagicQuestLog.Perf.Now();
	pcall(function()
		import("MagicQuestLog.Data.Quests_" .. language);
		import("MagicQuestLog.Data.Deeds_" .. language);
	end);
	local data = MagicQuestLog.Data or {};
	MagicQuestLog.Perf.Record("Katalog-Import " .. language, started);
	return data["quests_" .. language], data["deeds_" .. language];
end

--- Data/Progress.lua from versions before 0.2.0, or nil. Still honoured for its own
--- character so nothing is lost; new progress comes from the map site's import.
--- A file that belongs to another character is ignored: its counts would be wrong.
local function loadProgress(characterName)
	pcall(function() import("MagicQuestLog.Data.Progress"); end);
	local progress = (MagicQuestLog.Data or {}).progress;
	if progress == nil or progress.completed == nil then return nil; end
	if progress.character ~= nil and characterName ~= nil and progress.character ~= characterName then
		return nil;
	end
	return progress.completed;
end

local Characters = MagicQuestLog.Characters;

--- Runtime PluginData.Load results arrive later, not as a return value.
--- Reapply the received data without recursively starting more reads.
Characters.DataLoaded = function(key)
	if MagicQuestLog.window == nil then return; end
	local shown = MagicQuestLog.shown;
	if key ~= "MagicQuestLog_Characters" and key ~= "MagicQuestLog_Import_" .. tostring(shown)
		and key ~= "MagicQuestLog_Live_" .. tostring(shown) then return; end
	Characters.Cached(function()
		local current = MagicQuestLog.context and MagicQuestLog.context.name;
		if key == "MagicQuestLog_Import_" .. tostring(shown) then
			local imported = Characters.LoadImport(shown);
			if (imported and imported.stamp or false) == MagicQuestLog.importStamp then return; end
		end
		if key == "MagicQuestLog_Characters" then
			local names = Characters.List(current);
			if table.concat(names, "|") == table.concat(MagicQuestLog.characters or {}, "|") then return; end
		end
		MagicQuestLog.characters = Characters.List(current);
		if shown ~= nil then MagicQuestLog.ShowCharacter(shown); end
	end);
end;

--- A missing import looks like a broken plugin: no progress and no hint why. Say it
--- once per character and session, in the chat where the plugin's errors go, and
--- name the file the map site would have written. Users without LOTRO Companion see
--- this once and know the counters start at zero by design.
function MagicQuestLog.ReportMissingImport(name)
	local reported = MagicQuestLog.missingReported or {};
	MagicQuestLog.missingReported = reported;
	if reported[name] then return; end;
	reported[name] = true;
	local strings = MagicQuestLog.strings or MagicQuestLog.Strings.en;
	Turbine.Shell.WriteLine("<rgb=#D6B35A>Magic Quest Log: </rgb>"
		.. string.format(strings.noimportpath, name, name));
end

--- Show one character's progress in the window. Any character of this server can be
--- chosen; live completions only ever come in for the one that is logged in.
function MagicQuestLog.ShowCharacter(name)
	local window = MagicQuestLog.window;
	if window == nil then return; end
	local current = MagicQuestLog.context and MagicQuestLog.context.name or nil;
	local live = (name == current) and MagicQuestLog.live or Characters.LoadLive(name, false);
	local legacy = MagicQuestLog.legacy;
	if MagicQuestLog.legacyCharacter ~= name then legacy = nil; end
	local merged, exact, imported = Characters.Progress(name, live, legacy);
	local missing = imported == nil and not Characters.ImportPending(name);
	if missing and name ~= nil then MagicQuestLog.ReportMissingImport(name); end
	MagicQuestLog.shown = name;
	MagicQuestLog.importStamp = imported and imported.stamp or false;
	window:SetCharacter(name, imported and imported.date or nil, name == current,
		#(MagicQuestLog.characters or {}), missing, MagicQuestLog.characters);
	-- Level: live for the logged-in character, from the import for any other.
	local level = imported and imported.level or nil;
	if name == current then
		local ok, value = pcall(function() return Turbine.Gameplay.LocalPlayer.GetInstance():GetLevel(); end);
		if ok and tonumber(value) ~= nil then level = tonumber(value); end
	end
	window:SetProgress(merged, exact, imported and imported.running or nil, level);
end

--- Read the import again: the map site may have written a new one while the game
--- was running. Only a changed file rebuilds the tree.
function MagicQuestLog.Refresh()
	local name = MagicQuestLog.shown;
	if name == nil or MagicQuestLog.window == nil then return; end
	-- Reading the import parses the whole file; once every 30 s is enough to see a
	-- new one from the map site.
	local now = Turbine.Engine.GetGameTime();
	if MagicQuestLog.refreshedAt ~= nil and now - MagicQuestLog.refreshedAt < 30 then return; end
	MagicQuestLog.refreshedAt = now;
	local names = Characters.List(MagicQuestLog.context and MagicQuestLog.context.name);
	local namesChanged = table.concat(names, "|") ~= table.concat(MagicQuestLog.characters or {}, "|");
	MagicQuestLog.characters = names;
	local imported = Characters.LoadImport(name);
	local stamp = imported and imported.stamp or false;
	if namesChanged or stamp ~= MagicQuestLog.importStamp then MagicQuestLog.ShowCharacter(name); end
end

--- Next character in the list, for the switch in the window.
function MagicQuestLog.NextCharacter()
	local names = Characters.List(MagicQuestLog.context and MagicQuestLog.context.name);
	MagicQuestLog.characters = names;
	if #names == 0 then return; end
	local index = 1;
	for position, name in ipairs(names) do
		if name == MagicQuestLog.shown then index = position + 1; end
	end
	if index > #names then index = 1; end
	MagicQuestLog.ShowCharacter(names[index]);
end

function MagicQuestLog.SetVisible(visible)
	local window = MagicQuestLog.window;
	if window == nil then return; end
	window:SetVisible(visible);
end

function MagicQuestLog.Toggle()
	local window = MagicQuestLog.window;
	if window == nil then return; end
	window:SetVisible(not window:IsVisible());
end

--- Everything the plugin holds is let go: the chat callback, the saved settings,
--- the frame handlers, the shell command and the open windows. The client calls
--- this when the plugin's apartment is unloaded (unload or reload); calling it a
--- second time changes nothing.
function MagicQuestLog.Unload()
	if MagicQuestLog.unloaded then return; end;
	MagicQuestLog.unloaded = true;
	local function quiet(action)
		local ok, message = pcall(action);
		if not ok and Turbine.Shell ~= nil then
			Turbine.Shell.WriteLine("<rgb=#FF8080>Magic Quest Log: " .. tostring(message) .. "</rgb>");
		end
	end
	quiet(function()
		if MagicQuestLog.Live ~= nil then MagicQuestLog.Live.Detach(); end
		if MagicQuestLog.Settings ~= nil then MagicQuestLog.Settings.Save(); end
	end);
	-- Frame handlers first: a pending search or level pass would otherwise run
	-- once more after the windows are gone.
	quiet(function()
		local window = MagicQuestLog.window;
		if window == nil then return; end
		window.pendingWork, window.pendingQuery, window.pendingLevel = false, false, false;
		window:SetWantsUpdates(false);
		if window.questFilterWindow ~= nil then window.questFilterWindow:SetVisible(false); end
		local popup = rawget(window, "topicPopupWindow");
		if popup ~= nil then popup:SetVisible(false); end
		local list = rawget(window, "characterListWindow");
		if list ~= nil then list:SetVisible(false); end
		window:SetVisible(false);
	end);
	quiet(function()
		local perf = MagicQuestLog.Perf;
		if perf == nil then return; end
		perf.pending = nil;
		if perf.watcher ~= nil then perf.watcher:SetWantsUpdates(false); end
	end);
	quiet(function()
		if MagicQuestLog.Map ~= nil then MagicQuestLog.Map.Close(); end
	end);
	quiet(function()
		local icon = MagicQuestLog.icon;
		if icon ~= nil then icon:SetVisible(false); end
	end);
	quiet(function()
		if Turbine.Shell == nil or Turbine.Shell.RemoveCommand == nil then return; end
		local command = MagicQuestLog.command;
		MagicQuestLog.command = nil;
		if command == nil then return; end
		local removed = pcall(Turbine.Shell.RemoveCommand, command);
		if not removed then
			pcall(Turbine.Shell.RemoveCommand, "mql");
			pcall(Turbine.Shell.RemoveCommand, "magicquestlog");
		end
	end);
	MagicQuestLog.window, MagicQuestLog.icon, MagicQuestLog.tracker = nil, nil, nil;
end

--- The client fires Unload when the plugin's apartment is unloaded. While this file
--- is still being read, the temporary `plugin` names our plugin: that is the place
--- for the handler. A client without it gets the same handler one frame later
--- through Plugins[...], the form MoorMap and SQDT use.
local function installUnload()
	local handler = function() MagicQuestLog.Unload(); end;
	local done = false;
	pcall(function()
		if plugin == nil then return; end
		plugin.Unload = handler;
		done = plugin.Unload == handler;
	end);
	if done then return; end
	local waiter = nil;
	pcall(function() waiter = Turbine.UI.Control(); end);
	if waiter == nil then return; end
	waiter.Update = function(control)
		control:SetWantsUpdates(false);
		pcall(function()
			if Plugins ~= nil and Plugins["Magic Quest Log"] ~= nil then
				Plugins["Magic Quest Log"].Unload = handler;
			end
		end);
	end;
	waiter:SetWantsUpdates(true);
end

function MagicQuestLog.Load(plugin)
	MagicQuestLog.unloaded = nil;
	Characters.BeginLoad();
	local started = MagicQuestLog.Perf.Now();
	MagicQuestLog.plugin = plugin;
	local language = clientLanguage();
	local quests, deeds = loadCatalog(language);
	if quests == nil then
		language = "en";
		quests, deeds = loadCatalog(language);
	end
	local strings = MagicQuestLog.Strings[language] or MagicQuestLog.Strings.en;
	MagicQuestLog.language = language;
	MagicQuestLog.strings = strings;
	if quests == nil then
		Turbine.Shell.WriteLine("<rgb=#FF8080>Magic Quest Log: " .. strings.catalogerror .. "</rgb>");
		return;
	end
	local settings = MagicQuestLog.Settings.Load();
	local context = playerContext();
	MagicQuestLog.catalogs = { quests = quests, deeds = deeds };
	MagicQuestLog.itemIndex, MagicQuestLog.landmarks = loadExtras();
	MagicQuestLog.window = MagicQuestLog.Window(strings, MagicQuestLog.catalogs);
	MagicQuestLog.window:SetContext(context);
	MagicQuestLog.context = context;
	MagicQuestLog.legacy = loadProgress(context.name);
	MagicQuestLog.legacyCharacter = context.name;
	local live = Characters.LoadLive(context.name, true);
	MagicQuestLog.live = live;
	MagicQuestLog.characters = Characters.List(context.name);
	MagicQuestLog.window.CharacterClicked = function() MagicQuestLog.NextCharacter(); end;
	MagicQuestLog.window.ShowCharacterRequest = function(name) MagicQuestLog.ShowCharacter(name); end;
	MagicQuestLog.window.Shown = function() MagicQuestLog.Refresh(); end;
	MagicQuestLog.ShowCharacter(context.name);
	MagicQuestLog.tracker = MagicQuestLog.Live.New({
		index = MagicQuestLog.Live.Index(quests, deeds),
		deedIndex = MagicQuestLog.Live.DeedIndex(deeds),
		completed = live.completed,
		unresolved = live.unresolved,
		onChange = function(id)
			Characters.SaveLive(live);
			if MagicQuestLog.shown ~= context.name then return; end
			-- Straight into the shown set: no new read of the import from disk.
			local window = MagicQuestLog.window;
			if id ~= nil and window.completed then
				window.completed[id] = true;
				window:SetProgress(window.completed, window.progressExact, window.running or nil, window.level or nil);
			else
				MagicQuestLog.ShowCharacter(context.name);
			end
		end,
		onAmbiguous = function(name, candidates)
			Turbine.Shell.WriteLine("<rgb=#D6B35A>Magic Quest Log: </rgb>" .. name .. " — "
				.. string.format(strings.liveshared, candidates));
		end,
	});
	MagicQuestLog.Live.Attach(MagicQuestLog.tracker);
	MagicQuestLog.icon = MagicQuestLog.Icon(function() MagicQuestLog.Toggle(); end);
	local left = settings.iconLeft or (Turbine.UI.Display:GetWidth() - 44);
	local top = settings.iconTop or 230;
	MagicQuestLog.icon:SetPosition(left, top);
	MagicQuestLog.icon:SetVisible(settings.useIcon ~= false);
	MagicQuestLog.icon.Moved = function(newLeft, newTop)
		local current = MagicQuestLog.Settings.Get();
		current.iconLeft, current.iconTop = newLeft, newTop;
		MagicQuestLog.Settings.Save();
	end;
	MagicQuestLog.Perf.Record("Plugin geladen (gesamt)", started);
	Characters.loading = false;
end

if Turbine.Shell ~= nil and Turbine.Shell.AddCommand ~= nil then
	-- Kept in a global table: a command held only by a local is collected and the
	-- client then answers "unknown command".
	local command = Turbine.ShellCommand();
	MagicQuestLog.command = command;
	command.Execute = function(_, commandName, arguments)
		local text = string.lower(tostring(arguments or ""));
		if text == "zeit" then
			MagicQuestLog.Perf.Toggle();
		elseif string.find(text, "hide") then
			MagicQuestLog.SetVisible(false);
		elseif string.find(text, "show") then
			MagicQuestLog.SetVisible(true);
		else
			MagicQuestLog.Toggle();
		end
	end;
	command.GetShortHelp = function() return MagicQuestLog.strings ~= nil and MagicQuestLog.strings.help or "Magic Quest Log"; end;
	Turbine.Shell.AddCommand("mql;magicquestlog", command);
end

installUnload();
MagicQuestLog.Load(nil);
