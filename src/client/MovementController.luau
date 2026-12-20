--!strict
-- High-fluidity RIVALS movement: 20 studs/s, Crouch, Slide (44 studs/s + slope boost), Slide Jump (90% momentum + Air Strafing), Double Jump, Scythe Dash, Knockback

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MovementController = {}

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera
local soundCtrl: any = nil

-- State
local isMenuOpen = false
local weaponMoveMod = 0
local weaponDoubleJumps = 0
local chainsawCharging = false
local warHornUntil = 0
local adsFovOverride: number? = nil

local isCrouching = false
local isSliding = false
local slideEndTime = 0
local slideCooldownEnd = 0
local slideDir = Vector3.zero
local slideCurrentSpeed = 0

local airMomentum = Vector3.zero
local hasAirMomentum = false
local doubleJumpsUsed = 0
local wasGrounded = true

local dashEndTime = 0
local dashVelocity = Vector3.zero

local currentCamOffsetY = 0
local currentCamRoll = 0

local function getCharacterParts(): (Model?, Humanoid?, BasePart?)
	local char = localPlayer.Character
	if not char then return nil, nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") then
		return char, nil, nil
	end
	return char, hum, root
end

local function isHumanoidGrounded(hum: Humanoid): boolean
	local st = hum:GetState()
	return st ~= Enum.HumanoidStateType.Freefall
		and st ~= Enum.HumanoidStateType.Jumping
		and st ~= Enum.HumanoidStateType.FallingDown
end

local function spawnAirRing(pos: Vector3, color: Color3)
	local ring = Instance.new("Part")
	ring.Name = "AirRingVFX"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.25, 4.5, 4.5)
	ring.CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.25
	ring.Parent = workspace

	task.spawn(function()
		for i = 1, 10 do
			if not ring.Parent then break end
			ring.Size = Vector3.new(0.2, 4.5 + i * 0.45, 4.5 + i * 0.45)
			ring.Transparency = 0.25 + (i / 10) * 0.75
			task.wait(0.02)
		end
		if ring.Parent then ring:Destroy() end
	end)
end

local function resetMovementState()
	isCrouching = false
	isSliding = false
	slideEndTime = 0
	slideCurrentSpeed = 0
	airMomentum = Vector3.zero
	hasAirMomentum = false
	doubleJumpsUsed = 0
	wasGrounded = true
	dashEndTime = 0
	dashVelocity = Vector3.zero
	warHornUntil = 0
	chainsawCharging = false
	adsFovOverride = nil
	currentCamOffsetY = 0
	currentCamRoll = 0
end

function MovementController.SetMenuOpen(open: boolean)
	isMenuOpen = open
end

function MovementController.SetWeaponModifiers(moveMod: number, doubleJumps: number)
	weaponMoveMod = moveMod
	weaponDoubleJumps = doubleJumps
end

function MovementController.SetChainsawCharging(active: boolean)
	chainsawCharging = active
end

function MovementController.SetAdsFOV(fov: number?)
	adsFovOverride = fov
end

function MovementController.ApplyWarHornBoost(duration: number)
	warHornUntil = math.max(warHornUntil, os.clock() + duration)
end

function MovementController.TriggerScytheDash()
	local _, hum, root = getCharacterParts()
	if not hum or not root or hum.Health <= 0 then return end
	local cam = workspace.CurrentCamera
	if not cam then return end

	local dir = cam.CFrame.LookVector
	dashVelocity = dir.Unit * Config.Movement.ScytheDashSpeed
	dashEndTime = os.clock() + Config.Movement.ScytheDashDuration
	isSliding = false
	hasAirMomentum = true
	airMomentum = Vector3.new(dashVelocity.X, 0, dashVelocity.Z) * 0.75
	spawnAirRing(root.Position, Color3.fromRGB(175, 75, 255))
	if soundCtrl then soundCtrl.Play("Dash") end
end

function MovementController.GetCurrentSpeed(): number
	local _, _, root = getCharacterParts()
	if not root then return 0 end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude
end

function MovementController.IsGrounded(): boolean
	local _, hum = getCharacterParts()
	if not hum then return true end
	return isHumanoidGrounded(hum)
end

