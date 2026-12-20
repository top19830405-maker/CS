# Roblox《RIVALS》競技場射擊遊戲 — 完整開發設計規格書 (DESIGN_SPEC.md)

> **參考原型**：Roblox《RIVALS》（Nosniy Games 開發）  
> **目標平台**：Roblox Studio (Luau) — 支援 Rojo 標準專案同步與一鍵打包 `.rbxlx` 檔案直接開啟遊玩  
> **文件用途**：提供程式編輯者可直接照表實作的完整數值、架構、網路協定、地圖座標與 UI 規格

---

## 1. 核心玩法循環 (Core Gameplay Loop)

### 1.1 基礎戰鬥規則
- **玩家最大血量 (MaxHealth)**：`150 HP`（標準 Duel 規則，讓 Sniper 爆頭 150 一擊必殺、Medkit 滿補 70 HP 約為半條血）。
- **視角模式**：強制第一人稱 (`LockFirstPerson`)，支援自訂第一人稱 ViewModel（手持武器模型、後座力動畫、換彈動畫、格擋/揮砍動畫）。
- **單人/多人皆可暢玩**：
  - 支援標準多人對決：**1v1、2v2、3v3、4v4、5v5**。
  - **內建單人測試支援 (Solo / Bot Duel)**：大廳額外提供「1v1 AI 對決板 (VS Bot)」與「靶場 (Shooting Range)」，讓開發者或玩家在 Roblox Studio 單人啟動 (`Play Solo`) 時，無需第二名玩家也能完整體驗配對、選圖、選槍、戰鬥、擊殺、回合結算與獎勵循環。

### 1.2 大廳與配對系統 (Lobby & Duel Pads)
1. **大廳區域 (Lobby)**：
   - 玩家進入遊戲後出生於大廳廣場，可自由移動、開啟商店/裝備介面、或進入靶場試用所有武器（含未解鎖武器）。
   - **對決板 (Duel Pads)**：大廳中央走廊兩側配置成對的發光踏板（Team A 青色 vs Team B 橘紅色）：
     - `1v1` × 2 組（每側需 1 人）
     - `2v2` × 1 組（每側需 2 人）
     - `3v3` × 1 組（每側需 3 人）
     - `5v5` × 1 組（每側需 5 人）
     - `1v1 VS BOT` × 1 組（僅需 1 名玩家踏上即啟動 AI 對決）
   - 踏板上方設置 `BillboardGui` / `SurfaceGui` 顯示模式名稱與當前人數（例如 `1v1 | 1/1 vs 0/1`）。
   - 雙方達標後觸發 **3 秒倒數**（期間離開踏板則取消），倒數結束即建立獨立 Match 實例並傳送至選圖階段。

### 1.3 回合制對決流程 (First to 5 State Machine)
每場對決 (Match) 採用明確的狀態機：

```text
[LOBBY]
  │ (Duel Pad 3s 倒數完成)
  ▼
[MAP_VOTE] (8 秒) ── 顯示 3 張候選地圖 (Arena / Construction / Docks)，最高票勝出，平票隨機
  │
  ▼
┌─► [LOADOUT_SELECT] (10 秒，雙方全體鎖定 Lock In 可提前結束)
│     └─ 每回合開始前皆可自由切換 Primary / Secondary / Melee / Utility
│   ▼
│   [ROUND_INTRO] (2 秒) ── 傳送至各隊出生點、重置 150 HP 與彈藥、顯示 "ROUND X" 橫幅、短暫凍結移動
│   ▼
│   [ROUND_ACTIVE] (最長 90 秒)
│     ├─ 擊殺敵方全體 ──► 該隊獲得 1 分
│     └─ 時間歸零 ──► 存活人數較多者勝；若相同則總剩餘血量較高者勝；仍相同則平手重打
│   ▼
│   [ROUND_END] (3 秒) ── 顯示 "ROUND WON / ROUND LOST"、更新比數板 (0-0 至 5)
│     ├─ 若任一方分數 < 5 ──┘ (回到 LOADOUT_SELECT)
│     └─ 若任一方分數 == 5 ──► [MATCH_END]
│
▼
[MATCH_END] (6 秒) ── 顯示 VICTORY / DEFEAT、MVP、擊殺/傷害統計、Keys 與 XP 獎勵、連勝更新
  │
  ▼
[LOBBY] ── 傳送回大廳並清理地圖暫存物件（牆壁、煙霧、火焰、C4）
```

