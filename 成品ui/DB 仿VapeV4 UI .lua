--依旧AI加注释 因为我懒
--os:其实我连代码都是AI写的
--如果想让我做UI库的话就跟我说
if not game:IsLoaded() then game.Loaded:Wait() end

--[[
    DB UI 主入口
    作者改这里之前先看清楚：整个界面都是代码里拼出来的，没有用外部资源
    改颜色统一去下面的 C 表，改字体看 FONT / FONT_MED / FONT_BOLD
]]

-- 服务先拿好，后面到处都要用
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TextService = game:GetService("TextService")
local CoreGui = game:GetService("CoreGui")

local LP = Players.LocalPlayer

local IconsV2
do
    local ok, res = pcall(function()
        return loadstring(game:HttpGetAsync("https://raw.githubusercontent.com/Footagesus/Icons/main/Main-v2.lua"))()--这里有很多图标大概有7000多
    end)
    if ok and res then
        IconsV2 = res
        pcall(function() IconsV2.SetIconsType("lucide") end)
    end
end

local iconCache = {}
local function getIcon(name)
    if not name or type(name) ~= "string" then return nil end
    local clean = name:match("^lucide:(.+)$") or name
    if iconCache[clean] ~= nil then return iconCache[clean] or nil end
    if not IconsV2 then iconCache[clean] = false return nil end
    local ok, asset = pcall(function() return IconsV2.GetIcon(clean) end)
    if not ok or not asset then iconCache[clean] = false return nil end
    iconCache[clean] = asset
    return asset
end

-- 图标统一走这里，找不到图标资源就退化成一个小方块，不至于报错
local function applyIcon(img, name, color)
    local asset = getIcon(name)
    if not asset then return false end
    img.ImageColor3 = color or Color3.fromRGB(255, 255, 255)
    if type(asset) == "string" then
        img.Image = asset
        return true
    elseif type(asset) == "table" then
        local url = asset.Url or (asset.Id and ("rbxassetid://" .. asset.Id))
        if not url or url == "" then return false end
        img.Image = url
        if asset.ImageRectOffset then img.ImageRectOffset = asset.ImageRectOffset end
        if asset.ImageRectSize then img.ImageRectSize = asset.ImageRectSize end
        return true
    end
    return false
end

-- ===== 配色表 =====
-- 想换整套皮肤只改这里就行，别去下面一个个找 Color3
local C = {
    bg = Color3.fromRGB(10, 10, 10),
    panel = Color3.fromRGB(16, 16, 16),
    header = Color3.fromRGB(24, 24, 24),
    row = Color3.fromRGB(18, 18, 18),
    sub = Color3.fromRGB(12, 12, 12),
    border = Color3.fromRGB(44, 44, 44),
    borderBright = Color3.fromRGB(120, 120, 120),
    text = Color3.fromRGB(238, 238, 238),
    dim = Color3.fromRGB(145, 145, 145),
    dark = Color3.fromRGB(95, 95, 95),
    active = Color3.fromRGB(240, 240, 240),
    activeText = Color3.fromRGB(10, 10, 10),
    white = Color3.fromRGB(255, 255, 255),
    yellow = Color3.fromRGB(255, 204, 51),
}

local FONT = Enum.Font.Gotham
local FONT_MED = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold

-- 造实例的小工具，省得每次都写 Instance.new 再一个个赋属性
-- 传一个表进去，键名就是属性名，父级用括号里的第二个参数
local function make(cls, props, parent)
    local o = Instance.new(cls)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

-- 给控件描边，透明度单独给，方便做那种若隐若现的边框
local function stroke(obj, col, thick, trans)
    local s = Instance.new("UIStroke")
    s.Color = col or C.border
    s.Thickness = thick or 1
    s.Transparency = trans or 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = obj
    return s
end

-- 给数字补位，做时间显示用的
local function pad(obj, t, b, l, r)
    local p = Instance.new("UIPadding")
    p.PaddingTop = UDim.new(0, t or 0)
    p.PaddingBottom = UDim.new(0, b or 0)
    p.PaddingLeft = UDim.new(0, l or 0)
    p.PaddingRight = UDim.new(0, r or 0)
    p.Parent = obj
    return p
end

-- 粗略估算一段文字要多宽，用来动态排搜索结果
local function textWidth(text, size, font)
    local ok, v = pcall(function()
        return TextService:GetTextSize(tostring(text), size, font or FONT_MED, Vector2.new(3000, 100))
    end)
    if ok and v then return math.ceil(v.X) end
    return #tostring(text) * math.ceil(size * 0.62)
end

local THEME_A = Color3.fromRGB(255, 255, 255)
local THEME_B = Color3.fromRGB(165, 165, 165)
local THEME_C = Color3.fromRGB(55, 55, 55)
local colorBars = {}
local themeClock = 0

local function themeSeq(t)
    t = (t or 0) % 3
    local seg = math.floor(t)
    local k = t - seg
    k = k * k * (3 - 2 * k)
    local a, b, c
    if seg == 0 then
        a = THEME_A:Lerp(THEME_B, k)
        b = THEME_B:Lerp(THEME_C, k)
        c = THEME_C:Lerp(THEME_A, k)
    elseif seg == 1 then
        a = THEME_B:Lerp(THEME_C, k)
        b = THEME_C:Lerp(THEME_A, k)
        c = THEME_A:Lerp(THEME_B, k)
    else
        a = THEME_C:Lerp(THEME_A, k)
        b = THEME_A:Lerp(THEME_B, k)
        c = THEME_B:Lerp(THEME_C, k)
    end
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, a),
        ColorSequenceKeypoint.new(0.5, b),
        ColorSequenceKeypoint.new(1, c),
    })
end

-- 侧边那种两三像素的彩色竖条，用来区分不同模块
local function addColorBar(bar)
    local grad = Instance.new("UIGradient")
    grad.Color = themeSeq(math.random() * 3)
    grad.Rotation = 90
    grad.Parent = bar
    table.insert(colorBars, {
        grad = grad,
        phase = math.random() * 10,
        speed = 0.12 + math.random() * 0.18,
    })
    return grad
end

RunService.RenderStepped:Connect(function(dt)
    themeClock += dt
    for i = #colorBars, 1, -1 do
        local item = colorBars[i]
        if item.grad and item.grad.Parent then
            item.grad.Color = themeSeq((themeClock * item.speed + item.phase) % 3)
        else
            table.remove(colorBars, i)
        end
    end
end)

local BlurFX = make("BlurEffect", {
    Name = "VapeBlurFX",
    Size = 0,
    Enabled = false,
}, Lighting)

local SaturationFX = make("ColorCorrectionEffect", {
    Name = "VapeSaturationFX",
    Saturation = 0.35,
    Contrast = 0.06,
    Enabled = false,
}, Lighting)

local guiParent = nil
if type(gethui) == "function" then
    local ok, res = pcall(gethui)
    if ok and res then guiParent = res end
end
if not guiParent then
    local ok, res = pcall(function() return CoreGui end)
    if ok and res then guiParent = res end
end
if not guiParent then
    guiParent = LP:WaitForChild("PlayerGui")
end

local Screen = make("ScreenGui", {
    Name = "VapeMonoStandalone",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 2147483647,
}, nil)
if type(protectgui) == "function" then pcall(protectgui, Screen) end
local okParent = pcall(function() Screen.Parent = guiParent end)
if not okParent then
    Screen.Parent = LP:WaitForChild("PlayerGui")
end

local Root = make("Frame", {
    Name = "Root",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Active = false,
    ZIndex = 0,
}, Screen)

local DimOverlay = make("Frame", {
    Name = "DimOverlay",
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(0, 0, 0),
    BackgroundTransparency = 0.45,
    BorderSizePixel = 0,
    Active = false,
    Visible = false,
    ZIndex = 1,
}, Root)

local MASTER_VOLUME = 2.0
local SOUND_CLICK = { id = 876939830, pitch = 0.80, volume = 0.60 }
local SOUND_ON = { id = 8920918251, pitch = 1.10, volume = 0.55 }
local SOUND_OFF = { id = 8920918251, pitch = 1.60, volume = 0.45 }
local SOUND_TOAST = { id = 9114302479, pitch = 1.05, volume = 0.50 }

-- 音效播放，音量很小，只是给点击一点反馈
local function playSound(def)
    local s = Instance.new("Sound")
    s.SoundId = "rbxassetid://" .. tostring(def.id)
    s.Volume = (def.volume or 0.6) * MASTER_VOLUME
    s.PlaybackSpeed = def.pitch or 1
    s.Parent = SoundService
    s:Play()
    task.delay(4, function()
        if s then s:Destroy() end
    end)
end

local function playClickSound() playSound(SOUND_CLICK) end
local function playToggleSound(on) playSound(on and SOUND_ON or SOUND_OFF) end
local function playToastSound() playSound(SOUND_TOAST) end

-- 所有按钮挂上点击音效，用属性标记防止重复挂
local function hookButton(btn)
    if not btn:IsA("TextButton") and not btn:IsA("ImageButton") then return end
    if btn:GetAttribute("SoundHooked") then return end
    btn:SetAttribute("SoundHooked", true)
    btn.Activated:Connect(playClickSound)
end

local toasts = {}
local TOAST_X = -12
local TOAST_GAP = 32

-- 重新排一遍提示条的位置，保证它们不会叠在一起
local function layoutToasts()
    for i, toast in ipairs(toasts) do
        local targetY = -16 - (i - 1) * TOAST_GAP
        TweenService:Create(
            toast,
            TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.new(1, TOAST_X, 1, targetY) }
        ):Play()
    end
end

