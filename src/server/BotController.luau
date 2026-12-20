--!strict
-- Controls Shooting Range Dummies (3x 150 HP + 2x Infinite DPS) and 1v1 VS BOT AI Opponent

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapsData = require(Shared:WaitForChild("MapsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local BotController = {}

type MatchBotState = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Head: BasePart,
	Active: boolean,
	Team: string,
	GetTargets: () -> { Player },
	OnDied: (Model) -> (),
	LastFireTime: number,
	StrafeDir: number,
	NextStrafeSwitch: number,
	DeadNotified: boolean,
}

local matchBots: { [string]: MatchBotState } = {}
local rangeFolder: Folder? = nil

local onBotDamagePlayer: ((botModel: Model, targetPlayer: Player, damage: number, isHeadshot: boolean, origin: Vector3, hitPos: Vector3) -> ())? = nil

-- Builds a clean R6-style humanoid rig with Head, Torso, Limbs, HumanoidRootPart, and Overhead Health/Label
local function createRigModel(name: string, shirtColor: Color3, maxHealth: number, spawnCF: CFrame, labelText: string): (Model, Humanoid, BasePart, BasePart)
	local model = Instance.new("Model")
	model.Name = name

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.CFrame = spawnCF
	root.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Color = shirtColor
	torso.Material = Enum.Material.SmoothPlastic
	torso.CFrame = spawnCF
	torso.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.35, 1.35, 1.35)
	head.Color = Color3.fromRGB(235, 200, 165)
	head.Material = Enum.Material.SmoothPlastic
	head.CFrame = spawnCF * CFrame.new(0, 1.65, 0)
	head.Parent = model

	local function attachPart(pName: string, size: Vector3, offset: Vector3, col: Color3)
		local p = Instance.new("Part")
		p.Name = pName
		p.Size = size
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CFrame = spawnCF * CFrame.new(offset)
		p.Parent = model

		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = p
		w.Parent = p
		return p
	end

	attachPart("LeftArm", Vector3.new(0.8, 1.8, 0.8), Vector3.new(-1.45, 0, 0), shirtColor)
	attachPart("RightArm", Vector3.new(0.8, 1.8, 0.8), Vector3.new(1.45, 0, 0), shirtColor)
	attachPart("LeftLeg", Vector3.new(0.85, 2.0, 0.85), Vector3.new(-0.5, -2.0, 0), Color3.fromRGB(36, 40, 50))
	attachPart("RightLeg", Vector3.new(0.85, 2.0, 0.85), Vector3.new(0.5, -2.0, 0), Color3.fromRGB(36, 40, 50))

	local rootWeld = Instance.new("WeldConstraint")
	rootWeld.Part0 = root
	rootWeld.Part1 = torso
	rootWeld.Parent = torso

	local headWeld = Instance.new("WeldConstraint")
	headWeld.Part0 = torso
	headWeld.Part1 = head
	headWeld.Parent = head

	-- Overhead Name & HP Bar
	local bb = Instance.new("BillboardGui")
	bb.Name = "BotOverhead"
	bb.Size = UDim2.fromOffset(140, 44)
	bb.StudsOffset = Vector3.new(0, 2.4, 0)
	bb.MaxDistance = 120
	bb.Parent = head

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "Title"
	nameLbl.Size = UDim2.new(1, 0, 0.52, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.Text = labelText
	nameLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLbl.TextStrokeTransparency = 0.3
	nameLbl.TextScaled = true
	nameLbl.Parent = bb

	local hpBack = Instance.new("Frame")
	hpBack.Size = UDim2.new(0.9, 0, 0.32, 0)
	hpBack.Position = UDim2.new(0.05, 0, 0.60, 0)
	hpBack.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	hpBack.BorderSizePixel = 0
	hpBack.Parent = bb

	local hpCorner = Instance.new("UICorner")
	hpCorner.CornerRadius = UDim.new(0, 4)
	hpCorner.Parent = hpBack

	local hpFill = Instance.new("Frame")
	hpFill.Name = "HPFill"
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = shirtColor
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBack

	local hpFillCorner = Instance.new("UICorner")
	hpFillCorner.CornerRadius = UDim.new(0, 4)
	hpFillCorner.Parent = hpFill

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxHealth
	hum.Health = maxHealth
	hum.WalkSpeed = 17
	hum.JumpHeight = 7.5
	hum.HipHeight = 2.0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	hum.HealthChanged:Connect(function(newHp)
		if maxHealth > 0 and maxHealth < 100000 then
			hpFill.Size = UDim2.fromScale(math.clamp(newHp / maxHealth, 0, 1), 1)
		end
	end)

	model.PrimaryPart = root
	return model, hum, root, head
end

function BotController.SpawnRangeDummies()
	if rangeFolder then
		rangeFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "RangeDummies"
	folder.Parent = workspace
	rangeFolder = folder

	local center = MapsData.ShootingRangeCenter

	-- 3 Red 150 HP Dummies (Respawn after 3s)
	local redPositions = {
		center + Vector3.new(-18, 3, -6),
		center + Vector3.new(-6, 3, -8),
		center + Vector3.new(6, 3, -6),
	}

	local function spawnRedDummy(idx: number, pos: Vector3)
		if not rangeFolder or not rangeFolder.Parent then return end
		local cf = CFrame.new(pos, pos + Vector3.new(0, 0, 10))
		local model, hum, root = createRigModel(
			"TargetDummy_" .. tostring(idx),
			Config.Colors.TeamB,
			Config.MaxHealth,
			cf,
			"TARGET (150 HP)"
		)
		root.Anchored = true
		model:SetAttribute("IsDummy", true)
		model:SetAttribute("Team", "Dummy")
		model.Parent = rangeFolder

		hum.Died:Connect(function()
			task.delay(3, function()
				if model and model.Parent then
					model:Destroy()
				end
				spawnRedDummy(idx, pos)
			end)
		end)
	end

	for i, pos in ipairs(redPositions) do
		spawnRedDummy(i, pos)
	end

	-- 2 Purple Infinite HP DPS Test Dummies
	local purplePositions = {
		center + Vector3.new(16, 3, -6),
		center + Vector3.new(24, 3, -6),
	}

	for i, pos in ipairs(purplePositions) do
		local cf = CFrame.new(pos, pos + Vector3.new(0, 0, 10))
		local model, hum, root = createRigModel(
			"DPSDummy_" .. tostring(i),
			Color3.fromRGB(165, 75, 255),
			1000000,
			cf,
			"DPS DUMMY (∞ HP)"
		)
		root.Anchored = true
		model:SetAttribute("IsDummy", true)
		model:SetAttribute("IsDPSDummy", true)
		model:SetAttribute("Team", "Dummy")
		model.Parent = rangeFolder

		-- Keep health topped up so it never dies
		hum.HealthChanged:Connect(function(hp)
			if hp < 900000 then
				hum.Health = 1000000
			end
		end)
	end
end

function BotController.SpawnMatchBot(
	matchId: string,
	spawnCF: CFrame,
	team: string,
	getTargetsFn: () -> { Player },
	onDiedFn: (Model) -> ()
): Model
	BotController.DespawnMatchBot(matchId)

	local model, hum, root, head = createRigModel(
		"RIVALS_BOT",
		Config.Colors.TeamB,
		Config.MaxHealth,
		spawnCF,
		"🤖 RIVALS BOT"
	)
	model:SetAttribute("IsMatchBot", true)
	model:SetAttribute("MatchId", matchId)
	model:SetAttribute("Team", team)
	model.Parent = workspace

	local state: MatchBotState = {
		Model = model,
		Humanoid = hum,
		Root = root,
		Head = head,
		Active = false,
		Team = team,
		GetTargets = getTargetsFn,
		OnDied = onDiedFn,
		LastFireTime = 0,
		StrafeDir = 1,
		NextStrafeSwitch = os.clock() + 1.5,
		DeadNotified = false,
	}

	hum.Died:Connect(function()
		if not state.DeadNotified then
			state.DeadNotified = true
			state.Active = false
			onDiedFn(model)
		end
	end)

	matchBots[matchId] = state
	return model
end

function BotController.ResetMatchBot(matchId: string, spawnCF: CFrame)
	local state = matchBots[matchId]
	if not state then return end

	if not state.Model or not state.Model.Parent or state.Humanoid.Health <= 0 then
		-- Recreate fresh bot rig for new round
		BotController.SpawnMatchBot(matchId, spawnCF, state.Team, state.GetTargets, state.OnDied)
		return
	end

	state.DeadNotified = false
	state.Humanoid.Health = Config.MaxHealth
	state.Root.AssemblyLinearVelocity = Vector3.zero
	state.Model:PivotTo(spawnCF)
end

function BotController.SetMatchBotActive(matchId: string, active: boolean)
	local state = matchBots[matchId]
	if state then
		state.Active = active
		if state.Root then
			state.Root.Anchored = not active
		end
	end
end

function BotController.DespawnMatchBot(matchId: string)
	local state = matchBots[matchId]
	if state then
		if state.Model and state.Model.Parent then
			state.Model:Destroy()
		end
		matchBots[matchId] = nil
	end
end

local currentDifficultyId = "Normal"

local function getDifficultySpec()
	return (Config.BotDifficulties :: any)[currentDifficultyId] or Config.BotDifficulties.Normal
end

function BotController.SetDifficulty(diffId: string)
	if (Config.BotDifficulties :: any)[diffId] then
		currentDifficultyId = diffId
		local spec = getDifficultySpec()
		for _, bot in pairs(matchBots) do
			if bot.Humanoid and bot.Humanoid.Parent then
				bot.Humanoid.WalkSpeed = spec.WalkSpeed
			end
			local bb = bot.Head and bot.Head:FindFirstChild("BotOverhead")
			local ttl = if bb then bb:FindFirstChild("Title") else nil
			if ttl and ttl:IsA("TextLabel") then
				ttl.Text = "🤖 BOT [" .. spec.Label .. "]"
			end
		end
	end
end

function BotController.GetDifficulty(): string
	return currentDifficultyId
end

function BotController.GetMatchBot(matchId: string): Model?
	local state = matchBots[matchId]
	return if state then state.Model else nil
end

function BotController.Init(deps: {
	OnBotHitPlayer: (botModel: Model, targetPlayer: Player, damage: number, isHeadshot: boolean, origin: Vector3, hitPos: Vector3) -> (),
})
	onBotDamagePlayer = deps.OnBotHitPlayer
	BotController.SpawnRangeDummies()

	Remotes.GetEvent("SetBotDifficulty").OnServerEvent:Connect(function(player: Player, diffId: any)
		if type(diffId) == "string" and (Config.BotDifficulties :: any)[diffId] then
			BotController.SetDifficulty(diffId)
			local spec = getDifficultySpec()
			Remotes.GetEvent("Announcement"):FireClient(player, "🤖 AI 強度已調整為：" .. spec.Label, spec.Color)
		end
	end)

	-- AI Heartbeat loop for all active match bots
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local diff = getDifficultySpec()

		for _, bot in pairs(matchBots) do
			if not bot.Active or bot.Humanoid.Health <= 0 or not bot.Root.Parent then
				continue
			end

			bot.Humanoid.WalkSpeed = diff.WalkSpeed

			local targets = bot.GetTargets()
			local bestTarget: Player? = nil
			local bestRoot: BasePart? = nil
			local bestDist = math.huge

			for _, p in ipairs(targets) do
				local char = p.Character
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				local r = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if hum and hum.Health > 0 and r and r:IsA("BasePart") then
					local d = (r.Position - bot.Root.Position).Magnitude
					if d < bestDist then
						bestDist = d
						bestTarget = p
						bestRoot = r
					end
				end
			end

			if not bestTarget or not bestRoot then
				continue
			end

			-- Face target smoothly
			local botPos = bot.Root.Position
			local targetPos = bestRoot.Position
			local flatDir = Vector3.new(targetPos.X - botPos.X, 0, targetPos.Z - botPos.Z)
			if flatDir.Magnitude > 0.1 then
				local unitFlat = flatDir.Unit
				bot.Root.CFrame = CFrame.lookAt(botPos, botPos + unitFlat)

				-- Strafe & spacing movement
				if now >= bot.NextStrafeSwitch then
					bot.StrafeDir = -bot.StrafeDir
					bot.NextStrafeSwitch = now + 0.9 + math.random() * 1.2
					if math.random() < diff.JumpChance then
						bot.Humanoid.Jump = true
					end
				end

				local rightVec = Vector3.new(-unitFlat.Z, 0, unitFlat.X)
				local moveVec = rightVec * bot.StrafeDir * 12
				if bestDist > 42 then
					moveVec += unitFlat * 18
				elseif bestDist < 16 then
					moveVec -= unitFlat * 10
				end
				bot.Humanoid:MoveTo(botPos + moveVec)
			end

			-- Fire at target using selected AI difficulty accuracy & fire rate
			if now - bot.LastFireTime >= diff.FireInterval and bestDist <= 145 then
				bot.LastFireTime = now
				local origin = bot.Head.Position
				local aimPoint = targetPos + Vector3.new(0, 0.85, 0)
				local sp = diff.Spread
				local spread = Vector3.new(
					(math.random() - 0.5) * sp,
					(math.random() - 0.5) * (sp * 0.8),
					(math.random() - 0.5) * sp
				)
				local dir = ((aimPoint + spread) - origin).Unit

				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { bot.Model }

				local result = workspace:Raycast(origin, dir * 160, params)
				local hitPos = if result then result.Position else origin + dir * 160

				-- Broadcast tracer visual
				Remotes.GetEvent("WeaponEffect"):FireAllClients(0, "AssaultRifle", origin, hitPos, "BulletTracer", {
					Color = diff.Color,
				})

				if result and result.Instance and bestTarget.Character and result.Instance:IsDescendantOf(bestTarget.Character) then
					local isHead = result.Instance.Name == "Head"
					local dmg = if isHead then diff.HeadDamage else diff.BodyDamage
					if onBotDamagePlayer then
						onBotDamagePlayer(bot.Model, bestTarget, dmg, isHead, origin, hitPos)
					end
				end
			end
		end
	end)
end

return BotController
