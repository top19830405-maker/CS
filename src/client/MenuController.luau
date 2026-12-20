--!strict
-- Handles Weapon Shop & Loadout UI (B key / Pre-round LOADOUT_SELECT), Daily Tasks, Map Vote UI, Round Banners, Match Summary & Server Announcements

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WeaponsData = require(Shared:WaitForChild("WeaponsData"))
local SkinsData = require(Shared:WaitForChild("SkinsData"))
local WeaponModelBuilder = require(Shared:WaitForChild("WeaponModelBuilder"))
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local MapsData = require(Shared:WaitForChild("MapsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MenuController = {}

type MenuDeps = {
	MovementController: any,
	WeaponController: any,
	HUDController: any,
	SoundController: any?,
}

local deps: MenuDeps
local localPlayer = Players.LocalPlayer
local menuGui: ScreenGui
local modalBlocker: TextButton

-- Shop & Loadout Panel
local shopFrame: Frame
local shopTitleLabel: TextLabel
local shopKeysLabel: TextLabel
local shopCountdownLabel: TextLabel
local lockInBtn: TextButton
local closeShopBtn: TextButton
local tabButtons: { [string]: TextButton } = {}
local weaponGrid: ScrollingFrame
local previewViewport: ViewportFrame
local previewModel: Model? = nil
local previewAngle = 0
local detailTitle: TextLabel, detailDesc: TextLabel, detailSpecial: TextLabel
local barDmg: Frame, barRate: Frame, barMob: Frame
local actionBtn: TextButton
local dailyTasksFrame: Frame

-- Map Vote Panel
local mapVoteFrame: Frame
local mapVoteTimerLabel: TextLabel
local mapCardButtons: { [string]: TextButton } = {}

-- Round Banner & Match Summary
local roundBanner: Frame
local roundBannerTitle: TextLabel, roundBannerSub: TextLabel
local summaryFrame: Frame
local summaryTitle: TextLabel, summaryScore: TextLabel, summaryBody: TextLabel
local announcementLabel: TextLabel

-- State
local playerProfile: any = nil
local currentTab = "Primary"
local selectedWeaponId = "AssaultRifle"
local selectedSkinId = "ViceSunset"
local isShopOpen = false
local isPreRoundSelect = false
local isMapVoteOpen = false
local isSummaryOpen = false
local votedMapId: string? = nil
local currentMatchState = "LOBBY"
local countdownToken = 0

local function makeCorner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function makeStroke(parent: Instance, col: Color3, thick: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick
	s.Parent = parent
	return s
end

local function refreshMouseLock()
	local anyOpen = isShopOpen or isMapVoteOpen or isSummaryOpen
	modalBlocker.Visible = anyOpen
	UserInputService.MouseIconEnabled = anyOpen
	deps.MovementController.SetMenuOpen(anyOpen)
	deps.WeaponController.SetMenuOpen(anyOpen)
end

local function update3DShowcase(weaponId: string, skinId: string)
	if not previewViewport then return end
	previewModel = WeaponModelBuilder.PopulateViewport(previewViewport, weaponId, skinId, 3.0)
	previewAngle = 0
end

local function refreshDetailPane()
	if currentTab == "Skins" then
		local skin = SkinsData.Get(selectedSkinId)
		if not skin then return end
		update3DShowcase(selectedWeaponId, skin.Id)
		local rarityCol = (SkinsData.RarityColors :: any)[skin.Rarity] or Config.Colors.TeamA
		detailTitle.Text = skin.Name
		detailTitle.TextColor3 = rarityCol
		detailDesc.Text = skin.Description
		detailSpecial.Text = string.format("★ 稀有度：%s  |  套用於全部 24 把武器", string.upper(skin.Rarity))
		barDmg.Size = UDim2.fromScale(if skin.AnimatedPulse then 1.0 else 0.72, 1)
		barRate.Size = UDim2.fromScale(math.clamp(0.35 + skin.Reflectance, 0.25, 1), 1)
		barMob.Size = UDim2.fromScale(if skin.Rarity == "Mythic" then 1.0 elseif skin.Rarity == "Legendary" then 0.88 elseif skin.Rarity == "Epic" then 0.72 elseif skin.Rarity == "Rare" then 0.55 else 0.4, 1)

		local owned = playerProfile and playerProfile.UnlockedSkins and playerProfile.UnlockedSkins[skin.Id] == true
		local equipped = playerProfile and playerProfile.EquippedSkin == skin.Id

		if equipped then
			actionBtn.Text = "✔ 使用中 (EQUIPPED)"
			actionBtn.BackgroundColor3 = Color3.fromRGB(58, 68, 86)
			actionBtn.TextColor3 = Config.Colors.TextMuted
		elseif owned then
			actionBtn.Text = "✨ 套用此皮膚 (EQUIP SKIN)"
			actionBtn.BackgroundColor3 = rarityCol
			actionBtn.TextColor3 = Config.Colors.BgDark
		else
			actionBtn.Text = string.format("🗝️ 解鎖皮膚 (%d Keys)", skin.Cost)
			actionBtn.BackgroundColor3 = Config.Colors.Gold
			actionBtn.TextColor3 = Config.Colors.BgDark
		end
		return
	end

	local spec = WeaponsData.Get(selectedWeaponId)
	if not spec then return end
	local activeSkin = (playerProfile and playerProfile.EquippedSkin) or "ViceSunset"
	update3DShowcase(spec.Id, activeSkin)

	detailTitle.Text = spec.Name
	detailTitle.TextColor3 = Config.Colors.TeamA
	detailDesc.Text = spec.Description
	detailSpecial.Text = "★ 特色：" .. spec.StatsDisplay.Special
	barDmg.Size = UDim2.fromScale(math.clamp(spec.StatsDisplay.Damage / 100, 0.05, 1), 1)
	barRate.Size = UDim2.fromScale(math.clamp(spec.StatsDisplay.FireRate / 100, 0.05, 1), 1)
	barMob.Size = UDim2.fromScale(math.clamp(spec.StatsDisplay.Mobility / 100, 0.05, 1), 1)

	local owned = playerProfile and playerProfile.UnlockedWeapons and playerProfile.UnlockedWeapons[spec.Id] == true
	local equipped = playerProfile and playerProfile.Loadout and playerProfile.Loadout[spec.Slot] == spec.Id

	if equipped then
		actionBtn.Text = "✔ 已裝備 (EQUIPPED)"
		actionBtn.BackgroundColor3 = Color3.fromRGB(58, 68, 86)
		actionBtn.TextColor3 = Config.Colors.TextMuted
	elseif owned then
		actionBtn.Text = "裝備此武器 (EQUIP)"
		actionBtn.BackgroundColor3 = Config.Colors.TeamA
		actionBtn.TextColor3 = Config.Colors.BgDark
	else
		actionBtn.Text = string.format("🗝️ 解鎖 (%d Keys)", spec.Cost)
		actionBtn.BackgroundColor3 = Config.Colors.Gold
		actionBtn.TextColor3 = Config.Colors.BgDark
	end
end

local function refreshDailyTasks()
	if not dailyTasksFrame or not playerProfile then return end
	for _, ch in ipairs(dailyTasksFrame:GetChildren()) do
		if ch:IsA("TextLabel") and ch.Name == "TaskRow" then
			ch:Destroy()
		end
	end

	for idx, taskDef in ipairs(Config.DailyTasks) do
		local prog = (playerProfile.DailyProgress and playerProfile.DailyProgress[taskDef.Id]) or 0
		local claimed = playerProfile.DailyClaimed and playerProfile.DailyClaimed[taskDef.Id] == true
		local row = Instance.new("TextLabel")
		row.Name = "TaskRow"
		row.Size = UDim2.new(1, -12, 0, 22)
		row.Position = UDim2.fromOffset(6, 24 + (idx - 1) * 24)
		row.BackgroundTransparency = 1
		row.Font = Enum.Font.GothamBold
		row.TextSize = 12
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = string.format(
			"%s %s (%d/%d) +%d Keys",
			if claimed then "✅" else "▪",
			taskDef.Title,
			math.min(prog, taskDef.Goal),
			taskDef.Goal,
			taskDef.RewardKeys
		)
		row.TextColor3 = if claimed then Config.Colors.Success else Config.Colors.TextPrimary
		row.Parent = dailyTasksFrame
	end
end

local function rebuildWeaponGrid()
	for _, ch in ipairs(weaponGrid:GetChildren()) do
		if ch:IsA("TextButton") then ch:Destroy() end
	end

	if currentTab == "Skins" then
		weaponGrid.CanvasSize = UDim2.fromOffset(0, 460)
		for _, skinId in ipairs(SkinsData.Order) do
			local skin = SkinsData.Get(skinId)
			if not skin then continue end
			local rarityCol = (SkinsData.RarityColors :: any)[skin.Rarity] or Config.Colors.TeamA
			local owned = playerProfile and playerProfile.UnlockedSkins and playerProfile.UnlockedSkins[skinId] == true
			local equipped = playerProfile and playerProfile.EquippedSkin == skinId

			local card = Instance.new("TextButton")
			card.Name = skinId
			card.Size = UDim2.fromOffset(156, 86)
			card.BackgroundColor3 = if skinId == selectedSkinId then Config.Colors.BgCardHover else Config.Colors.BgCard
			card.BorderSizePixel = 0
			card.Text = ""
			makeCorner(card, 10)
			local stCol = if equipped then Config.Colors.TeamA elseif skinId == selectedSkinId then Config.Colors.Gold else rarityCol
			makeStroke(card, stCol, if equipped or skinId == selectedSkinId then 2.2 else 1.2)
			card.Parent = weaponGrid

			-- 3-band live skin preview swatch (Primary / Secondary / Accent)
			local sw1 = Instance.new("Frame")
			sw1.Size = UDim2.new(0.45, -6, 0, 12)
			sw1.Position = UDim2.fromOffset(8, 8)
			sw1.BackgroundColor3 = skin.PrimaryColor
			sw1.BorderSizePixel = 0
			makeCorner(sw1, 4)
			sw1.Parent = card

			local sw2 = Instance.new("Frame")
			sw2.Size = UDim2.new(0.25, -4, 0, 12)
			sw2.Position = UDim2.new(0.45, 4, 0, 8)
			sw2.BackgroundColor3 = skin.SecondaryColor
			sw2.BorderSizePixel = 0
			makeCorner(sw2, 4)
			sw2.Parent = card

			local sw3 = Instance.new("Frame")
			sw3.Size = UDim2.new(0.30, -10, 0, 12)
			sw3.Position = UDim2.new(0.70, 2, 0, 8)
			sw3.BackgroundColor3 = skin.AccentColor
			sw3.BorderSizePixel = 0
			makeCorner(sw3, 4)
			sw3.Parent = card

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -14, 0, 24)
			nameLbl.Position = UDim2.fromOffset(7, 26)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.GothamBlack
			nameLbl.Text = skin.Name
			nameLbl.TextColor3 = Config.Colors.TextPrimary
			nameLbl.TextSize = 14
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.Parent = card

			local priceLbl = Instance.new("TextLabel")
			priceLbl.Size = UDim2.new(1, -14, 0, 20)
			priceLbl.Position = UDim2.fromOffset(7, 56)
			priceLbl.BackgroundTransparency = 1
			priceLbl.Font = Enum.Font.GothamBold
			priceLbl.TextSize = 12
			priceLbl.TextXAlignment = Enum.TextXAlignment.Left
			if equipped then
				priceLbl.Text = "✔ 使用中"
				priceLbl.TextColor3 = Config.Colors.TeamA
			elseif owned then
				priceLbl.Text = string.upper(skin.Rarity) .. " • 已擁有"
				priceLbl.TextColor3 = rarityCol
			else
				priceLbl.Text = "🗝️ " .. tostring(skin.Cost) .. " • " .. string.upper(skin.Rarity)
				priceLbl.TextColor3 = Config.Colors.Gold
			end
			priceLbl.Parent = card

			card.MouseButton1Click:Connect(function()
				if deps.SoundController then deps.SoundController.Play("UIClick") end
				selectedSkinId = skinId
				rebuildWeaponGrid()
				refreshDetailPane()
			end)
		end
	else
		weaponGrid.CanvasSize = UDim2.fromOffset(0, 420)
		local list = (WeaponsData.BySlot :: any)[currentTab] or {}
		for _, wId in ipairs(list) do
			local spec = WeaponsData.Get(wId)
			if not spec then continue end

			local owned = playerProfile and playerProfile.UnlockedWeapons and playerProfile.UnlockedWeapons[wId] == true
			local equipped = playerProfile and playerProfile.Loadout and playerProfile.Loadout[spec.Slot] == wId

			local card = Instance.new("TextButton")
			card.Name = wId
			card.Size = UDim2.fromOffset(156, 86)
			card.BackgroundColor3 = if wId == selectedWeaponId then Config.Colors.BgCardHover else Config.Colors.BgCard
			card.BorderSizePixel = 0
			card.Text = ""
			makeCorner(card, 10)
			local stCol = if equipped then Config.Colors.TeamA elseif wId == selectedWeaponId then Config.Colors.Gold else Color3.fromRGB(58, 68, 88)
			makeStroke(card, stCol, if equipped or wId == selectedWeaponId then 2.2 else 1.2)
			card.Parent = weaponGrid

			local swatch = Instance.new("Frame")
			swatch.Size = UDim2.new(1, -16, 0, 7)
			swatch.Position = UDim2.fromOffset(8, 8)
			swatch.BackgroundColor3 = spec.AccentColor
			swatch.BorderSizePixel = 0
			makeCorner(swatch, 3)
			swatch.Parent = card

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -14, 0, 26)
			nameLbl.Position = UDim2.fromOffset(7, 22)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.GothamBlack
			nameLbl.Text = spec.Name
			nameLbl.TextColor3 = Config.Colors.TextPrimary
			nameLbl.TextSize = 15
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.Parent = card

			local priceLbl = Instance.new("TextLabel")
			priceLbl.Size = UDim2.new(1, -14, 0, 22)
			priceLbl.Position = UDim2.fromOffset(7, 54)
			priceLbl.BackgroundTransparency = 1
			priceLbl.Font = Enum.Font.GothamBold
			priceLbl.TextSize = 13
			priceLbl.TextXAlignment = Enum.TextXAlignment.Left
			if equipped then
				priceLbl.Text = "✔ 已裝備"
				priceLbl.TextColor3 = Config.Colors.TeamA
			elseif owned then
				priceLbl.Text = "已解鎖"
				priceLbl.TextColor3 = Config.Colors.Success
			else
				priceLbl.Text = "🗝️ " .. tostring(spec.Cost) .. " Keys"
				priceLbl.TextColor3 = Config.Colors.Gold
			end
			priceLbl.Parent = card

			card.MouseButton1Click:Connect(function()
				if deps.SoundController then deps.SoundController.Play("UIClick") end
				selectedWeaponId = wId
				rebuildWeaponGrid()
				refreshDetailPane()
			end)
		end
	end

	for slotName, btn in pairs(tabButtons) do
		local active = (slotName == currentTab)
		if slotName == "Skins" then
			btn.BackgroundColor3 = if active then Color3.fromRGB(190, 88, 255) else Color3.fromRGB(40, 26, 62)
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		else
			btn.BackgroundColor3 = if active then Config.Colors.TeamA else Config.Colors.BgCard
			btn.TextColor3 = if active then Config.Colors.BgDark else Config.Colors.TextPrimary
		end
	end
end

local function buildShopUI(parent: ScreenGui)
	shopFrame = Instance.new("Frame")
	shopFrame.Name = "ShopLoadoutFrame"
	shopFrame.Size = UDim2.fromOffset(820, 520)
	shopFrame.Position = UDim2.fromScale(0.5, 0.5)
	shopFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	shopFrame.BackgroundColor3 = Config.Colors.BgDark
	shopFrame.BackgroundTransparency = 0.06
	shopFrame.BorderSizePixel = 0
	shopFrame.Visible = false
	shopFrame.ZIndex = 30
	makeCorner(shopFrame, 14)
	makeStroke(shopFrame, Config.Colors.TeamA, 2)
	shopFrame.Parent = parent

	-- Header
	shopTitleLabel = Instance.new("TextLabel")
	shopTitleLabel.Size = UDim2.fromOffset(360, 36)
	shopTitleLabel.Position = UDim2.fromOffset(22, 14)
	shopTitleLabel.BackgroundTransparency = 1
	shopTitleLabel.Font = Enum.Font.GothamBlack
	shopTitleLabel.Text = "WEAPONS & LOADOUT"
	shopTitleLabel.TextColor3 = Config.Colors.TextPrimary
	shopTitleLabel.TextSize = 24
	shopTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	shopTitleLabel.Parent = shopFrame

	shopKeysLabel = Instance.new("TextLabel")
	shopKeysLabel.Size = UDim2.fromOffset(180, 32)
	shopKeysLabel.Position = UDim2.new(1, -260, 0, 16)
	shopKeysLabel.BackgroundTransparency = 1
	shopKeysLabel.Font = Enum.Font.GothamBlack
	shopKeysLabel.Text = "🗝️ 30 Keys"
	shopKeysLabel.TextColor3 = Config.Colors.Gold
	shopKeysLabel.TextSize = 20
	shopKeysLabel.TextXAlignment = Enum.TextXAlignment.Right
	shopKeysLabel.Parent = shopFrame

	closeShopBtn = Instance.new("TextButton")
	closeShopBtn.Size = UDim2.fromOffset(38, 34)
	closeShopBtn.Position = UDim2.new(1, -54, 0, 15)
	closeShopBtn.BackgroundColor3 = Config.Colors.TeamB
	closeShopBtn.Font = Enum.Font.GothamBlack
	closeShopBtn.Text = "X"
	closeShopBtn.TextColor3 = Color3.new(1, 1, 1)
	closeShopBtn.TextSize = 18
	closeShopBtn.BorderSizePixel = 0
	makeCorner(closeShopBtn, 8)
	closeShopBtn.Parent = shopFrame
	closeShopBtn.MouseButton1Click:Connect(function()
		MenuController.SetShopOpen(false, false)
	end)

	-- 5 Category Tabs (Primary, Secondary, Melee, Utility, Skins)
	local slots = { "Primary", "Secondary", "Melee", "Utility", "Skins" }
	for i, slotName in ipairs(slots) do
		local tb = Instance.new("TextButton")
		tb.Size = UDim2.fromOffset(100, 34)
		tb.Position = UDim2.fromOffset(22 + (i - 1) * 104, 60)
		tb.BackgroundColor3 = if slotName == "Skins" then Color3.fromRGB(40, 26, 62) else Config.Colors.BgCard
		tb.Font = Enum.Font.GothamBlack
		tb.Text = if slotName == "Skins" then "✨ SKINS" else string.upper(slotName)
		tb.TextColor3 = Config.Colors.TextPrimary
		tb.TextSize = 13
		tb.BorderSizePixel = 0
		makeCorner(tb, 8)
		tb.Parent = shopFrame
		tabButtons[slotName] = tb

		tb.MouseButton1Click:Connect(function()
			if deps.SoundController then deps.SoundController.Play("UIClick") end
			currentTab = slotName
			if slotName ~= "Skins" then
				local list = (WeaponsData.BySlot :: any)[slotName]
				if list and list[1] then
					selectedWeaponId = list[1]
				end
			end
			rebuildWeaponGrid()
			refreshDetailPane()
		end)
	end

	-- Left Grid of Weapons
	weaponGrid = Instance.new("ScrollingFrame")
	weaponGrid.Size = UDim2.fromOffset(515, 395)
	weaponGrid.Position = UDim2.fromOffset(22, 106)
	weaponGrid.BackgroundTransparency = 1
	weaponGrid.BorderSizePixel = 0
	weaponGrid.ScrollBarThickness = 5
	weaponGrid.CanvasSize = UDim2.fromOffset(0, 420)
	weaponGrid.Parent = shopFrame

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(156, 86)
	gridLayout.CellPadding = UDim2.fromOffset(12, 12)
	gridLayout.Parent = weaponGrid

	-- Right Detail Pane (with LIVE 3D Rotating GTA 6 Weapon & Skin Showcase!)
	local detailPane = Instance.new("Frame")
	detailPane.Size = UDim2.fromOffset(252, 308)
	detailPane.Position = UDim2.fromOffset(548, 106)
	detailPane.BackgroundColor3 = Color3.fromRGB(28, 18, 44)
	detailPane.BorderSizePixel = 0
	makeCorner(detailPane, 12)
	makeStroke(detailPane, Color3.fromRGB(255, 85, 165), 1.8)
	detailPane.Parent = shopFrame

	local showcaseBox = Instance.new("Frame")
	showcaseBox.Size = UDim2.new(1, -16, 0, 96)
	showcaseBox.Position = UDim2.fromOffset(8, 8)
	showcaseBox.BackgroundColor3 = Color3.fromRGB(36, 18, 56)
	showcaseBox.BorderSizePixel = 0
	makeCorner(showcaseBox, 9)
	makeStroke(showcaseBox, Color3.fromRGB(0, 240, 255), 1.4)
	showcaseBox.Parent = detailPane

	local showcaseGrad = Instance.new("UIGradient")
	showcaseGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 36, 118)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(68, 24, 96)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 56, 86)),
	})
	showcaseGrad.Rotation = 135
	showcaseGrad.Parent = showcaseBox

	local backdropId = AssetIds.GetUIImage("ShowcaseBackdrop")
	if backdropId then
		local bgImg = Instance.new("ImageLabel")
		bgImg.Size = UDim2.fromScale(1, 1)
		bgImg.BackgroundTransparency = 1
		bgImg.Image = backdropId
		bgImg.ScaleType = Enum.ScaleType.Crop
		bgImg.ZIndex = 1
		makeCorner(bgImg, 9)
		bgImg.Parent = showcaseBox
	end

	previewViewport = Instance.new("ViewportFrame")
	previewViewport.Name = "Showcase3D"
	previewViewport.Size = UDim2.fromScale(1, 1)
	previewViewport.BackgroundTransparency = 1
	previewViewport.ZIndex = 2
	previewViewport.Parent = showcaseBox

	detailTitle = Instance.new("TextLabel")
	detailTitle.Size = UDim2.new(1, -20, 0, 24)
	detailTitle.Position = UDim2.fromOffset(10, 108)
	detailTitle.BackgroundTransparency = 1
	detailTitle.Font = Enum.Font.GothamBlack
	detailTitle.Text = "Assault Rifle"
	detailTitle.TextColor3 = Color3.fromRGB(0, 245, 255)
	detailTitle.TextSize = 18
	detailTitle.TextXAlignment = Enum.TextXAlignment.Left
	detailTitle.Parent = detailPane

	detailDesc = Instance.new("TextLabel")
	detailDesc.Size = UDim2.new(1, -20, 0, 34)
	detailDesc.Position = UDim2.fromOffset(10, 132)
	detailDesc.BackgroundTransparency = 1
	detailDesc.Font = Enum.Font.Gotham
	detailDesc.Text = ""
	detailDesc.TextColor3 = Config.Colors.TextMuted
	detailDesc.TextSize = 11
	detailDesc.TextWrapped = true
	detailDesc.TextXAlignment = Enum.TextXAlignment.Left
	detailDesc.TextYAlignment = Enum.TextYAlignment.Top
	detailDesc.Parent = detailPane

	detailSpecial = Instance.new("TextLabel")
	detailSpecial.Size = UDim2.new(1, -20, 0, 18)
	detailSpecial.Position = UDim2.fromOffset(10, 166)
	detailSpecial.BackgroundTransparency = 1
	detailSpecial.Font = Enum.Font.GothamBold
	detailSpecial.Text = "★ 特色"
	detailSpecial.TextColor3 = Color3.fromRGB(255, 195, 65)
	detailSpecial.TextSize = 11
	detailSpecial.TextXAlignment = Enum.TextXAlignment.Left
	detailSpecial.Parent = detailPane

	local function makeStatBar(labelText: string, yPos: number, col: Color3): Frame
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromOffset(75, 16)
		lbl.Position = UDim2.fromOffset(10, yPos)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = labelText
		lbl.TextColor3 = Config.Colors.TextPrimary
		lbl.TextSize = 11
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = detailPane

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromOffset(145, 9)
		bg.Position = UDim2.fromOffset(92, yPos + 3)
		bg.BackgroundColor3 = Config.Colors.BgDark
		bg.BorderSizePixel = 0
		makeCorner(bg, 4)
		bg.Parent = detailPane

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0.5, 1)
		fill.BackgroundColor3 = col
		fill.BorderSizePixel = 0
		makeCorner(fill, 4)
		fill.Parent = bg
		return fill
	end

	barDmg = makeStatBar("DAMAGE", 188, Color3.fromRGB(255, 72, 145))
	barRate = makeStatBar("FIRE RATE", 208, Color3.fromRGB(255, 175, 55))
	barMob = makeStatBar("MOBILITY", 228, Color3.fromRGB(0, 240, 255))

	actionBtn = Instance.new("TextButton")
	actionBtn.Size = UDim2.new(1, -20, 0, 40)
	actionBtn.Position = UDim2.new(0, 10, 1, -48)
	actionBtn.BackgroundColor3 = Config.Colors.TeamA
	actionBtn.Font = Enum.Font.GothamBlack
	actionBtn.Text = "EQUIP"
	actionBtn.TextColor3 = Config.Colors.BgDark
	actionBtn.TextSize = 15
	actionBtn.BorderSizePixel = 0
	makeCorner(actionBtn, 9)
	actionBtn.Parent = detailPane

	-- Smooth 360-degree live rotation of the 3D Showcase weapon while shop is open
	RunService.RenderStepped:Connect(function(dt: number)
		if isShopOpen and previewModel and previewModel.Parent and previewViewport and previewViewport.CurrentCamera then
			previewAngle += dt * 1.15
			local d = 3.0
			local cam = previewViewport.CurrentCamera
			cam.CFrame = CFrame.lookAt(
				Vector3.new(math.cos(previewAngle) * d, d * 0.30, math.sin(previewAngle) * d),
				Vector3.new(0, 0, -0.25)
			)
		end
	end)

	actionBtn.MouseButton1Click:Connect(function()
		if not playerProfile then return end
		if currentTab == "Skins" then
			local skin = SkinsData.Get(selectedSkinId)
			if not skin then return end
			local owned = playerProfile.UnlockedSkins and playerProfile.UnlockedSkins[skin.Id] == true
			if owned then
				playerProfile.EquippedSkin = skin.Id
				Remotes.GetEvent("EquipSkin"):FireServer(skin.Id)
				deps.WeaponController.SetSkin(skin.Id)
				if deps.SoundController then deps.SoundController.Play("UIClick") end
				rebuildWeaponGrid()
				refreshDetailPane()
			else
				local res = Remotes.GetFunction("BuySkin"):InvokeServer(skin.Id)
				if type(res) == "table" then
					if res.data then
						MenuController.SyncPlayerData(res.data)
					end
					if deps.SoundController then
						deps.SoundController.Play(if res.success then "UIBuy" else "UIClick")
					end
					if res.message then
						MenuController.ShowAnnouncement(res.message, if res.success then Config.Colors.Success else Config.Colors.TeamB)
					end
				end
			end
			return
		end

		local spec = WeaponsData.Get(selectedWeaponId)
		if not spec then return end
		local owned = playerProfile.UnlockedWeapons and playerProfile.UnlockedWeapons[spec.Id] == true

		if owned then
			local newLoadout = {
				Primary = playerProfile.Loadout.Primary,
				Secondary = playerProfile.Loadout.Secondary,
				Melee = playerProfile.Loadout.Melee,
				Utility = playerProfile.Loadout.Utility,
			}
			(newLoadout :: any)[spec.Slot] = spec.Id
			playerProfile.Loadout = newLoadout
			Remotes.GetEvent("SelectLoadout"):FireServer(newLoadout)
			deps.WeaponController.SetLoadout(newLoadout)
			if deps.SoundController then deps.SoundController.Play("UIClick") end
			rebuildWeaponGrid()
			refreshDetailPane()
		else
			local res = Remotes.GetFunction("BuyWeapon"):InvokeServer(spec.Id)
			if type(res) == "table" then
				if res.data then
					MenuController.SyncPlayerData(res.data)
				end
				if deps.SoundController then
					deps.SoundController.Play(if res.success then "UIBuy" else "UIClick")
				end
				if res.message then
					MenuController.ShowAnnouncement(res.message, if res.success then Config.Colors.Success else Config.Colors.TeamB)
				end
			end
		end
	end)

	-- Daily Tasks Panel (bottom-right of Shop)
	dailyTasksFrame = Instance.new("Frame")
	dailyTasksFrame.Size = UDim2.fromOffset(252, 88)
	dailyTasksFrame.Position = UDim2.fromOffset(548, 420)
	dailyTasksFrame.BackgroundColor3 = Color3.fromRGB(28, 18, 44)
	dailyTasksFrame.BorderSizePixel = 0
	makeCorner(dailyTasksFrame, 10)
	makeStroke(dailyTasksFrame, Color3.fromRGB(255, 165, 55), 1.2)
	dailyTasksFrame.Parent = shopFrame

	local dtHeader = Instance.new("TextLabel")
	dtHeader.Size = UDim2.new(1, -12, 0, 20)
	dtHeader.Position = UDim2.fromOffset(8, 4)
	dtHeader.BackgroundTransparency = 1
	dtHeader.Font = Enum.Font.GothamBlack
	dtHeader.Text = "📋 每日任務 (DAILY TASKS)"
	dtHeader.TextColor3 = Config.Colors.Gold
	dtHeader.TextSize = 12
	dtHeader.TextXAlignment = Enum.TextXAlignment.Left
	dtHeader.Parent = dailyTasksFrame

	-- Pre-round Lock In Bar (only visible during LOADOUT_SELECT)
	shopCountdownLabel = Instance.new("TextLabel")
	shopCountdownLabel.Size = UDim2.fromOffset(180, 32)
	shopCountdownLabel.Position = UDim2.new(0.5, -90, 0, 16)
	shopCountdownLabel.BackgroundTransparency = 1
	shopCountdownLabel.Font = Enum.Font.GothamBlack
	shopCountdownLabel.Text = "倒數 10s"
	shopCountdownLabel.TextColor3 = Config.Colors.Gold
	shopCountdownLabel.TextSize = 20
	shopCountdownLabel.Visible = false
	shopCountdownLabel.Parent = shopFrame

	lockInBtn = Instance.new("TextButton")
	lockInBtn.Size = UDim2.fromOffset(220, 44)
	lockInBtn.Position = UDim2.new(0.5, -110, 1, 14)
	lockInBtn.BackgroundColor3 = Config.Colors.Success
	lockInBtn.Font = Enum.Font.GothamBlack
	lockInBtn.Text = "✔ LOCK IN 鎖定裝備"
	lockInBtn.TextColor3 = Config.Colors.BgDark
	lockInBtn.TextSize = 18
	lockInBtn.BorderSizePixel = 0
	lockInBtn.Visible = false
	makeCorner(lockInBtn, 10)
	lockInBtn.Parent = shopFrame

	lockInBtn.MouseButton1Click:Connect(function()
		Remotes.GetEvent("LockLoadout"):FireServer()
		lockInBtn.Text = "已鎖定，等待對手..."
		lockInBtn.BackgroundColor3 = Color3.fromRGB(70, 82, 104)
	end)
