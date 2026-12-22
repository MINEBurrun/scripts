-- VARO PVP 暴力战斗机器人  (working build)
-- 游戏：VARO PVP / 瓦罗玩家对战 (PlaceId 112778548846400)
-- 说明：通过客户端 Main 的内部状态直接读取实体并发送攻击动作。
--      攻击动作会携带目标实体 id，客户端不需要用准星射线命中。
--      这样服务器会自行按距离/蓄力判定；实测可越过普通准星命中判定。
-- 需要执行器提供：getgc / getupvalues / setupvalue / task。

if getgenv().__VARO_BOT then
    pcall(function() getgenv().__VARO_BOT.stop = true end)
    pcall(function() getgenv().__VARO_BOT.cleanup() end)
    getgenv().__VARO_BOT = nil
end

local Varo = { version = "0.1" }
local CFG = {
    Enabled = false,
    Key = "G",
    Reach = 6.0,
    SearchRange = 260,
    AutoChase = true,
    AutoJump = true,
    AutoSprint = true,
    AttackInterval = 0,      -- 0 = 按武器攻速自动；否则固定秒数
    FastAttack = false,      -- 无视蓄力快速攻击
    FastInterval = 0.35,
    TargetHud = true,
    AimSmooth = 0,           -- 0 = 立即转向
    AutoEat = true,
    EatHealth = 14,
    AutoWeapon = true,
    AutoPearl = false,
    PearlMin = 10,
    PearlMax = 44,
    PearlCooldown = 1.8,
    Debug = false,
}
Varo.CFG = CFG

