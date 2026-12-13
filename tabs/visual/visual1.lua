-- tabs/visual/visual1.lua - placeholder panel, built into a box by tabs/visual/visual.lua
local Module = {}

function Module.build(page, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	mk("TextLabel", {
		Name = "Placeholder", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "visual1.lua loaded",
		Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE or Color3.fromRGB(150, 150, 150),
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 16),
	}, page)
	return { Unload = function() end }
end

return Module