### 1.4 經濟、獎勵與連勝系統 (Economy & Progression)
- **核心貨幣 — Keys (鑰匙)**：
  - 初始贈送：`30 Keys`（讓新玩家打一兩場或開局就能立即體驗買槍）。
  - 對決勝利：`+5 Keys`；對決落敗（完整打完）：`+2 Keys`。
  - 每日任務 (Daily Tasks)：例如「造成 500 傷害 (+10 Keys)」、「完成 3 次擊殺 (+10 Keys)」、「贏得 1 場對決 (+15 Keys)」。
  - 升級獎勵：每升 1 級獲得 `+5 Keys`。
- **經驗值 (XP) 與等級**：
  - 每次擊殺：`+25 XP`（爆頭額外 `+10 XP`）。
  - 贏得單回合：`+30 XP`。
  - 贏得整場對決：`+120 XP`（落敗 `+40 XP`）。
  - 升級公式：`RequiredXP(level) = 100 + (level - 1) * 50`。
- **連勝紀錄 (Win Streak)**：
  - 連續贏得標準對決累積 `WinStreak`（落敗歸零）。
  - 角色頭頂顯示連勝徽章（例如 `🔥 5`），連勝達 3/5/10 或高連勝被終結時，全服公告橫幅通知。
- **資料持久化**：使用 `DataStoreService`（在 Studio 無 API 存取權時自動 fallback 為記憶體存檔，不報錯）。

---

## 2. 完整武器系統規格 (Loadout: 4 欄位 × 24 把經典武器)

- **預設免費配置 (Default Loadout, 0 Keys)**：`Assault Rifle` + `Handgun` + `Fists` + `Grenade`。
- **欄位對應快捷鍵**：`1` Primary、`2` Secondary、`3` Melee、`4` Utility；另支援 `F` 快速近戰 (Quick Melee)、`G` 快速道具 (Quick Utility)、`R` 換彈、`RMB` 瞄準(ADS)或武器專屬技能。
- **傷害衰減公式**：距離 $d \le R_{\text{start}}$ 取滿傷；$d \ge R_{\text{end}}$ 取末段傷；中間線性插值。爆頭傷害為對應距離的 `CritDmg`（或依倍率計算）。

### 2.1 Primary（主武器 — 7 把）

| ID | 名稱 | 解鎖(Keys) | 類型 | 身體傷害 (衰減) | 爆頭傷害 (倍率) | 射速/冷卻 | 彈匣/備彈 | 換彈(s) | 散射 (腰射/ADS) | 移速修正 | 特殊機制 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `AssaultRifle` | Assault Rifle | 0 (預設) | 全自動 Hitscan | 12 → 6 (50–150s) | 15 (1.25×) | 0.10s (600 RPM) | 20 / 100 | 1.56s | 1.0° / 0.0° | -10% | 全能步槍，開鏡極準、後座力可控 |
| `BurstRifle` | Burst Rifle | 25 | 3連發 Hitscan | 20 → 10 (60–200s) | 25 (1.25×) | 0.08s連發 / 0.60s間隔 | 12 / 60 | 1.60s | 2.0° / 0.2° | -10% | 單次點射爆發高達 60~75 傷害 |
| `Sniper` | Sniper | 75 | 半自動 Hitscan | 50 (無衰減) | **150 (3.0×)** | 1.50s (40 RPM) | 4 / 12 | 1.80s (空2.13s) | 15.0° / 0.0° | -20% | RMB 開高倍狙擊鏡 (FOV 25)，爆頭一擊必殺 |
| `Shotgun` | Shotgun | 20 | 半自動 10彈丸 | 8×10 → 4.5×10 (10–40s) | 12×10 (1.5×) | 0.70s (85 RPM) | 7 / 35 | 分段 0.45s/發 | 6.5° / 4.9° | 0% | 固定圓環散射 10 彈丸，換彈中可射擊中斷 |
| `Bow` | Bow | 15 | 蓄力投射物 | 30 ~ 60 (蓄力1.8s) | 60 ~ 120 (2.0×) | 0.25s | 1 / 30 | 0.19s | 0.0° | +5% | **被動：裝備時獲得 +1 次二段跳**；拋物線箭矢 |
| `PaintballGun` | Paintball Gun | 475 | 全自動投射物 | 22 → 10 (50–150s) | 22 (1.0×) | 0.15s (400 RPM) | 16 / 48 | 2.40s | 0.0° | -10% | 命中敵人螢幕噴濺彩色油漆干擾視線；RMB 投擲油漆彈 |
| `Minigun` | Minigun | 450 | 全自動 Hitscan | 8 → 5 (50–150s) | 10 (1.25×) | 0.05s (1200 RPM) | 300 / 0 | 無需換彈 | 2.0° / 1.0° | -25% (開火-50%) | 需 0.80s 預熱旋轉 (RMB 可預轉)，火力壓制 |

