-- lost-frontline.luau  v1
-- 失落的前线（[2倍经验值] 失落的前线 · placeId 102871156420149）
-- 普通自瞄 + 静默自瞄 + 阵营 ESP（攻击方 attackers / 防守方 defenders）
-- 依赖 WindUI；重复执行会先卸掉上一版

-- ─────────────────────────────────────────────────────
-- 0. 清理上一版
-- ─────────────────────────────────────────────────────
if getgenv().__LF_cleanup then
    pcall(getgenv().__LF_cleanup)
    getgenv().__LF_cleanup = nil
end
pcall(function()
    local hui = gethui and gethui() or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "LF_UI" or g.Name == "WindUI" or string.find(g.Name, "^WindUI/") then
            g:Destroy()
        end
    end
end)
if getgenv().__LF_Window then
    pcall(function() getgenv().__LF_Window:Destroy() end)
    getgenv().__LF_Window = nil
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ─────────────────────────────────────────────────────
-- 1. 阵营读取（游戏自己的 team 模块）
-- ─────────────────────────────────────────────────────
local TEAM_MODULE = nil
pcall(function()
    local m = RS:FindFirstChild("llIlIIlIllIlllIlIIlIlIIlllIIIlllIlIllllIIllIlllIlllIlIllIlII")
    if m then TEAM_MODULE = require(m) end
end)
local MY_TEAM = nil
pcall(function()
    if TEAM_MODULE then MY_TEAM = TEAM_MODULE.getclient().team end
end)

local function teamOf(pl)
    if not TEAM_MODULE then return nil end
    local ok, entry = pcall(function() return TEAM_MODULE.getPlayer(pl) end)
    if ok and entry then return entry.team, entry.spawned end
    return nil
end

local TEAM_NAME = { attackers = "突击方", defenders = "防守方" }

-- ─────────────────────────────────────────────────────
-- 2. 配置
-- ─────────────────────────────────────────────────────
local CFG = {
    -- ESP
    ESP_Enabled = true,
    ESP_Enemy = true,
    ESP_Team = true,
    ESP_VisCheck = false,
    ESP_Wall = true,
    ESP_Name = true,
    ESP_Dist = true,
    ESP_Health = true,
    ESP_FillAlpha = 0.72,
    ESP_EnemyColor = Color3.fromRGB(255, 72, 72),
    ESP_TeamColor = Color3.fromRGB(66, 210, 120),
    ESP_VisibleColor = Color3.fromRGB(80, 170, 255),
    HP_Box = false,
    -- 自瞄
    AIM_Enabled = false,
    AIM_FOV = 220,
    AIM_Smooth = 0.22,
    AIM_Part = "Head",
    AIM_VisibleOnly = true,
    AIM_Key = "E",
    AIM_Hold = true,
    AIM_EnemyOnly = true,
    -- 静默
    SA_Enabled = false,
    SA_DrawFOV = true,
}
getgenv().__LF_CFG = CFG

-- ─────────────────────────────────────────────────────
-- 3. ESP
-- ─────────────────────────────────────────────────────
local ESP = {
    hl = {},      -- [player] = Highlight
    tag = {},     -- [player] = BillboardGui
    vis = {},     -- [player] = bool
}
getgenv().__LF_ESP = ESP

local espFolder = Instance.new("Folder")
espFolder.Name = "LF_ESP"
espFolder.Parent = game:GetService("CoreGui")

local oldHighlights = {}
for _, d in ipairs(workspace:GetDescendants()) do
    if d:IsA("Highlight") and d.Parent and d.Parent:IsA("Model") and Players:GetPlayerFromCharacter(d.Parent) then
        oldHighlights[d] = true
    end
end

local function clearEspFor(pl)
    if ESP.hl[pl] then ESP.hl[pl]:Destroy() ESP.hl[pl] = nil end
    if ESP.tag[pl] then ESP.tag[pl]:Destroy() ESP.tag[pl] = nil end
end

local visParams = RaycastParams.new()
visParams.FilterType = Enum.RaycastFilterType.Exclude
visParams.IgnoreWater = true

local function isVisible(ch, part)
    if not ch or not part then return false end
    local ignore = { ch }
    if LP.Character then table.insert(ignore, LP.Character) end
    visParams.FilterDescendantsInstances = ignore
    local origin = Camera.CFrame.Position
    local dir = part.Position - origin
    local res = workspace:Raycast(origin, dir, visParams)
    return res == nil
