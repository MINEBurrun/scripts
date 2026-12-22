-- blood-zone-silent-aim.luau  v29
-- 血液区域：静默自瞄 + Ragebot + WindUI 界面
--
-- 本作瞄准基于光标（Cursor:GetHit），所以 FOV 圆心用鼠标/触摸位置，不是屏幕中心。
-- v14 新增 Ragebot（含自动开火）：头/躯干/根部多点采样 + 部位伤害估算 + 可选命中率采样，
-- 按「能击杀 > 伤害 > 命中率 > 屏幕距离」选点；关掉即退回 v10 的静默自瞄。
-- 伤害表：本作 Humanoid.MaxHealth = 100，默认头 100、躯干 35、根 25、不做距离衰减。
-- 护盾 = Character:GetAttribute("Immune")，另过滤 Escaped / Downed / Dead。
--
-- v5 修复索敌：
-- 1. 去掉 0.35 秒粘滞，每发按开火瞬间重算最近目标。
-- 2. 排除相机后方目标（ScreenPos.Z > 0）。
-- 3. 近处头部出屏时用头/躯干取更近者做圈内判定，弹道仍打头。
-- 4. 视线从角色根部到头部检测，排除自己；可选穿墙锁敌。
-- 5. 目标缓存按 20Hz 刷新，射击时再实时算一次。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local WorkspaceService = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if getgenv().__BZSA and getgenv().__BZSA.Version == 29 then
    return "BZSA v29 already running"
end

local TOKEN = tostring(os.clock()) .. tostring(math.random(1, 1e9))
getgenv().__BZSA_Owner = TOKEN

-- 断掉上一版留下的循环：重复执行不会再叠出几个 RenderStepped 互相抢 C0
if type(getgenv().__BZConnections) == "table" then
    for _, Conn in ipairs(getgenv().__BZConnections) do
        pcall(function() Conn:Disconnect() end)
    end
end
getgenv().__BZConnections = {}

-- 旧实例（v5 / v10）还在跑时：把它的自瞄关掉，避免抢方向；ESP/倒油/视野也停掉
-- 注意只能改它的配置表，停不掉它的渲染循环——重进地图是最干净的做法。
local OldBZConfig = getgenv().BZ_Config
if OldBZConfig and typeof(OldBZConfig) == "table" then
    pcall(function()
        if OldBZConfig.Aim then OldBZConfig.Aim.Enabled = false end
        if OldBZConfig.ESP then OldBZConfig.ESP.Enabled = false end
        if OldBZConfig.Pour then OldBZConfig.Pour.Enabled = false end
        if OldBZConfig.View then OldBZConfig.View.Unlock = false end
    end)
end

local CONFIG = {
    Aim = {
        Enabled = true,
        FOV = 250,
        FilterShield = true,
        FilterEscaped = true,
        FilterDowned = false,
        IgnoreWalls = false,
        ShowCircle = true,
        ShowLabel = true,
        Omni360 = true,     -- 360° 全向索敌：忽略 FOV，按世界距离选最近
        MaxDist = 1200,     -- 360 模式下的最远距离
        Whitelist = {},     -- 白名单：名单里的玩家不锁
    },
    Rage = {
        Enabled = false,        -- 关掉 = 原版静默自瞄
        KillOnly = false,       -- 只打"这一下能带走"的点
        Points = 3,             -- 每个部位采样点数：1 中心 / 3 中心+左右 / 5 +上下
        MinDamage = 0,          -- 估算伤害低于它就不打
        MinHitchance = 0,       -- 0 = 不算命中率（省射线）
        Samples = 6,            -- 命中率采样次数 2..12
        ConeDeg = 1.5,          -- 命中率采样的散布锥（度）
        HeadDamage = 100,       -- 部位伤害表（按游戏调）
        BodyDamage = 35,
        RootDamage = 25,
        FalloffPer100 = 0,      -- 每 100 studs 衰减比例（本作默认不衰减）
        MaxPlans = 24,          -- 单次扫描最多评估多少个点
        AutoFire = false,       -- 圈里有人就自动开枪（不用按键）
        FireInterval = 0.15,    -- 自动开火间隔（秒）
        FireMode = "input",     -- "input"=模拟鼠标点击 / "tool"=Tool:Activate()
        AutoRange = 0,          -- 0=不限；>0 只在这么近才自动开火
        AutoEquip = true,       -- 手上没枪时，从背包自动拿一把
        CameraAim = false,      -- 相机锁（可见转向）：静默无效时用
        CameraSmooth = 0.4,     -- 相机转向平滑度
        CursorAim = true,       -- 接管 Cursor:GetHit（本作真正的瞄准入口）
        BuiltinAuto = true,     -- 用游戏自带 MobileAutoshoot 自动开火（零输入）
        Tracer = true,          -- 画弹道轨迹
        TracerThickness = 2,    -- 轨迹粗细
    },
    Ammo = {
        Infinite = false,   -- 弹药钉在满弹（客户端）
        FastReload = false, -- 换弹时间压到 0.05 秒
        ReloadTime = 0.05,
    },
    Weapon = {
        FastFire = false,   -- 射速：把 ShootTime 压到下面这个值
        FireRate = 0.02,
        FullAuto = false,   -- 所有武器改成 Auto（按住连发）
        NoSpread = false,   -- 散射清零
    },
    Derp = {
        Enabled = false,    -- 陀螺：原地转，不影响走路
        Speed = 720,        -- 转速度/秒
        HeadDown = true,    -- 低头
        HeadAngle = 75,     -- 低头角度
    },
    Pour = {
        Enabled = false,    -- 快速倒油（自动持续 + 提速铺油）
        Speed = 40,         -- 倒油时的移速
    },
    View = {
        Unlock = false,       -- 解锁视野 / 自由缩放
        FOV = 90,             -- 相机视场角
        MaxZoom = 200,        -- 最大缩放距离
    },
    ESP = {
        Enabled = true,
        Los = true,         -- 可见性变色：看得见蓝、被挡红
        Highlight = true,   -- 角色高亮
        Custom = false,     -- 自绘：方框 + 名字 + 距离（像素字体，字号随距离缩放）
        Hud = true,         -- 屏幕顶部显示可见/不可见人数
    },
    Colors = {
        Accent = Color3.fromRGB(255, 92, 92),
        Enemy = Color3.fromRGB(255, 82, 82),
        Shield = Color3.fromRGB(255, 205, 70),
        Muted = Color3.fromRGB(235, 242, 250),
    },
}
getgenv().BZ_Config = CONFIG
getgenv().__BZDBG = { ticks = 0, sends = 0, err = nil }

local InSilentAim = false
local LastShotAt = 0
local LastShotOrigin = nil
local InDirectFire = false

-- 清掉上一次实例留下的 chams 高亮
pcall(function()
    local Folder = WorkspaceService:FindFirstChild("Characters")
    if Folder then
        for _, c in ipairs(Folder:GetChildren()) do
            local h = c:FindFirstChild("BZSA_HL")
            if h then h:Destroy() end
        end
    end
end)

-- ── 状态判定 ──────────────────────────────────────────
local function HasShield(Character)
    if Character:GetAttribute("Immune") == true then
        return true
    end
    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
    if Humanoid and Humanoid:GetAttribute("Immune") == true then
        return true
    end
    local FF = Character:FindFirstChildOfClass("ForceField")
    if FF and FF.Visible ~= false then
        return true
    end
    if Humanoid then
        local HFF = Humanoid:FindFirstChildOfClass("ForceField")
        if HFF and HFF.Visible ~= false then
            return true
        end
    end
    return false
end

local function IsAlive(Character)
    if not Character or not Character:IsDescendantOf(WorkspaceService) then
        return false
    end
    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
    if not Humanoid or Humanoid.Health <= 0 then
        return false
    end
    if Character:GetAttribute("Dead") or Humanoid:GetAttribute("Dead") then
        return false
    end
    if CONFIG.Aim.FilterEscaped and Character:GetAttribute("Escaped") == true then
        return false
    end
    if CONFIG.Aim.FilterDowned and Character:GetAttribute("Downed") == true then
        return false
    end
    if CONFIG.Aim.FilterShield and HasShield(Character) then
        return false
    end
    return true
end

-- 白名单：名字 / 显示名 / UserId 任一命中就跳过
local function IsWhitelisted(Character)
    local List = CONFIG.Aim.Whitelist
    if not List or #List == 0 then
        return false
    end
    local Player = Players:GetPlayerFromCharacter(Character)
    local Name = Player and Player.Name or Character.Name
    local Display = Player and Player.DisplayName
    local Id = Player and tostring(Player.UserId)
    for _, Entry in ipairs(List) do
        if Entry == Name or Entry == Display or Entry == Id or Entry == Character.Name then
            return true
        end
    end
    return false
end

local function GetHead(Character)
    return Character:FindFirstChild("Head")
end

local function GetBody(Character)
    return Character:FindFirstChild("Torso")
        or Character:FindFirstChild("UpperTorso")
        or Character:FindFirstChild("HumanoidRootPart")
end

local function GetDisplayName(Character)
    local Player = Players:GetPlayerFromCharacter(Character)
    if Player then
        return Player.DisplayName ~= "" and Player.DisplayName or Player.Name
    end
    return Character.Name
end

-- ── 视线 ─────────────────────────────────────────────
local VisParams = RaycastParams.new()
VisParams.FilterType = Enum.RaycastFilterType.Exclude
VisParams.CollisionGroup = "WeaponDetection"

local function IsVisible(Part, Character)
    local MyChar = LocalPlayer.Character
    if not MyChar then
        return false
    end
    local Root = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
    if not Root then
        return false
    end
    VisParams.FilterDescendantsInstances = {MyChar}
    local Result = WorkspaceService:Raycast(Root.Position, Part.Position - Root.Position, VisParams)
    if not Result then
        return true
    end
    return Result.Instance:IsDescendantOf(Character)
end

-- ── 索敌 ─────────────────────────────────────────────
local function ScreenDist(Camera, Part, Center)
    local ScreenPos, OnScreen = Camera:WorldToViewportPoint(Part.Position)
    if not OnScreen or ScreenPos.Z <= 0 then
        return math.huge
    end
    return (Vector2.new(ScreenPos.X, ScreenPos.Y) - Center).Magnitude
end

local function FindNearest()
    local Camera = WorkspaceService.CurrentCamera
    local MyChar = LocalPlayer.Character
    local Folder = WorkspaceService:FindFirstChild("Characters")
    if not Camera or not MyChar or not Folder then
        return nil, nil
    end

    local MyRoot = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
    if not MyRoot then
        return nil, nil
    end

    local Best, BestScore = nil, math.huge

    for _, Character in ipairs(Folder:GetChildren()) do
        if Character ~= MyChar and not IsWhitelisted(Character) and IsAlive(Character) then
            local Head = GetHead(Character)
            if Head then
                local Score
                if CONFIG.Aim.Omni360 then
                    -- 360°：不看屏幕/朝向，只按世界距离
                    Score = (Head.Position - MyRoot.Position).Magnitude
                    if Score > CONFIG.Aim.MaxDist then
                        Score = math.huge
                    end
                else
                    -- 普通模式：光标圆圈内、按屏幕距离
                    local Center = UserInputService:GetMouseLocation()
                    local Body = GetBody(Character)
                    local HeadDist = ScreenDist(Camera, Head, Center)
                    local BodyDist = Body and ScreenDist(Camera, Body, Center) or math.huge
                    Score = math.min(HeadDist, BodyDist)
                    if Score > CONFIG.Aim.FOV then
                        Score = math.huge
                    end
                end

                if Score < BestScore then
                    if CONFIG.Aim.IgnoreWalls or IsVisible(Head, Character) then
                        Best = Head
                        BestScore = Score
                    end
                end
            end
        end
    end
    return Best, BestScore