### 2.2 Secondary（副武器 — 5 把）

| ID | 名稱 | 解鎖(Keys) | 類型 | 身體傷害 (衰減) | 爆頭傷害 | 射速/冷卻 | 彈匣/備彈 | 換彈(s) | 散射 | 移速修正 | 特殊機制 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `Handgun` | Handgun | 0 (預設) | 半自動 Hitscan | 12 → 6 (50–100s) | 15 (1.25×) | 0.13s | 13 / 91 | 1.06s | 0.5° | 0% | 極速切槍 (0.20s)，補刀神器 |
| `Revolver` | Revolver | 15 | 半自動 Hitscan | 30 → 15 (75–150s) | 40 (1.33×) | 0.40s | 6 / 36 | 1.80s (空1.16s) | 0.5° | -5% | **RMB 速射 (Fan the Hammer)**：0.15s/發傾瀉剩餘子彈 (散射 4.5°) |
| `Uzi` | Uzi | 15 | 全自動 Hitscan | 8 → 4 (50–100s) | 10 (1.25×) | 0.07s (857 RPM) | 27 / 108 | 1.50s | 1.0° | 0% | 近距離極高射速衝鋒手槍 |
| `FlareGun` | Flare Gun | 20 | 燃燒投射物 | 直擊20 + 火池25/s | 30 | 0.25s | 1 / 2 | 0.77s | 0.5° | +10% | 落地產生半徑 10 studs 火焰區 (4秒) 並附帶餘燼燃燒 |
| `Daggers` | Daggers | 25 | 2連投擲飛刀 | 20×2 (無衰減) | 40×2 (2.0×) | 0.10s連發 / 0.60s | 2 / 60 | 0.15s | 0.0° | +10% | **被動：裝備時獲得 +1 次二段跳**；高速雙飛刀 |

### 2.3 Melee（近戰武器 — 5 把）

| ID | 名稱 | 解鎖(Keys) | 傷害 | 攻擊間隔 | 攻擊距離 | 移速修正 | 專屬能力 (RMB / 被動) |
|---|---|---|---|---|---|---|---|
| `Fists` | Fists | 0 (預設) | 30 | 0.35s | 7 studs | +5% | **被動：裝備時獲得 +1 次二段跳 (Double Jump)** |
| `Scythe` | Scythe | 40 | 45 | 0.70s | 9 studs | 0% | **RMB — Scythe Dash (鐮刀衝刺)**：朝視角/移動方向高速突進 (`65 studs/s`，持續 `0.28s`，可向空中衝刺)，冷卻 `4.0s` |
| `Katana` | Katana | 45 | 45 | 0.70s | 8.5 studs | 0% | **RMB — Deflect (子彈格擋反彈)**：進入 `1.0s` 格擋姿態，將命中的 Hitscan/投射物子彈原傷害反彈給開槍者（火焰與爆炸無法格擋），冷卻 `4.0s` |
| `Chainsaw` | Chainsaw | 40 | 35 (揮砍) | 0.60s | 7.5 studs | -10% | **RMB 按住 — 鏈鋸衝鋒**：移速 `+85%`，接觸敵人造成 `180 DPS` 持續傷害，消耗 150 燃料（放開自動恢復） |
| `Trowel` | Trowel | 200 | 35 | 0.60s | 7.5 studs | +10% | **RMB — 築牆 (Build Wall)**：於前方生成可破壞磚牆 (`10×8×1.5 studs`, `150 HP`, 存在 `30s`, 最多同時 3 面)，冷卻 `4.0s` |

