import "Turbine";
import "Turbine.UI";
import "Turbine.UI.Lotro";
import "MagicQuestLog.Theme";

-- The window frame and the flat controls that go with it. The client's silver
-- window would carry its own colours, so this class draws a slate frame from
-- one-pixel surfaces. Everything here is a rectangle at its natural size.
MagicQuestLog = MagicQuestLog or {};

local Theme = MagicQuestLog.Theme;
local BAR = Theme.TitleBar;

local function Solid(parent, colour)
	local control = Turbine.UI.Control();
	control:SetParent(parent);
	control:SetBackColor(colour);
	control:SetMouseVisible(false);
	return control;
end

local function Label(parent, font, colour, text)
	local label = Turbine.UI.Label();
	label:SetParent(parent);
	label:SetFont(font);
	label:SetForeColor(colour);
	label:SetMouseVisible(false);
	label:SetText(text or "");
	return label;
end

MagicQuestLog.Frame = class(Turbine.UI.Window);
local Frame = MagicQuestLog.Frame;

function Frame:Constructor(title)
	Turbine.UI.Window.Constructor(self);
	self:SetBackColor(Theme.Background);
	self:SetMouseVisible(true);

	-- The client paints no background for a plain window, so the frame fills one
	-- itself; without it a dialog is a set of floating controls.
	self.surface = Solid(self, Theme.Background);

	-- Dark outer edge, light inner edge, then the title bar with a gloss band and
	-- a shadow line. Solid rectangles only: the client paints no gradients.
	self.frame = {};
	for index = 1, 4 do
		self.frame[index] = Solid(self, Theme.EdgeDark);
	end
	self.innerTop = Solid(self, Theme.EdgeLight);
	self.innerLeft = Solid(self, Theme.EdgeLight);
	self.innerBottom = Solid(self, Theme.EdgeDark);
	self.innerRight = Solid(self, Theme.EdgeDark);

	self.titleBar = Solid(self, Theme.Surface);
	self.titleBar:SetMouseVisible(true);
	self.titleBar:SetZOrder(100);

	self.titleGloss = Solid(self.titleBar, Theme.SurfaceHigh);
	self.titleShade = Solid(self.titleBar, Theme.EdgeDark);
	self.titleLabel = Label(self.titleBar,
		Turbine.UI.Lotro.Font.TrajanPro16, Theme.Gold, title or "");
	self.titleLabel:SetZOrder(6);

	self.closeButton = Solid(self.titleBar, Theme.SurfaceHigh);
	self.closeButton:SetMouseVisible(true);
	self.closeButton:SetZOrder(101);
	self.closeLabel = Label(self.closeButton,
		Turbine.UI.Lotro.Font.Verdana12, Theme.Weak, "X");
	self.closeLabel:SetPosition(4, 2);
	self.closeLabel:SetSize(12, 14);
	self.closeLabel:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleCenter);

	self.closeButton.MouseEnter = function() self.closeButton:SetBackColor(Theme.Border); end;
	self.closeButton.MouseLeave = function() self.closeButton:SetBackColor(Theme.SurfaceHigh); end;
	self.closeButton.MouseClick = function()
		if self.Close then self:Close(); else self:SetVisible(false); end;
	end;

	-- Dragging belongs to the frame, so no client title bar is needed.
	self.titleBar.MouseDown = function(_, args)
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		local display = Turbine.UI.Display;
		if display.GetMousePosition == nil then return; end;
		self.dragging = true;
		self.dragX, self.dragY = display.GetMousePosition();
		self.originX, self.originY = self:GetLeft(), self:GetTop();
	end;
	self.titleBar.MouseMove = function()
		if not self.dragging then return; end;
		local display = Turbine.UI.Display;
		local x, y = display.GetMousePosition();
		local left, top = self.originX + x - self.dragX, self.originY + y - self.dragY;
		local minimum = rawget(self, "dragLimitLeft");
		if minimum then
			left = math.max(minimum, math.min(left, display:GetWidth() - self:GetWidth()));
			top = math.max(0, math.min(top, display:GetHeight() - Theme.TitleBar));
		end
		self:SetPosition(left, top);
	end;
	self.titleBar.MouseUp = function() self.dragging = false; end;

	-- A window that is resized after construction must lay its frame out again.
	self.SizeChanged = function() Frame.Layout(self); end;

	-- Call the frame layout, not self:Layout: the subclass overrides that one and
	-- its controls do not exist yet.
	Frame.Layout(self);
end;

function Frame:SetTitle(text)
	self.titleLabel:SetText(text or "");
end;

function Frame:SetText(text)
	self:SetTitle(text);
end;