end

-- ── Ragebot ──────────────────────────────────────────
-- 完整评分只在开火那一刻跑（hook 里 Full=true）；主循环视觉仍用 FindNearest 省钱。
local RageState = {
    LastPlan = nil,
    LastAt = 0,
    LastReason = nil,
    Plans = 0,
    CostMs = 0,
    Rewrites = 0,
    LastRewriteTo = nil,
}

local HitParams = RaycastParams.new()
HitParams.FilterType = Enum.RaycastFilterType.Exclude
HitParams.IgnoreWater = true

local function RageTargets(Character)
    local List = {}
    local Head = Character:FindFirstChild("Head")
    if Head then
        List[#List + 1] = { Part = Head, Name = "Head", Base = CONFIG.Rage.HeadDamage }
    end
    local Torso = Character:FindFirstChild("UpperTorso") or Character:FindFirstChild("Torso")
    if Torso then
        List[#List + 1] = { Part = Torso, Name = Torso.Name, Base = CONFIG.Rage.BodyDamage }
    end
    local Root = Character:FindFirstChild("HumanoidRootPart")
    if Root and Root ~= Torso then
        List[#List + 1] = { Part = Root, Name = "HumanoidRootPart", Base = CONFIG.Rage.RootDamage }
    end
    return List
end

local function BuildPoints(Part, Count)
    local Points = { Part.Position }
    if Count <= 1 then
        return Points
    end
    local Half = Part.Size * 0.5 * 0.35
    local Offsets = {
        Vector3.new(Half.X, 0, 0),
        Vector3.new(-Half.X, 0, 0),
    }
    if Count >= 5 then
        Offsets[#Offsets + 1] = Vector3.new(0, Half.Y, 0)
        Offsets[#Offsets + 1] = Vector3.new(0, -Half.Y, 0)
    end
    for i = 1, math.min(#Offsets, Count - 1) do
        Points[#Points + 1] = Part.CFrame:PointToWorldSpace(Offsets[i])
    end
    return Points
end

local function DamageAt(Base, Dist)
    local Falloff = math.clamp(1 - (Dist / 100) * CONFIG.Rage.FalloffPer100, 0.4, 1)
    return Base * Falloff
end

local function IsVisiblePos(Pos, Character)
    local MyChar = LocalPlayer.Character
    if not MyChar then
        return false
    end
    local Root = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
    if not Root then
        return false
    end
    VisParams.FilterDescendantsInstances = { MyChar }
    local Result = WorkspaceService:Raycast(Root.Position, Pos - Root.Position, VisParams)
    if not Result then
        return true
    end
    return Result.Instance:IsDescendantOf(Character)
end

local function SampleHitchance(Origin, Pos, Character)
    local Samples = math.clamp(math.floor(CONFIG.Rage.Samples), 2, 12)
    local Cone = math.rad(math.max(CONFIG.Rage.ConeDeg, 0))
    if Cone <= 0 then
        return 1
    end
    local Delta = Pos - Origin
    if Delta.Magnitude < 0.01 then
        return 1
    end
    local BaseDir = Delta.Unit
    local Range = Delta.Magnitude + 8
    HitParams.FilterDescendantsInstances = { LocalPlayer.Character }
    local Hits = 0
    for i = 1, Samples do
        local Jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
        local Dir = (BaseDir + Jitter * Cone).Unit
        local Result = WorkspaceService:Raycast(Origin, Dir * Range, HitParams)
        if Result and Result.Instance:IsDescendantOf(Character) then
            Hits = Hits + 1
        end
    end
    return Hits / Samples
end

local function RageBetter(A, B)
    if not B then
        return true
    end
    if A.CanKill ~= B.CanKill then
        return A.CanKill
    end
    if math.abs(A.Damage - B.Damage) > 0.5 then
        return A.Damage > B.Damage
    end
    if math.abs(A.Hitchance - B.Hitchance) > 0.05 then
        return A.Hitchance > B.Hitchance
    end
    return A.ScreenDist < B.ScreenDist
end

local function RageSelect(Origin, Full)
    local Camera = WorkspaceService.CurrentCamera
    local MyChar = LocalPlayer.Character
    local Folder = WorkspaceService:FindFirstChild("Characters")
    if not Camera or not MyChar or not Folder then
        RageState.LastReason = "no_scene"
        return nil
    end
    local MyRoot = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
    if not MyRoot then
        RageState.LastReason = "no_root"
        return nil
    end

    Origin = Origin or MyRoot.Position
    local Mouse = UserInputService:GetMouseLocation()
    local Best = nil
    local Plans = 0
    local SkipFov, SkipWall, SkipDmg = 0, 0, 0
    local PointCount = Full and math.clamp(math.floor(CONFIG.Rage.Points), 1, 7) or 1
    local T0 = os.clock()

    -- 先按距离排序再评估：预算有限时优先近处目标，避免远处先吃掉配额
    local Candidates = {}
    for _, Character in ipairs(Folder:GetChildren()) do
        if Character ~= MyChar and not IsWhitelisted(Character) and IsAlive(Character) then
            local Head = Character:FindFirstChild("Head")
            if Head then
                Candidates[#Candidates + 1] = {
                    Character = Character,
                    Dist = (Head.Position - MyRoot.Position).Magnitude,
                }
            end
        end
    end
    table.sort(Candidates, function(A, B)
        return A.Dist < B.Dist
    end)

    for _, Cand in ipairs(Candidates) do
        local Character = Cand.Character
        if Plans >= CONFIG.Rage.MaxPlans then
            if Best then
                break
            end
        end
        if true then
            local Humanoid = Character:FindFirstChildOfClass("Humanoid")
            local Hp = Humanoid and Humanoid.Health or 100
            for _, Entry in ipairs(RageTargets(Character)) do
                local Points = BuildPoints(Entry.Part, PointCount)
                local CenterVisible = false
                for PointIndex, Pos in ipairs(Points) do
                    if CenterVisible and PointIndex > 1 then
                        break
                    end
                    if Plans >= CONFIG.Rage.MaxPlans then
                        break
                    end
                    local ScreenDistValue = nil

                    if CONFIG.Aim.Omni360 or (CONFIG.Rage.BuiltinAuto and CONFIG.Rage.CursorAim) then
                        -- 游戏自带自动射击不依赖光标，按世界距离挑人
                        local World = (Pos - MyRoot.Position).Magnitude
                        if World > CONFIG.Aim.MaxDist then
                            SkipFov = SkipFov + 1
                        else
                            ScreenDistValue = World
                        end
                    else
                        local SD = ScreenDist(Camera, { Position = Pos }, Mouse)
                        if SD > CONFIG.Aim.FOV then
                            SkipFov = SkipFov + 1
                        else
                            ScreenDistValue = SD
                        end
                    end

                    if ScreenDistValue then
                        Plans = Plans + 1
                        local VisibleNow = CONFIG.Aim.IgnoreWalls or IsVisiblePos(Pos, Character)
                        if PointIndex == 1 then
                            CenterVisible = VisibleNow
                        end
                        if not VisibleNow then
                            SkipWall = SkipWall + 1
                        else
                            local WorldDist = (Pos - MyRoot.Position).Magnitude
                            local Damage = DamageAt(Entry.Base, WorldDist)
                            local CanKill = Damage >= Hp
                            local Chance = 1
                            if Full and CONFIG.Rage.MinHitchance > 0 then
                                Chance = SampleHitchance(Origin, Pos, Character)
                            end

                            local Pass = true
                            if CONFIG.Rage.KillOnly and not CanKill then
                                Pass = false
                            end
                            if Damage < CONFIG.Rage.MinDamage then
                                Pass = false
                            end
                            if Chance < CONFIG.Rage.MinHitchance then
                                Pass = false
                            end

                            if Pass then
                                local Plan = {
                                    Character = Character,
                                    Part = Entry.Part,
                                    Name = Entry.Name,
                                    Pos = Pos,
                                    Damage = Damage,
                                    CanKill = CanKill,
                                    Hitchance = Chance,
                                    ScreenDist = ScreenDistValue,
                                    WorldDist = WorldDist,
                                }
                                if RageBetter(Plan, Best) then
                                    Best = Plan
                                end
                            else
                                SkipDmg = SkipDmg + 1
                            end
                        end
                    end
                end
            end
        end
    end

    RageState.Plans = Plans
    RageState.CostMs = (os.clock() - T0) * 1000
    if Best then
        RageState.LastReason = nil
    elseif SkipWall > 0 then
        RageState.LastReason = "not_visible"
    elseif SkipFov > 0 then
        RageState.LastReason = "outside_fov"
    elseif SkipDmg > 0 then
        RageState.LastReason = "dmg_or_chance"
    else
        RageState.LastReason = "no_target"
    end
    return Best
end

local function SelectAim(Origin, Full)
    if not CONFIG.Aim.Enabled then
        return nil
    end
    if CONFIG.Rage.Enabled then
        local Plan = RageSelect(Origin, Full)
        if Plan then
            RageState.LastPlan = Plan
            RageState.LastAt = os.clock()
            return Plan.Part, Plan.Pos, Plan
        end
        return nil
    end
    local Part = FindNearest()
    if Part then
        return Part, Part.Position, nil
    end
    return nil
end

-- ── 接管 Cursor:GetHit（本作真正的瞄准入口）──────────
-- LocalGun.ProcessShot 用 Cursor:GetHit() 决定子弹方向：
--   方向 = (GetHit() - 枪口) 再套散布 → 客户端 Raycast → GunHit 上报。
-- 改这里等于让游戏自己把子弹算到目标身上，属于"真·静默"，不是伪造命中。
local Settings = LocalPlayer:FindFirstChild("Settings")
local OrigAutoshoot = Settings and Settings:GetAttribute("MobileAutoshoot")
local CursorCache = { At = 0, Pos = nil }

local CursorClass = nil
pcall(function()
    local Mod = require(game:GetService("ReplicatedStorage").Modules.Client.HUD.GameUi.Cursor)
    if type(Mod) == "table" and type(Mod.GetHit) == "function" then
        CursorClass = Mod
    end
end)

-- 抓当前武器实例：优先用 ProcessShot 的 self，没有就扫一遍函数 upvalue
local GunScan = { At = 0, Cached = nil }

function FindGunInstance()
    local Cached = GunScan.Cached
    if Cached and type(Cached) == "table" and rawget(Cached, "Tool") then
        local Tool = rawget(Cached, "Tool")
        if typeof(Tool) == "Instance" and Tool.Parent ~= nil then
            return Cached
        end
    end
    local Now = os.clock()
    if Now - GunScan.At < 1 then
        return GunScan.Cached
    end
    GunScan.At = Now

    local Found = nil
    local Fallback = nil
    local Ok = pcall(function()
        for _, Obj in pairs(getgc()) do
            if type(Obj) == "function" then
                local OkU, Ups = pcall(getupvalues, Obj)
                if OkU and type(Ups) == "table" then
                    for _, V in pairs(Ups) do
                        if type(V) == "table" then
                            local T = rawget(V, "Tool")
                            if typeof(T) == "Instance" and T:IsA("Tool") and T.Parent ~= nil then
                                if rawget(V, "Equipped") then
                                    Found = V
                                    return
                                elseif not Fallback then
                                    Fallback = V
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
    if not Found then
        Found = Fallback
    end
    GunScan.Cached = Found
    return Found
end

-- 抓武器实例：ProcessShot 被调用时把 self 记下来，之后可以直接调它的 ShootRequest()
local LocalGunClass = nil
pcall(function()
    local Mod = require(game:GetService("ReplicatedStorage").Modules.Client.Game.WeaponClient.LocalWeapon.LocalGun)
    if type(Mod) == "table" and type(Mod.ProcessShot) == "function" then
        LocalGunClass = Mod
    end
end)

if LocalGunClass then
    local OldProcessShot = LocalGunClass.ProcessShot
    LocalGunClass.ProcessShot = function(Self, ...)
        getgenv().__BZWeapon = Self
        if CONFIG.Ammo.FastReload then
            pcall(function() Self.Settings.ReloadTime = CONFIG.Ammo.ReloadTime end)
        end
        return OldProcessShot(Self, ...)
    end
end

if CursorClass then
    local OldGetHit = CursorClass.GetHit
    CursorClass.GetHit = function(Self)
        if CONFIG.Aim.Enabled and CONFIG.Rage.Enabled and CONFIG.Rage.CursorAim then
            local Now = os.clock()
            if CursorCache.Pos and (Now - CursorCache.At) < 0.1 then
                return CursorCache.Pos
            end
            InSilentAim = true
            local Plan = RageSelect(nil, false)
            InSilentAim = false
            if Plan then
                RageState.LastPlan = Plan
                RageState.LastAt = Now
                CursorCache.Pos = Plan.Pos
                CursorCache.At = Now
                return Plan.Pos
            end
            CursorCache.Pos = nil
        end
        if OldGetHit then
            local Ok, Value = pcall(OldGetHit, Self)
            if Ok then
                return Value
            end
        end
        return nil
    end
end

-- ── 弹道轨迹 ─────────────────────────────────────────
local Tracers = {}

local function AddTracer(From, To)
    if not CONFIG.Rage.Tracer then
        return
    end
    local Line = Drawing.new("Line")
    Line.Thickness = CONFIG.Rage.TracerThickness
    Line.Color = CONFIG.Colors.Accent
    Line.Transparency = 0.9
    Line.Visible = false
    table.insert(Tracers, { Line = Line, From = From, To = To, Born = os.clock(), Life = 0.35 })
    if #Tracers > 24 then
        local Old = table.remove(Tracers, 1)
        if Old then
            pcall(function() Old.Line:Remove() end)
        end
    end
end

local function UpdateTracers()
    local Cam = WorkspaceService.CurrentCamera
    for i = #Tracers, 1, -1 do
        local T = Tracers[i]
        local Age = os.clock() - T.Born
        if not Cam or Age >= T.Life then
            pcall(function() T.Line:Remove() end)
            table.remove(Tracers, i)
        else
            local A, OnA = Cam:WorldToViewportPoint(T.From)
            local B, OnB = Cam:WorldToViewportPoint(T.To)
            if OnA and OnB and A.Z > 0 and B.Z > 0 then
                T.Line.From = Vector2.new(A.X, A.Y)
                T.Line.To = Vector2.new(B.X, B.Y)
                T.Line.Transparency = 0.9 * (1 - Age / T.Life)
                T.Line.Visible = true
            else
                T.Line.Visible = false
            end
        end
    end
end

-- ── 自动开火（Ragebot Triggerbot）────────────────────
-- 只要圈里有"能打"的目标就自己开枪，不需要按住鼠标。
-- 开火后走游戏自己的射击链路，再由上面的 Raycast hook 改成 Ragebot 选的点。
local AutoFire = {
    LastFire = 0,
    Fires = 0,
    LastErr = nil,
    LastTarget = nil,
}

local VIM = game:GetService("VirtualInputManager")

-- 按优先级找枪：手枪 > 步枪 > 冲锋枪 > 霰弹 > 狙击 > 其它；minigun 有预热，跳过
local WeaponPriority = { "pistol", "rifle", "smg", "shotgun", "sniper", "launcher", "crossbow", "gun", "bow" }

local function FindBackpackWeapon()
    local Backpack = LocalPlayer:FindFirstChild("Backpack")
    if not Backpack then
        return nil
    end
    for _, Keyword in ipairs(WeaponPriority) do
        for _, Tool in ipairs(Backpack:GetChildren()) do
            if Tool:IsA("Tool") and string.find(Tool.Name:lower(), Keyword, 1, true) then
                return Tool
            end
        end
    end
    return nil
end

local function GetWeapon()
    local Char = LocalPlayer.Character
    if not Char then
        return nil
    end
    local Tool = Char:FindFirstChildOfClass("Tool")
    if Tool then
        return Tool
    end
    if CONFIG.Rage.AutoEquip then
        local Candidate = FindBackpackWeapon()
        if Candidate then
            pcall(function() Candidate.Parent = Char end)
            return Char:FindFirstChildOfClass("Tool")
        end
    end
    return nil
end

local function FireOnce(Weapon)
    if CONFIG.Rage.FireMode == "tool" then
        if Weapon then
            pcall(function() Weapon:Activate() end)
            return true
        end
        return false
    end
    pcall(function()
        VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
        VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    end)
    return true
end

-- 直接发射击事件：FireWeapon(id) + GunHit(id, 命中表)，不点鼠标、不转镜头
local function FireEventShot(Plan)
    local Tool = GetWeapon()
    if not Tool then
        return false, "no_weapon"
    end
    local FireWeapon = Tool:FindFirstChild("FireWeapon")
    local GunHit = Tool:FindFirstChild("GunHit")
    if not FireWeapon or not GunHit then
        return false, "no_remote"
    end
    local Id
    pcall(function() Id = WorkspaceService:GetServerTimeNow() end)
    if type(Id) ~= "number" then
        Id = tick()
    end
    local Cam = WorkspaceService.CurrentCamera
    local Origin = (Cam and Cam.CFrame.Position) or Plan.Pos
    local Hit = {
        Normal = (Origin - Plan.Pos).Unit,
        Position = Plan.Pos,
        Instance = Plan.Part,
        Material = Plan.Part.Material,
        Distance = (Plan.Pos - Origin).Magnitude,
    }
    InDirectFire = true
    local Ok = pcall(function()
        FireWeapon:FireServer(Id)
        GunHit:FireServer(Id, { Hit })
    end)
    InDirectFire = false
    AddTracer(Origin, Plan.Pos)
    if not Ok then
        return false, "fire_error"
    end
    return true
end

-- 轻量判定：只测头部中心，1 条射线/人，用于决定"要不要扣扳机"
local function RageQuick()
    local Camera = WorkspaceService.CurrentCamera
    local MyChar = LocalPlayer.Character
    local Folder = WorkspaceService:FindFirstChild("Characters")
    if not Camera or not MyChar or not Folder then
        return false, "no_scene"
    end
    local MyRoot = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
    if not MyRoot then
        return false, "no_root"
    end

    local Mouse = UserInputService:GetMouseLocation()
    for _, Character in ipairs(Folder:GetChildren()) do
        if Character ~= MyChar and not IsWhitelisted(Character) and IsAlive(Character) then
            local Head = Character:FindFirstChild("Head")
            if Head then
                local Ok, Reason = false, "outside_fov"
                if CONFIG.Aim.Omni360 then
                    Ok = (Head.Position - MyRoot.Position).Magnitude <= CONFIG.Aim.MaxDist
                    if not Ok then
                        Reason = "out_of_range"
                    end
                else
                    Ok = ScreenDist(Camera, Head, Mouse) <= CONFIG.Aim.FOV
                end
                if Ok then
                    Ok = CONFIG.Aim.IgnoreWalls or IsVisiblePos(Head.Position, Character)
                    if not Ok then
                        Reason = "not_visible"
                    end
                end
                if Ok then
                    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
                    local Hp = Humanoid and Humanoid.Health or 100
                    local Dmg = DamageAt(CONFIG.Rage.HeadDamage, (Head.Position - MyRoot.Position).Magnitude)
                    if CONFIG.Rage.KillOnly and Dmg < Hp then
                        Ok, Reason = false, "not_kill"
                    elseif Dmg < CONFIG.Rage.MinDamage then
                        Ok, Reason = false, "low_damage"
                    end
                end
                if Ok then
                    AutoFire.LastTarget = Character.Name
                    return true, nil
                end
                AutoFire.LastErr = Reason
            end
        end
    end
    return false, AutoFire.LastErr or "no_target"
end

local function UpdateAutoFire()
    if not (CONFIG.Rage.Enabled and CONFIG.Rage.AutoFire) then
        return
    end
    -- 静默分支需要 Aim 开着；直接发事件模式不需要
    if not CONFIG.Aim.Enabled and CONFIG.Rage.FireMode ~= "event" then
        return
    end
    local Now = os.clock()
    if Now - AutoFire.LastFire < math.max(CONFIG.Rage.FireInterval, 0.03) then
        return
    end
    local Weapon = GetWeapon()
    if not Weapon then
        AutoFire.LastErr = "no_weapon"
        return
    end
    if CONFIG.Rage.BuiltinAuto then
        -- 游戏自带自动射击有时不触发（被 Blockcast/状态挡住）；兜底直接调它自己的 ShootRequest
        local Weapon = getgenv().__BZWeapon
        if Weapon and type(Weapon.ShootRequest) == "function" then
            local Plan = RageState.LastPlan
            if Plan and (os.clock() - RageState.LastAt) < 0.5 then
                local Now2 = os.clock()
                if Now2 - (AutoFire.LastFire or 0) >= math.max(CONFIG.Rage.FireInterval, 0.12) then
                    AutoFire.LastFire = Now2
                    AutoFire.Fires = (AutoFire.Fires or 0) + 1
                    pcall(function() Weapon:ShootRequest() end)
                end
            end
        end
        return
    end

    if CONFIG.Rage.FireMode == "event" then
        local Plan = RageSelect(nil, true)
        if not Plan then
            AutoFire.LastErr = RageState.LastReason or "no_plan"
            return
        end
        RageState.LastPlan = Plan
        RageState.LastAt = Now
        AutoFire.LastFire = Now
        AutoFire.Fires = AutoFire.Fires + 1
        local Fired, Why = FireEventShot(Plan)
        if not Fired then
            AutoFire.LastErr = Why
        end
        RageState.Events = (RageState.Events or 0) + 1
        return
    end

    local Ok, Reason = RageQuick()
    if not Ok then
        AutoFire.LastErr = Reason
        return
    end
    if CONFIG.Rage.AutoRange > 0 then
        local MyChar = LocalPlayer.Character
        local MyRoot = MyChar and (MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso"))
        local Folder = WorkspaceService:FindFirstChild("Characters")
        local T = Folder and Folder:FindFirstChild(AutoFire.LastTarget)
        if MyRoot and T then
            local Head = T:FindFirstChild("Head")
            if Head and (Head.Position - MyRoot.Position).Magnitude > CONFIG.Rage.AutoRange then
                AutoFire.LastErr = "auto_range"
                return
            end
        end
    end

    AutoFire.LastFire = Now
    AutoFire.Fires = AutoFire.Fires + 1
    if not FireOnce(Weapon) then
        AutoFire.LastErr = "fire_failed"
    end
end

-- ── 相机锁（可见转向，备用方案）──────────────────────
-- 有些游戏服务端会校验命中，静默改方向无效；这时把相机真正转过去再开枪。
local CamAim = { LastScan = 0 }

local function UpdateCameraAim()
    if not (CONFIG.Aim.Enabled and CONFIG.Rage.Enabled and CONFIG.Rage.CameraAim) then
        return
    end
    local Now = os.clock()
    if Now - CamAim.LastScan < 0.16 then
        return
    end
    CamAim.LastScan = Now
    local Plan = RageSelect(nil, false)
    if Plan then
        RageState.LastPlan = Plan
        RageState.LastAt = Now
    end
end

RunService:BindToRenderStep("BZSA_CamAimStep", Enum.RenderPriority.Camera.Value + 1, function()
    if not (CONFIG.Aim.Enabled and CONFIG.Rage.Enabled and CONFIG.Rage.CameraAim) then
        return
    end
    local Plan = RageState.LastPlan
    if not Plan or (os.clock() - RageState.LastAt) > 1.0 then
        return
    end
    local CameraNow = WorkspaceService.CurrentCamera
    if not CameraNow then
        return
    end
    local Goal = CFrame.lookAt(CameraNow.CFrame.Position, Plan.Pos)
    CameraNow.CFrame = CameraNow.CFrame:Lerp(Goal, math.clamp(CONFIG.Rage.CameraSmooth, 0.05, 1))
end)

-- ── 视觉 ─────────────────────────────────────────────
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1
FOVCircle.NumSides = 64
FOVCircle.Filled = false
FOVCircle.Transparency = 0.8
FOVCircle.Color = CONFIG.Colors.Accent
FOVCircle.Radius = CONFIG.Aim.FOV

local TargetDot = Drawing.new("Circle")
TargetDot.Thickness = 1
TargetDot.NumSides = 16
TargetDot.Filled = true
TargetDot.Radius = 4
TargetDot.Color = CONFIG.Colors.Accent
TargetDot.Visible = false

local AimLabel = Drawing.new("Text")
AimLabel.Size = 15
AimLabel.Center = true
AimLabel.Outline = true
AimLabel.Color = CONFIG.Colors.Accent
AimLabel.Visible = false

-- ── ESP：Highlight + 自绘（像素字体、字号随距离缩放） ──
-- 颜色：看得见 蓝(52,152,255)，被挡 红(255,45,72)
-- 自绘层：方框 + 名字 + 距离，Arcade 像素字体，字号按距离缩放
local ESP_COLORS = {
    visible = Color3.fromRGB(52, 152, 255),
    blocked = Color3.fromRGB(255, 45, 72),
    hud = Color3.fromRGB(120, 255, 120),
}

local ESP_CACHE = {}   -- [Character] = Highlight
local ESP_ITEMS = {}   -- [Character] = { box, name, dist }
local ESP_LOS = {}     -- [Character] = { t = 时间, v = 是否可见 }
local ESP_GUI = nil
local ESP_HUD = nil
local ESP_COUNT = { visible = 0, blocked = 0 }

local EspRay = RaycastParams.new()
EspRay.FilterType = Enum.RaycastFilterType.Exclude
EspRay.IgnoreWater = true

-- 镜头到头部有没有遮挡，结果缓存 0.15 秒
local function EspVisible(Character, Part)
    local Now = os.clock()
    local Cached = ESP_LOS[Character]
    if Cached and (Now - Cached.t) < 0.15 then
        return Cached.v
    end

    local Camera = WorkspaceService.CurrentCamera
    local Visible = false
    if Camera and Part and Part.Parent then
        local Ignore = { Camera }
        if LocalPlayer.Character then
            Ignore[#Ignore + 1] = LocalPlayer.Character
        end
        EspRay.FilterDescendantsInstances = Ignore
        local Ok, Result = pcall(function()
            return WorkspaceService:Raycast(Camera.CFrame.Position, Part.Position - Camera.CFrame.Position, EspRay)
        end)
        if Ok then
            Visible = (Result == nil) or Result.Instance:IsDescendantOf(Character)
        end
    end

    ESP_LOS[Character] = { t = Now, v = Visible }
    return Visible
end

-- ESP 自己的存活判定：只看血量和 Dead，不受自瞄的护盾/逃脱过滤影响
local function EspEligible(Character)
    if not Character or not Character:IsDescendantOf(WorkspaceService) then
        return false
    end
    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
    if not Humanoid or Humanoid.Health <= 0 then
        return false
    end
    if Character:GetAttribute("Dead") or Humanoid:GetAttribute("Dead") then
        return false
    end
    return true
end

local function DestroyHighlight(Character)
    local Highlight = ESP_CACHE[Character]
    if Highlight then
        pcall(function() Highlight:Destroy() end)
        ESP_CACHE[Character] = nil
    end
end

local function DestroyItem(Character)
    local Item = ESP_ITEMS[Character]
    if Item then
        pcall(function() Item.box:Destroy() end)
        pcall(function() Item.name:Destroy() end)
        pcall(function() Item.dist:Destroy() end)
        ESP_ITEMS[Character] = nil
    end
end

local function DestroyEsp(Character)
    DestroyHighlight(Character)
    DestroyItem(Character)
    ESP_LOS[Character] = nil
end

-- ── 自绘层：屏幕空间，Arcade 像素字体 ──
local function EnsureGui()
    if ESP_GUI and ESP_GUI.Parent then
        return ESP_GUI
    end

    local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not PlayerGui then
        return nil
    end

    ESP_GUI = Instance.new("ScreenGui")
    ESP_GUI.Name = "BZSA_ESP"
    ESP_GUI.ResetOnSpawn = false
    ESP_GUI.IgnoreGuiInset = true
    ESP_GUI.DisplayOrder = 5
    ESP_GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    ESP_GUI.Parent = PlayerGui

    ESP_HUD = Instance.new("TextLabel")
    ESP_HUD.Name = "Hud"
    ESP_HUD.AnchorPoint = Vector2.new(0.5, 0)
    ESP_HUD.Position = UDim2.new(0.5, 0, 0, 6)
    ESP_HUD.Size = UDim2.fromOffset(360, 24)
    ESP_HUD.BackgroundTransparency = 1
    ESP_HUD.Font = Enum.Font.Arcade
    ESP_HUD.TextSize = 18
    ESP_HUD.TextColor3 = ESP_COLORS.hud
    ESP_HUD.TextStrokeTransparency = 0.35
    ESP_HUD.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    ESP_HUD.Text = ""
    ESP_HUD.Visible = false
    ESP_HUD.Parent = ESP_GUI

    return ESP_GUI
end

local function EnsureItem(Character)
    local Item = ESP_ITEMS[Character]
    if Item and Item.box.Parent then
        return Item
    end
    DestroyItem(Character)

    local Gui = EnsureGui()
    if not Gui then
        return nil
    end

    local Box = Instance.new("Frame")
    Box.Name = "Box"
    Box.BackgroundTransparency = 1
    Box.BorderSizePixel = 0
    Box.ZIndex = 2

    local Stroke = Instance.new("UIStroke")
    Stroke.Thickness = 1
    Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    Stroke.Parent = Box

    local Name = Instance.new("TextLabel")
    Name.Name = "Name"
    Name.BackgroundTransparency = 1
    Name.Font = Enum.Font.Arcade
    Name.TextStrokeTransparency = 0.25
    Name.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    Name.TextXAlignment = Enum.TextXAlignment.Center
    Name.ZIndex = 2

    local Dist = Instance.new("TextLabel")
    Dist.Name = "Dist"
    Dist.BackgroundTransparency = 1
    Dist.Font = Enum.Font.Arcade
    Dist.TextStrokeTransparency = 0.25
    Dist.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    Dist.TextXAlignment = Enum.TextXAlignment.Center
    Dist.ZIndex = 2

    Box.Parent = Gui
    Name.Parent = Gui
    Dist.Parent = Gui

    Item = { box = Box, stroke = Stroke, name = Name, dist = Dist }
    ESP_ITEMS[Character] = Item
    return Item
end

-- 世界包围盒投影到屏幕，返回左上/右下
local function ProjectBox(Character, Camera)
    local Ok, CFrame, Size = pcall(function()
        return Character:GetBoundingBox()
    end)
    if not Ok or not CFrame then
        return nil
    end

    local MinX, MinY, MaxX, MaxY = math.huge, math.huge, -math.huge, -math.huge
    local Any = false
    for I = 0, 7 do
        local SX = (I % 2 == 0) and -0.5 or 0.5
        local SY = (math.floor(I / 2) % 2 == 0) and -0.5 or 0.5
        local SZ = (math.floor(I / 4) % 2 == 0) and -0.5 or 0.5
        local Pos = CFrame * Vector3.new(SX * Size.X, SY * Size.Y, SZ * Size.Z)
        local SP, On = Camera:WorldToViewportPoint(Pos)
        if On and SP.Z > 0 then
            Any = true
            MinX = math.min(MinX, SP.X)
            MinY = math.min(MinY, SP.Y)
            MaxX = math.max(MaxX, SP.X)
            MaxY = math.max(MaxY, SP.Y)
        end
    end

    if not Any then
        return nil
    end
    return MinX, MinY, MaxX, MaxY
end

-- 距离 → 字号：近处大、远处小
local function FontForDistance(Distance)
    local Scale = math.clamp(90 / math.max(Distance, 1), 0.45, 1.7)
    return math.floor(math.clamp(13 * Scale, 8, 24))
end

local function UpdateCustomItem(Character, Head, Camera, Color, MyRoot)
    local Item = EnsureItem(Character)
    if not Item then
        return
    end

    local X1, Y1, X2, Y2 = ProjectBox(Character, Camera)
    if not X1 then
        Item.box.Visible = false
        Item.name.Visible = false
        Item.dist.Visible = false
        return
    end

    local Distance = MyRoot and (Head.Position - MyRoot.Position).Magnitude or 0
    local FontSize = FontForDistance(Distance)

    local W = math.max(X2 - X1, 6)
    local H = math.max(Y2 - Y1, 6)

    Item.box.Visible = true
    Item.box.Position = UDim2.fromOffset(math.floor(X1), math.floor(Y1))
    Item.box.Size = UDim2.fromOffset(math.floor(W), math.floor(H))
    Item.stroke.Color = Color

    Item.name.Visible = true
    Item.name.Text = GetDisplayName(Character)
    Item.name.TextSize = FontSize
    Item.name.TextColor3 = Color
    Item.name.Position = UDim2.fromOffset(math.floor(X1 - 30), math.floor(Y1) - FontSize - 4)
    Item.name.Size = UDim2.fromOffset(math.floor(W + 60), FontSize + 2)

    Item.dist.Visible = true
    Item.dist.Text = tostring(math.floor(Distance)) .. "m"
    Item.dist.TextSize = math.max(FontSize - 2, 7)
    Item.dist.TextColor3 = Color
    Item.dist.Position = UDim2.fromOffset(math.floor(X1 - 30), math.floor(Y2) + 2)
    Item.dist.Size = UDim2.fromOffset(math.floor(W + 60), FontSize + 2)
end

local function UpdateESP()
    local Camera = WorkspaceService.CurrentCamera
    local MyChar = LocalPlayer.Character
    local Folder = WorkspaceService:FindFirstChild("Characters")
    if not Camera or not MyChar or not Folder then
        return
    end

    local MyRoot = MyChar:FindFirstChild("HumanoidRootPart")
        or MyChar:FindFirstChild("Torso")
        or MyChar:FindFirstChild("UpperTorso")

    local Seen = {}
    local VisibleCount, BlockedCount = 0, 0
    local Wanted = CONFIG.ESP.Enabled

    if Wanted then
        for _, Character in ipairs(Folder:GetChildren()) do
            -- 角色表里有一份玩家自己的克隆，按名字也排掉
            if Character ~= MyChar and Character.Name ~= LocalPlayer.Name and EspEligible(Character) then
                local Head = GetHead(Character)
                if Head then
                    Seen[Character] = true
                    local Visible = (not CONFIG.ESP.Los) or EspVisible(Character, Head)
                    if Visible then
                        VisibleCount = VisibleCount + 1
                    else
                        BlockedCount = BlockedCount + 1
                    end
                    local Color = Visible and ESP_COLORS.visible or ESP_COLORS.blocked

                    if CONFIG.ESP.Highlight then
                        local Highlight = ESP_CACHE[Character]
                        if not Highlight or Highlight.Parent ~= Character then
                            DestroyHighlight(Character)
                            Highlight = Instance.new("Highlight")
                            Highlight.Name = "BZSA_HL"
                            Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                            Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                            Highlight.OutlineTransparency = 0.15
                            Highlight.Parent = Character
                            ESP_CACHE[Character] = Highlight
                        end
                        Highlight.FillColor = Color
                        Highlight.FillTransparency = 0.62
                    elseif ESP_CACHE[Character] then
                        DestroyHighlight(Character)
                    end

                    if CONFIG.ESP.Custom then
                        UpdateCustomItem(Character, Head, Camera, Color, MyRoot)
                    elseif ESP_ITEMS[Character] then
                        DestroyItem(Character)
                    end
                end
            end
        end
    end

    for Character in pairs(ESP_CACHE) do
        if not Seen[Character] or not Character.Parent then
            DestroyHighlight(Character)
            ESP_LOS[Character] = nil
        end
    end
    for Character in pairs(ESP_ITEMS) do
        if not Seen[Character] then
            DestroyItem(Character)
        end
    end

    ESP_COUNT.visible = VisibleCount
    ESP_COUNT.blocked = BlockedCount

    -- 顶部计数 / 自绘层：需要 GUI 时才建
    local NeedGui = CONFIG.ESP.Enabled and (CONFIG.ESP.Custom or CONFIG.ESP.Hud)
    if NeedGui then
        local Gui = EnsureGui()
        if Gui and ESP_HUD then
            Gui.Enabled = true
            ESP_HUD.Visible = CONFIG.ESP.Hud
            if CONFIG.ESP.Hud then
                ESP_HUD.Text = string.format("可见 %d · 不可见 %d", VisibleCount, BlockedCount)
            end
        end
    elseif ESP_GUI then
        ESP_GUI.Enabled = false
        if ESP_HUD then
            ESP_HUD.Visible = false
        end
        for Character in pairs(ESP_ITEMS) do
            DestroyItem(Character)
        end
    end
end

-- ── 射击射线重定向 ───────────────────────────────────
local OldNamecall
OldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(Self, ...)
    local Method = getnamecallmethod()

    -- 记下开火时刻与起点：只有开火后 60ms 内的射线才改，避免污染视线/碰撞检测
    if Method == "FireServer" and typeof(Self) == "Instance" and Self:IsA("RemoteEvent") and Self.Name == "FireWeapon" then
        LastShotAt = os.clock()
        local Cam = WorkspaceService.CurrentCamera
        LastShotOrigin = Cam and Cam.CFrame.Position or nil
    end

    -- 换掉上报的命中表：客户端只报"打到谁"，这里改成 Ragebot 选的那个点
    if CONFIG.Aim.Enabled and CONFIG.Rage.Enabled and not InDirectFire
        and Method == "FireServer" and typeof(Self) == "Instance"
        and Self:IsA("RemoteEvent") and Self.Name == "GunHit" then
        local Args = table.pack(...)
        local Origin = LastShotOrigin
            or (WorkspaceService.CurrentCamera and WorkspaceService.CurrentCamera.CFrame.Position)
            or Vector3.new(0, 0, 0)
        local Plan = RageState.LastPlan
        if not Plan or (os.clock() - RageState.LastAt) > 0.25 then
            -- 游戏可能在射线之前就上报命中，这里现算一份计划
            InSilentAim = true
            Plan = RageSelect(Origin, true)
            InSilentAim = false
            if Plan then
                RageState.LastPlan = Plan
                RageState.LastAt = os.clock()
            end
        end
        if Plan and Plan.Part then
            Args[2] = { {
                Normal = (Origin - Plan.Pos).Unit,
                Position = Plan.Pos,
                Instance = Plan.Part,
                Material = Plan.Part.Material,
                Distance = (Plan.Pos - Origin).Magnitude,
            } }
            RageState.Rewrites = (RageState.Rewrites or 0) + 1
            RageState.LastRewriteTo = Plan.Part:GetFullName()
            AddTracer(Origin, Plan.Pos)
            setnamecallmethod(Method)
            return OldNamecall(Self, table.unpack(Args, 1, Args.n))
        end
    end

    -- 旧版 Ray API：这一作的子弹命中用 FindPartOnRayWithIgnoreList 算（返回 part/pos/normal/material）
    if CONFIG.Aim.Enabled and not InSilentAim and (os.clock() - LastShotAt) < 0.06
        and (Method == "FindPartOnRayWithIgnoreList" or Method == "FindPartOnRay")
        and Self == WorkspaceService then
        local Args = table.pack(...)
        local RayObj = Args[1]
        if typeof(RayObj) == "Ray" and RayObj.Direction.Magnitude > 10 then
            local Origin = RayObj.Origin
            local Len = RayObj.Direction.Magnitude
            local MyChar = LocalPlayer.Character
            local Root = MyChar and (MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso"))
            if Root and (Origin - Root.Position).Magnitude < 15 then
                InSilentAim = true
                local Target, TargetPos, Plan = SelectAim(Origin, true)
                InSilentAim = false
                if Target and TargetPos then
                    Args[1] = Ray.new(Origin, (TargetPos - Origin).Unit * Len)
                    local DBG = getgenv().__BZSA
                    if DBG then
                        DBG.Hits = (DBG.Hits or 0) + 1
                        DBG.LastTarget = Target.Parent and Target.Parent.Name or "?"
                        DBG.LastPart = Plan and Plan.Name or "Head"
                        DBG.LastDamage = Plan and Plan.Damage or nil
                        DBG.LastKill = Plan and Plan.CanKill or nil
                    end
                    setnamecallmethod(Method)
                    return OldNamecall(Self, table.unpack(Args, 1, Args.n))
                end
            end
        end
    end

    if CONFIG.Aim.Enabled and not InSilentAim and (os.clock() - LastShotAt) < 0.06
        and Method == "Raycast" and Self == WorkspaceService then
        local Origin, Direction, Params = ...
        if typeof(Origin) == "Vector3" and typeof(Direction) == "Vector3" and Direction.Magnitude > 10 then
            local MyChar = LocalPlayer.Character
            if MyChar then
                local Root = MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso")
                if Root and (Origin - Root.Position).Magnitude < 15 then
                    InSilentAim = true
                    local Target, TargetPos, Plan = SelectAim(Origin, true)
                    InSilentAim = false
                    if Target and TargetPos then
                        local NewDirection = (TargetPos - Origin).Unit * Direction.Magnitude
                        local DBG = getgenv().__BZSA
                        if DBG then
                            DBG.Hits = (DBG.Hits or 0) + 1
                            DBG.LastTarget = Target.Parent and Target.Parent.Name or "?"
                            DBG.LastPart = Plan and Plan.Name or "Head"
                            DBG.LastDamage = Plan and Plan.Damage or nil
                            DBG.LastKill = Plan and Plan.CanKill or nil
                            DBG.LastHitchance = Plan and Plan.Hitchance or nil
                        end
                        setnamecallmethod(Method)
                        return OldNamecall(Self, Origin, NewDirection, Params)
                    end
                end
            end
        end
    end

    setnamecallmethod(Method)
    return OldNamecall(Self, ...)
end))

-- ── 快速倒油 ─────────────────────────────────────────
local Pour = {
    OrigSpeed = nil,
    LastSend = 0,
    Active = false,
}

local function FindGasTool()
    local Char = LocalPlayer.Character
    local Tool = Char and Char:FindFirstChild("Gasoline")
    if Tool then
        return Tool
    end
    local Backpack = LocalPlayer:FindFirstChild("Backpack")
    return Backpack and Backpack:FindFirstChild("Gasoline")
end

local function StopPour()
    local Tool = FindGasTool()
    if Tool then
        local Remote = Tool:FindFirstChild("GasPourState")
        if Remote then
            pcall(function() Remote:FireServer(false) end)
        end
    end
    Pour.Active = false
    local Char = LocalPlayer.Character
    local Humanoid = Char and Char:FindFirstChildOfClass("Humanoid")
    if Humanoid and Pour.OrigSpeed then
        Humanoid.WalkSpeed = Pour.OrigSpeed
        Pour.OrigSpeed = nil
    end
end

local function UpdatePour()
    local D = getgenv().__BZDBG
    if D then D.ticks = D.ticks + 1 end
    if not CONFIG.Pour.Enabled then
        if Pour.Active then StopPour() end
        return
    end

    local Char = LocalPlayer.Character
    if not Char then
        return
    end
    local Tool = Char:FindFirstChild("Gasoline")
    if not Tool then
        -- 没拿在手上：不自动触发，等装备
        if Pour.Active then StopPour() end
        return
    end

    local Remote = Tool:FindFirstChild("GasPourState")
    if not Remote then
        return
    end

    local Humanoid = Char:FindFirstChildOfClass("Humanoid")
    if Humanoid then
        if not Pour.OrigSpeed then
            Pour.OrigSpeed = Humanoid.WalkSpeed
        end
        if CONFIG.Pour.Speed > 0 and Humanoid.WalkSpeed ~= CONFIG.Pour.Speed then
            Humanoid.WalkSpeed = CONFIG.Pour.Speed
        end
    end

    -- 服务端倒油速率约 1 摊/秒，这里保持"持续倾倒"状态
    if os.clock() - Pour.LastSend >= 0.25 then
        Pour.LastSend = os.clock()
        local okSend = pcall(function() Remote:FireServer(true) end)
        if D then
            D.sends = D.sends + (okSend and 1 or 0)
            D.equipped = true
            D.speed = Humanoid and Humanoid.WalkSpeed or -1
        end
        Pour.Active = true
    end
end

-- ── UI（WindUI）──────────────────────────────────────
pcall(function()
    local hui = gethui and gethui() or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "BZSA_UI" or g.Name == "WindUI" or string.find(g.Name, "^WindUI/") then
            g:Destroy()
        end
    end
end)
getgenv().BZ_Window = nil

local WindUI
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
    else
        warn("[BZSA] WindUI 加载失败: " .. tostring(lib))
    end
end

local Elements = {}
local Window = nil

if WindUI then
    getgenv().__BZSTEP = "ui-create"
    Window = WindUI:CreateWindow({
        Title = "血液区域 · BZSA",
        Icon = "crosshair",
        Folder = "BZSA",
        Size = UDim2.fromOffset(500, 390),
        Theme = "Dark",
        Transparent = true,
        SideBarWidth = 116,
        HideSearchBar = true,
        OpenButton = {
            Title = "BZSA",
            Enabled = true,
            Draggable = true,
            Scale = 0.6,
            CornerRadius = UDim.new(1, 0),
        },
    })
    getgenv().BZ_Window = Window
    Window:Tag({ Title = "v29", Icon = "github", Color = Color3.fromHex("#1c1c1c"), Border = true })

    getgenv().__BZSTEP = "ui-aim"
    local AimTab = Window:Tab({ Title = "瞄准", Icon = "crosshair", IconColor = CONFIG.Colors.Accent, Border = true })
    AimTab:Section({ Title = "静默自瞄" })

    Elements.Aim = AimTab:Toggle({
        Title = "静默自瞄",
        Desc = "快捷键 P",
        Value = CONFIG.Aim.Enabled,
        Icon = "solar:check-square-bold",
        IconColor = CONFIG.Colors.Accent,
        Flag = "AimEnabled",
        Callback = function(v) CONFIG.Aim.Enabled = v end,
    })
    AimTab:Space()

    Elements.FOV = AimTab:Slider({
        Title = "FOV 半径",
        Desc = "以光标为圆心的像素半径",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 50, Max = 600, Default = CONFIG.Aim.FOV },
        Flag = "FOV",
        Callback = function(v) CONFIG.Aim.FOV = v end,
    })
    AimTab:Space()

    Elements.Shield = AimTab:Toggle({
        Title = "护盾过滤",
        Desc = "跳过 Immune 敌人，快捷键 O",
        Value = CONFIG.Aim.FilterShield,
        Flag = "ShieldFilter",
        Callback = function(v) CONFIG.Aim.FilterShield = v end,
    })
    AimTab:Space()

    Elements.Escaped = AimTab:Toggle({
        Title = "过滤已逃离",
        Value = CONFIG.Aim.FilterEscaped,
        Flag = "EscapedFilter",
        Callback = function(v) CONFIG.Aim.FilterEscaped = v end,
    })
    AimTab:Space()

    Elements.Downed = AimTab:Toggle({
        Title = "过滤倒地",
        Value = CONFIG.Aim.FilterDowned,
        Flag = "DownedFilter",
        Callback = function(v) CONFIG.Aim.FilterDowned = v end,
    })
    AimTab:Space()

    local function OnlineNames()
        local Names = {}
        for _, Player in ipairs(Players:GetPlayers()) do
            if Player ~= LocalPlayer then
                Names[#Names + 1] = Player.Name
            end
        end
        table.sort(Names)
        return Names
    end

    Elements.Whitelist = AimTab:Dropdown({
        Title = "白名单",
        Desc = "勾上就不锁",
        Values = OnlineNames(),
        Multi = true,
        AllowNone = true,
        Flag = "AimWhitelist",
        Callback = function(Selected)
            CONFIG.Aim.Whitelist = type(Selected) == "table" and Selected or {}
        end,
    })
    AimTab:Space()

    local function RefreshWhitelist()
        if not Elements.Whitelist then
            return
        end
        pcall(function()
            Elements.Whitelist:Refresh(OnlineNames())
        end)
    end
    Players.PlayerAdded:Connect(RefreshWhitelist)
    Players.PlayerRemoving:Connect(function()
        task.defer(RefreshWhitelist)
    end)

    Elements.Walls = AimTab:Toggle({
        Title = "穿墙锁敌",
        Desc = "连掩体后的敌人也锁",
        Value = CONFIG.Aim.IgnoreWalls,
        Flag = "IgnoreWalls",
        Callback = function(v) CONFIG.Aim.IgnoreWalls = v end,
    })
    AimTab:Space()

    Elements.Omni = AimTab:Toggle({
        Title = "360° 全向索敌",
        Desc = "忽略 FOV，按世界距离选最近",
        Value = CONFIG.Aim.Omni360,
        Flag = "Omni360",
        Callback = function(v) CONFIG.Aim.Omni360 = v end,
    })
    AimTab:Space()

    Elements.Circle = AimTab:Toggle({
        Title = "显示准星圈",
        Value = CONFIG.Aim.ShowCircle,
        Flag = "ShowCircle",
        Callback = function(v) CONFIG.Aim.ShowCircle = v end,
    })
    AimTab:Space()

    Elements.Label = AimTab:Toggle({
        Title = "显示锁定标签",
        Value = CONFIG.Aim.ShowLabel,
        Flag = "ShowLabel",
        Callback = function(v) CONFIG.Aim.ShowLabel = v end,
    })
    AimTab:Space()

    local RageTab = Window:Tab({ Title = "Ragebot", Icon = "bolt", IconColor = Color3.fromRGB(255, 92, 92), Border = true })
    RageTab:Section({ Title = "参数" })
    Elements.Rage = RageTab:Toggle({
        Title = "启用 Ragebot",
        Desc = "头/躯干/根部多点采样，按能杀>伤害>命中率选点",
        Value = CONFIG.Rage.Enabled,
        Flag = "RageEnabled",
        Callback = function(v) CONFIG.Rage.Enabled = v end,
    })
    RageTab:Space()

    Elements.RageKill = RageTab:Toggle({
        Title = "只打可击杀点",
        Desc = "估算伤害打不死就换点/换人",
        Value = CONFIG.Rage.KillOnly,
        Flag = "RageKillOnly",
        Callback = function(v) CONFIG.Rage.KillOnly = v end,
    })
    RageTab:Space()

    Elements.RagePoints = RageTab:Slider({
        Title = "采样点数",
        Desc = "1=部位中心，3/5=加边缘点",
        Step = 2,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 1, Max = 7, Default = CONFIG.Rage.Points },
        Flag = "RagePoints",
        Callback = function(v) CONFIG.Rage.Points = v end,
    })
    RageTab:Space()

    Elements.RageHead = RageTab:Slider({
        Title = "头部伤害",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 10, Max = 200, Default = CONFIG.Rage.HeadDamage },
        Flag = "RageHeadDamage",
        Callback = function(v) CONFIG.Rage.HeadDamage = v end,
    })
    RageTab:Space()

    Elements.RageBody = RageTab:Slider({
        Title = "躯干伤害",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 5, Max = 120, Default = CONFIG.Rage.BodyDamage },
        Flag = "RageBodyDamage",
        Callback = function(v) CONFIG.Rage.BodyDamage = v end,
    })
    RageTab:Space()

    Elements.RageChance = RageTab:Slider({
        Title = "最低命中率 %",
        Desc = "0=不算（省射线）",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 0, Max = 100, Default = math.floor(CONFIG.Rage.MinHitchance * 100) },
        Flag = "RageHitchance",
        Callback = function(v) CONFIG.Rage.MinHitchance = v / 100 end,
    })
    RageTab:Space()

    Elements.RageFalloff = RageTab:Slider({
        Title = "距离衰减 %/100",
        Desc = "每 100 studs 掉多少伤害；本作默认 0",
        Step = 1,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 0, Max = 30, Default = math.floor(CONFIG.Rage.FalloffPer100 * 100) },
        Flag = "RageFalloff",
        Callback = function(v) CONFIG.Rage.FalloffPer100 = v / 100 end,
    })
    RageTab:Space()

    Elements.RageCone = RageTab:Slider({
        Title = "散布锥（度）",
        Step = 1,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 0, Max = 12, Default = math.floor(CONFIG.Rage.ConeDeg) },
        Flag = "RageCone",
        Callback = function(v) CONFIG.Rage.ConeDeg = v end,
    })
    RageTab:Space()

    Elements.RageBuiltin = RageTab:Toggle({
        Title = "游戏内自动射击（推荐）",
        Desc = "开游戏自带 MobileAutoshoot + 接管 GetHit：圈里有人就自己开枪，零输入",
        Value = CONFIG.Rage.BuiltinAuto,
        Flag = "RageBuiltinAuto",
        Callback = function(v) CONFIG.Rage.BuiltinAuto = v end,
    })
    RageTab:Space()

    Elements.RageAuto = RageTab:Toggle({
        Title = "自动开火",
        Desc = "圈里有可打目标就自己开枪，不用按键",
        Value = CONFIG.Rage.AutoFire,
        Flag = "RageAutoFire",
        Callback = function(v) CONFIG.Rage.AutoFire = v end,
    })
    RageTab:Space()

    Elements.RageInterval = RageTab:Slider({
        Title = "开火间隔 ms",
        Step = 10,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 50, Max = 500, Default = math.floor(CONFIG.Rage.FireInterval * 1000) },
        Flag = "RageFireInterval",
        Callback = function(v) CONFIG.Rage.FireInterval = v / 1000 end,
    })
    RageTab:Space()

    Elements.RageAutoRange = RageTab:Slider({
        Title = "自动开火距离",
        Desc = "0=不限",
        Step = 10,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 0, Max = 600, Default = CONFIG.Rage.AutoRange },
        Flag = "RageAutoRange",
        Callback = function(v) CONFIG.Rage.AutoRange = v end,
    })
    RageTab:Space()

    Elements.RageEquip = RageTab:Toggle({
        Title = "自动拿枪",
        Desc = "手上空着就从背包拿一把枪（优先手枪/步枪）",
        Value = CONFIG.Rage.AutoEquip,
        Flag = "RageAutoEquip",
        Callback = function(v) CONFIG.Rage.AutoEquip = v end,
    })
    RageTab:Space()

    Elements.RageCam = RageTab:Toggle({
        Title = "相机锁（可见转向）",
        Desc = "静默无效时用；会真的转向目标，别人看得见",
        Value = CONFIG.Rage.CameraAim,
        Flag = "RageCameraAim",
        Callback = function(v) CONFIG.Rage.CameraAim = v end,
    })
    RageTab:Space()

    Elements.RageCamSmooth = RageTab:Slider({
        Title = "相机平滑 %",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 5, Max = 100, Default = math.floor(CONFIG.Rage.CameraSmooth * 100) },
        Flag = "RageCameraSmooth",
        Callback = function(v) CONFIG.Rage.CameraSmooth = v / 100 end,
    })
    RageTab:Space()

    Elements.RageEvent = RageTab:Toggle({
        Title = "直接发射击事件",
        Desc = "调 FireWeapon/GunHit，不点鼠标、不按键盘、不转镜头",
        Value = CONFIG.Rage.FireMode == "event",
        Flag = "RageEventFire",
        Callback = function(v) CONFIG.Rage.FireMode = v and "event" or "input" end,
    })
    RageTab:Space()

    Elements.RageFireMode = RageTab:Toggle({
        Title = "用 Tool:Activate 开火",
        Desc = "模拟点击无效时打开这个",
        Value = CONFIG.Rage.FireMode == "tool",
        Flag = "RageFireMode",
        Callback = function(v) CONFIG.Rage.FireMode = v and "tool" or "input" end,
    })
    RageTab:Space()

    Elements.RageCursor = RageTab:Toggle({
        Title = "接管光标命中（真静默）",
        Desc = "改 Cursor:GetHit，让游戏自己把子弹算到目标；不需要转镜头",
        Value = CONFIG.Rage.CursorAim,
        Flag = "RageCursorAim",
        Callback = function(v) CONFIG.Rage.CursorAim = v end,
    })
    RageTab:Space()

    Elements.RageTracer = RageTab:Toggle({
        Title = "弹道轨迹",
        Desc = "每次开火画一条 0.35s 的射线",
        Value = CONFIG.Rage.Tracer,
        Flag = "RageTracer",
        Callback = function(v) CONFIG.Rage.Tracer = v end,
    })
    RageTab:Space()

    Elements.RageTracerThick = RageTab:Slider({
        Title = "轨迹粗细",
        Step = 1,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 1, Max = 5, Default = CONFIG.Rage.TracerThickness },
        Flag = "RageTracerThickness",
        Callback = function(v) CONFIG.Rage.TracerThickness = v end,
    })

    getgenv().__BZSTEP = "ui-ammo"
    -- ── 武器页 ──
    local WeaponTab = Window:Tab({ Title = "武器", Icon = "package", IconColor = Color3.fromRGB(255, 205, 70), Border = true })
    WeaponTab:Section({ Title = "弹匣" })

    Elements.InfiniteAmmo = WeaponTab:Toggle({
        Title = "无限弹药",
        Desc = "客户端把弹匣钉在满弹",
        Flag = "AmmoInfinite",
        Value = CONFIG.Ammo.Infinite,
        Callback = function(v) CONFIG.Ammo.Infinite = v end,
    })
    WeaponTab:Space()

    Elements.FastReload = WeaponTab:Toggle({
        Title = "秒换弹",
        Desc = "换弹时间压到 0.05 秒",
        Flag = "AmmoFastReload",
        Value = CONFIG.Ammo.FastReload,
        Callback = function(v) CONFIG.Ammo.FastReload = v end,
    })
    WeaponTab:Space()

    WeaponTab:Section({ Title = "射击" })

    Elements.FullAuto = WeaponTab:Toggle({
        Title = "全自动",
        Desc = "所有枪按 Auto 处理，按住就连发",
        Flag = "WeaponFullAuto",
        Value = CONFIG.Weapon.FullAuto,
        Callback = function(v) CONFIG.Weapon.FullAuto = v end,
    })
    WeaponTab:Space()

    Elements.NoSpread = WeaponTab:Toggle({
        Title = "无散射",
        Desc = "Spread 清零",
        Flag = "WeaponNoSpread",
        Value = CONFIG.Weapon.NoSpread,
        Callback = function(v) CONFIG.Weapon.NoSpread = v end,
    })
    WeaponTab:Space()

    Elements.FastFire = WeaponTab:Toggle({
        Title = "改射速",
        Desc = "把 ShootTime 压到下面这个值",
        Flag = "WeaponFastFire",
        Value = CONFIG.Weapon.FastFire,
        Callback = function(v) CONFIG.Weapon.FastFire = v end,
    })
    WeaponTab:Space()

    Elements.FireRate = WeaponTab:Slider({
        Title = "射击间隔",
        Step = 1,
        IsTextbox = true,
        Value = { Min = 1, Max = 20, Default = math.floor(CONFIG.Weapon.FireRate * 1000) },
        Callback = function(v) CONFIG.Weapon.FireRate = v / 1000 end,
    })
    WeaponTab:Space()

    getgenv().__BZSTEP = "ui-derp"
    -- ── 角色页 ──
    local DerpTab = Window:Tab({ Title = "角色", Icon = "user", IconColor = Color3.fromRGB(180, 160, 255), Border = true })
    DerpTab:Section({ Title = "陀螺" })

    Elements.Derp = DerpTab:Toggle({
        Title = "大陀螺",
        Desc = "原地转 + 低头，走路不受影响",
        Flag = "DerpEnabled",
        Value = CONFIG.Derp.Enabled,
        Callback = function(v) CONFIG.Derp.Enabled = v end,
    })
    DerpTab:Space()

    Elements.DerpSpeed = DerpTab:Slider({
        Title = "转速",
        Step = 10,
        IsTextbox = true,
        Value = { Min = 90, Max = 1800, Default = CONFIG.Derp.Speed },
        Callback = function(v) CONFIG.Derp.Speed = v end,
    })
    DerpTab:Space()

    Elements.DerpHead = DerpTab:Toggle({
        Title = "低头",
        Desc = "单独开就是低头，不动身体（藏头）",
        Flag = "DerpHeadDown",
        Value = CONFIG.Derp.HeadDown,
        Callback = function(v) CONFIG.Derp.HeadDown = v end,
    })
    DerpTab:Space()

    Elements.DerpAngle = DerpTab:Slider({
        Title = "低头角度",
        Step = 1,
        IsTextbox = true,
        Value = { Min = 0, Max = 90, Default = CONFIG.Derp.HeadAngle },
        Callback = function(v) CONFIG.Derp.HeadAngle = v end,
    })
    DerpTab:Space()

    getgenv().__BZSTEP = "ui-pour"
    -- ── 倒油页 ──

    local PourTab = Window:Tab({ Title = "倒油", Icon = "fuel", IconColor = Color3.fromRGB(255, 160, 60), Border = true })
    PourTab:Section({ Title = "Gasoline" })

    Elements.Pour = PourTab:Toggle({
        Title = "快速倒油",
        Desc = "自动保持倒油 + 提速铺开（快捷键 R）",
        Value = CONFIG.Pour.Enabled,
        Flag = "FastPour",
        Callback = function(v)
            CONFIG.Pour.Enabled = v
            if not v then StopPour() end
        end,
    })
    PourTab:Space()

    PourTab:Slider({
        Title = "倒油移速",
        Desc = "倒油时走多快（16–80）",
        Step = 2,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 16, Max = 80, Default = CONFIG.Pour.Speed },
        Flag = "PourSpeed",
        Callback = function(v) CONFIG.Pour.Speed = v end,
    })
    PourTab:Space()

    PourTab:Paragraph({
        Title = "说明",
        Desc = "服务端大约 1 摊/秒，客户端加不了速。\n所以这里的「快速」= 不用按住 + 倒油时提速跑动，把油铺得更开。\n只在你装备着 Gasoline 时生效。",
        Image = "solar:fuel-bold",
        TextSize = 13,
    })

    getgenv().__BZSTEP = "ui-view"
    -- ── 视野页 ──
    local ViewTab = Window:Tab({ Title = "视野", Icon = "camera", IconColor = Color3.fromRGB(120, 200, 255), Border = true })
    ViewTab:Section({ Title = "相机" })

    ViewTab:Toggle({
        Title = "解锁视野 / 自由缩放",
        Desc = "解除相机缩放上限，FOV 可调",
        Value = CONFIG.View.Unlock,
        Flag = "UnlockView",
        Callback = function(v) CONFIG.View.Unlock = v end,
    })
    ViewTab:Space()

    ViewTab:Slider({
        Title = "视野 FOV",
        Desc = "60–140，越大越广",
        Step = 1,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 60, Max = 140, Default = CONFIG.View.FOV },
        Flag = "ViewFOV",
        Callback = function(v) CONFIG.View.FOV = v end,
    })
    ViewTab:Space()

    ViewTab:Slider({
        Title = "最大缩放距离",
        Desc = "能拉多远（10–300）",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 10, Max = 300, Default = CONFIG.View.MaxZoom },
        Flag = "ViewMaxZoom",
        Callback = function(v) CONFIG.View.MaxZoom = v end,
    })
    ViewTab:Space()

    ViewTab:Paragraph({
        Title = "说明",
        Desc = "开启后每帧强制写回相机参数，游戏自己改也会被覆盖。\n关了立即恢复游戏默认。",
        Image = "solar:camera-bold",
        TextSize = 13,
    })

    getgenv().__BZSTEP = "ui-esp"
    -- ── ESP 页 ──
    local EspTab = Window:Tab({ Title = "ESP", Icon = "square", IconColor = Color3.fromRGB(52, 152, 255), Border = true })
    EspTab:Section({ Title = "显示" })

    local EspDefs = {
        { "Enabled", "ESP" },
        { "Los", "可见性变色" },
        { "Highlight", "角色高亮" },
        { "Custom", "自绘框" },
        { "Hud", "顶部计数" },
    }
    for _, def in ipairs(EspDefs) do
        local key, title = def[1], def[2]
        EspTab:Toggle({
            Title = title,
            Value = CONFIG.ESP[key],
            Flag = "Esp" .. key,
            Callback = function(v) CONFIG.ESP[key] = v end,
        })
        EspTab:Space()
    end

    getgenv().__BZSTEP = "ui-help"
    local HelpTab = Window:Tab({ Title = "说明", Icon = "info", IconColor = Color3.fromRGB(255, 210, 80), Border = true })
    HelpTab:Paragraph({
        Title = "快捷键",
        Desc = "P 自瞄\nO 护盾过滤\n\n普通：光标圈内最近\n360°：忽略朝向，取世界最近",
        Image = "solar:keyboard-bold",
        TextSize = 15,
    })
    HelpTab:Space()
    HelpTab:Paragraph({
        Title = "注意",
        Desc = "重进地图要重跑脚本。\n贴脸锁不到就把 FOV 调大，或开穿墙。",
        Image = "solar:info-circle-bold",
        TextSize = 14,
    })
    HelpTab:Space()
    HelpTab:Button({
        Title = "关闭界面",
        Icon = "shredder",
        Justify = "Center",
        Color = CONFIG.Colors.Accent,
        Callback = function()
            Window:Destroy()
            getgenv().BZ_Window = nil
        end,
    })
