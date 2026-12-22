-- voxel-war-silent-aim.luau  v7
-- 体素战争：静默自瞄 + ESP + 可滚动手机 UI
--
-- v6 修复：
-- 1. 【伤害】服务端会校验开火参数里的 look（第4个参数）与 dir 是否一致，
--    偏离约 8° 就判不中。现在改瞄准方向的同时把 look 也改成同一方向。
-- 2. 【锁不到】视线检测排除相机下的 ViewModel（第一人称枪模型），
--    无 Head 的机器人改用躯干锁定；可选"穿墙锁敌"。
-- 3. 【UI】面板改为可滚动的 ScrollingFrame，高度限制在屏幕 55% 内。
-- 4. 近处判定保留：头部/躯干取更近者。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local WorkspaceService = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if getgenv().__VWSA and getgenv().__VWSA.Version == 7 then
    return "VWSA v7 already running"
end

local TOKEN = tostring(os.clock()) .. tostring(math.random(1, 1e9))
getgenv().__VWSA_Owner = TOKEN

local CONFIG = {
    Aim = {
        Enabled = true,
        FOV = 250,
        MaxDist = 800,
        FilterShield = true,
        FilterTeam = true,
        ShowCircle = true,
        IgnoreWalls = false,
    },
    ESP = {
        Enabled = true,
        Box = true,
        Name = true,
        Distance = true,
        Health = true,
        Tracer = false,
        ShowTeammates = false,
    },
    Colors = {
        Enemy = Color3.fromRGB(255, 82, 82),
        Teammate = Color3.fromRGB(80, 170, 255),
        Shield = Color3.fromRGB(255, 205, 70),
        Text = Color3.fromRGB(235, 242, 250),
        Panel = Color3.fromRGB(16, 18, 24),
        Accent = Color3.fromRGB(62, 166, 255),
    },
    ShotRayLength = 500,
    BypassLength = 1200,
}
getgenv().VW_Config = CONFIG

local InSilentAim = false
local AimStamp = 0

-- ── 基础工具 ──────────────────────────────────────────
local function GetModelTeam(Model)
    local Player = Players:GetPlayerFromCharacter(Model)
    if Player then
        return Player.Team and Player.Team.Name or nil
    end
    return Model:GetAttribute("Team")
end

local MyTeam = nil
local function RefreshMyTeam()
    MyTeam = LocalPlayer.Team and LocalPlayer.Team.Name or nil
end
RefreshMyTeam()
LocalPlayer:GetPropertyChangedSignal("Team"):Connect(RefreshMyTeam)

local function IsEnemy(Model)
    if not CONFIG.Aim.FilterTeam then
        return true
    end
    local Team = GetModelTeam(Model)
    if Team == nil or MyTeam == nil then
        return true
    end
    return Team ~= MyTeam
end

local function IsAlive(Model)
    if not Model or not Model:IsDescendantOf(WorkspaceService) then
        return false
    end
    local Humanoid = Model:FindFirstChildOfClass("Humanoid")
    if not Humanoid or Humanoid.Health <= 0 then
        return false
    end
    if Humanoid:GetAttribute("Dead") then
        return false
    end
    return true
end

local function IsProtected(Model)
    return Model:GetAttribute("Protected") == true
end

-- Head 优先，没 Head 的机器人退回躯干
local function GetAimPart(Model)
    return Model:FindFirstChild("Head")
        or Model:FindFirstChild("UpperTorso")
        or Model:FindFirstChild("Torso")
        or Model:FindFirstChild("HumanoidRootPart")
end

local function GetRoot(Model)
    return Model:FindFirstChild("HumanoidRootPart")
        or Model:FindFirstChild("UpperTorso")
        or Model:FindFirstChild("Torso")
        or Model:FindFirstChild("LowerTorso")
end

local function HasGunMuzzle()
    local MyChar = LocalPlayer.Character
    if not MyChar then
        return false
    end
    local Tool = MyChar:FindFirstChildOfClass("Tool")
    if not Tool then
        return false
    end
    local Handle = Tool:FindFirstChild("Handle")
    return Handle ~= nil and Handle:FindFirstChild("MuzzleAttachment") ~= nil
end

local function GetDisplayName(Model)
    local Player = Players:GetPlayerFromCharacter(Model)
    if Player then
        return Player.DisplayName ~= "" and Player.DisplayName or Player.Name
    end
    return Model.Name
end

