--!strict
-- Complete geometric blueprints for Lobby and 3 Symmetrical Arena Maps (Arena, Construction, Docks)

export type PartSpec = {
	Class: string?, -- "Part" (default) | "WedgePart"
	Name: string?,
	Size: Vector3,
	Offset: Vector3, -- Relative to Map Origin
	Rotation: Vector3?, -- Degrees (X, Y, Z)
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
}

export type MapSpec = {
	Id: string,
	Name: string,
	Subtitle: string,
	Origin: Vector3,
	KillZoneY: number,
	TeamASpawns: { Vector3 }, -- Relative to Origin
	TeamBSpawns: { Vector3 }, -- Relative to Origin
	Parts: { PartSpec },
	AccentColor: Color3,
}

local MapsData = {}

-- Lobby Origin & Metadata
MapsData.LobbyOrigin = Vector3.new(0, 0, 0)
MapsData.LobbySpawn = Vector3.new(0, 4, 52)
MapsData.ShootingRangeCenter = Vector3.new(0, 1, -65)

-- Colors
local COL_DARK_SLATE = Color3.fromRGB(32, 36, 46)
local COL_FLOOR = Color3.fromRGB(48, 54, 66)
local COL_CONCRETE = Color3.fromRGB(115, 120, 130)
local COL_WALL = Color3.fromRGB(36, 40, 50)
local COL_CRATE = Color3.fromRGB(145, 102, 62)
local COL_CYAN = Color3.fromRGB(0, 229, 255)
local COL_ORANGE = Color3.fromRGB(255, 71, 87)
local COL_GOLD = Color3.fromRGB(255, 211, 42)
local COL_STEEL = Color3.fromRGB(218, 168, 38)
local COL_WOOD = Color3.fromRGB(168, 118, 72)
local COL_WATER = Color3.fromRGB(22, 95, 150)

