--!strict
-- First-person procedural ViewModel, firing/burst/charge/ADS/reload/melee/utility controls, and client visual effects

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local WeaponController = {}

type WeaponDeps = {
	MovementController: any,
	HUDController: any,
}

local deps: WeaponDeps
local localPlayer = Players.LocalPlayer

-- Loadout & Ammo State
local currentLoadout = {
	Primary = Config.DefaultLoadout.Primary,
	Secondary = Config.DefaultLoadout.Secondary,
	Melee = Config.DefaultLoadout.Melee,
	Utility = Config.DefaultLoadout.Utility,
}
local activeSlot = 1
local isMenuOpen = false

type AmmoRecord = { Mag: number, Reserve: number }
local ammoState: { [string]: AmmoRecord } = {}
local abilityCooldownEnd: { [string]: number } = {}

-- Active input & weapon states
local isLmbDown = false
local isRmbDown = false
local isReloading = false
local reloadStartTime = 0
local reloadDuration = 0
local lastFireTimes: { [string]: number } = {}
local bowChargeStart: number? = nil
local grenadeCookStart: number? = nil
local minigunSpin = 0
local minigunSlowApplied = false
local isDeflecting = false
local medkitHealing = false

-- ViewModel & animation offsets
local viewModel: Model? = nil
local recoilOffset = Vector3.zero
local recoilPitch = 0
local swingProgress = 0
local equipProgress = 0
local bobTimer = 0

local function getActiveWeaponId(): string
	local slotName = Config.SlotNames[activeSlot] or "Primary"
	return (currentLoadout :: any)[slotName] or "AssaultRifle"
end

local function getActiveSpec(): WeaponsData.WeaponSpec
	return WeaponsData.Get(getActiveWeaponId()) or WeaponsData.Weapons.AssaultRifle
end

local function getAmmo(weaponId: string): AmmoRecord
	local rec = ammoState[weaponId]
	if not rec then
		local spec = WeaponsData.Get(weaponId)
		rec = {
			Mag = if spec then spec.MagSize else 20,
			Reserve = if spec then spec.ReserveAmmo else 100,
		}
		ammoState[weaponId] = rec
	end
	return rec
end

function WeaponController.ResetAllAmmo()
	table.clear(ammoState)
	table.clear(abilityCooldownEnd)
	table.clear(lastFireTimes)
	isReloading = false
	isLmbDown = false
	isRmbDown = false
	isDeflecting = false
	bowChargeStart = nil
	grenadeCookStart = nil
	medkitHealing = false
	minigunSpin = 0
	minigunSlowApplied = false
	if deps and deps.MovementController then
		deps.MovementController.SetAdsFOV(nil)
		deps.MovementController.SetChainsawCharging(false)
		local spec = getActiveSpec()
		deps.MovementController.SetWeaponModifiers(spec.MoveSpeedMod, spec.DoubleJumps or 0)
	end
	Remotes.GetEvent("SetChainsawState"):FireServer(false)
	local spec = getActiveSpec()
	local ammo = getAmmo(spec.Id)
	if deps and deps.HUDController then
		deps.HUDController.SetSniperScope(false)
		deps.HUDController.UpdateAmmo(spec.Name, ammo.Mag, ammo.Reserve, nil)
	end
end

-- Build a sleek procedural ViewModel distinct per weapon
local function rebuildViewModel(spec: WeaponsData.WeaponSpec)
	if viewModel then
		viewModel:Destroy()
		viewModel = nil
	end

	local cam = workspace.CurrentCamera
	if not cam then return end

	local vm = Instance.new("Model")
	vm.Name = "RIVALS_ViewModel"

	local body = Instance.new("Part")
	body.Name = "WeaponBody"
	body.Size = spec.ModelSize
	body.Color = spec.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	body.Parent = vm

	-- Accent Neon Strip / Barrel detail
	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Size = Vector3.new(spec.ModelSize.X * 1.06, spec.ModelSize.Y * 0.25, spec.ModelSize.Z * 0.65)
	accent.Color = spec.AccentColor
	accent.Material = Enum.Material.Neon
	accent.Anchored = true
	accent.CanCollide = false
	accent.CanQuery = false
	accent.CanTouch = false
	accent.CastShadow = false
	accent.Parent = vm

	-- Right Hand holding weapon
	local hand = Instance.new("Part")
	hand.Name = "RightHand"
	hand.Size = Vector3.new(0.32, 0.32, 0.65)
	hand.Color = Color3.fromRGB(225, 185, 150)
	hand.Material = Enum.Material.SmoothPlastic
	hand.Anchored = true
	hand.CanCollide = false
	hand.CanQuery = false
	hand.CanTouch = false
	hand.CastShadow = false
	hand.Parent = vm

	vm.PrimaryPart = body
	vm.Parent = cam
	viewModel = vm
