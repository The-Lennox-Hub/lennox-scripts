local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

local TARGET_PLACE_ID = 127888232241302

local Env = (typeof(getgenv) == "function" and getgenv()) or _G
local MyBootToken = (tonumber(Env.__LENNOX_APL_BOOT_ID) or 0) + 1
Env.__LENNOX_APL_BOOT_ID = MyBootToken
if type(Env.__LENNOX_APL_INSTANCE) == "table" and type(Env.__LENNOX_APL_INSTANCE.Stop) == "function" then
	pcall(function()
		Env.__LENNOX_APL_INSTANCE:Stop()
	end)
end

local function SweepDestroyAllLennoxHuds(extraParent)
	local roots = { CoreGui, LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui") or nil, extraParent }
	if typeof(gethui) == "function" then
		local okHui, hui = pcall(gethui)
		if okHui and hui then
			table.insert(roots, hui)
		end
	end
	for _, root in ipairs(roots) do
		if root then
			pcall(function()
				for _, ch in ipairs(root:GetChildren()) do
					if ch.Name == "Lennox_HUD" or ch.Name == "LENNOX_APL_HUD" then
						ch:Destroy()
					end
				end
			end)
		end
	end
end
SweepDestroyAllLennoxHuds(nil)

local MAX_LOG_LINES = 300
local LogBuffer = {}

local function FormatClock(seconds)
	local total = math.max(0, math.floor(tonumber(seconds) or 0))
	local d = math.floor(total / 86400)
	local h = math.floor((total % 86400) / 3600)
	local m = math.floor((total % 3600) / 60)
	local s = total % 60
	if d > 0 then
		return string.format("%02dd %02dh %02dm %02ds", d, h, m, s)
	end
	return string.format("%02dh %02dm %02ds", h, m, s)
end

local function FormatNumber(n)
	local num = math.floor(tonumber(n) or 0)
	local str = tostring(num)
	local k
	while true do
		str, k = string.gsub(str, "^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			break
		end
	end
	return str
end

local function DebugLog(tag, msg)
	local stamp = os.date("%H:%M:%S")
	local line = string.format("[%s] [%s] %s", stamp, tostring(tag or "INFO"), tostring(msg or ""))
	table.insert(LogBuffer, line)
	if #LogBuffer > MAX_LOG_LINES then
		table.remove(LogBuffer, 1)
	end
end

local LastTimedLogs = {}
local function DebugLogEvery(key, tag, msg, intervalSec)
	local now = os.clock()
	if not LastTimedLogs[key] or (now - LastTimedLogs[key]) >= (intervalSec or 30) then
		LastTimedLogs[key] = now
		DebugLog(tag, msg)
	end
end

local function CopyLogsToClipboard()
	local clipFn = (typeof(setclipboard) == "function" and setclipboard)
		or (typeof(toclipboard) == "function" and toclipboard)
	if not clipFn then
		DebugLog("WARN", "Executor does not support setclipboard")
		return false
	end
	local header = string.format(
		"-- Lennox APL Kaitun log | %s (%d) | place %s | level %s | power %s | lines %d",
		tostring(LocalPlayer and LocalPlayer.Name or "?"),
		tonumber(LocalPlayer and LocalPlayer.UserId or 0) or 0,
		tostring(game.PlaceId),
		tostring(LocalPlayer and LocalPlayer:GetAttribute("Level") or 1),
		tostring(LocalPlayer and LocalPlayer:GetAttribute("Power") or 0),
		#LogBuffer
	)
	local payload = header .. "\n" .. table.concat(LogBuffer, "\n")
	local ok = pcall(clipFn, payload)
	return ok
end

local function HttpRequest(options)
	local reqFn = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
		or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
	if not reqFn then
		return nil, "Executor HTTP request function is unavailable"
	end
	local ok, res = pcall(reqFn, options)
	if not ok then
		return nil, tostring(res)
	end
	return res, nil
end

local function GetExecutorHWID()
	if typeof(gethwid) == "function" then
		local ok, val = pcall(gethwid)
		if ok and type(val) == "string" and #val > 0 then
			return val
		end
	end
	local okRbx, rbxId = pcall(function()
		return game:GetService("RbxAnalyticsService"):GetClientId()
	end)
	if okRbx and type(rbxId) == "string" and #rbxId > 0 then
		return rbxId
	end
	return "UNKNOWN_HWID_" .. tostring(LocalPlayer and LocalPlayer.UserId or 0)
end

local function IsGuiVisible(inst)
	if typeof(inst) ~= "Instance" then
		return false
	end
	local cur = inst
	while cur do
		if cur:IsA("ScreenGui") then
			return cur.Enabled == true
		elseif cur:IsA("GuiObject") then
			if not cur.Visible then
				return false
			end
		end
		cur = cur.Parent
	end
	return false
end

local function TriggerGuiButton(btn)
	if typeof(btn) ~= "Instance" or not btn:IsA("GuiButton") then
		return false
	end
	if not IsGuiVisible(btn) or btn.AbsoluteSize.X < 4 or btn.AbsoluteSize.Y < 4 then
		return false
	end

	local firedRealConn = false
	if typeof(getconnections) == "function" then
		for _, sig in ipairs({ btn.Activated, btn.MouseButton1Click }) do
			local okConn, list = pcall(getconnections, sig)
			if okConn and type(list) == "table" and #list > 0 then
				for _, conn in ipairs(list) do
					if conn.Enabled ~= false then
						if type(conn.Function) == "function" then
							task.spawn(conn.Function)
							firedRealConn = true
						elseif type(conn.Fire) == "function" then
							local okFire = pcall(function()
								conn:Fire()
							end)
							if okFire then
								firedRealConn = true
							end
						end
					end
				end
			end
			if firedRealConn then
				break
			end
		end
	end

	if not firedRealConn and typeof(firesignal) == "function" then
		local okSig = pcall(firesignal, btn.Activated)
		if not okSig then
			okSig = pcall(firesignal, btn.MouseButton1Click)
		end
		firedRealConn = okSig
	end

	return firedRealConn
end

local DEFAULT_CONFIG = {
	BoostFps = false,
	FpsCap = 30,
	BlackScreen = false,

	Webhook = {
		Enabled = false,
		URL = "",
		Interval = 300,
	},

	KeepList = {
		Heroes = {
			"Soul King",
			"Number One Hero",
			"Final Moon Fang",
			"Crimson Lioness",
			"Absolute Despair",
			"Guardian Overseer",
		},
		Pets = {
			"Wish Dragon",
			"Frost Chimera",
			"Ten-Tails",
			"Cursed Queen",
			"Aurora Wolf",
			"Wheel Guardian",
		},
		Gear = {
			"Golden Dragon Cannon",
			"Heavenly Dragon Mantle",
			"Abyssal Carapace",
			"Fused Devil Scythe",
			"Glacier Leash",
			"Gun Devil's Maw",
		},
		Items = {},
		Crests = {
			"Void Monarch",
			"Celestial Sovereign",
			"Moonlight Miracle",
			"Twin Dragon Sovereign",
			"Drums of Liberation",
		},
	},

	AutoTrade = {
		Enabled = false,
		Role = "Sender",
		Holders = {},
		Items = {},
		MinStackTrigger = 20,
	},

	General = {
		AutoFarm = true,
		AutoClearTutorial = true,
		UnlockAllGamepasses = true,
		FpsCap = 30,
		AntiAfk = true,
		AutoRejoinOnKick = true,
		LoopIntervalSeconds = 0.35,
	},
	Cooking = {
		AutoCookAndEat = true,
		FarmingFood = "Taiyaki",
		BossRaidFood = "Deluxe Sushi",
		FallbackFood = "Meat on Bone",
	},
	TeamAndHeroes = {
		AutoEquipBestTeam = true,
		AutoApplyDuplicates = true,
		AutoLevelHeroes = true,
		AutoAwakenMythics = true,
		AutoBondFocus = true,
		AutoSkillTree = true,
		UseSecretItemsFromBag = false,
		PriorityHeroes = {
			"Soul King",
			"Contract Queen",
			"Number One Hero",
			"Crimson Lioness",
			"Final Moon Fang",
			"Absolute Despair",
			"Pure-White Devil",
			"Guardian Overseer",
			"Phantom Knight",
			"Thousand Blades Knight",
			"Devil's Footprints",
			"All-Creation Devil",
			"Ashen Knight Commander",
			"Knight of the Severed Universe",
			"Wind Spirit Mage",
			"Spirit Saint",
			"White Hawk",
			"Masked Flame Swordswoman",
			"Stone World Scientist",
			"Golden Gangstar",
			"Silver Princess",
			"Tempest Slime",
			"Lion of Pride",
			"Sorcerer King",
			"Overlord of Death",
			"Anti-Magic Swordsman",
			"Black Swordsman",
			"Hero Hunter",
			"Crimson Hound",
			"Sawtooth Hound",
			"Cursed King",
			"Shield Hero",
			"Dragon Saint",
			"Hairpin Healer",
			"Surgeon Pirate",
			"Sky Dragon Slayer",
		},
	},
	SummonAndRoll = {
		Mode = "Summon",
		SummonBannerType = "Standard",
		SummonLuck = "normal",
		SummonAmount = 50,
		TargetStandardBanners = {},
		TargetLimitedBanners = {},
		AutoClaimDailyFreeX10 = true,
		AutoSummonHeroes = true,
		SummonBatch10 = true,
		SummonTier = "normal",
		MinGemsReserve = 0,
		FoundationTargetPower = 160000,
		EarlyBuildMinTeamCount = 4,
		StopSummonIfOwnDivine = false,
		AutoHatchPetEggs = true,
		AutoHatchBeastEggs = true,
		AutoHatchWinterEggs = true,
		AutoOpenCharmCapsules = true,
		AutoEquipBestPet = true,
		AutoFusePets = true,
		AutoSellExtraPets = true,
		AutoLockBestPets = true,
		PriorityPets = {
			"Wish Dragon",
			"Frost Chimera",
			"Ten-Tails",
			"Cursed Queen",
			"Aurora Wolf",
			"Wheel Guardian",
			"Five-Tail Horse",
			"Eight-Tail Ox",
		},
		AutoRollCrests = true,
		MinCrestTokensReserve = 20,
		KeepCrests = {
			"Void Monarch",
			"Celestial Sovereign",
			"Moonlight Miracle",
			"Twin Dragon Sovereign",
			"Drums of Liberation",
		},
	},
	Blacksmith = {
		AutoGearAutoSalvage = true,
		AutoEquipBestGear = true,
		AutoLockBestGear = true,
		AutoUpgradeGear = true,
		MaxSafeUpgradeLevel = 5,
		AutoLimitBreakWithDupes = true,
		AutoReforgeStats = true,
		MinOreReserve = 3000,
		KeepReforgeTiers = { "X", "S", "A" },
	},
	Guild = {
		TargetGuilds = {},
	},
	Exchange = {
		AutoBuy = true,
		BuyList = {},
		MaxGuideRatio = 1.05,
	},
	Combat = {
		Mode = "All",
		AutoBattleAndSpecial = true,
		AutoFightSecretBoss = true,
		AutoUseReviveToken = false,
		AutoElementalRush = true,
		PrioritizeWorldBoss = true,
		PrioritizeTailedBeastRush = true,
		PreferredRaid = "Auto",
		PreferredDifficulty = "Highest",
		MinLevelForRaidPivot = 1,
		MinPowerForRaid = 30000,
		MinPowerForBeastRush = 41500,
	},
}

local function MergeTables(base, override)
	local result = {}
	for k, v in pairs(base) do
		if type(v) == "table" then
			local isArrayOrEmpty = (#v > 0) or (next(v) == nil)
			if isArrayOrEmpty then
				if type(override) == "table" and type(override[k]) == "table" then
					local copy = {}
					for i = 1, #override[k] do
						copy[i] = override[k][i]
					end
					result[k] = copy
				else
					local copy = {}
					for i = 1, #v do
						copy[i] = v[i]
					end
					result[k] = copy
				end
			else
				result[k] = MergeTables(v, type(override) == "table" and override[k] or nil)
			end
		else
			if type(override) == "table" and override[k] ~= nil and (type(override[k]) == type(v) or (k == "SummonAmount" and (type(override[k]) == "number" or type(override[k]) == "string"))) then
				result[k] = override[k]
			else
				result[k] = v
			end
		end
	end
	return result
end

local RawUserConfig = (type(Env.Config) == "table" and Env.Config)
	or (type(Env.LennoxConfig) == "table" and Env.LennoxConfig)
	or nil
local Config = MergeTables(DEFAULT_CONFIG, RawUserConfig)

if type(RawUserConfig) == "table" then
	if type(RawUserConfig.FpsBoost) == "boolean" and RawUserConfig.BoostFps == nil then
		Config.BoostFps = RawUserConfig.FpsBoost
	end
	if RawUserConfig.RemoveSFX == true then
		Config._LegacyMuteSFX = true
	end
	if type(RawUserConfig.General) == "table" then
		if type(RawUserConfig.General.LowCpuWhiteScreen) == "boolean" and RawUserConfig.BlackScreen == nil then
			Config.BlackScreen = RawUserConfig.General.LowCpuWhiteScreen
		end
		if tonumber(RawUserConfig.General.FpsCap) and RawUserConfig.FpsCap == nil then
			Config.FpsCap = tonumber(RawUserConfig.General.FpsCap)
		end
	end
	if type(RawUserConfig.Summon) == "table" then
		Config.SummonAndRoll = MergeTables(Config.SummonAndRoll, RawUserConfig.Summon)
	end
	if type(RawUserConfig.Lock) == "table" then
		Config.KeepList = MergeTables(Config.KeepList, RawUserConfig.Lock)
		if #RawUserConfig.Lock > 0 then
			Config.KeepList.Heroes = type(Config.KeepList.Heroes) == "table" and Config.KeepList.Heroes or {}
			Config.KeepList.Pets = type(Config.KeepList.Pets) == "table" and Config.KeepList.Pets or {}
			Config.KeepList.Gear = type(Config.KeepList.Gear) == "table" and Config.KeepList.Gear or {}
			Config.KeepList.Items = type(Config.KeepList.Items) == "table" and Config.KeepList.Items or {}
			for i = 1, #RawUserConfig.Lock do
				local entry = RawUserConfig.Lock[i]
				if type(entry) == "string" and #entry > 0 then
					table.insert(Config.KeepList.Heroes, entry)
					table.insert(Config.KeepList.Pets, entry)
					table.insert(Config.KeepList.Gear, entry)
					table.insert(Config.KeepList.Items, entry)
				end
			end
		end
	end
	if type(RawUserConfig.AutoTrade) == "table" then
		local rawAt = RawUserConfig.AutoTrade
		if type(rawAt.Enabled) == "boolean" then
			Config.AutoTrade.Enabled = rawAt.Enabled
		end
		if type(rawAt.Holders) == "table" then
			local hCopy = {}
			for i = 1, #rawAt.Holders do
				local hv = rawAt.Holders[i]
				if type(hv) == "string" then
					hv = hv:match("^%s*(.-)%s*$")
					if hv and #hv > 0 then
						table.insert(hCopy, hv)
					end
				elseif type(hv) == "number" then
					table.insert(hCopy, hv)
				end
			end
			Config.AutoTrade.Holders = hCopy
		end
		if type(rawAt.Role) == "string" and #rawAt.Role > 0 then
			local rl = string.lower(rawAt.Role:match("^%s*(.-)%s*$") or "")
			if rl == "auto" then
				if #Config.AutoTrade.Holders == 0 then
					Config.AutoTrade.Role = "Off"
					Config.AutoTrade.Enabled = false
				else
					local myNameLow = string.lower(tostring(LocalPlayer and LocalPlayer.Name or ""))
					local myUid = tonumber(LocalPlayer and LocalPlayer.UserId) or 0
					local isHolderAcc = false
					for _, hv in ipairs(Config.AutoTrade.Holders) do
						if type(hv) == "number" then
							if hv == myUid then
								isHolderAcc = true
								break
							end
						elseif type(hv) == "string" then
							if string.lower(hv) == myNameLow or (myUid > 0 and tonumber(hv) == myUid) then
								isHolderAcc = true
								break
							end
						end
					end
					Config.AutoTrade.Role = isHolderAcc and "Holder" or "Sender"
				end
			elseif rl == "holder" or rl == "receiver" then
				Config.AutoTrade.Role = "Holder"
			elseif rl == "off" or rl == "none" then
				Config.AutoTrade.Role = "Off"
				Config.AutoTrade.Enabled = false
			else
				Config.AutoTrade.Role = "Sender"
			end
		end
		if type(rawAt.Items) == "table" then
			local itCopy = {}
			for i = 1, #rawAt.Items do
				local iv = rawAt.Items[i]
				if type(iv) == "string" and #iv > 0 then
					table.insert(itCopy, iv)
				end
			end
			Config.AutoTrade.Items = itCopy
		end
		if tonumber(rawAt.MinStackTrigger) then
			Config.AutoTrade.MinStackTrigger = math.max(1, math.floor(tonumber(rawAt.MinStackTrigger)))
		end
	end
	local rawSummonTbl = (type(RawUserConfig.Summon) == "table" and RawUserConfig.Summon)
		or (type(RawUserConfig.SummonAndRoll) == "table" and RawUserConfig.SummonAndRoll)
		or nil
	if rawSummonTbl then
		if rawSummonTbl.SummonLuck == nil and type(rawSummonTbl.SummonTier) == "string" then
			Config.SummonAndRoll.SummonLuck = rawSummonTbl.SummonTier
		end
		if rawSummonTbl.Mode == nil and rawSummonTbl.SummonMode == nil and rawSummonTbl.AutoSummonHeroes == false then
			Config.SummonAndRoll.Mode = "Gems"
		end
	end
	if type(RawUserConfig.Mode) == "string" and #RawUserConfig.Mode > 0 then
		Config.Combat.Mode = RawUserConfig.Mode
	end
	if type(RawUserConfig.PreferredRaid) == "string" and #RawUserConfig.PreferredRaid > 0 then
		Config.Combat.PreferredRaid = RawUserConfig.PreferredRaid
	end
	if type(RawUserConfig.TargetGuilds) == "table" then
		local tgCopy = {}
		for i = 1, #RawUserConfig.TargetGuilds do tgCopy[i] = RawUserConfig.TargetGuilds[i] end
		Config.Guild.TargetGuilds = tgCopy
	end
	local rawExBuy = (type(RawUserConfig.AutoBuyExchange) == "table" and RawUserConfig.AutoBuyExchange)
		or (type(RawUserConfig.autobuyexchange) == "table" and RawUserConfig.autobuyexchange)
		or nil
	if rawExBuy then
		local exCopy = {}
		for i = 1, #rawExBuy do exCopy[i] = rawExBuy[i] end
		Config.Exchange.BuyList = exCopy
	end
	if type(RawUserConfig.AutoHatchPetEggs) == "boolean" then
		Config.SummonAndRoll.AutoHatchPetEggs = RawUserConfig.AutoHatchPetEggs
	end
	if type(RawUserConfig.AutoHatchBeastEggs) == "boolean" then
		Config.SummonAndRoll.AutoHatchBeastEggs = RawUserConfig.AutoHatchBeastEggs
	end
	if type(RawUserConfig.AutoHatchWinterEggs) == "boolean" then
		Config.SummonAndRoll.AutoHatchWinterEggs = RawUserConfig.AutoHatchWinterEggs
	end
	if type(RawUserConfig.AutoOpenCharmCapsules) == "boolean" then
		Config.SummonAndRoll.AutoOpenCharmCapsules = RawUserConfig.AutoOpenCharmCapsules
	end
	if type(RawUserConfig.Webhook) == "table" then
		local wh = RawUserConfig.Webhook
		if type(wh.Enabled) == "boolean" then
			Config.Webhook.Enabled = wh.Enabled
		end
		local rawUrl = (type(wh.URL) == "string" and #wh.URL > 0 and wh.URL) or (type(wh.Url) == "string" and #wh.Url > 0 and wh.Url) or nil
		if rawUrl then
			Config.Webhook.URL = rawUrl
		end
		if tonumber(wh.Interval) then
			Config.Webhook.Interval = tonumber(wh.Interval)
		elseif tonumber(wh.IntervalMinutes) then
			Config.Webhook.Interval = tonumber(wh.IntervalMinutes) * 60
		end
	else
		if type(RawUserConfig.WebhookEnabled) == "boolean" then
			Config.Webhook.Enabled = RawUserConfig.WebhookEnabled
		end
		if type(RawUserConfig.WebhookUrl) == "string" and #RawUserConfig.WebhookUrl > 0 then
			Config.Webhook.URL = RawUserConfig.WebhookUrl
		end
		if tonumber(RawUserConfig.WebhookIntervalMinutes) then
			Config.Webhook.Interval = tonumber(RawUserConfig.WebhookIntervalMinutes) * 60
		end
	end
	if type(RawUserConfig.Guild) == "table" and #RawUserConfig.Guild > 0 and RawUserConfig.Guild.TargetGuilds == nil then
		local gCopy = {}
		for i = 1, #RawUserConfig.Guild do gCopy[i] = RawUserConfig.Guild[i] end
		Config.Guild.TargetGuilds = gCopy
	end
end

Config.General.AutoFarm = true
Config.General.AutoClearTutorial = true
Config.General.UnlockAllGamepasses = true
Config.General.AntiAfk = true
Config.General.AutoRejoinOnKick = true
Config.Cooking.AutoCookAndEat = true
Config.Cooking.FarmingFood = "Taiyaki"
Config.Cooking.BossRaidFood = "Deluxe Sushi"
Config.Cooking.FallbackFood = "Meat on Bone"
Config.Exchange.AutoBuy = true
Config.TeamAndHeroes.AutoEquipBestTeam = true
Config.TeamAndHeroes.AutoApplyDuplicates = true
Config.TeamAndHeroes.AutoLevelHeroes = true
Config.TeamAndHeroes.AutoAwakenMythics = true
Config.TeamAndHeroes.AutoBondFocus = true
Config.TeamAndHeroes.AutoSkillTree = true
Config.TeamAndHeroes.UseSecretItemsFromBag = false
Config.SummonAndRoll.AutoClaimDailyFreeX10 = true
Config.SummonAndRoll.StopSummonIfOwnDivine = false
Config.SummonAndRoll.AutoEquipBestPet = true
Config.SummonAndRoll.AutoFusePets = true
Config.SummonAndRoll.AutoSellExtraPets = true
Config.SummonAndRoll.AutoRollCrests = true
Config.SummonAndRoll.MinCrestTokensReserve = 0
Config.SummonAndRoll.CrestSecretBatchThreshold = 1000
Config.KeepList.Crests = {}
Config.SummonAndRoll.KeepCrests = {}
Config.Combat.AutoBattleAndSpecial = true
Config.Combat.AutoFightSecretBoss = true
Config.Combat.AutoUseReviveToken = false
Config.Combat.AutoElementalRush = true
local COMBAT_MODE_ALIASES = {
	all = "All",
	smartkaitun = "All",
	infinite = "Infinite",
	infiniteonly = "Infinite",
	story = "Story",
	storyonly = "Story",
	raid = "Raid",
	raidonly = "Raid",
}
Config.Combat.Mode = COMBAT_MODE_ALIASES[string.lower(tostring(Config.Combat.Mode or "All"))] or "All"
Config.Blacksmith.AutoGearAutoSalvage = true
Config.Blacksmith.AutoEquipBestGear = true
Config.Blacksmith.AutoLockBestGear = true
Config.Blacksmith.AutoUpgradeGear = true
Config.Blacksmith.MaxSafeUpgradeLevel = 5
Config.Blacksmith.AutoLimitBreakWithDupes = true
Config.Blacksmith.AutoReforgeStats = true
Config.Blacksmith.MinOreReserve = 3000
Config.Blacksmith.KeepReforgeTiers = { "X", "S", "A" }
Config.Combat.PrioritizeWorldBoss = true
Config.Combat.PrioritizeTailedBeastRush = true
Config.Combat.PreferredDifficulty = "Highest"
Config.Combat.MinLevelForRaidPivot = 1
Config.Combat.MinPowerForRaid = 30000
Config.Combat.MinPowerForBeastRush = 41500

Config.General.LoopIntervalSeconds = 0.35
Config.FpsCap = math.clamp(tonumber(Config.FpsCap) or tonumber(Config.General.FpsCap) or 30, 10, 240)
Config.General.FpsCap = Config.FpsCap
do
	local hasWhTable = type(RawUserConfig) == "table" and type(RawUserConfig.Webhook) == "table"
	local rawWhInt = hasWhTable and RawUserConfig.Webhook.Interval or nil
	local isEmptyWhInt = (rawWhInt == nil) or (type(rawWhInt) == "string" and rawWhInt:match("^%s*$") ~= nil)
	local hasLegacyInt = type(RawUserConfig) == "table" and (tonumber(RawUserConfig.WebhookIntervalMinutes) ~= nil or (hasWhTable and tonumber(RawUserConfig.Webhook.IntervalMinutes) ~= nil))
	if (hasWhTable and isEmptyWhInt and not hasLegacyInt) or (tonumber(rawWhInt) ~= nil and tonumber(rawWhInt) <= 0) then
		Config.Webhook.Interval = 0
	else
		Config.Webhook.Interval = math.clamp(tonumber(Config.Webhook.Interval) or 300, 10, 86400)
	end
end

local KEY_CONFIG = {
	Enabled = false,
	ProductRoute = "apl_kaitun",
	ApiBaseUrl = "https://api.lennoxhub.example/v1",
	HeartbeatSeconds = 60,
	SupportedTiers = {
		FREE_TEST = { Label = "FREE TEST", MaxTabs = -1, RequiresHwid = false },
		FREE_1DAY = { Label = "FREE 24H", MaxTabs = 1, RequiresHwid = true },
		PAID_TAB_MONTH = { Label = "MONTHLY TAB", MaxTabs = 5, RequiresHwid = false },
		PAID_HWID = { Label = "HWID UNLIMITED", MaxTabs = -1, RequiresHwid = true },
		LIFETIME = { Label = "LIFETIME VIP", MaxTabs = -1, RequiresHwid = true },
	},
}

local TRADE_COORDINATOR = {
	BaseUrl = "https://lennox-apl-trade.thebrosco-official.workers.dev",
	SecretKey = "LENNOX_APL_TRADE",
	HolderHeartbeatSeconds = 60,
	HolderPollSeconds = 15,
	SenderPollSeconds = 12,
	MaxServerPlayersForJoin = 21,
	PostTradeHopMinPlayers = 20,
	LeaseSeconds = 180,
	TradeTimeoutSeconds = 45,
	BatchCooldownSeconds = 2.5,
}

local AUTO_TRADE_HIGH_VALUE = {
	HeroStacks = {
		sc_soulking = true,
		sc_contractqueen = true,
		sc_despair = true,
		sc_herox = true,
		sc_moonfang = true,
		sc_lioness = true,
		sc_maskking = true,
		sc_scythemaster = true,
	},
	Pets = {
		frost_chimera = true,
		pet_dragon = true,
		aurora_wolf = true,
		pet_bj_ten = true,
		pet_queen = true,
	},
	Gear = {
		eq_sb_cannon = true,
		eq_sb_mantle = true,
		eq_ow_mask = true,
		eq_ow_arm = true,
		eq_ow_cloak = true,
		eq_rp_mask = true,
		eq_rp_case = true,
		eq_rp_cloak = true,
		eq_n2_scythe = true,
		eq_sb_throne = true,
		eq_ed_flail = true,
		eq_wb_carapace = true,
		eq_wb_breaker = true,
		eq_en_fan = true,
		eq_ew_scythe = true,
		eq_el_lance = true,
		eq_ef_fang = true,
		eq_v2_katana = true,
		eq_c2_staff = true,
		eq_s2_bat = true,
		eq_gb_hand = true,
		glacier_leash = true,
		eq_sk_bulwark = true,
		eq_vd_eclipse = true,
		eq_tw_scythe = true,
		eq_gl_staff = true,
		eq_rd_maw = true,
		eq_vd_cape = true,
		eq_sk_cloak = true,
		eq_vd_hand = true,
		eq_sk_rose = true,
		eq_vd_crown = true,
		eq_sk_sword = true,
		eq_vd_behelit = true,
		eq_sk_crown = true,
		eq_vd_staff = true,
		eq_sk_gauntlet = true,
		eq_tw_bow = true,
		eq_tw_pendant = true,
		eq_tw_mantle = true,
		eq_tw_claws = true,
		eq_sb_robe = true,
		eq_el_plate = true,
		eq_s2_hat = true,
		eq_gb_cloak = true,
		eq_v2_knuckle = true,
		eq_sb_halo = true,
		eq_en_gauntlet = true,
		eq_bl_lanza = true,
		eq_ed_crown = true,
		eq_sl_crown = true,
		eq_wb_revolver = true,
		eq_ew_mane = true,
		eq_sb_gauntlet = true,
		eq_c2_blade = true,
	},
	MinPetRarityAuto = 5,
	MinGearRarityAuto = 6,
	MinCharmRarityAuto = 3,
}

local KeyState = {
	Valid = false,
	KeyString = tostring(Env.Key or Env.script_key or ""),
	Tier = "UNVERIFIED",
	TierLabel = "UNVERIFIED",
	SessionToken = HttpService:GenerateGUID(false),
	ActiveTabs = 1,
	MaxTabs = -1,
	ExpiresAt = nil,
	Message = "Pending verification",
}

local function VerifyLicenseKey()
	if not KEY_CONFIG.Enabled then
		KeyState.Valid = true
		KeyState.Tier = "FREE_TEST"
		KeyState.TierLabel = KEY_CONFIG.SupportedTiers.FREE_TEST.Label
		KeyState.MaxTabs = -1
		KeyState.Message = "Free test phase active"
		DebugLog("KEY", "Key enforcement disabled -> running in FREE_TEST mode")
		return true
	end

	local rawKey = string.gsub(KeyState.KeyString, "^%s*(.-)%s*$", "%1")
	if #rawKey < 8 then
		KeyState.Valid = false
		KeyState.Message = "Missing or invalid key format in getgenv().Key"
		DebugLog("KEY", KeyState.Message)
		return false
	end

	local payload = {
		key = rawKey,
		product = KEY_CONFIG.ProductRoute,
		place_id = game.PlaceId,
		user_id = LocalPlayer.UserId,
		hwid = GetExecutorHWID(),
		session_token = KeyState.SessionToken,
		client_ts = os.time(),
	}

	local res, err = HttpRequest({
		Url = KEY_CONFIG.ApiBaseUrl .. "/verify",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(payload),
	})

	if not res or tonumber(res.StatusCode) ~= 200 then
		KeyState.Valid = false
		KeyState.Message = "Key server unreachable: " .. tostring(err or (res and res.StatusCode) or "unknown")
		DebugLog("KEY", KeyState.Message)
		return false
	end

	local okJson, decoded = pcall(function()
		return HttpService:JSONDecode(res.Body)
	end)
	if not okJson or type(decoded) ~= "table" or decoded.valid ~= true then
		KeyState.Valid = false
		KeyState.Message = tostring((type(decoded) == "table" and decoded.reason) or "License rejected")
		DebugLog("KEY", "Verification failed: " .. KeyState.Message)
		return false
	end

	local tierKey = tostring(decoded.tier or "FREE_1DAY")
	local tierMeta = KEY_CONFIG.SupportedTiers[tierKey] or { Label = tierKey, MaxTabs = 1 }
	KeyState.Valid = true
	KeyState.Tier = tierKey
	KeyState.TierLabel = tierMeta.Label
	KeyState.ActiveTabs = tonumber(decoded.active_tabs) or 1
	KeyState.MaxTabs = tonumber(decoded.max_tabs) or tierMeta.MaxTabs
	KeyState.ExpiresAt = tonumber(decoded.expires_at)
	KeyState.Message = "Authenticated (" .. KeyState.TierLabel .. ")"
	DebugLog("KEY", string.format("Verified tier=%s tabs=%d/%s", KeyState.Tier, KeyState.ActiveTabs, tostring(KeyState.MaxTabs)))
	return true
end

local function SendKeyHeartbeat()
	if not KEY_CONFIG.Enabled or not KeyState.Valid then
		return true
	end
	local res = HttpRequest({
		Url = KEY_CONFIG.ApiBaseUrl .. "/heartbeat",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode({
			key = KeyState.KeyString,
			product = KEY_CONFIG.ProductRoute,
			hwid = GetExecutorHWID(),
			session_token = KeyState.SessionToken,
			client_ts = os.time(),
		}),
	})
	if res and tonumber(res.StatusCode) == 200 then
		local okJson, decoded = pcall(function()
			return HttpService:JSONDecode(res.Body)
		end)
		if okJson and type(decoded) == "table" then
			if decoded.valid == false then
				KeyState.Valid = false
				KeyState.Message = tostring(decoded.reason or "Session revoked or tab limit exceeded")
				DebugLog("KEY", "Heartbeat revoked session: " .. KeyState.Message)
				return false
			end
			KeyState.ActiveTabs = tonumber(decoded.active_tabs) or KeyState.ActiveTabs
		end
	end
	return true
end

local TimeTracker = {
	SessionStartClock = os.clock(),
	PriorAccountSeconds = tonumber(Env.__LENNOX_APL_PRIOR_SECONDS) or 0,
	StateFolder = "LennoxHubKaitun",
	LastPersistClock = 0,
}

local function GetRuntimeStatePath()
	local uname = tostring(LocalPlayer and LocalPlayer.Name or "Player")
	return TimeTracker.StateFolder .. "/.tdif-apl-" .. uname
end

function TimeTracker:Init()
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		pcall(function()
			local path = GetRuntimeStatePath()
			if isfile(path) then
				local saved = tonumber(readfile(path))
				if saved and saved > 0 then
					self.PriorAccountSeconds = math.max(self.PriorAccountSeconds, saved)
				end
			end
		end)
	end
	self.LastPersistClock = os.clock()
end

function TimeTracker:GetSessionSeconds()
	return math.max(0, os.clock() - self.SessionStartClock)
end

function TimeTracker:GetTotalAccountSeconds(inGamePlaytimeSeconds)
	local tracked = self.PriorAccountSeconds + self:GetSessionSeconds()
	local gameTime = tonumber(inGamePlaytimeSeconds) or 0
	return math.max(tracked, gameTime)
end

function TimeTracker:PersistIfDue(force, inGamePlaytimeSeconds)
	local now = os.clock()
	if not force and (now - self.LastPersistClock) < 15 then
		return
	end
	self.LastPersistClock = now
	local total = math.floor(self:GetTotalAccountSeconds(inGamePlaytimeSeconds))
	Env.__LENNOX_APL_PRIOR_SECONDS = total

	if typeof(writefile) == "function" then
		pcall(function()
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
				if not isfolder(self.StateFolder) then
					makefolder(self.StateFolder)
				end
			end
			writefile(GetRuntimeStatePath(), tostring(total))
		end)
	end
end

local META_DB = {
	LevelGatedCodes = {
		{ Code = "PIXELMAS", MinLevel = 25, Summary = "50K Gems, 15K Ore, 500 Crest Tokens" },
		{ Code = "CONTRACTQUEEN", MinLevel = 25, Summary = "50K Gems, 15K Ore, 500 Crest Tokens" },
		{ Code = "50KCCU", MinLevel = 30, Summary = "200K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "100KCCU", MinLevel = 40, Summary = "300K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "150KCCU", MinLevel = 50, Summary = "300K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "200KCCU", MinLevel = 50, Summary = "150K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "310KCCU", MinLevel = 55, Summary = "450K Gems, 100K Ore, 1,500 Crest Tokens" },
	},
	Heroes = {
		["Soul King"] = { Rarity = "Divine", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 1000, IconKey = "soulking" },
		["Contract Queen"] = { Rarity = "Secret", Role = "Support", Tier = "S+", CanAwaken = false, Weight = 975 },
		["Number One Hero"] = { Rarity = "Secret", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 965 },
		["Crimson Lioness"] = { Rarity = "Secret", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 960 },
		["Final Moon Fang"] = { Rarity = "Secret", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 955 },
		["Absolute Despair"] = { Rarity = "Secret", Role = "DPS", Tier = "S", CanAwaken = false, Weight = 945 },
		["Pure-White Devil"] = { Rarity = "Mythic", Role = "Tank", Tier = "S+", CanAwaken = true, AwakenedName = "Guardian Overseer", AwakenLevel = 60, AwakenRaid = "Siege Golem", Weight = 950 },
		["Guardian Overseer"] = { Rarity = "Mythic+", Role = "Tank", Tier = "S+", CanAwaken = false, Weight = 970 },
		["Phantom Knight"] = { Rarity = "Mythic", Role = "Tank", Tier = "S+", CanAwaken = true, AwakenedName = "Thousand Blades Knight", AwakenLevel = 60, Weight = 942 },
		["Thousand Blades Knight"] = { Rarity = "Mythic+", Role = "Tank", Tier = "S+", CanAwaken = false, Weight = 962 },
		["Devil's Footprints"] = { Rarity = "Mythic", Role = "DPS", Tier = "S+", CanAwaken = true, AwakenedName = "All-Creation Devil", AwakenLevel = 60, Weight = 940 },
		["All-Creation Devil"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 960 },
		["Ashen Knight Commander"] = { Rarity = "Mythic", Role = "DPS", Tier = "S+", CanAwaken = true, AwakenedName = "Knight of the Severed Universe", AwakenLevel = 60, AwakenOreCost = 650, Weight = 936 },
		["Knight of the Severed Universe"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 958 },
		["Wind Spirit Mage"] = { Rarity = "Mythic", Role = "DPS", Tier = "S", CanAwaken = true, AwakenedName = "Spirit Saint", AwakenLevel = 60, AwakenRaid = "Twin Devils", Weight = 928 },
		["Spirit Saint"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 948 },
		["White Hawk"] = { Rarity = "Mythic", Role = "Support", Tier = "S", CanAwaken = true, AwakenedName = "Wing of Darkness", AwakenLevel = 60, AwakenRaid = "Skeleton Knight", Weight = 925 },
		["Wing of Darkness"] = { Rarity = "Mythic+", Role = "Support", Tier = "S+", CanAwaken = false, Weight = 945 },
		["Masked Flame Swordswoman"] = { Rarity = "Mythic", Role = "DPS", Tier = "S", CanAwaken = true, AwakenedName = "Conqueror of Flames", AwakenLevel = 60, Weight = 920 },
		["Conqueror of Flames"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S+", CanAwaken = false, Weight = 944 },
		["Tempest Slime"] = { Rarity = "Mythic", Role = "DPS", Tier = "S", CanAwaken = true, AwakenLevel = 60, Weight = 918 },
		["Lion of Pride"] = { Rarity = "Mythic", Role = "DPS", Tier = "S", CanAwaken = true, AwakenedName = "The One", AwakenLevel = 60, Weight = 915 },
		["The One"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S", CanAwaken = false, Weight = 935 },
		["Sorcerer King"] = { Rarity = "Mythic", Role = "DPS", Tier = "A+", CanAwaken = true, AwakenedName = "Overlord of Death", AwakenLevel = 60, AwakenRaid = "Siege Golem", Weight = 895 },
		["Overlord of Death"] = { Rarity = "Mythic+", Role = "DPS", Tier = "S", CanAwaken = false, Weight = 932 },
		["Anti-Magic Swordsman"] = { Rarity = "Mythic", Role = "DPS", Tier = "A+", CanAwaken = true, AwakenLevel = 60, AwakenRaid = "Twin Devils", Weight = 890 },
		["Black Swordsman"] = { Rarity = "Mythic", Role = "DPS", Tier = "A+", CanAwaken = true, AwakenLevel = 60, AwakenRaid = "Void", Weight = 888 },
		["Hero Hunter"] = { Rarity = "Mythic", Role = "DPS", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 885 },
		["Crimson Hound"] = { Rarity = "Mythic", Role = "DPS", Tier = "S-", CanAwaken = true, AwakenLevel = 60, AwakenRaid = "Arsenal Horror", Weight = 905 },
		["Sawtooth Hound"] = { Rarity = "Mythic", Role = "Tank", Tier = "S-", CanAwaken = true, AwakenLevel = 60, AwakenRaid = "Arsenal Horror", Weight = 908 },
		["Stone World Scientist"] = { Rarity = "Legendary", Role = "Support", Tier = "S+", CanAwaken = true, AwakenedName = "Chief of the Kingdom of Science", AwakenLevel = 60, Weight = 930, MetaSupport = true },
		["Chief of the Kingdom of Science"] = { Rarity = "Legendary+", Role = "Support", Tier = "S+", CanAwaken = false, Weight = 950, MetaSupport = true },
		["Golden Gangstar"] = { Rarity = "Legendary", Role = "Healer", Tier = "S", CanAwaken = true, AwakenedName = "Requiem Gangstar", AwakenLevel = 60, Weight = 922, MetaSupport = true },
		["Requiem Gangstar"] = { Rarity = "Legendary+", Role = "Healer", Tier = "S+", CanAwaken = false, Weight = 942, MetaSupport = true },
		["Silver Princess"] = { Rarity = "Legendary", Role = "Healer", Tier = "S", CanAwaken = true, AwakenedName = "Goddess of Light", AwakenLevel = 60, Weight = 918, MetaSupport = true },
		["Goddess of Light"] = { Rarity = "Legendary+", Role = "Healer", Tier = "S+", CanAwaken = false, Weight = 938, MetaSupport = true },
		["Cursed King"] = { Rarity = "Legendary", Role = "DPS", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 865 },
		["Shield Hero"] = { Rarity = "Legendary", Role = "Tank", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 870 },
		["Dragon Saint"] = { Rarity = "Legendary", Role = "Tank", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 860 },
		["Hairpin Healer"] = { Rarity = "Legendary", Role = "Healer", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 858, MetaSupport = true },
		["Sleigh Beggy"] = { Rarity = "Legendary", Role = "Support", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 855, MetaSupport = true },
		["Water Goddess"] = { Rarity = "Legendary", Role = "Healer", Tier = "A+", CanAwaken = true, AwakenLevel = 60, Weight = 852, MetaSupport = true },
		["Blindfold Sorcerer"] = { Rarity = "Legendary", Role = "DPS", Tier = "A", CanAwaken = true, AwakenLevel = 60, Weight = 835 },
		["Surgeon Pirate"] = { Rarity = "Epic", Role = "Healer", Tier = "A+", CanAwaken = true, AwakenedName = "Room Surgeon", AwakenLevel = 60, Weight = 840, MetaSupport = true },
		["Room Surgeon"] = { Rarity = "Epic+", Role = "Healer", Tier = "S-", CanAwaken = false, Weight = 890, MetaSupport = true },
		["Sky Dragon Slayer"] = { Rarity = "Epic", Role = "Healer", Tier = "A+", CanAwaken = true, AwakenedName = "Dragon Force Slayer", AwakenLevel = 60, Weight = 835, MetaSupport = true },
		["Dragon Force Slayer"] = { Rarity = "Epic+", Role = "Healer", Tier = "S-", CanAwaken = false, Weight = 885, MetaSupport = true },
	},
	TeamUps = {
		{ "overseer", "sorcerer" },
		{ "firefoot", "flamemask" },
		{ "ashknight", "antimagic", "windspirit" },
		{ "crimsonhound", "sawtooth" },
		{ "swordsman", "hawk" },
		{ "knight", "swordsman" },
		{ "pride", "goddess" },
		{ "herox", "herohunter" },
		{ "herohunter", "bald" },
		{ "limitless", "curse" },
		{ "chise", "elias" },
		{ "surgeon", "rubber" },
	},
	Pets = {
		["Wish Dragon"] = { Rarity = "Divine", Egg = "Pet Egg", DropRate = "0.001%", Role = "Support", Weight = 1000 },
		["Frost Chimera"] = { Rarity = "Divine", Egg = "Frost Crystal", DropRate = "0.01%", Role = "Attack/Freeze", Weight = 995 },
		["Ten-Tails"] = { Rarity = "Secret", Egg = "Beast Egg", DropRate = "0.5%", Role = "Attack/Boss", Weight = 980 },
		["Cursed Queen"] = { Rarity = "Secret", Egg = "Pet Egg", DropRate = "0.01%", Role = "Attack", Weight = 960 },
		["Aurora Wolf"] = { Rarity = "Secret", Egg = "Winter Egg", DropRate = "Secret", Role = "Attack/Frost", Weight = 950 },
		["Wheel Guardian"] = { Rarity = "Mythic", Egg = "Pet Egg", DropRate = "0.5%", Role = "Utility", Weight = 900 },
		["Five-Tail Horse"] = { Rarity = "Mythic", Egg = "Beast Egg", DropRate = "Mythic", Role = "Haste Support", Weight = 890 },
		["Eight-Tail Ox"] = { Rarity = "Mythic", Egg = "Beast Egg", DropRate = "Mythic", Role = "Weaken Attack", Weight = 860 },
	},
	Gear = {
		["Golden Dragon Cannon"] = { Rarity = "Divine", Role = "DPS", Source = "Golden Sky Emperor", Weight = 1000, IconKey = "eq_sb_cannon" },
		["Heavenly Dragon Mantle"] = { Rarity = "Secret", Role = "Tank/Support", Source = "Golden Sky Emperor", Weight = 970, IconKey = "eq_sb_mantle" },
		["Abyssal Carapace"] = { Rarity = "Secret", Role = "Tank", Source = "Abyssal Devil", Weight = 965 },
		["Fused Devil Scythe"] = { Rarity = "Secret", Role = "DPS", Source = "Twin Devils Raid", Weight = 960 },
		["Crown of the Black Eclipse"] = { Rarity = "Secret", Role = "Support", Source = "Void Raid", Weight = 955 },
		["Beast's End Scythe"] = { Rarity = "Secret", Role = "DPS", Source = "Endgame Raid/Boss", Weight = 950 },
		["Glacier Leash"] = { Rarity = "Secret", Role = "DPS/Frost", Source = "Krampus Raid", Weight = 948 },
		["Gun Devil's Maw"] = { Rarity = "Secret", Role = "DPS", Source = "Arsenal Horror / Gun Devil Raid", Weight = 945 },
		["Staff of Seven Jewels"] = { Rarity = "Secret", Role = "Support", Source = "Siege Golem Raid", Weight = 935 },
	},
	Crests = {
		["Void Monarch"] = { Id = "crest_void", Rarity = "Secret", Role = "DPS", Weight = 1000 },
		["Celestial Sovereign"] = { Id = "crest_celestial", Rarity = "Secret", Role = "Tank", Weight = 995 },
		["Drums of Liberation"] = { Id = "crest_drums", Rarity = "Mythic", Role = "DPS", Weight = 950 },
		["Moonlight Miracle"] = { Id = "crest_moon", Rarity = "Mythic", Role = "Tank", Weight = 945 },
		["Twin Dragon Sovereign"] = { Id = "crest_twin", Rarity = "Mythic", Role = "Support", Weight = 945 },
	},
}

local RARE_RARITIES = {
	Divine = true,
	Secret = true,
	Limited = true,
}

local ICON_SPRITES = {
	gems = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 0, RectOffsetY = 120, RectSizeX = 96, RectSizeY = 96 },
	ore = { AssetId = "rbxassetid://101598483048265", RectOffsetX = 198, RectOffsetY = 33, RectSizeX = 32, RectSizeY = 32 },
	crests = { AssetId = "rbxassetid://102192636377134", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 },
	mythic = { AssetId = "rbxassetid://77068256854683", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 },
	scrolls = { AssetId = "rbxassetid://115387356502135", RectOffsetX = 194, RectOffsetY = 0, RectSizeX = 96, RectSizeY = 96 },
	eggs = { AssetId = "rbxassetid://102529259639265", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 },
	power = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 68, RectOffsetY = 51, RectSizeX = 16, RectSizeY = 16 },
	level = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 119, RectOffsetY = 51, RectSizeX = 16, RectSizeY = 16 },
	story = { AssetId = "rbxassetid://119876249773268", RectOffsetX = 97, RectOffsetY = 97, RectSizeX = 96, RectSizeY = 96 },
	wave = { AssetId = "rbxassetid://119876249773268", RectOffsetX = 194, RectOffsetY = 97, RectSizeX = 96, RectSizeY = 96 },
	bag = { AssetId = "rbxassetid://129369162524053", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 },
}

local ScriptStorage = {
	Running = true,
	IconSprites = ICON_SPRITES,
	InventorySummary = { Heroes = {}, Pets = {}, Gear = {} },
	AdapterBound = false,
	MappedRemoteCount = 0,
	TotalRemoteTarget = 0,
	CurrentTask = "Initializing LENNOX Kaitun...",
	SubTask = "Scanning RollBrawl HUD & Remotes...",
	ControllerName = "BootLoader",
	PlayerData = {
		Level = 1,
		Power = 0,
		VIP = false,
		Gems = 0,
		PaidGems = 0,
		StartGems = nil,
		SessionGemsEarned = 0,
		LastObservedGems = nil,
		Ore = 0,
		CrestTokens = 0,
		MythicTokens = 0,
		Scrolls = { l = 0, m = 0, s = 0 },
		BestStoryText = "1-1",
		InGamePlaytime = 0,
		ActiveFood = "None",
		WaveBanner = "Wave 1",
		BestWave = 0,
		CurrentWave = 1,
		TutorialStep = 0,
		ActiveInstance = "Infinite",
		WorldBossTimerText = "",
		TutorialActive = false,
		TutorialCompleted = false,
		SecretBossModalOpen = false,
		TeamFellModalOpen = false,
	},
	LiveSnapshot = nil,
	PendingRareAlerts = {},
	RedeemedCodes = {},
	OwnedHeroes = {},
	EquippedTeam = {},
	BagHeroItems = {},
	OwnedPets = {},
	EquippedPet = "None",
	EquippedPetSprite = nil,
	PetEggsCount = 0,
	BeastEggsCount = 0,
	WinterEggsCount = 0,
	OwnedGear = {},
	RareDropsSession = {},
	KnownRareFingerprints = {},
	BaselineSnapshotDone = false,
	Stats = {
		SummonsDone = 0,
		Wins = 0,
		Losses = 0,
		LastWinClock = -9999,
		LastLossClock = -9999,
		ActiveTaskLabel = nil,
		EggsHatched = 0,
		SecretBossFights = 0,
		SecretBossActive = false,
		LastSecretBossEngageClock = -9999,
		LastSecretBossHpRatio = nil,
		LastActiveBossHpRatio = nil,
		LastBeastRushAttempt = 0,
		LastRaidFailClock = -9999,
		LastRushFailClock = -9999,
		ActiveRaidBossKey = nil,
		ActiveRaidDiffId = nil,
		ActiveStoryKey = nil,
		ActiveElemBossKey = nil,
		TargetPowerGates = {},
		CurrentTeamSig = "",
		RaidFailBlocks = {},
		ClearedRaidTiers = {},
		LastStoryFailClock = -9999,
		LastPixelmasClock = -9999,
		LastDailyClaim = -9999,
		LastSettingsSync = -9999,
		ProbedServer3x = false,
		LastInfiniteTipDismiss = 0,
		LastOfflineDismiss = 0,
		LastGroupClaimAttempt = -9999,
		HybridModePhase = "Infinite",
		HybridPhaseRuns = 0,
		CycleLastTickClock = nil,
		PrevActiveInstance = "Infinite",
		InfActiveSeconds = 0,
		InfPeakWave = 0,
		InfStallSeconds = 0,
		LastInfDuration = 300,
		RaidActiveSeconds = 0,
		RaidMainRunCounter = 0,
		LastGuildTavernCheck = -9999,
		GuildBossReady = false,
		LastSummonClock = -9999,
		LastSummonPullCount = 10,
		LastHeroManageClock = -9999,
		LastPetManageClock = -9999,
		LastCrestRollClock = -9999,
		CrestRoundRobinIdx = 1,
		CrestBatchActive = false,
		ProbedBulkCrest = false,
		BulkCrestSupported = false,
		LastCookClock = -9999,
		LastGearManageClock = -9999,
		FoundationStage = nil,
		CrestBurstHero = nil,
		CrestBurstStartTokens = 0,
		CrestBurstSteps = 0,
		LastCrestSkipSync = -9999,
		ReforgeRoundRobinIdx = 1,
		ReforgeBurstGearId = nil,
		ReforgeBurstTarget = nil,
		ReforgeBurstStartOre = 0,
		ReforgeBurstOreSpent = 0,
		LastCombatActionClock = 0,
		LastWorldBossViewClock = 0,
		LastAutoKeepSync = -9999,
		WorldBossDead = false,
		WorldBossEpoch = -1,
		GearEquipOrder = nil,
		LastFocusedFoeId = nil,
		SummonStatusHint = "",
		ToldSecrets = {},
		LastArenaActionClock = -9999,
		ArenaSeasonOpened = false,
		GuildBossTriesLeft = 0,
		GuildLevel = 0,
		GuildSeasonLocks = nil,
		LastDailyVipXpDay = -1,
		LastExchangeClock = -9999,
		LastExchangeGuideClock = -9999,
		LastExchangeRefreshClock = -9999,
		ExchangePlacedClocks = {},
	},
	ExchangeRawQuotes = nil,
}

local function FormatStoryStage(stageNum)
	local s = math.max(1, math.floor(tonumber(stageNum) or 1))
	return string.format("%d-%d", math.floor((s - 1) / 5) + 1, ((s - 1) % 5) + 1)
end

local function SetTask(mainText, controllerName, subText)
	if mainText and ScriptStorage.CurrentTask ~= mainText then
		ScriptStorage.CurrentTask = mainText
		DebugLog("TASK", "[" .. tostring(controllerName or ScriptStorage.ControllerName) .. "] " .. mainText)
	end
	if controllerName then
		ScriptStorage.ControllerName = controllerName
	end
	if subText then
		ScriptStorage.SubTask = subText
	end
end

local REMOTE_MAP = {
	Tutorial = { ExactPath = "Remotes.Tutorial" },
	RedeemCode = { ExactPath = "Remotes.Code" },
	ClaimReward = { ExactPath = "Remotes.Claim" },
	ClaimDailyVipXP = { ExactPath = "Remotes.ClaimDailyVipXP" },
	GuildBoard = { ExactPath = "Remotes.Board" },
	Guild = { ExactPath = "Remotes.Guild" },
	CookFood = { ExactPath = "Remotes.Ramen" },
	SetTeam = { ExactPath = "Remotes.SetTeam" },
	TeamSlot = { ExactPath = "Remotes.TeamSlot" },
	TeamSave = { ExactPath = "Remotes.TeamSave" },
	LevelUpHero = { ExactPath = "Remotes.Level" },
	AwakenHero = { ExactPath = "Remotes.Evolve" },
	Bond = { ExactPath = "Remotes.Bond" },
	SkillAction = { ExactPath = "Remotes.Skill" },
	SummonHero = { ExactPath = "Remotes.Roll" },
	SecretTold = { ExactPath = "Remotes.SecretTold" },
	PetAction = { ExactPath = "Remotes.Pet" },
	RollCrest = { ExactPath = "Remotes.Crest" },
	GearAction = { ExactPath = "Remotes.Gear" },
	StoryAction = { ExactPath = "Remotes.Story" },
	RaidAction = { ExactPath = "Remotes.Raid" },
	RushAction = { ExactPath = "Remotes.Rush" },
	ElemRushAction = { ExactPath = "Remotes.Elem" },
	DungeonAction = { ExactPath = "Remotes.Dungeon" },
	WorldBossAction = { ExactPath = "Remotes.WorldBoss" },
	SecretBossAction = { ExactPath = "Remotes.Secret" },
	ReviveAction = { ExactPath = "Remotes.Revive" },
	TavernAction = { ExactPath = "Remotes.Tavern" },
	TokenShopAction = { ExactPath = "Remotes.TokenShop" },
	ArenaAction = { ExactPath = "Remotes.Arena" },
	ArenaSeason = { ExactPath = "Remotes.ArenaSeason" },
	AuctionAction = { ExactPath = "Remotes.Auction" },
	ExchangePlace = { ExactPath = "Remotes.Exchange/Place" },
	ExchangeGuide = { ExactPath = "Remotes.Exchange/Guide" },
	ExchangeCollect = { ExactPath = "Remotes.Exchange/Collect" },
	ExchangeCancel = { ExactPath = "Remotes.Exchange/Cancel" },
	ExchangeRefresh = { ExactPath = "Remotes.Exchange/Refresh" },
	GiftAction = { ExactPath = "Remotes.Gift" },
	TradeAction = { ExactPath = "Remotes.Trade" },
	TradeEvent = { ExactPath = "Remotes.TradeEv" },
	PixelmasClaim = { ExactPath = "Remotes.PixelmasClaim" },
	PixelmasBuy = { ExactPath = "Remotes.PixelmasBuy" },
	PixelmasCrystal = { ExactPath = "Remotes.PixelmasCrystal" },
	PixelmasGift = { ExactPath = "Remotes.PixelmasGift" },
	PixelmasStamp = { ExactPath = "Remotes.PixelmasStamp" },
	TargetEvent = { ExactPath = "Remotes.Target" },
	GearAbilityEvent = { ExactPath = "Remotes.GearAbility" },
	CastSpecial = { ExactPath = "Remotes.Special" },
	BattleEvent = { ExactPath = "Remotes.Battle" },
	SettingEvent = { ExactPath = "Remotes.Setting" },
	ReadyEvent = { ExactPath = "Remotes.Ready" },
}

local ResolvedRemotes = {}

local function BuildRemoteIndex()
	local lookup = {}
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	if remotesFolder then
		for _, inst in ipairs(remotesFolder:GetChildren()) do
			if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
				lookup["remotes." .. string.lower(inst.Name)] = inst
				lookup[string.lower(inst.Name)] = inst
			end
		end
	end
	for _, inst in ipairs(ReplicatedStorage:GetDescendants()) do
		if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
			local rel = inst:GetFullName():gsub("^ReplicatedStorage%.", "")
			lookup[string.lower(rel)] = inst
		end
	end

	local mapped = 0
	local total = 0
	for actionKey, spec in pairs(REMOTE_MAP) do
		total = total + 1
		local hit = spec.ExactPath and lookup[string.lower(spec.ExactPath)] or nil
		if hit then
			ResolvedRemotes[actionKey] = hit
			mapped = mapped + 1
		end
	end

	ScriptStorage.MappedRemoteCount = mapped
	ScriptStorage.TotalRemoteTarget = total
	ScriptStorage.AdapterBound = (mapped > 0)
	DebugLog("ADAPTER", string.format("Bound %d/%d real ReplicatedStorage.Remotes endpoints", mapped, total))
end

local function InvokeGameAction(actionKey, ...)
	local remote = ResolvedRemotes[actionKey]
	if not remote then
		BuildRemoteIndex()
		remote = ResolvedRemotes[actionKey]
	end
	if not remote then
		return false, "Missing remote " .. tostring(actionKey)
	end
	local args = { ... }
	local argCount = select("#", ...)
	if remote:IsA("RemoteFunction") then
		local ok, res, res2, res3, res4 = pcall(function()
			return remote:InvokeServer(table.unpack(args, 1, argCount))
		end)
		if ok and type(res) == "table" and res.ok == false and res.msg ~= nil then
			local subCmd = tostring(args[1] or "")
			local msgLow = string.lower(tostring(res.msg))
			if subCmd ~= "group" and not msgLow:find("already", 1, true) and not msgLow:find("cooldown", 1, true) and not msgLow:find("wait", 1, true) then
				DebugLogEvery("rem." .. tostring(actionKey) .. "." .. subCmd, "WARN", string.format("Remote %s(%s) refused: %s", tostring(actionKey), subCmd, tostring(res.msg)), 30)
			end
		end
		return ok, res, res2, res3, res4
	elseif remote:IsA("RemoteEvent") then
		local ok, err = pcall(function()
			remote:FireServer(table.unpack(args, 1, argCount))
		end)
		return ok, err
	end
	return false, "Invalid remote type"
end

local GameImageCache = {}
local function GetGameSpriteAsset(imageKey)
	if not imageKey or imageKey == "" then
		return nil
	end
	if GameImageCache[imageKey] ~= nil then
		return GameImageCache[imageKey] or nil
	end
	local imagesFolder = ReplicatedStorage:FindFirstChild("Images")
	if imagesFolder then
		local valObj = imagesFolder:FindFirstChild(imageKey)
		if valObj and valObj:IsA("StringValue") and #valObj.Value > 0 then
			GameImageCache[imageKey] = valObj.Value
			return valObj.Value
		end
	end
	GameImageCache[imageKey] = false
	return nil
end

local function ParseNumericText(raw)
	if type(raw) == "number" then
		return math.floor(raw)
	end
	if type(raw) ~= "string" then
		return nil
	end
	local cleaned = raw:gsub(",", ""):gsub("%s+", "")
	local num, suffix = cleaned:match("^(%-?[%d%.]+)([KkMmBb]?)$")
	if not num then
		return nil
	end
	local val = tonumber(num)
	if not val then
		return nil
	end
	local s = string.upper(suffix or "")
	if s == "K" then
		val = val * 1e3
	elseif s == "M" then
		val = val * 1e6
	elseif s == "B" then
		val = val * 1e9
	end
	return math.floor(val)
end

local DataBridgeModules = nil

local function SafeRequireModule(inst)
	if not inst or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function SafeFnCall(fn, ...)
	if type(fn) ~= "function" then
		return false, nil
	end
	local args = { ... }
	local argCount = select("#", ...)
	return pcall(function()
		return fn(table.unpack(args, 1, argCount))
	end)
end

local function SafeFnResult(fn, ...)
	local ok, res = SafeFnCall(fn, ...)
	if ok then
		return res
	end
	return nil
end

local BypassPassHook = false

local function InitDataBridgeModules()
	DataBridgeModules = DataBridgeModules or {}
	local mods = DataBridgeModules
	local pkgs = ReplicatedStorage:FindFirstChild("Packages")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local client = ReplicatedStorage:FindFirstChild("Client")
	local screens = client and client:FindFirstChild("Screens") or nil
	local function ensureMod(key, folder, childName)
		if mods[key] == nil and folder then
			local target = folder:FindFirstChild(childName)
			if not target and folder == client and screens then
				target = screens:FindFirstChild(childName)
			end
			mods[key] = SafeRequireModule(target)
		end
	end
	ensureMod("ReplicatorClient", pkgs, "ReplicatorClient")
	ensureMod("Assets", client, "Assets")
	ensureMod("BattleClock", client, "BattleClock")
	ensureMod("ClientPlayerData", client, "PlayerData")
	ensureMod("MoreUI", client, "MoreUI")
	ensureMod("BannerUI", client, "BannerUI")
	ensureMod("BannerScenes", client, "BannerScenes")
	ensureMod("PixelEffects", client, "PixelEffects")
	ensureMod("ShopUI", client, "ShopUI")
	ensureMod("ClientUI", client, "UI")
	ensureMod("ClientField", client, "Field")
	ensureMod("Passives", shared, "Passives")
	ensureMod("Mail", shared, "Mail")
	ensureMod("TokenShop", shared, "TokenShop")
	ensureMod("ArenaSeason", shared, "ArenaSeason")
	ensureMod("Defs", shared, "Defs")
	ensureMod("Balance", shared, "Balance")
	ensureMod("Meta", shared, "Meta")
	ensureMod("ItemIndex", shared, "ItemIndex")
	ensureMod("Equip", shared, "Equip")
	ensureMod("Pets", shared, "Pets")
	ensureMod("Crests", shared, "Crests")
	ensureMod("Ramen", shared, "Ramen")
	ensureMod("Story", shared, "Story")
	ensureMod("Raid", shared, "Raid")
	ensureMod("BossRush", shared, "BossRush")
	ensureMod("ElemRush", shared, "ElemRush")
	ensureMod("WorldBoss", shared, "WorldBoss")
	ensureMod("Bond", shared, "Bond")
	ensureMod("Tavern", shared, "Tavern")
	ensureMod("SkillTree", shared, "SkillTree")
	ensureMod("Elements", shared, "Elements")
	ensureMod("Guild", shared, "Guild")
	ensureMod("CrownPerks", shared, "CrownPerks")
	ensureMod("Pixelmas", shared, "Pixelmas")
	ensureMod("ServerClock", shared, "ServerClock")
	ensureMod("ExchangeContract", shared, "ExchangeContract")
	ensureMod("ExchangeItems", shared, "ExchangeItems")
	ensureMod("ExchangeFlags", shared, "ExchangeFlags")
	ensureMod("ExchangeGuidePrices", shared, "ExchangeGuidePrices")
	ensureMod("ExchangeUI", client, "ExchangeUI")
	ensureMod("TradeItems", shared, "TradeItems")
	return mods
end

local SpriteDescriptorCache = {}
local function ResolveSpriteDescriptor(Assets, candidates)
	if type(candidates) == "string" then
		candidates = { candidates }
	end
	if type(candidates) ~= "table" then
		return nil
	end
	for _, key in ipairs(candidates) do
		if type(key) == "string" and #key > 0 then
			if SpriteDescriptorCache[key] ~= nil then
				if SpriteDescriptorCache[key] ~= false then
					return SpriteDescriptorCache[key]
				end
			else
				local desc = nil
				if Assets and type(Assets.Sprite) == "function" then
					local okSp, sp = SafeFnCall(Assets.Sprite, key)
					if okSp and type(sp) == "table" then
						local rawId = sp.img or sp.id or sp.asset or sp.Image
						if type(rawId) == "string" and #rawId > 0 then
							local assetStr = rawId
							if not assetStr:find("^rbxassetid://") and not assetStr:find("^rbxthumb://") then
								local resolved = GetGameSpriteAsset(assetStr)
								if not resolved and type(Assets.Id) == "function" then
									local okId, aid = SafeFnCall(Assets.Id, assetStr)
									if okId and type(aid) == "string" and #aid > 0 then
										resolved = aid
									end
								end
								assetStr = resolved or assetStr
							end
							if assetStr:find("^rbxassetid://") or assetStr:find("^rbxthumb://") then
								desc = {
									AssetId = assetStr,
									RectOffsetX = tonumber(sp.x or sp.rx) or 0,
									RectOffsetY = tonumber(sp.y or sp.ry) or 0,
									RectSizeX = tonumber(sp.w or sp.rw) or 0,
									RectSizeY = tonumber(sp.h or sp.rh) or 0,
								}
							end
						end
					end
				end
				if not desc then
					local aid = nil
					if Assets and type(Assets.Id) == "function" then
						local okId, idVal = SafeFnCall(Assets.Id, key)
						if okId and type(idVal) == "string" and #idVal > 0 then
							aid = idVal
						end
					end
					if not aid then
						aid = GetGameSpriteAsset(key)
					end
					if aid and #aid > 0 then
						desc = { AssetId = aid, RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 }
					end
				end
				SpriteDescriptorCache[key] = desc or false
				if desc then
					return desc
				end
			end
		end
	end
	return nil
end

local function ReadReplicaPlayerData(repClient)
	if type(repClient) ~= "table" or type(repClient.get) ~= "function" then
		return nil
	end
	local ok, pdObj = pcall(repClient.get, "PlayerData")
	if ok and type(pdObj) == "table" and type(pdObj.Data) == "table" then
		return pdObj.Data
	end
	if debug and type(debug.getupvalues) == "function" then
		local okUp, ups = pcall(debug.getupvalues, repClient.get)
		if okUp and type(ups) == "table" then
			for _, v in pairs(ups) do
				if type(v) == "table" and type(v.PlayerData) == "table" and type(v.PlayerData.Data) == "table" then
					return v.PlayerData.Data
				end
			end
		end
	end
	return nil
end

local function BuildPriorityLookup(list)
	local map = {}
	if type(list) == "table" then
		for idx, name in ipairs(list) do
			map[string.lower(tostring(name))] = idx
		end
	end
	return map
end

local function GradeTierScore(tierId)
	local t = string.upper(tostring(tierId or ""))
	if t == "X" then
		return 7
	elseif t == "S+" then
		return 6
	elseif t == "S" then
		return 5
	elseif t == "A" then
		return 4
	elseif t == "B" then
		return 3
	elseif t == "C" then
		return 2
	elseif t == "D" then
		return 1
	end
	return 0
end

local function RegisterRareFingerprint(fingerprint, category, name, rarity)
	if not RARE_RARITIES[rarity] then
		return
	end
	if ScriptStorage.KnownRareFingerprints[fingerprint] then
		return
	end
	ScriptStorage.KnownRareFingerprints[fingerprint] = true
	if ScriptStorage.BaselineSnapshotDone and os.clock() >= (tonumber(ScriptStorage.Stats.SuppressRareDropUntil) or 0) then
		local rec = {
			Category = category,
			Name = name,
			Rarity = rarity,
			Timestamp = os.date("%H:%M:%S"),
		}
		table.insert(ScriptStorage.RareDropsSession, rec)
		table.insert(ScriptStorage.PendingRareAlerts, rec)
		DebugLog("DROP", string.format("NEW RARE DROP: [%s] %s (%s)", rarity, name, category))
	end
end

local function RecordTargetPowerGate(gateKey, powerAtFail, bossHpRatio, teamSig)
	if type(gateKey) ~= "string" or #gateKey == 0 then
		return
	end
	local basePwr = math.max(1, math.floor(tonumber(powerAtFail) or (ScriptStorage.PlayerData and ScriptStorage.PlayerData.Power) or 1))
	local mult = 1.09
	if type(bossHpRatio) == "number" and bossHpRatio > 0 and bossHpRatio <= 1 then
		if bossHpRatio <= 0.15 then
			mult = 1.04
		elseif bossHpRatio <= 0.35 then
			mult = 1.09
		elseif bossHpRatio <= 0.60 then
			mult = 1.15
		else
			mult = 1.22
		end
	end
	local reqPwr = math.max(basePwr + 500, math.floor(basePwr * mult + 0.5))
	ScriptStorage.Stats.TargetPowerGates[gateKey] = {
		RequiredPower = reqPwr,
		PowerAtFail = basePwr,
		BossHpLeft = bossHpRatio,
		TeamSig = tostring(teamSig or ScriptStorage.Stats.CurrentTeamSig or ""),
	}
	DebugLog("GATE", string.format("PowerGate set for %s: Power=%d -> Need >= %d (BossHP=%s)",
		gateKey, basePwr, reqPwr, type(bossHpRatio) == "number" and (tostring(math.floor(bossHpRatio * 100 + 0.5)) .. "%") or "unknown"))
end

local function ClearTargetPowerGate(gateKey)
	if type(gateKey) == "string" and #gateKey > 0 then
		ScriptStorage.Stats.TargetPowerGates[gateKey] = nil
	end
end

local function IsTargetPowerGated(gateKey, curPower, curTeamSig)
	if type(gateKey) ~= "string" or #gateKey == 0 then
		return false
	end
	local g = ScriptStorage.Stats.TargetPowerGates[gateKey]
	if type(g) ~= "table" then
		return false
	end
	local pwr = math.floor(tonumber(curPower) or 0)
	local sig = tostring(curTeamSig or ScriptStorage.Stats.CurrentTeamSig or "")
	if pwr >= (tonumber(g.RequiredPower) or 0) then
		ScriptStorage.Stats.TargetPowerGates[gateKey] = nil
		DebugLog("GATE", string.format("PowerGate OPENED for %s (Power %d >= %d)", gateKey, pwr, tonumber(g.RequiredPower) or 0))
		return false
	end
	if #sig > 0 and #tostring(g.TeamSig or "") > 0 and sig ~= g.TeamSig and pwr >= math.floor((tonumber(g.PowerAtFail) or 0) * 1.02) then
		ScriptStorage.Stats.TargetPowerGates[gateKey] = nil
		DebugLog("GATE", string.format("PowerGate OPENED for %s (Squad upgraded & Power=%d)", gateKey, pwr))
		return false
	end
	return true
end

local function EstimateEffectivePowerForBoss(basePower, bossKey, teamHeroObjs, Elements, RaidMod)
	local pwr = tonumber(basePower) or 0
	if pwr <= 0 or type(teamHeroObjs) ~= "table" or #teamHeroObjs == 0 then
		return pwr
	end
	local bossElem = nil
	if Elements then
		if type(Elements.Of) == "function" then
			local okBe, be = SafeFnCall(Elements.Of, bossKey)
			if okBe and type(be) == "string" and #be > 0 then
				bossElem = be
			end
		end
		if not bossElem and type(Elements.Foes) == "table" and type(Elements.Foes[bossKey]) == "string" then
			bossElem = Elements.Foes[bossKey]
		end
	end
	if not bossElem and bossKey == "krampus" and RaidMod and type(RaidMod.Bosses) == "table" and type(RaidMod.Bosses.krampus) == "table" then
		if type(RaidMod.Bosses.krampus.element) == "string" then
			bossElem = RaidMod.Bosses.krampus.element
		end
	end

	local hasTank, hasHealSup = false, false
	local elemSum, elemCount = 0, 0
	for _, h in ipairs(teamHeroObjs) do
		if type(h) == "table" then
			if h.Class == "tank" then
				hasTank = true
			elseif h.Class == "healer" or h.Class == "support" then
				hasHealSup = true
			end
			if bossElem and Elements and type(Elements.Of) == "function" and type(Elements.Mult) == "function" then
				local okHe, hElem = SafeFnCall(Elements.Of, h.Key)
				if okHe and type(hElem) == "string" and #hElem > 0 then
					local okO, offM = SafeFnCall(Elements.Mult, hElem, bossElem)
					local okD, defM = SafeFnCall(Elements.Mult, bossElem, hElem)
					local om = (okO and tonumber(offM)) or 1.0
					local dm = (okD and tonumber(defM)) or 1.0
					local hFactor = 1.0
					if om >= 1.5 and dm <= 0.75 then
						hFactor = 1.28
					elseif om >= 1.5 and dm >= 1.5 then
						hFactor = 1.06
					elseif om <= 0.75 and dm >= 1.5 then
						hFactor = 0.72
					end
					elemSum = elemSum + hFactor
					elemCount = elemCount + 1
				end
			end
		end
	end
	local elemFactor = (elemCount > 0) and math.clamp(elemSum / elemCount, 0.75, 1.25) or 1.0
	local roleFactor = (hasTank and hasHealSup) and 1.04 or ((hasTank or hasHealSup) and 1.00 or 0.90)
	return math.floor(pwr * elemFactor * roleFactor + 0.5)
end

local function RunDataBridgeSnapshot()
	local M = InitDataBridgeModules()
	local data = ReadReplicaPlayerData(M.ReplicatorClient)
	if type(data) ~= "table" then
		return false
	end

	local Defs = M.Defs
	local Assets = M.Assets
	local BattleClock = M.BattleClock
	local TokenShop = M.TokenShop
	local ArenaSeason = M.ArenaSeason
	local Guild = M.Guild
	local Balance = M.Balance
	local Meta = M.Meta
	local ItemIndex = M.ItemIndex
	local Equip = M.Equip
	local Pets = M.Pets
	local Crests = M.Crests
	local Ramen = M.Ramen
	local Story = M.Story
	local Raid = M.Raid
	local Elements = M.Elements
	local BossRush = M.BossRush
	local ElemRush = M.ElemRush
	local WorldBoss = M.WorldBoss
	local Bond = M.Bond
	local Tavern = M.Tavern
	local SkillTree = M.SkillTree
	local Pixelmas = M.Pixelmas
	local ServerClock = M.ServerClock
	local ExchangeContract = M.ExchangeContract
	local ExchangeItems = M.ExchangeItems
	local ExchangeFlags = M.ExchangeFlags
	local ExchangeGuidePrices = M.ExchangeGuidePrices
	local ExchangeUI = M.ExchangeUI

	pcall(function()
		if type(Defs) == "table" then
			Defs.BetweenWaves = 0
			Defs.HealBetween = 0
			Defs.CutIn = 0
			Defs.AfkDue = function() return false end
		end
		if type(BattleClock) == "table" then
			if not BattleClock.__lennox50x then
				local origSet = type(BattleClock.set) == "function" and BattleClock.set or nil
				BattleClock.__lennox50x = true
				BattleClock.set = function(a1)
					if origSet then
						pcall(origSet, a1)
					end
					BattleClock.speed = 50
					BattleClock.k = 50
					if M.ClientUI and type(M.ClientUI.ShowSpeed) == "function" then
						pcall(M.ClientUI.ShowSpeed, 50)
					end
				end
				BattleClock.wait = function(a1)
					local dur = (tonumber(a1) or 0) / 50
					if dur <= 0 then
						return 0
					end
					return task.wait(dur) * 50
				end
				BattleClock.delay = function(a1, a2, ...)
					local dur = math.max(0, (tonumber(a1) or 0) / 50)
					return task.delay(dur, a2, ...)
				end
			end
			if BattleClock.k ~= 50 or BattleClock.speed ~= 50 then
				if type(BattleClock.set) == "function" then
					pcall(BattleClock.set, 50)
				end
				BattleClock.speed = 50
				BattleClock.k = 50
			end
			if M.ClientUI and type(M.ClientUI.ShowSpeed) == "function" then
				pcall(M.ClientUI.ShowSpeed, 50)
			end
		end
	end)

	local srvNow = (ServerClock and type(ServerClock.Now) == "function" and tonumber(SafeFnResult(ServerClock.Now))) or 0
	local now = math.max(srvNow, tonumber(data.now) or 0, os.time())
	local pd = ScriptStorage.PlayerData

	local function RunBridgeSection(secName, fn)
		local okSec, errSec = pcall(fn)
		if not okSec then
			DebugLogEvery("bridge." .. tostring(secName), "WARN", "DataBridge [" .. tostring(secName) .. "] error: " .. tostring(errSec), 30)
		end
	end

	local livePower = tonumber(LocalPlayer:GetAttribute("Power")) or 0
	if Balance and type(Balance.TeamPower) == "function" then
		local okP, calcP = SafeFnCall(Balance.TeamPower, data)
		if okP and type(calcP) == "number" and calcP > livePower then
			livePower = math.floor(calcP)
		end
	end

	local snap = {
		Ready = true,
		Now = now,
		Tut = tonumber(data.tut) or 0,
		Level = tonumber(data.level) or tonumber(LocalPlayer:GetAttribute("Level")) or pd.Level,
		Power = livePower,
		Gems = tonumber(data.gems) or 0,
		PaidGems = tonumber(data.paidGems) or 0,
		Ore = tonumber(data.ore) or 0,
		CrestTokens = tonumber(data.crestTokens) or 0,
		MythicTokens = tonumber(data.mythicTokens) or 0,
		ReviveTokens = tonumber(data.reviveTokens) or 0,
		Wave = tonumber(data.wave) or 1,
		BestWave = tonumber(data.best) or 0,
		WbBags = tonumber(data.wbBags) or 0,
		LootBags = tonumber(data.lootBags) or 0,
		ElemKeys = tonumber(data.elemKeys) or 0,
		Speed = tonumber(data.speed) or 1,
		Auto = (data.auto == true),
		StoryAuto = data.storyAuto,
		RaidAuto = (data.raidAuto == true),
		GuildId = tostring(data.guild or ""),
		GuildAsk = tostring(data.guildAsk or ""),
		TokenShopBuys = {},
		SecretNewsKeys = {},
		ArenaSeasonInfo = nil,
		PassOwn = {},
		Opts = {},
		CrestSkip = {},
		Scrolls = {
			s = tonumber(type(data.scrolls) == "table" and data.scrolls.s) or 0,
			m = tonumber(type(data.scrolls) == "table" and data.scrolls.m) or 0,
			l = tonumber(type(data.scrolls) == "table" and data.scrolls.l) or 0,
		},
		Codes = {},
		ClaimableMilestones = {},
		ClaimableItemIndexes = {},
		PendingDupes = {},
		BagSecretStacks = {},
		AwakenCandidates = {},
		LevelCandidates = {},
		CurrentTeam4 = {},
		BestTeam4 = {},
		NeedTeamUpdate = false,
		PetsToLock = {},
		PetsToUnlock = {},
		PetsToSell = {},
		GearToLock = {},
		GearEquipOps = {},
		MealsInBag = {},
		CookableMeals = {},
		TavernCollectSlots = {},
		MailClaimIds = {},
		TeamEntityIds = {},
		ReadyGearCasts = {},
		FocusTargetId = nil,
		WinterEggs = 0,
		BestPetCharmUpgrade = nil,
		TeamSig = "",
		Pixelmas = nil,
		Exchange = nil,
		ExchangeGemReserve = 0,
		ExchangeGoalLabel = "",
		FoundationStage = 1,
		InFoundationFinalSummon = false,
		AllMainTeamMaxLevel = false,
		DesiredCrestSkip = nil,
		FoundationMythicCount = 0,
		GearUpgradeSteps = 0,
		TradeOk = (data.tradeOk ~= false),
		PaidOk = (data.paidOk == true),
		TradeVerifyBlocked = (type(data.verify) == "table" and data.verify.Trade == true),
		GearBagCount = 0,
		GearBagCap = 360,
		GearBagFree = 360,
		PetBagCount = 0,
		PetBagCap = 200,
		PetBagFree = 200,
		KeepWbBag = false,
		KeepLootBag = false,
		KeepPetEgg = false,
		KeepBeastEgg = false,
		KeepWinterEgg = false,
		KeepCharmCapsule = false,
		KeepMythicToken = false,
		TradePlan = nil,
	}

	snap.RawPassOwn = {}
	if type(data.passOwn) == "table" then
		for k, v in pairs(data.passOwn) do
			local owned = (v == true)
			snap.RawPassOwn[tostring(k)] = owned
			snap.PassOwn[tostring(k)] = owned
		end
	end

	if Config.General.UnlockAllGamepasses then
		pcall(function()
			local ALL_PASS_KEYS = { "vip", "speed", "bag", "petbag", "autoskip", "drops", "instantcrest" }
			for _, pk in ipairs(ALL_PASS_KEYS) do
				snap.PassOwn[pk] = true
			end
			local firstHook = false
			if type(Defs) == "table" and not Defs.__lennoxPassHooked then
				Defs.__lennoxPassHooked = true
				firstHook = true
				local origHasPass = Defs.HasPass
				Defs.HasPass = function(tbl, key)
					if Config.General.UnlockAllGamepasses and not BypassPassHook and tbl ~= nil and key ~= nil then
						return true
					end
					return origHasPass and origHasPass(tbl, key) or false
				end
			end
			if M.ClientPlayerData and type(M.ClientPlayerData.Get) == "function" then
				local visData = M.ClientPlayerData.Get()
				if type(visData) == "table" and visData ~= data then
					visData.passOwn = type(visData.passOwn) == "table" and visData.passOwn or {}
					for _, pk in ipairs(ALL_PASS_KEYS) do
						visData.passOwn[pk] = true
					end
					if type(Defs) == "table" and type(Defs.Passes) == "table" then
						local pIds = {}
						for _, gp in ipairs(Defs.Passes) do
							if type(gp) == "table" and tonumber(gp.id) and tonumber(gp.id) > 0 then
								table.insert(pIds, tonumber(gp.id))
							end
						end
						if #pIds > 0 then
							visData.passes = pIds
						end
					end
					visData.opts = type(visData.opts) == "table" and visData.opts or {}
					visData.opts.skipSummon = true
					visData.opts.hideSummon = true
				end
			end
			LocalPlayer:SetAttribute("VIP", true)
			if Config.General.AutoFarm then
				for _, bMod in ipairs({ M.BannerUI, M.BannerScenes }) do
					if type(bMod) == "table" and not bMod.__lennoxFastCutscene then
						bMod.__lennoxFastCutscene = true
						bMod.PlayTeamUp = function() end
						bMod.MythicIntro = function() end
						bMod.CrownSeal = function() end
						if type(bMod.DivineIntro) == "function" then bMod.DivineIntro = function() end end
						if type(bMod.ClockIntro) == "function" then bMod.ClockIntro = function() end end
						if type(bMod.EmperorIntro) == "function" then bMod.EmperorIntro = function() end end
						if type(bMod.HeartIntro) == "function" then bMod.HeartIntro = function() end end
					end
				end
			end
			if firstHook then
				if M.ClientUI and type(M.ClientUI.RefreshAutoSkip) == "function" then
					pcall(M.ClientUI.RefreshAutoSkip)
				end
				if M.ShopUI and type(M.ShopUI.Refresh) == "function" then
					pcall(M.ShopUI.Refresh)
				end
			end
		end)
	end

	if Config.BoostFps then
		if M.PixelEffects then
			if type(M.PixelEffects.SetOpts) == "function" then
				pcall(M.PixelEffects.SetOpts, { shake = false, nums = false, fx = 1, flash = false })
			end
			if not M.PixelEffects.__lennoxFpsStripped then
				M.PixelEffects.__lennoxFpsStripped = true
				for _, fnName in ipairs({ "Shake", "Dim", "Tint" }) do
					local origFn = M.PixelEffects[fnName]
					if type(origFn) == "function" then
						M.PixelEffects[fnName] = function(...)
							if Config.BoostFps then return end
							return origFn(...)
						end
					end
				end
			end
		end
		if M.ClientField and not M.ClientField.__lennoxFpsStripped then
			M.ClientField.__lennoxFpsStripped = true
			for _, fnName in ipairs({ "ReadyAura", "WindUp", "Lunge" }) do
				local origFn = M.ClientField[fnName]
				if type(origFn) == "function" then
					M.ClientField[fnName] = function(...)
						if Config.BoostFps then return end
						return origFn(...)
					end
				end
			end
		end
	end
	if type(data.opts) == "table" then
		for k, v in pairs(data.opts) do
			snap.Opts[tostring(k)] = v
		end
	end
	if type(data.crestSkip) == "table" then
		for i = 1, 5 do
			snap.CrestSkip[i] = (data.crestSkip[i] == true)
		end
	end
	if type(data.codes) == "table" then
		for k, v in pairs(data.codes) do
			if v then
				local up = string.upper(tostring(k))
				snap.Codes[up] = true
				ScriptStorage.RedeemedCodes[up] = true
			end
		end
	end

	pd.Level = snap.Level
	pd.Power = snap.Power
	pd.VIP = (snap.PassOwn.vip == true) or (LocalPlayer:GetAttribute("VIP") == true)
	pd.Gems = snap.Gems
	pd.PaidGems = snap.PaidGems
	if pd.StartGems == nil then
		pd.StartGems = snap.Gems
	end
	if pd.LastObservedGems ~= nil and snap.Gems > pd.LastObservedGems then
		pd.SessionGemsEarned = (pd.SessionGemsEarned or 0) + (snap.Gems - pd.LastObservedGems)
	end
	pd.LastObservedGems = snap.Gems
	pd.Ore = snap.Ore
	pd.CrestTokens = snap.CrestTokens
	pd.MythicTokens = snap.MythicTokens
	pd.Scrolls = { l = snap.Scrolls.l, m = snap.Scrolls.m, s = snap.Scrolls.s }
	pd.CurrentWave = snap.Wave
	pd.BestWave = snap.BestWave
	pd.TutorialStep = snap.Tut
	pd.TutorialActive = (snap.Tut < 2)
	pd.TutorialCompleted = (snap.Tut >= 2)

	RunBridgeSection("EggsAndRewards", function()
	local petEggs = tonumber(data.petEggs) or 0
	local beastEggs = tonumber(data.beastEggs) or 0
	local winterEggs = tonumber(data.winterEggs) or 0
	local capSpins = 0
	if Pets and type(Pets.Eggs) == "function" then
		local okE, valE = SafeFnCall(Pets.Eggs, data, "egg")
		if okE and tonumber(valE) then
			petEggs = math.floor(tonumber(valE))
		end
		local okB, valB = SafeFnCall(Pets.Eggs, data, "beast")
		if okB and tonumber(valB) then
			beastEggs = math.floor(tonumber(valB))
		end
		local okW, valW = SafeFnCall(Pets.Eggs, data, "winter_egg")
		if okW and tonumber(valW) then
			winterEggs = math.floor(tonumber(valW))
		end
		local okC, valC = SafeFnCall(Pets.Eggs, data, "captoken")
		if okC and tonumber(valC) then
			capSpins = math.floor(tonumber(valC))
		end
	end
	snap.PetEggs = petEggs
	snap.BeastEggs = beastEggs
	snap.WinterEggs = winterEggs
	snap.CapSpins = capSpins
	ScriptStorage.PetEggsCount = petEggs
	ScriptStorage.BeastEggsCount = beastEggs
	ScriptStorage.WinterEggsCount = winterEggs

	if type(data.offline) == "table" then
		local offSum = (tonumber(data.offline.gems) or 0)
			+ (tonumber(data.offline.ore) or 0)
			+ (tonumber(data.offline.tokens) or 0)
			+ (tonumber(data.offline.eggs) or 0)
			+ (tonumber(data.offline.beast) or 0)
		snap.HasOffline = (offSum > 0)
	end
	snap.DailyReady = (type(data.daily) == "table" and data.daily.claimed == false)
	snap.GroupReady = (data.groupGift ~= true)
	local curUtcDay = tonumber(data.day) or (Meta and type(Meta.Day) == "function" and tonumber(SafeFnResult(Meta.Day, now))) or math.floor(now / 86400)
	snap.CurUtcDay = curUtcDay
	snap.DailyVipXpReady = ((snap.RawPassOwn.vip == true) or ((tonumber(data.crownXP) or 0) > 0)) and (tonumber(data.crownClaimDay) ~= curUtcDay)

	if Meta and type(Meta.Claimable) == "function" then
		local okCl, cl = SafeFnCall(Meta.Claimable, data)
		if okCl and type(cl) == "table" then
			snap.HasClaimableQuests = ((tonumber(cl.missions) or 0) > 0) or (cl.missions == true)
			snap.HasClaimableAchievements = ((tonumber(cl.achievements) or 0) > 0) or (cl.achievements == true)
			snap.HasClaimableMilestones = ((tonumber(cl.milestones) or 0) > 0) or (cl.milestones == true) or ((tonumber(cl.index) or 0) > 0) or (cl.index == true)
		end
	end
	if type(data.quest) == "table" and Meta and type(Meta.Missions) == "table" then
		local progMap = type(data.quest.prog) == "table" and data.quest.prog or {}
		local doneMap = type(data.quest.done) == "table" and data.quest.done or {}
		local allDone = (#Meta.Missions > 0)
		for _, m in ipairs(Meta.Missions) do
			if type(m) == "table" and m.id then
				if not doneMap[m.id] then
					allDone = false
					local statKey = m.stat or m.id
					local curProg = tonumber(progMap[statKey]) or tonumber(progMap[m.id]) or 0
					if tonumber(m.goal) and curProg >= tonumber(m.goal) then
						snap.HasClaimableQuests = true
					end
				end
			end
		end
		if data.quest.bonus ~= true and allDone then
			snap.QuestBonusReady = true
		end
	end
	if Meta and type(Meta.MilestoneProgress) == "function" then
		local claimedMs = type(data.ms) == "table" and data.ms or {}
		local seenMs = {}
		local function scanMilestoneList(list)
			if type(list) ~= "table" then
				return
			end
			for _, m in ipairs(list) do
				if type(m) == "table" and m.id and not claimedMs[m.id] and not seenMs[m.id] then
					local okP, prog = SafeFnCall(Meta.MilestoneProgress, data, m)
					if okP and tonumber(prog) and tonumber(m.goal) and tonumber(prog) >= tonumber(m.goal) then
						seenMs[m.id] = true
						table.insert(snap.ClaimableMilestones, m.id)
						snap.HasClaimableAchievements = true
					end
				end
			end
		end
		scanMilestoneList(Meta.IndexRewards)
		scanMilestoneList(Meta.Achievements)
		scanMilestoneList(Meta.Milestones)
	end
	if ItemIndex and type(ItemIndex.Rewards) == "table" and type(ItemIndex.CountSeen) == "function" and type(ItemIndex.IsClaimed) == "function" then
		local seenIdxId = {}
		for catKey, rewardList in pairs(ItemIndex.Rewards) do
			if type(rewardList) == "table" then
				for _, r in ipairs(rewardList) do
					if type(r) == "table" and r.Id and not seenIdxId[r.Id] then
						local okClm, isClm = SafeFnCall(ItemIndex.IsClaimed, data, r.Id)
						if okClm and isClm ~= true then
							local okCnt, cnt = SafeFnCall(ItemIndex.CountSeen, data, r.Index or catKey)
							local goalVal = tonumber(r.Goal)
							if okCnt and tonumber(cnt) and goalVal and tonumber(cnt) >= goalVal then
								seenIdxId[r.Id] = true
								table.insert(snap.ClaimableItemIndexes, r.Id)
							end
						end
					end
				end
			end
		end
	end
	end)

	RunBridgeSection("Banners", function()
	snap.BigPulls = (Defs and tonumber(Defs.BigPulls)) or 50
	snap.FreePullLeft = 999999
	if Defs and type(Defs.FreeLeft) == "function" then
		local okF, left = SafeFnCall(Defs.FreeLeft, data, now)
		if okF and tonumber(left) then
			snap.FreePullLeft = math.max(0, tonumber(left))
		end
	end

	local function buildBannerCostTable(bnObj)
		local isExpensive = (type(bnObj) == "table" and (bnObj.secret == true or bnObj.costMult ~= nil))
		local fallbackMult = (type(bnObj) == "table" and tonumber(bnObj.costMult)) or (isExpensive and 10 or 1)
		local tierBase = { normal = 100, gold = 1500, diamond = 7500 }
		local costs = {}
		for tierKey, baseUnit in pairs(tierBase) do
			costs[tierKey] = {}
			local tierDef = (Defs and type(Defs.TierById) == "table") and Defs.TierById[tierKey] or tierKey
			for _, cnt in ipairs({ 1, 10, 50 }) do
				local resolved = nil
				if Defs and type(Defs.SummonCost) == "function" then
					local okC1, c1 = SafeFnCall(Defs.SummonCost, cnt, tierDef, bnObj)
					if okC1 and tonumber(c1) and tonumber(c1) >= cnt * 100 then
						resolved = math.floor(tonumber(c1))
					else
						local okC2, c2 = SafeFnCall(Defs.SummonCost, cnt, bnObj, tierDef)
						if okC2 and tonumber(c2) and tonumber(c2) >= cnt * 100 then
							resolved = math.floor(tonumber(c2))
						end
					end
				end
				costs[tierKey][cnt] = resolved or (baseUnit * fallbackMult * cnt)
			end
		end
		return costs
	end

	local function collectHeroAliasNames(hKey)
		local aliases = {}
		if type(hKey) ~= "string" or #hKey == 0 then
			return aliases
		end
		table.insert(aliases, hKey)
		local cdef = (Defs and type(Defs.Chars) == "table") and Defs.Chars[hKey] or nil
		if type(cdef) == "table" and type(cdef.name) == "string" then
			table.insert(aliases, cdef.name)
		end
		if Defs and type(Defs.Form) == "function" then
			local okB, fmB = SafeFnCall(Defs.Form, hKey, false)
			if okB and type(fmB) == "table" and type(fmB.name) == "string" then
				table.insert(aliases, fmB.name)
			end
			local okE, fmE = SafeFnCall(Defs.Form, hKey, true)
			if okE and type(fmE) == "table" and type(fmE.name) == "string" then
				table.insert(aliases, fmE.name)
			end
		end
		return aliases
	end

	local stdFeatKey = tostring(ReplicatedStorage:GetAttribute("FeaturedMythic") or "")
	local stdAliases = collectHeroAliasNames(stdFeatKey)
	local stdDisplay = stdAliases[2] or stdAliases[1] or "Standard"
	snap.StandardFeatured = {
		Key = stdFeatKey,
		DisplayName = stdDisplay,
		MatchNames = stdAliases,
		Costs = buildBannerCostTable(nil),
	}

	snap.ActiveBannerId = nil
	snap.LiveLimitedBanners = {}
	if Defs and type(Defs.Banners) == "table" and type(Defs.BannerLive) == "function" then
		for _, bn in ipairs(Defs.Banners) do
			if type(bn) == "table" and bn.id and not bn.preview then
				local okL, live = SafeFnCall(Defs.BannerLive, bn, now)
				if okL and live == true then
					if not snap.ActiveBannerId then
						snap.ActiveBannerId = bn.id
					end
					local mNames = { tostring(bn.id), tostring(bn.name or bn.id) }
					if type(bn.featured) == "table" then
						for _, fk in ipairs(bn.featured) do
							for _, al in ipairs(collectHeroAliasNames(fk)) do
								table.insert(mNames, al)
							end
						end
					end
					if type(bn.secret) == "string" then
						for _, al in ipairs(collectHeroAliasNames(bn.secret)) do
							table.insert(mNames, al)
						end
					end
					table.insert(snap.LiveLimitedBanners, {
						Id = tostring(bn.id),
						Name = tostring(bn.name or bn.id),
						MatchNames = mNames,
						Costs = buildBannerCostTable(bn),
					})
				end
			end
		end
	end
	snap.MythicCraftCost = (Defs and tonumber(Defs.MythicCraftCost)) or 10
	if Pets and type(Pets.SecretNews) == "function" then
		local okSN, snV2, snV3 = pcall(Pets.SecretNews, data, ScriptStorage.Stats.ToldSecrets or {})
		if okSN then
			local seenSec = {}
			for _, list in ipairs({ snV3, snV2 }) do
				if type(list) == "table" then
					for _, k in ipairs(list) do
						local ks = tostring(k or "")
						if #ks > 0 and not seenSec[ks] and not ScriptStorage.Stats.ToldSecrets[ks] then
							seenSec[ks] = true
							table.insert(snap.SecretNewsKeys, ks)
						end
					end
				end
			end
		end
		snap.HasUnseenSecretNews = (#snap.SecretNewsKeys > 0)
	end
	end)

	local ownedHeroesList = {}
	local heroByKey = {}
	local inTeamSet = {}
	local foundationNeedHeroBootstrap = false
	local foundationMythicCount = 0
	local foundationFinalSquadDone = false
	RunBridgeSection("HeroesAndTeam", function()
	local keepHeroMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Heroes or nil)
	local heroPrio = BuildPriorityLookup(Config.TeamAndHeroes.PriorityHeroes)
	local ownedMap = type(data.owned) == "table" and data.owned or {}
	local lvMap = type(data.lv) == "table" and data.lv or {}
	local evoMap = type(data.evo) == "table" and data.evo or {}
	local dupesMap = type(data.dupes) == "table" and data.dupes or {}
	local medalsMap = type(data.medals) == "table" and data.medals or {}
	local rawTeam = type(data.team) == "table" and data.team or {}

	for i = 1, 4 do
		local k = rawTeam[i]
		if type(k) == "string" and #k > 0 then
			snap.CurrentTeam4[i] = k
			inTeamSet[k] = i
		end
	end

	local ownsDivine = false
	local divineKeyMap = (Defs and type(Defs.DivineKeys) == "function" and SafeFnResult(Defs.DivineKeys))
		or (Defs and type(Defs.DivineKeys) == "table" and Defs.DivineKeys)
		or (Defs and type(Defs.Divine) == "table" and type(Defs.Divine.keys) == "table" and Defs.Divine.keys)
		or nil

	local allOwnedKeys = {}
	for charKey, rawOwned in pairs(ownedMap) do
		if type(charKey) == "string" and rawOwned ~= nil and rawOwned ~= false then
			allOwnedKeys[charKey] = rawOwned
		end
	end
	for _, tk in ipairs(snap.CurrentTeam4) do
		if allOwnedKeys[tk] == nil then
			allOwnedKeys[tk] = 0
		end
	end

	for charKey, rawOwned in pairs(allOwnedKeys) do
		local isOwned = (rawOwned ~= nil and rawOwned ~= false)
		if isOwned and type(charKey) == "string" then
			local cdef = (Defs and type(Defs.Chars) == "table") and Defs.Chars[charKey] or nil
			local isEvo = (evoMap[charKey] == true)
			local form = nil
			if Defs and type(Defs.Form) == "function" then
				local okFm, fm = SafeFnCall(Defs.Form, charKey, isEvo)
				if okFm and type(fm) == "table" then
					form = fm
				end
			end
			local rInfo = nil
			if Defs and type(Defs.RarityOf) == "function" then
				local okRi, ri = SafeFnCall(Defs.RarityOf, charKey)
				if okRi and type(ri) == "table" then
					rInfo = ri
				end
			end

			local isDivine = (type(cdef) == "table" and cdef.divine == true)
				or (type(rInfo) == "table" and rInfo.divine == true)
				or (type(divineKeyMap) == "table" and (divineKeyMap[charKey] == true or table.find(divineKeyMap, charKey) ~= nil))
			local isSecret = (not isDivine)
				and ((type(cdef) == "table" and cdef.secret == true)
					or (type(rInfo) == "table" and rInfo.secret == true)
					or (Defs and type(Defs.IsSecret) == "function" and SafeFnResult(Defs.IsSecret, charKey) == true))

			local baseRarityNum = (type(cdef) == "table" and tonumber(cdef.rarity)) or 1
			local rarityRank = isDivine and 6 or (isSecret and 5 or math.clamp(baseRarityNum, 1, 4))
			local rarityName = isDivine and "Divine"
				or (isSecret and "Secret")
				or (type(rInfo) == "table" and tostring(rInfo.name))
				or (rarityRank == 4 and "Mythic" or rarityRank == 3 and "Legendary" or rarityRank == 2 and "Epic" or "Rare")

			if isDivine then
				ownsDivine = true
			end

			local heroName = (type(form) == "table" and type(form.name) == "string" and form.name)
				or (type(cdef) == "table" and type(cdef.name) == "string" and cdef.name)
				or charKey
			local baseName = (type(cdef) == "table" and type(cdef.name) == "string" and cdef.name) or heroName
			local heroClass = (type(cdef) == "table" and tostring(cdef.class or "fighter")) or "fighter"
			local heroLv = math.max(1, math.floor(tonumber(lvMap[charKey]) or 1))
			local grade = (type(rawOwned) == "number") and math.max(0, math.floor(rawOwned)) or 0
			local dupeCount = math.max(0, math.floor(tonumber(dupesMap[charKey]) or 0))
			local formImg = type(form) == "table" and (form.img or form.sprite) or nil
			local cdefImg = type(cdef) == "table"
				and ((isEvo and type(cdef.evolved) == "table" and cdef.evolved.img) or (type(cdef.base) == "table" and cdef.base.img))
				or nil
			local spriteCandidates = {
				formImg,
				cdefImg,
				isEvo and (charKey .. "_evo") or charKey,
				charKey,
			}
			local spriteInfo = ResolveSpriteDescriptor(Assets, spriteCandidates)
			local spriteKey = formImg or cdefImg or (isEvo and (charKey .. "_evo") or charKey)

			local maxLv = isEvo and ((Balance and tonumber(Balance.AwakenedMaxLevel)) or 80) or 60
			if isSecret or isDivine then
				maxLv = (Balance and tonumber(Balance.AwakenedMaxLevel)) or 80
			end

			local isAway = false
			if Tavern and type(Tavern.IsAway) == "function" then
				local okAw, aw = SafeFnCall(Tavern.IsAway, data, charKey)
				isAway = (okAw and aw == true)
			end

			local prioIdx = heroPrio[string.lower(heroName)] or heroPrio[string.lower(baseName)]
			local prioBonus = prioIdx and ((100 - prioIdx) * 5000) or 0
			local metaEntry = META_DB.Heroes[heroName] or META_DB.Heroes[baseName]
			local dynamicKitWeight = 760
			if type(cdef) == "table" then
				local atkW = tonumber(cdef.atkW) or 1.0
				local intv = math.max(0.7, tonumber(cdef.interval) or 1.4)
				local roleBonus = (heroClass == "tank" or heroClass == "healer" or heroClass == "support") and 35 or 0
				dynamicKitWeight = math.clamp(math.floor(720 + ((atkW / intv) * 90) + roleBonus), 720, 880)
			end
			local metaBonus = ((metaEntry and metaEntry.Weight) or dynamicKitWeight) * 50
			local isMetaSupport = (metaEntry and metaEntry.MetaSupport == true) or (rarityRank >= 3 and (heroClass == "healer" or heroClass == "support"))

			local potentialScore = (rarityRank * 1000000)
				+ prioBonus
				+ metaBonus
				+ (isEvo and 250000 or 0)
				+ (grade * 15000)
			local score = potentialScore + (heroLv * 2500)

			local awakenReq = (Defs and type(Defs.AwakenReq) == "function") and SafeFnResult(Defs.AwakenReq, charKey) or nil
			local usesAwakenStones = (type(awakenReq) == "table" and tonumber(awakenReq.stones) ~= nil and tonumber(awakenReq.stones) > 0)
			local canAwaken = false
			if not isEvo and not isSecret and not isDivine and Defs and type(Defs.CanAwaken) == "function" then
				local okCa, ca = SafeFnCall(Defs.CanAwaken, data, charKey)
				canAwaken = (okCa and ca == true)
			end
			local canCraftMedal = false
			local medalOreCost = 0
			local needsRaidMedal = false
			if not isEvo and not isSecret and not isDivine and not canAwaken and not usesAwakenStones and heroLv >= 60 then
				local hasMedal = (tonumber(medalsMap[charKey]) or 0) > 0
				if not hasMedal then
					needsRaidMedal = true
				end
				if Defs and type(Defs.MedalCraftCost) == "function" then
					local okMc, mc = SafeFnCall(Defs.MedalCraftCost, charKey)
					if okMc and tonumber(mc) and tonumber(mc) > 0 then
						medalOreCost = math.floor(tonumber(mc))
						if not hasMedal and snap.Ore >= medalOreCost then
							canCraftMedal = true
						end
					end
				end
			end

			local rec = {
				Key = charKey,
				Name = heroName,
				BaseName = baseName,
				Class = heroClass,
				Rarity = rarityName,
				RarityRank = rarityRank,
				Level = heroLv,
				MaxLevel = maxLv,
				Grade = grade,
				Dupes = dupeCount,
				Awakened = isEvo,
				UsesAwakenStones = usesAwakenStones,
				NeedsRaidMedal = needsRaidMedal,
				IsMetaSupport = isMetaSupport,
				IconKey = spriteKey,
				SpriteInfo = spriteInfo,
				Away = isAway,
				PotentialScore = potentialScore,
				Score = score,
				InTeam = (inTeamSet[charKey] ~= nil),
			}
			table.insert(ownedHeroesList, rec)
			heroByKey[charKey] = rec

			if dupeCount > 0 and grade < 5 then
				for _ = 1, math.min(dupeCount, 5 - grade) do
					table.insert(snap.PendingDupes, charKey)
				end
			end
			if canAwaken or canCraftMedal then
				table.insert(snap.AwakenCandidates, {
					Key = charKey,
					Name = heroName,
					CanAwaken = canAwaken,
					CanCraftMedal = canCraftMedal,
					UsesAwakenStones = usesAwakenStones,
					InTeam = (inTeamSet[charKey] ~= nil),
					MedalOreCost = medalOreCost,
					Priority = score + ((inTeamSet[charKey] ~= nil) and 50000000 or 0),
				})
			end

			local isLimitedHero = (not isDivine and not isSecret) and ((type(cdef) == "table" and cdef.limited == true) or (type(rInfo) == "table" and rInfo.limited == true))
			RegisterRareFingerprint("hero:" .. charKey, "Hero", heroName, isLimitedHero and "Limited" or rarityName)
		end
	end

	table.sort(ownedHeroesList, function(a, b)
		return a.Score > b.Score
	end)
	local teamHasUnawakenedStoneHero = false
	for _, h in ipairs(ownedHeroesList) do
		if h.InTeam and h.UsesAwakenStones and (not h.Awakened) then
			teamHasUnawakenedStoneHero = true
			break
		end
	end
	if teamHasUnawakenedStoneHero and #snap.AwakenCandidates > 0 then
		local filteredAwk = {}
		for _, cand in ipairs(snap.AwakenCandidates) do
			if (not cand.UsesAwakenStones) or cand.InTeam then
				table.insert(filteredAwk, cand)
			end
		end
		snap.AwakenCandidates = filteredAwk
	end
	table.sort(snap.AwakenCandidates, function(a, b)
		return a.Priority > b.Priority
	end)
	snap.OwnsDivine = ownsDivine
	ScriptStorage.OwnedHeroes = ownedHeroesList

	local available = {}
	for _, h in ipairs(ownedHeroesList) do
		if not h.Away then
			table.insert(available, h)
		end
	end
	table.sort(available, function(a, b)
		if a.PotentialScore ~= b.PotentialScore then
			return a.PotentialScore > b.PotentialScore
		end
		return a.Score > b.Score
	end)

	local liveTeamUps = (M.Passives and type(M.Passives.TeamUps) == "table" and #M.Passives.TeamUps > 0 and M.Passives.TeamUps) or nil
	local availKeySet = {}
	for _, ah in ipairs(available) do
		availKeySet[ah.Key] = true
	end
	local function calcTeamUpBonus(cand, pickedList)
		if #pickedList == 0 then
			return 0
		end
		local bonus = 0
		if liveTeamUps then
			for _, tu in ipairs(liveTeamUps) do
				if type(tu) == "table" and type(tu.keys) == "table" and table.find(tu.keys, cand.Key) then
					local hits, allOwned = 0, true
					for _, gk in ipairs(tu.keys) do
						if not availKeySet[gk] then
							allOwned = false
							break
						end
						if gk ~= cand.Key then
							for _, pk in ipairs(pickedList) do
								if pk.Key == gk then
									hits = hits + 1
									break
								end
							end
						end
					end
					if allOwned and hits > 0 then
						local p = type(tu.pair) == "table" and tu.pair or {}
						local statW = ((tonumber(p.atk) or 0) * 320000)
							+ ((tonumber(p.spd) or 0) * 260000)
							+ ((tonumber(p.sp) or 0) * 200000)
							+ ((tonumber(p.crit) or 0) * 180000)
							+ (tu.pv and 90000 or 0)
						local fullW = math.max(160000, math.floor(statW))
						if (hits + 1) >= #tu.keys then
							bonus = bonus + fullW
						elseif (#pickedList + (#tu.keys - hits)) <= 4 then
							bonus = bonus + math.floor(fullW * 0.45)
						end
					end
				end
			end
			return bonus
		end
		if type(META_DB.TeamUps) ~= "table" then
			return 0
		end
		for _, group in ipairs(META_DB.TeamUps) do
			local hasCand = false
			local partnerHits = 0
			for _, gk in ipairs(group) do
				if gk == cand.Key then
					hasCand = true
				else
					for _, pk in ipairs(pickedList) do
						if pk.Key == gk then
							partnerHits = partnerHits + 1
						end
					end
				end
			end
			if hasCand and partnerHits > 0 then
				bonus = bonus + (partnerHits * 160000)
			end
		end
		return bonus
	end

	local hasMythicTank = false
	for _, h in ipairs(ownedHeroesList) do
		if h.Class == "tank" and h.RarityRank >= 4 then
			hasMythicTank = true
			break
		end
	end

	if #available > 0 then
		local chosen = {}
		local pickedSet = {}
		local pickCount = math.min(4, #available)
		local topRarity = available[1].RarityRank
		local minRoleRarity = math.max(3, topRarity - 1)

		local function pickRoleBest(roleCheck)
			for _, cand in ipairs(available) do
				if not pickedSet[cand.Key] and roleCheck(cand) then
					pickedSet[cand.Key] = true
					table.insert(chosen, cand)
					return cand
				end
			end
			return nil
		end

		pickRoleBest(function(h)
			return h.Class == "tank" and h.RarityRank >= minRoleRarity
		end)
		pickRoleBest(function(h)
			local tierOk = (h.RarityRank >= minRoleRarity) or (h.RarityRank == 2 and h.Awakened and topRarity <= 4)
			return (h.Class == "healer" or h.Class == "support") and tierOk
		end)
		while #chosen < pickCount do
			local bestCand, bestEval = nil, -1
			for _, cand in ipairs(available) do
				if not pickedSet[cand.Key] then
					local synBonus = (cand.RarityRank >= minRoleRarity) and calcTeamUpBonus(cand, chosen) or 0
					local eval = cand.PotentialScore + (cand.Level * 1200) + synBonus
					if eval > bestEval then
						bestEval = eval
						bestCand = cand
					end
				end
			end
			if not bestCand then
				break
			end
			pickedSet[bestCand.Key] = true
			table.insert(chosen, bestCand)
		end

		local POS_WEIGHT = { tank = 5, fighter = 4, ranged = 3, support = 2, healer = 1 }
		table.sort(chosen, function(a, b)
			local aPos = POS_WEIGHT[a.Class] or 3
			local bPos = POS_WEIGHT[b.Class] or 3
			if aPos ~= bPos then
				return aPos > bPos
			end
			return a.Score > b.Score
		end)
		for i = 1, #chosen do
			snap.BestTeam4[i] = chosen[i].Key
		end
		local teamDiff = (#snap.BestTeam4 ~= #snap.CurrentTeam4)
		if not teamDiff then
			for i = 1, #snap.BestTeam4 do
				if snap.BestTeam4[i] ~= snap.CurrentTeam4[i] then
					teamDiff = true
					break
				end
			end
		end
		snap.NeedTeamUpdate = teamDiff
	end

	if snap.MythicTokens >= snap.MythicCraftCost and Defs and type(Defs.MythicList) == "table" then
		local bestKey, bestScore = nil, -1
		for _, mKey in ipairs(Defs.MythicList) do
			if type(mKey) == "string" and not heroByKey[mKey] then
				local cdef = Defs.Chars and Defs.Chars[mKey]
				local mName = (cdef and cdef.name) or mKey
				local mClass = (cdef and tostring(cdef.class or "")) or ""
				local pIdx = heroPrio[string.lower(mName)]
				local tankNeedBonus = ((not hasMythicTank) and mClass == "tank") and 500 or 0
				local sc = (pIdx and (1000 - pIdx) or 100) + tankNeedBonus
				if sc > bestScore then
					bestScore = sc
					bestKey = mKey
				end
			end
		end
		snap.CraftableMythicKey = bestKey
	end

	snap.ScrollPlan = {}
	do
		local totalSc = (snap.Scrolls.s or 0) + (snap.Scrolls.m or 0) + (snap.Scrolls.l or 0)
		if totalSc > 0 then
			local xpVal = { s = 300, m = 1500, l = 6000 }
			if Balance and type(Balance.ScrollById) == "table" then
				for _, sid in ipairs({ "s", "m", "l" }) do
					local sb = Balance.ScrollById[sid]
					local v = type(sb) == "table" and tonumber(sb.xp or sb.val or sb.amount) or nil
					if v and v > 0 then
						xpVal[sid] = v
					end
				end
			end
			local xpMap = type(data.xp) == "table" and data.xp or {}
			local function getXpNeeded(lv, rarRank)
				if Balance and type(Balance.XpToNext) == "function" then
					local ok1, n1 = SafeFnCall(Balance.XpToNext, lv, rarRank)
					if ok1 and tonumber(n1) and tonumber(n1) > 0 then
						return tonumber(n1)
					end
					local ok2, n2 = SafeFnCall(Balance.XpToNext, lv)
					if ok2 and tonumber(n2) and tonumber(n2) > 0 then
						return tonumber(n2)
					end
				end
				return math.max(50, lv * 120)
			end

			local simUnits = {}
			for idx, tk in ipairs(snap.BestTeam4) do
				local h = heroByKey[tk]
				if h and h.Level < h.MaxLevel then
					table.insert(simUnits, {
						Key = h.Key,
						Order = idx,
						Lv = h.Level,
						MaxLv = h.MaxLevel,
						Xp = math.max(0, tonumber(xpMap[h.Key]) or 0),
						RarityRank = h.RarityRank,
						Alloc = { l = 0, m = 0, s = 0 },
					})
				end
			end
			if #simUnits == 0 then
				for _, h in ipairs(available) do
					if h.Level < h.MaxLevel then
						table.insert(simUnits, { Key = h.Key, Order = 1, Lv = h.Level, MaxLv = h.MaxLevel, Xp = math.max(0, tonumber(xpMap[h.Key]) or 0), RarityRank = h.RarityRank, Alloc = { l = 0, m = 0, s = 0 } })
						break
					end
				end
			end

			local pool = { l = math.min(snap.Scrolls.l or 0, 200), m = math.min(snap.Scrolls.m or 0, 200), s = math.min(snap.Scrolls.s or 0, 200) }
			local stepsGuard = 0
			while (pool.l + pool.m + pool.s) > 0 and stepsGuard < 400 do
				stepsGuard = stepsGuard + 1
				local lowestUnit = nil
				for _, u in ipairs(simUnits) do
					if u.Lv < u.MaxLv then
						if (not lowestUnit) or (u.Lv < lowestUnit.Lv) or (u.Lv == lowestUnit.Lv and u.Order < lowestUnit.Order) then
							lowestUnit = u
						end
					end
				end
				if not lowestUnit then
					break
				end

				local startLv = lowestUnit.Lv
				local innerGuard = 0
				while lowestUnit.Lv == startLv and lowestUnit.Lv < lowestUnit.MaxLv and (pool.l + pool.m + pool.s) > 0 and innerGuard < 80 do
					innerGuard = innerGuard + 1
					local need = math.max(1, getXpNeeded(lowestUnit.Lv, lowestUnit.RarityRank) - lowestUnit.Xp)
					local pickId = nil
					if pool.l > 0 and (need >= xpVal.l * 0.70 or (pool.m == 0 and pool.s == 0)) then
						pickId = "l"
					elseif pool.m > 0 and (need >= xpVal.m * 0.60 or pool.s == 0) then
						pickId = "m"
					elseif pool.s > 0 then
						pickId = "s"
					elseif pool.m > 0 then
						pickId = "m"
					elseif pool.l > 0 then
						pickId = "l"
					end
					if not pickId then
						break
					end
					pool[pickId] = pool[pickId] - 1
					lowestUnit.Alloc[pickId] = lowestUnit.Alloc[pickId] + 1
					lowestUnit.Xp = lowestUnit.Xp + xpVal[pickId]
					while lowestUnit.Lv < lowestUnit.MaxLv do
						local req = getXpNeeded(lowestUnit.Lv, lowestUnit.RarityRank)
						if lowestUnit.Xp >= req then
							lowestUnit.Xp = lowestUnit.Xp - req
							lowestUnit.Lv = lowestUnit.Lv + 1
						else
							break
						end
					end
				end
			end

			for _, u in ipairs(simUnits) do
				for _, sid in ipairs({ "l", "m", "s" }) do
					if (u.Alloc[sid] or 0) > 0 then
						table.insert(snap.ScrollPlan, { Key = u.Key, ScrollId = sid, Qty = u.Alloc[sid] })
					end
				end
			end
		end
	end

	do
		local targetFoundPwr = math.max(59000, tonumber(Config.SummonAndRoll.FoundationTargetPower) or 160000)
		local mythicCoreCount = 0
		local legPlusCoreCount = 0
		local hasMetaHealerSupport = false
		local ownedMythicTotal = 0
		for _, h in ipairs(ownedHeroesList) do
			if h.RarityRank >= 4 then
				ownedMythicTotal = ownedMythicTotal + 1
			end
		end
		for _, tk in ipairs(snap.BestTeam4) do
			local h = heroByKey[tk]
			if h then
				if h.RarityRank >= 4 then
					mythicCoreCount = mythicCoreCount + 1
				end
				if h.RarityRank >= 3 or h.IsMetaSupport or (h.RarityRank == 2 and h.Awakened) then
					legPlusCoreCount = legPlusCoreCount + 1
				end
				if h.RarityRank >= 3 and (h.Class == "healer" or h.Class == "support") then
					hasMetaHealerSupport = true
				end
			end
		end
		local allMaxLv = (#snap.CurrentTeam4 >= 4)
		if allMaxLv then
			for _, tk in ipairs(snap.CurrentTeam4) do
				local h = heroByKey[tk]
				if (not h) or (h.Level < h.MaxLevel) then
					allMaxLv = false
					break
				end
			end
		end
		snap.AllMainTeamMaxLevel = allMaxLv
		foundationMythicCount = mythicCoreCount
		foundationNeedHeroBootstrap = (#snap.BestTeam4 < 4) or (legPlusCoreCount < 4) or (mythicCoreCount < 1)
		foundationFinalSquadDone = (mythicCoreCount >= 4) or (mythicCoreCount >= 3 and hasMetaHealerSupport and ownedMythicTotal >= 5)
		snap.FoundationMythicCount = mythicCoreCount
		snap.FoundationTargetPower = targetFoundPwr
		snap.InFoundationSummon = foundationNeedHeroBootstrap
		snap.InFoundationWork = foundationNeedHeroBootstrap or (not foundationFinalSquadDone)
		snap.FoundationPausedForLeveling = false
	end

	local eqTeam = {}
	for i = 1, 4 do
		local tk = snap.CurrentTeam4[i]
		if tk and heroByKey[tk] then
			table.insert(eqTeam, heroByKey[tk])
		end
	end
	if #eqTeam == 0 then
		for i = 1, math.min(4, #ownedHeroesList) do
			table.insert(eqTeam, ownedHeroesList[i])
		end
	end
	if #eqTeam > 0 or snap.Tut == 0 then
		ScriptStorage.EquippedTeam = eqTeam
	end

	local bagSecrets = {}
	if Pets and type(Pets.SecretStacks) == "table" and type(Pets.Eggs) == "function" then
		for _, stackDef in pairs(Pets.SecretStacks) do
			if type(stackDef) == "table" and stackDef.key then
				local okCnt, cnt = SafeFnCall(Pets.Eggs, data, stackDef.key)
				local n = okCnt and math.floor(tonumber(cnt) or 0) or 0
				if n > 0 then
					local sName = tostring(stackDef.name or stackDef.key)
					local scDef = (Defs and type(Defs.Chars) == "table" and stackDef.char) and Defs.Chars[stackDef.char] or nil
					local isDiv = (stackDef.char == "soulking") or (type(scDef) == "table" and scDef.divine == true)
					local rar = isDiv and "Divine" or "Secret"
					table.insert(bagSecrets, {
						StackKey = stackDef.key,
						CharKey = stackDef.char,
						Name = sName,
						Rarity = rar,
						Count = n,
					})
					local keptHeroInBag = (keepHeroMap[string.lower(sName)] ~= nil) or (keepHeroMap[string.lower(tostring(stackDef.char or ""))] ~= nil)
					if not keptHeroInBag then
						table.insert(snap.BagSecretStacks, {
							StackKey = stackDef.key,
							CharKey = stackDef.char,
							Name = sName,
							Count = n,
						})
					end
					RegisterRareFingerprint("bag:" .. tostring(stackDef.key) .. ":" .. tostring(n), "BagHero", sName, rar)
				end
			end
		end
	end
	ScriptStorage.BagHeroItems = bagSecrets

	snap.BondCurrentFocus = tostring(data.bondOn or "")
	if Bond and type(Bond.LevelOf) == "function" then
		local maxBond = tonumber(Bond.Max) or 10
		for _, tk in ipairs(snap.CurrentTeam4) do
			local okBl, bl = SafeFnCall(Bond.LevelOf, data, tk)
			if okBl and (tonumber(bl) or 0) < maxBond then
				snap.BondFocusTarget = tk
				break
			end
		end
		if not snap.BondFocusTarget and type(ownedHeroesList) == "table" then
			local bestBenchKey, bestBenchEval = nil, -1
			for _, h in ipairs(ownedHeroesList) do
				if type(h) == "table" and h.Key then
					local okBl, bl = SafeFnCall(Bond.LevelOf, data, h.Key)
					local curBl = okBl and (tonumber(bl) or 0) or maxBond
					if curBl < maxBond then
						local eval = ((tonumber(h.RarityRank) or 1) * 1000000) + (curBl * 50000) + (tonumber(h.Score) or 0)
						if eval > bestBenchEval then
							bestBenchEval = eval
							bestBenchKey = h.Key
						end
					end
				end
			end
			snap.BondFocusTarget = bestBenchKey
		end
	end
	local stUnlockLv = (SkillTree and tonumber(SkillTree.UnlockLevel)) or 80
	if SkillTree and type(SkillTree.Free) == "function" then
		for _, tk in ipairs(snap.CurrentTeam4) do
			local hObj = heroByKey[tk]
			if hObj and hObj.Level >= stUnlockLv then
				local okFr, freePts = SafeFnCall(SkillTree.Free, data, tk)
				if okFr and (tonumber(freePts) or 0) > 0 then
					local tree = (type(SkillTree.TreeOf) == "function" and SafeFnResult(SkillTree.TreeOf, tk))
						or (type(SkillTree.Trees) == "table" and SkillTree.Trees[hObj.Class])
						or nil
					if type(tree) == "table" then
						local spentHero = type(data.skill) == "table" and type(data.skill[tk]) == "table" and data.skill[tk] or {}
						for bIdx, branch in ipairs(tree) do
							if type(branch) == "table" then
								local bId = branch.id
								local nodeCap = (type(branch.nodes) == "table" and #branch.nodes) or tonumber(SkillTree.PerBranch) or #branch
								local rawProg = (bId and spentHero[bId]) or spentHero[bIdx]
								local curRank = 0
								if type(rawProg) == "number" then
									curRank = rawProg
								elseif type(rawProg) == "table" then
									for nIdx = 1, nodeCap do
										if rawProg[nIdx] then curRank = curRank + 1 end
									end
								end
								if nodeCap > 0 and curRank < nodeCap then
									snap.SkillSpendTarget = { Key = tk, Branch = bId or bIdx, BranchIdx = bIdx }
									break
								end
							end
							if snap.SkillSpendTarget then
								break
							end
						end
					end
					if snap.SkillSpendTarget then
						break
					end
				end
			end
		end
	end
	end)

	local bestOwnedPetRarity = 0
	local bestOwnedPetStatCount = 0
	local bestOwnedCharmRarity = 0
	local ownedPets = {}
	RunBridgeSection("PetsAndCharms", function()
	local realPetCap = ((Pets and tonumber(Pets.BagCap)) or 100) + (snap.RawPassOwn.petbag and ((Pets and tonumber(Pets.BagBonus)) or 100) or 0)
	if Pets and type(Pets.Cap) == "function" then
		BypassPassHook = true
		local okCap, srvPetCap = SafeFnCall(Pets.Cap, data)
		BypassPassHook = false
		if okCap and tonumber(srvPetCap) and tonumber(srvPetCap) >= 50 then
			realPetCap = math.floor(tonumber(srvPetCap))
		end
	end
	local curPetCount = (Pets and type(Pets.Count) == "function" and tonumber(SafeFnResult(Pets.Count, data))) or 0
	snap.PetRoom = math.max(0, realPetCap - curPetCount)
	snap.EquippedPetUid = tostring(data.petId or "")
	local keepPetMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Pets or nil)
	local petPrio = BuildPriorityLookup(Config.SummonAndRoll.PriorityPets)
	ownedPets = {}
	local petsBySpecies = {}
	local equippedPetLabel = "None"
	local equippedPetSprite = nil
	local maxPetStars = (Pets and tonumber(Pets.MaxStars)) or 5

	if type(data.petBag) == "table" then
		for uid, p in pairs(data.petBag) do
			if type(p) == "table" and p.k then
				local uidStr = tostring(uid)
				local pKey = tostring(p.k)
				local pDef = ((Pets and type(Pets.Defs) == "table") and Pets.Defs[pKey])
					or (Pets and type(Pets.Def) == "function" and SafeFnResult(Pets.Def, pKey))
					or nil
				local pName = (type(pDef) == "table" and pDef.name) or pKey
				local rIdx = 1
				local rInfo = nil
				if type(pDef) == "table" then
					local rawDefR = tonumber(pDef.rarity) or tonumber(pDef.r)
					if rawDefR then
						rIdx = math.clamp(math.floor(rawDefR), 1, 6)
					end
				end
				if Pets and type(Pets.Rarity) == "function" then
					local pr = SafeFnResult(Pets.Rarity, pKey)
					if type(pr) == "table" then
						rInfo = pr
						local tblR = tonumber(pr.r) or tonumber(pr.rank) or tonumber(pr.tier) or tonumber(pr.id)
						if tblR then
							rIdx = math.clamp(math.floor(tblR), 1, 6)
						elseif type(pr.name) == "string" then
							local rnLow = string.lower(pr.name)
							rIdx = (rnLow == "divine" and 6) or (rnLow == "secret" and 5) or (rnLow == "mythic" and 4) or (rnLow == "legendary" and 3) or (rnLow == "epic" and 2) or rIdx
						end
					elseif type(pr) == "number" then
						rIdx = math.clamp(math.floor(pr), 1, 6)
					elseif type(pr) == "string" then
						local rnLow = string.lower(pr)
						rIdx = (rnLow == "divine" and 6) or (rnLow == "secret" and 5) or (rnLow == "mythic" and 4) or (rnLow == "legendary" and 3) or (rnLow == "epic" and 2) or rIdx
					end
				end
				if not rInfo and Pets and type(Pets.RarityInfo) == "function" then
					local ri = SafeFnResult(Pets.RarityInfo, rIdx)
					if type(ri) == "table" then
						rInfo = ri
					end
				end
				if not rInfo and Pets and type(Pets.Rarities) == "table" then
					rInfo = Pets.Rarities[rIdx]
				end
				local rName = (type(rInfo) == "table" and type(rInfo.name) == "string" and rInfo.name)
					or (rIdx >= 6 and "Divine" or rIdx == 5 and "Secret" or rIdx == 4 and "Mythic" or rIdx == 3 and "Legendary" or rIdx == 2 and "Epic" or "Rare")
				local shiny = (Pets and type(Pets.IsShiny) == "function" and SafeFnResult(Pets.IsShiny, p) == true) or (p.sh == true)
				local stars = math.floor(tonumber(p.st) or 0)
				local locked = (p.lk == true)
				local quality = (Pets and type(Pets.Quality) == "function" and tonumber(SafeFnResult(Pets.Quality, pKey, p.s))) or 0.5
				local isEq = (uidStr == snap.EquippedPetUid)
				local passiveStatCount = 0
				if type(pDef) == "table" and type(pDef.passive) == "table" and type(pDef.passive.stats) == "table" then
					for _ in pairs(pDef.passive.stats) do
						passiveStatCount = passiveStatCount + 1
					end
				end

				local PET_SKILL_MULT = {
					reaper_raven = 1.12,
					pet_dragon = 1.12,
					frost_chimera = 1.12,
					pet_bj_ten = 1.08,
					aurora_wolf = 1.08,
					pet_queen = 1.08,
					sleigh_deer = 1.05,
					drift_hare = 1.05,
					pet_bj_slug = 1.03,
					pet_wheel = 1.03,
					frost_mammoth = 1.03,
					pet_bj_horse = 1.03,
				}
				local realTeamPwr = 0
				if Meta and type(Meta.TeamPower) == "function" then
					local proxyData = setmetatable({ petId = uidStr, petSkinOn = {} }, { __index = data })
					local okTp, tpVal = SafeFnCall(Meta.TeamPower, proxyData)
					if okTp and tonumber(tpVal) and tonumber(tpVal) > 0 then
						realTeamPwr = tonumber(tpVal)
					end
				end
				local skillMult = PET_SKILL_MULT[pKey] or (rIdx >= 6 and 1.12 or (rIdx >= 5 and 1.08 or 1.00))
				local score = (realTeamPwr > 0)
					and math.floor((realTeamPwr * skillMult * 100) + (rIdx * 50000) + (shiny and 25000 or 0) + (stars * 10000) + (quality * 1000))
					or ((rIdx * 1000000) + (passiveStatCount * 140000) + (shiny and 350000 or 0) + (stars * 80000) + math.floor(quality * 250000))

				local pRec = {
					Uid = uidStr,
					Key = pKey,
					Name = pName,
					Rarity = rName,
					RarityIdx = rIdx,
					PassiveStats = passiveStatCount,
					Shiny = shiny,
					Stars = stars,
					Locked = locked,
					Bound = (type(pDef) == "table" and pDef.bound == true) or false,
					Equipped = isEq,
					Score = score,
				}
				table.insert(ownedPets, pRec)
				petsBySpecies[pKey] = petsBySpecies[pKey] or {}
				table.insert(petsBySpecies[pKey], pRec)

				local keepByUser = (keepPetMap[string.lower(pName)] ~= nil) or (keepPetMap[string.lower(pKey)] ~= nil)
				if isEq then
					equippedPetLabel = string.format("%s%s%s", pName, shiny and " [S]" or "", stars > 0 and (" *" .. stars) or "")
					local petForm = (Pets and type(Pets.FormOfSh) == "function" and SafeFnResult(Pets.FormOfSh, p.sh))
						or (Pets and type(Pets.FormOf) == "function" and SafeFnResult(Pets.FormOf, p))
						or nil
					local petArtKey = (Pets and type(Pets.Art) == "function" and SafeFnResult(Pets.Art, pKey, petForm)) or nil
					equippedPetSprite = ResolveSpriteDescriptor(Assets, { petArtKey, pKey })
				end
				local isLimitedPet = (rIdx < 5) and ((type(pDef) == "table" and pDef.limited == true) or string.lower(tostring(rName)) == "limited")
				pRec.IsLimited = isLimitedPet
				pRec.KeepByUser = keepByUser
				local isSenderAutoTrade = (type(Config.AutoTrade) == "table" and Config.AutoTrade.Enabled == true and Config.AutoTrade.Role == "Sender")
				local skipSenderTradePetLock = isSenderAutoTrade and (not isEq) and (rIdx >= AUTO_TRADE_HIGH_VALUE.MinPetRarityAuto or AUTO_TRADE_HIGH_VALUE.Pets[pKey] == true or (rIdx >= 4 and shiny))
				if (rIdx >= 5 or isLimitedPet or (rIdx >= 4 and shiny)) and not keepByUser and not locked and not skipSenderTradePetLock and not ScriptStorage.Stats.TradeLockHold then
					table.insert(snap.PetsToLock, uidStr)
				end
				RegisterRareFingerprint("pet:" .. uidStr, "Pet", pName, isLimitedPet and "Limited" or rName)
			end
		end
	end
	table.sort(ownedPets, function(a, b)
		return a.Score > b.Score
	end)
	ScriptStorage.OwnedPets = ownedPets
	ScriptStorage.EquippedPet = equippedPetLabel
	ScriptStorage.EquippedPetSprite = equippedPetSprite
	snap.BestPetUid = (ownedPets[1] and ownedPets[1].Uid) or ""
	if ownedPets[1] then
		bestOwnedPetRarity = ownedPets[1].RarityIdx or 0
		bestOwnedPetStatCount = ownedPets[1].PassiveStats or 0
	end

	local lockUidSet = {}
	for _, lUid in ipairs(snap.PetsToLock) do
		lockUidSet[lUid] = true
	end
	local petByUid = {}
	for _, pr in ipairs(ownedPets) do
		petByUid[pr.Uid] = pr
	end
	for _, group in pairs(petsBySpecies) do
		table.sort(group, function(a, b)
			return a.Score > b.Score
		end)
		local topPet = group[1]
		if topPet and not topPet.Locked and not topPet.KeepByUser and not lockUidSet[topPet.Uid] and (topPet.RarityIdx >= 4 or META_DB.Pets[topPet.Name] ~= nil) then
			lockUidSet[topPet.Uid] = true
			table.insert(snap.PetsToLock, topPet.Uid)
		end
	end

	snap.PetFusePairs = {}
	local fuseReservedUids = {}
	local senderTradePetMap = {}
	if type(Config.AutoTrade) == "table" and Config.AutoTrade.Enabled == true and Config.AutoTrade.Role == "Sender" and type(Config.AutoTrade.Items) == "table" then
		for _, itName in ipairs(Config.AutoTrade.Items) do
			if type(itName) == "string" and #itName > 0 then
				senderTradePetMap[string.lower(itName)] = true
			end
		end
	end
	for _, group in pairs(petsBySpecies) do
		if #group >= 2 then
			local host = group[1]
			if host.RarityIdx <= 4 and not host.IsLimited and not host.KeepByUser and host.Stars < maxPetStars then
				local hostRemainingRoom = maxPetStars - host.Stars
				for i = #group, 2, -1 do
					local fodder = group[i]
					local fodderReservedForTrade = senderTradePetMap[string.lower(fodder.Name)] or senderTradePetMap[string.lower(fodder.Key)] or senderTradePetMap["mythicpet"]
					local canUnlockMythicFodder = (fodder.RarityIdx == 4) and (not fodder.Shiny) and (not fodder.IsLimited) and (not fodder.KeepByUser) and (not fodderReservedForTrade)
					local lockOk = (not fodder.Locked and not lockUidSet[fodder.Uid]) or canUnlockMythicFodder
					if hostRemainingRoom > 0 and lockOk and not fuseReservedUids[fodder.Uid] and fodder.RarityIdx <= 4 and not fodder.Shiny and not fodder.IsLimited and fodder.Stars == 0 and not fodder.Equipped and fodder.Uid ~= snap.BestPetUid and not fodder.KeepByUser and not fodderReservedForTrade then
						fuseReservedUids[host.Uid] = true
						fuseReservedUids[fodder.Uid] = true
						hostRemainingRoom = hostRemainingRoom - 1
						local pairObj = { TargetUid = host.Uid, FodderUid = fodder.Uid, FodderLocked = fodder.Locked, Name = host.Name }
						table.insert(snap.PetFusePairs, pairObj)
						if not snap.PetFusePair then
							snap.PetFusePair = pairObj
						end
						if #snap.PetFusePairs >= 4 then
							break
						end
					end
				end
			end
			if #snap.PetFusePairs >= 4 then
				break
			end
		end
	end
	if Pets and type(Pets.Extras) == "function" then
		local okEx, exList = SafeFnCall(Pets.Extras, data)
		if okEx and type(exList) == "table" then
			for _, exEntry in ipairs(exList) do
				local exUid = tostring(type(exEntry) == "table" and (exEntry.uid or exEntry.id or "") or exEntry)
				local pr = petByUid[exUid]
				if pr and not pr.KeepByUser and not fuseReservedUids[pr.Uid] and (pr.RarityIdx >= 5 or pr.IsLimited or (pr.RarityIdx >= 4 and pr.Shiny)) then
					if not pr.Locked and not lockUidSet[pr.Uid] then
						lockUidSet[pr.Uid] = true
						table.insert(snap.PetsToLock, pr.Uid)
					end
				end
			end
		end
	end
	local bestPetObj = ownedPets[1]
	if bestPetObj then
		local keepSpeciesForFuse = (bestPetObj.RarityIdx <= 3 and not bestPetObj.IsLimited and bestPetObj.Stars < maxPetStars) and bestPetObj.Key or nil
		for _, pr in ipairs(ownedPets) do
			if pr.RarityIdx <= 3
				and (not pr.Equipped)
				and (pr.Uid ~= snap.BestPetUid)
				and (not fuseReservedUids[pr.Uid])
				and (not pr.IsLimited)
				and (not pr.KeepByUser)
				and (META_DB.Pets[pr.Name] == nil)
				and (pr.Key ~= keepSpeciesForFuse)
			then
				if pr.Locked then
					table.insert(snap.PetsToUnlock, pr.Uid)
				else
					table.insert(snap.PetsToSell, pr.Uid)
				end
			end
		end
	end
	snap.AvailableCapsules = {}
	if Pets and type(Pets.Capsules) == "table" then
		for capIdx, capDef in ipairs(Pets.Capsules) do
			if type(capDef) == "table" then
				local numId = tonumber(capDef.id) or capIdx
				local cnt = 0
				if type(Pets.CapsuleCount) == "function" then
					local okCc, cc = SafeFnCall(Pets.CapsuleCount, data, numId)
					if okCc and tonumber(cc) then
						cnt = math.floor(tonumber(cc))
					end
				end
				if cnt <= 0 and type(capDef.field) == "string" then
					cnt = math.floor(tonumber(data[capDef.field]) or 0)
				end
				if cnt <= 0 and numId == 1 then
					cnt = snap.CapSpins or 0
				end
				if cnt > 0 then
					table.insert(snap.AvailableCapsules, { Id = numId, Count = cnt, Name = tostring(capDef.title or capDef.name or ("Capsule #" .. tostring(numId))) })
					if not snap.ActiveCapsuleId then
						snap.ActiveCapsuleId = numId
						snap.CapSpins = cnt
					end
				end
			end
		end
	end

	local activeCharmKey = ""
	snap.BenchCharmUnequipUids = {}
	if Pets and type(Pets.SkinKeys) == "table" and type(Pets.Eggs) == "function" then
		local curSkin = (#snap.EquippedPetUid > 0 and type(Pets.SkinOn) == "function" and SafeFnResult(Pets.SkinOn, data, snap.EquippedPetUid)) or ""
		activeCharmKey = tostring(curSkin or "")
		local function getCharmScore(sk)
			if type(sk) ~= "string" or #sk == 0 then return 0, 0 end
			local boost = (type(Pets.SkinBoostOf) == "function" and tonumber(SafeFnResult(Pets.SkinBoostOf, sk))) or 0
			local sDef = (type(Pets.Skins) == "table") and Pets.Skins[sk] or nil
			local rar = (type(sDef) == "table" and tonumber(sDef.r)) or 0
			if boost <= 0 and rar > 0 and type(Pets.SkinBoostBy) == "table" then
				boost = tonumber(Pets.SkinBoostBy[rar]) or 0
			end
			return boost, rar
		end
		local curBoost, curRar = getCharmScore(activeCharmKey)
		local bestKey, bestBoost, bestRar = nil, curBoost, curRar
		bestOwnedCharmRarity = curRar
		if type(data.petSkinOn) == "table" and type(data.petBag) == "table" then
			for pUid, wornSk in pairs(data.petSkinOn) do
				local pUidStr = tostring(pUid)
				if pUidStr ~= snap.EquippedPetUid and type(wornSk) == "string" and #wornSk > 0 and data.petBag[pUid] ~= nil then
					table.insert(snap.BenchCharmUnequipUids, pUidStr)
					local _, wRar = getCharmScore(wornSk)
					if wRar > bestOwnedCharmRarity then
						bestOwnedCharmRarity = wRar
					end
				end
			end
		end
		for _, sk in ipairs(Pets.SkinKeys) do
			if type(sk) == "string" then
				local okOwn, ownCnt = SafeFnCall(Pets.Eggs, data, "psk_" .. sk)
				if okOwn and (tonumber(ownCnt) or 0) >= 1 then
					local bVal, rVal = getCharmScore(sk)
					if rVal > bestOwnedCharmRarity then
						bestOwnedCharmRarity = rVal
					end
					if sk ~= activeCharmKey and ((bVal > bestBoost) or (bVal == bestBoost and rVal > bestRar)) then
						bestKey, bestBoost, bestRar = sk, bVal, rVal
					end
				end
			end
		end
		if bestKey and #snap.EquippedPetUid > 0 then
			snap.BestPetCharmUpgrade = {
				SkinKey = bestKey,
				PetId = snap.EquippedPetUid,
				BoostPct = math.floor(bestBoost * 100 + 0.5),
			}
		end
	end

	do
		local sigParts = {}
		for _, tk in ipairs(snap.CurrentTeam4) do
			local hObj = heroByKey[tk]
			table.insert(sigParts, tostring(tk) .. ":" .. ((hObj and hObj.Awakened) and "1" or "0"))
		end
		table.insert(sigParts, "P=" .. tostring(snap.EquippedPetUid or ""))
		table.insert(sigParts, "C=" .. tostring(activeCharmKey))
		snap.TeamSig = table.concat(sigParts, "|")
		ScriptStorage.Stats.CurrentTeamSig = snap.TeamSig
	end
	end)

	RunBridgeSection("Crests", function()
	local mergedKeepCrests = {}
	if type(Config.KeepList) == "table" and type(Config.KeepList.Crests) == "table" then
		for _, cn in ipairs(Config.KeepList.Crests) do
			table.insert(mergedKeepCrests, cn)
		end
	end
	if type(Config.SummonAndRoll.KeepCrests) == "table" then
		for _, cn in ipairs(Config.SummonAndRoll.KeepCrests) do
			table.insert(mergedKeepCrests, cn)
		end
	end
	local keepCrestMap = BuildPriorityLookup(mergedKeepCrests)
	local crestDefs = (Crests and type(Crests.Defs) == "table") and Crests.Defs or {}

	local function resolveCurrentCrestRaw(heroKey)
		if Crests and type(Crests.Of) == "function" then
			local okOf, resOf = SafeFnCall(Crests.Of, data, heroKey)
			if okOf and resOf ~= nil and resOf ~= "" then
				return resOf
			end
		end
		return (type(data.crests) == "table") and data.crests[heroKey] or nil
	end

	local function isRoleMatchedMythicCrest(cid, cName, heroClass)
		local idLow = string.lower(tostring(cid or ""))
		local nmLow = string.lower(tostring(cName or ""))
		local isDrums = (idLow == "crest_drums" or nmLow == "drums of liberation")
		local isTwin = (idLow == "crest_twin" or nmLow == "twin dragon sovereign")
		local isMoon = (idLow == "crest_moon" or nmLow == "moonlight miracle")
		if heroClass == "tank" then
			return isMoon
		elseif heroClass == "support" then
			return isTwin
		elseif heroClass == "healer" then
			return isTwin or isMoon
		else
			return isDrums or isTwin
		end
	end

	local function isGoodCrestForRole(r, cid, cName, heroClass)
		if r >= 5 then return true end
		if r == 4 then return isRoleMatchedMythicCrest(cid, cName, heroClass) end
		local idLow = string.lower(tostring(cid or ""))
		local nmLow = string.lower(tostring(cName or ""))
		if r == 3 then
			local isDragon = (idLow == "crest_dragon" or nmLow == "eternal dragon")
			local isSusanoo = (idLow == "crest_susanoo" or nmLow == "perfect susanoo")
			local isPhoenix = (idLow == "crest_phoenix" or nmLow == "phoenix of rebirth")
			if heroClass == "tank" or heroClass == "healer" then
				return isDragon or isSusanoo
			elseif heroClass == "support" then
				return isDragon or isSusanoo or isPhoenix
			else
				return isSusanoo or isPhoenix
			end
		elseif r == 2 then
			local isWater = (idLow == "crest_water" or nmLow == "water breathing")
			local isFrozen = (idLow == "crest_frozen" or nmLow == "frozen soul")
			local isCrimson = (idLow == "crest_sharingan" or nmLow == "crimson insight")
			if heroClass == "tank" then
				return isCrimson or isWater
			elseif heroClass == "support" or heroClass == "healer" then
				return isFrozen
			else
				return isWater or isFrozen
			end
		elseif r == 1 then
			local isFire = (idLow == "crest_fire" or nmLow == "will of fire")
			local isThunder = (idLow == "crest_thunder" or nmLow == "thunder breathing")
			local isWings = (idLow == "crest_wings" or nmLow == "wings of freedom")
			if heroClass == "tank" or heroClass == "healer" then
				return isFire
			elseif heroClass == "support" then
				return isWings or isFire
			else
				return isThunder or isWings
			end
		end
		return false
	end

	local function getCrestInfo(rawCrest, heroClass)
		if rawCrest == nil or rawCrest == "" then
			return 0, "", 0, ""
		end
		local cid = ""
		if type(rawCrest) == "table" then
			for _, candKey in ipairs({ rawCrest.c, rawCrest.t, rawCrest.key, rawCrest.crest, rawCrest.id }) do
				if candKey ~= nil and tostring(candKey) ~= "" then
					local sKey = tostring(candKey)
					if crestDefs[sKey] ~= nil then
						cid = sKey
						break
					elseif cid == "" then
						cid = sKey
					end
				end
			end
		else
			cid = tostring(rawCrest)
		end
		if cid == "" then
			return 0, "", 0, ""
		end
		local d = crestDefs[cid]
		local r = (type(d) == "table" and (tonumber(d.r) or tonumber(d.rarity)))
			or (type(rawCrest) == "table" and (tonumber(rawCrest.r) or tonumber(rawCrest.rarity)))
			or 1
		local cName = (type(d) == "table" and tostring(d.name or cid)) or cid
		local isFrontTankOrHealer = (heroClass == "tank" or heroClass == "healer")

		local statScore = 0
		if r == 4 and isRoleMatchedMythicCrest(cid, cName, heroClass) then
			statScore = statScore + 260000
		elseif r >= 5 then
			local isVoid = (cid == "crest_void" or string.lower(cName) == "void monarch")
			if (isFrontTankOrHealer and not isVoid) or ((not isFrontTankOrHealer) and isVoid) then
				statScore = statScore + 120000
			end
		end

		local function addStatTable(tbl)
			if type(tbl) ~= "table" then
				return
			end
			for sk, sv in pairs(tbl) do
				if type(sv) == "number" and sk ~= "r" and sk ~= "rarity" and sk ~= "id" and sk ~= "order" then
					local kLow = string.lower(tostring(sk))
					local mult = 900
					if kLow:find("atk") or kLow:find("dmg") or kLow:find("boss") or kLow:find("special") or kLow:find("all") then
						mult = isFrontTankOrHealer and 1000 or 1300
					elseif kLow:find("crit") or kLow:find("spd") or kLow:find("speed") or kLow:find("en") or kLow:find("cdr") then
						mult = 1100
					elseif kLow:find("hp") or kLow:find("def") or kLow:find("heal") or kLow:find("shield") or kLow:find("ls") then
						mult = isFrontTankOrHealer and 1300 or 800
					elseif kLow:find("gem") or kLow:find("luck") or kLow:find("drop") or kLow:find("xp") then
						mult = 750
					end
					local pct = (math.abs(sv) <= 3) and (sv * 100) or sv
					statScore = statScore + math.floor(pct * mult)
				end
			end
		end

		if type(d) == "table" then
			addStatTable(d)
			addStatTable(d.stats)
		end
		if type(rawCrest) == "table" then
			addStatTable(rawCrest.stats or rawCrest)
		end
		if Crests and type(Crests.Lines) == "function" then
			local okLn, lines = SafeFnCall(Crests.Lines, cid)
			if okLn and type(lines) == "table" then
				for _, ln in ipairs(lines) do
					local lineLow = string.lower(tostring(ln or ""))
					for numStr in lineLow:gmatch("([%d%.]+)%%?") do
						local nVal = tonumber(numStr)
						if nVal and nVal > 0 and nVal < 1000 then
							local w = (lineLow:find("atk") or lineLow:find("damage") or lineLow:find("boss")) and 120
								or ((lineLow:find("crit") or lineLow:find("speed") or lineLow:find("energy")) and 100 or 75)
							statScore = statScore + math.floor(nVal * w)
						end
					end
				end
			end
		end

		local prioIdx = keepCrestMap[string.lower(cName)] or keepCrestMap[string.lower(cid)]
		local keepBonus = prioIdx and (50000000 - (prioIdx * 100000)) or 0
		local totalScore = keepBonus + (r * 1000000) + math.clamp(statScore, 0, 900000)
		return r, cName, totalScore, cid
	end

	if data.crestPending ~= nil then
		local pHero, pCid = nil, nil
		if type(data.crestPending) == "table" then
			pHero = data.crestPending.k or data.crestPending.key or data.crestPending.hero
			pCid = data.crestPending.c or data.crestPending.t or data.crestPending.crest or data.crestPending.id or data.crestPending
		elseif type(data.crestPending) == "string" then
			pHero, pCid = data.crestPending:match("^([^|]+)|(.+)$")
		end
		if pHero and pCid then
			local hClass = (heroByKey[pHero] and heroByKey[pHero].Class) or "fighter"
			local curRaw = resolveCurrentCrestRaw(pHero)
			local _, newName, newScore = getCrestInfo(pCid, hClass)
			local _, oldName, oldScore = getCrestInfo(curRaw, hClass)
			local shouldReplace = (newScore > oldScore)
			snap.CrestPending = {
				Action = shouldReplace and "replace" or "keep",
				HeroKey = pHero,
				NewName = newName,
				OldName = oldName,
			}
		end
	elseif #snap.CurrentTeam4 > 0 and ScriptStorage.Stats.FoundationStage ~= nil then
		local fStage = ScriptStorage.Stats.FoundationStage or 1
		local crestPityNow = (Crests and type(Crests.PityOf) == "function" and tonumber(SafeFnResult(Crests.PityOf, data))) or tonumber(data.crestPity) or 0
		local crestPityMax = (Crests and tonumber(Crests.Pity)) or 10000
		local nearSecretPity = (crestPityNow >= (crestPityMax - 12))
		local allSlots = {}
		local eligibleSlots = {}
		for idx, tk in ipairs(snap.CurrentTeam4) do
			local hObj = heroByKey[tk]
			local hClass = (hObj and hObj.Class) or "fighter"
			local hRar = (hObj and tonumber(hObj.RarityRank)) or 1
			local curR, curName, _, curCid = getCrestInfo(resolveCurrentCrestRaw(tk), hClass)
			local isGoodCur = isGoodCrestForRole(curR, curCid, curName, hClass)
			local hasRoleMythic = (curR >= 5) or (curR == 4 and isRoleMatchedMythicCrest(curCid, curName, hClass)) or (keepCrestMap[string.lower(curName)] ~= nil)
			local isStageDone = (fStage == 1) and (curR >= 3) or hasRoleMythic
			local rec = {
				SlotIdx = idx,
				HeroKey = tk,
				Name = (hObj and hObj.Name) or tk,
				Class = hClass,
				HeroRarity = hRar,
				Score = (hObj and hObj.Score) or 0,
				CurR = curR,
				IsGoodAtCurR = isGoodCur,
				HasRoleMythic = hasRoleMythic,
				StageDone = isStageDone,
			}
			table.insert(allSlots, rec)
			if (fStage ~= 2) or (hRar >= 4) then
				table.insert(eligibleSlots, rec)
			end
		end

		local desiredSkip = { [1] = false, [2] = false, [3] = false }
		if #eligibleSlots > 0 then
			for rCheck = 1, 3 do
				local allGoodAtOrAbove = true
				for _, st in ipairs(eligibleSlots) do
					if not (st.CurR > rCheck or (st.CurR == rCheck and st.IsGoodAtCurR)) then
						allGoodAtOrAbove = false
						break
					end
				end
				desiredSkip[rCheck] = allGoodAtOrAbove
			end
		end
		snap.DesiredCrestSkip = desiredSkip

		local emptySlot, commonSlot = nil, nil
		local allEligibleDone = (#eligibleSlots > 0)
		local allEligibleSecret = (#eligibleSlots > 0)
		for _, st in ipairs(eligibleSlots) do
			if st.CurR <= 0 and not emptySlot then emptySlot = st end
			if st.CurR == 1 and not commonSlot then commonSlot = st end
			if not st.StageDone then allEligibleDone = false end
			if st.CurR < 5 then allEligibleSecret = false end
		end

		local eligN = math.max(1, #eligibleSlots)
		if #eligibleSlots == 0 or allEligibleSecret or snap.CrestTokens <= 0 then
			ScriptStorage.Stats.CrestBatchActive = false
			ScriptStorage.Stats.CrestBurstHero = nil
			ScriptStorage.Stats.CrestBurstSteps = 0
		elseif nearSecretPity then
			local bestDps = nil
			for _, st in ipairs(allSlots) do
				if st.CurR < 5 then
					local isMyth = (st.HeroRarity >= 4) and 1 or 0
					local isDps = (st.Class == "ranged" or st.Class == "fighter") and 1 or 0
					local bMyth = (bestDps and bestDps.HeroRarity >= 4) and 1 or 0
					local bDps = (bestDps and (bestDps.Class == "ranged" or bestDps.Class == "fighter")) and 1 or 0
					if (not bestDps) or (isMyth > bMyth) or (isMyth == bMyth and (isDps > bDps or (isDps == bDps and st.Score > bestDps.Score))) then
						bestDps = st
					end
				end
			end
			if bestDps then
				snap.CrestRollTarget = { HeroKey = bestDps.HeroKey, Name = bestDps.Name, Phase = "PityCarry", CurR = bestDps.CurR, SlotIdx = bestDps.SlotIdx, TeamCount = eligN, RollsToPity = math.max(1, crestPityMax - crestPityNow) }
			end
		elseif emptySlot then
			ScriptStorage.Stats.CrestBatchActive = false
			snap.CrestRollTarget = { HeroKey = emptySlot.HeroKey, Name = emptySlot.Name, Phase = "FillEmpty", CurR = 0, SlotIdx = emptySlot.SlotIdx, TeamCount = eligN }
		elseif commonSlot then
			ScriptStorage.Stats.CrestBatchActive = false
			snap.CrestRollTarget = { HeroKey = commonSlot.HeroKey, Name = commonSlot.Name, Phase = "CommonStep", CurR = 1, SlotIdx = commonSlot.SlotIdx, TeamCount = eligN }
		elseif not allEligibleDone then
			ScriptStorage.Stats.CrestBatchActive = false
			local activeBurstSt = nil
			if ScriptStorage.Stats.CrestBurstHero then
				for _, st in ipairs(eligibleSlots) do
					if st.HeroKey == ScriptStorage.Stats.CrestBurstHero then
						activeBurstSt = st
						break
					end
				end
				local tokenSpent = math.max(0, (tonumber(ScriptStorage.Stats.CrestBurstStartTokens) or snap.CrestTokens) - snap.CrestTokens)
				local stepsSpent = tonumber(ScriptStorage.Stats.CrestBurstSteps) or 0
				if (not activeBurstSt) or activeBurstSt.StageDone or tokenSpent >= 100 or stepsSpent >= 100 then
					ScriptStorage.Stats.CrestBurstHero = nil
					ScriptStorage.Stats.CrestBurstSteps = 0
					ScriptStorage.Stats.CrestRoundRobinIdx = ((tonumber(ScriptStorage.Stats.CrestRoundRobinIdx) or 1) % eligN) + 1
					activeBurstSt = nil
				end
			end
			if (not activeBurstSt) and snap.CrestTokens >= 100 then
				local startIdx = math.clamp(tonumber(ScriptStorage.Stats.CrestRoundRobinIdx) or 1, 1, eligN)
				for offset = 0, eligN - 1 do
					local sIdx = ((startIdx - 1 + offset) % eligN) + 1
					local st = eligibleSlots[sIdx]
					if st and not st.StageDone then
						ScriptStorage.Stats.CrestBurstHero = st.HeroKey
						ScriptStorage.Stats.CrestBurstStartTokens = snap.CrestTokens
						ScriptStorage.Stats.CrestBurstSteps = 0
						ScriptStorage.Stats.CrestRoundRobinIdx = sIdx
						activeBurstSt = st
						break
					end
				end
			end
			if activeBurstSt then
				snap.CrestRollTarget = {
					HeroKey = activeBurstSt.HeroKey,
					Name = activeBurstSt.Name,
					Phase = "StepUp",
					CurR = activeBurstSt.CurR,
					SlotIdx = activeBurstSt.SlotIdx,
					TeamCount = eligN,
					TargetR = (fStage == 1) and 3 or 4,
					SkipEpic = (desiredSkip[2] == true),
					SkipLeg = (desiredSkip[3] == true),
				}
			end
		elseif fStage >= 2 then
			local batchNeed = math.max(100, tonumber(Config.SummonAndRoll.CrestSecretBatchThreshold) or 1000)
			if snap.CrestTokens >= batchNeed then
				ScriptStorage.Stats.CrestBatchActive = true
			elseif snap.CrestTokens <= 20 then
				ScriptStorage.Stats.CrestBatchActive = false
			end
			if ScriptStorage.Stats.CrestBatchActive and snap.CrestTokens > 20 then
				local secretOrder = {}
				for _, st in ipairs(eligibleSlots) do
					if st.CurR < 5 then table.insert(secretOrder, st) end
				end
				local ROLE_SECRET_PRIO = { ranged = 4, fighter = 4, support = 3, healer = 2, tank = 1 }
				table.sort(secretOrder, function(a, b)
					local pa, pb = ROLE_SECRET_PRIO[a.Class] or 3, ROLE_SECRET_PRIO[b.Class] or 3
					if pa ~= pb then return pa > pb end
					return a.Score > b.Score
				end)
				local topTarget = secretOrder[1]
				if topTarget then
					snap.CrestRollTarget = { HeroKey = topTarget.HeroKey, Name = topTarget.Name, Phase = "SecretBatch", CurR = topTarget.CurR, SlotIdx = topTarget.SlotIdx, TeamCount = eligN }
				end
			end
		end
	end
	end)

	RunBridgeSection("Kitchen", function()
	if Ramen then
		if type(Ramen.Meal) == "function" then
			local okM, curMeal = SafeFnCall(Ramen.Meal, data, now)
			if okM and type(curMeal) == "table" and curMeal.id then
				local mDef = (type(Ramen.MealById) == "table") and Ramen.MealById[curMeal.id] or nil
				local mName = (type(mDef) == "table" and mDef.name) or tostring(curMeal.id)
				local leftSec = tonumber(curMeal.left) or math.max(0, (tonumber(curMeal.ends) or 0) - now)
				snap.ActiveMeal = { Id = tostring(curMeal.id), Name = mName, Left = leftSec }
				pd.ActiveFood = string.format("%s (%dm)", mName, math.max(1, math.floor(leftSec / 60)))
			else
				pd.ActiveFood = "None"
			end
		end
		local mealIds = { "parfait", "taiyaki", "dragonbun", "sushi", "firecurry", "shavedice", "meatbone", "ramen", "dango", "onigiri" }
		for _, mid in ipairs(mealIds) do
			local have = 0
			if type(Ramen.Food) == "function" then
				local okH, hVal = SafeFnCall(Ramen.Food, data, mid)
				if okH and tonumber(hVal) then
					have = math.floor(tonumber(hVal))
				end
			elseif type(data.foods) == "table" then
				have = math.floor(tonumber(data.foods[mid]) or 0)
			end
			snap.MealsInBag[mid] = have
			if type(Ramen.CanCook) == "function" then
				local okCk, canCk = SafeFnCall(Ramen.CanCook, data, mid)
				snap.CookableMeals[mid] = (okCk and canCk == true)
			end
		end
	end
	end)

	local ownedGearList = {}
	local mainTeamFilledSlots = 0
	local mainTeamMinGearRarity = 0
	local mainTeamMinGearScore = 0
	local mainTeamMythicCount = 0
	local usableMythicGearCount = 0
	local mainTeamMythicUpgradeGemsNeeded = 0
	RunBridgeSection("GearAndBlacksmith", function()
	local wearerByGear = {}
	local heroSlots = {}
	if type(data.equip) == "table" then
		for hKey, slots in pairs(data.equip) do
			if type(slots) == "table" then
				heroSlots[hKey] = {}
				for sIdx, gId in pairs(slots) do
					local slotNum = tonumber(sIdx)
					if slotNum and gId and tostring(gId) ~= "" then
						local gIdStr = tostring(gId)
						wearerByGear[gIdStr] = { HeroKey = hKey, Slot = slotNum }
						heroSlots[hKey][slotNum] = gIdStr
					end
				end
			end
		end
	end

	local keepGearMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Gear or nil)
	local tradeGearMap = (type(Config.AutoTrade) == "table" and Config.AutoTrade.Enabled == true and type(Config.AutoTrade.Items) == "table")
		and BuildPriorityLookup(Config.AutoTrade.Items)
		or {}
	local hasProtectedLegendaryGear = false
	if (next(keepGearMap) ~= nil or next(tradeGearMap) ~= nil) and Equip and type(Equip.Defs) == "table" then
		for defKey, defObj in pairs(Equip.Defs) do
			if type(defObj) == "table" then
				local dkL = string.lower(tostring(defKey))
				local dnL = string.lower(tostring(defObj.name or ""))
				if keepGearMap[dkL] or keepGearMap[dnL] or tradeGearMap[dkL] or tradeGearMap[dnL] then
					hasProtectedLegendaryGear = true
					break
				end
			end
		end
	end
	local gearById = {}
	local gearByType = {}
	if type(data.gear) == "table" then
		for gearId, g in pairs(data.gear) do
			if type(g) == "table" and g.t then
				local gIdStr = tostring(gearId)
				local gType = tostring(g.t)
				local gDef = (Equip and type(Equip.Def) == "function") and SafeFnResult(Equip.Def, gType) or nil
				local gName = (type(gDef) == "table" and gDef.name) or gType
				local rIdx = tonumber(g.r) or 1
				local gearRarities = (Meta and type(Meta.GearRarities) == "table" and Meta.GearRarities)
					or (Equip and type(Equip.GearRarities) == "table" and Equip.GearRarities)
					or nil
				local rInfo = gearRarities and gearRarities[rIdx] or nil
				local rName = (type(rInfo) == "table" and tostring(rInfo.name))
					or (rIdx >= 8 and "Divine" or rIdx == 7 and "Secret" or rIdx == 6 and "Limited" or rIdx == 5 and "Mythic" or rIdx == 4 and "Legendary" or rIdx == 3 and "Epic" or rIdx == 2 and "Rare" or "Common")
				local upLv = math.floor(tonumber(g.l) or 0)
				local locked = (g.lk == true)
				local gradeId = ""
				if Equip and type(Equip.Grade) == "function" then
					local okGr, gr = SafeFnCall(Equip.Grade, g)
					if okGr then
						gradeId = (type(gr) == "table" and tostring(gr.id or "")) or tostring(gr or "")
					end
				end
				local keepGearByUser = (keepGearMap[string.lower(gName)] ~= nil) or (keepGearMap[string.lower(gType)] ~= nil)
					or (tradeGearMap[string.lower(gName)] ~= nil) or (tradeGearMap[string.lower(gType)] ~= nil)
				local metaG = META_DB.Gear[gName]
				local statCount = 0
				local hasHpSt, hasDefSt = false, false
				if type(gDef) == "table" and type(gDef.stats) == "table" then
					for _, stName in pairs(gDef.stats) do
						statCount = statCount + 1
						local sn = string.lower(tostring(stName))
						if sn == "hp" then hasHpSt = true end
						if sn == "dr" or sn == "heal" or sn == "dodge" then hasDefSt = true end
					end
				end
				local EXPLICIT_DEF_GEAR = {
					eq_tw_mantle = true, eq_ef_helm = true, eq_ds_mantle = true, eq_v2_mask = true, eq_n2_book = true, eq_nr_mantle = true, eq_rd_heart = true, eq_tw_pendant = true,
					eq_sb_mantle = true, eq_sb_throne = true, eq_wb_carapace = true, eq_sk_bulwark = true, eq_vd_cape = true, eq_sk_cloak = true, eq_sk_rose = true, eq_sk_crown = true,
					eq_sb_robe = true, eq_el_plate = true, eq_s2_hat = true, eq_gb_cloak = true, eq_en_gauntlet = true, eq_ed_crown = true, eq_sl_crown = true, eq_ew_mane = true,
					eq_ow_cloak = true, eq_ow_shawl = true, eq_rp_cloak = true,
				}
				local gearRole = (EXPLICIT_DEF_GEAR[gType] or (hasHpSt and hasDefSt)) and "def" or "atk"
				local GEAR_FOUNDATION_TIER = {
					eq_ow_mask = 20, eq_ow_arm = 10, eq_ow_cloak = 10,
					eq_rp_mask = 20, eq_rp_case = 10, eq_rp_cloak = 10,
					eq_tw_bow = 10, eq_tw_mantle = 10,
					eq_rd_gun = 9, eq_ff_core = 9, eq_n2_aces = 9, eq_ef_helm = 9,
					eq_db_core = 8, eq_c2_cube = 8, eq_op_ring = 8, eq_cm_mantle = 8, eq_s2_headband = 8, eq_se_wrap = 8,
					eq_ds_mantle = 8, eq_v2_mask = 8, eq_n2_book = 8, eq_nr_mantle = 8,
					eq_gb_cube = 7, eq_rd_heart = 7,
					eq_gl_katana = 5,
				}
				local tierRank = GEAR_FOUNDATION_TIER[gType]
				if not tierRank then
					if rIdx >= 7 then tierRank = 20
					elseif rIdx == 6 then tierRank = (statCount >= 4) and 10 or 4
					elseif rIdx == 5 then tierRank = (statCount >= 4) and 8 or 4
					else tierRank = rIdx end
				end
				local permBonus = (rIdx >= 5 and rIdx <= 6 and tierRank >= 8) and 220000 or 0
				local score = (rIdx * 2000000)
					+ permBonus
					+ ((rIdx >= 5 and rIdx <= 6) and (tierRank * 60000) or 0)
					+ ((metaG and metaG.Weight or 0) * 100)
					+ (upLv * 20000)
					+ (GradeTierScore(gradeId) * 15000)
				local wearer = wearerByGear[gIdStr]
				local gearImgCandidates = {
					type(gDef) == "table" and (gDef.img or gDef.icon or gDef.art) or nil,
					gType,
				}
				local gearSpriteInfo = ResolveSpriteDescriptor(Assets, gearImgCandidates)
				local refOreCost = 25
				if rIdx >= 5 and Meta and type(Meta.ReforgeCostOf) == "function" then
					local okRc, rcTbl = SafeFnCall(Meta.ReforgeCostOf, g)
					if okRc and type(rcTbl) == "table" and tonumber(rcTbl.ore) and tonumber(rcTbl.ore) > 0 then
						refOreCost = math.floor(tonumber(rcTbl.ore))
					end
				end
				local gRec = {
					Id = gIdStr,
					TypeKey = gType,
					Name = gName,
					Rarity = rName,
					RarityIdx = rIdx,
					StatCount = statCount,
					GearRole = gearRole,
					TierRank = tierRank,
					UpgradeLevel = upLv,
					Grade = gradeId,
					ReforgeOreCost = refOreCost,
					Locked = locked,
					KeepByUser = keepGearByUser,
					IconKey = gearImgCandidates[1] or gType,
					SpriteInfo = gearSpriteInfo,
					Wearer = wearer and wearer.HeroKey or nil,
					WearerSlot = wearer and wearer.Slot or nil,
					InMainTeam = (wearer ~= nil and inTeamSet[wearer.HeroKey] ~= nil),
					Score = score,
				}
				table.insert(ownedGearList, gRec)
				gearById[gIdStr] = gRec
				gearByType[gType] = gearByType[gType] or {}
				table.insert(gearByType[gType], gRec)

				local isSenderAutoTrade = (type(Config.AutoTrade) == "table" and Config.AutoTrade.Enabled == true and Config.AutoTrade.Role == "Sender")
				local skipSenderTradeGearLock = isSenderAutoTrade and (wearer == nil) and (rIdx >= AUTO_TRADE_HIGH_VALUE.MinGearRarityAuto or AUTO_TRADE_HIGH_VALUE.Gear[gType] == true or (rIdx >= 5 and gradeId == "X"))
				local isSpecial = (not keepGearByUser) and ((rIdx >= 6) or (gradeId == "X") or (type(gDef) == "table" and (gDef.limited or gDef.secret or gDef.divine)))
				if isSpecial and not locked and not skipSenderTradeGearLock and not ScriptStorage.Stats.TradeLockHold then
					table.insert(snap.GearToLock, gIdStr)
				end
				local rareGearTag = ((type(gDef) == "table" and gDef.limited) and not RARE_RARITIES[rName]) and "Limited" or rName
				RegisterRareFingerprint("gear:" .. gIdStr, "Gear", gName, rareGearTag)
			end
		end
	end
	table.sort(ownedGearList, function(a, b)
		return a.Score > b.Score
	end)
	ScriptStorage.OwnedGear = ownedGearList

	local reservedGear = {}
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		for sIdx = 1, 2 do
			local curId = slots[sIdx]
			if curId and gearById[curId] then
				reservedGear[curId] = tk
			end
		end
	end
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		local hObj = heroByKey[tk]
		local isSupportOrTank = hObj and (hObj.Class == "tank" or hObj.Class == "healer" or hObj.Class == "support") or false
		local plannedSlots = { [1] = slots[1], [2] = slots[2] }
		local otherType = {}
		local function evalEquipForRole(piece, wantRole)
			if not piece then return -1 end
			local roleBonus = (piece.GearRole == wantRole) and 220000 or 0
			local fourStatBonus = ((piece.StatCount or 4) >= 4) and 40000 or 0
			return piece.Score + roleBonus + fourStatBonus
		end
		for sIdx = 1, 2 do
			local curId = plannedSlots[sIdx]
			local curG = curId and gearById[curId] or nil
			local otherId = plannedSlots[sIdx == 1 and 2 or 1]
			local otherG = otherId and gearById[otherId] or nil
			otherType[sIdx] = otherG and otherG.TypeKey or nil
			local wantRole = "atk"
			if isSupportOrTank then
				if otherG and otherG.GearRole == "def" then
					wantRole = "atk"
				elseif otherG and otherG.GearRole == "atk" then
					wantRole = "def"
				else
					wantRole = (sIdx == 1) and "def" or "atk"
				end
			end

			local curEval = curG and evalEquipForRole(curG, wantRole) or -1
			local bestCand, bestEval = nil, curEval + 5000
			for _, cand in ipairs(ownedGearList) do
				local usedByTeam = reservedGear[cand.Id]
				if (usedByTeam == nil) and (cand.Wearer == nil) and (cand.TypeKey ~= otherType[sIdx]) then
					local candEval = evalEquipForRole(cand, wantRole)
					if (not curG) or (candEval > bestEval) then
						bestCand = cand
						bestEval = candEval
					end
				end
			end
			if bestCand then
				reservedGear[bestCand.Id] = tk
				if curG then
					reservedGear[curG.Id] = nil
				end
				plannedSlots[sIdx] = bestCand.Id
				table.insert(snap.GearEquipOps, {
					HeroKey = tk,
					Slot = sIdx,
					GearId = bestCand.Id,
					Name = bestCand.Name,
				})
				if #snap.GearEquipOps >= 8 then
					break
				end
			end
		end
		if #snap.GearEquipOps >= 8 then
			break
		end
	end

	local maxSafeLv = Config.Blacksmith.MaxSafeUpgradeLevel or 5
	local upCostFn = (Meta and type(Meta.UpgradeCost) == "function" and Meta.UpgradeCost) or (Equip and type(Equip.UpgradeCost) == "function" and Equip.UpgradeCost) or nil
	local function calcGearStepCost(rIdx, lvNow, rawPiece)
		if upCostFn then
			local sample = (rawPiece and lvNow == (tonumber(rawPiece.l) or 0)) and rawPiece or { r = rIdx, l = lvNow }
			local okUc, uc = SafeFnCall(upCostFn, sample)
			if okUc and tonumber(uc) and tonumber(uc) > 0 then
				return math.floor(tonumber(uc))
			end
		end
		local baseStep = (rIdx >= 7 and 3200) or (rIdx >= 5 and 2400) or (rIdx == 4 and 160) or 80
		return baseStep * (lvNow + 1)
	end
	local upgradeCands = {}
	local mythicCapByType = {}
	for _, g in ipairs(ownedGearList) do
		if g.RarityIdx >= 5 then
			mythicCapByType[g.TypeKey] = math.min(4, (mythicCapByType[g.TypeKey] or 0) + 1)
		end
	end
	usableMythicGearCount = 0
	for _, cntType in pairs(mythicCapByType) do
		usableMythicGearCount = usableMythicGearCount + cntType
	end
	usableMythicGearCount = math.min(8, usableMythicGearCount)
	mainTeamMythicCount = 0
	mainTeamMythicUpgradeGemsNeeded = 0
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		for sIdx = 1, 2 do
			local gId = slots[sIdx]
			local g = gId and gearById[gId] or nil
			if g then
				if g.RarityIdx >= 5 then
					mainTeamMythicCount = mainTeamMythicCount + 1
					if g.UpgradeLevel < maxSafeLv then
						local rawP = type(data.gear) == "table" and data.gear[g.Id] or nil
						for lvStep = g.UpgradeLevel, maxSafeLv - 1 do
							mainTeamMythicUpgradeGemsNeeded = mainTeamMythicUpgradeGemsNeeded + calcGearStepCost(g.RarityIdx, lvStep, rawP)
						end
					end
				end
				if g.UpgradeLevel < maxSafeLv then
					local rawPiece = type(data.gear) == "table" and data.gear[g.Id] or nil
					local upCost = calcGearStepCost(g.RarityIdx, g.UpgradeLevel, rawPiece)
					local petPriorityFloor = (snap.Level >= 50 and bestOwnedPetRarity < 4 and snap.Gems < 60000) and 25000 or 0
					local minReserve = (g.RarityIdx >= 5 or snap.Level < 50) and petPriorityFloor or math.max(petPriorityFloor, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0)
					if (snap.Gems - minReserve) >= upCost then
						table.insert(upgradeCands, {
							Id = g.Id,
							Name = g.Name,
							RarityIdx = g.RarityIdx,
							UpgradeLevel = g.UpgradeLevel,
							Steps = math.max(1, maxSafeLv - g.UpgradeLevel),
						})
					end
				end
				local maxUpLv = (Meta and tonumber(Meta.GearMaxLevel)) or 5
				local maxBrkLv = (Meta and tonumber(Meta.GearBreakMax)) or 10
				if (not snap.GearLimitBreak) and g.RarityIdx <= 5 and g.UpgradeLevel >= maxUpLv and g.UpgradeLevel < maxBrkLv and gearByType[g.TypeKey] and #gearByType[g.TypeKey] >= 2 then
					local rawPiece = type(data.gear) == "table" and data.gear[g.Id] or nil
					local breakNeed = 1
					if Meta and type(Meta.BreakNeed) == "function" then
						local okBn, bn = SafeFnCall(Meta.BreakNeed, rawPiece or { t = g.TypeKey, r = g.RarityIdx, l = g.UpgradeLevel })
						if okBn and tonumber(bn) and tonumber(bn) >= 1 then
							breakNeed = math.floor(tonumber(bn))
						end
					end
					local breakCost = 0
					if Meta and type(Meta.BreakCost) == "function" then
						local okBc, bc = SafeFnCall(Meta.BreakCost, rawPiece or { t = g.TypeKey, r = g.RarityIdx, l = g.UpgradeLevel })
						if okBc then
							local nBc = (type(bc) == "table") and tonumber(bc.gems) or tonumber(bc)
							if nBc and nBc > 0 then
								breakCost = math.floor(nBc)
							end
						end
					end
					local petPriorityFloor = (snap.Level >= 50 and bestOwnedPetRarity < 4 and snap.Gems < 60000) and 25000 or 0
					local breakReserve = (g.RarityIdx >= 5 or snap.Level < 50) and petPriorityFloor or math.max(petPriorityFloor, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0)
					if breakCost <= 0 or (snap.Gems - breakReserve) >= breakCost then
						local dupCandidates = {}
						for _, dup in ipairs(gearByType[g.TypeKey]) do
							local sameRarity = (dup.RarityIdx == g.RarityIdx)
							local safeMythicDup = (g.RarityIdx <= 4) or ((dup.UpgradeLevel == 0) and (dup.Grade ~= "X") and (dup.Score <= g.Score))
							if dup.Id ~= g.Id and sameRarity and safeMythicDup and not dup.Locked and not dup.Wearer and not dup.KeepByUser then
								table.insert(dupCandidates, dup)
							end
						end
						if #dupCandidates >= breakNeed then
							table.sort(dupCandidates, function(a, b)
								if a.UpgradeLevel ~= b.UpgradeLevel then return a.UpgradeLevel < b.UpgradeLevel end
								return a.Score < b.Score
							end)
							local fodderIds = {}
							for fi = 1, breakNeed do
								table.insert(fodderIds, dupCandidates[fi].Id)
							end
							snap.GearLimitBreak = { Id = g.Id, Fodders = fodderIds, Name = g.Name }
						end
					end
				end
			end
		end
	end
	if #upgradeCands > 0 then
		table.sort(upgradeCands, function(a, b)
			if a.RarityIdx ~= b.RarityIdx then return a.RarityIdx > b.RarityIdx end
			return a.UpgradeLevel < b.UpgradeLevel
		end)
		snap.GearUpgradeId = upgradeCands[1].Id
		snap.GearUpgradeName = upgradeCands[1].Name
		snap.GearUpgradeSteps = upgradeCands[1].Steps
	end

	local needLimitBreakDupes = {}
	local filledTeamGearSlots = 0
	local minMainTeamGearScore = math.huge
	local minMainTeamRarity = math.huge
	local minMainTeamGradeAtFloor = math.huge
	local minMainTeamGradeAll = math.huge
	local minMainTeamMythicTier = math.huge
	local minMainTeamMythicStats = math.huge
	local mainTeamGearLvSum = 0
	local maxUpLvCap = (Meta and tonumber(Meta.GearMaxLevel)) or 5
	local breakCap = (Meta and tonumber(Meta.GearBreakMax)) or 10
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		for sIdx = 1, 2 do
			local g = slots[sIdx] and gearById[slots[sIdx]] or nil
			if g then
				filledTeamGearSlots = filledTeamGearSlots + 1
				mainTeamGearLvSum = mainTeamGearLvSum + (tonumber(g.UpgradeLevel) or 0)
				if g.Score < minMainTeamGearScore then
					minMainTeamGearScore = g.Score
				end
				local gGradeScore = math.max(1, GradeTierScore(g.Grade))
				if gGradeScore < minMainTeamGradeAll then
					minMainTeamGradeAll = gGradeScore
				end
				if g.RarityIdx < minMainTeamRarity then
					minMainTeamRarity = g.RarityIdx
					minMainTeamGradeAtFloor = gGradeScore
				elseif g.RarityIdx == minMainTeamRarity and gGradeScore < minMainTeamGradeAtFloor then
					minMainTeamGradeAtFloor = gGradeScore
				end
				if g.RarityIdx == 5 then
					if (g.TierRank or 0) < minMainTeamMythicTier then
						minMainTeamMythicTier = g.TierRank or 0
					end
					if (g.StatCount or 0) < minMainTeamMythicStats then
						minMainTeamMythicStats = g.StatCount or 0
					end
				end
				if Config.Blacksmith.AutoLimitBreakWithDupes and g.RarityIdx <= 5 and g.UpgradeLevel < breakCap then
					local needCnt = 0
					if Meta and type(Meta.BreakNeed) == "function" then
						for lvStep = math.max(maxUpLvCap, g.UpgradeLevel), breakCap - 1 do
							local okBn, bn = SafeFnCall(Meta.BreakNeed, { t = g.TypeKey, r = g.RarityIdx, l = lvStep })
							needCnt = needCnt + ((okBn and tonumber(bn) and tonumber(bn) >= 1) and math.floor(tonumber(bn)) or 1)
						end
					else
						needCnt = math.max(1, breakCap - g.UpgradeLevel)
					end
					local lbKey = tostring(g.RarityIdx) .. ":" .. tostring(g.TypeKey)
					needLimitBreakDupes[lbKey] = (needLimitBreakDupes[lbKey] or 0) + needCnt
				end
			end
		end
	end
	local teamHasFull4Heroes = (#snap.CurrentTeam4 >= 4)
	local teamGearFull = teamHasFull4Heroes and (filledTeamGearSlots >= 8)
	if not teamGearFull then
		minMainTeamRarity = 0
		minMainTeamGradeAtFloor = 0
		minMainTeamGradeAll = 0
	end
	mainTeamFilledSlots = filledTeamGearSlots
	mainTeamMinGearRarity = minMainTeamRarity
	mainTeamMinGearScore = (minMainTeamGearScore == math.huge) and 0 or minMainTeamGearScore
	if type(snap.TeamSig) == "string" and #snap.TeamSig > 0 then
		snap.TeamSig = snap.TeamSig .. "|G=" .. tostring(mainTeamMythicCount) .. ":" .. tostring(mainTeamGearLvSum)
		ScriptStorage.Stats.CurrentTeamSig = snap.TeamSig
	end

	local function keepTiersWithTwoStepGap(floorGradeScore)
		local cutoff = (tonumber(floorGradeScore) or 0) - 2
		if cutoff <= 0 then
			return "SABCD"
		end
		local out = {}
		local TIER_SCORES = { { "S", 5 }, { "A", 4 }, { "B", 3 }, { "C", 2 }, { "D", 1 } }
		for _, pair in ipairs(TIER_SCORES) do
			if pair[2] > cutoff then
				table.insert(out, pair[1])
			end
		end
		return (#out > 0) and table.concat(out, "") or "S"
	end

	local desiredKeep = { common = "SABCD", epic = "SABCD", legendary = "SABCD", mythic = "SABCD" }
	if teamGearFull then
		if minMainTeamRarity >= 4 then
			desiredKeep.common = ""
		elseif minMainTeamRarity == 3 then
			desiredKeep.common = "SA"
		else
			desiredKeep.common = keepTiersWithTwoStepGap(minMainTeamGradeAtFloor)
		end
		if minMainTeamRarity >= 5 then
			desiredKeep.epic = ""
		elseif minMainTeamRarity == 4 then
			desiredKeep.epic = "SA"
		elseif minMainTeamRarity == 3 then
			desiredKeep.epic = keepTiersWithTwoStepGap(minMainTeamGradeAtFloor)
		end
		if minMainTeamRarity >= 5 then
			desiredKeep.legendary = hasProtectedLegendaryGear and "SABCD" or ""
		elseif minMainTeamRarity == 4 then
			desiredKeep.legendary = hasProtectedLegendaryGear and "SABCD" or keepTiersWithTwoStepGap(minMainTeamGradeAtFloor)
		end
		desiredKeep.mythic = "SABCD"
	end
	snap.DesiredAutoKeep = desiredKeep
	local curAk = type(data.autoKeep) == "table" and data.autoKeep or nil
	local akMatches = false
	if curAk == nil then
		akMatches = (desiredKeep.common == "SABCD" and desiredKeep.epic == "SABCD" and desiredKeep.legendary == "SABCD" and desiredKeep.mythic == "SABCD")
	else
		local function akVal(k) return (curAk[k] == nil) and "SABCD" or tostring(curAk[k]) end
		akMatches = (akVal("common") == desiredKeep.common)
			and (akVal("epic") == desiredKeep.epic)
			and (akVal("legendary") == desiredKeep.legendary)
			and (akVal("mythic") == desiredKeep.mythic)
	end
	snap.AutoKeepConfigured = akMatches

	local realGearBagCap = 350 + (snap.RawPassOwn.bag and ((Meta and tonumber(Meta.BagBonus)) or 250) or 0)
	if Meta and type(Meta.BagCap) == "function" then
		BypassPassHook = true
		local okGCap, srvGearCap = SafeFnCall(Meta.BagCap, data)
		BypassPassHook = false
		if okGCap and tonumber(srvGearCap) and tonumber(srvGearCap) >= 100 then
			realGearBagCap = math.floor(tonumber(srvGearCap))
		end
	end
	local bagNearlyFull = (#ownedGearList >= (realGearBagCap - 12))
	local eighthBestScore = (ownedGearList[8] and ownedGearList[8].Score) or 0

	local pendingEquipIds = {}
	for _, op in ipairs(snap.GearEquipOps) do
		pendingEquipIds[op.GearId] = true
	end

	local keepBetterMythicId = {}
	local seenBetterMythicType = {}
	if teamGearFull and minMainTeamRarity >= 5 then
		for idxG = 1, #ownedGearList do
			local g = ownedGearList[idxG]
			if (not g.Wearer) and g.RarityIdx == 5 and (not seenBetterMythicType[g.TypeKey]) then
				if ((g.StatCount or 0) > minMainTeamMythicStats) or ((g.TierRank or 0) > minMainTeamMythicTier) then
					seenBetterMythicType[g.TypeKey] = true
					keepBetterMythicId[g.Id] = true
				end
			end
		end
	end

	snap.BenchGearToUnequip = {}
	snap.BagGearToSalvage = {}
	local canSalvageNow = (#snap.GearEquipOps == 0)
	for idxG = #ownedGearList, 1, -1 do
		local g = ownedGearList[idxG]
		if g.Wearer and g.WearerSlot then
			if inTeamSet[g.Wearer] == nil and not pendingEquipIds[g.Id] then
				table.insert(snap.BenchGearToUnequip, { HeroKey = g.Wearer, Slot = g.WearerSlot, GearId = g.Id })
			end
		elseif canSalvageNow
			and (not pendingEquipIds[g.Id])
			and (not g.Locked)
			and (not g.KeepByUser)
			and (g.Grade ~= "X")
			and (g.RarityIdx <= 5)
		then
			local lbKey = tostring(g.RarityIdx) .. ":" .. tostring(g.TypeKey)
			if g.RarityIdx <= 4 then
				if teamGearFull then
					if (needLimitBreakDupes[lbKey] or 0) > 0 then
						needLimitBreakDupes[lbKey] = needLimitBreakDupes[lbKey] - 1
					elseif g.RarityIdx <= minMainTeamRarity then
						table.insert(snap.BagGearToSalvage, g.Id)
					end
				elseif bagNearlyFull and (idxG > 12) and (g.Score < eighthBestScore) then
					table.insert(snap.BagGearToSalvage, g.Id)
				end
			elseif g.RarityIdx == 5 and teamGearFull and minMainTeamRarity >= 5 then
				if g.UpgradeLevel == 0 and (needLimitBreakDupes[lbKey] or 0) > 0 then
					needLimitBreakDupes[lbKey] = needLimitBreakDupes[lbKey] - 1
				elseif (not AUTO_TRADE_HIGH_VALUE.Gear[g.TypeKey])
					and (not keepBetterMythicId[g.Id])
				then
					table.insert(snap.BagGearToSalvage, g.Id)
				end
			end
		end
	end

	if filledTeamGearSlots < (math.min(4, #snap.CurrentTeam4) * 2)
		and Equip and type(Equip.Order) == "table" and type(Equip.Maps) == "table"
		and Meta and type(Meta.CraftCostOf) == "function" and type(Meta.Frags) == "function" and type(Meta.MapReached) == "function"
	then
		for idx = #Equip.Order, 1, -1 do
			local pKey = Equip.Order[idx]
			local okCost, cost = SafeFnCall(Meta.CraftCostOf, pKey)
			if okCost and type(cost) == "table" and cost.map and tonumber(cost.frags) and tonumber(cost.frags) > 0 then
				local mapObj = Equip.Maps[cost.map]
				if not (type(mapObj) == "table" and mapObj.boss) then
					local okReach, reached = SafeFnCall(Meta.MapReached, data, cost.map)
					local okFr, haveFrags = SafeFnCall(Meta.Frags, data, cost.map)
					local oreNeed = tonumber(cost.ore) or 0
					if okReach and reached == true and okFr and (tonumber(haveFrags) or 0) >= tonumber(cost.frags) and snap.Ore >= oreNeed then
						snap.CraftableGearPieceKey = pKey
						break
					end
				end
			end
		end
	end

	if data.smithPending ~= nil and type(data.smithPending) == "table" then
		local sp = data.smithPending
		local curG = sp.id and gearById[tostring(sp.id)] or nil
		local newGrade = ""
		if Equip and type(Equip.Grade) == "function" and curG then
			local mockNew = { t = curG.TypeKey, r = curG.RarityIdx, l = curG.UpgradeLevel, s = sp.s }
			local okNg, ng = SafeFnCall(Equip.Grade, mockNew)
			if okNg then
				newGrade = (type(ng) == "table" and tostring(ng.id or "")) or tostring(ng or "")
			end
		end
		local takeNew = GradeTierScore(newGrade) > GradeTierScore(curG and curG.Grade or "")
		snap.GearSmithPending = { Action = takeNew and "take" or "keep" }
	end
	end)

	RunBridgeSection("ModesAndStory", function()
	if WorldBoss then
		local okUp, isUp = SafeFnCall(WorldBoss.Up, now)
		snap.WorldBossUp = (okUp and isUp == true)
		local okEp, ep = SafeFnCall(WorldBoss.Epoch, now)
		snap.WorldBossEpoch = (okEp and tonumber(ep)) or 0
	end

	if BossRush then
		local okRl, rl = SafeFnCall(BossRush.RestLeft, data.rushClearAt, now)
		snap.RushRestLeft = (okRl and tonumber(rl)) or 0
	end

	local elemKeysCount = (Pets and type(Pets.Eggs) == "function" and tonumber(SafeFnResult(Pets.Eggs, data, "ekey"))) or snap.ElemKeys
	snap.ElemKeys = math.floor(tonumber(elemKeysCount) or 0)
	local elemMinPower = math.max(350000, (ElemRush and tonumber(ElemRush.Rec)) or 350000)
	if ElemRush and type(ElemRush.Bosses) == "table" and snap.Power >= elemMinPower then
		local elemList = (type(ElemRush.List) == "table" and ElemRush.List) or { "er_puck", "er_ifrit", "er_adam", "er_guanyin", "er_statue" }
		for _, bossKey in ipairs(elemList) do
			local bDef = ElemRush.Bosses[bossKey]
			if type(bDef) == "table" then
				local winsLeft = 0
				if type(ElemRush.WinsLeft) == "function" then
					local okWl, wl = SafeFnCall(ElemRush.WinsLeft, data, bossKey, data.day)
					winsLeft = (okWl and tonumber(wl)) or 0
				end
				if winsLeft > 0 or snap.ElemKeys > 0 then
					local curErTeam = (type(ElemRush.TeamOf) == "function" and SafeFnResult(ElemRush.TeamOf, data, bossKey)) or nil
					local okTk, tkRes = false, false
					if type(ElemRush.TeamOk) == "function" and Elements then
						okTk, tkRes = SafeFnCall(ElemRush.TeamOk, data, bossKey, Elements, curErTeam)
					end
					local monoTeamValid = (okTk and tkRes == true and type(curErTeam) == "table" and #curErTeam >= 4)
					local autoMonoTeam, autoSlot = nil, nil
					if Elements and type(Elements.Of) == "function" then
						local weakElem = tostring(bDef.weak or "")
						local pickedMonoObjs = {}
						for _, h in ipairs(ownedHeroesList) do
							if not h.Away then
								local okEl, hElem = SafeFnCall(Elements.Of, h.Key)
								if okEl and tostring(hElem) == weakElem then
									table.insert(pickedMonoObjs, h)
									if #pickedMonoObjs >= 4 then
										break
									end
								end
							end
						end
						if #pickedMonoObjs == 4 then
							local ER_POS = { tank = 5, fighter = 4, ranged = 3, support = 2, healer = 1 }
							table.sort(pickedMonoObjs, function(a, b)
								local ap, bp = ER_POS[a.Class] or 3, ER_POS[b.Class] or 3
								if ap ~= bp then return ap > bp end
								return a.Score > b.Score
							end)
							local pickedKeys = { pickedMonoObjs[1].Key, pickedMonoObjs[2].Key, pickedMonoObjs[3].Key, pickedMonoObjs[4].Key }
							local activeSlot = tonumber(data.teamSlot) or 1
							local erSlot = (activeSlot == 4) and 3 or 4
							local curBoundSlot = (type(ElemRush.SlotOf) == "function" and tonumber(SafeFnResult(ElemRush.SlotOf, data, bossKey))) or 0
							local sameTeam = (monoTeamValid and curBoundSlot == erSlot and type(curErTeam) == "table" and #curErTeam == 4)
							if sameTeam then
								for idx = 1, 4 do
									if curErTeam[idx] ~= pickedKeys[idx] then
										sameTeam = false
										break
									end
								end
							end
							if not sameTeam then
								autoSlot = erSlot
								autoMonoTeam = pickedKeys
							end
							monoTeamValid = true
						end
					end
					if monoTeamValid and not IsTargetPowerGated("elem:" .. tostring(bDef.key or bossKey), snap.Power, snap.TeamSig) then
						snap.ElemRushTarget = {
							BossKey = tostring(bDef.key or bossKey),
							Name = tostring(bDef.name or bossKey),
							WinsLeft = winsLeft,
							MinPower = elemMinPower,
							AssignSlot = autoSlot,
							AssignTeam = autoMonoTeam,
						}
						break
					end
				end
			end
		end
	end

	if Story and type(Story.RecPower) == "function" then
		local maxStage = tonumber(Story.Count) or 65
		local bestPush = nil
		local bestEggFarm = nil
		local bestReplay = nil
		local bestClearedScore = -1
		local bestClearedStage = 0
		snap.StoryStarsMap = {}
		for diffId = 1, 4 do
			local diffOk = (diffId == 1)
			if diffId > 1 and type(Story.DiffUnlocked) == "function" then
				local okDu, du = SafeFnCall(Story.DiffUnlocked, data, diffId)
				diffOk = (okDu and du == true)
			end
			if diffOk then
				local diffObj = (type(Story.Diffs) == "table") and Story.Diffs[diffId] or nil
				local diffName = (type(diffObj) == "table" and tostring(diffObj.name)) or ("DIFF " .. diffId)
				local progTbl = (type(Story.Prog) == "function" and SafeFnResult(Story.Prog, data, diffId))
					or (type(diffObj) == "table" and type(diffObj.key) == "string" and type(data[diffObj.key]) == "table" and data[diffObj.key])
					or (diffId == 1 and type(data.story) == "table" and data.story)
					or {}
				if type(progTbl) ~= "table" then
					progTbl = {}
				end
				for st = 1, maxStage do
					local stars = tonumber(progTbl[st]) or 0
					if stars == 0 and type(Story.StarsFor) == "function" then
						local okSf, sf = SafeFnCall(Story.StarsFor, data, st, diffId)
						if okSf and tonumber(sf) then
							stars = tonumber(sf)
						end
					end
					snap.StoryStarsMap[tostring(st) .. ":" .. tostring(diffId)] = stars
					if stars > 0 then
						local clrScore = (diffId * 1000) + st
						if clrScore > bestClearedScore then
							bestClearedScore = clrScore
							bestClearedStage = st
						end
					end
					local un = (st == 1) or ((tonumber(progTbl[st - 1]) or 0) > 0)
					if type(Story.Unlocked) == "function" then
						local okUn, unRes = SafeFnCall(Story.Unlocked, progTbl, st, diffId)
						if okUn and type(unRes) == "boolean" then
							un = unRes
						end
					end
					if un == true then
						local okRp, rp = SafeFnCall(Story.RecPower, st, diffId)
						local recPwr = (okRp and tonumber(rp)) or 3800
						local stGateKey = "story:" .. tostring(st) .. ":" .. tostring(diffId)
						local stGated = IsTargetPowerGated(stGateKey, snap.Power, snap.TeamSig)
						if stars == 0 and snap.Power >= recPwr and not stGated then
							if (not bestPush) or (recPwr < bestPush.RecPower) then
								bestPush = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = false, IsReplay = false }
							end
						elseif stars > 0 then
							local starGateKey = "story3s:" .. tostring(st) .. ":" .. tostring(diffId)
							local starGated = IsTargetPowerGated(starGateKey, snap.Power, snap.TeamSig)
							if stars < 3 and snap.Power >= (recPwr * 1.25) and (not stGated) and (not starGated) then
								if (not bestEggFarm) or (recPwr < bestEggFarm.RecPower) then
									bestEggFarm = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = true, IsReplay = false, CurStars = stars }
								end
							end
							if snap.Power >= (recPwr * 0.90) and not stGated then
								local replayScore = (recPwr * 1000) + (st * 10) + diffId
								if (not bestReplay) or (replayScore > bestReplay.ReplayScore) then
									bestReplay = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = false, IsReplay = true, ReplayScore = replayScore }
								end
							end
						end
					end
				end
			end
		end
		snap.NextStoryTarget = bestPush or bestEggFarm
		snap.BestReplayStoryTarget = bestReplay
		if bestClearedStage > 0 then
			pd.BestStoryText = FormatStoryStage(bestClearedStage)
		end
	end
	end)

	local pxInfo = nil
	RunBridgeSection("Pixelmas", function()
	if Pixelmas and type(Pixelmas.Active) == "function" then
		local okAct, isAct = SafeFnCall(Pixelmas.Active, now)
		if okAct and isAct == true then
			local secPerDay = tonumber(Pixelmas.SecondsPerDay) or 86400
			local curDay = math.floor(now / secPerDay)
			local pxData = type(data.pixelmas) == "table" and data.pixelmas or nil
			local shards = math.floor(tonumber(pxData and pxData.shards) or 0)
			local opened = math.floor(tonumber(pxData and pxData.opened) or 0)
			local endAt = tonumber(Pixelmas.EndAt) or tonumber(LocalPlayer:GetAttribute("PixelmasEnd")) or 0
			local isFinalDay = (endAt > 0 and (endAt - now) < secPerDay)

			local claimSlots = {}
			local needsKrampusQuest = false
			local needsWavesQuest = false
			local needsWaveKillQuest = false
			if type(Pixelmas.Rows) == "function" then
				local okRows, rows = SafeFnCall(Pixelmas.Rows, data.quest, pxData, curDay)
				if okRows and type(rows) == "table" then
					for idx, row in ipairs(rows) do
						if type(row) == "table" and not row.claimed then
							local prog = tonumber(row.progress) or 0
							local goal = tonumber(row.goal) or 1
							if prog >= goal then
								table.insert(claimSlots, { Slot = idx, Title = tostring(row.title or ("Slot " .. idx)), Reward = tonumber(row.reward) or 0 })
							else
								local stKey = tostring(row.stat or "")
								if stKey == "krampus" then
									needsKrampusQuest = true
								elseif stKey == "waves" then
									needsWavesQuest = true
									needsWaveKillQuest = true
								elseif stKey == "kills" or stKey == "specials" or stKey == "bosses" then
									needsWaveKillQuest = true
								end
							end
						end
					end
				end
			end

			local function unwrapFlagNum(val, fallback)
				if type(val) == "number" then return math.floor(val) end
				if type(val) == "table" and type(val.Get) == "function" then
					local okG, gv = SafeFnCall(val.Get, val)
					if okG and tonumber(gv) then return math.floor(tonumber(gv)) end
				end
				return fallback
			end

			local shopById = {}
			local dailyFullCost = 0
			local dailyRemCost = 0
			local lifetimeRemCost = 0
			if type(Pixelmas.Shop) == "table" and type(Pixelmas.Purchased) == "function" then
				for _, item in ipairs(Pixelmas.Shop) do
					if type(item) == "table" and item.Id then
						local idStr = tostring(item.Id)
						local price = unwrapFlagNum(item.Price, 100)
						local limit = unwrapFlagNum(item.Limit, 1)
						local isDaily = (item.Daily == true)
						local okP, boughtVal = SafeFnCall(Pixelmas.Purchased, pxData, idStr, isDaily, curDay)
						local bought = (okP and tonumber(boughtVal)) and math.floor(tonumber(boughtVal)) or 0
						local rem = math.max(0, limit - bought)
						shopById[idStr] = {
							Id = idStr,
							Name = tostring(item.Name or idStr),
							Daily = isDaily,
							Price = price,
							Limit = limit,
							Bought = bought,
							Remaining = rem,
						}
						if isDaily then
							dailyFullCost = dailyFullCost + (price * limit)
							dailyRemCost = dailyRemCost + (price * rem)
						else
							lifetimeRemCost = lifetimeRemCost + (price * rem)
						end
					end
				end
			end

			local tomorrowReserve = isFinalDay and 0 or dailyFullCost
			local nextShopBuy = nil
			local DAILY_BUY_ORDER = { "egg", "ticket", "ore", "crest" }
			for _, idStr in ipairs(DAILY_BUY_ORDER) do
				local it = shopById[idStr]
				if it and it.Remaining > 0 and shards >= it.Price then
					nextShopBuy = { CurDay = curDay, Id = it.Id, Purchased = it.Bought, Price = it.Price, Name = it.Name, Daily = true }
					break
				end
			end
			if (not nextShopBuy) and dailyRemCost <= 0 then
				local LIFETIME_BUY_ORDER = { "mythic", "capsule", "santa", "yule" }
				for _, idStr in ipairs(LIFETIME_BUY_ORDER) do
					local it = shopById[idStr]
					if it and it.Remaining > 0 and (shards - it.Price) >= tomorrowReserve then
						nextShopBuy = { CurDay = curDay, Id = it.Id, Purchased = it.Bought, Price = it.Price, Name = it.Name, Daily = false }
						break
					end
				end
			end

			local crystalPrice = (type(Pixelmas.CrystalPrice) == "function" and tonumber(SafeFnResult(Pixelmas.CrystalPrice))) or 200
			local crystalOpenBatch = nil
			if (not nextShopBuy) and dailyRemCost <= 0 and (lifetimeRemCost <= 0 or isFinalDay) and crystalPrice > 0 then
				local surplus = shards - tomorrowReserve
				if surplus >= crystalPrice then
					local batchN = (surplus >= crystalPrice * 10 and 10) or (surplus >= crystalPrice * 3 and 3) or 1
					crystalOpenBatch = { Count = batchN, Opened = opened, Price = crystalPrice }
				end
			end

			local presentOpens = {}
			local bingoStamps = {}
			local Presents = type(Pixelmas.Presents) == "table" and Pixelmas.Presents or nil
			if Presents then
				local pmNow = (type(Presents.Clock) == "function" and tonumber(SafeFnResult(Presents.Clock, now))) or now
				local presentsLive = (type(Presents.Live) == "function" and Presents.PresentsOn and SafeFnResult(Presents.Live, Presents.PresentsOn, pmNow) == true)
					or (type(Presents.On) == "function" and Presents.PresentsOn and SafeFnResult(Presents.On, Presents.PresentsOn) == true)
				if presentsLive and type(Presents.GiftState) == "function" then
					local catchUsed = (type(Presents.CatchUpUsed) == "function" and SafeFnResult(Presents.CatchUpUsed, pxData, pmNow) == true) or false
					local missedCands = {}
					local GIFT_VALUE_PRIO = { [12] = 120, [5] = 110, [10] = 108, [7] = 105, [11] = 100, [2] = 95, [1] = 92, [4] = 88, [8] = 86, [3] = 82, [9] = 80, [6] = 75 }
					for gIdx = 1, 12 do
						local okGs, gState = SafeFnCall(Presents.GiftState, pxData, gIdx, pmNow)
						if okGs and gState == "new" then
							table.insert(presentOpens, { Idx = gIdx, Kind = "new" })
						elseif okGs and gState == "missed" and (not catchUsed) then
							table.insert(missedCands, { Idx = gIdx, Prio = GIFT_VALUE_PRIO[gIdx] or gIdx })
						end
					end
					if #missedCands > 0 then
						table.sort(missedCands, function(a, b) return a.Prio > b.Prio end)
						table.insert(presentOpens, { Idx = missedCands[1].Idx, Kind = "catchup" })
					end
				end

				local bingoLive = (type(Presents.Live) == "function" and Presents.BingoOn and SafeFnResult(Presents.Live, Presents.BingoOn, pmNow) == true)
					or (type(Presents.On) == "function" and Presents.BingoOn and SafeFnResult(Presents.On, Presents.BingoOn) == true)
				if bingoLive and type(Presents.BingoOf) == "function" then
					local okBo, bo = SafeFnCall(Presents.BingoOf, pxData)
					if okBo and type(bo) == "table" then
						local bBank = math.floor(tonumber(bo.bank) or 0)
						local bCards = math.floor(tonumber(bo.cards) or 0)
						local bCardMask = math.floor(tonumber(bo.card) or 0)
						local cardMinLv = tonumber(Presents.CardLevel) or 25
						local stampedCnt = (type(Presents.Count) == "function" and tonumber(SafeFnResult(Presents.Count, bCardMask))) or 0
						if bCards < 2 and bBank > 0 then
							local STAMP_ORDER = { 1, 7, 13, 19, 25, 5, 9, 17, 21, 2, 3, 4, 6, 8, 10, 11, 12, 14, 15, 16, 18, 20, 22, 23, 24 }
							local remBank = bBank
							local curStamped = stampedCnt
							for _, sq in ipairs(STAMP_ORDER) do
								if remBank <= 0 or #bingoStamps >= 8 then break end
								if not bit32.btest(bCardMask, bit32.lshift(1, sq - 1)) then
									if curStamped >= 24 and snap.Level < cardMinLv then
										break
									end
									table.insert(bingoStamps, sq)
									remBank = remBank - 1
									curStamped = curStamped + 1
								end
							end
						end
					end
				end
			end

			pxInfo = {
				Active = true,
				CurDay = curDay,
				Shards = shards,
				Opened = opened,
				ClaimSlots = claimSlots,
				PresentOpens = presentOpens,
				BingoStamps = bingoStamps,
				NeedsKrampusQuest = needsKrampusQuest,
				NeedsWavesQuest = needsWavesQuest,
				NeedsWaveKillQuest = needsWaveKillQuest,
				DailyFullCost = dailyFullCost,
				DailyRemainingCost = dailyRemCost,
				LifetimeRemainingCost = lifetimeRemCost,
				TomorrowReserve = tomorrowReserve,
				ShardsNeedForDailyAndTomorrow = dailyRemCost + tomorrowReserve,
				NextShopBuy = nextShopBuy,
				CrystalOpenBatch = crystalOpenBatch,
			}
		end
	end
	snap.Pixelmas = pxInfo
	end)

	RunBridgeSection("Raid", function()
		local VERIFIED_RAID_REC = {
			krampus = { [1] = 35000, [2] = 81000, [3] = 158000 },
			raid_gun = { [1] = 30000, [2] = 69000, [3] = 135000 },
			rb_golem = { [1] = 37000, [2] = 86000, [3] = 168000 },
			rb_owl = { [1] = 57000, [2] = 132000, [3] = 258000 },
			rb_twin = { [1] = 57000, [2] = 132000, [3] = 258000 },
			rb_void = { [1] = 35000, [2] = 80000, [3] = 155000 },
			rb_skull = { [1] = 35000, [2] = 80000, [3] = 155000 },
		}
		local RAID_KEY_LABELS = {
			krampus = "Krampus",
			raid_gun = "Arsenal Horror",
			rb_golem = "Siege Golem",
			rb_owl = "Owl Empress",
			rb_twin = "Twin Devils",
			rb_void = "Void",
			rb_skull = "Skeleton Knight",
		}
		local function getDiffLabel(bKey, dId)
			if dId == 3 then
				return (bKey == "krampus") and "Blizzard" or "Abyss"
			elseif dId == 2 then
				return "Nightmare"
			end
			return "Normal"
		end
		local liveBossKeys = (Raid and type(Raid.List) == "table" and #Raid.List > 0 and Raid.List) or { "raid_gun", "rb_golem", "rb_owl" }
		local liveSet = {}
		for _, bk in ipairs(liveBossKeys) do
			liveSet[tostring(bk)] = true
		end
		local krampusLive = false
		if Raid and type(Raid.Bosses) == "table" and Raid.Bosses.krampus ~= nil then
			local krFlag = Raid.KrampusEnabled
			local krOn = (type(krFlag) == "table" and ((type(krFlag.Get) == "function" and SafeFnResult(krFlag.Get, krFlag) == true) or krFlag.Value == true)) or (krFlag == true)
			local pxActiveNow = (pxInfo ~= nil and pxInfo.Active == true)
			if krOn and pxActiveNow then
				liveSet["krampus"] = true
				krampusLive = true
			end
		end

		local curTeamObjs = {}
		for _, tk in ipairs(snap.CurrentTeam4) do
			if heroByKey[tk] then
				table.insert(curTeamObjs, heroByKey[tk])
			end
		end

		local function getRaidRec(bKey, dId)
			if Raid and type(Raid.Rec) == "function" then
				local okRr, rr = SafeFnCall(Raid.Rec, bKey, dId)
				if okRr and tonumber(rr) and tonumber(rr) > 0 then
					return math.floor(tonumber(rr))
				end
			end
			return (VERIFIED_RAID_REC[bKey] and VERIFIED_RAID_REC[bKey][dId]) or 30000
		end

		local function isRaidTierBlocked(bKey, dId)
			return IsTargetPowerGated("raid:" .. tostring(bKey) .. ":" .. tostring(dId), snap.Power, snap.TeamSig)
		end

		local function pickBestDiffForBoss(bKey)
			local effPwr = EstimateEffectivePowerForBoss(snap.Power, bKey, curTeamObjs, Elements, Raid)
			local prefD = tostring(Config.Combat.PreferredDifficulty or "Highest")
			if prefD ~= "Highest" then
				local fixedId = ((prefD == "Abyss" or prefD == "Blizzard") and 3) or (prefD == "Nightmare" and 2) or 1
				local rc = getRaidRec(bKey, fixedId)
				if effPwr >= rc and not isRaidTierBlocked(bKey, fixedId) then
					return fixedId, rc
				end
				return nil, rc
			end
			for dId = 3, 1, -1 do
				local rc = getRaidRec(bKey, dId)
				if effPwr >= rc and not isRaidTierBlocked(bKey, dId) then
					return dId, rc
				end
			end
			return nil, getRaidRec(bKey, 1)
		end

		local function decorateRaidPlan(plan)
			if type(plan) ~= "table" then return nil end
			local bObj = Raid and type(Raid.Bosses) == "table" and Raid.Bosses[plan.BossKey] or nil
			plan.BossName = (type(bObj) == "table" and tostring(bObj.name)) or RAID_KEY_LABELS[plan.BossKey] or plan.BossKey
			plan.DiffName = getDiffLabel(plan.BossKey, plan.DiffId)
			return plan
		end

		local krampusPlan = nil
		if krampusLive and pxInfo then
			local krDiff, krRec = pickBestDiffForBoss("krampus")
			local canBlizzard = (krDiff == 3)
			local needTodayDailyShards = (pxInfo.DailyRemainingCost > 0) and (pxInfo.Shards < pxInfo.DailyRemainingCost)
			local urgentKrampus = (krDiff ~= nil) and (pxInfo.NeedsKrampusQuest == true or needTodayDailyShards)
			pxInfo.CanBeatBlizzard = canBlizzard
			pxInfo.BestKrampusDiff = krDiff
			pxInfo.WantKrampusPriority = urgentKrampus
			if krDiff ~= nil then
				krampusPlan = decorateRaidPlan({
					BossKey = "krampus",
					DiffId = krDiff,
					RecPower = krRec,
					UrgentMedal = false,
					UrgentPixelmas = urgentKrampus,
					IsBlizzardFarm = canBlizzard,
				})
			end
		end

		local medalBossWanted = nil
		for _, h in ipairs(ownedHeroesList) do
			if h.NeedsRaidMedal then
				local mb = nil
				if Raid and type(Raid.MedalBoss) == "function" then
					local okMb, resMb = SafeFnCall(Raid.MedalBoss, h.Key)
					if okMb and type(resMb) == "string" and liveSet[resMb] then
						mb = resMb
					end
				end
				if not mb then
					local metaH = META_DB.Heroes[h.Name] or META_DB.Heroes[h.BaseName]
					local raidFallbackMap = { ["Owl Empress"] = "rb_owl", ["Twin Devils"] = "rb_twin", ["Siege Golem"] = "rb_golem", ["Arsenal Horror"] = "raid_gun", ["Void"] = "rb_void", ["Skeleton Knight"] = "rb_skull" }
					local candMb = metaH and metaH.AwakenRaid and raidFallbackMap[metaH.AwakenRaid] or nil
					if candMb and liveSet[candMb] then
						mb = candMb
					end
				end
				if mb then
					local dId, rc = pickBestDiffForBoss(mb)
					if dId then
						medalBossWanted = decorateRaidPlan({ BossKey = mb, DiffId = dId, RecPower = rc, UrgentMedal = true })
						break
					end
				end
			end
		end

		local prefName = tostring(Config.Combat.PreferredRaid or "Auto")
		local kMap = { ["Krampus"] = "krampus", ["Owl Empress"] = "rb_owl", ["Twin Devils"] = "rb_twin", ["Siege Golem"] = "rb_golem", ["Arsenal Horror"] = "raid_gun", ["Skeleton Knight"] = "rb_skull", ["Void"] = "rb_void" }
		local RAID_TIER_SCORE = {
			rb_owl = { [3] = 1000, [2] = 860, [1] = 450 },
			rb_twin = { [3] = 980, [2] = 840, [1] = 440 },
			rb_golem = { [3] = 760, [2] = 620, [1] = 420 },
			raid_gun = { [3] = 740, [2] = 600, [1] = 400 },
			rb_void = { [3] = 700, [2] = 560, [1] = 380 },
			rb_skull = { [3] = 680, [2] = 540, [1] = 360 },
		}

		local bestMainPlan = nil
		if prefName ~= "Auto" and prefName ~= "Krampus" then
			local prefBk = kMap[prefName]
			if prefBk and liveSet[prefBk] then
				local dId, rc = pickBestDiffForBoss(prefBk)
				if dId then
					bestMainPlan = decorateRaidPlan({ BossKey = prefBk, DiffId = dId, RecPower = rc, UrgentMedal = false })
				end
			end
		end
		if not bestMainPlan and medalBossWanted then
			bestMainPlan = medalBossWanted
		end
		if not bestMainPlan then
			local bestScore = -1
			for bk in pairs(liveSet) do
				if bk ~= "krampus" then
					local dId, rc = pickBestDiffForBoss(bk)
					if dId then
						local sc = (RAID_TIER_SCORE[bk] and RAID_TIER_SCORE[bk][dId]) or ((dId * 200) + math.floor((tonumber(rc) or 0) / 1000))
						if sc > bestScore then
							bestScore = sc
							bestMainPlan = decorateRaidPlan({ BossKey = bk, DiffId = dId, RecPower = rc, UrgentMedal = false })
						end
					end
				end
			end
		end

		snap.MainRaidPlan = bestMainPlan
		snap.KrampusRaidPlan = krampusPlan

		local chosenPlan = nil
		if prefName == "Krampus" then
			chosenPlan = krampusPlan or bestMainPlan
		elseif prefName ~= "Auto" then
			chosenPlan = bestMainPlan or medalBossWanted
		else
			if krampusPlan and krampusPlan.UrgentPixelmas then
				chosenPlan = krampusPlan
			elseif krampusPlan and bestMainPlan and (not bestMainPlan.UrgentMedal) and (ScriptStorage.Stats.RaidMainRunCounter or 0) >= 4 then
				chosenPlan = krampusPlan
			else
				chosenPlan = bestMainPlan or krampusPlan
			end
		end

		if chosenPlan then
			snap.OptimalRaidPlan = chosenPlan
		end
	end)

	RunBridgeSection("Tavern", function()
	if Tavern and (#snap.GuildId > 0 or type(data.tav) == "table") then
		local tavNow = (type(Tavern.Now) == "function" and tonumber(SafeFnResult(Tavern.Now))) or now
		local slotCap = snap.RawPassOwn.vip and (tonumber(Tavern.VipSlots) or 4) or (tonumber(Tavern.Slots) or 3)
		local questCap = snap.RawPassOwn.vip and (tonumber(Tavern.VipQuest) or 4) or ((tonumber(Tavern.VipQuest) or 4) - 1)
		local activeRunCount = 0
		local inAnyRunSet = {}
		if type(Tavern.Runs) == "function" then
			local okRn, runList = SafeFnCall(Tavern.Runs, data, tavNow)
			if okRn and type(runList) == "table" then
				for _, e in ipairs(runList) do
					if type(e) == "table" and e.slot then
						if type(e.run) == "table" and type(e.run.f) == "table" then
							for _, fk in ipairs(e.run.f) do
								inAnyRunSet[tostring(fk)] = true
							end
						end
						if (tonumber(e.left) or 0) <= 0 then
							table.insert(snap.TavernCollectSlots, tostring(e.slot))
						elseif (tonumber(e.i) or 1) <= slotCap then
							activeRunCount = activeRunCount + 1
						end
					end
				end
			end
		end

		if #snap.GuildId > 0 and type(Tavern.Today) == "function" and type(Tavern.Board) == "function" and type(Tavern.Met) == "function" then
			local okTd, tDay, tRe, tTook = SafeFnCall(Tavern.Today, data, tavNow)
			if okTd and tDay then
				tRe = tonumber(tRe) or 0
				tTook = type(tTook) == "table" and tTook or {}
				local allSent = true
				for qi = 1, questCap do
					if not tTook[tostring(qi)] then
						allSent = false
						break
					end
				end
				if allSent and tRe < (tonumber(Tavern.FreeRerolls) or 1) and tRe < (tonumber(Tavern.MaxRerolls) or 1) then
					snap.TavernFreeRerollReady = true
				elseif activeRunCount < slotCap and #snap.TavernCollectSlots == 0 then
					local okBd, board = SafeFnCall(Tavern.Board, LocalPlayer.UserId, tDay, tRe)
					if okBd and type(board) == "table" then
						local cands = {}
						for _, h in ipairs(ownedHeroesList) do
							if not h.InTeam and not h.Away and not inAnyRunSet[h.Key] then
								table.insert(cands, h)
							end
						end
						table.sort(cands, function(a, b)
							if a.RarityRank ~= b.RarityRank then return a.RarityRank < b.RarityRank end
							if a.Grade ~= b.Grade then return a.Grade > b.Grade end
							return a.Level > b.Level
						end)
						local RARE_ING_WEIGHT = { starmilk = 50, galaxyberry = 50, starsugar = 50, dragonmeat = 35, emberspice = 35, dough = 20, egg = 18, redbean = 18, wheat = 15, salmon = 15, tuna = 15, roe = 15 }
						local qOrder = {}
						for qi = 1, math.min(questCap, #board) do table.insert(qOrder, qi) end
						table.sort(qOrder, function(ia, ib)
							local qa, qb = board[ia], board[ib]
							local function qScore(qo, idxVal)
								if type(qo) ~= "table" then return 0 end
								local s = (qo.rk == "food" and 120 or (qo.rk == "mats" and 60 or 0)) + ((tonumber(qo.hours) or 1) * 8) + idxVal
								for _, ingId in ipairs(type(qo.ing) == "table" and qo.ing or {}) do
									s = s + (RARE_ING_WEIGHT[tostring(ingId)] or 5)
								end
								return s
							end
							return qScore(qa, ia) > qScore(qb, ib)
						end)
						for _, qIdx in ipairs(qOrder) do
							local q = board[qIdx]
							if type(q) == "table" and not tTook[tostring(qIdx)] then
								local needSize = tonumber(q.size) or 2
								if #cands >= needSize then
									local party, used = {}, {}
									for _, req in ipairs(type(q.reqs) == "table" and q.reqs or {}) do
										local leftNeed = tonumber(req.n) or 1
										for _, ch in ipairs(cands) do
											if leftNeed <= 0 or #party >= needSize then break end
											if not used[ch.Key] and SafeFnResult(Tavern.Fits, req, ch.Key) == true then
												table.insert(party, ch.Key)
												used[ch.Key] = true
												leftNeed = leftNeed - 1
											end
										end
									end
									for _, ch in ipairs(cands) do
										if #party >= needSize then break end
										if not used[ch.Key] then
											table.insert(party, ch.Key)
											used[ch.Key] = true
										end
									end
									local function evalParty(p)
										local okM, mRes = SafeFnCall(Tavern.Met, data, q, p)
										if not okM or type(mRes) ~= "table" then return -1, nil end
										return (mRes.all and 1000 or 0) + (mRes.bonus and 100 or 0) + (tonumber(mRes.mult) or 0), mRes
									end
									local bestSc, bestMet = evalParty(party)
									for _ = 1, 3 do
										local improved = false
										for slotP = 1, #party do
											for ci = 1, math.min(60, #cands) do
												local candKey = cands[ci].Key
												if not table.find(party, candKey) then
													local oldKey = party[slotP]
													party[slotP] = candKey
													local sc, mRes = evalParty(party)
													if sc > bestSc + 1e-6 then
														bestSc, bestMet, improved = sc, mRes, true
													else
														party[slotP] = oldKey
													end
												end
											end
										end
										if not improved then break end
									end
									if bestSc >= 1000 and bestMet and bestMet.full and bestMet.all then
										snap.TavernSendPlan = {
											Idx = qIdx,
											Party = party,
											Name = tostring(q.name or ("#" .. tostring(qIdx))),
											MultPct = math.floor((tonumber(bestMet.mult) or 1) * 100 + 0.5),
											MoreFreeSlots = (activeRunCount + 1) < slotCap,
										}
										break
									end
								end
							end
						end
					end
				end
			end
		end
	end
	end)

	RunBridgeSection("TokenShopMailField", function()
	local arenaCoinsLive = 0
	local arenaNeedTokens = 0
	if TokenShop and type(TokenShop.Coins) == "function" and type(TokenShop.Left) == "function" and type(TokenShop.Item) == "function" then
		local curDay = tonumber(data.day) or (Meta and type(Meta.Day) == "function" and tonumber(SafeFnResult(Meta.Day, now))) or math.floor(now / 86400)
		local curWeek = (Guild and type(Guild.Week) == "function" and tonumber(SafeFnResult(Guild.Week, curDay))) or 0
		local shopPlans = {
			{ Shop = "guild", RequireGuild = true, Order = { "reaper_raven", "reaper_mythic", "stones", "mtoken", "bag", "reaper_legendary", "ore", "crest", "ekey", "aticket", "scroll" } },
			{ Shop = "arena", RequireGuild = false, Order = { "stones", "mtoken", "egg", "crest", "gems", "ekey", "scroll" } },
		}
		local SEASON_PICK_KEYS = {
			reaper_mythic = "eq_rp_case",
			reaper_legendary = "eq_rp_novel",
		}
		local SEASON_FALLBACK_LV = {
			reaper_raven = 20,
			reaper_mythic = 18,
			reaper_legendary = 13,
		}
		local function lookupShopItem(shopName, itemId)
			local okIt, itemDef = SafeFnCall(TokenShop.Item, shopName, itemId)
			if okIt and type(itemDef) == "table" then
				return itemDef
			end
			if type(TokenShop.Items) == "function" then
				local okList, list = SafeFnCall(TokenShop.Items, shopName)
				if okList and type(list) == "table" then
					for _, it in ipairs(list) do
						if type(it) == "table" and tostring(it.id) == itemId then
							return it
						end
					end
				end
			end
			return nil
		end
		local gLevelKnown = math.floor(tonumber(ScriptStorage.Stats.GuildLevel) or 0)
		local gSeasonLocks = ScriptStorage.Stats.GuildSeasonLocks
		local teamHasFullMythic = (math.max(mainTeamMythicCount, usableMythicGearCount) >= 8)
		for _, sp in ipairs(shopPlans) do
			if (not sp.RequireGuild) or (#snap.GuildId > 0) then
				local okCn, rawCoins = SafeFnCall(TokenShop.Coins, data, sp.Shop)
				local coins = okCn and math.floor(tonumber(rawCoins) or 0) or 0
				if sp.Shop == "arena" then
					arenaCoinsLive = coins
					for _, itemId in ipairs(sp.Order) do
						if not (itemId == "ekey" and snap.Power < 350000) then
							local itemDef = lookupShopItem("arena", itemId)
							local price = (type(itemDef) == "table" and tonumber(itemDef.price)) or 0
							local okLf, rawLeft = SafeFnCall(TokenShop.Left, data, "arena", itemId, curWeek, curDay)
							local left = okLf and math.floor(tonumber(rawLeft) or 0) or 0
							if price > 0 and left > 0 then
								arenaNeedTokens = arenaNeedTokens + (price * left)
							end
						end
					end
				end
				if coins >= 10 and (sp.Shop ~= "guild" or gLevelKnown > 0) then
					for _, itemId in ipairs(sp.Order) do
						local skipItem = (itemId == "ekey" and snap.Power < 350000)
							or (itemId == "reaper_legendary" and teamHasFullMythic)
						if not skipItem then
							local itemDef = lookupShopItem(sp.Shop, itemId)
							local reqGuildLv = 0
							if sp.Shop == "guild" then
								reqGuildLv = (type(gSeasonLocks) == "table" and tonumber(gSeasonLocks[itemId]))
									or (type(itemDef) == "table" and tonumber(itemDef.guildLevel))
									or SEASON_FALLBACK_LV[itemId]
									or 0
							end
							if not (reqGuildLv > 0 and gLevelKnown < reqGuildLv) then
								local price = (type(itemDef) == "table" and tonumber(itemDef.price)) or nil
								local okLf, rawLeft = SafeFnCall(TokenShop.Left, data, sp.Shop, itemId, curWeek, curDay)
								local left = okLf and math.floor(tonumber(rawLeft) or 0) or 0
								local pickKey = SEASON_PICK_KEYS[itemId]
								while price and price > 0 and left > 0 and coins >= price and #snap.TokenShopBuys < 6 do
									coins = coins - price
									left = left - 1
									table.insert(snap.TokenShopBuys, {
										Shop = sp.Shop,
										Id = itemId,
										PickKey = pickKey,
										Name = tostring(itemDef.name or itemId),
										Price = price,
									})
								end
								if price and price > 0 and left > 0 then
									break
								end
							end
						end
					end
				end
			end
		end
	end

	if ArenaSeason and type(ArenaSeason.IsOn) == "function" and SafeFnResult(ArenaSeason.IsOn, now) == true then
		local minLv = tonumber(ArenaSeason.MinLevel) or 25
		local levelOk = (snap.Level >= minLv)
		local arState = (type(ArenaSeason.Of) == "function" and SafeFnResult(ArenaSeason.Of, data, now)) or nil
		local tickets = (arState and type(ArenaSeason.Tickets) == "function" and tonumber(SafeFnResult(ArenaSeason.Tickets, arState, now))) or 0
		local refreshes = (arState and type(ArenaSeason.Refreshes) == "function" and tonumber(SafeFnResult(ArenaSeason.Refreshes, arState, now))) or 0
		local myPts = (type(arState) == "table" and tonumber(arState.pts or arState.points)) or 0
		local pvpSlot = (Defs and tonumber(Defs.PvpSlot)) or 5
		local curPvpTeam = (type(data.teams) == "table" and type(data.teams[pvpSlot]) == "table") and data.teams[pvpSlot] or {}
		local needPvpSave = (#snap.BestTeam4 >= 4) and (#curPvpTeam < 4)
		if (not needPvpSave) and #snap.BestTeam4 >= 4 then
			for idx = 1, 4 do
				if curPvpTeam[idx] ~= snap.BestTeam4[idx] then
					needPvpSave = true
					break
				end
			end
		end
		local fightsTodayMap = {}
		if type(arState) == "table" then
			local curDayAr = math.floor(now / 86400)
			if arState.day == curDayAr and type(arState.vs) == "table" then
				for k, v in pairs(arState.vs) do fightsTodayMap[tostring(k)] = tonumber(v) or 0 end
			elseif arState.day == curDayAr and type(arState.against) == "table" then
				for k, v in pairs(arState.against) do fightsTodayMap[tostring(k)] = tonumber(v) or 0 end
			end
		end
		snap.ArenaSeasonInfo = {
			Active = true,
			LevelOk = levelOk,
			Tickets = math.floor(tickets),
			RefreshesLeft = math.floor(refreshes),
			MyPoints = math.floor(myPts),
			SamePlayerMax = tonumber(ArenaSeason.SamePlayerFights) or 5,
			ArenaCoins = arenaCoinsLive,
			ArenaNeedTokens = arenaNeedTokens,
			PvpSlot = pvpSlot,
			NeedPvpTeamSave = needPvpSave,
			FightsTodayMap = fightsTodayMap,
			CanFight = levelOk and (math.floor(tickets) > 0) and (arenaNeedTokens > 0) and (arenaCoinsLive < arenaNeedTokens),
		}
	end

	if M.Mail and type(M.Mail.List) == "function" then
		local okMl, mailList = SafeFnCall(M.Mail.List, data)
		if okMl and type(mailList) == "table" then
			for i = 1, math.min(5, #mailList) do
				local mItem = mailList[i]
				if type(mItem) == "table" and type(mItem.id) == "string" and #mItem.id > 0 then
					table.insert(snap.MailClaimIds, mItem.id)
				end
			end
		end
	end

	if M.ClientField and type(M.ClientField.views) == "table" then
		local lowestFoe, finishFoe, bossFoe, highestMaxHpFoe = nil, nil, nil, nil
		for _, v in pairs(M.ClientField.views) do
			if type(v) == "table" and v.alive and v.id then
				if v.side == "team" then
					snap.TeamEntityIds[v.id] = true
					if type(v.gr) == "table" then
						for gk, gv in pairs(v.gr) do
							if gv == true then
								table.insert(snap.ReadyGearCasts, { Id = v.id, Item = gk })
							end
						end
					end
				elseif v.side == "foe" then
					local hp = tonumber(v.hp) or 0
					local maxHp = math.max(1, tonumber(v.maxHp) or hp)
					if hp > 0 then
						if v.boss then
							bossFoe = v
						end
						if not highestMaxHpFoe or maxHp > (tonumber(highestMaxHpFoe.maxHp) or 0) then
							highestMaxHpFoe = v
						end
						if not lowestFoe or hp < (tonumber(lowestFoe.hp) or 0) then
							lowestFoe = v
						end
						if (hp / maxHp) <= 0.35 and (not finishFoe or hp < (tonumber(finishFoe.hp) or 0)) then
							finishFoe = v
						end
					end
				end
			end
		end
		local instNow = ScriptStorage.PlayerData.ActiveInstance
		local mainBoss = bossFoe or highestMaxHpFoe
		if mainBoss then
			local bHp = tonumber(mainBoss.hp) or 0
			local bMax = math.max(1, tonumber(mainBoss.maxHp) or bHp)
			snap.BossHpRatio = math.clamp(bHp / bMax, 0, 1)
			if instNow ~= "Infinite" then
				ScriptStorage.Stats.LastActiveBossHpRatio = snap.BossHpRatio
			end
			local foeIdentity = string.lower(
				tostring(mainBoss.name or "")
					.. " "
					.. tostring(mainBoss.key or "")
					.. " "
					.. tostring(mainBoss.kind or "")
					.. " "
					.. tostring(mainBoss.char or "")
			)
			if string.find(foeIdentity, "golden", 1, true) or string.find(foeIdentity, "emperor", 1, true) or string.find(foeIdentity, "secret", 1, true) then
				snap.FieldHasSecretBoss = true
			end
			if instNow == "SecretBoss" or ScriptStorage.Stats.SecretBossActive or snap.FieldHasSecretBoss then
				ScriptStorage.Stats.LastSecretBossHpRatio = snap.BossHpRatio
			end
		end
		local inBossMode = (instNow == "Raid" or instNow == "WorldOrGuildBoss" or instNow == "BossRush" or instNow == "ElemRush" or instNow == "SecretBoss")
		local chosenFoe = finishFoe or (inBossMode and bossFoe) or lowestFoe or bossFoe
		if chosenFoe and chosenFoe.id and M.ClientField.focus ~= chosenFoe.id then
			snap.FocusTargetId = chosenFoe.id
		end
	end
	end)

	RunBridgeSection("Exchange", function()
		local exCfg = type(Config.Exchange) == "table" and Config.Exchange or {}
		local buyList = type(exCfg.BuyList) == "table" and exCfg.BuyList or {}
		local hasCustomList = (#buyList > 0)

		local TOP_PET_KEYS = { "drift_hare", "sleigh_deer", "icebreaker_ox", "snowfang_tiger", "blizzard_owl", "glacier_serpent" }
		local TEMP_PET_KEYS = { "pet_bj_sand", "pet_bj_beetle", "pet_bj_turtle", "pet_fox", "pet_bj_cat", "pet_bj_ox", "pet_bj_ape" }
		local EPIC_CHARM_KEYS = { "flamecap", "feather", "braid", "rosevalk", "candy_horn_fiend", "sniper", "stocking_stray", "shark_sledder", "tinsel_angel" }
		local EPIC_CHARM_MAX_PRICE = 800000
		local ATK_GEAR_SPECS = {
			{ TypeKey = "eq_tw_bow", Name = "Frostfire Bow", Rank = 10, Guide = 310000 },
			{ TypeKey = "eq_rd_gun", Name = "Arsenal Horror Rifle", Rank = 9, Guide = 360000 },
			{ TypeKey = "eq_ff_core", Name = "Cinder Insect Core", Rank = 9, Guide = 360000 },
			{ TypeKey = "eq_n2_aces", Name = "Magician's Aces", Rank = 9, Guide = 330000 },
			{ TypeKey = "eq_db_core", Name = "Emperor Nova Core", Rank = 8, Guide = 300000 },
			{ TypeKey = "eq_c2_cube", Name = "Sealing Cube", Rank = 8, Guide = 300000 },
			{ TypeKey = "eq_op_ring", Name = "Darkquake Ring", Rank = 8, Guide = 200000 },
			{ TypeKey = "eq_cm_mantle", Name = "Darkness Pact Mantle", Rank = 8, Guide = 180000 },
			{ TypeKey = "eq_s2_headband", Name = "Black Headband", Rank = 8, Guide = 180000 },
			{ TypeKey = "eq_se_wrap", Name = "Kishin Madness Wrap", Rank = 8, Guide = 190000 },
			{ TypeKey = "eq_gb_cube", Name = "Labyrinth Cube", Rank = 7, Guide = 170000 },
			{ TypeKey = "eq_gl_katana", Name = "Frostbite Katana", Rank = 5, Guide = 150000 },
		}
		local DEF_GEAR_SPECS = {
			{ TypeKey = "eq_tw_mantle", Name = "Twin Devil Mantle", Rank = 10, Guide = 290000 },
			{ TypeKey = "eq_ef_helm", Name = "Flame Lord's Helm", Rank = 9, Guide = 330000 },
			{ TypeKey = "eq_ds_mantle", Name = "Thousand Hands Mantle", Rank = 8, Guide = 250000 },
			{ TypeKey = "eq_v2_mask", Name = "Hero's Mask", Rank = 8, Guide = 250000 },
			{ TypeKey = "eq_n2_book", Name = "Hunter's Book", Rank = 8, Guide = 240000 },
			{ TypeKey = "eq_nr_mantle", Name = "Shukaku Sand Mantle", Rank = 8, Guide = 270000 },
			{ TypeKey = "eq_rd_heart", Name = "Arsenal Horror Heart", Rank = 7, Guide = 180000 },
		}

		local squadForSlots = (#snap.CurrentTeam4 >= 4) and snap.CurrentTeam4 or snap.BestTeam4
		local needDefSlots, needAtkSlots = 0, 0
		for i = 1, math.min(4, #squadForSlots) do
			local hObj = heroByKey[squadForSlots[i]]
			if hObj and (hObj.Class == "tank" or hObj.Class == "healer" or hObj.Class == "support") then
				needDefSlots = needDefSlots + 1
				needAtkSlots = needAtkSlots + 1
			else
				needAtkSlots = needAtkSlots + 2
			end
		end
		if (needDefSlots + needAtkSlots) < 8 then
			needDefSlots = math.max(needDefSlots, 2)
			needAtkSlots = 8 - needDefSlots
		end
		local maxDefCopiesPerType = math.max(1, needDefSlots)
		local maxAtkCopiesPerType = math.max(1, math.min(4, math.max(1, #squadForSlots)))

		local ownedDefRanks, ownedAtkRanks = {}, {}
		local usedTypeCapDef, usedTypeCapAtk = {}, {}
		for _, g in ipairs(ownedGearList) do
			if g.RarityIdx >= 5 then
				if g.GearRole == "def" then
					local c = usedTypeCapDef[g.TypeKey] or 0
					if c < maxDefCopiesPerType then
						usedTypeCapDef[g.TypeKey] = c + 1
						table.insert(ownedDefRanks, g.TierRank or 8)
					end
				else
					local c = usedTypeCapAtk[g.TypeKey] or 0
					if c < maxAtkCopiesPerType then
						usedTypeCapAtk[g.TypeKey] = c + 1
						table.insert(ownedAtkRanks, g.TierRank or 8)
					end
				end
			end
		end
		table.sort(ownedDefRanks, function(a, b) return a > b end)
		table.sort(ownedAtkRanks, function(a, b) return a > b end)

		local totalUsableGear = math.min(8, #ownedDefRanks + #ownedAtkRanks)
		local defShortage = math.max(0, needDefSlots - #ownedDefRanks)
		local atkShortage = math.max(0, needAtkSlots - #ownedAtkRanks)
		local worstDefRank = (needDefSlots <= 0) and 99 or ((defShortage > 0) and 0 or (ownedDefRanks[needDefSlots] or 0))
		local worstAtkRank = (needAtkSlots <= 0) and 99 or ((atkShortage > 0) and 0 or (ownedAtkRanks[needAtkSlots] or 0))
		local tempDefUpgradesNeed = 0
		for idxD = 1, math.min(needDefSlots, #ownedDefRanks) do
			if ownedDefRanks[idxD] < 8 then tempDefUpgradesNeed = tempDefUpgradesNeed + 1 end
		end
		local tempAtkUpgradesNeed = 0
		for idxA = 1, math.min(needAtkSlots, #ownedAtkRanks) do
			if ownedAtkRanks[idxA] < 8 then tempAtkUpgradesNeed = tempAtkUpgradesNeed + 1 end
		end
		local missingMythicGearSlots = math.max(0, 8 - totalUsableGear)
		local gearNeedsBuyOrUpgrade = (missingMythicGearSlots > 0) or (defShortage > 0) or (atkShortage > 0) or (tempDefUpgradesNeed > 0) or (tempAtkUpgradesNeed > 0)

		local hasAnyMythicPet = (bestOwnedPetRarity >= 4)
		local hasTopMythicPet = (bestOwnedPetRarity >= 5) or (bestOwnedPetRarity == 4 and bestOwnedPetStatCount >= 4)
		local hasEpicPlusCharm = (bestOwnedCharmRarity >= 2)
		local pillars4Done = (not foundationNeedHeroBootstrap)
			and hasTopMythicPet
			and (not gearNeedsBuyOrUpgrade)
			and (mainTeamMythicUpgradeGemsNeeded <= 0)
			and hasEpicPlusCharm
		local fStage = (not pillars4Done) and 1 or ((not foundationFinalSquadDone) and 2 or 3)
		snap.FoundationStage = fStage
		ScriptStorage.Stats.FoundationStage = fStage
		snap.InFoundationWork = (fStage < 3)
		snap.InFoundationSummon = foundationNeedHeroBootstrap
		snap.InFoundationFinalSummon = (fStage == 2)

		local nowClk = os.clock()
		local rawQ = ScriptStorage.ExchangeRawQuotes
		local hasFreshQuotes = (type(rawQ) == "table" and (nowClk - (tonumber(rawQ.FetchedAt) or 0)) <= 90)
		local function extractMarketNums(itemKey, staticGuide)
			local bestAsk, forSale, guideP = 0, 0, staticGuide or 0
			if not hasFreshQuotes then return bestAsk, forSale, guideP end
			local qObj = (type(rawQ.Quotes) == "table") and rawQ.Quotes[itemKey] or nil
			local mObj = (type(rawQ.Markets) == "table") and rawQ.Markets[itemKey] or nil
			local bpObj = (type(rawQ.BestPrices) == "table") and rawQ.BestPrices[itemKey] or nil
			if not bpObj and type(mObj) == "table" and type(mObj.BestPrices) == "table" then
				bpObj = mObj.BestPrices
			end

			local liveGuide = (type(qObj) == "number" and qObj > 0) and math.floor(qObj) or 0
			local mktItem = (type(mObj) == "table" and type(mObj.Market) == "table" and type(mObj.Market.Item) == "table") and mObj.Market.Item or nil
			local itemPrice = (mktItem and tonumber(mktItem.Price) and tonumber(mktItem.Price) > 0) and math.floor(tonumber(mktItem.Price)) or liveGuide
			local itemTrades = (mktItem and tonumber(mktItem.Trades)) and math.floor(tonumber(mktItem.Trades)) or 0
			local gByGrade = (type(mObj) == "table" and type(mObj.GuideByGrade) == "table") and mObj.GuideByGrade or nil
			local g0Raw = gByGrade and (gByGrade[0] or gByGrade["0"] or gByGrade[1] or gByGrade["1"]) or nil
			local g0Price = (tonumber(g0Raw) and tonumber(g0Raw) > 0) and math.floor(tonumber(g0Raw)) or 0

			local baseLive = 0
			if g0Price > 0 and itemPrice > 0 then
				baseLive = math.min(g0Price, itemPrice)
			elseif g0Price > 0 then
				baseLive = g0Price
			elseif itemPrice > 0 then
				baseLive = itemPrice
			end
			if baseLive > 0 then
				guideP = baseLive
			elseif liveGuide > 0 then
				guideP = liveGuide
			end

			if type(bpObj) == "table" and type(bpObj.Asks) == "table" and type(ExchangeContract) == "table" then
				if type(ExchangeContract.BestAsk) == "function" then
					local okA, vA = SafeFnCall(ExchangeContract.BestAsk, bpObj, 0, 0)
					if okA and tonumber(vA) and tonumber(vA) > 0 then bestAsk = math.floor(tonumber(vA)) end
				end
				if type(ExchangeContract.ForSale) == "function" then
					local okF, vF = SafeFnCall(ExchangeContract.ForSale, bpObj, 0, 0)
					if okF and tonumber(vF) and tonumber(vF) > 0 then forSale = math.floor(tonumber(vF)) end
				end
			end

			if bestAsk <= 0 and baseLive > 0 and (itemTrades > 0 or liveGuide > 0) then
				bestAsk = math.max(1, math.floor(baseLive * 1.04))
				forSale = math.max(1, itemTrades)
			end
			return bestAsk, forSale, guideP
		end

		local function guideOf(itemKey, fallbackVal)
			local gv = (type(ExchangeGuidePrices) == "table") and tonumber(ExchangeGuidePrices[itemKey]) or nil
			return (gv and gv > 0) and math.floor(gv) or fallbackVal
		end

		local petReserveEst = 0
		if not hasTopMythicPet then
			local minLiveTopPet = math.huge
			for _, pk in ipairs(TOP_PET_KEYS) do
				local ik = "pet:" .. pk
				local gp = guideOf(ik, 450000)
				local ba, fs = extractMarketNums(ik, gp)
				if fs > 0 and ba > 0 and ba <= math.floor(gp * 1.05) and ba < minLiveTopPet then
					minLiveTopPet = ba
				end
			end
			petReserveEst = (minLiveTopPet < math.huge) and minLiveTopPet or 450000
		end
		local gearPiecesRemaining = (missingMythicGearSlots > 0)
			and missingMythicGearSlots
			or math.max(defShortage + atkShortage, tempDefUpgradesNeed + tempAtkUpgradesNeed)
		local gearUnitEst = 250000
		if gearPiecesRemaining > 0 and hasFreshQuotes then
			local topGearAsk = 0
			local topGearRank = -1
			local scanPool = (defShortage > 0 or tempDefUpgradesNeed > 0) and DEF_GEAR_SPECS or ATK_GEAR_SPECS
			for _, sp in ipairs(scanPool) do
				local ik = "gear:" .. sp.TypeKey
				local gp = guideOf(ik, sp.Guide)
				local ba, fs = extractMarketNums(ik, gp)
				if fs > 0 and ba > 0 and ba <= math.floor(gp * 1.05) then
					if sp.Rank > topGearRank or (sp.Rank == topGearRank and (topGearAsk <= 0 or ba < topGearAsk)) then
						topGearRank = sp.Rank
						topGearAsk = ba
					end
				end
			end
			if topGearAsk > 0 then
				gearUnitEst = topGearAsk
			end
		end
		local gearBuyReserveEst = gearPiecesRemaining * gearUnitEst
		local gearUpReserveEst = mainTeamMythicUpgradeGemsNeeded + (gearPiecesRemaining * 36000)
		local charmReserveEst = 0
		if not hasEpicPlusCharm then
			local minLiveCharm = math.huge
			for _, ck in ipairs(EPIC_CHARM_KEYS) do
				local ik = "pskin:" .. ck
				local gp = guideOf(ik, 950000)
				local ba, fs = extractMarketNums(ik, gp)
				if fs > 0 and ba > 0 and ba <= EPIC_CHARM_MAX_PRICE and ba <= math.floor(gp * 1.05) and ba < minLiveCharm then
					minLiveCharm = ba
				end
			end
			charmReserveEst = (minLiveCharm < math.huge) and minLiveCharm or 740000
		end

		local customReserveEst = 0
		local wantPrio, wantTerms = {}, {}
		if hasCustomList then
			for idx, rawW in ipairs(buyList) do
				local w = string.lower((string.gsub(tostring(rawW or ""), "^%s*(.-)%s*$", "%1")))
				if #w > 0 and not wantPrio[w] then
					wantPrio[w] = idx
					table.insert(wantTerms, { Term = w, Prio = idx })
				end
			end
			local allExPre = (type(ExchangeItems) == "table" and type(ExchangeItems.All) == "function") and SafeFnResult(ExchangeItems.All) or nil
			if type(allExPre) == "table" then
				local topCustomPrice = 0
				local topCustomPrio = math.huge
				for _, info in ipairs(allExPre) do
					if type(info) == "table" and type(info.Key) == "string" then
						local nLow = string.lower(tostring(info.Name or ""))
						local idLow = string.lower(tostring(info.Id or ""))
						local kLow = string.lower(tostring(info.Key or ""))
						local mp = wantPrio[nLow] or wantPrio[idLow] or wantPrio[kLow]
						if not mp then
							for _, wt in ipairs(wantTerms) do
								if string.find(nLow, wt.Term, 1, true) then mp = wt.Prio break end
							end
						end
						if mp and mp < topCustomPrio then
							local gp = guideOf(info.Key, 0)
							local ba, fs = extractMarketNums(info.Key, gp)
							local est = (fs > 0 and ba > 0 and gp > 0 and ba <= math.floor(gp * 1.05)) and ba or gp
							if est > 0 then
								topCustomPrio = mp
								topCustomPrice = est
							end
						end
					end
				end
				customReserveEst = topCustomPrice
			end
		end

		local goalParts = {}
		if not hasTopMythicPet then table.insert(goalParts, hasAnyMythicPet and "4-Stat Pet" or "Mythic Pet") end
		if gearPiecesRemaining > 0 then table.insert(goalParts, tostring(gearPiecesRemaining) .. "x Gear") end
		if gearUpReserveEst > 0 then table.insert(goalParts, "Gear +5") end
		if not hasEpicPlusCharm then table.insert(goalParts, "Epic Charm") end
		if customReserveEst > 0 then table.insert(goalParts, "AutoBuy") end
		local foundReserveTotal = (not foundationNeedHeroBootstrap) and (petReserveEst + gearBuyReserveEst + gearUpReserveEst + charmReserveEst) or 0
		snap.ExchangeGemReserve = foundReserveTotal + customReserveEst
		snap.ExchangeGoalLabel = (#goalParts > 0) and table.concat(goalParts, " + ") or ""

		local exData = type(data.exchange) == "table" and data.exchange or nil
		if not exData then
			return
		end
		local minLv = tonumber(exData.MinLevel) or 50
		local flagEnabled = true
		if type(ExchangeFlags) == "table" and type(ExchangeFlags.Enabled) == "table" and type(ExchangeFlags.Enabled.Get) == "function" then
			local okFl, flv = SafeFnCall(ExchangeFlags.Enabled.Get, ExchangeFlags.Enabled)
			if okFl and flv == false then flagEnabled = false end
		end
		local uiOn = true
		if type(ExchangeUI) == "table" and type(ExchangeUI.IsOn) == "function" then
			local okUi, onVal = SafeFnCall(ExchangeUI.IsOn)
			if okUi and onVal == false then uiOn = false end
		end
		local available = flagEnabled and uiOn and (exData.Available ~= false) and (exData.Paused ~= true) and (exData.Loading ~= true)
		local slotCap = math.floor(tonumber(exData.SlotCap) or 0)
		if slotCap <= 0 and snap.Level >= minLv then
			if type(ExchangeContract) == "table" and type(ExchangeContract.SlotCapacity) == "function" then
				local okSc, sc = SafeFnCall(ExchangeContract.SlotCapacity, data)
				if okSc and tonumber(sc) and tonumber(sc) > 0 then slotCap = math.floor(tonumber(sc)) end
			end
			if slotCap <= 0 then
				slotCap = snap.RawPassOwn.vip and 4 or 3
			end
		end

		local collectIds, staleBuyIds = {}, {}
		local activeBuyKeys = {}
		local activeOfferCount = 0
		if type(exData.Offers) == "table" then
			for k, o in pairs(exData.Offers) do
				if type(o) == "table" then
					local oid = tostring(o.OfferId or o.id or k)
					local side = string.lower(tostring(o.Side or o.side or ""))
					local status = string.lower(tostring(o.Status or o.status or ""))
					local qty = tonumber(o.Qty or o.qty) or 1
					local filled = tonumber(o.Filled or o.filled) or 0
					local itemKey = tostring(o.ItemKey or o.itemKey or "")
					local hasReturns = (o.HasReturns == true)
						or (filled > 0)
						or (status == "closed" or status == "filled" or status == "complete" or status == "completed" or status == "cancelled" or status == "canceled" or status == "expired")
						or ((tonumber(o.Uncollected) or tonumber(o.Claimable) or tonumber(o.Refund) or tonumber(o.ReturnGems) or tonumber(o.ReturnQty) or 0) > 0)
					if hasReturns and #oid > 0 then
						table.insert(collectIds, oid)
					end
					local isClosed = (status == "closed" or status == "filled" or status == "complete" or status == "completed" or status == "cancelled" or status == "canceled" or status == "expired")
					if not isClosed then
						activeOfferCount = activeOfferCount + 1
						if side == "buy" then
							if #itemKey > 0 then activeBuyKeys[itemKey] = true end
							local placedAt = ScriptStorage.Stats.ExchangePlacedClocks[oid]
							if not placedAt then
								ScriptStorage.Stats.ExchangePlacedClocks[oid] = nowClk
								placedAt = nowClk
							end
							if filled < qty and (nowClk - placedAt) >= 180 and #oid > 0 then
								table.insert(staleBuyIds, oid)
							end
						end
					end
				end
			end
		end

		local slotsUsed = math.max(activeOfferCount, math.floor(tonumber(exData.SlotsUsed) or 0))
		local freeSlots = math.max(0, slotCap - slotsUsed)
		local needFoundationExchange = (not hasTopMythicPet) or gearNeedsBuyOrUpgrade or (not hasEpicPlusCharm)
		local autoBuyEnabled = (exCfg.AutoBuy ~= false) and (needFoundationExchange or hasCustomList)
		local reserveGems = needFoundationExchange and 0 or math.max(5000, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0)
		local maxGuideRatio = math.clamp(tonumber(exCfg.MaxGuideRatio) or 1.05, 0.5, 1.5)
		local spendableGems = math.max(0, snap.Gems - reserveGems)

		local candidateList = {}
		local candidateKeys = {}
		local addedKeySet = {}
		local bestBuyAction = nil

		if available and snap.Level >= minLv and autoBuyEnabled and freeSlots > 0 then
			local blockedList = {}
			if type(ExchangeFlags) == "table" and type(ExchangeFlags.BlockedItems) == "table" and type(ExchangeFlags.BlockedItems.Get) == "function" then
				local okBl, bl = SafeFnCall(ExchangeFlags.BlockedItems.Get, ExchangeFlags.BlockedItems)
				if okBl and type(bl) == "table" then blockedList = bl end
			end
			local ownedCountByType = {}
			for _, g in ipairs(ownedGearList) do
				ownedCountByType[g.TypeKey] = (ownedCountByType[g.TypeKey] or 0) + 1
			end
			local groupLimits = type(exData.GroupLimits) == "table" and exData.GroupLimits or {}
			local curLimits = type(exData.Limits) == "table" and exData.Limits or {}
			local paidOk = (snap.PaidOk == true) or ((snap.PaidGems or 0) > 0)
			local function isItemTradeEligible(info)
				if type(info) ~= "table" or type(info.Key) ~= "string" or activeBuyKeys[info.Key] or addedKeySet[info.Key] then
					return false
				end
				local canOff = (type(ExchangeItems) ~= "table" or type(ExchangeItems.CanOffer) ~= "function") or (SafeFnResult(ExchangeItems.CanOffer, info.Key, paidOk) == true)
				if not canOff then return false end
				local isBlk = (type(ExchangeItems) == "table" and type(ExchangeItems.IsBlocked) == "function") and (SafeFnResult(ExchangeItems.IsBlocked, info.Key, info.Group, info.Kind, blockedList) == true) or false
				if isBlk then return false end
				local grpLim = tonumber(groupLimits[info.Group])
				if grpLim then
					local grpUsed = 0
					local rawLim = curLimits[info.Group]
					if type(rawLim) == "number" then
						grpUsed = rawLim
					elseif type(rawLim) == "table" then
						grpUsed = tonumber(rawLim.Used or rawLim.used or rawLim.count or rawLim.n or rawLim[1]) or 0
					end
					if grpUsed >= grpLim then return false end
				end
				return true
			end
			local function pushCand(rec)
				if #candidateKeys >= 47 or addedKeySet[rec.ItemKey] then return end
				addedKeySet[rec.ItemKey] = true
				table.insert(candidateList, rec)
				table.insert(candidateKeys, rec.ItemKey)
			end

			if hasCustomList then
				local customCands = {}
				local allEx = (type(ExchangeItems) == "table" and type(ExchangeItems.All) == "function") and SafeFnResult(ExchangeItems.All) or nil
				if type(allEx) == "table" then
					for _, info in ipairs(allEx) do
						if isItemTradeEligible(info) then
							local nLow = string.lower(tostring(info.Name or ""))
							local idLow = string.lower(tostring(info.Id or ""))
							local kLow = string.lower(tostring(info.Key or ""))
							local matchedPrio = wantPrio[nLow] or wantPrio[idLow] or wantPrio[kLow]
							if not matchedPrio then
								for _, wt in ipairs(wantTerms) do
									if string.find(nLow, wt.Term, 1, true) then matchedPrio = wt.Prio break end
								end
							end
							if matchedPrio then
								local skipDupGear = (info.Type == "gear") and ((ownedCountByType[tostring(info.Id or "")] or 0) >= 4)
								if not skipDupGear then
									table.insert(customCands, {
										Category = "Custom",
										ItemKey = info.Key,
										Kind = tostring(info.Kind or "graded"),
										Name = tostring(info.Name or info.Id or info.Key),
										StaticGuide = guideOf(info.Key, 0),
										UserPrio = matchedPrio,
									})
								end
							end
						end
					end
				end
				table.sort(customCands, function(a, b)
					if a.UserPrio ~= b.UserPrio then return a.UserPrio < b.UserPrio end
					return (a.StaticGuide > 0 and a.StaticGuide or 999999999) < (b.StaticGuide > 0 and b.StaticGuide or 999999999)
				end)
				for i = 1, math.min(6, #customCands) do pushCand(customCands[i]) end
			end

			if not hasTopMythicPet then
				for idxP, pk in ipairs(TOP_PET_KEYS) do
					local itemKey = "pet:" .. pk
					local info = (type(ExchangeItems) == "table" and type(ExchangeItems.Parse) == "function") and SafeFnResult(ExchangeItems.Parse, itemKey) or nil
					if isItemTradeEligible(info) then
						pushCand({
							Category = "PetTop4",
							ItemKey = itemKey,
							Kind = tostring(info.Kind or "graded"),
							Name = tostring(info.Name or pk),
							StaticGuide = guideOf(itemKey, 450000),
							TierPrio = idxP,
						})
					end
				end
				if not hasAnyMythicPet then
					for idxT, pk in ipairs(TEMP_PET_KEYS) do
						local itemKey = "pet:" .. pk
						local info = (type(ExchangeItems) == "table" and type(ExchangeItems.Parse) == "function") and SafeFnResult(ExchangeItems.Parse, itemKey) or nil
						if isItemTradeEligible(info) then
							pushCand({
								Category = "PetTemp",
								ItemKey = itemKey,
								Kind = tostring(info.Kind or "graded"),
								Name = tostring(info.Name or pk),
								StaticGuide = guideOf(itemKey, 45000),
								TierPrio = idxT,
							})
						end
					end
				end
			end

			if gearNeedsBuyOrUpgrade then
				for idxD, sp in ipairs(DEF_GEAR_SPECS) do
					if (ownedCountByType[sp.TypeKey] or 0) < maxDefCopiesPerType then
						local itemKey = "gear:" .. sp.TypeKey
						local info = (type(ExchangeItems) == "table" and type(ExchangeItems.Parse) == "function") and SafeFnResult(ExchangeItems.Parse, itemKey) or nil
						if isItemTradeEligible(info) then
							pushCand({
								Category = "GearDef",
								ItemKey = itemKey,
								Kind = tostring(info.Kind or "graded"),
								Name = tostring(info.Name or sp.Name),
								TierRank = sp.Rank,
								TierPrio = idxD,
								StaticGuide = guideOf(itemKey, sp.Guide),
							})
						end
					end
				end
				for idxA, sp in ipairs(ATK_GEAR_SPECS) do
					if (ownedCountByType[sp.TypeKey] or 0) < maxAtkCopiesPerType then
						local itemKey = "gear:" .. sp.TypeKey
						local info = (type(ExchangeItems) == "table" and type(ExchangeItems.Parse) == "function") and SafeFnResult(ExchangeItems.Parse, itemKey) or nil
						if isItemTradeEligible(info) then
							pushCand({
								Category = "GearAtk",
								ItemKey = itemKey,
								Kind = tostring(info.Kind or "graded"),
								Name = tostring(info.Name or sp.Name),
								TierRank = sp.Rank,
								TierPrio = idxA,
								StaticGuide = guideOf(itemKey, sp.Guide),
							})
						end
					end
				end
			end

			if not hasEpicPlusCharm then
				for idxC, ck in ipairs(EPIC_CHARM_KEYS) do
					local itemKey = "pskin:" .. ck
					local info = (type(ExchangeItems) == "table" and type(ExchangeItems.Parse) == "function") and SafeFnResult(ExchangeItems.Parse, itemKey) or nil
					if isItemTradeEligible(info) then
						pushCand({
							Category = "Charm",
							ItemKey = itemKey,
							Kind = tostring(info.Kind or "fungible"),
							Name = tostring(info.Name or ck),
							StaticGuide = guideOf(itemKey, 1000000),
							TierPrio = idxC,
						})
					end
				end
			end

			if hasFreshQuotes and spendableGems >= 1000 then
				local liveTopPetAsk = math.huge
				local bestByCat = {}
				local liveGearAtk, liveGearDef = {}, {}
				for _, c in ipairs(candidateList) do
					local bestAsk, forSale, guideP = extractMarketNums(c.ItemKey, c.StaticGuide)
					local charmCapOk = (c.Category ~= "Charm") or (bestAsk <= EPIC_CHARM_MAX_PRICE)
					local fairPrice = charmCapOk and (forSale > 0 and bestAsk > 0 and guideP > 0 and bestAsk <= math.floor(guideP * maxGuideRatio))
					if fairPrice then
						if c.Category == "PetTop4" and bestAsk < liveTopPetAsk then
							liveTopPetAsk = bestAsk
						end
						if c.Category == "GearAtk" or c.Category == "GearDef" then
							local gEntry = {
								TierRank = c.TierRank or 5,
								TierPrio = c.TierPrio or 99,
								Action = {
									ItemKey = c.ItemKey,
									Kind = c.Kind,
									Name = c.Name,
									Price = bestAsk,
									GuidePrice = guideP,
									ForSale = forSale,
								},
							}
							table.insert((c.Category == "GearDef") and liveGearDef or liveGearAtk, gEntry)
						elseif bestAsk <= spendableGems then
							local discountPct = 1.0 - (bestAsk / guideP)
							local rank = (c.Category == "Custom")
								and ((1000 - (c.UserPrio or 999)) * 1000000 + math.floor(discountPct * 500000) - bestAsk)
								or (math.floor(discountPct * 1500000) - bestAsk - ((c.TierPrio or 1) * 5000))
							local curBest = bestByCat[c.Category]
							if (not curBest) or (rank > curBest.Rank) then
								bestByCat[c.Category] = {
									Rank = rank,
									Action = {
										ItemKey = c.ItemKey,
										Kind = c.Kind,
										Name = c.Name,
										Price = bestAsk,
										GuidePrice = guideP,
										ForSale = forSale,
									},
								}
							end
						end
					end
				end

				local function pickBestInGearPool(liveList, minRank, budgetGems)
					local topItem = nil
					for _, e in ipairs(liveList) do
						if e.TierRank >= minRank then
							if (not topItem)
								or (e.TierRank > topItem.TierRank)
								or (e.TierRank == topItem.TierRank and e.Action.Price < topItem.Action.Price)
								or (e.TierRank == topItem.TierRank and e.Action.Price == topItem.Action.Price and e.TierPrio < topItem.TierPrio)
							then
								topItem = e
							end
						end
					end
					if not topItem then
						return nil, false
					end
					if topItem.Action.Price <= budgetGems then
						return topItem.Action, true
					end
					return nil, true
				end

				local topPetHolding = (not hasTopMythicPet and liveTopPetAsk < math.huge) and liveTopPetAsk or 0
				local gearBudget = (topPetHolding > 0 and spendableGems > topPetHolding) and (spendableGems - topPetHolding) or ((topPetHolding == 0) and spendableGems or 80000)
				local chosenGearAct = nil
				if gearNeedsBuyOrUpgrade then
					if totalUsableGear < 8 then
						if defShortage > 0 then
							local defAct, defListed = pickBestInGearPool(liveGearDef, 1, gearBudget)
							if defAct then
								chosenGearAct = defAct
							elseif not defListed then
								chosenGearAct = pickBestInGearPool(liveGearAtk, 1, gearBudget)
							end
						else
							chosenGearAct = pickBestInGearPool(liveGearAtk, 1, gearBudget)
						end
					else
						if defShortage > 0 then
							chosenGearAct = pickBestInGearPool(liveGearDef, 1, gearBudget)
						elseif worstDefRank < 8 then
							chosenGearAct = pickBestInGearPool(liveGearDef, math.max(8, worstDefRank + 1), gearBudget)
						elseif worstAtkRank < 8 then
							chosenGearAct = pickBestInGearPool(liveGearAtk, math.max(8, worstAtkRank + 1), gearBudget)
						end
					end
				end

				if bestByCat.Custom then
					bestBuyAction = bestByCat.Custom.Action
				elseif bestByCat.PetTop4 then
					bestBuyAction = bestByCat.PetTop4.Action
				elseif (not hasAnyMythicPet) and bestByCat.PetTemp then
					bestBuyAction = bestByCat.PetTemp.Action
				elseif chosenGearAct then
					bestBuyAction = chosenGearAct
				elseif bestByCat.Charm and hasAnyMythicPet and (not gearNeedsBuyOrUpgrade) and (topPetHolding == 0 or (spendableGems - bestByCat.Charm.Action.Price) >= topPetHolding) then
					bestBuyAction = bestByCat.Charm.Action
				end
			end
		end

		snap.Exchange = {
			MinLevel = minLv,
			Available = available,
			SlotCap = slotCap,
			FreeSlots = freeSlots,
			CollectOfferIds = collectIds,
			StaleBuyOfferIds = staleBuyIds,
			NeedRefresh = (snap.Level >= minLv) and available and ((tonumber(exData.SlotCap) or 0) <= 0),
			CanBuyNow = available and (snap.Level >= minLv) and autoBuyEnabled and (freeSlots > 0) and (#candidateKeys > 0),
			CandidateKeys = candidateKeys,
			BestBuyAction = bestBuyAction,
		}
	end)

	RunBridgeSection("InventorySummary", function()
		local RAR_ORDER = { DIV = 1, SEC = 2, LIM = 3 }
		local function toRareTag(rar, isLim)
			if isLim then return "LIM" end
			local up = string.upper(tostring(rar or ""))
			if up == "DIVINE" or up == "DIV" then return "DIV" end
			if up == "SECRET" or up == "SEC" then return "SEC" end
			if up == "LIMITED" or up == "LIM" then return "LIM" end
			return nil
		end
		local function pushGrouped(bucketMap, tag, name, qty)
			if not tag or type(name) ~= "string" or #name == 0 then return end
			local k = tag .. "\0" .. name
			local cur = bucketMap[k]
			if cur then
				cur.Count = cur.Count + qty
			else
				bucketMap[k] = { Rarity = tag, Name = name, Count = qty }
			end
		end
		local function finalizeGroup(bucketMap)
			local out = {}
			for _, v in pairs(bucketMap) do
				table.insert(out, v)
			end
			table.sort(out, function(a, b)
				local oa, ob = RAR_ORDER[a.Rarity] or 9, RAR_ORDER[b.Rarity] or 9
				if oa ~= ob then return oa < ob end
				return a.Name < b.Name
			end)
			return out
		end
		local heroMap, petMap, gearMap = {}, {}, {}
		for _, bh in ipairs(ScriptStorage.BagHeroItems or {}) do
			local cnt = math.max(1, math.floor(tonumber(bh.Count) or 1))
			pushGrouped(heroMap, toRareTag(bh.Rarity, bh.IsLimited == true), tostring(bh.Name or bh.StackKey or ""), cnt)
		end
		for _, p in ipairs(ScriptStorage.OwnedPets or {}) do
			local pTag = toRareTag(p.Rarity, p.IsLimited == true)
			if pTag then
				local pLabel = p.Shiny and (tostring(p.Name) .. " (Shiny)") or tostring(p.Name)
				pushGrouped(petMap, pTag, pLabel, 1)
			end
		end
		for _, g in ipairs(ScriptStorage.OwnedGear or {}) do
			local gTag = toRareTag(g.Rarity, g.RarityIdx == 6)
			if gTag then
				pushGrouped(gearMap, gTag, tostring(g.Name), 1)
			end
		end
		ScriptStorage.InventorySummary = {
			Heroes = finalizeGroup(heroMap),
			Pets = finalizeGroup(petMap),
			Gear = finalizeGroup(gearMap),
		}
	end)

	RunBridgeSection("AutoTradePlan", function()
		local TradeItems = M.TradeItems
		local gCap = 360
		if Meta and type(Meta.BagCap) == "function" then
			local okGc, resGc = SafeFnCall(Meta.BagCap, data)
			if okGc and tonumber(resGc) and tonumber(resGc) > 0 then
				gCap = math.floor(tonumber(resGc))
			end
		end
		local gCnt = #ownedGearList
		snap.GearBagCount = gCnt
		snap.GearBagCap = gCap
		snap.GearBagFree = math.max(0, gCap - gCnt)

		local pCap = 200
		if Pets and type(Pets.Cap) == "function" then
			local okPc, resPc = SafeFnCall(Pets.Cap, data)
			if okPc and tonumber(resPc) and tonumber(resPc) > 0 then
				pCap = math.floor(tonumber(resPc))
			end
		end
		local pCnt = #ownedPets
		local pRoom = math.max(0, pCap - pCnt)
		if Pets and type(Pets.Room) == "function" then
			local okPr, resPr = SafeFnCall(Pets.Room, data)
			if okPr and tonumber(resPr) and tonumber(resPr) >= 0 then
				pRoom = math.floor(tonumber(resPr))
			end
		end
		snap.PetBagCount = pCnt
		snap.PetBagCap = pCap
		snap.PetBagFree = pRoom

		local lockTerms = {}
		local function addTermsFromList(lst, dst)
			if type(lst) ~= "table" then return end
			for _, v in ipairs(lst) do
				if type(v) == "string" and #v > 0 then
					dst[string.lower(v)] = true
				end
			end
		end
		if type(Config.KeepList) == "table" then
			addTermsFromList(Config.KeepList.Items, lockTerms)
			addTermsFromList(Config.KeepList.Heroes, lockTerms)
			addTermsFromList(Config.KeepList.Pets, lockTerms)
			addTermsFromList(Config.KeepList.Gear, lockTerms)
		end

		local atCfg = type(Config.AutoTrade) == "table" and Config.AutoTrade or nil
		local isSender = (atCfg and atCfg.Enabled == true and atCfg.Role == "Sender")
		local extraTradeTerms = {}
		if isSender and type(atCfg.Items) == "table" then
			addTermsFromList(atCfg.Items, extraTradeTerms)
		end

		local function hasAlias(tbl, aliases)
			for _, a in ipairs(aliases) do
				if tbl[a] then return true end
			end
			return false
		end
		local wbAliases = { "wbbag", "world boss loot bag", "world boss bag" }
		local lbAliases = { "lootbag", "guild loot bag", "guild bag" }
		local peAliases = { "egg", "pet egg", "pet eggs" }
		local beAliases = { "beast", "beast egg", "beast eggs" }
		local weAliases = { "winter_egg", "winter egg", "winter eggs" }
		local capAliases = { "captoken", "charm capsule", "charm capsules" }
		local ekAliases = { "ekey", "elemental key", "elemental keys" }
		local mtAliases = { "mtoken", "mythic token", "mythic tokens" }

		snap.KeepWbBag = hasAlias(lockTerms, wbAliases) or hasAlias(extraTradeTerms, wbAliases)
		snap.KeepLootBag = hasAlias(lockTerms, lbAliases) or hasAlias(extraTradeTerms, lbAliases)
		snap.KeepPetEgg = hasAlias(lockTerms, peAliases) or hasAlias(extraTradeTerms, peAliases)
		snap.KeepBeastEgg = hasAlias(lockTerms, beAliases) or hasAlias(extraTradeTerms, beAliases)
		snap.KeepWinterEgg = hasAlias(lockTerms, weAliases) or hasAlias(extraTradeTerms, weAliases)
		snap.KeepCharmCapsule = hasAlias(lockTerms, capAliases) or hasAlias(extraTradeTerms, capAliases)
		snap.KeepMythicToken = hasAlias(lockTerms, mtAliases) or isSender

		if not isSender then
			snap.TradePlan = nil
			return
		end

		local tradeStacks = {}
		local tradeChars = {}
		local tradePets = {}
		local tradeGear = {}
		local hasInstantValuable = false
		local totalStackQty = 0
		local smithPendingId = (type(data.smithPending) == "table" and data.smithPending.id ~= nil) and tostring(data.smithPending.id) or nil
		local isEquipReady = (#snap.GearEquipOps == 0)
			and (snap.BestPetUid == snap.EquippedPetUid or #tostring(snap.BestPetUid or "") == 0)
			and (snap.BestPetCharmUpgrade == nil)

		if Pets and type(Pets.Stacks) == "table" and type(Pets.Eggs) == "function" then
			for _, st in ipairs(Pets.Stacks) do
				if type(st) == "table" and type(st.key) == "string" and not st.bound then
					local sKey = st.key
					local sName = tostring(st.name or sKey)
					local sKeyLow = string.lower(sKey)
					local sNameLow = string.lower(sName)
					local blocked = (TradeItems and type(TradeItems.IsStackBlocked) == "function" and SafeFnResult(TradeItems.IsStackBlocked, sKey) == true) or false
					if not blocked and (sKey ~= "winter_egg" or snap.PaidOk) then
						local okCnt, rawCnt = SafeFnCall(Pets.Eggs, data, sKey)
						local qty = okCnt and math.floor(tonumber(rawCnt) or 0) or 0
						if qty > 0 then
							local explicitWanted = extraTradeTerms[sKeyLow] or extraTradeTerms[sNameLow]
							local want = false
							local prio = 50
							local instant = false
							local isVoucher = (st.voucher == true)

							if AUTO_TRADE_HIGH_VALUE.HeroStacks[sKey] or st.char ~= nil then
								want = true
								prio = 1
								instant = true
							elseif st.fskin ~= nil or extraTradeTerms["fighterskins"] then
								if st.fskin ~= nil then
									want = true
									prio = 2
									instant = true
								end
							elseif isVoucher then
								want = true
								prio = 3
								instant = true
							elseif st.pskin ~= nil then
								local skinDef = (type(Pets.Skins) == "table") and Pets.Skins[st.pskin] or nil
								local skinR = (type(skinDef) == "table" and tonumber(skinDef.r)) or 0
								if isEquipReady and (skinR >= AUTO_TRADE_HIGH_VALUE.MinCharmRarityAuto or explicitWanted or extraTradeTerms["charms"]) then
									want = true
									prio = 10 - math.min(5, skinR)
									if skinR >= 4 then instant = true end
								end
							elseif sKey == "egg" then
								if (Config.SummonAndRoll.AutoHatchPetEggs == false) or hasAlias(extraTradeTerms, peAliases) then
									want = true
									prio = 20
								end
							elseif sKey == "beast" then
								if (Config.SummonAndRoll.AutoHatchBeastEggs == false) or hasAlias(extraTradeTerms, beAliases) then
									want = true
									prio = 18
								end
							elseif sKey == "winter_egg" then
								if (Config.SummonAndRoll.AutoHatchWinterEggs == false) or hasAlias(extraTradeTerms, weAliases) then
									want = true
									prio = 17
								end
							elseif sKey == "captoken" then
								if (Config.SummonAndRoll.AutoOpenCharmCapsules == false) or hasAlias(extraTradeTerms, capAliases) then
									want = true
									prio = 19
								end
							elseif sKey == "wbbag" and hasAlias(extraTradeTerms, wbAliases) then
								want = true
								prio = 15
							elseif sKey == "lootbag" and hasAlias(extraTradeTerms, lbAliases) then
								want = true
								prio = 16
							elseif sKey == "ekey" and hasAlias(extraTradeTerms, ekAliases) then
								want = true
								prio = 14
							elseif sKey == "mtoken" then
								want = true
								prio = 12
								instant = true
							elseif explicitWanted then
								want = true
								prio = 25
							end

							if want then
								table.insert(tradeStacks, {
									Key = sKey,
									Name = sName,
									Qty = qty,
									Prio = prio,
									Instant = instant,
									IsVoucher = isVoucher,
								})
								totalStackQty = totalStackQty + qty
								if instant then
									hasInstantValuable = true
								end
							end
						end
					end
				end
			end
			table.sort(tradeStacks, function(a, b)
				if a.Prio ~= b.Prio then return a.Prio < b.Prio end
				return a.Qty > b.Qty
			end)
		end

		if Defs and type(Defs.Chars) == "table" and type(Defs.CharTradeable) == "function" and type(data.owned) == "table" then
			for charKey, rawCnt in pairs(data.owned) do
				local dupes = tonumber(rawCnt) or 0
				if dupes >= 1 then
					local cdef = Defs.Chars[charKey]
					if type(cdef) == "table" and SafeFnResult(Defs.CharTradeable, charKey) == true then
						local cName = tostring(cdef.name or charKey)
						local isLim = (cdef.limited == true) or (tonumber(cdef.rarity) or 0) >= 4
						if isLim or extraTradeTerms[string.lower(charKey)] or extraTradeTerms[string.lower(cName)] then
							table.insert(tradeChars, {
								Key = charKey,
								Name = cName,
								Rarity = tonumber(cdef.rarity) or 0,
							})
							hasInstantValuable = true
						end
					end
				end
			end
			table.sort(tradeChars, function(a, b) return a.Rarity > b.Rarity end)
		end

		if isEquipReady and type(data.petBag) == "table" then
			for _, pr in ipairs(ownedPets) do
				local rawP = data.petBag[pr.Uid]
				if rawP and (not pr.Equipped) and (not pr.Bound) and (pr.Uid ~= snap.EquippedPetUid) and (pr.Uid ~= snap.BestPetUid) then
					local pBlocked = (TradeItems and type(TradeItems.IsPetBlocked) == "function" and SafeFnResult(TradeItems.IsPetBlocked, rawP) == true) or false
					if not pBlocked then
						local pKeyLow = string.lower(tostring(pr.Key or ""))
						local pNameLow = string.lower(tostring(pr.Name or ""))
						local isHighVal = AUTO_TRADE_HIGH_VALUE.Pets[pr.Key]
							or (pr.RarityIdx >= AUTO_TRADE_HIGH_VALUE.MinPetRarityAuto)
							or (pr.RarityIdx >= 4 and pr.Shiny)
							or extraTradeTerms[pKeyLow]
							or extraTradeTerms[pNameLow]
							or (extraTradeTerms["mythicpet"] and pr.RarityIdx >= 4)
							or (extraTradeTerms["shinypet"] and pr.Shiny)
						if isHighVal then
							table.insert(tradePets, {
								Id = pr.Uid,
								Key = pr.Key,
								Name = pr.Name,
								RarityIdx = pr.RarityIdx,
								Shiny = pr.Shiny,
								Locked = pr.Locked,
								Score = pr.Score,
							})
							hasInstantValuable = true
						end
					end
				end
			end
			table.sort(tradePets, function(a, b)
				if a.RarityIdx ~= b.RarityIdx then return a.RarityIdx > b.RarityIdx end
				if a.Shiny ~= b.Shiny then return a.Shiny end
				return a.Score > b.Score
			end)
		end

		if isEquipReady and type(data.gear) == "table" and Meta and type(Meta.GearTradeable) == "function" then
			for _, g in ipairs(ownedGearList) do
				local rawG = data.gear[g.Id]
				if rawG and (g.Wearer == nil) and (g.Id ~= smithPendingId) then
					local canTr = (SafeFnResult(Meta.GearTradeable, rawG) == true)
					local gBlocked = (TradeItems and type(TradeItems.IsGearBlocked) == "function" and SafeFnResult(TradeItems.IsGearBlocked, rawG) == true) or false
					if canTr and not gBlocked then
						local gKeyLow = string.lower(tostring(g.TypeKey or ""))
						local gNameLow = string.lower(tostring(g.Name or ""))
						local isHighVal = AUTO_TRADE_HIGH_VALUE.Gear[g.TypeKey]
							or (g.RarityIdx >= AUTO_TRADE_HIGH_VALUE.MinGearRarityAuto)
							or (g.RarityIdx >= 5 and g.Grade == "X")
							or extraTradeTerms[gKeyLow]
							or extraTradeTerms[gNameLow]
							or (extraTradeTerms["mythicgear"] and g.RarityIdx >= 5)
							or (extraTradeTerms["limitedgear"] and g.RarityIdx >= 6)
							or (extraTradeTerms["secretgear"] and g.RarityIdx >= 7)
						local keepForOwnTeam = (g.RarityIdx >= 5 and g.RarityIdx <= 6 and mainTeamMythicCount < 8 and not extraTradeTerms[gKeyLow] and not extraTradeTerms[gNameLow])
						if isHighVal and not keepForOwnTeam then
							table.insert(tradeGear, {
								Id = g.Id,
								TypeKey = g.TypeKey,
								Name = g.Name,
								RarityIdx = g.RarityIdx,
								Grade = g.Grade,
								Locked = g.Locked,
								Score = g.Score,
							})
							hasInstantValuable = true
						end
					end
				end
			end
			table.sort(tradeGear, function(a, b)
				if a.RarityIdx ~= b.RarityIdx then return a.RarityIdx > b.RarityIdx end
				return a.Score > b.Score
			end)
		end

		local totalItems = #tradeStacks + #tradeChars + #tradePets + #tradeGear
		local minStackTrig = tonumber(atCfg.MinStackTrigger) or 20
		local bagPressure = (snap.GearBagFree <= 25 and #tradeGear > 0) or (snap.PetBagFree <= 15 and #tradePets > 0)
		local eligible = (snap.Level >= 25) and snap.TradeOk and (not snap.TradeVerifyBlocked)
		local shouldTrade = eligible and totalItems > 0 and (hasInstantValuable or totalStackQty >= minStackTrig or bagPressure)

		snap.TradePlan = {
			Eligible = eligible,
			ShouldTrade = shouldTrade,
			HasInstantValuable = hasInstantValuable,
			TotalStackQty = totalStackQty,
			TotalEntries = totalItems,
			Stacks = tradeStacks,
			Chars = tradeChars,
			Pets = tradePets,
			Gear = tradeGear,
		}
	end)

	ScriptStorage.LiveSnapshot = snap
	ScriptStorage.BaselineSnapshotDone = true
	return true
end

local function RefreshLiveGameState()
	local pd = ScriptStorage.PlayerData
	local snap = ScriptStorage.LiveSnapshot
	if not snap then
		pd.Level = tonumber(LocalPlayer:GetAttribute("Level")) or pd.Level
		pd.Power = tonumber(LocalPlayer:GetAttribute("Power")) or pd.Power
		pd.VIP = (LocalPlayer:GetAttribute("VIP") == true)
	end

	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	local rollBrawl = pgui and pgui:FindFirstChild("RollBrawl")
	if not rollBrawl then
		return
	end

	local hud = rollBrawl:FindFirstChild("HUD")
	if hud then
		local function isVis(childName)
			local inst = hud:FindFirstChild(childName) or rollBrawl:FindFirstChild(childName, true)
			return IsGuiVisible(inst)
		end

		if isVis("LeaveStory") then
			pd.ActiveInstance = "Story"
		elseif isVis("LeaveRaid") or isVis("RaidParty") then
			pd.ActiveInstance = "Raid"
		elseif isVis("GiveUpRush") or isVis("RushChoice") or isVis("RushResult") then
			pd.ActiveInstance = "BossRush"
		elseif isVis("GiveUpElem") then
			pd.ActiveInstance = "ElemRush"
		elseif isVis("BossGiveUp") then
			pd.ActiveInstance = "WorldOrGuildBoss"
		elseif isVis("DungeonLeave") or isVis("DungeonChoice") then
			pd.ActiveInstance = "Dungeon"
		elseif isVis("GiveUpArena") or isVis("GiveUpDuel") or isVis("SeasonResult") or isVis("SeasonArenaResult") or isVis("ArenaSeasonResult") then
			pd.ActiveInstance = "PvP"
		else
			pd.ActiveInstance = "Infinite"
		end

		if not snap then
			local gemsBox = hud:FindFirstChild("Gems")
			if gemsBox then
				local bestNum = nil
				for _, desc in ipairs(gemsBox:GetDescendants()) do
					if desc:IsA("TextLabel") and desc.Visible then
						local parsed = ParseNumericText(desc.Text)
						if parsed ~= nil and (bestNum == nil or parsed > bestNum) then
							bestNum = parsed
						end
					end
				end
				if bestNum ~= nil then
					pd.Gems = bestNum
					if pd.StartGems == nil then
						pd.StartGems = bestNum
					end
					if pd.LastObservedGems ~= nil and bestNum > pd.LastObservedGems then
						pd.SessionGemsEarned = (pd.SessionGemsEarned or 0) + (bestNum - pd.LastObservedGems)
					end
					pd.LastObservedGems = bestNum
				end
			end
		end

		local wbBtn = hud:FindFirstChild("WorldBossTimer")
		if wbBtn then
			for _, desc in ipairs(wbBtn:GetDescendants()) do
				if desc:IsA("TextLabel") and #desc.Text > 0 then
					pd.WorldBossTimerText = desc.Text
					break
				end
			end
		end

		if not snap or #ScriptStorage.EquippedTeam == 0 then
			local cardsFrame = hud:FindFirstChild("Cards")
			if cardsFrame then
				local liveCards = {}
				for _, card in ipairs(cardsFrame:GetChildren()) do
					if card:IsA("GuiObject") and card.Visible then
						local heroTitle = nil
						local heroLv = 1
						for _, lbl in ipairs(card:GetDescendants()) do
							if lbl:IsA("TextLabel") and lbl.Visible then
								local txt = string.gsub(lbl.Text, "^%s*(.-)%s*$", "%1")
								local lvMatch = txt:match("[Ll][Vv]%.?%s*(%d+)")
								if lvMatch then
									heroLv = tonumber(lvMatch) or heroLv
								elseif #txt >= 3 and not txt:find("/") and txt:upper() ~= "READY" and not txt:find("^%+%d") then
									if not heroTitle or #txt > #heroTitle then
										heroTitle = txt
									end
								end
							end
						end
						if heroTitle then
							local meta = META_DB.Heroes[heroTitle]
							table.insert(liveCards, {
								Name = heroTitle,
								Level = heroLv,
								Rarity = (meta and meta.Rarity) or "Active",
								IconKey = meta and meta.IconKey or nil,
							})
						end
					end
				end
				if #liveCards > 0 then
					ScriptStorage.EquippedTeam = liveCards
				end
			end
		end

		local foundBanner = false
		for _, child in ipairs(hud:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible then
				for _, lbl in ipairs(child:GetDescendants()) do
					if lbl:IsA("TextLabel") and lbl.Visible then
						local t = lbl.Text
						local tUp = string.upper(t)
						if t:find("WAVE %d+") or t:find("Sóng %d+") or tUp:find("SECRET BOSS", 1, true) or tUp:find("GOLDEN SKY", 1, true) or t == "RAID BOSS" or t == "BOSS RUSH" or t:find("STORY") then
							pd.WaveBanner = t
							foundBanner = true
							break
						end
					end
				end
			end
			if foundBanner then
				break
			end
		end
		if not foundBanner and snap then
			pd.WaveBanner = string.format("Wave %d (Best %d)", snap.Wave, snap.BestWave)
		end
		local bannerUp = string.upper(tostring(pd.WaveBanner or ""))
		if string.find(bannerUp, "SECRET BOSS", 1, true) or string.find(bannerUp, "GOLDEN SKY", 1, true) then
			pd.ActiveInstance = "SecretBoss"
			ScriptStorage.Stats.SecretBossActive = true
		elseif ScriptStorage.Stats.SecretBossActive and (os.clock() - (ScriptStorage.Stats.LastSecretBossEngageClock or -9999)) > 8 and not IsGuiVisible(hud:FindFirstChild("Revive")) then
			if bannerUp:find("WAVE %d+") or pd.ActiveInstance == "Raid" or pd.ActiveInstance == "BossRush" or pd.ActiveInstance == "ElemRush" or pd.ActiveInstance == "WorldOrGuildBoss" then
				ScriptStorage.Stats.SecretBossActive = false
				ScriptStorage.Stats.LastSecretBossHpRatio = nil
			end
		end
	end
end

local function FindVisibleButtonByKeywords(root, keywords)
	if not root or not IsGuiVisible(root) then
		return nil, nil
	end
	for _, desc in ipairs(root:GetDescendants()) do
		local hasChildButton = false
		if desc:IsA("GuiButton") and desc:GetAttribute("Window") ~= true and IsGuiVisible(desc) then
			for _, ch in ipairs(desc:GetDescendants()) do
				if ch:IsA("GuiButton") and IsGuiVisible(ch) then
					hasChildButton = true
					break
				end
			end
		end
		if desc:IsA("GuiButton") and desc:GetAttribute("Window") ~= true and (not hasChildButton) and IsGuiVisible(desc) and desc.AbsoluteSize.X >= 20 and desc.AbsoluteSize.Y >= 16 then
			local combined = string.lower(desc.Name .. " " .. (desc:IsA("TextButton") and desc.Text or ""))
			for _, sub in ipairs(desc:GetDescendants()) do
				if sub:IsA("TextLabel") and IsGuiVisible(sub) and #sub.Text > 0 then
					combined = combined .. " " .. string.lower(sub.Text)
				end
			end
			for _, kw in ipairs(keywords) do
				if string.find(combined, kw, 1, true) then
					if not string.find(combined, "r$", 1, true) and not string.find(combined, "robux", 1, true) and not string.find(combined, "paid", 1, true) then
						return desc, kw
					end
				end
			end
		end
	end
	return nil, nil
end

local function FindTextInGui(root, patterns)
	if not root or not IsGuiVisible(root) then
		return false, nil
	end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then
			local lower = string.lower(desc.Text)
			for _, pat in ipairs(patterns) do
				if string.find(lower, pat, 1, true) then
					return true, desc
				end
			end
		end
	end
	return false, nil
end

local function HandleTutorialAndUrgentModals()
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	local rollBrawl = pgui and pgui:FindFirstChild("RollBrawl")
	local hud = rollBrawl and rollBrawl:FindFirstChild("HUD")
	local pd = ScriptStorage.PlayerData
	local snap = ScriptStorage.LiveSnapshot

	local function findModal(name)
		return (hud and hud:FindFirstChild(name)) or (rollBrawl and rollBrawl:FindFirstChild(name, true))
	end

	local function isHudVisible(name)
		local inst = findModal(name)
		return IsGuiVisible(inst)
	end

	if Config.General.AutoClearTutorial and snap and snap.Tut < 2 then
		pd.TutorialActive = true
		if snap.Tut == 0 then
			SetTask("Tutorial Step 0/2 -> Calling Tutorial('pull') for FREE Epic+ x10!", "TutorialController", "Recruiting guaranteed starter 4-hero squad")
			local ok, res = InvokeGameAction("Tutorial", "pull")
			if ok then
				ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 10
				DebugLog("TUTORIAL", "Tutorial('pull') invoked -> " .. tostring(type(res) == "table" and (res.ok or res.msg) or res))
			end
			task.wait(0.8)
			return true
		elseif snap.Tut == 1 then
			SetTask("Tutorial Step 1/2 -> Calling Tutorial('done') for +500 Free Gems!", "TutorialController", "Completing onboarding & unlocking Infinite/Story")
			local ok, res = InvokeGameAction("Tutorial", "done")
			if ok then
				pd.TutorialCompleted = true
				DebugLog("TUTORIAL", "Tutorial('done') invoked -> " .. tostring(type(res) == "table" and (res.ok or res.msg) or res))
			end
			task.wait(0.6)
			return true
		end
	end

	if not rollBrawl then
		return false
	end

	do
		local hasSecretPopup = isHudVisible("SecretOffer") or FindTextInGui(rollBrawl, { "golden sky emperor", "secret boss appeared" })
		pd.SecretBossModalOpen = hasSecretPopup
		if hasSecretPopup then
			ScriptStorage.Stats.SecretBossActive = true
			ScriptStorage.Stats.LastSecretBossEngageClock = os.clock()
			ScriptStorage.Stats.LastSecretBossHpRatio = 1.0
			SetTask("Secret Boss Golden Sky Emperor appeared -> Instant FIGHT!", "SecretBoss", "Drops: Golden Dragon Cannon (Divine) & Mantle")
			InvokeGameAction("SecretBossAction", "fight")
			local secretWin = findModal("SecretOffer")
			local fightBtn = FindVisibleButtonByKeywords(secretWin or rollBrawl, { "fight!", "chiến đấu" })
			if fightBtn then
				TriggerGuiButton(fightBtn)
			end
			ScriptStorage.Stats.SecretBossFights = ScriptStorage.Stats.SecretBossFights + 1
			task.wait(0.15)
			return true
		end
	end

	local reviveWin = findModal("Revive")
	local hasFellPopup = IsGuiVisible(reviveWin)
	pd.TeamFellModalOpen = hasFellPopup
	if hasFellPopup then
		local freeTokens = (snap and tonumber(snap.ReviveTokens)) or 0
		local inSecretBoss = (pd.ActiveInstance == "SecretBoss")
			or (ScriptStorage.Stats.SecretBossActive == true and (os.clock() - (ScriptStorage.Stats.LastSecretBossEngageClock or -9999)) < 180)
			or (snap and snap.FieldHasSecretBoss == true)
			or FindTextInGui(hud, { "secret boss", "golden sky emperor" })
		local sbHpRatio = nil
		if inSecretBoss then
			if snap and (snap.FieldHasSecretBoss or pd.ActiveInstance == "SecretBoss" or ScriptStorage.Stats.SecretBossActive) and type(snap.BossHpRatio) == "number" then
				sbHpRatio = snap.BossHpRatio
			else
				sbHpRatio = ScriptStorage.Stats.LastSecretBossHpRatio
			end
		end

		if freeTokens > 0 and inSecretBoss and type(sbHpRatio) == "number" and sbHpRatio > 0 and sbHpRatio < 0.30 then
			SetTask(
				string.format("Secret Boss at %d%% HP (<30%%) -> Using Free Revive Token (%d left)!", math.floor(sbHpRatio * 100 + 0.5), freeTokens),
				"SecretBoss",
				"Calling Remotes.Revive('token') to finish Golden Sky Emperor"
			)
			local tokenBtn = FindVisibleButtonByKeywords(reviveWin, { "token" })
			if tokenBtn then
				TriggerGuiButton(tokenBtn)
				task.wait(0.35)
			end
			if IsGuiVisible(reviveWin) then
				InvokeGameAction("ReviveAction", "token")
				task.wait(0.25)
			end
			return true
		end

		do
			local nowLoss = os.clock()
			if (nowLoss - (ScriptStorage.Stats.LastLossClock or -9999)) >= 2.0 then
				ScriptStorage.Stats.LastLossClock = nowLoss
				ScriptStorage.Stats.Losses = (ScriptStorage.Stats.Losses or 0) + 1
			end
		end
		local fellInst = pd.ActiveInstance
		local bossHpLeft = (snap and type(snap.BossHpRatio) == "number" and snap.BossHpRatio) or ScriptStorage.Stats.LastActiveBossHpRatio
		local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig
		if inSecretBoss then
			ScriptStorage.Stats.SecretBossActive = false
			ScriptStorage.Stats.LastSecretBossHpRatio = nil
			SetTask("Team fell vs Secret Boss -> Instant GIVE UP & resuming Kaitun tasks", "Recovery", "No free token or Boss HP >= 30%")
		elseif fellInst == "Story" then
			RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig)
			SetTask("Team fell in Story push -> PowerGate set & farming cleared stages/Raids", "Recovery", "Instant fallback (no fixed timer)")
		elseif fellInst == "Raid" then
			local fBk = ScriptStorage.Stats.ActiveRaidBossKey or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.BossKey)
			local fDf = ScriptStorage.Stats.ActiveRaidDiffId or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.DiffId)
			if fBk and fDf then
				RecordTargetPowerGate("raid:" .. tostring(fBk) .. ":" .. tostring(fDf), pd.Power, bossHpLeft, curSig)
			end
			SetTask("Raid tier too tough -> PowerGate set & downshifting immediately", "Recovery", "Resumes automatically once Power grows")
		elseif fellInst == "ElemRush" then
			RecordTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey, pd.Power, bossHpLeft, curSig)
			SetTask("Team fell in Elemental Rush -> PowerGate set for this Boss only", "Recovery", "Resumes automatically once Power grows")
		elseif fellInst == "BossRush" or fellInst == "Dungeon" then
			RecordTargetPowerGate((fellInst == "BossRush") and "rush:bijuu" or "dungeon:active", pd.Power, bossHpLeft, curSig)
			SetTask("Team fell in " .. tostring(fellInst) .. " -> PowerGate set & farming Power", "Recovery", "Resumes automatically once Power grows")
		else
			SetTask("Team fell -> Instant GIVE UP & continuing Kaitun routing", "Recovery", "Returning to active Kaitun cycle")
		end
		ScriptStorage.Stats.LastActiveBossHpRatio = nil
		InvokeGameAction("ReviveAction", "giveup")
		pcall(function()
			reviveWin.Visible = false
		end)
		task.wait(0.08)
		if IsGuiVisible(reviveWin) then
			local giveUpBtn = reviveWin:FindFirstChild("ReviveGiveUp", true) or FindVisibleButtonByKeywords(reviveWin, { "give up", "từ bỏ" })
			if giveUpBtn then
				TriggerGuiButton(giveUpBtn)
				task.wait(0.15)
			end
			pcall(function()
				reviveWin.Visible = false
			end)
		end
		return true
	end

	local rushFrame = findModal("RushChoice")
	if IsGuiVisible(rushFrame) then
		local nextRecPower = 0
		if rushFrame then
			for _, desc in ipairs(rushFrame:GetDescendants()) do
				if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then
					local recToken = desc.Text:match("[Pp][Oo][Ww][Ee][Rr]%s*:?%s*([%d%,%.]+[KkMmBb]?)")
					if recToken then
						local parsed = ParseNumericText(recToken)
						if parsed and parsed > nextRecPower then
							nextRecPower = parsed
						end
					end
				end
			end
		end
		local safeToContinue = (nextRecPower > 0 and pd.Power >= nextRecPower)
			or (nextRecPower == 0 and pd.Power >= 100000)
		local rushCmd = safeToContinue and "continue" or "quit"
		if safeToContinue then
			SetTask("Beast Rush Choice -> Team Power sufficient, continuing to next Beast!", "BeastRush", "Calling Remotes.Rush('continue')")
		else
			RecordTargetPowerGate("rush:bijuu", pd.Power, 0.15, (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig)
			SetTask("Beast Rush Choice -> Next Beast too strong, banking 100% Gems!", "BeastRush", "Calling Remotes.Rush('quit')")
		end
		ScriptStorage.Stats.LastBeastRushAttempt = os.clock()
		local okRc, resRc = InvokeGameAction("RushAction", rushCmd)
		task.wait(0.10)
		if IsGuiVisible(rushFrame) then
			local rushBtn = FindVisibleButtonByKeywords(rushFrame, { rushCmd })
			if rushBtn then
				TriggerGuiButton(rushBtn)
				task.wait(0.15)
			end
			if okRc and type(resRc) == "table" and resRc.ok == true and IsGuiVisible(rushFrame) then
				pcall(function() rushFrame.Visible = false end)
			end
		end
		return true
	end

	local function startSoloRaidQuick(bossKey, diffId)
		local cmd = (bossKey == "krampus") and "soloWinter" or "create"
		local okCr, resCr = InvokeGameAction("RaidAction", cmd, diffId, bossKey)
		if okCr and type(resCr) == "table" and resCr.ok == true then
			task.wait(0.2)
			InvokeGameAction("RaidAction", "start")
			return true
		end
		return false
	end

	local function handleResultWindow(winName, remoteKey, remoteArg, failKind)
		local win = findModal(winName)
		if not IsGuiVisible(win) then
			return false
		end
		ScriptStorage.Stats.SecretBossActive = false
		ScriptStorage.Stats.LastSecretBossHpRatio = nil
		local ribbon = win:FindFirstChild("ribbon", true)
		local titleLbl = (ribbon and ribbon:FindFirstChild("Label")) or win:FindFirstChild("ResTitle", true)
		local titleLow = (titleLbl and titleLbl:IsA("TextLabel") and string.lower(titleLbl.Text)) or ""
		local isDefeat = (string.find(titleLow, "defeat", 1, true) ~= nil)
			or (string.find(titleLow, "lost", 1, true) ~= nil)
			or (string.find(titleLow, "failed", 1, true) ~= nil)
			or (winName ~= "GuildBossResult" and string.find(titleLow, "fell", 1, true) ~= nil)
			or (string.find(titleLow, "thất bại", 1, true) ~= nil)
			or (winName == "RushResult" and #titleLow > 0 and (string.find(titleLow, "cleared", 1, true) == nil) and (string.find(titleLow, "victory", 1, true) == nil))
		local bossHpLeft = ScriptStorage.Stats.LastActiveBossHpRatio
		if isDefeat and bossHpLeft == nil then
			for _, desc in ipairs(win:GetDescendants()) do
				if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then
					local pctStr = desc.Text:match("(%d+)%%%s*[Hh][Pp]%s*[Ll][Ee][Ff][Tt]")
					if pctStr and tonumber(pctStr) then
						bossHpLeft = math.clamp(tonumber(pctStr) / 100, 0.01, 1.0)
						break
					end
				end
			end
		end
		ScriptStorage.Stats.LastActiveBossHpRatio = nil
		local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig
		local modeNow = Config.Combat.Mode
		if winName == "GuildBossResult" then
			local remGb = tonumber(ScriptStorage.Stats.GuildBossTriesLeft) or 0
			if remGb > 1 then
				ScriptStorage.Stats.GuildBossTriesLeft = remGb - 1
				local okAg, resAg = InvokeGameAction("Guild", "bossagain")
				if okAg and type(resAg) == "table" and resAg.ok == true then
					ScriptStorage.Stats.ActiveTaskLabel = "Guild Boss • Daily Attempt"
					SetTask(ScriptStorage.Stats.ActiveTaskLabel, "GuildController", "0s chain via Guild('bossagain')")
					pcall(function() win.Visible = false end)
					task.wait(0.12)
					return true
				end
			end
			ScriptStorage.Stats.GuildBossTriesLeft = 0
			ScriptStorage.Stats.LastGuildTavernCheck = 0
		end
		if not isDefeat then
			local nowWin = os.clock()
			if (nowWin - (ScriptStorage.Stats.LastWinClock or -9999)) >= 0.8 then
				ScriptStorage.Stats.LastWinClock = nowWin
				ScriptStorage.Stats.Wins = (ScriptStorage.Stats.Wins or 0) + 1
			end
			if winName == "RaidResult" and ScriptStorage.Stats.ActiveRaidBossKey and ScriptStorage.Stats.ActiveRaidDiffId then
				local clearedKey = tostring(ScriptStorage.Stats.ActiveRaidBossKey) .. ":" .. tostring(ScriptStorage.Stats.ActiveRaidDiffId)
				ScriptStorage.Stats.ClearedRaidTiers[clearedKey] = true
				ClearTargetPowerGate("raid:" .. clearedKey)
			elseif winName == "StoryResult" then
				ClearTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey)
			elseif winName == "ElemResult" then
				ClearTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey)
			elseif winName == "RushResult" then
				ClearTargetPowerGate("rush:bijuu")
			end
		else
			local nowLoss = os.clock()
			if (nowLoss - (ScriptStorage.Stats.LastLossClock or -9999)) >= 2.0 then
				ScriptStorage.Stats.LastLossClock = nowLoss
				ScriptStorage.Stats.Losses = (ScriptStorage.Stats.Losses or 0) + 1
			end
		end
		local rushGated = IsTargetPowerGated("rush:bijuu", pd.Power, curSig)
		local pHop = ScriptStorage.Stats.PendingTradeHop
		local hasPendingTradeHop = (type(pHop) == "table" and type(pHop.JobId) == "string" and #pHop.JobId > 0 and pHop.JobId ~= game.JobId and (os.clock() - (tonumber(pHop.SetAt) or 0)) <= 150)
		local hasUrgentEvent = hasPendingTradeHop or (snap and (
			(Config.Combat.PrioritizeWorldBoss and snap.WorldBossUp and not ScriptStorage.Stats.WorldBossDead)
			or ScriptStorage.Stats.GuildBossReady
			or ((not rushGated) and Config.Combat.PrioritizeTailedBeastRush and (snap.RushRestLeft or 0) <= 0 and pd.Power >= Config.Combat.MinPowerForBeastRush)
			or (snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight == true)
			or (Config.Combat.AutoElementalRush and snap.ElemRushTarget ~= nil)
		))
		local raidEligible = snap and modeNow ~= "Story" and modeNow ~= "Infinite"
			and pd.Level >= Config.Combat.MinLevelForRaidPivot and pd.Power >= Config.Combat.MinPowerForRaid and snap.OptimalRaidPlan ~= nil
		local needBetweenMatchTeamSwap = Config.TeamAndHeroes.AutoEquipBestTeam and snap and snap.NeedTeamUpdate and #snap.BestTeam4 > 0
		local bestRepStory = snap and snap.BestReplayStoryTarget or nil
		local repStoryIsW2 = (bestRepStory ~= nil and (tonumber(bestRepStory.Stage) or 0) >= 46)
		local storyReplayQuota = 0
		if bestRepStory then
			if pd.Level < 50 then
				storyReplayQuota = 5
			elseif repStoryIsW2 or (snap and snap.AllMainTeamMaxLevel ~= true) then
				storyReplayQuota = 3
			end
		end

		if winName == "StoryResult" and modeNow ~= "Infinite" and not hasUrgentEvent and not needBetweenMatchTeamSwap and snap then
			if isDefeat then
				ScriptStorage.Stats.ActiveStoryIsStarHunt = false
				RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig)
				local fb = bestRepStory
				if modeNow == "All" and (storyReplayQuota <= 0 or (ScriptStorage.Stats.HybridPhaseRuns or 0) >= storyReplayQuota or not fb) then
					ScriptStorage.Stats.HybridModePhase = "Infinite"
					ScriptStorage.Stats.HybridPhaseRuns = 0
					ScriptStorage.Stats.InfActiveSeconds = 0
					ScriptStorage.Stats.InfPeakWave = 0
					ScriptStorage.Stats.InfStallSeconds = 0
				elseif fb and (modeNow ~= "Raid" or not raidEligible) then
					ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(fb.Stage) .. ":" .. tostring(fb.DiffId)
					ScriptStorage.Stats.ActiveStoryIsStarHunt = false
					ScriptStorage.Stats.ActiveStoryStarKey = tostring(fb.Stage) .. ":" .. tostring(fb.DiffId)
					local runDisp = math.min(math.max(1, storyReplayQuota), (ScriptStorage.Stats.HybridPhaseRuns or 0) + 1)
					ScriptStorage.Stats.ActiveTaskLabel = (modeNow == "All")
						and string.format("Story • %s [%s] (%d/%d)", FormatStoryStage(fb.Stage), fb.DiffName, runDisp, math.max(1, storyReplayQuota))
						or string.format("Story • %s [%s]", FormatStoryStage(fb.Stage), fb.DiffName)
					SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", "PowerGate set on failed stage")
					local okFb, resFb = InvokeGameAction("StoryAction", "start", fb.Stage, fb.DiffId)
					if okFb and type(resFb) == "table" and resFb.ok == true then
						pcall(function() win.Visible = false end)
						task.wait(0.1)
						return true
					end
				end
			else
				local gatedJustNowKey = nil
				if ScriptStorage.Stats.ActiveStoryIsStarHunt and type(ScriptStorage.Stats.ActiveStoryStarKey) == "string" then
					local prevStarKey = ScriptStorage.Stats.ActiveStoryStarKey
					ScriptStorage.Stats.ActiveStoryIsStarHunt = false
					task.wait(0.45)
					local freshSnap = ScriptStorage.LiveSnapshot or snap
					local newStars = (freshSnap and type(freshSnap.StoryStarsMap) == "table" and tonumber(freshSnap.StoryStarsMap[prevStarKey])) or 0
					if newStars < 3 then
						RecordTargetPowerGate("story3s:" .. prevStarKey, pd.Power, 0.25, curSig)
						gatedJustNowKey = prevStarKey
						DebugLog("STORY", string.format("Star-hunt %s finished with %d/3 stars -> PowerGate set (+12%% Pow)", prevStarKey, newStars))
					end
					snap = freshSnap
				else
					ScriptStorage.Stats.ActiveStoryIsStarHunt = false
				end
				local pushTarget = snap.NextStoryTarget
				if pushTarget and gatedJustNowKey and pushTarget.IsEggFarm and (tostring(pushTarget.Stage) .. ":" .. tostring(pushTarget.DiffId)) == gatedJustNowKey then
					pushTarget = nil
				end
				if modeNow == "All" then
					local doneRuns = (ScriptStorage.Stats.HybridPhaseRuns or 0) + 1
					ScriptStorage.Stats.HybridPhaseRuns = doneRuns
					if (not pushTarget) and (storyReplayQuota <= 0 or doneRuns >= storyReplayQuota or not bestRepStory) then
						ScriptStorage.Stats.HybridModePhase = "Infinite"
						ScriptStorage.Stats.HybridPhaseRuns = 0
						ScriptStorage.Stats.InfActiveSeconds = 0
						ScriptStorage.Stats.InfPeakWave = 0
						ScriptStorage.Stats.InfStallSeconds = 0
						DebugLog("CYCLE", string.format("Completed Story phase (%d wins) -> Switching to Full Infinite", doneRuns))
					else
						local stNext = pushTarget or bestRepStory
						if stNext then
							ScriptStorage.Stats.HybridModePhase = "Story"
							ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(stNext.Stage) .. ":" .. tostring(stNext.DiffId)
							ScriptStorage.Stats.ActiveStoryIsStarHunt = (stNext.IsEggFarm == true)
							ScriptStorage.Stats.ActiveStoryStarKey = tostring(stNext.Stage) .. ":" .. tostring(stNext.DiffId)
							ScriptStorage.Stats.ActiveTaskLabel = pushTarget
								and string.format("Story Push • %s [%s]", FormatStoryStage(stNext.Stage), stNext.DiffName)
								or string.format("Story • %s [%s] (%d/%d)", FormatStoryStage(stNext.Stage), stNext.DiffName, doneRuns + 1, math.max(1, storyReplayQuota))
							SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", "0s Story transition")
							local okSt, resSt = InvokeGameAction("StoryAction", "start", stNext.Stage, stNext.DiffId)
							if okSt and type(resSt) == "table" and resSt.ok == true then
								pcall(function() win.Visible = false end)
								task.wait(0.1)
								return true
							end
						else
							ScriptStorage.Stats.HybridModePhase = "Infinite"
							ScriptStorage.Stats.HybridPhaseRuns = 0
							ScriptStorage.Stats.InfActiveSeconds = 0
							ScriptStorage.Stats.InfPeakWave = 0
							ScriptStorage.Stats.InfStallSeconds = 0
						end
					end
				elseif modeNow == "Raid" and raidEligible then
					ScriptStorage.Stats.HybridModePhase = "Raid"
					ScriptStorage.Stats.HybridPhaseRuns = 0
				else
					local stNext = pushTarget or snap.BestReplayStoryTarget
					if stNext then
						ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(stNext.Stage) .. ":" .. tostring(stNext.DiffId)
						ScriptStorage.Stats.ActiveStoryIsStarHunt = (stNext.IsEggFarm == true)
						ScriptStorage.Stats.ActiveStoryStarKey = tostring(stNext.Stage) .. ":" .. tostring(stNext.DiffId)
						ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(stNext.Stage), stNext.DiffName)
						SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", "0s Story transition")
						local okSt, resSt = InvokeGameAction("StoryAction", "start", stNext.Stage, stNext.DiffId)
						if okSt and type(resSt) == "table" and resSt.ok == true then
							pcall(function() win.Visible = false end)
							task.wait(0.1)
							return true
						end
					end
				end
			end
		elseif (not isDefeat) and winName == "RaidResult" and snap then
			if ScriptStorage.Stats.ActiveRaidBossKey == "krampus" then
				ScriptStorage.Stats.RaidMainRunCounter = 0
			else
				ScriptStorage.Stats.RaidMainRunCounter = (ScriptStorage.Stats.RaidMainRunCounter or 0) + 1
			end
			local targetRaidSec = math.max(90, tonumber(ScriptStorage.Stats.LastInfDuration) or 300)
			local raidTimeDone = (modeNow == "All") and ((ScriptStorage.Stats.RaidActiveSeconds or 0) >= targetRaidSec)
			if raidTimeDone then
				local hasStoryPhaseWork = (snap.NextStoryTarget ~= nil) or (storyReplayQuota > 0)
				ScriptStorage.Stats.HybridModePhase = hasStoryPhaseWork and "Story" or "Infinite"
				ScriptStorage.Stats.HybridPhaseRuns = 0
				ScriptStorage.Stats.RaidActiveSeconds = 0
				if not hasStoryPhaseWork then
					ScriptStorage.Stats.InfActiveSeconds = 0
					ScriptStorage.Stats.InfPeakWave = 0
					ScriptStorage.Stats.InfStallSeconds = 0
				end
				DebugLog("CYCLE", string.format("Raid phase reached target (%ds) -> Switching to %s", targetRaidSec, ScriptStorage.Stats.HybridModePhase))
			elseif (not hasUrgentEvent) and (not needBetweenMatchTeamSwap) and raidEligible then
				local prefNow = tostring(Config.Combat.PreferredRaid or "Auto")
				local rp = snap.OptimalRaidPlan
				if prefNow == "Auto" then
					if snap.KrampusRaidPlan and (snap.KrampusRaidPlan.UrgentPixelmas or ((snap.MainRaidPlan ~= nil) and (not snap.MainRaidPlan.UrgentMedal) and (ScriptStorage.Stats.RaidMainRunCounter or 0) >= 4)) then
						rp = snap.KrampusRaidPlan
					else
						rp = snap.MainRaidPlan or snap.KrampusRaidPlan or snap.OptimalRaidPlan
					end
				end
				if rp then
					ScriptStorage.Stats.HybridModePhase = "Raid"
					ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey
					ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId
					local elMin = math.floor((ScriptStorage.Stats.RaidActiveSeconds or 0) / 60)
					local tgMin = math.max(1, math.floor((targetRaidSec + 30) / 60))
					local raidTag = (modeNow == "All") and string.format(" (%dm/%dm)", elMin, tgMin) or ""
					ScriptStorage.Stats.ActiveTaskLabel = string.format("%s • %s [%s]%s", (rp.BossKey == "krampus") and "Pixelmas Raid" or "Raid Boss", rp.BossName, rp.DiffName, raidTag)
					SetTask(ScriptStorage.Stats.ActiveTaskLabel, "RaidController", "0s Raid transition")
					InvokeGameAction("RaidAction", "back")
					if startSoloRaidQuick(rp.BossKey, rp.DiffId) then
						pcall(function() win.Visible = false end)
						task.wait(0.1)
						return true
					end
				end
			end
		end
		if isDefeat then
			if failKind == "story" then
				RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig)
			elseif failKind == "raid" then
				if winName == "RaidResult" then
					local fBk = ScriptStorage.Stats.ActiveRaidBossKey or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.BossKey)
					local fDf = ScriptStorage.Stats.ActiveRaidDiffId or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.DiffId)
					if fBk and fDf then
						RecordTargetPowerGate("raid:" .. tostring(fBk) .. ":" .. tostring(fDf), pd.Power, bossHpLeft, curSig)
					end
				elseif winName == "ElemResult" then
					RecordTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey, pd.Power, bossHpLeft, curSig)
				elseif winName == "RushResult" then
					RecordTargetPowerGate("rush:bijuu", pd.Power, bossHpLeft, curSig)
				end
			end
			SetTask("Defeated on " .. winName .. " -> PowerGate set & returning to Infinite", "Recovery", "Exiting " .. winName)
		else
			SetTask("Closing completed " .. winName .. " -> Returning to Infinite", "PopupCleaner", "Exiting " .. winName)
		end
		if remoteKey then
			InvokeGameAction(remoteKey, remoteArg)
		end
		pcall(function()
			win.Visible = false
		end)
		if winName == "SeasonResult" or winName == "SeasonArenaResult" or winName == "ArenaSeasonResult" then
			ScriptStorage.Stats.LastArenaActionClock = 0
			ScriptStorage.Stats.LastCombatActionClock = 0
		end
		task.wait(0.08)
		if IsGuiVisible(win) then
			local exitBtn = FindVisibleButtonByKeywords(win, { "infinite", "vô tận", "leave", "back" })
			local closeBtn = win:FindFirstChild("Close", true)
			if exitBtn then
				TriggerGuiButton(exitBtn)
				task.wait(0.15)
			elseif IsGuiVisible(closeBtn) then
				TriggerGuiButton(closeBtn)
				task.wait(0.15)
			end
			if IsGuiVisible(win) then
				pcall(function()
					win.Visible = false
				end)
			end
		end
		if needBetweenMatchTeamSwap and snap and #snap.BestTeam4 > 0 then
			task.wait(0.15)
			SetTask(string.format("Swapping in Stronger %d-Hero Squad between matches...", #snap.BestTeam4), "TeamBuilder", "Calling Remotes.SetTeam() after stage clear")
			InvokeGameAction("SetTeam", snap.BestTeam4)
			task.wait(0.12)
			return true
		end
		return true
	end

	if handleResultWindow("StoryResult", "StoryAction", "leave", "story") then
		return true
	end
	if handleResultWindow("RushResult", "RushAction", "leave", "raid") then
		return true
	end
	if handleResultWindow("ElemResult", "ElemRushAction", "leave", "raid") then
		return true
	end
	if handleResultWindow("RaidResult", "RaidAction", "back", "raid") then
		return true
	end
	if handleResultWindow("GuildBossResult", "Guild", "bossquit", nil) then
		return true
	end
	if handleResultWindow("DungeonResult", "DungeonAction", "leave", "raid") then
		return true
	end
	if handleResultWindow("ArenaResult", "ArenaAction", "leave", nil) then
		return true
	end
	if handleResultWindow("SeasonResult", "ArenaSeason", "leave", nil) or handleResultWindow("SeasonArenaResult", "ArenaSeason", "leave", nil) or handleResultWindow("ArenaSeasonResult", "ArenaSeason", "leave", nil) then
		return true
	end
	if rollBrawl then
		for _, desc in ipairs(rollBrawl:GetDescendants()) do
			if desc:IsA("GuiObject") and desc.Visible then
				local lowN = string.lower(desc.Name)
				if (lowN:find("arena", 1, true) or lowN:find("season", 1, true)) and lowN:find("result", 1, true) and IsGuiVisible(desc) then
					if handleResultWindow(desc.Name, "ArenaSeason", "leave", nil) then
						return true
					end
					break
				end
			end
		end
	end
	if handleResultWindow("DuelResult", nil, nil, nil) then
		return true
	end

	local infTipWin = findModal("InfiniteTip")
	local infTipVisible = IsGuiVisible(infTipWin)
	if infTipVisible and (os.clock() - ScriptStorage.Stats.LastInfiniteTipDismiss) >= 1.5 then
		ScriptStorage.Stats.LastInfiniteTipDismiss = os.clock()
		SetTask("Dismissing INFINITE MODE tip popup (GOT IT)...", "PopupCleaner", "Sending tipInf=true & closing InfiniteTip")
		InvokeGameAction("SettingEvent", "opt", { "tipInf", true })
		if infTipWin then
			local tipOk = infTipWin:FindFirstChild("TipOk", true) or FindVisibleButtonByKeywords(infTipWin, { "got it", "đã hiểu" })
			if IsGuiVisible(tipOk) then
				TriggerGuiButton(tipOk)
				task.wait(0.3)
			end
			local tipClose = infTipWin:FindFirstChild("Close", true)
			if IsGuiVisible(infTipWin) and IsGuiVisible(tipClose) then
				TriggerGuiButton(tipClose)
				task.wait(0.2)
			end
		end
		if IsGuiVisible(infTipWin) then
			pcall(function()
				infTipWin.Visible = false
			end)
		end
		InvokeGameAction("SettingEvent", "hold", false)
		return true
	end

	do
		local offlineWin = hud and hud:FindFirstChild("Offline")
		if IsGuiVisible(offlineWin) and (os.clock() - ScriptStorage.Stats.LastOfflineDismiss) >= 1.5 then
			ScriptStorage.Stats.LastOfflineDismiss = os.clock()
			SetTask("Collecting WELCOME BACK! Offline Idle Rewards (COLLECT)...", "ClaimManager", "Claiming Gems, Ore, Crest Tokens & Pet Eggs")
			local collectBtn = FindVisibleButtonByKeywords(offlineWin, { "collect", "nhận" }) or offlineWin:FindFirstChild("Button", true)
			if collectBtn then
				TriggerGuiButton(collectBtn)
				for _ = 1, 6 do
					if not IsGuiVisible(offlineWin) then
						break
					end
					task.wait(0.1)
				end
			end
			if IsGuiVisible(offlineWin) then
				InvokeGameAction("ClaimReward", "offline")
				task.wait(0.15)
				pcall(function()
					offlineWin:Destroy()
				end)
			end
			return true
		end
	end

	if hud and Config.Combat.AutoBattleAndSpecial then
		local infPausedLbl = hud:FindFirstChild("InfinitePaused")
		local pauseBtn = hud:FindFirstChild("PauseInfinite")
		if IsGuiVisible(infPausedLbl) then
			InvokeGameAction("SettingEvent", "hold", false)
			if IsGuiVisible(pauseBtn) then
				TriggerGuiButton(pauseBtn)
			end
		end
		local autoModeBtn = hud:FindFirstChild("AutoMode")
		if IsGuiVisible(autoModeBtn) and FindTextInGui(autoModeBtn, { "manual", "thủ công" }) then
			SetTask("Enabling AUTO combat & auto-ultimate mode...", "CombatHUD", "Switching MANUAL -> AUTO")
			InvokeGameAction("SettingEvent", "auto", true)
			TriggerGuiButton(autoModeBtn)
		end
	end

	if not Config.General.AutoClearTutorial then
		return false
	end

	local hasTapReveal, tapLabel = FindTextInGui(rollBrawl, { "tap to close", "tap for next", "nhấn để đóng", "nhấn để tiếp" })
	if hasTapReveal then
		SetTask("Advancing summon card reveal screen...", "TutorialController", "Closing gacha animation overlay")
		local closeBtn = FindVisibleButtonByKeywords(rollBrawl, { "tap to close", "close", "skip" })
		if closeBtn then
			TriggerGuiButton(closeBtn)
		elseif tapLabel then
			local cur = tapLabel.Parent
			local topOverlay = nil
			local firedTap = false
			while cur and cur ~= rollBrawl and cur ~= hud do
				if cur:IsA("GuiButton") and cur.Visible then
					firedTap = TriggerGuiButton(cur) or firedTap
				end
				if cur.Parent == rollBrawl or cur.Parent == hud then
					topOverlay = cur
				end
				cur = cur.Parent
			end
			if (not firedTap) and topOverlay and topOverlay:IsA("GuiObject") and topOverlay.Name ~= "HUD" and topOverlay.Name ~= "Stage" then
				pcall(function()
					topOverlay.Visible = false
				end)
			end
		end
		task.wait(0.35)
		return true
	end

	local skipTipsBtn = FindVisibleButtonByKeywords(rollBrawl, { "skip tips", "bỏ qua hướng dẫn" })
	if skipTipsBtn then
		pd.TutorialActive = true
		SetTask("Skipping Tutorial Tips (1/5..5/5) for +500 Free Gems!", "TutorialController", "Clicking SKIP TIPS & Tutorial('done')")
		TriggerGuiButton(skipTipsBtn)
		InvokeGameAction("Tutorial", "done")
		pd.TutorialCompleted = true
		task.wait(0.5)
		return true
	end

	local hasTipBox = FindTextInGui(rollBrawl, { "tip 1", "tip 2", "tip 3", "tip 4", "tip 5", "mẹo 1", "mẹo 2" })
	if hasTipBox then
		local nextTipBtn = FindVisibleButtonByKeywords(rollBrawl, { "next", "tiếp" })
		if nextTipBtn then
			SetTask("Advancing Tutorial Tip dialog...", "TutorialController", "Clicking NEXT on Tip box")
			TriggerGuiButton(nextTipBtn)
			task.wait(0.35)
			return true
		end
	end

	local letsGoBtn = FindVisibleButtonByKeywords(rollBrawl, { "let's go", "lets go", "start playing", "bắt đầu ngay", "bắt đầu chơi" })
	if letsGoBtn then
		pd.TutorialActive = true
		SetTask("Accepting Welcome tutorial modal (LET'S GO!)...", "TutorialController", "First-session account onboarding")
		TriggerGuiButton(letsGoBtn)
		task.wait(0.5)
		return true
	end

	local isBrandNewNoTeam = (not snap) and (pd.Level <= 1 and pd.Power <= 0 and #ScriptStorage.EquippedTeam == 0)
	local hasFirstHeroPrompt = (not snap or snap.Tut < 2) and FindTextInGui(rollBrawl, {
		"summon your first",
		"free x10 summon",
		"anh hùng đầu tiên",
		"nhấn vào nút triệu hồi",
	})

	if isBrandNewNoTeam or hasFirstHeroPrompt then
		pd.TutorialActive = true
		InvokeGameAction("Tutorial", "pull")
		local isSummonWindowOpen = FindTextInGui(rollBrawl, { "summon fighters", "featured mythic", "free x10", "triệu hồi anh hùng" })
		if isSummonWindowOpen then
			local freeX10Btn = FindVisibleButtonByKeywords(rollBrawl, { "free!", "free x10", "x10", "1,000" })
			if freeX10Btn then
				SetTask("Tutorial: Performing FREE First x10 Hero Summon!", "TutorialController", "Guaranteed Epic+ starter squad")
				TriggerGuiButton(freeX10Btn)
				ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 10
				task.wait(1.2)
				return true
			end
		end

		if hud then
			local summonHudBtn = hud:FindFirstChild("Summon") or hud:FindFirstChild("Roll")
			if summonHudBtn and summonHudBtn:IsA("GuiButton") and summonHudBtn.Visible then
				SetTask("Tutorial: Opening Summon menu to recruit first 4 heroes...", "TutorialController", "Unsticking first-time Summon prompt")
				TriggerGuiButton(summonHudBtn)
				task.wait(0.7)
				return true
			end
		end

		local anySummonBtn = FindVisibleButtonByKeywords(rollBrawl, { "summon", "triệu hồi" })
		if anySummonBtn then
			SetTask("Tutorial: Clicking Summon prompt button...", "TutorialController", "Opening starter banner")
			TriggerGuiButton(anySummonBtn)
			task.wait(0.7)
			return true
		end
	else
		pd.TutorialActive = false
	end

	return false
end

local LastWebhookSentClock = 0

local WEBHOOK_AVATAR_URL = "https://i.pinimg.com/736x/63/ad/05/63ad0508f678db63b54ba2b49e52699f.jpg"
local WEBHOOK_FOOTER_ICON = "https://i.pinimg.com/736x/63/ad/05/63ad0508f678db63b54ba2b49e52699f.jpg"

local function IsValidDiscordWebhook(url)
	if type(url) ~= "string" or #url == 0 then
		return false
	end
	return string.match(url, "^https://discord%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://discordapp%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://ptb%.discord%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://canary%.discord%.com/api/webhooks/") ~= nil
end

local function GetSharedWebhookUrl()
	if type(Config.Webhook) ~= "table" or not Config.Webhook.Enabled then
		return nil
	end
	local url = string.gsub(tostring(Config.Webhook.URL or ""), "^%s*(.-)%s*$", "%1")
	if not IsValidDiscordWebhook(url) then
		return nil
	end
	return url
end

local function BuildInventoryField()
	local inv = ScriptStorage.InventorySummary
	if type(inv) ~= "table" then
		return nil
	end
	local groups = {
		{ Key = "Heroes", Header = "⚔️ **HEROES (%s)**" },
		{ Key = "Pets", Header = "🐾 **PETS (%s)**" },
		{ Key = "Gear", Header = "🛡️ **GEAR (%s)**" },
	}
	local rarTags = { "DIV", "SEC", "LIM" }
	local linesOut = {}
	for _, spec in ipairs(groups) do
		local entries = inv[spec.Key]
		if type(entries) == "table" and #entries > 0 then
			local total = 0
			local buckets = { DIV = {}, SEC = {}, LIM = {} }
			for _, it in ipairs(entries) do
				if type(it) == "table" and it.Name then
					local cnt = math.max(1, math.floor(tonumber(it.Count) or 1))
					total = total + cnt
					local tag = string.upper(tostring(it.Rarity or "SEC"))
					if not buckets[tag] then
						tag = "SEC"
					end
					local label = (cnt > 1) and string.format("%s x%d", tostring(it.Name), cnt) or tostring(it.Name)
					table.insert(buckets[tag], label)
				end
			end
			if total > 0 then
				table.insert(linesOut, string.format(spec.Header, FormatNumber(total)))
				for _, tag in ipairs(rarTags) do
					if #buckets[tag] > 0 then
						table.insert(linesOut, string.format("[%s] %s", tag, table.concat(buckets[tag], ", ")))
					end
				end
			end
		end
	end
	if #linesOut == 0 then
		return nil
	end
	local val = table.concat(linesOut, "\n")
	if #val > 1020 then
		val = string.sub(val, 1, 1017) .. "..."
	end
	return { name = "🎒 Inventory", value = val, inline = false }
end

local function SendItemDropWebhook(dropRecord)
	if type(dropRecord) ~= "table" then
		return false
	end
	local url = GetSharedWebhookUrl()
	if not url then
		return false
	end
	local catRaw = string.upper(tostring(dropRecord.Category or "ITEM"))
	local typeUpper = (catRaw == "BAGHERO" and "HERO") or catRaw
	local rarUpper = string.upper(tostring(dropRecord.Rarity or "SECRET"))
	local itemName = tostring(dropRecord.Name or "Unknown")
	local desc = string.format(
		"👤 **Account:** ||%s||\n✨ **%s : %s • %s**",
		tostring(LocalPlayer.Name),
		typeUpper,
		rarUpper,
		itemName
	)
	local invField = BuildInventoryField()
	local embed = {
		color = 16753920,
		title = "📦 ITEM DROP",
		description = desc,
		thumbnail = { url = WEBHOOK_AVATAR_URL },
		footer = { text = "LENNOX HUB • THE BROS", icon_url = WEBHOOK_FOOTER_ICON },
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	}
	if invField then
		embed.fields = { invField }
	end
	local body = {
		username = "LENNOX Hub • Anime Pixel Legends",
		embeds = { embed },
	}
	local res, err = HttpRequest({
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(body),
	})
	if res and (tonumber(res.StatusCode) == 200 or tonumber(res.StatusCode) == 204) then
		DebugLog("WEBHOOK", string.format("Item drop webhook delivered (%s : %s • %s)", typeUpper, rarUpper, itemName))
		return true
	end
	DebugLogEvery("wh.drop.err", "WARN", "Item drop webhook failed: " .. tostring(err or (res and res.StatusCode) or "unknown"), 120)
	return false
end

local function SendStatusWebhook()
	local url = GetSharedWebhookUrl()
	if not url then
		return false
	end
	local pd = ScriptStorage.PlayerData
	local sessSec = TimeTracker:GetSessionSeconds()
	local gemDelta = math.max(0, tonumber(pd.SessionGemsEarned) or 0)
	local gemPerHour = (sessSec > 30) and math.floor((gemDelta / sessSec) * 3600) or 0
	local modeRaw = tostring(pd.ActiveInstance or "Infinite")
	local modeDisplay = (modeRaw == "WorldOrGuildBoss" and "WGBoss")
		or (modeRaw == "PvP" and "Arena")
		or modeRaw
	local desc = string.format(
		"👤 ||%s|| | ⭐ **Lv.%s** | ⚡ **%s Pow**",
		tostring(LocalPlayer.Name),
		FormatNumber(pd.Level),
		FormatNumber(pd.Power)
	)
	local fields = {
		{
			name = "📊 Status",
			value = string.format(
				"💎 Gems: **%s** (`%s/h`)\n🪨 Ore: **%s**\n💠 Crests: **%s**",
				FormatNumber(pd.Gems),
				FormatNumber(gemPerHour),
				FormatNumber(pd.Ore),
				FormatNumber(pd.CrestTokens)
			),
			inline = true,
		},
		{
			name = "\226\128\139",
			value = string.format(
				"🧭 Mode: **%s**\n🐉 Pet: **%s**\n🍖 Food: **%s**",
				modeDisplay,
				tostring(ScriptStorage.EquippedPet or "None"),
				tostring(pd.ActiveFood or "None")
			),
			inline = true,
		},
	}
	local invField = BuildInventoryField()
	if invField then
		table.insert(fields, invField)
	end
	local body = {
		username = "LENNOX Hub • Anime Pixel Legends",
		embeds = {
			{
				color = 7266914,
				title = "LENNOX HUB • Anime Pixel Legends",
				description = desc,
				thumbnail = { url = WEBHOOK_AVATAR_URL },
				fields = fields,
				footer = { text = "LENNOX HUB • THE BROS", icon_url = WEBHOOK_FOOTER_ICON },
				timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
			},
		},
	}
	local res, err = HttpRequest({
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(body),
	})
	if res and (tonumber(res.StatusCode) == 200 or tonumber(res.StatusCode) == 204) then
		LastWebhookSentClock = os.clock()
		DebugLog("WEBHOOK", "Status webhook delivered")
		return true
	end
	DebugLogEvery("wh.err", "WARN", "Status webhook failed: " .. tostring(err or (res and res.StatusCode) or "unknown"), 120)
	return false
end

local function SendDiscordWebhook(reasonTitle, highlightColor, extraDropRecord)
	if extraDropRecord then
		return SendItemDropWebhook(extraDropRecord)
	end
	return SendStatusWebhook()
end

local FOOD_NAME_TO_ID = {
	["cosmic parfait"] = "parfait",
	["parfait"] = "parfait",
	["taiyaki"] = "taiyaki",
	["dragon bun"] = "dragonbun",
	["dragonbun"] = "dragonbun",
	["deluxe sushi"] = "sushi",
	["sushi"] = "sushi",
	["fire curry"] = "firecurry",
	["firecurry"] = "firecurry",
	["celestial shaved ice"] = "shavedice",
	["shaved ice"] = "shavedice",
	["meat on bone"] = "meatbone",
	["meatbone"] = "meatbone",
	["ramen"] = "ramen",
	["dango"] = "dango",
	["onigiri"] = "onigiri",
}

local function SyncOptimalServerSettings(snap, now)
	if not snap then
		return
	end
	if Config.Combat.AutoBattleAndSpecial and not snap.Auto then
		InvokeGameAction("SettingEvent", "auto", true)
	end
	local realHas3x = (snap.RawPassOwn and snap.RawPassOwn.speed) == true
	local maxAllowedSpeed = realHas3x and 3 or 2
	if snap.Speed ~= maxAllowedSpeed then
		InvokeGameAction("SettingEvent", "speed", maxAllowedSpeed)
		DebugLogEvery("spd.sync", "SETTINGS", string.format("Synced server battle speed -> %dx (Client Overdrive: 50x)", maxAllowedSpeed), 30)
	end

	if (now - ScriptStorage.Stats.LastSettingsSync) < 30 then
		return
	end
	ScriptStorage.Stats.LastSettingsSync = now
	if typeof(setfpscap) == "function" and Config.FpsCap then
		pcall(setfpscap, Config.FpsCap)
	end

	if snap.Opts.cutin ~= false then
		InvokeGameAction("SettingEvent", "opt", { "cutin", false })
	end
	if Config.Combat.AutoFightSecretBoss then
		if snap.Opts.sbAuto ~= true then
			InvokeGameAction("SettingEvent", "opt", { "sbAuto", true })
		end
		if snap.Opts.sbIgnore == true then
			InvokeGameAction("SettingEvent", "opt", { "sbIgnore", false })
		end
	end
	if snap.Opts.tipInf ~= true then
		InvokeGameAction("SettingEvent", "opt", { "tipInf", true })
	end
	if Config.BoostFps then
		if snap.Opts.fx ~= 1 then
			InvokeGameAction("SettingEvent", "opt", { "fx", 1 })
		end
		if snap.Opts.flash ~= false then
			InvokeGameAction("SettingEvent", "opt", { "flash", false })
		end
		if snap.Opts.shake ~= false then
			InvokeGameAction("SettingEvent", "opt", { "shake", false })
		end
		if snap.Opts.nums ~= false then
			InvokeGameAction("SettingEvent", "opt", { "nums", false })
		end
	end
	if snap.Opts.rushAuto ~= false then
		InvokeGameAction("SettingEvent", "opt", { "rushAuto", false })
	end
	if ScriptStorage.PlayerData.Power >= 87500 then
		ClearTargetPowerGate("rush:bijuu")
	end
	local rushGatedSync = IsTargetPowerGated("rush:bijuu", ScriptStorage.PlayerData.Power, snap.TeamSig)
	local urgentBossPending = (Config.Combat.PrioritizeWorldBoss and snap.WorldBossUp and not ScriptStorage.Stats.WorldBossDead)
		or ScriptStorage.Stats.GuildBossReady
		or (snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight == true)
		or ((not rushGatedSync) and Config.Combat.PrioritizeTailedBeastRush and (snap.RushRestLeft or 0) <= 0 and ScriptStorage.PlayerData.Power >= Config.Combat.MinPowerForBeastRush)
		or (Config.Combat.AutoElementalRush and snap.ElemRushTarget ~= nil)
	local wantRaidAuto = (Config.Combat.Mode == "Raid") and (not urgentBossPending)
	if snap.RaidAuto ~= wantRaidAuto then
		InvokeGameAction("SettingEvent", "raidAuto", wantRaidAuto)
	end
	local wantStoryAuto = false
	if (snap.StoryAuto == true or snap.StoryAuto == "repeat") ~= wantStoryAuto then
		InvokeGameAction("SettingEvent", "storyAuto", wantStoryAuto)
	end
	if snap.PassOwn.autoskip or Config.General.UnlockAllGamepasses then
		if snap.Opts.skipSummon ~= true then
			InvokeGameAction("SettingEvent", "opt", { "skipSummon", true })
		end
		if snap.Opts.hideSummon ~= true then
			InvokeGameAction("SettingEvent", "opt", { "hideSummon", true })
		end
	end
	if Config.SummonAndRoll.AutoRollCrests and type(snap.DesiredCrestSkip) == "table" then
		for rIdx = 1, 3 do
			local wantSkip = (snap.DesiredCrestSkip[rIdx] == true)
			if (snap.CrestSkip[rIdx] == true) ~= wantSkip then
				InvokeGameAction("SettingEvent", "crestSkip", { rIdx, wantSkip })
			end
		end
	end
end

local function ProcessClaimsAndCodes(snap, now)
	local pd = ScriptStorage.PlayerData

	for _, codeInfo in ipairs(META_DB.LevelGatedCodes) do
		local codeUp = string.upper(codeInfo.Code)
		if pd.Level >= codeInfo.MinLevel and not ScriptStorage.RedeemedCodes[codeUp] and not (snap and snap.Codes[codeUp]) then
			SetTask(
				string.format("Redeeming Lv.%d Code: %s (%s)", codeInfo.MinLevel, codeInfo.Code, codeInfo.Summary),
				"CodeRedeemer",
				"Unlocking milestone CCU Gems & Crest Tokens"
			)
			InvokeGameAction("RedeemCode", codeInfo.Code)
			ScriptStorage.RedeemedCodes[codeUp] = true
			task.wait(0.35)
		end
	end

	if not snap then
		return
	end

	if snap.HasOffline then
		SetTask("Collecting Offline Idle Rewards (Gems / Ore / Crests / Eggs)...", "ClaimManager", "Calling Remotes.Claim('offline')")
		InvokeGameAction("ClaimReward", "offline")
		task.wait(0.25)
		pcall(function()
			local pgui = LocalPlayer:FindFirstChild("PlayerGui")
			local rb = pgui and pgui:FindFirstChild("RollBrawl")
			local hud = rb and rb:FindFirstChild("HUD")
			local offlineWin = hud and hud:FindFirstChild("Offline")
			if IsGuiVisible(offlineWin) then
				offlineWin:Destroy()
			end
		end)
	end

	if snap.WbBags > 0 and not snap.KeepWbBag then
		SetTask(string.format("Opening %d World Boss Loot Bag(s)...", snap.WbBags), "LootOpener", "Calling WorldBoss('openbag')")
		InvokeGameAction("WorldBossAction", "openbag")
		task.wait(0.25)
	end
	if snap.LootBags > 0 and not snap.KeepLootBag then
		SetTask(string.format("Opening %d Guild Loot Bag(s)...", snap.LootBags), "LootOpener", "Calling Guild('openbag')")
		InvokeGameAction("Guild", "openbag")
		task.wait(0.25)
	end

	local dailyVipReady = (snap.DailyVipXpReady == true) and (ScriptStorage.Stats.LastDailyVipXpDay ~= snap.CurUtcDay)
	local hasPendingReward = snap.DailyReady
		or dailyVipReady
		or snap.HasClaimableQuests
		or snap.HasClaimableAchievements
		or snap.HasClaimableMilestones
		or snap.QuestBonusReady
		or (#snap.ClaimableMilestones > 0)
		or (snap.ClaimableItemIndexes and #snap.ClaimableItemIndexes > 0)
		or (snap.MailClaimIds and #snap.MailClaimIds > 0)
		or (snap.GroupReady and (now - ScriptStorage.Stats.LastGroupClaimAttempt) >= 1800)
	local claimGap = hasPendingReward and 2.5 or 15.0
	if (now - ScriptStorage.Stats.LastDailyClaim) >= claimGap then
		ScriptStorage.Stats.LastDailyClaim = now
		if snap.DailyReady then
			SetTask("Claiming Daily Login Streak Reward...", "ClaimManager", "Calling Remotes.Claim('daily')")
			InvokeGameAction("ClaimReward", "daily")
			task.wait(0.15)
		end
		if dailyVipReady then
			ScriptStorage.Stats.LastDailyVipXpDay = snap.CurUtcDay
			SetTask("Claiming Daily VIP Crown XP...", "ClaimManager", "Calling Remotes.ClaimDailyVipXP()")
			InvokeGameAction("ClaimDailyVipXP")
			task.wait(0.15)
		end
		if snap.GroupReady and (now - ScriptStorage.Stats.LastGroupClaimAttempt) >= 1800 then
			ScriptStorage.Stats.LastGroupClaimAttempt = now
			InvokeGameAction("ClaimReward", "group")
			task.wait(0.15)
		end
		if snap.HasClaimableQuests or snap.HasClaimableAchievements or snap.HasClaimableMilestones then
			SetTask("Claiming Completed Quests & Achievements...", "ClaimManager", "Calling Remotes.Claim('all')")
			InvokeGameAction("ClaimReward", "all")
			task.wait(0.15)
		end
		if snap.QuestBonusReady then
			InvokeGameAction("ClaimReward", "bonus")
			task.wait(0.15)
		end
		if #snap.ClaimableMilestones > 0 then
			for i = 1, math.min(15, #snap.ClaimableMilestones) do
				InvokeGameAction("ClaimReward", "milestone", snap.ClaimableMilestones[i])
				task.wait(0.1)
			end
		end
		if snap.ClaimableItemIndexes and #snap.ClaimableItemIndexes > 0 then
			SetTask("Claiming Pet / Charm / Gear Index Rewards...", "ClaimManager", "Calling Remotes.Claim('index')")
			ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
			for i = 1, math.min(15, #snap.ClaimableItemIndexes) do
				InvokeGameAction("ClaimReward", "index", snap.ClaimableItemIndexes[i])
				task.wait(0.12)
			end
		end
		if snap.MailClaimIds and #snap.MailClaimIds > 0 then
			for i = 1, math.min(8, #snap.MailClaimIds) do
				InvokeGameAction("AuctionAction", "claim", snap.MailClaimIds[i])
				task.wait(0.12)
			end
		end
	end
end

local function ProcessGuildAndTavern(snap, now)
	if not snap then
		return
	end
	if snap.TokenShopBuys and #snap.TokenShopBuys > 0 and (now - (ScriptStorage.Stats.LastTokenShopBuy or -9999)) >= 3.0 then
		ScriptStorage.Stats.LastTokenShopBuy = now
		for i = 1, math.min(5, #snap.TokenShopBuys) do
			local b = snap.TokenShopBuys[i]
			SetTask(string.format("Buying %s from %s Shop (%d Tokens)", b.Name, string.upper(b.Shop), b.Price), "TokenShop", "Calling TokenShop('buy')")
			ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
			InvokeGameAction("TokenShopAction", "buy", b.Shop, b.Id, b.PickKey, b.Price)
			task.wait(0.2)
		end
	end
	if (now - ScriptStorage.Stats.LastGuildTavernCheck) < 60 then
		return
	end
	ScriptStorage.Stats.LastGuildTavernCheck = now

	if #snap.GuildId == 0 then
		ScriptStorage.Stats.GuildBossReady = false
		ScriptStorage.Stats.GuildBossTriesLeft = 0
		local joinedId = nil
		local pendingAsk = tostring(snap.GuildAsk or "")
		local okV0, gView0 = InvokeGameAction("Guild", "view")
		if okV0 and type(gView0) == "table" then
			if type(gView0.guild) == "table" and gView0.guild.id then
				joinedId = tostring(gView0.guild.id)
			elseif type(gView0.invites) == "table" and #gView0.invites > 0 then
				for _, inv in ipairs(gView0.invites) do
					if type(inv) == "table" and inv.id then
						local okJ, resJ = InvokeGameAction("Guild", "join", inv.id)
						if okJ and type(resJ) == "table" and resJ.ok == true then
							joinedId = tostring(inv.id)
							break
						end
					end
				end
			end
			if #pendingAsk == 0 and type(gView0.ask) == "string" then
				pendingAsk = gView0.ask
			end
		end
		if not joinedId then
			local okB, bRes = InvokeGameAction("Guild", "browse")
			local browseList = (okB and type(bRes) == "table" and bRes.ok == true and type(bRes.list) == "table") and bRes.list or {}
			local myPwr = ScriptStorage.PlayerData.Power or 0
			local targetList = (type(Config.Guild) == "table" and type(Config.Guild.TargetGuilds) == "table") and Config.Guild.TargetGuilds or {}
			local sentTargetRequest = false

			if #targetList > 0 then
				local function findInList(list, wantLow)
					for _, g in ipairs(list) do
						if type(g) == "table" and g.id then
							local gNameLow = string.lower((string.gsub(tostring(g.name or ""), "^%s*(.-)%s*$", "%1")))
							local gIdLow = string.lower(tostring(g.id))
							if gNameLow == wantLow or gIdLow == wantLow then
								return g
							end
						end
					end
					return nil
				end
				for _, wantRaw in ipairs(targetList) do
					local wantTrim = (string.gsub(tostring(wantRaw or ""), "^%s*(.-)%s*$", "%1"))
					local wantLow = string.lower(wantTrim)
					if #wantLow > 0 then
						local matched = findInList(browseList, wantLow)
						if not matched then
							local okS, sRes = InvokeGameAction("Guild", "browse", wantTrim)
							if okS and type(sRes) == "table" and sRes.ok == true and type(sRes.list) == "table" then
								matched = findInList(sRes.list, wantLow)
							end
						end
						if matched then
							local gCnt, gCap = tonumber(matched.count) or 0, tonumber(matched.cap) or 51
							local gMinPwr = tonumber(matched.minPower) or 0
							if gCnt < gCap and myPwr >= gMinPwr then
								if matched.mode == "open" then
									SetTask("Joining Target Guild: " .. tostring(matched.name or matched.id), "GuildController", "Calling Guild('join')")
									local okJ, resJ = InvokeGameAction("Guild", "join", matched.id)
									if okJ and type(resJ) == "table" and resJ.ok == true then
										joinedId = tostring(matched.id)
										break
									end
								elseif matched.mode == "request" then
									if #pendingAsk == 0 then
										InvokeGameAction("Guild", "request", matched.id)
										pendingAsk = tostring(matched.id)
									end
									sentTargetRequest = true
									break
								end
							else
								DebugLogEvery("guild.full." .. wantLow, "GUILD", string.format("Target Guild %s full/locked (%d/%d, MinPwr %d) -> trying next", wantTrim, gCnt, gCap, gMinPwr), 120)
							end
						end
						task.wait(0.12)
					end
				end
			end

			if (not joinedId) and (not sentTargetRequest) and #browseList > 0 then
				local openList, bestReq = {}, nil
				for _, g in ipairs(browseList) do
					if type(g) == "table" and g.id and (tonumber(g.count) or 0) < (tonumber(g.cap) or 51) and myPwr >= (tonumber(g.minPower) or 0) then
						if g.mode == "open" then
							table.insert(openList, g)
						elseif g.mode == "request" and ((not bestReq) or (tonumber(g.level) or 1) > (tonumber(bestReq.level) or 1)) then
							bestReq = g
						end
					end
				end
				table.sort(openList, function(a, b)
					local la, lb = tonumber(a.level) or 1, tonumber(b.level) or 1
					if la ~= lb then return la > lb end
					return (tonumber(a.count) or 0) > (tonumber(b.count) or 0)
				end)
				for idx = 1, math.min(3, #openList) do
					local cand = openList[idx]
					SetTask("Auto-Joining Open Guild: " .. tostring(cand.name or cand.id), "GuildController", "Calling Guild('join')")
					local okJ, resJ = InvokeGameAction("Guild", "join", cand.id)
					if okJ and type(resJ) == "table" and resJ.ok == true then
						joinedId = tostring(cand.id)
						break
					end
					task.wait(0.12)
				end
				if (not joinedId) and bestReq and #pendingAsk == 0 then
					InvokeGameAction("Guild", "request", bestReq.id)
				end
			end
		end
		if joinedId then
			snap.GuildId = joinedId
			task.wait(0.15)
		end
	end

	local shouldStartGuildBoss = false
	if #snap.GuildId > 0 then
		local okV, gView = InvokeGameAction("Guild", "view")
		if okV and type(gView) == "table" then
			local didGuildStateMutate = false
			if gView.checked ~= true then
				InvokeGameAction("Guild", "checkin")
				didGuildStateMutate = true
				task.wait(0.12)
			end
			local gData = (type(gView.guild) == "table" and gView.guild) or gView
			if tonumber(gData.level) and tonumber(gData.level) > 0 then
				ScriptStorage.Stats.GuildLevel = math.floor(tonumber(gData.level))
			end
			if type(gData.seasonLocks) == "table" then
				ScriptStorage.Stats.GuildSeasonLocks = gData.seasonLocks
			end
			if gData.canSkill == true and (tonumber(gData.skillPoints) or 0) > 0 then
				local spLeft = math.floor(tonumber(gData.skillPoints) or 0)
				local curSkills = {}
				if type(gData.skills) == "table" then
					for skK, skV in pairs(gData.skills) do
						curSkills[skK] = math.floor(tonumber(skV) or 0)
					end
				end
				local GUILD_SKILL_ORDER = {
					"gemrush", "learner", "orefinder", "stonefinder",
					"tough", "strong", "front", "back", "bighits",
					"breaker", "faststart", "meteor", "moretime", "morefights",
					"arena",
				}
				for _, skId in ipairs(GUILD_SKILL_ORDER) do
					if spLeft <= 0 then break end
					while spLeft > 0 and (curSkills[skId] or 0) < 5 do
						local okSk, resSk = InvokeGameAction("Guild", "skill", skId)
						if okSk and type(resSk) == "table" and resSk.ok == true then
							curSkills[skId] = (curSkills[skId] or 0) + 1
							spLeft = spLeft - 1
							task.wait(0.15)
						else
							break
						end
					end
				end
			end
			if type(gData.chest) == "table" and gData.chest.claim == true then
				InvokeGameAction("Guild", "claim")
				task.wait(0.12)
			end
			if type(gData.home) == "table" and type(gData.home.log) == "table" then
				local thankedMap = (type(gData.home.thanked) == "table" and gData.home.thanked) or {}
				local myUid = LocalPlayer and LocalPlayer.UserId or 0
				local thankCount = 0
				for logIdx, row in ipairs(gData.home.log) do
					if thankCount >= 5 then break end
					if type(row) == "table" then
						local fromUid = tonumber(row.u) or 0
						if fromUid > 0 and fromUid ~= myUid and not thankedMap[logIdx] and not thankedMap[tostring(logIdx)] then
							InvokeGameAction("Guild", "thank", logIdx)
							thankCount = thankCount + 1
							task.wait(0.1)
						end
					end
				end
			end
			local qList = (type(gData.quests) == "table" and type(gData.quests.list) == "table") and gData.quests.list or (type(gData.quests) == "table" and gData.quests or nil)
			if type(qList) == "table" then
				for _, q in ipairs(qList) do
					if type(q) == "table" and q.id then
						local canClaimQ = (((tonumber(q.have) or 0) >= (tonumber(q.goal) or 1)) and (not q.got)) or (q.ready and not q.claimed)
						if canClaimQ then
							InvokeGameAction("Guild", "quest", q.id)
							task.wait(0.1)
						end
					end
				end
			end
			if type(gData.milestones) == "table" then
				for _, m in ipairs(gData.milestones) do
					if type(m) == "table" and m.id then
						local canClaimM = (((tonumber(m.have) or 0) >= (tonumber(m.goal) or 1)) and (not m.got)) or (m.ready and not m.claimed)
						if canClaimM then
							InvokeGameAction("Guild", "milestone", m.id)
							task.wait(0.1)
						end
					end
				end
			end
			local function claimPassDailies(passObj)
				local claimedAny = false
				if type(passObj) == "table" and passObj.paused ~= true and type(passObj.daily) == "table" then
					for _, dq in ipairs(passObj.daily) do
						if type(dq) == "table" and dq.id and (not dq.got) and (tonumber(dq.have) or 0) >= (tonumber(dq.goal) or 1) then
							InvokeGameAction("Guild", "pass", "daily", dq.id)
							claimedAny = true
							task.wait(0.1)
						end
					end
				end
				return claimedAny
			end
			if claimPassDailies(gData.pass) then
				didGuildStateMutate = true
			end
			if didGuildStateMutate then
				local okV2, gView2 = InvokeGameAction("Guild", "view")
				if okV2 and type(gView2) == "table" then
					gData = (type(gView2.guild) == "table" and gView2.guild) or gView2
					if claimPassDailies(gData.pass) then
						local okV3, gView3 = InvokeGameAction("Guild", "view")
						if okV3 and type(gView3) == "table" then
							gData = (type(gView3.guild) == "table" and gView3.guild) or gView3
						end
					end
				end
			end
			if type(gData.pass) == "table" and gData.pass.paused ~= true then
				local pObj = gData.pass
				local pTier = math.floor(tonumber(pObj.tier) or 0)
				local pFr = tonumber(pObj.fr) or 0
				local pPr = tonumber(pObj.pr) or 0
				local pPaid = (pObj.paid == true and pObj.paidOn ~= false)
				local hasPassReady = false
				for t = 1, math.min(30, pTier) do
					local bitDiv = 2 ^ (t - 1)
					if (math.floor(pFr / bitDiv) % 2 == 0) or (pPaid and math.floor(pPr / bitDiv) % 2 == 0) then
						hasPassReady = true
						break
					end
				end
				if hasPassReady then
					ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
					InvokeGameAction("Guild", "pass", "claim", 0, false)
					task.wait(0.15)
				end
				if (tonumber(pObj.after) or 0) > 0 then
					InvokeGameAction("Guild", "pass", "after", nil, nil)
					task.wait(0.12)
				end
			end
			if type(gData.boss) == "table" then
				if gData.boss.claim == true then
					InvokeGameAction("Guild", "bossclaim")
					task.wait(0.12)
				end
				if type(gData.boss.battle) == "table" then
					local bt = gData.boss.battle
					if type(bt.yesterday) == "table" then
						InvokeGameAction("Guild", "battle", "day", nil)
						task.wait(0.15)
					end
					if type(bt.week) == "table" and bt.week.state == "pay" then
						ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
						InvokeGameAction("Guild", "battle", "week", nil)
						task.wait(0.15)
					end
				end
				local triesLeft = tonumber(gData.boss.tries) or 0
				local canFightGb = (gData.boss.dead ~= true and (not gData.boss.blocked) and triesLeft > 0)
				ScriptStorage.Stats.GuildBossReady = canFightGb
				ScriptStorage.Stats.GuildBossTriesLeft = canFightGb and triesLeft or 0
				if canFightGb and ScriptStorage.PlayerData.ActiveInstance == "Infinite" then
					shouldStartGuildBoss = true
				end
			else
				ScriptStorage.Stats.GuildBossReady = false
				ScriptStorage.Stats.GuildBossTriesLeft = 0
			end
		end
	else
		ScriptStorage.Stats.GuildBossReady = false
		ScriptStorage.Stats.GuildBossTriesLeft = 0
	end

	do
		if #snap.TavernCollectSlots > 0 then
			for _, slotIdx in ipairs(snap.TavernCollectSlots) do
				SetTask("Collecting completed Tavern Quest Board slot " .. tostring(slotIdx), "TavernBoard", "Calling Tavern('collect')")
				InvokeGameAction("TavernAction", "collect", slotIdx)
				task.wait(0.25)
			end
			ScriptStorage.Stats.LastGuildTavernCheck = now - 55
		end
		if snap.TavernFreeRerollReady then
			SetTask("Claiming Weekly Free New Quest Board (0 Gems)...", "TavernBoard", "Calling Tavern('reroll')")
			local okRr, resRr = InvokeGameAction("TavernAction", "reroll")
			if okRr and type(resRr) == "table" and resRr.ok == true then
				ScriptStorage.Stats.LastGuildTavernCheck = now - 55
			end
			task.wait(0.25)
		elseif snap.TavernSendPlan then
			local plan = snap.TavernSendPlan
			SetTask(string.format("Sending %d spare heroes on Tavern Quest #%d: %s (%d%% Loot)", #plan.Party, plan.Idx, tostring(plan.Name or ""), tonumber(plan.MultPct) or 100), "TavernBoard", "Calling Tavern('send')")
			local okSd, resSd = InvokeGameAction("TavernAction", "send", plan.Idx, plan.Party)
			if okSd and type(resSd) == "table" and resSd.ok == true and plan.MoreFreeSlots then
				ScriptStorage.Stats.LastGuildTavernCheck = now - 55
			end
			task.wait(0.25)
		end
	end
end

local function MatchesBannerFilter(filterList, candidateNames)
	if type(filterList) ~= "table" or #filterList == 0 then
		return true
	end
	if type(candidateNames) ~= "table" then
		return false
	end
	for _, want in ipairs(filterList) do
		local w = string.lower((string.gsub(tostring(want or ""), "^%s*(.-)%s*$", "%1")))
		if #w > 0 then
			for _, cand in ipairs(candidateNames) do
				local c = string.lower(tostring(cand or ""))
				if c == w or string.find(c, w, 1, true) or string.find(w, c, 1, true) then
					return true
				end
			end
		end
	end
	return false
end

local function ResolveSummonPull(costTable, spendable)
	if type(costTable) ~= "table" then
		return nil, 0, 0
	end
	local reqLuck = string.lower(tostring(Config.SummonAndRoll.SummonLuck or Config.SummonAndRoll.SummonTier or "normal"))
	local rawAmt = Config.SummonAndRoll.SummonAmount
	local amtList = {}
	if type(rawAmt) == "string" and string.lower(rawAmt) == "max" then
		amtList = { 50, 10, 1 }
	else
		local nAmt = tonumber(rawAmt) or 50
		if nAmt >= 50 then
			amtList = { 50 }
		elseif nAmt >= 10 then
			amtList = { 10 }
		else
			amtList = { 1 }
		end
	end

	local tierOrder = (reqLuck == "auto") and { "diamond", "gold", "normal" }
		or ((reqLuck == "gold" or reqLuck == "diamond") and { reqLuck } or { "normal" })

	for _, tId in ipairs(tierOrder) do
		local tCosts = costTable[tId]
		if type(tCosts) == "table" then
			for _, cnt in ipairs(amtList) do
				local c = tonumber(tCosts[cnt])
				if c and c > 0 and spendable >= c then
					return tId, cnt, c
				end
			end
		end
	end
	return nil, 0, 0
end

local function ProcessSummons(snap, now)
	local summonGap = (ScriptStorage.Stats.LastSummonPullCount == 50) and 2.1 or 1.1
	if not snap or (now - ScriptStorage.Stats.LastSummonClock) < summonGap then
		return
	end
	ScriptStorage.Stats.LastSummonClock = now
	ScriptStorage.Stats.LastSummonPullCount = 10

	if snap.HasUnseenSecretNews and type(snap.SecretNewsKeys) == "table" then
		for _, secKey in ipairs(snap.SecretNewsKeys) do
			ScriptStorage.Stats.ToldSecrets[secKey] = true
			InvokeGameAction("SecretTold", secKey)
		end
	end

	local stdFeatKey = (snap.StandardFeatured and #tostring(snap.StandardFeatured.Key or "") > 0 and snap.StandardFeatured.Key)
		or tostring(ReplicatedStorage:GetAttribute("FeaturedMythic") or "")

	if Config.SummonAndRoll.AutoClaimDailyFreeX10 and snap.FreePullLeft <= 0 then
		SetTask("Claiming Free Daily x10 Standard Summon!", "SummonController", "Calling Remotes.Roll(10, nil, 'free', featuredKey)")
		local ok, res = InvokeGameAction("SummonHero", 10, nil, "free", stdFeatKey, nil)
		if ok and (type(res) ~= "table" or res.ok ~= false) then
			ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 10
		end
		task.wait(0.4)
		return
	end

	if snap.CraftableMythicKey and not snap.KeepMythicToken then
		SetTask("Crafting unowned Mythic Hero (" .. tostring(snap.CraftableMythicKey) .. ") with Mythic Tokens!", "SummonController", "Calling Gear('mythic')")
		InvokeGameAction("GearAction", "mythic", snap.CraftableMythicKey)
		task.wait(0.4)
		return
	end

	if snap.InFoundationSummon then
		local stdCosts = snap.StandardFeatured and snap.StandardFeatured.Costs and snap.StandardFeatured.Costs.normal
		local cost50 = (type(stdCosts) == "table" and tonumber(stdCosts[50])) or 5000
		if snap.Gems < cost50 then
			ScriptStorage.Stats.SummonStatusHint = string.format("Foundation x50: %s / %s Gems", FormatNumber(snap.Gems), FormatNumber(cost50))
			return
		end
		ScriptStorage.Stats.SummonStatusHint = "Foundation x50 (Need >=1 Mythic)"
		SetTask(
			string.format("Foundation Bootstrap: Summoning x50 [NORMAL | Standard: %s]", tostring(snap.StandardFeatured and snap.StandardFeatured.DisplayName or "Standard")),
			"SummonController",
			string.format("Recruiting >=1 Mythic + Legendary Meta • Balance: %s Gems", FormatNumber(snap.Gems))
		)
		local okF, resF = InvokeGameAction("SummonHero", 50, nil, nil, stdFeatKey, "normal")
		if okF and (type(resF) ~= "table" or resF.ok ~= false) then
			ScriptStorage.Stats.LastSummonPullCount = 50
			ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 50
		elseif type(resF) == "table" and resF.msg then
			DebugLogEvery("roll.f50", "WARN", "Foundation x50 refused: " .. tostring(resF.msg), 10)
		end
		return
	end

	local exchangeReserve = math.max(0, tonumber(snap.ExchangeGemReserve) or 0)
	local gemFloor = math.max(math.max(0, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0), exchangeReserve)
	local spendable = snap.Gems - gemFloor

	local rawSummonMode = Config.SummonAndRoll.Mode or Config.SummonAndRoll.SummonMode or "Summon"
	local sMode = string.lower(tostring(rawSummonMode))
	local isGemsOnlyMode = (sMode == "gems" or sMode == "farmgems" or sMode == "farmgemsonly" or not Config.SummonAndRoll.AutoSummonHeroes)
	if spendable < 100 then
		if exchangeReserve > 0 then
			local goalTag = (#tostring(snap.ExchangeGoalLabel or "") > 0) and tostring(snap.ExchangeGoalLabel) or "Exchange"
			ScriptStorage.Stats.SummonStatusHint = string.format("Saving %s/%s (%s)", FormatNumber(snap.Gems), FormatNumber(gemFloor), goalTag)
		elseif isGemsOnlyMode then
			ScriptStorage.Stats.SummonStatusHint = "Mode: Gems Only (Saving)"
		else
			ScriptStorage.Stats.SummonStatusHint = ""
		end
		return
	end

	if isGemsOnlyMode then
		local needFinalSquadPull = (snap.InFoundationFinalSummon == true)
		local needSecondMythicSurplus = snap.InFoundationWork and (snap.FoundationMythicCount or 0) < 2
		if (needFinalSquadPull or needSecondMythicSurplus) and spendable >= 5000 then
			ScriptStorage.Stats.SummonStatusHint = needFinalSquadPull and "Foundation Stage 2: Building Full Mythic+" or "Surplus x50 (Building 2nd Mythic)"
			SetTask(
				string.format("%s x50 [Standard: %s]", needFinalSquadPull and "Foundation Final Squad" or "Surplus Foundation Summon", tostring(snap.StandardFeatured and snap.StandardFeatured.DisplayName or "Standard")),
				"SummonController",
				string.format("Spendable: %s Gems (Reserve: %s)", FormatNumber(spendable), FormatNumber(gemFloor))
			)
			local okS, resS = InvokeGameAction("SummonHero", 50, nil, nil, stdFeatKey, "normal")
			if okS and (type(resS) ~= "table" or resS.ok ~= false) then
				ScriptStorage.Stats.LastSummonPullCount = 50
				ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 50
			end
			return
		end
		ScriptStorage.Stats.SummonStatusHint = (exchangeReserve > 0)
			and string.format("Ready for %s (%s Gems)", tostring(snap.ExchangeGoalLabel or "Exchange"), FormatNumber(snap.Gems))
			or (needFinalSquadPull and string.format("Final Squad x50: %s / 5,000 Gems", FormatNumber(spendable)) or "Mode: Gems Only (Saving)")
		return
	end
	if Config.SummonAndRoll.StopSummonIfOwnDivine and snap.OwnsDivine then
		ScriptStorage.Stats.SummonStatusHint = "Stopped: Owns Divine"
		return
	end

	local bannerType = string.lower(tostring(Config.SummonAndRoll.SummonBannerType or "standard"))
	local targetBannerId = nil
	local targetBannerLabel = nil
	local targetCostTable = nil

	local function tryPickLimited()
		if type(snap.LiveLimitedBanners) ~= "table" then
			return false
		end
		for _, bn in ipairs(snap.LiveLimitedBanners) do
			if MatchesBannerFilter(Config.SummonAndRoll.TargetLimitedBanners, bn.MatchNames) then
				targetBannerId = bn.Id
				targetBannerLabel = "Limited: " .. bn.Name
				targetCostTable = bn.Costs
				return true
			end
		end
		return false
	end

	local function tryPickStandard()
		local sf = snap.StandardFeatured
		if type(sf) ~= "table" then
			return false
		end
		if MatchesBannerFilter(Config.SummonAndRoll.TargetStandardBanners, sf.MatchNames) then
			targetBannerId = nil
			targetBannerLabel = "Standard: " .. tostring(sf.DisplayName)
			targetCostTable = sf.Costs
			return true
		end
		return false
	end

	local matched = false
	if bannerType == "limited" then
		matched = tryPickLimited()
	elseif bannerType == "both" then
		matched = tryPickLimited() or tryPickStandard()
	else
		matched = tryPickStandard()
	end

	if not matched then
		local curName = (bannerType == "limited")
			and ((snap.LiveLimitedBanners[1] and snap.LiveLimitedBanners[1].Name) or "None")
			or tostring(snap.StandardFeatured and snap.StandardFeatured.DisplayName or "Standard")
		ScriptStorage.Stats.SummonStatusHint = "Saving Gems (Now: " .. curName .. ")"
		return
	end

	local tierId, pullCount, pullCost = ResolveSummonPull(targetCostTable, spendable)
	if not tierId or pullCount <= 0 then
		ScriptStorage.Stats.SummonStatusHint = "Saving for " .. tostring(targetBannerLabel)
		return
	end

	ScriptStorage.Stats.SummonStatusHint = ""
	SetTask(
		string.format("Summoning x%d [%s | %s]", pullCount, string.upper(tostring(tierId)), tostring(targetBannerLabel)),
		"SummonController",
		string.format("Cost: %s Gems • Balance: %s", FormatNumber(pullCost), FormatNumber(snap.Gems))
	)
	local featArg = (targetBannerId == nil) and stdFeatKey or nil
	local ok, res = InvokeGameAction("SummonHero", pullCount, targetBannerId, nil, featArg, tierId)
	if ok and (type(res) ~= "table" or res.ok ~= false) then
		ScriptStorage.Stats.LastSummonPullCount = pullCount
		ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + pullCount
	elseif type(res) == "table" and res.msg then
		DebugLogEvery("roll.std", "WARN", "Summon refused: " .. tostring(res.msg), 10)
	end
end

local function ProcessHeroProgression(snap, now)
	if not snap then
		return
	end
	local hasUrgentHeroWork = (Config.TeamAndHeroes.AutoEquipBestTeam and snap.NeedTeamUpdate and #snap.BestTeam4 > 0 and ScriptStorage.PlayerData.ActiveInstance ~= "ElemRush")
		or (Config.TeamAndHeroes.AutoApplyDuplicates and #snap.PendingDupes > 0)
		or (Config.TeamAndHeroes.UseSecretItemsFromBag and #snap.BagSecretStacks > 0)
		or (Config.TeamAndHeroes.AutoLevelHeroes and snap.ScrollPlan and #snap.ScrollPlan > 0)
		or (Config.TeamAndHeroes.AutoAwakenMythics and #snap.AwakenCandidates > 0)
	local heroGap = hasUrgentHeroWork and 1.2 or 5.0
	if (now - ScriptStorage.Stats.LastHeroManageClock) < heroGap then
		return
	end
	ScriptStorage.Stats.LastHeroManageClock = now

	if Config.TeamAndHeroes.AutoEquipBestTeam and snap.NeedTeamUpdate and #snap.BestTeam4 > 0 and ScriptStorage.PlayerData.ActiveInstance ~= "ElemRush" then
		SetTask(string.format("Optimizing %d-Hero Squad Live (Front Tanks + Back DPS)", #snap.BestTeam4), "TeamBuilder", "Calling Remotes.SetTeam()")
		InvokeGameAction("SetTeam", snap.BestTeam4)
		task.wait(0.2)
	end

	if Config.TeamAndHeroes.AutoApplyDuplicates and #snap.PendingDupes > 0 then
		for i = 1, math.min(8, #snap.PendingDupes) do
			local hKey = snap.PendingDupes[i]
			InvokeGameAction("LevelUpHero", "dupe", hKey)
			task.wait(0.1)
		end
	end

	if Config.TeamAndHeroes.UseSecretItemsFromBag and #snap.BagSecretStacks > 0 then
		local st = snap.BagSecretStacks[1]
		SetTask("Unlocking Bag Secret Hero: " .. tostring(st.Name), "HeroProgression", "Calling Level('secret')")
		InvokeGameAction("LevelUpHero", "secret", st.StackKey)
		task.wait(0.25)
	end

	if Config.TeamAndHeroes.AutoLevelHeroes and snap.ScrollPlan and #snap.ScrollPlan > 0 then
		for i = 1, math.min(12, #snap.ScrollPlan) do
			local step = snap.ScrollPlan[i]
			InvokeGameAction("LevelUpHero", "scroll", step.Key, step.ScrollId, step.Qty)
			task.wait(0.1)
		end
	end

	if Config.TeamAndHeroes.AutoAwakenMythics and #snap.AwakenCandidates > 0 then
		for i = 1, math.min(2, #snap.AwakenCandidates) do
			local cand = snap.AwakenCandidates[i]
			if cand.CanAwaken then
				SetTask("Awakening Hero: " .. tostring(cand.Name), "Awakening", "Calling Remotes.Evolve()")
				InvokeGameAction("AwakenHero", cand.Key)
				task.wait(0.25)
			elseif cand.CanCraftMedal then
				SetTask(string.format("Crafting Awakening Medal for %s (%s Ore)", cand.Name, FormatNumber(cand.MedalOreCost)), "Awakening", "Calling Evolve(key, 'craftmedal')")
				InvokeGameAction("AwakenHero", cand.Key, "craftmedal")
				task.wait(0.25)
			end
		end
	end

	if Config.TeamAndHeroes.AutoBondFocus and snap.BondFocusTarget and snap.BondFocusTarget ~= snap.BondCurrentFocus then
		InvokeGameAction("Bond", "focus", snap.BondFocusTarget)
		task.wait(0.15)
	end

	if Config.TeamAndHeroes.AutoSkillTree and snap.SkillSpendTarget then
		local t = snap.SkillSpendTarget
		local okSk, resSk = InvokeGameAction("SkillAction", "spend", t.Key, t.Branch)
		if (not okSk or (type(resSk) == "table" and resSk.ok == false)) and t.BranchIdx and t.Branch ~= t.BranchIdx then
			InvokeGameAction("SkillAction", "spend", t.Key, t.BranchIdx)
		end
		task.wait(0.15)
	end
end

local function ProcessPets(snap, now)
	if not snap then
		return
	end
	local hasUrgentPetWork = (Config.SummonAndRoll.AutoEquipBestPet and #tostring(snap.BestPetUid or "") > 0 and snap.BestPetUid ~= snap.EquippedPetUid)
		or (snap.BenchCharmUnequipUids and #snap.BenchCharmUnequipUids > 0)
		or (snap.BestPetCharmUpgrade ~= nil)
		or (#snap.PetsToLock > 0)
		or (snap.PetsToUnlock and #snap.PetsToUnlock > 0)
		or (Config.SummonAndRoll.AutoSellExtraPets ~= false and snap.PetsToSell and #snap.PetsToSell > 0)
		or (snap.PetRoom >= 10 and ((Config.SummonAndRoll.AutoHatchWinterEggs and not snap.KeepWinterEgg and (snap.WinterEggs or 0) >= 10) or (Config.SummonAndRoll.AutoHatchBeastEggs and not snap.KeepBeastEgg and (snap.BeastEggs or 0) >= 10) or (Config.SummonAndRoll.AutoHatchPetEggs and not snap.KeepPetEgg and (snap.PetEggs or 0) >= 10)))
		or (Config.SummonAndRoll.AutoFusePets and snap.PetFusePairs and #snap.PetFusePairs > 0)
		or (Config.SummonAndRoll.AutoOpenCharmCapsules ~= false and not snap.KeepCharmCapsule and snap.AvailableCapsules and #snap.AvailableCapsules > 0)
	local petGap = hasUrgentPetWork and 1.5 or 6.0
	if (now - ScriptStorage.Stats.LastPetManageClock) < petGap then
		return
	end
	ScriptStorage.Stats.LastPetManageClock = now

	if Config.SummonAndRoll.AutoEquipBestPet and #snap.BestPetUid > 0 and snap.BestPetUid ~= snap.EquippedPetUid then
		SetTask("Equipping strongest Pet in Pet Bag...", "PetManager", "Calling Pet('equip')")
		InvokeGameAction("PetAction", "equip", snap.BestPetUid)
		task.wait(0.2)
	end

	if snap.BenchCharmUnequipUids and #snap.BenchCharmUnequipUids > 0 then
		for i = 1, math.min(4, #snap.BenchCharmUnequipUids) do
			SetTask("Reclaiming Pet Charm from benched Pet...", "PetManager", "Calling Pet('skinoff', uid)")
			InvokeGameAction("PetAction", "skinoff", snap.BenchCharmUnequipUids[i])
			task.wait(0.15)
		end
	end

	if snap.BestPetCharmUpgrade then
		local ch = snap.BestPetCharmUpgrade
		SetTask(string.format("Equipping stronger Pet Charm (+%d%% HP/ATK)...", ch.BoostPct), "PetManager", "Calling Pet('skin', skinKey, petId)")
		InvokeGameAction("PetAction", "skin", ch.SkinKey, ch.PetId)
		task.wait(0.2)
	end

	if (not ScriptStorage.Stats.TradeLockHold) and #snap.PetsToLock > 0 then
		for i = 1, math.min(8, #snap.PetsToLock) do
			InvokeGameAction("PetAction", "lock", snap.PetsToLock[i], true)
			task.wait(0.05)
		end
	else
		if snap.PetsToUnlock and #snap.PetsToUnlock > 0 then
			for i = 1, math.min(6, #snap.PetsToUnlock) do
				InvokeGameAction("PetAction", "lock", snap.PetsToUnlock[i], false)
				task.wait(0.05)
			end
		end
		if Config.SummonAndRoll.AutoSellExtraPets ~= false and snap.PetsToSell and #snap.PetsToSell > 0 then
			SetTask(string.format("Selling %d obsolete Rare..Legendary Pet(s) individually...", math.min(8, #snap.PetsToSell)), "PetManager", "Calling Pet('sell', uid)")
			for i = 1, math.min(8, #snap.PetsToSell) do
				InvokeGameAction("PetAction", "sell", snap.PetsToSell[i])
				task.wait(0.05)
			end
		end
	end

	if snap.PetRoom >= 10 then
		if Config.SummonAndRoll.AutoHatchWinterEggs and not snap.KeepWinterEgg and (snap.WinterEggs or 0) >= 10 then
			local qty = 10
			SetTask(string.format("Hatching x%d Winter Egg(s) (Target: Aurora Wolf / Frost Chimera)", qty), "PetManager", "Calling PixelmasCrystal('winter_egg', have, qty)")
			local ok = InvokeGameAction("PixelmasCrystal", "winter_egg", snap.WinterEggs, qty)
			if ok then
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty
			end
			task.wait(0.25)
		elseif Config.SummonAndRoll.AutoHatchBeastEggs and not snap.KeepBeastEgg and (snap.BeastEggs or 0) >= 10 then
			local qty = 10
			SetTask(string.format("Hatching x%d Beast Egg(s) (Target: Ten-Tails 0.5%%)", qty), "PetManager", "Calling Pet('beast', qty)")
			local ok = InvokeGameAction("PetAction", "beast", qty)
			if ok then
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty
			end
			task.wait(0.25)
		elseif Config.SummonAndRoll.AutoHatchPetEggs and not snap.KeepPetEgg and (snap.PetEggs or 0) >= 10 then
			local qty = 10
			SetTask(string.format("Hatching x%d Pet Egg(s) (Target: Wish Dragon / Cursed Queen)", qty), "PetManager", "Calling Pet('hatch', qty)")
			local ok = InvokeGameAction("PetAction", "hatch", qty)
			if ok then
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty
			end
			task.wait(0.25)
		end
	end

	if Config.SummonAndRoll.AutoFusePets and snap.PetFusePairs and #snap.PetFusePairs > 0 then
		for i = 1, math.min(4, #snap.PetFusePairs) do
			local fp = snap.PetFusePairs[i]
			if fp.FodderLocked then
				InvokeGameAction("PetAction", "lock", fp.FodderUid, false)
				task.wait(0.1)
			end
			InvokeGameAction("PetAction", "fuse", fp.TargetUid, fp.FodderUid)
			task.wait(0.15)
		end
	end

	if Config.SummonAndRoll.AutoOpenCharmCapsules ~= false and not snap.KeepCharmCapsule and snap.AvailableCapsules and #snap.AvailableCapsules > 0 then
		for _, cap in ipairs(snap.AvailableCapsules) do
			local qty = math.min(10, tonumber(cap.Count) or 1)
			if qty > 0 then
				SetTask(string.format("Opening x%d %s...", qty, tostring(cap.Name or "Charm Capsule")), "PetManager", "Calling Pet('capsule', capId, qty)")
				InvokeGameAction("PetAction", "capsule", cap.Id, qty)
				task.wait(0.2)
			end
		end
	end
end

local function HideCrestOverlays()
	pcall(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local rb = pgui and pgui:FindFirstChild("RollBrawl")
		if not rb then
			return
		end
		for _, ovName in ipairs({ "CrestRoll", "CrestResult", "CrestConfirm" }) do
			local ov = rb:FindFirstChild(ovName, true)
			if ov and ov:IsA("GuiObject") and ov.Visible then
				ov.Visible = false
			end
		end
	end)
end

local function ProcessCrests(snap, now)
	if not snap or not Config.SummonAndRoll.AutoRollCrests then
		return
	end
	if not snap.CrestPending then
		HideCrestOverlays()
	end
	local crestGap = (snap.CrestPending ~= nil) and 0.25 or ((snap.CrestRollTarget ~= nil and snap.CrestTokens >= 1) and 0.55 or 2.0)
	if (now - ScriptStorage.Stats.LastCrestRollClock) < crestGap then
		return
	end
	ScriptStorage.Stats.LastCrestRollClock = now

	if snap.CrestPending then
		local cp = snap.CrestPending
		InvokeGameAction("RollCrest", cp.Action)
		HideCrestOverlays()
		DebugLog("CREST", string.format("Resolved crestPending (%s -> %s vs %s)", cp.Action, tostring(cp.NewName), tostring(cp.OldName)))
		task.wait(0.15)
		return
	end

	if snap.CrestRollTarget and snap.CrestTokens >= 1 then
		if type(snap.DesiredCrestSkip) == "table" and (now - (ScriptStorage.Stats.LastCrestSkipSync or -9999)) >= 2.0 then
			local syncedAny = false
			for rIdx = 1, 3 do
				local wantSkip = (snap.DesiredCrestSkip[rIdx] == true)
				if (snap.CrestSkip[rIdx] == true) ~= wantSkip then
					InvokeGameAction("SettingEvent", "crestSkip", { rIdx, wantSkip })
					syncedAny = true
				end
			end
			if syncedAny then
				ScriptStorage.Stats.LastCrestSkipSync = now
				task.wait(0.12)
			end
		end

		local tgt = snap.CrestRollTarget
		local hKey = tgt.HeroKey
		local phase = tostring(tgt.Phase or "StepUp")

		if phase == "FillEmpty" then
			InvokeGameAction("RollCrest", "roll", hKey)
			return
		elseif phase == "CommonStep" then
			for _ = 1, math.min(2, snap.CrestTokens) do
				local okR, resR = InvokeGameAction("RollCrest", "roll", hKey)
				if not okR or (type(resR) == "table" and (resR.pending or (type(resR.res) == "table" and resR.res.pending))) then
					break
				end
				task.wait(0.12)
			end
			return
		elseif phase == "StepUp" then
			local curR = tonumber(tgt.CurR) or 2
			local targetR = tonumber(tgt.TargetR) or 4
			local skipEpic = (tgt.SkipEpic == true)
			local skipLeg = (tgt.SkipLeg == true)
			local remBurst = math.max(1, 100 - (tonumber(ScriptStorage.Stats.CrestBurstSteps) or 0))
			local tries = math.min(6, remBurst, snap.CrestTokens)
			if curR == 2 and (not skipEpic) then
				for _ = 1, tries do
					local okR, resR = InvokeGameAction("RollCrest", "roll", hKey)
					ScriptStorage.Stats.CrestBurstSteps = (ScriptStorage.Stats.CrestBurstSteps or 0) + 1
					if not okR or (type(resR) == "table" and (resR.pending or (type(resR.res) == "table" and resR.res.pending))) then
						break
					end
					task.wait(0.10)
				end
			else
				local autoStopR = (curR == 2 and 3) or ((curR == 3 and not skipLeg) and 3) or math.max(3, targetR)
				for _ = 1, tries do
					local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, autoStopR })
					ScriptStorage.Stats.CrestBurstSteps = (ScriptStorage.Stats.CrestBurstSteps or 0) + 1
					if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then
						if type(resA) == "table" and type(resA.res) == "table" and resA.res.out then
							ScriptStorage.Stats.CrestBurstHero = nil
							ScriptStorage.Stats.CrestBurstSteps = 0
						end
						break
					end
					task.wait(0.10)
				end
			end
			return
		end

		if phase == "PityCarry" then
			local needRolls = math.min(tonumber(tgt.RollsToPity) or 12, snap.CrestTokens, 6)
			for _ = 1, math.max(1, needRolls) do
				local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, 5 })
				if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then
					break
				end
				task.wait(0.12)
			end
			return
		end

		local budget = math.max(1, snap.CrestTokens - 20)
		if (snap.RawPassOwn and snap.RawPassOwn.instantcrest) or not ScriptStorage.Stats.ProbedBulkCrest then
			ScriptStorage.Stats.ProbedBulkCrest = true
			local okB, resB = InvokeGameAction("RollCrest", "bulk", { hKey, math.min(100, budget) })
			if okB and type(resB) == "table" and resB.ok == true then
				ScriptStorage.Stats.BulkCrestSupported = true
				return
			end
		elseif ScriptStorage.Stats.BulkCrestSupported then
			InvokeGameAction("RollCrest", "bulk", { hKey, math.min(100, budget) })
			return
		end
		for _ = 1, math.min(6, budget) do
			local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, 5 })
			if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then
				break
			end
			task.wait(0.12)
		end
	end
end

local function ProcessCooking(snap, now, isBossContext)
	if not snap or not Config.Cooking.AutoCookAndEat or (now - ScriptStorage.Stats.LastCookClock) < 20.0 then
		return
	end
	ScriptStorage.Stats.LastCookClock = now

	local active = snap.ActiveMeal
	if active and active.Left > 600 then
		return
	end

	local prefName = isBossContext and Config.Cooking.BossRaidFood or Config.Cooking.FarmingFood
	local prefId = FOOD_NAME_TO_ID[string.lower(tostring(prefName or ""))]
	local fallbackId = FOOD_NAME_TO_ID[string.lower(tostring(Config.Cooking.FallbackFood or ""))]

	local order = isBossContext
		and { "parfait", prefId, "dragonbun", "shavedice", "sushi", "firecurry", fallbackId, "meatbone", "dango" }
		or { "parfait", prefId, "taiyaki", "shavedice", "dragonbun", "sushi", fallbackId, "meatbone", "dango" }

	local tried = {}
	for _, mid in ipairs(order) do
		if mid and not tried[mid] then
			tried[mid] = true
			if (snap.MealsInBag[mid] or 0) > 0 then
				InvokeGameAction("CookFood", "eat", mid, true)
				DebugLog("KITCHEN", "Ate food buff from bag: " .. mid)
				return
			elseif snap.CookableMeals[mid] then
				local okC = InvokeGameAction("CookFood", "cook", mid, 1)
				if okC then
					task.wait(0.2)
					InvokeGameAction("CookFood", "eat", mid, true)
					DebugLog("KITCHEN", "Cooked & ate fresh food buff: " .. mid)
				end
				return
			end
		end
	end
end

local function EquipGearSafe(op)
	local cached = ScriptStorage.Stats.GearEquipOrder
	if cached == "id_key_slot" then
		return InvokeGameAction("GearAction", "equip", op.GearId, op.HeroKey, op.Slot)
	elseif cached == "key_slot_id" then
		return InvokeGameAction("GearAction", "equip", op.HeroKey, op.Slot, op.GearId)
	end
	local ok2, res2 = InvokeGameAction("GearAction", "equip", op.HeroKey, op.Slot, op.GearId)
	if ok2 and type(res2) == "table" and res2.ok == true then
		ScriptStorage.Stats.GearEquipOrder = "key_slot_id"
		return ok2, res2
	end
	local ok1, res1 = InvokeGameAction("GearAction", "equip", op.GearId, op.HeroKey, op.Slot)
	if ok1 and type(res1) == "table" and res1.ok == true then
		ScriptStorage.Stats.GearEquipOrder = "id_key_slot"
		return ok1, res1
	end
	return ok2, res2
end

local function ProcessGearAndBlacksmith(snap, now)
	if not snap then
		return
	end
	local hasUrgentGearWork = (Config.Blacksmith.AutoGearAutoSalvage and not snap.AutoKeepConfigured)
		or (Config.Blacksmith.AutoLockBestGear and #snap.GearToLock > 0)
		or (snap.GearSmithPending ~= nil)
		or (Config.Blacksmith.AutoEquipBestGear and (snap.CraftableGearPieceKey ~= nil or #snap.GearEquipOps > 0))
		or (Config.Blacksmith.AutoGearAutoSalvage and ((snap.BenchGearToUnequip and #snap.BenchGearToUnequip > 0) or (snap.BagGearToSalvage and #snap.BagGearToSalvage > 0)))
		or (Config.Blacksmith.AutoUpgradeGear and snap.GearUpgradeId ~= nil)
		or (Config.Blacksmith.AutoLimitBreakWithDupes and snap.GearLimitBreak ~= nil)
		or (Config.Blacksmith.AutoReforgeStats and ScriptStorage.Stats.ReforgeBurstGearId ~= nil and snap.Ore >= Config.Blacksmith.MinOreReserve)
	local gearGap = hasUrgentGearWork and 1.5 or 6.0
	if (now - ScriptStorage.Stats.LastGearManageClock) < gearGap then
		return
	end
	ScriptStorage.Stats.LastGearManageClock = now

	if Config.Blacksmith.AutoGearAutoSalvage and not snap.AutoKeepConfigured and (now - ScriptStorage.Stats.LastAutoKeepSync) >= 3.0 then
		ScriptStorage.Stats.LastAutoKeepSync = now
		local akTbl = type(snap.DesiredAutoKeep) == "table" and snap.DesiredAutoKeep or {
			common = "SABCD",
			epic = "SABCD",
			legendary = "SABCD",
			mythic = "SABCD",
		}
		InvokeGameAction("GearAction", "autokeep", akTbl)
		task.wait(0.15)
	end

	if (not ScriptStorage.Stats.TradeLockHold) and Config.Blacksmith.AutoLockBestGear and #snap.GearToLock > 0 then
		for i = 1, math.min(6, #snap.GearToLock) do
			InvokeGameAction("GearAction", "lock", snap.GearToLock[i], true)
			task.wait(0.05)
		end
	end

	if snap.GearSmithPending then
		InvokeGameAction("GearAction", snap.GearSmithPending.Action)
		task.wait(0.1)
	end

	if Config.Blacksmith.AutoEquipBestGear and snap.CraftableGearPieceKey then
		InvokeGameAction("GearAction", "craft", snap.CraftableGearPieceKey)
		task.wait(0.1)
	end

	if Config.Blacksmith.AutoEquipBestGear and #snap.GearEquipOps > 0 then
		SetTask(string.format("Equipping %d stronger Gear piece(s) onto Main Squad...", #snap.GearEquipOps), "Blacksmith", "Calling Gear('equip')")
		for _, op in ipairs(snap.GearEquipOps) do
			EquipGearSafe(op)
			task.wait(0.08)
		end
	end

	if Config.Blacksmith.AutoGearAutoSalvage then
		if snap.BenchGearToUnequip and #snap.BenchGearToUnequip > 0 then
			for i = 1, math.min(6, #snap.BenchGearToUnequip) do
				local uOp = snap.BenchGearToUnequip[i]
				InvokeGameAction("GearAction", "unequip", uOp.HeroKey, uOp.Slot)
				task.wait(0.05)
			end
		end
		if snap.BagGearToSalvage and #snap.BagGearToSalvage > 0 then
			for i = 1, math.min(12, #snap.BagGearToSalvage) do
				InvokeGameAction("GearAction", "salvage", snap.BagGearToSalvage[i])
				task.wait(0.05)
			end
		end
	end

	if Config.Blacksmith.AutoUpgradeGear and snap.GearUpgradeId then
		local upSteps = math.min(math.max(1, tonumber(snap.GearUpgradeSteps) or 1), Config.Blacksmith.MaxSafeUpgradeLevel or 5)
		for _ = 1, upSteps do
			local okUp, resUp = InvokeGameAction("GearAction", "upgrade", snap.GearUpgradeId)
			if not okUp or (type(resUp) == "table" and resUp.ok == false) then
				task.wait(0.20)
				okUp, resUp = InvokeGameAction("GearAction", "upgrade", snap.GearUpgradeId)
				if not okUp or (type(resUp) == "table" and resUp.ok == false) then
					break
				end
			end
			task.wait(0.10)
		end
	end

	if Config.Blacksmith.AutoLimitBreakWithDupes and snap.GearLimitBreak then
		local lb = snap.GearLimitBreak
		InvokeGameAction("GearAction", "limit", lb.Id, lb.Fodders)
		task.wait(0.2)
	end

	if Config.Blacksmith.AutoReforgeStats and snap.Ore >= Config.Blacksmith.MinOreReserve and #ScriptStorage.OwnedGear > 0 then
		local mythicPlusNames = { Mythic = true, Limited = true, Secret = true, Divine = true }
		local equippedMythics = {}
		local minTierScore = 99
		for _, g in ipairs(ScriptStorage.OwnedGear) do
			local isMythicPlus = (g.RarityIdx >= 5 or mythicPlusNames[tostring(g.Rarity or "")] == true) and (tostring(g.Rarity or "") ~= "Legendary")
			if g.InMainTeam and isMythicPlus then
				local gs = GradeTierScore(g.Grade)
				table.insert(equippedMythics, { Gear = g, GradeScore = gs })
				if gs < minTierScore then
					minTierScore = gs
				end
			end
		end
		if #equippedMythics == 0 or minTierScore >= 7 then
			ScriptStorage.Stats.ReforgeBurstGearId = nil
			ScriptStorage.Stats.ReforgeBurstTarget = nil
			ScriptStorage.Stats.ReforgeBurstOreSpent = 0
		elseif minTierScore < 4 then
			ScriptStorage.Stats.ReforgeBurstGearId = nil
			ScriptStorage.Stats.ReforgeBurstTarget = nil
			ScriptStorage.Stats.ReforgeBurstOreSpent = 0
			local bucket = {}
			for _, entry in ipairs(equippedMythics) do
				if entry.GradeScore < 4 then table.insert(bucket, entry) end
			end
			if #bucket > 0 then
				table.sort(bucket, function(a, b)
					if a.GradeScore ~= b.GradeScore then return a.GradeScore < b.GradeScore end
					if a.Gear.RarityIdx ~= b.Gear.RarityIdx then return a.Gear.RarityIdx > b.Gear.RarityIdx end
					return tostring(a.Gear.Id) < tostring(b.Gear.Id)
				end)
				local rrIdx = ((tonumber(ScriptStorage.Stats.ReforgeRoundRobinIdx) or 1) - 1) % #bucket + 1
				ScriptStorage.Stats.ReforgeRoundRobinIdx = (rrIdx % #bucket) + 1
				local pick = bucket[rrIdx].Gear
				SetTask(string.format("Reforging %s (%s -> A)...", tostring(pick.Name), tostring(pick.Grade or "?")), "Blacksmith", "Single-step Ore Reforge (< A)")
				InvokeGameAction("GearAction", "autoreforge", { pick.Id, "A" })
				task.wait(0.25)
			end
		else
			local targetTier = (minTierScore == 4) and "S" or "X"
			local targetScore = (targetTier == "S") and 5 or 7
			local minStartOre = (targetTier == "X") and 10000 or (Config.Blacksmith.MinOreReserve + 500)
			local bucket = {}
			for _, entry in ipairs(equippedMythics) do
				if (targetTier == "S" and entry.GradeScore == 4) or (targetTier == "X" and entry.GradeScore < 7) then
					table.insert(bucket, entry)
				end
			end
			if #bucket > 0 then
				table.sort(bucket, function(a, b)
					if a.GradeScore ~= b.GradeScore then return a.GradeScore < b.GradeScore end
					if a.Gear.RarityIdx ~= b.Gear.RarityIdx then return a.Gear.RarityIdx > b.Gear.RarityIdx end
					return tostring(a.Gear.Id) < tostring(b.Gear.Id)
				end)
				local activePick = nil
				if ScriptStorage.Stats.ReforgeBurstGearId then
					for _, entry in ipairs(bucket) do
						if entry.Gear.Id == ScriptStorage.Stats.ReforgeBurstGearId and entry.GradeScore < targetScore then
							activePick = entry.Gear
							break
						end
					end
					local spentLive = math.max(tonumber(ScriptStorage.Stats.ReforgeBurstOreSpent) or 0, math.max(0, (tonumber(ScriptStorage.Stats.ReforgeBurstStartOre) or snap.Ore) - snap.Ore))
					if (not activePick) or ScriptStorage.Stats.ReforgeBurstTarget ~= targetTier or spentLive >= 500 then
						if activePick and spentLive >= 500 then
							ScriptStorage.Stats.ReforgeRoundRobinIdx = ((tonumber(ScriptStorage.Stats.ReforgeRoundRobinIdx) or 1) % #bucket) + 1
						end
						ScriptStorage.Stats.ReforgeBurstGearId = nil
						ScriptStorage.Stats.ReforgeBurstTarget = nil
						ScriptStorage.Stats.ReforgeBurstOreSpent = 0
						activePick = nil
					end
				end
				if (not activePick) and snap.Ore >= minStartOre then
					local rrIdx = ((tonumber(ScriptStorage.Stats.ReforgeRoundRobinIdx) or 1) - 1) % #bucket + 1
					activePick = bucket[rrIdx].Gear
					ScriptStorage.Stats.ReforgeBurstGearId = activePick.Id
					ScriptStorage.Stats.ReforgeBurstTarget = targetTier
					ScriptStorage.Stats.ReforgeBurstStartOre = snap.Ore
					ScriptStorage.Stats.ReforgeBurstOreSpent = 0
					ScriptStorage.Stats.ReforgeRoundRobinIdx = rrIdx
				end
				if activePick then
					local tickOreSpent = 0
					local unitCost = math.max(1, tonumber(activePick.ReforgeOreCost) or 25)
					SetTask(string.format("Reforging %s (%s -> %s | 500-Ore Burst)", tostring(activePick.Name), tostring(activePick.Grade or "?"), targetTier), "Blacksmith", "Focused 500-Ore Streak")
					for _ = 1, 5 do
						if (snap.Ore - tickOreSpent) < (Config.Blacksmith.MinOreReserve + unitCost) then
							ScriptStorage.Stats.ReforgeBurstGearId = nil
							ScriptStorage.Stats.ReforgeBurstTarget = nil
							ScriptStorage.Stats.ReforgeBurstOreSpent = 0
							break
						end
						local okRef, resRef = InvokeGameAction("GearAction", "autoreforge", { activePick.Id, targetTier })
						local used = (type(resRef) == "table" and type(resRef.extra) == "table" and tonumber(resRef.extra.ore)) or unitCost
						tickOreSpent = tickOreSpent + used
						ScriptStorage.Stats.ReforgeBurstOreSpent = (ScriptStorage.Stats.ReforgeBurstOreSpent or 0) + used
						local isHit = (type(resRef) == "table" and type(resRef.extra) == "table" and resRef.extra.hit == true)
						local isFailOrOut = (not okRef) or (type(resRef) == "table" and (resRef.ok == false or (type(resRef.extra) == "table" and resRef.extra.out == true)))
						if isHit or isFailOrOut or (ScriptStorage.Stats.ReforgeBurstOreSpent >= 500) then
							if not isHit then
								ScriptStorage.Stats.ReforgeRoundRobinIdx = ((tonumber(ScriptStorage.Stats.ReforgeRoundRobinIdx) or 1) % #bucket) + 1
							end
							ScriptStorage.Stats.ReforgeBurstGearId = nil
							ScriptStorage.Stats.ReforgeBurstTarget = nil
							ScriptStorage.Stats.ReforgeBurstOreSpent = 0
							break
						end
						task.wait(0.25)
					end
				end
			end
		end
	end
end

local function ProcessPendingRareWebhooks()
	if #ScriptStorage.PendingRareAlerts == 0 then
		return
	end
	local batch = {}
	while #ScriptStorage.PendingRareAlerts > 0 do
		table.insert(batch, table.remove(ScriptStorage.PendingRareAlerts, 1))
	end
	for _, rec in ipairs(batch) do
		task.spawn(function()
			SendItemDropWebhook(rec)
		end)
	end
end

local function ProcessPixelmasEvent(snap, now)
	local px = snap and snap.Pixelmas or nil
	if not px or not px.Active then
		return
	end
	local hasPresents = (px.PresentOpens and #px.PresentOpens > 0)
	local hasBingo = (px.BingoStamps and #px.BingoStamps > 0)
	local hasWork = (#px.ClaimSlots > 0) or hasPresents or hasBingo or (px.NextShopBuy ~= nil) or (px.CrystalOpenBatch ~= nil)
	local pxGap = hasWork and 0.65 or 3.0
	if (now - ScriptStorage.Stats.LastPixelmasClock) < pxGap then
		return
	end
	ScriptStorage.Stats.LastPixelmasClock = now

	if hasPresents then
		for _, pr in ipairs(px.PresentOpens) do
			SetTask(string.format("Opening Pixelmas Present #%d (%s)", pr.Idx, tostring(pr.Kind or "free")), "PixelmasEvent", "Calling PixelmasGift(idx)")
			InvokeGameAction("PixelmasGift", pr.Idx)
			task.wait(0.20)
		end
		return
	end

	if #px.ClaimSlots > 0 then
		for _, cs in ipairs(px.ClaimSlots) do
			SetTask(string.format("Claiming Pixelmas Quest: %s (+%d Shards)", cs.Title, cs.Reward), "PixelmasEvent", "Calling PixelmasClaim(curDay, slot)")
			InvokeGameAction("PixelmasClaim", px.CurDay, cs.Slot)
			task.wait(0.15)
		end
		return
	end

	if hasBingo then
		for _, sq in ipairs(px.BingoStamps) do
			SetTask(string.format("Stamping Pixelmas Bingo square #%d...", sq), "PixelmasEvent", "Calling PixelmasStamp(sq)")
			local okSt, resSt = InvokeGameAction("PixelmasStamp", sq)
			if not okSt or resSt == false then
				break
			end
			task.wait(0.18)
		end
		return
	end

	if px.NextShopBuy then
		local b = px.NextShopBuy
		SetTask(
			string.format("Buying Pixelmas %s Shop: %s (%d Shards)", b.Daily and "Daily" or "Lifetime", b.Name, b.Price),
			"PixelmasEvent",
			string.format("Shards: %s | Tomorrow Reserve: %s", FormatNumber(px.Shards), FormatNumber(px.TomorrowReserve))
		)
		ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
		InvokeGameAction("PixelmasBuy", b.CurDay, b.Id, b.Purchased, b.Price)
		task.wait(0.2)
		return
	end

	if px.CrystalOpenBatch then
		local cb = px.CrystalOpenBatch
		SetTask(
			string.format("Opening x%d Frost Crystal (%d Shards each)...", cb.Count, cb.Price),
			"PixelmasEvent",
			string.format("Shards: %s | Reserve: %s", FormatNumber(px.Shards), FormatNumber(px.TomorrowReserve))
		)
		InvokeGameAction("PixelmasCrystal", cb.Count, cb.Opened, nil, cb.Price)
		task.wait(0.25)
	end
end

local function ProcessExchangeAutoBuy(snap, now)
	local ex = snap and snap.Exchange or nil
	if not ex or snap.Level < (ex.MinLevel or 50) or not ex.Available then
		return
	end
	local hasCollect = (ex.CollectOfferIds and #ex.CollectOfferIds > 0)
	local hasStale = (ex.StaleBuyOfferIds and #ex.StaleBuyOfferIds > 0)
	local hasReadyBuy = (ex.CanBuyNow and ex.BestBuyAction ~= nil)
	local exGap = (hasCollect or hasStale or hasReadyBuy) and 4.0 or 20.0
	if (now - (ScriptStorage.Stats.LastExchangeClock or -9999)) < exGap then
		return
	end
	ScriptStorage.Stats.LastExchangeClock = now

	if hasCollect then
		for i = 1, math.min(5, #ex.CollectOfferIds) do
			local oid = ex.CollectOfferIds[i]
			SetTask("Collecting completed Exchange offer...", "Exchange", "Calling Exchange/Collect")
			ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
			InvokeGameAction("ExchangeCollect", oid)
			ScriptStorage.Stats.ExchangePlacedClocks[oid] = nil
			task.wait(0.15)
		end
		return
	end

	if hasStale then
		for i = 1, math.min(3, #ex.StaleBuyOfferIds) do
			local oid = ex.StaleBuyOfferIds[i]
			SetTask("Cancelling stale Exchange buy offer...", "Exchange", "Calling Exchange/Cancel")
			InvokeGameAction("ExchangeCancel", oid)
			ScriptStorage.Stats.ExchangePlacedClocks[oid] = nil
			task.wait(0.15)
		end
		return
	end

	if ex.NeedRefresh and (now - (ScriptStorage.Stats.LastExchangeRefreshClock or -9999)) >= 120 then
		ScriptStorage.Stats.LastExchangeRefreshClock = now
		InvokeGameAction("ExchangeRefresh")
		task.wait(0.2)
		return
	end

	if not ex.CanBuyNow then
		return
	end

	if ex.BestBuyAction then
		local act = ex.BestBuyAction
		local payload = {
			Side = "buy",
			ItemKey = act.ItemKey,
			Qty = 1,
			Price = math.floor(act.Price),
		}
		if act.Kind == "graded" then
			payload.MinGrade = 0
			payload.MinLevel = 0
		end
		SetTask(
			string.format("Buying %s on Exchange (%s Gems | Avg %s)", tostring(act.Name), FormatNumber(act.Price), FormatNumber(act.GuidePrice)),
			"Exchange",
			"Calling Exchange/Place (Buy-Only)"
		)
		local okP, r1, r2 = InvokeGameAction("ExchangePlace", payload)
		local placedOk = okP and ((r1 == true and type(r2) == "table") or (type(r1) == "table" and r1.ok ~= false))
		local resTbl = (r1 == true and type(r2) == "table" and r2) or (type(r1) == "table" and r1) or nil
		if placedOk then
			DebugLog("EXCHANGE", string.format("Placed BUY %s @ %s Gems (Avg=%s, Status=%s)", tostring(act.Name), FormatNumber(act.Price), FormatNumber(act.GuidePrice), tostring(resTbl and resTbl.Status or "ok")))
			ScriptStorage.ExchangeRawQuotes = nil
			ScriptStorage.Stats.LastExchangeGuideClock = now - 38
			task.wait(0.8)
			InvokeGameAction("ExchangeRefresh")
		else
			local errMsg = tostring((r1 == false and r2) or (type(r1) == "table" and (r1.msg or r1.err)) or r1 or "refused")
			DebugLogEvery("ex.place.err", "WARN", string.format("Exchange/Place(%s) refused: %s", tostring(act.ItemKey), errMsg), 60)
			ScriptStorage.ExchangeRawQuotes = nil
			ScriptStorage.Stats.LastExchangeGuideClock = now
		end
		return
	end

	if ex.CandidateKeys and #ex.CandidateKeys > 0 and (now - (ScriptStorage.Stats.LastExchangeGuideClock or -9999)) >= 45.0 then
		ScriptStorage.Stats.LastExchangeGuideClock = now
		local okG, g1, g2, g3, g4 = InvokeGameAction("ExchangeGuide", ex.CandidateKeys)
		if okG then
			local quotesTbl, marketsTbl, bestPricesTbl = nil, nil, nil
			if type(g1) == "boolean" then
				if g1 == true then
					quotesTbl = type(g2) == "table" and g2 or nil
					marketsTbl = type(g3) == "table" and g3 or nil
					bestPricesTbl = type(g4) == "table" and g4 or nil
				end
			elseif type(g1) == "table" then
				quotesTbl = g1
				marketsTbl = type(g2) == "table" and g2 or nil
				bestPricesTbl = type(g3) == "table" and g3 or nil
			end
			if quotesTbl or marketsTbl or bestPricesTbl then
				ScriptStorage.ExchangeRawQuotes = {
					Quotes = quotesTbl,
					Markets = marketsTbl,
					BestPrices = bestPricesTbl,
					FetchedAt = now,
				}
			end
		end
	end
end

local function RunFastProgressionPass(snap, now)
	local function runStep(stepName, fn)
		local okSt, errSt = pcall(fn)
		if not okSt then
			DebugLogEvery("tick." .. stepName, "WARN", "Progression [" .. stepName .. "] error: " .. tostring(errSt), 30)
		end
	end
	runStep("Settings", function() SyncOptimalServerSettings(snap, now) end)
	runStep("Claims", function() ProcessClaimsAndCodes(snap, now) end)
	runStep("Pixelmas", function() ProcessPixelmasEvent(snap, now) end)
	runStep("Summons", function() ProcessSummons(snap, now) end)
	runStep("Heroes", function() ProcessHeroProgression(snap, now) end)
	runStep("Pets", function() ProcessPets(snap, now) end)
	runStep("Crests", function() ProcessCrests(snap, now) end)
	runStep("Gear", function() ProcessGearAndBlacksmith(snap, now) end)
end

local function RunKaitunTick()
	local pd = ScriptStorage.PlayerData
	local snap = ScriptStorage.LiveSnapshot
	local now = os.clock()

	if HandleTutorialAndUrgentModals() then
		return
	end

	if Config.Combat.AutoBattleAndSpecial and snap then
		if snap.FocusTargetId and snap.FocusTargetId ~= ScriptStorage.Stats.LastFocusedFoeId then
			ScriptStorage.Stats.LastFocusedFoeId = snap.FocusTargetId
			InvokeGameAction("TargetEvent", snap.FocusTargetId)
		end
		if snap.ReadyGearCasts and #snap.ReadyGearCasts > 0 then
			for _, gc in ipairs(snap.ReadyGearCasts) do
				InvokeGameAction("GearAbilityEvent", gc.Id, gc.Item)
			end
		end
	end

	local mode = Config.Combat.Mode
	local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig
	local rushGated = IsTargetPowerGated("rush:bijuu", pd.Power, curSig)
	local canPivotRaid = (pd.Level >= Config.Combat.MinLevelForRaidPivot)
		and (pd.Power >= Config.Combat.MinPowerForRaid)

	local lastCycleClock = ScriptStorage.Stats.CycleLastTickClock or now
	local cycleDt = math.clamp(now - lastCycleClock, 0, 5)
	ScriptStorage.Stats.CycleLastTickClock = now
	local prevInst = ScriptStorage.Stats.PrevActiveInstance or pd.ActiveInstance
	ScriptStorage.Stats.PrevActiveInstance = pd.ActiveInstance
	if mode == "All" and snap then
		local phaseNow = ScriptStorage.Stats.HybridModePhase or "Infinite"
		if phaseNow == "Raid" then
			if pd.ActiveInstance == "Raid" then
				ScriptStorage.Stats.RaidActiveSeconds = (ScriptStorage.Stats.RaidActiveSeconds or 0) + cycleDt
			end
		elseif phaseNow == "Infinite" then
			if pd.ActiveInstance == "Infinite" then
				ScriptStorage.Stats.InfActiveSeconds = (ScriptStorage.Stats.InfActiveSeconds or 0) + cycleDt
				local curW = math.max(1, math.floor(tonumber(pd.CurrentWave) or 1))
				local peakW = math.floor(tonumber(ScriptStorage.Stats.InfPeakWave) or 0)
				if prevInst ~= "Infinite" then
					if peakW <= 0 or curW < peakW then
						ScriptStorage.Stats.InfPeakWave = curW
					end
				elseif peakW <= 0 then
					ScriptStorage.Stats.InfPeakWave = curW
					ScriptStorage.Stats.InfStallSeconds = 0
				elseif curW > peakW then
					ScriptStorage.Stats.InfPeakWave = curW
					ScriptStorage.Stats.InfStallSeconds = 0
				elseif curW < peakW then
					local dur = math.max(90, math.floor(ScriptStorage.Stats.InfActiveSeconds or 0))
					ScriptStorage.Stats.LastInfDuration = dur
					ScriptStorage.Stats.InfActiveSeconds = 0
					ScriptStorage.Stats.InfPeakWave = 0
					ScriptStorage.Stats.InfStallSeconds = 0
					ScriptStorage.Stats.RaidActiveSeconds = 0
					ScriptStorage.Stats.HybridPhaseRuns = 0
					ScriptStorage.Stats.HybridModePhase = (canPivotRaid and snap.OptimalRaidPlan ~= nil) and "Raid" or "Story"
					DebugLog("CYCLE", string.format("Full Infinite peaked at W%d -> defeated (W%d) in %ds -> Switching to %s (target %ds)", peakW, curW, dur, ScriptStorage.Stats.HybridModePhase, dur))
				else
					ScriptStorage.Stats.InfStallSeconds = (ScriptStorage.Stats.InfStallSeconds or 0) + cycleDt
					if ScriptStorage.Stats.InfStallSeconds >= 120 then
						local dur = math.max(90, math.floor(ScriptStorage.Stats.InfActiveSeconds or 0))
						ScriptStorage.Stats.LastInfDuration = dur
						ScriptStorage.Stats.InfActiveSeconds = 0
						ScriptStorage.Stats.InfPeakWave = 0
						ScriptStorage.Stats.InfStallSeconds = 0
						ScriptStorage.Stats.RaidActiveSeconds = 0
						ScriptStorage.Stats.HybridPhaseRuns = 0
						ScriptStorage.Stats.HybridModePhase = (canPivotRaid and snap.OptimalRaidPlan ~= nil) and "Raid" or "Story"
						DebugLog("CYCLE", string.format("Infinite stalled at W%d for 120s -> Switching to %s (target %ds)", curW, ScriptStorage.Stats.HybridModePhase, dur))
					end
				end
			end
		end
	end

	local sessSec = math.max(1, TimeTracker:GetSessionSeconds())
	local gemDelta = math.max(0, tonumber(pd.SessionGemsEarned) or 0)
	local gemRate = (sessSec > 30) and math.floor((gemDelta / sessSec) * 3600) or 0
	local summonHint = (#tostring(ScriptStorage.Stats.SummonStatusHint or "") > 0) and (" • " .. ScriptStorage.Stats.SummonStatusHint) or ""
	local rateSubText = string.format(
		"%s • Best: W%d • Gems/hr: %s%s",
		tostring(pd.ActiveInstance),
		tonumber(pd.BestWave) or 0,
		FormatNumber(gemRate),
		summonHint
	)

	if pd.ActiveInstance ~= "Infinite" then
		local activeLbl = ScriptStorage.Stats.ActiveTaskLabel
		if type(activeLbl) ~= "string" or #activeLbl == 0 then
			activeLbl = (pd.ActiveInstance == "SecretBoss" and "Secret Boss • Golden Sky Emperor")
				or (pd.ActiveInstance == "WorldOrGuildBoss" and "World Boss • Active")
				or (pd.ActiveInstance == "BossRush" and "Boss Rush • Tailed Beasts")
				or (pd.ActiveInstance == "PvP" and "Season Arena • Active")
				or string.format("%s • %s", tostring(pd.ActiveInstance), tostring(pd.WaveBanner))
		end
		SetTask(activeLbl, pd.ActiveInstance .. "Combat", rateSubText)
		return
	end
	ScriptStorage.Stats.ActiveTaskLabel = nil

	local pHopTick = ScriptStorage.Stats.PendingTradeHop
	if type(pHopTick) == "table" and type(pHopTick.JobId) == "string" and #pHopTick.JobId > 0 and pHopTick.JobId ~= game.JobId and (now - (tonumber(pHopTick.SetAt) or 0)) <= 150 then
		SetTask("AutoTrade • Hopping to Trade Server...", "AutoTrade", "Waiting for server teleport")
		return
	end

	if (now - ScriptStorage.Stats.LastCombatActionClock) < 0.35 then
		return
	end

	if Config.Combat.PrioritizeWorldBoss and snap and snap.WorldBossUp then
		if ScriptStorage.Stats.WorldBossEpoch ~= snap.WorldBossEpoch then
			ScriptStorage.Stats.WorldBossEpoch = snap.WorldBossEpoch
			ScriptStorage.Stats.WorldBossDead = false
		end
		if not ScriptStorage.Stats.WorldBossDead and (now - ScriptStorage.Stats.LastWorldBossViewClock) >= 60 then
			ScriptStorage.Stats.LastWorldBossViewClock = now
			local okWb, wbInfo = InvokeGameAction("WorldBossAction", "view")
			if okWb and type(wbInfo) == "table" and wbInfo.dead == true then
				ScriptStorage.Stats.WorldBossDead = true
			end
		end
		if not ScriptStorage.Stats.WorldBossDead then
			ScriptStorage.Stats.LastCombatActionClock = now
			ScriptStorage.Stats.ActiveTaskLabel = "World Boss • Abyssal Devil"
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "WorldBoss", "Drops: Abyssal Carapace (Secret) & World Boss Bags")
			InvokeGameAction("WorldBossAction", "fight")
			return
		end
	end

	if ScriptStorage.Stats.GuildBossReady and snap and #snap.GuildId > 0 then
		ScriptStorage.Stats.GuildBossReady = false
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.LastGuildTavernCheck = now - 35
		ScriptStorage.Stats.ActiveTaskLabel = "Guild Boss • Daily Attempt"
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "GuildController", "Calling Remotes.Guild('bossstart')")
		InvokeGameAction("Guild", "bossstart")
		return
	end

	if Config.Combat.PrioritizeTailedBeastRush and (not rushGated) and pd.Power >= Config.Combat.MinPowerForBeastRush then
		local rushUiOpen = false
		pcall(function()
			local rb = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("RollBrawl")
			if rb then
				for _, rName in ipairs({ "GiveUpRush", "RushChoice", "RushResult", "Revive" }) do
					if IsGuiVisible(rb:FindFirstChild(rName, true)) then
						rushUiOpen = true
						break
					end
				end
			end
		end)
		local rushReady = (not rushUiOpen) and (snap and ((snap.RushRestLeft or 0) <= 0) or ((now - ScriptStorage.Stats.LastBeastRushAttempt) >= 3600))
		if rushReady and (now - ScriptStorage.Stats.LastBeastRushAttempt) >= 30 then
			ScriptStorage.Stats.LastBeastRushAttempt = now
			ScriptStorage.Stats.LastCombatActionClock = now
			ScriptStorage.Stats.ActiveTaskLabel = "Boss Rush • Tailed Beasts"
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "BeastRush", "Target: Ten-Tails (0.5%) & Mythic Tailed Beasts")
			InvokeGameAction("RushAction", "start", "bijuu")
			return
		end
	end

	if snap and snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight and (now - (ScriptStorage.Stats.LastArenaActionClock or -9999)) >= 1.5 then
		local ar = snap.ArenaSeasonInfo
		ScriptStorage.Stats.LastArenaActionClock = now
		ScriptStorage.Stats.LastCombatActionClock = now
		if not ScriptStorage.Stats.ArenaSeasonOpened then
			ScriptStorage.Stats.ArenaSeasonOpened = true
			InvokeGameAction("ArenaSeason", "open")
			task.wait(0.15)
		end
		if ar.NeedPvpTeamSave and #snap.BestTeam4 >= 4 then
			InvokeGameAction("TeamSave", ar.PvpSlot, snap.BestTeam4)
			task.wait(0.15)
		end
		local maxSame = tonumber(ar.SamePlayerMax) or 5
		local myPwr = math.max(1, tonumber(pd.Power) or tonumber(snap.Power) or 1)
		local myPts = tonumber(ar.MyPoints) or 0
		local fightsMap = type(ar.FightsTodayMap) == "table" and ar.FightsTodayMap or {}
		local function extractOppArray(resTbl)
			if type(resTbl) ~= "table" then return nil end
			for _, k in ipairs({ "list", "opponents", "opps", "pool", "targets", "rows", "entries" }) do
				if type(resTbl[k]) == "table" and #resTbl[k] > 0 then return resTbl[k] end
			end
			for _, v in pairs(resTbl) do
				if type(v) == "table" and #v > 0 and type(v[1]) == "table" and (v[1].userId ~= nil or v[1].id ~= nil) then
					return v
				end
			end
			return nil
		end
		local function pickBestArenaOpp(oppList)
			if type(oppList) ~= "table" then return nil, false end
			local safeTier, fallbackTier = {}, {}
			for _, opp in ipairs(oppList) do
				if type(opp) == "table" then
					local uid = opp.userId or opp.id
					local fought = tonumber(opp.fought) or tonumber(opp.fights) or tonumber(opp.today) or (uid ~= nil and fightsMap[tostring(uid)]) or 0
					local blocked = (opp.canFight == false) or (opp.locked == true) or (tonumber(opp.left) == 0) or (fought >= maxSame)
					if uid ~= nil and not blocked then
						local oppPwr = tonumber(opp.power) or tonumber(opp.pwr) or 0
						local oppPts = tonumber(opp.points) or tonumber(opp.pts) or tonumber(opp.rating) or 0
						local winPts = tonumber(opp.win) or tonumber(opp.winPts) or math.clamp(math.floor((oppPts - myPts) / 20 + 30 + 0.5), 10, 50)
						local rec = { UserId = uid, Name = tostring(opp.name or uid), Power = oppPwr, WinPts = winPts }
						if oppPwr > 0 and oppPwr <= (myPwr * 0.90) then
							table.insert(safeTier, rec)
						else
							table.insert(fallbackTier, rec)
						end
					end
				end
			end
			if #safeTier > 0 then
				table.sort(safeTier, function(a, b)
					if a.WinPts ~= b.WinPts then return a.WinPts > b.WinPts end
					return a.Power < b.Power
				end)
				return safeTier[1], true
			end
			if #fallbackTier > 0 then
				table.sort(fallbackTier, function(a, b)
					if a.Power ~= b.Power then return a.Power < b.Power end
					return a.WinPts > b.WinPts
				end)
				return fallbackTier[1], false
			end
			return nil, false
		end
		local okFd, fdRes = InvokeGameAction("ArenaSeason", "find")
		if okFd and type(fdRes) == "table" and fdRes.ok ~= false then
			local oppList = extractOppArray(fdRes)
			local bestOpp, isEasy = pickBestArenaOpp(oppList)
			if (not isEasy) and (ar.RefreshesLeft or 0) > 0 then
				local okRf, rfRes = InvokeGameAction("ArenaSeason", "refresh")
				if okRf and type(rfRes) == "table" and rfRes.ok ~= false then
					local rfList = extractOppArray(rfRes)
					local rfOpp = pickBestArenaOpp(rfList)
					if rfOpp then bestOpp = rfOpp end
				end
			end
			if bestOpp then
				ScriptStorage.Stats.ActiveTaskLabel = string.format("Season Arena • vs %s", tostring(bestOpp.Name))
				SetTask(ScriptStorage.Stats.ActiveTaskLabel, "SeasonArena", "Farming Arena Tokens for Weekly Arena Shop")
				InvokeGameAction("ArenaSeason", "fight", bestOpp.UserId)
				return
			else
				DebugLogEvery("arena.noopp", "INFO", "ArenaSeason('find') returned no eligible opponent", 60)
			end
		end
	end

	if Config.Combat.AutoElementalRush and snap and snap.ElemRushTarget and pd.Power >= (snap.ElemRushTarget.MinPower or 350000) then
		local er = snap.ElemRushTarget
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.ActiveElemBossKey = "elem:" .. tostring(er.BossKey)
		if er.AssignSlot and type(er.AssignTeam) == "table" and #er.AssignTeam == 4 then
			SetTask(
				string.format("Assigning Mono-Element Team (Slot #%d) for %s...", er.AssignSlot, er.Name),
				"ElementalRush",
				"Calling TeamSave + Elem('slot') without touching main squad"
			)
			InvokeGameAction("TeamSave", er.AssignSlot, er.AssignTeam)
			task.wait(0.15)
			InvokeGameAction("ElemRushAction", "slot", er.BossKey, er.AssignSlot)
			task.wait(0.15)
		end
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Elemental Rush • %s", tostring(er.Name))
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "ElementalRush", rateSubText)
		InvokeGameAction("ElemRushAction", "start", er.BossKey)
		return
	end

	local raidNeedsPowerFarm = (mode == "Raid") and (not snap or snap.OptimalRaidPlan == nil)

	if mode == "All" then
		local phaseNow = ScriptStorage.Stats.HybridModePhase or "Infinite"
		local targetRaidSec = math.max(90, tonumber(ScriptStorage.Stats.LastInfDuration) or 300)
		local raidAvailable = canPivotRaid and snap ~= nil and snap.OptimalRaidPlan ~= nil
		local nextSt = snap and snap.NextStoryTarget or nil
		local bestRep = snap and snap.BestReplayStoryTarget or nil
		local repIsW2 = (bestRep ~= nil and (tonumber(bestRep.Stage) or 0) >= 46)
		local storyReplayQuota = 0
		if bestRep then
			if pd.Level < 50 then
				storyReplayQuota = 5
			elseif repIsW2 or (snap and snap.AllMainTeamMaxLevel ~= true) then
				storyReplayQuota = 3
			end
		end
		local storyBurstNeeded = (nextSt ~= nil) and (
			(pd.Level < 50)
			or ((tonumber(nextSt.RecPower) or 0) > 0 and pd.Power >= ((tonumber(nextSt.RecPower) or 1) * 1.5))
		)
		if storyBurstNeeded and phaseNow ~= "Story" then
			phaseNow = "Story"
			ScriptStorage.Stats.HybridModePhase = "Story"
			ScriptStorage.Stats.HybridPhaseRuns = 0
		end
		local storyTarget = nextSt or (storyReplayQuota > 0 and bestRep or nil)

		if phaseNow == "Raid" then
			if (not raidAvailable) or ((ScriptStorage.Stats.RaidActiveSeconds or 0) >= targetRaidSec) then
				ScriptStorage.Stats.RaidActiveSeconds = 0
				ScriptStorage.Stats.HybridPhaseRuns = 0
				phaseNow = storyTarget and "Story" or "Infinite"
				ScriptStorage.Stats.HybridModePhase = phaseNow
				if phaseNow == "Infinite" then
					ScriptStorage.Stats.InfActiveSeconds = 0
					ScriptStorage.Stats.InfPeakWave = 0
					ScriptStorage.Stats.InfStallSeconds = 0
				end
			end
		elseif phaseNow == "Story" then
			if (not storyTarget) or ((not nextSt) and (storyReplayQuota <= 0 or (ScriptStorage.Stats.HybridPhaseRuns or 0) >= storyReplayQuota)) then
				ScriptStorage.Stats.HybridPhaseRuns = 0
				ScriptStorage.Stats.InfActiveSeconds = 0
				ScriptStorage.Stats.InfPeakWave = 0
				ScriptStorage.Stats.InfStallSeconds = 0
				phaseNow = "Infinite"
				ScriptStorage.Stats.HybridModePhase = phaseNow
			end
		end

		if phaseNow == "Raid" and raidAvailable then
			local rp = snap.OptimalRaidPlan
			ScriptStorage.Stats.LastCombatActionClock = now
			ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey
			ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId
			local elMin = math.floor((ScriptStorage.Stats.RaidActiveSeconds or 0) / 60)
			local tgMin = math.max(1, math.floor((targetRaidSec + 30) / 60))
			ScriptStorage.Stats.ActiveTaskLabel = string.format("%s • %s [%s] (%dm/%dm)", (rp.BossKey == "krampus") and "Pixelmas Raid" or "Raid Boss", rp.BossName, rp.DiffName, elMin, tgMin)
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "RaidController", rateSubText)
			local raidCmd = (rp.BossKey == "krampus") and "soloWinter" or "create"
			local okCr, resCr = InvokeGameAction("RaidAction", raidCmd, rp.DiffId, rp.BossKey)
			if okCr and type(resCr) == "table" and resCr.ok == true then
				task.wait(0.25)
				InvokeGameAction("RaidAction", "start")
			end
			return
		elseif phaseNow == "Story" and storyTarget then
			local runDisp = math.min(math.max(1, storyReplayQuota), (ScriptStorage.Stats.HybridPhaseRuns or 0) + 1)
			ScriptStorage.Stats.LastCombatActionClock = now
			ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(storyTarget.Stage) .. ":" .. tostring(storyTarget.DiffId)
			ScriptStorage.Stats.ActiveStoryIsStarHunt = (storyTarget.IsEggFarm == true)
			ScriptStorage.Stats.ActiveStoryStarKey = tostring(storyTarget.Stage) .. ":" .. tostring(storyTarget.DiffId)
			ScriptStorage.Stats.ActiveTaskLabel = nextSt
				and string.format("Story Push • %s [%s]", FormatStoryStage(storyTarget.Stage), storyTarget.DiffName)
				or string.format("Story • %s [%s] (%d/%d)", FormatStoryStage(storyTarget.Stage), storyTarget.DiffName, runDisp, math.max(1, storyReplayQuota))
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", rateSubText)
			InvokeGameAction("StoryAction", "start", storyTarget.Stage, storyTarget.DiffId)
			return
		end

		local infSec = math.floor(ScriptStorage.Stats.InfActiveSeconds or 0)
		local infMin = math.floor(infSec / 60)
		local infRemSec = infSec % 60
		local curWDisp = tonumber(pd.CurrentWave) or 1
		local peakWDisp = math.max(curWDisp, tonumber(ScriptStorage.Stats.InfPeakWave) or curWDisp)
		SetTask(
			string.format("Infinite • Wave %d (Peak %d • %dm%02ds)", curWDisp, peakWDisp, infMin, infRemSec),
			"InfiniteWaves",
			rateSubText
		)
		return
	end

	if (mode == "Story" or raidNeedsPowerFarm) and snap and snap.NextStoryTarget then
		local st = snap.NextStoryTarget
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(st.Stage) .. ":" .. tostring(st.DiffId)
		ScriptStorage.Stats.ActiveStoryIsStarHunt = (st.IsEggFarm == true)
		ScriptStorage.Stats.ActiveStoryStarKey = tostring(st.Stage) .. ":" .. tostring(st.DiffId)
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(st.Stage), st.DiffName)
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", rateSubText)
		InvokeGameAction("StoryAction", "start", st.Stage, st.DiffId)
		return
	end

	if mode == "Raid" and snap and snap.OptimalRaidPlan then
		local rp = snap.OptimalRaidPlan
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey
		ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId
		ScriptStorage.Stats.ActiveTaskLabel = string.format("%s • %s [%s]", (rp.BossKey == "krampus") and "Pixelmas Raid" or "Raid Boss", rp.BossName, rp.DiffName)
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "RaidController", rateSubText)
		local raidCmd = (rp.BossKey == "krampus") and "soloWinter" or "create"
		local okCr, resCr = InvokeGameAction("RaidAction", raidCmd, rp.DiffId, rp.BossKey)
		if okCr and type(resCr) == "table" and resCr.ok == true then
			task.wait(0.25)
			InvokeGameAction("RaidAction", "start")
		end
		return
	end

	if (mode == "Story" or raidNeedsPowerFarm) and snap and snap.BestReplayStoryTarget then
		local rpSt = snap.BestReplayStoryTarget
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(rpSt.Stage) .. ":" .. tostring(rpSt.DiffId)
		ScriptStorage.Stats.ActiveStoryIsStarHunt = false
		ScriptStorage.Stats.ActiveStoryStarKey = tostring(rpSt.Stage) .. ":" .. tostring(rpSt.DiffId)
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(rpSt.Stage), rpSt.DiffName)
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", rateSubText)
		InvokeGameAction("StoryAction", "start", rpSt.Stage, rpSt.DiffId)
		return
	end

	local nextMilestone = (pd.Level < 25 and "Lv.25 Trading & Lv.30 Code 50KCCU")
		or (pd.Level < 30 and "Lv.30 Code 50KCCU (+200K Gems)")
		or (pd.Level < 40 and "Lv.40 Code 100KCCU (+300K Gems)")
		or (pd.Level < 50 and "Lv.50 Codes (+450K Gems) & Auction House")
		or (pd.Level < 55 and "Lv.55 Code 310KCCU (+450K Gems)")
		or string.format("Building Team Power (%s / %s) for Raids", FormatNumber(pd.Power), FormatNumber(Config.Combat.MinPowerForRaid))

	SetTask(
		string.format("Infinite • Wave %d", tonumber(pd.CurrentWave) or 1),
		"InfiniteWaves",
		"Next Goal: " .. tostring(nextMilestone)
	)
end

local function GetSafeGuiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end
	local okCore, _ = pcall(function()
		return CoreGui.Name
	end)
	if okCore then
		return CoreGui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function BuildRuntimeUI()
	local guiParent = GetSafeGuiParent()

	SweepDestroyAllLennoxHuds(guiParent)
	pcall(function()
		for _, ch in ipairs(Lighting:GetChildren()) do
			if ch.Name == "LennoxBlur" then
				ch:Destroy()
			end
		end
	end)

	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({
				"rbxassetid://99267143273659",
				"rbxassetid://88430956731908",
				"rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150",
			})
		end)
	end)

	local Icons = {
		ChevronDown = "rbxassetid://10709790948",
		Minus = "rbxassetid://10734896206",
	}

	local Theme = {
		IslandBg = Color3.fromRGB(10, 13, 20),
		DashboardBg = Color3.fromRGB(10, 13, 20),
		DeckBg = Color3.fromRGB(18, 23, 35),
		CardGlow = Color3.fromRGB(26, 34, 52),
		BorderGlass = Color3.fromRGB(48, 62, 88),
		ChampagneGold = Color3.fromRGB(255, 215, 64),
		GoldDark = Color3.fromRGB(218, 155, 0),
		EmeraldMint = Color3.fromRGB(52, 211, 153),
		AmberGold = Color3.fromRGB(251, 191, 36),
		VividPurple = Color3.fromRGB(168, 85, 247),
		CrystalCyan = Color3.fromRGB(56, 189, 248),
		TextPure = Color3.new(1, 1, 1),
		TextSub = Color3.fromRGB(226, 232, 240),
		TextDim = Color3.fromRGB(148, 163, 184),
		ErrorRed = Color3.fromRGB(244, 63, 94),
		Green = Color3.fromRGB(110, 226, 98),
		GreenDeep = Color3.fromRGB(14, 46, 28),
		Button = Color3.fromRGB(34, 165, 84),
		Orange = Color3.fromRGB(251, 146, 60),
		Red = Color3.fromRGB(248, 113, 113),
		Pink = Color3.fromRGB(244, 114, 182),
		FontTitle = Enum.Font.Arcade,
		FontBody = Enum.Font.Arcade,
		FontNumbers = Enum.Font.Arcade,
		SpringExpand = TweenInfo.new(0.48, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		SpringCollapse = TweenInfo.new(0.44, Enum.EasingStyle.Back, Enum.EasingDirection.In),
		SpringBouncy = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		Quick = TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	}

	local uiState = {
		IsOpen = false,
		ActiveTweens = setmetatable({}, { __mode = "k" }),
		CurrentIslandTask = "",
		SubText = nil,
		IslandTransitionId = 0,
		LastIslandTransitionAt = 0,
		LastSubSlideAt = 0,
		StatusColor = Theme.Green,
	}

	local function TweenObj(inst, props, info)
		if uiState.ActiveTweens[inst] then
			uiState.ActiveTweens[inst]:Cancel()
		end
		local tw = TweenService:Create(inst, info or Theme.Quick, props)
		uiState.ActiveTweens[inst] = tw
		tw:Play()
		return tw
	end

	local function OnTweenDone(tw, guardId, callback)
		local conn
		conn = tw.Completed:Connect(function(playbackState)
			conn:Disconnect()
			if playbackState == Enum.PlaybackState.Completed then
				if not guardId or guardId == uiState.IslandTransitionId then
					callback()
				end
			end
		end)
	end

	local function NewUI(className, props)
		local inst = Instance.new(className)
		for k, v in pairs(props) do
			if type(k) ~= "number" then
				inst[k] = v
			else
				v.Parent = inst
			end
		end
		return inst
	end

	local function SetFittedText(label, text, maxSize, minSize, overrideMaxW)
		local str = tostring(text or "")
		label.Text = str
		local measureStr = label.RichText and str:gsub("<[^>]+>", "") or str
		local maxW = math.max(24, tonumber(overrideMaxW) or (label.AbsoluteSize.X > 0 and label.AbsoluteSize.X or label.Size.X.Offset))
		for sz = maxSize, minSize, -1 do
			if TextService:GetTextSize(measureStr, sz, label.Font, Vector2.new(2000, 60)).X <= maxW then
				label.TextSize = sz
				return
			end
		end
		label.TextSize = minSize
	end

	local ScreenGui = NewUI("ScreenGui", {
		Name = "Lennox_HUD",
		Parent = guiParent,
		DisplayOrder = 999999,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	local BlurEffect = NewUI("BlurEffect", {
		Name = "LennoxBlur",
		Parent = Lighting,
		Size = 0,
	})

	local BoostFpsBackdrop = NewUI("Frame", {
		Name = "BoostFpsBackdrop",
		Parent = ScreenGui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(7, 9, 15),
		Visible = (Config.BlackScreen == true),
		ZIndex = 5,
	})
	NewUI("TextLabel", {
		Parent = BoostFpsBackdrop,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(480, 22),
		BackgroundTransparency = 1,
		Font = Theme.FontBody,
		TextSize = 13,
		TextColor3 = Theme.TextDim,
		Text = "LENNOX BlackScreen Active (3D & Background Rendering Disabled)",
		ZIndex = 6,
	})

	local BlurDimOverlay = NewUI("Frame", {
		Name = "BlurDimOverlay",
		Parent = ScreenGui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 10, 18),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 40,
	})

	local logoSize = 56
	local logoBaseSize = UDim2.fromOffset(logoSize, logoSize)

	local LogoToggleBtn = NewUI("TextButton", {
		Name = "LennoxLogoIcon",
		Parent = ScreenGui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 42),
		Size = logoBaseSize,
		BackgroundColor3 = Theme.IslandBg,
		BackgroundTransparency = 0,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 90,
		NewUI("UICorner", { CornerRadius = UDim.new(0, 14) }),
	})
	local LogoToggleScale = NewUI("UIScale", { Parent = LogoToggleBtn, Scale = 1 })
	local LogoToggleStroke = NewUI("UIStroke", {
		Parent = LogoToggleBtn,
		Color = Color3.new(1, 1, 1),
		Thickness = 1.8,
		Transparency = 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	local LogoToggleGradient = NewUI("UIGradient", {
		Parent = LogoToggleStroke,
		Rotation = 45,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Green),
			ColorSequenceKeypoint.new(0.5, Theme.EmeraldMint),
			ColorSequenceKeypoint.new(1, Theme.Green),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 0.25),
		}),
		Offset = Vector2.new(0.6, 0),
	})
	NewUI("ImageLabel", {
		Parent = LogoToggleBtn,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(50, 50),
		BackgroundTransparency = 1,
		Image = "rbxassetid://99267143273659",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 91,
		NewUI("UICorner", { CornerRadius = UDim.new(0, 12) }),
	})

	local dashboardOpenPos = UDim2.new(0.5, 0, 0.5, 0)

	local Dashboard = NewUI("Frame", {
		Name = "Dashboard",
		Parent = ScreenGui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = dashboardOpenPos,
		Size = UDim2.fromOffset(640, 470),
		BackgroundColor3 = Theme.DashboardBg,
		BackgroundTransparency = 0,
		Active = true,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 50,
	})
	local DashboardScale = NewUI("UIScale", { Parent = Dashboard, Scale = 1 })
	local DashboardCorner = NewUI("UICorner", { Parent = Dashboard, CornerRadius = UDim.new(0, 24) })

	local DashboardStroke = NewUI("UIStroke", {
		Parent = Dashboard,
		Color = Color3.new(1, 1, 1),
		Thickness = 1.6,
		Transparency = 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	NewUI("UIGradient", {
		Parent = DashboardStroke,
		Rotation = 45,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Green),
			ColorSequenceKeypoint.new(0.5, Theme.Green),
			ColorSequenceKeypoint.new(1, Theme.Green),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0),
		}),
	})

	local uiConns = {}
	local function UpdateViewportScale()
		local cam = workspace.CurrentCamera
		local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
		DashboardScale.Scale = math.clamp(math.min(vp.X / 700, vp.Y / 540), 0.5, 1)
		LogoToggleScale.Scale = math.clamp(math.min(vp.X / 700, vp.Y / 540), 0.72, 1)
	end
	if workspace.CurrentCamera then
		table.insert(uiConns, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(UpdateViewportScale))
	end
	UpdateViewportScale()

	local DragZone = NewUI("Frame", {
		Parent = Dashboard,
		Size = UDim2.new(1, -190, 0, 64),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 52,
	})
	NewUI("ImageLabel", {
		Parent = Dashboard,
		Position = UDim2.fromOffset(14, 7),
		Size = UDim2.fromOffset(296, 56),
		BackgroundTransparency = 1,
		Image = "rbxassetid://88430956731908",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 51,
	})

	local PulseRing = NewUI("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 18, 0.5, 0),
		Size = UDim2.fromOffset(9, 9),
		BackgroundColor3 = Theme.Green,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 53,
		NewUI("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	local StatusDot = NewUI("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 18, 0.5, 0),
		Size = UDim2.fromOffset(9, 9),
		BackgroundColor3 = Theme.Green,
		BorderSizePixel = 0,
		ZIndex = 55,
		NewUI("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	local KaitunPillBtn = NewUI("Frame", {
		Parent = Dashboard,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -56, 0, 16),
		Size = UDim2.fromOffset(104, 30),
		BackgroundColor3 = Theme.GreenDeep,
		ZIndex = 53,
		NewUI("UICorner", { CornerRadius = UDim.new(0, 8) }),
		NewUI("UIStroke", { Color = Theme.Green, Thickness = 1.4, Transparency = 0.25 }),
		PulseRing,
		StatusDot,
	})
	local KaitunPillLabel = NewUI("TextLabel", {
		Parent = KaitunPillBtn,
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -34, 1, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "Kaitun",
		TextColor3 = Theme.Green,
		TextSize = 15,
		ZIndex = 54,
	})
	SetFittedText(KaitunPillLabel, "Kaitun", 15, 9, 70)

	local MinimizeBtn = NewUI("TextButton", {
		Parent = Dashboard,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Theme.DeckBg,
		BackgroundTransparency = 0.2,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 54,
		NewUI("UICorner", { CornerRadius = UDim.new(1, 0) }),
		NewUI("UIStroke", { Color = Theme.BorderGlass, Thickness = 1, Transparency = 0.4 }),
		NewUI("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			BackgroundTransparency = 1,
			Image = Icons.Minus,
			ImageColor3 = Theme.TextPure,
			ZIndex = 55,
		}),
	})
	MinimizeBtn.MouseEnter:Connect(function()
		TweenObj(MinimizeBtn, { BackgroundColor3 = Theme.GoldDark }, Theme.Quick)
	end)
	MinimizeBtn.MouseLeave:Connect(function()
		TweenObj(MinimizeBtn, { BackgroundColor3 = Theme.DeckBg }, Theme.Quick)
	end)

	local isDragging, dragInput, dragStartPos, frameStartPos = false, nil, nil, nil
	DragZone.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = true
			dragStartPos = input.Position
			frameStartPos = Dashboard.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					isDragging = false
				end
			end)
		end
	end)
	DragZone.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)
	table.insert(uiConns, UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and isDragging and uiState.IsOpen then
			local delta = input.Position - dragStartPos
			Dashboard.Position = UDim2.new(frameStartPos.X.Scale, frameStartPos.X.Offset + delta.X, frameStartPos.Y.Scale, frameStartPos.Y.Offset + delta.Y)
			dashboardOpenPos = Dashboard.Position
		end
	end))

	local function CreateGlassCard(parent, pos, size, topColor, bottomRightColor)
		local strokeSeq
		local strokeRot = 45
		if bottomRightColor then
			strokeSeq = ColorSequence.new({
				ColorSequenceKeypoint.new(0, topColor),
				ColorSequenceKeypoint.new(0.5, Theme.BorderGlass),
				ColorSequenceKeypoint.new(1, bottomRightColor),
			})
			strokeRot = math.deg(math.atan2(size.X.Offset, size.Y.Offset))
		else
			strokeSeq = ColorSequence.new({
				ColorSequenceKeypoint.new(0, topColor),
				ColorSequenceKeypoint.new(1, Theme.BorderGlass),
			})
		end

		local card = NewUI("Frame", {
			Parent = parent,
			Position = pos,
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.4,
			ZIndex = 52,
			NewUI("UICorner", { CornerRadius = UDim.new(0, 12) }),
			NewUI("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Theme.CardGlow),
					ColorSequenceKeypoint.new(1, Theme.DeckBg),
				}),
			}),
		})
		local st = NewUI("UIStroke", {
			Name = "Stroke",
			Parent = card,
			Color = Color3.new(1, 1, 1),
			Thickness = 1.1,
			Transparency = 0.4,
		})
		NewUI("UIGradient", {
			Parent = st,
			Color = strokeSeq,
			Rotation = strokeRot,
		})
		return card
	end

	local AccountRow = CreateGlassCard(Dashboard, UDim2.fromOffset(14, 68), UDim2.fromOffset(612, 36), Theme.BorderGlass)
	NewUI("ImageLabel", {
		Parent = AccountRow,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150",
		ZIndex = 53,
		NewUI("UICorner", { CornerRadius = UDim.new(1, 0) }),
		NewUI("UIStroke", { Color = Theme.ChampagneGold, Thickness = 1, Transparency = 0.5 }),
	})
	local AccountNameLbl = NewUI("TextLabel", {
		Parent = AccountRow,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(0, 225, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		Text = tostring(LocalPlayer.DisplayName) .. " - @" .. tostring(LocalPlayer.Name),
		TextColor3 = Theme.TextPure,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 53,
	})
	SetFittedText(AccountNameLbl, AccountNameLbl.Text, 14, 9, 225)
	local LiveTimeLabel = NewUI("TextLabel", {
		Parent = AccountRow,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.new(0, 330, 1, 0),
		BackgroundTransparency = 1,
		Font = Theme.FontBody,
		Text = "Session: 00h 00m 00s | Total: 00h 00m 00s",
		TextColor3 = Theme.Green,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 53,
	})

	local MainTaskCard = CreateGlassCard(Dashboard, UDim2.fromOffset(14, 112), UDim2.fromOffset(302, 62), Theme.Green, Theme.EmeraldMint)
	local taskBadgeW = TextService:GetTextSize("TASK", 12, Theme.FontTitle, Vector2.new(200, 20)).X + 18
	local MainTaskBadge = NewUI("Frame", {
		Parent = MainTaskCard,
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(taskBadgeW, 18),
		BackgroundColor3 = Theme.GreenDeep,
		BackgroundTransparency = 0.3,
		ZIndex = 53,
		NewUI("UICorner", { CornerRadius = UDim.new(1, 0) }),
		NewUI("UIStroke", { Color = Theme.Green, Thickness = 1, Transparency = 0.4 }),
	})
	NewUI("TextLabel", {
		Parent = MainTaskBadge,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "TASK",
		TextColor3 = Theme.Green,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 54,
	})
	local taskTextW = 282
	local MainTaskBodyLabel = NewUI("TextLabel", {
		Parent = MainTaskCard,
		Position = UDim2.fromOffset(10, 31),
		Size = UDim2.fromOffset(taskTextW, 25),
		BackgroundTransparency = 1,
		Font = Theme.FontBody,
		Text = "Initializing...",
		TextColor3 = Theme.TextPure,
		TextSize = 16,
		TextTruncate = Enum.TextTruncate.AtEnd,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 53,
	})
	MainTaskCard.MouseEnter:Connect(function()
		TweenObj(MainTaskCard, { BackgroundTransparency = 0.28 }, Theme.Quick)
	end)
	MainTaskCard.MouseLeave:Connect(function()
		TweenObj(MainTaskCard, { BackgroundTransparency = 0.4 }, Theme.Quick)
	end)

	local function CreateMetricCard(parent, pos, size, accentColor, titleText, initVal, badgeText, iconSlotName)
		local box = CreateGlassCard(parent, pos, size, accentColor)
		local w = size.X.Offset
		local padX = 8
		local icSz = 26
		local gap = 7
		local textX = padX + icSz + gap
		local baseW = math.max(36, w - textX - padX)

		local spriteImg = NewUI("ImageLabel", {
			Parent = box,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, padX, 0.5, 0),
			Size = UDim2.fromOffset(icSz, icSz),
			BackgroundTransparency = 1,
			Image = "",
			ScaleType = Enum.ScaleType.Fit,
			Visible = false,
			ZIndex = 54,
		})
		local badgeLbl = NewUI("TextLabel", {
			Parent = box,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, padX, 0.5, 0),
			Size = UDim2.fromOffset(icSz, icSz),
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = badgeText or "",
			TextColor3 = accentColor,
			TextSize = 12,
			ZIndex = 53,
		})

		local titleMax = 14
		local titleLbl = NewUI("TextLabel", {
			Parent = box,
			Position = UDim2.fromOffset(textX, 11),
			Size = UDim2.fromOffset(baseW, 15),
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = titleText,
			TextColor3 = accentColor,
			TextSize = titleMax,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 53,
		})
		SetFittedText(titleLbl, titleText, titleMax, 8, baseW)

		local valMax = 21
		local valLbl = NewUI("TextLabel", {
			Parent = box,
			Position = UDim2.fromOffset(textX, 29),
			Size = UDim2.fromOffset(baseW, 22),
			BackgroundTransparency = 1,
			Font = Theme.FontNumbers,
			Text = initVal,
			TextColor3 = Theme.TextPure,
			TextSize = valMax,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 53,
		})

		box.MouseEnter:Connect(function()
			TweenObj(box, { BackgroundTransparency = 0.28 }, Theme.Quick)
		end)
		box.MouseLeave:Connect(function()
			TweenObj(box, { BackgroundTransparency = 0.4 }, Theme.Quick)
		end)

		return {
			Box = box,
			Title = titleLbl,
			Value = valLbl,
			Badge = badgeLbl,
			Sprite = spriteImg,
			IconSlot = iconSlotName,
			BaseW = baseW,
			ValMax = valMax,
			ValMin = 9,
		}
	end

	local SilverOre = Color3.fromRGB(186, 200, 220)
	local LevelMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 112), UDim2.fromOffset(147, 62), Theme.Green, "LEVEL", "1", "LV", "level")
	local PowerMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 112), UDim2.fromOffset(147, 62), Theme.Orange, "TEAM POWER", "0", "PW", "power")
	local GemsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(14, 182), UDim2.fromOffset(147, 62), Theme.CrystalCyan, "GEMS", "0", "GM", "gems")
	local OreMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(169, 182), UDim2.fromOffset(147, 62), SilverOre, "ORE", "0", "OR", "ore")
	local StoryMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 182), UDim2.fromOffset(147, 62), Theme.ErrorRed, "STORY", "1-1", "ST", "story")
	local WaveMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 182), UDim2.fromOffset(147, 62), Theme.VividPurple, "BEST WAVE", "0", "WV", "wave")
	local ScrollsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(14, 252), UDim2.fromOffset(147, 62), Theme.Orange, "SCROLLS L/M/S", "0/0/0", "SC", "scrolls")
	local EggsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(169, 252), UDim2.fromOffset(147, 62), Theme.ChampagneGold, "EGGS P/B/W", "0/0/0", "EG", "eggs")
	local MythicMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 252), UDim2.fromOffset(147, 62), Theme.Red, "MYTHIC TOKENS", "0", "MT", "mythic")
	local CrestsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 252), UDim2.fromOffset(147, 62), Theme.AmberGold, "CREST TOKENS", "0", "CR", "crests")

	local InventoryCard = CreateGlassCard(Dashboard, UDim2.fromOffset(14, 322), UDim2.fromOffset(612, 108), Theme.BorderGlass)
	InventoryCard.ClipsDescendants = true
	local bagTextW = TextService:GetTextSize("BAG", 15, Theme.FontTitle, Vector2.new(200, 24)).X
	local bagIconSz = 18
	local bagHdrGap = 6
	local bagHdrGroup = NewUI("Frame", {
		Parent = InventoryCard,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(bagIconSz + bagHdrGap + bagTextW, 19),
		BackgroundTransparency = 1,
		ZIndex = 53,
	})
	local BagHeaderIcon = NewUI("ImageLabel", {
		Parent = bagHdrGroup,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(bagIconSz, bagIconSz),
		BackgroundTransparency = 1,
		Image = ICON_SPRITES.bag.AssetId,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 54,
	})
	pcall(function()
		BagHeaderIcon.ResampleMode = Enum.ResamplerMode.Pixelated
	end)
	NewUI("TextLabel", {
		Parent = bagHdrGroup,
		Position = UDim2.fromOffset(bagIconSz + bagHdrGap, 0),
		Size = UDim2.fromOffset(bagTextW, 19),
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "BAG",
		TextColor3 = Theme.TextPure,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 54,
	})
	NewUI("Frame", {
		Parent = InventoryCard,
		Position = UDim2.fromOffset(12, 25),
		Size = UDim2.fromOffset(588, 1),
		BackgroundColor3 = Theme.BorderGlass,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 53,
	})

	local function CreateInventoryColumn(colX, colW, headerColor, initHeader)
		local colFrame = NewUI("Frame", {
			Parent = InventoryCard,
			Position = UDim2.fromOffset(colX, 30),
			Size = UDim2.fromOffset(colW, 72),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 53,
		})
		local hdrLbl = NewUI("TextLabel", {
			Parent = colFrame,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.fromOffset(colW, 16),
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = initHeader,
			TextColor3 = headerColor,
			TextSize = 14,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 54,
		})
		local bodyLbl = NewUI("TextLabel", {
			Parent = colFrame,
			Position = UDim2.fromOffset(0, 17),
			Size = UDim2.fromOffset(colW, 55),
			BackgroundTransparency = 1,
			Font = Theme.FontBody,
			Text = "None",
			TextColor3 = Theme.TextSub,
			TextSize = 12,
			LineHeight = 1.18,
			RichText = true,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 54,
		})
		return { Header = hdrLbl, Body = bodyLbl, Width = colW }
	end

	local InvHeroesCol = CreateInventoryColumn(12, 188, Theme.EmeraldMint, "HEROES (0)")
	local InvPetsCol = CreateInventoryColumn(212, 188, Theme.AmberGold, "PETS (0)")
	local InvGearCol = CreateInventoryColumn(412, 188, Theme.VividPurple, "GEAR (0)")

	for _, divX in ipairs({ 206, 406 }) do
		NewUI("Frame", {
			Parent = InventoryCard,
			Position = UDim2.fromOffset(divX, 31),
			Size = UDim2.fromOffset(1, 68),
			BackgroundColor3 = Theme.BorderGlass,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 53,
		})
	end

	local FooterLeftBox = NewUI("Frame", {
		Parent = Dashboard,
		Position = UDim2.fromOffset(8, 431),
		Size = UDim2.fromOffset(140, 35),
		BackgroundTransparency = 1,
		ZIndex = 53,
	})
	local FooterBrandTop = NewUI("TextLabel", {
		Parent = FooterLeftBox,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(104, 18),
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		Text = "Lennox Hub",
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeColor3 = Color3.fromRGB(10, 48, 24),
		TextStrokeTransparency = 0.55,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 53,
		NewUI("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(174, 255, 126)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(121, 231, 103)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(46, 200, 94)),
			}),
		}),
	})
	local FooterBrandBottom = NewUI("TextLabel", {
		Parent = FooterLeftBox,
		Position = UDim2.fromOffset(63, 15),
		Size = UDim2.fromOffset(76, 19),
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		Text = "The Bros",
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeColor3 = Color3.fromRGB(10, 48, 24),
		TextStrokeTransparency = 0.55,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 53,
		NewUI("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(109, 226, 98)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(51, 202, 94)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 162, 74)),
			}),
		}),
	})
	SetFittedText(FooterBrandTop, "Lennox Hub", 18, 10, 104)
	SetFittedText(FooterBrandBottom, "The Bros", 18, 10, 76)

	local SessionStatsBar = CreateGlassCard(Dashboard, UDim2.fromOffset(148, 438), UDim2.fromOffset(344, 24), Theme.BorderGlass)
	local statsCorner = SessionStatsBar:FindFirstChildOfClass("UICorner")
	if statsCorner then
		statsCorner.CornerRadius = UDim.new(0, 7)
	end
	local SessionStatsLabel = NewUI("TextLabel", {
		Parent = SessionStatsBar,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.fromOffset(332, 24),
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "SUMMONS 0 • WINS 0 • LOSSES 0 • DROPS 0",
		TextColor3 = Theme.TextDim,
		TextSize = 8,
		RichText = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 53,
	})

	local copyTextDefault = "Press me to copy bug"
	local CopyLogBtn = NewUI("TextButton", {
		Parent = Dashboard,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 439),
		Size = UDim2.fromOffset(128, 22),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = Enum.Font.FredokaOne,
		Text = copyTextDefault,
		TextColor3 = Theme.Green,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 54,
	})
	SetFittedText(CopyLogBtn, copyTextDefault, 12, 8, 128)
	CopyLogBtn.MouseButton1Click:Connect(function()
		local ok = CopyLogsToClipboard()
		SetFittedText(CopyLogBtn, ok and "Copied!" or "Copy failed", 12, 8, 128)
		task.delay(1.5, function()
			if CopyLogBtn and CopyLogBtn.Parent then
				SetFittedText(CopyLogBtn, copyTextDefault, 12, 8, 128)
			end
		end)
	end)

	local function PulseStatusDot(color)
		PulseRing.BackgroundColor3 = color or StatusDot.BackgroundColor3
		PulseRing.Size = UDim2.fromOffset(9, 9)
		PulseRing.BackgroundTransparency = 0.35
		TweenObj(PulseRing, { Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1 }, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	end

	local function SweepLogoBorder()
		LogoToggleGradient.Offset = Vector2.new(-0.6, 0)
		TweenObj(LogoToggleGradient, { Offset = Vector2.new(0.6, 0) }, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end

	local function ApplyOpenVisualOptimization(dashboardOpen)
		local shouldCut3D = dashboardOpen or (Config.BlackScreen == true)
		local shouldCutLayer = shouldCut3D or (Config.BoostFps == true)
		pcall(function()
			RunService:Set3dRenderingEnabled(not shouldCut3D)
		end)
		pcall(function()
			local pgui = LocalPlayer:FindFirstChild("PlayerGui")
			local rb = pgui and pgui:FindFirstChild("RollBrawl")
			local cutLayer = rb and rb:FindFirstChild("CutLayer")
			if cutLayer and cutLayer:IsA("GuiObject") then
				cutLayer.Visible = not shouldCutLayer
			end
		end)
	end

	local function SetDashboardOpen(isOpen)
		uiState.IsOpen = isOpen
		local ratio = LogoToggleScale.Scale / math.max(DashboardScale.Scale, 0.01)
		local collapsedDashSize = UDim2.fromOffset(logoSize * ratio, logoSize * ratio)
		local iconPos = LogoToggleBtn.Position
		local smoothInfo = TweenInfo.new(0.36, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

		if isOpen then
			LogoToggleBtn.Visible = false
			BlurDimOverlay.Visible = true
			Dashboard.Visible = true
			Dashboard.Position = iconPos
			Dashboard.Size = collapsedDashSize
			DashboardCorner.CornerRadius = UDim.new(0, 14)

			PulseStatusDot(Theme.Button)
			TweenObj(Dashboard, { Position = dashboardOpenPos, Size = UDim2.fromOffset(640, 470) }, smoothInfo)
			TweenObj(DashboardCorner, { CornerRadius = UDim.new(0, 24) }, smoothInfo)
			TweenObj(BlurEffect, { Size = 22 }, smoothInfo)
			TweenObj(BlurDimOverlay, { BackgroundTransparency = 0.34 }, smoothInfo)
			ApplyOpenVisualOptimization(true)
		else
			local closeTw = TweenObj(Dashboard, { Position = iconPos, Size = collapsedDashSize }, smoothInfo)
			TweenObj(DashboardCorner, { CornerRadius = UDim.new(0, 14) }, smoothInfo)
			TweenObj(BlurEffect, { Size = 0 }, smoothInfo)
			local dimOutTw = TweenObj(BlurDimOverlay, { BackgroundTransparency = 1 }, smoothInfo)
			ApplyOpenVisualOptimization(false)

			OnTweenDone(dimOutTw, nil, function()
				if not uiState.IsOpen then
					BlurDimOverlay.Visible = false
				end
			end)
			OnTweenDone(closeTw, nil, function()
				if not uiState.IsOpen then
					Dashboard.Visible = false
					LogoToggleBtn.Size = UDim2.fromOffset(logoSize - 10, logoSize - 10)
					LogoToggleBtn.Visible = true
					TweenObj(LogoToggleBtn, { Size = logoBaseSize }, Theme.SpringBouncy)
					SweepLogoBorder()
				end
			end)
		end
	end

	local function ToggleDashboard(forceState)
		if forceState == nil then
			SetDashboardOpen(not uiState.IsOpen)
		else
			SetDashboardOpen(forceState)
		end
	end

	local logoDragging, logoMoved, logoDragStart, logoStartPos = false, false, nil, nil
	LogoToggleBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			logoDragging = true
			logoMoved = false
			logoDragStart = input.Position
			logoStartPos = LogoToggleBtn.Position
			TweenObj(LogoToggleBtn, { Size = UDim2.fromOffset(logoSize - 6, logoSize - 6) }, Theme.Quick)
		end
	end)
	table.insert(
		uiConns,
		UserInputService.InputChanged:Connect(function(input)
			if logoDragging and LogoToggleBtn.Parent and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - logoDragStart
				if math.abs(delta.X) > 6 or math.abs(delta.Y) > 6 then
					logoMoved = true
				end
				if logoMoved then
					LogoToggleBtn.Position = UDim2.new(logoStartPos.X.Scale, logoStartPos.X.Offset + delta.X, logoStartPos.Y.Scale, logoStartPos.Y.Offset + delta.Y)
				end
			end
		end)
	)
	table.insert(
		uiConns,
		UserInputService.InputEnded:Connect(function(input)
			if logoDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				logoDragging = false
				if LogoToggleBtn.Parent then
					TweenObj(LogoToggleBtn, { Size = logoBaseSize }, Theme.SpringBouncy)
				end
				if not logoMoved then
					ToggleDashboard(true)
				end
			end
		end)
	)
	LogoToggleBtn.MouseEnter:Connect(function()
		if not logoDragging then
			TweenObj(LogoToggleBtn, { Size = UDim2.fromOffset(logoSize + 4, logoSize + 4) }, Theme.Quick)
			SweepLogoBorder()
		end
	end)
	LogoToggleBtn.MouseLeave:Connect(function()
		if not logoDragging then
			TweenObj(LogoToggleBtn, { Size = logoBaseSize }, Theme.Quick)
		end
	end)
	MinimizeBtn.MouseButton1Click:Connect(function()
		ToggleDashboard(false)
	end)

	task.defer(function()
		SetDashboardOpen(true)
	end)

	local function ApplySpriteInfo(imgLabel, spriteInfo, fallbackKey)
		local assetId = nil
		local rx, ry, rw, rh = 0, 0, 0, 0
		if type(spriteInfo) == "table" and type(spriteInfo.AssetId) == "string" and #spriteInfo.AssetId > 0 then
			assetId = spriteInfo.AssetId
			rx = tonumber(spriteInfo.RectOffsetX) or 0
			ry = tonumber(spriteInfo.RectOffsetY) or 0
			rw = tonumber(spriteInfo.RectSizeX) or 0
			rh = tonumber(spriteInfo.RectSizeY) or 0
		elseif fallbackKey then
			assetId = GetGameSpriteAsset(fallbackKey)
		end
		if assetId and #assetId > 0 then
			imgLabel.Image = assetId
			imgLabel.ImageRectOffset = Vector2.new(rx, ry)
			imgLabel.ImageRectSize = Vector2.new(rw, rh)
			pcall(function()
				imgLabel.ResampleMode = Enum.ResamplerMode.Pixelated
			end)
			return true
		end
		return false
	end

	local function UpdateMetricCard(card, textVal)
		SetFittedText(card.Value, textVal, card.ValMax, card.ValMin, card.BaseW)

		local sp = ScriptStorage.IconSprites and ScriptStorage.IconSprites[card.IconSlot] or nil
		if sp and ApplySpriteInfo(card.Sprite, sp, nil) then
			card.Sprite.Visible = true
			card.Badge.Visible = false
		else
			card.Sprite.Visible = false
			card.Badge.Visible = true
		end
	end

	local INV_RARITY_ORDER = {
		{ Tag = "DIV", Color = "#FFD740" },
		{ Tag = "SEC", Color = "#F472B6" },
		{ Tag = "LIM", Color = "#38BDF8" },
	}
	local function UpdateInventoryColumn(colUI, titlePrefix, entries)
		local total = 0
		local buckets = { DIV = {}, SEC = {}, LIM = {} }
		if type(entries) == "table" then
			for _, it in ipairs(entries) do
				if type(it) == "table" and it.Name then
					local cnt = math.max(1, math.floor(tonumber(it.Count) or 1))
					total = total + cnt
					local tag = string.upper(tostring(it.Rarity or "SEC"))
					if not buckets[tag] then
						tag = "SEC"
					end
					local label = (cnt > 1) and string.format("%s x%d", tostring(it.Name), cnt) or tostring(it.Name)
					table.insert(buckets[tag], label)
				end
			end
		end
		SetFittedText(colUI.Header, string.format("%s (%s)", titlePrefix, FormatNumber(total)), 14, 9, colUI.Width or 190)
		if total == 0 then
			colUI.Body.Text = "<font color=\"#64748B\">None</font>"
			return
		end
		local linesOut = {}
		for _, spec in ipairs(INV_RARITY_ORDER) do
			local list = buckets[spec.Tag]
			if #list > 0 then
				table.insert(linesOut, string.format("<font color=\"%s\">[%s]</font> %s", spec.Color, spec.Tag, table.concat(list, ", ")))
			end
		end
		colUI.Body.Text = table.concat(linesOut, "\n")
	end

	local function SyncRuntimeUI()
		local pd = ScriptStorage.PlayerData
		local st = ScriptStorage.Stats or {}
		local snap = ScriptStorage.LiveSnapshot
		local sessSec = TimeTracker:GetSessionSeconds()
		local totalSec = TimeTracker:GetTotalAccountSeconds(pd.InGamePlaytime)

		SetFittedText(LiveTimeLabel, string.format("Session: %s | Total: %s", FormatClock(sessSec), FormatClock(totalSec)), 14, 8, 330)

		local rawTask = tostring(ScriptStorage.CurrentTask or "Idle")
		local firstLine = rawTask:gsub("<[^>]+>", ""):match("^[^\n]+") or rawTask
		SetFittedText(MainTaskBodyLabel, firstLine, 17, 9, taskTextW)

		local gemsNow = tonumber(pd.Gems) or 0
		local oreNow = tonumber(pd.Ore) or 0
		local crestsNow = tonumber(pd.CrestTokens) or 0
		local mythicNow = tonumber(pd.MythicTokens or (snap and snap.MythicTokens)) or 0
		local powerNow = tonumber(pd.Power) or 0
		local levelNow = tonumber(pd.Level) or 1
		local bestWaveNow = tonumber(pd.BestWave) or 0
		local scrollsTbl = pd.Scrolls or (snap and snap.Scrolls) or {}

		UpdateMetricCard(StoryMetric, tostring(pd.BestStoryText or "1-1"))
		UpdateMetricCard(WaveMetric, FormatNumber(bestWaveNow))
		UpdateMetricCard(LevelMetric, FormatNumber(levelNow))
		UpdateMetricCard(PowerMetric, FormatNumber(powerNow))
		UpdateMetricCard(GemsMetric, FormatNumber(gemsNow))
		UpdateMetricCard(OreMetric, FormatNumber(oreNow))
		UpdateMetricCard(ScrollsMetric, string.format("%d/%d/%d", tonumber(scrollsTbl.l) or 0, tonumber(scrollsTbl.m) or 0, tonumber(scrollsTbl.s) or 0))
		UpdateMetricCard(EggsMetric, string.format("%d/%d/%d", tonumber(ScriptStorage.PetEggsCount) or 0, tonumber(ScriptStorage.BeastEggsCount) or 0, tonumber(ScriptStorage.WinterEggsCount) or 0))
		UpdateMetricCard(MythicMetric, FormatNumber(mythicNow))
		UpdateMetricCard(CrestsMetric, FormatNumber(crestsNow))

		local inv = ScriptStorage.InventorySummary or {}
		UpdateInventoryColumn(InvHeroesCol, "HEROES", inv.Heroes)
		UpdateInventoryColumn(InvPetsCol, "PETS", inv.Pets)
		UpdateInventoryColumn(InvGearCol, "GEAR", inv.Gear)

		local low = firstLine:lower()
		local accent = Theme.Green
		if low:find("fell") or low:find("error") or low:find("paused") or low:find("defeat") then
			accent = Theme.ErrorRed
		elseif low:find("raid") or low:find("boss") or low:find("secret") or low:find("rush") then
			accent = Theme.VividPurple
		elseif low:find("tutorial") or low:find("summon") or low:find("code") then
			accent = Theme.AmberGold
		end
		StatusDot.BackgroundColor3 = accent

		local statsRich = string.format(
			"SUMMONS <font color=\"#FFFFFF\">%s</font> • WINS <font color=\"#6EE262\">%s</font> • LOSSES <font color=\"#F87171\">%s</font> • DROPS <font color=\"#FFD740\">%s</font>",
			FormatNumber(st.SummonsDone or 0),
			FormatNumber(st.Wins or 0),
			FormatNumber(st.Losses or 0),
			FormatNumber(#ScriptStorage.RareDropsSession)
		)
		SetFittedText(SessionStatsLabel, statsRich, 13, 6, 332)
	end

	return {
		ScreenGui = ScreenGui,
		BlurEffect = BlurEffect,
		ToggleUI = ToggleDashboard,
		SyncRuntimeUI = SyncRuntimeUI,
		RestoreRendering = function()
			for _, c in ipairs(uiConns) do
				pcall(function()
					c:Disconnect()
				end)
			end
			table.clear(uiConns)
			pcall(function()
				RunService:Set3dRenderingEnabled(true)
			end)
			pcall(function()
				local pgui = LocalPlayer:FindFirstChild("PlayerGui")
				local rb = pgui and pgui:FindFirstChild("RollBrawl")
				local cutLayer = rb and rb:FindFirstChild("CutLayer")
				if cutLayer and cutLayer:IsA("GuiObject") then
					cutLayer.Visible = true
				end
			end)
			if BlurEffect and BlurEffect.Parent then
				BlurEffect:Destroy()
			end
		end,
	}
end

local function ApplyBloxStyleBoostFps(connBucket)
	if Config.BlackScreen then
		pcall(function()
			RunService:Set3dRenderingEnabled(false)
		end)
	end

	local muteAllAudio = (Config.BoostFps == true) or (Config._LegacyMuteSFX == true)
	local function silenceSoundInst(inst)
		if inst:IsA("Sound") then
			pcall(function()
				inst.Volume = 0
				inst.Playing = false
				inst:Stop()
			end)
		elseif inst:IsA("SoundGroup") then
			pcall(function()
				inst.Volume = 0
			end)
		end
	end

	if muteAllAudio then
		for _, root in ipairs({ ReplicatedStorage, SoundService, workspace, LocalPlayer:FindFirstChild("PlayerGui") }) do
			if root then
				pcall(function()
					for _, inst in ipairs(root:GetDescendants()) do
						silenceSoundInst(inst)
					end
				end)
				if type(connBucket) == "table" then
					table.insert(connBucket, root.DescendantAdded:Connect(silenceSoundInst))
				end
			end
		end
	end

	if not Config.BoostFps then
		return
	end

	pcall(function()
		Lighting.GlobalShadows = false
		Lighting.FogEnd = 9000000000
		Lighting.FogStart = 9000000000
		Lighting.Brightness = 0
		Lighting.EnvironmentDiffuseScale = 0
		Lighting.EnvironmentSpecularScale = 0
		if typeof(sethiddenproperty) == "function" then
			pcall(sethiddenproperty, Lighting, "Technology", Enum.Technology.Compatibility)
		end
	end)
	pcall(function()
		settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		settings().Rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04
	end)
	pcall(function()
		local terrain = workspace.Terrain
		if terrain then
			terrain.WaterWaveSize = 0
			terrain.WaterWaveSpeed = 0
			terrain.WaterReflectance = 0
			terrain.WaterTransparency = 0
			terrain.Decoration = false
		end
	end)
	for _, desc in ipairs(Lighting:GetDescendants()) do
		pcall(function()
			if desc.Name == "LennoxBlur" then
				return
			end
			if desc:IsA("Atmosphere") then
				desc.Density = 0
				desc.Glare = 0
				desc.Haze = 0
			elseif desc:IsA("Clouds") or desc:IsA("PostEffect") or desc:IsA("Sky") then
				if desc:IsA("Sky") then
					desc.CelestialBodiesShown = false
					desc.StarCount = 0
				else
					desc.Enabled = false
				end
			end
		end)
	end

	local function strip3DLagInst(inst)
		pcall(function()
			if inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam") or inst:IsA("Sparkles") or inst:IsA("Smoke") or inst:IsA("Fire") then
				inst.Enabled = false
			elseif inst:IsA("Explosion") then
				inst.BlastPressure = 1
				inst.BlastRadius = 1
				inst.Visible = false
			elseif inst:IsA("BasePart") then
				inst.CastShadow = false
				inst.Reflectance = 0
				inst.Material = Enum.Material.SmoothPlastic
			elseif inst:IsA("Decal") or inst:IsA("Texture") then
				inst.Transparency = 1
			elseif inst:IsA("PointLight") or inst:IsA("SpotLight") or inst:IsA("SurfaceLight") then
				inst.Enabled = false
			end
		end)
	end
	pcall(function()
		for _, inst in ipairs(workspace:GetDescendants()) do
			strip3DLagInst(inst)
		end
		if type(connBucket) == "table" then
			table.insert(connBucket, workspace.DescendantAdded:Connect(strip3DLagInst))
		end
	end)

	pcall(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local rb = pgui and pgui:FindFirstChild("RollBrawl")
		local function lockHiddenGui(obj)
			if obj and obj:IsA("GuiObject") then
				obj.Visible = false
				if type(connBucket) == "table" then
					table.insert(connBucket, obj:GetPropertyChangedSignal("Visible"):Connect(function()
						if Config.BoostFps and obj.Visible then
							obj.Visible = false
						end
					end))
				end
			end
		end
		if rb then
			lockHiddenGui(rb:FindFirstChild("CutLayer"))
			local stage = rb:FindFirstChild("Stage")
			local shaker = stage and stage:FindFirstChild("Shaker")
			if shaker then
				lockHiddenGui(shaker:FindFirstChild("Front"))
				lockHiddenGui(shaker:FindFirstChild("Dim"))
				lockHiddenGui(shaker:FindFirstChild("Top"))
			end
		end
	end)

	DebugLog("FPS", "BoostFps enabled (All Effects, Particles, Shadows, Cutscenes & Audio Disabled - Normal Screen)")
end

local Connections = {}
local RuntimeUI = nil

local function IsInstanceAlive()
	return ScriptStorage.Running and (Env.__LENNOX_APL_BOOT_ID == MyBootToken)
end

local InstanceController = {}
function InstanceController:Stop()
	ScriptStorage.Running = false
	DebugLog("INFO", "Stopping LENNOX Kaitun instance...")
	TimeTracker:PersistIfDue(true, ScriptStorage.PlayerData.InGamePlaytime)
	for _, conn in ipairs(Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(Connections)
	if RuntimeUI then
		pcall(RuntimeUI.RestoreRendering)
		if RuntimeUI.ScreenGui and RuntimeUI.ScreenGui.Parent then
			pcall(function() RuntimeUI.ScreenGui:Destroy() end)
		end
	end
	SweepDestroyAllLennoxHuds(nil)
end

Env.__LENNOX_APL_INSTANCE = InstanceController

if game.PlaceId ~= TARGET_PLACE_ID then
	DebugLog("WARN", string.format("PlaceId (%d) differs from root PlaceId (%d)", game.PlaceId, TARGET_PLACE_ID))
end

if typeof(setfpscap) == "function" and Config.FpsCap then
	pcall(setfpscap, Config.FpsCap)
end

ApplyBloxStyleBoostFps(Connections)

TimeTracker:Init()
if not VerifyLicenseKey() then
	warn("[LENNOX KAITUN] License key verification failed: " .. tostring(KeyState.Message))
	return
end

if not IsInstanceAlive() then
	return
end
RuntimeUI = BuildRuntimeUI()
if not IsInstanceAlive() then
	InstanceController:Stop()
	return
end

table.insert(
	Connections,
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and (input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.Insert) then
			if RuntimeUI then
				RuntimeUI.ToggleUI()
			end
		end
	end)
)

if Config.General.AntiAfk then
	table.insert(
		Connections,
		LocalPlayer.Idled:Connect(function()
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
			DebugLog("INFO", "Anti-AFK pulse triggered")
		end)
	)
end

if Config.General.AutoRejoinOnKick then
	local lastReconnectAttempt = -9999
	local function TryReconnectIfDisconnected(reasonText)
		if not IsInstanceAlive() then
			return
		end
		local nowClk = os.clock()
		if (nowClk - lastReconnectAttempt) < 10.0 then
			return
		end
		lastReconnectAttempt = nowClk
		DebugLog("WARN", "Disconnect detected (" .. tostring(reasonText or "ErrorPrompt") .. ") -> Reconnecting...")
		TimeTracker:PersistIfDue(true, ScriptStorage.PlayerData.InGamePlaytime)
		pcall(function()
			GuiService:ClearError()
		end)
		pcall(function()
			TeleportService:Teleport(TARGET_PLACE_ID, LocalPlayer)
		end)
	end

	table.insert(
		Connections,
		GuiService.ErrorMessageChanged:Connect(function(msg)
			if IsInstanceAlive() and type(msg) == "string" and #msg > 0 then
				task.delay(4, function()
					TryReconnectIfDisconnected(msg)
				end)
			end
		end)
	)
	table.insert(
		Connections,
		TeleportService.TeleportInitFailed:Connect(function(_, teleportResult, errorMessage)
			if IsInstanceAlive() then
				task.delay(6, function()
					TryReconnectIfDisconnected(tostring(teleportResult) .. ": " .. tostring(errorMessage or ""))
				end)
			end
		end)
	)
	task.spawn(function()
		while IsInstanceAlive() do
			task.wait(12.0)
			if not IsInstanceAlive() then
				break
			end
			local hasErr = false
			local errLabel = ""
			pcall(function()
				local gm = GuiService:GetErrorMessage()
				if type(gm) == "string" and #gm > 0 then
					hasErr = true
					errLabel = gm
				end
				if not hasErr then
					local pGui = CoreGui:FindFirstChild("RobloxPromptGui")
					local pOv = pGui and pGui:FindFirstChild("promptOverlay")
					local ePr = pOv and pOv:FindFirstChild("ErrorPrompt")
					if ePr and ePr:IsA("GuiObject") and ePr.Visible then
						hasErr = true
						errLabel = "CoreGui.ErrorPrompt"
					end
				end
			end)
			if hasErr then
				TryReconnectIfDisconnected(errLabel)
			end
		end
	end)
end

task.spawn(function()
	while IsInstanceAlive() do
		pcall(RuntimeUI.SyncRuntimeUI)
		task.wait(1.0)
	end
end)

task.spawn(function()
	while IsInstanceAlive() do
		local okSnap, errSnap = pcall(RunDataBridgeSnapshot)
		if not okSnap then
			DebugLogEvery("bridge.err", "WARN", "DataBridge snapshot error: " .. tostring(errSnap), 30)
		end
		task.wait(0.4)
	end
end)

task.spawn(function()
	BuildRemoteIndex()
	local battleRemote = ResolvedRemotes.BattleEvent
	if battleRemote and battleRemote:IsA("RemoteEvent") then
		local lastSpecialCastByUnit = {}
		local lastGearCastByKey = {}
		table.insert(Connections, battleRemote.OnClientEvent:Connect(function(kind, payload)
			if not IsInstanceAlive() or not Config.General.AutoFarm or not Config.Combat.AutoBattleAndSpecial then
				return
			end
			if type(payload) ~= "table" then
				return
			end
			local nowEv = os.clock()
			if kind == "hit" and (tonumber(payload.en) or 0) >= 100 and payload.src then
				local srcKey = tostring(payload.src)
				if (nowEv - (lastSpecialCastByUnit[srcKey] or 0)) >= 0.45 then
					local snapNow = ScriptStorage.LiveSnapshot
					if snapNow and snapNow.TeamEntityIds and snapNow.TeamEntityIds[payload.src] then
						lastSpecialCastByUnit[srcKey] = nowEv
						InvokeGameAction("CastSpecial", payload.src)
					end
				end
			elseif kind == "gearready" and payload.on == true and payload.id and payload.item then
				local gCastKey = tostring(payload.id) .. ":" .. tostring(payload.item)
				if (nowEv - (lastGearCastByKey[gCastKey] or 0)) >= 0.45 then
					lastGearCastByKey[gCastKey] = nowEv
					InvokeGameAction("GearAbilityEvent", payload.id, payload.item)
				end
			end
		end))
	end
	local lastInstantSbClock = 0
	local function engageSecretBossNow()
		if not ScriptStorage.Running or not Config.General.AutoFarm then
			return
		end
		local nowClk = os.clock()
		if (nowClk - lastInstantSbClock) < 0.8 then
			return
		end
		lastInstantSbClock = nowClk
		ScriptStorage.PlayerData.SecretBossModalOpen = true
		ScriptStorage.Stats.SecretBossActive = true
		ScriptStorage.Stats.LastSecretBossEngageClock = nowClk
		ScriptStorage.Stats.LastSecretBossHpRatio = 1.0
		ScriptStorage.Stats.SecretBossFights = ScriptStorage.Stats.SecretBossFights + 1
		SetTask("Secret Boss Golden Sky Emperor appeared -> Instant FIGHT (0ms)!", "SecretBoss", "Drops: Golden Dragon Cannon (Divine) & Mantle")
		task.spawn(function()
			InvokeGameAction("SecretBossAction", "fight")
		end)
	end
	local secretRemote = ResolvedRemotes.SecretBossAction
	if secretRemote and secretRemote:IsA("RemoteEvent") then
		table.insert(Connections, secretRemote.OnClientEvent:Connect(function()
			engageSecretBossNow()
		end))
	end
	pcall(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local rb = pgui and pgui:FindFirstChild("RollBrawl")
		local hud = rb and rb:FindFirstChild("HUD")
		local function bindSecretOfferFrame(inst)
			if inst and inst.Name == "SecretOffer" and inst:IsA("GuiObject") then
				table.insert(Connections, inst:GetPropertyChangedSignal("Visible"):Connect(function()
					if IsGuiVisible(inst) then
						engageSecretBossNow()
					end
				end))
				if IsGuiVisible(inst) then
					engageSecretBossNow()
				end
			end
		end
		if hud then
			bindSecretOfferFrame(hud:FindFirstChild("SecretOffer"))
			table.insert(Connections, hud.ChildAdded:Connect(bindSecretOfferFrame))
		end
	end)
	LastWebhookSentClock = os.clock()

	task.spawn(function()
		while IsInstanceAlive() do
			if KeyState.Valid and Config.General.AutoFarm then
				local snapP = ScriptStorage.LiveSnapshot
				local nowP = os.clock()
				if snapP then
					if (tonumber(snapP.Tut) or 2) >= 2 then
						RunFastProgressionPass(snapP, nowP)
						local pdP = ScriptStorage.PlayerData
						local canPivotP = (pdP.Level >= Config.Combat.MinLevelForRaidPivot) and (pdP.Power >= Config.Combat.MinPowerForRaid)
						local isBossP = (pdP.ActiveInstance == "Raid" or pdP.ActiveInstance == "WorldOrGuildBoss" or pdP.ActiveInstance == "BossRush" or canPivotP)
						pcall(ProcessCooking, snapP, nowP, isBossP)
					else
						pcall(ProcessClaimsAndCodes, snapP, nowP)
					end
				end
			end
			task.wait(0.50)
		end
	end)

	task.spawn(function()
		while IsInstanceAlive() do
			if KeyState.Valid and Config.General.AutoFarm then
				local snapH = ScriptStorage.LiveSnapshot
				local nowH = os.clock()
				if snapH and (tonumber(snapH.Tut) or 2) >= 2 then
					local okEx, errEx = pcall(ProcessExchangeAutoBuy, snapH, nowH)
					if not okEx then
						DebugLogEvery("tick.Exchange", "WARN", "Progression [Exchange] error: " .. tostring(errEx), 30)
					end
					local okGt, errGt = pcall(ProcessGuildAndTavern, snapH, nowH)
					if not okGt then
						DebugLogEvery("tick.GuildTavern", "WARN", "Progression [GuildTavern] error: " .. tostring(errGt), 30)
					end
				end
			end
			task.wait(1.5)
		end
	end)

	while IsInstanceAlive() do
		if not KeyState.Valid then
			SetTask("License session expired or revoked: " .. tostring(KeyState.Message), "KeyGuard", "Paused until valid key")
			task.wait(5)
		else
			pcall(RefreshLiveGameState)
			TimeTracker:PersistIfDue(false, ScriptStorage.PlayerData.InGamePlaytime)
			pcall(ProcessPendingRareWebhooks)

			if Config.General.AutoFarm then
				local okTick, errTick = pcall(RunKaitunTick)
				if not okTick then
					DebugLog("WARN", "Kaitun tick error: " .. tostring(errTick))
				end
			else
				SetTask("Auto-Farm paused by user (Click 'Paused' pill on Dashboard to resume)", "Paused", "Idle")
			end

			if Config.Webhook.Enabled and Config.Webhook.Interval > 0 and #tostring(Config.Webhook.URL or "") > 0 and (os.clock() - LastWebhookSentClock) >= Config.Webhook.Interval then
				LastWebhookSentClock = os.clock()
				task.spawn(function()
					SendStatusWebhook()
				end)
			end

			task.wait(math.min(0.20, tonumber(Config.General.LoopIntervalSeconds) or 0.20))
		end
	end
end)

local AutoTradeState = {
	Active = false,
	View = nil,
	PartnerId = nil,
	PartnerName = "",
	StartedAt = 0,
	LastUpdateAt = 0,
	IncomingRequests = {},
	LastEventKind = "",
	LastEventMsg = "",
	LastEventAt = 0,
	ExpectedSenderId = nil,
	ExpectedSenderName = "",
	ActiveLeaseId = nil,
	LastHeartbeatAt = 0,
	LastHeartbeatJobId = "",
	LastHolderPollAt = 0,
	LastSenderActionAt = 0,
	LastFullWarnAt = 0,
	Teleporting = false,
	InSession = false,
	ListenerBound = false,
}

local function NormalizeHolderEntry(entry)
	if type(entry) == "number" then
		return tostring(math.floor(entry)), math.floor(entry)
	elseif type(entry) == "string" then
		local trimmed = entry:match("^%s*(.-)%s*$") or ""
		local num = tonumber(trimmed)
		return string.lower(trimmed), num and math.floor(num) or nil
	end
	return "", nil
end

local function PlayerMatchesHolderEntry(plr, entry)
	if not plr then return false end
	local low, numId = NormalizeHolderEntry(entry)
	if numId and plr.UserId == numId then
		return true
	end
	if #low > 0 and string.lower(plr.Name) == low then
		return true
	end
	return false
end

local function FindHolderInCurrentServer()
	local holders = type(Config.AutoTrade) == "table" and Config.AutoTrade.Holders or nil
	if type(holders) ~= "table" or #holders == 0 then return nil end
	for _, entry in ipairs(holders) do
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and PlayerMatchesHolderEntry(plr, entry) then
				return plr
			end
		end
	end
	return nil
end

local function IsSafeToTeleportForTrade(snap)
	local instNow = tostring((ScriptStorage.PlayerData and ScriptStorage.PlayerData.ActiveInstance) or "")
	if instNow == "Raid" or instNow == "WorldOrGuildBoss" or instNow == "BossRush" or instNow == "ElemRush" or instNow == "SecretBoss" or instNow == "Arena" or instNow == "PvP" then
		return false
	end
	if ScriptStorage.Stats.SecretBossActive or (snap and snap.FieldHasSecretBoss) then
		return false
	end
	if snap and (snap.WorldBossModalOpen or snap.SecretBossModalOpen) then
		return false
	end
	return true
end

local function HideTradeDonePopup()
	pcall(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local rb = pgui and pgui:FindFirstChild("RollBrawl")
		if not rb then return end
		for _, popName in ipairs({ "TradeDone", "TradeReq", "TradeRequest", "TradePrompt" }) do
			local pop = rb:FindFirstChild(popName, true)
			if pop and pop:IsA("GuiObject") and pop.Visible then
				pop.Visible = false
			end
		end
	end)
end

local function TradeCoordinatorRequest(method, path, bodyTbl)
	local base = tostring(TRADE_COORDINATOR.BaseUrl or ""):gsub("/+$", "")
	if #base == 0 then
		return false, nil, "no_coordinator"
	end
	local headers = {
		["Content-Type"] = "application/json",
		["X-Lennox-Secret"] = tostring(TRADE_COORDINATOR.SecretKey or ""),
	}
	local reqOpts = {
		Url = base .. path,
		Method = method,
		Headers = headers,
	}
	if bodyTbl ~= nil then
		local okEnc, encoded = pcall(function()
			return HttpService:JSONEncode(bodyTbl)
		end)
		if not okEnc then
			return false, nil, "json_encode_failed"
		end
		reqOpts.Body = encoded
	end
	local res, err = HttpRequest(reqOpts)
	if not res then
		return false, nil, tostring(err or "http_failed")
	end
	local code = tonumber(res.StatusCode) or 0
	if code < 200 or code >= 300 then
		return false, nil, "http_" .. tostring(code)
	end
	local rawBody = tostring(res.Body or "")
	if #rawBody == 0 then
		return true, {}, nil
	end
	local okDec, decoded = pcall(function()
		return HttpService:JSONDecode(rawBody)
	end)
	if not okDec or type(decoded) ~= "table" then
		return false, nil, "json_decode_failed"
	end
	return true, decoded, nil
end

local function FindPublicServerJobId(excludeJobId, maxPlayersWanted)
	local maxWanted = tonumber(maxPlayersWanted) or 14
	local okC, resC = TradeCoordinatorRequest("GET", string.format("/trade/quiet-server?placeId=%d&maxPlayers=%d&exclude=%s", game.PlaceId, maxWanted, tostring(excludeJobId or "")), nil)
	if okC and type(resC) == "table" and type(resC.jobId) == "string" and #resC.jobId > 0 and resC.jobId ~= game.JobId and resC.jobId ~= excludeJobId then
		return resC.jobId
	end
	local apiUrl = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
	local res = HttpRequest({ Url = apiUrl, Method = "GET" })
	if res and tonumber(res.StatusCode) == 200 and type(res.Body) == "string" then
		local okJ, parsed = pcall(function() return HttpService:JSONDecode(res.Body) end)
		if okJ and type(parsed) == "table" and type(parsed.data) == "table" then
			local bestId, bestCnt = nil, 999
			for _, sv in ipairs(parsed.data) do
				if type(sv) == "table" and type(sv.id) == "string" and sv.id ~= game.JobId and sv.id ~= excludeJobId then
					local playing = tonumber(sv.playing) or 99
					local maxP = tonumber(sv.maxPlayers) or 24
					if playing >= 1 and playing <= math.min(maxWanted, maxP - 3) and playing < bestCnt then
						bestId = sv.id
						bestCnt = playing
					end
				end
			end
			if bestId then
				return bestId
			end
		end
	end
	return nil
end

local function SendTradeSummaryWebhook(title, description, colorHex)
	if not Config.Webhook.Enabled or #tostring(Config.Webhook.URL or "") == 0 then
		return
	end
	task.spawn(function()
		local payload = {
			username = "LENNOX AutoTrade",
			embeds = {
				{
					title = title,
					description = description,
					color = colorHex or 3066993,
					footer = { text = string.format("LENNOX APL | Server %d/%d", #Players:GetPlayers(), Players.MaxPlayers) },
					timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
				},
			},
		}
		local okEnc, body = pcall(function() return HttpService:JSONEncode(payload) end)
		if okEnc then
			HttpRequest({
				Url = Config.Webhook.URL,
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body = body,
			})
		end
	end)
end

local function SafeTeleportToJob(targetJobId, reason)
	if AutoTradeState.Teleporting or type(targetJobId) ~= "string" or #targetJobId == 0 or targetJobId == game.JobId then
		return false
	end
	AutoTradeState.Teleporting = true
	DebugLog("TRADE", string.format("Teleporting to JobId %s (%s)", targetJobId:sub(1, 8), tostring(reason or "trade")))
	local okTp, errTp = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, targetJobId, LocalPlayer)
	end)
	if not okTp then
		AutoTradeState.Teleporting = false
		DebugLog("WARN", "AutoTrade teleport failed: " .. tostring(errTp))
		return false
	end
	task.delay(18, function()
		AutoTradeState.Teleporting = false
	end)
	return true
end

local function IsSenderAllowedForHolder(fromId)
	local numId = tonumber(fromId)
	if not numId then return false end
	local hasCoord = (#tostring(TRADE_COORDINATOR.BaseUrl or "") > 0)
	if hasCoord then
		return AutoTradeState.ExpectedSenderId ~= nil and tonumber(AutoTradeState.ExpectedSenderId) == numId
	end
	return true
end

local function BindTradeEventListener()
	if AutoTradeState.ListenerBound then return end
	local tradeEv = ResolvedRemotes.TradeEvent
	if not (tradeEv and tradeEv:IsA("RemoteEvent")) then return end
	AutoTradeState.ListenerBound = true
	table.insert(Connections, tradeEv.OnClientEvent:Connect(function(evKind, payload)
		if not IsInstanceAlive() then return end
		local nowEv = os.clock()
		AutoTradeState.LastEventKind = tostring(evKind or "")
		AutoTradeState.LastEventAt = nowEv
		AutoTradeState.LastEventMsg = (type(payload) == "table" and tostring(payload.msg or payload.by or "")) or ""

		if evKind == "request" and type(payload) == "table" then
			local fromId = tonumber(payload.fromId)
			local fromName = tostring(payload.from or "?")
			local ttl = tonumber(payload.time) or 30
			if fromId then
				AutoTradeState.IncomingRequests[fromId] = { Name = fromName, Expires = nowEv + ttl }
				if Config.AutoTrade.Enabled and Config.AutoTrade.Role == "Holder" then
					task.spawn(function()
						if not AutoTradeState.Active and IsSenderAllowedForHolder(fromId) then
							AutoTradeState.IncomingRequests[fromId] = nil
							DebugLog("TRADE", string.format("Holder accepting trade from %s (%d)", fromName, fromId))
							InvokeGameAction("TradeAction", "yes", fromId)
							HideTradeDonePopup()
						elseif #tostring(TRADE_COORDINATOR.BaseUrl or "") > 0 then
							AutoTradeState.IncomingRequests[fromId] = nil
							DebugLog("TRADE", string.format("Holder declined unauthorized trade from %s (%d)", fromName, fromId))
							InvokeGameAction("TradeAction", "no", fromId)
							HideTradeDonePopup()
						end
					end)
				end
			end
		elseif evKind == "open" or evKind == "update" then
			AutoTradeState.Active = true
			AutoTradeState.View = type(payload) == "table" and payload or AutoTradeState.View
			AutoTradeState.LastUpdateAt = nowEv
			if evKind == "open" then
				AutoTradeState.StartedAt = nowEv
				HideTradeDonePopup()
			end
			if Config.AutoTrade.Enabled and Config.AutoTrade.Role == "Holder" and type(payload) == "table" then
				if payload.themReady == true and payload.youReady ~= true then
					task.spawn(function()
						task.wait(0.25)
						if AutoTradeState.Active and AutoTradeState.View and AutoTradeState.View.themReady == true and AutoTradeState.View.youReady ~= true then
							InvokeGameAction("TradeAction", "ready", true)
						end
					end)
				end
			end
		elseif evKind == "done" or evKind == "closed" or evKind == "failed" or evKind == "declined" then
			if evKind ~= "declined" then
				AutoTradeState.Active = false
				AutoTradeState.View = nil
			end
			if evKind == "done" then
				if Config.AutoTrade.Role == "Holder" then
					ScriptStorage.Stats.SuppressRareDropUntil = os.clock() + 10
				end
				task.delay(0.25, HideTradeDonePopup)
				task.delay(1.0, HideTradeDonePopup)
				AutoTradeState.LastHeartbeatAt = 0
			elseif evKind == "closed" or evKind == "failed" then
				task.delay(0.25, HideTradeDonePopup)
			end
		end
	end))
end

local function ExecuteSenderTradeSession(holderPlayer, leaseId)
	if AutoTradeState.InSession or not holderPlayer then return false end
	AutoTradeState.InSession = true
	ScriptStorage.Stats.TradeLockHold = true
	local transferredLines = {}
	local totalBatches = 0
	local totalTransferredCount = 0
	local startClock = os.clock()
	local sessionOk = false

	local okRun, errRun = pcall(function()
		for batchIdx = 1, 12 do
			if not IsInstanceAlive() or not holderPlayer.Parent then break end
			local snap = ScriptStorage.LiveSnapshot
			local plan = snap and snap.TradePlan or nil
			if not plan or plan.TotalEntries <= 0 then
				sessionOk = (totalTransferredCount > 0)
				break
			end

			local targetReady = false
			for probeTry = 1, 6 do
				local okP, resP = InvokeGameAction("TradeAction", "players")
				if okP and type(resP) == "table" and type(resP.list) == "table" then
					local foundLocked = false
					local foundBusy = false
					for _, row in ipairs(resP.list) do
						if tonumber(row.id) == holderPlayer.UserId then
							foundLocked = (row.locked == true)
							foundBusy = (row.busy == true)
							break
						end
					end
					if not foundLocked and not foundBusy then
						targetReady = true
						break
					end
				else
					targetReady = true
					break
				end
				task.wait(3.0)
			end
			if not targetReady then
				DebugLog("TRADE", string.format("Holder %s busy/locked in server -> aborting batch %d", holderPlayer.Name, batchIdx))
				break
			end

			local opened = false
			for askTry = 1, 3 do
				if AutoTradeState.Active then
					opened = true
					break
				end
				AutoTradeState.LastEventKind = ""
				local okAsk, resAsk = InvokeGameAction("TradeAction", "ask", holderPlayer.UserId)
				if okAsk and type(resAsk) == "table" and resAsk.ok == true then
					local waitStart = os.clock()
					while IsInstanceAlive() and (os.clock() - waitStart) < 18 do
						if AutoTradeState.Active then
							opened = true
							break
						end
						if AutoTradeState.LastEventKind == "declined" then
							break
						end
						task.wait(0.25)
					end
					if opened then break end
				else
					DebugLog("TRADE", "Trade ask refused: " .. tostring(type(resAsk) == "table" and resAsk.msg or "unknown"))
				end
				task.wait(2.0)
			end
			if not opened then
				break
			end

			local viewNow = AutoTradeState.View
			local canVouchers = (type(viewNow) == "table" and viewNow.canTradeVouchers == true)
			local addedThisBatch = {}
			local offerFull = false

			local function tryAddOffer(kind, arg1, arg2, label)
				if not AutoTradeState.Active then return false end
				local okAdd, resAdd
				if kind == "egg" then
					okAdd, resAdd = InvokeGameAction("TradeAction", "add", "egg", arg1, arg2)
				else
					okAdd, resAdd = InvokeGameAction("TradeAction", "add", kind, arg1)
				end
				task.wait(0.18)
				if okAdd and type(resAdd) == "table" and resAdd.ok == true then
					table.insert(addedThisBatch, label)
					return true
				end
				local msgLow = string.lower(tostring(type(resAdd) == "table" and resAdd.msg or ""))
				if msgLow:find("full", 1, true) or msgLow:find("limit", 1, true) or msgLow:find("max", 1, true) or msgLow:find("slot", 1, true) then
					offerFull = true
				end
				return false
			end

			for _, st in ipairs(plan.Stacks) do
				if offerFull or not AutoTradeState.Active then break end
				if (not st.IsVoucher) or canVouchers then
					tryAddOffer("egg", st.Key, st.Qty, string.format("%s x%d", st.Name, st.Qty))
				end
			end
			for _, ch in ipairs(plan.Chars) do
				if offerFull or not AutoTradeState.Active then break end
				tryAddOffer("char", ch.Key, nil, string.format("[Unit] %s", ch.Name))
			end
			for _, pt in ipairs(plan.Pets) do
				if offerFull or not AutoTradeState.Active then break end
				if pt.Locked then
					InvokeGameAction("PetAction", "lock", pt.Id, false)
					task.wait(0.25)
				end
				tryAddOffer("pet", pt.Id, nil, string.format("[Pet] %s%s", pt.Name, pt.Shiny and " (Shiny)" or ""))
			end
			for _, gr in ipairs(plan.Gear) do
				if offerFull or not AutoTradeState.Active then break end
				if gr.Locked then
					InvokeGameAction("GearAction", "lock", gr.Id, false)
					task.wait(0.25)
				end
				tryAddOffer("gear", gr.Id, nil, string.format("[Gear] %s [%s]", gr.Name, tostring(gr.Grade or "")))
			end

			if #addedThisBatch == 0 then
				if AutoTradeState.Active then
					InvokeGameAction("TradeAction", "cancel")
				end
				break
			end

			AutoTradeState.LastEventKind = ""
			InvokeGameAction("TradeAction", "ready", true)

			local doneWaitStart = os.clock()
			local batchDone = false
			while IsInstanceAlive() and (os.clock() - doneWaitStart) < TRADE_COORDINATOR.TradeTimeoutSeconds do
				if AutoTradeState.LastEventKind == "done" then
					batchDone = true
					break
				elseif AutoTradeState.LastEventKind == "closed" or AutoTradeState.LastEventKind == "failed" or (not AutoTradeState.Active and (os.clock() - doneWaitStart) > 2.0) then
					break
				end
				task.wait(0.25)
			end

			if not batchDone then
				if AutoTradeState.Active then
					InvokeGameAction("TradeAction", "cancel")
				end
				break
			end

			totalBatches = totalBatches + 1
			totalTransferredCount = totalTransferredCount + #addedThisBatch
			for _, lbl in ipairs(addedThisBatch) do
				table.insert(transferredLines, lbl)
			end
			sessionOk = true
			HideTradeDonePopup()
			task.wait(math.max(1.5, TRADE_COORDINATOR.BatchCooldownSeconds))
		end
	end)

	ScriptStorage.Stats.TradeLockHold = false
	if not okRun then
		DebugLog("WARN", "AutoTrade sender session error: " .. tostring(errRun))
	end

	if leaseId then
		TradeCoordinatorRequest("POST", "/trade/release", {
			leaseId = leaseId,
			senderUserId = LocalPlayer.UserId,
			status = sessionOk and "done" or "aborted",
		})
	end

	if totalTransferredCount > 0 then
		local preview = {}
		for i = 1, math.min(20, #transferredLines) do
			table.insert(preview, "• " .. transferredLines[i])
		end
		if #transferredLines > 20 then
			table.insert(preview, string.format("... +%d more items", #transferredLines - 20))
		end
		local elapsed = math.floor(os.clock() - startClock)
		DebugLog("TRADE", string.format("Transferred %d entry(s) in %d batch(es) -> %s (%ds)", totalTransferredCount, totalBatches, holderPlayer.Name, elapsed))
		SendTradeSummaryWebhook(
			string.format("AutoTrade Completed: %s -> %s", LocalPlayer.Name, holderPlayer.Name),
			string.format("**Batches:** %d | **Time:** %ds\n%s", totalBatches, elapsed, table.concat(preview, "\n")),
			3066993
		)

		local curPlayers = #Players:GetPlayers()
		local snapAfter = ScriptStorage.LiveSnapshot
		if curPlayers >= TRADE_COORDINATOR.PostTradeHopMinPlayers and IsSafeToTeleportForTrade(snapAfter) then
			local newJob = FindPublicServerJobId(game.JobId, 16)
			if newJob then
				SafeTeleportToJob(newJob, string.format("post-trade free slot (%d/%d players)", curPlayers, Players.MaxPlayers))
			end
		end
	end

	AutoTradeState.InSession = false
	return sessionOk
end

local function RunAutoTradeHolderStep()
	local snap = ScriptStorage.LiveSnapshot
	if not snap or AutoTradeState.Teleporting then return end
	local now = os.clock()
	local pHopH = ScriptStorage.Stats.PendingTradeHop
	if type(pHopH) == "table" and type(pHopH.JobId) == "string" and #pHopH.JobId > 0 then
		if pHopH.JobId == game.JobId or (now - (tonumber(pHopH.SetAt) or 0)) > 150 then
			ScriptStorage.Stats.PendingTradeHop = nil
		elseif (not AutoTradeState.Active) and IsSafeToTeleportForTrade(snap) then
			local dstJob, dstReason = pHopH.JobId, pHopH.Reason
			ScriptStorage.Stats.PendingTradeHop = nil
			SafeTeleportToJob(dstJob, dstReason)
			return
		end
	end
	local hasCoord = (#tostring(TRADE_COORDINATOR.BaseUrl or "") > 0)
	if not hasCoord then
		return
	end

	if (now - AutoTradeState.LastHeartbeatAt) >= TRADE_COORDINATOR.HolderHeartbeatSeconds or AutoTradeState.LastHeartbeatJobId ~= game.JobId then
		AutoTradeState.LastHeartbeatAt = now
		AutoTradeState.LastHeartbeatJobId = game.JobId
		local okHb, _, errHb = TradeCoordinatorRequest("POST", "/trade/holder/heartbeat", {
			userId = LocalPlayer.UserId,
			username = LocalPlayer.Name,
			placeId = game.PlaceId,
			jobId = game.JobId,
			players = #Players:GetPlayers(),
			maxPlayers = Players.MaxPlayers,
			freeGear = snap.GearBagFree or 0,
			freePets = snap.PetBagFree or 0,
			busy = AutoTradeState.Active == true,
			tradeOk = snap.TradeOk == true,
			verifyBlocked = snap.TradeVerifyBlocked == true,
		})
		if not okHb then
			DebugLogEvery("trade.hb.err", "WARN", "AutoTrade Holder heartbeat failed: " .. tostring(errHb), 45)
		end
	end

	if (now - AutoTradeState.LastHolderPollAt) >= TRADE_COORDINATOR.HolderPollSeconds then
		AutoTradeState.LastHolderPollAt = now
		local okP, resP, errP = TradeCoordinatorRequest("POST", "/trade/holder/poll", {
			userId = LocalPlayer.UserId,
			username = LocalPlayer.Name,
			placeId = game.PlaceId,
			jobId = game.JobId,
			players = #Players:GetPlayers(),
			maxPlayers = Players.MaxPlayers,
			freeGear = snap.GearBagFree or 0,
			freePets = snap.PetBagFree or 0,
			busy = AutoTradeState.Active == true,
		})
		if not okP then
			DebugLogEvery("trade.hpoll.err", "WARN", "AutoTrade Holder poll failed: " .. tostring(errP), 45)
		elseif type(resP) == "table" then
			if type(resP.lease) == "table" and tonumber(resP.lease.senderUserId) then
				AutoTradeState.ExpectedSenderId = tonumber(resP.lease.senderUserId)
				AutoTradeState.ExpectedSenderName = tostring(resP.lease.senderUsername or "")
				AutoTradeState.ActiveLeaseId = tostring(resP.lease.leaseId or "")
				local reqInfo = AutoTradeState.IncomingRequests[AutoTradeState.ExpectedSenderId]
				if reqInfo and os.clock() < reqInfo.Expires and not AutoTradeState.Active then
					AutoTradeState.IncomingRequests[AutoTradeState.ExpectedSenderId] = nil
					InvokeGameAction("TradeAction", "yes", AutoTradeState.ExpectedSenderId)
					HideTradeDonePopup()
				end
			else
				AutoTradeState.ExpectedSenderId = nil
				AutoTradeState.ExpectedSenderName = ""
				AutoTradeState.ActiveLeaseId = nil
			end

			if resP.command == "HOP_TO_JOB" and type(resP.targetJobId) == "string" and #resP.targetJobId > 0 and resP.targetJobId ~= game.JobId then
				if (not AutoTradeState.Active) and IsSafeToTeleportForTrade(snap) then
					ScriptStorage.Stats.PendingTradeHop = nil
					SafeTeleportToJob(resP.targetJobId, tostring(resP.reason or "holder_rendezvous"))
				else
					ScriptStorage.Stats.PendingTradeHop = { JobId = resP.targetJobId, Reason = tostring(resP.reason or "holder_rendezvous"), SetAt = now }
				end
			elseif resP.command == "HOP_QUIET" then
				local quietJob = FindPublicServerJobId(game.JobId, 12)
				if quietJob then
					if (not AutoTradeState.Active) and IsSafeToTeleportForTrade(snap) then
						ScriptStorage.Stats.PendingTradeHop = nil
						SafeTeleportToJob(quietJob, "both_servers_full_quiet_rendezvous")
					else
						ScriptStorage.Stats.PendingTradeHop = { JobId = quietJob, Reason = "both_servers_full_quiet_rendezvous", SetAt = now }
					end
				end
			end
		end
	end
end

local function RunAutoTradeSenderStep()
	local snap = ScriptStorage.LiveSnapshot
	if not snap or AutoTradeState.Teleporting or AutoTradeState.InSession then return end
	local now = os.clock()
	local pHopS = ScriptStorage.Stats.PendingTradeHop
	if type(pHopS) == "table" and type(pHopS.JobId) == "string" and #pHopS.JobId > 0 then
		if pHopS.JobId == game.JobId or (now - (tonumber(pHopS.SetAt) or 0)) > 150 then
			ScriptStorage.Stats.PendingTradeHop = nil
		elseif IsSafeToTeleportForTrade(snap) then
			local dstJob, dstReason = pHopS.JobId, pHopS.Reason
			ScriptStorage.Stats.PendingTradeHop = nil
			SafeTeleportToJob(dstJob, dstReason)
			return
		end
	end
	local plan = snap.TradePlan
	if not plan then return end
	if not plan.ShouldTrade then
		if plan.TotalEntries > 0 and not plan.Eligible then
			DebugLogEvery("trade.ineligible", "WARN", string.format("AutoTrade blocked (Lv=%d, TradeOk=%s, VerifyBlocked=%s) with %d pending item(s)", tonumber(snap.Level) or 0, tostring(snap.TradeOk), tostring(snap.TradeVerifyBlocked), plan.TotalEntries), 120)
		end
		return
	end
	if (now - AutoTradeState.LastSenderActionAt) < TRADE_COORDINATOR.SenderPollSeconds then
		return
	end
	AutoTradeState.LastSenderActionAt = now

	local hasCoord = (#tostring(TRADE_COORDINATOR.BaseUrl or "") > 0)
	local sameServerHolder = FindHolderInCurrentServer()

	if not hasCoord then
		if sameServerHolder then
			ExecuteSenderTradeSession(sameServerHolder, nil)
		end
		return
	end

	local okC, resC, errC = TradeCoordinatorRequest("POST", "/trade/sender/claim", {
		userId = LocalPlayer.UserId,
		username = LocalPlayer.Name,
		placeId = game.PlaceId,
		jobId = game.JobId,
		players = #Players:GetPlayers(),
		maxPlayers = Players.MaxPlayers,
		holders = Config.AutoTrade.Holders,
		needGearSlots = #plan.Gear,
		needPetSlots = #plan.Pets,
	})
	if not okC or type(resC) ~= "table" then
		DebugLogEvery("trade.claim.err", "WARN", "AutoTrade Sender claim failed: " .. tostring(errC or "invalid_response"), 45)
		if sameServerHolder then
			ExecuteSenderTradeSession(sameServerHolder, nil)
		end
		return
	end

	local action = tostring(resC.action or "")
	local leaseId = type(resC.leaseId) == "string" and resC.leaseId or nil
	local targetHolderId = tonumber(resC.holderUserId)

	if action == "SAME_SERVER" then
		local hPlr = nil
		if targetHolderId then
			for _, p in ipairs(Players:GetPlayers()) do
				if p.UserId == targetHolderId then hPlr = p break end
			end
		end
		hPlr = hPlr or sameServerHolder
		if hPlr then
			ExecuteSenderTradeSession(hPlr, leaseId)
		end
	elseif action == "HOP_TO_HOLDER" and type(resC.targetJobId) == "string" and #resC.targetJobId > 0 then
		if resC.targetJobId == game.JobId then
			ScriptStorage.Stats.PendingTradeHop = nil
			local hPlr = sameServerHolder
			if hPlr then ExecuteSenderTradeSession(hPlr, leaseId) end
		elseif IsSafeToTeleportForTrade(snap) then
			ScriptStorage.Stats.PendingTradeHop = nil
			SafeTeleportToJob(resC.targetJobId, "sender_to_holder")
		else
			ScriptStorage.Stats.PendingTradeHop = { JobId = resC.targetJobId, Reason = "sender_to_holder", SetAt = now }
			DebugLogEvery("trade.wait.safe", "TRADE", "Queued hop to Holder " .. tostring(resC.holderUsername or "?") .. " immediately after current match finishes", 20)
		end
	elseif action == "NO_HOLDER" then
		DebugLogEvery("trade.noholder", "TRADE", "No online AutoTrade Holder found on coordinator (waiting for Holder heartbeat)", 60)
	elseif action == "BUSY" then
		DebugLogEvery("trade.busy", "TRADE", "All online AutoTrade Holders are busy with another Sender -> retrying", 30)
	elseif action == "WAIT_HOLDER_HOP" then
		DebugLogEvery("trade.wait.holder", "TRADE", string.format("Holder %s server full -> waiting for Holder to hop into our server", tostring(resC.holderUsername or "?")), 20)
	elseif action == "WAIT_QUIET_SERVER" then
		DebugLogEvery("trade.wait.quiet", "TRADE", string.format("Both servers full -> waiting for Holder %s to land in quiet server", tostring(resC.holderUsername or "?")), 20)
	elseif action == "HOLDERS_FULL" then
		DebugLogEvery("trade.holders.full", "WARN", "All configured AutoTrade Holders have full Gear/Pet bags!", 120)
		if (now - AutoTradeState.LastFullWarnAt) >= 1800 then
			AutoTradeState.LastFullWarnAt = now
			SendTradeSummaryWebhook(
				"AutoTrade Alert: All Holder Bags Full",
				string.format("Sender **%s** has items waiting, but all configured Holders have insufficient bag space.", LocalPlayer.Name),
				15158332
			)
		end
	end
end

if Config.AutoTrade.Enabled and (Config.AutoTrade.Role == "Sender" or Config.AutoTrade.Role == "Holder") then
	task.spawn(function()
		while IsInstanceAlive() and not ScriptStorage.AdapterBound do
			task.wait(0.5)
		end
		BindTradeEventListener()
		DebugLog("TRADE", string.format("AutoTrade started | Role=%s | Coord=%s | Holders=%d", tostring(Config.AutoTrade.Role), (#tostring(TRADE_COORDINATOR.BaseUrl or "") > 0) and "ON" or "LOCAL", #Config.AutoTrade.Holders))
		while IsInstanceAlive() do
			if KeyState.Valid then
				if Config.AutoTrade.Role == "Holder" then
					local okH, errH = pcall(RunAutoTradeHolderStep)
					if not okH then
						DebugLogEvery("trade.holder.err", "WARN", "AutoTrade Holder error: " .. tostring(errH), 30)
					end
				elseif Config.AutoTrade.Role == "Sender" then
					local okS, errS = pcall(RunAutoTradeSenderStep)
					if not okS then
						DebugLogEvery("trade.sender.err", "WARN", "AutoTrade Sender error: " .. tostring(errS), 30)
					end
				end
			end
			task.wait(1.0)
		end
	end)
end

if KEY_CONFIG.Enabled then
	task.spawn(function()
		while IsInstanceAlive() do
			task.wait(KEY_CONFIG.HeartbeatSeconds)
			if IsInstanceAlive() then
				pcall(SendKeyHeartbeat)
			end
		end
	end)
end

DebugLog("INFO", "LENNOX Kaitun for Anime Pixel Legends initialized successfully.")