end

local function populateMapPreview(vp: ViewportFrame, mapSpec: MapsData.MapSpec)
	vp.Ambient = Color3.fromRGB(220, 195, 230)
	vp.LightColor = Color3.fromRGB(255, 215, 195)
	vp.LightDirection = Vector3.new(-1, -1.5, -1)

	local model = Instance.new("Model")
	model.Name = "MapPreview_" .. mapSpec.Id
	for idx, p in ipairs(mapSpec.Parts) do
		if idx > 45 then break end
		local part = Instance.new(p.Class or "Part") :: BasePart
		part.Size = p.Size
		local rot = p.Rotation or Vector3.new(0, 0, 0)
		part.CFrame = CFrame.new(p.Offset) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		part.Color = p.Color
		part.Material = p.Material or Enum.Material.SmoothPlastic
		part.Transparency = p.Transparency or 0
		part.Anchored = true
		part.Parent = model
	end
	model.Parent = vp

	local cam = Instance.new("Camera")
	cam.FieldOfView = 45
	cam.CFrame = CFrame.lookAt(Vector3.new(75, 58, 82), Vector3.new(0, 6, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
end

local function buildMapVoteUI(parent: ScreenGui)
	mapVoteFrame = Instance.new("Frame")
	mapVoteFrame.Name = "MapVoteFrame"
	mapVoteFrame.Size = UDim2.fromOffset(780, 390)
	mapVoteFrame.Position = UDim2.fromScale(0.5, 0.5)
	mapVoteFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mapVoteFrame.BackgroundColor3 = Color3.fromRGB(26, 16, 42)
	mapVoteFrame.BackgroundTransparency = 0.04
	mapVoteFrame.BorderSizePixel = 0
	mapVoteFrame.Visible = false
	mapVoteFrame.ZIndex = 32
	makeCorner(mapVoteFrame, 16)
	makeStroke(mapVoteFrame, Color3.fromRGB(255, 95, 175), 2.5)
	mapVoteFrame.Parent = parent

	-- GTA 6 Vice City Sunset Header Banner
	local headerBar = Instance.new("Frame")
	headerBar.Size = UDim2.new(1, -24, 0, 74)
	headerBar.Position = UDim2.fromOffset(12, 12)
	headerBar.BackgroundColor3 = Color3.fromRGB(165, 38, 120)
	headerBar.BorderSizePixel = 0
	makeCorner(headerBar, 12)
	headerBar.Parent = mapVoteFrame

	local hGrad = Instance.new("UIGradient")
	hGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 58, 145)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 145, 65)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 215, 245)),
	})
	hGrad.Parent = headerBar

	local bannerImgId = AssetIds.GetUIImage("HeaderBanner")
	if bannerImgId then
		local bImg = Instance.new("ImageLabel")
		bImg.Size = UDim2.fromScale(1, 1)
		bImg.BackgroundTransparency = 1
		bImg.Image = bannerImgId
		bImg.ImageTransparency = 0.25
		bImg.ScaleType = Enum.ScaleType.Crop
		makeCorner(bImg, 12)
		bImg.Parent = headerBar
	end

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 38)
	title.Position = UDim2.fromOffset(0, 6)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "🌴 SELECT ARENA MAP • 選擇對戰地圖"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.35
	title.TextSize = 24
	title.ZIndex = 3
	title.Parent = headerBar

	mapVoteTimerLabel = Instance.new("TextLabel")
	mapVoteTimerLabel.Size = UDim2.new(1, 0, 0, 24)
	mapVoteTimerLabel.Position = UDim2.fromOffset(0, 44)
	mapVoteTimerLabel.BackgroundTransparency = 1
	mapVoteTimerLabel.Font = Enum.Font.GothamBlack
	mapVoteTimerLabel.Text = "10 秒後自動開戰（點擊地圖立即選擇）"
	mapVoteTimerLabel.TextColor3 = Color3.fromRGB(255, 245, 160)
	mapVoteTimerLabel.TextStrokeTransparency = 0.4
	mapVoteTimerLabel.TextSize = 15
	mapVoteTimerLabel.ZIndex = 3
	mapVoteTimerLabel.Parent = headerBar

	for i, mapId in ipairs(MapsData.MapOrder) do
		local spec = MapsData.Get(mapId)
		if not spec then continue end

		local card = Instance.new("TextButton")
		card.Size = UDim2.fromOffset(236, 274)
		card.Position = UDim2.fromOffset(22 + (i - 1) * 250, 98)
		card.BackgroundColor3 = Color3.fromRGB(34, 22, 54)
		card.BorderSizePixel = 0
		card.Text = ""
		makeCorner(card, 12)
		makeStroke(card, spec.AccentColor, 2.2)
		card.Parent = mapVoteFrame
		mapCardButtons[mapId] = card

		-- Live 3D Miniature Arena Preview!
		local vpFrame = Instance.new("ViewportFrame")
		vpFrame.Size = UDim2.new(1, -16, 0, 124)
		vpFrame.Position = UDim2.fromOffset(8, 8)
		vpFrame.BackgroundColor3 = Color3.fromRGB(58, 32, 86)
		vpFrame.BorderSizePixel = 0
		makeCorner(vpFrame, 9)
		vpFrame.Parent = card
		populateMapPreview(vpFrame, spec)

		local mName = Instance.new("TextLabel")
		mName.Size = UDim2.new(1, -16, 0, 28)
		mName.Position = UDim2.fromOffset(8, 140)
		mName.BackgroundTransparency = 1
		mName.Font = Enum.Font.GothamBlack
		mName.Text = string.upper(spec.Name)
		mName.TextColor3 = spec.AccentColor
		mName.TextSize = 21
		mName.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -20, 0, 52)
		sub.Position = UDim2.fromOffset(10, 170)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.Text = spec.Subtitle
		sub.TextColor3 = Color3.fromRGB(220, 215, 235)
		sub.TextSize = 12
		sub.TextWrapped = true
		sub.Parent = card

		local voteTag = Instance.new("TextLabel")
		voteTag.Name = "VoteTag"
		voteTag.Size = UDim2.new(1, -24, 0, 34)
		voteTag.Position = UDim2.new(0, 12, 1, -44)
		voteTag.BackgroundColor3 = spec.AccentColor
		voteTag.BackgroundTransparency = 0.15
		voteTag.Font = Enum.Font.GothamBlack
		voteTag.Text = "點擊選擇此地圖"
		voteTag.TextColor3 = Color3.fromRGB(16, 14, 24)
		voteTag.TextSize = 14
		makeCorner(voteTag, 8)
		voteTag.Parent = card

		card.MouseButton1Click:Connect(function()
			if deps.SoundController then deps.SoundController.Play("UIClick") end
			votedMapId = mapId
			Remotes.GetEvent("VoteMap"):FireServer(mapId)
			for mId, btn in pairs(mapCardButtons) do
				local tag = btn:FindFirstChild("VoteTag")
				if tag and tag:IsA("TextLabel") then
					if mId == mapId then
						tag.Text = "✔ 已選擇！"
						tag.BackgroundColor3 = Config.Colors.Success
						tag.TextColor3 = Config.Colors.BgDark
					else
						tag.Text = "點擊選擇此地圖"
						tag.BackgroundColor3 = Color3.fromRGB(68, 56, 92)
						tag.TextColor3 = Color3.fromRGB(220, 215, 235)
					end
				end
			end
		end)
	end
