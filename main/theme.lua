-- theme.lua  (goes in the repo as main/theme.lua)
-- Built into the Theme panel by the hub. ctx has: Make, Theme (colors), Hub, Mist, ScreenGui, Width, Height, NoDragTag.
--   ctx.Hub.SetVisible(false / true), ctx.Hub.Toggle(), ctx.Hub.IsVisible(), ctx.Hub.Key (hotkey that shows the ui again)
--   ctx.Mist is the live mist table (Enabled, Alpha, Blur, ...)
-- Hiding the ui hides the panels, the watermark and the mist together.

local TweenService = game:GetService("TweenService")

local M = {}

function M.build(page, ctx)
	local mk, T, Hub, Mist = ctx.Make, ctx.Theme, ctx.Hub, ctx.Mist
	local PAD, ROW_H, ROW_GAP = 10, 28, 6
	local fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function keyName()
		return Hub.Key and Hub.Key.Name or "no hotkey"
	end

	-- one flat button row: the same bar look as the hub (dark face, thin line, hover lift)
	local function row(index, text, onClick)
		local button = mk("TextButton", {
			Name = "Row" .. index, AutoButtonColor = false, Selectable = false, Text = "",
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 4,
			Position = UDim2.fromOffset(PAD, PAD + (index - 1) * (ROW_H + ROW_GAP)),
			Size = UDim2.fromOffset(ctx.Width - PAD * 2, ROW_H),
		}, page)
		button:AddTag(ctx.NoDragTag) -- pressing on it never drags the panel
		mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1 }, button)
		local label = mk("TextLabel", {
			Name = "Label", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
			Text = text, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE, ZIndex = 5, Active = false,
		}, button)
		button.MouseEnter:Connect(function()
			TweenService:Create(label, fast, { TextColor3 = T.TEXT_HOVER }):Play()
		end)
		button.MouseLeave:Connect(function()
			TweenService:Create(label, fast, { TextColor3 = T.TEXT_IDLE }):Play()
		end)
		button.Activated:Connect(onClick)
		return label
	end

	-- 1) hide the whole ui (panels, watermark, mist); the hotkey or Hub.Toggle() brings it back
	row(1, "Hide UI  (" .. keyName() .. " shows it)", function()
		Hub.SetVisible(false)
	end)

	-- 2) the mist on / off on its own
	local mistLabel
	local function mistText()
		return "Mist: " .. (Mist.Enabled and "on" or "off")
	end
	mistLabel = row(2, mistText(), function()
		Mist.Enabled = not Mist.Enabled
		mistLabel.Text = mistText()
	end)

	-- 3) mist strength, in steps
	local strengthLabel
	local function strengthText()
		return ("Mist strength: %d%%"):format(math.floor(Mist.Alpha * 100 + 0.5))
	end
	strengthLabel = row(3, strengthText(), function()
		local nextValue = Mist.Alpha + 0.1
		Mist.Alpha = nextValue > 0.86 and 0.15 or nextValue
		strengthLabel.Text = strengthText()
	end)

	return {}
end

return M