### 2.4 Utility（戰術道具 — 7 種）

| ID | 名稱 | 解鎖(Keys) | 數量/冷卻 | 效果與數值 |
|---|---|---|---|---|
| `Grenade` | Grenade | 0 (預設) | 冷卻 30s | 可長按烹煮 (`2.0s` 引信)，中心爆炸傷害 `75`（半徑 `14 studs` 衰減），附帶強力擊退（支援手榴彈跳） |
| `Flashbang` | Flashbang | 10 | 2 發/回合 | `1.5s` 引爆，使 `30 studs` 內面向爆點的敵人全螢幕致盲白光（持續 `3.5s` 漸退）與耳鳴音效 |
| `SmokeGrenade` | Smoke Grenade | 10 | 2 發/回合 | 落地生成半徑 `16 studs` 濃密煙霧球（持續 `15s`），遮蔽視線並立即撲滅範圍內火焰 |
| `Molotov` | Molotov | 15 | 冷卻 30s | 撞擊立即碎裂，生成半徑 `12 studs` 燃燒火池（持續 `7s`，`30 DPS` + 離開後餘燼傷害），穿透 Katana 格擋 |
| `Medkit` | Medkit | 300 | 1 次/回合 (冷卻90s) | **LMB 完整治療**：引導 `4.5s` 回復 `+70 HP`（受傷或切槍中斷）；**RMB / Quick Utility 快速治療**：`0.6s` 立即回復 `+25 HP` |
| `Satchel` | Satchel | 35 | 3 發/回合 | **LMB** 投擲黏性炸藥（附著牆壁/地面），**RMB** 遠端引爆；傷害 `25`（附牆暴擊 `50`），**150% 超強擊退（Satchel Jump 核心移動技）** |
| `WarHorn` | War Horn | 30 | 冷卻 45s | 吹響號角，賦予自身與周圍隊友 **`+25%` 移動速度**，持續 `6.0s`（附帶速度線特效與號角音效） |

---

## 3. 極致流暢的移動系統 (Movement Mechanics)

RIVALS 最大的特色是極度絲滑的「滑鏟 → 滑鏟跳 → 空中微調 → 武器位移」連鎖動量系統。所有移動邏輯均於 **Client 端即時物理演算**（零延遲手感），Server 端做合理上限校驗。

### 3.1 基礎參數
- **基礎移速 (BaseWalkSpeed)**：`20 studs/s`（乘以當前武器 `MoveSpeedMod` 及 `WarHorn` 加成）。
- **跳躍高度 (JumpHeight)**：`8.5 studs`（搭配 `Workspace.Gravity = 196.2`）。
- **視野 (FOV)**：預設 `80°`，滑鏟/衝刺/WarHorn 時平滑插值至 `92°`；Sniper 開鏡時平滑切換至 `25°`，一般步槍 ADS 切換至 `65°`。

### 3.2 蹲下與滑鏟 (Crouch & Slide)
- **按鍵**：`LeftControl` 或 `C`。
- **蹲下 (Crouch)**：
  - 靜止或低速（水平速度 `< 15 studs/s`）時按下進入蹲下狀態：移速降至 `11 studs/s`，相機高度平滑下降 `-1.5 studs`。
- **滑鏟 (Slide)**：
  - **觸發條件**：於地面奔跑且水平速度 `>= 15 studs/s` 且不在滑鏟冷卻 (`0.85s`) 內按下蹲鍵。
  - **速度曲線**：
    - 瞬間給予朝向移動方向的水平爆發速度 `44 studs/s`（透過 `LinearVelocity` 或直接驅動 `AssemblyLinearVelocity`）。
    - 持續時間 `0.65s`，期間速度線性/指數衰減至 `16 studs/s`；若處於下坡（Raycast 偵測地面法線），衰減減半並可加速至 `52 studs/s`；若滑上斜坡 (**Ramp Boost**)，保留垂直分量產生彈射。
  - **鏡頭回饋**：相機高度平滑降至 `-1.8 studs`，鏡頭依左右橫移微幅傾斜（Roll `±4°`），FOV 增加 `+10°`。

