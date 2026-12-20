--!strict
-- Global configuration constants for RIVALS

local Config = {}

-- Core Combat & Match Rules
Config.MaxHealth = 150
Config.RoundsToWin = 5 -- First to 5 (FT5)
Config.Gravity = 196.2

-- Match Phase Durations (seconds)
Config.DuelPadCountdown = 3
Config.MapVoteDuration = 10
Config.LoadoutSelectDuration = 15
Config.RoundIntroDuration = 2
Config.RoundActiveDuration = 90
Config.RoundEndDuration = 3
Config.MatchEndDuration = 6

-- AI Bot Difficulty Tiers (Easy / Normal / Hard / Insane)
Config.BotDifficultyOrder = { "Easy", "Normal", "Hard", "Insane" }
Config.BotDifficulties = {
	Easy = {
		Id = "Easy",
		Label = "簡單 EASY",
		FireInterval = 0.68,
		Spread = 6.2,
		BodyDamage = 7,
		HeadDamage = 10,
		WalkSpeed = 13,
		JumpChance = 0.15,
		Color = Color3.fromRGB(46, 213, 115),
	},
	Normal = {
		Id = "Normal",
		Label = "普通 NORMAL",
		FireInterval = 0.40,
		Spread = 3.2,
		BodyDamage = 11,
		HeadDamage = 15,
		WalkSpeed = 17,
		JumpChance = 0.35,
		Color = Color3.fromRGB(0, 229, 255),
	},
	Hard = {
		Id = "Hard",
		Label = "困難 HARD",
		FireInterval = 0.24,
		Spread = 1.6,
		BodyDamage = 14,
		HeadDamage = 20,
		WalkSpeed = 20,
		JumpChance = 0.50,
		Color = Color3.fromRGB(255, 165, 45),
	},
	Insane = {
		Id = "Insane",
		Label = "地獄 INSANE",
		FireInterval = 0.15,
		Spread = 0.75,
		BodyDamage = 16,
		HeadDamage = 24,
		WalkSpeed = 22,
		JumpChance = 0.65,
		Color = Color3.fromRGB(255, 56, 128),
	},
}

-- Movement Parameters
Config.Movement = {
	BaseWalkSpeed = 20,
	CrouchWalkSpeed = 11,
	JumpHeight = 8.5,
	DefaultFOV = 80,
	SlideFOV = 92,
	SprintBoostFOV = 92,
	AdsFOV = 65,
	SniperAdsFOV = 25,

	CrouchHeightOffset = -1.5,
	SlideHeightOffset = -1.8,
	SlideTriggerMinSpeed = 15,
	SlideStartSpeed = 44,
	SlideEndSpeed = 16,
	SlideDownhillMaxSpeed = 52,
	SlideDuration = 0.65,
	SlideCooldown = 0.85,
	SlideRollDegrees = 4,

	SlideJumpMomentumKeep = 0.90,
	AirStrafeAccel = 48,
	DoubleJumpVerticalSpeed = 58,
	DoubleJumpHorizontalBoost = 6,
	ScytheDashSpeed = 65,
	ScytheDashDuration = 0.28,
}

-- Economy & Progression
Config.Economy = {
	StartingKeys = 150,
	MatchWinKeys = 8,
	MatchLossKeys = 3,
	LevelUpKeys = 10,

	KillXP = 25,
	HeadshotBonusXP = 10,
	RoundWinXP = 30,
	MatchWinXP = 120,
	MatchLossXP = 40,
}

function Config.GetRequiredXP(level: number): number
	return 100 + (math.max(1, level) - 1) * 50
end

-- Daily Tasks Definitions
Config.DailyTasks = {
	{
		Id = "DealDamage500",
		Title = "造成 500 傷害",
		Goal = 500,
		RewardKeys = 10,
		Stat = "Damage",
	},
	{
		Id = "GetKills3",
		Title = "完成 3 次擊殺",
		Goal = 3,
		RewardKeys = 10,
		Stat = "Kills",
	},
	{
		Id = "WinMatch1",
		Title = "贏得 1 場對決",
		Goal = 1,
		RewardKeys = 15,
		Stat = "Wins",
	},
}

-- Default Loadout (Free 0-Key Weapons)
Config.DefaultLoadout = {
	Primary = "AssaultRifle",
	Secondary = "Handgun",
	Melee = "Fists",
	Utility = "Grenade",
}

Config.SlotNames = {
	[1] = "Primary",
	[2] = "Secondary",
	[3] = "Melee",
	[4] = "Utility",
}

-- Win Streak Milestones for Server-Wide Announcement
Config.WinStreakAnnouncements = {
	[3] = true,
	[5] = true,
	[10] = true,
	[15] = true,
	[20] = true,
}

-- UI Theme Palette
Config.Colors = {
	BgDark = Color3.fromRGB(15, 18, 25),
	BgCard = Color3.fromRGB(24, 29, 40),
	BgCardHover = Color3.fromRGB(34, 42, 58),
	TeamA = Color3.fromRGB(0, 229, 255), -- Cyan
	TeamB = Color3.fromRGB(255, 71, 87), -- Orange-Red
	Gold = Color3.fromRGB(255, 211, 42),
	HitNormal = Color3.fromRGB(255, 255, 255),
	HitCrit = Color3.fromRGB(255, 211, 42),
	HitKill = Color3.fromRGB(255, 56, 56),
	Success = Color3.fromRGB(46, 213, 115),
	TextPrimary = Color3.fromRGB(245, 248, 255),
	TextMuted = Color3.fromRGB(158, 170, 192),
}

-- Duel Pad Modes
Config.DuelPadModes = {
	{ Id = "1v1_1", Label = "1v1 #1", TeamSize = 1, IsBot = false, Z = -30 },
	{ Id = "1v1_2", Label = "1v1 #2", TeamSize = 1, IsBot = false, Z = -18 },
	{ Id = "2v2_1", Label = "2v2", TeamSize = 2, IsBot = false, Z = -6 },
	{ Id = "3v3_1", Label = "3v3", TeamSize = 3, IsBot = false, Z = 6 },
	{ Id = "5v5_1", Label = "5v5", TeamSize = 5, IsBot = false, Z = 18 },
	{ Id = "1v1_bot", Label = "1v1 VS BOT", TeamSize = 1, IsBot = true, Z = 30 },
}

return Config