-- 右下角提示条，新的会往上顶，旧的往下排
local function showToast(text)
    playToastSound()
    local toast = make("Frame", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, 180, 1, -14),
        Size = UDim2.fromOffset(158, 26),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 200000,
    }, Root)
    stroke(toast, C.border, 1, 0.2)

    local label = make("TextLabel", {
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(8, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = tostring(text or ""),
        TextColor3 = C.text,
        TextTransparency = 1,
        TextSize = 12,
        Font = FONT_MED,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        Active = false,
        ZIndex = 200001,
    }, toast)

    local bar = make("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(1, 4, 0.5, 0),
        Size = UDim2.fromOffset(2, 26),
        BackgroundColor3 = C.white,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 200002,
    }, toast)
    addColorBar(bar)

    table.insert(toasts, 1, toast)
    layoutToasts()

    TweenService:Create(
        toast,
        TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { Position = UDim2.new(1, TOAST_X, 1, -14) }
    ):Play()

    task.delay(0.2, function()
        if not toast.Parent then return end
        TweenService:Create(label, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
        TweenService:Create(bar, TweenInfo.new(0.25), { BackgroundTransparency = 0 }):Play()
    end)

    task.delay(5, function()
        if not toast.Parent then return end
        for i, t in ipairs(toasts) do
            if t == toast then table.remove(toasts, i) break end
        end
        local y = toast.Position.Y.Offset
        TweenService:Create(
            toast,
            TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
            { Position = UDim2.new(1, 260, 1, y) }
        ):Play()
        TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
        TweenService:Create(bar, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
        task.delay(0.55, function()
            if toast then toast:Destroy() end
            layoutToasts()
        end)
    end)
end

local FuncStack = make("Frame", {
    Name = "FuncStack",
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -10, 0, 6),
    Size = UDim2.fromOffset(0, 22),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Active = false,
    ClipsDescendants = false,
    ZIndex = 90000,
}, Root)

local FUNC_ITEM_H = 22
local funcItems = {}

local function relayoutFuncItems()
    table.sort(funcItems, function(a, b)
        if #a.name ~= #b.name then
            return #a.name > #b.name
        end
        return a.name:lower() < b.name:lower()
    end)
    for i, item in ipairs(funcItems) do
        local targetY = (i - 1) * FUNC_ITEM_H
        if item.tween then item.tween:Cancel() end
        item.tween = TweenService:Create(
            item.holder,
            TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
            { Position = UDim2.new(1, 0, 0, targetY) }
        )
        item.tween:Play()
    end
    FuncStack.Size = UDim2.fromOffset(0, math.max(FUNC_ITEM_H, #funcItems * FUNC_ITEM_H))
end

local function getFuncIndex(key)
    for i, item in ipairs(funcItems) do
        if item.key == key then return i end
    end
    return nil
end

-- 往功能列表里插一项，带淡入动画和布局刷新
local function addFuncItem(key, name, iconName)
    if getFuncIndex(key) then return end
    local iconSize = 14
    local leftPad = 6
    local gap = 4
    local rightPad = 6
    local barW = 2
    local tw = textWidth(name, 13, FONT_MED)
    local w = leftPad + iconSize + gap + tw + rightPad + barW

    local holder = make("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 300, 0, 0),
        Size = UDim2.fromOffset(w, FUNC_ITEM_H),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 90001,
    }, FuncStack)

    local iconLbl = make("ImageLabel", {
        Size = UDim2.fromOffset(iconSize, iconSize),
        Position = UDim2.fromOffset(leftPad, math.floor((FUNC_ITEM_H - iconSize) / 2)),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 90002,
    }, holder)
    applyIcon(iconLbl, iconName or "box", C.white)

    local text = make("TextLabel", {
        Size = UDim2.fromOffset(tw + 2, FUNC_ITEM_H),
        Position = UDim2.fromOffset(leftPad + iconSize + gap, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = name,
        TextColor3 = C.white,
        TextSize = 13,
        Font = FONT_MED,
        TextXAlignment = Enum.TextXAlignment.Left,
        Active = false,
        ZIndex = 90002,
    }, holder)

    local bar = make("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(barW, FUNC_ITEM_H),
        BackgroundColor3 = C.white,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 90002,
    }, holder)
    addColorBar(bar)

    table.insert(funcItems, 1, {
        key = key,
        name = name,
        holder = holder,
        text = text,
        bar = bar,
    })

    relayoutFuncItems()

    local idx = getFuncIndex(key)
    local targetY = idx and ((idx - 1) * FUNC_ITEM_H) or 0
    holder.Position = UDim2.new(1, 300, 0, targetY)
    TweenService:Create(
        holder,
        TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { Position = UDim2.new(1, 0, 0, targetY) }
    ):Play()
end

-- 移除一项，移除之后整列要重新排
local function removeFuncItem(key)
    local idx = getFuncIndex(key)
    if not idx then return end
    local item = table.remove(funcItems, idx)
    if item.tween then item.tween:Cancel() end
    local y = item.holder.Position.Y.Offset
    TweenService:Create(
        item.holder,
        TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
        { Position = UDim2.new(1, 300, 0, y) }
    ):Play()
    task.delay(0.32, function()
        if item.holder then item.holder:Destroy() end
        relayoutFuncItems()
    end)
    task.delay(0.05, function()
        relayoutFuncItems()
    end)
end

local Modules = {}
local Columns = {}
local catButtons = {}
local GuiOpen = true

local DragOwner = nil
-- ===== 通用窗口拖动 =====
-- target 是要动的窗口，handle 是按住的标题条
-- check 是可选判断，返回 false 就不让拖（比如窗口关着的时候）
-- 注意：这里有全局拖拽锁 DragOwner，同一时间只允许一个窗口跟手，
-- 不然两个窗口会一起黏在手指上，这个坑踩过
local function startDrag(target, handle, check)
    local dragging = false
    local dragInput = nil
    local dragStart = nil
    local startPos = nil

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            if check and not check() then return end
            if DragOwner and DragOwner ~= target then return end
            DragOwner = target
            dragging = true
            dragInput = input
            dragStart = input.Position
            startPos = target.Position
        end
    end)

    UIS.InputChanged:Connect(function(input)
        if not dragging or input ~= dragInput then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            target.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)

    UIS.InputEnded:Connect(function(input)
        if input == dragInput then
            dragging = false
            dragInput = nil
            if DragOwner == target then DragOwner = nil end
        end
    end)
end

-- ===== 左侧固定分类栏 =====
-- 这一整条是不跟着主面板动的，钉在屏幕左边
local Sidebar = make("Frame", {
    Name = "FixedSidebar",
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.fromOffset(112, 240),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Active = true,
    ZIndex = 50000,
}, Root)
stroke(Sidebar, C.border, 1, 0)

-- 分类列表，加一项就会自动多一行，侧栏高度也是按这个表算的
local categoryDefs = {
    { id = "Combat", title = "Combat", icon = "crosshair" },
    { id = "Blatant", title = "Blatant", icon = "flame" },
    { id = "Render", title = "Render", icon = "eye" },
    { id = "Utility", title = "Utility", icon = "wrench" },
    { id = "World", title = "World", icon = "globe" },
    { id = "Inventory", title = "Inventory", icon = "package" },
    { id = "Kits", title = "Kits", icon = "layers" },
    { id = "Favorites", title = "收藏", icon = "star" },
}
Sidebar.Size = UDim2.fromOffset(112, #categoryDefs * 30 + 26)

local SidebarHeader = make("Frame", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, 0, 0, 26),
    BackgroundColor3 = C.header,
    BorderSizePixel = 0,
    Active = false,
    ZIndex = 50002,
}, Sidebar)
make("TextLabel", {
    Position = UDim2.fromOffset(10, 0),
    Size = UDim2.new(1, -16, 1, 0),
    BackgroundTransparency = 1,
    Text = "不知道",
    TextColor3 = C.text,
    Font = FONT_MED,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 50003,
}, SidebarHeader)
-- 分类多了以后可以上下滑，滚动条做得很细，不抢视觉
local SidebarScroll = make("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 26),
    Size = UDim2.new(1, 0, 1, -26),
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 2,
    ScrollBarImageColor3 = C.border,
    CanvasSize = UDim2.new(0, 0, 0, #categoryDefs * 30),
    ZIndex = 50001,
}, Sidebar)

local cy = 0
for _, cat in ipairs(categoryDefs) do
    local btn = make("TextButton", {
        Size = UDim2.new(1, 0, 0, 28),
        Position = UDim2.fromOffset(0, cy),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 50001,
    }, SidebarScroll)
    hookButton(btn)

    local ic = make("ImageLabel", {
        Size = UDim2.fromOffset(13, 13),
        Position = UDim2.fromOffset(8, 7.5),
        BackgroundTransparency = 1,
        ZIndex = 50002,
    }, btn)
    applyIcon(ic, cat.icon, C.dim)

    local lbl = make("TextLabel", {
        Size = UDim2.new(1, -26, 1, 0),
        Position = UDim2.fromOffset(26, 0),
        BackgroundTransparency = 1,
        Text = cat.title,
        TextColor3 = C.dim,
        Font = FONT,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 50002,
    }, btn)

    catButtons[cat.id] = { btn = btn, icon = ic, label = lbl }

    btn.Activated:Connect(function()
        if not GuiOpen then return end
        local col = Columns[cat.id]
        if not col then return end
        local show = not col.visible
        col.visible = show
        col.frame.Visible = show
        if show then
            col.setCollapsed(true)
        end
        for cid, data in pairs(catButtons) do
            local c = Columns[cid]
            local act = c and c.visible == true and c.frame.Visible == true
            data.label.TextColor3 = act and C.text or C.dim
            data.icon.ImageColor3 = act and C.text or C.dim
        end
    end)
    cy += 30
end

