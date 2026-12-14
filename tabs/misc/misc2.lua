-- misc2.lua  (tabs/misc/misc2.lua, the RIGHT "Extras" panel of the Misc tab, built by misc.lua)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Same look and same controls as misc1.lua (the Movement panel), so the two panels feel like one:
--   [#] Feature name                         [None]     [#] = square gradient button (click to turn on / off)
--       Slider  |====o-----|  -  50  +                  the key box on the right: click it, press a key
--                                                       (Escape / Backspace clears it)
-- The sliders of a feature sit right under its row. RIGHT-CLICK a row (or its key box) for its pop-out:
--     mode   always = on while the square is lit, no key needed
--            toggle = the key turns it on / off
--            hold   = on only while the key is held down
--     plus the options of that feature (drop-downs, tick squares, a colour picker, a button)
-- Drop-downs open in their OWN small pop-out. While a pop-out is open everything behind it is locked; click
-- outside or press Escape to close it (a drop-down closes first).
-- Every square is OFF each time the script starts. Turning a feature off (or unloading) puts back what it changed.
--
-- AUTO RUN: as soon as this panel is built it downloads and runs spoofers/disabler.lua (through ctx.Load, or a
-- direct download from the repo when ctx.Load is not given). Nothing is shown for it.
--
-- Features
--   zee hood extras
--     Bullet Tracer     a fading tracer for YOUR shots (the gun script makes a "BULLET_RAYS" part per shot).
--                       pop-out: color + opacity, material, fade style, rainbow
--     Hit Sounds        plays a sound for YOUR shots. pop-out: sound, play on (On Shot / On Hit), mute gun sounds
--     Hit Markers       red damage numbers next to the player you hit. Fade Speed slider
--     Auto Buy Armor / Stim / Food    left-clicks the Head of every shop model in workspace.Ignored.Shop that is
--                       in Range. Needs fireclickdetector.
--   extra needs
--     Orbit             set a key and a mode (toggle): it orbits the player closest to your mouse
--     Spin Bot          turns only YOUR character. pop-out: style (Normal / Upside / Side / Backwards)
--     Hitbox Expander   makes every other player's HumanoidRootPart bigger on YOUR client
--     Hitbox Spoofer    spoofers/spoofer1.lua
--   quality of life
--     Animations        swaps Idle / Walk / Run / Jump / Fall / Swim / Climb for an R15 package (pop-out)
--     Anti AFK          blocks the idle kick with a fake click
--     Ping Spoofer      spoofers/spoofer2.lua
--
-- SPOOFERS: spoofers/spoofer1.lua and spoofers/spoofer2.lua are separate files. Each one is built into a holder
-- under its section. Both build signatures are supported (it checks how many arguments build() takes):
--     new   Spoofer.build(holder, ctx)             ctx = { Make, Theme, Load, NoDragTag, ... }
--     old   Spoofer.build(holder, T, H, ctx)       T = a theme with the old names, H = { new, corner, stroke, label }
-- It returns { Root, Box, Unload } (Unload is called when this panel unloads).
--
-- Build signature (what misc.lua calls): Misc2.build(body, ctx) -> { Features = F, Unload = fn }
-- ctx (from misc.lua): Make, Theme, NoDragTag (and Load when the hub gives it)

local Misc2 = {}

local RAW_BASE = "https://raw.githubusercontent.com/rreruinz/why148modulesset/main/"

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local MODES = { "Always", "Toggle", "Hold" }
local MATERIALS = { "Neon", "Glass", "SmoothPlastic", "ForceField" }
local EASINGS = { "Linear", "Quad", "Sine", "Exponential" }
local HIT_MODES = { "On Shot", "On Hit" }
local SPIN_MODES = { "Normal", "Upside", "Side", "Backwards" }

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

-- asset ids from the official Roblox animation bundle table (idle1 / idle2 = the two idle animations)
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
local PACK_NAMES = { "Default" }
for i = 1, #PACKS do
	PACK_NAMES[i + 1] = PACKS[i].name
end

-- every feature. sliders: key / name / min / max / step / value (start) / fmt, show(f) = when the slider is shown.
-- panel: what the right-click pop-out holds after "mode":
--   drop   a drop-down        { key, label, options, value, onSet }
--   check  a tick square      { key, label, value, onSet }
--   color  a colour + picker  { key, label, value, opacityKey, opacity (0..100) }
--   button a button           { label, onClick }
--   note   a line of text     { textKey }
-- onSet / onClick / textKey are names of functions that build() fills in (callbacks table).
local DEFS = {
	{ id = "tracer", title = "Bullet Tracer",
		sliders = {
			{ key = "width", name = "Thickness", min = 0.01, max = 1, step = 0.01, value = 0.08, fmt = "%.2f" },
			{ key = "fade", name = "Duration", min = 0.1, max = 10, step = 0.1, value = 2.5, fmt = "%.1fs" },
			{ key = "rspeed", name = "Rainbow", min = 1, max = 20, step = 1, value = 5, fmt = "%d",
				show = function(f) return f.v.rainbow == true end },
		},
		panel = {
			{ kind = "color", key = "color", label = "color", value = Color3.fromRGB(255, 220, 120), opacityKey = "opacity", opacity = 80 },
			{ kind = "drop", key = "material", label = "material", options = MATERIALS, value = "Neon" },
			{ kind = "drop", key = "easing", label = "fade style", options = EASINGS, value = "Linear" },
			{ kind = "check", key = "rainbow", label = "rainbow", value = false },
		} },
	{ id = "sounds", title = "Hit Sounds",
		sliders = { { key = "volume", name = "Volume", min = 0.1, max = 3, step = 0.1, value = 1, fmt = "%.1f" } },
		panel = {
			{ kind = "drop", key = "sound", label = "sound", options = SOUND_NAMES, value = SOUND_NAMES[1], onSet = "sound" },
			{ kind = "drop", key = "playon", label = "play on", options = HIT_MODES, value = "On Hit" },
			{ kind = "check", key = "mutegun", label = "mute gun sounds", value = false },
		} },
	{ id = "markers", title = "Hit Markers",
		sliders = { { key = "speed", name = "Fade Speed", min = 1, max = 10, step = 1, value = 3, fmt = "%d" } } },
	{ id = "autobuyarmor", title = "Auto Buy Armor", needsClick = true,
		sliders = { { key = "range", name = "Range", min = 3, max = 15, step = 1, value = 12, fmt = "%d" } } },
	{ id = "autobuystim", title = "Auto Buy Stim", needsClick = true,
		sliders = { { key = "range", name = "Range", min = 3, max = 15, step = 1, value = 12, fmt = "%d" } } },
	{ id = "autobuyfood", title = "Auto Buy Food", needsClick = true,
		sliders = { { key = "range", name = "Range", min = 3, max = 15, step = 1, value = 12, fmt = "%d" } } },

	{ id = "orbit", title = "Orbit", mode = "Toggle",
		sliders = {
			{ key = "speed", name = "Speed", min = 1, max = 100, step = 1, value = 6, fmt = "%d" },
			{ key = "dist", name = "Distance", min = 3, max = 200, step = 1, value = 12, fmt = "%d" },
		},
		panel = {
			{ kind = "check", key = "visualize", label = "visualize", value = false },
			{ kind = "check", key = "teamcheck", label = "team check", value = false },
			{ kind = "check", key = "knockedcheck", label = "knocked check", value = false },
		} },
	{ id = "spin", title = "Spin Bot",
		sliders = { { key = "speed", name = "Speed", min = 1, max = 100, step = 1, value = 10, fmt = "%d" } },
		panel = { { kind = "drop", key = "style", label = "style", options = SPIN_MODES, value = "Normal" } } },
	{ id = "hitbox", title = "Hitbox Expander",
		sliders = {
			{ key = "size", name = "Size", min = 1, max = 100, step = 1, value = 8, fmt = "%d" },
			{ key = "dynmin", name = "Min Size", min = 1, max = 50, step = 1, value = 2, fmt = "%d",
				show = function(f) return f.v.dynamic == true end },
			{ key = "dynfar", name = "Full At", min = 10, max = 300, step = 5, value = 60, fmt = "%d",
				show = function(f) return f.v.dynamic == true end },
		},
		panel = {
			{ kind = "check", key = "visualize", label = "visualize", value = false },
			{ kind = "check", key = "teamcheck", label = "team check", value = false },
			{ kind = "check", key = "knockedcheck", label = "knocked check", value = false },
			{ kind = "check", key = "dynamic", label = "dynamic", value = false },
		} },

	{ id = "anim", title = "Animations",
		panel = {
			{ kind = "note", textKey = "animStatus" },
			{ kind = "drop", key = "idle", label = "idle", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "walk", label = "walk", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "run", label = "run", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "jump", label = "jump", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "fall", label = "fall", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "swim", label = "swim", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "drop", key = "climb", label = "climb", options = PACK_NAMES, value = "Default", onSet = "animChanged" },
			{ kind = "button", label = "reset all", onClick = "animReset" },
		} },
	{ id = "afk", title = "Anti AFK" },
}

-- features that come from their own file (built into a holder under the section)
local EXTERNAL = {
	hitboxspoofer = { title = "Hitbox Spoofer", file = "spoofers/spoofer1.lua" },
	ping = { title = "Ping Spoofer", file = "spoofers/spoofer2.lua" },
}

local SECTIONS = {
	{ title = "zee hood extras", ids = { "tracer", "sounds", "markers", "autobuyarmor", "autobuystim", "autobuyfood" } },
	{ title = "extra needs", ids = { "orbit", "spin", "hitbox", "hitboxspoofer" } },
	{ title = "quality of life", ids = { "anim", "afk", "ping" } },
}

function Misc2.build(container, ctx)
	local mk = ctx.Make
	local T = ctx.Theme or {}
	local TweenService = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")
	local Players = game:GetService("Players")
	local Debris = game:GetService("Debris")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local SoundService = game:GetService("SoundService")
	local ContentProvider = game:GetService("ContentProvider")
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
	local dragSlider = nil         -- set while a slider / picker is being dragged: function(x, y)
	local panel, drop = nil, nil   -- the open pop-out and the open drop-down list: { outer, inner, anchor, w, id }
	local callbacks = {}           -- named functions the DEFS refer to (filled in further down)
	local act = {}                 -- which features are active this frame
	local unloaders = {}
	local externals = {}           -- the handles of the spoofers

	local hasClick = false
	pcall(function()
		hasClick = (type(fireclickdetector) == "function")
	end)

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

	-- width of a text in pixels (so a short name leaves more room for the bar / a key box fits its text)
	local function textWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	---------------------------------------------------------------------
	-- loading other files of the repo (ctx.Load when the hub gives it, else a direct download)
	-- returns the module, or nil + the reason. A file that returns nothing is a success (no reason given).
	---------------------------------------------------------------------
	local function loadRepo(path)
		local fn = ctx.Load
		if type(fn) ~= "function" and type(ctx.Parent) == "table" then
			fn = ctx.Parent.Load
		end
		if type(fn) == "function" then
			return fn(path)
		end
		local okGet, body = pcall(function()
			return game:HttpGet(RAW_BASE .. path .. "?t=" .. tostring(os.time()), true)
		end)
		if not okGet or type(body) ~= "string" or #body == 0 then
			return nil, "download failed: " .. tostring(body)
		end
		if type(loadstring) ~= "function" then
			return nil, "loadstring is not available"
		end
		local f, compileError = loadstring(body)
		if not f then
			return nil, compileError
		end
		local okRun, result = pcall(f)
		if not okRun then
			return nil, result
		end
		return result
	end

	-- AUTO RUN: spoofers/disabler.lua starts as soon as this panel is built
	-- (the main script already runs it first and sets Y1_DISABLER_RAN; this only runs it when misc2 is loaded alone)
	task.spawn(function()
		local okEnv, genv = pcall(getgenv)
		if okEnv and type(genv) == "table" and genv.Y1_DISABLER_RAN then
			return
		end
		local mod, err = loadRepo("spoofers/disabler.lua")
		if err ~= nil then
			warn("[misc2] spoofers/disabler.lua failed: " .. tostring(err))
		elseif okEnv and type(genv) == "table" then
			genv.Y1_DISABLER_RAN = true
		end
	end)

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
		for k = 1, #(d.panel or {}) do
			local it = d.panel[k]
			if it.key then
				vals[it.key] = it.value
			end
			if it.opacityKey then
				vals[it.opacityKey] = it.opacity
			end
		end
		F[d.id] = {
			def = d, enabled = false, mode = d.mode or "Always", key = nil, v = vals,
			toggled = false, held = false, sliderRows = {},
		}
		order[#order + 1] = d.id
	end

	-- config save / load (main/configsave.lua): restore the saved state, and let the hub read the current one
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
	local CFG_ID = "misc2"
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
		Name = "ExtrasList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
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
			local pt = pressPoint(input)
			dragSlider(pt.X, pt.Y)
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
	local function makeSquare(parent, props, startOn, onChange, disabled)
		props.AutoButtonColor, props.Text, props.Size = false, "", UDim2.fromOffset(12, 12)
		props.BackgroundColor3, props.BorderSizePixel = C.FACE_BOTTOM, 0
		local box = mk("TextButton", props, parent)
		local line = stroke(box)
		local fill = mk("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0,
			ZIndex = (props.ZIndex or 1) + 1,
		}, box)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.TEXT_ACTIVE, C.TEXT_IDLE) }, fill)
		local on = startOn and true or false
		local function paint(instant)
			local fa, la = on and 0 or 1, on and C.OUTLINE or C.INNER_LINE
			if instant then
				fill.BackgroundTransparency, line.Color = fa, la
			else
				tw(fill, FAST, { BackgroundTransparency = fa })
				tw(line, FAST, { Color = la })
			end
		end
		paint(true)
		box.MouseEnter:Connect(function()
			if not on and not disabled then
				tw(line, FAST, { Color = C.OUTLINE })
			end
		end)
		box.MouseLeave:Connect(function()
			paint(false)
		end)
		box.Activated:Connect(function()
			if disabled then
				return
			end
			on = not on
			paint(false)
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

	-- a box showing the current value of a setting, with a caret. Clicking it opens the choices in their OWN
	-- small pop-out right under the box (same width, fade + grow animation). get() = the value, set(v) = changes it.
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
			-- a long list scrolls instead of running off the screen
			local holder = fl.inner
			if #options > 7 then
				local sc = mk("ScrollingFrame", {
					Size = UDim2.new(1, 0, 0, 7 * 20), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2,
					ScrollBarImageColor3 = C.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
				}, fl.inner)
				mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, sc)
				holder = sc
			end
			for i, opt in ipairs(options) do
				local chosen = get() == opt
				local b = mk("TextButton", {
					LayoutOrder = i, Text = string.lower(opt), AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 20),
					BackgroundColor3 = WHITE, BackgroundTransparency = chosen and 0.85 or 1, BorderSizePixel = 0,
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = chosen and C.TEXT_ACTIVE or C.TEXT_IDLE,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, holder)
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

	-- a row with a name and a tick square on the right
	local function addCheckRow(parent, ord, title, startOn, onChange)
		local row = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, title, UDim2.fromOffset(0, 0), UDim2.new(1, -30, 1, 0), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		makeSquare(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0) }, startOn, onChange, false)
	end

	local function addButtonRow(parent, ord, title, onClick)
		local b = mk("TextButton", {
			LayoutOrder = ord, Text = title, AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 22),
			BackgroundColor3 = C.FACE_BOTTOM, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.TEXT_IDLE,
		}, parent)
		local line = stroke(b, Color3.fromRGB(33, 33, 39))
		b.MouseEnter:Connect(function()
			b.TextColor3 = C.TEXT_ACTIVE
			tw(line, FAST, { Color = C.OUTLINE })
		end)
		b.MouseLeave:Connect(function()
			b.TextColor3 = C.TEXT_IDLE
			tw(line, FAST, { Color = Color3.fromRGB(33, 33, 39) })
		end)
		b.Activated:Connect(onClick)
		return b
	end

	local function addNoteRow(parent, ord, str)
		local n = text(parent, str, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 0), Enum.Font.Gotham, 11, C.TEXT_IDLE)
		n.LayoutOrder = ord
		n.TextWrapped = true
		n.TextTruncate = Enum.TextTruncate.None
		n.TextYAlignment = Enum.TextYAlignment.Top
		n.AutomaticSize = Enum.AutomaticSize.Y
		return n
	end

	---------------------------------------------------------------------
	-- colour picker: a saturation / brightness square with a hue bar down its right side, a hex box and an
	-- opacity slider. Drag in the square / on the bar, or type a hex.
	---------------------------------------------------------------------
	local function hexOf(c)
		return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end

	-- "#RRGGBB", "RRGGBB" or "#RGB" -> Color3, nil when it is not a color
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

	-- returns the holder frame (shown / hidden by the swatch). onColor() is called after every change.
	local function addColorPicker(parent, ord, f, item, onColor)
		local SQ_H, BAR_W = 96, 14
		local h, s, v = f.v[item.key]:ToHSV()

		local holder = mk("Frame", {
			LayoutOrder = ord, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			Visible = false,
		}, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, holder)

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
			f.v[item.key] = Color3.fromHSV(h, s, v)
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

		if item.opacityKey then
			local spec = { key = item.opacityKey, name = "Opacity", min = 0, max = 100, step = 1, fmt = "%d" }
			addInlineSlider(holder, 3, f, spec, textWidth("Opacity"))
		end

		place()
		return holder
	end

	---------------------------------------------------------------------
	-- the pop-out of a feature: mode, then the options of that feature
	---------------------------------------------------------------------
	local function itemChanged(f, item)
		local cb = item.onSet and callbacks[item.onSet]
		if cb then
			pcall(cb, f)
		end
		if f.applyShow then
			f.applyShow()
		end
	end

	local function fillPanel(inner, f)
		local ord = 1
		addDropdownRow(inner, ord, "mode", MODES,
			function()
				return f.mode
			end,
			function(val)
				f.mode = val
				f.toggled = false
				f.held = false
			end)
		local items = f.def.panel or {}
		for i = 1, #items do
			local item = items[i]
			ord = ord + 1
			if item.kind == "drop" then
				addDropdownRow(inner, ord, item.label, item.options,
					function()
						return f.v[item.key]
					end,
					function(val)
						f.v[item.key] = val
						itemChanged(f, item)
					end)
			elseif item.kind == "check" then
				addCheckRow(inner, ord, item.label, f.v[item.key], function(on)
					f.v[item.key] = on
					itemChanged(f, item)
				end)
			elseif item.kind == "color" then
				local crow = mk("Frame", { LayoutOrder = ord, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, inner)
				text(crow, item.label, UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, C.TEXT_IDLE)
				local sw = mk("TextButton", {
					Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(34, 14), BackgroundColor3 = f.v[item.key], BorderSizePixel = 0,
				}, crow)
				local swLine = stroke(sw)
				sw.MouseEnter:Connect(function()
					tw(swLine, FAST, { Color = C.OUTLINE })
				end)
				sw.MouseLeave:Connect(function()
					tw(swLine, FAST, { Color = C.INNER_LINE })
				end)
				ord = ord + 1
				local picker = addColorPicker(inner, ord, f, item, function()
					sw.BackgroundColor3 = f.v[item.key]
					itemChanged(f, item)
				end)
				sw.Activated:Connect(function()
					picker.Visible = not picker.Visible
				end)
			elseif item.kind == "button" then
				addButtonRow(inner, ord, item.label, function()
					local cb = item.onClick and callbacks[item.onClick]
					if cb then
						pcall(cb, f)
					end
				end)
			elseif item.kind == "note" then
				local cb = item.textKey and callbacks[item.textKey]
				local str = ""
				if cb then
					local ok, res = pcall(cb, f)
					if ok and type(res) == "string" then
						str = res
					end
				end
				addNoteRow(inner, ord, str)
			end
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

		local note = d.note
		if d.needsClick and not hasClick then
			note = "[no fireclickdetector]"
		end
		if note then
			local nl = text(r, note, UDim2.fromOffset(20 + textWidth(d.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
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
		local box = makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2 }, f.enabled,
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

	-- a row for a feature that lives in its own file: built into a holder when the file is loaded
	local LEGACY_T = {
		ACCENT = C.TEXT_ACTIVE, SIDEBAR_BG = C.PANEL_BG, BORDER = C.OUTLINE, CLUSTER_BG = C.FACE_BOTTOM,
		TEXT_COLOR = C.TEXT_ACTIVE, ICON = C.TEXT_IDLE, ICON_HOVER = C.TEXT_HOVER, DIM_TEXT = C.TEXT_IDLE,
		HOVER_GREY = C.FACE_TOP, JOIN_BG = C.TEXT_ACTIVE, BLACK = Color3.new(0, 0, 0), WELL = Color3.fromRGB(14, 14, 17),
		WARN = Color3.fromRGB(230, 170, 90), FAST = FAST, SMOOTH = OPEN,
		TEXT_ACTIVE = C.TEXT_ACTIVE, TEXT_IDLE = C.TEXT_IDLE, TEXT_HOVER = C.TEXT_HOVER, FACE_TOP = C.FACE_TOP,
		FACE_BOTTOM = C.FACE_BOTTOM, OUTLINE = C.OUTLINE, INNER_LINE = C.INNER_LINE, PANEL_BG = C.PANEL_BG,
	}
	local LEGACY_H = {
		new = function(class, props, parent)
			return mk(class, props, parent)
		end,
		corner = function(parent, radius)
			-- square like the rest of the panel (the radius the spoofer asks for is ignored)
			return mk("UICorner", { CornerRadius = UDim.new(0, 0) }, parent)
		end,
		stroke = function(parent, color, thickness, transparency)
			return mk("UIStroke", {
				Color = color or C.OUTLINE, Thickness = thickness or 1, Transparency = transparency or 0,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}, parent)
		end,
		label = function(parent, str, pos, size, font, ts, color, align)
			return mk("TextLabel", {
				BackgroundTransparency = 1, BorderSizePixel = 0, Position = pos, Size = size, Font = font, Text = str,
				TextSize = ts, TextColor3 = color, TextXAlignment = align or Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, parent)
		end,
	}

	local function clearChildren(holder)
		local kids = holder:GetChildren()
		for i = 1, #kids do
			pcall(function()
				kids[i]:Destroy()
			end)
		end
	end

	-- builds one spoofer file into holder. Works with both signatures (see the top of the file).
	local function buildSpoofer(holder, mod)
		local ctx2 = {}
		for key, val in pairs(ctx) do
			ctx2[key] = val
		end
		ctx2.Make, ctx2.Theme, ctx2.NoDragTag, ctx2.Parent = mk, T, NO_DRAG, ctx

		local params = nil
		pcall(function()
			params = debug.info(mod.build, "a")
		end)
		local function modern()
			return pcall(mod.build, holder, ctx2)
		end
		local function legacy()
			return pcall(mod.build, holder, LEGACY_T, LEGACY_H, ctx2)
		end

		local ok, res
		if type(params) == "number" and params >= 4 then
			ok, res = legacy()
		else
			ok, res = modern()
			if not ok then
				clearChildren(holder)
				ok, res = legacy()
			end
		end
		if ok then
			return res
		end
		return nil, res
	end

	-- squares off everything round inside a spoofer's holder (every UICorner gets radius 0), now and for anything
	-- the spoofer adds later (pop-outs, drop-downs). To keep a spoofer round, set SQUARE_SPOOFERS to false.
	local SQUARE_SPOOFERS = true
	local function squareOff(holder)
		local function fix(o)
			if o:IsA("UICorner") then
				o.CornerRadius = UDim.new(0, 0)
				o:GetPropertyChangedSignal("CornerRadius"):Connect(function()
					if o.CornerRadius ~= UDim.new(0, 0) then
						o.CornerRadius = UDim.new(0, 0)
					end
				end)
			end
		end
		local all = holder:GetDescendants()
		for i = 1, #all do
			fix(all[i])
		end
		holder.DescendantAdded:Connect(fix)
	end

	local function buildExternalRow(parent, ord, id, spec)
		local holder = mk("Frame", {
			Name = id, LayoutOrder = ord, Size = UDim2.new(1, 0, 0, ROW_H), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, parent)
		local status = text(holder, spec.title, UDim2.fromOffset(20, 0), UDim2.new(1, -20, 0, ROW_H), Enum.Font.Gotham, 12, C.TEXT_IDLE)
		local tag = text(holder, "[loading]", UDim2.fromOffset(20 + textWidth(spec.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
			Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))

		task.spawn(function()
			local mod, err = loadRepo(spec.file)
			if not running then
				return
			end
			if type(mod) ~= "table" or type(mod.build) ~= "function" then
				tag.Text = "[not loaded]"
				warn("[misc2] " .. spec.file .. ": " .. tostring(err or "no build function"))
				return
			end
			status:Destroy()
			tag:Destroy()
			local handle, why = buildSpoofer(holder, mod)
			if handle == nil then
				clearChildren(holder)
				local s2 = text(holder, spec.title, UDim2.fromOffset(20, 0), UDim2.new(1, -20, 0, ROW_H), Enum.Font.Gotham, 12, C.TEXT_IDLE)
				s2.ZIndex = 2
				text(holder, "[failed]", UDim2.fromOffset(20 + textWidth(spec.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
					Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))
				warn("[misc2] " .. spec.file .. " failed: " .. tostring(why))
				return
			end
			if type(handle) == "table" then
				externals[#externals + 1] = handle
			end
			if SQUARE_SPOOFERS then
				pcall(squareOff, holder)
			end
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
			n = n + 1
			if EXTERNAL[id] then
				buildExternalRow(box, n, id, EXTERNAL[id])
			else
				local f = F[id]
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
				-- a slider with a show() is only shown while it applies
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
	-- every frame: which features are active, and the on / off edges
	---------------------------------------------------------------------
	local edge = {}        -- edge[id] = function(on): called when a feature switches on or off
	local lastOn = {}

	local function computeActive()
		local a = {}
		for i = 1, #order do
			a[order[i]] = isActive(F[order[i]])
		end
		act = a
		for id, fn in pairs(edge) do
			local on = a[id] == true
			if lastOn[id] ~= on then
				lastOn[id] = on
				pcall(fn, on)
			end
		end
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if running then
			computeActive()
		end
	end)

	---------------------------------------------------------------------
	-- shared helpers for the features
	---------------------------------------------------------------------
	-- Zee Hood knocked-out check (the K.O bool lives at <character>.BodyEffects["K.O"])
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

	---------------------------------------------------------------------
	-- BULLET TRACER / HIT SOUNDS / HIT MARKERS
	---------------------------------------------------------------------
	local tracers = {}
	local OWN_RANGE = 15        -- a bullet has to start this close to your character to count as yours
	local MAX_TRACERS = 100
	local lastPlay = 0
	local hooked = false
	local trackHit = nil        -- filled in below (the hit marker code); called by both hit detectors
	local gspTable, gspOriginal, gspFn = nil, nil, nil
	local hookGH, hookOriginal, hookFn = nil, nil, nil

	local function soundId()
		local name = F.sounds.v.sound
		for i = 1, #SOUNDS do
			if SOUNDS[i][1] == name then
				return SOUNDS[i][2]
			end
		end
		return SOUNDS[1][2]
	end

	local function playHitSound(preview)
		local now = os.clock()
		if not preview and now - lastPlay < 0.05 then
			return
		end
		lastPlay = now
		local snd = Instance.new("Sound")
		snd.Name = "ExtraHitSound"
		snd.SoundId = "rbxassetid://" .. soundId()
		snd.Volume = F.sounds.v.volume
		snd.Parent = SoundService
		snd.Ended:Connect(function()
			snd:Destroy()
		end)
		snd:Play()
		Debris:AddItem(snd, 15)
	end

	local function preloadCurrent()
		task.spawn(function()
			local snd = Instance.new("Sound")
			snd.SoundId = "rbxassetid://" .. soundId()
			pcall(function()
				ContentProvider:PreloadAsync({ snd })
			end)
			snd:Destroy()
		end)
	end

	-- picking a sound in the pop-out previews it
	callbacks.sound = function()
		preloadCurrent()
		playHitSound(true)
	end
	edge.sounds = function(on)
		if on then
			preloadCurrent()
		end
	end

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

	-- the params table passed to GunHandler.Shoot (it has a Shooter field)
	local function findParams(...)
		for i = 1, select("#", ...) do
			local v = select(i, ...)
			if type(v) == "table" and v.Shooter ~= nil then
				return v
			end
		end
		return nil
	end

	-- true when this Shoot call is a real shot fired by YOUR character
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

	-- wrap GunHandler.Shoot (done in the background so the page appears at once)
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
			return -- the BULLET_RAYS fallback below is used instead
		end

		local original = gh.Shoot
		local function hook(...)
			local params = findParams(...)
			local mine = false
			if running and (act.sounds or act.markers) and params ~= nil then
				mine = isMyShot(params)
			end

			-- On Shot: play right away, before the gun script does its (slow) effects work
			if mine and act.sounds and F.sounds.v.playon == "On Shot" then
				pcall(playHitSound, false)
			end

			-- Shoot returns: hit position, the instance that was hit, hit normal
			local r1, r2, r3 = original(...)

			-- only when MY shot hit another character: hit sound (On Hit) and hit marker
			if mine then
				local hum = enemyHumanoid(r2)
				if hum then
					if act.sounds and F.sounds.v.playon == "On Hit" then
						pcall(playHitSound, false)
					end
					if act.markers and trackHit then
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

	-- wrap GunSoundPlay.SoundPlay: while Mute Gun Sounds is on, shots from YOUR gun make no normal sound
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
			if running and act.sounds and F.sounds.v.mutegun and typeof(handle) == "Instance" then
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
		if not running or not (act.sounds or act.markers) or hooked or not bulletPart.Parent then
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

		if act.sounds and F.sounds.v.playon == "On Shot" then
			playHitSound(false)
		end
		local wantHit = act.markers or (act.sounds and F.sounds.v.playon == "On Hit")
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
			if act.sounds and F.sounds.v.playon == "On Hit" then
				playHitSound(false)
			end
			if act.markers and trackHit then
				pcall(trackHit, hum, res.Instance)
			end
		end
	end

	-- HIT MARKERS: red damage text next to the player you hit. The text lives in a BillboardGui whose size is in
	-- studs, so it shrinks with distance and grows when the target is close.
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
		local dur = 3 / math.max(1, F.markers.v.speed)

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

		local gui = Instance.new("BillboardGui")
		gui.Name = "HitMarkerGui"
		gui.Adornee = anchor
		gui.Size = UDim2.fromScale(5, 2.2)   -- scale = studs, that is what makes it size with distance
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Parent = anchor

		local txt = Instance.new("TextLabel")
		txt.BackgroundTransparency = 1
		txt.Size = UDim2.fromScale(1, 1)
		txt.Font = Enum.Font.GothamBlack
		txt.TextScaled = true
		txt.Text = "-" .. tostring(math.floor(dmg + 0.5))
		txt.TextColor3 = Color3.fromRGB(255, 50, 50)
		txt.TextStrokeColor3 = Color3.fromRGB(20, 0, 0)
		txt.TextStrokeTransparency = 0.25
		txt.Parent = gui

		TweenService:Create(txt, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		TweenService:Create(anchor, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
			Position = startPos + Vector3.new(0, 1.5, 0),
		}):Play()
		Debris:AddItem(anchor, dur + 0.2)
	end

	-- called when one of YOUR shots hits a character: watch its health for a moment and show every drop as a
	-- number (shotgun pellets that land one after another each get their own number)
	trackHit = function(hum, part)
		if not act.markers then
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
			local dmg = rec.last - newHealth
			rec.last = newHealth
			if running and act.markers and dmg >= 1 and os.clock() <= rec.expire then
				pcall(showMarker, rec.target, dmg)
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

	-- cf = the middle of the tracer (already moved halfway along the shot)
	local function spawnTracer(cf, length)
		local v = F.tracer.v
		local mat = Enum.Material.Neon
		pcall(function()
			mat = Enum.Material[v.material]
		end)
		local style = Enum.EasingStyle.Linear
		pcall(function()
			style = Enum.EasingStyle[v.easing]
		end)

		local color = v.color
		if v.rainbow then
			color = Color3.fromHSV((os.clock() * v.rspeed * 0.1) % 1, 1, 1)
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
		t.Transparency = 1 - v.opacity / 100
		t.Size = Vector3.new(v.width, v.width, length)
		t.CFrame = cf
		t.Parent = effectsParent()

		tracers[#tracers + 1] = t
		while #tracers > MAX_TRACERS do
			local old = table.remove(tracers, 1)
			if old and old.Parent then
				old:Destroy()
			end
		end

		TweenService:Create(t, TweenInfo.new(v.fade, style, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
		Debris:AddItem(t, v.fade + 0.1)
	end

	local function onBullet(bulletPart)
		-- wait a frame so the gun script finishes adding its attachments
		task.wait()
		if not running or not act.tracer or not bulletPart.Parent then
			return
		end

		-- only your own shots: the bullet has to start next to your character
		local char = player.Character
		local rp = nil
		if char then
			rp = char:FindFirstChild("HumanoidRootPart")
		end
		if not rp or (rp.Position - bulletPart.Position).Magnitude > OWN_RANGE then
			return
		end

		-- the end attachment sits at Z = -distance from the muzzle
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
		if running and d.Name == "BULLET_RAYS" and d:IsA("BasePart") then
			if act.tracer then
				task.spawn(onBullet, d)
			end
			if (act.sounds or act.markers) and not hooked then
				task.spawn(onBulletForSound, d)
			end
		end
	end)

	unloaders[#unloaders + 1] = function()
		-- put GunHandler.Shoot back the way it was (only if nobody wrapped it after us)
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

	---------------------------------------------------------------------
	-- AUTO BUY (Armor / Stim / Food)
	---------------------------------------------------------------------
	do
		local ARMOR_TAG = "[Full Armor]"
		local STIM_TAG = "[Stim]"
		local COOLDOWN = 0       -- 0 = click every frame (fastest). Raise it (like 0.1) if purchases get ignored.
		local ARMOR_LIMIT = 150  -- Auto Buy Armor stops while your armor is at or above this
		local KIND_ID = { armor = "autobuyarmor", stim = "autobuystim", food = "autobuyfood" }
		local lastBuy = setmetatable({}, { __mode = "k" })

		local function kindOf(name)
			if string.sub(name, 1, #ARMOR_TAG) == ARMOR_TAG then
				return "armor"
			end
			if string.sub(name, 1, #STIM_TAG) == STIM_TAG then
				return "stim"
			end
			return "food"
		end

		-- left click on the model's Head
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

		-- your armor: workspace.Players.<your name>.BodyEffects.Armor (falls back to your character)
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
			if not (act.autobuyarmor or act.autobuystim or act.autobuyfood) or not hasClick then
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

			-- armor buying pauses while your armor is at or above the limit (starts again when it drops)
			local armorFull = false
			if act.autobuyarmor and armorValue() >= ARMOR_LIMIT then
				armorFull = true
			end

			local now = os.clock()
			local kids = shop:GetChildren()
			for i = 1, #kids do
				local model = kids[i]
				if model:IsA("Model") then
					local kind = kindOf(model.Name)
					local id = KIND_ID[kind]
					if act[id] and not (kind == "armor" and armorFull) then
						local head = model:FindFirstChild("Head")
						if head and head:IsA("BasePart") then
							local last = lastBuy[model]
							if (not last or now - last >= COOLDOWN)
								and (head.Position - hrp.Position).Magnitude <= F[id].v.range then
								lastBuy[model] = now
								clickHead(model, head)
							end
						end
					end
				end
			end
		end

		-- checked every frame so it reacts the moment you are in range
		conns[#conns + 1] = RunService.Heartbeat:Connect(function()
			if running then
				pcall(step)
			end
		end)
	end

	---------------------------------------------------------------------
	-- ORBIT: switch it on (square + mode). While it is active it orbits the player closest to your mouse.
	-- With mode "toggle" the key starts / stops it, with "hold" it orbits while the key is held.
	---------------------------------------------------------------------
	do
		local OB = { target = nil, angle = 0, nextPick = 0, was = false }
		local obRadius = -1
		local obRing = nil
		local obDashes = {}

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

		-- true when this player must not be orbited (Team Check / Knocked Check)
		local function obSkip(p)
			local v = F.orbit.v
			if v.teamcheck and p.Team ~= nil and player.Team ~= nil and p.Team == player.Team then
				return true
			end
			if v.knockedcheck and p.Character and isKnocked(p.Character) then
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
			local mouse = UIS:GetMouseLocation()
			local bestScreen = nil
			local bestScreenD = math.huge
			local bestWorld = nil
			local bestWorldD = math.huge
			local plist = Players:GetPlayers()
			for i = 1, #plist do
				local p = plist[i]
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
							local vp, on = cam:WorldToViewportPoint(hrp.Position)
							if on then
								local sd = (Vector2.new(vp.X, vp.Y) - mouse).Magnitude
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
		end

		-- dashed circle made of real thin neon parts lying flat at hip height (moved every frame)
		local function updateRing(center)
			if not F.orbit.v.visualize or not center then
				hideRing()
				return
			end
			local r = F.orbit.v.dist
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
			local stepA = (math.pi * 2) / count
			for i = 1, #obDashes do
				local a = (i - 1) * stepA
				local pos = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				obDashes[i].CFrame = CFrame.lookAt(pos, pos + tangent)
			end
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
			if not running then
				return
			end
			if not act.orbit then
				OB.target = nil
				OB.was = false
				hideRing()
				return
			end
			if not OB.was then
				OB.was = true
				OB.target = nil
				OB.nextPick = 0
			end

			local v = F.orbit.v
			local char = player.Character
			local mroot = nil
			local mhum = nil
			if char then
				mroot = char:FindFirstChild("HumanoidRootPart")
				mhum = char:FindFirstChildOfClass("Humanoid")
			end
			if not mroot or not mhum or mhum.Health <= 0 then
				OB.target = nil
				hideRing()
				return
			end

			-- the target died, left or is now blocked by a check: let go (a new one is picked a moment later)
			if OB.target then
				local tchar = OB.target.Character
				local thrp = tchar and tchar:FindFirstChild("HumanoidRootPart")
				local thum = tchar and tchar:FindFirstChildOfClass("Humanoid")
				if not thrp or not thum or thum.Health <= 0 or obSkip(OB.target) then
					OB.target = nil
					OB.nextPick = os.clock() + 0.3
				end
			end
			if not OB.target and os.clock() >= OB.nextPick then
				startOrbit()
				OB.nextPick = os.clock() + 0.3
			end

			local center = nil
			if OB.target then
				local thrp = OB.target.Character and OB.target.Character:FindFirstChild("HumanoidRootPart")
				if thrp then
					OB.angle = OB.angle + v.speed * 0.5 * dt
					local tp = thrp.Position
					local pos = Vector3.new(tp.X + math.cos(OB.angle) * v.dist, tp.Y, tp.Z + math.sin(OB.angle) * v.dist)
					mroot.CFrame = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
					mroot.AssemblyLinearVelocity = Vector3.zero
					mroot.AssemblyAngularVelocity = Vector3.zero
					center = tp - Vector3.new(0, 1, 0)   -- hip height
				end
			end
			updateRing(center)
		end)

		unloaders[#unloaders + 1] = function()
			OB.target = nil
			hideRing()
		end
	end

	---------------------------------------------------------------------
	-- SPIN BOT (turns only YOUR character; the camera is untouched)
	---------------------------------------------------------------------
	do
		local SB = { angle = 0, savedAuto = nil, savedStates = nil }
		local SB_STATES = {
			Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll,
			Enum.HumanoidStateType.GettingUp, Enum.HumanoidStateType.PlatformStanding,
		}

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

		edge.spin = function(on)
			if not on then
				sbRestore()
			end
		end

		-- sets the rotation of the root part only; its position (and your movement) is left alone
		local function sbStep(dt)
			if not running or not act.spin then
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
			-- Upside / Side tip the body over: the Humanoid would "fall down" and stand itself up again, so those
			-- states are switched off while Spin Bot is on (put back when it is switched off)
			if not SB.savedStates then
				SB.savedStates = {}
				for i = 1, #SB_STATES do
					pcall(function()
						SB.savedStates[i] = hum:GetStateEnabled(SB_STATES[i])
						hum:SetStateEnabled(SB_STATES[i], false)
					end)
				end
			end

			-- the way the camera looks (flat), so the non-spinning modes face where you aim
			local yaw = 0
			local cam = workspace.CurrentCamera
			if cam then
				local look = cam.CFrame.LookVector
				yaw = math.atan2(-look.X, -look.Z)
			end

			local v = F.spin.v
			local rot = nil
			SB.angle = (SB.angle + v.speed * 36 * math.rad(1) * dt) % (math.pi * 2)
			if v.style == "Normal" then
				rot = CFrame.Angles(0, SB.angle, 0)
			elseif v.style == "Upside" then
				rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-SB.angle, 0, 0)
			elseif v.style == "Side" then
				rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, SB.angle)
			else
				rot = CFrame.Angles(0, yaw + math.pi, 0)
			end
			hrp.CFrame = CFrame.new(hrp.Position) * rot
			hrp.AssemblyAngularVelocity = Vector3.zero
		end

		conns[#conns + 1] = RunService.Heartbeat:Connect(sbStep)
		-- Stepped runs right before the physics, so the tipped body is not stood up again by the Humanoid
		conns[#conns + 1] = RunService.Stepped:Connect(function(_, dt)
			sbStep(dt)
		end)
		conns[#conns + 1] = RunService.RenderStepped:Connect(sbStep)

		-- after a respawn the saved AutoRotate belongs to the old character
		conns[#conns + 1] = player.CharacterAdded:Connect(function()
			SB.savedAuto = nil
			SB.savedStates = nil
		end)

		unloaders[#unloaders + 1] = function()
			if act.spin or SB.savedAuto ~= nil or SB.savedStates ~= nil then
				sbRestore()
			end
		end
	end

	---------------------------------------------------------------------
	-- HITBOX EXPANDER
	---------------------------------------------------------------------
	do
		local DYN_NEAR = 4
		local FILL_COLOR = Color3.fromRGB(120, 200, 255)
		local FILL_ALPHA = 0.86
		local LINE_COLOR = Color3.fromRGB(165, 220, 255)
		local DASHES = 8
		local DASH_FILL = 0.55

		local records = {}   -- [player] = { part, size, transparency, canCollide, box, wire }

		local function teamSkip(p)
			if not F.hitbox.v.teamcheck then
				return false
			end
			if p.Team ~= nil and player.Team ~= nil and p.Team == player.Team then
				return true
			end
			return false
		end

		local function sizeFor(d)
			local v = F.hitbox.v
			local sz = v.size
			if not v.dynamic then
				return sz
			end
			local lo = math.min(v.dynmin, sz)
			local far = math.max(v.dynfar, DYN_NEAR + 1)
			local out = sz
			if d >= far then
				out = sz
			elseif d <= DYN_NEAR then
				out = lo
			else
				out = lo + (sz - lo) * (d - DYN_NEAR) / (far - DYN_NEAR)
			end
			return math.floor(out * 10 + 0.5) / 10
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
			local plist = {}
			for p, _ in pairs(records) do
				plist[#plist + 1] = p
			end
			for i = 1, #plist do
				release(plist[i])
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

			-- dashes are built once at size 1 and scaled (cheap); without Scale they are redrawn at real size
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
				or (F.hitbox.v.knockedcheck and isKnocked(char)) then
				release(p)
				return
			end

			local r = records[p]
			if r and r.part ~= part then
				release(p)
				r = nil
			end
			if not r then
				r = {
					part = part,
					size = part.Size,
					transparency = part.Transparency,
					canCollide = part.CanCollide,
				}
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

			if F.hitbox.v.visualize then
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
			if not act.hitbox then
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
			local plist = Players:GetPlayers()
			for i = 1, #plist do
				local p = plist[i]
				if p ~= player then
					pcall(applyHitbox, p, origin)
				end
			end
		end)

		conns[#conns + 1] = RunService.Stepped:Connect(function()
			if running and act.hitbox then
				noCollide()
			end
		end)
		conns[#conns + 1] = RunService.RenderStepped:Connect(function()
			if running and act.hitbox then
				noCollide()
			end
		end)
		conns[#conns + 1] = Players.PlayerRemoving:Connect(function(p)
			release(p)
		end)

		unloaders[#unloaders + 1] = releaseAll
	end

	---------------------------------------------------------------------
	-- ANIMATIONS: swaps your Idle / Walk / Run / Jump / Fall / Swim / Climb for an R15 package
	---------------------------------------------------------------------
	do
		-- every package animation id (numbers only): playing tracks with these ids get stopped on a change
		local KNOWN = {}
		for p = 1, #PACKS do
			for k, val in pairs(PACKS[p]) do
				if k ~= "name" then
					KNOWN[val] = true
				end
			end
		end

		-- used to recognise which pack your default set is (idle is left out, it varies per game)
		local DETECT = { "walk", "run", "jump", "fall", "swim", "climb" }

		-- every value inside the Animate script that gets changed (Idle changes both idle animations,
		-- Swim also changes the swim idle)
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
		local SEL_KEYS = { "idle", "walk", "run", "jump", "fall", "swim", "climb" }

		local defaults = {}
		local defaultNums = {}
		local hasDefaults = false
		local detected = "Game default"
		local applyToken = 0

		-- queue so two changes never run at the same time
		local working = false
		local again = false
		local nextForceDefault = false
		local nextForce = false

		local function num(id)
			return string.match(tostring(id or ""), "(%d+)%s*$")
		end

		-- the index of the picked pack for one selection: 1 = Default, 2 = first pack ...
		local function selIndex(key)
			local name = F.anim.v[key]
			for i = 1, #PACK_NAMES do
				if PACK_NAMES[i] == name then
					return i
				end
			end
			return 1
		end

		local function findAnim(animate, folderName, animName, exact)
			local fo = animate:FindFirstChild(folderName)
			if not fo then
				return nil
			end
			local a = fo:FindFirstChild(animName)
			if a and a:IsA("Animation") then
				return a
			end
			if exact then
				return nil
			end
			local kids = fo:GetChildren()
			for i = 1, #kids do
				if kids[i]:IsA("Animation") then
					return kids[i]
				end
			end
			return nil
		end

		callbacks.animStatus = function()
			local char = player.Character
			local hum = nil
			if char then
				hum = char:FindFirstChildOfClass("Humanoid")
			end
			if not char or not char:FindFirstChild("Animate") then
				return "No Animate script found yet."
			end
			if hum and hum.RigType == Enum.HumanoidRigType.R6 then
				return "R6 rig - packages need R15."
			end
			return "Your default set: " .. detected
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
					local fld = DETECT[r]
					if num(defaults[fld]) ~= PACKS[p][fld] then
						all = false
					end
				end
				if all then
					detected = PACKS[p].name
				end
			end
		end

		-- stops every movement animation that is still playing: your default ids and every package id.
		-- This is what stops old and new animations from blending together.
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
					if act.anim and not forceDefault then
						local idx = selIndex(t.sel)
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

		-- several quick changes become one change
		local function schedule()
			applyToken = applyToken + 1
			local tk = applyToken
			task.delay(0.15, function()
				if tk == applyToken and running then
					runApply(false, false)
				end
			end)
		end

		callbacks.animChanged = function()
			schedule()
		end
		callbacks.animReset = function()
			for i = 1, #SEL_KEYS do
				F.anim.v[SEL_KEYS[i]] = "Default"
			end
			closePanel() -- the drop-downs would still show the old names
			applyToken = applyToken + 1
			runApply(true, true)
		end
		edge.anim = function()
			schedule()
		end

		-- every respawn resets the Animate script, so the defaults are read again and the picks re-applied
		local function onCharacter(char)
			hasDefaults = false
			defaults = {}
			defaultNums = {}
			task.spawn(function()
				local animate = char:WaitForChild("Animate", 10)
				if not running or not animate then
					return
				end
				task.wait(0.6)
				if not running or player.Character ~= char then
					return
				end
				capture(animate)
				if act.anim then
					runApply(false, false)
				end
			end)
		end

		conns[#conns + 1] = player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end

		unloaders[#unloaders + 1] = function()
			applyToken = applyToken + 1
			runApply(true, false)
		end
	end

	---------------------------------------------------------------------
	-- ANTI AFK
	---------------------------------------------------------------------
	-- Roblox fires Idled after about 20 minutes without input; a fake click resets that timer
	conns[#conns + 1] = player.Idled:Connect(function()
		if not running or not act.afk then
			return
		end
		pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton2(Vector2.new(0, 0))
		end)
	end)

	---------------------------------------------------------------------
	-- unload: switch everything off and put the original values back
	---------------------------------------------------------------------
	local function unload()
		if not running then
			return
		end
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
		closePanel()
		-- every square off, one more frame of the edge handlers (spin bot / animations stand up and restore)
		for i = 1, #order do
			local f = F[order[i]]
			f.enabled, f.toggled, f.held = false, false, false
		end
		pcall(computeActive)
		for i = 1, #unloaders do
			pcall(unloaders[i])
		end
		for i = 1, #externals do
			local h = externals[i]
			if type(h) == "table" and type(h.Unload) == "function" then
				pcall(h.Unload)
			end
		end
		running = false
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

return Misc2
