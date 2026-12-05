-- misc/movements.lua  (a module for why148.lua, Misc tab)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Builds the movement features into the two boxes of the Misc tab:
--   "movement" box (ctx.Body)  : Walk Speed, Jump Power, Inf Jump, Fly, Gravity
--   "extras"   box             : Bunny Hop, No Clip, Spider Man, Float, Tickrate, then a "zhd extras"
--                                group (Zee Hood only): No Slowdown, No Jump Cooldown
--
-- Every feature is one row: [+ Name ............ switch]. Click the name to open its settings:
--   Keybind  click it, then press a key (Escape or Backspace clears it)
--   Mode     click to cycle:  Always = on while the switch is on
--                             Toggle = the keybind turns it on / off
--                             Hold   = on only while the keybind is held
--   Type     Walk Speed only (Velocity / Position / Slippery)
--   sliders  name on the left, value on the right
-- Every switch is OFF each time the script starts. Turning a feature off (or unloading) puts back
-- what it changed.
--
-- The "keybinds" panel on the left of the window lists a feature only while it is RUNNING
-- (Always = switch on, Toggle = key turned it on, Hold = key held down).
--
-- ctx (given by why148.lua): Gui, Window, Body, Theme, Toggle, Unload, Modules, Boxes
-- build() returns { Features, Destroy }

local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Module = {}

