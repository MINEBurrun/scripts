-- ai-ui-translator-windui.luau
-- v3.4 · 通用 Roblox 客户端 · 界面翻译（WindUI 版）
--
-- 界面用 WindUI；引擎基于独立版 / VapeV4 UI 版，额外包含缓存池、可调并发、动效与统计：
--   * 扫描 PlayerGui +（默认）gethui() 里其他脚本的面板
--   * 译文按「游戏名 + PlaceId + 服务器 JobId + 目标语言」分文件缓存，zstd 压缩
--   * 共享缓存池（ai_ui_translator_cache_v3/pool/<语言>.json）：跨服务器/跨游戏复用译文
--   * 可见文本挂属性变化监听，缓存命中即时写回
--   * 翻译加载动效：扫光 / 青音液态玻璃（Qyin）两种样式可切换
--   * 翻译完成白闪；API Key 可留空（适配本地/云端 Hy-MT3 等无鉴权接口）
--   * 运行统计：缓存命中率、正在翻译文本预览
--   * AI 并发数可调（默认 3，范围 1–8）、隐藏界面跳过、写回分批
--   * 支持 OpenAI 兼容接口、百度通用翻译、百度大模型翻译、必应免费翻译；服务商方案一键切换
--   * 缓存版本化、自适应调度、按需扫描、扩展占位符、术语表、JSON 约束、逐条写回、失败重试
--   * 缓存：按目标语言复用，翻译一次直接进热缓存并立即落盘当前游戏；命中结果也闪白
--   * 异常译文检测：超长/自重复/凭空换行直接丢弃，不写入缓存，并清理已有脏缓存
--   * 完成动效：贪吃蛇逐字替换 / 打字机 / 淡入；配置页按服务商自动显示字段并填入默认地址
--   * 搜索页：按译名高亮已翻译物品，或把原文填入游戏自带的背包搜索框
--   * 流畅度：未变化文本跳过归一化、扫描节流 + 分帧、只跟踪可见文本、完成动画并发限制；效果开关即时生效
--   * 准确性：混合语言按脚本占比判定；失败不写原文并冷却重试；占位符/标签严格校验、部分翻译检测；统一保护富文本标签并提供纯文本回退重试
--   * 颜色与空格：富文本先拆出纯文字翻译，再按原标签顺序和字符位置映射颜色/样式；空格用 [[sN]] 保护，旧的无标签缓存会被过滤
-- 用法：执行后 WindUI 窗口里填 API Key（或执行前设置
-- getgenv().__AIUITranslatorConfig，字段同独立版），点“应用并开始”。
-- 接口页可保存多个服务商方案（Key、地址、模型），选择即切换；配置写入
-- ai_ui_translator_config/config.json；下次执行自动载入（zstd 压缩）。
-- 默认保持 OpenAI 兼容；必应免费翻译免 Key，可在接口页一键切换；目标语言自动映射为必应语言码。
-- 控制对象：getgenv().__AIUITranslatorWindUI
--   :getEngine().stats / :save() / :stop(true) / :destroy()

local VERSION = "3.4"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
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

local function targetScriptKind(target)
	local lower = tostring(target or ""):lower()
	if lower:find("chinese", 1, true) or target:find("中文", 1, true) or target:find("汉语", 1, true) or target:find("漢語", 1, true) or lower:find("zh", 1, true) then
		return "zh"
	elseif lower:find("japanese", 1, true) or target:find("日本語", 1, true) or target:find("日语", 1, true) or target:find("日文", 1, true) then
		return "ja"
	elseif lower:find("korean", 1, true) or target:find("한국어", 1, true) or target:find("韩语", 1, true) or target:find("韓語", 1, true) then
		return "ko"
	end
	return nil
end

local function countLatinLetters(text)
	local n = 0
	for i = 1, #text do
		local b = string.byte(text, i)
		if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then
			n = n + 1
		end
	end
	return n
end

local function countTargetScript(text, kind)
	local n = 0
	local i = 1
	while i <= #text do
		local b = string.byte(text, i)
		if b < 128 then
			i = i + 1
		elseif b >= 240 then
			i = i + 4
		elseif b >= 224 then
			if kind == "zh" and b >= 228 and b <= 233 then
				n = n + 1
			elseif kind == "ja" and b == 227 then
				local b2 = string.byte(text, i + 1) or 0
				if b2 == 129 or b2 == 130 then
					n = n + 1
				end
			elseif kind == "ko" and b >= 234 and b <= 237 then
				n = n + 1
			end
			i = i + 3
		elseif b >= 192 then
			i = i + 2
		else
			i = i + 1
		end
	end
	return n
end

local function isProbablyTargetLanguage(core, target)
	local kind = targetScriptKind(target)
	if not kind then
		return false
	end
	local targetChars = countTargetScript(core, kind)
	if targetChars == 0 then
		return false
	end
	local latin = countLatinLetters(core)
	-- 混排文本：目标语言占主导才跳过；英文单词明显不少时仍送去翻译（保留已有目标语言）
	if latin >= 4 and latin >= targetChars * 0.5 then
		return false
	end
	return true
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
	local urls = {}
	local urlCount = 0
	out = out:gsub("https?://[%w%-%._~:/?#%[%]@!$&'()*+,;=%%]+", function(match)
		urlCount = urlCount + 1
		urls[urlCount] = match
		return "{u" .. colorIndexToLetters(urlCount) .. "}"
	end)
	local emails = {}
	local emailCount = 0
	out = out:gsub("[%w%-%._+]+@[%w%-%.]+%.[%a]+", function(match)
		emailCount = emailCount + 1
		emails[emailCount] = match
		return "{e" .. colorIndexToLetters(emailCount) .. "}"
	end)
	local mentions = {}
	local mentionCount = 0
	out = out:gsub("@[%w_]+", function(match)
		mentionCount = mentionCount + 1
		mentions[mentionCount] = match
		return "{m" .. colorIndexToLetters(mentionCount) .. "}"
	end)
	local times = {}
	local timeCount = 0
	out = out:gsub("%d%d?:%d%d", function(match)
		timeCount = timeCount + 1
		times[timeCount] = match
		return "{t" .. colorIndexToLetters(timeCount) .. "}"
	end)
	local percents = {}
	local percentCount = 0
	out = out:gsub("%d+[%.,]?%d*%%", function(match)
		percentCount = percentCount + 1
		percents[percentCount] = match
		return "{p" .. colorIndexToLetters(percentCount) .. "}"
	end)
	local nums = {}
	local numCount = 0
	out = out:gsub("%d[%d%.,]*", function(match)
		numCount = numCount + 1
		nums[numCount] = match
		return "{n" .. numCount .. "}"
	end)
	return out, nums, colors, breaks, {
		u = urls,
		e = emails,
		m = mentions,
		t = times,
		p = percents,
	}
end

local function restorePlaceholders(out, kind, values)
	if values and #values > 0 then
		out = out:gsub("{" .. kind .. "([A-Z]+)}", function(letters)
			local index = colorLettersToIndex(letters)
			return values[index] or ""
		end)
	end
	return out
end

local function fillTranslation(template, nums, colors, breaks, extras)
	local out = template
	for _, kind in ipairs({ "c", "b", "u", "e", "m", "t", "p" }) do
		local values
		if kind == "c" then
			values = colors
		elseif kind == "b" then
			values = breaks
		elseif extras then
			values = extras[kind]
		end
		out = restorePlaceholders(out, kind, values)
	end
	return (out:gsub("{n(%d+)}", function(index)
		local i = tonumber(index) or 0
		return nums[i] or ""
	end))
end

local function tokenCounts(text, pattern)
	local counts = {}
	for token in text:gmatch(pattern) do
		counts[token] = (counts[token] or 0) + 1
	end
	return counts
end

local function tokenCountsEqual(a, b)
	for token, count in pairs(a) do
		if b[token] ~= count then
			return false
		end
	end
	for token, count in pairs(b) do
		if a[token] ~= count then
			return false
		end
	end
	return true
end

local function placeholdersOk(key, translation)
	return tokenCountsEqual(tokenCounts(key, "{[%a][%w]*}"), tokenCounts(translation, "{[%a][%w]*}"))
end

