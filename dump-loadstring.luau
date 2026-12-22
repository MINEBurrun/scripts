-- dump-loadstring.luau
-- 目的：在客户端里布钩子，捕获之后经过 loadstring / game:HttpGet / request 的源码。
-- 用法：先执行它，再跑 loadstring(...)；读回 env.__dumps（{kind, note, src, n} 数组）。

local env = getgenv()
env.__dumps = env.__dumps or {}
local dumps = env.__dumps

local function rec(kind, src, note)
    local s = tostring(src or "")
    if #s == 0 then return end
    dumps[#dumps + 1] = { kind = kind, note = tostring(note or ""), src = s, n = #s }
end

local okHf, hookfunction = pcall(function() return hookfunction end)
if not okHf or type(hookfunction) ~= "function" then
    return "no hookfunction available: " .. tostring(hookfunction)
end

-- 1) loadstring：直接拦截要执行的源码
local oldLoadstring = loadstring or load
if type(oldLoadstring) == "function" then
    pcall(function()
        hookfunction(oldLoadstring, function(src, chunkname, ...)
            rec("loadstring", src, chunkname or "")
            return oldLoadstring(src, chunkname, ...)
        end)
    end)
end

-- 2) 返回文本的函数：game:HttpGet / HttpGetAsync / request
local function hookReturns(fn, kind, label)
    if type(fn) ~= "function" then return false end
    local ok = pcall(function()
        hookfunction(fn, function(...)
            local r = fn(...)
            if type(r) == "string" then
                rec(kind, r, label)
            elseif type(r) == "table" and type(r.Body) == "string" then
                rec(kind, r.Body, label)
            end
            return r
        end)
    end)
    return ok
end

hookReturns(rawget(game, "HttpGet"), "HttpGet", "game:HttpGet")
hookReturns(rawget(game, "HttpGetAsync"), "HttpGetAsync", "game:HttpGetAsync")

local okReq, reqFn = pcall(function() return request end)
if okReq then hookReturns(reqFn, "request", "request") end

local okHttp, httpReq = pcall(function() return http_request end)
if okHttp then hookReturns(httpReq, "http_request", "http_request") end

return string.format("hooks installed | dumps=%d | hookfunction=true", #dumps)