end

local InputConn = UserInputService.InputBegan:Connect(function(Input, Processed)
    if Processed then return end
    if Input.KeyCode == Enum.KeyCode.P then
        CONFIG.Aim.Enabled = not CONFIG.Aim.Enabled
        if Elements.Aim then pcall(function() Elements.Aim:Set(CONFIG.Aim.Enabled) end) end
    elseif Input.KeyCode == Enum.KeyCode.O then
        CONFIG.Aim.FilterShield = not CONFIG.Aim.FilterShield
        if Elements.Shield then pcall(function() Elements.Shield:Set(CONFIG.Aim.FilterShield) end) end
    elseif Input.KeyCode == Enum.KeyCode.R then
        CONFIG.Pour.Enabled = not CONFIG.Pour.Enabled
        if not CONFIG.Pour.Enabled then StopPour() end
        if Elements.Pour then pcall(function() Elements.Pour:Set(CONFIG.Pour.Enabled) end) end
    end
end)

-- ── Derp 陀螺 ───────────────────────────────────────
-- 只改 RootJoint / Neck 的 C0，不碰 HumanoidRootPart 的位置和速度，走路照常
local DerpState = { Char = nil }

local function RestoreDerp()
    if DerpState.Char then
        if DerpState.Neck and DerpState.BaseNeck then
            pcall(function() DerpState.Neck.C0 = DerpState.BaseNeck end)
        end
        if DerpState.Root and DerpState.BaseRoot then
            pcall(function() DerpState.Root.C0 = DerpState.BaseRoot end)
        end
    end
    DerpState = { Char = nil }
