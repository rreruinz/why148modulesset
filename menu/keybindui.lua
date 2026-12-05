-- keybindui.lua  (repo: rreruinz/why148modulesset, path: menu/keybindui.lua)
-- Roblox Lua. ASCII only, conservative syntax (no += and no continue).
--
-- The small "keybinds" panel from the screenshot, without the heart and with NOTHING in it yet.
-- why148.lua downloads this file and calls  new(ctx)  once. ctx = { Gui, Window, UI, Theme }.
--
--   * dark card with a thin border, the title "keybinds" and a line under it
--   * drag it by the title; it stays on the screen
--   * empty list under the title. Rows are added later from other modules:
--
--       local kb = ui.Modules.keybindui
--       kb:AddRow("aimbot", "aimbot", "hold", "m4")        -- id, name, mode, key text
--       kb:SetRow("aimbot", { key = "m5" })                -- change any part of a row
--       kb:RemoveRow("aimbot")
--       kb:Clear()
--       kb:Show()   kb:Hide()   kb:Toggle()   kb:IsVisible()
--       kb:Destroy()
--
--     Each row shows the name on the left and  [mode] [key]  on the right, like the screenshot.

local KeybindUI = {}

function KeybindUI.new(ctx)
	ctx = ctx or {}
	local T = ctx.Theme or {}

	local Players = game:GetService("Players")
	local UserInputService = game:GetService("UserInputService")
	local TweenService = game:GetService("TweenService")

	-- colours: the same ones as the main window (taken from ctx.Theme, with fallbacks)
	local BG = T.WIN_BG or Color3.fromRGB(12, 12, 12)
	local LINE = T.WIN_LINE or Color3.fromRGB(52, 52, 52)
	local HEAD_LINE = T.BAR_LINE or Color3.fromRGB(38, 38, 38)
	local TITLE_COL = T.TITLE_COL or Color3.fromRGB(235, 235, 235)
	local NAME_COL = T.TAB_OFF or Color3.fromRGB(176, 176, 176)
	local KEY_COL = T.TAB_ON or Color3.fromRGB(255, 255, 255)
	local DIM_COL = Color3.fromRGB(110, 110, 118)
	local ACCENT = T.ACCENT or Color3.fromRGB(150, 130, 220)
	local FONT = T.FONT or Enum.Font.Arial

	local PANEL_W = 190
	local HEAD_H = 26
	local ROW_H = 18
	local ROW_GAP = 2
	local PAD = 10

	-- the gui the panel lives in: the main script's ScreenGui, or its own when run on its own
	local gui = ctx.Gui
	local ownGui = false
	if gui == nil then
		local parent = nil
		local ok, h = pcall(function()
			return gethui and gethui()
		end)
		if ok and h then
			parent = h
		else
			parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		end
		gui = Instance.new("ScreenGui")
		gui.Name = "why148Keybinds"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 999
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = parent
		ownGui = true
	end

	local old = gui:FindFirstChild("Keybinds")
	if old then
		old:Destroy()
	end

	local conns = {}
	local visible = true
	local token = 0
	local self = {}

	---------------------------------------------------------------------
	-- THE PANEL (a canvas group so the whole thing fades in / out together)
	---------------------------------------------------------------------
	local panel = Instance.new("CanvasGroup")
	panel.Name = "Keybinds"
	panel.Position = UDim2.new(0, 24, 0.5, -60)
	panel.Size = UDim2.fromOffset(PANEL_W, HEAD_H + 14)
	panel.BackgroundColor3 = BG
	panel.BorderSizePixel = 0
	panel.GroupTransparency = 1
	panel.ZIndex = 5
	panel.Parent = gui

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = LINE
	panelStroke.Thickness = 1
	panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	panelStroke.Parent = panel

	-- the title bar (also the drag handle)
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.Size = UDim2.new(1, 0, 0, HEAD_H)
	head.BackgroundTransparency = 1
	head.BorderSizePixel = 0
	head.Active = true
	head.Parent = panel

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(PAD, 0)
	title.Size = UDim2.new(1, -PAD * 2, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = FONT
	title.Text = "keybinds"
	title.TextSize = 13
	title.TextColor3 = TITLE_COL
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = head

	local headLine = Instance.new("Frame")
	headLine.Name = "HeadLine"
	headLine.Position = UDim2.fromOffset(0, HEAD_H)
	headLine.Size = UDim2.new(1, 0, 0, 1)
	headLine.BackgroundColor3 = HEAD_LINE
	headLine.BorderSizePixel = 0
	headLine.Parent = panel

	-- the list of rows (empty for now)
	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(PAD, HEAD_H + 7)
	list.Size = UDim2.new(1, -PAD * 2, 1, -(HEAD_H + 7))
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, ROW_GAP)
	listLayout.Parent = list

	---------------------------------------------------------------------
	-- ROWS
	---------------------------------------------------------------------
	local rows = {}      -- [id] = { frame, name, mode, key, data }
	local order = {}     -- ids in the order they were added
	local counter = 0

	-- the panel is as tall as its rows
	local function relayout()
		local n = #order
		local h = HEAD_H + 7 + 7
		if n > 0 then
			h = h + n * ROW_H + (n - 1) * ROW_GAP
		end
		panel.Size = UDim2.fromOffset(PANEL_W, h)
	end
	relayout()

	local function modeColor(mode)
		if mode == "always" then
			return KEY_COL
		end
		return ACCENT
	end

	local function keyColor(key)
		if key == "none" or key == "None" or key == "" then
			return DIM_COL
		end
		return KEY_COL
	end

	-- puts the texts / colours of a row from its data
	local function paintRow(r)
		r.name.Text = r.data.name
		r.mode.Text = "[" .. r.data.mode .. "]"
		r.mode.TextColor3 = modeColor(r.data.mode)
		r.key.Text = "[" .. r.data.key .. "]"
		r.key.TextColor3 = keyColor(r.data.key)
	end

	local function textLabel(parent, size)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = FONT
		l.TextSize = 13
		l.Size = size
		l.Parent = parent
		return l
	end

	function self:AddRow(id, name, mode, key)
		if type(id) ~= "string" then
			return
		end
		if rows[id] then
			self:SetRow(id, { name = name, mode = mode, key = key })
			return
		end
		counter = counter + 1

		local frame = Instance.new("Frame")
		frame.Name = id
		frame.LayoutOrder = counter
		frame.Size = UDim2.new(1, 0, 0, ROW_H)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Parent = list

		local nameLabel = textLabel(frame, UDim2.new(0.5, 0, 1, 0))
		nameLabel.Name = "Name"
		nameLabel.TextColor3 = NAME_COL
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left

		-- [mode] [key] lined up on the right
		local chips = Instance.new("Frame")
		chips.Name = "Chips"
		chips.AnchorPoint = Vector2.new(1, 0)
		chips.Position = UDim2.new(1, 0, 0, 0)
		chips.Size = UDim2.fromOffset(0, ROW_H)
		chips.AutomaticSize = Enum.AutomaticSize.X
		chips.BackgroundTransparency = 1
		chips.BorderSizePixel = 0
		chips.Parent = frame

		local chipLayout = Instance.new("UIListLayout")
		chipLayout.FillDirection = Enum.FillDirection.Horizontal
		chipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		chipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
		chipLayout.Padding = UDim.new(0, 6)
		chipLayout.Parent = chips

		local modeLabel = textLabel(chips, UDim2.fromOffset(0, ROW_H))
		modeLabel.Name = "Mode"
		modeLabel.LayoutOrder = 1
		modeLabel.AutomaticSize = Enum.AutomaticSize.X

		local keyLabel = textLabel(chips, UDim2.fromOffset(0, ROW_H))
		keyLabel.Name = "Key"
		keyLabel.LayoutOrder = 2
		keyLabel.AutomaticSize = Enum.AutomaticSize.X

		local r = {
			frame = frame,
			name = nameLabel,
			mode = modeLabel,
			key = keyLabel,
			data = {
				name = tostring(name or id),
				mode = tostring(mode or "hold"),
				key = tostring(key or "none"),
			},
		}
		rows[id] = r
		order[#order + 1] = id
		paintRow(r)
		relayout()
	end

	-- changes any part of a row: kb:SetRow("aimbot", { name = "...", mode = "toggle", key = "m5" })
	function self:SetRow(id, changes)
		local r = rows[id]
		if r == nil or type(changes) ~= "table" then
			return
		end
		if changes.name ~= nil then
			r.data.name = tostring(changes.name)
		end
		if changes.mode ~= nil then
			r.data.mode = tostring(changes.mode)
		end
		if changes.key ~= nil then
			r.data.key = tostring(changes.key)
		end
		paintRow(r)
	end

	function self:RemoveRow(id)
		local r = rows[id]
		if r == nil then
			return
		end
		rows[id] = nil
		for i = 1, #order do
			if order[i] == id then
				table.remove(order, i)
				break
			end
		end
		r.frame:Destroy()
		relayout()
	end

	function self:Clear()
		for id, r in pairs(rows) do
			r.frame:Destroy()
		end
		rows = {}
		order = {}
		relayout()
	end

	---------------------------------------------------------------------
	-- SHOW / HIDE
	---------------------------------------------------------------------
	local SHOW_TWEEN = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local HIDE_TWEEN = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	function self:Show()
		visible = true
		token = token + 1
		panel.Visible = true
		TweenService:Create(panel, SHOW_TWEEN, { GroupTransparency = 0 }):Play()
	end

	function self:Hide()
		visible = false
		token = token + 1
		local tk = token
		TweenService:Create(panel, HIDE_TWEEN, { GroupTransparency = 1 }):Play()
		task.delay(HIDE_TWEEN.Time + 0.02, function()
			if tk == token then
				panel.Visible = false
			end
		end)
	end

	function self:Toggle()
		if visible then
			self:Hide()
		else
			self:Show()
		end
	end

	function self:IsVisible()
		return visible
	end

	---------------------------------------------------------------------
	-- DRAG (by the title bar), kept inside the screen
	---------------------------------------------------------------------
	do
		local dragging = false
		local dragStart = nil
		local startAbs = nil

		head.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startAbs = panel.AbsolutePosition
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
				local vp = gui.AbsoluteSize
				local sz = panel.AbsoluteSize
				local x = math.clamp(startAbs.X + d.X, 0, math.max(0, vp.X - sz.X))
				local y = math.clamp(startAbs.Y + d.Y, 0, math.max(0, vp.Y - sz.Y))
				panel.Position = UDim2.fromOffset(x, y)
			end
		end)
	end

	function self:Destroy()
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		pcall(function()
			panel:Destroy()
		end)
		if ownGui then
			pcall(function()
				gui:Destroy()
			end)
		end
	end

	self.Panel = panel
	self.List = list

	-- fade in
	TweenService:Create(panel, SHOW_TWEEN, { GroupTransparency = 0 }):Play()

	return self
end

return KeybindUI