end

local function updateHUDForActiveWeapon()
	local spec = getActiveSpec()
	local ammo = getAmmo(spec.Id)
	local relProg = if isReloading and reloadDuration > 0
		then math.clamp((os.clock() - reloadStartTime) / reloadDuration, 0, 1)
		else nil

	deps.HUDController.UpdateAmmo(spec.Name, ammo.Mag, ammo.Reserve, relProg)
	deps.HUDController.UpdateHotbar(currentLoadout, activeSlot)
	deps.MovementController.SetWeaponModifiers(spec.MoveSpeedMod, spec.DoubleJumps or 0)
end

function WeaponController.EquipSlot(slotIndex: number)
	slotIndex = math.clamp(slotIndex, 1, 4)
	activeSlot = slotIndex
	isReloading = false
	bowChargeStart = nil
	grenadeCookStart = nil
	medkitHealing = false
	minigunSpin = 0
	minigunSlowApplied = false
	deps.MovementController.SetChainsawCharging(false)
	Remotes.GetEvent("SetChainsawState"):FireServer(false)
	deps.MovementController.SetAdsFOV(nil)
	deps.HUDController.SetSniperScope(false)

	equipProgress = 1.0
	local spec = getActiveSpec()
	rebuildViewModel(spec)
	updateHUDForActiveWeapon()
	Remotes.GetEvent("EquipWeapon"):FireServer(slotIndex)
end

function WeaponController.SetLoadout(loadout: { Primary: string, Secondary: string, Melee: string, Utility: string })
	local changed = currentLoadout.Primary ~= loadout.Primary
		or currentLoadout.Secondary ~= loadout.Secondary
		or currentLoadout.Melee ~= loadout.Melee
		or currentLoadout.Utility ~= loadout.Utility
	if not changed then
		return
	end

	local prevActiveId = getActiveWeaponId()
	currentLoadout = {
		Primary = loadout.Primary,
		Secondary = loadout.Secondary,
		Melee = loadout.Melee,
		Utility = loadout.Utility,
	}
	if getActiveWeaponId() ~= prevActiveId then
		WeaponController.EquipSlot(activeSlot)
	elseif deps and deps.HUDController then
		deps.HUDController.UpdateHotbar(currentLoadout, activeSlot)
	end
end

function WeaponController.SetMenuOpen(open: boolean)
	isMenuOpen = open
	if open then
		isLmbDown = false
		isRmbDown = false
		medkitHealing = false
		deps.MovementController.SetAdsFOV(nil)
		deps.HUDController.SetSniperScope(false)
		deps.MovementController.SetChainsawCharging(false)
		Remotes.GetEvent("SetChainsawState"):FireServer(false)
	end
end