end

local function buildBannersAndSummary(parent: ScreenGui)
	-- Round Banner (ROUND 1 / ROUND WON / ROUND LOST)
	roundBanner = Instance.new("Frame")
	roundBanner.Name = "RoundBanner"
	roundBanner.Size = UDim2.new(1, 0, 0, 120)
	roundBanner.Position = UDim2.fromScale(0, 0.34)
	roundBanner.BackgroundColor3 = Config.Colors.BgDark
	roundBanner.BackgroundTransparency = 0.16
	roundBanner.BorderSizePixel = 0
	roundBanner.Visible = false
	roundBanner.ZIndex = 25
	roundBanner.Parent = parent

	roundBannerTitle = Instance.new("TextLabel")
	roundBannerTitle.Size = UDim2.new(1, 0, 0, 62)
	roundBannerTitle.Position = UDim2.fromOffset(0, 14)
	roundBannerTitle.BackgroundTransparency = 1
	roundBannerTitle.Font = Enum.Font.GothamBlack
	roundBannerTitle.Text = "ROUND 1"
	roundBannerTitle.TextColor3 = Config.Colors.TeamA
	roundBannerTitle.TextSize = 48
	roundBannerTitle.Parent = roundBanner

	roundBannerSub = Instance.new("TextLabel")
	roundBannerSub.Size = UDim2.new(1, 0, 0, 30)
	roundBannerSub.Position = UDim2.fromOffset(0, 76)
	roundBannerSub.BackgroundTransparency = 1
	roundBannerSub.Font = Enum.Font.GothamBold
	roundBannerSub.Text = ""
	roundBannerSub.TextColor3 = Config.Colors.TextPrimary
	roundBannerSub.TextSize = 18
	roundBannerSub.Parent = roundBanner

	-- Match End Summary Window
	summaryFrame = Instance.new("Frame")
	summaryFrame.Name = "MatchSummary"
	summaryFrame.Size = UDim2.fromOffset(540, 360)
	summaryFrame.Position = UDim2.fromScale(0.5, 0.5)
	summaryFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	summaryFrame.BackgroundColor3 = Config.Colors.BgDark
	summaryFrame.BackgroundTransparency = 0.06
	summaryFrame.BorderSizePixel = 0
	summaryFrame.Visible = false
	summaryFrame.ZIndex = 35
	makeCorner(summaryFrame, 14)
	makeStroke(summaryFrame, Config.Colors.Gold, 2.5)
	summaryFrame.Parent = parent

	summaryTitle = Instance.new("TextLabel")
	summaryTitle.Size = UDim2.new(1, 0, 0, 62)
	summaryTitle.Position = UDim2.fromOffset(0, 18)
	summaryTitle.BackgroundTransparency = 1
	summaryTitle.Font = Enum.Font.GothamBlack
	summaryTitle.Text = "VICTORY"
	summaryTitle.TextColor3 = Config.Colors.TeamA
	summaryTitle.TextSize = 46
	summaryTitle.Parent = summaryFrame

	summaryScore = Instance.new("TextLabel")
	summaryScore.Size = UDim2.new(1, 0, 0, 38)
	summaryScore.Position = UDim2.fromOffset(0, 82)
	summaryScore.BackgroundTransparency = 1
	summaryScore.Font = Enum.Font.GothamBlack
	summaryScore.Text = "5  -  2"
	summaryScore.TextColor3 = Config.Colors.TextPrimary
	summaryScore.TextSize = 30
	summaryScore.Parent = summaryFrame

	summaryBody = Instance.new("TextLabel")
	summaryBody.Size = UDim2.new(1, -48, 0, 190)
	summaryBody.Position = UDim2.fromOffset(24, 134)
	summaryBody.BackgroundTransparency = 1
	summaryBody.Font = Enum.Font.GothamBold
	summaryBody.Text = ""
	summaryBody.TextColor3 = Config.Colors.TextPrimary
	summaryBody.TextSize = 17
	summaryBody.TextWrapped = true
	summaryBody.TextYAlignment = Enum.TextYAlignment.Top
	summaryBody.Parent = summaryFrame

	-- Server-Wide WinStreak / System Announcement Banner
	announcementLabel = Instance.new("TextLabel")
	announcementLabel.Name = "Announcement"
	announcementLabel.Size = UDim2.fromOffset(560, 38)
	announcementLabel.Position = UDim2.new(0.5, 0, 0, 92)
	announcementLabel.AnchorPoint = Vector2.new(0.5, 0)
	announcementLabel.BackgroundColor3 = Config.Colors.BgDark
	announcementLabel.BackgroundTransparency = 0.15
	announcementLabel.Font = Enum.Font.GothamBlack
	announcementLabel.Text = ""
	announcementLabel.TextColor3 = Config.Colors.Gold
	announcementLabel.TextSize = 16
	announcementLabel.Visible = false
	announcementLabel.ZIndex = 40
	makeCorner(announcementLabel, 8)
	makeStroke(announcementLabel, Config.Colors.Gold, 1.5)
	announcementLabel.Parent = parent