-- 单个设置行，右边可以是开关、模式、滑条、输入框
-- type 字段决定生成哪种控件，逻辑都在这一个函数里
local function createSettingRow(parent, cfg)
    local h = cfg.type == "Slider" and 26 or (cfg.type == "Input" and 22 or 20)
    local row = make("Frame", {
        Size = UDim2.new(1, 0, 0, h),
        BackgroundColor3 = C.sub,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        ZIndex = 50100,
    }, parent)
    stroke(row, C.border, 1, 0.6)
    pad(row, 0, 0, 5, 5)

    if cfg.type == "Slider" then
        local minV, maxV = cfg.min or 0, cfg.max or 100
        local val = cfg.value or minV
        local top = make("Frame", {
            Size = UDim2.new(1, 0, 0, 12),
            BackgroundTransparency = 1,
            ZIndex = 50101,
        }, row)

        make("TextLabel", {
            Size = UDim2.new(1, -40, 1, 0),
            BackgroundTransparency = 1,
            Text = cfg.name,
            TextColor3 = C.dim,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 50102,
        }, top)

        local num = make("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Size = UDim2.fromOffset(36, 12),
            Position = UDim2.new(1, 0, 0, 0),
            BackgroundTransparency = 1,
            Text = tostring(val),
            TextColor3 = C.white,
            Font = FONT_MED,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Right,
            ZIndex = 50102,
        }, top)

        local track = make("Frame", {
            Position = UDim2.fromOffset(0, 15),
            Size = UDim2.new(1, 0, 0, 3),
            BackgroundColor3 = C.border,
            BorderSizePixel = 0,
            ZIndex = 50101,
        }, row)

        local pct = maxV > minV and (val - minV) / (maxV - minV) or 0
        local fill = make("Frame", {
            Size = UDim2.fromScale(pct, 1),
            BackgroundColor3 = C.white,
            BorderSizePixel = 0,
            ZIndex = 50102,
        }, track)

        local knob = make("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(pct, 0.5),
            Size = UDim2.fromOffset(6, 6),
            BackgroundColor3 = C.white,
            BorderSizePixel = 0,
            ZIndex = 50103,
        }, track)

        local hit = make("TextButton", {
            Size = UDim2.new(1, 0, 0, 12),
            Position = UDim2.fromOffset(0, 12),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50104,
        }, row)

        local function setX(x)
            local ax, aw = track.AbsolutePosition.X, track.AbsoluteSize.X
            if aw <= 0 then return end
            local r = math.clamp((x - ax) / aw, 0, 1)
            val = math.floor(minV + (maxV - minV) * r + 0.5)
            cfg.value = val
            fill.Size = UDim2.fromScale(r, 1)
            knob.Position = UDim2.fromScale(r, 0.5)
            num.Text = tostring(val)
        end

        hit.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1
                or inp.UserInputType == Enum.UserInputType.Touch then
                setX(inp.Position.X)
                local c1 = UIS.InputChanged:Connect(function(ch)
                    if ch.UserInputType == Enum.UserInputType.MouseMovement
                        or ch.UserInputType == Enum.UserInputType.Touch then
                        setX(ch.Position.X)
                    end
                end)
                local c2
                c2 = UIS.InputEnded:Connect(function(ed)
                    if ed.UserInputType == Enum.UserInputType.MouseButton1
                        or ed.UserInputType == Enum.UserInputType.Touch then
                        c1:Disconnect()
                        c2:Disconnect()
                    end
                end)
            end
        end)

    elseif cfg.type == "Mode" then
        local opts = cfg.options or { "Normal", "Smart", "Blatant" }
        cfg.value = cfg.value or opts[1]
        make("TextLabel", {
            Size = UDim2.new(1, -70, 1, 0),
            BackgroundTransparency = 1,
            Text = cfg.name,
            TextColor3 = C.dim,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 50102,
        }, row)

        local valBox = make("TextLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Size = UDim2.fromOffset(64, 15),
            Position = UDim2.new(1, 0, 0.5, 0),
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = tostring(cfg.value),
            TextColor3 = C.text,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 50102,
        }, row)
        stroke(valBox, C.border, 1, 0.25)

        local hit = make("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50103,
        }, row)
        hookButton(hit)
        hit.Activated:Connect(function()
            local idx = 1
            for i, v in ipairs(opts) do
                if v == cfg.value then idx = i break end
            end
            idx = idx % #opts + 1
            cfg.value = opts[idx]
            valBox.Text = tostring(cfg.value)
        end)

    elseif cfg.type == "Bind" then
        local binds = { "NONE", "R", "F", "V", "X", "C", "B", "G" }
        cfg.value = cfg.value or "NONE"
        make("TextLabel", {
            Size = UDim2.new(1, -44, 1, 0),
            BackgroundTransparency = 1,
            Text = cfg.name,
            TextColor3 = C.dim,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 50102,
        }, row)

        local keyBox = make("TextLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Size = UDim2.fromOffset(38, 15),
            Position = UDim2.new(1, 0, 0.5, 0),
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = tostring(cfg.value),
            TextColor3 = C.text,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 50102,
        }, row)
        stroke(keyBox, C.border, 1, 0.25)

        local hit = make("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50103,
        }, row)
        hookButton(hit)
        hit.Activated:Connect(function()
            local idx = 1
            for i, v in ipairs(binds) do
                if v == cfg.value then idx = i break end
            end
            idx = idx % #binds + 1
            cfg.value = binds[idx]
            keyBox.Text = tostring(cfg.value)
        end)

    elseif cfg.type == "Toggle" then
        make("TextLabel", {
            Size = UDim2.new(1, -44, 1, 0),
            BackgroundTransparency = 1,
            Text = cfg.name,
            TextColor3 = C.dim,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 50102,
        }, row)

        local valLbl = make("TextLabel", {
            AnchorPoint = Vector2.new(1, 0.5),
            Size = UDim2.fromOffset(34, 14),
            Position = UDim2.new(1, 0, 0.5, 0),
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = cfg.value and "ON" or "OFF",
            TextColor3 = cfg.value and C.text or C.dim,
            Font = FONT_MED,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 50102,
        }, row)
        stroke(valLbl, C.border, 1, 0.25)

        local hit = make("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50103,
        }, row)
        hookButton(hit)
        hit.Activated:Connect(function()
            cfg.value = not cfg.value
            valLbl.Text = cfg.value and "ON" or "OFF"
            valLbl.TextColor3 = cfg.value and C.text or C.dim
        end)

    elseif cfg.type == "Input" then
        make("TextLabel", {
            Size = UDim2.new(0, 40, 1, 0),
            BackgroundTransparency = 1,
            Text = cfg.name,
            TextColor3 = C.dim,
            Font = FONT,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 50102,
        }, row)

        local box = make("TextBox", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.new(1, -44, 0, 15),
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.1,
            BorderSizePixel = 0,
            Text = tostring(cfg.value or ""),
            TextColor3 = C.text,
            Font = FONT,
            TextSize = 9,
            ClearTextOnFocus = false,
            ZIndex = 50102,
        }, row)
        stroke(box, C.border, 1, 0.25)
        box:GetPropertyChangedSignal("Text"):Connect(function()
            cfg.value = box.Text
        end)
    end

    return row
end

-- 把开关状态写回配置表，顺便刷一下界面
local function syncModule(m)
    for _, data in ipairs(m.rows) do
        if data.container and data.container.Parent then
            data.syncRow()
        end
    end
end

local function updateModuleExpand(m)
    for _, data in ipairs(m.rows) do
        if data.container and data.container.Parent then
            data.subHolder.Visible = m.expanded
            data.refreshSub()
            data.syncRow()
        end
    end
end

-- 模块行，左边名字右边开关，点一下同步状态
local function buildModuleRow(parent, m, col)
    local container = make("Frame", {
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 50100,
    }, parent)

    local row = make("Frame", {
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundColor3 = m.enabled and C.active or C.row,
        BackgroundTransparency = m.enabled and 0 or 0.05,
        BorderSizePixel = 0,
        ZIndex = 50101,
    }, container)

    local toggleHit = make("TextButton", {
        Size = UDim2.new(1, -48, 1, 0),
        Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 50104,
    }, row)
    hookButton(toggleHit)

    local iconLbl = make("ImageLabel", {
        Size = UDim2.fromOffset(12, 12),
        Position = UDim2.fromOffset(6, 5),
        BackgroundTransparency = 1,
        ZIndex = 50102,
    }, toggleHit)
    applyIcon(iconLbl, m.icon or col.def.icon or "box", m.enabled and C.activeText or C.dim)

    local nameLbl = make("TextLabel", {
        Size = UDim2.new(1, -24, 1, 0),
        Position = UDim2.fromOffset(22, 0),
        BackgroundTransparency = 1,
        Text = m.name,
        TextColor3 = m.enabled and C.activeText or C.text,
        Font = FONT_MED,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 50102,
    }, toggleHit)

    local starBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -24, 0.5, 0),
        Size = UDim2.fromOffset(22, 22),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 50106,
    }, row)
    hookButton(starBtn)

    local starLbl = make("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = m.favorite and "★" or "☆",
        TextColor3 = m.favorite and C.yellow or C.dim,
        Font = FONT_BOLD,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
        ZIndex = 50107,
    }, starBtn)

    local arrowBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(22, 22),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 50108,
    }, row)
    hookButton(arrowBtn)

    local arrowIcon = make("ImageLabel", {
        Size = UDim2.fromOffset(12, 12),
        Position = UDim2.fromOffset(5, 5),
        BackgroundTransparency = 1,
        ZIndex = 50109,
    }, arrowBtn)

    local subHolder = make("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        Position = UDim2.fromOffset(0, 22),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Visible = m.expanded,
        ZIndex = 50100,
    }, container)
    make("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 2),
    }, subHolder)
    pad(subHolder, 3, 3, 4, 4)

    for _, sCfg in ipairs(m.settings or {}) do
        createSettingRow(subHolder, sCfg)
    end

    local function refreshSub()
        local total = 6
        for _, ch in ipairs(subHolder:GetChildren()) do
            if ch:IsA("Frame") then
                total += ch.Size.Y.Offset + 2
            end
        end
        subHolder.Size = UDim2.new(1, 0, 0, m.expanded and total or 0)
        container.Size = UDim2.new(1, 0, 0, 22 + (m.expanded and total or 0))
        col.recalc()
    end

    local function syncRow()
        row.BackgroundColor3 = m.enabled and C.active or C.row
        row.BackgroundTransparency = m.enabled and 0 or 0.05
        nameLbl.TextColor3 = m.enabled and C.activeText or C.text
        iconLbl.ImageColor3 = m.enabled and C.activeText or C.dim
        starLbl.Text = m.favorite and "★" or "☆"
        starLbl.TextColor3 = m.favorite and C.yellow or C.dim
        applyIcon(arrowIcon, m.expanded and "chevron-up" or "chevron-down", m.enabled and C.activeText or C.dim)
    end

    local data = {
        container = container,
        row = row,
        subHolder = subHolder,
        syncRow = syncRow,
        refreshSub = refreshSub,
        col = col,
    }
    table.insert(m.rows, data)

    toggleHit.MouseEnter:Connect(function()
        if not m.enabled then row.BackgroundColor3 = C.row end
    end)
    toggleHit.MouseLeave:Connect(function()
        if not m.enabled then row.BackgroundColor3 = C.row end
    end)

    toggleHit.Activated:Connect(function()
        m.enabled = not m.enabled
        if m.enabled then
            addFuncItem(m.name, m.name, m.icon or col.def.icon)
            showToast(m.name .. " 已开启")
        else
            removeFuncItem(m.name)
            showToast(m.name .. " 已关闭")
        end
        syncModule(m)
    end)

    starBtn.Activated:Connect(function()
        m.favorite = not m.favorite
        if DB_SaveFavs then DB_SaveFavs() end
        syncModule(m)
        if Columns["Favorites"] and Columns["Favorites"].rebuild then
            Columns["Favorites"].rebuild()
        end
        showToast(m.favorite and (m.name .. " 已收藏") or (m.name .. " 已取消收藏"))
    end)

    arrowBtn.Activated:Connect(function()
        m.expanded = not m.expanded
        updateModuleExpand(m)
    end)

    syncRow()
    refreshSub()
    return container
end

-- 一列功能项，多列拼起来就是主面板右侧的网格
local function createColumn(def, x, y, modDefs, isFav)
    local colFrame = make("Frame", {
        Name = "Col_" .. def.id,
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(148, 24),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Active = true,
        Visible = false,
        ZIndex = 50000,
    }, Root)
    stroke(colFrame, C.border, 1, 0.3)

    local header = make("Frame", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundColor3 = C.header,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        ZIndex = 50001,
    }, colFrame)
    stroke(header, C.border, 1, 0.5)

    local headerDrag = make("Frame", {
        Size = UDim2.new(1, -26, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 50002,
    }, header)

    local hIcon = make("ImageLabel", {
        Size = UDim2.fromOffset(13, 13),
        Position = UDim2.fromOffset(6, 5.5),
        BackgroundTransparency = 1,
        ZIndex = 50003,
    }, headerDrag)
    applyIcon(hIcon, def.icon or "folder", C.text)

    make("TextLabel", {
        Size = UDim2.new(1, -22, 1, 0),
        Position = UDim2.fromOffset(24, 0),
        BackgroundTransparency = 1,
        Text = def.title,
        TextColor3 = C.text,
        Font = FONT_MED,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 50003,
    }, headerDrag)

    local collapseBtn = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(26, 24),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 50010,
    }, header)
    hookButton(collapseBtn)

    local collapseIcon = make("ImageLabel", {
        Size = UDim2.fromOffset(12, 12),
        Position = UDim2.fromOffset(7, 6),
        BackgroundTransparency = 1,
        ZIndex = 50011,
    }, collapseBtn)

    local body = make("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        Position = UDim2.fromOffset(0, 24),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 50001,
    }, colFrame)
    make("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 1),
    }, body)
    pad(body, 2, 2, 0, 0)

    local col = {
        def = def,
        frame = colFrame,
        header = header,
        body = body,
        collapsed = true,
        visible = false,
        modules = {},
        isFav = isFav == true,
    }
    Columns[def.id] = col

    local function recalc()
        local total = 4
        for _, ch in ipairs(body:GetChildren()) do
            if ch:IsA("Frame") then
                total += ch.Size.Y.Offset + 1
            end
        end
        if col.collapsed then
            body.Visible = false
            body.Size = UDim2.fromOffset(148, 0)
            colFrame.Size = UDim2.fromOffset(148, 24)
        else
            body.Visible = true
            body.Size = UDim2.fromOffset(148, total)
            colFrame.Size = UDim2.fromOffset(148, 24 + total)
        end
    end
    col.recalc = recalc

    function col.setCollapsed(state)
        col.collapsed = state == true
        applyIcon(collapseIcon, col.collapsed and "chevron-down" or "chevron-up", C.dim)
        recalc()
    end

    collapseBtn.Activated:Connect(function()
        col.setCollapsed(not col.collapsed)
    end)

    startDrag(colFrame, headerDrag, function() return GuiOpen end)

    function col.rebuild()
        for _, ch in ipairs(body:GetChildren()) do
            if ch:IsA("Frame") then ch:Destroy() end
        end
        for _, m in ipairs(Modules) do
            for i = #m.rows, 1, -1 do
                if m.rows[i].col == col then
                    table.remove(m.rows, i)
                end
            end
        end
        local list = {}
        if col.isFav then
            for _, m in ipairs(Modules) do
                if m.favorite then table.insert(list, m) end
            end
            table.sort(list, function(a, b) return a.globalOrder < b.globalOrder end)
        else
            list = col.modules
        end
        for i, m in ipairs(list) do
            local row = buildModuleRow(body, m, col)
            row.LayoutOrder = i
        end
        recalc()
    end

    if not isFav then
        for idx, mDef in ipairs(modDefs) do
            local m = {
                name = mDef.name,
                icon = mDef.icon,
                order = idx,
                globalOrder = #Modules + 1,
                category = def.id,
                enabled = false,
                expanded = false,
                favorite = false,
                rows = {},
                settings = mDef.settings or {
                    { type = "Mode", name = "Mode", value = "Normal", options = { "Normal", "Smart", "Blatant" } },
                    { type = "Slider", name = "Value", min = 0, max = 100, value = 50 },
                    { type = "Toggle", name = "Extra", value = false },
                    { type = "Bind", name = "Bind", value = "NONE" },
                },
            }
            table.insert(Modules, m)
            table.insert(col.modules, m)
        end
        col.rebuild()
    end

    col.setCollapsed(true)
    return col
