--!strict
-- Pure-code Competitive FPS HUD: Dynamic Crosshair, Sniper Scope, Hitmarker, Floating Damage, Scoreboard, Kill Feed, Dual HP Bar, Ammo/Cooldown, Hotbar 1-4, Status Overlays

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local SkinsData = require(Shared:WaitForChild("SkinsData"))
local WeaponModelBuilder = require(Shared:WaitForChild("WeaponModelBuilder"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local HUDController = {}

local localPlayer = Players.LocalPlayer
local screenGui: ScreenGui
local soundCtrl: any = nil

-- Dynamic Crosshair refs
local crosshairContainer: Frame
local chTop: Frame, chBottom: Frame, chLeft: Frame, chRight: Frame
local sniperScopeFrame: Frame
local hitmarkerFrame: Frame
local hmLines: { Frame } = {}
local killPopupLabel: TextLabel

-- Top Scoreboard refs
local scoreboardFrame: Frame
local scoreALabel: TextLabel, scoreBLabel: TextLabel, timerLabel: TextLabel, phaseLabel: TextLabel
local dotsAContainer: Frame, dotsBContainer: Frame
local pipsA: { Frame } = {}
local pipsB: { Frame } = {}
local lobbyTopBar: Frame
local keysTopLabel: TextLabel, levelTopLabel: TextLabel, streakTopLabel: TextLabel

-- Kill Feed
local killFeedContainer: Frame

-- Bottom-Left HP & Buffs
local hpText: TextLabel
local hpFill: Frame, hpTrail: Frame
local statusBanner: TextLabel

-- Bottom-Right Ammo & Ability
local ammoMagLabel: TextLabel, ammoResLabel: TextLabel, weaponNameLabel: TextLabel
local reloadBarBg: Frame, reloadBarFill: Frame
local abilityLabel: TextLabel, abilityBarFill: Frame

-- Bottom Hotbar 1-4 (with live 3D ViewportFrame weapon thumbnails!)
local hotbarSlots: { { Frame: Frame, NameLbl: TextLabel, Stroke: UIStroke, AccentBar: Frame, Viewport: ViewportFrame, LastKey: string } } = {}

-- Overlays
local flashOverlay: Frame
local paintContainer: Frame
local damageVignette: Frame

-- Runtime HUD values
local currentSpreadGap = 8
local targetSpreadGap = 8
local activeTimerEnd = 0
local showTimer = false
local trailHP = Config.MaxHealth
local lastHP = Config.MaxHealth
local openShopCallback: (() -> ())? = nil
local openSkinsCallback: (() -> ())? = nil
local hitmarkerToken = 0
local flashToken = 0
local killPopupToken = 0
local activeFlashTween: Tween? = nil

local function makeCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
	return s
end

local function makeGradient(parent: Instance, c0: Color3, c1: Color3, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, c0),
		ColorSequenceKeypoint.new(1, c1),
	})
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

local function buildCrosshair(parent: ScreenGui)
	crosshairContainer = Instance.new("Frame")
	crosshairContainer.Name = "Crosshair"
	crosshairContainer.Size = UDim2.fromOffset(100, 100)
	crosshairContainer.Position = UDim2.fromScale(0.5, 0.5)
	crosshairContainer.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshairContainer.BackgroundTransparency = 1
	crosshairContainer.Parent = parent

	local centerDot = Instance.new("Frame")
	centerDot.Size = UDim2.fromOffset(3, 3)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.BackgroundColor3 = Color3.new(1, 1, 1)
	centerDot.BorderSizePixel = 0
	centerDot.Parent = crosshairContainer

	local function makeLine(name: string, w: number, h: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = UDim2.fromOffset(w, h)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundColor3 = Color3.fromRGB(245, 250, 255)
		f.BorderSizePixel = 0
		makeStroke(f, Color3.fromRGB(0, 0, 0), 1)
		f.Parent = crosshairContainer
		return f
	end

	chTop = makeLine("Top", 2, 10)
	chBottom = makeLine("Bottom", 2, 10)
	chLeft = makeLine("Left", 10, 2)
	chRight = makeLine("Right", 10, 2)

	-- Hitmarker (X shape)
	hitmarkerFrame = Instance.new("Frame")
	hitmarkerFrame.Name = "Hitmarker"
	hitmarkerFrame.Size = UDim2.fromOffset(36, 36)
	hitmarkerFrame.Position = UDim2.fromScale(0.5, 0.5)
	hitmarkerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	hitmarkerFrame.BackgroundTransparency = 1
	hitmarkerFrame.Visible = false
	hitmarkerFrame.Parent = parent

	local offsets = {
		{ Pos = UDim2.fromOffset(9, 9), Rot = 45 },
		{ Pos = UDim2.fromOffset(27, 9), Rot = -45 },
		{ Pos = UDim2.fromOffset(9, 27), Rot = -45 },
		{ Pos = UDim2.fromOffset(27, 27), Rot = 45 },
	}
	for _, o in ipairs(offsets) do
		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromOffset(10, 2.5)
		bar.Position = o.Pos
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Rotation = o.Rot
		bar.BackgroundColor3 = Config.Colors.HitNormal
		bar.BorderSizePixel = 0
		bar.Parent = hitmarkerFrame
		table.insert(hmLines, bar)
	end

	-- Sniper Scope Overlay
	sniperScopeFrame = Instance.new("Frame")
	sniperScopeFrame.Name = "SniperScope"
	sniperScopeFrame.Size = UDim2.fromScale(1, 1)
	sniperScopeFrame.BackgroundTransparency = 1
	sniperScopeFrame.Visible = false
	sniperScopeFrame.ZIndex = 4
	sniperScopeFrame.Parent = parent

	-- Dark vignette borders + crisp thin crosshair
	local function addMask(pos: UDim2, size: UDim2)
		local m = Instance.new("Frame")
		m.Position = pos
		m.Size = size
		m.BackgroundColor3 = Color3.new(0, 0, 0)
		m.BackgroundTransparency = 0.05
		m.BorderSizePixel = 0
		m.Parent = sniperScopeFrame
	end
	addMask(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.14))
	addMask(UDim2.fromScale(0, 0.86), UDim2.fromScale(1, 0.14))
	addMask(UDim2.fromScale(0, 0.14), UDim2.fromScale(0.24, 0.72))
	addMask(UDim2.fromScale(0.76, 0.14), UDim2.fromScale(0.24, 0.72))

	local hLine = Instance.new("Frame")
	hLine.Size = UDim2.new(0.52, 0, 0, 1)
	hLine.Position = UDim2.fromScale(0.5, 0.5)
	hLine.AnchorPoint = Vector2.new(0.5, 0.5)
	hLine.BackgroundColor3 = Color3.new(0, 0, 0)
	hLine.BorderSizePixel = 0
	hLine.Parent = sniperScopeFrame

	local vLine = Instance.new("Frame")
	vLine.Size = UDim2.new(0, 1, 0.72, 0)
	vLine.Position = UDim2.fromScale(0.5, 0.5)
	vLine.AnchorPoint = Vector2.new(0.5, 0.5)
	vLine.BackgroundColor3 = Color3.new(0, 0, 0)
	vLine.BorderSizePixel = 0
	vLine.Parent = sniperScopeFrame

	local scopeDot = Instance.new("Frame")
	scopeDot.Size = UDim2.fromOffset(5, 5)
	scopeDot.Position = UDim2.fromScale(0.5, 0.5)
	scopeDot.AnchorPoint = Vector2.new(0.5, 0.5)
	scopeDot.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
	scopeDot.BorderSizePixel = 0
	makeCorner(scopeDot, 4)
	scopeDot.Parent = sniperScopeFrame
