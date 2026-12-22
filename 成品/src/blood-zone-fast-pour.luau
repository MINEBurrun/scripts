-- blood-zone-fast-pour.luau
-- 血液区域：快速倒油（独立小脚本，不依赖 UI 库）
-- R 键开关；装备 Gasoline 时自动持续倾倒 + 倒油移速加成
--
-- 说明：服务端倒油速率约 1 摊/秒，客户端加不了速；
-- 这里的"快速"= 不用按住 + 倒油时提速铺开。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

if getgenv().__BZPOUR then
    -- 允许重新执行：先关掉旧实例的效果
    pcall(function() getgenv().__BZPOUR.Stop() end)
end

local CONFIG = {
    Enabled = false,
    Speed = 40,        -- 倒油时移动速度
    SendInterval = 0.25,
}

local State = {
    OrigSpeed = nil,
    LastSend = 0,
    Pouring = false,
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

local function Stop()
    local Tool = FindGasTool()
    if Tool then
        local Remote = Tool:FindFirstChild("GasPourState")
        if Remote then
            pcall(function() Remote:FireServer(false) end)
        end
    end
    State.Pouring = false
    local Char = LocalPlayer.Character
    local Humanoid = Char and Char:FindFirstChildOfClass("Humanoid")
    if Humanoid and State.OrigSpeed then
        Humanoid.WalkSpeed = State.OrigSpeed
    end
    State.OrigSpeed = nil
end

local function SetEnabled(v)
    CONFIG.Enabled = v
    if not v then
        Stop()
    end
end

local function Tick()
    if not CONFIG.Enabled then
        return
    end

    local Char = LocalPlayer.Character
    if not Char then
        return
    end

    local Tool = Char:FindFirstChild("Gasoline")
    if not Tool then
        -- 没拿在手上：先停掉
        if State.Pouring then
            Stop()
        end
        return
    end

    local Remote = Tool:FindFirstChild("GasPourState")
    if not Remote then
        return
    end

    local Humanoid = Char:FindFirstChildOfClass("Humanoid")
    if Humanoid then
        if not State.OrigSpeed then
            State.OrigSpeed = Humanoid.WalkSpeed
        end
        if CONFIG.Speed > 0 and Humanoid.WalkSpeed ~= CONFIG.Speed then
            Humanoid.WalkSpeed = CONFIG.Speed
        end
    end

    local Now = os.clock()
    if Now - State.LastSend >= CONFIG.SendInterval then
        State.LastSend = Now
        pcall(function() Remote:FireServer(true) end)
        State.Pouring = true
    end
end

UserInputService.InputBegan:Connect(function(Input, Processed)
    if Processed then return end
    if Input.KeyCode == Enum.KeyCode.R then
        SetEnabled(not CONFIG.Enabled)
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    -- 复活后原速度失效
    State.OrigSpeed = nil
    State.Pouring = false
end)

RunService.RenderStepped:Connect(function()
    pcall(Tick)
end)

getgenv().__BZPOUR = {
    Config = CONFIG,
    State = State,
    SetEnabled = SetEnabled,
    Stop = Stop,
    FindGasTool = FindGasTool,
}

print("[BZPOUR] loaded: R 键开关快速倒油")
return "loaded"