end

createColumn(categoryDefs[1], 126, 26, {
    { name = "AimAssist", icon = "crosshair", settings = {
        { type = "Mode", name = "Mode", value = "Legit", options = { "Legit", "Blatant", "Silent" } },
        { type = "Slider", name = "Range", min = 1, max = 5, value = 3 },
        { type = "Slider", name = "FOV", min = 30, max = 180, value = 90 },
        { type = "Toggle", name = "Click Aim", value = true },
        { type = "Bind", name = "Bind", value = "R" },
    } },
    { name = "AutoClicker", icon = "mouse-pointer-click" },
    { name = "Reach", icon = "move-horizontal" },
    { name = "SilentAim", icon = "target" },
    { name = "TriggerBot", icon = "zap" },
    { name = "Velocity", icon = "wind" },
})

createColumn(categoryDefs[2], 276, 64, {
    { name = "AntiFall", icon = "arrow-down" },
    { name = "AntiVoidFlag", icon = "shield" },
    { name = "CannonSpeed", icon = "rocket" },
    { name = "FastBreak", icon = "hammer" },
    { name = "Fly", icon = "feather", settings = {
        { type = "Slider", name = "Speed", min = 10, max = 200, value = 50 },
        { type = "Bind", name = "Bind", value = "F" },
    } },
    { name = "HighJump", icon = "arrow-up" },
    { name = "InfiniteJump", icon = "chevrons-up" },
    { name = "KillAura", icon = "swords" },
    { name = "NoFall", icon = "feather" },
    { name = "NoSlow", icon = "footprints" },
})

createColumn(categoryDefs[3], 426, 26, {
    { name = "BedESP", icon = "bed" },
    { name = "BedPlates", icon = "layout" },
    { name = "Chams", icon = "eye" },
    { name = "CropESP", icon = "wheat" },
    { name = "ESP", icon = "scan-eye" },
    { name = "FPSBooster", icon = "gauge" },
    { name = "HeadBlockESP", icon = "box" },
    { name = "ItemESP", icon = "package" },
    { name = "KitESP", icon = "layers" },
    { name = "Shaders", icon = "palette" },
    { name = "SkinChanger", icon = "shirt" },
    { name = "StorageESP", icon = "archive" },
})

createColumn(categoryDefs[4], 576, 26, {
    { name = "AutoVoidDrop", icon = "arrow-down-to-line" },
    { name = "ChestDetector", icon = "search" },
    { name = "Clutch", icon = "heart-handshake" },
    { name = "DeviceSpoofer", icon = "smartphone" },
    { name = "FakeLag", icon = "timer" },
    { name = "InfiniteKrystal", icon = "gem" },
    { name = "KitExtender", icon = "plus-circle" },
    { name = "NickHider", icon = "user-x" },
    { name = "PickUpRange", icon = "maximize" },
    { name = "Scaffold", icon = "blocks" },
    { name = "StaffDetector", icon = "shield-alert" },
})

createColumn(categoryDefs[5], 726, 26, {
    { name = "Anti-AFK", icon = "clock" },
    { name = "AutoTool", icon = "pickaxe" },
    { name = "BedProtector", icon = "shield-check" },
    { name = "Block-In", icon = "brick-wall" },
    { name = "ChestSteal", icon = "box" },
    { name = "CrosshairPlace", icon = "crosshair" },
    { name = "Freecam", icon = "camera" },
    { name = "KitSpy", icon = "eye-off" },
    { name = "Nuker", icon = "bomb" },
    { name = "PhaseMine", icon = "door-open" },
    { name = "PromptExtender", icon = "message-square" },
})

createColumn(categoryDefs[6], 876, 26, {
    { name = "ArmorSwitch", icon = "shield" },
    { name = "AutoBank", icon = "landmark" },
    { name = "AutoBuy", icon = "shopping-cart" },
    { name = "AutoConsume", icon = "utensils" },
    { name = "AutoFish", icon = "fish" },
    { name = "AutoHotbar", icon = "keyboard" },
    { name = "AutoSteal", icon = "hand-coins" },
    { name = "FastConsume", icon = "zap" },
})

createColumn(categoryDefs[7], 126, 88, {
    { name = "Kit 1", icon = "sword" },
    { name = "Kit 2", icon = "shield" },
    { name = "Kit 3", icon = "crosshair" },
    { name = "Custom Kit", icon = "sliders" },
})

createColumn(categoryDefs[8], 276, 88, {}, true)

local BTN_SIZE = 62
local IMG_SIZE = 30

-- 悬浮开关本体，圆角、半透明、带描边
-- AnchorPoint 设在中心，拖动的时候以中心为基准算位置
local ToggleGuiBtn = make("ImageButton", {
    Name = "ToggleGuiBtn",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(1, -48, 0, 56),
    Size = UDim2.fromOffset(BTN_SIZE, BTN_SIZE),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    ClipsDescendants = false,
    Active = true,
    ZIndex = 120000,
}, Root)

local TOGGLE_IMG_URL = "https://raw.githubusercontent.com/Lisz123456789/DBTP/main/retouch_2026121823293482.png"

local function loadToggleImage()
    local ok, res = pcall(function()
        local data = game:HttpGet(TOGGLE_IMG_URL)
        writefile("vape_toggle_btn.png", data)
        local getAsset = getcustomasset or getsynasset
        return getAsset("vape_toggle_btn.png")
    end)
    if ok and res then return res end
    return ""
end

local ToggleImg = make("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(IMG_SIZE, IMG_SIZE),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Image = "",
    ScaleType = Enum.ScaleType.Fit,
    Active = false,
    ZIndex = 120001,
}, ToggleGuiBtn)

task.spawn(function()
    ToggleImg.Image = loadToggleImage()
end)

local HomePanel, showHome, searchBtn, SearchPanel, ProfileFooter, homeBtn, charBtn, CharPanel

-- 整个界面的开关都收在这里
-- 顺带把悬浮按钮的图标换掉，开着和关着长得不一样
local function setGuiOpen(state)
    GuiOpen = state == true
    DimOverlay.Visible = GuiOpen
    BlurFX.Enabled = GuiOpen
    TweenService:Create(BlurFX, TweenInfo.new(0.35), { Size = GuiOpen and 14 or 0 }):Play()
    SaturationFX.Enabled = GuiOpen
    Sidebar.Visible = GuiOpen
    playToggleSound(GuiOpen)
    if DB_UpdateExtras then DB_UpdateExtras(GuiOpen) end
    if GuiOpen then
        if ProfileFooter then ProfileFooter.Visible = true end
        if homeBtn then homeBtn.Visible = true end
        if charBtn then charBtn.Visible = true end
        if searchBtn then searchBtn.Visible = true end
        if SearchPanel then SearchPanel.Visible = true end
        if showHome then showHome() end
    else
        for _, col in pairs(Columns) do col.frame.Visible = false end
        if ProfileFooter then ProfileFooter.Visible = false end
        if homeBtn then homeBtn.Visible = false end
        if charBtn then charBtn.Visible = false end
        if CharPanel then CharPanel.Visible = false end
        if searchBtn then searchBtn.Visible = false end
        if SearchPanel then SearchPanel.Visible = false end
        if ToggleGuiBtn then ToggleGuiBtn.Visible = true end
        for _, data in pairs(catButtons) do
            data.label.TextColor3 = C.dim
            data.icon.ImageColor3 = C.dim
        end
    end
end

local TRAIL_SEGS = 26
local TRAIL_ARC = math.rad(200)
local TRAIL_RADIUS = IMG_SIZE / 2 + 9
local TRAIL_RADIUS2 = IMG_SIZE / 2 + 15
local trailSegs, trailSegs2 = {}, {}

for i = 1, TRAIL_SEGS do
    local k = (i - 1) / (TRAIL_SEGS - 1)
    local seg = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(math.max(2, math.ceil(TRAIL_RADIUS * TRAIL_ARC / TRAIL_SEGS)), 1),
        BackgroundColor3 = Color3.fromRGB(255,255,255),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 120001,
    }, ToggleGuiBtn)
    trailSegs[i] = { seg = seg, k = k }
end
for i = 1, TRAIL_SEGS do
    local k = (i - 1) / (TRAIL_SEGS - 1)
    local seg = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(math.max(2, math.ceil(TRAIL_RADIUS2 * TRAIL_ARC / TRAIL_SEGS)), 1),
        BackgroundColor3 = Color3.fromRGB(180,180,180),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 120001,
    }, ToggleGuiBtn)
    trailSegs2[i] = { seg = seg, k = k }
end

local trailAngle = 0
RunService.RenderStepped:Connect(function(dt)
    trailAngle = (trailAngle + dt * 8.0) % (math.pi * 2)
    local center = BTN_SIZE / 2
    for _, d in ipairs(trailSegs) do
        local a = trailAngle - d.k * TRAIL_ARC
        d.seg.Position = UDim2.fromOffset(center + math.cos(a) * TRAIL_RADIUS, center + math.sin(a) * TRAIL_RADIUS)
        d.seg.Rotation = math.deg(a) + 90
        d.seg.BackgroundColor3 = Color3.fromRGB(255,255,255)
        d.seg.BackgroundTransparency = d.k * 0.92
    end
    for _, d in ipairs(trailSegs2) do
        local a = trailAngle + math.pi - d.k * TRAIL_ARC
        d.seg.Position = UDim2.fromOffset(center + math.cos(a) * TRAIL_RADIUS2, center + math.sin(a) * TRAIL_RADIUS2)
        d.seg.Rotation = math.deg(a) + 90
        d.seg.BackgroundColor3 = Color3.fromRGB(150,150,150)
        d.seg.BackgroundTransparency = d.k * 0.92
    end
end)


