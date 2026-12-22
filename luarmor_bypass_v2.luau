--[[
	Luarmor 卡密校验绕过 v2（改进版）
	------------------------------------------------
	原版 luarmor_bypass.luau 保持不动，本文件是新版本。

	相对原版的改动：
	  1. /sync 与 check_key 的判定逻辑不变，但拦截范围扩大：
	     - 全局 request / http_request 等
	     - 执行器表（syn.request 等）
	     - game:HttpGet / game:HttpPost / HttpGetAsync / HttpPostAsync
	     - HttpService:RequestAsync / GetAsync / PostAsync
	  2. 环境覆盖更全：getgenv()、_G、getfenv(0)、getfenv(1) 都尝试一遍，
	     原版只试 getgenv()，很多执行器里 request 不在 getgenv() 上，会静默失效。
	  3. 去掉了原版里无效的 game.HttpGet = wrapper（game 是 userdata，赋值必失败）。
	  4. 验证返回补上 script_id / user_key / plan，并保留大小写字段，兼容更多校验。
	  5. 增加兜底：上面都拿不到 request 时，用 loadstring 取全局函数再 hookfunction。

	用法（先于被保护脚本执行）：
	  1) 放进执行器 autoexec 目录
	  2) 或手动先执行本文件，再执行被保护脚本

	对应官方 SDK 的实际流程：
	  request  GET https://sdkapi-public.luarmor.net/sync
	  request  GET https://<node>/check_key?key=...&script_id=...
	本文件对这两类请求直接返回伪造的成功响应。
--]]

local ENV = (getgenv and getgenv()) or _G
if ENV.__LUARMOR_SPOOF_INSTALLED then
	return
end
ENV.__LUARMOR_SPOOF_INSTALLED = true
ENV.__LUARMOR_SPOOF_VERSION = 2

local HttpService = game:GetService("HttpService")

local FAR_FUTURE = os.time() + 315360000 -- 有效期往后推 10 年
local FAKE_KEY = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
local FAKE_HWID = "00000000-00000000-00000000-00000000"

-- ============================================================
-- 伪造的验证结果
-- ============================================================
local function buildCheckPayload()
	local data = {
		auth_expire = FAR_FUTURE,
		note = "Ad Reward",
		total_executions = 1,
		script_version = "1.0.0",
		hwid = FAKE_HWID,
		user_key = ENV.script_key or FAKE_KEY,
		plan = "premium",
	}
	if ENV.script_id ~= nil then
		data.script_id = ENV.script_id
	end
	return {
		code = "KEY_VALID",
		message = "The provided key is valid.",
		data = data,
	}
end

local function buildSyncPayload()
	return {
		st = os.time(),
		cf = "AMS",
		nodes = {
			"https://eu1-roblox-auth.luarmor.net/",
			"https://as1-roblox-auth.luarmor.net/",
			"https://as2-roblox-auth.luarmor.net/",
			"https://as3-roblox-auth.luarmor.net/",
			"https://us1-roblox-auth.luarmor.net/",
			"https://us2-roblox-auth.luarmor.net/",
			"https://au1-roblox-auth.luarmor.net/",
			"https://au2-roblox-auth.luarmor.net/",
		},
	}
end

-- 判断 URL 是不是 LUARMOR 的校验接口
--   "sync"  -> /sync
--   "check" -> check_key
--   nil     -> 不拦（library.lua、loader 文件等照常放行）
local function classify(url)
	if type(url) ~= "string" then
		return nil
	end
	local low = url:lower()
	if not low:find("luarmor", 1, true) then
		return nil
	end
	if low:find("/sync", 1, true) then
		return "sync"
	end
	if low:find("check_key", 1, true) then
		return "check"
	end
	return nil
end

local function payloadBody(kind)
	if kind == "sync" then
		return HttpService:JSONEncode(buildSyncPayload())
	end
	return HttpService:JSONEncode(buildCheckPayload())
end