local function startReload()
	if isReloading then return end
	local spec = getActiveSpec()
	if spec.ProjectileType == "Melee" or spec.ProjectileType == "Utility" or spec.ReloadTime <= 0 then
		return
	end

	local ammo = getAmmo(spec.Id)
	if ammo.Mag >= spec.MagSize or ammo.Reserve <= 0 then
		return
	end

	isReloading = true
	reloadStartTime = os.clock()
	reloadDuration = if ammo.Mag == 0 and spec.EmptyReloadTime then spec.EmptyReloadTime else spec.ReloadTime

	task.spawn(function()
		local startId = spec.Id
		if spec.ShellByShellReload then
			-- Shotgun shell-by-shell reload (interruptible by shooting)
			while isReloading and getActiveWeaponId() == startId and ammo.Mag < spec.MagSize and ammo.Reserve > 0 do
				reloadStartTime = os.clock()
				reloadDuration = spec.ReloadTime
				task.wait(spec.ReloadTime)
				if not isReloading or getActiveWeaponId() ~= startId then break end
				ammo.Mag += 1
				ammo.Reserve -= 1
				updateHUDForActiveWeapon()
			end
			isReloading = false
			updateHUDForActiveWeapon()
		else
			task.wait(reloadDuration)
			if not isReloading or getActiveWeaponId() ~= startId then return end
			local needed = spec.MagSize - ammo.Mag
			local take = math.min(needed, ammo.Reserve)
			ammo.Mag += take
			ammo.Reserve -= take
			isReloading = false
			updateHUDForActiveWeapon()
		end
	end)
end

local function computeAimDirection(spec: WeaponsData.WeaponSpec, extraSpreadDeg: number?): (Vector3, Vector3)
	local cam = workspace.CurrentCamera
	assert(cam ~= nil)
	local origin = cam.CFrame.Position
	local baseDir = cam.CFrame.LookVector

	local isAds = isRmbDown and spec.CanADS == true
	local spreadDeg = if isAds then spec.AdsSpread else spec.HipSpread
	if extraSpreadDeg then
		spreadDeg += extraSpreadDeg
	end
	if not deps.MovementController.IsGrounded() then
		spreadDeg += 1.2
	end

	if spreadDeg > 0.01 then
		local rad = math.rad(spreadDeg)
		local rx = (math.random() - 0.5) * 2 * rad
		local ry = (math.random() - 0.5) * 2 * rad
		baseDir = (cam.CFrame * CFrame.Angles(rx, ry, 0)).LookVector
	end

	return origin, baseDir.Unit
end

local function fireSingleShot(spec: WeaponsData.WeaponSpec, chargeRatio: number?, extraSpread: number?)
	local ammo = getAmmo(spec.Id)

	-- Interrupt shotgun reload on fire
	if isReloading and spec.ShellByShellReload and ammo.Mag > 0 then
		isReloading = false
	end
	if isReloading then return end

	if spec.ProjectileType ~= "Melee" then
		if ammo.Mag <= 0 then
			startReload()
			return
		end
		ammo.Mag -= 1
	end

	local origin, dir = computeAimDirection(spec, extraSpread)
	Remotes.GetEvent("FireWeapon"):FireServer(spec.Id, origin, dir, chargeRatio)

	-- Recoil & ViewModel kick
	if spec.ProjectileType == "Melee" then
		swingProgress = 1.0
	else
		recoilOffset = Vector3.new(0, 0.08, 0.35)
		recoilPitch = math.min(recoilPitch + 0.14, 0.45)
	end

	updateHUDForActiveWeapon()

	if spec.ProjectileType ~= "Melee" and ammo.Mag <= 0 and ammo.Reserve > 0 then
		startReload()
	end
end

local function isLocalPlayerAlive(): boolean
	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	return hum ~= nil and hum.Health > 0
end

