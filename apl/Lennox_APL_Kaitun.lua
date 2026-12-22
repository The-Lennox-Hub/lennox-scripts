-- ============================================================================
-- LENNOX KAITUN — ANIME PIXEL LEGENDS (PlaceId: 127888232241302)
-- Kiến trúc cập nhật từ Diagnostic thực tế & Video Gameplay:
--   1. KeyManager       : Khung xác thực Key 4 gói (FREE_1DAY, PAID_TAB_MONTH, PAID_HWID, LIFETIME) + FREE_TEST
--   2. ConfigManager    : Gộp getgenv().Config; cấu hình Webhook đồng bộ chuẩn Kaitun Blox Fruits (WebhookEnabled, WebhookUrl, WebhookIntervalMinutes)
--   3. TimeTracker      : Đếm Session Runtime & Total Account Runtime xuyên phiên
--   4. META_DB          : Cơ sở dữ liệu chuẩn của Anime Pixel Legends (Codes theo Level, Heroes, Pets, Gear, Crests, Food)
--   5. GameAdapter      : Gắn đúng tên ReplicatedStorage.Remotes.* thực tế + đọc live PlayerGui.RollBrawl & LocalPlayer Attributes
--   6. Tutorial & Modal : Tự động vượt toàn bộ Tutorial acc mới (Welcome -> Free x10 Summon -> Tap Close -> Skip Tips +500 Gems),
--                         tự động bấm FIGHT! khi Secret Boss Golden Sky Emperor xuất hiện (10s), tự thoát khi Team Fell
--   7. KaitunEngine     : Máy trạng thái ưu tiên có kiểm tra ngưỡng Team Power (Raid >= 28K, Beast Rush >= 40K)
--   8. RuntimeUI        : Giao diện chuẩn LENNOX Blox Fruits (DynamicIsland + Dashboard 640x470 FredokaOne + Blur + 2x3 Cards) thiết kế riêng cho APL
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService") -- [THÊM MỚI] đo chữ cho DynamicIsland, ô tên việc và co chữ tự động giống Kaitun Blox Fruits
local Lighting = game:GetService("Lighting") -- [THÊM MỚI] quản lý LennoxBlur khi đóng/mở Dashboard
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService") -- [THÊM MỚI] quản lý tắt toàn bộ âm thanh game khi bật BoostFps

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

local TARGET_PLACE_ID = 127888232241302

-- Dọn phiên chạy cũ & cấp mã phiên duy nhất chống autoexec/queue_on_teleport chạy chồng nhiều UI
local Env = (typeof(getgenv) == "function" and getgenv()) or _G
local MyBootToken = (tonumber(Env.__LENNOX_APL_BOOT_ID) or 0) + 1 -- [THÊM MỚI] mã phiên tăng dần để các luồng cũ tự hủy ngay lập tức
Env.__LENNOX_APL_BOOT_ID = MyBootToken -- [THÊM MỚI]
if type(Env.__LENNOX_APL_INSTANCE) == "table" and type(Env.__LENNOX_APL_INSTANCE.Stop) == "function" then
	pcall(function()
		Env.__LENNOX_APL_INSTANCE:Stop()
	end)
end

local function SweepDestroyAllLennoxHuds(extraParent) -- [THÊM MỚI] quét xóa sạch mọi bản Lennox_HUD trùng trên gethui/CoreGui/PlayerGui
	local roots = { CoreGui, LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui") or nil, extraParent } -- [THÊM MỚI]
	if typeof(gethui) == "function" then -- [THÊM MỚI]
		local okHui, hui = pcall(gethui) -- [THÊM MỚI]
		if okHui and hui then -- [THÊM MỚI]
			table.insert(roots, hui) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	for _, root in ipairs(roots) do -- [THÊM MỚI]
		if root then -- [THÊM MỚI]
			pcall(function() -- [THÊM MỚI]
				for _, ch in ipairs(root:GetChildren()) do -- [THÊM MỚI]
					if ch.Name == "Lennox_HUD" or ch.Name == "LENNOX_APL_HUD" then -- [THÊM MỚI]
						ch:Destroy() -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
end -- [THÊM MỚI]
SweepDestroyAllLennoxHuds(nil) -- [THÊM MỚI]

-- ============================================================================
-- 1. TIỆN ÍCH EXECUTOR & BỘ NHỚ LOG (KHÔNG GHI FILE .TXT THEO QUY TẮC LENNOX)
-- ============================================================================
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

local LastTimedLogs = {} -- [THÊM MỚI] tránh spam cùng 1 dòng log liên tục mỗi giây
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

-- [THÊM MỚI] Kiểm tra phần tử UI có thực sự hiển thị trên màn hình (tất cả khung cha Visible=true và ScreenGui Enabled=true)
local function IsGuiVisible(inst) -- [THÊM MỚI]
	if typeof(inst) ~= "Instance" then -- [THÊM MỚI]
		return false -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local cur = inst -- [THÊM MỚI]
	while cur do -- [THÊM MỚI]
		if cur:IsA("ScreenGui") then -- [THÊM MỚI]
			return cur.Enabled == true -- [THÊM MỚI]
		elseif cur:IsA("GuiObject") then -- [THÊM MỚI]
			if not cur.Visible then -- [THÊM MỚI]
				return false -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		cur = cur.Parent -- [THÊM MỚI]
	end -- [THÊM MỚI]
	return false -- [THÊM MỚI]
end -- [THÊM MỚI]

-- [SỬA] Hàm kích hoạt nút GuiButton thuần Lua 100% (chạy callback Activated trong task.spawn để không lỗi yield khi nút gọi InvokeServer)
local function TriggerGuiButton(btn)
	if typeof(btn) ~= "Instance" or not btn:IsA("GuiButton") then
		return false
	end
	if not IsGuiVisible(btn) or btn.AbsoluteSize.X < 4 or btn.AbsoluteSize.Y < 4 then -- [SỬA] chặn bấm nhầm nút nằm trong khung cha đang ẩn
		return false
	end

	local firedRealConn = false
	if typeof(getconnections) == "function" then
		for _, sig in ipairs({ btn.Activated, btn.MouseButton1Click }) do -- [SỬA] chỉ kích hoạt signal hành động thật, bỏ MouseButton1Down/Up (chỉ là hiệu ứng lún nút của UIKit)
			local okConn, list = pcall(getconnections, sig)
			if okConn and type(list) == "table" and #list > 0 then
				for _, conn in ipairs(list) do
					if conn.Enabled ~= false then -- [THÊM MỚI]
						if type(conn.Function) == "function" then -- [SỬA] ưu tiên task.spawn(conn.Function) để callback gọi InvokeServer + Destroy không bị đứt giữa chừng
							task.spawn(conn.Function) -- [SỬA]
							firedRealConn = true
						elseif type(conn.Fire) == "function" then -- [SỬA]
							local okFire = pcall(function() -- [SỬA]
								conn:Fire()
							end)
							if okFire then -- [THÊM MỚI]
								firedRealConn = true
							end -- [THÊM MỚI]
						end
					end -- [THÊM MỚI]
				end
			end
			if firedRealConn then -- [THÊM MỚI] đã kích hoạt Activated thì dừng, không bắn trùng sang signal thứ 2
				break -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end
	end

	if not firedRealConn and typeof(firesignal) == "function" then
		local okSig = pcall(firesignal, btn.Activated) -- [SỬA]
		if not okSig then -- [THÊM MỚI]
			okSig = pcall(firesignal, btn.MouseButton1Click) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		firedRealConn = okSig -- [SỬA]
	end

	return firedRealConn
end

-- ============================================================================
-- 2. CẤU HÌNH MẶC ĐỊNH & GỘP CONFIG TỪ LOADER (Chuẩn Kaitun Blox Fruits)
-- ============================================================================
local DEFAULT_CONFIG = {
	-- [SỬA] Tách riêng BoostFps (tắt toàn bộ hiệu ứng, đồ họa, âm thanh gây lag/nóng, KHÔNG màn đen) và BlackScreen (bật màn đen)
	BoostFps = false, -- [SỬA]
	FpsCap = 30,
	BlackScreen = false, -- [SỬA] thay RemoveSFX thành BlackScreen

	-- [SỬA] Cấu hình Webhook dạng bảng tính theo giây (mặc định tự báo khi nổ Limited / Secret / Divine và tự che username)
	Webhook = { -- [SỬA]
		Enabled = false, -- [SỬA]
		URL = "", -- [SỬA]
		Interval = 300, -- [SỬA] tính theo giây
	}, -- [SỬA]

	-- [SỬA] Danh sách khóa & giữ lại trong kho (chỉ bảo vệ chống bán / rã / fuse / tiêu thẻ / roll đè, KHÔNG ép mang đồ/tướng yếu ra trận)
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
			"Frost Chimera", -- [THÊM MỚI] Divine Pet sự kiện Update 4 Pixelmas
			"Ten-Tails",
			"Cursed Queen",
			"Aurora Wolf", -- [THÊM MỚI] Secret Pet từ Winter Egg Update 4
			"Wheel Guardian",
		},
		Gear = {
			"Golden Dragon Cannon",
			"Heavenly Dragon Mantle",
			"Abyssal Carapace",
			"Fused Devil Scythe",
			"Glacier Leash", -- [THÊM MỚI] Secret Gear rơi từ Krampus Raid Update 4
			"Gun Devil's Maw",
		},
		Crests = {
			"Void Monarch",
			"Celestial Sovereign",
			"Moonlight Miracle",
			"Twin Dragon Sovereign",
			"Drums of Liberation",
		},
	},

	General = {
		AutoFarm = true,
		AutoClearTutorial = true, -- [THÊM MỚI] tự động vượt hướng dẫn tân thủ trên acc trắng
		UnlockAllGamepasses = true, -- [THÊM MỚI] mở khóa toàn bộ Gamepass phía Client (autoskip Summon, instantcrest UI, VIP, Shop OWNED) mà không làm sai trần túi Server
		FpsCap = 30,
		AntiAfk = true,
		AutoRejoinOnKick = true,
		LoopIntervalSeconds = 0.35, -- [SỬA] giảm chu kỳ quét chính xuống 0.35s để bắt bảng kết quả & chuyển wave/ván tức thì
	},
	-- [SỬA] Đã xóa bảng CodesAndClaims khỏi Config; toàn bộ 9 tính năng nhận Offline, Codes, Daily, Group, Quests, Index, Milestones, Boss Bags, Guild & Tavern chạy cố định tự động trong source!
	Cooking = {
		AutoCookAndEat = true,
		FarmingFood = "Taiyaki",
		BossRaidFood = "Deluxe Sushi",
		FallbackFood = "Meat on Bone",
	},
	TeamAndHeroes = {
		AutoEquipBestTeam = true,
		AutoApplyDuplicates = true, -- [THÊM MỚI] tự cộng Grade (+1..+5) cho tướng trùng để tăng chỉ số & lấy thưởng Bond +5,000 Gems
		AutoLevelHeroes = true,
		AutoAwakenMythics = true,
		AutoBondFocus = true, -- [THÊM MỚI] tự xoay Bond Focus sang tướng trong đội hình chính chưa max Bond Lv.10
		AutoSkillTree = true, -- [THÊM MỚI] tự nâng Skill Tree khi game mở khóa tính năng (Shared.SkillTree.Enabled)
		UseSecretItemsFromBag = false,
		PriorityHeroes = { -- [SỬA] cập nhật bảng xếp hạng Meta Update 3.2 (Divine, 5 Secret, 15 Mythic, 12 Top Legendary/Epic Awaken)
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
		-- [SỬA] Đổi SummonMode -> Mode, "Banner" -> "Summon" theo yêu cầu:
		--   "Gems"   = Chỉ farm & tích Gem, KHÔNG dùng Gem để quay
		--   "Summon" = Có Gem là quay theo cấu hình Banner / Luck / Amount bên dưới
		Mode = "Summon", -- [SỬA] "Gems" | "Summon" (vẫn tương thích ngược nếu cấu hình cũ truyền SummonMode / "Banner")
		SummonBannerType = "Standard", -- [THÊM MỚI] "Standard" | "Limited" | "Both"
		SummonLuck = "normal", -- [THÊM MỚI] "normal" | "gold" | "diamond" | "auto"
		SummonAmount = 50, -- [THÊM MỚI] 1 | 10 | 50 | "max" (tự chọn lớn nhất đủ tiền trong 50 -> 10 -> 1)
		-- [THÊM MỚI] Để trống {} = quay TẤT CẢ banner! Điền tên (VD {"Devil's Footprints", "Guardian Overseer"}) = tích Gem, CHỈ gặp 1 trong các tên đó mới quay!
		TargetStandardBanners = {},
		TargetLimitedBanners = {},
		AutoClaimDailyFreeX10 = true, -- [THÊM MỚI] nhận lượt quay x10 miễn phí mỗi 24h trên Standard Banner (không tốn Gem)
		AutoSummonHeroes = true,
		SummonBatch10 = true,
		SummonTier = "normal", -- Giữ tương thích ngược với SummonLuck
		MinGemsReserve = 0, -- [SỬA] 0 = có đủ Gem là quay theo SummonMode; tăng lên nếu muốn giữ quỹ Gem dự phòng
		FoundationTargetPower = 160000, -- [THÊM MỚI] mốc lực chiến nền móng (đủ thông World 1 9-5, quét 10/10 Vĩ Thú & cày Abyss Raid trước khi chuyển sang Config người dùng)
		EarlyBuildMinTeamCount = 4,
		StopSummonIfOwnDivine = false,
		AutoHatchPetEggs = true,
		AutoHatchBeastEggs = true,
		AutoHatchWinterEggs = true, -- [THÊM MỚI] mở Winter Egg theo Config (tắt false sẽ giữ nguyên trứng sự kiện trong Balo)
		AutoOpenCharmCapsules = true, -- [THÊM MỚI] mở Charm Capsule / Christmas Charm Capsule theo Config
		AutoEquipBestPet = true,
		AutoFusePets = true, -- [THÊM MỚI] tự hợp nhất Pet trùng vào bản mạnh nhất để nâng Sao (tối đa 5 sao)
		AutoSellExtraPets = true, -- [THÊM MỚI] tự bán Pet Rare/Epic dư không sao không shiny khi túi Pet gần đầy
		AutoLockBestPets = true, -- [THÊM MỚI] tự khóa Pet Divine/Secret/Shiny và Pet trong KeepList.Pets
		PriorityPets = {
			"Wish Dragon",
			"Frost Chimera", -- [THÊM MỚI] Divine Pet Update 4
			"Ten-Tails",
			"Cursed Queen",
			"Aurora Wolf", -- [THÊM MỚI] Secret Pet Update 4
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
		AutoGearAutoSalvage = true, -- [THÊM MỚI] tự cấu hình Auto-Salvage phía server giữ đồ hiếm/S-tier, rã đồ thấp lấy Ore+Gems
		AutoEquipBestGear = true, -- [THÊM MỚI] tự gắn 2 món trang bị mạnh nhất cho từng tướng trong đội hình chính (tránh trùng tên)
		AutoLockBestGear = true, -- [THÊM MỚI] tự khóa đồ Divine/Secret/Limited/Tier X và đồ trong KeepList.Gear
		AutoUpgradeGear = true,
		MaxSafeUpgradeLevel = 5,
		AutoLimitBreakWithDupes = true, -- [SỬA] chỉ tự ghép đồ trùng +5 -> +10 cho Common..Legendary (r<=4, tốn 0 Gems + 1 phôi); giữ nguyên Mythic+ (r>=5) để Trade
		AutoReforgeStats = true, -- [SỬA] cố định tự tẩy chỉ số cho 8 trang bị đang mặc trên đội hình chính
		MinOreReserve = 15000,
		KeepReforgeTiers = { "S", "A" },
	},
	Combat = {
		Mode = "All", -- [SỬA] "All" | "Infinite" | "Story" | "Raid"
		AutoBattleAndSpecial = true, -- [SỬA] tự bật nút AUTO trong HUD để tướng tự tung Ultimate & kỹ năng trang bị
		AutoFightSecretBoss = true, -- [THÊM MỚI] tự bấm FIGHT! ngay khi popup Golden Sky Emperor xuất hiện (trước khi đếm ngược 10s hết hạn)
		AutoUseReviveToken = false, -- [THÊM MỚI] false = Give Up khi thua để tiết kiệm Token; true = dùng Revive Token nếu có (tuyệt đối không tiêu Robux)
		AutoElementalRush = true, -- [THÊM MỚI] tự đánh Elemental Rush khi đội hình khắc hệ đủ mạnh
		PrioritizeWorldBoss = true,
		PrioritizeTailedBeastRush = true,
		PreferredRaid = "Auto",
		PreferredDifficulty = "Highest",
		MinLevelForRaidPivot = 1, -- [SỬA] Solo Raid không khóa Lv.55, mở ngay khi đủ Rec. Power của Boss
		MinPowerForRaid = 30000, -- [SỬA] khớp chuẩn Rec. Power 30,000 của Arsenal Horror Normal
		MinPowerForBeastRush = 41500, -- [SỬA] khớp chuẩn Rec. Power 41,500 của Nhất Vĩ (One-Tailed Sand Tanuki)
	},
}

local function MergeTables(base, override)
	local result = {}
	for k, v in pairs(base) do
		if type(v) == "table" then
			local isArrayOrEmpty = (#v > 0) or (next(v) == nil) -- [SỬA] giữ nguyên mảng người dùng truyền ngay cả khi mặc định là {} (VD TargetStandardBanners)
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
			if type(override) == "table" and override[k] ~= nil and (type(override[k]) == type(v) or (k == "SummonAmount" and (type(override[k]) == "number" or type(override[k]) == "string"))) then -- [SỬA] cho phép SummonAmount là số (1/10/50) hoặc chữ ("max")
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

-- [SỬA] Tương thích ngược khóa cũ & khóa cứng toàn bộ tính năng tự động đã chuyển vào trong source
if type(RawUserConfig) == "table" then
	if type(RawUserConfig.FpsBoost) == "boolean" and RawUserConfig.BoostFps == nil then
		Config.BoostFps = RawUserConfig.FpsBoost
	end
	if RawUserConfig.RemoveSFX == true then -- [THÊM MỚI] tương thích ngược nếu cấu hình cũ còn truyền RemoveSFX
		Config._LegacyMuteSFX = true -- [THÊM MỚI]
	end -- [THÊM MỚI]
	if type(RawUserConfig.General) == "table" then
		if type(RawUserConfig.General.LowCpuWhiteScreen) == "boolean" and RawUserConfig.BlackScreen == nil then -- [SỬA] ánh xạ đúng sang BlackScreen, không bật nhầm vào BoostFps
			Config.BlackScreen = RawUserConfig.General.LowCpuWhiteScreen -- [SỬA]
		end
		if tonumber(RawUserConfig.General.FpsCap) and RawUserConfig.FpsCap == nil then
			Config.FpsCap = tonumber(RawUserConfig.General.FpsCap)
		end
	end
	if type(RawUserConfig.SummonAndRoll) == "table" then
		local sr = RawUserConfig.SummonAndRoll
		if sr.SummonLuck == nil and type(sr.SummonTier) == "string" then
			Config.SummonAndRoll.SummonLuck = sr.SummonTier
		end
		if sr.Mode == nil and sr.SummonMode == nil and sr.AutoSummonHeroes == false then -- [SỬA]
			Config.SummonAndRoll.Mode = "Gems" -- [SỬA]
		end
	end
	if type(RawUserConfig.Webhook) == "table" then -- [SỬA] chuẩn hóa bảng Webhook = { Enabled, URL, Interval (giây) }
		local wh = RawUserConfig.Webhook
		if type(wh.Enabled) == "boolean" then
			Config.Webhook.Enabled = wh.Enabled -- [SỬA]
		end
		local rawUrl = (type(wh.URL) == "string" and #wh.URL > 0 and wh.URL) or (type(wh.Url) == "string" and #wh.Url > 0 and wh.Url) or nil -- [SỬA]
		if rawUrl then -- [SỬA]
			Config.Webhook.URL = rawUrl -- [SỬA]
		end
		if tonumber(wh.Interval) then -- [SỬA]
			Config.Webhook.Interval = tonumber(wh.Interval) -- [SỬA]
		elseif tonumber(wh.IntervalMinutes) then -- [SỬA]
			Config.Webhook.Interval = tonumber(wh.IntervalMinutes) * 60 -- [SỬA]
		end
	else -- [THÊM MỚI] tương thích ngược nếu cấu hình cũ truyền khóa phẳng cấp ngoài
		if type(RawUserConfig.WebhookEnabled) == "boolean" then -- [THÊM MỚI]
			Config.Webhook.Enabled = RawUserConfig.WebhookEnabled -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if type(RawUserConfig.WebhookUrl) == "string" and #RawUserConfig.WebhookUrl > 0 then -- [THÊM MỚI]
			Config.Webhook.URL = RawUserConfig.WebhookUrl -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if tonumber(RawUserConfig.WebhookIntervalMinutes) then -- [THÊM MỚI]
			Config.Webhook.Interval = tonumber(RawUserConfig.WebhookIntervalMinutes) * 60 -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
end

-- [THÊM MỚI] Cố định 100% các phân hệ tự động chạy trực tiếp trong source (đã bỏ khỏi Config người dùng)
Config.General.AutoFarm = true -- [THÊM MỚI]
Config.General.AutoClearTutorial = true -- [THÊM MỚI]
Config.General.UnlockAllGamepasses = true -- [THÊM MỚI]
Config.General.AntiAfk = true -- [THÊM MỚI]
Config.General.AutoRejoinOnKick = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoEquipBestTeam = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoApplyDuplicates = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoLevelHeroes = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoAwakenMythics = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoBondFocus = true -- [THÊM MỚI]
Config.TeamAndHeroes.AutoSkillTree = true -- [THÊM MỚI]
Config.TeamAndHeroes.UseSecretItemsFromBag = false -- [THÊM MỚI] mặc định giữ thẻ Secret/Divine trong Bag không khóa giao dịch
Config.SummonAndRoll.AutoClaimDailyFreeX10 = true -- [THÊM MỚI]
Config.SummonAndRoll.StopSummonIfOwnDivine = false -- [THÊM MỚI]
Config.SummonAndRoll.AutoEquipBestPet = true -- [THÊM MỚI]
Config.SummonAndRoll.AutoSellExtraPets = true -- [THÊM MỚI]
Config.SummonAndRoll.AutoRollCrests = true -- [THÊM MỚI]
Config.SummonAndRoll.MinCrestTokensReserve = 0 -- [SỬA] giai đoạn xoay vòng lên Mythic không giữ cặn, giai đoạn săn Secret gom đủ 1,000 Token mới xả
Config.SummonAndRoll.CrestSecretBatchThreshold = 1000 -- [THÊM MỚI] chỉ mở chế độ tích 1,000 Token xả một mạch khi cả 4 tướng chính đã có Mythic đúng vai trò
Config.KeepList.Crests = {} -- [SỬA] bỏ danh sách Crest thủ công, dùng bộ nhận diện 14 Crest thật theo vai trò trong source
Config.SummonAndRoll.KeepCrests = {} -- [SỬA]
Config.Combat.AutoBattleAndSpecial = true -- [THÊM MỚI]
Config.Combat.AutoFightSecretBoss = true -- [THÊM MỚI]
Config.Combat.AutoUseReviveToken = false -- [THÊM MỚI] chỉ dùng Revive Token miễn phí khi Secret Boss còn < 30% máu
Config.Combat.AutoElementalRush = true -- [THÊM MỚI]
local COMBAT_MODE_ALIASES = { -- [THÊM MỚI] chuẩn hóa tên mới Combat.Mode ("All"|"Infinite"|"Story"|"Raid") & tương thích ngược tên cũ
	all = "All", -- [THÊM MỚI]
	smartkaitun = "All", -- [THÊM MỚI]
	infinite = "Infinite", -- [THÊM MỚI]
	infiniteonly = "Infinite", -- [THÊM MỚI]
	story = "Story", -- [THÊM MỚI]
	storyonly = "Story", -- [THÊM MỚI]
	raid = "Raid", -- [THÊM MỚI]
	raidonly = "Raid", -- [THÊM MỚI]
} -- [THÊM MỚI]
Config.Combat.Mode = COMBAT_MODE_ALIASES[string.lower(tostring(Config.Combat.Mode or "All"))] or "All" -- [THÊM MỚI]
Config.Blacksmith.AutoGearAutoSalvage = true -- [THÊM MỚI] cố định tự động rã đồ cùi & tháo đồ tướng dự bị
Config.Blacksmith.AutoEquipBestGear = true -- [THÊM MỚI] cố định tự đeo 2 trang bị tốt nhất cho 4 tướng đội chính
Config.Blacksmith.AutoLockBestGear = true -- [THÊM MỚI] cố định tự khóa đồ Divine/Secret/Limited/Tier X & KeepList.Gear
Config.Blacksmith.AutoUpgradeGear = true -- [THÊM MỚI] cố định chỉ dùng Gems nâng trang bị đội chính lên tối đa +5
Config.Blacksmith.MaxSafeUpgradeLevel = 5 -- [THÊM MỚI] khóa trần +5 bằng Gems
Config.Blacksmith.AutoLimitBreakWithDupes = true -- [SỬA] tự ghép +5 -> +10 cho đồ Common..Legendary (r<=4, 0 Gems + 1 phôi); tuyệt đối KHÔNG ghép Mythic+ (r>=5) để Trade
Config.Blacksmith.AutoReforgeStats = true -- [THÊM MỚI] cố định tự tẩy chỉ số 8 trang bị Mythic+ đang mặc trên đội chính
Config.Blacksmith.MinOreReserve = 15000 -- [THÊM MỚI] giữ quỹ 15,000 Ore dự phòng rèn Medal & đồ Map
Config.Blacksmith.KeepReforgeTiers = { "S", "A" } -- [THÊM MỚI] giữ từ hạng A/S/S+/X trở lên
Config.Combat.PrioritizeWorldBoss = true -- [THÊM MỚI] cố định tự ưu tiên đánh World Boss khi mở cửa
Config.Combat.PrioritizeTailedBeastRush = true -- [THÊM MỚI] cố định tự ưu tiên đánh Tailed Beast Rush mỗi giờ khi đủ Power
Config.Combat.PreferredDifficulty = "Highest" -- [THÊM MỚI] cố định chọn độ khó Raid cao nhất thắng được (tự lùi bậc nếu thua)
Config.Combat.MinLevelForRaidPivot = 1 -- [THÊM MỚI]
Config.Combat.MinPowerForRaid = 30000 -- [THÊM MỚI]
Config.Combat.MinPowerForBeastRush = 41500 -- [THÊM MỚI]

Config.General.LoopIntervalSeconds = 0.35 -- [SỬA] cố định chu kỳ quét nhanh 0.35s
Config.FpsCap = math.clamp(tonumber(Config.FpsCap) or tonumber(Config.General.FpsCap) or 30, 10, 240)
Config.General.FpsCap = Config.FpsCap
do -- [THÊM MỚI] để trống hoặc <= 0 = tắt báo cáo định kỳ, vẫn báo đồ rơi khi có gắn webhook
	local hasWhTable = type(RawUserConfig) == "table" and type(RawUserConfig.Webhook) == "table" -- [THÊM MỚI]
	local rawWhInt = hasWhTable and RawUserConfig.Webhook.Interval or nil -- [THÊM MỚI]
	local isEmptyWhInt = (rawWhInt == nil) or (type(rawWhInt) == "string" and rawWhInt:match("^%s*$") ~= nil) -- [THÊM MỚI]
	local hasLegacyInt = type(RawUserConfig) == "table" and (tonumber(RawUserConfig.WebhookIntervalMinutes) ~= nil or (hasWhTable and tonumber(RawUserConfig.Webhook.IntervalMinutes) ~= nil)) -- [THÊM MỚI]
	if (hasWhTable and isEmptyWhInt and not hasLegacyInt) or (tonumber(rawWhInt) ~= nil and tonumber(rawWhInt) <= 0) then -- [THÊM MỚI]
		Config.Webhook.Interval = 0 -- [THÊM MỚI]
	else -- [THÊM MỚI]
		Config.Webhook.Interval = math.clamp(tonumber(Config.Webhook.Interval) or 300, 10, 86400) -- [SỬA] tính theo giây (10s..24h)
	end -- [THÊM MỚI]
end -- [THÊM MỚI]

-- ============================================================================
-- 3. HỆ THỐNG KEY LENNOX (4 LOẠI KEY + CHẾ ĐỘ FREE TEST)
-- ============================================================================
local KEY_CONFIG = {
	Enabled = false,
	ProductRoute = "apl_kaitun",
	ApiBaseUrl = "https://api.lennoxhub.example/v1", -- FILL: Thay bằng domain Cloudflare Worker thật khi mở bán Key
	HeartbeatSeconds = 60,
	SupportedTiers = {
		FREE_TEST = { Label = "FREE TEST", MaxTabs = -1, RequiresHwid = false },
		FREE_1DAY = { Label = "FREE 24H", MaxTabs = 1, RequiresHwid = true },
		PAID_TAB_MONTH = { Label = "MONTHLY TAB", MaxTabs = 5, RequiresHwid = false },
		PAID_HWID = { Label = "HWID UNLIMITED", MaxTabs = -1, RequiresHwid = true },
		LIFETIME = { Label = "LIFETIME VIP", MaxTabs = -1, RequiresHwid = true },
	},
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

-- ============================================================================
-- 4. THEO DÕI THỜI GIAN SESSION & TỔNG THỜI GIAN ACC CHẠY (TimeTracker)
-- ============================================================================
local TimeTracker = {
	SessionStartClock = os.clock(),
	PriorAccountSeconds = tonumber(Env.__LENNOX_APL_PRIOR_SECONDS) or 0,
	StateFolder = "LennoxHubKaitun", -- [SỬA] dùng chung thư mục lưu bộ đếm giây với Kaitun Blox Fruits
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

-- ============================================================================
-- 5. CƠ SỞ DỮ LIỆU META CHUẨN CỦA ANIME PIXEL LEGENDS (VERIFIED META_DB)
-- ============================================================================
local META_DB = {
	LevelGatedCodes = {
		{ Code = "PIXELMAS", MinLevel = 25, Summary = "50K Gems, 15K Ore, 500 Crest Tokens" }, -- [THÊM MỚI] code Update 4 Pixelmas mốc Lv.25
		{ Code = "CONTRACTQUEEN", MinLevel = 25, Summary = "50K Gems, 15K Ore, 500 Crest Tokens" }, -- [THÊM MỚI] code mốc Lv.25 mở vốn sớm trước Lv.30
		{ Code = "50KCCU", MinLevel = 30, Summary = "200K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "100KCCU", MinLevel = 40, Summary = "300K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "150KCCU", MinLevel = 50, Summary = "300K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "200KCCU", MinLevel = 50, Summary = "150K Gems, 50K Ore, 500 Crest Tokens" },
		{ Code = "310KCCU", MinLevel = 55, Summary = "450K Gems, 100K Ore, 1,500 Crest Tokens" },
	},
	Heroes = { -- [SỬA] chuẩn hóa bảng Meta Update 3.2 (bao phủ cả tên gốc lẫn tên sau Awaken)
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
	TeamUps = { -- [THÊM MỚI] các tổ hợp kích duyên cùng bộ anime (+30%..70% ATK & hiệu ứng đầu Wave)
		{ "overseer", "sorcerer" }, -- Pure-White Devil + Sorcerer King (The Great Tomb)
		{ "firefoot", "flamemask" }, -- Devil's Footprints + Masked Flame Swordswoman
		{ "ashknight", "antimagic", "windspirit" }, -- Black Clover Trio
		{ "crimsonhound", "sawtooth" }, -- The Queen's Hounds Duo
		{ "swordsman", "hawk" }, -- Black Swordsman + White Hawk (Golden Age)
		{ "knight", "swordsman" }, -- Phantom Knight + Black Swordsman
		{ "pride", "goddess" }, -- Lion of Pride + Silver Princess
		{ "herox", "herohunter" }, -- Number One Hero + Hero Hunter
		{ "herohunter", "bald" }, -- Hero Hunter + Bald Hero
		{ "limitless", "curse" }, -- Blindfold Sorcerer + Cursed King
		{ "chise", "elias" }, -- Sleigh Beggy + Thorn Mage
		{ "surgeon", "rubber" }, -- Surgeon Pirate + Rubber Captain
	},
	Pets = {
		["Wish Dragon"] = { Rarity = "Divine", Egg = "Pet Egg", DropRate = "0.001%", Role = "Support", Weight = 1000 },
		["Frost Chimera"] = { Rarity = "Divine", Egg = "Frost Crystal", DropRate = "0.01%", Role = "Attack/Freeze", Weight = 995 }, -- [THÊM MỚI] Divine Pet Update 4 Pixelmas
		["Ten-Tails"] = { Rarity = "Secret", Egg = "Beast Egg", DropRate = "0.5%", Role = "Attack/Boss", Weight = 980 },
		["Cursed Queen"] = { Rarity = "Secret", Egg = "Pet Egg", DropRate = "0.01%", Role = "Attack", Weight = 960 },
		["Aurora Wolf"] = { Rarity = "Secret", Egg = "Winter Egg", DropRate = "Secret", Role = "Attack/Frost", Weight = 950 }, -- [THÊM MỚI] Secret Pet Update 4 Winter Egg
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
		["Glacier Leash"] = { Rarity = "Secret", Role = "DPS/Frost", Source = "Krampus Raid", Weight = 948 }, -- [THÊM MỚI] Secret Gear Update 4 Krampus Raid
		["Gun Devil's Maw"] = { Rarity = "Secret", Role = "DPS", Source = "Arsenal Horror / Gun Devil Raid", Weight = 945 },
		["Staff of Seven Jewels"] = { Rarity = "Secret", Role = "Support", Source = "Siege Golem Raid", Weight = 935 },
	},
	Crests = { -- [SỬA] bảng chuẩn xác thực từ Shared.Crests.Defs (2 Secret r=5 + 3 Mythic r=4 theo đúng vai trò)
		["Void Monarch"] = { Id = "crest_void", Rarity = "Secret", Role = "DPS", Weight = 1000 }, -- [SỬA] +30% HP, +25% ATK, +25% SP, +15% DEF, +15% SPD, +20% EN
		["Celestial Sovereign"] = { Id = "crest_celestial", Rarity = "Secret", Role = "Tank", Weight = 995 }, -- [SỬA] +40% HP, +20% ATK, +20% SP, +25% DEF, +10% SPD, +25% EN
		["Drums of Liberation"] = { Id = "crest_drums", Rarity = "Mythic", Role = "DPS", Weight = 950 }, -- [SỬA] +30% ATK, +25% SPD, +10% DODGE
		["Moonlight Miracle"] = { Id = "crest_moon", Rarity = "Mythic", Role = "Tank", Weight = 945 }, -- [SỬA] +45% HP, +15% DEF, +5% LIFESTEAL
		["Twin Dragon Sovereign"] = { Id = "crest_twin", Rarity = "Mythic", Role = "Support", Weight = 945 }, -- [SỬA] +40% SP, +30% EN, +12% CRIT
	}, -- [THÊM MỚI]
}

local RARE_RARITIES = {
	Divine = true,
	Secret = true,
	Limited = true, -- [THÊM MỚI] mặc định thông báo cả vật phẩm/tướng/pet bậc Limited
}

-- ============================================================================
-- 6. KHO DỮ LIỆU CHUNG (ScriptStorage — Luồng UI chỉ đọc bảng này)
-- ============================================================================
-- [THÊM MỚI] Bộ 11 icon pixel gốc xác minh từ game Anime Pixel Legends (UI V14)
local ICON_SPRITES = {
	gems = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 0, RectOffsetY = 120, RectSizeX = 96, RectSizeY = 96 }, -- HUD Gems.BlueGems.i_gem
	ore = { AssetId = "rbxassetid://101598483048265", RectOffsetX = 198, RectOffsetY = 33, RectSizeX = 32, RectSizeY = 32 }, -- HUD Blacksmith.h_ore / UIIcon("h_ore")
	crests = { AssetId = "rbxassetid://102192636377134", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 }, -- Images.crest_token
	mythic = { AssetId = "rbxassetid://77068256854683", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 }, -- Images.mythic_token
	scrolls = { AssetId = "rbxassetid://115387356502135", RectOffsetX = 194, RectOffsetY = 0, RectSizeX = 96, RectSizeY = 96 }, -- Bag Item_scroll_l.Art
	eggs = { AssetId = "rbxassetid://102529259639265", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 }, -- Images.pet_egg
	power = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 68, RectOffsetY = 51, RectSizeX = 16, RectSizeY = 16 }, -- HUD panel.TeamPower.i_power
	level = { AssetId = "rbxassetid://124610969362884", RectOffsetX = 119, RectOffsetY = 51, RectSizeX = 16, RectSizeY = 16 }, -- HUD Quests.i_up
	story = { AssetId = "rbxassetid://119876249773268", RectOffsetX = 97, RectOffsetY = 97, RectSizeX = 96, RectSizeY = 96 }, -- HUD Quests.i_story
	wave = { AssetId = "rbxassetid://119876249773268", RectOffsetX = 194, RectOffsetY = 97, RectSizeX = 96, RectSizeY = 96 }, -- [SỬA] UIIcon("h_infinite") = (194, 97) trên atlas 96x96 (stride 97)
	bag = { AssetId = "rbxassetid://129369162524053", RectOffsetX = 0, RectOffsetY = 0, RectSizeX = 0, RectSizeY = 0 }, -- [THÊM MỚI] HUD Menu.Tab_bag.ic_bag xác minh từ log ScanIcons
}

local ScriptStorage = {
	Running = true,
	IconSprites = ICON_SPRITES, -- [THÊM MỚI] bảng Lua thuần 11 icon gốc cho UI V14
	InventorySummary = { Heroes = {}, Pets = {}, Gear = {} }, -- [THÊM MỚI] bảng Lua thuần dùng chung cho BAG (UI V14) & Inventory (Webhook)
	AdapterBound = false,
	MappedRemoteCount = 0,
	TotalRemoteTarget = 0,
	CurrentTask = "Initializing LENNOX Kaitun...",
	SubTask = "Scanning RollBrawl HUD & Remotes...", -- [THÊM MỚI] dòng Sub Task đồng bộ với DynamicIsland & Dashboard
	ControllerName = "BootLoader", -- [THÊM MỚI] nhãn góc dưới-phải ô MAIN TASK giống Kaitun Blox Fruits
	PlayerData = {
		Level = 1,
		Power = 0, -- [THÊM MỚI] Team Power đọc trực tiếp từ LocalPlayer Attribute "Power"
		VIP = false,
		Gems = 0,
		PaidGems = 0,
		StartGems = nil,
		Ore = 0,
		CrestTokens = 0,
		MythicTokens = 0, -- [THÊM MỚI] đồng bộ từ DataBridge cho UI V14
		Scrolls = { l = 0, m = 0, s = 0 }, -- [THÊM MỚI] đồng bộ từ DataBridge cho UI V14
		BestStoryText = "1-1", -- [THÊM MỚI] màn Story cao nhất đã qua (Ch-St) cho UI V14
		InGamePlaytime = 0,
		ActiveFood = "None",
		WaveBanner = "Wave 1", -- [THÊM MỚI] sóng hiện tại hoặc chế độ đang đánh trên RollBrawl.HUD
		BestWave = 0, -- [THÊM MỚI] sóng Infinite cao nhất từng đạt (PlayerData.Data.best)
		CurrentWave = 1, -- [THÊM MỚI] sóng Infinite hiện tại (PlayerData.Data.wave)
		TutorialStep = 0, -- [THÊM MỚI] mốc Tutorial thật từ server (0=acc trắng, 1=đã quay miễn phí, 2=hoàn tất)
		ActiveInstance = "Infinite", -- [THÊM MỚI] phân biệt đang đánh Infinite / Story / Raid / Rush / ElemRush / WorldBoss
		WorldBossTimerText = "",
		TutorialActive = false,
		TutorialCompleted = false,
		SecretBossModalOpen = false,
		TeamFellModalOpen = false,
	},
	LiveSnapshot = nil, -- [THÊM MỚI] Ảnh chụp bảng Lua thuần do Luồng 2A (DataBridgeThread) đổ ra, Luồng 2B & UI chỉ đọc
	PendingRareAlerts = {}, -- [THÊM MỚI] Hàng đợi thông báo nổ đồ Divine/Secret do Luồng 2A ghi và Luồng 2B gửi Discord
	RedeemedCodes = {},
	OwnedHeroes = {},
	EquippedTeam = {}, -- Danh sách tối đa 4 tướng trên thanh Cards chiến đấu
	BagHeroItems = {},
	OwnedPets = {},
	EquippedPet = "None",
	EquippedPetSprite = nil, -- [THÊM MỚI] ảnh pixel thật của Pet đang đeo cho ô ACTIVE PET
	PetEggsCount = 0,
	BeastEggsCount = 0,
	WinterEggsCount = 0, -- [THÊM MỚI] đếm Winter Egg (trứng sự kiện Pixelmas trong Balo)
	OwnedGear = {},
	RareDropsSession = {},
	KnownRareFingerprints = {},
	BaselineSnapshotDone = false,
	Stats = {
		SummonsDone = 0,
		Wins = 0, -- [THÊM MỚI] đếm số trận thắng trong phiên cho footer UI V14
		Losses = 0, -- [THÊM MỚI] đếm số trận thua trong phiên cho footer UI V14
		LastWinClock = -9999, -- [THÊM MỚI] chống đếm trùng bảng kết quả thắng
		LastLossClock = -9999, -- [THÊM MỚI] chống đếm trùng thua giữa Revive và Result
		ActiveTaskLabel = nil, -- [THÊM MỚI] giữ nhãn TASK 1 dòng gọn khi đang trong trận
		EggsHatched = 0,
		SecretBossFights = 0,
		SecretBossActive = false, -- [THÊM MỚI] cờ đánh dấu đang trong trận Secret Boss Golden Sky Emperor
		LastSecretBossEngageClock = -9999, -- [THÊM MỚI] thời điểm nhận kèo đánh Secret Boss gần nhất
		LastSecretBossHpRatio = nil, -- [THÊM MỚI] tỷ lệ máu còn lại của Secret Boss (0..1) để xét dùng Revive Token < 30%
		LastActiveBossHpRatio = nil, -- [THÊM MỚI] tỷ lệ máu còn lại của Boss gần nhất trong mọi chế độ (Raid/Story/Rush/Elem) để tính mốc Power cần đạt
		LastBeastRushAttempt = 0,
		LastRaidFailClock = -9999, -- [SỬA] giữ biến cho tương thích nhưng đã thay bằng TargetPowerGates không khóa theo phút
		LastRushFailClock = -9999, -- [SỬA] giữ biến cho tương thích nhưng đã thay bằng TargetPowerGates không khóa theo phút
		ActiveRaidBossKey = nil, -- [THÊM MỚI] lưu Boss Raid đang đánh để ghi nhận bậc thắng/thua thực chiến
		ActiveRaidDiffId = nil, -- [THÊM MỚI] lưu độ khó Raid (1=Normal, 2=Nightmare, 3=Abyss/Blizzard) đang đánh
		ActiveStoryKey = nil, -- [THÊM MỚI] lưu khóa màn Story đang đánh ("story:stage:diffId") cho Cổng Power
		ActiveElemBossKey = nil, -- [THÊM MỚI] lưu khóa Boss Elemental Rush đang đánh ("elem:bossKey") cho Cổng Power
		TargetPowerGates = {}, -- [THÊM MỚI] Cổng Power thông minh thay thế toàn bộ khóa cứng 90s/300s/600s: mở ngay lập tức khi đủ RequiredPower hoặc đổi đội hình!
		CurrentTeamSig = "", -- [THÊM MỚI] chữ ký đội hình (4 tướng + Awaken + Pet + Charm) để phát hiện nâng cấp tức thì
		RaidFailBlocks = {}, -- [SỬA] giữ bảng trống cho tương thích ngược
		ClearedRaidTiers = {}, -- [THÊM MỚI] ghi nhận các cặp "bossKey:diffId" đã đánh thắng thực tế
		LastStoryFailClock = -9999, -- [SỬA] giữ biến cho tương thích nhưng đã thay bằng TargetPowerGates không khóa theo phút
		LastPixelmasClock = -9999, -- [THÊM MỚI] nhịp xử lý Pixelmas Quests / Shop / Frost Crystal
		LastDailyClaim = -9999, -- [SỬA] đặt -9999 để chạy ngay ở giây đầu tiên khi autoexec (tránh bị khóa 30s đầu)
		-- [THÊM MỚI] Bộ đếm hồi chiêu từng phân hệ giúp Kaitun chạy mượt, không spam Remote
		LastSettingsSync = -9999, -- [SỬA] đồng bộ cài đặt tối ưu (tipInf, 2x/3x, fx...) ngay ở nhịp đầu tiên
		ProbedServer3x = false, -- [THÊM MỚI] thử kích hoạt 3x phía Server ngay khi vào trận và khóa cứng >= 2x/3x
		LastInfiniteTipDismiss = 0, -- [THÊM MỚI] chống lặp vô hạn nếu popup InfiniteTip đang đóng
		LastOfflineDismiss = 0, -- [THÊM MỚI] chống lặp khi đóng/nhận bảng WELCOME BACK! (HUD.Offline)
		LastGroupClaimAttempt = -9999, -- [THÊM MỚI] giới hạn thử nhận quà Group mỗi 30 phút tránh gọi lặp mỗi 30s
		HybridModePhase = "Story", -- [THÊM MỚI] xoay vòng "Raid" <-> "Story" khi farm chung tất cả chế độ ở mốc >= 30K Power
		HybridPhaseRuns = 0, -- [THÊM MỚI] đếm số ván liên tiếp của pha hiện tại (mỗi pha 3 ván)
		LastGuildTavernCheck = -9999, -- [SỬA] chạy ngay lần quét Guild & Tavern đầu tiên khi vừa vào game
		GuildBossReady = false, -- [THÊM MỚI] cờ báo còn lượt Guild Boss ngày để rẽ vào ngay giữa nhịp chuyển ván Story/Raid
		LastSummonClock = -9999, -- [SỬA] sẵn sàng Summon ngay ở giây đầu
		LastSummonPullCount = 10, -- [THÊM MỚI] lưu số lượt quay gần nhất (1/10 vs 50) để căn sát trần Defs.SummonWait (1.1s / 2.1s)
		LastHeroManageClock = -9999, -- [SỬA] sẵn sàng đổi tướng/nâng cấp/Awaken ngay ở giây đầu
		LastPetManageClock = -9999, -- [SỬA] sẵn sàng đeo Pet mạnh nhất & ấp trứng ngay ở giây đầu
		LastCrestRollClock = -9999, -- [SỬA] sẵn sàng xử lý Crest ngay ở giây đầu
		CrestRoundRobinIdx = 1, -- [THÊM MỚI] con trỏ xoay vòng tướng 1 -> 2 -> 3 -> 4 -> 1 khi nâng dần lên Mythic đúng vai trò
		CrestBatchActive = false, -- [THÊM MỚI] cờ mở phiên xả khi đã tích đủ >= 1,000 Token ở giai đoạn săn Secret Crest
		ProbedBulkCrest = false, -- [THÊM MỚI] cờ thử lệnh Crest('bulk') 1 lần trên Server
		BulkCrestSupported = false, -- [THÊM MỚI] lưu trạng thái Server có chấp nhận Crest('bulk') hay không
		LastCookClock = -9999, -- [SỬA] sẵn sàng ăn buff Kitchen ngay ở giây đầu
		LastGearManageClock = -9999, -- [SỬA] sẵn sàng mặc đủ 8 ô phụ kiện ngay ở giây đầu
		LastCombatActionClock = 0,
		LastWorldBossViewClock = 0,
		LastAutoKeepSync = -9999, -- [SỬA] đồng bộ trạng thái Auto-Salvage động ngay khi vừa tải xong
		WorldBossDead = false,
		WorldBossEpoch = -1,
		GearEquipOrder = nil,
		LastFocusedFoeId = nil, -- [THÊM MỚI] lưu ID quái đang khóa mục tiêu để không bắn lặp TargetEvent
		SummonStatusHint = "", -- [THÊM MỚI] hiển thị lý do đang tích Gem / chờ Banner trên Sub Task
		ToldSecrets = {}, -- [THÊM MỚI] lưu các khóa Secret đã báo SecretTold(key) lên Server để không gửi lặp
		LastArenaActionClock = -9999, -- [THÊM MỚI] giãn cách kiểm tra & ghép trận Season Arena
		ArenaSeasonOpened = false, -- [THÊM MỚI] cờ gọi ArenaSeason('open') 1 lần/phiên để nhận rương hạng mùa nếu có
	},
}

local function FormatStoryStage(stageNum) -- [THÊM MỚI] đổi chỉ số màn (1..65) sang dạng Ch-St (VD 45 -> 9-5)
	local s = math.max(1, math.floor(tonumber(stageNum) or 1)) -- [THÊM MỚI]
	return string.format("%d-%d", math.floor((s - 1) / 5) + 1, ((s - 1) % 5) + 1) -- [THÊM MỚI]
end -- [THÊM MỚI]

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

-- ============================================================================
-- 7. TẦNG KẾT NỐI GAME (Gắn 100% ReplicatedStorage.Remotes.* + DataBridge Độc Lập)
-- ============================================================================
-- [SỬA] Hoàn thiện toàn bộ Remote gameplay đã xác minh từ Diagnostic V1..V4 (tuyệt đối bỏ qua Admin*/GiveGems/UnlockAll).
local REMOTE_MAP = {
	Tutorial = { ExactPath = "Remotes.Tutorial" },
	RedeemCode = { ExactPath = "Remotes.Code" },
	ClaimReward = { ExactPath = "Remotes.Claim" },
	GuildBoard = { ExactPath = "Remotes.Board" },
	Guild = { ExactPath = "Remotes.Guild" },
	CookFood = { ExactPath = "Remotes.Ramen" },
	SetTeam = { ExactPath = "Remotes.SetTeam" },
	TeamSlot = { ExactPath = "Remotes.TeamSlot" },
	TeamSave = { ExactPath = "Remotes.TeamSave" }, -- [THÊM MỚI] lưu cấu hình đội hình vào slot hiện tại
	LevelUpHero = { ExactPath = "Remotes.Level" },
	AwakenHero = { ExactPath = "Remotes.Evolve" },
	Bond = { ExactPath = "Remotes.Bond" },
	SkillAction = { ExactPath = "Remotes.Skill" }, -- [THÊM MỚI] nâng điểm Skill Tree khi game mở khóa
	SummonHero = { ExactPath = "Remotes.Roll" },
	SecretTold = { ExactPath = "Remotes.SecretTold" }, -- [THÊM MỚI] xác nhận thông báo nổ Secret để không kẹt popup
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
	ReviveAction = { ExactPath = "Remotes.Revive" }, -- [THÊM MỚI] xử lý popup Your Team Fell bằng Token hoặc Give Up
	TavernAction = { ExactPath = "Remotes.Tavern" }, -- [THÊM MỚI] thu hoạch & cử tướng rảnh đi Quest Board
	TokenShopAction = { ExactPath = "Remotes.TokenShop" }, -- [THÊM MỚI] cửa hàng Guild/Arena Token
	ArenaAction = { ExactPath = "Remotes.Arena" }, -- [THÊM MỚI] Arena PvP
	ArenaSeason = { ExactPath = "Remotes.ArenaSeason" }, -- [THÊM MỚI] Season Arena Update 4 (28 ngày, vé hồi 2h, +40 Token/trận thắng)
	AuctionAction = { ExactPath = "Remotes.Auction" }, -- [THÊM MỚI] tự nhận Gems/vật phẩm thắng đấu giá trong Hộp thư Mail
	GiftAction = { ExactPath = "Remotes.Gift" }, -- [THÊM MỚI] hỗ trợ kích hoạt Gamepass Voucher trong túi khi bật cấu hình
	PixelmasClaim = { ExactPath = "Remotes.PixelmasClaim" }, -- [THÊM MỚI] nhận thưởng nhiệm vụ ngày & thưởng mốc 5/5 Pixelmas
	PixelmasBuy = { ExactPath = "Remotes.PixelmasBuy" }, -- [THÊM MỚI] mua vật phẩm Daily & Lifetime trong Pixelmas Shop
	PixelmasCrystal = { ExactPath = "Remotes.PixelmasCrystal" }, -- [THÊM MỚI] quay Frost Crystal (x1/x3/x10) & ấp Winter Egg
	TargetEvent = { ExactPath = "Remotes.Target" }, -- [THÊM MỚI] khóa mục tiêu tập trung hỏa lực 4 tướng (Smart Focus-Fire)
	GearAbilityEvent = { ExactPath = "Remotes.GearAbility" }, -- [THÊM MỚI] kích hoạt kỹ năng chủ động trang bị ở độ trễ 0ms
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
		BuildRemoteIndex() -- [THÊM MỚI] tự thử quét lại Remotes 1 lần nếu bị thiếu lúc autoexec nạp sớm
		remote = ResolvedRemotes[actionKey] -- [THÊM MỚI]
	end
	if not remote then
		return false, "Missing remote " .. tostring(actionKey)
	end
	local args = { ... }
	local argCount = select("#", ...) -- [THÊM MỚI] bảo toàn cả tham số nil ở giữa (VD: bannerId = nil khi quay Standard Gold/Diamond)
	if remote:IsA("RemoteFunction") then
		local ok, res = pcall(function()
			return remote:InvokeServer(table.unpack(args, 1, argCount)) -- [SỬA]
		end)
		if ok and type(res) == "table" and res.ok == false and res.msg ~= nil then -- [THÊM MỚI] ghi log lỗi từ chối từ Server (nếu Remote đổi tham số ở bản update mới) để bắt bệnh ngay trong Copy Bug
			local subCmd = tostring(args[1] or "") -- [THÊM MỚI]
			local msgLow = string.lower(tostring(res.msg)) -- [THÊM MỚI]
			if subCmd ~= "group" and not msgLow:find("already", 1, true) and not msgLow:find("cooldown", 1, true) and not msgLow:find("wait", 1, true) then -- [THÊM MỚI]
				DebugLogEvery("rem." .. tostring(actionKey) .. "." .. subCmd, "WARN", string.format("Remote %s(%s) refused: %s", tostring(actionKey), subCmd, tostring(res.msg)), 30) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		return ok, res
	elseif remote:IsA("RemoteEvent") then
		local ok, err = pcall(function()
			remote:FireServer(table.unpack(args, 1, argCount)) -- [SỬA]
		end)
		return ok, err
	end
	return false, "Invalid remote type"
end

-- [THÊM MỚI] Đọc icon gốc của game từ ReplicatedStorage.Images (đã xác nhận từ Dump #1!)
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

-- [THÊM MỚI] Cầu nối dữ liệu thực tách luồng hoàn toàn (Luồng 2A DataBridgeThread)
-- Quy tắc bảo toàn quyền luồng Roblox Executor: CHỈ Luồng 2A mới được phép require() ReplicatorClient & ReplicatedStorage.Shared.*.
-- Luồng 2A tuyệt đối không chạm vào Lennox_HUD, writefile hay HttpRequest; chỉ ghi kết quả dạng bảng Lua thuần vào ScriptStorage!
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
	local argCount = select("#", ...) -- [THÊM MỚI] giữ nguyên tham số nil ở giữa
	return pcall(function()
		return fn(table.unpack(args, 1, argCount)) -- [SỬA]
	end)
end

local function SafeFnResult(fn, ...) -- [THÊM MỚI] chỉ trả giá trị khi pcall thành công (tuyệt đối không trả chuỗi lỗi làm giá trị truthy như select(2, SafeFnCall(...)))
	local ok, res = SafeFnCall(fn, ...) -- [THÊM MỚI]
	if ok then -- [THÊM MỚI]
		return res -- [THÊM MỚI]
	end -- [THÊM MỚI]
	return nil -- [THÊM MỚI]
end -- [THÊM MỚI]

local BypassPassHook = false -- [THÊM MỚI] cờ tạm tắt hook HasPass khi đo sức chứa túi thật (Pets.Cap / Meta.BagCap) trên Server

local function InitDataBridgeModules()
	DataBridgeModules = DataBridgeModules or {} -- [SỬA] nạp bổ sung từng Module còn nil thay vì khóa cứng bảng thiếu khi autoexec chạy sớm
	local mods = DataBridgeModules -- [THÊM MỚI]
	local pkgs = ReplicatedStorage:FindFirstChild("Packages")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local client = ReplicatedStorage:FindFirstChild("Client") -- [THÊM MỚI]
	local screens = client and client:FindFirstChild("Screens") or nil -- [THÊM MỚI] Update 4 chuyển nhiều UI module vào Client.Screens
	local function ensureMod(key, folder, childName) -- [THÊM MỚI] tự thử require lại ở các nhịp sau nếu Module chưa tải xong lúc 0.0s
		if mods[key] == nil and folder then -- [THÊM MỚI]
			local target = folder:FindFirstChild(childName) -- [SỬA]
			if not target and folder == client and screens then -- [THÊM MỚI] dò thêm trong Client.Screens của Update 4
				target = screens:FindFirstChild(childName) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			mods[key] = SafeRequireModule(target) -- [SỬA]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	ensureMod("ReplicatorClient", pkgs, "ReplicatorClient") -- [SỬA]
	ensureMod("Assets", client, "Assets") -- [SỬA] lấy ảnh/khung cắt Atlas thật cho Hero, Pet, Gear
	ensureMod("BattleClock", client, "BattleClock") -- [SỬA] đồng hồ tốc độ hoạt ảnh chiến đấu 50x phía Client
	ensureMod("ClientPlayerData", client, "PlayerData") -- [SỬA] bản sao hiển thị u21 tách biệt với dữ liệu gốc Replicator
	ensureMod("MoreUI", client, "MoreUI") -- [SỬA] cổng chuẩn gửi SendSetting / SendSpeed (hỗ trợ cả Client.Screens)
	ensureMod("BannerUI", client, "BannerUI") -- [SỬA] tắt cắt cảnh Summon & TeamUpBand 2.5s (hỗ trợ cả Client.Screens)
	ensureMod("BannerScenes", client, "BannerScenes") -- [THÊM MỚI] tắt toàn bộ cắt cảnh Summon/Divine/Emperor/Clock mới của Update 4
	ensureMod("PixelEffects", client, "PixelEffects") -- [SỬA] áp cấu hình fx=1 tắt hạt/chớp sáng trực tiếp
	ensureMod("ShopUI", client, "ShopUI") -- [SỬA] đồng bộ trạng thái OWNED trên cửa hàng Gamepass (hỗ trợ cả Client.Screens)
	ensureMod("ClientUI", client, "UI") -- [SỬA] đồng bộ nút SKIP ANIMATION: ON & tag VIP trên HUD
	ensureMod("ClientField", client, "Field") -- [SỬA] đọc mục tiêu sống trong trận cho Smart Focus-Fire
	ensureMod("Passives", shared, "Passives") -- [SỬA] đọc động đủ 25 tổ hợp kích duyên TeamUps thật
	ensureMod("Mail", shared, "Mail") -- [SỬA] đọc hộp thư nhận thưởng/đồ Đấu giá
	ensureMod("TokenShop", shared, "TokenShop") -- [SỬA] dữ liệu vật phẩm & tồn kho Guild/Arena Shop
	ensureMod("ArenaSeason", shared, "ArenaSeason") -- [THÊM MỚI] dữ liệu Season Arena (vé, điểm, giới hạn 5 trận/người/ngày, WinPoints)
	ensureMod("Defs", shared, "Defs") -- [SỬA]
	ensureMod("Balance", shared, "Balance") -- [SỬA]
	ensureMod("Meta", shared, "Meta") -- [SỬA]
	ensureMod("Equip", shared, "Equip") -- [SỬA]
	ensureMod("Pets", shared, "Pets") -- [SỬA]
	ensureMod("Crests", shared, "Crests") -- [SỬA]
	ensureMod("Ramen", shared, "Ramen") -- [SỬA]
	ensureMod("Story", shared, "Story") -- [SỬA]
	ensureMod("Raid", shared, "Raid") -- [SỬA]
	ensureMod("BossRush", shared, "BossRush") -- [SỬA]
	ensureMod("ElemRush", shared, "ElemRush") -- [SỬA]
	ensureMod("WorldBoss", shared, "WorldBoss") -- [SỬA]
	ensureMod("Bond", shared, "Bond") -- [SỬA]
	ensureMod("Tavern", shared, "Tavern") -- [SỬA]
	ensureMod("SkillTree", shared, "SkillTree") -- [SỬA]
	ensureMod("Elements", shared, "Elements") -- [SỬA]
	ensureMod("Guild", shared, "Guild") -- [SỬA]
	ensureMod("CrownPerks", shared, "CrownPerks") -- [THÊM MỚI] đọc thêm ô túi Pet/Gear từ Crown Perks Update 4
	ensureMod("Pixelmas", shared, "Pixelmas") -- [THÊM MỚI] dữ liệu sự kiện Update 4 Pixelmas
	ensureMod("ServerClock", shared, "ServerClock") -- [THÊM MỚI] đồng hồ chuẩn Server cho curDay Pixelmas
	return mods
end

-- [THÊM MỚI] Giải mã khóa ảnh sang bảng Lua thuần { AssetId, RectOffsetX/Y, RectSizeX/Y } chạy trên Luồng 2A (hỗ trợ cả ảnh đơn lẫn Atlas)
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
				-- Ưu tiên đọc khung cắt Atlas từ Client.Assets.Sprite nếu có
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
				-- Nếu không phải Atlas -> lấy trực tiếp AssetId từ Assets.Id hoặc ReplicatedStorage.Images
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
	if ScriptStorage.BaselineSnapshotDone then
		local rec = {
			Category = category,
			Name = name,
			Rarity = rarity,
			Timestamp = os.date("%H:%M:%S"),
		}
		table.insert(ScriptStorage.RareDropsSession, rec)
		table.insert(ScriptStorage.PendingRareAlerts, rec) -- [SỬA] mặc định luôn đẩy thông báo khi nổ đồ hiếm Limited / Secret / Divine
		DebugLog("DROP", string.format("NEW RARE DROP: [%s] %s (%s)", rarity, name, category))
	end
end

-- [THÊM MỚI] Hệ thống Cổng Power thông minh (KHÔNG khóa cứng theo phút) + Dự đoán sức mạnh thực chiến trước khi vào trận
local function RecordTargetPowerGate(gateKey, powerAtFail, bossHpRatio, teamSig) -- [THÊM MỚI] đặt mốc RequiredPower dựa trên % HP Boss còn lại; mở tức thì khi đủ Power hoặc nâng cấp đội hình
	if type(gateKey) ~= "string" or #gateKey == 0 then
		return
	end
	local basePwr = math.max(1, math.floor(tonumber(powerAtFail) or (ScriptStorage.PlayerData and ScriptStorage.PlayerData.Power) or 1))
	local mult = 1.12
	if type(bossHpRatio) == "number" and bossHpRatio > 0 and bossHpRatio <= 1 then
		if bossHpRatio <= 0.15 then
			mult = 1.05 -- Boss còn <=15% HP (suýt thắng) -> chỉ cần nhích +5% Power là đánh lại ngay
		elseif bossHpRatio <= 0.35 then
			mult = 1.12
		elseif bossHpRatio <= 0.60 then
			mult = 1.22
		else
			mult = 1.35 -- Chênh lệch quá lớn -> chặn thử thua vô ích tới khi thật sự tăng mạnh lực chiến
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

local function ClearTargetPowerGate(gateKey) -- [THÊM MỚI]
	if type(gateKey) == "string" and #gateKey > 0 then
		ScriptStorage.Stats.TargetPowerGates[gateKey] = nil
	end
end

local function IsTargetPowerGated(gateKey, curPower, curTeamSig) -- [THÊM MỚI] trả true nếu chưa đủ RequiredPower & đội hình chưa nâng cấp; mở ngay ở giây đủ lực chiến!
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

local function EstimateEffectivePowerForBoss(basePower, bossKey, teamHeroObjs, Elements, RaidMod) -- [THÊM MỚI] dự đoán sức mạnh thực chiến từ khắc hệ Elements (2.0x/0.5x) + cấu trúc Tank/Healer chống Raid Rage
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
						hFactor = 1.28 -- khắc hệ cứng (2.0x công / 0.5x nhận sát thương)
					elseif om >= 1.5 and dm >= 1.5 then
						hFactor = 1.06 -- tương khắc Light <-> Dark
					elseif om <= 0.75 and dm >= 1.5 then
						hFactor = 0.72 -- bị khắc hệ cứng (0.5x công / 2.0x nhận sát thương)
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
	local Assets = M.Assets -- [THÊM MỚI]
	local BattleClock = M.BattleClock -- [THÊM MỚI]
	local TokenShop = M.TokenShop -- [THÊM MỚI]
	local ArenaSeason = M.ArenaSeason -- [THÊM MỚI]
	local Guild = M.Guild -- [THÊM MỚI]
	local Balance = M.Balance
	local Meta = M.Meta
	local Equip = M.Equip
	local Pets = M.Pets
	local Crests = M.Crests
	local Ramen = M.Ramen
	local Story = M.Story
	local Raid = M.Raid -- [THÊM MỚI] đọc Raid.List, Raid.Rec và Raid.MedalBoss thực tế
	local Elements = M.Elements -- [THÊM MỚI] kiểm tra hệ tướng cho Elemental Rush
	local BossRush = M.BossRush
	local ElemRush = M.ElemRush
	local WorldBoss = M.WorldBoss
	local Bond = M.Bond
	local Tavern = M.Tavern
	local SkillTree = M.SkillTree
	local Pixelmas = M.Pixelmas -- [THÊM MỚI]
	local ServerClock = M.ServerClock -- [THÊM MỚI]

	-- [THÊM MỚI] Cố định 50x BattleClock Overdrive + Instant Waves (triệt tiêu trễ BetweenWaves 2.2s, HealBetween 0.35s & CutIn 0.75s)
	pcall(function() -- [THÊM MỚI]
		if type(Defs) == "table" then -- [THÊM MỚI]
			Defs.BetweenWaves = 0 -- [THÊM MỚI] bỏ 2.2s nghỉ chuyển wave
			Defs.HealBetween = 0 -- [THÊM MỚI] bỏ 0.35s chờ hồi máu giữa wave
			Defs.CutIn = 0 -- [THÊM MỚI] bỏ 0.75s đứng hình Cut-In khi tung chiêu cuối
			Defs.AfkDue = function() return false end -- [THÊM MỚI] chặn PlayerScripts.Client tự Teleport Rejoin làm đứt trận mỗi 18.5 phút (VirtualUser đã chống kick 20p của Roblox)
		end -- [THÊM MỚI]
		if type(BattleClock) == "table" then -- [THÊM MỚI]
			if not BattleClock.__lennox50x then -- [THÊM MỚI]
				local origSet = type(BattleClock.set) == "function" and BattleClock.set or nil -- [THÊM MỚI]
				BattleClock.__lennox50x = true -- [THÊM MỚI]
				BattleClock.set = function(a1) -- [THÊM MỚI] giữ đồng hồ ảo u12/u14 liên tục và khóa cứng hệ số 50x trước mọi gói state từ Server
					if origSet then -- [THÊM MỚI]
						pcall(origSet, a1) -- [THÊM MỚI]
					end -- [THÊM MỚI]
					BattleClock.speed = 50 -- [THÊM MỚI]
					BattleClock.k = 50 -- [THÊM MỚI]
					if M.ClientUI and type(M.ClientUI.ShowSpeed) == "function" then -- [THÊM MỚI] đồng bộ nhãn 50x trên nút tốc độ HUD (Client.UI:9309)
						pcall(M.ClientUI.ShowSpeed, 50) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				BattleClock.wait = function(a1) -- [THÊM MỚI] tua nhanh 50x mọi vòng chờ hoạt ảnh mà vẫn yield 1 frame an toàn cho vòng lặp BattleClock.now()
					local dur = (tonumber(a1) or 0) / 50 -- [THÊM MỚI]
					if dur <= 0 then -- [THÊM MỚI]
						return 0 -- [THÊM MỚI]
					end -- [THÊM MỚI]
					return task.wait(dur) * 50 -- [THÊM MỚI]
				end -- [THÊM MỚI]
				BattleClock.delay = function(a1, a2, ...) -- [THÊM MỚI] tua nhanh 50x toàn bộ callback đòn đánh thường & kỹ năng đặc biệt
					local dur = math.max(0, (tonumber(a1) or 0) / 50) -- [THÊM MỚI]
					return task.delay(dur, a2, ...) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if BattleClock.k ~= 50 or BattleClock.speed ~= 50 then -- [THÊM MỚI]
				if type(BattleClock.set) == "function" then -- [THÊM MỚI]
					pcall(BattleClock.set, 50) -- [THÊM MỚI]
				end -- [THÊM MỚI]
				BattleClock.speed = 50 -- [THÊM MỚI]
				BattleClock.k = 50 -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if M.ClientUI and type(M.ClientUI.ShowSpeed) == "function" then -- [THÊM MỚI]
				pcall(M.ClientUI.ShowSpeed, 50) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	local srvNow = (ServerClock and type(ServerClock.Now) == "function" and tonumber(SafeFnResult(ServerClock.Now))) or 0 -- [SỬA] dùng SafeFnResult an toàn
	local now = math.max(srvNow, tonumber(data.now) or 0, os.time()) -- [SỬA]
	local pd = ScriptStorage.PlayerData

	local function RunBridgeSection(secName, fn) -- [THÊM MỚI] cách ly lỗi từng phân hệ trong DataBridge để lỗi ở 1 mục không bao giờ làm mất LiveSnapshot của 9 phân hệ còn lại!
		local okSec, errSec = pcall(fn) -- [THÊM MỚI]
		if not okSec then -- [THÊM MỚI]
			DebugLogEvery("bridge." .. tostring(secName), "WARN", "DataBridge [" .. tostring(secName) .. "] error: " .. tostring(errSec), 30) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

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
		GuildAsk = tostring(data.guildAsk or ""), -- [THÊM MỚI] ID bang đang gửi yêu cầu xin vào (nếu có)
		TokenShopBuys = {}, -- [THÊM MỚI] danh sách vật phẩm đủ Token & còn lượt mua trong Guild/Arena Shop
		SecretNewsKeys = {}, -- [THÊM MỚI] danh sách khóa Secret mới cần gửi SecretTold(key) chuẩn Client.UI:8525
		ArenaSeasonInfo = nil, -- [THÊM MỚI] trạng thái Season Arena (vé, Token hiện có, Token còn thiếu để mua hết shop tuần)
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
		PendingDupes = {},
		BagSecretStacks = {},
		AwakenCandidates = {},
		LevelCandidates = {},
		CurrentTeam4 = {},
		BestTeam4 = {},
		NeedTeamUpdate = false,
		PetsToLock = {},
		PetsToUnlock = {}, -- [THÊM MỚI] mở khóa Pet Rare..Legendary cũ lỡ bị bản trước khóa để bán dọn kho
		PetsToSell = {}, -- [THÊM MỚI] danh sách Pet Rare..Legendary cũ đã bị thay thế (kể cả 1★..5★) chờ gọi Pet("sell", uid)
		GearToLock = {},
		GearEquipOps = {},
		MealsInBag = {},
		CookableMeals = {},
		TavernCollectSlots = {},
		MailClaimIds = {}, -- [THÊM MỚI] danh sách ID thư Đấu giá chờ nhận Gems/vật phẩm
		TeamEntityIds = {}, -- [THÊM MỚI] bảng tra nhanh entity ID của 4 tướng phe ta đang sống trên sân
		ReadyGearCasts = {}, -- [THÊM MỚI] danh sách kỹ năng chủ động của trang bị đang hồi xong chờ kích hoạt
		FocusTargetId = nil, -- [THÊM MỚI] ID mục tiêu ưu tiên tập trung hỏa lực (Smart Focus-Fire)
		WinterEggs = 0, -- [THÊM MỚI] số lượng Winter Egg hiện có trong Balo
		BestPetCharmUpgrade = nil, -- [THÊM MỚI] Charm mạnh hơn đang có trong kho chờ đeo lên Pet chính
		TeamSig = "", -- [THÊM MỚI] chữ ký đội hình hiện tại cho Cổng Power
		Pixelmas = nil, -- [THÊM MỚI] dữ liệu sự kiện Pixelmas (Shards, Quests, Shop Buy, Crystal Open, Krampus Strategy)
	}

	snap.RawPassOwn = {} -- [THÊM MỚI] lưu quyền sở hữu Gamepass thật trên Server từ gói Replicator gốc
	if type(data.passOwn) == "table" then
		for k, v in pairs(data.passOwn) do
			local owned = (v == true) -- [THÊM MỚI]
			snap.RawPassOwn[tostring(k)] = owned -- [THÊM MỚI]
			snap.PassOwn[tostring(k)] = owned -- [SỬA]
		end
	end

	-- [THÊM MỚI] UnlockAllGamepasses an toàn: mở toàn bộ 7 Gamepass phía Client (autoskip Summon, instantcrest UI, VIP, Shop OWNED) mà không làm nổ túi Server
	if Config.General.UnlockAllGamepasses then -- [THÊM MỚI]
		pcall(function() -- [THÊM MỚI]
			local ALL_PASS_KEYS = { "vip", "speed", "bag", "petbag", "autoskip", "drops", "instantcrest" } -- [THÊM MỚI]
			for _, pk in ipairs(ALL_PASS_KEYS) do -- [THÊM MỚI]
				snap.PassOwn[pk] = true -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local firstHook = false -- [THÊM MỚI]
			if type(Defs) == "table" and not Defs.__lennoxPassHooked then -- [THÊM MỚI]
				Defs.__lennoxPassHooked = true -- [THÊM MỚI]
				firstHook = true -- [THÊM MỚI]
				local origHasPass = Defs.HasPass -- [THÊM MỚI]
				Defs.HasPass = function(tbl, key) -- [THÊM MỚI]
					if Config.General.UnlockAllGamepasses and not BypassPassHook and tbl ~= nil and key ~= nil then -- [SỬA] tôn trọng BypassPassHook khi đo sức chứa túi thật của Server
						return true -- [THÊM MỚI]
					end -- [THÊM MỚI]
					return origHasPass and origHasPass(tbl, key) or false -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if M.ClientPlayerData and type(M.ClientPlayerData.Get) == "function" then -- [THÊM MỚI]
				local visData = M.ClientPlayerData.Get() -- [THÊM MỚI]
				if type(visData) == "table" and visData ~= data then -- [THÊM MỚI] chỉ ghi trên bản sao hiển thị u21, bảo toàn bảng data gốc của Replicator
					visData.passOwn = type(visData.passOwn) == "table" and visData.passOwn or {} -- [THÊM MỚI]
					for _, pk in ipairs(ALL_PASS_KEYS) do -- [THÊM MỚI]
						visData.passOwn[pk] = true -- [THÊM MỚI]
					end -- [THÊM MỚI]
					if type(Defs) == "table" and type(Defs.Passes) == "table" then -- [THÊM MỚI] đồng bộ luôn mảng passes ID cho ShopUI.owns()
						local pIds = {} -- [THÊM MỚI]
						for _, gp in ipairs(Defs.Passes) do -- [THÊM MỚI]
							if type(gp) == "table" and tonumber(gp.id) and tonumber(gp.id) > 0 then -- [THÊM MỚI]
								table.insert(pIds, tonumber(gp.id)) -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if #pIds > 0 then -- [THÊM MỚI]
							visData.passes = pIds -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
					visData.opts = type(visData.opts) == "table" and visData.opts or {} -- [THÊM MỚI]
					visData.opts.skipSummon = true -- [THÊM MỚI]
					visData.opts.hideSummon = true -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			LocalPlayer:SetAttribute("VIP", true) -- [THÊM MỚI]
			if Config.General.AutoFarm then -- [SỬA] bỏ sạch băng TeamUp 2.5s & mọi cắt cảnh Summon 4-9s trên cả BannerUI cũ lẫn BannerScenes Update 4
				for _, bMod in ipairs({ M.BannerUI, M.BannerScenes }) do -- [THÊM MỚI]
					if type(bMod) == "table" and not bMod.__lennoxFastCutscene then -- [SỬA]
						bMod.__lennoxFastCutscene = true -- [SỬA]
						bMod.PlayTeamUp = function() end -- [SỬA]
						bMod.MythicIntro = function() end -- [SỬA]
						bMod.CrownSeal = function() end -- [SỬA]
						if type(bMod.DivineIntro) == "function" then bMod.DivineIntro = function() end end -- [THÊM MỚI]
						if type(bMod.ClockIntro) == "function" then bMod.ClockIntro = function() end end -- [THÊM MỚI]
						if type(bMod.EmperorIntro) == "function" then bMod.EmperorIntro = function() end end -- [THÊM MỚI]
						if type(bMod.HeartIntro) == "function" then bMod.HeartIntro = function() end end -- [THÊM MỚI]
					end -- [SỬA]
				end -- [THÊM MỚI]
			end -- [SỬA]
			if firstHook then -- [THÊM MỚI] cập nhật ngay nhãn OWNED trong Shop & nút SKIP ANIMATION: ON
				if M.ClientUI and type(M.ClientUI.RefreshAutoSkip) == "function" then -- [THÊM MỚI]
					pcall(M.ClientUI.RefreshAutoSkip) -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if M.ShopUI and type(M.ShopUI.Refresh) == "function" then -- [THÊM MỚI]
					pcall(M.ShopUI.Refresh) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Khi bật BoostFps, ép trực tiếp PixelEffects.SetOpts(fx=1) trên Client để tắt ngay lớp hạt front, rung & chớp sáng
	if Config.BoostFps and M.PixelEffects and type(M.PixelEffects.SetOpts) == "function" then -- [THÊM MỚI]
		pcall(M.PixelEffects.SetOpts, { shake = false, nums = false, fx = 1, flash = false }) -- [THÊM MỚI]
	end -- [THÊM MỚI]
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

	-- Cập nhật chỉ số cơ bản sang ScriptStorage.PlayerData cho UI & Webhook đọc ngay
	pd.Level = snap.Level
	pd.Power = snap.Power
	pd.VIP = (snap.PassOwn.vip == true) or (LocalPlayer:GetAttribute("VIP") == true)
	pd.Gems = snap.Gems
	pd.PaidGems = snap.PaidGems
	if pd.StartGems == nil then
		pd.StartGems = snap.Gems
	end
	pd.Ore = snap.Ore
	pd.CrestTokens = snap.CrestTokens
	pd.MythicTokens = snap.MythicTokens -- [THÊM MỚI]
	pd.Scrolls = { l = snap.Scrolls.l, m = snap.Scrolls.m, s = snap.Scrolls.s } -- [THÊM MỚI]
	pd.CurrentWave = snap.Wave
	pd.BestWave = snap.BestWave
	pd.TutorialStep = snap.Tut
	pd.TutorialActive = (snap.Tut < 2)
	pd.TutorialCompleted = (snap.Tut >= 2)

	RunBridgeSection("EggsAndRewards", function() -- [THÊM MỚI]
	-- Đọc Trứng & Capsule Spins bằng Shared.Pets.Eggs
	local petEggs = tonumber(data.petEggs) or 0
	local beastEggs = tonumber(data.beastEggs) or 0
	local winterEggs = tonumber(data.winterEggs) or 0 -- [THÊM MỚI] đọc Winter Egg (trứng sự kiện Pixelmas trong Balo)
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
		local okW, valW = SafeFnCall(Pets.Eggs, data, "winter_egg") -- [THÊM MỚI] khớp InventoryUI.WinterEgg.count(data)
		if okW and tonumber(valW) then -- [THÊM MỚI]
			winterEggs = math.floor(tonumber(valW)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local okC, valC = SafeFnCall(Pets.Eggs, data, "captoken")
		if okC and tonumber(valC) then
			capSpins = math.floor(tonumber(valC))
		end
	end
	snap.PetEggs = petEggs
	snap.BeastEggs = beastEggs
	snap.WinterEggs = winterEggs -- [THÊM MỚI]
	snap.CapSpins = capSpins
	ScriptStorage.PetEggsCount = petEggs
	ScriptStorage.BeastEggsCount = beastEggs
	ScriptStorage.WinterEggsCount = winterEggs -- [THÊM MỚI]

	-- Kiểm tra phần thưởng Offline, Daily, Group, Quests & Index/Achievement Milestones
	if type(data.offline) == "table" then
		local offSum = (tonumber(data.offline.gems) or 0)
			+ (tonumber(data.offline.ore) or 0)
			+ (tonumber(data.offline.tokens) or 0)
			+ (tonumber(data.offline.eggs) or 0)
			+ (tonumber(data.offline.beast) or 0) -- [THÊM MỚI]
		snap.HasOffline = (offSum > 0)
	end
	snap.DailyReady = (type(data.daily) == "table" and data.daily.claimed == false)
	snap.GroupReady = (data.groupGift ~= true)

	if Meta and type(Meta.Claimable) == "function" then
		local okCl, cl = SafeFnCall(Meta.Claimable, data)
		if okCl and type(cl) == "table" then
			snap.HasClaimableQuests = ((tonumber(cl.missions) or 0) > 0) or (cl.missions == true)
			snap.HasClaimableAchievements = ((tonumber(cl.achievements) or 0) > 0) or (cl.achievements == true)
			snap.HasClaimableMilestones = ((tonumber(cl.milestones) or 0) > 0) or (cl.milestones == true) or ((tonumber(cl.index) or 0) > 0) or (cl.index == true) -- [SỬA] bao phủ thêm trường cl.index mới của Update 4
		end
	end
	if type(data.quest) == "table" and Meta and type(Meta.Missions) == "table" then -- [SỬA] tự kiểm tra trực tiếp tiến độ từng Daily Mission so với goal để không bao giờ sót thưởng Quests!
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
		local seenMs = {} -- [THÊM MỚI] chống trùng ID khi quét cả IndexRewards, Achievements và Milestones
		local function scanMilestoneList(list)
			if type(list) ~= "table" then
				return
			end
			for _, m in ipairs(list) do
				if type(m) == "table" and m.id and not claimedMs[m.id] and not seenMs[m.id] then -- [SỬA]
					local okP, prog = SafeFnCall(Meta.MilestoneProgress, data, m)
					if okP and tonumber(prog) and tonumber(m.goal) and tonumber(prog) >= tonumber(m.goal) then
						seenMs[m.id] = true -- [THÊM MỚI]
						table.insert(snap.ClaimableMilestones, m.id)
						snap.HasClaimableAchievements = true -- [THÊM MỚI]
					end
				end
			end
		end
		scanMilestoneList(Meta.IndexRewards)
		scanMilestoneList(Meta.Achievements)
		scanMilestoneList(Meta.Milestones) -- [THÊM MỚI] quét đủ toàn bộ 61 mốc Milestones của game
	end
	end) -- [THÊM MỚI]

	RunBridgeSection("Banners", function() -- [THÊM MỚI]
	-- [SỬA] Quét Summon Free Pull, Standard Featured (xoay 20 phút), tất cả Limited Banners đang mở & bảng giá chuẩn từng Tier Luck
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

	-- Đọc nhân vật Featured Mythic hiện tại trên Standard Banner (đổi mỗi 20 phút qua Attribute FeaturedMythic)
	local stdFeatKey = tostring(ReplicatedStorage:GetAttribute("FeaturedMythic") or "")
	local stdAliases = collectHeroAliasNames(stdFeatKey)
	local stdDisplay = stdAliases[2] or stdAliases[1] or "Standard"
	snap.StandardFeatured = {
		Key = stdFeatKey,
		DisplayName = stdDisplay,
		MatchNames = stdAliases,
		Costs = buildBannerCostTable(nil),
	}

	-- Quét toàn bộ Limited / Themed Banners đang mở (kèm tên banner, tên tướng featured & bảng giá chuẩn)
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
	snap.MythicCraftCost = (Defs and tonumber(Defs.MythicCraftCost)) or 10 -- [SỬA] chuẩn 10 Mythic Tokens tại tab Blacksmith -> Mythic
	if Pets and type(Pets.SecretNews) == "function" then
		local okSN, snV2, snV3 = pcall(Pets.SecretNews, data, ScriptStorage.Stats.ToldSecrets or {}) -- [SỬA] truyền đủ 2 tham số khớp Client.UI:8517
		if okSN then -- [THÊM MỚI]
			local seenSec = {} -- [THÊM MỚI]
			for _, list in ipairs({ snV3, snV2 }) do -- [THÊM MỚI]
				if type(list) == "table" then -- [THÊM MỚI]
					for _, k in ipairs(list) do -- [THÊM MỚI]
						local ks = tostring(k or "") -- [THÊM MỚI]
						if #ks > 0 and not seenSec[ks] and not ScriptStorage.Stats.ToldSecrets[ks] then -- [THÊM MỚI]
							seenSec[ks] = true -- [THÊM MỚI]
							table.insert(snap.SecretNewsKeys, ks) -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		snap.HasUnseenSecretNews = (#snap.SecretNewsKeys > 0) -- [SỬA]
	end
	end) -- [THÊM MỚI]

	local ownedHeroesList = {} -- [SỬA] đưa ra ngoài phạm vi chung cho Pets/Crests/Gear/Raid/Tavern
	local heroByKey = {} -- [SỬA]
	local inTeamSet = {} -- [SỬA]
	RunBridgeSection("HeroesAndTeam", function() -- [THÊM MỚI]
	-- [SỬA] Tách bạch KeepList.Heroes đúng nghĩa danh sách giữ trong kho (chống tiêu thẻ Bag), KHÔNG gộp vào thứ tự ưu tiên đội hình!
	local keepHeroMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Heroes or nil) -- [THÊM MỚI]
	local heroPrio = BuildPriorityLookup(Config.TeamAndHeroes.PriorityHeroes) -- [SỬA]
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
		or nil -- [SỬA] dùng SafeFnResult an toàn

	-- [SỬA] Gom cả tướng trong data.owned (chú ý: trong APL, owned[key] == 0 là ĐÃ SỞ HỮU Grade +0, nil mới là chưa có!) và data.team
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
		local isOwned = (rawOwned ~= nil and rawOwned ~= false) -- [SỬA] nhận cả Grade +0 (rawOwned == 0), chấm dứt lỗi nhảy Hero Slot / Empty Slot!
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
				or (type(divineKeyMap) == "table" and (divineKeyMap[charKey] == true or table.find(divineKeyMap, charKey) ~= nil)) -- [SỬA] hỗ trợ cả dạng bảng từ điển lẫn mảng
			local isSecret = (not isDivine)
				and ((type(cdef) == "table" and cdef.secret == true)
					or (type(rInfo) == "table" and rInfo.secret == true)
					or (Defs and type(Defs.IsSecret) == "function" and SafeFnResult(Defs.IsSecret, charKey) == true)) -- [SỬA] dùng SafeFnResult an toàn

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
			local grade = (type(rawOwned) == "number") and math.max(0, math.floor(rawOwned)) or 0 -- [SỬA] rawOwned đã là bậc Grade (0=+0, 1=+1..5=+5), không trừ 1
			local dupeCount = math.max(0, math.floor(tonumber(dupesMap[charKey]) or 0))
			-- [SỬA] Đọc đúng trường form.img / cdef.base.img / cdef.evolved.img của game & giải mã Atlas qua Client.Assets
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
			local prioBonus = prioIdx and ((100 - prioIdx) * 5000) or 0 -- [SỬA] cân bằng khoảng cách điểm trong cùng bậc hiếm
			local metaEntry = META_DB.Heroes[heroName] or META_DB.Heroes[baseName]
			-- [THÊM MỚI] Nếu tướng mới ra mắt chưa có trong META_DB, đọc động hệ số atkW / interval / vai trò trực tiếp từ Defs.Chars!
			local dynamicKitWeight = 760 -- [THÊM MỚI]
			if type(cdef) == "table" then -- [THÊM MỚI]
				local atkW = tonumber(cdef.atkW) or 1.0 -- [THÊM MỚI]
				local intv = math.max(0.7, tonumber(cdef.interval) or 1.4) -- [THÊM MỚI]
				local roleBonus = (heroClass == "tank" or heroClass == "healer" or heroClass == "support") and 35 or 0 -- [THÊM MỚI]
				dynamicKitWeight = math.clamp(math.floor(720 + ((atkW / intv) * 90) + roleBonus), 720, 880) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local metaBonus = ((metaEntry and metaEntry.Weight) or dynamicKitWeight) * 50 -- [SỬA]
			local isMetaSupport = (metaEntry and metaEntry.MetaSupport == true) or (rarityRank >= 3 and (heroClass == "healer" or heroClass == "support")) -- [THÊM MỚI]

			-- [SỬA] Chấm điểm tiềm năng gốc độc lập 100% với trang bị (không gọi Meta.FighterStats có cộng Gear/Crest)
			local potentialScore = (rarityRank * 1000000)
				+ prioBonus
				+ metaBonus
				+ (isEvo and 250000 or 0)
				+ (grade * 15000) -- [SỬA]
			local score = potentialScore + (heroLv * 2500)

			local canAwaken = false
			if not isEvo and not isSecret and not isDivine and Defs and type(Defs.CanAwaken) == "function" then
				local okCa, ca = SafeFnCall(Defs.CanAwaken, data, charKey)
				canAwaken = (okCa and ca == true)
			end
			local canCraftMedal = false
			local medalOreCost = 0
			local needsRaidMedal = false -- [THÊM MỚI] đánh dấu tướng Lv.60 chưa có Medal để ưu tiên đi đúng Raid Boss rơi Medal đó
			if not isEvo and not isSecret and not isDivine and not canAwaken and heroLv >= 60 then -- [SỬA]
				local hasMedal = (tonumber(medalsMap[charKey]) or 0) > 0 -- [SỬA]
				if not hasMedal then -- [THÊM MỚI]
					needsRaidMedal = true -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if Defs and type(Defs.MedalCraftCost) == "function" then -- [SỬA]
					local okMc, mc = SafeFnCall(Defs.MedalCraftCost, charKey)
					if okMc and tonumber(mc) and tonumber(mc) > 0 then
						medalOreCost = math.floor(tonumber(mc))
						if not hasMedal and snap.Ore >= medalOreCost then
							canCraftMedal = true
						end
					end
			end -- [SỬA]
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
				NeedsRaidMedal = needsRaidMedal, -- [THÊM MỚI]
				IsMetaSupport = isMetaSupport, -- [THÊM MỚI]
				IconKey = spriteKey,
				SpriteInfo = spriteInfo, -- [THÊM MỚI] ảnh & tọa độ cắt Atlas thật của tướng
				Away = isAway,
				PotentialScore = potentialScore, -- [THÊM MỚI]
				Score = score,
				InTeam = (inTeamSet[charKey] ~= nil),
			}
			table.insert(ownedHeroesList, rec)
			heroByKey[charKey] = rec

			if dupeCount > 0 and grade < 5 then -- [SỬA] chỉ cộng Grade khi chưa chạm trần +5 và đẩy đủ số bản trùng đang có trong 1 nhịp
				for _ = 1, math.min(dupeCount, 5 - grade) do -- [THÊM MỚI]
					table.insert(snap.PendingDupes, charKey)
				end -- [THÊM MỚI]
			end
			if canAwaken or canCraftMedal then
				table.insert(snap.AwakenCandidates, {
					Key = charKey,
					Name = heroName,
					CanAwaken = canAwaken,
					CanCraftMedal = canCraftMedal,
					MedalOreCost = medalOreCost,
					Priority = score,
				})
			end

			local isLimitedHero = (not isDivine and not isSecret) and ((type(cdef) == "table" and cdef.limited == true) or (type(rInfo) == "table" and rInfo.limited == true)) -- [THÊM MỚI]
			RegisterRareFingerprint("hero:" .. charKey, "Hero", heroName, isLimitedHero and "Limited" or rarityName) -- [SỬA]
		end
	end

	table.sort(ownedHeroesList, function(a, b)
		return a.Score > b.Score
	end)
	table.sort(snap.AwakenCandidates, function(a, b)
		return a.Priority > b.Priority
	end)
	snap.OwnsDivine = ownsDivine
	ScriptStorage.OwnedHeroes = ownedHeroesList

	-- [SỬA] Xếp đội hình tối ưu 4 tướng kết hợp Sức mạnh trần + Khung chuẩn (1 Tank + 1 Healer/Support + 2 Carry DPS) + Kích duyên Team-Up
	-- (Có ngưỡng bảo vệ chênh lệch tối đa 1 bậc hiếm: không bao giờ nhét tướng Rare/Epic yếu thay cho tướng Mythic/Secret chủ lực!)
	local available = {}
	for _, h in ipairs(ownedHeroesList) do
		if not h.Away then
			table.insert(available, h)
		end
	end
	table.sort(available, function(a, b) -- [THÊM MỚI] xét khung đội theo PotentialScore để tướng mới Lv.1 không bị gạt ngoài ghế dự bị
		if a.PotentialScore ~= b.PotentialScore then
			return a.PotentialScore > b.PotentialScore
		end
		return a.Score > b.Score
	end)

	-- [SỬA] Đọc động toàn bộ 25 tổ hợp kích duyên từ Shared.Passives.TeamUps (tính theo trọng số thật atk/spd/sp/crit + hiệu ứng đầu Wave)
	local liveTeamUps = (M.Passives and type(M.Passives.TeamUps) == "table" and #M.Passives.TeamUps > 0 and M.Passives.TeamUps) or nil -- [THÊM MỚI]
	local availKeySet = {} -- [THÊM MỚI]
	for _, ah in ipairs(available) do -- [THÊM MỚI]
		availKeySet[ah.Key] = true -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local function calcTeamUpBonus(cand, pickedList) -- [SỬA]
		if #pickedList == 0 then -- [SỬA]
			return 0
		end
		local bonus = 0
		if liveTeamUps then -- [THÊM MỚI]
			for _, tu in ipairs(liveTeamUps) do -- [THÊM MỚI]
				if type(tu) == "table" and type(tu.keys) == "table" and table.find(tu.keys, cand.Key) then -- [THÊM MỚI]
					local hits, allOwned = 0, true -- [THÊM MỚI]
					for _, gk in ipairs(tu.keys) do -- [THÊM MỚI]
						if not availKeySet[gk] then -- [THÊM MỚI]
							allOwned = false -- [THÊM MỚI]
							break -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if gk ~= cand.Key then -- [THÊM MỚI]
							for _, pk in ipairs(pickedList) do -- [THÊM MỚI]
								if pk.Key == gk then -- [THÊM MỚI]
									hits = hits + 1 -- [THÊM MỚI]
									break -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
					if allOwned and hits > 0 then -- [THÊM MỚI]
						local p = type(tu.pair) == "table" and tu.pair or {} -- [THÊM MỚI]
						local statW = ((tonumber(p.atk) or 0) * 320000)
							+ ((tonumber(p.spd) or 0) * 260000)
							+ ((tonumber(p.sp) or 0) * 200000)
							+ ((tonumber(p.crit) or 0) * 180000)
							+ (tu.pv and 90000 or 0) -- [THÊM MỚI]
						local fullW = math.max(160000, math.floor(statW)) -- [THÊM MỚI]
						if (hits + 1) >= #tu.keys then -- [THÊM MỚI] kích hoạt trọn bộ 2/2 hoặc 3/3 ngay lượt chọn này
							bonus = bonus + fullW -- [THÊM MỚI]
						elseif (#pickedList + (#tu.keys - hits)) <= 4 then -- [THÊM MỚI] bước đệm ghép bộ 3 tướng khi kho đã có đủ cả 3
							bonus = bonus + math.floor(fullW * 0.45) -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return bonus -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if type(META_DB.TeamUps) ~= "table" then -- [THÊM MỚI]
			return 0 -- [THÊM MỚI]
		end -- [THÊM MỚI]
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

	local hasMythicTank = false -- [THÊM MỚI]
	for _, h in ipairs(ownedHeroesList) do -- [THÊM MỚI]
		if h.Class == "tank" and h.RarityRank >= 4 then -- [THÊM MỚI]
			hasMythicTank = true -- [THÊM MỚI]
			break -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	if #available > 0 then
		local chosen = {}
		local pickedSet = {}
		local pickCount = math.min(4, #available)
		local topRarity = available[1].RarityRank -- [THÊM MỚI]
		local minRoleRarity = math.max(3, topRarity - 1) -- [THÊM MỚI] bảo vệ không lấy tướng vai trò thua chủ lực quá 1 bậc hiếm

		local function pickRoleBest(roleCheck) -- [THÊM MỚI]
			for _, cand in ipairs(available) do
				if not pickedSet[cand.Key] and roleCheck(cand) then
					pickedSet[cand.Key] = true
					table.insert(chosen, cand)
					return cand
				end
			end
			return nil
		end

		-- 1. Chốt 1 Tank mở giao tranh (nếu kho đã có Tank từ Legendary+ và không thua chủ lực quá 1 bậc)
		pickRoleBest(function(h) -- [THÊM MỚI]
			return h.Class == "tank" and h.RarityRank >= minRoleRarity
		end)
		-- 2. Chốt 1 Healer / Support giữ nhịp hồi phục & phá giáp Boss (chấp nhận cả Epic Healer đã Awaken khi đội đang ở tầm Mythic)
		pickRoleBest(function(h) -- [THÊM MỚI]
			local tierOk = (h.RarityRank >= minRoleRarity) or (h.RarityRank == 2 and h.Awakened and topRarity <= 4)
			return (h.Class == "healer" or h.Class == "support") and tierOk
		end)
		-- 3. Lấp đầy các suất còn lại bằng Carry/Fighter mạnh nhất (có tính cộng hưởng kích duyên Team-Up)
		while #chosen < pickCount do -- [THÊM MỚI]
			local bestCand, bestEval = nil, -1
			for _, cand in ipairs(available) do
				if not pickedSet[cand.Key] then
					local synBonus = (cand.RarityRank >= minRoleRarity) and calcTeamUpBonus(cand, chosen) or 0 -- [SỬA] đổi tên tránh trùng global syn
					local eval = cand.PotentialScore + (cand.Level * 1200) + synBonus -- [SỬA]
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

		-- Xếp vị trí đứng từ trái sang phải (Slot 1..4): Tank -> Fighter -> Ranged/DPS -> Support -> Healer
		local POS_WEIGHT = { tank = 5, fighter = 4, ranged = 3, support = 2, healer = 1 } -- [THÊM MỚI]
		table.sort(chosen, function(a, b)
			local aPos = POS_WEIGHT[a.Class] or 3 -- [SỬA]
			local bPos = POS_WEIGHT[b.Class] or 3 -- [SỬA]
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

	-- [SỬA] Chọn Mythic tốt nhất chưa sở hữu để Craft với 10 Mythic Tokens (ưu tiên Tank Pure-White Devil/Phantom Knight nếu đội thiếu Tank Mythic)
	if snap.MythicTokens >= snap.MythicCraftCost and Defs and type(Defs.MythicList) == "table" then
		local bestKey, bestScore = nil, -1
		for _, mKey in ipairs(Defs.MythicList) do
			if type(mKey) == "string" and not heroByKey[mKey] then
				local cdef = Defs.Chars and Defs.Chars[mKey]
				local mName = (cdef and cdef.name) or mKey
				local mClass = (cdef and tostring(cdef.class or "")) or "" -- [THÊM MỚI]
				local pIdx = heroPrio[string.lower(mName)]
				local tankNeedBonus = ((not hasMythicTank) and mClass == "tank") and 500 or 0 -- [THÊM MỚI]
				local sc = (pIdx and (1000 - pIdx) or 100) + tankNeedBonus -- [SỬA]
				if sc > bestScore then
					bestScore = sc
					bestKey = mKey
				end
			end
		end
		snap.CraftableMythicKey = bestKey
	end

	-- [THÊM MỚI] Bộ chia đều XP Scrolls cho đội 4 tướng (kéo con Level thấp đuổi bằng mặt bằng đội trước, ngang cấp rồi thì chia đều cùng lên!)
	snap.ScrollPlan = {} -- [THÊM MỚI]
	do -- [THÊM MỚI]
		local totalSc = (snap.Scrolls.s or 0) + (snap.Scrolls.m or 0) + (snap.Scrolls.l or 0) -- [THÊM MỚI]
		if totalSc > 0 then -- [THÊM MỚI]
			local xpVal = { s = 300, m = 1500, l = 6000 } -- [SỬA] chuẩn giá dự phòng XP của Small (300) / Medium (1,500) / Large (6,000)
			if Balance and type(Balance.ScrollById) == "table" then -- [THÊM MỚI]
				for _, sid in ipairs({ "s", "m", "l" }) do -- [THÊM MỚI]
					local sb = Balance.ScrollById[sid] -- [THÊM MỚI]
					local v = type(sb) == "table" and tonumber(sb.xp or sb.val or sb.amount) or nil -- [THÊM MỚI]
					if v and v > 0 then -- [THÊM MỚI]
						xpVal[sid] = v -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local xpMap = type(data.xp) == "table" and data.xp or {} -- [THÊM MỚI]
			local function getXpNeeded(lv, rarRank) -- [THÊM MỚI]
				if Balance and type(Balance.XpToNext) == "function" then -- [THÊM MỚI]
					local ok1, n1 = SafeFnCall(Balance.XpToNext, lv, rarRank) -- [THÊM MỚI]
					if ok1 and tonumber(n1) and tonumber(n1) > 0 then -- [THÊM MỚI]
						return tonumber(n1) -- [THÊM MỚI]
					end -- [THÊM MỚI]
					local ok2, n2 = SafeFnCall(Balance.XpToNext, lv) -- [THÊM MỚI]
					if ok2 and tonumber(n2) and tonumber(n2) > 0 then -- [THÊM MỚI]
						return tonumber(n2) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				return math.max(50, lv * 120) -- [THÊM MỚI]
			end -- [THÊM MỚI]

			local simUnits = {} -- [THÊM MỚI]
			for idx, tk in ipairs(snap.BestTeam4) do -- [THÊM MỚI]
				local h = heroByKey[tk] -- [THÊM MỚI]
				if h and h.Level < h.MaxLevel then -- [THÊM MỚI]
					table.insert(simUnits, { -- [THÊM MỚI]
						Key = h.Key, -- [THÊM MỚI]
						Order = idx, -- [THÊM MỚI]
						Lv = h.Level, -- [THÊM MỚI]
						MaxLv = h.MaxLevel, -- [THÊM MỚI]
						Xp = math.max(0, tonumber(xpMap[h.Key]) or 0), -- [THÊM MỚI]
						RarityRank = h.RarityRank, -- [THÊM MỚI]
						Alloc = { l = 0, m = 0, s = 0 }, -- [THÊM MỚI]
					}) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			-- Dự phòng: nếu cả 4 tướng chính đã max cấp thì nâng 1 tướng dự bị mạnh nhất tiếp theo
			if #simUnits == 0 then -- [THÊM MỚI]
				for _, h in ipairs(available) do -- [THÊM MỚI]
					if h.Level < h.MaxLevel then -- [THÊM MỚI]
						table.insert(simUnits, { Key = h.Key, Order = 1, Lv = h.Level, MaxLv = h.MaxLevel, Xp = math.max(0, tonumber(xpMap[h.Key]) or 0), RarityRank = h.RarityRank, Alloc = { l = 0, m = 0, s = 0 } }) -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			local pool = { l = math.min(snap.Scrolls.l or 0, 200), m = math.min(snap.Scrolls.m or 0, 200), s = math.min(snap.Scrolls.s or 0, 200) } -- [THÊM MỚI]
			local stepsGuard = 0 -- [THÊM MỚI]
			while (pool.l + pool.m + pool.s) > 0 and stepsGuard < 400 do -- [THÊM MỚI]
				stepsGuard = stepsGuard + 1 -- [THÊM MỚI]
				local lowestUnit = nil -- [THÊM MỚI]
				for _, u in ipairs(simUnits) do -- [THÊM MỚI] luôn chọn con có Level thấp nhất hiện tại trong đội 4 tướng
					if u.Lv < u.MaxLv then -- [THÊM MỚI]
						if (not lowestUnit) or (u.Lv < lowestUnit.Lv) or (u.Lv == lowestUnit.Lv and u.Order < lowestUnit.Order) then -- [THÊM MỚI]
							lowestUnit = u -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if not lowestUnit then -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]

				-- Cấp cuộn XP vừa đủ để lowestUnit tăng đúng +1 Level (tránh phí cuộn to khi chỉ thiếu ít XP), rồi vòng sau xét lại con thấp nhất
				local startLv = lowestUnit.Lv -- [THÊM MỚI]
				local innerGuard = 0 -- [THÊM MỚI]
				while lowestUnit.Lv == startLv and lowestUnit.Lv < lowestUnit.MaxLv and (pool.l + pool.m + pool.s) > 0 and innerGuard < 80 do -- [THÊM MỚI]
					innerGuard = innerGuard + 1 -- [THÊM MỚI]
					local need = math.max(1, getXpNeeded(lowestUnit.Lv, lowestUnit.RarityRank) - lowestUnit.Xp) -- [THÊM MỚI]
					local pickId = nil -- [THÊM MỚI]
					if pool.l > 0 and (need >= xpVal.l * 0.70 or (pool.m == 0 and pool.s == 0)) then -- [THÊM MỚI]
						pickId = "l" -- [THÊM MỚI]
					elseif pool.m > 0 and (need >= xpVal.m * 0.60 or pool.s == 0) then -- [THÊM MỚI]
						pickId = "m" -- [THÊM MỚI]
					elseif pool.s > 0 then -- [THÊM MỚI]
						pickId = "s" -- [THÊM MỚI]
					elseif pool.m > 0 then -- [THÊM MỚI]
						pickId = "m" -- [THÊM MỚI]
					elseif pool.l > 0 then -- [THÊM MỚI]
						pickId = "l" -- [THÊM MỚI]
					end -- [THÊM MỚI]
					if not pickId then -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
					pool[pickId] = pool[pickId] - 1 -- [THÊM MỚI]
					lowestUnit.Alloc[pickId] = lowestUnit.Alloc[pickId] + 1 -- [THÊM MỚI]
					lowestUnit.Xp = lowestUnit.Xp + xpVal[pickId] -- [THÊM MỚI]
					while lowestUnit.Lv < lowestUnit.MaxLv do -- [THÊM MỚI]
						local req = getXpNeeded(lowestUnit.Lv, lowestUnit.RarityRank) -- [THÊM MỚI]
						if lowestUnit.Xp >= req then -- [THÊM MỚI]
							lowestUnit.Xp = lowestUnit.Xp - req -- [THÊM MỚI]
							lowestUnit.Lv = lowestUnit.Lv + 1 -- [THÊM MỚI]
						else -- [THÊM MỚI]
							break -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			for _, u in ipairs(simUnits) do -- [THÊM MỚI]
				for _, sid in ipairs({ "l", "m", "s" }) do -- [THÊM MỚI]
					if (u.Alloc[sid] or 0) > 0 then -- [THÊM MỚI]
						table.insert(snap.ScrollPlan, { Key = u.Key, ScrollId = sid, Qty = u.Alloc[sid] }) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Xét giai đoạn Xây Nền Móng Thông Minh (mục tiêu 160,000 Power + vượt World 1 9-5, có cầu chì tạm dừng đốt Gem khi phôi tướng đã ngon nhưng đang thiếu cấp/đồ)
	do -- [THÊM MỚI]
		local targetFoundPwr = math.max(59000, tonumber(Config.SummonAndRoll.FoundationTargetPower) or 160000) -- [THÊM MỚI]
		local w1Cleared = (type(data.story) == "table" and (tonumber(data.story[45]) or 0) > 0) -- [THÊM MỚI] Stage 45 = 9-5 Normal
		local strongCoreCount = 0 -- [THÊM MỚI]
		local sumLv, sumGrade = 0, 0 -- [THÊM MỚI]
		for _, tk in ipairs(snap.BestTeam4) do -- [THÊM MỚI]
			local h = heroByKey[tk] -- [THÊM MỚI]
			if h then -- [THÊM MỚI]
				sumLv = sumLv + h.Level -- [THÊM MỚI]
				sumGrade = sumGrade + h.Grade -- [THÊM MỚI]
				if h.RarityRank >= 4 or h.IsMetaSupport or (h.RarityRank == 2 and h.Awakened) then -- [THÊM MỚI]
					strongCoreCount = strongCoreCount + 1 -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local teamCnt = math.max(1, #snap.BestTeam4) -- [THÊM MỚI]
		local avgLv = sumLv / teamCnt -- [THÊM MỚI]
		local avgGrade = sumGrade / teamCnt -- [THÊM MỚI]
		snap.InFoundationWork = (snap.Power < targetFoundPwr) or (not w1Cleared) or (#snap.BestTeam4 < 4) -- [THÊM MỚI]
		snap.FoundationTargetPower = targetFoundPwr -- [THÊM MỚI]
		if snap.InFoundationWork then -- [THÊM MỚI]
			-- Nếu chưa đủ 4 phôi tướng chuẩn Meta/Mythic+ HOẶC đội đã lên cấp cao (avgLv >= 52) mà vẫn kẹt dưới mốc Nền Móng -> quay x50 Standard nâng bậc & Grade!
			-- Nếu đã cầm đủ 4 phôi tướng mạnh nhưng tướng mới quay còn cấp thấp (< 52) -> tạm dừng quay để giữ Gem và dồn đi cày XP/Gear/Medal đẩy Power trước!
			snap.InFoundationSummon = (#snap.BestTeam4 < 4) or (strongCoreCount < 4) or (avgLv >= 52 and avgGrade < 4.5) -- [THÊM MỚI]
			snap.FoundationPausedForLeveling = (not snap.InFoundationSummon) -- [THÊM MỚI]
		else -- [THÊM MỚI]
			snap.InFoundationSummon = false -- [THÊM MỚI]
			snap.FoundationPausedForLeveling = false -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [SỬA] Đổ danh sách 4 tướng đang ra trận lên ScriptStorage.EquippedTeam (KHÔNG bao giờ ghi đè rỗng nếu đã có đội hình, chấm dứt nhảy Hero Slot!)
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

	-- Quét túi vật phẩm Secret/Divine có thể giao dịch (Pets.SecretStacks)
	local bagSecrets = {}
	if Pets and type(Pets.SecretStacks) == "table" and type(Pets.Eggs) == "function" then
		for _, stackDef in pairs(Pets.SecretStacks) do
			if type(stackDef) == "table" and stackDef.key then
				local okCnt, cnt = SafeFnCall(Pets.Eggs, data, stackDef.key)
				local n = okCnt and math.floor(tonumber(cnt) or 0) or 0
				if n > 0 then
					local sName = tostring(stackDef.name or stackDef.key)
					local scDef = (Defs and type(Defs.Chars) == "table" and stackDef.char) and Defs.Chars[stackDef.char] or nil -- [THÊM MỚI] nhận diện động mọi tướng Divine trong Bag
					local isDiv = (stackDef.char == "soulking") or (type(scDef) == "table" and scDef.divine == true) -- [SỬA]
					local rar = isDiv and "Divine" or "Secret"
					table.insert(bagSecrets, {
						StackKey = stackDef.key,
						CharKey = stackDef.char,
						Name = sName,
						Rarity = rar,
						Count = n,
					})
					local keptHeroInBag = (keepHeroMap[string.lower(sName)] ~= nil) or (keepHeroMap[string.lower(tostring(stackDef.char or ""))] ~= nil) -- [THÊM MỚI] bảo vệ thẻ tướng trong Bag nếu có tên trong KeepList.Heroes
					if not keptHeroInBag then -- [THÊM MỚI]
						table.insert(snap.BagSecretStacks, {
							StackKey = stackDef.key,
							CharKey = stackDef.char,
							Name = sName,
							Count = n,
						})
					end -- [THÊM MỚI]
					RegisterRareFingerprint("bag:" .. tostring(stackDef.key) .. ":" .. tostring(n), "BagHero", sName, rar)
				end
			end
		end
	end
	ScriptStorage.BagHeroItems = bagSecrets

	-- Bond Focus & Skill Tree (chỉ mở khi game bật Shared.SkillTree.Enabled)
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
	end
	-- [SỬA] Mở khóa SkillTree cho tướng đạt UnlockLevel (Lv.80) theo cấu trúc nodes thực tế trong Shared.SkillTree (V12)
	local stUnlockLv = (SkillTree and tonumber(SkillTree.UnlockLevel)) or 80 -- [THÊM MỚI]
	if SkillTree and type(SkillTree.Free) == "function" then -- [SỬA] bỏ điều kiện SkillTree.Enabled không tồn tại
		for _, tk in ipairs(snap.CurrentTeam4) do
			local hObj = heroByKey[tk] -- [THÊM MỚI]
			if hObj and hObj.Level >= stUnlockLv then -- [THÊM MỚI]
				local okFr, freePts = SafeFnCall(SkillTree.Free, data, tk)
				if okFr and (tonumber(freePts) or 0) > 0 then -- [SỬA]
					local tree = (type(SkillTree.TreeOf) == "function" and SafeFnResult(SkillTree.TreeOf, tk))
						or (type(SkillTree.Trees) == "table" and SkillTree.Trees[hObj.Class])
						or nil -- [SỬA] dùng SafeFnResult an toàn
					if type(tree) == "table" then -- [SỬA]
						local spentHero = type(data.skill) == "table" and type(data.skill[tk]) == "table" and data.skill[tk] or {}
						for bIdx, branch in ipairs(tree) do
							if type(branch) == "table" then
								local bId = branch.id -- [THÊM MỚI]
								local nodeCap = (type(branch.nodes) == "table" and #branch.nodes) or tonumber(SkillTree.PerBranch) or #branch -- [THÊM MỚI]
								local rawProg = (bId and spentHero[bId]) or spentHero[bIdx] -- [THÊM MỚI]
								local curRank = 0 -- [THÊM MỚI]
								if type(rawProg) == "number" then -- [THÊM MỚI]
									curRank = rawProg -- [THÊM MỚI]
								elseif type(rawProg) == "table" then -- [THÊM MỚI]
									for nIdx = 1, nodeCap do -- [THÊM MỚI]
										if rawProg[nIdx] then curRank = curRank + 1 end -- [THÊM MỚI]
									end -- [THÊM MỚI]
								end -- [THÊM MỚI]
								if nodeCap > 0 and curRank < nodeCap then -- [SỬA]
									snap.SkillSpendTarget = { Key = tk, Branch = bId or bIdx, BranchIdx = bIdx } -- [SỬA]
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
			end -- [THÊM MỚI]
		end
	end
	end) -- [THÊM MỚI]

	RunBridgeSection("PetsAndCharms", function() -- [THÊM MỚI]
	-- [SỬA] Tính sức chứa túi Pet thật của Server (gồm cả CrownPerks Update 4, tắt tạm HasPass hook để không bị phình ảo từ UnlockAllGamepasses!)
	local realPetCap = ((Pets and tonumber(Pets.BagCap)) or 100) + (snap.RawPassOwn.petbag and ((Pets and tonumber(Pets.BagBonus)) or 100) or 0) -- [SỬA] BagBonus thật = 100
	if Pets and type(Pets.Cap) == "function" then -- [THÊM MỚI] dùng trực tiếp Shared.Pets.Cap(data) khi tắt tạm BypassPassHook
		BypassPassHook = true -- [THÊM MỚI]
		local okCap, srvPetCap = SafeFnCall(Pets.Cap, data) -- [THÊM MỚI]
		BypassPassHook = false -- [THÊM MỚI]
		if okCap and tonumber(srvPetCap) and tonumber(srvPetCap) >= 50 then -- [THÊM MỚI]
			realPetCap = math.floor(tonumber(srvPetCap)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local curPetCount = (Pets and type(Pets.Count) == "function" and tonumber(SafeFnResult(Pets.Count, data))) or 0 -- [SỬA]
	snap.PetRoom = math.max(0, realPetCap - curPetCount) -- [SỬA]
	snap.EquippedPetUid = tostring(data.petId or "")
	local keepPetMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Pets or nil) -- [SỬA] KeepList.Pets chỉ dùng để tự khóa & chặn Fuse/bán
	local petPrio = BuildPriorityLookup(Config.SummonAndRoll.PriorityPets) -- [SỬA] không gộp KeepList.Pets vào thứ tự đeo Pet
	local ownedPets = {}
	local petsBySpecies = {}
	local equippedPetLabel = "None"
	local equippedPetSprite = nil -- [THÊM MỚI]
	local maxPetStars = (Pets and tonumber(Pets.MaxStars)) or 5

	if type(data.petBag) == "table" then
		for uid, p in pairs(data.petBag) do
			if type(p) == "table" and p.k then
				local uidStr = tostring(uid)
				local pKey = tostring(p.k)
				local pDef = ((Pets and type(Pets.Defs) == "table") and Pets.Defs[pKey])
					or (Pets and type(Pets.Def) == "function" and SafeFnResult(Pets.Def, pKey))
					or nil -- [SỬA] fallback qua Pets.Def(pKey)
				local pName = (type(pDef) == "table" and pDef.name) or pKey
				-- [SỬA] FIX LỖI CHẾT TOÀN BỘ 10 PHÂN HỆ: Shared.Pets.Rarity(pKey) trả về BẢNG RarityInfo (không phải số!), nên so sánh rIdx >= 6 gây crash "attempt to compare number <= table"!
				local rIdx = 1 -- [SỬA]
				local rInfo = nil -- [SỬA]
				if type(pDef) == "table" then -- [THÊM MỚI] đọc đúng trường pDef.rarity (1..6) trong Shared.Pets.Defs
					local rawDefR = tonumber(pDef.rarity) or tonumber(pDef.r) -- [THÊM MỚI]
					if rawDefR then -- [THÊM MỚI]
						rIdx = math.clamp(math.floor(rawDefR), 1, 6) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if Pets and type(Pets.Rarity) == "function" then -- [THÊM MỚI] xử lý an toàn mọi kiểu trả về (table / number / string)
					local pr = SafeFnResult(Pets.Rarity, pKey) -- [THÊM MỚI]
					if type(pr) == "table" then -- [THÊM MỚI]
						rInfo = pr -- [THÊM MỚI]
						local tblR = tonumber(pr.r) or tonumber(pr.rank) or tonumber(pr.tier) or tonumber(pr.id) -- [THÊM MỚI]
						if tblR then -- [THÊM MỚI]
							rIdx = math.clamp(math.floor(tblR), 1, 6) -- [THÊM MỚI]
						elseif type(pr.name) == "string" then -- [THÊM MỚI]
							local rnLow = string.lower(pr.name) -- [THÊM MỚI]
							rIdx = (rnLow == "divine" and 6) or (rnLow == "secret" and 5) or (rnLow == "mythic" and 4) or (rnLow == "legendary" and 3) or (rnLow == "epic" and 2) or rIdx -- [THÊM MỚI]
						end -- [THÊM MỚI]
					elseif type(pr) == "number" then -- [THÊM MỚI]
						rIdx = math.clamp(math.floor(pr), 1, 6) -- [THÊM MỚI]
					elseif type(pr) == "string" then -- [THÊM MỚI]
						local rnLow = string.lower(pr) -- [THÊM MỚI]
						rIdx = (rnLow == "divine" and 6) or (rnLow == "secret" and 5) or (rnLow == "mythic" and 4) or (rnLow == "legendary" and 3) or (rnLow == "epic" and 2) or rIdx -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if not rInfo and Pets and type(Pets.RarityInfo) == "function" then -- [THÊM MỚI]
					local ri = SafeFnResult(Pets.RarityInfo, rIdx) -- [THÊM MỚI]
					if type(ri) == "table" then -- [THÊM MỚI]
						rInfo = ri -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if not rInfo and Pets and type(Pets.Rarities) == "table" then -- [SỬA]
					rInfo = Pets.Rarities[rIdx] -- [SỬA]
				end -- [THÊM MỚI]
				local rName = (type(rInfo) == "table" and type(rInfo.name) == "string" and rInfo.name)
					or (rIdx >= 6 and "Divine" or rIdx == 5 and "Secret" or rIdx == 4 and "Mythic" or rIdx == 3 and "Legendary" or rIdx == 2 and "Epic" or "Rare") -- [SỬA]
				local shiny = (Pets and type(Pets.IsShiny) == "function" and SafeFnResult(Pets.IsShiny, p) == true) or (p.sh == true) -- [SỬA]
				local stars = math.floor(tonumber(p.st) or 0)
				local locked = (p.lk == true)
				local quality = (Pets and type(Pets.Quality) == "function" and tonumber(SafeFnResult(Pets.Quality, p))) or 1 -- [SỬA]
				local isEq = (uidStr == snap.EquippedPetUid)

				local pPrioIdx = petPrio[string.lower(pName)]
				local score = (rIdx * 1000000)
					+ (pPrioIdx and ((50 - pPrioIdx) * 15000) or 0)
					+ (shiny and 450000 or 0)
					+ (stars * 60000)
					+ math.floor(quality * 2000)

				local pRec = {
					Uid = uidStr,
					Key = pKey,
					Name = pName,
					Rarity = rName,
					RarityIdx = rIdx,
					Shiny = shiny,
					Stars = stars,
					Locked = locked,
					Equipped = isEq,
					Score = score,
				}
				table.insert(ownedPets, pRec)
				petsBySpecies[pKey] = petsBySpecies[pKey] or {}
				table.insert(petsBySpecies[pKey], pRec)

				local keepByUser = (keepPetMap[string.lower(pName)] ~= nil) or (keepPetMap[string.lower(pKey)] ~= nil) -- [THÊM MỚI]
				if isEq then
					equippedPetLabel = string.format("%s%s%s", pName, shiny and " [S]" or "", stars > 0 and (" *" .. stars) or "")
					-- [THÊM MỚI] Lấy ảnh pixel thật của Pet đang đeo qua Pets.Art / Pets.FormOfSh / Client.Assets
					local petForm = (Pets and type(Pets.FormOfSh) == "function" and SafeFnResult(Pets.FormOfSh, p.sh))
						or (Pets and type(Pets.FormOf) == "function" and SafeFnResult(Pets.FormOf, p))
						or nil -- [SỬA]
					local petArtKey = (Pets and type(Pets.Art) == "function" and SafeFnResult(Pets.Art, pKey, petForm)) or nil -- [SỬA]
					equippedPetSprite = ResolveSpriteDescriptor(Assets, { petArtKey, pKey })
				end
				local isLimitedPet = (rIdx < 5) and ((type(pDef) == "table" and pDef.limited == true) or string.lower(tostring(rName)) == "limited") -- [THÊM MỚI]
				pRec.IsLimited = isLimitedPet -- [THÊM MỚI]
				pRec.KeepByUser = keepByUser -- [THÊM MỚI] KeepList.Pets để trống {} thì false, có điền tên thì tự khóa
				if (rIdx >= 4 or isLimitedPet or keepByUser) and not locked then -- [SỬA] chỉ khóa Mythic+(r>=4)/Limited/KeepList.Pets; bỏ giữ Pet Shiny bậc thấp Rare..Legendary (r<=3) để thay ra là bán luôn
					table.insert(snap.PetsToLock, uidStr)
				end
				RegisterRareFingerprint("pet:" .. uidStr, "Pet", pName, isLimitedPet and "Limited" or rName) -- [SỬA]
			end
		end
	end
	table.sort(ownedPets, function(a, b)
		return a.Score > b.Score
	end)
	ScriptStorage.OwnedPets = ownedPets
	ScriptStorage.EquippedPet = equippedPetLabel
	ScriptStorage.EquippedPetSprite = equippedPetSprite -- [THÊM MỚI]
	snap.BestPetUid = (ownedPets[1] and ownedPets[1].Uid) or ""

	-- [THÊM MỚI] Dự phòng khóa cứng bản mạnh nhất của mỗi loài Pet xịn (Mythic / META_DB) để không bao giờ bị bán hay mất dù KeepList.Pets để trống {}
	local lockUidSet = {} -- [THÊM MỚI]
	for _, lUid in ipairs(snap.PetsToLock) do -- [THÊM MỚI]
		lockUidSet[lUid] = true -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local petByUid = {} -- [THÊM MỚI]
	for _, pr in ipairs(ownedPets) do -- [THÊM MỚI]
		petByUid[pr.Uid] = pr -- [THÊM MỚI]
	end -- [THÊM MỚI]
	for _, group in pairs(petsBySpecies) do -- [THÊM MỚI]
		table.sort(group, function(a, b) -- [THÊM MỚI]
			return a.Score > b.Score -- [THÊM MỚI]
		end) -- [THÊM MỚI]
		local topPet = group[1] -- [THÊM MỚI]
		if topPet and not topPet.Locked and not lockUidSet[topPet.Uid] and (topPet.RarityIdx >= 4 or META_DB.Pets[topPet.Name] ~= nil) then -- [THÊM MỚI]
			lockUidSet[topPet.Uid] = true -- [THÊM MỚI]
			table.insert(snap.PetsToLock, topPet.Uid) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- Tìm các cặp Pet trùng hợp lệ để Fuse nâng Sao (chỉ gộp Pet Rare..Legendary kể cả Shiny thấp; giữ nguyên mọi bản Pet Mythic/Limited/Secret/Divine/KeepList để Trade & Đấu giá)
	snap.PetFusePairs = {} -- [THÊM MỚI] hỗ trợ ghép tối đa 4 cặp/nhịp thay vì 1 cặp/8s
	local fuseReservedUids = {} -- [THÊM MỚI]
	for _, group in pairs(petsBySpecies) do
		if #group >= 2 then
			local host = group[1] -- [SỬA] group đã được sắp giảm dần theo Score
			if host.RarityIdx < 4 and not host.IsLimited and not host.KeepByUser and host.Stars < maxPetStars then -- [SỬA] cho phép nâng Sao cho Pet từ Legendary trở xuống (kể cả Shiny thấp), giữ nguyên Mythic+ 0 sao để Trade/Bán
				local hostRemainingRoom = maxPetStars - host.Stars -- [THÊM MỚI]
				for i = #group, 2, -1 do
					local fodder = group[i]
					if hostRemainingRoom > 0 and not fodder.Locked and not lockUidSet[fodder.Uid] and not fuseReservedUids[fodder.Uid] and fodder.RarityIdx < 4 and not fodder.IsLimited and fodder.Stars == 0 and not fodder.Equipped and not fodder.KeepByUser then -- [SỬA] chặn Fuse từ bậc Mythic (>= 4) trở lên để giữ nhiều bản giao dịch/bán
						fuseReservedUids[host.Uid] = true -- [THÊM MỚI]
						fuseReservedUids[fodder.Uid] = true -- [THÊM MỚI]
						hostRemainingRoom = hostRemainingRoom - 1 -- [THÊM MỚI]
						local pairObj = { TargetUid = host.Uid, FodderUid = fodder.Uid, Name = host.Name } -- [THÊM MỚI]
						table.insert(snap.PetFusePairs, pairObj) -- [THÊM MỚI]
						if not snap.PetFusePair then -- [THÊM MỚI] giữ tương thích trường đơn
							snap.PetFusePair = pairObj -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if #snap.PetFusePairs >= 4 then -- [THÊM MỚI]
							break
						end -- [THÊM MỚI]
					end
				end
			end
			if #snap.PetFusePairs >= 4 then -- [SỬA]
				break
			end
		end
	end
	if Pets and type(Pets.Extras) == "function" then
		local okEx, exList = SafeFnCall(Pets.Extras, data)
		if okEx and type(exList) == "table" then
			for _, exEntry in ipairs(exList) do -- [SỬA] chỉ dùng để khóa bảo vệ Pet Mythic+/Limited/KeepList, tuyệt đối KHÔNG gọi lệnh gom bán Pet('extras')
				local exUid = tostring(type(exEntry) == "table" and (exEntry.uid or exEntry.id or "") or exEntry)
				local pr = petByUid[exUid]
				if pr and (pr.RarityIdx >= 4 or pr.IsLimited or pr.KeepByUser or META_DB.Pets[pr.Name] ~= nil) then -- [SỬA] bỏ giữ Pet Shiny bậc thấp (r<=3)
					if not pr.Locked and not lockUidSet[pr.Uid] then
						lockUidSet[pr.Uid] = true
						table.insert(snap.PetsToLock, pr.Uid)
					end
				end
			end
		end
	end
	-- [SỬA] Tự bán từng con Pet Rare..Legendary (r<=3, bao gồm cả Shiny bậc thấp) cũ đã bị thay thế qua Pet("sell", uid); giữ nguyên Mythic+/Limited/KeepList & phôi Fuse!
	local bestPetObj = ownedPets[1]
	if bestPetObj then
		local keepSpeciesForFuse = (bestPetObj.RarityIdx <= 3 and not bestPetObj.IsLimited and bestPetObj.Stars < maxPetStars) and bestPetObj.Key or nil -- [SỬA]
		for _, pr in ipairs(ownedPets) do
			if pr.RarityIdx <= 3
				and (not pr.Equipped)
				and (pr.Uid ~= snap.BestPetUid)
				and (not fuseReservedUids[pr.Uid]) -- [SỬA] bảo vệ toàn bộ phôi đang xếp hàng Fuse
				and (not pr.IsLimited) -- [SỬA] bỏ điều kiện chặn bán Pet Shiny bậc thấp (r<=3)
				and (not pr.KeepByUser)
				and (META_DB.Pets[pr.Name] == nil)
				and (pr.Key ~= keepSpeciesForFuse)
			then
				if pr.Locked then -- Pet Rare..Legendary cũ lỡ bị bản trước khóa vì có sao -> mở khóa trước để nhịp sau bán từng con
					table.insert(snap.PetsToUnlock, pr.Uid)
				else
					table.insert(snap.PetsToSell, pr.Uid)
				end
			end
		end
	end
	snap.AvailableCapsules = {} -- [THÊM MỚI] hỗ trợ cả Charm Capsule thường (id=1, capSpins) lẫn Christmas Charm Capsule Update 4 (id=3, christmasCapsules) kiểu số nguyên!
	if Pets and type(Pets.Capsules) == "table" then -- [SỬA]
		for capIdx, capDef in ipairs(Pets.Capsules) do -- [SỬA]
			if type(capDef) == "table" then -- [SỬA]
				local numId = tonumber(capDef.id) or capIdx -- [THÊM MỚI] giữ đúng kiểu number (1, 3) của Shared.Pets.Capsules
				local cnt = 0 -- [THÊM MỚI]
				if type(Pets.CapsuleCount) == "function" then -- [THÊM MỚI]
					local okCc, cc = SafeFnCall(Pets.CapsuleCount, data, numId) -- [THÊM MỚI]
					if okCc and tonumber(cc) then -- [THÊM MỚI]
						cnt = math.floor(tonumber(cc)) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if cnt <= 0 and type(capDef.field) == "string" then -- [THÊM MỚI]
					cnt = math.floor(tonumber(data[capDef.field]) or 0) -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if cnt <= 0 and numId == 1 then -- [THÊM MỚI]
					cnt = snap.CapSpins or 0 -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if cnt > 0 then -- [THÊM MỚI]
					table.insert(snap.AvailableCapsules, { Id = numId, Count = cnt, Name = tostring(capDef.title or capDef.name or ("Capsule #" .. tostring(numId))) }) -- [THÊM MỚI]
					if not snap.ActiveCapsuleId then -- [THÊM MỚI]
						snap.ActiveCapsuleId = numId -- [SỬA] truyền number chuẩn thay vì tostring
						snap.CapSpins = cnt -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end
		end
	end

	-- [THÊM MỚI] Tìm Pet Charm (% HP & ATK) mạnh nhất đang có trong kho để tự động đeo lên Pet đang kích hoạt (khớp PetSkinUI:L0398)
	local activeCharmKey = "" -- [THÊM MỚI]
	if Pets and #snap.EquippedPetUid > 0 and type(Pets.SkinKeys) == "table" and type(Pets.Eggs) == "function" then -- [THÊM MỚI]
		local curSkin = (type(Pets.SkinOn) == "function" and SafeFnResult(Pets.SkinOn, data, snap.EquippedPetUid)) or "" -- [SỬA]
		activeCharmKey = tostring(curSkin or "") -- [THÊM MỚI]
		local function getCharmScore(sk) -- [THÊM MỚI]
			if type(sk) ~= "string" or #sk == 0 then return 0, 0 end -- [THÊM MỚI]
			local boost = (type(Pets.SkinBoostOf) == "function" and tonumber(SafeFnResult(Pets.SkinBoostOf, sk))) or 0 -- [SỬA]
			local sDef = (type(Pets.Skins) == "table") and Pets.Skins[sk] or nil -- [THÊM MỚI]
			local rar = (type(sDef) == "table" and tonumber(sDef.r)) or 0 -- [THÊM MỚI]
			if boost <= 0 and rar > 0 and type(Pets.SkinBoostBy) == "table" then -- [THÊM MỚI]
				boost = tonumber(Pets.SkinBoostBy[rar]) or 0 -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return boost, rar -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local curBoost, curRar = getCharmScore(activeCharmKey) -- [THÊM MỚI]
		local bestKey, bestBoost, bestRar = nil, curBoost, curRar -- [THÊM MỚI]
		for _, sk in ipairs(Pets.SkinKeys) do -- [THÊM MỚI]
			if type(sk) == "string" and sk ~= activeCharmKey then -- [THÊM MỚI]
				local okOwn, ownCnt = SafeFnCall(Pets.Eggs, data, "psk_" .. sk) -- [THÊM MỚI]
				if okOwn and (tonumber(ownCnt) or 0) >= 1 then -- [THÊM MỚI]
					local bVal, rVal = getCharmScore(sk) -- [THÊM MỚI]
					if (bVal > bestBoost) or (bVal == bestBoost and rVal > bestRar) then -- [THÊM MỚI]
						bestKey, bestBoost, bestRar = sk, bVal, rVal -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if bestKey then -- [THÊM MỚI]
			snap.BestPetCharmUpgrade = { -- [THÊM MỚI]
				SkinKey = bestKey, -- [THÊM MỚI]
				PetId = snap.EquippedPetUid, -- [THÊM MỚI]
				BoostPct = math.floor(bestBoost * 100 + 0.5), -- [THÊM MỚI]
			} -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Tạo chữ ký đội hình hiện tại (4 tướng + trạng thái Awaken + Pet + Charm) phục vụ mở Cổng Power tức thì khi nâng cấp đội
	do -- [THÊM MỚI]
		local sigParts = {} -- [THÊM MỚI]
		for _, tk in ipairs(snap.CurrentTeam4) do -- [THÊM MỚI]
			local hObj = heroByKey[tk] -- [THÊM MỚI]
			table.insert(sigParts, tostring(tk) .. ":" .. ((hObj and hObj.Awakened) and "1" or "0")) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		table.insert(sigParts, "P=" .. tostring(snap.EquippedPetUid or "")) -- [THÊM MỚI]
		table.insert(sigParts, "C=" .. tostring(activeCharmKey)) -- [THÊM MỚI]
		snap.TeamSig = table.concat(sigParts, "|") -- [THÊM MỚI]
		ScriptStorage.Stats.CurrentTeamSig = snap.TeamSig -- [THÊM MỚI]
	end -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	RunBridgeSection("Crests", function() -- [THÊM MỚI]
	-- Quét Crests & crestPending (gộp KeepList.Crests + SummonAndRoll.KeepCrests)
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
	local keepCrestMap = BuildPriorityLookup(mergedKeepCrests) -- [SỬA]
	local crestDefs = (Crests and type(Crests.Defs) == "table") and Crests.Defs or {}

	-- [SỬA] Đọc chuẩn ID Crest (hỗ trợ cả Crests.Of(data, heroKey), chuỗi ID lẫn bảng {id/t/c}) & chấm điểm Bậc hiếm + Chỉ số thật theo vai trò tướng!
	local function resolveCurrentCrestRaw(heroKey)
		if Crests and type(Crests.Of) == "function" then
			local okOf, resOf = SafeFnCall(Crests.Of, data, heroKey)
			if okOf and resOf ~= nil and resOf ~= "" then
				return resOf
			end
		end
		return (type(data.crests) == "table") and data.crests[heroKey] or nil
	end

	local function isRoleMatchedMythicCrest(cid, cName, heroClass) -- [THÊM MỚI] kiểm tra tướng đã đeo đúng viên Mythic chuẩn vai trò chưa (xác thực từ 14 Crests.Defs)
		local idLow = string.lower(tostring(cid or "")) -- [THÊM MỚI]
		local nmLow = string.lower(tostring(cName or "")) -- [THÊM MỚI]
		local isDrums = (idLow == "crest_drums" or nmLow == "drums of liberation") -- [THÊM MỚI] +30% ATK, +25% SPD, +10% DODGE
		local isTwin = (idLow == "crest_twin" or nmLow == "twin dragon sovereign") -- [THÊM MỚI] +40% SP, +30% EN, +12% CRIT
		local isMoon = (idLow == "crest_moon" or nmLow == "moonlight miracle") -- [THÊM MỚI] +45% HP, +15% DEF, +5% LIFESTEAL
		if heroClass == "tank" then -- [THÊM MỚI]
			return isMoon -- [THÊM MỚI]
		elseif heroClass == "support" then -- [THÊM MỚI]
			return isTwin -- [THÊM MỚI]
		elseif heroClass == "healer" then -- [THÊM MỚI]
			return isTwin or isMoon -- [THÊM MỚI]
		else -- [THÊM MỚI] fighter / ranged (Carry DPS)
			return isDrums or isTwin -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local function getCrestInfo(rawCrest, heroClass)
		if rawCrest == nil or rawCrest == "" then
			return 0, "", 0, "" -- [SỬA] trả thêm cid để kiểm tra khớp vai trò chuẩn xác
		end
		local cid = "" -- [SỬA] ưu tiên trường khóa chữ khớp Crests.Defs (c / t / key / crest) trước trường số id để không chấm nhầm bậc 1!
		if type(rawCrest) == "table" then -- [THÊM MỚI]
			for _, candKey in ipairs({ rawCrest.c, rawCrest.t, rawCrest.key, rawCrest.crest, rawCrest.id }) do -- [THÊM MỚI]
				if candKey ~= nil and tostring(candKey) ~= "" then -- [THÊM MỚI]
					local sKey = tostring(candKey) -- [THÊM MỚI]
					if crestDefs[sKey] ~= nil then -- [THÊM MỚI]
						cid = sKey -- [THÊM MỚI]
						break -- [THÊM MỚI]
					elseif cid == "" then -- [THÊM MỚI]
						cid = sKey -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		else -- [THÊM MỚI]
			cid = tostring(rawCrest) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if cid == "" then
			return 0, "", 0, "" -- [SỬA]
		end
		local d = crestDefs[cid]
		local r = (type(d) == "table" and (tonumber(d.r) or tonumber(d.rarity)))
			or (type(rawCrest) == "table" and (tonumber(rawCrest.r) or tonumber(rawCrest.rarity)))
			or 1
		local cName = (type(d) == "table" and tostring(d.name or cid)) or cid
		local isFrontTankOrHealer = (heroClass == "tank" or heroClass == "healer")

		-- Tính điểm chỉ số chi tiết + độ hợp vai trò để khi 2 Crest CÙNG BẬC HIẾM luôn tự đổi sang viên hợp tướng hơn!
		local statScore = 0
		if r == 4 and isRoleMatchedMythicCrest(cid, cName, heroClass) then -- [SỬA] cộng điểm khớp vai trò để Mythic đúng hệ luôn đè Mythic lệch hệ
			statScore = statScore + 260000 -- [THÊM MỚI]
		elseif r >= 5 then -- [THÊM MỚI] phân ưu tiên nhẹ giữa 2 viên Secret theo công/thủ
			local isVoid = (cid == "crest_void" or string.lower(cName) == "void monarch") -- [THÊM MỚI]
			if (isFrontTankOrHealer and not isVoid) or ((not isFrontTankOrHealer) and isVoid) then -- [THÊM MỚI]
				statScore = statScore + 120000 -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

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
					-- Chuẩn hóa cả dạng hệ số thập phân (0.15 = 15%) lẫn phần trăm nguyên (15)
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
		return r, cName, totalScore, cid -- [SỬA]
	end

	-- Lưu ý cơ chế game: Khi tướng CHƯA có Crest, gọi RollCrest("roll", heroKey) game tự đeo luôn không tạo crestPending.
	-- Bảng crestPending ("KEEP OLD" vs "EQUIP NEW") CHỈ xuất hiện khi tướng ĐÃ đeo Crest cũ -> so tổng điểm (KeepList > Bậc hiếm > Chỉ số) để tự đổi sang cái xịn hơn!
	if data.crestPending ~= nil then
		local pHero, pCid = nil, nil
		if type(data.crestPending) == "table" then
			pHero = data.crestPending.k or data.crestPending.key or data.crestPending.hero -- [SỬA]
			pCid = data.crestPending.c or data.crestPending.t or data.crestPending.crest or data.crestPending.id or data.crestPending -- [SỬA] ưu tiên khóa chuỗi c/t khớp Crests.Defs
		elseif type(data.crestPending) == "string" then
			pHero, pCid = data.crestPending:match("^([^|]+)|(.+)$")
		end
		if pHero and pCid then
			local hClass = (heroByKey[pHero] and heroByKey[pHero].Class) or "fighter"
			local curRaw = resolveCurrentCrestRaw(pHero)
			local _, newName, newScore = getCrestInfo(pCid, hClass)
			local _, oldName, oldScore = getCrestInfo(curRaw, hClass)
			local shouldReplace = (newScore > oldScore) -- [SỬA] Crest mới bậc cao hơn HOẶC cùng bậc nhưng chỉ số ngon hơn (hoặc ưu tiên cao hơn trong KeepList) -> tự bấm replace!
			snap.CrestPending = {
				Action = shouldReplace and "replace" or "keep",
				HeroKey = pHero,
				NewName = newName,
				OldName = oldName,
			}
		end
	elseif #snap.CurrentTeam4 > 0 then -- [SỬA] bộ điều phối Crest 3 giai đoạn: (0) Lấp trống -> (1) Xoay vòng 1->2->3->4 lên Mythic đúng vai trò -> (2) Gom 1,000 Token xả săn Secret
		local crestPityNow = (Crests and type(Crests.PityOf) == "function" and tonumber(SafeFnResult(Crests.PityOf, data))) or tonumber(data.crestPity) or 0 -- [SỬA]
		local crestPityMax = (Crests and tonumber(Crests.Pity)) or 10000 -- [THÊM MỚI]
		local nearSecretPity = (crestPityNow >= (crestPityMax - 12)) -- [THÊM MỚI] sát mốc nổ Secret Crest 10,000 -> ưu tiên dồn thẳng cho tướng DPS chủ lực!
		local teamN = #snap.CurrentTeam4 -- [THÊM MỚI]
		local slotStates = {} -- [THÊM MỚI]
		local emptySlot = nil -- [THÊM MỚI]
		local allRoleMythicOrBetter = true -- [THÊM MỚI]
		local allSecret = true -- [THÊM MỚI]
		local minUnfinishedRarity = 4 -- [THÊM MỚI]
		for idx, tk in ipairs(snap.CurrentTeam4) do -- [THÊM MỚI]
			local hObj = heroByKey[tk] -- [THÊM MỚI]
			local hClass = (hObj and hObj.Class) or "fighter" -- [THÊM MỚI]
			local curR, curName, _, curCid = getCrestInfo(resolveCurrentCrestRaw(tk), hClass) -- [THÊM MỚI]
			-- [SỬA] Bỏ thông báo Webhook nổ Crest hiếm theo yêu cầu (giữ nguyên số Crest Tokens)
			-- if curR >= 5 and curName ~= "" then
			-- 	RegisterRareFingerprint("crest:" .. tostring(tk) .. ":" .. tostring(curName), "Crest", curName, curR >= 6 and "Divine" or "Secret")
			-- end
			local hasRoleMythic = (curR >= 5) or (curR == 4 and isRoleMatchedMythicCrest(curCid, curName, hClass)) or (keepCrestMap[string.lower(curName)] ~= nil) -- [THÊM MỚI]
			if curR <= 0 and not emptySlot then -- [THÊM MỚI]
				emptySlot = { SlotIdx = idx, HeroKey = tk, Name = (hObj and hObj.Name) or tk, CurR = 0 } -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if not hasRoleMythic then -- [THÊM MỚI]
				allRoleMythicOrBetter = false -- [THÊM MỚI]
				if curR < minUnfinishedRarity then -- [THÊM MỚI]
					minUnfinishedRarity = curR -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if curR < 5 then -- [THÊM MỚI]
				allSecret = false -- [THÊM MỚI]
			end -- [THÊM MỚI]
			slotStates[idx] = { -- [THÊM MỚI]
				SlotIdx = idx, -- [THÊM MỚI]
				HeroKey = tk, -- [THÊM MỚI]
				Name = (hObj and hObj.Name) or tk, -- [THÊM MỚI]
				Class = hClass, -- [THÊM MỚI]
				Score = (hObj and hObj.Score) or 0, -- [THÊM MỚI]
				CurR = curR, -- [THÊM MỚI]
				HasRoleMythic = hasRoleMythic, -- [THÊM MỚI]
			} -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- Đồng bộ crestSkip động: ở giai đoạn leo nấc chỉ skip bậc thấp hơn hẳn tướng yếu nhất; sang giai đoạn săn Secret mới skip toàn bộ 1..3
		snap.DesiredCrestSkipMax = allRoleMythicOrBetter and 3 or math.clamp(minUnfinishedRarity - 1, 0, 3) -- [THÊM MỚI]

		if allSecret or snap.CrestTokens <= 0 then -- [THÊM MỚI]
			ScriptStorage.Stats.CrestBatchActive = false -- [THÊM MỚI]
		elseif nearSecretPity then -- [THÊM MỚI] sát mốc bảo hiểm 10,000 -> dồn thẳng cho Carry DPS mạnh nhất chưa có Secret
			local bestDps = nil -- [THÊM MỚI]
			for _, st in ipairs(slotStates) do -- [THÊM MỚI]
				if st.CurR < 5 then -- [THÊM MỚI]
					local isDps = (st.Class == "ranged" or st.Class == "fighter") and 1 or 0 -- [THÊM MỚI]
					local bDps = (bestDps and (bestDps.Class == "ranged" or bestDps.Class == "fighter")) and 1 or 0 -- [THÊM MỚI]
					if (not bestDps) or (isDps > bDps) or (isDps == bDps and st.Score > bestDps.Score) then -- [THÊM MỚI]
						bestDps = st -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if bestDps then -- [THÊM MỚI]
				snap.CrestRollTarget = { HeroKey = bestDps.HeroKey, Name = bestDps.Name, Phase = "PityCarry", CurR = bestDps.CurR, SlotIdx = bestDps.SlotIdx, TeamCount = teamN, RollsToPity = math.max(1, crestPityMax - crestPityNow) } -- [SỬA] lưu đúng số lượt còn thiếu tới mốc 10,000 để không đốt dư Token
			end -- [THÊM MỚI]
		elseif emptySlot then -- [THÊM MỚI] Giai đoạn 0: có tướng chính chưa đeo Crest -> quay 1 phát gắn ngay lần lượt 1 -> 2 -> 3 -> 4
			ScriptStorage.Stats.CrestBatchActive = false -- [THÊM MỚI]
			snap.CrestRollTarget = { HeroKey = emptySlot.HeroKey, Name = emptySlot.Name, Phase = "FillEmpty", CurR = 0, SlotIdx = emptySlot.SlotIdx, TeamCount = teamN } -- [THÊM MỚI]
		elseif not allRoleMythicOrBetter then -- [THÊM MỚI] Giai đoạn 1: xoay vòng 1 -> 2 -> 3 -> 4 nâng từng nấc, TỰ SKIP con đã có Mythic đúng vai trò!
			ScriptStorage.Stats.CrestBatchActive = false -- [THÊM MỚI]
			local startIdx = math.clamp(tonumber(ScriptStorage.Stats.CrestRoundRobinIdx) or 1, 1, teamN) -- [THÊM MỚI]
			for offset = 0, teamN - 1 do -- [THÊM MỚI]
				local sIdx = ((startIdx - 1 + offset) % teamN) + 1 -- [THÊM MỚI]
				local st = slotStates[sIdx] -- [THÊM MỚI]
				if st and not st.HasRoleMythic then -- [THÊM MỚI] con nào đã có Mythic đúng vai trò -> bỏ qua ngay sang con kế tiếp!
					snap.CrestRollTarget = { HeroKey = st.HeroKey, Name = st.Name, Phase = "StepUp", CurR = st.CurR, SlotIdx = sIdx, TeamCount = teamN } -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		else -- [THÊM MỚI] Giai đoạn 2: cả 4 tướng đã có Mythic đúng vai trò -> tích đủ >= 1,000 Token mới mở chế độ xả săn Secret Crest!
			local batchNeed = math.max(100, tonumber(Config.SummonAndRoll.CrestSecretBatchThreshold) or 1000) -- [THÊM MỚI]
			if snap.CrestTokens >= batchNeed then -- [THÊM MỚI]
				ScriptStorage.Stats.CrestBatchActive = true -- [THÊM MỚI]
			elseif snap.CrestTokens <= 20 then -- [THÊM MỚI] xả cạn về ngưỡng đệm 20 Token thì đóng phiên, gom lại mẻ 1,000 mới
				ScriptStorage.Stats.CrestBatchActive = false -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if ScriptStorage.Stats.CrestBatchActive and snap.CrestTokens > 20 then -- [THÊM MỚI] ưu tiên săn Secret cho Carry DPS mạnh nhất -> Support -> Healer -> Tank
				local secretOrder = {} -- [THÊM MỚI]
				for _, st in ipairs(slotStates) do -- [THÊM MỚI]
					if st.CurR < 5 then table.insert(secretOrder, st) end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				local ROLE_SECRET_PRIO = { ranged = 4, fighter = 4, support = 3, healer = 2, tank = 1 } -- [THÊM MỚI]
				table.sort(secretOrder, function(a, b) -- [THÊM MỚI]
					local pa, pb = ROLE_SECRET_PRIO[a.Class] or 3, ROLE_SECRET_PRIO[b.Class] or 3 -- [THÊM MỚI]
					if pa ~= pb then return pa > pb end -- [THÊM MỚI]
					return a.Score > b.Score -- [THÊM MỚI]
				end) -- [THÊM MỚI]
				local topTarget = secretOrder[1] -- [THÊM MỚI]
				if topTarget then -- [THÊM MỚI]
					snap.CrestRollTarget = { HeroKey = topTarget.HeroKey, Name = topTarget.Name, Phase = "SecretBatch", CurR = topTarget.CurR, SlotIdx = topTarget.SlotIdx, TeamCount = teamN } -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
	end) -- [THÊM MỚI]

	RunBridgeSection("Kitchen", function() -- [THÊM MỚI]
	-- Quét Kitchen / Ramen (món đang ăn, món trong túi & món đủ nguyên liệu nấu)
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
	end) -- [THÊM MỚI]

	local ownedGearList = {} -- [SỬA] đưa ra ngoài phạm vi chung để Raid kiểm tra Secret Gear đã sở hữu
	RunBridgeSection("GearAndBlacksmith", function() -- [THÊM MỚI]
	-- Quét Gear, trang bị đang đeo trên đội hình chính, đồ cần khóa/nâng/Limit Break/Reforge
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

	local keepGearMap = BuildPriorityLookup(type(Config.KeepList) == "table" and Config.KeepList.Gear or nil) -- [THÊM MỚI]
	local gearById = {}
	local gearByType = {}
	if type(data.gear) == "table" then
		for gearId, g in pairs(data.gear) do
			if type(g) == "table" and g.t then
				local gIdStr = tostring(gearId)
				local gType = tostring(g.t)
				local gDef = (Equip and type(Equip.Def) == "function") and SafeFnResult(Equip.Def, gType) or nil -- [SỬA]
				local gName = (type(gDef) == "table" and gDef.name) or gType
				local rIdx = tonumber(g.r) or 1
				local gearRarities = (Meta and type(Meta.GearRarities) == "table" and Meta.GearRarities)
					or (Equip and type(Equip.GearRarities) == "table" and Equip.GearRarities)
					or nil -- [SỬA] đọc đúng bảng 8 bậc từ Shared.Meta.GearRarities
				local rInfo = gearRarities and gearRarities[rIdx] or nil -- [SỬA]
				local rName = (type(rInfo) == "table" and tostring(rInfo.name))
					or (rIdx >= 8 and "Divine" or rIdx == 7 and "Secret" or rIdx == 6 and "Limited" or rIdx == 5 and "Mythic" or rIdx == 4 and "Legendary" or rIdx == 3 and "Epic" or rIdx == 2 and "Rare" or "Common") -- [SỬA] chuẩn 8 bậc Gear (5=Mythic, 6=Limited, 7=Secret, 8=Divine)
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
				local metaG = META_DB.Gear[gName]
				local score = (rIdx * 1000000) -- [SỬA] bỏ cộng +150,000 của KeepList.Gear để KeepList chỉ khóa đồ trong kho, không ép đeo đồ yếu
					+ ((metaG and metaG.Weight or 0) * 100)
					+ (upLv * 20000)
					+ (GradeTierScore(gradeId) * 15000)
				local wearer = wearerByGear[gIdStr]
				local gearImgCandidates = {
					type(gDef) == "table" and (gDef.img or gDef.icon or gDef.art) or nil,
					gType,
				}
				local gearSpriteInfo = ResolveSpriteDescriptor(Assets, gearImgCandidates) -- [THÊM MỚI] ảnh thật của trang bị (VD Wisteria Ward)
				local gRec = {
					Id = gIdStr,
					TypeKey = gType,
					Name = gName,
					Rarity = rName,
					RarityIdx = rIdx,
					UpgradeLevel = upLv,
					Grade = gradeId,
					Locked = locked,
					KeepByUser = keepGearByUser, -- [THÊM MỚI]
					IconKey = gearImgCandidates[1] or gType, -- [THÊM MỚI]
					SpriteInfo = gearSpriteInfo, -- [THÊM MỚI]
					Wearer = wearer and wearer.HeroKey or nil,
					WearerSlot = wearer and wearer.Slot or nil,
					InMainTeam = (wearer ~= nil and inTeamSet[wearer.HeroKey] ~= nil), -- [THÊM MỚI] đánh dấu đúng 8 món đang mặc trên 4 tướng đội chính
					Score = score,
				}
				table.insert(ownedGearList, gRec)
				gearById[gIdStr] = gRec
				gearByType[gType] = gearByType[gType] or {}
				table.insert(gearByType[gType], gRec)

				local isSpecial = keepGearByUser or (rIdx >= 6) or (gradeId == "X") or (type(gDef) == "table" and (gDef.limited or gDef.secret or gDef.divine)) -- [SỬA] chỉ tự khóa từ bậc Limited(6)/Secret(7)/Divine(8), Tier X và KeepList.Gear
				if isSpecial and not locked then
					table.insert(snap.GearToLock, gIdStr)
				end
				local rareGearTag = ((type(gDef) == "table" and gDef.limited) and not RARE_RARITIES[rName]) and "Limited" or rName -- [THÊM MỚI]
				RegisterRareFingerprint("gear:" .. gIdStr, "Gear", gName, rareGearTag) -- [SỬA]
			end
		end
	end
	table.sort(ownedGearList, function(a, b)
		return a.Score > b.Score
	end)
	ScriptStorage.OwnedGear = ownedGearList

	-- Tính toán tối ưu hóa gắn trang bị (2 ô / tướng trong đội hình chính, không trùng loại trang bị trên 1 tướng)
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
		local plannedSlots = { [1] = slots[1], [2] = slots[2] } -- [THÊM MỚI] cập nhật tạm ô 1 sau khi chọn để ô 2 không xếp trùng cùng TypeKey
		local otherType = {}
		for sIdx = 1, 2 do
			local curId = plannedSlots[sIdx] -- [SỬA]
			local curG = curId and gearById[curId] or nil
			local otherId = plannedSlots[sIdx == 1 and 2 or 1] -- [SỬA]
			local otherG = otherId and gearById[otherId] or nil
			otherType[sIdx] = otherG and otherG.TypeKey or nil

			local bestCand = nil
			for _, cand in ipairs(ownedGearList) do
				local usedByTeam = reservedGear[cand.Id]
				if (usedByTeam == nil) and (cand.Wearer == nil) and (cand.TypeKey ~= otherType[sIdx]) then -- [SỬA] chỉ mặc đồ đã nằm trong Balo (Wearer == nil) để tránh khóa chéo với BenchGearToUnequip
					if (not curG) or (cand.Score > curG.Score + 5000) then -- [SỬA] hạ ngưỡng 50000 -> 5000 để tự thay ngay cả đồ cùng bậc Rarity nhưng Tier chữ (D->S/X) hoặc cấp + cao hơn!
						bestCand = cand
						break
					end
				end
			end
			if bestCand then
				reservedGear[bestCand.Id] = tk
				if curG then
					reservedGear[curG.Id] = nil
				end
				plannedSlots[sIdx] = bestCand.Id -- [THÊM MỚI] ghi nhận ngay để ô kế tiếp tránh trùng loại TypeKey
				table.insert(snap.GearEquipOps, {
					HeroKey = tk,
					Slot = sIdx,
					GearId = bestCand.Id,
					Name = bestCand.Name,
				})
				if #snap.GearEquipOps >= 8 then -- [SỬA] nâng từ 2 lên đủ 8 ô/nhịp để mặc kín trang bị cho cả 4 tướng ngay trong 1 lượt
					break
				end
			end
		end
		if #snap.GearEquipOps >= 8 then -- [SỬA]
			break
		end
	end

	-- Chọn 1 trang bị đang đeo trên đội hình chính để nâng cấp (+1..MaxSafeUpgradeLevel) hoặc Limit Break
	local maxSafeLv = Config.Blacksmith.MaxSafeUpgradeLevel or 5
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		for sIdx = 1, 2 do
			local gId = slots[sIdx]
			local g = gId and gearById[gId] or nil
			if g then
				if (not snap.GearUpgradeId) and g.RarityIdx <= 4 and g.UpgradeLevel < maxSafeLv then -- [SỬA] chỉ nâng cấp đồ từ Legendary trở xuống (Common..Legendary), giữ nguyên Mythic+ ở +0 để Trade/Bán
					local rawPiece = type(data.gear) == "table" and data.gear[g.Id] or nil
					local upCost = 1000
					local upCostFn = (Meta and type(Meta.UpgradeCost) == "function" and Meta.UpgradeCost) or (Equip and type(Equip.UpgradeCost) == "function" and Equip.UpgradeCost) or nil -- [SỬA] hàm thật nằm ở Meta.UpgradeCost
					if upCostFn and rawPiece then -- [SỬA]
						local okUc, uc = SafeFnCall(upCostFn, rawPiece) -- [SỬA]
						if okUc and tonumber(uc) then
							upCost = math.floor(tonumber(uc))
						end
					end
					local minReserve = snap.InFoundationWork and 0 or math.max(0, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0) -- [SỬA] trong giai đoạn Nền Móng cho phép trích Gems lẻ nâng Gear lên +5
					if (snap.Gems - minReserve) >= upCost then
						snap.GearUpgradeId = g.Id
						snap.GearUpgradeName = g.Name
					end
				end
				local maxUpLv = (Meta and tonumber(Meta.GearMaxLevel)) or 5 -- [THÊM MỚI] phải đạt +5 mới mở Limit Break
				local maxBrkLv = (Meta and tonumber(Meta.GearBreakMax)) or 10 -- [THÊM MỚI] trần tối đa +10
				if (not snap.GearLimitBreak) and g.RarityIdx <= 4 and g.UpgradeLevel >= maxUpLv and g.UpgradeLevel < maxBrkLv and gearByType[g.TypeKey] and #gearByType[g.TypeKey] >= 2 then -- [SỬA] xác thực Diagnostic #2: cho phép Limit Break +5->+10 (0 Gems, 1 phôi) với Common..Legendary (r<=4); tuyệt đối giữ nguyên Mythic+ (r>=5) để Trade
					local dupCandidates = {} -- [THÊM MỚI] ưu tiên lấy bản trùng yếu nhất (cấp thấp nhất, điểm thấp nhất) làm phôi trước
					for _, dup in ipairs(gearByType[g.TypeKey]) do
						if dup.Id ~= g.Id and not dup.Locked and not dup.Wearer and not dup.KeepByUser and dup.RarityIdx <= 4 then -- [SỬA]
							table.insert(dupCandidates, dup) -- [THÊM MỚI]
						end
					end
					if #dupCandidates > 0 then -- [THÊM MỚI]
						table.sort(dupCandidates, function(a, b) -- [THÊM MỚI]
							if a.UpgradeLevel ~= b.UpgradeLevel then return a.UpgradeLevel < b.UpgradeLevel end -- [THÊM MỚI]
							return a.Score < b.Score -- [THÊM MỚI]
						end) -- [THÊM MỚI]
						snap.GearLimitBreak = { Id = g.Id, Fodders = { dupCandidates[1].Id }, Name = g.Name } -- [SỬA]
					end
				end
			end
		end
	end

	-- [SỬA] Quy trình quản lý Trang bị tăng tiến & Rã từng món thông minh theo thực lực đội hình:
	--   1. Đầu game chưa mặc đủ 8 ô cho 4 tướng chính: giữ lại 100% mọi món rớt ra (kể cả Common D), tắt toàn bộ ô tick Auto-Salvage ("SABCD") để lấp kín 8 ô.
	--   2. Khi có đồ mạnh hơn: thay thế dần lên đội chính; đồ cũ rớt xuống Balo chỉ gọi Gear("salvage", id) bán TỪNG MÓN khi cả 4 tướng đã kín 8 ô VÀ món đó thua rõ rệt (thấp bậc hiếm hơn toàn đội, hoặc cùng bậc thấp nhất nhưng thua từ >= 2 hạng chữ trở lên, VD cả đội đã lên Common B thì mới bán dần Common D).
	--   3. Ô tick Auto-Salvage của game (autokeep) chỉ được bật tự động khi chênh lệch >= 2 mức (VD: đang mặc Common B mới bỏ giữ Common D -> "SABC"; phải lên đủ 8 món Legendary r>=4 mới tick full D-S của Common -> ""; lên đủ 8 món Mythic+ r>=5 mới tick full D-S của Epic -> ""; Mythic+ luôn giữ "SABCD").
	local mainTeamEquippedTypes = {}
	local filledTeamGearSlots = 0
	local minMainTeamGearScore = math.huge
	local minMainTeamRarity = math.huge -- [THÊM MỚI] bậc hiếm thấp nhất trong 8 ô trang bị đội chính
	local minMainTeamGradeAtFloor = math.huge -- [THÊM MỚI] hạng chữ thấp nhất ở bậc hiếm sàn của đội chính
	local minMainTeamGradeAll = math.huge -- [THÊM MỚI] hạng chữ thấp nhất tính trên toàn bộ 8 ô đội chính
	for _, tk in ipairs(snap.CurrentTeam4) do
		local slots = heroSlots[tk] or {}
		for sIdx = 1, 2 do
			local g = slots[sIdx] and gearById[slots[sIdx]] or nil
			if g then
				filledTeamGearSlots = filledTeamGearSlots + 1
				if g.Score < minMainTeamGearScore then
					minMainTeamGearScore = g.Score
				end
				local gGradeScore = math.max(1, GradeTierScore(g.Grade)) -- [THÊM MỚI] D=1, C=2, B=3, A=4, S=5, S+=6, X=7
				if gGradeScore < minMainTeamGradeAll then -- [THÊM MỚI]
					minMainTeamGradeAll = gGradeScore -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if g.RarityIdx < minMainTeamRarity then -- [THÊM MỚI]
					minMainTeamRarity = g.RarityIdx -- [THÊM MỚI]
					minMainTeamGradeAtFloor = gGradeScore -- [THÊM MỚI]
				elseif g.RarityIdx == minMainTeamRarity and gGradeScore < minMainTeamGradeAtFloor then -- [THÊM MỚI]
					minMainTeamGradeAtFloor = gGradeScore -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if Config.Blacksmith.AutoLimitBreakWithDupes and g.RarityIdx <= 4 and g.UpgradeLevel < ((Meta and tonumber(Meta.GearBreakMax)) or 10) then
					mainTeamEquippedTypes[g.TypeKey] = true
				end
			end
		end
	end
	local teamHasFull4Heroes = (#snap.CurrentTeam4 >= 4) -- [THÊM MỚI] chỉ coi là đủ biên chế 8 ô khi đã có đủ 4 tướng ra sân
	local teamGearFull = teamHasFull4Heroes and (filledTeamGearSlots >= 8) -- [SỬA] bảo vệ tân thủ chưa đủ 4 tướng/8 món không bị rã mất đồ dự phòng
	if not teamGearFull then -- [THÊM MỚI]
		minMainTeamRarity = 0 -- [THÊM MỚI]
		minMainTeamGradeAtFloor = 0 -- [THÊM MỚI]
		minMainTeamGradeAll = 0 -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Tính bảng chuỗi giữ đồ chuẩn cách 2 bậc cho Gear("autokeep", tbl)
	local function keepTiersWithTwoStepGap(floorGradeScore) -- [THÊM MỚI] chỉ bỏ tick các hạng chữ thấp hơn sàn ít nhất 2 nấc (VD sàn B=3 -> bỏ D=1 -> giữ "SABC")
		local cutoff = (tonumber(floorGradeScore) or 0) - 2 -- [THÊM MỚI]
		if cutoff <= 0 then -- [THÊM MỚI]
			return "SABCD" -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local out = {} -- [THÊM MỚI]
		local TIER_SCORES = { { "S", 5 }, { "A", 4 }, { "B", 3 }, { "C", 2 }, { "D", 1 } } -- [THÊM MỚI]
		for _, pair in ipairs(TIER_SCORES) do -- [THÊM MỚI]
			if pair[2] > cutoff then -- [THÊM MỚI]
				table.insert(out, pair[1]) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		return (#out > 0) and table.concat(out, "") or "S" -- [THÊM MỚI] chưa cách đủ 2 dòng bậc hiếm thì luôn giữ ít nhất hạng S
	end -- [THÊM MỚI]

	local desiredKeep = { common = "SABCD", epic = "SABCD", legendary = "SABCD", mythic = "SABCD" } -- [THÊM MỚI] mặc định mới chơi giữ 100% mọi đồ
	if teamGearFull then -- [THÊM MỚI]
		-- Hàng Common (Row 1): chỉ tick full "" khi cả 8 ô đã lên từ Legendary (r>=4) trở lên; khi ở Epic (r==3) giữ "SA"; khi còn mặc Common/Rare chỉ bỏ hạng chữ cách >= 2 mức
		if minMainTeamRarity >= 4 then -- [THÊM MỚI]
			desiredKeep.common = "" -- [THÊM MỚI] đủ 8 món Legendary+ -> cho phép tick full D-S của Common
		elseif minMainTeamRarity == 3 then -- [THÊM MỚI]
			desiredKeep.common = "SA" -- [THÊM MỚI] đang mặc Epic -> chỉ bỏ Common B/C/D, giữ S/A
		else -- [THÊM MỚI]
			desiredKeep.common = keepTiersWithTwoStepGap(minMainTeamGradeAtFloor) -- [THÊM MỚI] VD cả 8 ô Common B -> "SABC" (chỉ bỏ D)
		end -- [THÊM MỚI]
		-- Hàng Epic (Row 2): chỉ tick full "" khi cả 8 ô đã lên từ Mythic+ (r>=5) trở lên (cách 2 bậc Epic -> Legendary -> Mythic)
		if minMainTeamRarity >= 5 then -- [THÊM MỚI]
			desiredKeep.epic = "" -- [THÊM MỚI]
		elseif minMainTeamRarity == 4 then -- [THÊM MỚI]
			desiredKeep.epic = "SA" -- [THÊM MỚI]
		elseif minMainTeamRarity == 3 then -- [THÊM MỚI]
			desiredKeep.epic = keepTiersWithTwoStepGap(minMainTeamGradeAtFloor) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		-- Hàng Legendary (Row 3): chỉ tick full "" khi cả 8 ô đã lên Secret/Divine (r>=7); ở Mythic/Limited giữ "SA"; ở Legendary xét cách 2 hạng chữ
		if minMainTeamRarity >= 7 then -- [THÊM MỚI]
			desiredKeep.legendary = "" -- [THÊM MỚI]
		elseif minMainTeamRarity >= 5 then -- [THÊM MỚI]
			desiredKeep.legendary = "SA" -- [THÊM MỚI]
		elseif minMainTeamRarity == 4 then -- [THÊM MỚI]
			desiredKeep.legendary = keepTiersWithTwoStepGap(minMainTeamGradeAtFloor) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		-- Hàng Mythic (Row 4): luôn giữ nguyên "SABCD" mọi hạng chữ để mặc, tẩy chỉ số hoặc Trade/Exchange!
		desiredKeep.mythic = "SABCD" -- [THÊM MỚI]
	end -- [THÊM MỚI]
	snap.DesiredAutoKeep = desiredKeep -- [THÊM MỚI]
	local curAk = type(data.autoKeep) == "table" and data.autoKeep or nil -- [THÊM MỚI]
	local akMatches = false -- [THÊM MỚI]
	if curAk == nil then -- [THÊM MỚI] autoKeep == nil trên Server tương đương chưa tick ô nào ("SABCD" cả 4 hàng)
		akMatches = (desiredKeep.common == "SABCD" and desiredKeep.epic == "SABCD" and desiredKeep.legendary == "SABCD" and desiredKeep.mythic == "SABCD") -- [THÊM MỚI]
	else -- [THÊM MỚI]
		local function akVal(k) return (curAk[k] == nil) and "SABCD" or tostring(curAk[k]) end -- [THÊM MỚI] Server lược khóa giữ đủ "SABCD" thành nil (xác minh V8 L31)
		akMatches = (akVal("common") == desiredKeep.common) -- [SỬA]
			and (akVal("epic") == desiredKeep.epic) -- [SỬA]
			and (akVal("legendary") == desiredKeep.legendary) -- [SỬA]
			and (akVal("mythic") == desiredKeep.mythic) -- [SỬA]
	end -- [THÊM MỚI]
	snap.AutoKeepConfigured = akMatches -- [SỬA] nếu khác với DesiredAutoKeep (kể cả acc cũ lỡ bị tick common="") thì tự đồng bộ sửa lại ngay!

	local realGearBagCap = 350 + (snap.RawPassOwn.bag and ((Meta and tonumber(Meta.BagBonus)) or 250) or 0) -- [THÊM MỚI] sức chứa túi Gear thật trên Server (350 hoặc 600 + CrownPerks)
	if Meta and type(Meta.BagCap) == "function" then -- [THÊM MỚI] dùng trực tiếp Shared.Meta.BagCap(data) khi tắt tạm BypassPassHook (khớp Update 4 Screens.Menus.Gear:L0139)
		BypassPassHook = true -- [THÊM MỚI]
		local okGCap, srvGearCap = SafeFnCall(Meta.BagCap, data) -- [THÊM MỚI]
		BypassPassHook = false -- [THÊM MỚI]
		if okGCap and tonumber(srvGearCap) and tonumber(srvGearCap) >= 100 then -- [THÊM MỚI]
			realGearBagCap = math.floor(tonumber(srvGearCap)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local bagNearlyFull = (#ownedGearList >= (realGearBagCap - 12)) -- [THÊM MỚI]
	local eighthBestScore = (ownedGearList[8] and ownedGearList[8].Score) or 0 -- [THÊM MỚI] ngưỡng bảo vệ top 8 món mạnh nhất khi chưa đủ 4 tướng

	local pendingEquipIds = {}
	for _, op in ipairs(snap.GearEquipOps) do
		pendingEquipIds[op.GearId] = true
	end

	snap.BenchGearToUnequip = {}
	snap.BagGearToSalvage = {}
	for idxG = #ownedGearList, 1, -1 do -- [SỬA] duyệt từ món yếu nhất lên trước để bán dần đồ thấp nhất từng món một
		local g = ownedGearList[idxG] -- [THÊM MỚI]
		if g.Wearer and g.WearerSlot then -- đang mặc trên người tướng
			if inTeamSet[g.Wearer] == nil and not pendingEquipIds[g.Id] then -- tướng dự bị -> tháo về Balo trước để nhịp sau xét mặc/Limit Break/Bán
				table.insert(snap.BenchGearToUnequip, { HeroKey = g.Wearer, Slot = g.WearerSlot, GearId = g.Id })
			end
		else -- đã nằm trong Balo (Wearer == nil) -> chỉ gọi lệnh bán từng món Gear("salvage", id) cho đồ r<=4 khi đã thua rõ rệt so với 8 món đang mặc!
			local gGradeScore = math.max(1, GradeTierScore(g.Grade)) -- [THÊM MỚI]
			local clearlyWeakerThanTeam = teamGearFull and ( -- [THÊM MỚI]
				(g.RarityIdx < minMainTeamRarity) -- [THÊM MỚI] thấp bậc hiếm hơn toàn bộ 8 món đội chính
				or (g.RarityIdx == minMainTeamRarity and gGradeScore <= (minMainTeamGradeAtFloor - 2)) -- [THÊM MỚI] cùng bậc hiếm sàn nhưng thua >= 2 hạng chữ (VD đội mặc Common B -> bán Common D)
				or (g.UpgradeLevel > 0 and g.Score < (minMainTeamGearScore - 15000)) -- [THÊM MỚI] đồ cũ đã nâng cấp bị cả 8 món mới vượt xa -> rã thu hồi Gems + Ore
				or (bagNearlyFull and g.Score < minMainTeamGearScore) -- [THÊM MỚI] túi sắp chạm trần 350 -> dọn dần món yếu hơn đội chính
			) -- [THÊM MỚI]
			local emergencyBagFull = (not teamGearFull) and bagNearlyFull and (idxG > 12) and (g.Score < eighthBestScore) -- [THÊM MỚI]
			if (not pendingEquipIds[g.Id])
				and (not g.Locked)
				and (not g.KeepByUser)
				and (g.RarityIdx <= 4)
				and (clearlyWeakerThanTeam or emergencyBagFull) -- [SỬA] tuyệt đối không bán sạch đồ thấp đầu game khi chưa có đồ cao hơn thay thế!
				and (not mainTeamEquippedTypes[g.TypeKey])
			then
				table.insert(snap.BagGearToSalvage, g.Id)
			end
		end
	end

	-- [THÊM MỚI] Rèn phụ kiện từ Map Fragments khi 4 tướng chính chưa đeo kín 8 ô (khớp Client.BlacksmithUI:658, 709)
	if filledTeamGearSlots < (math.min(4, #snap.CurrentTeam4) * 2)
		and Equip and type(Equip.Order) == "table" and type(Equip.Maps) == "table"
		and Meta and type(Meta.CraftCostOf) == "function" and type(Meta.Frags) == "function" and type(Meta.MapReached) == "function"
	then -- [THÊM MỚI]
		for idx = #Equip.Order, 1, -1 do -- [THÊM MỚI]
			local pKey = Equip.Order[idx] -- [THÊM MỚI]
			local okCost, cost = SafeFnCall(Meta.CraftCostOf, pKey) -- [THÊM MỚI]
			if okCost and type(cost) == "table" and cost.map and tonumber(cost.frags) and tonumber(cost.frags) > 0 then -- [THÊM MỚI]
				local mapObj = Equip.Maps[cost.map] -- [THÊM MỚI]
				if not (type(mapObj) == "table" and mapObj.boss) then -- [THÊM MỚI]
					local okReach, reached = SafeFnCall(Meta.MapReached, data, cost.map) -- [THÊM MỚI]
					local okFr, haveFrags = SafeFnCall(Meta.Frags, data, cost.map) -- [THÊM MỚI]
					local oreNeed = tonumber(cost.ore) or 0 -- [THÊM MỚI]
					if okReach and reached == true and okFr and (tonumber(haveFrags) or 0) >= tonumber(cost.frags) and snap.Ore >= oreNeed then -- [THÊM MỚI]
						snap.CraftableGearPieceKey = pKey -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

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
	end -- [SỬA] đã đồng bộ snap.AutoKeepConfigured động theo DesiredAutoKeep ở khối trên
	end) -- [THÊM MỚI]

	RunBridgeSection("ModesAndStory", function() -- [THÊM MỚI]
	-- Quét World Boss, Tailed Beast Rush, Elemental Rush, Story 1..65 & Tavern Quest Board
	if WorldBoss then
		local okUp, isUp = SafeFnCall(WorldBoss.Up, now)
		snap.WorldBossUp = (okUp and isUp == true)
		local okEp, ep = SafeFnCall(WorldBoss.Epoch, now)
		snap.WorldBossEpoch = (okEp and tonumber(ep)) or 0
	end

	if BossRush then
		local okRl, rl = SafeFnCall(BossRush.RestLeft, data.rushClearAt, now) -- [SỬA] truyền timestamp data.rushClearAt khớp Screens.BossRushUI:L0695 & Shared.BossRush:L0436
		snap.RushRestLeft = (okRl and tonumber(rl)) or 0
	end

	local elemKeysCount = (Pets and type(Pets.Eggs) == "function" and tonumber(SafeFnResult(Pets.Eggs, data, "ekey"))) or snap.ElemKeys -- [SỬA] đọc đúng kho Elemental Key qua Pets.Eggs(data, "ekey")
	snap.ElemKeys = math.floor(tonumber(elemKeysCount) or 0) -- [THÊM MỚI]
	local elemMinPower = math.max(350000, (ElemRush and tonumber(ElemRush.Rec)) or 350000) -- [SỬA] thống nhất 1 ngưỡng Power duy nhất giữa DataBridge và RunKaitunTick
	if ElemRush and type(ElemRush.Bosses) == "table" and snap.Power >= elemMinPower then -- [SỬA]
		local elemList = (type(ElemRush.List) == "table" and ElemRush.List) or { "er_puck", "er_ifrit", "er_adam", "er_guanyin", "er_statue" } -- [THÊM MỚI]
		for _, bossKey in ipairs(elemList) do -- [SỬA] duyệt theo thứ tự chuẩn ElemRush.List
			local bDef = ElemRush.Bosses[bossKey] -- [THÊM MỚI]
			if type(bDef) == "table" then
				local winsLeft = 0
				if type(ElemRush.WinsLeft) == "function" then
					local okWl, wl = SafeFnCall(ElemRush.WinsLeft, data, bossKey, data.day) -- [SỬA] truyền đủ tham số data.day theo Client.ElemRushUI:669
					winsLeft = (okWl and tonumber(wl)) or 0
				end
				if winsLeft > 0 or snap.ElemKeys > 0 then -- [SỬA] tự kiểm tra đội đơn hệ; nếu chưa gán hoặc chưa đủ 4 tướng khắc hệ thì tự gom 4 tướng mạnh nhất hệ bDef.weak lưu vào ô phụ!
					local curErTeam = (type(ElemRush.TeamOf) == "function" and SafeFnResult(ElemRush.TeamOf, data, bossKey)) or nil -- [SỬA]
					local okTk, tkRes = false, false -- [THÊM MỚI]
					if type(ElemRush.TeamOk) == "function" and Elements then -- [THÊM MỚI]
						okTk, tkRes = SafeFnCall(ElemRush.TeamOk, data, bossKey, Elements, curErTeam) -- [THÊM MỚI] truyền đủ 4 tham số chuẩn Client.ElemRushUI:653
					end -- [THÊM MỚI]
					local monoTeamValid = (okTk and tkRes == true and type(curErTeam) == "table" and #curErTeam >= 4) -- [THÊM MỚI]
					local autoMonoTeam, autoSlot = nil, nil -- [THÊM MỚI]
					if Elements and type(Elements.Of) == "function" then -- [THÊM MỚI]
						local weakElem = tostring(bDef.weak or "") -- [THÊM MỚI]
						local pickedMonoObjs = {} -- [THÊM MỚI]
						for _, h in ipairs(ownedHeroesList) do -- [THÊM MỚI] ownedHeroesList đã sắp giảm dần theo Score
							if not h.Away then -- [THÊM MỚI]
								local okEl, hElem = SafeFnCall(Elements.Of, h.Key) -- [THÊM MỚI]
								if okEl and tostring(hElem) == weakElem then -- [THÊM MỚI]
									table.insert(pickedMonoObjs, h) -- [THÊM MỚI]
									if #pickedMonoObjs >= 4 then -- [THÊM MỚI]
										break -- [THÊM MỚI]
									end -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if #pickedMonoObjs == 4 then -- [THÊM MỚI] xếp vị trí Tank -> Fighter -> Ranged -> Support -> Healer và lưu vào ô đội hình phụ (3 hoặc 4)
							local ER_POS = { tank = 5, fighter = 4, ranged = 3, support = 2, healer = 1 } -- [THÊM MỚI]
							table.sort(pickedMonoObjs, function(a, b) -- [THÊM MỚI]
								local ap, bp = ER_POS[a.Class] or 3, ER_POS[b.Class] or 3 -- [THÊM MỚI]
								if ap ~= bp then return ap > bp end -- [THÊM MỚI]
								return a.Score > b.Score -- [THÊM MỚI]
							end) -- [THÊM MỚI]
							local pickedKeys = { pickedMonoObjs[1].Key, pickedMonoObjs[2].Key, pickedMonoObjs[3].Key, pickedMonoObjs[4].Key } -- [THÊM MỚI]
							local activeSlot = tonumber(data.teamSlot) or 1 -- [THÊM MỚI]
							local erSlot = (activeSlot == 4) and 3 or 4 -- [THÊM MỚI] không bao giờ ghi đè vào Slot đội hình chính đang dùng
							local curBoundSlot = (type(ElemRush.SlotOf) == "function" and tonumber(SafeFnResult(ElemRush.SlotOf, data, bossKey))) or 0 -- [SỬA]
							local sameTeam = (monoTeamValid and curBoundSlot == erSlot and type(curErTeam) == "table" and #curErTeam == 4) -- [THÊM MỚI]
							if sameTeam then -- [THÊM MỚI]
								for idx = 1, 4 do -- [THÊM MỚI]
									if curErTeam[idx] ~= pickedKeys[idx] then -- [THÊM MỚI]
										sameTeam = false -- [THÊM MỚI]
										break -- [THÊM MỚI]
									end -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
							if not sameTeam then -- [THÊM MỚI]
								autoSlot = erSlot -- [THÊM MỚI]
								autoMonoTeam = pickedKeys -- [THÊM MỚI]
							end -- [THÊM MỚI]
							monoTeamValid = true -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
					if monoTeamValid and not IsTargetPowerGated("elem:" .. tostring(bDef.key or bossKey), snap.Power, snap.TeamSig) then -- [SỬA] dùng Cổng Power riêng cho từng Boss hệ thay vì khóa lây 5 phút
						snap.ElemRushTarget = {
							BossKey = tostring(bDef.key or bossKey),
							Name = tostring(bDef.name or bossKey),
							WinsLeft = winsLeft,
							MinPower = elemMinPower, -- [THÊM MỚI]
							AssignSlot = autoSlot, -- [THÊM MỚI]
							AssignTeam = autoMonoTeam, -- [THÊM MỚI]
						}
						break
					end -- [THÊM MỚI]
				end
			end
		end
	end

	-- [SỬA] Quét Story 1..65 x 4 độ khó:
	--   1) NextStoryTarget: đẩy màn mới chưa qua (khi Power >= RecPower) hoặc bù 3 sao Normal lấy Pet Egg
	--   2) BestReplayStoryTarget: màn Story cao nhất đã thắng để farm liên tục thay thế Infinite (ưu tiên độ khó cao & màn Boss X-5 nhiều Scroll/Frag/Gear)
	if Story and type(Story.RecPower) == "function" then -- [SỬA]
		local maxStage = tonumber(Story.Count) or 65
		local bestPush = nil
		local bestEggFarm = nil
		local bestReplay = nil -- [THÊM MỚI]
		local bestClearedScore = -1 -- [THÊM MỚI] theo dõi màn Story cao nhất đã qua cho ô STORY
		local bestClearedStage = 0 -- [THÊM MỚI]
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
					or {} -- [SỬA] dùng SafeFnResult an toàn
				if type(progTbl) ~= "table" then -- [THÊM MỚI] đảm bảo luôn là bảng trước khi lập chỉ mục progTbl[st]
					progTbl = {} -- [THÊM MỚI]
				end -- [THÊM MỚI]
				for st = 1, maxStage do
					local stars = tonumber(progTbl[st]) or 0 -- [SỬA]
					if stars == 0 and type(Story.StarsFor) == "function" then -- [THÊM MỚI] fallback
						local okSf, sf = SafeFnCall(Story.StarsFor, data, st, diffId) -- [THÊM MỚI]
						if okSf and tonumber(sf) then -- [THÊM MỚI]
							stars = tonumber(sf) -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
					if stars > 0 then -- [THÊM MỚI] cập nhật màn Story cao nhất đã qua
						local clrScore = (diffId * 1000) + st -- [THÊM MỚI]
						if clrScore > bestClearedScore then -- [THÊM MỚI]
							bestClearedScore = clrScore -- [THÊM MỚI]
							bestClearedStage = st -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
					local un = (st == 1) or ((tonumber(progTbl[st - 1]) or 0) > 0) -- [THÊM MỚI] màn st mở khi màn st-1 cùng độ khó đã qua
					if type(Story.Unlocked) == "function" then -- [SỬA]
						local okUn, unRes = SafeFnCall(Story.Unlocked, progTbl, st, diffId) -- [SỬA] truyền đúng bảng sao progTbl thay vì data gốc (xác minh từ Diagnostic V5: Unlocked(data,2,1)=nil, Unlocked(prog1,2,1)=true!)
						if okUn and type(unRes) == "boolean" then -- [SỬA]
							un = unRes -- [SỬA]
						end -- [SỬA]
					end
					if un == true then -- [SỬA]
						local okRp, rp = SafeFnCall(Story.RecPower, st, diffId)
						local recPwr = (okRp and tonumber(rp)) or 3800 -- [SỬA]
						local stGateKey = "story:" .. tostring(st) .. ":" .. tostring(diffId) -- [THÊM MỚI] cổng Power độc lập từng màn Story (không khóa cứng 90s!)
						local stGated = IsTargetPowerGated(stGateKey, snap.Power, snap.TeamSig) -- [THÊM MỚI]
						if stars == 0 and snap.Power >= recPwr and not stGated then -- [SỬA] đủ RecPower & không bị Cổng Power chặn thì đẩy ngay màn mới
							if (not bestPush) or (recPwr < bestPush.RecPower) then -- [THÊM MỚI]
								bestPush = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = false, IsReplay = false } -- [SỬA]
							end -- [THÊM MỚI]
						elseif stars > 0 then -- [THÊM MỚI] màn đã thắng -> xét bù 3 sao lấy Pet Egg hoặc chọn làm bến farm Replay thay Infinite
							if stars < 3 and diffId == 1 and not bestEggFarm and snap.Power >= (recPwr * 1.15) and not stGated then -- [SỬA]
								bestEggFarm = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = true, IsReplay = false } -- [SỬA]
							end -- [THÊM MỚI]
							if snap.Power >= (recPwr * 0.90) and not stGated then -- [SỬA] chọn màn đã thắng có độ khó & thứ tự cao nhất (ưu tiên màn Boss X-5) để farm lặp lại
								local isBossSt = ((st % 5) == 0) -- [THÊM MỚI]
								local replayScore = (diffId * 10000) + (st * 10) + (isBossSt and 4 or 0) -- [THÊM MỚI]
								if (not bestReplay) or (replayScore > bestReplay.ReplayScore) then -- [THÊM MỚI]
									bestReplay = { Stage = st, DiffId = diffId, DiffName = diffName, RecPower = recPwr, IsEggFarm = false, IsReplay = true, ReplayScore = replayScore } -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end
					end
				end
			end
		end
		snap.NextStoryTarget = bestPush or bestEggFarm
		snap.BestReplayStoryTarget = bestReplay -- [THÊM MỚI]
		if bestClearedStage > 0 then -- [THÊM MỚI]
			pd.BestStoryText = FormatStoryStage(bestClearedStage) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
	end) -- [THÊM MỚI]

	-- [THÊM MỚI] Quét toàn bộ sự kiện Pixelmas Update 4 (Quests, Shop Daily/Lifetime, Quỹ dự phòng 3,475 Shards cho ngày mai & Frost Crystal)
	local pxInfo = nil -- [THÊM MỚI]
	RunBridgeSection("Pixelmas", function() -- [THÊM MỚI]
	if Pixelmas and type(Pixelmas.Active) == "function" then -- [THÊM MỚI]
		local okAct, isAct = SafeFnCall(Pixelmas.Active, now) -- [THÊM MỚI] truyền đúng tham số now xác minh từ V6B/V6C
		if okAct and isAct == true then -- [THÊM MỚI]
			local secPerDay = tonumber(Pixelmas.SecondsPerDay) or 86400 -- [THÊM MỚI]
			local curDay = math.floor(now / secPerDay) -- [THÊM MỚI] khớp PixelmasUI:L2116 (State.Now() // Pixelmas.SecondsPerDay)
			local pxData = type(data.pixelmas) == "table" and data.pixelmas or nil -- [THÊM MỚI]
			local shards = math.floor(tonumber(pxData and pxData.shards) or 0) -- [THÊM MỚI]
			local opened = math.floor(tonumber(pxData and pxData.opened) or 0) -- [THÊM MỚI]
			local endAt = tonumber(Pixelmas.EndAt) or tonumber(LocalPlayer:GetAttribute("PixelmasEnd")) or 0 -- [THÊM MỚI]
			local isFinalDay = (endAt > 0 and (endAt - now) < secPerDay) -- [THÊM MỚI] ngày cuối sự kiện không cần giữ quỹ ngày mai

			-- 1. Quét 6 dòng nhiệm vụ ngày Pixelmas (1..5 nhiệm vụ + 6 Bonus +120 Shards)
			local claimSlots = {} -- [THÊM MỚI]
			local needsKrampusQuest = false -- [THÊM MỚI]
			local needsWavesQuest = false -- [THÊM MỚI] riêng quest Clear Waves (chỉ đếm ở Infinite/Story, mất ~3 giây ở 50x)
			local needsWaveKillQuest = false -- [THÊM MỚI]
			if type(Pixelmas.Rows) == "function" then -- [THÊM MỚI]
				local okRows, rows = SafeFnCall(Pixelmas.Rows, data.quest, pxData, curDay) -- [THÊM MỚI] khớp PixelmasUI:L2123
				if okRows and type(rows) == "table" then -- [THÊM MỚI]
					for idx, row in ipairs(rows) do -- [THÊM MỚI]
						if type(row) == "table" and not row.claimed then -- [THÊM MỚI]
							local prog = tonumber(row.progress) or 0 -- [THÊM MỚI]
							local goal = tonumber(row.goal) or 1 -- [THÊM MỚI]
							if prog >= goal then -- [THÊM MỚI]
								table.insert(claimSlots, { Slot = idx, Title = tostring(row.title or ("Slot " .. idx)), Reward = tonumber(row.reward) or 0 }) -- [THÊM MỚI]
							else -- [THÊM MỚI]
								local stKey = tostring(row.stat or "") -- [THÊM MỚI]
								if stKey == "krampus" then -- [THÊM MỚI]
									needsKrampusQuest = true -- [THÊM MỚI]
								elseif stKey == "waves" then -- [THÊM MỚI]
									needsWavesQuest = true -- [THÊM MỚI]
									needsWaveKillQuest = true -- [THÊM MỚI]
								elseif stKey == "kills" or stKey == "specials" or stKey == "bosses" then -- [THÊM MỚI]
									needsWaveKillQuest = true -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			-- 2. Quét Pixelmas Shop theo đúng thứ tự yêu cầu:
			--    DAILY (reset mỗi 24h lúc 07:00 VN): Pet Egg -> Arena Ticket -> 1,000 Ore -> 250 Crest Tokens
			--    LIFETIME (cố định cả sự kiện, chỉ tiêu phần Shards dư trên quỹ dự phòng 3,475 cho ngày mai): Mythic Token -> Charm Capsule -> Santa Saw Pup -> Yule King
			local function unwrapFlagNum(val, fallback) -- [THÊM MỚI]
				if type(val) == "number" then return math.floor(val) end -- [THÊM MỚI]
				if type(val) == "table" and type(val.Get) == "function" then -- [THÊM MỚI]
					local okG, gv = SafeFnCall(val.Get, val) -- [THÊM MỚI]
					if okG and tonumber(gv) then return math.floor(tonumber(gv)) end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				return fallback -- [THÊM MỚI]
			end -- [THÊM MỚI]

			local shopById = {} -- [THÊM MỚI]
			local dailyFullCost = 0 -- [THÊM MỚI] tổng Shards cần cho 1 ngày full DAILY (3,475)
			local dailyRemCost = 0 -- [THÊM MỚI] Shards còn cần để mua sạch DAILY hôm nay
			local lifetimeRemCost = 0 -- [THÊM MỚI] Shards còn cần để mua sạch LIFETIME
			if type(Pixelmas.Shop) == "table" and type(Pixelmas.Purchased) == "function" then -- [THÊM MỚI]
				for _, item in ipairs(Pixelmas.Shop) do -- [THÊM MỚI]
					if type(item) == "table" and item.Id then -- [THÊM MỚI]
						local idStr = tostring(item.Id) -- [THÊM MỚI]
						local price = unwrapFlagNum(item.Price, 100) -- [THÊM MỚI]
						local limit = unwrapFlagNum(item.Limit, 1) -- [THÊM MỚI]
						local isDaily = (item.Daily == true) -- [THÊM MỚI]
						local okP, boughtVal = SafeFnCall(Pixelmas.Purchased, pxData, idStr, isDaily, curDay) -- [THÊM MỚI] khớp PixelmasUI:L1301
						local bought = (okP and tonumber(boughtVal)) and math.floor(tonumber(boughtVal)) or 0 -- [THÊM MỚI]
						local rem = math.max(0, limit - bought) -- [THÊM MỚI]
						shopById[idStr] = { -- [THÊM MỚI]
							Id = idStr, -- [THÊM MỚI]
							Name = tostring(item.Name or idStr), -- [THÊM MỚI]
							Daily = isDaily, -- [THÊM MỚI]
							Price = price, -- [THÊM MỚI]
							Limit = limit, -- [THÊM MỚI]
							Bought = bought, -- [THÊM MỚI]
							Remaining = rem, -- [THÊM MỚI]
						} -- [THÊM MỚI]
						if isDaily then -- [THÊM MỚI]
							dailyFullCost = dailyFullCost + (price * limit) -- [THÊM MỚI]
							dailyRemCost = dailyRemCost + (price * rem) -- [THÊM MỚI]
						else -- [THÊM MỚI]
							lifetimeRemCost = lifetimeRemCost + (price * rem) -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			local tomorrowReserve = isFinalDay and 0 or dailyFullCost -- [THÊM MỚI] giữ sàn 3,475 Shards cho ngày mai reset (trừ ngày cuối)
			local nextShopBuy = nil -- [THÊM MỚI]
			local DAILY_BUY_ORDER = { "egg", "ticket", "ore", "crest" } -- [THÊM MỚI] thứ tự mua Daily chốt với người dùng: Pet Egg -> Arena Ticket -> Ore -> Crest
			for _, idStr in ipairs(DAILY_BUY_ORDER) do -- [THÊM MỚI]
				local it = shopById[idStr] -- [THÊM MỚI]
				if it and it.Remaining > 0 and shards >= it.Price then -- [THÊM MỚI]
					nextShopBuy = { CurDay = curDay, Id = it.Id, Purchased = it.Bought, Price = it.Price, Name = it.Name, Daily = true } -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if (not nextShopBuy) and dailyRemCost <= 0 then -- [THÊM MỚI] mua xong sạch DAILY hôm nay -> xét mua LIFETIME bằng phần Shards vượt trên quỹ ngày mai!
				local LIFETIME_BUY_ORDER = { "mythic", "capsule", "santa", "yule" } -- [THÊM MỚI]
				for _, idStr in ipairs(LIFETIME_BUY_ORDER) do -- [THÊM MỚI]
					local it = shopById[idStr] -- [THÊM MỚI]
					if it and it.Remaining > 0 and (shards - it.Price) >= tomorrowReserve then -- [THÊM MỚI]
						nextShopBuy = { CurDay = curDay, Id = it.Id, Purchased = it.Bought, Price = it.Price, Name = it.Name, Daily = false } -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			-- 3. Quay Frost Crystal khi đã mua xong full Shop (DAILY hôm nay + LIFETIME) và dư Shards trên quỹ dự phòng ngày mai!
			local crystalPrice = (type(Pixelmas.CrystalPrice) == "function" and tonumber(SafeFnResult(Pixelmas.CrystalPrice))) or 200 -- [SỬA]
			local crystalOpenBatch = nil -- [THÊM MỚI]
			if (not nextShopBuy) and dailyRemCost <= 0 and (lifetimeRemCost <= 0 or isFinalDay) and crystalPrice > 0 then -- [THÊM MỚI]
				local surplus = shards - tomorrowReserve -- [THÊM MỚI]
				if surplus >= crystalPrice then -- [THÊM MỚI]
					local batchN = (surplus >= crystalPrice * 10 and 10) or (surplus >= crystalPrice * 3 and 3) or 1 -- [THÊM MỚI] khớp nút {1, 3, 10} trong PixelmasUI:L1977
					crystalOpenBatch = { Count = batchN, Opened = opened, Price = crystalPrice } -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]

			pxInfo = { -- [THÊM MỚI]
				Active = true, -- [THÊM MỚI]
				CurDay = curDay, -- [THÊM MỚI]
				Shards = shards, -- [THÊM MỚI]
				Opened = opened, -- [THÊM MỚI]
				ClaimSlots = claimSlots, -- [THÊM MỚI]
				NeedsKrampusQuest = needsKrampusQuest, -- [THÊM MỚI]
				NeedsWavesQuest = needsWavesQuest, -- [THÊM MỚI]
				NeedsWaveKillQuest = needsWaveKillQuest, -- [THÊM MỚI]
				DailyFullCost = dailyFullCost, -- [THÊM MỚI]
				DailyRemainingCost = dailyRemCost, -- [THÊM MỚI]
				LifetimeRemainingCost = lifetimeRemCost, -- [THÊM MỚI]
				TomorrowReserve = tomorrowReserve, -- [THÊM MỚI]
				ShardsNeedForDailyAndTomorrow = dailyRemCost + tomorrowReserve, -- [THÊM MỚI]
				NextShopBuy = nextShopBuy, -- [THÊM MỚI]
				CrystalOpenBatch = crystalOpenBatch, -- [THÊM MỚI]
			} -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	snap.Pixelmas = pxInfo -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	-- [SỬA] Tính toán kế hoạch Solo Raid chuẩn xác từ Shared.Raid + Dự đoán khắc hệ/đội hình + Cổng Power (KHÔNG khóa cứng theo phút!) + Chiến lược Krampus Blizzard
	RunBridgeSection("Raid", function() -- [THÊM MỚI]
		local VERIFIED_RAID_REC = { -- [SỬA] cập nhật chuẩn Rec. Power Krampus từ 3 ảnh thực tế & Raid.Rec('krampus', 1..3)
			krampus = { [1] = 35000, [2] = 81000, [3] = 158000 }, -- [SỬA] Normal 35,000 / Nightmare 81,000 / Blizzard 158,000
			raid_gun = { [1] = 30000, [2] = 69000, [3] = 135000 }, -- [THÊM MỚI] Arsenal Horror
			rb_golem = { [1] = 37000, [2] = 86000, [3] = 168000 }, -- [THÊM MỚI] Siege Golem
			rb_twin = { [1] = 57000, [2] = 132000, [3] = 258000 }, -- [THÊM MỚI] Twin Devils
			rb_void = { [1] = 35000, [2] = 80000, [3] = 155000 }, -- [THÊM MỚI]
			rb_skull = { [1] = 35000, [2] = 80000, [3] = 155000 }, -- [THÊM MỚI]
		} -- [THÊM MỚI]
		local RAID_KEY_LABELS = { -- [THÊM MỚI]
			krampus = "Krampus", -- [THÊM MỚI] Boss Raid sự kiện Update 4 rơi Glacier Leash & Frost Shards
			raid_gun = "Arsenal Horror", -- [THÊM MỚI]
			rb_golem = "Siege Golem", -- [THÊM MỚI]
			rb_twin = "Twin Devils", -- [THÊM MỚI]
			rb_void = "Void", -- [THÊM MỚI]
			rb_skull = "Skeleton Knight", -- [THÊM MỚI]
		} -- [THÊM MỚI]
		local function getDiffLabel(bKey, dId) -- [SỬA] Krampus bậc 3 là "Blizzard" (các Boss khác là "Abyss")
			if dId == 3 then
				return (bKey == "krampus") and "Blizzard" or "Abyss"
			elseif dId == 2 then
				return "Nightmare"
			end
			return "Normal"
		end
		local liveBossKeys = (Raid and type(Raid.List) == "table" and #Raid.List > 0 and Raid.List) or { "raid_gun", "rb_golem", "rb_twin" } -- [THÊM MỚI]
		local liveSet = {} -- [THÊM MỚI]
		for _, bk in ipairs(liveBossKeys) do -- [THÊM MỚI]
			liveSet[tostring(bk)] = true -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local krampusLive = false -- [THÊM MỚI]
		if Raid and type(Raid.Bosses) == "table" and Raid.Bosses.krampus ~= nil then -- [SỬA] truyền chuẩn now cho Pixelmas.Active(now)
			local krFlag = Raid.KrampusEnabled -- [THÊM MỚI]
			local krOn = (type(krFlag) == "table" and ((type(krFlag.Get) == "function" and SafeFnResult(krFlag.Get, krFlag) == true) or krFlag.Value == true)) or (krFlag == true) -- [SỬA]
			local pxActiveNow = (pxInfo ~= nil and pxInfo.Active == true) -- [SỬA] không gọi thiếu tham số now như bản cũ!
			if krOn and pxActiveNow then -- [THÊM MỚI]
				liveSet["krampus"] = true -- [THÊM MỚI]
				krampusLive = true -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		local curTeamObjs = {} -- [THÊM MỚI] danh sách 4 tướng đang ra trận để tính EffectivePower khắc hệ + vai trò
		for _, tk in ipairs(snap.CurrentTeam4) do -- [THÊM MỚI]
			if heroByKey[tk] then -- [THÊM MỚI]
				table.insert(curTeamObjs, heroByKey[tk]) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		local function getRaidRec(bKey, dId) -- [THÊM MỚI]
			if Raid and type(Raid.Rec) == "function" then -- [THÊM MỚI]
				local okRr, rr = SafeFnCall(Raid.Rec, bKey, dId) -- [THÊM MỚI]
				if okRr and tonumber(rr) and tonumber(rr) > 0 then -- [THÊM MỚI]
					return math.floor(tonumber(rr)) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return (VERIFIED_RAID_REC[bKey] and VERIFIED_RAID_REC[bKey][dId]) or 30000 -- [THÊM MỚI]
		end -- [THÊM MỚI]

		local function isRaidTierBlocked(bKey, dId) -- [SỬA] dùng hoàn toàn Cổng Power thông minh (KHÔNG khóa cứng 10 phút!)
			return IsTargetPowerGated("raid:" .. tostring(bKey) .. ":" .. tostring(dId), snap.Power, snap.TeamSig)
		end -- [SỬA]

		local function pickBestDiffForBoss(bKey) -- [SỬA] dùng Sức mạnh thực chiến (EffectivePower tính khắc hệ Elements + Tank/Healer) & Cổng Power!
			local effPwr = EstimateEffectivePowerForBoss(snap.Power, bKey, curTeamObjs, Elements, Raid) -- [THÊM MỚI]
			local prefD = tostring(Config.Combat.PreferredDifficulty or "Highest") -- [THÊM MỚI]
			if prefD ~= "Highest" then -- [THÊM MỚI]
				local fixedId = ((prefD == "Abyss" or prefD == "Blizzard") and 3) or (prefD == "Nightmare" and 2) or 1 -- [SỬA]
				local rc = getRaidRec(bKey, fixedId) -- [THÊM MỚI]
				if effPwr >= rc and not isRaidTierBlocked(bKey, fixedId) then -- [SỬA]
					return fixedId, rc -- [THÊM MỚI]
				end -- [THÊM MỚI]
				return nil, rc -- [THÊM MỚI]
			end -- [THÊM MỚI]
			for dId = 3, 1, -1 do -- [THÊM MỚI]
				local rc = getRaidRec(bKey, dId) -- [THÊM MỚI]
				if effPwr >= rc and not isRaidTierBlocked(bKey, dId) then -- [SỬA]
					return dId, rc -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return nil, getRaidRec(bKey, 1) -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- 0. Chiến lược Krampus Raid Update 4 theo đúng yêu cầu:
		--    - Đủ sức thắng BLIZZARD (158,000, diffId=3) -> LUÔN ưu tiên farm Krampus Blizzard kiếm Shards mua full Shop + quay Frost Crystal!
		--    - Chưa thắng được BLIZZARD -> chỉ ưu tiên Krampus (Normal 35K / Nightmare 81K) tới khi mua xong DAILY hôm nay + đủ quỹ 3,475 Shards cho ngày mai (+ xong Quest Krampus), sau đó quay lại farm thường kéo lực chiến lên 158K!
		local krampusUrgentPlan = nil -- [THÊM MỚI]
		if krampusLive and pxInfo then -- [THÊM MỚI]
			local krDiff, krRec = pickBestDiffForBoss("krampus") -- [THÊM MỚI]
			local canBlizzard = (krDiff == 3) -- [THÊM MỚI]
			local needDailyOrTomorrowShards = (pxInfo.Shards < pxInfo.ShardsNeedForDailyAndTomorrow) or (pxInfo.DailyRemainingCost > 0) -- [THÊM MỚI]
			local wantKrampusNow = canBlizzard or (krDiff ~= nil and (needDailyOrTomorrowShards or pxInfo.NeedsKrampusQuest)) -- [THÊM MỚI]
			pxInfo.CanBeatBlizzard = canBlizzard -- [THÊM MỚI]
			pxInfo.BestKrampusDiff = krDiff -- [THÊM MỚI]
			pxInfo.WantKrampusPriority = wantKrampusNow -- [THÊM MỚI]
			if wantKrampusNow and krDiff ~= nil then -- [THÊM MỚI]
				krampusUrgentPlan = { -- [THÊM MỚI]
					BossKey = "krampus", -- [THÊM MỚI]
					DiffId = krDiff, -- [THÊM MỚI]
					RecPower = krRec, -- [THÊM MỚI]
					UrgentMedal = false, -- [THÊM MỚI]
					UrgentPixelmas = true, -- [THÊM MỚI]
					IsBlizzardFarm = canBlizzard, -- [THÊM MỚI]
				} -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- 1. Kiểm tra tướng Lv.60 chưa Awaken đang cần đúng Medal của Raid Boss nào
		local medalBossWanted = nil -- [THÊM MỚI]
		for _, h in ipairs(ownedHeroesList) do -- [THÊM MỚI]
			if h.NeedsRaidMedal then -- [THÊM MỚI]
				local mb = nil -- [THÊM MỚI]
				if Raid and type(Raid.MedalBoss) == "function" then -- [THÊM MỚI]
					local okMb, resMb = SafeFnCall(Raid.MedalBoss, h.Key) -- [THÊM MỚI]
					if okMb and type(resMb) == "string" and liveSet[resMb] then -- [THÊM MỚI]
						mb = resMb -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if not mb then -- [THÊM MỚI]
					local metaH = META_DB.Heroes[h.Name] or META_DB.Heroes[h.BaseName] -- [THÊM MỚI]
					local raidFallbackMap = { ["Twin Devils"] = "rb_twin", ["Siege Golem"] = "rb_golem", ["Arsenal Horror"] = "raid_gun", ["Void"] = "rb_void", ["Skeleton Knight"] = "rb_skull" } -- [SỬA] phủ đủ 5 Boss Raid rơi Awakening Medal
					local candMb = metaH and metaH.AwakenRaid and raidFallbackMap[metaH.AwakenRaid] or nil -- [THÊM MỚI]
					if candMb and liveSet[candMb] then -- [SỬA]
						mb = candMb -- [SỬA]
					end -- [SỬA]
				end -- [THÊM MỚI]
				if mb then -- [THÊM MỚI]
					local dId, rc = pickBestDiffForBoss(mb) -- [THÊM MỚI]
					if dId then -- [THÊM MỚI]
						medalBossWanted = { BossKey = mb, DiffId = dId, RecPower = rc, UrgentMedal = true } -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- Ưu tiên: Nếu chưa đạt Blizzard mà đang cần Medal để Awaken nâng lực chiến lên Blizzard -> lấy Medal xong quay lại Krampus; nếu đang thiếu Daily/Tomorrow Shards hoặc đã đạt Blizzard -> ưu tiên Krampus số 1!
		local prefName = tostring(Config.Combat.PreferredRaid or "Auto") -- [SỬA]
		local chosenPlan = nil -- [SỬA]
		if prefName == "Auto" then -- [THÊM MỚI]
			if krampusUrgentPlan and (krampusUrgentPlan.IsBlizzardFarm or not medalBossWanted) then -- [THÊM MỚI]
				chosenPlan = krampusUrgentPlan -- [THÊM MỚI]
			elseif medalBossWanted then -- [THÊM MỚI]
				chosenPlan = medalBossWanted -- [THÊM MỚI]
			elseif krampusUrgentPlan then -- [THÊM MỚI]
				chosenPlan = krampusUrgentPlan -- [THÊM MỚI]
			end -- [THÊM MỚI]
		else -- [THÊM MỚI]
			chosenPlan = medalBossWanted -- [THÊM MỚI]
		end -- [THÊM MỚI]

		if not chosenPlan then -- [THÊM MỚI]
			local orderKeys = {} -- [THÊM MỚI]
			if prefName ~= "Auto" then -- [THÊM MỚI]
				local kMap = { ["Krampus"] = "krampus", ["Twin Devils"] = "rb_twin", ["Siege Golem"] = "rb_golem", ["Arsenal Horror"] = "raid_gun", ["Skeleton Knight"] = "rb_skull", ["Void"] = "rb_void" } -- [SỬA] hỗ trợ thêm Krampus Raid Update 4
				if kMap[prefName] then -- [THÊM MỚI]
					table.insert(orderKeys, kMap[prefName]) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			-- Nếu chưa đạt Blizzard và đã tích đủ quỹ Daily+Ngày mai -> tạm ưu tiên Raid thường (Twin/Golem/Arsenal) rơi Gear mạnh nâng Power lên 158K trước!
			local allowKrampusFallback = (prefName == "Krampus") or (not pxInfo) or (pxInfo.WantKrampusPriority == true) -- [THÊM MỚI]
			local ownedGearTypeSet = {} -- [THÊM MỚI]
			for _, g in ipairs(ownedGearList) do -- [THÊM MỚI]
				ownedGearTypeSet[g.TypeKey] = true -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local secretMap = (Raid and type(Raid.SecretPiece) == "table" and Raid.SecretPiece) or { krampus = "glacier_leash", rb_twin = "eq_tw_scythe", raid_gun = "eq_rd_maw", rb_golem = "eq_gl_staff" } -- [SỬA]
			for _, bk in ipairs({ "krampus", "rb_twin", "raid_gun", "rb_golem", "rb_void", "rb_skull" }) do -- [SỬA]
				if liveSet[bk] and (bk ~= "krampus" or allowKrampusFallback) and secretMap[bk] and not ownedGearTypeSet[secretMap[bk]] then -- [SỬA]
					table.insert(orderKeys, bk) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			for _, bk in ipairs({ "krampus", "rb_twin", "rb_golem", "raid_gun" }) do -- [SỬA]
				if liveSet[bk] and (bk ~= "krampus" or allowKrampusFallback) then -- [SỬA]
					table.insert(orderKeys, bk) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local firstUnblocked, firstCleared = nil, nil -- [THÊM MỚI]
			local hasActiveRaidGate = false -- [SỬA] kiểm tra Cổng Power riêng cho nhóm Raid
			for gk in pairs(ScriptStorage.Stats.TargetPowerGates) do -- [THÊM MỚI]
				if string.sub(gk, 1, 5) == "raid:" then -- [THÊM MỚI]
					hasActiveRaidGate = true -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local triedBk = {} -- [THÊM MỚI]
			for _, bk in ipairs(orderKeys) do -- [THÊM MỚI]
				if not triedBk[bk] then -- [THÊM MỚI]
					triedBk[bk] = true -- [THÊM MỚI]
					local dId, rc = pickBestDiffForBoss(bk) -- [THÊM MỚI]
					if dId then -- [THÊM MỚI]
						local candPlan = { BossKey = bk, DiffId = dId, RecPower = rc, UrgentMedal = false } -- [THÊM MỚI]
						if not firstUnblocked then -- [THÊM MỚI]
							firstUnblocked = candPlan -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if ScriptStorage.Stats.ClearedRaidTiers[tostring(bk) .. ":" .. tostring(dId)] then -- [THÊM MỚI]
							firstCleared = candPlan -- [THÊM MỚI]
							break -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if not hasActiveRaidGate then -- [SỬA] bình thường chưa thua bậc nào thì đánh ngay mục tiêu ưu tiên số 1
							break -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			chosenPlan = (hasActiveRaidGate and firstCleared) or firstUnblocked -- [SỬA] vừa thua bậc cao thì ưu tiên lùi về bậc Raid thấp hơn đã thắng ngay (0 giây chờ!)
		end -- [THÊM MỚI]

		if chosenPlan then -- [THÊM MỚI]
			local bObj = Raid and type(Raid.Bosses) == "table" and Raid.Bosses[chosenPlan.BossKey] or nil -- [THÊM MỚI]
			chosenPlan.BossName = (type(bObj) == "table" and tostring(bObj.name)) or RAID_KEY_LABELS[chosenPlan.BossKey] or chosenPlan.BossKey -- [THÊM MỚI]
			chosenPlan.DiffName = getDiffLabel(chosenPlan.BossKey, chosenPlan.DiffId) -- [SỬA] hiển thị chuẩn "Blizzard" cho Krampus bậc 3
			snap.OptimalRaidPlan = chosenPlan -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [SỬA]

	RunBridgeSection("Tavern", function() -- [THÊM MỚI]
	-- [SỬA] Quét Tavern Quest Board chuẩn V10 (chỉ hoạt động khi đã vào Guild; tự thu hoạch, ghép đội dự bị tối ưu FULL LOOT & dùng NEW BOARD: FREE)
	if Tavern and (#snap.GuildId > 0 or type(data.tav) == "table") then -- [SỬA]
		local tavNow = (type(Tavern.Now) == "function" and tonumber(SafeFnResult(Tavern.Now))) or now -- [SỬA]
		local slotCap = snap.RawPassOwn.vip and (tonumber(Tavern.VipSlots) or 4) or (tonumber(Tavern.Slots) or 3) -- [SỬA] dùng quyền VIP thật của Server
		local questCap = snap.RawPassOwn.vip and (tonumber(Tavern.VipQuest) or 4) or ((tonumber(Tavern.VipQuest) or 4) - 1) -- [THÊM MỚI]
		local activeRunCount = 0 -- [SỬA]
		local inAnyRunSet = {} -- [THÊM MỚI] đánh dấu mọi tướng đang kẹt trong các ô s1..s4 (kể cả đoàn vừa về chưa collect) giống Client.TavernUI:239
		if type(Tavern.Runs) == "function" then -- [THÊM MỚI]
			local okRn, runList = SafeFnCall(Tavern.Runs, data, tavNow) -- [THÊM MỚI]
			if okRn and type(runList) == "table" then -- [THÊM MỚI]
				for _, e in ipairs(runList) do -- [THÊM MỚI]
					if type(e) == "table" and e.slot then -- [THÊM MỚI]
						if type(e.run) == "table" and type(e.run.f) == "table" then -- [THÊM MỚI]
							for _, fk in ipairs(e.run.f) do -- [THÊM MỚI]
								inAnyRunSet[tostring(fk)] = true -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if (tonumber(e.left) or 0) <= 0 then -- [THÊM MỚI]
							table.insert(snap.TavernCollectSlots, tostring(e.slot)) -- [SỬA] truyền chuẩn mã chuỗi "s1".."s4"
						elseif (tonumber(e.i) or 1) <= slotCap then -- [THÊM MỚI]
							activeRunCount = activeRunCount + 1 -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		if #snap.GuildId > 0 and type(Tavern.Today) == "function" and type(Tavern.Board) == "function" and type(Tavern.Met) == "function" then -- [SỬA]
			local okTd, tDay, tRe, tTook = SafeFnCall(Tavern.Today, data, tavNow) -- [THÊM MỚI]
			if okTd and tDay then -- [THÊM MỚI]
				tRe = tonumber(tRe) or 0 -- [THÊM MỚI]
				tTook = type(tTook) == "table" and tTook or {} -- [THÊM MỚI]
				local allSent = true -- [THÊM MỚI] kiểm tra đã gửi hết cả 3 nhiệm vụ tuần này chưa để bấm NEW BOARD: FREE (0 Gems)
				for qi = 1, questCap do -- [THÊM MỚI]
					if not tTook[tostring(qi)] then -- [THÊM MỚI]
						allSent = false -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if allSent and tRe < (tonumber(Tavern.FreeRerolls) or 1) and tRe < (tonumber(Tavern.MaxRerolls) or 1) then -- [THÊM MỚI]
					snap.TavernFreeRerollReady = true -- [THÊM MỚI]
				elseif activeRunCount < slotCap and #snap.TavernCollectSlots == 0 then -- [THÊM MỚI]
					local okBd, board = SafeFnCall(Tavern.Board, LocalPlayer.UserId, tDay, tRe) -- [SỬA] đúng chữ ký Board(userId, day, re)
					if okBd and type(board) == "table" then -- [THÊM MỚI]
						-- Sắp xếp tướng dự bị rảnh rỗi ưu tiên bậc thấp (Rare/Epic) + Grade cao (+5) lên trước giống Client.TavernUI:984
						local cands = {} -- [THÊM MỚI]
						for _, h in ipairs(ownedHeroesList) do -- [THÊM MỚI]
							if not h.InTeam and not h.Away and not inAnyRunSet[h.Key] then -- [THÊM MỚI]
								table.insert(cands, h) -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
						table.sort(cands, function(a, b) -- [THÊM MỚI]
							if a.RarityRank ~= b.RarityRank then return a.RarityRank < b.RarityRank end -- [THÊM MỚI]
							if a.Grade ~= b.Grade then return a.Grade > b.Grade end -- [THÊM MỚI]
							return a.Level > b.Level -- [THÊM MỚI]
						end) -- [THÊM MỚI]
						-- [SỬA] Ưu tiên gửi nhiệm vụ FULL LOOT có nguyên liệu nấu Parfait / Dragon Bun / Taiyaki / Sushi & gói Food trước, sau đó mới xét giờ
						local RARE_ING_WEIGHT = { starmilk = 50, galaxyberry = 50, starsugar = 50, dragonmeat = 35, emberspice = 35, dough = 20, egg = 18, redbean = 18, wheat = 15, salmon = 15, tuna = 15, roe = 15 } -- [THÊM MỚI]
						local qOrder = {} -- [THÊM MỚI]
						for qi = 1, math.min(questCap, #board) do table.insert(qOrder, qi) end -- [THÊM MỚI]
						table.sort(qOrder, function(ia, ib) -- [THÊM MỚI]
							local qa, qb = board[ia], board[ib] -- [THÊM MỚI]
							local function qScore(qo, idxVal) -- [THÊM MỚI]
								if type(qo) ~= "table" then return 0 end -- [THÊM MỚI]
								local s = (qo.rk == "food" and 120 or (qo.rk == "mats" and 60 or 0)) + ((tonumber(qo.hours) or 1) * 8) + idxVal -- [THÊM MỚI]
								for _, ingId in ipairs(type(qo.ing) == "table" and qo.ing or {}) do -- [THÊM MỚI]
									s = s + (RARE_ING_WEIGHT[tostring(ingId)] or 5) -- [THÊM MỚI]
								end -- [THÊM MỚI]
								return s -- [THÊM MỚI]
							end -- [THÊM MỚI]
							return qScore(qa, ia) > qScore(qb, ib) -- [THÊM MỚI]
						end) -- [THÊM MỚI]
						for _, qIdx in ipairs(qOrder) do -- [SỬA]
							local q = board[qIdx] -- [THÊM MỚI]
							if type(q) == "table" and not tTook[tostring(qIdx)] then -- [THÊM MỚI]
								local needSize = tonumber(q.size) or 2 -- [THÊM MỚI]
								if #cands >= needSize then -- [THÊM MỚI]
									local party, used = {}, {} -- [THÊM MỚI]
									for _, req in ipairs(type(q.reqs) == "table" and q.reqs or {}) do -- [THÊM MỚI]
										local leftNeed = tonumber(req.n) or 1 -- [THÊM MỚI]
										for _, ch in ipairs(cands) do -- [THÊM MỚI]
											if leftNeed <= 0 or #party >= needSize then break end -- [THÊM MỚI]
											if not used[ch.Key] and SafeFnResult(Tavern.Fits, req, ch.Key) == true then -- [SỬA]
												table.insert(party, ch.Key) -- [THÊM MỚI]
												used[ch.Key] = true -- [THÊM MỚI]
												leftNeed = leftNeed - 1 -- [THÊM MỚI]
											end -- [THÊM MỚI]
										end -- [THÊM MỚI]
									end -- [THÊM MỚI]
									for _, ch in ipairs(cands) do -- [THÊM MỚI]
										if #party >= needSize then break end -- [THÊM MỚI]
										if not used[ch.Key] then -- [THÊM MỚI]
											table.insert(party, ch.Key) -- [THÊM MỚI]
											used[ch.Key] = true -- [THÊM MỚI]
										end -- [THÊM MỚI]
									end -- [THÊM MỚI]
									local function evalParty(p) -- [THÊM MỚI]
										local okM, mRes = SafeFnCall(Tavern.Met, data, q, p) -- [THÊM MỚI]
										if not okM or type(mRes) ~= "table" then return -1, nil end -- [THÊM MỚI]
										return (mRes.all and 1000 or 0) + (mRes.bonus and 100 or 0) + (tonumber(mRes.mult) or 0), mRes -- [THÊM MỚI]
									end -- [THÊM MỚI]
									local bestSc, bestMet = evalParty(party) -- [THÊM MỚI]
									for _ = 1, 3 do -- [THÊM MỚI] hoán đổi tối ưu lên FULL LOOT 100% giống improveParty (Client.TavernUI:431)
										local improved = false -- [THÊM MỚI]
										for slotP = 1, #party do -- [THÊM MỚI]
											for ci = 1, math.min(60, #cands) do -- [THÊM MỚI]
												local candKey = cands[ci].Key -- [THÊM MỚI]
												if not table.find(party, candKey) then -- [THÊM MỚI]
													local oldKey = party[slotP] -- [THÊM MỚI]
													party[slotP] = candKey -- [THÊM MỚI]
													local sc, mRes = evalParty(party) -- [THÊM MỚI]
													if sc > bestSc + 1e-6 then -- [THÊM MỚI]
														bestSc, bestMet, improved = sc, mRes, true -- [THÊM MỚI]
													else -- [THÊM MỚI]
														party[slotP] = oldKey -- [THÊM MỚI]
													end -- [THÊM MỚI]
												end -- [THÊM MỚI]
											end -- [THÊM MỚI]
										end -- [THÊM MỚI]
										if not improved then break end -- [THÊM MỚI]
									end -- [THÊM MỚI]
									if bestSc >= 1000 and bestMet and bestMet.full and bestMet.all then -- [THÊM MỚI]
										snap.TavernSendPlan = { -- [THÊM MỚI]
											Idx = qIdx, -- [THÊM MỚI]
											Party = party, -- [THÊM MỚI]
											Name = tostring(q.name or ("#" .. tostring(qIdx))), -- [THÊM MỚI]
											MultPct = math.floor((tonumber(bestMet.mult) or 1) * 100 + 0.5), -- [THÊM MỚI]
											MoreFreeSlots = (activeRunCount + 1) < slotCap, -- [THÊM MỚI]
										} -- [THÊM MỚI]
										break -- [THÊM MỚI]
									end -- [THÊM MỚI]
								end -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
	end) -- [THÊM MỚI]

	RunBridgeSection("TokenShopMailField", function() -- [THÊM MỚI]
	-- [SỬA] Quét Guild Shop & Arena Shop (Shared.TokenShop): giữ đúng thứ tự ưu tiên từ cao xuống thấp (không tiêu lẻ vào Scroll khi còn lượt Mythic Token!) & tính tổng điểm cần cày tuần này cho Season Arena
	local arenaCoinsLive = 0 -- [THÊM MỚI]
	local arenaNeedTokens = 0 -- [THÊM MỚI]
	if TokenShop and type(TokenShop.Coins) == "function" and type(TokenShop.Left) == "function" and type(TokenShop.Item) == "function" then -- [THÊM MỚI]
		local curDay = tonumber(data.day) or (Meta and type(Meta.Day) == "function" and tonumber(SafeFnResult(Meta.Day, now))) or math.floor(now / 86400) -- [SỬA]
		local curWeek = (Guild and type(Guild.Week) == "function" and tonumber(SafeFnResult(Guild.Week, curDay))) or 0 -- [SỬA]
		local shopPlans = { -- [SỬA] bổ sung Arena Ticket (Guild Shop) & Elemental Key (Arena Shop) xác minh từ V10 Shared.TokenShop
			{ Shop = "guild", RequireGuild = true, Order = { "mtoken", "bag", "egg", "aticket", "crest", "ekey", "ore", "scroll" } }, -- [SỬA]
			{ Shop = "arena", RequireGuild = false, Order = { "mtoken", "egg", "crest", "gems", "ekey", "scroll" } }, -- [SỬA]
		} -- [THÊM MỚI]
		for _, sp in ipairs(shopPlans) do -- [THÊM MỚI]
			if (not sp.RequireGuild) or (#snap.GuildId > 0) then -- [THÊM MỚI]
				local okCn, rawCoins = SafeFnCall(TokenShop.Coins, data, sp.Shop) -- [THÊM MỚI]
				local coins = okCn and math.floor(tonumber(rawCoins) or 0) or 0 -- [THÊM MỚI]
				if sp.Shop == "arena" then -- [THÊM MỚI] tính tổng Arena Tokens cần để mua sạch các món còn lượt tuần này (dừng đánh Arena ngay khi đủ điểm!)
					arenaCoinsLive = coins -- [THÊM MỚI]
					for _, itemId in ipairs(sp.Order) do -- [THÊM MỚI]
						if not (itemId == "ekey" and snap.Power < 350000) then -- [THÊM MỚI]
							local okIt, itemDef = SafeFnCall(TokenShop.Item, "arena", itemId) -- [THÊM MỚI]
							local price = (okIt and type(itemDef) == "table" and tonumber(itemDef.price)) or 0 -- [THÊM MỚI]
							local okLf, rawLeft = SafeFnCall(TokenShop.Left, data, "arena", itemId, curWeek, curDay) -- [THÊM MỚI]
							local left = okLf and math.floor(tonumber(rawLeft) or 0) or 0 -- [THÊM MỚI]
							if price > 0 and left > 0 then -- [THÊM MỚI]
								arenaNeedTokens = arenaNeedTokens + (price * left) -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if coins >= 10 then -- [THÊM MỚI]
					for _, itemId in ipairs(sp.Order) do -- [THÊM MỚI]
						if not (itemId == "ekey" and snap.Power < 350000) then -- [THÊM MỚI] chỉ mua Elemental Key khi đã đủ 350K Power đánh Elemental Rush
							local okIt, itemDef = SafeFnCall(TokenShop.Item, sp.Shop, itemId) -- [THÊM MỚI]
							local price = (okIt and type(itemDef) == "table" and tonumber(itemDef.price)) or nil -- [THÊM MỚI]
							local okLf, rawLeft = SafeFnCall(TokenShop.Left, data, sp.Shop, itemId, curWeek, curDay) -- [THÊM MỚI]
							local left = okLf and math.floor(tonumber(rawLeft) or 0) or 0 -- [THÊM MỚI]
							while price and price > 0 and left > 0 and coins >= price and #snap.TokenShopBuys < 6 do -- [THÊM MỚI]
								coins = coins - price -- [THÊM MỚI]
								left = left - 1 -- [THÊM MỚI]
								table.insert(snap.TokenShopBuys, { -- [THÊM MỚI]
									Shop = sp.Shop, -- [THÊM MỚI]
									Id = itemId, -- [THÊM MỚI]
									Name = tostring(itemDef.name or itemId), -- [THÊM MỚI]
									Price = price, -- [THÊM MỚI]
								}) -- [THÊM MỚI]
							end -- [THÊM MỚI]
							if price and price > 0 and left > 0 then -- [THÊM MỚI] giữ lại Token tích đủ cho món ưu tiên cao hơn trước (tránh tiêu lẻ hết vào Scroll trước khi mua Mythic Token!)
								break -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Quét Season Arena Update 4 (Shared.ArenaSeason): chỉ đánh khi Lv>=25, có vé & ArenaTokens < tổng điểm mua sạch Arena Shop tuần này!
	if ArenaSeason and type(ArenaSeason.IsOn) == "function" and SafeFnResult(ArenaSeason.IsOn, now) == true then -- [THÊM MỚI]
		local minLv = tonumber(ArenaSeason.MinLevel) or 25 -- [THÊM MỚI]
		local levelOk = (snap.Level >= minLv) -- [THÊM MỚI]
		local arState = (type(ArenaSeason.Of) == "function" and SafeFnResult(ArenaSeason.Of, data, now)) or nil -- [THÊM MỚI]
		local tickets = (arState and type(ArenaSeason.Tickets) == "function" and tonumber(SafeFnResult(ArenaSeason.Tickets, arState, now))) or 0 -- [THÊM MỚI]
		local refreshes = (arState and type(ArenaSeason.Refreshes) == "function" and tonumber(SafeFnResult(ArenaSeason.Refreshes, arState, now))) or 0 -- [THÊM MỚI]
		local myPts = (type(arState) == "table" and tonumber(arState.pts or arState.points)) or 0 -- [THÊM MỚI]
		local pvpSlot = (Defs and tonumber(Defs.PvpSlot)) or 5 -- [THÊM MỚI]
		local curPvpTeam = (type(data.teams) == "table" and type(data.teams[pvpSlot]) == "table") and data.teams[pvpSlot] or {} -- [THÊM MỚI]
		local needPvpSave = (#snap.BestTeam4 >= 4) and (#curPvpTeam < 4) -- [THÊM MỚI]
		if (not needPvpSave) and #snap.BestTeam4 >= 4 then -- [THÊM MỚI] đồng bộ Slot 5 PvP theo đội hình mạnh nhất hiện tại
			for idx = 1, 4 do -- [THÊM MỚI]
				if curPvpTeam[idx] ~= snap.BestTeam4[idx] then -- [THÊM MỚI]
					needPvpSave = true -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local fightsTodayMap = {} -- [THÊM MỚI] chép thuần Lua số trận đã đánh với từng đối thủ hôm nay từ arState (tránh gọi hàm module game ngoài luồng DataBridge)
		if type(arState) == "table" then -- [THÊM MỚI]
			local curDayAr = math.floor(now / 86400) -- [THÊM MỚI]
			if arState.day == curDayAr and type(arState.vs) == "table" then -- [THÊM MỚI]
				for k, v in pairs(arState.vs) do fightsTodayMap[tostring(k)] = tonumber(v) or 0 end -- [THÊM MỚI]
			elseif arState.day == curDayAr and type(arState.against) == "table" then -- [THÊM MỚI]
				for k, v in pairs(arState.against) do fightsTodayMap[tostring(k)] = tonumber(v) or 0 end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		snap.ArenaSeasonInfo = { -- [THÊM MỚI]
			Active = true, -- [THÊM MỚI]
			LevelOk = levelOk, -- [THÊM MỚI]
			Tickets = math.floor(tickets), -- [THÊM MỚI]
			RefreshesLeft = math.floor(refreshes), -- [THÊM MỚI]
			MyPoints = math.floor(myPts), -- [THÊM MỚI]
			SamePlayerMax = tonumber(ArenaSeason.SamePlayerFights) or 5, -- [THÊM MỚI]
			ArenaCoins = arenaCoinsLive, -- [THÊM MỚI]
			ArenaNeedTokens = arenaNeedTokens, -- [THÊM MỚI]
			PvpSlot = pvpSlot, -- [THÊM MỚI]
			NeedPvpTeamSave = needPvpSave, -- [THÊM MỚI]
			FightsTodayMap = fightsTodayMap, -- [THÊM MỚI]
			CanFight = levelOk and (math.floor(tickets) > 0) and (arenaNeedTokens > 0) and (arenaCoinsLive < arenaNeedTokens), -- [THÊM MỚI] đủ điểm mua hết shop tuần này là dừng đánh ngay!
		} -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Quét Hộp thư Đấu giá (Shared.Mail.List) để tự nhận Gems bán đồ / vật phẩm thắng đấu giá
	if M.Mail and type(M.Mail.List) == "function" then -- [THÊM MỚI]
		local okMl, mailList = SafeFnCall(M.Mail.List, data) -- [THÊM MỚI]
		if okMl and type(mailList) == "table" then -- [THÊM MỚI]
			for i = 1, math.min(5, #mailList) do -- [THÊM MỚI]
				local mItem = mailList[i] -- [THÊM MỚI]
				if type(mItem) == "table" and type(mItem.id) == "string" and #mItem.id > 0 then -- [THÊM MỚI]
					table.insert(snap.MailClaimIds, mItem.id) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] Quét chiến trường thực tế (Client.Field.views) cho Smart Focus-Fire (Remotes.Target), tỷ lệ máu Boss & Hook 0ms Ultimate/GearAbility
	if M.ClientField and type(M.ClientField.views) == "table" then -- [THÊM MỚI]
		local lowestFoe, finishFoe, bossFoe, highestMaxHpFoe = nil, nil, nil, nil -- [SỬA] thêm highestMaxHpFoe dự phòng đọc máu Secret Boss
		for _, v in pairs(M.ClientField.views) do -- [THÊM MỚI]
			if type(v) == "table" and v.alive and v.id then -- [THÊM MỚI]
				if v.side == "team" then -- [THÊM MỚI]
					snap.TeamEntityIds[v.id] = true -- [THÊM MỚI]
					if type(v.gr) == "table" then -- [THÊM MỚI]
						for gk, gv in pairs(v.gr) do -- [THÊM MỚI]
							if gv == true then -- [THÊM MỚI]
								table.insert(snap.ReadyGearCasts, { Id = v.id, Item = gk }) -- [THÊM MỚI]
							end -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				elseif v.side == "foe" then -- [THÊM MỚI]
					local hp = tonumber(v.hp) or 0 -- [THÊM MỚI]
					local maxHp = math.max(1, tonumber(v.maxHp) or hp) -- [THÊM MỚI]
					if hp > 0 then -- [THÊM MỚI]
						if v.boss then -- [THÊM MỚI]
							bossFoe = v -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if not highestMaxHpFoe or maxHp > (tonumber(highestMaxHpFoe.maxHp) or 0) then -- [THÊM MỚI]
							highestMaxHpFoe = v -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if not lowestFoe or hp < (tonumber(lowestFoe.hp) or 0) then -- [THÊM MỚI]
							lowestFoe = v -- [THÊM MỚI]
						end -- [THÊM MỚI]
						if (hp / maxHp) <= 0.35 and (not finishFoe or hp < (tonumber(finishFoe.hp) or 0)) then -- [THÊM MỚI]
							finishFoe = v -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local instNow = ScriptStorage.PlayerData.ActiveInstance -- [THÊM MỚI]
		local mainBoss = bossFoe or highestMaxHpFoe -- [SỬA] lưu tỷ lệ máu của Boss/quái trâu nhất trong mọi chế độ (Raid/Story/Rush/Elem/Secret) để tính Cổng Power chính xác khi thua
		if mainBoss then -- [THÊM MỚI]
			local bHp = tonumber(mainBoss.hp) or 0 -- [THÊM MỚI]
			local bMax = math.max(1, tonumber(mainBoss.maxHp) or bHp) -- [THÊM MỚI]
			snap.BossHpRatio = math.clamp(bHp / bMax, 0, 1) -- [THÊM MỚI]
			if instNow ~= "Infinite" then -- [THÊM MỚI] lưu tỷ lệ máu Boss cuối cùng trước lúc ngã xuống cho Cổng Power
				ScriptStorage.Stats.LastActiveBossHpRatio = snap.BossHpRatio -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local foeIdentity = string.lower(
				tostring(mainBoss.name or "")
					.. " "
					.. tostring(mainBoss.key or "")
					.. " "
					.. tostring(mainBoss.kind or "")
					.. " "
					.. tostring(mainBoss.char or "")
			) -- [THÊM MỚI]
			if string.find(foeIdentity, "golden", 1, true) or string.find(foeIdentity, "emperor", 1, true) or string.find(foeIdentity, "secret", 1, true) then -- [THÊM MỚI]
				snap.FieldHasSecretBoss = true -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if instNow == "SecretBoss" or ScriptStorage.Stats.SecretBossActive or snap.FieldHasSecretBoss then -- [THÊM MỚI] lưu tỷ lệ máu thực tế của Secret Boss ngay trước thời điểm đội ngã xuống
				ScriptStorage.Stats.LastSecretBossHpRatio = snap.BossHpRatio -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local inBossMode = (instNow == "Raid" or instNow == "WorldOrGuildBoss" or instNow == "BossRush" or instNow == "ElemRush" or instNow == "SecretBoss") -- [THÊM MỚI]
		local chosenFoe = finishFoe or (inBossMode and bossFoe) or lowestFoe or bossFoe -- [THÊM MỚI] kết liễu ngay quái hấp hối <=35% HP, đua sát thương Boss hoặc tỉa từng quái thấp máu nhất
		if chosenFoe and chosenFoe.id and M.ClientField.focus ~= chosenFoe.id then -- [THÊM MỚI]
			snap.FocusTargetId = chosenFoe.id -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	RunBridgeSection("InventorySummary", function() -- [THÊM MỚI] tổng hợp Inventory hiếm (DIV/SEC/LIM) dạng bảng Lua thuần cho UI V14 & Webhook
		local RAR_ORDER = { DIV = 1, SEC = 2, LIM = 3 } -- [THÊM MỚI]
		local function toRareTag(rar, isLim) -- [THÊM MỚI]
			if isLim then return "LIM" end -- [THÊM MỚI]
			local up = string.upper(tostring(rar or "")) -- [THÊM MỚI]
			if up == "DIVINE" or up == "DIV" then return "DIV" end -- [THÊM MỚI]
			if up == "SECRET" or up == "SEC" then return "SEC" end -- [THÊM MỚI]
			if up == "LIMITED" or up == "LIM" then return "LIM" end -- [THÊM MỚI]
			return nil -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local function pushGrouped(bucketMap, tag, name, qty) -- [THÊM MỚI]
			if not tag or type(name) ~= "string" or #name == 0 then return end -- [THÊM MỚI]
			local k = tag .. "\0" .. name -- [THÊM MỚI]
			local cur = bucketMap[k] -- [THÊM MỚI]
			if cur then -- [THÊM MỚI]
				cur.Count = cur.Count + qty -- [THÊM MỚI]
			else -- [THÊM MỚI]
				bucketMap[k] = { Rarity = tag, Name = name, Count = qty } -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local function finalizeGroup(bucketMap) -- [THÊM MỚI]
			local out = {} -- [THÊM MỚI]
			for _, v in pairs(bucketMap) do -- [THÊM MỚI]
				table.insert(out, v) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			table.sort(out, function(a, b) -- [THÊM MỚI]
				local oa, ob = RAR_ORDER[a.Rarity] or 9, RAR_ORDER[b.Rarity] or 9 -- [THÊM MỚI]
				if oa ~= ob then return oa < ob end -- [THÊM MỚI]
				return a.Name < b.Name -- [THÊM MỚI]
			end) -- [THÊM MỚI]
			return out -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local heroMap, petMap, gearMap = {}, {}, {} -- [THÊM MỚI]
		-- Chỉ đếm thẻ Hero giao dịch được trong túi (BagHeroItems), bỏ tướng đã mở khóa & Bag Cards
		for _, bh in ipairs(ScriptStorage.BagHeroItems or {}) do -- [THÊM MỚI]
			local cnt = math.max(1, math.floor(tonumber(bh.Count) or 1)) -- [THÊM MỚI]
			pushGrouped(heroMap, toRareTag(bh.Rarity, bh.IsLimited == true), tostring(bh.Name or bh.StackKey or ""), cnt) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		for _, p in ipairs(ScriptStorage.OwnedPets or {}) do -- [THÊM MỚI]
			local pTag = toRareTag(p.Rarity, p.IsLimited == true) -- [THÊM MỚI]
			if pTag then -- [THÊM MỚI]
				local pLabel = p.Shiny and (tostring(p.Name) .. " (Shiny)") or tostring(p.Name) -- [THÊM MỚI]
				pushGrouped(petMap, pTag, pLabel, 1) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		for _, g in ipairs(ScriptStorage.OwnedGear or {}) do -- [THÊM MỚI]
			local gTag = toRareTag(g.Rarity, g.RarityIdx == 6) -- [THÊM MỚI]
			if gTag then -- [THÊM MỚI]
				pushGrouped(gearMap, gTag, tostring(g.Name), 1) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		ScriptStorage.InventorySummary = { -- [THÊM MỚI]
			Heroes = finalizeGroup(heroMap), -- [THÊM MỚI]
			Pets = finalizeGroup(petMap), -- [THÊM MỚI]
			Gear = finalizeGroup(gearMap), -- [THÊM MỚI]
		} -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	ScriptStorage.LiveSnapshot = snap
	ScriptStorage.BaselineSnapshotDone = true
	return true
end

-- [SỬA] Đọc trạng thái chiến trường & cửa sổ trực tiếp từ RollBrawl.HUD trên Luồng 2B (KHÔNG bao giờ require Module game!)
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
		-- [SỬA] Xác định chính xác chế độ đang chiến đấu (hỗ trợ cả nút trực tiếp trên HUD lẫn cửa sổ động Pieces.Window Update 4 nằm sâu trong RollBrawl)
		local function isVis(childName)
			local inst = hud:FindFirstChild(childName) or rollBrawl:FindFirstChild(childName, true) -- [SỬA]
			return IsGuiVisible(inst) -- [SỬA]
		end

		if isVis("LeaveStory") then
			pd.ActiveInstance = "Story"
		elseif isVis("LeaveRaid") or isVis("RaidParty") then
			pd.ActiveInstance = "Raid"
		elseif isVis("GiveUpRush") or isVis("RushChoice") or isVis("RushResult") then -- [SỬA] bắt trọn mọi trạng thái Boss Rush kể cả khi bảng BEAST DEFEATED! hiện lên
			pd.ActiveInstance = "BossRush"
		elseif isVis("GiveUpElem") then
			pd.ActiveInstance = "ElemRush"
		elseif isVis("BossGiveUp") then
			pd.ActiveInstance = "WorldOrGuildBoss"
		elseif isVis("DungeonLeave") or isVis("DungeonChoice") then
			pd.ActiveInstance = "Dungeon"
		elseif isVis("GiveUpArena") or isVis("GiveUpDuel") or isVis("SeasonArenaResult") or isVis("ArenaSeasonResult") then -- [SỬA]
			pd.ActiveInstance = "PvP"
		else
			pd.ActiveInstance = "Infinite"
		end

		-- Fallback đọc Gems từ HUD nếu Luồng 2A chưa đồng bộ xong nhịp đầu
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
				end
			end
		end

		-- Đọc WorldBossTimer trên HUD
		local wbBtn = hud:FindFirstChild("WorldBossTimer")
		if wbBtn then
			for _, desc in ipairs(wbBtn:GetDescendants()) do
				if desc:IsA("TextLabel") and #desc.Text > 0 then
					pd.WorldBossTimerText = desc.Text
					break
				end
			end
		end

		-- Fallback đọc 4 thẻ tướng từ HUD.Cards chỉ khi Luồng 2A chưa lấy được PlayerData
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

		-- Đọc nhãn Sóng / Wave hiện tại trên đầu màn hình
		local foundBanner = false
		for _, child in ipairs(hud:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible then
				for _, lbl in ipairs(child:GetDescendants()) do
					if lbl:IsA("TextLabel") and lbl.Visible then
						local t = lbl.Text
						local tUp = string.upper(t) -- [THÊM MỚI]
						if t:find("WAVE %d+") or t:find("Sóng %d+") or tUp:find("SECRET BOSS", 1, true) or tUp:find("GOLDEN SKY", 1, true) or t == "RAID BOSS" or t == "BOSS RUSH" or t:find("STORY") then -- [SỬA]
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
		local bannerUp = string.upper(tostring(pd.WaveBanner or "")) -- [THÊM MỚI]
		if string.find(bannerUp, "SECRET BOSS", 1, true) or string.find(bannerUp, "GOLDEN SKY", 1, true) then -- [SỬA] nhận diện đang đánh Golden Sky Emperor cả khi xuất hiện đầu wave Story lẫn Infinite
			pd.ActiveInstance = "SecretBoss" -- [THÊM MỚI]
			ScriptStorage.Stats.SecretBossActive = true -- [THÊM MỚI]
		elseif ScriptStorage.Stats.SecretBossActive and (os.clock() - (ScriptStorage.Stats.LastSecretBossEngageClock or -9999)) > 8 and not IsGuiVisible(hud:FindFirstChild("Revive")) then -- [THÊM MỚI] tự gỡ cờ khi đã xong trận Secret Boss
			if bannerUp:find("WAVE %d+") or pd.ActiveInstance == "Raid" or pd.ActiveInstance == "BossRush" or pd.ActiveInstance == "ElemRush" or pd.ActiveInstance == "WorldOrGuildBoss" then -- [THÊM MỚI]
				ScriptStorage.Stats.SecretBossActive = false -- [THÊM MỚI]
				ScriptStorage.Stats.LastSecretBossHpRatio = nil -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
end

-- ============================================================================
-- 8. BỘ XỬ LÝ VƯỢT TUTORIAL ACC MỚI & POPUP KHẨN CẤP (Xác minh trực tiếp từ Video!)
-- ============================================================================
-- Trình tự Tutorial thật trong video (00:07 -> 00:27) & ảnh chụp màn hình tiếng Việt của bạn:
--   Bước 1: Hộp thoại "WELCOME..." [LET'S GO!] hoặc "SUMMON YOUR FIRST FIGHTERS!" / "Triệu hồi những anh hùng đầu tiên" -> bấm nút mở Summon
--   Bước 2: Cửa sổ SUMMON FIGHTERS hiện "A FREE x10 SUMMON!" chỉ vào nút x10 (FREE!) -> bấm quay x10 miễn phí đầu tiên
--   Bước 3: Màn mở thẻ 1/10 (TAP FOR NEXT) -> 10 thẻ (TAP TO CLOSE) -> bấm đóng màn mở thẻ
--   Bước 4: Hộp thoại TIP 1/5 .. 5/5 có nút "SKIP TIPS" góc trái dưới (hoặc "NEXT") -> bấm SKIP TIPS nhận ngay +500 GEMS ("TUTORIAL COMPLETE!")
-- Ngoài ra tự động xử lý 3 Popup quan trọng trong quá trình farm:
--   - "A SECRET BOSS APPEARED! GOLDEN SKY EMPEROR" (đếm ngược IGNORE 9s) -> bấm ngay nút đỏ "FIGHT!"
--   - "INFINITE MODE" hướng dẫn -> bấm "GOT IT"
--   - "YOUR TEAM FELL!" khi thua Raid/Boss Rush -> bấm "GIVE UP" (tuyệt đối không bấm REVIVE R$ 49!)
local function FindVisibleButtonByKeywords(root, keywords)
	if not root or not IsGuiVisible(root) then -- [SỬA] bỏ qua ngay nếu khung gốc đang ẩn
		return nil, nil
	end
	for _, desc in ipairs(root:GetDescendants()) do
		-- [SỬA] Bỏ qua khung nền cửa sổ UIKit.window (TextButton có Attribute Window=true hoặc chứa GuiButton con) để luôn bắt trúng nút bấm thật!
		local hasChildButton = false
		if desc:IsA("GuiButton") and desc:GetAttribute("Window") ~= true and IsGuiVisible(desc) then -- [SỬA] kiểm tra hiển thị thực tế tới ScreenGui
			for _, ch in ipairs(desc:GetDescendants()) do
				if ch:IsA("GuiButton") and IsGuiVisible(ch) then -- [SỬA]
					hasChildButton = true
					break
				end
			end
		end
		if desc:IsA("GuiButton") and desc:GetAttribute("Window") ~= true and (not hasChildButton) and IsGuiVisible(desc) and desc.AbsoluteSize.X >= 20 and desc.AbsoluteSize.Y >= 16 then -- [SỬA]
			local combined = string.lower(desc.Name .. " " .. (desc:IsA("TextButton") and desc.Text or ""))
			for _, sub in ipairs(desc:GetDescendants()) do
				if sub:IsA("TextLabel") and IsGuiVisible(sub) and #sub.Text > 0 then -- [SỬA]
					combined = combined .. " " .. string.lower(sub.Text)
				end
			end
			for _, kw in ipairs(keywords) do
				if string.find(combined, kw, 1, true) then
					-- Tuyệt đối bỏ qua mọi nút có ký hiệu Robux R$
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
	if not root or not IsGuiVisible(root) then -- [SỬA] không quét cây con của cửa sổ đang ẩn
		return false, nil -- [SỬA]
	end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then -- [SỬA] phải hiển thị thực tế trên màn hình mới khớp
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

	local function findModal(name) -- [THÊM MỚI] tìm cửa sổ trên HUD trước, dự phòng quét đệ quy RollBrawl cho Pieces.Window động ở Update 4
		return (hud and hud:FindFirstChild(name)) or (rollBrawl and rollBrawl:FindFirstChild(name, true)) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local function isHudVisible(name)
		local inst = findModal(name) -- [SỬA]
		return IsGuiVisible(inst) -- [SỬA] kiểm tra hiển thị thực tế tới ScreenGui
	end

	-- [THÊM MỚI] [ƯU TIÊN TUYỆT ĐỐI] Vượt Tutorial acc mới trực tiếp qua Remote chuẩn (tut: 0 -> "pull", tut: 1 -> "done")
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

	-- [POPUP KHẨN CẤP 1] Secret Boss "GOLDEN SKY EMPEROR" (cố định vào đánh ngay lập tức 0ms không chờ thời gian!)
	do -- [SỬA] cố định luôn tự đánh Secret Boss ngay khi xuất hiện
		local hasSecretPopup = isHudVisible("SecretOffer") or FindTextInGui(rollBrawl, { "golden sky emperor", "secret boss appeared" })
		pd.SecretBossModalOpen = hasSecretPopup
		if hasSecretPopup then
			ScriptStorage.Stats.SecretBossActive = true -- [THÊM MỚI] đánh dấu phiên giao chiến Secret Boss để theo dõi ngưỡng < 30% máu
			ScriptStorage.Stats.LastSecretBossEngageClock = os.clock() -- [THÊM MỚI]
			ScriptStorage.Stats.LastSecretBossHpRatio = 1.0 -- [THÊM MỚI]
			SetTask("Secret Boss Golden Sky Emperor appeared -> Instant FIGHT!", "SecretBoss", "Drops: Golden Dragon Cannon (Divine) & Mantle") -- [SỬA]
			InvokeGameAction("SecretBossAction", "fight") -- [THÊM MỚI] gọi thẳng Remotes.Secret:InvokeServer("fight") ngay lập tức
			local secretWin = findModal("SecretOffer") -- [SỬA]
			local fightBtn = FindVisibleButtonByKeywords(secretWin or rollBrawl, { "fight!", "chiến đấu" }) -- [SỬA]
			if fightBtn then
				TriggerGuiButton(fightBtn)
			end
			ScriptStorage.Stats.SecretBossFights = ScriptStorage.Stats.SecretBossFights + 1
			task.wait(0.15) -- [SỬA] giảm chờ tối thiểu để không trễ nhịp chuyển trận
			return true
		end
	end

	-- [POPUP KHẨN CẤP 2] Khi đội hình ngã xuống ("YOUR TEAM FELL!" / HUD.Revive):
	--   - Có sẵn Revive Token miễn phí (>0) VÀ đang đánh Secret Boss còn < 30% máu -> dùng Token hồi sinh dứt điểm Boss (tuyệt đối không dùng Robux)
	--   - Không có Token hoặc các trường hợp khác -> Give Up ngay và xử lý hồi chiêu đúng chế độ để Kaitun chạy tiếp nhiệm vụ cần làm!
	local reviveWin = findModal("Revive") -- [SỬA] bắt chuẩn cửa sổ Pieces.Window("Revive") của Update 4
	local hasFellPopup = IsGuiVisible(reviveWin) -- [SỬA] kiểm tra trực tiếp HUD.Revive đang hiển thị (không quét chữ ẩn hay trùng chữ với GuildBossResult)
	pd.TeamFellModalOpen = hasFellPopup
	if hasFellPopup then
		local freeTokens = (snap and tonumber(snap.ReviveTokens)) or 0 -- [THÊM MỚI]
		local inSecretBoss = (pd.ActiveInstance == "SecretBoss")
			or (ScriptStorage.Stats.SecretBossActive == true and (os.clock() - (ScriptStorage.Stats.LastSecretBossEngageClock or -9999)) < 180)
			or (snap and snap.FieldHasSecretBoss == true)
			or FindTextInGui(hud, { "secret boss", "golden sky emperor" }) -- [THÊM MỚI]
		local sbHpRatio = nil -- [THÊM MỚI]
		if inSecretBoss then -- [THÊM MỚI]
			if snap and (snap.FieldHasSecretBoss or pd.ActiveInstance == "SecretBoss" or ScriptStorage.Stats.SecretBossActive) and type(snap.BossHpRatio) == "number" then -- [THÊM MỚI]
				sbHpRatio = snap.BossHpRatio -- [THÊM MỚI]
			else -- [THÊM MỚI]
				sbHpRatio = ScriptStorage.Stats.LastSecretBossHpRatio -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]

		if freeTokens > 0 and inSecretBoss and type(sbHpRatio) == "number" and sbHpRatio > 0 and sbHpRatio < 0.30 then -- [THÊM MỚI] chỉ dùng Token miễn phí khi Secret Boss còn < 30% máu
			SetTask(
				string.format("Secret Boss at %d%% HP (<30%%) -> Using Free Revive Token (%d left)!", math.floor(sbHpRatio * 100 + 0.5), freeTokens), -- [THÊM MỚI]
				"SecretBoss", -- [THÊM MỚI]
				"Calling Remotes.Revive('token') to finish Golden Sky Emperor" -- [THÊM MỚI]
			) -- [THÊM MỚI]
			local tokenBtn = FindVisibleButtonByKeywords(reviveWin, { "token" }) -- [THÊM MỚI] FindVisibleButtonByKeywords tự chặn mọi nút có R$ / Robux / Paid
			if tokenBtn then -- [THÊM MỚI]
				TriggerGuiButton(tokenBtn) -- [THÊM MỚI]
				task.wait(0.35) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if IsGuiVisible(reviveWin) then -- [THÊM MỚI]
				InvokeGameAction("ReviveAction", "token") -- [THÊM MỚI]
				task.wait(0.25) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return true -- [THÊM MỚI]
		end -- [THÊM MỚI]

		do -- [THÊM MỚI] tăng Losses khi Revive (chống đếm trùng 2s với bảng Result)
			local nowLoss = os.clock() -- [THÊM MỚI]
			if (nowLoss - (ScriptStorage.Stats.LastLossClock or -9999)) >= 2.0 then -- [THÊM MỚI]
				ScriptStorage.Stats.LastLossClock = nowLoss -- [THÊM MỚI]
				ScriptStorage.Stats.Losses = (ScriptStorage.Stats.Losses or 0) + 1 -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local fellInst = pd.ActiveInstance -- [THÊM MỚI] phân loại đúng chế độ vừa thua để đặt Cổng Power chính xác (KHÔNG khóa cứng theo phút!)
		local bossHpLeft = (snap and type(snap.BossHpRatio) == "number" and snap.BossHpRatio) or ScriptStorage.Stats.LastActiveBossHpRatio -- [THÊM MỚI]
		local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig -- [THÊM MỚI]
		if inSecretBoss then -- [THÊM MỚI] thua Secret Boss -> không khóa oan Raid/Story, thoát ra chạy tiếp chu trình Kaitun ngay
			ScriptStorage.Stats.SecretBossActive = false -- [THÊM MỚI]
			ScriptStorage.Stats.LastSecretBossHpRatio = nil -- [THÊM MỚI]
			SetTask("Team fell vs Secret Boss -> Instant GIVE UP & resuming Kaitun tasks", "Recovery", "No free token or Boss HP >= 30%") -- [THÊM MỚI]
		elseif fellInst == "Story" then -- [SỬA] đặt Cổng Power riêng cho đúng màn Story vừa thua (mở ngay khi đủ RequiredPower, không khóa 90s!)
			RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig) -- [SỬA]
			SetTask("Team fell in Story push -> PowerGate set & farming cleared stages/Raids", "Recovery", "Instant fallback (no fixed timer)") -- [SỬA]
		elseif fellInst == "Raid" then -- [SỬA] đặt Cổng Power riêng cho đúng cặp Boss:Diff vừa thua -> 0s lùi bậc thấp hơn hoặc farm Power!
			local fBk = ScriptStorage.Stats.ActiveRaidBossKey or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.BossKey) -- [THÊM MỚI]
			local fDf = ScriptStorage.Stats.ActiveRaidDiffId or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.DiffId) -- [THÊM MỚI]
			if fBk and fDf then -- [THÊM MỚI]
				RecordTargetPowerGate("raid:" .. tostring(fBk) .. ":" .. tostring(fDf), pd.Power, bossHpLeft, curSig) -- [SỬA]
			end -- [THÊM MỚI]
			SetTask("Raid tier too tough -> PowerGate set & downshifting immediately", "Recovery", "Resumes automatically once Power grows") -- [SỬA]
		elseif fellInst == "ElemRush" then -- [SỬA] đặt Cổng Power riêng cho đúng Boss hệ đó (không khóa lây Boss hệ khác!)
			RecordTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey, pd.Power, bossHpLeft, curSig) -- [SỬA]
			SetTask("Team fell in Elemental Rush -> PowerGate set for this Boss only", "Recovery", "Resumes automatically once Power grows") -- [SỬA]
		elseif fellInst == "BossRush" or fellInst == "Dungeon" then -- [SỬA]
			RecordTargetPowerGate((fellInst == "BossRush") and "rush:bijuu" or "dungeon:active", pd.Power, bossHpLeft, curSig) -- [SỬA]
			SetTask("Team fell in " .. tostring(fellInst) .. " -> PowerGate set & farming Power", "Recovery", "Resumes automatically once Power grows") -- [SỬA]
		else -- [THÊM MỚI]
			SetTask("Team fell -> Instant GIVE UP & continuing Kaitun routing", "Recovery", "Returning to active Kaitun cycle") -- [THÊM MỚI]
		end -- [THÊM MỚI]
		ScriptStorage.Stats.LastActiveBossHpRatio = nil -- [THÊM MỚI]
		local giveUpBtn = reviveWin:FindFirstChild("ReviveGiveUp", true) or FindVisibleButtonByKeywords(reviveWin, { "give up", "từ bỏ" }) -- [SỬA] ưu tiên đúng nút ReviveGiveUp của Client.ReviveUI để reset luôn biến đếm ngược u39
		if giveUpBtn then
			TriggerGuiButton(giveUpBtn)
			task.wait(0.35) -- [SỬA] chờ callback giveUp() của game gọi Remote và ẩn khung
		end
		if IsGuiVisible(reviveWin) then -- [SỬA] lớp dự phòng nếu executor không kích hoạt được signal
			InvokeGameAction("ReviveAction", "giveup") -- [SỬA]
			task.wait(0.15) -- [THÊM MỚI]
			pcall(function()
				reviveWin.Visible = false
			end)
		end
		task.wait(0.2) -- [SỬA]
		return true
	end

	-- [SỬA] [POPUP KHẨN CẤP 3] Bảng chọn giữa các Vĩ Thú trong Tailed Beast Rush (RushChoice -> gọi thẳng Remote Rush('continue'|'quit') trước để chốt tức thì, không bao giờ đứng kẹt hay mất Gems!)
	local rushFrame = findModal("RushChoice") -- [SỬA] tìm đệ quy trên RollBrawl cho cửa sổ động Pieces.Window("RushChoice")
	if IsGuiVisible(rushFrame) then -- [SỬA]
		local nextRecPower = 0
		if rushFrame then
			for _, desc in ipairs(rushFrame:GetDescendants()) do
				if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then -- [SỬA]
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
		local safeToContinue = (nextRecPower > 0 and pd.Power >= (nextRecPower * 0.88))
			or (nextRecPower == 0 and pd.Power >= math.max(55000, Config.Combat.MinPowerForBeastRush))
		local rushCmd = safeToContinue and "continue" or "quit" -- [THÊM MỚI]
		if safeToContinue then
			SetTask("Beast Rush Choice -> Team Power sufficient, continuing to next Beast!", "BeastRush", "Calling Remotes.Rush('continue')")
		else
			SetTask("Beast Rush Choice -> Next Beast too strong, banking 100% Gems!", "BeastRush", "Calling Remotes.Rush('quit')")
		end
		ScriptStorage.Stats.LastBeastRushAttempt = os.clock() -- [THÊM MỚI] chống gọi đè Rush('start') trong lúc đang chuyển Boss / rút lui giữ Gems
		local okRc, resRc = InvokeGameAction("RushAction", rushCmd) -- [SỬA] gọi thẳng Remote chuẩn Screens.BossRushUI:L1084/L1103 trước (không phụ thuộc click UI)
		task.wait(0.25) -- [SỬA]
		if IsGuiVisible(rushFrame) then -- [SỬA] nếu khung UI chưa tự đóng thì kích hoạt nút CONTINUE! / QUIT & BANK hoặc ẩn khung
			local rushBtn = FindVisibleButtonByKeywords(rushFrame, { rushCmd }) -- [THÊM MỚI]
			if rushBtn then -- [THÊM MỚI]
				TriggerGuiButton(rushBtn) -- [THÊM MỚI]
				task.wait(0.35) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if okRc and type(resRc) == "table" and resRc.ok == true and IsGuiVisible(rushFrame) then -- [THÊM MỚI]
				pcall(function() rushFrame.Visible = false end) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		task.wait(0.2) -- [SỬA]
		return true
	end

	-- [THÊM MỚI] Hàm vào Solo Raid chuẩn xác cho cả Krampus ("soloWinter") lẫn Raid thường ("create") — xác minh V6D RaidUI:L4603
	local function startSoloRaidQuick(bossKey, diffId) -- [THÊM MỚI]
		local cmd = (bossKey == "krampus") and "soloWinter" or "create" -- [THÊM MỚI]
		local okCr, resCr = InvokeGameAction("RaidAction", cmd, diffId, bossKey) -- [THÊM MỚI]
		if okCr and type(resCr) == "table" and resCr.ok == true then -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
			InvokeGameAction("RaidAction", "start") -- [THÊM MỚI]
			return true -- [THÊM MỚI]
		end -- [THÊM MỚI]
		return false -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [SỬA] [POPUP KHẨN CẤP 4] Tự dọn các màn hình tổng kết thắng/thua (dùng Cổng Power thông minh thay mọi khóa cứng 90s/300s/600s)
	local function handleResultWindow(winName, remoteKey, remoteArg, failKind) -- [SỬA]
		local win = findModal(winName) -- [SỬA] tìm đệ quy trên RollBrawl cho Pieces.Window động ở Update 4
		if not IsGuiVisible(win) then -- [SỬA]
			return false
		end
		ScriptStorage.Stats.SecretBossActive = false -- [THÊM MỚI] dọn sạch cờ Secret Boss khi bất kỳ bảng kết quả trận nào hiện ra
		ScriptStorage.Stats.LastSecretBossHpRatio = nil -- [THÊM MỚI]
		-- [SỬA] Đọc đúng tiêu đề ribbon.Label / ResTitle thay vì quét toàn khung (tránh bắt nhầm chữ "DEFEATED" trên thanh máu Boss của ElemResult khi thắng)
		local ribbon = win:FindFirstChild("ribbon", true) -- [THÊM MỚI]
		local titleLbl = (ribbon and ribbon:FindFirstChild("Label")) or win:FindFirstChild("ResTitle", true) -- [THÊM MỚI]
		local titleLow = (titleLbl and titleLbl:IsA("TextLabel") and string.lower(titleLbl.Text)) or "" -- [THÊM MỚI]
		local isDefeat = (string.find(titleLow, "defeat", 1, true) ~= nil) -- [SỬA]
			or (string.find(titleLow, "lost", 1, true) ~= nil) -- [THÊM MỚI]
			or (string.find(titleLow, "failed", 1, true) ~= nil) -- [THÊM MỚI]
			or (winName ~= "GuildBossResult" and string.find(titleLow, "fell", 1, true) ~= nil) -- [THÊM MỚI]
			or (string.find(titleLow, "thất bại", 1, true) ~= nil) -- [THÊM MỚI]
		local bossHpLeft = ScriptStorage.Stats.LastActiveBossHpRatio -- [THÊM MỚI]
		if isDefeat and bossHpLeft == nil then -- [THÊM MỚI] đọc thêm "% HP LEFT" từ RaidResult nếu cần
			for _, desc in ipairs(win:GetDescendants()) do -- [THÊM MỚI]
				if desc:IsA("TextLabel") and IsGuiVisible(desc) and #desc.Text > 0 then -- [THÊM MỚI]
					local pctStr = desc.Text:match("(%d+)%%%s*[Hh][Pp]%s*[Ll][Ee][Ff][Tt]") -- [THÊM MỚI]
					if pctStr and tonumber(pctStr) then -- [THÊM MỚI]
						bossHpLeft = math.clamp(tonumber(pctStr) / 100, 0.01, 1.0) -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		ScriptStorage.Stats.LastActiveBossHpRatio = nil -- [THÊM MỚI]
		local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig -- [THÊM MỚI]
		-- [SỬA] Quyết định trong 0s ngay khi bảng tổng kết vừa hiện (không khóa cứng theo phút, ưu tiên Krampus Blizzard / Daily+Reserve):
		local modeNow = Config.Combat.Mode -- [THÊM MỚI]
		if winName == "GuildBossResult" then -- [THÊM MỚI] vừa xong 1 lượt Guild Boss -> quét lại view ngay để đánh nốt lượt còn lại trong ngày
			ScriptStorage.Stats.LastGuildTavernCheck = 0 -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if not isDefeat then -- [THÊM MỚI] xóa Cổng Power & tăng Wins ngay khi đánh thắng thực tế
			local nowWin = os.clock() -- [THÊM MỚI]
			if (nowWin - (ScriptStorage.Stats.LastWinClock or -9999)) >= 0.8 then -- [THÊM MỚI]
				ScriptStorage.Stats.LastWinClock = nowWin -- [THÊM MỚI]
				ScriptStorage.Stats.Wins = (ScriptStorage.Stats.Wins or 0) + 1 -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if winName == "RaidResult" and ScriptStorage.Stats.ActiveRaidBossKey and ScriptStorage.Stats.ActiveRaidDiffId then -- [THÊM MỚI]
				local clearedKey = tostring(ScriptStorage.Stats.ActiveRaidBossKey) .. ":" .. tostring(ScriptStorage.Stats.ActiveRaidDiffId) -- [THÊM MỚI]
				ScriptStorage.Stats.ClearedRaidTiers[clearedKey] = true -- [THÊM MỚI]
				ClearTargetPowerGate("raid:" .. clearedKey) -- [SỬA]
			elseif winName == "StoryResult" then -- [THÊM MỚI]
				ClearTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey) -- [THÊM MỚI]
			elseif winName == "ElemResult" then -- [THÊM MỚI]
				ClearTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey) -- [THÊM MỚI]
			elseif winName == "RushResult" then -- [THÊM MỚI]
				ClearTargetPowerGate("rush:bijuu") -- [THÊM MỚI]
			end -- [THÊM MỚI]
		else -- [THÊM MỚI] tăng Losses (chống đếm trùng 2s với Revive)
			local nowLoss = os.clock() -- [THÊM MỚI]
			if (nowLoss - (ScriptStorage.Stats.LastLossClock or -9999)) >= 2.0 then -- [THÊM MỚI]
				ScriptStorage.Stats.LastLossClock = nowLoss -- [THÊM MỚI]
				ScriptStorage.Stats.Losses = (ScriptStorage.Stats.Losses or 0) + 1 -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [SỬA]
		local rushGated = IsTargetPowerGated("rush:bijuu", pd.Power, curSig) -- [THÊM MỚI]
		local hasUrgentEvent = snap and ( -- [SỬA] dùng Cổng Power độc lập cho từng mục tiêu thay vì khóa cứng 5 phút; chỉ rẽ ra khi đã XONG ván hiện tại (không bao giờ cắt ngang trận!)
			(Config.Combat.PrioritizeWorldBoss and snap.WorldBossUp and not ScriptStorage.Stats.WorldBossDead)
			or ScriptStorage.Stats.GuildBossReady -- [SỬA] rẽ ra đánh Guild Boss ngay khi kết thúc ván Story/Raid hiện tại
			or (snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight == true) -- [THÊM MỚI] rẽ ra đánh Season Arena khi đã xong ván hiện tại & chưa đủ điểm Arena Shop
			or ((not rushGated) and (snap.NextStoryTarget == nil) and Config.Combat.PrioritizeTailedBeastRush and (snap.RushRestLeft or 0) <= 0 and pd.Power >= Config.Combat.MinPowerForBeastRush) -- [SỬA] ưu tiên đẩy hết Story màn mới trước rồi mới rẽ sang Boss Rush
			or (Config.Combat.AutoElementalRush and snap.ElemRushTarget ~= nil) -- [SỬA] ElemRushTarget đã tự lọc Cổng Power riêng cho từng Boss
		) -- [THÊM MỚI]
		local raidEligible = snap and modeNow ~= "Story" and modeNow ~= "Infinite" -- [SỬA] bỏ khóa cứng 5 phút LastRaidFailClock
			and pd.Level >= Config.Combat.MinLevelForRaidPivot and pd.Power >= Config.Combat.MinPowerForRaid and snap.OptimalRaidPlan ~= nil -- [THÊM MỚI]
		local pxWantsWaves = (snap and snap.Pixelmas and snap.Pixelmas.NeedsWavesQuest == true) -- [THÊM MỚI]
		local urgentKrampusNow = raidEligible and (snap.OptimalRaidPlan.UrgentPixelmas == true) and (not pxWantsWaves) -- [THÊM MỚI]
		-- [THÊM MỚI] CHỈ khi đã đánh XONG ván Story/Raid hiện tại (hiện bảng kết quả giữa 2 ván, KHÔNG bao giờ ngắt dở trận!): nếu kho vừa có tướng mạnh hơn thì thoát ra Infinite 0.25s để SetTeam đổi tướng mới rồi vào thẳng màn tiếp theo ngay!
		local needBetweenMatchTeamSwap = Config.TeamAndHeroes.AutoEquipBestTeam and snap and snap.NeedTeamUpdate and #snap.BestTeam4 > 0 -- [THÊM MỚI]

		if winName == "StoryResult" and modeNow ~= "Infinite" and not hasUrgentEvent and not needBetweenMatchTeamSwap and snap then -- [SỬA]
			if isDefeat then -- [SỬA] thua màn mới -> đặt Cổng Power riêng cho đúng màn đó & lùi ngay về farm màn Story cao nhất đã thắng trong 0s!
				RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig) -- [SỬA]
				local fb = snap.BestReplayStoryTarget -- [THÊM MỚI]
				if fb and (modeNow ~= "Raid" or not raidEligible) and (not urgentKrampusNow) then -- [SỬA]
					ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(fb.Stage) .. ":" .. tostring(fb.DiffId) -- [THÊM MỚI]
					ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(fb.Stage), fb.DiffName) -- [THÊM MỚI]
					SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", "PowerGate set on failed stage") -- [SỬA]
					local okFb, resFb = InvokeGameAction("StoryAction", "start", fb.Stage, fb.DiffId) -- [THÊM MỚI]
					if okFb and type(resFb) == "table" and resFb.ok == true then -- [THÊM MỚI]
						pcall(function() win.Visible = false end) -- [THÊM MỚI]
						task.wait(0.2) -- [THÊM MỚI]
						return true -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			else -- [THÊM MỚI] thắng Story -> nếu Krampus đang ưu tiên (Blizzard hoặc gom Shards Daily/Ngày mai) thì rẽ thẳng sang Krampus ngay!
				local pushTarget = snap.NextStoryTarget -- [SỬA] NextStoryTarget đã tự lọc bằng Cổng Power (không cần khóa cứng 90s!)
				if (urgentKrampusNow and not pushTarget) or (raidEligible and (modeNow == "Raid" or ((not pushTarget) and (snap.OptimalRaidPlan.UrgentMedal or ScriptStorage.Stats.HybridPhaseRuns >= 2)))) then -- [SỬA] đẩy sạch Story màn mới trước khi rẽ Krampus/Raid
					ScriptStorage.Stats.HybridModePhase = "Raid" -- [THÊM MỚI]
					ScriptStorage.Stats.HybridPhaseRuns = 0 -- [THÊM MỚI]
				else -- [THÊM MỚI]
					local stNext = pushTarget or snap.BestReplayStoryTarget -- [THÊM MỚI]
					if stNext then -- [THÊM MỚI]
						if stNext.IsReplay then -- [THÊM MỚI]
							ScriptStorage.Stats.HybridModePhase = "Story" -- [THÊM MỚI]
							ScriptStorage.Stats.HybridPhaseRuns = (ScriptStorage.Stats.HybridPhaseRuns or 0) + 1 -- [THÊM MỚI]
						else -- [THÊM MỚI]
							ScriptStorage.Stats.HybridPhaseRuns = 0 -- [THÊM MỚI]
						end -- [THÊM MỚI]
						ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(stNext.Stage) .. ":" .. tostring(stNext.DiffId) -- [THÊM MỚI]
						ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(stNext.Stage), stNext.DiffName) -- [THÊM MỚI]
						SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", "0s Story transition") -- [SỬA]
						local okSt, resSt = InvokeGameAction("StoryAction", "start", stNext.Stage, stNext.DiffId) -- [THÊM MỚI]
						if okSt and type(resSt) == "table" and resSt.ok == true then -- [THÊM MỚI]
							pcall(function() win.Visible = false end) -- [THÊM MỚI]
							task.wait(0.2) -- [THÊM MỚI]
							return true -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		elseif (not isDefeat) and winName == "RaidResult" and not hasUrgentEvent and not needBetweenMatchTeamSwap and raidEligible and snap then -- [SỬA] nhường 0.25s đổi tướng mới giữa 2 ván Raid nếu kho vừa nổ tướng xịn hơn
			local rp = snap.OptimalRaidPlan -- [THÊM MỚI]
			local keepKrampusPriority = (rp.UrgentPixelmas == true) and (not pxWantsWaves) -- [THÊM MỚI] giữ mạch đánh Krampus liên tục khi đang cày Blizzard hoặc gom Shards Daily+Ngày mai
			local hasNewStoryPush = (modeNow == "All") and (snap.NextStoryTarget ~= nil) -- [SỬA] ưu tiên đẩy hết màn Story mới đủ Power trước khi nối tiếp Raid/Krampus
			local switchToStoryBatch = (not keepKrampusPriority) and (modeNow == "All") and (not rp.UrgentMedal) and (snap.BestReplayStoryTarget ~= nil) and (ScriptStorage.Stats.HybridPhaseRuns >= 2) -- [SỬA]
			if hasNewStoryPush or switchToStoryBatch or pxWantsWaves then -- [SỬA]
				ScriptStorage.Stats.HybridModePhase = "Story" -- [THÊM MỚI]
				ScriptStorage.Stats.HybridPhaseRuns = 0 -- [THÊM MỚI]
			else -- [THÊM MỚI] vào thẳng ván Solo Raid tiếp theo trong 0s (dùng đúng "soloWinter" cho Krampus!)
				ScriptStorage.Stats.HybridModePhase = "Raid" -- [THÊM MỚI]
				ScriptStorage.Stats.HybridPhaseRuns = (ScriptStorage.Stats.HybridPhaseRuns or 0) + 1 -- [THÊM MỚI]
				ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey -- [THÊM MỚI]
				ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId -- [THÊM MỚI]
				ScriptStorage.Stats.ActiveTaskLabel = string.format("%s • %s [%s]", (rp.BossKey == "krampus") and "Pixelmas Raid" or "Raid Boss", rp.BossName, rp.DiffName) -- [THÊM MỚI]
				SetTask(ScriptStorage.Stats.ActiveTaskLabel, "RaidController", "0s Raid transition") -- [SỬA]
				InvokeGameAction("RaidAction", "back") -- [THÊM MỚI]
				if startSoloRaidQuick(rp.BossKey, rp.DiffId) then -- [SỬA]
					pcall(function() win.Visible = false end) -- [THÊM MỚI]
					task.wait(0.2) -- [THÊM MỚI]
					return true -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if isDefeat then
			if failKind == "story" then -- [SỬA] đặt Cổng Power riêng cho màn Story vừa thua
				RecordTargetPowerGate(ScriptStorage.Stats.ActiveStoryKey, pd.Power, bossHpLeft, curSig) -- [SỬA]
			elseif failKind == "raid" then -- [SỬA]
				if winName == "RaidResult" then -- [SỬA] đặt Cổng Power riêng cho cặp Boss:Diff vừa thua -> 0s lùi bậc thấp hơn hoặc farm Power!
					local fBk = ScriptStorage.Stats.ActiveRaidBossKey or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.BossKey) -- [THÊM MỚI]
					local fDf = ScriptStorage.Stats.ActiveRaidDiffId or (snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.DiffId) -- [THÊM MỚI]
					if fBk and fDf then -- [THÊM MỚI]
						RecordTargetPowerGate("raid:" .. tostring(fBk) .. ":" .. tostring(fDf), pd.Power, bossHpLeft, curSig) -- [SỬA]
					end -- [THÊM MỚI]
				elseif winName == "ElemResult" then -- [THÊM MỚI]
					RecordTargetPowerGate(ScriptStorage.Stats.ActiveElemBossKey, pd.Power, bossHpLeft, curSig) -- [THÊM MỚI]
				elseif winName == "RushResult" then -- [THÊM MỚI]
					RecordTargetPowerGate("rush:bijuu", pd.Power, bossHpLeft, curSig) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end
			SetTask("Defeated on " .. winName .. " -> PowerGate set & returning to Infinite", "Recovery", "Exiting " .. winName) -- [SỬA]
		else -- [THÊM MỚI]
			SetTask("Closing completed " .. winName .. " -> Returning to Infinite", "PopupCleaner", "Exiting " .. winName) -- [THÊM MỚI]
		end
		local exitBtn = FindVisibleButtonByKeywords(win, { "infinite", "vô tận", "leave", "back" }) -- [SỬA] hỗ trợ cả BossBack ("BACK") của GuildBossResult và ResLeave ("LEAVE") của DungeonResult
		local closeBtn = win:FindFirstChild("Close", true) -- [THÊM MỚI] trong StoryUI/BossRushUI/ElemRushUI, nút Close tự gọi call("leave") và ẩn cửa sổ
		if exitBtn then -- [SỬA]
			TriggerGuiButton(exitBtn)
			task.wait(0.4) -- [THÊM MỚI]
		elseif IsGuiVisible(closeBtn) then -- [THÊM MỚI]
			TriggerGuiButton(closeBtn) -- [THÊM MỚI]
			task.wait(0.4) -- [THÊM MỚI]
		end
		if IsGuiVisible(win) then -- [SỬA] dự phòng gọi thẳng Remote và ẩn khung (không Destroy vì các khung Result được tái sử dụng)
			if remoteKey then
				InvokeGameAction(remoteKey, remoteArg)
			end
			task.wait(0.15)
			if IsGuiVisible(win) then -- [SỬA]
				pcall(function()
					win.Visible = false
				end)
			end
		end
		if needBetweenMatchTeamSwap and snap and #snap.BestTeam4 > 0 then -- [THÊM MỚI] vừa kết thúc ván và ra Infinite -> đổi ngay tướng mạnh mới trong 0.25s trước khi vào ván tiếp theo
			task.wait(0.25) -- [THÊM MỚI]
			SetTask(string.format("Swapping in Stronger %d-Hero Squad between matches...", #snap.BestTeam4), "TeamBuilder", "Calling Remotes.SetTeam() after stage clear") -- [THÊM MỚI]
			InvokeGameAction("SetTeam", snap.BestTeam4) -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
			return true -- [THÊM MỚI]
		end -- [THÊM MỚI]
		task.wait(0.25) -- [SỬA]
		return true
	end

	if handleResultWindow("StoryResult", "StoryAction", "leave", "story") then -- [SỬA]
		return true
	end
	if handleResultWindow("RushResult", "RushAction", "leave", "raid") then -- [SỬA]
		return true
	end
	if handleResultWindow("ElemResult", "ElemRushAction", "leave", "raid") then -- [SỬA]
		return true
	end
	if handleResultWindow("RaidResult", "RaidAction", "back", "raid") then -- [SỬA]
		return true
	end
	if handleResultWindow("GuildBossResult", "Guild", "bossquit", nil) then -- [SỬA] truyền đúng lệnh bossquit dự phòng theo Client.GuildUI:6580
		return true
	end
	if handleResultWindow("DungeonResult", "DungeonAction", "leave", "raid") then -- [THÊM MỚI]
		return true
	end
	if handleResultWindow("ArenaResult", "ArenaAction", "leave", nil) then -- [THÊM MỚI]
		return true
	end
	if handleResultWindow("SeasonArenaResult", "ArenaSeason", "leave", nil) or handleResultWindow("ArenaSeasonResult", "ArenaSeason", "leave", nil) then -- [THÊM MỚI] thoát bảng tổng kết Season Arena Update 4 (Screens.ArenaSeasonUI:L0330)
		return true -- [THÊM MỚI]
	end -- [THÊM MỚI]
	if rollBrawl then -- [THÊM MỚI] dự phòng quét bất kỳ khung *Arena*Result động nào đang mở của ArenaSeasonUI
		for _, desc in ipairs(rollBrawl:GetDescendants()) do -- [THÊM MỚI]
			if desc:IsA("GuiObject") and desc.Visible then -- [THÊM MỚI]
				local lowN = string.lower(desc.Name) -- [THÊM MỚI]
				if lowN:find("arena", 1, true) and lowN:find("result", 1, true) and IsGuiVisible(desc) then -- [THÊM MỚI]
					if handleResultWindow(desc.Name, "ArenaSeason", "leave", nil) then -- [THÊM MỚI]
						return true -- [THÊM MỚI]
					end -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	if handleResultWindow("DuelResult", nil, nil, nil) then -- [THÊM MỚI]
		return true
	end

	-- [SỬA] [POPUP KHẨN CẤP 5] Hộp thoại giới thiệu "INFINITE MODE" (HUD.InfiniteTip / nút TipOk "GOT IT") -> Đóng triệt để chống đứng yên!
	local infTipWin = findModal("InfiniteTip") -- [SỬA]
	local infTipVisible = IsGuiVisible(infTipWin) -- [SỬA] kiểm tra trực tiếp cửa sổ HUD.InfiniteTip thực tế
	if infTipVisible and (os.clock() - ScriptStorage.Stats.LastInfiniteTipDismiss) >= 1.5 then
		ScriptStorage.Stats.LastInfiniteTipDismiss = os.clock()
		SetTask("Dismissing INFINITE MODE tip popup (GOT IT)...", "PopupCleaner", "Sending tipInf=true & closing InfiniteTip")
		InvokeGameAction("SettingEvent", "opt", { "tipInf", true }) -- [SỬA] gói vào bảng {key, val} khớp Screens.MoreUI:L0415
		if infTipWin then
			local tipOk = infTipWin:FindFirstChild("TipOk", true) or FindVisibleButtonByKeywords(infTipWin, { "got it", "đã hiểu" }) -- [SỬA]
			if IsGuiVisible(tipOk) then -- [SỬA]
				TriggerGuiButton(tipOk)
				task.wait(0.3) -- [THÊM MỚI]
			end
			local tipClose = infTipWin:FindFirstChild("Close", true)
			if IsGuiVisible(infTipWin) and IsGuiVisible(tipClose) then -- [SỬA]
				TriggerGuiButton(tipClose)
				task.wait(0.2) -- [THÊM MỚI]
			end
		end
		if IsGuiVisible(infTipWin) then -- [SỬA]
			pcall(function()
				infTipWin.Visible = false
			end)
		end
		InvokeGameAction("SettingEvent", "hold", false)
		return true
	end

	-- [SỬA] [POPUP KHẨN CẤP 6] Bảng nhận quà Offline "WELCOME BACK!" (cố định luôn tự nhận & Destroy cửa sổ HUD.Offline)
	do -- [SỬA] luôn tự động nhận quà Offline
		local offlineWin = hud and hud:FindFirstChild("Offline") -- [SỬA] đường dẫn chính xác từ Client.Menus:4246 (UIKit.window(hud, "Offline", ...))
		if IsGuiVisible(offlineWin) and (os.clock() - ScriptStorage.Stats.LastOfflineDismiss) >= 1.5 then -- [SỬA]
			ScriptStorage.Stats.LastOfflineDismiss = os.clock()
			SetTask("Collecting WELCOME BACK! Offline Idle Rewards (COLLECT)...", "ClaimManager", "Claiming Gems, Ore, Crest Tokens & Pet Eggs")
			local collectBtn = FindVisibleButtonByKeywords(offlineWin, { "collect", "nhận" }) or offlineWin:FindFirstChild("Button", true) -- [SỬA] đúng nút Offline.panel.Button
			if collectBtn then
				TriggerGuiButton(collectBtn) -- [SỬA] kích hoạt callback Client.Menus:4306 (gọi Claim("offline"), hiện quà và tự u14:Destroy())
				for _ = 1, 6 do -- [THÊM MỚI] chờ tối đa 0.6s để callback của game tự nhận và Destroy cửa sổ
					if not IsGuiVisible(offlineWin) then -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
					task.wait(0.1) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end
			if IsGuiVisible(offlineWin) then -- [SỬA] dự phòng cho mọi Executor: gọi thẳng Claim("offline") và Destroy() giống hệt dòng 5519 của Client.Menus
				InvokeGameAction("ClaimReward", "offline")
				task.wait(0.15)
				pcall(function()
					offlineWin:Destroy() -- [SỬA] Destroy để kích hoạt Destroying dọn sạch bảng UIKit.closers và lớp nền tối mờ
				end)
			end
			return true
		end
	end

	-- [SỬA] Đưa bước đảm bảo AUTO chiến đấu & gỡ PauseInfinite lên trước cờ AutoClearTutorial để luôn hoạt động
	if hud and Config.Combat.AutoBattleAndSpecial then -- [SỬA]
		local infPausedLbl = hud:FindFirstChild("InfinitePaused") -- [THÊM MỚI]
		local pauseBtn = hud:FindFirstChild("PauseInfinite") -- [THÊM MỚI]
		if IsGuiVisible(infPausedLbl) then -- [SỬA]
			InvokeGameAction("SettingEvent", "hold", false) -- [THÊM MỚI]
			if IsGuiVisible(pauseBtn) then -- [SỬA]
				TriggerGuiButton(pauseBtn) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local autoModeBtn = hud:FindFirstChild("AutoMode") -- [THÊM MỚI]
		if IsGuiVisible(autoModeBtn) and FindTextInGui(autoModeBtn, { "manual", "thủ công" }) then -- [SỬA]
			SetTask("Enabling AUTO combat & auto-ultimate mode...", "CombatHUD", "Switching MANUAL -> AUTO") -- [THÊM MỚI]
			InvokeGameAction("SettingEvent", "auto", true) -- [THÊM MỚI]
			TriggerGuiButton(autoModeBtn) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [VƯỢT TUTORIAL ACC MỚI — Lớp dự phòng UI nếu còn lớp phủ màn lật thẻ/Tip chưa ẩn]
	if not Config.General.AutoClearTutorial then
		return false
	end

	-- B1: Đóng màn hình lật thẻ Summon ("TAP FOR NEXT" / "TAP TO CLOSE") nếu đang mở (100% Lua thuần, KHÔNG dùng chuột ảo!)
	local hasTapReveal, tapLabel = FindTextInGui(rollBrawl, { "tap to close", "tap for next", "nhấn để đóng", "nhấn để tiếp" })
	if hasTapReveal then
		SetTask("Advancing summon card reveal screen...", "TutorialController", "Closing gacha animation overlay")
		local closeBtn = FindVisibleButtonByKeywords(rollBrawl, { "tap to close", "close", "skip" })
		if closeBtn then
			TriggerGuiButton(closeBtn)
		elseif tapLabel then
			-- [SỬA] Dò ngược lên GuiButton / lớp phủ lật thẻ để kích hoạt sự kiện Lua hoặc ẩn khung trực tiếp (đã bỏ hẳn VirtualInputManager)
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

	-- B2: Bấm "SKIP TIPS" (hoặc "NEXT") trên chuỗi hướng dẫn TIP 1/5 -> 5/5 & gọi đúng Remote Tutorial("done")
	local skipTipsBtn = FindVisibleButtonByKeywords(rollBrawl, { "skip tips", "bỏ qua hướng dẫn" })
	if skipTipsBtn then
		pd.TutorialActive = true
		SetTask("Skipping Tutorial Tips (1/5..5/5) for +500 Free Gems!", "TutorialController", "Clicking SKIP TIPS & Tutorial('done')")
		TriggerGuiButton(skipTipsBtn)
		InvokeGameAction("Tutorial", "done") -- [SỬA] tham số chính xác xác minh từ TutorialUI là "done" (không phải "skip")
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

	-- B3: Bấm "LET'S GO!" / "START PLAYING" trên bảng chào mừng & kết thúc hướng dẫn tân thủ
	local letsGoBtn = FindVisibleButtonByKeywords(rollBrawl, { "let's go", "lets go", "start playing", "bắt đầu ngay", "bắt đầu chơi" }) -- [SỬA] thêm "start playing" từ video thực tế (00:25)
	if letsGoBtn then
		pd.TutorialActive = true
		SetTask("Accepting Welcome tutorial modal (LET'S GO!)...", "TutorialController", "First-session account onboarding")
		TriggerGuiButton(letsGoBtn)
		task.wait(0.5)
		return true
	end

	-- B4: Dự phòng nếu Luồng 2A chưa đọc được snap.Tut mà acc trắng vẫn còn hộp thoại hướng dẫn Summon
	local isBrandNewNoTeam = (not snap) and (pd.Level <= 1 and pd.Power <= 0 and #ScriptStorage.EquippedTeam == 0)
	local hasFirstHeroPrompt = (not snap or snap.Tut < 2) and FindTextInGui(rollBrawl, {
		"summon your first",
		"free x10 summon",
		"anh hùng đầu tiên",
		"nhấn vào nút triệu hồi",
	})

	if isBrandNewNoTeam or hasFirstHeroPrompt then
		pd.TutorialActive = true
		InvokeGameAction("Tutorial", "pull") -- [THÊM MỚI] thử gọi thẳng Remote trước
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

	return false -- [SỬA] đã chuyển khối B5 lên trước nhánh AutoClearTutorial
end

-- ============================================================================
-- 9. DISCORD WEBHOOK REPORTER (TỰ ĐỘNG GỬI ĐỊNH KỲ THEO CONFIG, ĐÃ BỎ NÚT UI)
-- ============================================================================
local LastWebhookSentClock = 0

local WEBHOOK_AVATAR_URL = "https://i.pinimg.com/736x/63/ad/05/63ad0508f678db63b54ba2b49e52699f.jpg" -- [THÊM MỚI] placeholder vì Discord không đọc rbxthumb://
local WEBHOOK_FOOTER_ICON = "https://i.pinimg.com/736x/63/ad/05/63ad0508f678db63b54ba2b49e52699f.jpg" -- [THÊM MỚI] placeholder vì Discord không đọc rbxassetid://

local function IsValidDiscordWebhook(url) -- [THÊM MỚI] kiểm tra 4 domain Discord Webhook hợp lệ
	if type(url) ~= "string" or #url == 0 then
		return false
	end
	return string.match(url, "^https://discord%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://discordapp%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://ptb%.discord%.com/api/webhooks/") ~= nil
		or string.match(url, "^https://canary%.discord%.com/api/webhooks/") ~= nil
end -- [THÊM MỚI]

local function GetSharedWebhookUrl() -- [THÊM MỚI] lấy 1 URL webhook dùng chung cho cả Status & Item Drop
	if type(Config.Webhook) ~= "table" or not Config.Webhook.Enabled then
		return nil
	end
	local url = string.gsub(tostring(Config.Webhook.URL or ""), "^%s*(.-)%s*$", "%1")
	if not IsValidDiscordWebhook(url) then
		return nil
	end
	return url
end -- [THÊM MỚI]

local function BuildInventoryField() -- [THÊM MỚI] helper dùng chung cho cả 2 webhook (đọc ScriptStorage.InventorySummary, bỏ nhóm trống)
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
end -- [THÊM MỚI]

local function SendItemDropWebhook(dropRecord) -- [SỬA] webhook riêng báo nổ đồ hiếm (không phụ thuộc Interval, dùng chung URL)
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
end -- [SỬA]

local function SendStatusWebhook() -- [SỬA] webhook báo cáo định kỳ (đã bỏ dòng item drop, dùng chung URL, giữ Crest Tokens)
	local url = GetSharedWebhookUrl()
	if not url then
		return false
	end
	local pd = ScriptStorage.PlayerData
	local sessSec = TimeTracker:GetSessionSeconds()
	local gemDelta = pd.Gems - (pd.StartGems or pd.Gems)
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
end -- [SỬA]

local function SendDiscordWebhook(reasonTitle, highlightColor, extraDropRecord) -- [SỬA] giữ wrapper tương thích ngược
	if extraDropRecord then
		return SendItemDropWebhook(extraDropRecord)
	end
	return SendStatusWebhook()
end -- [SỬA]

-- ============================================================================
-- 10. BỘ NÃO QUYẾT ĐỊNH LOGIC KAITUN ĐẦY ĐỦ 10 PHÂN HỆ (KaitunEngine V4)
-- ============================================================================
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

-- [THÊM MỚI] Phân hệ 0B: Đồng bộ cài đặt tối ưu phía server (2x/3x speed, auto combat, auto Secret Boss, tipInf, crestSkip, BoostFps 2D opts)
local function SyncOptimalServerSettings(snap, now)
	if not snap then -- [SỬA] kiểm tra tốc độ Server & Auto mỗi nhịp để luôn khóa cứng trần 3x/2x (không bao giờ tụt về 1x)
		return
	end
	if Config.Combat.AutoBattleAndSpecial and not snap.Auto then -- [SỬA] bật ngay không chờ 30s
		InvokeGameAction("SettingEvent", "auto", true)
	end
	local realHas3x = (snap.RawPassOwn and snap.RawPassOwn.speed) == true -- [THÊM MỚI] dùng cờ Pass thật của Server (đã kiểm chứng trên Server V11)
	local maxAllowedSpeed = realHas3x and 3 or 2 -- [SỬA]
	if snap.Speed ~= maxAllowedSpeed then -- [SỬA] khóa cứng đúng trần hợp lệ cao nhất trên Server (2x miễn phí / 3x có Pass, tránh mọi gói sai ép về 1x)
		InvokeGameAction("SettingEvent", "speed", maxAllowedSpeed)
		DebugLogEvery("spd.sync", "SETTINGS", string.format("Synced server battle speed -> %dx (Client Overdrive: 50x)", maxAllowedSpeed), 30)
	end

	if (now - ScriptStorage.Stats.LastSettingsSync) < 30 then
		return
	end
	ScriptStorage.Stats.LastSettingsSync = now
	if typeof(setfpscap) == "function" and Config.FpsCap then -- [THÊM MỚI] ghim lại FpsCap mỗi 30s tránh bị Roblox reset khi chuyển cửa sổ
		pcall(setfpscap, Config.FpsCap) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	if snap.Opts.cutin ~= false then -- [THÊM MỚI] cố định tắt Cut-In (0.75s dừng trận mỗi lần tung Ultimate) để tối đa hóa tốc độ đánh Server
		InvokeGameAction("SettingEvent", "opt", { "cutin", false }) -- [SỬA] gói vào bảng {key, val} khớp Screens.MoreUI:L0415
	end -- [THÊM MỚI]
	if Config.Combat.AutoFightSecretBoss then
		if snap.Opts.sbAuto ~= true then
			InvokeGameAction("SettingEvent", "opt", { "sbAuto", true }) -- [SỬA]
		end
		if snap.Opts.sbIgnore == true then
			InvokeGameAction("SettingEvent", "opt", { "sbIgnore", false }) -- [SỬA]
		end
	end
	if snap.Opts.tipInf ~= true then
		InvokeGameAction("SettingEvent", "opt", { "tipInf", true }) -- [SỬA]
	end
	-- [THÊM MỚI] Nếu bật BoostFps thì tắt thêm các hiệu ứng 2D nặng của game (fx, flash, shake, damage nums)
	if Config.BoostFps then
		if snap.Opts.fx ~= 1 then -- [SỬA] trong Shared.Ops.Settings:26, fx chỉ nhận {1, 2} (1 = OFF, 2 = ON)
			InvokeGameAction("SettingEvent", "opt", { "fx", 1 }) -- [SỬA]
		end
		if snap.Opts.flash ~= false then
			InvokeGameAction("SettingEvent", "opt", { "flash", false }) -- [SỬA]
		end
		if snap.Opts.shake ~= false then
			InvokeGameAction("SettingEvent", "opt", { "shake", false }) -- [SỬA]
		end
		if snap.Opts.nums ~= false then
			InvokeGameAction("SettingEvent", "opt", { "nums", false }) -- [SỬA]
		end
	end
	-- Tắt rushAuto server để Kaitun tự kiểm tra RecPower tại RushChoice và Quit & Bank 100% Gems an toàn
	if snap.Opts.rushAuto ~= false then -- [SỬA] trong game mặc định IsAutoContinueOn=true khi rushAuto==nil (V9 L0094), bắt buộc gửi false!
		InvokeGameAction("SettingEvent", "opt", { "rushAuto", false }) -- [SỬA]
	end
	local urgentBossPending = (Config.Combat.PrioritizeWorldBoss and snap.WorldBossUp and not ScriptStorage.Stats.WorldBossDead) -- [THÊM MỚI]
		or ScriptStorage.Stats.GuildBossReady -- [THÊM MỚI]
		or (snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight == true) -- [THÊM MỚI] tạm nhường RaidAuto khi có vé Season Arena cần đánh đổi shop tuần
		or (Config.Combat.PrioritizeTailedBeastRush and (snap.RushRestLeft or 0) <= 0 and ScriptStorage.PlayerData.Power >= Config.Combat.MinPowerForBeastRush) -- [THÊM MỚI]
		or (Config.Combat.AutoElementalRush and snap.ElemRushTarget ~= nil) -- [THÊM MỚI]
	local wantRaidAuto = (Config.Combat.Mode == "Raid") and (not urgentBossPending) -- [SỬA] tắt tạm raidAuto khi có Boss/Event khẩn cấp để rẽ ra đánh
	if snap.RaidAuto ~= wantRaidAuto then -- [THÊM MỚI]
		InvokeGameAction("SettingEvent", "raidAuto", wantRaidAuto) -- [THÊM MỚI] khớp Client.RaidUI:424
	end -- [THÊM MỚI]
	local wantStoryAuto = false -- [SỬA] luôn tắt storyAuto (AUTO: REPEAT) trên Server để game không tự lặp mãi màn 1-1; Kaitun tự nối 0s sang màn mới tiếp theo!
	if (snap.StoryAuto == true or snap.StoryAuto == "repeat") ~= wantStoryAuto then -- [THÊM MỚI]
		InvokeGameAction("SettingEvent", "storyAuto", wantStoryAuto) -- [THÊM MỚI] khớp Client.StoryUI:2838
	end -- [THÊM MỚI]
	if snap.PassOwn.autoskip or Config.General.UnlockAllGamepasses then -- [SỬA] luôn bật bỏ qua hoạt ảnh Summon (ChangeSetting không chặn HasPass trên opts!)
		if snap.Opts.skipSummon ~= true then
			InvokeGameAction("SettingEvent", "opt", { "skipSummon", true }) -- [SỬA]
		end
		if snap.Opts.hideSummon ~= true then
			InvokeGameAction("SettingEvent", "opt", { "hideSummon", true }) -- [SỬA]
		end
	end
	if Config.SummonAndRoll.AutoRollCrests then
		local skipMax = tonumber(snap.DesiredCrestSkipMax) or 0 -- [SỬA] chỉ bật auto-skip các bậc thấp hơn hẳn tướng yếu nhất để không vứt mất Epic/Legendary khi leo nấc
		for rIdx = 1, 3 do
			local wantSkip = (rIdx <= skipMax) -- [THÊM MỚI]
			if (snap.CrestSkip[rIdx] == true) ~= wantSkip then -- [SỬA]
				InvokeGameAction("SettingEvent", "crestSkip", { rIdx, wantSkip }) -- [SỬA] truyền chuẩn bảng {rIdx, wantSkip} khớp Client.CrestsUI:2156
			end
		end
	end
end

-- [THÊM MỚI] Phân hệ 1: Nhận Offline, Daily, Group, Quests, Milestones, Codes & Mở túi Boss Bags
local function ProcessClaimsAndCodes(snap, now)
	local pd = ScriptStorage.PlayerData

	-- [SỬA] Cố định luôn tự động nhập toàn bộ Code mốc Level, nhận Offline, mở Boss Bags, nhận Daily, Group, Quests, Index & Milestones
	for _, codeInfo in ipairs(META_DB.LevelGatedCodes) do -- [SỬA]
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

	if snap.HasOffline then -- [SỬA] cố định nhận quà Offline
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

	if snap.WbBags > 0 then -- [SỬA] cố định tự mở World Boss Bags
		SetTask(string.format("Opening %d World Boss Loot Bag(s)...", snap.WbBags), "LootOpener", "Calling WorldBoss('openbag')")
		InvokeGameAction("WorldBossAction", "openbag")
		task.wait(0.25)
	end
	if snap.LootBags > 0 then -- [SỬA] cố định tự mở Guild Loot Bags
		SetTask(string.format("Opening %d Guild Loot Bag(s)...", snap.LootBags), "LootOpener", "Calling Guild('openbag')")
		InvokeGameAction("Guild", "openbag")
		task.wait(0.25)
	end

	local hasPendingReward = snap.DailyReady
		or snap.HasClaimableQuests
		or snap.HasClaimableAchievements
		or snap.HasClaimableMilestones
		or snap.QuestBonusReady
		or (#snap.ClaimableMilestones > 0)
		or (snap.MailClaimIds and #snap.MailClaimIds > 0)
		or (snap.GroupReady and (now - ScriptStorage.Stats.LastGroupClaimAttempt) >= 1800) -- [THÊM MỚI]
	local claimGap = hasPendingReward and 2.5 or 15.0 -- [SỬA] khi có thưởng chưa nhận thì quét liên tục mỗi 2.5s thay vì chờ 30s
	if (now - ScriptStorage.Stats.LastDailyClaim) >= claimGap then -- [SỬA]
		ScriptStorage.Stats.LastDailyClaim = now
		if snap.DailyReady then -- [SỬA]
			SetTask("Claiming Daily Login Streak Reward...", "ClaimManager", "Calling Remotes.Claim('daily')")
			InvokeGameAction("ClaimReward", "daily")
			task.wait(0.15) -- [SỬA]
		end
		if snap.GroupReady and (now - ScriptStorage.Stats.LastGroupClaimAttempt) >= 1800 then -- [SỬA]
			ScriptStorage.Stats.LastGroupClaimAttempt = now
			InvokeGameAction("ClaimReward", "group")
			task.wait(0.15) -- [SỬA]
		end
		if snap.HasClaimableQuests or snap.HasClaimableAchievements or snap.HasClaimableMilestones then -- [SỬA]
			SetTask("Claiming Completed Quests & Achievements...", "ClaimManager", "Calling Remotes.Claim('all')")
			InvokeGameAction("ClaimReward", "all")
			task.wait(0.15) -- [SỬA]
		end
		if snap.QuestBonusReady then -- [SỬA]
			InvokeGameAction("ClaimReward", "bonus")
			task.wait(0.15) -- [SỬA]
		end
		if #snap.ClaimableMilestones > 0 then -- [SỬA] tăng số mốc nhận mỗi nhịp lên 15 để dọn sạch Index & Achievements trong vài giây
			for i = 1, math.min(15, #snap.ClaimableMilestones) do -- [SỬA]
				InvokeGameAction("ClaimReward", "milestone", snap.ClaimableMilestones[i])
				task.wait(0.1) -- [SỬA]
			end
		end
		if snap.MailClaimIds and #snap.MailClaimIds > 0 then -- [THÊM MỚI] tự động nhận Gems/vật phẩm Đấu giá từ Hộp thư (Client.AuctionUI:5326)
			for i = 1, math.min(8, #snap.MailClaimIds) do -- [SỬA]
				InvokeGameAction("AuctionAction", "claim", snap.MailClaimIds[i]) -- [THÊM MỚI]
				task.wait(0.12) -- [SỬA]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
end

-- [THÊM MỚI] Phân hệ 2: Guild Daily / Quests / Boss, TokenShop Mua Nhanh & Tavern Quest Board
local function ProcessGuildAndTavern(snap, now)
	if not snap then -- [SỬA] tách nhịp mua TokenShop (3s khi đủ tiền) khỏi nhịp quét Guild 120s để đổi đồ ArenaShop ngay sau trận
		return
	end
	if snap.TokenShopBuys and #snap.TokenShopBuys > 0 and (now - (ScriptStorage.Stats.LastTokenShopBuy or -9999)) >= 3.0 then -- [THÊM MỚI]
		ScriptStorage.Stats.LastTokenShopBuy = now -- [THÊM MỚI]
		for i = 1, math.min(5, #snap.TokenShopBuys) do -- [THÊM MỚI]
			local b = snap.TokenShopBuys[i] -- [THÊM MỚI]
			SetTask(string.format("Buying %s from %s Shop (%d Tokens)", b.Name, string.upper(b.Shop), b.Price), "TokenShop", "Calling TokenShop('buy')") -- [THÊM MỚI]
			InvokeGameAction("TokenShopAction", "buy", b.Shop, b.Id) -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	if (now - ScriptStorage.Stats.LastGuildTavernCheck) < 120 then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastGuildTavernCheck = now

	-- [THÊM MỚI] Nếu acc chưa ở trong Guild -> tự chấp nhận lời mời hoặc tìm bang "open" còn chỗ, đủ minPower, cấp cao nhất để vào ngay!
	if #snap.GuildId == 0 then -- [THÊM MỚI]
		ScriptStorage.Stats.GuildBossReady = false -- [THÊM MỚI]
		local joinedId = nil -- [THÊM MỚI]
		local pendingAsk = tostring(snap.GuildAsk or "") -- [THÊM MỚI]
		local okV0, gView0 = InvokeGameAction("Guild", "view") -- [THÊM MỚI]
		if okV0 and type(gView0) == "table" then -- [THÊM MỚI]
			if type(gView0.guild) == "table" and gView0.guild.id then -- [THÊM MỚI]
				joinedId = tostring(gView0.guild.id) -- [THÊM MỚI]
			elseif type(gView0.invites) == "table" and #gView0.invites > 0 then -- [THÊM MỚI]
				for _, inv in ipairs(gView0.invites) do -- [THÊM MỚI]
					if type(inv) == "table" and inv.id then -- [THÊM MỚI]
						local okJ, resJ = InvokeGameAction("Guild", "join", inv.id) -- [THÊM MỚI]
						if okJ and type(resJ) == "table" and resJ.ok == true then -- [THÊM MỚI]
							joinedId = tostring(inv.id) -- [THÊM MỚI]
							break -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if #pendingAsk == 0 and type(gView0.ask) == "string" then -- [THÊM MỚI]
				pendingAsk = gView0.ask -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if not joinedId then -- [THÊM MỚI]
			local okB, bRes = InvokeGameAction("Guild", "browse") -- [THÊM MỚI] khớp Client.GuildUI:5049
			if okB and type(bRes) == "table" and bRes.ok == true and type(bRes.list) == "table" then -- [THÊM MỚI]
				local openList, bestReq = {}, nil -- [THÊM MỚI]
				local myPwr = ScriptStorage.PlayerData.Power or 0 -- [THÊM MỚI]
				for _, g in ipairs(bRes.list) do -- [THÊM MỚI]
					if type(g) == "table" and g.id and (tonumber(g.count) or 0) < (tonumber(g.cap) or 51) and myPwr >= (tonumber(g.minPower) or 0) then -- [THÊM MỚI]
						if g.mode == "open" then -- [THÊM MỚI]
							table.insert(openList, g) -- [THÊM MỚI]
						elseif g.mode == "request" and ((not bestReq) or (tonumber(g.level) or 1) > (tonumber(bestReq.level) or 1)) then -- [THÊM MỚI]
							bestReq = g -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
				table.sort(openList, function(a, b) -- [THÊM MỚI] ưu tiên bang cấp cao & đông thành viên hoạt động
					local la, lb = tonumber(a.level) or 1, tonumber(b.level) or 1 -- [THÊM MỚI]
					if la ~= lb then return la > lb end -- [THÊM MỚI]
					return (tonumber(a.count) or 0) > (tonumber(b.count) or 0) -- [THÊM MỚI]
				end) -- [THÊM MỚI]
				for idx = 1, math.min(3, #openList) do -- [THÊM MỚI]
					local cand = openList[idx] -- [THÊM MỚI]
					SetTask("Auto-Joining Open Guild: " .. tostring(cand.name or cand.id), "GuildController", "Calling Guild('join')") -- [THÊM MỚI]
					local okJ, resJ = InvokeGameAction("Guild", "join", cand.id) -- [THÊM MỚI]
					if okJ and type(resJ) == "table" and resJ.ok == true then -- [THÊM MỚI]
						joinedId = tostring(cand.id) -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
					task.wait(0.15) -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if (not joinedId) and bestReq and #pendingAsk == 0 then -- [THÊM MỚI]
					InvokeGameAction("Guild", "request", bestReq.id) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if joinedId then -- [THÊM MỚI]
			snap.GuildId = joinedId -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local shouldStartGuildBoss = false -- [SỬA] hoàn tất thu/gửi Tavern & mua TokenShop trước rồi mới vào Guild Boss để không bị bỏ lỡ lượt
	if #snap.GuildId > 0 then -- [SỬA] cố định tự điểm danh, mở Rương Guild ("claim"), nhận Quest/Milestone & đánh Guild Boss khi đã vào Guild
		InvokeGameAction("Guild", "checkin")
		task.wait(0.15)
		InvokeGameAction("Guild", "bossclaim")
		task.wait(0.15)
		local okV, gView = InvokeGameAction("Guild", "view")
		if okV and type(gView) == "table" then
			if type(gView.chest) == "table" and gView.chest.claimed ~= true and gView.chest.claim ~= false then -- [THÊM MỚI] mở Rương Guild nhận 20K Gems + 200 Crests + 1 Guild Loot Bag (Client.GuildUI:2660)
				InvokeGameAction("Guild", "claim") -- [THÊM MỚI]
				task.wait(0.15) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if type(gView.quests) == "table" then
				for _, q in ipairs(gView.quests) do
					if type(q) == "table" and q.id and q.ready and not q.claimed then
						InvokeGameAction("Guild", "quest", q.id)
						task.wait(0.15)
					end
				end
			end
			if type(gView.milestones) == "table" then
				for _, m in ipairs(gView.milestones) do
					if type(m) == "table" and m.id and m.ready and not m.claimed then
						InvokeGameAction("Guild", "milestone", m.id)
						task.wait(0.15)
					end
				end
			end
			if type(gView.boss) == "table" then -- [SỬA] bỏ khóa cứng ActiveInstance == "Infinite", lưu cờ GuildBossReady để đánh ngay khi kết thúc ván Story/Raid
				local tries = tonumber(gView.boss.tries) or 0
				local maxTries = tonumber(gView.boss.maxTries) or 0
				local canFightGb = (not gView.boss.dead and maxTries > 0 and tries < maxTries) -- [THÊM MỚI]
				ScriptStorage.Stats.GuildBossReady = canFightGb -- [THÊM MỚI]
				if canFightGb and ScriptStorage.PlayerData.ActiveInstance == "Infinite" then -- [SỬA]
					shouldStartGuildBoss = true -- [SỬA]
				end
			else -- [THÊM MỚI]
				ScriptStorage.Stats.GuildBossReady = false -- [THÊM MỚI]
			end
		end
	else -- [THÊM MỚI]
		ScriptStorage.Stats.GuildBossReady = false -- [THÊM MỚI]
	end

	do -- [SỬA] cố định luôn thu hoạch, bấm NEW BOARD: FREE (0 Gems) & cử đội dự bị FULL LOOT đi Tavern Quest Board
		if #snap.TavernCollectSlots > 0 then -- [THÊM MỚI]
			for _, slotIdx in ipairs(snap.TavernCollectSlots) do
				SetTask("Collecting completed Tavern Quest Board slot " .. tostring(slotIdx), "TavernBoard", "Calling Tavern('collect')") -- [SỬA]
				InvokeGameAction("TavernAction", "collect", slotIdx)
				task.wait(0.25)
			end
			ScriptStorage.Stats.LastGuildTavernCheck = now - 115 -- [THÊM MỚI] quét lại sau 5s để cử quân ngay vào ô vừa thu hoạch xong
		end -- [THÊM MỚI]
		if snap.TavernFreeRerollReady then -- [THÊM MỚI] đã gửi xong hết 3 nhiệm vụ tuần -> tự đổi bảng mới miễn phí (Client.TavernUI:1371)
			SetTask("Claiming Weekly Free New Quest Board (0 Gems)...", "TavernBoard", "Calling Tavern('reroll')") -- [THÊM MỚI]
			local okRr, resRr = InvokeGameAction("TavernAction", "reroll") -- [THÊM MỚI]
			if okRr and type(resRr) == "table" and resRr.ok == true then -- [THÊM MỚI]
				ScriptStorage.Stats.LastGuildTavernCheck = now - 115 -- [THÊM MỚI] gửi quân vào bảng mới ngay sau 5s
			end -- [THÊM MỚI]
			task.wait(0.25) -- [THÊM MỚI]
		elseif snap.TavernSendPlan then
			local plan = snap.TavernSendPlan
			SetTask(string.format("Sending %d spare heroes on Tavern Quest #%d: %s (%d%% Loot)", #plan.Party, plan.Idx, tostring(plan.Name or ""), tonumber(plan.MultPct) or 100), "TavernBoard", "Calling Tavern('send')") -- [SỬA]
			local okSd, resSd = InvokeGameAction("TavernAction", "send", plan.Idx, plan.Party) -- [SỬA]
			if okSd and type(resSd) == "table" and resSd.ok == true and plan.MoreFreeSlots then -- [THÊM MỚI] còn ô trống thì nối gửi tiếp nhiệm vụ kế sau 5s
				ScriptStorage.Stats.LastGuildTavernCheck = now - 115 -- [THÊM MỚI]
			end -- [THÊM MỚI]
			task.wait(0.25)
		end
	end

	-- [SỬA] Đã chuyển vòng mua TokenShop lên đầu hàm ProcessGuildAndTavern (nhịp 3s) để đổi đồ Arena/Guild Shop ngay lập tức

	if shouldStartGuildBoss and ScriptStorage.PlayerData.ActiveInstance == "Infinite" then -- [THÊM MỚI] vào Guild Boss sau khi đã xử lý xong Tavern & TokenShop
		ScriptStorage.Stats.GuildBossReady = false -- [THÊM MỚI]
		ScriptStorage.Stats.LastGuildTavernCheck = now - 95 -- [THÊM MỚI] kiểm tra lại lượt tiếp theo sau khi trận kết thúc
		ScriptStorage.Stats.ActiveTaskLabel = "Guild Boss • Daily Attempt" -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "GuildController", "Calling Remotes.Guild('bossstart')") -- [SỬA]
		InvokeGameAction("Guild", "bossstart") -- [THÊM MỚI]
		return -- [THÊM MỚI]
	end -- [THÊM MỚI]
end

-- [SỬA] Phân hệ 3: Summon Tự Động theo SummonMode ("Gems" | "Banner"), BannerType ("Standard"|"Limited"|"Both"), Luck, Amount & danh sách Banner yêu thích
local function MatchesBannerFilter(filterList, candidateNames)
	if type(filterList) ~= "table" or #filterList == 0 then
		return true -- Để trống {} = quay tất cả banner!
	end
	if type(candidateNames) ~= "table" then
		return false
	end
	for _, want in ipairs(filterList) do
		local w = string.lower((string.gsub(tostring(want or ""), "^%s*(.-)%s*$", "%1"))) -- [SỬA] bọc ngoặc đơn quanh gsub để chỉ truyền 1 tham số vào string.lower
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
	local summonGap = (ScriptStorage.Stats.LastSummonPullCount == 50) and 2.1 or 1.1 -- [SỬA] khớp sát trần Defs.SummonWait (1s cho x1/x10, 2s cho x50)
	if not snap or (now - ScriptStorage.Stats.LastSummonClock) < summonGap then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastSummonClock = now
	ScriptStorage.Stats.LastSummonPullCount = 10 -- [THÊM MỚI] mặc định quét lại sau 1.1s nếu nhịp này chưa quay x50

	if snap.HasUnseenSecretNews and type(snap.SecretNewsKeys) == "table" then -- [SỬA] truyền chuẩn key vào SecretTold(key) khớp Client.UI:8525
		for _, secKey in ipairs(snap.SecretNewsKeys) do -- [THÊM MỚI]
			ScriptStorage.Stats.ToldSecrets[secKey] = true -- [THÊM MỚI]
			InvokeGameAction("SecretTold", secKey) -- [SỬA]
		end -- [THÊM MỚI]
	end

	local stdFeatKey = (snap.StandardFeatured and #tostring(snap.StandardFeatured.Key or "") > 0 and snap.StandardFeatured.Key)
		or tostring(ReplicatedStorage:GetAttribute("FeaturedMythic") or "") -- [THÊM MỚI] mã FeaturedMythic bắt buộc ở tham số thứ 4 của Remotes.Roll (V12)

	-- Lượt Free x10 mỗi 24h luôn miễn phí 0 Gems (khớp chuẩn 5 tham số Client.UI:6677)
	if Config.SummonAndRoll.AutoClaimDailyFreeX10 and snap.FreePullLeft <= 0 then
		SetTask("Claiming Free Daily x10 Standard Summon!", "SummonController", "Calling Remotes.Roll(10, nil, 'free', featuredKey)") -- [SỬA]
		local ok, res = InvokeGameAction("SummonHero", 10, nil, "free", stdFeatKey, nil) -- [SỬA]
		if ok and (type(res) ~= "table" or res.ok ~= false) then
			ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 10
		end
		task.wait(0.4)
		return
	end

	if snap.CraftableMythicKey then
		SetTask("Crafting unowned Mythic Hero (" .. tostring(snap.CraftableMythicKey) .. ") with Mythic Tokens!", "SummonController", "Calling Gear('mythic')")
		InvokeGameAction("GearAction", "mythic", snap.CraftableMythicKey)
		task.wait(0.4)
		return
	end

	-- [THÊM MỚI] Chế độ Xây Nền Móng Thông Minh (tự động ưu tiên gom 5,000 Gems quay x50 Standard Normal tới mốc 160K Power & vượt World 1 9-5)
	if snap.InFoundationWork then -- [THÊM MỚI]
		if snap.FoundationPausedForLeveling then -- [THÊM MỚI] đã có đủ 4 phôi tướng Meta/Mythic+ nhưng còn cấp thấp -> tạm ngưng quay để cày XP/Gear/Medal đẩy Power trước!
			ScriptStorage.Stats.SummonStatusHint = string.format("Foundation: Leveling Squad -> %sP", FormatNumber(snap.FoundationTargetPower or 160000)) -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if snap.InFoundationSummon then -- [THÊM MỚI]
			local stdCosts = snap.StandardFeatured and snap.StandardFeatured.Costs and snap.StandardFeatured.Costs.normal -- [THÊM MỚI]
			local cost50 = (type(stdCosts) == "table" and tonumber(stdCosts[50])) or 5000 -- [THÊM MỚI]
			if snap.Gems < cost50 then -- [THÊM MỚI]
				ScriptStorage.Stats.SummonStatusHint = string.format("Foundation x50: %s / %s Gems", FormatNumber(snap.Gems), FormatNumber(cost50)) -- [THÊM MỚI]
				return -- [THÊM MỚI]
			end -- [THÊM MỚI]
			ScriptStorage.Stats.SummonStatusHint = "Foundation x50 Active" -- [THÊM MỚI]
			SetTask(
				string.format("Foundation Bootstrap: Summoning x50 [NORMAL | Standard: %s]", tostring(snap.StandardFeatured and snap.StandardFeatured.DisplayName or "Standard")), -- [THÊM MỚI]
				"SummonController", -- [THÊM MỚI]
				string.format("Building %s Power foundation • Balance: %s Gems", FormatNumber(snap.FoundationTargetPower or 160000), FormatNumber(snap.Gems)) -- [THÊM MỚI]
			) -- [THÊM MỚI]
			local okF, resF = InvokeGameAction("SummonHero", 50, nil, nil, stdFeatKey, "normal") -- [SỬA] chuẩn 5 tham số Client.UI:6677 (count, bannerId, mode, featuredKey, tierId)
			if okF and (type(resF) ~= "table" or resF.ok ~= false) then -- [THÊM MỚI]
				ScriptStorage.Stats.LastSummonPullCount = 50 -- [THÊM MỚI] đặt giãn cách 2.1s sau lượt x50
				ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + 50 -- [THÊM MỚI]
			elseif type(resF) == "table" and resF.msg then -- [THÊM MỚI]
				DebugLogEvery("roll.f50", "WARN", "Foundation x50 refused: " .. tostring(resF.msg), 10) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local rawSummonMode = Config.SummonAndRoll.Mode or Config.SummonAndRoll.SummonMode or "Summon" -- [SỬA] khi đã qua giai đoạn Nền Móng thì chạy theo Config người dùng
	local sMode = string.lower(tostring(rawSummonMode))
	if sMode == "gems" or sMode == "farmgems" or sMode == "farmgemsonly" or not Config.SummonAndRoll.AutoSummonHeroes then
		ScriptStorage.Stats.SummonStatusHint = "Mode: Gems Only (Saving)"
		return
	end
	if Config.SummonAndRoll.StopSummonIfOwnDivine and snap.OwnsDivine then
		ScriptStorage.Stats.SummonStatusHint = "Stopped: Owns Divine"
		return
	end

	local gemFloor = math.max(0, tonumber(Config.SummonAndRoll.MinGemsReserve) or 0)
	local spendable = snap.Gems - gemFloor
	if spendable < 100 then
		ScriptStorage.Stats.SummonStatusHint = ""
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
		string.format("Summoning x%d [%s | %s]", pullCount, string.upper(tostring(tierId)), tostring(targetBannerLabel)), -- [SỬA]
		"SummonController",
		string.format("Cost: %s Gems • Balance: %s", FormatNumber(pullCost), FormatNumber(snap.Gems))
	)
	local featArg = (targetBannerId == nil) and stdFeatKey or nil -- [THÊM MỚI] truyền FeaturedMythic khi quay Standard Banner
	local ok, res = InvokeGameAction("SummonHero", pullCount, targetBannerId, nil, featArg, tierId) -- [SỬA] chuẩn 5 tham số Client.UI:6677
	if ok and (type(res) ~= "table" or res.ok ~= false) then
		ScriptStorage.Stats.LastSummonPullCount = pullCount -- [THÊM MỚI] đặt giãn cách 2.1s nếu quay x50, 1.1s nếu x1/x10
		ScriptStorage.Stats.SummonsDone = ScriptStorage.Stats.SummonsDone + pullCount
	elseif type(res) == "table" and res.msg then -- [THÊM MỚI]
		DebugLogEvery("roll.std", "WARN", "Summon refused: " .. tostring(res.msg), 10) -- [THÊM MỚI]
	end
end

-- [THÊM MỚI] Phân hệ 4: Quản Lý Đội Hình, Cộng Grade Trùng, Cuộn XP, Awaken, Bond & SkillTree
local function ProcessHeroProgression(snap, now)
	if not snap then -- [SỬA]
		return
	end
	local hasUrgentHeroWork = (Config.TeamAndHeroes.AutoEquipBestTeam and snap.NeedTeamUpdate and #snap.BestTeam4 > 0 and ScriptStorage.PlayerData.ActiveInstance ~= "ElemRush")
		or (Config.TeamAndHeroes.AutoApplyDuplicates and #snap.PendingDupes > 0)
		or (Config.TeamAndHeroes.UseSecretItemsFromBag and #snap.BagSecretStacks > 0)
		or (Config.TeamAndHeroes.AutoLevelHeroes and snap.ScrollPlan and #snap.ScrollPlan > 0)
		or (Config.TeamAndHeroes.AutoAwakenMythics and #snap.AwakenCandidates > 0) -- [THÊM MỚI]
	local heroGap = hasUrgentHeroWork and 1.2 or 5.0 -- [SỬA] khi có tướng mới mạnh hơn / cần lên cấp / Awaken thì thực thi liên tục mỗi 1.2s
	if (now - ScriptStorage.Stats.LastHeroManageClock) < heroGap then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastHeroManageClock = now

	if Config.TeamAndHeroes.AutoEquipBestTeam and snap.NeedTeamUpdate and #snap.BestTeam4 > 0 and ScriptStorage.PlayerData.ActiveInstance ~= "ElemRush" then -- [SỬA] đưa SetTeam lên ĐẦU TIÊN để tướng mạnh mới vào đội ngay tức thì
		SetTask(string.format("Optimizing %d-Hero Squad Live (Front Tanks + Back DPS)", #snap.BestTeam4), "TeamBuilder", "Calling Remotes.SetTeam()")
		InvokeGameAction("SetTeam", snap.BestTeam4)
		task.wait(0.2) -- [SỬA]
	end

	if Config.TeamAndHeroes.AutoApplyDuplicates and #snap.PendingDupes > 0 then
		for i = 1, math.min(8, #snap.PendingDupes) do -- [SỬA] cộng tối đa 8 lượt Grade trùng mỗi nhịp
			local hKey = snap.PendingDupes[i]
			InvokeGameAction("LevelUpHero", "dupe", hKey)
			task.wait(0.1) -- [SỬA]
		end
	end

	if Config.TeamAndHeroes.UseSecretItemsFromBag and #snap.BagSecretStacks > 0 then
		local st = snap.BagSecretStacks[1]
		SetTask("Unlocking Bag Secret Hero: " .. tostring(st.Name), "HeroProgression", "Calling Level('secret')")
		InvokeGameAction("LevelUpHero", "secret", st.StackKey)
		task.wait(0.25) -- [SỬA]
	end

	if Config.TeamAndHeroes.AutoLevelHeroes and snap.ScrollPlan and #snap.ScrollPlan > 0 then -- [SỬA] thực thi kế hoạch chia đều XP Scrolls (kéo con thấp bằng đội rồi nâng đều cả 4 con)
		for i = 1, math.min(12, #snap.ScrollPlan) do -- [SỬA]
			local step = snap.ScrollPlan[i]
			InvokeGameAction("LevelUpHero", "scroll", step.Key, step.ScrollId, step.Qty) -- [SỬA] thêm tham số 'scroll' đứng đầu khớp Client.LevelUI:421
			task.wait(0.1) -- [SỬA]
		end
	end

	if Config.TeamAndHeroes.AutoAwakenMythics and #snap.AwakenCandidates > 0 then
		for i = 1, math.min(2, #snap.AwakenCandidates) do -- [SỬA] cho phép thức tỉnh tối đa 2 tướng Lv.60/nhịp thay vì kẹt từng con mỗi 6s
			local cand = snap.AwakenCandidates[i] -- [SỬA]
			if cand.CanAwaken then
				SetTask("Awakening Hero: " .. tostring(cand.Name), "Awakening", "Calling Remotes.Evolve()")
				InvokeGameAction("AwakenHero", cand.Key)
				task.wait(0.25) -- [SỬA]
			elseif cand.CanCraftMedal then
				SetTask(string.format("Crafting Awakening Medal for %s (%s Ore)", cand.Name, FormatNumber(cand.MedalOreCost)), "Awakening", "Calling Evolve(key, 'craftmedal')") -- [SỬA]
				InvokeGameAction("AwakenHero", cand.Key, "craftmedal") -- [SỬA] đúng thứ tự (heroKey, "craftmedal") khớp Client.UI:L8709
				task.wait(0.25) -- [SỬA]
			end
		end -- [THÊM MỚI]
	end

	if Config.TeamAndHeroes.AutoBondFocus and snap.BondFocusTarget and snap.BondFocusTarget ~= snap.BondCurrentFocus then
		InvokeGameAction("Bond", "focus", snap.BondFocusTarget)
		task.wait(0.15) -- [SỬA]
	end

	if Config.TeamAndHeroes.AutoSkillTree and snap.SkillSpendTarget then
		local t = snap.SkillSpendTarget
		local okSk, resSk = InvokeGameAction("SkillAction", "spend", t.Key, t.Branch) -- [SỬA] chuẩn 3 tham số Client.SkillUI:71
		if (not okSk or (type(resSk) == "table" and resSk.ok == false)) and t.BranchIdx and t.Branch ~= t.BranchIdx then -- [THÊM MỚI] dự phòng chỉ số nhánh
			InvokeGameAction("SkillAction", "spend", t.Key, t.BranchIdx) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		task.wait(0.15) -- [SỬA]
	end
end

-- [THÊM MỚI] Phân hệ 5: Tự Động Đeo Pet Mạnh Nhất, Ấp Trứng Pet/Beast, Khóa Pet Hiếm, Fuse Nâng Sao & Bán Từng Con Cũ
local function ProcessPets(snap, now)
	if not snap then -- [SỬA]
		return
	end
	local hasUrgentPetWork = (Config.SummonAndRoll.AutoEquipBestPet and #tostring(snap.BestPetUid or "") > 0 and snap.BestPetUid ~= snap.EquippedPetUid)
		or (snap.BestPetCharmUpgrade ~= nil) -- [THÊM MỚI]
		or (#snap.PetsToLock > 0)
		or (snap.PetsToUnlock and #snap.PetsToUnlock > 0)
		or (Config.SummonAndRoll.AutoSellExtraPets ~= false and snap.PetsToSell and #snap.PetsToSell > 0)
		or (snap.PetRoom > 0 and ((Config.SummonAndRoll.AutoHatchWinterEggs and (snap.WinterEggs or 0) > 0) or (Config.SummonAndRoll.AutoHatchBeastEggs and snap.BeastEggs > 0) or (Config.SummonAndRoll.AutoHatchPetEggs and snap.PetEggs > 0))) -- [SỬA] tuân thủ tuyệt đối Config cho cả 3 loại trứng (Winter/Beast/Pet)
		or (Config.SummonAndRoll.AutoFusePets and snap.PetFusePairs and #snap.PetFusePairs > 0)
		or (Config.SummonAndRoll.AutoOpenCharmCapsules ~= false and snap.AvailableCapsules and #snap.AvailableCapsules > 0) -- [SỬA] tuân thủ Config AutoOpenCharmCapsules
	local petGap = hasUrgentPetWork and 1.5 or 6.0 -- [SỬA] chạy liên tục mỗi 1.5s khi có Pet xịn chưa đeo / trứng chưa ấp / Pet cần ghép hoặc bán
	if (now - ScriptStorage.Stats.LastPetManageClock) < petGap then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastPetManageClock = now

	-- [SỬA] ƯU TIÊN SỐ 1: Đeo ngay Pet mạnh nhất lên người trước mọi thao tác ấp/ghép/bán để tăng chỉ số tức thì!
	if Config.SummonAndRoll.AutoEquipBestPet and #snap.BestPetUid > 0 and snap.BestPetUid ~= snap.EquippedPetUid then
		SetTask("Equipping strongest Pet in Pet Bag...", "PetManager", "Calling Pet('equip')")
		InvokeGameAction("PetAction", "equip", snap.BestPetUid)
		task.wait(0.2) -- [SỬA]
	end

	-- [THÊM MỚI] Đeo ngay Pet Charm (% HP & ATK) mạnh nhất đang có trong kho lên Pet đang kích hoạt (khớp PetSkinUI:L0398)
	if snap.BestPetCharmUpgrade then -- [THÊM MỚI]
		local ch = snap.BestPetCharmUpgrade -- [THÊM MỚI]
		SetTask(string.format("Equipping stronger Pet Charm (+%d%% HP/ATK)...", ch.BoostPct), "PetManager", "Calling Pet('skin', skinKey, petId)") -- [THÊM MỚI]
		InvokeGameAction("PetAction", "skin", ch.SkinKey, ch.PetId) -- [THÊM MỚI]
		task.wait(0.2) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	if #snap.PetsToLock > 0 then -- luôn khóa toàn bộ Pet Mythic+/Shiny/Limited/KeepList trên Server TRƯỚC khi bán dọn kho
		for i = 1, math.min(8, #snap.PetsToLock) do -- [SỬA]
			InvokeGameAction("PetAction", "lock", snap.PetsToLock[i], true)
			task.wait(0.1) -- [SỬA]
		end
	else
		if snap.PetsToUnlock and #snap.PetsToUnlock > 0 then
			for i = 1, math.min(6, #snap.PetsToUnlock) do -- [SỬA]
				InvokeGameAction("PetAction", "lock", snap.PetsToUnlock[i], false)
				task.wait(0.1) -- [SỬA]
			end
		end
		if Config.SummonAndRoll.AutoSellExtraPets ~= false and snap.PetsToSell and #snap.PetsToSell > 0 then -- [SỬA] gọi lệnh bán TỪNG CON Pet Rare..Legendary cũ đã bị thay thế (đã bỏ hẳn lệnh bán gom Pet('extras')!)
			SetTask(string.format("Selling %d obsolete Rare..Legendary Pet(s) individually...", math.min(8, #snap.PetsToSell)), "PetManager", "Calling Pet('sell', uid)") -- [SỬA]
			for i = 1, math.min(8, #snap.PetsToSell) do -- [SỬA]
				InvokeGameAction("PetAction", "sell", snap.PetsToSell[i])
				task.wait(0.12) -- [SỬA]
			end
		end
	end

	if snap.PetRoom > 0 then
		if Config.SummonAndRoll.AutoHatchWinterEggs and (snap.WinterEggs or 0) > 0 then -- [THÊM MỚI] ấp Winter Egg theo Config (khớp PetsUI:L5523)
			local qty = math.min(10, snap.WinterEggs, snap.PetRoom) -- [THÊM MỚI]
			SetTask(string.format("Hatching x%d Winter Egg(s) (Target: Aurora Wolf / Frost Chimera)", qty), "PetManager", "Calling PixelmasCrystal('winter_egg', have, qty)") -- [THÊM MỚI]
			local ok = InvokeGameAction("PixelmasCrystal", "winter_egg", snap.WinterEggs, qty) -- [THÊM MỚI]
			if ok then -- [THÊM MỚI]
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty -- [THÊM MỚI]
			end -- [THÊM MỚI]
			task.wait(0.25) -- [THÊM MỚI]
		elseif Config.SummonAndRoll.AutoHatchBeastEggs and snap.BeastEggs > 0 then
			local qty = math.min(10, snap.BeastEggs, snap.PetRoom)
			SetTask(string.format("Hatching x%d Beast Egg(s) (Target: Ten-Tails 0.5%%)", qty), "PetManager", "Calling Pet('beast', qty)")
			local ok = InvokeGameAction("PetAction", "beast", qty)
			if ok then
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty
			end
			task.wait(0.25) -- [SỬA]
		elseif Config.SummonAndRoll.AutoHatchPetEggs and snap.PetEggs > 0 then
			local qty = math.min(10, snap.PetEggs, snap.PetRoom)
			SetTask(string.format("Hatching x%d Pet Egg(s) (Target: Wish Dragon / Cursed Queen)", qty), "PetManager", "Calling Pet('hatch', qty)")
			local ok = InvokeGameAction("PetAction", "hatch", qty)
			if ok then
				ScriptStorage.Stats.EggsHatched = ScriptStorage.Stats.EggsHatched + qty
			end
			task.wait(0.25) -- [SỬA]
		end
	end

	if Config.SummonAndRoll.AutoFusePets and snap.PetFusePairs and #snap.PetFusePairs > 0 then -- [SỬA] tự ghép từng cặp Pet trùng lên tới 4 cặp/nhịp
		for i = 1, math.min(4, #snap.PetFusePairs) do -- [THÊM MỚI]
			local fp = snap.PetFusePairs[i] -- [THÊM MỚI]
			InvokeGameAction("PetAction", "fuse", fp.TargetUid, fp.FodderUid)
			task.wait(0.15) -- [SỬA]
		end -- [THÊM MỚI]
	end

	if Config.SummonAndRoll.AutoOpenCharmCapsules ~= false and snap.AvailableCapsules and #snap.AvailableCapsules > 0 then -- [SỬA] sửa ngược tham số theo PetSkinUI:L1042 -> Pet("capsule", cap.Id, qty) & tuân thủ Config!
		for _, cap in ipairs(snap.AvailableCapsules) do -- [THÊM MỚI]
			local qty = math.min(10, tonumber(cap.Count) or 1) -- [THÊM MỚI]
			if qty > 0 then -- [THÊM MỚI]
				SetTask(string.format("Opening x%d %s...", qty, tostring(cap.Name or "Charm Capsule")), "PetManager", "Calling Pet('capsule', capId, qty)") -- [THÊM MỚI]
				InvokeGameAction("PetAction", "capsule", cap.Id, qty) -- [SỬA] đúng thứ tự (capId, qty) xác minh từ PetSkinUI:L1042
				task.wait(0.2) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
end

-- [THÊM MỚI] Phân hệ 6: Tự Quay Crest, Tự Chốt Lệnh Chọn Crest Xịn Hơn & Tự Ẩn Bảng Thông Báo Crest
local function HideCrestOverlays() -- [THÊM MỚI] tự ẩn bảng CrestRoll / CrestResult để không bao giờ đứng che màn hình
	pcall(function() -- [THÊM MỚI]
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") -- [THÊM MỚI]
		local rb = pgui and pgui:FindFirstChild("RollBrawl") -- [THÊM MỚI]
		if not rb then -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		for _, ovName in ipairs({ "CrestRoll", "CrestResult", "CrestConfirm" }) do -- [THÊM MỚI]
			local ov = rb:FindFirstChild(ovName, true) -- [THÊM MỚI]
			if ov and ov:IsA("GuiObject") and ov.Visible then -- [THÊM MỚI]
				ov.Visible = false -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]
end -- [THÊM MỚI]

local function ProcessCrests(snap, now)
	if not snap or not Config.SummonAndRoll.AutoRollCrests then -- [SỬA]
		return
	end
	if not snap.CrestPending then -- [THÊM MỚI] không còn crestPending trên Server thì ẩn luôn bảng thông báo Crest nếu còn kẹt trên UI
		HideCrestOverlays() -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local crestGap = (snap.CrestPending ~= nil) and 0.25 or ((snap.CrestRollTarget ~= nil and snap.CrestTokens >= 1) and 0.55 or 2.0) -- [SỬA] chốt crestPending tức thì 0.25s & roll liên tục 0.55s/nhịp
	if (now - ScriptStorage.Stats.LastCrestRollClock) < crestGap then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastCrestRollClock = now

	if snap.CrestPending then
		local cp = snap.CrestPending
		InvokeGameAction("RollCrest", cp.Action) -- [SỬA] script gọi thẳng Remote Crest("replace" | "keep") để tự chọn viên xịn hơn
		HideCrestOverlays() -- [SỬA] tự ẩn bảng so sánh Crest ngay sau khi đã gọi lệnh chọn
		DebugLog("CREST", string.format("Resolved crestPending (%s -> %s vs %s)", cp.Action, tostring(cp.NewName), tostring(cp.OldName)))
		task.wait(0.15) -- [SỬA]
		return
	end

	if snap.CrestRollTarget and snap.CrestTokens >= 1 then -- [SỬA] thực thi đúng 3 giai đoạn Crest (FillEmpty -> StepUp xoay vòng -> SecretBatch 1,000 Token)
		local tgt = snap.CrestRollTarget -- [THÊM MỚI]
		local hKey = tgt.HeroKey -- [THÊM MỚI]
		local phase = tostring(tgt.Phase or "StepUp") -- [THÊM MỚI]
		local teamCnt = math.max(1, tonumber(tgt.TeamCount) or 4) -- [THÊM MỚI]

		if phase == "FillEmpty" then -- [THÊM MỚI] Giai đoạn 0: quay đúng 1 lần gắn ngay cho tướng chưa có Crest, lần lượt đủ 4 con
			InvokeGameAction("RollCrest", "roll", hKey) -- [THÊM MỚI] khớp Client.CrestsUI:1304
			ScriptStorage.Stats.CrestRoundRobinIdx = ((tonumber(tgt.SlotIdx) or 1) % teamCnt) + 1 -- [THÊM MỚI]
			return -- [THÊM MỚI]
		elseif phase == "StepUp" then -- [THÊM MỚI] Giai đoạn 1: xoay vòng 1 -> 2 -> 3 -> 4 nâng từng nấc lên Mythic đúng vai trò (tự skip con đã xong)
			ScriptStorage.Stats.CrestRoundRobinIdx = ((tonumber(tgt.SlotIdx) or 1) % teamCnt) + 1 -- [THÊM MỚI] chuyển con trỏ sang tướng kế tiếp ngay sau lượt của tướng này
			local curR = tonumber(tgt.CurR) or 1 -- [THÊM MỚI]
			if curR < 3 then -- [THÊM MỚI] đang đeo Common/Epic -> quay lẻ để bắt cả viên cùng bậc hợp hệ hơn lẫn Epic/Legendary/Mythic mới
				local tries = (curR <= 1) and 1 or math.min(2, snap.CrestTokens) -- [THÊM MỚI]
				for _ = 1, tries do -- [THÊM MỚI]
					local okR, resR = InvokeGameAction("RollCrest", "roll", hKey) -- [THÊM MỚI]
					if not okR or (type(resR) == "table" and (resR.pending or (type(resR.res) == "table" and resR.res.pending))) then -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
					task.wait(0.12) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			else -- [THÊM MỚI] đã đeo Legendary (r=3) hoặc Mythic lệch hệ (r=4) -> thử tối đa 4 lượt 'auto' săn Mythic+ rồi nhường lượt cho con kế
				for _ = 1, math.min(4, snap.CrestTokens) do -- [THÊM MỚI]
					local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, 4 }) -- [THÊM MỚI]
					if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
					task.wait(0.12) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- [THÊM MỚI] Pha PityCarry (sát mốc 10,000 Secret Pity): chỉ quay đúng số lượt còn thiếu bằng 'auto' từng lượt để nổ Secret là dừng ngay, không đốt dư 100 Token!
		if phase == "PityCarry" then -- [THÊM MỚI]
			local needRolls = math.min(tonumber(tgt.RollsToPity) or 12, snap.CrestTokens, 6) -- [THÊM MỚI]
			for _ = 1, math.max(1, needRolls) do -- [THÊM MỚI]
				local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, 5 }) -- [THÊM MỚI]
				if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then -- [THÊM MỚI]
					break -- [THÊM MỚI]
				end -- [THÊM MỚI]
				task.wait(0.12) -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]

		-- Giai đoạn 2 (SecretBatch >= 1,000 Token): xả tốc độ tối đa săn Secret Crest (r=5)
		local budget = math.max(1, snap.CrestTokens - 20) -- [SỬA]
		if (snap.RawPassOwn and snap.RawPassOwn.instantcrest) or not ScriptStorage.Stats.ProbedBulkCrest then -- [THÊM MỚI]
			ScriptStorage.Stats.ProbedBulkCrest = true -- [THÊM MỚI]
			local okB, resB = InvokeGameAction("RollCrest", "bulk", { hKey, math.min(100, budget) }) -- [THÊM MỚI] khớp Client.CrestsUI:2059
			if okB and type(resB) == "table" and resB.ok == true then -- [THÊM MỚI]
				ScriptStorage.Stats.BulkCrestSupported = true -- [THÊM MỚI]
				return -- [THÊM MỚI]
			end -- [THÊM MỚI]
		elseif ScriptStorage.Stats.BulkCrestSupported then -- [THÊM MỚI]
			InvokeGameAction("RollCrest", "bulk", { hKey, math.min(100, budget) }) -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		for _ = 1, math.min(6, budget) do -- [SỬA] xả nhanh 6 lượt/nhịp qua endpoint 'auto' tìm thẳng Secret Crest (bậc 5)
			local okA, resA = InvokeGameAction("RollCrest", "auto", { hKey, 5 }) -- [SỬA]
			if not okA or type(resA) ~= "table" or not resA.ok or type(resA.res) ~= "table" or resA.res.hit or resA.res.out or resA.res.pending then -- [THÊM MỚI]
				break -- [THÊM MỚI]
			end -- [THÊM MỚI]
			task.wait(0.12) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end
end

-- [THÊM MỚI] Phân hệ 7: Tự Nấu & Ăn Buff Kitchen (Ramen) Theo Ngữ Cảnh Farm / Boss Raid
local function ProcessCooking(snap, now, isBossContext)
	if not snap or not Config.Cooking.AutoCookAndEat or (now - ScriptStorage.Stats.LastCookClock) < 20.0 then
		return
	end
	ScriptStorage.Stats.LastCookClock = now

	local active = snap.ActiveMeal
	if active and active.Left > 300 then
		return
	end

	local prefName = isBossContext and Config.Cooking.BossRaidFood or Config.Cooking.FarmingFood
	local prefId = FOOD_NAME_TO_ID[string.lower(tostring(prefName or ""))]
	local fallbackId = FOOD_NAME_TO_ID[string.lower(tostring(Config.Cooking.FallbackFood or ""))]

	local order = isBossContext
		and { "parfait", prefId, "dragonbun", "sushi", "firecurry", fallbackId, "meatbone", "dango" }
		or { "parfait", prefId, "taiyaki", "dragonbun", "sushi", fallbackId, "meatbone", "dango" }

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

-- [THÊM MỚI] Phân hệ 8: Quản Lý Trang Bị, Auto-Salvage, Khóa Đồ Hiếm, Đeo Đồ Tốt Nhất, Upgrade & Limit Break
local function EquipGearSafe(op)
	local cached = ScriptStorage.Stats.GearEquipOrder
	if cached == "id_key_slot" then
		return InvokeGameAction("GearAction", "equip", op.GearId, op.HeroKey, op.Slot)
	elseif cached == "key_slot_id" then
		return InvokeGameAction("GearAction", "equip", op.HeroKey, op.Slot, op.GearId)
	end
	-- Tự phát hiện thứ tự tham số chuẩn ngay lần gắn đầu tiên và lưu cache (ưu tiên key_slot_id chuẩn Screens.Menus.Pickers:L0345)
	local ok2, res2 = InvokeGameAction("GearAction", "equip", op.HeroKey, op.Slot, op.GearId) -- [SỬA]
	if ok2 and type(res2) == "table" and res2.ok == true then -- [SỬA]
		ScriptStorage.Stats.GearEquipOrder = "key_slot_id" -- [SỬA]
		return ok2, res2 -- [SỬA]
	end -- [SỬA]
	local ok1, res1 = InvokeGameAction("GearAction", "equip", op.GearId, op.HeroKey, op.Slot) -- [SỬA]
	if ok1 and type(res1) == "table" and res1.ok == true then -- [SỬA]
		ScriptStorage.Stats.GearEquipOrder = "id_key_slot" -- [SỬA]
		return ok1, res1 -- [SỬA]
	end -- [SỬA]
	return ok2, res2
end

local function ProcessGearAndBlacksmith(snap, now)
	if not snap then -- [SỬA]
		return
	end
	local hasUrgentGearWork = (Config.Blacksmith.AutoGearAutoSalvage and not snap.AutoKeepConfigured)
		or (Config.Blacksmith.AutoLockBestGear and #snap.GearToLock > 0)
		or (snap.GearSmithPending ~= nil)
		or (Config.Blacksmith.AutoEquipBestGear and (snap.CraftableGearPieceKey ~= nil or #snap.GearEquipOps > 0))
		or (Config.Blacksmith.AutoGearAutoSalvage and ((snap.BenchGearToUnequip and #snap.BenchGearToUnequip > 0) or (snap.BagGearToSalvage and #snap.BagGearToSalvage > 0)))
		or (Config.Blacksmith.AutoUpgradeGear and snap.GearUpgradeId ~= nil)
		or (Config.Blacksmith.AutoLimitBreakWithDupes and snap.GearLimitBreak ~= nil) -- [THÊM MỚI]
	local gearGap = hasUrgentGearWork and 1.5 or 6.0 -- [SỬA] chạy liên tục mỗi 1.5s khi có trang bị mạnh hơn cần thay / nâng cấp / bán từng món
	if (now - ScriptStorage.Stats.LastGearManageClock) < gearGap then -- [SỬA]
		return
	end
	ScriptStorage.Stats.LastGearManageClock = now

	if Config.Blacksmith.AutoGearAutoSalvage and not snap.AutoKeepConfigured and (now - ScriptStorage.Stats.LastAutoKeepSync) >= 3.0 then -- [SỬA] đồng bộ bảng DesiredAutoKeep động (cách 2 bậc) ngay khi đội hình mạnh lên hoặc mới chơi!
		ScriptStorage.Stats.LastAutoKeepSync = now
		local akTbl = type(snap.DesiredAutoKeep) == "table" and snap.DesiredAutoKeep or { -- [SỬA] mặc định đầu game giữ 100% mọi đồ ("SABCD")
			common = "SABCD", -- [SỬA]
			epic = "SABCD", -- [SỬA]
			legendary = "SABCD", -- [SỬA]
			mythic = "SABCD", -- [SỬA]
		}
		InvokeGameAction("GearAction", "autokeep", akTbl) -- [SỬA]
		task.wait(0.15) -- [SỬA]
	end

	if Config.Blacksmith.AutoLockBestGear and #snap.GearToLock > 0 then
		for i = 1, math.min(6, #snap.GearToLock) do -- [SỬA]
			InvokeGameAction("GearAction", "lock", snap.GearToLock[i], true) -- [SỬA] truyền chuẩn tham số true khớp Client.Menus:1931
			task.wait(0.1) -- [SỬA]
		end
	end

	if snap.GearSmithPending then
		InvokeGameAction("GearAction", snap.GearSmithPending.Action)
		task.wait(0.15) -- [SỬA]
	end

	if Config.Blacksmith.AutoEquipBestGear and snap.CraftableGearPieceKey then -- tự rèn phụ kiện từ Map Fragments khi 4 tướng chính chưa đeo kín 8 ô
		InvokeGameAction("GearAction", "craft", snap.CraftableGearPieceKey)
		task.wait(0.15) -- [SỬA]
	end

	if Config.Blacksmith.AutoEquipBestGear and #snap.GearEquipOps > 0 then
		SetTask(string.format("Equipping %d stronger Gear piece(s) onto Main Squad...", #snap.GearEquipOps), "Blacksmith", "Calling Gear('equip')") -- [THÊM MỚI]
		for _, op in ipairs(snap.GearEquipOps) do
			EquipGearSafe(op)
			task.wait(0.14) -- [SỬA] mặc liền mạch cả 8 ô trong 1 lượt
		end
	end

	if Config.Blacksmith.AutoGearAutoSalvage then -- Bước 1 tháo đồ tướng dự bị về Balo -> Bước 2 gọi lệnh bán TỪNG MÓN đồ thấp đã bị thay thế (không bán gom!)
		if snap.BenchGearToUnequip and #snap.BenchGearToUnequip > 0 then
			for i = 1, math.min(6, #snap.BenchGearToUnequip) do -- [SỬA]
				local uOp = snap.BenchGearToUnequip[i]
				InvokeGameAction("GearAction", "unequip", uOp.HeroKey, uOp.Slot)
				task.wait(0.12) -- [SỬA]
			end
		end
		if snap.BagGearToSalvage and #snap.BagGearToSalvage > 0 then
			for i = 1, math.min(8, #snap.BagGearToSalvage) do -- [SỬA] gọi Gear("salvage", id) bán từng món một
				InvokeGameAction("GearAction", "salvage", snap.BagGearToSalvage[i])
				task.wait(0.12) -- [SỬA]
			end
		end
	end

	if Config.Blacksmith.AutoUpgradeGear and snap.GearUpgradeId then
		for _ = 1, (Config.Blacksmith.MaxSafeUpgradeLevel or 5) do -- [SỬA] nâng thẳng lên +5 trong 1 nhịp thay vì +1 mỗi 10s
			local okUp, resUp = InvokeGameAction("GearAction", "upgrade", snap.GearUpgradeId) -- [SỬA]
			if not okUp or (type(resUp) == "table" and resUp.ok == false) then -- [THÊM MỚI] hết Gems hoặc chạm trần +5 thì dừng ngay
				break -- [THÊM MỚI]
			end -- [THÊM MỚI]
			task.wait(0.12) -- [SỬA]
		end -- [THÊM MỚI]
	end

	if Config.Blacksmith.AutoLimitBreakWithDupes and snap.GearLimitBreak then
		local lb = snap.GearLimitBreak
		InvokeGameAction("GearAction", "limit", lb.Id, lb.Fodders)
		task.wait(0.2) -- [SỬA]
	end

	if Config.Blacksmith.AutoReforgeStats and snap.Ore >= Config.Blacksmith.MinOreReserve and #ScriptStorage.OwnedGear > 0 then
		local keepSet = {}
		for _, t in ipairs(Config.Blacksmith.KeepReforgeTiers) do
			keepSet[string.upper(tostring(t))] = true
		end
		keepSet["X"] = true
		keepSet["S+"] = true
		local mythicPlusNames = { Mythic = true, Limited = true, Secret = true, Divine = true } -- [THÊM MỚI] nhận diện chuẩn Mythic+ cả theo tên lẫn RarityIdx
		for _, g in ipairs(ScriptStorage.OwnedGear) do
			local isMythicPlus = (g.RarityIdx >= 5 or mythicPlusNames[tostring(g.Rarity or "")] == true) and (tostring(g.Rarity or "") ~= "Legendary") -- [THÊM MỚI] không tốn Ore tẩy đồ Legendary mặc tạm
			if g.InMainTeam and isMythicPlus and not keepSet[string.upper(g.Grade or "")] then -- [SỬA] tự tẩy cả 8 món Mythic+ đang mặc trên đội chính (bao gồm cả 4 món đồ cuối trong KeepList.Gear)
				local targetTier = Config.Blacksmith.KeepReforgeTiers[1] or "S"
				InvokeGameAction("GearAction", "autoreforge", { g.Id, targetTier }) -- [SỬA] truyền dạng bảng {id, tier} khớp Client.BlacksmithUI:1511
				task.wait(0.25)
				break
			end
		end
	end
end

-- [THÊM MỚI] Phân hệ 9: Đẩy thông báo nổ đồ Divine/Secret từ Luồng 2A ra Discord trên Luồng 2B sạch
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
			SendItemDropWebhook(rec) -- [SỬA] gọi thẳng webhook nổ đồ độc lập
		end)
	end
end

-- [THÊM MỚI] Phân hệ 9B: Sự kiện Pixelmas Update 4 — Tự nhận Daily Quests + Bonus, Mua Full Shop đúng thứ tự & Quay Frost Crystal
local function ProcessPixelmasEvent(snap, now) -- [THÊM MỚI]
	local px = snap and snap.Pixelmas or nil
	if not px or not px.Active then
		return
	end
	local hasWork = (#px.ClaimSlots > 0) or (px.NextShopBuy ~= nil) or (px.CrystalOpenBatch ~= nil)
	local pxGap = hasWork and 0.65 or 3.0
	if (now - ScriptStorage.Stats.LastPixelmasClock) < pxGap then
		return
	end
	ScriptStorage.Stats.LastPixelmasClock = now

	-- 1. Nhận ngay toàn bộ nhiệm vụ ngày Pixelmas (slot 1..5 & slot 6 Bonus +120 Shards) — xác minh V6C/V6D PixelmasUI:L1799, L2313
	if #px.ClaimSlots > 0 then
		for _, cs in ipairs(px.ClaimSlots) do
			SetTask(string.format("Claiming Pixelmas Quest: %s (+%d Shards)", cs.Title, cs.Reward), "PixelmasEvent", "Calling PixelmasClaim(curDay, slot)")
			InvokeGameAction("PixelmasClaim", px.CurDay, cs.Slot)
			task.wait(0.15)
		end
		return
	end

	-- 2. Mua Shop Pixelmas theo đúng thứ tự: DAILY (Pet Egg -> Arena Ticket -> 1,000 Ore -> 250 Crest Tokens) + giữ quỹ 3,475 ngày mai -> LIFETIME — xác minh V6D PixelmasUI:L1500, L2345
	if px.NextShopBuy then
		local b = px.NextShopBuy
		SetTask(
			string.format("Buying Pixelmas %s Shop: %s (%d Shards)", b.Daily and "Daily" or "Lifetime", b.Name, b.Price),
			"PixelmasEvent",
			string.format("Shards: %s | Tomorrow Reserve: %s", FormatNumber(px.Shards), FormatNumber(px.TomorrowReserve))
		)
		InvokeGameAction("PixelmasBuy", b.CurDay, b.Id, b.Purchased, b.Price)
		task.wait(0.2)
		return
	end

	-- 3. Khi đã mua sạch Full Shop + giữ đủ quỹ ngày mai -> xả Shards dư quay Frost Crystal (x10 / x3 / x1) — xác minh V6C PixelmasUI:L2014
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

local function RunFastProgressionPass(snap, now) -- [SỬA] cách ly pcall từng phân hệ để 1 lỗi cục bộ không bao giờ làm kẹt các phân hệ khác hoặc luồng chiến đấu!
	local function runStep(stepName, fn) -- [THÊM MỚI]
		local okSt, errSt = pcall(fn) -- [THÊM MỚI]
		if not okSt then -- [THÊM MỚI]
			DebugLogEvery("tick." .. stepName, "WARN", "Progression [" .. stepName .. "] error: " .. tostring(errSt), 30) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]
	runStep("Settings", function() SyncOptimalServerSettings(snap, now) end) -- [SỬA]
	runStep("Claims", function() ProcessClaimsAndCodes(snap, now) end) -- [SỬA]
	runStep("Pixelmas", function() ProcessPixelmasEvent(snap, now) end) -- [SỬA]
	runStep("Summons", function() ProcessSummons(snap, now) end) -- [SỬA]
	runStep("Heroes", function() ProcessHeroProgression(snap, now) end) -- [SỬA]
	runStep("Pets", function() ProcessPets(snap, now) end) -- [SỬA]
	runStep("Crests", function() ProcessCrests(snap, now) end) -- [SỬA]
	runStep("Gear", function() ProcessGearAndBlacksmith(snap, now) end) -- [SỬA]
end -- [SỬA]

local function RunKaitunTick()
	local pd = ScriptStorage.PlayerData
	local snap = ScriptStorage.LiveSnapshot
	local now = os.clock()

	-- [THÊM MỚI] Khi acc đã qua Tutorial (tut >= 2), thực thi ngay chuỗi Nhận thưởng + Tướng + Pet + Crest + Trang bị ở mỗi nhịp (kể cả giữa chuỗi thắng 50x liên hoàn)!
	if not snap or (tonumber(snap.Tut) or 2) >= 2 then -- [THÊM MỚI]
		RunFastProgressionPass(snap, now) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [ƯU TIÊN 0] Vượt Tutorial acc mới (tut 0->1->2) & xử lý Popup khẩn cấp (Secret Boss / Revive / RushChoice / Result)
	if HandleTutorialAndUrgentModals() then
		return
	end

	-- [ƯU TIÊN 0B] Đồng bộ thiết lập tối ưu phía server (2x/3x speed, auto combat, auto Secret Boss) & Tập trung hỏa lực (Smart Focus-Fire)
	SyncOptimalServerSettings(snap, now)
	if Config.Combat.AutoBattleAndSpecial and snap then -- [THÊM MỚI]
		if snap.FocusTargetId and snap.FocusTargetId ~= ScriptStorage.Stats.LastFocusedFoeId then -- [THÊM MỚI] gom sát thương cả 4 tướng dứt điểm Boss / quái thấp máu nhất (V12 5A)
			ScriptStorage.Stats.LastFocusedFoeId = snap.FocusTargetId -- [THÊM MỚI]
			InvokeGameAction("TargetEvent", snap.FocusTargetId) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if snap.ReadyGearCasts and #snap.ReadyGearCasts > 0 then -- [THÊM MỚI] xả ngay kỹ năng chủ động của trang bị đang sáng sẵn
			for _, gc in ipairs(snap.ReadyGearCasts) do -- [THÊM MỚI]
				InvokeGameAction("GearAbilityEvent", gc.Id, gc.Item) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [ƯU TIÊN 1..2] Nhận Offline/Daily/Group/Quests/Index/Codes, mở Boss Bags, Guild & Tavern Quest Board
	if snap and (tonumber(snap.Tut) or 2) < 2 then -- [SỬA] dự phòng khi vừa thoát Tutorial trong cùng nhịp
		ProcessClaimsAndCodes(snap, now)
	end -- [THÊM MỚI]
	ProcessGuildAndTavern(snap, now)

	-- [ƯU TIÊN 3..8] Nấu ăn Kitchen theo ngữ cảnh Boss / Farm (bỏ sạch các khóa cứng 90s/300s/600s, dùng 100% Cổng Power thông minh!)
	local mode = Config.Combat.Mode
	local curSig = (snap and snap.TeamSig) or ScriptStorage.Stats.CurrentTeamSig -- [THÊM MỚI]
	local rushGated = IsTargetPowerGated("rush:bijuu", pd.Power, curSig) -- [THÊM MỚI]
	local canPivotRaid = (pd.Level >= Config.Combat.MinLevelForRaidPivot)
		and (pd.Power >= Config.Combat.MinPowerForRaid) -- [SỬA] bỏ khóa cứng 5 phút LastRaidFailClock (mỗi Boss:Diff tự quản lý bằng Cổng Power độc lập!)
	local isBossContext = (pd.ActiveInstance == "Raid" or pd.ActiveInstance == "WorldOrGuildBoss" or pd.ActiveInstance == "BossRush" or canPivotRaid)

	ProcessCooking(snap, now, isBossContext)

	-- [ƯU TIÊN 10] Bộ định tuyến Chiến đấu thông minh (chỉ chuyển chế độ khi đang ở Infinite, KHÔNG cắt ngang trận đang đánh!)
	local sessSec = math.max(1, TimeTracker:GetSessionSeconds())
	local gemDelta = pd.Gems - (pd.StartGems or pd.Gems)
	local gemRate = (sessSec > 30) and math.floor((gemDelta / sessSec) * 3600) or 0
	local summonHint = (#tostring(ScriptStorage.Stats.SummonStatusHint or "") > 0) and (" • " .. ScriptStorage.Stats.SummonStatusHint) or "" -- [THÊM MỚI]
	local rateSubText = string.format(
		"%s • Best: W%d • Gems/hr: %s%s", -- [SỬA] hiện thêm trạng thái tích Gem/chờ Banner trên Sub Task
		tostring(pd.ActiveInstance),
		tonumber(pd.BestWave) or 0,
		FormatNumber(gemRate),
		summonHint
	)

	if pd.ActiveInstance ~= "Infinite" then
		local activeLbl = ScriptStorage.Stats.ActiveTaskLabel -- [THÊM MỚI] giữ chuỗi TASK 1 dòng gọn chuẩn UI V14
		if type(activeLbl) ~= "string" or #activeLbl == 0 then -- [THÊM MỚI]
			activeLbl = (pd.ActiveInstance == "SecretBoss" and "Secret Boss • Golden Sky Emperor")
				or (pd.ActiveInstance == "WorldOrGuildBoss" and "World Boss • Active")
				or (pd.ActiveInstance == "BossRush" and "Boss Rush • Tailed Beasts")
				or (pd.ActiveInstance == "PvP" and "Season Arena • Active")
				or string.format("%s • %s", tostring(pd.ActiveInstance), tostring(pd.WaveBanner)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		SetTask(activeLbl, pd.ActiveInstance .. "Combat", rateSubText) -- [SỬA]
		return
	end
	ScriptStorage.Stats.ActiveTaskLabel = nil -- [THÊM MỚI]

	if (now - ScriptStorage.Stats.LastCombatActionClock) < 1.2 then -- [SỬA] giảm thời gian chờ chuyển chế độ từ 5.0s xuống 1.2s để nối trận nhanh nhất có thể
		return
	end

	-- 10.1 Global World Boss (mỗi 6 tiếng, mở 1 tiếng)
	if Config.Combat.PrioritizeWorldBoss and snap and snap.WorldBossUp then -- [SỬA] luôn đánh World Boss kể cả khi vừa thua Raid/Rush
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
			ScriptStorage.Stats.ActiveTaskLabel = "World Boss • Abyssal Devil" -- [THÊM MỚI]
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "WorldBoss", "Drops: Abyssal Carapace (Secret) & World Boss Bags") -- [SỬA]
			InvokeGameAction("WorldBossAction", "fight")
			return
		end
	end

	-- 10.1B Daily Guild Boss (3 lượt/ngày — kích hoạt ngay khi vừa thoát Story/Raid về Infinite nhờ cờ GuildBossReady)
	if ScriptStorage.Stats.GuildBossReady and snap and #snap.GuildId > 0 then -- [SỬA] luôn đánh Guild Boss ngày không bị chặn bởi hồi chiêu thua Raid
		ScriptStorage.Stats.GuildBossReady = false -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now -- [THÊM MỚI]
		ScriptStorage.Stats.LastGuildTavernCheck = now - 95 -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = "Guild Boss • Daily Attempt" -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "GuildController", "Calling Remotes.Guild('bossstart')") -- [SỬA]
		InvokeGameAction("Guild", "bossstart") -- [THÊM MỚI]
		return -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [THÊM MỚI] 10.2 Season Arena (chỉ đánh khi đang ở Infinite/giữa 2 ván — KHÔNG BAO GIỜ cắt ngang trận đang đánh; tự dừng ngay khi ArenaTokens >= tổng điểm mua sạch Arena Shop tuần này!)
	if snap and snap.ArenaSeasonInfo and snap.ArenaSeasonInfo.CanFight and (now - (ScriptStorage.Stats.LastArenaActionClock or -9999)) >= 4.0 then -- [THÊM MỚI]
		local ar = snap.ArenaSeasonInfo -- [THÊM MỚI]
		ScriptStorage.Stats.LastArenaActionClock = now -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now -- [THÊM MỚI]
		if not ScriptStorage.Stats.ArenaSeasonOpened then -- [THÊM MỚI] gọi 'open' 1 lần/phiên để nhận rương hạng mùa nếu có
			ScriptStorage.Stats.ArenaSeasonOpened = true -- [THÊM MỚI]
			InvokeGameAction("ArenaSeason", "open") -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if ar.NeedPvpTeamSave and #snap.BestTeam4 >= 4 then -- [THÊM MỚI] tự đồng bộ Slot 5 PvP theo đội mạnh nhất trước khi đánh
			InvokeGameAction("TeamSave", ar.PvpSlot, snap.BestTeam4) -- [THÊM MỚI]
			task.wait(0.2) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local maxSame = tonumber(ar.SamePlayerMax) or 5 -- [SỬA] thuần Lua không gọi module game trên luồng Automation (tuân thủ Rule 11 Thread Capability)
		local myPwr = math.max(1, tonumber(pd.Power) or tonumber(snap.Power) or 1) -- [THÊM MỚI]
		local myPts = tonumber(ar.MyPoints) or 0 -- [THÊM MỚI]
		local fightsMap = type(ar.FightsTodayMap) == "table" and ar.FightsTodayMap or {} -- [THÊM MỚI]
		local function extractOppArray(resTbl) -- [THÊM MỚI] tự nhận diện mảng đối thủ (list/opponents/opps/pool/targets/rows) trả về từ ArenaSeason('find'|'refresh')
			if type(resTbl) ~= "table" then return nil end -- [THÊM MỚI]
			for _, k in ipairs({ "list", "opponents", "opps", "pool", "targets", "rows", "entries" }) do -- [THÊM MỚI]
				if type(resTbl[k]) == "table" and #resTbl[k] > 0 then return resTbl[k] end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			for _, v in pairs(resTbl) do -- [THÊM MỚI]
				if type(v) == "table" and #v > 0 and type(v[1]) == "table" and (v[1].userId ~= nil or v[1].id ~= nil) then -- [THÊM MỚI]
					return v -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return nil -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local function pickBestArenaOpp(oppList) -- [THÊM MỚI] ưu tiên đối thủ yếu hơn hẳn (<=90% Power) có WIN +PTS cao nhất (bằng điểm chọn Power thấp hơn); tránh đánh quá 5 lần/người/ngày
			if type(oppList) ~= "table" then return nil, false end -- [THÊM MỚI]
			local safeTier, fallbackTier = {}, {} -- [THÊM MỚI]
			for _, opp in ipairs(oppList) do -- [THÊM MỚI]
				if type(opp) == "table" then -- [THÊM MỚI]
					local uid = opp.userId or opp.id -- [THÊM MỚI]
					local fought = tonumber(opp.fought) or tonumber(opp.fights) or tonumber(opp.today) or (uid ~= nil and fightsMap[tostring(uid)]) or 0 -- [SỬA]
					local blocked = (opp.canFight == false) or (opp.locked == true) or (tonumber(opp.left) == 0) or (fought >= maxSame) -- [THÊM MỚI]
					if uid ~= nil and not blocked then -- [THÊM MỚI]
						local oppPwr = tonumber(opp.power) or tonumber(opp.pwr) or 0 -- [THÊM MỚI]
						local oppPts = tonumber(opp.points) or tonumber(opp.pts) or tonumber(opp.rating) or 0 -- [THÊM MỚI]
						local winPts = tonumber(opp.win) or tonumber(opp.winPts) or math.clamp(math.floor((oppPts - myPts) / 20 + 30 + 0.5), 10, 50) -- [SỬA] công thức chính xác Shared.ArenaSeason:L0181
						local rec = { UserId = uid, Name = tostring(opp.name or uid), Power = oppPwr, WinPts = winPts } -- [THÊM MỚI]
						if oppPwr > 0 and oppPwr <= (myPwr * 0.90) then -- [THÊM MỚI] nhóm thắng chắc: yếu hơn ta ít nhất 10% Power
							table.insert(safeTier, rec) -- [THÊM MỚI]
						else -- [THÊM MỚI]
							table.insert(fallbackTier, rec) -- [THÊM MỚI]
						end -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if #safeTier > 0 then -- [THÊM MỚI] trong nhóm dễ thắng, chọn người + nhiều điểm WIN nhất; bằng điểm thì chọn người yếu nhất
				table.sort(safeTier, function(a, b) -- [THÊM MỚI]
					if a.WinPts ~= b.WinPts then return a.WinPts > b.WinPts end -- [THÊM MỚI]
					return a.Power < b.Power -- [THÊM MỚI]
				end) -- [THÊM MỚI]
				return safeTier[1], true -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if #fallbackTier > 0 then -- [THÊM MỚI] không có ai <=90% -> chọn người yếu nhất (ưu tiên <=102% Power trước)
				table.sort(fallbackTier, function(a, b) -- [THÊM MỚI]
					if a.Power ~= b.Power then return a.Power < b.Power end -- [THÊM MỚI]
					return a.WinPts > b.WinPts -- [THÊM MỚI]
				end) -- [THÊM MỚI]
				return fallbackTier[1], false -- [THÊM MỚI]
			end -- [THÊM MỚI]
			return nil, false -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local okFd, fdRes = InvokeGameAction("ArenaSeason", "find") -- [THÊM MỚI]
		if okFd and type(fdRes) == "table" and fdRes.ok ~= false then -- [THÊM MỚI]
			local oppList = extractOppArray(fdRes) -- [THÊM MỚI]
			local bestOpp, isEasy = pickBestArenaOpp(oppList) -- [THÊM MỚI]
			if (not isEasy) and (ar.RefreshesLeft or 0) > 0 then -- [THÊM MỚI] toàn đối thủ mạnh (>90% Power) và còn lượt Refresh miễn phí -> đổi danh sách dễ ăn & nhiều điểm hơn
				local okRf, rfRes = InvokeGameAction("ArenaSeason", "refresh") -- [THÊM MỚI]
				if okRf and type(rfRes) == "table" and rfRes.ok ~= false then -- [THÊM MỚI]
					local rfList = extractOppArray(rfRes) -- [THÊM MỚI]
					local rfOpp = pickBestArenaOpp(rfList) -- [THÊM MỚI]
					if rfOpp then bestOpp = rfOpp end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if bestOpp then -- [THÊM MỚI]
				ScriptStorage.Stats.ActiveTaskLabel = string.format("Season Arena • vs %s", tostring(bestOpp.Name)) -- [THÊM MỚI]
				SetTask(ScriptStorage.Stats.ActiveTaskLabel, "SeasonArena", "Farming Arena Tokens for Weekly Arena Shop") -- [SỬA]
				InvokeGameAction("ArenaSeason", "fight", bestOpp.UserId) -- [THÊM MỚI]
				return -- [THÊM MỚI]
			else -- [THÊM MỚI]
				DebugLogEvery("arena.noopp", "INFO", "ArenaSeason('find') returned no eligible opponent", 60) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local raidNeedsPowerFarm = (mode == "Raid") and (not snap or snap.OptimalRaidPlan == nil) -- [THÊM MỚI] khi bật Raid nhưng chưa thắng nổi Raid nào thì tự đi farm Story nâng Power

	-- [SỬA] 10.3 Story Mode 1..65 — ĐƯA LÊN TRƯỚC BOSS RUSH & KRAMPUS: acc vượt Power đẩy thông sạch các Chapter mới & bù 3 sao nhận Pet Egg trước!
	if (mode == "Story" or mode == "All" or raidNeedsPowerFarm) and snap and snap.NextStoryTarget then -- [SỬA]
		local st = snap.NextStoryTarget
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.HybridPhaseRuns = 0 -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(st.Stage) .. ":" .. tostring(st.DiffId) -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(st.Stage), st.DiffName) -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", rateSubText) -- [SỬA]
		InvokeGameAction("StoryAction", "start", st.Stage, st.DiffId)
		return
	end

	-- [THÊM MỚI] 10.3B Ưu tiên tối đa Krampus Raid sự kiện Pixelmas (đánh Blizzard liên tục khi đủ 158K, hoặc cày Normal/Nightmare cho tới khi đủ quỹ Daily+Ngày mai 3,475 Shards!)
	local pxNeedsWaves = (snap and snap.Pixelmas and snap.Pixelmas.NeedsWavesQuest == true) -- [THÊM MỚI]
	if (mode == "All" or mode == "Raid") and (not pxNeedsWaves) and snap and snap.OptimalRaidPlan and snap.OptimalRaidPlan.UrgentPixelmas then -- [THÊM MỚI]
		local rp = snap.OptimalRaidPlan -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now -- [THÊM MỚI]
		ScriptStorage.Stats.HybridModePhase = "Raid" -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Pixelmas Raid • %s [%s]", rp.BossName, rp.DiffName) -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "PixelmasRaid", rateSubText) -- [SỬA]
		local okCr, resCr = InvokeGameAction("RaidAction", "soloWinter", rp.DiffId, "krampus") -- [THÊM MỚI] xác minh V6D RaidUI:L4603
		if okCr and type(resCr) == "table" and resCr.ok == true then -- [THÊM MỚI]
			task.wait(0.25) -- [THÊM MỚI]
			InvokeGameAction("RaidAction", "start") -- [THÊM MỚI]
		end -- [THÊM MỚI]
		return -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- [SỬA] 10.4 Hourly Tailed Beast Rush (chỉ chạy sau khi đã đẩy xong Story màn mới, đúng hồi chiêu thật 1h từ data.rushClearAt & khóa tuyệt đối không đè lên trận đang mở!)
	if Config.Combat.PrioritizeTailedBeastRush and (not rushGated) and pd.Power >= Config.Combat.MinPowerForBeastRush then -- [SỬA]
		local rushUiOpen = false -- [THÊM MỚI] chốt an toàn phụ kiểm tra trực tiếp RollBrawl tránh gọi đè Rush('start') làm mất Gems
		pcall(function() -- [THÊM MỚI]
			local rb = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("RollBrawl") -- [THÊM MỚI]
			if rb then -- [THÊM MỚI]
				for _, rName in ipairs({ "GiveUpRush", "RushChoice", "RushResult", "Revive" }) do -- [THÊM MỚI]
					if IsGuiVisible(rb:FindFirstChild(rName, true)) then -- [THÊM MỚI]
						rushUiOpen = true -- [THÊM MỚI]
						break -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end) -- [THÊM MỚI]
		local rushReady = (not rushUiOpen) and (snap and ((snap.RushRestLeft or 0) <= 0) or ((now - ScriptStorage.Stats.LastBeastRushAttempt) >= 3600)) -- [SỬA]
		if rushReady and (now - ScriptStorage.Stats.LastBeastRushAttempt) >= 120 then
			ScriptStorage.Stats.LastBeastRushAttempt = now
			ScriptStorage.Stats.LastCombatActionClock = now
			ScriptStorage.Stats.ActiveTaskLabel = "Boss Rush • Tailed Beasts" -- [THÊM MỚI]
			SetTask(ScriptStorage.Stats.ActiveTaskLabel, "BeastRush", "Target: Ten-Tails (0.5%) & Mythic Tailed Beasts") -- [SỬA]
			InvokeGameAction("RushAction", "start", "bijuu")
			return
		end
	end

	-- 10.4B Elemental Rush (Endgame Power >= 350K — mỗi Boss tự lọc Cổng Power độc lập, thua hệ này vẫn đánh hệ khác!)
	if Config.Combat.AutoElementalRush and snap and snap.ElemRushTarget and pd.Power >= (snap.ElemRushTarget.MinPower or 350000) then -- [SỬA]
		local er = snap.ElemRushTarget -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.ActiveElemBossKey = "elem:" .. tostring(er.BossKey) -- [THÊM MỚI]
		if er.AssignSlot and type(er.AssignTeam) == "table" and #er.AssignTeam == 4 then -- [THÊM MỚI]
			SetTask(
				string.format("Assigning Mono-Element Team (Slot #%d) for %s...", er.AssignSlot, er.Name), -- [THÊM MỚI]
				"ElementalRush", -- [THÊM MỚI]
				"Calling TeamSave + Elem('slot') without touching main squad" -- [THÊM MỚI]
			) -- [THÊM MỚI]
			InvokeGameAction("TeamSave", er.AssignSlot, er.AssignTeam) -- [THÊM MỚI] khớp Client.TeamUI:502
			task.wait(0.2) -- [THÊM MỚI]
			InvokeGameAction("ElemRushAction", "slot", er.BossKey, er.AssignSlot) -- [THÊM MỚI] khớp Client.ElemRushUI:61
			task.wait(0.2) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Elemental Rush • %s", tostring(er.Name)) -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "ElementalRush", rateSubText) -- [SỬA]
		InvokeGameAction("ElemRushAction", "start", er.BossKey) -- [SỬA]
		return
	end

	-- 10.5 Tầng 3A: Solo Raid 24/7 (tự đánh bậc cao nhất thắng được; thua tự lùi bậc hoặc đi farm nâng Power trong 0 giây!)
	local shouldRunRaidPhase = snap and snap.OptimalRaidPlan ~= nil and (
		mode == "Raid" -- [SỬA]
		or (mode == "All" and canPivotRaid and (snap.OptimalRaidPlan.UrgentMedal or snap.BestReplayStoryTarget == nil or ScriptStorage.Stats.HybridModePhase == "Raid")) -- [SỬA]
	) -- [THÊM MỚI]
	if shouldRunRaidPhase then -- [SỬA]
		local rp = snap.OptimalRaidPlan -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now
		ScriptStorage.Stats.HybridModePhase = "Raid" -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveRaidBossKey = rp.BossKey -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveRaidDiffId = rp.DiffId -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = string.format("%s • %s [%s]", (rp.BossKey == "krampus") and "Pixelmas Raid" or "Raid Boss", rp.BossName, rp.DiffName) -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "RaidController", rateSubText) -- [SỬA]
		local raidCmd = (rp.BossKey == "krampus") and "soloWinter" or "create" -- [SỬA] Krampus dùng "soloWinter" theo V6D RaidUI:L4603; Raid thường dùng "create"
		local okCr, resCr = InvokeGameAction("RaidAction", raidCmd, rp.DiffId, rp.BossKey) -- [SỬA]
		if okCr and type(resCr) == "table" and resCr.ok == true then -- [SỬA]
			task.wait(0.25) -- [SỬA]
			InvokeGameAction("RaidAction", "start")
		end
		return
	end

	-- 10.5B Tầng 3B: Farm lặp lại màn Story cao nhất đã thắng (kể cả khi Mode == "Raid" đang cần đi farm nâng sức mạnh!)
	if (mode == "Story" or mode == "All" or raidNeedsPowerFarm) and snap and snap.BestReplayStoryTarget then -- [SỬA]
		local rpSt = snap.BestReplayStoryTarget -- [THÊM MỚI]
		ScriptStorage.Stats.LastCombatActionClock = now -- [THÊM MỚI]
		ScriptStorage.Stats.HybridModePhase = "Story" -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveStoryKey = "story:" .. tostring(rpSt.Stage) .. ":" .. tostring(rpSt.DiffId) -- [THÊM MỚI]
		ScriptStorage.Stats.ActiveTaskLabel = string.format("Story • %s [%s]", FormatStoryStage(rpSt.Stage), rpSt.DiffName) -- [THÊM MỚI]
		SetTask(ScriptStorage.Stats.ActiveTaskLabel, "StoryController", rateSubText) -- [SỬA]
		InvokeGameAction("StoryAction", "start", rpSt.Stage, rpSt.DiffId) -- [THÊM MỚI]
		return -- [THÊM MỚI]
	end -- [THÊM MỚI]

	-- 10.6 Infinite Mode Fallback (chỉ dùng cho acc mới tinh Power < 3,800 chưa qua màn 1-1 hoặc khi chọn InfiniteOnly)
	local nextMilestone = (pd.Level < 25 and "Lv.25 Trading & Lv.30 Code 50KCCU")
		or (pd.Level < 30 and "Lv.30 Code 50KCCU (+200K Gems)")
		or (pd.Level < 40 and "Lv.40 Code 100KCCU (+300K Gems)")
		or (pd.Level < 50 and "Lv.50 Codes (+450K Gems) & Auction House")
		or (pd.Level < 55 and "Lv.55 Code 310KCCU (+450K Gems)")
		or string.format("Building Team Power (%s / %s) for Raids", FormatNumber(pd.Power), FormatNumber(Config.Combat.MinPowerForRaid))

	SetTask(
		string.format("Infinite • Wave %d", tonumber(pd.CurrentWave) or 1), -- [SỬA] định dạng TASK 1 dòng gọn chuẩn UI V14
		"InfiniteWaves",
		"Next Goal: " .. tostring(nextMilestone) -- [SỬA]
	)
end

-- ============================================================================
-- 11. GIAO DIỆN RUNTIME UI V14 CHUẨN LENNOX (Thiết kế riêng cho Anime Pixel Legends) -- [SỬA]
-- ============================================================================
-- Giữ đúng 100% nhận diện thương hiệu LENNOX từ Lennox Kaitun.lua:
--   - Bảng màu tbl7, font FredokaOne, logo LENNOX (99267143273659), chữ header LENNOX HUB (88430956731908)
--   - Thanh DynamicIsland (560x52) có viền vệt sáng xanh lá, khung logo nối liền viền, Main Task / Sub Task trượt dọc
--   - Bảng Dashboard (640x470) bung từ DynamicIsland kèm LennoxBlur, co giãn UIScale vừa cả PC lẫn Mobile
--   - Bố cục cột phải 6 ô (LEVEL | POWER, GEMS | ORE, CRESTS | PET) & lưới 6 ô dưới cùng (4 Hero Slots + Gear/Bag + Wave/Drops)
--   - ĐÃ BỎ NÚT SEND WEBHOOK theo đúng yêu cầu; chân bảng giữ "Lennox Hub • The Bros", nút bật/tắt "Low CPU" gọn nhẹ và "Press me to copy bug"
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

-- [SỬA] Ghép giao diện UI V14 đã chốt từ Lennox_APL_UI_Preview_v14.lua (đã bỏ OnPreviewTaskClick)
local function BuildRuntimeUI()
	local guiParent = GetSafeGuiParent()

	SweepDestroyAllLennoxHuds(guiParent) -- [SỬA] quét xóa toàn bộ mọi bản Lennox_HUD cũ/trùng trên gethui, CoreGui và PlayerGui
	pcall(function() -- [SỬA] xóa sạch mọi bản LennoxBlur cũ
		for _, ch in ipairs(Lighting:GetChildren()) do -- [THÊM MỚI]
			if ch.Name == "LennoxBlur" then -- [THÊM MỚI]
				ch:Destroy() -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [SỬA]

	task.spawn(function() -- [SỬA] tải nền không chặn luồng dựng UI & khởi động Kaitun
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({
				"rbxassetid://99267143273659",
				"rbxassetid://88430956731908",
				"rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150",
			})
		end)
	end) -- [SỬA]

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
		FontTitle = Enum.Font.Arcade, -- [SỬA] chuyển sang font pixel đồng bộ Anime Pixel Legends
		FontBody = Enum.Font.Arcade, -- [SỬA]
		FontNumbers = Enum.Font.Arcade, -- [SỬA]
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

	local function SetFittedText(label, text, maxSize, minSize, overrideMaxW) -- [SỬA] hỗ trợ RichText (bỏ thẻ HTML khi đo bề rộng) & overrideMaxW khi UIScale < 1
		local str = tostring(text or "")
		label.Text = str
		local measureStr = label.RichText and str:gsub("<[^>]+>", "") or str -- [THÊM MỚI]
		local maxW = math.max(24, tonumber(overrideMaxW) or (label.AbsoluteSize.X > 0 and label.AbsoluteSize.X or label.Size.X.Offset)) -- [SỬA]
		for sz = maxSize, minSize, -1 do
			if TextService:GetTextSize(measureStr, sz, label.Font, Vector2.new(2000, 60)).X <= maxW then -- [SỬA]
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

	-- [SỬA] Màn đen tách riêng sang Config.BlackScreen (BoostFps không còn bật màn đen nữa)
	local BoostFpsBackdrop = NewUI("Frame", {
		Name = "BoostFpsBackdrop",
		Parent = ScreenGui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(7, 9, 15),
		Visible = (Config.BlackScreen == true), -- [SỬA] chỉ bật màn đen khi BlackScreen = true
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
		Text = "LENNOX BlackScreen Active (3D & Background Rendering Disabled)", -- [SỬA]
		ZIndex = 6,
	})

	-- [THÊM MỚI] Lớp kính mờ tối phủ xung quanh khi mở bảng Dashboard to (làm mờ dịu cả nền 2D RollBrawl + giảm chói/lag)
	local BlurDimOverlay = NewUI("Frame", {
		Name = "BlurDimOverlay",
		Parent = ScreenGui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 10, 18),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 40,
	})

	-- [SỬA] Bỏ hoàn toàn thanh dài DynamicIsland phía trên -> khi đóng bảng to chỉ thu gọn về đúng 1 Icon Logo LENNOX (kéo di chuyển tự do)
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

	-- ==================== BẢNG DASHBOARD CHÍNH (640x470) ====================
	local dashboardOpenPos = UDim2.new(0.5, 0, 0.5, 0) -- [SỬA] căn giữa hoàn hảo màn hình sau khi bỏ thanh phía trên

	local Dashboard = NewUI("Frame", {
		Name = "Dashboard",
		Parent = ScreenGui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = dashboardOpenPos,
		Size = UDim2.fromOffset(640, 470), -- [SỬA] khớp bố cục ảnh chỉnh sửa có khung Inventory 3 cột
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

	local uiConns = {} -- [SỬA] quản lý tập trung toàn bộ kết nối UI để Stop() dọn sạch không rò rỉ khi chạy lại script
	local function UpdateViewportScale()
		local cam = workspace.CurrentCamera
		local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
		DashboardScale.Scale = math.clamp(math.min(vp.X / 700, vp.Y / 540), 0.5, 1) -- [SỬA] khớp chiều cao 470px
		LogoToggleScale.Scale = math.clamp(math.min(vp.X / 700, vp.Y / 540), 0.72, 1) -- [SỬA]
	end
	if workspace.CurrentCamera then
		table.insert(uiConns, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(UpdateViewportScale)) -- [SỬA]
	end
	UpdateViewportScale()

	-- Vùng kéo bảng + ảnh chữ LENNOX HUB góc trên trái + ô trạng thái Kaitun + nút thu bảng "-"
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

	local KaitunPillBtn = NewUI("Frame", { -- [SỬA] đổi thành nhãn trạng thái tĩnh, bỏ chức năng bấm vào ô Kaitun làm Pause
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
		TextSize = 15, -- [SỬA] tăng cỡ chữ (10 -> 15), giữ nguyên ô 104x30
		ZIndex = 54,
	})
	SetFittedText(KaitunPillLabel, "Kaitun", 15, 9, 70) -- [THÊM MỚI]
	-- [SỬA] Đã bỏ sự kiện bấm Pause trên ô "Kaitun" theo yêu cầu người dùng (tránh bấm nhầm dừng farm)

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

	-- Kéo thả bảng Dashboard mượt mà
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
	table.insert(uiConns, UserInputService.InputChanged:Connect(function(input) -- [SỬA] lưu vào uiConns để ngắt sạch khi Re-execute
		if input == dragInput and isDragging and uiState.IsOpen then
			local delta = input.Position - dragStartPos
			Dashboard.Position = UDim2.new(frameStartPos.X.Scale, frameStartPos.X.Offset + delta.X, frameStartPos.Y.Scale, frameStartPos.Y.Offset + delta.Y)
			dashboardOpenPos = Dashboard.Position
		end
	end)) -- [SỬA]

	-- Hàm tạo ô kính chuẩn LENNOX (fn30 bên Kaitun Blox Fruits)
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

	-- Dòng Tài khoản & Thời gian chạy (Session | Total)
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
	local AccountNameLbl = NewUI("TextLabel", { -- [SỬA]
		Parent = AccountRow,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(0, 225, 1, 0), -- giữ nguyên chiều rộng V6
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne, -- [SỬA] đổi về font chữ thường gốc LENNOX (bỏ font pixel Arcade)
		Text = tostring(LocalPlayer.DisplayName) .. " - @" .. tostring(LocalPlayer.Name),
		TextColor3 = Theme.TextPure,
		TextSize = 14, -- [SỬA] cỡ gốc FredokaOne
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 53,
	})
	SetFittedText(AccountNameLbl, AccountNameLbl.Text, 14, 9, 225) -- [SỬA]
	local LiveTimeLabel = NewUI("TextLabel", {
		Parent = AccountRow,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.new(0, 330, 1, 0), -- [SỬA]
		BackgroundTransparency = 1,
		Font = Theme.FontBody,
		Text = "Session: 00h 00m 00s | Total: 00h 00m 00s",
		TextColor3 = Theme.Green,
		TextSize = 14, -- [SỬA] tăng cỡ chữ (9 -> 14)
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 53,
	})

	-- ==================== BỐ CỤC V9 — LƯỚI 4 CỘT THẲNG HÀNG (640x470) ====================
	-- [SỬA] Lưới 4 cột đều (x = 14, 169, 324, 479 | w = 147 | gap = 8): TASK chiếm cột 1+2 (w = 302) để thẳng mép với BEST WAVE & EGGS
	local MainTaskCard = CreateGlassCard(Dashboard, UDim2.fromOffset(14, 112), UDim2.fromOffset(302, 62), Theme.Green, Theme.EmeraldMint) -- [SỬA]
	local taskBadgeW = TextService:GetTextSize("TASK", 12, Theme.FontTitle, Vector2.new(200, 20)).X + 18 -- [SỬA]
	local MainTaskBadge = NewUI("Frame", {
		Parent = MainTaskCard,
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(taskBadgeW, 18), -- [SỬA]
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
		TextSize = 12, -- [SỬA] tăng cỡ chữ (9 -> 12)
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 54,
	})
	local taskTextW = 282 -- [SỬA] khớp bề rộng TASK 302px (trừ lề 10px mỗi bên)
	local MainTaskBodyLabel = NewUI("TextLabel", {
		Parent = MainTaskCard,
		Position = UDim2.fromOffset(10, 31), -- [SỬA] căn trong khung 62px để không cắt chữ to
		Size = UDim2.fromOffset(taskTextW, 25), -- [SỬA]
		BackgroundTransparency = 1,
		Font = Theme.FontBody,
		Text = "Initializing...",
		TextColor3 = Theme.TextPure,
		TextSize = 16, -- [SỬA] tăng cỡ chữ (10 -> 16)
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

	-- [SỬA] Hàm dựng ô chỉ số V9 đồng nhất cho cả 10 ô (147x62):
	--   - Icon trần bên trái (KHÔNG khung nền, KHÔNG ô tròn), căn giữa dọc
	--   - Đã bỏ hẳn nhãn +số màu xanh lá góc dưới-phải -> căn giữa dọc cụm Tên + Giá trị
	local function CreateMetricCard(parent, pos, size, accentColor, titleText, initVal, badgeText, iconSlotName) -- [SỬA]
		local box = CreateGlassCard(parent, pos, size, accentColor)
		local w = size.X.Offset
		local padX = 8 -- [SỬA] đồng nhất lề & cỡ icon cho cả 10 ô
		local icSz = 26 -- [SỬA]
		local gap = 7 -- [SỬA]
		local textX = padX + icSz + gap
		local baseW = math.max(36, w - textX - padX)

		-- Icon trần (không khung/ô tròn)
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
		-- Nhãn chữ dự phòng nếu chưa tải được sprite
		local badgeLbl = NewUI("TextLabel", {
			Parent = box,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, padX, 0.5, 0),
			Size = UDim2.fromOffset(icSz, icSz),
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = badgeText or "",
			TextColor3 = accentColor,
			TextSize = 12, -- [SỬA]
			ZIndex = 53,
		})

		-- Tên nằm bên phải icon, căn giữa dọc cùng giá trị số
		local titleMax = 14 -- [SỬA]
		local titleLbl = NewUI("TextLabel", {
			Parent = box,
			Position = UDim2.fromOffset(textX, 11), -- [SỬA] căn giữa dọc ô 62px sau khi bỏ +delta
			Size = UDim2.fromOffset(baseW, 15), -- [SỬA]
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = titleText,
			TextColor3 = accentColor,
			TextSize = titleMax, -- [SỬA]
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 53,
		})
		SetFittedText(titleLbl, titleText, titleMax, 8, baseW) -- [SỬA]

		-- Giá trị số nằm ngay dưới tên
		local valMax = 21 -- [SỬA]
		local valLbl = NewUI("TextLabel", {
			Parent = box,
			Position = UDim2.fromOffset(textX, 29), -- [SỬA]
			Size = UDim2.fromOffset(baseW, 22), -- [SỬA]
			BackgroundTransparency = 1,
			Font = Theme.FontNumbers,
			Text = initVal,
			TextColor3 = Theme.TextPure,
			TextSize = valMax, -- [SỬA]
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
			ValMax = valMax, -- [SỬA]
			ValMin = 9, -- [SỬA]
		}
	end

	-- [SỬA] Cả 10 ô chỉ số cùng kích thước 147x62 trên lưới 4 cột thẳng hàng (x = 14, 169, 324, 479 | gap = 8)
	local SilverOre = Color3.fromRGB(186, 200, 220)
	-- Hàng 1 phải (cột 3 & 4): LEVEL | TEAM POWER
	local LevelMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 112), UDim2.fromOffset(147, 62), Theme.Green, "LEVEL", "1", "LV", "level") -- [SỬA]
	local PowerMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 112), UDim2.fromOffset(147, 62), Theme.Orange, "TEAM POWER", "0", "PW", "power") -- [SỬA]
	-- Hàng 2 (cột 1..4): GEMS | ORE | STORY | BEST WAVE -- [SỬA] đảo cặp STORY/BEST WAVE qua phải, GEMS/ORE qua trái
	local GemsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(14, 182), UDim2.fromOffset(147, 62), Theme.CrystalCyan, "GEMS", "0", "GM", "gems") -- [SỬA]
	local OreMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(169, 182), UDim2.fromOffset(147, 62), SilverOre, "ORE", "0", "OR", "ore") -- [SỬA]
	local StoryMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 182), UDim2.fromOffset(147, 62), Theme.ErrorRed, "STORY", "1-1", "ST", "story") -- [SỬA]
	local WaveMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 182), UDim2.fromOffset(147, 62), Theme.VividPurple, "BEST WAVE", "0", "WV", "wave") -- [SỬA]
	-- Hàng 3 (cột 1..4): SCROLLS | EGGS | MYTHIC TOKENS | CREST TOKENS
	local ScrollsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(14, 252), UDim2.fromOffset(147, 62), Theme.Orange, "SCROLLS L/M/S", "0/0/0", "SC", "scrolls") -- [SỬA]
	local EggsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(169, 252), UDim2.fromOffset(147, 62), Theme.ChampagneGold, "EGGS P/B/W", "0/0/0", "EG", "eggs") -- [SỬA]
	local MythicMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(324, 252), UDim2.fromOffset(147, 62), Theme.Red, "MYTHIC TOKENS", "0", "MT", "mythic") -- [SỬA]
	local CrestsMetric = CreateMetricCard(Dashboard, UDim2.fromOffset(479, 252), UDim2.fromOffset(147, 62), Theme.AmberGold, "CREST TOKENS", "0", "CR", "crests") -- [SỬA]

	-- [SỬA] Đổi INVENTORY -> BAG và thêm icon bag gốc game phía trước (căn giữa trong khung 612x108)
	local InventoryCard = CreateGlassCard(Dashboard, UDim2.fromOffset(14, 322), UDim2.fromOffset(612, 108), Theme.BorderGlass)
	InventoryCard.ClipsDescendants = true
	local bagTextW = TextService:GetTextSize("BAG", 15, Theme.FontTitle, Vector2.new(200, 24)).X -- [THÊM MỚI]
	local bagIconSz = 18 -- [THÊM MỚI]
	local bagHdrGap = 6 -- [THÊM MỚI]
	local bagHdrGroup = NewUI("Frame", { -- [THÊM MỚI]
		Parent = InventoryCard,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(bagIconSz + bagHdrGap + bagTextW, 19),
		BackgroundTransparency = 1,
		ZIndex = 53,
	})
	local BagHeaderIcon = NewUI("ImageLabel", { -- [THÊM MỚI]
		Parent = bagHdrGroup,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(bagIconSz, bagIconSz),
		BackgroundTransparency = 1,
		Image = ICON_SPRITES.bag.AssetId,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 54,
	})
	pcall(function() -- [THÊM MỚI]
		BagHeaderIcon.ResampleMode = Enum.ResamplerMode.Pixelated
	end)
	NewUI("TextLabel", {
		Parent = bagHdrGroup, -- [SỬA]
		Position = UDim2.fromOffset(bagIconSz + bagHdrGap, 0), -- [SỬA]
		Size = UDim2.fromOffset(bagTextW, 19), -- [SỬA]
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "BAG", -- [SỬA]
		TextColor3 = Theme.TextPure,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, -- [SỬA]
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 54,
	})
	-- Đường kẻ ngang mảnh dưới tiêu đề BAG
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
			ClipsDescendants = true, -- chặn chữ tràn sang cột bên cạnh
			ZIndex = 53,
		})
		local hdrLbl = NewUI("TextLabel", {
			Parent = colFrame,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.fromOffset(colW, 16), -- [SỬA]
			BackgroundTransparency = 1,
			Font = Theme.FontTitle,
			Text = initHeader,
			TextColor3 = headerColor,
			TextSize = 14, -- [SỬA] tăng cỡ chữ (9 -> 14)
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 54,
		})
		local bodyLbl = NewUI("TextLabel", {
			Parent = colFrame,
			Position = UDim2.fromOffset(0, 17), -- [SỬA]
			Size = UDim2.fromOffset(colW, 55), -- [SỬA]
			BackgroundTransparency = 1,
			Font = Theme.FontBody,
			Text = "None",
			TextColor3 = Theme.TextSub,
			TextSize = 12, -- [SỬA] tăng cỡ chữ (7 -> 12)
			LineHeight = 1.18, -- [SỬA]
			RichText = true,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 54,
		})
		return { Header = hdrLbl, Body = bodyLbl, Width = colW } -- [SỬA]
	end

	local InvHeroesCol = CreateInventoryColumn(12, 188, Theme.EmeraldMint, "HEROES (0)") -- [SỬA] căn đối xứng 3 cột (12 | 212 | 412, w=188)
	local InvPetsCol = CreateInventoryColumn(212, 188, Theme.AmberGold, "PETS (0)") -- [SỬA]
	local InvGearCol = CreateInventoryColumn(412, 188, Theme.VividPurple, "GEAR (0)") -- [SỬA]

	-- Hai đường kẻ dọc mảnh ngăn cách 3 cột BAG (giữa đúng khe 200..212 và 400..412)
	for _, divX in ipairs({ 206, 406 }) do -- [SỬA]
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

	-- [SỬA] Chân bảng (Footer) theo đúng ảnh chỉnh sửa (y=438): Trái = Lennox Hub • The Bros | Giữa = Thanh đếm phiên | Phải = Press me to copy bug
	-- [SỬA] "Lennox Hub" & "The Bros" phóng to (18) đúng vị trí ảnh mẫu + ombre 100% xanh lá liền mạch từ chữ đầu Lennox đến hết The Bros (dải chung 139px)
	local FooterLeftBox = NewUI("Frame", { -- [THÊM MỚI]
		Parent = Dashboard,
		Position = UDim2.fromOffset(8, 431), -- [SỬA] dịch trái (14 -> 8) & căn dọc (433 -> 431) khớp ảnh mẫu
		Size = UDim2.fromOffset(140, 35), -- [SỬA] vừa khít vùng trái SessionStatsBar (8 + 140 = 148)
		BackgroundTransparency = 1,
		ZIndex = 53,
	})
	local FooterBrandTop = NewUI("TextLabel", { -- [THÊM MỚI]
		Parent = FooterLeftBox,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(104, 18), -- [SỬA] đủ rộng cho TextSize 18 không bị co
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		Text = "Lennox Hub",
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeColor3 = Color3.fromRGB(10, 48, 24), -- [SỬA] viền bóng xanh lá đậm đồng bộ cả 2 dòng
		TextStrokeTransparency = 0.55,
		TextSize = 18, -- [SỬA] tăng cỡ chữ 16 -> 18 theo ảnh mẫu
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 53,
		NewUI("UIGradient", { -- [SỬA] đoạn t=0.00..0.75 của dải ombre xanh lá chung (lá non sáng -> lá chuẩn LENNOX -> lá đậm vừa)
			Rotation = 0, -- [SỬA] trục ngang để khớp màu liền mạch với dòng The Bros ở vùng giao nhau
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(174, 255, 126)), -- [SỬA]
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(121, 231, 103)), -- [SỬA]
				ColorSequenceKeypoint.new(1, Color3.fromRGB(46, 200, 94)), -- [SỬA]
			}),
		}),
	})
	local FooterBrandBottom = NewUI("TextLabel", { -- [THÊM MỚI]
		Parent = FooterLeftBox,
		Position = UDim2.fromOffset(63, 15), -- [SỬA] tọa độ thực trên Dashboard = 71 (8 + 63), khớp ảnh mẫu
		Size = UDim2.fromOffset(76, 19), -- [SỬA] đủ rộng cho TextSize 18 (63 + 76 = 139 <= 140)
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		Text = "The Bros",
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeColor3 = Color3.fromRGB(10, 48, 24), -- [SỬA] bỏ viền xanh dương, dùng viền xanh lá đậm đồng bộ
		TextStrokeTransparency = 0.55, -- [SỬA]
		TextSize = 18, -- [SỬA] tăng cỡ chữ 16 -> 18 theo ảnh mẫu
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 53,
		NewUI("UIGradient", { -- [SỬA] đoạn t=0.45..1.00 nối liền từ giữa Lennox Hub sang hết The Bros (lá chuẩn -> lá đậm)
			Rotation = 0, -- [SỬA]
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(109, 226, 98)), -- [SỬA]
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(51, 202, 94)), -- [SỬA]
				ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 162, 74)), -- [SỬA]
			}),
		}),
	})
	SetFittedText(FooterBrandTop, "Lennox Hub", 18, 10, 104) -- [SỬA]
	SetFittedText(FooterBrandBottom, "The Bros", 18, 10, 76) -- [SỬA]

	local SessionStatsBar = CreateGlassCard(Dashboard, UDim2.fromOffset(148, 438), UDim2.fromOffset(344, 24), Theme.BorderGlass) -- [SỬA] đặt chính giữa footer
	local statsCorner = SessionStatsBar:FindFirstChildOfClass("UICorner")
	if statsCorner then
		statsCorner.CornerRadius = UDim.new(0, 7)
	end
	local SessionStatsLabel = NewUI("TextLabel", {
		Parent = SessionStatsBar,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.fromOffset(332, 24), -- [SỬA]
		BackgroundTransparency = 1,
		Font = Theme.FontTitle,
		Text = "SUMMONS 0 • WINS 0 • LOSSES 0 • DROPS 0", -- [SỬA] bỏ TEAM CHANGES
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
		Position = UDim2.new(1, -14, 0, 439), -- [SỬA]
		Size = UDim2.fromOffset(128, 22), -- [SỬA]
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = Enum.Font.FredokaOne, -- [SỬA] đổi về font chữ thường gốc LENNOX (bỏ font pixel Arcade)
		Text = copyTextDefault,
		TextColor3 = Theme.Green,
		TextSize = 12, -- [SỬA] cỡ gốc FredokaOne
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 54,
	})
	SetFittedText(CopyLogBtn, copyTextDefault, 12, 8, 128) -- [SỬA]
	CopyLogBtn.MouseButton1Click:Connect(function()
		local ok = CopyLogsToClipboard()
		SetFittedText(CopyLogBtn, ok and "Copied!" or "Copy failed", 12, 8, 128) -- [SỬA]
		task.delay(1.5, function()
			if CopyLogBtn and CopyLogBtn.Parent then
				SetFittedText(CopyLogBtn, copyTextDefault, 12, 8, 128) -- [SỬA]
			end
		end)
	end)

	-- ==================== HIỆU ỨNG CHUYỂN ĐỘNG & GIẢM LAG KHI MỞ BẢNG TO ====================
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

	-- [SỬA] Tách riêng: chỉ tắt dựng hình 3D khi đang mở bảng Dashboard hoặc bật BlackScreen; còn CutLayer tắt cả khi bật BoostFps
	local function ApplyOpenVisualOptimization(dashboardOpen)
		local shouldCut3D = dashboardOpen or (Config.BlackScreen == true) -- [SỬA] BoostFps không làm đen/đứng khung hình 3D khi đóng bảng
		local shouldCutLayer = shouldCut3D or (Config.BoostFps == true) -- [THÊM MỚI]
		pcall(function()
			RunService:Set3dRenderingEnabled(not shouldCut3D) -- [SỬA]
		end)
		pcall(function()
			local pgui = LocalPlayer:FindFirstChild("PlayerGui")
			local rb = pgui and pgui:FindFirstChild("RollBrawl")
			local cutLayer = rb and rb:FindFirstChild("CutLayer")
			if cutLayer and cutLayer:IsA("GuiObject") then
				cutLayer.Visible = not shouldCutLayer -- [SỬA]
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
			-- Chạy song song toàn bộ pha mở bảng + làm mờ nền xung quanh + tối ưu FPS
			TweenObj(Dashboard, { Position = dashboardOpenPos, Size = UDim2.fromOffset(640, 470) }, smoothInfo) -- [SỬA] khớp chiều cao 470px
			TweenObj(DashboardCorner, { CornerRadius = UDim.new(0, 24) }, smoothInfo)
			TweenObj(BlurEffect, { Size = 22 }, smoothInfo)
			TweenObj(BlurDimOverlay, { BackgroundTransparency = 0.34 }, smoothInfo)
			ApplyOpenVisualOptimization(true)
		else
			-- Chạy song song pha thu bảng về đúng vị trí Icon Logo + tắt làm mờ + khôi phục đồ họa theo Config.BoostFps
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

	-- [THÊM MỚI] Kéo di chuyển tự do Icon Logo LENNOX (kéo >6px = đổi vị trí; bấm <6px = mở bảng Dashboard)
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

	-- Mở bảng Dashboard ngay khi khởi tạo xong
	task.defer(function()
		SetDashboardOpen(true)
	end)

	-- [THÊM MỚI] Hàm gắn ảnh pixel thật (hỗ trợ cả ảnh đơn ReplicatedStorage.Images lẫn cắt khung Atlas)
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

	-- [SỬA] Cập nhật 1 ô chỉ số (đã bỏ hiển thị +delta xanh lá góc dưới-phải)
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

	-- [THÊM MỚI] Định dạng 1 cột Inventory theo nhóm [DIV] / [SEC] / [LIM] kèm số lượng xN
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
		SetFittedText(colUI.Header, string.format("%s (%s)", titlePrefix, FormatNumber(total)), 14, 9, colUI.Width or 190) -- [SỬA]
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

	-- Đồng bộ dữ liệu từ ScriptStorage lên giao diện mỗi giây
	local function SyncRuntimeUI()
		local pd = ScriptStorage.PlayerData
		local st = ScriptStorage.Stats or {}
		local snap = ScriptStorage.LiveSnapshot
		local sessSec = TimeTracker:GetSessionSeconds()
		local totalSec = TimeTracker:GetTotalAccountSeconds(pd.InGamePlaytime)

		SetFittedText(LiveTimeLabel, string.format("Session: %s | Total: %s", FormatClock(sessSec), FormatClock(totalSec)), 14, 8, 330) -- [SỬA]

		-- TASK chỉ giữ đúng 1 dòng trạng thái chính gọn gàng
		local rawTask = tostring(ScriptStorage.CurrentTask or "Idle")
		local firstLine = rawTask:gsub("<[^>]+>", ""):match("^[^\n]+") or rawTask
		SetFittedText(MainTaskBodyLabel, firstLine, 17, 9, taskTextW) -- [SỬA]

		-- Cập nhật toàn bộ 10 ô chỉ số
		local gemsNow = tonumber(pd.Gems) or 0
		local oreNow = tonumber(pd.Ore) or 0
		local crestsNow = tonumber(pd.CrestTokens) or 0
		local mythicNow = tonumber(pd.MythicTokens or (snap and snap.MythicTokens)) or 0
		local powerNow = tonumber(pd.Power) or 0
		local levelNow = tonumber(pd.Level) or 1
		local bestWaveNow = tonumber(pd.BestWave) or 0
		local scrollsTbl = pd.Scrolls or (snap and snap.Scrolls) or {}

		UpdateMetricCard(StoryMetric, tostring(pd.BestStoryText or "1-1")) -- [SỬA]
		UpdateMetricCard(WaveMetric, FormatNumber(bestWaveNow)) -- [SỬA]
		UpdateMetricCard(LevelMetric, FormatNumber(levelNow)) -- [SỬA]
		UpdateMetricCard(PowerMetric, FormatNumber(powerNow)) -- [SỬA]
		UpdateMetricCard(GemsMetric, FormatNumber(gemsNow)) -- [SỬA]
		UpdateMetricCard(OreMetric, FormatNumber(oreNow)) -- [SỬA]
		UpdateMetricCard(ScrollsMetric, string.format("%d/%d/%d", tonumber(scrollsTbl.l) or 0, tonumber(scrollsTbl.m) or 0, tonumber(scrollsTbl.s) or 0)) -- [SỬA]
		UpdateMetricCard(EggsMetric, string.format("%d/%d/%d", tonumber(ScriptStorage.PetEggsCount) or 0, tonumber(ScriptStorage.BeastEggsCount) or 0, tonumber(ScriptStorage.WinterEggsCount) or 0)) -- [SỬA]
		UpdateMetricCard(MythicMetric, FormatNumber(mythicNow)) -- [SỬA]
		UpdateMetricCard(CrestsMetric, FormatNumber(crestsNow)) -- [SỬA]

		-- Cập nhật khung Inventory 3 cột
		local inv = ScriptStorage.InventorySummary or {}
		UpdateInventoryColumn(InvHeroesCol, "HEROES", inv.Heroes)
		UpdateInventoryColumn(InvPetsCol, "PETS", inv.Pets)
		UpdateInventoryColumn(InvGearCol, "GEAR", inv.Gear)

		-- Đồng bộ màu chấm trạng thái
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

		-- Cập nhật thanh đếm phiên ở giữa footer
		local statsRich = string.format( -- [SỬA] bỏ TEAM CHANGES
			"SUMMONS <font color=\"#FFFFFF\">%s</font> • WINS <font color=\"#6EE262\">%s</font> • LOSSES <font color=\"#F87171\">%s</font> • DROPS <font color=\"#FFD740\">%s</font>",
			FormatNumber(st.SummonsDone or 0),
			FormatNumber(st.Wins or 0),
			FormatNumber(st.Losses or 0),
			FormatNumber(#ScriptStorage.RareDropsSession)
		)
		SetFittedText(SessionStatsLabel, statsRich, 13, 6, 332) -- [SỬA] giữ nguyên khung 344x24, cho chữ tự to tối đa vừa khung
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

-- [SỬA] Bộ tối ưu CPU/GPU toàn diện: BoostFps tắt sạch hiệu ứng 2D/3D, hạt nổ, bóng đổ, chất liệu, cắt cảnh & âm thanh (KHÔNG màn đen); BlackScreen tắt dựng hình 3D + phủ màn đen
local function ApplyBloxStyleBoostFps(connBucket) -- [SỬA]
	if Config.BlackScreen then -- [THÊM MỚI]
		pcall(function() -- [THÊM MỚI]
			RunService:Set3dRenderingEnabled(false) -- [THÊM MỚI]
		end) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	local muteAllAudio = (Config.BoostFps == true) or (Config._LegacyMuteSFX == true) -- [SỬA] BoostFps tự tắt toàn bộ âm thanh gây lag ở tốc độ 50x
	local function silenceSoundInst(inst) -- [THÊM MỚI]
		if inst:IsA("Sound") then -- [THÊM MỚI]
			pcall(function() -- [THÊM MỚI]
				inst.Volume = 0 -- [THÊM MỚI]
				inst.Playing = false -- [THÊM MỚI]
				inst:Stop() -- [THÊM MỚI]
			end) -- [THÊM MỚI]
		elseif inst:IsA("SoundGroup") then -- [THÊM MỚI]
			pcall(function() -- [THÊM MỚI]
				inst.Volume = 0 -- [THÊM MỚI]
			end) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end -- [THÊM MỚI]

	if muteAllAudio then -- [SỬA]
		for _, root in ipairs({ ReplicatedStorage, SoundService, workspace, LocalPlayer:FindFirstChild("PlayerGui") }) do -- [SỬA]
			if root then -- [THÊM MỚI]
				pcall(function() -- [THÊM MỚI]
					for _, inst in ipairs(root:GetDescendants()) do -- [SỬA]
						silenceSoundInst(inst) -- [SỬA]
					end -- [SỬA]
				end) -- [THÊM MỚI]
				if type(connBucket) == "table" then -- [THÊM MỚI] chặn mọi Sound mới phát sinh trong trận
					table.insert(connBucket, root.DescendantAdded:Connect(silenceSoundInst)) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [SỬA]
	end

	if not Config.BoostFps then
		return
	end

	pcall(function()
		Lighting.GlobalShadows = false
		Lighting.FogEnd = 9000000000
		Lighting.FogStart = 9000000000
		Lighting.Brightness = 0 -- [SỬA] tắt tính toán chiếu sáng động
		Lighting.EnvironmentDiffuseScale = 0
		Lighting.EnvironmentSpecularScale = 0
		if typeof(sethiddenproperty) == "function" then -- [THÊM MỚI] hạ công nghệ ánh sáng xuống mức nhẹ nhất
			pcall(sethiddenproperty, Lighting, "Technology", Enum.Technology.Compatibility) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end)
	pcall(function()
		settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		settings().Rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04 -- [THÊM MỚI] giảm chi tiết lưới 3D tối đa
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
			elseif desc:IsA("Clouds") or desc:IsA("PostEffect") or desc:IsA("Sky") then -- [SỬA]
				if desc:IsA("Sky") then -- [THÊM MỚI]
					desc.CelestialBodiesShown = false -- [THÊM MỚI]
					desc.StarCount = 0 -- [THÊM MỚI]
				else -- [THÊM MỚI]
					desc.Enabled = false -- [SỬA]
				end -- [THÊM MỚI]
			end
		end)
	end

	local function strip3DLagInst(inst) -- [THÊM MỚI] tắt toàn bộ hạt nổ, tia sáng, bóng đổ, chất liệu & decal 3D gây tụt FPS
		pcall(function() -- [THÊM MỚI]
			if inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam") or inst:IsA("Sparkles") or inst:IsA("Smoke") or inst:IsA("Fire") then -- [THÊM MỚI]
				inst.Enabled = false -- [THÊM MỚI]
			elseif inst:IsA("Explosion") then -- [THÊM MỚI]
				inst.BlastPressure = 1 -- [THÊM MỚI]
				inst.BlastRadius = 1 -- [THÊM MỚI]
				inst.Visible = false -- [THÊM MỚI]
			elseif inst:IsA("BasePart") then -- [THÊM MỚI]
				inst.CastShadow = false -- [THÊM MỚI]
				inst.Reflectance = 0 -- [THÊM MỚI]
				inst.Material = Enum.Material.SmoothPlastic -- [THÊM MỚI]
			elseif inst:IsA("Decal") or inst:IsA("Texture") then -- [THÊM MỚI]
				inst.Transparency = 1 -- [THÊM MỚI]
			elseif inst:IsA("PointLight") or inst:IsA("SpotLight") or inst:IsA("SurfaceLight") then -- [THÊM MỚI]
				inst.Enabled = false -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end) -- [THÊM MỚI]
	end -- [THÊM MỚI]
	pcall(function() -- [THÊM MỚI]
		for _, inst in ipairs(workspace:GetDescendants()) do -- [THÊM MỚI]
			strip3DLagInst(inst) -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if type(connBucket) == "table" then -- [THÊM MỚI] tự động chặn hiệu ứng 3D mới sinh ra trong suốt phiên treo máy
			table.insert(connBucket, workspace.DescendantAdded:Connect(strip3DLagInst)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	pcall(function() -- [SỬA] khóa cứng CutLayer.Visible = false (chặn game tự bật lại băng ngang Cut-In mỗi lần tướng tung chiêu!)
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") -- [THÊM MỚI]
		local rb = pgui and pgui:FindFirstChild("RollBrawl") -- [THÊM MỚI]
		local cutLayer = rb and rb:FindFirstChild("CutLayer") -- [THÊM MỚI]
		if cutLayer and cutLayer:IsA("GuiObject") then -- [THÊM MỚI]
			cutLayer.Visible = false -- [THÊM MỚI]
			if type(connBucket) == "table" then -- [THÊM MỚI]
				table.insert(connBucket, cutLayer:GetPropertyChangedSignal("Visible"):Connect(function() -- [THÊM MỚI]
					if Config.BoostFps and cutLayer.Visible then -- [THÊM MỚI]
						cutLayer.Visible = false -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end)) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]

	DebugLog("FPS", "BoostFps enabled (All Effects, Particles, Shadows, Cutscenes & Audio Disabled - Normal Screen)") -- [SỬA]
end

-- ============================================================================
-- 12. KHỞI CHẠY HỆ THỐNG ĐA LUỒNG & DỌN DẸP TÀI NGUYÊN
-- ============================================================================
local Connections = {}
local RuntimeUI = nil

local function IsInstanceAlive() -- [THÊM MỚI] đảm bảo mọi luồng nền tự dừng ngay nếu có phiên mới hơn vừa khởi chạy
	return ScriptStorage.Running and (Env.__LENNOX_APL_BOOT_ID == MyBootToken) -- [THÊM MỚI]
end -- [THÊM MỚI]

local InstanceController = {}
function InstanceController:Stop()
	ScriptStorage.Running = false -- [SỬA] luôn cưỡng bức hạ cờ & dọn UI kể cả khi Stop được gọi lúc đang khởi tạo dở
	DebugLog("INFO", "Stopping LENNOX Kaitun instance...")
	TimeTracker:PersistIfDue(true, ScriptStorage.PlayerData.InGamePlaytime)
	for _, conn in ipairs(Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(Connections)
	if RuntimeUI then
		pcall(RuntimeUI.RestoreRendering) -- [SỬA]
		if RuntimeUI.ScreenGui and RuntimeUI.ScreenGui.Parent then
			pcall(function() RuntimeUI.ScreenGui:Destroy() end) -- [SỬA]
		end
	end
	SweepDestroyAllLennoxHuds(nil) -- [THÊM MỚI] bảo đảm không sót bất kỳ khung UI mồ côi nào
end

Env.__LENNOX_APL_INSTANCE = InstanceController

if game.PlaceId ~= TARGET_PLACE_ID then
	DebugLog("WARN", string.format("PlaceId (%d) differs from root PlaceId (%d)", game.PlaceId, TARGET_PLACE_ID))
end

if typeof(setfpscap) == "function" and Config.FpsCap then -- [SỬA] dùng Config.FpsCap cấp ngoài
	pcall(setfpscap, Config.FpsCap)
end

ApplyBloxStyleBoostFps(Connections) -- [SỬA] áp dụng BoostFps / BlackScreen và gắn bộ lọc chặn hiệu ứng & âm thanh mới phát sinh

TimeTracker:Init()
if not VerifyLicenseKey() then
	warn("[LENNOX KAITUN] License key verification failed: " .. tostring(KeyState.Message))
	return
end

if not IsInstanceAlive() then -- [THÊM MỚI] nếu trong lúc VerifyLicenseKey đã có bản mới hơn khởi chạy thì tự dừng ngay, không vẽ UI chồng!
	return -- [THÊM MỚI]
end -- [THÊM MỚI]
RuntimeUI = BuildRuntimeUI()
if not IsInstanceAlive() then -- [THÊM MỚI]
	InstanceController:Stop() -- [THÊM MỚI]
	return -- [THÊM MỚI]
end -- [THÊM MỚI]

-- Phím tắt đóng/mở bảng Dashboard giống hệt Kaitun Blox Fruits (RightControl / Insert)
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

-- Chống AFK (Anti-AFK)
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

-- Tự động Rejoin bền bỉ khi mất kết nối / văng game (Error 256 / 277 / 1030 trên giả lập đám mây)
if Config.General.AutoRejoinOnKick then
	local lastReconnectAttempt = -9999 -- [THÊM MỚI]
	local function TryReconnectIfDisconnected(reasonText) -- [THÊM MỚI] tự thử kết nối lại lặp mỗi 12s nếu lần Teleport đầu gặp nghẽn mạng / server bảo trì
		if not IsInstanceAlive() then -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local nowClk = os.clock() -- [THÊM MỚI]
		if (nowClk - lastReconnectAttempt) < 10.0 then -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		lastReconnectAttempt = nowClk -- [THÊM MỚI]
		DebugLog("WARN", "Disconnect detected (" .. tostring(reasonText or "ErrorPrompt") .. ") -> Reconnecting...") -- [THÊM MỚI]
		TimeTracker:PersistIfDue(true, ScriptStorage.PlayerData.InGamePlaytime) -- [THÊM MỚI]
		pcall(function() -- [THÊM MỚI]
			GuiService:ClearError() -- [THÊM MỚI]
		end) -- [THÊM MỚI]
		pcall(function() -- [THÊM MỚI]
			TeleportService:Teleport(TARGET_PLACE_ID, LocalPlayer) -- [THÊM MỚI]
		end) -- [THÊM MỚI]
	end -- [THÊM MỚI]

	table.insert(
		Connections,
		GuiService.ErrorMessageChanged:Connect(function(msg)
			if IsInstanceAlive() and type(msg) == "string" and #msg > 0 then -- [SỬA]
				task.delay(4, function() -- [SỬA]
					TryReconnectIfDisconnected(msg) -- [SỬA]
				end)
			end
		end)
	)
	table.insert( -- [THÊM MỚI] bắt thêm trường hợp Teleport bị lỗi nối tiếp
		Connections,
		TeleportService.TeleportInitFailed:Connect(function(_, teleportResult, errorMessage)
			if IsInstanceAlive() then
				task.delay(6, function()
					TryReconnectIfDisconnected(tostring(teleportResult) .. ": " .. tostring(errorMessage or ""))
				end)
			end
		end)
	)
	task.spawn(function() -- [THÊM MỚI] vòng canh gác mỗi 12s: nếu bảng Disconnected (256/277/1030) vẫn còn treo trên màn hình thì tự bấm Reconnect lại tới khi vào được!
		while IsInstanceAlive() do -- [THÊM MỚI]
			task.wait(12.0) -- [THÊM MỚI]
			if not IsInstanceAlive() then -- [THÊM MỚI]
				break -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local hasErr = false -- [THÊM MỚI]
			local errLabel = "" -- [THÊM MỚI]
			pcall(function() -- [THÊM MỚI]
				local gm = GuiService:GetErrorMessage() -- [THÊM MỚI]
				if type(gm) == "string" and #gm > 0 then -- [THÊM MỚI]
					hasErr = true -- [THÊM MỚI]
					errLabel = gm -- [THÊM MỚI]
				end -- [THÊM MỚI]
				if not hasErr then -- [THÊM MỚI]
					local pGui = CoreGui:FindFirstChild("RobloxPromptGui") -- [THÊM MỚI]
					local pOv = pGui and pGui:FindFirstChild("promptOverlay") -- [THÊM MỚI]
					local ePr = pOv and pOv:FindFirstChild("ErrorPrompt") -- [THÊM MỚI]
					if ePr and ePr:IsA("GuiObject") and ePr.Visible then -- [THÊM MỚI]
						hasErr = true -- [THÊM MỚI]
						errLabel = "CoreGui.ErrorPrompt" -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end) -- [THÊM MỚI]
			if hasErr then -- [THÊM MỚI]
				TryReconnectIfDisconnected(errLabel) -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]
end

-- Luồng 1: Đồng bộ giao diện LENNOX 1 giây/lần (luồng sạch, không bao giờ require Module game)
task.spawn(function()
	while IsInstanceAlive() do -- [SỬA]
		pcall(RuntimeUI.SyncRuntimeUI)
		task.wait(1.0)
	end
end)

-- [THÊM MỚI] Luồng 2A (DataBridgeThread): Luồng riêng biệt đọc ReplicatorClient + ReplicatedStorage.Shared.*
-- Tuyệt đối cách ly quyền luồng (không chạm Lennox_HUD, writefile hay HttpRequest), chỉ xuất ảnh chụp bảng Lua thuần vào ScriptStorage!
task.spawn(function()
	while IsInstanceAlive() do -- [SỬA]
		local okSnap, errSnap = pcall(RunDataBridgeSnapshot)
		if not okSnap then
			DebugLogEvery("bridge.err", "WARN", "DataBridge snapshot error: " .. tostring(errSnap), 30)
		end
		task.wait(0.6) -- [SỬA] tăng tốc đồng bộ ảnh chụp dữ liệu lên 0.6s/lần để các phân hệ phản ứng tức thì
	end
end)

-- [SỬA] Luồng 2B (KaitunWorkerThread): Luồng Executor sạch gọi Remotes, lưu TimeTracker, chạy 10 phân hệ Kaitun & gửi Discord Webhook
task.spawn(function()
	BuildRemoteIndex()
	-- [THÊM MỚI] Bắt trực tiếp gói tin Remotes.Battle để kích hoạt Ultimate (en>=100) & Kỹ năng Trang bị (gearready) ở độ trễ 0ms (có chống dội gói tin 0.45s giảm tải cho 4 clone Cloud Phone)!
	local battleRemote = ResolvedRemotes.BattleEvent -- [THÊM MỚI]
	if battleRemote and battleRemote:IsA("RemoteEvent") then -- [THÊM MỚI]
		local lastSpecialCastByUnit = {} -- [THÊM MỚI] chống bắn lặp gói Special khi chiêu nhiều hit ở tốc độ 50x
		local lastGearCastByKey = {} -- [THÊM MỚI] chống bắn lặp gói GearAbility
		table.insert(Connections, battleRemote.OnClientEvent:Connect(function(kind, payload) -- [THÊM MỚI]
			if not IsInstanceAlive() or not Config.General.AutoFarm or not Config.Combat.AutoBattleAndSpecial then -- [SỬA]
				return -- [THÊM MỚI]
			end -- [THÊM MỚI]
			if type(payload) ~= "table" then -- [THÊM MỚI]
				return -- [THÊM MỚI]
			end -- [THÊM MỚI]
			local nowEv = os.clock() -- [THÊM MỚI]
			if kind == "hit" and (tonumber(payload.en) or 0) >= 100 and payload.src then -- [THÊM MỚI]
				local srcKey = tostring(payload.src) -- [THÊM MỚI]
				if (nowEv - (lastSpecialCastByUnit[srcKey] or 0)) >= 0.45 then -- [THÊM MỚI]
					local snapNow = ScriptStorage.LiveSnapshot -- [THÊM MỚI]
					if snapNow and snapNow.TeamEntityIds and snapNow.TeamEntityIds[payload.src] then -- [THÊM MỚI]
						lastSpecialCastByUnit[srcKey] = nowEv -- [THÊM MỚI]
						InvokeGameAction("CastSpecial", payload.src) -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end -- [THÊM MỚI]
			elseif kind == "gearready" and payload.on == true and payload.id and payload.item then -- [THÊM MỚI]
				local gCastKey = tostring(payload.id) .. ":" .. tostring(payload.item) -- [THÊM MỚI]
				if (nowEv - (lastGearCastByKey[gCastKey] or 0)) >= 0.45 then -- [THÊM MỚI]
					lastGearCastByKey[gCastKey] = nowEv -- [THÊM MỚI]
					InvokeGameAction("GearAbilityEvent", payload.id, payload.item) -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end)) -- [THÊM MỚI]
	end -- [THÊM MỚI]
	-- [THÊM MỚI] Bắt tức thì 0ms ngay khi Secret Boss Golden Sky Emperor xuất hiện (qua Remote hoặc tín hiệu mở HUD.SecretOffer)
	local lastInstantSbClock = 0 -- [THÊM MỚI]
	local function engageSecretBossNow() -- [THÊM MỚI]
		if not ScriptStorage.Running or not Config.General.AutoFarm then -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		local nowClk = os.clock() -- [THÊM MỚI]
		if (nowClk - lastInstantSbClock) < 0.8 then -- [THÊM MỚI]
			return -- [THÊM MỚI]
		end -- [THÊM MỚI]
		lastInstantSbClock = nowClk -- [THÊM MỚI]
		ScriptStorage.PlayerData.SecretBossModalOpen = true -- [THÊM MỚI]
		ScriptStorage.Stats.SecretBossActive = true -- [THÊM MỚI] đánh dấu phiên đánh Secret Boss ngay từ 0ms
		ScriptStorage.Stats.LastSecretBossEngageClock = nowClk -- [THÊM MỚI]
		ScriptStorage.Stats.LastSecretBossHpRatio = 1.0 -- [THÊM MỚI]
		ScriptStorage.Stats.SecretBossFights = ScriptStorage.Stats.SecretBossFights + 1 -- [THÊM MỚI]
		SetTask("Secret Boss Golden Sky Emperor appeared -> Instant FIGHT (0ms)!", "SecretBoss", "Drops: Golden Dragon Cannon (Divine) & Mantle") -- [THÊM MỚI]
		task.spawn(function() -- [THÊM MỚI]
			InvokeGameAction("SecretBossAction", "fight") -- [THÊM MỚI]
		end) -- [THÊM MỚI]
	end -- [THÊM MỚI]
	local secretRemote = ResolvedRemotes.SecretBossAction -- [THÊM MỚI]
	if secretRemote and secretRemote:IsA("RemoteEvent") then -- [THÊM MỚI]
		table.insert(Connections, secretRemote.OnClientEvent:Connect(function() -- [THÊM MỚI]
			engageSecretBossNow() -- [THÊM MỚI]
		end)) -- [THÊM MỚI]
	end -- [THÊM MỚI]
	pcall(function() -- [THÊM MỚI]
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") -- [THÊM MỚI]
		local rb = pgui and pgui:FindFirstChild("RollBrawl") -- [THÊM MỚI]
		local hud = rb and rb:FindFirstChild("HUD") -- [THÊM MỚI]
		local function bindSecretOfferFrame(inst) -- [THÊM MỚI]
			if inst and inst.Name == "SecretOffer" and inst:IsA("GuiObject") then -- [THÊM MỚI]
				table.insert(Connections, inst:GetPropertyChangedSignal("Visible"):Connect(function() -- [THÊM MỚI]
					if IsGuiVisible(inst) then -- [THÊM MỚI]
						engageSecretBossNow() -- [THÊM MỚI]
					end -- [THÊM MỚI]
				end)) -- [THÊM MỚI]
				if IsGuiVisible(inst) then -- [THÊM MỚI]
					engageSecretBossNow() -- [THÊM MỚI]
				end -- [THÊM MỚI]
			end -- [THÊM MỚI]
		end -- [THÊM MỚI]
		if hud then -- [THÊM MỚI]
			bindSecretOfferFrame(hud:FindFirstChild("SecretOffer")) -- [THÊM MỚI]
			table.insert(Connections, hud.ChildAdded:Connect(bindSecretOfferFrame)) -- [THÊM MỚI]
		end -- [THÊM MỚI]
	end) -- [THÊM MỚI]
	LastWebhookSentClock = os.clock()

	while IsInstanceAlive() do -- [SỬA]
		if not KeyState.Valid then
			SetTask("License session expired or revoked: " .. tostring(KeyState.Message), "KeyGuard", "Paused until valid key")
			task.wait(5)
		else
			pcall(RefreshLiveGameState)
			TimeTracker:PersistIfDue(false, ScriptStorage.PlayerData.InGamePlaytime)
			pcall(ProcessPendingRareWebhooks) -- [THÊM MỚI] gửi cảnh báo nổ Divine/Secret tức thì trên luồng sạch

			if Config.General.AutoFarm then
				local okTick, errTick = pcall(RunKaitunTick)
				if not okTick then
					DebugLog("WARN", "Kaitun tick error: " .. tostring(errTick))
				end
			else
				SetTask("Auto-Farm paused by user (Click 'Paused' pill on Dashboard to resume)", "Paused", "Idle")
			end

			if Config.Webhook.Enabled and Config.Webhook.Interval > 0 and #tostring(Config.Webhook.URL or "") > 0 and (os.clock() - LastWebhookSentClock) >= Config.Webhook.Interval then -- [SỬA] chỉ gửi định kỳ khi Interval > 0
				LastWebhookSentClock = os.clock()
				task.spawn(function()
					SendStatusWebhook() -- [SỬA] gọi thẳng webhook báo cáo định kỳ
				end)
			end

			task.wait(Config.General.LoopIntervalSeconds)
		end
	end
end)

-- Luồng 3: Heartbeat kiểm tra giới hạn Tab / chống samehwid khi bật hệ thống Key
if KEY_CONFIG.Enabled then
	task.spawn(function()
		while IsInstanceAlive() do -- [SỬA]
			task.wait(KEY_CONFIG.HeartbeatSeconds)
			if IsInstanceAlive() then -- [SỬA]
				pcall(SendKeyHeartbeat)
			end
		end
	end)
end

DebugLog("INFO", "LENNOX Kaitun for Anime Pixel Legends initialized successfully.")
