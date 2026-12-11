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

--- Put a tooltip window beside the mouse and keep it on the screen.
local function placeNearMouse(window)
	local display = Turbine.UI.Display;
	local x, y = 0, 0;
	if display.GetMousePosition ~= nil then
		local ok, mx, my = pcall(display.GetMousePosition);
		if ok and mx ~= nil and my ~= nil then x, y = mx, my; end;
	end
	local width = window:GetWidth();
	local height = window:GetHeight();
	x = x + 16;
	if x + width > display:GetWidth() - 8 then x = x - width - 32; end;
	y = y + 8;
	if y + height > display:GetHeight() - 8 then y = y - height - 16; end;
	window:SetPosition(math.max(4, x), math.max(4, y));
end

--- A short explanation for a hovered control that is not an item, such as the
--- footer's catalog count. It has its own window: the reward tooltip's fields
--- must never carry an explanation and an item must never inherit one.
local HINT_WIDTH = 340;

function Tooltip:BuildHint()
	local window = TooltipWindow();
	window:SetBackColor(Theme.Background);
	window:SetMouseVisible(false);
	window:SetVisible(false);
	self.hintWindow = window;
	self.hintBackground = Solid(window, Theme.Background);
	self.hintBorder = {};
	for index = 1, 4 do self.hintBorder[index] = Solid(window, Theme.Border); end
	self.hintText = Label(window, Turbine.UI.Lotro.Font.Verdana12, Theme.Text);
	self.hintText:SetMultiline(true);
end

function Tooltip:LayoutHint()
	local width, height = self.hintWindow:GetWidth(), self.hintWindow:GetHeight();
	self.hintBackground:SetSize(width, height);
	local border = self.hintBorder;
	border[1]:SetPosition(0, 0); border[1]:SetSize(width, 1);
	border[2]:SetPosition(0, height - 1); border[2]:SetSize(width, 1);
	border[3]:SetPosition(0, 0); border[3]:SetSize(1, height);
	border[4]:SetPosition(width - 1, 0); border[4]:SetSize(1, height);
	self.hintText:SetPosition(10, 7);
	self.hintText:SetSize(width - 20, height - 14);
end

--- Show one sentence of explanation under the mouse. Roughly 56 characters fit
--- on a 12 pt line; the label wraps the rest and the box grows with the text.
function Tooltip:ShowHint(owner, text)
	if self.hintWindow == nil then self:BuildHint(); end
	text = tostring(text or "");
	self.hintOwner = owner;
	self.hintText:SetText(text);
	local lines = math.max(1, math.ceil(#text / 56));
	self.hintWindow:SetSize(HINT_WIDTH, 14 + lines * 16);
	self:LayoutHint();
	placeNearMouse(self.hintWindow);
	self.hintWindow:SetVisible(true);
end

--- Leaving the control hides the explanation; another owner is left alone.
function Tooltip:HideHint(owner)
	if self.hintWindow == nil then return; end;
	if owner ~= nil and self.hintOwner ~= owner then return; end;
	self.hintOwner = false;
	self.hintWindow:SetVisible(false);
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

	placeNearMouse(self.window);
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
	self:HideHint();
end

function Tooltip:IsVisible()
	return self.window ~= nil and self.window:IsVisible();
end

function Tooltip:IsHintVisible()
	return self.hintWindow ~= nil and self.hintWindow:IsVisible();
end

function Tooltip:HintText()
	return self.hintText and self.hintText:GetText() or "";
end

function Tooltip:Title()
	return self.title and self.title:GetText() or "";
end

MagicQuestLog.Tooltip = Tooltip;

return Tooltip;