local function startCrouchOrSlide(isShiftKey: boolean?)
	if isMenuOpen then return end
	local _, hum, root = getCharacterParts()
	if not hum or not root or hum.Health <= 0 then return end

	local grounded = isHumanoidGrounded(hum)
	local horizVel = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
	local speed = horizVel.Magnitude
	local now = os.clock()

	local minSpeed = if isShiftKey then 6 else Config.Movement.SlideTriggerMinSpeed
	local isMoving = speed >= minSpeed or (isShiftKey and hum.MoveDirection.Magnitude > 0.1)

	if grounded and isMoving and now >= slideCooldownEnd then
		isSliding = true
		isCrouching = false
		slideEndTime = now + Config.Movement.SlideDuration
		slideCooldownEnd = now + Config.Movement.SlideCooldown
		local cam = workspace.CurrentCamera
		if hum.MoveDirection.Magnitude > 0.1 then
			slideDir = hum.MoveDirection.Unit
		elseif speed > 1 then
			slideDir = horizVel.Unit
		elseif cam then
			local look = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
			slideDir = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		else
			slideDir = Vector3.new(0, 0, -1)
		end
		slideCurrentSpeed = math.max(Config.Movement.SlideStartSpeed, speed)
		if soundCtrl then soundCtrl.Play("Slide") end
	else
		isCrouching = true
	end
end

local function stopCrouchOrSlide()
	isCrouching = false
	isSliding = false
end

local function handleJumpRequest()
	if isMenuOpen then return end
	local _, hum, root = getCharacterParts()
	if not hum or not root or hum.Health <= 0 then return end

	-- Slide Jump: cancel slide and keep 90% horizontal momentum into the air!
	if isSliding then
		isSliding = false
		isCrouching = false
		local keepSpeed = slideCurrentSpeed * Config.Movement.SlideJumpMomentumKeep
		airMomentum = slideDir * keepSpeed
		hasAirMomentum = true
		local jumpVel = math.sqrt(2 * workspace.Gravity * Config.Movement.JumpHeight)
		root.AssemblyLinearVelocity = Vector3.new(airMomentum.X, jumpVel, airMomentum.Z)
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		spawnAirRing(root.Position, Config.Colors.TeamA)
		if soundCtrl then soundCtrl.Play("DoubleJump", 0.75) end
		return
	end

	-- Double Jump when airborne and holding Fists / Bow / Daggers
	if not isHumanoidGrounded(hum) and doubleJumpsUsed < weaponDoubleJumps then
		doubleJumpsUsed += 1
		local horiz = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
		local moveDir = hum.MoveDirection
		if moveDir.Magnitude > 0.1 then
			horiz = horiz + moveDir.Unit * Config.Movement.DoubleJumpHorizontalBoost
		end
		root.AssemblyLinearVelocity = Vector3.new(horiz.X, Config.Movement.DoubleJumpVerticalSpeed, horiz.Z)
		airMomentum = horiz
		hasAirMomentum = horiz.Magnitude > Config.Movement.BaseWalkSpeed
		spawnAirRing(root.Position, Config.Colors.Gold)
		if soundCtrl then soundCtrl.Play("DoubleJump") end
	end
end

