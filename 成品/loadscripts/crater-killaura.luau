-- crater-killaura.luau  v2.11
-- 游戏：每击杀一次可升级1次（placeId 111681148421900，Config.GAME_NAME = CRATER）
-- KillAura（可静默伪装视角）+ 独立 Aimbot + 强制第三人称 + 兔子跳 / 无击退 / 刀刀暴击，WindUI 面板。
-- 不 hook 元表（v1 之后去掉了所有 __namecall 钩子，只包一个普通函数），重复执行先还原上一版。

-- ─────────────────────────────────────────────────────
-- 0. 清理上一版
-- ─────────────────────────────────────────────────────
if getgenv().__KA_cleanup then
    pcall(getgenv().__KA_cleanup)
    getgenv().__KA_cleanup = nil
end
-- 只销毁自己存下来的窗口句柄；绝不去扫 / 销毁 WindUI 自己的 ScreenGui，
-- 否则缓存里的 WindUI 库会指向已销毁的 GUI，下次 CreateWindow 直接报
-- “Window is not a valid member of ScreenGui 'WindUI'”
if getgenv().__KA_Window then
    pcall(function() getgenv().__KA_Window:Destroy() end)
    getgenv().__KA_Window = nil
end
if getgenv().__KA_brokenWindUI then
    getgenv().VW_WindUI = nil
    getgenv().__KA_brokenWindUI = nil
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local Client = LP.PlayerScripts:WaitForChild("Client", 10)
local okC, Controller = pcall(require, Client:WaitForChild("Controller"))
local okV, Views = pcall(require, Client:WaitForChild("Views"))
local okCam, CamCtl = pcall(require, Client:WaitForChild("CameraCtl"))
local Shared = RS:WaitForChild("Shared", 10)
local okNet, NetMod = pcall(require, Shared:WaitForChild("Net"))
local okWorld, World = pcall(require, Shared:WaitForChild("World"))
local okBlocks, Blocks = pcall(require, Shared:WaitForChild("Blocks"))
local okPhys, PhysMod = pcall(require, Shared:WaitForChild("Physics"))

-- ─────────────────────────────────────────────────────
-- 1. 配置
-- ─────────────────────────────────────────────────────
local CFG = {
    -- KillAura
    Enabled = true,
    Key = "F",
    Hold = false,
    CPS = 8,
    Reach = 3.1,         -- 眼睛到目标碰撞盒最近点的距离（服务端 3.0 + 0.1 余量）
    Target = "全部",      -- 全部 / 僵尸 / 玩家
    AliveOnly = true,
    SeenOnly = false,
    View = "旋转",       -- 旋转 / 静默 / 关闭（三选一，互不冲突）
    LOS = true,          -- 选打击点时优先选视线能到的部位
    Priority = "最近",
    Jitter = true,       -- 攻击间隔随机抖动
    WaitHurt = true,     -- 等目标受伤硬直(500ms)结束再打，结束时立刻出手
    -- 移动 / 防御
    Bhop = false,        -- 兔子跳：自动跳 + 起跳当帧去掉地面摩擦 + 保留速度
    BhopStrafe = true,   -- 空中自动 Strafe 加速（沿当前速度方向加，效率最高）
    BhopAccel = 0.012,   -- 空中每 tick 加多少速度（格/tick）
    BhopMax = 0.45,      -- 水平速度上限（格/tick；走路约 0.1、疾跑约 0.13）
    NoKB = false,        -- 无击退：受伤时忽略服务器发的 vel 包
    Crit = false,        -- 刀刀暴击：自动起跳，只在下落时出手（真·下落攻击）
    CritSpoof = false,   -- 暴击包伪装（实验性）：Move 包伪造 fallDistance / my / 去 onGround
    CritFall = 1.1,
    CritMy = -0.2,       -- 伪装垂直速度 my（0 = 不改）
    CritWindow = 0.5,    -- 攻击后多少秒内持续伪装
    -- 独立 Aimbot
    Aim = {
        Enabled = false,
        Key = "R",
        Hold = true,
        FOV = 200,
        Smooth = 0.35,   -- 0 = 瞬间，1 = 很慢
        DrawFov = true,
    },
    -- 自动岩浆桶
    AutoLava = false,
    LavaRange = 4.0,     -- 目标脚边在这个距离内才倒
    LavaCD = 1.2,        -- 两次倒岩浆之间的冷却（秒）
    -- 强制第三人称
    ThirdPerson = false,
    ThirdDist = 4,       -- 第三人称相机距离（格）
    CamSmooth = 25,      -- 相机位置平滑速度（每秒收敛比例，越大越跟手）
    -- 环绕目标（TP 版）
    Orbit = false,
    OrbitRadius = 2.0,   -- 环绕半径（格）
    OrbitRange = 7,      -- 目标离多远以内才启动环绕
    OrbitSpeed = 10,     -- 环绕速度（格/秒，沿圆周）
    OrbitDir = "逆时针",
    -- ESP
    ESP = true,
    ESPColor = Color3.fromRGB(255, 70, 70),
}
getgenv().__KA_CFG = CFG

-- ─────────────────────────────────────────────────────
-- 1.5 配置存档（自定义 JSON，覆盖 CFG 里所有值）
-- ─────────────────────────────────────────────────────
local function encodeValue(v)
    if typeof(v) == "Color3" then
        return { __c3 = { r = v.R, g = v.G, b = v.B } }
    elseif type(v) == "table" then
        local out = {}
        for k, val in pairs(v) do out[k] = encodeValue(val) end
        return out
    end
    return v
end

local function decodeInto(dst, src)
    if type(src) ~= "table" or type(dst) ~= "table" then return end
    for k, v in pairs(src) do
        if dst[k] ~= nil then
            if typeof(dst[k]) == "Color3" then
                if type(v) == "table" and type(v.__c3) == "table" then
                    dst[k] = Color3.new(v.__c3.r or 0, v.__c3.g or 0, v.__c3.b or 0)
                end
            elseif type(dst[k]) == "table" and type(v) == "table" then
                decodeInto(dst[k], v)
            elseif type(dst[k]) == type(v) then
                dst[k] = v
            end
        end
    end
end

local function configPath(name)
    return "CraterKA_" .. tostring(name) .. ".json"
end

local function saveConfig(name)
    if type(writefile) ~= "function" then return false, "执行器没有 writefile" end
    local ok, data = pcall(function() return HttpService:JSONEncode(encodeValue(CFG)) end)
    if not ok then return false, tostring(data) end
    local ok2, err = pcall(writefile, configPath(name), data)
    if not ok2 then return false, tostring(err) end
    return true
