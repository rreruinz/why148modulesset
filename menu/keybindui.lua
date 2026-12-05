-- menu/keybindui.lua  (a module for why148.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Builds the "Ui Toggle" keybind row and the "Unload" button inside the box it is given.
-- why148.lua loads this file from GitHub when it starts:
--   https://raw.githubusercontent.com/rreruinz/why148modulesset/main/menu/keybindui.lua
--
-- ctx (given by why148.lua):
--   ctx.Body    the empty frame of the box to build into (Settings > general)
--   ctx.Theme   { Font, Text, TextHover, Line, Field, Danger }
--   ctx.Toggle  function() that hides / shows the window
--   ctx.Unload  function() that removes the whole window
--
-- build() returns { GetKey, SetKey, KeyButton, UnloadButton, Destroy }

local UserInputService = game:GetService("UserInputService")

local Module = {}

function Module.build(ctx)
	local T = ctx.Theme
	local key = nil          -- nil = no key set yet, shown as [None]
	local listening = false  -- true while the row waits for the next key press
	local conns = {}

	-- Ui Toggle row: label on the left, key button on the right
	local row = Instance.new("Frame")
	row.Name = "UiToggleRow"
	row.Size = UDim2.new(1, 0, 0, 20)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Parent = ctx.Body

	local rowLabel = Instance.new("TextLabel")
	rowLabel.Name = "Label"
	rowLabel.Size = UDim2.new(1, -86, 1, 0)
	rowLabel.BackgroundTransparency = 1
	rowLabel.Font = T.Font
	rowLabel.Text = "Ui Toggle"
	rowLabel.TextSize = 13
	rowLabel.TextColor3 = T.Text
	rowLabel.TextXAlignment = Enum.TextXAlignment.Left
	rowLabel.Parent = row

	local keyBtn = Instance.new("TextButton")
	keyBtn.Name = "KeyButton"
	keyBtn.AnchorPoint = Vector2.new(1, 0.5)
	keyBtn.Position = UDim2.new(1, 0, 0.5, 0)
	keyBtn.Size = UDim2.fromOffset(78, 20)
	keyBtn.BackgroundColor3 = T.Field
	keyBtn.BorderSizePixel = 0
	keyBtn.AutoButtonColor = false
	keyBtn.Font = T.Font
	keyBtn.Text = "[None]"
	keyBtn.TextSize = 13
	keyBtn.TextColor3 = T.Text
	keyBtn.Parent = row

	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = T.Line
	keyStroke.Thickness = 1
	keyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	keyStroke.Parent = keyBtn

	local function paintKey()
		if listening then
			keyBtn.Text = "[...]"
			keyBtn.TextColor3 = T.TextHover
		elseif key then
			keyBtn.Text = "[" .. key.Name .. "]"
			keyBtn.TextColor3 = T.Text
		else
			keyBtn.Text = "[None]"
			keyBtn.TextColor3 = T.Text
		end
	end

	keyBtn.MouseEnter:Connect(function()
		if not listening then
			keyBtn.TextColor3 = T.TextHover
		end
	end)
	keyBtn.MouseLeave:Connect(function()
		paintKey()
	end)
	keyBtn.Activated:Connect(function()
		listening = not listening
		paintKey()
	end)

	-- one handler: while listening it binds the key, otherwise it toggles the window.
	-- (binding returns right away, so the key you just picked does not also hide the window)
	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input, processed)
		if listening then
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			listening = false
			if input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.Unknown then
				key = input.KeyCode
			end
			paintKey()
			return
		end
		if processed then
			return
		end
		if key and input.KeyCode == key then
			ctx.Toggle()
		end
	end)

	-- Unload button, right under the row
	local unloadRow = Instance.new("Frame")
	unloadRow.Name = "UnloadRow"
	unloadRow.Position = UDim2.fromOffset(0, 28)
	unloadRow.Size = UDim2.new(1, 0, 0, 20)
	unloadRow.BackgroundTransparency = 1
	unloadRow.BorderSizePixel = 0
	unloadRow.Parent = ctx.Body

	local unloadBtn = Instance.new("TextButton")
	unloadBtn.Name = "UnloadButton"
	unloadBtn.Size = UDim2.new(1, 0, 1, 0)
	unloadBtn.BackgroundColor3 = T.Field
	unloadBtn.BorderSizePixel = 0
	unloadBtn.AutoButtonColor = false
	unloadBtn.Font = T.Font
	unloadBtn.Text = "Unload"
	unloadBtn.TextSize = 13
	unloadBtn.TextColor3 = T.Text
	unloadBtn.Parent = unloadRow

	local unloadStroke = Instance.new("UIStroke")
	unloadStroke.Color = T.Line
	unloadStroke.Thickness = 1
	unloadStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	unloadStroke.Parent = unloadBtn

	-- a soft red on hover, since this one removes everything
	unloadBtn.MouseEnter:Connect(function()
		unloadBtn.TextColor3 = T.Danger
		unloadStroke.Color = T.Danger
	end)
	unloadBtn.MouseLeave:Connect(function()
		unloadBtn.TextColor3 = T.Text
		unloadStroke.Color = T.Line
	end)
	unloadBtn.Activated:Connect(function()
		ctx.Unload()
	end)

	local api = {}
	api.KeyButton = keyBtn
	api.UnloadButton = unloadBtn
	function api.GetKey()
		return key
	end
	function api.SetKey(k)
		key = k
		paintKey()
	end
	function api.Destroy()
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		pcall(function()
			row:Destroy()
		end)
		pcall(function()
			unloadRow:Destroy()
		end)
	end
	return api
end

return Module
