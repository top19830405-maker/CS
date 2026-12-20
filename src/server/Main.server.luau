--!strict
-- RIVALS Server Entry Point
-- Initialization order: Remotes -> MapBuilder -> PlayerDataService -> BotController -> CombatServer -> MatchManager

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapsData = require(Shared:WaitForChild("MapsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ServerFolder = script.Parent
local MapBuilder = require(ServerFolder:WaitForChild("MapBuilder"))
local PlayerDataService = require(ServerFolder:WaitForChild("PlayerDataService"))
local BotController = require(ServerFolder:WaitForChild("BotController"))
local CombatServer = require(ServerFolder:WaitForChild("CombatServer"))
local MatchManager = require(ServerFolder:WaitForChild("MatchManager"))

-- 1. Initialize Remotes first so zero race conditions occur
Remotes.InitServer()

-- 2. Build Lobby, Duel Pads, Shooting Range & 3 Arena Maps
MapBuilder.Init()

-- 3. Initialize Player Data & Shop
PlayerDataService.Init()

-- 4. Initialize BotController (Shooting Range dummies + VS BOT AI)
BotController.Init({
	OnBotHitPlayer = function(_botModel: Model, targetPlayer: Player, damage: number, isHeadshot: boolean, _origin: Vector3, hitPos: Vector3)
		if targetPlayer.Character then
			CombatServer.ApplyDamage(nil, targetPlayer.Character, damage, isHeadshot, hitPos, "RIVALS BOT (AR)", false)
		end
	end,
})

-- 5. Initialize CombatServer
CombatServer.Init({
	PlayerDataService = PlayerDataService,
	MapBuilder = MapBuilder,
	CanAttack = function(attacker: Player, targetModel: Model)
		return MatchManager.CanAttack(attacker, targetModel)
	end,
	OnKill = function(killer: Player?, victimModel: Model, weaponName: string, isHeadshot: boolean)
		MatchManager.RecordKill(killer, victimModel, weaponName, isHeadshot)
	end,
	OnDamage = function(attacker: Player?, victimModel: Model, amount: number)
		MatchManager.RecordDamage(attacker, victimModel, amount)
	end,
})

-- 6. Initialize MatchManager
MatchManager.Init({
	MapBuilder = MapBuilder,
	PlayerDataService = PlayerDataService,
	CombatServer = CombatServer,
	BotController = BotController,
})

-- 7. Configure Player Join & Character Spawn (150 MaxHealth, WinStreak Badge, Lobby Spawn)
local function onCharacterAdded(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.MaxHealth = Config.MaxHealth
		hum.Health = Config.MaxHealth
		hum.WalkSpeed = Config.Movement.BaseWalkSpeed
		hum.UseJumpPower = false
		hum.JumpHeight = Config.Movement.JumpHeight
	end

	task.defer(function()
		PlayerDataService.UpdateStreakBadge(player)
		if player:GetAttribute("InMatch") ~= true then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				character:PivotTo(CFrame.new(MapsData.LobbySpawn + Vector3.new(math.random(-8, 8), 0, math.random(-4, 4))))
			end
		end
	end)
end

local function onPlayerAdded(player: Player)
	player:SetAttribute("InMatch", false)
	PlayerDataService.LoadPlayer(player)

	player.CharacterAdded:Connect(function(char)
		onCharacterAdded(player, char)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

print("[RIVALS] Server initialized successfully.")
