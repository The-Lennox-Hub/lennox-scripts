-- ============================================================================
-- LENNOX MULTI-GAME ROUTER LOADER (Lennox_Router.lua)
-- Nhiệm vụ:
--   1. Đọc getgenv().Key, getgenv().Product và getgenv().Config do Loader người dùng truyền vào
--   2. Tự nhận diện game qua Product hoặc PlaceId (sẵn sàng mở rộng cho nhiều game của LENNOX)
--   3. Tự động đăng ký queue_on_teleport để khi dịch chuyển vào phó bản Raid/Dungeon không mất Config
--   4. Tải và thực thi đúng file source chính
-- ============================================================================

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local HttpService = game:GetService("HttpService")
local Env = (typeof(getgenv) == "function" and getgenv()) or _G

-- FILL: Thay BASE_RAW_URL bằng địa chỉ Raw GitHub hoặc Cloudflare Worker của bạn
local BASE_RAW_URL = "https://raw.githubusercontent.com/The-Lennox-Hub/lennox-scripts/main"

local ROUTES_BY_PRODUCT = {
	["apl_kaitun"] = BASE_RAW_URL .. "/apl/Lennox_APL_Kaitun.lua",
	-- Mở rộng thêm các script khác của LENNOX tại đây:
	-- ["bf_kaitun"] = BASE_RAW_URL .. "/Lennox_BF_Kaitun.lua",
}

local PRODUCT_BY_PLACE_ID = {
	[127888232241302] = "apl_kaitun", -- Anime Pixel Legends (Main Lobby / Root Place)
}

local function ResolveTargetUrl()
	local explicitProduct = type(Env.Product) == "string" and Env.Product or nil
	if explicitProduct and ROUTES_BY_PRODUCT[explicitProduct] then
		return explicitProduct, ROUTES_BY_PRODUCT[explicitProduct]
	end
	local detectedProduct = PRODUCT_BY_PLACE_ID[game.PlaceId]
	if detectedProduct and ROUTES_BY_PRODUCT[detectedProduct] then
		Env.Product = detectedProduct
		return detectedProduct, ROUTES_BY_PRODUCT[detectedProduct]
	end
	return nil, nil
end

local productKey, sourceUrl = ResolveTargetUrl()
if not sourceUrl then
	warn(string.format("[LENNOX ROUTER] Unsupported PlaceId (%d) and no valid getgenv().Product specified.", game.PlaceId))
	return
end

-- Giữ nguyên Key, Config và tổng thời gian chạy khi game dịch chuyển người chơi sang Sub-Place (Raid / Boss Rush)
local queueTeleport = (typeof(queue_on_teleport) == "function" and queue_on_teleport)
	or (typeof(syn) == "table" and typeof(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
	or (typeof(fluxus) == "table" and typeof(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)

if queueTeleport and not Env.__LENNOX_TELEPORT_QUEUED then
	Env.__LENNOX_TELEPORT_QUEUED = true
	local okJson, cfgJson = pcall(function()
		return HttpService:JSONEncode(Env.Config or {})
	end)
	local routerUrl = BASE_RAW_URL .. "/TBrouter.lua"
	local bootstrap = string.format(
		[[
local Env = (typeof(getgenv) == "function" and getgenv()) or _G
Env.Key = %q
Env.Product = %q
Env.__LENNOX_APL_PRIOR_SECONDS = %d
Env.Config = game:GetService("HttpService"):JSONDecode(%q)
loadstring(game:HttpGet(%q))()
]],
		tostring(Env.Key or ""),
		tostring(productKey),
		math.floor(tonumber(Env.__LENNOX_APL_PRIOR_SECONDS) or 0),
		okJson and cfgJson or "{}",
		routerUrl
	)
	pcall(queueTeleport, bootstrap)
end

-- Chống autoexec + queue_on_teleport gọi chồng 2 bản song song trong cùng 1 lần tải game
local nowRouterClock = os.clock() -- [THÊM MỚI]
if Env.__LENNOX_ROUTER_FETCHING or (type(Env.__LENNOX_ROUTER_LAST_BOOT) == "number" and (nowRouterClock - Env.__LENNOX_ROUTER_LAST_BOOT) < 6) then -- [THÊM MỚI]
	return -- [THÊM MỚI]
end -- [THÊM MỚI]
Env.__LENNOX_ROUTER_FETCHING = true -- [THÊM MỚI]
Env.__LENNOX_ROUTER_LAST_BOOT = nowRouterClock -- [THÊM MỚI]

-- Tải mã nguồn chính
local okFetch, sourceCode = pcall(function()
	return game:HttpGet(sourceUrl)
end)

if not okFetch or type(sourceCode) ~= "string" or #sourceCode < 32 then
	Env.__LENNOX_ROUTER_FETCHING = false -- [THÊM MỚI] mở khóa nếu tải mạng thất bại để có thể chạy thử lại ngay
	Env.__LENNOX_ROUTER_LAST_BOOT = nil -- [THÊM MỚI]
	warn("[LENNOX ROUTER] Failed to fetch source from: " .. tostring(sourceUrl))
	return
end

local compiledFn, compileErr = loadstring(sourceCode, "LENNOX_" .. tostring(productKey))
if not compiledFn then
	Env.__LENNOX_ROUTER_FETCHING = false -- [THÊM MỚI]
	Env.__LENNOX_ROUTER_LAST_BOOT = nil -- [THÊM MỚI]
	warn("[LENNOX ROUTER] Syntax error while loading source: " .. tostring(compileErr))
	return
end

local okRun, runErr = pcall(compiledFn) -- [SỬA] bọc pcall để luôn giải phóng cờ __LENNOX_ROUTER_FETCHING an toàn
Env.__LENNOX_ROUTER_FETCHING = false -- [THÊM MỚI]
if not okRun then -- [THÊM MỚI]
	warn("[LENNOX ROUTER] Runtime startup error: " .. tostring(runErr)) -- [THÊM MỚI]
end -- [THÊM MỚI]