local function setGuiOpen(state)
    GuiOpen = state == true
    DimOverlay.Visible = GuiOpen
    BlurFX.Enabled = GuiOpen
    TweenService:Create(BlurFX, TweenInfo.new(0.35), { Size = GuiOpen and 14 or 0 }):Play()
    SaturationFX.Enabled = GuiOpen
    Sidebar.Visible = GuiOpen
    playToggleSound(GuiOpen)
    if DB_UpdateExtras then DB_UpdateExtras(GuiOpen) end

    if GuiOpen then
        for cid, col in pairs(Columns) do
            col.frame.Visible = col.visible == true
        end
        for cid, data in pairs(catButtons) do
            local c = Columns[cid]
            local act = c and c.visible == true and c.frame.Visible == true
            data.label.TextColor3 = act and C.text or C.dim
            data.icon.ImageColor3 = act and C.text or C.dim
        end
    else
        for _, col in pairs(Columns) do
            col.frame.Visible = false
        end
        for _, data in pairs(catButtons) do
            data.label.TextColor3 = C.dim
            data.icon.ImageColor3 = C.dim
        end
    end
end

-- player profile block
ProfileFooter = make("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 10, 1, -12),
    Size = UDim2.fromOffset(112, 48),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Active = false,
    ZIndex = 50003,
}, Root)
stroke(ProfileFooter, C.border, 1, 0)

local avatar = make("ImageLabel", {
    Position = UDim2.fromOffset(8, 10),
    Size = UDim2.fromOffset(28, 28),
    BackgroundColor3 = C.sub,
    BorderSizePixel = 0,
    ZIndex = 50005,
}, ProfileFooter)
stroke(avatar, C.border, 1, 0.2)
make("TextLabel", {
    Position = UDim2.fromOffset(42, 9),
    Size = UDim2.new(1, -46, 0, 14),
    BackgroundTransparency = 1,
    Text = LP.DisplayName,
    TextColor3 = C.text,
    Font = FONT_MED,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 50005,
}, ProfileFooter)
make("TextLabel", {
    Position = UDim2.fromOffset(42, 24),
    Size = UDim2.new(1, -46, 0, 12),
    BackgroundTransparency = 1,
    Text = "@" .. LP.Name,
    TextColor3 = C.dark,
    Font = FONT,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 50005,
}, ProfileFooter)
task.spawn(function()
    local ok, img = pcall(function()
        return Players:GetUserThumbnailAsync(LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
    end)
    if ok and img then avatar.Image = img end
end)

homeBtn = make("TextButton", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 10, 1, -68),
    Size = UDim2.fromOffset(44, 44),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 50003,
}, Root)
stroke(homeBtn, C.border, 1, 0)
hookButton(homeBtn)
applyIcon(make("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(18, 18),
    BackgroundTransparency = 1,
    ZIndex = 50005,
}, homeBtn), "house", C.text)

-- search bar + independent results panel
searchBtn = make("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 184, 1, -12),
    Size = UDim2.fromOffset(170, 30),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    ZIndex = 50003,
}, Root)
stroke(searchBtn, C.border, 1, 0)
applyIcon(make("ImageLabel", {
    Position = UDim2.fromOffset(8, 7),
    Size = UDim2.fromOffset(16, 16),
    BackgroundTransparency = 1,
    ZIndex = 50005,
}, searchBtn), "search", C.dim)

local searchInput = make("TextBox", {
    Position = UDim2.fromOffset(30, 0),
    Size = UDim2.new(1, -38, 1, 0),
    BackgroundTransparency = 1,
    Text = "",
    PlaceholderText = "搜索功能...",
    PlaceholderColor3 = C.dark,
    TextColor3 = C.text,
    Font = FONT,
    TextSize = 11,
    ClearTextOnFocus = false,
    ZIndex = 50005,
}, searchBtn)

SearchPanel = make("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 184, 1, -44),
    Size = UDim2.fromOffset(170, 0),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Visible = true,
    ZIndex = 50600,
}, Root)

local searchToggle = make("TextButton", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, 0),
    Size = UDim2.fromOffset(20, 18),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Text = "⌄",
    TextColor3 = C.dim,
    Font = FONT_BOLD,
    TextSize = 13,
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 50607,
}, SearchPanel)
stroke(searchToggle, C.border, 1, 0.4)

local resultList = make("ScrollingFrame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, -20),
    Size = UDim2.new(1, 0, 0, 0),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 2,
    ScrollBarImageColor3 = C.border,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    Visible = false,
    ZIndex = 50603,
}, SearchPanel)

local searchExpanded = true
local searchCount = 0

-- 搜索结果列表的动态高度和滚动区
local function layoutSearch()
    if searchCount <= 0 then
        resultList.Visible = false
        searchToggle.Visible = false
        SearchPanel.Size = UDim2.fromOffset(170, 0)
        return
    end
    local listH = math.min(searchCount * 23, 300)
    resultList.Size = UDim2.new(1, 0, 0, listH)
    resultList.CanvasSize = UDim2.new(0, 0, 0, searchCount * 23)
    resultList.Visible = true
    searchToggle.Visible = false
    SearchPanel.Size = UDim2.fromOffset(170, listH + 2)
end

-- 搜索匹配，标题里包含关键字就算命中
local function runSearch()
    for _, ch in ipairs(resultList:GetChildren()) do
        if ch:IsA("Frame") then ch:Destroy() end
    end
    local q = string.lower(searchInput.Text)
    local n = 0
    if q ~= "" then
        for _, m in ipairs(Modules) do
            if string.find(string.lower(m.name), q, 1, true) then
                n += 1
                local item = make("Frame", {
                    Size = UDim2.new(1, -2, 0, 22),
                    BackgroundColor3 = C.panel,
                    BorderSizePixel = 0,
                    ZIndex = 50604,
                }, resultList)
                stroke(item, C.border, 1, 0.4)
                item.LayoutOrder = n

                local nameLbl = make("TextLabel", {
                    Position = UDim2.fromOffset(6, 0),
                    Size = UDim2.new(1, -34, 1, 0),
                    BackgroundTransparency = 1,
                    Text = m.name,
                    TextColor3 = C.text,
                    Font = FONT,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 50605,
                }, item)

                local box = make("TextButton", {
                    Position = UDim2.new(1, -24, 0.5, -8),
                    Size = UDim2.fromOffset(16, 16),
                    BackgroundColor3 = m.enabled and C.white or C.bg,
                    BorderSizePixel = 0,
                    Text = "",
                    AutoButtonColor = false,
                    ZIndex = 50605,
                }, item)
                stroke(box, C.borderBright, 1, 0.2)
                box.Activated:Connect(function()
                    m.enabled = not m.enabled
                    box.BackgroundColor3 = m.enabled and C.white or C.bg
                    if m.enabled then
                        addFuncItem(m.name, m.name, m.icon)
                        showToast(m.name .. " 已开启")
                    else
                        removeFuncItem(m.name)
                        showToast(m.name .. " 已关闭")
                    end
                    syncModule(m)
                end)
            end
        end
    end
    local existing = resultList:FindFirstChildOfClass("UIListLayout")
    if not existing then
        make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 0) }, resultList)
    end
    searchCount = n
    layoutSearch()
end

searchInput:GetPropertyChangedSignal("Text"):Connect(runSearch)
searchToggle.Activated:Connect(function()
    searchExpanded = not searchExpanded
    layoutSearch()
end)

-- 3D avatar viewer (integrated)
charBtn = make("TextButton", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 130, 1, -12),
    Size = UDim2.fromOffset(44, 44),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    Visible = true,
    ZIndex = 50003,
}, Root)
stroke(charBtn, C.border, 1, 0)
hookButton(charBtn)
applyIcon(make("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(20, 20),
    BackgroundTransparency = 1,
    ZIndex = 50005,
}, charBtn), "user", C.text)

CharPanel = make("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 130, 1, -68),
    Size = UDim2.fromOffset(210, 250),
    BackgroundColor3 = C.bg,
    BackgroundTransparency = 0.02,
    BorderSizePixel = 0,
    Visible = false,
    Active = true,
    ZIndex = 50500,
}, Root)
stroke(CharPanel, C.border, 1, 0)
local charScale = Instance.new("UIScale")
charScale.Scale = 1
charScale.Parent = CharPanel

local viewport = make("ViewportFrame", {
    Position = UDim2.fromOffset(4, 4),
    Size = UDim2.new(1, -8, 1, -30),
    BackgroundColor3 = C.sub,
    BorderSizePixel = 0,
    Ambient = Color3.fromRGB(220, 220, 220),
    LightColor = Color3.fromRGB(255, 255, 255),
    LightDirection = Vector3.new(-1, -1, -1),
    Active = true,
    ZIndex = 50501,
}, CharPanel)
-- ===== 3D 角色预览 =====
-- 这里用的是 ViewportFrame 加一台独立相机，跟游戏里的相机完全隔开，
-- 所以转视角不会影响角色本身
local vpCam = Instance.new("Camera")
vpCam.FieldOfView = 40
vpCam.Parent = viewport
viewport.CurrentCamera = vpCam
local vpModel = Instance.new("Model")
vpModel.Parent = viewport

-- yaw 是左右转，pitch 是上下看
-- distance 是相机离模型多远，想让人物变大就调小，变小就调大
-- targetY 是相机看向的高度
local yaw, pitch = 0, 0.15
local distance, targetY = 7, 4.2
local dragMode, lastX, lastY = false, 0, 0
local autoRotate, returning = true, false
local homeYaw, homePitch = 0, 0.15

-- 这个值控制人物在框里的上下位置：调大人物往下走，调小往上走
-- 之前只改 targetY 没用，因为模型本身也被摆到 targetY，两边一起动等于没动
-- 所以单独拆出来一个偏移量，只挪相机视线
local VIEW_SHIFT = 4.0
-- 每帧根据 yaw / pitch 算相机位置
-- 用 lookAt 直接对准目标点，比手动算旋转矩阵省事
local function updateVpCam()
    local ct = math.cos(pitch)
    vpCam.CFrame = CFrame.lookAt(
        Vector3.new(distance * ct * math.sin(yaw), distance * math.sin(pitch) + targetY + VIEW_SHIFT, distance * ct * math.cos(yaw)),
        Vector3.new(0, targetY + VIEW_SHIFT, 0)
    )
end

-- 配饰对齐，不处理的话帽子和头发会飘在奇怪的位置
local function alignAccessories(avatar)
    local head = avatar:FindFirstChild("Head")
    if not head then return end
    for _, acc in ipairs(avatar:GetChildren()) do
        if acc:IsA("Accessory") then
            local handle = acc:FindFirstChild("Handle")
            if handle then
                for _, att in ipairs(handle:GetChildren()) do
                    if att:IsA("Attachment") then
                        local headAtt = head:FindFirstChild(att.Name)
                        if headAtt then
                            pcall(function()
                                handle.CFrame = headAtt.WorldCFrame * att.CFrame:Inverse()
                            end)
                            break
                        end
                    end
                end
            end
        end
    end
