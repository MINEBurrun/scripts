-- vl-lifesteal-killaura.luau  v1.3
-- 游戏：生命偷取对战（placeId 71223500468569，VL 框架）
-- 移植 crater-killaura 的 KillAura / Aimbot / ESP / 配置存档思路，按本作服务端校验改写：
--   Attack:FireServer(target, direction, sprinting, airSwing, {o=origin, t=targetRootPos, s=state, q=seq})
--   服务端校验（实测 + Config.Combat）：
--     · 方向必须打到目标碰撞盒，否则 HitConfirm rejected=true
--     · 距离 = 3 格 = 9 studs（ReachBlocks*BlockSize），远了直接 rejected
--     · claim.o 与真实眼睛位置差 3 → 不掉血；claim.t 与目标位置差 5 → 不掉血
--     · 有目标时 airSwing=true → 不掉血
--     · 目标有 0.5s 受击无敌、武器有冷却；攻击太快只出小伤害/0
--   基础攻击仍只发"合法包"：真实 o/t/s、方向对准碰撞盒、距离 ≤ 9、等无敌和冷却。
--   不读写进程内存、不伪造伤害；v1.2 的可选绕过只替换客户端模块函数/收包回调，
--   默认关闭的绕过不会改变移动。
-- v1.2：武器冷却自动适配、无击退/无攻击减速尝试、兔子跳、暴击包伪装，
--       安全区静默快速挖矿（Start+Finish 极短间隔，支持连续挖多个）、
--       静默自动吃食物（默认直接用远程，不开 UI / 不播动画）。
-- v1.3：目标信息卡（头像 / 心数 / 护甲值 / 装备图标 / 命中动画）、
--       兔子跳改用移动输入检测（触摸摇杆也能跳）、移速倍率开关（本地 SpeedMult）。

-- ─────────────────────────────────────────────────────
-- 0. 清理上一版
-- ─────────────────────────────────────────────────────
if getgenv().__VLKA_cleanup then
    pcall(getgenv().__VLKA_cleanup)
    getgenv().__VLKA_cleanup = nil
end
if getgenv().__VLKA_Window then
    pcall(function() getgenv().__VLKA_Window:Destroy() end)
    getgenv().__VLKA_Window = nil
end
pcall(function()
    local hui = (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "VLKA_TargetHud" then
            pcall(function() g:Destroy() end)
        end
    end
end)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local VIM = game:GetService("VirtualInputManager")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local VL = RS:FindFirstChild("VL")
local VLClient = LP.PlayerScripts:FindFirstChild("VLClient")

local okRules, Rules = false, nil
local okGrid, Grid = false, nil
local okCombatCfg, CombatCfg = false, nil
local okItems, ItemsCfg = false, nil
local okBlockCfg, BlockCfg = false, nil
local okHungerCfg, HungerCfg = false, nil
local okMapBlocks, MapBlocks = false, nil
local okBlocksCfg, BlocksCfg = false, nil
local okHudIcons, HudIcons = false, nil
if VL then
    okRules, Rules = pcall(require, VL:FindFirstChild("Shared") and VL.Shared:FindFirstChild("Rules"))
    okGrid, Grid = pcall(require, VL:FindFirstChild("Shared") and VL.Shared:FindFirstChild("Grid"))
    okMapBlocks, MapBlocks = pcall(require, VL:FindFirstChild("Shared") and VL.Shared:FindFirstChild("MapBlocks"))
    okCombatCfg, CombatCfg = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("Combat"))
    okItems, ItemsCfg = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("Items"))
    okBlockCfg, BlockCfg = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("BlockBreaking"))
    okHungerCfg, HungerCfg = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("Hunger"))
    okBlocksCfg, BlocksCfg = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("Blocks"))
    okHudIcons, HudIcons = pcall(require, VL:FindFirstChild("Config") and VL.Config:FindFirstChild("HudIcons"))
end

local okState, State = false, nil
local okCombat, Combat = false, nil
if VLClient then
    local modules = VLClient:FindFirstChild("Modules")
    if modules then
        okState, State = pcall(require, modules:FindFirstChild("State"))
        okCombat, Combat = pcall(require, modules:FindFirstChild("Combat"))
    end
end

local Remotes = RS:FindFirstChild("VLRemotes")
local AttackRemote = Remotes and Remotes:FindFirstChild("Attack")
local HitConfirm = Remotes and Remotes:FindFirstChild("HitConfirm")
local Hurt = Remotes and Remotes:FindFirstChild("Hurt")
local Swung = Remotes and Remotes:FindFirstChild("Swing")
local InvMove = Remotes and Remotes:FindFirstChild("InvMove")
local EatStart = Remotes and Remotes:FindFirstChild("EatStart")
local EatFinish = Remotes and Remotes:FindFirstChild("EatFinish")
local EatCancel = Remotes and Remotes:FindFirstChild("EatCancel")
local BlockStart = Remotes and Remotes:FindFirstChild("BlockBreakStart")
local BlockFinish = Remotes and Remotes:FindFirstChild("BlockBreakFinish")
local BlockCancel = Remotes and Remotes:FindFirstChild("BlockBreakCancel")
local BlockAck = Remotes and Remotes:FindFirstChild("BlockAck")
local BlockDeny = Remotes and Remotes:FindFirstChild("BlockDeny")
local SafeMineReward = Remotes and Remotes:FindFirstChild("SafeMineReward")
local ImpulseRemote = Remotes and Remotes:FindFirstChild("Impulse")

-- 从 Combat.attack 的 upvalue 里找 controller（不依赖 upvalue 顺序，也不碰元表）
local controller = nil
local function findController()
    if not okCombat or type(Combat.attack) ~= "function" then return nil end
    for i = 1, 40 do
        local ok, a, b = pcall(debug.getupvalue, Combat.attack, i)
        if not ok then break end
        if a == nil and b == nil then break end
        for _, v in ipairs({ a, b }) do
            if type(v) == "table" and v.Perspective and v.Movement and v.State then
                return v
            end
        end
    end
    return nil
end
controller = findController()

local Perspective = controller and controller.Perspective or nil
local Movement = controller and controller.Movement or nil
local CameraFX = controller and controller.CameraFX or nil
local UI = controller and controller.UI or nil

-- ─────────────────────────────────────────────────────
-- 1. 配置
-- ─────────────────────────────────────────────────────
local CFG = {
    -- KillAura
    Enabled = true,
    Key = "F",
    Hold = false,
    CPS = 2,             -- 上限；实际还会被武器冷却 / 受击无敌限制
    AutoCooldown = true, -- 每次出手读取当前武器的真实 cooldown 和客户端充能
    Reach = 8.5,         -- 眼睛到碰撞盒入口的距离，服务端上限约 9
    Target = "全部",      -- 全部 / 玩家 / 机器人 / 怪物
    Priority = "最近",    -- 最近 / 血最少 / 随机
    LosOnly = true,      -- 只打视线能到的（墙后不打）
    WaitHurt = true,     -- 等目标 0.5s 受击无敌结束
    Jitter = true,       -- 间隔只追加 0~12% 随机，不会早于安全间隔
    View = "旋转",        -- 旋转 / 静默 / 关闭
    AutoWeapon = false,  -- 手里不是武器时自动切到武器槽
    Crit = false,        -- 真·下落暴击：自动跳，只在下落中出手
    -- Aimbot
    Aim = {
        Enabled = false,
        Key = "R",
        Hold = true,
        FOV = 220,
        Smooth = 0.35,
        VisibleOnly = true,
        DrawFov = true,
        Range = 300,
    },
    -- 相机
    ThirdPerson = false,
    -- ESP
    ESP = {
        Enabled = true,
        Range = 200,
        VisibleColor = Color3.fromRGB(80, 170, 255),
        HiddenColor = Color3.fromRGB(255, 72, 72),
    },
    -- 静默背包管理（只发 InvMove，不打开任何 UI）
    Inv = {
        Enabled = true,
        EquipArmor = true,
        SwordToSlot1 = true,
        Interval = 0.8,
    },
    -- 绕过尝试（每一项单独开关；生效与否见面板说明）
    Bypass = {
        NoKnockback = false, -- 丢弃服务端 Hurt 下发的击退
        NoSlowdown = false,  -- 取消冲砍命中后的攻击者减速
        Bhop = false,        -- 落地自动跳
        AutoSprint = false,  -- 兔子跳时自动按住冲刺键
        CritSpoof = false,   -- 平地伪造下落状态，尝试骗暴击
        SpeedMul = 1.0,      -- 本地覆盖 SpeedMult；1 = 关闭
    },
    -- 目标信息卡（打玩家时显示头像 / 血 / 护甲）
    TargetHud = {
        Enabled = true,
        PlayersOnly = true,  -- 只显示玩家目标
        Duration = 5,        -- 最后一次看到/命中后保留几秒
        HitAnim = true,      -- 命中时头像抖动 + 红闪 + 伤害数字
    },
    -- 安全区矿洞快速挖矿（直接发 BlockBreakStart/Finish）
    Mine = {
        Enabled = false,
        OreOnly = false,     -- false=连石头一起挖，打开矿脉更快
        Radius = 13,         -- 眼睛到矿块中心，服务器上限 13.5
        PairGap = 0.06,      -- Start 到 Finish 的间隔
        CycleGap = 0.08,     -- 一块完成到下一块开始
        AutoPickaxe = true,  -- 自动选中最好的镐
    },
    -- 静默吃食物
    Eat = {
        Enabled = true,
        Threshold = 10,      -- 饱食度 <= 此值时自动吃
        Fast = true,         -- 用服务器容差把 1.6s 压到约 1.43s
        UseOffhand = true,   -- 副手有食物就直接从副手吃，不切主手
        Interval = 0.5,
    },
    Debug = false,
}
getgenv().__VLKA_CFG = CFG

-- ─────────────────────────────────────────────────────
-- 1.5 配置存档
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
    return "VLKA_" .. tostring(name) .. ".json"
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
    if CFG.Reach > 9 then CFG.Reach = 9 end
    return true
end

-- ─────────────────────────────────────────────────────
-- 2. 状态 / 事件
-- ─────────────────────────────────────────────────────
local state = {
    kaKeyDown = false,
    aimKeyDown = false,
    seq = 500000 + math.random(0, 100000),
    lastAttackAt = -10,
    lastSelectAt = -10,
    lastHurt = setmetatable({}, { __mode = "k" }),
    backoff = setmetatable({}, { __mode = "k" }),
    rand = setmetatable({}, { __mode = "k" }),
    pending = {},
    target = nil,
    attacks = 0,
    hits = 0,
    rejects = 0,
    jumpStarted = false,
    jumpKeyDown = false,
    attackedThisJump = false,
    jumpAt = 0,
    lastAutoSwitch = -10,
    invLast = -10,
    invBackoff = 0,
    invMoves = 0,
    -- 武器冷却 / 攻击节奏
    curCooldown = 0,
    curCharge = 0,
    critHits = 0,
    normalHits = 0,
    -- 绕过 / 反击退
    kbIncoming = 0,
    kbBlocked = 0,
    slowBlocked = 0,
    bhopJumps = 0,
    sprintHeldByScript = false,
    -- 静默进食
    eatPhase = "idle",   -- idle / starting / eating / finishing
    eatAt = 0,
    eatSlot = nil,
    eatPrevSel = nil,
    eatOffhand = false,
    eatLast = -10,
    eatBackoff = 0,
    eatCount = 0,
    eatFails = 0,
    -- 快速挖矿
    mineBusy = false,
    minePhase = "idle", -- idle / started / finishing
    mineSeq = 100000 + math.random(0, 800000),
    mineAt = 0,
    mineFinishAt = 0,
    mineTarget = nil,
    mineLast = -10,
    mineBackoff = 0,
    mineStarts = 0,
    mineFinishes = 0,
    mineFails = 0,
    mineRewards = 0,
    mineSkip = {},
    minePrevSel = nil,
    mineScanAt = 0,
    mineCands = {},
    lastEsp = 0,
    espCache = {},
    origPerspective = nil,
    forcedThird = false,
    stopped = false,
    err = nil,
}
getgenv().__VLKA = { CFG = CFG, state = state, events = {}, saveConfig = saveConfig, loadConfig = loadConfig }

