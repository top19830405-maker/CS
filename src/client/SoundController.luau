--!strict
-- RIVALS Client Sound Controller: 2D crisp FPS audio & 3D spatial sound effects with pitch variation

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundData = require(Shared:WaitForChild("SoundData"))

local SoundController = {}

local sfxFolder: Folder? = nil
local masterVolume = 1.0

function SoundController.Init()
	local existing = SoundService:FindFirstChild("RIVALS_SFX")
	if existing and existing:IsA("Folder") then
		sfxFolder = existing
	else
		local f = Instance.new("Folder")
		f.Name = "RIVALS_SFX"
		f.Parent = SoundService
		sfxFolder = f
	end
end

local function createSound(profile: SoundData.SoundProfile, volumeScale: number?): Sound
	local s = Instance.new("Sound")
	s.SoundId = profile.Id
	s.Volume = profile.Volume * (volumeScale or 1) * masterVolume
	local jitter = profile.PitchJitter or 0
	local offset = if jitter > 0 then (math.random() * 2 - 1) * jitter else 0
	s.PlaybackSpeed = math.max(0.25, profile.Pitch + offset)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 12
	s.RollOffMaxDistance = 140
	return s
end

-- Play 2D crisp local sound (hitmarkers, own gunshots, UI, reloads, movement)
function SoundController.Play(effectKey: string, volumeScale: number?)
	local profile = SoundData.Effects[effectKey]
	if not profile then return end
	if not sfxFolder then
		SoundController.Init()
	end
	pcall(function()
		local s = createSound(profile, volumeScale)
		s.Parent = sfxFolder or SoundService
		s:Play()
		Debris:AddItem(s, 3.0)
	end)
end

-- Play 3D positional sound in world space (explosions, enemy gunshots, deflects, horns)
function SoundController.PlayAt(effectKey: string, position: Vector3, volumeScale: number?)
	local profile = SoundData.Effects[effectKey]
	if not profile then return end
	pcall(function()
		local anchor = Instance.new("Part")
		anchor.Name = "SFXAnchor"
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.CFrame = CFrame.new(position)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Parent = workspace

		local s = createSound(profile, volumeScale)
		s.Parent = anchor
		s:Play()
		Debris:AddItem(anchor, 3.0)
	end)
end

function SoundController.PlayWeaponFire(weaponId: string, volumeScale: number?)
	local key = SoundData.GetWeaponFireKey(weaponId)
	SoundController.Play(key, volumeScale)
end

function SoundController.PlayWeaponFireAt(weaponId: string, position: Vector3, volumeScale: number?)
	local key = SoundData.GetWeaponFireKey(weaponId)
	SoundController.PlayAt(key, position, volumeScale)
end

return SoundController
