--!strict
-- RIVALS Client Entry Point
-- Locks First-Person camera, initializes MovementController, HUDController, WeaponController, and MenuController

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ClientFolder = script.Parent
local MovementController = require(ClientFolder:WaitForChild("MovementController"))
local HUDController = require(ClientFolder:WaitForChild("HUDController"))
local WeaponController = require(ClientFolder:WaitForChild("WeaponController"))
local MenuController = require(ClientFolder:WaitForChild("MenuController"))

local localPlayer = Players.LocalPlayer

-- Enforce First-Person Camera Mode
localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
UserInputService.MouseIconEnabled = false

-- Initialize all client controllers in dependency order
MovementController.Init()
HUDController.Init()
WeaponController.Init({
	MovementController = MovementController,
	HUDController = HUDController,
})
MenuController.Init({
	MovementController = MovementController,
	WeaponController = WeaponController,
	HUDController = HUDController,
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

-- Reset weapons cleanly on respawn
localPlayer.CharacterAdded:Connect(function()
	localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	WeaponController.ResetAllAmmo()
end)

print("[RIVALS] Client initialized successfully.")