local function tagsOk(key, translation)
	local keyTags = {}
	local valueTags = {}
	for tag in key:gmatch("<[^>]+>") do
		keyTags[#keyTags + 1] = tag
	end
	for tag in translation:gmatch("<[^>]+>") do
		valueTags[#valueTags + 1] = tag
	end
	if #keyTags ~= #valueTags then
		return false
	end
	for i = 1, #keyTags do
		if keyTags[i] ~= valueTags[i] then
			return false
		end
	end
	return true
end

-- ───────────────────────── AI 请求 ─────────────────────────

-- MD5（百度翻译 sign 需要；Roblox 没有内置 MD5）
local function md5Hex(input)
	input = tostring(input or "")
	local bytes = { string.byte(input, 1, #input) }
	local bitLen = #input * 8
	bytes[#bytes + 1] = 0x80
	while (#bytes % 64) ~= 56 do
		bytes[#bytes + 1] = 0
	end
	local low = bitLen % 4294967296
	local high = math.floor(bitLen / 4294967296)
	for _ = 1, 4 do
		bytes[#bytes + 1] = low % 256
		low = math.floor(low / 256)
	end
	for _ = 1, 4 do
		bytes[#bytes + 1] = high % 256
		high = math.floor(high / 256)
	end
	local shift = {
		7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
		5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
		4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
		6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
	}
	local K = {}
	for i = 1, 64 do
		K[i] = math.floor(math.abs(math.sin(i)) * 4294967296) % 4294967296
	end
	local a0, b0, c0, d0 = 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476
	for chunk = 1, #bytes, 64 do
		local M = {}
		for i = 0, 15 do
			local j = chunk + i * 4
			M[i + 1] = bytes[j] + bytes[j + 1] * 256 + bytes[j + 2] * 65536 + bytes[j + 3] * 16777216
		end
		local A, B, C, D = a0, b0, c0, d0
		for i = 1, 64 do
			local f, g
			if i <= 16 then
				f = bit32.bor(bit32.band(B, C), bit32.band(bit32.bnot(B), D))
				g = i
			elseif i <= 32 then
				f = bit32.bor(bit32.band(D, B), bit32.band(bit32.bnot(D), C))
				g = (5 * (i - 1) + 1) % 16 + 1
			elseif i <= 48 then
				f = bit32.bxor(bit32.bxor(B, C), D)
				g = (3 * (i - 1) + 5) % 16 + 1
			else
				f = bit32.bxor(C, bit32.bor(B, bit32.bnot(D)))
				g = (7 * (i - 1)) % 16 + 1
			end
			local temp = (A + f + K[i] + M[g]) % 4294967296
			A = D
			D = C
			C = B
			B = (B + bit32.lrotate(temp, shift[i])) % 4294967296
		end
		a0 = (a0 + A) % 4294967296
		b0 = (b0 + B) % 4294967296
		c0 = (c0 + C) % 4294967296
		d0 = (d0 + D) % 4294967296
	end
	local function wordHex(w)
		local out = ""
		for _ = 1, 4 do
			out = out .. string.format("%02x", w % 256)
			w = math.floor(w / 256)
		end
		return out
	end
	return wordHex(a0) .. wordHex(b0) .. wordHex(c0) .. wordHex(d0)
end

local function targetToBaiduCode(target)
	local t = tostring(target or ""):lower()
	local map = {
		["简体中文"] = "zh", ["中文"] = "zh", ["zh"] = "zh", ["chinese"] = "zh",
		["繁體中文"] = "cht", ["繁体中文"] = "cht", ["繁體"] = "cht", ["cht"] = "cht",
		["english"] = "en", ["en"] = "en", ["英语"] = "en",
		["日本語"] = "jp", ["日语"] = "jp", ["日文"] = "jp", ["japanese"] = "jp", ["jp"] = "jp",
		["한국어"] = "kor", ["韩语"] = "kor", ["韓語"] = "kor", ["korean"] = "kor", ["kor"] = "kor",
		["русский"] = "ru", ["俄语"] = "ru", ["russian"] = "ru", ["ru"] = "ru",
		["español"] = "spa", ["spanish"] = "spa", ["西班牙语"] = "spa", ["spa"] = "spa",
		["français"] = "fra", ["french"] = "fra", ["法语"] = "fra", ["fra"] = "fra",
		["deutsch"] = "de", ["german"] = "de", ["德语"] = "de", ["de"] = "de",
		["português"] = "pt", ["portuguese"] = "pt", ["葡萄牙语"] = "pt", ["pt"] = "pt",
		["ไทย"] = "th", ["thai"] = "th", ["泰语"] = "th", ["th"] = "th",
		["tiếng việt"] = "vie", ["vietnamese"] = "vie", ["越南语"] = "vie", ["vie"] = "vie",
		["العربية"] = "ara", ["arabic"] = "ara", ["阿拉伯语"] = "ara", ["ara"] = "ara",
		["türkçe"] = "tr", ["turkish"] = "tr", ["土耳其语"] = "tr", ["tr"] = "tr",
		["italiano"] = "it", ["italian"] = "it", ["意大利语"] = "it", ["it"] = "it",
	}
	return map[t] or map[tostring(target or "")]
end

-- 必应免费翻译（Edge 免 token 端点）目标语言码
local function targetToBingCode(target)
	local t = tostring(target or ""):lower()
	local map = {
		["简体中文"] = "zh-Hans", ["中文"] = "zh-Hans", ["zh"] = "zh-Hans",
		["zh-cn"] = "zh-Hans", ["zh-hans"] = "zh-Hans", ["chinese"] = "zh-Hans",
		["简体"] = "zh-Hans", ["简中"] = "zh-Hans",
		["繁體中文"] = "zh-Hant", ["繁体中文"] = "zh-Hant", ["繁體"] = "zh-Hant",
		["繁体"] = "zh-Hant", ["cht"] = "zh-Hant",
		["zh-tw"] = "zh-Hant", ["zh-hant"] = "zh-Hant", ["zh-hk"] = "zh-Hant",
		["english"] = "en", ["en"] = "en", ["英语"] = "en", ["英文"] = "en",
		["日本語"] = "ja", ["日语"] = "ja", ["日文"] = "ja", ["japanese"] = "ja", ["jp"] = "ja",
		["한국어"] = "ko", ["韩语"] = "ko", ["韓語"] = "ko", ["korean"] = "ko", ["kor"] = "ko",
		["русский"] = "ru", ["俄语"] = "ru", ["russian"] = "ru", ["ru"] = "ru",
		["español"] = "es", ["spanish"] = "es", ["西班牙语"] = "es", ["spa"] = "es", ["es"] = "es",
		["français"] = "fr", ["french"] = "fr", ["法语"] = "fr", ["fra"] = "fr", ["fr"] = "fr",
		["deutsch"] = "de", ["german"] = "de", ["德语"] = "de", ["de"] = "de",
		["português"] = "pt", ["portuguese"] = "pt", ["葡萄牙语"] = "pt", ["pt"] = "pt",
		["ไทย"] = "th", ["thai"] = "th", ["泰语"] = "th", ["th"] = "th",
		["tiếng việt"] = "vi", ["vietnamese"] = "vi", ["越南语"] = "vi", ["vie"] = "vi", ["vi"] = "vi",
		["العربية"] = "ar", ["arabic"] = "ar", ["阿拉伯语"] = "ar", ["ara"] = "ar", ["ar"] = "ar",
		["türkçe"] = "tr", ["turkish"] = "tr", ["土耳其语"] = "tr", ["tr"] = "tr",
		["italiano"] = "it", ["italian"] = "it", ["意大利语"] = "it", ["it"] = "it",
	}
	return map[t] or map[tostring(target or "")]
end

local BING_ENDPOINT = "https://edge.microsoft.com/translate/translatetext"
local BING_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0"

local function isLocalEndpoint(endpoint)
	return type(endpoint) == "string" and endpoint:match("^https?://(127%.0%.0%.1|localhost|%[::1%])(:%d+)?[/]?") ~= nil
end

local function providerDefaults(provider)
	if provider == "baidu" then
		return "https://fanyi-api.baidu.com/api/trans/vip/translate"
	elseif provider == "baidu_llm" then
		return "https://fanyi-api.baidu.com/ait/api/aiTextTranslate"
	elseif provider == "bing" then
		return BING_ENDPOINT
	end
	return "https://api.deepseek.com/chat/completions"
end

local function glossaryPromptLines(cfg, arrayJson)
	local glossary = cfg.glossary
	if type(glossary) ~= "table" then
		return nil
	end
	local lower = arrayJson:lower()
	local lines = {}
	for source, target in pairs(glossary) do
		if type(source) == "string" and type(target) == "string" and lower:find(source:lower(), 1, true) then
			lines[#lines + 1] = source .. " => " .. target
			if #lines >= 40 then
				break
			end
		end
	end
	if #lines == 0 then
		return nil
	end
	return "UI glossary; use these exact translations whenever the source term appears: " .. table.concat(lines, "; ")
end

-- 过滤明显的翻译异常：超长、模型自我重复、凭空多出的换行
local KEEP_SOURCE_WORDS = {
	roblox = true, discord = true, youtube = true, tiktok = true, twitter = true,
	instagram = true, steam = true, xbox = true, playstation = true, nintendo = true,
	google = true, apple = true, microsoft = true, windows = true, android = true,
	iphone = true, amazon = true, netflix = true, spotify = true, github = true,
	patreon = true, vip = true, afk = true, pvp = true, pve = true, fps = true,
	rpg = true, mmo = true, xp = true, hp = true, mp = true, hud = true, npc = true,
	bot = true, api = true, url = true, ui = true, ok = true, id = true,
	dps = true, aoe = true, buff = true, debuff = true, cd = true, combo = true,
	ttk = true, kda = true, gg = true, wp = true,
}

local function stripProtection(text)
	local clean = text:gsub("<[^>]+>", " ")
	clean = clean:gsub("{[%a][%w]*}", " ")
	clean = clean:gsub("⟦%d+⟧", " ")
	return clean
end

local function looksUntranslated(key, value, target)
	local kind = targetScriptKind(target)
	if not kind then
		return false
	end
	local cleanKey = stripProtection(key)
	local cleanValue = stripProtection(value)
	local keyTargetChars = countTargetScript(cleanKey, kind)
	local valueTargetChars = countTargetScript(cleanValue, kind)
	local latin = countLatinLetters(cleanKey)
	if latin < 4 then
		return false
	end
	local lowerValue = cleanValue:lower()
	local totalWords = 0
	local keptWords = 0
	for word in cleanKey:gmatch("[A-Za-z][A-Za-z'%-]+") do
		if #word >= 3 then
			totalWords = totalWords + 1
			if lowerValue:find(word:lower(), 1, true) then
				if not KEEP_SOURCE_WORDS[word:lower()] then
					keptWords = keptWords + 1
				end
			end
		end
	end
	if totalWords == 0 then
		return false
	end
	if valueTargetChars == 0 then
		-- 完全没有目标语言字符，且大部分英文词原样保留
		return keyTargetChars == 0 and totalWords >= 2 and keptWords >= math.max(2, math.ceil(totalWords * 0.6))
	end
	-- 已经出现目标语言文字时不再整条拒绝：专有名词、鱼名、NPC 名保留英文很常见
	-- 否则会出现“任务目标包含 Sprout 就整条不翻译”的情况
	return false
end

local function translationLooksReasonable(key, value, target)
	if type(key) ~= "string" or type(value) ~= "string" or value == "" then
		return false
	end
	local keyLen = #key
	local valueLen = #value
	if valueLen > 8000 then
		return false
	end
	if valueLen > math.max(96, keyLen * 5 + 64) then
		return false
	end
	if not key:find("\n", 1, true) and value:find("\n", 1, true) then
		return false
	end
	if valueLen >= math.max(160, keyLen * 2) then
		local probe = value:sub(1, 48)
		if #probe >= 48 then
			local count = 0
			local pos = 1
			while true do
				local startAt = value:find(probe, pos, true)
				if not startAt then
					break
				end
				count = count + 1
				if count >= 3 then
					return false
				end
				pos = startAt + #probe
			end
		end
	end
	if target and looksUntranslated(key, value, target) then
		return false
	end
	return true
end

local function isValidTranslation(key, value, target)
	return type(value) == "string"
		and value ~= ""
		and placeholdersOk(key, value)
		and tagsOk(key, value)
		and translationLooksReasonable(key, value, target)
end

local function validatePairs(keys, resolver, target)
	local result = {}
	local bad = {}
	for i, key in ipairs(keys) do
		local value = resolver(i, key)
		if isValidTranslation(key, value, target) then
			result[key] = value
		else
			bad[key] = true
		end
	end
	return result, bad
end

local function translateOpenAI(providers, cfg, keys)
	local arrayJson = HttpService:JSONEncode(keys)
	local systemPrompt = table.concat({
		"You localize Roblox game UI into " .. cfg.target .. ".",
		"Input is a JSON array of UI strings. Return only a valid JSON array of translated strings with the same order and length. Do not merge, split, or omit items. No markdown, keys, notes, or extra text.",
		"Use the exact target language and script. Translate the meaning, not word by word, with concise, natural game UI wording and standard menu/settings terminology. Keep terminology consistent across the batch. Short labels usually name buttons or menu items, not media playback.",
		"If a string mixes source and target-language text, keep the target-language parts unchanged and translate only the rest. Translate ordinary item names, quest text, and menu labels; keep Roblox usernames, @mentions, brand names, codes, and clear identifiers unchanged.",
		"Keep placeholders such as {n1}, {cA}, {bA}, protected tag tokens such as [[0]], space markers such as [[s0]], line breaks, URLs, emails, numbers, times, percentages, and rich text tags exactly as written. Do not add extra punctuation or explanations.",
		"Return strings already entirely in " .. cfg.target .. " and player names unchanged. Mirror ALL CAPS style when the target language uses letter case.",
	}, "\n")
	local glossaryLine = glossaryPromptLines(cfg, arrayJson)
	if glossaryLine then
		systemPrompt = systemPrompt .. "\n" .. glossaryLine
	end

	local requestBody = {
		model = cfg.model,
		messages = {
			{ role = "system", content = systemPrompt },
			{ role = "user", content = "Strings as a JSON array:\n" .. arrayJson },
		},
		temperature = 0,
		stream = false,
		max_tokens = math.min(4096, math.max(128, math.ceil(#arrayJson * 1.2) + 64)),
	}
	if isLocalEndpoint(cfg.endpoint) then
		requestBody.cache_prompt = true
	end
	local body = HttpService:JSONEncode(requestBody)

	local headers = {
		["Content-Type"] = "application/json",
		["Accept"] = "application/json",
	}
	if type(cfg.apiKey) == "string" and cfg.apiKey ~= "" then
		headers["Authorization"] = "Bearer " .. cfg.apiKey
	end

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
			hint = "（API Key 无效/未填）"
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

	local result, bad = {}, {}
	for i, key in ipairs(keys) do
		local value
		if array then
			value = array[i]
		elseif map then
			value = map[key]
		end
		if isValidTranslation(key, value, cfg.target) then
			result[key] = value
		else
			bad[key] = true
		end
	end

	return result, nil, bad
end

local function translateBaiduRequest(providers, cfg, lines)
	local toCode = targetToBaiduCode(cfg.target)
	if not toCode then
		return nil, "百度翻译不支持目标语言：" .. tostring(cfg.target)
	end
	local q = table.concat(lines, "\n")
	local response
	local appid = trim(cfg.baiduAppId)
	local secret = trim(cfg.apiKey)
	if cfg.provider == "baidu_llm" then
		if secret == "" then
			return nil, "缺少百度 API Key"
		end
		if appid == "" then
			return nil, "缺少百度 APP ID"
		end
		local headers = {
			["Content-Type"] = "application/json",
			["Accept"] = "application/json",
			["Authorization"] = "Bearer " .. secret,
		}
		local body = HttpService:JSONEncode({
			appid = appid,
			from = "auto",
			to = toCode,
			q = q,
		})
		local okCall, first, second = pcall(httpPost, providers, cfg.endpoint, headers, body)
		if not okCall then
			return nil, tostring(first)
		end
		response = first
		if not response.ok then
			return nil, response.error or "HTTP 请求失败"
		end
	else
		if appid == "" or secret == "" then
			return nil, "缺少百度 APP ID 或密钥"
		end
		local salt = tostring(math.random(100000000, 999999999))
		local sign = md5Hex(appid .. q .. salt .. secret)
		local form = table.concat({
			"q=" .. HttpService:UrlEncode(q),
			"from=auto",
			"to=" .. toCode,
			"appid=" .. HttpService:UrlEncode(appid),
			"salt=" .. salt,
			"sign=" .. sign,
		}, "&")
		local headers = {
			["Content-Type"] = "application/x-www-form-urlencoded",
			["Accept"] = "application/json",
		}
		local okCall, first, second = pcall(httpPost, providers, cfg.endpoint, headers, form)
		if not okCall then
			return nil, tostring(first)
		end
		response = first
		if not response.ok then
			return nil, response.error or "HTTP 请求失败"
		end
	end
	if response.status ~= 0 and (response.status < 200 or response.status >= 300) then
		return nil, ("百度 HTTP %d：%s"):format(response.status, tostring(response.body or ""):sub(1, 200))
	end
	local okDecode, data = pcall(HttpService.JSONDecode, HttpService, response.body)
	if not okDecode or type(data) ~= "table" then
		return nil, "百度返回不是 JSON：" .. tostring(response.body or ""):sub(1, 160)
	end
	if data.error_code ~= nil and tostring(data.error_code) ~= "52000" then
		local code = tostring(data.error_code)
		local hints = {
			["54001"] = "签名或 Token 错误",
			["52003"] = "APPID 未授权",
			["54003"] = "访问频率受限",
			["54004"] = "账户余额不足",
			["54005"] = "长文本请求过于频繁",
			["59004"] = "QPS 超限",
			["58001"] = "语言方向不支持",
			["58004"] = "模型参数错误",
		}
		local hint = hints[code] and ("（" .. hints[code] .. "）") or ""
		return nil, ("百度错误 %s：%s%s"):format(code, tostring(data.error_msg or "未知错误"), hint)
	end
	local results = data.trans_result
	if type(results) ~= "table" then
		return nil, "百度返回缺少 trans_result"
	end
	local dsts = {}
	for i, item in ipairs(results) do
		dsts[i] = tostring(item.dst or "")
	end
	return dsts
end

local function translateBaidu(providers, cfg, keys)
	local allLines, owners = {}, {}
	local ownerLines = {}
	for idx, key in ipairs(keys) do
		key = tostring(key or ""):gsub("\r", "")
		local parts = {}
		local start = 1
		for i = 1, #key do
			if key:sub(i, i) == "\n" then
				parts[#parts + 1] = key:sub(start, i - 1)
				start = i + 1
			end
		end
		parts[#parts + 1] = key:sub(start)
		ownerLines[idx] = {}
		for _, line in ipairs(parts) do
			if line == "" then
				ownerLines[idx][#ownerLines[idx] + 1] = ""
			else
				allLines[#allLines + 1] = line
				owners[#owners + 1] = idx
			end
		end
	end
	local cursor = 1
	while cursor <= #allLines do
		local chunk, ownerChunk = {}, {}
		local size = 0
		while cursor <= #allLines do
			local line = allLines[cursor]
			if #line > 6000 then
				return nil, "百度单条文本超过 6000 字符"
			end
			if #chunk > 0 and size + #line + 1 > 1800 then
				break
			end
			chunk[#chunk + 1] = line
			ownerChunk[#ownerChunk + 1] = owners[cursor]
			size = size + #line + 1
			cursor = cursor + 1
		end
		local dsts, err = translateBaiduRequest(providers, cfg, chunk)
		if not dsts then
			return nil, err
		end
		if #dsts ~= #chunk then
			return nil, "百度返回行数与请求不一致"
		end
		for j, dst in ipairs(dsts) do
			local owner = ownerChunk[j]
			ownerLines[owner][#ownerLines[owner] + 1] = dst
		end
	end
	local result, bad = validatePairs(keys, function(idx)
		local lines = ownerLines[idx]
		if not lines then
			return nil
		end
		return table.concat(lines, "\n")
	end, cfg.target)
	return result, nil, bad
end

-- ───────────────────────── 必应免费翻译 ─────────────────────────
-- 免 token 端点；必须带桌面 Edge 的 User-Agent，否则会返回 400
-- POST https://edge.microsoft.com/translate/translatetext?api-version=3.0&to=zh-Hans
-- 请求体为 JSON 字符串数组；响应为等长数组，取 translations[1].text。

local function bingCodeForTarget(target)
	local mapped = targetToBingCode(target)
	if mapped then
		return mapped
	end
	local custom = trim(target)
	if custom:match("^[A-Za-z][A-Za-z0-9_%-]*$") then
		return custom
	end
	return nil
end

local function bingEndpoint(cfg, toCode)
	local ep = trim((cfg and cfg.endpoint) or "")
	if ep == "" or not ep:find("translatetext", 1, true) then
		ep = BING_ENDPOINT
	end
	local base = ep:match("^([^?#]+)") or ep
	return base .. "?api-version=3.0&to=" .. HttpService:UrlEncode(toCode)
end

local function translateBingRequest(providers, cfg, chunk, toCode)
	local url = bingEndpoint(cfg, toCode)
	local body = HttpService:JSONEncode(chunk)
	local headers = {
		["Content-Type"] = "application/json",
		["Accept"] = "application/json",
		["User-Agent"] = BING_USER_AGENT,
	}
	local response = nil
	for attempt = 1, 3 do
		local okCall, first = pcall(httpPost, providers, url, headers, body)
		if not okCall then
			return nil, "必应请求失败：" .. tostring(first)
		end
		response = first
		if type(response) ~= "table" or not response.ok then
			return nil, (type(response) == "table" and response.error) or "HTTP 请求失败"
		end
		if response.status == 429 and attempt < 3 then
			task.wait(1.2 * attempt)
		else
			break
		end
	end

	if response.status ~= 0 and (response.status < 200 or response.status >= 300) then
		local hint = ""
		if response.status == 400 then
			hint = "（请求参数或文本过长）"
		elseif response.status == 403 then
			hint = "（被必应暂时拒绝，稍后再试）"
		elseif response.status == 429 then
			hint = "（请求太频繁，已自动重试仍被限流）"
		end
		return nil, ("必应 HTTP %d%s：%s"):format(response.status, hint, tostring(response.body or ""):sub(1, 200))
	end

	local okDecode, data = pcall(HttpService.JSONDecode, HttpService, response.body)
	if not okDecode or type(data) ~= "table" then
		return nil, "必应返回不是 JSON：" .. tostring(response.body or ""):sub(1, 160)
	end
	if #data ~= #chunk then
		return nil, "必应返回条数与请求不一致"
	end

	local dsts = {}
	for i = 1, #chunk do
		local item = data[i]
		local text = nil
		if type(item) == "table" then
			if type(item.translations) == "table" and type(item.translations[1]) == "table" then
				text = item.translations[1].text
			elseif type(item.text) == "string" then
				text = item.text
			end
		end
		if type(text) ~= "string" then
			return nil, "必应返回缺少 translations[1].text"
		end
		dsts[i] = text
	end
	return dsts
end

local function translateBing(providers, cfg, keys)
	local toCode = bingCodeForTarget(cfg.target)
	if not toCode then
		return nil, "必应翻译不支持目标语言：" .. tostring(cfg.target)
	end

	local result = {}
	local cursor = 1
	while cursor <= #keys do
		local chunk = {}
		local chunkMeta = {}
		local size = 0
		while cursor <= #keys do
			local text = tostring(keys[cursor] or "")
			if #chunk > 0 and (#chunk >= 50 or size + #text > 3500) then
				break
			end
			-- 富文本标签换成 ⟦n⟧，避免必应改掉标签属性里的引号或大小写
			local tags = {}
			local protected = text:gsub("<[^>]+>", function(tag)
				tags[#tags + 1] = tag
				return "⟦" .. (#tags - 1) .. "⟧"
			end)
			chunk[#chunk + 1] = protected
			chunkMeta[#chunk] = { tags = tags }
			size = size + #text
			cursor = cursor + 1
		end
		if #chunk == 0 then
			break
		end
		local dsts, err = translateBingRequest(providers, cfg, chunk, toCode)
		if not dsts then
			return nil, err
		end
		if #dsts ~= #chunk then
			return nil, "必应返回条数与请求不一致"
		end
		local firstKey = cursor - #chunk
		for j, dst in ipairs(dsts) do
			local meta = chunkMeta[j]
			local restored = dst
			if meta then
				for ti, tag in ipairs(meta.tags) do
					restored = restored:gsub("⟦" .. (ti - 1) .. "⟧", function()
						return tag
					end)
				end
			end
			local key = keys[firstKey + j - 1]
			if key ~= nil then
				result[key] = restored
			end
		end
	end

	local checked, bad = validatePairs(keys, function(_, key)
		return result[key]
	end, cfg.target)
	return checked, nil, bad
end

-- 富文本标签先换成 ⟦n⟧ 记号，避免模型改引号/大小写；所有服务商统一处理
local function cleanStrayMarkers(text)
	if type(text) ~= "string" then
		return text
	end
	if text:find("⟦", 1, true) or text:find("⟧", 1, true) then
		text = text:gsub("⟦", ""):gsub("⟧", "")
	end
	return text
end

local function protectTagsForModel(text)
	local tags = {}
	local protected = text:gsub("<[^>]+>", function(tag)
		tags[#tags + 1] = tag
		return "[[" .. (#tags - 1) .. "]]"
	end)
	return protected, tags
end

local function restoreTagsForModel(text, tags)
	for i, tag in ipairs(tags) do
		local marker = "%[%[" .. tostring(i - 1) .. "%]%]"
		text = text:gsub(marker, function()
			return tag
		end)
	end
	return cleanStrayMarkers(text)
end

local function translateBatch(providers, cfg, keys, plainRetry)
	local function readVisibleUnit(text, i)
		local b = string.byte(text, i)
		if b == 123 then
			local close = text:find("}", i + 1, true)
			if close and close > i + 1 and text:sub(i + 1, i + 1):match("[%a]") then
				return text:sub(i, close), close + 1
			end
		end
		local len = 1
		if b >= 240 then
			len = 4
		elseif b >= 224 then
			len = 3
		elseif b >= 192 then
			len = 2
		end
		if i + len - 1 > #text then
			len = #text - i + 1
		end
		return text:sub(i, i + len - 1), i + len
	end

	local function splitVisibleUnits(text)
		local units = {}
		local i = 1
		while i <= #text do
			local unit, nxt = readVisibleUnit(text, i)
			units[#units + 1] = unit
			i = nxt
		end
		return units
	end

	-- 把带富文本的 key 拆成：纯可见文字（空格换成 [[sN]] 记号）+ 标签事件位置
	local function prepareRichTextKey(key)
		if not key:find("<", 1, true) then
			return nil
		end
		local units = {}
		local events = {}
		local i = 1
		while i <= #key do
			if string.byte(key, i) == 60 then
				local close = key:find(">", i + 1, true)
				if close then
					local tag = key:sub(i, close)
					local pos = #units
					local list = events[pos]
					if not list then
						list = {}
						events[pos] = list
					end
					list[#list + 1] = tag
					i = close + 1
				else
					units[#units + 1] = "<"
					i = i + 1
				end
			else
				local unit, nxt = readVisibleUnit(key, i)
				units[#units + 1] = unit
				i = nxt
			end
		end
		local spaceTokens = {}
		local parts = {}
		for _, unit in ipairs(units) do
			if unit == " " then
				local token = "[[s" .. tostring(#spaceTokens) .. "]]"
				spaceTokens[#spaceTokens + 1] = token
				parts[#parts + 1] = token
			else
				parts[#parts + 1] = unit
			end
		end
		return table.concat(parts), {
			events = events,
			size = #units,
			spaces = spaceTokens,
		}
	end

	local function restoreSpaceTokens(text, spaces)
		for i, _ in ipairs(spaces) do
			local marker = "%[%[s" .. tostring(i - 1) .. "%]%]"
			text = text:gsub(marker, " ")
		end
		return text
	end

	local function rebuildRichText(meta, translated)
		local text = restoreSpaceTokens(translated, meta.spaces)
		local sourceSize = meta.size or 0
		local units = splitVisibleUnits(text)
		local targetSize = #units
		local out = {}
		local emitted = 0
		if sourceSize <= 0 then
			for pos = 0, sourceSize do
				local list = meta.events[pos]
				if list then
					for _, tag in ipairs(list) do out[#out + 1] = tag end
				end
			end
			return table.concat(out) .. text
		end
		for pos = 0, sourceSize do
			local boundary = math.floor(pos * targetSize / sourceSize + 0.5)
			if boundary > targetSize then boundary = targetSize end
			if boundary > emitted then
				out[#out + 1] = table.concat(units, "", emitted + 1, boundary)
				emitted = boundary
			end
			local list = meta.events[pos]
			if list then
				for _, tag in ipairs(list) do out[#out + 1] = tag end
			end
		end
		if emitted < targetSize then
			out[#out + 1] = table.concat(units, "", emitted + 1, targetSize)
		end
		return table.concat(out)
	end

	local protectedKeys = {}
	local metas = {}
	local validationKeys = {}
	local richMetas = {}
	for i, key in ipairs(keys) do
		local richModel, richMeta = prepareRichTextKey(key)
		if richModel then
			-- 富文本：翻译纯文字，翻译后按原标签顺序把颜色/样式映射回去
			protectedKeys[i] = richModel
			metas[i] = {}
			validationKeys[i] = key
			richMetas[i] = richMeta
		elseif type(plainRetry) == "table" and plainRetry[key] then
			protectedKeys[i] = key
			metas[i] = {}
			validationKeys[i] = key
		else
			local protected, tags = protectTagsForModel(key)
			protectedKeys[i] = protected
			metas[i] = tags
			validationKeys[i] = key
		end
	end

	local result, err, bad
	if cfg.provider == "baidu" or cfg.provider == "baidu_llm" then
		result, err, bad = translateBaidu(providers, cfg, protectedKeys)
	elseif cfg.provider == "bing" then
		result, err, bad = translateBing(providers, cfg, protectedKeys)
	else
		result, err, bad = translateOpenAI(providers, cfg, protectedKeys)
	end
	if type(result) ~= "table" then
		return nil, err, bad
	end

	local out = {}
	local outBad = {}
	for i, key in ipairs(keys) do
		local protectedKey = protectedKeys[i]
		local value = result[protectedKey]
		if value == nil then
			value = result[key]
		end
		local restored = nil
		if type(value) == "string" then
			if richMetas[i] then
				local spacesOk = true
				for _, token in ipairs(richMetas[i].spaces) do
					if not value:find(token, 1, true) then
						spacesOk = false
						break
					end
				end
				if spacesOk then
					restored = rebuildRichText(richMetas[i], value)
				end
			else
				restored = restoreTagsForModel(value, metas[i])
			end
		end
		if isValidTranslation(validationKeys[i], restored, cfg.target) then
			out[key] = restored
		else
			outBad[key] = true
		end
	end
	return out, err, outBad
end

-- ───────────────────────── 持久化翻译缓存 ─────────────────────────
-- 目录：ai_ui_translator_cache_v3/
--   <游戏名>_<PlaceId>/<JobId>_<目标语言>.json   当前服务器缓存
--   pool/<目标语言>.json                        跨游戏共享缓存池
-- 缓存只按目标语言分组：换模型、换接口、换提示词仍可复用；不保存 API Key。
local CACHE_ROOT = "ai_ui_translator_cache_v3"
local CACHE_ENV_KEY = "__AIUITranslatorServerCacheV3"
local CACHE_LOADED_ENV_KEY = "__AIUITranslatorServerLoadedV3"
local POOL_ENV_KEY = "__AIUITranslatorPoolCacheV3"
local POOL_LOADED_KEY = "__AIUITranslatorPoolLoadedV3"
local LEGACY_CACHE_ROOT = "ai_ui_translator_cache"
local LEGACY_CACHE_FILE = "ai_ui_translator_cache.json"
local LEGACY_CLEANUP_KEY = "__AIUITranslatorLegacyCleanedV3"

local function parseGlossary(text)
	local map = {}
	for part in tostring(text or ""):gmatch("[^;\n|]+") do
		local source, target = part:match("^(.-)%s*=%s*(.+)$")
		if source and target then
			source = trim(source)
			target = trim(target)
			if source ~= "" and target ~= "" then
				map[source] = target
			end
		end
	end
	return map
end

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

local function encodeCacheContent(data)
	local ok, json = pcall(HttpService.JSONEncode, HttpService, data)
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

local function sanitizeGameName(value)
	local s = tostring(value or "")
	s = s:gsub("[%c/\\:*?\"<>|]+", " ")
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	s = s:gsub("%s+", "_")
	if s == "" then
		s = "未知游戏"
	end
	if #s > 48 then
		local cut = 48
		while cut > 1 do
			local nextByte = string.byte(s, cut + 1)
			if nextByte == nil or nextByte < 128 or nextByte >= 192 then
				break
			end
			cut = cut - 1
		end
		s = s:sub(1, cut)
	end
	return s
end

local function resolveGameName(placeId)
	local names = rawget(env, "__AIUITranslatorGameNames")
	if type(names) ~= "table" then
		names = {}
		rawset(env, "__AIUITranslatorGameNames", names)
	end
	local cacheKey = tostring(placeId)
	if type(names[cacheKey]) == "string" then
		return names[cacheKey]
	end
	local resolvedName = nil
	local finished = false
	task.spawn(function()
		local ok, info = pcall(function()
			return game:GetService("MarketplaceService"):GetProductInfo(placeId, Enum.InfoType.Asset)
		end)
		if ok and type(info) == "table" and type(info.Name) == "string" and trim(info.Name) ~= "" then
			resolvedName = sanitizeGameName(info.Name)
			names[cacheKey] = resolvedName
		end
		finished = true
	end)
	local deadline = os.clock() + 1.5
	while not finished and os.clock() < deadline do
		task.wait(0.05)
	end
	if resolvedName then
		return resolvedName
	end
	-- 网络接口卡住时不要拖住整个脚本；下次执行会使用后台拿到的真实游戏名
	local okName, gameName = pcall(function()
		return game.Name
	end)
	if okName and type(gameName) == "string" then
		gameName = trim(gameName)
		if gameName ~= "" and gameName ~= "Ugc" and gameName ~= "Game" and gameName ~= "Place" then
			return sanitizeGameName(gameName)
		end
	end
	return "未知游戏"
end

local GAME_NAME = resolveGameName(game.PlaceId)

local function countTableKeys(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

local function getServerFolder(placeId)
	return CACHE_ROOT .. "/" .. GAME_NAME .. "_" .. sanitizePathPart(placeId)
end

local function getJobName(jobId)
	local job = tostring(jobId or "")
	if job == "" then
		job = "本地服务器"
	end
	return sanitizePathPart(job)
end

local function getServerFile(placeId, jobId, target)
	return getServerFolder(placeId) .. "/" .. getJobName(jobId) .. "_" .. sanitizePathPart(target) .. ".json"
end

local function getServerCacheKey(placeId, jobId, target)
	return getServerFile(placeId, jobId, target)
end

local function getPoolFile(target)
	return CACHE_ROOT .. "/pool/" .. sanitizePathPart(target) .. ".json"
end

-- 旧版缓存（数字文件夹 / 单文件 / pool.json）直接丢弃；只清理旧目录，不动新目录
local function isLegacyDirectory(path)
	local isfolder = getExecutorFunction("isfolder")
	if type(isfolder) == "function" then
		local ok, result = pcall(isfolder, path)
		if ok then
			return result == true
		end
	end
	local listfiles = getExecutorFunction("listfiles")
	if type(listfiles) == "function" then
		local ok, entries = pcall(listfiles, path)
		return ok and type(entries) == "table"
	end
	return false
end

local function removeLegacyPath(path, depth)
	if depth > 6 then
		return
	end
	local listfiles = getExecutorFunction("listfiles")
	local delfolder = getExecutorFunction("delfolder")
	local delfile = getExecutorFunction("delfile")
	local isDir = isLegacyDirectory(path)
	if isDir then
		if type(listfiles) == "function" then
			local ok, entries = pcall(listfiles, path)
			if ok and type(entries) == "table" then
				for _, entry in ipairs(entries) do
					local name = tostring(entry)
					if name ~= "" and not name:find("/", 1, true) and not name:find("\\", 1, true) then
						removeLegacyPath(path .. "/" .. name, depth + 1)
					end
				end
			end
		end
		if type(delfolder) == "function" then
			pcall(delfolder, path)
		end
		return
	end
	if type(delfile) == "function" then
		pcall(delfile, path)
	end
end

local function cleanupLegacyCaches()
	if rawget(env, LEGACY_CLEANUP_KEY) == true then
		return
	end
	rawset(env, LEGACY_CLEANUP_KEY, true)
	pcall(function()
		removeLegacyPath(LEGACY_CACHE_FILE, 0)
		removeLegacyPath(LEGACY_CACHE_ROOT, 0)
	end)
end

task.spawn(function()
	pcall(cleanupLegacyCaches)
end)

-- 共享缓存池按目标语言分文件加载；同一执行器里加载过就不再读盘
local function loadPoolScope(target)
	local pools = rawget(env, POOL_ENV_KEY)
	if type(pools) ~= "table" then
		pools = {}
		rawset(env, POOL_ENV_KEY, pools)
	end
	local loaded = rawget(env, POOL_LOADED_KEY)
	if type(loaded) ~= "table" then
		loaded = {}
		rawset(env, POOL_LOADED_KEY, loaded)
	end
	local targetKey = tostring(target or "")
	local scope = pools[targetKey]
	if type(scope) == "table" and loaded[targetKey] == true then
		return scope
	end
	if type(scope) ~= "table" then
		scope = {}
		pools[targetKey] = scope
	end
	local content = readExecutorFile(getPoolFile(targetKey))
	local needsClean = false
	if content and #content > 0 then
		local data = decodeCacheContent(content)
		if type(data) == "table" then
			for source, translation in pairs(data) do
				if type(source) == "string" and type(translation) == "string" then
					local originalTranslation = translation
					translation = cleanStrayMarkers(translation)
					if translation ~= originalTranslation then
						needsClean = true
					end
					if isValidTranslation(source, translation, target) then
						if scope[source] == nil then
							scope[source] = translation
						end
					else
						needsClean = true
					end
				else
					needsClean = true
				end
			end
		end
	end
	loaded[targetKey] = true
	return scope, needsClean
end

local function savePoolCache(scope, target)
	if type(scope) ~= "table" then
		return false
	end
	if countTableKeys(scope) == 0 then
		return true
	end
	ensureFolder(CACHE_ROOT)
	ensureFolder(CACHE_ROOT .. "/pool")
	local encoded = encodeCacheContent(scope)
	if type(encoded) == "string" then
		return writeExecutorFile(getPoolFile(target), encoded) == true
	end
	return false
end

local function getSharedCache(placeId, jobId, target)
	local shared = rawget(env, CACHE_ENV_KEY)
	if type(shared) ~= "table" then
		shared = {}
		rawset(env, CACHE_ENV_KEY, shared)
	end
	local loaded = rawget(env, CACHE_LOADED_ENV_KEY)
	if type(loaded) ~= "table" then
		loaded = {}
		rawset(env, CACHE_LOADED_ENV_KEY, loaded)
	end
	local serverKey = getServerCacheKey(placeId, jobId, target)
	local cache = shared[serverKey]
	if type(cache) == "table" and loaded[serverKey] == true then
		return shared, serverKey
	end
	if type(cache) ~= "table" then
		cache = {}
		shared[serverKey] = cache
	end
	local content = readExecutorFile(getServerFile(placeId, jobId, target))
	local needsClean = false
	if content and #content > 0 then
		local data = decodeCacheContent(content)
		if type(data) == "table" then
			for source, translation in pairs(data) do
				if type(source) == "string" and type(translation) == "string" then
					local originalTranslation = translation
					translation = cleanStrayMarkers(translation)
					if translation ~= originalTranslation then
						needsClean = true
					end
					if isValidTranslation(source, translation, target) then
						cache[source] = translation
					else
						needsClean = true
					end
				else
					needsClean = true
				end
			end
		end
	end
	loaded[serverKey] = true
	return shared, serverKey, needsClean
end

local function saveServerCache(cache, placeId, jobId, target)
	if type(cache) ~= "table" then
		return false
	end
	if countTableKeys(cache) == 0 then
		return true
	end
	ensureFolder(CACHE_ROOT)
	ensureFolder(getServerFolder(placeId))
	local encoded = encodeCacheContent(cache)
	if type(encoded) == "string" then
		return writeExecutorFile(getServerFile(placeId, jobId, target), encoded) == true
	end
	return false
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
		ui.setStatus("执行器没有可用的 HTTP POST 函数", true)
		return nil
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui", 15)
	if not playerGui then
		ui.setStatus("未找到 PlayerGui", true)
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
			cacheHits = 0,
			aiKeys = 0,
			invalidRetries = 0,
			totalMs = 0,
			lastMs = 0,
			hotHits = 0,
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
	local singlePending = {}
	local singleOnly = {}
	local invalidRetries = {}
	local failedUntil = {}
	local FAILED_RETRY_SECONDS = 180
	engine.failedKeys = failedUntil
	local freshUntil = {}
	local keyText = {}
	local textSignals = {}
	local layerSignals = {}
	local textSignalLast = {}
	local tracked = {}
	local trackedList = {}
	local prefetchCursor = 0
	local states = {}
	local completionAnim = {}
	local activeCompletionCount = 0
	local MAX_COMPLETION_ANIMATIONS = 2
	local connections = {}
	local trackedCount = 0
	local scanRoots = {}
	local WRITE_CHUNK = 40
	local MAX_CONCURRENT_REQUESTS = math.max(1, math.floor(clampNumber(cfg.concurrency, 3, 1, 8)))
	local MAX_BULK_REQUESTS = math.max(1, MAX_CONCURRENT_REQUESTS - 1)
	local HOT_BATCH_MAX = 4
	local HOT_MAX_CHARS = 1500
	local adaptive = {
		limit = cfg.adaptive == false and MAX_CONCURRENT_REQUESTS or math.min(MAX_CONCURRENT_REQUESTS, ((cfg.provider == "openai" or cfg.provider == "bing") and 2 or 1)),
		batch = clampNumber(cfg.maxBatch, 32, 1, 60),
		streak = 0,
	}
	adaptive.limit = math.max(1, math.floor(adaptive.limit))

	local placeId = game.PlaceId
	local jobId = game.JobId
	local sharedCache, serverKey, serverNeedsClean = getSharedCache(placeId, jobId, cfg.target)
	local cache = sharedCache[serverKey]
	local poolScope, poolNeedsClean = loadPoolScope(cfg.target)
	local cacheSaveScheduled = false
	local lastCacheSaveAt = os.clock()
	local CACHE_SAVE_INTERVAL = 1
	local hotCache = {}
	local serverDirty = serverNeedsClean == true
	local poolDirty = poolNeedsClean == true
	local scheduleCacheSave = nil

	local function getCached(key)
		local value = hotCache[key]
		if type(value) == "string" then
			local cleaned = cleanStrayMarkers(value)
			if cleaned ~= value then
				value = cleaned
				hotCache[key] = value
				cache[key] = value
				poolScope[key] = value
				serverDirty = true
				poolDirty = true
				if scheduleCacheSave then
					scheduleCacheSave()
				end
			end
		end
		if value ~= nil then
			if isValidTranslation(key, value, cfg.target) then
				engine.stats.hotHits = engine.stats.hotHits + 1
				return value
			end
			hotCache[key] = nil
		end
		local changed = false
		value = cache[key]
		if type(value) == "string" then
			local cleaned = cleanStrayMarkers(value)
			if cleaned ~= value then
				value = cleaned
				cache[key] = value
				serverDirty = true
				changed = true
			end
		end
		if value ~= nil and not isValidTranslation(key, value, cfg.target) then
			cache[key] = nil
			serverDirty = true
			changed = true
			value = nil
		end
		if value == nil then
			value = poolScope[key]
			if type(value) == "string" then
				local cleaned = cleanStrayMarkers(value)
				if cleaned ~= value then
					value = cleaned
					poolScope[key] = value
					poolDirty = true
					changed = true
				end
			end
			if value ~= nil and not isValidTranslation(key, value, cfg.target) then
				poolScope[key] = nil
				poolDirty = true
				changed = true
				value = nil
			end
		end
		if changed and scheduleCacheSave then
			scheduleCacheSave()
		end
		if value == nil then
			return nil
		end
		-- 命中后直接进内存热缓存，并把缺少的一侧补进缓存
		hotCache[key] = value
		if cache[key] == nil then
			cache[key] = value
			serverDirty = true
			changed = true
		end
		if poolScope[key] == nil then
			poolScope[key] = value
			poolDirty = true
			changed = true
		end
		if changed and scheduleCacheSave then
			scheduleCacheSave()
		end
		return value
	end

	local function saveServerNow()
		local serverCache = sharedCache[serverKey]
		if serverDirty and type(serverCache) == "table" then
			if saveServerCache(serverCache, placeId, jobId, cfg.target) then
				serverDirty = false
			end
		end
	end

	local function saveCacheNow()
		lastCacheSaveAt = os.clock()
		saveServerNow()
		if poolDirty and savePoolCache(poolScope, cfg.target) then
			poolDirty = false
		end
	end

	scheduleCacheSave = function()
		if cacheSaveScheduled then
			return
		end
		cacheSaveScheduled = true
		local waitSeconds = math.max(0.2, CACHE_SAVE_INTERVAL - (os.clock() - lastCacheSaveAt))
		task.delay(waitSeconds, function()
			cacheSaveScheduled = false
			if engine.running then
				saveCacheNow()
			end
		end)
	end

	if serverDirty or poolDirty then
		scheduleCacheSave()
	end

	-- 当前游戏的服务器缓存也补进共享池，其他游戏/服务器可直接命中
	local seededPool = false
	for source, translation in pairs(cache) do
		if poolScope[source] == nil then
			poolScope[source] = translation
			seededPool = true
		end
	end
	if seededPool then
		poolDirty = true
		scheduleCacheSave()
	end

	engine.stats.translated = countTableKeys(cache)
	for key in pairs(poolScope) do
		if cache[key] == nil then
			engine.stats.translated = engine.stats.translated + 1
		end
	end
	engine.cache = cache
	engine.pool = poolScope
	engine.cacheKey = cfg.target
	engine.adaptive = adaptive
	engine.concurrency = MAX_CONCURRENT_REQUESTS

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

	-- 翻译加载动效：待翻译文本上覆盖一层流动高亮（类似 Telegram 翻译中的效果）
	local FX_NAME = "__AIUITransFX"
	local fxByInst = {}
	local FLASH_NAME = "__AIUITransFlash"
	local flashByInst = {}

	local function fxModeOf()
		local mode = cfg.fxMode
		if mode ~= "shimmer" and mode ~= "glass" and mode ~= "off" then
			mode = cfg.translationFx == false and "off" or "shimmer"
		end
		return mode
	end

	local function isTextBoxFocused(inst)
		if inst:IsA("TextBox") then
			local ok, focused = pcall(function()
				return inst:IsFocused()
			end)
			return ok and focused == true
		end
		return false
	end

	local function releaseFx(inst, fade)
		if inst == nil then
			return
		end
		local entry = fxByInst[inst]
		if not entry then
			return
		end
		fxByInst[inst] = nil
		local frame = entry.frame
		if not frame or not frame.Parent then
			return
		end
		if fade and entry.mode ~= "glass" then
			local okTween, tween = pcall(function()
				return TweenService:Create(frame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					BackgroundTransparency = 1,
				})
			end)
			if okTween and tween then
				tween:Play()
			end
			task.delay(0.3, function()
				if frame.Parent then
					frame:Destroy()
				end
			end)
		else
			frame:Destroy()
		end
	end

	local function releaseAllFx()
		local list = {}
		for inst in pairs(fxByInst) do
			list[#list + 1] = inst
		end
		for _, inst in ipairs(list) do
			releaseFx(inst, false)
		end
		fxByInst = {}
		for inst, frame in pairs(flashByInst) do
			if frame and frame.Parent then
				frame:Destroy()
			end
			flashByInst[inst] = nil
		end
		flashByInst = {}
	end

	local function releaseFlash(inst)
		local frame = flashByInst[inst]
		flashByInst[inst] = nil
		if frame and frame.Parent then
			frame:Destroy()
		end
	end

	-- 翻译完成白闪：新译文写回时短暂盖一层白色并淡出
	local function playFlash(inst)
		if cfg.translationFlash == false or not engine.running or engine.paused or isTextBoxFocused(inst) then
			return
		end
		releaseFlash(inst)
		local okFrame, frame = pcall(Instance.new, "Frame")
		if not okFrame or not frame then
			return
		end
		frame.Name = FLASH_NAME
		frame.Size = UDim2.new(1, 0, 1, 0)
		frame.Position = UDim2.new(0, 0, 0, 0)
		frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		frame.BackgroundTransparency = 0.4
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.ZIndex = math.max(1, math.floor(tonumber(inst.ZIndex) or 1)) + 2
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 4)
		pcall(function()
			corner.Parent = frame
		end)
		local okParent = pcall(function()
			frame.Parent = inst
		end)
		if not okParent or not frame.Parent then
			frame:Destroy()
			return
		end
		flashByInst[inst] = frame
		local okTween, tween = pcall(function()
			return TweenService:Create(frame, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 1,
			})
		end)
		if okTween and tween then
			tween:Play()
		end
		task.delay(0.4, function()
			if flashByInst[inst] == frame then
				flashByInst[inst] = nil
			end
			if frame.Parent then
				frame:Destroy()
			end
		end)
		pcall(function()
			frame.Destroying:Connect(function()
				if flashByInst[inst] == frame then
					flashByInst[inst] = nil
				end
			end)
		end)
	end

	local function showFx(inst)
		local mode = fxModeOf()
		if mode == "off" or not engine.running or engine.paused or isTextBoxFocused(inst) then
			return
		end
		if fxByInst[inst] then
			return
		end
		local okFrame, frame = pcall(Instance.new, "Frame")
		if not okFrame or not frame then
			return
		end
		frame.Name = FX_NAME
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.ZIndex = math.max(1, math.floor(tonumber(inst.ZIndex) or 1)) + 1
		local gradient = Instance.new("UIGradient")
		local tweens = {}
		if mode == "glass" then
			local labelHeight = 22
			pcall(function()
				labelHeight = tonumber(inst.AbsoluteSize.Y) or labelHeight
			end)
			local radius = math.clamp(math.floor(labelHeight * 0.3), 6, 14)
			frame.Size = UDim2.new(1, 10, 1, 6)
			frame.Position = UDim2.new(0, -5, 0, -3)
			frame.BackgroundColor3 = Color3.fromRGB(226, 241, 255)
			frame.BackgroundTransparency = 0
			frame.ClipsDescendants = true
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, radius)
			pcall(function()
				corner.Parent = frame
			end)
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(255, 255, 255)
			stroke.Transparency = 0.28
			stroke.Thickness = 1.5
			pcall(function()
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Parent = frame
			end)
			local rim = Instance.new("Frame")
			rim.Name = "Rim"
			rim.Size = UDim2.new(1, -2, 1, -2)
			rim.Position = UDim2.new(0, 1, 0, 1)
			rim.BackgroundTransparency = 1
			rim.BorderSizePixel = 0
			rim.Active = false
			rim.ZIndex = frame.ZIndex + 1
			local rimCorner = Instance.new("UICorner")
			rimCorner.CornerRadius = UDim.new(0, math.max(2, radius - 1))
			pcall(function()
				rimCorner.Parent = rim
			end)
			local rimStroke = Instance.new("UIStroke")
			rimStroke.Color = Color3.fromRGB(255, 255, 255)
			rimStroke.Transparency = 0.62
			rimStroke.Thickness = 0.8
			pcall(function()
				rimStroke.Parent = rim
			end)
			pcall(function()
				rim.Parent = frame
			end)
			gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(196, 228, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
			})
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.76),
				NumberSequenceKeypoint.new(0.35, 0.92),
				NumberSequenceKeypoint.new(0.5, 0.86),
				NumberSequenceKeypoint.new(0.65, 0.92),
				NumberSequenceKeypoint.new(1, 0.76),
			})
			gradient.Rotation = 24
			gradient.Offset = Vector2.new(-1, 0)
			local okGradient = pcall(function()
				gradient.Parent = frame
			end)
			if not okGradient then
				frame:Destroy()
				return
			end
			local sheen = Instance.new("Frame")
			sheen.Name = "Sheen"
			sheen.Size = UDim2.new(0.32, 0, 1.8, 0)
			sheen.Position = UDim2.new(-0.5, 0, -0.4, 0)
			sheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			sheen.BackgroundTransparency = 0.7
			sheen.BorderSizePixel = 0
			sheen.Rotation = -20
			sheen.Active = false
			sheen.ZIndex = frame.ZIndex + 2
			local sheenGradient = Instance.new("UIGradient")
			sheenGradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			})
			pcall(function()
				sheenGradient.Parent = sheen
				sheen.Parent = frame
			end)
			local sheenTween = TweenService:Create(sheen, TweenInfo.new(2.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				Position = UDim2.new(1.2, 0, -0.4, 0),
			})
			sheenTween:Play()
			tweens[#tweens + 1] = sheenTween
			local function blob(size, position, target, duration, tint, transparency)
				local b = Instance.new("Frame")
				b.Size = UDim2.new(0, size, 0, size)
				b.Position = position
				b.BackgroundColor3 = tint or Color3.fromRGB(255, 255, 255)
				b.BackgroundTransparency = transparency or 0.78
				b.BorderSizePixel = 0
				b.Active = false
				b.ZIndex = frame.ZIndex + 1
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(1, 0)
				pcall(function()
					c.Parent = b
				end)
				pcall(function()
					b.Parent = frame
				end)
				local tw = TweenService:Create(b, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
					Position = target,
				})
				tw:Play()
				tweens[#tweens + 1] = tw
			end
			blob(12, UDim2.new(0.08, 0, 0.15, 0), UDim2.new(0.78, 0, 0.62, 0), 2.4)
			blob(7, UDim2.new(0.78, 0, 0.62, 0), UDim2.new(0.18, 0, 0.25, 0), 2.9, Color3.fromRGB(196, 228, 255), 0.8)
		else
			frame.Size = UDim2.new(1, 0, 1, 0)
			frame.Position = UDim2.new(0, 0, 0, 0)
			frame.BackgroundColor3 = Color3.fromRGB(62, 166, 255)
			frame.BackgroundTransparency = 0
			gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(62, 166, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(190, 230, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(62, 166, 255)),
			})
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.35, 1),
				NumberSequenceKeypoint.new(0.5, 0.4),
				NumberSequenceKeypoint.new(0.65, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			gradient.Offset = Vector2.new(-1, 0)
			local okGradient = pcall(function()
				gradient.Parent = frame
			end)
			if not okGradient then
				frame:Destroy()
				return
			end
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 4)
			pcall(function()
				corner.Parent = frame
			end)
		end

		local okParent = pcall(function()
			frame.Parent = inst
		end)
		if not okParent or not frame.Parent then
			frame:Destroy()
			return
		end

		local okTween, tween = pcall(function()
			if mode == "glass" then
				return TweenService:Create(gradient, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
					Offset = Vector2.new(1, 0),
				})
			end
			return TweenService:Create(gradient, TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false), {
				Offset = Vector2.new(1, 0),
			})
		end)
		if okTween and tween then
			tween:Play()
			tweens[#tweens + 1] = tween
		end

		fxByInst[inst] = { frame = frame, gradient = gradient, mode = mode, tweens = tweens }
		pcall(function()
			frame.Destroying:Connect(function()
				local current = fxByInst[inst]
				if current and current.frame == frame then
					fxByInst[inst] = nil
				end
			end)
		end)
	end

	local function isInitiallyVisible(inst)
		if cfg.onlyVisible == false or cfg.prefetchHidden == true then
			return true
		end
		local p = inst
		local depth = 0
		while p and depth < 24 do
			if p:IsA("GuiObject") and p.Visible == false then
				return false
			end
			if (p:IsA("ScreenGui") or p:IsA("SurfaceGui") or p:IsA("BillboardGui")) and p.Enabled == false then
				return false
			end
			if p:IsA("PlayerGui") or p:IsA("CoreGui") then
				break
			end
			p = p.Parent
			depth = depth + 1
		end
		return true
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
		if not isInitiallyVisible(inst) then
			return
		end
		tracked[inst] = true
		trackedList[#trackedList + 1] = inst
		trackedCount = trackedCount + 1
		engine.wakeScan = true
	end

	local function removeInstance(inst)
		releaseFx(inst, false)
		local connection = textSignals[inst]
		if connection then
			pcall(function()
				connection:Disconnect()
			end)
			textSignals[inst] = nil
			textSignalLast[inst] = nil
		end
		completionAnim[inst] = nil
		states[inst] = nil
		if tracked[inst] then
			tracked[inst] = nil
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
		ui.setStatus("未找到匹配的界面，请检查“仅扫描这些界面”", true)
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

	local function enqueue(key, hot, inst, prop, text)
		local retryAt = failedUntil[key]
		if retryAt and os.clock() < retryAt then
			return
		end
		if type(text) == "string" and text ~= "" and keyText[key] == nil then
			keyText[key] = text
		end
		if hot and inst then
			rememberHotTarget(key, inst, prop)
		end
		if pendingSet[key] or getCached(key) ~= nil or inflightKeys[key] then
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

	-- 翻译完成动效：贪吃蛇（逐字替换）/ 打字机（逐字 + 光标）/ 淡入
	local function completionModeOf()
		local mode = cfg.completionFx
		if mode ~= "snake" and mode ~= "typewriter" and mode ~= "fade" and mode ~= "off" then
			mode = "snake"
		end
		return mode
	end

	local function utf8CharCount(text)
		local ok, length = pcall(utf8.len, text)
		if ok and length then
			return length
		end
		return #text
	end

	local function utf8Prefix(text, count)
		if count <= 0 then
			return ""
		end
		if count >= #text then
			return text
		end
		local ok, length = pcall(utf8.len, text)
		if ok and length then
			local offset = utf8.offset(text, count + 1)
			if offset then
				return text:sub(1, offset - 1)
			end
		end
		return text:sub(1, count)
	end

	local function canAnimateCompletion(inst, newText, mode)
		if mode == "off" then
			return false
		end
		if not (inst:IsA("TextLabel") or inst:IsA("TextButton")) then
			return false
		end
		if isTextBoxFocused(inst) then
			return false
		end
		if newText:find("<", 1, true) or newText:find("\n", 1, true) then
			return false
		end
		local length = #newText
		if length < 2 or length > 240 then
			return false
		end
		if mode == "fade" and not inst.TextTransparency then
			return false
		end
		if mode == "typewriter" and length > 160 then
			return false
		end
		local size = inst.AbsoluteSize
		if size and (size.X < 1 or size.Y < 1) then
			return false
		end
		return true
	end

	local function writeCompletionText(inst, prop, text)
		engine.writing = inst
		local ok = pcall(function()
			inst[prop] = text
		end)
		engine.writing = nil
		return ok
	end

	local function readCompletionText(inst, prop)
		local ok, value = pcall(function()
			return inst[prop]
		end)
		if ok and type(value) == "string" then
			return value
		end
		return nil
	end

	local function runCompletionAnimation(inst, prop, lead, translated, tail, newText, token, mode)
		if completionAnim[inst] ~= token then
			return false
		end
		if mode == "fade" then
			if not writeCompletionText(inst, prop, newText) then
				return false
			end
			local okRead, originalTransparency = pcall(function()
				return inst.TextTransparency
			end)
			if okRead and type(originalTransparency) == "number" then
				pcall(function()
					inst.TextTransparency = math.max(originalTransparency, 0.85)
				end)
				local okTween, tween = pcall(function()
					return TweenService:Create(inst, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						TextTransparency = originalTransparency,
					})
				end)
				if okTween and tween then
					tween:Play()
				else
					pcall(function()
						inst.TextTransparency = originalTransparency
					end)
				end
			end
			if completionAnim[inst] == token then
				playFlash(inst)
			end
			return true
		end

		local chars = utf8CharCount(translated)
		if chars <= 0 then
			return false
		end
		local interval
		local chunk
		if mode == "typewriter" then
			interval = 0.018
			chunk = math.max(1, math.ceil(chars / math.min(chars, 48)))
		else
			interval = 0.012
			chunk = math.max(1, math.ceil(chars / math.min(chars, 28)))
		end
		local shown = 0
		local lastText = nil
		while shown < chars do
			if completionAnim[inst] ~= token or not engine.running then
				return false
			end
			if not inst.Parent then
				return false
			end
			if lastText ~= nil and readCompletionText(inst, prop) ~= lastText then
				return false
			end
			shown = math.min(chars, shown + chunk)
			local body = utf8Prefix(translated, shown)
			local text = lead .. body .. tail
			if mode == "typewriter" then
				text = lead .. body .. "▌" .. tail
			end
			if not writeCompletionText(inst, prop, text) then
				return false
			end
			lastText = text
			if shown < chars then
				task.wait(interval)
			end
		end
		if completionAnim[inst] ~= token or not engine.running or not inst.Parent then
			return false
		end
		if readCompletionText(inst, prop) ~= lastText then
			return false
		end
		if not writeCompletionText(inst, prop, newText) then
			return false
		end
		playFlash(inst)
		return true
	end

	-- 返回：lead, core, tail, 旧归一化, 旧数字, 新归一化, 新数字, 新颜色, 新换行, 额外占位符
	local function prepare(cur)
		local lead, core, tail = splitSpace(cur)
		if core == "" then
			return nil
		end
		local oldNorm, oldNums = normalizeNumbers(core)
		local newNorm, newNums, newColors, newBreaks, newExtras = normalizeDynamic(core)
		return lead, core, tail, oldNorm, oldNums, newNorm, newNums, newColors, newBreaks, newExtras
	end

	local function process(inst, prop, cur, hot)
		if completionAnim[inst] then
			return false
		end
		-- 未变化的文本直接跳过，避免每次全量扫描都做占位符归一化
		local state = states[inst]
		if state and state.applied == cur then
			releaseFx(inst, true)
			return false
		end
		local wrote = false
		local lead, core, tail, oldNorm, oldNums, newNorm, newNums, newColors, newBreaks, newExtras = prepare(cur)
		if not lead then
			releaseFx(inst, false)
			return
		end
		if isIconLabel(inst, core) then
			releaseFx(inst, false)
			return
		end

		if not state or state.origCore ~= core then
			state = { origCore = core, orig = cur, reverts = 0 }
			states[inst] = state
		end

		local translated = nil
		local templateKey = newNorm
		if type(cfg.glossary) == "table" and type(cfg.glossary[core]) == "string" then
			translated = cfg.glossary[core]
		else
			local template = getCached(newNorm)
			if template ~= nil then
				translated = fillTranslation(template, newNums, newColors, newBreaks, newExtras)
			else
				local oldTemplate = getCached(oldNorm)
				if oldTemplate ~= nil then
					templateKey = oldNorm
					translated = fillTranslation(oldTemplate, oldNums)
				end
			end
		end

		if translated ~= nil then
			releaseFx(inst, true)
			local freshAt = freshUntil[templateKey]
			local isFresh = freshAt ~= nil and os.clock() <= freshAt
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
			local completionMode = completionModeOf()
			if newText ~= cur and activeCompletionCount < MAX_COMPLETION_ANIMATIONS and canAnimateCompletion(inst, newText, completionMode) then
				local token = {}
				completionAnim[inst] = token
				activeCompletionCount = activeCompletionCount + 1
				state.orig = cur
				state.applied = newText
				state.appliedTrans = translated
				state.lastApply = os.clock()
				if not isFresh then
					engine.stats.cacheHits = engine.stats.cacheHits + 1
				end
				task.spawn(function()
					local okRun, completed = pcall(runCompletionAnimation, inst, prop, lead, translated, tail, newText, token, completionMode)
					activeCompletionCount = math.max(0, activeCompletionCount - 1)
					if completionAnim[inst] == token then
						completionAnim[inst] = nil
					end
					if not okRun or not completed then
						return
					end
				end)
				return true
			end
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
			-- 新译文和缓存命中的译文都闪白
			playFlash(inst)
			if not isFresh then
				engine.stats.cacheHits = engine.stats.cacheHits + 1
			end

			state.orig = cur
			state.applied = newText
			state.appliedTrans = translated
			state.lastApply = os.clock()
		else
			if shouldTranslate(core, cfg.target) then
				local retryAt = failedUntil[newNorm] or (oldNorm and failedUntil[oldNorm])
				if retryAt and os.clock() < retryAt then
					releaseFx(inst, false)
				else
					if retryAt then
						failedUntil[newNorm] = nil
						if oldNorm then
							failedUntil[oldNorm] = nil
						end
					end
					showFx(inst)
					enqueue(newNorm, hot, inst, prop, core)
				end
			else
				releaseFx(inst, false)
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
		budget.nodes = (budget.nodes or 0) + 1
		-- 不限制中间节点类型：部分游戏把界面挂在 LocalScript / ModuleScript 下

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
						task.wait()
						budget.started = os.clock()
						if not engine.running or engine.paused then
							return
						end
					end
				end
			end
		end

		if budget.nodes >= 400 or os.clock() - budget.started >= 0.004 then
			budget.nodes = 0
			budget.writes = 0
			task.wait()
			budget.started = os.clock()
			if not engine.running or engine.paused then
				return
			end
		end

		for _, child in ipairs(node:GetChildren()) do
			scanNode(child, budget, false)
		end
	end

	local function scanOnce()
		local budget = { nodes = 0, writes = 0, started = os.clock() }
		for _, root in ipairs(scanRoots) do
			if not engine.running or engine.paused then
				break
			end
			scanNode(root, budget, true)
		end
	end

	local PREFETCH_QUEUE_LIMIT = 4
	local PREFETCH_CHECK_LIMIT = 150

	local function prefetchOnce()
		if not engine.running or engine.paused or cfg.prefetchHidden ~= true then
			return
		end
		if #pending > 0 or #hotPending > 0 or #singlePending > 0 or engine.activeRequests > 0 then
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
							and getCached(newNorm) == nil and getCached(oldNorm) == nil
							and shouldTranslate(core, cfg.target)
							and not pendingSet[newNorm] and not inflightKeys[newNorm]
							and not isVisibleNow(inst) then
							enqueue(newNorm, false, nil, nil, core)
							queued = queued + 1
						end
					end
				end
			end
		end
	end

	local function prefetchLoop()
		while engine.running do
			task.wait(5)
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
			if getCached(key) ~= nil then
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

	local function claimSingle()
		for i = 1, #singlePending do
			local key = table.remove(singlePending, i)
			if getCached(key) == nil and not inflightKeys[key] then
				pendingSet[key] = nil
				inflightKeys[key] = true
				return { key }
			end
			pendingSet[key] = nil
		end
		return nil
	end

	local function requeueBatch(batch, isHot)
		for _, key in ipairs(batch) do
			inflightKeys[key] = nil
			if getCached(key) == nil and not pendingSet[key] then
				pendingSet[key] = true
				if singleOnly[key] then
					singlePending[#singlePending + 1] = key
				elseif isHot then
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
		engine.pendingCount = #pending + #hotPending + #singlePending

		local function buildPreview()
			local preview = {}
			local total = #hotPending + #pending + #singlePending
			local function add(key)
				local text = keyText[key] or key
				text = tostring(text):gsub("%s+", " ")
				if #text > 16 then
					text = text:sub(1, 16) .. "…"
				end
				preview[#preview + 1] = text
			end
			for _, key in ipairs(hotPending) do
				if #preview < 2 then
					add(key)
				end
			end
			for _, key in ipairs(pending) do
				if #preview < 2 then
					add(key)
				end
			end
			for _, key in ipairs(singlePending) do
				if #preview < 2 then
					add(key)
				end
			end
			for key in pairs(inflightKeys) do
				total = total + 1
				if #preview < 2 then
					add(key)
				end
			end
			if #preview == 0 then
				return engine.paused and "已暂停" or "空闲"
			end
			local more = total - #preview
			return "正在翻译：" .. table.concat(preview, " | ") .. (more > 0 and (" (+" .. more .. ")") or "")
		end

		local parts = { ("已监控 %d"):format(trackedCount) }
		if #hotPending > 0 then
			parts[#parts + 1] = ("热 %d"):format(#hotPending)
		end
		if #pending > 0 then
			parts[#parts + 1] = ("待处理 %d"):format(#pending)
		end
		if engine.activeRequests > 0 then
			parts[#parts + 1] = ("请求中 %d/%d"):format(engine.activeRequests, adaptive.limit)
		end
		if engine.paused then
			parts[#parts + 1] = "已暂停"
		end
		local message = table.concat(parts, " · ")
		engine.statusText = redact(message, cfg.apiKey)
		ui.setStatus(redact(message, cfg.apiKey), engine.lastError ~= nil)
		if ui.setError then
			ui.setError(redact(engine.lastError or "无", cfg.apiKey))
		end
		local previewText = buildPreview()
		engine.previewText = previewText
		if ui.setPreview then
			ui.setPreview(previewText)
		end
		if ui.setStats then
			local lookups = engine.stats.cacheHits + engine.stats.aiKeys
			local hitRate = lookups > 0 and math.floor(engine.stats.cacheHits * 100 / lookups + 0.5) or 0
			local avgMs = engine.stats.requests > 0 and math.floor(engine.stats.totalMs / engine.stats.requests) or 0
			local cacheMessage = ("命中率 %d%% · 缓存 %d / AI %d · 已译 %d"):format(
				hitRate,
				engine.stats.cacheHits,
				engine.stats.aiKeys,
				engine.stats.translated
			)
			local requestMessage = ("请求 %d · 热 %d / 普通 %d · 平均 %dms"):format(
				engine.stats.requests,
				engine.stats.hotRequests,
				engine.stats.bulkRequests,
				avgMs
			)
			local perfMessage = ("并发 %d/%d · 批量 %d · 错误 %d · 重试 %d · 热命中 %d"):format(
				adaptive.limit,
				MAX_CONCURRENT_REQUESTS,
				adaptive.batch,
				engine.stats.errors,
				engine.stats.invalidRetries,
				engine.stats.hotHits
			)
			engine.statsText = table.concat({ cacheMessage, requestMessage, perfMessage }, " | ")
			ui.setStats(redact(cacheMessage, cfg.apiKey), redact(requestMessage, cfg.apiKey), redact(perfMessage, cfg.apiKey))
		end
	end

	local function scanLoop()
		local lastSweep = 0
		local lastScanAt = 0
		local MIN_SCAN_INTERVAL = 0.35
		local sweepInterval = math.max(5, cfg.pollInterval * 20)
		while engine.running do
			if not engine.paused then
				local now = os.clock()
				if (engine.wakeScan or now - lastSweep >= sweepInterval) and now - lastScanAt >= MIN_SCAN_INTERVAL then
					engine.wakeScan = false
					lastSweep = now
					lastScanAt = now
					local ok, err = pcall(scanOnce)
					if not ok then
						reportError("扫描出错：" .. tostring(err))
					end
					refreshStatus()
				end
			end
			task.wait(0.05)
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
			if engine.activeRequests >= adaptive.limit then
				continue
			end

			local batch = nil
			local isHot = false
			local singleBatch = claimSingle()
			if singleBatch then
				batch = singleBatch
			elseif #hotPending > 0 then
				batch, hotPending = claimQueue(hotPending, HOT_BATCH_MAX, HOT_MAX_CHARS)
				isHot = true
			elseif #pending > 0 and engine.activeBulk < math.max(1, adaptive.limit - 1) then
				batch, pending = claimQueue(pending, adaptive.batch, cfg.maxChars)
			end
			if not batch or #batch == 0 then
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

			local plainBatch = nil
			for _, key in ipairs(batch) do
				if (invalidRetries[key] or 0) >= 1 then
					if not plainBatch then
						plainBatch = {}
					end
					plainBatch[key] = true
				end
			end
			local requestStartedAt = os.clock()
			local okCall, first, second, third = pcall(translateBatch, providers, cfg, batch, plainBatch)
			local elapsedMs = math.max(0, (os.clock() - requestStartedAt) * 1000)
			engine.stats.totalMs = engine.stats.totalMs + elapsedMs
			engine.stats.lastMs = elapsedMs
			local map = nil
			local err = nil
			local bad = nil
			if okCall then
				map = first
				err = second
				bad = third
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
					local ordered = {}
					for _, key in ipairs(batch) do
						ordered[#ordered + 1] = key
					end
					table.sort(ordered, function(a, b)
						return #a < #b
					end)
					for index, key in ipairs(ordered) do
						inflightKeys[key] = nil
						hotSet[key] = nil
						local translatedValue = map[key]
						if type(translatedValue) == "string" then
							if getCached(key) == nil then
								engine.stats.translated = engine.stats.translated + 1
								engine.stats.aiKeys = engine.stats.aiKeys + 1
							end
							cache[key] = translatedValue
							poolScope[key] = translatedValue
							hotCache[key] = translatedValue
							serverDirty = true
							poolDirty = true
							freshUntil[key] = os.clock() + 5
							keyText[key] = nil
							singleOnly[key] = nil
							invalidRetries[key] = nil
							failedUntil[key] = nil
						elseif bad and bad[key] then
							local attempts = invalidRetries[key] or 0
							if attempts < 2 then
								invalidRetries[key] = attempts + 1
								engine.stats.invalidRetries = engine.stats.invalidRetries + 1
								if getCached(key) == nil and not pendingSet[key] and not inflightKeys[key] then
									singleOnly[key] = true
									pendingSet[key] = true
									singlePending[#singlePending + 1] = key
								end
							else
								-- 不把失败结果写成原文；冷却后重新尝试
								failedUntil[key] = os.clock() + FAILED_RETRY_SECONDS
								singleOnly[key] = nil
								invalidRetries[key] = nil
								keyText[key] = nil
							end
						else
							-- 返回中没有这一项，同样视为失败，不写缓存
							failedUntil[key] = os.clock() + FAILED_RETRY_SECONDS
							singleOnly[key] = nil
							invalidRetries[key] = nil
							keyText[key] = nil
						end
						if index % 4 == 0 then
							engine.wakeScan = true
							task.wait()
						end
					end
					local nowClock = os.clock()
					for freshKey, freshExpire in pairs(freshUntil) do
						if nowClock > freshExpire then
							freshUntil[freshKey] = nil
						end
					end
					engine.failCount = 0
					engine.nextTryAt = 0
					engine.lastError = nil
					if cfg.adaptive ~= false then
						if elapsedMs > 10000 then
							adaptive.batch = math.max(1, math.floor(adaptive.batch * 0.7))
							adaptive.limit = math.max(1, adaptive.limit - 1)
							adaptive.streak = 0
						elseif elapsedMs < 2500 then
							adaptive.streak = adaptive.streak + 1
							if adaptive.streak >= 3 then
								adaptive.batch = math.min(cfg.maxBatch, adaptive.batch + 2)
								if adaptive.limit < MAX_CONCURRENT_REQUESTS then
									adaptive.limit = adaptive.limit + 1
								end
								adaptive.streak = 0
							end
						else
							adaptive.streak = 0
						end
					end
					applyHotTargets(batch)
					engine.wakeScan = true
					saveServerNow()
					scheduleCacheSave()
				else
					requeueBatch(batch, isHot)
					engine.failCount = engine.failCount + 1
					engine.stats.errors = engine.stats.errors + 1
					if cfg.adaptive ~= false then
						adaptive.limit = math.max(1, math.floor(adaptive.limit / 2))
						adaptive.batch = math.max(1, math.floor(adaptive.batch / 2))
						adaptive.streak = 0
					end
					local waitSeconds = math.min(60, 3 * (2 ^ math.min(engine.failCount - 1, 5)))
					waitSeconds = waitSeconds + math.random() * math.min(2, waitSeconds * 0.25)
					engine.nextTryAt = os.clock() + waitSeconds
					reportError(err or "AI 请求失败")
				end
				refreshStatus()
			end
		end
	end

	local function restoreTexts(forceRestore)
		for inst, state in pairs(states) do
			if inst.Parent ~= nil and state.applied and state.orig then
				local prop = getTextProp(inst)
				if prop then
					local ok, current = pcall(function()
						return inst[prop]
					end)
					if ok and (current == state.applied or (forceRestore and forceRestore[inst])) then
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
		local activeCompletion = {}
		for inst in pairs(completionAnim) do
			activeCompletion[inst] = true
		end
		completionAnim = {}
		activeCompletionCount = 0
		if restore then
			restoreTexts(activeCompletion)
		end
		releaseAllFx()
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
		singlePending = {}
		singleOnly = {}
		invalidRetries = {}
		failedUntil = {}
		freshUntil = {}
		keyText = {}
		saveCacheNow()
		engine.statusText = "已停止"
		engine.previewText = "未启动"
		engine.statsText = "未启动"
		ui.setStatus("已停止", false)
		if ui.setPreview then
			ui.setPreview("未启动")
		end
		if ui.setStats then
			ui.setStats("未启动", "未启动", "未启动")
		end
		if ui.setError then
			ui.setError("无")
		end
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

	ui.setStatus("正在扫描界面", false)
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

	-- 效果开关即时生效，不必停止再启动翻译
	function engine.setEffectOptions(options)
		if type(options) ~= "table" then
			return
		end
		if options.fxMode ~= nil then
			cfg.fxMode = options.fxMode
		end
		if options.translationFx ~= nil then
			cfg.translationFx = options.translationFx == true
		end
		if options.translationFlash ~= nil then
			cfg.translationFlash = options.translationFlash == true
		end
		if options.completionFx ~= nil then
			cfg.completionFx = options.completionFx
		end
	end

	-- 在已翻译的界面文字里搜索译文；可同时高亮匹配项
	function engine.searchTranslated(query, highlight)
		local needle = trim(tostring(query or "")):lower()
		if needle == "" then
			return {}
		end
		local matches = {}
		for inst, state in pairs(states) do
			if inst.Parent ~= nil and type(state.appliedTrans) == "string" and state.appliedTrans ~= "" then
				local translation = state.appliedTrans
				if translation:lower():find(needle, 1, true) then
					local source = type(state.orig) == "string" and state.orig or tostring(state.origCore or "")
					matches[#matches + 1] = {
						inst = inst,
						source = trim(source),
						translation = translation,
					}
				end
			end
		end
		table.sort(matches, function(a, b)
			if #a.translation == #b.translation then
				return a.source < b.source
			end
			return #a.translation < #b.translation
		end)
		if highlight ~= false then
			local flashed = 0
			for _, match in ipairs(matches) do
				if flashed >= 24 then
					break
				end
				if match.inst.Parent ~= nil and isVisibleNow(match.inst) then
					playFlash(match.inst)
					flashed = flashed + 1
				end
			end
		end
		return matches
	end

	local function isBackpackContext(inst)
		local parent = inst and inst.Parent
		local depth = 0
		while parent and depth < 8 do
			local parentName = tostring(parent.Name):lower()
			if parentName:find("backpack", 1, true) or parentName:find("inventory", 1, true)
				or parentName:find("item", 1, true) or parentName:find("shop", 1, true)
				or parentName:find("store", 1, true) or parentName:find("背包", 1, true)
				or parentName:find("物品", 1, true) or parentName:find("道具", 1, true)
				or parentName:find("库存", 1, true) or parentName:find("商店", 1, true)
				or parentName:find("仓库", 1, true) then
				return true
			end
			parent = parent.Parent
			depth = depth + 1
		end
		return false
	end

	local function searchBoxScore(box)
		if not box or not box:IsA("TextBox") then
			return 0
		end
		if ui.gui and (box == ui.gui or box:IsDescendantOf(ui.gui)) then
			return 0
		end
		local score = 0
		local name = tostring(box.Name):lower()
		local placeholder = tostring(box.PlaceholderText or ""):lower()
		if name:find("search", 1, true) or placeholder:find("search", 1, true)
			or name:find("find", 1, true) or placeholder:find("find", 1, true)
			or name:find("filter", 1, true) or placeholder:find("filter", 1, true)
			or name:find("query", 1, true) or placeholder:find("query", 1, true)
			or name:find("搜索", 1, true) or placeholder:find("搜索", 1, true)
			or name:find("查找", 1, true) or placeholder:find("查找", 1, true)
			or name:find("筛选", 1, true) or placeholder:find("筛选", 1, true)
			or name:find("查询", 1, true) or placeholder:find("查询", 1, true) then
			score = score + 10
		end
		if isBackpackContext(box) then
			score = score + 5
		end
		return score
	end

	local function findGameSearchBox()
		local playerGui = localPlayer:FindFirstChild("PlayerGui")
		if not playerGui then
			return nil
		end
		local best = nil
		local bestScore = 0
		for _, descendant in ipairs(playerGui:GetDescendants()) do
			if descendant:IsA("TextBox") and isVisibleNow(descendant) then
				local score = searchBoxScore(descendant)
				if score > bestScore then
					best = descendant
					bestScore = score
				end
			end
		end
		return best
	end

	-- 反向找原文并填入游戏自带的搜索框；找不到搜索框时高亮匹配项
	function engine.fillGameSearch(query)
		local needle = trim(tostring(query or ""))
		if needle == "" then
			return false, ""
		end
		local matches = engine.searchTranslated(needle, true)
		local source = ""
		if #matches > 0 then
			source = trim(matches[1].source or "")
		end
		if source == "" then
			local lower = needle:lower()
			for key, translation in pairs(cache) do
				if type(key) == "string" and type(translation) == "string" and translation:lower():find(lower, 1, true) then
					source = key
					break
				end
			end
		end
		if source == "" then
			local lower = needle:lower()
			for key, translation in pairs(poolScope) do
				if type(key) == "string" and type(translation) == "string" and translation:lower():find(lower, 1, true) then
					source = key
					break
				end
			end
		end
		local box = findGameSearchBox()
		if not box or source == "" then
			return false, source
		end
		local ok = pcall(function()
			box.Text = source
		end)
		return ok, source
	end

	-- 自动搜索桥：在游戏搜索框输入译名后，自动换回原文触发游戏自身搜索
	if cfg.autoSearchBridge ~= false then
		local bridgeHooks = {}
		local bridgeDebounce = {}
		local bridgeIgnore = {}

		local function stripSearchText(text)
			local value = tostring(text or ""):gsub("<[^>]+>", " ")
			return trim(value)
		end

		local function originalForSearch(query)
			local needle = trim(tostring(query or ""))
			if needle == "" then
				return nil
			end
			local matches = engine.searchTranslated(needle, false)
			local contextSource = nil
			local anySource = nil
			local exactSource = nil
			for _, match in ipairs(matches) do
				local source = stripSearchText(match.source)
				if source ~= "" then
					if not anySource then
						anySource = source
					end
					if not contextSource and isBackpackContext(match.inst) then
						contextSource = source
					end
					if match.translation:lower() == needle:lower() then
						exactSource = source
						break
					end
				end
			end
			if exactSource then
				return exactSource
			end
			if contextSource then
				return contextSource
			end
			if anySource then
				return anySource
			end
			local lower = needle:lower()
			for key, translation in pairs(cache) do
				if type(key) == "string" and type(translation) == "string" and translation:lower():find(lower, 1, true) then
					return stripSearchText(key)
				end
			end
			for key, translation in pairs(poolScope) do
				if type(key) == "string" and type(translation) == "string" and translation:lower():find(lower, 1, true) then
					return stripSearchText(key)
				end
			end
			return nil
		end

		local function onSearchBoxChanged(box, force)
			if not engine.running or engine.paused or cfg.autoSearchBridge == false then
				return
			end
			local expect = bridgeIgnore[box]
			if expect ~= nil then
				if tostring(box.Text or "") == expect then
					return
				end
				bridgeIgnore[box] = nil
			end
			if (not force and not box:IsFocused()) or searchBoxScore(box) <= 0 then
				return
			end
			local token = {}
			bridgeDebounce[box] = token
			task.delay(0.12, function()
				if bridgeDebounce[box] ~= token or not engine.running or engine.paused then
					return
				end
				bridgeDebounce[box] = nil
				if not box.Parent then
					return
				end
				if not force and not box:IsFocused() then
					return
				end
				local query = trim(tostring(box.Text or ""))
				if query == "" then
					return
				end
				local source = originalForSearch(query)
				if not source or source == query then
					return
				end
				bridgeIgnore[box] = source
				engine.writing = box
				pcall(function()
					box.Text = source
				end)
				engine.writing = nil
			end)
		end

		local function hookSearchBox(box)
			if not box:IsA("TextBox") or bridgeHooks[box] then
				return
			end
			if ui.gui and (box == ui.gui or box:IsDescendantOf(ui.gui)) then
				return
			end
			bridgeHooks[box] = true
			local ok, connection = pcall(function()
				return box:GetPropertyChangedSignal("Text"):Connect(function()
					onSearchBoxChanged(box)
				end)
			end)
			if ok and connection then
				connections[#connections + 1] = connection
			end
			local okFocus, focusConnection = pcall(function()
				return box.FocusLost:Connect(function()
					onSearchBoxChanged(box, true)
				end)
			end)
			if okFocus and focusConnection then
				connections[#connections + 1] = focusConnection
			end
		end

		local playerGui = localPlayer:FindFirstChild("PlayerGui")
		if playerGui then
			for _, descendant in ipairs(playerGui:GetDescendants()) do
				if descendant:IsA("TextBox") then
					hookSearchBox(descendant)
				end
			end
			local ok, connection = pcall(function()
				return playerGui.DescendantAdded:Connect(function(inst)
					if inst:IsA("TextBox") then
						hookSearchBox(inst)
					end
				end)
			end)
			if ok and connection then
				connections[#connections + 1] = connection
			end
		end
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
	Accent = Color3.fromHex("#3B82F6"),
	Neutral = Color3.fromHex("#2A2D33"),
	Danger = Color3.fromHex("#A94442"),
	Muted = Color3.fromHex("#8B929C"),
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
	warn("[界面翻译] WindUI 加载失败：" .. tostring(windLib))
	return "WindUI load failed"
end
local WindUI = windLib

local Window = WindUI:CreateWindow({
	Title = "界面翻译",
	Icon = "bird",
	Folder = "AITranslator",
	Size = UDim2.fromOffset(560, 464),
	Theme = "Dark",
	Transparent = true,
	SideBarWidth = 110,
	HideSearchBar = true,
	OpenButton = {
		Title = "翻译",
		Enabled = true,
		Draggable = true,
		Scale = 0.6,
		CornerRadius = UDim.new(1, 0),
	},
})
if not Window then
	warn("[界面翻译] WindUI 窗口创建失败（可能已有其他 WindUI 窗口）。")
	return "WindUI window failed"
end

Window:Tag({
	Title = "翻译",
	Icon = "check",
	Color = Color3.fromHex("#1c1c1c"),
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

local function sanitizeProfileName(value)
	local s = tostring(value or "")
	s = s:gsub("[\r\n\t]+", " ")
	s = trim(s)
	if #s > 40 then
		local cut = 40
		while cut > 1 do
			local nextByte = string.byte(s, cut + 1)
			if nextByte == nil or nextByte < 128 or nextByte >= 192 then
				break
			end
			cut = cut - 1
		end
		s = s:sub(1, cut)
	end
	return s
end

local function parseProviderProfiles(raw)
	local result = {}
	if type(raw) ~= "table" then
		return result
	end
	for name, profile in pairs(raw) do
		if type(name) == "string" and type(profile) == "table" then
			local cleanName = sanitizeProfileName(name)
			if cleanName ~= "" then
				local provider = profile.provider
				if provider ~= "baidu" and provider ~= "baidu_llm" and provider ~= "bing" then
					provider = "openai"
				end
				result[cleanName] = {
					provider = provider,
					endpoint = type(profile.endpoint) == "string" and trim(profile.endpoint) or "",
					model = type(profile.model) == "string" and trim(profile.model) or "",
					apiKey = type(profile.apiKey) == "string" and trim(profile.apiKey) or "",
					baiduAppId = type(profile.baiduAppId) == "string" and trim(profile.baiduAppId) or "",
				}
			end
		end
	end
	return result
end

local cfg = {
	apiKey = "",
	provider = "openai",
	baiduAppId = "",
	providerProfiles = {},
	activeProfile = "",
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
	concurrency = 3,
	debug = false,
	prefetchHidden = false,
	translationFx = true,
	fxMode = "shimmer",
	translationFlash = true,
	completionFx = "snake",
	autoSearchBridge = true,
	adaptive = true,
	glossaryText = "",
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
	if savedConfig.concurrency ~= nil then
		cfg.concurrency = clampNumber(savedConfig.concurrency, 3, 1, 8)
	end
	if type(savedConfig.debug) == "boolean" then
		cfg.debug = savedConfig.debug
	end
	if type(savedConfig.prefetchHidden) == "boolean" then
		cfg.prefetchHidden = savedConfig.prefetchHidden
	end
	if type(savedConfig.translationFx) == "boolean" then
		cfg.translationFx = savedConfig.translationFx
	end
	if type(savedConfig.translationFlash) == "boolean" then
		cfg.translationFlash = savedConfig.translationFlash
	end
	if type(savedConfig.completionFx) == "string" and (savedConfig.completionFx == "snake" or savedConfig.completionFx == "typewriter" or savedConfig.completionFx == "fade" or savedConfig.completionFx == "off") then
		cfg.completionFx = savedConfig.completionFx
	end
	if type(savedConfig.provider) == "string" and (savedConfig.provider == "openai" or savedConfig.provider == "baidu" or savedConfig.provider == "baidu_llm" or savedConfig.provider == "bing") then
		cfg.provider = savedConfig.provider
	end
	if type(savedConfig.baiduAppId) == "string" then
		cfg.baiduAppId = savedConfig.baiduAppId
	end
	if savedConfig.providerProfiles ~= nil then
		cfg.providerProfiles = parseProviderProfiles(savedConfig.providerProfiles)
	end
	if type(savedConfig.activeProfile) == "string" then
		cfg.activeProfile = sanitizeProfileName(savedConfig.activeProfile)
	end
	if cfg.activeProfile ~= "" and cfg.providerProfiles[cfg.activeProfile] == nil then
		cfg.activeProfile = ""
	end
	if type(savedConfig.glossaryText) == "string" then
		cfg.glossaryText = savedConfig.glossaryText
	end
	if type(savedConfig.adaptive) == "boolean" then
		cfg.adaptive = savedConfig.adaptive
	end
	if type(savedConfig.fxMode) == "string" and (savedConfig.fxMode == "shimmer" or savedConfig.fxMode == "glass" or savedConfig.fxMode == "off") then
		cfg.fxMode = savedConfig.fxMode
	elseif savedConfig.translationFx == false then
		cfg.fxMode = "off"
	end
end

-- 执行前传入的 __AIUITranslatorConfig 优先级高于已保存配置
cfg.apiKey = autoString("apiKey", cfg.apiKey)
cfg.provider = autoString("provider", cfg.provider)
cfg.baiduAppId = autoString("baiduAppId", cfg.baiduAppId)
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
cfg.concurrency = autoNumber("concurrency", cfg.concurrency, 1, 8)
cfg.debug = autoBool("debug", cfg.debug)
cfg.prefetchHidden = autoBool("prefetchHidden", cfg.prefetchHidden)
cfg.translationFx = autoBool("translationFx", cfg.translationFx)
cfg.fxMode = autoString("fxMode", cfg.fxMode)
if cfg.fxMode ~= "shimmer" and cfg.fxMode ~= "glass" and cfg.fxMode ~= "off" then
	cfg.fxMode = cfg.translationFx == false and "off" or "shimmer"
elseif AUTO and AUTO.translationFx == false and cfg.fxMode == "shimmer" then
	cfg.fxMode = "off"
end
cfg.translationFlash = autoBool("translationFlash", cfg.translationFlash)
cfg.autoSearchBridge = autoBool("autoSearchBridge", cfg.autoSearchBridge)
if AUTO and type(AUTO.completionFx) == "string" and (AUTO.completionFx == "snake" or AUTO.completionFx == "typewriter" or AUTO.completionFx == "fade" or AUTO.completionFx == "off") then
	cfg.completionFx = AUTO.completionFx
end
cfg.adaptive = autoBool("adaptive", cfg.adaptive)
cfg.glossaryText = autoString("glossaryText", cfg.glossaryText)
if AUTO and type(AUTO.providerProfiles) == "table" then
	cfg.providerProfiles = parseProviderProfiles(AUTO.providerProfiles)
	cfg.activeProfile = sanitizeProfileName(autoString("activeProfile", cfg.activeProfile))
	if cfg.activeProfile ~= "" and cfg.providerProfiles[cfg.activeProfile] == nil then
		cfg.activeProfile = ""
	end
end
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
local providerDropdown = nil
local baiduAppIdInput = nil
local profileDropdown = nil
local profileNameInput = nil
local selectedProfile = ""
local applyingProfile = false
local refreshProviderProfiles = nil
local applyProviderProfile = nil
local saveProviderProfile = nil
local deleteProviderProfile = nil
local glossaryInput = nil
local scopeInput = nil
local prefetchToggle = nil
local fxModeDropdown = nil
local completionFxDropdown = nil
local adaptiveToggle = nil
local flashToggle = nil
local worldGuiToggle = nil
local otherScriptsToggle = nil
local coreGuiToggle = nil
local concurrencyInput = nil

local currentEngine = nil
local enabledToggle = nil
local statusControl = nil
local cacheStatsControl = nil
local requestStatsControl = nil
local perfStatsControl = nil
local errorControl = nil
local previewControl = nil
local searchInput = nil
local searchResultControl = nil
local searchBridgeToggle = nil
local searchQuery = ""
local applyingToggle = false
local lastStatusText = ""
local lastCacheStatsText = ""
local lastRequestStatsText = ""
local lastPerfStatsText = ""
local lastErrorText = ""
local lastPreviewText = ""
local lastSearchResultText = ""
local lastErrorNotifyAt = 0
local shutdown

local function notify(title, content, icon, duration)
	-- 不弹窗、不发通知：状态和错误只显示在面板的状态栏
	return nil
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
			notify("界面翻译", message:sub(1, 160), "alert-circle", 4)
		end
	end
end

local function setPreview(message)
	message = tostring(message or ""):gsub("[\r\n]+", " | ")
	if #message > 240 then
		message = message:sub(1, 237) .. "..."
	end
	if message ~= lastPreviewText then
		lastPreviewText = message
		if previewControl then
			pcall(function()
				previewControl:Set(message)
			end)
		end
	end
end

local function setSearchResult(message)
	message = tostring(message or ""):gsub("[\r\n]+", " | ")
	if #message > 200 then
		message = message:sub(1, 197) .. "..."
	end
	if message ~= lastSearchResultText then
		lastSearchResultText = message
		if searchResultControl then
			pcall(function()
				searchResultControl:Set(message)
			end)
		end
	end
end

local function setStatsLine(control, message, previous)
	message = tostring(message or ""):gsub("[\r\n]+", " | ")
	if #message > 160 then
		message = message:sub(1, 157) .. "..."
	end
	if message ~= previous then
		if control then
			pcall(function()
				control:Set(message)
			end)
		end
	end
	return message
end

local function setStats(cacheMessage, requestMessage, perfMessage)
	lastCacheStatsText = setStatsLine(cacheStatsControl, cacheMessage, lastCacheStatsText)
	lastRequestStatsText = setStatsLine(requestStatsControl, requestMessage, lastRequestStatsText)
	lastPerfStatsText = setStatsLine(perfStatsControl, perfMessage, lastPerfStatsText)
end

local function setError(message)
	lastErrorText = setStatsLine(errorControl, message or "无", lastErrorText)
end

local function stopEngine(restore)
	local engine = currentEngine
	currentEngine = nil
	if engine then
		engine.stop(restore == true)
	end
end

local function syncEffectOptionsToEngine()
	if not currentEngine or type(currentEngine.setEffectOptions) ~= "function" then
		return
	end
	currentEngine.setEffectOptions({
		fxMode = cfg.fxMode,
		translationFx = cfg.fxMode ~= "off",
		translationFlash = cfg.translationFlash ~= false,
		completionFx = cfg.completionFx,
	})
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

local function providerFromLabel(label)
	if label == "百度通用翻译" then
		return "baidu"
	elseif label == "百度大模型翻译" then
		return "baidu_llm"
	elseif label == "必应免费翻译" then
		return "bing"
	end
	return "openai"
end

local function providerLabel(provider)
	if provider == "baidu" then
		return "百度通用翻译"
	elseif provider == "baidu_llm" then
		return "百度大模型翻译"
	elseif provider == "bing" then
		return "必应免费翻译"
	end
	return "OpenAI 兼容"
end

local function fxModeFromLabel(label)
	if label == "液态玻璃" then
		return "glass"
	elseif label == "关闭" then
		return "off"
	end
	return "shimmer"
end

local function fxModeLabel(mode)
	if mode == "glass" then
		return "液态玻璃"
	elseif mode == "off" then
		return "关闭"
	end
	return "扫光"
end

local function completionFxFromLabel(label)
	if label == "打字机" then
		return "typewriter"
	elseif label == "淡入" then
		return "fade"
	elseif label == "关闭" then
		return "off"
	end
	return "snake"
end

local function completionFxLabel(mode)
	if mode == "typewriter" then
		return "打字机"
	elseif mode == "fade" then
		return "淡入"
	elseif mode == "off" then
		return "关闭"
	end
	return "贪吃蛇"
end

local function syncConfigFromControls()
	cfg.apiKey = readControlString(apiKeyInput, cfg.apiKey)
	cfg.provider = providerFromLabel(readControlString(providerDropdown, providerLabel(cfg.provider)))
	cfg.baiduAppId = readControlString(baiduAppIdInput, cfg.baiduAppId)
	cfg.target = readControlString(targetDropdown, cfg.target)
	cfg.customTarget = readControlString(customTargetInput, cfg.customTarget)
	cfg.endpoint = readControlString(endpointInput, cfg.endpoint)
	cfg.model = readControlString(modelInput, cfg.model)
	cfg.glossaryText = readControlString(glossaryInput, cfg.glossaryText)
	cfg.onlyGuiNamesText = readControlString(scopeInput, cfg.onlyGuiNamesText)
	cfg.prefetchHidden = readControlBool(prefetchToggle, cfg.prefetchHidden)
	cfg.fxMode = fxModeFromLabel(readControlString(fxModeDropdown, fxModeLabel(cfg.fxMode)))
	cfg.translationFx = cfg.fxMode ~= "off"
	cfg.translationFlash = readControlBool(flashToggle, cfg.translationFlash)
	cfg.completionFx = completionFxFromLabel(readControlString(completionFxDropdown, completionFxLabel(cfg.completionFx)))
	cfg.autoSearchBridge = readControlBool(searchBridgeToggle, cfg.autoSearchBridge)
	cfg.adaptive = readControlBool(adaptiveToggle, cfg.adaptive)
	cfg.includeOtherScripts = readControlBool(otherScriptsToggle, cfg.includeOtherScripts)
	cfg.includeCoreGui = readControlBool(coreGuiToggle, cfg.includeCoreGui)
	cfg.includeWorldGui = readControlBool(worldGuiToggle, cfg.includeWorldGui)
	cfg.concurrency = clampNumber(tonumber(readControlString(concurrencyInput, tostring(cfg.concurrency))), cfg.concurrency, 1, 8)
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

local function copyProviderProfiles(source)
	local result = {}
	if type(source) ~= "table" then
		return result
	end
	for name, profile in pairs(source) do
		if type(name) == "string" and type(profile) == "table" then
			result[name] = {
				provider = profile.provider or "openai",
				endpoint = tostring(profile.endpoint or ""),
				model = tostring(profile.model or ""),
				apiKey = tostring(profile.apiKey or ""),
				baiduAppId = tostring(profile.baiduAppId or ""),
			}
		end
	end
	return result
end

local function saveConfig()
	syncConfigFromControls()
	ensureFolder(CONFIG_FOLDER)
	local data = {
		configVersion = 3,
		apiKey = trim(cfg.apiKey),
		provider = cfg.provider,
		baiduAppId = trim(cfg.baiduAppId),
		target = trim(cfg.target),
		customTarget = trim(cfg.customTarget),
		endpoint = trim(cfg.endpoint),
		model = trim(cfg.model),
		glossaryText = cfg.glossaryText,
		onlyGuiNamesText = cfg.onlyGuiNamesText,
		includeCoreGui = cfg.includeCoreGui == true,
		includeOtherScripts = cfg.includeOtherScripts ~= false,
		includeWorldGui = cfg.includeWorldGui ~= false,
		onlyVisible = cfg.onlyVisible ~= false,
		pollInterval = cfg.pollInterval,
		maxBatch = cfg.maxBatch,
		maxChars = cfg.maxChars,
		concurrency = math.floor(cfg.concurrency),
		debug = cfg.debug == true,
		prefetchHidden = cfg.prefetchHidden == true,
		translationFx = cfg.translationFx ~= false,
		fxMode = cfg.fxMode,
		translationFlash = cfg.translationFlash ~= false,
		completionFx = cfg.completionFx,
		autoSearchBridge = cfg.autoSearchBridge ~= false,
		adaptive = cfg.adaptive ~= false,
		providerProfiles = copyProviderProfiles(cfg.providerProfiles),
		activeProfile = cfg.activeProfile,
	}
	local encoded = encodeCacheContent(data)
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
	notify("配置已保存", "已写入 " .. CONFIG_FILE, "check", 3)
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
	local provider = cfg.provider
	if provider ~= "baidu" and provider ~= "baidu_llm" and provider ~= "bing" then
		provider = "openai"
	end
	local model = trim(cfg.model)
	if provider == "openai" and model == "" then
		model = "deepseek-chat"
	elseif provider == "bing" then
		model = ""
	end
	local fxMode = cfg.fxMode
	if fxMode ~= "glass" and fxMode ~= "off" then
		fxMode = "shimmer"
	end
	local endpoint = trim(cfg.endpoint)
	if provider == "openai" then
		endpoint = normalizeEndpoint(endpoint)
	elseif provider == "bing" then
		if endpoint == "" or not endpoint:find("translatetext", 1, true) then
			endpoint = providerDefaults("bing")
		end
	elseif endpoint == "" then
		endpoint = providerDefaults(provider)
	end
	return {
		apiKey = trim(cfg.apiKey),
		provider = provider,
		baiduAppId = trim(cfg.baiduAppId),
		target = target,
		endpoint = endpoint,
		model = model,
		glossaryText = cfg.glossaryText,
		glossary = parseGlossary(cfg.glossaryText),
		maxBatch = cfg.maxBatch,
		maxChars = cfg.maxChars,
		concurrency = math.floor(clampNumber(cfg.concurrency, 3, 1, 8)),
		pollInterval = cfg.pollInterval,
		includeCoreGui = cfg.includeCoreGui == true,
		includeOtherScripts = cfg.includeOtherScripts ~= false,
		includeWorldGui = cfg.includeWorldGui ~= false,
		onlyVisible = cfg.onlyVisible ~= false,
		onlyGuiNames = readOnlyGuiNames(),
		debug = cfg.debug == true,
		prefetchHidden = cfg.prefetchHidden == true,
		fxMode = fxMode,
		translationFx = fxMode ~= "off",
		translationFlash = cfg.translationFlash ~= false,
		completionFx = cfg.completionFx,
		autoSearchBridge = cfg.autoSearchBridge ~= false,
		adaptive = cfg.adaptive ~= false,
	}
end

local function startEngine(showSuccess)
	local config = buildConfig()
	if not config.endpoint or not config.endpoint:match("^https?://") then
		setStatus("接口地址需要以 http:// 或 https:// 开头", true)
		notify("无法启动", "接口地址需以 http:// 或 https:// 开头", "alert-circle", 3)
		return false
	end
	if config.provider == "baidu" or config.provider == "baidu_llm" then
		if trim(config.baiduAppId) == "" or trim(config.apiKey) == "" then
			setStatus("百度翻译需要 APP ID 与密钥/API Key", true)
			notify("无法启动", "请填写百度 APP ID 和密钥/API Key", "alert-circle", 3)
			return false
		end
	end

	stopEngine(true)
	local engine = createEngine(config, {
		gui = WindUI.ScreenGui,
		setStatus = setStatus,
		setPreview = setPreview,
		setStats = setStats,
		setError = setError,
	})
	if not engine then
		return false
	end
	currentEngine = engine
	if showSuccess then
		notify("翻译已启动", "目标语言：" .. config.target, "check", 2.5)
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

local function setWidgetVisible(control, visible)
	if not control then
		return
	end
	local frame = control.InputFrame or control.ToggleFrame or control.DropdownFrame
	if frame then
		if type(frame.Visible) == "function" then
			pcall(function()
				frame:Visible(visible)
			end)
		end
		local elements = frame.UIElements
		if type(elements) == "table" then
			for _, key in ipairs({ "Main", "Container" }) do
				local node = elements[key]
				if node ~= nil then
					pcall(function()
						node.Visible = visible
					end)
				end
			end
		end
		if frame.Frame ~= nil then
			pcall(function()
				frame.Frame.Visible = visible
			end)
		end
	end
	if type(control.Visible) == "function" then
		pcall(function()
			control:Visible(visible)
		end)
	end
	local elements = control.UIElements
	if type(elements) == "table" then
		for _, key in ipairs({ "Main", "Container" }) do
			local node = elements[key]
			if node ~= nil then
				pcall(function()
					node.Visible = visible
				end)
			end
		end
	end
end

local function knownProviderEndpoint(endpoint)
	local value = trim(endpoint)
	return value == ""
		or value == providerDefaults("openai")
		or value == providerDefaults("baidu")
		or value == providerDefaults("baidu_llm")
		or value == providerDefaults("bing")
end

local function applyProviderFields()
	local provider = cfg.provider
	if provider ~= "baidu" and provider ~= "baidu_llm" and provider ~= "bing" then
		provider = "openai"
	end
	setWidgetVisible(baiduAppIdInput, provider == "baidu" or provider == "baidu_llm")
	setWidgetVisible(apiKeyInput, provider ~= "bing")
	setWidgetVisible(endpointInput, provider == "openai")
	setWidgetVisible(modelInput, provider == "openai")
end

local function applyProviderDefaults(provider)
	if provider == "bing" then
		cfg.endpoint = providerDefaults("bing")
		cfg.model = ""
	elseif provider == "baidu" or provider == "baidu_llm" then
		cfg.endpoint = providerDefaults(provider)
	elseif provider == "openai" then
		if knownProviderEndpoint(cfg.endpoint) then
			cfg.endpoint = providerDefaults("openai")
		end
		if trim(cfg.model) == "" then
			cfg.model = "deepseek-chat"
		end
	end
	if endpointInput then
		pcall(function()
			endpointInput:Set(cfg.endpoint)
		end)
	end
	if modelInput then
		pcall(function()
			modelInput:Set(cfg.model)
		end)
	end
end

local TranslateTab = Window:Tab({
	Title = "翻译",
	Icon = "square",
})
TranslateTab:Section({ Title = "运行" })

enabledToggle = TranslateTab:Toggle({
	Title = "启用翻译",
	Desc = "关闭时停止并还原",
	Value = false,
	Icon = "check",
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

TranslateTab:Button({
	Title = "停止并还原",
	Icon = "shredder",
	Justify = "Center",
	Color = Colors.Danger,
	Callback = function()
		stopFromUI()
	end,
})

TranslateTab:Section({ Title = "扫描" })

otherScriptsToggle = TranslateTab:Toggle({
	Title = "其他脚本界面",
	Desc = "gethui 里的脚本面板",
	Value = cfg.includeOtherScripts,
	Callback = function(v)
		cfg.includeOtherScripts = v == true
	end,
})

coreGuiToggle = TranslateTab:Toggle({
	Title = "CoreGui",
	Desc = "Roblox 系统界面与聊天",
	Value = cfg.includeCoreGui,
	Callback = function(v)
		cfg.includeCoreGui = v == true
	end,
})

worldGuiToggle = TranslateTab:Toggle({
	Title = "场景文字",
	Desc = "SurfaceGui 与 BillboardGui 文字",
	Value = cfg.includeWorldGui,
	Callback = function(v)
		cfg.includeWorldGui = v == true
	end,
})

scopeInput = TranslateTab:Input({
	Title = "仅扫描这些界面",
	Placeholder = "留空扫描全部；例如 MainGui, HUD",
	Value = cfg.onlyGuiNamesText,
	Type = "Text",
	Callback = function(v)
		cfg.onlyGuiNamesText = tostring(v or "")
	end,
})

TranslateTab:Section({ Title = "动效" })

fxModeDropdown = TranslateTab:Dropdown({
	Title = "加载动效",
	Desc = "等待译文时的覆盖效果",
	Values = { "扫光", "液态玻璃", "关闭" },
	Value = fxModeLabel(cfg.fxMode),
	Multi = false,
	Callback = function(v)
		cfg.fxMode = fxModeFromLabel(tostring(v or "扫光"))
		cfg.translationFx = cfg.fxMode ~= "off"
		syncEffectOptionsToEngine()
	end,
})

flashToggle = TranslateTab:Toggle({
	Title = "完成白闪",
	Desc = "新译文和缓存命中都会闪白",
	Value = cfg.translationFlash ~= false,
	Callback = function(v)
		cfg.translationFlash = v == true
		syncEffectOptionsToEngine()
	end,
})

completionFxDropdown = TranslateTab:Dropdown({
	Title = "完成动效",
	Desc = "译文写回时的替换动画",
	Values = { "贪吃蛇", "打字机", "淡入", "关闭" },
	Value = completionFxLabel(cfg.completionFx),
	Multi = false,
	Callback = function(v)
		cfg.completionFx = completionFxFromLabel(tostring(v or "贪吃蛇"))
		syncEffectOptionsToEngine()
	end,
})

TranslateTab:Section({ Title = "性能" })

concurrencyInput = TranslateTab:Input({
	Title = "并发请求",
	Desc = "1–8；普通批量保留一路给热队列",
	Placeholder = "3",
	Value = tostring(math.floor(cfg.concurrency)),
	Type = "Text",
	Callback = function(v)
		cfg.concurrency = clampNumber(tonumber(v), cfg.concurrency, 1, 8)
	end,
})

adaptiveToggle = TranslateTab:Toggle({
	Title = "自适应调度",
	Desc = "按耗时自动调整并发与批量",
	Value = cfg.adaptive ~= false,
	Callback = function(v)
		cfg.adaptive = v == true
	end,
})

prefetchToggle = TranslateTab:Toggle({
	Title = "预翻译隐藏界面",
	Desc = "空闲时预翻译隐藏文字，额外消耗额度",
	Value = cfg.prefetchHidden,
	Callback = function(v)
		cfg.prefetchHidden = v == true
	end,
})

TranslateTab:Section({ Title = "状态" })
previewControl = TranslateTab:Input({
	Title = "正在翻译",
	Placeholder = "空闲",
	Value = "空闲",
	Type = "Text",
	Callback = function() end,
})
cacheStatsControl = TranslateTab:Input({
	Title = "缓存",
	Placeholder = "—",
	Value = "—",
	Type = "Text",
	Callback = function() end,
})
requestStatsControl = TranslateTab:Input({
	Title = "请求",
	Placeholder = "—",
	Value = "—",
	Type = "Text",
	Callback = function() end,
})
perfStatsControl = TranslateTab:Input({
	Title = "并发与错误",
	Placeholder = "—",
	Value = "—",
	Type = "Text",
	Callback = function() end,
})
statusControl = TranslateTab:Input({
	Title = "运行状态",
	Placeholder = "未启动",
	Value = "未启动",
	Type = "Text",
	Callback = function() end,
})
errorControl = TranslateTab:Input({
	Title = "最近错误",
	Placeholder = "无",
	Value = "无",
	Type = "Text",
	Callback = function() end,
})

-- 初始方案列表与选中项
local initialProfileNames = {}
for name in pairs(cfg.providerProfiles) do
	initialProfileNames[#initialProfileNames + 1] = name
end
table.sort(initialProfileNames)
selectedProfile = cfg.activeProfile
if selectedProfile == "" or cfg.providerProfiles[selectedProfile] == nil then
	selectedProfile = initialProfileNames[1] or ""
end

local ApiTab = Window:Tab({
	Title = "接口",
	Icon = "settings",
})
ApiTab:Section({ Title = "方案" })

profileDropdown = ApiTab:Dropdown({
	Title = "服务商方案",
	Desc = "选择即切换 Key、地址与模型；运行中自动重启",
	Values = initialProfileNames,
	Value = selectedProfile ~= "" and selectedProfile or nil,
	Multi = false,
	Callback = function(v)
		if applyingProfile then
			return
		end
		local name = tostring(v or "")
		if name ~= "" and cfg.providerProfiles[name] then
			applyProviderProfile(name)
		else
			selectedProfile = name
			if profileNameInput then
				pcall(function()
					profileNameInput:Set(name)
				end)
			end
		end
	end,
})

profileNameInput = ApiTab:Input({
	Title = "方案名称",
	Desc = "同名覆盖保存",
	Placeholder = "例如 DeepSeek / 本地 Hy-MT3",
	Value = selectedProfile,
	Type = "Text",
	Callback = function() end,
})

ApiTab:Button({
	Title = "保存为方案",
	Icon = "save",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		saveProviderProfile()
	end,
})

ApiTab:Button({
	Title = "删除方案",
	Icon = "trash",
	Justify = "Center",
	Color = Colors.Danger,
	Callback = function()
		deleteProviderProfile()
	end,
})

ApiTab:Section({ Title = "服务商" })

providerDropdown = ApiTab:Dropdown({
	Title = "服务商",
	Desc = "选择后自动填入地址，并隐藏无关字段",
	Values = { "OpenAI 兼容", "百度通用翻译", "百度大模型翻译", "必应免费翻译" },
	Value = providerLabel(cfg.provider),
	Multi = false,
	Callback = function(v)
		local provider = providerFromLabel(tostring(v or "OpenAI 兼容"))
		cfg.provider = provider
		if applyingProfile then
			return
		end
		applyProviderDefaults(provider)
		applyProviderFields()
	end,
})

baiduAppIdInput = ApiTab:Input({
	Title = "百度 APP ID",
	Desc = "百度翻译开放平台 APPID",
	Placeholder = "数字 APPID",
	Value = cfg.baiduAppId,
	Type = "Text",
	Callback = function(v)
		cfg.baiduAppId = tostring(v or "")
	end,
})

apiKeyInput = ApiTab:Input({
	Title = "API Key",
	Desc = "百度通用填密钥，OpenAI 填 Key；必应留空",
	Placeholder = "sk-...",
	Value = cfg.apiKey,
	Type = "Text",
	Callback = function(v)
		cfg.apiKey = tostring(v or "")
	end,
})

endpointInput = ApiTab:Input({
	Title = "接口地址",
	Desc = "Base URL 或完整地址",
	Placeholder = "https://.../chat/completions",
	Value = cfg.endpoint,
	Type = "Text",
	Callback = function(v)
		cfg.endpoint = tostring(v or "")
	end,
})

modelInput = ApiTab:Input({
	Title = "模型",
	Desc = "OpenAI 兼容必填；必应留空",
	Placeholder = "deepseek-chat",
	Value = cfg.model,
	Type = "Text",
	Callback = function(v)
		cfg.model = tostring(v or "")
	end,
})

ApiTab:Button({
	Title = "填入本地 Hy-MT3",
	Icon = "server",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		cfg.provider = "openai"
		cfg.endpoint = "http://127.0.0.1:8088/v1/chat/completions"
		cfg.model = "Hy-MT3-1.8B"
		if providerDropdown then
			pcall(function()
				providerDropdown:Select("OpenAI 兼容")
			end)
		end
		if endpointInput then
			pcall(function()
				endpointInput:Set(cfg.endpoint)
			end)
		end
		if modelInput then
			pcall(function()
				modelInput:Set(cfg.model)
			end)
		end
		applyProviderFields()
		notify("已填入预设", "接口 127.0.0.1:8088，模型 Hy-MT3-1.8B", "check", 3)
	end,
})

ApiTab:Button({
	Title = "切到必应免费翻译",
	Icon = "refresh-cw",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		cfg.provider = "bing"
		cfg.endpoint = BING_ENDPOINT
		cfg.model = ""
		if providerDropdown then
			pcall(function()
				providerDropdown:Select("必应免费翻译")
			end)
		end
		if endpointInput then
			pcall(function()
				endpointInput:Set(cfg.endpoint)
			end)
		end
		if modelInput then
			pcall(function()
				modelInput:Set("")
			end)
		end
		applyProviderFields()
	end,
})

ApiTab:Section({ Title = "语言" })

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
	Desc = "目标语言",
	Values = languageValues,
	Value = initialLanguage,
	Multi = false,
	Callback = function(v)
		cfg.target = tostring(v or initialLanguage)
	end,
})

customTargetInput = ApiTab:Input({
	Title = "自定义语言",
	Desc = "优先于下拉选项",
	Placeholder = "例如 English",
	Value = cfg.customTarget,
	Type = "Text",
	Callback = function(v)
		cfg.customTarget = tostring(v or "")
	end,
})

glossaryInput = ApiTab:Input({
	Title = "术语表",
	Desc = "源=译名，分号分隔",
	Placeholder = "Health=生命值; Mana=法力",
	Value = cfg.glossaryText,
	Type = "Text",
	Callback = function(v)
		cfg.glossaryText = tostring(v or "")
	end,
})

ApiTab:Section({ Title = "保存" })

ApiTab:Button({
	Title = "保存配置",
	Icon = "check",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		saveConfig()
	end,
})

ApiTab:Button({
	Title = "应用并开始",
	Icon = "refresh-cw",
	Justify = "Center",
	Color = Colors.Accent,
	Callback = function()
		applyAndStart()
	end,
})

local function profileSuggestName()
	if cfg.provider == "bing" or cfg.provider == "baidu" or cfg.provider == "baidu_llm" then
		return providerLabel(cfg.provider)
	end
	local endpoint = trim(cfg.endpoint):lower()
	if endpoint:find("api.deepseek.com", 1, true) then
		return "DeepSeek"
	elseif isLocalEndpoint(endpoint) then
		return "本地 Hy-MT3"
	end
	local model = trim(cfg.model)
	if model ~= "" then
		return model
	end
	return "OpenAI"
end

local function collectProviderProfiles()
	local names = {}
	for name in pairs(cfg.providerProfiles) do
		names[#names + 1] = name
	end
	table.sort(names)
	return names
end

refreshProviderProfiles = function(preferred)
	local names = collectProviderProfiles()
	local wasApplying = applyingProfile
	applyingProfile = true
	if profileDropdown then
		pcall(function()
			profileDropdown:Refresh(names)
		end)
	end
	local pick = preferred
	if pick and cfg.providerProfiles[pick] == nil then
		pick = nil
	end
	if not pick and cfg.activeProfile ~= "" and cfg.providerProfiles[cfg.activeProfile] ~= nil then
		pick = cfg.activeProfile
	end
	if not pick then
		pick = names[1]
	end
	selectedProfile = pick or ""
	if profileDropdown then
		pcall(function()
			profileDropdown:Select(selectedProfile ~= "" and selectedProfile or nil)
		end)
	end
	if profileNameInput then
		pcall(function()
			profileNameInput:Set(selectedProfile)
		end)
	end
	applyingProfile = wasApplying
end

applyProviderProfile = function(name)
	local profile = cfg.providerProfiles[name]
	if type(profile) ~= "table" then
		return false
	end
	applyingProfile = true
	cfg.provider = profile.provider or "openai"
	cfg.baiduAppId = profile.baiduAppId or ""
	cfg.apiKey = profile.apiKey or ""
	cfg.model = profile.model or ""
	cfg.endpoint = profile.endpoint or ""
	if cfg.endpoint == "" then
		cfg.endpoint = providerDefaults(cfg.provider)
	end
	if cfg.model == "" and cfg.provider == "openai" then
		cfg.model = "deepseek-chat"
	end
	cfg.activeProfile = name
	selectedProfile = name
	if providerDropdown then
		pcall(function()
			providerDropdown:Select(providerLabel(cfg.provider))
		end)
	end
	if baiduAppIdInput then
		pcall(function()
			baiduAppIdInput:Set(cfg.baiduAppId)
		end)
	end
	if apiKeyInput then
		pcall(function()
			apiKeyInput:Set(cfg.apiKey)
		end)
	end
	if endpointInput then
		pcall(function()
			endpointInput:Set(cfg.endpoint)
		end)
	end
	if modelInput then
		pcall(function()
			modelInput:Set(cfg.model)
		end)
	end
	if profileNameInput then
		pcall(function()
			profileNameInput:Set(name)
		end)
	end
	applyingProfile = false
	applyProviderFields()
	saveConfig()
	setStatus("已切换：" .. name)
	if currentEngine then
		applyAndStart()
	end
	return true
end

saveProviderProfile = function(explicitName)
	syncConfigFromControls()
	local name = sanitizeProfileName(explicitName or readControlString(profileNameInput, selectedProfile))
	if name == "" then
		name = sanitizeProfileName(profileSuggestName())
	end
	if name == "" then
		name = "未命名方案"
	end
	cfg.providerProfiles[name] = {
		provider = cfg.provider,
		endpoint = trim(cfg.endpoint),
		model = trim(cfg.model),
		apiKey = trim(cfg.apiKey),
		baiduAppId = trim(cfg.baiduAppId),
	}
	cfg.activeProfile = name
	selectedProfile = name
	refreshProviderProfiles(name)
	saveConfig()
	setStatus("已保存方案：" .. name)
end

deleteProviderProfile = function(explicitName)
	local name = sanitizeProfileName(explicitName or selectedProfile)
	if name == "" then
		name = sanitizeProfileName(readControlString(profileNameInput, ""))
	end
	if name == "" or cfg.providerProfiles[name] == nil then
		setStatus("请先选择要删除的方案")
		return
	end
	cfg.providerProfiles[name] = nil
	if cfg.activeProfile == name then
		cfg.activeProfile = ""
	end
	refreshProviderProfiles()
	saveConfig()
	setStatus("已删除方案：" .. name)
end

applyProviderFields()
refreshProviderProfiles()

local function runTranslatedSearch(highlight)
	local query = trim(searchQuery)
	if query == "" then
		setSearchResult("先输入译名")
		return
	end
	if not currentEngine or type(currentEngine.searchTranslated) ~= "function" then
		setSearchResult("先启动翻译")
		return
	end
	local matches = currentEngine.searchTranslated(query, highlight ~= false)
	if #matches == 0 then
		setSearchResult("未找到匹配：" .. query)
		return
	end
	local first = matches[1]
	local source = trim(tostring(first.source or ""))
	local translation = tostring(first.translation or "")
	setSearchResult(("%d 个匹配｜%s → %s"):format(#matches, source:sub(1, 18), translation:sub(1, 18)))
end

local function fillGameSearchFromQuery()
	local query = trim(searchQuery)
	if query == "" then
		setSearchResult("先输入译名")
		return
	end
	if not currentEngine or type(currentEngine.fillGameSearch) ~= "function" then
		setSearchResult("先启动翻译")
		return
	end
	local ok, source = currentEngine.fillGameSearch(query)
	if ok then
		setSearchResult("已填入搜索框：" .. trim(tostring(source or "")):sub(1, 28))
	elseif trim(tostring(source or "")) ~= "" then
		setSearchResult("未找到游戏搜索框，已高亮匹配")
	else
		setSearchResult("未找到匹配或游戏搜索框")
	end
end

local SearchTab = Window:Tab({
	Title = "搜索",
	Icon = "search",
})
SearchTab:Section({ Title = "背包物品" })

searchInput = SearchTab:Input({
	Title = "搜索译名",
	Desc = "输入翻译后的物品名，匹配已翻译的界面文字",
	Placeholder = "例如 黄金剑",
	Value = searchQuery,
	Type = "Text",
	Callback = function(v)
		searchQuery = tostring(v or "")
	end,
})

searchResultControl = SearchTab:Input({
	Title = "匹配结果",
	Placeholder = "—",
	Value = "—",
	Type = "Text",
	Callback = function() end,
})

searchBridgeToggle = SearchTab:Toggle({
	Title = "自动转换游戏搜索框",
	Desc = "在游戏背包搜索框输入译名，自动换成原文再搜索",
	Value = cfg.autoSearchBridge ~= false,
	Callback = function(v)
		cfg.autoSearchBridge = v == true
	end,
})

SearchTab:Button({
	Title = "高亮匹配物品",
	Icon = "search",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		runTranslatedSearch(true)
	end,
})

SearchTab:Button({
	Title = "填入游戏搜索框",
	Icon = "mouse-pointer-click",
	Justify = "Center",
	Color = Colors.Neutral,
	Callback = function()
		fillGameSearchFromQuery()
	end,
})

local InfoTab = Window:Tab({
	Title = "说明",
	Icon = "info",
})
InfoTab:Paragraph({
	Title = "使用",
	Desc = "在“方案”里保存常用服务商配置，选择即可切换 Key、地址与模型；然后打开“启用翻译”或点“应用并开始”。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "扫描范围",
	Desc = "默认扫描 PlayerGui、CoreGui、gethui 中的脚本界面，以及 Workspace 中的场景文字；可在“翻译”页关闭。\n只识别 TextLabel、TextButton 和 TextBox 占位文字。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "缓存",
	Desc = "缓存文件在 ai_ui_translator_cache_v3/<游戏名>_<PlaceId>/<JobId>_<语言>.json，共享池在 pool/<语言>.json，无条数限制。\n缓存只按目标语言复用，切换模型或接口也能命中；占位符、颜色码、数字、时间、百分比、URL、@用户名与 <br> 都会被保留。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "接口",
	Desc = "支持 OpenAI 兼容、百度通用翻译、百度大模型翻译、必应免费翻译。\n切换服务商会自动填入地址并隐藏不需要的字段；本地 Hy-MT3 需先启动 /root/llama-cpp/start-hy-mt3.sh；服务商方案可保存多组配置。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "动效",
	Desc = "加载动效可选“扫光 / 液态玻璃 / 关闭”；完成动效可选“贪吃蛇 / 打字机 / 淡入 / 关闭”；完成白闪独立开关。新译文和缓存命中都会触发。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "搜索",
	Desc = "开启“自动转换游戏搜索框”后，在游戏背包搜索框输入翻译后的物品名，会自动换成原文触发游戏搜索；也可在“搜索”页手动高亮匹配物品或填入搜索框。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Paragraph({
	Title = "配置",
	Desc = "配置保存在 ai_ui_translator_config/config.json；服务商方案与 API Key 都在其中，请勿外传该文件。",
	Image = "info",
	TextSize = 14,
})
InfoTab:Button({
	Title = "关闭窗口",
	Icon = "shredder",
	Justify = "Center",
	Color = Colors.Danger,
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
	listProfiles = function()
		return collectProviderProfiles()
	end,
	selectProfile = function(name)
		return applyProviderProfile(tostring(name or ""))
	end,
	saveProfile = function(name)
		return saveProviderProfile(name)
	end,
	deleteProfile = function(name)
		return deleteProviderProfile(name)
	end,
	fieldsVisible = function()
		local function isVisible(control)
			if not control then
				return false
			end
			local frame = control.InputFrame or control.ToggleFrame or control.DropdownFrame
			local elements = frame and frame.UIElements
			local main = elements and (elements.Main or elements.Container)
			if main ~= nil then
				return main.Visible ~= false
			end
			return true
		end
		return {
			baiduAppId = isVisible(baiduAppIdInput),
			apiKey = isVisible(apiKeyInput),
			endpoint = isVisible(endpointInput),
			model = isVisible(modelInput),
		}
	end,
	setProvider = function(provider)
		provider = tostring(provider or "openai")
		if provider ~= "baidu" and provider ~= "baidu_llm" and provider ~= "bing" then
			provider = "openai"
		end
		cfg.provider = provider
		if providerDropdown then
			pcall(function()
				providerDropdown:Select(providerLabel(provider))
			end)
		end
		applyProviderDefaults(provider)
		applyProviderFields()
		return provider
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

return "AI WindUI Translator loaded"
