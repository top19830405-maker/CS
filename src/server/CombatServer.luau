--!strict
-- Authoritative server-side combat validation, damage falloff, headshots, weapons, Katana deflect, Trowel walls & 7 utilities

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local CombatServer = {}

type CombatDeps = {
	PlayerDataService: any,
	MapBuilder: any,
	CanAttack: (attacker: Player, targetModel: Model) -> boolean,
	OnKill: (killer: Player?, victimModel: Model, weaponName: string, isHeadshot: boolean) -> (),
	OnDamage: (attacker: Player?, victimModel: Model, amount: number) -> (),
}

local deps: CombatDeps

-- Per-player runtime combat state
local lastFireTimes: { [number]: number } = {}
local deflectUntil: { [number]: number } = {}
local abilityCooldowns: { [number]: { [string]: number } } = {}
local chainsawActive: { [number]: boolean } = {}
local trowelWalls: { [number]: { BasePart } } = {}
local activeSatchels: { [number]: { { Part: BasePart, AttachedToWall: boolean } } } = {}
local activeFirePools: { { Pos: Vector3, Radius: number, Owner: Player?, WeaponName: string, DPS: number, ExpiresAt: number, Visual: BasePart, MatchId: string? } } = {}
local activeSmokeClouds: { { Pos: Vector3, Radius: number, ExpiresAt: number, Visual: BasePart, MatchId: string? } } = {}

local function getCooldownTable(userId: number): { [string]: number }
	local t = abilityCooldowns[userId]
	if not t then
		t = {}
		abilityCooldowns[userId] = t
	end
	return t
end

local function isDeflecting(player: Player): boolean
	local t = deflectUntil[player.UserId]
	return t ~= nil and os.clock() < t
end

local function getTempParent(): Instance
	if deps and deps.MapBuilder and deps.MapBuilder.TempFolder then
		return deps.MapBuilder.TempFolder
	end
	return workspace
end

local function findCharacterModel(part: Instance): Model?
	local cur: Instance? = part
	while cur and cur ~= workspace do
		if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

function CombatServer.ApplyDamage(
	attacker: Player?,
	victimModel: Model,
	damage: number,
	isHeadshot: boolean,
	hitPos: Vector3,
	weaponName: string,
	bypassDeflect: boolean?
): boolean
	local hum = victimModel:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end

	local victimPlayer = Players:GetPlayerFromCharacter(victimModel)

	-- Friendly-fire / Match permission check
	if attacker and deps and deps.CanAttack and not deps.CanAttack(attacker, victimModel) then
		return false
	end

	-- Katana Deflect check (reflects non-fire / non-explosive bullet damage back to shooter)
	if not bypassDeflect and victimPlayer and isDeflecting(victimPlayer) and attacker and attacker ~= victimPlayer then
		local attackerChar = attacker.Character
		if attackerChar then
			local vRoot = victimModel:FindFirstChild("HumanoidRootPart")
			local aRoot = attackerChar:FindFirstChild("HumanoidRootPart")
			if vRoot and vRoot:IsA("BasePart") and aRoot and aRoot:IsA("BasePart") then
				Remotes.GetEvent("WeaponEffect"):FireAllClients(
					victimPlayer.UserId,
					"Katana",
					vRoot.Position,
					aRoot.Position,
					"Deflect",
					{}
				)
				CombatServer.ApplyDamage(victimPlayer, attackerChar, damage, isHeadshot, aRoot.Position, "Katana (Deflect)", true)
			end
		end
		return false
	end

	local finalDmg = math.max(1, math.floor(damage + 0.5))
	local wasAlive = hum.Health > 0
	hum:TakeDamage(finalDmg)
	local isKill = wasAlive and hum.Health <= 0

	-- DPS Dummy never dies but still gives full hit confirmation feedback
	if victimModel:GetAttribute("IsDPSDummy") == true then
		isKill = false
	end

	if deps and deps.OnDamage then
		deps.OnDamage(attacker, victimModel, finalDmg)
	end

	if attacker then
		if deps and deps.PlayerDataService then
			deps.PlayerDataService.AddTaskProgress(attacker, "Damage", finalDmg)
		end
		Remotes.GetEvent("HitConfirm"):FireClient(
			attacker,
			finalDmg,
			isHeadshot,
			isKill,
			hitPos,
			victimModel.Name
		)
	end

	if isKill then
		local killerName = if attacker then attacker.DisplayName else "RIVALS BOT"
		local victimName = if victimPlayer then victimPlayer.DisplayName else victimModel.Name
		Remotes.GetEvent("KillFeedEvent"):FireAllClients(killerName, victimName, weaponName, isHeadshot)

		if attacker and deps and deps.PlayerDataService and not victimModel:GetAttribute("IsDummy") then
			local xp = Config.Economy.KillXP + (if isHeadshot then Config.Economy.HeadshotBonusXP else 0)
			deps.PlayerDataService.AddXP(attacker, xp)
			deps.PlayerDataService.AddTaskProgress(attacker, "Kills", 1)
			local prof = deps.PlayerDataService.GetProfile(attacker)
			prof.TotalKills += 1
		end

		if deps and deps.OnKill then
			deps.OnKill(attacker, victimModel, weaponName, isHeadshot)
		end
	end

	return true