end

local function loadConfig(name)
    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return false, "执行器没有 readfile"
    end
    local path = configPath(name)
    if not isfile(path) then return false, "找不到配置 " .. path end
    local ok, txt = pcall(readfile, path)
    if not ok then return false, tostring(txt) end
    local ok2, data = pcall(function() return HttpService:JSONDecode(txt) end)
    if not ok2 or type(data) ~= "table" then return false, "配置损坏" end
    decodeInto(CFG, data)
    return true
end


local state = {
    kaKeyDown = false,
    aimKeyDown = false,
    hasTarget = false,
    targetId = nil,
    swingAt = 0,
    attacks = 0,
    aimTargetId = nil,
    silentYaw = nil,
    silentPitch = nil,
    silentUntil = 0,
    lastAttackAt = -10,
    lastHurtAt = -10,
    kbBlocked = 0,
    bhopHeld = false,
    lastBhopBoost = 0,
    critJump = false,
    lavaAt = -10,
    lavaBusyUntil = 0,
    lavaYaw = nil,
    lavaPitch = nil,
    lavaUntil = 0,
    lavaCount = 0,
    thirdEye = nil,
    thirdLast = 0,
    orbitAngle = nil,
    orbitTargetId = nil,
    lastHit = {},
}
getgenv().__KA_state = state

-- ─────────────────────────────────────────────────────
-- 2. 朝向换算（按 CameraCtl 的相机公式反推）
--    CameraCtl.compute: CFrame.Angles(0, π - rad(yaw), 0) * CFrame.Angles(-rad(pitch), 0, 0)
--    => look = (-sin(yaw)cos(pitch), -sin(pitch), cos(yaw)cos(pitch))
--    => yaw = atan2(-dx, dz), pitch = -asin(dy)
-- ─────────────────────────────────────────────────────
local function anglesTo(dx, dy, dz)
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 1e-4 then return nil, nil end
    local pitch = -math.deg(math.asin(math.clamp(dy / len, -1, 1)))
    local yaw = math.deg(math.atan2(-dx, dz))
    return yaw, pitch
end

local function lerpAngle(a, b, t)
    local d = (b - a + 180) % 360 - 180
    return a + d * t
end

local function targetCenter(e)
    local s = e.scale or 1
    return e.x, e.y + 0.9 * s, e.z
end

-- 某个点从眼睛看过去有没有被方块挡住（用游戏自己的体素射线）
local function pointClear(ex, ey, ez, px, py, pz)
    if not (okWorld and World and okBlocks and Blocks) then return true end
    local dx, dy, dz = px - ex, py - ey, pz - ez
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d < 0.01 then return true end
    local hit = World.raycast(ex, ey, ez, dx, dy, dz, math.max(d - 0.05, 0), function(id)
        local b = Blocks.get(id)
        return b and b.solid and not b.invisible
    end)
    return hit == nil
end

-- 在目标碰撞盒上选一个“最近且能看见”的打击点（头 / 胸 / 腿 / 盒子上离眼最近的点）
local function pickAimPoint(e)
    if not Controller.eye then return nil end
    local ex, ey, ez = Controller.eye()
    local s = e.scale or 1
    local w = ((e.boxW or 0.6) * s) / 2
    local h = (e.boxH or 1.8) * s
    local x, y, z = e.x, e.y, e.z
    local cand = {
        { x, y + h * 0.9, z },   -- 头
        { x, y + h * 0.55, z },  -- 胸
        { x, y + h * 0.25, z },  -- 腿
        {
            math.clamp(ex, x - w, x + w),
            math.clamp(ey, y, y + h),
            math.clamp(ez, z - w, z + w),
        },                        -- 盒子上离眼睛最近的点
    }
    local best, bestD = nil, math.huge
    local fallback, fallbackD = nil, math.huge
    for _, c in ipairs(cand) do
        local dx, dy, dz = c[1] - ex, c[2] - ey, c[3] - ez
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d < fallbackD then fallback, fallbackD = c, d end
        local okReach = d <= CFG.Reach + 0.6
        if okReach and ((not CFG.LOS) or pointClear(ex, ey, ez, c[1], c[2], c[3])) then
            if d < bestD then best, bestD = c, d end
        end
    end
    local p = best or fallback
    if not p then return nil end
    return p[1], p[2], p[3]
end

-- ─────────────────────────────────────────────────────
-- 3. 目标选择（KillAura 和 Aimbot 共用）
-- ─────────────────────────────────────────────────────
local function isTargetValid(e)
    if not e then return false end
    if e.isLocal or e.mine or e.parked then return false end
    if CFG.AliveOnly and e.alive ~= true then return false end
    if CFG.SeenOnly and not e.seen then return false end
    if CFG.Target == "僵尸" and not e.zombie then return false end
    if CFG.Target == "玩家" and (e.zombie or e.golem) then return false end
    return true
end

-- 到目标碰撞盒最近点的距离（不再量身体中心，避免“人都贴脸了还差 0.2 不锁”）
local function entityHealth(e)
    local h = e.folder and e.folder:GetAttribute("Health")
    if type(h) == "number" then return h end
    if type(e.health) == "number" then return e.health end
    return 20
end

local function distTo(e, ex, ey, ez)
    local s = e.scale or 1
    local w = ((e.boxW or 0.6) * s) / 2
    local h = (e.boxH or 1.8) * s
    local x, y, z = e.x, e.y, e.z
    local cx = math.clamp(ex, x - w, x + w)
    local cy = math.clamp(ey, y, y + h)
    local cz = math.clamp(ez, z - w, z + w)
    local dx, dy, dz = cx - ex, cy - ey, cz - ez
    return math.sqrt(dx * dx + dy * dy + dz * dz), dx, dy, dz
end

local function isReady(e)
    return (not CFG.WaitHurt) or (e.hurtTime or 0) <= 0
end

local function scoreTarget(e, d)
    if CFG.Priority == "血最少" then
        return entityHealth(e) * 100 + d
    elseif CFG.Priority == "随机" then
        return math.random()
    end
    return d
end

local function findNearest(entities)
    if not Controller.eye then return nil end
    local ex, ey, ez = Controller.eye()

    -- 不再做目标粘性：每次都完整遍历范围内所有敌人；
    -- 硬直内的目标不优先，只要范围内有能打的目标，就先打能打的
    -- （随机模式就是在所有“能打的”目标里每次重新随机）
    local readyBest, readyScore = nil, math.huge
    local anyBest, anyScore = nil, math.huge
    for _, e in pairs(entities) do
        if isTargetValid(e) then
            local d = distTo(e, ex, ey, ez)
            if d <= CFG.Reach then
                local score = scoreTarget(e, d)
                if score < anyScore then
                    anyBest, anyScore = e, score
                end
                if isReady(e) and score < readyScore then
                    readyBest, readyScore = e, score
                end
            end
        end
    end
    return readyBest or anyBest
