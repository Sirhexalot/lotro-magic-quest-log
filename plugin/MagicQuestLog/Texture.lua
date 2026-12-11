import "Turbine";
import "Turbine.UI";

-- Paint a plugin texture with the alpha channel it was drawn with.
--
-- A Control blends its background image with the window behind it using its
-- blend mode, and the default is BlendMode.Normal: "uses the source colour
-- value", so the alpha channel is ignored and every transparent pixel is painted
-- in the colour it stores. Our textures store black there, which is the dark
-- square the game showed behind a marker on the Minas Tirith map.
--
-- BlendMode.AlphaBlend interpolates with the source alpha, and a back-colour
-- blend mode of None keeps the control's own colour out of the result. The
-- combination is the one published for the client (LoTROInterface, "Transparency
-- with tga images", thread 1152) and used by Compendium and Waypoint; it is
-- called inside pcall because an older client may not know either name.
MagicQuestLog = MagicQuestLog or {};

local Texture = {};
MagicQuestLog.Texture = Texture;

--- Draw `path` on `control` without a box behind it.
function Texture.Paint(control, path)
	pcall(function() control:SetBlendMode(Turbine.UI.BlendMode.AlphaBlend); end);
	pcall(function() control:SetBackColorBlendMode(Turbine.UI.BlendMode.None); end);
	control:SetBackground(path);
	return control;
end

return Texture;
