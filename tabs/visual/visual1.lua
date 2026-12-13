-- tabs/visual/visual1.lua  (repo: rreruinz/why148modulesset, built by tabs/visual/visual.lua into the LEFT box)
-- ASCII only, conservative syntax (no += and no continue).
--
-- ESP for other players, drawn with the executor's Drawing library (Line, Square, Text, Triangle).
-- Same page as aim.lua / trigger.lua (same look, same pop-outs, same key box, same color picker):
--   [#] ESP                 [None]     [#] = square gradient button (click to turn on / off)
--   the key box on the right: click it, press a key (Esc / Backspace clears). Mode (right-click the row) is
--   "Always" by default, so the ESP is just on while it is enabled. Hold / Toggle use the key.
--
-- Every row with a little color box has a color: click the box (or right-click the row) for the pop-out
-- (color square, hue bar, hex). Some pop-outs also hold a drop-down.
--
--   Bounding Box        a box around the player                                     [color]
--   Corner Box          needs Bounding Box: the box is drawn as four corners only   (uses the box color)
--   Fill Box            needs Bounding Box: fills the box                           [color + transparency]
--   Health Bar          a bar left of the box that shows the health                 [color]
--   Health Text         the health number: "name" = right of the name, "health bar" = next to the bar   [color]
--   Gradient Health Bar needs Health Bar: the bar fades from the low color (bottom) to the bar color (top)  [low color]
--   Skeleton            the bones (R6 and R15)                                       [color]
--   Name                above the box: "username" or "display name"                  [color]
--   Distance            under the box in studs or meters. With Tool on, the distance moves next to the name   [color]
--   Tool                the tool the player is holding, under the box               [color]
--   Rig Type            R6 or R15, right of the box                                  [color]
--   Flags               right of the box: idle / moving / jumping, plus fighting (health went down in the last
--                       3 s) and healing (health went up in the last 3 s)           [color]
--   Tracers             a line from the bottom middle of the screen to the player   [color]
--   Out of View Arrows  an arrow around the middle of the screen toward a player who is off screen   [color]
--   China Hat           a cone on the head                                           [color]
--
-- NEW OPTIONS: Look Line, Head Dot, Gradient Fill, Team Check / Team Colors, Visible Check (raycast), Distance Fade,
-- Trails, Self ESP, Tracer origin (Bottom / Center / Top / Mouse), Hit Marker and Damage Numbers. All of them are
-- also shown on the self preview (the preview plays a demo hit every 2.4 s; Distance Fade and Self ESP have
-- nothing to show there).
--
-- PREVIEW: every option that is turned on is ALSO drawn on your own preview model (the pop-out made by
-- tabs/visual/selfplayermodel.lua, getgenv().Y1_SELFMODEL), with normal gui objects in an overlay on top of the
-- model's ViewportFrame. So you can see every option without hiding the ui and without another player. The preview
-- ignores the master ESP switch / key / mode: a row that is on shows up right away.
--
-- KEYBIND: any keyboard key, Mouse 2, Mouse 3 and the two mouse SIDE buttons (Mouse4 = back, Mouse5 = forward).
--   Roblox cannot see the side buttons, so they are read with the executor's iskeypressed / iskeydown (virtual-key
--   codes 0x05 / 0x06), polled every frame. Without those functions the side buttons cannot be read.
--
-- Drawing objects always sit on top of every Roblox gui, so the ESP does not draw while the Hub ui is shown:
-- it appears once the ui is hidden (the Hide UI button / the hotkey in the Theme panel, through Hub.IsVisible).
-- Distance and health text are written in brackets: [30 studs], [8 m], [75].
--
-- Without a Drawing library nothing can be drawn on other players: a warning is printed once.
--
-- Build signature (what visual.lua calls): Visual1.build(page, ctx) -> { Api = esp, Unload = fn }
-- ctx: Make, Theme, NoDragTag

local CONFIG = {
	Enabled = false, Key = Enum.KeyCode.Unknown, Mode = "Always",
	Box = false, BoxColor = Color3.fromRGB(255, 255, 255),
	CornerBox = false,
	Fill = false, FillColor = Color3.fromRGB(255, 255, 255), FillTransparency = 75,
	HealthBar = false, HealthBarColor = Color3.fromRGB(70, 230, 110),
	HealthText = false, HealthTextColor = Color3.fromRGB(255, 255, 255), HealthTextPos = "Name",
	HealthGradient = false, HealthLowColor = Color3.fromRGB(255, 60, 60),
	Skeleton = false, SkeletonColor = Color3.fromRGB(255, 255, 255),
	Name = false, NameColor = Color3.fromRGB(255, 255, 255), NameType = "Display Name",
	Distance = false, DistanceColor = Color3.fromRGB(200, 200, 205), DistanceUnit = "Studs",
	Tool = false, ToolColor = Color3.fromRGB(255, 205, 90),
	RigType = false, RigColor = Color3.fromRGB(150, 190, 255),
	Flags = false, FlagsColor = Color3.fromRGB(255, 255, 255),
	Tracers = false, TracerColor = Color3.fromRGB(255, 255, 255),
	Arrows = false, ArrowColor = Color3.fromRGB(255, 80, 80),
	ChinaHat = false, HatColor = Color3.fromRGB(255, 200, 60),
	LookLine = false, LookColor = Color3.fromRGB(255, 120, 120),
	HeadDot = false, HeadDotColor = Color3.fromRGB(255, 255, 255),
	FillGradient = false, FillColor2 = Color3.fromRGB(80, 80, 255),
	TeamCheck = false, TeamColor = false,
	VisibleCheck = false, VisibleColor = Color3.fromRGB(80, 255, 120),
	DistanceFade = false, FadeDistance = 500,
	Trails = false, TrailColor = Color3.fromRGB(120, 200, 255), TrailLength = 1.5,
	SelfEsp = false,
	TracerOrigin = "Bottom",
	HitMarker = false, HitColor = Color3.fromRGB(255, 255, 255),
	DamageNumbers = false, DamageColor = Color3.fromRGB(255, 90, 90),
}

local RANGES = {
	FillTransparency = { 0, 100 },
	FadeDistance = { 50, 3000 },
	TrailLength = { 0.3, 4 },
}

local ENUMS = {
	Mode = { "Hold", "Toggle", "Always" },
	HealthTextPos = { "Name", "Health Bar" },
	NameType = { "Username", "Display Name" },
	DistanceUnit = { "Studs", "Meters" },
	TracerOrigin = { "Bottom", "Center", "Top", "Mouse" },
}

local BOOLS = {
	Enabled = true, Box = true, CornerBox = true, Fill = true, HealthBar = true, HealthText = true, HealthGradient = true,
	Skeleton = true, Name = true, Distance = true, Tool = true, RigType = true, Flags = true, Tracers = true,
	Arrows = true, ChinaHat = true, LookLine = true, HeadDot = true, FillGradient = true, TeamCheck = true,
	TeamColor = true, VisibleCheck = true, DistanceFade = true, Trails = true, SelfEsp = true, HitMarker = true,
	DamageNumbers = true,
}

local COLORS = {
	BoxColor = true, FillColor = true, HealthBarColor = true, HealthTextColor = true, HealthLowColor = true,
	SkeletonColor = true, NameColor = true, DistanceColor = true, ToolColor = true, RigColor = true,
	FlagsColor = true, TracerColor = true, ArrowColor = true, HatColor = true, LookColor = true, HeadDotColor = true,
	FillColor2 = true, VisibleColor = true, TrailColor = true, HitColor = true, DamageColor = true,
}

-- The mouse side buttons as keybinds. A keybind is normally an Enum.KeyCode or an Enum.UserInputType; a side
-- button is one of these tables instead (always these same two tables, so == works). vk = Windows virtual-key code.
--   api:Set("Key", SIDE[1])   or   api:Set("Key", "Mouse4")
local SIDE = {
	{ kind = "side", name = "Mouse4", vk = 0x05 }, -- back button
	{ kind = "side", name = "Mouse5", vk = 0x06 }, -- forward button
}
local SIDE_BY_NAME = {}
for i = 1, #SIDE do
	SIDE_BY_NAME[SIDE[i].name] = SIDE[i]
end

---------------------------------------------------------------------
-- THE ENGINE
---------------------------------------------------------------------
local R15_BONES = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}

local BLACK = Color3.fromRGB(0, 0, 0)
local TEXT_SIZE = 13
local GRADIENT_STEPS = 10 -- segments of the gradient health bar
local HAT_SIDES = 14 -- corners of the china hat
local STUD_TO_M = 0.28 -- 1 stud is about 0.28 meters
local FLAG_HOLD = 3 -- seconds "fighting" / "healing" stay after the health last changed

