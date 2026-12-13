-- tabs/word/world1.lua  (repo: rreruinz/why148modulesset, path: tabs/word/world1.lua)
-- Roblox Lua. Built into the LEFT "World" box by tabs/word/world.lua.
-- Same look as misc1.lua: a gradient square toggles a feature, sliders sit under it (drag the bar, click - / +,
-- or click the number and type). Colors have a small swatch on the right of the row; click it to open the picker.
--
--   camera:    Field of view
--   lighting:  Ambience, Fullbright, Custom exposure, Custom brightness, No shadows, Color correction
--   fog:       Custom fog, No fog, Atmosphere (color, density, offset, haze, glare)
--   time:      Custom time, Time freeze, Time speed
--   effects:   Bloom, Blur, Sun rays, Remove game effects
--
-- Everything is off at start. Turning a feature off (or unloading) puts the game's own value back. While one is on it
-- is re-applied every frame. Effects made here are named Y1... and are destroyed again when switched off.
-- Features that write the same value (Custom fog / No fog, Custom time / Time freeze / Time speed, Ambience /
-- Fullbright) should not be on at the same time.
-- build(container, ctx) returns { Features, Unload }

local World1 = {}

function World1.build(container, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local TweenService = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")
	local Lighting = game:GetService("Lighting")

	local C = {
		TEXT_IDLE = T.TEXT_IDLE or Color3.fromRGB(120, 120, 128),
		TEXT_HOVER = T.TEXT_HOVER or Color3.fromRGB(190, 190, 198),
		TEXT_ACTIVE = T.TEXT_ACTIVE or Color3.fromRGB(255, 255, 255),
		FACE_BOTTOM = T.FACE_BOTTOM or Color3.fromRGB(18, 18, 22),
		OUTLINE = T.OUTLINE or Color3.fromRGB(70, 70, 80),
		INNER_LINE = T.INNER_LINE or Color3.fromRGB(40, 40, 46),
	}
	local NO_DRAG = ctx.NoDragTag or "HubNoDrag"
	local ROW_H = 20
	local WHITE = Color3.fromRGB(255, 255, 255)
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local running, conns = true, {}
	local dragSlider = nil -- set while a slider / picker is being dragged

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

	local function pressPoint(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			return Vector2.new(input.Position.X, input.Position.Y)
		end
		return UIS:GetMouseLocation() - GuiService:GetGuiInset()
	end

	local function textWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	---------------------------------------------------------------------
	-- the game's current values (used as the starting values of the sliders)
	---------------------------------------------------------------------
	local cam = workspace.CurrentCamera
	local startFog = Lighting.FogEnd
	if startFog > 5000 or startFog < 10 then
		startFog = 500
	end

	---------------------------------------------------------------------
	-- features
	---------------------------------------------------------------------
	local function atmosphere()
		return Lighting:FindFirstChildOfClass("Atmosphere")
	end

	local atm0 = Lighting:FindFirstChildOfClass("Atmosphere")

	-- remembers the game's own Atmosphere so it can be put back
	local function grabAtm(o)
		local a = Lighting:FindFirstChildOfClass("Atmosphere")
		if a and string.sub(a.Name, 1, 2) ~= "Y1" then
			o.atm = a
			o.props = { Density = a.Density, Offset = a.Offset, Color = a.Color, Decay = a.Decay, Glare = a.Glare, Haze = a.Haze }
		end
	end
	local function putAtm(o)
		if o.created and o.created.Parent then
			o.created:Destroy()
		end
		if o.atm and o.atm.Parent and o.props then
			for k, v in pairs(o.props) do
				pcall(function()
					o.atm[k] = v
				end)
			end
		end
	end
	-- an effect made by this script (named Y1...), created once while the feature is on and destroyed when it is off
	local function fx(f, class, name)
		local e = f.orig.fx
		if not e or not e.Parent then
			e = Instance.new(class)
			e.Name = name
			e.Parent = Lighting
			f.orig.fx = e
		end
		e.Enabled = true
		return e
	end
	local function dropFx(o)
		if o.fx then
			pcall(function()
				o.fx:Destroy()
			end)
		end
	end

	local DEFS = {
		{
			id = "fov", title = "Field of view",
			sliders = { { key = "fov", name = "FOV", min = 1, max = 120, step = 1, value = 70, fmt = "%d" } },
			capture = function(o)
				local c = workspace.CurrentCamera
				o.fov = c and c.FieldOfView
			end,
			apply = function(f)
				local c = workspace.CurrentCamera
				if c then
					c.FieldOfView = f.v.fov
				end
			end,
			restore = function(o)
				local c = workspace.CurrentCamera
				if c and o.fov then
					c.FieldOfView = o.fov
				end
			end,
		},
		{
			id = "ambience", title = "Ambience", color = { key = "color", value = Lighting.Ambient },
			capture = function(o)
				o.ambient, o.outdoor = Lighting.Ambient, Lighting.OutdoorAmbient
			end,
			apply = function(f)
				Lighting.Ambient = f.v.color
				Lighting.OutdoorAmbient = f.v.color
			end,
			restore = function(o)
				if o.ambient then
					Lighting.Ambient = o.ambient
					Lighting.OutdoorAmbient = o.outdoor
				end
			end,
		},
		{
			id = "fog", title = "Custom fog", color = { key = "color", value = Lighting.FogColor },
			sliders = { { key = "dist", name = "Distance", min = 10, max = 5000, step = 10, value = startFog, fmt = "%d" } },
			capture = function(o)
				o.start, o.fend, o.color = Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor
				local a = atmosphere()
				if a then
					o.atm, o.density, o.haze = a, a.Density, a.Haze
				end
			end,
			apply = function(f)
				Lighting.FogColor = f.v.color
				Lighting.FogStart = 0
				Lighting.FogEnd = f.v.dist
				local a = atmosphere() -- an Atmosphere draws its own fog over this one, so it is turned down meanwhile
				if a then
					if not f.orig.atm then
						f.orig.atm, f.orig.density, f.orig.haze = a, a.Density, a.Haze
					end
					a.Density = 0
					a.Haze = 0
				end
			end,
			restore = function(o)
				if o.start then
					Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = o.start, o.fend, o.color
				end
				if o.atm and o.atm.Parent then
					o.atm.Density, o.atm.Haze = o.density, o.haze
				end
			end,
		},
		{
			id = "exposure", title = "Custom exposure",
			sliders = { { key = "value", name = "Exposure", min = -5, max = 5, step = 0.1, value = 0, fmt = "%.1f" } },
			capture = function(o)
				o.value = Lighting.ExposureCompensation
			end,
			apply = function(f)
				Lighting.ExposureCompensation = f.v.value
			end,
			restore = function(o)
				if o.value ~= nil then
					Lighting.ExposureCompensation = o.value
				end
			end,
		},
		{
			id = "brightness", title = "Custom brightness",
			sliders = { { key = "value", name = "Brightness", min = 0, max = 10, step = 0.1, value = math.clamp(Lighting.Brightness, 0, 10), fmt = "%.1f" } },
			capture = function(o)
				o.value = Lighting.Brightness
			end,
			apply = function(f)
				Lighting.Brightness = f.v.value
			end,
			restore = function(o)
				if o.value ~= nil then
					Lighting.Brightness = o.value
				end
			end,
		},
		{
			id = "time", title = "Custom time",
			sliders = { { key = "value", name = "Time", min = 0, max = 24, step = 0.1, value = math.clamp(Lighting.ClockTime, 0, 24), fmt = "%.1f" } },
			capture = function(o)
				o.value = Lighting.ClockTime
			end,
			apply = function(f)
				Lighting.ClockTime = f.v.value
			end,
			restore = function(o)
				if o.value ~= nil then
					Lighting.ClockTime = o.value
				end
			end,
		},
		{
			id = "noshadows", title = "No shadows",
			capture = function(o)
				o.value = Lighting.GlobalShadows
			end,
			apply = function()
				Lighting.GlobalShadows = false
			end,
			restore = function(o)
				if o.value ~= nil then
					Lighting.GlobalShadows = o.value
				end
			end,
		},
		{
			id = "atmosphere", title = "Atmosphere", color = { key = "color", value = atm0 and atm0.Color or Color3.fromRGB(199, 199, 199) },
			sliders = {
				{ key = "density", name = "Density", min = 0, max = 1, step = 0.01, value = atm0 and atm0.Density or 0.3, fmt = "%.2f" },
				{ key = "offset", name = "Offset", min = 0, max = 1, step = 0.01, value = atm0 and atm0.Offset or 0, fmt = "%.2f" },
				{ key = "haze", name = "Haze", min = 0, max = 10, step = 0.1, value = atm0 and atm0.Haze or 0, fmt = "%.1f" },
				{ key = "glare", name = "Glare", min = 0, max = 10, step = 0.1, value = atm0 and atm0.Glare or 0, fmt = "%.1f" },
			},
			capture = function(o)
				grabAtm(o)
			end,
			apply = function(f)
				local a = f.orig.atm
				if not a or not a.Parent then
					a = f.orig.created
					if not a or not a.Parent then
						a = Instance.new("Atmosphere")
						a.Name = "Y1Atmosphere"
						a.Parent = Lighting
						f.orig.created = a
					end
				end
				a.Density = f.v.density
				a.Offset = f.v.offset
				a.Haze = f.v.haze
				a.Glare = f.v.glare
				a.Color = f.v.color
			end,
			restore = function(o)
				putAtm(o)
			end,
		},
		{
			id = "nofog", title = "No fog",
			capture = function(o)
				o.start, o.fend = Lighting.FogStart, Lighting.FogEnd
				grabAtm(o)
			end,
			apply = function(f)
				Lighting.FogStart = 1e8
				Lighting.FogEnd = 1e9
				local a = f.orig.atm
				if a and a.Parent then
					a.Density = 0
					a.Haze = 0
				end
			end,
			restore = function(o)
				if o.start then
					Lighting.FogStart, Lighting.FogEnd = o.start, o.fend
				end
				putAtm(o)
			end,
		},
		{
			id = "freeze", title = "Time freeze",
			capture = function(o)
				o.value = Lighting.ClockTime
			end,
			apply = function(f)
				Lighting.ClockTime = f.orig.value
			end,
			restore = function(o)
				-- the clock just carries on from where it was frozen
			end,
		},
		{
			id = "speed", title = "Time speed",
			sliders = { { key = "speed", name = "Speed", min = 0, max = 2, step = 0.01, value = 0.1, fmt = "%.2f" } },
			note = "game hours per second",
			capture = function(o)
				o.cur = Lighting.ClockTime
			end,
			apply = function(f, dt)
				f.orig.cur = (f.orig.cur + (dt or 0) * f.v.speed) % 24
				Lighting.ClockTime = f.orig.cur
			end,
			restore = function(o)
			end,
		},
		{
			id = "fullbright", title = "Fullbright",
			sliders = { { key = "level", name = "Level", min = 0, max = 255, step = 1, value = 178, fmt = "%d" } },
			capture = function(o)
				o.ambient, o.outdoor, o.bright, o.shadows = Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness, Lighting.GlobalShadows
			end,
			apply = function(f)
				local l = f.v.level
				local c = Color3.fromRGB(l, l, l)
				Lighting.Ambient = c
				Lighting.OutdoorAmbient = c
				Lighting.Brightness = 2
				Lighting.GlobalShadows = false
			end,
			restore = function(o)
				if o.ambient then
					Lighting.Ambient, Lighting.OutdoorAmbient = o.ambient, o.outdoor
					Lighting.Brightness, Lighting.GlobalShadows = o.bright, o.shadows
				end
			end,
		},
		{
			id = "colorcorrection", title = "Color correction", color = { key = "tint", value = Color3.fromRGB(255, 255, 255) },
			sliders = {
				{ key = "saturation", name = "Saturation", min = -1, max = 3, step = 0.05, value = 0, fmt = "%.2f" },
				{ key = "contrast", name = "Contrast", min = -1, max = 1, step = 0.05, value = 0, fmt = "%.2f" },
				{ key = "brightness", name = "Brightness", min = -1, max = 1, step = 0.05, value = 0, fmt = "%.2f" },
			},
			capture = function() end,
			apply = function(f)
				local e = fx(f, "ColorCorrectionEffect", "Y1ColorCorrection")
				e.Saturation = f.v.saturation
				e.Contrast = f.v.contrast
				e.Brightness = f.v.brightness
				e.TintColor = f.v.tint
			end,
			restore = function(o)
				dropFx(o)
			end,
		},
		{
			id = "bloom", title = "Bloom",
			sliders = {
				{ key = "intensity", name = "Intensity", min = 0, max = 5, step = 0.1, value = 1, fmt = "%.1f" },
				{ key = "size", name = "Size", min = 0, max = 56, step = 1, value = 24, fmt = "%d" },
				{ key = "threshold", name = "Threshold", min = 0, max = 4, step = 0.1, value = 1, fmt = "%.1f" },
			},
			capture = function() end,
			apply = function(f)
				local e = fx(f, "BloomEffect", "Y1Bloom")
				e.Intensity = f.v.intensity
				e.Size = f.v.size
				e.Threshold = f.v.threshold
			end,
			restore = function(o)
				dropFx(o)
			end,
		},
		{
			id = "blur", title = "Blur",
			sliders = { { key = "size", name = "Size", min = 0, max = 56, step = 1, value = 12, fmt = "%d" } },
			capture = function() end,
			apply = function(f)
				local e = fx(f, "BlurEffect", "Y1Blur")
				e.Size = f.v.size
			end,
			restore = function(o)
				dropFx(o)
			end,
		},
		{
			id = "sunrays", title = "Sun rays",
			sliders = {
				{ key = "intensity", name = "Intensity", min = 0, max = 1, step = 0.01, value = 0.25, fmt = "%.2f" },
				{ key = "spread", name = "Spread", min = 0, max = 1, step = 0.01, value = 1, fmt = "%.2f" },
			},
			capture = function() end,
			apply = function(f)
				local e = fx(f, "SunRaysEffect", "Y1SunRays")
				e.Intensity = f.v.intensity
				e.Spread = f.v.spread
			end,
			restore = function(o)
				dropFx(o)
			end,
		},
		{
			id = "noeffects", title = "Remove game effects",
			capture = function(o)
				o.list = {}
			end,
			apply = function(f)
				local lists = { Lighting:GetChildren() }
				local c = workspace.CurrentCamera
				if c then
					lists[2] = c:GetChildren()
				end
				for li = 1, #lists do
					for _, e in ipairs(lists[li]) do
						if e:IsA("PostEffect") and string.sub(e.Name, 1, 2) ~= "Y1" then
							if f.orig.list[e] == nil then
								f.orig.list[e] = e.Enabled
							end
							e.Enabled = false
						end
					end
				end
			end,
			restore = function(o)
				for e, en in pairs(o.list or {}) do
					if e.Parent then
						e.Enabled = en
					end
				end
			end,
		},
	}

	local SECTIONS = {
		{ title = "camera", ids = { "fov" } },
		{ title = "lighting", ids = { "ambience", "fullbright", "exposure", "brightness", "noshadows", "colorcorrection" } },
		{ title = "fog", ids = { "fog", "nofog", "atmosphere" } },
		{ title = "time", ids = { "time", "freeze", "speed" } },
		{ title = "effects", ids = { "bloom", "blur", "sunrays", "noeffects" } },
	}

	local F, order = {}, {}
	for i = 1, #DEFS do
		local d = DEFS[i]
		local vals = {}
		for k = 1, #(d.sliders or {}) do
			vals[d.sliders[k].key] = d.sliders[k].value
		end
		if d.color then
			vals[d.color.key] = d.color.value
		end
		F[d.id] = { def = d, enabled = false, v = vals, orig = {} }
		order[#order + 1] = d.id
	end

	local function setEnabled(f, on)
		if on == f.enabled then
			return
		end
		f.enabled = on
		if on then
			f.orig = {}
			pcall(f.def.capture, f.orig)
		else
			pcall(f.def.restore, f.orig)
			f.orig = {}
		end
	end

	conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
		if not running then
			return
		end
		for i = 1, #order do
			local f = F[order[i]]
			if f.enabled then
				pcall(f.def.apply, f, dt)
			end
		end
	end)

	-- config save / load (main/configsave.lua): restore the saved state, and let the hub read the current one
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
	local CFG_ID = "world1"
	local function cfgGet()
		local out = {}
		for id, f in pairs(F) do
			local vv = {}
			for k, val in pairs(f.v) do
				vv[k] = val
			end
			out[id] = { enabled = f.enabled, v = vv }
		end
		return out
	end
	if hubRef and type(hubRef.GetPending) == "function" then
		local init = hubRef.GetPending(CFG_ID)
		if type(init) == "table" then
			for id, st in pairs(init) do
				local f = F[id]
				if f and type(st) == "table" and type(st.v) == "table" then
					for k, val in pairs(st.v) do
						if f.v[k] ~= nil and typeof(val) == typeof(f.v[k]) then
							f.v[k] = val
						end
					end
				end
			end
			for id, st in pairs(init) do -- switch on after the values are in
				local f = F[id]
				if f and type(st) == "table" and st.enabled == true then
					setEnabled(f, true)
				end
			end
		end
		hubRef.Register(CFG_ID, cfgGet)
	end

	---------------------------------------------------------------------
	-- UI
	---------------------------------------------------------------------
	local list = mk("ScrollingFrame", {
		Name = "World1List", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = C.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, NO_DRAG)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	conns[#conns + 1] = UIS.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local pt = pressPoint(input)
			dragSlider(pt.X, pt.Y)
		end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	-- the little gradient square: lit = on
	local function makeSquare(parent, props, onChange)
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
			if not on then
				tw(line, FAST, { Color = C.OUTLINE })
			end
		end)
		box.MouseLeave:Connect(paint)
		box.Activated:Connect(function()
			on = not on
			paint()
			onChange(on)
		end)
		return box
	end

	local function makeSliderTrack(parent, props)
		props.BackgroundColor3, props.BorderSizePixel = C.FACE_BOTTOM, 0
		local track = mk("Frame", props, parent)
		stroke(track, C.OUTLINE)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fill)
		return track, fill
	end

	-- inline slider:  name |bar| - value +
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
				setValue(n)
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
				setFromX(pressPoint(input).X)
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

	-- colour picker: a saturation / brightness square with a hue bar, and a hex box
	local function hexOf(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end

	local function parseHex(str)
		local h = string.match(str, "^%s*#?(%x+)%s*$")
		if not h then
			return nil
		end
		if #h == 3 then
			h = string.sub(h, 1, 1) .. string.sub(h, 1, 1) .. string.sub(h, 2, 2) .. string.sub(h, 2, 2)
				.. string.sub(h, 3, 3) .. string.sub(h, 3, 3)
		end
		if #h ~= 6 then
			return nil
		end
		return Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16))
	end

	-- returns the holder (hidden until the swatch is clicked). onColor() runs after every change.
	local function addColorPicker(parent, ord, f, key, onColor)
		local SQ_H, BAR_W = 96, 14
		local h, s, v = f.v[key]:ToHSV()

		local holder = mk("Frame", {
			LayoutOrder = ord, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			Visible = false,
		}, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, holder)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 20), PaddingBottom = UDim.new(0, 2) }, holder)

		local area = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, SQ_H), BackgroundTransparency = 1 }, holder)
		local sv = mk("Frame", { Size = UDim2.new(1, -(BAR_W + 6), 1, 0), BackgroundColor3 = Color3.fromHSV(h, 1, 1), BorderSizePixel = 0 }, area)
		stroke(sv, C.OUTLINE)
		local white = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, sv)
		mk("UIGradient", { Transparency = NumberSequence.new(0, 1) }, white)
		local black = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, sv)
		mk("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, black)
		local svMark = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3,
		}, sv)
		mk("UICorner", { CornerRadius = UDim.new(1, 0) }, svMark)
		mk("UIStroke", { Color = WHITE, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, svMark)
		local svHit = mk("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, sv)

		local hue = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, BAR_W, 1, 0),
			BackgroundColor3 = WHITE, BorderSizePixel = 0,
		}, area)
		stroke(hue, C.OUTLINE)
		local stops = {}
		for i = 0, 6 do
			stops[#stops + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i == 6 and 0 or i / 6, 1, 1))
		end
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops) }, hue)
		local hueMark = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, 4, 0, 3), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3,
		}, hue)
		mk("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hueMark)
		local hueHit = mk("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, hue)

		local hexRow = mk("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, holder)
		local hexBack = mk("Frame", { Size = UDim2.new(1, -34, 1, 0), BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0 }, hexRow)
		stroke(hexBack, Color3.fromRGB(33, 33, 39))
		local hexBox = mk("TextBox", {
			Text = "", PlaceholderText = "#RRGGBB", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -10, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = C.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
		}, hexBack)
		text(hexRow, "hex", UDim2.new(1, -30, 0, 0), UDim2.fromOffset(30, 20), Enum.Font.Gotham, 12, C.TEXT_IDLE, Enum.TextXAlignment.Right)

		local function place()
			sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			svMark.Position = UDim2.fromScale(s, 1 - v)
			hueMark.Position = UDim2.fromScale(0.5, h)
			if not hexBox:IsFocused() then
				hexBox.Text = hexOf(Color3.fromHSV(h, s, v))
			end
		end
		local function apply()
			place()
			f.v[key] = Color3.fromHSV(h, s, v)
			if onColor then
				onColor()
			end
		end
		local function setSV(px, py)
			local a, sz = sv.AbsolutePosition, sv.AbsoluteSize
			if sz.X <= 0 or sz.Y <= 0 then
				return
			end
			s = math.clamp((px - a.X) / sz.X, 0, 1)
			v = 1 - math.clamp((py - a.Y) / sz.Y, 0, 1)
			apply()
		end
		local function setHue(_, py)
			local a, sz = hue.AbsolutePosition, hue.AbsoluteSize
			if sz.Y <= 0 then
				return
			end
			h = math.clamp((py - a.Y) / sz.Y, 0, 1)
			apply()
		end
		local function startDrag(fn)
			return function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragSlider = fn
					local pt = pressPoint(input)
					fn(pt.X, pt.Y)
				end
			end
		end
		svHit.InputBegan:Connect(startDrag(setSV))
		hueHit.InputBegan:Connect(startDrag(setHue))

		hexBox.Focused:Connect(function()
			hexBox.TextColor3 = C.TEXT_ACTIVE
		end)
		hexBox.FocusLost:Connect(function()
			hexBox.TextColor3 = C.TEXT_HOVER
			local c = parseHex(hexBox.Text)
			if c then
				h, s, v = c:ToHSV()
				apply()
			end
			hexBox.Text = hexOf(Color3.fromHSV(h, s, v))
		end)

		place()
		return holder
	end

	-- one feature row: square + name (+ color swatch on the right)
	local function buildRow(parent, ord, f)
		local d = f.def
		local r = mk("Frame", { Name = d.id, LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, r)
		local nameLbl = text(r, d.title, UDim2.fromOffset(20, 0), UDim2.new(1, -50, 1, 0), Enum.Font.Gotham, 12, f.enabled and C.TEXT_ACTIVE or C.TEXT_IDLE)
		nameLbl.ZIndex = 2

		makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2, Initial = f.enabled }, function(v)
			setEnabled(f, v)
			tw(nameLbl, FAST, { TextColor3 = v and C.TEXT_ACTIVE or C.TEXT_IDLE })
		end)

		hit.MouseEnter:Connect(function()
			if not f.enabled then
				tw(nameLbl, FAST, { TextColor3 = C.TEXT_HOVER })
			end
		end)
		hit.MouseLeave:Connect(function()
			tw(nameLbl, FAST, { TextColor3 = f.enabled and C.TEXT_ACTIVE or C.TEXT_IDLE })
		end)

		-- the color swatch
		if d.color then
			local sw = mk("TextButton", {
				Name = "Swatch", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(26, 12), BackgroundColor3 = f.v[d.color.key], BorderSizePixel = 0, ZIndex = 3,
			}, r)
			local line = stroke(sw, C.INNER_LINE)
			sw.MouseEnter:Connect(function()
				line.Color = C.OUTLINE
			end)
			sw.MouseLeave:Connect(function()
				line.Color = C.INNER_LINE
			end)
			f.swatch = sw
		end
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
			if f.def.color then
				n = n + 1
				local picker = addColorPicker(box, n, f, f.def.color.key, function()
					f.swatch.BackgroundColor3 = f.v[f.def.color.key]
				end)
				f.swatch.Activated:Connect(function()
					picker.Visible = not picker.Visible
				end)
			end
			local labelW = 0
			for _, spec in ipairs(f.def.sliders or {}) do
				labelW = math.max(labelW, textWidth(spec.name))
			end
			for _, spec in ipairs(f.def.sliders or {}) do
				n = n + 1
				addInlineSlider(box, n, f, spec, labelW)
			end
		end
	end

	---------------------------------------------------------------------
	-- unload: every changed value goes back to the game's own
	---------------------------------------------------------------------
	local function unload()
		if not running then
			return
		end
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
		running = false
		for i = 1, #order do
			local f = F[order[i]]
			if f.enabled then
				pcall(f.def.restore, f.orig)
				f.enabled = false
			end
		end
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

return World1
