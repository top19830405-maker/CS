--!strict
-- Unified RemoteEvent and RemoteFunction registry (Zero race conditions)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local FOLDER_NAME = "Remotes"

local EVENT_NAMES = {
	-- Client -> Server
	"FireWeapon",
	"ReloadWeapon",
	"EquipWeapon",
	"UseAbility",
	"VoteMap",
	"SelectLoadout",
	"LockLoadout",
	"SetChainsawState",
	"EquipSkin",
	"SetBotDifficulty",

	-- Server -> Client
	"SyncPlayerData",
	"MatchStateChanged",
	"HitConfirm",
	"KillFeedEvent",
	"WeaponEffect",
	"Announcement",
	"StatusEffect",
	"Knockback",
}

local FUNCTION_NAMES = {
	"BuyWeapon",
	"BuySkin",
	"RequestData",
}

local cachedFolder: Folder? = nil
local cachedRemotes: { [string]: Instance } = {}

function Remotes.InitServer(): Folder
	assert(RunService:IsServer(), "Remotes.InitServer() can only be called on the server")

	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end

	for _, name in ipairs(EVENT_NAMES) do
		local existing = folder:FindFirstChild(name)
		if not existing then
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
			cachedRemotes[name] = ev
		else
			cachedRemotes[name] = existing
		end
	end

	for _, name in ipairs(FUNCTION_NAMES) do
		local existing = folder:FindFirstChild(name)
		if not existing then
			local fn = Instance.new("RemoteFunction")
			fn.Name = name
			fn.Parent = folder
			cachedRemotes[name] = fn
		else
			cachedRemotes[name] = existing
		end
	end

	cachedFolder = folder :: Folder
	return folder :: Folder
end

function Remotes.GetFolder(): Folder
	if cachedFolder then
		return cachedFolder
	end
	if RunService:IsServer() then
		return Remotes.InitServer()
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 30)
	assert(folder and folder:IsA("Folder"), "ReplicatedStorage.Remotes folder not found")
	cachedFolder = folder
	return folder
end

function Remotes.GetEvent(name: string): RemoteEvent
	local existing = cachedRemotes[name]
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local folder = Remotes.GetFolder()
	local inst = folder:WaitForChild(name, 30)
	assert(inst and inst:IsA("RemoteEvent"), "RemoteEvent not found: " .. name)
	cachedRemotes[name] = inst
	return inst
end

function Remotes.GetFunction(name: string): RemoteFunction
	local existing = cachedRemotes[name]
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	local folder = Remotes.GetFolder()
	local inst = folder:WaitForChild(name, 30)
	assert(inst and inst:IsA("RemoteFunction"), "RemoteFunction not found: " .. name)
	cachedRemotes[name] = inst
	return inst
end

return Remotes
