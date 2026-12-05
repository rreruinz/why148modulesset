-- misc/extras.lua  (a module for why148.lua, Misc tab)
-- ASCII only, conservative syntax (no += and no continue).
--
-- The features of the old Y1 "Extras" page, rebuilt in the why148 look (same controls as misc/movements.lua).
-- They go into three more sections of the Misc tab (ctx.Boxes.misc.zee / .needs / .quality):
--   zee hood extras : Bullet Tracer, Hit Sounds, Hit Markers, Auto Buy
--   extra needs     : Orbit, Spin Bot, Hitbox Expander
--   quality of life : Animations, Anti AFK
--
-- Every row is  label ............ [key] (cog) [box]
--   [box]  the small square: lit = on (every feature starts OFF)
--   (cog)  opens a floating pop-out with all the settings of that feature (sliders, drop-downs, colour picker ...)
--   [key]  Orbit only: click it, press a key (Escape / Backspace clears it). The key starts / stops orbiting.
-- Number boxes: click an arrow (hold to repeat), drag the number to scrub it, click it to type a value.
-- Switching a feature off (or unloading) puts back what it changed.
--
-- Orbit shows up in the "keybinds" panel while you are orbiting somebody.
--
-- BULLET TRACER   Leaves a fading tracer for YOUR shots (the gun script makes a "BULLET_RAYS" part per shot).
-- HIT SOUNDS      Plays a sound for YOUR shots: Play On = On Shot (every shot) or On Hit (only when you hit a player).
--                 Mute Gun Sounds silences your own gun while Hit Sounds is on.
-- HIT MARKERS     Red damage numbers next to the player you hit. Fade Speed = how fast they disappear.
-- AUTO BUY        The box is the master switch. In the pop-out pick Armor / Stim / Food and the range of each.
--                 Left-clicks the Head of every shop model in workspace.Ignored.Shop that is in range.
--                 Needs fireclickdetector.
-- ORBIT           Set a key, press it to orbit the player closest to your mouse, press it again to stop.
-- SPIN BOT        Turns only YOUR character (Normal / Upside / Side / Backwards). The camera is untouched.
-- HITBOX EXPANDER Makes every other player's HumanoidRootPart bigger on YOUR client (restored when off).
-- ANIMATIONS      Swaps your Idle / Walk / Run / Jump / Fall / Swim / Climb animations for an R15 package.
-- ANTI AFK        Blocks the idle kick with a fake click when Roblox says you went idle.
--
-- build() returns { Features, Destroy }

local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local Module = {}