end

function MenuController.ShowAnnouncement(text: string, color: Color3?)
	if not announcementLabel then return end
	announcementLabel.Text = text
	announcementLabel.TextColor3 = color or Config.Colors.Gold
	announcementLabel.Visible = true
	task.delay(4.0, function()
		if announcementLabel and announcementLabel.Text == text then
			announcementLabel.Visible = false
		end
	end)
end

function MenuController.SetShopOpen(open: boolean, preRound: boolean?)
	isShopOpen = open
	isPreRoundSelect = (preRound == true)
	shopFrame.Visible = open
	lockInBtn.Visible = isPreRoundSelect
	shopCountdownLabel.Visible = isPreRoundSelect
	closeShopBtn.Visible = not isPreRoundSelect

	if open then
		lockInBtn.Text = "✔ LOCK IN 鎖定裝備"
		lockInBtn.BackgroundColor3 = Config.Colors.Success
		rebuildWeaponGrid()
		refreshDetailPane()
		refreshDailyTasks()
	end
	refreshMouseLock()
end

function MenuController.SyncPlayerData(profile: any)
	playerProfile = profile
	if shopKeysLabel and profile then
		shopKeysLabel.Text = "🗝️ " .. tostring(profile.Keys or 0) .. " Keys"
	end
	deps.HUDController.UpdateProfileBar(profile)
	if profile and profile.EquippedSkin then
		deps.WeaponController.SetSkin(profile.EquippedSkin)
	end
	if profile and profile.Loadout then
		deps.WeaponController.SetLoadout(profile.Loadout)
	end
	if isShopOpen then
		rebuildWeaponGrid()
		refreshDetailPane()
		refreshDailyTasks()
	end
