--!strict
-- Shared GTA 6 x RIVALS Detailed 3D Weapon Model Builder
-- Used by both First-Person ViewModel (WeaponController) and live 3D ViewportFrame thumbnails (HUD Hotbar & Skins Shop Showcase).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local SkinsData = require(Shared:WaitForChild("SkinsData"))
local AssetIds = require(Shared:WaitForChild("AssetIds"))

export type SubPartRecord = {
	Part: BasePart,
	Offset: CFrame,
	Role: string, -- "Primary" | "Secondary" | "Accent" | "Muzzle" | "Barrel"
	SpinOffset: Vector3?,
}

local WeaponModelBuilder = {}

local ALL_FACES = {
	Enum.NormalId.Front,
	Enum.NormalId.Back,
	Enum.NormalId.Left,
	Enum.NormalId.Right,
	Enum.NormalId.Top,
	Enum.NormalId.Bottom,
}

local function applySkinTexture(part: BasePart, textureId: string)
	for _, face in ipairs(ALL_FACES) do
		local tex = Instance.new("Texture")
		tex.Face = face
		tex.Texture = textureId
		tex.StudsPerTileU = 1.6
		tex.StudsPerTileV = 1.6
		tex.Transparency = 0.08
		tex.Parent = part
	end
end

-- Builds a bright, sleek, high-contrast GTA 6 x RIVALS 3D weapon model (no ugly floating block hand!)
function WeaponModelBuilder.Build(
	weaponId: string,
	skinId: string?,
	includeMuzzle: boolean?
): (Model, { SubPartRecord }, BasePart?, PointLight?)
	local spec = WeaponsData.Get(weaponId) or WeaponsData.Weapons.AssaultRifle
	local skin = if skinId then (SkinsData.Get(skinId) or SkinsData.Skins.Default) else SkinsData.Skins.Default
	local useSkin = (skin.Id ~= "Default")

	local colPrimary = if useSkin then skin.PrimaryColor else Color3.fromRGB(230, 235, 245)
	local colSecondary = if useSkin then skin.SecondaryColor else Color3.fromRGB(58, 66, 86)
	local colAccent = if useSkin then skin.AccentColor else spec.AccentColor
	local matPrimary = if useSkin then skin.Material else Enum.Material.SmoothPlastic
	local matAccent = if useSkin then skin.AccentMaterial else Enum.Material.Neon
	local refl = if useSkin then math.min(0.45, skin.Reflectance) else 0.12
	local skinTexId = AssetIds.GetSkinTexture(skin.Id)

	local vm = Instance.new("Model")
	vm.Name = "Weapon3D_" .. spec.Id
	local parts: { SubPartRecord } = {}
	local muzzlePart: BasePart? = nil
	local muzzleLight: PointLight? = nil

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
			if skinTexId and not colorOverride then
				applySkinTexture(p, skinTexId)
			end
		elseif role == "Secondary" then
			p.Color = colorOverride or colSecondary
			p.Material = matOverride or Enum.Material.SmoothPlastic
			p.Reflectance = refl * 0.4
		elseif role == "Accent" then
			p.Color = colorOverride or colAccent
			p.Material = matOverride or matAccent
		elseif role == "Muzzle" then
			p.Color = colorOverride or Color3.fromRGB(255, 215, 100)
			p.Material = Enum.Material.Neon
			p.Transparency = 1
		else
			p.Color = colorOverride or colSecondary
			p.Material = matOverride or Enum.Material.Metal
			p.Reflectance = 0.25
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = offset
		p.Parent = vm
		table.insert(parts, { Part = p, Offset = offset, Role = role, SpinOffset = spinOffset })
		return p
	end

	-- Invisible root pivot
	local rootAnchor = addPart("RootPivot", Vector3.new(0.1, 0.1, 0.1), CFrame.identity, "Secondary")
	rootAnchor.Transparency = 1

	local id = spec.Id
	local muzzlePos: Vector3? = nil

	if id == "Sniper" then
		addPart("Receiver", Vector3.new(0.28, 0.32, 1.45), CFrame.new(0, 0, 0.05), "Primary")
		addPart("UpperRail", Vector3.new(0.16, 0.08, 1.3), CFrame.new(0, 0.18, -0.05), "Secondary")
		addPart("Stock", Vector3.new(0.24, 0.30, 0.95), CFrame.new(0, -0.04, 1.15), "Primary")
		addPart("Barrel", Vector3.new(0.14, 0.14, 2.15), CFrame.new(0, 0.06, -1.7) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("MuzzleBrake", Vector3.new(0.22, 0.20, 0.34), CFrame.new(0, 0.06, -2.85), "Accent")
		addPart("ScopeTube", Vector3.new(1.15, 0.20, 0.20), CFrame.new(0, 0.34, -0.15) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("ScopeRingF", Vector3.new(0.24, 0.24, 0.08), CFrame.new(0, 0.34, -0.72), "Accent")
		addPart("ScopeRingB", Vector3.new(0.22, 0.22, 0.08), CFrame.new(0, 0.34, 0.42), "Accent")
		addPart("SideAccent", Vector3.new(0.30, 0.06, 1.25), CFrame.new(0, 0.06, 0.0), "Accent")
		addPart("Mag", Vector3.new(0.20, 0.40, 0.34), CFrame.new(0, -0.32, -0.15), "Secondary")
		addPart("Grip", Vector3.new(0.20, 0.42, 0.22), CFrame.new(0, -0.30, 0.55) * CFrame.Angles(math.rad(-20), 0, 0), "Secondary")
		muzzlePos = Vector3.new(0, 0.06, -3.12)
	elseif id == "Shotgun" then
		addPart("Receiver", Vector3.new(0.30, 0.32, 1.2), CFrame.new(0, 0, 0.1), "Primary")
		addPart("Stock", Vector3.new(0.24, 0.32, 0.88), CFrame.new(0, -0.08, 1.02) * CFrame.Angles(math.rad(-8), 0, 0), "Primary")
		addPart("Barrel", Vector3.new(1.55, 0.16, 0.16), CFrame.new(0, 0.10, -1.18) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("UnderTube", Vector3.new(1.35, 0.13, 0.13), CFrame.new(0, -0.06, -1.08) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("Pump", Vector3.new(0.28, 0.24, 0.72), CFrame.new(0, -0.07, -1.02), "Primary")
		addPart("TrimStripe", Vector3.new(0.32, 0.06, 0.95), CFrame.new(0, 0.11, 0.08), "Accent")
		addPart("Grip", Vector3.new(0.20, 0.40, 0.22), CFrame.new(0, -0.28, 0.54) * CFrame.Angles(math.rad(-22), 0, 0), "Secondary")
		muzzlePos = Vector3.new(0, 0.10, -2.02)
	elseif id == "Minigun" then
		addPart("Housing", Vector3.new(0.62, 0.56, 1.1), CFrame.new(0, -0.08, 0.2), "Primary")
		addPart("DrumMag", Vector3.new(0.56, 0.52, 0.56), CFrame.new(-0.22, -0.42, 0.1), "Secondary")
		addPart("CarryBar", Vector3.new(0.10, 0.10, 0.82), CFrame.new(0, 0.34, 0.15), "Accent")
		for i = 0, 2 do
			local ang = math.rad(i * 120)
			local ox, oy = math.cos(ang) * 0.16, math.sin(ang) * 0.16
			addPart("Barrel_" .. i, Vector3.new(1.9, 0.11, 0.11), CFrame.new(ox, -0.08 + oy, -1.28) * CFrame.Angles(0, math.rad(90), 0), "Barrel", nil, Enum.Material.Metal, Enum.PartType.Cylinder, Vector3.new(ox, oy, -1.28))
		end
		addPart("Clamp", Vector3.new(0.46, 0.46, 0.14), CFrame.new(0, -0.08, -1.82), "Accent")
		muzzlePos = Vector3.new(0, -0.08, -2.35)
	elseif id == "AssaultRifle" or id == "BurstRifle" or id == "PaintballGun" then
		addPart("Receiver", Vector3.new(0.28, 0.32, 1.28), CFrame.new(0, 0, 0.05), "Primary")
		addPart("Handguard", Vector3.new(0.26, 0.26, 0.82), CFrame.new(0, 0.02, -0.92), "Primary")
		addPart("Barrel", Vector3.new(0.76, 0.12, 0.12), CFrame.new(0, 0.05, -1.62) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("MuzzleTip", Vector3.new(0.17, 0.17, 0.22), CFrame.new(0, 0.05, -2.02), "Accent")
		addPart("Stock", Vector3.new(0.22, 0.28, 0.78), CFrame.new(0, -0.04, 1.0), "Secondary")
		addPart("StockButt", Vector3.new(0.24, 0.34, 0.12), CFrame.new(0, -0.06, 1.38), "Accent")
		addPart("Mag", Vector3.new(0.18, 0.52, 0.26), CFrame.new(0, -0.36, -0.22) * CFrame.Angles(math.rad(14), 0, 0), "Secondary")
		addPart("Grip", Vector3.new(0.18, 0.40, 0.20), CFrame.new(0, -0.30, 0.42) * CFrame.Angles(math.rad(-20), 0, 0), "Secondary")
		addPart("OpticHood", Vector3.new(0.22, 0.18, 0.32), CFrame.new(0, 0.25, 0.08), "Secondary")
		addPart("OpticReticle", Vector3.new(0.05, 0.05, 0.04), CFrame.new(0, 0.26, 0.08), "Accent")
		addPart("SideStripe", Vector3.new(0.30, 0.06, 1.15), CFrame.new(0, 0.06, -0.22), "Accent")
		if id == "PaintballGun" then
			addPart("Hopper", Vector3.new(0.36, 0.36, 0.44), CFrame.new(0.16, 0.32, -0.32), "Accent", nil, nil, Enum.PartType.Ball)
		end
		muzzlePos = Vector3.new(0, 0.05, -2.20)
	elseif id == "Handgun" or id == "Revolver" or id == "Uzi" or id == "FlareGun" then
		local slideLen = if id == "Uzi" then 1.02 elseif id == "Revolver" then 0.94 else 0.86
		addPart("Slide", Vector3.new(0.20, 0.22, slideLen), CFrame.new(0, 0.08, -0.14), "Primary")
		addPart("Frame", Vector3.new(0.18, 0.14, slideLen * 0.82), CFrame.new(0, -0.06, -0.08), "Secondary")
		addPart("Grip", Vector3.new(0.18, 0.44, 0.22), CFrame.new(0, -0.28, 0.20) * CFrame.Angles(math.rad(-18), 0, 0), "Secondary")
		addPart("TopAccent", Vector3.new(0.22, 0.05, slideLen * 0.78), CFrame.new(0, 0.14, -0.14), "Accent")
		if id == "Revolver" then
			addPart("Cylinder", Vector3.new(0.26, 0.26, 0.26), CFrame.new(0, 0.04, 0.02) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		elseif id == "Uzi" then
			addPart("ExtMag", Vector3.new(0.14, 0.60, 0.16), CFrame.new(0, -0.44, 0.18), "Secondary")
		end
		muzzlePos = Vector3.new(0, 0.08, -0.14 - slideLen * 0.5 - 0.12)
	elseif id == "Bow" then
		addPart("Riser", Vector3.new(0.16, 0.52, 0.18), CFrame.new(0, 0, -0.25), "Primary")
		addPart("UpperLimb", Vector3.new(0.12, 0.82, 0.14), CFrame.new(0, 0.60, -0.08) * CFrame.Angles(math.rad(-22), 0, 0), "Primary")
		addPart("LowerLimb", Vector3.new(0.12, 0.82, 0.14), CFrame.new(0, -0.60, -0.08) * CFrame.Angles(math.rad(22), 0, 0), "Primary")
		addPart("String", Vector3.new(0.03, 1.8, 0.03), CFrame.new(0, 0, 0.16), "Accent")
		addPart("Arrow", Vector3.new(0.05, 0.05, 1.4), CFrame.new(0.03, 0.05, -0.35), "Secondary")
		addPart("ArrowHead", Vector3.new(0.12, 0.12, 0.22), CFrame.new(0.03, 0.05, -1.10), "Accent")
	elseif id == "Daggers" then
		addPart("Blade1", Vector3.new(0.07, 0.18, 0.96), CFrame.new(0.18, 0.04, -0.32), "Accent")
		addPart("Hilt1", Vector3.new(0.13, 0.13, 0.34), CFrame.new(0.18, 0.04, 0.30), "Primary")
		addPart("Blade2", Vector3.new(0.07, 0.18, 0.96), CFrame.new(-0.22, -0.04, -0.22), "Accent")
		addPart("Hilt2", Vector3.new(0.13, 0.13, 0.34), CFrame.new(-0.22, -0.04, 0.40), "Primary")
	elseif id == "Katana" then
		addPart("Handle", Vector3.new(0.13, 0.15, 0.62), CFrame.new(0, -0.08, 0.45), "Secondary")
		addPart("Tsuba", Vector3.new(0.30, 0.30, 0.08), CFrame.new(0, -0.08, 0.12), "Accent")
		addPart("Blade", Vector3.new(0.06, 0.16, 2.2), CFrame.new(0, -0.04, -1.0), "Primary")
		addPart("Edge", Vector3.new(0.08, 0.05, 2.24), CFrame.new(0, 0.05, -1.02), "Accent")
	elseif id == "Scythe" then
		addPart("Pole", Vector3.new(2.45, 0.13, 0.13), CFrame.new(0, -0.12, -0.30) * CFrame.Angles(0, math.rad(90), 0), "Secondary", nil, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("Blade", Vector3.new(1.05, 0.24, 0.11), CFrame.new(-0.46, 0.04, -1.50) * CFrame.Angles(0, math.rad(18), 0), "Primary")
		addPart("BladeEdge", Vector3.new(1.12, 0.09, 0.13), CFrame.new(-0.48, 0.15, -1.52) * CFrame.Angles(0, math.rad(18), 0), "Accent")
	elseif id == "Chainsaw" then
		addPart("Engine", Vector3.new(0.44, 0.40, 0.80), CFrame.new(0, -0.06, 0.25), "Primary")
		addPart("Handle", Vector3.new(0.42, 0.08, 0.10), CFrame.new(0, 0.20, 0.20), "Secondary")
		addPart("Bar", Vector3.new(0.10, 0.28, 1.50), CFrame.new(0, -0.04, -0.88), "Secondary")
		addPart("Chain", Vector3.new(0.14, 0.33, 1.55), CFrame.new(0, -0.04, -0.88), "Accent")
	elseif id == "Fists" then
		addPart("GloveR", Vector3.new(0.38, 0.38, 0.48), CFrame.new(0.24, -0.05, -0.12), "Primary")
		addPart("KnuckleR", Vector3.new(0.40, 0.11, 0.15), CFrame.new(0.24, 0.06, -0.34), "Accent")
		addPart("GloveL", Vector3.new(0.38, 0.38, 0.48), CFrame.new(-0.34, -0.05, -0.06), "Primary")
		addPart("KnuckleL", Vector3.new(0.40, 0.11, 0.15), CFrame.new(-0.34, 0.06, -0.28), "Accent")
	elseif id == "Trowel" then
		addPart("Grip", Vector3.new(0.15, 0.15, 0.50), CFrame.new(0, -0.08, 0.28), "Secondary", Color3.fromRGB(165, 112, 68), Enum.Material.Wood)
		addPart("Blade", Vector3.new(0.46, 0.07, 0.70), CFrame.new(0, -0.04, -0.48), "Primary")
		addPart("Trim", Vector3.new(0.48, 0.08, 0.10), CFrame.new(0, -0.04, -0.80), "Accent")
	elseif id == "Medkit" then
		addPart("Box", Vector3.new(0.66, 0.50, 0.34), CFrame.new(0, -0.04, -0.10), "Primary", Color3.fromRGB(245, 248, 252))
		addPart("CrossH", Vector3.new(0.30, 0.10, 0.36), CFrame.new(0, -0.04, -0.10), "Accent", Color3.fromRGB(255, 52, 82))
		addPart("CrossV", Vector3.new(0.10, 0.30, 0.36), CFrame.new(0, -0.04, -0.10), "Accent", Color3.fromRGB(255, 52, 82))
	elseif id == "Satchel" then
		addPart("Pack", Vector3.new(0.54, 0.22, 0.42), CFrame.new(0, -0.06, -0.10), "Primary")
		addPart("Led", Vector3.new(0.12, 0.08, 0.12), CFrame.new(0.12, 0.06, -0.10), "Accent", Color3.fromRGB(255, 45, 85))
	elseif id == "WarHorn" then
		addPart("Tube", Vector3.new(0.22, 0.22, 0.52), CFrame.new(0, -0.04, 0.10), "Primary")
		addPart("Bell", Vector3.new(0.46, 0.46, 0.42), CFrame.new(0, 0.06, -0.32), "Accent")
	else
		addPart("Body", Vector3.new(0.50, 0.36, 0.36), CFrame.new(0, -0.04, -0.12) * CFrame.Angles(0, 0, math.rad(90)), "Primary", nil, nil, Enum.PartType.Cylinder)
		addPart("Band", Vector3.new(0.12, 0.38, 0.38), CFrame.new(0, 0.04, -0.12) * CFrame.Angles(0, 0, math.rad(90)), "Accent", nil, nil, Enum.PartType.Cylinder)
		addPart("Cap", Vector3.new(0.18, 0.14, 0.18), CFrame.new(0, 0.26, -0.12), "Secondary")
	end

	if includeMuzzle and muzzlePos then
		local mf = addPart("MuzzleFlash", Vector3.new(0.50, 0.50, 0.50), CFrame.new(muzzlePos), "Muzzle", Color3.fromRGB(255, 210, 95), Enum.Material.Neon, Enum.PartType.Ball)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 175, 80)
		light.Brightness = 3.2
		light.Range = 12
		light.Enabled = false
		light.Parent = mf
		muzzlePart = mf
		muzzleLight = light
	end

	vm.PrimaryPart = rootAnchor
	return vm, parts, muzzlePart, muzzleLight
end

-- Helper to populate a ViewportFrame with a clean lit 3D weapon + skin preview
function WeaponModelBuilder.PopulateViewport(viewport: ViewportFrame, weaponId: string, skinId: string?, camDist: number?): Model
	for _, ch in ipairs(viewport:GetChildren()) do
		if ch:IsA("Model") or ch:IsA("Camera") then
			ch:Destroy()
		end
	end

	viewport.Ambient = Color3.fromRGB(220, 210, 235)
	viewport.LightColor = Color3.fromRGB(255, 220, 200)
	viewport.LightDirection = Vector3.new(-1, -1, -1)

	local model = WeaponModelBuilder.Build(weaponId, skinId, false)
	model.Parent = viewport

	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	local d = camDist or 3.3
	cam.CFrame = CFrame.lookAt(Vector3.new(d * 0.72, d * 0.32, d * 0.65), Vector3.new(0, 0, -0.35))
	cam.Parent = viewport
	viewport.CurrentCamera = cam

	return model
end

return WeaponModelBuilder
