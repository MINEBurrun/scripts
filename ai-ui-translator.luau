-- ai-ui-translator.luau
-- v1.0 · 通用 Roblox 客户端 · 界面 AI 翻译（OpenAI 兼容接口）
--
-- 作用：扫描 PlayerGui 里可见的 TextLabel / TextButton 文字（以及 TextBox 的
--       PlaceholderText），把还没翻译过的文字批量发给 AI，再把译文写回界面。
--       会持续监控新出现或被游戏改回原文的文本；数字会用占位符保护，
--       计时器/计数器变化不会重复消耗额度。
--       默认同时扫描 gethui() 里其他脚本的界面（includeOtherScripts=false 可关）。
--       译文按「PlaceId + 服务器 JobId」持久化到执行器工作目录的
--       ai_ui_translator_cache/<PlaceId>/<JobId>.json，界面刷新/重开/重新注入后直接复用；
--       游戏把译文改回原文时会持续写回，不放弃。缓存不含 API Key。
-- 依赖：执行器提供 request 或 http_request（用于 POST 到 AI 接口）。
--       默认接口是 DeepSeek：https://api.deepseek.com/chat/completions
--       也可填任意 OpenAI 兼容接口（OpenAI、中转站、本地网关等）。
-- 用法：执行脚本 → 在弹窗填 API Key（默认目标语言“简体中文”）→ 点“开始 / 应用”。
--       Key 只保存在本次运行的内存里，不写文件、不上传到接口以外的地址。
--
-- 也可在执行前设置自动配置（脚本调用/测试用）：
--   getgenv().__AIUITranslatorConfig = {
--       apiKey = "sk-...",
--       endpoint = "https://api.deepseek.com/chat/completions",
--       model = "deepseek-chat",
--       target = "简体中文",
--       autoStart = true,          -- 默认 true（有 apiKey 时自动开始）
--       onlyGuiNames = {"MainGui"}, -- 可选：只扫描这些 ScreenGui 名字
--       includeCoreGui = false,    -- 默认 false；聊天框等在 CoreGui 里，翻译会逐条收费
--       includeOtherScripts = true, -- 默认 true；扫描 gethui() 里其他脚本的界面
--       onlyVisible = true,        -- 默认 true，只翻译可见文字
--       maxBatch = 32,             -- 每次请求最多发送的字符串数
--       maxChars = 4000,           -- 每次请求最多发送的字符数
--       pollInterval = 0.3,        -- 扫描间隔（秒）
--       debug = false,
--   }
-- 再次执行本脚本会先还原并卸载旧实例。
-- 控制对象：getgenv().__AIUITranslator
--   :getEngine().stats / :stop(true) / :destroy()

local VERSION = "1.0"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local localPlayer = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G

-- 先卸载旧实例（并还原它改过的文字）
if type(env.__AIUITranslator) == "table" and type(env.__AIUITranslator.destroy) == "function" then
	pcall(env.__AIUITranslator.destroy)
end

local AUTO = (type(env.__AIUITranslatorConfig) == "table" and env.__AIUITranslatorConfig) or nil

local function trim(s)
	s = tostring(s or "")
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- 支持填 Base URL（如 https://api.deepseek.com/v1）或完整 .../chat/completions
local function normalizeEndpoint(endpoint)
	endpoint = trim(endpoint)
	if endpoint == "" then
		return endpoint
	end
	endpoint = endpoint:gsub("/+$", "")
	if endpoint:match("/chat/completions$") then
		return endpoint
	end
	if endpoint:match("^https?://[^/]+$") then
		return endpoint .. "/v1/chat/completions"
	end
	return endpoint .. "/chat/completions"
end

local function clampNumber(value, default, minValue, maxValue)
	local n = tonumber(value)
	if not n then
		return default
	end
	if n < minValue then
		n = minValue
	end
	if n > maxValue then
		n = maxValue
	end
	return n
end

local function redact(message, secret)
	message = tostring(message or "")
	if type(secret) == "string" and #secret >= 4 then
		local pattern = secret:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1")
		message = message:gsub(pattern, "***")
	end
	return message
end

-- ───────────────────────── HTTP ─────────────────────────