local function triggerWeaponFire()
	local spec = getActiveSpec()
	local now = os.clock()
	local prevFire = lastFireTimes[spec.Id] or 0
	if now - prevFire < spec.FireRate then return end

	-- Utility LMB handling
	if spec.Slot == "Utility" then
		local cdEnd = abilityCooldownEnd[spec.Id] or 0
		if now < cdEnd then return end
		local cam = workspace.CurrentCamera
		if not cam then return end

		if spec.Id == "Grenade" then
			grenadeCookStart = now
			return
		elseif spec.Id == "Medkit" then
			-- Full heal channel 4.5s (+70 HP)
			if medkitHealing then return end
			medkitHealing = true
			task.spawn(function()
				local startSlot = activeSlot
				local t0 = os.clock()
				while medkitHealing and activeSlot == startSlot and isLocalPlayerAlive() and (os.clock() - t0) < 4.5 do
					deps.HUDController.UpdateAbility("治療引導中 (+70 HP)...", (os.clock() - t0) / 4.5)
					task.wait(0.05)
				end
				if medkitHealing and activeSlot == startSlot and isLocalPlayerAlive() then
					local curCam = workspace.CurrentCamera
					if curCam then
						Remotes.GetEvent("UseAbility"):FireServer("Medkit", curCam.CFrame.Position, curCam.CFrame.LookVector, { Action = "FullHeal" })
						abilityCooldownEnd["Medkit"] = os.clock() + 45.0
					end
				end
				medkitHealing = false
			end)
			return
		else
			local ammo = getAmmo(spec.Id)
			if spec.UsesPerRound and ammo.Mag <= 0 then return end
			if spec.UsesPerRound then ammo.Mag -= 1 end
			lastFireTimes[spec.Id] = now
			abilityCooldownEnd[spec.Id] = now + (spec.AbilityCooldown or 1.0)
			Remotes.GetEvent("UseAbility"):FireServer(spec.Id, cam.CFrame.Position, cam.CFrame.LookVector, { Action = "Throw" })
			swingProgress = 1.0
			updateHUDForActiveWeapon()
			return
		end
	end

	-- Bow Charge
	if spec.FireMode == "Charge" then
		bowChargeStart = now
		return
	end

	-- Minigun SpinUp requirement
	if spec.Id == "Minigun" and minigunSpin < 1.0 then
		return
	end

	lastFireTimes[spec.Id] = now

	-- Burst weapons (BurstRifle 3-round, Daggers 2-round)
	if spec.FireMode == "Burst" and spec.BurstCount and spec.BurstInterval then
		task.spawn(function()
			local burstId = spec.Id
			for i = 1, spec.BurstCount do
				if getActiveWeaponId() ~= burstId then break end
				local ammo = getAmmo(burstId)
				if ammo.Mag <= 0 then break end
				fireSingleShot(spec, 1)
				if i < spec.BurstCount then
					task.wait(spec.BurstInterval)
				end
			end
		end)
		return
	end

	fireSingleShot(spec, 1)
end

local function triggerRightClickAction()
	local spec = getActiveSpec()
	local now = os.clock()
	local cam = workspace.CurrentCamera
	if not cam then return end

	-- Revolver Fan the Hammer (0.15s/shot dump remaining cylinder with 4.5 deg spread)
	if spec.Id == "Revolver" then
		local ammo = getAmmo("Revolver")
		if ammo.Mag <= 0 or isReloading then return end
		task.spawn(function()
			while isRmbDown and getActiveWeaponId() == "Revolver" and ammo.Mag > 0 and not isReloading do
				fireSingleShot(spec, 1, 4.5)
				task.wait(0.15)
			end
		end)
		return
	end

	-- Scythe Dash
	if spec.Id == "Scythe" then
		local cdEnd = abilityCooldownEnd["Scythe"] or 0
		if now < cdEnd then return end
		abilityCooldownEnd["Scythe"] = now + 4.0
		deps.MovementController.TriggerScytheDash()
		Remotes.GetEvent("UseAbility"):FireServer("Scythe", cam.CFrame.Position, cam.CFrame.LookVector, {})
		return
	end

	-- Katana Deflect (1.0s reflect, 4.0s CD)
	if spec.Id == "Katana" then
		local cdEnd = abilityCooldownEnd["Katana"] or 0
		if now < cdEnd then return end
		abilityCooldownEnd["Katana"] = now + 4.0
		isDeflecting = true
		Remotes.GetEvent("UseAbility"):FireServer("Katana", cam.CFrame.Position, cam.CFrame.LookVector, {})
		task.delay(1.0, function()
			isDeflecting = false
		end)
		return
	end

	-- Chainsaw Charge (hold RMB)
	if spec.Id == "Chainsaw" then
		deps.MovementController.SetChainsawCharging(true)
		Remotes.GetEvent("SetChainsawState"):FireServer(true)
		return
	end

	-- Trowel Build Wall
	if spec.Id == "Trowel" then
		local cdEnd = abilityCooldownEnd["Trowel"] or 0
		if now < cdEnd then return end
		abilityCooldownEnd["Trowel"] = now + 4.0
		Remotes.GetEvent("UseAbility"):FireServer("Trowel", cam.CFrame.Position, cam.CFrame.LookVector, {})
		swingProgress = 1.0
		return
	end

	-- Paintball Bomb
	if spec.Id == "PaintballGun" then
		local cdEnd = abilityCooldownEnd["PaintballGun"] or 0
		if now < cdEnd then return end
		abilityCooldownEnd["PaintballGun"] = now + 6.0
		Remotes.GetEvent("UseAbility"):FireServer("PaintballGun", cam.CFrame.Position, cam.CFrame.LookVector, {})
		return
	end

	-- Satchel Remote Detonate
	if spec.Id == "Satchel" then
		Remotes.GetEvent("UseAbility"):FireServer("Satchel", cam.CFrame.Position, cam.CFrame.LookVector, { Action = "Detonate" })
		return
	end

	-- Medkit Quick Heal (+25 HP in 0.6s)
	if spec.Id == "Medkit" then
		local cdEnd = abilityCooldownEnd["Medkit"] or 0
		if now < cdEnd then return end
		abilityCooldownEnd["Medkit"] = now + 20.0
		task.delay(0.6, function()
			local curCam = workspace.CurrentCamera
			if curCam and isLocalPlayerAlive() then
				Remotes.GetEvent("UseAbility"):FireServer("Medkit", curCam.CFrame.Position, curCam.CFrame.LookVector, { Action = "QuickHeal" })
			end
		end)
		return
	end
