-- Live completion detection from the game's chat channels.
-- Pure logic plus one chat hook: no storage, no UI. Covered by the headless tests.
--
-- The quest channel prints a completion as a header line and the name on the
-- next line:
--   "Abgeschlossen:" / "Completed:" / "Terminé :"  +  name
-- Depending on the client version both lines arrive either as two chat events or
-- as one message containing a line break, so both forms are handled.
--
-- The advancement channel prints a finished deed as one line in the client's own
-- wording. The three forms below are the game's own texts; the name sits at the
-- end in English, between "die Tat" and "vollbracht" in German and at the end in
-- French:
--   "You have completed the deed <name>"
--   "Ihr habt die Tat <name> vollbracht."
--   "Vous avez accompli la prouesse <name>."
-- Such a line is also accepted on the standard channel: game messages do not
-- always stay in the channel their name suggests.
-- It is resolved against the deed catalogue only. A quest that happens to share
-- the name can therefore never be marked from such a line, and a line that only
-- reports progress marks nothing. Deed completions that arrive as the quest
-- channel's plain "Completed:" header continue to be resolved there.
--
-- A name is only a hint: 639 quest names and 237 deed names in the German catalog
-- belong to more than one entry (race/class variants, repeatable lines). Such a
-- name is never assigned to a guess; the caller is told it was ambiguous. Deeds
-- the catalogue replaced keep their old id out of the deed index: the client
-- prints the current name, and the replaced entry is an alias of it.
MagicQuestLog = MagicQuestLog or {};
local L = {};
MagicQuestLog.Live = L;

-- Matched by pattern, not by catalog language: a client can print English server
-- text on a German client, and the three forms cost nothing.
local HEADER = {
	"^Abgeschlossen%s*:%s*(.*)$",
	"^Completed%s*:%s*(.*)$",
	"^Terminé%s*:%s*(.*)$",
};

local DEED_HEADER = {
	"^You have completed the deed%s*:?%s*(.*)$",
	"^Ihr habt die Tat%s*:?%s*(.*)$",
	"^Vous avez accompli la prouesse%s*:?%s*(.*)$",
};

-- Wrapping quotes the client may put around a name. Each pair is open, close.
-- The game data uses \q for the German quotation mark; the chat shows the mark.
local QUOTES = {
	{ "\"", "\"" },
	{ "'", "'" },
	{ "\226\128\158", "\226\128\156" },   -- „ “
	{ "\226\128\156", "\226\128\157" },   -- “ ”
	{ "\194\171", "\194\187" },           -- « »
	{ "\\q", "\\q" },
};

-- Trim, and fold the narrow no-break space the French client uses before ":".
local function clean(text)
	text = tostring(text or "");
	text = string.gsub(text, "\194\160", " ");   -- UTF-8 no-break space
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"));
end