end

function MenuController.HandleMatchState(state: string, payload: any)
	currentMatchState = state
	deps.HUDController.UpdateMatchScoreboard(state, payload)

	if state == "MAP_VOTE" then
		votedMapId = nil
		isMapVoteOpen = true
		isSummaryOpen = false
		MenuController.SetShopOpen(false, false)
		summaryFrame.Visible = false
		roundBanner.Visible = false
		mapVoteFrame.Visible = true
		for _, btn in pairs(mapCardButtons) do
			local tag = btn:FindFirstChild("VoteTag")
			if tag and tag:IsA("TextLabel") then
				tag.Text = "點擊投票"
				tag.TextColor3 = Config.Colors.TeamA
			end
		end
		refreshMouseLock()

		countdownToken += 1
		local myToken = countdownToken
		local dur = (type(payload) == "table" and payload.Duration) or Config.MapVoteDuration
		task.spawn(function()
			for t = math.floor(dur), 1, -1 do
				if not isMapVoteOpen or countdownToken ~= myToken then break end
				mapVoteTimerLabel.Text = string.format("%d 秒後鎖定地圖...", t)
				task.wait(1)
			end
		end)
	elseif state == "LOADOUT_SELECT" then
		isMapVoteOpen = false
		mapVoteFrame.Visible = false
		roundBanner.Visible = false
		if currentTab == "Skins" then
			currentTab = "Primary"
		end
		local rNum = (type(payload) == "table" and payload.Round) or 1
		if shopTitleLabel then
			shopTitleLabel.Text = string.format("⚔ ROUND %d 選槍階段 — 重新選擇武器", rNum)
		end
		MenuController.SetShopOpen(true, true)

		countdownToken += 1
		local myToken = countdownToken
		local dur = (type(payload) == "table" and payload.Duration) or Config.LoadoutSelectDuration
		task.spawn(function()
			for t = math.floor(dur), 1, -1 do
				if not isShopOpen or not isPreRoundSelect or countdownToken ~= myToken then break end
				shopCountdownLabel.Text = string.format("選槍倒數 %ds", t)
				task.wait(1)
			end
		end)
	elseif state == "ROUND_INTRO" then
		isMapVoteOpen = false
		mapVoteFrame.Visible = false
		MenuController.SetShopOpen(false, false)
		deps.WeaponController.ResetAllAmmo()
		if deps.SoundController then deps.SoundController.Play("RoundStart") end

		roundBannerTitle.Text = "ROUND " .. tostring((payload and payload.Round) or 1)
		roundBannerTitle.TextColor3 = Config.Colors.Gold
		roundBannerSub.Text = "地圖：" .. tostring((payload and payload.MapName) or "Arena") .. " — 準備開戰！"
		roundBanner.Visible = true
	elseif state == "ROUND_ACTIVE" then
		roundBanner.Visible = false
	elseif state == "ROUND_END" then
		local winner = payload and payload.WinnerTeam
		local myTeam = payload and payload.MyTeam
		if winner == "DRAW" then
			roundBannerTitle.Text = "ROUND DRAW"
			roundBannerTitle.TextColor3 = Config.Colors.Gold
		elseif winner == myTeam then
			roundBannerTitle.Text = "ROUND WON"
			roundBannerTitle.TextColor3 = Config.Colors.TeamA
			if deps.SoundController then deps.SoundController.Play("RoundWin") end
		else
			roundBannerTitle.Text = "ROUND LOST"
			roundBannerTitle.TextColor3 = Config.Colors.TeamB
			if deps.SoundController then deps.SoundController.Play("RoundLose") end
		end
		roundBannerSub.Text = string.format("目前比數  %d  -  %d  (先贏 5 回合獲勝)", payload.ScoreA or 0, payload.ScoreB or 0)
		roundBanner.Visible = true
	elseif state == "MATCH_END" then
		roundBanner.Visible = false
		MenuController.SetShopOpen(false, false)
		isSummaryOpen = true
		summaryFrame.Visible = true

		local won = payload and payload.Won == true
		if deps.SoundController then
			deps.SoundController.Play(if won then "RoundWin" else "RoundLose")
		end
		summaryTitle.Text = if won then "🏆 VICTORY" else "DEFEAT"
		summaryTitle.TextColor3 = if won then Config.Colors.TeamA else Config.Colors.TeamB
		summaryScore.Text = string.format("%d   -   %d", payload.ScoreA or 0, payload.ScoreB or 0)
		summaryBody.Text = string.format(
			"MVP 玩家：%s\n\n擊殺 / 死亡：%d / %d    |    總傷害：%d\n獲得獎勵：+%d Keys    |    +%d XP\n目前連勝：🔥 %d\n\n即將返回大廳...",
			tostring(payload.MVP or "-"),
			payload.Kills or 0,
			payload.Deaths or 0,
			payload.Damage or 0,
			payload.KeysEarned or 0,
			payload.XPEarned or 0,
			payload.WinStreak or 0
		)
		refreshMouseLock()
	elseif state == "LOBBY" then
		isMapVoteOpen = false
		isSummaryOpen = false
		mapVoteFrame.Visible = false
		roundBanner.Visible = false
		summaryFrame.Visible = false
		MenuController.SetShopOpen(false, false)
		deps.WeaponController.ResetAllAmmo()
	end
