-- menu/keybindui.lua  (a module for why148.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Builds the "Ui Toggle" keybind row, the "Unload" button, and a small "keybinds" panel
-- to the left of the window (shorter than the window, top edges level, draggable).
--
-- ctx: Gui, Window, Body, Theme, Toggle, Unload
-- build() returns { GetKey, SetKey, KeyButton, UnloadButton, Panel, Destroy }

local UserInputService = game:GetService("UserInputService")

local Module = {}

local PANEL_W = 150
local PANEL_H = 130     -- <- make this smaller / bigger to change the panel height
local PANEL_GAP = 10    -- space between the panel and the window
local PANEL_BAR = 30    -- header height (same as the window's top bar)

function Module.build(ctx)
	local T = ctx.Theme
	local key = nil
	local listening = false
	local conns = {}

	---------------------------------------------------------------
	-- Ui Toggle row
	---------------------------------------------------------------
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

	---------------------------------------------------------------
	-- Unload button
	---------------------------------------------------------------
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

	---------------------------------------------------------------
	-- Keybinds panel (left of the window, top edges level, shorter)
	---------------------------------------------------------------
	local win = ctx.Window
	local winW = win.Size.X.Offset
	local winH = win.Size.Y.Offset

	-- the window is centred (anchor 0.5,0.5), so its top-left is half its size back from the
	-- centre; the panel uses the same reference point, so the tops match from the very first frame
	local panel = Instance.new("CanvasGroup")
	panel.Name = "KeybindsPanel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(
		win.Position.X.Scale, win.Position.X.Offset - winW / 2 - PANEL_GAP,
		win.Position.Y.Scale, win.Position.Y.Offset - winH / 2
	)
	panel.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
	panel.BackgroundColor3 = T.Bg
	panel.BorderSizePixel = 0
	panel.GroupTransparency = win.GroupTransparency
	panel.Visible = win.Visible
	panel.Parent = ctx.Gui

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = T.WinLine
	panelStroke.Thickness = 1
	panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	panelStroke.Parent = panel

	local panelBar = Instance.new("Frame")
	panelBar.Name = "Bar"
	panelBar.Size = UDim2.new(1, 0, 0, PANEL_BAR)
	panelBar.BackgroundTransparency = 1
	panelBar.BorderSizePixel = 0
	panelBar.Active = true
	panelBar.Parent = panel

	local panelTitle = Instance.new("TextLabel")
	panelTitle.Name = "Title"
	panelTitle.Position = UDim2.fromOffset(12, 0)
	panelTitle.Size = UDim2.new(1, -24, 1, 0)
	panelTitle.BackgroundTransparency = 1
	panelTitle.Font = T.Font
	panelTitle.Text = "keybinds"
	panelTitle.TextSize = 14
	panelTitle.TextColor3 = T.Text
	panelTitle.TextXAlignment = Enum.TextXAlignment.Left
	panelTitle.Parent = panelBar

	local panelLine = Instance.new("Frame")
	panelLine.Name = "BarLine"
	panelLine.Position = UDim2.fromOffset(0, PANEL_BAR)
	panelLine.Size = UDim2.new(1, 0, 0, 1)
	panelLine.BackgroundColor3 = T.Line
	panelLine.BorderSizePixel = 0
	panelLine.Parent = panel

	-- empty area for keybind entries later
	local panelBody = Instance.new("Frame")
	panelBody.Name = "Body"
	panelBody.Position = UDim2.fromOffset(10, PANEL_BAR + 8)
	panelBody.Size = UDim2.new(1, -20, 1, -(PANEL_BAR + 16))
	panelBody.BackgroundTransparency = 1
	panelBody.BorderSizePixel = 0
	panelBody.Parent = panel

	-- follow the window's fade + hide / show so the panel appears and disappears with it
	conns[#conns + 1] = win:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
		panel.GroupTransparency = win.GroupTransparency
	end)
	conns[#conns + 1] = win:GetPropertyChangedSignal("Visible"):Connect(function()
		panel.Visible = win.Visible
	end)

	-- drag the panel by its header
	local dragging = false
	local dragStart = nil
	local startPos = nil
	panelBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = panel.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			local d = input.Position - dragStart
			panel.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y
			)
		end
	end)

	---------------------------------------------------------------
	-- API
	---------------------------------------------------------------
	local api = {}
	api.KeyButton = keyBtn
	api.UnloadButton = unloadBtn
	api.Panel = panel
	api.PanelBody = panelBody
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
		pcall(function()
			panel:Destroy()
		end)
	end
	return api
end

return Module
