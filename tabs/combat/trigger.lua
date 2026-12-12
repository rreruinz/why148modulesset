-- trigger.lua  (tabs/combat page, built by combat.lua inside the Hub)
-- ASCII only, conservative syntax (no += and no continue).
--
-- The engine (createTriggerbot) is unchanged. The UI is a single scrolling list of compact rows built
-- with the Hub's own theme (ctx.Theme: PANEL_BG, OUTLINE, INNER_LINE, TEXT_ACTIVE/IDLE/HOVER, FACE_TOP/BOTTOM),
-- so it looks like the rest of the Hub instead of carrying its own colors and panel chrome.
--
-- Every row is:  name ........ [key] [mode v] [switch]     (key / mode only on rows that have them)
-- and, right under it when it has any: a line of drop-downs and sliders.
--
-- Build signature (what the Hub calls): Trigger.build(page, ctx) -> { Api = triggerbot, Unload = fn }
-- ctx (from the Hub): Make, Theme, Load, Width, Height, NoDragTag

local CONFIG = {
	Enabled = false,
	Key = Enum.KeyCode.T,
	Mode = "Toggle",
	HitPart = "Any",
	FireMethod = "Tool Activate",
	RequireTool = false,
	MinDist = 0,
	MaxDist = 1000,
	TeamCheck = true,
	ForceFieldCheck = true,
	HealthCheck = false,
	MinHealth = 20,
	KnockedCheck = false,
	DelayMs = 0,
	RandomDelay = false,
	RandMin = 10,
	RandMax = 60,
	ReleaseMs = 15,
	CooldownMs = 0,
	GraceMs = 50,
	HitboxPx = 6,
	LeadMs = 40,
	AutoLead = false,
	MaxLeadStuds = 10,
	Rings = 2,
	RingRays = 8,
	LosRays = 7,
	MaxCandidates = 6,
	CrosshairMode = "Auto",
}

local RANGES = {
	MinDist = { 0, 5000 }, MaxDist = { 0, 5000 }, MinHealth = { 0, 100 },
	DelayMs = { 0, 1000 }, RandMin = { 0, 1000 }, RandMax = { 0, 1000 },
	ReleaseMs = { 0, 2000 }, CooldownMs = { 0, 5000 }, GraceMs = { 0, 1000 },
	HitboxPx = { 0, 60 }, LeadMs = { 0, 500 }, MaxLeadStuds = { 0, 60 },
	Rings = { 0, 5 }, RingRays = { 4, 16 }, LosRays = { 1, 8 }, MaxCandidates = { 1, 16 },
}

local ENUMS = {
	Mode = { "Hold", "Toggle", "Always" },
	HitPart = { "Any", "Head", "Body" },
	FireMethod = { "Tool Activate", "Mouse Click" },
	CrosshairMode = { "Auto", "Cursor", "Center" },
}

local BOOLS = {
	Enabled = true, RequireTool = true, TeamCheck = true, ForceFieldCheck = true,
	HealthCheck = true, KnockedCheck = true, RandomDelay = true, AutoLead = true,
}

local function slab(o, d, h, tmin, tmax)
	if math.abs(d) < 1e-9 then
		if o < -h or o > h then
			return false, tmin, tmax
		end
		return true, tmin, tmax
	end
	local t1 = (-h - o) / d
	local t2 = (h - o) / d
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	if t1 > tmin then
		tmin = t1
	end
	if t2 < tmax then
		tmax = t2
	end
	return tmin <= tmax, tmin, tmax
end

local function rayBox(origin, dir, cf, half)
	local lo = cf:PointToObjectSpace(origin)
	local ld = cf:VectorToObjectSpace(dir)
	local ok, t0, t1 = slab(lo.X, ld.X, half.X, 0, math.huge)
	if not ok then
		return nil
	end
	ok, t0, t1 = slab(lo.Y, ld.Y, half.Y, t0, t1)
	if not ok then
		return nil
	end
	ok, t0, t1 = slab(lo.Z, ld.Z, half.Z, t0, t1)
	if not ok then
		return nil
	end
	return t0
end