end

local function buildTopBars(parent: ScreenGui)
	-- RIVALS Glossy Lobby Top Bar (Keys, Level, WinStreak, WEAPONS [B], SKINS [K], AI Difficulty)
	lobbyTopBar = Instance.new("Frame")
	lobbyTopBar.Name = "LobbyTopBar"
	lobbyTopBar.Size = UDim2.fromOffset(728, 52)
	lobbyTopBar.Position = UDim2.new(0.5, 0, 0, 14)
	lobbyTopBar.AnchorPoint = Vector2.new(0.5, 0)
	lobbyTopBar.BackgroundColor3 = Color3.fromRGB(28, 18, 44)
	lobbyTopBar.BackgroundTransparency = 0.08
	lobbyTopBar.BorderSizePixel = 0
	makeCorner(lobbyTopBar, 14)
	makeStroke(lobbyTopBar, Color3.fromRGB(255, 85, 165), 1.8)
	makeGradient(lobbyTopBar, Color3.fromRGB(52, 24, 68), Color3.fromRGB(18, 16, 34), 90)
	lobbyTopBar.Parent = parent

	keysTopLabel = Instance.new("TextLabel")
	keysTopLabel.Size = UDim2.fromOffset(105, 34)
	keysTopLabel.Position = UDim2.fromOffset(12, 9)
	keysTopLabel.BackgroundColor3 = Color3.fromRGB(35, 30, 18)
	keysTopLabel.BackgroundTransparency = 0.2
	keysTopLabel.Font = Enum.Font.GothamBlack
	keysTopLabel.Text = "🗝️ 150"
	keysTopLabel.TextColor3 = Config.Colors.Gold
	keysTopLabel.TextSize = 17
	makeCorner(keysTopLabel, 9)
	makeStroke(keysTopLabel, Config.Colors.Gold, 1.2)
	keysTopLabel.Parent = lobbyTopBar

	levelTopLabel = Instance.new("TextLabel")
	levelTopLabel.Size = UDim2.fromOffset(90, 34)
	levelTopLabel.Position = UDim2.fromOffset(125, 9)
	levelTopLabel.BackgroundColor3 = Color3.fromRGB(24, 34, 52)
	levelTopLabel.BackgroundTransparency = 0.2
	levelTopLabel.Font = Enum.Font.GothamBlack
	levelTopLabel.Text = "⭐ LV. 1"
	levelTopLabel.TextColor3 = Config.Colors.TextPrimary
	levelTopLabel.TextSize = 15
	makeCorner(levelTopLabel, 9)
	makeStroke(levelTopLabel, Color3.fromRGB(85, 110, 150), 1.2)
	levelTopLabel.Parent = lobbyTopBar

	streakTopLabel = Instance.new("TextLabel")
	streakTopLabel.Size = UDim2.fromOffset(78, 34)
	streakTopLabel.Position = UDim2.fromOffset(223, 9)
	streakTopLabel.BackgroundColor3 = Color3.fromRGB(45, 20, 26)
	streakTopLabel.BackgroundTransparency = 0.2
	streakTopLabel.Font = Enum.Font.GothamBlack
	streakTopLabel.Text = "🔥 0"
	streakTopLabel.TextColor3 = Config.Colors.TeamB
	streakTopLabel.TextSize = 16
	makeCorner(streakTopLabel, 9)
	makeStroke(streakTopLabel, Config.Colors.TeamB, 1.2)
	streakTopLabel.Parent = lobbyTopBar

	local shopBtn = Instance.new("TextButton")
	shopBtn.Size = UDim2.fromOffset(126, 36)
	shopBtn.Position = UDim2.fromOffset(310, 8)
	shopBtn.BackgroundColor3 = Config.Colors.TeamA
	shopBtn.Font = Enum.Font.GothamBlack
	shopBtn.Text = "WEAPONS [B]"
	shopBtn.TextColor3 = Config.Colors.BgDark
	shopBtn.TextSize = 13
	shopBtn.BorderSizePixel = 0
	makeCorner(shopBtn, 9)
	makeGradient(shopBtn, Color3.fromRGB(60, 245, 255), Color3.fromRGB(0, 175, 235), 90)
	shopBtn.Parent = lobbyTopBar
	shopBtn.MouseButton1Click:Connect(function()
		if soundCtrl then soundCtrl.Play("UIClick") end
		if openShopCallback then openShopCallback() end
	end)

	local skinsBtn = Instance.new("TextButton")
	skinsBtn.Size = UDim2.fromOffset(116, 36)
	skinsBtn.Position = UDim2.fromOffset(444, 8)
	skinsBtn.BackgroundColor3 = Color3.fromRGB(235, 68, 155)
	skinsBtn.Font = Enum.Font.GothamBlack
	skinsBtn.Text = "✨ SKINS [K]"
	skinsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	skinsBtn.TextSize = 13
	skinsBtn.BorderSizePixel = 0
	makeCorner(skinsBtn, 9)
	makeStroke(skinsBtn, Color3.fromRGB(255, 160, 215), 1.3)
	makeGradient(skinsBtn, Color3.fromRGB(255, 75, 165), Color3.fromRGB(165, 45, 215), 90)
	skinsBtn.Parent = lobbyTopBar
	skinsBtn.MouseButton1Click:Connect(function()
		if soundCtrl then soundCtrl.Play("UIClick") end
		if openSkinsCallback then openSkinsCallback() elseif openShopCallback then openShopCallback() end
	end)

	-- AI Bot Difficulty Selector (cycles Easy -> Normal -> Hard -> Insane)
	local diffIdx = 2 -- Normal
	local botDiffBtn = Instance.new("TextButton")
	botDiffBtn.Name = "BotDiffBtn"
	botDiffBtn.Size = UDim2.fromOffset(148, 36)
	botDiffBtn.Position = UDim2.fromOffset(568, 8)
	botDiffBtn.BackgroundColor3 = Color3.fromRGB(22, 34, 52)
	botDiffBtn.Font = Enum.Font.GothamBlack
	botDiffBtn.Text = "🤖 AI: 普通"
	botDiffBtn.TextColor3 = Config.BotDifficulties.Normal.Color
	botDiffBtn.TextSize = 13
	botDiffBtn.BorderSizePixel = 0
	makeCorner(botDiffBtn, 9)
	local diffStroke = makeStroke(botDiffBtn, Config.BotDifficulties.Normal.Color, 1.6)
	botDiffBtn.Parent = lobbyTopBar

	botDiffBtn.MouseButton1Click:Connect(function()
		if soundCtrl then soundCtrl.Play("UIClick") end
		diffIdx = (diffIdx % #Config.BotDifficultyOrder) + 1
		local diffId = Config.BotDifficultyOrder[diffIdx]
		local spec = (Config.BotDifficulties :: any)[diffId]
		if spec then
			botDiffBtn.Text = "🤖 AI: " .. spec.Label
			botDiffBtn.TextColor3 = spec.Color
			diffStroke.Color = spec.Color
			Remotes.GetEvent("SetBotDifficulty"):FireServer(diffId)
		end
	end)

	-- Match FT5 Esports Scoreboard
	scoreboardFrame = Instance.new("Frame")
	scoreboardFrame.Name = "Scoreboard"
	scoreboardFrame.Size = UDim2.fromOffset(430, 80)
	scoreboardFrame.Position = UDim2.new(0.5, 0, 0, 12)
	scoreboardFrame.AnchorPoint = Vector2.new(0.5, 0)
	scoreboardFrame.BackgroundColor3 = Config.Colors.BgDark
	scoreboardFrame.BackgroundTransparency = 0.08
	scoreboardFrame.BorderSizePixel = 0
	scoreboardFrame.Visible = false
	makeCorner(scoreboardFrame, 14)
	makeStroke(scoreboardFrame, Color3.fromRGB(85, 102, 138), 1.8)
	makeGradient(scoreboardFrame, Color3.fromRGB(26, 32, 48), Color3.fromRGB(12, 15, 24), 90)
	scoreboardFrame.Parent = parent

	scoreALabel = Instance.new("TextLabel")
	scoreALabel.Size = UDim2.fromOffset(76, 46)
	scoreALabel.Position = UDim2.fromOffset(10, 6)
	scoreALabel.BackgroundColor3 = Config.Colors.TeamA
	scoreALabel.BackgroundTransparency = 0.78
	scoreALabel.Font = Enum.Font.GothamBlack
	scoreALabel.Text = "0"
	scoreALabel.TextColor3 = Config.Colors.TeamA
	scoreALabel.TextSize = 30
	makeCorner(scoreALabel, 10)
	makeStroke(scoreALabel, Config.Colors.TeamA, 1.5)
	scoreALabel.Parent = scoreboardFrame

	scoreBLabel = Instance.new("TextLabel")
	scoreBLabel.Size = UDim2.fromOffset(76, 46)
	scoreBLabel.Position = UDim2.new(1, -86, 0, 6)
	scoreBLabel.BackgroundColor3 = Config.Colors.TeamB
	scoreBLabel.BackgroundTransparency = 0.78
	scoreBLabel.Font = Enum.Font.GothamBlack
	scoreBLabel.Text = "0"
	scoreBLabel.TextColor3 = Config.Colors.TeamB
	scoreBLabel.TextSize = 30
	makeCorner(scoreBLabel, 10)
	makeStroke(scoreBLabel, Config.Colors.TeamB, 1.5)
	scoreBLabel.Parent = scoreboardFrame

	-- 5-pip FT5 Round Indicators
	table.clear(pipsA)
	table.clear(pipsB)
	for i = 1, Config.RoundsToWin do
		local pa = Instance.new("Frame")
		pa.Size = UDim2.fromOffset(12, 6)
		pa.Position = UDim2.fromOffset(10 + (i - 1) * 16, 58)
		pa.BackgroundColor3 = Color3.fromRGB(45, 54, 72)
		pa.BorderSizePixel = 0
		makeCorner(pa, 3)
		pa.Parent = scoreboardFrame
		table.insert(pipsA, pa)

		local pb = Instance.new("Frame")
		pb.Size = UDim2.fromOffset(12, 6)
		pb.Position = UDim2.new(1, -22 - (i - 1) * 16, 0, 58)
		pb.BackgroundColor3 = Color3.fromRGB(45, 54, 72)
		pb.BorderSizePixel = 0
		makeCorner(pb, 3)
		pb.Parent = scoreboardFrame
		table.insert(pipsB, pb)
	end

	timerLabel = Instance.new("TextLabel")
	timerLabel.Size = UDim2.new(1, -184, 0, 30)
	timerLabel.Position = UDim2.fromOffset(92, 6)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.GothamBlack
	timerLabel.Text = "1:30"
	timerLabel.TextColor3 = Config.Colors.TextPrimary
	timerLabel.TextSize = 24
	timerLabel.Parent = scoreboardFrame

	phaseLabel = Instance.new("TextLabel")
	phaseLabel.Size = UDim2.new(1, -184, 0, 18)
	phaseLabel.Position = UDim2.fromOffset(92, 36)
	phaseLabel.BackgroundTransparency = 1
	phaseLabel.Font = Enum.Font.GothamBold
	phaseLabel.Text = "ROUND 1 • FT5"
	phaseLabel.TextColor3 = Config.Colors.Gold
	phaseLabel.TextSize = 12
	phaseLabel.Parent = scoreboardFrame

	dotsAContainer = Instance.new("Frame")
	dotsAContainer.Size = UDim2.fromOffset(96, 12)
	dotsAContainer.Position = UDim2.fromOffset(94, 58)
	dotsAContainer.BackgroundTransparency = 1
	dotsAContainer.Parent = scoreboardFrame
	local layoutA = Instance.new("UIListLayout")
	layoutA.FillDirection = Enum.FillDirection.Horizontal
	layoutA.Padding = UDim.new(0, 5)
	layoutA.Parent = dotsAContainer

	dotsBContainer = Instance.new("Frame")
	dotsBContainer.Size = UDim2.fromOffset(96, 12)
	dotsBContainer.Position = UDim2.new(1, -190, 0, 58)
	dotsBContainer.BackgroundTransparency = 1
	dotsBContainer.Parent = scoreboardFrame
	local layoutB = Instance.new("UIListLayout")
	layoutB.FillDirection = Enum.FillDirection.Horizontal
	layoutB.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layoutB.Padding = UDim.new(0, 5)
	layoutB.Parent = dotsBContainer
end

local function buildKillFeed(parent: ScreenGui)
	killFeedContainer = Instance.new("Frame")
	killFeedContainer.Name = "KillFeed"
	killFeedContainer.Size = UDim2.fromOffset(320, 200)
	killFeedContainer.Position = UDim2.new(1, -18, 0, 18)
	killFeedContainer.AnchorPoint = Vector2.new(1, 0)
	killFeedContainer.BackgroundTransparency = 1
	killFeedContainer.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 6)
	layout.Parent = killFeedContainer
