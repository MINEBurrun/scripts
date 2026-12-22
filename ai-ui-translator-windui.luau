-- ai-ui-translator-windui.luau
-- v1.0 · 通用 Roblox 客户端 · 界面 AI 翻译（WindUI 版）
--
-- 界面用 WindUI（NyxMods 同款），引擎与独立版 / VapeV4 UI 版一致：
--   * 扫描 PlayerGui +（默认）gethui() 里其他脚本的面板
--   * 译文按「PlaceId + 服务器 JobId」分开缓存，zstd 压缩
--   * 可见文本挂属性变化监听，缓存命中即时写回
--   * 2 路并发请求、隐藏界面跳过、写回分批
-- 用法：执行后 WindUI 窗口里填 API Key（或执行前设置
-- getgenv().__AIUITranslatorConfig，字段同独立版），点“应用配置并开始”。
-- 接口页可选择目标语言，并“一键保存配置”（含 API Key）到执行器工作目录的
-- ai_ui_translator_config/config.json；下次执行自动载入（zstd 压缩）。
-- 控制对象：getgenv().__AIUITranslatorWindUI
--   :getEngine().stats / :save() / :stop(true) / :destroy()

local VERSION = "1.0"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G

-- 重复执行先关掉旧的 WindUI 翻译窗口/引擎
local previousWind = rawget(env, "__AIUITranslatorWindUI")
if type(previousWind) == "table" and type(previousWind.destroy) == "function" then
	pcall(previousWind.destroy)
end

-- 关掉旧独立版的自带面板
local oldStandalone = rawget(env, "__AIUITranslator")
if type(oldStandalone) == "table" and type(oldStandalone.destroy) == "function" then
	pcall(oldStandalone.destroy)
end

-- 关掉 VapeV4 UI 里的 AI 模块，避免和 WindUI 版同时跑两份引擎
local vapeUI = rawget(env, "VapeV4UI")
if type(vapeUI) == "table" then
	local vapeApi = vapeUI.AITranslator
	if type(vapeApi) == "table" and type(vapeApi.stop) == "function" then
		pcall(vapeApi.stop, true)
	end
	local vapeModule = vapeUI.Modules and vapeUI.Modules["AI 界面翻译"]
	if type(vapeModule) == "table" and vapeModule.Enabled then
		pcall(function()
			vapeModule:SetEnabled(false, true)
		end)
	end
end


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

local ICON_FONT_KEYWORDS = {
	"buildericons",
	"iconfont",
	"materialicons",
	"materialsymbols",
	"material symbols",
	"fontawesome",
	"font awesome",
	"lucide",
	"feather",
	"ionicons",
	"bootstrapicons",
	"remixicon",
	"tablericons",
	"heroicons",
	"phosphor",
	"evaicons",
	"octicons",
	"glyphicons",
	"symbols",
	"icons",
}

local function getFontFamilyText(inst)
	local ok, family = pcall(function()
		local face = inst.FontFace
		if face and type(face.Family) == "string" and face.Family ~= "" then
			return face.Family
		end
		return tostring(inst.Font)
	end)
	if ok and family then
		return tostring(family)
	end
	return ""
end

-- 图标字体（BuilderIcons 等）里的 Text 是 ligature 名，如 tilt / chevron-large-left。
-- 不能当普通文字翻译，否则图标会变成“倾斜”之类的文字。
local function isIconLabel(inst, text)
	local family = getFontFamilyText(inst):lower()
	for _, keyword in ipairs(ICON_FONT_KEYWORDS) do
		if family:find(keyword, 1, true) then
			return true
		end
	end
	local trimmed = tostring(text or ""):match("^%s*(.-)%s*$") or ""
	local name = inst.Name:lower()
	local parentName = ""
	if inst.Parent then
		parentName = tostring(inst.Parent.Name):lower()
	end
	if (name:find("icon", 1, true) or parentName:find("icon", 1, true))
		and trimmed:match("^[%a][%w_%-%.]*$") then
		return true
	end
	return false
end

local function isProbablyTargetLanguage(core, target)
	local lower = target:lower()
	local kana = hasKana(core)
	local cjk = hasCJK(core)

	if lower:find("chinese", 1, true) or target:find("中文", 1, true) or target:find("汉语", 1, true) or target:find("漢語", 1, true) or lower:find("zh", 1, true) then
		-- 已经含中文的文本通常已是目标语言，即使夹着英文品牌名/鱼名也不再重翻
		if cjk and not kana then
			return true
		end
	elseif lower:find("japanese", 1, true) or target:find("日本語", 1, true) or target:find("日语", 1, true) or target:find("日文", 1, true) then
		if kana then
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

local function colorIndexToLetters(index)
	local letters = ""
	while index > 0 do
		local remainder = (index - 1) % 26
		letters = string.char(65 + remainder) .. letters
		index = math.floor((index - 1) / 26)
	end
	return letters
end

local function colorLettersToIndex(letters)
	local index = 0
	for i = 1, #letters do
		index = index * 26 + (string.byte(letters, i) - 64)
	end
	return index
end

-- 颜色代码也做成占位符（{cA} {cB}…），同一物品的不同颜色/稀有度能共享缓存
local function normalizeDynamic(text)
	local colors = {}
	local colorCount = 0
	local out = text:gsub("#[%da-fA-F]+", function(match)
		colorCount = colorCount + 1
		colors[colorCount] = match
		return "{c" .. colorIndexToLetters(colorCount) .. "}"
	end)
	local breaks = {}
	local breakCount = 0
	out = out:gsub("<br%s*/?>", function(match)
		breakCount = breakCount + 1
		breaks[breakCount] = match
		return "{b" .. colorIndexToLetters(breakCount) .. "}"
	end)
	local nums = {}
	local numCount = 0
	out = out:gsub("%d[%d%.,]*", function(match)
		numCount = numCount + 1
		nums[numCount] = match
		return "{n" .. numCount .. "}"
	end)
	return out, nums, colors, breaks
