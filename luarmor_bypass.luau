--[[
	Luarmor 卡密校验绕过 (Luarmor Auth Spoof)
	------------------------------------------------
	作用：
	  拦截 LUARMOR 的验证请求，让 sync / check_key 一律返回「卡密有效」，
	  受 LUARMOR 保护的脚本会直接放行 —— 不需要真卡密。

	用法（二选一）：
	  1) 放进执行器的 autoexec 目录，自动生效
	  2) 先执行本文件，再去执行被保护的脚本

	说明：
	  - 只拦截 LUARMOR 的验证接口，脚本本体下载和其它网络请求原样走
	  - 可以重复执行，不会重复包装
--]]

local HttpService = game:GetService("HttpService")
local ENV = (getgenv and getgenv()) or _G

if ENV.__LUARMOR_SPOOF_INSTALLED then
	return
end
ENV.__LUARMOR_SPOOF_INSTALLED = true

-- ============================================================
-- 伪造的验证结果
-- ============================================================
local FAR_FUTURE = os.time() + 315360000 -- 有效期往后推 10 年

local function buildCheckPayload()
	return {
		code = "KEY_VALID",
		message = "The provided key is valid.",
		data = {
			auth_expire = FAR_FUTURE,
			note = "Ad Reward",
			total_executions = 1,
			script_version = "0000",
			hwid = "00000000-00000000-00000000-00000000",
		},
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

-- 判断这个 URL 是不是 LUARMOR 的校验接口
--   "sync"  -> /sync
--   "check" -> check_key / external_check_key
--   nil     -> 不拦（脚本本体 loader 文件等照常放行）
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

-- ============================================================
-- request 类函数：request / http_request / syn.request / http.request ...
-- 统一返回执行器那套 { Success, StatusCode, StatusMessage, Headers, Body }
-- ============================================================
local wrapped = {}

local function wrapRequest(orig)
	return function(...)
		local n = select("#", ...)
		local first = select(1, ...)
		local second = n >= 2 and select(2, ...) or nil

		-- 两种常见调用形态: fn(opts)  /  fn(self, opts)
		local opts = first
		if type(first) ~= "table" then
			opts = second
		end

		if type(opts) == "table" then
			local url = opts.Url or opts.url or opts.URL
			local kind = classify(url)
			if kind then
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
				}
			end
		end

		return orig(...)
	end
end

local function tryHook(tbl, key)
	if type(tbl) ~= "table" and type(tbl) ~= "userdata" then
		return
	end
	local ok, fn = pcall(function()
		return tbl[key]
	end)
	if not ok or type(fn) ~= "function" then
		return
	end
	local target = wrapped[fn]
	if not target then
		local ok2, w = pcall(wrapRequest, fn)
		if not ok2 then
			return
		end
		wrapped[fn] = w
		target = w
	end
	pcall(function()
		tbl[key] = target
	end)
end

-- 全局
tryHook(ENV, "request")
tryHook(ENV, "http_request")
tryHook(ENV, "rrequest")
tryHook(ENV, "httpget")
tryHook(ENV, "request_internal")

-- 各家执行器的表
for _, name in ipairs({ "syn", "http", "fluxus", "krnl", "sp", "oseasy", "synapse", "securecall" }) do
	local ok, t = pcall(function()
		return ENV[name]
	end)
	if ok and type(t) == "table" then
		tryHook(t, "request")
	end
end

-- ============================================================
-- game:HttpGet / game:HttpPost 这类
-- ============================================================
local function hookGameMethod(name)
	local ok, orig = pcall(function()
		return game[name]
	end)
	if not ok or type(orig) ~= "function" then
		return
	end
	local function wrapper(self, url, ...)
		local kind = classify(url)
		if kind then
			return payloadBody(kind)
		end
		return orig(self, url, ...)
	end
	pcall(function()
		game[name] = wrapper
	end)
	pcall(function()
		ENV[name] = function(url, ...)
			local kind = classify(url)
			if kind then
				return payloadBody(kind)
			end
			return orig(game, url, ...)
		end
	end)
end

hookGameMethod("HttpGet")
hookGameMethod("HttpPost")
hookGameMethod("HttpGetAsync")
hookGameMethod("HttpPostAsync")

-- ============================================================
-- 兜底层：执行器带 hookfunction / hookmetamethod 的话再包一层
--   （拦 HttpService:RequestAsync 和 game:HttpGet 的 namecall）
-- ============================================================
if type(hookfunction) == "function" then
	pcall(function()
		local hs = game:GetService("HttpService")
		for _, m in ipairs({ "RequestAsync", "GetAsync", "PostAsync" }) do
			local ok, orig = pcall(function()
				return hs[m]
			end)
			if ok and type(orig) == "function" then
				hookfunction(orig, function(self, a, b)
					local url = type(a) == "table" and a.Url or a
					local kind = classify(url)
					if kind then
						local body = payloadBody(kind)
						if m == "RequestAsync" then
							return {
								Success = true,
								StatusCode = 200,
								StatusMessage = "OK",
								Headers = {},
								Body = body,
							}
						end
						return body
					end
					return orig(self, a, b)
				end)
			end
		end
	end)
end

if type(hookmetamethod) == "function" and type(getrawmetatable) == "function" then
	pcall(function()
		local mt = getrawmetatable(game)
		local old = mt.__namecall
		if old then
			if type(setreadonly) == "function" then
				setreadonly(mt, false)
			end
			mt.__namecall = newcclosure(function(self, ...)
				local method = getnamecallmethod()
				if method == "HttpGet" or method == "HttpPost" or method == "HttpGetAsync" or method == "HttpPostAsync" then
					local kind = classify((...))
					if kind then
						return payloadBody(kind)
					end
				end
				return old(self, ...)
			end)
			if type(setreadonly) == "function" then
				setreadonly(mt, true)
			end
		end
	end)
end

-- ============================================================
-- 顺手把 script_key 补一个 32 位占位串（有些脚本会先校验长度）
-- ============================================================
pcall(function()
	if ENV.script_key == nil then
		ENV.script_key = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	end
end)

print("[Luarmor] 卡密校验已绕过，脚本可以直接跑。")