do
    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local R = rawget
    local getupvalues = getgenv().getupvalues
    local setupvalue = getgenv().setupvalue
    local getgc = getgenv().getgc
    local Runtime = { ready = false, sessionId = nil, localPlayer = nil, inv = nil, state = nil }
    Varo.Runtime = Runtime

    local function scanTouch()
        for _, v in next, getgc(true) do
            if type(v) == "table" then
                local hooks = R(v, "hooks")
                if type(hooks) == "table" and type(R(v, "actions")) == "table"
                    and type(R(v, "touches")) == "table"
                    and type(R(hooks, "look")) == "function"
                    and type(R(hooks, "press")) == "function" then
                    return v
                end
            end
        end
        return nil
    end

    local function scanLocal()
        local best, bestTick
        for _, v in next, getgc(true) do
            if type(v) == "table" and type(R(v, "prediction")) == "table"
                and R(v, "health") ~= nil and R(v, "attack") ~= nil then
                local h = R(v, "health")
                if type(h) == "number" and h > 0 then
                    local tc = R(v, "tickCount") or 0
                    if not bestTick or tc > bestTick then
                        best = v
                        bestTick = tc
                    end
                end
            end
        end
        return best
    end

    local function scanInventory()
        local fallback
        for _, v in next, getgc(true) do
            if type(v) == "table" and type(R(v, "items")) == "table" and R(v, "selected") ~= nil then
                local n = 0
                for _ in next, R(v, "items") do n = n + 1 end
                if n >= 1 and n <= 40 then return v end
                fallback = fallback or v
            end
        end
        return fallback
    end

    function Runtime.discover()
        local touch = Runtime.touch or getgenv().__VARO_TOUCH_CACHE
        if not touch or type(R(touch, "hooks")) ~= "table" then
            touch = scanTouch()
            getgenv().__VARO_TOUCH_CACHE = touch
        end
        if not touch then
            Runtime.ready = false
            return false, "未找到游戏触控对象"
        end
        Runtime.touch = touch
        local hooks = R(touch, "hooks")
        local keys, mainApi
        for _, fn in next, hooks do
            if type(fn) == "function" then
                for _, v in ipairs(getupvalues(fn) or {}) do
                    if type(v) == "table" then
                        if not keys and type(R(v, "down")) == "table" and type(R(v, "clicks")) == "table" then
                            keys = v
                        end
                        if not mainApi and R(v, "windowFocused") ~= nil and type(R(v, "sendAction")) == "function" then
                            mainApi = v
                        end
                    end
                end
            end
        end
        if not (keys and mainApi) then
            Runtime.ready = false
            return false, "未找到输入状态"
        end
        Runtime.hooks = hooks
        Runtime.keys = keys
        Runtime.mainApi = mainApi
        Runtime.look = R(hooks, "look")
        Runtime.press = R(hooks, "press")
        Runtime.release = R(hooks, "release")
        Runtime.command = RS:WaitForChild("Minecraft"):WaitForChild("Remotes"):WaitForChild("Command")
        Runtime.stateRemote = RS.Minecraft.Remotes.State

        if not Runtime.lpmod then
            local ok, m = pcall(require, Players.LocalPlayer.PlayerScripts.Minecraft.LocalPlayer)
            if ok then Runtime.lpmod = m end
        end
        Runtime.ready = true
        return true
    end

    function Runtime.getState()
        if not Runtime.hooks then return nil end
        for _, fn in next, Runtime.hooks do
            if type(fn) == "function" then
                for _, v in ipairs(getupvalues(fn) or {}) do
                    if type(v) == "table" and type(R(v, "actors")) == "table"
                        and R(v, "health") ~= nil and R(v, "sessionId") ~= nil then
                        return v
                    end
                end
            end
        end
    end

    function Runtime.localPlayerPos()
        local localPlayer = Runtime.localPlayer
        if localPlayer then
            local pred = R(localPlayer, "prediction")
            local st = pred and R(pred, "state")
            local pos = st and R(st, "position")
            if pos then
                return { x = R(pos, "x"), y = R(pos, "y"), z = R(pos, "z") }
            end
        end
        local st = Runtime.state
        local mv = st and R(st, "movement")
        local pos = mv and R(mv, "position")
        if pos then
            return { x = R(pos, "x"), y = R(pos, "y"), z = R(pos, "z") }
        end
    end

    function Runtime.ensure()
        if not Runtime.ready or not Runtime.getState() then
            local ok, err = Runtime.discover()
            if not ok then return false, err end
        end
        local state = Runtime.getState()
        if not state then
            Runtime.state = nil
            return false, "等待比赛状态"
        end
        Runtime.state = state
        local sid = R(state, "sessionId")
        if sid ~= Runtime.sessionId then
            Runtime.sessionId = sid
            Runtime.localPlayer = nil
            Runtime.inv = nil
        end
        if not Runtime.localPlayer or (R(Runtime.localPlayer, "health") or 0) <= 0 then
            if (R(state, "health") or 0) > 0 then
                Runtime.localPlayer = scanLocal()
            end
        end
        if not Runtime.inv or type(R(Runtime.inv, "items")) ~= "table" then
            Runtime.inv = scanInventory()
        end
        return true
    end

    function Runtime.itemIdAt(slot)
        local inv = Runtime.inv
        if not inv then return nil end
        for _, it in next, R(inv, "items") or {} do
            if R(it, "slot") == slot then return R(it, "id"), it end
        end
    end

    function Runtime.findSlot(predicate)
        local inv = Runtime.inv
        if not inv then return nil end
        for _, it in next, R(inv, "items") or {} do
            if predicate(R(it, "id"), it) then return R(it, "slot") end
        end
    end

    function Runtime.selectSlot(slot)
        if not (Runtime.press and Runtime.release and Runtime.inv) then return false end
        local target = "hotbar" .. tostring(slot + 1)
        Runtime.press(target)
        task.wait(0.03)
        pcall(Runtime.release, target, true)
        local t0 = os.clock()
        while os.clock() - t0 < 0.7 do
            if R(Runtime.inv, "selected") == slot then return true end
            task.wait(0.03)
        end
        return false
    end

    function Runtime.releaseInputs()
        local keys = Runtime.keys
        if not keys then return end
        local down = R(keys, "down")
        if type(down) == "table" then
            for k in next, down do down[k] = false end
        end
    end

    function Runtime.setLook(yaw, pitch)
        if Runtime.look and setupvalue then
            pcall(setupvalue, Runtime.look, 1, yaw)
            pcall(setupvalue, Runtime.look, 2, pitch)
        end
    end

    function Runtime.getLook()
        if not Runtime.look then return nil, nil end
        local vals = getupvalues(Runtime.look) or {}
        return tonumber(vals[1]), tonumber(vals[2])
    end

    function Runtime.installResultListener()
        if Runtime.resultConn then return end
        if not Runtime.stateRemote then Runtime.discover() end
        if not Runtime.stateRemote then return end
        Runtime.lastResult = nil
        Runtime.resultConn = Runtime.stateRemote.OnClientEvent:Connect(function(a)
            if type(a) == "table" and rawget(a, "kind") == "attack_result" then
                local h = rawget(a, "hit")
                if type(h) == "table" then
                    Runtime.lastResult = {
                        time = os.clock(),
                        target = rawget(h, "target"),
                        accepted = rawget(h, "accepted") == true,
                        damage = rawget(h, "damage") or 0,
                        critical = rawget(h, "critical") == true,
                        smash = rawget(h, "smash") == true,
                    }
                end
            end
        end)
    end

    function Runtime.cleanup()
        Runtime.releaseInputs()
        if Runtime.resultConn then pcall(function() Runtime.resultConn:Disconnect() end) end
        Runtime.resultConn = nil
    end
