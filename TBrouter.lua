if not game:IsLoaded() then
	game.Loaded:Wait()
end

local HttpService = game:GetService("HttpService")
local Env = (typeof(getgenv) == "function" and getgenv()) or _G

local BASE_RAW_URL = "https://raw.githubusercontent.com/The-Lennox-Hub/lennox-scripts/main"

local ROUTES_BY_PRODUCT = {
	["apl_kaitun"] = BASE_RAW_URL .. "/apl/Lennox_APL_Kaitun.lua",
}

local PRODUCT_BY_PLACE_ID = {
	[127888232241302] = "apl_kaitun",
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
if not game:IsLoaded() then game.Loaded:Wait() end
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

local nowRouterClock = os.clock()
if Env.__LENNOX_ROUTER_FETCHING or (type(Env.__LENNOX_ROUTER_LAST_BOOT) == "number" and (nowRouterClock - Env.__LENNOX_ROUTER_LAST_BOOT) < 6) then
	return
end
Env.__LENNOX_ROUTER_FETCHING = true
Env.__LENNOX_ROUTER_LAST_BOOT = nowRouterClock

local okFetch, sourceCode = false, nil
for _ = 1, 5 do
	okFetch, sourceCode = pcall(function()
		return game:HttpGet(sourceUrl)
	end)
	if okFetch and type(sourceCode) == "string" and #sourceCode >= 32 then
		break
	end
	task.wait(2)
end

if not okFetch or type(sourceCode) ~= "string" or #sourceCode < 32 then
	Env.__LENNOX_ROUTER_FETCHING = false
	Env.__LENNOX_ROUTER_LAST_BOOT = nil
	warn("[LENNOX ROUTER] Failed to fetch source from: " .. tostring(sourceUrl))
	return
end

local compiledFn, compileErr = loadstring(sourceCode, "LENNOX_" .. tostring(productKey))
if not compiledFn then
	Env.__LENNOX_ROUTER_FETCHING = false
	Env.__LENNOX_ROUTER_LAST_BOOT = nil
	warn("[LENNOX ROUTER] Syntax error while loading source: " .. tostring(compileErr))
	return
end

local okRun, runErr = pcall(compiledFn)
Env.__LENNOX_ROUTER_FETCHING = false
if not okRun then
	warn("[LENNOX ROUTER] Runtime startup error: " .. tostring(runErr))
end