end

local function isEnemy(pl)
    local t = teamOf(pl)
    local mine = teamOf(LP) or MY_TEAM
    if t and mine then return t ~= mine end
    return true
end

local function squadLabel(pl)
    local t = teamOf(pl)
    return TEAM_NAME[t or ""] or (t or "未部署")
end

local function makeTag(ch)
    local head = ch:FindFirstChild("Head")
    if not head then return nil end
    local gui = Instance.new("BillboardGui")
    gui.Name = "LF_TAG"
    gui.Adornee = head
    gui.AlwaysOnTop = true
    gui.Size = UDim2.fromOffset(190, 62)
    gui.StudsOffset = Vector3.new(0, 1.05, 0)
    gui.Parent = head
    local text = Instance.new("TextLabel")
    text.Name = "Body"
    text.BackgroundTransparency = 1
    text.Size = UDim2.fromScale(1, 1)
    text.Font = Enum.Font.GothamMedium
    text.TextSize = 13
    text.TextStrokeTransparency = 0.35
    text.TextXAlignment = Enum.TextXAlignment.Center
    text.TextYAlignment = Enum.TextYAlignment.Bottom
    text.RichText = true
    text.Parent = gui
    return gui
end

local function stepEsp()
    local now = os.clock()
    for _, pl in ipairs(Players:GetPlayers()) do
        local show = CFG.ESP_Enabled and pl ~= LP
        local ch = pl.Character
        local role = nil
        if show then
            local tt, spawned = teamOf(pl)
            role = tt
            if pl.Team == LP.Team and role == nil and teamOf(LP) == nil then
                role = MY_TEAM
            end
            if role == nil then
                show = false -- 未部署 / 未分阵营
            elseif role == MY_TEAM then
                show = CFG.ESP_Team
            else
                show = CFG.ESP_Enemy
            end
        end
        if show and ch then
            local head = ch:FindFirstChild("Head")
            local hrp = ch:FindFirstChild("HumanoidRootPart")
            local hum = ch:FindFirstChildOfClass("Humanoid")
            if head and hrp and hum and hum.Health > 0 then
                -- 可见性
                local visible = isVisible(ch, head)
                ESP.vis[pl] = visible
                local seen = (not CFG.ESP_VisCheck) or visible
                if not seen then
                    show = false
                end
            else
                show = false
            end
        else
            show = false
        end

        if not show then
            if ESP.hl[pl] then ESP.hl[pl].Enabled = false end
            if ESP.tag[pl] then ESP.tag[pl].Enabled = false end
        else
            local enemy = isEnemy(pl)
            local baseColor = enemy and CFG.ESP_EnemyColor or CFG.ESP_TeamColor
            local col = baseColor
            if ESP.vis[pl] and CFG.ESP_VisCheck then
                col = CFG.ESP_VisibleColor
            end
            local hl = ESP.hl[pl]
            if not hl then
                hl = Instance.new("Highlight")
                hl.Name = "LF_HL"
                hl.Parent = espFolder
                hl.DepthMode = CFG.ESP_Wall and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
                ESP.hl[pl] = hl
            end
            hl.Adornee = ch
            hl.Enabled = true
            hl.FillColor = col
            hl.OutlineColor = col
            hl.FillTransparency = CFG.ESP_FillAlpha

            local tag = ESP.tag[pl]
            if not tag and CFG.ESP_Name then
                tag = makeTag(ch)
                ESP.tag[pl] = tag
            end
            if tag then
                tag.Enabled = CFG.ESP_Name
                local body = tag:FindFirstChild("Body")
                if body then
                    local dist = 0
                    local hrp = ch:FindFirstChild("HumanoidRootPart")
                    if hrp then dist = (hrp.Position - Camera.CFrame.Position).Magnitude end
                    local hum = ch:FindFirstChildOfClass("Humanoid")
                    local parts = {}
                    parts[#parts + 1] = string.format(
                        '<font color="#%s">%s</font>',
                        enemy and "ff6a6a" or "6dffa8",
                        pl.Name
                    )
                    if CFG.ESP_Dist then
                        parts[#parts + 1] = string.format('<font color="#c9d1d9"> %dm</font>', math.floor(dist))
                    end
                    if CFG.ESP_Health and hum then
                        parts[#parts + 1] = string.format(
                            '<font color="#ffd166"> %d%%</font>',
                            math.floor(hum.Health / math.max(hum.MaxHealth, 1) * 100)
                        )
                    end
                    if ESP.vis[pl] then
                        parts[#parts + 1] = '<font color="#6fb8ff"> ●</font>'
                    end
                    body.Text = table.concat(parts)
                end
            end
        end
    end
    -- 清理离场玩家
    for pl in pairs(ESP.hl) do
        if not pl.Parent then clearEspFor(pl) end
    end
    for pl in pairs(ESP.tag) do
        if not pl.Parent then clearEspFor(pl) end
    end
end

-- ─────────────────────────────────────────────────────
-- 4. 自瞄
-- ─────────────────────────────────────────────────────
local aimTarget = nil
local aimKeyDown = false

local fovCircle = nil
pcall(function()
    fovCircle = Drawing.new("Circle")
    fovCircle.Thickness = 1.5
    fovCircle.Color = Color3.fromRGB(120, 200, 255)
    fovCircle.Transparency = 0.55
    fovCircle.NumSides = 60
    fovCircle.Filled = false
    fovCircle.Visible = false
end)

local function screenPos(worldPos)
    local sp, onScreen = Camera:WorldToViewportPoint(worldPos)
    return Vector2.new(sp.X, sp.Y), onScreen and sp.Z > 0
end

local function getPart(ch, kind)
    if kind == "Head" then
        return ch:FindFirstChild("Head")
    elseif kind == "Root" then
        return ch:FindFirstChild("HumanoidRootPart")
    else
        return ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart")
    end
end

local function findTarget(onlyEnemy, visibleOnly)
    local best, bestScore = nil, math.huge
    local center = Camera.ViewportSize / 2
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP then
            local ch = pl.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if ch and hum and hum.Health > 0 then
                local okTeam = (not onlyEnemy) or isEnemy(pl)
                if okTeam then
                    local part = getPart(ch, CFG.AIM_Part)
                    if part then
                        local sp, onScreen = screenPos(part.Position)
                        if onScreen then
                            local d = (sp - center).Magnitude
                            if d <= CFG.AIM_FOV and d < bestScore then
                                if (not visibleOnly) or isVisible(ch, part) then
                                    best, bestScore = pl, d
                                    aimTarget = { pl = pl, part = part }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function aimStep(dt)
    if fovCircle then
        fovCircle.Position = Camera.ViewportSize / 2
        fovCircle.Radius = CFG.AIM_FOV
        fovCircle.Visible = CFG.SA_DrawFOV and (CFG.AIM_Enabled or CFG.SA_Enabled)
    end
    if not CFG.AIM_Enabled then aimTarget = nil return end
    if CFG.AIM_Hold and not aimKeyDown then aimTarget = nil return end
    findTarget(CFG.AIM_EnemyOnly, CFG.AIM_VisibleOnly)
    if not aimTarget or not aimTarget.part or not aimTarget.part.Parent then return end
    local goal = CFrame.new(Camera.CFrame.Position, aimTarget.part.Position)
    local alpha = math.clamp(1 - CFG.AIM_Smooth, 0.05, 1)
    if alpha >= 0.98 then
        Camera.CFrame = goal
    else
        Camera.CFrame = Camera.CFrame:Lerp(goal, alpha)
    end
end

-- ─────────────────────────────────────────────────────
-- 5. 静默自瞄（Raycast 重定向）
-- ─────────────────────────────────────────────────────
local silentTarget = nil
local hooked = false
local origNamecall = nil

local function silentInstall()
    if hooked then return end
    hooked = true
    origNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if CFG.SA_Enabled and method == "Raycast" and rawequal(self, workspace) then
            local origin, direction, params = ...
            if typeof(origin) == "Vector3" and typeof(direction) == "Vector3"
                and silentTarget and silentTarget.Parent then
                local dist = (silentTarget.Position - origin).Magnitude
                local nearCam = (origin - Camera.CFrame.Position).Magnitude < 12
                local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
                local nearChar = root and (origin - root.Position).Magnitude < 12
                local looking = direction.Unit:Dot(Camera.CFrame.LookVector) > 0.5
                if dist > 8 and dist < 600 and (nearCam or nearChar) and looking then
                    return origNamecall(self, origin, silentTarget.Position - origin, params)
                end
            end
        end
        return origNamecall(self, ...)
    end)
end

local function silentRemove()
    if hooked and origNamecall then
        pcall(function() restorefunction(origNamecall) end)
        origNamecall = nil
    end
    hooked = false
end

-- ─────────────────────────────────────────────────────
-- 6. 主循环
-- ─────────────────────────────────────────────────────
local accum = 0
local conns = {}
conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
    accum = accum + dt
    local ok, err = pcall(function()
        if CFG.AIM_Enabled and (not CFG.AIM_Hold or aimKeyDown) then
            aimStep(dt)
        elseif fovCircle then
            fovCircle.Position = Camera.ViewportSize / 2
            fovCircle.Radius = CFG.AIM_FOV
            fovCircle.Visible = CFG.SA_DrawFOV and (CFG.AIM_Enabled or CFG.SA_Enabled)
        end
        if CFG.SA_Enabled then
            local t = nil
            if aimTarget and aimTarget.part and aimTarget.part.Parent then
                t = aimTarget.part
            else
                findTarget(true, true)
                if aimTarget and aimTarget.part and aimTarget.part.Parent then
                    t = aimTarget.part
                end
            end
            silentTarget = t
        else
            silentTarget = nil
        end
        if accum >= 0.12 then
            accum = 0
            stepEsp()
        end
    end)
    if not ok and not getgenv().__LF_loopErr then
        getgenv().__LF_loopErr = err
        warn("[LF] 主循环报错: " .. tostring(err))
    end
end)