### 3.3 滑鏟跳與動量保留 (Slide Jump / Bunny Hop)
- 在滑鏟期間按下 `Space` 跳躍：
  - 立即中斷滑鏟，恢復站立高度，給予標準垂直跳躍速度。
  - **保留 90% 當前水平速度**（約 `36~40 studs/s`）進入空中！
  - 在空中期間，預設 Roblox `Humanoid` 會強制把水平速度拉回 `WalkSpeed`，因此必須在 `RenderStepped` / `Heartbeat` 中使用自訂空中速度維持與 **Air Strafing（空中微調）**，讓玩家能用 `A/D` + 滑鼠轉向平順調整落點而不掉速。
  - 落地瞬間再次按下蹲鍵可無縫銜接下一次滑鏟。

### 3.4 二段跳與武器位移
- **二段跳 (Double Jump)**：
  - 當玩家手持具有 `DoubleJumps = 1` 屬性的武器（`Fists`、`Bow`、`Daggers`）且處於空中時，再次按下 `Space` 觸發二段跳（重置垂直速度向上並給予小幅水平加速，生成腳底氣流環特效）。落地後重置次數。
- **武器主動位移**：
  - `Scythe` RMB：瞬間朝攝影機方向給予 `65 studs/s` 衝刺向量（持續 `0.28s`，重力暫減）。
  - `Grenade` / `Satchel` 爆炸：對範圍內自己施加遠離爆心的擊退速度（Satchel 擊退係數 1.5×，可輕鬆炸上高台）。

---

## 4. 經典競技場地圖設計 (Arena Maps — 程式化 Part 座標藍圖)

所有地圖皆採用 **完全中心對稱設計**（確保 1v1~5v5 絕對公平），放置於 `Workspace.Maps` 下不同世界座標偏移，方便同服多場對決或快速切換。

### 4.0 大廳 (Lobby) — 中心 `(0, 0, 0)`
- **地板**：`160 × 2 × 160` studs（深灰光滑石材 + 霓虹青/橘裝飾線條）。
- **對決板走廊 (Duel Hallway)**：`Z = -40` 至 `Z = +40`，共 6 組對稱踏板（`1v1 #1`, `1v1 #2`, `2v2`, `3v3`, `5v5`, `1v1 VS BOT`），Team A 踏板於 `X = -14`，Team B 踏板於 `X = +14`，每塊踏板 `8 × 0.5 × 8` studs。
- **靶場 (Shooting Range)**：位於 `X = 0, Z = -65`，寬 `60` studs，配置 3 個紅衣 `150 HP` 靶子（擊殺後 3 秒重生）與 2 個紫衣無限血量 DPS 測試假人，入口處放置武器切換終端機。
- **外觀與光照**：明亮競技場風格（`ClockTime = 14`，乾淨藍天與輕微 `BloomEffect`）。

### 4.1 地圖一：Arena（經典競技場）— 中心 `(0, 50, 500)`
> RIVALS 選用率第一的招牌地圖：緊湊對稱、雙側斜坡通往二樓、中央高台與掩體箱，極度適合滑鏟跳與狙擊/步槍對槍。

- **尺寸**：`140 (X) × 110 (Z)`，外圍 `28` studs 高科技深灰圍牆 + 發光能量飾條。
- **出生點**：
  - Team A：`(-58, 53, 500)`（含左右寬掩體牆保護，防止開局直視秒殺）
  - Team B：`(+58, 53, 500)`