end

local function buildBottomPanels(parent: ScreenGui)
	-- Bottom-Left Health Bar & Buff Status
	local hpPanel = Instance.new("Frame")
	hpPanel.Name = "HealthPanel"
	hpPanel.Size = UDim2.fromOffset(270, 66)
	hpPanel.Position = UDim2.new(0, 22, 1, -24)
	hpPanel.AnchorPoint = Vector2.new(0, 1)
	hpPanel.BackgroundColor3 = Config.Colors.BgDark
	hpPanel.BackgroundTransparency = 0.18
	hpPanel.BorderSizePixel = 0
	makeCorner(hpPanel, 10)
	makeStroke(hpPanel, Color3.fromRGB(60, 72, 95), 1.5)
	hpPanel.Parent = parent

	hpText = Instance.new("TextLabel")
	hpText.Size = UDim2.new(1, -20, 0, 28)
	hpText.Position = UDim2.fromOffset(12, 6)
	hpText.BackgroundTransparency = 1
	hpText.Font = Enum.Font.GothamBlack
	hpText.Text = "150 / 150 HP"
	hpText.TextColor3 = Config.Colors.TextPrimary
	hpText.TextSize = 20
	hpText.TextXAlignment = Enum.TextXAlignment.Left
	hpText.Parent = hpPanel

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(1, -24, 0, 16)
	barBg.Position = UDim2.fromOffset(12, 38)
	barBg.BackgroundColor3 = Color3.fromRGB(32, 38, 52)
	barBg.BorderSizePixel = 0
	makeCorner(barBg, 6)
	barBg.Parent = hpPanel

	hpTrail = Instance.new("Frame")
	hpTrail.Size = UDim2.fromScale(1, 1)
	hpTrail.BackgroundColor3 = Color3.fromRGB(245, 248, 255)
	hpTrail.BorderSizePixel = 0
	makeCorner(hpTrail, 6)
	hpTrail.Parent = barBg

	hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Config.Colors.Success
	hpFill.BorderSizePixel = 0
	makeCorner(hpFill, 6)
	hpFill.Parent = barBg

	statusBanner = Instance.new("TextLabel")
	statusBanner.Size = UDim2.fromOffset(270, 24)
	statusBanner.Position = UDim2.new(0, 22, 1, -96)
	statusBanner.AnchorPoint = Vector2.new(0, 1)
	statusBanner.BackgroundTransparency = 1
	statusBanner.Font = Enum.Font.GothamBlack
	statusBanner.Text = ""
	statusBanner.TextColor3 = Config.Colors.Gold
	statusBanner.TextSize = 15
	statusBanner.TextXAlignment = Enum.TextXAlignment.Left
	statusBanner.Parent = parent

	-- Bottom-Right Ammo & Ability Cooldown
	local ammoPanel = Instance.new("Frame")
	ammoPanel.Name = "AmmoPanel"
	ammoPanel.Size = UDim2.fromOffset(250, 86)
	ammoPanel.Position = UDim2.new(1, -22, 1, -24)
	ammoPanel.AnchorPoint = Vector2.new(1, 1)
	ammoPanel.BackgroundColor3 = Config.Colors.BgDark
	ammoPanel.BackgroundTransparency = 0.18
	ammoPanel.BorderSizePixel = 0
	makeCorner(ammoPanel, 10)
	makeStroke(ammoPanel, Color3.fromRGB(60, 72, 95), 1.5)
	ammoPanel.Parent = parent

	weaponNameLabel = Instance.new("TextLabel")
	weaponNameLabel.Size = UDim2.new(1, -20, 0, 20)
	weaponNameLabel.Position = UDim2.fromOffset(10, 6)
	weaponNameLabel.BackgroundTransparency = 1
	weaponNameLabel.Font = Enum.Font.GothamBold
	weaponNameLabel.Text = "ASSAULT RIFLE"
	weaponNameLabel.TextColor3 = Config.Colors.TeamA
	weaponNameLabel.TextSize = 14
	weaponNameLabel.TextXAlignment = Enum.TextXAlignment.Right
	weaponNameLabel.Parent = ammoPanel

	ammoMagLabel = Instance.new("TextLabel")
	ammoMagLabel.Size = UDim2.fromOffset(115, 42)
	ammoMagLabel.Position = UDim2.fromOffset(16, 26)
	ammoMagLabel.BackgroundTransparency = 1
	ammoMagLabel.Font = Enum.Font.GothamBlack
	ammoMagLabel.Text = "20"
	ammoMagLabel.TextColor3 = Config.Colors.TextPrimary
	ammoMagLabel.TextSize = 36
	ammoMagLabel.TextXAlignment = Enum.TextXAlignment.Right
	ammoMagLabel.Parent = ammoPanel

	ammoResLabel = Instance.new("TextLabel")
	ammoResLabel.Size = UDim2.fromOffset(96, 30)
	ammoResLabel.Position = UDim2.fromOffset(138, 36)
	ammoResLabel.BackgroundTransparency = 1
	ammoResLabel.Font = Enum.Font.GothamBold
	ammoResLabel.Text = "/ 100"
	ammoResLabel.TextColor3 = Config.Colors.TextMuted
	ammoResLabel.TextSize = 20
	ammoResLabel.TextXAlignment = Enum.TextXAlignment.Left
	ammoResLabel.Parent = ammoPanel

	reloadBarBg = Instance.new("Frame")
	reloadBarBg.Size = UDim2.new(1, -24, 0, 6)
	reloadBarBg.Position = UDim2.new(0, 12, 1, -12)
	reloadBarBg.BackgroundColor3 = Color3.fromRGB(32, 38, 52)
	reloadBarBg.Visible = false
	reloadBarBg.BorderSizePixel = 0
	makeCorner(reloadBarBg, 3)
	reloadBarBg.Parent = ammoPanel

	reloadBarFill = Instance.new("Frame")
	reloadBarFill.Size = UDim2.fromScale(0, 1)
	reloadBarFill.BackgroundColor3 = Config.Colors.Gold
	reloadBarFill.BorderSizePixel = 0
	makeCorner(reloadBarFill, 3)
	reloadBarFill.Parent = reloadBarBg

	-- Ability Cooldown Box above Ammo Panel
	local abilityPanel = Instance.new("Frame")
	abilityPanel.Size = UDim2.fromOffset(250, 32)
	abilityPanel.Position = UDim2.new(1, -22, 1, -118)
	abilityPanel.AnchorPoint = Vector2.new(1, 1)
	abilityPanel.BackgroundColor3 = Config.Colors.BgDark
	abilityPanel.BackgroundTransparency = 0.22
	abilityPanel.BorderSizePixel = 0
	makeCorner(abilityPanel, 8)
	abilityPanel.Parent = parent

	abilityBarFill = Instance.new("Frame")
	abilityBarFill.Size = UDim2.fromScale(1, 1)
	abilityBarFill.BackgroundColor3 = Config.Colors.TeamA
	abilityBarFill.BackgroundTransparency = 0.72
	abilityBarFill.BorderSizePixel = 0
	makeCorner(abilityBarFill, 8)
	abilityBarFill.Parent = abilityPanel

	abilityLabel = Instance.new("TextLabel")
	abilityLabel.Size = UDim2.fromScale(1, 1)
	abilityLabel.BackgroundTransparency = 1
	abilityLabel.Font = Enum.Font.GothamBold
	abilityLabel.Text = "RMB: ADS | F: 近戰 | G: 道具"
	abilityLabel.TextColor3 = Config.Colors.TextPrimary
	abilityLabel.TextSize = 13
	abilityLabel.Parent = abilityPanel

	-- Bottom Center 1-4 GTA 6 x RIVALS Hotbar (with live 3D ViewportFrame weapon icons!)
	local hotbar = Instance.new("Frame")
	hotbar.Name = "Hotbar"
	hotbar.Size = UDim2.fromOffset(476, 98)
	hotbar.Position = UDim2.new(0.5, 0, 1, -16)
	hotbar.AnchorPoint = Vector2.new(0.5, 1)
	hotbar.BackgroundTransparency = 1
	hotbar.Parent = parent

	for i = 1, 4 do
		local slot = Instance.new("Frame")
		slot.Size = UDim2.fromOffset(110, 88)
		slot.Position = UDim2.fromOffset((i - 1) * 122, 10)
		slot.BackgroundColor3 = Color3.fromRGB(26, 18, 40)
		slot.BackgroundTransparency = 0.22
		slot.BorderSizePixel = 0
		makeCorner(slot, 12)
		makeGradient(slot, Color3.fromRGB(58, 28, 76), Color3.fromRGB(18, 16, 34), 135)
		local st = makeStroke(slot, Color3.fromRGB(255, 110, 185), 1.6)
		slot.Parent = hotbar

		local vp = Instance.new("ViewportFrame")
		vp.Name = "Icon3D"
		vp.Size = UDim2.new(1, -8, 0, 56)
		vp.Position = UDim2.fromOffset(4, 4)
		vp.BackgroundTransparency = 1
		vp.Parent = slot

		local keyBadge = Instance.new("TextLabel")
		keyBadge.Size = UDim2.fromOffset(20, 18)
		keyBadge.Position = UDim2.fromOffset(6, 5)
		keyBadge.BackgroundColor3 = Color3.fromRGB(255, 72, 152)
		keyBadge.BackgroundTransparency = 0.1
		keyBadge.Font = Enum.Font.GothamBlack
		keyBadge.Text = tostring(i)
		keyBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		keyBadge.TextSize = 12
		keyBadge.ZIndex = 3
		makeCorner(keyBadge, 5)
		keyBadge.Parent = slot

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -12, 0, 18)
		nameLbl.Position = UDim2.new(0, 6, 1, -24)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBlack
		nameLbl.Text = Config.SlotNames[i]
		nameLbl.TextColor3 = Color3.fromRGB(255, 250, 255)
		nameLbl.TextStrokeTransparency = 0.45
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 3
		nameLbl.Parent = slot

		local accentBar = Instance.new("Frame")
		accentBar.Size = UDim2.new(1, -14, 0, 4)
		accentBar.Position = UDim2.new(0, 7, 1, -6)
		accentBar.BackgroundColor3 = Color3.fromRGB(0, 245, 255)
		accentBar.BorderSizePixel = 0
		accentBar.ZIndex = 3
		makeCorner(accentBar, 2)
		accentBar.Parent = slot

		hotbarSlots[i] = { Frame = slot, NameLbl = nameLbl, Stroke = st, AccentBar = accentBar, Viewport = vp, LastKey = "" }
	end