end

function MenuController.Init(menuDeps: MenuDeps)
	deps = menuDeps

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	menuGui = Instance.new("ScreenGui")
	menuGui.Name = "RIVALS_Menus"
	menuGui.ResetOnSpawn = false
	menuGui.IgnoreGuiInset = true
	menuGui.DisplayOrder = 10
	menuGui.Parent = playerGui

	-- Invisible Modal button unlocks mouse cursor cleanly while CameraMode is LockFirstPerson
	modalBlocker = Instance.new("TextButton")
	modalBlocker.Name = "ModalCursorUnlocker"
	modalBlocker.Size = UDim2.fromScale(1, 1)
	modalBlocker.BackgroundTransparency = 1
	modalBlocker.Text = ""
	modalBlocker.Modal = true
	modalBlocker.Visible = false
	modalBlocker.ZIndex = 1
	modalBlocker.Parent = menuGui

	buildShopUI(menuGui)
	buildMapVoteUI(menuGui)
	buildBannersAndSummary(menuGui)

	deps.HUDController.SetOpenShopCallback(function()
		if currentMatchState == "LOBBY" then
			if not isShopOpen and currentTab == "Skins" then
				currentTab = "Primary"
			end
			MenuController.SetShopOpen(not isShopOpen, false)
		end
	end)

	deps.HUDController.SetOpenSkinsCallback(function()
		if currentMatchState == "LOBBY" then
			if isShopOpen and currentTab == "Skins" then
				MenuController.SetShopOpen(false, false)
			else
				currentTab = "Skins"
				MenuController.SetShopOpen(true, false)
			end
		end
	end)

	-- Toggle Armory with B key, Skins with K key (only in Lobby)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if currentMatchState == "LOBBY" and not isMapVoteOpen and not isSummaryOpen and not isPreRoundSelect then
			if input.KeyCode == Enum.KeyCode.B then
				if deps.SoundController then deps.SoundController.Play("UIClick") end
				MenuController.SetShopOpen(not isShopOpen, false)
			elseif input.KeyCode == Enum.KeyCode.K then
				if deps.SoundController then deps.SoundController.Play("UIClick") end
				if isShopOpen and currentTab == "Skins" then
					MenuController.SetShopOpen(false, false)
				else
					currentTab = "Skins"
					MenuController.SetShopOpen(true, false)
				end
			end
		end
	end)

	Remotes.GetEvent("Announcement").OnClientEvent:Connect(function(text: string, color: Color3?)
		MenuController.ShowAnnouncement(text, color)
	end)
end

return MenuController
