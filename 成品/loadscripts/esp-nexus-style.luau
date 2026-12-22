-- esp-nexus-style.luau  v1
-- Nexus Pro 风格的 ESP 视觉层：只画，不瞄准、不改射线、不发包。
--
-- 数值全部抄自 dumps/2026-12-12-pastebin/NexusPro.decoded.luau：
--   Highlight：蓝 = 看得见（打得到），红 = 被挡（打不到），白 = 队友，DepthMode 穿墙
--   名牌：近黑底 (#050506) 7px 圆角 + 1px 同色描边，GothamBold 12，头顶 3 格
--   FOV 圈：Frame + UICorner(1,0) 画圆，2px 描边
--   HUD：荧光绿 (120,255,120) 13px 小字，左上角竖排
--
-- 用法（加载：MCP 里 execute-file 传绝对路径，或执行器里直接粘贴运行）：
--   local esp = getgenv().__NexusEsp      -- 脚本自己会 start()
--   esp.set{ fovRadius = 200, friendEsp = true, tagSuffix = false }
--   esp.setTarget(part)                   -- 可选：屏幕目标点
--   esp.destroy()                         -- 卸载
--
-- 和原版不同的地方（有意为之）：
--   1. 20Hz 刷新，不再每帧给每个玩家打 Raycast（原版 600 次/秒）
--   2. 可见性结果缓存 0.15 秒
--   3. 缺角色 / 玩家退出时自动清掉实例，不靠 CharacterAdded
--   4. 卸载走 unbind + 全量销毁，能重复加载

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

if getgenv().__NexusEsp and type(getgenv().__NexusEsp.destroy) == "function" then
    pcall(getgenv().__NexusEsp.destroy)
end

local COLORS = {
    enemyVisible = Color3.fromRGB(52, 152, 255),
    enemyBlocked = Color3.fromRGB(255, 45, 72),
    friend = Color3.fromRGB(245, 245, 245),
    outlineEnemy = Color3.fromRGB(255, 255, 255),
    outlineFriend = Color3.fromRGB(170, 170, 170),
    hud = Color3.fromRGB(120, 255, 120),
    fovOn = Color3.fromRGB(255, 45, 72),
    fovOff = Color3.fromRGB(235, 235, 235),
}

local CFG = {
    enabled = true,
    tick = 20,
    maxDist = 800,
    teamCheck = true,
    showLos = true,

    enemyEsp = true,
    friendEsp = false,
    nameTags = true,
    hud = true,
    showFov = true,
    fovRadius = 150,

    tagPrefix = "",      -- 名牌前缀，比如 "[BZ] "
    tagSuffix = true,    -- 后缀 "HP 100"
}

local highlights = {}   -- [Player] = Highlight
local tags = {}         -- [Player] = BillboardGui
local losCache = {}     -- [Player] = { t, v }
local visStore = {}     -- [Player] = 上一次的可见性（给 HUD 计数用）
local hudLabels = {}
local overlay, fovCircle, marker
local markerPart = nil
local bound = false
local lastTick = 0

-- ---------- 小工具 ----------

local function safeDestroy(obj)
    if obj and obj.Parent then
        pcall(function() obj:Destroy() end)
    end
end

local function charOf(plr)
    return plr.Character
end

local function humOf(plr)
    local c = plr.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function rootOf(plr)
    local c = plr.Character
    if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart
end

local function isEnemy(plr)
    if plr == LP then return false end
    if not CFG.teamCheck then return true end
    if LP.Team ~= nil and plr.Team ~= nil then
        return LP.Team ~= plr.Team
    end
    return true
end

local function overlayGui()
    if overlay and overlay.Parent then return overlay end
    local g = Instance.new("ScreenGui")
    g.Name = "NexusEspOverlay"
    g.ResetOnSpawn = false
    g.IgnoreGuiInset = true
    g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    g.Parent = PG
    overlay = g
    return g
end

-- 看得见？缓存 0.15 秒，避免每帧射线
local function isVisible(plr, part)
    if not CFG.showLos then return true end
    local now = os.clock()
    local c = losCache[plr]
    if c and (now - c.t) < 0.15 then return c.v end

    local v = false
    local cam = workspace.CurrentCamera
    if cam and part and part.Parent then
        local ok, res = pcall(function()
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            local ignores = { cam }
            if LP.Character then table.insert(ignores, LP.Character) end
            params.FilterDescendantsInstances = ignores
            params.IgnoreWater = true
            return workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, params)
        end)
        if ok then
            v = (res == nil) or res.Instance:IsDescendantOf(part.Parent)
        end
    end
    losCache[plr] = { t = now, v = v }
    return v
end