function Module.build(ctx)
	local T = ctx.Theme
	local player = Players.LocalPlayer
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local ON_COL = Color3.fromRGB(235, 235, 235)
	local SCROLL_COL = Color3.fromRGB(80, 80, 80)

	local function new(class, props, parent)
		local o = Instance.new(class)
		for k, v in pairs(props) do
			o[k] = v
		end
		if parent then
			o.Parent = parent
		end
		return o
	end

	local function lbl(parent, text, pos, size, textSize, color, align)
		return new("TextLabel", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = pos,
			Size = size,
			Font = T.Font,
			Text = text,
			TextSize = textSize,
			TextColor3 = color,
			TextXAlignment = align or Enum.TextXAlignment.Left,
		}, parent)
	end

	local function outline(obj)
		return new("UIStroke", {
			Color = T.Line,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, obj)
	end

	local running = true
	local conns = {}
	local roots = {}

	---------------------------------------------------------------------
	-- FEATURES (state)
	---------------------------------------------------------------------
	local MODES = { "Always", "Toggle", "Hold" }
	local WALK_TYPES = { "Velocity", "Position", "Slippery" }

	local DEFS = {
		{ id = "walkspeed", title = "Walk Speed", types = WALK_TYPES,
			sliders = {
				{ key = "speed", name = "Speed", min = 16, max = 250, step = 1, value = 50, fmt = "%d" },
				{ key = "slide", name = "Slide", min = 1, max = 10, step = 1, value = 4, fmt = "%d",
					show = function(f) return f.type == "Slippery" end },
			} },
		{ id = "jumppower", title = "Jump Power",
			sliders = { { key = "power", name = "Power", min = 20, max = 500, step = 5, value = 100, fmt = "%d" } } },
		{ id = "infjump", title = "Inf Jump" },
		{ id = "fly", title = "Fly",
			sliders = { { key = "speed", name = "Speed", min = 10, max = 300, step = 5, value = 60, fmt = "%d" } } },
		{ id = "gravity", title = "Gravity",
			sliders = { { key = "grav", name = "Gravity", min = 0, max = 400, step = 1, value = 60, fmt = "%d" } } },
		{ id = "bhop", title = "Bunny Hop",
			sliders = {
				{ key = "speed", name = "Max Speed", min = 16, max = 150, step = 1, value = 60, fmt = "%d" },
				{ key = "gain", name = "Gain", min = 0, max = 10, step = 1, value = 3, fmt = "%d" },
			} },
		{ id = "noclip", title = "No Clip" },
		{ id = "spider", title = "Spider Man" },
		{ id = "float", title = "Float",
			sliders = { { key = "height", name = "Height", min = 0, max = 30, step = 0.5, value = 6, fmt = "%.1f" } } },
		{ id = "tickrate", title = "Tickrate", disabled = true,
			sliders = { { key = "rate", name = "Send Rate", min = 1, max = 1000, step = 1, value = 240, fmt = "%d" } } },
		{ id = "noslow", title = "No Slowdown",
			sliders = { { key = "speed", name = "Speed", min = 8, max = 60, step = 1, value = 16, fmt = "%d" } } },
		{ id = "nojumpcd", title = "No Jump Cooldown",
			sliders = { { key = "power", name = "Power", min = 20, max = 150, step = 1, value = 50, fmt = "%d" } } },
	}

	local F = {}
	for i = 1, #DEFS do
		local d = DEFS[i]
		local vals = {}
		if d.sliders then
			for k = 1, #d.sliders do
				vals[d.sliders[k].key] = d.sliders[k].value
			end
		end
		local t = nil
		if d.types then
			t = d.types[1]
		end
		F[d.id] = {
			def = d,
			order = i,
			enabled = false,
			mode = "Always",
			key = nil,
			v = vals,
			type = t,
			toggled = false,
			held = false,
		}
	end

	local function isActive(f)
		if f.def.disabled or not f.enabled then
			return false
		end
		if f.mode == "Always" then
			return true
		end
		if f.mode == "Toggle" then
			return f.toggled
		end
		return f.held
	end

	local function keyName(f)
		if f.key then
			return f.key.Name
		end
		return "None"
	end

	local KEY_SHORT = {
		LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
		LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
		Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
	}

	local function shortKey(f)
		if not f.key then
			return "None"
		end
		return KEY_SHORT[f.key.Name] or f.key.Name
	end

	---------------------------------------------------------------------
	-- KEYBINDS PANEL (rows are added to the panel made by keybindui.lua)
	---------------------------------------------------------------------
	local hintScroll = nil
	local hintRows = {}
	local kbMod = nil
	if type(ctx.Modules) == "table" then
		kbMod = ctx.Modules["menu/keybindui.lua"]
	end
	if kbMod and kbMod.PanelBody then
		hintScroll = new("ScrollingFrame", {
			Name = "Hints",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = SCROLL_COL,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
		}, kbMod.PanelBody)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 2),
		}, hintScroll)
		roots[#roots + 1] = hintScroll
	end

	local function syncHint(f)
		if not hintScroll then
			return
		end
		local id = f.def.id
		if isActive(f) then
			local text = shortKey(f)
			if f.mode == "Always" and not f.key then
				text = "Always"
			end
			local r = hintRows[id]
			if not r then
				local row = new("Frame", {
					Name = id,
					LayoutOrder = f.order,
					Size = UDim2.new(1, -6, 0, 16),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
				}, hintScroll)
				lbl(row, f.def.title, UDim2.fromOffset(0, 0), UDim2.new(1, -44, 1, 0), 12, T.Text)
				local keyLbl = lbl(row, text, UDim2.new(1, -44, 0, 0), UDim2.new(0, 44, 1, 0), 12, T.Title,
					Enum.TextXAlignment.Right)
				r = { row = row, key = keyLbl }
				hintRows[id] = r
			end
			r.key.Text = text
		else
			if hintRows[id] then
				pcall(function()
					hintRows[id].row:Destroy()
				end)
				hintRows[id] = nil
			end
		end
	end

	---------------------------------------------------------------------
	-- CONTROLS
	---------------------------------------------------------------------
	local dragSlider = nil
	local listening = nil

	local function makeSwitch(head, disabled, onChange)
		local on = false
		local track = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(32, 16),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, head)
		outline(track)
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 3, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = T.Title,
			BorderSizePixel = 0,
		}, track)

		local function paint()
			local pos = UDim2.new(0, 3, 0.5, 0)
			local trackCol = T.Field
			local knobCol = T.Title
			if on then
				pos = UDim2.new(0, 19, 0.5, 0)
				trackCol = ON_COL
				knobCol = T.Bg
			end
			TweenService:Create(knob, FAST, { Position = pos, BackgroundColor3 = knobCol }):Play()
			TweenService:Create(track, FAST, { BackgroundColor3 = trackCol }):Play()
		end

		track.Activated:Connect(function()
			if disabled then
				return
			end
			on = not on
			paint()
			onChange(on)
		end)
	end

	-- a small button that shows a value; used for the key box and for the cycling Mode / Type
	local function makeValueButton(row, text)
		local b = new("TextButton", {
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(88, 20),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
			Font = T.Font,
			Text = text,
			TextSize = 12,
			TextColor3 = T.Text,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, row)
		local st = outline(b)
		b.MouseEnter:Connect(function()
			b.TextColor3 = T.TextHover
			st.Color = T.WinLine
		end)
		b.MouseLeave:Connect(function()
			b.TextColor3 = T.Text
			st.Color = T.Line
		end)
		return b
	end

	local function makeRow(parent, order, title)
		local row = new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		lbl(row, title, UDim2.fromOffset(0, 0), UDim2.new(1, -94, 1, 0), 12, T.Text)
		return row
	end

	local function makeCycle(parent, order, title, options, getValue, setValue)
		local row = makeRow(parent, order, title)
		local btn = makeValueButton(row, tostring(getValue()))
		btn.Activated:Connect(function()
			local idx = 1
			for i = 1, #options do
				if options[i] == getValue() then
					idx = i
				end
			end
			idx = idx + 1
			if idx > #options then
				idx = 1
			end
			setValue(options[idx])
			btn.Text = tostring(getValue())
		end)
	end

	local function makeSlider(parent, order, f, sl)
		local S = { sl = sl }
		S.row = new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		lbl(S.row, sl.name, UDim2.fromOffset(0, 0), UDim2.new(0.6, 0, 0, 16), 12, T.Text)
		local valLbl = lbl(S.row, "", UDim2.new(0.6, 0, 0, 0), UDim2.new(0.4, 0, 0, 16), 12, T.Title,
			Enum.TextXAlignment.Right)

		local track = new("Frame", {
			Position = UDim2.fromOffset(3, 21),
			Size = UDim2.new(1, -6, 0, 4),
			BackgroundColor3 = T.Line,
			BorderSizePixel = 0,
		}, S.row)
		local fill = new("Frame", {
			Size = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = ON_COL,
			BorderSizePixel = 0,
		}, track)
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(5, 12),
			BackgroundColor3 = T.TextHover,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, track)
		local hit = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(0, 14),
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, S.row)

		function S.refresh()
			local v = f.v[sl.key]
			local fr = (v - sl.min) / (sl.max - sl.min)
			fill.Size = UDim2.new(fr, 0, 1, 0)
			knob.Position = UDim2.new(fr, 0, 0.5, 0)
			valLbl.Text = string.format(sl.fmt, v)
		end

		function S.setFromX(px)
			local w = track.AbsoluteSize.X
			if w <= 0 then
				return
			end
			local fr = math.clamp((px - track.AbsolutePosition.X) / w, 0, 1)
			local v = sl.min + math.floor(fr * (sl.max - sl.min) / sl.step + 0.5) * sl.step
			f.v[sl.key] = math.clamp(v, sl.min, sl.max)
			S.refresh()
		end

		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = S
				S.setFromX(input.Position.X)
			end
		end)

		S.refresh()
		return S
	end

	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if not dragSlider then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider.setFromX(input.Position.X)
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	---------------------------------------------------------------------
	-- ONE FEATURE = a header row (name + switch) and a settings box that opens under it
	---------------------------------------------------------------------
	local function buildFeature(parent, f, order)
		local d = f.def
		local open = false

		local sec = new("Frame", {
			Name = d.id,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}, sec)

		local head = new("Frame", {
			Name = "Header",
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, sec)

		local nameBtn = new("TextButton", {
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -40, 1, 0),
			Font = T.Font,
			TextSize = 13,
			TextColor3 = T.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
		}, head)

		local function paintName()
			local prefix = "+ "
			if open then
				prefix = "- "
			end
			local suffix = ""
			if d.disabled then
				suffix = "  (disabled)"
			end
			nameBtn.Text = prefix .. d.title .. suffix
		end
		paintName()

		nameBtn.MouseEnter:Connect(function()
			nameBtn.TextColor3 = T.TextHover
		end)
		nameBtn.MouseLeave:Connect(function()
			nameBtn.TextColor3 = T.Text
		end)

		makeSwitch(head, d.disabled, function(on)
			f.enabled = on
			f.toggled = false
			f.held = false
			syncHint(f)
		end)

		-- the settings box
		local box = new("Frame", {
			Name = "Settings",
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
			Visible = false,
		}, sec)
		outline(box)
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
		}, box)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}, box)

		nameBtn.Activated:Connect(function()
			open = not open
			box.Visible = open
			paintName()
		end)

		local bn = 0
		local function boxOrder()
			bn = bn + 1
			return bn
		end

		-- keybind
		local kr = makeRow(box, boxOrder(), "Keybind")
		f.keyBtn = makeValueButton(kr, keyName(f))
		f.keyBtn.Activated:Connect(function()
			if listening then
				listening.keyBtn.Text = keyName(listening)
			end
			if listening == f then
				listening = nil
				return
			end
			listening = f
			f.keyBtn.Text = "Press a key..."
		end)

		-- mode
		makeCycle(box, boxOrder(), "Mode", MODES,
			function()
				return f.mode
			end,
			function(v)
				f.mode = v
				f.toggled = false
				f.held = false
				syncHint(f)
			end)

		-- type (Walk Speed only)
		local sliderRows = {}
		local function applyShow()
			for i = 1, #sliderRows do
				local sr = sliderRows[i]
				if sr.sl.show then
					sr.row.Visible = sr.sl.show(f) and true or false
				end
			end
		end
		if d.types then
			makeCycle(box, boxOrder(), "Type", d.types,
				function()
					return f.type
				end,
				function(v)
					f.type = v
					f.slipReset = true
					applyShow()
				end)
		end

		-- sliders
		if d.sliders then
			for i = 1, #d.sliders do
				sliderRows[#sliderRows + 1] = makeSlider(box, boxOrder(), f, d.sliders[i])
			end
		end
		applyShow()
	end

	-- a scrolling list that fills a box
	local function makeScroll(boxBody)
		local sc = new("ScrollingFrame", {
			Name = "Movements",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = SCROLL_COL,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
		}, boxBody)
		new("UIPadding", { PaddingRight = UDim.new(0, 6) }, sc)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}, sc)
		roots[#roots + 1] = sc
		return sc
	end

	local function divider(parent, order)
		new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = T.Line,
			BorderSizePixel = 0,
		}, parent)
	end

	-- adds features to a scroll list, with a thin line between two of them; returns the next order number
	local function buildGroup(scroll, ids, order)
		for k = 1, #ids do
			if k > 1 then
				order = order + 1
				divider(scroll, order)
			end
			order = order + 1
			buildFeature(scroll, F[ids[k]], order)
		end
		return order
	end

	-- where the two lists go: the "movement" box (ctx.Body) and the "extras" box of the Misc tab
	local bodyA = ctx.Body
	local bodyB = ctx.Body
	if type(ctx.Boxes) == "table" and ctx.Boxes.misc and ctx.Boxes.misc.extras then
		bodyB = ctx.Boxes.misc.extras.Body
	end

	local scrollA = makeScroll(bodyA)
	buildGroup(scrollA, { "walkspeed", "jumppower", "infjump", "fly", "gravity" }, 0)

	local scrollB = scrollA
	if bodyB ~= bodyA then
		scrollB = makeScroll(bodyB)
	end
	local ob = buildGroup(scrollB, { "bhop", "noclip", "spider", "float", "tickrate" }, 0)
	ob = ob + 1
	divider(scrollB, ob)
	ob = ob + 1
	local zl = lbl(scrollB, "zhd extras (Zee Hood only)", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 16), 11, T.Title)
	zl.LayoutOrder = ob
	buildGroup(scrollB, { "noslow", "nojumpcd" }, ob)

	---------------------------------------------------------------------
	-- KEYBINDS
	---------------------------------------------------------------------
	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input, processed)
		if not running then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		if listening then
			local f = listening
			listening = nil
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				f.key = nil
			elseif input.KeyCode ~= Enum.KeyCode.Unknown then
				f.key = input.KeyCode
			end
			f.toggled = false
			f.held = false
			f.keyBtn.Text = keyName(f)
			syncHint(f)
			return
		end

		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		for i = 1, #DEFS do
			local f = F[DEFS[i].id]
			if f.key and f.key == input.KeyCode then
				if f.mode == "Toggle" then
					f.toggled = not f.toggled
					syncHint(f)
				elseif f.mode == "Hold" then
					f.held = true
					syncHint(f)
				end
			end
		end
	end)

	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		for i = 1, #DEFS do
			local f = F[DEFS[i].id]
			if f.key and f.key == input.KeyCode and f.mode == "Hold" and f.held then
				f.held = false
				syncHint(f)
			end
		end
	end)

	---------------------------------------------------------------------
	-- THE MOVEMENT CODE
	---------------------------------------------------------------------
	local act = {}
	local lastChar = nil
	local boundHum = nil
	local humConns = {}
	local origJump = nil
	local origHip = nil
	local gravAtt = nil
	local gravVF = nil
	local flyBV = nil
	local flyBG = nil
	local flyPS = nil
	local ncParts = {}
	local slipVel = nil
	local bhopSpeed = nil
	local bhopAir = false
	local pendingJump = false
	local lastAirJump = 0
	local origCap = nil
	local lastCap = nil
	local hookOn = false
	local hookFloor = 50
	local hookInstalled = false
	local hookOld = nil
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true

	local function getChar()
		local char = player.Character
		if not char then
			return nil, nil, nil
		end
		return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
	end

	local function jumpVelocity(hum)
		if act.jumppower then
			return F.jumppower.v.power
		end
		if hum.UseJumpPower then
			if hum.JumpPower >= 1 then
				return hum.JumpPower
			end
		elseif hum.JumpHeight > 0 then
			return math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
		end
		return 50
	end

	local function jumpFloor()
		local fl = F.nojumpcd.v.power
		if act.jumppower then
			fl = math.min(fl, F.jumppower.v.power)
		end
		return fl
	end

	local function getEffects(char)
		local be = char:FindFirstChild("BodyEffects")
		if be == nil then
			local folder = workspace:FindFirstChild("Players")
			local model = nil
			if folder then
				model = folder:FindFirstChild(char.Name)
			end
			if model then
				be = model:FindFirstChild("BodyEffects")
			end
		end
		return be
	end

	local function clearSlow(char, hum)
		local be = getEffects(char)
		if be then
			local mv = be:FindFirstChild("Movement")
			if mv then
				local kids = mv:GetChildren()
				for i = 1, #kids do
					if kids[i].Name ~= "NoJumping" then
						pcall(function()
							kids[i]:Destroy()
						end)
					end
				end
			end
			local ko = be:FindFirstChild("K.O")
			if ko and ko:IsA("BoolValue") and ko.Value then
				return
			end
		end
		if hum.WalkSpeed < F.noslow.v.speed then
			hum.WalkSpeed = F.noslow.v.speed
		end
	end

	local function fixJump(char, hum)
		local be = getEffects(char)
		if be then
			local mv = be:FindFirstChild("Movement")
			if mv then
				local nj = mv:FindFirstChild("NoJumping")
				if nj then
					pcall(function()
						nj:Destroy()
					end)
				end
			end
		end
		if not hum:GetStateEnabled(Enum.HumanoidStateType.Jumping) then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		local fl = jumpFloor()
		if hum.UseJumpPower then
			if hum.JumpPower < fl then
				hum.JumpPower = fl
			end
		else
			local need = (fl * fl) / (2 * workspace.Gravity)
			if hum.JumpHeight < need then
				hum.JumpHeight = need
			end
		end
	end

	local function installHook()
		if hookInstalled then
			return
		end
		hookInstalled = true
		pcall(function()
			if type(hookmetamethod) == "function" and type(newcclosure) == "function" then
				hookOld = hookmetamethod(game, "__newindex", newcclosure(function(self, key, value)
					if hookOn and key == "JumpPower" and type(value) == "number" and typeof(self) == "Instance" then
						local ours = false
						if type(checkcaller) == "function" then
							ours = checkcaller()
						end
						if not ours and value < hookFloor and self:IsA("Humanoid") then
							value = hookFloor
						end
					end
					return hookOld(self, key, value)
				end))
			end
		end)
	end

	local function applyCap(v)
		if type(setfflag) == "function" then
			pcall(setfflag, "DFIntS2PhysicsSenderRate", tostring(v))
		end
	end

	local function flyStop(hum)
		if flyBV then
			pcall(function()
				flyBV:Destroy()
			end)
			flyBV = nil
		end
		if flyBG then
			pcall(function()
				flyBG:Destroy()
			end)
			flyBG = nil
		end
		if flyPS ~= nil and hum then
			pcall(function()
				hum.PlatformStand = flyPS
			end)
		end
		flyPS = nil
	end

	local function gravStop()
		if gravVF then
			pcall(function()
				gravVF:Destroy()
			end)
			gravVF = nil
		end
		if gravAtt then
			pcall(function()
				gravAtt:Destroy()
			end)
			gravAtt = nil
		end
	end

	local function ncRestore()
		for part, _ in pairs(ncParts) do
			if part and part.Parent then
				pcall(function()
					part.CanCollide = true
				end)
			end
		end
		ncParts = {}
	end

	local function resetCharState()
		origJump = nil
		origHip = nil
		flyBV = nil
		flyBG = nil
		flyPS = nil
		gravAtt = nil
		gravVF = nil
		ncParts = {}
		slipVel = nil
		bhopSpeed = nil
		bhopAir = false
		pendingJump = false
	end

	local function bindHum(hum)
		for i = 1, #humConns do
			pcall(function()
				humConns[i]:Disconnect()
			end)
		end
		humConns = {}
		humConns[#humConns + 1] = hum.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and act.jumppower then
				pendingJump = true
			end
		end)
		humConns[#humConns + 1] = hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
			if act.nojumpcd and hum.UseJumpPower then
				local fl = jumpFloor()
				if hum.JumpPower < fl then
					hum.JumpPower = fl
				end
			end
		end)
		humConns[#humConns + 1] = hum:GetPropertyChangedSignal("JumpHeight"):Connect(function()
			if act.nojumpcd and not hum.UseJumpPower then
				local need = (jumpFloor() ^ 2) / (2 * workspace.Gravity)
				if hum.JumpHeight < need then
					hum.JumpHeight = need
				end
			end
		end)
	end

	local function computeActive()
		local a = {}
		for i = 1, #DEFS do
			local id = DEFS[i].id
			a[id] = isActive(F[id])
		end
		act = a
		return a
	end

	-- Heartbeat: forces, fly, float, jump power, tickrate, no slowdown, no jump cooldown
	local function stepHB(dt)
		local a = computeActive()

		if a.tickrate then
			if origCap == nil then
				origCap = 15
				if type(getfflag) == "function" then
					local ok, v = pcall(getfflag, "DFIntS2PhysicsSenderRate")
					local num = tonumber(v)
					if ok and num then
						origCap = num
					end
				end
				lastCap = nil
			end
			if lastCap ~= F.tickrate.v.rate then
				lastCap = F.tickrate.v.rate
				applyCap(lastCap)
			end
		elseif origCap ~= nil then
			applyCap(origCap)
			origCap = nil
			lastCap = nil
		end

		if a.nojumpcd then
			installHook()
		end
		hookOn = a.nojumpcd
		hookFloor = jumpFloor()

		local char, hum, hrp = getChar()
		if char ~= lastChar then
			lastChar = char
			boundHum = nil
			resetCharState()
		end
		local alive = (hum ~= nil) and (hrp ~= nil) and hum.Health > 0

		if not a.noclip then
			ncRestore()
		end

		if not alive then
			flyStop(nil)
			gravStop()
			return
		end

		if hum ~= boundHum then
			boundHum = hum
			bindHum(hum)
		end

		if F.walkspeed.slipReset then
			F.walkspeed.slipReset = false
			slipVel = nil
		end

		local spaceDown = UserInputService:IsKeyDown(Enum.KeyCode.Space) or hum.Jump

		-- gravity: a force on the character that cancels the world gravity and adds the wanted one
		if a.gravity then
			if gravVF == nil or gravVF.Parent ~= hrp then
				gravStop()
				gravAtt = Instance.new("Attachment")
				gravAtt.Name = "W148GravAtt"
				gravAtt.Parent = hrp
				gravVF = Instance.new("VectorForce")
				gravVF.Name = "W148Grav"
				gravVF.Attachment0 = gravAtt
				gravVF.RelativeTo = Enum.ActuatorRelativeTo.World
				gravVF.ApplyAtCenterOfMass = true
				gravVF.Force = Vector3.new(0, 0, 0)
				gravVF.Parent = hrp
			end
			gravVF.Force = Vector3.new(0, hrp.AssemblyMass * (workspace.Gravity - F.gravity.v.grav), 0)
		elseif gravVF or gravAtt then
			gravStop()
		end

		-- jump power (the property; the real boost happens on every jump in stepPhys)
		if a.jumppower then
			if origJump == nil then
				origJump = { use = hum.UseJumpPower, power = hum.JumpPower }
			end
			hum.UseJumpPower = true
			hum.JumpPower = F.jumppower.v.power
		elseif origJump ~= nil then
			hum.UseJumpPower = origJump.use
			hum.JumpPower = origJump.power
			origJump = nil
		end

		-- float (hip height)
		if a.float then
			if origHip == nil then
				origHip = hum.HipHeight
			end
			hum.HipHeight = F.float.v.height
		elseif origHip ~= nil then
			hum.HipHeight = origHip
			origHip = nil
		end

		if a.noslow then
			clearSlow(char, hum)
		end
		if a.nojumpcd then
			fixJump(char, hum)
		end

		-- fly
		if a.fly then
			if not flyBV or flyBV.Parent ~= hrp then
				flyStop(hum)
				flyBV = Instance.new("BodyVelocity")
				flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
				flyBV.Velocity = Vector3.new(0, 0, 0)
				flyBV.Parent = hrp
				flyBG = Instance.new("BodyGyro")
				flyBG.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
				flyBG.P = 90000
				flyBG.CFrame = hrp.CFrame
				flyBG.Parent = hrp
				flyPS = hum.PlatformStand
				hum.PlatformStand = true
			end
			local cam = workspace.CurrentCamera
			if cam then
				local lv = cam.CFrame:VectorToObjectSpace(hum.MoveDirection)
				local vel = cam.CFrame.LookVector * (-lv.Z) + cam.CFrame.RightVector * lv.X
				if spaceDown then
					vel = vel + Vector3.new(0, 1, 0)
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
					or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
					vel = vel - Vector3.new(0, 1, 0)
				end
				if vel.Magnitude > 1 then
					vel = vel.Unit
				end
				flyBV.Velocity = vel * F.fly.v.speed
				local look = cam.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude > 0.01 then
					flyBG.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
				end
			end
		elseif flyBV or flyBG then
			flyStop(hum)
		end

		-- walk speed: Velocity / Slippery are set again here (the physics step also sets them)
		if a.walkspeed and not a.fly then
			local md = hum.MoveDirection
			local t = F.walkspeed.type
			if t == "Velocity" and md.Magnitude > 0.1 then
				local vel = hrp.AssemblyLinearVelocity
				local sp = F.walkspeed.v.speed
				hrp.AssemblyLinearVelocity = Vector3.new(md.X * sp, vel.Y, md.Z * sp)
			elseif t == "Slippery" and slipVel then
				local vel = hrp.AssemblyLinearVelocity
				hrp.AssemblyLinearVelocity = Vector3.new(slipVel.X, vel.Y, slipVel.Z)
			end
		end

		-- spider man: walk into a wall and climb it
		if a.spider then
			local md = hum.MoveDirection
			if md.Magnitude > 0.1 then
				rayParams.FilterDescendantsInstances = { char }
				local res = workspace:Raycast(hrp.Position, md.Unit * 3, rayParams)
				if res and res.Instance.CanCollide then
					hrp.AssemblyLinearVelocity = Vector3.new(0, 40, 0) - res.Normal * 4
					hum:ChangeState(Enum.HumanoidStateType.Climbing)
				end
			end
		end
	end

	-- Stepped (right before physics): walk speed, bunny hop, jump boost, no clip
	local function stepPhys(dt)
		local a = act
		local char, hum, hrp = getChar()
		if not char or not hum or not hrp or hum.Health <= 0 then
			return
		end

		if a.noclip then
			local parts = char:GetDescendants()
			for i = 1, #parts do
				local p = parts[i]
				if p:IsA("BasePart") and p.CanCollide then
					ncParts[p] = true
					p.CanCollide = false
				end
			end
		end

		if a.noslow then
			clearSlow(char, hum)
		end
		if a.nojumpcd then
			fixJump(char, hum)
		end

		local md = hum.MoveDirection
		local vel = hrp.AssemblyLinearVelocity
		local spaceDown = UserInputService:IsKeyDown(Enum.KeyCode.Space) or hum.Jump
		local grounded = hum.FloorMaterial ~= Enum.Material.Air

		-- walk speed
		if a.walkspeed and not a.fly then
			local t = F.walkspeed.type
			local speed = F.walkspeed.v.speed
			if t == "Slippery" then
				if slipVel == nil then
					slipVel = Vector3.new(vel.X, 0, vel.Z)
				end
				local actual = Vector3.new(vel.X, 0, vel.Z)
				if actual.Magnitude < slipVel.Magnitude * 0.5 then
					slipVel = actual
				end
				local slide = F.walkspeed.v.slide
				local target = Vector3.new(0, 0, 0)
				local rate = 10 / slide
				if md.Magnitude > 0.1 then
					target = md * speed
					rate = 12 / slide
				end
				slipVel = slipVel:Lerp(target, 1 - math.exp(-rate * dt))
				hrp.AssemblyLinearVelocity = Vector3.new(slipVel.X, vel.Y, slipVel.Z)
				vel = hrp.AssemblyLinearVelocity
			else
				slipVel = nil
				if md.Magnitude > 0.1 then
					if t == "Position" then
						local extra = math.max(0, speed - hum.WalkSpeed)
						hrp.CFrame = hrp.CFrame + md * extra * dt
					else
						hrp.AssemblyLinearVelocity = Vector3.new(md.X * speed, vel.Y, md.Z * speed)
						vel = hrp.AssemblyLinearVelocity
					end
				end
			end
		else
			slipVel = nil
		end

		-- bunny hop
		if a.bhop and not a.fly then
			if spaceDown then
				local maxSp = F.bhop.v.speed
				if bhopSpeed == nil then
					bhopSpeed = math.max(hum.WalkSpeed, 16)
				end
				if grounded then
					if bhopAir then
						bhopAir = false
						bhopSpeed = bhopSpeed + F.bhop.v.gain
					end
					hum:ChangeState(Enum.HumanoidStateType.Jumping)
				else
					bhopAir = true
				end
				if bhopSpeed > maxSp then
					bhopSpeed = maxSp
				end
				if md.Magnitude > 0.1 then
					local cv = hrp.AssemblyLinearVelocity
					local curH = Vector3.new(cv.X, 0, cv.Z)
					local target = md.Unit * bhopSpeed
					local newH = curH:Lerp(target, 1 - math.exp(-10 * dt))
					hrp.AssemblyLinearVelocity = Vector3.new(newH.X, cv.Y, newH.Z)
				end
			else
				bhopSpeed = nil
				bhopAir = false
			end
		else
			bhopSpeed = nil
			bhopAir = false
		end

		-- jump power: add the jump speed itself right after a jump started
		if pendingJump then
			pendingJump = false
			if a.jumppower then
				local cv = hrp.AssemblyLinearVelocity
				hrp.AssemblyLinearVelocity = Vector3.new(cv.X, F.jumppower.v.power, cv.Z)
			end
		end
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
		if running then
			pcall(stepHB, dt)
		end
	end)

	conns[#conns + 1] = RunService.Stepped:Connect(function(_, dt)
		if running then
			pcall(stepPhys, dt)
		end
	end)

	-- inf jump: a REAL jump in mid air
	conns[#conns + 1] = UserInputService.JumpRequest:Connect(function()
		if not running or not act.infjump then
			return
		end
		local now = os.clock()
		if now - lastAirJump < 0.12 then
			return
		end
		local _, hum, hrp = getChar()
		if not hum or not hrp or hum.Health <= 0 then
			return
		end
		if hum.FloorMaterial ~= Enum.Material.Air then
			return
		end
		lastAirJump = now
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		local vel = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(vel.X, jumpVelocity(hum), vel.Z)
	end)

	---------------------------------------------------------------------
	-- API
	---------------------------------------------------------------------
	local api = {}
	api.Features = F
	function api.Destroy()
		if not running then
			return
		end
		-- switch everything off and put the original values back
		for i = 1, #DEFS do
			local f = F[DEFS[i].id]
			f.enabled = false
			f.toggled = false
			f.held = false
			pcall(syncHint, f)
		end
		pcall(stepHB, 0.016)
		hookOn = false
		running = false
		for i = 1, #humConns do
			pcall(function()
				humConns[i]:Disconnect()
			end)
		end
		humConns = {}
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		for i = 1, #roots do
			pcall(function()
				roots[i]:Destroy()
			end)
		end
		roots = {}
	end
	return api
end

return Module
