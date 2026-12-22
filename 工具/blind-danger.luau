--[[
    blind-danger.luau  ·  失明但危险
    ------------------------------------------------------------------
    · WindUI 面板
    · 无限推：把 ControlesJoueur.pousser 的客户端冷却计时器钉死在过去
    · 重力枪：能量 / 间隔 / 持有上限改成无限（客户端侧）
    · ESP：Highlight 可见性变色 + 自绘框（Arcade 像素字体、字号随距离）
    · 顶部计数：可见 / 不可见人数

    入口：getgenv().__BlindDanger
--]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

-- ── 重复执行：先停旧版 ──
if getgenv().__BlindDanger and getgenv().__BlindDanger.Stop then
    pcall(function() getgenv().__BlindDanger.Stop() end)
end

local CONFIG = {
    Push = {
        NoCooldown = true,
        Auto = false,
        Interval = 0.15,
    },
    Grab = {
        Enabled = true,
    },
    ESP = {
        Enabled = true,
        Los = true,
        Highlight = true,
        Custom = false,
        Hud = true,
        MaxDist = 900,
    },
    Colors = {
        Visible = Color3.fromRGB(52, 152, 255),
        Blocked = Color3.fromRGB(255, 45, 72),
        Hud = Color3.fromRGB(120, 255, 120),
    },
}

local State = {
    Conns = {},
    PushFn = nil,
    LastPush = 0,
    GravityCfg = nil,
    LastPatch = 0,
    Stopped = false,
}

-- ── 推人 ─────────────────────────────────────────────
local function FindPushFunction()
    if State.PushFn then
        return State.PushFn
    end
    local Remote = ReplicatedStorage:FindFirstChild("Pousser")
    if not Remote then
        return nil
    end
    for _, Fn in pairs(getgc()) do
        if type(Fn) == "function" then
            local Ok, Ups = pcall(getupvalues, Fn)
            if Ok and type(Ups) == "table" then
                for _, V in pairs(Ups) do
                    if V == Remote then
                        State.PushFn = Fn
                        return Fn
                    end
                end
            end
        end
    end
    return nil
end

local function DoPush()
    local Fn = FindPushFunction()
    if not Fn then
        return false
    end
    pcall(function() debug.setupvalue(Fn, 3, -5000) end)
    local Ok = pcall(Fn)
    return Ok
end

-- ── 重力枪 ───────────────────────────────────────────
local function PatchGravityGun()
    if State.GravityCfg then
        return State.GravityCfg
    end
    local Module = ReplicatedStorage:FindFirstChild("GravityGun")
    if not Module then
        return nil
    end
    local Ok, Cfg = pcall(require, Module)
    if not Ok or type(Cfg) ~= "table" then
        return nil
    end
    Cfg.ENERGIE_MAX = 1e9
    Cfg.RECHARGE = 1e9
    Cfg.COUT_PROPULSION = 0
    Cfg.ENERGIE_MIN_PRISE = 0
    Cfg.DELAI_PRISE = 0
    Cfg.CADENCE = 0
    if type(Cfg.BLINDMAN) == "table" then
        Cfg.BLINDMAN.TENUE_MAX = 999
    end
    State.GravityCfg = Cfg
    return Cfg
end

local function TouchGravityTool()
    local Char = LocalPlayer.Character
    if not Char then
        return
    end
    for _, Tool in ipairs(Char:GetChildren()) do
        if Tool:IsA("Tool") and (Tool.Name == "GravityGun" or Tool.Name == "SuperGravityGun") then
            if Tool:GetAttribute("GravPeutPrendre") ~= true then
                pcall(function() Tool:SetAttribute("GravPeutPrendre", true) end)
            end
        end
    end
end

-- ── ESP ──────────────────────────────────────────────
local ESP_CACHE = {}
local ESP_ITEMS = {}
local ESP_LOS = {}
local ESP_GUI, ESP_HUD
local ESP_COUNT = { visible = 0, blocked = 0 }

local ESPRay = RaycastParams.new()
ESPRay.FilterType = Enum.RaycastFilterType.Exclude
ESPRay.IgnoreWater = true

local function EspVisible(Char, Part)
    local Now = os.clock()
    local Cached = ESP_LOS[Char]
    if Cached and (Now - Cached.t) < 0.15 then
        return Cached.v
    end

    local Camera = workspace.CurrentCamera
    local Visible = false
    if Camera and Part and Part.Parent then
        local Ignore = { Camera }
        if LocalPlayer.Character then
            Ignore[#Ignore + 1] = LocalPlayer.Character
        end
        ESPRay.FilterDescendantsInstances = Ignore
        local Ok, Result = pcall(function()
            return workspace:Raycast(Camera.CFrame.Position, Part.Position - Camera.CFrame.Position, ESPRay)
        end)
        if Ok then
            Visible = (Result == nil) or Result.Instance:IsDescendantOf(Char)
        end
    end

    ESP_LOS[Char] = { t = Now, v = Visible }
    return Visible
end

local function EspGui()
    if ESP_GUI and ESP_GUI.Parent then
        return ESP_GUI
    end
    local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not PlayerGui then
        return nil
    end

    ESP_GUI = Instance.new("ScreenGui")
    ESP_GUI.Name = "BD_ESP"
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
    ESP_HUD.TextColor3 = CONFIG.Colors.Hud
    ESP_HUD.TextStrokeTransparency = 0.35
    ESP_HUD.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    ESP_HUD.Text = ""
    ESP_HUD.Visible = false
    ESP_HUD.Parent = ESP_GUI

    return ESP_GUI
end

local function EspItem(Char)
    local Item = ESP_ITEMS[Char]
    if Item and Item.box.Parent then
        return Item
    end
    local Gui = EspGui()
    if not Gui then
        return nil
    end

    local Box = Instance.new("Frame")
    Box.Name = "Box"
    Box.BackgroundTransparency = 1
    Box.BorderSizePixel = 0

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

    local Dist = Instance.new("TextLabel")
    Dist.Name = "Dist"
    Dist.BackgroundTransparency = 1
    Dist.Font = Enum.Font.Arcade
    Dist.TextStrokeTransparency = 0.25
    Dist.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    Dist.TextXAlignment = Enum.TextXAlignment.Center

    Box.Parent = Gui
    Name.Parent = Gui
    Dist.Parent = Gui

    Item = { box = Box, stroke = Stroke, name = Name, dist = Dist }
    ESP_ITEMS[Char] = Item
    return Item
end

local function HideItem(Char)
    local Item = ESP_ITEMS[Char]
    if Item then
        for _, Obj in ipairs({ Item.box, Item.name, Item.dist }) do
            pcall(function() Obj:Destroy() end)
        end
        ESP_ITEMS[Char] = nil
    end
end

local function HideHighlight(Char)
    local Highlight = ESP_CACHE[Char]
    if Highlight then
        pcall(function() Highlight:Destroy() end)
        ESP_CACHE[Char] = nil
    end
end

local function ProjectBox(Char, Camera)
    local Ok, CFrame, Size = pcall(function()
        return Char:GetBoundingBox()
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

local function FontForDistance(Distance)
    local Scale = math.clamp(90 / math.max(Distance, 1), 0.45, 1.7)
    return math.floor(math.clamp(13 * Scale, 8, 24))
end

local function DrawItem(Char, Head, Camera, Color, MyRoot)
    local Item = EspItem(Char)
    if not Item then
        return
    end

    local X1, Y1, X2, Y2 = ProjectBox(Char, Camera)
    if not X1 then
        Item.box.Visible = false
        Item.name.Visible = false
        Item.dist.Visible = false
        return
    end

    local Distance = MyRoot and (Head.Position - MyRoot.Position).Magnitude or 0
    local FontSize = FontForDistance(Distance)

    Item.box.Visible = true
    Item.box.Position = UDim2.fromOffset(math.floor(X1), math.floor(Y1))
    Item.box.Size = UDim2.fromOffset(math.floor(math.max(X2 - X1, 6)), math.floor(math.max(Y2 - Y1, 6)))
    Item.stroke.Color = Color

    Item.name.Visible = true
    Item.name.Text = Char.Name
    Item.name.TextSize = FontSize
    Item.name.TextColor3 = Color
    Item.name.Position = UDim2.fromOffset(math.floor(X1 - 30), math.floor(Y1) - FontSize - 4)
    Item.name.Size = UDim2.fromOffset(math.floor((X2 - X1) + 60), FontSize + 2)

    Item.dist.Visible = true
    Item.dist.Text = tostring(math.floor(Distance)) .. "m"
    Item.dist.TextSize = math.max(FontSize - 2, 7)
    Item.dist.TextColor3 = Color
    Item.dist.Position = UDim2.fromOffset(math.floor(X1 - 30), math.floor(Y2) + 2)
    Item.dist.Size = UDim2.fromOffset(math.floor((X2 - X1) + 60), FontSize + 2)
end

local function UpdateESP()
    local Camera = workspace.CurrentCamera
    local MyChar = LocalPlayer.Character
    if not Camera or not MyChar then
        return
    end
    local MyRoot = MyChar:FindFirstChild("HumanoidRootPart")

    local VisibleCount, BlockedCount = 0, 0
    local Seen = {}

    if CONFIG.ESP.Enabled then
        for _, Player in ipairs(Players:GetPlayers()) do
            if Player ~= LocalPlayer then
                local Char = Player.Character
                if Char and Char ~= MyChar then
                    local Humanoid = Char:FindFirstChildOfClass("Humanoid")
                    local Head = Char:FindFirstChild("Head")
                    if Humanoid and Humanoid.Health > 0 and Head then
                        local Distance = MyRoot and (Head.Position - MyRoot.Position).Magnitude or 0
                        if Distance <= CONFIG.ESP.MaxDist then
                            Seen[Char] = true
                            local Visible = (not CONFIG.ESP.Los) or EspVisible(Char, Head)
                            if Visible then
                                VisibleCount = VisibleCount + 1
                            else
                                BlockedCount = BlockedCount + 1
                            end
                            local Color = Visible and CONFIG.Colors.Visible or CONFIG.Colors.Blocked

                            if CONFIG.ESP.Highlight then
                                local Highlight = ESP_CACHE[Char]
                                if not Highlight or Highlight.Parent ~= Char then
                                    HideHighlight(Char)
                                    Highlight = Instance.new("Highlight")
                                    Highlight.Name = "BD_HL"
                                    Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                                    Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                                    Highlight.OutlineTransparency = 0.15
                                    Highlight.Parent = Char
                                    ESP_CACHE[Char] = Highlight
                                end
                                Highlight.FillColor = Color
                                Highlight.FillTransparency = 0.62
                            elseif ESP_CACHE[Char] then
                                HideHighlight(Char)
                            end

                            if CONFIG.ESP.Custom then
                                DrawItem(Char, Head, Camera, Color, MyRoot)
                            elseif ESP_ITEMS[Char] then
                                HideItem(Char)
                            end
                        end
                    end
                end
            end
        end
    end

    for Char in pairs(ESP_CACHE) do
        if not Seen[Char] or not Char.Parent then
            HideHighlight(Char)
            ESP_LOS[Char] = nil
        end
    end
    for Char in pairs(ESP_ITEMS) do
        if not Seen[Char] then
            HideItem(Char)
        end
    end

    ESP_COUNT.visible = VisibleCount
    ESP_COUNT.blocked = BlockedCount

    local NeedGui = CONFIG.ESP.Enabled and (CONFIG.ESP.Custom or CONFIG.ESP.Hud)
    if NeedGui then
        local Gui = EspGui()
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
    end
end

-- ── UI ───────────────────────────────────────────────
local oldWind = game:GetService("CoreGui")
for _, Gui in ipairs(oldWind:GetChildren()) do
    if Gui.Name == "WindUI" or Gui.Name:find("^WindUI/") then
        pcall(function() Gui:Destroy() end)
    end
end

local WindUI
do
    local Ok, Lib = pcall(function()
        -- 先本地（执行器工作区里已经有 WindUI_dist.lua），没有再联网并缓存
        if typeof(isfile) == "function" and isfile("WindUI_dist.lua") then
            return loadstring(readfile("WindUI_dist.lua"))()
        end
        local Src = game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua")
        if typeof(writefile) == "function" then
            pcall(writefile, "WindUI_dist.lua", Src)
        end
        return loadstring(Src)()
    end)
    if Ok and Lib then
        WindUI = Lib
        getgenv().VW_WindUI = Lib
    else
        warn("[BlindDanger] WindUI 加载失败: " .. tostring(Lib))
    end
end

local Window
if WindUI then
    Window = WindUI:CreateWindow({
        Title = "失明但危险 · BD",
        Icon = "hand",
        Folder = "BlindDanger",
        Size = UDim2.fromOffset(470, 360),
        Theme = "Dark",
        Transparent = true,
        SideBarWidth = 110,
        HideSearchBar = true,
        OpenButton = {
            Title = "BD",
            Enabled = true,
            Draggable = true,
            Scale = 0.6,
            CornerRadius = UDim.new(1, 0),
        },
    })

    local PushTab = Window:Tab({ Title = "推", Icon = "hand", Border = true })
    PushTab:Section({ Title = "推人" })
    PushTab:Toggle({
        Title = "无限推", Desc = "客户端冷却清零", Value = CONFIG.Push.NoCooldown,
        Flag = "BD_PushNoCd",
        Callback = function(v) CONFIG.Push.NoCooldown = v end,
    })
    PushTab:Space()
    PushTab:Toggle({
        Title = "连推", Desc = "自动按间隔推", Value = CONFIG.Push.Auto,
        Flag = "BD_PushAuto",
        Callback = function(v) CONFIG.Push.Auto = v end,
    })
    PushTab:Space()
    PushTab:Slider({
        Title = "连推间隔", Step = 1, IsTextbox = true,
        Value = { Min = 5, Max = 100, Default = math.floor(CONFIG.Push.Interval * 100) },
        Callback = function(v) CONFIG.Push.Interval = v / 100 end,
    })
    PushTab:Space()
    PushTab:Button({
        Title = "立刻推一次", Icon = "hand",
        Callback = function() DoPush() end,
    })

    local GunTab = Window:Tab({ Title = "重力枪", Icon = "move-3d", Border = true })
    GunTab:Section({ Title = "能量" })
    GunTab:Toggle({
        Title = "无限能量 / 无间隔", Desc = "改客户端 GravityGun 配置", Value = CONFIG.Grab.Enabled,
        Flag = "BD_Grab",
        Callback = function(v) CONFIG.Grab.Enabled = v end,
    })
    GunTab:Space()
    GunTab:Paragraph({
        Title = "配置",
        Desc = "能量上限 1e9 · 回充 1e9 · 推进消耗 0 · 抓起间隔 0 · 持有上限 999",
        TextSize = 12,
    })

    local EspTab = Window:Tab({ Title = "ESP", Icon = "eye", IconColor = CONFIG.Colors.Visible, Border = true })
    EspTab:Section({ Title = "显示" })
    local EspDefs = {
        { "Enabled", "ESP" },
        { "Los", "可见性变色" },
        { "Highlight", "角色高亮" },
        { "Custom", "自绘框" },
        { "Hud", "顶部计数" },
    }
    for _, Def in ipairs(EspDefs) do
        local Key, Title = Def[1], Def[2]
        EspTab:Toggle({
            Title = Title, Value = CONFIG.ESP[Key], Flag = "BD_Esp" .. Key,
            Callback = function(v) CONFIG.ESP[Key] = v end,
        })
        EspTab:Space()
    end

    local HelpTab = Window:Tab({ Title = "说明", Icon = "info", Border = true })
    HelpTab:Paragraph({
        Title = "用法",
        Desc = "推：按住 PUSH 就行，无冷却\n重力枪：拿到枪直接抓，能量不扣",
        TextSize = 13,
    })
    HelpTab:Space()
    HelpTab:Button({
        Title = "关闭界面", Icon = "shredder", Justify = "Center",
        Callback = function()
            if Window then Window:Destroy() end
        end,
    })
end

-- ── 主循环 ───────────────────────────────────────────
local Conn = RunService.Heartbeat:Connect(function()
    if State.Stopped then
        return
    end
    local Now = os.clock()

    -- 推
    if CONFIG.Push.NoCooldown or CONFIG.Push.Auto then
        local Fn = FindPushFunction()
        if Fn then
            if CONFIG.Push.NoCooldown then
                pcall(function() debug.setupvalue(Fn, 3, -5000) end)
            end
            if CONFIG.Push.Auto and (Now - State.LastPush) >= CONFIG.Push.Interval then
                State.LastPush = Now
                pcall(Fn)
            end
        end
    end

    -- 重力枪
    if CONFIG.Grab.Enabled then
        if (Now - State.LastPatch) > 1 then
            State.LastPatch = Now
            PatchGravityGun()
        end
        TouchGravityTool()
    end

    -- ESP
    pcall(UpdateESP)
end)
State.Conns[#State.Conns + 1] = Conn

-- ── 出口 ─────────────────────────────────────────────
local Api = {
    Config = CONFIG,
    State = State,
    PushNow = DoPush,
    Stop = function()
        State.Stopped = true
        for _, C in ipairs(State.Conns) do
            pcall(function() C:Disconnect() end)
        end
        State.Conns = {}
        for Char in pairs(ESP_CACHE) do
            HideHighlight(Char)
        end
        for Char in pairs(ESP_ITEMS) do
            HideItem(Char)
        end
        if ESP_GUI then
            pcall(function() ESP_GUI:Destroy() end)
            ESP_GUI = nil
        end
        if Window then
            pcall(function() Window:Destroy() end)
            Window = nil
        end
        if getgenv().__BlindDanger == Api then
            getgenv().__BlindDanger = nil
        end
        print("[BlindDanger] 已停止")
    end,
}

getgenv().__BlindDanger = Api

print(string.format("[BlindDanger] 已加载 · 推=%s 抓=%s ESP=%s · Window=%s",
    tostring(CONFIG.Push.NoCooldown), tostring(CONFIG.Grab.Enabled), tostring(CONFIG.ESP.Enabled),
    tostring(Window ~= nil)))