end

-- Check if a ray hits a destructible Trowel Wall
local function damageTrowelWall(part: BasePart, dmg: number)
	local hp = part:GetAttribute("WallHP")
	if type(hp) ~= "number" then return end
	local newHp = hp - dmg
	part:SetAttribute("WallHP", newHp)
	if newHp <= 0 then
		part:Destroy()
	else
		part.Transparency = math.clamp(1 - (newHp / 150) * 0.85, 0, 0.7)
	end
end

local function getDamageableModels(): { Model }
	local candidates: { Model } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(candidates, p.Character)
		end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(child) then
			table.insert(candidates, child)
		end
	end
	local rangeFolder = workspace:FindFirstChild("RangeDummies")
	if rangeFolder then
		for _, child in ipairs(rangeFolder:GetChildren()) do
			if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
				table.insert(candidates, child)
			end
		end
	end
	return candidates
end

local function getPlayerMatchId(player: Player?): string?
	if not player then return nil end
	local mId = player:GetAttribute("MatchId")
	return if type(mId) == "string" then mId else nil
end

local function spawnFirePool(pos: Vector3, radius: number, duration: number, dps: number, owner: Player?, weaponName: string)
	-- Check if suppressed by an existing smoke cloud
	for _, smoke in ipairs(activeSmokeClouds) do
		if (smoke.Pos - pos).Magnitude <= smoke.Radius + radius * 0.5 then
			return
		end
	end

	local matchId = getPlayerMatchId(owner)
	local visual = Instance.new("Part")
	visual.Name = "FirePool"
	visual.Shape = Enum.PartType.Cylinder
	visual.Size = Vector3.new(0.6, radius * 2, radius * 2)
	visual.CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	visual.Anchored = true
	visual.CanCollide = false
	visual.CanQuery = false
	visual.CanTouch = false
	visual.Material = Enum.Material.Neon
	visual.Color = Color3.fromRGB(255, 95, 20)
	visual.Transparency = 0.35
	if matchId then visual:SetAttribute("MatchId", matchId) end
	visual.Parent = getTempParent()

	local fire = Instance.new("Fire")
	fire.Size = math.min(25, radius * 1.4)
	fire.Heat = 10
	fire.Parent = visual

	table.insert(activeFirePools, {
		Pos = pos,
		Radius = radius,
		Owner = owner,
		WeaponName = weaponName,
		DPS = dps,
		ExpiresAt = os.clock() + duration,
		Visual = visual,
		MatchId = matchId,
	})
end

