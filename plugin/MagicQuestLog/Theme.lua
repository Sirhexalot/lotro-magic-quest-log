import "Turbine";
import "Turbine.UI";

-- Colour tokens of the companion site (web/gemeinsam.css, "Schieferblau").
-- Values are copied, not read: the client has no file access. Three arguments,
-- so the result never depends on the client's alpha order.
MagicQuestLog = MagicQuestLog or {};

local Theme = {
	Background  = Turbine.UI.Color(0.082, 0.086, 0.094); -- #151618
	Surface     = Turbine.UI.Color(0.133, 0.141, 0.153); -- #222427
	SurfaceHigh = Turbine.UI.Color(0.169, 0.176, 0.192); -- #2b2d31
	Border      = Turbine.UI.Color(0.251, 0.259, 0.278); -- #404247
	Text        = Turbine.UI.Color(0.937, 0.937, 0.929); -- #efefed
	Weak        = Turbine.UI.Color(0.702, 0.714, 0.725); -- #b3b6b9
	Gold        = Turbine.UI.Color(0.839, 0.702, 0.353); -- #d6b35a
	Accent      = Turbine.UI.Color(0.663, 0.773, 1.000); -- #a9c5ff
	Selection   = Turbine.UI.Color(0.161, 0.216, 0.318); -- #293751
	Done        = Turbine.UI.Color(0.498, 0.733, 0.447); -- #7fbb72
	Open        = Turbine.UI.Color(0.941, 0.651, 0.235); -- #f0a63c
	Running     = Turbine.UI.Color(0.498, 0.651, 0.788); -- #7fa6c9
	Error       = Turbine.UI.Color(0.878, 0.510, 0.478); -- #e0827a
	-- Depth for a game panel: a near-black edge outside, a light edge inside,
	-- and an inset surface for lists.
	Inset       = Turbine.UI.Color(0.063, 0.067, 0.075); -- #101113
	-- Alternating row surface: one clear step above Inset, so long rows stay
	-- apart; the two tones are close, the section header starts over.
	RowAlt      = Turbine.UI.Color(0.125, 0.133, 0.149); -- #202226
	EdgeDark    = Turbine.UI.Color(0.043, 0.047, 0.051); -- #0b0c0d
	EdgeLight   = Turbine.UI.Color(0.290, 0.298, 0.318); -- #4a4c51
	-- The entrance marker's near-white body. Its texture is baked, so this value
	-- is the one tools/build_icons.py must paint: a light face carries the mark on
	-- a dark hall, the dark edge on a light Shire map.
	EntranceFace = Turbine.UI.Color(0.965, 0.941, 0.878); -- #f6f0e0
};

-- Item quality keeps the game's five hues; it is never used as a UI accent.
Theme.Quality = {
	COMMON       = Turbine.UI.Color(0.847, 0.824, 0.769); -- #d8d2c4
	UNCOMMON     = Turbine.UI.Color(0.878, 0.757, 0.361); -- #e0c15c
	RARE         = Turbine.UI.Color(0.725, 0.549, 0.839); -- #b98cd6
	INCOMPARABLE = Turbine.UI.Color(0.435, 0.765, 0.765); -- #6fc3c3
	LEGENDARY    = Turbine.UI.Color(0.902, 0.663, 0.302); -- #e6a94d
};

Theme.TitleBar = 28;

MagicQuestLog.Theme = Theme;

return Theme;