- **關鍵建築結構（以中心 `(0, 50, 500)` 為相對原點 `(0,0,0)`）**：
  - **中央高台 (Center Platform)**：`28 × 6 × 28` 位於 `(0, 3, 0)`，四面皆有 `12 × 6 × 14` 斜坡 (`WedgePart`) 供滑鏟上衝 (Ramp Boost)。高台頂部對角放置兩塊半身高掩體 (`6 × 4.5 × 2`)。
  - **南北雙側二樓走道 (Side Catwalks)**：位於 `Z = ±42`，高 `Y = 12`，寬 `14`、長 `76`，兩端各有斜坡連接至雙方出生區側翼。
  - **側翼掩體箱 (Cover Crates)**：位於 `(±26, 3.5, ±22)` 的 `7 × 7 × 7` 戰術方箱，可供跳躍借力或卡頭位對槍。

### 4.2 地圖二：Construction（高空工地）— 中心 `(500, 120, 500)`
> 高難度垂直立體地圖：鋼骨鷹架、木板獨木橋、高空墜落深淵（Y < 90 即出界死亡），考驗移動技巧與高度掌控。

- **尺寸**：`150 (X) × 120 (Z)`，懸空於 `Y = 120`，下方 `Y = 85` 設為 `KillZone`。
- **出生點**：Team A `(-62, 123, 500)`、Team B `(+62, 123, 500)`，兩側為混凝土施工平台 (`26 × 3 × 56`)。
- **關鍵結構（相對中心）**：
  - **三條平行通道**：
    - 中央主橋：`96 × 2 × 16` 混凝土板，中間設有 2 個寬 `8 studs` 的斷裂缺口（需跳躍或滑鏟跳越過），搭配中央混凝土護欄掩體。
    - 南北木板便道 (`Z = ±36`)：黃色鋼樑 (`I-Beam`) 上鋪設間斷木板，提供側翼偷襲與高風險快速通道。
  - **中央雙層鷹架塔 (Center Scaffolding)**：`24 × 16 × 24` 位於 `(0, 0, 0)`，內建雙向斜坡通往頂層狙擊平台 (`Y = +16`)。

### 4.3 地圖三：Docks（貨櫃碼頭）— 中心 `(-500, 50, 500)`
> 經典多路線戰術地圖：色彩鮮明的紅/藍/黃/綠貨櫃、近戰巷道、可攀爬貨櫃頂與中央天橋，支援 1v1 到 5v5。

- **尺寸**：`170 (X) × 120 (Z)`，碼頭水泥地坪，周圍為水面裝飾。
- **出生點**：Team A `(-74, 53, 500)`、Team B `(+74, 53, 500)`。
- **關鍵結構（相對中心）**：
  - **貨櫃迷宮**：6 座大型貨櫃 (`22 × 10 × 10`，紅/藍/黃/綠交錯擺放於 `(±34, 5, ±24)` 與 `(0, 5, ±34)`)，形成三條主要交火巷道。
  - **可攀爬斜坡與木箱**：部分貨櫃旁配置斜坡與 `5×5×5` 木箱，玩家可透過滑鏟跳或二段跳登上貨櫃頂端搶佔制高點。
  - **中央碼頭天橋**：連接南北貨櫃頂的高架鐵橋 (`12 × 1.5 × 54` 於 `Y = +11`)，下方為中路近距離交火區。

---

## 5. UI / HUD 與視覺回饋系統

全部 UI 採用現代競技 FPS 風格（深色半透明底 `BackgroundColor3 = (15, 18, 25)`、圓角 `UICorner`、青色 `#00E5FF` / 橘紅 `#FF4757` / 金黃 `#FFD32A` 重點色，搭配 `UIStroke` 邊框），**全部以純程式碼動態建構**（不依賴外部圖片 Asset ID，保證 100% 正常顯示）。

1. **動態準星 (Dynamic Crosshair)**：
   - 螢幕正中央 4 條準星線 + 中心點，間距隨移動速度、跳躍、射擊後座力與當前武器 `Spread` 即時擴張與回彈。
   - Sniper 開鏡時隱藏一般準星，顯示全螢幕黑色瞄準鏡遮罩 + 精密十字刻度線。