end

-- 把克隆出来的角色处理成"展示品"：停掉动画、删脚本、全部锚定
-- 不处理的话角色会在预览框里乱跑或者掉下去
local function finalizeAvatar(av)
    local hum = av:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum.PlatformStand = true
            hum.WalkSpeed = 0
        end)
    end
    for _, d in ipairs(av:GetDescendants()) do
        if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Tool") then
            pcall(function() d:Destroy() end)
        end
    end
    for _, d in ipairs(av:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
        end
    end
    local hrp = av:FindFirstChild("HumanoidRootPart") or av:FindFirstChildWhichIsA("BasePart")
    if hrp then
        av.PrimaryPart = hrp
        pcall(function() av:PivotTo(CFrame.new(0, targetY, 0)) end)
    end
    alignAccessories(av)
    pcall(function()
        local cf3, sz = av:GetBoundingBox()
        av:PivotTo(cf3 - Vector3.new(cf3.Position.X, 0, cf3.Position.Z) + Vector3.new(0, targetY, 0))
    end)
    local ok, _, size = pcall(function() return av:GetBoundingBox() end)
    if ok and size then
        distance = math.max(4, math.max(size.X, size.Y, size.Z) * 1.6)
    end
end

-- 拉取本地玩家的角色，克隆一份放进预览框
-- 用 pcall 包着，拿不到角色也不会把整个脚本带崩
local function loadAvatar()
    for _, ch in ipairs(vpModel:GetChildren()) do ch:Destroy() end
    local char = LP.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local done = false
    if hum then
        local ok, desc = pcall(function() return hum:GetAppliedDescription() end)
        if ok and desc then
            local ok2, av = pcall(function()
                return Players:CreateHumanoidModelFromDescription(desc, hum.RigType)
            end)
            if ok2 and av then
                av.Parent = vpModel
                finalizeAvatar(av)
                done = true
            end
        end
    end
    if not done then
        char.Archivable = true
        local ok, clone = pcall(function() return char:Clone() end)
        if ok and clone then
            clone.Parent = vpModel
            finalizeAvatar(clone)
        end
    end
    updateVpCam()
end

charBtn.Activated:Connect(function()
    CharPanel.Visible = not CharPanel.Visible
    if CharPanel.Visible then loadAvatar() end
end)

viewport.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        dragMode = true
        returning = false
        autoRotate = false
        lastX = inp.Position.X
        lastY = inp.Position.Y
    end
end)
UIS.InputChanged:Connect(function(inp)
    if not dragMode then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
        yaw = yaw - (inp.Position.X - lastX) * 0.01
        pitch = math.clamp(pitch + (inp.Position.Y - lastY) * 0.01, -0.9, 0.9)
        lastX = inp.Position.X
        lastY = inp.Position.Y
        updateVpCam()
    end
end)
UIS.InputEnded:Connect(function(inp)
    if dragMode and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
        dragMode = false
        returning = true
    end
end)

RunService.RenderStepped:Connect(function(dt)
    if not CharPanel.Visible then return end
    if dragMode then return end
    if returning then
        yaw = yaw + (homeYaw - yaw) * math.min(dt * 3.5, 1)
        pitch = pitch + (homePitch - pitch) * math.min(dt * 3.5, 1)
        if math.abs(homeYaw - yaw) < 0.01 then
            returning = false
            autoRotate = true
        end
    elseif autoRotate then
        yaw = yaw + dt * 0.8
    end
    updateVpCam()
end)

local charDragBar = make("TextButton", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, 0),
    Size = UDim2.new(1, 0, 0, 18),
    BackgroundColor3 = C.header,
    BackgroundTransparency = 0.1,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 50502,
}, CharPanel)
stroke(charDragBar, C.border, 1, 0.4)
make("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(24, 1),
    BackgroundColor3 = C.dark,
    BorderSizePixel = 0,
    ZIndex = 50503,
}, charDragBar)
startDrag(CharPanel, charDragBar)

local charResize = make("TextButton", {
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -4, 1, -22),
    Size = UDim2.fromOffset(26, 26),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 50505,
}, CharPanel)
stroke(charResize, C.border, 1, 0.2)
applyIcon(make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50506 }, charResize), "maximize-2", C.dim)

local crDrag, crStart, crBase = false, nil, nil
charResize.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
        crDrag = true
        crStart = inp.Position
        crBase = charScale.Scale
    end
end)
UIS.InputChanged:Connect(function(inp)
    if not crDrag then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
        local d = inp.Position - crStart
        charScale.Scale = math.clamp(crBase + (d.X + d.Y) / 400, 0.6, 2)
    end
end)
UIS.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then crDrag = false end
end)

-- main window
HomePanel = make("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.55, 0.5),
    Size = UDim2.fromOffset(520, 350),
    BackgroundColor3 = C.bg,
    BackgroundTransparency = 0.02,
    BorderSizePixel = 0,
    Active = true,
    Visible = false,
    ZIndex = 51000,
}, Root)
stroke(HomePanel, C.border, 1, 0)
local homeScale = Instance.new("UIScale")
homeScale.Scale = 1
homeScale.Parent = HomePanel

local HomeGrid = make("ScrollingFrame", {
    Position = UDim2.fromOffset(14, 14),
    Size = UDim2.new(1, -28, 1, -48),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 2,
    ScrollBarImageColor3 = C.border,
    ScrollingDirection = Enum.ScrollingDirection.X,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 51001,
}, HomePanel)
make("UIGridLayout", {
    CellSize = UDim2.fromOffset(196, 92),
    CellPadding = UDim2.fromOffset(12, 12),
    FillDirection = Enum.FillDirection.Vertical,
    SortOrder = Enum.SortOrder.LayoutOrder,
}, HomeGrid)

local HomeDetail = make("Frame", {
    Position = UDim2.fromOffset(14, 14),
    Size = UDim2.new(1, -28, 1, -48),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 51001,
}, HomePanel)
local backBtn = make("TextButton", {
    Size = UDim2.fromOffset(46, 18),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Text = "返回",
    TextColor3 = C.dim,
    Font = FONT,
    TextSize = 10,
    AutoButtonColor = false,
    ZIndex = 51002,
}, HomeDetail)
stroke(backBtn, C.border, 1, 0.2)
hookButton(backBtn)
local detailTitle = make("TextLabel", {
    Position = UDim2.fromOffset(54, 0),
    Size = UDim2.new(1, -54, 0, 18),
    BackgroundTransparency = 1,
    Text = "",
    TextColor3 = C.text,
    Font = FONT_MED,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 51002,
}, HomeDetail)
local detailList = make("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 26),
    Size = UDim2.new(1, 0, 1, -26),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.border,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 51002,
}, HomeDetail)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, detailList)

local sampleDefs = {
    { type = "Toggle", name = "启用" },
    { type = "Mode", name = "模式", options = { "普通", "智能", "暴力" } },
    { type = "Slider", name = "强度", min = 0, max = 100, value = 50 },
    { type = "Input", name = "文本", value = "示例" },
    { type = "Button", name = "执行" },
}

-- 主面板右侧那一列功能行，按 sampleDefs 里的定义循环生成
-- 想加新控件类型就在这里加分支
local function makeHomeRow(m, idx)
    local def = sampleDefs[(idx - 1) % 5 + 1]
    local row = make("Frame", {
        Size = UDim2.new(1, -6, 0, 34 + (idx % 3) * 4),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 51003,
    }, detailList)
    stroke(row, C.border, 1, 0.35)
    make("TextLabel", {
        Position = UDim2.fromOffset(8, 0),
        Size = UDim2.new(0.45, -8, 1, 0),
        BackgroundTransparency = 1,
        Text = m.name,
        TextColor3 = C.text,
        Font = FONT,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 51004,
    }, row)
    local right = make("Frame", {
        Position = UDim2.new(0.45, 0, 0, 0),
        Size = UDim2.new(0.55, -8, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 51004,
    }, row)

    if def.type == "Toggle" then
        local sw = make("TextButton", {
            Position = UDim2.new(1, -34, 0.5, -8),
            Size = UDim2.fromOffset(30, 16),
            BackgroundColor3 = m.enabled and C.active or C.sub,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 51005,
        }, right)
        stroke(sw, C.border, 1, 0.2)
        local knob = make("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = m.enabled and UDim2.new(1, -13, 0.5, 0) or UDim2.fromOffset(2, 8),
            Size = UDim2.fromOffset(12, 12),
            BackgroundColor3 = m.enabled and C.activeText or C.dim,
            BorderSizePixel = 0,
            ZIndex = 51006,
        }, sw)
        sw.Activated:Connect(function()
            m.enabled = not m.enabled
            sw.BackgroundColor3 = m.enabled and C.active or C.sub
            knob.Position = m.enabled and UDim2.new(1, -13, 0.5, 0) or UDim2.fromOffset(2, 8)
            if m.enabled then
                addFuncItem(m.name, m.name, m.icon)
                showToast(m.name .. " 已开启")
            else
                removeFuncItem(m.name)
                showToast(m.name .. " 已关闭")
            end
            syncModule(m)
        end)
    elseif def.type == "Mode" then
        local modeBtn = make("TextButton", {
            Position = UDim2.new(1, -86, 0.5, -8),
            Size = UDim2.fromOffset(82, 16),
            BackgroundColor3 = C.sub,
            BorderSizePixel = 0,
            Text = def.options[1],
            TextColor3 = C.text,
            Font = FONT,
            TextSize = 10,
            AutoButtonColor = false,
            ZIndex = 51005,
        }, right)
        stroke(modeBtn, C.border, 1, 0.2)
        local mi = 1
        modeBtn.Activated:Connect(function()
            mi = mi % #def.options + 1
            modeBtn.Text = def.options[mi]
        end)
    elseif def.type == "Slider" then
        local track = make("Frame", {
            Position = UDim2.new(1, -96, 0.5, -2),
            Size = UDim2.fromOffset(90, 4),
            BackgroundColor3 = C.sub,
            BorderSizePixel = 0,
            ZIndex = 51005,
        }, right)
        local fill = make("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 51006 }, track)
        local knob = make("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = C.white,
            BorderSizePixel = 0,
            ZIndex = 51007,
        }, track)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
        -- 滑条必须记住是哪一根手指按下来的，
        -- 只认这一根，别的手指划过别的滑条不会把它带跑
        local dragging, dragIn = false, nil
        track.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragIn = i
            end
        end)
        UIS.InputChanged:Connect(function(i)
            if not dragging or i ~= dragIn then return end
            if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
                local r = math.clamp((i.Position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
                fill.Size = UDim2.fromScale(r, 1)
                knob.Position = UDim2.fromScale(r, 0.5)
            end
        end)
        UIS.InputEnded:Connect(function(i) if i == dragIn then dragging = false dragIn = nil end end)
    elseif def.type == "Input" then
        local box = make("TextBox", {
            Position = UDim2.new(1, -110, 0.5, -8),
            Size = UDim2.fromOffset(106, 16),
            BackgroundColor3 = C.sub,
            BorderSizePixel = 0,
            Text = def.value,
            PlaceholderText = "输入...",
            PlaceholderColor3 = C.dark,
            TextColor3 = C.text,
            Font = FONT,
            TextSize = 10,
            ClearTextOnFocus = false,
            ZIndex = 51005,
        }, right)
        stroke(box, C.border, 1, 0.2)
    else
        local runBtn = make("TextButton", {
            Position = UDim2.new(1, -60, 0.5, -8),
            Size = UDim2.fromOffset(56, 16),
            BackgroundColor3 = C.sub,
            BorderSizePixel = 0,
            Text = "执行",
            TextColor3 = C.text,
            Font = FONT_MED,
            TextSize = 10,
            AutoButtonColor = false,
            ZIndex = 51005,
        }, right)
        stroke(runBtn, C.border, 1, 0.2)
        runBtn.Activated:Connect(function()
            showToast(m.name .. " 执行")
        end)
    end
    return row
end

-- 点分类之后刷新右侧内容，切换时带一点过渡
local function openCategory(cat)
    for _, ch in ipairs(detailList:GetChildren()) do
        if ch:IsA("Frame") then ch:Destroy() end
    end
    detailTitle.Text = cat.title
    local col = Columns[cat.id]
    local mods = col and col.modules or {}
    for i, m in ipairs(mods) do
        local row = makeHomeRow(m, i)
        row.LayoutOrder = i
    end
    detailList.CanvasSize = UDim2.new(0, 0, 0, #mods * 44)
    HomeGrid.Visible = false
    HomeDetail.Visible = true
end

local cardCount = 0
for _, cat in ipairs(categoryDefs) do
    local card = make("TextButton", {
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 51002,
    }, HomeGrid)
    stroke(card, C.border, 1, 0)
    hookButton(card)
    local cic = make("ImageLabel", {
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.fromOffset(16, 16),
        BackgroundTransparency = 1,
        ZIndex = 51003,
    }, card)
    applyIcon(cic, cat.icon, C.dim)
    make("TextLabel", {
        Position = UDim2.fromOffset(10, 34),
        Size = UDim2.new(1, -16, 0, 14),
        BackgroundTransparency = 1,
        Text = cat.title,
        TextColor3 = C.text,
        Font = FONT_MED,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 51003,
    }, card)
    card.Activated:Connect(function()
        if not GuiOpen then return end
        openCategory(cat)
    end)
    cardCount += 1
end
HomeGrid.CanvasSize = UDim2.new(0, math.ceil(cardCount / 2) * 208 + 8, 0, 0)

backBtn.Activated:Connect(function()
    HomeDetail.Visible = false
    HomeGrid.Visible = true
end)

function showHome()
    if not HomePanel then return end
    HomeDetail.Visible = false
    HomeGrid.Visible = true
    HomePanel.Visible = true
end

homeBtn.Activated:Connect(function()
    if not GuiOpen then return end
    HomePanel.Visible = not HomePanel.Visible
    if HomePanel.Visible then showHome() end
end)

local dragBarH = 18
local dragBar = make("TextButton", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 0, 1, 0),
    Size = UDim2.new(1, 0, 0, dragBarH),
    BackgroundColor3 = C.header,
    BackgroundTransparency = 0.1,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 51001,
}, HomePanel)
stroke(dragBar, C.border, 1, 0.4)
for i = 1, 3 do
    make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, -3 + (i - 1) * 3),
        Size = UDim2.fromOffset(24, 1),
        BackgroundColor3 = C.dark,
        BorderSizePixel = 0,
        ZIndex = 51002,
    }, dragBar)
