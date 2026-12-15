import "Turbine";

-- Only window placement and icon visibility are stored here. Character progress
-- and catalogs are deliberately not part of these settings.
MagicQuestLog = MagicQuestLog or {};
local S = {};
MagicQuestLog.Settings = S;

local KEY = "MagicQuestLogSettings";
local DEFAULTS = { windowVisible = true, useIcon = true, showObjectives = false, filter = "all",
	onlyHits = true, minLevel = "", maxLevel = "",
	questFilters = {
		groupNone = false, groupSmall = false, groupFellowship = false,
		typeNormal = true, typeTask = true, typeInstance = true, typeMission = true,
		typeSkirmish = true, typeFestival = true, typeEpic = true, typeOther = true,
		typeCraft = true, typeClass = true, typeRace = true,
		mDaily = false, mRepeatable = false, mInstance = false, mScaling = false,
	} };

-- Positions are stored as text, never as numbers. The client writes numbers with
-- the locale's decimal separator ("239,000000" on a German client), which is not
-- valid Lua and makes the whole settings file unreadable. Load coerces them back.
local PLACEMENTS = { "windowLeft", "windowTop", "iconLeft", "iconTop" };
-- Placement, the switches, the list filter and whether objectives are shown (off by
-- default, so a quest's solution is not in view right away): the only keys stored.
local KNOWN = { "windowLeft", "windowTop", "iconLeft", "iconTop", "windowVisible", "useIcon",
	"showObjectives", "filter", "onlyHits", "questFilters", "questTopics", "minLevel", "maxLevel",
	"deedFilters" };
-- Level bounds are numbers in memory and whole numbers as text on disk, so the
-- German client's decimal comma cannot break the file.
local LEVELS = { "minLevel", "maxLevel" };
local FILTERS = { all = true, open = true, running = true, done = true, available = true };

local function flagSet(value, key)
	local result = {};
	local source = type(value) == "table" and value[key] or nil;
	if type(source) == "table" then
		for name, enabled in pairs(source) do
			if type(name) == "string" and (enabled == true or enabled == "true") then result[name] = true; end
		end
	end
	return result;
end

function S.Load()
	local stored = nil;
	if Turbine.PluginData ~= nil then
		local ok, data = pcall(Turbine.PluginData.Load, Turbine.DataScope.Account, KEY);
		if ok and type(data) == "table" then stored = data; end
	end
	-- Only known keys are taken over. A damaged file once carried stray numeric
	-- entries; copying everything turned them into part of the settings, and every
	-- later save wrote them again.
	local settings = {};
	for key, value in pairs(DEFAULTS) do
		if key == "questFilters" then
			settings[key] = {};
			for filter, enabled in pairs(value) do settings[key][filter] = enabled; end
		else
			settings[key] = value;
		end
	end
	if stored ~= nil then
		for _, name in ipairs(KNOWN) do
			if name == "questFilters" and type(stored[name]) == "table" then
				for filter in pairs(settings.questFilters) do
					if stored[name][filter] ~= nil then
						settings.questFilters[filter] = stored[name][filter] == true
							or stored[name][filter] == "true";
					end
				end
			elseif stored[name] ~= nil then
				settings[name] = stored[name];
			end
		end
	end
	for _, name in ipairs(PLACEMENTS) do
		if settings[name] ~= nil then settings[name] = tonumber(settings[name]); end
	end
	for _, name in ipairs(LEVELS) do
		settings[name] = tonumber(settings[name]) or nil;
	end
	settings.windowVisible = settings.windowVisible ~= false;
	settings.useIcon = settings.useIcon ~= false;
	settings.showObjectives = settings.showObjectives == true or settings.showObjectives == "true";
	-- On by default: a filter that leaves nothing should not hide that fact behind
	-- a tree full of dimmed branches.
	settings.onlyHits = settings.onlyHits ~= false and settings.onlyHits ~= "false";
	if not FILTERS[tostring(settings.filter)] then settings.filter = "all"; end
	settings.questTopics = flagSet(stored, "questTopics");
	settings.deedFilters = { types = flagSet(stored and stored.deedFilters, "types"),
		classes = flagSet(stored and stored.deedFilters, "classes"),
		rewards = flagSet(stored and stored.deedFilters, "rewards") };
	S.current = settings;
	return settings;
end

function S.Get()
	return S.current or S.Load();
end

--- Whole pixels as text: the client would otherwise write a decimal comma.
function S.Placement(value)
	if value == nil then return nil; end
	local number = tonumber(value);
	if number == nil then return nil; end
	return string.format("%d", math.floor(number + 0.5));
end

function S.Save()
	if Turbine.PluginData == nil or S.current == nil then return; end
	-- Built from known keys only, positions as text: numbers would come back with
	-- the client's decimal comma and make the file unreadable.
	local stored = {};
	for _, name in ipairs(KNOWN) do
		if S.current[name] ~= nil then stored[name] = S.current[name]; end
	end
	for _, name in ipairs(PLACEMENTS) do
		if stored[name] ~= nil then stored[name] = S.Placement(stored[name]); end
	end
	for _, name in ipairs(LEVELS) do
		if stored[name] ~= nil then stored[name] = S.Placement(stored[name]); end
	end
	pcall(Turbine.PluginData.Save, Turbine.DataScope.Account, KEY, stored);
end