local function spawnSmokeCloud(pos: Vector3, radius: number, duration: number, owner: Player?)
	-- Extinguish any fire pools overlapping this smoke cloud
	for i = #activeFirePools, 1, -1 do
		local fp = activeFirePools[i]
		if (fp.Pos - pos).Magnitude <= radius + fp.Radius then
			if fp.Visual and fp.Visual.Parent then
				fp.Visual:Destroy()
			end
			table.remove(activeFirePools, i)
		end
	end

	local matchId = getPlayerMatchId(owner)
	local visual = Instance.new("Part")
	visual.Name = "SmokeCloud"
	visual.Shape = Enum.PartType.Ball
	visual.Size = Vector3.new(radius * 2, radius * 2, radius * 2)
	visual.Position = pos + Vector3.new(0, radius * 0.45, 0)
	visual.Anchored = true
	visual.CanCollide = false
	visual.CanQuery = false
	visual.CanTouch = false
	visual.Material = Enum.Material.SmoothPlastic
	visual.Color = Color3.fromRGB(165, 175, 188)
	visual.Transparency = 0.08
	if matchId then visual:SetAttribute("MatchId", matchId) end
	visual.Parent = getTempParent()

	table.insert(activeSmokeClouds, {
		Pos = pos,
		Radius = radius,
		ExpiresAt = os.clock() + duration,
		Visual = visual,
		MatchId = matchId,
	})
end

local function explodeAt(owner: Player, center: Vector3, maxDamage: number, radius: number, knockbackMult: number, weaponName: string)
	Remotes.GetEvent("WeaponEffect"):FireAllClients(owner.UserId, weaponName, center, center, "Explosion", {
		Radius = radius,
	})

	local candidates = getDamageableModels()

	for _, model in ipairs(candidates) do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local delta = root.Position - center
			local dist = delta.Magnitude
			if dist <= radius then
				local falloff = math.clamp(1 - (dist / radius) * 0.75, 0.25, 1)
				local targetPlayer = Players:GetPlayerFromCharacter(model)

				-- Knockback (also applies to owner for Grenade Jump / Satchel Jump!)
				if targetPlayer then
					local pushDir = if dist > 0.2 then (delta.Unit + Vector3.new(0, 0.75, 0)).Unit else Vector3.new(0, 1, 0)
					local impulse = pushDir * (58 * knockbackMult * falloff)
					Remotes.GetEvent("Knockback"):FireClient(targetPlayer, impulse)
				end

				-- Self-damage is reduced (35%) so rocket/satchel jumping feels rewarding
				local dmg = maxDamage * falloff
				if targetPlayer == owner then
					dmg = math.floor(dmg * 0.35)
					if dmg > 0 then
						local hum = model:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > dmg + 5 then
							hum:TakeDamage(dmg)
						end
					end
				else
					CombatServer.ApplyDamage(owner, model, dmg, false, root.Position, weaponName, true)
				end
			end
		end
	end
end

