-- tabs/combat/targetlink.lua  (standalone: run it once, after the Hub has loaded)
-- ASCII only, conservative syntax (no += and no continue).
--
-- WHAT IT DOES
--   Shows who the combat modules are aiming at, using visual2.lua's "Target" color. No other file is edited.
--   Every 0.1 s it asks the modules that are already running for their current target:
--     getgenv().Y1_AIM         (aim.lua)      api:GetTarget()  -> exact player name, nil when there is no target
--     getgenv().Y1_SILENT      (silent.lua)   api:GetTarget()  -> exact player name, nil when there is no target
--     getgenv().Y1_TRIGGERBOT  (trigger.lua)  has no GetTarget: while its detector says "hit", the player nearest
--                                             the crosshair is taken as the target
--   and gives those players the "Target" role in getgenv().Y1_ESPCOLORS (visual2.lua):
--     api:SetPlayerRole(userId, "Target")
--   so the ESP (visual1.lua) draws them in the Target color, as long as the "Target" button in visual2's
--   "esp colors" section is switched on. When a player stops being a target, the role he had before is put back
--   (Friendly / Enemy set in the player list are restored, nothing is left behind). Each module marks its own
--   target, so with aim and silent both on, both players are shown.
--
-- RUN IT like your other scripts (after the Hub), e.g. loadstring(game:HttpGet("<raw url of this file>"))()
--   Running it again replaces the old copy. getgenv().Y1_TARGETLINK:Unload() stops it and restores every role.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer

local CONFIG = {
	ScanEvery = 0.1,          -- seconds between checks
	AutoEnableTarget = false, -- true = also switch the "Target" button in visual2 on by itself
	TriggerRadius = 80,       -- px: how close to the crosshair a player must be to count as the triggerbot's target
}

local okEnv, env = pcall(getgenv)
if not okEnv or type(env) ~= "table" then
	env = _G
end
if env.Y1_TARGETLINK and type(env.Y1_TARGETLINK.Unload) == "function" then
	pcall(function()
		env.Y1_TARGETLINK:Unload()
	end)
end

local running = true
local marked = {}      -- [UserId] = { prev = the role he had before we marked him }
local lastColors = nil -- the Y1_ESPCOLORS api the marks were made on

-- the player a module names (aim / silent), or nil
local function namedTarget(api)
	if type(api) ~= "table" or type(api.GetTarget) ~= "function" then
		return nil
	end
	local ok, name = pcall(api.GetTarget, api)
	if not ok or type(name) ~= "string" then
		return nil
	end
	local plr = Players:FindFirstChild(name)
	if plr and plr:IsA("Player") and plr ~= player then
		return plr
	end
	return nil
end

-- the triggerbot's target: only while its detector reports a hit, the player nearest the crosshair
local function triggerTarget(api)
	if type(api) ~= "table" or type(api.GetDebug) ~= "function" then
		return nil
	end
	local okD, dbg = pcall(api.GetDebug, api)
	if not okD or type(dbg) ~= "table" or not dbg.hit then
		return nil
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local mode = api:Get("CrosshairMode")
	local ref
	if mode == "Center" or (mode == "Auto" and UIS.MouseBehavior == Enum.MouseBehavior.LockCenter) then
		local vs = cam.ViewportSize
		ref = Vector2.new(vs.X / 2, vs.Y / 2)
	else
		ref = UIS:GetMouseLocation()
	end
	local radius = math.max(CONFIG.TriggerRadius, (api:Get("HitboxPx") or 0) * 3)
	local best, bestOff = nil, radius
	local all = Players:GetPlayers()
	for i = 1, #all do
		local plr = all[i]
		local char = plr ~= player and plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			local names = { "Head", "HumanoidRootPart" }
			for k = 1, #names do
				local part = char:FindFirstChild(names[k])
				if part then
					local v = cam:WorldToViewportPoint(part.Position)
					if v.Z > 0 then
						local off = (Vector2.new(v.X, v.Y) - ref).Magnitude
						if off < bestOff then
							best, bestOff = plr, off
						end
					end
				end
			end
		end
	end
	return best
end

local function step()
	local colors = env.Y1_ESPCOLORS
	if type(colors) ~= "table" or type(colors.SetPlayerRole) ~= "function" then
		marked, lastColors = {}, nil
		return
	end
	if colors ~= lastColors then
		marked, lastColors = {}, colors -- the Hub was rebuilt: the old marks belonged to the old api
	end
	if CONFIG.AutoEnableTarget and not colors:IsRoleEnabled("Target") then
		colors:SetRoleEnabled("Target", true)
	end

	-- who is a target right now
	local want = {}
	local a = namedTarget(env.Y1_AIM)
	if a then
		want[a.UserId] = a
	end
	local s = namedTarget(env.Y1_SILENT)
	if s then
		want[s.UserId] = s
	end
	local t = triggerTarget(env.Y1_TRIGGERBOT)
	if t then
		want[t.UserId] = t
	end

	-- new targets get the Target role (what they had before is remembered)
	for id, _ in pairs(want) do
		if not marked[id] then
			local prev = colors:GetPlayerRole(id)
			marked[id] = { prev = prev }
			if prev ~= "Target" then
				colors:SetPlayerRole(id, "Target")
			end
		end
	end

	-- players that are no longer targets get their old role back
	for id, m in pairs(marked) do
		if not want[id] then
			marked[id] = nil
			if m.prev ~= "Target" and colors:GetPlayerRole(id) == "Target" then
				colors:SetPlayerRole(id, m.prev)
			end
		end
	end
end

local acc = 0
local conn = RunService.Heartbeat:Connect(function(dt)
	if not running then
		return
	end
	acc = acc + dt
	if acc < CONFIG.ScanEvery then
		return
	end
	acc = 0
	pcall(step)
end)

local link = {}

function link:Unload()
	if not running then
		return
	end
	running = false
	pcall(function()
		conn:Disconnect()
	end)
	local colors = env.Y1_ESPCOLORS
	if type(colors) == "table" and colors == lastColors then
		for id, m in pairs(marked) do
			if m.prev ~= "Target" and colors:GetPlayerRole(id) == "Target" then
				pcall(function()
					colors:SetPlayerRole(id, m.prev)
				end)
			end
		end
	end
	marked = {}
	if env.Y1_TARGETLINK == link then
		env.Y1_TARGETLINK = nil
	end
end

env.Y1_TARGETLINK = link
return link