local function IsCandidate(Model)
    if not Model or not Model:IsA("Model") then
        return false
    end
    if Model == LocalPlayer.Character then
        return false
    end
    return Model:FindFirstChildOfClass("Humanoid") ~= nil and GetAimPart(Model) ~= nil
end

-- ── 视线检测（排除自己 + 第一人称枪模型）──────────────
local VisParams = RaycastParams.new()
VisParams.FilterType = Enum.RaycastFilterType.Exclude

local function BuildVisExcludes()
    local List = {LocalPlayer.Character}
    local Camera = WorkspaceService.CurrentCamera
    if Camera then
        for _, Child in ipairs(Camera:GetChildren()) do
            if Child.Name == "ViewModel" then
                table.insert(List, Child)
            end
        end
    end
    return List
end

local function IsVisible(Part, Model)
    local Camera = WorkspaceService.CurrentCamera
    if not Camera or not LocalPlayer.Character then
        return false
    end
    VisParams.FilterDescendantsInstances = BuildVisExcludes()
    local Result = WorkspaceService:Raycast(Camera.CFrame.Position, Part.Position - Camera.CFrame.Position, VisParams)
    if not Result then
        return true
    end
    return Result.Instance:IsDescendantOf(Model)
end

-- ── 准星圈内最近敌人 ──────────────────────────────────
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
    if not Camera or not MyChar then
        return nil, nil
    end
    local Center = Camera.ViewportSize * 0.5
    local CameraPos = Camera.CFrame.Position
    local Best, BestDist = nil, math.huge

    for _, Model in ipairs(WorkspaceService:GetChildren()) do
        if Model ~= MyChar and IsCandidate(Model) and IsAlive(Model) and IsEnemy(Model) then
            if CONFIG.Aim.FilterShield and IsProtected(Model) then
                continue
            end
            local AimPart = GetAimPart(Model)
            local Root = GetRoot(Model)
            local AimDist = ScreenDist(Camera, AimPart, Center)
            local BodyDist = Root and ScreenDist(Camera, Root, Center) or math.huge
            local Dist = math.min(AimDist, BodyDist)
            if Dist <= CONFIG.Aim.FOV
                and Dist < BestDist
                and (AimPart.Position - CameraPos).Magnitude <= CONFIG.Aim.MaxDist
            then
                if CONFIG.Aim.IgnoreWalls or IsVisible(AimPart, Model) then
                    Best = AimPart
                    BestDist = Dist
                end
            end
        end
    end
    return Best, BestDist
end

-- ── hook：射击射线重定向 + 开火参数 look 同步 ─────────
local OldNamecall
OldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(Self, ...)
    local Method = getnamecallmethod()

    -- 1) 开火：把我们瞄准的方向同步进 look 参数，否则服务端判不中
    if Method == "FireServer" and typeof(Self) == "Instance" and Self:IsA("RemoteEvent") then
        if string.sub(Self.Name, 1, 4) == "Fire" and (os.clock() - AimStamp) < 0.35 then
            local Args = table.pack(...)
            if Args.n >= 4
                and typeof(Args[1]) == "Vector3"
                and typeof(Args[2]) == "Vector3"
                and typeof(Args[4]) == "Vector3"
            then
                Args[4] = Args[2]
                setnamecallmethod(Method)
                return OldNamecall(Self, table.unpack(Args, 1, Args.n))
            end
        end
    end

    -- 2) 射击射线：改向圈内最近目标
    if Method == "Raycast" and Self == WorkspaceService and getgenv().__VWSA_Owner == TOKEN then
        local Origin, Direction, Params = ...
        if typeof(Origin) == "Vector3" and typeof(Direction) == "Vector3" then
            local Len = Direction.Magnitude
            local Camera = WorkspaceService.CurrentCamera
            if Camera
                and math.abs(Len - CONFIG.ShotRayLength) <= 2
                and (Origin - Camera.CFrame.Position).Magnitude < 12
                and LocalPlayer.Character
                and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
                and HasGunMuzzle()
            then
                local Target = nil
                if CONFIG.Aim.Enabled and not InSilentAim then
                    InSilentAim = true
                    Target = FindNearest()
                    InSilentAim = false
                end

                local NewDirection
                if Target then
                    NewDirection = (Target.Position - Origin).Unit * CONFIG.BypassLength
                    AimStamp = os.clock()
                    local DBG = getgenv().__VWSA
                    if DBG then
                        DBG.Hits = (DBG.Hits or 0) + 1
                        DBG.LastTarget = Target.Parent and Target.Parent.Name or "?"
                    end
                else
                    NewDirection = Direction.Unit * CONFIG.BypassLength
                end
                setnamecallmethod(Method)
                return OldNamecall(Self, Origin, NewDirection, Params)
            end
        end
    end

    setnamecallmethod(Method)
    return OldNamecall(Self, ...)
