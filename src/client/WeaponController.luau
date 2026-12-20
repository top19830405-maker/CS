--!strict
-- First-person procedural ViewModel, firing/burst/charge/ADS/reload/melee/utility controls, and client visual effects

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local SkinsData = require(Shared:WaitForChild("SkinsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local WeaponController = {}

type WeaponDeps = {
	MovementController: any,
	HUDController: any,
	SoundController: any?,
}

local deps: WeaponDeps
local localPlayer = Players.LocalPlayer

-- Loadout, Skin & Ammo State
local currentLoadout = {
	Primary = Config.DefaultLoadout.Primary,
	Secondary = Config.DefaultLoadout.Secondary,
	Melee = Config.DefaultLoadout.Melee,
	Utility = Config.DefaultLoadout.Utility,
}
local currentSkinId = "CyberCyan"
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
local minigunBarrelAngle = 0
local minigunSlowApplied = false
local isDeflecting = false
local medkitHealing = false

-- ViewModel & animation offsets
type VMSubPart = {
	Part: BasePart,
	Offset: CFrame,
	Role: string, -- "Primary" | "Secondary" | "Accent" | "Hand" | "Muzzle" | "Barrel"
	SpinOffset: Vector3?,
}
local viewModel: Model? = nil
local vmParts: { VMSubPart } = {}
local muzzleFlashPart: BasePart? = nil
local muzzleLight: PointLight? = nil
local muzzleFlashUntil = 0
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

local function getCurrentSkin(): SkinsData.SkinSpec
	return SkinsData.Get(currentSkinId) or SkinsData.Skins.Default
end

local function triggerMuzzleFlash()
	muzzleFlashUntil = os.clock() + 0.045
	if muzzleFlashPart then
		muzzleFlashPart.Transparency = 0.1
	end
	if muzzleLight then
		muzzleLight.Enabled = true
	end
end

-- Build a detailed multi-part procedural 3D ViewModel per weapon with active Skin wrap
local function rebuildViewModel(spec: WeaponsData.WeaponSpec)
	if viewModel then
		viewModel:Destroy()
		viewModel = nil
	end
	table.clear(vmParts)
	muzzleFlashPart = nil
	muzzleLight = nil

	local cam = workspace.CurrentCamera
	if not cam then return end

	local skin = getCurrentSkin()
	local useSkin = (skin.Id ~= "Default")
	local colPrimary = if useSkin then skin.PrimaryColor else spec.Color
	local colSecondary = if useSkin then skin.SecondaryColor else Color3.fromRGB(26, 30, 38)
	local colAccent = if useSkin then skin.AccentColor else spec.AccentColor
	local matPrimary = if useSkin then skin.Material else Enum.Material.SmoothPlastic
	local matAccent = if useSkin then skin.AccentMaterial else Enum.Material.Neon
	local refl = if useSkin then skin.Reflectance else 0.08

	local vm = Instance.new("Model")
	vm.Name = "RIVALS_ViewModel"

	local function addPart(
		name: string,
		size: Vector3,
		offset: CFrame,
		role: string,
		colorOverride: Color3?,
		matOverride: Enum.Material?,
		shape: Enum.PartType?,
		spinOffset: Vector3?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		if shape then
			p.Shape = shape
		end
		if role == "Primary" then
			p.Color = colorOverride or colPrimary
			p.Material = matOverride or matPrimary
			p.Reflectance = refl
		elseif role == "Secondary" then
			p.Color = colorOverride or colSecondary
			p.Material = matOverride or Enum.Material.Metal
			p.Reflectance = refl * 0.5
		elseif role == "Accent" then
			p.Color = colorOverride or colAccent
			p.Material = matOverride or matAccent
		elseif role == "Hand" then
			p.Color = colorOverride or Color3.fromRGB(232, 194, 158)
			p.Material = Enum.Material.SmoothPlastic
		elseif role == "Muzzle" then
			p.Color = colorOverride or Color3.fromRGB(255, 225, 110)
			p.Material = Enum.Material.Neon
			p.Transparency = 1
		else
			p.Color = colorOverride or colSecondary
			p.Material = matOverride or Enum.Material.Metal
			p.Reflectance = refl * 0.6
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = vm
		table.insert(vmParts, { Part = p, Offset = offset, Role = role, SpinOffset = spinOffset })
		return p
	end

	-- Invisible root pivot anchor
	local rootAnchor = addPart("RootPivot", Vector3.new(0.1, 0.1, 0.1), CFrame.identity, "Secondary")
	rootAnchor.Transparency = 1

	local id = spec.Id
	local addMuzzleAt: Vector3? = nil

	if id == "Sniper" then
		-- Receiver, long barrel, scope tube, glowing lenses, stock, bolt, bipod
		addPart("Receiver", Vector3.new(0.32, 0.36, 1.5), CFrame.new(0, 0, 0), "Primary")
		addPart("Stock", Vector3.new(0.28, 0.34, 1.0), CFrame.new(0, -0.04, 1.15), "Secondary")
		addPart("Barrel", Vector3.new(0.14, 0.14, 2.2), CFrame.new(0, 0.06, -1.75), "Secondary")
		addPart("MuzzleBrake", Vector3.new(0.22, 0.22, 0.32), CFrame.new(0, 0.06, -2.9), "Accent")
		addPart("ScopeTube", Vector3.new(0.22, 0.22, 1.15), CFrame.new(0, 0.34, -0.15) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, nil, Enum.PartType.Cylinder)
		addPart("ScopeLens", Vector3.new(0.18, 0.18, 0.08), CFrame.new(0, 0.34, -0.74), "Accent")
		addPart("RailStripe", Vector3.new(0.34, 0.06, 1.35), CFrame.new(0, 0.12, -0.05), "Accent")
		addPart("Mag", Vector3.new(0.22, 0.42, 0.38), CFrame.new(0, -0.34, -0.15), "Secondary")
		addPart("Grip", Vector3.new(0.22, 0.44, 0.24), CFrame.new(0, -0.32, 0.55) * CFrame.Angles(math.rad(-20), 0, 0), "Secondary")
		addMuzzleAt = Vector3.new(0, 0.06, -3.15)
	elseif id == "Shotgun" then
		addPart("Receiver", Vector3.new(0.34, 0.36, 1.25), CFrame.new(0, 0, 0.1), "Primary")
		addPart("Stock", Vector3.new(0.28, 0.34, 0.9), CFrame.new(0, -0.08, 1.05) * CFrame.Angles(math.rad(-8), 0, 0), "Secondary")
		addPart("BarrelTop", Vector3.new(0.18, 0.18, 1.55), CFrame.new(0, 0.10, -1.2), "Secondary")
		addPart("TubeBottom", Vector3.new(0.14, 0.14, 1.35), CFrame.new(0, -0.06, -1.1), "Secondary")
		addPart("Pump", Vector3.new(0.30, 0.26, 0.72), CFrame.new(0, -0.08, -1.05), "Primary")
		addPart("NeonStrip", Vector3.new(0.36, 0.06, 0.9), CFrame.new(0, 0.12, 0.05), "Accent")
		addPart("Grip", Vector3.new(0.22, 0.42, 0.24), CFrame.new(0, -0.30, 0.55) * CFrame.Angles(math.rad(-22), 0, 0), "Secondary")
		addMuzzleAt = Vector3.new(0, 0.10, -2.05)
	elseif id == "Minigun" then
		addPart("MotorHousing", Vector3.new(0.68, 0.62, 1.15), CFrame.new(0, -0.1, 0.2), "Primary")
		addPart("AmmoDrum", Vector3.new(0.62, 0.56, 0.62), CFrame.new(-0.25, -0.45, 0.1), "Secondary")
		addPart("CarryHandle", Vector3.new(0.12, 0.12, 0.85), CFrame.new(0, 0.38, 0.15), "Accent")
		-- 3 spinning barrels
		for i = 0, 2 do
			local ang = math.rad(i * 120)
			local ox, oy = math.cos(ang) * 0.17, math.sin(ang) * 0.17
			addPart("Barrel_" .. i, Vector3.new(0.12, 0.12, 1.95), CFrame.new(ox, -0.08 + oy, -1.3), "Barrel", nil, Enum.Material.Metal, nil, Vector3.new(ox, oy, -1.3))
		end
		addPart("BarrelClamp", Vector3.new(0.48, 0.48, 0.14), CFrame.new(0, -0.08, -1.85), "Accent")
		addMuzzleAt = Vector3.new(0, -0.08, -2.38)
	elseif id == "AssaultRifle" or id == "BurstRifle" or id == "PaintballGun" then
		addPart("Receiver", Vector3.new(0.32, 0.36, 1.35), CFrame.new(0, 0, 0), "Primary")
		addPart("Handguard", Vector3.new(0.30, 0.30, 0.85), CFrame.new(0, 0.02, -0.95), "Primary")
		addPart("Barrel", Vector3.new(0.14, 0.14, 0.75), CFrame.new(0, 0.05, -1.65), "Secondary")
		addPart("MuzzleTip", Vector3.new(0.18, 0.18, 0.22), CFrame.new(0, 0.05, -2.05), "Accent")
		addPart("Stock", Vector3.new(0.24, 0.32, 0.82), CFrame.new(0, -0.04, 1.0), "Secondary")
		addPart("Mag", Vector3.new(0.20, 0.56, 0.28), CFrame.new(0, -0.40, -0.25) * CFrame.Angles(math.rad(12), 0, 0), "Secondary")
		addPart("Grip", Vector3.new(0.20, 0.42, 0.22), CFrame.new(0, -0.32, 0.42) * CFrame.Angles(math.rad(-20), 0, 0), "Secondary")
		-- Red-dot optic sight
		addPart("OpticFrame", Vector3.new(0.24, 0.22, 0.34), CFrame.new(0, 0.28, 0.08), "Secondary")
		addPart("OpticDot", Vector3.new(0.05, 0.05, 0.05), CFrame.new(0, 0.29, 0.08), "Accent")
		addPart("SideStrip", Vector3.new(0.34, 0.06, 1.2), CFrame.new(0, 0.08, -0.25), "Accent")
		if id == "PaintballGun" then
			addPart("Hopper", Vector3.new(0.36, 0.36, 0.44), CFrame.new(0.16, 0.34, -0.35), "Accent", nil, nil, Enum.PartType.Ball)
		end
		addMuzzleAt = Vector3.new(0, 0.05, -2.25)
	elseif id == "Handgun" or id == "Revolver" or id == "Uzi" or id == "FlareGun" then
		local slideLen = if id == "Uzi" then 1.05 elseif id == "Revolver" then 0.95 else 0.88
		addPart("Slide", Vector3.new(0.22, 0.24, slideLen), CFrame.new(0, 0.08, -0.15), "Primary")
		addPart("Frame", Vector3.new(0.20, 0.16, slideLen * 0.82), CFrame.new(0, -0.06, -0.08), "Secondary")
		addPart("Grip", Vector3.new(0.20, 0.46, 0.24), CFrame.new(0, -0.30, 0.20) * CFrame.Angles(math.rad(-18), 0, 0), "Secondary")
		addPart("AccentRail", Vector3.new(0.24, 0.05, slideLen * 0.75), CFrame.new(0, 0.14, -0.15), "Accent")
		if id == "Revolver" then
			addPart("Cylinder", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, 0.04, 0.02), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		elseif id == "Uzi" then
			addPart("ExtMag", Vector3.new(0.15, 0.64, 0.18), CFrame.new(0, -0.45, 0.18), "Secondary")
		end
		addMuzzleAt = Vector3.new(0, 0.08, -0.15 - slideLen * 0.5 - 0.12)
	elseif id == "Bow" then
		addPart("Riser", Vector3.new(0.16, 0.55, 0.18), CFrame.new(-0.15, 0, -0.35), "Primary")
		addPart("UpperLimb", Vector3.new(0.12, 0.85, 0.14), CFrame.new(-0.15, 0.62, -0.18) * CFrame.Angles(math.rad(-22), 0, 0), "Primary")
		addPart("LowerLimb", Vector3.new(0.12, 0.85, 0.14), CFrame.new(-0.15, -0.62, -0.18) * CFrame.Angles(math.rad(22), 0, 0), "Primary")
		addPart("BowString", Vector3.new(0.03, 1.85, 0.03), CFrame.new(-0.15, 0, 0.06), "Accent")
		addPart("ArrowShaft", Vector3.new(0.05, 0.05, 1.45), CFrame.new(-0.12, 0.06, -0.45), "Secondary")
		addPart("ArrowTip", Vector3.new(0.12, 0.12, 0.22), CFrame.new(-0.12, 0.06, -1.22), "Accent")
	elseif id == "Daggers" then
		addPart("BladeR", Vector3.new(0.08, 0.18, 0.95), CFrame.new(0.12, 0.05, -0.35), "Accent")
		addPart("HiltR", Vector3.new(0.14, 0.14, 0.34), CFrame.new(0.12, 0.05, 0.28), "Primary")
		addPart("BladeL", Vector3.new(0.08, 0.18, 0.95), CFrame.new(-1.35, 0.05, -0.25), "Accent")
		addPart("HiltL", Vector3.new(0.14, 0.14, 0.34), CFrame.new(-1.35, 0.05, 0.38), "Primary")
	elseif id == "Katana" then
		addPart("Handle", Vector3.new(0.14, 0.16, 0.65), CFrame.new(0, -0.1, 0.45), "Secondary")
		addPart("TsubaGuard", Vector3.new(0.32, 0.32, 0.08), CFrame.new(0, -0.1, 0.10), "Accent")
		addPart("BladeCore", Vector3.new(0.06, 0.18, 2.25), CFrame.new(0, -0.06, -1.05), "Primary")
		addPart("BladeEdge", Vector3.new(0.08, 0.06, 2.28), CFrame.new(0, 0.04, -1.06), "Accent")
	elseif id == "Scythe" then
		addPart("Pole", Vector3.new(0.14, 0.14, 2.55), CFrame.new(0, -0.15, -0.35), "Secondary")
		addPart("ScytheBlade1", Vector3.new(1.05, 0.26, 0.12), CFrame.new(-0.48, 0.05, -1.55) * CFrame.Angles(0, math.rad(18), 0), "Primary")
		addPart("ScytheEdge", Vector3.new(1.12, 0.10, 0.14), CFrame.new(-0.50, 0.16, -1.56) * CFrame.Angles(0, math.rad(18), 0), "Accent")
	elseif id == "Chainsaw" then
		addPart("EngineBody", Vector3.new(0.48, 0.44, 0.85), CFrame.new(0, -0.08, 0.25), "Primary")
		addPart("TopBar", Vector3.new(0.46, 0.08, 0.10), CFrame.new(0, 0.22, 0.2), "Secondary")
		addPart("GuideBar", Vector3.new(0.12, 0.32, 1.55), CFrame.new(0, -0.05, -0.92), "Secondary")
		addPart("SawChain", Vector3.new(0.15, 0.36, 1.60), CFrame.new(0, -0.05, -0.92), "Accent")
	elseif id == "Fists" then
		addPart("RightGlove", Vector3.new(0.42, 0.42, 0.52), CFrame.new(0.08, -0.05, -0.15), "Primary")
		addPart("RightKnuckle", Vector3.new(0.44, 0.12, 0.16), CFrame.new(0.08, 0.06, -0.38), "Accent")
		addPart("LeftGlove", Vector3.new(0.42, 0.42, 0.52), CFrame.new(-1.55, -0.05, -0.05), "Primary")
		addPart("LeftKnuckle", Vector3.new(0.44, 0.12, 0.16), CFrame.new(-1.55, 0.06, -0.28), "Accent")
	elseif id == "Trowel" then
		addPart("WoodGrip", Vector3.new(0.16, 0.16, 0.52), CFrame.new(0, -0.1, 0.28), "Secondary", Color3.fromRGB(130, 88, 52), Enum.Material.Wood)
		addPart("Neck", Vector3.new(0.10, 0.10, 0.25), CFrame.new(0, -0.05, -0.08), "Secondary")
		addPart("TrowelBlade", Vector3.new(0.48, 0.08, 0.72), CFrame.new(0, -0.04, -0.52), "Primary")
		addPart("BladeTrim", Vector3.new(0.50, 0.09, 0.10), CFrame.new(0, -0.04, -0.84), "Accent")
	elseif id == "Medkit" then
		addPart("MedBox", Vector3.new(0.68, 0.52, 0.36), CFrame.new(0, -0.05, -0.15), "Primary", Color3.fromRGB(240, 244, 248))
		addPart("CrossH", Vector3.new(0.32, 0.10, 0.38), CFrame.new(0, -0.05, -0.15), "Accent", Color3.fromRGB(255, 56, 72))
		addPart("CrossV", Vector3.new(0.10, 0.32, 0.38), CFrame.new(0, -0.05, -0.15), "Accent", Color3.fromRGB(255, 56, 72))
	elseif id == "Satchel" then
		addPart("C4Pack", Vector3.new(0.56, 0.24, 0.44), CFrame.new(0, -0.08, -0.15), "Primary")
		addPart("C4Led", Vector3.new(0.12, 0.08, 0.12), CFrame.new(0.12, 0.06, -0.15), "Accent", Color3.fromRGB(255, 45, 55))
	elseif id == "WarHorn" then
		addPart("HornBase", Vector3.new(0.24, 0.24, 0.55), CFrame.new(0, -0.05, 0.1), "Primary")
		addPart("HornBell", Vector3.new(0.48, 0.48, 0.45), CFrame.new(0, 0.08, -0.35), "Accent")
	else
		-- Grenade / Flashbang / SmokeGrenade / Molotov
		addPart("Canister", Vector3.new(0.36, 0.52, 0.36), CFrame.new(0, -0.04, -0.15), "Primary", nil, nil, Enum.PartType.Cylinder)
		addPart("Band", Vector3.new(0.38, 0.12, 0.38), CFrame.new(0, 0.04, -0.15), "Accent")
		addPart("Cap", Vector3.new(0.18, 0.14, 0.18), CFrame.new(0, 0.28, -0.15), "Secondary")
	end

	-- Right Hand + Tactical Sleeve (skip for dual-glove Fists)
	if id ~= "Fists" then
		addPart("RightHand", Vector3.new(0.30, 0.30, 0.52), CFrame.new(0.06, -0.34, 0.42), "Hand")
		addPart("RightSleeve", Vector3.new(0.34, 0.34, 0.55), CFrame.new(0.10, -0.44, 0.90), "Secondary")
		-- Support Left Hand for 2-handed rifles/shotgun/sniper/minigun
		if id == "AssaultRifle" or id == "BurstRifle" or id == "Sniper" or id == "Shotgun" or id == "Minigun" or id == "PaintballGun" then
			addPart("LeftHand", Vector3.new(0.28, 0.28, 0.48), CFrame.new(-0.22, -0.22, -0.82), "Hand")
		end
	end

	-- Muzzle Flash Part + PointLight for firearms
	if addMuzzleAt then
		local mf = addPart("MuzzleFlash", Vector3.new(0.55, 0.55, 0.55), CFrame.new(addMuzzleAt), "Muzzle", Color3.fromRGB(255, 225, 110), Enum.Material.Neon, Enum.PartType.Ball)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 95)
		light.Brightness = 3.5
		light.Range = 12
		light.Enabled = false
		light.Parent = mf
		muzzleFlashPart = mf
		muzzleLight = light
	end

	vm.PrimaryPart = rootAnchor
	vm.Parent = cam
	viewModel = vm
end

function WeaponController.SetSkin(skinId: string)
	if type(skinId) ~= "string" or not SkinsData.Get(skinId) then return end
	if currentSkinId == skinId then return end
	currentSkinId = skinId
	local spec = getActiveSpec()
	rebuildViewModel(spec)
	if deps and deps.HUDController then
		deps.HUDController.UpdateHotbar(currentLoadout, activeSlot, currentSkinId)
	end
end

local function updateHUDForActiveWeapon()
	local spec = getActiveSpec()
	local ammo = getAmmo(spec.Id)
	local relProg = if isReloading and reloadDuration > 0
		then math.clamp((os.clock() - reloadStartTime) / reloadDuration, 0, 1)
		else nil

	deps.HUDController.UpdateAmmo(spec.Name, ammo.Mag, ammo.Reserve, relProg)
	deps.HUDController.UpdateHotbar(currentLoadout, activeSlot, currentSkinId)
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
	if deps.SoundController then
		deps.SoundController.Play("Equip")
	end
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
		deps.HUDController.UpdateHotbar(currentLoadout, activeSlot, currentSkinId)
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
	if deps.SoundController then
		deps.SoundController.Play("ReloadStart")
	end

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
				if deps.SoundController then deps.SoundController.Play("ReloadDone", 0.7) end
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
			if deps.SoundController then deps.SoundController.Play("ReloadDone") end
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

	-- Recoil, Muzzle Flash & Audio
	if spec.ProjectileType == "Melee" then
		swingProgress = 1.0
		if deps.SoundController then deps.SoundController.Play("MeleeSwing") end
	else
		recoilOffset = Vector3.new(0, 0.08, 0.35)
		recoilPitch = math.min(recoilPitch + 0.14, 0.45)
		triggerMuzzleFlash()
		if deps.SoundController then deps.SoundController.PlayWeaponFire(spec.Id) end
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

local function handleWeaponEffect(shooterId: number, weaponId: string, origin: Vector3, hitPos: Vector3, effectType: string, extra: any)
	local col = if type(extra) == "table" and typeof(extra.Color) == "Color3" then extra.Color else Config.Colors.TeamA

	local isOtherShooter = (shooterId ~= localPlayer.UserId)
	local sfx = deps and deps.SoundController

	if effectType == "BulletTracer" then
		spawnBeam(origin, hitPos, col, 0.12, 0.06)
		if isOtherShooter and sfx then sfx.PlayWeaponFireAt(weaponId, origin, 0.75) end
	elseif effectType == "ArrowTracer" or effectType == "DaggerTracer" then
		spawnBeam(origin, hitPos, col, 0.18, 0.12)
		if isOtherShooter and sfx then sfx.PlayWeaponFireAt(weaponId, origin, 0.7) end
	elseif effectType == "MeleeSlash" then
		spawnBeam(origin, hitPos, col, 0.25, 0.09)
		if isOtherShooter and sfx then sfx.PlayAt("MeleeSwing", origin, 0.7) end
	elseif effectType == "PaintballTracer" then
		local randCol = Color3.fromHSV(math.random(), 0.9, 1)
		spawnBeam(origin, hitPos, randCol, 0.22, 0.10)
		spawnSphereBurst(hitPos, 1.5, randCol, 0.25)
		if isOtherShooter and sfx then sfx.PlayWeaponFireAt(weaponId, origin, 0.7) end
	elseif effectType == "FlareTracer" then
		spawnBeam(origin, hitPos, Color3.fromRGB(255, 110, 30), 0.24, 0.14)
		if isOtherShooter and sfx then sfx.PlayWeaponFireAt(weaponId, origin, 0.8) end
	elseif effectType == "ShotgunBlast" and type(extra) == "table" and type(extra.Hits) == "table" then
		for _, pt in ipairs(extra.Hits) do
			if typeof(pt) == "Vector3" then
				spawnBeam(origin, pt, col, 0.09, 0.07)
			end
		end
		if isOtherShooter and sfx then sfx.PlayWeaponFireAt(weaponId, origin, 0.8) end
	elseif effectType == "Explosion" then
		local rad = if type(extra) == "table" and type(extra.Radius) == "number" then extra.Radius else 14
		spawnSphereBurst(origin, rad, Color3.fromRGB(255, 130, 35), 0.35)
		if sfx then sfx.PlayAt("Explosion", origin, 1.0) end
	elseif effectType == "PaintBomb" then
		spawnBeam(origin, hitPos, Color3.fromRGB(255, 70, 175), 0.3, 0.14)
		spawnSphereBurst(hitPos, 12, Color3.fromRGB(255, 70, 175), 0.35)
		if sfx then sfx.PlayAt("Explosion", hitPos, 0.65) end
	elseif effectType == "Deflect" then
		spawnBeam(origin, hitPos, Config.Colors.Gold, 0.28, 0.14)
		spawnSphereBurst(origin, 4, Config.Colors.TeamA, 0.22)
		if sfx then sfx.PlayAt("Deflect", origin, 1.0) end
	elseif effectType == "DeflectStance" then
		spawnSphereBurst(origin, 3.5, Config.Colors.TeamA, 0.25)
		if sfx then sfx.PlayAt("Deflect", origin, 0.55) end
	elseif effectType == "DashTrail" then
		spawnBeam(origin, hitPos, Color3.fromRGB(175, 75, 255), 0.45, 0.22)
		if isOtherShooter and sfx then sfx.PlayAt("Dash", origin, 0.75) end
	elseif effectType == "ThrowArc" then
		spawnBeam(origin, hitPos, col, 0.16, 0.18)
		if sfx then sfx.PlayAt("MeleeSwing", origin, 0.55) end
	elseif effectType == "HealEffect" then
		spawnSphereBurst(origin, 5, Config.Colors.Success, 0.35)
		if sfx then sfx.PlayAt("Heal", origin, 0.9) end
	elseif effectType == "WarHorn" then
		spawnSphereBurst(origin, 18, Config.Colors.Gold, 0.4)
		if sfx then sfx.PlayAt("WarHorn", origin, 1.0) end
	elseif effectType == "FlashBangPop" then
		spawnSphereBurst(origin, 10, Color3.new(1, 1, 1), 0.25)
		if sfx then sfx.PlayAt("Flashbang", origin, 0.9) end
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

		-- Update First-Person Multi-Part ViewModel Transform
		if viewModel and viewModel.PrimaryPart then
			local hideVM = (spec.Id == "Sniper" and isRmbDown)
			local showMuzzle = (not hideVM) and (now < muzzleFlashUntil)
			if muzzleLight then
				muzzleLight.Enabled = showMuzzle
			end

			recoilOffset = recoilOffset:Lerp(Vector3.zero, math.min(1, dt * 14))
			recoilPitch = recoilPitch + (0 - recoilPitch) * math.min(1, dt * 12)
			swingProgress = math.max(0, swingProgress - dt * 4.5)
			equipProgress = math.max(0, equipProgress - dt * 5.0)
			if spec.Id == "Minigun" and minigunSpin > 0.01 then
				minigunBarrelAngle += dt * (4 + minigunSpin * 26)
			end

			bobTimer += dt * (if speed > 3 then 9 else 2)
			local bobX = math.cos(bobTimer) * (if speed > 3 then 0.04 else 0.008)
			local bobY = math.abs(math.sin(bobTimer)) * (if speed > 3 then 0.04 else 0.008)

			local baseOffset = if isRmbDown and spec.CanADS
				then Vector3.new(0, -0.36, -1.25)
				else Vector3.new(0.82, -0.66, -1.62)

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

			local skin = getCurrentSkin()
			local pulseAlpha = if skin.AnimatedPulse and skin.PulseColor then (math.sin(now * 3.5) * 0.5 + 0.5) else nil

			for _, item in ipairs(vmParts) do
				local part = item.Part
				if not part.Parent then continue end
				if part.Name == "RootPivot" then
					part.CFrame = bodyCF
					part.Transparency = 1
				elseif item.Role == "Muzzle" then
					part.CFrame = bodyCF * item.Offset * CFrame.Angles(0, 0, now * 35)
					part.Transparency = if showMuzzle then 0.1 else 1
				elseif item.Role == "Barrel" and item.SpinOffset then
					local so = item.SpinOffset
					local cosA, sinA = math.cos(minigunBarrelAngle), math.sin(minigunBarrelAngle)
					local rx = so.X * cosA - so.Y * sinA
					local ry = so.X * sinA + so.Y * cosA
					part.CFrame = bodyCF * CFrame.new(rx, -0.08 + ry, so.Z)
					part.Transparency = if hideVM then 1 else 0
				else
					part.CFrame = bodyCF * item.Offset
					part.Transparency = if hideVM then 1 else 0
					if pulseAlpha and item.Role == "Accent" and skin.PulseColor then
						part.Color = skin.AccentColor:Lerp(skin.PulseColor, pulseAlpha)
					end
				end
			end
		end
	end)

	WeaponController.EquipSlot(1)
end

return WeaponController
