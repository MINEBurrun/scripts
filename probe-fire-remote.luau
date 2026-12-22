-- probe-fire-remote.luau  v1
-- 只读探测：打印客户端往服务端发的 FireServer / InvokeServer 参数，不改任何值。
--
-- 用法（MCP 里 execute-file 传绝对路径，或执行器里直接粘贴）：
--   开几枪后执行 getgenv().__FireProbe.dump()
--   probe.dump()      -- 打印汇总：每个 Remote 被调了多少次、参数类型序列
--   probe.log         -- 原始记录（最近 200 条）
--   probe.stop()      -- 关掉打印（hook 保留，直接透传）
--
-- 读法：
--   1. 一共多少参数、每个的类型（Vector3 连续三个时，看哪个 Magnitude≈1 —— 那是方向）
--   2. 有没有 Instance / 玩家名（说明服务端收 Hit/Target）
--   3. 有没有像 500 / 1000 的数（射线长度），有没有时间戳、随机串（ShotId / nonce）
--   4. 同一次开火是不是分成两次调用（先 Fire 再 Hit）
--
-- 只打印，不修改；要验证"改了会发生什么"请在自己的测试服里单独做。

if getgenv().__FireProbe and type(getgenv().__FireProbe.stop) == "function" then
    pcall(getgenv().__FireProbe.stop)
end

local log = {}
local counts = {}
local shapes = {}      -- [remoteName] = "1:Vector3 2:Vector3 3:number ..."
local lastPrint = 0
local MAX_LOG = 200
local stopped = false

local function fmt(v)
    local t = typeof(v)
    if t == "Vector3" then
        -- 方向向量的模长接近 1，位置/速度不是
        return string.format("V3(%.2f,%.2f,%.2f|%.2f)", v.X, v.Y, v.Z, v.Magnitude)
    elseif t == "CFrame" then
        return string.format("CF(%.1f,%.1f,%.1f)", v.Position.X, v.Position.Y, v.Position.Z)
    elseif t == "Instance" then
        local ok, n = pcall(function() return v:GetFullName() end)
        return "Inst:" .. (ok and n or "?")
    elseif t == "number" then
        return string.format("%.3f", v)
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "string" then
        if #v > 24 then return '"' .. v:sub(1, 21) .. '..."' end
        return '"' .. v .. '"'
    end
    return "<" .. tostring(t) .. ">"
end

local api = {}
api.log = log
api.counts = counts
api.shapes = shapes

function api.dump()
    print("==== Fire Remote 汇总 ====")
    for name, n in pairs(counts) do
        print(string.format("%-60s x%d", name, n))
        print("    " .. (shapes[name] or ""))
    end
    print("最近记录：", #log)
    for _, line in ipairs(log) do
        print("  " .. line)
    end
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if not stopped and (method == "FireServer" or method == "InvokeServer") then
        local args = table.pack(...)
        pcall(function()
            local name
            local okN, n = pcall(function() return self:GetFullName() end)
            name = okN and n or "?"
            counts[name] = (counts[name] or 0) + 1

            if not shapes[name] then
                local sig = {}
                for i = 1, math.min(args.n, 10) do
                    sig[#sig + 1] = i .. ":" .. typeof(args[i])
                end
                shapes[name] = "参数 " .. args.n .. " 个 -> " .. table.concat(sig, " ")
            end

            local parts = {}
            for i = 1, math.min(args.n, 8) do
                parts[#parts + 1] = i .. ":" .. fmt(args[i])
            end
            local line = name .. "(" .. table.concat(parts, ", ") .. ")"
            log[#log + 1] = line
            if #log > MAX_LOG then table.remove(log, 1) end

            local now = os.clock()
            if now - lastPrint > 0.5 then
                lastPrint = now
                print("[probe] " .. line)
            end
        end)
    end
    return oldNamecall(self, ...)
end))

function api.stop()
    -- hookmetamethod 没有官方还原接口，置标记让回调直接透传即可
    stopped = true
end

getgenv().__FireProbe = api
print("[probe] 已启动，开几枪后执行 probe.dump()")
return api