function Module.build(ctx)
	local T = ctx.Theme
	local player = Players.LocalPlayer
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local SMOOTH = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local SOFT_OUT = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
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
	local unloaders = {}

	---------------------------------------------------------------------
	-- LOOK (same numbers as misc/movements.lua)
	---------------------------------------------------------------------
	local ACCENT = Color3.fromRGB(235, 235, 235)
	local ACC_LIGHT = Color3.fromRGB(255, 255, 255)
	local ACC_DARK = Color3.fromRGB(150, 150, 150)
	local POP_BG = Color3.fromRGB(16, 16, 16)
	local POP_LINE = Color3.fromRGB(70, 70, 70)
	local ROW = 20
	local LBL = 13
	local LIST_GAP = 4
	local POP_W = 212
	local POP_FROM = 0.94
	local PICK_H = 188
	local WHITE = Color3.new(1, 1, 1)

	local listening = nil
	local holdToken = 0
	local scrub = nil
	local drag = nil
	local openPop = nil
	local keyFeatures = {}

	local function shortKey(kc)
		if not kc then
			return "None"
		end
		return KEY_SHORT[kc.Name] or kc.Name
	end

	local function keyText(kc)
		if kc then
			return "[" .. string.lower(shortKey(kc)) .. "]"
		end
		return "[none]"
	end

	-- where the pointer is, in the same space as AbsolutePosition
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

	local function pointerOver(obj, input)
		local inset = GuiService:GetGuiInset()
		local ip = Vector2.new(input.Position.X, input.Position.Y)
		if input.UserInputType == Enum.UserInputType.Touch then
			return inRect(obj, ip) or inRect(obj, ip + inset)
		end
		local m = UserInputService:GetMouseLocation()
		return inRect(obj, m) or inRect(obj, m - inset) or inRect(obj, ip) or inRect(obj, ip + inset)
	end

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

	-- a small filled triangle built from 1px rows. dir = up / down / left / right, base = long side (odd)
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
			local len = base - 2 * i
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

	-- the little triangle at the right of a drop-down / colour button (points down; up while open)
	local function makeCaret(btn)
		local holder = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.fromOffset(14, 10),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, btn)
		local d, paintD = makeTriangle(holder, "down", 7)
		local u, paintU = makeTriangle(holder, "up", 7)
		u.Visible = false
		local C = {}
		function C.setOpen(o)
			d.Visible = not o
			u.Visible = o
		end
		function C.paint(c)
			paintD(c)
			paintU(c)
		end
		return C
	end

	---------------------------------------------------------------------
	-- POP-OUTS (one floating panel per feature, opened by its cog; only one is open at a time)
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

	local function placePop(p)
		local vp = ctx.Gui.AbsoluteSize
		local a = p.anchor.AbsolutePosition
		local sz = p.anchor.AbsoluteSize
		local sc = p.scale.Scale
		if sc < 0.2 then
			sc = 1
		end
		local fh = p.frame.AbsoluteSize.Y / sc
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
	-- SMALL CONTROLS
	---------------------------------------------------------------------
	-- the square at the right of a row (gradient fill fades in / out)
	local function makeCheck(row, startOn, onChange)
		local on = startOn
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
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, box)
		new("UIGradient", { Color = ColorSequence.new(ACC_LIGHT, ACC_DARK), Rotation = 90 }, fill)
		local function paint()
			if on then
				tw(fill, FAST, { BackgroundTransparency = 0 })
				tw(st, FAST, { Color = ACCENT })
			else
				tw(fill, FAST, { BackgroundTransparency = 1 })
				tw(st, FAST, { Color = T.Line })
			end
		end
		if on then
			fill.BackgroundTransparency = 0
			st.Color = ACCENT
		end
		box.MouseEnter:Connect(function()
			if not on then
				tw(st, FAST, { Color = T.WinLine })
			end
		end)
		box.MouseLeave:Connect(paint)
		box.Activated:Connect(function()
			on = not on
			paint()
			onChange(on)
		end)
	end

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

	-- a row with a name on the left and a small box on the right
	local function makeToggleRow(parent, order, title, startOn, onChange)
		local row = makeRow(parent, order, title)
		makeCheck(row, startOn, onChange)
		return row
	end

	-- wrapped small text
	local function makeNote(parent, order, text, color)
		local n = lbl(parent, text, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 0), LBL - 2, color or T.Title)
		n.LayoutOrder = order
		n.TextWrapped = true
		n.TextTruncate = Enum.TextTruncate.None
		n.TextYAlignment = Enum.TextYAlignment.Top
		n.AutomaticSize = Enum.AutomaticSize.Y
		return n
	end

	local function makeButtonRow(parent, order, text, onClick)
		local b = new("TextButton", {
			LayoutOrder = order,
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
			Font = T.Font,
			TextSize = LBL - 1,
			TextColor3 = T.Text,
			Text = text,
		}, parent)
		local st = outline(b)
		b.MouseEnter:Connect(function()
			b.TextColor3 = T.TextHover
			tw(st, FAST, { Color = T.WinLine })
		end)
		b.MouseLeave:Connect(function()
			b.TextColor3 = T.Text
			tw(st, FAST, { Color = T.Line })
		end)
		b.Activated:Connect(onClick)
		return b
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

	-- number row:  name ............ < [ 100 ] >
	-- sl = { name, min, max, step, fmt, get = function() return value end, set = function(value) end }
	local ARROW_W = 16
	local VAL_W = 40
	local PART_GAP = 2

	local function makeStepper(parent, order, sl)
		local S = { sl = sl }
		S.row = makeRow(parent, order, sl.name)

		local grp = new("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.fromOffset(ARROW_W * 2 + VAL_W + PART_GAP * 2, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, S.row)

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
			valLbl.Text = string.format(sl.fmt, sl.get())
		end

		function S.setValue(v)
			v = sl.min + math.floor((v - sl.min) / sl.step + 0.5) * sl.step
			sl.set(math.clamp(v, sl.min, sl.max))
			S.refresh()
		end

		function S.beginEdit()
			if editing then
				return
			end
			editing = true
			editBox.Text = string.format(sl.fmt, sl.get())
			valLbl.Visible = false
			editBox.Visible = true
			paintVal()
			editBox:CaptureFocus()
			editBox.SelectionStart = 1
			editBox.CursorPosition = #editBox.Text + 1
		end

		editBox:GetPropertyChangedSignal("Text"):Connect(function()
			local cleaned = string.gsub(editBox.Text, "[^%d%.%-]", "")
			if cleaned ~= editBox.Text then
				editBox.Text = cleaned
			end
		end)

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

		local function bump(dir, mult)
			S.setValue(sl.get() + dir * sl.step * mult)
		end
		makeArrow(grp, "left", 0, function(m)
			bump(-1, m)
		end)
		makeArrow(grp, "right", ARROW_W + PART_GAP + VAL_W + PART_GAP, function(m)
			bump(1, m)
		end)

		-- press on the number: scrubs when the pointer moves, opens the editor when it does not
		valBtn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				if editing then
					return
				end
				scrub = { S = S, x = input.Position.X, v = sl.get(), moved = false }
			end
		end)

		S.refresh()
		return S
	end

	-- one handler for number scrubbing and the colour picker drags
	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if drag then
			drag.drag(input)
		end
		if scrub then
			local dx = input.Position.X - scrub.x
			if not scrub.moved and math.abs(dx) >= 3 then
				scrub.moved = true
			end
			if scrub.moved then
				local sl = scrub.S.sl
				local steps = (sl.max - sl.min) / sl.step
				local perPx = math.max(steps / 200, 1 / 3)
				scrub.S.setValue(scrub.v + math.floor(dx * perPx) * sl.step)
			end
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			drag = nil
			local s = scrub
			scrub = nil
			if s and not s.moved then
				s.S.beginEdit()
			end
		end
	end)

	-- drop-down row: the list slides open under the box and pushes the rows below it down (scrolls after 6)
	local function makeDropdown(parent, order, title, options, getValue, setValue)
		local OPT = 19
		local fullH = #options * OPT + 4
		local visH = math.min(fullH, 6 * OPT + 4)
		local R = {}
		R.row = makeRow(parent, order, title)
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
		}, R.row)
		local st = outline(btn)
		local valLbl = lbl(btn, "", UDim2.fromOffset(7, 0), UDim2.new(1, -26, 1, 0), LBL - 1, T.TextHover)
		local caret = makeCaret(btn)

		local list = new("Frame", {
			Position = UDim2.new(1, -112, 0, ROW + 1),
			Size = UDim2.fromOffset(112, 0),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Visible = false,
			ZIndex = 3,
		}, R.row)
		outline(list)
		local sc = new("ScrollingFrame", {
			Size = UDim2.new(1, 0, 0, visH),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = SCROLL_COL,
			CanvasSize = UDim2.fromOffset(0, fullH),
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
			ZIndex = 3,
		}, list)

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

		function R.refresh()
			paintOptions()
		end

		function R.setOpen(o)
			open = o
			token = token + 1
			local tk = token
			caret.setOpen(o)
			if o then
				sc.CanvasPosition = Vector2.new(0, 0)
				list.Visible = true
				tw(list, SMOOTH, { Size = UDim2.fromOffset(112, visH) })
				tw(R.row, SMOOTH, { Size = UDim2.new(1, 0, 0, ROW + 1 + visH) })
			else
				tw(list, SOFT_OUT, { Size = UDim2.fromOffset(112, 0) })
				tw(R.row, SOFT_OUT, { Size = UDim2.new(1, 0, 0, ROW) })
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
			}, sc)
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
				R.setOpen(false)
			end)
		end

		btn.MouseEnter:Connect(function()
			tw(st, FAST, { Color = T.WinLine })
			caret.paint(T.TextHover)
		end)
		btn.MouseLeave:Connect(function()
			tw(st, FAST, { Color = T.Line })
			caret.paint(T.Text)
		end)
		btn.Activated:Connect(function()
			R.setOpen(not open)
		end)

		paintOptions()
		return R
	end

	-- COLOUR PICKER, inline: a row with the colour + hex on a button; the button opens a panel with the
	-- saturation / brightness square, a hue bar, an opacity bar and a hex + opacity text box.
	local function makeColorRow(parent, order, title, getColor, getAlpha, onChange)
		local R = {}
		local open = false
		R.item = new("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ClipsDescendants = true,
		}, parent)
		lbl(R.item, title, UDim2.fromOffset(0, 0), UDim2.new(1, -120, 0, ROW), LBL, T.Text)

		local btn = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 1),
			Size = UDim2.fromOffset(112, ROW - 2),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, R.item)
		local st = outline(btn)
		local mini = new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = getColor(),
			BorderSizePixel = 0,
		}, btn)
		outline(mini)
		local hexLbl = lbl(btn, "", UDim2.fromOffset(24, 0), UDim2.new(1, -44, 1, 0), LBL - 1, T.TextHover)
		local caret = makeCaret(btn)

		local pk = new("Frame", {
			Position = UDim2.fromOffset(0, ROW + 4),
			Size = UDim2.new(1, 0, 0, PICK_H),
			BackgroundColor3 = T.Field,
			BorderSizePixel = 0,
		}, R.item)
		outline(pk)

		local h, s, v = getColor():ToHSV()
		local a = getAlpha()

		local svBox = new("Frame", {
			Position = UDim2.fromOffset(8, 8),
			Size = UDim2.new(1, -16, 0, 100),
			BackgroundColor3 = Color3.fromHSV(h, 1, 1),
			BorderSizePixel = 0,
		}, pk)
		local whiteOv = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, svBox)
		new("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		}, whiteOv)
		local blackOv = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
		}, svBox)
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
		}, blackOv)
		local svKnob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, svBox)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, svKnob)
		new("UIStroke", { Color = WHITE, Thickness = 2 }, svKnob)
		local svHit = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, svBox)

		local hueBar = new("Frame", {
			Position = UDim2.fromOffset(8, 116),
			Size = UDim2.new(1, -16, 0, 10),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
		}, pk)
		new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
			}),
		}, hueBar)
		local hueKnob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(4, 16),
			BackgroundColor3 = T.TextHover,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, hueBar)
		local hueHit = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(-4, -5),
			Size = UDim2.new(1, 8, 1, 10),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, hueBar)

		local alphaBar = new("Frame", {
			Position = UDim2.fromOffset(8, 136),
			Size = UDim2.new(1, -16, 0, 10),
			BackgroundColor3 = Color3.fromRGB(58, 58, 62),
			BorderSizePixel = 0,
		}, pk)
		local alphaOv = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, alphaBar)
		new("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
		}, alphaOv)
		local alphaKnob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(4, 16),
			BackgroundColor3 = T.TextHover,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, alphaBar)
		local alphaHit = new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			Position = UDim2.fromOffset(-4, -5),
			Size = UDim2.new(1, 8, 1, 10),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, alphaBar)

		local function makeBox(pos, size, anchor, text, align)
			local f = new("Frame", {
				AnchorPoint = anchor,
				Position = pos,
				Size = size,
				BackgroundColor3 = T.Bg,
				BorderSizePixel = 0,
			}, pk)
			local bst = outline(f)
			local tb = new("TextBox", {
				Size = UDim2.new(1, -12, 1, 0),
				Position = UDim2.fromOffset(6, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ClearTextOnFocus = false,
				Text = text,
				Font = T.Font,
				TextSize = LBL - 1,
				TextColor3 = T.TextHover,
				TextXAlignment = align,
			}, f)
			tb.Focused:Connect(function()
				tw(bst, FAST, { Color = ACCENT })
			end)
			tb.FocusLost:Connect(function()
				tw(bst, FAST, { Color = T.Line })
			end)
			return tb
		end
		local hexBox = makeBox(UDim2.fromOffset(8, 156), UDim2.new(1, -86, 0, 22), Vector2.new(0, 0), "#FFFFFF",
			Enum.TextXAlignment.Left)
		local alphaBox = makeBox(UDim2.new(1, -8, 0, 156), UDim2.fromOffset(62, 22), Vector2.new(1, 0), "100%",
			Enum.TextXAlignment.Center)

		local function refresh(fire)
			local c = Color3.fromHSV(h, s, v)
			svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			svKnob.Position = UDim2.new(s, 0, 1 - v, 0)
			svKnob.BackgroundColor3 = c
			hueKnob.Position = UDim2.new(h, 0, 0.5, 0)
			alphaOv.BackgroundColor3 = c
			alphaKnob.Position = UDim2.new(a, 0, 0.5, 0)
			mini.BackgroundColor3 = c
			local hex = string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5),
				math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
			hexLbl.Text = hex
			if not hexBox:IsFocused() then
				hexBox.Text = hex
			end
			if not alphaBox:IsFocused() then
				alphaBox.Text = tostring(math.floor(a * 100 + 0.5)) .. "%"
			end
			if fire then
				onChange(c, a)
			end
		end

		local function fromPointer(kind, p)
			if kind == "sv" then
				local pos = svBox.AbsolutePosition
				local sz = svBox.AbsoluteSize
				if sz.X > 0 and sz.Y > 0 then
					s = math.clamp((p.X - pos.X) / sz.X, 0, 1)
					v = 1 - math.clamp((p.Y - pos.Y) / sz.Y, 0, 1)
				end
			elseif kind == "hue" then
				local pos = hueBar.AbsolutePosition
				local sz = hueBar.AbsoluteSize
				if sz.X > 0 then
					h = math.clamp((p.X - pos.X) / sz.X, 0, 1)
				end
			else
				local pos = alphaBar.AbsolutePosition
				local sz = alphaBar.AbsoluteSize
				if sz.X > 0 then
					a = math.clamp((p.X - pos.X) / sz.X, 0, 1)
				end
			end
			refresh(true)
		end

		local function bindDrag(hitBtn, kind)
			hitBtn.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch then
					drag = {
						drag = function(inp)
							fromPointer(kind, pointerPos(inp))
						end,
					}
					fromPointer(kind, pointerPos(input))
				end
			end)
		end
		bindDrag(svHit, "sv")
		bindDrag(hueHit, "hue")
		bindDrag(alphaHit, "alpha")

		hexBox.FocusLost:Connect(function()
			local hex = string.match(hexBox.Text, "^%s*#?(%x+)%s*$")
			if hex and #hex == 3 then
				hex = string.gsub(hex, ".", function(ch)
					return ch .. ch
				end)
			end
			if hex and #hex >= 6 then
				local r = tonumber(string.sub(hex, 1, 2), 16)
				local g = tonumber(string.sub(hex, 3, 4), 16)
				local b = tonumber(string.sub(hex, 5, 6), 16)
				if r and g and b then
					h, s, v = Color3.fromRGB(r, g, b):ToHSV()
				end
			end
			refresh(true)
		end)
		alphaBox.FocusLost:Connect(function()
			local n = tonumber(string.match(alphaBox.Text, "[%d%.]+"))
			if n then
				a = math.clamp(n / 100, 0, 1)
			end
			refresh(true)
		end)

		btn.MouseEnter:Connect(function()
			tw(st, FAST, { Color = T.WinLine })
			caret.paint(T.TextHover)
		end)
		btn.MouseLeave:Connect(function()
			tw(st, FAST, { Color = T.Line })
			caret.paint(T.Text)
		end)
		btn.Activated:Connect(function()
			open = not open
			caret.setOpen(open)
			if open then
				tw(R.item, SMOOTH, { Size = UDim2.new(1, 0, 0, ROW + 4 + PICK_H) })
			else
				tw(R.item, SOFT_OUT, { Size = UDim2.new(1, 0, 0, ROW) })
			end
		end)

		refresh(false)
		return R
	end

	-- a cog: 8 identical teeth around a round body with a hole (18 x 18), same as in misc/movements.lua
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

	---------------------------------------------------------------------
	-- SECTIONS + ONE FEATURE ROW
	---------------------------------------------------------------------
	local function boxBody(id)
		if type(ctx.Boxes) == "table" and ctx.Boxes.misc and ctx.Boxes.misc[id] then
			return ctx.Boxes.misc[id].Body
		end
		return ctx.Body
	end

	local function makeList(body)
		local sc = new("ScrollingFrame", {
			Name = "Extras",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = SCROLL_COL,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ElasticBehavior = Enum.ElasticBehavior.Never,
		}, body)
		new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2) }, sc)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, LIST_GAP) }, sc)
		roots[#roots + 1] = sc
		return sc
	end

	-- def = { title, onToggle(on), key = true, onKey(f), onBind(f), build(pop, nextOrder, f) }
	local function addFeature(scroll, order, def)
		local F = { def = def, key = nil }
		local row = new("Frame", {
			Name = def.title,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, ROW),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, scroll)
		local nameLbl = lbl(row, def.title, UDim2.fromOffset(0, 0), UDim2.new(1, -110, 1, 0), LBL, T.Text)

		if def.key then
			F.keyBtn = new("TextButton", {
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
			}, row)
			function F.refreshKey()
				F.keyBtn.Text = keyText(F.key)
				if F.key then
					F.keyBtn.TextColor3 = T.TextHover
				else
					F.keyBtn.TextColor3 = T.Title
				end
			end
			F.refreshKey()
			F.keyBtn.MouseEnter:Connect(function()
				F.keyBtn.TextColor3 = ACC_LIGHT
			end)
			F.keyBtn.MouseLeave:Connect(function()
				if listening == F then
					F.keyBtn.TextColor3 = ACC_LIGHT
				else
					F.refreshKey()
				end
			end)
			F.keyBtn.Activated:Connect(function()
				if listening then
					listening.refreshKey()
				end
				if listening == F then
					listening = nil
					return
				end
				listening = F
				F.keyBtn.Text = "[...]"
				F.keyBtn.TextColor3 = ACC_LIGHT
			end)
			keyFeatures[#keyFeatures + 1] = F
		end

		if def.onToggle then
			makeCheck(row, false, function(on)
				if on then
					tw(nameLbl, FAST, { TextColor3 = T.TextHover })
				else
					tw(nameLbl, FAST, { TextColor3 = T.Text })
				end
				def.onToggle(on)
			end)
		end

		if def.build then
			local gear, paintGear = makeGear(row, -22)
			local pop = new("CanvasGroup", {
				Name = def.title .. "Pop",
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
			new("UIStroke", { Color = POP_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pop)
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 10),
			}, pop)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, pop)

			local ph = lbl(pop, def.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 18), LBL, T.TextHover)
			ph.LayoutOrder = 1
			new("Frame", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = ACCENT,
				BackgroundTransparency = 0.35,
				BorderSizePixel = 0,
			}, pop)

			local pn = 2
			local function popOrder()
				pn = pn + 1
				return pn
			end
			def.build(pop, popOrder, F)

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
		end
		return F
	end

	-- the key handler: binds a key while a [key] box is waiting, otherwise runs the feature's onKey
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
			f.refreshKey()
			if f.def.onBind then
				f.def.onBind(f)
			end
			return
		end
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		for i = 1, #keyFeatures do
			local f = keyFeatures[i]
			if f.key and f.key == input.KeyCode and f.def.onKey then
				f.def.onKey(f)
			end
		end
	end)

	-- the Zee Hood knocked-out check (BodyEffects["K.O"], characters may also be in workspace.Players)
	local function isKnocked(char)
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
		if be then
			local ko = be:FindFirstChild("K.O")
			if ko and ko:IsA("BoolValue") then
				return ko.Value
			end
		end
		return false
	end

	local zeeScroll = makeList(boxBody("zee"))
	local needsScroll = makeList(boxBody("needs"))
	local qualScroll = makeList(boxBody("quality"))

	---------------------------------------------------------------------
	-- ZEE HOOD EXTRAS: BULLET TRACER / HIT SOUNDS / HIT MARKERS
	---------------------------------------------------------------------
	do
		local tracers = {}
		local S = {
			enabled = false,
			color = Color3.fromRGB(255, 220, 120),
			alpha = 0.8,
			width = 0.08,
			fade = 2.5,
			material = "Neon",
			easing = "Linear",
			rainbow = false,
			rainbowSpeed = 5,
		}

		local SOUNDS = {
			{ "Minecraft Bow", "135478009117226" },
			{ "Undertale", "140721035016341" },
			{ "Critical", "137392628136734" },
			{ "Punch", "138208560796742" },
			{ "Rock", "82708037443413" },
			{ "DANG", "135602581462761" },
			{ "Retro", "109681634329245" },
			{ "Spear", "135278368445325" },
			{ "Doom", "137176923000279" },
		}
		local SOUND_NAMES = {}
		for i = 1, #SOUNDS do
			SOUND_NAMES[i] = SOUNDS[i][1]
		end
		local HIT_MODES = { "On Shot", "On Hit" }
		local HS = { enabled = false, soundIndex = 1, mode = "On Hit", volume = 1, muteGun = false }
		local HM = { enabled = false, speed = 3 }

		local OWN_RANGE = 15
		local MAX_TRACERS = 100
		local MATERIALS = { "Neon", "Glass", "SmoothPlastic", "ForceField" }
		local EASINGS = { "Linear", "Quad", "Sine", "Exponential" }
		local lastPlay = 0

		local function playHitSound(preview)
			local now = os.clock()
			if not preview and now - lastPlay < 0.05 then
				return
			end
			lastPlay = now
			local entry = SOUNDS[HS.soundIndex]
			if not entry then
				return
			end
			local snd = Instance.new("Sound")
			snd.Name = "ExtraHitSound"
			snd.SoundId = "rbxassetid://" .. entry[2]
			snd.Volume = HS.volume
			snd.Parent = SoundService
			snd.Ended:Connect(function()
				snd:Destroy()
			end)
			snd:Play()
			Debris:AddItem(snd, 15)
		end

		local function preloadCurrent()
			local entry = SOUNDS[HS.soundIndex]
			if not entry then
				return
			end
			task.spawn(function()
				local snd = Instance.new("Sound")
				snd.SoundId = "rbxassetid://" .. entry[2]
				pcall(function()
					ContentProvider:PreloadAsync({ snd })
				end)
				snd:Destroy()
			end)
		end

		local hooked = false
		local trackHit = nil
		local gspTable = nil
		local gspOriginal = nil
		local gspFn = nil
		local hookGH = nil
		local hookOriginal = nil
		local hookFn = nil

		-- the Humanoid of the living character inst belongs to (not you), or nil
		local function enemyHumanoid(inst)
			if typeof(inst) ~= "Instance" then
				return nil
			end
			local myChar = player.Character
			if myChar and inst:IsDescendantOf(myChar) then
				return nil
			end
			local m = inst
			while m and m ~= workspace and m ~= game do
				if m:IsA("Model") then
					local hum = m:FindFirstChildOfClass("Humanoid")
					if hum then
						if hum.Health > 0 then
							return hum
						end
						return nil
					end
				end
				m = m.Parent
			end
			return nil
		end

		local function findParams(...)
			for i = 1, select("#", ...) do
				local v = select(i, ...)
				if type(v) == "table" and v.Shooter ~= nil then
					return v
				end
			end
			return nil
		end

		local function isMyShot(params)
			local myChar = player.Character
			if not myChar then
				return false
			end
			if params.Shooter ~= myChar then
				return false
			end
			if params.Replay == true or params.IsReflecting then
				return false
			end
			return true
		end

		-- wrap GunHandler.Shoot (in the background so the page appears at once)
		task.spawn(function()
			local ok, gh = pcall(function()
				local mods = ReplicatedStorage:WaitForChild("Modules", 10)
				local m = mods:WaitForChild("GunHandler", 10)
				return require(m)
			end)
			if not running then
				return
			end
			if not ok or type(gh) ~= "table" or type(gh.Shoot) ~= "function" then
				return
			end
			local original = gh.Shoot
			local function hook(...)
				local params = findParams(...)
				local mine = false
				if running and (HS.enabled or HM.enabled) and params ~= nil then
					mine = isMyShot(params)
				end
				if mine and HS.enabled and HS.mode == "On Shot" then
					pcall(playHitSound, false)
				end
				local r1, r2, r3 = original(...)
				if mine then
					local hum = enemyHumanoid(r2)
					if hum then
						if HS.enabled and HS.mode == "On Hit" then
							pcall(playHitSound, false)
						end
						if HM.enabled and trackHit then
							pcall(trackHit, hum, r2)
						end
					end
				end
				return r1, r2, r3
			end
			hookGH = gh
			hookOriginal = original
			hookFn = hook
			gh.Shoot = hook
			hooked = true
		end)

		-- wrap GunSoundPlay.SoundPlay: while Mute Gun Sounds is on, YOUR gun makes no normal sound
		task.spawn(function()
			local ok, gsp = pcall(function()
				return require(ReplicatedStorage:WaitForChild("GunSoundPlay", 10))
			end)
			if not running then
				return
			end
			if not ok or type(gsp) ~= "table" or type(gsp.SoundPlay) ~= "function" then
				return
			end
			local origSound = gsp.SoundPlay
			local function muted(handle, ...)
				if running and HS.enabled and HS.muteGun and typeof(handle) == "Instance" then
					local myChar = player.Character
					if myChar and handle:IsDescendantOf(myChar) then
						return
					end
				end
				return origSound(handle, ...)
			end
			gspTable = gsp
			gspOriginal = origSound
			gspFn = muted
			gsp.SoundPlay = muted
		end)

		-- fallback when GunHandler could not be wrapped: watch BULLET_RAYS parts and re-check the path
		local function onBulletForSound(bulletPart)
			task.wait()
			if not running or not (HS.enabled or HM.enabled) or hooked or not bulletPart.Parent then
				return
			end
			local char = player.Character
			if not char then
				return
			end
			local mine = false
			local owner = bulletPart:GetAttribute("OwnerCharacter")
			if owner ~= nil then
				mine = (owner == char.Name)
			else
				local rp = char:FindFirstChild("HumanoidRootPart")
				if rp and (rp.Position - bulletPart.Position).Magnitude <= OWN_RANGE then
					mine = true
				end
			end
			if not mine then
				return
			end
			if HS.enabled and HS.mode == "On Shot" then
				playHitSound(false)
			end
			local wantHit = HM.enabled or (HS.enabled and HS.mode == "On Hit")
			if not wantHit then
				return
			end
			local distance = 0
			local kids = bulletPart:GetChildren()
			for i = 1, #kids do
				if kids[i]:IsA("Attachment") then
					distance = math.max(distance, math.abs(kids[i].Position.Z))
				end
			end
			if distance < 1 then
				return
			end
			local rayParams = RaycastParams.new()
			local exclude = { char }
			local ign = workspace:FindFirstChild("Ignored")
			if ign then
				exclude[#exclude + 1] = ign
			end
			rayParams.FilterDescendantsInstances = exclude
			rayParams.FilterType = Enum.RaycastFilterType.Exclude
			rayParams.IgnoreWater = true
			local res = workspace:Raycast(bulletPart.Position, bulletPart.CFrame.LookVector * (distance + 1), rayParams)
			local hum = nil
			if res then
				hum = enemyHumanoid(res.Instance)
			end
			if hum then
				if HS.enabled and HS.mode == "On Hit" then
					playHitSound(false)
				end
				if HM.enabled and trackHit then
					pcall(trackHit, hum, res.Instance)
				end
			end
		end

		conns[#conns + 1] = workspace.DescendantAdded:Connect(function(d)
			if running and (HS.enabled or HM.enabled) and not hooked and d.Name == "BULLET_RAYS" and d:IsA("BasePart") then
				task.spawn(onBulletForSound, d)
			end
		end)

		local function effectsParent()
			local ignored = workspace:FindFirstChild("Ignored")
			if not ignored then
				return workspace
			end
			local fx = ignored:FindFirstChild("BulletEffects")
			if not fx then
				fx = Instance.new("Folder")
				fx.Name = "BulletEffects"
				fx.Parent = ignored
			end
			return fx
		end

		-- HIT MARKERS: red damage text next to the player you hit (a BillboardGui sized in studs)
		local pendingHits = setmetatable({}, { __mode = "k" })

		local function showMarker(target, dmg)
			local cam = workspace.CurrentCamera
			local right = Vector3.new(1, 0, 0)
			if cam then
				right = cam.CFrame.RightVector
			end
			local side = 2.6 + (math.random() - 0.5) * 0.8
			local up = 1.4 + math.random() * 0.7
			local startPos = target.Position + right * side + Vector3.new(0, up, 0)
			local dur = 3 / math.max(1, HM.speed)

			local anchor = Instance.new("Part")
			anchor.Name = "HitMarker"
			anchor.Anchored = true
			anchor.CanCollide = false
			anchor.CanTouch = false
			anchor.CanQuery = false
			anchor.CastShadow = false
			anchor.Transparency = 1
			anchor.Size = Vector3.new(0.2, 0.2, 0.2)
			anchor.Position = startPos
			anchor.Parent = effectsParent()

			local bb = Instance.new("BillboardGui")
			bb.Name = "HitMarkerGui"
			bb.Adornee = anchor
			bb.Size = UDim2.fromScale(5, 2.2)
			bb.AlwaysOnTop = true
			bb.LightInfluence = 0
			bb.Parent = anchor

			local txt = Instance.new("TextLabel")
			txt.BackgroundTransparency = 1
			txt.Size = UDim2.fromScale(1, 1)
			txt.Font = Enum.Font.GothamBlack
			txt.TextScaled = true
			txt.Text = "-" .. tostring(math.floor(dmg + 0.5))
			txt.TextColor3 = Color3.fromRGB(255, 50, 50)
			txt.TextStrokeColor3 = Color3.fromRGB(20, 0, 0)
			txt.TextStrokeTransparency = 0.25
			txt.Parent = bb

			tw(txt, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			})
			tw(anchor, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
				Position = startPos + Vector3.new(0, 1.5, 0),
			})
			Debris:AddItem(anchor, dur + 0.2)
		end

		-- called when one of YOUR shots hits a character: watch its health for a moment and show every drop
		trackHit = function(hum, part)
			if not HM.enabled then
				return
			end
			local target = part
			local model = hum.Parent
			if model then
				local hrp2 = model:FindFirstChild("HumanoidRootPart")
				if hrp2 and hrp2:IsA("BasePart") then
					target = hrp2
				end
			end
			if not target or not target:IsA("BasePart") then
				return
			end
			local now = os.clock()
			local rec = pendingHits[hum]
			if rec then
				rec.expire = now + 0.8
				rec.target = target
				return
			end
			rec = { last = hum.Health, expire = now + 0.8, target = target }
			pendingHits[hum] = rec
			local c = hum.HealthChanged:Connect(function(newHealth)
				local d = rec.last - newHealth
				rec.last = newHealth
				if running and HM.enabled and d >= 1 and os.clock() <= rec.expire then
					pcall(showMarker, rec.target, d)
				end
			end)
			task.spawn(function()
				while running and hum.Parent and os.clock() < rec.expire do
					task.wait(0.05)
				end
				c:Disconnect()
				pendingHits[hum] = nil
			end)
		end

		-- BULLET TRACER: cf = the middle of the tracer (already moved halfway along the shot)
		local function spawnTracer(cf, length)
			local mat = Enum.Material.Neon
			pcall(function()
				mat = Enum.Material[S.material]
			end)
			local style = Enum.EasingStyle.Linear
			pcall(function()
				style = Enum.EasingStyle[S.easing]
			end)
			local color = S.color
			if S.rainbow then
				color = Color3.fromHSV((os.clock() * S.rainbowSpeed * 0.1) % 1, 1, 1)
			end
			local t = Instance.new("Part")
			t.Name = "BulletTracer"
			t.Anchored = true
			t.CanCollide = false
			t.CanTouch = false
			t.CanQuery = false
			t.CastShadow = false
			t.Material = mat
			t.Color = color
			t.Transparency = 1 - S.alpha
			t.Size = Vector3.new(S.width, S.width, length)
			t.CFrame = cf
			t.Parent = effectsParent()

			tracers[#tracers + 1] = t
			while #tracers > MAX_TRACERS do
				local old = table.remove(tracers, 1)
				if old and old.Parent then
					old:Destroy()
				end
			end
			tw(t, TweenInfo.new(S.fade, style, Enum.EasingDirection.Out), { Transparency = 1 })
			Debris:AddItem(t, S.fade + 0.1)
		end

		local function onBullet(bulletPart)
			task.wait()
			if not running or not S.enabled or not bulletPart.Parent then
				return
			end
			local char = player.Character
			local rp = nil
			if char then
				rp = char:FindFirstChild("HumanoidRootPart")
			end
			if not rp or (rp.Position - bulletPart.Position).Magnitude > OWN_RANGE then
				return
			end
			local distance = 0
			local kids = bulletPart:GetChildren()
			for i = 1, #kids do
				if kids[i]:IsA("Attachment") then
					distance = math.max(distance, math.abs(kids[i].Position.Z))
				end
			end
			if distance < 1 then
				return
			end
			spawnTracer(bulletPart.CFrame * CFrame.new(0, 0, -distance / 2), distance)
		end

		conns[#conns + 1] = workspace.DescendantAdded:Connect(function(d)
			if running and S.enabled and d.Name == "BULLET_RAYS" and d:IsA("BasePart") then
				task.spawn(onBullet, d)
			end
		end)

		-- the rows
		addFeature(zeeScroll, 1, {
			title = "Bullet Tracer",
			onToggle = function(on)
				S.enabled = on
			end,
			build = function(pop, po)
				makeColorRow(pop, po(), "Color", function()
					return S.color
				end, function()
					return S.alpha
				end, function(c, al)
					S.color = c
					S.alpha = al
				end)
				makeDropdown(pop, po(), "Material", MATERIALS, function()
					return S.material
				end, function(val)
					S.material = val
				end)
				makeDropdown(pop, po(), "Fade Style", EASINGS, function()
					return S.easing
				end, function(val)
					S.easing = val
				end)
				makeStepper(pop, po(), { name = "Thickness", min = 0.01, max = 1, step = 0.01, fmt = "%.2f",
					get = function() return S.width end, set = function(val) S.width = val end })
				makeStepper(pop, po(), { name = "Duration", min = 0.1, max = 10, step = 0.1, fmt = "%.1fs",
					get = function() return S.fade end, set = function(val) S.fade = val end })
				makeToggleRow(pop, po(), "Rainbow", S.rainbow, function(on)
					S.rainbow = on
				end)
				makeStepper(pop, po(), { name = "Rainbow Speed", min = 1, max = 20, step = 1, fmt = "%d",
					get = function() return S.rainbowSpeed end, set = function(val) S.rainbowSpeed = val end })
			end,
		})

		addFeature(zeeScroll, 2, {
			title = "Hit Sounds",
			onToggle = function(on)
				HS.enabled = on
				if on then
					preloadCurrent()
				end
			end,
			build = function(pop, po)
				makeDropdown(pop, po(), "Sound", SOUND_NAMES, function()
					return SOUND_NAMES[HS.soundIndex]
				end, function(val)
					for i = 1, #SOUND_NAMES do
						if SOUND_NAMES[i] == val then
							HS.soundIndex = i
						end
					end
					preloadCurrent()
					playHitSound(true)
				end)
				makeDropdown(pop, po(), "Play On", HIT_MODES, function()
					return HS.mode
				end, function(val)
					HS.mode = val
				end)
				makeStepper(pop, po(), { name = "Volume", min = 0.1, max = 3, step = 0.1, fmt = "%.1f",
					get = function() return HS.volume end, set = function(val) HS.volume = val end })
				makeToggleRow(pop, po(), "Mute Gun Sounds", HS.muteGun, function(on)
					HS.muteGun = on
				end)
			end,
		})

		addFeature(zeeScroll, 3, {
			title = "Hit Markers",
			onToggle = function(on)
				HM.enabled = on
			end,
			build = function(pop, po)
				makeStepper(pop, po(), { name = "Fade Speed", min = 1, max = 10, step = 1, fmt = "%d",
					get = function() return HM.speed end, set = function(val) HM.speed = val end })
			end,
		})

		unloaders[#unloaders + 1] = function()
			S.enabled = false
			HS.enabled = false
			HM.enabled = false
			if hookGH and hookFn and hookGH.Shoot == hookFn then
				pcall(function()
					hookGH.Shoot = hookOriginal
				end)
			end
			if gspTable and gspFn and gspTable.SoundPlay == gspFn then
				pcall(function()
					gspTable.SoundPlay = gspOriginal
				end)
			end
			for i = 1, #tracers do
				local t = tracers[i]
				if t and t.Parent then
					pcall(function()
						t:Destroy()
					end)
				end
			end
			tracers = {}
		end
	end

	---------------------------------------------------------------------
	-- ZEE HOOD EXTRAS: AUTO BUY (Armor / Stim / Food)
	---------------------------------------------------------------------
	do
		local ARMOR_TAG = "[Full Armor]"
		local STIM_TAG = "[Stim]"
		local COOLDOWN = 0
		local ARMOR_LIMIT = 150
		local AB = {
			master = false,
			armor = { enabled = true, range = 12 },
			stim = { enabled = true, range = 12 },
			food = { enabled = true, range = 12 },
		}
		local lastBuy = setmetatable({}, { __mode = "k" })
		local hasClick = false
		pcall(function()
			hasClick = (type(fireclickdetector) == "function")
		end)

		local function kindOf(name)
			if string.sub(name, 1, #ARMOR_TAG) == ARMOR_TAG then
				return "armor"
			end
			if string.sub(name, 1, #STIM_TAG) == STIM_TAG then
				return "stim"
			end
			return "food"
		end

		local function clickHead(model, head)
			local cd = head:FindFirstChildOfClass("ClickDetector")
			if not cd then
				cd = model:FindFirstChildWhichIsA("ClickDetector", true)
			end
			if not cd then
				return
			end
			pcall(function()
				fireclickdetector(cd)
			end)
		end

		local function armorValue()
			local me = nil
			local folder = workspace:FindFirstChild("Players")
			if folder then
				me = folder:FindFirstChild(player.Name)
			end
			if not me then
				me = player.Character
			end
			local be = nil
			if me then
				be = me:FindFirstChild("BodyEffects")
			end
			local armor = nil
			if be then
				armor = be:FindFirstChild("Armor")
			end
			if armor and type(armor.Value) == "number" then
				return armor.Value
			end
			return 0
		end

		local function step()
			if not AB.master then
				return
			end
			if not (AB.armor.enabled or AB.stim.enabled or AB.food.enabled) then
				return
			end
			local char = player.Character
			if not char then
				return
			end
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if not hum or not hrp or hum.Health <= 0 then
				return
			end
			local ignored = workspace:FindFirstChild("Ignored")
			local shop = nil
			if ignored then
				shop = ignored:FindFirstChild("Shop")
			end
			if not shop then
				return
			end
			local armorFull = false
			if AB.armor.enabled and armorValue() >= ARMOR_LIMIT then
				armorFull = true
			end
			local now = os.clock()
			local kids = shop:GetChildren()
			for i = 1, #kids do
				local model = kids[i]
				if model:IsA("Model") then
					local kind = kindOf(model.Name)
					local st = AB[kind]
					if st.enabled and not (kind == "armor" and armorFull) then
						local head = model:FindFirstChild("Head")
						if head and head:IsA("BasePart") then
							local last = lastBuy[model]
							if (not last or now - last >= COOLDOWN)
								and (head.Position - hrp.Position).Magnitude <= st.range then
								lastBuy[model] = now
								clickHead(model, head)
							end
						end
					end
				end
			end
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(function()
			if running then
				pcall(step)
			end
		end)

		local KINDS = {
			{ key = "armor", title = "Armor" },
			{ key = "stim", title = "Stim" },
			{ key = "food", title = "Food" },
		}
		addFeature(zeeScroll, 4, {
			title = "Auto Buy",
			onToggle = function(on)
				AB.master = on
			end,
			build = function(pop, po)
				for i = 1, #KINDS do
					local k = KINDS[i]
					makeToggleRow(pop, po(), k.title, AB[k.key].enabled, function(on)
						AB[k.key].enabled = on
					end)
					makeStepper(pop, po(), { name = k.title .. " Range", min = 3, max = 15, step = 1, fmt = "%d",
						get = function() return AB[k.key].range end,
						set = function(val) AB[k.key].range = val end })
				end
				if not hasClick then
					makeNote(pop, po(), "Your executor has no fireclickdetector, so buying will not work.", T.Danger)
				end
			end,
		})

		unloaders[#unloaders + 1] = function()
			AB.master = false
		end
	end

	---------------------------------------------------------------------
	-- EXTRA NEEDS: ORBIT
	---------------------------------------------------------------------
	do
		local OB = {
			enabled = false,
			visualize = false,
			speed = 6,
			dist = 12,
			target = nil,
			angle = 0,
			teamCheck = false,
			knockedCheck = false,
		}
		local obRadius = -1
		local obRing = nil
		local obDashes = {}
		local orbitF = nil
		local hintScroll = nil

		-- the Hints list of the keybinds panel (made by misc/movements.lua; made here when it is missing)
		local function getHintScroll()
			if hintScroll and hintScroll.Parent then
				return hintScroll
			end
			local kb = nil
			if type(ctx.Modules) == "table" then
				kb = ctx.Modules["menu/keybindui.lua"]
			end
			if not kb or not kb.PanelBody then
				return nil
			end
			local existing = kb.PanelBody:FindFirstChild("Hints")
			if existing then
				hintScroll = existing
				return hintScroll
			end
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
			}, kb.PanelBody)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, hintScroll)
			roots[#roots + 1] = hintScroll
			return hintScroll
		end

		local function syncOrbitHint()
			local sc = getHintScroll()
			if not sc then
				return
			end
			local r = sc:FindFirstChild("Orbit")
			if OB.target then
				local text = "None"
				if orbitF and orbitF.key then
					text = shortKey(orbitF.key)
				end
				if not r then
					r = new("Frame", {
						Name = "Orbit",
						LayoutOrder = 100,
						Size = UDim2.new(1, -6, 0, 16),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
					}, sc)
					lbl(r, "Orbit", UDim2.fromOffset(0, 0), UDim2.new(1, -44, 1, 0), 12, T.Text)
					lbl(r, text, UDim2.new(1, -44, 0, 0), UDim2.new(0, 44, 1, 0), 12, T.Title,
						Enum.TextXAlignment.Right).Name = "Key"
				else
					local k = r:FindFirstChild("Key")
					if k then
						k.Text = text
					end
				end
			elseif r then
				pcall(function()
					r:Destroy()
				end)
			end
		end

		local function hideRing()
			if obRing then
				pcall(function()
					obRing:Destroy()
				end)
			end
			obRing = nil
			obDashes = {}
			obRadius = -1
		end

		local function stopOrbit()
			OB.target = nil
			syncOrbitHint()
		end

		-- true when this player must not be orbited (Team Check / Knocked Check)
		local function obSkip(p)
			if OB.teamCheck and p.Team ~= nil and player.Team ~= nil and p.Team == player.Team then
				return true
			end
			if OB.knockedCheck and p.Character and isKnocked(p.Character) then
				return true
			end
			return false
		end

		-- the player closest to the mouse (on screen), else the nearest one in the world
		local function pickTarget()
			local char = player.Character
			local mroot = nil
			if char then
				mroot = char:FindFirstChild("HumanoidRootPart")
			end
			if not mroot then
				return nil
			end
			local cam = workspace.CurrentCamera
			local mouse = UserInputService:GetMouseLocation()
			local bestScreen = nil
			local bestScreenD = math.huge
			local bestWorld = nil
			local bestWorldD = math.huge
			local list = Players:GetPlayers()
			for i = 1, #list do
				local p = list[i]
				if p ~= player and p.Character and not obSkip(p) then
					local hrp = p.Character:FindFirstChild("HumanoidRootPart")
					local hum = p.Character:FindFirstChildOfClass("Humanoid")
					if hrp and hum and hum.Health > 0 then
						local wd = (hrp.Position - mroot.Position).Magnitude
						if wd < bestWorldD then
							bestWorldD = wd
							bestWorld = p
						end
						if cam then
							local v, on = cam:WorldToViewportPoint(hrp.Position)
							if on then
								local sd = (Vector2.new(v.X, v.Y) - mouse).Magnitude
								if sd < bestScreenD then
									bestScreenD = sd
									bestScreen = p
								end
							end
						end
					end
				end
			end
			return bestScreen or bestWorld
		end

		local function startOrbit()
			local p = pickTarget()
			if not p then
				return
			end
			local char = player.Character
			local mroot = nil
			if char then
				mroot = char:FindFirstChild("HumanoidRootPart")
			end
			local thrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if not mroot or not thrp then
				return
			end
			OB.target = p
			local d = mroot.Position - thrp.Position
			OB.angle = math.atan2(d.Z, d.X)
			syncOrbitHint()
		end

		-- dashed circle made of thin neon parts lying flat at hip height
		local function updateRing(center)
			if not OB.visualize or not center then
				hideRing()
				return
			end
			local r = OB.dist
			local count = math.clamp(math.floor(r * 1.6), 20, 140)
			if not obRing or not obRing.Parent or obRadius ~= r then
				hideRing()
				obRadius = r
				obRing = Instance.new("Folder")
				obRing.Name = "OrbitRing"
				obRing.Parent = workspace
				local arc = (math.pi * 2 * r) / count
				for i = 1, count do
					local d = Instance.new("Part")
					d.Name = "Dash"
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.CastShadow = false
					d.Material = Enum.Material.Neon
					d.Color = Color3.fromRGB(165, 220, 255)
					d.Transparency = 0.15
					d.Size = Vector3.new(0.3, 0.3, math.max(arc * 0.55, 0.6))
					d.Parent = obRing
					obDashes[i] = d
				end
			end
			local stp = (math.pi * 2) / count
			for i = 1, #obDashes do
				local a = (i - 1) * stp
				local pos = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				obDashes[i].CFrame = CFrame.lookAt(pos, pos + tangent)
			end
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
			if not running then
				return
			end
			local char = player.Character
			local mroot = nil
			local mhum = nil
			if char then
				mroot = char:FindFirstChild("HumanoidRootPart")
				mhum = char:FindFirstChildOfClass("Humanoid")
			end
			local center = nil
			if OB.target then
				local tchar = OB.target.Character
				local thrp = nil
				local thum = nil
				if tchar then
					thrp = tchar:FindFirstChild("HumanoidRootPart")
					thum = tchar:FindFirstChildOfClass("Humanoid")
				end
				if not OB.enabled or not mroot or not mhum or mhum.Health <= 0
					or not thrp or not thum or thum.Health <= 0 or obSkip(OB.target) then
					stopOrbit()
				else
					OB.angle = OB.angle + OB.speed * 0.5 * dt
					local tp = thrp.Position
					local pos = Vector3.new(tp.X + math.cos(OB.angle) * OB.dist, tp.Y, tp.Z + math.sin(OB.angle) * OB.dist)
					mroot.CFrame = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
					mroot.AssemblyLinearVelocity = Vector3.zero
					mroot.AssemblyAngularVelocity = Vector3.zero
					center = tp - Vector3.new(0, 1, 0)
				end
			end
			updateRing(center)
		end)

		orbitF = addFeature(needsScroll, 1, {
			title = "Orbit",
			key = true,
			onToggle = function(on)
				OB.enabled = on
				if not on then
					stopOrbit()
				end
			end,
			onKey = function()
				if not OB.enabled then
					return
				end
				if OB.target then
					stopOrbit()
				else
					startOrbit()
				end
			end,
			onBind = function()
				syncOrbitHint()
			end,
			build = function(pop, po)
				makeToggleRow(pop, po(), "Visualize", OB.visualize, function(on)
					OB.visualize = on
					if not on then
						hideRing()
					end
				end)
				makeToggleRow(pop, po(), "Team Check", OB.teamCheck, function(on)
					OB.teamCheck = on
				end)
				makeToggleRow(pop, po(), "Knocked Check", OB.knockedCheck, function(on)
					OB.knockedCheck = on
				end)
				makeStepper(pop, po(), { name = "Speed", min = 1, max = 100, step = 1, fmt = "%d",
					get = function() return OB.speed end, set = function(val) OB.speed = val end })
				makeStepper(pop, po(), { name = "Distance", min = 3, max = 200, step = 1, fmt = "%d",
					get = function() return OB.dist end, set = function(val) OB.dist = val end })
			end,
		})

		unloaders[#unloaders + 1] = function()
			OB.enabled = false
			OB.target = nil
			hideRing()
			syncOrbitHint()
		end
	end

	---------------------------------------------------------------------
	-- EXTRA NEEDS: SPIN BOT
	---------------------------------------------------------------------
	do
		local SB_MODES = { "Normal", "Upside", "Side", "Backwards" }
		local SB = { enabled = false, mode = "Normal", speed = 10, angle = 0, savedAuto = nil, savedStates = nil }
		local SB_STATES = { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll,
			Enum.HumanoidStateType.GettingUp, Enum.HumanoidStateType.PlatformStanding }

		-- stands the character back up and gives the Humanoid its rotation back
		local function sbRestore()
			local char = player.Character
			if not char then
				return
			end
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hum and SB.savedAuto ~= nil then
				hum.AutoRotate = SB.savedAuto
			end
			SB.savedAuto = nil
			if hum and SB.savedStates then
				for i = 1, #SB_STATES do
					local was = SB.savedStates[i]
					if was ~= nil then
						pcall(function()
							hum:SetStateEnabled(SB_STATES[i], was)
						end)
					end
				end
			end
			SB.savedStates = nil
			if hrp then
				local look = hrp.CFrame.LookVector
				local yaw = math.atan2(-look.X, -look.Z)
				hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, yaw, 0)
				hrp.AssemblyAngularVelocity = Vector3.zero
			end
		end

		-- sets the rotation of the root part only; its position (and your movement) is left alone
		local function sbStep(dt)
			if not running or not SB.enabled then
				return
			end
			local char = player.Character
			if not char then
				return
			end
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if not hum or not hrp or hum.Health <= 0 then
				return
			end
			if SB.savedAuto == nil then
				SB.savedAuto = hum.AutoRotate
			end
			if hum.AutoRotate then
				hum.AutoRotate = false
			end
			-- Upside / Side tip the body over, so the "fall down" states are switched off while Spin Bot is on
			if not SB.savedStates then
				SB.savedStates = {}
				for i = 1, #SB_STATES do
					pcall(function()
						SB.savedStates[i] = hum:GetStateEnabled(SB_STATES[i])
						hum:SetStateEnabled(SB_STATES[i], false)
					end)
				end
			end
			local yaw = 0
			local cam = workspace.CurrentCamera
			if cam then
				local look = cam.CFrame.LookVector
				yaw = math.atan2(-look.X, -look.Z)
			end
			local rot = nil
			SB.angle = (SB.angle + SB.speed * 36 * math.rad(1) * dt) % (math.pi * 2)
			if SB.mode == "Normal" then
				rot = CFrame.Angles(0, SB.angle, 0)
			elseif SB.mode == "Upside" then
				rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-SB.angle, 0, 0)
			elseif SB.mode == "Side" then
				rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, SB.angle)
			else
				rot = CFrame.Angles(0, yaw + math.pi, 0)
			end
			hrp.CFrame = CFrame.new(hrp.Position) * rot
			hrp.AssemblyAngularVelocity = Vector3.zero
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(sbStep)
		conns[#conns + 1] = RunService.Stepped:Connect(function(_, dt)
			sbStep(dt)
		end)
		conns[#conns + 1] = RunService.RenderStepped:Connect(sbStep)

		conns[#conns + 1] = player.CharacterAdded:Connect(function()
			SB.savedAuto = nil
			SB.savedStates = nil
		end)

		addFeature(needsScroll, 2, {
			title = "Spin Bot",
			onToggle = function(on)
				if on then
					SB.enabled = true
				else
					SB.enabled = false
					sbRestore()
				end
			end,
			build = function(pop, po)
				makeDropdown(pop, po(), "Mode", SB_MODES, function()
					return SB.mode
				end, function(val)
					SB.mode = val
				end)
				makeStepper(pop, po(), { name = "Speed", min = 1, max = 100, step = 1, fmt = "%d",
					get = function() return SB.speed end, set = function(val) SB.speed = val end })
			end,
		})

		unloaders[#unloaders + 1] = function()
			if SB.enabled then
				SB.enabled = false
				sbRestore()
			end
		end
	end

	---------------------------------------------------------------------
	-- EXTRA NEEDS: HITBOX EXPANDER
	---------------------------------------------------------------------
	do
		local HB = {
			enabled = false,
			visualize = false,
			teamCheck = false,
			knockedCheck = false,
			dynamic = false,
			dynMin = 2,
			dynFar = 60,
			size = 8,
		}
		local DYN_NEAR = 4
		local FILL_COLOR = Color3.fromRGB(120, 200, 255)
		local FILL_ALPHA = 0.86
		local LINE_COLOR = Color3.fromRGB(165, 220, 255)
		local DASHES = 8
		local DASH_FILL = 0.55

		local records = {}

		local function teamSkip(p)
			if not HB.teamCheck then
				return false
			end
			if p.Team ~= nil and player.Team ~= nil and p.Team == player.Team then
				return true
			end
			return false
		end

		local function sizeFor(d)
			local sz = HB.size
			if not HB.dynamic then
				return sz
			end
			local lo = math.min(HB.dynMin, sz)
			local far = math.max(HB.dynFar, DYN_NEAR + 1)
			local v = sz
			if d >= far then
				v = sz
			elseif d <= DYN_NEAR then
				v = lo
			else
				v = lo + (sz - lo) * (d - DYN_NEAR) / (far - DYN_NEAR)
			end
			return math.floor(v * 10 + 0.5) / 10
		end

		local function killVisual(r)
			if r.box then
				pcall(function()
					r.box:Destroy()
				end)
				r.box = nil
			end
			if r.wire then
				pcall(function()
					r.wire:Destroy()
				end)
				r.wire = nil
			end
		end

		local function release(p)
			local r = records[p]
			if not r then
				return
			end
			records[p] = nil
			killVisual(r)
			local part = r.part
			if part and part.Parent then
				pcall(function()
					part.Size = r.size
					part.Transparency = r.transparency
					part.CanCollide = r.canCollide
				end)
			end
		end

		local function releaseAll()
			local list = {}
			for p, _ in pairs(records) do
				list[#list + 1] = p
			end
			for i = 1, #list do
				release(list[i])
			end
		end

		local function buildDashes(wire, size)
			wire:Clear()
			local h = size / 2
			local period = size / DASHES
			local dash = period * DASH_FILL
			for axis = 1, 3 do
				for sa = -1, 1, 2 do
					for sb = -1, 1, 2 do
						for i = 0, DASHES - 1 do
							local t0 = -h + i * period
							local t1 = t0 + dash
							local a = nil
							local b = nil
							if axis == 1 then
								a = Vector3.new(t0, sa * h, sb * h)
								b = Vector3.new(t1, sa * h, sb * h)
							elseif axis == 2 then
								a = Vector3.new(sa * h, t0, sb * h)
								b = Vector3.new(sa * h, t1, sb * h)
							else
								a = Vector3.new(sa * h, sb * h, t0)
								b = Vector3.new(sa * h, sb * h, t1)
							end
							wire:AddLine(a, b)
						end
					end
				end
			end
		end

		local function makeVisual(r, part, want, sz)
			local box = Instance.new("BoxHandleAdornment")
			box.Name = "HitboxFill"
			box.Adornee = part
			box.AlwaysOnTop = true
			box.ZIndex = 1
			box.Color3 = FILL_COLOR
			box.Transparency = FILL_ALPHA
			box.Size = want
			box.Parent = part
			r.box = box

			local wire = Instance.new("WireframeHandleAdornment")
			wire.Name = "HitboxDashes"
			wire.Adornee = part
			wire.AlwaysOnTop = true
			wire.ZIndex = 2
			wire.Color3 = LINE_COLOR
			wire.Transparency = 0
			wire.Parent = part
			r.wire = wire

			local okScale = pcall(function()
				wire.Scale = Vector3.new(sz, sz, sz)
			end)
			r.scaleOK = okScale
			if okScale then
				buildDashes(wire, 1)
			else
				buildDashes(wire, sz)
				r.dashSize = sz
				r.dashTime = os.clock()
			end
		end

		local function applyHitbox(p, origin)
			local char = p.Character
			local part = nil
			local hum = nil
			if char then
				part = char:FindFirstChild("HumanoidRootPart")
				hum = char:FindFirstChildOfClass("Humanoid")
			end
			if not part or not part:IsA("BasePart") or not hum or hum.Health <= 0 or teamSkip(p)
				or (HB.knockedCheck and isKnocked(char)) then
				release(p)
				return
			end
			local r = records[p]
			if r and r.part ~= part then
				release(p)
				r = nil
			end
			if not r then
				r = { part = part, size = part.Size, transparency = part.Transparency, canCollide = part.CanCollide }
				records[p] = r
			end
			local sz = sizeFor((part.Position - origin).Magnitude)
			local want = Vector3.new(sz, sz, sz)
			if (part.Size - want).Magnitude > 0.05 then
				part.Size = want
			end
			if part.CanCollide then
				part.CanCollide = false
			end
			if HB.visualize then
				if not r.box or r.box.Parent ~= part or not r.wire or r.wire.Parent ~= part then
					killVisual(r)
					makeVisual(r, part, want, sz)
				else
					if (r.box.Size - want).Magnitude > 0.05 then
						r.box.Size = want
					end
					if r.scaleOK then
						local sc = r.wire.Scale
						if math.abs(sc.X - sz) > 0.01 then
							r.wire.Scale = Vector3.new(sz, sz, sz)
						end
					elseif r.dashSize ~= sz and os.clock() - (r.dashTime or 0) > 0.1 then
						r.dashSize = sz
						r.dashTime = os.clock()
						buildDashes(r.wire, sz)
					end
				end
			else
				killVisual(r)
			end
		end

		-- the game turns CanCollide back on during physics, so it is switched off again before every step
		local function noCollide()
			for _, r in pairs(records) do
				local part = r.part
				if part and part.Parent and part.CanCollide then
					part.CanCollide = false
				end
			end
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(function()
			if not running then
				return
			end
			if not HB.enabled then
				if next(records) ~= nil then
					releaseAll()
				end
				return
			end
			local mine = player.Character
			local mroot = nil
			if mine then
				mroot = mine:FindFirstChild("HumanoidRootPart")
			end
			local cam = workspace.CurrentCamera
			local origin = Vector3.new(0, 0, 0)
			if mroot then
				origin = mroot.Position
			elseif cam then
				origin = cam.CFrame.Position
			end
			local list = Players:GetPlayers()
			for i = 1, #list do
				local p = list[i]
				if p ~= player then
					pcall(applyHitbox, p, origin)
				end
			end
		end)

		conns[#conns + 1] = RunService.Stepped:Connect(function()
			if running and HB.enabled then
				noCollide()
			end
		end)
		conns[#conns + 1] = RunService.RenderStepped:Connect(function()
			if running and HB.enabled then
				noCollide()
			end
		end)
		conns[#conns + 1] = Players.PlayerRemoving:Connect(function(p)
			release(p)
		end)

		addFeature(needsScroll, 3, {
			title = "Hitbox Expander",
			onToggle = function(on)
				HB.enabled = on
			end,
			build = function(pop, po)
				makeToggleRow(pop, po(), "Visualize", HB.visualize, function(on)
					HB.visualize = on
				end)
				makeToggleRow(pop, po(), "Team Check", HB.teamCheck, function(on)
					HB.teamCheck = on
				end)
				makeToggleRow(pop, po(), "Knocked Check", HB.knockedCheck, function(on)
					HB.knockedCheck = on
				end)
				makeStepper(pop, po(), { name = "Size", min = 1, max = 100, step = 1, fmt = "%d",
					get = function() return HB.size end, set = function(val) HB.size = val end })
				makeToggleRow(pop, po(), "Dynamic", HB.dynamic, function(on)
					HB.dynamic = on
				end)
				makeStepper(pop, po(), { name = "Min Size", min = 1, max = 50, step = 1, fmt = "%d",
					get = function() return HB.dynMin end, set = function(val) HB.dynMin = val end })
				makeStepper(pop, po(), { name = "Full At", min = 10, max = 300, step = 5, fmt = "%d",
					get = function() return HB.dynFar end, set = function(val) HB.dynFar = val end })
			end,
		})

		unloaders[#unloaders + 1] = function()
			HB.enabled = false
			releaseAll()
		end
	end

	---------------------------------------------------------------------
	-- QUALITY OF LIFE: ANIMATIONS
	---------------------------------------------------------------------
	do
		local RESPAWN_ON_RESET = false
		-- asset ids from the official Roblox animation bundle table
		local PACKS = {
			{ name = "Rthro", idle1 = "2510197257", idle2 = "2510196951", walk = "2510202577", run = "2510198475", jump = "2510197830", fall = "2510195892", climb = "2510192778", swim = "2510199791", swimidle = "2510201162" },
			{ name = "Mage", idle1 = "707742142", idle2 = "707855907", walk = "707897309", run = "707861613", jump = "707853694", fall = "707829716", climb = "707826056", swim = "707876443", swimidle = "707894699" },
			{ name = "Zombie", idle1 = "616158929", idle2 = "616160636", walk = "616168032", run = "616163682", jump = "616161997", fall = "616157476", climb = "616156119", swim = "616165109", swimidle = "616166655" },
			{ name = "Elder", idle1 = "845397899", idle2 = "845400520", walk = "845403856", run = "845386501", jump = "845398858", fall = "845396048", climb = "845392038", swim = "845401742", swimidle = "845403127" },
			{ name = "Ninja", idle1 = "656117400", idle2 = "656118341", walk = "656121766", run = "656118852", jump = "656117878", fall = "656115606", climb = "656114359", swim = "656119721", swimidle = "656121397" },
			{ name = "Vampire", idle1 = "1083445855", idle2 = "1083450166", walk = "1083473930", run = "1083462077", jump = "1083455352", fall = "1083443587", climb = "1083439238", swim = "1083464683", swimidle = "1083467779" },
			{ name = "Werewolf", idle1 = "1083195517", idle2 = "1083214717", walk = "1083178339", run = "1083216690", jump = "1083218792", fall = "1083189019", climb = "1083182000", swim = "1083222527", swimidle = "1083225406" },
			{ name = "Levitation", idle1 = "616006778", idle2 = "616008087", walk = "616013216", run = "616010382", jump = "616008936", fall = "616005863", climb = "616003713", swim = "616011509", swimidle = "616012453" },
			{ name = "Astronaut", idle1 = "891621366", idle2 = "891633237", walk = "891636393", run = "891636393", jump = "891627522", fall = "891617961", climb = "891609353", swim = "891639666", swimidle = "891663592" },
			{ name = "Knight", idle1 = "657595757", idle2 = "657568135", walk = "657552124", run = "657564596", jump = "658409194", fall = "657600338", climb = "658360781", swim = "657560551", swimidle = "657557095" },
			{ name = "Pirate", idle1 = "750781874", idle2 = "750782770", walk = "750785693", run = "750783738", jump = "750782230", fall = "750780242", climb = "750779899", swim = "750784579", swimidle = "750785176" },
		}
		local NAMES = { "Default" }
		for i = 1, #PACKS do
			NAMES[i + 1] = PACKS[i].name
		end

		local KNOWN = {}
		for p = 1, #PACKS do
			for k, v in pairs(PACKS[p]) do
				if k ~= "name" then
					KNOWN[v] = true
				end
			end
		end

		local ROWS = {
			{ key = "idle", title = "Idle" },
			{ key = "walk", title = "Walk" },
			{ key = "run", title = "Run" },
			{ key = "jump", title = "Jump" },
			{ key = "fall", title = "Fall" },
			{ key = "swim", title = "Swim" },
			{ key = "climb", title = "Climb" },
		}
		local DETECT = { "walk", "run", "jump", "fall", "swim", "climb" }

		local TARGETS = {
			{ field = "idle1", sel = "idle", folder = "idle", anim = "Animation1", exact = true },
			{ field = "idle2", sel = "idle", folder = "idle", anim = "Animation2", exact = true },
			{ field = "walk", sel = "walk", folder = "walk", anim = "WalkAnim" },
			{ field = "run", sel = "run", folder = "run", anim = "RunAnim" },
			{ field = "jump", sel = "jump", folder = "jump", anim = "JumpAnim" },
			{ field = "fall", sel = "fall", folder = "fall", anim = "FallAnim" },
			{ field = "climb", sel = "climb", folder = "climb", anim = "ClimbAnim" },
			{ field = "swim", sel = "swim", folder = "swim", anim = "Swim" },
			{ field = "swimidle", sel = "swim", folder = "swimidle", anim = "SwimIdle" },
		}

		local enabled = false
		local sel = { idle = 1, walk = 1, run = 1, jump = 1, fall = 1, swim = 1, climb = 1 }
		local defaults = {}
		local defaultNums = {}
		local hasDefaults = false
		local detected = "Game default"
		local applyToken = 0
		local statusLbl = nil
		local dropdowns = {}

		local working = false
		local again = false
		local nextForceDefault = false
		local nextForce = false

		local function num(id)
			return string.match(tostring(id or ""), "(%d+)%s*$")
		end

		local function findAnim(animate, folderName, animName, exact)
			local f = animate:FindFirstChild(folderName)
			if not f then
				return nil
			end
			local a = f:FindFirstChild(animName)
			if a and a:IsA("Animation") then
				return a
			end
			if exact then
				return nil
			end
			local kids = f:GetChildren()
			for i = 1, #kids do
				if kids[i]:IsA("Animation") then
					return kids[i]
				end
			end
			return nil
		end

		local function refreshStatus()
			if not statusLbl or not statusLbl.Parent then
				return
			end
			local char = player.Character
			local hum = nil
			if char then
				hum = char:FindFirstChildOfClass("Humanoid")
			end
			if not char or not char:FindFirstChild("Animate") then
				statusLbl.Text = "No Animate script found yet"
			elseif hum and hum.RigType == Enum.HumanoidRigType.R6 then
				statusLbl.Text = "R6 rig - packages need R15"
			else
				statusLbl.Text = "Your default set: " .. detected
			end
		end

		local function capture(animate)
			defaults = {}
			defaultNums = {}
			for i = 1, #TARGETS do
				local t = TARGETS[i]
				local a = findAnim(animate, t.folder, t.anim, t.exact)
				if a then
					defaults[t.field] = a.AnimationId
					local n = num(a.AnimationId)
					if n then
						defaultNums[n] = true
					end
				end
			end
			hasDefaults = true
			detected = "Game default"
			for p = 1, #PACKS do
				local all = true
				for r = 1, #DETECT do
					local f = DETECT[r]
					if num(defaults[f]) ~= PACKS[p][f] then
						all = false
					end
				end
				if all then
					detected = PACKS[p].name
				end
			end
			refreshStatus()
		end

		-- stops every movement animation that is still playing, so old and new animations never blend
		local function stopMoveTracks(char)
			local hum = char:FindFirstChildOfClass("Humanoid")
			local animator = nil
			if hum then
				animator = hum:FindFirstChildOfClass("Animator")
			end
			if not animator then
				return
			end
			local ok, tracks = pcall(function()
				return animator:GetPlayingAnimationTracks()
			end)
			if not ok or not tracks then
				return
			end
			for i = 1, #tracks do
				local a = tracks[i].Animation
				local n = nil
				if a then
					n = num(a.AnimationId)
				end
				if n and (KNOWN[n] or defaultNums[n]) then
					pcall(function()
						tracks[i]:Stop(0)
					end)
				end
			end
		end

		-- one clean change: script off -> stop old animations -> write ids -> script on
		local function doApply(forceDefault, force)
			local char = player.Character
			local animate = nil
			if char then
				animate = char:FindFirstChild("Animate")
			end
			if not animate or not hasDefaults then
				return
			end
			local changes = {}
			for i = 1, #TARGETS do
				local t = TARGETS[i]
				local a = findAnim(animate, t.folder, t.anim, t.exact)
				local base = defaults[t.field]
				if a and base then
					local want = base
					if enabled and not forceDefault then
						local idx = sel[t.sel]
						if idx > 1 then
							want = "rbxassetid://" .. PACKS[idx - 1][t.field]
						end
					end
					if a.AnimationId ~= want or force then
						changes[#changes + 1] = { a, want }
					end
				end
			end
			if #changes == 0 and not force then
				return
			end
			pcall(function()
				animate.Disabled = true
			end)
			stopMoveTracks(char)
			for i = 1, #changes do
				pcall(function()
					changes[i][1].AnimationId = changes[i][2]
				end)
			end
			task.wait(0.1)
			stopMoveTracks(char)
			pcall(function()
				animate.Disabled = false
			end)
		end

		-- a queue, so two changes never run at the same time
		local function runApply(forceDefault, force)
			if forceDefault then
				nextForceDefault = true
			end
			if force then
				nextForce = true
			end
			if working then
				again = true
				return
			end
			working = true
			task.spawn(function()
				repeat
					again = false
					local fd = nextForceDefault
					local ff = nextForce
					nextForceDefault = false
					nextForce = false
					pcall(doApply, fd, ff)
				until not again
				working = false
			end)
		end

		-- several quick changes become one
		local function schedule()
			applyToken = applyToken + 1
			local tk = applyToken
			task.delay(0.15, function()
				if tk == applyToken and running then
					runApply(false, false)
				end
			end)
		end

		-- every respawn resets the Animate script, so the defaults are read again and the picks re-applied
		local function onCharacter(char)
			hasDefaults = false
			defaults = {}
			defaultNums = {}
			task.spawn(function()
				local animate = char:WaitForChild("Animate", 10)
				if not running or not animate then
					refreshStatus()
					return
				end
				task.wait(0.6)
				if not running or player.Character ~= char then
					return
				end
				capture(animate)
				if enabled then
					runApply(false, false)
				end
			end)
		end

		conns[#conns + 1] = player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end

		local function resetAll()
			for i = 1, #ROWS do
				sel[ROWS[i].key] = 1
				local dd = dropdowns[i]
				if dd then
					dd.refresh()
					dd.setOpen(false)
				end
			end
			applyToken = applyToken + 1
			runApply(true, true)
			if RESPAWN_ON_RESET then
				local char = player.Character
				local hum = nil
				if char then
					hum = char:FindFirstChildOfClass("Humanoid")
				end
				if hum then
					hum.Health = 0
				end
			end
		end

		addFeature(qualScroll, 1, {
			title = "Animations",
			onToggle = function(on)
				enabled = on
				schedule()
			end,
			build = function(pop, po)
				statusLbl = makeNote(pop, po(), "", T.Title)
				refreshStatus()
				for i = 1, #ROWS do
					local row = ROWS[i]
					dropdowns[i] = makeDropdown(pop, po(), row.title, NAMES, function()
						return NAMES[sel[row.key]]
					end, function(val)
						for k = 1, #NAMES do
							if NAMES[k] == val then
								sel[row.key] = k
							end
						end
						schedule()
					end)
				end
				makeButtonRow(pop, po(), "Reset All", resetAll)
			end,
		})

		unloaders[#unloaders + 1] = function()
			enabled = false
			applyToken = applyToken + 1
			runApply(true, false)
		end
	end

	---------------------------------------------------------------------
	-- QUALITY OF LIFE: ANTI AFK (a switch only)
	---------------------------------------------------------------------
	do
		local afkOn = false
		-- Roblox fires Idled after about 20 minutes without input; a fake click resets that timer
		conns[#conns + 1] = player.Idled:Connect(function()
			if not running or not afkOn then
				return
			end
			pcall(function()
				local vu = game:GetService("VirtualUser")
				vu:CaptureController()
				vu:ClickButton2(Vector2.new(0, 0))
			end)
		end)
		addFeature(qualScroll, 2, {
			title = "Anti AFK",
			onToggle = function(on)
				afkOn = on
			end,
		})
		unloaders[#unloaders + 1] = function()
			afkOn = false
		end
	end

	---------------------------------------------------------------------
	-- API
	---------------------------------------------------------------------
	local api = {}
	function api.Destroy()
		if not running then
			return
		end
		closePop()
		for i = 1, #unloaders do
			pcall(unloaders[i])
		end
		running = false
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