end

local function faceEntity(e, alpha)
    if not (okC and Controller.phys) then return end
    local ex, ey, ez = Controller.eye()
    local cx, cy, cz = pickAimPoint(e)
    if not cx then return end
    local yaw, pitch = anglesTo(cx - ex, cy - ey, cz - ez)
    if not yaw then return end
    local phys = Controller.phys
    if alpha and alpha < 1 then
        phys.yaw = lerpAngle(phys.yaw, yaw, alpha)
        phys.pitch = phys.pitch + (pitch - phys.pitch) * alpha
    else
        phys.yaw = yaw
        phys.pitch = pitch
    end
end

-- ─────────────────────────────────────────────────────
-- 4. 挂钩 computeMouseOver（只包普通函数，不碰元表）
-- ─────────────────────────────────────────────────────
local origCompute = nil
local hooked = false

local function install()
    if hooked or not okC or not Controller.computeMouseOver then return false end
    origCompute = Controller.computeMouseOver
    Controller.computeMouseOver = function(entities)
        -- 索敌单独 pcall：即使朝向/选点那一步出错，也不会把已找到的目标丢掉
        local okT, t = pcall(function()
            local active = CFG.Enabled and ((not CFG.Hold) or state.kaKeyDown)
            if active and (not Controller.inputLocked) and (not Controller.frozen) then
                return findNearest(entities)
            end
            return nil
        end)
        if okT and t then
            state.hasTarget = true
            state.targetId = t.id
            pcall(function()
                if CFG.View == "静默" then
                    local ex, ey, ez = Controller.eye()
                    local cx, cy, cz = pickAimPoint(t)
                    if cx then
                        state.silentYaw, state.silentPitch = anglesTo(cx - ex, cy - ey, cz - ez)
                        state.silentUntil = os.clock() + 0.3
                    end
                elseif CFG.View == "旋转" then
                    faceEntity(t, nil)
                end
            end)
            return { kind = "entity", id = t.id }
        end
        state.hasTarget = false
        state.targetId = nil
        state.silentUntil = 0
        return origCompute(entities)
    end
    hooked = true
    return true
end

local function uninstall()
    if hooked and origCompute then
        pcall(function() Controller.computeMouseOver = origCompute end)
    end
    hooked = false
end
install()

-- ─────────────────────────────────────────────────────
-- 4.5 包层（全部是包普通函数，不碰元表）
--   Move 包 = Shared.Net.packMove(...) → 控制器每 tick 调一次。
--   静默：把 yaw/pitch 换成目标的，摄像机/phys 不动。
--   暴击：攻击后 0.3 秒内伪造 fallDistance 并清掉 F_GROUND 位。
-- ─────────────────────────────────────────────────────
local origPackMove = okNet and NetMod and NetMod.packMove or nil
if origPackMove then
    NetMod.packMove = function(seq, tp, x, y, z, mx, my, mz, yaw, pitch, fall, flags)
        local now = os.clock()
        if state.lavaUntil > now and state.lavaYaw and state.lavaPitch then
            yaw = state.lavaYaw
            pitch = state.lavaPitch
        elseif CFG.View == "静默" and state.silentUntil > now and state.silentYaw and state.silentPitch then
            yaw = state.silentYaw
            pitch = state.silentPitch
        end
        local critArmed = CFG.CritSpoof and (
            (now - state.lastAttackAt) < CFG.CritWindow
            or (CFG.Enabled and state.hasTarget)
            or (state.kaKeyDown == true)
        )
        if critArmed then
            if fall < CFG.CritFall then fall = CFG.CritFall end
            if CFG.CritMy and CFG.CritMy ~= 0 and my > CFG.CritMy then
                my = CFG.CritMy
            end
            local ground = (NetMod.F_GROUND or 1)
            if flags % (ground * 2) >= ground then
                flags = flags - ground
            end
        end
        return origPackMove(seq, tp, x, y, z, mx, my, mz, yaw, pitch, fall, flags)
    end
end

-- 攻击时间戳：Controller.act("attack", ...) 时记一笔，供暴击伪装窗口用
local origAct = okC and Controller.act or nil
if origAct then
    Controller.act = function(...)
        local action = ...
        if action == "attack" then
            state.lastAttackAt = os.clock()
        end
        return origAct(...)
    end
end

-- 无击退：受伤窗口内忽略服务器下发的 vel（onVelocity）
local origOnVelocity = okC and Controller.onVelocity or nil
if origOnVelocity then
    Controller.onVelocity = function(x, y, z)
        if CFG.NoKB then
            local recentHurt = (Controller.hurtTime or 0) > 0 or (os.clock() - state.lastHurtAt) < 0.5
            if recentHurt then
                state.kbBlocked = (state.kbBlocked or 0) + 1
                return
            end
        end
        return origOnVelocity(x, y, z)
    end
end
local origOnHurt = okC and Controller.onHurt or nil
if origOnHurt then
    Controller.onHurt = function(...)
        state.lastHurtAt = os.clock()
        return origOnHurt(...)
    end
end

