-- misc/movements.lua  (a module for why148.lua, Misc tab)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Builds the movement features into the two boxes of the Misc tab:
--   "movement" box (ctx.Body)  : Walk Speed, Jump Power, Inf Jump, Fly, Gravity
--   "extras"   box             : Bunny Hop, No Clip, Spider Man, Float, then a "zhd extras"
--                                group (Zee Hood only): No Slowdown, No Jump Cooldown
--
-- LOOK (matches the example menus): every row is  label ............ [key] (cog) [box]
--   * [key]  shows [none] (dim) until you set one, then [m4] style in white. Click it, press a key
--            (Escape / Backspace clears it).
--   * (cog)  opens a floating pop-out next to it with the rest of the settings. The pop-out fades and grows
--            in from the cog and fades out again. Click the cog again, click anywhere else, press Escape or
--            hide the window to close it. The cog is drawn from 8 identical teeth turned around its middle,
--            so it is perfectly even.
--   * [box]  the small square: lit = on (fades in and out)
--   * the main slider is its own row under the name:  label ............ < [ 100 ] >
--            the number sits in its own small box between two arrows, close together.
--            - click an arrow (hold to repeat)
--            - drag the number left / right to scrub it
--            - CLICK the number (without dragging) to type a value: Enter or clicking away confirms,
--              Escape cancels. The value is rounded to the step and kept inside the min / max.
--   * drop-downs are boxed with a small filled triangle; the open list slides open and pushes the rows below
--     it down smoothly.
--   * the arrows and triangles are drawn from 1px rows, so they stay crisp with the pixel font.
--   * a feature with  disabled = true  would be dimmed under a cover and could not be used (none right now).
--   * the pop-out holds:
--       Type     Walk Speed only (Velocity / Position / Slippery), a drop-down
--       sliders  any other sliders of the feature
--       Mode     drop-down:  Always = on while the box is ticked
--                            Toggle = the key turns it on / off
--                            Hold   = on only while the key is held
-- Every box is unticked each time the script starts. Unticking a feature (or unloading) puts back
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
	local SMOOTH = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)   -- things opening / growing
	local SOFT_OUT = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.In)  -- things closing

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

	-- plays a tween
	local function tw(obj, info, props)
		TweenService:Create(obj, info, props):Play()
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

	-- "[m4]" style: lower case, in brackets
	local function keyName(f)
		if f.key then
			return "[" .. string.lower(shortKey(f)) .. "]"
		end
		return "[none]"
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
	-- LOOK
	---------------------------------------------------------------------
	local ACCENT = Color3.fromRGB(235, 235, 235)   -- the colour of a ticked box / highlights (change it here)
	local ACC_LIGHT = Color3.fromRGB(255, 255, 255)
	local ACC_DARK = Color3.fromRGB(150, 150, 150)
	local POP_BG = Color3.fromRGB(16, 16, 16)
	local POP_LINE = Color3.fromRGB(70, 70, 70)
	local ROW = 20            -- height of a row
	local LBL = 13            -- text size of every row label
	local FEATURE_GAP = 9     -- space between two features
	local ROW_GAP = 3         -- space between the rows of one feature
	local POP_W = 212
	local POP_FROM = 0.94     -- the pop-out grows from this size to 1 when it opens
	local GuiService = game:GetService("GuiService")
	local listening = nil
	local holdToken = 0
	local scrub = nil
	local openPop = nil

	-- where the pointer is, in the same space as AbsolutePosition (the gui ignores the top inset)
	local function pointerPos(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			local inset = GuiService:GetGuiInset()
			return Vector2.new(input.Position.X + inset.X, input.Position.Y + inset.Y)
		end
		return UserInputService:GetMouseLocation()
	end

	local function inRect(obj, p)
		local a = obj.AbsolutePosition
		local s = obj.AbsoluteSize
		return p.X >= a.X - 1 and p.X <= a.X + s.X + 1 and p.Y >= a.Y - 1 and p.Y <= a.Y + s.Y + 1
	end

	-- true when the click is on obj. The mouse position can be shifted by the top bar (GuiInset) compared with
	-- AbsolutePosition depending on how the gui was made, so every possible space is tried.
	local function pointerOver(obj, input)
		local inset = GuiService:GetGuiInset()
		local ip = Vector2.new(input.Position.X, input.Position.Y)
		if input.UserInputType == Enum.UserInputType.Touch then
			return inRect(obj, ip) or inRect(obj, ip + inset)
		end
		local m = UserInputService:GetMouseLocation()
		return inRect(obj, m) or inRect(obj, m - inset) or inRect(obj, ip) or inRect(obj, ip + inset)
	end

	-- false when the object or any parent up to the gui is hidden (tab switched, window hidden)
	local function isShown(obj)
		local o = obj
		while o and o ~= ctx.Gui do
			if o:IsA("GuiObject") and not o.Visible then
				return false
			end
			o = o.Parent
		end
		return o ~= nil
	end

	-- a small filled triangle built from 1px rows, so it stays crisp with the pixel font.
	-- dir = "up" / "down" / "left" / "right", base = the long side in px (odd number). Returns holder, paint(colour).
	local function makeTriangle(parent, dir, base)
		local depth = (base + 1) / 2
		local w = base
		local h = depth
		if dir == "left" or dir == "right" then
			w = depth
			h = base
		end
		local holder = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		local bits = {}
		for i = 0, depth - 1 do
			local len = base - 2 * i          -- long side of this row, shrinking toward the point
			local f = nil
			if dir == "down" then
				f = new("Frame", { Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(len, 1) }, holder)
			elseif dir == "up" then
				f = new("Frame", { Position = UDim2.fromOffset(i, depth - 1 - i), Size = UDim2.fromOffset(len, 1) }, holder)
			elseif dir == "right" then
				f = new("Frame", { Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(1, len) }, holder)
			else
				f = new("Frame", { Position = UDim2.fromOffset(depth - 1 - i, i), Size = UDim2.fromOffset(1, len) }, holder)
			end
			f.BackgroundColor3 = T.Text
			f.BorderSizePixel = 0
			bits[#bits + 1] = f
		end
		local function paint(c)
			for i = 1, #bits do
				bits[i].BackgroundColor3 = c
			end
		end
		return holder, paint
	end

	---------------------------------------------------------------------
	-- POP-OUTS: one floating panel per feature, opened by its cog. Only one is open at a time.
	-- It lives in the gui (not in the scrolling list), so nothing can cut it off.
	-- Opening: it fades in while it grows from POP_FROM to full size, growing out of the corner that is
	-- level with the cog. Closing: the same, backwards, and only then is it hidden.
	---------------------------------------------------------------------
	local function closePop()
		if openPop then
			local p = openPop
			openPop = nil
			p.setActive(false)
			p.token = p.token + 1
			local tk = p.token
			tw(p.frame, SOFT_OUT, { GroupTransparency = 1 })
			tw(p.scale, SOFT_OUT, { Scale = POP_FROM })
			task.delay(SOFT_OUT.Time + 0.02, function()
				if p.token == tk and openPop ~= p then
					p.frame.Visible = false
				end
			end)
		end
	end

	-- right edge level with the cog, just under it; flips above the cog when there is no room below.
	-- The frame is anchored at that right edge, so the grow animation comes out of the cog's corner.
	local function placePop(p)
		local vp = ctx.Gui.AbsoluteSize
		local a = p.anchor.AbsolutePosition
		local sz = p.anchor.AbsoluteSize
		local sc = p.scale.Scale
		if sc < 0.2 then
			sc = 1
		end
		local fh = p.frame.AbsoluteSize.Y / sc     -- the full height (without the grow animation)
		local x = a.X + sz.X
		if x > vp.X - 4 then
			x = vp.X - 4
		end
		if x - POP_W < 4 then
			x = 4 + POP_W
		end
		local y = a.Y + sz.Y + 6
		local below = true
		if y + fh > vp.Y - 4 then
			y = a.Y - 6
			below = false
			if y - fh < 4 then
				y = 4 + fh
			end
		end
		if below then
			p.frame.AnchorPoint = Vector2.new(1, 0)
		else
			p.frame.AnchorPoint = Vector2.new(1, 1)
		end
		p.frame.Position = UDim2.fromOffset(x, y)
	end

	local function openPopFor(p)
		if openPop == p then
			closePop()
			return
		end
		closePop()
		openPop = p
		p.token = p.token + 1
		p.scale.Scale = POP_FROM
		p.frame.GroupTransparency = 1
		p.frame.Visible = true
		placePop(p)
		tw(p.frame, SMOOTH, { GroupTransparency = 0 })
		tw(p.scale, SMOOTH, { Scale = 1 })
		p.setActive(true)
	end

	-- click outside closes it; so does Escape (handled in the key handler below) and hiding the window
	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
		if not openPop then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if pointerOver(openPop.frame, input) or pointerOver(openPop.anchor, input) then
			return
		end
		closePop()
	end)

	-- follow the cog while the window is dragged or the list is scrolled
	conns[#conns + 1] = RunService.RenderStepped:Connect(function()
		if not openPop then
			return
		end
		local p = openPop
		if not isShown(p.anchor) then
			closePop()
			return
		end
		local sa = p.scroll.AbsolutePosition
		local ss = p.scroll.AbsoluteSize
		local ac = p.anchor.AbsolutePosition + p.anchor.AbsoluteSize / 2
		if ac.Y < sa.Y or ac.Y > sa.Y + ss.Y then
			closePop()
			return
		end
		placePop(p)
	end)

	conns[#conns + 1] = ctx.Window:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
		if ctx.Window.GroupTransparency > 0.05 then
			closePop()
		end
	end)

	---------------------------------------------------------------------
	-- small controls
	---------------------------------------------------------------------
	-- the square at the right of a feature. The gradient fill fades in / out, so ticking it is smooth.
	local function makeCheck(row, disabled, onChange)
		local on = false
		local box = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, row)
		local st = outline(box)
		local fill = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, box)
		new("UIGradient", {
			Color = ColorSequence.new(ACC_LIGHT, ACC_DARK),
			Rotation = 90,
		}, fill)
		local function paint()
			if on then
				tw(fill, FAST, { BackgroundTransparency = 0 })
				tw(st, FAST, { Color = ACCENT })
			else
				tw(fill, FAST, { BackgroundTransparency = 1 })
				tw(st, FAST, { Color = T.Line })
			end
		end
		box.MouseEnter:Connect(function()
			if not on then
				tw(st, FAST, { Color = T.WinLine })
			end
		end)
		box.MouseLeave:Connect(paint)
		box.Activated:Connect(function()
			if disabled then
				return
			end
			on = not on
			paint()
			onChange(on)
		end)
	end

	-- a plain row: label on the left (the controls go on the right)
	local function makeRow(parent, order, title)
		local row = new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		lbl(row, title, UDim2.fromOffset(0, 0), UDim2.new(1, -90, 1, 0), LBL, T.Text)
		return row
	end

	-- a small boxed triangle button; holding it repeats (and speeds up after a while)
	local function makeArrow(parent, dir, x, onStep)
		local b = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(x, 2),
			Size = UDim2.fromOffset(16, ROW - 4),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, parent)
		local st = outline(b)
		local _, paintTri = makeTriangle(b, dir, 5)
		b.MouseEnter:Connect(function()
			paintTri(T.TextHover)
			tw(st, FAST, { Color = T.WinLine })
		end)
		b.MouseLeave:Connect(function()
			paintTri(T.Text)
			tw(st, FAST, { Color = T.Line })
			holdToken = holdToken + 1
		end)
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				holdToken = holdToken + 1
				local mine = holdToken
				onStep(1)
				task.spawn(function()
					task.wait(0.35)
					local n = 0
					while running and holdToken == mine do
						n = n + 1
						local mult = 1
						if n > 25 then
							mult = 5
						end
						onStep(mult)
						task.wait(0.04)
					end
				end)
			end
		end)
		b.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				holdToken = holdToken + 1
			end
		end)
		return b
	end

	-- slider row:  name ............ < [ 100 ] >
	--   the number has its own box between the two arrows (the arrows sit close to it)
	--   drag the number to scrub it, click it (without dragging) to type a value
	local ARROW_W = 16
	local VAL_W = 40
	local PART_GAP = 2

	local function makeStepper(parent, order, f, sl)
		local S = { sl = sl }
		S.row = makeRow(parent, order, sl.name)

		local grpW = ARROW_W * 2 + VAL_W + PART_GAP * 2
		local grp = new("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.fromOffset(grpW, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, S.row)

		-- the number box (same look as the arrows)
		local valBtn = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(ARROW_W + PART_GAP, 2),
			Size = UDim2.fromOffset(VAL_W, ROW - 4),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, grp)
		local valStroke = outline(valBtn)
		local valLbl = lbl(valBtn, "", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), LBL - 1, T.TextHover,
			Enum.TextXAlignment.Center)

		-- the typing box (only shown while you edit the number)
		local editing = false
		local editBox = new("TextBox", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Font = T.Font,
			Text = "",
			TextSize = LBL - 1,
			TextColor3 = ACC_LIGHT,
			ClearTextOnFocus = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			Visible = false,
			ZIndex = 3,
		}, valBtn)

		local over = false
		local function paintVal()
			if editing then
				tw(valStroke, FAST, { Color = ACCENT })
				valLbl.TextColor3 = ACC_LIGHT
			elseif over then
				tw(valStroke, FAST, { Color = T.WinLine })
				valLbl.TextColor3 = ACC_LIGHT
			else
				tw(valStroke, FAST, { Color = T.Line })
				valLbl.TextColor3 = T.TextHover
			end
		end
		valBtn.MouseEnter:Connect(function()
			over = true
			paintVal()
		end)
		valBtn.MouseLeave:Connect(function()
			over = false
			paintVal()
		end)

		function S.refresh()
			valLbl.Text = string.format(sl.fmt, f.v[sl.key])
		end

		function S.setValue(v)
			v = sl.min + math.floor((v - sl.min) / sl.step + 0.5) * sl.step
			f.v[sl.key] = math.clamp(v, sl.min, sl.max)
			S.refresh()
		end

		function S.beginEdit()
			if editing then
				return
			end
			editing = true
			editBox.Text = string.format(sl.fmt, f.v[sl.key])
			valLbl.Visible = false
			editBox.Visible = true
			paintVal()
			editBox:CaptureFocus()
			-- everything is selected, so typing replaces the number
			editBox.SelectionStart = 1
			editBox.CursorPosition = #editBox.Text + 1
		end

		-- only digits, a dot and a minus sign can be typed
		editBox:GetPropertyChangedSignal("Text"):Connect(function()
			local cleaned = string.gsub(editBox.Text, "[^%d%.%-]", "")
			if cleaned ~= editBox.Text then
				editBox.Text = cleaned
			end
		end)

		-- Enter or clicking away confirms, Escape cancels
		editBox.FocusLost:Connect(function(enterPressed, input)
			if not editing then
				return
			end
			editing = false
			local cancelled = (input ~= nil and input.KeyCode == Enum.KeyCode.Escape)
			if not cancelled then
				local n = tonumber(editBox.Text)
				if n ~= nil then
					S.setValue(n)
				end
			end
			editBox.Visible = false
			valLbl.Visible = true
			S.refresh()
			paintVal()
		end)

		function S.isEditing()
			return editing
		end

		local function bump(dir, mult)
			S.setValue(f.v[sl.key] + dir * sl.step * mult)
		end

		makeArrow(grp, "left", 0, function(m)
			bump(-1, m)
		end)
		makeArrow(grp, "right", ARROW_W + PART_GAP + VAL_W + PART_GAP, function(m)
			bump(1, m)
		end)

		-- press on the number: it scrubs when the pointer moves, and opens the editor when it does not
		valBtn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				if editing then
					return
				end
				scrub = { S = S, x = input.Position.X, v = f.v[sl.key], moved = false }
			end
		end)

		S.refresh()
		return S
	end

	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if not scrub then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			local dx = input.Position.X - scrub.x
			-- a few pixels of movement turn the click into a drag
			if not scrub.moved and math.abs(dx) >= 3 then
				scrub.moved = true
			end
			if scrub.moved then
				local sl = scrub.S.sl
				-- the whole range takes about 200 pixels, but never slower than a step every 3 pixels
				local steps = (sl.max - sl.min) / sl.step
				local perPx = math.max(steps / 200, 1 / 3)
				local delta = math.floor(dx * perPx)
				scrub.S.setValue(scrub.v + delta * sl.step)
			end
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			local s = scrub
			scrub = nil
			-- released without moving: it was a click, so the number can be typed
			if s and not s.moved then
				s.S.beginEdit()
			end
		end
	end)

	-- drop-down row: the list slides open under the box and pushes the rows below it down
	local function makeDropdown(parent, order, title, options, getValue, setValue)
		local OPT = 19
		local listH = #options * OPT + 4
		local row = makeRow(parent, order, title)
		local open = false
		local token = 0

		local btn = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 1),
			Size = UDim2.fromOffset(112, ROW - 2),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, row)
		local st = outline(btn)
		local valLbl = lbl(btn, "", UDim2.fromOffset(7, 0), UDim2.new(1, -26, 1, 0), LBL - 1, T.TextHover)

		-- the little filled triangle at the right of the box (points down; up while the list is open)
		local triHolder = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.fromOffset(14, 10),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, btn)
		local triDown, paintDown = makeTriangle(triHolder, "down", 7)
		local triUp, paintUp = makeTriangle(triHolder, "up", 7)
		triUp.Visible = false

		local list = new("Frame", {
			Position = UDim2.new(1, -112, 0, ROW + 1),
			Size = UDim2.fromOffset(112, 0),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Visible = false,
			ZIndex = 3,
		}, row)
		outline(list)

		local optBtns = {}
		local function paintOptions()
			valLbl.Text = tostring(getValue())
			for i = 1, #optBtns do
				if options[i] == getValue() then
					optBtns[i].TextColor3 = ACC_LIGHT
				else
					optBtns[i].TextColor3 = T.Text
				end
			end
		end

		-- the list grows (and the row with it) in one smooth move; closing is the same backwards
		local function setOpen(o)
			open = o
			token = token + 1
			local tk = token
			triDown.Visible = not o
			triUp.Visible = o
			if o then
				list.Visible = true
				tw(list, SMOOTH, { Size = UDim2.fromOffset(112, listH) })
				tw(row, SMOOTH, { Size = UDim2.new(1, 0, 0, ROW + 1 + listH) })
			else
				tw(list, SOFT_OUT, { Size = UDim2.fromOffset(112, 0) })
				tw(row, SOFT_OUT, { Size = UDim2.new(1, 0, 0, ROW) })
				task.delay(SOFT_OUT.Time + 0.02, function()
					if token == tk then
						list.Visible = false
					end
				end)
			end
		end

		for i = 1, #options do
			local ob = new("TextButton", {
				AutoButtonColor = false,
				Position = UDim2.fromOffset(2, 2 + (i - 1) * OPT),
				Size = UDim2.new(1, -4, 0, OPT),
				BackgroundColor3 = T.Line,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Font = T.Font,
				Text = options[i],
				TextSize = LBL - 1,
				TextColor3 = T.Text,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 4,
			}, list)
			new("UIPadding", { PaddingLeft = UDim.new(0, 5) }, ob)
			optBtns[i] = ob
			ob.MouseEnter:Connect(function()
				tw(ob, FAST, { BackgroundTransparency = 0 })
			end)
			ob.MouseLeave:Connect(function()
				tw(ob, FAST, { BackgroundTransparency = 1 })
			end)
			ob.Activated:Connect(function()
				setValue(options[i])
				paintOptions()
				setOpen(false)
			end)
		end

		btn.MouseEnter:Connect(function()
			tw(st, FAST, { Color = T.WinLine })
			paintDown(T.TextHover)
			paintUp(T.TextHover)
		end)
		btn.MouseLeave:Connect(function()
			tw(st, FAST, { Color = T.Line })
			paintDown(T.Text)
			paintUp(T.Text)
		end)
		btn.Activated:Connect(function()
			setOpen(not open)
		end)

		paintOptions()
		return row
	end

	-- a cog: 8 identical teeth around a round body with a hole in the middle (18 x 18).
	-- Every tooth sits in its own square holder that is turned around the middle of the cog (holder angle =
	-- 0, 45, 90 ... degrees), so all 8 are exact copies of each other, evenly spaced, with no rounding in
	-- their positions. The teeth have softly rounded corners.
	-- returns the button and a paint(colour) function (the colour fades)
	local function makeGear(parent, xOff)
		local btn = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, xOff, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		local parts = {}
		local TEETH = 8
		for i = 0, TEETH - 1 do
			local holder = new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(18, 18),
				Rotation = i * (360 / TEETH),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, btn)
			local tooth = new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 0),
				Size = UDim2.fromOffset(4, 5),
				BackgroundColor3 = T.Title,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, holder)
			new("UICorner", { CornerRadius = UDim.new(0, 1) }, tooth)
			parts[#parts + 1] = tooth
		end
		local disc = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = T.Title,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, btn)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, disc)
		parts[#parts + 1] = disc
		local hole = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(6, 6),
			BackgroundColor3 = T.Bg,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, btn)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, hole)
		local function paint(c)
			for i = 1, #parts do
				tw(parts[i], FAST, { BackgroundColor3 = c })
			end
		end
		return btn, paint
	end

	-- the [key] text: dim "[none]" until a key is set, then white "[m4]"
	local function refreshKey(f)
		f.keyBtn.Text = keyName(f)
		if f.key then
			f.keyBtn.TextColor3 = T.TextHover
		else
			f.keyBtn.TextColor3 = T.Title
		end
	end

	---------------------------------------------------------------------
	-- ONE FEATURE:  name ........ [key]  (cog)  [box]
	--   the main slider is its own row under it; the cog pops out Type, the other sliders and Mode
	--   a locked feature gets a dim cover over the whole thing
	---------------------------------------------------------------------
	local function buildFeature(parent, f, order, scroll)
		local d = f.def

		local outer = new("Frame", {
			Name = d.id,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, parent)
		local sec = new("Frame", {
			Name = "Content",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, outer)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, ROW_GAP),
		}, sec)

		-- the toggle row
		local head = new("Frame", {
			Name = "Header",
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, sec)
		local idleCol = T.Text
		local nameLbl = lbl(head, d.title, UDim2.fromOffset(0, 0), UDim2.new(1, -110, 1, 0), LBL, idleCol)

		-- the key: [none] until one is set; click it, then press a key (Escape / Backspace clears)
		f.keyBtn = new("TextButton", {
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -44, 0.5, 0),
			Size = UDim2.fromOffset(62, ROW),
			Font = T.Font,
			Text = "",
			TextSize = LBL - 1,
			TextColor3 = T.Title,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, head)
		refreshKey(f)
		f.keyBtn.MouseEnter:Connect(function()
			f.keyBtn.TextColor3 = ACC_LIGHT
		end)
		f.keyBtn.MouseLeave:Connect(function()
			if listening == f then
				f.keyBtn.TextColor3 = ACC_LIGHT
			elseif f.key then
				f.keyBtn.TextColor3 = T.TextHover
			else
				f.keyBtn.TextColor3 = T.Title
			end
		end)
		f.keyBtn.Activated:Connect(function()
			if listening then
				refreshKey(listening)
			end
			if listening == f then
				listening = nil
				return
			end
			listening = f
			f.keyBtn.Text = "[...]"
			f.keyBtn.TextColor3 = ACC_LIGHT
		end)

		makeCheck(head, d.disabled, function(on)
			f.enabled = on
			f.toggled = false
			f.held = false
			if on then
				tw(nameLbl, FAST, { TextColor3 = T.TextHover })
			else
				tw(nameLbl, FAST, { TextColor3 = idleCol })
			end
			syncHint(f)
		end)

		local gear, paintGear = makeGear(head, -22)

		-- always visible: the main slider, as its own row
		local shown = new("Frame", {
			Name = "Main",
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, sec)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, ROW_GAP) }, shown)
		if not d.sliders then
			shown.Visible = false
		end

		-- the pop-out (lives in the gui, shown next to the cog). Its UIScale makes it grow in and out.
		local pop = new("CanvasGroup", {
			Name = d.id .. "Pop",
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(POP_W, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = POP_BG,
			BorderSizePixel = 0,
			Visible = false,
			GroupTransparency = 1,
			ZIndex = 50,
		}, ctx.Gui)
		roots[#roots + 1] = pop
		local popScale = new("UIScale", { Scale = POP_FROM }, pop)
		new("UIStroke", {
			Color = POP_LINE,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, pop)
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 10),
		}, pop)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, pop)

		local ph = lbl(pop, d.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 18), LBL, T.TextHover)
		ph.LayoutOrder = 1
		-- thin line under the pop-out title (same colour as the ticked box)
		new("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = ACCENT,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
		}, pop)

		local sliderRows = {}
		local function applyShow()
			for i = 1, #sliderRows do
				local sr = sliderRows[i]
				if sr.sl.show then
					sr.row.Visible = sr.sl.show(f) and true or false
				end
			end
		end

		local pn = 2
		local function popOrder()
			pn = pn + 1
			return pn
		end

		if d.types then
			makeDropdown(pop, popOrder(), "Type", d.types,
				function()
					return f.type
				end,
				function(v)
					f.type = v
					f.slipReset = true
					applyShow()
				end)
		end

		if d.sliders then
			for i = 1, #d.sliders do
				if i == 1 then
					sliderRows[#sliderRows + 1] = makeStepper(shown, 1, f, d.sliders[i])
				else
					sliderRows[#sliderRows + 1] = makeStepper(pop, popOrder(), f, d.sliders[i])
				end
			end
		end

		makeDropdown(pop, popOrder(), "Mode", MODES,
			function()
				return f.mode
			end,
			function(v)
				f.mode = v
				f.toggled = false
				f.held = false
				syncHint(f)
			end)

		applyShow()

		local P = { frame = pop, anchor = gear, scroll = scroll, scale = popScale, token = 0 }
		function P.setActive(on)
			if on then
				paintGear(ACC_LIGHT)
			else
				paintGear(T.Title)
			end
		end
		gear.MouseEnter:Connect(function()
			if openPop ~= P then
				paintGear(T.TextHover)
			end
		end)
		gear.MouseLeave:Connect(function()
			if openPop ~= P then
				paintGear(T.Title)
			end
		end)
		gear.Activated:Connect(function()
			openPopFor(P)
		end)

		-- LOCKED: a dim cover over the whole feature that takes every click
		if d.disabled then
			local cover = new("Frame", {
				Name = "LockedCover",
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(0, 0),
				BackgroundColor3 = T.Bg,
				BackgroundTransparency = 0.3,
				BorderSizePixel = 0,
				Active = true,
				ZIndex = 10,
			}, outer)
			local tag = lbl(cover, "disabled", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), LBL, T.Text,
				Enum.TextXAlignment.Center)
			tag.ZIndex = 11
			local function fit()
				local a = sec.AbsoluteSize
				cover.Size = UDim2.fromOffset(a.X, a.Y)
			end
			sec:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			fit()
		end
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
		new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2) }, sc)
		new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, FEATURE_GAP),
		}, sc)
		roots[#roots + 1] = sc
		return sc
	end

	-- adds features to a scroll list; returns the next order number
	local function buildGroup(scroll, ids, order)
		for k = 1, #ids do
			order = order + 1
			buildFeature(scroll, F[ids[k]], order, scroll)
		end
		return order
	end

	-- a small heading between two groups: a thin line with the name cut into it (like a section title)
	local function makeGroupLabel(scroll, order, text)
		local row = new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 14),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, scroll)
		new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = T.Line,
			BorderSizePixel = 0,
		}, row)
		local t = lbl(row, text, UDim2.fromOffset(8, 0), UDim2.fromOffset(0, 14), LBL - 1, T.Title)
		t.AutomaticSize = Enum.AutomaticSize.X
		t.BackgroundColor3 = T.Bg
		t.BackgroundTransparency = 0
		new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, t)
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
	local ob = buildGroup(scrollB, { "bhop", "noclip", "spider", "float" }, 0)
	ob = ob + 1
	makeGroupLabel(scrollB, ob, "zhd extras - Zee Hood only")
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

		if input.KeyCode == Enum.KeyCode.Escape and not listening and openPop then
			closePop()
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
			refreshKey(f)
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

	-- Heartbeat: forces, fly, float, jump power, no slowdown, no jump cooldown
	local function stepHB(dt)
		local a = computeActive()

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