end

-- 基础战斗循环（先做能稳定工作的版本）
do
    local Runtime = Varo.Runtime
    local Bot = {
        thread = nil,
        stop = true,
        enabled = false,
        targetId = nil,
        targetName = nil,
        targetHeld = nil,
        distance = nil,
        attackAt = 0,
        attacks = 0,
        hits = 0,
        damage = 0,
        health = 0,
        itemAction = nil,
        eatUntil = 0,
        switchAt = 0,
        chasing = false,
    }
    Varo.Bot = Bot
    local lastResultCount = 0

    local WEAPON_TIER = {
        netherite = 100, diamond = 80, iron = 60, stone = 40, golden = 20, wooden = 10,
    }
    local function weaponScore(id)
        if type(id) ~= "string" then return 0 end
        local lower = string.lower(id)
        local tier = 0
        for name, score in next, WEAPON_TIER do
            if string.find(lower, name, 1, true) then tier = score; break end
        end
        if tier == 0 then tier = 30 end
        if string.find(lower, "sword", 1, true) then return 1000 + tier end
        if string.find(lower, "katana", 1, true) then return 950 + tier end
        if string.find(lower, "mace", 1, true) then return 900 + tier end
        if string.find(lower, "axe", 1, true) then return 800 + tier end
        if string.find(lower, "spear", 1, true) then return 750 + tier end
        if string.find(lower, "trident", 1, true) then return 700 + tier end
        return 0
    end

    local function bestWeaponSlot()
        if not Varo.CFG.AutoWeapon then return nil end
        local inv = Runtime.inv
        if not inv then return nil end
        local best, bestScore
        for _, it in next, rawget(inv, "items") or {} do
            local score = weaponScore(rawget(it, "id"))
            if score > 0 and (not bestScore or score > bestScore) then
                best = rawget(it, "slot")
                bestScore = score
            end
        end
        return best
    end

    local function findItemSlot(needle)
        local inv = Runtime.inv
        if not inv then return nil end
        for _, it in next, rawget(inv, "items") or {} do
            local id = rawget(it, "id")
            if type(id) == "string" and string.find(string.lower(id), needle, 1, true) then
                if (rawget(it, "count") or 0) > 0 then return rawget(it, "slot") end
            end
        end
    end

    local function equipBestWeapon()
        local slot = bestWeaponSlot()
        if slot == nil or not Runtime.inv then return end
        if rawget(Runtime.inv, "selected") == slot then return end
        if os.clock() < (Bot.switchAt or 0) then return end
        local ok = Runtime.selectSlot(slot)
        Bot.switchAt = os.clock() + (ok and 0.2 or 1.0)
    end

    local function eatGoldenApple()
        local slot = findItemSlot("golden_apple")
        if slot == nil then return false end
        Runtime.releaseInputs()
        local weapon = bestWeaponSlot()
        Bot.itemAction = "eat"
        local ok = true
        if rawget(Runtime.inv, "selected") ~= slot then
            ok = Runtime.selectSlot(slot)
        end
        if ok then
            Runtime.press("use")
            local t0 = os.clock()
            while os.clock() - t0 < 2.1 and not Bot.stop and Varo.CFG.Enabled do
                task.wait(0.05)
            end
            pcall(Runtime.release, "use", false)
            task.wait(0.15)
        end
        if weapon ~= nil then
            Runtime.selectSlot(weapon)
        end
        Bot.itemAction = nil
        Bot.eatUntil = os.clock() + 2.2
        return ok
    end

    local function getAttackSpeed(state)
        local sp = Runtime.state and rawget(Runtime.state, "attackSpeed")
        if type(sp) ~= "number" or sp <= 0 then sp = 1.6 end
        return sp
    end

    local function intervalFor(state)
        if Varo.CFG.FastAttack then return math.max(0.08, Varo.CFG.FastInterval) end
        local fixed = Varo.CFG.AttackInterval
        if type(fixed) == "number" and fixed > 0 then return fixed end
        return 1 / getAttackSpeed(state) + 0.07
    end

    local function findTarget(state, pos)
        local best, bestDistance, bestRoster
        local roster = rawget(state, "roster")
        local map = {}
        if type(roster) == "table" then
            for _, r in next, roster do
                local id = rawget(r, "id")
                if id ~= nil then map[id] = r end
            end
        end
        for _, a in next, rawget(state, "actors") or {} do
            local id = rawget(a, "id")
            local r = map[id]
            if r and rawget(r, "spectator") ~= true and (rawget(a, "deathTime") or 0) <= 0 then
                local x, y, z = rawget(a, "x"), rawget(a, "y"), rawget(a, "z")
                if type(x) == "number" and type(y) == "number" and type(z) == "number" then
                    local dx, dy, dz = x - pos.x, (y + 1.2) - (pos.y + 1.62), z - pos.z
                    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                    if d <= Varo.CFG.SearchRange and (not bestDistance or d < bestDistance) then
                        best = a
                        bestDistance = d
                        bestRoster = r
                    end
                end
            end
        end
        return best, bestDistance, bestRoster
    end

    local function aimAt(target, pos)
        local dx = rawget(target, "x") - pos.x
        local dy = (rawget(target, "y") + 1.2) - (pos.y + 1.62)
        local dz = rawget(target, "z") - pos.z
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        if len < 0.0001 then return 0, 0 end
        local yaw = math.deg(math.atan2(-dx, dz))
        local pitch = math.deg(-math.asin(math.clamp(dy / len, -1, 1)))
        Runtime.setLook(yaw, pitch)
        return yaw, pitch
    end

    local function fireAttack(target, yaw, pitch)
        local state = Runtime.state
        if not state then return end
        local action = {
            kind = "attack",
            yaw = yaw,
            pitch = pitch,
            target = rawget(target, "id"),
            miningProtocol = 1,
            miningActive = false,
        }
        action.sessionId = rawget(state, "sessionId")
        action.epoch = rawget(state, "epoch")
        if Runtime.lpmod and Runtime.localPlayer and type(Runtime.lpmod.acknowledge) == "function" then
            pcall(Runtime.lpmod.acknowledge, Runtime.localPlayer, action)
        end
        local ok = pcall(function()
            Runtime.command:FireServer(action)
        end)
        if ok then
            Bot.attacks = Bot.attacks + 1
        end
    end

    local function applySprintOverride()
        local touch = Runtime.touch
        if type(touch) ~= "table" then return end
        if Varo.CFG.Enabled and Varo.CFG.AutoSprint then
            if Varo._touchAutoSprint == nil then
                Varo._touchAutoSprint = rawget(touch, "builtAutoSprint")
            end
            if touch.builtAutoSprint ~= false then touch.builtAutoSprint = false end
        elseif Varo._touchAutoSprint ~= nil then
            touch.builtAutoSprint = Varo._touchAutoSprint
            Varo._touchAutoSprint = nil
        end
    end

    local function setMove(forward, sprint)
        local down = Runtime.keys and rawget(Runtime.keys, "down")
        if type(down) ~= "table" then return end
        down.forward = forward == true
        down.sprint = sprint == true
    end

    local function stopAll()
        Runtime.releaseInputs()
        Bot.targetId = nil
        Bot.targetName = nil
        Bot.distance = nil
    end

    local function updateHudTarget()
        local state, target, roster = Runtime.state, nil, nil
        if state and Bot.targetId then
            for _, a in next, rawget(state, "actors") or {} do
                if rawget(a, "id") == Bot.targetId then target = a break end
            end
            for _, r in next, rawget(state, "roster") or {} do
                if rawget(r, "id") == Bot.targetId then roster = r break end
            end
        end
        if target then
            local held = rawget(target, "held")
            Bot.targetHeld = type(held) == "table" and rawget(held, "id") or nil
            Bot.targetName = roster and rawget(roster, "name") or tostring(Bot.targetId)
        else
            Bot.targetName = nil
            Bot.targetHeld = nil
        end
    end

    function Bot.tick()
        local ok, err = pcall(function()
            applySprintOverride()
            if not Runtime.ready then
                local done, e = Runtime.ensure()
                if not done then return end
            end
            local ready, ensureErr = Runtime.ensure()
            if not ready then
                stopAll()
                return
            end
            local state = Runtime.state
            local localPlayer = Runtime.localPlayer
            if not state or not localPlayer then
                stopAll()
                return
            end
            Bot.health = rawget(state, "health") or 0

            local function active()
                return Varo.CFG.Enabled
                    and rawget(state, "phase") == "active"
                    and rawget(state, "spectator") ~= true
                    and (rawget(state, "health") or 0) > 0
                    and (rawget(localPlayer, "health") or 0) > 0
            end
            if not active() then
                stopAll()
                return
            end

            if Varo.CFG.AutoEat and (rawget(state, "health") or 0) <= Varo.CFG.EatHealth
                and os.clock() >= (Bot.eatUntil or 0) and Bot.itemAction == nil then
                eatGoldenApple()
                Bot.attackAt = 0
                return
            end

            if not Runtime.inv then
                -- 等待库存同步；不阻止视觉目标
            end

            local pos = Runtime.localPlayerPos()
            if not pos then stopAll(); return end
            local target, dist, roster = findTarget(state, pos)
            if not target then
                stopAll()
                return
            end
            Bot.targetId = rawget(target, "id")
            Bot.distance = dist
            updateHudTarget()

            local yaw, pitch = aimAt(target, pos)
            local now = os.clock()
            local inRange = dist <= Varo.CFG.Reach

            if inRange then
                setMove(false, false)
                Bot.chasing = false
            elseif Varo.CFG.AutoChase then
                setMove(true, true)
                Bot.chasing = true
            else
                setMove(false, false)
                Bot.chasing = false
            end

            if not inRange and Varo.CFG.AutoJump then
                local down = Runtime.keys and rawget(Runtime.keys, "down")
                if type(down) == "table" then
                    local nextJump = Bot.nextJump or 0
                    if now >= nextJump then
                        down.jump = true
                        down.jumpAt = now
                        down.jumpEdges = 1
                        Bot.nextJump = now + 0.8
                    else
                        down.jump = false
                    end
                end
            end

            if inRange and now >= Bot.attackAt then
                local weapon = bestWeaponSlot()
                if weapon ~= nil and Runtime.inv and rawget(Runtime.inv, "selected") ~= weapon then
                    if now >= (Bot.switchAt or 0) then
                        Runtime.selectSlot(weapon)
                        Bot.switchAt = os.clock() + 0.15
                        Bot.attackAt = os.clock() + 0.16
                    end
                else
                    fireAttack(target, yaw, pitch)
                    Bot.attackAt = now + intervalFor(state)
                end
            end

            -- 统计服务器回包
            local last = Runtime.lastResult
            if last and last.time ~= lastResultCount then
                lastResultCount = last.time
                if last.accepted then
                    Bot.hits = Bot.hits + 1
                    Bot.damage = Bot.damage + (last.damage or 0)
                end
            end
        end)
        if not ok then
            -- 防止循环线程因单次异常退出
            if Varo.HUD and Varo.HUD.setError then Varo.HUD.setError(tostring(err)) end
        end
    end

    function Bot.start()
        if Bot.thread then return end
        Bot.stop = false
        Bot.thread = task.spawn(function()
            while not Bot.stop do
                Bot.tick()
                task.wait(0.03)
            end
        end)
    end

    function Bot.stopLoop()
        Bot.stop = true
        stopAll()
        Bot.thread = nil
    end

    function Bot.setEnabled(v)
        Varo.CFG.Enabled = v == true
        Bot.enabled = Varo.CFG.Enabled
        if not v then
            stopAll()
            applySprintOverride()
        end
        if Varo.HUD and Varo.HUD.refreshToggle then Varo.HUD.refreshToggle() end
    end

    Bot.setEnabled = Bot.setEnabled
    Varo.Bot = Bot
