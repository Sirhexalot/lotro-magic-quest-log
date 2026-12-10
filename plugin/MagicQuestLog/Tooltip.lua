import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Theme";

-- One reusable fallback for an item shortcut the client does not accept.
-- The values belong to the base record, not to a scaled item at another level.
MagicQuestLog = MagicQuestLog or {};

local Theme = MagicQuestLog.Theme;

local Tooltip = {
	window = nil,
	owner = false,
	pinned = false,
	name = "",
};

local function Solid(parent, colour)
	local control = Turbine.UI.Control();
	control:SetParent(parent);
	control:SetBackColor(colour);
	control:SetMouseVisible(false);
	return control;
end

local function Label(parent, font, colour)
	local label = Turbine.UI.Label();
	label:SetParent(parent);
	label:SetFont(font);
	label:SetForeColor(colour);
	label:SetMouseVisible(false);
	return label;
end

-- A class, not Turbine.UI.Window() directly: the tests provide the window as a
-- table, while the client's classes are callable. class() covers both.
local TooltipWindow = class(Turbine.UI.Window);
function TooltipWindow:Constructor()
	Turbine.UI.Window.Constructor(self);
end

function Tooltip:Build()
	local window = TooltipWindow();
	window:SetSize(258, 96);
	window:SetBackColor(Theme.Background);
	window:SetMouseVisible(false);
	window:SetVisible(false);
	self.window = window;

	local background = Solid(window, Theme.Background);
	background:SetSize(258, 96);
	self.border = {};
	for index = 1, 4 do self.border[index] = Solid(window, Theme.Border); end

	self.title = Label(window, Turbine.UI.Lotro.Font.Verdana14, Theme.Text);
	self.title:SetPosition(10, 6);
	self.title:SetSize(238, 20);
	self.title:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleLeft);

	self.levelLabel = Label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Text);
	self.levelLabel:SetPosition(10, 27);
	self.levelLabel:SetSize(238, 16);

	self.minLabel = Label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Text);
	self.minLabel:SetPosition(10, 43);
	self.minLabel:SetSize(238, 16);

	self.choiceLabel = Label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Weak);
	self.choiceLabel:SetPosition(10, 59);
	self.choiceLabel:SetSize(238, 16);

	self.hint = Label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Weak);
	self.hint:SetPosition(10, 75);
	self.hint:SetSize(238, 14);
end

function Tooltip:Layout()
	local width, height = self.window:GetWidth(), self.window:GetHeight();
	local border = self.border;
	border[1]:SetPosition(0, 0); border[1]:SetSize(width, 1);
	border[2]:SetPosition(0, height - 1); border[2]:SetSize(width, 1);
	border[3]:SetPosition(0, 0); border[3]:SetSize(1, height);
	border[4]:SetPosition(width - 1, 0); border[4]:SetSize(1, height);
end

--- model: name, meta (icon, quality, item level, minimum level), choice
function Tooltip:Show(owner, model, strings)
	if self.window == nil then self:Build(); self:Layout(); end
	strings = strings or {};
	self.owner = owner;
	self.name = model and model.name or "";

	local meta = (model and model.meta) or {};
	self.title:SetText(self.name);
	self.title:SetForeColor(Theme.Quality[meta.q or ""] or Theme.Text);

	local level = meta.il;
	self.levelLabel:SetText(level ~= nil and (strings.itemlevel or "Item level") .. ": " .. tostring(level)
		.. " (" .. (strings.basevalue or "base record") .. ")" or "");
	self.levelLabel:SetVisible(level ~= nil);
	local minimum = meta.ml;
	self.minLabel:SetText(minimum ~= nil and (strings.minlevel or "Minimum level") .. ": " .. tostring(minimum) or "");
	self.minLabel:SetVisible(minimum ~= nil);
	self.choiceLabel:SetText((model and model.choice) and (strings.choice or "Choose one") or "");
	self.choiceLabel:SetVisible(model ~= nil and model.choice == true);
	self.hint:SetText(self.pinned and (strings.unpin or "Click to release") or (strings.pin or "Click to pin"));

	local display = Turbine.UI.Display;
	local x, y = 0, 0;
	if display.GetMousePosition ~= nil then
		local ok, mx, my = pcall(display.GetMousePosition);
		if ok and mx ~= nil and my ~= nil then x, y = mx, my; end;
	end
	local width = self.window:GetWidth();
	local height = self.window:GetHeight();
	x = x + 16;
	if x + width > display:GetWidth() - 8 then x = x - width - 32; end;
	y = y + 8;
	if y + height > display:GetHeight() - 8 then y = y - height - 16; end;
	self.window:SetPosition(math.max(4, x), math.max(4, y));
	self.window:SetVisible(true);
end

--- Leaving an icon hides the tooltip unless it is pinned to that icon.
function Tooltip:Hide(owner)
	if self.window == nil then return; end;
	if self.pinned and (owner == nil or owner == self.owner) then return; end;
	if owner ~= nil and self.owner ~= owner then return; end;
	self.window:SetVisible(false);
end

--- A click pins the tooltip; a second click on the same icon releases it.
function Tooltip:Click(owner, model, strings)
	if self.pinned and self.owner == owner then
		self.pinned = false;
		if self.window ~= nil then self.window:SetVisible(false); end;
		return;
	end
	self.pinned = true;
	self:Show(owner, model, strings);
end

--- New record, closed window or a leaving icon: drop the pin.
function Tooltip:Clear()
	self.pinned = false;
	self.owner = false;
	if self.window ~= nil then self.window:SetVisible(false); end;
end

function Tooltip:IsVisible()
	return self.window ~= nil and self.window:IsVisible();
end

function Tooltip:Title()
	return self.title and self.title:GetText() or "";
end

MagicQuestLog.Tooltip = Tooltip;

return Tooltip;