end

local function UpdateDerp()
    local Char = LocalPlayer.Character
    if not Char then
        return
    end
    if DerpState.Char ~= Char then
        RestoreDerp()
        local Neck = Char:FindFirstChild("Neck", true)
        local Root = Char:FindFirstChild("RootJoint", true)
        if not Neck or not Root then
            return
        end
        DerpState = {
            Char = Char, Neck = Neck, Root = Root,
            BaseNeck = Neck.C0, BaseRoot = Root.C0,
        }
    end

    -- 在 Parent 空间里转，绕父骨骼的 Y 轴（人站直时就是世界竖直轴），
    -- 直接乘在 C0 右边会变成绕骨骼自己的本地轴，结果就是"侧着滚"。
    local BaseRoot = DerpState.BaseRoot
    if CONFIG.Derp.Enabled then
        local Angle = math.rad((os.clock() * CONFIG.Derp.Speed) % 360)
        DerpState.Root.C0 = CFrame.new(BaseRoot.Position)
            * CFrame.Angles(0, Angle, 0)
            * BaseRoot.Rotation
    else
        DerpState.Root.C0 = BaseRoot
    end

    local BaseNeck = DerpState.BaseNeck
    if CONFIG.Derp.HeadDown then
        DerpState.Neck.C0 = CFrame.new(BaseNeck.Position)
            * CFrame.Angles(-math.rad(CONFIG.Derp.HeadAngle), 0, 0)
            * BaseNeck.Rotation
    else
        DerpState.Neck.C0 = BaseNeck
    end