-- ─────────────────────────────────────────────────────
-- 4.6 兔子跳：包 Shared.Physics.tick（Controller 每 tick 调 Phys.tick(phys, input)）
--   - 把 input.jump 强制为 true，落地前把 jumpTicks 清零 → 落地当帧就起跳
--   - 起跳当帧：原版会乘一次地面摩擦(0.546)，这里把水平速度除回去 → 像 MC 一样保留动量
--   - 空中：可选自动 strafe —— 沿当前速度方向每 tick 加一点速度，封顶 BhopMax
-- ─────────────────────────────────────────────────────
local origPhysTick = okPhys and PhysMod and PhysMod.tick or nil
if origPhysTick then
    PhysMod.tick = function(phys, input)
        if not (okC and (CFG.Bhop or CFG.Orbit) and Controller.alive and phys == Controller.phys and type(input) == "table") then
            return origPhysTick(phys, input)
        end
        local ok, err = pcall(function()
            -- 环绕（TP 版）：锁定一个目标一直跟着，每 tick 沿圆把位置传过去，高度取目标当前高度
            if CFG.Orbit and okV and Views and Views.list then
                local t = state.orbitTargetId and Views.list[state.orbitTargetId] or nil
                if t and (not t.alive) then t = nil end
                if t then
                    local ex2, ey2, ez2 = Controller.eye()
                    if distTo(t, ex2, ey2, ez2) > CFG.OrbitRange * 1.6 then t = nil end
                end
                if not t then
                    -- 没目标或目标跑远了：优先锁 KillAura 当前目标，否则在范围内找最近的
                    local cand = state.targetId and Views.list[state.targetId] or nil
                    local ex2, ey2, ez2 = Controller.eye()
                    if not (cand and cand.alive and distTo(cand, ex2, ey2, ez2) <= CFG.OrbitRange) then
                        local bd = math.huge
                        for _, e in pairs(Views.list) do
                            if isTargetValid(e) then
                                local d = distTo(e, ex2, ey2, ez2)
                                if d <= CFG.OrbitRange and d < bd then
                                    bd = d
                                    cand = e
                                end
                            end
                        end
                    end
                    if cand then
                        t = cand
                        state.orbitTargetId = cand.id
                        state.orbitAngle = nil
                    end
                end
                if t and t.alive then
                    local r = math.max(CFG.OrbitRadius or 2, 0.5)
                    local dx0, dz0 = phys.x - t.x, phys.z - t.z
                    local d0 = math.sqrt(dx0 * dx0 + dz0 * dz0)
                    local ang = state.orbitAngle
                    if not ang then
                        ang = (d0 > 0.05) and math.atan2(dz0, dx0) or 0
                    end
                    local dir = (CFG.OrbitDir == "顺时针") and 1 or -1
                    local spd = CFG.OrbitSpeed or 10
                    ang = ang + (spd / r) * 0.05 * dir
                    state.orbitAngle = ang
                    local nx = t.x + math.cos(ang) * r
                    local nz = t.z + math.sin(ang) * r
                    -- 高度每 tick 跟目标对齐
                    local ny = t.y or phys.y
                    -- 直接改 phys 位置，随本 tick 的 Move 包发出去（不走 onTeleport / 不递增 tpSeq）
                    -- 之前每 tick 调 onTeleport 会把 tpSeq 一直+1，服务端不认，位置没同步 → KillAura 打不到人
                    phys.x = nx
                    phys.y = ny
                    phys.z = nz
                    phys.mx = 0
                    phys.my = 0
                    phys.mz = 0
                    phys.fallDistance = 0
                else
                    state.orbitAngle = nil
                    state.orbitTargetId = nil
                end
            else
                state.orbitAngle = nil
                state.orbitTargetId = nil
            end

            local wasGround = phys.onGround
            local s0 = math.sqrt(phys.mx * phys.mx + phys.mz * phys.mz)
            local jumped = false
            if CFG.Bhop and wasGround and not phys.inWater and not phys.inLava then
                phys.jumpTicks = 0
                input.jump = true
                jumped = true
            end
            origPhysTick(phys, input)
            if not CFG.Bhop then return end
            if jumped then
                -- 把起跳当帧被乘掉的地面摩擦补回来
                local gk = 0.6 * 0.91
                if okWorld and World and okBlocks and Blocks then
                    local b = World.get(math.floor(phys.x), math.floor(phys.y) - 1, math.floor(phys.z)) or 0
                    local slip = (Blocks.SLIP and Blocks.SLIP[b + 1]) or 0.6
                    gk = slip * 0.91
                end
                if gk > 0.1 then
                    local k = 1 / gk
                    local s1 = math.sqrt(phys.mx * phys.mx + phys.mz * phys.mz)
                    if s1 > 1e-4 then
                        local cap = math.max(CFG.BhopMax, s0)
                        local ns = math.min(s1 * k, cap)
                        local f = ns / s1
                        phys.mx = phys.mx * f
                        phys.mz = phys.mz * f
                    end
                end
            elseif not wasGround and CFG.BhopStrafe and not phys.onGround then
                -- 读玩家当前输入（键盘/摇杆）：往哪个方向按，就沿那个方向的 strafe 加一点速度
                local fwd = tonumber(input.forward) or 0
                local str = tonumber(input.strafe) or 0
                local mag = math.sqrt(fwd * fwd + str * str)
                if mag > 0.15 then
                    local yawR = math.rad(phys.yaw or 0)
                    local sy, cy = math.sin(yawR), math.cos(yawR)
                    local dx = (str * cy - fwd * sy) / mag
                    local dz = (fwd * cy + str * sy) / mag
                    local s = math.sqrt(phys.mx * phys.mx + phys.mz * phys.mz)
                    local targetS = math.min(s + CFG.BhopAccel, math.max(CFG.BhopMax, s))
                    if targetS > s + 1e-5 then
                        local add = targetS - s
                        local vx, vz = phys.mx + dx * add, phys.mz + dz * add
                        local nv = math.sqrt(vx * vx + vz * vz)
                        if nv > CFG.BhopMax and nv > 1e-6 then
                            local k = CFG.BhopMax / nv
                            vx, vz = vx * k, vz * k
                        end
                        phys.mx, phys.mz = vx, vz
                    end
                end
            end
        end)
        if not ok then
            warn("[KA] physics wrapper err: " .. tostring(err))
            pcall(origPhysTick, phys, input)
        end
    end
end

-- ─────────────────────────────────────────────────────
-- 5. 独立 Aimbot
-- ─────────────────────────────────────────────────────
local fovCircle = nil
pcall(function()
    fovCircle = Drawing.new("Circle")
    fovCircle.Thickness = 1.5
    fovCircle.Color = Color3.fromRGB(120, 200, 255)
    fovCircle.Transparency = 0.55
    fovCircle.NumSides = 64
    fovCircle.Filled = false
    fovCircle.Visible = false
end)

local function aimFind()
    if not (okV and Views and Views.list) then return nil end
    local cam = workspace.CurrentCamera
    local center = cam.ViewportSize / 2
    local best, bestScore = nil, math.huge
    for _, e in pairs(Views.list) do
        if isTargetValid(e) then
            local cx, cy, cz = targetCenter(e)
            local sp, onScreen = cam:WorldToViewportPoint(Vector3.new(cx * 3, cy * 3, cz * 3))
            if onScreen and sp.Z > 0 then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d <= CFG.Aim.FOV and d < bestScore then
                    best, bestScore = e, d
                end
            end
        end
    end
    return best
end