-- Helper to build Arena parts
local function buildArenaParts(): { PartSpec }
	local parts: { PartSpec } = {}
	local function add(spec: PartSpec)
		table.insert(parts, spec)
	end

	-- Main Floor (140 x 2 x 110)
	add({ Name = "Floor", Size = Vector3.new(140, 2, 110), Offset = Vector3.new(0, -1, 0), Color = COL_FLOOR, Material = Enum.Material.SmoothPlastic })
	-- Center divider neon lines
	add({ Name = "CenterLine", Size = Vector3.new(0.6, 0.1, 108), Offset = Vector3.new(0, 0.05, 0), Color = Color3.fromRGB(230, 238, 255), Material = Enum.Material.Neon, CanCollide = false })
	add({ Name = "TeamALine", Size = Vector3.new(0.8, 0.1, 108), Offset = Vector3.new(-46, 0.05, 0), Color = COL_CYAN, Material = Enum.Material.Neon, CanCollide = false })
	add({ Name = "TeamBLine", Size = Vector3.new(0.8, 0.1, 108), Offset = Vector3.new(46, 0.05, 0), Color = COL_ORANGE, Material = Enum.Material.Neon, CanCollide = false })

	-- Outer Perimeter Walls (height 28)
	add({ Name = "WallNorth", Size = Vector3.new(144, 28, 3), Offset = Vector3.new(0, 14, -56.5), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "WallSouth", Size = Vector3.new(144, 28, 3), Offset = Vector3.new(0, 14, 56.5), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "WallWest", Size = Vector3.new(3, 28, 110), Offset = Vector3.new(-71.5, 14, 0), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "WallEast", Size = Vector3.new(3, 28, 110), Offset = Vector3.new(71.5, 14, 0), Color = COL_WALL, Material = Enum.Material.Metal })

	-- Neon Energy Strips along perimeter walls
	add({ Name = "StripNorth", Size = Vector3.new(138, 0.8, 0.4), Offset = Vector3.new(0, 22, -54.8), Color = COL_CYAN, Material = Enum.Material.Neon, CanCollide = false })
	add({ Name = "StripSouth", Size = Vector3.new(138, 0.8, 0.4), Offset = Vector3.new(0, 22, 54.8), Color = COL_ORANGE, Material = Enum.Material.Neon, CanCollide = false })
	add({ Name = "StripWest", Size = Vector3.new(0.4, 0.8, 106), Offset = Vector3.new(-69.8, 22, 0), Color = COL_CYAN, Material = Enum.Material.Neon, CanCollide = false })
	add({ Name = "StripEast", Size = Vector3.new(0.4, 0.8, 106), Offset = Vector3.new(69.8, 22, 0), Color = COL_ORANGE, Material = Enum.Material.Neon, CanCollide = false })

	-- Spawn Cover Walls (prevent instant cross-map spawn kill)
	for _, sign in ipairs({ -1, 1 }) do
		local teamColor = if sign < 0 then COL_CYAN else COL_ORANGE
		add({ Name = "SpawnShieldCenter", Size = Vector3.new(2, 9, 18), Offset = Vector3.new(sign * 48, 4.5, 0), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
		add({ Name = "SpawnShieldTrim", Size = Vector3.new(2.2, 0.6, 18), Offset = Vector3.new(sign * 48, 9.2, 0), Color = teamColor, Material = Enum.Material.Neon })
		add({ Name = "SpawnSideCoverN", Size = Vector3.new(10, 7, 2), Offset = Vector3.new(sign * 54, 3.5, -18), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
		add({ Name = "SpawnSideCoverS", Size = Vector3.new(10, 7, 2), Offset = Vector3.new(sign * 54, 3.5, 18), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
	end

	-- Center Platform (28 x 6 x 28 at (0, 3, 0))
	add({ Name = "CenterPlatform", Size = Vector3.new(28, 6, 28), Offset = Vector3.new(0, 3, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })
	add({ Name = "CenterTrim", Size = Vector3.new(28.4, 0.5, 28.4), Offset = Vector3.new(0, 6.0, 0), Color = COL_GOLD, Material = Enum.Material.Neon, CanCollide = false })

	-- 4 Ramps leading to Center Platform (12 x 6 x 14 WedgeParts; local +Z is tall back face)
	add({ Class = "WedgePart", Name = "CenterRampWest", Size = Vector3.new(12, 6, 14), Offset = Vector3.new(-21, 3, 0), Rotation = Vector3.new(0, 90, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })
	add({ Class = "WedgePart", Name = "CenterRampEast", Size = Vector3.new(12, 6, 14), Offset = Vector3.new(21, 3, 0), Rotation = Vector3.new(0, -90, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })
	add({ Class = "WedgePart", Name = "CenterRampNorth", Size = Vector3.new(12, 6, 14), Offset = Vector3.new(0, 3, -21), Rotation = Vector3.new(0, 0, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })
	add({ Class = "WedgePart", Name = "CenterRampSouth", Size = Vector3.new(12, 6, 14), Offset = Vector3.new(0, 3, 21), Rotation = Vector3.new(0, 180, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })

	-- Diagonal Half-Height Cover on Center Platform (6 x 4.5 x 2)
	add({ Name = "CenterCover1", Size = Vector3.new(6, 4.5, 2), Offset = Vector3.new(-7, 8.25, -7), Rotation = Vector3.new(0, 45, 0), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "CenterCover2", Size = Vector3.new(6, 4.5, 2), Offset = Vector3.new(7, 8.25, 7), Rotation = Vector3.new(0, 45, 0), Color = COL_WALL, Material = Enum.Material.Metal })

	-- North & South Elevated Side Catwalks (Z = +-42, Y = 12, W=14, L=76)
	for _, zSign in ipairs({ -1, 1 }) do
		local zPos = zSign * 42
		add({ Name = "CatwalkDeck", Size = Vector3.new(76, 1.5, 14), Offset = Vector3.new(0, 12, zPos), Color = COL_CONCRETE, Material = Enum.Material.Metal })
		-- Support pillars
		for _, xPillar in ipairs({ -34, 0, 34 }) do
			add({ Name = "CatwalkPillar", Size = Vector3.new(2.5, 12, 2.5), Offset = Vector3.new(xPillar, 6, zPos), Color = COL_WALL, Material = Enum.Material.Metal })
		end
		-- Low railing facing arena center
		add({ Name = "CatwalkRail", Size = Vector3.new(60, 2.5, 1), Offset = Vector3.new(0, 13.75, zPos - zSign * 6.5), Color = COL_DARK_SLATE, Material = Enum.Material.Metal })
		-- Ramps at both ends connecting to spawn flanks
		add({ Class = "WedgePart", Name = "CatwalkRampW", Size = Vector3.new(12, 12, 22), Offset = Vector3.new(-49, 6, zPos), Rotation = Vector3.new(0, 90, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })
		add({ Class = "WedgePart", Name = "CatwalkRampE", Size = Vector3.new(12, 12, 22), Offset = Vector3.new(49, 6, zPos), Rotation = Vector3.new(0, -90, 0), Color = COL_DARK_SLATE, Material = Enum.Material.SmoothPlastic })
	end

	-- Flanking Cover Crates at (+-26, 3.5, +-22)
	for _, xSign in ipairs({ -1, 1 }) do
		for _, zSign in ipairs({ -1, 1 }) do
			add({ Name = "CoverCrate", Size = Vector3.new(7, 7, 7), Offset = Vector3.new(xSign * 26, 3.5, zSign * 22), Color = COL_CRATE, Material = Enum.Material.WoodPlanks })
		end
	end

	return parts
end

-- Helper to build Construction parts
local function buildConstructionParts(): { PartSpec }
	local parts: { PartSpec } = {}
	local function add(spec: PartSpec)
		table.insert(parts, spec)
	end

	-- Team Concrete Spawn Platforms (26 x 3 x 56) at X = +-62
	for _, sign in ipairs({ -1, 1 }) do
		local teamCol = if sign < 0 then COL_CYAN else COL_ORANGE
		add({ Name = "SpawnConcrete", Size = Vector3.new(26, 3, 56), Offset = Vector3.new(sign * 62, -1.5, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })
		add({ Name = "SpawnTrim", Size = Vector3.new(1, 0.5, 56), Offset = Vector3.new(sign * 49.5, 0.25, 0), Color = teamCol, Material = Enum.Material.Neon, CanCollide = false })
		-- Safety concrete barrier & spawn cover
		add({ Name = "SpawnCover", Size = Vector3.new(2.5, 7, 14), Offset = Vector3.new(sign * 52, 3.5, 0), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
		add({ Name = "SpawnCrateN", Size = Vector3.new(6, 5, 6), Offset = Vector3.new(sign * 56, 2.5, -18), Color = COL_CRATE, Material = Enum.Material.Wood })
		add({ Name = "SpawnCrateS", Size = Vector3.new(6, 5, 6), Offset = Vector3.new(sign * 56, 2.5, 18), Color = COL_CRATE, Material = Enum.Material.Wood })
	end

	-- Central Main Bridge (96 x 2 x 16) split with two 8-stud jumpable gaps at X = +-28
	add({ Name = "BridgeWest", Size = Vector3.new(17, 2, 16), Offset = Vector3.new(-40.5, -1, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })
	add({ Name = "BridgeEast", Size = Vector3.new(17, 2, 16), Offset = Vector3.new(40.5, -1, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })
	add({ Name = "BridgeMid", Size = Vector3.new(48, 2, 24), Offset = Vector3.new(0, -1, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })

	-- Bridge Guardrails / Cover
	for _, zSign in ipairs({ -1, 1 }) do
		add({ Name = "MidGuard", Size = Vector3.new(10, 4, 1.5), Offset = Vector3.new(0, 2, zSign * 11), Color = COL_STEEL, Material = Enum.Material.Metal })
		add({ Name = "BridgeCoverW", Size = Vector3.new(2, 4.5, 6), Offset = Vector3.new(-35, 2.25, zSign * 4.5), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
		add({ Name = "BridgeCoverE", Size = Vector3.new(2, 4.5, 6), Offset = Vector3.new(35, 2.25, zSign * 4.5), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
	end

	-- North & South Steel I-Beams + Wooden Plank Side Lanes (Z = +-36)
	for _, zSign in ipairs({ -1, 1 }) do
		local zPos = zSign * 36
		-- Connector walkways from spawn platforms
		add({ Name = "ConnectorW", Size = Vector3.new(10, 1.5, 12), Offset = Vector3.new(-54, -0.75, zSign * 32), Color = COL_STEEL, Material = Enum.Material.DiamondPlate })
		add({ Name = "ConnectorE", Size = Vector3.new(10, 1.5, 12), Offset = Vector3.new(54, -0.75, zSign * 32), Color = COL_STEEL, Material = Enum.Material.DiamondPlate })
		-- Main yellow steel I-Beam spanning X = -49 to +49
		add({ Name = "SteelBeam", Size = Vector3.new(98, 2, 4), Offset = Vector3.new(0, -1, zPos), Color = COL_STEEL, Material = Enum.Material.Metal })
		-- Wooden planks laid across beam with small tactical gaps
		for _, xPlank in ipairs({ -38, -22, -6, 6, 22, 38 }) do
			add({ Name = "WoodPlank", Size = Vector3.new(11, 0.6, 8), Offset = Vector3.new(xPlank, 0.3, zPos), Color = COL_WOOD, Material = Enum.Material.WoodPlanks })
		end
		-- Cross-beam connecting side lane to center scaffolding
		add({ Name = "CrossBeam", Size = Vector3.new(8, 1.5, 24), Offset = Vector3.new(0, -0.75, zSign * 24), Color = COL_STEEL, Material = Enum.Material.DiamondPlate })
	end

	-- Central 2-Story Scaffolding Tower (24 x 16 x 24)
	-- 4 Vertical Steel Corner Pillars
	for _, xSign in ipairs({ -1, 1 }) do
		for _, zSign in ipairs({ -1, 1 }) do
			add({ Name = "ScaffoldPillar", Size = Vector3.new(1.5, 18, 1.5), Offset = Vector3.new(xSign * 11, 9, zSign * 11), Color = COL_STEEL, Material = Enum.Material.Metal })
		end
	end
	-- Top Sniper Platform (Y = +16)
	add({ Name = "ScaffoldTop", Size = Vector3.new(24, 1.2, 24), Offset = Vector3.new(0, 16, 0), Color = COL_DARK_SLATE, Material = Enum.Material.DiamondPlate })
	-- Top Cover Barriers
	add({ Name = "TopCoverW", Size = Vector3.new(1.2, 4, 10), Offset = Vector3.new(-11.4, 18.6, 0), Color = COL_STEEL, Material = Enum.Material.Metal })
	add({ Name = "TopCoverE", Size = Vector3.new(1.2, 4, 10), Offset = Vector3.new(11.4, 18.6, 0), Color = COL_STEEL, Material = Enum.Material.Metal })
	-- Dual Ramps up to Top Sniper Platform
	add({ Class = "WedgePart", Name = "ScaffoldRampW", Size = Vector3.new(6, 16, 20), Offset = Vector3.new(-14, 8, -8), Rotation = Vector3.new(0, 90, 0), Color = COL_WOOD, Material = Enum.Material.WoodPlanks })
	add({ Class = "WedgePart", Name = "ScaffoldRampE", Size = Vector3.new(6, 16, 20), Offset = Vector3.new(14, 8, 8), Rotation = Vector3.new(0, -90, 0), Color = COL_WOOD, Material = Enum.Material.WoodPlanks })

	return parts
end

-- Helper to build Docks parts
local function buildDocksParts(): { PartSpec }
	local parts: { PartSpec } = {}
	local function add(spec: PartSpec)
		table.insert(parts, spec)
	end

	-- Main Pier Concrete Slab (170 x 2 x 120)
	add({ Name = "PierFloor", Size = Vector3.new(170, 2, 120), Offset = Vector3.new(0, -1, 0), Color = COL_CONCRETE, Material = Enum.Material.Concrete })
	-- Surrounding Decorative Water Plane
	add({ Name = "WaterSurface", Size = Vector3.new(340, 2, 280), Offset = Vector3.new(0, -6, 0), Color = COL_WATER, Material = Enum.Material.Glass, Transparency = 0.25, CanCollide = false })

	-- Perimeter Low Pier Curbs & Fences
	add({ Name = "CurbNorth", Size = Vector3.new(172, 4, 2), Offset = Vector3.new(0, 2, -60), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "CurbSouth", Size = Vector3.new(172, 4, 2), Offset = Vector3.new(0, 2, 60), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "WallWest", Size = Vector3.new(2, 18, 120), Offset = Vector3.new(-85, 9, 0), Color = COL_WALL, Material = Enum.Material.Metal })
	add({ Name = "WallEast", Size = Vector3.new(2, 18, 120), Offset = Vector3.new(85, 9, 0), Color = COL_WALL, Material = Enum.Material.Metal })

	-- Spawn Protection Walls
	for _, sign in ipairs({ -1, 1 }) do
		local teamCol = if sign < 0 then COL_CYAN else COL_ORANGE
		add({ Name = "DockSpawnWall", Size = Vector3.new(2, 8, 18), Offset = Vector3.new(sign * 64, 4, 0), Color = COL_DARK_SLATE, Material = Enum.Material.Concrete })
		add({ Name = "DockSpawnTrim", Size = Vector3.new(2.2, 0.6, 18), Offset = Vector3.new(sign * 64, 8.2, 0), Color = teamCol, Material = Enum.Material.Neon })
	end

	-- 6 Shipping Containers (22 x 10 x 10) in Red/Blue/Yellow/Green
	local containerDefs = {
		{ Pos = Vector3.new(-34, 5, -24), Color = Color3.fromRGB(205, 55, 55), Name = "ContainerNW" },
		{ Pos = Vector3.new(34, 5, 24), Color = Color3.fromRGB(205, 55, 55), Name = "ContainerSE" },
		{ Pos = Vector3.new(-34, 5, 24), Color = Color3.fromRGB(45, 115, 210), Name = "ContainerSW" },
		{ Pos = Vector3.new(34, 5, -24), Color = Color3.fromRGB(45, 115, 210), Name = "ContainerNE" },
		{ Pos = Vector3.new(0, 5, -34), Color = Color3.fromRGB(225, 175, 40), Name = "ContainerN" },
		{ Pos = Vector3.new(0, 5, 34), Color = Color3.fromRGB(48, 168, 92), Name = "ContainerS" },
	}
	for _, c in ipairs(containerDefs) do
		add({ Name = c.Name, Size = Vector3.new(22, 10, 10), Offset = c.Pos, Color = c.Color, Material = Enum.Material.CorrugatedMetal })
	end

	-- Climbable Crates & Ramps next to containers
	for _, xSign in ipairs({ -1, 1 }) do
		add({ Name = "ClimbCrate1", Size = Vector3.new(5, 5, 5), Offset = Vector3.new(xSign * 47.5, 2.5, -24), Color = COL_CRATE, Material = Enum.Material.WoodPlanks })
		add({ Name = "ClimbCrate2", Size = Vector3.new(5, 5, 5), Offset = Vector3.new(xSign * 47.5, 2.5, 24), Color = COL_CRATE, Material = Enum.Material.WoodPlanks })
		add({ Class = "WedgePart", Name = "ContainerRamp", Size = Vector3.new(8, 10, 14), Offset = Vector3.new(xSign * 18, 5, xSign * -34), Rotation = Vector3.new(0, if xSign > 0 then -90 else 90, 0), Color = COL_DARK_SLATE, Material = Enum.Material.DiamondPlate })
	end

	-- Central Overhead Steel Catwalk Bridge (12 x 1.5 x 54 at Y = +11)
	add({ Name = "DockBridge", Size = Vector3.new(12, 1.5, 58), Offset = Vector3.new(0, 10.75, 0), Color = COL_DARK_SLATE, Material = Enum.Material.DiamondPlate })
	-- Bridge Side Cover
	add({ Name = "BridgeCoverW", Size = Vector3.new(1, 3.5, 20), Offset = Vector3.new(-5.5, 13.25, 0), Color = COL_GOLD, Material = Enum.Material.Metal })
	add({ Name = "BridgeCoverE", Size = Vector3.new(1, 3.5, 20), Offset = Vector3.new(5.5, 13.25, 0), Color = COL_GOLD, Material = Enum.Material.Metal })

	-- Mid Lane Cover Crates
	add({ Name = "MidCrateW", Size = Vector3.new(6, 5, 6), Offset = Vector3.new(-14, 2.5, 0), Color = COL_CRATE, Material = Enum.Material.Wood })
	add({ Name = "MidCrateE", Size = Vector3.new(6, 5, 6), Offset = Vector3.new(14, 2.5, 0), Color = COL_CRATE, Material = Enum.Material.Wood })

	return parts
end

MapsData.Maps = {
	Arena = {
		Id = "Arena",
		Name = "Arena",
		Subtitle = "經典對稱競技場 • 雙側二樓與中央高台",
		Origin = Vector3.new(0, 50, 500),
		KillZoneY = 20,
		TeamASpawns = {
			Vector3.new(-58, 3, 0),
			Vector3.new(-58, 3, -10),
			Vector3.new(-58, 3, 10),
			Vector3.new(-62, 3, -5),
			Vector3.new(-62, 3, 5),
		},
		TeamBSpawns = {
			Vector3.new(58, 3, 0),
			Vector3.new(58, 3, 10),
			Vector3.new(58, 3, -10),
			Vector3.new(62, 3, 5),
			Vector3.new(62, 3, -5),
		},
		Parts = buildArenaParts(),
		AccentColor = COL_CYAN,
	},

	Construction = {
		Id = "Construction",
		Name = "Construction",
		Subtitle = "高空鋼骨工地 • 斷橋跳躍與中央狙擊塔",
		Origin = Vector3.new(500, 120, 500),
		KillZoneY = 85,
		TeamASpawns = {
			Vector3.new(-62, 3, 0),
			Vector3.new(-62, 3, -12),
			Vector3.new(-62, 3, 12),
			Vector3.new(-66, 3, -6),
			Vector3.new(-66, 3, 6),
		},
		TeamBSpawns = {
			Vector3.new(62, 3, 0),
			Vector3.new(62, 3, 12),
			Vector3.new(62, 3, -12),
			Vector3.new(66, 3, 6),
			Vector3.new(66, 3, -6),
		},
		Parts = buildConstructionParts(),
		AccentColor = COL_GOLD,
	},

	Docks = {
		Id = "Docks",
		Name = "Docks",
		Subtitle = "貨櫃碼頭 • 巷戰迷宮與高架天橋",
		Origin = Vector3.new(-500, 50, 500),
		KillZoneY = 30,
		TeamASpawns = {
			Vector3.new(-74, 3, 0),
			Vector3.new(-74, 3, -14),
			Vector3.new(-74, 3, 14),
			Vector3.new(-78, 3, -7),
			Vector3.new(-78, 3, 7),
		},
		TeamBSpawns = {
			Vector3.new(74, 3, 0),
			Vector3.new(74, 3, 14),
			Vector3.new(74, 3, -14),
			Vector3.new(78, 3, 7),
			Vector3.new(78, 3, -7),
		},
		Parts = buildDocksParts(),
		AccentColor = COL_ORANGE,
	},
}

MapsData.MapOrder = { "Arena", "Construction", "Docks" }

function MapsData.Get(mapId: string): MapSpec?
	return MapsData.Maps[mapId]
end

return MapsData
