--!strict
-- Manages Duel Pads, 3s Matchmaking Countdown, Map Voting, FT5 Round State Machine, KillZone & Rewards

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapsData = require(Shared:WaitForChild("MapsData"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MatchManager = {}

type MatchDeps = {
	MapBuilder: any,
	PlayerDataService: any,
	CombatServer: any,
	BotController: any,
}

type PlayerMatchStats = {
	Kills: number,
	Deaths: number,
	Damage: number,
}

type MatchInstance = {
	Id: string,
	ModeLabel: string,
	IsBotMatch: boolean,
	TeamA: { Player },
	TeamB: { Player },
	ScoreA: number,
	ScoreB: number,
	Round: number,
	State: string,
	MapId: string,
	MapVotes: { [number]: string },
	LockedLoadout: { [number]: boolean },
	Stats: { [number]: PlayerMatchStats },
	AliveA: { [string]: boolean },
	AliveB: { [string]: boolean },
	Finished: boolean,
}

local deps: MatchDeps
local activeMatches: { [string]: MatchInstance } = {}
local playerToMatch: { [number]: MatchInstance } = {}
local padCountdowns: { [string]: number } = {}
local matchCounter = 0

local function getAllParticipants(match: MatchInstance): { Player }
	local list: { Player } = {}
	for _, p in ipairs(match.TeamA) do
		if p.Parent == Players then table.insert(list, p) end
	end
	for _, p in ipairs(match.TeamB) do
		if p.Parent == Players then table.insert(list, p) end
	end
	return list
end

local function broadcastMatchState(match: MatchInstance, state: string, payload: { [string]: any })
	match.State = state
	local ev = Remotes.GetEvent("MatchStateChanged")
	payload.ScoreA = match.ScoreA
	payload.ScoreB = match.ScoreB
	payload.Round = match.Round
	payload.MapId = match.MapId

	-- Include alive counts
	local aliveA = 0
	for _, v in pairs(match.AliveA) do if v then aliveA += 1 end end
	local aliveB = 0
	for _, v in pairs(match.AliveB) do if v then aliveB += 1 end end
	payload.AliveA = aliveA
	payload.AliveB = aliveB
	payload.TotalA = #match.TeamA
	payload.TotalB = if match.IsBotMatch then 1 else #match.TeamB

	for _, p in ipairs(getAllParticipants(match)) do
		payload.MyTeam = p:GetAttribute("Team")
		ev:FireClient(p, state, payload)
	end
end

local function setPlayerMovementFrozen(player: Player, frozen: boolean)
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		root.Anchored = frozen
	end
end

local function resetAndTeleportPlayer(player: Player, cf: CFrame)
	if player.Parent ~= Players then return end
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not char or not char:FindFirstChild("HumanoidRootPart") or not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
		player:LoadCharacter()
		char = player.Character or player.CharacterAdded:Wait()
		if not char then return end
		hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		char:WaitForChild("HumanoidRootPart", 5)
	end
	if not char then return end
	hum = hum or char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum then
		hum.MaxHealth = Config.MaxHealth
		hum.Health = Config.MaxHealth
	end
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		char:PivotTo(cf)
	end
	if deps.CombatServer then
		deps.CombatServer.ResetPlayerCooldowns(player)
	end
end

local function returnPlayerToLobby(player: Player)
	player:SetAttribute("InMatch", false)
	player:SetAttribute("Team", nil)
	player:SetAttribute("MatchId", nil)
	player:SetAttribute("CanSelectLoadout", false)
	playerToMatch[player.UserId] = nil
	setPlayerMovementFrozen(player, false)

	local offset = Vector3.new(math.random(-10, 10), 0, math.random(-5, 5))
	resetAndTeleportPlayer(player, CFrame.new(MapsData.LobbySpawn + offset))

	Remotes.GetEvent("MatchStateChanged"):FireClient(player, "LOBBY", {})
end

local function checkAliveCounts(match: MatchInstance): (number, number, number, number)
	local aliveA, hpA = 0, 0
	for _, p in ipairs(match.TeamA) do
		local char = p.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if p.Parent == Players and hum and hum.Health > 0 and match.AliveA[tostring(p.UserId)] then
			aliveA += 1
			hpA += hum.Health
		else
			match.AliveA[tostring(p.UserId)] = false
		end
	end

	local aliveB, hpB = 0, 0
	if match.IsBotMatch then
		local botModel = deps.BotController.GetMatchBot(match.Id)
		local hum = if botModel then botModel:FindFirstChildOfClass("Humanoid") else nil
		if hum and hum.Health > 0 and match.AliveB["BOT"] then
			aliveB = 1
			hpB = hum.Health
		else
			match.AliveB["BOT"] = false
		end
	else
		for _, p in ipairs(match.TeamB) do
			local char = p.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if p.Parent == Players and hum and hum.Health > 0 and match.AliveB[tostring(p.UserId)] then
				aliveB += 1
				hpB += hum.Health
			else
				match.AliveB[tostring(p.UserId)] = false
			end
		end
	end

	return aliveA, aliveB, hpA, hpB
end

local function getConnectedTeamCount(team: { Player }): number
	local count = 0
	for _, p in ipairs(team) do
		if p.Parent == Players then
			count += 1
		end
	end
	return count
end

local function checkForfeit(match: MatchInstance): string?
	local connA = getConnectedTeamCount(match.TeamA)
	local connB = if match.IsBotMatch then 1 else getConnectedTeamCount(match.TeamB)
	if connA == 0 and connB == 0 then
		return "NONE"
	elseif connA == 0 then
		return "B"
	elseif connB == 0 then
		return "A"
	end
	return nil
end

local function runMatchLoop(match: MatchInstance)
	-- 1. MAP VOTE (8s)
	broadcastMatchState(match, "MAP_VOTE", {
		Duration = Config.MapVoteDuration,
		Maps = MapsData.MapOrder,
	})

	local voteEnd = os.clock() + Config.MapVoteDuration
	while os.clock() < voteEnd and not match.Finished do
		if checkForfeit(match) ~= nil then
			match.Finished = true
			break
		end
		-- End early if everyone voted
		local totalVoters = #getAllParticipants(match)
		local voteCount = 0
		for _ in pairs(match.MapVotes) do voteCount += 1 end
		if totalVoters > 0 and voteCount >= totalVoters then
			break
		end
		task.wait(0.25)
	end

	-- Tally map votes
	local tally: { [string]: number } = {}
	for _, mId in ipairs(MapsData.MapOrder) do tally[mId] = 0 end
	for _, mId in pairs(match.MapVotes) do
		if tally[mId] ~= nil then tally[mId] += 1 end
	end
	local bestCount = -1
	local winners: { string } = {}
	for mId, cnt in pairs(tally) do
		if cnt > bestCount then
			bestCount = cnt
			winners = { mId }
		elseif cnt == bestCount then
			table.insert(winners, mId)
		end
	end
	match.MapId = winners[math.random(1, #winners)] or "Arena"
	local mapSpec = MapsData.Get(match.MapId) or MapsData.Maps.Arena

	-- 2. FT5 ROUND LOOP
	local forfeitWinner: string? = checkForfeit(match)
	while match.ScoreA < Config.RoundsToWin and match.ScoreB < Config.RoundsToWin and not match.Finished do
		forfeitWinner = checkForfeit(match)
		if forfeitWinner ~= nil then
			match.Finished = true
			break
		end

		match.Round += 1
		table.clear(match.LockedLoadout)
		deps.CombatServer.ClearMatchObjects(match.Id)

		-- LOADOUT SELECT (10s or all Locked In)
		for _, p in ipairs(getAllParticipants(match)) do
			p:SetAttribute("CanSelectLoadout", true)
		end
		broadcastMatchState(match, "LOADOUT_SELECT", {
			Duration = Config.LoadoutSelectDuration,
			MapName = mapSpec.Name,
		})

		local selEnd = os.clock() + Config.LoadoutSelectDuration
		while os.clock() < selEnd and not match.Finished do
			forfeitWinner = checkForfeit(match)
			if forfeitWinner ~= nil then
				match.Finished = true
				break
			end
			local participants = getAllParticipants(match)
			local locked = 0
			for _, p in ipairs(participants) do
				if match.LockedLoadout[p.UserId] then locked += 1 end
			end
			if #participants > 0 and locked >= #participants then
				break
			end
			task.wait(0.2)
		end

		for _, p in ipairs(getAllParticipants(match)) do
			p:SetAttribute("CanSelectLoadout", false)
		end

		if match.Finished then
			break
		end

		-- ROUND INTRO (2s): Teleport to spawns, reset 150 HP, freeze movement briefly
		table.clear(match.AliveA)
		table.clear(match.AliveB)

		for idx, p in ipairs(match.TeamA) do
			if p.Parent == Players then
				local rel = mapSpec.TeamASpawns[((idx - 1) % #mapSpec.TeamASpawns) + 1]
				local spawnPos = mapSpec.Origin + rel
				local lookTarget = mapSpec.Origin + Vector3.new(0, rel.Y, 0)
				resetAndTeleportPlayer(p, CFrame.lookAt(spawnPos, lookTarget))
				setPlayerMovementFrozen(p, true)
				match.AliveA[tostring(p.UserId)] = true
			end
		end

		if match.IsBotMatch then
			local relB = mapSpec.TeamBSpawns[1]
			local spawnPosB = mapSpec.Origin + relB
			local lookTargetB = mapSpec.Origin + Vector3.new(0, relB.Y, 0)
			local cfB = CFrame.lookAt(spawnPosB, lookTargetB)
			if match.Round == 1 then
				deps.BotController.SpawnMatchBot(match.Id, cfB, "B", function()
					return match.TeamA
				end, function()
					match.AliveB["BOT"] = false
				end)
			else
				deps.BotController.ResetMatchBot(match.Id, cfB)
			end
			deps.BotController.SetMatchBotActive(match.Id, false)
			match.AliveB["BOT"] = true
		else
			for idx, p in ipairs(match.TeamB) do
				if p.Parent == Players then
					local rel = mapSpec.TeamBSpawns[((idx - 1) % #mapSpec.TeamBSpawns) + 1]
					local spawnPos = mapSpec.Origin + rel
					local lookTarget = mapSpec.Origin + Vector3.new(0, rel.Y, 0)
					resetAndTeleportPlayer(p, CFrame.lookAt(spawnPos, lookTarget))
					setPlayerMovementFrozen(p, true)
					match.AliveB[tostring(p.UserId)] = true
				end
			end
		end

		broadcastMatchState(match, "ROUND_INTRO", {
			Duration = Config.RoundIntroDuration,
			MapName = mapSpec.Name,
		})
		task.wait(Config.RoundIntroDuration)

		-- ROUND ACTIVE (90s)
		for _, p in ipairs(getAllParticipants(match)) do
			setPlayerMovementFrozen(p, false)
		end
		if match.IsBotMatch then
			deps.BotController.SetMatchBotActive(match.Id, true)
		end

		broadcastMatchState(match, "ROUND_ACTIVE", {
			Duration = Config.RoundActiveDuration,
			MapName = mapSpec.Name,
		})

		local roundEndAt = os.clock() + Config.RoundActiveDuration
		local roundWinner: string? = nil

		while os.clock() < roundEndAt and not match.Finished do
			-- Check KillZone (falling off Construction / Arena) for players
			for _, p in ipairs(getAllParticipants(match)) do
				local char = p.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				if root and root:IsA("BasePart") and hum and hum.Health > 0 and root.Position.Y < mapSpec.KillZoneY then
					hum.Health = 0
					if match.Stats[p.UserId] then
						match.Stats[p.UserId].Deaths += 1
					end
					match.AliveA[tostring(p.UserId)] = false
					match.AliveB[tostring(p.UserId)] = false
					Remotes.GetEvent("KillFeedEvent"):FireAllClients("墜落出界", p.DisplayName, "KillZone", false)
				end
			end

			-- Check KillZone for Match Bot
			if match.IsBotMatch then
				local botModel = deps.BotController.GetMatchBot(match.Id)
				local bRoot = if botModel then botModel:FindFirstChild("HumanoidRootPart") else nil
				local bHum = if botModel then botModel:FindFirstChildOfClass("Humanoid") else nil
				if bRoot and bRoot:IsA("BasePart") and bHum and bHum.Health > 0 and bRoot.Position.Y < mapSpec.KillZoneY then
					bHum.Health = 0
					match.AliveB["BOT"] = false
					Remotes.GetEvent("KillFeedEvent"):FireAllClients("墜落出界", "RIVALS BOT", "KillZone", false)
				end
			end

			local aliveA, aliveB = checkAliveCounts(match)
			if aliveA == 0 and aliveB == 0 then
				roundWinner = "DRAW"
				break
			elseif aliveA == 0 then
				roundWinner = "B"
				break
			elseif aliveB == 0 then
				roundWinner = "A"
				break
			end

			task.wait(0.15)
		end

		if match.IsBotMatch then
			deps.BotController.SetMatchBotActive(match.Id, false)
		end

		-- Time expired tiebreaker
		if not roundWinner then
			local aliveA, aliveB, hpA, hpB = checkAliveCounts(match)
			if aliveA > aliveB then
				roundWinner = "A"
			elseif aliveB > aliveA then
				roundWinner = "B"
			elseif hpA > hpB then
				roundWinner = "A"
			elseif hpB > hpA then
				roundWinner = "B"
			else
				roundWinner = "DRAW"
			end
		end

		-- Update Score & Award Round Win XP
		if roundWinner == "A" then
			match.ScoreA += 1
			for _, p in ipairs(match.TeamA) do
				if p.Parent == Players then
					deps.PlayerDataService.AddXP(p, Config.Economy.RoundWinXP)
				end
			end
		elseif roundWinner == "B" then
			match.ScoreB += 1
			for _, p in ipairs(match.TeamB) do
				if p.Parent == Players then
					deps.PlayerDataService.AddXP(p, Config.Economy.RoundWinXP)
				end
			end
		end

		-- ROUND END (3s)
		broadcastMatchState(match, "ROUND_END", {
			Duration = Config.RoundEndDuration,
			WinnerTeam = roundWinner,
		})
		task.wait(Config.RoundEndDuration)
	end

	-- 3. MATCH END (6s) — skip wait if everyone already disconnected
	local remainingPlayers = getAllParticipants(match)
	if #remainingPlayers > 0 then
		local winningTeam: string
		if forfeitWinner == "A" or forfeitWinner == "B" then
			winningTeam = forfeitWinner
		else
			winningTeam = if match.ScoreA >= match.ScoreB then "A" else "B"
		end

		-- Determine MVP and Streak Breaker (top player on winning team, or RIVALS BOT)
		local mvpName = "None"
		local bestScore = -1
		local breakerName = if match.IsBotMatch and winningTeam == "B" then "RIVALS BOT" else "對手"
		local bestWinnerScore = -1
		for _, p in ipairs(remainingPlayers) do
			local st = match.Stats[p.UserId]
			if st then
				local sc = st.Kills * 100 + st.Damage
				if sc > bestScore then
					bestScore = sc
					mvpName = p.DisplayName
				end
				if p:GetAttribute("Team") == winningTeam and sc > bestWinnerScore then
					bestWinnerScore = sc
					breakerName = p.DisplayName
				end
			end
		end

		-- Award Keys, XP, WinStreak
		for _, p in ipairs(remainingPlayers) do
			local pTeam = p:GetAttribute("Team")
			local won = (pTeam == winningTeam)
			local keysGain = if won then Config.Economy.MatchWinKeys else Config.Economy.MatchLossKeys
			local xpGain = if won then Config.Economy.MatchWinXP else Config.Economy.MatchLossXP

			deps.PlayerDataService.AddKeys(p, keysGain)
			deps.PlayerDataService.AddXP(p, xpGain)
			deps.PlayerDataService.RecordMatchResult(p, won, breakerName)
		end

		-- Send Match Summary to each player
		for _, p in ipairs(remainingPlayers) do
			local pTeam = p:GetAttribute("Team")
			local won = (pTeam == winningTeam)
			local st = match.Stats[p.UserId] or { Kills = 0, Deaths = 0, Damage = 0 }
			local prof = deps.PlayerDataService.GetProfile(p)

			Remotes.GetEvent("MatchStateChanged"):FireClient(p, "MATCH_END", {
				Duration = Config.MatchEndDuration,
				Won = won,
				ScoreA = match.ScoreA,
				ScoreB = match.ScoreB,
				MyTeam = pTeam,
				MVP = mvpName,
				Kills = st.Kills,
				Deaths = st.Deaths,
				Damage = math.floor(st.Damage),
				KeysEarned = if won then Config.Economy.MatchWinKeys else Config.Economy.MatchLossKeys,
				XPEarned = if won then Config.Economy.MatchWinXP else Config.Economy.MatchLossXP,
				WinStreak = prof.WinStreak,
			})
		end

		task.wait(Config.MatchEndDuration)
	end

	-- Cleanup & return to Lobby
	if match.IsBotMatch then
		deps.BotController.DespawnMatchBot(match.Id)
	end
	deps.CombatServer.ClearMatchObjects(match.Id)

	for _, p in ipairs(getAllParticipants(match)) do
		returnPlayerToLobby(p)
	end

	activeMatches[match.Id] = nil
end

local function startMatch(modeLabel: string, teamA: { Player }, teamB: { Player }, isBot: boolean)
	matchCounter += 1
	local matchId = "Match_" .. tostring(matchCounter)

	local stats: { [number]: PlayerMatchStats } = {}
	for _, p in ipairs(teamA) do
		p:SetAttribute("InMatch", true)
		p:SetAttribute("Team", "A")
		p:SetAttribute("MatchId", matchId)
		p:SetAttribute("CanSelectLoadout", false)
		deps.PlayerDataService.SanitizeLoadoutForMatch(p)
		stats[p.UserId] = { Kills = 0, Deaths = 0, Damage = 0 }
	end
	for _, p in ipairs(teamB) do
		p:SetAttribute("InMatch", true)
		p:SetAttribute("Team", "B")
		p:SetAttribute("MatchId", matchId)
		p:SetAttribute("CanSelectLoadout", false)
		deps.PlayerDataService.SanitizeLoadoutForMatch(p)
		stats[p.UserId] = { Kills = 0, Deaths = 0, Damage = 0 }
	end

	local match: MatchInstance = {
		Id = matchId,
		ModeLabel = modeLabel,
		IsBotMatch = isBot,
		TeamA = teamA,
		TeamB = teamB,
		ScoreA = 0,
		ScoreB = 0,
		Round = 0,
		State = "MAP_VOTE",
		MapId = "Arena",
		MapVotes = {},
		LockedLoadout = {},
		Stats = stats,
		AliveA = {},
		AliveB = {},
		Finished = false,
	}

	activeMatches[matchId] = match
	for _, p in ipairs(teamA) do playerToMatch[p.UserId] = match end
	for _, p in ipairs(teamB) do playerToMatch[p.UserId] = match end

	task.spawn(runMatchLoop, match)
end

local function isPlayerOnPad(player: Player, pad: BasePart): boolean
	if player:GetAttribute("InMatch") == true then return false end
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
		return false
	end

	local rel = pad.CFrame:PointToObjectSpace(root.Position)
	return math.abs(rel.X) <= pad.Size.X * 0.55
		and math.abs(rel.Z) <= pad.Size.Z * 0.55
		and rel.Y >= -1 and rel.Y <= 7
end

function MatchManager.CanAttack(attacker: Player, targetModel: Model): boolean
	-- Shooting Range Dummies are always attackable
	if targetModel:GetAttribute("IsDummy") == true then
		return true
	end

	local attackerMatch = playerToMatch[attacker.UserId]
	local targetPlayer = Players:GetPlayerFromCharacter(targetModel)

	-- Match Bot check
	if targetModel:GetAttribute("IsMatchBot") == true then
		return attackerMatch ~= nil and attackerMatch.Id == targetModel:GetAttribute("MatchId") and attackerMatch.State == "ROUND_ACTIVE"
	end

	if targetPlayer then
		local targetMatch = playerToMatch[targetPlayer.UserId]
		if not attackerMatch or attackerMatch ~= targetMatch then
			return false -- No PvP in Lobby
		end
		if attackerMatch.State ~= "ROUND_ACTIVE" then
			return false
		end
		return attacker:GetAttribute("Team") ~= targetPlayer:GetAttribute("Team")
	end

	return false
end

function MatchManager.RecordDamage(attacker: Player?, victimModel: Model, amount: number)
	if not attacker then return end
	local match = playerToMatch[attacker.UserId]
	if match and match.Stats[attacker.UserId] then
		match.Stats[attacker.UserId].Damage += amount
	end
end

function MatchManager.RecordKill(killer: Player?, victimModel: Model, _weaponName: string, _isHeadshot: boolean)
	if killer then
		local kMatch = playerToMatch[killer.UserId]
		if kMatch and kMatch.Stats[killer.UserId] then
			kMatch.Stats[killer.UserId].Kills += 1
		end
	end

	local victimPlayer = Players:GetPlayerFromCharacter(victimModel)
	if victimPlayer then
		local vMatch = playerToMatch[victimPlayer.UserId]
		if vMatch then
			if vMatch.Stats[victimPlayer.UserId] then
				vMatch.Stats[victimPlayer.UserId].Deaths += 1
			end
			vMatch.AliveA[tostring(victimPlayer.UserId)] = false
			vMatch.AliveB[tostring(victimPlayer.UserId)] = false
		end
	elseif victimModel:GetAttribute("IsMatchBot") == true then
		local mId = victimModel:GetAttribute("MatchId")
		local m = if type(mId) == "string" then activeMatches[mId] else nil
		if m then
			m.AliveB["BOT"] = false
		end
	end
end

function MatchManager.Init(matchDeps: MatchDeps)
	deps = matchDeps

	Remotes.GetEvent("VoteMap").OnServerEvent:Connect(function(player: Player, mapId: any)
		local match = playerToMatch[player.UserId]
		if not match or match.State ~= "MAP_VOTE" then return end
		if type(mapId) == "string" and MapsData.Get(mapId) then
			match.MapVotes[player.UserId] = mapId
		end
	end)

	Remotes.GetEvent("LockLoadout").OnServerEvent:Connect(function(player: Player)
		local match = playerToMatch[player.UserId]
		if not match or match.State ~= "LOADOUT_SELECT" then return end
		match.LockedLoadout[player.UserId] = true
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local match = playerToMatch[player.UserId]
		if match then
			match.AliveA[tostring(player.UserId)] = false
			match.AliveB[tostring(player.UserId)] = false
			playerToMatch[player.UserId] = nil
		end
	end)

	-- Duel Pad Scanning Loop (every 0.25s)
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.25 then return end
		local step = accum
		accum = 0

		for modeId, padRec in pairs(deps.MapBuilder.DuelPads) do
			local onA: { Player } = {}
			local onB: { Player } = {}

			for _, p in ipairs(Players:GetPlayers()) do
				if isPlayerOnPad(p, padRec.PadA) then
					table.insert(onA, p)
				elseif padRec.PadB and isPlayerOnPad(p, padRec.PadB) then
					table.insert(onB, p)
				end
			end

			local ready = if padRec.IsBot
				then (#onA >= 1)
				else (#onA >= padRec.TeamSize and #onB >= padRec.TeamSize)

			if ready then
				local rem = (padCountdowns[modeId] or Config.DuelPadCountdown) - step
				padCountdowns[modeId] = rem
				padRec.StatusLabel.Text = string.format("即將開始 %.1fs...", math.max(0, rem))

				if rem <= 0 then
					padCountdowns[modeId] = nil
					local teamA: { Player } = {}
					local teamB: { Player } = {}
					for i = 1, math.min(padRec.TeamSize, #onA) do
						table.insert(teamA, onA[i])
					end
					if not padRec.IsBot then
						for i = 1, math.min(padRec.TeamSize, #onB) do
							table.insert(teamB, onB[i])
						end
					end
					startMatch(padRec.Label, teamA, teamB, padRec.IsBot)
				end
			else
				padCountdowns[modeId] = nil
				if padRec.IsBot then
					padRec.StatusLabel.Text = string.format("踩上金色踏板開戰 (%d/1)", #onA)
				else
					padRec.StatusLabel.Text = string.format("%d/%d  VS  %d/%d", #onA, padRec.TeamSize, #onB, padRec.TeamSize)
				end
			end
		end
	end)
end

return MatchManager