end

-- Client-side Visual Effects Renderer (Tracers, Explosions, Deflect, Dash, Heal)
local function spawnBeam(origin: Vector3, hitPos: Vector3, color: Color3, width: number, life: number)
	local dist = (hitPos - origin).Magnitude
	if dist < 0.1 then return end

	local p = Instance.new("Part")
	p.Name = "TracerVFX"
	p.Size = Vector3.new(width, width, dist)
	p.CFrame = CFrame.lookAt(origin, hitPos) * CFrame.new(0, 0, -dist * 0.5)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.2
	p.Parent = workspace

	task.delay(life, function()
		if p and p.Parent then p:Destroy() end
	end)
end

local function spawnSphereBurst(pos: Vector3, radius: number, color: Color3, life: number)
	local s = Instance.new("Part")
	s.Name = "BurstVFX"
	s.Shape = Enum.PartType.Ball
	s.Size = Vector3.new(2, 2, 2)
	s.Position = pos
	s.Anchored = true
	s.CanCollide = false
	s.CanQuery = false
	s.CanTouch = false
	s.Material = Enum.Material.Neon
	s.Color = color
	s.Transparency = 0.2
	s.Parent = workspace

	task.spawn(function()
		local steps = 10
		for i = 1, steps do
			if not s.Parent then break end
			local t = i / steps
			local sz = 2 + (radius * 2 - 2) * t
			s.Size = Vector3.new(sz, sz, sz)
			s.Transparency = 0.2 + t * 0.8
			task.wait(life / steps)
		end
		if s.Parent then s:Destroy() end
	end)
end