conns[#conns + 1] = UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode[CFG.AIM_Key] then
        aimKeyDown = true
    end
end)
conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode[CFG.AIM_Key] then
        aimKeyDown = false
    end
end)

-- ─────────────────────────────────────────────────────
-- 7. UI
-- ─────────────────────────────────────────────────────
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
        warn("[LF] WindUI 加载失败: " .. tostring(lib))
    end
end

local Window
if WindUI then
    Window = WindUI:CreateWindow({
        Title = "失落的前线 · LF",
        Icon = "crosshair",
        Folder = "LostFrontline",
        Size = UDim2.fromOffset(520, 430),
        Theme = "Dark",
        Transparent = true,
        SideBarWidth = 118,
        HideSearchBar = true,
        OpenButton = {
            Title = "LF",
            Enabled = true,
            Draggable = true,
            Scale = 0.6,
            CornerRadius = UDim.new(1, 0),
        },
    })
    getgenv().__LF_Window = Window

    -- 自瞄页
    local aimTab = Window:Tab({ Title = "自瞄", Icon = "crosshair" })
    local aimSec = aimTab:Section({ Title = "普通自瞄" })
    aimSec:Toggle({
        Title = "启用自瞄",
        Desc = "相机锁定目标",
        Value = CFG.AIM_Enabled,
        Flag = "AimOn",
        Callback = function(v) CFG.AIM_Enabled = v end,
    })
    aimSec:Slider({
        Title = "FOV 半径",
        Desc = "像素，圈内才锁",
        Step = 5, IsTextbox = true,
        Value = { Min = 20, Max = 800, Default = CFG.AIM_FOV },
        Callback = function(v) CFG.AIM_FOV = v end,
    })
    aimSec:Slider({
        Title = "平滑",
        Desc = "0=瞬间锁 1=很慢",
        Step = 0.01, IsTextbox = true,
        Value = { Min = 0, Max = 0.95, Default = CFG.AIM_Smooth },
        Callback = function(v) CFG.AIM_Smooth = v end,
    })
    aimSec:Dropdown({
        Title = "锁定部位",
        Values = { "Head", "Root" },
        Value = CFG.AIM_Part,
        Flag = "AimPart",
        Callback = function(v) CFG.AIM_Part = v end,
    })
    aimSec:Keybind({
        Title = "自瞄按键",
        Value = CFG.AIM_Key,
        Callback = function(k) CFG.AIM_Key = k end,
    })
    aimSec:Toggle({
        Title = "仅敌方",
        Value = CFG.AIM_EnemyOnly,
        Callback = function(v) CFG.AIM_EnemyOnly = v end,
    })
    aimSec:Toggle({
        Title = "仅可见",
        Desc = "被墙挡住的不锁",
        Value = CFG.AIM_VisibleOnly,
        Callback = function(v) CFG.AIM_VisibleOnly = v end,
    })

    local saSec = aimTab:Section({ Title = "静默自瞄" })
    saSec:Toggle({
        Title = "启用静默",
        Desc = "重定向射击射线，镜头不动",
        Value = CFG.SA_Enabled,
        Flag = "SilentOn",
        Callback = function(v)
            CFG.SA_Enabled = v
            if v then silentInstall() else silentRemove() end
        end,
    })
    saSec:Paragraph({
        Title = "原理",
        Desc = "拦截 workspace:Raycast：只改从相机/角色附近、朝镜头前方发射的长射线，命中点换成当前锁定的头。镜头完全不动。",
    })

    -- ESP 页
    local espTab = Window:Tab({ Title = "ESP", Icon = "eye" })
    local espSec = espTab:Section({ Title = "总开关" })
    espSec:Toggle({
        Title = "启用 ESP",
        Value = CFG.ESP_Enabled,
        Flag = "EspOn",
        Callback = function(v) CFG.ESP_Enabled = v end,
    })
    espSec:Toggle({
        Title = "显示敌人",
        Value = CFG.ESP_Enemy,
        Callback = function(v) CFG.ESP_Enemy = v end,
    })
    espSec:Toggle({
        Title = "显示队友",
        Value = CFG.ESP_Team,
        Callback = function(v) CFG.ESP_Team = v end,
    })
    espSec:Toggle({
        Title = "可见检查",
        Desc = "挡住的不画（或变蓝）",
        Value = CFG.ESP_VisCheck,
        Callback = function(v) CFG.ESP_VisCheck = v end,
    })
    espSec:Toggle({
        Title = "穿透高亮",
        Desc = "隔墙也能看到轮廓",
        Value = CFG.ESP_Wall,
        Callback = function(v)
            CFG.ESP_Wall = v
            for _, hl in pairs(ESP.hl) do
                hl.DepthMode = v and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
            end
        end,
    })
    espSec:Slider({
        Title = "填充不透明度",
        Step = 0.05, IsTextbox = true,
        Value = { Min = 0, Max = 1, Default = CFG.ESP_FillAlpha },
        Callback = function(v) CFG.ESP_FillAlpha = v end,
    })
    espSec:Toggle({ Title = "显示名称", Value = CFG.ESP_Name, Callback = function(v) CFG.ESP_Name = v end })
    espSec:Toggle({ Title = "显示距离", Value = CFG.ESP_Dist, Callback = function(v) CFG.ESP_Dist = v end })
    espSec:Toggle({ Title = "显示血量", Value = CFG.ESP_Health, Callback = function(v) CFG.ESP_Health = v end })
    espSec:Toggle({ Title = "仅可见目标", Value = CFG.ESP_VisCheck, Callback = function(v) CFG.ESP_VisCheck = v end })

    -- 设置页
    local setTab = Window:Tab({ Title = "设置", Icon = "sliders" })
    setTab:Paragraph({ Title = "阵营", Desc = "从游戏 team 模块读取：attackers 突击方 / defenders 防守方。红=敌方，绿=队友，蓝=可见。" })
    setTab:Button({
        Title = "卸载脚本",
        Icon = "trash-2",
        Callback = function()
            if getgenv().__LF_cleanup then getgenv().__LF_cleanup() end
        end,
    })
end

-- ─────────────────────────────────────────────────────
-- 8. 清理函数
-- ─────────────────────────────────────────────────────
getgenv().__LF_cleanup = function()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    silentRemove()
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    for pl in pairs(ESP.hl) do clearEspFor(pl) end
    pcall(function() espFolder:Destroy() end)
    ESP.hl = {}
    ESP.tag = {}
    if Window then pcall(function() Window:Destroy() end) end
    getgenv().__LF_Window = nil
end

print("[LF] 已加载 · 阵营读取=" .. tostring(TEAM_MODULE ~= nil) ..
    " · 我方=" .. tostring(MY_TEAM) .. " · ESP=" .. tostring(CFG.ESP_Enabled))
