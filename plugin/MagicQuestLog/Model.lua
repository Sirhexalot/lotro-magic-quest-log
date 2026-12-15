-- Pure logic: no Turbine API, no I/O. Covered by the headless test suite.
MagicQuestLog = MagicQuestLog or {};
local M = {};
MagicQuestLog.Model = M;

local FOLDS = {
	a = { "Ä","ä","À","à","Á","á","Â","â","Ã","ã","Å","å" },
	o = { "Ö","ö","Ô","ô","Ó","ó","Ò","ò" },
	u = { "Ü","ü","Û","û","Ù","ù","Ú","ú" },
	e = { "É","é","È","è","Ê","ê","Ë","ë" },
	i = { "Î","î","Ï","ï","Í","í","Ì","ì" },
	c = { "Ç","ç" }, ss = { "ß","ẞ" }, oe = { "Œ","œ" }, ae = { "Æ","æ" }, n = { "Ñ","ñ" },
};

local FOLD_MAP = {};
for replacement, characters in pairs(FOLDS) do
	for _, character in ipairs(characters) do FOLD_MAP[character] = replacement; end
end

--- Case- and accent-insensitive form used for search only. One pass over the
--- UTF-8 sequences instead of one gsub per folded character (the old loop ran
--- more than thirty gsubs on every name and path part).
function M.Normalize(text)
	text = tostring(text or "");
	text = string.gsub(text, "[\128-\255][\128-\191]*", function(character)
		return FOLD_MAP[character];
	end);
	return string.lower(text);
end

--- "@key" is a UI string; anything else is already localized game text.
function M.Caption(name, strings)
	if string.sub(name, 1, 1) ~= "@" then return name; end
	local body = string.sub(name, 2);
	local key, argument = string.match(body, "^(%w+):(.+)$");
	if key == "volume" then return (strings.volume or "Volume") .. " " .. argument; end
	return strings[body] or body;
end

--- Display form of any catalog text: captions resolved, then placeholders from the
--- game text filled in. Some quest and group names carry them literally
--- ("${PLAYERNAME:Runebewahrer[im]|Runebewahrerin[f]}"), and a raw placeholder in a
--- tree row is useless to read.
function M.Display(text, context, strings)
	local shown = M.Resolve(M.Caption(text, strings), context, strings);
	-- Grammar marks the game leaves on some category names ("Stark-Axt[m]").
	return (string.gsub(shown, "%[%l%l?%l?%]", ""));
end

--- Context changes are rare but they do change the display text, so cached text is
--- keyed by them rather than simply kept.
function M.ContextKey(context)
	context = context or {};
	return tostring(context.name) .. "|" .. tostring(context.charclass) .. "|" .. tostring(context.race);
end

--- Sort key: accent/case-insensitive, numbers padded so "Kapitel 2" sorts before
--- "Kapitel 10". Computed once per record and per node, never inside a comparator:
--- a comparator must not do string work, the catalog has 15k+ entries.
function M.SortKey(text)
	return (string.gsub(M.Normalize(text), "%d+", function(number)
		return string.format("%09d", tonumber(number) or 0);
	end));
end

--- Level as shown: "5", or "~" / "~100" when the level follows the character.
function M.LevelText(record)
	local level = record.l;
	if level == nil or level == "" then return nil; end
	if record.ls == 1 then
		local number = tonumber(level);
		if number ~= nil and number > 1 then return "~" .. tostring(number); end
		return "~";
	end
	return tostring(level);
end

--- Can the character take this quest now, as far as the data says? Open, not ruled
--- out, level reached, every required quest finished (v), one of the alternatives
--- finished (vo), and nothing we cannot check (vb). Without progress: unknown, false.
function M.Available(record, completed, level)
	if completed == nil or completed[record.id] == true then return false; end
	if record.sessionPlay or record.excluded or record.vb == 1 then return false; end
	if level ~= nil and tonumber(record.vl) ~= nil and tonumber(record.vl) > level then return false; end
	for _, id in ipairs(record.v or {}) do
		if completed[id] ~= true then return false; end
	end
	if record.vo ~= nil and #record.vo > 0 then
		local any = false;
		for _, id in ipairs(record.vo) do if completed[id] == true then any = true; end end
		if not any then return false; end
	end
	return true;
end

-- Quest filters use stable path keys where possible. Task-board categories are
-- localized in the catalog, so their well-known category key is preferred and
-- the visible label is only a conservative fallback.
local function pathHas(record, key)
	for _, part in ipairs(record.p or {}) do
		if part.k == key then return true; end
	end
	return false;
end