local function aimStep()
    local active = CFG.Aim.Enabled and ((not CFG.Aim.Hold) or state.aimKeyDown)
    if fovCircle then
        fovCircle.Position = workspace.CurrentCamera.ViewportSize / 2
        fovCircle.Radius = CFG.Aim.FOV
        fovCircle.Visible = CFG.Aim.DrawFov and CFG.Aim.Enabled
    end
    if not active then
        state.aimTargetId = nil
        return
    end
    if not (okC and Controller.alive) then return end
    local t = aimFind()
    if not t then
        state.aimTargetId = nil
        return
    end
    state.aimTargetId = t.id
    local alpha = math.clamp(1 - CFG.Aim.Smooth, 0.04, 1)
    faceEntity(t, alpha)
end

-- ─────────────────────────────────────────────────────
-- 6. 强制第三人称（CameraCtl.pitThird 是游戏自己的第三人称开关）
-- ─────────────────────────────────────────────────────
local origPitThird = okCam and CamCtl and CamCtl.pitThird or false

local function stepThirdPerson()
    if okCam and CamCtl then
        CamCtl.pitThird = CFG.ThirdPerson or origPitThird
        if CFG.ThirdPerson then
            CamCtl.thirdK = 1
        end
    end
end

-- 自己算第三人称相机：游戏那套相机会被墙挡住缩到脸上（乱动/贴墙时就像没有第三人称）。
-- 这里在 Main 的 RenderStepped 之后覆写相机位置，保留最小距离，只做最远距离的碰撞裁剪。
local function thirdPersonCam()
    if not (CFG.ThirdPerson and okC and Controller.phys) then
        state.thirdEye = nil
        return
    end
    local phys = Controller.phys
    local ex, ey, ez = Controller.eye()
    -- 眼睛位置做指数平滑：游戏逻辑是 20Hz 固定步长，直接取 phys 位置每 3 帧跳一次，看起来一卡一卡
    local curEye = Vector3.new(ex * 3, ey * 3, ez * 3)
    local now = os.clock()
    local prevEye = state.thirdEye
    local dt = now - (state.thirdLast or now)
    state.thirdLast = now
    if not prevEye or (curEye - prevEye).Magnitude > 80 then
        prevEye = curEye
    end
    local k = 1 - math.exp(-math.max(dt, 0) * (CFG.CamSmooth or 25))
    local eyePos = prevEye:Lerp(curEye, k)
    state.thirdEye = eyePos
    local yr = math.rad(phys.yaw or 0)
    local pr = math.rad(phys.pitch or 0)
    local lx = -math.sin(yr) * math.cos(pr)
    local ly = -math.sin(pr)
    local lz = math.cos(yr) * math.cos(pr)
    local dist = math.clamp(CFG.ThirdDist or 4, 1, 10)
    if okWorld and World and okBlocks and Blocks then
        local hit = World.raycast(ex, ey, ez, -lx, -ly, -lz, dist, function(id)
            local b = Blocks.get(id)
            return b and b.solid and not b.invisible
        end)
        if hit then
            dist = math.max(math.min(dist, hit.dist - 0.15), 1.0)
        end
    end
    local camPos = eyePos + Vector3.new(-lx, -ly, -lz) * (dist * 3)
    workspace.CurrentCamera.CFrame = CFrame.lookAt(camPos, eyePos)
end

-- ─────────────────────────────────────────────────────
-- 7. ESP（节流，不每帧重建）
-- ─────────────────────────────────────────────────────
local espFolder = Instance.new("Folder")
espFolder.Name = "KA_ESP"
pcall(function() espFolder.Parent = gethui and gethui() or game:GetService("CoreGui") end)
local highlights = {}

local function clearEsp()
    for id, hl in pairs(highlights) do
        pcall(function() hl:Destroy() end)
        highlights[id] = nil
    end
end

local espAt = 0
local function stepEsp(now)
    if now - espAt < 0.35 then return end
    espAt = now
    local active = CFG.ESP and okV and Views and Views.list
    if not active then
        clearEsp()
        return
    end
    local seenIds = {}
    for id, e in pairs(Views.list) do
        if isTargetValid(e) and e.folder then
            seenIds[id] = true
            local hl = highlights[id]
            if not hl or not hl.Parent then
                hl = Instance.new("Highlight")
                hl.Name = "KA_HL"
                hl.Adornee = e.folder
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.FillColor = CFG.ESPColor
                hl.OutlineColor = CFG.ESPColor
                hl.FillTransparency = 0.72
                hl.OutlineTransparency = 0
                hl.Parent = espFolder
                highlights[id] = hl
            end
        end
    end
    for id, hl in pairs(highlights) do
        if not seenIds[id] then
            pcall(function() hl:Destroy() end)
            highlights[id] = nil
        end
    end
end

-- ─────────────────────────────────────────────────────
-- 8. 主循环
-- ─────────────────────────────────────────────────────
local conns = {}
conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
    local now = os.clock()
    local ok, err = pcall(function()
        -- 第三人称
        stepThirdPerson()

        -- 刀刀暴击（真·下落攻击）：有目标时自动起跳，只在下落中出手
        local critGateOK = true
        local phys = okC and Controller.phys or nil
        if CFG.Crit and okC and Controller.alive then
            if CFG.Enabled and state.hasTarget and phys then
                Controller.setKey("jump", true)
                state.critJump = true
                if phys.onGround then phys.jumpTicks = 0 end
                critGateOK = (not phys.onGround) and (phys.my or 0) < -0.02
            else
                if state.critJump then
                    state.critJump = false
                    pcall(function() Controller.setKey("jump", false) end)
                end
                critGateOK = false
            end
        end

        local targetEntity = (state.targetId and okV and Views and Views.list[state.targetId]) or nil

        -- 自动岩浆桶：有目标且在范围里 → 切到岩浆桶，朝目标脚下（脚下方块的上表面）用 use 包
        if CFG.AutoLava and okC and Controller.alive and not Controller.inputLocked
            and not Controller.frozen and state.hasTarget and targetEntity
            and now - state.lavaAt >= CFG.LavaCD and now >= (state.lavaBusyUntil or 0) then
            local ex, ey, ez = Controller.eye()
            local px = targetEntity.x
            local py = targetEntity.y - 0.45 * (targetEntity.scale or 1)
            local pz = targetEntity.z
            local dx, dy, dz = px - ex, py - ey, pz - ez
            if math.sqrt(dx * dx + dy * dy + dz * dz) <= CFG.LavaRange then
                local slot = nil
                for i = 1, 9 do
                    local st = Controller.hotbar[i]
                    if st and st.id == "lava_bucket" then slot = i break end
                end
                if slot then
                    local yaw, pitch = anglesTo(dx, dy, dz)
                    if yaw then
                        state.lavaYaw, state.lavaPitch = yaw, pitch
                        state.lavaUntil = now + 0.35
                        local prev = Controller.selected
                        if prev ~= slot then Controller.selectSlot(slot) end
                        Controller.act("use", slot, yaw, pitch)
                        Controller.act("swing")
                        state.lavaBusyUntil = now + 0.25
                        state.lavaAt = now
                        state.lavaCount = (state.lavaCount or 0) + 1
                        if prev and prev ~= slot then
                            task.delay(0.2, function()
                                if Controller.selected == slot then
                                    pcall(function() Controller.selectSlot(prev) end)
                                end
                            end)
                        end
                    end
                end
            end
        end

        -- KillAura 自动攻击
        local hurtGate = true
        if CFG.WaitHurt and targetEntity then
            hurtGate = (targetEntity.hurtTime or 0) <= 0
        end
        local busyGate = now >= (state.lavaBusyUntil or 0)
        local kaActive = CFG.Enabled and ((not CFG.Hold) or state.kaKeyDown)
        local canAttack = kaActive and okC and Controller.alive and not Controller.inputLocked
            and not Controller.frozen and not Controller.noClicks and state.hasTarget
            and critGateOK and busyGate
        if canAttack and hurtGate then
            local interval = 1 / math.max(CFG.CPS, 1)
            if CFG.Jitter then interval = interval * (0.85 + math.random() * 0.3) end
            -- 硬直期间不动 swingAt，硬直一结束就立刻打
            if now - state.swingAt >= interval then
                state.swingAt = now
                Controller.pressAttack()
                state.attacks = state.attacks + 1
            end
        end

        -- 独立 Aimbot
        aimStep()

        -- ESP
        if CFG.ESP then stepEsp(now) end
    end)
    if not ok and not getgenv().__KA_loopErr then
        getgenv().__KA_loopErr = err
        warn("[KA] 循环报错: " .. tostring(err))
    end