local function lerpColor(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local function createEsp(userOpts, hubOf)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
	local player = Players.LocalPlayer
	local STEP_NAME = string.format("Y1EspStep_%d_%d", math.floor(os.clock() * 1000), math.random(1, 1000000))

	local S = {}
	for k, v in pairs(CONFIG) do
		S[k] = v
	end

	local running, armed = true, false
	local conns, stateCbs, lastNote = {}, {}, ""

	local function notify()
		local key = tostring(S.Enabled) .. tostring(armed)
		if key == lastNote then
			return
		end
		lastNote = key
		for i = 1, #stateCbs do
			pcall(stateCbs[i], S.Enabled, armed)
		end
	end

	-- the Drawing library of the executor (nil = nothing can be drawn)
	local Lib = nil
	do
		local okL, lib = pcall(function()
			return Drawing
		end)
		if okL and lib ~= nil then
			local okN, probe = pcall(function()
				return lib.new("Line")
			end)
			if okN and probe ~= nil then
				pcall(function()
					probe:Remove()
				end)
				Lib = lib
			end
		end
	end

	-- Drawing objects are always on top of every Roblox gui, so the ESP waits while the Hub ui is shown: it only
	-- draws once the ui is hidden (Hide UI in the Theme panel). hubOf() returns the Hub (IsVisible / SetVisible).
	-- No Hub found = nothing to wait for.
	local function uiShown()
		if hubOf == nil then
			return false
		end
		local okH, hub = pcall(hubOf)
		if not okH or type(hub) ~= "table" or type(hub.IsVisible) ~= "function" then
			return false
		end
		local okV, shown = pcall(hub.IsVisible)
		return okV and shown == true
	end

	-- Reading the mouse side buttons (see the top of the file).
	local okK, keyPressed = pcall(function()
		return iskeypressed
	end)
	if not okK or type(keyPressed) ~= "function" then
		okK, keyPressed = pcall(function()
			return iskeydown
		end)
	end
	if not okK or type(keyPressed) ~= "function" then
		keyPressed = nil
	end
	local okA, rbxActive = pcall(function()
		return isrbxactive
	end)
	if not okA or type(rbxActive) ~= "function" then
		rbxActive = nil
	end
	local sideFailed = false

	-- true / false = the side button is down / up, nil = it cannot be read here
	local function readSide(sb)
		if keyPressed == nil or sideFailed then
			return nil
		end
		if rbxActive ~= nil then
			local okW, active = pcall(rbxActive)
			if okW and active == false then
				return false
			end
		end
		local ok, down = pcall(keyPressed, sb.vk)
		if not ok then
			sideFailed = true
			return nil
		end
		if type(down) == "number" then
			return down ~= 0
		end
		return down == true
	end

	local function setArmed(v)
		if not S.Enabled or not running then
			v = false
		end
		armed = v
		notify()
	end

	local function refreshArmed()
		setArmed(S.Enabled and S.Mode == "Always")
	end

	-- The keybind was pressed / released (by a keyboard key, a mouse button, or a side button).
	local function bindDown()
		if not running or not S.Enabled or S.Mode == "Always" then
			return
		end
		setArmed(S.Mode == "Hold" or not armed)
	end

	local function bindUp()
		if running and S.Mode == "Hold" then
			setArmed(false)
		end
	end

	-- A side button never arrives as an input event, so while one is the keybind it is checked every frame.
	local sideDown = false
	local function pollSide()
		local key = S.Key
		if type(key) ~= "table" then
			sideDown = false
			return
		end
		local down = readSide(key)
		if down == nil then
			return
		end
		if down and not sideDown then
			sideDown = true
			bindDown()
		elseif not down and sideDown then
			sideDown = false
			bindUp()
		end
	end

	---------------------------------------------------------------------
	-- drawing helpers. Every player has a set of named Drawing objects, made when they are first needed.
	-- An object that was not used this frame is hidden at the end of the frame.
	---------------------------------------------------------------------
	local store = {} -- [player] = { items, used, shown, hp, hurtAt, healAt, char, parts }
	local frameId = 0
	local warned = false
	local curFade = 1 -- distance fade of the player being drawn (1 = solid)
	local fontId = 2 -- the Drawing font of the ESP text (set by visual2.lua's Font drop-down)

	-- visual2.lua's api (getgenv().Y1_ESPCOLORS): fonts, and the colors of Target / Friendly / Enemy / teams
	local function colorsApi()
		local okG, g = pcall(getgenv)
		local c = okG and type(g) == "table" and g.Y1_ESPCOLORS or nil
		if type(c) == "table" and type(c.ColorFor) == "function" then
			return c
		end
		return nil
	end

	local function espFont()
		local c = colorsApi()
		if c and type(c.FontId) == "function" then
			local ok, id = pcall(c.FontId, c)
			if ok and type(id) == "number" then
				return id
			end
		end
		return 2
	end
	local hitAt = nil -- when a hit marker was last triggered
	local hitE = { items = {}, used = {}, shown = {}, parts = {} } -- the hit marker's own drawing objects

	local function entry(plr)
		local e = store[plr]
		if e == nil then
			e = { items = {}, used = {}, shown = {}, parts = {} }
			store[plr] = e
		end
		return e
	end

	local function draw(e, name, class, z)
		local d = e.items[name]
		if d == nil then
			local ok, obj = pcall(function()
				return Lib.new(class)
			end)
			if not ok or obj == nil then
				return nil
			end
			d = obj
			e.items[name] = d
			if z then
				pcall(function()
					d.ZIndex = z
				end)
			end
		end
		e.used[name] = frameId
		e.shown[name] = true
		return d
	end

	-- hides what this player did not use in this frame
	local function sweep(e)
		for name, d in pairs(e.items) do
			if e.used[name] ~= frameId and e.shown[name] then
				e.shown[name] = false
				pcall(function()
					d.Visible = false
				end)
			end
		end
	end

	local function removeEntry(plr)
		local e = store[plr]
		if e then
			for _, d in pairs(e.items) do
				pcall(function()
					d:Remove()
				end)
			end
			store[plr] = nil
		end
	end

	local function px(v)
		return math.floor(v + 0.5)
	end

	local function line(e, name, a, b, color, thick, z, alpha)
		local d = draw(e, name, "Line", z)
		if d then
			d.From, d.To = Vector2.new(px(a.X), px(a.Y)), Vector2.new(px(b.X), px(b.Y))
			d.Color, d.Thickness, d.Transparency, d.Visible = color, thick, curFade * (alpha or 1), true
		end
	end

	-- transp: Drawing style, 1 = solid, 0 = invisible
	local function rect(e, name, x, y, w, h, color, filled, thick, transp, z)
		local d = draw(e, name, "Square", z)
		if d then
			d.Position, d.Size = Vector2.new(px(x), px(y)), Vector2.new(px(w), px(h))
			d.Color, d.Filled, d.Thickness, d.Transparency, d.Visible = color, filled, thick, (transp or 1) * curFade, true
		end
	end

	-- a text object (left aligned unless center), returns the object and its width
	local function label(e, name, str, x, y, color, center, alpha)
		local d = draw(e, name, "Text", 5)
		if not d then
			return nil, 0
		end
		d.Text, d.Size, d.Color, d.Center = str, TEXT_SIZE, color, center and true or false
		d.Outline, d.OutlineColor, d.Transparency = true, BLACK, curFade * (alpha or 1)
		pcall(function()
			d.Font = fontId
		end)
		d.Position, d.Visible = Vector2.new(px(x), px(y)), true
		local w = #str * TEXT_SIZE * 0.5
		local okB, b = pcall(function()
			return d.TextBounds
		end)
		if okB and b and b.X > 0 then
			w = b.X
		end
		return d, w
	end

	-- a circle (the head dot)
	local function circle(e, name, pos, r, color, filled, thick, z)
		local d = draw(e, name, "Circle", z)
		if d then
			d.Position, d.Radius, d.NumSides = Vector2.new(px(pos.X), px(pos.Y)), r, 24
			d.Color, d.Filled, d.Thickness, d.Transparency, d.Visible = color, filled, thick, curFade, true
		end
	end

	---------------------------------------------------------------------
	-- one player
	---------------------------------------------------------------------
	local function part(e, char, name)
		local p = e.parts[name]
		if p == nil or p.Parent ~= char then
			p = char:FindFirstChild(name)
			e.parts[name] = p
		end
		return p
	end

	local function toScreen(cam, pos)
		local v = cam:WorldToViewportPoint(pos)
		return Vector2.new(v.X, v.Y), v.Z
	end

	-- a line between two world points, only when both are in front of the camera
	local function worldLine(e, name, cam, a, b, color)
		local sa, za = toScreen(cam, a)
		local sb, zb = toScreen(cam, b)
		if za > 0 and zb > 0 then
			line(e, name, sa, sb, color, 1, 2)
		end
	end

	local function drawSkeleton(e, char, isR15, cam, color)
		if isR15 then
			for i = 1, #R15_BONES do
				local a, b = part(e, char, R15_BONES[i][1]), part(e, char, R15_BONES[i][2])
				if a and b then
					worldLine(e, "sk" .. i, cam, a.Position, b.Position, color)
				end
			end
			return
		end
		local head, torso = part(e, char, "Head"), part(e, char, "Torso")
		if not (head and torso) then
			return
		end
		local neck, pelvis = torso.CFrame * Vector3.new(0, 1, 0), torso.CFrame * Vector3.new(0, -1, 0)
		worldLine(e, "sk1", cam, head.Position, neck, color)
		worldLine(e, "sk2", cam, neck, pelvis, color)
		local limbs = { { "Left Arm", neck }, { "Right Arm", neck }, { "Left Leg", pelvis }, { "Right Leg", pelvis } }
		for i = 1, #limbs do
			local p = part(e, char, limbs[i][1])
			if p then
				local top, bottom = p.CFrame * Vector3.new(0, 1, 0), p.CFrame * Vector3.new(0, -1, 0)
				worldLine(e, "sk" .. (i * 2 + 1), cam, limbs[i][2], top, color)
				worldLine(e, "sk" .. (i * 2 + 2), cam, top, bottom, color)
			end
		end
	end

	local hatCos, hatSin = {}, {}
	for i = 0, HAT_SIDES do
		hatCos[i] = math.cos(i / HAT_SIDES * math.pi * 2)
		hatSin[i] = math.sin(i / HAT_SIDES * math.pi * 2)
	end

	local function drawHat(e, head, cam, color)
		local hp = head.Position
		local base = Vector3.new(hp.X, hp.Y + head.Size.Y * 0.5 - 0.05, hp.Z)
		local apex = base + Vector3.new(0, 0.8, 0)
		local sApex, zApex = toScreen(cam, apex)
		if zApex <= 0 then
			return
		end
		local ring, ok = {}, true
		for i = 0, HAT_SIDES do
			local s, z = toScreen(cam, base + Vector3.new(hatCos[i] * 1.2, 0, hatSin[i] * 1.2))
			if z <= 0 then
				ok = false
				break
			end
			ring[i] = s
		end
		if not ok then
			return
		end
		for i = 0, HAT_SIDES - 1 do
			local t = draw(e, "hat" .. i, "Triangle", 1)
			if t then
				t.PointA, t.PointB, t.PointC = sApex, ring[i], ring[i + 1]
				t.Color, t.Filled, t.Thickness, t.Transparency, t.Visible = color, true, 1, 0.6 * curFade, true
			end
			line(e, "hatr" .. i, ring[i], ring[i + 1], color, 1, 2)
		end
	end

	-- an arrow around the middle of the screen, pointing at a player who is off screen
	local function drawArrow(e, cam, vp, pos, color)
		local rel = cam.CFrame:PointToObjectSpace(pos)
		local dx, dy = rel.X, -rel.Y
		local len = math.sqrt(dx * dx + dy * dy)
		if len < 0.001 then
			dx, dy, len = 0, 1, 1 -- straight ahead / behind: point down
		end
		local dir = Vector2.new(dx / len, dy / len)
		local perp = Vector2.new(-dir.Y, dir.X)
		local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
		local tip = center + dir * (math.min(vp.X, vp.Y) * 0.36)
		local size = 15
		local back = tip - dir * size
		local b, c = back + perp * (size * 0.55), back - perp * (size * 0.55)
		local o = draw(e, "arrowO", "Triangle", 1)
		if o then
			o.PointA, o.PointB, o.PointC = tip, b, c
			o.Color, o.Filled, o.Thickness, o.Transparency, o.Visible = BLACK, false, 3, curFade, true
		end
		local t = draw(e, "arrow", "Triangle", 2)
		if t then
			t.PointA, t.PointB, t.PointC = tip, b, c
			t.Color, t.Filled, t.Thickness, t.Transparency, t.Visible = color, true, 1, curFade, true
		end
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	-- true when nothing solid is between the camera and the target part
	local function canSee(cam, char, target)
		local ign = { char }
		if player.Character then
			ign[#ign + 1] = player.Character
		end
		rayParams.FilterDescendantsInstances = ign
		local from = cam.CFrame.Position
		return workspace:Raycast(from, target.Position - from, rayParams) == nil
	end

	local MAX_TRAIL_POINTS = 60

	-- the screen rectangle around the WHOLE body: every corner of every body part is projected and the min / max is
	-- taken, so a box follows arms held out, legs apart, a crouch, etc. Returns minX, minY, maxX, maxY (or nil).
	local function bodyBox(e, char, cam, now)
		if e.bodyChar ~= char or not e.body or now - e.bodyAt > 2 then
			e.bodyChar, e.bodyAt, e.body = char, now, {}
			for _, c in ipairs(char:GetChildren()) do
				if c:IsA("BasePart") then
					e.body[#e.body + 1] = c
				end
			end
		end
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		for i = 1, #e.body do
			local p = e.body[i]
			if p.Parent == char then
				local cf, hs = p.CFrame, p.Size * 0.5
				for ix = -1, 1, 2 do
					for iy = -1, 1, 2 do
						for iz = -1, 1, 2 do
							local v = cam:WorldToViewportPoint(cf * Vector3.new(hs.X * ix, hs.Y * iy, hs.Z * iz))
							if v.Z > 0 then
								if v.X < minX then minX = v.X end
								if v.X > maxX then maxX = v.X end
								if v.Y < minY then minY = v.Y end
								if v.Y > maxY then maxY = v.Y end
							end
						end
					end
				end
			end
		end
		if minX == math.huge then
			return nil
		end
		return minX, minY, maxX, maxY
	end

	local function drawPlayer(plr, e, cam, vp, origin, now)
		local isSelf = plr == player
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not hum or not root or hum.Health <= 0 then
			e.hp = nil
			return
		end
		if e.char ~= char then
			e.char, e.parts, e.hp, e.hurtAt, e.healAt, e.trail, e.dmg = char, {}, nil, nil, nil, nil, nil
		end

		-- health history, for the flags, the hit marker and the damage numbers
		local hp = hum.Health
		local dropped = nil
		if e.hp ~= nil then
			if hp < e.hp - 0.01 then
				e.hurtAt = now
				dropped = e.hp - hp
			elseif hp > e.hp + 0.01 then
				e.healAt = now
			end
		end
		e.hp = hp

		-- team check: teammates are not drawn
		if not isSelf and S.TeamCheck and plr.Team ~= nil and plr.Team == player.Team then
			return
		end

		local rp = root.Position
		local dist = (rp - origin).Magnitude

		-- distance fade: everything gets fainter the further away the player is (gone at FadeDistance)
		curFade = 1
		if S.DistanceFade then
			curFade = math.clamp(1 - dist / S.FadeDistance, 0, 1)
			if curFade < 0.03 then
				curFade = 1
				return
			end
		end

		-- colors set in visual2.lua / players.lua: a player marked Target / Friendly / Enemy (whose type is switched on)
		-- is drawn in that color in EVERY visual; visual2's team colors come after the visible color
		local setCol, roleCol = nil, nil
		local cApi = colorsApi()
		if cApi then
			local okC, c, kind = pcall(cApi.ColorFor, cApi, plr)
			if okC and c then
				setCol = c
				if kind ~= "Team" then
					roleCol = c
				end
			end
		end

		if dropped then
			if S.HitMarker and not isSelf then
				hitAt = now
			end
			if S.DamageNumbers then
				e.dmg = e.dmg or {}
				e.dmg[#e.dmg + 1] = { t = now, amt = dropped, ox = math.random(-14, 14) }
			end
		end

		local head = part(e, char, "Head")
		-- your own character from first person: nothing to draw
		if isSelf and head and (cam.CFrame.Position - head.Position).Magnitude < 2.5 then
			return
		end

		local rv = cam:WorldToViewportPoint(rp)
		local onScreen = rv.Z > 0 and rv.X > -40 and rv.X < vp.X + 40 and rv.Y > -40 and rv.Y < vp.Y + 40
		if not onScreen then
			if S.Arrows and not isSelf then
				drawArrow(e, cam, vp, rp, roleCol or S.ArrowColor)
			end
			return
		end

		local isR15 = hum.RigType == Enum.HumanoidRigType.R15
		local topY = (head and (head.Position.Y + head.Size.Y * 0.5) or (rp.Y + 2.5)) + 0.1
		local botY = isR15 and (rp.Y - hum.HipHeight - root.Size.Y * 0.5) or (rp.Y - 3)
		local top = cam:WorldToViewportPoint(Vector3.new(rp.X, topY, rp.Z))
		local bot = cam:WorldToViewportPoint(Vector3.new(rp.X, botY, rp.Z))
		if top.Z <= 0 or bot.Z <= 0 then
			return
		end
		local h = bot.Y - top.Y
		if h < 3 then
			return
		end
		local w = h * 0.58
		local cx = (top.X + bot.X) * 0.5
		local x1, y1, x2, y2 = cx - w * 0.5, top.Y, cx + w * 0.5, bot.Y
		local pxPerStud = h / math.max(topY - botY, 1)
		-- fit the box to the whole body (arms out, legs apart) instead of a fixed width
		local fx1, fy1, fx2, fy2 = bodyBox(e, char, cam, now)
		if fx1 then
			x1, y1, x2, y2 = fx1 - 1, fy1 - 1, fx2 + 1, fy2 + 1
			w, h, cx = x2 - x1, y2 - y1, (x1 + x2) * 0.5
		end

		-- colors: visible color (line of sight) beats the team color, which beats the row's own color
		local teamCol = (S.TeamColor and plr.Team ~= nil) and plr.TeamColor.Color or nil
		local seen = false
		if S.VisibleCheck and head then
			seen = canSee(cam, char, head)
		end
		local function pick(base)
			if roleCol then
				return roleCol
			end
			if seen then
				return S.VisibleColor
			end
			return setCol or teamCol or base
		end

		-- box, corner box, fill (plain or gradient)
		if S.Box then
			if S.Fill then
				local fillT = 1 - S.FillTransparency / 100
				local fillC1 = pick(S.FillColor)
				local fillC2 = roleCol and roleCol:Lerp(BLACK, 0.6) or S.FillColor2
				if S.FillGradient then
					-- whole pixel rows that touch but never overlap, so the see-through fill has no seams or stripes
					local STEPS = math.clamp(math.floor(h / 3), 6, 40)
					local prev = px(y1)
					for i = 1, STEPS do
						local nextY = (i == STEPS) and px(y2) or px(y1 + h * i / STEPS)
						if nextY > prev then
							rect(e, "fg" .. i, x1, prev, w, nextY - prev, lerpColor(fillC1, fillC2, (i - 0.5) / STEPS), true, 1, fillT, 0)
						end
						prev = nextY
					end
				else
					rect(e, "fill", x1, y1, w, h, fillC1, true, 1, fillT, 0)
				end
			end
			local boxCol = pick(S.BoxColor)
			if S.CornerBox then
				local L = math.max(4, math.min(w, h) * 0.28)
				local segs = {
					{ x1, y1, x1 + L, y1 }, { x1, y1, x1, y1 + L }, { x2, y1, x2 - L, y1 }, { x2, y1, x2, y1 + L },
					{ x1, y2, x1 + L, y2 }, { x1, y2, x1, y2 - L }, { x2, y2, x2 - L, y2 }, { x2, y2, x2, y2 - L },
				}
				for i = 1, #segs do
					local s = segs[i]
					line(e, "cO" .. i, Vector2.new(s[1], s[2]), Vector2.new(s[3], s[4]), BLACK, 3, 1)
				end
				for i = 1, #segs do
					local s = segs[i]
					line(e, "c" .. i, Vector2.new(s[1], s[2]), Vector2.new(s[3], s[4]), boxCol, 1, 2)
				end
			else
				rect(e, "boxO", x1, y1, w, h, BLACK, false, 3, 1, 1)
				rect(e, "box", x1, y1, w, h, boxCol, false, 1, 1, 2)
			end
		end

		-- health bar (and where the bar's top is, for the text next to it)
		local maxHp = hum.MaxHealth > 0 and hum.MaxHealth or 100
		local frac = math.clamp(hp / maxHp, 0, 1)
		local bx, bw = x1 - 6, 3
		if S.HealthBar then
			rect(e, "hbBack", bx - 1, y1 - 1, bw + 2, h + 2, BLACK, true, 1, 0.65, 1)
			if S.HealthGradient then
				for i = 1, GRADIENT_STEPS do
					local lo, hi = (i - 1) / GRADIENT_STEPS, math.min(i / GRADIENT_STEPS, frac)
					if hi > lo then
						local c = lerpColor(S.HealthLowColor, S.HealthBarColor, (i - 0.5) / GRADIENT_STEPS)
						rect(e, "hg" .. i, bx, y2 - h * hi, bw, h * (hi - lo) + 0.6, c, true, 1, 1, 2)
					end
				end
			elseif frac > 0 then
				rect(e, "hb", bx, y2 - h * frac, bw, h * frac, S.HealthBarColor, true, 1, 1, 2)
			end
		end

		-- the line above the box: name, health text (next to the name) and distance (next to the name when Tool is on)
		local top1 = {}
		if S.Name then
			top1[#top1 + 1] = { "name", S.NameType == "Username" and plr.Name or plr.DisplayName, pick(S.NameColor) }
		end
		if S.HealthText and S.HealthTextPos == "Name" then
			top1[#top1 + 1] = { "hptext", "[" .. math.floor(hp + 0.5) .. "]", pick(S.HealthTextColor) }
		end
		local distStr = S.DistanceUnit == "Meters" and ("[" .. math.floor(dist * STUD_TO_M + 0.5) .. " m]") or ("[" .. math.floor(dist + 0.5) .. " studs]")
		if S.Distance and S.Tool then
			top1[#top1 + 1] = { "dist", distStr, pick(S.DistanceColor) }
		end
		if #top1 > 0 then
			local total, objs = 0, {}
			for i = 1, #top1 do
				local d, tw = label(e, top1[i][1], top1[i][2], cx, y1 - TEXT_SIZE - 3, top1[i][3], false)
				objs[i] = { d, tw }
				total = total + tw + (i > 1 and 5 or 0)
			end
			local x = cx - total * 0.5
			for i = 1, #objs do
				if objs[i][1] then
					objs[i][1].Position = Vector2.new(px(x), px(y1 - TEXT_SIZE - 3))
				end
				x = x + objs[i][2] + 5
			end
		end

		-- damage numbers: float up above the name and fade out over one second
		if e.dmg then
			local keep, slot = {}, 0
			for i = 1, #e.dmg do
				local d = e.dmg[i]
				local age = now - d.t
				if age < 1 then
					keep[#keep + 1] = d
					if S.DamageNumbers and slot < 6 then
						slot = slot + 1
						label(e, "dmg" .. slot, "-" .. math.floor(d.amt + 0.5), cx + d.ox, y1 - 34 - age * 30, S.DamageColor, true, 1 - age)
					end
				end
			end
			e.dmg = keep
		end

		-- health text next to the bar: right aligned, at the height of the bar's top
		if S.HealthText and S.HealthTextPos == "Health Bar" then
			local str = "[" .. math.floor(hp + 0.5) .. "]"
			local d, tw = label(e, "hptextbar", str, 0, 0, pick(S.HealthTextColor), false)
			if d then
				local ty = math.clamp(y2 - h * frac - TEXT_SIZE * 0.5, y1 - 2, y2 - TEXT_SIZE)
				d.Position = Vector2.new(px(bx - 3 - tw), px(ty))
			end
		end

		-- under the box: tool, and the distance when Tool is off
		local under = y2 + 2
		local tool = S.Tool and char:FindFirstChildOfClass("Tool") or nil
		if tool then
			label(e, "tool", tool.Name, cx, under, pick(S.ToolColor), true)
			under = under + TEXT_SIZE
		end
		if S.Distance and not S.Tool then
			label(e, "distu", distStr, cx, under, pick(S.DistanceColor), true)
			under = under + TEXT_SIZE
		end

		-- right of the box: rig type, then the flags
		local ry = y1
		if S.RigType then
			label(e, "rig", isR15 and "R15" or "R6", x2 + 5, ry, pick(S.RigColor), false)
			ry = ry + TEXT_SIZE
		end
		if S.Flags then
			local vel = root.AssemblyLinearVelocity
			local state = "idle"
			local hs = hum:GetState()
			if hs == Enum.HumanoidStateType.Jumping or hs == Enum.HumanoidStateType.Freefall or math.abs(vel.Y) > 6 then
				state = "jumping"
			elseif math.sqrt(vel.X * vel.X + vel.Z * vel.Z) > 1.5 then
				state = "moving"
			end
			local list = { state }
			if e.hurtAt and now - e.hurtAt < FLAG_HOLD then
				list[#list + 1] = "fighting"
			end
			if e.healAt and now - e.healAt < FLAG_HOLD then
				list[#list + 1] = "healing"
			end
			for i = 1, #list do
				label(e, "flag" .. i, list[i], x2 + 5, ry, pick(S.FlagsColor), false)
				ry = ry + TEXT_SIZE
			end
		end

		if S.Skeleton then
			drawSkeleton(e, char, isR15, cam, pick(S.SkeletonColor))
		end

		-- tracer, from the chosen origin
		if S.Tracers then
			local from
			if S.TracerOrigin == "Top" then
				from = Vector2.new(vp.X * 0.5, 0)
			elseif S.TracerOrigin == "Center" then
				from = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
			elseif S.TracerOrigin == "Mouse" then
				local m = UIS:GetMouseLocation()
				from = Vector2.new(m.X, m.Y)
			else
				from = Vector2.new(vp.X * 0.5, vp.Y)
			end
			line(e, "tracer", from, Vector2.new(cx, y2), pick(S.TracerColor), 1, 2)
		end

		-- look direction: a line from the head along where the player faces
		if S.LookLine and head then
			local sa, za = toScreen(cam, head.Position)
			local sb, zb = toScreen(cam, head.Position + head.CFrame.LookVector * 8)
			if za > 0 and zb > 0 then
				line(e, "lookO", sa, sb, BLACK, 3, 1)
				line(e, "look", sa, sb, pick(S.LookColor), 1, 2)
			end
		end

		-- head dot
		if S.HeadDot and head then
			local sh, zh = toScreen(cam, head.Position)
			if zh > 0 then
				local scale = pxPerStud
				local r = math.max(2, head.Size.Y * 0.45 * scale)
				circle(e, "hdO", sh, r + 1, BLACK, false, 3, 1)
				circle(e, "hd", sh, r, pick(S.HeadDotColor), true, 1, 2)
			end
		end

		if S.ChinaHat and head then
			drawHat(e, head, cam, pick(S.HatColor))
		end

		-- trails: where the player's feet have been over the last TrailLength seconds, fading with age
		if S.Trails then
			local tr = e.trail
			if tr == nil then
				tr = {}
				e.trail = tr
			end
			local feet = Vector3.new(rp.X, botY, rp.Z)
			local last = tr[#tr]
			if not last or (last.p - feet).Magnitude > 0.3 then
				tr[#tr + 1] = { p = feet, t = now }
			end
			while #tr > 0 and (now - tr[1].t > S.TrailLength or #tr > MAX_TRAIL_POINTS) do
				table.remove(tr, 1)
			end
			for i = 1, #tr do
				local a = tr[i]
				local bp = tr[i + 1] and tr[i + 1].p or feet
				local sa, za = toScreen(cam, a.p)
				local sb, zb = toScreen(cam, bp)
				if za > 0 and zb > 0 then
					line(e, "tr" .. i, sa, sb, pick(S.TrailColor), 2, 1, 1 - (now - a.t) / S.TrailLength)
				end
			end
		else
			e.trail = nil
		end
	end

	local function step()
		frameId = frameId + 1
		fontId = espFont()
		local cam = workspace.CurrentCamera
		local show = running and armed and S.Enabled and Lib ~= nil and cam ~= nil and not uiShown()
		local origin, vp = nil, nil
		if show then
			vp = cam.ViewportSize
			local myChar = player.Character
			local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
			origin = myRoot and myRoot.Position or cam.CFrame.Position
		end
		local now = os.clock()
		for plr, e in pairs(store) do
			if plr.Parent == nil then
				removeEntry(plr)
			end
		end
		if show then
			local all = Players:GetPlayers()
			for i = 1, #all do
				local plr = all[i]
				if plr ~= player or S.SelfEsp then
					local e = entry(plr)
					local ok, err = pcall(drawPlayer, plr, e, cam, vp, origin, now)
					if not ok and not warned then
						warned = true
						warn("[esp] draw error: " .. tostring(err))
					end
				end
			end
		end
		-- hit marker: an X in the middle of the screen that fades out in 0.35 s
		curFade = 1
		if show and S.HitMarker and hitAt and now - hitAt < 0.35 then
			local a = 1 - (now - hitAt) / 0.35
			local mx, my = vp.X * 0.5, vp.Y * 0.5
			local dirs = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
			curFade = a
			for i = 1, #dirs do
				local d = dirs[i]
				local pa, pb = Vector2.new(mx + d[1] * 4, my + d[2] * 4), Vector2.new(mx + d[1] * 10, my + d[2] * 10)
				line(hitE, "hmO" .. i, pa, pb, BLACK, 3, 1)
				line(hitE, "hm" .. i, pa, pb, S.HitColor, 1, 2)
			end
			curFade = 1
		end
		for _, e in pairs(store) do
			sweep(e)
		end
		sweep(hitE)
	end

	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	-- right after the game's camera script, so the projection uses this frame's camera
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, step)
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		pollSide() -- a mouse side button as the keybind
	end)
	conns[#conns + 1] = Players.PlayerRemoving:Connect(function(plr)
		removeEntry(plr)
	end)

	local function matches(input, bind)
		if type(bind) == "table" then
			return false -- a side button never comes through UserInputService (pollSide handles it)
		end
		if bind == Enum.KeyCode.Unknown then
			return false -- no key set
		end
		if bind.EnumType == Enum.KeyCode then
			return input.KeyCode == bind
		end
		return input.UserInputType == bind
	end

	conns[#conns + 1] = UIS.InputBegan:Connect(function(input, processed)
		if not running or not S.Enabled or S.Mode == "Always" or not matches(input, S.Key) then
			return
		end
		if processed and S.Key.EnumType == Enum.KeyCode then
			return
		end
		bindDown()
	end)

	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if running and S.Mode == "Hold" and matches(input, S.Key) then
			bindUp()
		end
	end)

	local api = { Settings = S }

	function api:Set(name, value)
		if type(name) ~= "string" or CONFIG[name] == nil then
			return false
		end
		if name == "Key" then
			if type(value) == "string" and SIDE_BY_NAME[value] then
				value = SIDE_BY_NAME[value] -- "Mouse4" / "Mouse5"
			end
			local isSide = type(value) == "table" and SIDE_BY_NAME[value.name] == value
			if not isSide and (typeof(value) ~= "EnumItem" or (value.EnumType ~= Enum.KeyCode and value.EnumType ~= Enum.UserInputType)) then
				return false
			end
			S.Key = value
			-- a side button that is held right now (you just pressed it to pick it) does not count as a press
			sideDown = isSide and (readSide(value) == true) or false
			if S.Mode ~= "Always" then
				setArmed(false)
			end
			return true
		end
		if COLORS[name] then
			if typeof(value) ~= "Color3" then
				return false
			end
			S[name] = value
			return true
		end
		if ENUMS[name] then
			for _, opt in ipairs(ENUMS[name]) do
				if opt == value then
					S[name] = value
					if name == "Mode" then
						refreshArmed()
					end
					return true
				end
			end
			return false
		end
		if BOOLS[name] then
			if type(value) ~= "boolean" then
				return false
			end
			S[name] = value
			if name == "Enabled" then
				refreshArmed()
			end
			return true
		end
		if RANGES[name] and type(value) == "number" then
			S[name] = math.clamp(value, RANGES[name][1], RANGES[name][2])
			return true
		end
		return false
	end

	function api:Get(name)
		return S[name]
	end

	function api:SetEnabled(on)
		api:Set("Enabled", on and true or false)
	end

	function api:IsEnabled()
		return S.Enabled
	end

	function api:IsArmed()
		return armed
	end

	-- can anything be drawn on this executor? (needs the Drawing library)
	function api:DrawingAvailable()
		return Lib ~= nil
	end

	-- can the mouse side buttons be read on this executor? (needs iskeypressed or iskeydown)
	function api:SideButtonsAvailable()
		return keyPressed ~= nil and not sideFailed
	end

	-- true / false = a side button (one of SIDE) is down / up, nil = it cannot be read
	function api:ReadSide(sb)
		return readSide(sb)
	end

	function api:OnState(fn)
		if type(fn) == "function" then
			stateCbs[#stateCbs + 1] = fn
		end
	end

	function api:Unload()
		if not running then
			return
		end
		running, armed, S.Enabled = false, false, false
		pcall(function()
			RunService:UnbindFromRenderStep(STEP_NAME)
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns, stateCbs = {}, {}
		for plr in pairs(store) do
			removeEntry(plr)
		end
		for _, d in pairs(hitE.items) do
			pcall(function()
				d:Remove()
			end)
		end
		notify()
	end

	if type(userOpts) == "table" then
		for k, v in pairs(userOpts) do
			api:Set(k, v)
		end
	end
	refreshArmed()
	return api
end

---------------------------------------------------------------------
-- THE PAGE
---------------------------------------------------------------------
local Visual1 = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local function sl(key, name, step, fmt)
	return { key = key, name = name, step = step, fmt = fmt, min = RANGES[key][1], max = RANGES[key][2] }
end

-- switch = the setting the square turns on / off, key = shows the key box, swatch = the color box on the row
-- (click it for the pop-out), items = what the pop-out holds (default: the color of the swatch), note = small text
-- next to the name, panel = the row has a pop-out (right-click the row too)
local SECTIONS = {
	{ title = "esp", rows = {
		{ id = "esp", title = "ESP", switch = "Enabled", key = true, panel = true,
			items = { { dropdown = "Mode", label = "mode" } } },
		{ id = "selfesp", title = "Self ESP", switch = "SelfEsp", note = "[third person]" },
		{ id = "teamcheck", title = "Team Check", switch = "TeamCheck", note = "[hide teammates]" },
		{ id = "teamcolor", title = "Team Colors", switch = "TeamColor", note = "[team color]" },
		{ id = "visible", title = "Visible Check", switch = "VisibleCheck", swatch = "VisibleColor", panel = true,
			note = "[line of sight]" },
		{ id = "fade", title = "Distance Fade", switch = "DistanceFade", inline = { sl("FadeDistance", "Max", 10, "%d") } },
	} },
	{ title = "box", rows = {
		{ id = "box", title = "Bounding Box", switch = "Box", swatch = "BoxColor", panel = true },
		{ id = "corner", title = "Corner Box", switch = "CornerBox", note = "[bounding box]" },
		{ id = "fill", title = "Fill Box", switch = "Fill", swatch = "FillColor", panel = true, note = "[bounding box]",
			items = { { color = "FillColor", alpha = "FillTransparency", alphaLabel = "Transparency" } } },
		{ id = "fillgrad", title = "Gradient Fill", switch = "FillGradient", swatch = "FillColor2", panel = true,
			note = "[2nd color]" },
	} },
	{ title = "health", rows = {
		{ id = "hbar", title = "Health Bar", switch = "HealthBar", swatch = "HealthBarColor", panel = true },
		{ id = "htext", title = "Health Text", switch = "HealthText", swatch = "HealthTextColor", panel = true,
			items = { { dropdown = "HealthTextPos", label = "position", width = 100 }, { color = "HealthTextColor" } } },
		{ id = "hgrad", title = "Gradient Health Bar", switch = "HealthGradient", swatch = "HealthLowColor", panel = true,
			note = "[low color]" },
	} },
	{ title = "player", rows = {
		{ id = "skeleton", title = "Skeleton", switch = "Skeleton", swatch = "SkeletonColor", panel = true },
		{ id = "name", title = "Name", switch = "Name", swatch = "NameColor", panel = true,
			items = { { dropdown = "NameType", label = "type", width = 110 }, { color = "NameColor" } } },
		{ id = "distance", title = "Distance", switch = "Distance", swatch = "DistanceColor", panel = true,
			items = { { dropdown = "DistanceUnit", label = "unit", width = 100 }, { color = "DistanceColor" } } },
		{ id = "tool", title = "Tool", switch = "Tool", swatch = "ToolColor", panel = true },
		{ id = "rig", title = "Rig Type", switch = "RigType", swatch = "RigColor", panel = true },
		{ id = "flags", title = "Flags", switch = "Flags", swatch = "FlagsColor", panel = true },
		{ id = "look", title = "Look Line", switch = "LookLine", swatch = "LookColor", panel = true },
		{ id = "headdot", title = "Head Dot", switch = "HeadDot", swatch = "HeadDotColor", panel = true },
	} },
	{ title = "extras", rows = {
		{ id = "tracers", title = "Tracers", switch = "Tracers", swatch = "TracerColor", panel = true,
			items = { { dropdown = "TracerOrigin", label = "origin", width = 100 }, { color = "TracerColor" } } },
		{ id = "trails", title = "Trails", switch = "Trails", swatch = "TrailColor", panel = true,
			inline = { sl("TrailLength", "Length", 0.1, "%.1fs") } },
		{ id = "hitmarker", title = "Hit Marker", switch = "HitMarker", swatch = "HitColor", panel = true, note = "[any damage]" },
		{ id = "dmgnum", title = "Damage Numbers", switch = "DamageNumbers", swatch = "DamageColor", panel = true },
		{ id = "arrows", title = "Out of View Arrows", switch = "Arrows", swatch = "ArrowColor", panel = true },
		{ id = "hat", title = "China Hat", switch = "ChinaHat", swatch = "HatColor", panel = true },
	} },
}

function Visual1.build(container, ctx)
	local T, mk = ctx.Theme, ctx.Make
	local TweenService = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local RunService = game:GetService("RunService")
	local GuiService = game:GetService("GuiService")
	local CollectionService = game:GetService("CollectionService")
	local TextService = game:GetService("TextService")

	local ROW_H, PANEL_W = 20, 170
	local WHITE = Color3.fromRGB(255, 255, 255)
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local RESIZE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local OPEN = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local CLOSE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local running, conns = true, {}
	local listening = nil    -- the key box that waits for a key
	local dragSlider = nil   -- set while a slider is being dragged
	local panel, drop = nil, nil   -- the open pop-out and the open drop-down list: { outer, inner, anchor, w, id }
	local swatches = {}      -- [color setting] = the little color box on its row

	-- a second copy from an older run is stopped first
	local okEnv, env = pcall(getgenv)
	if not okEnv or type(env) ~= "table" then
		env = nil
	end
	if env and env.Y1_ESP then
		pcall(function()
			env.Y1_ESP:Unload()
		end)
	end
	local api = createEsp(CONFIG, function()
		local h = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
		if h == nil and env then
			h = env.HUB_UI
		end
		return h
	end)
	if env then
		env.Y1_ESP = api
	end

	-- config save / load (main/configsave.lua): restore the saved settings, and let the hub read the current ones
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub) or (env and env.HUB_UI)
	local CFG_ID = "esp"
	local function cfgGet()
		local out = {}
		for key in pairs(CONFIG) do
			local v = api:Get(key)
			if type(v) == "table" and type(v.name) == "string" then
				v = v.name -- a mouse side button
			end
			if v ~= nil then
				out[key] = v
			end
		end
		return out
	end
	if hubRef and type(hubRef.GetPending) == "function" and type(hubRef.Register) == "function" then
		local init = hubRef.GetPending(CFG_ID)
		if type(init) == "table" then
			for key, v in pairs(init) do
				if key ~= "Enabled" then
					pcall(api.Set, api, key, v)
				end
			end
			if init.Enabled ~= nil then
				pcall(api.Set, api, "Enabled", init.Enabled)
			end
		end
		hubRef.Register(CFG_ID, cfgGet)
	else
		hubRef = nil
	end

	if not api:DrawingAvailable() then
		warn("[esp] this executor has no Drawing library, so the ESP can not draw on other players (the self preview still works).")
	end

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
		return mk("UIStroke", { Color = color or T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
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

	local list = mk("ScrollingFrame", {
		Name = "EspList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = T.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, ctx.NoDragTag)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	local screenGui = container:FindFirstAncestorOfClass("ScreenGui") or container

	-- false when the object or a parent up to the gui is hidden (page switched away)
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
		CollectionService:AddTag(blocker, ctx.NoDragTag)
		local outer = mk("CanvasGroup", {
			Name = "Float", BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0, ClipsDescendants = true,
			Size = UDim2.fromOffset(w, 0), GroupTransparency = 1, ZIndex = z, Active = true,
		}, screenGui)
		CollectionService:AddTag(outer, ctx.NoDragTag)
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
	-- the little gradient square: lit = on. onChange(on) is called when it is clicked.
	local function makeSquare(parent, props, startOn, onChange)
		props.AutoButtonColor, props.Text, props.Size = false, "", UDim2.fromOffset(12, 12)
		props.BackgroundColor3, props.BorderSizePixel = T.FACE_BOTTOM, 0
		local box = mk("TextButton", props, parent)
		local line = stroke(box)
		local fill = mk("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0,
			ZIndex = (props.ZIndex or 1) + 1,
		}, box)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		local on = startOn
		local function paint(instant)
			local f, l = on and 0 or 1, on and T.OUTLINE or T.INNER_LINE
			if instant then
				fill.BackgroundTransparency, line.Color = f, l
			else
				tw(fill, FAST, { BackgroundTransparency = f })
				tw(line, FAST, { Color = l })
			end
		end
		paint(true)
		box.MouseEnter:Connect(function()
			if not on then
				tw(line, FAST, { Color = T.OUTLINE })
			end
		end)
		box.MouseLeave:Connect(function()
			paint(false)
		end)
		box.Activated:Connect(function()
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
				Position = UDim2.fromOffset(i, i), Size = UDim2.fromOffset(7 - i * 2, 1), BackgroundColor3 = T.TEXT_IDLE, BorderSizePixel = 0,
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
		props.BackgroundColor3, props.BorderSizePixel = T.FACE_BOTTOM, 0
		local track = mk("Frame", props, parent)
		stroke(track, T.OUTLINE)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		return track, fill
	end

	-- width of a slider name in pixels (so a short name like "Min" leaves more room for the bar)
	local function nameWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

	-- an inline slider row (no pop-out):  name |bar| - value +   Drag the bar, or click - / + (hold to repeat).
	-- When the row is too narrow for the bar next to the name, the bar drops to its own line under it.
	-- labelW = width reserved for the name; the bar starts right after it
	local function addInlineSlider(parent, order, spec, labelW)
		labelW = labelW or 56
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.fromOffset(labelW + 4, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		local valLbl = text(row, "", UDim2.new(1, -56, 0, 0), UDim2.fromOffset(44, ROW_H), Enum.Font.Gotham, 12, T.TEXT_HOVER,
			Enum.TextXAlignment.Center)
		valLbl.Visible = false
		-- the number is a text box: click it, type an amount, press Enter. It is clamped between min and max
		local valBox = mk("TextBox", {
			Text = "", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = valLbl.Position, Size = valLbl.Size, Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		local track, fill = makeSliderTrack(row, {})
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, -5), Size = UDim2.new(1, 0, 0, 18) }, track)

		local function refresh()
			local v = api:Get(spec.key)
			fill.Size = UDim2.new((v - spec.min) / (spec.max - spec.min), 0, 1, 0)
			valLbl.Text = string.format(spec.fmt, v)
			if not valBox:IsFocused() then
				valBox.Text = valLbl.Text
			end
		end
		local function setValue(v)
			v = spec.min + math.floor((v - spec.min) / spec.step + 0.5) * spec.step
			api:Set(spec.key, math.clamp(v, spec.min, spec.max))
			refresh()
		end
		valBox.Focused:Connect(function()
			valBox.Text = string.format("%g", api:Get(spec.key))
			valBox.TextColor3 = T.TEXT_ACTIVE
		end)
		valBox.FocusLost:Connect(function()
			local n = tonumber(string.match(valBox.Text, "-?%d+%.?%d*"))
			valBox.TextColor3 = T.TEXT_HOVER
			if n then
				setValue(math.clamp(n, spec.min, spec.max)) -- never outside min..max
			else
				refresh()
			end
			valBox.Text = string.format(spec.fmt, api:Get(spec.key))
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
				Size = UDim2.fromOffset(12, ROW_H), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.TEXT_IDLE,
			}, row)
			local token = 0
			b.MouseEnter:Connect(function()
				b.TextColor3 = T.TEXT_HOVER
			end)
			b.MouseLeave:Connect(function()
				token = token + 1
				b.TextColor3 = T.TEXT_IDLE
			end)
			b.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					token = token + 1
					local mine = token
					setValue(api:Get(spec.key) + dir * spec.step)
					task.spawn(function()
						task.wait(0.35)
						while running and token == mine do
							setValue(api:Get(spec.key) + dir * spec.step)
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
	end

	-- a box showing the current value of an enum setting, with a caret. Clicking it opens the choices in their OWN
	-- pop-out right under the box (same width, fade + grow animation). Used by the mode row and the option rows.
	local function makeDropdownBox(row, key, width)
		local box = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(width or 100, 20),
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0, ZIndex = 3,
		}, row)
		stroke(box, Color3.fromRGB(33, 33, 39)) -- faint outline
		local valLbl = text(box, string.lower(tostring(api:Get(key))), UDim2.fromOffset(8, 0), UDim2.new(1, -20, 1, 0), Enum.Font.Gotham, 12, T.TEXT_HOVER)
		valLbl.ZIndex = 4
		local setCaret = makeCaret(box)
		setCaret(false, T.TEXT_IDLE)
		local click = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, box)

		click.Activated:Connect(function()
			if drop and drop.anchor == box then
				closeDrop()
				return
			end
			closeDrop()
			local f = newFloat(box, box.AbsoluteSize.X, 90, 3, 0)
			f.onClose = function()
				setCaret(false, T.TEXT_IDLE)
			end
			drop = f
			setCaret(true, T.TEXT_HOVER)
			for i, opt in ipairs(ENUMS[key]) do
				local chosen = api:Get(key) == opt
				local b = mk("TextButton", {
					LayoutOrder = i, Text = string.lower(opt), AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 20),
					BackgroundColor3 = WHITE, BackgroundTransparency = chosen and 0.85 or 1, BorderSizePixel = 0,
					Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = chosen and T.TEXT_ACTIVE or T.TEXT_IDLE,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, f.inner)
				mk("UIPadding", { PaddingLeft = UDim.new(0, 5) }, b)
				b.MouseEnter:Connect(function()
					tw(b, FAST, { BackgroundTransparency = 0.85 })
					if not chosen then
						b.TextColor3 = T.TEXT_HOVER
					end
				end)
				b.MouseLeave:Connect(function()
					tw(b, FAST, { BackgroundTransparency = chosen and 0.85 or 1 })
					if not chosen then
						b.TextColor3 = T.TEXT_IDLE
					end
				end)
				b.Activated:Connect(function()
					api:Set(key, opt)
					valLbl.Text = string.lower(opt)
					closeDrop()
				end)
			end
			showFloat(f)
		end)
		return box
	end

	-- a pop-out row: a name on the left, a drop-down box on the right
	local function addDropdownRow(parent, order, key, label, width)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, label, UDim2.fromOffset(0, 0), UDim2.new(1, -((width or 100) + 6), 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		makeDropdownBox(row, key, width or 100)
	end

	-- the little color boxes on the rows repaint when their color changes
	local function refreshSwatches()
		for key, sw in pairs(swatches) do
			sw.BackgroundColor3 = api:Get(key)
		end
	end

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

	-- A color picker: a saturation / brightness square with a hue bar down its right side, a hex box, and a
	-- transparency slider under the hex. colorKey = the Color3 setting, alphaKey = its transparency setting
	-- (0 = solid, 100 = invisible). Drag in the square / on the bar, or type a hex.
	local function addColorPicker(parent, order, colorKey, alphaKey, alphaLabel)
		local SQ_H, BAR_W = 96, 14
		local h, s, v = api:Get(colorKey):ToHSV()

		local holder = mk("Frame", {
			LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		}, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, holder)

		local area = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, SQ_H), BackgroundTransparency = 1 }, holder)

		-- saturation (left to right) and brightness (top to bottom) of the current hue
		local sv = mk("Frame", { Size = UDim2.new(1, -(BAR_W + 6), 1, 0), BackgroundColor3 = Color3.fromHSV(h, 1, 1), BorderSizePixel = 0 }, area)
		stroke(sv, T.OUTLINE)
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

		-- the hue bar
		local hue = mk("Frame", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, BAR_W, 1, 0),
			BackgroundColor3 = WHITE, BorderSizePixel = 0,
		}, area)
		stroke(hue, T.OUTLINE)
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

		-- the hex box
		local hexRow = mk("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, holder)
		local hexBack = mk("Frame", { Size = UDim2.new(1, -34, 1, 0), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0 }, hexRow)
		stroke(hexBack, Color3.fromRGB(33, 33, 39))
		local hexBox = mk("TextBox", {
			Text = "", PlaceholderText = "#RRGGBB", ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
			Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -10, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
		}, hexBack)
		text(hexRow, "hex", UDim2.new(1, -30, 0, 0), UDim2.fromOffset(30, 20), Enum.Font.Gotham, 12, T.TEXT_IDLE, Enum.TextXAlignment.Right)

		-- moves the markers and colors the square to match h, s, v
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
			api:Set(colorKey, Color3.fromHSV(h, s, v))
			refreshSwatches()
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
			hexBox.TextColor3 = T.TEXT_ACTIVE
		end)
		hexBox.FocusLost:Connect(function()
			hexBox.TextColor3 = T.TEXT_HOVER
			local c = parseHex(hexBox.Text)
			if c then
				h, s, v = c:ToHSV()
				apply()
			end
			hexBox.Text = hexOf(Color3.fromHSV(h, s, v))
		end)

		-- transparency, under the hex (only for colors that have one)
		if alphaKey then
			addInlineSlider(holder, 3, sl(alphaKey, alphaLabel or "Transparency", 1, "%d"), nameWidth(alphaLabel or "Transparency"))
		end

		place()
	end

	-- builds the content of one row's pop-out from row.items (default: the color of its swatch):
	--   { dropdown = <enum setting>, label = <name> }      a drop-down
	--   { color = <color setting>, alpha = <number setting>, alphaLabel = <name> }   a color picker (alpha optional)
	local function fillPanel(inner, row)
		local items = row.items or { { color = row.swatch } }
		for i = 1, #items do
			local item = items[i]
			if item.dropdown then
				addDropdownRow(inner, i, item.dropdown, item.label or "", item.width)
			elseif item.color then
				addColorPicker(inner, i, item.color, item.alpha, item.alphaLabel)
			end
		end
	end

	local function toggleRowPanel(anchor, row)
		if panel and panel.id == row.id then
			closePanel()
			return
		end
		closePanel()
		local f = newFloat(anchor, PANEL_W, 80, 8, 8)
		f.id = row.id
		panel = f
		fillPanel(f.inner, row)
		showFloat(f)
	end

	---------------------------------------------------------------------
	-- key box: "[None]" until set, narrows to "[...]" while you pick a key, then smoothly widens to fit whatever
	-- it ends up showing. Click it, then press a key (Escape / Backspace clears it). Mouse 2, Mouse 3 and the
	-- side buttons Mouse4 / Mouse5 work too (the side buttons need iskeypressed on the executor, see the top).
	---------------------------------------------------------------------
	local function keyText()
		local k = api:Get("Key")
		if k == nil or k == Enum.KeyCode.Unknown then
			return "[None]"
		end
		if type(k) == "table" then
			return "[" .. k.name .. "]" -- a mouse side button: [Mouse4] / [Mouse5]
		end
		if k.EnumType == Enum.KeyCode then
			return "[" .. (KEY_SHORT[k.Name] or k.Name) .. "]"
		end
		return "[" .. string.gsub(k.Name, "Button", "") .. "]"
	end

	local function keyColor()
		return api:Get("Key") == Enum.KeyCode.Unknown and T.TEXT_IDLE or T.TEXT_HOVER
	end

	local function keyWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.max(30, math.ceil((ok and size.X or (#str * 7)) + 10))
	end

	local function fitKey(btn, str)
		btn.Text = str
		tw(btn, FAST, { Size = UDim2.fromOffset(keyWidth(str), ROW_H) })
	end

	-- the picked key (or side button) is set and the key box shows it
	local function finishListen(value)
		local btn = listening
		if not btn then
			return
		end
		listening = nil
		api:Set("Key", value)
		btn.TextColor3 = keyColor()
		fitKey(btn, keyText())
	end

	conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
		if not running or not listening then
			return
		end
		local t, value = input.UserInputType, nil
		if t == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				value = Enum.KeyCode.Unknown
			elseif input.KeyCode ~= Enum.KeyCode.Unknown then
				value = input.KeyCode
			else
				return
			end
		elseif t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.MouseButton3 then
			value = t
		else
			return
		end
		finishListen(value)
	end)

	-- While the key box waits for a key, the side buttons are watched every frame (they never arrive as input
	-- events). Whatever is already held when the box starts waiting does not count: only a new press does.
	local sideHeld, watching = {}, nil
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if not running then
			return
		end
		if not listening then
			watching = nil
			return
		end
		if not api:SideButtonsAvailable() then
			return
		end
		if watching ~= listening then
			watching = listening
			for i = 1, #SIDE do
				sideHeld[i] = api:ReadSide(SIDE[i]) == true
			end
			return
		end
		for i = 1, #SIDE do
			local down = api:ReadSide(SIDE[i]) == true
			if down and not sideHeld[i] then
				finishListen(SIDE[i])
				return
			end
			sideHeld[i] = down
		end
	end)

	---------------------------------------------------------------------
	-- rows
	---------------------------------------------------------------------
	local function buildRow(parent, order, row)
		local r = mk("Frame", { Name = row.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, parent)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, r)
		local labelX = row.switch and 20 or 0
		local nameLbl = text(r, row.title, UDim2.fromOffset(labelX, 0), UDim2.new(1, -labelX - 70, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		nameLbl.ZIndex = 2

		if row.dropdown then
			local dw = row.dropW or 160
			nameLbl.Size = UDim2.new(1, -(dw + 10), 1, 0)
			makeDropdownBox(r, row.dropdown, dw)
		end

		if row.note then
			-- small light note right next to the name
			local nl = text(r, row.note, UDim2.fromOffset(labelX + nameWidth(row.title) + 6, 0), UDim2.fromOffset(110, ROW_H),
				Enum.Font.Gotham, 10, Color3.fromRGB(85, 85, 94))
			nl.ZIndex = 2
		end

		local anchor = r   -- the key box replaces this below
		local on = row.switch and api:Get(row.switch) and true or false
		local function openThis()
			if row.panel then
				toggleRowPanel(anchor, row)
			end
		end
		hit.MouseButton2Click:Connect(openThis)
		if not row.switch and row.panel then
			hit.MouseButton1Click:Connect(openThis)
		end

		if row.switch then
			if on then
				nameLbl.TextColor3 = T.TEXT_ACTIVE
			end
			local box = makeSquare(r, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 2 }, on,
				function(v)
					on = v
					api:Set(row.switch, v)
					tw(nameLbl, FAST, { TextColor3 = v and T.TEXT_ACTIVE or T.TEXT_IDLE })
				end)
			box.MouseButton2Click:Connect(openThis)
		end

		if row.swatch then
			-- the current color, in a box a little wider than the squares; click it for the color picker pop-out
			local sw = mk("TextButton", {
				Name = "Swatch", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(18, 12), BackgroundColor3 = api:Get(row.swatch),
				BorderSizePixel = 0, ZIndex = 2,
			}, r)
			local swLine = stroke(sw)
			sw.MouseEnter:Connect(function()
				tw(swLine, FAST, { Color = T.OUTLINE })
			end)
			sw.MouseLeave:Connect(function()
				tw(swLine, FAST, { Color = T.INNER_LINE })
			end)
			sw.Activated:Connect(openThis)
			swatches[row.swatch] = sw
			anchor = sw
		end

		if row.key then
			local k = mk("TextButton", {
				AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(keyWidth(keyText()), ROW_H), BackgroundTransparency = 1, Font = Enum.Font.Gotham,
				TextSize = 12, Text = keyText(), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, TextColor3 = keyColor(),
			}, r)
			k.MouseEnter:Connect(function()
				if listening ~= k then
					k.TextColor3 = T.TEXT_ACTIVE
				end
			end)
			k.MouseLeave:Connect(function()
				if listening ~= k then
					k.TextColor3 = keyColor()
				end
			end)
			k.Activated:Connect(function()
				local wasMe = listening == k
				if listening then
					fitKey(listening, keyText())
					listening = nil
				end
				if wasMe then
					return
				end
				listening = k
				k.TextColor3 = T.TEXT_ACTIVE
				fitKey(k, "[...]")
			end)
			k.MouseButton2Click:Connect(openThis)
			anchor = k
		end

		hit.MouseEnter:Connect(function()
			if not on then
				tw(nameLbl, FAST, { TextColor3 = T.TEXT_HOVER })
			end
		end)
		hit.MouseLeave:Connect(function()
			tw(nameLbl, FAST, { TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE })
		end)
	end

	for si, sec in ipairs(SECTIONS) do
		-- ONE divider between two sections (none above the first); combat.lua already draws the background behind the page
		if si > 1 then
			mk("Frame", {
				Name = "Divider" .. si, LayoutOrder = si * 2 - 1, Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = T.INNER_LINE, BorderSizePixel = 0,
			}, list)
		end
		local box = mk("Frame", {
			Name = sec.title, LayoutOrder = si * 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1, BorderSizePixel = 0,
		}, list)
		mk("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, box)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, box)
		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, box)
		text(head, sec.title, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 12, T.TEXT_ACTIVE)
		local n = 1
		for _, row in ipairs(sec.rows) do
			n = n + 1
			buildRow(box, n, row)
			-- the sliders of one row share the width of their longest name, so their bars line up
			local labelW = 0
			for _, spec in ipairs(row.inline or {}) do
				labelW = math.max(labelW, nameWidth(spec.name))
			end
			for _, spec in ipairs(row.inline or {}) do
				n = n + 1
				addInlineSlider(box, n, spec, labelW)
			end
		end
	end

	---------------------------------------------------------------------
	-- PREVIEW: every option that is turned on is also drawn on your self player model (the pop-out made by
	-- selfplayermodel.lua), so you can see it without hiding the ui and without another player.
	-- It uses normal gui objects in an overlay on top of the model's ViewportFrame (no Drawing library needed),
	-- and ignores the master ESP switch / key / mode: a row that is on shows up right away.
	---------------------------------------------------------------------
	local pvPlayers = game:GetService("Players")
	local pvBlack = Color3.new(0, 0, 0)
	local pvOv = nil
	local pvPool = { line = {}, rect = {}, text = {}, dot = {} }
	local pvUsed = { line = 0, rect = 0, text = 0, dot = 0 }

	local function pvNext(kind, make)
		pvUsed[kind] = pvUsed[kind] + 1
		local o = pvPool[kind][pvUsed[kind]]
		if not o or not o.Parent then
			o = make()
			pvPool[kind][pvUsed[kind]] = o
		end
		o.Visible = true
		return o
	end

	local function pvLine(a, b, color, thick, z, tr)
		local f = pvNext("line", function()
			return mk("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Active = false }, pvOv)
		end)
		local d = b - a
		f.ZIndex = z
		f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
		f.Size = UDim2.fromOffset(d.Magnitude + thick - 1, thick)
		f.Rotation = math.deg(math.atan2(d.Y, d.X))
		f.BackgroundColor3, f.BackgroundTransparency = color, tr or 0
	end

	local function pvRect(x, y, w, h, color, transp, z)
		local f = pvNext("rect", function()
			return mk("Frame", { BorderSizePixel = 0, Active = false }, pvOv)
		end)
		f.ZIndex = z
		f.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
		f.Size = UDim2.fromOffset(math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5)))
		f.BackgroundColor3, f.BackgroundTransparency = color, transp
	end

	-- align: "l" (x = left edge), "c" (x = middle), "r" (x = right edge)
	local function pvText(str, x, y, color, align, alpha)
		local t = pvNext("text", function()
			return mk("TextLabel", {
				BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12,
				TextStrokeTransparency = 0, TextStrokeColor3 = pvBlack, Size = UDim2.fromOffset(200, 14), ZIndex = 9, Active = false,
			}, pvOv)
		end)
		t.Text, t.TextColor3 = str, color
		local ca = env and env.Y1_ESPCOLORS
		local fid = (type(ca) == "table" and type(ca.FontId) == "function") and ca:FontId() or 2
		t.Font = ({ [0] = Enum.Font.Gotham, [1] = Enum.Font.SourceSans, [2] = Enum.Font.RobotoMono, [3] = Enum.Font.Code })[fid] or Enum.Font.Gotham
		t.TextTransparency, t.TextStrokeTransparency = 1 - (alpha or 1), 1 - (alpha or 1)
		t.AnchorPoint = Vector2.new(align == "c" and 0.5 or (align == "r" and 1 or 0), 0)
		t.TextXAlignment = align == "c" and Enum.TextXAlignment.Center or (align == "r" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left)
		t.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	end

	-- a filled round dot with a black outline (the head dot)
	local function pvDot(x, y, r, color, z)
		local f = pvNext("dot", function()
			local d = mk("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Active = false }, pvOv)
			mk("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
			mk("UIStroke", { Color = pvBlack, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, d)
			return d
		end)
		f.ZIndex = z
		f.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
		f.Size = UDim2.fromOffset(math.floor(r * 2 + 0.5), math.floor(r * 2 + 0.5))
		f.BackgroundColor3, f.BackgroundTransparency = color, 0
	end

	-- world point -> pixel inside the preview box (nil when it is behind the preview camera)
	local function pvProj(cam, W, H, pos)
		local rel = cam.CFrame:PointToObjectSpace(pos)
		local z = -rel.Z
		if z <= 0.05 then
			return nil
		end
		local f = 1 / math.tan(math.rad(cam.FieldOfView) / 2)
		return Vector2.new((rel.X * f / z / (W / H) * 0.5 + 0.5) * W, (0.5 - rel.Y * f / z * 0.5) * H)
	end

	local function pvWorldLine(cam, W, H, a, b, color, z)
		local sa, sb = pvProj(cam, W, H, a), pvProj(cam, W, H, b)
		if sa and sb then
			pvLine(sa, sb, color, 1, z or 8)
		end
	end

	-- the pixel rectangle around the whole preview body (arms, legs), like bodyBox in the engine
	local function pvBodyBox(model, cam, W, H)
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") then
				local cf, hs = p.CFrame, p.Size * 0.5
				for ix = -1, 1, 2 do
					for iy = -1, 1, 2 do
						for iz = -1, 1, 2 do
							local v = pvProj(cam, W, H, cf * Vector3.new(hs.X * ix, hs.Y * iy, hs.Z * iz))
							if v then
								if v.X < minX then minX = v.X end
								if v.X > maxX then maxX = v.X end
								if v.Y < minY then minY = v.Y end
								if v.Y > maxY then maxY = v.Y end
							end
						end
					end
				end
			end
		end
		if minX == math.huge then
			return nil
		end
		return minX, minY, maxX, maxY
	end

	local function pvDraw(model, cam, W, H, at)
		local hum = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart")
		if not hum or not root then
			return
		end
		local isR15 = hum.RigType == Enum.HumanoidRigType.R15
		local head = model:FindFirstChild("Head")
		local rp = root.Position
		local topY = (head and (head.Position.Y + head.Size.Y * 0.5) or (rp.Y + 2.5)) + 0.1
		local botY = isR15 and (rp.Y - hum.HipHeight - root.Size.Y * 0.5) or (rp.Y - 3)
		local top = pvProj(cam, W, H, Vector3.new(rp.X, topY, rp.Z))
		local bot = pvProj(cam, W, H, Vector3.new(rp.X, botY, rp.Z))
		if not top or not bot then
			return
		end
		local h = bot.Y - top.Y
		if h < 3 then
			return
		end
		local w = h * 0.58
		local cx = (top.X + bot.X) * 0.5
		local x1, y1, x2, y2 = cx - w * 0.5, top.Y, cx + w * 0.5, bot.Y
		local pxPerStud = h / math.max(topY - botY, 1)
		local fx1, fy1, fx2, fy2 = pvBodyBox(model, cam, W, H)
		if fx1 then
			x1, y1, x2, y2 = fx1 - 1, fy1 - 1, fx2 + 1, fy2 + 1
			w, h, cx = x2 - x1, y2 - y1, (x1 + x2) * 0.5
		end
		local g = function(k)
			return api:Get(k)
		end
		local me = pvPlayers.LocalPlayer
		local clock = os.clock()

		-- the preview always counts as "visible" (visible color) and uses your own team color
		local function pc(base)
			if g("VisibleCheck") then
				return g("VisibleColor")
			end
			if g("TeamColor") and me.Team ~= nil then
				return me.TeamColor.Color
			end
			return base
		end

		-- your own health / tool / movement, so the numbers are real
		local lc = me.Character
		local lh = lc and lc:FindFirstChildOfClass("Humanoid")
		local lr = lc and lc:FindFirstChild("HumanoidRootPart")
		local maxHp = (lh and lh.MaxHealth > 0) and lh.MaxHealth or 100
		local hp = (lh and lh.Health > 0) and lh.Health or maxHp
		local frac = math.clamp(hp / maxHp, 0, 1)

		-- trails: a demo trail running away behind the model (the model faces -Z, so behind it is +Z)
		if g("Trails") then
			local N = 16
			local prev = nil
			for i = 0, N do
				local p = pvProj(cam, W, H, Vector3.new(rp.X + math.sin(i * 0.5) * 0.7, botY + 0.05, rp.Z + i * 0.9))
				if p and prev then
					pvLine(prev, p, g("TrailColor"), 2, 6, (i - 1) / N)
				end
				prev = p
			end
		end

		-- box / corner box / fill (plain or gradient)
		if g("Box") then
			if g("Fill") then
				if g("FillGradient") then
					local STEPS = math.clamp(math.floor(h / 3), 6, 40)
					local prev = math.floor(y1 + 0.5)
					for i = 1, STEPS do
						local nextY = (i == STEPS) and math.floor(y2 + 0.5) or math.floor(y1 + h * i / STEPS + 0.5)
						if nextY > prev then
							pvRect(x1, prev, w, nextY - prev, lerpColor(g("FillColor"), g("FillColor2"), (i - 0.5) / STEPS), g("FillTransparency") / 100, 6)
						end
						prev = nextY
					end
				else
					pvRect(x1, y1, w, h, g("FillColor"), g("FillTransparency") / 100, 6)
				end
			end
			local segs
			if g("CornerBox") then
				local L = math.max(4, math.min(w, h) * 0.28)
				segs = {
					{ x1, y1, x1 + L, y1 }, { x1, y1, x1, y1 + L }, { x2, y1, x2 - L, y1 }, { x2, y1, x2, y1 + L },
					{ x1, y2, x1 + L, y2 }, { x1, y2, x1, y2 - L }, { x2, y2, x2 - L, y2 }, { x2, y2, x2, y2 - L },
				}
			else
				segs = { { x1, y1, x2, y1 }, { x2, y1, x2, y2 }, { x2, y2, x1, y2 }, { x1, y2, x1, y1 } }
			end
			for i = 1, #segs do
				local s = segs[i]
				pvLine(Vector2.new(s[1], s[2]), Vector2.new(s[3], s[4]), pvBlack, 3, 7)
			end
			for i = 1, #segs do
				local s = segs[i]
				pvLine(Vector2.new(s[1], s[2]), Vector2.new(s[3], s[4]), pc(g("BoxColor")), 1, 8)
			end
		end

		-- health bar
		local bx, bw = x1 - 6, 3
		if g("HealthBar") then
			pvRect(bx - 1, y1 - 1, bw + 2, h + 2, pvBlack, 0.35, 6)
			if g("HealthGradient") then
				local STEPS = 10
				for i = 1, STEPS do
					local lo, hi = (i - 1) / STEPS, math.min(i / STEPS, frac)
					if hi > lo then
						pvRect(bx, y2 - h * hi, bw, h * (hi - lo) + 0.6, lerpColor(g("HealthLowColor"), g("HealthBarColor"), (i - 0.5) / STEPS), 0, 7)
					end
				end
			elseif frac > 0 then
				pvRect(bx, y2 - h * frac, bw, h * frac, g("HealthBarColor"), 0, 7)
			end
		end

		-- the line above the box: name, health text, distance (when Tool is on)
		local hpStr = "[" .. math.floor(hp + 0.5) .. "]"
		local distStr = g("DistanceUnit") == "Meters" and "[8 m]" or "[30 studs]"
		local items = {}
		if g("Name") then
			items[#items + 1] = { g("NameType") == "Username" and me.Name or me.DisplayName, pc(g("NameColor")) }
		end
		if g("HealthText") and g("HealthTextPos") == "Name" then
			items[#items + 1] = { hpStr, g("HealthTextColor") }
		end
		if g("Distance") and g("Tool") then
			items[#items + 1] = { distStr, g("DistanceColor") }
		end
		if #items > 0 then
			local widths, total = {}, 0
			for i = 1, #items do
				widths[i] = nameWidth(items[i][1])
				total = total + widths[i] + (i > 1 and 5 or 0)
			end
			local x = cx - total * 0.5
			for i = 1, #items do
				pvText(items[i][1], x, y1 - 17, items[i][2], "l")
				x = x + widths[i] + 5
			end
		end

		-- health text next to the bar
		if g("HealthText") and g("HealthTextPos") == "Health Bar" then
			pvText(hpStr, bx - 3, math.clamp(y2 - h * frac - 6, y1 - 2, y2 - 12), g("HealthTextColor"), "r")
		end

		-- under the box: tool, distance (when Tool is off)
		local under = y2 + 2
		if g("Tool") then
			local tool = lc and lc:FindFirstChildOfClass("Tool")
			pvText(tool and tool.Name or "Tool", cx, under, g("ToolColor"), "c")
			under = under + 13
		end
		if g("Distance") and not g("Tool") then
			pvText(distStr, cx, under, g("DistanceColor"), "c")
		end

		-- right of the box: rig type, flags (fighting / healing are always shown here so you can see their color)
		local ry = y1
		if g("RigType") then
			pvText(isR15 and "R15" or "R6", x2 + 5, ry, g("RigColor"), "l")
			ry = ry + 13
		end
		if g("Flags") then
			local state = "idle"
			if lr and lh then
				local vel = lr.AssemblyLinearVelocity
				local hs = lh:GetState()
				if hs == Enum.HumanoidStateType.Jumping or hs == Enum.HumanoidStateType.Freefall or math.abs(vel.Y) > 6 then
					state = "jumping"
				elseif math.sqrt(vel.X * vel.X + vel.Z * vel.Z) > 1.5 then
					state = "moving"
				end
			end
			local flagList = { state, "fighting", "healing" }
			for i = 1, #flagList do
				pvText(flagList[i], x2 + 5, ry, g("FlagsColor"), "l")
				ry = ry + 13
			end
		end

		-- skeleton
		if g("Skeleton") then
			local color = pc(g("SkeletonColor"))
			if isR15 then
				for i = 1, #R15_BONES do
					local a, b = model:FindFirstChild(R15_BONES[i][1]), model:FindFirstChild(R15_BONES[i][2])
					if a and b then
						pvWorldLine(cam, W, H, a.Position, b.Position, color)
					end
				end
			else
				local torso = model:FindFirstChild("Torso")
				if head and torso then
					local neck, pelvis = torso.CFrame * Vector3.new(0, 1, 0), torso.CFrame * Vector3.new(0, -1, 0)
					pvWorldLine(cam, W, H, head.Position, neck, color)
					pvWorldLine(cam, W, H, neck, pelvis, color)
					local limbs = { { "Left Arm", neck }, { "Right Arm", neck }, { "Left Leg", pelvis }, { "Right Leg", pelvis } }
					for i = 1, #limbs do
						local p = model:FindFirstChild(limbs[i][1])
						if p then
							local t2, b2 = p.CFrame * Vector3.new(0, 1, 0), p.CFrame * Vector3.new(0, -1, 0)
							pvWorldLine(cam, W, H, limbs[i][2], t2, color)
							pvWorldLine(cam, W, H, t2, b2, color)
						end
					end
				end
			end
		end

		-- tracer, from the chosen origin (Mouse = where your mouse is, inside the preview)
		if g("Tracers") then
			local from
			local origin = g("TracerOrigin")
			if origin == "Top" then
				from = Vector2.new(W * 0.5, 0)
			elseif origin == "Center" then
				from = Vector2.new(W * 0.5, H * 0.5)
			elseif origin == "Mouse" then
				local m = UIS:GetMouseLocation() - GuiService:GetGuiInset() - at
				from = Vector2.new(math.clamp(m.X, 0, W), math.clamp(m.Y, 0, H))
			else
				from = Vector2.new(W * 0.5, H)
			end
			pvLine(from, Vector2.new(cx, y2), pc(g("TracerColor")), 1, 8)
		end

		-- look direction
		if g("LookLine") and head then
			local sa = pvProj(cam, W, H, head.Position)
			local sb = pvProj(cam, W, H, head.Position + head.CFrame.LookVector * 8)
			if sa and sb then
				pvLine(sa, sb, pvBlack, 3, 7)
				pvLine(sa, sb, g("LookColor"), 1, 8)
			end
		end

		-- head dot
		if g("HeadDot") and head then
			local sh = pvProj(cam, W, H, head.Position)
			if sh then
				local scale = pxPerStud
				pvDot(sh.X, sh.Y, math.max(2, head.Size.Y * 0.45 * scale), g("HeadDotColor"), 8)
			end
		end

		-- china hat
		if g("ChinaHat") and head then
			local hpos = head.Position
			local base = Vector3.new(hpos.X, hpos.Y + head.Size.Y * 0.5 - 0.05, hpos.Z)
			local apex = pvProj(cam, W, H, base + Vector3.new(0, 0.8, 0))
			if apex then
				local SIDES, ring = 14, {}
				for i = 0, SIDES do
					local a = i / SIDES * math.pi * 2
					ring[i] = pvProj(cam, W, H, base + Vector3.new(math.cos(a) * 1.2, 0, math.sin(a) * 1.2))
				end
				for i = 0, SIDES - 1 do
					if ring[i] and ring[i + 1] then
						pvLine(apex, ring[i], g("HatColor"), 1, 8)
						pvLine(ring[i], ring[i + 1], g("HatColor"), 1, 8)
					end
				end
			end
		end

		-- out of view arrow: a demo arrow at the top of the preview (a real one points at an off screen player)
		if g("Arrows") then
			local tip, size = Vector2.new(W * 0.5, 12), 15
			local back = tip + Vector2.new(0, size)
			local b, c = back + Vector2.new(size * 0.55, 0), back - Vector2.new(size * 0.55, 0)
			pvLine(tip, b, pvBlack, 4, 7)
			pvLine(b, c, pvBlack, 4, 7)
			pvLine(c, tip, pvBlack, 4, 7)
			pvLine(tip, b, g("ArrowColor"), 2, 8)
			pvLine(b, c, g("ArrowColor"), 2, 8)
			pvLine(c, tip, g("ArrowColor"), 2, 8)
		end

		-- demo hit: every 2.4 seconds the preview "takes 25 damage" so the damage number and the hit marker play
		local t = clock % 2.4
		if g("DamageNumbers") and t < 1 then
			pvText("-25", cx, y1 - 34 - t * 30, g("DamageColor"), "c", 1 - t)
		end
		if g("HitMarker") and t < 0.35 then
			local a = t / 0.35 -- 0 = solid .. 1 = gone
			local mx, my = W * 0.5, H * 0.5
			local dirs = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
			for i = 1, #dirs do
				local d = dirs[i]
				local pa, pb = Vector2.new(mx + d[1] * 4, my + d[2] * 4), Vector2.new(mx + d[1] * 10, my + d[2] * 10)
				pvLine(pa, pb, pvBlack, 3, 9, a)
				pvLine(pa, pb, g("HitColor"), 1, 10, a)
			end
		end
	end

	local function pvStep()
		local sm = env and env.Y1_SELFMODEL
		local vp = sm and sm.Viewport
		if not vp or not vp.Parent then
			return
		end
		if not sm.Overlay or not sm.Overlay.Parent then
			sm.Overlay = mk("Frame", {
				Name = "EspOverlay", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
				ZIndex = 6, Active = false, ClipsDescendants = true,
			}, vp.Parent)
		end
		pvOv = sm.Overlay
		pvUsed.line, pvUsed.rect, pvUsed.text, pvUsed.dot = 0, 0, 0, 0
		local model, cam, sz = sm.GetModel and sm.GetModel(), sm.Camera, vp.AbsoluteSize
		if model and model.Parent and cam and sz.X > 0 and sz.Y > 0 and isShown(vp) then
			pcall(pvDraw, model, cam, sz.X, sz.Y, vp.AbsolutePosition)
		end
		for kind, items in pairs(pvPool) do
			for i = pvUsed[kind] + 1, #items do
				items[i].Visible = false
			end
		end
	end

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if running then
			pvStep()
		end
	end)

	local function pvCleanup()
		local sm = env and env.Y1_SELFMODEL
		if sm and sm.Overlay then
			pcall(function()
				sm.Overlay:Destroy()
			end)
			sm.Overlay = nil
		end
	end

	local function unload()
		if not running then
			return
		end
		running = false
		closePanel()
		pvCleanup()
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
		pcall(function()
			api:Unload()
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		if env and env.Y1_ESP == api then
			env.Y1_ESP = nil
		end
		if list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Visual1