2. **命中標記 (Hitmarker) 與飄浮傷害數字 (Damage Numbers)**：
   - 命中瞬間在準星處顯示 X 形 Hitmarker 並播放清脆音效：
     - **普通命中**：白色 (`#FFFFFF`)
     - **爆頭/暴擊**：金黃色 (`#FFD32A`)，尺寸放大 1.3×
     - **擊殺最後一擊**：鮮紅色 (`#FF3838`)，尺寸放大 1.5×
   - 敵人受擊位置生成飄浮傷害數字（`BillboardGui` 或螢幕投影 `TextLabel`），向上彈跳並於 `0.7s` 淡出（爆頭附帶 `CRIT!` 或黃色粗體）。
3. **頂部比數板 (Top Scoreboard)**：
   - `[藍隊分數 0..5]` — `[回合狀態 / 倒數 1:30]` — `[紅隊分數 0..5]`
   - 下方顯示雙方存活玩家圓點指示器。
4. **擊殺通知 (Kill Feed — 右上角)**：
   - 顯示 `[擊殺者] [武器名稱] [🎯爆頭標記] [被擊殺者]`，最多同時 5 條，5 秒後滑出淡出。
5. **血條與狀態 (左下角)**：
   - 顯示 `150 / 150 HP` 雙層進度條（包含受擊後的白色延遲扣血拖尾效果）與當前連勝/增益圖示（WarHorn 加速、燃燒中）。
6. **彈藥與技能冷卻 (右下角)**：
   - 超大字體顯示 `當前彈匣 / 備彈`（換彈時顯示進度條），上方顯示當前武器專屬技能冷卻條（如 `DEFLECT [RMB]`、`DASH [RMB]`、`GRENADE [G]`）。
7. **底部武器欄 (Hotbar 1–4)**：
   - 4 個卡片欄位顯示 `[1] Primary`、`[2] Secondary`、`[3] Melee`、`[4] Utility`，選中欄位高亮上移並發光。
8. **裝備選擇 / 商店介面 (Loadout & Shop UI)**：
   - 大廳隨時按 `B` 或點擊「WEAPONS」開啟；每回合 `LOADOUT_SELECT` 階段自動彈出（附 10 秒倒數與 `LOCK IN` 按鈕）。
   - 分頁切換 4 大類武器，點擊武器卡片顯示數值條（Damage / Fire Rate / Mobility / Special）、解鎖按鈕（顯示 `🗝️ Keys` 價格）與裝備按鈕。
9. **結算畫面 (Round Banner & Match Summary)**：
   - 回合結束：全寬動態橫幅 `ROUND WON` (青色) / `ROUND LOST` (紅色)。
   - 整場結束：結算視窗顯示 `VICTORY` / `DEFEAT`、最終比數、MVP 玩家、個人擊殺/死亡/傷害、`+Keys`、`+XP` 與連勝數，附帶「返回大廳」倒數。

---

## 6. Roblox 專案架構與 `.rbxlx` 打包規格

### 6.1 Rojo 標準目錄結構 (`/home/antigravity/CS/`)
```text
/home/antigravity/CS/
├── DESIGN_SPEC.md                  # 本設計規格書
├── README.md                       # 啟動與遊玩指南（Rojo + Roblox Studio 雙方式）
├── default.project.json            # Rojo 7+ 專案配置
├── build_rbxlx.py                  # Python 一鍵打包腳本 → 生成 RIVALS.rbxlx
├── RIVALS.rbxlx                    # 生成的可直接雙擊開啟之 Roblox Studio 地圖檔
└── src/
    ├── shared/                     # 對應 ReplicatedStorage.Shared
    │   ├── Config.luau             # 全域常數 (MaxHP=150, FT5=5, 移動參數, 經濟數值)
    │   ├── WeaponsData.luau        # 24 把武器完整數值與能力表
    │   ├── MapsData.luau           # 3 張競技場地圖 + Lobby 的幾何藍圖資料
    │   └── Remotes.luau            # 統一 RemoteEvent / RemoteFunction 名稱定義
    ├── server/                     # 對應 ServerScriptService.Server
    │   ├── Main.server.luau        # 伺服器入口：建立 Remotes、地圖、Lobby、啟動各 Service
    │   ├── MapBuilder.luau         # 依據 MapsData 程式化生成 Lobby + 3 張對稱地圖與靶場
    │   ├── PlayerDataService.luau  # Keys、XP、Level、WinStreak、已解鎖武器、每日任務與商店購買
    │   ├── MatchManager.luau       # Duel Pads 偵測、配對倒數、選圖、FT5 回合狀態機、結算
    │   ├── CombatServer.luau       # 射擊/近戰/投射物/道具驗證、爆頭判定、Katana 反彈、傷害與擊殺
    │   └── BotController.luau      # 1v1 VS BOT AI 對手 + 靶場假人控制（確保單人即可完整遊玩）
    └── client/                     # 對應 StarterPlayer.StarterPlayerScripts.Client
        ├── Main.client.luau        # 客戶端入口：初始化相機、輸入、移動、武器、HUD
        ├── MovementController.luau # 滑鏟、滑鏟跳、動量保留、空中微調、二段跳、Scythe Dash
        ├── WeaponController.luau   # 第一人稱 ViewModel、射擊/連發/蓄力/開鏡/換彈、投射物視覺與特效
        ├── HUDController.luau      # 動態準星、Hitmarker、傷害數字、比數板、擊殺通知、血量/彈藥/快捷欄
        └── MenuController.luau     # 武器商店、回合前 Loadout 選擇、選圖投票、結算畫面與連勝公告
```