local EVENTS = getgenv().__VLKA.events
local function now() return os.clock() end
local function logEvent(text)
    EVENTS[#EVENTS + 1] = { t = now(), text = text }
    if #EVENTS > 80 then table.remove(EVENTS, 1) end
    if CFG.Debug then print("[VLKA] " .. text) end
end

-- ─────────────────────────────────────────────────────
-- 2.5 目标信息卡
--   头像 / 名字 / 心数 / 护甲值 / 四件装备 / 血量条
--   命中时头像抖动 + 红闪 + 伤害数字（HitConfirm / Hurt 触发）
-- ─────────────────────────────────────────────────────
local HUD_ARMOR_ORDER = { "helmet", "chestplate", "leggings", "boots" }

local function hudArmorParse(sig)
    local out = {}
    for raw in string.gmatch(sig or "", "([^,]+)") do
        if raw ~= "" then
            local broken = false
            local id = raw
            if string.sub(raw, -1) == "*" then
                broken = true
                id = string.sub(raw, 1, -2)
            end
            local def = okItems and ItemsCfg and ItemsCfg.Defs and ItemsCfg.Defs[id]
            local piece = def and def.piece or nil
            if not piece then
                for _, name in ipairs(HUD_ARMOR_ORDER) do
                    if string.find(id, name, 1, true) then piece = name; break end
                end
            end
            if piece then
                out[piece] = { id = id, def = def, broken = broken }
            end
        end
    end
    return out
end

local function hudArmorDefense(armor)
    local total = 0
    for _, info in pairs(armor) do
        local ar = info.def and info.def.armor
        total = total + (tonumber(ar and ar.defense) or 0)
    end
    return total
end

local Hud = {
    target = nil,
    player = nil,
    shownAt = 0,
    lastSeen = 0,
    deadAt = nil,
    lastTick = nil,
    lastArmorSig = nil,
    displayHealth = nil,
    hitAt = -10,
    hitDmg = 0,
    hitCrit = false,
    popups = {},
    previewUntil = 0,
    gui = nil,
    panel = nil,
    avatarBox = nil,
    avatar = nil,
    avatarFallback = nil,
    avatarFlash = nil,
    avatarKey = nil,
    avatarUserId = nil,
    nameLabel = nil,
    hpLabel = nil,
    armorLabel = nil,
    barFill = nil,
    slots = {},
    armors = {},
    armorValue = 0,
    heartCount = 0,
}

local function hudEnabled()
    return CFG.TargetHud.Enabled or (Hud.previewUntil > 0 and now() < Hud.previewUntil)
end

local function hudPlayerOf(char)
    local ok, pl = pcall(function() return Players:GetPlayerFromCharacter(char) end)
    return ok and pl or nil
end

local function hudTargetAllowed(char)
    if not (typeof(char) == "Instance" and char.Parent) then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    if CFG.TargetHud.PlayersOnly and not hudPlayerOf(char) then return false end
    return true
end

local function hudParentGui()
    if type(gethui) == "function" then
        local ok, parent = pcall(gethui)
        if ok and parent then return parent end
    end
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok and core then return core end
    return LP:WaitForChild("PlayerGui")
end

local function hudClearPopups()
    for _, p in ipairs(Hud.popups) do
        if p.label and p.label.Parent then pcall(function() p.label:Destroy() end) end
    end
    Hud.popups = {}
end

local function hudEnsureGui()
    if Hud.gui then return true end
    local ok, err = xpcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "VLKA_TargetHud"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 60
        gui.Enabled = false
        gui.Parent = hudParentGui()

        local panel = Instance.new("Frame")
        panel.Name = "Panel"
        panel.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
        panel.BackgroundTransparency = 0.12
        panel.BorderSizePixel = 0
        panel.Position = UDim2.fromOffset(12, 92)
        panel.Size = UDim2.fromOffset(430, 92)
        panel.ClipsDescendants = true
        panel.Parent = gui
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 11)
        corner.Parent = panel
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(86, 86, 98)
        stroke.Thickness = 1
        stroke.Transparency = 0.45
        stroke.Parent = panel
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local uis = Instance.new("UIScale")
        uis.Scale = math.clamp(vp.Y / 900, 0.68, 1.15)
        uis.Parent = panel

        local avatarBox = Instance.new("Frame")
        avatarBox.Name = "AvatarBox"
        avatarBox.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
        avatarBox.BorderSizePixel = 0
        avatarBox.Position = UDim2.fromOffset(8, 9)
        avatarBox.Size = UDim2.fromOffset(74, 74)
        avatarBox.ClipsDescendants = true
        avatarBox.Parent = panel
        local avatarCorner = Instance.new("UICorner")
        avatarCorner.CornerRadius = UDim.new(0, 8)
        avatarCorner.Parent = avatarBox

        local avatar = Instance.new("ImageLabel")
        avatar.Name = "Avatar"
        avatar.BackgroundTransparency = 1
        avatar.Size = UDim2.fromScale(1, 1)
        avatar.Position = UDim2.fromScale(0, 0)
        avatar.ScaleType = Enum.ScaleType.Crop
        avatar.ZIndex = 2
        avatar.Parent = avatarBox

        local fallback = Instance.new("TextLabel")
        fallback.Name = "Fallback"
        fallback.BackgroundTransparency = 1
        fallback.Size = UDim2.fromScale(1, 1)
        fallback.Font = Enum.Font.GothamBold
        fallback.TextSize = 30
        fallback.TextColor3 = Color3.fromRGB(170, 170, 180)
        fallback.Text = "?"
        fallback.ZIndex = 1
        fallback.Parent = avatarBox

        local flash = Instance.new("Frame")
        flash.Name = "HitFlash"
        flash.BackgroundColor3 = Color3.fromRGB(255, 45, 45)
        flash.BackgroundTransparency = 1
        flash.BorderSizePixel = 0
        flash.Size = UDim2.fromScale(1, 1)
        flash.Position = UDim2.fromScale(0, 0)
        flash.ZIndex = 4
        flash.Parent = avatarBox
        flash:SetAttribute("BaseTransparency", 1)

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Name = "Name"
        nameLabel.BackgroundTransparency = 1
        nameLabel.Position = UDim2.fromOffset(88, 7)
        nameLabel.Size = UDim2.fromOffset(190, 25)
        nameLabel.Font = Enum.Font.GothamSemibold
        nameLabel.TextSize = 19
        nameLabel.TextColor3 = Color3.fromRGB(245, 245, 248)
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.Text = ""
        nameLabel.Parent = panel

        local hpLabel = Instance.new("TextLabel")
        hpLabel.Name = "Hearts"
        hpLabel.BackgroundTransparency = 1
        hpLabel.Position = UDim2.fromOffset(88, 35)
        hpLabel.Size = UDim2.fromOffset(38, 24)
        hpLabel.Font = Enum.Font.GothamBold
        hpLabel.TextSize = 18
        hpLabel.TextColor3 = Color3.fromRGB(244, 244, 248)
        hpLabel.TextXAlignment = Enum.TextXAlignment.Left
        hpLabel.Text = "0"
        hpLabel.Parent = panel

        local heart = Instance.new("ImageLabel")
        heart.Name = "Heart"
        heart.BackgroundTransparency = 1
        heart.Position = UDim2.fromOffset(125, 37)
        heart.Size = UDim2.fromOffset(18, 18)
        heart.Image = okHudIcons and HudIcons and HudIcons.Hearts and HudIcons.Hearts.Normal
            and HudIcons.Hearts.Normal.Full or ""
        heart.ImageColor3 = Color3.fromRGB(255, 60, 72)
        heart.Parent = panel

        local armorLabel = Instance.new("TextLabel")
        armorLabel.Name = "Armor"
        armorLabel.BackgroundTransparency = 1
        armorLabel.Position = UDim2.fromOffset(149, 35)
        armorLabel.Size = UDim2.fromOffset(40, 24)
        armorLabel.Font = Enum.Font.GothamBold
        armorLabel.TextSize = 18
        armorLabel.TextColor3 = Color3.fromRGB(244, 244, 248)
        armorLabel.TextXAlignment = Enum.TextXAlignment.Left
        armorLabel.Text = "0"
        armorLabel.Parent = panel

        local armorIcon = Instance.new("ImageLabel")
        armorIcon.Name = "ArmorIcon"
        armorIcon.BackgroundTransparency = 1
        armorIcon.Position = UDim2.fromOffset(188, 37)
        armorIcon.Size = UDim2.fromOffset(18, 18)
        armorIcon.Image = okHudIcons and HudIcons and HudIcons.Armor and HudIcons.Armor.Full or ""
        armorIcon.ImageColor3 = Color3.fromRGB(80, 150, 255)
        armorIcon.Parent = panel

        local slots = {}
        for i = 1, #HUD_ARMOR_ORDER do
            local x = 282 + (i - 1) * 35
            local slot = Instance.new("Frame")
            slot.Name = "Slot" .. i
            slot.BackgroundColor3 = Color3.fromRGB(31, 31, 37)
            slot.BackgroundTransparency = 0.2
            slot.BorderSizePixel = 0
            slot.Position = UDim2.fromOffset(x, 18)
            slot.Size = UDim2.fromOffset(28, 28)
            slot.Parent = panel
            local sc = Instance.new("UICorner")
            sc.CornerRadius = UDim.new(0, 4)
            sc.Parent = slot

            local icon = Instance.new("ImageLabel")
            icon.Name = "Icon"
            icon.BackgroundTransparency = 1
            icon.Position = UDim2.fromOffset(0, 0)
            icon.Size = UDim2.fromScale(1, 1)
            icon.ImageTransparency = 1
            icon.Parent = slot

            local barBg = Instance.new("Frame")
            barBg.Name = "BarBg" .. i
            barBg.BackgroundColor3 = Color3.fromRGB(36, 36, 42)
            barBg.BorderSizePixel = 0
            barBg.Position = UDim2.fromOffset(x + 29, 11)
            barBg.Size = UDim2.fromOffset(5, 42)
            barBg.Parent = panel
            local bc = Instance.new("UICorner")
            bc.CornerRadius = UDim.new(1, 0)
            bc.Parent = barBg

            local barFill = Instance.new("Frame")
            barFill.Name = "BarFill"
            barFill.BackgroundColor3 = Color3.fromRGB(48, 108, 255)
            barFill.BackgroundTransparency = 0.05
            barFill.BorderSizePixel = 0
            barFill.Position = UDim2.fromOffset(0, 0)
            barFill.Size = UDim2.fromScale(1, 1)
            barFill.Parent = barBg
            local bfc = Instance.new("UICorner")
            bfc.CornerRadius = UDim.new(1, 0)
            bfc.Parent = barFill

            slots[i] = { icon = icon, barFill = barFill, barBg = barBg }
        end

        local barBg = Instance.new("Frame")
        barBg.Name = "HealthBarBg"
        barBg.BackgroundColor3 = Color3.fromRGB(45, 28, 30)
        barBg.BackgroundTransparency = 0.15
        barBg.BorderSizePixel = 0
        barBg.Position = UDim2.new(0, 0, 1, -6)
        barBg.Size = UDim2.new(1, 0, 0, 6)
        barBg.Parent = panel
        local barFill = Instance.new("Frame")
        barFill.Name = "HealthBarFill"
        barFill.BackgroundColor3 = Color3.fromRGB(235, 45, 45)
        barFill.BorderSizePixel = 0
        barFill.Position = UDim2.fromOffset(0, 0)
        barFill.Size = UDim2.fromScale(1, 1)
        barFill.Parent = barBg

        Hud.gui = gui
        Hud.panel = panel
        Hud.avatarBox = avatarBox
        Hud.avatar = avatar
        Hud.avatarFallback = fallback
        Hud.avatarFlash = flash
        Hud.nameLabel = nameLabel
        Hud.hpLabel = hpLabel
        Hud.armorLabel = armorLabel
        Hud.barFill = barFill
        Hud.slots = slots
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok then
        warn("[VLKA] 目标卡创建失败: " .. tostring(err))
        return false
    end
    return true
end

local function hudSetAvatar(char, player)
    local key = player and ("u:" .. tostring(player.UserId)) or ("c:" .. tostring(char))
    if Hud.avatarKey == key then return end
    Hud.avatarKey = key
    if not Hud.avatar then return end
    Hud.avatar.Image = ""
    Hud.avatarFallback.Text = string.sub(player and player.Name or char.Name, 1, 1)
    Hud.avatarFallback.Visible = true
    if player then
        local uid = player.UserId
        Hud.avatarUserId = uid
        task.spawn(function()
            local ok, content, ready = pcall(function()
                return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
            end)
            if ok and Hud.avatar and Hud.avatar.Parent and Hud.target == char
                and Hud.avatarUserId == uid and type(content) == "string" and content ~= "" then
                Hud.avatar.Image = content
                Hud.avatarFallback.Visible = false
            end
        end)
    else
        Hud.avatarUserId = nil
    end
end

local function hudUpdateArmor(char)
    local sig = char:GetAttribute("ArmorSig") or ""
    if sig == Hud.lastArmorSig then return end
    Hud.lastArmorSig = sig
    local armor = hudArmorParse(sig)
    Hud.armors = armor
    Hud.armorValue = hudArmorDefense(armor)
    if Hud.armorLabel then Hud.armorLabel.Text = tostring(Hud.armorValue) end
    for i, name in ipairs(HUD_ARMOR_ORDER) do
        local slot = Hud.slots[i]
        local info = armor[name]
        if slot then
            local def = info and info.def
            local icon = def and def.icon or ""
            slot.icon.Image = icon
            slot.icon.ImageTransparency = info and (info.broken and 0.55 or 0) or 1
            slot.barFill.BackgroundTransparency = info and (info.broken and 0.5 or 0.05) or 1
        end
    end
end

local function hudAddPopup(dmg, crit, at)
    if not (Hud.gui and Hud.panel) then return end
    local label = Instance.new("TextLabel")
    label.Name = "Damage"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(18 + math.random(-7, 7), 34)
    label.Size = UDim2.fromOffset(150, 26)
    label.Font = Enum.Font.GothamBold
    label.TextSize = crit and 23 or 20
    label.TextColor3 = crit and Color3.fromRGB(255, 208, 72) or Color3.fromRGB(255, 112, 112)
    label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    label.TextStrokeTransparency = 0.2
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = (crit and "暴击 -" or "-") .. tostring(math.floor((tonumber(dmg) or 0) + 0.5))
    label.ZIndex = 8
    label.Parent = Hud.panel
    Hud.popups[#Hud.popups + 1] = {
        label = label,
        at = at,
        x = 18,
        y = 34,
    }
    while #Hud.popups > 6 do
        local p = table.remove(Hud.popups, 1)
        if p.label and p.label.Parent then pcall(function() p.label:Destroy() end) end
    end
end

function Hud.touch(char, t)
    if not hudEnabled() then return false end
    if not hudTargetAllowed(char) then return false end
    t = t or now()
    if Hud.target ~= char then
        hudClearPopups()
        Hud.target = char
        Hud.player = hudPlayerOf(char)
        Hud.shownAt = t
        Hud.deadAt = nil
        Hud.displayHealth = nil
        Hud.lastArmorSig = nil
        Hud.avatarKey = nil
    end
    Hud.lastSeen = t
    return true
end

function Hud.hit(char, dmg, crit, t)
    if not hudEnabled() then return end
    if not hudTargetAllowed(char) then return end
    t = t or now()
    Hud.touch(char, t)
    if Hud.target ~= char then return end
    Hud.hitAt = t
    Hud.hitDmg = tonumber(dmg) or 0
    Hud.hitCrit = crit == true
    if CFG.TargetHud.HitAnim then
        hudEnsureGui()
        hudAddPopup(Hud.hitDmg, Hud.hitCrit, t)
    end
end