local function getProviders()
	local list = {}
	local seen = {}

	local function add(name, fn)
		if type(fn) == "function" and not seen[fn] then
			seen[fn] = true
			list[#list + 1] = { name = name, fn = fn }
		end
	end

	add("request", rawget(env, "request") or rawget(_G, "request"))
	add("http_request", rawget(env, "http_request") or rawget(_G, "http_request"))

	local syn = rawget(env, "syn") or rawget(_G, "syn")
	if type(syn) == "table" then
		add("syn.request", rawget(syn, "request"))
	end

	local httpLib = rawget(env, "http") or rawget(_G, "http")
	if type(httpLib) == "table" then
		add("http.request", rawget(httpLib, "request"))
	end

	local ok, hs = pcall(function()
		return game:GetService("HttpService")
	end)
	if ok and hs then
		add("HttpService:RequestAsync", function(options)
			return hs:RequestAsync(options)
		end)
	end

	return list
end

local function httpPost(providers, url, headers, body)
	if #providers == 0 then
		return { ok = false, status = 0, body = "", error = "执行器没有可用的 HTTP POST 函数（需要 request 或 http_request）" }
	end

	local lastError = nil
	for _, provider in ipairs(providers) do
		local ok, res = pcall(provider.fn, {
			Url = url,
			Method = "POST",
			Headers = headers,
			Body = body,
		})

		if ok and res ~= nil then
			if type(res) == "table" then
				local status = tonumber(res.StatusCode or res.Status or res.status) or 0
				local responseBody = res.Body
				if responseBody == nil then
					responseBody = res.body
				end
				if responseBody == nil then
					responseBody = res.Content
				end
				if responseBody == nil then
					responseBody = ""
				end
				responseBody = tostring(responseBody)

				if res.Success == false and status == 0 then
					lastError = responseBody ~= "" and responseBody:sub(1, 200) or (provider.name .. " 请求失败")
					continue
				end

				return {
					ok = true,
					status = status,
					body = responseBody,
					provider = provider.name,
				}
			elseif type(res) == "string" then
				return {
					ok = true,
					status = 200,
					body = res,
					provider = provider.name,
				}
			end
		else
			lastError = tostring(res)
		end
	end

	return {
		ok = false,
		status = 0,
		body = "",
		error = lastError or "HTTP 请求失败",
	}
end

-- ───────────────────────── 文本处理 ─────────────────────────

local function splitSpace(s)
	local lead, core, tail = s:match("^(%s*)(.-)(%s*)$")
	return lead or "", core or s, tail or ""
end

local function hasLatin(s)
	return s:find("[A-Za-z]") ~= nil
end

local function hasCJK(s)
	-- UTF-8 三字节区间的首字节 E4..E9 覆盖主要汉字
	return s:find("[\228-\233]") ~= nil
end

local function hasKana(s)
	-- 平假名 U+3040..309F、片假名 U+30A0..30FF
	return s:find("\227[\129\130]") ~= nil
end

local function hasLetter(s)
	return s:find("[A-Za-z]") ~= nil or s:find("[\128-\255]") ~= nil
end

local function looksLikeKeyOrIcon(core)
	if core:find("^https?://%S+$") then
		return true
	end
	if core:find("^[%w_%.+-]+@[%w_%.+-]+$") then
		return true
	end
	if not core:find("%s") then
		-- ui.play / v1.2.3 / abc_def / triangle-exclamation
		if core:find("^[%w_]+%.[%w_%.]+$") then
			return true
		end
		if core:find("^[%w_]+_[%w_]+$") then
			return true
		end
	end
	return false
end

local function looksLikeLeaderboardName(core)
	-- #1 Player_Name
	if core:match("^#%d+%s+[%w_]+$") then
		return true
	end
	return false
end

local function isProbablyTargetLanguage(core, target)
	local lower = target:lower()
	local latin = hasLatin(core)
	local kana = hasKana(core)
	local cjk = hasCJK(core)

	if lower:find("chinese", 1, true) or target:find("中文", 1, true) or target:find("汉语", 1, true) or target:find("漢語", 1, true) or lower:find("zh", 1, true) then
		if cjk and not kana and not latin then
			return true
		end
	elseif lower:find("japanese", 1, true) or target:find("日本語", 1, true) or target:find("日语", 1, true) or target:find("日文", 1, true) then
		if kana and not latin then
			return true
		end
	elseif lower:find("korean", 1, true) or target:find("한국어", 1, true) or target:find("韩语", 1, true) or target:find("韓語", 1, true) then
		if core:find("[\234-\237]") then
			return true
		end
	end

	return false
end

local function shouldTranslate(core, target)
	if #core == 0 or #core > 2000 then
		return false
	end
	if not hasLetter(core) then
		return false
	end
	if looksLikeKeyOrIcon(core) or looksLikeLeaderboardName(core) then
		return false
	end
	if isProbablyTargetLanguage(core, target) then
		return false
	end
	return true
end

-- 把数字替换成占位符 {n1} {n2}…，避免计时器/计数器每个数字都发一次请求
local function normalizeNumbers(text)
	local nums = {}
	local count = 0
	local out = text:gsub("%d[%d%.,]*", function(match)
		count = count + 1
		nums[count] = match
		return "{n" .. count .. "}"
	end)
	return out, nums
end

local function fillTranslation(template, nums)
	return (template:gsub("{n(%d+)}", function(index)
		local i = tonumber(index) or 0
		return nums[i] or ""
	end))
end

local function placeholdersOk(key, translation)
	for index in key:gmatch("{n(%d+)}") do
		if not translation:find("{n" .. index .. "}", 1, true) then
			return false
		end
	end
	return true
end

local function tagsOk(key, translation)
	for tag in key:gmatch("<[^>]+>") do
		if not translation:find(tag, 1, true) then
			return false
		end
	end
	return true
end

-- ───────────────────────── AI 请求 ─────────────────────────

local function translateBatch(providers, cfg, keys)
	local arrayJson = HttpService:JSONEncode(keys)
	local systemPrompt = table.concat({
		"You are a localization engine for a Roblox game interface.",
		"Translate every input string into " .. cfg.target .. ".",
		"Rules:",
		"1. Return a single JSON object. Each key must be the exact input string, and each value its translation.",
		"2. Keep placeholders {n1}, {n2}, ... exactly as written, even if grammar moves them. Never add or remove placeholders.",
		"3. Keep Roblox rich text tags (like <b>, <font face=\"...\">, </font>), line breaks, URLs, numbers, player names, usernames and code identifiers unchanged.",
		"4. If a string is already in " .. cfg.target .. ", or is a player name, username, symbol, or icon ligature name, return it unchanged.",
		"5. Keep UI translations short and natural. Never add explanations or notes.",
		"6. Include every input string as a key, even when unchanged.",
	}, "\n")

	local body = HttpService:JSONEncode({
		model = cfg.model,
		messages = {
			{ role = "system", content = systemPrompt },
			{ role = "user", content = "Strings as a JSON array:\n" .. arrayJson },
		},
		temperature = 0.2,
		stream = false,
	})

	local headers = {
		["Content-Type"] = "application/json",
		["Accept"] = "application/json",
		["Authorization"] = "Bearer " .. cfg.apiKey,
	}

	local response = httpPost(providers, cfg.endpoint, headers, body)
	if not response.ok then
		return nil, response.error or "HTTP 请求失败"
	end

	if response.status ~= 0 and (response.status < 200 or response.status >= 300) then
		local message = response.body
		local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, response.body)
		if okDecode and type(decoded) == "table" and type(decoded.error) == "table" and decoded.error.message then
			message = tostring(decoded.error.message)
		end
		local hint = ""
		if response.status == 401 then
			hint = "（API Key 无效或已过期）"
		elseif response.status == 402 then
			hint = "（账户余额不足）"
		elseif response.status == 404 then
			hint = "（接口地址错误，通常应以 /chat/completions 结尾）"
		elseif response.status == 429 then
			hint = "（请求太频繁或额度不足）"
		end
		return nil, ("HTTP %d%s：%s"):format(response.status, hint, tostring(message):sub(1, 260))
	end

	local okDecode, data = pcall(HttpService.JSONDecode, HttpService, response.body)
	if not okDecode or type(data) ~= "table" then
		return nil, "AI 返回的不是 JSON：" .. tostring(response.body):sub(1, 160)
	end

	local content = data.choices
		and data.choices[1]
		and data.choices[1].message
		and data.choices[1].message.content
	if type(content) ~= "string" then
		return nil, "AI 返回缺少 choices[1].message.content"
	end

	-- 去掉可能的 ```json 围栏，只取最外层对象
	content = content:gsub("^%s*```%w*%s*", ""):gsub("%s*```%s*$", "")
	local startPos = content:find("{", 1, true)
	local endPos = select(2, content:match(".*()"))
	if startPos and endPos and endPos >= startPos then
		content = content:sub(startPos, endPos)
	end

	local okMap, map = pcall(HttpService.JSONDecode, HttpService, content)
	if not okMap or type(map) ~= "table" then
		return nil, "AI 返回的 JSON 无法解析"
	end
	if map[keys[1]] == nil and type(map.translations) == "table" then
		map = map.translations
	end

	local result = {}
	local asArray = #map == #keys
	for i, key in ipairs(keys) do
		local value = map[key]
		if value == nil and asArray then
			value = map[i]
		end
		if type(value) == "string" and value ~= "" then
			if not placeholdersOk(key, value) or not tagsOk(key, value) then
				value = key
			end
			result[key] = value
		else
			result[key] = key
		end
	end

	return result
end

-- ───────────────────────── 持久化翻译缓存 ─────────────────────────
-- 按服务器（PlaceId + JobId）分开保存：
--   ai_ui_translator_cache/<PlaceId>/<JobId>.json
-- 文件里按目标语言分组，只保存真正改变了原文的译文；不保存 API Key。
local CACHE_ROOT = "ai_ui_translator_cache"
local CACHE_ENV_KEY = "__AIUITranslatorServerCache"
local LEGACY_ENV_KEY = "__AIUITranslatorCache"
local LEGACY_CACHE_FILE = "ai_ui_translator_cache.json"
local MAX_CACHE_PER_SCOPE = 20000
local MAX_CACHE_FILE_BYTES = 8 * 1024 * 1024

local function readExecutorFile(name)
	local readFile = rawget(env, "readfile") or rawget(_G, "readfile")
	if type(readFile) ~= "function" then
		return nil
	end
	local ok, content = pcall(readFile, name)
	if ok and type(content) == "string" then
		return content
	end
	return nil
end

local function writeExecutorFile(name, content)
	local writeFile = rawget(env, "writefile") or rawget(_G, "writefile")
	if type(writeFile) ~= "function" then
		return false
	end
	return (pcall(writeFile, name, content))
end

local function getExecutorFunction(name)
	return rawget(env, name) or rawget(_G, name)
end

local function deleteExecutorFile(name)
	local fn = getExecutorFunction("delfile")
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn, name))
end

local function ensureFolder(path)
	local fn = getExecutorFunction("makefolder")
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn, path))
end

local CACHE_MAGIC_ZSTD = "AIZ1"

local function getCompressor()
	local fn = getExecutorFunction("zstdcompress") or getExecutorFunction("zstd_compress")
	if type(fn) == "function" then
		return fn
	end
	return nil
end

local function getDecompressor()
	local fn = getExecutorFunction("zstddecompress") or getExecutorFunction("zstd_decompress")
	if type(fn) == "function" then
		return fn
	end
	return nil
end

local function decodeCacheContent(content)
	if type(content) ~= "string" or #content == 0 then
		return nil, false
	end
	local payload = content
	local wasCompressed = false
	if content:sub(1, 4) == CACHE_MAGIC_ZSTD then
		local decompress = getDecompressor()
		if type(decompress) ~= "function" then
			return nil, true
		end
		local ok, decoded = pcall(decompress, content:sub(5))
		if not ok or type(decoded) ~= "string" then
			return nil, true
		end
		payload = decoded
		wasCompressed = true
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, payload)
	if ok and type(data) == "table" then
		return data, wasCompressed
	end
	return nil, wasCompressed
end

local function encodeServerSnapshot(snapshot)
	local ok, json = pcall(HttpService.JSONEncode, HttpService, snapshot)
	if not ok or type(json) ~= "string" then
		return nil
	end
	local compress = getCompressor()
	if compress then
		local okCompress, compressed = pcall(compress, json)
		if okCompress and type(compressed) == "string" and #compressed < #json then
			return CACHE_MAGIC_ZSTD .. compressed
		end
	end
	return json
end

local function sanitizePathPart(value)
	local s = tostring(value or "")
	s = s:gsub("[/\\:*?\"<>|%s]+", "_")
	if s == "" then
		s = "_"
	end
	return s
end

local function makeServerKey(placeId, jobId)
	local job = tostring(jobId or "")
	if job == "" then
		job = "_local"
	end
	return sanitizePathPart(placeId) .. "/" .. sanitizePathPart(job)
end

local function getServerFolder(placeId)
	return CACHE_ROOT .. "/" .. sanitizePathPart(placeId)
end

local function getServerFile(placeId, jobId)
	local job = tostring(jobId or "")
	if job == "" then
		job = "_local"
	end
	return getServerFolder(placeId) .. "/" .. sanitizePathPart(job) .. ".json"
end

local function countTableKeys(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

local function mergeLanguageMaps(targetServer, sourceServer)
	if type(sourceServer) ~= "table" then
		return false
	end
	local changed = false
	for language, sourceMap in pairs(sourceServer) do
		if type(language) == "string" and type(sourceMap) == "table" then
			local targetMap = targetServer[language]
			if type(targetMap) ~= "table" then
				targetMap = {}
				targetServer[language] = targetMap
			end
			for source, translation in pairs(sourceMap) do
				if type(source) == "string" and type(translation) == "string" and targetMap[source] == nil then
					targetMap[source] = translation
					changed = true
				end
			end
		end
	end
	return changed
end

local function makeServerSnapshot(serverCache)
	local snapshot = {}
	for language, scope in pairs(serverCache) do
		if type(language) == "string" and type(scope) == "table" then
			local entries = {}
			local count = 0
			for source, translation in pairs(scope) do
				if type(source) == "string" and type(translation) == "string" and source ~= translation then
					entries[source] = translation
					count = count + 1
					if count >= MAX_CACHE_PER_SCOPE then
						break
					end
				end
			end
			if count > 0 then
				snapshot[language] = entries
			end
		end
	end
	return snapshot
end

local function saveServerCache(serverCache, placeId, jobId)
	ensureFolder(CACHE_ROOT)
	ensureFolder(getServerFolder(placeId))
	local snapshot = makeServerSnapshot(serverCache)
	local encoded = encodeServerSnapshot(snapshot)
	if type(encoded) == "string" and #encoded <= MAX_CACHE_FILE_BYTES then
		return writeExecutorFile(getServerFile(placeId, jobId), encoded) == true
	end
	return false
end

local function getSharedCache(placeId, jobId)
	local shared = rawget(env, CACHE_ENV_KEY)
	if type(shared) ~= "table" then
		shared = {}
	end

	local serverKey = makeServerKey(placeId, jobId)
	local serverCache = shared[serverKey]
	if type(serverCache) ~= "table" then
		serverCache = {}
		shared[serverKey] = serverCache
	end
	local changed = false

	-- 新格式：当前服务器自己的文件
	local content = readExecutorFile(getServerFile(placeId, jobId))
	if content and #content > 0 and #content <= MAX_CACHE_FILE_BYTES then
		local data, wasCompressed = decodeCacheContent(content)
		if type(data) == "table" then
			if mergeLanguageMaps(serverCache, data) then
				changed = true
			end
			if not wasCompressed and getCompressor() then
				-- 旧的明文 JSON 中转成 zstd 压缩
				changed = true
			end
		end
	end

	-- 旧格式 1：内存里的按 PlaceId 缓存
	local legacyEnv = rawget(env, LEGACY_ENV_KEY)
	if type(legacyEnv) == "table" and type(legacyEnv[tostring(placeId)]) == "table" then
		if mergeLanguageMaps(serverCache, legacyEnv[tostring(placeId)]) then
			changed = true
		end
	end

	-- 旧格式 2：单个 ai_ui_translator_cache.json，把当前游戏的数据搬进当前服务器
	local legacyContent = readExecutorFile(LEGACY_CACHE_FILE)
	local legacyData = nil
	if legacyContent and #legacyContent > 0 then
		local ok, legacy = pcall(HttpService.JSONDecode, HttpService, legacyContent)
		if ok and type(legacy) == "table" then
			local legacyForPlace = legacy[tostring(placeId)]
			if type(legacyForPlace) == "table" then
				if mergeLanguageMaps(serverCache, legacyForPlace) then
					changed = true
				end
				legacyData = legacy
			end
		end
	end

	rawset(env, CACHE_ENV_KEY, shared)
	local saved = true
	if changed then
		saved = saveServerCache(serverCache, placeId, jobId)
	end

	-- 新服务器文件写成功后，再删除/裁剪旧单文件，避免写失败丢缓存
	if legacyData and saved then
		local placeKey = tostring(placeId)
		legacyData[placeKey] = nil
		local hasOtherPlaces = false
		for _ in pairs(legacyData) do
			hasOtherPlaces = true
			break
		end
		if hasOtherPlaces then
			local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, legacyData)
			if okEnc and type(encoded) == "string" then
				writeExecutorFile(LEGACY_CACHE_FILE, encoded)
			end
		elseif not deleteExecutorFile(LEGACY_CACHE_FILE) then
			writeExecutorFile(LEGACY_CACHE_FILE, "{}")
		end
	end
	return shared, serverKey
end

local function getCacheScope(shared, serverKey, target)
	local serverCache = shared[serverKey]
	if type(serverCache) ~= "table" then
		serverCache = {}
		shared[serverKey] = serverCache
	end
	local targetKey = tostring(target or "")
	local scope = serverCache[targetKey]
	if type(scope) ~= "table" then
		scope = {}
		serverCache[targetKey] = scope
	end
	return scope
end

local function getGethuiRoot()
	local fn = rawget(env, "gethui") or rawget(_G, "gethui")
	if type(fn) ~= "function" then
		fn = gethui
	end
	if type(fn) ~= "function" then
		return nil
	end
	local ok, root = pcall(fn)
	if ok and typeof(root) == "Instance" then
		return root
	end
	return nil
end

-- ───────────────────────── 翻译引擎 ─────────────────────────

local function createEngine(cfg, ui)
	local providers = getProviders()
	if #providers == 0 then
		ui.setStatus("当前执行器没有 request / http_request，无法调用 AI 接口。", true)
		return nil
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui", 15)
	if not playerGui then
		ui.setStatus("找不到 PlayerGui。", true)
		return nil
	end

	local engine = {
		running = true,
		paused = false,
		stats = {
			translated = 0,
			requests = 0,
			errors = 0,
			skipped = 0,
		},
		lastError = nil,
		failCount = 0,
		nextTryAt = 0,
		inFlight = false,
		activeRequests = 0,
		wakeScan = false,
		wakeWorker = false,
		writing = nil,
		trackedCount = 0,
		pendingCount = 0,
	}

	local pending = {}
	local pendingSet = {}
	local inflightKeys = {}
	local textSignals = {}
	local textSignalLast = {}
	local tracked = {}
	local states = {}
	local connections = {}
	local trackedCount = 0
	local scanRoots = {}
	local WRITE_CHUNK = 10
	local MAX_CONCURRENT_REQUESTS = 2

	local placeId = game.PlaceId
	local jobId = game.JobId
	local sharedCache, serverKey = getSharedCache(placeId, jobId)
	local cache = getCacheScope(sharedCache, serverKey, cfg.target)
	local cacheSaveScheduled = false
	local lastCacheSaveAt = os.clock()
	local CACHE_SAVE_INTERVAL = 20

	local function saveCacheNow()
		lastCacheSaveAt = os.clock()
		local serverCache = sharedCache[serverKey]
		if type(serverCache) == "table" then
			saveServerCache(serverCache, placeId, jobId)
		end
	end

	local function scheduleCacheSave()
		if cacheSaveScheduled then
			return
		end
		cacheSaveScheduled = true
		local waitSeconds = math.max(1, CACHE_SAVE_INTERVAL - (os.clock() - lastCacheSaveAt))
		task.delay(waitSeconds, function()
			cacheSaveScheduled = false
			saveCacheNow()
		end)
	end

	engine.stats.translated = countTableKeys(cache)
	engine.cache = cache

	local function rememberConnection(connection)
		connections[#connections + 1] = connection
	end

	local function reportError(message)
		engine.lastError = redact(message, cfg.apiKey)
		if cfg.debug then
			warn("[AI Translator] " .. engine.lastError)
		end
	end

	local function getTextProp(inst)
		local className = inst.ClassName
		if className == "TextLabel" or className == "TextButton" then
			return "Text"
		end
		if className == "TextBox" then
			return "PlaceholderText"
		end
		return nil
	end

	local function addInstance(inst)
		if not inst:IsA("GuiObject") then
			return
		end
		if getTextProp(inst) == nil then
			return
		end
		if ui.gui and inst:IsDescendantOf(ui.gui) then
			return
		end
		if tracked[inst] then
			return
		end
		tracked[inst] = true
		trackedCount = trackedCount + 1
		engine.wakeScan = true
	end

	local function removeInstance(inst)
		local connection = textSignals[inst]
		if connection then
			pcall(function()
				connection:Disconnect()
			end)
			textSignals[inst] = nil
			textSignalLast[inst] = nil
		end
		if tracked[inst] then
			tracked[inst] = nil
			states[inst] = nil
			trackedCount = trackedCount - 1
		end
	end

	local function watchRoot(root)
		local ok = pcall(function()
			for _, descendant in ipairs(root:GetDescendants()) do
				addInstance(descendant)
			end
			rememberConnection(root.DescendantAdded:Connect(addInstance))
			rememberConnection(root.DescendantRemoving:Connect(removeInstance))
		end)
		if not ok then
			reportError("扫描界面失败：" .. tostring(root))
		end
	end

	-- 选择扫描范围
	local foundRoot = false
	local function watchRootTree(base)
		if type(cfg.onlyGuiNames) ~= "table" or #cfg.onlyGuiNames == 0 then
			watchRoot(base)
			scanRoots[#scanRoots + 1] = base
			foundRoot = true
			return
		end
		for _, name in ipairs(cfg.onlyGuiNames) do
			local ok, node = pcall(function()
				return base:FindFirstChild(name, true)
			end)
			if ok and node and not (ui.gui and (node == ui.gui or node:IsDescendantOf(ui.gui))) then
				watchRoot(node)
				scanRoots[#scanRoots + 1] = node
				foundRoot = true
			end
		end
	end

	watchRootTree(playerGui)

	local useCoreGui = cfg.includeCoreGui == true
	if useCoreGui then
		local okCore, coreGui = pcall(function()
			return game:GetService("CoreGui")
		end)
		if okCore and coreGui then
			watchRootTree(coreGui)
		end
	elseif cfg.includeOtherScripts ~= false then
		local otherRoot = getGethuiRoot()
		if otherRoot then
			watchRootTree(otherRoot)
		end
	end

	if not foundRoot then
		ui.setStatus("没有找到要扫描的界面（onlyGuiNames 可能写错了）。", true)
		return nil
	end

	local function enqueue(key)
		if pendingSet[key] or inflightKeys[key] or cache[key] ~= nil then
			return
		end
		pendingSet[key] = true
		pending[#pending + 1] = key
		engine.wakeWorker = true
	end

	-- 返回：lead, core, tail, normalized, numbers；空文本返回 nil
	local function prepare(cur)
		local lead, core, tail = splitSpace(cur)
		if core == "" then
			return nil
		end
		local normalized, numbers = normalizeNumbers(core)
		return lead, core, tail, normalized, numbers
	end

	local function process(inst, prop, cur)
		local wrote = false
		local lead, core, tail, normalized, numbers = prepare(cur)
		if not lead then
			return
		end

		local state = states[inst]
		if state then
			if state.applied == cur then
				return
			end
		end

		if not state or state.origCore ~= core then
			state = { origCore = core, orig = cur, reverts = 0 }
			states[inst] = state
		end

		local template = cache[normalized]
		if template ~= nil then
			local translated = fillTranslation(template, numbers)
			if translated == cur then
				-- 译文和原文相同（例如模型判断无需翻译），标记为已处理
				state.applied = cur
				state.orig = cur
				state.appliedTrans = translated
				return
			end

			-- 游戏脚本把已经翻译的文字改回了原文：继续写回，不放弃
			-- 频繁被改回时稍微放慢重写速度，避免和游戏脚本死循环
			if state.orig == cur and state.appliedTrans == translated then
				local gap = (state.reverts or 0) >= 4 and 1.0 or 0.35
				if os.clock() - (state.lastApply or 0) < gap then
					return
				end
				state.reverts = (state.reverts or 0) + 1
			else
				state.reverts = 0
			end

			local newText = lead .. translated .. tail
			if newText ~= cur then
				engine.writing = inst
				local ok = pcall(function()
					inst[prop] = newText
				end)
				engine.writing = nil
				if not ok then
					return
				end
				wrote = true
			end

			state.orig = cur
			state.applied = newText
			state.appliedTrans = translated
			state.lastApply = os.clock()
		else
			if shouldTranslate(core, cfg.target) then
				enqueue(normalized)
			end
			state.orig = cur
			state.origCore = core
			state.applied = nil
			state.appliedTrans = nil
		end
		return wrote
	end

	local TEXT_SIGNAL_COOLDOWN = 0.12

	local function isVisibleNow(inst)
		if cfg.onlyVisible == false then
			return true
		end
		if inst.Parent == nil then
			return false
		end
		if inst:IsA("GuiObject") then
			local ok, visible = pcall(function()
				return inst.Visible
			end)
			if ok and visible == false then
				return false
			end
		end
		local parent = inst.Parent
		local depth = 0
		while parent and depth < 24 do
			local className = parent.ClassName
			if className == "PlayerGui" or className == "CoreGui" then
				break
			end
			if parent:IsA("GuiObject") then
				if parent.Visible == false then
					return false
				end
			elseif parent:IsA("ScreenGui") or parent:IsA("SurfaceGui") or parent:IsA("BillboardGui") then
				if parent.Enabled == false then
					return false
				end
			end
			parent = parent.Parent
			depth = depth + 1
		end
		return true
	end

	local function onTextChanged(inst, prop)
		if not engine.running or engine.paused then
			return
		end
		if engine.writing == inst then
			return
		end
		if not isVisibleNow(inst) then
			return
		end
		local now = os.clock()
		local last = textSignalLast[inst]
		if last and now - last < TEXT_SIGNAL_COOLDOWN then
			engine.wakeScan = true
			return
		end
		textSignalLast[inst] = now
		local ok, cur = pcall(function()
			return inst[prop]
		end)
		if ok and type(cur) == "string" and cur ~= "" then
			local okProcess, err = pcall(process, inst, prop, cur)
			if not okProcess then
				reportError("即时翻译失败：" .. tostring(err))
			end
		end
	end

	local function ensureTextSignal(inst, prop)
		if textSignals[inst] then
			return
		end
		local ok, connection = pcall(function()
			return inst:GetPropertyChangedSignal(prop):Connect(function()
				onTextChanged(inst, prop)
			end)
		end)
		if ok and connection then
			textSignals[inst] = connection
		end
	end

	local function isScanContainer(node)
		return node:IsA("GuiObject")
			or node:IsA("LayerCollector")
			or node:IsA("Folder")
	end

	local function scanNode(node, budget, isRoot)
		if not engine.running or engine.paused then
			return
		end
		if node == ui.gui then
			return
		end
		if not isRoot and not isScanContainer(node) then
			return
		end

		if cfg.onlyVisible ~= false then
			if node:IsA("GuiObject") then
				if node.Visible == false then
					return
				end
			elseif node:IsA("ScreenGui") or node:IsA("SurfaceGui") or node:IsA("BillboardGui") then
				if node.Enabled == false then
					return
				end
			end
		end

		local prop = getTextProp(node)
		if prop then
			ensureTextSignal(node, prop)
			local ok, cur = pcall(function()
				return node[prop]
			end)
			if ok and type(cur) == "string" and cur ~= "" then
				if process(node, prop, cur) then
					budget.writes = budget.writes + 1
					if budget.writes >= WRITE_CHUNK then
						budget.writes = 0
						task.wait()
						if not engine.running or engine.paused then
							return
						end
					end
				end
			end
		end

		for _, child in ipairs(node:GetChildren()) do
			scanNode(child, budget, false)
		end
	end

	local function scanOnce()
		local budget = { writes = 0 }
		for _, root in ipairs(scanRoots) do
			if not engine.running or engine.paused then
				break
			end
			scanNode(root, budget, true)
		end
	end

	local function takeBatch()
		local batch = {}
		local rest = {}
		local charCount = 0
		for _, key in ipairs(pending) do
			if cache[key] ~= nil then
				pendingSet[key] = nil
			elseif #batch < cfg.maxBatch and (charCount == 0 or charCount + #key <= cfg.maxChars) then
				batch[#batch + 1] = key
				pendingSet[key] = nil
				inflightKeys[key] = true
				charCount = charCount + #key
			else
				rest[#rest + 1] = key
			end
		end
		pending = rest
		engine.pendingCount = #pending
		return batch
	end

	local function requeueBatch(batch)
		for _, key in ipairs(batch) do
			inflightKeys[key] = nil
			if cache[key] == nil and not pendingSet[key] then
				pendingSet[key] = true
				pending[#pending + 1] = key
			end
		end
	end

	local function refreshStatus()
		if not engine.running then
			return
		end
		engine.trackedCount = trackedCount
		engine.pendingCount = #pending

		local parts = {
			("已监控 %d 个文本 · 已翻译 %d 条"):format(trackedCount, engine.stats.translated),
		}
		if #pending > 0 then
			parts[#parts + 1] = ("待处理 %d"):format(#pending)
		end
		if engine.inFlight then
			parts[#parts + 1] = "请求中"
		end
		if engine.paused then
			parts[#parts + 1] = "已暂停"
		end
		local message = table.concat(parts, " · ")
		if engine.lastError then
			message = message .. "\n错误：" .. engine.lastError:sub(1, 180)
		end
		ui.setStatus(redact(message, cfg.apiKey), engine.lastError ~= nil)
	end

	local function scanLoop()
		while engine.running do
			if not engine.paused then
				local ok, err = pcall(scanOnce)
				if not ok then
					reportError("扫描出错：" .. tostring(err))
				end
				refreshStatus()
			end
			local waited = 0
			while engine.running and waited < cfg.pollInterval do
				if engine.wakeScan and not engine.paused then
					engine.wakeScan = false
					break
				end
				task.wait(0.1)
				waited = waited + 0.1
			end
		end
	end

	local function workerLoop()
		while engine.running do
			task.wait(0.05)
			if not engine.running then
				break
			end
			if engine.paused or engine.activeRequests >= MAX_CONCURRENT_REQUESTS then
				continue
			end
			if #pending == 0 then
				continue
			end
			if os.clock() < engine.nextTryAt then
				continue
			end

			local batch = takeBatch()
			if #batch == 0 then
				continue
			end

			engine.activeRequests = engine.activeRequests + 1
			engine.inFlight = engine.activeRequests > 0
			engine.stats.requests = engine.stats.requests + 1
			refreshStatus()

			local okCall, first, second = pcall(translateBatch, providers, cfg, batch)
			local map = nil
			local err = nil
			if okCall then
				map = first
				err = second
			else
				err = tostring(first)
			end

			engine.activeRequests = math.max(0, engine.activeRequests - 1)
			engine.inFlight = engine.activeRequests > 0

			if engine.running then
				if type(map) == "table" then
					for _, key in ipairs(batch) do
						inflightKeys[key] = nil
						if cache[key] == nil then
							engine.stats.translated = engine.stats.translated + 1
						end
						cache[key] = map[key] or key
					end
					engine.failCount = 0
					engine.nextTryAt = 0
					engine.lastError = nil
					engine.wakeScan = true
					scheduleCacheSave()
				else
					requeueBatch(batch)
					engine.failCount = engine.failCount + 1
					engine.stats.errors = engine.stats.errors + 1
					local waitSeconds = math.min(60, 3 * (2 ^ math.min(engine.failCount - 1, 5)))
					engine.nextTryAt = os.clock() + waitSeconds
					reportError(err or "AI 请求失败")
				end
				refreshStatus()
			end
		end
	end

	local function restoreTexts()
		for inst, state in pairs(states) do
			if inst.Parent ~= nil and state.applied and state.orig then
				local prop = getTextProp(inst)
				if prop then
					local ok, current = pcall(function()
						return inst[prop]
					end)
					if ok and current == state.applied then
						pcall(function()
							inst[prop] = state.orig
						end)
					end
				end
			end
		end
	end

	local function stop(restore)
		if not engine.running then
			return
		end
		engine.running = false
		if restore then
			restoreTexts()
		end
		for _, connection in ipairs(connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		for _, connection in pairs(textSignals) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		textSignals = {}
		textSignalLast = {}
		engine.writing = nil
		connections = {}
		tracked = {}
		states = {}
		trackedCount = 0
		pending = {}
		pendingSet = {}
		inflightKeys = {}
		saveCacheNow()
		ui.setStatus("已停止。", false)
	end

	engine.stop = stop
	engine.refreshStatus = refreshStatus

	function engine.setPaused(paused)
		engine.paused = paused == true
		if not engine.paused then
			engine.wakeScan = true
		end
		refreshStatus()
	end

	function engine.isPaused()
		return engine.paused
	end

	ui.setStatus("正在扫描界面…", false)
	task.spawn(scanLoop)
	for _ = 1, MAX_CONCURRENT_REQUESTS do
		task.spawn(workerLoop)
	end

	-- 暴露只读统计给脚本调用
	engine.getStats = function()
		return engine.stats
	end

	return engine
end

-- ───────────────────────── 界面 ─────────────────────────

local function createUI()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AIUITranslator"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9999
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.Size = UDim2.new(0, 360, 0, 388)
	frame.Position = UDim2.new(0, 18, 0, 72)
	frame.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	frame.Parent = gui

	local frameCorner = Instance.new("UICorner")
	frameCorner.CornerRadius = UDim.new(0, 12)
	frameCorner.Parent = frame

	-- 小屏自动缩放
	local camera = workspace.CurrentCamera
	if camera then
		local viewport = camera.ViewportSize
		if viewport and viewport.X > 0 then
			local scale = math.clamp(viewport.X / 520, 0.75, 1)
			if scale < 0.999 then
				local uiScale = Instance.new("UIScale")
				uiScale.Scale = scale
				uiScale.Parent = frame
			end
		end
	end

	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, 34)
	titleBar.BackgroundColor3 = Color3.fromRGB(34, 39, 50)
	titleBar.BorderSizePixel = 0
	titleBar.Active = true
	titleBar.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -20, 1, 0)
	title.Position = UDim2.new(0, 12, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "AI 界面翻译 v" .. VERSION
	title.TextColor3 = Color3.fromRGB(235, 240, 250)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.Parent = titleBar

	local function makeLabel(text, x, y, width, height, textSize, color)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0, width, 0, height)
		label.Position = UDim2.new(0, x, 0, y)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextColor3 = color or Color3.fromRGB(170, 182, 198)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Font = Enum.Font.Gotham
		label.TextSize = textSize or 13
		label.Parent = frame
		return label
	end

	local function makeBox(y, placeholder, defaultText)
		local holder = Instance.new("Frame")
		holder.Size = UDim2.new(0, 336, 0, 32)
		holder.Position = UDim2.new(0, 12, 0, y)
		holder.BackgroundColor3 = Color3.fromRGB(36, 42, 54)
		holder.BorderSizePixel = 0
		holder.Parent = frame

		local holderCorner = Instance.new("UICorner")
		holderCorner.CornerRadius = UDim.new(0, 6)
		holderCorner.Parent = holder

		local box = Instance.new("TextBox")
		box.Size = UDim2.new(1, -20, 1, 0)
		box.Position = UDim2.new(0, 10, 0, 0)
		box.BackgroundTransparency = 1
		box.Text = defaultText or ""
		box.PlaceholderText = placeholder or ""
		box.PlaceholderColor3 = Color3.fromRGB(115, 126, 143)
		box.TextColor3 = Color3.fromRGB(232, 238, 248)
		box.TextXAlignment = Enum.TextXAlignment.Left
		box.TextWrapped = false
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.Gotham
		box.TextSize = 14
		box.Parent = holder

		return box
	end

	makeLabel("API Key", 12, 44, 200, 16)
	local keyBox = makeBox(62, "sk-...（只保存在内存，不写文件）", "")

	makeLabel("目标语言（可写 English / 日本語 等）", 12, 100, 300, 16)
	local targetBox = makeBox(118, "简体中文", "简体中文")

	makeLabel("接口地址（OpenAI 兼容）", 12, 156, 300, 16)
	local endpointBox = makeBox(174, "https://api.deepseek.com/chat/completions", "https://api.deepseek.com/chat/completions")

	makeLabel("模型", 12, 212, 200, 16)
	local modelBox = makeBox(230, "deepseek-chat", "deepseek-chat")

	local function makeButton(text, x, width, background)
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(0, width, 0, 34)
		button.Position = UDim2.new(0, x, 0, 274)
		button.BackgroundColor3 = background
		button.BorderSizePixel = 0
		button.AutoButtonColor = true
		button.Text = text
		button.TextColor3 = Color3.fromRGB(238, 243, 250)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.Parent = frame

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = button

		return button
	end

	local startButton = makeButton("开始 / 应用", 12, 118, Color3.fromRGB(46, 125, 88))
	local pauseButton = makeButton("暂停", 136, 76, Color3.fromRGB(70, 79, 96))
	local exitButton = makeButton("退出并还原", 218, 130, Color3.fromRGB(120, 55, 62))

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(0, 336, 0, 64)
	statusLabel.Position = UDim2.new(0, 12, 0, 316)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "Key 仅保存在内存；界面文字会发到你填写的接口。"
	statusLabel.TextColor3 = Color3.fromRGB(170, 182, 198)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextYAlignment = Enum.TextYAlignment.Top
	statusLabel.TextWrapped = true
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextSize = 12
	statusLabel.Parent = frame

	local connections = {}
	local dragging = false
	local dragStart = nil
	local startPosition = nil

	table.insert(connections, titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPosition = frame.Position
		end
	end))

	table.insert(connections, titleBar.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end))

	table.insert(connections, frame.Destroying:Connect(function()
		dragging = false
	end))

	local ui = {
		gui = gui,
		frame = frame,
		keyBox = keyBox,
		targetBox = targetBox,
		endpointBox = endpointBox,
		modelBox = modelBox,
		startButton = startButton,
		pauseButton = pauseButton,
		exitButton = exitButton,
		statusLabel = statusLabel,
	}

	function ui.setStatus(message, isError)
		if not gui.Parent then
			return
		end
		message = tostring(message or "")
		if statusLabel.Text ~= message then
			statusLabel.Text = message
		end
		statusLabel.TextColor3 = isError and Color3.fromRGB(255, 135, 135) or Color3.fromRGB(170, 182, 198)
	end

	function ui.destroy()
		for _, connection in ipairs(connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		connections = {}
		if gui and gui.Parent then
			gui:Destroy()
		end
	end

	return ui
end

-- ───────────────────────── 启动流程 ─────────────────────────

local ui = createUI()
local userKey = ""
local currentEngine = nil
local api = nil

local function stopEngine(restore)
	local engine = currentEngine
	currentEngine = nil
	if engine then
		engine.stop(restore == true)
	end
end

local function startFromFields()
	if not ui.gui.Parent then
		return
	end
	local enteredKey = trim(ui.keyBox.Text)
	if enteredKey ~= "" then
		userKey = enteredKey
	end
	if userKey == "" then
		ui.setStatus("请先填写 API Key。", true)
		return
	end

	local endpoint = normalizeEndpoint(ui.endpointBox.Text)
	if not endpoint:match("^https?://") then
		ui.setStatus("接口地址需要以 http:// 或 https:// 开头。", true)
		return
	end
	if ui.endpointBox.Text ~= endpoint then
		ui.endpointBox.Text = endpoint
	end
	local model = trim(ui.modelBox.Text)
	if model == "" then
		ui.setStatus("请填写模型名称（例如 deepseek-chat）。", true)
		return
	end
	local target = trim(ui.targetBox.Text)
	if target == "" then
		target = "简体中文"
	end

	local cfg = {
		apiKey = userKey,
		endpoint = endpoint,
		model = model,
		target = target,
		maxBatch = clampNumber(AUTO and AUTO.maxBatch, 32, 1, 60),
		maxChars = clampNumber(AUTO and AUTO.maxChars, 4000, 400, 12000),
		pollInterval = clampNumber(AUTO and AUTO.pollInterval, 0.3, 0.2, 5),
		includeCoreGui = AUTO and AUTO.includeCoreGui == true or false,
		includeOtherScripts = not (AUTO and AUTO.includeOtherScripts == false),
		onlyVisible = not (AUTO and AUTO.onlyVisible == false),
		onlyGuiNames = (AUTO and type(AUTO.onlyGuiNames) == "table") and AUTO.onlyGuiNames or nil,
		debug = AUTO and AUTO.debug == true or false,
	}

	stopEngine(true)
	local engine = createEngine(cfg, ui)
	if engine then
		currentEngine = engine
		ui.pauseButton.Text = "暂停"
	end
end

local function shutDown(restore)
	stopEngine(restore)
	ui.destroy()
	if env.__AIUITranslator == api then
		env.__AIUITranslator = nil
	end
	userKey = ""
end

ui.startButton.MouseButton1Click:Connect(startFromFields)

ui.pauseButton.MouseButton1Click:Connect(function()
	local engine = currentEngine
	if not engine then
		return
	end
	engine.setPaused(not engine.isPaused())
	ui.pauseButton.Text = engine.isPaused() and "继续" or "暂停"
end)

ui.exitButton.MouseButton1Click:Connect(function()
	shutDown(true)
end)

api = {
	version = VERSION,
	getEngine = function()
		return currentEngine
	end,
	stop = function(restore)
		stopEngine(restore)
	end,
	destroy = function()
		shutDown(true)
	end,
}
env.__AIUITranslator = api

-- 应用脚本传入的自动配置
if AUTO then
	if type(AUTO.target) == "string" and trim(AUTO.target) ~= "" then
		ui.targetBox.Text = trim(AUTO.target)
	end
	if type(AUTO.endpoint) == "string" and trim(AUTO.endpoint) ~= "" then
		ui.endpointBox.Text = trim(AUTO.endpoint)
	end
	if type(AUTO.model) == "string" and trim(AUTO.model) ~= "" then
		ui.modelBox.Text = trim(AUTO.model)
	end
	if type(AUTO.apiKey) == "string" and trim(AUTO.apiKey) ~= "" then
		userKey = trim(AUTO.apiKey)
		ui.keyBox.Text = ""
		ui.keyBox.PlaceholderText = "已设置（留空沿用，输入可更换）"
		if AUTO.autoStart ~= false then
			task.defer(startFromFields)
		end
	end
end

return "AI UITranslator v" .. VERSION .. " 已加载"