end)

pcall(function() RunService:UnbindFromRenderStep("KA_ThirdCam") end)
RunService:BindToRenderStep("KA_ThirdCam", Enum.RenderPriority.Camera.Value + 5, function()
    pcall(thirdPersonCam)
end)
conns[#conns + 1] = UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == Enum.KeyCode[CFG.Key] then
            if CFG.Hold then state.kaKeyDown = true else CFG.Enabled = not CFG.Enabled end
        end
        if input.KeyCode == Enum.KeyCode[CFG.Aim.Key] then
            if CFG.Aim.Hold then state.aimKeyDown = true else CFG.Aim.Enabled = not CFG.Aim.Enabled end
        end
    end
end)
conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == Enum.KeyCode[CFG.Key] and CFG.Hold then state.kaKeyDown = false end
        if input.KeyCode == Enum.KeyCode[CFG.Aim.Key] and CFG.Aim.Hold then state.aimKeyDown = false end
    end
end)

local Window

-- ─────────────────────────────────────────────────────
-- 10. 清理（放在 UI 之前定义：即使 UI 创建失败，下一次执行也能先卸载）
-- ─────────────────────────────────────────────────────
getgenv().__KA_cleanup = function()
    uninstall()
    if origPackMove and okNet and NetMod then pcall(function() NetMod.packMove = origPackMove end) end
    if origAct and okC then pcall(function() Controller.act = origAct end) end
    if origOnVelocity and okC then pcall(function() Controller.onVelocity = origOnVelocity end) end
    if origOnHurt and okC then pcall(function() Controller.onHurt = origOnHurt end) end
    if origPhysTick and okPhys and PhysMod then pcall(function() PhysMod.tick = origPhysTick end) end
    pcall(function() RunService:UnbindFromRenderStep("KA_ThirdCam") end)
    if state.bhopHeld and okC then pcall(function() Controller.setKey("jump", false) end) end
    if state.critJump and okC then pcall(function() Controller.setKey("jump", false) end) end
    if okCam and CamCtl then pcall(function() CamCtl.pitThird = origPitThird end) end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    clearEsp()
    pcall(function() espFolder:Destroy() end)
    if Window then pcall(function() Window:Destroy() end) end
    getgenv().__KA_Window = nil
end

-- ─────────────────────────────────────────────────────
-- 9. UI（WindUI）
-- ─────────────────────────────────────────────────────
getgenv().VW_WindUI = nil
local WindUI = nil
if not WindUI then
    -- 旧的 WindUI 库对象已丢弃，先把它的 ScreenGui 清干净再重新加载
    pcall(function()
        local hui = gethui and gethui() or game:GetService("CoreGui")
        for _, g in ipairs(hui:GetChildren()) do
            if g.Name == "WindUI" or string.find(g.Name, "^WindUI/") then g:Destroy() end
        end
    end)
    local ok, lib = pcall(function()
        if typeof(isfile) == "function" and isfile("WindUI_dist.lua") then
            return loadstring(readfile("WindUI_dist.lua"))()
        end
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
    end)
    if ok and lib then
        WindUI = lib
        getgenv().VW_WindUI = lib
    else
        warn("[KA] WindUI 加载失败: " .. tostring(lib))
    end
end