end

local function buildOverlays(parent: ScreenGui)
	flashOverlay = Instance.new("Frame")
	flashOverlay.Name = "FlashOverlay"
	flashOverlay.Size = UDim2.fromScale(1, 1)
	flashOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
	flashOverlay.BackgroundTransparency = 1
	flashOverlay.Visible = false
	flashOverlay.ZIndex = 20
	flashOverlay.Parent = parent

	paintContainer = Instance.new("Frame")
	paintContainer.Name = "PaintSplats"
	paintContainer.Size = UDim2.fromScale(1, 1)
	paintContainer.BackgroundTransparency = 1
	paintContainer.ZIndex = 18
	paintContainer.Parent = parent

	damageVignette = Instance.new("Frame")
	damageVignette.Name = "DamageVignette"
	damageVignette.Size = UDim2.fromScale(1, 1)
	damageVignette.BackgroundColor3 = Color3.fromRGB(255, 32, 85)
	damageVignette.BackgroundTransparency = 1
	damageVignette.ZIndex = 15
	damageVignette.Parent = parent

	killPopupLabel = Instance.new("TextLabel")
	killPopupLabel.Name = "KillPopup"
	killPopupLabel.Size = UDim2.fromOffset(320, 38)
	killPopupLabel.Position = UDim2.new(0.5, 0, 0.62, 0)
	killPopupLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	killPopupLabel.BackgroundColor3 = Color3.fromRGB(40, 14, 32)
	killPopupLabel.BackgroundTransparency = 0.15
	killPopupLabel.Font = Enum.Font.GothamBlack
	killPopupLabel.Text = "☠ ELIMINATED!"
	killPopupLabel.TextColor3 = Color3.fromRGB(255, 95, 165)
	killPopupLabel.TextSize = 20
	killPopupLabel.Visible = false
	killPopupLabel.ZIndex = 14
	makeCorner(killPopupLabel, 10)
	makeStroke(killPopupLabel, Color3.fromRGB(255, 95, 165), 2)
	killPopupLabel.Parent = parent
