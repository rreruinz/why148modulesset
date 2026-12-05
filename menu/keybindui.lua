-- menu/keybindui.lua  (a module for why148.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Builds the "Ui Toggle" keybind row, the "Unload" button, and a small "keybinds" panel
-- to the left of the window (shorter than the window, top edges level, draggable).
--
-- ctx: Gui, Window, Body, Theme, Toggle, Unload
-- build() returns { GetKey, SetKey, KeyButton, UnloadButton, Panel, PanelBody, Destroy }

local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Module = {}

local PANEL_W = 160
local PANEL_H = 130     -- <- make this smaller / bigger to change the panel height
local PANEL_GAP = 10    -- space between the panel and the window
local PANEL_BAR = 30    -- header height (same as the window's top bar)
local ROW_H = 24        -- height of the keybind row and the Unload button
local ROW_GAP = 8
local CORNER = 4        -- corner radius (set to 0 for square corners)

local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function tween(obj, props)
	TweenService:Create(obj, FAST, props):Play()
end

local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function corner(parent)
	make("UICorner", { CornerRadius = UDim.new(0, CORNER) }, parent)
end

local function stroke(parent, color)
	return make("UIStroke", {
		Color = color,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function label(parent, T, props)
	local base = {
		BackgroundTransparency = 1,
		Font = T.Font,
		TextSize = 13,
		TextColor3 = T.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	return make("TextLabel", base, parent)
end

local function button(parent, T, props)
	local base = {
		BackgroundColor3 = T.Field,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = T.Font,
		TextSize = 13,
		TextColor3 = T.Text,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	local btn = make("TextButton", base, parent)
	corner(btn)
	return btn, stroke(btn, T.Line)
end

function Module.build(ctx)
	local T = ctx.Theme
	local key = nil
	local listening = false
	local conns = {}

	---------------------------------------------------------------
	-- Ui Toggle row
	---------------------------------------------------------------
	local row = make("Frame", {
		Name = "UiToggleRow",
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, ctx.Body)

	label(row, T, {
		Name = "Label",
		Size = UDim2.new(1, -86, 1, 0),
		Text = "Ui Toggle",
	})

	local keyBtn, keyStroke = button(row, T, {
		Name = "KeyButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(78, ROW_H),
		Text = "None",
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local keyHover = false
	local panelKey = nil -- label in the side panel, created below

	local function paintKey()
		local name = "None"
		if key then
			name = key.Name
		end
		if listening then
			keyBtn.Text = "..."
		else
			keyBtn.Text = name
		end
		if panelKey then
			panelKey.Text = name
		end
		local lit = listening or keyHover
		tween(keyBtn, { TextColor3 = lit and T.TextHover or T.Text })
		tween(keyStroke, { Color = listening and T.TextHover or T.Line })
	end

	keyBtn.MouseEnter:Connect(function()
		keyHover = true
		paintKey()
	end)
	keyBtn.MouseLeave:Connect(function()
		keyHover = false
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
			if input.KeyCode == Enum.KeyCode.Backspace then
				key = nil -- Backspace clears the bind, Escape cancels
			elseif input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.Unknown then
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
	local unloadRow = make("Frame", {
		Name = "UnloadRow",
		Position = UDim2.fromOffset(0, ROW_H + ROW_GAP),
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, ctx.Body)

	local unloadBtn, unloadStroke = button(unloadRow, T, {
		Name = "UnloadButton",
		Size = UDim2.new(1, 0, 1, 0),
		Text = "Unload",
	})

	local function paintUnload(hover)
		tween(unloadBtn, { TextColor3 = hover and T.Danger or T.Text })
		tween(unloadStroke, { Color = hover and T.Danger or T.Line })
	end

	unloadBtn.MouseEnter:Connect(function()
		paintUnload(true)
	end)
	unloadBtn.MouseLeave:Connect(function()
		paintUnload(false)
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
	local panel = make("CanvasGroup", {
		Name = "KeybindsPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(
			win.Position.X.Scale, win.Position.X.Offset - winW / 2 - PANEL_GAP,
			win.Position.Y.Scale, win.Position.Y.Offset - winH / 2
		),
		Size = UDim2.fromOffset(PANEL_W, PANEL_H),
		BackgroundColor3 = T.Bg,
		BorderSizePixel = 0,
		GroupTransparency = win.GroupTransparency,
		Visible = win.Visible,
	}, ctx.Gui)
	corner(panel)
	local panelStroke = stroke(panel, T.WinLine)
	panelStroke.Transparency = win.GroupTransparency

	local panelBar = make("Frame", {
		Name = "Bar",
		Size = UDim2.new(1, 0, 0, PANEL_BAR),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
	}, panel)

	label(panelBar, T, {
		Name = "Title",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, 0),
		Text = "keybinds",
		TextSize = 14,
	})

	make("Frame", {
		Name = "BarLine",
		Position = UDim2.fromOffset(0, PANEL_BAR),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = T.Line,
		BorderSizePixel = 0,
	}, panel)

	local panelBody = make("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(12, PANEL_BAR + 9),
		Size = UDim2.new(1, -24, 1, -(PANEL_BAR + 17)),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, panel)

	-- entries stack top to bottom; add more rows to panelBody as needed
	make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, panelBody)

	local entry = make("Frame", {
		Name = "UiToggleEntry",
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, panelBody)

	label(entry, T, {
		Name = "Action",
		Size = UDim2.new(0.55, 0, 1, 0),
		Text = "Ui Toggle",
	})

	panelKey = label(entry, T, {
		Name = "Key",
		Position = UDim2.new(0.55, 0, 0, 0),
		Size = UDim2.new(0.45, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "None",
	})

	-- follow the window's fade + hide / show so the panel appears and disappears with it
	conns[#conns + 1] = win:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
		panel.GroupTransparency = win.GroupTransparency
		panelStroke.Transparency = win.GroupTransparency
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
			local ended
			ended = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					ended:Disconnect()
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
