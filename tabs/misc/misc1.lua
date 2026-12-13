-- misc1.lua  (tabs/misc/misc1.lua, the LEFT "Movement" panel of the Misc tab, built by misc.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Same look as trigger.lua: a short list in the Hub's own theme.
--   [#] Walk Speed                     [None]     [#] = square gradient button (click to turn on / off)
--       Speed  |====o-----|  -  50  +             the key box on the right: click it, press a key
--                                                  (Escape / Backspace clears it)
-- The sliders of a feature sit right under its row as  name |bar| - value +   (drag the bar, click - / + or hold
-- to repeat, or click the number and type one). On a narrow page the bar drops to its own line.
--
-- RIGHT-CLICK a row (or its key box) to open its pop-out, floating just under it:
--     mode   always = on while the square is lit, no key needed
--            toggle = the key turns it on / off
--            hold   = on only while the key is held down
--     type   Walk Speed only: velocity / position / slippery
-- "mode" and "type" are drop-downs whose choices open in their OWN small pop-out, so the first pop-out never
-- changes size. While a pop-out is open everything behind it is locked (no hover, no clicks); click anywhere
-- outside or press Escape to close it (a drop-down closes first).
--
-- Every square is OFF each time the script starts. Turning a feature off (or unloading) puts back what it changed.
--
-- Features
--   main    Walk Speed   velocity = pushes your horizontal velocity to the speed (does not touch WalkSpeed)
--                        position = moves your position a little every frame
--                        slippery = velocity with momentum, like on ice (Slide slider: more = more sliding)
--           Jump Power   sets your jump power AND adds the jump speed itself on every jump
--           Inf Jump     press Space in the air: a REAL jump
--           Fly          fly where the camera looks (W A S D, Space = up, Left Ctrl or Q = down)
--           Gravity      a force on your character instead of Workspace.Gravity, so the game cannot set it back
--   extras  Bunny Hop    hold Space: you jump the moment you land and gain speed on every hop up to Max Speed
--           No Clip      walk through walls
--           Spider Man   walk into a wall and you climb it
--           Float        changes your hip height so you hover above the ground
--           Tickrate     roblox flag DFIntS2PhysicsSenderRate (needs setfflag). Switched off for now.
--   zee hood only
--           No Slowdown       clears the slow effects in BodyEffects.Movement and gives your walk speed back
--           No Jump Cooldown  clears BodyEffects.Movement.NoJumping and keeps your jump power up
--
-- Build signature (what misc.lua calls): Misc1.build(body, ctx) -> { Unload = fn }
-- ctx (from misc.lua): Make, Theme, NoDragTag

local Misc1 = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local MODES = { "Always", "Toggle", "Hold" }
local WALK_TYPES = { "Velocity", "Position", "Slippery" }

-- every feature. sliders: key / name / min / max / step / value (start) / fmt, show(f) = when the slider is shown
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
	{ id = "tickrate", title = "Tickrate", disabled = true, note = "[disabled]",
		sliders = { { key = "rate", name = "Send Rate", min = 1, max = 1000, step = 1, value = 240, fmt = "%d" } } },
	{ id = "noslow", title = "No Slowdown",
		sliders = { { key = "speed", name = "Speed", min = 8, max = 60, step = 1, value = 16, fmt = "%d" } } },
	{ id = "nojumpcd", title = "No Jump Cooldown",
		sliders = { { key = "power", name = "Power", min = 20, max = 150, step = 1, value = 50, fmt = "%d" } } },
}

local SECTIONS = {
	{ title = "main", ids = { "walkspeed", "jumppower", "infjump", "fly", "gravity" } },
	{ title = "extras", ids = { "bhop", "noclip", "spider", "float", "tickrate" } },
	{ title = "zee hood only", ids = { "noslow", "nojumpcd" } },
}

function Misc1.build(container, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local TweenService = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")
	local Players = game:GetService("Players")
	local player = Players.LocalPlayer

	-- the Hub colours (with a fallback for each, in case the theme has no such name)
	local C = {
		TEXT_IDLE = T.TEXT_IDLE or Color3.fromRGB(120, 120, 128),
		TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(190, 190, 198),
		TEXT_ACTIVE = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255),
		FACE_TOP = T.FACE_TOP or Color3.fromRGB(34, 34, 40),
		FACE_BOTTOM = T.FACE_BOTTOM or Color3.fromRGB(18, 18, 22),
		OUTLINE = T.OUTLINE or Color3.fromRGB(70, 70, 80),
		INNER_LINE = T.INNER_LINE or Color3.fromRGB(40, 40, 46),
		PANEL_BG = T.PANEL_BG or Color3.fromRGB(16, 16, 18),
	}
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"

	local ROW_H, PANEL_W = 20, 170
	local WHITE = Color3.fromRGB(255, 255, 255)
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local RESIZE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local CLOSE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local running, conns = true, {}
	local listening = nil          -- { btn = key box, f = feature } while a key box waits for a key
	local dragSlider = nil         -- set while a slider is being dragged
	local panel, drop = nil, nil   -- the open pop-out and the open drop-down list: { outer, inner, anchor, w, id }

	local function tw(obj, info, props)
		TweenService:Create(obj, info, props):Play()
	end

	local function text(parent, str, pos, size, font, ts, color, align)
		return mk("TextLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, Position = pos, Size = size, Font = font, Text = str,
			TextSize = ts, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, parent)
	end

	local function stroke(parent, color)
		return mk("UIStroke", { Color = color or C.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
	end

	-- the same point as AbsolutePosition uses (the Hub's ScreenGui does not ignore the top bar)
	local function pressPoint(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			return Vector2.new(input.Position.X, input.Position.Y)
		end
		return UIS:GetMouseLocation() - GuiService:GetGuiInset()
	end

	local function inRect(obj, p)
		local a, s = obj.AbsolutePosition, obj.AbsoluteSize
		return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
	end

	---------------------------------------------------------------------
	-- feature state (every square starts off)
	---------------------------------------------------------------------
	local F, order = {}, {}
	for i = 1, #DEFS do
		local d = DEFS[i]
		local vals = {}
		for k = 1, #(d.sliders or {}) do
			vals[d.sliders[k].key] = d.sliders[k].value
		end
		F[d.id] = {
			def = d, enabled = false, mode = "Always", key = nil, v = vals,
			type = d.types and d.types[1] or nil, toggled = false, held = false, sliderRows = {},
		}
		order[#order + 1] = d.id
	end

	-- config save / load (main/configsave.lua): restore the saved state, and let the hub read the current one
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
	local CFG_ID = "misc1"
	local function cfgGet()
		local out = {}
		for id, f in pairs(F) do
			local vv = {}
			for k, val in pairs(f.v) do
				vv[k] = val
			end
			out[id] = { enabled = f.enabled, mode = f.mode, key = f.key, type = f.type, v = vv }
		end
		return out
	end
	if hubRef and type(hubRef.GetPending) == "function" then
		local init = hubRef.GetPending(CFG_ID)
		if type(init) == "table" then
			for id, st in pairs(init) do
				local f = F[id]
				if f and type(st) == "table" then
					if type(st.enabled) == "boolean" and not f.def.disabled then
						f.enabled = st.enabled
					end
					if type(st.mode) == "string" then
						f.mode = st.mode
					end
					if typeof(st.key) == "EnumItem" then
						f.key = st.key
					end
					if type(st.type) == "string" then
						f.type = st.type
					end
					if type(st.v) == "table" then
						for k, val in pairs(st.v) do
							if f.v[k] ~= nil and typeof(val) == typeof(f.v[k]) then
								f.v[k] = val
							end
						end
					end
				end
			end
		end
		hubRef.Register(CFG_ID, cfgGet)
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

	local function keyText(f)
		if f.key then
			return "[" .. (KEY_SHORT[f.key.Name] or f.key.Name) .. "]"
		end
		return "[None]"
	end

	local list = mk("ScrollingFrame", {
		Name = "MovementList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = C.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, NO_DRAG)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	local screenGui = container:FindFirstAncestorOfClass("ScreenGui") or container

	-- false when the object or a parent up to the gui is hidden (tab switched away)
	local function isShown(o)
		while o and o ~= screenGui do
			if o:IsA("GuiObject") and not o.Visible then
				return false
			end
			o = o.Parent
		end
		return o ~= nil
	end

	---------------------------------------------------------------------
	-- FLOATS: the pop-out of a row and the pop-out of a drop-down are the same kind of thing: a box that fades
	-- in just under its anchor (right edges level), follows it every frame, and smoothly resizes to fit its
	-- content. A drop-down opens its OWN float, so the row's pop-out never changes size.
	---------------------------------------------------------------------
	local function newFloat(anchor, w, z, pad, gap)
		-- a transparent full-screen button right under the float: while the float is open nothing behind it
		-- can be hovered, clicked, dragged or highlighted. It is removed the moment the float closes.
		local blocker = mk("TextButton", {
			Name = "Blocker", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), ZIndex = z - 5, Active = true,
		}, screenGui)
		CollectionService:AddTag(blocker, NO_DRAG)
		local outer = mk("CanvasGroup", {
			Name = "Float", BackgroundColor3 = C.PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true,
			Size = UDim2.fromOffset(w, 0), GroupTransparency = 1, ZIndex = z, Active = true,
		}, screenGui)
		CollectionService:AddTag(outer, NO_DRAG)
		stroke(outer)
		local inner = mk("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, outer)
		mk("UIPadding", {
			PaddingLeft = UDim.new(0, pad), PaddingRight = UDim.new(0, pad), PaddingTop = UDim.new(0, pad), PaddingBottom = UDim.new(0, pad),
		}, inner)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap) }, inner)
		return { outer = outer, inner = inner, anchor = anchor, w = w, blocker = blocker }
	end

	local function placeFloat(f)
		local a, sz, vp = f.anchor.AbsolutePosition, f.anchor.AbsoluteSize, screenGui.AbsoluteSize
		local x = math.clamp(a.X + sz.X - f.w, 4, math.max(4, vp.X - f.w - 4))
		f.outer.Position = UDim2.fromOffset(math.floor(x), math.floor(a.Y + sz.Y + 4))
	end

	local function showFloat(f)
		placeFloat(f)
		tw(f.outer, OPEN, { GroupTransparency = 0 })
	end

	local function killFloat(f)
		pcall(function()
			f.blocker:Destroy()
		end)
		tw(f.outer, CLOSE, { Size = UDim2.fromOffset(f.w, 0), GroupTransparency = 1 })
		task.delay(CLOSE.Time + 0.03, function()
			pcall(function()
				f.outer:Destroy()
			end)
		end)
	end

	local function closeDrop()
		if drop then
			local f = drop
			drop = nil
			if f.onClose then
				f.onClose()
			end
			killFloat(f)
		end
	end

	local function closePanel()
		closeDrop()
		if panel then
			local f = panel
			panel = nil
			killFloat(f)
		end
	end

	-- keeps one open float glued to its anchor and sized to its content; false when it has to close
	local function stepFloat(f)
		if not isShown(f.anchor) then
			return false
		end
		placeFloat(f)
		local want = f.inner.AbsoluteSize.Y
		if math.abs(f.outer.Size.Y.Offset - want) > 0.5 then
			tw(f.outer, RESIZE, { Size = UDim2.fromOffset(f.w, want) })
		end
		return true
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if drop and not stepFloat(drop) then
			closeDrop()
		end
		if panel and not stepFloat(panel) then
			closePanel()
		end
	end)

	-- a click outside the drop-down closes only it; a click outside everything closes both. Escape: drop-down first.
	conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
		if not running or not (panel or drop) then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
			local p = pressPoint(input)
			local inDrop = drop ~= nil and inRect(drop.outer, p)
			local inPanel = panel ~= nil and inRect(panel.outer, p)
			if drop and not inDrop then
				closeDrop()
			end
			if panel and not inPanel and not inDrop then
				closePanel()
			end
		elseif t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape and not listening then
			if drop then
				closeDrop()
			else
				closePanel()
			end
		end
	end)

	conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			dragSlider(input.Position.X)
		end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	---------------------------------------------------------------------
	-- small controls
	---------------------------------------------------------------------
	-- the little gradient square: lit = on. onChange(on) is called when it is clicked (never when disabled).
	local function makeSquare(parent, props, onChange, disabled)
		local startOn = props.Initial and true or false
		props.Initial = nil
		props.AutoButtonColor, props.Text, props.Size = false, "", UDim2.fromOffset(12, 12)
		props.BackgroundColor3, props.BorderSizePixel = C.FACE_BOTTOM, 0
		local box = mk("TextButton", props, parent)
		local line = stroke(box)
		local fill = mk("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = startOn and 0 or 1, BorderSizePixel = 0,
			ZIndex = (props.ZIndex or 1) + 1,
		}, box)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fill)
		if startOn then
			line.Color = C.OUTLINE
		end
		local on = startOn
		local function paint()
			tw(fill, FAST, { BackgroundTransparency = on and 0 or 1 })
			tw(line, FAST, { Color = on and C.OUTLINE or C.INNER_LINE })
		end
		box.MouseEnter:Connect(function()
			if not on and not disabled then
				tw(line, FAST, { Color = C.OUTLINE })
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
		return box
	end

	-- a small filled triangle (the drop-down caret), built from 1px rows. Returns paint(up, color).
	local function makeCaret(parent)
		local holder = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(8, 6),
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, parent)
		local bits = {}
		for i = 0, 2 do
			bits[#bits + 1] = mk("Frame", {
				Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(7 - i * 2, 1), BackgroundColor3 = C.TEXT_IDLE, BorderSizePixel = 0,
			}, holder)
		end
		return function(up, color)
			holder.Rotation = up and 180 or 0
			for i = 1, #bits do
				bits[i].BackgroundColor3 = color
			end
		end
	end

	-- the slider bar: a dark track with a visible outline and a light gradient fill. Returns track, fill.
	local function makeSliderTrack(parent, props)
		props.BackgroundColor3, props.BorderSizePixel = C.FACE_BOTTOM, 0
		local track = mk("Frame", props, parent)
		stroke(track, C.OUTLINE)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fill)
		return track, fill
	end

	-- width of a text in pixels (so a short name leaves more room for the bar / a key box fits its text)
	local function textWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	-- an inline slider row:  name |bar| - value +   Drag the bar, click - / + (hold to repeat) or click the number
	-- and type. When the row is too narrow for the bar next to the name, the bar drops to its own line.
	-- Returns the row. f = the feature, spec = its slider, labelW = width reserved for the name.
	local function addInlineSlider(parent, ord, f, spec, labelW)
		local row = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.fromOffset(labelW + 4, ROW_H), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		local valBox = mk("TextBox", {
			Text = "", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.new(1, -56, 0, 0), Size = UDim2.fromOffset(44, ROW_H), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = C.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		local track, fill = makeSliderTrack(row, {})
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, -5), Size = UDim2.new(1, 0, 0, 18) }, track)

		local function shown()
			return string.format(spec.fmt, f.v[spec.key])
		end
		local function refresh()
			fill.Size = UDim2.new((f.v[spec.key] - spec.min) / (spec.max - spec.min), 0, 1, 0)
			if not valBox:IsFocused() then
				valBox.Text = shown()
			end
		end
		local function setValue(v)
			v = spec.min + math.floor((v - spec.min) / spec.step + 0.5) * spec.step
			f.v[spec.key] = math.clamp(v, spec.min, spec.max)
			refresh()
		end
		valBox.Focused:Connect(function()
			valBox.Text = string.format("%g", f.v[spec.key])
			valBox.TextColor3 = C.TEXT_ACTIVE
		end)
		valBox.FocusLost:Connect(function()
			local n = tonumber(string.match(valBox.Text, "-?%d+%.?%d*"))
			valBox.TextColor3 = C.TEXT_HOVER
			if n then
				setValue(n) -- clamped between min and max
			end
			valBox.Text = shown()
			refresh()
		end)
		local function setFromX(px)
			local w = track.AbsoluteSize.X
			if w > 0 then
				setValue(spec.min + math.clamp((px - track.AbsolutePosition.X) / w, 0, 1) * (spec.max - spec.min))
			end
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = setFromX
				setFromX(input.Position.X)
			end
		end)

		local function stepButton(str, x, dir)
			local b = mk("TextButton", {
				Text = str, AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.new(1, x, 0, 0),
				Size = UDim2.fromOffset(12, ROW_H), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.TEXT_IDLE,
			}, row)
			local token = 0
			b.MouseEnter:Connect(function()
				b.TextColor3 = C.TEXT_HOVER
			end)
			b.MouseLeave:Connect(function()
				token = token + 1
				b.TextColor3 = C.TEXT_IDLE
			end)
			b.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
					local mine = token
					setValue(f.v[spec.key] + dir * spec.step)
					task.spawn(function()
						task.wait(0.35)
						while running and token == mine do
							setValue(f.v[spec.key] + dir * spec.step)
							task.wait(0.05)
						end
					end)
				end
			end)
			b.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
				end
			end)
		end
		stepButton("-", -68, -1)
		stepButton("+", -12, 1)

		local function layout()
			if row.AbsoluteSize.X < 200 then
				row.Size = UDim2.new(1, 0, 0, 34)
				track.Position = UDim2.new(0, 0, 0, 23)
				track.Size = UDim2.new(1, 0, 0, 8)
			else
				row.Size = UDim2.new(1, 0, 0, ROW_H)
				track.Position = UDim2.new(0, labelW + 8, 0, 6)
				track.Size = UDim2.new(1, -(labelW + 8 + 76), 0, 8)
			end
		end
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
		layout()
		refresh()
		return row
	end

	-- a box showing the current value of a setting, with a caret. Clicking it opens the choices in their OWN
	-- pop-out right under the box (same width, fade + grow animation). get() = the value, set(v) = changes it.
	local function makeDropdownBox(row, options, get, set, width)
		local box = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(width or 100, 20),
			BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 3,
		}, row)
		stroke(box, Color3.fromRGB(33, 33, 39))
		local valLbl = text(box, string.lower(get()), UDim2.fromOffset(8, 0), UDim2.new(1, -20, 1, 0), Enum.Font.Gotham, 12, C.TEXT_HOVER)
		valLbl.ZIndex = 4
		local setCaret = makeCaret(box)
		setCaret(false, C.TEXT_IDLE)
		local click = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, box)

		click.Activated:Connect(function()
			if drop and drop.anchor == box then
				closeDrop()
				return
			end
			closeDrop()
			local fl = newFloat(box, box.AbsoluteSize.X, 90, 3, 0)
			fl.onClose = function()
				setCaret(false, C.TEXT_IDLE)
			end
			drop = fl
			setCaret(true, C.TEXT_HOVER)
			for i, opt in ipairs(options) do
				local chosen = get() == opt
				local b = mk("TextButton", {
					LayoutOrder = i, Text = string.lower(opt), AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 20),
					BackgroundColor3 = WHITE, BackgroundTransparency = chosen and 0.85 or 1, BorderSizePixel = 0,
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = chosen and C.TEXT_ACTIVE or C.TEXT_IDLE,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, fl.inner)
				mk("UIPadding", { PaddingLeft = UDim.new(0, 5) }, b)
				b.MouseEnter:Connect(function()
					tw(b, FAST, { BackgroundTransparency = 0.85 })
					if not chosen then
						b.TextColor3 = C.TEXT_HOVER
					end
				end)
				b.MouseLeave:Connect(function()
					tw(b, FAST, { BackgroundTransparency = chosen and 0.85 or 1 })
					if not chosen then
						b.TextColor3 = C.TEXT_IDLE
					end
				end)
				b.Activated:Connect(function()
					set(opt)
					valLbl.Text = string.lower(opt)
					closeDrop()
				end)
			end
			showFloat(fl)
		end)
		return box
	end

	local function addDropdownRow(parent, ord, title, options, get, set)
		local row = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, title, UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		makeDropdownBox(row, options, get, set, 100)
	end

	-- the content of a feature's pop-out: mode (and type for Walk Speed)
	local function fillPanel(inner, f)
		addDropdownRow(inner, 1, "mode", MODES,
			function()
				return f.mode
			end,
			function(v)
				f.mode = v
				f.toggled = false
				f.held = false
			end)
		if f.def.types then
			addDropdownRow(inner, 2, "type", f.def.types,
				function()
					return f.type
				end,
				function(v)
					f.type = v
					f.slipReset = true
					f.applyShow()
				end)
		end
	end

	local function toggleRowPanel(anchor, f)
		if panel and panel.id == f.def.id then
			closePanel()
			return
		end
		closePanel()
		local fl = newFloat(anchor, PANEL_W, 80, 8, 8)
		fl.id = f.def.id
		panel = fl
		fillPanel(fl.inner, f)
		showFloat(fl)
	end

	---------------------------------------------------------------------
	-- key box: "[None]" until set, narrows to "[...]" while you pick a key, then smoothly widens to fit whatever
	-- it ends up showing. Click it, then press a key (Escape / Backspace clears it).
	---------------------------------------------------------------------
	local function keyWidth(str)
		return math.max(30, textWidth(str) + 10)
	end

	local function keyColor(f)
		return f.key and C.TEXT_HOVER or C.TEXT_IDLE
	end

	local function fitKey(btn, str)
		btn.Text = str
		tw(btn, FAST, { Size = UDim2.fromOffset(keyWidth(str), ROW_H) })
	end

	---------------------------------------------------------------------
	-- rows
	---------------------------------------------------------------------
	local function buildRow(parent, ord, f)
		local d = f.def
		local r = mk("Frame", { Name = d.id, LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, r)
		local nameLbl = text(r, d.title, UDim2.fromOffset(20, 0), UDim2.new(1, -90, 1, 0), Enum.Font.Gotham, 12, f.enabled and C.TEXT_ACTIVE or C.TEXT_IDLE)
		nameLbl.ZIndex = 2

		if d.note then
			local nl = text(r, d.note, UDim2.fromOffset(20 + textWidth(d.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
				Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))
			nl.ZIndex = 2
		end

		-- the key box
		local k = mk("TextButton", {
			AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(keyWidth(keyText(f)), ROW_H), BackgroundTransparency = 1, Font = Enum.Font.Gotham,
			TextSize = 12, Text = keyText(f), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, TextColor3 = keyColor(f),
		}, r)
		f.keyBtn = k
		k.MouseEnter:Connect(function()
			if not (listening and listening.btn == k) then
				k.TextColor3 = C.TEXT_ACTIVE
			end
		end)
		k.MouseLeave:Connect(function()
			if not (listening and listening.btn == k) then
				k.TextColor3 = keyColor(f)
			end
		end)
		k.Activated:Connect(function()
			local wasMe = listening ~= nil and listening.btn == k
			if listening then
				fitKey(listening.btn, keyText(listening.f))
				listening = nil
			end
			if wasMe then
				return
			end
			listening = { btn = k, f = f }
			k.TextColor3 = C.TEXT_ACTIVE
			fitKey(k, "[...]")
		end)

		local function openThis()
			toggleRowPanel(k, f)
		end
		hit.MouseButton2Click:Connect(openThis)
		k.MouseButton2Click:Connect(openThis)

		-- the square
		local box = makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2, Initial = f.enabled },
			function(v)
				f.enabled = v
				f.toggled = false
				f.held = false
				tw(nameLbl, FAST, { TextColor3 = v and C.TEXT_ACTIVE or C.TEXT_IDLE })
			end, d.disabled)
		box.MouseButton2Click:Connect(openThis)

		hit.MouseEnter:Connect(function()
			if not f.enabled then
				tw(nameLbl, FAST, { TextColor3 = C.TEXT_HOVER })
			end
		end)
		hit.MouseLeave:Connect(function()
			tw(nameLbl, FAST, { TextColor3 = f.enabled and C.TEXT_ACTIVE or C.TEXT_IDLE })
		end)
	end

	for si, sec in ipairs(SECTIONS) do
		if si > 1 then
			mk("Frame", {
				Name = "Divider" .. si, LayoutOrder = si * 2 - 1, Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = C.INNER_LINE, BorderSizePixel = 0,
			}, list)
		end
		local box = mk("Frame", {
			Name = sec.title, LayoutOrder = si * 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, list)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, box)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, box)
		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, box)
		text(head, sec.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 12, C.TEXT_ACTIVE)

		local n = 1
		for _, id in ipairs(sec.ids) do
			local f = F[id]
			n = n + 1
			buildRow(box, n, f)
			-- the sliders of one feature share the width of their longest name, so their bars line up
			local labelW = 0
			for _, spec in ipairs(f.def.sliders or {}) do
				labelW = math.max(labelW, textWidth(spec.name))
			end
			for _, spec in ipairs(f.def.sliders or {}) do
				n = n + 1
				f.sliderRows[#f.sliderRows + 1] = { spec = spec, row = addInlineSlider(box, n, f, spec, labelW) }
			end
			-- a slider with a show() (Slide for Slippery) is only shown while it applies
			f.applyShow = function()
				for i = 1, #f.sliderRows do
					local sr = f.sliderRows[i]
					if sr.spec.show then
						sr.row.Visible = sr.spec.show(f) and true or false
					end
				end
			end
			f.applyShow()
		end
	end

	---------------------------------------------------------------------
	-- KEYBINDS
	---------------------------------------------------------------------
	conns[#conns + 1] = UIS.InputBegan:Connect(function(input, processed)
		if not running or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		-- a key box is waiting for a key
		if listening then
			local l = listening
			listening = nil
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				l.f.key = nil
			elseif input.KeyCode ~= Enum.KeyCode.Unknown then
				l.f.key = input.KeyCode
			end
			l.f.toggled = false
			l.f.held = false
			l.btn.TextColor3 = keyColor(l.f)
			fitKey(l.btn, keyText(l.f))
			return
		end

		if processed or UIS:GetFocusedTextBox() then
			return
		end
		for i = 1, #order do
			local f = F[order[i]]
			if f.key and f.key == input.KeyCode then
				if f.mode == "Toggle" then
					f.toggled = not f.toggled
				elseif f.mode == "Hold" then
					f.held = true
				end
			end
		end
	end)

	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		for i = 1, #order do
			local f = F[order[i]]
			if f.key and f.key == input.KeyCode and f.mode == "Hold" and f.held then
				f.held = false
			end
		end
	end)

	---------------------------------------------------------------------
	-- THE MOVEMENT CODE
	---------------------------------------------------------------------
	local act = {}            -- which features are active this frame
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

	-- the jump speed to use: the Jump Power slider, or what the humanoid has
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

	-- the lowest jump power No Jump Cooldown allows
	local function jumpFloor()
		local fl = F.nojumpcd.v.power
		if act.jumppower then
			fl = math.min(fl, F.jumppower.v.power)
		end
		return fl
	end

	-- the BodyEffects folder of this character (Zee Hood: also looked up in workspace.Players)
	local function getEffects(char)
		local be = char:FindFirstChild("BodyEffects")
		if be == nil then
			local folder = workspace:FindFirstChild("Players")
			local model = folder and folder:FindFirstChild(char.Name)
			be = model and model:FindFirstChild("BodyEffects")
		end
		return be
	end

	-- No Slowdown: clear the slow effects and give the walk speed back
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
			-- knocked out players stay slow
			local ko = be:FindFirstChild("K.O")
			if ko and ko:IsA("BoolValue") and ko.Value then
				return
			end
		end
		if hum.WalkSpeed < F.noslow.v.speed then
			hum.WalkSpeed = F.noslow.v.speed
		end
	end

	-- No Jump Cooldown: clear the block and put the jump power back
	local function fixJump(char, hum)
		local be = getEffects(char)
		if be then
			local mv = be:FindFirstChild("Movement")
			local nj = mv and mv:FindFirstChild("NoJumping")
			if nj then
				pcall(function()
					nj:Destroy()
				end)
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

	-- blocks the game's own writes of a lower JumpPower (only when the executor can hook metamethods)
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

	-- Tickrate = how often the client sends your physics (position) to the server (flag DFIntS2PhysicsSenderRate)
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
		origJump, origHip = nil, nil
		flyBV, flyBG, flyPS = nil, nil, nil
		gravAtt, gravVF = nil, nil
		ncParts = {}
		slipVel, bhopSpeed = nil, nil
		bhopAir, pendingJump = false, false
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
		for i = 1, #order do
			a[order[i]] = isActive(F[order[i]])
		end
		act = a
		return a
	end

	-- Heartbeat: forces, fly, float, jump power, tickrate, no slowdown, no jump cooldown
	local function stepHB(dt)
		local a = computeActive()

		-- tickrate (the physics sender rate flag)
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

		-- jump cooldown hook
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

		-- the type of Walk Speed was changed: forget the slide speed
		if F.walkspeed.slipReset then
			F.walkspeed.slipReset = false
			slipVel = nil
		end

		local spaceDown = UIS:IsKeyDown(Enum.KeyCode.Space) or hum.Jump

		-- gravity: a force on the character that cancels the world gravity and adds the wanted one
		if a.gravity then
			if gravVF == nil or gravVF.Parent ~= hrp then
				gravStop()
				gravAtt = Instance.new("Attachment")
				gravAtt.Name = "Y1GravAtt"
				gravAtt.Parent = hrp
				gravVF = Instance.new("VectorForce")
				gravVF.Name = "Y1Grav"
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

		-- zee hood: no slowdown / no jump cooldown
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
				if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.Q) then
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

		-- walk speed: velocity / slippery are set again here (the physics step also sets them)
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

		-- no clip: collisions are reset every physics step, so this runs here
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
		local spaceDown = UIS:IsKeyDown(Enum.KeyCode.Space) or hum.Jump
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
				-- hit a wall: the real speed is much lower, so do not keep pushing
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

	-- inf jump: a REAL jump in mid air (the humanoid jumps and your upward speed is set to the jump speed)
	conns[#conns + 1] = UIS.JumpRequest:Connect(function()
		if not running or not act.infjump then
			return
		end
		local now = os.clock()
		if now - lastAirJump < 0.12 then
			return
		end
		local _, hum, hrp = getChar()
		if not hum or not hrp or hum.Health <= 0 or hum.FloorMaterial ~= Enum.Material.Air then
			return
		end
		lastAirJump = now
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		local vel = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(vel.X, jumpVelocity(hum), vel.Z)
	end)

	---------------------------------------------------------------------
	-- unload: switch everything off and put the original values back
	---------------------------------------------------------------------
	local function unload()
		if not running then
			return
		end
		closePanel()
		for i = 1, #order do
			local f = F[order[i]]
			f.enabled, f.toggled, f.held = false, false, false
		end
		pcall(stepHB, 0.016)
		hookOn = false
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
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
		if list.Parent then
			list:Destroy()
		end
	end

	return { Features = F, Unload = unload }
end

return Misc1