if WindUI then
    Window = WindUI:CreateWindow({
        Title = "CRATER · PvP",
        Icon = "sword",
        Folder = "CraterKA",
        Size = UDim2.fromOffset(500, 440),
        Theme = "Dark",
        Transparent = true,
        SideBarWidth = 110,
        HideSearchBar = true,
        OpenButton = {
            Title = "KA",
            Enabled = true,
            Draggable = true,
            Scale = 0.6,
            CornerRadius = UDim.new(1, 0),
        },
    })
    getgenv().__KA_Window = Window

    -- 光环页
    local tab = Window:Tab({ Title = "光环", Icon = "crosshair" })
    local sec = tab:Section({ Title = "KillAura" })
    sec:Toggle({
        Title = "启用 KillAura",
        Desc = "范围内自动攻击最近的敌人",
        Value = CFG.Enabled,
        Flag = "KaOn",
        Callback = function(v) CFG.Enabled = v end,
    })
    sec:Keybind({ Title = "开关按键", Value = CFG.Key, Callback = function(k) CFG.Key = k end })
    sec:Toggle({ Title = "按住才生效", Value = CFG.Hold, Callback = function(v) CFG.Hold = v end })
    sec:Slider({
        Title = "CPS", Desc = "每秒攻击次数", Step = 1, IsTextbox = true,
        Value = { Min = 1, Max = 20, Default = CFG.CPS },
        Callback = function(v) CFG.CPS = v end,
    })
    sec:Slider({
        Title = "范围", Desc = "眼睛到目标碰撞盒最近点的格数（服务端约 3.1）", Step = 0.1, IsTextbox = true,
        Value = { Min = 1, Max = 4.5, Default = CFG.Reach },
        Callback = function(v) CFG.Reach = v end,
    })
    sec:Dropdown({
        Title = "视角模式",
        Desc = "旋转 = 镜头转过去；静默 = 镜头不动，只在 Move 包里伪造朝向；关闭 = 原样发包",
        Values = { "旋转", "静默", "关闭" },
        Value = CFG.View,
        Flag = "ViewMode",
        Callback = function(v) CFG.View = v end,
    })
    sec:Toggle({
        Title = "部位可见优先",
        Desc = "打头/胸/腿/盒子最近点里视线能到的那个，全被挡再退最近点",
        Value = CFG.LOS, Callback = function(v) CFG.LOS = v end,
    })
    sec:Toggle({
        Title = "等受伤间隔",
        Desc = "目标还在受伤硬直(hurtTime)里就不打，硬直一结束立刻出手",
        Value = CFG.WaitHurt, Flag = "WaitHurt",
        Callback = function(v) CFG.WaitHurt = v end,
    })
    sec:Toggle({
        Title = "攻击间隔抖动", Desc = "±15% 随机，别整整齐齐",
        Value = CFG.Jitter, Callback = function(v) CFG.Jitter = v end,
    })

    -- 自瞄页
    local aimTab = Window:Tab({ Title = "自瞄", Icon = "target" })
    local aimSec = aimTab:Section({ Title = "Aimbot" })
    aimSec:Toggle({
        Title = "启用 Aimbot",
        Desc = "只在准星附近的 FOV 内锁人",
        Value = CFG.Aim.Enabled,
        Flag = "AimOn",
        Callback = function(v) CFG.Aim.Enabled = v end,
    })
    aimSec:Keybind({ Title = "自瞄按键", Value = CFG.Aim.Key, Callback = function(k) CFG.Aim.Key = k end })
    aimSec:Toggle({ Title = "按住才生效", Value = CFG.Aim.Hold, Callback = function(v) CFG.Aim.Hold = v end })
    aimSec:Slider({
        Title = "FOV 半径", Desc = "像素", Step = 5, IsTextbox = true,
        Value = { Min = 20, Max = 700, Default = CFG.Aim.FOV },
        Callback = function(v) CFG.Aim.FOV = v end,
    })
    aimSec:Slider({
        Title = "平滑", Desc = "0 = 瞬间锁头，1 = 很慢", Step = 0.01, IsTextbox = true,
        Value = { Min = 0, Max = 0.95, Default = CFG.Aim.Smooth },
        Callback = function(v) CFG.Aim.Smooth = v end,
    })
    aimSec:Toggle({
        Title = "显示 FOV 圈", Value = CFG.Aim.DrawFov,
        Callback = function(v) CFG.Aim.DrawFov = v end,
    })

    -- 目标页
    local tgt = Window:Tab({ Title = "目标", Icon = "users" })
    local tgtSec = tgt:Section({ Title = "过滤（光环和自瞄共用）" })
    tgtSec:Dropdown({
        Title = "目标类型", Values = { "全部", "僵尸", "玩家" },
        Value = CFG.Target, Flag = "TargetKind",
        Callback = function(v) CFG.Target = v end,
    })
    tgtSec:Dropdown({
        Title = "优先级", Values = { "最近", "血最少", "随机" },
        Value = CFG.Priority, Flag = "Priority",
        Callback = function(v) CFG.Priority = v end,
    })
    tgtSec:Toggle({ Title = "只打存活的", Value = CFG.AliveOnly, Callback = function(v) CFG.AliveOnly = v end })
    tgtSec:Toggle({
        Title = "只打已见的", Desc = "只打服务端快照里下发的实体",
        Value = CFG.SeenOnly, Callback = function(v) CFG.SeenOnly = v end,
    })

    -- 显示页
    local viewTab = Window:Tab({ Title = "显示", Icon = "eye" })
    local viewSec = viewTab:Section({ Title = "相机" })
    viewSec:Toggle({
        Title = "强制第三人称",
        Desc = "保持游戏的 pitThird/thirdK，并自己接管相机（贴墙不会缩回第一人称）",
        Value = CFG.ThirdPerson,
        Flag = "ThirdOn",
        Callback = function(v) CFG.ThirdPerson = v end,
    })
    viewSec:Slider({
        Title = "相机距离", Desc = "第三人称离角色的格数", Step = 0.5, IsTextbox = true,
        Value = { Min = 1, Max = 8, Default = CFG.ThirdDist },
        Callback = function(v) CFG.ThirdDist = v end,
    })
    viewSec:Slider({
        Title = "相机平滑", Desc = "越大越跟手，越小越顺（每秒收敛比例）", Step = 1, IsTextbox = true,
        Value = { Min = 5, Max = 80, Default = CFG.CamSmooth },
        Callback = function(v) CFG.CamSmooth = v end,
    })
    local espSec = viewTab:Section({ Title = "ESP" })
    espSec:Toggle({
        Title = "目标高亮", Value = CFG.ESP,
        Flag = "EspOn", Callback = function(v) CFG.ESP = v end,
    })
    espSec:Colorpicker({
        Title = "高亮颜色", Default = CFG.ESPColor,
        Callback = function(c) CFG.ESPColor = c end,
    })

    local moveTab = Window:Tab({ Title = "移动", Icon = "footprints" })
    local moveSec = moveTab:Section({ Title = "兔子跳" })
    moveSec:Toggle({
        Title = "启用兔子跳",
        Desc = "自动按住跳跃，落地当帧立刻再跳",
        Value = CFG.Bhop, Flag = "BhopOn",
        Callback = function(v) CFG.Bhop = v end,
    })
    moveSec:Toggle({
        Title = "Strafe 空中加速",
        Desc = "空中每 tick 沿速度方向加一点速度（自动 perfect strafe）",
        Value = CFG.BhopStrafe,
        Callback = function(v) CFG.BhopStrafe = v end,
    })
    moveSec:Slider({
        Title = "空中加速/每 tick", Step = 0.002, IsTextbox = true,
        Value = { Min = 0, Max = 0.06, Default = CFG.BhopAccel },
        Callback = function(v) CFG.BhopAccel = v end,
    })
    moveSec:Slider({
        Title = "速度上限", Desc = "格/tick（走路 0.1，疾跑 0.13）", Step = 0.01, IsTextbox = true,
        Value = { Min = 0.1, Max = 0.8, Default = CFG.BhopMax },
        Callback = function(v) CFG.BhopMax = v end,
    })
    local orbitSec = moveTab:Section({ Title = "环绕目标" })
    orbitSec:Toggle({
        Title = "自动环绕 (TP)",
        Desc = "锁定一个目标持续跟随并沿圆周传送绕它转，高度跟目标对齐",
        Value = CFG.Orbit, Flag = "OrbitOn",
        Callback = function(v) CFG.Orbit = v end,
    })
    orbitSec:Slider({
        Title = "环绕速度", Desc = "沿圆周的格/秒", Step = 1, IsTextbox = true,
        Value = { Min = 2, Max = 40, Default = CFG.OrbitSpeed },
        Callback = function(v) CFG.OrbitSpeed = v end,
    })
    orbitSec:Slider({
        Title = "环绕半径", Desc = "格", Step = 0.1, IsTextbox = true,
        Value = { Min = 1, Max = 4, Default = CFG.OrbitRadius },
        Callback = function(v) CFG.OrbitRadius = v end,
    })
    orbitSec:Slider({
        Title = "启动距离", Desc = "目标在这个距离内才启动环绕", Step = 0.5, IsTextbox = true,
        Value = { Min = 2, Max = 12, Default = CFG.OrbitRange },
        Callback = function(v) CFG.OrbitRange = v end,
    })
    orbitSec:Dropdown({
        Title = "环绕方向", Values = { "逆时针", "顺时针" },
        Value = CFG.OrbitDir,
        Callback = function(v) CFG.OrbitDir = v end,
    })
    local fightSec = moveTab:Section({ Title = "防御 / 攻击" })
    fightSec:Toggle({
        Title = "无击退",
        Desc = "受伤后 0.5 秒内忽略服务器 vel 击退",
        Value = CFG.NoKB, Flag = "NoKB",
        Callback = function(v) CFG.NoKB = v end,
    })
    fightSec:Toggle({
        Title = "刀刀暴击",
        Desc = "自动跳起，只在下落中出手（原版下落暴击判定）",
        Value = CFG.Crit, Flag = "CritOn",
        Callback = function(v) CFG.Crit = v end,
    })
    fightSec:Toggle({
        Title = "暴击包伪装",
        Desc = "实验性：Move 包里伪造 fallDistance / my / 去掉落地标记",
        Value = CFG.CritSpoof, Flag = "CritSpoof",
        Callback = function(v) CFG.CritSpoof = v end,
    })
    fightSec:Slider({
        Title = "暴击伪装下落距离", Step = 0.1, IsTextbox = true,
        Value = { Min = 0.2, Max = 3, Default = CFG.CritFall },
        Callback = function(v) CFG.CritFall = v end,
    })

    local lavaTab = Window:Tab({ Title = "岩浆", Icon = "flame" })
    local lavaSec = lavaTab:Section({ Title = "自动岩浆桶" })
    lavaSec:Toggle({
        Title = "自动倒在敌人脚下",
        Desc = "切到 lava_bucket，朝目标脚下方块用 use 包（静默伪装视角，不转镜头）",
        Value = CFG.AutoLava, Flag = "AutoLava",
        Callback = function(v) CFG.AutoLava = v end,
    })
    lavaSec:Slider({
        Title = "触发距离", Desc = "眼睛到目标脚边的格数", Step = 0.2, IsTextbox = true,
        Value = { Min = 1.5, Max = 4.5, Default = CFG.LavaRange },
        Callback = function(v) CFG.LavaRange = v end,
    })
    lavaSec:Slider({
        Title = "冷却", Desc = "两次倒岩浆之间的秒数", Step = 0.1, IsTextbox = true,
        Value = { Min = 0.3, Max = 3, Default = CFG.LavaCD },
        Callback = function(v) CFG.LavaCD = v end,
    })
    lavaSec:Paragraph({
        Title = "说明",
        Desc = "一次性岩浆桶被服务端消耗后会自动刷新（击杀敌人）。倒的时候会暂停 KillAura 约 0.25 秒并临时切换到岩浆桶槽位，然后切回原来的槽位。",
    })

    local cfgTab = Window:Tab({ Title = "配置", Icon = "save" })
    local cfgSec = cfgTab:Section({ Title = "配置存档" })
    local cfgName = "default"
    cfgSec:Input({
        Title = "配置名",
        Placeholder = "default",
        Value = "default",
        Flag = "ConfigName",
        Callback = function(text)
            if text and text ~= "" then cfgName = text end
        end,
    })
    cfgSec:Button({
        Title = "保存配置",
        Icon = "save",
        Callback = function()
            local ok, err = saveConfig(cfgName)
            if WindUI and WindUI.Notify then
                pcall(function()
                    WindUI:Notify({
                        Title = ok and "已保存" or "保存失败",
                        Content = ok and ("配置 " .. cfgName) or tostring(err),
                        Duration = 2,
                    })
                end)
            end
        end,
    })
    cfgSec:Button({
        Title = "读取配置",
        Icon = "folder-open",
        Callback = function()
            local ok, err = loadConfig(cfgName)
            if WindUI and WindUI.Notify then
                pcall(function()
                    WindUI:Notify({
                        Title = ok and "已读取" or "读取失败",
                        Content = ok and ("配置 " .. cfgName .. " 已生效（面板数值需重新注入后刷新显示）") or tostring(err),
                        Duration = 3,
                    })
                end)
            end
        end,
    })
    cfgSec:Paragraph({
        Title = "说明",
        Desc = "配置保存到执行器工作区 CraterKA_<名字>.json，覆盖 CFG 里的所有值（含 Aim 子表、颜色）。读取后功能立即生效；面板上的控件显示要重新注入才同步。",
    })

    local infoTab = Window:Tab({ Title = "说明", Icon = "info" })
    infoTab:Paragraph({
        Title = "原理",
        Desc = "KillAura：包游戏自己的 Controller.computeMouseOver（只包普通函数，不 hook 元表），返回范围内最近目标；再按 CPS 调 pressAttack()，攻击走游戏原本的 act(\"attack\", id, slot, viewSnapTick)。Aimbot：独立读 Views.list，把 phys.yaw/pitch 平滑拧向目标。转向公式按 CameraCtl 的相机矩阵反推。",
    })
end

print("[KA] v2.11 已加载 · Controller=" .. tostring(okC) .. " · Views=" .. tostring(okV) ..
    " · CameraCtl=" .. tostring(okCam) ..
    " · 实体=" .. tostring(okV and (function() local n = 0 for _ in pairs(Views.list) do n = n + 1 end return n end)() or -1) ..
    " · 存活=" .. tostring(okC and Controller.alive) .. " · 窗口=" .. tostring(Window ~= nil))