end

local function fillTranslation(template, nums, colors, breaks)
	local out = template
	if colors and #colors > 0 then
		out = out:gsub("{c([A-Z]+)}", function(letters)
			local index = colorLettersToIndex(letters)
			return colors[index] or ""
		end)
	end
	if breaks and #breaks > 0 then
		out = out:gsub("{b([A-Z]+)}", function(letters)
			local index = colorLettersToIndex(letters)
			return breaks[index] or ""
		end)
	end
	return (out:gsub("{n(%d+)}", function(index)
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
	for letters in key:gmatch("{c([A-Z]+)}") do
		if not translation:find("{c" .. letters .. "}", 1, true) then
			return false
		end
	end
	for letters in key:gmatch("{b([A-Z]+)}") do
		if not translation:find("{b" .. letters .. "}", 1, true) then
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
		"You translate Roblox UI text into " .. cfg.target .. ".",
		"Input is a JSON array of strings. Return ONLY a JSON array of their translations, same order and same length. No keys, no explanations.",
		"Keep placeholders like {n1}, {n2}, {cA}, {cB}, {bA} exactly as written, even if word order changes.",
		"Keep Roblox rich text tags, line breaks, URLs, numbers, user names, usernames and icon ligature names unchanged.",
		"If a string is already in " .. cfg.target .. " or is a player name/symbol, return it unchanged. Keep UI text short and natural.",
	}, "\n")

	local body = HttpService:JSONEncode({
		model = cfg.model,
		messages = {
			{ role = "system", content = systemPrompt },
			{ role = "user", content = "Strings as a JSON array:\n" .. arrayJson },
		},
		temperature = 0,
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

	-- 去掉可能的 ```json 围栏；模型按要求应返回数组，也兼容对象映射
	content = content:gsub("^%s*```%w*%s*", ""):gsub("%s*```%s*$", "")

	local parsed = nil
	local okDirect, direct = pcall(HttpService.JSONDecode, HttpService, content)
	if okDirect and type(direct) == "table" then
		parsed = direct
	else
		local firstObj = content:find("{", 1, true)
		local firstArr = content:find("[", 1, true)
		local startPos
		local closeChar
		if firstArr and (not firstObj or firstArr < firstObj) then
			startPos = firstArr
			closeChar = "]"
		elseif firstObj then
			startPos = firstObj
			closeChar = "}"
		end
		if startPos then
			local lastPos = nil
			local searchPos = startPos
			while true do
				local found = content:find(closeChar, searchPos, true)
				if not found then
					break
				end
				lastPos = found
				searchPos = found + 1
			end
			if lastPos then
				local okSlice, decoded = pcall(HttpService.JSONDecode, HttpService, content:sub(startPos, lastPos))
				if okSlice and type(decoded) == "table" then
					parsed = decoded
				end
			end
		end
	end
	if type(parsed) ~= "table" then
		return nil, "AI 返回的 JSON 无法解析"
	end

	local array = nil
	local map = nil
	if #parsed == #keys then
		array = parsed
	elseif type(parsed.translations) == "table" then
		if #parsed.translations == #keys then
			array = parsed.translations
		else
			map = parsed.translations
		end
	else
		map = parsed
	end

	local result = {}
	for i, key in ipairs(keys) do
		local value
		if array then
			value = array[i]
		elseif map then
			value = map[key]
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
			hotRequests = 0,
			bulkRequests = 0,
		},
		lastError = nil,
		failCount = 0,
		nextTryAt = 0,
		inFlight = false,
		activeRequests = 0,
		activeBulk = 0,
		activeHot = 0,
		wakeScan = false,
		wakeWorker = false,
		writing = nil,
		trackedCount = 0,
		pendingCount = 0,
	}

	local pending = {}
	local pendingSet = {}
	local hotPending = {}
	local hotSet = {}
	local hotTargets = {}
	local inflightKeys = {}
	local textSignals = {}
	local layerSignals = {}
	local textSignalLast = {}
	local tracked = {}
	local trackedList = {}
	local prefetchCursor = 0
	local states = {}
	local connections = {}
	local trackedCount = 0
	local scanRoots = {}
	local WRITE_CHUNK = 40
	local MAX_CONCURRENT_REQUESTS = 3
	local MAX_BULK_REQUESTS = 2
	local HOT_BATCH_MAX = 4
	local HOT_MAX_CHARS = 1500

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
		trackedList[#trackedList + 1] = inst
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
	local scanRootSet = {}
	local function addScanRoot(node)
		if not node or scanRootSet[node] then
			return
		end
		scanRootSet[node] = true
		scanRoots[#scanRoots + 1] = node
		foundRoot = true
	end

	local function watchRootTree(base)
		if type(cfg.onlyGuiNames) ~= "table" or #cfg.onlyGuiNames == 0 then
			watchRoot(base)
			addScanRoot(base)
			return
		end
		for _, name in ipairs(cfg.onlyGuiNames) do
			local ok, node = pcall(function()
				return base:FindFirstChild(name, true)
			end)
			if ok and node and not (ui.gui and (node == ui.gui or node:IsDescendantOf(ui.gui))) then
				watchRoot(node)
				addScanRoot(node)
			end
		end
	end

	watchRootTree(playerGui)

	local coreGui = nil
	if cfg.includeCoreGui == true then
		local okCore, foundCore = pcall(function()
			return game:GetService("CoreGui")
		end)
		if okCore and foundCore then
			coreGui = foundCore
			watchRootTree(coreGui)
		end
	end
	if cfg.includeOtherScripts ~= false then
		local otherRoot = getGethuiRoot()
		if otherRoot and not (coreGui and (otherRoot == coreGui or otherRoot:IsDescendantOf(coreGui))) then
			watchRootTree(otherRoot)
		end
	end

	if cfg.includeWorldGui ~= false and (type(cfg.onlyGuiNames) ~= "table" or #cfg.onlyGuiNames == 0) then
		local world = game:GetService("Workspace")
		local function watchWorldLayer(layer)
			if not (layer:IsA("BillboardGui") or layer:IsA("SurfaceGui")) then
				return
			end
			if ui.gui and (layer == ui.gui or layer:IsDescendantOf(ui.gui)) then
				return
			end
			if scanRootSet[layer] then
				return
			end
			watchRoot(layer)
			addScanRoot(layer)
		end
		for _, descendant in ipairs(world:GetDescendants()) do
			if descendant:IsA("BillboardGui") or descendant:IsA("SurfaceGui") then
				watchWorldLayer(descendant)
			end
		end
		rememberConnection(world.DescendantAdded:Connect(function(inst)
			if inst:IsA("BillboardGui") or inst:IsA("SurfaceGui") then
				watchWorldLayer(inst)
			end
		end))
	end

	if not foundRoot then
		ui.setStatus("没有找到要扫描的界面（onlyGuiNames 可能写错了）。", true)
		return nil
	end

	local function rememberHotTarget(key, inst, prop)
		local targets = hotTargets[key]
		if not targets then
			targets = {}
			hotTargets[key] = targets
		end
		targets[inst] = prop
	end

	local function enqueue(key, hot, inst, prop)
		if hot and inst then
			rememberHotTarget(key, inst, prop)
		end
		if pendingSet[key] or cache[key] ~= nil or inflightKeys[key] then
			if pendingSet[key] and hot and not hotSet[key] and not inflightKeys[key] then
				for i = 1, #pending do
					if pending[i] == key then
						table.remove(pending, i)
						break
					end
				end
				hotSet[key] = true
				hotPending[#hotPending + 1] = key
				engine.wakeWorker = true
			end
			return
		end
		pendingSet[key] = true
		if hot then
			hotSet[key] = true
			hotPending[#hotPending + 1] = key
		else
			pending[#pending + 1] = key
		end
		engine.wakeWorker = true
	end

	-- 返回：lead, core, tail, 旧归一化(含颜色), 旧数字, 新归一化, 新数字, 新颜色
	local function prepare(cur)
		local lead, core, tail = splitSpace(cur)
		if core == "" then
			return nil
		end
		local oldNorm, oldNums = normalizeNumbers(core)
		local newNorm, newNums, newColors, newBreaks = normalizeDynamic(core)
		return lead, core, tail, oldNorm, oldNums, newNorm, newNums, newColors, newBreaks
	end

	local function process(inst, prop, cur, hot)
		local wrote = false
		local lead, core, tail, oldNorm, oldNums, newNorm, newNums, newColors, newBreaks = prepare(cur)
		if not lead then
			return
		end
		if isIconLabel(inst, core) then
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

		local translated = nil
		local template = cache[newNorm]
		if template ~= nil then
			translated = fillTranslation(template, newNums, newColors, newBreaks)
		else
			local oldTemplate = cache[oldNorm]
			if oldTemplate ~= nil then
				translated = fillTranslation(oldTemplate, oldNums)
			end
		end

		if translated ~= nil then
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
				enqueue(newNorm, hot, inst, prop)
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
			local okProcess, err = pcall(process, inst, prop, cur, true)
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

	local function applyHotTargets(keys)
		for _, key in ipairs(keys) do
			local targets = hotTargets[key]
			hotTargets[key] = nil
			if targets then
				for inst, prop in pairs(targets) do
					if engine.running and inst.Parent ~= nil and isVisibleNow(inst) then
						local ok, cur = pcall(function()
							return inst[prop]
						end)
						if ok and type(cur) == "string" and cur ~= "" then
							pcall(process, inst, prop, cur, true)
						end
					end
				end
			end
		end
	end

	local function isScanContainer(node)
		return node:IsA("GuiObject")
			or node:IsA("LayerCollector")
			or node:IsA("Folder")
			or node:IsA("Model")
			or node:IsA("WorldModel")
			or node:IsA("BasePart")
			or node:IsA("Attachment")
	end

	local function ensureLayerSignal(node)
		if layerSignals[node] then
			return
		end
		local ok, connection = pcall(function()
			return node:GetPropertyChangedSignal("Enabled"):Connect(function()
				if engine.running then
					engine.wakeScan = true
				end
			end)
		end)
		if ok and connection then
			layerSignals[node] = connection
		end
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

		if node:IsA("ScreenGui") or node:IsA("SurfaceGui") or node:IsA("BillboardGui") then
			ensureLayerSignal(node)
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
					if budget.writes >= WRITE_CHUNK or os.clock() - budget.started >= 0.004 then
						budget.writes = 0
						budget.started = os.clock()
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
		local budget = { writes = 0, started = os.clock() }
		for _, root in ipairs(scanRoots) do
			if not engine.running or engine.paused then
				break
			end
			scanNode(root, budget, true)
		end
	end

	local PREFETCH_QUEUE_LIMIT = 8
	local PREFETCH_CHECK_LIMIT = 600

	local function prefetchOnce()
		if not engine.running or engine.paused or cfg.prefetchHidden ~= true then
			return
		end
		if #pending > 0 or #hotPending > 0 or engine.activeRequests > 0 then
			return
		end
		local checked = 0
		local queued = 0
		while checked < PREFETCH_CHECK_LIMIT and queued < PREFETCH_QUEUE_LIMIT do
			if #trackedList == 0 then
				break
			end
			prefetchCursor = prefetchCursor + 1
			if prefetchCursor > #trackedList then
				prefetchCursor = 1
			end
			checked = checked + 1
			local inst = trackedList[prefetchCursor]
			if tracked[inst] and inst.Parent ~= nil and not (ui.gui and inst:IsDescendantOf(ui.gui)) then
				local prop = getTextProp(inst)
				if prop then
					local ok, cur = pcall(function()
						return inst[prop]
					end)
					if ok and type(cur) == "string" and cur ~= "" then
						local lead, core, tail, oldNorm, oldNums, newNorm, newNums, newColors, newBreaks = prepare(cur)
						if lead and not isIconLabel(inst, core)
							and cache[newNorm] == nil and cache[oldNorm] == nil
							and shouldTranslate(core, cfg.target)
							and not pendingSet[newNorm] and not inflightKeys[newNorm]
							and not isVisibleNow(inst) then
							enqueue(newNorm, false)
							queued = queued + 1
						end
					end
				end
			end
		end
	end

	local function prefetchLoop()
		while engine.running do
			task.wait(2)
			if engine.running and not engine.paused and cfg.prefetchHidden then
				local ok, err = pcall(prefetchOnce)
				if not ok then
					reportError("预翻译失败：" .. tostring(err))
				end
			end
		end
	end

	local function claimQueue(queue, maxCount, maxChars)
		local batch = {}
		local rest = {}
		local charCount = 0
		for _, key in ipairs(queue) do
			if cache[key] ~= nil then
				pendingSet[key] = nil
				hotSet[key] = nil
			elseif #batch < maxCount and (charCount == 0 or charCount + #key <= maxChars) then
				batch[#batch + 1] = key
				pendingSet[key] = nil
				inflightKeys[key] = true
				charCount = charCount + #key
			else
				rest[#rest + 1] = key
			end
		end
		return batch, rest
	end

	local function requeueBatch(batch, isHot)
		for _, key in ipairs(batch) do
			inflightKeys[key] = nil
			if cache[key] == nil and not pendingSet[key] then
				pendingSet[key] = true
				if isHot then
					hotSet[key] = true
					hotPending[#hotPending + 1] = key
				else
					pending[#pending + 1] = key
				end
			end
		end
	end

	local function refreshStatus()
		if not engine.running then
			return
		end
		engine.trackedCount = trackedCount
		engine.pendingCount = #pending + #hotPending

		local parts = {
			("已监控 %d 个文本 · 已翻译 %d 条"):format(trackedCount, engine.stats.translated),
		}
		if #hotPending > 0 then
			parts[#parts + 1] = ("热队列 %d"):format(#hotPending)
		end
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
			if engine.paused or os.clock() < engine.nextTryAt then
				continue
			end
			if engine.activeRequests >= MAX_CONCURRENT_REQUESTS then
				continue
			end

			local batch = {}
			local isHot = false
			if #hotPending > 0 then
				batch, hotPending = claimQueue(hotPending, HOT_BATCH_MAX, HOT_MAX_CHARS)
				isHot = true
			elseif #pending > 0 and engine.activeBulk < MAX_BULK_REQUESTS then
				batch, pending = claimQueue(pending, cfg.maxBatch, cfg.maxChars)
			end
			if #batch == 0 then
				continue
			end

			if isHot then
				engine.activeHot = engine.activeHot + 1
				engine.stats.hotRequests = engine.stats.hotRequests + 1
			else
				engine.activeBulk = engine.activeBulk + 1
				engine.stats.bulkRequests = engine.stats.bulkRequests + 1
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
			if isHot then
				engine.activeHot = math.max(0, engine.activeHot - 1)
			else
				engine.activeBulk = math.max(0, engine.activeBulk - 1)
			end
			engine.inFlight = engine.activeRequests > 0

			if engine.running then
				if type(map) == "table" then
					for _, key in ipairs(batch) do
						inflightKeys[key] = nil
						hotSet[key] = nil
						if cache[key] == nil then
							engine.stats.translated = engine.stats.translated + 1
						end
						cache[key] = map[key] or key
					end
					engine.failCount = 0
					engine.nextTryAt = 0
					engine.lastError = nil
					applyHotTargets(batch)
					engine.wakeScan = true
					scheduleCacheSave()
				else
					requeueBatch(batch, isHot)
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
		for _, connection in pairs(layerSignals) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		layerSignals = {}
		textSignalLast = {}
		engine.writing = nil
		connections = {}
		tracked = {}
		trackedList = {}
		prefetchCursor = 0
		states = {}
		trackedCount = 0
		pending = {}
		pendingSet = {}
		hotPending = {}
		hotSet = {}
		hotTargets = {}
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
	if cfg.prefetchHidden then
		task.spawn(prefetchLoop)
	end

	-- 暴露只读统计给脚本调用
	engine.getStats = function()
		return engine.stats
	end

	return engine
end

-- ───────────────────────── WindUI 界面 ─────────────────────────

local AUTO = (type(rawget(env, "__AIUITranslatorConfig")) == "table" and rawget(env, "__AIUITranslatorConfig")) or nil

local function autoString(key, default)
	if AUTO and type(AUTO[key]) == "string" and trim(AUTO[key]) ~= "" then
		return trim(AUTO[key])
	end
	return default
end

local function autoNumber(key, default, minValue, maxValue)
	if AUTO and tonumber(AUTO[key]) then
		local value = tonumber(AUTO[key])
		if value < minValue then
			value = minValue
		end
		if value > maxValue then
			value = maxValue
		end
		return value
	end
	return default
end

local function autoBool(key, default)
	if AUTO and type(AUTO[key]) == "boolean" then
		return AUTO[key]
	end
	return default
end

local Colors = {
	Accent = Color3.fromHex("#3EA6FF"),
	Green = Color3.fromHex("#10C550"),
	Red = Color3.fromHex("#EF4F1D"),
	Yellow = Color3.fromHex("#ECA201"),
}

-- WindUI 的 Window:Destroy() 不会清空内部的 Window 字段，复用同一个库
-- 会报 "You cannot create more than one window"；所以每次重新执行都加载一份新库。
local cachedWind = rawget(env, "VW_WindUI")
if type(cachedWind) == "table" and cachedWind.Window and cachedWind.Window.Destroyed then
	rawset(env, "VW_WindUI", nil)
end

local windOk, windLib = pcall(function()
	if typeof(isfile) == "function" and isfile("WindUI_dist.lua") then
		return loadstring(readfile("WindUI_dist.lua"))()
	end
	return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
end)
if not windOk or type(windLib) ~= "table" then
	warn("[AI 翻译] WindUI 加载失败：" .. tostring(windLib))
	return "WindUI load failed"
end
local WindUI = windLib

local Window = WindUI:CreateWindow({
	Title = "AI 界面翻译",
	Icon = "bird",
	Folder = "AITranslator",
	Size = UDim2.fromOffset(560, 440),
	Theme = "Dark",
	Transparent = true,
	SideBarWidth = 110,
	HideSearchBar = true,
	OpenButton = {
		Title = "AI翻译",
		Enabled = true,
		Draggable = true,
		Scale = 0.6,
		CornerRadius = UDim.new(1, 0),
	},
})
if not Window then
	warn("[AI 翻译] WindUI 窗口创建失败（可能已有其他 WindUI 窗口）。")
	return "WindUI window failed"
end

Window:Tag({
	Title = "AI",
	Icon = "check",
	Color = Color3.fromHex("#1c1c1c"),
	Border = true,
})

local CONFIG_FOLDER = "ai_ui_translator_config"
local CONFIG_FILE = CONFIG_FOLDER .. "/config.json"

local function loadSavedConfig()
	local content = readExecutorFile(CONFIG_FILE)
	if not content or #content == 0 then
		return nil
	end
	local data = decodeCacheContent(content)
	if type(data) == "table" then
		return data
	end
	return nil
end

local cfg = {
	apiKey = "",
	target = "简体中文",
	customTarget = "",
	endpoint = "https://api.deepseek.com/chat/completions",
	model = "deepseek-chat",
	onlyGuiNamesText = "",
	includeCoreGui = true,
	includeOtherScripts = true,
	includeWorldGui = true,
	onlyVisible = true,
	pollInterval = 0.3,
	maxBatch = 32,
	maxChars = 4000,
	debug = false,
	prefetchHidden = false,
	autoStart = true,
}

local savedConfig = loadSavedConfig()
if savedConfig then
	if type(savedConfig.apiKey) == "string" then
		cfg.apiKey = savedConfig.apiKey
	end
	if type(savedConfig.target) == "string" and trim(savedConfig.target) ~= "" then
		cfg.target = trim(savedConfig.target)
	end
	if type(savedConfig.customTarget) == "string" then
		cfg.customTarget = savedConfig.customTarget
	end
	if type(savedConfig.endpoint) == "string" and trim(savedConfig.endpoint) ~= "" then
		cfg.endpoint = trim(savedConfig.endpoint)
	end
	if type(savedConfig.model) == "string" and trim(savedConfig.model) ~= "" then
		cfg.model = trim(savedConfig.model)
	end
	if type(savedConfig.onlyGuiNamesText) == "string" then
		cfg.onlyGuiNamesText = savedConfig.onlyGuiNamesText
	end
	if type(savedConfig.includeCoreGui) == "boolean" then
		cfg.includeCoreGui = savedConfig.includeCoreGui
	end
	if type(savedConfig.includeOtherScripts) == "boolean" then
		cfg.includeOtherScripts = savedConfig.includeOtherScripts
	end
	if type(savedConfig.includeWorldGui) == "boolean" then
		cfg.includeWorldGui = savedConfig.includeWorldGui
	end
	if type(savedConfig.onlyVisible) == "boolean" then
		cfg.onlyVisible = savedConfig.onlyVisible
	end
	if savedConfig.pollInterval ~= nil then
		cfg.pollInterval = clampNumber(savedConfig.pollInterval, 0.3, 0.2, 5)
	end
	if savedConfig.maxBatch ~= nil then
		cfg.maxBatch = clampNumber(savedConfig.maxBatch, 32, 1, 60)
	end
	if savedConfig.maxChars ~= nil then
		cfg.maxChars = clampNumber(savedConfig.maxChars, 4000, 400, 12000)
	end
	if type(savedConfig.debug) == "boolean" then
		cfg.debug = savedConfig.debug
	end
	if type(savedConfig.prefetchHidden) == "boolean" then
		cfg.prefetchHidden = savedConfig.prefetchHidden
	end
	if type(savedConfig.autoStart) == "boolean" then
		cfg.autoStart = savedConfig.autoStart
	end
end

-- 执行前传入的 __AIUITranslatorConfig 优先级高于已保存配置
cfg.apiKey = autoString("apiKey", cfg.apiKey)
cfg.target = autoString("target", cfg.target)
cfg.customTarget = autoString("customTarget", cfg.customTarget)
cfg.endpoint = autoString("endpoint", cfg.endpoint)
cfg.model = autoString("model", cfg.model)
cfg.onlyGuiNamesText = autoString("onlyGuiNamesText", cfg.onlyGuiNamesText)
cfg.includeCoreGui = autoBool("includeCoreGui", cfg.includeCoreGui)
cfg.includeOtherScripts = autoBool("includeOtherScripts", cfg.includeOtherScripts)
cfg.includeWorldGui = autoBool("includeWorldGui", cfg.includeWorldGui)
cfg.onlyVisible = autoBool("onlyVisible", cfg.onlyVisible)
cfg.pollInterval = autoNumber("pollInterval", cfg.pollInterval, 0.2, 5)
cfg.maxBatch = autoNumber("maxBatch", cfg.maxBatch, 1, 60)
cfg.maxChars = autoNumber("maxChars", cfg.maxChars, 400, 12000)
cfg.debug = autoBool("debug", cfg.debug)
cfg.prefetchHidden = autoBool("prefetchHidden", cfg.prefetchHidden)
cfg.autoStart = autoBool("autoStart", cfg.autoStart)
if AUTO and type(AUTO.onlyGuiNames) == "table" then
	local parts = {}
	for _, name in ipairs(AUTO.onlyGuiNames) do
		local value = trim(name)
		if value ~= "" then
			parts[#parts + 1] = value
		end
	end
	cfg.onlyGuiNamesText = table.concat(parts, ",")
end

local apiKeyInput = nil
local targetDropdown = nil
local customTargetInput = nil
local endpointInput = nil
local modelInput = nil
local scopeInput = nil
local autoStartToggle = nil
local prefetchToggle = nil
local worldGuiToggle = nil
local otherScriptsToggle = nil
local coreGuiToggle = nil

local currentEngine = nil
local enabledToggle = nil
local statusControl = nil
local applyingToggle = false
local lastStatusText = ""
local lastErrorNotifyAt = 0
local shutdown

local function notify(title, content, icon, duration)
	pcall(function()
		WindUI:Notify({
			Title = title or "AI 翻译",
			Content = tostring(content or ""),
			Icon = icon or "info",
			Duration = duration or 3,
		})
	end)
end

local function setStatus(message, isError)
	message = tostring(message or ""):gsub("[\r\n]+", " | ")
	if #message > 240 then
		message = message:sub(1, 237) .. "..."
	end
	if message ~= lastStatusText then
		lastStatusText = message
		if statusControl then
			pcall(function()
				statusControl:Set(message)
			end)
		end
	end
	if isError then
		local now = os.clock()
		if now - lastErrorNotifyAt > 6 then
			lastErrorNotifyAt = now
			notify("AI 翻译", message:sub(1, 160), "alert-circle", 4)
		end
	end
end

local function stopEngine(restore)
	local engine = currentEngine
	currentEngine = nil
	if engine then
		engine.stop(restore == true)
	end
end

local function readControlBool(control, fallback)
	if control and control.Value ~= nil then
		return control.Value == true
	end
	return fallback
end

local function readControlString(control, fallback)
	if control and control.Value ~= nil then
		return tostring(control.Value)
	end
	return fallback
end

local function syncConfigFromControls()
	cfg.apiKey = readControlString(apiKeyInput, cfg.apiKey)
	cfg.target = readControlString(targetDropdown, cfg.target)
	cfg.customTarget = readControlString(customTargetInput, cfg.customTarget)
	cfg.endpoint = readControlString(endpointInput, cfg.endpoint)
	cfg.model = readControlString(modelInput, cfg.model)
	cfg.onlyGuiNamesText = readControlString(scopeInput, cfg.onlyGuiNamesText)
	cfg.autoStart = readControlBool(autoStartToggle, cfg.autoStart)
	cfg.prefetchHidden = readControlBool(prefetchToggle, cfg.prefetchHidden)
	cfg.includeOtherScripts = readControlBool(otherScriptsToggle, cfg.includeOtherScripts)
	cfg.includeCoreGui = readControlBool(coreGuiToggle, cfg.includeCoreGui)
	cfg.includeWorldGui = readControlBool(worldGuiToggle, cfg.includeWorldGui)
end

local function effectiveTarget()
	local custom = trim(cfg.customTarget)
	if custom ~= "" then
		return custom
	end
	local chosen = trim(cfg.target)
	if chosen == "" then
		chosen = "简体中文"
	end
	return chosen
end

local function saveConfig()
	syncConfigFromControls()
	ensureFolder(CONFIG_FOLDER)
	local data = {
		apiKey = trim(cfg.apiKey),
		target = trim(cfg.target),
		customTarget = trim(cfg.customTarget),
		endpoint = trim(cfg.endpoint),
		model = trim(cfg.model),
		onlyGuiNamesText = cfg.onlyGuiNamesText,
		includeCoreGui = cfg.includeCoreGui == true,
		includeOtherScripts = cfg.includeOtherScripts ~= false,
		includeWorldGui = cfg.includeWorldGui ~= false,
		onlyVisible = cfg.onlyVisible ~= false,
		pollInterval = cfg.pollInterval,
		maxBatch = cfg.maxBatch,
		maxChars = cfg.maxChars,
		debug = cfg.debug == true,
		prefetchHidden = cfg.prefetchHidden == true,
		autoStart = cfg.autoStart ~= false,
	}
	local encoded = encodeServerSnapshot(data)
	if type(encoded) ~= "string" then
		setStatus("配置编码失败", true)
		notify("保存失败", "配置编码失败", "alert-circle", 3)
		return false
	end
	if not writeExecutorFile(CONFIG_FILE, encoded) then
		setStatus("配置写入失败", true)
		notify("保存失败", "无法写入 " .. CONFIG_FILE, "alert-circle", 4)
		return false
	end
	notify("配置已保存", "API Key、翻译语言等已写入 " .. CONFIG_FILE, "check", 3)
	return true
end

local function readOnlyGuiNames()
	local raw = trim(cfg.onlyGuiNamesText)
	if raw == "" then
		return nil
	end
	local names = {}
	for part in raw:gmatch("[^,，]+") do
		part = trim(part)
		if part ~= "" then
			names[#names + 1] = part
		end
	end
	if #names == 0 then
		return nil
	end
	return names
end

local function buildConfig()
	syncConfigFromControls()
	local target = effectiveTarget()
	local model = trim(cfg.model)
	if model == "" then
		model = "deepseek-chat"
	end
	return {
		apiKey = trim(cfg.apiKey),
		target = target,
		endpoint = normalizeEndpoint(cfg.endpoint),
		model = model,
		maxBatch = cfg.maxBatch,
		maxChars = cfg.maxChars,
		pollInterval = cfg.pollInterval,
		includeCoreGui = cfg.includeCoreGui == true,
		includeOtherScripts = cfg.includeOtherScripts ~= false,
		includeWorldGui = cfg.includeWorldGui ~= false,
		onlyVisible = cfg.onlyVisible ~= false,
		onlyGuiNames = readOnlyGuiNames(),
		debug = cfg.debug == true,
		prefetchHidden = cfg.prefetchHidden == true,
	}
end

local function startEngine(showSuccess)
	local config = buildConfig()
	if config.apiKey == "" then
		setStatus("请先填写 API Key", true)
		notify("AI 翻译", "请先填写 API Key", "alert-circle", 3)
		return false
	end
	if not config.endpoint or not config.endpoint:match("^https?://") then
		setStatus("接口地址需要以 http:// 或 https:// 开头", true)
		notify("AI 翻译", "接口地址格式错误", "alert-circle", 3)
		return false
	end

	stopEngine(true)
	local engine = createEngine(config, {
		gui = WindUI.ScreenGui,
		setStatus = setStatus,
	})
	if not engine then
		return false
	end
	currentEngine = engine
	if showSuccess then
		notify("AI 翻译", "已启用，目标语言：" .. config.target, "check", 2.5)
	end
	return true
end

local function applyAndStart()
	local ok = startEngine(true)
	applyingToggle = true
	if enabledToggle then
		pcall(function()
			enabledToggle:Set(ok)
		end)
	end
	applyingToggle = false
	return ok
end

local function stopFromUI()
	stopEngine(true)
	applyingToggle = true
	if enabledToggle then
		pcall(function()
			enabledToggle:Set(false)
		end)
	end
	applyingToggle = false
	setStatus("未启动")
end

local TranslateTab = Window:Tab({
	Title = "翻译",
	Icon = "square",
	IconColor = Colors.Accent,
	Border = true,
})
TranslateTab:Section({ Title = "运行" })

enabledToggle = TranslateTab:Toggle({
	Title = "启用 AI 翻译",
	Desc = "关闭会停止并还原本脚本改过的文字",
	Value = false,
	Icon = "solar:check-square-bold",
	IconColor = Colors.Green,
	Callback = function(v)
		if applyingToggle then
			return
		end
		if v then
			if not startEngine(false) then
				applyingToggle = true
				pcall(function()
					enabledToggle:Set(false)
				end)
				applyingToggle = false
			end
		else
			stopEngine(true)
			setStatus("未启动")
		end
	end,
})

otherScriptsToggle = TranslateTab:Toggle({
	Title = "翻译其他脚本界面",
	Desc = "扫描 gethui() 里其他脚本的面板（VapeV4 UI 现在由本脚本替代）",
	Value = cfg.includeOtherScripts,
	Callback = function(v)
		cfg.includeOtherScripts = v == true
	end,
})

coreGuiToggle = TranslateTab:Toggle({
	Title = "翻译 CoreGui",
	Desc = "连 Roblox 系统界面/聊天一起翻；默认开，同时保留其他脚本界面扫描",
	Value = cfg.includeCoreGui,
	Callback = function(v)
		cfg.includeCoreGui = v == true
	end,
})

worldGuiToggle = TranslateTab:Toggle({
	Title = "翻译场景文字",
	Desc = "扫描 Workspace 里的 SurfaceGui / BillboardGui（招牌、NPC 名字、提示）",
	Value = cfg.includeWorldGui,
	Callback = function(v)
		cfg.includeWorldGui = v == true
	end,
})

scopeInput = TranslateTab:Input({
	Title = "仅扫描界面",
	Placeholder = "留空=全部；如 MainGui,HUD",
	Value = cfg.onlyGuiNamesText,
	Type = "Text",
	Callback = function(v)
		cfg.onlyGuiNamesText = tostring(v or "")
	end,
})

autoStartToggle = TranslateTab:Toggle({
	Title = "载入配置后自动开始翻译",
	Desc = "保存配置时记住；有 API Key 时下次执行自动启动",
	Value = cfg.autoStart,
	Callback = function(v)
		cfg.autoStart = v == true
	end,
})

prefetchToggle = TranslateTab:Toggle({
	Title = "空闲时预翻译隐藏界面",
	Desc = "提前翻译已启用界面里的隐藏文字；会额外消耗额度",
	Value = cfg.prefetchHidden,
	Callback = function(v)
		cfg.prefetchHidden = v == true
	end,
})

TranslateTab:Button({
	Title = "应用配置并开始",
	Icon = "refresh-cw",
	Justify = "Center",
	Color = Colors.Accent,
	Callback = function()
		applyAndStart()
	end,
})

TranslateTab:Button({
	Title = "停止并还原文字",
	Icon = "shredder",
	Justify = "Center",
	Color = Colors.Red,
	Callback = function()
		stopFromUI()
	end,
})

TranslateTab:Section({ Title = "状态" })
statusControl = TranslateTab:Input({
	Title = "运行状态（自动）",
	Placeholder = "未启动",
	Value = "未启动",
	Type = "Text",
	Callback = function() end,
})

local ApiTab = Window:Tab({
	Title = "接口",
	Icon = "settings",
	IconColor = Colors.Yellow,
	Border = true,
})
ApiTab:Section({ Title = "AI 服务（OpenAI 兼容）" })

apiKeyInput = ApiTab:Input({
	Title = "API Key",
	Desc = "点“一键保存配置”后写入本地配置文件",
	Placeholder = "sk-...",
	Value = cfg.apiKey,
	Type = "Text",
	Callback = function(v)
		cfg.apiKey = tostring(v or "")
	end,
})

local languageValues = {
	"简体中文",
	"繁體中文",
	"English",
	"日本語",
	"한국어",
	"Русский",
	"Español",
	"Français",
	"Deutsch",
	"Português",
	"ไทย",
	"Tiếng Việt",
	"العربية",
	"Türkçe",
	"Italiano",
}
local initialLanguage = trim(cfg.target)
if initialLanguage == "" then
	initialLanguage = "简体中文"
end
local languageFound = false
for _, language in ipairs(languageValues) do
	if language == initialLanguage then
		languageFound = true
		break
	end
end
if not languageFound then
	table.insert(languageValues, 1, initialLanguage)
end

targetDropdown = ApiTab:Dropdown({
	Title = "翻译语言",
	Desc = "选择要翻译成的语言",
	Values = languageValues,
	Value = initialLanguage,
	Multi = false,
	Callback = function(v)
		cfg.target = tostring(v or initialLanguage)
	end,
})

customTargetInput = ApiTab:Input({
	Title = "自定义语言（可选）",
	Desc = "非空时优先于上面的下拉选择",
	Placeholder = "留空则用下拉；如 简体中文 / English",
	Value = cfg.customTarget,
	Type = "Text",
	Callback = function(v)
		cfg.customTarget = tostring(v or "")
	end,
})

endpointInput = ApiTab:Input({
	Title = "接口地址",
	Placeholder = "Base URL（…/v1）或完整 …/chat/completions",
	Value = cfg.endpoint,
	Type = "Text",
	Callback = function(v)
		cfg.endpoint = tostring(v or "")
	end,
})

modelInput = ApiTab:Input({
	Title = "模型",
	Placeholder = "deepseek-chat",
	Value = cfg.model,
	Type = "Text",
	Callback = function(v)
		cfg.model = tostring(v or "")
	end,
})

ApiTab:Button({
	Title = "一键保存配置（含 API Key）",
	Icon = "check",
	Justify = "Center",
	Color = Colors.Green,
	Callback = function()
		saveConfig()
	end,
})

ApiTab:Button({
	Title = "应用配置并开始",
	Icon = "refresh-cw",
	Justify = "Center",
	Color = Colors.Accent,
	Callback = function()
		applyAndStart()
	end,
})

local InfoTab = Window:Tab({
	Title = "说明",
	Icon = "info",
	IconColor = Colors.Red,
	Border = true,
})
InfoTab:Paragraph({
	Title = "AI 界面翻译",
	Desc = "默认扫描 PlayerGui、CoreGui、gethui 其他脚本界面，以及 Workspace 里的 SurfaceGui / BillboardGui（也支持 ViewportFrame 内的模型文字）；这些范围都能在翻译页开关。\n缓存按服务器分开：ai_ui_translator_cache/<PlaceId>/<JobId>.json，支持 zstd 压缩。\n可见文本变化会立即套用缓存；缓存里没有的新句子才等 AI 返回。短时提示走热队列优先请求；颜色/数字/<br> 占位符让同一句不同颜色也共享缓存；BuilderIcons 等图标字体和被标记为图标的文本不会被翻译；界面 Enabled 变化即时唤醒；可选空闲预翻译隐藏界面（默认关）。\n只支持 TextLabel / TextButton / TextBox 占位文字，图片或自绘界面抓不到。\n接口页可下拉选择目标语言；点“一键保存配置”会把 API Key、语言和开关写入 ai_ui_translator_config/config.json（zstd 压缩本地保存）。",
	Image = "solar:info-circle-bold",
	TextSize = 14,
})
InfoTab:Button({
	Title = "关闭窗口",
	Icon = "shredder",
	Justify = "Center",
	Color = Colors.Red,
	Callback = function()
		if shutdown then
			shutdown()
		end
	end,
})

local control = {
	window = Window,
	lib = WindUI,
	config = cfg,
	start = function()
		return applyAndStart()
	end,
	stop = function(restore)
		stopEngine(restore ~= false)
	end,
	getEngine = function()
		return currentEngine
	end,
	status = function()
		return lastStatusText
	end,
	save = function()
		return saveConfig()
	end,
	configFile = CONFIG_FILE,
	destroy = function()
		if shutdown then
			shutdown()
		end
	end,
}
rawset(env, "__AIUITranslatorWindUI", control)

shutdown = function()
	stopEngine(true)
	if Window and type(Window.Destroy) == "function" then
		pcall(function()
			Window:Destroy()
		end)
	end
	if rawget(env, "__AIUITranslatorWindUI") == control then
		rawset(env, "__AIUITranslatorWindUI", nil)
	end
	cfg.apiKey = ""
end

if trim(cfg.apiKey) ~= "" and cfg.autoStart ~= false then
	task.defer(function()
		applyAndStart()
	end)
end

return "AI WindUI Translator loaded"