end

-- 简易 HUD 与移动端开关按钮
do
    local Players = game:GetService("Players")
    local R = rawget
    local HUD = { errorText = nil }
    Varo.HUD = HUD
    local parent = (type(gethui) == "function" and gethui()) or Players.LocalPlayer:WaitForChild("PlayerGui")
    for _, g in ipairs(parent:GetChildren()) do
        if g.Name == "VARO_BOT_HUD" then pcall(function() g:Destroy() end) end
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "VARO_BOT_HUD"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = parent

    local function makeLabel(parentFrame, props)
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.Gotham
        label.TextColor3 = Color3.fromRGB(255, 255, 255)
        label.TextSize = 14
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Size = UDim2.new(1, 0, 0, 18)
        label.Position = UDim2.new(0, 8, 0, 0)
        for k, v in next, props or {} do label[k] = v end
        label.Parent = parentFrame
        return label
    end

    local toggle = Instance.new("TextButton")
    toggle.Name = "ToggleBot"
    toggle.Size = UDim2.fromOffset(132, 34)
    toggle.Position = UDim2.new(0, 10, 0, 76)
    toggle.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
    toggle.BackgroundTransparency = 0.12
    toggle.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 14
    toggle.Text = "VARO BOT: OFF"
    toggle.Active = true
    toggle.Parent = gui
    toggle.MouseButton1Click:Connect(function()
        Varo.Bot.setEnabled(not Varo.CFG.Enabled)
    end)
    HUD.toggle = toggle

    local panel = Instance.new("Frame")
    panel.Name = "TargetPanel"
    panel.Size = UDim2.fromOffset(260, 118)
    panel.Position = UDim2.new(0, 10, 0, 116)
    panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
    panel.BackgroundTransparency = 0.2
    panel.BorderSizePixel = 0
    panel.Visible = CFG.TargetHud
    panel.Parent = gui
    local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = panel

    HUD.name = makeLabel(panel, { Text = "目标：无", TextSize = 15, Font = Enum.Font.GothamBold, Position = UDim2.new(0, 8, 0, 4), Size = UDim2.new(1, 0, 0, 20) })
    HUD.dist = makeLabel(panel, { Text = "距离：-", Position = UDim2.new(0, 8, 0, 26) })
    HUD.held = makeLabel(panel, { Text = "主手：-", Position = UDim2.new(0, 8, 0, 46) })
    HUD.status = makeLabel(panel, { Text = "状态：待机", Position = UDim2.new(0, 8, 0, 66) })
    HUD.extra = makeLabel(panel, { Text = "", Position = UDim2.new(0, 8, 0, 86), TextColor3 = Color3.fromRGB(190, 190, 200), TextSize = 12 })

    function HUD.refreshToggle()
        if CFG.Enabled then
            toggle.Text = "VARO BOT: ON"
            toggle.BackgroundColor3 = Color3.fromRGB(24, 120, 72)
        else
            toggle.Text = "VARO BOT: OFF"
            toggle.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
        end
    end

    function HUD.setError(text)
        HUD.errorText = text
    end

    function HUD.update()
        if HUD.dead then return end
        panel.Visible = CFG.TargetHud == true
        local Bot = Varo.Bot
        local Runtime = Varo.Runtime
        if not Bot then return end
        if Bot.targetName then
            HUD.name.Text = "目标：" .. tostring(Bot.targetName)
            HUD.dist.Text = string.format("距离：%.2f", Bot.distance or 0)
            HUD.held.Text = "主手：" .. tostring(Bot.targetHeld or "-")
        else
            HUD.name.Text = "目标：无"
            HUD.dist.Text = "距离：-"
            HUD.held.Text = "主手：-"
        end
        local mode = CFG.Enabled and (Bot.itemAction and "进食" or (Bot.chasing and "疾跑追击" or "战斗")) or "待机"
        HUD.status.Text = string.format("状态：%s  HP:%s  %s", mode, tostring(math.floor((Bot.health or 0) * 10) / 10), CFG.FastAttack and "快攻" or "蓄力")
        HUD.extra.Text = string.format("出手 %d  命中 %d  伤害 %.1f%s", Bot.attacks or 0, Bot.hits or 0, Bot.damage or 0, HUD.errorText and ("  ERR:" .. HUD.errorText) or "")
    end

    function HUD.cleanup()
        HUD.dead = true
        pcall(function() gui:Destroy() end)
    end
    Varo.HUD = HUD

    task.spawn(function()
        while not HUD.dead do
            HUD.update()
            task.wait(0.1)
        end
    end)