end

-- ── 主循环 ───────────────────────────────────────────
local LastVisual = 0
local CurrentTarget = nil
local FreshPlan = nil
local LastEquipAt = 0

local RenderConn = RunService.RenderStepped:Connect(function()
    -- 被新实例顶掉之后就闭嘴，避免旧循环继续改 C0/弹药
    if getgenv().__BZSA_Owner ~= TOKEN then
        return
    end
    local Camera = WorkspaceService.CurrentCamera
    if not Camera then
        return
    end
    -- 持续压住旧版 v5 的自瞄状态（它按 P 会重新打开）
    if OldBZConfig and OldBZConfig.Aim then
        OldBZConfig.Aim.Enabled = false
    end

    local Now = os.clock()
    if Now - LastVisual >= 0.05 then
        LastVisual = Now
        CurrentTarget = CONFIG.Aim.Enabled and FindNearest() or nil
        FreshPlan = nil
        if CONFIG.Rage.Enabled and RageState.LastPlan and (Now - RageState.LastAt) < 2 then
            CurrentTarget = RageState.LastPlan.Part
            FreshPlan = RageState.LastPlan
        end
    end

    -- Derp 陀螺 / 低头（低头可以单独开）
    if CONFIG.Derp.Enabled or CONFIG.Derp.HeadDown then
        local OkDerp, ErrDerp = pcall(UpdateDerp)
        local Db = getgenv().__BZDBG
        Db.derpTicks = (Db.derpTicks or 0) + 1
        Db.derpErr = OkDerp and Db.derpErr or tostring(ErrDerp)
        Db.derpState = DerpState.Char and "captured" or "none"
    elseif DerpState.Char then
        RestoreDerp()
    end

    -- 弹药：钉在满弹 / 换弹提速
    if getgenv().__BZWeapon == nil and (CONFIG.Ammo.Infinite or CONFIG.Ammo.FastReload) then
        getgenv().__BZWeapon = FindGunInstance()
    end
    local Weapon = getgenv().__BZWeapon
    if Weapon and Weapon.Settings then
        local Settings = Weapon.Settings
        if CONFIG.Ammo.FastReload and Settings.ReloadTime > CONFIG.Ammo.ReloadTime then
            Settings.ReloadTime = CONFIG.Ammo.ReloadTime
        end
        if CONFIG.Ammo.Infinite and Weapon.Equipped and not Weapon.Reloading then
            local Max = Settings.MaxAmmo
            if Max and Weapon.CurrentAmmo ~= Max then
                Weapon.CurrentAmmo = Max
            end
        end
        if CONFIG.Weapon.NoSpread and Settings.Spread ~= 0 then
            Settings.Spread = 0
        end
        if CONFIG.Weapon.FullAuto and Settings.GunType ~= "Auto" then
            Settings.GunType = "Auto"
        end
        if CONFIG.Weapon.FastFire and (Settings.ShootTime or 1) > CONFIG.Weapon.FireRate then
            Settings.ShootTime = CONFIG.Weapon.FireRate
        end
    end

    -- ESP 最高刷新率：每帧更新
    local OkEsp, ErrEsp = pcall(UpdateESP)
    if not OkEsp and not getgenv().__BZDBG.espErr then
        getgenv().__BZDBG.espErr = tostring(ErrEsp)
        warn("[BZESP] " .. tostring(ErrEsp))
    end

    -- Ragebot 自动开火
    local okAuto, errAuto = pcall(UpdateAutoFire)
    if not okAuto then
        AutoFire.LastErr = tostring(errAuto)
    end

    -- 游戏自带自动射击：Ragebot 开着就打开 MobileAutoshoot，关掉就还原
    if Settings then
        local Want = CONFIG.Aim.Enabled and CONFIG.Rage.Enabled and CONFIG.Rage.BuiltinAuto
        if Want and (not LastEquipAt or Now - LastEquipAt > 0.5) then
            LastEquipAt = Now
            local HasTool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
            if not HasTool then
                local Candidate = FindBackpackWeapon()
                local Char = LocalPlayer.Character
                local Hum = Char and Char:FindFirstChildOfClass("Humanoid")
                if Candidate and Hum then
                    pcall(function() Hum:EquipTool(Candidate) end)
                elseif Candidate and Char then
                    pcall(function() Candidate.Parent = Char end)
                end
            end
        end
        if Want then
            if Settings:GetAttribute("MobileAutoshoot") ~= true then
                pcall(function() Settings:SetAttribute("MobileAutoshoot", true) end)
            end
        elseif OrigAutoshoot ~= nil and Settings:GetAttribute("MobileAutoshoot") ~= OrigAutoshoot then
            pcall(function() Settings:SetAttribute("MobileAutoshoot", OrigAutoshoot) end)
        end
    end

    -- 弹道轨迹
    pcall(UpdateTracers)

    -- 相机锁：低频重扫（静默无效时的备用方案）
    pcall(UpdateCameraAim)

    -- 快速倒油
    local okPour, errPour = pcall(UpdatePour)
    if not okPour then
        local D = getgenv().__BZDBG
        if D then D.err = tostring(errPour) end
    end

    -- 视野解锁：每帧写回，防止游戏覆盖
    if CONFIG.View.Unlock then
        if Camera.FieldOfView ~= CONFIG.View.FOV then
            Camera.FieldOfView = CONFIG.View.FOV
        end
        if LocalPlayer.CameraMaxZoomDistance ~= CONFIG.View.MaxZoom then
            LocalPlayer.CameraMaxZoomDistance = CONFIG.View.MaxZoom
        end
        if LocalPlayer.CameraMinZoomDistance ~= 0.5 then
            LocalPlayer.CameraMinZoomDistance = 0.5
        end
    end

    local Mouse = UserInputService:GetMouseLocation()
    FOVCircle.Position = Mouse
    FOVCircle.Radius = CONFIG.Aim.FOV
    FOVCircle.Visible = CONFIG.Aim.ShowCircle and CONFIG.Aim.Enabled and not CONFIG.Aim.Omni360

    if CurrentTarget and CurrentTarget.Parent then
        local VisualPos = FreshPlan and FreshPlan.Pos or CurrentTarget.Position
        local ScreenPos, OnScreen = Camera:WorldToViewportPoint(VisualPos)
        if OnScreen and ScreenPos.Z > 0 then
            TargetDot.Position = Vector2.new(ScreenPos.X, ScreenPos.Y)
            TargetDot.Visible = true
            local MyChar = LocalPlayer.Character
            local Root = MyChar and (MyChar:FindFirstChild("HumanoidRootPart") or MyChar:FindFirstChild("Torso"))
            local Dist = Root and math.floor((VisualPos - Root.Position).Magnitude) or 0
            AimLabel.Position = Vector2.new(ScreenPos.X, ScreenPos.Y - 28)
            local Suffix = ""
            if FreshPlan then
                Suffix = string.format("  %s %.0f%s", FreshPlan.Name, FreshPlan.Damage, FreshPlan.CanKill and " KILL" or "")
            end
            AimLabel.Text = GetDisplayName(CurrentTarget.Parent) .. "  [" .. Dist .. "m]" .. Suffix
            AimLabel.Visible = CONFIG.Aim.ShowLabel
        else
            TargetDot.Visible = false
            AimLabel.Visible = false
        end
    else
        TargetDot.Visible = false
        AimLabel.Visible = false
    end
end)

getgenv().__BZSA = {
    Version = 29,
    FindNearest = FindNearest,
    SelectAim = SelectAim,
    Rage = RageState,
    AutoFire = AutoFire,
    ESP = ESP_CACHE,
    UpdateESP = UpdateESP,
    IsAlive = IsAlive,
    IsVisible = IsVisible,
    HasShield = HasShield,
    Hits = 0,
}

local ConnStore = getgenv().__BZConnections
if type(ConnStore) == "table" then
    ConnStore[#ConnStore + 1] = RenderConn
    ConnStore[#ConnStore + 1] = InputConn
end

print("[BZSA] v29 loaded: Ragebot + 静默自瞄 + ESP满帧 + 倒油, owner=" .. TOKEN:sub(1, 6))
return "loaded"