function Hud.tick(t)
    t = t or now()
    if not hudEnabled() then
        if Hud.gui then Hud.gui.Enabled = false end
        return
    end
    local char = Hud.target
    if not (typeof(char) == "Instance" and char.Parent) then
        if Hud.gui then Hud.gui.Enabled = false end
        Hud.target = nil
        Hud.player = nil
        return
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or (CFG.TargetHud.PlayersOnly and not Hud.player) then
        if Hud.gui then Hud.gui.Enabled = false end
        return
    end
    local duration = tonumber(CFG.TargetHud.Duration) or 5
    if hum.Health <= 0 then
        if not Hud.deadAt then Hud.deadAt = t end
        if t - Hud.deadAt > 0.9 then
            if Hud.gui then Hud.gui.Enabled = false end
            Hud.target = nil
            Hud.player = nil
            return
        end
    else
        Hud.deadAt = nil
    end
    if t - (Hud.lastSeen or Hud.shownAt) > duration and not (Hud.previewUntil > t) then
        if Hud.gui then Hud.gui.Enabled = false end
        Hud.target = nil
        Hud.player = nil
        return
    end
    if not hudEnsureGui() then return end
    Hud.gui.Enabled = true
    Hud.player = Hud.player or hudPlayerOf(char)
    hudSetAvatar(char, Hud.player)
    if Hud.nameLabel then
        Hud.nameLabel.Text = Hud.player and Hud.player.Name or char.Name
    end
    local hp = math.max(0, tonumber(hum.Health) or 0)
    local maxHp = math.max(1, tonumber(hum.MaxHealth) or 100)
    Hud.heartCount = math.max(0, math.ceil(hp / 2))
    if Hud.hpLabel then Hud.hpLabel.Text = tostring(Hud.heartCount) end
    hudUpdateArmor(char)
    local targetFrac = math.clamp(hp / maxHp, 0, 1)
    if Hud.displayHealth == nil then Hud.displayHealth = targetFrac end
    local dt = math.clamp(t - (Hud.lastTick or t), 0, 0.1)
    Hud.displayHealth = Hud.displayHealth + (targetFrac - Hud.displayHealth) * math.min(1, dt * 18)
    if math.abs(Hud.displayHealth - targetFrac) < 0.002 then Hud.displayHealth = targetFrac end
    if Hud.barFill then
        Hud.barFill.Size = UDim2.new(math.clamp(Hud.displayHealth, 0, 1), 0, 1, 1)
    end

    if Hud.avatarBox and Hud.avatarFlash then
        local age = t - Hud.hitAt
        if CFG.TargetHud.HitAnim and age >= 0 and age < 0.3 and Hud.hitAt > -1 then
            local k = 1 - age / 0.3
            Hud.avatarBox.Position = UDim2.fromOffset(
                8 + math.sin(age * 92) * 5 * k,
                9 + math.cos(age * 67) * 2 * k
            )
            Hud.avatarFlash.BackgroundTransparency = 1 - 0.5 * math.sin((age / 0.3) * math.pi)
        else
            Hud.avatarBox.Position = UDim2.fromOffset(8, 9)
            Hud.avatarFlash.BackgroundTransparency = 1
        end
    end

    for i = #Hud.popups, 1, -1 do
        local p = Hud.popups[i]
        local age = t - p.at
        if age >= 0.65 or not p.label.Parent then
            if p.label.Parent then pcall(function() p.label:Destroy() end) end
            table.remove(Hud.popups, i)
        else
            p.label.Position = UDim2.fromOffset(p.x, p.y - age * 40)
            p.label.TextTransparency = math.clamp((age - 0.28) / 0.37, 0, 1)
            p.label.TextStrokeTransparency = math.clamp(0.2 + age * 0.9, 0, 1)
        end
    end
    Hud.lastTick = t
end

function Hud.preview()
    local target, best = nil, math.huge
    local myPos = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    myPos = myPos and myPos.Position or nil
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local h = pl.Character:FindFirstChildOfClass("Humanoid")
            local hrp = pl.Character:FindFirstChild("HumanoidRootPart")
            if h and h.Health > 0 and hrp then
                local d = myPos and (hrp.Position - myPos).Magnitude or 0
                if d < best then best, target = d, pl.Character end
            end
        end
    end
    if not target and LP.Character and LP.Character:FindFirstChildOfClass("Humanoid") then
        target = LP.Character
    end
    if not target then return false end
    Hud.previewUntil = now() + 3
    Hud.target = nil
    Hud.touch(target, now())
    Hud.hit(target, 12.5, true, now())
    logEvent("目标卡预览: " .. tostring(target.Name))
    return true
end

function Hud.destroy()
    if Hud.conn then
        pcall(function() Hud.conn:Disconnect() end)
        Hud.conn = nil
    end
    hudClearPopups()
    if Hud.gui then pcall(function() Hud.gui:Destroy() end) end
    Hud.gui = nil
    Hud.panel = nil
    Hud.avatarBox = nil
    Hud.avatar = nil
    Hud.avatarFallback = nil
    Hud.avatarFlash = nil
    Hud.nameLabel = nil
    Hud.hpLabel = nil
    Hud.armorLabel = nil
    Hud.barFill = nil
    Hud.slots = {}
    Hud.target = nil
    Hud.player = nil
    Hud.avatarKey = nil
    Hud.avatarUserId = nil
    Hud.lastArmorSig = nil
    Hud.displayHealth = nil
    Hud.hitAt = -10
    Hud.previewUntil = 0
    Hud.tickErr = nil
end