end

function HUDController.SetOpenShopCallback(cb: () -> ())
	openShopCallback = cb
end

function HUDController.SetOpenSkinsCallback(cb: () -> ())
	openSkinsCallback = cb
end

function HUDController.SetCrosshairSpread(gapPixels: number)
	targetSpreadGap = math.clamp(gapPixels, 5, 42)
end

function HUDController.SetSniperScope(visible: boolean)
	if sniperScopeFrame then
		sniperScopeFrame.Visible = visible
	end
	if crosshairContainer then
		crosshairContainer.Visible = not visible
	end
end

function HUDController.UpdateAmmo(weaponName: string, mag: number, reserve: number, reloadProgress: number?)
	if weaponNameLabel then weaponNameLabel.Text = string.upper(weaponName) end
	if ammoMagLabel then
		ammoMagLabel.Text = tostring(mag)
		ammoMagLabel.TextColor3 = if mag <= 3 then Color3.fromRGB(255, 78, 128) else Color3.fromRGB(255, 252, 255)
	end
	if ammoResLabel then
		ammoResLabel.Text = if reserve > 0 then ("/ " .. tostring(reserve)) else "∞"
	end
	if reloadBarBg and reloadBarFill then
		if reloadProgress ~= nil then
			reloadBarBg.Visible = true
			reloadBarFill.Size = UDim2.fromScale(math.clamp(reloadProgress, 0, 1), 1)
		else
			reloadBarBg.Visible = false
		end
	end