local function handleWeaponEffect(_shooterId: number, _weaponId: string, origin: Vector3, hitPos: Vector3, effectType: string, extra: any)
	local col = if type(extra) == "table" and typeof(extra.Color) == "Color3" then extra.Color else Config.Colors.TeamA

	if effectType == "BulletTracer" then
		spawnBeam(origin, hitPos, col, 0.12, 0.06)
	elseif effectType == "ArrowTracer" or effectType == "DaggerTracer" then
		spawnBeam(origin, hitPos, col, 0.18, 0.12)
	elseif effectType == "MeleeSlash" then
		spawnBeam(origin, hitPos, col, 0.25, 0.09)
	elseif effectType == "PaintballTracer" then
		local randCol = Color3.fromHSV(math.random(), 0.9, 1)
		spawnBeam(origin, hitPos, randCol, 0.22, 0.10)
		spawnSphereBurst(hitPos, 1.5, randCol, 0.25)
	elseif effectType == "FlareTracer" then
		spawnBeam(origin, hitPos, Color3.fromRGB(255, 110, 30), 0.24, 0.14)
	elseif effectType == "ShotgunBlast" and type(extra) == "table" and type(extra.Hits) == "table" then
		for _, pt in ipairs(extra.Hits) do
			if typeof(pt) == "Vector3" then
				spawnBeam(origin, pt, col, 0.09, 0.07)
			end
		end
	elseif effectType == "Explosion" then
		local rad = if type(extra) == "table" and type(extra.Radius) == "number" then extra.Radius else 14
		spawnSphereBurst(origin, rad, Color3.fromRGB(255, 130, 35), 0.35)
	elseif effectType == "PaintBomb" then
		spawnBeam(origin, hitPos, Color3.fromRGB(255, 70, 175), 0.3, 0.14)
		spawnSphereBurst(hitPos, 12, Color3.fromRGB(255, 70, 175), 0.35)
	elseif effectType == "Deflect" then
		spawnBeam(origin, hitPos, Config.Colors.Gold, 0.28, 0.14)
		spawnSphereBurst(origin, 4, Config.Colors.TeamA, 0.22)
	elseif effectType == "DeflectStance" then
		spawnSphereBurst(origin, 3.5, Config.Colors.TeamA, 0.25)
	elseif effectType == "DashTrail" then
		spawnBeam(origin, hitPos, Color3.fromRGB(175, 75, 255), 0.45, 0.22)
	elseif effectType == "ThrowArc" then
		spawnBeam(origin, hitPos, col, 0.16, 0.18)
	elseif effectType == "HealEffect" then
		spawnSphereBurst(origin, 5, Config.Colors.Success, 0.35)
	elseif effectType == "WarHorn" then
		spawnSphereBurst(origin, 18, Config.Colors.Gold, 0.4)
	elseif effectType == "FlashBangPop" then
		spawnSphereBurst(origin, 10, Color3.new(1, 1, 1), 0.25)
	end
end