getgenv().__VLKA.hud = Hud
getgenv().__VLKA.hudPreview = Hud.preview
-- 先在脚本主线程把 GUI 建好（隐藏），避免在事件线程里首次 Instance.new。
pcall(hudEnsureGui)
-- HUD 独立驱动：不受 KillAura 主循环报错影响，动画也更顺。
Hud.conn = RunService.RenderStepped:Connect(function()
    if state.stopped then return end
    local ok, err = xpcall(function()
        Hud.tick(os.clock())
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok then Hud.tickErr = err end
end)

local hurtInvuln = (okCombatCfg and CombatCfg.HurtInvulnerability) or 0.5
local reachBlocks = (okCombatCfg and CombatCfg.ReachBlocks) or 3
local blockSize = (okGrid and Grid.B) or 3
local serverReach = reachBlocks * blockSize

-- ─────────────────────────────────────────────────────
-- 3. 眼睛 / 视线 / 目标
-- ─────────────────────────────────────────────────────
local worldParams = nil
local function getWorldParams()
    if worldParams then return worldParams end
    local world = workspace:FindFirstChild("VL_World")
    local static = workspace:FindFirstChild("VL_Static")
    local list = {}
    if world then list[#list + 1] = world end
    if static then list[#list + 1] = static end
    if #list == 0 then return nil end
    worldParams = RaycastParams.new()
    worldParams.FilterType = Enum.RaycastFilterType.Include
    worldParams.FilterDescendantsInstances = list
    return worldParams
end

local function losClear(origin, dir, maxDist)
    local params = getWorldParams()
    if not params then return true end
    local hit = workspace:Raycast(origin, dir * math.max(maxDist or 0, 0.01), params)
    return hit == nil or hit.Distance >= (maxDist or 0) - 0.03
end

local function collectTargets()
    local list = {}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            list[#list + 1] = { char = pl.Character, player = pl, kind = "玩家" }
        end
    end
    local function addFolder(name, kind)
        local f = workspace:FindFirstChild(name)
        if f then
            for _, m in ipairs(f:GetChildren()) do
                if m:IsA("Model") then
                    list[#list + 1] = { char = m, kind = kind }
                end
            end
        end
    end
    addFolder("VL_Bots", "机器人")
    addFolder("VL_Mobs", "怪物")
    return list
end

local function targetOK(entry)
    local c = entry.char
    if not c or c == LP.Character or not c.Parent then return false end
    local hum = c:FindFirstChildOfClass("Humanoid")
    local hrp = c:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp or hum.Health <= 0 then return false end
    if c:GetAttribute("VL_VanishHidden") == true then return false end
    if c:GetAttribute("Blocking") ~= nil then return false end
    local owner = c:GetAttribute("VL_TrainingOwner")
    if owner ~= nil and owner ~= LP.UserId then return false end
    local pl = entry.player or Players:GetPlayerFromCharacter(c)
    if pl then
        if pl:GetAttribute("Vanished") == true or pl:GetAttribute("GameMode") == "creative" then
            return false
        end
    end
    if CFG.Target ~= "全部" and entry.kind ~= CFG.Target then return false end
    if okGrid and Grid.inSafeZone(hrp.Position) then
        local until_ = (pl and pl:GetAttribute("CombatUntil")) or c:GetAttribute("CombatUntil") or 0
        if until_ <= workspace:GetServerTimeNow() then return false end
    end
    return true, hum, hrp
end

local function selfCanAttack()
    local c = LP.Character
    if not c then return false end
    local hum = c:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    if UI and UI.current ~= nil then return false end
    if okGrid then
        local hrp = c:FindFirstChild("HumanoidRootPart")
        if hrp and Grid.inSafeZone(hrp.Position) then
            local until_ = c:GetAttribute("CombatUntil") or LP:GetAttribute("CombatUntil") or 0
            if until_ <= workspace:GetServerTimeNow() then return false end
        end
    end
    return true
end

-- 在目标碰撞盒上选一个视线能到、且 (入口距离 ≤ Reach) 的瞄点
local function computeForTarget(entry, origin, camLook, now)
    local ok, hum, hrp = targetOK(entry)
    if not ok then return nil end
    local c = entry.char
    local okH, lo, hi = pcall(Rules.hitbox, hrp.Position, Rules.poseOf(c))
    if not okH or not lo or not hi then return nil end
    -- 服务端 ReachTolerance 等余量不拿来赌：客户端直接卡在 serverReach 以内
    local limit = math.min(CFG.Reach or 8.5, serverReach)
    local dir, point, entryDist
    if CFG.View == "关闭" then
        if type(camLook) ~= "Vector3" or camLook.Magnitude < 1e-4 then return nil end
        local e = Rules.rayBox(origin, camLook, lo, hi)
        if not e or e > limit then return nil end
        if CFG.LosOnly and not losClear(origin, camLook, e) then return nil end
        dir, point, entryDist = camLook, origin + camLook * e, e
    else
        local cx, cy, cz = (lo.X + hi.X) * 0.5, (lo.Y + hi.Y) * 0.5, (lo.Z + hi.Z) * 0.5
        local h = hi.Y - lo.Y
        local candidates = {
            Vector3.new(cx, cy, cz),
            Vector3.new(cx, lo.Y + h * 0.85, cz),
            Vector3.new(cx, lo.Y + h * 0.55, cz),
            Vector3.new(cx, lo.Y + h * 0.15, cz),
            Rules.closestOnBox(origin, lo, hi),
        }
        local bestPoint, bestDir, bestEntry = nil, nil, math.huge
        for _, p in ipairs(candidates) do
            local v = p - origin
            local m = v.Magnitude
            if m > 1e-4 then
                local u = v / m
                local e = Rules.rayBox(origin, u, lo, hi)
                if e and e <= limit and e < bestEntry then
                    if (not CFG.LosOnly) or losClear(origin, u, e) then
                        bestPoint, bestDir, bestEntry = p, u, e
                    end
                end
            end
        end
        if not bestDir then return nil end
        dir, point, entryDist = bestDir, bestPoint, bestEntry
    end
    local myChar = LP.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myPos = myHrp and myHrp.Position or origin
    return {
        char = c, hum = hum, hrp = hrp,
        dir = dir, point = point, entry = entryDist,
        dist = (hrp.Position - myPos).Magnitude,
    }
end

local function isReady(t, now)
    if CFG.WaitHurt then
        local last = state.lastHurt[t.char]
        if last and now - last < hurtInvuln + 0.06 then return false end
    end
    if now < (state.backoff[t.char] or 0) then return false end
    return true
end

local function scoreOf(t, now)
    if CFG.Priority == "血最少" then
        return (t.hum.Health or 100) * 100 + t.dist
    elseif CFG.Priority == "随机" then
        local c = state.rand[t.char]
        if not c or now - c.t > 0.5 then
            c = { t = now, s = math.random() }
            state.rand[t.char] = c
        end
        return c.s
    end
    return t.dist
end

local function findKillTarget(now)
    if not (controller and Perspective and okRules) then return nil end
    local aim = Perspective.aim()
    local origin, camLook = aim.Position, aim.LookVector
    local readyBest, readyScore = nil, math.huge
    local anyBest, anyScore = nil, math.huge
    for _, entry in ipairs(collectTargets()) do
        local t = computeForTarget(entry, origin, camLook, now)
        if t then
            local sc = scoreOf(t, now)
            if sc < anyScore then anyBest, anyScore = t, sc end
            if isReady(t, now) and sc < readyScore then readyBest, readyScore = t, sc end
        end
    end
    return readyBest or anyBest
end

-- ─────────────────────────────────────────────────────
-- 4. 武器 / 充能
-- ─────────────────────────────────────────────────────
local function getWeaponStats()
    if not okRules then return nil, false end
    local item = nil
    if okState and State.held then
        local ok, h = pcall(State.held)
        if ok then item = h end
    end
    local ok, stats = pcall(Rules.weaponStats, item)
    if not ok or type(stats) ~= "table" then return nil, false end
    local isWeapon = false
    if item == nil then
        isWeapon = true   -- 空手 = fist，允许
    else
        local def = stats.def
        isWeapon = def ~= nil and type(def.weapon) == "table" and def.weapon.class ~= nil
    end
    return stats, isWeapon
end

local function getCharge(stats, t)
    local cd = (stats and stats.cooldown) or 0.25
    if cd <= 0.01 then cd = 0.01 end
    local mine = math.min((t - state.lastAttackAt) / cd, (t - state.lastSelectAt) / cd)
    local clientCharge = 1
    if okCombat and Combat.charge then
        local ok, ch = pcall(Combat.charge)
        if ok and type(ch) == "number" then clientCharge = ch end
    end
    return math.max(0, math.min(1, math.min(mine, clientCharge)))
end

-- 当前武器的真实冷却：优先读游戏自己的 Combat.cooldown()，切武器 / 换物品后立刻跟上。
local function actualCooldown(stats)
    local cd = (stats and stats.cooldown) or 0.25
    if okCombat and type(Combat.cooldown) == "function" then
        local ok, live = pcall(Combat.cooldown)
        if ok and type(live) == "number" and live > 0 then cd = live end
    end
    return math.max(cd, 0.05)
end

local function findWeaponSlot()
    if not (okState and State.inv and okRules) then return nil end
    local best, bestScore = nil, -math.huge
    for slot = 1, 9 do
        local it = State.inv[slot]
        if it then
            local ok, st = pcall(Rules.weaponStats, it)
            if ok and type(st) == "table" and st.def and type(st.def.weapon) == "table"
                and st.def.weapon.class and (st.damage or 0) > 0 then
                local score = (st.damage or 0) / math.max(st.cooldown or 1, 0.05)
                if score > bestScore then best, bestScore = slot, score end
            end
        end
    end
    return best
end

local function maybeAutoWeapon(t)
    if not CFG.AutoWeapon then return end
    if state.eatPhase ~= "idle" then return end
    if CFG.Mine and CFG.Mine.Enabled and state.mineBusy then return end
    local _, isWeapon = getWeaponStats()
    if isWeapon then return end
    if t - state.lastAutoSwitch < 0.8 then return end
    local slot = findWeaponSlot()
    if slot and okState and State.select then
        state.lastAutoSwitch = t
        pcall(State.select, slot)
        state.lastSelectAt = t
    end
end

-- ─────────────────────────────────────────────────────
-- 4.5 静默背包管理
--   只调用游戏自己的 State.predictMove()（内部走 InvMove 远程），
--   不打开背包/库存界面，不拦截 UI，不改服务端数据格式。
--   护甲评分：防御 + 韧性 + Protection 附魔 + 当前耐久；四件分别比。
--   剑评分：weapon.damage + Sharpness，再看最大耐久 / 当前耐久 / 其他附魔。
-- ─────────────────────────────────────────────────────
local armorSlotNumber = { head = 37, chest = 38, legs = 39, feet = 40 }

local function armorCandidate(it)
    if not (okItems and ItemsCfg and ItemsCfg.Defs) then return nil end
    if type(it) ~= "table" or not it.i then return nil end
    local def = ItemsCfg.Defs[it.i]
    local ar = def and def.armor
    if not ar or not ar.slot then return nil end
    return def, ar
end

local function armorScore(it, def, ar)
    local defense = tonumber(ar.defense) or 0
    local tough = tonumber(ar.toughness) or 0
    local kb = tonumber(ar.knockbackResistance) or 0
    local prot = 0
    if okRules and Rules.enchant then
        local ok, lv = pcall(Rules.enchant, it, "protection")
        if ok and type(lv) == "number" then prot = lv end
    end
    local afterArmor, afterProt = 10, 10
    if okRules and Rules.armorReduce then
        local ok, v = pcall(Rules.armorReduce, 10, defense, tough, 0)
        if ok and type(v) == "number" then afterArmor = v end
    end
    if okRules and Rules.protectionReduce then
        local ok, v = pcall(Rules.protectionReduce, afterArmor, prot)
        if ok and type(v) == "number" then afterProt = v end
    end
    local maxDur = tonumber(def.durability) or 1
    local dur = tonumber(it.d) or maxDur
    local durRatio = 0
    if maxDur > 0 then durRatio = math.clamp(dur / maxDur, 0, 1) end
    -- 10 点参考伤害下实际减伤 + 击退抗性 + 耐久的小权重
    return ((10 - afterProt) / 10) * 100 + kb * 5 + durRatio * 0.5
end

local function betterArmor(candIt, candDef, candAr, bestIt, bestDef, bestAr)
    local a = armorScore(candIt, candDef, candAr)
    local b = armorScore(bestIt, bestDef, bestAr)
    if math.abs(a - b) > 1e-6 then return a > b end
    local aMax = tonumber(candDef.durability) or 0
    local bMax = tonumber(bestDef.durability) or 0
    return aMax > bMax
end

local function swordCandidate(it)
    if not (okItems and ItemsCfg and ItemsCfg.Defs) then return nil end
    if type(it) ~= "table" or not it.i then return nil end
    local def = ItemsCfg.Defs[it.i]
    local w = def and def.weapon
    if not w or w.class ~= "sword" then return nil end
    return def, w
end

local function swordScore(it, def, w)
    local dmg = tonumber(w.damage) or 0
    local sharp = 0
    if okRules and Rules.enchant then
        local ok, lv = pcall(Rules.enchant, it, "sharpness")
        if ok and type(lv) == "number" then sharp = lv end
    end
    if sharp > 0 then dmg = dmg + 0.5 * sharp + 0.5 end
    local extras = 0
    if okRules and Rules.enchant then
        for name, weight in pairs({ fire_aspect = 0.1, knockback = 0.05, sweeping_edge = 0.03 }) do
            local ok, lv = pcall(Rules.enchant, it, name)
            if ok and type(lv) == "number" then extras = extras + lv * weight end
        end
    end
    local maxDur = tonumber(def.durability) or 1
    local dur = tonumber(it.d) or maxDur
    local durRatio = 1
    if maxDur > 0 then durRatio = math.clamp(dur / maxDur, 0, 1) end
    return dmg, maxDur, durRatio, extras
end

local function betterSword(cand, best)
    if math.abs(cand.dmg - best.dmg) > 1e-6 then return cand.dmg > best.dmg end
    if cand.maxDur ~= best.maxDur then return cand.maxDur > best.maxDur end
    if math.abs(cand.durRatio - best.durRatio) > 1e-6 then return cand.durRatio > best.durRatio end
    return cand.extras > best.extras
end

local function manageInventory(t)
    if not (CFG.Inv and CFG.Inv.Enabled) then return false end
    if not (okState and State.inv and okItems and ItemsCfg) then return false end
    -- 进食 / 挖矿时不要动选中槽或来回搬物品
    if state.eatPhase ~= "idle" then return false end
    if CFG.Mine and CFG.Mine.Enabled and state.mineBusy then return false end
    if t < (state.invBackoff or 0) then return false end
    if t - (state.invLast or -10) < (CFG.Inv.Interval or 0.8) then return false end
    state.invLast = t
    local inv = State.inv
    local selected = State.selected

    if CFG.Inv.EquipArmor then
        local best = {}
        for slot = 1, 40 do
            local it = inv[slot]
            if it then
                local def, ar = armorCandidate(it)
                if def then
                    local cur = best[ar.slot]
                    if not cur or betterArmor(it, def, ar, cur.it, cur.def, cur.ar) then
                        best[ar.slot] = { slot = slot, it = it, def = def, ar = ar }
                    end
                end
            end
        end
        for _, name in ipairs({ "head", "chest", "legs", "feet" }) do
            local b = best[name]
            local target = armorSlotNumber[name]
            if b and b.slot ~= target then
                local ok, res = pcall(State.predictMove, b.slot, target, 1, true)
                if ok and res ~= false then
                    state.invMoves = (state.invMoves or 0) + 1
                    logEvent(string.format("背包：装备 %s (slot %d -> %d)", tostring(b.it.i), b.slot, target))
                    return true
                else
                    state.invBackoff = t + 2
                    logEvent("背包：护甲移动失败 " .. tostring(b.it.i))
                    return false
                end
            end
        end
    end

    if CFG.Inv.SwordToSlot1 then
        local best = nil
        for slot = 1, 41 do
            local it = inv[slot]
            if it then
                local def, w = swordCandidate(it)
                if def then
                    local dmg, maxDur, durRatio, extras = swordScore(it, def, w)
                    local cand = { slot = slot, it = it, dmg = dmg, maxDur = maxDur, durRatio = durRatio, extras = extras }
                    if not best or betterSword(cand, best) then best = cand end
                end
            end
        end
        if best and best.slot ~= 1 then
            local ok, res = pcall(State.predictMove, best.slot, 1, 1, true)
            if ok and res ~= false then
                state.invMoves = (state.invMoves or 0) + 1
                -- 原来拿着的就是这把剑：跟着换到 1 号位，避免手里变成别的物品
                if selected == best.slot and State.select then pcall(State.select, 1) end
                logEvent(string.format("背包：%s 移到 1 号位 (slot %d -> 1)", tostring(best.it.i), best.slot))
                return true
            else
                state.invBackoff = t + 2
                logEvent("背包：剑移动失败 " .. tostring(best.it.i))
            end
        end
    end
    return false
end
if getgenv().__VLKA then getgenv().__VLKA.manage = manageInventory end

-- ─────────────────────────────────────────────────────
-- 4.6 绕过尝试：无击退 / 无攻击减速 / 兔子跳
-- ─────────────────────────────────────────────────────
local function findMovementState()
    if not Movement then return nil end
    -- 有些执行器的 debug.getupvalue 返回 (name, value)，有些只返回 value
    -- （本机实测：只返回值）。两种都兼容；再从多个导出函数里找，避免
    -- knockback 已被绕过函数替换后找不到内部 state。
    local fns = {}
    for _, name in ipairs({ "knockback", "impulse", "isGrounded", "simRootPosition", "combatState", "inWeb" }) do
        local f = Movement[name]
        if type(f) == "function" then fns[#fns + 1] = f end
    end
    for _, f in ipairs(fns) do
        local okInfo, info = pcall(debug.getinfo, f)
        local nups = okInfo and info and info.nups or 0
        for i = 1, nups do
            local ok, a, b = pcall(debug.getupvalue, f, i)
            if ok then
                local v = (type(b) == "table") and b or a
                if type(v) == "table" and v.hrp ~= nil and v.char ~= nil then
                    return v
                end
            end
        end
    end
    return nil
end
local moveState = findMovementState()
local origKnockback = Movement and Movement.knockback
local origImpulse = Movement and Movement.impulse
local origSlowdown = Movement and Movement.attackerSlowdown
local moveControls = nil

local function refreshMoveState()
    if not moveState or not moveState.char or moveState.char ~= LP.Character then
        moveState = findMovementState()
    end
    return moveState
end

-- 移动输入：键盘 / 触摸摇杆（Movement 内部 touchMove/padMove）/ PlayerModule / Humanoid
task.spawn(function()
    local ok, pm = pcall(function()
        local module = LP:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
        return module and require(module)
    end)
    if ok and type(pm) == "table" and type(pm.GetControls) == "function" then
        local ok2, controls = pcall(pm.GetControls, pm)
        if ok2 and controls then moveControls = controls end
    end
end)

local function applyBypass()
    if not Movement then return end
    if CFG.Bypass.NoKnockback then
        Movement.knockback = function()
            state.kbBlocked = (state.kbBlocked or 0) + 1
        end
        Movement.impulse = function()
            state.kbBlocked = (state.kbBlocked or 0) + 1
        end
    else
        if origKnockback then Movement.knockback = origKnockback end
        if origImpulse then Movement.impulse = origImpulse end
    end
    if CFG.Bypass.NoSlowdown then
        Movement.attackerSlowdown = function()
            state.slowBlocked = (state.slowBlocked or 0) + 1
        end
    else
        if origSlowdown then Movement.attackerSlowdown = origSlowdown end
    end
end
applyBypass()

local function bypassStep()
    refreshMoveState()
    if not moveState then return end
    if CFG.Bypass.NoKnockback then
        moveState.kb = nil
        moveState.imp = nil
    end
    if CFG.Bypass.NoSlowdown then
        moveState.slow = nil
    end
end

local bypassBound = false
local function bindBypass()
    if bypassBound then return end
    pcall(function() RunService:UnbindFromRenderStep("VLKA_Bypass") end)
    local ok = pcall(function()
        -- 放在 Movement（Priority Input+1）之前清掉 Impulse 队列
        RunService:BindToRenderStep("VLKA_Bypass", Enum.RenderPriority.Input.Value, function()
            if state.stopped then return end
            bypassStep()
        end)
    end)
    bypassBound = ok
end
bindBypass()

local function moveKeyDown()
    if UIS then
        for _, key in ipairs({ "W", "A", "S", "D", "Up", "Down", "Left", "Right" }) do
            local k = Enum.KeyCode[key]
            if k and UIS:IsKeyDown(k) then return true end
        end
    end
    local st = refreshMoveState()
    if st then
        for _, v in ipairs({ st.touchMove, st.padMove }) do
            if typeof(v) == "Vector2" and (v.X * v.X + v.Y * v.Y) >= 0.0144 then
                return true
            end
        end
    end
    -- Movement.readInput 实际读的是模块表上的 touchMove / padMove
    for _, v in ipairs({ Movement and Movement.touchMove, Movement and Movement.padMove }) do
        if typeof(v) == "Vector2" and (v.X * v.X + v.Y * v.Y) >= 0.0144 then
            return true
        end
    end
    if moveControls then
        local ok, mv = pcall(function() return moveControls:GetMoveVector() end)
        if ok and typeof(mv) == "Vector3" and (mv.X * mv.X + mv.Z * mv.Z) >= 0.0144 then
            return true
        end
    end
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        local md = hum.MoveDirection
        if typeof(md) == "Vector3" and (md.X * md.X + md.Z * md.Z) >= 0.0025 then
            return true
        end
    end
    return false
end

local function releaseAutoSprint()
    if not state.sprintHeldByScript then return end
    state.sprintHeldByScript = false
    pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.LeftControl, false, game) end)
    task.delay(0.05, function()
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.LeftControl, false, game) end)
    end)
end

local function releaseBhopJump()
    if not state.bhopJumpHeld then return end
    state.bhopJumpHeld = nil
    state.bhopWasGround = nil
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.Jump = false end) end
end

local function bhopStep(t)
    if not CFG.Bypass.Bhop or CFG.Crit then
        releaseAutoSprint()
        releaseBhopJump()
        return
    end
    if not UIS then return end
    if not moveKeyDown() then
        releaseAutoSprint()
        releaseBhopJump()
        return
    end
    if CFG.Bypass.AutoSprint and VIM and not state.sprintHeldByScript then
        state.sprintHeldByScript = true
        pcall(function() VIM:SendKeyEvent(true, Enum.KeyCode.LeftControl, false, game) end)
    elseif not CFG.Bypass.AutoSprint then
        releaseAutoSprint()
    end
    refreshMoveState()
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local grounded = true
    if Movement and type(Movement.combatState) == "function" then
        local ok, cs = pcall(Movement.combatState)
        if ok and cs then grounded = cs.g == true end
    end
    if state.bhopWasGround ~= nil then
        if state.bhopWasGround and not grounded then
            state.bhopJumps = (state.bhopJumps or 0) + 1
        elseif not state.bhopWasGround and grounded then
            state.bhopLands = (state.bhopLands or 0) + 1
        end
    end
    state.bhopWasGround = grounded
    -- 持续按住 Jump：落地且 jumpTicks 归零时 Movement 会自动再次起跳
    if not state.bhopJumpHeld then
        state.bhopJumpHeld = true
        pcall(function() hum.Jump = true end)
    end
end

-- 移速倍率：直接覆盖本地角色的 SpeedMult 属性（Movement tick 每帧读取）。
-- 只改客户端模拟；服务端是否拉回/检测尚未单独证明，默认 1.0 = 关闭。
local function applySpeedMul()
    local ch = LP.Character
    if not ch then return end
    local want = tonumber(CFG.Bypass.SpeedMul) or 1
    local attr = ch:GetAttribute("SpeedMult")
    if want > 1.001 then
        if state.speedOrigChar ~= ch then
            state.speedOrigChar = ch
            state.speedOrigValue = tonumber(attr) or 1
        end
        if tonumber(attr) ~= want then
            pcall(function() ch:SetAttribute("SpeedMult", want) end)
        end
    else
        if state.speedOrigChar == ch and state.speedOrigValue ~= nil then
            pcall(function() ch:SetAttribute("SpeedMult", state.speedOrigValue) end)
        end
        state.speedOrigChar = nil
        state.speedOrigValue = nil
    end
end
applySpeedMul()

-- ─────────────────────────────────────────────────────
-- 4.7 安全矿洞快速挖矿
--   服务器实测：
--     · Start 后几乎立刻 Finish 可接受（0.05s / 0.0s 都成功），无需等完整挖矿时间
--     · 同一玩家同时只能有一个未完成的 Start，多个 Start 只有最后一个有效
--     · 必须 Start 再 Finish；只发 Finish 返回 reason=state
--     · 镜头不需要对着矿块，但从眼睛到矿块中心的视线必须没被挡
--   因此这里按“Start -> 极短等待 -> Finish -> 等 BlockAck”逐个高速循环。
-- ─────────────────────────────────────────────────────
local mineRayParams = nil
local function getMineRayParams()
    if mineRayParams then return mineRayParams end
    local list = {}
    local w = workspace:FindFirstChild("VL_World")
    local s = workspace:FindFirstChild("VL_Static")
    local sm = workspace:FindFirstChild("SafeMine")
    if w then list[#list + 1] = w end
    if s then list[#list + 1] = s end
    if sm then list[#list + 1] = sm end
    if #list == 0 then return nil end
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Include
    p.FilterDescendantsInstances = list
    mineRayParams = p
    return p
end

local function blockFaceFromNormal(n)
    local fx = math.floor((n.X or 0) + 0.5)
    local fy = math.floor((n.Y or 0) + 0.5)
    local fz = math.floor((n.Z or 0) + 0.5)
    return fx == 1 and 1 or (fx == -1 and 2 or (fy == 1 and 3 or (fy == -1 and 4 or (fz == 1 and 5 or (fz == -1 and 6 or 3)))))
end

local function mineTargetOk(id)
    if type(id) ~= "string" then return false end
    if string.sub(id, 1, 3) ~= "sm_" then return false end
    if CFG.Mine.OreOnly and not string.find(id, "ore", 1, true) then return false end
    local def = okBlocksCfg and BlocksCfg.Types[id] or nil
    if not def or def.unbreakable or not def.hardness or def.hardness <= 0 then return false end
    return true
end

local function bestPickaxeSlot()
    if not (okState and State.inv and okItems and ItemsCfg and okRules and Rules.toolSpeed) then return nil end
    local bestSlot, bestScore = nil, -math.huge
    for slot = 1, 9 do
        local it = State.inv[slot]
        if it then
            local def = ItemsCfg.Defs[it.i]
            local tool = def and def.tool
            if tool and tool.type == "pickaxe" then
                local ok, speed = pcall(Rules.toolSpeed, "sm_diamond_ore", it)
                local s = 0
                if ok and type(speed) == "number" then s = speed end
                local score = s * 10 + (tonumber(tool.speed) or 0)
                if score > bestScore then
                    bestSlot, bestScore = slot, score
                end
            end
        end
    end
    return bestSlot
end

local function ensureMineTool()
    if not (okState and State.inv and okItems and ItemsCfg) then return false end
    local held = State.held()
    local def = held and ItemsCfg.Defs[held.i]
    local isPick = def and def.tool and def.tool.type == "pickaxe"
    if not CFG.Mine.AutoPickaxe then return isPick == true end
    local slot = bestPickaxeSlot()
    if not slot then return false end
    if State.selected ~= slot then
        if not state.mineAutoSlot then state.minePrevSel = State.selected end
        State.select(slot)
        state.mineAutoSlot = slot
        state.lastSelectAt = now()
    elseif not state.mineAutoSlot then
        state.mineAutoSlot = slot
    end
    return true
end

local function restoreMineTool()
    if state.mineAutoSlot and okState and State.select then
        if State.selected == state.mineAutoSlot then
            local prev = state.minePrevSel
            if prev and State.inv[prev] then
                pcall(State.select, prev)
                state.lastSelectAt = now()
            end
        end
    end
    state.mineAutoSlot = nil
    state.minePrevSel = nil
end

local function scanMineTargets()
    if not (okMapBlocks and MapBlocks and Perspective and okState) then return {} end
    local rayParams = getMineRayParams()
    if not rayParams then return {} end
    local world = workspace:FindFirstChild("VL_World")
    local placed = world and world:FindFirstChild("Placed")
    if not placed then return {} end
    local aim = Perspective.aim()
    local eye = aim.Position
    local held = State.held()
    local radius = math.min(tonumber(CFG.Mine.Radius) or 13, 13.4)
    if radius < 1 then radius = 1 end
    local t = now()
    local out = {}
    for _, part in ipairs(placed:GetChildren()) do
        if part:IsA("BasePart") then
            local id = MapBlocks.idOf(part)
            if mineTargetOk(id) then
                local v = part.Position - eye
                local dist = v.Magnitude
                if dist > 0.2 and dist <= radius then
                    local r = workspace:Raycast(eye, v.Unit * (dist + 0.3), rayParams)
                    if r and r.Instance == part then
                        local can = true
                        if okRules and Rules.canHarvest then
                            local okc, c = pcall(Rules.canHarvest, id, held)
                            if okc then can = c == true end
                        end
                        if can then
                            local x, y, z = MapBlocks.cells(part)
                            if x then
                                local key
                                if Grid and Grid.key then
                                    key = Grid.key(x, y, z)
                                else
                                    key = tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)
                                end
                                local skip = state.mineSkip[key]
                                if not skip or skip <= t then
                                    out[#out + 1] = {
                                        part = part, id = id, dist = dist,
                                        x = x, y = y, z = z, key = key,
                                        face = blockFaceFromNormal(r.Normal),
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return out
end

local function mineStep(t)
    local deps = okState and State.inv and okItems and ItemsCfg and okRules
        and okMapBlocks and MapBlocks and okBlocksCfg and BlocksCfg
        and BlockStart and BlockFinish and Perspective
    if not deps then return end

    -- 关掉时：取消还没 Finish 的那一下，等已发出的 Finish 回执后恢复手持物品
    if not CFG.Mine.Enabled then
        if state.minePhase == "started" then
            if BlockCancel then pcall(function() BlockCancel:FireServer() end) end
            state.minePhase = "idle"
            state.mineBusy = false
            state.mineTarget = nil
        end
        if state.minePhase == "finishing" then
            if t - (state.mineAt or 0) > 0.6 then
                state.minePhase = "idle"
                state.mineBusy = false
                state.mineTarget = nil
            end
        end
        if state.minePhase == "idle" and state.eatPhase == "idle" and (not UI or UI.current == nil) then
            restoreMineTool()
        end
        return
    end

    if state.eatPhase ~= "idle" then return end
    if UI and UI.current ~= nil then return end

    if state.minePhase == "started" then
        local tg = state.mineTarget
        if not tg then
            state.minePhase = "idle"
            state.mineBusy = false
            return
        end
        if not tg.part.Parent then
            -- 被别人先挖掉，或服务器已提前移除
            state.mineSkip[tg.key] = t + 2
            state.minePhase = "idle"
            state.mineBusy = false
            state.mineTarget = nil
            if BlockCancel then pcall(function() BlockCancel:FireServer() end) end
            return
        end
        if t >= state.mineFinishAt then
            pcall(function() BlockFinish:FireServer(tg.x, tg.y, tg.z, tg.seq) end)
            state.minePhase = "finishing"
            state.mineAt = t
            state.mineFinishes = state.mineFinishes + 1
        end
        return
    end

    if state.minePhase == "finishing" then
        if t - (state.mineAt or 0) > 0.6 then
            state.minePhase = "idle"
            state.mineBusy = false
            state.mineTarget = nil
            state.mineFails = state.mineFails + 1
            state.mineBackoff = t + 0.25
        end
        return
    end

    if t < (state.mineBackoff or 0) then return end
    if t < (state.mineLast + (tonumber(CFG.Mine.CycleGap) or 0.08)) then return end
    if not ensureMineTool() then
        if not state.mineLoggedNoPick then
            state.mineLoggedNoPick = true
            logEvent("挖矿：背包里没有可用镐")
        end
        state.mineBackoff = t + 1
        return
    end
    state.mineLoggedNoPick = false
    if t < (state.mineNextScan or 0) then return end
    local cands = scanMineTargets()
    if #cands == 0 then
        state.mineNextScan = t + 0.2
        return
    end
    local tg = cands[1]
    state.mineSeq = state.mineSeq + 1
    tg.seq = state.mineSeq
    state.mineTarget = tg
    state.mineBusy = true
    state.minePhase = "started"
    state.mineFinishAt = t + (tonumber(CFG.Mine.PairGap) or 0.06)
    state.mineAt = t
    state.mineStarts = state.mineStarts + 1
    pcall(function() BlockStart:FireServer(tg.x, tg.y, tg.z, tg.face, tg.seq) end)
    if CFG.Debug then
        logEvent(string.format("挖矿 Start %s %d,%d,%d seq=%d", tostring(tg.id), tg.x, tg.y, tg.z, tg.seq))
    end
end

-- ─────────────────────────────────────────────────────
-- 4.8 静默进食（不打开 UI、不调用 Use.begin，不播动画/声音）
--   服务器实测：EatStart -> 立即 EatFinish 会被拒；
--   约 1.42s 可接受（1.40s 被拒），对应 EatTime 1.6 - EatTolerance 0.2。
--   主手/副手都可以，副手可在拿着武器时吃。
-- ─────────────────────────────────────────────────────
local function foodDefOfSlot(slot)
    if not (okState and State.inv and okItems and ItemsCfg) then return nil end
    local it = State.inv[slot]
    if not it then return nil end
    local def = ItemsCfg.Defs[it.i]
    if not def or type(def.food) ~= "table" then return nil end
    return it, def, def.food
end

local function bestFoodSlot()
    local offIt, offDef, offFood = foodDefOfSlot(41)
    if CFG.Eat.UseOffhand and offIt then return 41, offIt, offDef, offFood, true end
    local bestSlot, bestScore = nil, -math.huge
    for slot = 1, 9 do
        local it, def, food = foodDefOfSlot(slot)
        if it then
            local hunger = tonumber(food.hunger or food.food or food.restore) or 0
            local sat = tonumber(food.saturation) or 0
            local score = hunger * 10 + sat
            if score > bestScore then
                bestSlot, bestScore = slot, score
            end
        end
    end
    if bestSlot then return bestSlot, foodDefOfSlot(bestSlot) end
    return nil
end

local function eatTimeFor(food)
    local base = (okHungerCfg and tonumber(HungerCfg.EatTime)) or 1.6
    local tol = (okHungerCfg and tonumber(HungerCfg.EatTolerance)) or 0.2
    if food then
        local per = tonumber(food.eatTime)
        if per and per > 0 then base = per end
    end
    if CFG.Eat.Fast then
        return math.max(0.1, base - tol + 0.03)
    end
    return base + 0.03
end

local function abortEating(why)
    if state.eatPhase == "idle" then return end
    if state.eatPhase ~= "finishing" and EatCancel then
        pcall(function() EatCancel:FireServer() end)
    end
    local prev = state.eatPrevSel
    local slot = state.eatSlot
    if not state.eatOffhand and prev and okState and State.inv[prev] and State.selected == slot then
        pcall(State.select, prev)
    end
    state.eatPhase = "idle"
    state.eatSlot = nil
    state.eatPrevSel = nil
    state.eatOffhand = false
    state.eatFails = (state.eatFails or 0) + 1
    state.eatBackoff = now() + 1
    if why and CFG.Debug then logEvent("进食取消：" .. tostring(why)) end
end

local function eatStep(t)
    if not (CFG.Eat and okState and State.inv and okItems and ItemsCfg and EatStart and EatFinish) then return end
    local food = tonumber(LP:GetAttribute("Food")) or 20
    if state.eatPhase == "idle" then
        local forced = state.forceEat == true
        if not CFG.Eat.Enabled and not forced then return end
        if t < (state.eatBackoff or 0) then return end
        if t - (state.eatLast or -10) < (tonumber(CFG.Eat.Interval) or 0.5) then return end
        if UI and UI.current ~= nil then return end
        if state.minePhase ~= "idle" then return end
        if not forced and food > (tonumber(CFG.Eat.Threshold) or 10) then return end
        if controller and controller.Use and type(controller.Use.isEating) == "function" then
            local ok, eating = pcall(controller.Use.isEating)
            if ok and eating then return end
        end
        local slot, it, def, fdef, offhand = bestFoodSlot()
        if not slot then
            state.forceEat = false
            state.eatBackoff = t + 1
            return
        end
        state.forceEat = false
        state.eatSlot = slot
        state.eatOffhand = offhand == true
        state.eatPrevSel = nil
        state.eatFood = fdef
        state.eatBeforeFood = food
        state.eatBeforeN = tonumber(it.n) or 0
        state.eatStartAt = t
        if offhand then
            if EatStart then pcall(function() EatStart:FireServer(41) end) end
            state.eatPhase = "eating"
            state.eatFinishAt = t + eatTimeFor(fdef)
            state.eatAt = t
            if CFG.Debug then logEvent("进食：副手 " .. tostring(it.i)) end
        else
            state.eatPrevSel = State.selected
            pcall(State.select, slot)
            state.lastSelectAt = now()
            state.eatPhase = "selecting"
            state.eatAt = t
        end
        return
    end

    if state.eatPhase == "selecting" then
        if t - (state.eatAt or 0) < 0.12 then return end
        if State.selected ~= state.eatSlot then
            abortEating("选中槽被改")
            return
        end
        local it = foodDefOfSlot(state.eatSlot)
        if not it then
            abortEating("食物消失")
            return
        end
        if EatStart then pcall(function() EatStart:FireServer(state.eatSlot) end) end
        state.eatPhase = "eating"
        state.eatFinishAt = t + eatTimeFor(state.eatFood)
        state.eatAt = t
        if CFG.Debug then logEvent("进食：主手 " .. tostring(it.i)) end
        return
    end

    if state.eatPhase == "eating" then
        if not state.eatOffhand and State.selected ~= state.eatSlot then
            abortEating("切换了物品")
            return
        end
        local it = foodDefOfSlot(state.eatSlot)
        if not it then
            abortEating("食物消失")
            return
        end
        if t >= (state.eatFinishAt or 0) then
            if EatFinish then pcall(function() EatFinish:FireServer() end) end
            state.eatPhase = "finishing"
            state.eatAt = t
        end
        return
    end

    if state.eatPhase == "finishing" then
        if t - (state.eatAt or 0) < 0.28 then return end
        local afterFood = tonumber(LP:GetAttribute("Food")) or 0
        local it2, _, fdef2 = foodDefOfSlot(state.eatSlot)
        local afterN = it2 and tonumber(it2.n) or 0
        local success = afterFood > (state.eatBeforeFood or 0)
            or afterN < (state.eatBeforeN or 0)
        if not state.eatOffhand then
            local prev = state.eatPrevSel
            if prev and State.inv[prev] and State.selected == state.eatSlot then
                pcall(State.select, prev)
                state.lastSelectAt = now()
            end
        end
        state.eatPhase = "idle"
        state.eatSlot = nil
        state.eatPrevSel = nil
        state.eatOffhand = false
        state.eatLast = t
        state.eatBackoff = t + (tonumber(CFG.Eat.Interval) or 0.5)
        if success then
            state.eatCount = (state.eatCount or 0) + 1
            if CFG.Debug then logEvent("进食完成") end
        else
            state.eatFails = (state.eatFails or 0) + 1
            if CFG.Debug then logEvent("进食失败（服务器未接受）") end
        end
    end
end

if getgenv().__VLKA then
    getgenv().__VLKA.applyBypass = applyBypass
    getgenv().__VLKA.mineStep = mineStep
    getgenv().__VLKA.eatStep = eatStep
    getgenv().__VLKA.weaponInfo = function()
        local stats = getWeaponStats()
        local held = okState and State.held()
        return {
            item = held and held.i or nil,
            class = stats and stats.class or nil,
            cooldown = actualCooldown(stats),
            charge = getCharge(stats, now()),
        }
    end
    getgenv().__VLKA.eatNow = function()
        state.forceEat = true
        getgenv().__VLKA.state.eatBackoff = 0
    end
end

-- ─────────────────────────────────────────────────────
-- 5. 发包（只发服务器会接受的合法包）
-- ─────────────────────────────────────────────────────
local function intervalFor(stats)
    local cd = actualCooldown(stats)
    local base
    if CFG.AutoCooldown then
        -- 自动模式：按当前武器冷却、目标受击无敌、全局 12/s 限速取最大值。
        local rate = (okCombatCfg and CombatCfg.AttackRateLimit) or 12
        base = math.max(cd + 0.06, hurtInvuln + 0.06, 1 / math.max(rate, 1) + 0.01)
    else
        base = math.max(cd * 1.06, hurtInvuln + 0.07, 0.52)
        local cps = math.max(tonumber(CFG.CPS) or 2, 0.5)
        base = math.max(base, 1 / cps)
    end
    if CFG.Jitter then base = base * (1 + math.random() * 0.12) end
    return base
end

local function canFire(stats, t)
    if not AttackRemote or not controller then return false end
    if not selfCanAttack() then return false end
    local cd = actualCooldown(stats)
    local charge = getCharge(stats, t)
    state.curCooldown = cd
    state.curCharge = charge
    if t - state.lastAttackAt < intervalFor(stats) then return false end
    if charge < 0.97 then return false end
    return true
end

local function sendAttack(target, stats, t)
    local aim = Perspective.aim()
    local origin = aim.Position
    -- 旋转模式：先真实转镜头，让画面和包一致（但包里的方向仍用 target.dir，确保命中）
    if CFG.View == "旋转" and CFG.Enabled then
        local want = target.point - origin
        if want.Magnitude > 1e-4 then
            pcall(CameraFX.lookFromVector, want.Unit)
        end
    end
    state.seq = state.seq + 1
    local q = state.seq
    local cs = (Movement and Movement.combatState and Movement.combatState()) or nil
    if CFG.Bypass.CritSpoof and cs then
        -- 平地伪造“正在下落”：g=false，并给一个超过 CritMinFallDistance 的 f。
        -- 服务器是否采信由实测决定（v1.2 面板说明里有结果）。
        cs = {
            g = false,
            f = math.max(tonumber(cs.f) or 0, 0.35),
            w = cs.w == true,
        }
    end
    local claim = {
        o = origin,
        t = target.hrp.Position,
        s = cs,
        q = q,
    }
    local sprinting = (Movement and Movement.sprinting == true) or false
    if CFG.Bypass.CritSpoof then sprinting = false end
    local ok = pcall(function()
        AttackRemote:FireServer(target.char, target.dir, sprinting, false, claim)
    end)
    if not ok then
        state.backoff[target.char] = t + 0.4
        logEvent("FireServer 失败 " .. tostring(target.char.Name))
        return false
    end
    state.lastAttackAt = t
    state.lastHurt[target.char] = t
    state.attacks = state.attacks + 1
    state.pending[q] = { char = target.char, at = t }
    pcall(Hud.touch, target.char, t)
    if CFG.Debug then
        logEvent(string.format("攻击 %s d=%.2f 入口=%.2f q=%d hp=%.1f",
            target.char.Name, target.dist, target.entry, q, target.hum.Health))
    end
    return true
end

-- ─────────────────────────────────────────────────────
-- 6. Aimbot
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

local function findAimTarget(now)
    if not CFG.Aim.Enabled then return nil end
    if CFG.Aim.Hold and not state.aimKeyDown then return nil end
    local cam = workspace.CurrentCamera
    if not cam or not Perspective or not okRules then return nil end
    local center = cam.ViewportSize / 2
    local origin = Perspective.aim().Position
    local myHrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    local best, bestScore, bestPoint = nil, math.huge, nil
    for _, entry in ipairs(collectTargets()) do
        local ok, hum, hrp = targetOK(entry)
        if ok and myHrp then
            local dWorld = (hrp.Position - myHrp.Position).Magnitude
            if dWorld <= (CFG.Aim.Range or 300) then
                local okH, lo, hi = pcall(Rules.hitbox, hrp.Position, Rules.poseOf(entry.char))
                if okH and lo and hi then
                    local point = (lo + hi) * 0.5
                    local sp = cam:WorldToViewportPoint(point)
                    if sp.Z > 0 then
                        local sd = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if sd <= CFG.Aim.FOV and sd < bestScore then
                            local v = point - origin
                            if not CFG.Aim.VisibleOnly or losClear(origin, v.Unit, v.Magnitude) then
                                best, bestScore, bestPoint = entry, sd, point
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestPoint
end

local function aimStep(now)
    if not (CFG.Aim.Enabled and Perspective and CameraFX) then return end
    if CFG.Aim.Hold and not state.aimKeyDown then return end
    local entry, point = findAimTarget(now)
    if not entry or not point then return end
    local origin = Perspective.aim().Position
    local want = point - origin
    if want.Magnitude < 1e-4 then return end
    want = want.Unit
    local smooth = math.clamp(tonumber(CFG.Aim.Smooth) or 0, 0, 0.98)
    if smooth <= 0.01 then
        pcall(CameraFX.lookFromVector, want)
    else
        local cur = Perspective.aim().LookVector
        local n = cur:Lerp(want, 1 - smooth)
        if n.Magnitude > 1e-4 then pcall(CameraFX.lookFromVector, n.Unit) end
    end
end

-- ─────────────────────────────────────────────────────
-- 7. 第三人称
-- ─────────────────────────────────────────────────────
local function stepThird()
    if not Perspective then return end
    if CFG.ThirdPerson then
        if not state.forcedThird then
            state.origPerspective = Perspective.mode
            state.forcedThird = true
        end
        if Perspective.mode ~= "back" and Perspective.setMode then
            pcall(Perspective.setMode, "back")
        end
    elseif state.forcedThird then
        if Perspective.setMode then pcall(Perspective.setMode, state.origPerspective or "first") end
        state.forcedThird = false
    end
end

-- ─────────────────────────────────────────────────────
-- 8. ESP（Drawing，12Hz，缓存）
-- ─────────────────────────────────────────────────────
local hasDrawing = false
pcall(function() hasDrawing = Drawing ~= nil and typeof(Drawing.new) == "function" end)
local function newDraw(class)
    if not hasDrawing then return nil end
    local ok, d = pcall(Drawing.new, class)
    if ok then return d end
    return nil
end

local function setTextStyle(obj)
    if not obj then return end
    obj.Size = 13
    obj.Center = true
    obj.Outline = true
    obj.OutlineColor = Color3.new(0, 0, 0)
end

local function getEspObjects(ch)
    local s = state.espCache[ch]
    if s then return s end
    s = {
        box = newDraw("Square"),
        name = newDraw("Text"),
        dist = newDraw("Text"),
        hpBg = newDraw("Square"),
        hp = newDraw("Square"),
    }
    if s.box then
        s.box.Thickness = 1
        s.box.Filled = false
    end
    setTextStyle(s.name)
    setTextStyle(s.dist)
    if s.hpBg then
        s.hpBg.Filled = true
        s.hpBg.Color = Color3.fromRGB(10, 10, 10)
        s.hpBg.Transparency = 0.25
    end
    if s.hp then
        s.hp.Filled = true
        s.hp.Color = Color3.fromRGB(90, 220, 120)
    end
    state.espCache[ch] = s
    return s
end

local function hideEsp(s)
    if not s then return end
    for _, k in ipairs({ "box", "name", "dist", "hpBg", "hp" }) do
        if s[k] then s[k].Visible = false end
    end
end

local function clearEsp()
    for ch, s in pairs(state.espCache) do
        hideEsp(s)
        for _, k in ipairs({ "box", "name", "dist", "hpBg", "hp" }) do
            if s[k] then pcall(function() s[k]:Remove() end) end
        end
        state.espCache[ch] = nil
    end
end

local function stepEsp(now)
    if now - state.lastEsp < 1 / 12 then return end
    state.lastEsp = now
    local cam = workspace.CurrentCamera
    if not hasDrawing or not cam or not okRules then return end
    if not CFG.ESP.Enabled then
        for ch, s in pairs(state.espCache) do hideEsp(s) end
        return
    end
    local origin = Perspective and Perspective.aim().Position or cam.CFrame.Position
    local aliveSet = {}
    for _, entry in ipairs(collectTargets()) do
        local ok, hum, hrp = targetOK(entry)
        if ok then
            local c = entry.char
            local dist = (hrp.Position - origin).Magnitude
            if dist <= (CFG.ESP.Range or 200) and dist > 0.1 then
                local okH, lo, hi = pcall(Rules.hitbox, hrp.Position, Rules.poseOf(c))
                if okH and lo and hi then
                    local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
                    local any = false
                    for i = 0, 7 do
                        local x = (i % 2 == 0) and lo.X or hi.X
                        local y = (math.floor(i / 2) % 2 == 0) and lo.Y or hi.Y
                        local z = (i >= 4) and hi.Z or lo.Z
                        local sp = cam:WorldToViewportPoint(Vector3.new(x, y, z))
                        if sp.Z > 0 then
                            any = true
                            if sp.X < minx then minx = sp.X end
                            if sp.X > maxx then maxx = sp.X end
                            if sp.Y < miny then miny = sp.Y end
                            if sp.Y > maxy then maxy = sp.Y end
                        end
                    end
                    if any and maxx > minx and maxy > miny then
                        local s = getEspObjects(c)
                        local center = (lo + hi) * 0.5
                        local v = center - origin
                        local visible = (v.Magnitude < 1e-4) or losClear(origin, v.Unit, v.Magnitude)
                        local color = visible and CFG.ESP.VisibleColor or CFG.ESP.HiddenColor
                        local w, h = maxx - minx, maxy - miny
                        if s.box then
                            s.box.Position = Vector2.new(minx, miny)
                            s.box.Size = Vector2.new(w, h)
                            s.box.Color = color
                            s.box.Visible = true
                        end
                        if s.name then
                            s.name.Text = c.Name
                            s.name.Position = Vector2.new((minx + maxx) * 0.5, miny - 16)
                            s.name.Color = color
                            s.name.Visible = true
                        end
                        if s.dist then
                            s.dist.Text = string.format("%.0f", dist)
                            s.dist.Position = Vector2.new((minx + maxx) * 0.5, maxy + 3)
                            s.dist.Color = color
                            s.dist.Visible = true
                        end
                        if s.hpBg and s.hp then
                            local hp = math.clamp((hum.Health or 0) / math.max(hum.MaxHealth or 20, 1), 0, 1)
                            s.hpBg.Position = Vector2.new(minx - 6, miny)
                            s.hpBg.Size = Vector2.new(3, h)
                            s.hpBg.Visible = true
                            s.hp.Position = Vector2.new(minx - 6, miny + h * (1 - hp))
                            s.hp.Size = Vector2.new(3, h * hp)
                            s.hp.Visible = true
                        end
                        aliveSet[c] = true
                    end
                end
            end
        end
    end
    for ch, s in pairs(state.espCache) do
        if not aliveSet[ch] then hideEsp(s) end
    end
    if fovCircle then
        fovCircle.Position = cam.ViewportSize / 2
        fovCircle.Radius = CFG.Aim.FOV
        fovCircle.Visible = CFG.Aim.Enabled and CFG.Aim.DrawFov
    end
end

-- ─────────────────────────────────────────────────────
-- 9. 事件 / 清理 / 主循环
-- ─────────────────────────────────────────────────────
local conns = {}
local function addConn(conn)
    if conn then conns[#conns + 1] = conn end
end

if HitConfirm then
    addConn(HitConfirm.OnClientEvent:Connect(function(char, dmg, c, d, info)
        if type(info) ~= "table" then return end
        local t = now()
        local q = info.q
        local pending = type(q) == "number" and state.pending[q] or nil
        local hitChar = (pending and pending.char) or char
        if pending then
            state.pending[q] = nil
            if info.rejected then
                state.rejects = state.rejects + 1
                if pending.char then state.backoff[pending.char] = t + 0.5 end
                logEvent(string.format("被拒 q=%d %s（方向/距离/校验）", q, tostring(pending.char and pending.char.Name)))
            elseif (dmg or 0) > 0 then
                state.hits = state.hits + 1
                if info.crit == true then
                    state.critHits = (state.critHits or 0) + 1
                else
                    state.normalHits = (state.normalHits or 0) + 1
                end
                if pending.char then state.lastHurt[pending.char] = t end
                logEvent(string.format("命中 q=%d %s dmg=%.2f crit=%s", q,
                    tostring(pending.char and pending.char.Name), dmg, tostring(info.crit)))
            else
                if pending.char then state.lastHurt[pending.char] = t end
            end
        end
        -- 手动攻击（没有 pending q）也触发目标卡和受击动画
        if type(hitChar) == "Instance" and not info.rejected then
            pcall(Hud.touch, hitChar, t)
            if (dmg or 0) > 0 then
                pcall(Hud.hit, hitChar, dmg, info.crit == true, t)
            end
        end
        if info.fresh and (dmg or 0) > 0 and type(char) == "Instance" then
            state.lastHurt[char] = t
        end
    end))
end

if Hurt then
    addConn(Hurt.OnClientEvent:Connect(function(char, dmg, crit, kb)
        if type(char) == "Instance" and (tonumber(dmg) or 0) > 0 then
            state.lastHurt[char] = now()
        end
        if char == LP.Character and type(kb) == "table" then
            state.kbIncoming = (state.kbIncoming or 0) + 1
            state.lastKb = kb
        end
    end))
end

if BlockAck then
    addConn(BlockAck.OnClientEvent:Connect(function(seq)
        local tg = state.mineTarget
        if tg and type(seq) == "number" and tg.seq == seq then
            state.mineSkip[tg.key] = now() + 1
            state.minePhase = "idle"
            state.mineBusy = false
            state.mineTarget = nil
            state.mineLast = now()
            state.mineNextScan = 0
        end
    end))
end

if BlockDeny then
    addConn(BlockDeny.OnClientEvent:Connect(function(x, y, z, reason, seq)
        local tg = state.mineTarget
        if tg and type(seq) == "number" and tg.seq == seq then
            state.mineSkip[tg.key] = now() + 2
            state.mineFails = state.mineFails + 1
            state.minePhase = "idle"
            state.mineBusy = false
            state.mineTarget = nil
            state.mineBackoff = now() + 0.25
            if CFG.Debug then logEvent("挖矿被拒：" .. tostring(reason)) end
        end
    end))
end

if SafeMineReward then
    addConn(SafeMineReward.OnClientEvent:Connect(function(reward)
        if type(reward) == "table" then
            state.mineRewards = (state.mineRewards or 0) + 1
            state.lastMineReward = reward
            if CFG.Debug then
                logEvent(string.format("挖矿奖励：%s +$%s", tostring(reward.ore), tostring(reward.money)))
            end
        end
    end))
end

if okState and State.selectedChanged and State.selectedChanged.Event then
    addConn(State.selectedChanged.Event:Connect(function()
        state.lastSelectAt = now()
    end))
end

getgenv().__VLKA_cleanup = function()
    state.stopped = true
    pcall(Hud.destroy)
    if state.minePhase == "started" and BlockCancel then
        pcall(function() BlockCancel:FireServer() end)
    end
    state.minePhase = "idle"
    state.mineBusy = false
    state.mineTarget = nil
    if state.eatPhase ~= "idle" then
        if state.eatPhase ~= "finishing" and EatCancel then
            pcall(function() EatCancel:FireServer() end)
        end
        if not state.eatOffhand then
            local prev = state.eatPrevSel
            if prev and okState and State.inv[prev] and State.selected == state.eatSlot then
                pcall(State.select, prev)
            end
        end
        state.eatPhase = "idle"
        state.eatSlot = nil
        state.eatPrevSel = nil
        state.eatOffhand = false
    end
    restoreMineTool()
    if state.sprintHeldByScript then
        state.sprintHeldByScript = false
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.LeftControl, false, game) end)
    end
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.Jump = false end) end
    state.bhopJumpHeld = nil
    state.bhopWasGround = nil
    if state.speedOrigChar and state.speedOrigChar.Parent and state.speedOrigValue ~= nil then
        pcall(function() state.speedOrigChar:SetAttribute("SpeedMult", state.speedOrigValue) end)
    end
    state.speedOrigChar = nil
    state.speedOrigValue = nil
    pcall(function() RunService:UnbindFromRenderStep("VLKA_Bypass") end)
    if Movement then
        if origKnockback then pcall(function() Movement.knockback = origKnockback end) end
        if origImpulse then pcall(function() Movement.impulse = origImpulse end) end
        if origSlowdown then pcall(function() Movement.attackerSlowdown = origSlowdown end) end
    end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    if state.jumpKeyDown then
        state.jumpKeyDown = false
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
    end
    if Perspective and state.forcedThird then
        pcall(Perspective.setMode, state.origPerspective or "first")
        state.forcedThird = false
    end
    clearEsp()
    if fovCircle then pcall(function() fovCircle:Remove() end) fovCircle = nil end
    if getgenv().__VLKA_Window then
        pcall(function() getgenv().__VLKA_Window:Destroy() end)
        getgenv().__VLKA_Window = nil
    end
    getgenv().__VLKA_cleanup = nil
end

local function triggerJump(t)
    if not VIM then return end
    state.jumpStarted = true
    state.attackedThisJump = false
    state.jumpAt = t
    state.jumpKeyDown = true
    pcall(function() VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game) end)
    task.delay(0.06, function()
        if state.jumpKeyDown then
            state.jumpKeyDown = false
            pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
        end
    end)
end

addConn(RunService.Heartbeat:Connect(function(dt)
    if state.stopped then return end
    local t = now()
    local ok, err = xpcall(function()
        if not (controller and Perspective and okRules) then return end
        maybeAutoWeapon(t)
        manageInventory(t)
        bypassStep()
        applySpeedMul()
        bhopStep(t)
        mineStep(t)
        eatStep(t)

        local kaActive = CFG.Enabled and ((not CFG.Hold) or state.kaKeyDown)
        local target = nil
        if kaActive and AttackRemote then
            target = findKillTarget(t)
            state.target = target
        else
            state.target = nil
            target = nil
        end

        if CFG.Crit then
            local cs = Movement and Movement.combatState and Movement.combatState() or nil
            local grounded = (cs == nil) or (cs.g == true)
            if state.jumpStarted and grounded and (t - state.jumpAt) > 0.08 then
                state.jumpStarted = false
                state.attackedThisJump = false
            end
            local stats, isWeapon = getWeaponStats()
            if target and kaActive and isWeapon and isReady(target, t) and selfCanAttack()
                and Movement and Movement.sprinting ~= true and grounded and not state.jumpStarted then
                if canFire(stats, t) then
                    triggerJump(t)
                end
            end
            if not target or not kaActive then
                if state.jumpStarted and grounded then
                    state.jumpStarted = false
                    state.attackedThisJump = false
                end
            end
        end

        if target and kaActive then
            local stats, isWeapon = getWeaponStats()
            local critGate = true
            if CFG.Crit then
                local cs = Movement and Movement.combatState and Movement.combatState() or nil
                local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                local vy = hrp and hrp.AssemblyLinearVelocity.Y or 0
                local falling = cs ~= nil and cs.g == false
                    and (cs.f or 0) > ((okCombatCfg and CombatCfg.CritMinFallDistance or 0.05) + 0.04)
                critGate = state.jumpStarted and not state.attackedThisJump and falling
                    and (Movement.sprinting ~= true)
                    and vy < -((okCombatCfg and CombatCfg.CritMinFallSpeed or 0.5) * 3)
            end
            if isWeapon and stats and critGate and isReady(target, t) and selfCanAttack()
                and t >= (state.backoff[target.char] or 0) then
                if canFire(stats, t) then
                    if sendAttack(target, stats, t) and CFG.Crit then
                        state.attackedThisJump = true
                    end
                end
            end
            pcall(Hud.touch, target.char, t)
        end

        if not CFG.Crit and state.jumpStarted then
            state.jumpStarted = false
            state.attackedThisJump = false
        end

        stepThird()
        aimStep(t)
        stepEsp(t)

        -- 清掉过期 pending
        for q, p in pairs(state.pending) do
            if t - p.at > 3 then state.pending[q] = nil end
        end
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok and not state.err then
        state.err = err
        warn("[VLKA] 循环报错: " .. tostring(err))
    end
end))

addConn(UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == Enum.KeyCode[CFG.Key] then
        if CFG.Hold then state.kaKeyDown = true else CFG.Enabled = not CFG.Enabled end
    elseif input.KeyCode == Enum.KeyCode[CFG.Aim.Key] then
        if CFG.Aim.Hold then state.aimKeyDown = true else CFG.Aim.Enabled = not CFG.Aim.Enabled end
    end
end))
addConn(UIS.InputEnded:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == Enum.KeyCode[CFG.Key] and CFG.Hold then state.kaKeyDown = false end
    if input.KeyCode == Enum.KeyCode[CFG.Aim.Key] and CFG.Aim.Hold then state.aimKeyDown = false end
end))

