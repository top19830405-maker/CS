# Roblox《RIVALS》(競爭者) 競技場射擊遊戲

完整以 **Luau** 程式化建構的 Roblox 第一人稱競技場對決射擊遊戲專案，支援 **Roblox Studio 直接開啟 `.rbxlx`** 與 **Rojo 7+ 同步開發**。所有地圖、第一人稱武器 ViewModel、視覺特效與 UI 均由純程式碼生成，無需任何外部 Asset ID。

---

## 核心特色

- **經典 FT5 (First to 5) 競技對決**：支援大廳 `1v1`、`2v2`、`3v3`、`5v5` 與單人測試專用 **`1v1 VS BOT`** 對決板，完整包含 3 秒配對倒數 → 8 秒選圖投票 (`MAP_VOTE`) → 10 秒回合前選槍 (`LOADOUT_SELECT` + Lock In) → 回合開戰 → 先贏 5 回合結算。
- **單人即可完整遊玩**：內建 **大廳靶場 (Shooting Range)**（3 個 150 HP 3 秒重生靶子 + 2 個無限血量 DPS 測試假人）以及 **1v1 VS BOT AI 對手**，在 Roblox Studio 按 `Play Solo` 即可體驗完整戰鬥與獎勵循環。
- **24 把完整武器系統 (4 欄位)**：
  - **Primary (7)**：`Assault Rifle`、`Burst Rifle`、`Sniper`、`Shotgun`、`Bow`、`Paintball Gun`、`Minigun`
  - **Secondary (5)**：`Handgun`、`Revolver`、`Uzi`、`Flare Gun`、`Daggers`
  - **Melee (5)**：`Fists`、`Scythe`、`Katana`、`Chainsaw`、`Trowel`
  - **Utility (7)**：`Grenade`、`Flashbang`、`Smoke Grenade`、`Molotov`、`Medkit`、`Satchel`、`War Horn`
- **極致流暢移動系統**：20 studs/s 基礎移動、蹲下、高速滑鏟（44 studs/s + 下坡加速至 52 studs/s + 斜坡 Ramp Boost + 鏡頭微傾與動態 FOV）、滑鏟跳保留 90% 動量與空中微調 (Air Strafing)、二段跳 (`Fists`/`Bow`/`Daggers`)、`Scythe` 空中衝刺、手榴彈跳與 `Satchel Jump`。
- **3 張對稱競技場地圖**：
  - `Arena`（經典競技場：中央高台 4 向斜坡、雙側二樓走道、掩體箱）
  - `Construction`（高空工地：斷橋跳躍、鋼樑木板便道、中央雙層鷹架狙擊塔、高空墜落 `KillZone`）
  - `Docks`（貨櫃碼頭：紅/藍/黃/綠貨櫃巷道、可攀爬木箱斜坡、中央高架天橋）
- **經濟、連勝與每日任務**：初始贈送 `30 Keys`，支援商店解鎖武器、對戰 XP/升級、連勝頭頂徽章與全服連勝公告、DataStore 存檔（Studio 自動 fallback 記憶體存檔）。

---

## 操作按鍵一覽

| 按鍵 | 功能 |
|---|---|
| `W / A / S / D` | 移動與空中微調 (Air Strafing) |
| `Space` | 跳躍 / 滑鏟跳 (保留 90% 動量) / 二段跳 (裝備 Fists, Bow, Daggers) |
| `C` 或 `LeftCtrl` | 蹲下 / 奔跑中觸發高速滑鏟 (Slide) |
| `LMB (左鍵)` | 開火 / 弓箭蓄力 / 近戰揮砍 / 投擲道具 / 治療引導 |
| `RMB (右鍵)` | 開鏡 (Sniper 25° 狙擊鏡 / 步槍 ADS) 或武器專屬技能（`Revolver` 速射、`Minigun` 預轉、`Scythe` 衝刺、`Katana` 子彈反彈、`Chainsaw` 衝鋒、`Trowel` 築牆、`Satchel` 遠端引爆、`Medkit` 快速治療） |
| `1 / 2 / 3 / 4` | 切換 Primary / Secondary / Melee / Utility |
| `F` | 快速近戰 (Quick Melee) |
| `G` | 快速使用戰術道具 (Quick Utility) |
| `R` | 換彈（Shotgun 支援分段換彈且可射擊中斷） |
| `B` | 開啟 / 關閉武器商店、Loadout 配置與每日任務介面 |

---

## 啟動方式

### 方式一：直接於 Roblox Studio 開啟 `.rbxlx`（最快）
1. 若修改了 `src/` 內程式碼，可執行打包腳本重新生成：
   ```bash
   python3 build_rbxlx.py
   ```
2. 直接於 **Roblox Studio** 開啟 `RIVALS.rbxlx`。
3. 點擊工具列 **Play (F5)** 進入大廳，可先在靶場試槍、按 `B` 購買武器，或踩上金色 **`1v1 VS BOT`** 踏板立刻開始 1v1 FT5 對決！

### 方式二：使用 Rojo 7+ 同步
1. 在本目錄啟動 Rojo 伺服器：
   ```bash
   rojo serve default.project.json
   ```
2. 在 Roblox Studio 開啟空白專案，使用 Rojo 插件連線 `localhost:34872` 即可即時同步所有程式碼。

---

## 專案目錄結構

```text
├── DESIGN_SPEC.md          # 完整遊戲設計規格書
├── README.md               # 本說明文件
├── default.project.json    # Rojo 7+ 專案設定
├── build_rbxlx.py          # 純 Python 標準函式庫 .rbxlx 打包工具
├── RIVALS.rbxlx            # 生成的 Roblox Studio 地圖檔
└── src/
    ├── shared/             # ReplicatedStorage.Shared
    │   ├── Config.luau
    │   ├── WeaponsData.luau
    │   ├── MapsData.luau
    │   └── Remotes.luau
    ├── server/             # ServerScriptService.Server
    │   ├── Main.server.luau
    │   ├── MapBuilder.luau
    │   ├── PlayerDataService.luau
    │   ├── MatchManager.luau
    │   ├── CombatServer.luau
    │   └── BotController.luau
    └── client/             # StarterPlayer.StarterPlayerScripts.Client
        ├── Main.client.luau
        ├── MovementController.luau
        ├── WeaponController.luau
        ├── HUDController.luau
        └── MenuController.luau
```