function WeaponController.Init(weaponDeps: WeaponDeps)
	deps = weaponDeps

	Remotes.GetEvent("WeaponEffect").OnClientEvent:Connect(handleWeaponEffect)
	Remotes.GetEvent("StatusEffect").OnClientEvent:Connect(function(effType: string, dur: number)
		if effType == "WarHornBoost" then
			deps.MovementController.ApplyWarHornBoost(dur)
		end
		deps.HUDController.TriggerStatusEffect(effType, dur)
	end)

	-- Input Handlers
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or isMenuOpen then return end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isLmbDown = true
			triggerWeaponFire()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRmbDown = true
			local spec = getActiveSpec()
			if spec.CanADS then
				deps.MovementController.SetAdsFOV(spec.AdsFOV or Config.Movement.AdsFOV)
				if spec.Id == "Sniper" then
					deps.HUDController.SetSniperScope(true)
				end
			else
				triggerRightClickAction()
			end
		elseif input.KeyCode == Enum.KeyCode.One then
			WeaponController.EquipSlot(1)
		elseif input.KeyCode == Enum.KeyCode.Two then
			WeaponController.EquipSlot(2)
		elseif input.KeyCode == Enum.KeyCode.Three then
			WeaponController.EquipSlot(3)
		elseif input.KeyCode == Enum.KeyCode.Four then
			WeaponController.EquipSlot(4)
		elseif input.KeyCode == Enum.KeyCode.R then
			startReload()
		elseif input.KeyCode == Enum.KeyCode.F then
			-- Quick Melee
			local prev = activeSlot
			WeaponController.EquipSlot(3)
			triggerWeaponFire()
			task.delay(0.35, function()
				if activeSlot == 3 then
					WeaponController.EquipSlot(prev)
				end
			end)
		elseif input.KeyCode == Enum.KeyCode.G then
			-- Quick Utility
			local utilId = currentLoadout.Utility
			local cam = workspace.CurrentCamera
			if cam then
				if utilId == "Medkit" then
					local now = os.clock()
					if now >= (abilityCooldownEnd["Medkit"] or 0) then
						abilityCooldownEnd["Medkit"] = now + 20.0
						task.delay(0.6, function()
							local curCam = workspace.CurrentCamera
							if curCam and isLocalPlayerAlive() then
								Remotes.GetEvent("UseAbility"):FireServer("Medkit", curCam.CFrame.Position, curCam.CFrame.LookVector, { Action = "QuickHeal" })
							end
						end)
					end
				else
					local prev = activeSlot
					WeaponController.EquipSlot(4)
					triggerWeaponFire()
					if utilId == "Grenade" and grenadeCookStart then
						grenadeCookStart = nil
						abilityCooldownEnd["Grenade"] = os.clock() + 30.0
						Remotes.GetEvent("UseAbility"):FireServer("Grenade", cam.CFrame.Position, cam.CFrame.LookVector, { CookTime = 0 })
					end
					task.delay(0.3, function()
						if activeSlot == 4 then
							WeaponController.EquipSlot(prev)
						end
					end)
				end
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isLmbDown = false
			-- Release Bow Charge
			if bowChargeStart then
				local spec = getActiveSpec()
				local ratio = math.clamp((os.clock() - bowChargeStart) / (spec.ChargeTime or 1.8), 0, 1)
				bowChargeStart = nil
				if spec.Id == "Bow" then
					lastFireTimes["Bow"] = os.clock()
					fireSingleShot(spec, ratio)
				end
			end
			-- Release Cooked Grenade
			if grenadeCookStart then
				local cookTime = os.clock() - grenadeCookStart
				grenadeCookStart = nil
				local cam = workspace.CurrentCamera
				if cam then
					abilityCooldownEnd["Grenade"] = os.clock() + 30.0
					Remotes.GetEvent("UseAbility"):FireServer("Grenade", cam.CFrame.Position, cam.CFrame.LookVector, { CookTime = cookTime })
					swingProgress = 1.0
				end
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRmbDown = false
			deps.MovementController.SetAdsFOV(nil)
			deps.HUDController.SetSniperScope(false)
			deps.MovementController.SetChainsawCharging(false)
			Remotes.GetEvent("SetChainsawState"):FireServer(false)
		end
	end)

	-- RenderStepped loop: ViewModel positioning, Auto-fire, Minigun SpinUp, Crosshair Spread & Ability HUD
	RunService.RenderStepped:Connect(function(dt: number)
		local cam = workspace.CurrentCamera
		if not cam then return end
		local spec = getActiveSpec()
		local now = os.clock()

		-- Minigun spinup & firing slowdown logic
		if spec.Id == "Minigun" and (isLmbDown or isRmbDown) and not isMenuOpen then
			minigunSpin = math.min(1, minigunSpin + dt / (spec.SpinUpTime or 0.8))
			if isLmbDown and minigunSpin >= 1 then
				if not minigunSlowApplied then
					minigunSlowApplied = true
					deps.MovementController.SetWeaponModifiers(spec.FiringMoveSpeedMod or -0.50, 0)
				end
			elseif minigunSlowApplied then
				minigunSlowApplied = false
				deps.MovementController.SetWeaponModifiers(spec.MoveSpeedMod, spec.DoubleJumps or 0)
			end
		else
			minigunSpin = math.max(0, minigunSpin - dt * 1.5)
			if minigunSlowApplied then
				minigunSlowApplied = false
				deps.MovementController.SetWeaponModifiers(spec.MoveSpeedMod, spec.DoubleJumps or 0)
			end
		end

		-- Continuous Auto-Fire
		if isLmbDown and not isMenuOpen and spec.FireMode == "Auto" then
			triggerWeaponFire()
		end

		-- Dynamic Crosshair Spread
		local speed = deps.MovementController.GetCurrentSpeed()
		local baseGap = 7 + (spec.HipSpread * 1.5) + (speed * 0.28) + (recoilPitch * 22)
		if isRmbDown and spec.CanADS then
			baseGap = 4 + spec.AdsSpread * 1.2
		end
		deps.HUDController.SetCrosshairSpread(baseGap)

		-- Reload progress bar update
		if isReloading and reloadDuration > 0 then
			local ammo = getAmmo(spec.Id)
			deps.HUDController.UpdateAmmo(spec.Name, ammo.Mag, ammo.Reserve, (now - reloadStartTime) / reloadDuration)
		end

		-- Ability Cooldown HUD
		local cdEnd = abilityCooldownEnd[spec.Id] or 0
		local cdTotal = spec.AbilityCooldown or 4.0
		if spec.Id == "Minigun" then
			deps.HUDController.UpdateAbility(string.format("SPIN-UP: %d%%", math.floor(minigunSpin * 100)), minigunSpin)
		elseif bowChargeStart then
			local ch = math.clamp((now - bowChargeStart) / (spec.ChargeTime or 1.8), 0, 1)
			deps.HUDController.UpdateAbility(string.format("BOW CHARGE: %d%%", math.floor(ch * 100)), ch)
		elseif not medkitHealing then
			local rem = math.max(0, cdEnd - now)
			local ratio = if rem <= 0 then 1 else math.clamp(1 - (rem / cdTotal), 0, 1)
			local label = if rem > 0
				then string.format("%s 冷卻 %.1fs", spec.SpecialAbility or "技能", rem)
				else string.format("%s [RMB] 就緒", spec.SpecialAbility or "ADS")
			deps.HUDController.UpdateAbility(label, ratio)
		end

		-- Update First-Person ViewModel Transform
		if viewModel and viewModel.PrimaryPart then
			-- Hide ViewModel while scoped in with Sniper
			local hideVM = (spec.Id == "Sniper" and isRmbDown)
			for _, p in ipairs(viewModel:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Transparency = if hideVM then 1 else 0
				end
			end

			recoilOffset = recoilOffset:Lerp(Vector3.zero, math.min(1, dt * 14))
			recoilPitch = recoilPitch + (0 - recoilPitch) * math.min(1, dt * 12)
			swingProgress = math.max(0, swingProgress - dt * 4.5)
			equipProgress = math.max(0, equipProgress - dt * 5.0)

			bobTimer += dt * (if speed > 3 then 9 else 2)
			local bobX = math.cos(bobTimer) * (if speed > 3 then 0.04 else 0.008)
			local bobY = math.abs(math.sin(bobTimer)) * (if speed > 3 then 0.04 else 0.008)

			local baseOffset = if isRmbDown and spec.CanADS
				then Vector3.new(0, -0.42, -1.35)
				else Vector3.new(0.85, -0.68, -1.65)

			local swingCF = CFrame.Angles(math.rad(-swingProgress * 55), math.rad(swingProgress * 35), 0)
			local deflectCF = if isDeflecting then CFrame.new(-0.55, 0.25, 0.2) * CFrame.Angles(0, math.rad(75), math.rad(35)) else CFrame.identity
			local reloadCF = if isReloading then CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-32), 0, 0) else CFrame.identity
			local equipCF = CFrame.new(0, -equipProgress * 0.7, 0)

			local bodyCF = cam.CFrame
				* CFrame.new(baseOffset + recoilOffset + Vector3.new(bobX, -bobY, 0))
				* equipCF
				* reloadCF
				* deflectCF
				* swingCF
				* CFrame.Angles(recoilPitch, 0, 0)

			local body = viewModel.PrimaryPart
			body.CFrame = bodyCF

			local accent = viewModel:FindFirstChild("Accent")
			if accent and accent:IsA("BasePart") then
				accent.CFrame = bodyCF * CFrame.new(0, spec.ModelSize.Y * 0.35, -spec.ModelSize.Z * 0.08)
			end
			local hand = viewModel:FindFirstChild("RightHand")
			if hand and hand:IsA("BasePart") then
				hand.CFrame = bodyCF * CFrame.new(0.05, -spec.ModelSize.Y * 0.45, spec.ModelSize.Z * 0.25)
			end
		end
	end)

	WeaponController.EquipSlot(1)
end

return WeaponController
