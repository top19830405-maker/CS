--!strict
-- GTA 6 x RIVALS Custom Art Asset Registry (ReplicatedStorage.Shared.AssetIds)
-- 使用方式：
-- 1. 在 Roblox Studio 開啟「素材管理員 (Asset Manager) → Images → 批次匯入 (Bulk Import)」
-- 2. 全選本專案 assets/gta6/ 資料夾中的 6 張高畫質 GTA 6 風格圖片匯入
-- 3. 將取得的 rbxassetid:// 編號貼到下方對應欄位，全遊戲 3D 武器貼圖與 GTA6 介面背景就會自動啟用！
-- （即使尚未匯入留空 ""，遊戲也會自動使用內建 GTA 6 霓虹漸層與 3D ViewportFrame 渲染，絕不報錯）

local AssetIds = {}

AssetIds.Skins = {
	-- 對應 assets/gta6/skin_vice_sunset.jpg
	ViceSunset = "",
	-- 對應 assets/gta6/skin_miami_cyber.jpg
	CyberCyan = "",
	-- 對應 assets/gta6/skin_cartel_gold.jpg
	GoldPlated = "",
	-- 對應 assets/gta6/skin_vice_magma.jpg
	ObsidianMagma = "",
}

AssetIds.UI = {
	-- 對應 assets/gta6/ui_gta6_banner.jpg（商店標題橫幅與頂部背景）
	HeaderBanner = "",
	-- 對應 assets/gta6/ui_gta6_showcase_bg.jpg（商店右側 3D 武器展示台背景）
	ShowcaseBackdrop = "",
}

function AssetIds.GetSkinTexture(skinId: string): string?
	local id = (AssetIds.Skins :: any)[skinId]
	if type(id) == "string" and id ~= "" then
		return id
	end
	return nil
end

function AssetIds.GetUIImage(key: string): string?
	local id = (AssetIds.UI :: any)[key]
	if type(id) == "string" and id ~= "" then
		return id
	end
	return nil
end

return AssetIds