end

-- 主线程与键盘开关
do
    local Varo = Varo
    local UIS = game:GetService("UserInputService")
    local Bot = Varo.Bot
    local Runtime = Varo.Runtime

    if not Runtime.discover() then Runtime.discover() end
    Runtime.installResultListener()
    Bot.start()

    UIS.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode and input.KeyCode.Name == Varo.CFG.Key then
            Bot.setEnabled(not Varo.CFG.Enabled)
        end
    end)

    Varo.setEnabled = function(v) Bot.setEnabled(v) end

    getgenv().__VARO_BOT = {
        stop = false,
        cfg = Varo.CFG,
        bot = Bot,
        runtime = Runtime,
        start = function() Bot.setEnabled(true) end,
        stopBot = function() Bot.setEnabled(false) end,
        cleanup = function()
            Varo.CFG.Enabled = false
            Bot.stopLoop()
            if Varo._touchAutoSprint ~= nil and Runtime.touch then
                Runtime.touch.builtAutoSprint = Varo._touchAutoSprint
                Varo._touchAutoSprint = nil
            end
            pcall(Runtime.cleanup)
            if Varo.HUD then Varo.HUD.cleanup() end
        end,
        state = function()
            local st = Runtime.state
            return {
                enabled = Varo.CFG.Enabled,
                attacks = Bot.attacks,
                hits = Bot.hits,
                damage = Bot.damage,
                targetId = Bot.targetId,
                targetName = Bot.targetName,
                targetHeld = Bot.targetHeld,
                distance = Bot.distance,
                health = Bot.health,
                sessionId = st and rawget(st, "sessionId") or nil,
                phase = st and rawget(st, "phase") or nil,
                lastResult = Runtime.lastResult,
            }
        end,
    }
end