end
startDrag(HomePanel, dragBar)

local resizeBtn = make("TextButton", {
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -6, 1, -dragBarH - 6),
    Size = UDim2.fromOffset(28, 28),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    ZIndex = 51008,
}, HomePanel)
stroke(resizeBtn, C.border, 1, 0.2)
applyIcon(make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 51009 }, resizeBtn), "maximize-2", C.dim)

local rzDrag, rzInput, rzStart, rzBase = false, nil, nil, nil
resizeBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        rzDrag = true
        rzInput = input
        rzStart = input.Position
        rzBase = homeScale.Scale
    end
end)
UIS.InputChanged:Connect(function(input)
    if not rzDrag or input ~= rzInput then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        local d = input.Position - rzStart
        homeScale.Scale = math.clamp(rzBase + (d.X + d.Y) / 460, 0.55, 1.9)
    end
end)
UIS.InputEnded:Connect(function(input)
    if not rzDrag or input ~= rzInput then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        rzDrag = false
        rzInput = nil
    end
end)

-- ===== 左下角悬浮开关 =====
-- 能拖，但是有边界，拖不出屏幕
-- 拖动和点击靠 tgMoved 区分：动过就不算点击，不会误开关界面
local tgDragging = false
local tgInput = nil
local tgStart = nil
local tgStartPos = nil
local tgBaseX, tgBaseY = 0, 0
local tgMoved = false

ToggleGuiBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        if tgDragging then return end
        tgDragging = true
        tgInput = input
        tgStart = input.Position
        tgStartPos = ToggleGuiBtn.Position
        local par0 = ToggleGuiBtn.Parent
        local pw0 = par0 and par0.AbsoluteSize.X or 0
        local ph0 = par0 and par0.AbsoluteSize.Y or 0
        tgBaseX = tgStartPos.X.Scale * pw0 + tgStartPos.X.Offset
        tgBaseY = tgStartPos.Y.Scale * ph0 + tgStartPos.Y.Offset
        tgMoved = false
    end
end)

UIS.InputChanged:Connect(function(input)
    if not tgDragging or input ~= tgInput then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - tgStart
        if delta.Magnitude > 8 then
            tgMoved = true
            local vpS = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
            local bw = ToggleGuiBtn.AbsoluteSize.X
            local bh = ToggleGuiBtn.AbsoluteSize.Y
            local nx = math.clamp(tgBaseX + delta.X, 0, math.max(0, vpS.X - bw))
            local ny = math.clamp(tgBaseY + delta.Y, 0, math.max(0, vpS.Y - bh))
            ToggleGuiBtn.Position = UDim2.new(0, nx, 0, ny)
        end
    end
end)

UIS.InputEnded:Connect(function(input)
    if not tgDragging then return end
    if input ~= tgInput then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        tgDragging = false
        tgInput = nil
    end
end)

ToggleGuiBtn.Activated:Connect(function()
    if tgMoved then
        tgMoved = false
        return
    end
    setGuiOpen(not GuiOpen)
end)

for _, col in pairs(Columns) do
    col.visible = false
    col.frame.Visible = false
    col.setCollapsed(true)
end

-- ===== 收藏数据持久化 =====
-- 存在本地文件里，重进游戏还在
-- 文件名写死成 db_favorites.json，想换位置改 FAV_FILE
-- favorites persistence
local HttpService = game:GetService("HttpService")
local FAV_FILE = "db_favorites.json"

-- 读收藏列表，文件不存在就返回空表
local function readFavs()
    local ok, data = pcall(function() return readfile(FAV_FILE) end)
    if not ok or not data or data == "" then return {} end
    local ok2, tbl = pcall(function() return HttpService:JSONDecode(data) end)
    if ok2 and type(tbl) == "table" then return tbl end
    return {}
end

function DB_SaveFavs()
    local list = {}
    for _, m in ipairs(Modules) do
        if m.favorite then table.insert(list, m.name) end
    end
    pcall(function()
        writefile(FAV_FILE, HttpService:JSONEncode(list))
    end)
end

local savedFavs = readFavs()
for _, name in ipairs(savedFavs) do
    for _, m in ipairs(Modules) do
        if m.name == name then m.favorite = true end
    end
end
if Columns["Favorites"] and Columns["Favorites"].rebuild then
    Columns["Favorites"].rebuild()
end
for _, m in ipairs(Modules) do
    for _, data in ipairs(m.rows) do
        if data.syncRow and data.row.Parent then data.syncRow() end
    end
end

function DB_UpdateExtras(v)
    v = v == true
    if ProfileFooter then ProfileFooter.Visible = v end
    if homeBtn then homeBtn.Visible = v end
    if charBtn then charBtn.Visible = v end
    if searchBtn then searchBtn.Visible = v end
    if SearchPanel then SearchPanel.Visible = v end
    if v then
        if HomePanel and DB_HomeWasOpen then HomePanel.Visible = true end
        if CharPanel and DB_CharWasOpen then CharPanel.Visible = true end
    else
        DB_HomeWasOpen = HomePanel and HomePanel.Visible or false
        DB_CharWasOpen = CharPanel and CharPanel.Visible or false
        if HomePanel then HomePanel.Visible = false end
        if CharPanel then CharPanel.Visible = false end
    end
end

setGuiOpen(true)
-- ===== 音乐播放器 =====
-- 左边是音波，右边能展开成一排控制
-- 音波是十几根竖条按正弦起伏，播放和暂停靠定时器起停
local pScreen = Instance.new("ScreenGui")
pScreen.Name = "DB_MusicPlayer"
pScreen.ResetOnSpawn = false
pScreen.IgnoreGuiInset = true
pScreen.DisplayOrder = 100
pcall(function() pScreen.Parent = (gethui and gethui()) or CoreGui end)
if not pScreen.Parent then pScreen.Parent = pg end

local mSound = Instance.new("Sound")
mSound.SoundId = "rbxassetid://1839824930"
mSound.Looped = true
mSound.Volume = 2
mSound.Parent = SoundService
mSound:Play()

local wave = make("Frame", {
    Position = UDim2.fromOffset(14, 38),
    Size = UDim2.fromOffset(250, 52),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Active = false,
    ZIndex = 9,
}, pScreen)
local capBars = {}
for i = 1, 34 do
    local b = make("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromOffset((i - 1) * 7, 52),
        Size = UDim2.fromOffset(4, 3),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        ZIndex = 9,
    }, wave)
    local grad = Instance.new("UIGradient")
    grad.Rotation = 90
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
    })
    grad.Parent = b
    capBars[i] = b
end

local expandBtn = make("TextButton", {
    Position = UDim2.fromOffset(268, 60),
    Size = UDim2.fromOffset(26, 26),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Text = "»",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = FONT_BOLD,
    TextSize = 18,
    AutoButtonColor = false,
    ZIndex = 12,
}, pScreen)

local panel = make("Frame", {
    Position = UDim2.fromOffset(300, 38),
    Size = UDim2.fromOffset(0, 52),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Visible = false,
    ClipsDescendants = true,
    Active = true,
    ZIndex = 10,
}, pScreen)

local panelBg = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(10, 10, 10),
    BackgroundTransparency = 0,
    BorderSizePixel = 0,
    ZIndex = 10,
}, panel)

local idBox = make("TextBox", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.fromOffset(180, 22),
    BackgroundTransparency = 1,
    Text = "1839824930",
    PlaceholderText = "音乐 ID",
    PlaceholderColor3 = Color3.fromRGB(120, 120, 120),
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = FONT,
    TextSize = 12,
    ClearTextOnFocus = false,
    ZIndex = 11,
}, panel)
local idLine = make("Frame", {
    Position = UDim2.fromOffset(0, 23),
    Size = UDim2.fromOffset(180, 1),
    BackgroundColor3 = Color3.fromRGB(255, 255, 255),
    BackgroundTransparency = 0.6,
    BorderSizePixel = 0,
    ZIndex = 11,
}, panel)

