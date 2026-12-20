--!strict
-- Procedurally constructs the Lobby (with Duel Pads & Shooting Range) and 3 symmetrical Arena maps

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapsData = require(Shared:WaitForChild("MapsData"))

local MapBuilder = {}

export type DuelPadRecord = {
	ModeId: string,
	Label: string,
	TeamSize: number,
	IsBot: boolean,
	PadA: BasePart,
	PadB: BasePart?,
	StatusLabel: TextLabel,
}

MapBuilder.DuelPads = {} :: { [string]: DuelPadRecord }
MapBuilder.MapsFolder = nil :: Folder?
MapBuilder.TempFolder = nil :: Folder?

local function makePart(props: {
	Class: string?,
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Anchored: boolean?,
	Parent: Instance,
}): BasePart
	local className = props.Class or "Part"
	local part = Instance.new(className) :: BasePart
	part.Name = props.Name or className
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	local canCollide = if props.CanCollide ~= nil then props.CanCollide else true
	part.CanCollide = canCollide
	if not canCollide then
		part.CanQuery = false
		part.CanTouch = false
	end
	part.Anchored = if props.Anchored ~= nil then props.Anchored else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function createBillboard(parent: BasePart, text: string, subtext: string, accent: Color3, offsetY: number): TextLabel
	local bb = Instance.new("BillboardGui")
	bb.Name = "PadSign"
	bb.Size = UDim2.fromOffset(220, 72)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 120
	bb.Parent = parent

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Config.Colors.BgDark
	bg.BackgroundTransparency = 0.18
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.Parent = bg

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -10, 0.52, 0)
	title.Position = UDim2.fromOffset(5, 2)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = text
	title.TextColor3 = accent
	title.TextScaled = true
	title.Parent = bg

	local status = Instance.new("TextLabel")
	status.Name = "StatusLabel"
	status.Size = UDim2.new(1, -10, 0.44, 0)
	status.Position = UDim2.new(0, 5, 0.52, 0)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.GothamBold
	status.Text = subtext
	status.TextColor3 = Color3.fromRGB(240, 245, 255)
	status.TextScaled = true
	status.Parent = bg

	return status
end

local function setupLighting()
	-- GTA 6 Vice City Sunset Atmosphere (vibrant Miami dusk: magenta-amber-cyan high contrast)
	Lighting.ClockTime = 17.45
	Lighting.Brightness = 2.6
	Lighting.GlobalShadows = true
	Lighting.Ambient = Color3.fromRGB(130, 108, 145)
	Lighting.OutdoorAmbient = Color3.fromRGB(178, 142, 168)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 168, 130)
	Lighting.ColorShift_Bottom = Color3.fromRGB(110, 95, 165)

	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.45
		bloom.Size = 24
		bloom.Threshold = 1.05
		bloom.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Brightness = 0.04
		cc.Contrast = 0.14
		cc.Saturation = 0.22
		cc.TintColor = Color3.fromRGB(255, 240, 246)
		cc.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atm = Instance.new("Atmosphere")
		atm.Density = 0.24
		atm.Offset = 0.15
		atm.Color = Color3.fromRGB(255, 175, 195)
		atm.Decay = Color3.fromRGB(140, 88, 175)
		atm.Glare = 0.25
		atm.Haze = 1.6
		atm.Parent = Lighting
	end
end

