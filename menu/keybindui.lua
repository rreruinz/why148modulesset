-- menu/keybindui.lua  (a module for why148.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- A small panel docked on the RIGHT side of the main window (it moves with the window, fades with it,
-- and flips to the left side if there is no room on the right). It holds the "Ui Toggle" keybind row
-- and the "Unload" button.
-- why148.lua loads this file from GitHub when it starts:
--   https://raw.githubusercontent.com/rreruinz/why148modulesset/main/menu/keybindui.lua
--
-- ctx (given by why148.lua):
--   ctx.Gui     the ScreenGui (the panel is parented here, not inside the window)
--   ctx.Window  the main window (CanvasGroup)
--   ctx.Theme   { Font, Text, TextHover, Line, Field, Danger, Bg, WinLine, Title }
--   ctx.Toggle  function() that hides / shows the window
--   ctx.Unload  function() that removes the whole window
--
-- build() returns { Panel, GetKey, SetKey, KeyButton, UnloadButton, Destroy }

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Module = {}

local PANEL_W = 150
local PANEL_H = 98
local GAP = 10

function Module.build(ctx)
	local T = ctx.Theme
	local key = nil          -- nil = no key set yet, shown as [None]
	local listening = false  -- true while the row waits for the next key press
	local conns = {}

	local panel = Instance.new("CanvasGroup")
	panel.Name = "KeybindPanel"
	panel.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
	panel.BackgroundColor3 = T.Bg
	panel.BorderSizePixel = 0
	panel.GroupTransparency = ctx.Window.GroupTransparency
	panel.Visible = ctx.Window.Visible
	panel.ZIndex = 1
	panel.Parent = ctx.Gui

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = T.WinLine
	panelStroke.Thickness = 1
	panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	panelStroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(10, 6)
	title.Size = UDim2.new(1, -20, 0, 16)
	title.BackgroundTransparency = 1
	title.Font = T.Font
	title.Text = "keybind"
	title.TextSize = 12
	title.TextColor3 = T.Title
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = panel

	local titleLine = Instance.new("Frame")
	titleLine.Name = "TitleLine"
	titleLine.Position = UDim2.fromOffset(0, 26)
	titleLine.Size = UDim2.new(1, 0, 0, 1)
	titleLine.BackgroundColor3 = T.Line
	titleLine.BorderSizePixel = 0
	titleLine.Parent = panel

	-- Ui Toggle row: label on the left, key button on the right
	local row = Instance.new("Frame")
	row.Name = "UiToggleRow"
	row.Position = UDim2.fromOffset(10, 36)
	row.Size = UDim2.new(1, -20, 0, 20)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Parent = panel

	local rowLabel = Instance.new("TextLabel")
	rowLabel.Name = "Label"
	rowLabel.Size = UDim2.new(1, -66, 1, 0)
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
	keyBtn.Size = UDim2.fromOffset(60, 20)
	keyBtn.BackgroundColor3 = T.Field
	keyBtn.BorderSizePixel = 0
	keyBtn.AutoButtonColor = false
	keyBtn.Font = T.Font
	keyBtn.Text = "[None]"
	keyBtn.TextSize = 12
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

	-- Unload button
	local unloadBtn = Instance.new("TextButton")
	unloadBtn.Name = "UnloadButton"
	unloadBtn.Position = UDim2.fromOffset(10, 66)
	unloadBtn.Size = UDim2.new(1, -20, 0, 20)
	unloadBtn.BackgroundColor3 = T.Field
	unloadBtn.BorderSizePixel = 0
	unloadBtn.AutoButtonColor = false
	unloadBtn.Font = T.Font
	unloadBtn.Text = "Unload"
	unloadBtn.TextSize = 13
	unloadBtn.TextColor3 = T.Text
	unloadBtn.Parent = panel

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

	-- dock next to the window every frame: follows dragging, show / hide and its fade
	local function dock()
		local win = ctx.Window
		if not win.Parent then
			return
		end
		panel.Visible = win.Visible
		panel.GroupTransparency = win.GroupTransparency
		local ap = win.AbsolutePosition
		local as = win.AbsoluteSize
		local screen = ctx.Gui.AbsoluteSize
		local x = ap.X + as.X + GAP
		if x + PANEL_W > screen.X then
			x = ap.X - PANEL_W - GAP
		end
		panel.Position = UDim2.fromOffset(math.floor(x), math.floor(ap.Y))
	end
	dock()
	conns[#conns + 1] = RunService.RenderStepped:Connect(dock)

	local api = {}
	api.Panel = panel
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
			panel:Destroy()
		end)
	end
	return api
end

return Module
