--!strict
-- Handles player persistence (Keys, XP, Level, WinStreak, Unlocked Weapons, Daily Tasks, Loadout)

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local SkinsData = require(Shared:WaitForChild("SkinsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerDataService = {}

export type PlayerProfile = {
	Keys: number,
	XP: number,
	Level: number,
	WinStreak: number,
	BestWinStreak: number,
	TotalKills: number,
	TotalWins: number,
	UnlockedWeapons: { [string]: boolean },
	UnlockedSkins: { [string]: boolean },
	EquippedSkin: string,
	Loadout: {
		Primary: string,
		Secondary: string,
		Melee: string,
		Utility: string,
	},
	DailyProgress: { [string]: number },
	DailyClaimed: { [string]: boolean },
}

local profiles: { [number]: PlayerProfile } = {}
local dataStore: DataStore? = nil

local function initDataStore()
	if game.GameId == 0 then
		dataStore = nil
		return
	end
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore("RIVALS_PlayerData_v1")
	end)
	if ok and ds then
		dataStore = ds
	else
		dataStore = nil
	end
end

local function createDefaultProfile(): PlayerProfile
	local unlocked: { [string]: boolean } = {}
	for id, spec in pairs(WeaponsData.Weapons) do
		if spec.Cost == 0 then
			unlocked[id] = true
		end
	end

	local unlockedSkins: { [string]: boolean } = {}
	for id, skin in pairs(SkinsData.Skins) do
		if skin.Cost == 0 then
			unlockedSkins[id] = true
		end
	end

	local dailyProgress: { [string]: number } = {}
	local dailyClaimed: { [string]: boolean } = {}
	for _, taskDef in ipairs(Config.DailyTasks) do
		dailyProgress[taskDef.Id] = 0
		dailyClaimed[taskDef.Id] = false
	end

	return {
		Keys = Config.Economy.StartingKeys,
		XP = 0,
		Level = 1,
		WinStreak = 0,
		BestWinStreak = 0,
		TotalKills = 0,
		TotalWins = 0,
		UnlockedWeapons = unlocked,
		UnlockedSkins = unlockedSkins,
		EquippedSkin = "ViceSunset",
		Loadout = {
			Primary = Config.DefaultLoadout.Primary,
			Secondary = Config.DefaultLoadout.Secondary,
			Melee = Config.DefaultLoadout.Melee,
			Utility = Config.DefaultLoadout.Utility,
		},
		DailyProgress = dailyProgress,
		DailyClaimed = dailyClaimed,
	}
end

local function sanitizeProfile(raw: any): PlayerProfile
	local base = createDefaultProfile()
	if type(raw) ~= "table" then
		return base
	end

	if type(raw.Keys) == "number" then base.Keys = math.max(0, math.floor(raw.Keys)) end
	if type(raw.XP) == "number" then base.XP = math.max(0, math.floor(raw.XP)) end
	if type(raw.Level) == "number" then base.Level = math.max(1, math.floor(raw.Level)) end
	if type(raw.WinStreak) == "number" then base.WinStreak = math.max(0, math.floor(raw.WinStreak)) end
	if type(raw.BestWinStreak) == "number" then base.BestWinStreak = math.max(0, math.floor(raw.BestWinStreak)) end
	if type(raw.TotalKills) == "number" then base.TotalKills = math.max(0, math.floor(raw.TotalKills)) end
	if type(raw.TotalWins) == "number" then base.TotalWins = math.max(0, math.floor(raw.TotalWins)) end

	if type(raw.UnlockedWeapons) == "table" then
		for id, owned in pairs(raw.UnlockedWeapons) do
			if owned == true and WeaponsData.Get(id) then
				base.UnlockedWeapons[id] = true
			end
		end
	end

	if type(raw.UnlockedSkins) == "table" then
		for id, owned in pairs(raw.UnlockedSkins) do
			if owned == true and SkinsData.Get(id) then
				base.UnlockedSkins[id] = true
			end
		end
	end

	if type(raw.EquippedSkin) == "string" and SkinsData.Get(raw.EquippedSkin) and base.UnlockedSkins[raw.EquippedSkin] then
		base.EquippedSkin = raw.EquippedSkin
	end

	if type(raw.Loadout) == "table" then
		for _, slotName in ipairs({ "Primary", "Secondary", "Melee", "Utility" }) do
			local wId = raw.Loadout[slotName]
			local spec = if type(wId) == "string" then WeaponsData.Get(wId) else nil
			if spec and spec.Slot == slotName and base.UnlockedWeapons[wId] then
				(base.Loadout :: any)[slotName] = wId
			end
		end
	end

	if type(raw.DailyProgress) == "table" then
		for _, taskDef in ipairs(Config.DailyTasks) do
			if type(raw.DailyProgress[taskDef.Id]) == "number" then
				base.DailyProgress[taskDef.Id] = raw.DailyProgress[taskDef.Id]
			end
		end
	end
	if type(raw.DailyClaimed) == "table" then
		for _, taskDef in ipairs(Config.DailyTasks) do
			if raw.DailyClaimed[taskDef.Id] == true then
				base.DailyClaimed[taskDef.Id] = true
			end
		end
	end

	return base
end

function PlayerDataService.UpdateStreakBadge(player: Player)
	local char = player.Character
	if not char then return end
	local head = char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then return end

	local profile = profiles[player.UserId]
	local streak = if profile then profile.WinStreak else 0

	local existing = head:FindFirstChild("WinStreakBadge")
	if existing then
		existing:Destroy()
	end

	if streak <= 0 then
		return
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "WinStreakBadge"
	bb.Size = UDim2.fromOffset(90, 32)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 80
	bb.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Config.Colors.BgDark
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "🔥 " .. tostring(streak)
	lbl.TextColor3 = Config.Colors.Gold
	lbl.TextScaled = true
	lbl.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = lbl

	local stroke = Instance.new("UIStroke")
	stroke.Color = Config.Colors.Gold
	stroke.Thickness = 1.5
	stroke.Parent = lbl
end

function PlayerDataService.SyncToClient(player: Player)
	local profile = profiles[player.UserId]
	if not profile then return end
	local ev = Remotes.GetEvent("SyncPlayerData")
	ev:FireClient(player, profile)
end

function PlayerDataService.GetProfile(player: Player): PlayerProfile
	local profile = profiles[player.UserId]
	if not profile then
		profile = createDefaultProfile()
		profiles[player.UserId] = profile
	end
	return profile
end

function PlayerDataService.LoadPlayer(player: Player): PlayerProfile
	local loaded: any = nil
	if dataStore then
		local ok, res = pcall(function()
			return (dataStore :: DataStore):GetAsync("Player_" .. tostring(player.UserId))
		end)
		if ok then
			loaded = res
		end
	end

	local profile = sanitizeProfile(loaded)
	profiles[player.UserId] = profile

	-- Create leaderstats for Roblox PlayerList
	local existingLs = player:FindFirstChild("leaderstats")
	if existingLs then
		existingLs:Destroy()
	end
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local keysVal = Instance.new("IntValue")
	keysVal.Name = "Keys"
	keysVal.Value = profile.Keys
	keysVal.Parent = ls

	local streakVal = Instance.new("IntValue")
	streakVal.Name = "Streak"
	streakVal.Value = profile.WinStreak
	streakVal.Parent = ls

	local lvlVal = Instance.new("IntValue")
	lvlVal.Name = "Level"
	lvlVal.Value = profile.Level
	lvlVal.Parent = ls

	PlayerDataService.SyncToClient(player)
	return profile
end

local function refreshLeaderstats(player: Player, profile: PlayerProfile)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then return end
	local k = ls:FindFirstChild("Keys")
	if k and k:IsA("IntValue") then k.Value = profile.Keys end
	local s = ls:FindFirstChild("Streak")
	if s and s:IsA("IntValue") then s.Value = profile.WinStreak end
	local l = ls:FindFirstChild("Level")
	if l and l:IsA("IntValue") then l.Value = profile.Level end
end

function PlayerDataService.SavePlayer(player: Player)
	local profile = profiles[player.UserId]
	if not profile or not dataStore then return end
	pcall(function()
		(dataStore :: DataStore):SetAsync("Player_" .. tostring(player.UserId), profile)
	end)
end

function PlayerDataService.AddKeys(player: Player, amount: number)
	local profile = PlayerDataService.GetProfile(player)
	profile.Keys = math.max(0, profile.Keys + math.floor(amount))
	refreshLeaderstats(player, profile)
	PlayerDataService.SyncToClient(player)
end

function PlayerDataService.AddXP(player: Player, amount: number)
	local profile = PlayerDataService.GetProfile(player)
	profile.XP += math.floor(amount)

	local leveledUp = false
	while profile.XP >= Config.GetRequiredXP(profile.Level) do
		profile.XP -= Config.GetRequiredXP(profile.Level)
		profile.Level += 1
		profile.Keys += Config.Economy.LevelUpKeys
		leveledUp = true
	end

	if leveledUp then
		Remotes.GetEvent("Announcement"):FireClient(
			player,
			string.format("🎉 升級至 Lv.%d！獲得 +%d Keys", profile.Level, Config.Economy.LevelUpKeys),
			Config.Colors.Gold
		)
	end

	refreshLeaderstats(player, profile)
	PlayerDataService.SyncToClient(player)
end

function PlayerDataService.AddTaskProgress(player: Player, statType: string, amount: number)
	local profile = PlayerDataService.GetProfile(player)
	local changed = false

	for _, taskDef in ipairs(Config.DailyTasks) do
		if taskDef.Stat == statType and not profile.DailyClaimed[taskDef.Id] then
			local cur = (profile.DailyProgress[taskDef.Id] or 0) + amount
			profile.DailyProgress[taskDef.Id] = math.min(taskDef.Goal, cur)
			changed = true

			if cur >= taskDef.Goal then
				profile.DailyClaimed[taskDef.Id] = true
				profile.Keys += taskDef.RewardKeys
				Remotes.GetEvent("Announcement"):FireClient(
					player,
					string.format("✅ 完成每日任務「%s」！獲得 +%d Keys", taskDef.Title, taskDef.RewardKeys),
					Config.Colors.Success
				)
			end
		end
	end

	if changed then
		refreshLeaderstats(player, profile)
		PlayerDataService.SyncToClient(player)
	end
end

function PlayerDataService.RecordMatchResult(player: Player, won: boolean, breakerName: string?)
	local profile = PlayerDataService.GetProfile(player)
	local announceEv = Remotes.GetEvent("Announcement")

	if won then
		profile.TotalWins += 1
		profile.WinStreak += 1
		if profile.WinStreak > profile.BestWinStreak then
			profile.BestWinStreak = profile.WinStreak
		end
		PlayerDataService.AddTaskProgress(player, "Wins", 1)

		if Config.WinStreakAnnouncements[profile.WinStreak] then
			announceEv:FireAllClients(
				string.format("🔥 %s 達成了 %d 連勝！無人能擋！", player.DisplayName, profile.WinStreak),
				Config.Colors.Gold
			)
		end
	else
		local oldStreak = profile.WinStreak
		profile.WinStreak = 0
		if oldStreak >= 3 then
			local killerText = if breakerName and breakerName ~= "" then breakerName else "對手"
			announceEv:FireAllClients(
				string.format("💥 %s 終結了 %s 的 %d 連勝！", killerText, player.DisplayName, oldStreak),
				Config.Colors.TeamB
			)
		end
	end

	refreshLeaderstats(player, profile)
	PlayerDataService.UpdateStreakBadge(player)
	PlayerDataService.SyncToClient(player)
end

function PlayerDataService.SetLoadout(player: Player, loadoutTable: any, allowUnowned: boolean?)
	if type(loadoutTable) ~= "table" then return end
	local profile = PlayerDataService.GetProfile(player)

	for _, slotName in ipairs({ "Primary", "Secondary", "Melee", "Utility" }) do
		local wId = loadoutTable[slotName]
		if type(wId) == "string" then
			local spec = WeaponsData.Get(wId)
			if spec and spec.Slot == slotName then
				if allowUnowned or profile.UnlockedWeapons[wId] then
					(profile.Loadout :: any)[slotName] = wId
				end
			end
		end
	end

	PlayerDataService.SyncToClient(player)
end

function PlayerDataService.SanitizeLoadoutForMatch(player: Player)
	local profile = PlayerDataService.GetProfile(player)
	local changed = false
	for _, slotName in ipairs({ "Primary", "Secondary", "Melee", "Utility" }) do
		local wId = (profile.Loadout :: any)[slotName]
		if type(wId) ~= "string" or not profile.UnlockedWeapons[wId] then
			(profile.Loadout :: any)[slotName] = (Config.DefaultLoadout :: any)[slotName]
			changed = true
		end
	end
	if changed then
		PlayerDataService.SyncToClient(player)
	end
end

function PlayerDataService.Init()
	initDataStore()

	local buyFn = Remotes.GetFunction("BuyWeapon")
	buyFn.OnServerInvoke = function(player: Player, weaponId: any)
		if type(weaponId) ~= "string" then
			return { success = false, message = "無效的武器 ID" }
		end
		local spec = WeaponsData.Get(weaponId)
		if not spec then
			return { success = false, message = "找不到此武器" }
		end
		local profile = PlayerDataService.GetProfile(player)
		if profile.UnlockedWeapons[weaponId] then
			return { success = false, message = "已擁有此武器", data = profile }
		end
		if profile.Keys < spec.Cost then
			return { success = false, message = string.format("Keys 不足（需要 %d Keys）", spec.Cost), data = profile }
		end

		profile.Keys -= spec.Cost
		profile.UnlockedWeapons[weaponId] = true
		(profile.Loadout :: any)[spec.Slot] = weaponId
		refreshLeaderstats(player, profile)
		PlayerDataService.SyncToClient(player)
		return { success = true, message = "已解鎖並裝備 " .. spec.Name, data = profile }
	end

	local buySkinFn = Remotes.GetFunction("BuySkin")
	buySkinFn.OnServerInvoke = function(player: Player, skinId: any)
		if type(skinId) ~= "string" then
			return { success = false, message = "無效的皮膚 ID" }
		end
		local skin = SkinsData.Get(skinId)
		if not skin then
			return { success = false, message = "找不到此皮膚" }
		end
		local profile = PlayerDataService.GetProfile(player)
		if profile.UnlockedSkins[skinId] then
			profile.EquippedSkin = skinId
			PlayerDataService.SyncToClient(player)
			return { success = true, message = "已套用皮膚 " .. skin.Name, data = profile }
		end
		if profile.Keys < skin.Cost then
			return { success = false, message = string.format("Keys 不足（需要 %d Keys）", skin.Cost), data = profile }
		end
		profile.Keys -= skin.Cost
		profile.UnlockedSkins[skinId] = true
		profile.EquippedSkin = skinId
		refreshLeaderstats(player, profile)
		PlayerDataService.SyncToClient(player)
		return { success = true, message = "已解鎖並裝備皮膚 " .. skin.Name, data = profile }
	end

	local equipSkinEv = Remotes.GetEvent("EquipSkin")
	equipSkinEv.OnServerEvent:Connect(function(player: Player, skinId: any)
		if type(skinId) ~= "string" or not SkinsData.Get(skinId) then return end
		local profile = PlayerDataService.GetProfile(player)
		if profile.UnlockedSkins[skinId] then
			profile.EquippedSkin = skinId
			PlayerDataService.SyncToClient(player)
		end
	end)

	local reqFn = Remotes.GetFunction("RequestData")
	reqFn.OnServerInvoke = function(player: Player)
		return PlayerDataService.GetProfile(player)
	end

	local selectEv = Remotes.GetEvent("SelectLoadout")
	selectEv.OnServerEvent:Connect(function(player: Player, loadoutTable: any)
		local inMatch = player:GetAttribute("InMatch") == true
		if inMatch and player:GetAttribute("CanSelectLoadout") ~= true then
			return
		end
		PlayerDataService.SetLoadout(player, loadoutTable, false)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		PlayerDataService.SavePlayer(player)
		profiles[player.UserId] = nil
	end)

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			PlayerDataService.SavePlayer(player)
		end
	end)
end

return PlayerDataService