local function buildPalmTree(parent: Instance, basePos: Vector3, height: number, yawDeg: number)
	local tree = Instance.new("Folder")
	tree.Name = "VicePalmTree"
	tree.Parent = parent

	-- Planter box with neon magenta rim
	makePart({
		Name = "Planter",
		Size = Vector3.new(5.5, 1.8, 5.5),
		CFrame = CFrame.new(basePos + Vector3.new(0, 0.9, 0)),
		Color = Color3.fromRGB(235, 225, 238),
		Material = Enum.Material.SmoothPlastic,
		Parent = tree,
	})
	makePart({
		Name = "PlanterNeon",
		Size = Vector3.new(5.7, 0.22, 5.7),
		CFrame = CFrame.new(basePos + Vector3.new(0, 1.82, 0)),
		Color = Color3.fromRGB(255, 68, 165),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = tree,
	})

	-- Gently leaning segmented trunk
	local yaw = math.rad(yawDeg)
	local topPos = basePos + Vector3.new(0, 1.8, 0)
	local segs = 5
	local segH = height / segs
	for i = 1, segs do
		local lean = (i - 1) * 0.55
		local dx = math.cos(yaw) * lean
		local dz = math.sin(yaw) * lean
		local pos = basePos + Vector3.new(dx, 1.8 + (i - 0.5) * segH, dz)
		local thickness = 1.5 - (i - 1) * 0.14
		makePart({
			Name = "Trunk_" .. i,
			Size = Vector3.new(thickness, segH + 0.3, thickness),
			CFrame = CFrame.new(pos) * CFrame.Angles(0, -yaw, math.rad(-5 * i)),
			Color = Color3.fromRGB(142, 98, 68),
			Material = Enum.Material.Wood,
			Parent = tree,
		})
		topPos = basePos + Vector3.new(dx, 1.8 + i * segH, dz)
	end

	-- Lush layered tropical palm fronds
	for i = 0, 5 do
		local ang = math.rad(i * 60 + yawDeg)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local frondPos = topPos + dir * 4.2 + Vector3.new(0, -0.4, 0)
		makePart({
			Name = "Frond_" .. i,
			Size = Vector3.new(8.2, 0.35, 2.2),
			CFrame = CFrame.lookAt(frondPos, frondPos + dir) * CFrame.Angles(0, math.rad(90), math.rad(-18)),
			Color = if i % 2 == 0 then Color3.fromRGB(36, 178, 128) else Color3.fromRGB(48, 205, 145),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = tree,
		})
	end
end

