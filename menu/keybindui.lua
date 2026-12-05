-- menu/keybindui.lua  (a module for why148.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- TWO PARTS, one module:
--   1) Settings > general: the "Ui Toggle" row (click it, press a key) and the "Unload" button.
--   2) A "keybinds" panel on the LEFT of the main window: same height as the window, draggable by its
--      top bar, it keeps its place next to the window when the window is dragged (and when you drag the
--      panel, it remembers how far from the window you put it). It lists the keybinds, e.g.
--      "Ui Toggle   [F4]". It hides / fades together with the window.
-- why148.lua loads this file from GitHub when it starts:
--   https://raw.githubusercontent.com/rreruinz/why148modulesset/main/menu/keybindui.lua
--
-- ctx (given by why148.lua):
--   ctx.Gui     the ScreenGui (the panel is parented here, not inside the window)
--   ctx.Window  the main window (CanvasGroup)
--   ctx.Body    the empty frame of Settings > general (the Ui Toggle row + Unload go here)
--   ctx.Theme   { Font, Text, TextHover, Line, Field, Danger, Bg, WinLine, Title }
--   ctx.Toggle  function() that hides / shows the window
--   ctx.Unload  function() that removes the whole window
--
-- build() returns { Panel, GetKey, SetKey, AddEntry, KeyButton, UnloadButton, Destroy }
-- Other modules can add lines to the panel:
--   local remove = ui.Modules["menu/keybindui.lua"].AddEntry("Aimbot", function() return "Q" end)

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Module = {}

local PANEL_W = 160
local BAR_H = 30
local GAP = 10

function Module.build(ctx)
	local T = ctx.Theme
	local key = nil          -- nil = no key set yet, shown as [None]
	local listening = false  -- true while the Settings row waits for the next key press
	local conns = {}
	local keyBtn = nil
	local unloadBtn = nil
	local settingsRows = {}

	local function keyText()
		if key then
			return key.Name
		end
		return "None"
	end

	---------------------------------------------------------------------
	-- the panel on the left
	---------------------------------------------------------------------
	local panel = Instance.new("CanvasGroup")
	panel.Name = "KeybindPanel"
	panel.Size = UDim2.fromOffset(PANEL_W, 300)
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

	-- top bar: drag handle + title (same look as the main window's bar)
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.Size = UDim2.new(1, 0, 0, BAR_H)
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.Active = true
	bar.Parent = panel

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(12, 0)
	title.Size = UDim2.new(1, -24, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = T.Font
	title.Text = "keybinds"
	title.TextSize = 14
	title.TextColor3 = T.Title
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = bar

	local barLine = Instance.new("Frame")
	barLine.Name = "BarLine"
	barLine.Position = UDim2.fromOffset(0, BAR_H)
	barLine.Size = UDim2.new(1, 0, 0, 1)
	barLine.BackgroundColor3 = T.Line
	barLine.BorderSizePixel = 0
	barLine.Parent = panel

	-- the list of keybinds
	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(12, BAR_H + 10)
	list.Size = UDim2.new(1, -24, 1, -(BAR_H + 20))
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = list

	local entries = {}     -- { name, getText, nameLabel, valueLabel, row }
	local entryCount = 0

	local function addEntry(name, getText)
		entryCount = entryCount + 1
		local row = Instance.new("Frame")
		row.Name = "Entry_" .. name
		row.LayoutOrder = entryCount
		row.Size = UDim2.new(1, 0, 0, 18)
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Parent = list

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(0.6, 0, 1, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = T.Font
		nameLabel.Text = name
		nameLabel.TextSize = 13
		nameLabel.TextColor3 = T.Text
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = row

		local valueLabel = Instance.new("TextLabel")
		valueLabel.AnchorPoint = Vector2.new(1, 0)
		valueLabel.Position = UDim2.new(1, 0, 0, 0)
		valueLabel.Size = UDim2.new(0.4, 0, 1, 0)
		valueLabel.BackgroundTransparency = 1
		valueLabel.Font = T.Font
		valueLabel.Text = "[" .. tostring(getText()) .. "]"
		valueLabel.TextSize = 13
		valueLabel.TextColor3 = T.TextHover
		valueLabel.TextXAlignment = Enum.TextXAlignment.Right
		valueLabel.Parent = row

		local entry = { getText = getText, valueLabel = valueLabel, row = row }
		entries[#entries + 1] = entry
		return function()
			for i = 1, #entries do
				if entries[i] == entry then
					table.remove(entries, i)
					break
				end
			end
			pcall(function()
				row:Destroy()
			end)
		end
	end

	addEntry("Ui Toggle", keyText)

	---------------------------------------------------------------------
	-- Settings > general: Ui Toggle row + Unload button
	---------------------------------------------------------------------
	local function paintKey()
		if not keyBtn then
			return
		end
		if listening then
			keyBtn.Text = "[...]"
			keyBtn.TextColor3 = T.TextHover
		else
			keyBtn.Text = "[" .. keyText() .. "]"
			keyBtn.TextColor3 = T.Text
		end
	end

	if ctx.Body then
		local row = Instance.new("Frame")
		row.Name = "UiToggleRow"
		row.Size = UDim2.new(1, 0, 0, 20)
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Parent = ctx.Body
		settingsRows[#settingsRows + 1] = row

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

		keyBtn = Instance.new("TextButton")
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

		local unloadRow = Instance.new("Frame")
		unloadRow.Name = "UnloadRow"
		unloadRow.Position = UDim2.fromOffset(0, 28)
		unloadRow.Size = UDim2.new(1, 0, 0, 20)
		unloadRow.BackgroundTransparency = 1
		unloadRow.BorderSizePixel = 0
		unloadRow.Parent = ctx.Body
		settingsRows[#settingsRows + 1] = unloadRow

		unloadBtn = Instance.new("TextButton")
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
	end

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

	---------------------------------------------------------------------
	-- docking + dragging
	---------------------------------------------------------------------
	-- offset of the panel from the window's top-left corner; starts on the left side of the window
	local offX = -(PANEL_W + GAP)
	local offY = 0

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

		-- same height as the main window
		panel.Size = UDim2.fromOffset(PANEL_W, math.floor(as.Y))

		local x = ap.X + offX
		local y = ap.Y + offY
		-- keep the title bar reachable on screen
		x = math.clamp(x, 0, math.max(0, screen.X - PANEL_W))
		y = math.clamp(y, 0, math.max(0, screen.Y - BAR_H))
		panel.Position = UDim2.fromOffset(math.floor(x), math.floor(y))

		-- keep the key texts up to date
		for i = 1, #entries do
			local e = entries[i]
			e.valueLabel.Text = "[" .. tostring(e.getText()) .. "]"
		end
	end

	local dragging = false
	local dragStart = nil
	local startOffX = 0
	local startOffY = 0

	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startOffX = offX
			startOffY = offY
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
			offX = startOffX + d.X
			offY = startOffY + d.Y
		end
	end)

	dock()
	paintKey()
	conns[#conns + 1] = RunService.RenderStepped:Connect(dock)

	local api = {}
	api.Panel = panel
	api.KeyButton = keyBtn
	api.UnloadButton = unloadBtn
	api.AddEntry = addEntry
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
		for i = 1, #settingsRows do
			pcall(function()
				settingsRows[i]:Destroy()
			end)
		end
	end
	return api
end

return Module