### 6.2 RemoteEvent / RemoteFunction 通訊協定 (`ReplicatedStorage.Remotes`)
- **Client → Server**：
  - `FireWeapon` (`weaponId, origin, direction, chargeRatio?`)
  - `ReloadWeapon` (`weaponId`)
  - `EquipWeapon` (`slotIndex`)
  - `UseAbility` (`weaponId, origin, direction`) — 觸發 Katana Deflect、Scythe Dash、Trowel Build、Medkit Heal、WarHorn、Satchel Detonate、Throw Utility 等
  - `VoteMap` (`mapId`)
  - `SelectLoadout` (`loadoutTable`) — `{Primary=..., Secondary=..., Melee=..., Utility=...}`
  - `LockLoadout` ()
  - `BuyWeapon` (`weaponId`) — `RemoteFunction` 回傳 `{success, message, data}`
  - `RequestData` () — `RemoteFunction` 取得玩家存檔與排行榜
- **Server → Client**：
  - `SyncPlayerData` (`playerData`)
  - `MatchStateChanged` (`state, payload`) — 同步選圖、選槍倒數、回合開始/結束、比數、結算資料
  - `HitConfirm` (`damage, isHeadshot, isKill, hitPosition, victimName`)
  - `KillFeedEvent` (`killerName, victimName, weaponName, isHeadshot`)
  - `WeaponEffect` (`shooterId, weaponId, origin, hitPos, effectType, extra`) — 同步彈道雷射、爆炸、煙霧、火焰、油漆噴濺、致盲閃光
  - `Announcement` (`text, color`) — 連勝公告、系統提示

### 6.3 Python `.rbxlx` 一鍵打包腳本規格 (`build_rbxlx.py`)
- 使用 Python 標準函式庫（`xml.etree.ElementTree` / 手動精確 XML 模板與 CDATA 包裝），無需任何第三方依賴。
- 自動掃描 `src/shared`、`src/server`、`src/client` 下所有 `.luau` 檔案：
  - `*.server.luau` → `<Item class="Script">`
  - `*.client.luau` → `<Item class="LocalScript">`
  - 其餘 `*.luau` → `<Item class="ModuleScript">`
- 生成標準 Roblox XML Place 結構：
  - `Workspace`（含 `Camera`、`Terrain`、`SpawnLocation`、正確 `Gravity = 196.2`）
  - `Lighting`（明亮競技場光照參數 + `BloomEffect`）
  - `ReplicatedStorage`（含 `Shared` 資料夾與所有 Shared ModuleScripts）
  - `ServerScriptService`（含 `Server` 資料夾與所有 Server Scripts/Modules）
  - `StarterPlayer` → `StarterPlayerScripts`（含 `Client` 資料夾與所有 Client LocalScripts/Modules）
  - `StarterGui`、`SoundService`
- 執行 `python3 build_rbxlx.py` 後輸出 `/home/antigravity/CS/RIVALS.rbxlx`，並進行 XML 合法性驗證。