local function buildLobby(parent: Folder)
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"
	lobby.Parent = parent

	local origin = MapsData.LobbyOrigin
	local vicePink = Color3.fromRGB(255, 68, 165)
	local viceCyan = Color3.fromRGB(0, 240, 255)
	local viceGold = Color3.fromRGB(255, 175, 58)

	-- Main GTA 6 Vice City Rooftop Plaza Floor (160 x 2 x 160)
	makePart({
		Name = "LobbyFloor",
		Size = Vector3.new(160, 2, 160),
		CFrame = CFrame.new(origin + Vector3.new(0, -1, 0)),
		Color = Color3.fromRGB(52, 46, 72),
		Material = Enum.Material.SmoothPlastic,
		Parent = lobby,
	})

	-- Bright Art Deco Center Stage Runway
	makePart({
		Name = "CenterRunway",
		Size = Vector3.new(46, 0.16, 108),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.08, 6)),
		Color = Color3.fromRGB(68, 56, 94),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = lobby,
	})

	-- Vibrant GTA 6 Vice Sunset Neon Hallway Strips
	makePart({
		Name = "HallLineWest",
		Size = Vector3.new(0.9, 0.18, 108),
		CFrame = CFrame.new(origin + Vector3.new(-23, 0.09, 6)),
		Color = viceCyan,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})
	makePart({
		Name = "HallLineEast",
		Size = Vector3.new(0.9, 0.18, 108),
		CFrame = CFrame.new(origin + Vector3.new(23, 0.09, 6)),
		Color = vicePink,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})
	makePart({
		Name = "HallCenterLine",
		Size = Vector3.new(0.6, 0.16, 108),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.08, 6)),
		Color = viceGold,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})

	-- Sleek Low Art Deco Rooftop Railings (keeps the GTA 6 sunset skyline wide open!)
	local wallCol = Color3.fromRGB(232, 224, 240)
	makePart({ Name = "LobbyWallN", Size = Vector3.new(164, 14, 3), CFrame = CFrame.new(origin + Vector3.new(0, 7, -81.5)), Color = Color3.fromRGB(58, 44, 82), Material = Enum.Material.SmoothPlastic, Parent = lobby })
	makePart({ Name = "LobbyWallS", Size = Vector3.new(164, 4.5, 2.5), CFrame = CFrame.new(origin + Vector3.new(0, 2.25, 81.25)), Color = wallCol, Material = Enum.Material.SmoothPlastic, Parent = lobby })
	makePart({ Name = "LobbyWallW", Size = Vector3.new(2.5, 4.5, 160), CFrame = CFrame.new(origin + Vector3.new(-81.25, 2.25, 0)), Color = wallCol, Material = Enum.Material.SmoothPlastic, Parent = lobby })
	makePart({ Name = "LobbyWallE", Size = Vector3.new(2.5, 4.5, 160), CFrame = CFrame.new(origin + Vector3.new(81.25, 2.25, 0)), Color = wallCol, Material = Enum.Material.SmoothPlastic, Parent = lobby })

	-- Neon Perimeter Rim Strips on Top of Railings
	makePart({ Name = "RimS", Size = Vector3.new(164, 0.35, 2.7), CFrame = CFrame.new(origin + Vector3.new(0, 4.65, 81.25)), Color = vicePink, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })
	makePart({ Name = "RimW", Size = Vector3.new(2.7, 0.35, 160), CFrame = CFrame.new(origin + Vector3.new(-81.25, 4.65, 0)), Color = viceCyan, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })
	makePart({ Name = "RimE", Size = Vector3.new(2.7, 0.35, 160), CFrame = CFrame.new(origin + Vector3.new(81.25, 4.65, 0)), Color = vicePink, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })

	-- 8 Stylized GTA 6 Miami Palm Trees framing the Rooftop Plaza
	local palmSpots = {
		{ Pos = Vector3.new(-52, 0, 56), H = 20, Yaw = 35 },
		{ Pos = Vector3.new(52, 0, 56), H = 21, Yaw = 145 },
		{ Pos = Vector3.new(-56, 0, 18), H = 22, Yaw = 15 },
		{ Pos = Vector3.new(56, 0, 18), H = 19, Yaw = 165 },
		{ Pos = Vector3.new(-56, 0, -22), H = 21, Yaw = -15 },
		{ Pos = Vector3.new(56, 0, -22), H = 22, Yaw = 195 },
		{ Pos = Vector3.new(-42, 0, 66), H = 18, Yaw = 60 },
		{ Pos = Vector3.new(42, 0, 66), H = 18, Yaw = 120 },
	}
	for _, pt in ipairs(palmSpots) do
		buildPalmTree(lobby, origin + pt.Pos, pt.H, pt.Yaw)
	end

	-- Remove pre-baked edit-mode floor if present (replaced by LobbyFloor above)
	local preFloor = workspace:FindFirstChild("LobbyBaseFloor")
	if preFloor then
		preFloor:Destroy()
	end

	-- Lobby SpawnLocation
	local existingSpawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if existingSpawn then
		existingSpawn.CFrame = CFrame.new(MapsData.LobbySpawn.X, 0.5, MapsData.LobbySpawn.Z)
		existingSpawn.Anchored = true
		existingSpawn.CanCollide = false
		existingSpawn.CanQuery = false
		existingSpawn.CanTouch = false
		existingSpawn.Transparency = 1
		existingSpawn.Duration = 0
	else
		local sp = Instance.new("SpawnLocation")
		sp.Name = "LobbySpawn"
		sp.Size = Vector3.new(12, 1, 12)
		sp.CFrame = CFrame.new(MapsData.LobbySpawn.X, 0.5, MapsData.LobbySpawn.Z)
		sp.Anchored = true
		sp.CanCollide = false
		sp.CanQuery = false
		sp.CanTouch = false
		sp.Transparency = 1
		sp.Duration = 0
		sp.Parent = lobby
	end

	-- Grand GTA 6 Vice City Welcome Archway (Dual Neon Pillars + Overhead Sign)
	makePart({ Name = "ArchPillarL", Size = Vector3.new(2.2, 16, 2.2), CFrame = CFrame.new(origin + Vector3.new(-16, 8, 42)), Color = wallCol, Material = Enum.Material.SmoothPlastic, Parent = lobby })
	makePart({ Name = "ArchNeonL", Size = Vector3.new(0.45, 16, 2.4), CFrame = CFrame.new(origin + Vector3.new(-14.9, 8, 42)), Color = viceCyan, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })
	makePart({ Name = "ArchPillarR", Size = Vector3.new(2.2, 16, 2.2), CFrame = CFrame.new(origin + Vector3.new(16, 8, 42)), Color = wallCol, Material = Enum.Material.SmoothPlastic, Parent = lobby })
	makePart({ Name = "ArchNeonR", Size = Vector3.new(0.45, 16, 2.4), CFrame = CFrame.new(origin + Vector3.new(14.9, 8, 42)), Color = vicePink, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })
	local arch = makePart({
		Name = "WelcomeSignPart",
		Size = Vector3.new(34, 4.8, 1.8),
		CFrame = CFrame.new(origin + Vector3.new(0, 15.5, 42)),
		Color = Color3.fromRGB(34, 20, 54),
		Material = Enum.Material.SmoothPlastic,
		Parent = lobby,
	})
	makePart({ Name = "ArchTopNeon", Size = Vector3.new(34.4, 0.4, 2.0), CFrame = CFrame.new(origin + Vector3.new(0, 18.0, 42)), Color = viceGold, Material = Enum.Material.Neon, CanCollide = false, Parent = lobby })
	createBillboard(arch, "🌴 RIVALS • VICE ARENA", "Shift 滑行 | [B] 武器商店 | [K] GTA6 皮膚 | 頂部按鈕可調 AI 強度", vicePink, 0)

	-- Build 6 Duel Pad Pairs along Z = -30 .. +30
	local padsFolder = Instance.new("Folder")
	padsFolder.Name = "DuelPads"
	padsFolder.Parent = lobby

	for _, mode in ipairs(Config.DuelPadModes) do
		local padA = makePart({
			Name = mode.Id .. "_PadA",
			Size = Vector3.new(8, 0.5, 8),
			CFrame = CFrame.new(origin + Vector3.new(-14, 0.25, mode.Z)),
			Color = if mode.IsBot then Config.Colors.Gold else Config.Colors.TeamA,
			Material = Enum.Material.Neon,
			Parent = padsFolder,
		})
		padA:SetAttribute("DuelModeId", mode.Id)
		padA:SetAttribute("DuelTeam", "A")

		local padB: BasePart? = nil
		if not mode.IsBot then
			local b = makePart({
				Name = mode.Id .. "_PadB",
				Size = Vector3.new(8, 0.5, 8),
				CFrame = CFrame.new(origin + Vector3.new(14, 0.25, mode.Z)),
				Color = Config.Colors.TeamB,
				Material = Enum.Material.Neon,
				Parent = padsFolder,
			})
			b:SetAttribute("DuelModeId", mode.Id)
			b:SetAttribute("DuelTeam", "B")
			padB = b
		else
			-- Visual bot pedestal on Team B side
			local b = makePart({
				Name = mode.Id .. "_BotPedestal",
				Size = Vector3.new(8, 0.5, 8),
				CFrame = CFrame.new(origin + Vector3.new(14, 0.25, mode.Z)),
				Color = Color3.fromRGB(165, 75, 255),
				Material = Enum.Material.Neon,
				Parent = padsFolder,
			})
			createBillboard(b, "AI OPPONENT", "單人隨時開打", Color3.fromRGB(190, 120, 255), 4.5)
		end

		-- Center overhead sign between Pad A and Pad B
		local signAnchor = makePart({
			Name = mode.Id .. "_Sign",
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(origin + Vector3.new(0, 6.5, mode.Z)),
			Color = Config.Colors.BgDark,
			Transparency = 1,
			CanCollide = false,
			Parent = padsFolder,
		})

		local defaultSub = if mode.IsBot
			then "踩上金色踏板立即開戰 (0/1)"
			else string.format("0/%d  VS  0/%d", mode.TeamSize, mode.TeamSize)

		local statusLabel = createBillboard(
			signAnchor,
			mode.Label,
			defaultSub,
			if mode.IsBot then Config.Colors.Gold else Config.Colors.TeamA,
			0
		)

		MapBuilder.DuelPads[mode.Id] = {
			ModeId = mode.Id,
			Label = mode.Label,
			TeamSize = mode.TeamSize,
			IsBot = mode.IsBot,
			PadA = padA,
			PadB = padB,
			StatusLabel = statusLabel,
		}
	end

	-- Shooting Range Area (X = 0, Z = -65, width 60)
	local rangeFolder = Instance.new("Folder")
	rangeFolder.Name = "ShootingRange"
	rangeFolder.Parent = lobby

	makePart({
		Name = "RangeFloor",
		Size = Vector3.new(64, 0.3, 28),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.15, -65)),
		Color = Color3.fromRGB(48, 56, 70),
		Material = Enum.Material.Concrete,
		Parent = rangeFolder,
	})
	makePart({
		Name = "RangeDivider",
		Size = Vector3.new(60, 3.2, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(0, 1.6, -52)),
		Color = Color3.fromRGB(60, 68, 84),
		Material = Enum.Material.Metal,
		Parent = rangeFolder,
	})
	local rangeSign = makePart({
		Name = "RangeBanner",
		Size = Vector3.new(20, 4, 1),
		CFrame = CFrame.new(origin + Vector3.new(0, 12, -78)),
		Color = Color3.fromRGB(22, 26, 36),
		Material = Enum.Material.Metal,
		Parent = rangeFolder,
	})
	createBillboard(rangeSign, "SHOOTING RANGE 靶場", "紅衣假人 150 HP (3秒重生) | 紫衣無限血量 DPS 測試", Config.Colors.TeamA, 0)

	-- Weapon Terminal at Range Entrance
	local terminal = makePart({
		Name = "WeaponTerminal",
		Size = Vector3.new(5, 6, 2),
		CFrame = CFrame.new(origin + Vector3.new(-26, 3, -50)),
		Color = Color3.fromRGB(30, 38, 54),
		Material = Enum.Material.Metal,
		Parent = rangeFolder,
	})
	createBillboard(terminal, "WEAPON TERMINAL", "按 [B] 開啟商店與自由切換武器", Config.Colors.Gold, 4.5)