end))

-- ── ESP ──────────────────────────────────────────────
local ESP_CACHE = {}

local function NewEspSet()
    local set = {
        box = Drawing.new("Square"),
        name = Drawing.new("Text"),
        dist = Drawing.new("Text"),
        hpBg = Drawing.new("Square"),
        hp = Drawing.new("Square"),
        tracer = Drawing.new("Line"),
    }
    set.box.Thickness = 1
    set.box.Filled = false
    set.name.Size = 14
    set.name.Center = true
    set.name.Outline = true
    set.dist.Size = 13
    set.dist.Center = true
    set.dist.Outline = true
    set.hpBg.Filled = true
    set.hpBg.Color = Color3.fromRGB(10, 10, 10)
    set.hpBg.Transparency = 0.35
    set.hp.Filled = true
    set.tracer.Thickness = 1
    return set
end

local function GetEspSet(Model)
    local set = ESP_CACHE[Model]
    if not set then
        set = NewEspSet()
        ESP_CACHE[Model] = set
    end
    return set
end

local function HideEsp(set)
    set.box.Visible = false
    set.name.Visible = false
    set.dist.Visible = false
    set.hpBg.Visible = false
    set.hp.Visible = false
    set.tracer.Visible = false
end

local function ProjectBox(Model, Camera)
    local Ok, CFrame, Size = pcall(function()
        return Model:GetBoundingBox()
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

local function UpdateESP()
    local Camera = WorkspaceService.CurrentCamera
    if not Camera then
        return
    end
    local Vp = Camera.ViewportSize
    local Seen = {}

    if CONFIG.ESP.Enabled then
        for _, Model in ipairs(WorkspaceService:GetChildren()) do
            if IsCandidate(Model) and IsAlive(Model) then
                local IsTeammate = not IsEnemy(Model)
                if not IsTeammate or CONFIG.ESP.ShowTeammates then
                    local AimPart = GetAimPart(Model)
                    local Humanoid = Model:FindFirstChildOfClass("Humanoid")
                    local SP, On = Camera:WorldToViewportPoint(AimPart.Position)
                    if On and SP.Z > 0 then
                        local Box = {ProjectBox(Model, Camera)}
                        if Box[1] then
                            Seen[Model] = true
                            local set = GetEspSet(Model)
                            local Color = IsTeammate and CONFIG.Colors.Teammate
                                or (IsProtected(Model) and CONFIG.Colors.Shield or CONFIG.Colors.Enemy)
                            local X1, Y1, X2, Y2 = Box[1], Box[2], Box[3], Box[4]
                            local W, H = math.max(X2 - X1, 2), math.max(Y2 - Y1, 2)
                            local CX, CY = (X1 + X2) / 2, (Y1 + Y2) / 2

                            set.box.Visible = CONFIG.ESP.Box
                            set.box.Color = Color
                            set.box.Position = Vector2.new(X1, Y1)
                            set.box.Size = Vector2.new(W, H)

                            set.name.Visible = CONFIG.ESP.Name
                            set.name.Color = Color
                            set.name.Position = Vector2.new(CX, Y1 - 18)
                            set.name.Text = GetDisplayName(Model)

                            set.dist.Visible = CONFIG.ESP.Distance
                            set.dist.Color = Color
                            set.dist.Position = Vector2.new(CX, Y2 + 2)
                            local MyRoot = LocalPlayer.Character and GetRoot(LocalPlayer.Character)
                            local Dist = MyRoot and math.floor((AimPart.Position - MyRoot.Position).Magnitude) or 0
                            set.dist.Text = tostring(Dist) .. "m"

                            if CONFIG.ESP.Health and Humanoid then
                                local Frac = math.clamp(Humanoid.Health / math.max(Humanoid.MaxHealth, 1), 0, 1)
                                local BarH = H * Frac
                                set.hpBg.Visible = true
                                set.hpBg.Position = Vector2.new(X1 - 5, Y1)
                                set.hpBg.Size = Vector2.new(3, H)
                                set.hp.Visible = true
                                set.hp.Color = Color3.fromRGB(90, 220, 120)
                                set.hp.Position = Vector2.new(X1 - 5, Y1 + (H - BarH))
                                set.hp.Size = Vector2.new(3, BarH)
                            else
                                set.hpBg.Visible = false
                                set.hp.Visible = false
                            end

                            if CONFIG.ESP.Tracer then
                                set.tracer.Visible = true
                                set.tracer.Color = Color
                                set.tracer.From = Vector2.new(Vp.X / 2, Vp.Y)
                                set.tracer.To = Vector2.new(CX, CY)
                            else
                                set.tracer.Visible = false
                            end
                        end
                    end
                end
            end
        end
    end

    for Model, set in pairs(ESP_CACHE) do
        if not Seen[Model] then
            HideEsp(set)
        end
    end
end

-- ── 自瞄视觉 ─────────────────────────────────────────
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1
FOVCircle.NumSides = 64
FOVCircle.Filled = false
FOVCircle.Transparency = 0.8
FOVCircle.Color = CONFIG.Colors.Accent
FOVCircle.Radius = CONFIG.Aim.FOV
FOVCircle.Visible = true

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

-- ── UI（WindUI · NyxMods 同款）─────────────────────
-- 清理旧版自定义 UI，避免重复执行叠窗
pcall(function()
    local hui = gethui and gethui() or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "VWSA_UI_v6" or g.Name == "VWSA_UI_v5" or g.Name == "VWSA_UI_v4" then
            g:Destroy()
        end
    end
end)
if getgenv().VW_Window then
    pcall(function() getgenv().VW_Window:Destroy() end)
    getgenv().VW_Window = nil
end

local WindUI = getgenv().VW_WindUI
if not WindUI then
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
        warn("[VWSA] WindUI 加载失败: " .. tostring(lib))
    end
end

local Elements = {}
local Window = nil

if WindUI then
    Window = WindUI:CreateWindow({
        Title = "体素战争 · VWSA",
        Icon = "bird",
        Folder = "VWSA",
        Size = UDim2.fromOffset(520, 420),
        Theme = "Dark",
        Transparent = true,
        SideBarWidth = 118,
        HideSearchBar = true,
        OpenButton = {
            Title = "VWSA",
            Enabled = true,
            Draggable = true,
            Scale = 0.6,
            CornerRadius = UDim.new(1, 0),
        },
    })
    getgenv().VW_Window = Window

    Window:Tag({ Title = "v7", Icon = "github", Color = Color3.fromHex("#1c1c1c"), Border = true })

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
        Desc = "准星圈像素半径",
        Step = 5,
        Width = 190,
        IsTextbox = true,
        Value = { Min = 50, Max = 600, Default = CONFIG.Aim.FOV },
        Flag = "FOV",
        Callback = function(v) CONFIG.Aim.FOV = v end,
    })

    AimTab:Space()

    Elements.Team = AimTab:Toggle({
        Title = "队伍过滤",
        Desc = "快捷键 T",
        Value = CONFIG.Aim.FilterTeam,
        Flag = "TeamFilter",
        Callback = function(v) CONFIG.Aim.FilterTeam = v end,
    })

    AimTab:Space()

    Elements.Shield = AimTab:Toggle({
        Title = "护盾过滤",
        Desc = "跳过 Protected 敌人，快捷键 O",
        Value = CONFIG.Aim.FilterShield,
        Flag = "ShieldFilter",
        Callback = function(v) CONFIG.Aim.FilterShield = v end,
    })

    AimTab:Space()

    Elements.Walls = AimTab:Toggle({
        Title = "穿墙锁敌",
        Desc = "连掩体后的敌人也锁（子弹仍会被挡）",
        Value = CONFIG.Aim.IgnoreWalls,
        Flag = "IgnoreWalls",
        Callback = function(v) CONFIG.Aim.IgnoreWalls = v end,
    })

    AimTab:Space()

    Elements.Circle = AimTab:Toggle({
        Title = "显示准星圈",
        Value = CONFIG.Aim.ShowCircle,
        Flag = "ShowCircle",
        Callback = function(v) CONFIG.Aim.ShowCircle = v end,
    })

    -- ── ESP 页 ──
    local EspTab = Window:Tab({ Title = "ESP", Icon = "square", IconColor = Color3.fromHex("#10C550"), Border = true })
    EspTab:Section({ Title = "绘制选项" })

    local EspToggles = {
        { "Enabled", "ESP 总开关", "EspEnabled" },
        { "Box", "方框", "EspBox" },
        { "Name", "名字", "EspName" },
        { "Distance", "距离", "EspDistance" },
        { "Health", "血条", "EspHealth" },
        { "Tracer", "连线", "EspTracer" },
        { "ShowTeammates", "显示队友", "EspTeammates" },
    }
    for i, item in ipairs(EspToggles) do
        local key, title, flag = item[1], item[2], item[3]
        Elements["Esp" .. key] = EspTab:Toggle({
            Title = title,
            Value = CONFIG.ESP[key],
            Flag = flag,
            Callback = function(v) CONFIG.ESP[key] = v end,
        })
        EspTab:Space()
    end

    -- ── 说明页 ──
    local HelpTab = Window:Tab({ Title = "说明", Icon = "info", IconColor = CONFIG.Colors.Enemy, Border = true })
    HelpTab:Paragraph({
        Title = "快捷键",
        Desc = "P 静默自瞄\nO 护盾过滤\nT 队伍过滤\nFOV 圆圈在准星中心，圈内最近可见敌人锁头。",
        Image = "solar:keyboard-bold",
        TextSize = 15,
    })
    HelpTab:Space()
    HelpTab:Paragraph({
        Title = "注意",
        Desc = "重进地图后需要重新执行脚本。\n射击有服务端 look 校验，本版已同步，别再手动改方向。",
        Image = "solar:info-circle-bold",
        TextSize = 14,
    })
    HelpTab:Space()
    HelpTab:Button({
        Title = "关闭界面",
        Icon = "shredder",
        Justify = "Center",
        Color = CONFIG.Colors.Enemy,
        Callback = function()
            Window:Destroy()
            getgenv().VW_Window = nil
        end,
    })