local function clearPlayer(plr)
    safeDestroy(highlights[plr])
    highlights[plr] = nil
    safeDestroy(tags[plr])
    tags[plr] = nil
    losCache[plr] = nil
    visStore[plr] = nil
end

local function distTo(plr)
    local a, b = rootOf(LP), rootOf(plr)
    if a and b then return (a.Position - b.Position).Magnitude end
    return 0
end

-- ---------- 单玩家 ----------

local function updatePlayer(plr)
    local c = charOf(plr)
    local h = humOf(plr)
    local enemy = isEnemy(plr)
    local want = CFG.enabled and c and h and h.Health > 0
        and distTo(plr) <= CFG.maxDist
        and ((enemy and CFG.enemyEsp) or ((not enemy) and CFG.friendEsp))

    local head = c and c:FindFirstChild("Head")
    local visPart = head or (c and (c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")))
    local vis = want and visPart and isVisible(plr, visPart) or false
    visStore[plr] = vis

    local fill = enemy and (vis and COLORS.enemyVisible or COLORS.enemyBlocked) or COLORS.friend
    local outline = enemy and COLORS.outlineEnemy or COLORS.outlineFriend

    -- Highlight
    if want then
        if not highlights[plr] or highlights[plr].Parent ~= c then
            safeDestroy(highlights[plr])
            local hi = Instance.new("Highlight")
            hi.Name = "NexusEspHighlight"
            hi.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hi.OutlineTransparency = 0
            hi.Parent = c
            highlights[plr] = hi
        end
        local hi = highlights[plr]
        hi.FillColor = fill
        hi.OutlineColor = outline
        hi.FillTransparency = enemy and 0.62 or 0.84
    else
        safeDestroy(highlights[plr])
        highlights[plr] = nil
    end

    -- 名牌
    if want and CFG.nameTags and head then
        if not tags[plr] or tags[plr].Parent ~= head then
            safeDestroy(tags[plr])
            local bill = Instance.new("BillboardGui")
            bill.Name = "NexusEspTag"
            bill.Adornee = head
            bill.AlwaysOnTop = true
            bill.StudsOffset = Vector3.new(0, 3, 0)
            bill.Size = UDim2.fromOffset(190, 34)
            bill.Parent = head

            local text = Instance.new("TextLabel")
            text.Name = "Text"
            text.Size = UDim2.fromScale(1, 1)
            text.BackgroundColor3 = Color3.fromRGB(5, 5, 6)
            text.BackgroundTransparency = 0.08
            text.BorderSizePixel = 0
            text.Font = Enum.Font.GothamBold
            text.TextSize = 12
            text.Parent = bill

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 7)
            corner.Parent = text

            local stroke = Instance.new("UIStroke")
            stroke.Name = "Stroke"
            stroke.Transparency = 0.38
            stroke.Thickness = 1
            stroke.Parent = text

            tags[plr] = bill
        end

        local tag = tags[plr]
        local text = tag and tag:FindFirstChild("Text")
        if text then
            local prefix = enemy and (vis and "可见  " or "遮挡  ") or "队友  "
            local hp = CFG.tagSuffix and ("  HP " .. tostring(math.floor(h.Health))) or ""
            text.TextColor3 = fill
            text.Text = prefix .. CFG.tagPrefix .. plr.Name .. hp
            local stroke = text:FindFirstChild("Stroke")
            if stroke then stroke.Color = fill end
        end
    else
        safeDestroy(tags[plr])
        tags[plr] = nil
    end
end

-- ---------- 覆盖层元素 ----------

local function updateFov()
    local g = overlayGui()
    if not (CFG.enabled and CFG.showFov) then
        safeDestroy(fovCircle)
        fovCircle = nil
        return
    end
    local r = CFG.fovRadius
    if not fovCircle or not fovCircle.Parent then
        local f = Instance.new("Frame")
        f.Name = "NexusFovCircle"
        f.BackgroundTransparency = 1
        f.BorderSizePixel = 0
        f.ZIndex = 90
        f.Parent = g

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = f

        local stroke = Instance.new("UIStroke")
        stroke.Name = "Stroke"
        stroke.Thickness = 2
        stroke.Parent = f

        fovCircle = f
    end
    fovCircle.Size = UDim2.fromOffset(r * 2, r * 2)
    fovCircle.Position = UDim2.new(0.5, -r, 0.5, -r)

    local stroke = fovCircle:FindFirstChild("Stroke")
    if stroke then
        stroke.Color = CFG.enabled and COLORS.fovOn or COLORS.fovOff
        stroke.Transparency = CFG.enabled and 0.08 or 0.46
    end
end

local function updateMarker()
    local g = overlayGui()
    local cam = workspace.CurrentCamera
    if not (CFG.enabled and markerPart and markerPart.Parent and cam) then
        safeDestroy(marker)
        marker = nil
        return
    end
    local pos, onScreen = cam:WorldToViewportPoint(markerPart.Position)
    if not onScreen or pos.Z <= 0 then
        safeDestroy(marker)
        marker = nil
        return
    end
    if not marker or not marker.Parent then
        local m = Instance.new("Frame")
        m.Name = "NexusTargetMarker"
        m.Size = UDim2.fromOffset(10, 10)
        m.AnchorPoint = Vector2.new(0.5, 0.5)
        m.BackgroundColor3 = COLORS.enemyBlocked
        m.BorderSizePixel = 0
        m.ZIndex = 95
        m.Parent = g

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = m

        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(255, 255, 255)
        stroke.Transparency = 0.08
        stroke.Thickness = 1
        stroke.Parent = m

        marker = m
    end
    marker.Position = UDim2.fromOffset(pos.X, pos.Y)
end

local function updateHud(counts)
    local g = overlayGui()
    if not (CFG.enabled and CFG.hud) then
        for _, l in ipairs(hudLabels) do safeDestroy(l) end
        table.clear(hudLabels)
        return
    end

    local lines = {
        string.format("敌人 %d / 可见 %d", counts.enemy, counts.visible),
        string.format("队友 %d", counts.friend),
        string.format("FOV %d", CFG.fovRadius),
    }

    while #hudLabels < #lines do
        local lbl = Instance.new("TextLabel")
        lbl.Name = "NexusHud"
        lbl.BackgroundTransparency = 1
        lbl.TextColor3 = COLORS.hud
        lbl.TextSize = 13
        lbl.Font = Enum.Font.GothamBold
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Size = UDim2.fromOffset(180, 18)
        lbl.Parent = g
        table.insert(hudLabels, lbl)
    end
    for i = #hudLabels, #lines + 1, -1 do
        safeDestroy(hudLabels[i])
        table.remove(hudLabels, i)
    end
    for i, text in ipairs(lines) do
        local lbl = hudLabels[i]
        if lbl then
            lbl.Text = text
            lbl.Position = UDim2.fromOffset(8, 8 + (i - 1) * 19)
            lbl.Visible = true
        end
    end
end

-- ---------- 主循环 ----------

local function step()
    local now = os.clock()
    if now - lastTick < 1 / CFG.tick then return end
    lastTick = now

    local counts = { enemy = 0, visible = 0, friend = 0 }

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local ok = pcall(updatePlayer, plr)
            if not ok then
                clearPlayer(plr)
            end
            if highlights[plr] then
                if isEnemy(plr) then
                    counts.enemy = counts.enemy + 1
                    if visStore[plr] then counts.visible = counts.visible + 1 end
                else
                    counts.friend = counts.friend + 1
                end
            end
        end
    end

    -- 已退出 / 已清空的玩家
    for plr in pairs(highlights) do
        if not plr.Parent or not plr.Character then clearPlayer(plr) end
    end
    for plr in pairs(tags) do
        if not plr.Parent then clearPlayer(plr) end
    end

    updateFov()
    updateMarker()
    updateHud(counts)
end

-- ---------- 对外 API ----------

local api = {}

function api.set(t)
    if type(t) ~= "table" then return end
    for k, v in pairs(t) do
        if CFG[k] ~= nil then CFG[k] = v end
    end
    if CFG.fovRadius then CFG.fovRadius = math.max(20, CFG.fovRadius) end
    if CFG.tick then CFG.tick = math.clamp(CFG.tick, 1, 60) end
end

function api.config()
    return CFG
end

function api.setTarget(part)
    markerPart = part
end

function api.start()
    if bound then return end
    bound = true
    overlayGui()
    RunService:BindToRenderStep("NexusEspStep", Enum.RenderPriority.Camera.Value + 1, function()
        pcall(step)
    end)
end

function api.stop()
    if not bound then return end
    bound = false
    pcall(function()
        RunService:UnbindFromRenderStep("NexusEspStep")
    end)
end

function api.destroy()
    api.stop()
    for plr in pairs(highlights) do clearPlayer(plr) end
    table.clear(highlights)
    table.clear(tags)
    table.clear(losCache)
    table.clear(visStore)
    for _, l in ipairs(hudLabels) do safeDestroy(l) end
    table.clear(hudLabels)
    safeDestroy(fovCircle)
    fovCircle = nil
    safeDestroy(marker)
    marker = nil
    safeDestroy(overlay)
    overlay = nil
    if getgenv().__NexusEsp == api then
        getgenv().__NexusEsp = nil
    end
end

getgenv().__NexusEsp = api
api.start()

return api
