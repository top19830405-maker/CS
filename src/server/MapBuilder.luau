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

local function buildLobby(parent: Folder)
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"
	lobby.Parent = parent

	local origin = MapsData.LobbyOrigin

	-- Main Lobby Floor (160 x 2 x 160)
	makePart({
		Name = "LobbyFloor",
		Size = Vector3.new(160, 2, 160),
		CFrame = CFrame.new(origin + Vector3.new(0, -1, 0)),
		Color = Color3.fromRGB(36, 40, 52),
		Material = Enum.Material.SmoothPlastic,
		Parent = lobby,
	})

	-- Decorative Neon Hallway Lines
	makePart({
		Name = "HallLineWest",
		Size = Vector3.new(0.8, 0.12, 86),
		CFrame = CFrame.new(origin + Vector3.new(-22, 0.06, 0)),
		Color = Config.Colors.TeamA,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})
	makePart({
		Name = "HallLineEast",
		Size = Vector3.new(0.8, 0.12, 86),
		CFrame = CFrame.new(origin + Vector3.new(22, 0.06, 0)),
		Color = Config.Colors.TeamB,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})
	makePart({
		Name = "HallCenterLine",
		Size = Vector3.new(0.5, 0.1, 86),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.05, 0)),
		Color = Color3.fromRGB(120, 130, 155),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = lobby,
	})

	-- Perimeter Low Walls around Lobby
	makePart({ Name = "LobbyWallN", Size = Vector3.new(164, 18, 3), CFrame = CFrame.new(origin + Vector3.new(0, 9, -81.5)), Color = Color3.fromRGB(28, 32, 42), Material = Enum.Material.Metal, Parent = lobby })
	makePart({ Name = "LobbyWallS", Size = Vector3.new(164, 14, 3), CFrame = CFrame.new(origin + Vector3.new(0, 7, 81.5)), Color = Color3.fromRGB(28, 32, 42), Material = Enum.Material.Metal, Parent = lobby })
	makePart({ Name = "LobbyWallW", Size = Vector3.new(3, 14, 160), CFrame = CFrame.new(origin + Vector3.new(-81.5, 7, 0)), Color = Color3.fromRGB(28, 32, 42), Material = Enum.Material.Metal, Parent = lobby })
	makePart({ Name = "LobbyWallE", Size = Vector3.new(3, 14, 160), CFrame = CFrame.new(origin + Vector3.new(81.5, 7, 0)), Color = Color3.fromRGB(28, 32, 42), Material = Enum.Material.Metal, Parent = lobby })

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

	-- Welcome Archway near Spawn
	local arch = makePart({
		Name = "WelcomeSignPart",
		Size = Vector3.new(26, 5, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(0, 12, 44)),
		Color = Color3.fromRGB(20, 24, 34),
		Material = Enum.Material.Metal,
		Parent = lobby,
	})
	createBillboard(arch, "RIVALS ARENA", "踩上對決板開始 1v1~5v5 或 VS BOT | 按 [B] 開啟武器商店", Config.Colors.Gold, 0)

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