end

function HUDController.UpdateAbility(label: string, readyRatio: number)
	if abilityLabel then abilityLabel.Text = label end
	if abilityBarFill then
		abilityBarFill.Size = UDim2.fromScale(math.clamp(readyRatio, 0, 1), 1)
		abilityBarFill.BackgroundColor3 = if readyRatio >= 0.99 then Color3.fromRGB(0, 245, 255) else Color3.fromRGB(255, 145, 55)
	end
end

function HUDController.UpdateHotbar(loadout: { Primary: string, Secondary: string, Melee: string, Utility: string }, activeSlot: number, skinId: string?)
	local ids = { loadout.Primary, loadout.Secondary, loadout.Melee, loadout.Utility }
	local sId = skinId or "ViceSunset"
	local skin = SkinsData.Get(sId)
	for i = 1, 4 do
		local slot = hotbarSlots[i]
		if not slot then continue end
		local wId = ids[i]
		local spec = WeaponsData.Get(wId)
		slot.NameLbl.Text = if spec then spec.Name else wId
		local selected = (i == activeSlot)
		slot.Frame.Position = UDim2.fromOffset((i - 1) * 122, if selected then 0 else 10)
		local accentCol = if skin and skin.Id ~= "Default" then skin.AccentColor elseif spec then spec.AccentColor else Config.Colors.TeamA
		slot.AccentBar.BackgroundColor3 = accentCol
		slot.Stroke.Color = if selected then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(255, 105, 180)
		slot.Stroke.Thickness = if selected then 2.8 else 1.4
		slot.Frame.BackgroundTransparency = if selected then 0.08 else 0.30

		local renderKey = wId .. "::" .. sId
		if slot.LastKey ~= renderKey then
			slot.LastKey = renderKey
			WeaponModelBuilder.PopulateViewport(slot.Viewport, wId, sId, 3.1)
		end
	end
end