local function handleFireWeapon(player: Player, weaponId: any, origin: any, direction: any, chargeRatio: any)
	if type(weaponId) ~= "string" or typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end

	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end

	-- Anti-spoof origin check
	if (origin - root.Position).Magnitude > 14 then
		origin = root.Position + Vector3.new(0, 1.5, 0)
	end

	local spec = WeaponsData.Get(weaponId)
	if not spec then return end

	-- Rate-limit validation (with slight network jitter allowance; Revolver FanHammer fires at 0.15s)
	local now = os.clock()
	local effectiveRate = if spec.SpecialAbility == "FanHammer" then 0.15 else (spec.BurstInterval or spec.FireRate)
	local minInterval = math.max(0.035, effectiveRate * 0.65)
	if lastFireTimes[player.UserId] and (now - lastFireTimes[player.UserId]) < minInterval then
		return
	end
	lastFireTimes[player.UserId] = now

	local unitDir = if direction.Magnitude > 0.001 then direction.Unit else root.CFrame.LookVector

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }

	local effectEv = Remotes.GetEvent("WeaponEffect")

	-- MELEE ATTACK
	if spec.ProjectileType == "Melee" then
		local res = workspace:Raycast(origin, unitDir * spec.MaxRange, rayParams)
		local hitPos = if res then res.Position else origin + unitDir * spec.MaxRange
		effectEv:FireAllClients(player.UserId, weaponId, origin, hitPos, "MeleeSlash", { Color = spec.AccentColor })

		if res and res.Instance then
			if res.Instance:GetAttribute("WallHP") then
				damageTrowelWall(res.Instance, spec.Damage)
			else
				local model = findCharacterModel(res.Instance)
				if model and model ~= char then
					CombatServer.ApplyDamage(player, model, spec.Damage, false, hitPos, spec.Name, true)
				end
			end
		end
		return
	end

	-- SHOTGUN (10 Pellets fixed ring pattern)
	if spec.PelletCount and spec.PelletCount > 1 then
		local spreadRad = math.rad(spec.HipSpread)
		local pelletHits: { Vector3 } = {}
		local cf = CFrame.lookAt(origin, origin + unitDir)

		for i = 1, spec.PelletCount do
			local angle = ((i - 1) / (spec.PelletCount - 1)) * math.pi * 2
			local ring = if i == 1 then 0 else spreadRad * (0.45 + 0.55 * ((i % 2) * 0.5 + 0.5))
			local pelletDir = (cf * CFrame.Angles(math.sin(angle) * ring, math.cos(angle) * ring, 0)).LookVector

			local res = workspace:Raycast(origin, pelletDir * spec.MaxRange, rayParams)
			local hitPos = if res then res.Position else origin + pelletDir * spec.MaxRange
			table.insert(pelletHits, hitPos)

			if res and res.Instance then
				if res.Instance:GetAttribute("WallHP") then
					damageTrowelWall(res.Instance, spec.Damage)
				else
					local model = findCharacterModel(res.Instance)
					if model and model ~= char then
						local dist = (hitPos - origin).Magnitude
						local isHead = res.Instance.Name == "Head"
						local dmg = WeaponsData.ComputeDamage(spec, dist, isHead, nil)
						CombatServer.ApplyDamage(player, model, dmg, isHead, hitPos, spec.Name, false)
					end
				end
			end
		end

		effectEv:FireAllClients(player.UserId, weaponId, origin, pelletHits[1] or origin, "ShotgunBlast", {
			Hits = pelletHits,
			Color = spec.AccentColor,
		})
		return
	end

	-- HITSCAN / FAST PROJECTILE SINGLE RAY
	local res = workspace:Raycast(origin, unitDir * spec.MaxRange, rayParams)
	local hitPos = if res then res.Position else origin + unitDir * spec.MaxRange

	local effType = if weaponId == "PaintballGun" then "PaintballTracer"
		elseif weaponId == "FlareGun" then "FlareTracer"
		elseif weaponId == "Bow" then "ArrowTracer"
		elseif weaponId == "Daggers" then "DaggerTracer"
		else "BulletTracer"

	effectEv:FireAllClients(player.UserId, weaponId, origin, hitPos, effType, {
		Color = spec.AccentColor,
	})

	if res and res.Instance then
		if res.Instance:GetAttribute("WallHP") then
			damageTrowelWall(res.Instance, spec.Damage)
		else
			local model = findCharacterModel(res.Instance)
			if model and model ~= char then
				local dist = (hitPos - origin).Magnitude
				local isHead = res.Instance.Name == "Head"
				local cRatio = if type(chargeRatio) == "number" then chargeRatio else 1
				local dmg = WeaponsData.ComputeDamage(spec, dist, isHead, cRatio)
				local dealt = CombatServer.ApplyDamage(player, model, dmg, isHead, hitPos, spec.Name, false)

				-- Paintball Gun splatters colorful paint on enemy screen
				if dealt and weaponId == "PaintballGun" then
					local victimPlayer = Players:GetPlayerFromCharacter(model)
					if victimPlayer then
						Remotes.GetEvent("StatusEffect"):FireClient(victimPlayer, "PaintSplat", 2.8)
					end
				end
			end
		end

		-- FlareGun creates a 10-stud fire pool on impact (25 DPS, 4s)
		if weaponId == "FlareGun" then
			spawnFirePool(hitPos, 10, 4.0, 25, player, "Flare Gun")
		end
	end
