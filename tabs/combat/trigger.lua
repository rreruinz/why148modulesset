-- trigger.lua  (tabs/combat page, built by combat.lua inside the Hub)
-- ASCII only, conservative syntax (no += and no continue).
--
-- Same features as before, smaller code. The page is a short list in the Hub's own theme:
--   [#] Triggerbot          [...]    [#] = square gradient button (click to turn on / off)
--   [ ] Require Tool                 the key box on the right: click it, press a key (Esc / Backspace clears)
--
-- KEYBIND: any keyboard key, Mouse 2, Mouse 3 and the two mouse SIDE buttons (Mouse4 = back, Mouse5 = forward).
--   Roblox itself cannot see the side buttons (UserInputService has no input type for them), so they are read
--   with the executor's  iskeypressed(vk)  (Windows virtual-key codes 0x05 / 0x06), polled every frame. That only
--   works when your executor has iskeypressed (or iskeydown). If it has neither, the side buttons cannot be read:
--   a warning is printed once, and the workaround is to remap the side button to a keyboard key in your mouse
--   software (Logitech G Hub, Razer Synapse, X-Mouse Button Control, ...) and bind that key.
--
-- KILL CHAIN (zee hood only): works ONLY with the three guns [Double-Barrel SG], [TacticalShotgun] and [Revolver]
--   (the brackets are part of the names). Each has an IntValue called Ammo. When the gun in hand runs dry while
--   you shoot (its Ammo drops to 0), or is empty when the triggerbot is about to fire it, it equips another gun:
--   one that still has ammo AND reaches the target (range: Double-Barrel 85, Tactical 65, Revolver 250), shotguns
--   first. If no gun reaches, the one that reaches farthest; if every gun is empty it does nothing.
--   CLOSE RANGE: while the target is inside 55 studs it chains the Revolver and the Tactical instead:
--   Revolver, Revolver, Tactical, then it starts over (2 revolver shots, 1 tactical shot, repeat). A shot is
--   counted when the Ammo of the gun in hand goes down. A gun that is empty or not owned is skipped in the
--   pattern. Outside 55 studs the normal rules above apply.
--
-- RIGHT-CLICK a row (or left-click a row that has no square) to open its pop-out, floating just under the row.
--   * Triggerbot's pop-out: "show in list" (a tiny gradient square, does nothing yet) and "mode".
--   * "mode" is a drop-down. Its choices open in their OWN small pop-out under the mode box (same width as
--     the box), so the first pop-out never grows or changes size.
--   * Random Delay and Auto Lead have no pop-out: their sliders sit right under the row as  name |bar| - 10 +
--     (click - / + or hold to repeat, drag the bar). On a narrow page the bar drops to its own line.
--   * Fire Method / Hit Part / Crosshair hold a vertical list of options, the other pop-outs hold sliders.
-- While a pop-out (or a drop-down) is open, everything behind it is locked: no hover, no highlight, no clicks,
-- until you close it. Clicking anywhere outside closes it, so a click on a row only closes the pop-out.
-- Click outside to close: a click outside the drop-down closes only the drop-down, a click outside everything
-- closes both. Escape closes the drop-down first, then the pop-out.
--
-- Build signature (what the Hub calls): Trigger.build(page, ctx) -> { Api = triggerbot, Unload = fn }
-- ctx (from the Hub): Make, Theme, NoDragTag

local CONFIG = {
	Enabled = false, Key = Enum.KeyCode.T, Mode = "Toggle", HitPart = "Any", FireMethod = "Tool Activate",
	RequireTool = false, MinDist = 0, MaxDist = 1000, VisibleCheck = false, TeamCheck = false, ForceFieldCheck = false,
	HealthCheck = false, MinHealth = 20, KnockedCheck = false, DelayMs = 0, RandomDelay = false,
	RandMin = 10, RandMax = 60, ReleaseMs = 15, CooldownMs = 0, GraceMs = 50, HitboxPx = 6, LeadMs = 40,
	AutoLead = false, MaxLeadStuds = 10, Rings = 2, RingRays = 8, LosRays = 7, MaxCandidates = 6,
	CrosshairMode = "Auto", KillChain = false,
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
	Enabled = true, RequireTool = true, VisibleCheck = true, TeamCheck = true, ForceFieldCheck = true,
	HealthCheck = true, KnockedCheck = true, RandomDelay = true, AutoLead = true, KillChain = true,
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

-- Kill Chain (zee hood only): the only guns it works with. The names include the brackets.
--   range = how far the gun is good for (studs), rank = who is preferred when several guns reach (1 = first)
local KILL_GUNS = {
	{ name = "[Double-Barrel SG]", range = 85, rank = 1 },
	{ name = "[TacticalShotgun]", range = 65, rank = 2 },
	{ name = "[Revolver]", range = 250, rank = 3 },
}
local KILL_TRY_EVERY = 0.3 -- seconds between switch attempts (an equip takes a moment)
local COMBO_RANGE = 55 -- studs: inside this the guns are chained as COMBO says
local COMBO = { 3, 3, 2 } -- indexes into KILL_GUNS: Revolver, Revolver, TacticalShotgun, then again
local COMBO_RESET = 3 -- seconds without a target in range: the pattern starts again at the first Revolver shot

-- Which gun to switch to. ammoOf[i] = ammo of KILL_GUNS[i] (nil = not owned), dist = studs to the target (nil =
-- unknown), skip = the empty gun in hand. Guns that have ammo and reach the target come first, shotguns before the
-- revolver (Double-Barrel, then Tactical). With no gun in reach, the gun that reaches farthest. nil = nothing to
-- switch to (every other gun is empty or missing).
local function pickGun(ammoOf, dist, skip)
	local best, bestScore = nil, nil
	for i = 1, #KILL_GUNS do
		local g, ammo = KILL_GUNS[i], ammoOf[i]
		if i ~= skip and ammo ~= nil and ammo > 0 then
			local score
			if dist == nil or dist <= g.range then
				score = 1000 - g.rank
			else
				score = g.range
			end
			if bestScore == nil or score > bestScore then
				best, bestScore = i, score
			end
		end
	end
	return best
end

-- ray against one axis of a box (slab method)
local function slab(o, d, h, tmin, tmax)
	if math.abs(d) < 1e-9 then
		return not (o < -h or o > h), tmin, tmax
	end
	local t1, t2 = (-h - o) / d, (h - o) / d
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	tmin = math.max(tmin, t1)
	tmax = math.min(tmax, t2)
	return tmin <= tmax, tmin, tmax
end

local function rayBox(origin, dir, cf, half)
	local lo, ld = cf:PointToObjectSpace(origin), cf:VectorToObjectSpace(dir)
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
-- THE ENGINE (same behaviour, tighter code)
---------------------------------------------------------------------
local function createTriggerbot(userOpts)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UIS = game:GetService("UserInputService")
	local player = Players.LocalPlayer
	local STEP_NAME = string.format("Y1TriggerStep_%d_%d", math.floor(os.clock() * 1000), math.random(1, 1000000))

	local S = {}
	for k, v in pairs(CONFIG) do
		S[k] = v
	end

	local running, armed, firing = true, false, false
	local firingTool, firingMethod, mouseVia = nil, "Tool", "exec"
	local mouseIgnoreUntil, waitStart, fireStart = 0, nil, 0
	local lastShot, lastHit, curDelay = -1000, -1000, 0
	local conns, stateCbs, lastNote = {}, {}, ""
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

	local okP, mousePress = pcall(function()
		return mouse1press
	end)
	local okR, mouseRelease = pcall(function()
		return mouse1release
	end)
	if not okP or type(mousePress) ~= "function" then
		mousePress = nil
	end
	if not okR or type(mouseRelease) ~= "function" then
		mouseRelease = nil
	end

	local vim = nil
	pcall(function()
		vim = game:GetService("VirtualInputManager")
	end)

	-- Reading the mouse side buttons. Roblox cannot see them, so they are read through the executor's
	-- iskeypressed(vk) (or iskeydown) when there is one. isrbxactive (if there is one) keeps a press made in
	-- another window from counting.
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

	local function holdingTool()
		local char = player.Character
		return char and char:FindFirstChildOfClass("Tool") or nil
	end

	local function vimButton(down)
		if vim == nil then
			return false
		end
		local m = UIS:GetMouseLocation()
		return (pcall(function()
			vim:SendMouseButtonEvent(m.X, m.Y, 0, down, game, 0)
		end))
	end

	local function pressFire()
		if S.FireMethod == "Mouse Click" then
			if S.RequireTool and holdingTool() == nil then
				return false
			end
			firingTool = nil
			mouseIgnoreUntil = os.clock() + 0.3
			if mousePress ~= nil and mouseRelease ~= nil then
				mouseVia = "exec"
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
		firingMethod, firingTool = "Tool", tool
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

	-- A side button never arrives as an input event, so while one is the keybind it is checked every frame and
	-- turned into the same press / release as any other key.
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

	local clsCache = {}

	local function isKnocked(char)
		local be = char:FindFirstChild("BodyEffects")
		if be == nil then
			local folder = workspace:FindFirstChild("Players")
			local model = folder and folder:FindFirstChild(char.Name)
			be = model and model:FindFirstChild("BodyEffects")
		end
		local ko = be and be:FindFirstChild("K.O")
		return (ko and ko:IsA("BoolValue") and ko.Value) or false
	end

	-- "ok" = can be shot, "block" = a target we must not shoot, "skip" = look through it
	local function classify(plr, char, hum)
		local c = clsCache[char]
		if c ~= nil then
			return c
		end
		local result = "ok"
		if hum.Health <= 0 or (S.KnockedCheck and isKnocked(char)) then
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
			return weld ~= nil and weld.Part1 ~= nil and weld.Part1.Name == "Head"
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
	local exBuf, rayCount = {}, 0

	-- casts a ray, looking through invisible parts and characters we skip
	local function trace(origin, dir)
		table.clear(exBuf)
		if player.Character then
			exBuf[1] = player.Character
		end
		for _ = 1, 14 do
			rayParams.FilterDescendantsInstances = exBuf
			rayCount = rayCount + 1
			local res = workspace:Raycast(origin, dir, rayParams)
			if res == nil then
				return nil
			end
			local inst = res.Instance
			local model = inst:FindFirstAncestorOfClass("Model")
			local hum = model and model:FindFirstChildOfClass("Humanoid")
			if hum then
				local plr = Players:GetPlayerFromCharacter(model)
				if plr ~= nil and plr ~= player and classify(plr, model, hum) == "skip" then
					exBuf[#exBuf + 1] = model
				else
					return res, model, plr, hum
				end
			elseif not S.VisibleCheck or (inst.Transparency >= 0.95 and not inst.CanCollide) then
				exBuf[#exBuf + 1] = inst
			else
				return res, nil, nil, nil
			end
		end
		return nil
	end

	local function evalRay(origin, dir, myPos)
		local res, model, plr, hum = trace(origin, dir)
		if res == nil or plr == nil or classify(plr, model, hum) ~= "ok" then
			return false
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		local d = ((root and root.Position or res.Position) - myPos).Magnitude
		if d < S.MinDist or d > S.MaxDist then
			return false
		end
		return partAllowed(res.Instance)
	end

	-- true when nothing solid is between origin and point (other than the character itself)
	local function seen(origin, point, char)
		local d = point - origin
		local m = d.Magnitude
		if m < 0.1 then
			return true
		end
		local res = trace(origin, d.Unit * (m + 1.5))
		return res == nil or res.Instance:IsDescendantOf(char)
	end

	local function refPoint(cam)
		local m = S.CrosshairMode
		if m == "Center" or (m == "Auto" and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) then
			local vs = cam.ViewportSize
			return Vector2.new(vs.X / 2, vs.Y / 2)
		end
		return UIS:GetMouseLocation()
	end

	local function originPos(cam)
		local char = player.Character
		local rootPart = char and char:FindFirstChild("HumanoidRootPart")
		return rootPart and rootPart.Position or cam.CFrame.Position
	end

	local pingMs, pingAt = 0, -10
	local function readPing(now)
		if now - pingAt < 0.5 then
			return
		end
		pingAt = now
		pcall(function()
			pingMs = game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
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
		local hum, root = char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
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

	-- players near the crosshair on screen, closest first
	local candBuf = {}
	local function buildCandidates(cam, ref, myPos, lead)
		table.clear(candBuf)
		local vs = cam.ViewportSize
		local tanHalf = math.tan(math.rad(cam.FieldOfView) * 0.5)
		local camPos, look, tol = cam.CFrame.Position, cam.CFrame.LookVector, S.HitboxPx
		local all = Players:GetPlayers()
		for i = 1, #all do
			local plr = all[i]
			local info = plr ~= player and getInfo(plr)
			if info and classify(plr, info.char, info.hum) == "ok" then
				local rp = info.root.Position
				local d = (rp - myPos).Magnitude
				local z = (rp - camPos):Dot(look)
				if d >= S.MinDist and d <= S.MaxDist and z > 0.5 then
					local v = cam:WorldToViewportPoint(rp)
					local studsPerPx = (2 * z * tanHalf) / vs.Y
					local ahead = leadVector(info.root, lead)
					local bound = (5 + ahead.Magnitude) / studsPerPx + tol * 2 + 12
					local off = (Vector2.new(v.X, v.Y) - ref).Magnitude
					if off <= bound then
						candBuf[#candBuf + 1] = { info = info, off = off, pad = tol * studsPerPx, ahead = ahead }
					end
				end
			end
		end
		for i = 2, #candBuf do
			local item, j = candBuf[i], i - 1
			while j >= 1 and candBuf[j].off > item.off do
				candBuf[j + 1] = candBuf[j]
				j = j - 1
			end
			candBuf[j + 1] = item
		end
	end

	local function boxConfirmed(origin, dir, part, t, cand)
		local hs, pcf = part.Size * 0.5, part.CFrame
		local lp = pcf:PointToObjectSpace(origin + dir * t - cand.ahead)
		local pts = {
			Vector3.new(math.clamp(lp.X, -hs.X, hs.X), math.clamp(lp.Y, -hs.Y, hs.Y), math.clamp(lp.Z, -hs.Z, hs.Z)),
			Vector3.new(0, 0, 0),
			Vector3.new(hs.X * 0.7, 0, 0), Vector3.new(-hs.X * 0.7, 0, 0),
			Vector3.new(0, hs.Y * 0.7, 0), Vector3.new(0, -hs.Y * 0.7, 0),
			Vector3.new(0, 0, hs.Z * 0.7), Vector3.new(0, 0, -hs.Z * 0.7),
		}
		for i = 1, math.min(S.LosRays, #pts) do
			if seen(origin, pcf:PointToWorldSpace(pts[i]), cand.info.char) then
				return true
			end
		end
		return false
	end

	local function boxStage(ray, cands, count)
		local origin, dir, maxT = ray.Origin, ray.Direction, S.MaxDist + 100
		for i = 1, count do
			local cand = cands[i]
			local grow = Vector3.new(cand.pad, cand.pad, cand.pad)
			local kids = cand.info.char:GetChildren()
			for k = 1, #kids do
				local part = kids[k]
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart"
					and (S.HitPart == "Any" or ((S.HitPart == "Head") == (part.Name == "Head"))) then
					local t = rayBox(origin, dir, part.CFrame + cand.ahead, part.Size * 0.5 + grow)
					if t ~= nil and t <= maxT and boxConfirmed(origin, dir, part, t, cand) then
						return true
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
		local range, rays = S.MaxDist + 100, S.RingRays
		for r = 1, S.Rings do
			local rad = tol * r / S.Rings
			local turn = (r % 2 == 0) and (math.pi / rays) or 0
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
		det.hit, det.stage, det.rays, det.candidates = false, nil, 0, 0
		if not cam then
			return
		end
		table.clear(clsCache)
		rayCount = 0
		readPing(now)
		local ref, myPos = refPoint(cam), originPos(cam)
		buildCandidates(cam, ref, myPos, leadSeconds())
		det.candidates = #candBuf
		if #candBuf == 0 then
			return
		end
		local ray = cam:ViewportPointToRay(ref.X, ref.Y)
		if evalRay(ray.Origin, ray.Direction * (S.MaxDist + 100), myPos) then
			det.hit, det.stage = true, "center"
		elseif boxStage(ray, candBuf, math.min(#candBuf, S.MaxCandidates)) then
			det.hit, det.stage = true, "box"
		elseif ringStage(cam, ref, myPos) then
			det.hit, det.stage = true, "ring"
		end
		det.rays = rayCount
	end

	---------------------------------------------------------------------
	-- KILL CHAIN (zee hood only). Looks at the three KILL_GUNS every frame while the option is on.
	---------------------------------------------------------------------
	local kcTool, kcAmmo, kcPending, kcTryAt = nil, nil, false, -10
	local kcStep, kcComboAt = 1, -10 -- position in COMBO, last time a target was in combo range

	local function charOf()
		local c = player.Character
		if c then
			return c
		end
		local folder = workspace:FindFirstChild("Players")
		return folder and folder:FindFirstChild(player.Name) or nil
	end

	-- a gun is either in the character (equipped) or in the Backpack; returns tool, equipped
	local function findGun(char, backpack, name)
		local t = char:FindFirstChild(name)
		if t and t:IsA("Tool") then
			return t, true
		end
		t = backpack and backpack:FindFirstChild(name)
		if t and t:IsA("Tool") then
			return t, false
		end
		return nil, false
	end

	-- studs to the player nearest the crosshair (the one being shot at), nil when nobody is near it
	local function targetDistance()
		local cam = workspace.CurrentCamera
		if not cam then
			return nil
		end
		local myPos = originPos(cam)
		buildCandidates(cam, refPoint(cam), myPos, leadSeconds())
		local c = candBuf[1]
		if c then
			return (c.info.root.Position - myPos).Magnitude
		end
		return nil
	end

	-- studs to the player nearest the crosshair, from the list detect() just built (no new scan); nil = nobody
	local function crosshairDistance()
		local cam = workspace.CurrentCamera
		local c = cam and det.candidates > 0 and candBuf[1]
		if c then
			return (c.info.root.Position - originPos(cam)).Magnitude
		end
		return nil
	end

	-- Close range: Revolver, Revolver, Tactical, repeat. Returns true while it is busy switching guns.
	local function comboStep(now, shot, curIdx, tools, ammoOf, hum)
		if not armed then
			return false
		end
		local dist = crosshairDistance()
		if dist == nil or dist > COMBO_RANGE then
			if now - kcComboAt > COMBO_RESET then
				kcStep = 1
			end
			return false
		end
		kcComboAt = now
		if shot and curIdx == COMBO[kcStep] then
			kcStep = kcStep % #COMBO + 1 -- that shot is done: on to the next gun in the pattern
		end
		local want
		for n = 0, #COMBO - 1 do -- the gun for this step, skipping guns that are empty or missing
			local s = (kcStep - 1 + n) % #COMBO + 1
			local gi = COMBO[s]
			if tools[gi] and ammoOf[gi] and ammoOf[gi] > 0 then
				want, kcStep = gi, s
				break
			end
		end
		if want == nil or want == curIdx then
			return false
		end
		if now - kcTryAt >= KILL_TRY_EVERY then
			kcTryAt = now
			pcall(function()
				hum:EquipTool(tools[want])
			end)
		end
		return true
	end

	local function killChainStep(now)
		if not S.KillChain then
			kcTool, kcAmmo, kcPending = nil, nil, false
			return
		end
		local char = charOf()
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			kcTool, kcAmmo, kcPending = nil, nil, false
			return
		end
		local backpack = player:FindFirstChild("Backpack")

		local tools, ammoOf, curIdx = {}, {}, nil
		for i = 1, #KILL_GUNS do
			local tool, equipped = findGun(char, backpack, KILL_GUNS[i].name)
			tools[i] = tool
			if tool then
				local a = tool:FindFirstChild("Ammo")
				if a and (a:IsA("IntValue") or a:IsA("NumberValue")) then
					ammoOf[i] = a.Value
				end
				if equipped then
					curIdx = i
				end
			end
		end

		-- holding something else (or nothing): Kill Chain only works with these three guns
		if curIdx == nil or ammoOf[curIdx] == nil then
			kcTool, kcAmmo, kcPending = nil, nil, false
			return
		end

		local tool, ammo = tools[curIdx], ammoOf[curIdx]
		if kcTool == tool and kcAmmo ~= nil and kcAmmo > 0 and ammo <= 0 then
			kcPending = true -- it just ran dry: it was being shot
		end
		local shot = kcTool == tool and kcAmmo ~= nil and ammo < kcAmmo -- Ammo went down: one shot was fired
		kcTool, kcAmmo = tool, ammo
		if comboStep(now, shot, curIdx, tools, ammoOf, hum) then
			return
		end
		if ammo > 0 then
			kcPending = false
			return
		end

		-- the gun in hand is empty: switch when it ran dry, or when the triggerbot is about to fire it
		local aboutToFire = armed and (det.hit or firing)
		if not (kcPending or aboutToFire) or now - kcTryAt < KILL_TRY_EVERY then
			return
		end
		kcTryAt = now
		local pick = pickGun(ammoOf, targetDistance(), curIdx)
		if pick and tools[pick] then
			kcPending = false
			pcall(function()
				hum:EquipTool(tools[pick])
			end)
		end
	end

	local function rollDelay()
		if S.RandomDelay then
			local lo, hi = math.min(S.RandMin, S.RandMax), math.max(S.RandMin, S.RandMax)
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
			local held = (now - fireStart) * 1000
			local done = (S.ReleaseMs > 0 and held >= S.ReleaseMs) or (S.ReleaseMs <= 0 and not near)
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
		local need = S.RandomDelay and curDelay or S.DelayMs
		if (now - waitStart) * 1000 >= need and (now - lastShot) * 1000 >= S.CooldownMs and pressFire() then
			firing, fireStart, lastShot, waitStart = true, now, now, nil
			notify()
		end
	end

	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, function()
		if running and armed then
			local now = os.clock()
			detect(now)
			tick(now)
		end
	end)
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		pollSide() -- a mouse side button as the keybind
		killChainStep(os.clock())
		tick(os.clock())
	end)

	local function matches(input, bind)
		if type(bind) == "table" then
			return false -- a side button never comes through UserInputService (pollSide handles it)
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
		if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
			return
		end
		if processed and S.Key.EnumType == Enum.KeyCode then
			return
		end
		bindDown()
	end)

	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if running and S.Mode == "Hold" and matches(input, S.Key) then
			if S.Key == Enum.UserInputType.MouseButton1 and os.clock() < mouseIgnoreUntil then
				return
			end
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
			setArmed(false)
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

	function api:IsFiring()
		return firing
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

	function api:GetDebug()
		return { stage = det.stage, rays = det.rays, candidates = det.candidates, hit = det.hit }
	end

	function api:Unload()
		if not running then
			return
		end
		stopFiring()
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
local Trigger = {}

local KEY_SHORT = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Return = "Enter", Backquote = "`",
}

local function sl(key, name, step, fmt)
	return { key = key, name = name, step = step, fmt = fmt, min = RANGES[key][1], max = RANGES[key][2] }
end

-- switch = the setting the square turns on / off, key = shows the key box, show = shows a setting's value,
-- panel = what the row's pop-out holds
local SECTIONS = {
	{ title = "triggerbot", rows = {
		{ id = "trigger", title = "Triggerbot", switch = "Enabled", key = true, panel = "trigger" },
		{ id = "tool", title = "Require Tool", switch = "RequireTool" },
		{ id = "killchain", title = "Kill Chain", switch = "KillChain", note = "[zee hood only]" },
		{ id = "rdelay", title = "Random Delay", switch = "RandomDelay",
			inline = { sl("RandMin", "Min", 5, "%d ms"), sl("RandMax", "Max", 5, "%d ms") } },
		{ id = "lead", title = "Auto Lead", switch = "AutoLead",
			inline = { sl("LeadMs", "Lead", 5, "%d ms") } },
	} },
	{ title = "options", rows = {
		{ id = "fire", title = "Fire Method", dropdown = "FireMethod", dropW = 115 },
		{ id = "part", title = "Hit Part", dropdown = "HitPart" },
		{ id = "cross", title = "Crosshair", dropdown = "CrosshairMode" },
	} },
	{ title = "checks", rows = {
		{ id = "visible", title = "Visible Check", switch = "VisibleCheck" },
		{ id = "team", title = "Team Check", switch = "TeamCheck" },
		{ id = "ff", title = "Forcefield Check", switch = "ForceFieldCheck" },
		{ id = "knocked", title = "Knocked Check", switch = "KnockedCheck", note = "[zee hood only]" },
		{ id = "health", title = "Health Check", switch = "HealthCheck",
			inline = { sl("MinHealth", "Min Health", 1, "%d") } },
	} },
	{ title = "tuning", rows = {
		{ id = "delay", title = "Delay",
			inline = { sl("DelayMs", "Delay", 5, "%d ms"), sl("ReleaseMs", "Release", 5, "%d ms"),
				sl("CooldownMs", "Cooldown", 10, "%d ms"), sl("GraceMs", "Grace", 5, "%d ms") } },
		{ id = "dist", title = "Distance",
			inline = { sl("MinDist", "Min", 5, "%d"), sl("MaxDist", "Max", 5, "%d") } },
		{ id = "detect", title = "Detection",
			inline = { sl("HitboxPx", "Hitbox", 1, "%d px"), sl("Rings", "Rings", 1, "%d"),
				sl("RingRays", "Ring Rays", 1, "%d"), sl("LosRays", "Line Rays", 1, "%d"),
				sl("MaxCandidates", "Targets", 1, "%d") } },
	} },
}

function Trigger.build(container, ctx)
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
	local showInList = {}    -- [row id] = bool, visual only for now
	local valueLabels = {}   -- [setting key] = the value label on a row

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

	-- config save / load (main/configsave.lua): restore the saved settings, and let the hub read the current ones
	local hubRef = ctx.Hub or (ctx.Parent and ctx.Parent.Hub)
	local CFG_ID = "trigger"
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
	if hubRef and type(hubRef.GetPending) == "function" then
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
	end

	if not api:SideButtonsAvailable() then
		warn("[trigger] the mouse side buttons (Mouse4 / Mouse5) can not be read on this executor: it has no iskeypressed / iskeydown, "
			.. "and Roblox itself cannot see those buttons. Workaround: remap the side button to a keyboard key in your mouse software and bind that key.")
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
		Name = "TriggerList", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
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
	local function refreshValues()
		for key, lbl in pairs(valueLabels) do
			lbl.Text = "[" .. tostring(api:Get(key)) .. "]"
		end
	end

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

	-- options one under the other; the chosen one is lit (Fire Method / Hit Part / Crosshair)
	local function addChips(parent, order, key)
		local options = ENUMS[key]
		local holder = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, #options * 22 - 2), BackgroundTransparency = 1 }, parent)
		mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, holder)
		local btns = {}
		local function paint()
			for i = 1, #options do
				local on = options[i] == api:Get(key)
				btns[i].face.BackgroundTransparency = on and 0 or 1
				btns[i].line.Transparency = on and 0 or 1
				btns[i].btn.TextColor3 = on and T.TEXT_ACTIVE or T.TEXT_IDLE
			end
		end
		for i = 1, #options do
			local face = mk("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, holder)
			mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.FACE_TOP, T.FACE_BOTTOM) }, face)
			local btn = mk("TextButton", {
				Text = options[i], BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AutoButtonColor = false,
				Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.TEXT_IDLE, TextXAlignment = Enum.TextXAlignment.Left,
			}, face)
			mk("UIPadding", { PaddingLeft = UDim.new(0, 8) }, btn)
			btns[i] = { face = face, line = stroke(face, T.OUTLINE), btn = btn }
			btn.MouseEnter:Connect(function()
				if api:Get(key) ~= options[i] then
					btn.TextColor3 = T.TEXT_HOVER
				end
			end)
			btn.MouseLeave:Connect(paint)
			btn.Activated:Connect(function()
				api:Set(key, options[i])
				paint()
				refreshValues()
			end)
		end
		paint()
	end

	-- the slider bar: a dark track with a visible outline and a light gradient fill (same look as the
	-- gradient squares), tall enough to actually see. Returns track, fill.
	local function makeSliderTrack(parent, props)
		props.BackgroundColor3, props.BorderSizePixel = T.FACE_BOTTOM, 0
		local track = mk("Frame", props, parent)
		stroke(track, T.OUTLINE)
		local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, track)
		mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.TEXT_ACTIVE, T.TEXT_IDLE) }, fill)
		return track, fill
	end

	local function addSlider(parent, order, spec)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1 }, parent)
		text(row, spec.name, UDim2.fromOffset(0, 0), UDim2.new(0.55, 0, 0, 14), Enum.Font.Gotham, 11, T.TEXT_IDLE)
		local valLbl = text(row, "", UDim2.new(0.55, 0, 0, 0), UDim2.new(0.45, 0, 0, 14), Enum.Font.Gotham, 11, T.TEXT_HOVER,
			Enum.TextXAlignment.Right)
		local track, fill = makeSliderTrack(row, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 8) })
		local hit = mk("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 20) }, row)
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

	-- an inline slider row (no pop-out):  name |bar| - value +   Drag the bar, or click - / + (hold to repeat).
	-- When the row is too narrow for the bar next to the name, the bar drops to its own line under it.
	-- width of a slider name in pixels (so a short name like "Min" leaves more room for the bar)
	local function nameWidth(str)
		local ok, size = pcall(function()
			return TextService:GetTextSize(str, 12, Enum.Font.Gotham, Vector2.new(1000, 100))
		end)
		return math.ceil(ok and size.X or (#str * 7))
	end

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

	-- "show in list": a tiny gradient square that does nothing yet (for later)
	local function addShowInList(parent, order, rowId)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "show in list", UDim2.fromOffset(0, 0), UDim2.new(1, -30, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		makeSquare(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0) }, showInList[rowId] or false,
			function(on)
				showInList[rowId] = on
			end)
	end

	-- the mode row: a box showing the current mode. Clicking it opens the choices in their OWN pop-out under
	-- the box (same width as the box), so the pop-out this row lives in never grows.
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

	local function addModeDropdown(parent, order)
		local row = mk("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, "mode", UDim2.fromOffset(0, 0), UDim2.new(0.5, 0, 1, 0), Enum.Font.Gotham, 12, T.TEXT_IDLE)
		makeDropdownBox(row, "Mode", 100)
	end

	-- builds the content of one row's pop-out
	local function fillPanel(inner, row)
		if row.panel == "trigger" then
			addShowInList(inner, 1, row.id)
			addModeDropdown(inner, 2)
		elseif row.panel.chips then
			for i, key in ipairs(row.panel.chips) do
				addChips(inner, i, key)
			end
		else
			for i, spec in ipairs(row.panel.sliders) do
				addSlider(inner, i, spec)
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

		local anchor = r   -- the key box / value label replaces this below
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
		elseif row.panel and not row.switch then
			local hint = text(r, row.show and ("[" .. tostring(api:Get(row.show)) .. "]") or "[...]", UDim2.new(1, -110, 0, 0),
				UDim2.fromOffset(110, ROW_H), Enum.Font.Gotham, 12, T.TEXT_IDLE, Enum.TextXAlignment.Right)
			hint.ZIndex = 2
			if row.show then
				valueLabels[row.show] = hint
			end
			anchor = hint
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

	local function unload()
		if not running then
			return
		end
		running = false
		closePanel()
		pcall(function()
			api:Unload()
		end)
		for i = 1, #conns do
			pcall(function()
				conns[i]:Disconnect()
			end)
		end
		conns = {}
		if hubRef and type(hubRef.Unregister) == "function" then
			hubRef.Unregister(CFG_ID, cfgGet)
		end
		if env and env.Y1_TRIGGERBOT == api then
			env.Y1_TRIGGERBOT = nil
		end
		if list.Parent then
			list:Destroy()
		end
	end

	return { Api = api, Unload = unload }
end

return Trigger