---------------------------------------------------------------------
-- THE ENGINE (unchanged)
---------------------------------------------------------------------
local function createTriggerbot(userOpts)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local player = Players.LocalPlayer

	local STEP_NAME = string.format("Y1TriggerStep_%d_%d", math.floor(os.clock() * 1000), math.random(1, 1000000))

	local S = {}
	for k, v in pairs(CONFIG) do
		S[k] = v
	end

	local running = true
	local armed = false
	local firing = false
	local firingTool = nil
	local firingMethod = "Tool"
	local mouseVia = "exec"
	local mouseIgnoreUntil = 0
	local waitStart = nil
	local fireStart = 0
	local lastShot = -1000
	local lastHit = -1000
	local curDelay = 0
	local conns = {}
	local stateCbs = {}
	local lastNote = ""

	local det = { hit = false, stage = nil, rays = 0, candidates = 0 }

	local function notify()
		local key = tostring(S.Enabled) .. tostring(armed) .. tostring(firing)
		if key == lastNote then
			return
		end
		lastNote = key
		for i = 1, #stateCbs do
			pcall(stateCbs[i], S.Enabled, armed, firing)
		end
	end

	local mousePress = nil
	local mouseRelease = nil
	do
		local okP, fnP = pcall(function()
			return mouse1press
		end)
		local okR, fnR = pcall(function()
			return mouse1release
		end)
		if okP and type(fnP) == "function" then
			mousePress = fnP
		end
		if okR and type(fnR) == "function" then
			mouseRelease = fnR
		end
	end

	local vim = nil
	pcall(function()
		vim = game:GetService("VirtualInputManager")
	end)

	local function holdingTool()
		local char = player.Character
		if not char then
			return nil
		end
		return char:FindFirstChildOfClass("Tool")
	end

	local function vimButton(down)
		if vim == nil then
			return false
		end
		local m = UserInputService:GetMouseLocation()
		local ok = pcall(function()
			vim:SendMouseButtonEvent(m.X, m.Y, 0, down, game, 0)
		end)
		return ok
	end

	local function pressFire()
		if S.FireMethod == "Mouse Click" then
			if S.RequireTool and holdingTool() == nil then
				return false
			end
			firingTool = nil
			if mousePress ~= nil and mouseRelease ~= nil then
				mouseVia = "exec"
				mouseIgnoreUntil = os.clock() + 0.3
				if pcall(mousePress) then
					firingMethod = "Mouse"
					return true
				end
			end
			mouseVia = "vim"
			mouseIgnoreUntil = os.clock() + 0.3
			if vimButton(true) then
				firingMethod = "Mouse"
				return true
			end
			return false
		end

		local tool = holdingTool()
		if not tool then
			return false
		end
		firingMethod = "Tool"
		firingTool = tool
		tool:Activate()
		return true
	end

	local function releaseFire()
		if firingMethod == "Mouse" then
			mouseIgnoreUntil = os.clock() + 0.3
			if mouseVia == "exec" then
				if mouseRelease then
					pcall(mouseRelease)
				end
			else
				vimButton(false)
			end
			return
		end
		local tool = firingTool
		firingTool = nil
		if tool and tool.Parent then
			tool:Deactivate()
		end
	end

	local function stopFiring()
		if firing then
			firing = false
			releaseFire()
			notify()
		end
		waitStart = nil
	end

	local function setArmed(v)
		if not S.Enabled or not running then
			v = false
		end
		armed = v
		if not v then
			stopFiring()
		end
		notify()
	end

	local function refreshArmed()
		if S.Enabled and S.Mode == "Always" then
			setArmed(true)
		else
			setArmed(false)
		end
	end

	local clsCache = {}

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

	local function classify(plr, char, hum)
		local c = clsCache[char]
		if c ~= nil then
			return c
		end
		local result = "ok"
		if hum.Health <= 0 then
			result = "skip"
		elseif S.KnockedCheck and isKnocked(char) then
			result = "skip"
		elseif S.TeamCheck and plr.Team ~= nil and plr.Team == player.Team then
			result = "block"
		elseif S.ForceFieldCheck and char:FindFirstChildOfClass("ForceField") then
			result = "block"
		elseif S.HealthCheck then
			local maxHp = hum.MaxHealth
			if maxHp <= 0 then
				maxHp = 100
			end
			if hum.Health / maxHp * 100 < S.MinHealth then
				result = "block"
			end
		end
		clsCache[char] = result
		return result
	end

	local function isHeadPart(inst)
		if inst.Name == "Head" then
			return true
		end
		if inst:FindFirstAncestorOfClass("Accessory") then
			local weld = inst:FindFirstChildWhichIsA("Weld")
			if weld and weld.Part1 and weld.Part1.Name == "Head" then
				return true
			end
		end
		return false
	end

	local function partAllowed(inst)
		if S.HitPart == "Head" then
			return isHeadPart(inst)
		elseif S.HitPart == "Body" then
			return not isHeadPart(inst)
		end
		return true
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true
	local exBuf = {}
	local rayCount = 0

	local function trace(origin, dir)
		table.clear(exBuf)
		local own = player.Character
		if own then
			exBuf[1] = own
		end
		for i = 1, 14 do
			rayParams.FilterDescendantsInstances = exBuf
			rayCount = rayCount + 1
			local res = workspace:Raycast(origin, dir, rayParams)
			if res == nil then
				return nil
			end
			local inst = res.Instance
			local model = inst:FindFirstAncestorOfClass("Model")
			local hum = nil
			if model then
				hum = model:FindFirstChildOfClass("Humanoid")
			end
			if hum then
				local plr = Players:GetPlayerFromCharacter(model)
				if plr ~= nil and plr ~= player and classify(plr, model, hum) == "skip" then
					exBuf[#exBuf + 1] = model
				else
					return res, model, plr, hum
				end
			elseif inst.Transparency >= 0.95 and not inst.CanCollide then
				exBuf[#exBuf + 1] = inst
			else
				return res, nil, nil, nil
			end
		end
		return nil
	end

	local function evalRay(origin, dir, myPos)
		local res, model, plr, hum = trace(origin, dir)
		if res == nil or plr == nil then
			return false
		end
		if classify(plr, model, hum) ~= "ok" then
			return false
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		local p = res.Position
		if root then
			p = root.Position
		end
		local d = (p - myPos).Magnitude
		if d < S.MinDist or d > S.MaxDist then
			return false
		end
		return partAllowed(res.Instance)
	end

	local function seen(origin, point, char)
		local d = point - origin
		local m = d.Magnitude
		if m < 0.1 then
			return true
		end
		local res = trace(origin, d.Unit * (m + 1.5))
		if res == nil then
			return true
		end
		return res.Instance:IsDescendantOf(char)
	end

	local function refPoint(cam)
		local m = S.CrosshairMode
		if m == "Center" or (m == "Auto" and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter) then
			local vs = cam.ViewportSize
			return Vector2.new(vs.X / 2, vs.Y / 2)
		end
		return UserInputService:GetMouseLocation()
	end

	local function originPos(cam)
		local char = player.Character
		local rootPart = nil
		if char then
			rootPart = char:FindFirstChild("HumanoidRootPart")
		end
		if rootPart then
			return rootPart.Position
		end
		return cam.CFrame.Position
	end

	local pingMs = 0
	local pingAt = -10
	local function readPing(now)
		if now - pingAt < 0.5 then
			return
		end
		pingAt = now
		pcall(function()
			local item = game:GetService("Stats").Network.ServerStatsItem["Data Ping"]
			pingMs = item:GetValue()
		end)
	end

	local function leadSeconds()
		local ms = S.LeadMs
		if S.AutoLead then
			ms = ms + pingMs * 0.5
		end
		return ms / 1000
	end

	local function leadVector(root, lead)
		local vel = root.AssemblyLinearVelocity
		if vel.Magnitude < 1 then
			return Vector3.new(0, 0, 0)
		end
		local a = vel * lead
		if a.Magnitude > S.MaxLeadStuds then
			a = a.Unit * S.MaxLeadStuds
		end
		return a
	end

	local infoCache = {}
	local function getInfo(plr)
		local char = plr.Character
		if not char then
			return nil
		end
		local c = infoCache[plr]
		if c and c.char == char and c.hum.Parent == char and c.root.Parent == char then
			return c
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if not hum or not root then
			return nil
		end
		c = { plr = plr, char = char, hum = hum, root = root }
		infoCache[plr] = c
		return c
	end
	conns[#conns + 1] = Players.PlayerRemoving:Connect(function(plr)
		infoCache[plr] = nil
	end)

	local candBuf = {}
	local function buildCandidates(cam, ref, myPos, lead)
		table.clear(candBuf)
		local vs = cam.ViewportSize
		local tanHalf = math.tan(math.rad(cam.FieldOfView) * 0.5)
		local camPos = cam.CFrame.Position
		local look = cam.CFrame.LookVector
		local tol = S.HitboxPx
		local all = Players:GetPlayers()
		for i = 1, #all do
			local plr = all[i]
			if plr ~= player then
				local info = getInfo(plr)
				if info and classify(plr, info.char, info.hum) == "ok" then
					local rp = info.root.Position
					local d = (rp - myPos).Magnitude
					if d >= S.MinDist and d <= S.MaxDist then
						local z = (rp - camPos):Dot(look)
						if z > 0.5 then
							local v = cam:WorldToViewportPoint(rp)
							local studsPerPx = (2 * z * tanHalf) / vs.Y
							local ahead = leadVector(info.root, lead)
							local bound = (5 + ahead.Magnitude) / studsPerPx + tol * 2 + 12
							local off = (Vector2.new(v.X, v.Y) - ref).Magnitude
							if off <= bound then
								candBuf[#candBuf + 1] = {
									info = info,
									off = off,
									pad = tol * studsPerPx,
									ahead = ahead,
								}
							end
						end
					end
				end
			end
		end
		for i = 2, #candBuf do
			local item = candBuf[i]
			local j = i - 1
			while j >= 1 and candBuf[j].off > item.off do
				candBuf[j + 1] = candBuf[j]
				j = j - 1
			end
			candBuf[j + 1] = item
		end
	end

	local function boxConfirmed(origin, dir, part, t, cand)
		local ahead = cand.ahead
		local hs = part.Size * 0.5
		local pcf = part.CFrame
		local P = origin + dir * t
		local lp = pcf:PointToObjectSpace(P - ahead)
		local q = Vector3.new(
			math.clamp(lp.X, -hs.X, hs.X),
			math.clamp(lp.Y, -hs.Y, hs.Y),
			math.clamp(lp.Z, -hs.Z, hs.Z)
		)
		local pts = {
			q,
			Vector3.new(0, 0, 0),
			Vector3.new(hs.X * 0.7, 0, 0),
			Vector3.new(-hs.X * 0.7, 0, 0),
			Vector3.new(0, hs.Y * 0.7, 0),
			Vector3.new(0, -hs.Y * 0.7, 0),
			Vector3.new(0, 0, hs.Z * 0.7),
			Vector3.new(0, 0, -hs.Z * 0.7),
		}
		local n = math.min(S.LosRays, #pts)
		for i = 1, n do
			if seen(origin, pcf:PointToWorldSpace(pts[i]), cand.info.char) then
				return true
			end
		end
		return false
	end

	local function boxStage(ray, cands, count)
		local origin = ray.Origin
		local dir = ray.Direction
		local maxT = S.MaxDist + 100
		for i = 1, count do
			local cand = cands[i]
			local char = cand.info.char
			local pad = cand.pad
			local grow = Vector3.new(pad, pad, pad)
			local kids = char:GetChildren()
			for k = 1, #kids do
				local part = kids[k]
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					local isHead = (part.Name == "Head")
					local allowed = (S.HitPart == "Any") or ((S.HitPart == "Head") == isHead)
					if allowed then
						local cf = part.CFrame + cand.ahead
						local half = part.Size * 0.5 + grow
						local t = rayBox(origin, dir, cf, half)
						if t ~= nil and t <= maxT then
							if boxConfirmed(origin, dir, part, t, cand) then
								return true
							end
						end
					end
				end
			end
		end
		return false
	end

	local function ringStage(cam, ref, myPos)
		local tol = S.HitboxPx
		if tol <= 0 or S.Rings <= 0 then
			return false
		end
		local range = S.MaxDist + 100
		local rays = S.RingRays
		for r = 1, S.Rings do
			local rad = tol * r / S.Rings
			local turn = 0
			if r % 2 == 0 then
				turn = math.pi / rays
			end
			for a = 0, rays - 1 do
				local ang = (a / rays) * 2 * math.pi + turn
				local ray = cam:ViewportPointToRay(ref.X + math.cos(ang) * rad, ref.Y + math.sin(ang) * rad)
				if evalRay(ray.Origin, ray.Direction * range, myPos) then
					return true
				end
			end
		end
		return false
	end

	local function detect(now)
		local cam = workspace.CurrentCamera
		det.hit = false
		det.stage = nil
		det.rays = 0
		det.candidates = 0
		if not cam then
			return
		end
		table.clear(clsCache)
		rayCount = 0
		readPing(now)

		local ref = refPoint(cam)
		local myPos = originPos(cam)
		local lead = leadSeconds()

		buildCandidates(cam, ref, myPos, lead)
		det.candidates = #candBuf
		if #candBuf == 0 then
			return
		end

		local ray = cam:ViewportPointToRay(ref.X, ref.Y)
		local range = S.MaxDist + 100

		if evalRay(ray.Origin, ray.Direction * range, myPos) then
			det.hit = true
			det.stage = "center"
		elseif boxStage(ray, candBuf, math.min(#candBuf, S.MaxCandidates)) then
			det.hit = true
			det.stage = "box"
		elseif ringStage(cam, ref, myPos) then
			det.hit = true
			det.stage = "ring"
		end
		det.rays = rayCount
	end

	local function rollDelay()
		if S.RandomDelay then
			local lo = math.min(S.RandMin, S.RandMax)
			local hi = math.max(S.RandMin, S.RandMax)
			return lo + math.random() * (hi - lo)
		end
		return S.DelayMs
	end

	local function tick(now)
		if not running or not armed then
			return
		end
		local hit = det.hit
		if hit then
			lastHit = now
		end
		local near = hit or (now - lastHit) * 1000 <= S.GraceMs

		if firing then
			local done = false
			local held = (now - fireStart) * 1000
			if S.ReleaseMs > 0 then
				if held >= S.ReleaseMs then
					done = true
				end
			else
				if not near then
					done = true
				end
			end
			if firingMethod == "Tool" and (firingTool == nil or firingTool.Parent ~= player.Character) then
				done = true
			end
			if done then
				stopFiring()
				if hit then
					if S.RandomDelay then
						curDelay = rollDelay()
						waitStart = now
					else
						curDelay = S.DelayMs
						waitStart = now - curDelay / 1000
					end
				end
			end
			return
		end

		if not near then
			waitStart = nil
			return
		end
		if not hit and waitStart == nil then
			return
		end

		if waitStart == nil then
			waitStart = now
			curDelay = rollDelay()
		end
		local need = S.DelayMs
		if S.RandomDelay then
			need = curDelay
		end
		if (now - waitStart) * 1000 >= need and (now - lastShot) * 1000 >= S.CooldownMs then
			if pressFire() then
				firing = true
				fireStart = now
				lastShot = now
				waitStart = nil
				notify()
			end
		end
	end

	local function renderStep()
		if not running or not armed then
			return
		end
		local now = os.clock()
		detect(now)
		tick(now)
	end

	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, renderStep)

	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		tick(os.clock())
	end)

	local function matches(input, bind)
		if bind.EnumType == Enum.KeyCode then
			return input.KeyCode == bind
		end
		return input.UserInputType == bind
	end

	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input, processed)
		if not running or not S.Enabled or S.Mode == "Always" then
			return
		end
		if not matches(input, S.Key) then
			return
		end
		if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
			return
		end
		local isMouseBind = S.Key.EnumType ~= Enum.KeyCode
		if processed and not isMouseBind then
			return
		end
		if S.Mode == "Hold" then
			setArmed(true)
		else
			setArmed(not armed)
		end
	end)

	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if running and S.Mode == "Hold" and matches(input, S.Key) then
			if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
				return
			end
			setArmed(false)
		end
	end)

	local api = { Settings = S }

	function api:Set(name, value)
		if type(name) ~= "string" or CONFIG[name] == nil then
			return false
		end
		if name == "Key" then
			if typeof(value) ~= "EnumItem" then
				return false
			end
			if value.EnumType ~= Enum.KeyCode and value.EnumType ~= Enum.UserInputType then
				return false
			end
			S.Key = value
			setArmed(false)
			return true
		end
		if ENUMS[name] then
			local list = ENUMS[name]
			for i = 1, #list do
				if list[i] == value then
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
		if RANGES[name] then
			if type(value) ~= "number" then
				return false
			end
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

	function api:IsFiring()
		return firing
	end

	function api:OnState(fn)
		if type(fn) == "function" then
			stateCbs[#stateCbs + 1] = fn
		end
	end

	function api:GetDebug()
		return { stage = det.stage, rays = det.rays, candidates = det.candidates, hit = det.hit }
	end

	function api:Unload()
		if not running then
			return
		end
		stopFiring()
		running = false
		armed = false
		S.Enabled = false
		pcall(function()
			RunService:UnbindFromRenderStep(STEP_NAME)
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		stateCbs = {}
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
-- THE PAGE: one scrolling list of compact rows, styled with the Hub's own theme colors.
--   name ........ [key] [mode v] (switch)     then, if the row has any, a line of drop-downs / sliders
-- Order: Triggerbot, Require Tool, Delay, Random Delay, Team / Forcefield / Health / Knocked Check,
--        Distance, Auto Lead, Detection.
---------------------------------------------------------------------
local Trigger = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local function sl(key, name, step, fmt)
	return { key = key, name = name, step = step, fmt = fmt, min = RANGES[key][1], max = RANGES[key][2] }
end

local ROWS = {
	{ id = "trigger", title = "Triggerbot", switch = "Enabled", keybind = true, mode = true,
		enums = { { key = "FireMethod", name = "Fire" }, { key = "HitPart", name = "Part" }, { key = "CrosshairMode", name = "Crosshair" } } },
	{ id = "tool", title = "Require Tool", switch = "RequireTool" },
	{ id = "delay", title = "Delay",
		sliders = { sl("DelayMs", "Delay", 5, "%d ms"), sl("ReleaseMs", "Release", 5, "%d ms"),
			sl("CooldownMs", "Cooldown", 10, "%d ms"), sl("GraceMs", "Grace", 5, "%d ms") } },
	{ id = "rdelay", title = "Random Delay", switch = "RandomDelay",
		sliders = { sl("RandMin", "Min", 5, "%d ms"), sl("RandMax", "Max", 5, "%d ms") } },
	{ id = "team", title = "Team Check", switch = "TeamCheck" },
	{ id = "ff", title = "Forcefield Check", switch = "ForceFieldCheck" },
	{ id = "health", title = "Health Check", switch = "HealthCheck", sliders = { sl("MinHealth", "Min Health", 1, "%d") } },
	{ id = "knocked", title = "Knocked Check", switch = "KnockedCheck" },
	{ id = "dist", title = "Distance", sliders = { sl("MinDist", "Min", 5, "%d"), sl("MaxDist", "Max", 5, "%d") } },
	{ id = "lead", title = "Auto Lead", switch = "AutoLead",
		sliders = { sl("LeadMs", "Lead", 5, "%d ms"), sl("MaxLeadStuds", "Max Lead", 1, "%d") } },
	{ id = "detect", title = "Detection",
		sliders = { sl("HitboxPx", "Hitbox", 1, "%d px"), sl("Rings", "Rings", 1, "%d"), sl("RingRays", "Ring Rays", 1, "%d"),
			sl("LosRays", "Line Rays", 1, "%d"), sl("MaxCandidates", "Targets", 1, "%d") } },
}

function Trigger.build(container, ctx)
	local T = ctx.Theme
	local mk = ctx.Make
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local CollectionService = game:GetService("CollectionService")

	local ROW_H, GAP, PAD = 24, 8, 10
	local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local running = true
	local conns = {}
	local listening = nil

	-- a second copy from an older run is stopped first
	local okEnv, env = pcall(getgenv)
	if not okEnv or type(env) ~= "table" then
		env = nil
	end
	if env and env.Y1_TRIGGERBOT then
		pcall(function()
			env.Y1_TRIGGERBOT:Unload()
		end)
	end
	local api = createTriggerbot(CONFIG)
	if env then
		env.Y1_TRIGGERBOT = api
	end

	local list = mk("ScrollingFrame", {
		Name = "TriggerList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 3, ScrollBarImageColor3 = T.OUTLINE, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	}, container)
	CollectionService:AddTag(list, ctx.NoDragTag)
	mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, GAP) }, list)
	mk("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 2) }, list)

	-- a flat face with the outline / hover look every control in this file shares
	local function face(parent, w, h)
		local f = mk("Frame", { BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0, Size = UDim2.fromOffset(w, h) }, parent)
		local line = mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
		return f, line
	end

	local function btnHover(btn, line)
		btn.MouseEnter:Connect(function()
			TweenService:Create(line, FAST, { Color = T.OUTLINE }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(line, FAST, { Color = T.INNER_LINE }):Play()
		end)
	end

	---------------------------------------------------------------------
	-- small controls
	---------------------------------------------------------------------
	local function makeSwitch(parent, x, on, onChange)
		local track = mk("Frame", {
			Position = UDim2.new(1, x, 0.5, -9), Size = UDim2.fromOffset(32, 18),
			BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0,
		}, parent)
		mk("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
		mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1 }, track)
		local knob = mk("Frame", {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = T.TEXT_IDLE, BorderSizePixel = 0,
		}, track)
		mk("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
		local btn = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, track)
		local function paint(animate)
			local pos = on and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
			local color = on and T.TEXT_ACTIVE or T.TEXT_IDLE
			if animate then
				TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = pos, BackgroundColor3 = color }):Play()
			else
				knob.Position, knob.BackgroundColor3 = pos, color
			end
		end
		paint(false)
		btn.Activated:Connect(function()
			on = not on
			paint(true)
			onChange(on)
		end)
		return track
	end

	-- a boxed drop-down; the list opens below it and pushes nothing (it floats over the row under it)
	local function makeDropdown(parent, x, w, options, getValue, setValue)
		local btn, line = face(parent, w, ROW_H - 6)
		btn.Position = UDim2.new(1, x, 0.5, -(ROW_H - 6) / 2)
		local clickBtn = mk("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, btn)
		local valLbl = mk("TextLabel", {
			BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -10, 1, 0),
			Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd, Text = tostring(getValue()),
		}, btn)
		btnHover(clickBtn, line)

		local open, list2 = false, nil
		local function close()
			open = false
			if list2 then
				list2:Destroy()
				list2 = nil
			end
		end
		clickBtn.Activated:Connect(function()
			if open then
				close()
				return
			end
			open = true
			list2 = mk("Frame", {
				Name = "Opts", ZIndex = 50, BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 1, 2), Size = UDim2.fromOffset(w, #options * 20 + 4),
			}, btn)
			CollectionService:AddTag(list2, ctx.NoDragTag)
			mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1 }, list2)
			for i, opt in ipairs(options) do
				local ob = mk("TextButton", {
					Position = UDim2.fromOffset(2, 2 + (i - 1) * 20), Size = UDim2.new(1, -4, 0, 18),
					BackgroundTransparency = 1, AutoButtonColor = false, Font = Enum.Font.Gotham, TextSize = 11,
					TextColor3 = (opt == getValue()) and T.TEXT_ACTIVE or T.TEXT_IDLE, Text = opt,
				}, list2)
				ob.MouseEnter:Connect(function()
					ob.TextColor3 = T.TEXT_HOVER
				end)
				ob.MouseLeave:Connect(function()
					ob.TextColor3 = (opt == getValue()) and T.TEXT_ACTIVE or T.TEXT_IDLE
				end)
				ob.Activated:Connect(function()
					setValue(opt)
					valLbl.Text = tostring(opt)
					close()
				end)
			end
		end)
		return btn
	end

	-- a slider on its own row: name, value, a thin filled bar
	local dragSlider = nil
	local function makeSlider(parent, order, spec)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, parent)
		mk("TextLabel", {
			BackgroundTransparency = 1, Size = UDim2.new(0.55, 0, 0, 14), Font = Enum.Font.Gotham, TextSize = 11,
			TextColor3 = T.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left, Text = spec.name,
		}, row)
		local valLbl = mk("TextLabel", {
			BackgroundTransparency = 1, Position = UDim2.new(0.55, 0, 0, 0), Size = UDim2.new(0.45, 0, 0, 14),
			Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = T.TEXT_HOVER, TextXAlignment = Enum.TextXAlignment.Right,
		}, row)
		local track = mk("Frame", { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = T.FACE_BOTTOM, BorderSizePixel = 0 }, row)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = T.TEXT_ACTIVE, BorderSizePixel = 0 }, track)
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 16) }, row)

		local function refresh()
			local v = api:Get(spec.key)
			fill.Size = UDim2.new((v - spec.min) / (spec.max - spec.min), 0, 1, 0)
			valLbl.Text = string.format(spec.fmt, v)
		end
		local function setFromX(px)
			local w = track.AbsoluteSize.X
			if w <= 0 then
				return
			end
			local fr = math.clamp((px - track.AbsolutePosition.X) / w, 0, 1)
			local v = spec.min + math.floor(fr * (spec.max - spec.min) / spec.step + 0.5) * spec.step
			api:Set(spec.key, math.clamp(v, spec.min, spec.max))
			refresh()
		end
		hit.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragSlider = setFromX
				setFromX(input.Position.X)
			end
		end)
		refresh()
	end
	conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
		if dragSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			dragSlider(input.Position.X)
		end
	end)
	conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragSlider = nil
		end
	end)

	---------------------------------------------------------------------
	-- key box: "None" until set, click it then press a key (Escape / Backspace clears, Mouse 2 / 3 work too)
	---------------------------------------------------------------------
	local function keyLabel()
		local k = api:Get("Key")
		if k == nil or k == Enum.KeyCode.Unknown then
			return "None"
		end
		if k.EnumType == Enum.KeyCode then
			return KEY_SHORT[k.Name] or k.Name
		end
		if k == Enum.UserInputType.MouseButton1 then
			return "M1"
		elseif k == Enum.UserInputType.MouseButton2 then
			return "M2"
		elseif k == Enum.UserInputType.MouseButton3 then
			return "M3"
		end
		return k.Name
	end

	local function makeKeyBox(parent, x, w)
		local btn, line = face(parent, w, ROW_H - 6)
		btn.Position = UDim2.new(1, x, 0.5, -(ROW_H - 6) / 2)
		local click = mk("TextButton", {
			Text = keyLabel(), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.Gotham,
			TextSize = 11, TextColor3 = T.TEXT_HOVER, AutoButtonColor = false,
		}, btn)
		btnHover(click, line)
		click.Activated:Connect(function()
			if listening == click then
				listening = nil
				click.Text = keyLabel()
				return
			end
			if listening then
				listening.Text = keyLabel()
			end
			listening = click
			click.Text = "..."
		end)
		return click
	end

	conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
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
		local btn = listening
		listening = nil
		api:Set("Key", value)
		btn.Text = keyLabel()
	end)

	---------------------------------------------------------------------
	-- one row per feature
	---------------------------------------------------------------------
	for order, def in ipairs(ROWS) do
		local sec = mk("Frame", {
			Name = def.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.PANEL_BG, BorderSizePixel = 0,
		}, list)
		mk("UIStroke", { Color = T.INNER_LINE, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, sec)
		mk("UIPadding", { PaddingLeft = UDim.new(0, PAD), PaddingRight = UDim.new(0, PAD), PaddingTop = UDim.new(0, PAD), PaddingBottom = UDim.new(0, PAD) }, sec)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, sec)

		local head = mk("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, ROW_H), BackgroundTransparency = 1 }, sec)
		mk("TextLabel", {
			BackgroundTransparency = 1, Size = UDim2.new(1, -40, 1, 0), Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = T.TEXT_ACTIVE, TextXAlignment = Enum.TextXAlignment.Left, Text = def.title,
		}, head)

		local x = -4
		if def.switch then
			makeSwitch(head, x, api:Get(def.switch) and true or false, function(on)
				api:Set(def.switch, on)
			end)
			x = x - 38
		end
		if def.mode then
			makeDropdown(head, x - 70, 70, ENUMS.Mode, function()
				return api:Get("Mode")
			end, function(v)
				api:Set("Mode", v)
			end)
			x = x - 76
		end
		if def.keybind then
			makeKeyBox(head, x - 46, 46)
			x = x - 52
		end

		if def.enums then
			local erow = mk("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, ROW_H - 6), BackgroundTransparency = 1 }, sec)
			mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, erow)
			for i, e in ipairs(def.enums) do
				local cell = mk("Frame", { LayoutOrder = i, Size = UDim2.fromOffset(100, ROW_H - 6), BackgroundTransparency = 1 }, erow)
				local box = makeDropdown(cell, 0, 100, ENUMS[e.key], function()
					return api:Get(e.key)
				end, function(v)
					api:Set(e.key, v)
				end)
				box.Position = UDim2.fromOffset(0, 0)
			end
		end
		if def.sliders then
			for i, s in ipairs(def.sliders) do
				makeSlider(sec, 2 + i, s)
			end
		end
	end

	---------------------------------------------------------------------
	-- unload
	---------------------------------------------------------------------
	local function unload()
		if not running then
			return
		end
		running = false
		pcall(function()
			api:Unload()
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		if env and env.Y1_TRIGGERBOT == api then
			env.Y1_TRIGGERBOT = nil
		end
		if list and list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Trigger