function HUDController.UpdateProfileBar(profile: any)
	if not profile then return end
	if keysTopLabel then keysTopLabel.Text = "🗝️ " .. tostring(profile.Keys or 0) end
	if levelTopLabel then levelTopLabel.Text = "LV. " .. tostring(profile.Level or 1) end
	if streakTopLabel then streakTopLabel.Text = "🔥 " .. tostring(profile.WinStreak or 0) end
end

function HUDController.UpdateMatchScoreboard(state: string, payload: any)
	local inMatch = (state ~= "LOBBY")
	if scoreboardFrame then scoreboardFrame.Visible = inMatch end
	if lobbyTopBar then lobbyTopBar.Visible = not inMatch end

	if not inMatch or type(payload) ~= "table" then
		showTimer = false
		return
	end

	local sA = payload.ScoreA or 0
	local sB = payload.ScoreB or 0
	if scoreALabel then scoreALabel.Text = tostring(sA) end
	if scoreBLabel then scoreBLabel.Text = tostring(sB) end
	for i, pip in ipairs(pipsA) do
		pip.BackgroundColor3 = if i <= sA then Config.Colors.TeamA else Color3.fromRGB(45, 54, 72)
	end
	for i, pip in ipairs(pipsB) do
		pip.BackgroundColor3 = if i <= sB then Config.Colors.TeamB else Color3.fromRGB(45, 54, 72)
	end
	if phaseLabel then
		if state == "MAP_VOTE" then
			phaseLabel.Text = "MAP VOTE • FT5"
		elseif state == "MATCH_END" then
			phaseLabel.Text = "MATCH END"
		else
			local r = payload.Round or 1
			phaseLabel.Text = string.format("ROUND %d • %s", r, tostring(payload.MapName or payload.MapId or "ARENA"))
		end
	end
	if type(payload.Duration) == "number" and payload.Duration > 0 then
		activeTimerEnd = os.clock() + payload.Duration
		showTimer = true
	else
		showTimer = false
	end

	-- Update alive dots
	local function rebuildDots(container: Frame, total: number, alive: number, col: Color3)
		for _, ch in ipairs(container:GetChildren()) do
			if ch:IsA("Frame") then ch:Destroy() end
		end
		for i = 1, math.max(1, total) do
			local dot = Instance.new("Frame")
			dot.Size = UDim2.fromOffset(10, 10)
			dot.BackgroundColor3 = if i <= alive then col else Color3.fromRGB(55, 62, 78)
			dot.BorderSizePixel = 0
			makeCorner(dot, 5)
			dot.Parent = container
		end
	end
	rebuildDots(dotsAContainer, payload.TotalA or 1, payload.AliveA or 0, Config.Colors.TeamA)
	rebuildDots(dotsBContainer, payload.TotalB or 1, payload.AliveB or 0, Config.Colors.TeamB)
end

function HUDController.ShowHitmarker(damage: number, isHeadshot: boolean, isKill: boolean, hitPos: Vector3, victimName: string?)
	if not hitmarkerFrame then return end

	local col = Config.Colors.HitNormal
	local scale = 1.0
	if isKill then
		col = Config.Colors.HitKill
		scale = 1.55
		if soundCtrl then soundCtrl.Play("HitKill") end
	elseif isHeadshot then
		col = Config.Colors.HitCrit
		scale = 1.35
		if soundCtrl then soundCtrl.Play("HitHeadshot") end
	else
		if soundCtrl then soundCtrl.Play("HitNormal") end
	end

	hitmarkerToken += 1
	local myToken = hitmarkerToken
	hitmarkerFrame.Visible = true
	hitmarkerFrame.Size = UDim2.fromOffset(math.floor(36 * scale), math.floor(36 * scale))
	for _, bar in ipairs(hmLines) do
		bar.BackgroundColor3 = col
	end

	task.delay(0.16, function()
		if hitmarkerFrame and hitmarkerToken == myToken then
			hitmarkerFrame.Visible = false
		end
	end)

	-- RIVALS-style Elimination Banner Popup
	if isKill and killPopupLabel then
		killPopupToken += 1
		local kToken = killPopupToken
		killPopupLabel.Text = if victimName and victimName ~= ""
			then ("☠ ELIMINATED " .. string.upper(victimName))
			else "☠ ELIMINATED!"
		killPopupLabel.Visible = true
		killPopupLabel.BackgroundTransparency = 0.15
		killPopupLabel.TextTransparency = 0
		task.delay(1.35, function()
			if killPopupLabel and killPopupToken == kToken then
				killPopupLabel.Visible = false
			end
		end)
	end

	-- Floating Damage Number projected to screen
	local cam = workspace.CurrentCamera
	if cam and typeof(hitPos) == "Vector3" then
		local screenPt, onScreen = cam:WorldToViewportPoint(hitPos + Vector3.new(0, 1.2, 0))
		if onScreen then
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromOffset(110, 30)
			lbl.Position = UDim2.fromOffset(screenPt.X + math.random(-14, 14), screenPt.Y)
			lbl.AnchorPoint = Vector2.new(0.5, 0.5)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBlack
			lbl.Text = if isHeadshot then (tostring(damage) .. " CRIT!") else tostring(damage)
			lbl.TextColor3 = col
			lbl.TextStrokeTransparency = 0.25
			lbl.TextSize = if isHeadshot then 22 else 18
			lbl.ZIndex = 12
			lbl.Parent = screenGui

			local tw = TweenService:Create(lbl, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = lbl.Position - UDim2.fromOffset(0, 46),
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			})
			tw:Play()
			tw.Completed:Connect(function()
				lbl:Destroy()
			end)
		end
	end
end