function MovementController.Init(soundController: any?)
	soundCtrl = soundController
	localPlayer.CharacterAdded:Connect(function()
		resetMovementState()
	end)

	-- Server Knockback handler (Grenade Jump / Satchel Jump)
	Remotes.GetEvent("Knockback").OnClientEvent:Connect(function(impulse: any)
		if typeof(impulse) ~= "Vector3" then return end
		local _, hum, root = getCharacterParts()
		if not hum or not root or hum.Health <= 0 then return end

		root.AssemblyLinearVelocity = root.AssemblyLinearVelocity * 0.35 + impulse
		local horiz = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
		if horiz.Magnitude > Config.Movement.BaseWalkSpeed then
			airMomentum = horiz
			hasAirMomentum = true
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or isMenuOpen then return end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			startCrouchOrSlide(true)
		elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.C then
			startCrouchOrSlide(false)
		elseif input.KeyCode == Enum.KeyCode.Space then
			handleJumpRequest()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftShift
			or input.KeyCode == Enum.KeyCode.RightShift
			or input.KeyCode == Enum.KeyCode.LeftControl
			or input.KeyCode == Enum.KeyCode.C
		then
			stopCrouchOrSlide()
		end
	end)

	-- Physics & Camera loop
	RunService.RenderStepped:Connect(function(dt: number)
		camera = workspace.CurrentCamera
		local char, hum, root = getCharacterParts()
		if not char or not hum or not root or not camera then return end

		local now = os.clock()
		local grounded = isHumanoidGrounded(hum)

		-- Reset air counters on landing
		if grounded and not wasGrounded then
			doubleJumpsUsed = 0
			hasAirMomentum = false
		end
		wasGrounded = grounded

		-- Compute target WalkSpeed
		local warHornMult = if now < warHornUntil then 1.25 else 1.0
		local chainsawMult = if chainsawCharging then 1.85 else 1.0
		local baseSpeed = if isCrouching then Config.Movement.CrouchWalkSpeed else Config.Movement.BaseWalkSpeed
		hum.WalkSpeed = math.max(6, baseSpeed * (1 + weaponMoveMod) * warHornMult * chainsawMult)
		hum.JumpHeight = Config.Movement.JumpHeight

		-- Active Scythe Dash
		if now < dashEndTime then
			root.AssemblyLinearVelocity = dashVelocity
		elseif isSliding then
			if now >= slideEndTime or not grounded then
				isSliding = false
			else
				-- Slope detection via downward raycast
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { char }
				local groundRay = workspace:Raycast(root.Position, Vector3.new(0, -5, 0), params)

				local decayRate = (Config.Movement.SlideStartSpeed - Config.Movement.SlideEndSpeed) / Config.Movement.SlideDuration
				local vertBoost = root.AssemblyLinearVelocity.Y

				if groundRay then
					local normal = groundRay.Normal
					local slopeDot = slideDir:Dot(Vector3.new(normal.X, 0, normal.Z))
					if slopeDot > 0.08 then
						-- Downhill acceleration up to 52 studs/s
						slideCurrentSpeed = math.min(Config.Movement.SlideDownhillMaxSpeed, slideCurrentSpeed + 22 * dt)
					elseif slopeDot < -0.08 then
						-- Uphill Ramp Boost
						vertBoost = math.max(vertBoost, slideCurrentSpeed * 0.35)
						slideCurrentSpeed = math.max(Config.Movement.SlideEndSpeed, slideCurrentSpeed - decayRate * 0.7 * dt)
					else
						slideCurrentSpeed = math.max(Config.Movement.SlideEndSpeed, slideCurrentSpeed - decayRate * dt)
					end
				else
					slideCurrentSpeed = math.max(Config.Movement.SlideEndSpeed, slideCurrentSpeed - decayRate * dt)
				end

				root.AssemblyLinearVelocity = Vector3.new(slideDir.X * slideCurrentSpeed, vertBoost, slideDir.Z * slideCurrentSpeed)
			end
		elseif not grounded and hasAirMomentum then
			-- Maintain slide-jump / dash momentum in air + smooth Air Strafing
			local wishDir = hum.MoveDirection
			if wishDir.Magnitude > 0.05 then
				local speed = airMomentum.Magnitude
				local steered = (airMomentum + wishDir.Unit * Config.Movement.AirStrafeAccel * dt)
				if steered.Magnitude > speed then
					steered = steered.Unit * speed
				end
				airMomentum = steered
			end
			-- Slight air drag
			airMomentum = airMomentum * math.max(0.96, 1 - 0.15 * dt)
			if airMomentum.Magnitude < hum.WalkSpeed then
				hasAirMomentum = false
			else
				root.AssemblyLinearVelocity = Vector3.new(airMomentum.X, root.AssemblyLinearVelocity.Y, airMomentum.Z)
			end
		end

		-- Smooth Camera Height Offset & Slide Tilt
		local targetOffsetY = 0
		if isSliding then
			targetOffsetY = Config.Movement.SlideHeightOffset
		elseif isCrouching then
			targetOffsetY = Config.Movement.CrouchHeightOffset
		end
		currentCamOffsetY += (targetOffsetY - currentCamOffsetY) * math.min(1, dt * 14)
		hum.CameraOffset = Vector3.new(0, currentCamOffsetY, 0)

		-- Slide Camera Roll (+-4 degrees)
		local targetRoll = 0
		if isSliding then
			local rightDot = camera.CFrame.RightVector:Dot(slideDir)
			targetRoll = -math.clamp(rightDot, -1, 1) * Config.Movement.SlideRollDegrees
			if math.abs(targetRoll) < 1 then
				targetRoll = Config.Movement.SlideRollDegrees * 0.65
			end
		end
		currentCamRoll += (targetRoll - currentCamRoll) * math.min(1, dt * 12)
		if math.abs(currentCamRoll) > 0.05 then
			camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, math.rad(currentCamRoll))
		end

		-- Smooth Dynamic FOV
		local targetFov = Config.Movement.DefaultFOV
		if adsFovOverride then
			targetFov = adsFovOverride
		elseif isSliding or now < dashEndTime or now < warHornUntil or chainsawCharging then
			targetFov = Config.Movement.SlideFOV
		end
		camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 12)
	end)
end

return MovementController
