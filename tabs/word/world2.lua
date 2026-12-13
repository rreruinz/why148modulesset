-- tabs/word/world2.lua  (repo: rreruinz/why148modulesset, path: tabs/word/world2.lua)
-- Roblox Lua.
-- Same look as world1.lua / misc1.lua. Built into the RIGHT "World continued" box by tabs/word/world.lua.
--   visuals:         Remove textures / decals, Material override (click the box to change, right click = back), X-ray
--   world:           Remove terrain decoration, Remove water, Hide objects by name (words separated by commas)
--   cleanup:         Remove particles, Remove sounds
--   performance:     FPS boost (shadows off, smooth plastic, no decals / particles / effects, lowest quality)
--   quality of life: Camera zoom limits, FPS cap (needs setfpscap), Graphics quality
--
-- Everything is off at start. A feature remembers the game's own value of everything it changes and puts it back
-- when it is turned off or the hub is unloaded. Characters (players and NPCs) are left alone by the world features.
-- build(container, ctx) returns { Features, Unload }

local World2 = {}

function World2.build(container, ctx)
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
	-- helpers: every change goes through rec(), which remembers the game's own value the first time, so turning
	-- a feature off (or changing a slider) can put it back exactly
	---------------------------------------------------------------------
	local player = game:GetService("Players").LocalPlayer
	local Terrain = workspace:FindFirstChildOfClass("Terrain")

	local function rec(f, inst, prop, val)
		local ok, cur = pcall(function()
			return inst[prop]
		end)
		if not ok then
			return
		end
		local m = f.orig.map[inst]
		if not m then
			m = {}
			f.orig.map[inst] = m
		end
		if m[prop] == nil then
			m[prop] = cur
		end
		pcall(function()
			inst[prop] = val
		end)
	end

	local function restoreMap(f)
		local map = f.orig.map
		f.orig.map = {}
		for inst, props in pairs(map) do
			for p, v in pairs(props) do
				pcall(function()
					inst[p] = v
				end)
			end
		end
	end

	-- true for parts / decals inside any character (players and NPCs), which the world features leave alone
	local function isChar(inst)
		local p = inst.Parent
		while p and p ~= workspace do
			if p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then
				return true
			end
			p = p.Parent
		end
		return false
	end

	local function isPart(inst)
		return inst:IsA("BasePart") and not inst:IsA("Terrain")
	end

	local function killParticle(f, inst)
		if inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam") or inst:IsA("Smoke")
			or inst:IsA("Fire") or inst:IsA("Sparkles") then
			rec(f, inst, "Enabled", false)
		elseif inst:IsA("Explosion") then
			rec(f, inst, "Visible", false)
		end
	end

	local function renderSettings()
		local ok, r = pcall(function()
			return settings().Rendering
		end)
		return ok and r or nil
	end

	local function qualityItem(n)
		for _, it in ipairs(Enum.QualityLevel:GetEnumItems()) do
			if it.Value == n then
				return it
			end
		end
		return nil
	end

	local MATERIALS = { "Plastic", "SmoothPlastic", "Neon", "Glass", "ForceField", "Wood", "Metal", "Concrete", "Brick", "Marble", "Granite", "Ice", "Foil", "Sand", "Slate" }

	local function parseTerms(str)
		local terms = {}
		for piece in string.gmatch(string.lower(str or ""), "[^,]+") do
			local t = string.match(piece, "^%s*(.-)%s*$")
			if t and t ~= "" then
				terms[#terms + 1] = t
			end
		end
		return terms
	end

	-- the object or any parent up to the workspace has one of the words in its name
	local function nameMatches(inst, terms)
		local p = inst
		while p and p ~= workspace do
			local n = string.lower(p.Name)
			for i = 1, #terms do
				if string.find(n, terms[i], 1, true) then
					return true
				end
			end
			p = p.Parent
		end
		return false
	end

	---------------------------------------------------------------------
	-- features. handle(f, inst) is called for every object in the workspace when the feature turns on (a little at
	-- a time, so the game does not freeze) and for every new object after that. enable(f) runs once when it turns
	-- on or a setting changes, disable(f) when it turns off, tick(f) twice a second while it is on.
	---------------------------------------------------------------------
	local DEFS = {
		{
			id = "textures", title = "Remove textures / decals",
			handle = function(f, inst)
				if inst:IsA("Decal") and not isChar(inst) then
					rec(f, inst, "Transparency", 1)
				end
			end,
		},
		{
			id = "material", title = "Material override",
			choice = { key = "mat", name = "Material", options = MATERIALS, value = "SmoothPlastic" },
			handle = function(f, inst)
				if isPart(inst) and not isChar(inst) then
					rec(f, inst, "Material", Enum.Material[f.v.mat])
				end
			end,
		},
		{
			id = "xray", title = "X-ray",
			sliders = { { key = "level", name = "Transparency", min = 0.1, max = 0.95, step = 0.05, value = 0.6, fmt = "%.2f" } },
			handle = function(f, inst)
				if isPart(inst) and inst.Transparency < f.v.level and not isChar(inst) then
					rec(f, inst, "Transparency", f.v.level)
				end
			end,
		},
		{
			id = "terraindeco", title = "Remove terrain decoration",
			enable = function(f)
				if Terrain then
					rec(f, Terrain, "Decoration", false)
					for _, c in ipairs(Terrain:GetChildren()) do
						if c:IsA("Clouds") then
							rec(f, c, "Enabled", false)
						end
					end
				end
			end,
		},
		{
			id = "water", title = "Remove water",
			enable = function(f)
				if Terrain then
					rec(f, Terrain, "WaterTransparency", 1)
					rec(f, Terrain, "WaterWaveSize", 0)
					rec(f, Terrain, "WaterReflectance", 0)
				end
			end,
		},
		{
			id = "hide", title = "Hide objects by name",
			input = { key = "text", name = "Names", placeholder = "roof, tree, fence", value = "" },
			enable = function(f)
				f.terms = parseTerms(f.v.text)
			end,
			handle = function(f, inst)
				if not f.terms or #f.terms == 0 then
					return
				end
				if (isPart(inst) or inst:IsA("Decal")) and not isChar(inst) and nameMatches(inst, f.terms) then
					rec(f, inst, "Transparency", 1)
					if inst:IsA("BasePart") then
						rec(f, inst, "CastShadow", false)
					end
				end
			end,
		},
		{
			id = "particles", title = "Remove particles",
			handle = function(f, inst)
				killParticle(f, inst)
			end,
		},
		{
			id = "sounds", title = "Remove sounds",
			handle = function(f, inst)
				if inst:IsA("Sound") then
					rec(f, inst, "Volume", 0)
				end
			end,
			tick = function(f) -- games turn sounds back up: keep them at 0
				for inst in pairs(f.orig.map) do
					if inst.Parent and inst:IsA("Sound") and inst.Volume ~= 0 then
						inst.Volume = 0
					end
				end
			end,
		},
		{
			id = "fpsboost", title = "FPS boost",
			enable = function(f)
				rec(f, Lighting, "GlobalShadows", false)
				for _, e in ipairs(Lighting:GetChildren()) do
					if e:IsA("PostEffect") then
						rec(f, e, "Enabled", false)
					end
				end
				if Terrain then
					rec(f, Terrain, "Decoration", false)
					rec(f, Terrain, "WaterWaveSize", 0)
					rec(f, Terrain, "WaterReflectance", 0)
				end
				local rs, q = renderSettings(), qualityItem(1)
				if rs and q then
					rec(f, rs, "QualityLevel", q)
				end
			end,
			handle = function(f, inst)
				if isPart(inst) then
					if not isChar(inst) then
						rec(f, inst, "Material", Enum.Material.SmoothPlastic)
					end
					rec(f, inst, "CastShadow", false)
					rec(f, inst, "Reflectance", 0)
				elseif inst:IsA("Decal") then
					if not isChar(inst) then
						rec(f, inst, "Transparency", 1)
					end
				else
					killParticle(f, inst)
				end
			end,
		},
		{
			id = "zoom", title = "Camera zoom limits",
			sliders = {
				{ key = "max", name = "Max zoom", min = 10, max = 2000, step = 10, value = 400, fmt = "%d" },
				{ key = "min", name = "Min zoom", min = 0, max = 50, step = 0.5, value = 0.5, fmt = "%.1f" },
			},
			enable = function(f)
				rec(f, player, "CameraMaxZoomDistance", f.v.max)
				rec(f, player, "CameraMinZoomDistance", math.min(f.v.min, f.v.max))
			end,
			tick = function(f) -- the game may set them back
				rec(f, player, "CameraMaxZoomDistance", f.v.max)
				rec(f, player, "CameraMinZoomDistance", math.min(f.v.min, f.v.max))
			end,
		},
		{
			id = "fpscap", title = "FPS cap",
			sliders = { { key = "fps", name = "FPS", min = 10, max = 360, step = 5, value = 144, fmt = "%d" } },
			enable = function(f)
				local fn = setfpscap or (getgenv and getgenv().setfpscap)
				if fn then
					pcall(fn, f.v.fps)
				end
			end,
			disable = function()
				local fn = setfpscap or (getgenv and getgenv().setfpscap)
				if fn then
					pcall(fn, 60)
				end
			end,
		},
		{
			id = "quality", title = "Graphics quality",
			sliders = { { key = "level", name = "Level", min = 1, max = 21, step = 1, value = 10, fmt = "%d" } },
			enable = function(f)
				local rs, q = renderSettings(), qualityItem(f.v.level)
				if rs and q then
					rec(f, rs, "QualityLevel", q)
				end
			end,
		},
	}

	local SECTIONS = {
		{ title = "visuals", ids = { "textures", "material", "xray" } },
		{ title = "world", ids = { "terraindeco", "water", "hide" } },
		{ title = "cleanup", ids = { "particles", "sounds" } },
		{ title = "performance", ids = { "fpsboost" } },
		{ title = "quality of life", ids = { "zoom", "fpscap", "quality" } },
	}

	local F, order = {}, {}
	for i = 1, #DEFS do
		local d = DEFS[i]
		local vals = {}
		for k = 1, #(d.sliders or {}) do
			vals[d.sliders[k].key] = d.sliders[k].value
		end
		if d.choice then
			vals[d.choice.key] = d.choice.value
		end
		if d.input then
			vals[d.input.key] = d.input.value
		end
		F[d.id] = { def = d, enabled = false, v = vals, orig = { map = {} }, token = 0 }
		order[#order + 1] = d.id
	end

	-- goes through the whole workspace a few hundred objects per frame
	local function scan(f)
		if not f.def.handle then
			return
		end
		local my = f.token
		task.spawn(function()
			local all = workspace:GetDescendants()
			for i = 1, #all do
				if f.token ~= my or not running then
					return
				end
				pcall(f.def.handle, f, all[i])
				if i % 300 == 0 then
					task.wait()
				end
			end
		end)
	end

	local function setEnabled(f, on)
		if on == f.enabled then
			return
		end
		f.token = f.token + 1 -- stops a running scan
		if on then
			f.enabled = true
			f.orig = { map = {} }
			if f.def.enable then
				pcall(f.def.enable, f)
			end
			scan(f)
		else
			f.enabled = false
			restoreMap(f)
			if f.def.disable then
				pcall(f.def.disable, f)
			end
		end
	end

	-- a slider / choice / text changed: undo and apply again (waits a moment so dragging a slider is not heavy)
	local function requestUpdate(f)
		if not f.enabled then
			return
		end
		f.upTok = (f.upTok or 0) + 1
		local mine = f.upTok
		task.delay(0.25, function()
			if running and f.enabled and f.upTok == mine then
				f.token = f.token + 1
				restoreMap(f)
				if f.def.enable then
					pcall(f.def.enable, f)
				end
				scan(f)
			end
		end)
	end

	conns[#conns + 1] = workspace.DescendantAdded:Connect(function(inst)
		if not running then
			return
		end
		for i = 1, #order do
			local f = F[order[i]]
			if f.enabled and f.def.handle then
				pcall(f.def.handle, f, inst)
			end
		end
	end)

	local acc = 0
	conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
		if not running then
			return
		end
		acc = acc + dt
		if acc < 0.5 then
			return
		end
		acc = 0
		for i = 1, #order do
			local f = F[order[i]]
			if f.enabled and f.def.tick then
				pcall(f.def.tick, f)
			end
		end
	end)

	-- config save / load (main/configsave.lua): restore the saved state, and let the hub read the current one
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
	local CFG_ID = "world2"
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
		Name = "World2List", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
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
			requestUpdate(f)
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

	-- a row that cycles through a list of choices: click = next, right click = previous
	local function addChoiceRow(parent, ord, f, spec)
		local row = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		local btn = mk("TextButton", {
			AutoButtonColor = false, BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 1), Size = UDim2.new(0.5, -12, 1, -2), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = C.TEXT_HOVER, Text = "",
		}, row)
		local line = stroke(btn, C.INNER_LINE)
		local function show()
			btn.Text = f.v[spec.key]
		end
		local function step(dir)
			local idx = 1
			for i, o in ipairs(spec.options) do
				if o == f.v[spec.key] then
					idx = i
				end
			end
			idx = (idx - 1 + dir) % #spec.options + 1
			f.v[spec.key] = spec.options[idx]
			show()
			requestUpdate(f)
		end
		btn.Activated:Connect(function()
			step(1)
		end)
		btn.MouseButton2Click:Connect(function()
			step(-1)
		end)
		btn.MouseEnter:Connect(function()
			line.Color = C.OUTLINE
		end)
		btn.MouseLeave:Connect(function()
			line.Color = C.INNER_LINE
		end)
		show()
		return row
	end

	-- a row with a text box (words separated by commas)
	local function addInputRow(parent, ord, f, spec)
		local row = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local w = textWidth(spec.name)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.fromOffset(w + 4, ROW_H), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		local back = mk("Frame", {
			Position = UDim2.fromOffset(w + 10, 1), Size = UDim2.new(1, -(w + 22), 1, -2), BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0,
		}, row)
		stroke(back, C.INNER_LINE)
		local box = mk("TextBox", {
			Text = f.v[spec.key], PlaceholderText = spec.placeholder, ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -10, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = C.TEXT_HOVER, PlaceholderColor3 = Color3.fromRGB(85, 85, 94), TextXAlignment = Enum.TextXAlignment.Left,
		}, back)
		box.Focused:Connect(function()
			box.TextColor3 = C.TEXT_ACTIVE
		end)
		box.FocusLost:Connect(function()
			box.TextColor3 = C.TEXT_HOVER
			f.v[spec.key] = box.Text
			requestUpdate(f)
		end)
		return row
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
			if f.def.choice then
				n = n + 1
				addChoiceRow(box, n, f, f.def.choice)
			end
			if f.def.input then
				n = n + 1
				addInputRow(box, n, f, f.def.input)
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
				setEnabled(f, false)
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

return World2
