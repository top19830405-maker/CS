--!strict
-- RIVALS Client Entry Point
-- Locks First-Person camera, initializes MovementController, HUDController, WeaponController, and MenuController

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ClientFolder = script.Parent
local SoundController = require(ClientFolder:WaitForChild("SoundController"))
local MovementController = require(ClientFolder:WaitForChild("MovementController"))
local HUDController = require(ClientFolder:WaitForChild("HUDController"))
local WeaponController = require(ClientFolder:WaitForChild("WeaponController"))
local MenuController = require(ClientFolder:WaitForChild("MenuController"))

local localPlayer = Players.LocalPlayer

local function setupCameraForCharacter(char: Model?)
	localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		if char then
			local hum = char:WaitForChild("Humanoid", 5)
			if hum and hum:IsA("Humanoid") then
				cam.CameraSubject = hum
			end
		end
	end
end

-- Enforce First-Person Camera Mode
UserInputService.MouseIconEnabled = false
task.spawn(setupCameraForCharacter, localPlayer.Character)

-- Initialize all client controllers in dependency order
SoundController.Init()
MovementController.Init(SoundController)
HUDController.Init(SoundController)
WeaponController.Init({
	MovementController = MovementController,
	HUDController = HUDController,
	SoundController = SoundController,
})
MenuController.Init({
	MovementController = MovementController,
	WeaponController = WeaponController,
	HUDController = HUDController,
	SoundController = SoundController,
})

-- Sync Player Data & Match State events
Remotes.GetEvent("SyncPlayerData").OnClientEvent:Connect(function(profile)
	MenuController.SyncPlayerData(profile)
end)

Remotes.GetEvent("MatchStateChanged").OnClientEvent:Connect(function(state, payload)
	MenuController.HandleMatchState(state, payload)
end)

-- Fetch initial profile from server
task.spawn(function()
	local ok, profile = pcall(function()
		return Remotes.GetFunction("RequestData"):InvokeServer()
	end)
	if ok and profile then
		MenuController.SyncPlayerData(profile)
	end
end)

-- Reset weapons and camera cleanly on respawn
localPlayer.CharacterAdded:Connect(function(char)
	setupCameraForCharacter(char)
	WeaponController.ResetAllAmmo()
end)

print("[RIVALS] Client initialized successfully.")