function HUDController.AddKillFeedEntry(killerName: string, victimName: string, weaponName: string, isHeadshot: boolean)
	if not killFeedContainer then return end

	-- Limit to 5 entries
	local rows: { Frame } = {}
	for _, ch in ipairs(killFeedContainer:GetChildren()) do
		if ch:IsA("Frame") then table.insert(rows, ch) end
	end
	if #rows >= 5 then
		rows[1]:Destroy()
	end

	local row = Instance.new("Frame")
	row.Size = UDim2.fromOffset(310, 30)
	row.BackgroundColor3 = Config.Colors.BgDark
	row.BackgroundTransparency = 0.22
	row.BorderSizePixel = 0
	makeCorner(row, 6)
	makeStroke(row, if isHeadshot then Config.Colors.Gold else Config.Colors.TeamB, 1.2)
	row.Parent = killFeedContainer

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -14, 1, 0)
	txt.Position = UDim2.fromOffset(7, 0)
	txt.BackgroundTransparency = 1
	txt.Font = Enum.Font.GothamBold
	local hsTag = if isHeadshot then " 🎯" else ""
	txt.Text = string.format("%s  [%s%s]  %s", killerName, weaponName, hsTag, victimName)
	txt.TextColor3 = Config.Colors.TextPrimary
	txt.TextSize = 13
	txt.TextXAlignment = Enum.TextXAlignment.Right
	txt.Parent = row

	task.delay(5.0, function()
		if row and row.Parent then
			row:Destroy()
		end
	end)
end

function HUDController.TriggerStatusEffect(effectType: string, duration: number)
	if effectType == "FlashBlind" then
		flashToken += 1
		local myToken = flashToken
		if activeFlashTween then
			activeFlashTween:Cancel()
		end
		flashOverlay.Visible = true
		flashOverlay.BackgroundTransparency = 0
		local tw = TweenService:Create(flashOverlay, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		})
		activeFlashTween = tw
		tw:Play()
		tw.Completed:Connect(function()
			if flashToken == myToken then
				flashOverlay.Visible = false
			end
		end)
	elseif effectType == "PaintSplat" then
		local colors = {
			Color3.fromRGB(255, 65, 175),
			Color3.fromRGB(0, 235, 255),
			Color3.fromRGB(255, 220, 40),
			Color3.fromRGB(90, 255, 110),
		}
		for _ = 1, 4 do
			local splat = Instance.new("Frame")
			local sz = math.random(70, 150)
			splat.Size = UDim2.fromOffset(sz, sz)
			splat.Position = UDim2.fromScale(math.random(15, 85) / 100, math.random(15, 85) / 100)
			splat.AnchorPoint = Vector2.new(0.5, 0.5)
			splat.BackgroundColor3 = colors[math.random(1, #colors)]
			splat.BackgroundTransparency = 0.12
			splat.BorderSizePixel = 0
			makeCorner(splat, sz)
			splat.Parent = paintContainer

			local tw = TweenService:Create(splat, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			})
			tw:Play()
			tw.Completed:Connect(function()
				splat:Destroy()
			end)
		end
	elseif effectType == "WarHornBoost" then
		statusBanner.Text = "⚡ WAR HORN +25% SPEED"
		statusBanner.TextColor3 = Config.Colors.Gold
		task.delay(duration, function()
			if statusBanner.Text == "⚡ WAR HORN +25% SPEED" then
				statusBanner.Text = ""
			end
		end)
	elseif effectType == "Burning" then
		statusBanner.Text = "🔥 BURNING!"
		statusBanner.TextColor3 = Config.Colors.TeamB
		task.delay(duration + 0.2, function()
			if statusBanner.Text == "🔥 BURNING!" then
				statusBanner.Text = ""
			end
		end)
	end
end

function HUDController.Init(soundController: any?)
	soundCtrl = soundController
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RIVALS_HUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	buildCrosshair(screenGui)
	buildTopBars(screenGui)
	buildKillFeed(screenGui)
	buildBottomPanels(screenGui)
	buildOverlays(screenGui)

	-- Wire server events
	Remotes.GetEvent("HitConfirm").OnClientEvent:Connect(function(dmg, isHead, isKill, hitPos, victimName)
		HUDController.ShowHitmarker(dmg, isHead, isKill, hitPos, victimName)
	end)

	Remotes.GetEvent("KillFeedEvent").OnClientEvent:Connect(function(killerName, victimName, weaponName, isHeadshot)
		HUDController.AddKillFeedEntry(killerName, victimName, weaponName, isHeadshot)
	end)

	-- Per-frame HUD updates (Crosshair spread, HP trail, Damage Vignette, Match Timer)
	RunService.RenderStepped:Connect(function(dt: number)
		-- Crosshair smooth expansion
		currentSpreadGap += (targetSpreadGap - currentSpreadGap) * math.min(1, dt * 18)
		local g = math.floor(currentSpreadGap)
		chTop.Position = UDim2.new(0.5, 0, 0.5, -(g + 5))
		chBottom.Position = UDim2.new(0.5, 0, 0.5, g + 5)
		chLeft.Position = UDim2.new(0.5, -(g + 5), 0.5, 0)
		chRight.Position = UDim2.new(0.5, g + 5, 0.5, 0)

		-- Dual-layer Health Bar + Damage Vignette Flash
		local char = localPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if hum then
			local hp = math.max(0, math.floor(hum.Health + 0.5))
			local maxHp = math.max(1, hum.MaxHealth)
			hpText.Text = string.format("%d / %d HP", hp, math.floor(maxHp))
			local ratio = math.clamp(hp / maxHp, 0, 1)
			hpFill.Size = UDim2.fromScale(ratio, 1)
			hpFill.BackgroundColor3 = if ratio > 0.5 then Config.Colors.Success
				elseif ratio > 0.25 then Config.Colors.Gold
				else Config.Colors.TeamB

			if hp < lastHP then
				trailHP = math.max(trailHP, lastHP)
				if damageVignette then
					damageVignette.BackgroundTransparency = 0.72
				end
			end
			lastHP = hp
			trailHP = math.max(hp, trailHP - 45 * dt)
			hpTrail.Size = UDim2.fromScale(math.clamp(trailHP / maxHp, 0, 1), 1)
		end

		if damageVignette and damageVignette.BackgroundTransparency < 1 then
			damageVignette.BackgroundTransparency = math.min(1, damageVignette.BackgroundTransparency + dt * 1.8)
		end

		-- Match countdown timer
		if showTimer and timerLabel then
			local rem = math.max(0, math.ceil(activeTimerEnd - os.clock()))
			local mins = math.floor(rem / 60)
			local secs = rem % 60
			timerLabel.Text = string.format("%d:%02d", mins, secs)
		end
	end)
end

return HUDController