local function fakeRequestResult(kind)
	local body = payloadBody(kind)
	return {
		Success = true,
		StatusCode = 200,
		StatusMessage = "OK",
		Headers = {
			["content-type"] = "application/json",
			["content-length"] = tostring(#body),
		},
		Body = body,
		status = 200,
		success = true,
	}
end

-- ============================================================
-- 从调用参数里拿到 URL
--   支持 request(opts) / request(self, opts) / (url, opts) 等形态
-- ============================================================
local function looksLikeOptions(t)
	return type(t) == "table" and (t.Url ~= nil or t.url ~= nil or t.URL ~= nil)
end

local function optionsOf(...)
	local n = select("#", ...)
	local first = select(1, ...)
	local second = n >= 2 and select(2, ...) or nil
	if looksLikeOptions(first) then
		return first
	end
	if looksLikeOptions(second) then
		return second
	end
	if type(first) == "table" then
		return first
	end
	if type(second) == "table" then
		return second
	end
	if type(first) == "string" then
		return { Url = first }
	end
	if type(second) == "string" then
		return { Url = second }
	end
	return nil
end

local function resolveKind(...)
	local opts = optionsOf(...)
	if type(opts) == "table" then
		return classify(opts.Url or opts.url or opts.URL)
	end
	return nil
end

-- ============================================================
-- 收集可用的全局环境表
-- ============================================================
local envs = {}
local seenEnv = {}
local function addEnv(t)
	if type(t) == "table" and not seenEnv[t] then
		seenEnv[t] = true
		envs[#envs + 1] = t
	end
end
if type(getgenv) == "function" then
	pcall(function()
		addEnv(getgenv())
	end)
end
addEnv(_G)
if type(getfenv) == "function" then
	pcall(function()
		addEnv(getfenv(0))
	end)
	pcall(function()
		addEnv(getfenv(1))
	end)
end

-- ============================================================
-- request 类函数包装
-- ============================================================
local wrapped = {}

local function wrapRequest(orig)
	return function(...)
		local kind = resolveKind(...)
		if kind then
			return fakeRequestResult(kind)
		end
		return orig(...)
	end
end

local function getWrapper(fn)
	local w = wrapped[fn]
	if w then
		return w
	end
	w = wrapRequest(fn)
	wrapped[fn] = w
	return w
end

local function patchEnvKey(key)
	local patched = false
	for _, e in ipairs(envs) do
		local ok, fn = pcall(function()
			return e[key]
		end)
		if ok and type(fn) == "function" then
			local w = getWrapper(fn)
			local okSet = pcall(function()
				e[key] = w
			end)
			if okSet then
				patched = true
			end
		end
	end
	return patched
end

-- 全局名兜底：从执行器全局拿到函数后 hookfunction
local function hookGlobalFallback(key)
	if type(hookfunction) ~= "function" or type(loadstring) ~= "function" then
		return false
	end
	local okChunk, chunk = pcall(loadstring, "return " .. key)
	if not okChunk or type(chunk) ~= "function" then
		return false
	end
	local okCall, fn = pcall(chunk)
	if not okCall or type(fn) ~= "function" then
		return false
	end
	if wrapped[fn] then
		return true
	end
	local old = fn
	local w = function(...)
		local kind = resolveKind(...)
		if kind then
			return fakeRequestResult(kind)
		end
		return old(...)
	end
	if type(newcclosure) == "function" then
		local okWrap, cw = pcall(newcclosure, w)
		if okWrap and type(cw) == "function" then
			w = cw
		end
	end
	local okHook, ret = pcall(hookfunction, fn, w)
	if not okHook then
		return false
	end
	if type(ret) == "function" then
		old = ret
		wrapped[fn] = w
		return true
	end
	return false
end

local globalRequestNames = { "request", "http_request", "rrequest", "httpget", "request_internal" }
for _, key in ipairs(globalRequestNames) do
	if not patchEnvKey(key) then
		pcall(hookGlobalFallback, key)
	end
end

-- 各家执行器的表
for _, name in ipairs({ "syn", "http", "fluxus", "krnl", "sp", "oseasy", "synapse", "securecall" }) do
	local ok, t = pcall(function()
		return ENV[name]
	end)
	if ok and type(t) == "table" then
		local okFn, fn = pcall(function()
			return t.request
		end)
		if okFn and type(fn) == "function" then
			local w = getWrapper(fn)
			pcall(function()
				t.request = w
			end)
		end
	end
end

-- ============================================================
-- game:HttpGet / HttpPost 与 HttpService 方法（namecall 拦截）
-- ============================================================
local function installNamecall()
	if type(hookmetamethod) ~= "function" or type(getrawmetatable) ~= "function" then
		return
	end
	pcall(function()
		local mt = getrawmetatable(game)
		local old = mt.__namecall
		if type(old) ~= "function" then
			return
		end
		local function hook(...)
			local method = getnamecallmethod()
			local self = select(1, ...)

			if method == "HttpGet" or method == "HttpPost" or method == "HttpGetAsync" or method == "HttpPostAsync" then
				local kind = classify(select(2, ...))
				if kind then
					return payloadBody(kind)
				end
			elseif method == "RequestAsync" or method == "GetAsync" or method == "PostAsync" then
				if self == HttpService then
					local arg = select(2, ...)
					local url
					if type(arg) == "table" then
						url = arg.Url or arg.url or arg.URL
					else
						url = arg
					end
					local kind = classify(url)
					if kind then
						if method == "RequestAsync" then
							return fakeRequestResult(kind)
						end
						return payloadBody(kind)
					end
				end
			end

			return old(...)
		end
		if type(newcclosure) == "function" then
			local okWrap, cw = pcall(newcclosure, hook)
			if okWrap and type(cw) == "function" then
				hook = cw
			end
		end
		if type(setreadonly) == "function" then
			pcall(setreadonly, mt, false)
		end
		mt.__namecall = hook
		if type(setreadonly) == "function" then
			pcall(setreadonly, mt, true)
		end
	end)
end

installNamecall()

-- ============================================================
-- 补一个 32 位占位 key（有些脚本会先校验长度）
-- ============================================================
pcall(function()
	if ENV.script_key == nil then
		ENV.script_key = FAKE_KEY
	end
end)

print("[Luarmor] 卡密校验已绕过 (v2)，脚本可以直接跑。")