local playBtn = make("TextButton", {
    Position = UDim2.fromOffset(0, 28),
    Size = UDim2.fromOffset(48, 20),
    BackgroundTransparency = 1,
    Text = "播放",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = FONT_MED,
    TextSize = 11,
    AutoButtonColor = false,
    ZIndex = 11,
}, panel)
local timeLbl = make("TextLabel", {
    Position = UDim2.fromOffset(54, 28),
    Size = UDim2.fromOffset(126, 20),
    BackgroundTransparency = 1,
    Text = "0:00 / 0:00",
    TextColor3 = Color3.fromRGB(200, 200, 200),
    Font = FONT,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Right,
    ZIndex = 11,
}, panel)

local volLbl = make("TextLabel", {
    Position = UDim2.fromOffset(190, 0),
    Size = UDim2.fromOffset(60, 20),
    BackgroundTransparency = 1,
    Text = "音量",
    TextColor3 = Color3.fromRGB(200, 200, 200),
    Font = FONT,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 11,
}, panel)

local volBox = make("TextBox", {
    Position = UDim2.fromOffset(190, 22),
    Size = UDim2.fromOffset(58, 22),
    BackgroundTransparency = 1,
    Text = "2.0",
    PlaceholderText = "0-2",
    PlaceholderColor3 = Color3.fromRGB(120, 120, 120),
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = FONT,
    TextSize = 11,
    ClearTextOnFocus = false,
    ZIndex = 11,
}, panel)
local volLine = make("Frame", {
    Position = UDim2.fromOffset(190, 44),
    Size = UDim2.fromOffset(58, 1),
    BackgroundColor3 = Color3.fromRGB(255, 255, 255),
    BackgroundTransparency = 0.6,
    BorderSizePixel = 0,
    ZIndex = 11,
}, panel)
volBox.FocusLost:Connect(function()
    local v = tonumber(volBox.Text)
    if not v then v = 2 end
    v = math.clamp(v, 0, 2)
    mSound.Volume = v
    volBox.Text = string.format("%.1f", v)
end)

local expanded = false
expandBtn.Activated:Connect(function()
    expanded = not expanded
    if expanded then
        panel.Visible = true
        TweenService:Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Quint), { Size = UDim2.fromOffset(250, 52) }):Play()
        expandBtn.Text = "«"
    else
        TweenService:Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Quint), { Size = UDim2.fromOffset(0, 52) }):Play()
        expandBtn.Text = "»"
        task.delay(0.26, function() if not expanded then panel.Visible = false end end)
    end
end)

-- 应用配置项，按 id 找到对应模块
local function applyId()
    local id = idBox.Text:match("(%d+)")
    if not id then return end
    mSound:Stop()
    mSound.SoundId = "rbxassetid://" .. id
    mSound:Play()
end

playBtn.Activated:Connect(function()
    if mSound.IsPlaying then
        mSound:Pause()
        playBtn.Text = "播放"
    else
        if mSound.TimePosition <= 0 then applyId() else mSound:Resume() end
        playBtn.Text = "暂停"
    end
end)
idBox.FocusLost:Connect(function()
    applyId()
    playBtn.Text = "暂停"
end)

local function fmt(t)
    t = math.max(0, math.floor(t or 0))
    return string.format("%d:%02d", t // 60, t % 60)
end

RunService.RenderStepped:Connect(function(dt)
    if mSound.TimeLength > 0 then
        timeLbl.Text = fmt(mSound.TimePosition) .. " / " .. fmt(mSound.TimeLength)
    end
    local loud = 0
    if mSound.IsPlaying then
        local ok, v = pcall(function() return mSound.PlaybackLoudness end)
        if ok and v then loud = v end
    end
    local n = math.clamp(loud / 320, 0, 1)
    local t = tick()
    for i, b in ipairs(capBars) do
        local x = i / #capBars
        local wav = (math.sin(x * 7 + t * 5) * 0.5 + 0.5) * (math.sin(x * 13 - t * 3) * 0.5 + 0.5)
        local h = 3 + n * 44 * wav * (math.sin(x * math.pi) ^ 0.4)
        b.Size = UDim2.fromOffset(4, math.max(3, h))
    end
end)

-- ===== FPS / 延迟监视器 =====
-- 独立的一个 ScreenGui，默认贴在音乐播放器右边
-- 整块 Active = false，所以点它是能穿透到底下游戏的
-- 曲线是用一根根细长 Frame 拼出来的，没用任何图片资源 (compact, click-through) =====
local Stats = game:GetService("Stats")
local pScreen2 = Instance.new("ScreenGui")
pScreen2.Name = "DB_PerfMonitor"
pScreen2.ResetOnSpawn = false
pScreen2.IgnoreGuiInset = true
pScreen2.DisplayOrder = 99
pcall(function() pScreen2.Parent = (gethui and gethui()) or CoreGui end)
if not pScreen2.Parent then pScreen2.Parent = pg end

local SAMPLE_COUNT = 50
local PW, PH = 300, 124
local GRAPH_H2 = 62
local TOPH = 30
local AXW = 30

local perf = make("Frame", {
    Position = UDim2.fromOffset(292, 40),
    Size = UDim2.fromOffset(PW, PH),
    BackgroundColor3 = Color3.fromRGB(0, 0, 0),
    BackgroundTransparency = 0.93,
    BorderSizePixel = 0,
    Active = false,
    ZIndex = 5,
}, pScreen2)


local top = make("Frame", {
    Size = UDim2.new(1, 0, 0, TOPH),
    BackgroundTransparency = 1,
    Active = false,
    ZIndex = 6,
}, perf)
local fpsTop = make("TextLabel", {
    Position = UDim2.fromOffset(8, 4),
    Size = UDim2.new(0.5, -10, 0, 14),
    BackgroundTransparency = 1,
    Text = "FPS 高0 低0",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = FONT_MED,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    Active = false,
    ZIndex = 6,
}, top)
local pingTop = make("TextLabel", {
    Position = UDim2.new(0.5, 2, 0, 4),
    Size = UDim2.new(0.5, -10, 0, 14),
    BackgroundTransparency = 1,
    Text = "延迟 高0 低0",
    TextColor3 = Color3.fromRGB(190, 190, 190),
    Font = FONT_MED,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Right,
    Active = false,
    ZIndex = 6,
}, top)

local graph = make("Frame", {
    Position = UDim2.fromOffset(AXW, TOPH),
    Size = UDim2.new(1, -AXW * 2, 0, GRAPH_H2),
    BackgroundColor3 = Color3.fromRGB(0, 0, 0),
    BackgroundTransparency = 0.95,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Active = false,
    ZIndex = 6,
}, perf)

local legend = make("Frame", {
    Position = UDim2.fromOffset(8, PH - 24),
    Size = UDim2.new(1, -16, 0, 20),
    BackgroundTransparency = 1,
    Active = false,
    ZIndex = 6,
}, perf)
make("Frame", {
    Position = UDim2.fromOffset(0, 7),
    Size = UDim2.fromOffset(10, 10),
    BackgroundColor3 = Color3.fromRGB(255, 255, 255),
    BorderSizePixel = 0,
    ZIndex = 6,
}, legend)
make("UIStroke", { Color = Color3.fromRGB(180, 180, 180), Thickness = 1 }, legend:FindFirstChildOfClass("Frame"))
make("TextLabel", {
    Position = UDim2.fromOffset(16, 2),
    Size = UDim2.fromOffset(60, 18),
    BackgroundTransparency = 1,
    Text = "FPS",
    TextColor3 = Color3.fromRGB(220, 220, 220),
    Font = FONT,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 6,
}, legend)
make("Frame", {
    Position = UDim2.fromOffset(80, 7),
    Size = UDim2.fromOffset(10, 10),
    BackgroundColor3 = Color3.fromRGB(0, 0, 0),
    BorderSizePixel = 0,
    ZIndex = 6,
}, legend)
make("UIStroke", { Color = Color3.fromRGB(60, 60, 60), Thickness = 1 }, legend:GetChildren()[3])
make("TextLabel", {
    Position = UDim2.fromOffset(96, 2),
    Size = UDim2.fromOffset(60, 18),
    BackgroundTransparency = 1,
    Text = "延迟",
    TextColor3 = Color3.fromRGB(220, 220, 220),
    Font = FONT,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 6,
}, legend)

local histFps, histPing = {}, {}
for i = 1, SAMPLE_COUNT do histFps[i] = 0 histPing[i] = 0 end
local fpsSeg, pingSeg = {}, {}
for i = 1, SAMPLE_COUNT - 1 do
    fpsSeg[i] = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0, 1, 0, 1),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 7,
    }, graph)
    pingSeg[i] = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0, 1, 0, 1),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 7,
    }, graph)
end

local fps, ping = 0, 0
local fMin, fMax, pMin, pMax = 0, 0, 0, 0
local fRange, pRange = 60, 100
local frames, lastT, lastSample = 0, tick(), 0

local function redraw()
    local W = graph.AbsoluteSize.X
    if W <= 0 then W = PW - AXW * 2 end
    local step = W / (SAMPLE_COUNT - 1)
    for i = 1, SAMPLE_COUNT - 1 do
        local x1, x2 = (i - 1) * step, i * step
        local y1 = GRAPH_H2 - (histFps[i] / fRange) * GRAPH_H2
        local y2 = GRAPH_H2 - (histFps[i + 1] / fRange) * GRAPH_H2
        local dx, dy = x2 - x1, y2 - y1
        local d = math.sqrt(dx * dx + dy * dy)
        local sg = fpsSeg[i]
        sg.Size = UDim2.fromOffset(math.max(1, d + 2), 1)
        sg.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
        sg.Rotation = math.deg(math.atan2(dy, dx))

        local z1 = GRAPH_H2 - (histPing[i] / pRange) * GRAPH_H2
        local z2 = GRAPH_H2 - (histPing[i + 1] / pRange) * GRAPH_H2
        local ex, ey = x2 - x1, z2 - z1
        local ed = math.sqrt(ex * ex + ey * ey)
        local pg2 = pingSeg[i]
        pg2.Size = UDim2.fromOffset(math.max(1, ed + 2), 1)
        pg2.Position = UDim2.fromOffset((x1 + x2) / 2, (z1 + z2) / 2)
        pg2.Rotation = math.deg(math.atan2(ey, ex))
    end
end

RunService.RenderStepped:Connect(function()
    frames += 1
    local now = tick()
    if now - lastT >= 1 then
        fps = math.floor(frames / (now - lastT) + 0.5)
        frames = 0
        lastT = now
        local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
        if ok and v then ping = math.floor(v + 0.5) end
    end
    if now - lastSample >= 0.08 then
        lastSample = now
        table.remove(histFps, 1) table.insert(histFps, fps)
        table.remove(histPing, 1) table.insert(histPing, ping)
        if fMax == 0 then
            fMin, fMax, pMin, pMax = fps, fps, ping, ping
        else
            fMin, fMax = math.min(fMin, fps), math.max(fMax, fps)
            pMin, pMax = math.min(pMin, ping), math.max(pMax, ping)
        end
        fRange = math.max(60, math.ceil(fMax * 1.3 / 10) * 10)
        pRange = math.max(100, math.ceil(pMax * 1.3 / 10) * 10)
        fpsTop.Text = string.format("FPS 高%d 低%d", fMax, fMin)
        pingTop.Text = string.format("延迟 高%d 低%d", pMax, pMin)
        redraw()
    end
end)

--67