local function pathCategory(record)
	local keys, labels = {}, {};
	for _, part in ipairs(record.p or {}) do
		local key = tostring(part.k or "");
		if string.sub(key, 1, 9) == "category:" then
			keys[#keys + 1] = key;
			labels[#labels + 1] = M.Normalize(part.n);
		end
	end
	return table.concat(keys, "\1"), table.concat(labels, "\1");
end

function M.QuestGroup(record)
	if record.gr == 1 then return "small"; end
	if record.gr == 2 then return "fellowship"; end
	return "none";
end

-- Values offered by the header facet popups. They come from the catalogue's
-- language-neutral structure fields (`tp`, `ty`, `cl`); all occurring values
-- have a localized label in Strings.lua.
M.QuestTopics = { "regional", "epic", "instance", "mission", "event", "class",
	"origin", "craft", "task", "delving", "allegiance", "neighbour", "housing",
	"special", "reputation", "other" };
M.DeedTypes = { "slayer", "explorer", "lore", "class", "reputation", "event", "race", "other" };
M.DeedClasses = { "Burglar", "Captain", "Champion", "Guardian", "Hunter", "Lore-master",
	"Minstrel", "Rune-keeper", "Warden", "Beorning", "Brawler", "Mariner" };

function M.QuestType(record)
	local categoryKeys, labels = pathCategory(record);
	if pathHas(record, "theme:epic") then return "epic"; end
	if pathHas(record, "theme:class") then return "class"; end
	if pathHas(record, "theme:origin") then return "race"; end
	if pathHas(record, "theme:craft") then return "craft"; end
	if pathHas(record, "theme:festivals") then return "festival"; end
	if pathHas(record, "theme:missions") then return "mission"; end
	if pathHas(record, "theme:instances") then
		if string.find(labels, "skirmish", 1, true)
			or string.find(labels, "scharmutzel", 1, true)
			or string.find(labels, "escarmouche", 1, true) then
			return "skirmish";
		end
		return "instance";
	end
	-- 112 is the client category used by the original Task-board catalog.
	if string.find(categoryKeys, "category:112", 1, true)
		or string.find(labels, "task", 1, true)
		or string.find(labels, "aufgabe", 1, true)
		or string.find(labels, "tache", 1, true)
		or string.find(labels, "bulletin", 1, true) then
		return "task";
	end
	return "normal";
end

--- The task board is a property, not a category shortcut: the client labels its
--- board quests "Auftrag", "Task" or "Tâche" in every language and puts them in
--- category 112. Deed kinds such as "Aufgaben" must not match, so the long word
--- form is not used here.
function M.IsTaskBoard(record)
	local categoryKeys = pathCategory(record);
	if string.find(categoryKeys, "category:112", 1, true) ~= nil then return true; end;
	for _, part in ipairs(record.p or {}) do
		local name = M.Normalize(part.n or "");
		if name == "auftrag" or name == "task" or name == "tache" then return true; end;
	end
	return false;
end

function M.QuestFilterMatch(record, filters)
	filters = filters or {};
	-- Group and type depend only on the record's path; classify once per record
	-- instead of re-normalizing every path part on each filter or tree pass.
	local group = rawget(record, "_mqlGroup");
	if group == nil then group = M.QuestGroup(record); record._mqlGroup = group; end
	local kind = rawget(record, "_mqlType");
	if kind == nil then kind = M.QuestType(record); record._mqlType = kind; end
	-- Ticked group boxes mean "only these"; no tick means no narrowing.
	local anyGroup = filters.groupNone == true or filters.groupSmall == true or filters.groupFellowship == true;
	local groupAllowed = not anyGroup
		or (group == "small" and filters.groupSmall == true)
		or (group == "fellowship" and filters.groupFellowship == true)
		or (group == "none" and filters.groupNone == true);
	local typeAllowed = (kind == "normal" and filters.typeNormal)
		or (kind == "task" and filters.typeTask)
		or (kind == "instance" and filters.typeInstance)
		or (kind == "mission" and filters.typeMission)
		or (kind == "skirmish" and filters.typeSkirmish)
		or (kind == "festival" and filters.typeFestival)
		or (kind == "epic" and filters.typeEpic)
		or (kind == "craft" and filters.typeCraft)
		or (kind == "class" and filters.typeClass)
		or (kind == "race" and filters.typeRace)
		or (kind == "other" and filters.typeOther);
	return groupAllowed == true and typeAllowed == true;
end

--- List section of an entry below its area: the names of path parts three and
--- deeper, a part that only repeats the area ("Imlad Morgul: Cirith Ungol") cut
--- to its own name. Returns the name ("" for the area itself) and its kind:
--- "area" for a sub-area, "group" for a quest group.
function M.Section(parts, context, strings)
	local names, kind = {}, "group";
	local above = {};
	for index, part in ipairs(parts or {}) do
		local name = M.Display(part.n, context, strings);
		if index <= 3 then
			above[#above + 1] = name;
		else
			if index == 4 and string.sub(tostring(part.k), 1, 5) == "area:" then kind = "area"; end
			for _, upper in ipairs(above) do
				local prefix = upper .. ":";
				if string.lower(string.sub(name, 1, #prefix)) == string.lower(prefix) then
					name = (string.gsub(string.sub(name, #prefix + 1), "^%s+", ""));
				end
			end
			if name ~= "" and (#names == 0 or string.lower(names[#names]) ~= string.lower(name)) then
				names[#names + 1] = name;
			end
			above[#above + 1] = name;
		end
	end
	return table.concat(names, " > "), kind;
end

--- Middle half of the levels below a node ("Stufe 9-25"), scaling entries left out.
--- Only with at least five levels; a node made mostly of scaling content says "~".
local function levelRange(levels, scaling)
	if scaling >= 5 and scaling >= #levels then return "~"; end
	if #levels < 5 then return nil; end
	table.sort(levels);
	local low = levels[math.floor((#levels - 1) * 0.25) + 1];
	local high = levels[math.ceil((#levels - 1) * 0.75) + 1];
	if low == high then return tostring(low); end
	return tostring(low) .. "-" .. tostring(high);
end

--- Build the visible tree. Search matches the name and the names of the areas it
--- lies in, so "Breeland" finds the area with all its entries.
--- "completed" is an optional set of finished ids; when given, every node also
--- counts how many of its entries are finished, so the tree can show "n/total".
--- Without that set no count is invented: done stays nil.
--- options.filter: "all", "open", "done" or "available"; options.level: the
--- character's level for "available"; options.questFilters: content checkboxes.
-- Order of the first level: the game's regions in the order of the world, then
-- everything unknown, and "Weitere Inhalte" last: in the game you look for a
-- landscape first.
local REGION_RANK = {
	Eriador = 10, Rhovanion = 20, Rohan = 30, Gondor = 40, Mordor = 50,
	Haradwaith = 60, ["Rhûn"] = 70, ["Tales of Yore"] = 80,
};
-- Inside "Weitere Inhalte": epic story, festivals, crafting, instances, missions,
-- then everything without a landscape.
local SECTION_RANK = { story = 10, festivals = 20, craft = 30, instances = 40, missions = 50, other = 90 };

--- Rank of a tree node within its level: a region carries the game's order, a
--- section its fixed place, an epic node the rank set when it was built.
function M.NodeRank(node)
	-- An epic node carries its own rank: volumes, the starting epic, story arcs,
	-- and books in the order the website lists them.
	if node.rank ~= nil then return node.rank; end
	local key = tostring(node.key or "");
	local head, body = string.match(key, "^(%w+):(.*)$");
	if head == "region" then return REGION_RANK[body] or 500; end
	if head == "section" then
		if body == "more" then return 900; end
		return SECTION_RANK[body] or 600;
	end
	if head == "theme" then
		return ({ epic = 100, class = 110, origin = 120, festivals = 130,
			missions = 140, instances = 150, craft = 160, other = 190 })[body] or 600;
	end
	return 0;
end

--- Roman numeral to a number; plain digits pass through.
local function toNumber(text)
	if text == nil then return nil; end
	if string.match(text, "^%d+$") then return tonumber(text); end
	local values = { I = 1, V = 5, X = 10, L = 50, C = 100, D = 500, M = 1000 };
	local total, previous, upper = 0, 0, string.upper(text);
	for index = string.len(upper), 1, -1 do
		local value = values[string.sub(upper, index, index)];
		if value == nil then return nil; end
		if value < previous then total = total - value; else total = total + value; previous = value; end
	end
	return total > 0 and total or nil;
end

--- First number after one of the given words ("Band II", "Buch 9", "Kapitel 2.2").
local function after(words, text)
	local lower = string.lower(text);
	local best, value = nil, nil;
	for _, word in ipairs(words) do
		local start, stop = string.find(lower, word .. "[%s%-:]+", 1);
		if start ~= nil then
			local rest = string.sub(text, stop + 1);
			local number = toNumber(string.match(rest, "^(%d+)") or string.match(rest, "^([IVXLCDMivxlcdm]+)%f[%W]"));
			if number ~= nil and (best == nil or start < best) then best, value = start, number; end
		end
	end
	return value;
end

--- Sort key of a list section: Band I before Band II, Buch 9 before Buch 10, Prolog
--- first and Epilog last. Falls back to the plain text key.
function M.SectionSortKey(section)
	if section == nil or section == "" then return ""; end
	-- Only a volume heads the section; "Buch" is the chapter inside it.
	local box = after({ "band", "volume", "reihe", "teil" }, section) or 500;
	local chapter = after({ "buch", "book", "livre", "kapitel", "chapter", "chapitre" }, section) or 500;
	local lower = string.lower(section);
	if string.find(lower, "prolog", 1, true) then chapter = -1; end
	if string.find(lower, "zwischenspiel", 1, true) then chapter = 9000; end
	if string.find(lower, "epilog", 1, true) or string.find(lower, "nachwort", 1, true) then chapter = 9999; end
	return string.format("%06.1f\1%06.1f\1", box, chapter) .. M.SortKey(section);
end

-- The epic story is read in the order LOTRO Log Book lists it. Its chapter rule
-- is shared with the site's progress view: a prologue stands before the first
-- chapter, chapters count numerically ("Kapitel 2" before "Kapitel 10", "4.2"
-- inside 4), an interlude and the side content (chronicle, expedition, instance,
-- replay, unnumbered) follow the chapters, and an epilogue closes the book. The
-- client mixes the languages inside one catalog ("Chapter" in the German data),
-- so all spellings are read.
local PROLOG_WORDS = { "prolog", "prologue", "vorwort", "foreword", "avant-propos" };
local EPILOG_WORDS = { "epilog", "epilogue", "nachwort", "afterword" };
local INTERLUDE_WORDS = { "zwischenspiel", "interlude" };
local CHAPTER_WORDS = { "kapitel", "chapter", "chapitre" };

--- Text of a name with the non-breaking space the French client uses as one.
local function plain(text)
	return (string.gsub(tostring(text or ""), "\194\160", " "));
end

local function startsWith(text, words)
	for _, word in ipairs(words) do
		if string.sub(text, 1, #word) == word then return true; end
	end
	return false;
end

--- Whole word somewhere in the text ("Band I, Epilog - ...").
local function wordIn(text, words)
	for _, word in ipairs(words) do
		local start = string.find(text, word, 1, true);
		while start ~= nil do
			local before = start > 1 and string.sub(text, start - 1, start - 1) or " ";
			local after_ = string.sub(text, start + #word, start + #word);
			if not string.find(before, "%a") and not string.find(after_, "%a") then return true; end
			start = string.find(text, word, start + 1, true);
		end
	end
	return false;
end

local function trimLead(text)
	local changed = true;
	while changed do
		changed = false;
		for _, mark in ipairs({ " ", "\t", "-", "–", "—", ":" }) do
			if string.sub(text, 1, #mark) == mark then
				text = string.sub(text, #mark + 1);
				changed = true;
			end
		end
	end
	return text;
end

--- "Episch - Band III, Buch 11: …" and "Vor dem Schatten, Buch 1" carry their
--- volume or story in the label as well. The tree already names that level, so
--- only the book is shown, as the website does.
function M.EpicLabel(text, parent)
	text = plain(text);
	for _, word in ipairs({ "Episch", "Epique", "Épique", "Histoire épique", "Epos", "Epic" }) do
		if string.sub(text, 1, #word) == word then
			text = trimLead(string.sub(text, #word + 1));
			break;
		end
	end
	for _, pattern in ipairs({ "^Band%s+([IVXLCDM0-9]+)%s*[,:]%s*(.*)$",
		"^Vol%.%s*([IVXLCDM0-9]+)%s*[,:]%s*(.*)$",
		"^Vol%s+([IVXLCDM0-9]+)%s*[,:]%s*(.*)$",
		"^Volume%s*([IVXLCDM0-9]+)%s*[,:]%s*(.*)$" }) do
		local number, rest = string.match(text, pattern);
		if number ~= nil and rest ~= nil then text = rest; break; end
	end
	local prefix = tostring(parent or "") .. ",";
	if parent ~= nil and string.sub(string.lower(text), 1, #prefix) == string.lower(prefix) then
		text = string.sub(text, #prefix + 1);
	end
	return trimLead(text);
end

--- Order of the books inside one volume or story: prologue, books numerically,
--- interlude, anything else, epilogue.
local function bookRank(name)
	local text = M.Normalize(plain(name));
	if startsWith(text, PROLOG_WORDS) then return 1000; end
	local number = after({ "buch", "book", "livre" }, text);
	if number ~= nil then return 2000 + number; end
	if wordIn(text, INTERLUDE_WORDS) then return 3000; end
	if wordIn(text, EPILOG_WORDS) then return 4000; end
	return 3500;
end

--- Order of the epic tree levels. Children of the theme are the volumes in
--- roman order, then the separate starting epic, then the flat story arcs in
--- the game's category order.
local ARC_ORDER = { ["category:270"] = 1, ["category:346"] = 2, ["category:407"] = 3, ["category:481"] = 4 };

function M.EpicNodeRank(part, name, depth)
	local key = tostring((part or {}).k or "");
	local head, body = string.match(key, "^(%w+):(.*)$");
	if depth == 2 then
		if head == "volume" then return 1000 + (toNumber(body) or 99); end
		if head == "story" then return 2000; end
		return 3000 + (ARC_ORDER[key] or 9);
	end
	if depth == 3 then return bookRank(name); end
	return nil;
end

-- The client sometimes leaves the book label in the row's name ("Buch 9,
-- Vorwort: Das dunkle Ufer"). The website strips it before it decides what a
-- row is (web/epik-kapitel.js: BUCH_PRAEFIX), and so does the plugin: a book
-- label is no chapter marker and must not hide a foreword. "Buch 1 - Kapitel 1"
-- keeps its label, only a label followed by a comma is dropped.
local BOOK_WORDS = { "buch", "book", "livre", "band" };
local function stripBookPrefix(text)
	local lower = string.lower(text);
	for _, word in ipairs(BOOK_WORDS) do
		if string.sub(lower, 1, #word) == word then
			local label = string.match(text, "^%a+%s+[%w%-%.]+,%s*");
			if label ~= nil then return string.sub(text, #label + 1); end
			return text;
		end
	end
	return text;
end

--- Is this row part of a prologue block ("Prolog: …", "Vorwort: …", "Foreword: …",
--- also behind a book label)? The name alone decides, as on the website.
local function isForeword(text)
	local name = M.Normalize(stripBookPrefix(plain(text)));
	return startsWith(name, PROLOG_WORDS) or wordIn(name, { "prolog", "prologue" });
end

--- "Instanz: X" / "Instance: X" — the playable part of a chapter named X.
local INSTANCE_WORDS = { "instanz", "instance" };
local function instanceTitle(text)
	local body = plain(text);
	local lower = string.lower(body);
	for _, word in ipairs(INSTANCE_WORDS) do
		if string.sub(lower, 1, #word) == word then
			local colon = string.find(body, ":", #word + 1, true);
			if colon ~= nil then
				local title = string.match(string.sub(body, colon + 1), "^%s*(.-)%s*$");
				if title ~= "" then return title; end
			end
		end
	end
	return nil;
end

--- Reading order of the rows inside one epic book. Prologue first, chapters
--- numerically, interlude, other side content, epilogue last: side content never
--- splits the chapters.
function M.EpicOrderKey(name)
	local text = M.Normalize(stripBookPrefix(plain(name)));
	if startsWith(text, PROLOG_WORDS) or wordIn(text, { "prolog", "prologue" }) then return "0"; end
	local major, minor;
	for _, word in ipairs(CHAPTER_WORDS) do
		major, minor = string.match(text, word .. "%s+(%d+)%.(%d+)");
		if major ~= nil then break; end
		major = string.match(text, word .. "%s+(%d+)");
		if major ~= nil then minor = nil; break; end
	end
	if major ~= nil then
		return string.format("1%09d.%09d", tonumber(major), tonumber(minor or 0));
	end
	if wordIn(text, INTERLUDE_WORDS) then return "2"; end
	if wordIn(text, EPILOG_WORDS) then return "4"; end
	return "3";
end

--- Reading order of the prologue blocks, per volume and per book.
---
--- LOTRO Log Book keeps a prologue where it belongs and never in one pot for the
--- whole story: the volume's own prologue book stands first in that volume
--- (tools/build_epik.py: ist_prolog, buch_rang, kapitel_rang), and a book's
--- foreword stands before its chapters (web/epik-kapitel.js: VORWORT, rang 0).
--- That structure is the tree's; this only orders the rows inside one block.
---
--- The rows of a block are one story, so the client's own prerequisite edges
--- (v, vo, pq, nq) decide who comes first: a foreword whose prerequisite is in
--- the same block stands behind it. Rows the data does not link keep the
--- catalogue's order, which is the client's own; the alphabet is never used.
---
--- An instance row that carries a foreword's title ("Instanz: Die Gefährten
--- brechen auf" beside "Vorwort: Die Gefährten brechen auf") is that foreword's
--- playable part. It stays a row of its own — a quest log must not hide a quest —
--- and sits directly behind its foreword, so the two read as one chapter with
--- its instance instead of as two unrelated entries. A title that names more
--- than one row stays alone, the same rule the website's instance link uses
--- (tools/build_questmerkmale.py).
function M.EpicChains(records)
	local areas, order = {}, {};
	for _, record in ipairs(records or {}) do
		if record.epic then
			local area = "";
			for _, part in ipairs(record.p or {}) do area = area .. tostring(part.k) .. "\1"; end
			if areas[area] == nil then areas[area] = {}; order[#order + 1] = area; end
			local rows = areas[area];
			rows[#rows + 1] = record;
		end
	end
	for _, area in ipairs(order) do
		local rows = areas[area];
		local byId = {};
		for _, record in ipairs(rows) do byId[record.id] = record; end
		-- Which foreword does an instance row belong to? Only a title that names
		-- exactly one row of this area may claim it.
		local claimed = {};
		for _, record in ipairs(rows) do
			if record.ix == 1 then
				local title = instanceTitle(record.name);
				if title ~= nil then
					local found = nil;
					for _, other in ipairs(rows) do
						if other.ix ~= 1 and other.id ~= record.id
							and string.sub(plain(other.name), -#title) == title then
							if found ~= nil then found = false; break; end
							found = other;
						end
					end
					if found then
						record.epicPartOf = found.id;
						claimed[found.id] = (claimed[found.id] or 0) + 1;
					end
				end
			end
		end
		for _, record in ipairs(rows) do
			if record.epicPartOf ~= nil and claimed[record.epicPartOf] ~= 1 then record.epicPartOf = nil; end
		end
		-- Prerequisite edges, only inside this area: an edge leaves the block
		-- unusable for the order, because its other end is not shown here.
		local previous = {};
		local function link(from, to)
			if from == nil or to == nil or from == to then return; end
			local list = previous[to];
			if list == nil then list = {}; previous[to] = list; end
			list[#list + 1] = from;
		end
		for _, record in ipairs(rows) do
			for _, list in ipairs({ record.v or {}, record.vo or {}, record.pq or {} }) do
				for _, id in ipairs(list) do
					if byId[id] ~= nil then link(id, record.id); end
				end
			end
			if record.nq ~= nil and byId[record.nq] ~= nil then link(record.id, record.nq); end
		end
		-- Longest prerequisite chain that ends in this row; a cycle counts once
		-- and cannot loop.
		local depth, open = {}, {};
		local function rank(id)
			if depth[id] ~= nil then return depth[id]; end
			if open[id] then return 0; end
			open[id] = true;
			local best = 0;
			for _, earlier in ipairs(previous[id] or {}) do
				local value = rank(earlier) + 1;
				if value > best then best = value; end
			end
			open[id] = nil;
			depth[id] = best;
			return best;
		end
		for index, record in ipairs(rows) do
			if isForeword(record.name) then
				record.epicForeword = true;
				record.epicChain = rank(record.id);
				record.epicSeq = index;
			end
		end
		for _, record in ipairs(rows) do
			if record.epicForeword then
				record.epicKey = string.format("0%09d.%09d.%d", record.epicChain, record.epicSeq, 0);
			elseif record.epicPartOf ~= nil then
				local chapter = byId[record.epicPartOf];
				if chapter ~= nil and chapter.epicForeword then
					record.epicPart = true;
					-- Same chain step as the foreword, one place behind it: the pair
					-- stays together even when other rows share its depth.
					record.epicKey = string.format("0%09d.%09d.%d", chapter.epicChain, chapter.epicSeq, 1);
				end
			end
		end
	end
end

-- A chronicle is a reading page of the epic story, not a task: the game marks
-- it complete as soon as it is read, and it can be read again. LOTRO Log Book
-- treats it as side content (epik-kapitel.js: istNebeninhalt, zaehle): it stays
-- visible, but it is no chapter and does not count towards a book's progress.
-- The same rule applies here, so a chronicle never looks like an open task and
-- never pushes a counter.
local CHRONICLE_WORDS = { "chronik", "chronicle", "chronique" };

--- Does this entry's name mark it as a chronicle? "Chronik: …", "Chronicle: …",
--- "Chronique : …", with the numbered prefix the site also allows ("1. Chronik").
function M.IsChronicle(record)
	local text = M.Normalize(plain((record or {}).name or ""));
	text = string.gsub(text, "^%d+%.%s*", "");
	for _, word in ipairs(CHRONICLE_WORDS) do
		if string.sub(text, 1, #word) == word then
			-- The colon is part of the label ("Chronik: Das Haus von Isildur").
			-- A quest title such as "Chronik der Seuche: Flora" keeps the word in
			-- its name and stays an ordinary task.
			if string.find(string.sub(text, #word + 1), "^%s*:") then return true; end
		end
	end
	return false;
end


--- Resolve a persisted old area key through the catalogue's area_aliases.
--- Keys are never split at a colon (zone names may contain one); the table is
--- authoritative and chains are followed.
function M.CanonicalPlaceKey(key, aliases)
	if type(key) ~= "string" or type(aliases) ~= "table" then return key; end
	local seen = 0;
	while aliases[key] ~= nil and seen < 16 do
		key = aliases[key];
		seen = seen + 1;
	end
	return key;
end

M._epicStatic = setmetatable({}, { __mode = "k" });

--- Authoritative epic story model from the catalogue's per-quest `ep` table.
--- The old name/category/precondition heuristics (M.EpicChains) stay only as a
--- fallback for synthetic datasets without `ep`.
function M.EpicStatic(records)
	local cached = records ~= nil and M._epicStatic[records] or nil;
	if cached ~= nil then return cached; end;
	local model = { hasEpic = false, stations = {}, stationList = {}, chains = {}, chainList = {},
		books = {}, byMember = {} };
	for _, record in ipairs(records or {}) do
		local ep = record.ep;
		if type(ep) == "table" then
			model.hasEpic = true;
			local path = record.p or {};
			local chainLabel = path[2] and path[2].n or nil;
			local bookLabel = path[3] and path[3].n or chainLabel;
			local chain = model.chains[ep.c];
			if chain == nil then
				chain = { id = ep.c, order = tonumber(ep.co) or 9999, start = ep.st == true,
					labelPart = chainLabel, books = {}, bookList = {} };
				model.chains[ep.c] = chain;
				model.chainList[#model.chainList + 1] = chain;
			end;
			if chain.labelPart == nil then chain.labelPart = chainLabel; end;
			if ep.st == true then chain.start = true; end;
			local book = chain.books[ep.b];
			if book == nil then
				book = { id = ep.b, order = tonumber(ep.bo) or 0, kind = ep.bk or "other",
					labelPart = bookLabel, stations = {} };
				chain.books[ep.b] = book;
				chain.bookList[#chain.bookList + 1] = book;
				model.books[ep.b] = book;
			end;
			if book.labelPart == nil then book.labelPart = bookLabel; end;
			if ep.r ~= "side" and type(ep.s) == "string" and ep.s ~= "" then
				local station = model.stations[ep.s];
				if station == nil then
					station = { id = ep.s, chain = ep.c, chainOrder = tonumber(ep.co) or chain.order,
						start = ep.st == true, book = ep.b, bookOrder = tonumber(ep.bo) or book.order,
						bookKind = ep.bk or book.kind, chapter = ep.ch, order = tonumber(ep.o) or 0,
						countsProgress = ep.cp ~= false, implies = ep.i or {},
						members = {}, chainInfo = chain, bookInfo = book };
					model.stations[ep.s] = station;
					model.stationList[#model.stationList + 1] = station;
					book.stations[#book.stations + 1] = station;
				end;
				if station.chapter == nil then station.chapter = ep.ch; end;
				station.members[#station.members + 1] = record;
				model.byMember[record.id] = station;
			else
				record.epicSide = true;
			end;
		end;
	end;
	for _, station in ipairs(model.stationList) do
		local best, fallback = nil, nil;
		for _, member in ipairs(station.members) do
			local ep = member.ep or {};
			fallback = fallback or member;
			if ep.r == "chapter" and member.x ~= 1 and member.mp ~= 1 and best == nil then best = member; end;
		end;
		station.primary = best or fallback;
		for _, member in ipairs(station.members) do member.epicStation = station; end;
	end;
	table.sort(model.stationList, function(a, b)
		if a.chainOrder ~= b.chainOrder then return a.chainOrder < b.chainOrder; end;
		if a.order ~= b.order then return a.order < b.order; end;
		return tostring(a.id) < tostring(b.id);
	end);
	table.sort(model.chainList, function(a, b)
		if a.order ~= b.order then return a.order < b.order; end;
		return tostring(a.id) < tostring(b.id);
	end);
	for _, chain in ipairs(model.chainList) do
		table.sort(chain.bookList, function(a, b)
			if a.order ~= b.order then return a.order < b.order; end;
			return tostring(a.id) < tostring(b.id);
		end);
	end;
	if records ~= nil then M._epicStatic[records] = model; end;
	return model;
end

--- Shared progress evaluation for tree, list, filter, details and counters.
--- Raw progress is only read: completed quest ids stay raw, no variant or
--- implied station is ever written back into it.
function M.EpicEvaluate(records, completed, running, aliasDone)
	local model = M.EpicStatic(records);
	model.direct, model.fulfilled, model.implied = {}, {}, {};
	model.directCount, model.fulfilledCount, model.impliedCount = 0, 0, 0;
	for _, station in ipairs(model.stationList) do
		station.direct, station.fulfilled, station.implied, station.anyRunning = nil, nil, nil, nil;
	end;
	if completed == nil then
		for _, record in ipairs(records or {}) do
			if type(record.ep) == "table" then
				record.epicRaw, record.epicDirect, record.epicFulfilled = nil, nil, nil;
				record.epicImplied, record.epicState = nil, nil;
			end;
		end;
		return model;
	end;
	local function rawDone(record)
		return completed[record.id] == true or (aliasDone ~= nil and aliasDone[record.id] == true);
	end;
	for _, station in ipairs(model.stationList) do
		local directHit, anyRunning = false, false;
		for _, member in ipairs(station.members) do
			if rawDone(member) then directHit = true; end;
			if running ~= nil and running[member.id] ~= nil then anyRunning = true; end;
		end;
		if directHit then
			model.direct[station.id] = true;
			model.fulfilled[station.id] = true;
		end;
		station.anyRunning = anyRunning;
	end;
	local changed = true;
	while changed do
		changed = false;
		for stationId in pairs(model.fulfilled) do
			local station = model.stations[stationId];
			if station ~= nil then
				for _, earlier in ipairs(station.implies or {}) do
					if model.fulfilled[earlier] == nil and model.stations[earlier] ~= nil then
						model.fulfilled[earlier] = true;
						changed = true;
					end;
				end;
			end;
		end;
	end;
	for _, station in ipairs(model.stationList) do
		station.direct = model.direct[station.id] == true;
		station.fulfilled = model.fulfilled[station.id] == true;
		station.implied = station.fulfilled and not station.direct;
		if station.direct then model.directCount = model.directCount + 1; end;
		if station.fulfilled then model.fulfilledCount = model.fulfilledCount + 1; end;
		if station.implied then
			model.impliedCount = model.impliedCount + 1;
			model.implied[station.id] = true;
		end;
	end;
	for _, record in ipairs(records or {}) do
		if type(record.ep) == "table" then
			local ep = record.ep;
			local station = model.byMember[record.id];
			local raw = rawDone(record);
			local ran = running ~= nil and running[record.id] ~= nil;
			record.epicRaw = raw;
			if station ~= nil and ep.r ~= "side" then
				record.epicStation = station;
				record.epicDirect = station.direct;
				record.epicFulfilled = station.fulfilled;
				record.epicImplied = station.implied;
				if station.direct then record.epicState = "done";
				elseif station.implied then record.epicState = "implied";
				elseif station.anyRunning or ran then record.epicState = "running";
				else record.epicState = "open"; end;
			else
				record.epicSide = true;
				record.epicDirect, record.epicFulfilled, record.epicImplied = false, false, false;
				if raw then record.epicState = "done";
				elseif ran then record.epicState = "running";
				else record.epicState = "open"; end;
			end;
		end;
	end;
	return model;
end

M._placesDone = setmetatable({}, { __mode = "k" });
M._metaDone = setmetatable({}, { __mode = "k" });

function M.Build(records, query, strings, completed, context, options)
	options = options or {};
	local filter = options.filter or "all";
	local questFilters = options.questFilters;
	local questTopics = options.questTopics;
	local deedFilters = options.deedFilters;
	local facet = options.facet;
	local running = options.running or {};
	local kind = options.kind;
	if kind == nil and records ~= nil and records[1] ~= nil then
		local first = records[1];
		if first.ty ~= nil or first.ml ~= nil or first.dt ~= nil then kind = "deeds"; else kind = "quests"; end
	end
	kind = kind or "quests";
	context = context or {};
	local root = { key = "root", name = "root", children = {}, order = {}, items = {}, total = 0 };
	local navigation = options.navigation;
	-- Capture mode builds one search/facet pass and keeps a list per status, so a
	-- status switch later costs no second pass over the catalog.
	local capture = options.capture == true;
	local low, high = tonumber(options.minLevel), tonumber(options.maxLevel);
	local function freshHits() return { all = 0, open = 0, running = 0, done = 0, available = 0 }; end
	local function freshLists()
		return { all = {}, open = {}, running = {}, done = {}, available = {} };
	end
	local function addHit(node, flags, record)
		local hits = node.hits;
		for key in pairs(flags) do hits[key] = hits[key] + 1; end
		if node.lists ~= nil then
			for key in pairs(flags) do
				local list = node.lists[key];
				list[#list + 1] = record;
			end
		end
	end
	if navigation or capture then root.hits = freshHits(); end
	if capture then root.lists = freshLists(); end
	if completed ~= nil then root.done = 0; end

	-- Place labels and parents come from Data/Structure.lua, generated from the
	-- catalogue's area_tree. The path labels are only a fallback for small test
	-- catalogues without the structure table; every real key is in the table.
	local pathLabels = {};
	for _, record in ipairs(records or {}) do
		for _, part in ipairs(record.p or {}) do
			if part.k ~= nil and part.n ~= nil and pathLabels[part.k] == nil then
				pathLabels[part.k] = part.n;
			end
		end
	end
	local structure = options.structure or (MagicQuestLog.Data and MagicQuestLog.Data.structure) or nil;
	local language = options.language or MagicQuestLog.language or "en";
	local labels = options.labels or (structure and structure.labels and
		(structure.labels[language] or structure.labels.en)) or {};
	local parents = options.parents or (structure and structure.parents) or {};
	local aliases = options.aliases or (structure and structure.aliases) or {};
	local hiddenPlaces = options.hidden or (structure and structure.hidden) or {};
	local placeCache = {};
	local function placeName(key)
		local shown = placeCache[key];
		if shown ~= nil then return shown; end
		local raw = labels[key] or pathLabels[key];
		if raw == nil then
			local _, rest = string.match(tostring(key or ""), "^(%w+):(.*)$");
			raw = rest or tostring(key or "");
		end
		shown = M.Display(raw, context, strings);
		placeCache[key] = shown;
		return shown;
	end

	local key = M.ContextKey(context);
	local recordsTable = records or {};
	local epicModel = M.EpicStatic(recordsTable);
	local function display(record)
		if record.displayKey ~= key then
			record.displayName = M.Display(record.name, context, strings);
			record.searchText = M.Normalize(record.displayName);
			record.giverSearch = record.g and M.Normalize(record.g) or nil;
			local captions = {};
			for _, part in ipairs(record.p or {}) do captions[#captions + 1] = M.Display(part.n, context, strings); end
			for _, field in ipairs({ "rg", "zn", "ar" }) do
				for _, placeKey in ipairs(record[field] or {}) do captions[#captions + 1] = placeName(placeKey); end
			end
			record.pathText = M.Normalize(table.concat(captions, "\1"));
			if type(record.ep) == "table" and epicModel.hasEpic then
				record.sortKey = M.SortKey(record.displayName);
				if record.ep.r == "side" then
					record.section = strings.epicSide or "Side content";
					record.sectionKind = "group";
					record.sectionKey = "9";
				else
					record.section = "";
					record.sectionKind = "group";
					record.sectionKey = string.format("0%09d", tonumber(record.ep.o) or 999999999);
				end;
			elseif record.epic then
				-- List section below the area for epic rows; chapter order is decided
				-- by the website's reading order below, not by an alphabet.
				record.section, record.sectionKind = M.Section(record.p, context, strings);
				record.sectionKey = M.SectionSortKey(record.section);
				-- Fallback reading order for synthetic data without `ep`.
				if record.section == "" then
					record.sectionKey = record.epicKey or M.EpicOrderKey(record.displayName);
				end;
			else
				-- Geographic lists are flat: categories are no list headings either.
				record.section, record.sectionKind = "", "group";
				record.sectionKey = M.SectionSortKey(record.section);
			end;
			record.sortKey = M.SortKey(record.displayName);
			record.displayKey = key;
		end
		return record.displayName;
	end
	-- What a character can still do, not what exists. A session play is never
	-- written to the journal (the game plays someone else), monster play deeds
	-- belong to the creep side and never appear in a character's journal either,
	-- and of two quests that rule each other out only one can be taken. None of
	-- them belongs in a counter.
	-- A finished entry always counts: the game data has a few pairs that a
	-- character has evidently done both of.
	local function attainable(record, finished)
		record.sessionPlay = record.x == 1;
		record.monsterPlay = record.mp == 1;
		record.excluded = false;
		record.excludedBy = false;
		-- A chronicle is informational: finished or not, it is no task and
		-- belongs in no counter, not even as a finished entry.
		if record.chronicle then return false; end
		if finished then return true; end
		if record.sessionPlay then return false; end
		if record.monsterPlay then return false; end
		if completed ~= nil then
			for _, other in ipairs(record.ex or {}) do
				if completed[other] == true then
					record.excluded, record.excludedBy = true, other;
					return false;
				end
			end
		end
		return true;
	end
	local byId = {};
	-- Canonicalization and the derived content flags depend only on the loaded
	-- catalogs and the structure table, never on search or filter state. They
	-- are computed once per dataset instead of on every filter or tree pass.
	local placesDone = records ~= nil and M._placesDone[recordsTable] or nil;
	if records ~= nil and (placesDone == nil or placesDone.aliases ~= aliases
		or placesDone.hidden ~= hiddenPlaces) then
		for _, record in ipairs(recordsTable) do
			-- Canonicalize persisted/legacy area keys through area_aliases and drop
			-- hidden client test/placeholder areas: no hidden node may enter the tree.
			for _, field in ipairs({ "rg", "zn", "ar" }) do
				local values = record[field];
				if type(values) == "table" then
					local resolved, changed = {}, false;
					for _, placeKey in ipairs(values) do
						local canonical = M.CanonicalPlaceKey(placeKey, aliases);
						if canonical ~= placeKey or hiddenPlaces[canonical] == true or hiddenPlaces[placeKey] == true then
							changed = true;
						end
						if hiddenPlaces[canonical] ~= true and hiddenPlaces[placeKey] ~= true then
							resolved[#resolved + 1] = canonical;
						end
					end
					if changed then record[field] = resolved; end
				end
			end
		end
		M._placesDone[recordsTable] = { aliases = aliases, hidden = hiddenPlaces };
	end
	for _, record in ipairs(recordsTable) do
		if not M._metaDone[record] then
			-- One recorded flag, so the filters never have to inspect a translated label.
			record.tb = M.IsTaskBoard(record) or nil;
			record.epic = (pathHas(record, "theme:epic") or record.tp == "epic") or nil;
			record.chronicle = M.IsChronicle(record) or nil;
			M._metaDone[record] = true;
		end
		byId[record.id] = record;
	end
	-- The old name/category/precondition heuristic is only a fallback for
	-- synthetic datasets without schema-3 ep data.
	if records ~= nil and not epicModel.hasEpic and records.epicChains == nil then
		M.EpicChains(records);
		records.epicChains = true;
	end
	-- A removed duplicate points at its replacement. A character's progress
	-- written under the old id still counts for the new entry; the old record
	-- itself leaves the tree, so the list shows the name once.
	local aliasDone = {};
	if completed ~= nil then
		for _, record in ipairs(records or {}) do
			if record.replaced_by ~= nil and completed[record.id] == true then
				aliasDone[record.replaced_by] = true;
			end
		end
	end
	M.EpicEvaluate(recordsTable, completed, running, aliasDone);

	-- One facet (the original API) or several facet groups in one catalog pass
	-- (the dialog needs deed types and classes together; one pass keeps every
	-- toggle to a single lightweight scan).
	local facets = options.facets;
	if facets == nil and facet ~= nil then facets = { facet }; end
	local function inScope(record, f)
		if f == nil or f.scopeKey == nil then return true; end
		local scopeKey = tostring(f.scopeKey);
		local head = string.match(scopeKey, "^(%w+):");
		-- Epic rows live in the epic story branch, never under a geographic
		-- region, zone or area in the tree or list, so a geographic scope must
		-- not count them either.
		if (head == "region" or head == "zone" or head == "area") and record.epic then
			return false;
		end
		if head == "region" then
			for _, regionKey in ipairs(record.rg or {}) do if regionKey == scopeKey then return true; end end
			for _, zoneKey in ipairs(record.zn or {}) do if parents[zoneKey] == scopeKey then return true; end end
			return false;
		elseif head == "zone" then
			for _, zoneKey in ipairs(record.zn or {}) do if zoneKey == scopeKey then return true; end end
			return false;
		elseif head == "area" then
			for _, areaKey in ipairs(record.ar or {}) do if areaKey == scopeKey then return true; end end
			return false;
		elseif scopeKey == "section:other" then
			return not record.epic and #(record.zn or {}) == 0;
		else
			return pathHas(record, scopeKey);
		end
	end

	local function ensureNode(parentNode, nodeKey, name, rank)
		local child = parentNode.children[nodeKey];
		if child == nil then
			child = { key = nodeKey, name = name, sortKey = M.SortKey(name), rank = rank,
				children = {}, order = {}, items = {}, total = 0, levels = {}, scaling = 0 };
			if completed ~= nil then child.done = 0; end
			if navigation or capture then
				child.hits = freshHits();
				child.progress = { total = 0, done = completed and 0 or nil };
				if capture then child.lists = freshLists(); end
			end
			parentNode.children[nodeKey] = child;
			table.insert(parentNode.order, child);
		end
		return child;
	end
	local function addItem(node, record)
		if not node._itemIds then node._itemIds = {}; end
		if node._itemIds[record.id] then return; end
		node._itemIds[record.id] = true;
		node.items[#node.items + 1] = record;
	end
	local function contribute(child, record, shown, counts, finished, eligible, underway, flags, countProgress)
		if countProgress == nil then countProgress = true; end;
		if capture then
			if flags ~= nil then
				if not child._hitIds then child._hitIds = {}; end
				if not child._hitIds[record.id] then
					child._hitIds[record.id] = true;
					addHit(child, flags, record);
				end
			end
			if counts and countProgress then
				if not child._progressIds then child._progressIds = {}; end
				if not child._progressIds[record.id] then
					child._progressIds[record.id] = true;
					child.progress.total = child.progress.total + 1;
					if finished then child.progress.done = child.progress.done + 1; end
				end
			end
		elseif navigation then
			if eligible then
				if not child._hitIds then child._hitIds = {}; end
				if not child._hitIds[record.id] then
					child._hitIds[record.id] = true;
					child.hits.all = child.hits.all + 1;
					if record.chronicle then
						-- found under "all" only
					elseif finished then child.hits.done = child.hits.done + 1;
					elseif underway then child.hits.running = child.hits.running + 1;
					elseif counts then child.hits.open = child.hits.open + 1; end
				end
			end
			if counts and countProgress then
				if not child._progressIds then child._progressIds = {}; end
				if not child._progressIds[record.id] then
					child._progressIds[record.id] = true;
					child.progress.total = child.progress.total + 1;
					if finished then child.progress.done = child.progress.done + 1; end
				end
			end
		end
		if shown and counts and countProgress then
			if not child._totalIds then child._totalIds = {}; end
			if not child._totalIds[record.id] then
				child._totalIds[record.id] = true;
				child.total = child.total + 1;
				if finished then child.done = child.done + 1; end
			end
		end
		if not child._levelIds then child._levelIds = {}; end
		if not child._levelIds[record.id] then
			child._levelIds[record.id] = true;
			if record.ls == 1 then child.scaling = child.scaling + 1;
			elseif tonumber(record.l) ~= nil and tonumber(record.l) > 0 then
				child.levels[#child.levels + 1] = tonumber(record.l);
			end
		end
	end
	local otherKey = "section:other";
	local otherName = kind == "deeds"
		and (strings.otherDeeds or strings.other or "Weitere Taten")
		or (strings.otherQuests or strings.other or "Weitere Aufgaben");

	local needle = M.Normalize(query or "");
	-- Shared matching for the tree and for facet counts, so both apply search,
	-- group/merit filters, topics, deed type/class/reward filters and the level
	-- band in exactly the same order. A facet count skips only its own group.
	local function matchRecord(record, skipTopics, skipTypes, skipClasses, ownOnly)
		local shown = needle == "" or string.find(record.searchText, needle, 1, true) ~= nil
			or string.find(record.pathText, needle, 1, true) ~= nil
			or (record.giverSearch and string.find(record.giverSearch, needle, 1, true) ~= nil);
		if not shown and not ownOnly and needle ~= "" and record.epicStation ~= nil
			and record.epicStation.primary == record then
			for _, member in ipairs(record.epicStation.members) do
				if member ~= record then
					display(member);
					shown = string.find(member.searchText or "", needle, 1, true) ~= nil
						or string.find(member.pathText or "", needle, 1, true) ~= nil
						or (member.giverSearch and string.find(member.giverSearch, needle, 1, true) ~= nil);
					if shown then break; end;
				end;
			end;
		end;
		-- The old half of a duplicate stays in the catalog for progress and
		-- lookup, but never appears a second time in the tree.
		if record.replaced_by ~= nil then shown = false; end
		if shown and questFilters ~= nil then
			shown = M.QuestFilterMatch(record, questFilters);
			-- Merkmale are requirements, not an allowed list: only a ticked box
			-- narrows the list, so an old settings file without them behaves as before.
			if shown and questFilters.mDaily then shown = record.dy == 1; end
			if shown and questFilters.mRepeatable then shown = record.rp == -1; end
			if shown and questFilters.mInstance then shown = record.ix == 1; end
			if shown and questFilters.mScaling then shown = record.ls == 1; end
		end
		if shown and not skipTopics and questTopics ~= nil and next(questTopics) then
			shown = record.tp ~= nil and questTopics[record.tp] == true;
		end
		if shown and deedFilters ~= nil then
			local types, classes, rewards = deedFilters.types or {}, deedFilters.classes or {}, deedFilters.rewards or {};
			if not skipTypes and next(types) then
				shown = record.ty ~= nil and types[record.ty] == true;
			end
			if shown and not skipClasses and next(classes) then
				shown = record.cl ~= nil and classes[record.cl] == true;
			end
			if shown and next(rewards) then
				shown = (rewards.lp == true and (tonumber(record.lp) or 0) > 0) or false;
				for _, reward in ipairs(record.rw or {}) do
					if rewards[reward[1]] or (reward[1] == "c" and rewards.i) then shown = true; break; end
				end
			end
		end
		-- A level band needs a known level; an unknown one cannot satisfy it.
		if shown then
			if low ~= nil or high ~= nil then
				local level = tonumber(record.l);
				if level == nil then shown = false;
				elseif low ~= nil and level < low then shown = false;
				elseif high ~= nil and level > high then shown = false; end
			end
		end
		return shown;
	end

	local themeName = strings.themeEpic or M.Display("@themeEpic", context, strings);
	local chainNameCache, bookNameCache = {}, {};
	local function chainDisplayName(info)
		local name = chainNameCache[info.id];
		if name == nil then
			local caption = info.labelPart ~= nil and M.Display(info.labelPart, context, strings) or tostring(info.id);
			name = M.EpicLabel(caption, themeName);
			chainNameCache[info.id] = name;
		end;
		return name;
	end
	local function bookDisplayName(info, chainLabel)
		local name = bookNameCache[info.id];
		if name == nil then
			local caption = info.labelPart ~= nil and M.Display(info.labelPart, context, strings) or tostring(info.id);
			name = M.EpicLabel(caption, chainLabel);
			bookNameCache[info.id] = name;
		end;
		return name;
	end

	for _, record in ipairs(recordsTable) do
		local name = display(record);
		-- The state is worked out for every record, not only for the ones the
		-- search keeps: a stale flag would otherwise be shown later.
		local rawFinished = completed ~= nil and (completed[record.id] == true or aliasDone[record.id] == true);
		local rawCounts = attainable(record, rawFinished);
		-- The footer and the general catalog counter keep counting raw entries,
		-- unchanged by the station grouping of the epic story branch.
		if rawCounts and record.replaced_by == nil then
			root.catalogTotal = (root.catalogTotal or 0) + 1;
			if rawFinished then root.catalogDone = (root.catalogDone or 0) + 1; end;
		end;
		local underwayRaw = running[record.id] ~= nil and not rawFinished;
		local epicRecord = epicModel.hasEpic and type(record.ep) == "table";
		local stationPrimary = epicRecord and record.epicStation ~= nil and record.ep.r ~= "side";
		local skipDisplay = stationPrimary and record.epicStation.primary ~= record;
		local finished, counts, underway = rawFinished, rawCounts, underwayRaw;
		if completed ~= nil and stationPrimary then
			finished = record.epicFulfilled == true;
			if finished then
				counts = true;
				record.excluded, record.excludedBy = false, false;
			else
				counts = rawCounts;
			end;
			underway = not finished and (record.epicState == "running");
		end;
		-- General (non-epic) totals keep the raw record count for filter "all".
		if facets == nil and filter == "all" and not options.countOnly then
			local rawShown = matchRecord(record, false, false, false, true);
			if rawShown and rawCounts then
				root.total = root.total + 1;
				if rawFinished then root.done = root.done + 1; end;
			end;
		end;
		if not skipDisplay then
		if facets ~= nil then
			for _, f in ipairs(facets) do
				local shown = matchRecord(record, f.skip == "topics", f.skip == "types", f.skip == "classes");
				local inList = shown;
				if inList and filter ~= "all" then
					if record.chronicle then inList = false;
					elseif filter == "done" then inList = finished;
					elseif filter == "running" then inList = underway;
					elseif filter == "open" then inList = not finished and not underway;
					elseif filter == "available" then
						inList = not finished and not underway and counts and completed ~= nil
							and M.Available(record, completed, options.level);
					else inList = false; end
				end
				local target = f.counts or {};
				if inList and inScope(record, f) then
					local value = record[f.field or ""];
					if type(value) == "string" and value ~= "" then
						target[value] = (target[value] or 0) + 1;
					end
				end
			end
		else
			local shown = matchRecord(record, false, false, false);
			local eligible = shown;
			local flags = nil;
			if capture and eligible then
				flags = { all = true };
				-- Side content: findable under "all", never under a status.
				if not record.chronicle then
					if finished then
						flags.done = true;
					elseif underway then
						flags.running = true;
					else
						flags.open = true;
						-- "Requirements met" is the expensive predicate over prerequisite
						-- lists. It is only needed when that filter is on; every other
						-- pass skips it instead of computing it for all 15k entries.
						if counts and options.available == true
							and M.Available(record, completed, options.level) then
							flags.available = true;
						end
					end
				end
				addHit(root, flags, record);
			elseif navigation and eligible then
				root.hits.all = root.hits.all + 1;
				if record.chronicle then
					-- found under "all" only
				elseif finished then root.hits.done = root.hits.done + 1;
				elseif underway then root.hits.running = root.hits.running + 1;
				elseif counts then root.hits.open = root.hits.open + 1; end
			end
			-- With capture the status is applied by the window from the stored lists,
			-- so one pass serves every status button.
			if not capture and shown and filter ~= "all" then
				if record.chronicle then shown = false;
				elseif filter == "done" then shown = finished;
				elseif filter == "open" then shown = counts and not finished and not underway;
				elseif filter == "running" then shown = underway;
				elseif filter == "available" and completed ~= nil then
					shown = M.Available(record, completed, options.level);
				elseif filter == "available" then shown = false; end
			end
			if options.countOnly then
				if shown then root.total = root.total + 1; end
			elseif shown or (navigation and record.replaced_by == nil) then
			if filter ~= "all" and shown and counts then
				root.total = root.total + 1;
				if finished then root.done = root.done + 1; end;
			end
			local attached = false;
			local parts = record.p or {};
			local countProgress = true;
			if epicRecord then
				if record.epicSide then countProgress = false;
				elseif record.epicStation ~= nil then countProgress = record.epicStation.countsProgress == true;
				end;
			end;
			if record.epic then
				if epicRecord then
					local ep = record.ep;
					local themeNode = ensureNode(root, "theme:epic", themeName, nil);
					local chainInfo = epicModel.chains[ep.c];
					local chainLabel = chainInfo ~= nil and chainDisplayName(chainInfo) or tostring(ep.c);
					local chainNode = ensureNode(themeNode, "epicchain:" .. tostring(ep.c), chainLabel,
						chainInfo ~= nil and chainInfo.order or 9999);
					contribute(themeNode, record, shown, counts, finished, eligible, underway, flags, countProgress);
					contribute(chainNode, record, shown, counts, finished, eligible, underway, flags, countProgress);
					local target = chainNode;
					local bookInfo = chainInfo ~= nil and chainInfo.books[ep.b] or epicModel.books[ep.b];
					if bookInfo ~= nil and bookInfo.kind ~= "arc" then
						local bookNode = ensureNode(chainNode, "epicbook:" .. tostring(ep.b),
							bookDisplayName(bookInfo, chainLabel), bookInfo.order or 0);
						contribute(bookNode, record, shown, counts, finished, eligible, underway, flags, countProgress);
						target = bookNode;
					end;
					if shown then addItem(target, record); end;
					attached = true;
				else
					local node = root;
					local depth = 0;
					for _, part in ipairs(parts) do
						depth = depth + 1;
						if depth > 3 then break; end
						local child = node.children[part.k];
						if child == nil then
							local caption = M.Display(part.n, context, strings);
							local rank = nil;
							if depth > 1 then
								caption = M.EpicLabel(caption, node.name);
								rank = M.EpicNodeRank(part, caption, depth);
							end
							child = ensureNode(node, part.k, caption, rank);
						end
						contribute(child, record, shown, counts, finished, eligible, underway, flags, true);
						node = child;
					end
					if depth > 0 then
						if shown then addItem(node, record); end
						attached = true;
					end
				end
			else
				local zones = record.zn or {};
				local areas = record.ar or {};
				if #zones > 0 then
					for _, zoneKey in ipairs(zones) do
						local regionKey = parents[zoneKey];
						if regionKey == nil then
							local regionKeys = record.rg or {};
							if #regionKeys == 1 then regionKey = regionKeys[1]; end
						end
						if regionKey ~= nil then
							local regionNode = ensureNode(root, regionKey, placeName(regionKey), nil);
							contribute(regionNode, record, shown, counts, finished, eligible, underway, flags, true);
							local zoneNode = ensureNode(regionNode, zoneKey, placeName(zoneKey), nil);
							contribute(zoneNode, record, shown, counts, finished, eligible, underway, flags, true);
							-- Parent from Structure/area_tree is authoritative; the prefix
							-- is only a fallback for small synthetic catalogues without a
							-- Structure index. Keys are never split at a colon: a zone
							-- name may itself contain one ("Tales of Yore: Azanulbizar").
							local zoneBody = string.sub(zoneKey, 6);
							local prefix = "area:" .. zoneBody .. ":";
							local matched = {};
							for _, areaKey in ipairs(areas) do
								local parent = parents[areaKey];
								local inZone;
								if parent ~= nil then
									inZone = parent == zoneKey;
								else
									inZone = string.sub(areaKey, 1, #prefix) == prefix;
								end
								if inZone then matched[#matched + 1] = areaKey; end
							end
							if #matched > 0 then
								for _, areaKey in ipairs(matched) do
									local areaNode = ensureNode(zoneNode, areaKey, placeName(areaKey), nil);
									contribute(areaNode, record, shown, counts, finished, eligible, underway, flags, true);
									if shown then addItem(areaNode, record); end
								end
							elseif shown then
								addItem(zoneNode, record);
							end
							attached = true;
						end
					end
				end
			end
			if not attached then
				local otherNode = ensureNode(root, otherKey, otherName, 900);
				contribute(otherNode, record, shown, counts, finished, eligible, underway, flags, true);
				if shown then addItem(otherNode, record); end
			end
			end
		end
		end
	end
	if options.countOnly then return root.total; end
	if facets ~= nil then
		root.facetCounts = (facets[1] and facets[1].counts) or {};
		return root;
	end
	-- Name the alternative that blocks an entry. It may itself be filtered out by
	-- the search, so the record is looked up in the whole catalog.
	for _, record in ipairs(records or {}) do
		if record.excluded then
			local other = byId[record.excludedBy];
			record.excludedByName = other ~= nil and display(other) or record.excludedBy;
		end
	end
	-- Names that occur more than once in one list get their quest giver beside them.
	-- Items are ordered by section: the area itself first, then sub-areas, then
	-- quest groups, each alphabetically, and by name inside a section.
	local function sort(node)
		table.sort(node.order, function(a, b)
			local ra, rb = M.NodeRank(a), M.NodeRank(b);
			if ra ~= rb then return ra < rb; end
			return a.sortKey < b.sortKey;
		end);
		local function rank(record)
			if record.section == "" then return 0; end
			return record.sectionKind == "area" and 1 or 2;
		end
		table.sort(node.items, function(a, b)
			local ra, rb = rank(a), rank(b);
			if ra ~= rb then return ra < rb; end
			if a.sectionKey ~= b.sectionKey then return a.sectionKey < b.sectionKey; end
			return a.sortKey < b.sortKey;
		end);
		local seen = {};
		for _, record in ipairs(node.items) do seen[record.displayName] = (seen[record.displayName] or 0) + 1; end
		for _, record in ipairs(node.items) do record.twin = seen[record.displayName] > 1; end
		if node.levels ~= nil then
			node.range = levelRange(node.levels, node.scaling);
			node.levels = nil;
		end
		for _, child in ipairs(node.order) do sort(child); end
	end
	sort(root);
	root.byId = byId;
	return root;
end

--- Description, steps and every objective of one entry. They live in a detail block
--- imported the first time the entry is opened; a block is imported once per session.
--- A missing block is reported, never passed off as empty content.
function M.Details(record)
	if record == nil or record.detailLoaded then return record; end
	if record.blk == nil then record.detailLoaded = true; return record; end
	local language = MagicQuestLog.language or "en";
	local cache = MagicQuestLog.detailBlocks;
	if cache == nil then cache = {}; MagicQuestLog.detailBlocks = cache; end
	local key = language .. "_" .. tostring(record.blk);
	local block = cache[key];
	if block == nil then
		local moduleName = "MagicQuestLog.Data.QuestDetails_" .. language .. "_" .. tostring(record.blk);
		local started = MagicQuestLog.Perf ~= nil and MagicQuestLog.Perf.Now() or 0;
		pcall(function() import(moduleName); end);
		block = (MagicQuestLog.Data or {})["questDetails_" .. language .. "_" .. tostring(record.blk)];
		if MagicQuestLog.Perf ~= nil then
			MagicQuestLog.Perf.Record("Detailblock " .. tostring(record.blk), started);
		end
		cache[key] = type(block) == "table" and block or false;
		block = cache[key];
	end
	local entry = block and block[record.id];
	if type(entry) == "table" then
		record.d = entry.d;
		record.s = entry.s;
		if entry.t ~= nil then record.t = entry.t; end
		if entry.rw ~= nil then record.rw = entry.rw; end
	else
		record.detailMissing = true;
	end
	record.detailLoaded = true;
	return record;
end

--- Counter text for a tree node: "n/total" with progress, "total" without.
function M.Counter(node)
	if node.done == nil then return tostring(node.total); end
	return tostring(node.done) .. "/" .. tostring(node.total);
end

--- Human-readable game coordinate, e.g. "75.64S, 24.61W".
function M.Coordinate(target)
	if target == nil or target.lat == nil or target.lon == nil then return ""; end
	return string.format("%.2f%s, %.2f%s", math.abs(target.lat), target.lat < 0 and "S" or "N",
		math.abs(target.lon), target.lon < 0 and "W" or "E");
end

--- Which character properties the plugin may use. The public API has no sex getter,
--- so gender-dependent wording is never inferred from a name.
function M.Context(player, classEnum, raceEnum)
	local context = {};
	if player == nil then return context; end
	local function take(method)
		local ok, value = pcall(function() return player[method](player); end);
		if ok then return value; end
		return nil;
	end
	local name = take("GetName");
	if type(name) == "string" and name ~= "" then context.name = name; end
	local classValue, raceValue = take("GetClass"), take("GetRace");
	local classes = { Burglar="Schurke", Captain="Hauptmann", Champion="Waffenmeister", Guardian="Wächter",
		Hunter="Jäger", LoreMaster="Kundiger", Minstrel="Barde", RuneKeeper="Runenbewahrer", Warden="Hüter",
		Beorning="Beorninger", Brawler="Schläger", Mariner="Seefahrer" };
	local races = { Hobbit="Hobbit", Man="Mensch", Elf="Elb", Dwarf="Zwerg", HighElf="Hochelb",
		StoutAxe="Robustaxt-Zwerg", Beorning="Beorninger", RiverHobbit="Flusshobbit" };
	for key, label in pairs(classes) do
		if classEnum ~= nil and classEnum[key] ~= nil and classEnum[key] == classValue then context.charclass = label; end
	end
	for key, label in pairs(races) do
		if raceEnum ~= nil and raceEnum[key] ~= nil and raceEnum[key] == raceValue then context.race = label; end
	end
	return context;
end

--- LOTRO marks up some game text: "<rgb=#FF0000>…</rgb>", "<b>", "<u>". A label
--- cannot render that, so the tags are removed and the words stay. Only these tags
--- are touched: the data also contains single stray "<" inside real words
--- ("<Armund sighs"), and removing those would lose text.
local MARKUP = {
	"<%s*/?%s*rgb[^>]*>",   -- colour tag, with or without value, opening or closing
	"<%s*/?%s*[bui]%s*>",   -- bold, underline, italics
	"</%s*[a-zA-Z]+%s*>",   -- a stray closing tag; the text carries "</sit>"
};

function M.CleanMarkup(text)
	text = tostring(text or "");
	for _, pattern in ipairs(MARKUP) do text = string.gsub(text, pattern, ""); end
	return text;
end

--- Replace game text placeholders. Current counters are never invented.
function M.Resolve(text, context, strings, total)
	text = M.CleanMarkup(text);
	text = string.gsub(text, "\\n", "\n");
	text = string.gsub(text, "\\q", "\"");
	local needsCounter = false;
	text = string.gsub(text, "%(%s*%${NUMBER}%s*/%s*%${TOTAL}%s*%)", function()
		needsCounter = true;
		if total ~= nil then return "(" .. strings.needed .. ": " .. tostring(total) .. ")"; end
		return "(" .. strings.counter .. ")";
	end);
	local function replace(token)
		local key, choices = string.match(token, "^([%w_]+):(.*)$");
		if choices ~= nil then
			local alternatives, seen = {}, {};
			for choice in string.gmatch(choices, "[^|]+") do
				local clean = (string.gsub(choice, "%[[^%]]*%]", ""));
				clean = (string.gsub(string.gsub(clean, "^%s+", ""), "%s+$", ""));
				if clean ~= "" and not seen[clean] then alternatives[#alternatives + 1] = clean; seen[clean] = true; end
			end
			return table.concat(alternatives, " / ");
		end
		if token == "PLAYER" or token == "PLAYERNAME" then return context.name or strings.you; end
		if token == "CLASS" then return context.charclass or strings.charclass; end
		if token == "RACE" then return context.race or strings.race; end
		if token == "TOTAL" then
			if total ~= nil then return tostring(total); end
			needsCounter = true;
			return strings.counter;
		end
		if token == "NUMBER" then needsCounter = true; return strings.counter; end
		return strings.value;
	end
	for _ = 1, 4 do
		-- The replacement result must be kept: discarding it left every
		-- placeholder to the fallback below, which turns them all into "[value]".
		local count;
		text, count = string.gsub(text, "%${([^{}]+)}", replace);
		if count == 0 then break; end
	end
	if string.find(text, "${", 1, true) ~= nil then
		text = string.gsub(text, "%${[^}\n]*}?", strings.value);
	end
	return text, needsCounter;
end

local function localizedName(map, key, context, strings)
	if map == nil or key == nil then return nil; end
	local value = map[key];
	if value == nil or value == "" then return nil; end
	return M.Display(value, context or {}, strings);
end

local function classText(record, context, strings)
	local names = {};
	local function add(key)
		if type(key) ~= "string" or key == "" then return; end
		names[#names + 1] = localizedName(strings.classNames, key, context, strings) or key;
	end
	if type(record.cl) == "table" then
		for _, key in ipairs(record.cl) do add(key); end
	elseif type(record.cl) == "string" then
		add(record.cl);
	end
	if #names == 0 then return nil; end
	return table.concat(names, ", ");
end

--- Everything the detail pane needs for one record, as fields instead of one
--- text block. A value the data does not carry stays nil; nothing is invented.
--- opts: completed, level, byId, running, showSteps.
function M.Parts(record, strings, context, opts)
	opts = opts or {};
	local completed = opts.completed;
	local facts = {};
	if tonumber(record.lp) then facts[#facts + 1] = string.format(strings.lp, tonumber(record.lp)); end
	if record.dy == 1 then facts[#facts + 1] = strings.daily; end
	if record.rp == -1 then facts[#facts + 1] = strings.repeatable;
	elseif tonumber(record.rp) and tonumber(record.rp) > 1 then facts[#facts + 1] = string.format(strings.upto, tonumber(record.rp)); end
	if record.gr == 2 then facts[#facts + 1] = strings.fellowship;
	elseif record.gr == 1 then facts[#facts + 1] = strings.smallfellowship; end
	if record.ix == 1 then facts[#facts + 1] = strings.instance; end
	if tonumber(record.tl) then
		local seconds = tonumber(record.tl);
		facts[#facts + 1] = string.format(strings.timelimit, seconds >= 120 and (tostring(math.floor(seconds / 60 + 0.5)) .. " min") or (tostring(seconds) .. " s"));
	end
	local notes = {};
	if record.sessionPlay then notes[#notes + 1] = strings.sessionnote; end
	if record.chronicle or M.IsChronicle(record) then notes[#notes + 1] = strings.chroniclenote; end
	if record.monsterPlay then notes[#notes + 1] = strings.monsternote; end
	if record.epicSide and strings.epicSideNote ~= nil then notes[#notes + 1] = strings.epicSideNote; end
	local epicGroup = nil;
	local station = record.epicStation;
	if station ~= nil and (#station.members > 1 or station.countsProgress == false) then
		local lines = {};
		for _, member in ipairs(station.members) do
			local role = member.ep ~= nil and member.ep.r or "chapter";
			local label;
			if role == "instance" then label = strings.epicInstance or "Instance";
			elseif member == station.primary then label = strings.epicChapter or "Chapter";
			else label = strings.epicVariant or "Variant"; end;
			local shownName = member.displayName or M.Display(member.name, context or {}, strings);
			local line = label .. ": " .. shownName;
			if member.epicRaw == true then line = line .. "  (" .. (strings.reqdone or "done") .. ")"; end;
			lines[#lines + 1] = line;
		end;
		epicGroup = { lines = lines,
			note = station.countsProgress == false and strings.epicPrologueNote or nil };
	end;
	if record.excluded then
		-- Resolve returns two values; the second would become the next table slot.
		notes[#notes + 1] = M.Resolve(string.format(strings.alternativenote,
			tostring(record.excludedByName or record.excludedBy or "")), context, strings);
	end
	local function state(id)
		if completed == nil then return ""; end
		return "  (" .. (completed[id] == true and strings.reqdone or strings.reqopen) .. ")";
	end
	local function nameOf(id)
		local other = (opts.byId or {})[id];
		if other == nil then return id; end
		return other.displayName or M.Display(other.name, context, strings);
	end
	local requirements = {};
	if tonumber(record.vl) ~= nil then
		local line = string.format(strings.reqlevel, tostring(record.vl));
		if opts.level ~= nil then
			line = line .. "  (" .. (opts.level >= tonumber(record.vl) and strings.reqdone or strings.reqopen) .. ")";
		end
		requirements[#requirements + 1] = line;
	end
	-- Requirements outside the catalogue say nothing useful and are left out.
	local known = opts.byId or {};
	for _, id in ipairs(record.v or {}) do
		if known[id] ~= nil then requirements[#requirements + 1] = nameOf(id) .. state(id); end
	end
	local alternatives = {};
	for _, id in ipairs(record.vo or {}) do
		if known[id] ~= nil then alternatives[#alternatives + 1] = nameOf(id) .. state(id); end
	end
	if #alternatives > 0 then
		requirements[#requirements + 1] = strings.reqoneof;
		for _, line in ipairs(alternatives) do requirements[#requirements + 1] = line; end
	end
	if record.vb == 1 then requirements[#requirements + 1] = strings.reqother; end
	local chain = {};
	for _, id in ipairs(record.pq or {}) do chain[#chain + 1] = strings.before .. ": " .. nameOf(id) .. state(id); end
	if record.nq ~= nil then chain[#chain + 1] = strings.after .. ": " .. nameOf(record.nq) .. state(record.nq); end
	local description = M.Resolve(record.d, context, strings);
	if (string.gsub(description, "%s", "")) == "" then description = nil; end
	local where = {};
	if record.g ~= nil and record.g ~= "" then where.giver = record.g; end
	local path = record.p or {};
	local area = path[2] or path[1];
	if area ~= nil then where.area = M.Display(area.n, context, strings); end
	local rewards = {};
	for _, entry in ipairs(record.rw or {}) do
		local kind = entry[1];
		local item = { kind = kind, name = M.Resolve(entry[2], context, strings), ref = entry };
		if kind == "i" or kind == "c" then
			item.id = entry[#entry];
			item.count = tonumber(entry[5]);
			item.choice = kind == "c";
		end
		rewards[#rewards + 1] = item;
	end
	local steps = nil;
	if opts.showSteps then
		steps = {};
		local running = opts.running;
		for _, step in ipairs(record.s or {}) do
			local block = { number = step.i, lines = {}, goals = {} };
			for _, line in ipairs(step.n or {}) do block.lines[#block.lines + 1] = M.Resolve(line, context, strings); end
			for _, goal in ipairs(step.g or {}) do
				local text = M.Resolve(goal.t, context, strings, goal.c);
				-- Counter from the Companion import, matched by objective and
				-- condition number; never by text, never invented.
				local row = running ~= nil and goal.k ~= nil and running[tostring(step.i) .. ":" .. tostring(goal.k)] or nil;
				local done, counter = false, nil;
				if row ~= nil then
					if row.done then done = true;
					elseif row.count ~= nil and tonumber(goal.c) ~= nil and tonumber(goal.c) > 1 then
						counter = string.format("%d/%d", math.min(row.count, tonumber(goal.c)), tonumber(goal.c));
					end
				end
				block.goals[#block.goals + 1] = { text = text, done = done, counter = counter };
			end
			steps[#steps + 1] = block;
		end
	end
	local deedTab = tonumber(record.dt);
	local deedGroup = tonumber(record.dg);
	local deedTabText = nil;
	if deedTab ~= nil and strings.deedTabs ~= nil and strings.deedTabs[deedTab] ~= nil then
		deedTabText = M.Display(strings.deedTabs[deedTab], context or {}, strings);
	end
	local deedGroupText = nil;
	if deedGroup ~= nil and strings.deedGroups ~= nil and strings.deedGroups[deedGroup] ~= nil then
		deedGroupText = M.Display(strings.deedGroups[deedGroup], context or {}, strings);
	end
	local deedTypeText = localizedName(strings.deedTypeNames, record.ty, context, strings);
	local topicText = localizedName(strings.topicNames, record.tp, context, strings);
	local originText = localizedName(strings.originNames, record["or"], context, strings);
	local eventText = localizedName(strings.eventNames, record.ev, context, strings);
	return {
		level = M.LevelText(record);
		minLevel = tonumber(record.ml);
		deedType = record.ty;
		deedTypeText = deedTypeText;
		topic = record.tp;
		topicText = topicText;
		classText = classText(record, context, strings);
		origin = record["or"];
		originText = originText;
		event = record.ev;
		eventText = eventText;
		deedTab = deedTab;
		deedTabText = deedTabText;
		deedGroup = deedGroup;
		deedGroupText = deedGroupText;
		facts = table.concat(facts, "  ·  ");
		notes = notes;
		epic = epicGroup;
		epicState = record.epicState;
		requirements = requirements;
		chain = chain;
		description = description;
		where = where;
		rewards = rewards;
		steps = steps;
		hunting = (record.h ~= nil and #record.h > 0) and #record.h or nil;
	};
end

--- The same detail as one text block, kept for callers that render text.
--- opts: completed, level, byId, running, showSteps, organized, rewardItems.
function M.Detail(record, strings, context, opts)
	opts = opts or {};
	local p = M.Parts(record, strings, context, opts);
	local parts = {};
	local head = {};
	if p.level ~= nil then
		head[#head + 1] = strings.level .. " " .. p.level .. (record.ls == 1 and (" (" .. strings.scaling .. ")") or "");
	end
	if p.minLevel ~= nil then
		head[#head + 1] = strings.minlevel .. " " .. tostring(p.minLevel);
	end
	if not opts.organized and p.where.giver ~= nil then
		head[#head + 1] = string.format(strings.from, p.where.giver);
	end
	if #head > 0 then parts[#parts + 1] = table.concat(head, "  ·  "); end
	if p.facts ~= "" then parts[#parts + 1] = p.facts; end
	for _, note in ipairs(p.notes) do parts[#parts + 1] = note; end
	local classification = {};
	if p.minLevel ~= nil then classification[#classification + 1] = strings.minlevel .. ": " .. tostring(p.minLevel); end
	if p.deedTypeText ~= nil then classification[#classification + 1] = strings.deedtypelabel .. ": " .. p.deedTypeText; end
	if p.topicText ~= nil then classification[#classification + 1] = strings.topiclabel .. ": " .. p.topicText; end
	if p.classText ~= nil then classification[#classification + 1] = strings.classlabel .. ": " .. p.classText; end
	if p.originText ~= nil then classification[#classification + 1] = strings.originlabel .. ": " .. p.originText; end
	if p.eventText ~= nil then classification[#classification + 1] = strings.eventlabel .. ": " .. p.eventText; end
	if p.deedTabText ~= nil then classification[#classification + 1] = strings.deedtab .. ": " .. p.deedTabText; end
	if p.deedGroupText ~= nil then classification[#classification + 1] = strings.deedgroup .. ": " .. p.deedGroupText; end
	if #classification > 0 then
		parts[#parts + 1] = strings.classification .. "\n" .. table.concat(classification, "\n");
	end
	if p.epic ~= nil then
		local block = (strings.epicStation or "Epic station") .. "\n" .. table.concat(p.epic.lines, "\n");
		if p.epic.note ~= nil then block = block .. "\n" .. p.epic.note; end;
		parts[#parts + 1] = block;
	end
	if #p.requirements > 0 then
		parts[#parts + 1] = strings.requirements .. "\n" .. table.concat(p.requirements, "\n");
	end
	if #p.chain > 0 then
		parts[#parts + 1] = strings.chain .. "\n" .. table.concat(p.chain, "\n");
	end
	-- Rewards are part of what the quest journal shows before you accept, so they
	-- stay visible; only the objectives themselves are hidden.
	local fixed, choice, extras = {}, {}, {};
	for _, item in ipairs(p.rewards) do
		local separate = opts.rewardItems and opts.rewardItems[item.ref];
		if item.kind == "i" and not separate then
			local count = item.count or 1;
			fixed[#fixed + 1] = (count > 1 and (tostring(count) .. " × ") or "") .. item.name;
		elseif item.kind == "c" and not separate then
			choice[#choice + 1] = item.name;
		elseif item.kind == "t" then
			extras[#extras + 1] = strings.rewardtitle .. ": " .. item.name;
		elseif item.kind == "v" then
			extras[#extras + 1] = strings.virtue .. ": " .. item.name;
		elseif item.kind == "tr" then
			extras[#extras + 1] = strings.trait .. ": " .. item.name;
		elseif item.kind == "e" then
			extras[#extras + 1] = strings.emote .. ": " .. item.name;
		end
	end
	local lines = {};
	for _, line in ipairs(fixed) do lines[#lines + 1] = "- " .. line; end
	for _, line in ipairs(extras) do lines[#lines + 1] = "- " .. line; end
	if #choice > 0 then lines[#lines + 1] = strings.choice .. ": " .. table.concat(choice, " · "); end
	if #lines > 0 then parts[#parts + 1] = strings.rewards .. "\n\n" .. table.concat(lines, "\n"); end
	if p.description ~= nil then
		local block = strings.description .. "\n\n" .. p.description;
		if opts.organized then table.insert(parts, 1, block); else parts[#parts + 1] = block; end
	end
	if opts.organized then
		local where = {};
		if p.where.giver ~= nil then where[#where + 1] = p.where.giver; end
		if p.where.area ~= nil then where[#where + 1] = p.where.area; end
		if #where > 0 then
			table.insert(parts, #parts > 0 and 2 or 1, strings.wherewho .. "\n\n" .. table.concat(where, "  ·  "));
		end
	end
	if p.steps ~= nil then
		local blocks = {};
		for _, step in ipairs(p.steps) do
			local body = {};
			for _, line in ipairs(step.lines) do body[#body + 1] = line; end
			for _, goal in ipairs(step.goals) do
				local line = "- " .. goal.text;
				if goal.done then
					line = line .. "  (" .. strings.reqdone .. ")";
				elseif goal.counter ~= nil then
					line = line .. "  [" .. goal.counter .. ", " .. strings.imported .. "]";
				end
				body[#body + 1] = line;
			end
			if #body > 0 then
				blocks[#blocks + 1] = strings.step .. " " .. tostring(step.number) .. "\n\n" .. table.concat(body, "\n");
			end
		end
		for _, block in ipairs(blocks) do parts[#parts + 1] = block; end
		if p.hunting ~= nil then
			parts[#parts + 1] = strings.hunting .. " (" .. tostring(p.hunting) .. ")\n\n" .. strings.huntinghint;
		end
	end
	return table.concat(parts, "\n\n\n");
end

--- Right-hand pane for an area: its level range and counts.
function M.NodeSummary(node, strings, completed, level, running)
	local lines = {};
	if node.range ~= nil then lines[#lines + 1] = strings.level .. " " .. node.range; end
	lines[#lines + 1] = "";
	lines[#lines + 1] = strings.total .. ": " .. tostring(node.total);
	if completed ~= nil then
		local open, inprogress, available = 0, 0, 0;
		local function walk(current)
			for _, record in ipairs(current.items) do
				if completed[record.id] ~= true and not record.sessionPlay and not record.excluded then
					open = open + 1;
					if running ~= nil and running[record.id] ~= nil then inprogress = inprogress + 1; end
					if M.Available(record, completed, level) then available = available + 1; end
				end
			end
			for _, child in ipairs(current.order) do walk(child); end
		end
		walk(node);
		lines[#lines + 1] = strings.finished .. ": " .. tostring(node.done or 0);
		lines[#lines + 1] = strings.filteropen .. ": " .. tostring(open);
		lines[#lines + 1] = strings.inprogress .. ": " .. tostring(inprogress);
		lines[#lines + 1] = strings.available .. ": " .. tostring(available);
	end
	lines[#lines + 1] = "";
	lines[#lines + 1] = strings.choosehint;
	return table.concat(lines, "\n");
end