end

local function handleUseAbility(player: Player, weaponId: any, origin: any, direction: any, extra: any)
	if type(weaponId) ~= "string" then return end
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end

	local spec = WeaponsData.Get(weaponId)
	if not spec then return end

	local now = os.clock()
	local cds = getCooldownTable(player.UserId)
	local action = if type(extra) == "table" and type(extra.Action) == "string" then extra.Action else "main"
	local cdKey = if weaponId == "Medkit" then "Medkit" else (weaponId .. "_" .. action)

	-- Allow Satchel Detonate without triggering throw cooldown
	if weaponId == "Satchel" and action == "Detonate" then
		local list = activeSatchels[player.UserId]
		if list and #list > 0 then
			for _, sat in ipairs(list) do
				if sat.Part and sat.Part.Parent then
					local pos = sat.Part.Position
					local dmg = if sat.AttachedToWall then 50 else 25
					sat.Part:Destroy()
					explodeAt(player, pos, dmg, 15, 1.5, "Satchel")
				end
			end
			activeSatchels[player.UserId] = {}
		end
		return
	end

	if cds[cdKey] and now < cds[cdKey] then
		return
	end

	local orig = if typeof(origin) == "Vector3" and (origin - root.Position).Magnitude <= 14 then origin else root.Position + Vector3.new(0, 1.5, 0)
	local dir = if typeof(direction) == "Vector3" and direction.Magnitude > 0.001 then direction.Unit else root.CFrame.LookVector
	local matchId = getPlayerMatchId(player)

	-- KATANA DEFLECT (1.0s reflect window, 4s CD)
	if weaponId == "Katana" then
		cds[cdKey] = now + 4.0
		deflectUntil[player.UserId] = now + 1.0
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Katana", root.Position, root.Position, "DeflectStance", { Duration = 1.0 })
		return
	end

	-- SCYTHE DASH (4s CD, client executes immediate physics, server broadcasts visual)
	if weaponId == "Scythe" then
		cds[cdKey] = now + 4.0
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Scythe", root.Position, root.Position + dir * 18, "DashTrail", {})
		return
	end

	-- TROWEL BUILD WALL (10x8x1.5 studs, 150 HP, 30s lifetime, max 3 walls, 4s CD)
	if weaponId == "Trowel" then
		cds[cdKey] = now + 4.0
		local wallList = trowelWalls[player.UserId]
		if not wallList then
			wallList = {}
			trowelWalls[player.UserId] = wallList
		end

		-- Prune destroyed walls
		for i = #wallList, 1, -1 do
			if not wallList[i] or not wallList[i].Parent then
				table.remove(wallList, i)
			end
		end
		while #wallList >= 3 do
			local oldest = table.remove(wallList, 1)
			if oldest and oldest.Parent then
				oldest:Destroy()
			end
		end

		local flatLook = Vector3.new(dir.X, 0, dir.Z)
		if flatLook.Magnitude < 0.01 then flatLook = Vector3.new(0, 0, -1) end
		flatLook = flatLook.Unit

		local wallPos = root.Position + flatLook * 8 + Vector3.new(0, 1.5, 0)
		local wall = Instance.new("Part")
		wall.Name = "TrowelWall"
		wall.Size = Vector3.new(10, 8, 1.5)
		wall.CFrame = CFrame.lookAt(wallPos, wallPos + flatLook)
		wall.Anchored = true
		wall.Material = Enum.Material.Brick
		wall.Color = Color3.fromRGB(186, 92, 68)
		wall:SetAttribute("WallHP", 150)
		if matchId then wall:SetAttribute("MatchId", matchId) end
		wall.Parent = getTempParent()

		table.insert(wallList, wall)
		task.delay(30, function()
			if wall and wall.Parent then
				wall:Destroy()
			end
		end)
		return
	end

	-- PAINTBALL BOMB (RMB)
	if weaponId == "PaintballGun" then
		cds[cdKey] = now + 6.0
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char }
		local res = workspace:Raycast(orig, dir * 120, params)
		local targetPos = if res then res.Position else orig + dir * 70
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "PaintballGun", orig, targetPos, "PaintBomb", {})
		for _, model in ipairs(getDamageableModels()) do
			if model ~= char then
				local r = model:FindFirstChild("HumanoidRootPart")
				if r and r:IsA("BasePart") and (r.Position - targetPos).Magnitude <= 14 then
					local dealt = CombatServer.ApplyDamage(player, model, 25, false, r.Position, "Paintball Bomb", true)
					if dealt then
						local vp = Players:GetPlayerFromCharacter(model)
						if vp then
							Remotes.GetEvent("StatusEffect"):FireClient(vp, "PaintSplat", 3.2)
						end
					end
				end
			end
		end
		return
	end

	-- WAR HORN (+25% Move Speed for self & nearby teammates for 6.0s, 45s CD)
	if weaponId == "WarHorn" then
		cds[cdKey] = now + 45.0
		local myTeam = player:GetAttribute("Team")
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "WarHorn", root.Position, root.Position, "WarHorn", {})
		for _, p in ipairs(Players:GetPlayers()) do
			local sameTeam = (p == player) or (myTeam ~= nil and p:GetAttribute("Team") == myTeam)
			if sameTeam and p.Character then
				local r = p.Character:FindFirstChild("HumanoidRootPart")
				if r and r:IsA("BasePart") and (r.Position - root.Position).Magnitude <= 35 then
					Remotes.GetEvent("StatusEffect"):FireClient(p, "WarHornBoost", 6.0)
				end
			end
		end
		return
	end

	-- MEDKIT (Quick Heal +25 HP or Full Heal +70 HP)
	if weaponId == "Medkit" then
		local isQuick = (action == "QuickHeal")
		local healAmt = if isQuick then 25 else 70
		cds[cdKey] = now + (if isQuick then 20.0 else 45.0)
		hum.Health = math.min(hum.MaxHealth, hum.Health + healAmt)
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Medkit", root.Position, root.Position, "HealEffect", { Amount = healAmt })
		return
	end

	-- THROWN UTILITIES (Grenade / Flashbang / SmokeGrenade / Molotov / Satchel)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local throwDist = 55
	local res = workspace:Raycast(orig, dir * throwDist, params)
	local landPos = if res then res.Position + res.Normal * 0.6 else orig + dir * throwDist
	-- Drop to ground if mid-air for Smoke/Molotov/Grenade
	if not res then
		local downRes = workspace:Raycast(landPos, Vector3.new(0, -40, 0), params)
		if downRes then
			landPos = downRes.Position + Vector3.new(0, 0.5, 0)
		end
	end

	if weaponId == "Grenade" then
		cds[cdKey] = now + 30.0
		local cookTime = if type(extra) == "table" and type(extra.CookTime) == "number" then math.clamp(extra.CookTime, 0, 1.9) else 0
		local fuse = math.max(0.15, 2.0 - cookTime)

		local nade = Instance.new("Part")
		nade.Name = "GrenadeProp"
		nade.Shape = Enum.PartType.Ball
		nade.Size = Vector3.new(1, 1, 1)
		nade.Position = landPos
		nade.Anchored = true
		nade.CanCollide = false
		nade.CanQuery = false
		nade.CanTouch = false
		nade.Color = spec.Color
		nade.Material = Enum.Material.Metal
		if matchId then nade:SetAttribute("MatchId", matchId) end
		nade.Parent = getTempParent()

		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Grenade", orig, landPos, "ThrowArc", { Color = spec.AccentColor })
		task.delay(fuse, function()
			if not nade or not nade.Parent then return end
			nade:Destroy()
			if player.Parent ~= Players then return end
			explodeAt(player, landPos, 75, 14, 1.15, "Grenade")
		end)
		return
	end

	if weaponId == "Flashbang" then
		cds[cdKey] = now + 2.0
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Flashbang", orig, landPos, "ThrowArc", { Color = Color3.new(1, 1, 1) })
		task.delay(1.5, function()
			Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Flashbang", landPos, landPos, "FlashBangPop", {})
			for _, p in ipairs(Players:GetPlayers()) do
				if p.Character then
					local head = p.Character:FindFirstChild("Head")
					if head and head:IsA("BasePart") then
						local toFlash = landPos - head.Position
						local dist = toFlash.Magnitude
						if dist <= 30 then
							local facing = if dist > 0.01 then head.CFrame.LookVector:Dot(toFlash.Unit) else 1
							if facing > 0.1 or dist < 10 then
								local dur = if p == player then 1.5 else 3.5
								Remotes.GetEvent("StatusEffect"):FireClient(p, "FlashBlind", dur)
							end
						end
					end
				end
			end
		end)
		return
	end

	if weaponId == "SmokeGrenade" then
		cds[cdKey] = now + 2.0
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "SmokeGrenade", orig, landPos, "ThrowArc", { Color = spec.Color })
		task.delay(0.45, function()
			if player.Parent ~= Players then return end
			spawnSmokeCloud(landPos, 16, 15.0, player)
		end)
		return
	end

	if weaponId == "Molotov" then
		cds[cdKey] = now + 30.0
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Molotov", orig, landPos, "ThrowArc", { Color = Color3.fromRGB(255, 110, 30) })
		task.delay(0.35, function()
			if player.Parent ~= Players then return end
			spawnFirePool(landPos, 12, 7.0, 30, player, "Molotov")
		end)
		return
	end

	if weaponId == "Satchel" then
		cds[cdKey] = now + 0.6
		local sat = Instance.new("Part")
		sat.Name = "SatchelCharge"
		sat.Size = Vector3.new(1.1, 0.45, 0.8)
		sat.Position = landPos
		sat.Anchored = true
		sat.CanCollide = false
		sat.CanQuery = false
		sat.CanTouch = false
		sat.Color = spec.Color
		sat.Material = Enum.Material.Metal
		if matchId then sat:SetAttribute("MatchId", matchId) end
		sat.Parent = getTempParent()

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 50, 50)
		light.Range = 8
		light.Parent = sat

		local attachedWall = (res ~= nil and math.abs(res.Normal.Y) < 0.5)
		local list = activeSatchels[player.UserId]
		if not list then
			list = {}
			activeSatchels[player.UserId] = list
		end
		table.insert(list, { Part = sat, AttachedToWall = attachedWall })
		Remotes.GetEvent("WeaponEffect"):FireAllClients(player.UserId, "Satchel", orig, landPos, "ThrowArc", { Color = spec.AccentColor })
		return
	end
