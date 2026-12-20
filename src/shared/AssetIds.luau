--!strict
-- GTA 6 x RIVALS Custom Art Asset Registry (ReplicatedStorage.Shared.AssetIds)
-- 已綁定使用者匯入的 6 張高畫質 GTA 6 風格貼圖與介面背景（支援自動補齊 rbxassetid:// 前綴）

local AssetIds = {}

AssetIds.Skins = {
	-- 對應 assets/gta6/skin_vice_sunset.jpg
	ViceSunset = "rbxassetid://78431600410992",
	-- 對應 assets/gta6/skin_miami_cyber.jpg
	CyberCyan = "rbxassetid://122887662640436",
	-- 對應 assets/gta6/skin_cartel_gold.jpg
	GoldPlated = "rbxassetid://131303834721078",
	-- 對應 assets/gta6/skin_vice_magma.jpg
	ObsidianMagma = "rbxassetid://70652818775969",
}

AssetIds.UI = {
	-- 對應 assets/gta6/ui_gta6_banner.jpg（商店標題橫幅背景）
	HeaderBanner = "rbxassetid://106059439655198",
	-- 對應 assets/gta6/ui_gta6_showcase_bg.jpg（商店右側 3D 武器展示台背景）
	ShowcaseBackdrop = "rbxassetid://94034764802140",
}

local function normalizeAssetId(raw: any): string?
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	if string.find(raw, "^%d+$") then
		return "rbxassetid://" .. raw
	end
	return raw
end

function AssetIds.GetSkinTexture(skinId: string): string?
	return normalizeAssetId((AssetIds.Skins :: any)[skinId])
end

function AssetIds.GetUIImage(key: string): string?
	return normalizeAssetId((AssetIds.UI :: any)[key])
end

return AssetIds