function Frame:Layout()
	local width, height = self:GetWidth(), self:GetHeight();
	if self.surface ~= nil then
		self.surface:SetPosition(0, 0);
		self.surface:SetSize(width, height);
	end
	local frame = self.frame;
	frame[1]:SetPosition(0, 0); frame[1]:SetSize(width, 1);
	frame[2]:SetPosition(0, height - 1); frame[2]:SetSize(width, 1);
	frame[3]:SetPosition(0, 0); frame[3]:SetSize(1, height);
	frame[4]:SetPosition(width - 1, 0); frame[4]:SetSize(1, height);

	self.titleBar:SetPosition(1, 1);
	self.titleBar:SetSize(width - 2, BAR - 2);
	self.innerTop:SetPosition(1, 1); self.innerTop:SetSize(width - 2, 1);
	self.innerLeft:SetPosition(1, 1); self.innerLeft:SetSize(1, height - 2);
	self.innerBottom:SetPosition(1, height - 2); self.innerBottom:SetSize(width - 2, 1);
	self.innerRight:SetPosition(width - 2, 1); self.innerRight:SetSize(1, height - 2);
	self.titleGloss:SetPosition(2, 2);
	self.titleGloss:SetSize(width - 4, 7);
	self.titleShade:SetPosition(1, BAR - 2);
	self.titleShade:SetSize(width - 2, 1);
	self.titleLabel:SetPosition(14, 1);
	self.titleLabel:SetSize(math.max(40, width - 80), BAR - 4);
	self.closeButton:SetPosition(math.max(1, width - 27), 5);
	self.closeButton:SetSize(18, BAR - 12);
	self.closeLabel:SetSize(12, BAR - 14);
end;

-- One flat button for every action in the window. The client's own button is
-- parchment and cannot be recoloured, so the plugin draws its own. This is a
-- wrapper around a real control: the client class cannot be subclassed from a
-- plain table in every environment, and the wrapper keeps the test harness
-- (which provides generic controls only) working.
local function makeButton(text, active)
	local root = Turbine.UI.Control();
	root:SetSize(110, 22);
	root:SetMouseVisible(true);

	local border = Solid(root, Theme.EdgeDark);
	local fill = Solid(root, Theme.Surface);
	local gloss = Solid(root, Theme.EdgeLight);
	local rail = Solid(root, Theme.Accent);
	local label = Label(root, Turbine.UI.Lotro.Font.Verdana12, Theme.Text, text or "");
	label:SetPosition(4, 0);
	label:SetSize(100, 20);
	label:SetTextAlignment(Turbine.UI.ContentAlignment.MiddleCenter);

	local button = {
		control = root,
		enabled = true,
		active = active == true,
		hovered = false,
	};
	button.border, button.fill, button.label, button.gloss, button.rail = border, fill, label, gloss, rail;

	local function layout()
		local width, height = root:GetWidth(), root:GetHeight();
		border:SetPosition(0, 0);
		border:SetSize(width, height);
		fill:SetPosition(1, 1);
		fill:SetSize(math.max(1, width - 2), math.max(1, height - 2));
		gloss:SetPosition(2, 2);
		gloss:SetSize(math.max(1, width - 4), 1);
		rail:SetPosition(1, 1);
		rail:SetSize(2, math.max(1, height - 2));
		label:SetPosition(3, 0);
		label:SetSize(math.max(1, width - 6), height);
	end

	local function paint()
		local colour = Theme.Surface;
		if not button.enabled then
			colour = Theme.Background;
		elseif button.active then
			colour = Theme.Selection;
		elseif button.hovered then
			colour = Theme.SurfaceHigh;
		end
		fill:SetBackColor(colour);
		border:SetBackColor(Theme.EdgeDark);
		gloss:SetVisible(button.enabled);
		rail:SetVisible(button.active);
		rail:SetBackColor(Theme.Accent);
		if not button.enabled then
			label:SetForeColor(Theme.Weak);
		elseif button.active then
			label:SetForeColor(Theme.Accent);
		else
			label:SetForeColor(Theme.Text);
		end
	end

	root.MouseEnter = function() button.hovered = true; paint(); end;
	root.MouseLeave = function() button.hovered = false; paint(); end;
	root.MouseClick = function(_, args)
		if not button.enabled then return; end;
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return; end;
		if button.Click then button.Click(button, args); end;
	end;

	function button:SetParent(parent) root:SetParent(parent); self.parent = parent; end;
	function button:SetPosition(left, top)
		root:SetPosition(left, top);
		self.left, self.top = tonumber(left) or 0, tonumber(top) or 0;
	end;
	function button:GetLeft() return self.left or 0; end;
	function button:GetTop() return self.top or 0; end;
	function button:SetSize(width, height)
		root:SetSize(width, height);
		self.width, self.height = width, height;
		layout();
	end;
	function button:GetWidth() return root:GetWidth(); end;
	function button:GetHeight() return root:GetHeight(); end;
	function button:SetVisible(visible) root:SetVisible(visible); self.visible = visible ~= false; end;
	function button:IsVisible()
		if self.visible == false then return false; end;
		return root:IsVisible();
	end;
	function button:SetMouseVisible(visible) root:SetMouseVisible(visible); end;
	function button:SetText(value) label:SetText(value or ""); end;
	function button:GetText() return label:GetText(); end;
	function button:SetFont(font) label:SetFont(font); end;
	function button:SetTextAlignment(alignment) label:SetTextAlignment(alignment); end;
	function button:SetEnabled(enabled)
		self.enabled = enabled ~= false;
		root:SetMouseVisible(self.enabled);
		paint();
	end;
	function button:IsEnabled() return self.enabled; end;
	function button:SetActive(value)
		self.active = value == true;
		paint();
	end;
	function button:IsActive() return self.active; end;
	function button:SetZOrder(order) root:SetZOrder(order); end;

	layout();
	paint();
	return button;
end

MagicQuestLog.FlatButton = makeButton;

return Frame;