end

function CombatServer.ClearMatchObjects(matchId: string?)
	for i = #activeFirePools, 1, -1 do
		local fp = activeFirePools[i]
		if not matchId or fp.MatchId == matchId then
			if fp.Visual and fp.Visual.Parent then fp.Visual:Destroy() end
			table.remove(activeFirePools, i)
		end
	end

	for i = #activeSmokeClouds, 1, -1 do
		local sm = activeSmokeClouds[i]
		if not matchId or sm.MatchId == matchId then
			if sm.Visual and sm.Visual.Parent then sm.Visual:Destroy() end
			table.remove(activeSmokeClouds, i)
		end
	end

	for userId, list in pairs(trowelWalls) do
		for i = #list, 1, -1 do
			local w = list[i]
			if not w or not w.Parent or not matchId or w:GetAttribute("MatchId") == matchId then
				if w and w.Parent then w:Destroy() end
				table.remove(list, i)
			end
		end
		if #list == 0 then trowelWalls[userId] = nil end
	end

	for userId, list in pairs(activeSatchels) do
		for i = #list, 1, -1 do
			local s = list[i]
			if not s.Part or not s.Part.Parent or not matchId or s.Part:GetAttribute("MatchId") == matchId then
				if s.Part and s.Part.Parent then s.Part:Destroy() end
				table.remove(list, i)
			end
		end
		if #list == 0 then activeSatchels[userId] = nil end
	end

	-- Also clear any pending GrenadeProp matching this matchId
	local tempFolder = getTempParent()
	for _, ch in ipairs(tempFolder:GetChildren()) do
		if ch.Name == "GrenadeProp" and (not matchId or ch:GetAttribute("MatchId") == matchId) then
			ch:Destroy()
		end
	end
