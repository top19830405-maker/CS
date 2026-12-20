--!strict
-- Sound ID & acoustic profile definitions for RIVALS (weapons, hitmarkers, movement, abilities, UI)
-- Uses classic public Roblox sound IDs with tuned playback speed & volume profiles.

export type SoundProfile = {
	Id: string,
	Volume: number,
	Pitch: number,
	PitchJitter: number?,
}

local SoundData = {}

-- Classic verified public Roblox Sound IDs
local SFX_GUN_RIFLE = "rbxassetid://168143115"
local SFX_GUN_SNIPER = "rbxassetid://168143115"
local SFX_GUN_SHOTGUN = "rbxassetid://168143115"
local SFX_GUN_PISTOL = "rbxassetid://168143115"
local SFX_RELOAD = "rbxassetid://160432334"
local SFX_EQUIP = "rbxassetid://12222225"
local SFX_MELEE_SWING = "rbxassetid://12222216"
local SFX_DEFLECT_PING = "rbxassetid://12222084"
local SFX_HIT_NORMAL = "rbxassetid://160432334"
local SFX_HIT_HEADSHOT = "rbxassetid://12222084"
local SFX_HIT_KILL = "rbxassetid://12222253"
local SFX_EXPLOSION = "rbxassetid://12222084"
local SFX_SLIDE = "rbxassetid://12222216"
local SFX_JUMP = "rbxassetid://12222200"
local SFX_UI_CLICK = "rbxassetid://12221976"
local SFX_UI_BUY = "rbxassetid://12222253"
local SFX_ROUND_WIN = "rbxassetid://12222253"
local SFX_ROUND_START = "rbxassetid://12222124"
local SFX_HEAL = "rbxassetid://12222124"
local SFX_HORN = "rbxassetid://12222084"

SoundData.Effects = {
	-- Weapons
	Fire_AssaultRifle = { Id = SFX_GUN_RIFLE, Volume = 0.45, Pitch = 1.15, PitchJitter = 0.08 },
	Fire_BurstRifle = { Id = SFX_GUN_RIFLE, Volume = 0.48, Pitch = 1.32, PitchJitter = 0.06 },
	Fire_Sniper = { Id = SFX_GUN_SNIPER, Volume = 0.85, Pitch = 0.58, PitchJitter = 0.04 },
	Fire_Shotgun = { Id = SFX_GUN_SHOTGUN, Volume = 0.78, Pitch = 0.72, PitchJitter = 0.06 },
	Fire_Bow = { Id = SFX_MELEE_SWING, Volume = 0.55, Pitch = 1.45, PitchJitter = 0.08 },
	Fire_PaintballGun = { Id = SFX_JUMP, Volume = 0.45, Pitch = 1.65, PitchJitter = 0.12 },
	Fire_Minigun = { Id = SFX_GUN_RIFLE, Volume = 0.35, Pitch = 1.45, PitchJitter = 0.10 },
	Fire_Handgun = { Id = SFX_GUN_PISTOL, Volume = 0.48, Pitch = 1.45, PitchJitter = 0.07 },
	Fire_Revolver = { Id = SFX_GUN_PISTOL, Volume = 0.68, Pitch = 0.88, PitchJitter = 0.05 },
	Fire_Uzi = { Id = SFX_GUN_PISTOL, Volume = 0.38, Pitch = 1.65, PitchJitter = 0.10 },
	Fire_FlareGun = { Id = SFX_EXPLOSION, Volume = 0.55, Pitch = 1.35, PitchJitter = 0.06 },
	Fire_Daggers = { Id = SFX_MELEE_SWING, Volume = 0.50, Pitch = 1.80, PitchJitter = 0.10 },

	-- Reload / Equip / Melee
	ReloadStart = { Id = SFX_RELOAD, Volume = 0.42, Pitch = 0.95, PitchJitter = 0.04 },
	ReloadDone = { Id = SFX_EQUIP, Volume = 0.45, Pitch = 1.35, PitchJitter = 0.04 },
	Equip = { Id = SFX_EQUIP, Volume = 0.32, Pitch = 1.25, PitchJitter = 0.06 },
	MeleeSwing = { Id = SFX_MELEE_SWING, Volume = 0.55, Pitch = 1.10, PitchJitter = 0.12 },
	Deflect = { Id = SFX_DEFLECT_PING, Volume = 0.75, Pitch = 1.85, PitchJitter = 0.08 },
	Dash = { Id = SFX_SLIDE, Volume = 0.62, Pitch = 1.55, PitchJitter = 0.08 },
	BuildWall = { Id = SFX_EQUIP, Volume = 0.60, Pitch = 0.75, PitchJitter = 0.05 },

	-- Combat Feedback (RIVALS signature crisp hitmarkers)
	HitNormal = { Id = SFX_HIT_NORMAL, Volume = 0.55, Pitch = 1.75, PitchJitter = 0.06 },
	HitHeadshot = { Id = SFX_HIT_HEADSHOT, Volume = 0.75, Pitch = 2.15, PitchJitter = 0.05 },
	HitKill = { Id = SFX_HIT_KILL, Volume = 0.80, Pitch = 1.35, PitchJitter = 0.04 },

	-- Utilities & Movement
	Explosion = { Id = SFX_EXPLOSION, Volume = 0.85, Pitch = 0.52, PitchJitter = 0.06 },
	Flashbang = { Id = SFX_DEFLECT_PING, Volume = 0.72, Pitch = 2.40, PitchJitter = 0.03 },
	Heal = { Id = SFX_HEAL, Volume = 0.60, Pitch = 1.40, PitchJitter = 0.04 },
	WarHorn = { Id = SFX_HORN, Volume = 0.75, Pitch = 0.65, PitchJitter = 0.03 },
	Slide = { Id = SFX_SLIDE, Volume = 0.40, Pitch = 0.85, PitchJitter = 0.08 },
	DoubleJump = { Id = SFX_JUMP, Volume = 0.48, Pitch = 1.35, PitchJitter = 0.08 },

	-- UI & Match Events
	UIClick = { Id = SFX_UI_CLICK, Volume = 0.35, Pitch = 1.20, PitchJitter = 0.05 },
	UIBuy = { Id = SFX_UI_BUY, Volume = 0.65, Pitch = 1.15, PitchJitter = 0.03 },
	RoundStart = { Id = SFX_ROUND_START, Volume = 0.60, Pitch = 1.05, PitchJitter = 0.02 },
	RoundWin = { Id = SFX_ROUND_WIN, Volume = 0.70, Pitch = 1.20, PitchJitter = 0.02 },
	RoundLose = { Id = SFX_EXPLOSION, Volume = 0.55, Pitch = 0.60, PitchJitter = 0.02 },
} :: { [string]: SoundProfile }

function SoundData.GetWeaponFireKey(weaponId: string): string
	local key = "Fire_" .. weaponId
	if SoundData.Effects[key] then
		return key
	end
	return "Fire_AssaultRifle"
end

return SoundData