--- Remove a pair of surrounding quotes, repeatedly, but never a lone quote.
local function unquote(text)
	for _ = 1, 3 do
		local changed = false;
		for _, pair in ipairs(QUOTES) do
			local open, close = pair[1], pair[2];
			if #text > #open + #close
				and string.sub(text, 1, #open) == open
				and string.sub(text, -#close) == close then
				text = clean(string.sub(text, #open + 1, -#close - 1));
				changed = true;
			end
		end
		if not changed then break; end
	end
	return text;
end

--- The part of an advancement line that names a deed, or "" for a header alone.
--- Nil means the line is not about a finished deed.
local function deedLine(text)
	for _, pattern in ipairs(DEED_HEADER) do
		local rest = string.match(text, pattern);
		if rest ~= nil then
			-- German and French place the closing word after the name.
			rest = string.gsub(rest, "%s*vollbracht%.?%s*$", "");
			return clean(rest);
		end
	end
	return nil;
end

--- name -> { ids... } over both catalogs. Rebuilt whenever the catalogs change.
function L.Index(quests, deeds)
	local index = {};
	local function add(records)
		for _, record in ipairs(records or {}) do
			local name = record.name;
			if name ~= nil then
				local list = index[name];
				if list == nil then list = {}; index[name] = list; end
				list[#list + 1] = record.id;
			end
		end
	end
	add(quests);
	add(deeds);
	return index;
end

--- name -> { ids... } over the deed catalog only, without replaced entries.
function L.DeedIndex(deeds)
	local index = {};
	for _, record in ipairs(deeds or {}) do
		if record.name ~= nil and record.replaced_by == nil then
			local list = index[record.name];
			if list == nil then list = {}; index[record.name] = list; end
			list[#list + 1] = record.id;
		end
	end
	return index;
end

--- Parser state. Kept on the object so a header and its name may arrive apart.
function L.New(options)
	options = options or {};
	return {
		index = options.index or {},
		deedIndex = options.deedIndex or {},
		completed = options.completed or {},
		unresolved = options.unresolved or {},
		pending = nil,
		onChange = options.onChange,
		onAmbiguous = options.onAmbiguous,
	};
end

--- Which ids a completed name stands for: exactly one, or none when ambiguous.
function L.Resolve(self, name, index)
	local ids = (index or self.index)[name];
	if ids == nil or #ids ~= 1 then return nil, ids and #ids or 0; end
	return ids[1], 1;
end

function L.Mark(self, id)
	if id == nil or self.completed[id] == true then return false; end
	self.completed[id] = true;
	if self.onChange ~= nil then self.onChange(id); end
	return true;
end

local function remember(self, name, candidates)
	-- Stored as text: the client writes numbers with a decimal comma, which
	-- would make the whole saved file unreadable on the next load.
	self.unresolved[name] = tostring(candidates);
	if self.onAmbiguous ~= nil then self.onAmbiguous(name, candidates); end
end

--- One quest completion by name. Returns the id when it was assigned.
function L.Completion(self, name)
	name = clean(name);
	if name == "" then return nil; end
	local id, candidates = L.Resolve(self, name, self.index);
	if id ~= nil then
		L.Mark(self, id);
		return id;
	end
	-- Never guess between entries that share a name; keep it findable instead.
	if candidates > 1 then remember(self, name, candidates); end
	return nil;
end

--- One deed completion by name, from the advancement channel. The name may be
--- wrapped in quotes or followed by the sentence's period; both are tried before
--- the name counts as unknown.
function L.Deed(self, name)
	name = clean(name);
	if name == "" then return nil; end
	local candidates = { unquote(name), unquote(string.gsub(name, "%.%s*$", "")) };
	local shared, shared_name = 0, nil;
	for _, candidate in ipairs(candidates) do
		if candidate ~= "" then
			local id, count = L.Resolve(self, candidate, self.deedIndex);
			if id ~= nil then
				L.Mark(self, id);
				return id;
			end
			if count > shared then shared, shared_name = count, candidate; end
		end
	end
	if shared > 1 then remember(self, shared_name, shared); end
	return nil;
end

--- Feed one raw chat message, whatever the client delivered as one event.
--- channel is "quest", "advancement" or "standard".
function L.Message(self, text, channel)
	channel = channel or "quest";
	local body = string.gsub(tostring(text or ""), "\r\n", "\n");
	body = string.gsub(body, "\r", "\n");
	for line in string.gmatch(body, "([^\n]*)") do
		local trimmed = clean(line);
		if trimmed ~= "" then
			-- A header only belongs to its own channel; a line from another
			-- channel would otherwise be taken as its name.
			if self.pending ~= nil and self.pendingChannel ~= channel then
				self.pending, self.pendingChannel = nil, nil;
			end
			if self.pending ~= nil then
				local pending = self.pending;
				self.pending, self.pendingChannel = nil, nil;
				if pending == "deed" then L.Deed(self, trimmed); else L.Completion(self, trimmed); end
			else
				-- A deed line is recognised in every channel the plugin listens
				-- to. The wording is unambiguous, and not every client message
				-- stays in the channel the wiki lists for it.
				local rest = deedLine(trimmed);
				if rest ~= nil then
					-- Name on the same line, or the next non-empty line carries it.
					if rest == "" then self.pending, self.pendingChannel = "deed", channel;
					else L.Deed(self, rest); end
				elseif channel == "quest" then
					local header = nil;
					for _, pattern in ipairs(HEADER) do
						header = string.match(trimmed, pattern);
						if header ~= nil then break; end
					end
					if header ~= nil then
						-- Name on the same line, or the next line carries it.
						if header == "" then self.pending, self.pendingChannel = "quest", channel;
						else L.Completion(self, header); end
					end
				end
			end
		end
	end
end

--- Which parser the client channel needs: "quest" for the quest channel,
--- "standard"/"advancement" for lines that can only be a deed. Nil for channels
--- the plugin has nothing to do with.
local function channelOf(chatType)
	if chatType == nil or Turbine.ChatType == nil then return "quest"; end
	if chatType == Turbine.ChatType.Quest then return "quest"; end
	if chatType == Turbine.ChatType.Advancement then return "advancement"; end
	if chatType == Turbine.ChatType.Standard then return "standard"; end
	return nil;
end

--- Hook the chat. Idempotent: reloading the plugin replaces the handler instead of
--- stacking another one, which would mark every completion several times.
function L.Attach(self)
	if Turbine == nil or Turbine.Chat == nil then return false; end
	L.detached = self;
	Turbine.Chat.Received = function(_, args)
		if L.detached ~= self then return; end     -- a newer instance owns the hook
		if args == nil then return; end
		local channel = channelOf(args.ChatType);
		if channel == nil then return; end
		L.Message(self, args.Message, channel);
	end;
	return true;
end

function L.Detach()
	L.detached = nil;
	if Turbine ~= nil and Turbine.Chat ~= nil then Turbine.Chat.Received = nil; end
end