end

local function buildArenaMap(parent: Folder, mapSpec: MapsData.MapSpec)
	local mapFolder = Instance.new("Folder")
	mapFolder.Name = mapSpec.Id
	mapFolder.Parent = parent

	local origin = mapSpec.Origin
	for idx, p in ipairs(mapSpec.Parts) do
		local rot = p.Rotation or Vector3.new(0, 0, 0)
		local cf = CFrame.new(origin + p.Offset)
			* CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		makePart({
			Class = p.Class,
			Name = p.Name or ("Part_" .. tostring(idx)),
			Size = p.Size,
			CFrame = cf,
			Color = p.Color,
			Material = p.Material,
			Transparency = p.Transparency,
			CanCollide = p.CanCollide,
			Parent = mapFolder,
		})
	end
end

function MapBuilder.Init()
	workspace.Gravity = Config.Gravity
	setupLighting()

	local existingMaps = workspace:FindFirstChild("Maps")
	if existingMaps then
		existingMaps:Destroy()
	end

	local mapsFolder = Instance.new("Folder")
	mapsFolder.Name = "Maps"
	mapsFolder.Parent = workspace
	MapBuilder.MapsFolder = mapsFolder

	local existingTemp = workspace:FindFirstChild("MatchTemp")
	if existingTemp then
		existingTemp:Destroy()
	end
	local tempFolder = Instance.new("Folder")
	tempFolder.Name = "MatchTemp"
	tempFolder.Parent = workspace
	MapBuilder.TempFolder = tempFolder

	buildLobby(mapsFolder)

	for _, mapId in ipairs(MapsData.MapOrder) do
		local spec = MapsData.Get(mapId)
		if spec then
			buildArenaMap(mapsFolder, spec)
		end
	end
end

function MapBuilder.ClearTempObjects()
	if MapBuilder.TempFolder then
		MapBuilder.TempFolder:ClearAllChildren()
	end
end

return MapBuilder