-- ─────────────────────────────────────────────────────
-- 10. UI（WindUI）
-- ─────────────────────────────────────────────────────
-- WindUI 的 Window:Destroy() 会带走它自己的 ScreenGui；缓存库还指向旧 GUI，
-- 下次 CreateWindow 就会报 "Window is not a valid member of ScreenGui 'WindUI'"。
-- 所以重新注入时清缓存 + 清旧 WindUI ScreenGui，再重新 loadstring。
local WindUI = nil
local libNote = "loaded"
getgenv().VW_WindUI = nil
pcall(function()
    local hui = gethui and gethui() or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "WindUI" or string.find(g.Name, "^WindUI/") then
            pcall(function() g:Destroy() end)
        end
    end
end)
do
    local ok, lib = pcall(function()
        if typeof(isfile) == "function" and isfile("WindUI_dist.lua") then
            return loadstring(readfile("WindUI_dist.lua"))()
        end
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
    end)
    if ok and lib then
        WindUI = lib
        getgenv().VW_WindUI = lib
        libNote = "loaded"
    else
        libNote = "fail: " .. tostring(lib)
        warn("[VLKA] WindUI 加载失败: " .. tostring(lib))
    end
end

local Window = nil
if WindUI then
    local okW, win = pcall(function()
        return WindUI:CreateWindow({
            Title = "生命偷取对战 · VLKA",
            Icon = "crosshair",
            Folder = "VLKA",
            Size = UDim2.fromOffset(500, 430),
            Theme = "Dark",
            Transparent = true,
            SideBarWidth = 112,
            HideSearchBar = true,
            OpenButton = {
                Title = "KA",
                Enabled = true,
                Draggable = true,
                Scale = 0.6,
                CornerRadius = UDim.new(1, 0),
            },
        })
    end)
    if okW then
        Window = win
        getgenv().__VLKA_Window = Window

        local tab = Window:Tab({ Title = "光环", Icon = "crosshair" })
        local sec = tab:Section({ Title = "KillAura（3 格近战）" })
        sec:Toggle({
            Title = "启用 KillAura",
            Desc = "范围内自动攻击；服务端上限 3 格 = 9 studs",
            Value = CFG.Enabled,
            Flag = "VLKA_KaOn",
            Callback = function(v) CFG.Enabled = v end,
        })
        sec:Keybind({ Title = "开关按键", Value = CFG.Key, Callback = function(k) CFG.Key = k end })
        sec:Toggle({ Title = "按住才生效", Value = CFG.Hold, Callback = function(v) CFG.Hold = v end })
        sec:Slider({
            Title = "CPS 上限", Desc = "关闭自动冷却时才用；开启时由武器冷却 / 受击无敌自动决定", Step = 1, IsTextbox = true,
            Value = { Min = 1, Max = 10, Default = CFG.CPS },
            Callback = function(v) CFG.CPS = v end,
        })
        sec:Toggle({
            Title = "自动适配武器冷却",
            Desc = "每次出手读取 Combat.cooldown() / charge()；换武器、切槽后自动等新武器满蓄力",
            Value = CFG.AutoCooldown, Flag = "VLKA_AutoCd",
            Callback = function(v) CFG.AutoCooldown = v end,
        })
        sec:Slider({
            Title = "范围（studs）", Desc = "服务端 ReachBlocks 3 × 3 = 9；超过 9 的包会被拒",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 3, Max = 9, Default = CFG.Reach },
            Callback = function(v)
                CFG.Reach = math.min(v, 9)
            end,
        })
        sec:Dropdown({
            Title = "视角模式",
            Desc = "旋转 = 镜头转过去；静默 = 镜头不动、只发瞄准包；关闭 = 只打准星已指到的目标",
            Values = { "旋转", "静默", "关闭" },
            Value = CFG.View,
            Flag = "VLKA_View",
            Callback = function(v) CFG.View = v end,
        })
        sec:Toggle({
            Title = "只打视线能到的", Desc = "VL_World / VL_Static 遮挡时跳过",
            Value = CFG.LosOnly, Callback = function(v) CFG.LosOnly = v end,
        })
        sec:Toggle({
            Title = "等受伤无敌", Desc = "目标 0.5s 受击无敌内不重复出手",
            Value = CFG.WaitHurt, Flag = "VLKA_WaitHurt",
            Callback = function(v) CFG.WaitHurt = v end,
        })
        sec:Toggle({
            Title = "间隔抖动", Desc = "只在安全间隔上追加 0~12% 随机，不会提前",
            Value = CFG.Jitter, Callback = function(v) CFG.Jitter = v end,
        })
        sec:Toggle({
            Title = "自动切武器", Desc = "手里是食物/盾/弓时切回武器槽",
            Value = CFG.AutoWeapon, Callback = function(v) CFG.AutoWeapon = v end,
        })
        sec:Toggle({
            Title = "真·下落暴击",
            Desc = "自动起跳，只在下落且满蓄力时出手；需要满蓄力、不冲刺",
            Value = CFG.Crit, Flag = "VLKA_Crit",
            Callback = function(v) CFG.Crit = v end,
        })

        local aimTab = Window:Tab({ Title = "自瞄", Icon = "target" })
        local aimSec = aimTab:Section({ Title = "Aimbot" })
        aimSec:Toggle({
            Title = "启用 Aimbot", Value = CFG.Aim.Enabled,
            Flag = "VLKA_AimOn",
            Callback = function(v) CFG.Aim.Enabled = v end,
        })
        aimSec:Keybind({ Title = "自瞄按键", Value = CFG.Aim.Key, Callback = function(k) CFG.Aim.Key = k end })
        aimSec:Toggle({ Title = "按住才生效", Value = CFG.Aim.Hold, Callback = function(v) CFG.Aim.Hold = v end })
        aimSec:Slider({
            Title = "FOV 半径", Desc = "像素，屏幕中心为圆心", Step = 5, IsTextbox = true,
            Value = { Min = 20, Max = 700, Default = CFG.Aim.FOV },
            Callback = function(v) CFG.Aim.FOV = v end,
        })
        aimSec:Slider({
            Title = "平滑", Desc = "0 = 瞬间，1 = 很慢", Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.95, Default = CFG.Aim.Smooth },
            Callback = function(v) CFG.Aim.Smooth = v end,
        })
        aimSec:Slider({
            Title = "最大距离", Step = 10, IsTextbox = true,
            Value = { Min = 20, Max = 500, Default = CFG.Aim.Range },
            Callback = function(v) CFG.Aim.Range = v end,
        })
        aimSec:Toggle({
            Title = "只瞄视线能到的", Value = CFG.Aim.VisibleOnly,
            Callback = function(v) CFG.Aim.VisibleOnly = v end,
        })
        aimSec:Toggle({
            Title = "显示 FOV 圈", Value = CFG.Aim.DrawFov,
            Callback = function(v) CFG.Aim.DrawFov = v end,
        })

        local tgt = Window:Tab({ Title = "目标", Icon = "users" })
        local tgtSec = tgt:Section({ Title = "过滤（光环 / 自瞄 / ESP 共用）" })
        tgtSec:Dropdown({
            Title = "目标类型", Values = { "全部", "玩家", "机器人", "怪物" },
            Value = CFG.Target, Flag = "VLKA_Target",
            Callback = function(v) CFG.Target = v end,
        })
        tgtSec:Dropdown({
            Title = "优先级", Values = { "最近", "血最少", "随机" },
            Value = CFG.Priority, Flag = "VLKA_Priority",
            Callback = function(v) CFG.Priority = v end,
        })

        local invTab = Window:Tab({ Title = "背包", Icon = "briefcase" })
        local invSec = invTab:Section({ Title = "静默背包管理" })
        invSec:Toggle({
            Title = "启用背包管理",
            Desc = "不打开背包界面；只通过 InvMove 移动",
            Value = CFG.Inv.Enabled, Flag = "VLKA_InvOn",
            Callback = function(v) CFG.Inv.Enabled = v end,
        })
        invSec:Toggle({
            Title = "自动装备最好护甲",
            Desc = "头/胸/腿/脚分别比较：防御、韧性、Protection、当前耐久",
            Value = CFG.Inv.EquipArmor, Flag = "VLKA_InvArmor",
            Callback = function(v) CFG.Inv.EquipArmor = v end,
        })
        invSec:Toggle({
            Title = "最好剑移到 1 号位",
            Desc = "只比较 sword 类：伤害 + 锋利，再看最大耐久/当前耐久",
            Value = CFG.Inv.SwordToSlot1, Flag = "VLKA_InvSword",
            Callback = function(v) CFG.Inv.SwordToSlot1 = v end,
        })
        invSec:Button({
            Title = "立即整理一次", Icon = "refresh-cw",
            Callback = function()
                state.invBackoff = 0
                state.invLast = -10
                manageInventory(now())
            end,
        })
        invSec:Paragraph({
            Title = "说明",
            Desc = "全程静默：不打开背包、不点击界面、不切镜头。装备护甲用 InvMove 交换到 37-40 槽；剑用 InvMove 交换到 1 号槽。原物品会自动换到空出的格子里；若当前正拿着那把剑，会同步把选中槽换到 1。",
        })

        local bypassTab = Window:Tab({ Title = "绕过", Icon = "zap" })
        local bypassSec = bypassTab:Section({ Title = "运动 / 受击绕过" })
        bypassSec:Toggle({
            Title = "无击退",
            Desc = "拦截 Hurt 下发的击退表和 Impulse 队列；只影响本地模拟",
            Value = CFG.Bypass.NoKnockback, Flag = "VLKA_NoKb",
            Callback = function(v)
                CFG.Bypass.NoKnockback = v
                applyBypass()
            end,
        })
        bypassSec:Toggle({
            Title = "无攻击减速",
            Desc = "冲砍命中后不触发 attackerSlowdown（本地减速）",
            Value = CFG.Bypass.NoSlowdown, Flag = "VLKA_NoSlow",
            Callback = function(v)
                CFG.Bypass.NoSlowdown = v
                applyBypass()
            end,
        })
        bypassSec:Toggle({
            Title = "兔子跳",
            Desc = "按住方向键时落地自动跳；和真·下落暴击互斥",
            Value = CFG.Bypass.Bhop, Flag = "VLKA_Bhop",
            Callback = function(v) CFG.Bypass.Bhop = v end,
        })
        bypassSec:Toggle({
            Title = "兔子跳自动冲刺",
            Desc = "按住方向键时模拟左 Ctrl，松开后自动恢复",
            Value = CFG.Bypass.AutoSprint, Flag = "VLKA_BhopSprint",
            Callback = function(v) CFG.Bypass.AutoSprint = v end,
        })
        bypassSec:Slider({
            Title = "移速倍率（本地）",
            Desc = "覆盖角色 SpeedMult；1.0 = 关闭。只影响客户端模拟，服务端检测待定",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 1, Max = 4, Default = CFG.Bypass.SpeedMul },
            Callback = function(v)
                CFG.Bypass.SpeedMul = v
                applySpeedMul()
            end,
        })
        bypassSec:Toggle({
            Title = "暴击包伪装",
            Desc = "平地发 s.g=false、s.f=0.35，尝试让服务器判暴击；是否采信见下方实测",
            Value = CFG.Bypass.CritSpoof, Flag = "VLKA_CritSpoof",
            Callback = function(v) CFG.Bypass.CritSpoof = v end,
        })
        bypassSec:Paragraph({
            Title = "实测",
            Desc = "无击退已确认拦到真实 Hurt 回调（kbBlocked 计数增加）；这只改本地模拟，服务端仍发击退数据。无减速接在 attackerSlowdown 上，未单独计数/定量测试。暴击伪装实测 11 次命中仅 1 次 crit=true（当时可能正在被击飞/真下落），平地伪造 s 不稳定，建议用真·下落暴击。",
        })

        local mineTab = Window:Tab({ Title = "挖矿", Icon = "pickaxe" })
        local mineSec = mineTab:Section({ Title = "安全矿洞快速挖矿" })
        mineSec:Toggle({
            Title = "启用快速挖矿",
            Desc = "只挖当前视线能到、距离内的 sm_* 矿块；不转镜头、不开界面",
            Value = CFG.Mine.Enabled, Flag = "VLKA_MineOn",
            Callback = function(v) CFG.Mine.Enabled = v end,
        })
        mineSec:Toggle({
            Title = "只挖矿石",
            Desc = "只挖 sm_*ore；关闭会连石头一起挖，打开矿脉更快",
            Value = CFG.Mine.OreOnly, Flag = "VLKA_MineOre",
            Callback = function(v) CFG.Mine.OreOnly = v end,
        })
        mineSec:Toggle({
            Title = "自动换最好的镐",
            Desc = "自动选中 1-9 快捷栏里速度最高的 pickaxe；关闭后只在手持镐时挖",
            Value = CFG.Mine.AutoPickaxe, Flag = "VLKA_MinePick",
            Callback = function(v) CFG.Mine.AutoPickaxe = v end,
        })
        mineSec:Slider({
            Title = "挖矿距离",
            Desc = "眼睛到矿块中心；服务器 BlockReach 4.5 × 3 = 13.5",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 3, Max = 13.4, Default = CFG.Mine.Radius },
            Callback = function(v) CFG.Mine.Radius = v end,
        })
        mineSec:Slider({
            Title = "Start→Finish 间隔",
            Desc = "秒；实测 0 和 0.05 都能被接受，留一点余量避免跨远程乱序",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.Mine.PairGap },
            Callback = function(v) CFG.Mine.PairGap = v end,
        })
        mineSec:Slider({
            Title = "每块之间的间隔",
            Desc = "秒；等上一块 BlockAck 后再开始下一块",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0.02, Max = 0.5, Default = CFG.Mine.CycleGap },
            Callback = function(v) CFG.Mine.CycleGap = v end,
        })
        mineSec:Paragraph({
            Title = "实测",
            Desc = "Start 后 0.00~0.05s 发 Finish 都能挖掉并拿到 SafeMineReward；只发 Finish 会 BlockDeny reason=state。同一玩家同时发多个 Start 只有最后一个有效，所以这里是 Start→Finish 逐块循环。",
        })

        local eatTab = Window:Tab({ Title = "进食", Icon = "apple" })
        local eatSec = eatTab:Section({ Title = "静默进食" })
        eatSec:Toggle({
            Title = "启用自动进食",
            Desc = "饱食度低于阈值时自动吃快捷栏 1-9（或副手）里恢复最多的食物",
            Value = CFG.Eat.Enabled, Flag = "VLKA_EatOn",
            Callback = function(v) CFG.Eat.Enabled = v end,
        })
        eatSec:Slider({
            Title = "饱食度阈值",
            Value = { Min = 0, Max = 20, Default = CFG.Eat.Threshold },
            Callback = function(v) CFG.Eat.Threshold = v end,
        })
        eatSec:Toggle({
            Title = "快速进食",
            Desc = "EatTime 1.6 - EatTolerance 0.2：约 1.43s；实测 1.42s 被接受、1.40s 被拒",
            Value = CFG.Eat.Fast, Flag = "VLKA_EatFast",
            Callback = function(v) CFG.Eat.Fast = v end,
        })
        eatSec:Toggle({
            Title = "优先从副手吃",
            Desc = "副手有食物时不切主手；副手是盾就自动退回主手吃",
            Value = CFG.Eat.UseOffhand, Flag = "VLKA_EatOff",
            Callback = function(v) CFG.Eat.UseOffhand = v end,
        })
        eatSec:Button({
            Title = "立即静默吃一口", Icon = "utensils",
            Callback = function()
                state.forceEat = true
                state.eatBackoff = 0
                state.eatLast = -10
            end,
        })
        eatSec:Paragraph({
            Title = "说明",
            Desc = "不调用 Use.begin：不打开 UI、不播吃东西动画/声音，直接 EatStart(slot) → 等 → EatFinish()。主手会临时切到食物并在吃完后切回原槽；副手食物则全程保持主手武器。无法低于约 1.4s，原因见说明页。",
        })

        local viewTab = Window:Tab({ Title = "显示", Icon = "eye" })
        local camSec = viewTab:Section({ Title = "相机" })
        camSec:Toggle({
            Title = "强制第三人称", Desc = "调用游戏自己的 Perspective.setMode(\"back\")",
            Value = CFG.ThirdPerson, Flag = "VLKA_Third",
            Callback = function(v) CFG.ThirdPerson = v end,
        })
        local espSec = viewTab:Section({ Title = "ESP" })
        espSec:Toggle({
            Title = "启用 ESP", Value = CFG.ESP.Enabled,
            Flag = "VLKA_EspOn",
            Callback = function(v) CFG.ESP.Enabled = v end,
        })
        espSec:Slider({
            Title = "ESP 距离", Step = 10, IsTextbox = true,
            Value = { Min = 30, Max = 500, Default = CFG.ESP.Range },
            Callback = function(v) CFG.ESP.Range = v end,
        })
        espSec:Colorpicker({
            Title = "可见颜色", Default = CFG.ESP.VisibleColor,
            Callback = function(c) CFG.ESP.VisibleColor = c end,
        })
        espSec:Colorpicker({
            Title = "被挡颜色", Default = CFG.ESP.HiddenColor,
            Callback = function(c) CFG.ESP.HiddenColor = c end,
        })

        local hudSec = viewTab:Section({ Title = "目标信息卡" })
        hudSec:Toggle({
            Title = "启用目标信息卡",
            Desc = "显示正在攻击或最近命中的目标：头像、心数、护甲值、四件装备、血条",
            Value = CFG.TargetHud.Enabled, Flag = "VLKA_HudOn",
            Callback = function(v) CFG.TargetHud.Enabled = v end,
        })
        hudSec:Toggle({
            Title = "只显示玩家",
            Desc = "关闭后机器人/怪物也会显示（没有头像，用首字母占位）",
            Value = CFG.TargetHud.PlayersOnly, Flag = "VLKA_HudPlayers",
            Callback = function(v) CFG.TargetHud.PlayersOnly = v end,
        })
        hudSec:Toggle({
            Title = "受击动画",
            Desc = "命中时头像抖动 + 红闪 + 弹出伤害数字",
            Value = CFG.TargetHud.HitAnim, Flag = "VLKA_HudHitAnim",
            Callback = function(v) CFG.TargetHud.HitAnim = v end,
        })
        hudSec:Slider({
            Title = "显示时长",
            Desc = "最后一次看到或命中目标后保留的秒数",
            Step = 1, IsTextbox = true,
            Value = { Min = 2, Max = 15, Default = CFG.TargetHud.Duration },
            Callback = function(v) CFG.TargetHud.Duration = v end,
        })
        hudSec:Button({
            Title = "预览目标卡",
            Icon = "eye",
            Callback = function()
                if not Hud.preview() then
                    logEvent("目标卡预览失败：找不到目标")
                end
            end,
        })
        hudSec:Paragraph({
            Title = "说明",
            Desc = "❤ 是目标当前心数（生命÷2），右边蓝色图标是护甲总防御（铁套=15）。命中确认（HitConfirm，含手动攻击）时触发受击动画。卡在左上角，只显示本地客户端看到的内容。",
        })

        local cfgTab = Window:Tab({ Title = "配置", Icon = "save" })
        local cfgSec = cfgTab:Section({ Title = "配置存档" })
        local cfgName = "default"
        cfgSec:Input({
            Title = "配置名", Placeholder = "default", Value = "default",
            Flag = "VLKA_ConfigName",
            Callback = function(text)
                if text and text ~= "" then cfgName = text end
            end,
        })
        cfgSec:Button({
            Title = "保存配置", Icon = "save",
            Callback = function()
                local ok, err = saveConfig(cfgName)
                if WindUI.Notify then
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
            Title = "读取配置", Icon = "folder-open",
            Callback = function()
                local ok, err = loadConfig(cfgName)
                if WindUI.Notify then
                    pcall(function()
                        WindUI:Notify({
                            Title = ok and "已读取" or "读取失败",
                            Content = ok and ("配置 " .. cfgName .. " 已生效（面板显示需重新注入后刷新）") or tostring(err),
                            Duration = 3,
                        })
                    end)
                end
            end,
        })
        cfgSec:Paragraph({
            Title = "说明",
            Desc = "存到执行器工作区 VLKA_<名字>.json，覆盖 CFG（含子表和颜色）。读取后功能立即生效，控件显示要重新注入才同步。",
        })

        cfgSec:Toggle({
            Title = "调试日志",
            Desc = "在控制台打印每次攻击 / 命中 / 被拒",
            Value = CFG.Debug,
            Callback = function(v) CFG.Debug = v end,
        })

        local infoTab = Window:Tab({ Title = "说明", Icon = "info" })
        infoTab:Paragraph({
            Title = "服务端校验（实测）",
            Desc = "1) 方向没打到目标 → HitConfirm rejected=true。2) 距离 12.9 / 18.4 studs 被拒，7.4 命中；上限 = ReachBlocks 3 × 3 = 9。3) claim.o 偏移 3 studs → 不掉血；claim.t 偏移 5 → 不掉血。4) 有目标时 air=true → 不掉血。5) 目标 0.5s 受击无敌 + 武器冷却，连点只出 0~小伤害。6) 重复 q 不校验。",
        })
        infoTab:Paragraph({
            Title = "本脚本做法",
            Desc = "攻击包仍用真实眼睛 o、真实目标位置 t、真实 combatState s、方向对准碰撞盒、距离 ≤ 9、air=false；节奏自动读取当前武器 真实冷却 / charge。v1.2 新增绕过和挖矿/进食开关，默认关闭的项不会发送额外东西。",
        })
        infoTab:Paragraph({
            Title = "v1.2 实测",
            Desc = "自动冷却：钻石剑轮询到 Combat.cooldown()=0.625s。挖矿：Start→Finish 0.00s / 0.05s 都被接受并拿到 SafeMineReward（铁镐挖石头标准 0.40s）；只发 Finish 返回 reason=state；同一玩家多个 Start 只有最后一个有效。进食：EatStart→1.42s→EatFinish 被接受，1.40s 和立即 Finish 被拒；副手进食全程不切主手。",
        })
        infoTab:Paragraph({
            Title = "尚未移植 / 需注意",
            Desc = "直接改角色 CFrame 在本机可以瞬移（本次测试曾用来快速移到矿区和怪物旁），但未做成正式开关，可能卡方块或被服务端拉回。兔子跳尚未做与正常移动的速度对比；暴击伪装的平地分支基本不生效（11 次中仅 1 次 crit，疑似当时真的在下落）。不要把任何一项当成“服务器查不到”。",
        })
    else
        warn("[VLKA] 窗口创建失败: " .. tostring(win))
    end
end

print("[VLKA] v1.3 已加载 · controller=" .. tostring(controller ~= nil)
    .. " · rules=" .. tostring(okRules)
    .. " · state=" .. tostring(okState)
    .. " · combat=" .. tostring(okCombat)
    .. " · attackRemote=" .. tostring(AttackRemote ~= nil)
    .. " · mine=" .. tostring(BlockStart ~= nil and BlockFinish ~= nil)
    .. " · eat=" .. tostring(EatStart ~= nil and EatFinish ~= nil)
    .. " · hud=" .. tostring(Hud ~= nil)
    .. " · windui=" .. libNote
    .. " · window=" .. tostring(Window ~= nil))