end

function CombatServer.ResetPlayerCooldowns(player: Player)
	abilityCooldowns[player.UserId] = {}
	deflectUntil[player.UserId] = nil
	chainsawActive[player.UserId] = false
end

function CombatServer.Init(combatDeps: CombatDeps)
	deps = combatDeps

	Remotes.GetEvent("FireWeapon").OnServerEvent:Connect(handleFireWeapon)
	Remotes.GetEvent("UseAbility").OnServerEvent:Connect(handleUseAbility)
	Remotes.GetEvent("SetChainsawState").OnServerEvent:Connect(function(player: Player, active: any)
		chainsawActive[player.UserId] = (active == true)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastFireTimes[player.UserId] = nil
		deflectUntil[player.UserId] = nil
		abilityCooldowns[player.UserId] = nil
		chainsawActive[player.UserId] = nil
		trowelWalls[player.UserId] = nil
		activeSatchels[player.UserId] = nil
	end)

	-- Periodic loop (0.2s tick) for Fire Pools, Smoke expiration, and Chainsaw 180 DPS contact damage
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.2 then return end
		local tickDt = accum
		accum = 0
		local now = os.clock()

		-- Expire smoke clouds
		for i = #activeSmokeClouds, 1, -1 do
			local sm = activeSmokeClouds[i]
			if now >= sm.ExpiresAt then
				if sm.Visual and sm.Visual.Parent then sm.Visual:Destroy() end
				table.remove(activeSmokeClouds, i)
			end
		end

		local damageables = if #activeFirePools > 0 or next(chainsawActive) ~= nil then getDamageableModels() else nil

		-- Fire pool DoT (players, match bots & shooting range dummies)
		for i = #activeFirePools, 1, -1 do
			local fp = activeFirePools[i]
			if now >= fp.ExpiresAt then
				if fp.Visual and fp.Visual.Parent then fp.Visual:Destroy() end
				table.remove(activeFirePools, i)
			elseif damageables then
				local dmg = fp.DPS * tickDt
				for _, model in ipairs(damageables) do
					local r = model:FindFirstChild("HumanoidRootPart")
					if r and r:IsA("BasePart") and (r.Position - fp.Pos).Magnitude <= fp.Radius then
						local dealt = CombatServer.ApplyDamage(fp.Owner, model, dmg, false, r.Position, fp.WeaponName, true)
						if dealt then
							local vp = Players:GetPlayerFromCharacter(model)
							if vp then
								Remotes.GetEvent("StatusEffect"):FireClient(vp, "Burning", 0.5)
							end
						end
					end
				end
			end
		end

		-- Chainsaw Charge 180 DPS contact damage (players, match bots & shooting range dummies)
		if damageables then
			for userId, active in pairs(chainsawActive) do
				if not active then continue end
				local p = Players:GetPlayerByUserId(userId)
				local char = if p then p.Character else nil
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				if not p or not char or not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
					chainsawActive[userId] = false
					continue
				end

				local dmg = 180 * tickDt
				for _, model in ipairs(damageables) do
					if model ~= char then
						local oRoot = model:FindFirstChild("HumanoidRootPart")
						if oRoot and oRoot:IsA("BasePart") and (oRoot.Position - root.Position).Magnitude <= 7.5 then
							CombatServer.ApplyDamage(p, model, dmg, false, oRoot.Position, "Chainsaw", true)
						end
					end
				end
			end
		end
	end)
end

return CombatServer