end

UserInputService.InputBegan:Connect(function(Input, Processed)
    if Processed then return end
    if Input.KeyCode == Enum.KeyCode.P then
        CONFIG.Aim.Enabled = not CONFIG.Aim.Enabled
        if Elements.Aim then pcall(function() Elements.Aim:Set(CONFIG.Aim.Enabled) end) end
    elseif Input.KeyCode == Enum.KeyCode.O then
        CONFIG.Aim.FilterShield = not CONFIG.Aim.FilterShield
        if Elements.Shield then pcall(function() Elements.Shield:Set(CONFIG.Aim.FilterShield) end) end
    elseif Input.KeyCode == Enum.KeyCode.T then
        CONFIG.Aim.FilterTeam = not CONFIG.Aim.FilterTeam
        if Elements.Team then pcall(function() Elements.Team:Set(CONFIG.Aim.FilterTeam) end) end
    end
end)

-- ── 主循环 ───────────────────────────────────────────
local LastAimVisual = 0
local LastEsp = 0
local CurrentTarget = nil

RunService.RenderStepped:Connect(function()
    local Camera = WorkspaceService.CurrentCamera
    if not Camera then
        return
    end
    local Now = os.clock()

    if Now - LastAimVisual >= 0.05 then
        LastAimVisual = Now
        CurrentTarget = CONFIG.Aim.Enabled and FindNearest() or nil
    end

    FOVCircle.Position = Camera.ViewportSize * 0.5
    FOVCircle.Radius = CONFIG.Aim.FOV
    FOVCircle.Visible = CONFIG.Aim.ShowCircle and CONFIG.Aim.Enabled

    if CurrentTarget and CurrentTarget.Parent then
        local ScreenPos, OnScreen = Camera:WorldToViewportPoint(CurrentTarget.Position)
        if OnScreen and ScreenPos.Z > 0 then
            TargetDot.Position = Vector2.new(ScreenPos.X, ScreenPos.Y)
            TargetDot.Visible = true
            local MyRoot = LocalPlayer.Character and GetRoot(LocalPlayer.Character)
            local Dist = MyRoot and math.floor((CurrentTarget.Position - MyRoot.Position).Magnitude) or 0
            AimLabel.Position = Vector2.new(ScreenPos.X, ScreenPos.Y - 28)
            AimLabel.Text = GetDisplayName(CurrentTarget.Parent) .. "  [" .. Dist .. "m]"
            AimLabel.Visible = true
        else
            TargetDot.Visible = false
            AimLabel.Visible = false
        end
    else
        TargetDot.Visible = false
        AimLabel.Visible = false
    end

    if Now - LastEsp >= 0.033 then
        LastEsp = Now
        pcall(UpdateESP)
    end
end)

getgenv().__VWSA = {
    Version = 7,
    FindNearest = FindNearest,
    IsVisible = IsVisible,
    Hits = 0,
    ESP = ESP_CACHE,
}

print("[VWSA] v7 loaded: WindUI + look-sync + ESP, team=" .. tostring(MyTeam))
return "loaded"
