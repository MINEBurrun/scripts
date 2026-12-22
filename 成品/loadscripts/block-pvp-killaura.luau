-- block-pvp-killaura.luau  v3.4
-- 游戏：[决斗！] 屏蔽玩家对战 / BLOCK PVP (placeId 104293512812895)
-- 独立 KillAura：
--   · 静默：镜头不动，只发指向目标的攻击包
--   · 旋转：通过游戏相机 setter 真实转向目标（可调平滑）
--   · 目标选择：玩家/假人/怪物、最近/血最少/准星最近/随机、目标锁定
--   · 目标信息卡：头像、名字、心数、护甲值、四件护甲+主手图标、血条、受击动画
--   · 自动水晶：按 LiquidBounce 的 CrystalAura 结构重写——每 tick 扫描已有底座/水晶，
--     算对敌/对己伤害，Place / Destroy / BasePlace 用独立计时器；不再用固定连招和阻塞等待。
--     v1.5 并发放置底座：一个 tick 内连续发多个 client_request_place_block（BaseBatch，默认 3），
--     不等待逐个服务端确认；实测同帧 4 个黑曜石请求全部被确认。Luau 线程是协作式，
--     这里加速来自批量发包，不是真正并行执行。
--     C 键开关（默认关）。协议按客户端实现，服务端时序仍以实测为准。
--   · 锚光环（AnchorAura，v1.6）：参考 Meteor/Wurst 的 AnchorAura。扫描附近的
--     Blast Anchor（respawn_anchor），用 Glow Block（glowstone）主手充能，
--     再用主手任意非 Glow Block 物品引爆；没有可用锚时可在目标附近自动放锚。
--     爆心在锚所在格中心，伤害/自伤使用 Anchor 的 ExplosionPower=5。
--   · 自动补货（v1.6）：CrystalAura 开启时，若快捷栏缺少黑曜石或 Blast Crystal，
--     且背包里有，则自动与空快捷栏槽交换；不会替换快捷栏里已有的其他物品。
--   · 剑击飞（v1.7）：目标被黑曜石围成盒子时，CrystalAura 先切剑、等蓄力、
--     用 knockback 剑把目标击出盒子，再继续 Place/Destroy；只对真正的盒子目标触发。
--   · 锚光环挡板（v1.7）：锚即将充能/引爆前，在自己和锚之间放一个方块降低自伤；
--     挡板位置先用伤害模型筛选，确认不挡住对敌伤害后才放。
--   · 静默切槽（v1.8）：放黑曜石/水晶/锚/挡板时，只给服务端发
--     client_request_select_slot，动作后立即切回原槽；本地快捷栏和手部模型不切。
--     仿 LiquidBounce 的 SilentHotbar：服务端选中槽与客户端显示槽分开。
--   · 鬼手放置（v1.8）：黑曜石底座、锚、挡板的放置不要求视线；从目标格中心向
--     支撑邻居打短射线，合成 faceNormal/hitHeight/worldFolder。方块/锚可隔墙放；
--     水晶的 client_request_item_use 仍必须镜头对准，当前协议做不到无镜头水晶。
--   · 自动重锤（AutoMace，v2.0）：默认“鞘翅”模式。自动确认/装备滑翔翼，双击跳
--     进入滑翔，持续朝目标所在一侧/上方追击，贴到目标上方后再切 Mace 下落重击。
--     v2.0 修复：飞行中只有真正贴近目标、且高于目标时才换胸甲；目标过远/飞行中
--     不会在半路停滑翔。目标在天上也锁定并持续追；命中后若目标还活着且在空中，
--     自动重新展开滑翔翼追上去再锤。烟花沿用 SilentHotbar，本地保持 Mace；最老的
--     Wind Orb 起跳路径保留为“风弹”模式。参考同游戏 Block PVP 开源脚本的自动烟花
--     用法和本作 MovementPhysics/RocketController 的滑翔、火箭规则。
--     实测滑翔中重锤不触发 smash，所以下砸前把胸甲换成快捷栏备用胸甲来停滑翔。
--   · 配置保存（v2.1）：把整个 CFG 递归保存到执行器本地文件，支持多个命名配置，
--     可在面板“配置”页保存 / 覆盖 / 选择加载 / 删除。保存后会回读校验配置字段与
--     UI 状态，加载时递归补齐新版本新增的默认项。
--   · 辅助：无击飞/击退、自动金苹果、自动副手图腾；参考 LiquidBounce 的
--     Velocity / AutoGapple / Offhand(AutoTotem) 思路，适配本作网络包与库存接口。
--   · 暴力剑（SwordAura，v3.4）：全自动剑战。参考 LiquidBounce KillAura 的
--     Criticals（Smart）/ AutoBlocking：提前起跳，满蓄力且下落/停冲刺时暴击出手；
--     副手在盾/图腾间自动切换，攻击间隙举盾；力量/迅捷喷溅药水、金苹果、绕圈走位；
--     末影珍珠按目标速度预测落点，一颗未落地/未超时前不再丢下一颗；可放蜘蛛网，
--     寻路用本地格网按身体宽度避开蜘蛛网，被困时优先用水桶冲网并回收水源，没有水再剑破；
--     被网住或刚放网的目标优先锁定，避免切走。V 键开关，面板“剑”页配置。
--     v3.4：搜索范围 32 / 锁定追击 48；无视线也能锁定并交给 3D A*（平走/跳台阶/下落/
--     搭桥/原地垫高）；参考 open-zio Scaffold 的 Offset/Tower，沿路径预搭桥面并安全
--     等服务器确认；目标被实体墙挡住时自动挖开阻挡块；水桶倒水后等空桶同步再回填。
--     v3.4 补丁：3D 调试渲染（A* 路径/搭路预览/目标框/距离圈/挖墙/水源/珍珠/蛛网，按
--     studsPerBlock 转到世界坐标）；统一格坐标与世界 studs——水桶回填/挖墙保留/蜘蛛网
--     距离用格坐标，aimAtPoint 也用格坐标；水桶回填闭环已实测（waterUses/waterFills=1）。
--     参考 Baritone（男中音）A* 的最佳节点分段回退：完整路径超出搜索边界/展开预算时
--     返回 path.partial 先走一段，执行器到段尾后继续下一段；NavRange 默认 48、搜索 R=5。
--   · 重锤（Mace，v1.4）：
--     MaceAura（重锤光环）：只在真正下落、离地且格数≥1.5时切锤/用锤打；
--       参考 LiquidBounce MaceKill 的“只在下落中才吃 smash”判定，但本作攻击包
--       没有自己的下落字段，服务端按 client_request_move 的位置计算，所以这里用真实下落。
--     AutoMace（自动重锤）：自动取 Wind Orb（风弹）朝脚下丢 → 切锤 → 下落够高再打，
--       可连续循环；Wind Burst 的自身弹起窗口会临时绕过 NoKnockback。
-- 攻击协议（来自客户端 CombatController / Network 反编译）：
--   Network.Fire("client_request_attack_5", targetId, hitPoint - target.position,
--                lastUpdateTick, target.position, lookTurn, target.fromUpdateTick)
--   lookTurn=180 是游戏自带的 ANY_TURN（点击/触屏瞄准时也这样发），静默模式用它跳过相机转向校验。
-- 本脚本不含 Aimbot/ESP/自动矿机/背包/移速等；只挖近战目标身边的阻挡块。
if getgenv().__BPKA_cleanup then
    pcall(getgenv().__BPKA_cleanup)
    getgenv().__BPKA_cleanup = nil
end
if getgenv().__BPKA_Window then
    pcall(function() getgenv().__BPKA_Window:Destroy() end)
    getgenv().__BPKA_Window = nil
end
pcall(function()
    local hui = (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
    for _, g in ipairs(hui:GetChildren()) do
        if g.Name == "BPKA_TargetHud" then
            pcall(function() g:Destroy() end)
        end
    end
end)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local SCRIPT_VERSION = "3.4"

local function reqShared(name)
    local shared = RS:FindFirstChild("Shared")
    local mod = shared and shared:FindFirstChild(name)
    if not mod then return false, nil end
    return pcall(require, mod)
end
local function reqClient(name)
    local client = RS:FindFirstChild("Client")
    local ctrl = client and client:FindFirstChild("Controller_5")
    local mod = ctrl and ctrl:FindFirstChild(name)
    if not mod then return false, nil end
    return pcall(require, mod)
end

local okCfg, GameCfg = reqShared("Config")
local okNet, Network = reqShared("Network")
local okPvp, PvpArea = reqShared("PvpArea")
local okPhysics, Physics = reqShared("MovementPhysics")
local okRay, RayMath = reqShared("RayMath")
local okItems, Items = reqShared("ItemLookup")
local okBlockPlacement, BlockPlacement = reqShared("BlockPlacement")
local okBlocks, Blocks = reqShared("Blocks")
local okCrystalRules, CrystalRules = reqShared("CrystalRules")
local okEnch, Enchantments = reqShared("Enchantments")
local okER, EntityRenderer = reqClient("EntityRenderer")
local okMove, Movement = reqClient("MovementController_5")
local okInv, Inventory = reqClient("InventoryController_5")
local okAttack, AttackStrength = reqClient("AttackStrength")
local okCombat, CombatCtrl = reqClient("CombatController_5")
local okAim, AimTargeting = reqClient("AimTargeting")
local okCamera, Camera = reqClient("CameraController")
local okViewmodel, Viewmodel = reqClient("ViewmodelController")
local okCrystalRenderer, CrystalRenderer = reqClient("CrystalRenderer")

local COMBAT = (okCfg and GameCfg.combat) or {}
local MAX_HP = tonumber(COMBAT.maxHealth) or 20
local BASE_REACH = tonumber(COMBAT.reach) or 3
local TICK_RATE = (okCfg and GameCfg.movement and tonumber(GameCfg.movement.tickRate)) or 20

-- 从 AimTargeting.setLookSetter 的 upvalue 拿到 CameraController 内部 setLook(yaw, pitch)。
-- 兼容 debug.getupvalue 返回 (name, value) 和只返回 value 的执行器。
local lookSetter = nil
if okAim and type(AimTargeting.setLookSetter) == "function" then
    local ok1, a, b = pcall(debug.getupvalue, AimTargeting.setLookSetter, 1)
    if ok1 then
        if type(b) == "function" then
            lookSetter = b
        elseif type(a) == "function" then
            lookSetter = a
        end
    end
end

-- ─────────────────────────────────────────────────────
-- 1. 配置 / 状态
-- ─────────────────────────────────────────────────────
local CFG = {
    Enabled = true,
    Key = "G",
    Hold = false,
    View = "静默",        -- 静默 / 旋转
    RotateSmooth = 0.0,  -- 仅旋转模式：0=立即对准，越大越慢
    Priority = "最近",    -- 最近 / 血最少 / 准星最近 / 随机
    Target = "玩家",       -- 全部 / 玩家 / 假人 / 怪物
    Lock = false,         -- 锁定目标，死亡/离开范围前不切换
    Reach = 3.0,          -- 眼睛到碰撞盒入口；客户端默认近战 3，向前移动可略增
    LosOnly = true,       -- 方块遮挡跳过（复用游戏射线）
    Jitter = false,       -- 攻击间隔加 0~8% 随机
    Swing = true,         -- 挥臂动画/发包
    Debug = false,
    AutoCrystal = {
        Enabled = false,
        Key = "C",
        TargetRange = 4.5,
        PlaceRange = 4.5,       -- 本作建筑 reach；不能超过 4.5
        BreakRange = 4.5,       -- 引爆距离；服务端实际上限待实测
        MinEnemyDamage = 3.0,   -- 护甲/保护减伤后的期望伤害
        MaxSelfDamage = 6.0,    -- 本作满甲时自伤通常高于 LiquidBounce 的 2，留可调
        MinHealth = 6.0,
        AntiSuicide = true,
        Efficient = true,
        -- v3.0 zio 风格伤害策略
        FacePlace = true,       -- 残血目标降低最低伤害阈值（zio FacePlace）
        FacePlaceHealth = 4.0,  -- 目标生命不高于此值时按 0.6 伤害也算合格
        LethalBypass = true,    -- 能直接击杀目标时绕过 MinDamage/MaxSelfDamage/Efficient
        TotemTrade = true,      -- 自己会掉到保护线下但目标必死且本地持有图腾时允许换命
        BasePlace = true,
        BaseMinAdvantage = 2.0,
        Predict = true,
        PlacePredictTicks = 2,
        BreakPredictTicks = 1,
        BasePredictTicks = 4,
        Rotation = true,
        PlaceDelay = 0.0,
        BreakDelay = 0.0,
        BaseDelay = 0.12,       -- 与 LiquidBounce CalcDelay 类似
        BaseBatch = 3,          -- 同帧补底座上限（1=关闭；实测同帧 4 个可确认）
        ScanInterval = 0.05,
        SetDead = false,        -- 实验：本地提前忽略被打水晶 150ms
        IDPredict = false,      -- 实验：放完水晶用预测 id 提前发引爆
        IDPredictOffset = 1,
        DryRun = false,         -- 只扫描/评分，不发包、不切槽、不转镜头（供调试）
        Silent = false,         -- 静默：不转镜头，按计算方向发水晶/引爆包（用户已确认可用）
        AutoRefill = true,      -- 快捷栏缺 obsidian/end_crystal 时从背包交换到空槽
        RefillInterval = 0.25,  -- 自动补货检查/重试间隔（秒）
        SilentHotbar = true,    -- 放置/放水晶：只给服务端发选槽包，不切本地快捷栏
        GhostPlace = true,      -- 黑曜石底座不要求视线，用支撑方块合成放置上下文
        KnockUp = true,         -- 目标被黑曜石围住时先用剑击飞
        KnockUpCharge = 0.9,    -- 剑蓄力达到多少再击飞（0.9≈游戏完整蓄力）
        KnockUpCooldown = 0.4,  -- 击飞后多久内不重复触发（秒）
    },
    AnchorAura = {
        Enabled = false,
        Key = "N",
        TargetRange = 4.5,
        PlaceRange = 4.5,
        BreakRange = 4.5,
        AutoPlace = true,
        MinEnemyDamage = 3.0,
        MaxSelfDamage = 6.0,
        MinHealth = 6.0,
        AntiSuicide = true,
        Efficient = true,
        LethalBypass = true,    -- zio 锚光环：目标会被这一炸击杀时绕过 MaxSelfDamage/Efficient
        Predict = true,
        PlacePredictTicks = 2,
        BreakPredictTicks = 1,
        PlaceDelay = 0.10,
        ChargeDelay = 0.05,
        BreakDelay = 0.05,
        ScanInterval = 0.05,
        Rotation = true,
        Silent = false,
        SelfCover = true,       -- 充能/引爆前在自己和锚之间放一块挡板
        SilentHotbar = true,    -- 放锚/挡板：只给服务端发选槽包，不切本地快捷栏
        GhostPlace = true,      -- 放锚/挡板不要求视线，用支撑方块合成放置上下文
        DryRun = false,
    },
    SpearAura = {
        Enabled = false,
        Key = "K",
        Range = 6.0,            -- 搜索范围；实际命中仍按长矛 attackRange（2~4.5+移动加成）
        Rotation = true,        -- 把镜头转到目标中心，服务端按当前 look 校验更稳
        AutoSwitch = true,      -- 手里不是长矛时自动切到快捷栏里的长矛
        Swing = true,
        Backoff = false,        -- 目标贴到 minReach 内时暂不处理（实验）
    },
    SwordAura = {
        Enabled = false,
        Key = "V",
        SearchRange = 32.0,     -- 追踪/接近范围（findTarget 的搜索半径）
        ChaseRange = 48.0,      -- 已锁定目标的持续追击范围（超过 SearchRange 仍可追）
        AttackRange = 3.0,      -- 真正出手的距离（眼睛到碰撞盒入口）
        Rotation = true,        -- 镜头始终对着目标；盾牌格挡和走位都依赖朝向
        Crit = true,            -- 智能暴击：等满蓄力、跳起、下落且停冲刺时再打
        MinCharge = 0.95,       -- AttackStrength 蓄力阀值
        CritFall = 0.08,        -- 至少下落这么多格才算空中暴击
        PreJumpLead = 0.38,     -- 蓄力还剩这么多秒就提前起跳，让满蓄力和下落同时到位
        PreJumpMargin = 0.25,   -- 距离攻击范围边缘留这么多格；太贴边不起跳
        AutoShield = true,      -- 盾牌自动切到副手，攻击间隙举盾；与图腾自动切换共用副手管理器
        AutoTotemSwap = true,   -- SwordAura 自己把图腾/盾牌在副手之间切换
        TotemHealth = 10.0,     -- 血量降到这个值以下时，副手优先图腾
        ShieldRestoreHealth = 14.0, -- 血量回到这个值以上才换回盾牌
        BlockRange = 4.0,       -- 目标在这个距离内才举盾
        AutoStrafe = true,      -- 贴近/绕圈走位，自动停冲刺
        StrafeInterval = 0.35,  -- 左右绕圈换向间隔（秒）
        Move = true,            -- 自动控制移动（贴近、后退、绕圈）
        AutoPotion = true,      -- 自动丢力量/迅捷喷溅药水（优先 strong）
        PotionRange = 24.0,
        PotionRefreshTicks = 200, -- 效果剩余低于这个 tick 数就补
        PotionDelay = 1.0,      -- 两次药水动作的最小间隔
        AutoGapple = true,      -- SwordAura 开启时也允许 AutoGapple
        EatSafeRange = 6.0,     -- 目标在这个距离内时不自动吃苹果；0=不限制
        EatForceHealth = 8.0,   -- 血量不高于此值时忽略安全距离强制吃；0=永不强制
        RefillPotions = true,   -- 快捷栏没药水时从背包补到空槽
        AxeBreakShield = true,  -- 敌人用盾挡下我们的攻击后，换斧头破盾
        AutoCobweb = true,      -- 对目标脚上放蜘蛛网
        WebMinRange = 3.0,      -- 目标太近不放（避免把自己也罩住）
        WebMaxRange = 4.2,      -- 放网的最大目标距离
        WebCooldown = 1.8,      -- 两次放网的间隔（秒）
        BreakWeb = true,        -- 自己被蜘蛛网黏住时自动打破
        WebBreakTime = 0.55,    -- 破网等待（剑破蜘蛛网约 0.4s，留网络/校验余量）
        UseWaterWeb = true,     -- 被网住时优先用桶水冲掉附近的蜘蛛网
        WaterWebGrace = 0.55,   -- 倒水后等水流清网的宽限时间
        AutoPearl = true,       -- 自动扔末影珍珠追人/拉距离
        PearlMinRange = 5.5,
        PearlMaxRange = 40.0,
        PearlCooldown = 1.4,    -- 两次珍珠的间隔（秒）
        PearlChaseMinHealth = 8.0,
        RefillPearls = true,    -- 快捷栏没珍珠时从背包补
        AutoMine = true,        -- 目标被方块挡住时挖掉阻挡方块
        AutoBuild = true,       -- 3D寻路时允许静默放方块搭桥/垫高
        BuildMaxBlocks = 48,    -- 一次寻路最多消耗的搭路方块
        AutoNav = true,         -- 3D A* 寻路（高低差/隔墙时绕行/搭路）
        NavRange = 48.0,        -- 与 ChaseRange 对齐；超过这个水平距离先正常追击，靠近后再 A*
        NavReplan = 1.5,        -- 导航路径重算间隔（秒）
        ScaffoldBridge = true,  -- 参考 zio Scaffold：提前在路径前方预搭桥面方块
        ScaffoldAhead = 2,      -- 预搭最多看前方几个路径格
        ScaffoldDelay = 0.20,   -- 预搭两次放置的最小间隔（秒）
        ScaffoldTower = true,   -- 参考 zio Scaffold Tower：原地跳起时快速在脚下垫方块
        Render = true,          -- 总开关：游戏内 3D 路径/目标调试渲染
        RenderPath = true,      -- A* 路径节点与连线（按动作着色）
        RenderBuild = true,     -- 路径上待搭方块/支架格预览
        RenderTarget = true,    -- 目标包围框和眼睛到目标的追踪线
        RenderMine = true,      -- 当前挖掘阻挡块
        RenderWater = true,     -- 待收回水源/身体所在水源
        RenderPearl = true,     -- 珍珠瞄准落点与瞄准线
        RenderRange = true,     -- 脚下攻击距离圈
        RenderWeb = true,       -- 当前困住自己的蜘蛛网
    },
    NoKnockback = {
        Enabled = true,
        Velocity = true,        -- 挂起 server_velocity_5（击飞/击退速度包）
        Push = true,            -- 挂起 server_push（实体/爆炸推挤）
    },
    MaceAura = {
        Enabled = false,
        Key = "J",              -- H/M 被游戏占用（键位提示/主菜单）
        AutoSwitch = true,      -- 下落时自动切到最合适的锤
        Mode = "自动",          -- 自动 / 破甲 / 密度 / 风爆
        MinFall = 1.5,          -- 至少下落多少格才出手
        MinCharge = 0.5,        -- 至少多少攻击蓄力才出手（切锤会重置蓄力）
        RestoreSlot = true,     -- 落地后切回下落前槽位
    },
    AutoMace = {
        Enabled = false,
        Key = "U",
        LaunchMode = "鞘翅",    -- 鞘翅 / 风弹
        TargetRange = 4.0,      -- 风弹模式：只在这么近有目标时才自动风弹起跳
        ElytraRange = 128.0,    -- 鞘翅模式：搜索/持续追踪目标的范围
        Height = 15.0,          -- zio：高于目标这么多格（或头顶撞方块）进入下砸
        Smart = true,           -- zio Smart：用 StrikePlanner 仿真选择下砸路线
        Angle = 75.0,           -- zio：飞行时抬头角度（度），近距离反向 yaw
        SwapLead = 6,           -- 本作换胸甲要等属性同步；比计划命中 tick 提前这么多 tick 换甲
        AttackHeight = 8.0,     -- 至少高过目标这么多格才切入俯冲（低于 Height 时提前扑）
        AttackRange = 4.0,      -- 到目标上方这个水平距离内才停滑翔俯冲
        MaxRockets = 32,        -- 每一段滑翔最多用几发烟花；重新展开滑翔翼后重新计数
        RocketInterval = 0.40,  -- zio：两次烟花请求的最小间隔（秒）；有烟花加速时不续
        ChaseTimeout = 20.0,    -- 单段追击最长时间；超时保持滑翔落地，不半路换甲
        Reengage = true,        -- 命中后目标还活着且在空中时，立即重新滑翔追击
        WindBurstChain = true,  -- 有带风爆的 Mace 时优先用它，命中后借自弹重新起飞连击
        EquipGlider = true,     -- 胸甲不是滑翔翼时，若快捷栏有就自动装备
        StopGliding = true,     -- 最后一次加速后停滑翔，再打 smash
        ElytraMinCharge = 0.0,  -- 鞘翅模式：停滑翔后握锤的最低蓄力（默认能打就打）
        MinFall = 1.5,
        MinCharge = 0.5,
        Mode = "自动",          -- 自动 / 破甲 / 密度 / 风爆
        Chain = true,           -- 落地后还有目标就继续下一轮
        RestoreSlot = true,     -- 结束时切回开始前的槽位
    },
    AutoGapple = {
        Enabled = true,
        HealthThreshold = 15.0, -- 当前总生命(含吸收)低于它时吃
        Cooldown = 2.0,         -- 一次吃完后的再次触发冷却（秒）
        RestoreSlot = true,     -- 吃完后切回原槽位
    },
    AutoTotem = {
        Enabled = true,
        OnlyWhenLow = false,
        HealthThreshold = 8.0,
        Interval = 0.2,
    },
    TargetHud = {
        Enabled = true,
        Duration = 5,
        HitAnim = true,
        PlayersOnly = true,
    },
}

-- ─────────────────────────────────────────────────────
-- 1.5 配置保存（v2.1）
--   全部 CFG 递归序列化到执行器本地 JSON，支持多个命名配置。
--   保存后立即回读并递归比对；加载时先全量覆盖 CFG，再补当前版本默认项，
--   最后把当前窗口里带值的控件同步到配置值。配置文件：BPKA/configs/<hex>.json。
-- ─────────────────────────────────────────────────────
local ConfigStore
do
local HttpService = game:GetService("HttpService")
local CONFIG_ROOT = "BPKA"
local CONFIG_DIR = "BPKA/configs"
local CONFIG_MARKER = "BPKA_CONFIG"
local CONFIG_SCHEMA = 1

local function findFileFunction(name)
    local ok, value = pcall(function() return rawget(_G, name) end)
    if ok and type(value) == "function" then return value end
    if type(getgenv) == "function" then
        local okEnv, env = pcall(getgenv)
        if okEnv and type(env) == "table" then
            value = env[name]
            if type(value) == "function" then return value end
            for _, alias in ipairs({ "syn_" .. name, "sunc_" .. name }) do
                value = env[alias]
                if type(value) == "function" then return value end
            end
        end
    end
    return nil
end

local fileWrite = findFileFunction("writefile")
local fileRead = findFileFunction("readfile")
local fileIsFile = findFileFunction("isfile")
local fileIsFolder = findFileFunction("isfolder")
local fileMakeFolder = findFileFunction("makefolder")
local fileList = findFileFunction("listfiles")
local fileDelete = findFileFunction("delfile")

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do
        out[deepCopy(k)] = deepCopy(v)
    end
    return out
end

local function countLeaves(value)
    if type(value) ~= "table" then return 1 end
    local n = 0
    for _, v in pairs(value) do n = n + countLeaves(v) end
    return n
end

local function countKeys(value)
    if type(value) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(value) do n = n + 1 end
    return n
end

local function sameValue(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return false end
    if ta == "number" then
        if a == b then return true end
        local scale = math.max(1, math.abs(a), math.abs(b))
        return math.abs(a - b) <= 1e-9 * scale
    end
    if ta ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not sameValue(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local CFG_DEFAULTS = deepCopy(CFG)

local function fillDefaults(target, defaults)
    for k, def in pairs(defaults) do
        local cur = target[k]
        if cur == nil then
            target[k] = deepCopy(def)
        elseif type(def) == "table" then
            if type(cur) == "table" then
                fillDefaults(cur, def)
            else
                target[k] = deepCopy(def)
            end
        elseif type(cur) ~= type(def) then
            target[k] = deepCopy(def)
        end
    end
end

-- 完整恢复：移除 saved 中不存在的字段，再按 saved 覆盖，最后补默认项。
local function applyCfgValues(target, saved, defaults)
    for k in pairs(target) do
        if saved[k] == nil then target[k] = nil end
    end
    for k, v in pairs(saved) do
        local def = defaults[k]
        if type(v) == "table" and type(def) == "table" and type(target[k]) == "table" then
            applyCfgValues(target[k], v, def)
        elseif def ~= nil and type(v) ~= type(def) then
            target[k] = deepCopy(def)
        else
            target[k] = deepCopy(v)
        end
    end
    fillDefaults(target, defaults)
end

-- 执行器本地文件 API。优先直接全局，其次 getgenv（本机执行器就在这里）。
local function configDirs()
    if not (fileWrite and fileRead and fileIsFile and fileIsFolder
        and fileMakeFolder and fileList and fileDelete) then
        return false, "执行器缺少完整文件 API（writefile/readfile/isfile/isfolder/makefolder/listfiles/delfile）"
    end
    if not fileIsFolder(CONFIG_ROOT) then
        local ok, err = pcall(fileMakeFolder, CONFIG_ROOT)
        if not ok and not fileIsFolder(CONFIG_ROOT) then
            return false, "创建 BPKA 目录失败: " .. tostring(err)
        end
    end
    if not fileIsFolder(CONFIG_DIR) then
        local ok, err = pcall(fileMakeFolder, CONFIG_DIR)
        if not ok and not fileIsFolder(CONFIG_DIR) then
            return false, "创建 BPKA/configs 目录失败: " .. tostring(err)
        end
    end
    return true
end

local function configFileName(name)
    return (string.gsub(name, ".", function(c)
        return string.format("%02x", string.byte(c))
    end))
end

local function configPath(name)
    return CONFIG_DIR .. "/" .. configFileName(name) .. ".json"
end

local function cleanConfigName(name)
    if type(name) ~= "string" then return nil, "配置名必须是文本" end
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then return nil, "配置名不能为空" end
    if string.find(name, "[%z\1-\31]") then
        return nil, "配置名不能包含控制字符"
    end
    if #name > 96 then return nil, "配置名太长（最多 96 字节）" end
    return name
end

-- 当前窗口的取值控件注册表。WindUI 的 AllElements 有索引覆盖 bug，
-- 所以这里在 Tab/Section 方法外包一层，真正把每个控件收集起来。
local uiElements = {}
local uiWrapped = setmetatable({}, { __mode = "k" })
local uiKeyCounts = {}
local uiSnapshotKeys = {}

local function readUIControl(elem)
    local kind = elem.__type
    if kind == "Slider" then
        return elem.Value and elem.Value.Default
    elseif kind == "Colorpicker" then
        local c = elem.Default
        if typeof(c) == "Color3" then
            return { color = c:ToHex(), transparency = elem.Transparency }
        end
        return nil
    elseif kind == "Toggle" or kind == "Dropdown" or kind == "Keybind" or kind == "Input" then
        return deepCopy(elem.Value)
    end
    return nil
end

local function setUIControl(entry, value)
    local elem = entry and entry.elem
    if type(elem) ~= "table" or elem.__type ~= entry.type then return false end
    local kind = entry.type
    if kind == "Toggle" then
        if type(value) ~= "boolean" or type(elem.Set) ~= "function" then return false end
        -- 第二个参数 false：只改控件显示，不触发 Callback（CFG 已经先恢复）。
        elem:Set(value, false)
        return true
    elseif kind == "Slider" then
        if type(value) ~= "number" or type(elem.Set) ~= "function" then return false end
        elem:Set(value)
        return true
    elseif kind == "Dropdown" then
        if type(elem.Select) ~= "function" then return false end
        if type(value) ~= "string" and type(value) ~= "table" then return false end
        elem:Select(value)
        return true
    elseif kind == "Keybind" or kind == "Input" then
        if type(elem.Set) ~= "function" then return false end
        if kind == "Keybind" and type(value) ~= "string" then return false end
        if kind == "Input" and type(value) ~= "string" then return false end
        elem:Set(value)
        return true
    elseif kind == "Colorpicker" then
        if type(value) ~= "table" or type(value.color) ~= "string"
            or type(elem.Update) ~= "function" then return false end
        elem:Update(Color3.fromHex(value.color), value.transparency)
        return true
    end
    return false
end

local function recordUIControl(kind, elem, path, opts)
    if opts and opts.BPKA_Ignore then return end
    if type(elem) ~= "table" then return end
    local title = tostring((opts and opts.Title) or elem.Title or "?")
    local base = path .. "|" .. kind .. "|" .. title
    local n = (uiKeyCounts[base] or 0) + 1
    uiKeyCounts[base] = n
    local key = base .. "#" .. tostring(n)
    uiElements[#uiElements + 1] = {
        key = key,
        type = kind,
        title = title,
        path = path,
        elem = elem,
    }
    uiSnapshotKeys[key] = true
end

local function wrapContainer(container, path)
    if type(container) ~= "table" or uiWrapped[container] then return container end
    uiWrapped[container] = true
    path = path or "?"
    for _, kind in ipairs({ "Toggle", "Slider", "Dropdown", "Keybind", "Input", "Colorpicker" }) do
        local original = container[kind]
        if type(original) == "function" then
            container[kind] = function(self, opts, ...)
                local elem = original(self, opts, ...)
                recordUIControl(kind, elem, path, opts)
                return elem
            end
        end
    end
    local originalSection = container.Section
    if type(originalSection) == "function" then
        container.Section = function(self, opts, ...)
            local section = originalSection(self, opts, ...)
            if type(section) == "table" then
                local title = tostring((opts and opts.Title) or section.Title or "?")
                wrapContainer(section, path .. "|Section|" .. title)
            end
            return section
        end
    end
    return container
end

local function hookWindowTabs(window)
    if type(window) ~= "table" or type(window.Tab) ~= "function" then return false end
    if window.__bpkaTabsHooked then return true end
    window.__bpkaTabsHooked = true
    local originalTab = window.Tab
    window.Tab = function(self, opts, ...)
        local tab = originalTab(self, opts, ...)
        if type(tab) == "table" then
            local title = tostring((opts and opts.Title) or tab.Title or "?")
            wrapContainer(tab, "Tab|" .. title)
        end
        return tab
    end
    return true
end

local function collectUIValues()
    local values = {}
    for _, entry in ipairs(uiElements) do
        local value = readUIControl(entry.elem)
        if value ~= nil then
            values[entry.key] = deepCopy(value)
        end
    end
    return values
end

local function applyUIValues(values)
    if type(values) ~= "table" then return 0, 0, #uiElements end
    local applied, skipped = 0, 0
    for _, entry in ipairs(uiElements) do
        local value = values[entry.key]
        if value ~= nil then
            local ok, setOk = pcall(setUIControl, entry, value)
            if ok and setOk then
                applied = applied + 1
            else
                skipped = skipped + 1
            end
        end
    end
    return applied, skipped, #uiElements
end

ConfigStore = {
    root = CONFIG_ROOT,
    dir = CONFIG_DIR,
    schema = CONFIG_SCHEMA,
    current = nil,
}

function ConfigStore.available()
    return fileWrite ~= nil and fileRead ~= nil and fileIsFile ~= nil
        and fileIsFolder ~= nil and fileMakeFolder ~= nil and fileList ~= nil
        and fileDelete ~= nil
end

function ConfigStore.list()
    local names, seen = {}, {}
    if not ConfigStore.available() then return names end
    local ok, files = pcall(fileList, CONFIG_DIR)
    if not ok or type(files) ~= "table" then return names end
    for _, file in ipairs(files) do
        if type(file) == "string" and string.sub(file, -5) == ".json" then
            local okRead, content = pcall(fileRead, file)
            if okRead and type(content) == "string" then
                local okDecode, doc = pcall(function() return HttpService:JSONDecode(content) end)
                if okDecode and type(doc) == "table" and doc.__bpka == CONFIG_MARKER
                    and type(doc.name) == "string" and not seen[doc.name] then
                    seen[doc.name] = true
                    names[#names + 1] = doc.name
                end
            end
        end
    end
    table.sort(names, function(a, b)
        local la, lb = string.lower(a), string.lower(b)
        if la == lb then return a < b end
        return la < lb
    end)
    return names
end

function ConfigStore.save(name)
    local clean, err = cleanConfigName(name)
    if not clean then return false, err end
    local okDir, dirErr = configDirs()
    if not okDir then return false, dirErr end

    local snapshot = deepCopy(CFG)
    fillDefaults(snapshot, CFG_DEFAULTS)
    local uiValues = collectUIValues()
    local missingUI = #uiElements - countKeys(uiValues)
    if missingUI > 0 then
        return false, string.format("有 %d 个窗口控件当前没有值，保存不完整，已中止", missingUI)
    end
    local doc = {
        __bpka = CONFIG_MARKER,
        schema = CONFIG_SCHEMA,
        script = "block-pvp-killaura",
        scriptVersion = SCRIPT_VERSION,
        savedAt = os.time(),
        name = clean,
        configLeaves = countLeaves(snapshot),
        config = snapshot,
        uiCount = #uiElements,
        ui = uiValues,
    }
    local okEncode, encoded = pcall(function() return HttpService:JSONEncode(doc) end)
    if not okEncode then return false, "配置序列化失败: " .. tostring(encoded) end
    local path = configPath(clean)
    local okWrite, writeErr = pcall(fileWrite, path, encoded)
    if not okWrite then return false, "写入失败: " .. tostring(writeErr) end
    local okRead, back = pcall(fileRead, path)
    if not okRead then return false, "写入后回读失败: " .. tostring(back) end
    if back ~= encoded then
        -- 执行器可能规范化 BOM/换行；解码后仍按内容比对。
        if type(back) ~= "string" or #back == 0 then
            return false, "写入后文件为空"
        end
    end
    local okDecode, decoded = pcall(function() return HttpService:JSONDecode(back) end)
    if not okDecode or type(decoded) ~= "table" then
        return false, "写入后文件无法解析: " .. tostring(decoded)
    end
    if decoded.__bpka ~= CONFIG_MARKER or decoded.name ~= clean then
        return false, "写入后校验失败（文件头/配置名不一致）"
    end
    if type(decoded.config) ~= "table" or not sameValue(decoded.config, snapshot) then
        return false, "写入后校验失败（配置内容不一致）"
    end
    if type(decoded.ui) ~= "table" or not sameValue(decoded.ui, uiValues) then
        return false, "写入后校验失败（UI 状态不一致）"
    end
    if type(decoded.uiCount) ~= "number"
        or decoded.uiCount ~= countKeys(decoded.ui) then
        return false, "写入后校验失败（UI 控件计数不一致）"
    end
    if type(decoded.configLeaves) ~= "number"
        or decoded.configLeaves ~= countLeaves(decoded.config) then
        return false, "写入后校验失败（字段计数不一致）"
    end
    ConfigStore.current = clean
    return true, nil, {
        name = clean,
        path = path,
        bytes = #encoded,
        leaves = doc.configLeaves,
        ui = #uiElements,
    }
end

function ConfigStore.load(name)
    local clean, err = cleanConfigName(name)
    if not clean then return false, err end
    if not ConfigStore.available() then return false, "执行器不支持本地文件保存" end
    local path = configPath(clean)
    if not fileIsFile(path) then return false, "找不到配置：" .. clean end
    local okRead, content = pcall(fileRead, path)
    if not okRead then return false, "读取失败: " .. tostring(content) end
    local okDecode, doc = pcall(function() return HttpService:JSONDecode(content) end)
    if not okDecode or type(doc) ~= "table" then
        return false, "配置损坏，无法解析"
    end
    if doc.__bpka ~= CONFIG_MARKER then return false, "不是本脚本的配置" end
    if type(doc.config) ~= "table" then return false, "配置缺少 config 表" end
    if type(doc.configLeaves) == "number"
        and countLeaves(doc.config) ~= doc.configLeaves then
        return false, "配置字段数不一致（文件可能被截断）"
    end
    applyCfgValues(CFG, deepCopy(doc.config), CFG_DEFAULTS)
    local applied, skipped, total = 0, 0, #uiElements
    if type(doc.ui) == "table" then
        applied, skipped, total = applyUIValues(doc.ui)
    end
    ConfigStore.current = clean
    return true, nil, {
        name = clean,
        path = path,
        leaves = countLeaves(doc.config),
        uiApplied = applied,
        uiSkipped = skipped,
        uiTotal = total,
        savedAt = doc.savedAt,
    }
end

function ConfigStore.delete(name)
    local clean, err = cleanConfigName(name)
    if not clean then return false, err end
    if not ConfigStore.available() then return false, "执行器不支持本地文件删除" end
    local path = configPath(clean)
    if not fileIsFile(path) then return false, "找不到配置：" .. clean end
    local ok, delErr = pcall(fileDelete, path)
    if not ok then return false, "删除失败: " .. tostring(delErr) end
    if fileIsFile(path) then return false, "删除后文件仍然存在" end
    if ConfigStore.current == clean then ConfigStore.current = nil end
    return true, nil, { name = clean, path = path }
end

ConfigStore.hookWindowTabs = hookWindowTabs
ConfigStore.ensureDirs = configDirs
ConfigStore.uiElements = uiElements
ConfigStore.uiValues = collectUIValues
ConfigStore.applyUIValues = applyUIValues
end

local state = {
    keyDown = false,
    target = nil,
    lockedId = nil,
    lastAttackAt = -10,
    lastItemId = nil,
    attacks = 0,
    hits = 0,
    misses = 0,
    lastHurtAt = -10,
    acLastLog = "",
    acLastLogAt = -10,
    spearAttacks = 0,
    spearLastHits = 0,
    spearReason = "",
    spearAimId = nil,
    spearAimAt = 0,
    spearNeedAim = false,
    spearNextAt = 0,
    spearLastAt = -10,
    spearErr = nil,
    acErr = nil,
    acCycles = 0,
    acCrystals = 0,
    acLastCell = nil,
    acPending = nil,
    acWasEnabled = false,
    acSaved = false,
    acPrevSlot = nil,
    acNextScanAt = 0,
    acNextPlaceAt = 0,
    acNextBreakAt = 0,
    acNextBaseAt = 0,
    acKnockUps = 0,
    acNextKnockUpAt = 0,
    acLastKnockUpAt = -10,
    packetSelects = 0,
    acLastActionAt = -10,
    acLastScanMs = 0,
    acScanCount = 0,
    acCandidates = 0,
    acBestEnemy = 0,
    acBestSelf = 0,
    acReason = "",
    acLastAction = nil,
    acPendingBases = {},
    acPendingCrystalCells = {},
    acPendingBreaks = {},
    acDeadUntil = {},
    acPlaceAttempts = 0,
    acPlaceSpawns = 0,
    acBreakAttempts = 0,
    acBaseAttempts = 0,
    acBaseBatchSent = 0,
    acMaxCrystalId = 0,
    acTargetId = nil,
    acBaseSpawns = 0,
    acSelectPackets = 0,
    acSelectFallbacks = 0,
    acSilent = false,
    acRefillLastSlots = {},
    acRefillPending = nil,
    acRefillNextAt = 0,
    acRefillAttempts = 0,
    acRefillSuccess = 0,
    acRefillFails = 0,
    acRefillLastErr = nil,
    invMakeMove = nil,
    anWasEnabled = false,
    anSaved = false,
    anPrevSlot = nil,
    anPending = nil,
    anCellCooldown = {},
    anPlaceCooldown = {},
    anPlaceExpectUntil = 0,
    anNextScanAt = 0,
    anNextPlaceAt = 0,
    anNextChargeAt = 0,
    anNextBreakAt = 0,
    anNextCoverAt = 0,
    anCovers = 0,
    anCoverFailAt = 0,
    anCoveredCells = {},
    anLastActionAt = -10,
    anLastScanMs = 0,
    anScanCount = 0,
    anCandidates = 0,
    anBestEnemy = 0,
    anBestSelf = 0,
    anReason = "",
    anLastAction = nil,
    anPlaces = 0,
    anCharges = 0,
    anExplodes = 0,
    anErr = nil,
    anTargetId = nil,
    sword = {
        active = false, phase = "idle",
        setup = "none", setupAt = 0, setupTries = 0,
        offhandReady = false, setupActive = false,
        useHeld = false, sprintHeld = false, moving = false,
        lastAttackAt = -10, lastAttackTarget = nil, lastTargetId = nil,
        attacks = 0, crits = 0, critsByPlayer = 0, critsTaken = 0,
        jumps = 0, shieldBlocks = 0, shieldBlocksByTarget = 0,
        shieldBreaks = 0, shieldRaises = 0,
        potionTries = 0, potionThrows = 0, strengthUses = 0, speedUses = 0,
        lastPotionAt = -10, lastPotionId = nil, lastPotionErr = nil,
        potionTask = nil, refillPending = nil, refillNextAt = 0,
        refillAttempts = 0, refillSuccess = 0,
        axeUntil = 0, axeTargetId = nil, axeCooldownUntil = 0,
        targetBlockAt = -10, strafeDir = 1, strafeAt = 0,
        charge = 0, entry = nil, dist = nil, targetId = nil,
        jumpAt = 0, critStartAt = 0, critShieldDropped = false,
        fallAt = 0, eatWaitSince = nil,
        offhandSwap = nil, offhandSwaps = 0,
        shieldDisabledUntil = 0, shieldRestoreAt = 0,
        breakingWeb = false, webBreak = nil, webBreaks = 0,
        webBreakCooldownUntil = 0, webSeenAt = 0,
        waterUses = 0, waterFills = 0, webWaterCell = nil,
        webWaterUntil = 0, webWaterRetryAt = 0,
        waterPickupCell = nil, waterPickupUntil = 0, waterPickupAttemptAt = 0,
        waterRecoverUntil = 0, waterSourceMissingAt = nil, waterWaitLogged = false,
        waterOverlapCell = nil, waterOverlapSince = 0,
        waterStepTarget = nil, waterStepSince = 0, waterStepGaveUpUntil = 0,
        waterFillDiag = nil,
        waterFillCalls = 0, waterFillLastCallAt = 0, waterFillAt = 0,
        waterFillEye = nil, waterFillCenter = nil, waterFillPos = nil,
        renderFolder = nil, renderParts = nil, renderNextAt = 0, renderErr = nil,
        buildSlot = nil, buildRefillNextAt = 0, buildRefillPending = nil,
        lastBuildPlaceAt = -10, buildPlaces = 0, buildFails = 0, lastBuildCell = nil,
        lastCobwebAt = -10, cobwebPlaces = 0, cobwebFails = 0,
        lastPearlAt = -10, pearlThrows = 0, pearlTries = 0,
        pearlEscapeAt = -10, pearlTeleportUntil = 0,
        targetVel = nil, targetVelAt = 0,
        attackDelay = 0, lastAttackGap = 0, preJumpAt = 0,
        targetView = nil,
        targetBlocked = false,
        mine = nil, mineBreaks = 0, mineUnavailableUntil = 0,
        nav = nil, navFailUntil = 0, navPlans = 0, navBlocksPlaced = 0,
        navWantedSince = 0,
        scaffoldPrefetches = 0,
        lockId = nil, lockUntil = 0, velTracks = {},
        webAvoidSide = 1, avoidingWeb = false,
        webMap = {}, webMapAt = -10, webMapBounds = nil, webMapCenter = nil,
        pearlHits = 0, lastPos = nil, lastPosAt = 0,
        pearlInFlight = nil,
        lastErr = nil, lastFailAt = -10,
    },
    autoErr = nil,
    autoEat = {
        active = false, phase = "idle", slot = nil, prevSlot = nil,
        expected = nil, startCount = 0, startedAt = 0, duration = 0,
        timeoutAt = 0, nextAt = 0, attempts = 0, consumptions = 0,
        lastErr = nil, sentStart = false,
    },
    autoTotem = {
        nextAt = 0, attempts = 0, successes = 0, lastErr = nil,
    },
    noKnockback = {
        signals = nil, saved = {}, suppressed = {}, error = nil,
    },
    mace = {
        attacks = 0, auraAttacks = 0, autoAttacks = 0, launches = 0,
        smashHits = 0, lastSmashAt = -10, rocketUses = 0,
        allowVelocityUntil = 0,
        -- MaceAura
        auraPrevSlot = nil, auraMaceSlot = nil, auraSwitchedAt = 0,
        -- AutoMace 状态机
        autoPhase = "idle", autoPrevSlot = nil, autoMaceSlot = nil, autoWindSlot = nil,
        autoTargetId = nil, autoLaunchedAt = 0, autoNextLaunchAt = 0,
        autoWindSelectedAt = 0, autoAimAt = 0, autoWindUseAt = 0,
        autoAirAt = 0, autoLook = nil, autoLookRestored = true,
        autoLookRestoreAt = 0, lastErr = nil,
        -- AutoMace v1.9 鞘翅/烟花状态
        autoLaunchMode = nil, autoRocketSlot = nil, autoRocketsUsed = 0,
        autoRocketAt = 0, autoJumpAt = 0, autoJumpCount = 0,
        autoGlideAt = 0, autoEquipAt = 0, autoPhaseAt = 0,
        autoRunRocketUsed = false, autoGliderSlot = nil, autoChestSlot = nil,
        -- AutoMace v2.0 追击/空中连击状态
        autoVelId = nil, autoVelPos = nil, autoVelAt = 0, autoVel = nil,
        autoChaseAt = 0, autoRegearAt = 0, autoDiveAt = 0,
        autoAirAttackAt = 0, autoAimPos = nil, autoGliderReadyAt = 0,
        lastAimPos = nil, lastRocketErr = nil,
        autoMaceWindBurst = false,
        lastAttackFail = nil,
        autoCeilY = nil, autoLastY = nil, autoLastYAt = 0,
        -- v3.0 zio 式 AutoMace
        autoStriking = false, autoOverheadAt = 0, autoOverhead = false,
        autoPlan = nil, rocketBoostExpires = {},
    },
    blockSeq = 1000000 + math.random(0, 500000),
    stopped = false,
    err = nil,
}
local EVENTS = {}
local function now() return os.clock() end
local function logEvent(text)
    EVENTS[#EVENTS + 1] = { t = now(), text = text }
    if #EVENTS > 80 then table.remove(EVENTS, 1) end
    if CFG.Debug then print("[BPKA] " .. text) end
end
local function logThrottled(key, text, interval)
    local t = now()
    if state.acLastLog == key and t - state.acLastLogAt < (interval or 3) then return end
    state.acLastLog = key
    state.acLastLogAt = t
    logEvent(text)
end

local function baseItemId(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local id = string.match(raw, "^([^@]+)") or raw
    if id == "" then return nil end
    return id
end

local function itemDef(raw)
    local id = baseItemId(raw)
    if not id then return nil, nil end
    if okItems and type(Items) == "table" then
        return Items[id], id
    end
    return nil, id
end

-- 快捷栏扫描：InventoryController.getSelectedStack 的 upvalue 里是 slotLookup 表。
-- 服务器更新背包时这张表会被替换，所以每次重新取。
local function getInventoryTable()
    if not (okInv and Inventory.getSelectedStack) then return nil end
    for i = 1, 8 do
        local ok, a, b = pcall(debug.getupvalue, Inventory.getSelectedStack, i)
        if not ok then break end
        local v = type(a) == "string" and b or a
        if type(v) == "table" then
            local numeric = false
            for k in pairs(v) do
                if type(k) == "number" then numeric = true; break end
            end
            if numeric then return v end
        end
    end
    return nil
end

local function findHotbarSlot(pred)
    local inv = getInventoryTable()
    if not inv then return nil, nil end
    for slot = 1, 9 do
        local it = inv[slot]
        if type(it) == "table" and type(it.itemId) == "string"
            and (tonumber(it.count) or 0) > 0 and pred(it.itemId, it) then
            return slot, it
        end
    end
    return nil, nil
end

local function hotbarSlotId(slot)
    local inv = getInventoryTable()
    local it = inv and inv[slot]
    return it and it.itemId or nil
end

local function findLaunchSlot()
    local slot, stack = findHotbarSlot(function(id)
        local def = Items and Items[baseItemId(id) or ""]
        return def and def.kind == "sword" and string.find(id, "knockback", 1, true) ~= nil
    end)
    if slot then return slot, stack end
    slot, stack = findHotbarSlot(function(id)
        local def = Items and Items[baseItemId(id) or ""]
        return def and def.kind == "sword"
    end)
    return slot, stack
end

-- ─────────────────────────────────────────────────────
-- 2. 目标信息卡
-- ─────────────────────────────────────────────────────
local ARMOR_ATTRS = {
    { key = "head", attr = "armorHead" },
    { key = "chest", attr = "armorChest" },
    { key = "legs", attr = "armorLegs" },
    { key = "feet", attr = "armorFeet" },
}
local ARMOR_COUNT = #ARMOR_ATTRS
local SLOT_COUNT = ARMOR_COUNT + 1  -- + 主手武器
local HUD_HEART_ICON = "rbxassetid://81886245946805"
local HUD_ARMOR_ICON = "rbxassetid://93583449929943"

local function viewKind(view)
    if not view then return nil end
    if view.player then return "玩家" end
    if view.mobModel then return "怪物" end
    local ok, dummy = pcall(function() return EntityRenderer.isDummy(view) end)
    if ok and dummy then return "假人" end
    return "其他"
end

local function viewName(view)
    if view.player then
        local n = view.player.DisplayName
        if type(n) == "string" and n ~= "" then return n end
        return view.player.Name
    end
    local model = view.model
    if model then
        local attr = model:GetAttribute("nametagName")
        if type(attr) == "string" and attr ~= "" then return attr end
        return model.Name
    end
    return "?"
end

local function viewGearSource(view)
    if view.player then return view.player end
    return view.model
end

local function readGear(view)
    local source = viewGearSource(view)
    local out = { armor = {}, total = 0, weapon = nil }
    for i, a in ipairs(ARMOR_ATTRS) do
        local raw = source and source:GetAttribute(a.attr) or nil
        local def, id = itemDef(raw)
        local ar = def and def.armor
        local defense = ar and tonumber(ar.defense) or 0
        out.armor[i] = { raw = raw, def = def, id = id, defense = defense }
        out.total = out.total + defense
    end
    local rawW = source and source:GetAttribute("heldItemId") or nil
    local defW, idW = itemDef(rawW)
    out.weapon = { raw = rawW, def = defW, id = idW }
    return out
end

local Hud = {
    targetId = nil,
    target = nil,
    previewView = nil,
    previewUntil = 0,
    previewHit = false,
    shownAt = 0,
    lastSeen = 0,
    missingAt = nil,
    deadAt = nil,
    lastHealth = nil,
    displayHealth = nil,
    hitAt = -10,
    hitDmg = 0,
    lastTick = nil,
    lastGearSig = nil,
    lastAvatarKey = nil,
    lastAvatarUserId = nil,
    popups = {},
    gui = nil,
    panel = nil,
    avatarBox = nil,
    avatar = nil,
    avatarFallback = nil,
    avatarFlash = nil,
    nameLabel = nil,
    distLabel = nil,
    hpLabel = nil,
    armorLabel = nil,
    barFill = nil,
    slots = {},
    gear = nil,
    armorValue = 0,
    heartCount = 0,
    dragConn = nil,
    tickErr = nil,
}

local function hudEnabled()
    return CFG.TargetHud.Enabled or (Hud.previewUntil > 0 and now() < Hud.previewUntil)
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

local function hudStartDrag(panel)
    if Hud.dragConn then
        pcall(function() Hud.dragConn:Disconnect() end)
        Hud.dragConn = nil
    end
    if Hud.dragEndConn then
        pcall(function() Hud.dragEndConn:Disconnect() end)
        Hud.dragEndConn = nil
    end
    local dragging, dragStart, startPos = false, nil, nil
    panel.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = panel.Position
        end
    end)
    Hud.dragEndConn = UIS.InputEnded:Connect(function()
        dragging = false
    end)
    Hud.dragConn = UIS.InputChanged:Connect(function(input)
        if not dragging or not dragStart then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end)
end

local function hudEnsureGui()
    if Hud.gui then return true end
    local ok, err = xpcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "BPKA_TargetHud"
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
        panel.Position = UDim2.fromOffset(8, 58)
        panel.Size = UDim2.fromOffset(460, 92)
        panel.ClipsDescendants = true
        panel.Active = true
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
        uis.Scale = math.clamp(vp.Y / 900, 0.62, 1.15)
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

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Name = "Name"
        nameLabel.BackgroundTransparency = 1
        nameLabel.Position = UDim2.fromOffset(88, 6)
        nameLabel.Size = UDim2.fromOffset(188, 25)
        nameLabel.Font = Enum.Font.GothamSemibold
        nameLabel.TextSize = 19
        nameLabel.TextColor3 = Color3.fromRGB(245, 245, 248)
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.Text = ""
        nameLabel.Parent = panel

        local distLabel = Instance.new("TextLabel")
        distLabel.Name = "Distance"
        distLabel.BackgroundTransparency = 1
        distLabel.Position = UDim2.fromOffset(212, 38)
        distLabel.Size = UDim2.fromOffset(62, 20)
        distLabel.Font = Enum.Font.Gotham
        distLabel.TextSize = 15
        distLabel.TextColor3 = Color3.fromRGB(160, 160, 172)
        distLabel.TextXAlignment = Enum.TextXAlignment.Right
        distLabel.Text = ""
        distLabel.Parent = panel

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
        heart.Position = UDim2.fromOffset(124, 37)
        heart.Size = UDim2.fromOffset(18, 18)
        heart.Image = HUD_HEART_ICON
        heart.ImageColor3 = Color3.fromRGB(255, 60, 72)
        heart.Parent = panel

        local armorLabel = Instance.new("TextLabel")
        armorLabel.Name = "Armor"
        armorLabel.BackgroundTransparency = 1
        armorLabel.Position = UDim2.fromOffset(148, 35)
        armorLabel.Size = UDim2.fromOffset(42, 24)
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
        armorIcon.Image = HUD_ARMOR_ICON
        armorIcon.ImageColor3 = Color3.fromRGB(80, 150, 255)
        armorIcon.Parent = panel

        local slots = {}
        for i = 1, SLOT_COUNT do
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
            barFill.BackgroundColor3 = Color3.fromRGB(240, 190, 70)
            barFill.BackgroundTransparency = 1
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
        Hud.distLabel = distLabel
        Hud.hpLabel = hpLabel
        Hud.armorLabel = armorLabel
        Hud.barFill = barFill
        Hud.slots = slots
        hudStartDrag(panel)
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok then
        warn("[BPKA] 目标卡创建失败: " .. tostring(err))
        return false
    end
    return true
end

local function hudSetAvatar(view)
    local player = view.player
    local key = player and ("u:" .. tostring(player.UserId)) or ("e:" .. tostring(view.id))
    if Hud.lastAvatarKey == key then return end
    Hud.lastAvatarKey = key
    if not Hud.avatar then return end
    Hud.avatar.Image = ""
    Hud.avatarFallback.Text = string.sub(viewName(view), 1, 1)
    Hud.avatarFallback.Visible = true
    if player then
        local uid = player.UserId
        Hud.lastAvatarUserId = uid
        task.spawn(function()
            local ok, content = pcall(function()
                return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
            end)
            if ok and Hud.avatar and Hud.avatar.Parent and Hud.previewView ~= view
                and Hud.lastAvatarUserId == uid and Hud.targetId == view.id
                and type(content) == "string" and content ~= "" then
                Hud.avatar.Image = content
                Hud.avatarFallback.Visible = false
            elseif ok and Hud.avatar and Hud.avatar.Parent and Hud.previewView == view
                and Hud.lastAvatarUserId == uid
                and type(content) == "string" and content ~= "" then
                Hud.avatar.Image = content
                Hud.avatarFallback.Visible = false
            end
        end)
    else
        Hud.lastAvatarUserId = nil
    end
end

local function hudUpdateGear(view)
    local gear = readGear(view)
    Hud.gear = gear
    Hud.armorValue = gear.total
    if Hud.armorLabel then Hud.armorLabel.Text = tostring(gear.total) end
    for i = 1, ARMOR_COUNT do
        local info = gear.armor[i]
        local slot = Hud.slots[i]
        if slot then
            local img = info and info.def and info.def.image or ""
            slot.icon.Image = img
            slot.icon.ImageTransparency = img ~= "" and 0 or 1
            if img ~= "" then
                slot.barFill.BackgroundColor3 = Color3.fromRGB(48, 108, 255)
                slot.barFill.BackgroundTransparency = 0.05
            else
                slot.barFill.BackgroundTransparency = 1
            end
        end
    end
    local weapon = gear.weapon
    local slot = Hud.slots[SLOT_COUNT]
    if slot then
        local img = weapon and weapon.def and weapon.def.image or ""
        slot.icon.Image = img
        slot.icon.ImageTransparency = img ~= "" and 0 or 1
        local hasEnchant = weapon and type(weapon.raw) == "string" and string.find(weapon.raw, "@", 1, true) ~= nil
        slot.barFill.BackgroundColor3 = hasEnchant
            and Color3.fromRGB(255, 208, 72) or Color3.fromRGB(160, 160, 175)
        slot.barFill.BackgroundTransparency = img ~= "" and 0.05 or 1
    end
end

local function hudAddPopup(dmg, at)
    if not (Hud.gui and Hud.panel) then return end
    local label = Instance.new("TextLabel")
    label.Name = "Damage"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(18 + math.random(-7, 7), 34)
    label.Size = UDim2.fromOffset(150, 26)
    label.Font = Enum.Font.GothamBold
    label.TextSize = 20
    label.TextColor3 = Color3.fromRGB(255, 112, 112)
    label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    label.TextStrokeTransparency = 0.2
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = "-" .. tostring(math.floor((tonumber(dmg) or 0) + 0.5))
    label.ZIndex = 8
    label.Parent = Hud.panel
    Hud.popups[#Hud.popups + 1] = { label = label, at = at, x = 18, y = 34 }
    while #Hud.popups > 6 do
        local p = table.remove(Hud.popups, 1)
        if p.label and p.label.Parent then pcall(function() p.label:Destroy() end) end
    end
end

function Hud.touch(view, t)
    if not hudEnabled() then return false end
    if type(view) ~= "table" or not view.id then return false end
    if CFG.TargetHud.PlayersOnly and not view.player then return false end
    t = t or now()
    if Hud.targetId ~= view.id then
        -- 这里可能来自 Heartbeat / 网络回调线程，不能直接 Destroy 实例；
        -- 交给 RenderStepped 里的 Hud.tick 清理。
        Hud.popupClearPending = true
        Hud.targetId = view.id
        Hud.target = view
        Hud.shownAt = t
        Hud.missingAt = nil
        Hud.deadAt = nil
        Hud.displayHealth = nil
        Hud.lastHealth = nil
        Hud.lastGearSig = nil
        Hud.lastAvatarKey = nil
    else
        Hud.target = view
    end
    Hud.lastSeen = t
    return true
end

function Hud.hit(dmg, t)
    if not hudEnabled() then return end
    t = t or now()
    Hud.hitAt = t
    Hud.hitDmg = tonumber(dmg) or 0
    if CFG.TargetHud.HitAnim then
        hudEnsureGui()
        hudAddPopup(Hud.hitDmg, t)
    end
end

function Hud.preview()
    local view = nil
    local best = math.huge
    if okER then
        local myPos = okMove and Movement.getPosition() or Vector3.zero
        for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
            local d = (v.position - myPos).Magnitude
            if d < best and v.health > 0 then
                best = d
                view = v
            end
        end
    end
    if not view then
        local pos = okMove and Movement.getPosition() or Vector3.zero
        view = {
            id = -1,
            player = LP,
            health = MAX_HP,
            pose = "standing",
            scale = 1,
            position = pos,
            preview = true,
        }
    end
    Hud.previewView = view
    Hud.previewUntil = now() + 3
    Hud.previewHit = true
    Hud.lastSeen = now()
    logEvent("目标卡预览: " .. tostring(viewName(view)))
    return true
end

function Hud.tick(t)
    t = t or now()
    if not hudEnabled() then
        if Hud.gui then Hud.gui.Enabled = false end
        return
    end
    if Hud.popupClearPending then
        Hud.popupClearPending = false
        hudClearPopups()
    end
    local view
    local previewing = Hud.previewView and Hud.previewUntil > t
    if previewing then
        view = Hud.previewView
    elseif okER and Hud.targetId then
        view = EntityRenderer.getEntityView(Hud.targetId)
    end
    if Hud.previewUntil > 0 and not previewing then
        Hud.previewView = nil
        Hud.previewUntil = 0
    end
    if not view then
        if Hud.gui then Hud.gui.Enabled = false end
        if Hud.targetId then
            if not Hud.missingAt then Hud.missingAt = t end
            if t - Hud.missingAt > 0.9 then
                Hud.targetId = nil
                Hud.target = nil
                Hud.lastHealth = nil
            end
        end
        return
    end
    Hud.missingAt = nil
    if not previewing and not Hud.target then Hud.target = view end
    if not previewing and Hud.target ~= view then Hud.target = view end
    local health = math.max(0, tonumber(view.health) or 0)
    local duration = tonumber(CFG.TargetHud.Duration) or 5
    if health <= 0 then
        if not Hud.deadAt then Hud.deadAt = t end
        if t - Hud.deadAt > 0.9 then
            if Hud.gui then Hud.gui.Enabled = false end
            Hud.targetId = nil
            Hud.target = nil
            Hud.lastHealth = nil
            return
        end
    else
        Hud.deadAt = nil
    end
    if not previewing and t - (Hud.lastSeen or Hud.shownAt) > duration then
        if Hud.gui then Hud.gui.Enabled = false end
        Hud.targetId = nil
        Hud.target = nil
        Hud.lastHealth = nil
        return
    end
    if not hudEnsureGui() then return end
    Hud.gui.Enabled = true
    hudSetAvatar(view)
    if Hud.nameLabel then Hud.nameLabel.Text = viewName(view) end
    if Hud.distLabel and okMove then
        local myPos = Movement.getPosition()
        local d = (view.position - myPos).Magnitude
        Hud.distLabel.Text = string.format("%.1fm", d)
    end
    Hud.heartCount = math.max(0, math.ceil(health / 2))
    if Hud.hpLabel then Hud.hpLabel.Text = tostring(Hud.heartCount) end
    hudUpdateGear(view)
    local targetFrac = math.clamp(health / math.max(MAX_HP, 1), 0, 1)
    if Hud.displayHealth == nil then Hud.displayHealth = targetFrac end
    local dt = math.clamp(t - (Hud.lastTick or t), 0, 0.1)
    Hud.displayHealth = Hud.displayHealth + (targetFrac - Hud.displayHealth) * math.min(1, dt * 18)
    if math.abs(Hud.displayHealth - targetFrac) < 0.002 then Hud.displayHealth = targetFrac end
    if Hud.barFill then
        Hud.barFill.Size = UDim2.new(math.clamp(Hud.displayHealth, 0, 1), 0, 1, 1)
    end

    -- 血量下降即触发受击动画/伤害数字；静默 KA 与手动攻击共用。
    if not previewing then
        if Hud.lastHealth and health < Hud.lastHealth - 0.01 then
            local dmg = Hud.lastHealth - health
            Hud.hitAt = t
            Hud.hitDmg = dmg
            if CFG.TargetHud.HitAnim then hudAddPopup(dmg, t) end
            if t - state.lastAttackAt < 1.2 then
                state.hits = state.hits + 1
            end
        end
        Hud.lastHealth = health
    else
        Hud.lastHealth = nil
    end

    if previewing and Hud.previewHit then
        Hud.previewHit = false
        hudAddPopup(7, t)
        Hud.hitAt = t
        Hud.hitDmg = 7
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

function Hud.destroy()
    if Hud.dragConn then
        pcall(function() Hud.dragConn:Disconnect() end)
        Hud.dragConn = nil
    end
    if Hud.dragEndConn then
        pcall(function() Hud.dragEndConn:Disconnect() end)
        Hud.dragEndConn = nil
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
    Hud.distLabel = nil
    Hud.hpLabel = nil
    Hud.armorLabel = nil
    Hud.barFill = nil
    Hud.slots = {}
    Hud.targetId = nil
    Hud.target = nil
    Hud.previewView = nil
    Hud.previewUntil = 0
    Hud.previewHit = false
    Hud.lastHealth = nil
    Hud.displayHealth = nil
    Hud.lastAvatarKey = nil
    Hud.lastAvatarUserId = nil
    Hud.lastGearSig = nil
    Hud.hitAt = -10
    Hud.tickErr = nil
end

getgenv().__BPKA = {
    version = SCRIPT_VERSION,
    CFG = CFG,
    state = state,
    events = EVENTS,
    hud = Hud,
    hudPreview = Hud.preview,
    config = ConfigStore,
}
pcall(hudEnsureGui)

-- ─────────────────────────────────────────────────────
-- 3. 目标选择 / 命中点
-- ─────────────────────────────────────────────────────
local function entityBox(view)
    if not (okPhysics and Physics.getPoseHeight) then return nil, nil end
    local scale = tonumber(view.scale) or 1
    local half = Physics.PLAYER_WIDTH / 2 * scale
    local height = Physics.getPoseHeight(view.pose) * scale
    local pos = view.position
    local lo = pos - Vector3.new(half, 0, half)
    local hi = pos + Vector3.new(half, height, half)
    return lo, hi
end

-- 复刻 CombatController.getBlockStopDistance：跳过流体，其余方块视为遮挡。
local function blockStopDistance(origin, dir, maxDist)
    if not (okPhysics and okBlockPlacement and okBlocks) then return nil end
    local direct = Physics.getBlockHitDistance(origin, dir, maxDist)
    local skipped = 0
    for _ = 1, 8 do
        local ok, hit = pcall(BlockPlacement.raycastTarget, origin + dir * skipped, dir, maxDist - skipped)
        if not ok or not hit then return direct end
        local info = Blocks.getBlockInfo(hit.part)
        if not info or info.fluid == nil then
            local d = skipped + hit.distance
            if direct then return math.min(d, direct) end
            return math.min(d, maxDist)
        end
        skipped = skipped + hit.distance + 0.01
        if maxDist <= skipped then return direct end
    end
    return direct
end

-- 与 blockStopDistance 类似，但忽略蜘蛛网；用来判断“目标只是被网挡住”还是真的隔墙。
local function blockStopDistanceIgnoreWeb(origin, dir, maxDist)
    if not (okBlockPlacement and okBlocks) then return nil end
    local skipped = 0
    for _ = 1, 20 do
        local ok, hit = pcall(BlockPlacement.raycastTarget, origin + dir * skipped, dir, maxDist - skipped)
        if not ok or not hit then return nil end
        local info = Blocks.getBlockInfo(hit.part)
        local fluid = info and info.fluid ~= nil
        local isWeb = false
        local okInst, inst = pcall(BlockPlacement.getBlockInstance, hit.part)
        if okInst and inst then
            local okId, id = pcall(BlockPlacement.getBlockItemId, inst)
            if okId and id == "cobweb" then isWeb = true end
        end
        if not isWeb then
            local okName, name = pcall(function() return hit.part.Name end)
            isWeb = okName and type(name) == "string" and name:lower():find("cobweb") ~= nil
        end
        if fluid or isWeb then
            skipped = skipped + hit.distance + 0.02
            if maxDist <= skipped then return nil end
        else
            return skipped + hit.distance
        end
    end
    return nil
end

local function localFightPosition()
    if not okMove then return nil end
    local ok, pos = pcall(Movement.getPosition)
    return ok and pos or nil
end

local function localCanAttack()
    if not (okMove and okER and okNet) then return false end
    if LP:GetAttribute("isInMainMenu") == true then return false end
    if LP:GetAttribute("isFrozen") == true then return false end
    local okUse, using = pcall(Movement.isUsingItem)
    if okUse and using then return false end
    if okInv and Inventory.isOpen then
        local okOpen, open = pcall(Inventory.isOpen)
        if okOpen and open then return false end
    end
    if EntityRenderer.isLocalSpectating and EntityRenderer.isLocalSpectating() then return false end
    if EntityRenderer.isLocalVanished and EntityRenderer.isLocalVanished() then return false end
    local pos = localFightPosition()
    if pos and okPvp and PvpArea.canUseWeaponsAt then
        local ok, can = pcall(PvpArea.canUseWeaponsAt, pos)
        if ok and can == false then return false end
    end
    return EntityRenderer.getLocalEntityId() ~= nil
end

local function targetTypeAllowed(view)
    local kind = viewKind(view)
    if CFG.Target == "全部" then return kind == "玩家" or kind == "假人" or kind == "怪物" end
    if CFG.Target == "玩家" then return kind == "玩家" end
    if CFG.Target == "假人" then return kind == "假人" end
    if CFG.Target == "怪物" then return kind == "怪物" end
    return false
end

local function targetAllowed(view, myPos)
    if not view then return false end
    if (tonumber(view.health) or 0) <= 0 then return false end
    if view.isVanished == true or view.isSpectating == true or view.isInvisible == true then return false end
    if not targetTypeAllowed(view) then return false end
    if view.player then
        local pl = view.player
        if pl:GetAttribute("isInMainMenu") == true then return false end
        if okPvp and PvpArea.canPlayersFight then
            local ok, can = pcall(PvpArea.canPlayersFight, myPos, view.position)
            if ok and can == false then return false end
        end
    elseif view.mobModel then
        if okPvp and PvpArea.canFightInPve then
            local ok, can = pcall(PvpArea.canFightInPve, myPos, view.position)
            if ok and can == false then return false end
        end
    end
    return true
end

local function selectedItemInfo()
    if okInv and Inventory.getSelectedItemInfo then
        local ok, info = pcall(Inventory.getSelectedItemInfo)
        if ok then return info end
    end
    if okAttack and AttackStrength.getAttributeItemInfo then
        local ok, info = pcall(AttackStrength.getAttributeItemInfo)
        if ok then return info end
    end
    return nil
end

local function selectedItemId()
    if okInv and Inventory.getSelectedItemId then
        local ok, id = pcall(Inventory.getSelectedItemId)
        if ok then return id end
    end
    return nil
end

local function reachLimit(info)
    local configured = tonumber(CFG.Reach) or BASE_REACH
    -- 这里只做客户端限距；服务端实际校验仍由服务端决定。
    return math.max(1.0, configured)
end

local function computeCandidate(view, eye, look, limit, aimOverride, ignoreWeb)
    local lo, hi = entityBox(view)
    if not lo or not hi then return nil end
    local center = (lo + hi) * 0.5
    local aim = aimOverride or center
    local toCenter = center - eye
    local distToCenter = toCenter.Magnitude
    local toAim = aim - eye
    local distToAim = toAim.Magnitude
    if distToAim < 1e-4 then return nil end
    local dir = toAim / distToAim
    local entry = RayMath.getRayBoxDistance(eye, dir, lo, hi, limit)
    if not entry then return nil end
    if CFG.LosOnly then
        local blockD
        if ignoreWeb then
            blockD = blockStopDistanceIgnoreWeb(eye, dir, entry)
        else
            blockD = blockStopDistance(eye, dir, entry)
        end
        if blockD and blockD < entry - 0.02 then return nil end
    end
    local hitPoint = eye + dir * entry
    local angle = 0
    if look then
        local d = math.clamp(look:Dot(dir), -1, 1)
        angle = math.acos(d)
    end
    return {
        view = view,
        entry = entry,
        hitPoint = hitPoint,
        dist = distToCenter,
        angle = angle,
        dir = dir,
    }
end

local function scoreCandidate(cand, t)
    if CFG.Priority == "血最少" then
        return (tonumber(cand.view.health) or MAX_HP) * 100 + cand.entry
    elseif CFG.Priority == "准星最近" then
        return cand.angle * 1000 + cand.entry
    elseif CFG.Priority == "随机" then
        local id = cand.view.id
        local c = state.rand and state.rand[id]
        if not c or t - c.t > 0.5 then
            c = { t = t, s = math.random() }
            state.rand = state.rand or {}
            state.rand[id] = c
        end
        return c.s
    end
    return cand.entry
end

local function findTarget(t, rangeOverride)
    if not (okER and okMove and okRay and okPhysics and okNet and okItems) then return nil end
    local myPos = localFightPosition()
    if not myPos then return nil end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return nil end
    local okLook, look = pcall(Movement.getLookVector)
    if not okLook or typeof(look) ~= "Vector3" then look = nil end
    local info = selectedItemInfo()
    local limit = tonumber(rangeOverride) or reachLimit(info)
    local lockedCandidate = nil
    local best, bestScore = nil, math.huge
    local views = EntityRenderer.getEntityViewList_5()
    for _, view in ipairs(views) do
        if targetAllowed(view, myPos) then
            local cand = computeCandidate(view, eye, look, limit)
            if cand then
                if CFG.Lock and state.lockedId == view.id then
                    lockedCandidate = cand
                end
                local sc = scoreCandidate(cand, t)
                if sc < bestScore then
                    best, bestScore = cand, sc
                end
            end
        end
    end
    if lockedCandidate then return lockedCandidate end
    if best then
        if CFG.Lock then state.lockedId = best.view.id end
        return best
    end
    state.lockedId = nil
    return nil
end

-- ─────────────────────────────────────────────────────
-- 4. 攻击 / 转向
-- ─────────────────────────────────────────────────────
local function attackInterval()
    local info = selectedItemInfo()
    local speed = info and tonumber(info.newerAttackSpeed) or 4
    if not speed or speed <= 0 then speed = 4 end
    -- 游戏用 20 tick；normal 攻击路径在本地重置 ticker，这里按相同攻速限速。
    local interval = 1 / speed + 0.05
    if CFG.Jitter then interval = interval * (1 + math.random() * 0.08) end
    return math.max(interval, 0.22)
end

local function fireTarget(cand, t, ignoreInterval)
    if not localCanAttack() then return false end
    if not ignoreInterval and t - state.lastAttackAt < attackInterval() then return false end
    local view = cand.view
    local rel = cand.hitPoint - view.position
    if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local ok, err = pcall(function()
        Network.Fire(
            "client_request_attack_5",
            view.id,
            rel,
            EntityRenderer.getLastUpdateTick(),
            view.position,
            180,  -- Shared.LookSweep.ANY_TURN
            view.fromUpdateTick
        )
    end)
    if not ok then
        logEvent("Fire 失败: " .. tostring(err))
        return false
    end
    state.lastAttackAt = t
    state.attacks = state.attacks + 1
    if okAttack then
        if AttackStrength.resetAttackAndSwitchTickers then
            pcall(AttackStrength.resetAttackAndSwitchTickers)
        end
    end
    if CFG.Debug then
        logEvent(string.format("攻击 E%s %s entry=%.2f hp=%.1f",
            tostring(view.id), tostring(viewName(view)), cand.entry or -1, tonumber(view.health) or -1))
    end
    return true
end

local function rotateCamera(cand, dt)
    if CFG.View ~= "旋转" or not (lookSetter and okCamera and okMove) then return end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye then return end
    local want = cand.hitPoint - eye
    if want.Magnitude < 1e-4 then return end
    local dx, dy, dz = want.X, want.Y, want.Z
    local yaw = math.atan2(-dx, -dz)
    local pitch = math.atan2(dy, math.sqrt(dx * dx + dz * dz))
    local curYaw = Camera.getYaw()
    local curPitch = Camera.getPitch()
    local smooth = math.clamp(tonumber(CFG.RotateSmooth) or 0, 0, 0.95)
    local alpha
    if smooth <= 0.01 then
        alpha = 1
    else
        -- 0.95 时每 1/60s 约 5% 靠近；用 dt 近似保持不同帧率手感一致
        alpha = 1 - math.pow(smooth, math.max(dt or (1 / 60), 0.001) * 60)
    end
    local diffYaw = (yaw - curYaw + math.pi) % (math.pi * 2) - math.pi
    local newYaw = curYaw + diffYaw * alpha
    local newPitch = curPitch + (pitch - curPitch) * alpha
    pcall(lookSetter, newYaw, newPitch)
end

-- ─────────────────────────────────────────────────────
-- 4.5 CrystalAura（按 LiquidBounce 的结构重写）
--   扫描已有水晶/obsidian/bedrock 底座 → 算对敌/对己伤害 → 选最优动作。
--   Place（放水晶）、Destroy（引爆水晶）、BasePlace（补黑曜石）各自计时；
--   不等待服务端 spawn/remove，也不再把“击退剑”放进循环。
-- ─────────────────────────────────────────────────────
local AC_UP = Vector3.new(0, 1, 0)
local AC_FACE_DIRS = {
    Vector3.new(0, -1, 0), Vector3.new(0, 1, 0),
    Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
    Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
}
local AC_POWER = (okCrystalRules and tonumber(CrystalRules.EXPLOSION_POWER)) or 6
local AC_PROT_PER_LEVEL = (okEnch and tonumber(Enchantments.PROTECTION_PER_LEVEL)) or 0.04
local AC_BLAST_POINTS = (okEnch and tonumber(Enchantments.BLAST_PROTECTION_POINTS_PER_LEVEL)) or 2
local AC_MAX_PROTECTION = (okEnch and tonumber(Enchantments.MAX_PROTECTION)) or 0.8

local function cellOf(pos)
    return Vector3.new(math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z))
end

local function acAlive()
    return not state.stopped and CFG.AutoCrystal.Enabled == true
end

local function buildReach()
    return (okCfg and GameCfg.building and tonumber(GameCfg.building.reach)) or 4.5
end

local function acNum(v, fallback)
    local n = tonumber(v)
    if n == nil or n ~= n then return fallback end
    return n
end

local function acReach()
    local build = buildReach()
    local configured = acNum(CFG.AutoCrystal.PlaceRange, build)
    return math.clamp(configured, 0.5, build)
end

local function acTargetRange()
    return math.max(1, acNum(CFG.AutoCrystal.TargetRange, 4.5))
end

local function acBreakRange()
    return math.max(0.5, acNum(CFG.AutoCrystal.BreakRange, 4.5))
end

local function acRotationDelay()
    return 1 / math.max(1, TICK_RATE) + 0.005
end

local function acUsesRotation()
    return CFG.AutoCrystal.Rotation == true
        and CFG.AutoCrystal.Silent ~= true
        and lookSetter ~= nil
end

local function acHeldBase()
    local held = LP:GetAttribute("heldItemId")
    if type(held) == "string" then return baseItemId(held) end
    return nil
end

-- 本地血量：EntityRenderer.isLocalOnFire 的 upvalue 里是 status 表。
-- 执行器的 debug.getupvalue 可能只返回值，也可能返回 (name, value)。
local acStatusCache, acStatusId = nil, nil
local function acFindStatusTable(localId)
    if not (okER and EntityRenderer.isLocalOnFire) then return nil end
    for i = 1, 16 do
        local ok, a, b = pcall(debug.getupvalue, EntityRenderer.isLocalOnFire, i)
        if not ok then break end
        local v = (type(a) == "string" and b ~= nil) and b or a
        if type(v) == "table" and localId and type(v[localId]) == "table"
            and type(v[localId].health) == "number" then
            return v
        end
        if a == nil and b == nil then break end
    end
    return nil
end

local function acLocalHealth()
    if not (okER and EntityRenderer.getLocalEntityId) then return nil, nil end
    local okId, localId = pcall(EntityRenderer.getLocalEntityId)
    if not okId or localId == nil then return nil, nil end
    if acStatusCache and acStatusId ~= localId then acStatusCache = nil end
    local st = acStatusCache and acStatusCache[localId]
    if not st or type(st.health) ~= "number" then
        acStatusCache = acFindStatusTable(localId)
        acStatusId = localId
        st = acStatusCache and acStatusCache[localId]
    end
    if st and type(st.health) == "number" then return st.health, localId end
    return nil, localId
end

local function acEnchantLevel(raw, name)
    if type(raw) ~= "string" then return 0 end
    local suffix = string.match(raw, "@(.+)$")
    if not suffix then return 0 end
    local level = 0
    for part in string.gmatch(suffix, "[^,]+") do
        local n, num = string.match(part, "^([%a_]+)(%d+)$")
        if n == name then level = level + (tonumber(num) or 0) end
    end
    return level
end

local function acGearProfile(gear)
    local prof = { armor = 0, toughness = 0, protection = 0, blastProtection = 0 }
    if not gear or type(gear.armor) ~= "table" then return prof end
    for _, slot in ipairs(gear.armor) do
        local ar = slot.def and slot.def.armor
        if type(ar) == "table" then
            prof.armor = prof.armor + (tonumber(ar.defense) or 0)
            prof.toughness = prof.toughness + (tonumber(ar.toughness) or 0)
        end
        prof.protection = prof.protection + acEnchantLevel(slot.raw, "protection")
        prof.blastProtection = prof.blastProtection + acEnchantLevel(slot.raw, "blastProtection")
    end
    return prof
end

local function acRawExplosionDamage(center, feetPos, exposure, power)
    if not center or not feetPos then return 0 end
    local p = tonumber(power) or AC_POWER
    local radius = p * 2
    local d = (center - feetPos).Magnitude
    if d >= radius then return 0 end
    local f = math.clamp(1 - d / radius, 0, 1) * math.clamp(exposure or 1, 0, 1)
    local raw = (f * f + f) * 7 * p + 1
    return math.max(1, math.floor(raw))
end

local function acApplyDefenses(dmg, prof)
    if dmg <= 0 or not prof then return 0 end
    local armor = prof.armor or 0
    local toughness = prof.toughness or 0
    if armor > 0 then
        local f = 2 + toughness / 4
        local g = math.clamp(armor - dmg / f, armor * 0.2, 20)
        dmg = dmg * (1 - g / 25)
    end
    local epf = (prof.protection or 0) + (prof.blastProtection or 0) * AC_BLAST_POINTS
    local reduction = math.min(AC_MAX_PROTECTION, epf * AC_PROT_PER_LEVEL)
    if reduction > 0 then dmg = dmg * (1 - reduction) end
    return math.max(0, dmg)
end

local function acViewBoxAt(view, pos)
    local scale = tonumber(view.scale) or 1
    if scale <= 0 then scale = 1 end
    local half = Physics.PLAYER_WIDTH / 2 * scale
    local height = Physics.getPoseHeight(view.pose) * scale
    return pos - Vector3.new(half, 0, half), pos + Vector3.new(half, height, half)
end

local function acLocalBoxAt(pos)
    local pose = (okMove and Movement.getPose) and Movement.getPose() or "standing"
    local height = Physics.getPoseHeight(pose)
    local half = Physics.PLAYER_WIDTH / 2
    return pos - Vector3.new(half, 0, half), pos + Vector3.new(half, height, half)
end

local function acExposure(center, lo, hi)
    if not (okBlockPlacement and okBlocks and okPhysics) then return 1 end
    local nx, ny, nz = 3, 5, 3
    local visible, total = 0, 0
    local sx = hi.X - lo.X
    local sy = hi.Y - lo.Y
    local sz = hi.Z - lo.Z
    for ix = 0, nx - 1 do
        for iy = 0, ny - 1 do
            for iz = 0, nz - 1 do
                local sample = Vector3.new(
                    lo.X + sx * ((ix + 0.5) / nx),
                    lo.Y + sy * ((iy + 0.5) / ny),
                    lo.Z + sz * ((iz + 0.5) / nz)
                )
                total = total + 1
                local v = sample - center
                local dist = v.Magnitude
                if dist < 0.05 then
                    visible = visible + 1
                else
                    local dir = v / dist
                    local bd = blockStopDistance(center, dir, dist)
                    if not bd or bd >= dist - 0.03 then
                        visible = visible + 1
                    end
                end
            end
        end
    end
    if total == 0 then return 1 end
    return visible / total
end

local function acDamageAt(center, targetView, targetPos, selfPos, targetProf, selfProf, power)
    if not (okPhysics and targetView) then return 0, 0 end
    local targetLo, targetHi = acViewBoxAt(targetView, targetPos)
    local selfLo, selfHi = acLocalBoxAt(selfPos)
    local expTarget = acExposure(center, targetLo, targetHi)
    local expSelf = acExposure(center, selfLo, selfHi)
    local rawTarget = acRawExplosionDamage(center, targetPos, expTarget, power)
    local rawSelf = acRawExplosionDamage(center, selfPos, expSelf, power)
    return acApplyDefenses(rawTarget, targetProf), acApplyDefenses(rawSelf, selfProf)
end

local function acQualifies(enemyDmg, selfDmg, selfHealth, targetView)
    local cfg = CFG.AutoCrystal
    local targetHealth = targetView and tonumber(targetView.health) or nil
    local lethal = targetHealth ~= nil and targetHealth > 0 and enemyDmg >= targetHealth
    if not (cfg.LethalBypass and lethal) then
        local minEnemy = acNum(cfg.MinEnemyDamage, 0)
        if cfg.FacePlace and targetHealth ~= nil
            and targetHealth <= acNum(cfg.FacePlaceHealth, 4) then
            minEnemy = math.min(minEnemy, 0.6)
        end
        if enemyDmg < minEnemy then
            return false, "对敌伤害不足"
        end
        if selfDmg > acNum(cfg.MaxSelfDamage, 999) then
            return false, "自伤超过上限"
        end
        if cfg.Efficient and enemyDmg <= selfDmg then
            return false, "对敌伤害不高于自伤"
        end
    end
    if cfg.AntiSuicide then
        local minHp = acNum(cfg.MinHealth, 0)
        if not selfHealth then
            return false, "读不到本地血量"
        end
        if selfHealth - selfDmg <= minHp then
            -- zio：预计会死且目标必死时，只要本地手持/副手有图腾就允许换命。
            local hasTotem = false
            local off = LP:GetAttribute("offhandItemId")
            local held = LP:GetAttribute("heldItemId")
            if type(off) == "string" and string.find(off, "totem", 1, true) then hasTotem = true end
            if type(held) == "string" and string.find(held, "totem", 1, true) then hasTotem = true end
            local wouldDie = selfDmg >= selfHealth - 0.01
            if not (cfg.TotemTrade and lethal and wouldDie and hasTotem) then
                return false, "会把自己炸到安全线以下"
            end
        end
    end
    return true
end

-- ── 目标被黑曜石围住（盒子）时，用剑击飞再继续水晶 ──
-- 只认玩家放下的整格硬方块；地图装饰/流体不算，避免把普通掩体当盒子。
local AC_KNOCK = {}
do
local AC_BOX_OBSIDIAN = { obsidian = true, crying_obsidian = true, bedrock = true }
local AC_BOX_MIN_OBSIDIAN = 4
local AC_BOX_MIN_SOLID = 6

local function acPlacedCellId(cell)
    if not okBlockPlacement then return nil end
    local ok, model = pcall(BlockPlacement.getPlacedBlockAt, cell)
    if not ok or not model then return nil end
    local okId, id = pcall(BlockPlacement.getBlockItemId, model)
    if not okId or type(id) ~= "string" then return nil end
    return baseItemId(id)
end

local function acCellSolid(cell)
    if not okBlockPlacement then return false end
    local ok, empty = pcall(BlockPlacement.isCellEmpty, cell)
    return ok and empty == false
end

-- 检查脚/头两层四周以及头顶。obsidian 至少 4 格、8 个侧面至少 6 格有实体，
-- 或者头顶是硬方块（有顶盖）才算盒子；普通“旁边有几块黑曜石”不会触发。
local function acBoxedAt(pos)
    if typeof(pos) ~= "Vector3" then return false end
    local feet = cellOf(pos)
    local obsidian, solid = 0, 0
    local dirs = {
        Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
        Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
    }
    for dy = 0, 1 do
        for _, d in ipairs(dirs) do
            local cell = feet + d + Vector3.new(0, dy, 0)
            if acCellSolid(cell) then solid = solid + 1 end
            local id = acPlacedCellId(cell)
            if id and AC_BOX_OBSIDIAN[id] then obsidian = obsidian + 1 end
        end
    end
    local top = feet + Vector3.new(0, 2, 0)
    local topId = acPlacedCellId(top)
    local topHard = topId ~= nil and AC_BOX_OBSIDIAN[topId] == true
    if acCellSolid(top) then solid = solid + 1 end
    if topHard then obsidian = obsidian + 1 end
    return obsidian >= AC_BOX_MIN_OBSIDIAN
        and (solid >= AC_BOX_MIN_SOLID or topHard)
end

-- 盒子里的目标可能只有头顶/肩部露出。先走原中心射线，失败后再从几个点试；
-- 仍然必须通过本地方块遮挡检查，穿墙打人不在这里做。
local function acFindSwordHit(view, eye, limit)
    local first = computeCandidate(view, eye, nil, limit)
    if first then return first end
    local lo, hi = entityBox(view)
    if not (lo and hi and okRay) then return nil end
    local height = hi.Y - lo.Y
    local width = (hi.X - lo.X) * 0.25
    local depth = (hi.Z - lo.Z) * 0.25
    for _, frac in ipairs({ 0.92, 0.76, 0.60, 0.42, 0.25 }) do
        for _, ox in ipairs({ 0, -width, width }) do
            for _, oz in ipairs({ 0, -depth, depth }) do
                local sample = Vector3.new(
                    (lo.X + hi.X) * 0.5 + ox,
                    lo.Y + height * frac,
                    (lo.Z + hi.Z) * 0.5 + oz
                )
                local v = sample - eye
                local dist = v.Magnitude
                if dist > 1e-4 then
                    local dir = v / dist
                    local entry = RayMath.getRayBoxDistance(eye, dir, lo, hi, limit)
                    if entry then
                        local blocked = false
                        if CFG.LosOnly then
                            local bd = blockStopDistance(eye, dir, entry)
                            blocked = bd ~= nil and bd < entry - 0.02
                        end
                        if not blocked then
                            return {
                                view = view,
                                entry = entry,
                                hitPoint = eye + dir * entry,
                                dist = dist,
                                angle = 0,
                                dir = dir,
                            }
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function acFindKnockUp(ctx, t)
    local cfg = CFG.AutoCrystal
    if not cfg.KnockUp or t < state.acNextKnockUpAt then return nil end
    local view = ctx.targetView
    if not view or not acBoxedAt(view.position) then return nil end
    local slot, stack = findLaunchSlot()
    if not slot or not stack then return nil end
    local limit = math.min(acNum(CFG.Reach, BASE_REACH), acTargetRange())
    local hit = acFindSwordHit(view, ctx.eye, limit)
    if not hit then return nil end
    return {
        kind = "launch",
        targetId = view.id,
        aim = hit.hitPoint,
        hitPoint = hit.hitPoint,
        enemyDmg = 0,
        selfDmg = 0,
        boxed = true,
    }
end

-- 盒子里的人往往从中心看不到。正常 findTarget 拿不到时，CrystalAura 再按
-- 盒子 + 肩/头射线找一次，避免“包围后反而选不到目标”。只返回能给剑命中的目标。
local function acFindBoxedTarget(t)
    if not CFG.AutoCrystal.KnockUp then return nil end
    local myPos = localFightPosition()
    if not myPos then return nil end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return nil end
    local look = nil
    local okLook, l = pcall(Movement.getLookVector)
    if okLook and typeof(l) == "Vector3" then look = l end
    local limit = math.min(acNum(CFG.Reach, BASE_REACH), acTargetRange())
    local best, bestScore = nil, math.huge
    for _, view in ipairs(EntityRenderer.getEntityViewList_5()) do
        if targetAllowed(view, myPos) and acBoxedAt(view.position) then
            local hit = acFindSwordHit(view, eye, limit)
            if hit then
                local v = hit.hitPoint - eye
                local angle = 0
                if look and v.Magnitude > 1e-4 then
                    angle = math.acos(math.clamp(look:Dot(v.Unit), -1, 1))
                end
                local cand = {
                    view = view, entry = hit.entry, dist = hit.dist,
                    angle = angle, hitPoint = hit.hitPoint, dir = hit.dir,
                }
                local sc = scoreCandidate(cand, t)
                if sc < bestScore then best, bestScore = cand, sc end
            end
        end
    end
    return best
end
AC_KNOCK.boxedAt = acBoxedAt
AC_KNOCK.findSwordHit = acFindSwordHit
AC_KNOCK.findKnockUp = acFindKnockUp
AC_KNOCK.findTarget = acFindBoxedTarget
end

local function acSelectedSlot()
    if not (okInv and Inventory.getSelectedSlot_5) then return nil end
    local ok, slot = pcall(Inventory.getSelectedSlot_5)
    if ok then return slot end
    return nil
end

do
-- 静默切槽：只给服务端发选槽包，不改本地 Inventory 的选中槽/手部模型。
-- LiquidBounce 的 SilentHotbar 也是“服务端切槽、客户端保持原显示”，
-- 但这里把选槽、动作、切回放在同一帧，避免一次动作额外等 1 tick。
local function packetSelectSlot(slot)
    if not (slot and okNet and Network.Fire) then return false end
    local ok = pcall(Network.Fire, "client_request_select_slot", slot)
    if ok then state.packetSelects = state.packetSelects + 1 end
    return ok
end
local function packetWithSlot(slot, fn)
    if not slot then return fn() end
    local prev = acSelectedSlot()
    if not prev or prev == slot then return fn() end
    if not packetSelectSlot(slot) then return false, "select failed" end
    local ok, err = pcall(fn)
    packetSelectSlot(prev)
    return ok, err
end

-- 不要求眼睛能看到目标格：从格中心向 6 个邻居打一条 0.7 的本地射线，
-- 用命中的支撑面合成 faceNormal/hitHeight/worldFolder。服务端只收到
-- place_block 包时不会校验玩家视线（2026-12-18 实测）。
local function ghostPlacement(cell, eye, reach)
    if not (okBlockPlacement and typeof(eye) == "Vector3") then return nil end
    reach = tonumber(reach)
    if not reach then return nil end
    local center = cell + Vector3.new(0.5, 0.5, 0.5)
    local nx = math.clamp(eye.X, cell.X, cell.X + 1)
    local ny = math.clamp(eye.Y, cell.Y, cell.Y + 1)
    local nz = math.clamp(eye.Z, cell.Z, cell.Z + 1)
    if (Vector3.new(nx, ny, nz) - eye).Magnitude > reach - 0.03 then return nil end
    for _, dir in ipairs(AC_FACE_DIRS) do
        local okHit, hit = pcall(BlockPlacement.raycastTarget, center, dir, 0.7)
        if okHit and hit then
            local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, hit)
            if okCell and placeCell == cell then
                local okCtx, ctx = pcall(BlockPlacement.getPlacementContext, hit, dir)
                local okFolder, folder = pcall(BlockPlacement.getWorldFolder, hit.part)
                if okCtx and ctx and okFolder and folder then
                    return {
                        cell = cell,
                        center = center,
                        aim = hit.position,
                        hit = hit,
                        dir = dir,
                        dist = (center - eye).Magnitude,
                        worldFolder = folder,
                        faceNormal = ctx.faceNormal,
                        hitHeight = ctx.hitHeight,
                        ghost = true,
                    }
                end
            end
        end
    end
    return nil
end
AC_KNOCK.packetSelectSlot = packetSelectSlot
AC_KNOCK.packetWithSlot = packetWithSlot
AC_KNOCK.ghostPlacement = ghostPlacement
end

local function acSelectSlot(slot, forceServer)
    if not slot then return false end
    if acSelectedSlot() == slot then
        if forceServer and okNet and Network.Fire then
            pcall(Network.Fire, "client_request_select_slot", slot)
            state.acSelectPackets = state.acSelectPackets + 1
        end
        return true
    end
    if not (okInv and Inventory.selectSlot_5) then return false end
    pcall(Inventory.selectSlot_5, slot)
    if acSelectedSlot() ~= slot then return false end
    -- Inventory.selectSlot_5 在本地 20Hz 令牌不足时会改本地槽位但不发包。
    -- 这里补发一次直连选择，保证服务端先看到 select 再看到 use/place_block。
    if okNet and Network.Fire then
        pcall(Network.Fire, "client_request_select_slot", slot)
        state.acSelectPackets = state.acSelectPackets + 1
    end
    return true
end

local function acRestoreSlot()
    if state.acSaved and state.acPrevSlot then
        if okInv and Inventory.selectSlot_5 then
            pcall(Inventory.selectSlot_5, state.acPrevSlot)
        end
        if okNet and Network.Fire then
            pcall(Network.Fire, "client_request_select_slot", state.acPrevSlot)
            state.acSelectPackets = state.acSelectPackets + 1
        end
    end
    state.acSaved = false
    state.acPrevSlot = nil
end

local function invStackCount(inv, slot)
    local st = inv and inv[slot]
    if type(st) ~= "table" then return 0 end
    return tonumber(st.count) or 0
end

-- InventoryController.bringTotemToOffhand 的 upvalue 里保存着客户端的 makeMove 函数。
-- 用它给 client_request_inventory_click 分配序号；服务器确认后客户端会正常刷新背包。
local acRefillTick
do
local okInvRules, InventoryRules = reqShared("InventoryRules")

local function invFindMakeMove()
    if type(state.invMakeMove) == "function" then return state.invMakeMove end
    if state.invMakeMove == false then return nil end
    if not (okInv and Inventory.bringTotemToOffhand) then return nil end
    for i = 1, 12 do
        local ok, a, b = pcall(debug.getupvalue, Inventory.bringTotemToOffhand, i)
        if not ok then break end
        local v = (type(a) == "string" and b ~= nil) and b or a
        if type(v) == "function" then
            state.invMakeMove = v
            return v
        end
        if a == nil and b == nil then break end
    end
    state.invMakeMove = false
    return nil
end

local function invSwapSlots(source, target)
    if not (okInv and okInvRules and okNet and Network.Fire) then
        return false, "背包模块未加载"
    end
    local makeMove = invFindMakeMove()
    if type(makeMove) ~= "function" then
        return false, "读不到背包操作入口"
    end
    local okMove, moveId = pcall(makeMove, function(inv)
        InventoryRules.click(inv, source, "swap", target)
    end)
    if not okMove or not moveId then
        return false, "背包操作请求失败"
    end
    local okFire, err = pcall(
        Network.Fire, "client_request_inventory_click", moveId, source, "swap", target
    )
    if not okFire then
        return false, "补货请求发送失败: " .. tostring(err)
    end
    return true, moveId
end

local function acFindBackpackSource(itemId)
    local inv = getInventoryTable()
    if not inv then return nil, 0, nil end
    local best, bestCount = nil, -1
    for slot = 10, 36 do
        local st = inv[slot]
        if type(st) == "table" and baseItemId(st.itemId) == itemId then
            local n = tonumber(st.count) or 0
            if n > bestCount then
                best, bestCount = slot, n
            end
        end
    end
    if bestCount <= 0 then return nil, 0, inv end
    return best, bestCount, inv
end

local function acFindRefillTarget(itemId, inv)
    local last = state.acRefillLastSlots[itemId]
    if last and last >= 1 and last <= 9 and invStackCount(inv, last) <= 0 then
        return last
    end
    for slot = 1, 9 do
        if invStackCount(inv, slot) <= 0 then return slot end
    end
    return nil
end

-- CrystalAura 自动补货：只往空快捷栏槽交换，不替换快捷栏里已有的其他物品。
-- 一次只发一个交换请求，等服务器确认（或超时）后再检查下一种物品。
acRefillTick = function(t)
    local cfg = CFG.AutoCrystal
    if not cfg.AutoRefill then return false end
    local pending = state.acRefillPending
    if pending then
        local slot = findHotbarSlot(function(id) return baseItemId(id) == pending.itemId end)
        if slot then
            state.acRefillSuccess = state.acRefillSuccess + 1
            state.acRefillLastSlots[pending.itemId] = slot
            state.acRefillPending = nil
            if CFG.Debug then
                logEvent(string.format("自动水晶：补货成功 %s 槽 %d", pending.itemId, slot))
            end
            return false
        elseif t >= (pending.untilAt or 0) then
            state.acRefillPending = nil
            state.acRefillFails = state.acRefillFails + 1
            logThrottled("ac_refill_timeout", "自动水晶：等待服务端补货超时", 5)
            return false
        end
        return false
    end
    if t < (state.acRefillNextAt or 0) then return false end
    state.acRefillNextAt = t + math.max(0.05, acNum(cfg.RefillInterval, 0.25))
    local inv = getInventoryTable()
    if not inv then return false end
    for _, itemId in ipairs({ "obsidian", "end_crystal" }) do
        local slot, stack = findHotbarSlot(function(id) return baseItemId(id) == itemId end)
        if slot then
            state.acRefillLastSlots[itemId] = slot
        else
            local source = acFindBackpackSource(itemId)
            if source then
                local target = acFindRefillTarget(itemId, inv)
                if target then
                    local ok, err = invSwapSlots(source, target)
                    if ok then
                        state.acRefillPending = {
                            itemId = itemId,
                            source = source,
                            target = target,
                            untilAt = t + 0.6,
                        }
                        state.acRefillAttempts = state.acRefillAttempts + 1
                        if CFG.Debug then
                            logEvent(string.format(
                                "自动水晶：补货 %s 背包槽 %d → 快捷栏槽 %d",
                                itemId, source, target
                            ))
                        end
                        return true
                    end
                    state.acRefillFails = state.acRefillFails + 1
                    state.acRefillLastErr = err
                    logThrottled("ac_refill_fail", "自动水晶：补货失败 " .. tostring(err), 5)
                else
                    logThrottled("ac_refill_full", "自动水晶：快捷栏已满，无法补充 " .. itemId, 5)
                end
            else
                logThrottled(
                    "ac_refill_empty_" .. itemId,
                    "自动水晶：快捷栏和背包里都没有 " .. itemId,
                    5
                )
            end
        end
    end
    return false
end
end

local function acLookAt(point)
    if not (lookSetter and okMove and Movement.getEyePosition_5) then return false end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local v = point - eye
    if v.Magnitude < 1e-4 then return false end
    local yaw = math.atan2(-v.X, -v.Z)
    local pitch = math.atan2(v.Y, math.sqrt(v.X * v.X + v.Z * v.Z))
    return pcall(lookSetter, yaw, pitch)
end

local function acViewVelocity(view)
    if not CFG.AutoCrystal.Predict then return Vector3.zero end
    local to = view.targetPosition or view.position
    local from = view.fromPosition or to
    local t1 = tonumber(view.targetUpdateTick)
    local t0 = tonumber(view.fromUpdateTick)
    if to and from and t1 and t0 and t1 > t0 then
        local v = (to - from) / (t1 - t0)
        if v.Magnitude <= 50 then return v end
    end
    return Vector3.zero
end

local function acPredictView(view, ticks)
    if not CFG.AutoCrystal.Predict then return view.position end
    local base = view.targetPosition or view.position
    return base + acViewVelocity(view) * math.max(0, ticks or 0)
end

local function acSelfVelocity()
    if not CFG.AutoCrystal.Predict then return Vector3.zero end
    if okMove and type(Movement.getVelocity) == "function" then
        local ok, vel = pcall(Movement.getVelocity)
        if ok and typeof(vel) == "Vector3" and vel.Magnitude <= 50 then return vel end
    end
    return Vector3.zero
end

local function acPredictSelf(pos, ticks, vel)
    if not CFG.AutoCrystal.Predict then return pos end
    return pos + (vel or acSelfVelocity()) * math.max(0, ticks or 0)
end

local function acHullList(extraSelfPos)
    local hulls = {}
    if okMove and okPhysics then
        local pose = (Movement.getPose and Movement.getPose()) or "standing"
        local height = Physics.getPoseHeight(pose)
        hulls[#hulls + 1] = { position = Movement.getPosition(), height = height }
        if extraSelfPos then
            hulls[#hulls + 1] = { position = extraSelfPos, height = height }
        end
    end
    if okER then
        for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
            hulls[#hulls + 1] = { position = v.position, height = Physics.getPoseHeight(v.pose) }
        end
    end
    return hulls
end

local function acCrystalKey(pos)
    return Vector3.new(math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z))
end

local function acItemIdFromHit(hit)
    local part = hit and hit.part
    if not part then return nil end
    local parent = part.Parent
    local inst = part
    if parent and parent:IsA("Model") and typeof(parent:GetAttribute("cell")) == "Vector3" then
        inst = parent
    end
    local ok, id = pcall(BlockPlacement.getBlockItemId, inst)
    if ok and type(id) == "string" then return id end
    return inst.Name
end

local function acBaseTopRay(baseCell, eye, reach)
    local top = baseCell + Vector3.new(0.5, 1.0, 0.5)
    local v = top - eye
    local dist = v.Magnitude
    if dist < 0.15 or dist > reach - 0.03 then return nil end
    local dir = v / dist
    local ok, hit = pcall(BlockPlacement.raycastTarget, eye, dir, reach)
    if not ok or not hit then return nil end
    local okCell, clicked = pcall(BlockPlacement.getClickedCell, hit)
    if not okCell or clicked ~= baseCell then return nil end
    local id = acItemIdFromHit(hit)
    if id ~= "obsidian" and id ~= "bedrock" then return nil end
    return hit, dir, dist, top
end

local function acFindBasePlacement(baseCell, eye, reach, hulls)
    if not (okBlockPlacement and okCrystalRules and okPhysics) then return nil end
    local crystalCell = baseCell + AC_UP
    local okValid, valid = pcall(function()
        return BlockPlacement.isCellEmpty(baseCell)
            and BlockPlacement.isCellInBuildArea(baseCell)
            and BlockPlacement.isCellInBuildArea(crystalCell)
            and BlockPlacement.isCellSupported(baseCell)
            and BlockPlacement.isCellClearOfHulls(baseCell, hulls)
            and CrystalRules.isCellAir(crystalCell)
    end)
    if not okValid or not valid then return nil end

    local center = baseCell + Vector3.new(0.5, 0.5, 0.5)
    if CFG.AutoCrystal.GhostPlace then
        local gp = AC_KNOCK.ghostPlacement(baseCell, eye, reach)
        if gp then
            gp.crystalCell = crystalCell
            return gp
        end
    end
    local best, bestDist = nil, math.huge
    for _, n in ipairs(AC_FACE_DIRS) do
        local face = center + n * 0.5
        local v = face - eye
        local dist = v.Magnitude
        if dist > 0.15 and dist <= reach - 0.03 and dist < bestDist then
            local dir = v / dist
            local okHit, hit = pcall(BlockPlacement.raycastTarget, eye, dir, reach)
            if okHit and hit then
                local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, hit)
                if okCell and placeCell == baseCell then
                    local okCtx, ctx = pcall(BlockPlacement.getPlacementContext, hit, dir)
                    local okFolder, worldFolder = pcall(BlockPlacement.getWorldFolder, hit.part)
                    if okCtx and ctx and okFolder and worldFolder then
                        best = {
                            cell = baseCell,
                            crystalCell = crystalCell,
                            aim = face,
                            hit = hit,
                            worldFolder = worldFolder,
                            faceNormal = ctx.faceNormal,
                            hitHeight = ctx.hitHeight,
                            dist = dist,
                        }
                        bestDist = dist
                    end
                end
            end
        end
    end
    return best
end

local function acNearestCrystalOnRay(eye, dir, maxDist, crystals)
    local best, bestDist = nil, maxDist
    for _, info in ipairs(crystals) do
        local d = RayMath.getRayBoxDistance(eye, dir, info.boxMin, info.boxMax, bestDist)
        if d and d < bestDist then
            best, bestDist = info, d
        end
    end
    return best, bestDist
end

local function acNowCleanup(t)
    for k, expires in pairs(state.acPendingBases) do
        if t >= expires then state.acPendingBases[k] = nil end
    end
    for k, expires in pairs(state.acPendingCrystalCells) do
        if t >= expires then state.acPendingCrystalCells[k] = nil end
    end
    for k, expires in pairs(state.acPendingBreaks) do
        if t >= expires then state.acPendingBreaks[k] = nil end
    end
    for k, expires in pairs(state.acDeadUntil) do
        if t >= expires then state.acDeadUntil[k] = nil end
    end
end

-- zio AutoCrystal 的多目标快照：每个底座对范围内所有合法目标算伤害，取最优目标。
ACTargets = {}

function ACTargets.entry(view, placeTicks, breakTicks, baseTicks)
    local okGear, gear = pcall(readGear, view)
    return {
        view = view,
        health = tonumber(view.health) or 0,
        profile = acGearProfile(okGear and gear or nil),
        posPlace = acPredictView(view, placeTicks),
        posBreak = acPredictView(view, breakTicks),
        posBase = acPredictView(view, baseTicks),
    }
end

function ACTargets.build(primaryView, myPos, placeTicks, breakTicks, baseTicks)
    local list = {}
    local byId = {}
    local function add(view)
        if not view or byId[view.id] then return end
        if view ~= primaryView then
            if not targetAllowed(view, myPos) then return end
            local d = (view.position - myPos).Magnitude
            if d > acTargetRange() then return end
        end
        local entry = ACTargets.entry(view, placeTicks, breakTicks, baseTicks)
        list[#list + 1] = entry
        byId[view.id] = entry
    end
    add(primaryView)
    if okER and EntityRenderer.getEntityViewList_5 then
        local ok, views = pcall(EntityRenderer.getEntityViewList_5)
        if ok and type(views) == "table" then
            for _, view in ipairs(views) do
                if targetAllowed(view, myPos) then add(view) end
            end
        end
    end
    return list, byId
end

function ACTargets.attach(action, entry)
    if not (action and entry) then return action end
    action.targetId = entry.view.id
    action.targetView = entry.view
    action.targetHealth = entry.health
    action.targetProfile = entry.profile
    action.targetPosPlace = entry.posPlace
    action.targetPosBreak = entry.posBreak
    action.targetPosBase = entry.posBase
    return action
end

function ACTargets.evaluate(ctx, center, posKind, selfPos)
    local bestEntry, bestEnemy, bestReason, maxEnemy = nil, -1, nil, 0
    local selfDmg = 0
    for _, entry in ipairs(ctx.targets or {}) do
        local eDmg, sDmg = acDamageAt(
            center, entry.view, entry[posKind], selfPos, entry.profile, ctx.selfProfile
        )
        selfDmg = sDmg
        if eDmg > maxEnemy then maxEnemy = eDmg end
        local ok, reason = acQualifies(eDmg, sDmg, ctx.selfHealth, entry.view)
        if ok and eDmg > bestEnemy then
            bestEntry, bestEnemy = entry, eDmg
        elseif not ok then
            bestReason = reason
        end
    end
    if not bestEntry then
        return nil, math.max(0, maxEnemy), selfDmg, bestReason, maxEnemy
    end
    return bestEntry, bestEnemy, selfDmg, nil, maxEnemy
end

local function acBuildContext(t, targetView, selfHealth)
    if not (okER and okMove and okPhysics and okCrystalRenderer and okCrystalRules) then return nil end
    local myPos = localFightPosition()
    if not myPos then return nil end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return nil end
    local selfVel = acSelfVelocity()
    local cfg = CFG.AutoCrystal
    local placeTicks = acNum(cfg.PlacePredictTicks, 2)
    local breakTicks = acNum(cfg.BreakPredictTicks, 1)
    local baseTicks = acNum(cfg.BasePredictTicks, 4)
    if not cfg.Predict then
        placeTicks, breakTicks, baseTicks = 0, 0, 0
    end
    local targets, targetsById = ACTargets.build(
        targetView, myPos, placeTicks, breakTicks, baseTicks
    )

    local crystals = {}
    local crystalById = {}
    local crystalCells = {}
    local maxId = state.acMaxCrystalId or 0
    local okList, list = pcall(CrystalRenderer.getCrystalList)
    if okList and type(list) == "table" then
        for _, info in ipairs(list) do
            if type(info) == "table" and info.id and typeof(info.position) == "Vector3"
                and typeof(info.boxMin) == "Vector3" and typeof(info.boxMax) == "Vector3" then
                crystals[#crystals + 1] = info
                crystalById[info.id] = info
                if info.id > maxId then maxId = info.id end
                local dead = state.acDeadUntil[info.id]
                if not (dead and t < dead) then
                    crystalCells[acCrystalKey(info.position)] = true
                end
            end
        end
    end
    state.acMaxCrystalId = maxId

    local targetGear = readGear(targetView)
    local selfGear = readGear({ player = LP })
    return {
        t = t,
        targetView = targetView,
        targetHealth = tonumber(targetView.health) or 0,
        eye = eye,
        selfPos = myPos,
        selfHealth = selfHealth,
        targetPosPlace = acPredictView(targetView, placeTicks),
        targetPosBreak = acPredictView(targetView, breakTicks),
        targetPosBase = acPredictView(targetView, baseTicks),
        selfPosPlace = acPredictSelf(myPos, placeTicks, selfVel),
        selfPosBreak = acPredictSelf(myPos, breakTicks, selfVel),
        selfPosBase = acPredictSelf(myPos, baseTicks, selfVel),
        targetProfile = acGearProfile(targetGear),
        selfProfile = acGearProfile(selfGear),
        targets = targets,
        targetsById = targetsById,
        crystals = crystals,
        crystalById = crystalById,
        crystalCells = crystalCells,
        maxCrystalId = maxId,
    }
end

local function acUpdateConfirmations(t, ctx)
    for id in pairs(state.acPendingBreaks) do
        if not ctx.crystalById[id] then
            state.acCrystals = state.acCrystals + 1
            state.acPendingBreaks[id] = nil
            logEvent("自动水晶：水晶已从服务端列表移除 id=" .. tostring(id))
        end
    end
    for cell in pairs(state.acPendingCrystalCells) do
        if ctx.crystalCells[cell] then
            state.acPlaceSpawns = state.acPlaceSpawns + 1
            state.acPendingCrystalCells[cell] = nil
            logEvent("自动水晶：水晶已在目标格生成 cell=" .. tostring(cell))
        end
    end
    for cell in pairs(state.acPendingBases) do
        local okEmpty, empty = pcall(BlockPlacement.isCellEmpty, cell)
        if okEmpty and empty == false then
            state.acBaseSpawns = state.acBaseSpawns + 1
            state.acPendingBases[cell] = nil
            logEvent("自动水晶：黑曜石格已确认 cell=" .. tostring(cell))
        end
    end
end

local function acScanCrystals(ctx, t)
    local best, bestEnemy = nil, 0
    local range = acBreakRange()
    for _, info in ipairs(ctx.crystals) do
        local dead = state.acDeadUntil[info.id]
        if not (dead and t < dead) and not state.acPendingBreaks[info.id] then
            local center = info.position + AC_UP
            local v = center - ctx.eye
            local centerDist = v.Magnitude
            if centerDist > 0.05 then
                local dir = v / centerDist
                local entry = RayMath.getRayBoxDistance(ctx.eye, dir, info.boxMin, info.boxMax, range)
                if entry then
                    local blockD = blockStopDistance(ctx.eye, dir, entry)
                    if not blockD or blockD >= entry - 0.03 then
                        local entryTarget, enemyDmg, selfDmg, reason, maxEnemy = ACTargets.evaluate(
                            ctx, info.position, "posBreak", ctx.selfPosBreak
                        )
                        if maxEnemy > bestEnemy then bestEnemy = maxEnemy end
                        if entryTarget then
                            local score = enemyDmg * 1000 - selfDmg * 100 - entry
                            if not best or score > best.score then
                                best = ACTargets.attach({
                                    kind = "break",
                                    crystalId = info.id,
                                    crystal = info,
                                    crystalPos = info.position,
                                    aim = center,
                                    enemyDmg = enemyDmg,
                                    selfDmg = selfDmg,
                                    score = score,
                                }, entryTarget)
                            else
                                state.acReason = reason or state.acReason
                            end
                        else
                            state.acReason = reason or state.acReason
                        end
                    end
                end
            end
        end
    end
    return best, bestEnemy
end

local function acScanExistingBases(ctx, t)
    local eye = ctx.eye
    local reach = acReach()
    local targetCells = {}
    local seenCells = {}
    for _, entry in ipairs(ctx.targets or {}) do
        targetCells[#targetCells + 1] = cellOf(entry.posPlace)
    end
    if #targetCells == 0 then
        targetCells[1] = cellOf(ctx.targetPosPlace)
    end
    local approx = {}
    for _, targetCell in ipairs(targetCells) do
        for dx = -3, 3 do
            for dz = -3, 3 do
                for dy = -2, 0 do
                    local baseCell = targetCell + Vector3.new(dx, dy, dz)
                    if not seenCells[baseCell] then
                        seenCells[baseCell] = true
                        local crystalCell = baseCell + AC_UP
                        if not ctx.crystalCells[crystalCell]
                            and not state.acPendingCrystalCells[crystalCell] then
                            local hit, dir, dist, top = acBaseTopRay(baseCell, eye, reach)
                            if hit then
                                local crystalPos = baseCell + Vector3.new(0.5, 1.0, 0.5)
                                local enemyRaw = 0
                                for _, entry in ipairs(ctx.targets or {}) do
                                    local raw = acRawExplosionDamage(crystalPos, entry.posPlace, 1)
                                    if raw > enemyRaw then enemyRaw = raw end
                                end
                                if #(ctx.targets or {}) == 0 then
                                    enemyRaw = acRawExplosionDamage(crystalPos, ctx.targetPosPlace, 1)
                                end
                                local selfRaw = acRawExplosionDamage(crystalPos, ctx.selfPosPlace, 1)
                                if enemyRaw > 0 then
                                    approx[#approx + 1] = {
                                        baseCell = baseCell,
                                        crystalCell = crystalCell,
                                        crystalPos = crystalPos,
                                        aim = top,
                                        enemyRaw = enemyRaw,
                                        selfRaw = selfRaw,
                                        sort = enemyRaw - selfRaw * 0.5,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(approx, function(a, b) return a.sort > b.sort end)

    local best, bestEnemy = nil, 0
    local prevCell = state.acLastPlaceCell
    local lastCand = nil
    local maxEval = math.min(#approx, 8)
    for i = 1, maxEval do
        local cand = approx[i]
        local okBuild, buildable = pcall(function()
            return BlockPlacement.isCellInBuildArea(cand.crystalCell)
                and CrystalRules.isCellAir(cand.crystalCell)
        end)
        if okBuild and buildable then
            local entryTarget, enemyDmg, selfDmg, reason, maxEnemy = ACTargets.evaluate(
                ctx, cand.crystalPos, "posPlace", ctx.selfPosPlace
            )
            if maxEnemy > bestEnemy then bestEnemy = maxEnemy end
            if entryTarget then
                local score = enemyDmg * 1000 - selfDmg * 100
                local entry = ACTargets.attach({
                    kind = "place",
                    baseCell = cand.baseCell,
                    crystalCell = cand.crystalCell,
                    crystalPos = cand.crystalPos,
                    aim = cand.aim,
                    enemyDmg = enemyDmg,
                    selfDmg = selfDmg,
                    score = score,
                }, entryTarget)
                if prevCell ~= nil and cand.crystalCell == prevCell then
                    lastCand = entry
                end
                if not best or score > best.score then
                    best = entry
                end
            else
                state.acReason = reason or state.acReason
            end
        end
    end
    -- zio：上一次放置点仍合格时，除非新点伤害明显更高，否则不来回换底座。
    if lastCand and best and lastCand.crystalCell ~= best.crystalCell
        and lastCand.enemyDmg >= math.floor(best.enemyDmg) then
        best = lastCand
    end
    return best, bestEnemy
end

local function acScanBasePlace(ctx, t, directEnemy)
    local cfg = CFG.AutoCrystal
    local eye = ctx.eye
    local reach = acReach()
    local targetCells = {}
    local seenCells = {}
    for _, entry in ipairs(ctx.targets or {}) do
        targetCells[#targetCells + 1] = cellOf(entry.posBase)
    end
    if #targetCells == 0 then
        targetCells[1] = cellOf(ctx.targetPosBase)
    end
    local hulls = acHullList(ctx.selfPosBase)
    local approx = {}
    for _, targetCell in ipairs(targetCells) do
        for dx = -2, 2 do
            for dz = -2, 2 do
                for dy = -2, 0 do
                    local baseCell = targetCell + Vector3.new(dx, dy, dz)
                    if not seenCells[baseCell] then
                        seenCells[baseCell] = true
                        local crystalCell = baseCell + AC_UP
                        if not ctx.crystalCells[crystalCell]
                            and not state.acPendingCrystalCells[crystalCell]
                            and not state.acPendingBases[baseCell] then
                            local place = acFindBasePlacement(baseCell, eye, reach, hulls)
                            if place then
                                local crystalPos = baseCell + Vector3.new(0.5, 1.0, 0.5)
                                local enemyRaw = 0
                                for _, entry in ipairs(ctx.targets or {}) do
                                    local raw = acRawExplosionDamage(crystalPos, entry.posBase, 1)
                                    if raw > enemyRaw then enemyRaw = raw end
                                end
                                if #(ctx.targets or {}) == 0 then
                                    enemyRaw = acRawExplosionDamage(crystalPos, ctx.targetPosBase, 1)
                                end
                                local selfRaw = acRawExplosionDamage(crystalPos, ctx.selfPosBase, 1)
                                if enemyRaw > 0 then
                                    approx[#approx + 1] = {
                                        place = place,
                                        baseCell = baseCell,
                                        crystalCell = crystalCell,
                                        crystalPos = crystalPos,
                                        enemyRaw = enemyRaw,
                                        selfRaw = selfRaw,
                                        sort = enemyRaw - selfRaw * 0.5,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(approx, function(a, b) return a.sort > b.sort end)

    local direct = directEnemy or 0
    local minAdv = acNum(cfg.BaseMinAdvantage, 0)
    local bestEnemy = 0
    local qualified = {}
    local batchCount = math.max(1, math.min(4, math.floor(acNum(cfg.BaseBatch, 1))))
    local maxEval = math.min(#approx, math.max(6, batchCount * 2))
    for i = 1, maxEval do
        local cand = approx[i]
        local entryTarget, enemyDmg, selfDmg, reason, maxEnemy = ACTargets.evaluate(
            ctx, cand.crystalPos, "posBase", ctx.selfPosBase
        )
        if maxEnemy > bestEnemy then bestEnemy = maxEnemy end
        local advantageOk = direct <= 0 or enemyDmg >= direct + minAdv
        if entryTarget and advantageOk then
            local score = enemyDmg * 1000 - selfDmg * 100
            qualified[#qualified + 1] = ACTargets.attach({
                kind = "base",
                baseCell = cand.baseCell,
                crystalCell = cand.crystalCell,
                crystalPos = cand.crystalPos,
                aim = cand.place.aim,
                placement = cand.place,
                ghost = cand.place.ghost == true,
                enemyDmg = enemyDmg,
                selfDmg = selfDmg,
                score = score,
            }, entryTarget)
        elseif not entryTarget then
            state.acReason = reason or state.acReason
        elseif not advantageOk then
            state.acReason = "建底座收益不足"
        end
    end
    table.sort(qualified, function(a, b) return (a.score or 0) > (b.score or 0) end)
    return qualified[1], bestEnemy, qualified
end

-- 同一批底座不能互相占用：排除竖直贴着的格子，以及共用同一个水晶格的候选。
local function acBaseBatchCandidates(cands, limit)
    local picked = {}
    for _, cand in ipairs(cands) do
        local conflict = false
        for _, p in ipairs(picked) do
            if cand.baseCell == p.baseCell
                or cand.baseCell == p.crystalCell
                or cand.crystalCell == p.baseCell
                or cand.crystalCell == p.crystalCell then
                conflict = true
                break
            end
        end
        if not conflict then
            picked[#picked + 1] = cand
            if #picked >= limit then break end
        end
    end
    return picked
end

local function acFindAction(t, ctx)
    local cfg = CFG.AutoCrystal
    local breakCand, breakEnemy = acScanCrystals(ctx, t)
    local placeCand, placeEnemy = acScanExistingBases(ctx, t)
    local baseCand, baseCands = nil, nil
    if cfg.BasePlace and not breakCand and not placeCand then
        baseCand, _, baseCands = acScanBasePlace(
            ctx, t, math.max(breakEnemy or 0, placeEnemy or 0)
        )
    end

    local launchCand = AC_KNOCK.findKnockUp(ctx, t)
    local chosen, chosenEnemy, chosenSelf
    if launchCand then
        chosen, chosenEnemy, chosenSelf = launchCand, 0, 0
    elseif breakCand and t >= state.acNextBreakAt then
        chosen, chosenEnemy, chosenSelf = breakCand, breakCand.enemyDmg, breakCand.selfDmg
    elseif placeCand and t >= state.acNextPlaceAt then
        chosen, chosenEnemy, chosenSelf = placeCand, placeCand.enemyDmg, placeCand.selfDmg
    elseif baseCand and t >= state.acNextBaseAt then
        chosen, chosenEnemy, chosenSelf = baseCand, baseCand.enemyDmg, baseCand.selfDmg
    end

    if chosen then
        state.acBestEnemy = chosenEnemy or 0
        state.acBestSelf = chosenSelf or 0
        state.acReason = chosen.kind
    elseif breakCand or placeCand or baseCand then
        state.acReason = "动作冷却中"
    else
        if not state.acReason or state.acReason == "" then
            state.acReason = "没有满足条件的位置"
        end
    end
    state.acCandidates = #ctx.crystals + #ctx.crystalCells
    local extraBases = nil
    if baseCands and chosen == baseCand then
        local limit = math.max(1, math.min(4, math.floor(acNum(cfg.BaseBatch, 1))))
        if limit > 1 then
            local picked = acBaseBatchCandidates(baseCands, limit)
            if #picked > 1 then
                extraBases = {}
                for i = 2, #picked do
                    extraBases[#extraBases + 1] = picked[i]
                end
            end
        end
    end
    return chosen, extraBases
end

local function acStartPending(t, action)
    local cfg = CFG.AutoCrystal
    if cfg.DryRun then
        state.acLastAction = tostring(action.kind) .. " (dry)"
        if CFG.Debug then
            logEvent(string.format("自动水晶(dry)：%s 敌伤=%.1f 自伤=%.1f",
                tostring(action.kind), action.enemyDmg or 0, action.selfDmg or 0))
        end
        return true
    end
    if action.kind == "place" then
        local slot = findHotbarSlot(function(id) return baseItemId(id) == "end_crystal" end)
        if not slot then
            logThrottled("ac_no_crystal", "自动水晶：快捷栏缺少 Blast Crystal", 5)
            return false
        end
        action.slot = slot
        action.expectedItem = "end_crystal"
        if not cfg.SilentHotbar then
            if not acSelectSlot(slot, true) then
                logThrottled("ac_sel_crystal", "自动水晶：切换 Blast Crystal 失败", 3)
                return false
            end
        end
    elseif action.kind == "base" then
        local slot = findHotbarSlot(function(id) return baseItemId(id) == "obsidian" end)
        if not slot then
            logThrottled("ac_no_obsidian", "自动水晶：快捷栏缺少黑曜石", 5)
            return false
        end
        action.slot = slot
        action.expectedItem = "obsidian"
        if not cfg.SilentHotbar then
            if not acSelectSlot(slot, true) then
                logThrottled("ac_sel_obsidian", "自动水晶：切换黑曜石失败", 3)
                return false
            end
        end
    elseif action.kind == "launch" then
        local slot, stack = findLaunchSlot()
        if not slot or not stack then
            logThrottled("ac_no_sword", "自动水晶：快捷栏缺少可击飞的剑", 5)
            return false
        end
        action.slot = slot
        action.expectedItem = baseItemId(stack.itemId)
        if not acSelectSlot(slot, true) then
            logThrottled("ac_sel_sword", "自动水晶：切换剑失败", 3)
            return false
        end
    end
    if action.kind == "place" then
        state.acLastPlaceCell = action.crystalCell
        state.acLastPlaceDamage = action.enemyDmg
    end
    action.startedAt = t
    action.retries = 0
    local rotate = acUsesRotation() and not action.ghost
    action.readyAt = t + (rotate and acRotationDelay() or 0)
    action.expiresAt = t + 0.4
    if action.kind == "launch" then
        -- 等剑的完整蓄力（约 0.625s），不能用普通动作的 0.4s 过期窗口。
        action.expiresAt = t + 1.6
        action.maxRetries = 70
    end
    state.acPending = action
    if rotate then acLookAt(action.aim) end
    return true
end

local function acExecuteBase(pending, t, ctx)
    local cfg = CFG.AutoCrystal
    if not cfg.SilentHotbar then
        if not acSelectSlot(pending.slot, false) then return "retry", 0.02 end
        if pending.expectedItem and acHeldBase() ~= pending.expectedItem then
            if t - (pending.startedAt or t) >= 0.06 then
                pcall(Network.Fire, "client_request_select_slot", pending.slot)
                state.acSelectFallbacks = state.acSelectFallbacks + 1
                pending.startedAt = t
            end
            return "retry", 0.02
        end
    end
    local baseCell = pending.baseCell
    local crystalCell = pending.crystalCell
    local eye = ctx.eye
    local reach = acReach()
    local okBuild, valid = pcall(function()
        return BlockPlacement.isCellEmpty(baseCell)
            and BlockPlacement.isCellSupported(baseCell)
            and BlockPlacement.isCellInBuildArea(baseCell)
            and BlockPlacement.isCellInBuildArea(crystalCell)
            and CrystalRules.isCellAir(crystalCell)
    end)
    if not okBuild or not valid then return "drop" end
    if ctx.crystalCells[crystalCell] then return "drop" end

    local hit, ctxPlace
    -- 批量里的额外底座不转相机，直接复用扫描时算好的放置面。
    if acUsesRotation() and not pending.useStoredPlacement and not pending.ghost then
        local okLook, look = pcall(Movement.getLookVector)
        if not okLook or typeof(look) ~= "Vector3" then return "drop" end
        local okRay, rayHit = pcall(BlockPlacement.raycastTarget, eye, look, reach)
        if not okRay or not rayHit then return "retry" end
        local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, rayHit)
        if not okCell or placeCell ~= baseCell then return "retry" end
        local okCtx, pc = pcall(BlockPlacement.getPlacementContext, rayHit, look)
        if not okCtx or not pc then return "drop" end
        hit, ctxPlace = rayHit, pc
    else
        hit = pending.placement and pending.placement.hit
        ctxPlace = hit and BlockPlacement.getPlacementContext(
            hit, eye and (pending.aim - eye).Unit or Vector3.new(0, 0, -1)
        )
    end
    if not hit or not ctxPlace then return "drop" end

    local enemyDmg, selfDmg = acDamageAt(
        pending.crystalPos, ctx.targetView, ctx.targetPosBase,
        ctx.selfPosBase, ctx.targetProfile, ctx.selfProfile
    )
    local ok, reason = acQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
    if not ok then
        state.acReason = reason or "动作失效"
        return "drop"
    end
    local okFolder, worldFolder = pcall(BlockPlacement.getWorldFolder, hit.part)
    if not okFolder or not worldFolder then return "drop" end
    if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local okPlace, err
    if cfg.SilentHotbar then
        okPlace, err = AC_KNOCK.packetWithSlot(pending.slot, function()
            state.blockSeq = state.blockSeq + 1
            Network.Fire(
                "client_request_place_block",
                state.blockSeq,
                worldFolder,
                baseCell,
                ctxPlace.faceNormal,
                ctxPlace.hitHeight
            )
        end)
    else
        state.blockSeq = state.blockSeq + 1
        okPlace, err = pcall(
            Network.Fire,
            "client_request_place_block",
            state.blockSeq,
            worldFolder,
            baseCell,
            ctxPlace.faceNormal,
            ctxPlace.hitHeight
        )
    end
    if not okPlace then
        logThrottled("ac_base_fire", "自动水晶：黑曜石放置请求失败 " .. tostring(err), 3)
        return "drop"
    end
    state.acBaseAttempts = state.acBaseAttempts + 1
    state.acPendingBases[baseCell] = t + 0.5
    state.acNextBaseAt = t + math.max(0.05, acNum(cfg.BaseDelay, 0.12))
    state.acLastAction = "base"
    state.acLastActionAt = t
    if CFG.Debug then
        logEvent(string.format("自动水晶：放黑曜石 cell=%s 敌伤=%.1f 自伤=%.1f",
            tostring(baseCell), enemyDmg, selfDmg))
    end
    return "done"
end

do
local function acExecuteLaunch(pending, t, ctx)
    local cfg = CFG.AutoCrystal
    if pending.targetId ~= ctx.targetView.id then return "drop" end
    if not acSelectSlot(pending.slot, false) then return "retry", 0.02 end
    if pending.expectedItem and acHeldBase() ~= pending.expectedItem then
        if t - (pending.startedAt or t) >= 0.06 then
            pcall(Network.Fire, "client_request_select_slot", pending.slot)
            state.acSelectFallbacks = state.acSelectFallbacks + 1
            pending.startedAt = t
        end
        return "retry", 0.02
    end
    local view = ctx.targetView
    if not AC_KNOCK.boxedAt(view.position) then return "drop" end
    local limit = math.min(acNum(CFG.Reach, BASE_REACH), acTargetRange())
    local hit = AC_KNOCK.findSwordHit(view, ctx.eye, limit)
    if not hit then return "drop" end
    if okAttack and type(AttackStrength.getAttackStrengthScale) == "function" then
        local okScale, scale = pcall(AttackStrength.getAttackStrengthScale, 0.5)
        if okScale and tonumber(scale) and tonumber(scale) < acNum(cfg.KnockUpCharge, 0.9) then
            return "retry", 0.03
        end
    end
    if acUsesRotation() then acLookAt(hit.hitPoint) end
    if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local rel = hit.hitPoint - view.position
    local okHit, err = pcall(
        Network.Fire,
        "client_request_attack_5",
        view.id,
        rel,
        EntityRenderer.getLastUpdateTick(),
        view.position,
        180,
        view.fromUpdateTick
    )
    if not okHit then
        logThrottled("ac_launch_fire", "自动水晶：击飞请求失败 " .. tostring(err), 3)
        return "drop"
    end
    if okAttack and AttackStrength.resetAttackAndSwitchTickers then
        pcall(AttackStrength.resetAttackAndSwitchTickers)
    end
    state.acKnockUps = state.acKnockUps + 1
    state.acLastKnockUpAt = t
    state.acNextKnockUpAt = t + math.max(0.05, acNum(cfg.KnockUpCooldown, 0.4))
    state.lastAttackAt = t
    state.acLastAction = "launch"
    state.acLastActionAt = t
    if CFG.Debug then
        logEvent(string.format("自动水晶：剑击飞 %s entry=%.2f",
            tostring(viewName(view)), hit.entry or -1))
    end
    return "done"
end
AC_KNOCK.executeLaunch = acExecuteLaunch
end

local function acExecutePending(pending, t, ctx)
    local cfg = CFG.AutoCrystal
    local kind = pending.kind
    -- 多目标动作：临时把 ctx 的目标切到动作所属目标，后面沿用旧的目标校验/伤害重算。
    if pending.targetView then
        ctx.targetView = pending.targetView
        ctx.targetHealth = pending.targetHealth or ctx.targetHealth
        ctx.targetProfile = pending.targetProfile or ctx.targetProfile
        ctx.targetPosPlace = pending.targetPosPlace or ctx.targetPosPlace
        ctx.targetPosBreak = pending.targetPosBreak or ctx.targetPosBreak
        ctx.targetPosBase = pending.targetPosBase or ctx.targetPosBase
    end
    if pending.targetId ~= ctx.targetView.id then return "drop" end
    if kind == "launch" then
        return AC_KNOCK.executeLaunch(pending, t, ctx)
    elseif kind == "break" then
        local info = ctx.crystalById[pending.crystalId]
        if not info then return "drop" end
        local dead = state.acDeadUntil[info.id]
        if dead and t < dead then return "drop" end
        local eye = ctx.eye
        local dir
        if acUsesRotation() then
            local okLook, look = pcall(Movement.getLookVector)
            if not okLook or typeof(look) ~= "Vector3" then return "drop" end
            dir = look
        else
            local center = info.position + AC_UP
            local v = center - eye
            if v.Magnitude < 1e-4 then return "drop" end
            dir = v.Unit
        end
        local entry = RayMath.getRayBoxDistance(eye, dir, info.boxMin, info.boxMax, acBreakRange())
        if not entry then
            if acUsesRotation() then return "retry" end
            return "drop"
        end
        local blockD = blockStopDistance(eye, dir, entry)
        if blockD and blockD < entry - 0.03 then return "drop" end
        local nearest = acNearestCrystalOnRay(eye, dir, acBreakRange(), ctx.crystals)
        if nearest and nearest.id ~= info.id then return "retry" end
        local enemyDmg, selfDmg = acDamageAt(
            info.position, ctx.targetView, ctx.targetPosBreak,
            ctx.selfPosBreak, ctx.targetProfile, ctx.selfProfile
        )
        local ok, reason = acQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
        if not ok then
            state.acReason = reason or "动作失效"
            return "drop"
        end
        local hitPoint = eye + dir * entry
        if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
            pcall(Viewmodel.swing_5)
        end
        local okHit, err = pcall(Network.Fire, "client_request_crystal_hit", info.id, hitPoint)
        if not okHit then
            logThrottled("ac_hit_fire", "自动水晶：引爆请求失败 " .. tostring(err), 3)
            return "drop"
        end
        state.acBreakAttempts = state.acBreakAttempts + 1
        state.acPendingBreaks[info.id] = t + 0.35
        if state.acSpawnAtById and state.acSpawnAtById[info.id] then
            state.acLastSpawnToBreakMs = (now() - state.acSpawnAtById[info.id]) * 1000
            state.acSpawnAtById[info.id] = nil
            if state.acLastSpawnToBreakMs <= 100 then
                state.acInstantBreakCount = (state.acInstantBreakCount or 0) + 1
            end
        end
        if cfg.SetDead then state.acDeadUntil[info.id] = t + 0.15 end
        state.acNextBreakAt = t + acNum(cfg.BreakDelay, 0)
        state.acLastAction = "break"
        state.acLastActionAt = t
        if CFG.Debug then
            logEvent(string.format("自动水晶：引爆 id=%s 敌伤=%.1f 自伤=%.1f",
                tostring(info.id), enemyDmg, selfDmg))
        end
        return "done"
    elseif kind == "place" then
        if not cfg.SilentHotbar then
            if not acSelectSlot(pending.slot, false) then return "retry", 0.02 end
            if pending.expectedItem and acHeldBase() ~= pending.expectedItem then
                if t - (pending.startedAt or t) >= 0.06 then
                    pcall(Network.Fire, "client_request_select_slot", pending.slot)
                    state.acSelectFallbacks = state.acSelectFallbacks + 1
                    pending.startedAt = t
                end
                return "retry", 0.02
            end
        end
        local baseCell = pending.baseCell
        local crystalCell = pending.crystalCell
        local eye = ctx.eye
        local reach = acReach()
        local dir
        if acUsesRotation() then
            local okLook, look = pcall(Movement.getLookVector)
            if not okLook or typeof(look) ~= "Vector3" then return "drop" end
            dir = look
        else
            local v = pending.aim - eye
            if v.Magnitude < 1e-4 then return "drop" end
            dir = v.Unit
        end
        local okBase, clickedBase = pcall(CrystalRules.getClickedBaseCell, eye, dir, reach)
        if not okBase or clickedBase ~= baseCell then
            if acUsesRotation() then return "retry" end
            return "drop"
        end
        local okAir, air = pcall(CrystalRules.isCellAir, crystalCell)
        local okArea, area = pcall(BlockPlacement.isCellInBuildArea, crystalCell)
        if not okAir or not air or not okArea or not area then return "drop" end
        if ctx.crystalCells[crystalCell] then return "drop" end
        local enemyDmg, selfDmg = acDamageAt(
            pending.crystalPos, ctx.targetView, ctx.targetPosPlace,
            ctx.selfPosPlace, ctx.targetProfile, ctx.selfProfile
        )
        local ok, reason = acQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
        if not ok then
            state.acReason = reason or "动作失效"
            return "drop"
        end
        local okUse, err
        if cfg.SilentHotbar then
            okUse, err = AC_KNOCK.packetWithSlot(pending.slot, function()
                Network.Fire("client_request_item_use", "main", dir)
            end)
        else
            okUse, err = pcall(Network.Fire, "client_request_item_use", "main", dir)
        end
        if not okUse then
            logThrottled("ac_use_fire", "自动水晶：放置水晶请求失败 " .. tostring(err), 3)
            return "drop"
        end
        state.acPlaceAttempts = state.acPlaceAttempts + 1
        state.acPendingCrystalCells[crystalCell] = t + 0.5
        if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
            pcall(Viewmodel.swing_5)
        end
        state.acNextPlaceAt = t + acNum(cfg.PlaceDelay, 0)
        state.acLastAction = "place"
        state.acLastActionAt = t
        if CFG.Debug then
            logEvent(string.format("自动水晶：放水晶 cell=%s 敌伤=%.1f 自伤=%.1f",
                tostring(crystalCell), enemyDmg, selfDmg))
        end
        if cfg.IDPredict and ctx.maxCrystalId and ctx.maxCrystalId > 0 then
            local offset = math.max(1, math.floor(acNum(cfg.IDPredictOffset, 1)))
            local predictedId = ctx.maxCrystalId + offset
            local hitPoint = pending.crystalPos + AC_UP
            local okPred = pcall(Network.Fire, "client_request_crystal_hit", predictedId, hitPoint)
            if okPred then
                state.acPendingBreaks[predictedId] = t + 0.35
                state.acBreakAttempts = state.acBreakAttempts + 1
                logEvent("自动水晶：IDPredict 预测 id=" .. tostring(predictedId))
            end
        end
        return "done"
    elseif kind == "base" then
        local status, delay = acExecuteBase(pending, t, ctx)
        if status == "done" and pending.batchExtras then
            local extras = pending.batchExtras
            pending.batchExtras = nil
            for _, extra in ipairs(extras) do
                if extra.targetId ~= ctx.targetView.id then break end
                extra.startedAt = t
                local st = acExecuteBase(extra, t, ctx)
                if st == "retry" then
                    break
                elseif st == "done" then
                    state.acBaseBatchSent = state.acBaseBatchSent + 1
                end
            end
        end
        return status, delay
    end
    return "drop"
end

local function acTick(t, dt)
    if not acAlive() then return end
    local cfg = CFG.AutoCrystal
    if not (okER and okMove and okNet and okInv and okBlockPlacement and okCrystalRules and okCrystalRenderer) then
        logThrottled("ac_missing", "自动水晶：必要模块未加载", 5)
        return
    end
    if not localCanAttack() then
        state.acPending = nil
        return
    end
    if not state.acSaved then
        local prev = acSelectedSlot()
        if prev then
            state.acPrevSlot = prev
            state.acSaved = true
        end
    end

    local selfHealth = acLocalHealth()
    if cfg.AntiSuicide and selfHealth and selfHealth <= acNum(cfg.MinHealth, 0) then
        state.acPending = nil
        logThrottled("ac_low_hp", string.format("自动水晶：血量 %.1f 已低于保护线，暂停动作", selfHealth), 3)
        return
    end

    t = t or now()
    -- 没有目标时也检查补货，保证下一次需要水晶/黑曜石时快捷栏已经有货。
    pcall(acRefillTick, t)
    local cand = findTarget(t, acTargetRange())
    if not cand and cfg.KnockUp then
        -- 被黑曜石盒住的目标中心常被挡；补一次只针对盒子的隐蔽目标选择。
        cand = AC_KNOCK.findTarget(t)
    end
    if not cand then
        state.target = nil
        state.acTargetId = nil
        state.acPending = nil
        logThrottled("ac_no_target", "自动水晶：范围内没有可见的可用目标", 3)
        return
    end
    local targetView = cand.view
    state.target = targetView
    state.acTargetId = targetView.id
    state.selfHealth = selfHealth
    Hud.touch(targetView, t)

    if not selfHealth and cfg.AntiSuicide then
        state.acPending = nil
        logThrottled("ac_no_health", "自动水晶：读不到本地血量，暂停", 5)
        return
    end

    acNowCleanup(t)
    local ctx = acBuildContext(t, targetView, selfHealth)
    if not ctx then return end
    acUpdateConfirmations(t, ctx)

    -- zio Instant：服务器生成水晶时立刻允许扫描/引爆，不等 ScanInterval 和 BreakDelay。
    if state.acUrgentSpawn then
        state.acUrgentSpawn = false
        state.acNextScanAt = 0
        state.acNextBreakAt = 0
        if state.acPending and state.acPending.kind ~= "break" then
            state.acPending = nil
        end
    end

    if state.acPending then
        local pending = state.acPending
        if pending.targetId ~= targetView.id
            and not (ctx.targetsById and ctx.targetsById[pending.targetId]) then
            state.acPending = nil
        elseif t < pending.readyAt then
            return
        elseif t > pending.expiresAt then
            state.acPending = nil
            return
        else
            local status, retryDelay = acExecutePending(pending, t, ctx)
            if status == "retry" then
                pending.retries = (pending.retries or 0) + 1
                if pending.retries > (pending.maxRetries or 8) then
                    state.acPending = nil
                else
                    pending.readyAt = t + (retryDelay
                        or (acUsesRotation() and not pending.ghost and acRotationDelay() or 0.02))
                    if acUsesRotation() and not pending.ghost then acLookAt(pending.aim) end
                end
            else
                state.acPending = nil
            end
            return
        end
    end

    if t < state.acNextScanAt then return end
    state.acNextScanAt = t + math.max(0.02, acNum(cfg.ScanInterval, 0.05))
    local scanStart = now()
    state.acReason = ""
    local action, extraBases = acFindAction(t, ctx)
    state.acScanCount = state.acScanCount + 1
    state.acLastScanMs = (now() - scanStart) * 1000
    if action then
        if acStartPending(t, action) then
            if action.kind == "base" and extraBases and #extraBases > 0 then
                local pending = state.acPending
                if pending then
                    for _, extra in ipairs(extraBases) do
                        extra.slot = action.slot
                        extra.expectedItem = action.expectedItem
                        extra.startedAt = t
                        extra.readyAt = t
                        extra.expiresAt = action.expiresAt
                        extra.targetId = action.targetId
                        extra.useStoredPlacement = true
                    end
                    pending.batchExtras = extraBases
                end
            end
            state.acLastAction = action.kind
            if CFG.Debug then
                logEvent(string.format("自动水晶：选定 %s 敌伤=%.1f 自伤=%.1f",
                    tostring(action.kind), action.enemyDmg or 0, action.selfDmg or 0))
            end
            -- 静默模式不需要等相机转动：同一帧就可以执行，速度更快。
            local pending = state.acPending
            if pending and (not acUsesRotation() or pending.ghost)
                and t >= pending.readyAt and t <= pending.expiresAt then
                local status, retryDelay = acExecutePending(pending, t, ctx)
                if status == "retry" then
                    pending.retries = (pending.retries or 0) + 1
                    if pending.retries > (pending.maxRetries or 8) then
                        state.acPending = nil
                    else
                        pending.readyAt = t + (retryDelay or 0.02)
                    end
                elseif status == "done" or status == "drop" then
                    state.acPending = nil
                end
            end
        end
    end
end

local function acReset()
    state.acPending = nil
    state.acPendingBases = {}
    state.acPendingCrystalCells = {}
    state.acPendingBreaks = {}
    state.acDeadUntil = {}
    state.acNextScanAt = 0
    state.acNextPlaceAt = 0
    state.acNextBreakAt = 0
    state.acNextBaseAt = 0
    state.acNextKnockUpAt = 0
    state.acLastPlaceCell = nil
    state.acLastPlaceDamage = nil
    state.acUrgentSpawn = false
    state.acReason = ""
end

-- 调试/离线验证入口，不参与自动流程；放在这里方便以后单独核对扫描和伤害模型。
if getgenv().__BPKA then
    getgenv().__BPKA.acDebug = {
        localHealth = acLocalHealth,
        gearProfile = acGearProfile,
        damageAt = acDamageAt,
        qualifies = acQualifies,
        baseTopRay = acBaseTopRay,
        findBasePlacement = acFindBasePlacement,
        scanCrystals = acScanCrystals,
        scanExistingBases = acScanExistingBases,
        scanBasePlace = acScanBasePlace,
        buildContext = acBuildContext,
        refillTick = acRefillTick,
        boxedAt = AC_KNOCK.boxedAt,
        findSwordHit = AC_KNOCK.findSwordHit,
        findKnockUp = AC_KNOCK.findKnockUp,
        findTarget = AC_KNOCK.findTarget,
        ghostPlacement = AC_KNOCK.ghostPlacement,
        packetSelectSlot = AC_KNOCK.packetSelectSlot,
        packetWithSlot = AC_KNOCK.packetWithSlot,
    }
end

-- ─────────────────────────────────────────────────────
-- 4.55 AnchorAura（锚光环，参考 Meteor/Wurst 的 AnchorAura）
--   已有锚：主手 Glow Block 右击充能，再用主手非 Glow Block 物品右击引爆。
--   锚的爆炸威力来自 Shared.RespawnAnchors（5），爆心在锚格中心。
--   没有可用锚且 AutoPlace 开启时，在目标附近找可放格放 respawn_anchor。
-- ─────────────────────────────────────────────────────
local AN = {}
do
local okRespawn, RespawnAnchors = reqShared("RespawnAnchors")
local AN_BLOCK = (okRespawn and RespawnAnchors.BLOCK_NAME) or "respawn_anchor"
local AN_FUEL = (okRespawn and RespawnAnchors.FUEL_ITEM_ID) or "glowstone"
local AN_POWER = (okRespawn and tonumber(RespawnAnchors.EXPLOSION_POWER)) or 5
local AN_MAX_CHARGE = (okRespawn and tonumber(RespawnAnchors.MAX_CHARGE)) or 4
local AN_FACE_DIRS = AC_FACE_DIRS
local AN_COVER_RANK = {
    obsidian = 100, crying_obsidian = 95, netherite_block = 90,
    ancient_debris = 85, ender_chest = 80, bedrock = 78,
    iron_block = 70, gold_block = 70, diamond_block = 70,
    emerald_block = 70, cobblestone = 60, mossy_cobblestone = 60,
    stone = 58, stone_bricks = 56, deepslate_bricks = 56,
    bricks = 54, mud_bricks = 54, polished_blackstone = 54,
    oak_planks = 50, spruce_planks = 50, dark_oak_planks = 50,
    dirt = 40, grass_block = 40, sand = 38, gravel = 38,
    netherrack = 38, white_concrete = 36, black_concrete = 36,
    gray_concrete = 36, light_gray_concrete = 36,
    white_wool = 34, red_wool = 34, blue_wool = 34,
}
local AN_COVER_MIN_REDUCTION = 0.5

local function anAlive()
    return not state.stopped and CFG.AnchorAura.Enabled == true
end

local function anTargetRange()
    return math.max(1, acNum(CFG.AnchorAura.TargetRange, 4.5))
end

local function anPlaceReach()
    local build = buildReach()
    return math.clamp(acNum(CFG.AnchorAura.PlaceRange, build), 0.5, build)
end

local function anBreakReach()
    return math.max(0.5, acNum(CFG.AnchorAura.BreakRange, 4.5))
end

local function anUsesRotation()
    return CFG.AnchorAura.Rotation == true
        and CFG.AnchorAura.Silent ~= true
        and lookSetter ~= nil
end

local function anGetCharge(model)
    if not model then return 0 end
    local okState, st = pcall(BlockPlacement.getBlockState, model)
    if not okState or type(st) ~= "table" then return 0 end
    local props = st.propertyLookup
    if okRespawn and type(RespawnAnchors.getCharge) == "function" then
        local okCharge, charge = pcall(RespawnAnchors.getCharge, props)
        if okCharge then return math.floor(tonumber(charge) or 0) end
    end
    return math.floor(tonumber(type(props) == "table" and props.charges) or 0)
end

local function anPlacedBlockFolders()
    local folders = {}
    local names = (okCfg and GameCfg.world and GameCfg.world.collisionFolderNameList)
        or { "Clips", "Maps" }
    local blocksFolderName = (okCfg and GameCfg.building and GameCfg.building.blocksFolderName)
        or "Blocks"
    for _, name in ipairs(names) do
        local worldFolder = workspace:FindFirstChild(name)
        local blocksFolder = worldFolder and worldFolder:FindFirstChild(blocksFolderName)
        if blocksFolder then folders[#folders + 1] = blocksFolder end
    end
    return folders
end

local function anViewVelocity(view)
    if not CFG.AnchorAura.Predict then return Vector3.zero end
    local to = view.targetPosition or view.position
    local from = view.fromPosition or to
    local t1 = tonumber(view.targetUpdateTick)
    local t0 = tonumber(view.fromUpdateTick)
    if to and from and t1 and t0 and t1 > t0 then
        local v = (to - from) / (t1 - t0)
        if v.Magnitude <= 50 then return v end
    end
    return Vector3.zero
end

local function anPredictView(view, ticks)
    if not CFG.AnchorAura.Predict then return view.position end
    local base = view.targetPosition or view.position
    return base + anViewVelocity(view) * math.max(0, ticks or 0)
end

local function anSelfVelocity()
    if not CFG.AnchorAura.Predict then return Vector3.zero end
    if okMove and type(Movement.getVelocity) == "function" then
        local ok, vel = pcall(Movement.getVelocity)
        if ok and typeof(vel) == "Vector3" and vel.Magnitude <= 50 then return vel end
    end
    return Vector3.zero
end

local function anPredictSelf(pos, ticks, vel)
    if not CFG.AnchorAura.Predict then return pos end
    return pos + (vel or anSelfVelocity()) * math.max(0, ticks or 0)
end

local function anSlabAxis(origin, dir, lo, hi, tmin, tmax)
    if math.abs(dir) < 1e-6 then
        if origin < lo or origin > hi then return nil end
        return tmin, tmax
    end
    local inv = 1 / dir
    local t1 = (lo - origin) * inv
    local t2 = (hi - origin) * inv
    if t1 > t2 then t1, t2 = t2, t1 end
    if t1 > tmin then tmin = t1 end
    if t2 < tmax then tmax = t2 end
    if tmin > tmax then return nil end
    return tmin, tmax
end

local function anRayHitsBlockCell(origin, dir, maxDist, cell)
    local tmin, tmax = 0, maxDist
    tmin, tmax = anSlabAxis(origin.X, dir.X, cell.X, cell.X + 1, tmin, tmax)
    if not tmin then return false end
    tmin, tmax = anSlabAxis(origin.Y, dir.Y, cell.Y, cell.Y + 1, tmin, tmax)
    if not tmin then return false end
    tmin, tmax = anSlabAxis(origin.Z, dir.Z, cell.Z, cell.Z + 1, tmin, tmax)
    if not tmin then return false end
    return tmax >= 0 and tmin <= maxDist and tmax >= 0.01
end

-- 锚的爆心就在锚格中心，计算暴露值时从锚格边界外开始，忽略即将被炸掉的锚本身。
-- extraCells 用于落盘前模拟“准备放的挡板”，不修改世界。
local function anExposure(center, lo, hi, extraCells)
    if not (okBlockPlacement and okBlocks and okPhysics) then return 1 end
    local nx, ny, nz = 3, 5, 3
    local visible, total = 0, 0
    local sx = hi.X - lo.X
    local sy = hi.Y - lo.Y
    local sz = hi.Z - lo.Z
    for ix = 0, nx - 1 do
        for iy = 0, ny - 1 do
            for iz = 0, nz - 1 do
                local sample = Vector3.new(
                    lo.X + sx * ((ix + 0.5) / nx),
                    lo.Y + sy * ((iy + 0.5) / ny),
                    lo.Z + sz * ((iz + 0.5) / nz)
                )
                total = total + 1
                local v = sample - center
                local dist = v.Magnitude
                if dist < 0.05 then
                    visible = visible + 1
                else
                    local dir = v / dist
                    local axis = math.max(math.abs(dir.X), math.abs(dir.Y), math.abs(dir.Z))
                    local exit = axis > 1e-4 and (0.5 / axis) or 0
                    if dist <= exit + 0.03 then
                        visible = visible + 1
                    else
                        local start = exit + 0.001
                        local remain = dist - start
                        local bd = blockStopDistance(center + dir * start, dir, remain)
                        local blocked = bd ~= nil and bd < remain - 0.03
                        if not blocked and extraCells then
                            for _, cell in ipairs(extraCells) do
                                if anRayHitsBlockCell(center + dir * start, dir, remain, cell) then
                                    blocked = true
                                    break
                                end
                            end
                        end
                        if not blocked then
                            visible = visible + 1
                        end
                    end
                end
            end
        end
    end
    if total == 0 then return 1 end
    return visible / total
end

local function anDamageAt(center, targetView, targetPos, selfPos, targetProf, selfProf, extraCells)
    if not (okPhysics and targetView) then return 0, 0 end
    local targetLo, targetHi = acViewBoxAt(targetView, targetPos)
    local selfLo, selfHi = acLocalBoxAt(selfPos)
    local expTarget = anExposure(center, targetLo, targetHi, extraCells)
    local expSelf = anExposure(center, selfLo, selfHi, extraCells)
    local rawTarget = acRawExplosionDamage(center, targetPos, expTarget, AN_POWER)
    local rawSelf = acRawExplosionDamage(center, selfPos, expSelf, AN_POWER)
    return acApplyDefenses(rawTarget, targetProf), acApplyDefenses(rawSelf, selfProf)
end

local function anQualifies(enemyDmg, selfDmg, selfHealth, targetView)
    local cfg = CFG.AnchorAura
    if enemyDmg < acNum(cfg.MinEnemyDamage, 0) then
        return false, "对敌伤害不足"
    end
    local targetHealth = targetView and tonumber(targetView.health) or nil
    local lethal = targetHealth ~= nil and targetHealth > 0 and enemyDmg >= targetHealth
    if not (cfg.LethalBypass and lethal) then
        if selfDmg > acNum(cfg.MaxSelfDamage, 999) then
            return false, "自伤超过上限"
        end
        if cfg.Efficient and enemyDmg <= selfDmg then
            return false, "对敌伤害不高于自伤"
        end
    end
    if cfg.AntiSuicide then
        local minHp = acNum(cfg.MinHealth, 0)
        if not selfHealth then
            return false, "读不到本地血量"
        end
        if selfHealth - selfDmg <= minHp then
            return false, "会把自己炸到安全线以下"
        end
    end
    return true
end

-- zio AnchorAura：每个锚位/每个锚对范围内所有目标算伤害，取最佳目标。
ANTargets = {}

function ANTargets.entry(view, placeTicks, breakTicks)
    local okGear, gear = pcall(readGear, view)
    return {
        view = view,
        health = tonumber(view.health) or 0,
        profile = acGearProfile(okGear and gear or nil),
        posPlace = anPredictView(view, placeTicks),
        posBreak = anPredictView(view, breakTicks),
    }
end

function ANTargets.build(primaryView, myPos, placeTicks, breakTicks)
    local list = {}
    local byId = {}
    local function add(view)
        if not view or byId[view.id] then return end
        if view ~= primaryView then
            if not targetAllowed(view, myPos) then return end
            if (view.position - myPos).Magnitude > anTargetRange() then return end
        end
        local entry = ANTargets.entry(view, placeTicks, breakTicks)
        list[#list + 1] = entry
        byId[view.id] = entry
    end
    add(primaryView)
    if okER and EntityRenderer.getEntityViewList_5 then
        local ok, views = pcall(EntityRenderer.getEntityViewList_5)
        if ok and type(views) == "table" then
            for _, view in ipairs(views) do
                if targetAllowed(view, myPos) then add(view) end
            end
        end
    end
    return list, byId
end

function ANTargets.attach(action, entry)
    if not (action and entry) then return action end
    action.targetId = entry.view.id
    action.targetView = entry.view
    action.targetHealth = entry.health
    action.targetProfile = entry.profile
    action.targetPosPlace = entry.posPlace
    action.targetPosBreak = entry.posBreak
    return action
end

function ANTargets.evaluate(ctx, center, posKind, selfPos, extraCells)
    local bestEntry, bestEnemy, bestReason, maxEnemy = nil, -1, nil, 0
    local selfDmg = 0
    for _, entry in ipairs(ctx.targets or {}) do
        local eDmg, sDmg = anDamageAt(
            center, entry.view, entry[posKind], selfPos,
            entry.profile, ctx.selfProfile, extraCells
        )
        selfDmg = sDmg
        if eDmg > maxEnemy then maxEnemy = eDmg end
        local ok, reason = anQualifies(eDmg, sDmg, ctx.selfHealth, entry.view)
        if ok and eDmg > bestEnemy then
            bestEntry, bestEnemy = entry, eDmg
        elseif not ok then
            bestReason = reason
        end
    end
    if not bestEntry then
        return nil, math.max(0, maxEnemy), selfDmg, bestReason, maxEnemy
    end
    return bestEntry, bestEnemy, selfDmg, nil, maxEnemy
end

local function anFindAnchorHit(model, cell, eye, reach)
    local center = cell + Vector3.new(0.5, 0.5, 0.5)
    local best, bestDist = nil, nil
    for _, n in ipairs(AN_FACE_DIRS) do
        local face = center + n * 0.5
        local v = face - eye
        local dist = v.Magnitude
        if dist > 0.05 and dist <= reach - 0.03
            and (not bestDist or dist < bestDist)
            and (eye - face):Dot(n) >= -0.01 then
            local dir = v / dist
            local okHit, hit = pcall(BlockPlacement.raycastTarget, eye, dir, reach)
            if okHit and hit then
                local hitModel = BlockPlacement.getBlockInstance(hit.part)
                if hitModel == model then
                    best = {
                        aim = face,
                        hit = hit,
                        dir = dir,
                        dist = dist,
                        normal = n,
                    }
                    bestDist = dist
                end
            end
        end
    end
    return best
end

local function anFindPlacement(cell, eye, reach, hulls)
    if not (okBlockPlacement and okPhysics) then return nil end
    local okValid, valid = pcall(function()
        return BlockPlacement.isCellEmpty(cell)
            and BlockPlacement.isCellSupported(cell)
            and BlockPlacement.isCellInBuildArea(cell)
            and BlockPlacement.isCellClearOfHulls(cell, hulls)
    end)
    if not okValid or not valid then return nil end

    local center = cell + Vector3.new(0.5, 0.5, 0.5)
    if CFG.AnchorAura.GhostPlace then
        local gp = AC_KNOCK.ghostPlacement(cell, eye, reach)
        if gp then return gp end
    end
    local best, bestDist = nil, math.huge
    for _, n in ipairs(AN_FACE_DIRS) do
        local face = center + n * 0.5
        local v = face - eye
        local dist = v.Magnitude
        if dist > 0.15 and dist <= reach - 0.03 and dist < bestDist then
            local dir = v / dist
            local okHit, hit = pcall(BlockPlacement.raycastTarget, eye, dir, reach)
            if okHit and hit then
                local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, hit)
                if okCell and placeCell == cell then
                    local okCtx, ctx = pcall(BlockPlacement.getPlacementContext, hit, dir)
                    local okFolder, worldFolder = pcall(BlockPlacement.getWorldFolder, hit.part)
                    if okCtx and ctx and okFolder and worldFolder then
                        best = {
                            cell = cell,
                            center = center,
                            aim = face,
                            hit = hit,
                            dir = dir,
                            dist = dist,
                            worldFolder = worldFolder,
                            faceNormal = ctx.faceNormal,
                            hitHeight = ctx.hitHeight,
                        }
                        bestDist = dist
                    end
                end
            end
        end
    end
    return best
end

local function anScanAnchors(ctx, t)
    local eye = ctx.eye
    local reach = anBreakReach()
    local bestCharged, bestUncharged = nil, nil
    local bestEnemy = 0
    local hasCooling = false
    local seen = {}
    for _, folder in ipairs(anPlacedBlockFolders()) do
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") and BlockPlacement.getBlockItemId(model) == AN_BLOCK then
                local cell = BlockPlacement.getBlockCell(model)
                if cell and not seen[cell] then
                    seen[cell] = true
                    local untilAt = state.anCellCooldown[cell]
                    if untilAt and t < untilAt then
                        hasCooling = true
                    else
                        local center = cell + Vector3.new(0.5, 0.5, 0.5)
                        local rawAny = 0
                        for _, entry in ipairs(ctx.targets or {}) do
                            local raw = acRawExplosionDamage(center, entry.posBreak, 1, AN_POWER)
                            if raw > rawAny then rawAny = raw end
                        end
                        if #(ctx.targets or {}) == 0 then
                            rawAny = acRawExplosionDamage(center, ctx.targetPosBreak, 1, AN_POWER)
                        end
                        if rawAny > 0 then
                            local hit = anFindAnchorHit(model, cell, eye, reach)
                            if hit then
                                local entryTarget, enemyDmg, selfDmg, reason, maxEnemy = ANTargets.evaluate(
                                    ctx, center, "posBreak", ctx.selfPosBreak
                                )
                                if maxEnemy > bestEnemy then bestEnemy = maxEnemy end
                                if entryTarget then
                                    local charge = anGetCharge(model)
                                    local score = enemyDmg * 1000 - selfDmg * 100 - hit.dist
                                    local cand = ANTargets.attach({
                                        kind = charge > 0 and "explode" or "charge",
                                        cell = cell,
                                        model = model,
                                        center = center,
                                        aim = hit.aim,
                                        hit = hit.hit,
                                        hitPos = hit.hit.position,
                                        dist = hit.dist,
                                        charge = charge,
                                        enemyDmg = enemyDmg,
                                        selfDmg = selfDmg,
                                        score = score,
                                    }, entryTarget)
                                    if charge > 0 then
                                        if not bestCharged or score > bestCharged.score then
                                            bestCharged = cand
                                        end
                                    elseif not bestUncharged or score > bestUncharged.score then
                                        bestUncharged = cand
                                    end
                                else
                                    state.anReason = reason or state.anReason
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestCharged, bestUncharged, bestEnemy, hasCooling
end

local function anScanPlace(ctx, t)
    local cfg = CFG.AnchorAura
    local eye = ctx.eye
    local reach = anPlaceReach()
    local targetCells = {}
    local seenCells = {}
    for _, entry in ipairs(ctx.targets or {}) do
        targetCells[#targetCells + 1] = cellOf(entry.posPlace)
    end
    if #targetCells == 0 then targetCells[1] = cellOf(ctx.targetPosPlace) end
    local hulls = acHullList(ctx.selfPosPlace)
    local approx = {}
    for _, targetCell in ipairs(targetCells) do
        for dx = -2, 2 do
            for dz = -2, 2 do
                for dy = -2, 1 do
                    local cell = targetCell + Vector3.new(dx, dy, dz)
                    if not seenCells[cell] then
                        seenCells[cell] = true
                        local untilAt = state.anPlaceCooldown[cell]
                        if not (untilAt and t < untilAt) then
                            local okCell, placeable = pcall(function()
                                return BlockPlacement.isCellEmpty(cell)
                                    and BlockPlacement.isCellSupported(cell)
                                    and BlockPlacement.isCellInBuildArea(cell)
                                    and BlockPlacement.isCellClearOfHulls(cell, hulls)
                            end)
                            if okCell and placeable then
                                local center = cell + Vector3.new(0.5, 0.5, 0.5)
                                local enemyRaw = 0
                                for _, entry in ipairs(ctx.targets or {}) do
                                    local raw = acRawExplosionDamage(center, entry.posPlace, 1, AN_POWER)
                                    if raw > enemyRaw then enemyRaw = raw end
                                end
                                if #(ctx.targets or {}) == 0 then
                                    enemyRaw = acRawExplosionDamage(center, ctx.targetPosPlace, 1, AN_POWER)
                                end
                                if enemyRaw > 0 then
                                    local selfRaw = acRawExplosionDamage(center, ctx.selfPosPlace, 1, AN_POWER)
                                    approx[#approx + 1] = {
                                        cell = cell,
                                        center = center,
                                        enemyRaw = enemyRaw,
                                        selfRaw = selfRaw,
                                        sort = enemyRaw - selfRaw * 0.5,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(approx, function(a, b) return a.sort > b.sort end)

    local best, bestEnemy = nil, 0
    local maxEval = math.min(#approx, 16)
    for i = 1, maxEval do
        local cand = approx[i]
        local place = anFindPlacement(cand.cell, eye, reach, hulls)
        if place then
            local entryTarget, enemyDmg, selfDmg, reason, maxEnemy = ANTargets.evaluate(
                ctx, cand.center, "posPlace", ctx.selfPosPlace
            )
            if maxEnemy > bestEnemy then bestEnemy = maxEnemy end
            if entryTarget then
                local score = enemyDmg * 1000 - selfDmg * 100 - place.dist
                if not best or score > best.score then
                    best = ANTargets.attach({
                        kind = "place",
                        cell = cand.cell,
                        center = cand.center,
                        aim = place.aim,
                        placement = place,
                        ghost = place.ghost == true,
                        enemyDmg = enemyDmg,
                        selfDmg = selfDmg,
                        score = score,
                    }, entryTarget)
                end
            else
                state.anReason = reason or state.anReason
            end
        end
    end
    state.anCandidates = #approx
    return best, bestEnemy
end

local function anFindDetonateSlot()
    local inv = getInventoryTable()
    if not inv then return nil, nil end
    local prev = state.anPrevSlot
    if prev and invStackCount(inv, prev) > 0 then
        local st = inv[prev]
        if type(st) == "table" and baseItemId(st.itemId) ~= AN_FUEL
            and baseItemId(st.itemId) ~= AN_BLOCK then
            return prev, st
        end
    end
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0
            and baseItemId(st.itemId) ~= AN_FUEL
            and baseItemId(st.itemId) ~= AN_BLOCK then
            local def = Items and Items[baseItemId(st.itemId) or ""]
            if def and (def.kind == "sword" or def.kind == "mace") then
                return slot, st
            end
        end
    end
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0
            and baseItemId(st.itemId) ~= AN_FUEL
            and baseItemId(st.itemId) ~= AN_BLOCK then
            return slot, st
        end
    end
    -- 极端情况：快捷栏只有 Glow Block 和 Blast Anchor，用锚本体也能引爆（前提是副手不是 Glow Block）。
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0
            and baseItemId(st.itemId) ~= AN_FUEL then
            return slot, st
        end
    end
    return nil, nil
end

local function anFindCoverSlot()
    local inv = getInventoryTable()
    if not inv then return nil, nil end
    local bestSlot, bestId, bestRank = nil, nil, 0
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local id = baseItemId(st.itemId)
            local rank = id and AN_COVER_RANK[id] or nil
            if rank and rank > bestRank then
                bestSlot, bestId, bestRank = slot, id, rank
            end
        end
    end
    return bestSlot, bestId
end

-- 在自己和锚之间找一格能挡射线、且不会把对敌伤害挡到不合格的位置。
-- 先用 extraCells 在内存里模拟挡板，再验证实际可放置；不修改世界。
local function anFindCover(ctx, anchorCand)
    local cfg = CFG.AnchorAura
    if not cfg.SelfCover or not anchorCand or not anchorCand.cell then return nil end
    local slot, coverId = anFindCoverSlot()
    if not slot or not coverId then return nil end
    if anchorCand.selfDmg <= 0.01 then return nil end
    if anchorCand.targetView then
        ctx.targetView = anchorCand.targetView
        ctx.targetHealth = anchorCand.targetHealth or ctx.targetHealth
        ctx.targetProfile = anchorCand.targetProfile or ctx.targetProfile
        ctx.targetPosPlace = anchorCand.targetPosPlace or ctx.targetPosPlace
        ctx.targetPosBreak = anchorCand.targetPosBreak or ctx.targetPosBreak
    end
    -- 候选格按当前真实站位找（预测 2 tick 可能多跳一格，导致“面前”没有合法格）；
    -- 伤害仍用 ctx.selfPosBreak 的预测位置估算，避免为过时位置放挡板。
    local selfFeet = cellOf(ctx.selfPos)
    local selfCenter = selfFeet + Vector3.new(0.5, 0.5, 0.5)
    local anchorCenter = anchorCand.center
    local selfToAnchor = anchorCenter - selfCenter
    if selfToAnchor.Magnitude < 0.75 then return nil end
    local baseEnemy, baseSelf = anDamageAt(
        anchorCand.center, ctx.targetView, ctx.targetPosBreak,
        ctx.selfPos, ctx.targetProfile, ctx.selfProfile
    )
    if baseSelf <= 0.01 then return nil end
    local reach = anPlaceReach()
    local hulls = acHullList()
    local dirs = {
        Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
        Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
    }
    local seen = {}
    local best = nil
    for _, dir in ipairs(dirs) do
        for step = 1, 2 do
            for dy = 0, 1 do
                local cell = selfFeet + dir * step + Vector3.new(0, dy, 0)
                if cell ~= anchorCand.cell and not seen[cell] then
                    seen[cell] = true
                    local cellCenter = cell + Vector3.new(0.5, 0.5, 0.5)
                    local fromSelf = cellCenter - selfCenter
                    local along = fromSelf:Dot(selfToAnchor)
                    local ahead = selfToAnchor.Magnitude
                    if fromSelf.Magnitude <= ahead - 0.1 and along > 0.1 then
                        local enemyDmg, selfDmg = anDamageAt(
                            anchorCand.center, ctx.targetView, ctx.targetPosBreak,
                            ctx.selfPos, ctx.targetProfile, ctx.selfProfile, { cell }
                        )
                        if selfDmg <= baseSelf - AN_COVER_MIN_REDUCTION then
                            local ok = anQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
                            if ok then
                                local place = anFindPlacement(cell, ctx.eye, reach, hulls)
                                if place then
                                    local score = (baseSelf - selfDmg) * 100
                                        - (baseEnemy - enemyDmg) * 10
                                        - place.dist * 0.1
                                    if not best or score > best.score then
                                        best = {
                                            kind = "cover",
                                            targetId = ctx.targetView.id,
                                            targetView = ctx.targetView,
                                            targetHealth = ctx.targetHealth,
                                            targetProfile = ctx.targetProfile,
                                            targetPosPlace = ctx.targetPosPlace,
                                            targetPosBreak = ctx.targetPosBreak,
                                            anchorCell = anchorCand.cell,
                                            cell = cell,
                                            aim = place.aim,
                                            placement = place,
                                            ghost = place.ghost == true,
                                            coverSlot = slot,
                                            coverId = coverId,
                                            enemyDmg = enemyDmg,
                                            selfDmg = selfDmg,
                                            score = score,
                                        }
                                    end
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

local function anFindAction(t, ctx)
    local cfg = CFG.AnchorAura
    local charged, uncharged, bestEnemy, cooling = anScanAnchors(ctx, t)
    local anchorSlot = findHotbarSlot(function(id) return baseItemId(id) == AN_BLOCK end)
    local glowSlot = findHotbarSlot(function(id) return baseItemId(id) == AN_FUEL end)
    local detSlot = anFindDetonateSlot()
    local placeCand = nil
    if cfg.AutoPlace and not charged and not uncharged and not cooling
        and t >= (state.anPlaceExpectUntil or 0)
        and anchorSlot and glowSlot then
        placeCand = anScanPlace(ctx, t)
    end

    local chosen = nil
    local chosenAnchor = nil
    if detSlot then
        if charged and t >= state.anNextBreakAt then
            chosen, chosenAnchor = charged, charged
        elseif uncharged and glowSlot and t >= state.anNextChargeAt then
            chosen, chosenAnchor = uncharged, uncharged
        elseif placeCand and anchorSlot and glowSlot and t >= state.anNextPlaceAt then
            chosen = placeCand
        end
    end

    if chosenAnchor and cfg.SelfCover
        and not state.anCoveredCells[chosenAnchor.cell]
        and t >= (state.anCoverFailAt or 0) then
        local cover = anFindCover(ctx, chosenAnchor)
        if cover then
            chosen = cover
        else
            state.anCoverFailAt = t + 0.5
        end
    end

    if chosen then
        state.anBestEnemy = chosen.enemyDmg or 0
        state.anBestSelf = chosen.selfDmg or 0
        state.anReason = chosen.kind
    elseif charged then
        state.anReason = not detSlot and "快捷栏没有可引爆的非 Glow Block 物品" or "动作冷却中"
    elseif uncharged then
        state.anReason = not glowSlot and "快捷栏缺少 Glow Block" or "动作冷却中"
    elseif placeCand then
        state.anReason = "动作冷却中"
    elseif cooling then
        state.anReason = "已有锚正在处理"
    elseif cfg.AutoPlace then
        if not anchorSlot then
            state.anReason = "快捷栏缺少 Blast Anchor"
        elseif not glowSlot then
            state.anReason = "快捷栏缺少 Glow Block"
        else
            state.anReason = "没有满足条件的锚位"
        end
    else
        state.anReason = "没有可用锚"
    end
    if bestEnemy and bestEnemy > state.anBestEnemy then
        state.anBestEnemy = bestEnemy
    end
    return chosen
end

local function anNowCleanup(t)
    for cell, expires in pairs(state.anCellCooldown) do
        if t >= expires then state.anCellCooldown[cell] = nil end
    end
    for cell, expires in pairs(state.anPlaceCooldown) do
        if t >= expires then state.anPlaceCooldown[cell] = nil end
    end
end

local function anStartPending(t, action)
    local cfg = CFG.AnchorAura
    if cfg.DryRun then
        state.anLastAction = tostring(action.kind) .. " (dry)"
        if CFG.Debug then
            logEvent(string.format("锚光环(dry)：%s 敌伤=%.1f 自伤=%.1f",
                tostring(action.kind), action.enemyDmg or 0, action.selfDmg or 0))
        end
        return true
    end
    if not state.anSaved then
        local prev = acSelectedSlot()
        if prev then
            state.anPrevSlot = prev
            state.anSaved = true
        end
    end

    local slot, expected = nil, nil
    if action.kind == "place" then
        slot = findHotbarSlot(function(id) return baseItemId(id) == AN_BLOCK end)
        expected = AN_BLOCK
    elseif action.kind == "charge" then
        slot = findHotbarSlot(function(id) return baseItemId(id) == AN_FUEL end)
        expected = AN_FUEL
    elseif action.kind == "explode" then
        local stack
        slot, stack = anFindDetonateSlot()
        expected = stack and baseItemId(stack.itemId) or nil
    elseif action.kind == "cover" then
        slot = action.coverSlot
        expected = action.coverId
    end
    if not slot or not expected or expected == AN_FUEL and action.kind == "explode" then
        logThrottled("an_no_item_" .. tostring(action.kind), "锚光环：缺少当前动作所需物品", 5)
        return false
    end
    action.slot = slot
    action.expectedItem = expected
    local silentPlacement = cfg.SilentHotbar
        and (action.kind == "place" or action.kind == "cover")
    if not silentPlacement then
        if not acSelectSlot(slot, true) then
            logThrottled("an_select", "锚光环：切换物品失败", 3)
            return false
        end
    end
    action.startedAt = t
    action.retries = 0
    local rotate = anUsesRotation() and not action.ghost
    action.readyAt = t + (rotate and acRotationDelay() or 0)
    action.expiresAt = t + 0.5
    state.anPending = action
    if rotate then acLookAt(action.aim) end
    return true
end

local function anEnsureHeld(pending, t)
    if not acSelectSlot(pending.slot, false) then return false, 0.02 end
    if pending.expectedItem and acHeldBase() ~= pending.expectedItem then
        if t - (pending.startedAt or t) >= 0.06 then
            pcall(Network.Fire, "client_request_select_slot", pending.slot)
            state.acSelectFallbacks = state.acSelectFallbacks + 1
            pending.startedAt = t
        end
        return false, 0.02
    end
    return true
end

local function anExecuteCover(pending, t, ctx)
    local cfg = CFG.AnchorAura
    local methodName = tostring(pending.kind)
    local anchorModel = BlockPlacement.getPlacedBlockAt(pending.anchorCell)
    if not anchorModel or baseItemId(BlockPlacement.getBlockItemId(anchorModel)) ~= AN_BLOCK then
        return "drop"
    end
    local cell = pending.cell
    local okValid, valid = pcall(function()
        return BlockPlacement.isCellEmpty(cell)
            and BlockPlacement.isCellSupported(cell)
            and BlockPlacement.isCellInBuildArea(cell)
    end)
    if not okValid or not valid then return "drop" end
    local anchorCenter = pending.anchorCell + Vector3.new(0.5, 0.5, 0.5)
    local enemyDmg, selfDmg = anDamageAt(
        anchorCenter, ctx.targetView, ctx.targetPosBreak,
        ctx.selfPos, ctx.targetProfile, ctx.selfProfile, { cell }
    )
    if not anQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView) then return "drop" end

    local eye = ctx.eye
    local reach = anPlaceReach()
    local hit, ctxPlace, dir
    if anUsesRotation() and not pending.ghost then
        local okLook, look = pcall(Movement.getLookVector)
        if not okLook or typeof(look) ~= "Vector3" then return "drop" end
        local okRay, rayHit = pcall(BlockPlacement.raycastTarget, eye, look, reach)
        if not okRay or not rayHit then return "retry" end
        local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, rayHit)
        if not okCell or placeCell ~= cell then return "retry" end
        local okCtx, pc = pcall(BlockPlacement.getPlacementContext, rayHit, look)
        if not okCtx or not pc then return "drop" end
        hit, ctxPlace, dir = rayHit, pc, look
    else
        hit = pending.placement and pending.placement.hit
        if not hit then return "drop" end
        dir = pending.aim - eye
        if dir.Magnitude < 1e-4 then return "drop" end
        dir = dir.Unit
        local okCtx, pc = pcall(BlockPlacement.getPlacementContext, hit, dir)
        if not okCtx or not pc then return "drop" end
        ctxPlace = pc
    end
    if not hit or not ctxPlace then return "drop" end
    local okFolder, worldFolder = pcall(BlockPlacement.getWorldFolder, hit.part)
    if not okFolder or not worldFolder then return "drop" end
    if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local okPlace, err
    if cfg.SilentHotbar then
        okPlace, err = AC_KNOCK.packetWithSlot(pending.slot, function()
            state.blockSeq = state.blockSeq + 1
            Network.Fire(
                "client_request_place_block",
                state.blockSeq,
                worldFolder,
                cell,
                ctxPlace.faceNormal,
                ctxPlace.hitHeight
            )
        end)
    else
        state.blockSeq = state.blockSeq + 1
        okPlace, err = pcall(
            Network.Fire,
            "client_request_place_block",
            state.blockSeq,
            worldFolder,
            cell,
            ctxPlace.faceNormal,
            ctxPlace.hitHeight
        )
    end
    if not okPlace then
        logThrottled("an_cover_fire", "锚光环：挡板放置请求失败 " .. tostring(err), 3)
        return "drop"
    end
    state.anCovers = state.anCovers + 1
    state.anCoveredCells[pending.anchorCell] = true
    state.anPlaceCooldown[cell] = t + 0.35
    state.anNextChargeAt = math.max(state.anNextChargeAt or 0, t + 0.12)
    state.anNextBreakAt = math.max(state.anNextBreakAt or 0, t + 0.12)
    state.anLastAction = methodName
    state.anLastActionAt = t
    if CFG.Debug then
        logEvent(string.format("锚光环：放挡板 cell=%s 对敌=%.1f 自伤=%.1f",
            tostring(cell), enemyDmg, selfDmg))
    end
    return "done"
end

local function anExecutePending(pending, t, ctx)
    local cfg = CFG.AnchorAura
    if pending.targetView then
        ctx.targetView = pending.targetView
        ctx.targetHealth = pending.targetHealth or ctx.targetHealth
        ctx.targetProfile = pending.targetProfile or ctx.targetProfile
        ctx.targetPosPlace = pending.targetPosPlace or ctx.targetPosPlace
        ctx.targetPosBreak = pending.targetPosBreak or ctx.targetPosBreak
    end
    if pending.targetId ~= ctx.targetView.id then return "drop" end
    local silentPlacement = cfg.SilentHotbar
        and (pending.kind == "place" or pending.kind == "cover")
    if not silentPlacement then
        local held, retry = anEnsureHeld(pending, t)
        if not held then return "retry", retry end
    end

    if pending.kind == "cover" then
        return anExecuteCover(pending, t, ctx)
    end
    if pending.kind == "place" then
        local cell = pending.cell
        local okValid, valid = pcall(function()
            return BlockPlacement.isCellEmpty(cell)
                and BlockPlacement.isCellSupported(cell)
                and BlockPlacement.isCellInBuildArea(cell)
        end)
        if not okValid or not valid then return "drop" end
        local eye = ctx.eye
        local reach = anPlaceReach()
        local hit, ctxPlace, dir
        if anUsesRotation() and not pending.ghost then
            local okLook, look = pcall(Movement.getLookVector)
            if not okLook or typeof(look) ~= "Vector3" then return "drop" end
            local okRay, rayHit = pcall(BlockPlacement.raycastTarget, eye, look, reach)
            if not okRay or not rayHit then return "retry" end
            local okCell, placeCell = pcall(BlockPlacement.getPlacementCell, rayHit)
            if not okCell or placeCell ~= cell then return "retry" end
            local okCtx, pc = pcall(BlockPlacement.getPlacementContext, rayHit, look)
            if not okCtx or not pc then return "drop" end
            hit, ctxPlace, dir = rayHit, pc, look
        else
            hit = pending.placement and pending.placement.hit
            if not hit then return "drop" end
            dir = pending.aim - eye
            if dir.Magnitude < 1e-4 then return "drop" end
            dir = dir.Unit
            local okCtx, pc = pcall(BlockPlacement.getPlacementContext, hit, dir)
            if not okCtx or not pc then return "drop" end
            ctxPlace = pc
        end
        if not hit or not ctxPlace then return "drop" end
        local enemyDmg, selfDmg = anDamageAt(
            pending.center, ctx.targetView, ctx.targetPosPlace,
            ctx.selfPosPlace, ctx.targetProfile, ctx.selfProfile
        )
        local ok, reason = anQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
        if not ok then
            state.anReason = reason or "动作失效"
            return "drop"
        end
        local okFolder, worldFolder = pcall(BlockPlacement.getWorldFolder, hit.part)
        if not okFolder or not worldFolder then return "drop" end
        if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
            pcall(Viewmodel.swing_5)
        end
        local okPlace, err
        if cfg.SilentHotbar then
            okPlace, err = AC_KNOCK.packetWithSlot(pending.slot, function()
                state.blockSeq = state.blockSeq + 1
                Network.Fire(
                    "client_request_place_block",
                    state.blockSeq,
                    worldFolder,
                    cell,
                    ctxPlace.faceNormal,
                    ctxPlace.hitHeight
                )
            end)
        else
            state.blockSeq = state.blockSeq + 1
            okPlace, err = pcall(
                Network.Fire,
                "client_request_place_block",
                state.blockSeq,
                worldFolder,
                cell,
                ctxPlace.faceNormal,
                ctxPlace.hitHeight
            )
        end
        if not okPlace then
            logThrottled("an_place_fire", "锚光环：放锚请求失败 " .. tostring(err), 3)
            return "drop"
        end
        state.anPlaces = state.anPlaces + 1
        state.anPlaceCooldown[cell] = t + 0.35
        state.anPlaceExpectUntil = t + 0.45
        state.anNextPlaceAt = t + math.max(0.02, acNum(cfg.PlaceDelay, 0.1))
        state.anLastAction = "place"
        state.anLastActionAt = t
        if CFG.Debug then
            logEvent(string.format("锚光环：放锚 cell=%s 敌伤=%.1f 自伤=%.1f",
                tostring(cell), enemyDmg, selfDmg))
        end
        return "done"
    end

    local cell = pending.cell
    local model = BlockPlacement.getPlacedBlockAt(cell)
    if not model or BlockPlacement.getBlockItemId(model) ~= AN_BLOCK then return "drop" end
    local charge = anGetCharge(model)
    if pending.kind == "charge" then
        -- 已经被充能（可能是同帧别人充的）就交给下一轮扫描引爆。
        if charge ~= 0 or charge >= AN_MAX_CHARGE then return "drop" end
    elseif charge <= 0 then
        return "drop"
    end

    local eye = ctx.eye
    local hitPos
    if anUsesRotation() then
        local okLook, look = pcall(Movement.getLookVector)
        if not okLook or typeof(look) ~= "Vector3" then return "drop" end
        local okRay, hit = pcall(BlockPlacement.raycastTarget, eye, look, anBreakReach())
        if not okRay or not hit then return "retry" end
        local hitModel = BlockPlacement.getBlockInstance(hit.part)
        if BlockPlacement.getBlockCell(hitModel) ~= cell then return "retry" end
        hitPos = hit.position
    else
        hitPos = pending.hitPos
        if typeof(hitPos) ~= "Vector3" then return "drop" end
    end

    local enemyDmg, selfDmg = anDamageAt(
        pending.center, ctx.targetView, ctx.targetPosBreak,
        ctx.selfPosBreak, ctx.targetProfile, ctx.selfProfile
    )
    local ok, reason = anQualifies(enemyDmg, selfDmg, ctx.selfHealth, ctx.targetView)
    if not ok then
        state.anReason = reason or "动作失效"
        return "drop"
    end
    if CFG.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local okFire, err = pcall(
        Network.Fire, "client_request_respawn_anchor_use", cell, "main", hitPos
    )
    if not okFire then
        logThrottled("an_use_fire", "锚光环：锚使用请求失败 " .. tostring(err), 3)
        return "drop"
    end
    if pending.kind == "charge" then
        state.anCharges = state.anCharges + 1
        state.anNextChargeAt = t + math.max(0.02, acNum(cfg.ChargeDelay, 0.05))
    else
        state.anExplodes = state.anExplodes + 1
        state.anNextBreakAt = t + math.max(0.02, acNum(cfg.BreakDelay, 0.05))
    end
    state.anCellCooldown[cell] = t + 0.3
    state.anLastAction = pending.kind
    state.anLastActionAt = t
    if CFG.Debug then
        logEvent(string.format("锚光环：%s cell=%s 敌伤=%.1f 自伤=%.1f",
            tostring(pending.kind), tostring(cell), enemyDmg, selfDmg))
    end
    return "done"
end

local function anBuildContext(t, targetView, selfHealth)
    if not (okER and okMove and okPhysics) then return nil end
    local myPos = localFightPosition()
    if not myPos then return nil end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return nil end
    local cfg = CFG.AnchorAura
    local placeTicks = acNum(cfg.PlacePredictTicks, 2)
    local breakTicks = acNum(cfg.BreakPredictTicks, 1)
    if not cfg.Predict then placeTicks, breakTicks = 0, 0 end
    local targets, targetsById = ANTargets.build(
        targetView, myPos, placeTicks, breakTicks
    )
    local selfVel = anSelfVelocity()
    return {
        t = t,
        targetView = targetView,
        targetHealth = tonumber(targetView.health) or 0,
        eye = eye,
        selfPos = myPos,
        selfHealth = selfHealth,
        targetPosPlace = anPredictView(targetView, placeTicks),
        targetPosBreak = anPredictView(targetView, breakTicks),
        selfPosPlace = anPredictSelf(myPos, placeTicks, selfVel),
        selfPosBreak = anPredictSelf(myPos, breakTicks, selfVel),
        targetProfile = acGearProfile(readGear(targetView)),
        selfProfile = acGearProfile(readGear({ player = LP })),
        targets = targets,
        targetsById = targetsById,
    }
end

local function anTick(t, dt)
    if not anAlive() then return end
    local cfg = CFG.AnchorAura
    if not (okER and okMove and okNet and okInv and okBlockPlacement and okPhysics and okRespawn) then
        logThrottled("an_missing", "锚光环：必要模块未加载", 5)
        return
    end
    if not localCanAttack() then
        state.anPending = nil
        return
    end

    local selfHealth = acLocalHealth()
    if cfg.AntiSuicide and selfHealth and selfHealth <= acNum(cfg.MinHealth, 0) then
        state.anPending = nil
        logThrottled("an_low_hp", string.format("锚光环：血量 %.1f 已低于保护线，暂停动作", selfHealth), 3)
        return
    end

    t = t or now()
    local cand = findTarget(t, anTargetRange())
    if not cand then
        state.target = nil
        state.anTargetId = nil
        state.anPending = nil
        logThrottled("an_no_target", "锚光环：范围内没有可见的可用目标", 3)
        return
    end
    local targetView = cand.view
    state.target = targetView
    state.anTargetId = targetView.id
    state.selfHealth = selfHealth
    Hud.touch(targetView, t)

    if not selfHealth and cfg.AntiSuicide then
        state.anPending = nil
        logThrottled("an_no_health", "锚光环：读不到本地血量，暂停", 5)
        return
    end

    anNowCleanup(t)
    local ctx = anBuildContext(t, targetView, selfHealth)
    if not ctx then return end

    if state.anPending then
        local pending = state.anPending
        if pending.targetId ~= targetView.id
            and not (ctx.targetsById and ctx.targetsById[pending.targetId]) then
            state.anPending = nil
        elseif t < pending.readyAt then
            return
        elseif t > pending.expiresAt then
            state.anPending = nil
            return
        else
            local status, retryDelay = anExecutePending(pending, t, ctx)
            if status == "retry" then
                pending.retries = (pending.retries or 0) + 1
                if pending.retries > 8 then
                    state.anPending = nil
                else
                    pending.readyAt = t + (retryDelay
                        or (anUsesRotation() and not pending.ghost and acRotationDelay() or 0.02))
                    if anUsesRotation() and not pending.ghost then acLookAt(pending.aim) end
                end
            else
                state.anPending = nil
            end
            return
        end
    end

    if t < state.anNextScanAt then return end
    state.anNextScanAt = t + math.max(0.02, acNum(cfg.ScanInterval, 0.05))
    local scanStart = now()
    state.anReason = ""
    local action = anFindAction(t, ctx)
    state.anScanCount = state.anScanCount + 1
    state.anLastScanMs = (now() - scanStart) * 1000
    if action and anStartPending(t, action) then
        state.anLastAction = action.kind
        if CFG.Debug then
            logEvent(string.format("锚光环：选定 %s 敌伤=%.1f 自伤=%.1f",
                tostring(action.kind), action.enemyDmg or 0, action.selfDmg or 0))
        end
        local pending = state.anPending
        if pending and (not anUsesRotation() or pending.ghost)
            and t >= pending.readyAt and t <= pending.expiresAt then
            local status, retryDelay = anExecutePending(pending, t, ctx)
            if status == "retry" then
                pending.retries = (pending.retries or 0) + 1
                if pending.retries > 8 then
                    state.anPending = nil
                else
                    pending.readyAt = t + (retryDelay or 0.02)
                end
            elseif status == "done" or status == "drop" then
                state.anPending = nil
            end
        end
    end
end

local function anRestoreSlot()
    if state.anSaved and state.anPrevSlot then
        if okInv and Inventory.selectSlot_5 then
            pcall(Inventory.selectSlot_5, state.anPrevSlot)
        end
        if okNet and Network.Fire then
            pcall(Network.Fire, "client_request_select_slot", state.anPrevSlot)
            state.acSelectPackets = state.acSelectPackets + 1
        end
    end
    state.anSaved = false
    state.anPrevSlot = nil
end

local function anReset()
    state.anPending = nil
    state.anCellCooldown = {}
    state.anPlaceCooldown = {}
    state.anCoveredCells = {}
    state.anCoverFailAt = 0
    state.anPlaceExpectUntil = 0
    state.anNextScanAt = 0
    state.anNextPlaceAt = 0
    state.anNextChargeAt = 0
    state.anNextBreakAt = 0
    state.anReason = ""
end

AN.tick = anTick
AN.restoreSlot = anRestoreSlot
AN.reset = anReset

if getgenv().__BPKA then
    getgenv().__BPKA.anchorDebug = {
        scanAnchors = anScanAnchors,
        scanPlace = anScanPlace,
        findPlacement = anFindPlacement,
        findAnchorHit = anFindAnchorHit,
        findDetonateSlot = anFindDetonateSlot,
        findAction = anFindAction,
        findCover = anFindCover,
        findCoverSlot = anFindCoverSlot,
        getCharge = anGetCharge,
        damageAt = anDamageAt,
        qualifies = anQualifies,
        buildContext = anBuildContext,
        tick = anTick,
        reset = anReset,
    }
end
end

-- ─────────────────────────────────────────────────────
-- 4.6 辅助：无击飞/击退、自动金苹果、自动副手图腾
--     NoKnockback：直接挂起 Network 的 server_velocity_5 / server_push 处理器，
--       相当于 LiquidBounce Velocity 的“不接收击退”；boost（烟花/火箭）不动。
--     AutoGapple：总生命(含吸收)低于阈值时选金苹果并保持使用到 consumeTicks，
--       完成后切回原槽位；参考 LiquidBounce AutoGapple 的低血触发逻辑。
--     AutoTotem：副手不是图腾、背包里有图腾时调用游戏的 bringTotemToOffhand。
-- ─────────────────────────────────────────────────────
local function autoCanUse()
    if not (okER and okMove and okNet and okInv) then return false end
    if LP:GetAttribute("isInMainMenu") == true then return false end
    if LP:GetAttribute("isFrozen") == true then return false end
    if Inventory.isOpen then
        local okOpen, open = pcall(Inventory.isOpen)
        if okOpen and open then return false end
    end
    if Movement.isUsingItem then
        local okUse, using = pcall(Movement.isUsingItem)
        if okUse and using then return false end
    end
    if EntityRenderer.isLocalSpectating and EntityRenderer.isLocalSpectating() then return false end
    if EntityRenderer.isLocalVanished and EntityRenderer.isLocalVanished() then return false end
    if not EntityRenderer.getLocalEntityId or EntityRenderer.getLocalEntityId() == nil then return false end
    return true
end

local function autoSlotStack(slot)
    local inv = getInventoryTable()
    local st = inv and inv[slot]
    if type(st) == "table" then return st end
    return nil
end

local function autoSlotCount(slot)
    local st = autoSlotStack(slot)
    return st and (tonumber(st.count) or 0) or 0
end

local function autoFindAppleSlot()
    local slot = findHotbarSlot(function(id) return baseItemId(id) == "golden_apple" end)
    if slot then return slot end
    slot = findHotbarSlot(function(id) return baseItemId(id) == "enchanted_golden_apple" end)
    return slot
end

-- 结束/取消嚼苹果。consumed=true 表示服务端已扣掉一个苹果，不再发 release。
local function autoGappleFinish(t, consumed, why)
    local g = state.autoEat
    if not g.active then return end
    local selected = acSelectedSlot()
    if not consumed and g.phase == "eating" and g.sentStart and okNet and Network.Fire then
        local heldTicks = math.floor(math.max(0, t - (g.startedAt or t)) * TICK_RATE)
        pcall(Network.Fire, "client_request_item_use_release", nil, nil, heldTicks)
    end
    if CFG.AutoGapple.RestoreSlot and g.prevSlot and selected == g.slot then
        acSelectSlot(g.prevSlot, true)
    end
    if consumed then
        g.consumptions = g.consumptions + 1
    elseif why then
        g.lastErr = why
    end
    g.active = false
    g.phase = "idle"
    g.sentStart = false
    g.slot = nil
    g.prevSlot = nil
    g.expected = nil
    g.startCount = 0
    g.duration = 0
    g.timeoutAt = 0
    g.startedAt = 0
    g.nextAt = t + (consumed
        and math.max(0, acNum(CFG.AutoGapple.Cooldown, 2))
        or 1.0)
end

local function autoGappleAbort(t, why)
    autoGappleFinish(t, false, why)
end

local function autoGappleStart(t)
    local cfg = CFG.AutoGapple
    local g = state.autoEat
    local swordApple = CFG.SwordAura and CFG.SwordAura.Enabled and CFG.SwordAura.AutoGapple
    if g.active or not (cfg.Enabled or swordApple) then return false end
    if t < (g.nextAt or 0) then return false end
    -- SwordAura 的暴击跳打可能在空中；先落地再吃，避免边跳边嚼。
    if swordApple and okMove and Movement.isOnGround and not Movement.isOnGround() then
        return false
    end
    -- SwordAura 正在切盾/丢药水/攻击序列时不要抢主手；等回到 idle 再吃。
    if CFG.SwordAura.Enabled and state.sword
        and (state.sword.potionTask or state.sword.setupActive
            or (state.sword.phase or "idle") ~= "idle") then
        return false
    end
    if swordApple and SwordAura and SwordAura.webbedCell and SwordAura.webbedCell() then
        return false
    end
    if not autoCanUse() then return false end
    local health = acLocalHealth()
    if not health or health <= 0 then return false end
    if health >= acNum(cfg.HealthThreshold, 15) then return false end
    -- 暴力剑期间：目标就在安全距离内时不吃苹果，避免金苹果反复打断攻击/举盾。
    if swordApple then
        local safe = acNum(CFG.SwordAura.EatSafeRange, 6.0)
        local force = acNum(CFG.SwordAura.EatForceHealth, 6.0)
        if safe > 0 and (force <= 0 or health > force) and findTarget(t, safe) then
            return false
        end
    end
    local slot = autoFindAppleSlot()
    if not slot then return false end
    local stack = autoSlotStack(slot)
    if not stack or (tonumber(stack.count) or 0) <= 0 then return false end
    local prev = acSelectedSlot()
    if not acSelectSlot(slot, true) then
        g.lastErr = "切换金苹果失败"
        g.nextAt = t + 0.5
        return false
    end
    local def = itemDef(stack.itemId)
    local consumeTicks = def and tonumber(def.consumeTicks) or 32
    local duration = math.max(0.2, consumeTicks / math.max(1, TICK_RATE))
    g.active = true
    g.phase = "starting"
    g.slot = slot
    g.prevSlot = prev
    g.expected = baseItemId(stack.itemId)
    g.startCount = tonumber(stack.count) or 0
    g.startedAt = t
    g.duration = duration
    g.startAt = t + (1 / math.max(1, TICK_RATE))
    g.timeoutAt = 0
    g.sentStart = false
    g.attempts = g.attempts + 1
    g.lastErr = nil
    state.acPending = nil
    logEvent(string.format("自动金苹果：血量 %.1f，开始吃 %s", health, tostring(g.expected)))
    return true
end

-- 返回 true 表示正在控制主手（调用方应暂停 KillAura / CrystalAura）。
local function autoGappleUpdate(t)
    local cfg = CFG.AutoGapple
    local g = state.autoEat
    local swordApple = CFG.SwordAura and CFG.SwordAura.Enabled and CFG.SwordAura.AutoGapple
    if g.active then
        if not (cfg.Enabled or swordApple) then
            autoGappleAbort(t, "已关闭")
            return false
        end
        local selected = acSelectedSlot()
        if selected ~= g.slot then
            -- 用户主动切换了槽位；不要抢回，也不再替它发 release。
            autoGappleFinish(t, false, "槽位被手动切换")
            return false
        end
        if not autoCanUse() then
            autoGappleAbort(t, "当前界面/状态不能进食")
            return false
        end
        if swordApple and SwordAura and SwordAura.webbedCell and SwordAura.webbedCell() then
            autoGappleAbort(t, "被蜘蛛网困住")
            return false
        end
        -- 吃到一半目标贴近了：立刻收手回去打架，别被金苹果按在原地。
        if swordApple then
            local safe = acNum(CFG.SwordAura.EatSafeRange, 6.0)
            local force = acNum(CFG.SwordAura.EatForceHealth, 6.0)
            local health = acLocalHealth()
            local forceActive = force > 0 and health ~= nil and health <= force
            if safe > 0 and not forceActive and findTarget(t, safe) then
                autoGappleAbort(t, "目标进入安全进食距离")
                return false
            end
        end
        if g.phase == "starting" then
            if t < (g.startAt or t) then return true end
            local okUse, err = pcall(Network.Fire, "client_request_item_use_start", "main")
            if not okUse then
                autoGappleFinish(t, false, "use_start 失败: " .. tostring(err))
                return false
            end
            g.phase = "eating"
            g.sentStart = true
            g.startedAt = t
            g.timeoutAt = t + g.duration + 0.8
            return true
        end
        if g.phase == "eating" then
            if autoSlotCount(g.slot) < g.startCount then
                autoGappleFinish(t, true, nil)
                return false
            end
            local health = acLocalHealth()
            if not health or health <= 0 then
                autoGappleAbort(t, "本地生命为 0")
                return false
            end
            if t >= (g.timeoutAt or 0) then
                autoGappleFinish(t, false, "服务端未完成进食")
                logThrottled("auto_gapple_timeout", "自动金苹果：等待服务端消耗超时", 5)
                return false
            end
            return true
        end
        autoGappleAbort(t, "未知状态")
        return false
    end
    if not (cfg.Enabled or swordApple) then return false end
    if t < (g.nextAt or 0) then return false end
    autoGappleStart(t)
    return g.active
end

local function autoTotemUpdate(t)
    local cfg = CFG.AutoTotem
    if not cfg.Enabled then return end
    -- SwordAura 的副手管理器负责盾牌/图腾切换；旧的 AutoTotem 整个期间让位，
    -- 否则两边会互相把对方的副手物品换走。
    if CFG.SwordAura and CFG.SwordAura.Enabled and CFG.SwordAura.AutoShield then
        return
    end
    if t < (state.autoTotem.nextAt or 0) then return end
    if not autoCanUse() then return end
    local off = nil
    if Inventory.getOffhandStack_5 then
        local ok, stack = pcall(Inventory.getOffhandStack_5)
        if ok then off = stack end
    end
    if off and baseItemId(off.itemId) == "totem_of_undying" then return end
    if cfg.OnlyWhenLow then
        local health = acLocalHealth()
        if not health or health > acNum(cfg.HealthThreshold, 8) then return end
    end
    if not (Inventory.getOffhandTotemSlot and Inventory.bringTotemToOffhand) then return end
    local okSlot, slot = pcall(Inventory.getOffhandTotemSlot)
    if not okSlot or not slot then return end
    local okMove, sent = pcall(Inventory.bringTotemToOffhand)
    state.autoTotem.nextAt = t + math.max(0.05, acNum(cfg.Interval, 0.2))
    state.autoTotem.attempts = state.autoTotem.attempts + 1
    if okMove and sent then
        state.autoTotem.successes = state.autoTotem.successes + 1
        logEvent("自动图腾：已请求把图腾移到副手 slot=" .. tostring(slot))
    elseif not okMove then
        state.autoTotem.lastErr = tostring(sent)
    end
end

-- server_velocity_5 / server_push 的游戏处理器引用保存在 Network 内部的 signals 表。
local function noKnockbackGetSignals()
    local nk = state.noKnockback
    if nk.signals then return nk.signals end
    if not (okNet and Network.Connect) then return nil end
    local ok, a, b = pcall(debug.getupvalue, Network.Connect, 1)
    if not ok then return nil end
    local connectFn = (type(a) == "string" and b ~= nil) and b or a
    if type(connectFn) ~= "function" then return nil end
    for i = 1, 10 do
        local ok2, x, y = pcall(debug.getupvalue, connectFn, i)
        if not ok2 then break end
        local v = (type(x) == "string" and y ~= nil) and y or x
        if type(v) == "table" and (v.server_velocity_5 or v.server_push) then
            nk.signals = v
            return v
        end
        if x == nil and y == nil then break end
    end
    return nil
end

local function noKnockbackSet(name, suppress)
    local nk = state.noKnockback
    local signals = noKnockbackGetSignals()
    if not signals then
        nk.error = "读不到 Network 信号表"
        return
    end
    local sig = signals[name]
    if not sig or type(sig.connections) ~= "table" then return end
    if suppress then
        if not nk.saved[name] then
            local saved = {}
            for i, fn in ipairs(sig.connections) do saved[i] = fn end
            nk.saved[name] = saved
            table.clear(sig.connections)
            logEvent("无击飞/击退：已挂起 " .. name .. "（" .. #saved .. " 个处理器）")
        elseif #sig.connections > 0 then
            -- 模块重载可能重新连上处理器；保持挂起，关闭时只恢复保存的那份。
            table.clear(sig.connections)
        end
    else
        local saved = nk.saved[name]
        if saved then
            table.clear(sig.connections)
            for _, fn in ipairs(saved) do
                sig.connections[#sig.connections + 1] = fn
            end
            nk.saved[name] = nil
            logEvent("无击飞/击退：已恢复 " .. name)
        end
    end
end

local function noKnockbackUpdate()
    local cfg = CFG.NoKnockback
    local wantVelocity = cfg.Enabled == true and cfg.Velocity == true
    local wantPush = cfg.Enabled == true and cfg.Push == true
    local nk = state.noKnockback
    -- 重锤的 Wind Orb 自弹（以及 Wind Burst 命中后的自弹）走 server_velocity_5 / server_push；
    -- 在对应窗口内暂时恢复游戏原处理器，窗口结束后再重新挂起。
    local allowSelf = state.mace and state.mace.allowVelocityUntil and now() < state.mace.allowVelocityUntil
    if allowSelf then
        wantVelocity = false
        wantPush = false
    end
    if not wantVelocity and not wantPush and next(nk.saved) == nil then return end
    local signals = noKnockbackGetSignals()
    if not signals then
        if nk.error ~= "无法读取 Network 信号表" then
            nk.error = "无法读取 Network 信号表"
            logThrottled("nokb_missing", "无击飞/击退：无法读取 Network 信号表", 5)
        end
        return
    end
    noKnockbackSet("server_velocity_5", wantVelocity)
    noKnockbackSet("server_push", wantPush)
end

local function noKnockbackRestore()
    for name in pairs(state.noKnockback.saved) do
        noKnockbackSet(name, false)
    end
end

-- ─────────────────────────────────────────────────────
-- 4.6 重锤（MaceAura / AutoMace）
--   游戏里 Mace 的攻击伤害 = 基础 5 × 蓄力 + 下落加成（Density/Breach 另算）；
--   攻击请求里没有下落字段，服务端用 client_request_move 里的位置维护下落距离。
--   所以这里用真实下落：MaceAura 被动等下落；AutoMace 用 Wind Orb 制造下落。
--   参考 LiquidBounce MaceKill 只在主手/准备切到 Mace 时伪造高度，区别是
--   LB 走 Minecraft 移动包，本作没有可改的 fall 声明，只能真跳真风弹。
-- ─────────────────────────────────────────────────────
local Mace = {}

function Mace.lookAngles()
    if not (okMove and Movement.getLookVector) then return nil end
    local ok, look = pcall(Movement.getLookVector)
    if not ok or typeof(look) ~= "Vector3" then return nil end
    return {
        yaw = math.atan2(-look.X, -look.Z),
        pitch = math.asin(math.clamp(look.Y, -1, 1)),
    }
end

function Mace.lookIsDown()
    local a = Mace.lookAngles()
    return a ~= nil and a.pitch <= -1.45
end

function Mace.setLookAngles(a)
    if lookSetter and a then
        pcall(lookSetter, a.yaw, a.pitch)
        return true
    end
    return false
end

function Mace.motion()
    if not (okMove and Movement.getFallDistance and Movement.isOnGround and Movement.getVelocity) then
        return nil
    end
    local okF, f = pcall(Movement.getFallDistance)
    local okG, ground = pcall(Movement.isOnGround)
    local okV, vel = pcall(Movement.getVelocity)
    if not (okF and okG and okV) then return nil end
    if type(f) ~= "number" or typeof(vel) ~= "Vector3" then return nil end
    return f, ground == true, vel
end

function Mace.charge()
    if okAttack and AttackStrength.getAttackStrengthScale then
        local ok, v = pcall(AttackStrength.getAttackStrengthScale, 0)
        if ok and type(v) == "number" then return v end
    end
    return 1
end

function Mace.enchantLevels(raw)
    local def = itemDef(raw)
    if not def or def.kind ~= "mace" then return nil end
    local levels = { density = 0, breach = 0, windBurst = 0 }
    local suffix = string.match(raw or "", "@(.+)$")
    if suffix then
        for token in string.gmatch(suffix, "[^,]+") do
            local name, num = string.match(token, "^(%a+)(%d+)$")
            if name and num and levels[name] ~= nil then
                levels[name] = tonumber(num) or 0
            end
        end
    end
    -- 兼容客户端以后把附魔表放在 ItemLookup 里；后缀解析优先。
    local rawDef = okItems and type(Items) == "table" and Items[raw] or nil
    local source = (rawDef and rawDef.enchantmentLookup) or def.enchantmentLookup
    if type(source) == "table" then
        for name in pairs(levels) do
            if levels[name] == 0 and type(source[name]) == "number" then
                levels[name] = source[name]
            end
        end
    end
    return levels
end

-- 自动选锤：护甲高优先 Breach，否则优先 Density / Wind Burst。
-- 用户可强制 破甲 / 密度 / 风爆。返回热键栏槽位。
function Mace.bestSlot(view, mode, preferWindBurst)
    local inv = getInventoryTable()
    if not inv then return nil end
    local armor = 0
    if view then
        local ok, gear = pcall(readGear, view)
        if ok and gear then armor = tonumber(gear.total) or 0 end
    end
    local bestSlot, bestScore = nil, -1
    for slot = 1, 9 do
        local it = inv[slot]
        if type(it) == "table" and (tonumber(it.count) or 0) > 0 then
            local lv = Mace.enchantLevels(it.itemId)
            if lv then
                local score
                if preferWindBurst and mode == "自动" and lv.windBurst > 0 then
                    -- v2.0 风爆连击：命中后的风爆自弹比多几点破甲更适合空中连锤。
                    score = 300000 + lv.windBurst * 10000 + lv.density * 100 + lv.breach
                elseif mode == "破甲" then
                    score = lv.breach * 100000 + lv.density * 1000 + lv.windBurst * 10
                elseif mode == "密度" then
                    score = lv.density * 100000 + lv.windBurst * 1000 + lv.breach * 10
                elseif mode == "风爆" then
                    score = lv.windBurst * 100000 + lv.density * 1000 + lv.breach * 10
                else
                    if armor >= 8 and lv.breach > 0 then
                        score = 200000 + lv.breach * 1000 + lv.density * 10 + lv.windBurst
                    else
                        score = 100000 + lv.density * 1000 + lv.windBurst * 10 + lv.breach
                    end
                end
                if score > bestScore then
                    bestScore = score
                    bestSlot = slot
                end
            end
        end
    end
    return bestSlot
end

function Mace.findWindSlot()
    return findHotbarSlot(function(id)
        local def = itemDef(id)
        return def and def.kind == "windCharge"
    end)
end

function Mace.findRocketSlot()
    return findHotbarSlot(function(id)
        local def = itemDef(id)
        return def and def.kind == "rocket"
    end)
end

function Mace.findGliderSlot()
    return findHotbarSlot(function(id)
        local def = itemDef(id)
        return def and def.kind == "glider"
    end)
end

function Mace.findChestArmorSlot()
    return findHotbarSlot(function(id)
        local def = itemDef(id)
        if not def or def.kind ~= "armor" then return false end
        local armor = def.armor
        return type(armor) == "table" and armor.slot == "chest"
    end)
end

function Mace.hasGlider()
    if LP:GetAttribute("hasGlider") == true then return true end
    local okArmor, OwnArmor = reqClient("OwnArmor")
    if okArmor and type(OwnArmor.hasGlider) == "function" then
        local ok, value = pcall(OwnArmor.hasGlider)
        if ok and value == true then return true end
    end
    local def = itemDef(LP:GetAttribute("armorChest"))
    return def ~= nil and def.kind == "glider"
end

function Mace.isGliding()
    if not (okMove and Movement.isGliding) then return false end
    local ok, value = pcall(Movement.isGliding)
    return ok and value == true
end

function Mace.pressJump()
    local okKeybind, Keybind = reqClient("KeybindController")
    if not (okKeybind and type(Keybind.pressAction_5) == "function") then return false end
    return pcall(Keybind.pressAction_5, "jump")
end

function Mace.targetCenter(view)
    local lo, hi = entityBox(view)
    if lo and hi then return (lo + hi) * 0.5 end
    return view.position + Vector3.new(0, 1, 0)
end

-- 目标速度估计（实体位置按帧插值，这里做一阶指数平滑）。
-- 用于追天上飞的玩家：同速跟飞 + 提前量，不然永远差一截。
function Mace.targetVel(t, view)
    local m = state.mace
    local pos = view and view.position
    if typeof(pos) ~= "Vector3" then return Vector3.zero end
    if m.autoVelId ~= view.id or m.autoVelPos == nil then
        m.autoVelId = view.id
        m.autoVelPos = pos
        m.autoVelAt = t
        m.autoVel = Vector3.zero
        return m.autoVel
    end
    local dt = t - (m.autoVelAt or t)
    if dt >= 0.015 then
        local inst = (pos - m.autoVelPos) / dt
        -- 传送/重生会给出不合理的大速度，丢弃这一帧。
        if inst.Magnitude > 120 then
            inst = Vector3.zero
        end
        local alpha = 1 - math.exp(-dt / 0.10)
        m.autoVel = (m.autoVel or Vector3.zero) + (inst - (m.autoVel or Vector3.zero)) * alpha
        m.autoVelPos = pos
        m.autoVelAt = t
    end
    return m.autoVel or Vector3.zero
end

-- 目标相对本地玩家的水平距离 / 垂直高度差 / 中心点。
function Mace.flightGap(view)
    local myPos = localFightPosition()
    if not myPos then return nil end
    local center = Mace.targetCenter(view)
    local dx = center.X - myPos.X
    local dz = center.Z - myPos.Z
    local horizontal = math.sqrt(dx * dx + dz * dz)
    return horizontal, myPos.Y - center.Y, center, myPos
end

-- 按实际距离找最近目标，不受准星/Reach 限制；优先继续当前目标。
function Mace.findNearestFlightTarget(t, range, preferId)
    if not (okER and okMove) then return nil end
    local myPos = localFightPosition()
    if not myPos then return nil end
    local limit = math.max(1, tonumber(range) or 48)
    local views = EntityRenderer.getEntityViewList_5()
    local best, bestDist = nil, math.huge
    local preferred, preferredDist = nil, math.huge
    for _, view in ipairs(views) do
        if targetAllowed(view, myPos) then
            local pos = view.position
            if typeof(pos) == "Vector3" then
                local d = (pos - myPos).Magnitude
                if d <= limit then
                    if preferId ~= nil and view.id == preferId then
                        preferred, preferredDist = view, d
                    end
                    if d < bestDist then
                        best, bestDist = view, d
                    end
                end
            end
        end
    end
    if preferred then return { view = preferred, dist = preferredDist } end
    if best then return { view = best, dist = bestDist } end
    return nil
end

function Mace.aimAtPosition(pos, pitchOverride)
    local m = state.mace
    if not (lookSetter and okMove and typeof(pos) == "Vector3") then
        m.aimFail = "pre:" .. tostring(lookSetter ~= nil) .. ":" .. tostring(okMove) .. ":" .. type(pos)
        return false
    end
    local ok, eye = pcall(Movement.getEyePosition_5)
    if not ok or typeof(eye) ~= "Vector3" then
        m.aimFail = "eye:" .. tostring(ok) .. ":" .. typeof(eye)
        return false
    end
    local want = pos - eye
    if want.Magnitude < 1e-4 then
        m.aimFail = "zero"
        return false
    end
    local horizontal = Vector3.new(want.X, 0, want.Z).Magnitude
    local look = Mace.lookAngles()
    local yaw = look and look.yaw or 0
    if horizontal > 1e-4 then
        yaw = math.atan2(-want.X, -want.Z)
    end
    local pitch = math.atan2(want.Y, math.max(horizontal, 1e-4))
    if pitchOverride ~= nil then
        pitch = tonumber(pitchOverride) or pitch
    end
    m.aimFail = "ok"
    return Mace.setLookAngles({
        yaw = yaw,
        pitch = math.clamp(pitch, -math.pi / 2 + 0.02, math.pi / 2 - 0.02),
    })
end

-- 静默切槽：服务端临时选火箭，本地保持握锤；同一帧选火箭→使用→切回。
-- 2026-12-18 对照测试（只滑翔抬头最高 9.16 格；静默烟花到 12.02 格）确认有效。
function Mace.tryRocket(t)
    local cfg = CFG.AutoMace
    local m = state.mace
    if (m.autoRocketsUsed or 0) >= math.max(1, tonumber(cfg.MaxRockets) or 32) then
        return false, "limit"
    end
    if Mace.rocketBoostActive(t) then
        return false, "boost"
    end
    local slot = Mace.findRocketSlot()
    if not slot then return false, "no_rocket" end
    local okLook, look = pcall(Movement.getLookVector)
    if not okLook or typeof(look) ~= "Vector3" or look.Magnitude < 1e-4 then
        return false, "no_look"
    end
    if not localCanAttack() then return false, "blocked" end
    m.lastRocketLookY = look.Unit.Y
    m.lastRocketGliding = Mace.isGliding()
    m.lastRocketSel = acSelectedSlot()
    m.autoRocketAt = t
    local ok, err
    local function fire()
        Network.Fire("client_request_item_use", "main", look.Unit)
    end
    if AC_KNOCK and type(AC_KNOCK.packetWithSlot) == "function" then
        ok, err = AC_KNOCK.packetWithSlot(slot, fire)
    else
        ok, err = false, "no_silent_path"
    end
    if not ok then return false, tostring(err or "send_failed") end
    m.autoRocketSlot = slot
    m.autoRocketsUsed = (m.autoRocketsUsed or 0) + 1
    m.rocketUses = (m.rocketUses or 0) + 1
    m.autoRocketAt = t
    return true
end

function Mace.allowSelfVelocity(t, seconds)
    state.mace.allowVelocityUntil = math.max(state.mace.allowVelocityUntil or 0, t + (seconds or 0.5))
    if noKnockbackUpdate then
        pcall(noKnockbackUpdate)
    end
end

-- zio 的 boostWithRocket 会先检查玩家身上是否已经有烟花加速；这里用
-- server_rocket_boost 事件记录每发烟花的剩余 tick，避免叠火箭浪费。
function Mace.rocketBoostActive(t)
    local m = state.mace
    local expires = m.rocketBoostExpires
    if type(expires) ~= "table" then
        m.rocketBoostExpires = {}
        return false
    end
    local active = false
    for id, at in pairs(expires) do
        if tonumber(at) and t < at then
            active = true
        else
            expires[id] = nil
        end
    end
    return active
end

-- 真正的 smash 出手。返回 true, candidate。
-- ignoreInterval=true：MaceAura/AutoMace 自己用游戏 AttackStrength 蓄力门控，
-- 避免被 KillAura 的上一发武器冷却重复卡住。
function Mace.tryAttack(t, minFall, minCharge, preferId)
    local m = state.mace
    m.lastAttackFail = nil
    if not localCanAttack() then
        m.lastAttackFail = "blocked"
        return false
    end
    local f, ground, vel = Mace.motion()
    if not f then
        m.lastAttackFail = "no_motion"
        return false
    end
    if ground then
        m.lastAttackFail = "ground"
        return false
    end
    if f < (tonumber(minFall) or 1.5) then
        m.lastAttackFail = "fall " .. tostring(f)
        return false
    end
    if vel.Y > 0.05 then
        m.lastAttackFail = "rising " .. tostring(vel.Y)
        return false
    end
    if acHeldBase() ~= "mace" then
        m.lastAttackFail = "held " .. tostring(acHeldBase())
        return false
    end
    local charge = Mace.charge()
    if charge < (tonumber(minCharge) or 0.5) then
        m.lastAttackFail = "charge " .. tostring(charge)
        return false
    end
    local cand
    if preferId ~= nil then
        -- AutoMace 追谁就打谁：不要因为另一个目标离得更近就换人。
        local myPos = localFightPosition()
        local okEye, eye = pcall(Movement.getEyePosition_5)
        local okLook, look = pcall(Movement.getLookVector)
        if myPos and okEye and typeof(eye) == "Vector3" then
            if not okLook or typeof(look) ~= "Vector3" then look = nil end
            local info = selectedItemInfo()
            local limit = reachLimit(info)
            local best, bestEntry = nil, math.huge
            for _, view in ipairs(EntityRenderer.getEntityViewList_5()) do
                if view.id == preferId and targetAllowed(view, myPos) then
                    local c = computeCandidate(view, eye, look, limit)
                    if c and c.entry < bestEntry then
                        best, bestEntry = c, c.entry
                    end
                end
            end
            cand = best
        end
    else
        cand = findTarget(t)
    end
    if not cand then
        m.lastAttackFail = "no_candidate"
        return false
    end
    if not fireTarget(cand, t, true) then return false end
    state.mace.attacks = state.mace.attacks + 1
    -- Wind Burst 触发时服务端会给玩家自身速度；NoKnockback 不能用在这一发上。
    Mace.allowSelfVelocity(t, 0.55)
    state.target = cand.view
    pcall(Hud.touch, cand.view, t)
    return true, cand
end

-- ─────────────────────────────────────────────────────
-- v3.0 zio 式 AutoMace：飞行 / 下砸规划
-- 移植自 open-zio 的 AutoMaceModule + AutoMaceStrikePlanner：
--   飞行：俯仰角 Angle 朝上；水平距离 < 12 时 yaw 反向 180°。
--   下砸：高于目标 Height 或头顶有方块后进入 striking；
--        枚举目标周围的候选路点，用游戏自己的 MovementPhysics.simulateTick
--        预测轨迹，按 fallDistance - 0.15*hitTicks 选最优命中路线。
-- ─────────────────────────────────────────────────────
MaceZio = {}

function MaceZio.attackRange()
    return math.max(1.0, tonumber(CFG.Reach) or BASE_REACH)
end

function MaceZio.resetPlan(m)
    if m then m.autoPlan = nil end
end

function MaceZio.overhead(t)
    local m = state.mace
    if m.autoOverheadAt and t - m.autoOverheadAt < 0.12 then
        return m.autoOverhead == true
    end
    m.autoOverheadAt = t
    m.autoOverhead = false
    if not (okMove and okPhysics and okBlockPlacement) then return false end
    -- 用向上射线判断正上方是否有屋顶；不扫 3x3 横截面，避免把身边的墙/台阶算成头顶遮挡。
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local offsets = {
        Vector3.new(0, 0, 0), Vector3.new(0.3, 0, 0), Vector3.new(-0.3, 0, 0),
        Vector3.new(0, 0, 0.3), Vector3.new(0, 0, -0.3),
    }
    for _, off in ipairs(offsets) do
        local okRay, hit = pcall(Physics.raycastBlocks, eye + off, Vector3.new(0, 1, 0), 3.0)
        if okRay and hit then
            m.autoOverhead = true
            return true
        end
    end
    return false
end

function MaceZio.aimPoint(myPos, point)
    if not myPos or not point then return false end
    local eye = myPos + Vector3.new(0, 0.4, 0)
    local d = point - eye
    local h = math.sqrt(d.X * d.X + d.Z * d.Z)
    if h < 1e-4 and math.abs(d.Y) < 1e-4 then return false end
    return Mace.setLookAngles({
        yaw = math.atan2(-d.X, -d.Z),
        pitch = math.atan2(d.Y, math.max(h, 1e-4)),
    })
end

function MaceZio.flightAim(target, myPos)
    local view = target.view
    local center = Mace.targetCenter(view)
    local dx = center.X - myPos.X
    local dz = center.Z - myPos.Z
    local h = math.sqrt(dx * dx + dz * dz)
    local yaw = math.atan2(-dx, -dz)
    if h < 12.0 then yaw = yaw + math.pi end
    local pitch = math.rad(tonumber(CFG.AutoMace.Angle) or 75)
    return Mace.setLookAngles({ yaw = yaw, pitch = pitch })
end

function MaceZio.aimTarget(target, myPos)
    local view = target.view
    local lo, hi = entityBox(view)
    if not lo then return MaceZio.aimPoint(myPos, Mace.targetCenter(view)) end
    local top = Vector3.new(view.position.X, hi.Y, view.position.Z)
    return MaceZio.aimPoint(myPos, top)
end

function MaceZio.candidates(feet, myPos)
    local list = {
        { X = 0, Y = 5.0, Z = 0 },
        { X = 0, Y = 9.0, Z = 0 },
    }
    local bearing = math.atan2(myPos.Z - feet.Z, myPos.X - feet.X)
    for i = 0, 7 do
        local off = math.floor((i + 1) / 2) * ((i % 2 == 1) and 1 or -1)
        local ang = bearing + off * math.pi * 2 / 8
        local cx, sz = math.cos(ang), math.sin(ang)
        for _, r in ipairs({ 2.5, 4.5, 7.0 }) do
            for _, h in ipairs({ 0.5, 2.0, 4.0 }) do
                list[#list + 1] = { X = cx * r, Y = h, Z = sz * r }
            end
        end
    end
    return list
end

function MaceZio.simulate(t, view, lo, hi, tickVel, offset, mode, myPos, vel, fall, pose, cfg, m)
    local dt = 1 / TICK_RATE
    local st = Physics.createState(myPos)
    st.velocity = vel
    st.fallDistance = fall or 0
    st.pose = pose or "gliding"
    st.isGliding = true
    st.hasGlider = true
    st.isOnGround = false
    st.isSprinting = false
    st.isSwimming = false
    for id, at in pairs(m.rocketBoostExpires or {}) do
        local left = math.floor((at - t) / dt)
        if left >= 0 then
            table.insert(st.rocketBoostList, { rocketId = id, ticksLeft = left })
        end
    end
    local input = Physics.createIdleInput(0, 0)
    input.forward = 0
    input.strafe = 0
    input.isJumpPressed = false
    input.isJumping = false
    input.isRocketHeld = false
    input.rocketPressCount = 0

    local feet = view.position
    local waypoint = nil
    if offset then
        waypoint = Vector3.new(feet.X + offset.X, feet.Y + offset.Y, feet.Z + offset.Z)
    end
    local stage = offset and 0 or 1
    local range = MaceZio.attackRange()
    local minFall = tonumber(cfg.MinFall) or 1.5
    local maxRockets = math.max(1, tonumber(cfg.MaxRockets) or 32)
    local rocketsUsed = tonumber(m.autoRocketsUsed) or 0
    local intervalTicks = math.max(1, math.floor((tonumber(cfg.RocketInterval) or 0.4) / dt + 0.5))
    local since = t - (tonumber(m.autoRocketAt) or -10)
    local fireDelay = math.max(0, intervalTicks - math.floor(since / dt))
    local centerStart = (lo + hi) * 0.5
    local eyeH = 0.4

    for tick = 1, 40 do
        local moved = tickVel * tick
        local targetLo = lo + moved
        local targetHi = hi + moved
        local targetCenter = centerStart + moved
        local movedWay = waypoint and (waypoint + moved) or nil
        if stage == 0 and (st.position.Y < movedWay.Y
            or (st.position - movedWay).Magnitude <= 3.0) then
            stage = 1
        end
        local aimPoint = stage == 0 and movedWay or (targetCenter + Vector3.new(0, 0.25, 0))
        local eye = st.position + Vector3.new(0, eyeH, 0)
        local d = aimPoint - eye
        local h = math.sqrt(d.X * d.X + d.Z * d.Z)
        input.yaw = math.atan2(-d.X, -d.Z)
        input.pitch = math.atan2(d.Y, math.max(h, 1e-4))
        local anyBoost = false
        for _, boost in ipairs(st.rocketBoostList) do
            if (tonumber(boost.ticksLeft) or 0) >= 0 then
                anyBoost = true
                break
            end
        end
        if not anyBoost and fireDelay <= 0 and rocketsUsed < maxRockets then
            local dx = targetCenter.X - st.position.X
            local dz = targetCenter.Z - st.position.Z
            if dx * dx + dz * dz > 100 then
                Physics.addRocketBoost(st, 0, 25)
                rocketsUsed = rocketsUsed + 1
                fireDelay = intervalTicks
            end
        end
        if fireDelay > 0 then fireDelay = fireDelay - 1 end
        Physics.simulateTick(st, input, nil, nil, nil)
        if st.isOnGround or not st.isGliding then return nil end
        if (tonumber(st.fallDistance) or 0) >= minFall and (tonumber(st.velocity.Y) or 0) <= 0.05 then
            local eyePos = st.position + Vector3.new(0, eyeH, 0)
            local toCenter = targetCenter - eyePos
            local dist = toCenter.Magnitude
            if dist > 0.05 then
                local dir = toCenter / dist
                local entry = RayMath.getRayBoxDistance(eyePos, dir, targetLo, targetHi, range)
                if entry then
                    local bd = blockStopDistance(eyePos, dir, entry)
                    if not bd or bd >= entry - 0.03 then
                        return tick, st.fallDistance
                    end
                end
            end
        end
    end
    return nil
end

function MaceZio.aimPlan(target, plan, myPos)
    local view = target.view
    local feet = view.position
    local center = Mace.targetCenter(view)
    local stage = plan.mode
    if stage == 0 and plan.offset then
        local wp = Vector3.new(feet.X + plan.offset.X, feet.Y + plan.offset.Y, feet.Z + plan.offset.Z)
        if myPos.Y < wp.Y or (myPos - wp).Magnitude <= 3.0 then
            stage = 1
        else
            return MaceZio.aimPoint(myPos, wp)
        end
    end
    return MaceZio.aimPoint(myPos, center + Vector3.new(0, 0.25, 0))
end

function MaceZio.update(t, target, cfg, m, myPos)
    if not (okMove and okPhysics and okRay) then return nil end
    local view = target.view
    local lo, hi = entityBox(view)
    if not lo or not hi then return nil end
    local okVel, vel = pcall(Movement.getVelocity)
    if not okVel or typeof(vel) ~= "Vector3" then return nil end
    local okFall, fall = pcall(Movement.getFallDistance)
    if not okFall then fall = 0 end
    local pose = "gliding"
    if Movement.getPose then
        local okP, p = pcall(Movement.getPose)
        if okP and type(p) == "string" then pose = p end
    end
    local dt = 1 / TICK_RATE
    local tickVel = Mace.targetVel(t, view) * dt
    local plan = m.autoPlan
    if not plan then
        plan = { cursor = 0, active = false, offset = nil, mode = 1, hitTicks = math.huge, nextSearchAt = 0 }
        m.autoPlan = plan
    end
    if t >= (plan.nextSearchAt or 0) then
        local best, bestScore = nil, -math.huge
        local function consider(offset, mode)
            local ok, hit, hitFall = pcall(
                MaceZio.simulate,
                t, view, lo, hi, tickVel, offset, mode, myPos, vel, fall, pose, cfg, m
            )
            if not ok or not hit then return false end
            local score = (hitFall or 0) - 0.15 * hit
            if score > bestScore then
                bestScore = score
                best = { offset = offset, mode = mode, hitTicks = hit }
            end
            return true
        end
        if plan.active then
            consider(plan.offset, plan.mode)
        end
        consider(nil, 1)
        if not best then
            local cands = MaceZio.candidates(view.position, myPos)
            local tried = 0
            while tried < 10 and #cands > 0 do
                plan.cursor = (plan.cursor % #cands) + 1
                consider(cands[plan.cursor], 0)
                tried = tried + 1
                if best then break end
            end
        end
        if best then
            plan.active = true
            plan.offset = best.offset
            plan.mode = best.mode
            plan.hitTicks = best.hitTicks
            plan.nextSearchAt = t + 0.05
        else
            plan.active = false
            plan.offset = nil
            plan.mode = 1
            plan.hitTicks = math.huge
            plan.nextSearchAt = t + 0.08
        end
    end
    if plan.active then
        MaceZio.aimPlan(target, plan, myPos)
    else
        MaceZio.aimTarget(target, myPos)
    end
    return plan.active and plan.hitTicks or nil, plan
end

function MaceZio.chase(t, target, horizontal, above, center, myPos, cfg, m)
    local view = target.view
    local lo, hi = entityBox(view)
    local heightAbove = (lo and hi) and (myPos.Y - hi.Y) or above
    local overhead = MaceZio.overhead(t)
    if not m.autoStriking then
        if heightAbove > (tonumber(cfg.Height) or 15) or overhead then
            m.autoStriking = true
            m.autoPlan = nil
        end
    elseif heightAbove < -((lo and hi) and (hi.Y - lo.Y) or 2.0) then
        m.autoStriking = false
        m.autoPlan = nil
    end

    -- 世界/竞技场高度上限探测（沿用 v2.0）：向上开火箭但 Y 不涨就记为天花板。
    if m.autoLastY == nil then
        m.autoLastY = myPos.Y
        m.autoLastYAt = t
    elseif t - (m.autoLastYAt or 0) >= 0.6 then
        local gained = myPos.Y - m.autoLastY
        local fired = (m.autoRocketAt or 0) > (m.autoLastYAt or 0)
        if m.autoCeilY == nil and fired and gained < 0.12 and heightAbove > 0.5 then
            m.autoCeilY = myPos.Y
            m.lastRocketErr = "ceiling"
        end
        m.autoLastY = myPos.Y
        m.autoLastYAt = t
    end
    local atCeiling = m.autoCeilY ~= nil and myPos.Y >= m.autoCeilY - 0.6
    if atCeiling and not m.autoStriking and heightAbove > 1.5 then
        m.autoStriking = true
        m.autoPlan = nil
    end

    local hitTicks = nil
    if m.autoStriking then
        hitTicks, m.autoPlan = MaceZio.update(t, target, cfg, m, myPos)
    else
        MaceZio.flightAim(target, myPos)
    end

    if not atCeiling then
        local interval = math.max(0.15, tonumber(cfg.RocketInterval) or 0.4)
        if t - (m.autoRocketAt or 0) >= interval then
            local ok, err = Mace.tryRocket(t)
            if not ok then m.lastRocketErr = err end
        end
    end

    if m.autoStriking then
        local plan = m.autoPlan
        local range = MaceZio.attackRange()
        local okV, vel = pcall(Movement.getVelocity)
        local vertical = (okV and typeof(vel) == "Vector3") and math.abs(vel.Y) or 0
        local effective = range + vertical * 2.0
        local lead = math.max(0, tonumber(cfg.SwapLead) or 6)
        local ready = (plan and plan.active and plan.hitTicks <= lead)
            or ((not plan or not plan.active) and heightAbove <= effective)
        if ready then
            return "swap"
        end
    end
    return "continue"
end

function Mace.startChestSwap(t)
    local m = state.mace
    if CFG.AutoMace.StopGliding == false then
        m.autoPhase = "dive"
        m.autoPhaseAt = t
        m.autoDiveAt = t
        m.autoStriking = false
        return false
    end
    local chestSlot = Mace.findChestArmorSlot()
    m.autoChestSlot = chestSlot or m.autoChestSlot
    if not (m.autoChestSlot and okInv and type(Inventory.equipArmor) == "function") then
        logThrottled("mace_no_chest", "自动重锤：没有可换的胸甲，继续滑翔下砸", 4)
        m.autoPhase = "dive"
        m.autoPhaseAt = t
        m.autoDiveAt = t
        m.autoStriking = false
        return false
    end
    if not acSelectSlot(m.autoChestSlot) then return false end
    if not pcall(Inventory.equipArmor, "main") then
        m.autoPhase = "dive"
        m.autoPhaseAt = t
        m.autoDiveAt = t
        m.autoStriking = false
        return false
    end
    m.autoPhase = "swapChest"
    m.autoPhaseAt = t
    m.autoEquipAt = t
    return true
end

function Mace.restoreEquippedSlot(m, prevSlot, expectedSlots, restore)
    if not (restore and prevSlot) then return end
    local cur = acSelectedSlot()
    if cur == prevSlot then return end
    for _, slot in ipairs(expectedSlots) do
        if slot ~= nil and cur == slot then
            acSelectSlot(prevSlot)
            return
        end
    end
end

function Mace.restoreLook()
    local m = state.mace
    if not m.autoLookRestored then
        if m.autoLook then Mace.setLookAngles(m.autoLook) end
        m.autoLookRestored = true
        m.autoLook = nil
    end
end

function Mace.abortAuto(reason, keepPrevSlot)
    local m = state.mace
    if m.autoPhase == "idle" and m.autoPrevSlot == nil then return end
    Mace.restoreLook()
    m.autoLookRestoreAt = 0
    Mace.restoreEquippedSlot(m, m.autoPrevSlot, { m.autoMaceSlot, m.autoWindSlot, m.autoRocketSlot, m.autoGliderSlot, m.autoChestSlot }, CFG.AutoMace.RestoreSlot)
    if not keepPrevSlot then m.autoPrevSlot = nil end
    m.autoPhase = "idle"
    m.autoMaceSlot = nil
    m.autoWindSlot = nil
    m.autoRocketSlot = nil
    m.autoGliderSlot = nil
    m.autoChestSlot = nil
    m.autoTargetId = nil
    m.autoLaunchedAt = 0
    m.autoRocketAt = 0
    m.autoRocketsUsed = 0
    m.autoJumpAt = 0
    m.autoJumpCount = 0
    m.autoGlideAt = 0
    m.autoEquipAt = 0
    m.autoPhaseAt = 0
    m.autoRunRocketUsed = false
    m.autoLaunchMode = nil
    m.autoVelId = nil
    m.autoVelPos = nil
    m.autoVelAt = 0
    m.autoVel = nil
    m.autoChaseAt = 0
    m.autoRegearAt = 0
    m.autoDiveAt = 0
    m.autoStopAt = 0
    m.autoStopMode = nil
    m.autoAirAttackAt = 0
    m.autoAimPos = nil
    m.autoGliderReadyAt = 0
    m.autoMaceWindBurst = false
    m.autoCeilY = nil
    m.autoLastY = nil
    m.autoLastYAt = 0
    m.autoStriking = false
    m.autoOverheadAt = 0
    m.autoOverhead = false
    m.autoPlan = nil
    m.autoNextLaunchAt = math.max(m.autoNextLaunchAt or 0, now() + 0.2)
    local normalAbort = reason == "关闭" or reason == "面板关闭" or reason == "按键关闭"
        or reason == "脚本卸载" or reason == "进食暂停" or reason == "水晶接管"
        or reason == "落地结束" or reason == "不可攻击"
    if reason and not normalAbort then m.lastErr = reason end
    state.mace.allowVelocityUntil = 0
    if noKnockbackUpdate then pcall(noKnockbackUpdate) end
end

function Mace.restoreAura(reason)
    local m = state.mace
    if not m.auraPrevSlot then return end
    Mace.restoreEquippedSlot(m, m.auraPrevSlot, { m.auraMaceSlot }, CFG.MaceAura.RestoreSlot or not CFG.MaceAura.Enabled)
    m.auraPrevSlot = nil
    m.auraMaceSlot = nil
    m.auraSwitchedAt = 0
    if reason and CFG.Debug then logEvent("重锤光环恢复槽位：" .. tostring(reason)) end
end

-- AutoMace v2.0：鞘翅 + 烟花追击，命中后可空中重新展开滑翔翼连击。
-- 流程：地面找最近目标 → 确认/装备滑翔翼 → 双击跳进入滑翔 → 朝目标方向上拉 →
-- 到目标上方后用烟花朝目标加速 → 本地保持握锤、等真实下落 smash → 落地恢复。
-- 烟花和锤的选槽都用静默方式包在同一 tick，避免切烟花时清空 Mace 蓄力。
function Mace.autoElytraUpdate(t)
    local cfg = CFG.AutoMace
    local m = state.mace
    if not cfg.Enabled then
        if m.autoPhase ~= "idle" or m.autoPrevSlot ~= nil then
            Mace.abortAuto("关闭", false)
        end
        return false
    end
    if not localCanAttack() then
        if m.autoPhase ~= "idle" or m.autoPrevSlot ~= nil then
            Mace.abortAuto("状态变化", false)
            return true
        end
        return false
    end

    local phase = m.autoPhase or "idle"
    if phase ~= "idle" and phase ~= "equip" and phase ~= "swapChest"
        and phase ~= "land" and phase ~= "reglider" then
        if not m.autoMaceSlot or acSelectedSlot() ~= m.autoMaceSlot then
            Mace.abortAuto("手动切槽", false)
            return true
        end
    end
    local function onGround()
        if not (okMove and Movement.isOnGround) then return nil end
        local ok, ground = pcall(Movement.isOnGround)
        if not ok then return nil end
        return ground == true
    end

    local function getTarget()
        return Mace.findNearestFlightTarget(
            t,
            tonumber(cfg.ElytraRange) or 128.0,
            m.autoTargetId
        )
    end
    local function lockTarget(target)
        if not (target and target.view) then return end
        if m.autoTargetId ~= target.view.id then
            m.autoStriking = false
            m.autoPlan = nil
        end
        m.autoTargetId = target.view.id
        state.target = target.view
        pcall(Hud.touch, target.view, t)
    end
    local function diveHeight(centerY)
        local desired = tonumber(cfg.Height) or 18
        local attack = tonumber(cfg.AttackHeight) or 8
        local height = math.max(1.5, math.min(desired, attack))
        -- 目标贴近世界高度上限时，留不出完整 AttackHeight：
        -- 能高出多少就先按多少俯冲，至少留 2 格下落距离。
        if m.autoCeilY and centerY then
            local headroom = m.autoCeilY - centerY
            if headroom < height then
                height = math.max(2.0, headroom)
            end
        end
        return height
    end
    local function predictCenter(target, lead)
        local view = target.view
        local center = Mace.targetCenter(view)
        local vel = Mace.targetVel(t, view)
        return center + vel * (tonumber(lead) or 0), center, vel
    end
    local function beginLand()
        m.autoPhase = "land"
        m.autoPhaseAt = t
        m.autoStriking = false
        m.autoPlan = nil
    end
    local function beginRegear(delay)
        if cfg.Reengage == false then
            beginLand()
            return
        end
        m.autoPhase = "reglider"
        m.autoPhaseAt = t
        m.autoRegearAt = t + (tonumber(delay) or 0.12)
        m.autoGliderReadyAt = 0
        m.autoJumpCount = 0
        m.autoStriking = false
        m.autoPlan = nil
    end

    if phase == "idle" then
        local ground = onGround()
        if ground ~= true then return false end
        if t < (m.autoNextLaunchAt or 0) then return false end
        local target = Mace.findNearestFlightTarget(t, tonumber(cfg.ElytraRange) or 128.0, m.autoTargetId)
        if not target then return false end
        local preferWind = cfg.Reengage ~= false and cfg.WindBurstChain ~= false
        local maceSlot = Mace.bestSlot(target.view, cfg.Mode, preferWind)
        if not maceSlot then
            logThrottled("mace_no_mace", "自动重锤：快捷栏没有 Mace", 4)
            return false
        end
        local rocketSlot = Mace.findRocketSlot()
        if not rocketSlot then
            logThrottled("mace_no_rocket", "自动重锤：快捷栏没有烟花火箭", 4)
            return false
        end
        local gliderReady = Mace.hasGlider()
        local gliderSlot = nil
        if not gliderReady then
            gliderSlot = Mace.findGliderSlot()
            if not (cfg.EquipGlider and gliderSlot and okInv and type(Inventory.equipArmor) == "function") then
                logThrottled("mace_no_glider", "自动重锤：胸甲不是滑翔翼，快捷栏里也没有可装备的滑翔翼", 4)
                return false
            end
        end
        if m.autoPrevSlot == nil then m.autoPrevSlot = acSelectedSlot() end
        m.autoMaceSlot = maceSlot
        local pickedMace = hotbarSlotId(maceSlot)
        local pickedLv = pickedMace and Mace.enchantLevels(pickedMace)
        m.autoMaceWindBurst = pickedLv ~= nil and (tonumber(pickedLv.windBurst) or 0) > 0
        m.autoRocketSlot = rocketSlot
        m.autoGliderSlot = gliderSlot
        m.autoChestSlot = Mace.findChestArmorSlot()
        m.autoTargetId = target.view.id
        m.autoLook = Mace.lookAngles()
        m.autoLookRestored = m.autoLook == nil
        m.autoRocketsUsed = 0
        m.autoRocketAt = 0
        m.autoJumpAt = 0
        m.autoJumpCount = 0
        m.autoGlideAt = 0
        m.autoChaseAt = 0
        m.autoRegearAt = 0
        m.autoDiveAt = 0
        m.autoStopAt = 0
        m.autoStopMode = nil
        m.autoAirAttackAt = 0
        m.autoGliderReadyAt = 0
        m.autoVelId = nil
        m.autoVelPos = nil
        m.autoVelAt = t
        m.autoVel = nil
        m.autoCeilY = nil
        m.autoLastY = nil
        m.autoLastYAt = 0
        m.autoStriking = false
        m.autoOverheadAt = 0
        m.autoOverhead = false
        m.autoPlan = nil
        m.autoRunRocketUsed = false
        m.autoLaunchedAt = t
        m.autoNextLaunchAt = t + 0.75
        m.autoPhaseAt = t
        m.autoAimAt = t
        m.autoLaunchMode = "鞘翅"
        state.target = target.view
        pcall(Hud.touch, target.view, t)
        if not gliderReady then
            if not acSelectSlot(gliderSlot) then
                Mace.abortAuto("切滑翔翼失败", false)
                return true
            end
            if not pcall(Inventory.equipArmor, "main") then
                Mace.abortAuto("装备滑翔翼失败", false)
                return true
            end
            m.autoEquipAt = t
            m.autoPhase = "equip"
            return true
        end
        if not acSelectSlot(maceSlot) then
            Mace.abortAuto("切锤失败", false)
            return true
        end
        if not Mace.pressJump() then
            Mace.abortAuto("跳跃键位接口不可用", false)
            return true
        end
        m.autoJumpAt = t
        m.autoJumpCount = 1
        m.autoPhase = "jump"
        return true
    end

    if phase == "equip" then
        if Mace.hasGlider() then
            if not acSelectSlot(m.autoMaceSlot) then
                Mace.abortAuto("装备后切锤失败", false)
                return true
            end
            if not Mace.pressJump() then
                Mace.abortAuto("跳跃键位接口不可用", false)
                return true
            end
            m.autoJumpAt = t
            m.autoJumpCount = 1
            m.autoPhase = "jump"
            m.autoPhaseAt = t
            return true
        end
        if t - (m.autoLaunchedAt or t) > 2.5 then
            Mace.abortAuto("装备滑翔翼超时", false)
            return true
        end
        if t - (m.autoEquipAt or 0) > 0.35 then
            m.autoEquipAt = t
            acSelectSlot(m.autoGliderSlot)
            if okInv and type(Inventory.equipArmor) == "function" then
                pcall(Inventory.equipArmor, "main")
            end
        end
        return true
    end

    if phase == "jump" then
        if Mace.isGliding() then
            m.autoPhase = "chase"
            m.autoGlideAt = t
            m.autoChaseAt = t
            m.autoPhaseAt = t
            m.autoAimAt = t
            m.autoLastY = nil
            m.autoLastYAt = t
            return true
        end
        local ground = onGround()
        if ground == nil then return true end
        if t - (m.autoPhaseAt or t) > 1.6 then
            Mace.abortAuto("未能进入滑翔", false)
            return true
        end
        local due = false
        if ground then
            due = t - (m.autoJumpAt or t) >= 0.22
        else
            due = t - (m.autoJumpAt or t) >= 0.10
        end
        if due and (m.autoJumpCount or 0) < 3 then
            if not Mace.pressJump() then
                Mace.abortAuto("跳跃键位接口不可用", false)
                return true
            end
            m.autoJumpCount = (m.autoJumpCount or 0) + 1
            m.autoJumpAt = t
        end
        return true
    end

    -- v2.0 追击：目标在空中也锁住。只有贴近目标且高于目标时才停滑翔，
    -- 过远时继续用烟花追，不会在半路换胸甲摔下去。
    if phase == "chase" then
        if not Mace.isGliding() then
            if onGround() == true then
                Mace.abortAuto("落地结束", false)
                return true
            end
            if cfg.Reengage == false then
                beginLand()
            else
                beginRegear(0)
            end
            return true
        end
        local target = getTarget()
        if not target then
            beginLand()
            return true
        end
        lockTarget(target)
        local horizontal, above, center, myPos = Mace.flightGap(target.view)
        if not horizontal then
            beginLand()
            return true
        end
        if cfg.Smart ~= false then
            local action = MaceZio.chase(t, target, horizontal, above, center, myPos, cfg, m)
            if action == "swap" then
                Mace.startChestSwap(t)
                return true
            end
            if not m.autoStriking
                and t - (m.autoChaseAt or t) > (tonumber(cfg.ChaseTimeout) or 20.0) then
                beginLand()
            end
            return true
        end
        local attackRange = tonumber(cfg.AttackRange) or 4.0
        if horizontal <= attackRange and above >= diveHeight(center.Y) then
            m.autoPhase = "attackRun"
            m.autoPhaseAt = t
            m.autoAimAt = t
            m.autoRunRocketUsed = false
            return true
        end
        -- 追向“目标上方 Height 格”，同时带一点目标速度提前量。
        local goal = predictCenter(target, 0.20) + Vector3.new(0, tonumber(cfg.Height) or 18, 0)
        -- 世界/竞技场高度上限探测：在已经向上开火箭的情况下 Y 连续不涨，
        -- 就把当前高度记为天花板。之后不再朝天花板烧火箭，也不会把目标追丢。
        if m.autoLastY == nil then
            m.autoLastY = myPos.Y
            m.autoLastYAt = t
        elseif t - (m.autoLastYAt or 0) >= 0.6 then
            local gained = myPos.Y - m.autoLastY
            local fired = (m.autoRocketAt or 0) > (m.autoLastYAt or 0)
            if m.autoCeilY == nil and fired and gained < 0.12 and goal.Y > myPos.Y + 1.0 then
                m.autoCeilY = myPos.Y
                m.lastRocketErr = "ceiling"
            end
            m.autoLastY = myPos.Y
            m.autoLastYAt = t
        end
        if m.autoCeilY then
            -- 目标在高度上限附近时保持抬头；先不烧火箭，等目标自己降下来。
            goal = Vector3.new(goal.X, math.min(goal.Y, m.autoCeilY + 0.5), goal.Z)
        end
        m.lastAimOk = Mace.aimAtPosition(goal)
        if t - (m.autoChaseAt or t) > (tonumber(cfg.ChaseTimeout) or 20.0) then
            beginLand()
            return true
        end
        local interval = math.max(0.15, tonumber(cfg.RocketInterval) or 0.30)
        local atCeiling = m.autoCeilY ~= nil and myPos.Y >= m.autoCeilY - 0.6
        if not atCeiling
            and t - (m.autoAimAt or 0) >= 0.10
            and t - (m.autoRocketAt or 0) >= interval then
            local ok, err = Mace.tryRocket(t)
            if not ok then
                m.lastRocketErr = err
            end
        end
        return true
    end

    if phase == "attackRun" then
        if not Mace.isGliding() then
            if onGround() == true then
                Mace.abortAuto("落地结束", false)
            elseif cfg.Reengage == false then
                beginLand()
            else
                beginRegear(0)
            end
            return true
        end
        local target = getTarget()
        if not target then
            beginLand()
            return true
        end
        lockTarget(target)
        local horizontal, above = Mace.flightGap(target.view)
        local attackRange = tonumber(cfg.AttackRange) or 4.0
        if not horizontal
            or horizontal > attackRange + 4.0
            or above < 1.0 then
            -- 还没贴住/目标又拉开了：回到追击，不要在这时换胸甲。
            m.autoPhase = "chase"
            m.autoPhaseAt = t
            m.autoAimAt = t
            m.autoLastY = nil
            m.autoLastYAt = t
            return true
        end
        -- 已到目标上方：朝预测位置俯冲，最后一发烟花也朝这个方向加速。
        local aim = predictCenter(target, 0.30)
        m.lastAimPos = aim
        m.lastAimOk = Mace.aimAtPosition(aim)
        if not m.autoRunRocketUsed then
            if t - (m.autoAimAt or t) < 0.08 then return true end
            local ok, err = Mace.tryRocket(t)
            if ok or err == "no_rocket" or err == "limit" then
                m.autoRunRocketUsed = true
            elseif t - (m.autoPhaseAt or t) > 0.6 then
                m.autoRunRocketUsed = true
            else
                return true
            end
        end
        if cfg.StopGliding and Mace.isGliding() then
            m.autoPhase = "boostWait"
            m.autoPhaseAt = t
        else
            m.autoPhase = "dive"
            m.autoPhaseAt = t
        end
        return true
    end

    -- 旧的 Close 模式：最后一发烟花已经发出，保持滑翔约 0.08s 后换胸甲停滑翔。
    if phase == "boostWait" then
        if onGround() == true then
            Mace.abortAuto("落地结束", false)
            return true
        end
        if not Mace.isGliding() then
            m.autoPhase = "dive"
            m.autoPhaseAt = t
            m.autoDiveAt = t + 0.06
            return true
        end
        local target = getTarget()
        if not target then
            beginLand()
            return true
        end
        lockTarget(target)
        local horizontal, above = Mace.flightGap(target.view)
        local attackRange = tonumber(cfg.AttackRange) or 4.0
        if not horizontal
            or horizontal > attackRange + 4.0
            or above < 1.0 then
            -- 最后一发加速后目标又跑远了：继续追，别在这里停滑翔。
            m.autoPhase = "chase"
            m.autoPhaseAt = t
            m.autoAimAt = t
            m.autoLastY = nil
            m.autoLastYAt = t
            return true
        end
        local aim = predictCenter(target, 0.30)
        m.lastAimPos = aim
        m.lastAimOk = Mace.aimAtPosition(aim)
        if t - (m.autoPhaseAt or t) >= 0.08 then
            local chestSlot = Mace.findChestArmorSlot()
            m.autoChestSlot = chestSlot or m.autoChestSlot
            if not (m.autoChestSlot and okInv and type(Inventory.equipArmor) == "function") then
                logThrottled("mace_no_chest", "自动重锤：没有可换的胸甲，继续滑翔下砸", 4)
                m.autoPhase = "dive"
                m.autoPhaseAt = t
                return true
            end
            if not acSelectSlot(m.autoChestSlot) then
                return true
            end
            if not pcall(Inventory.equipArmor, "main") then
                m.autoPhase = "dive"
                m.autoPhaseAt = t
                m.autoDiveAt = t
                return true
            end
            m.autoPhase = "swapChest"
            m.autoPhaseAt = t
            m.autoEquipAt = t
        end
        return true
    end

    -- 换胸甲后 OwnArmor.hasGlider=false，Movement 会结束滑翔；等确认停滑翔再握锤。
    if phase == "swapChest" then
        local ground = onGround()
        if ground == true then
            Mace.abortAuto("落地结束", false)
            return true
        end
        if not Mace.hasGlider() and not Mace.isGliding() then
            if acSelectSlot(m.autoMaceSlot) then
                m.autoPhase = "dive"
                m.autoPhaseAt = t
                -- 等服务器 heldItemId 同步，避免立刻出手时还判定成 glider/胸甲。
                m.autoDiveAt = t + 0.06
            end
            return true
        end
        -- 换甲确认期间继续盯目标，避免目标移动时镜头还停在旧位置。
        local target = getTarget()
        if target then
            lockTarget(target)
            m.lastAimPos = predictCenter(target, 0.25)
            m.lastAimOk = Mace.aimAtPosition(m.lastAimPos)
        end
        if t - (m.autoPhaseAt or t) > 1.5 then
            if acSelectSlot(m.autoMaceSlot) then
                logThrottled("mace_swap_timeout", "自动重锤：换胸甲超时，保持滑翔继续下砸", 4)
                m.autoPhase = "dive"
                m.autoPhaseAt = t
                m.autoDiveAt = t
                return true
            end
            Mace.abortAuto("换胸甲超时", false)
        end
        return true
    end

    if phase == "dive" then
        if onGround() == true then
            Mace.abortAuto("落地结束", false)
            return true
        end
        local target = getTarget()
        if not target then
            if cfg.Reengage == false then
                beginLand()
            else
                beginRegear(0)
            end
            return true
        end
        lockTarget(target)
        local aim = predictCenter(target, 0.25)
        m.lastAimPos = aim
        m.lastAimOk = Mace.aimAtPosition(aim)
        if t < (m.autoDiveAt or 0) then return true end
        if Mace.tryAttack(t, cfg.MinFall, cfg.ElytraMinCharge, m.autoTargetId) then
            m.autoAttacks = m.autoAttacks + 1
            m.autoAirAttackAt = t
            if cfg.Reengage == false then
                beginLand()
            else
                -- 等 smash 包先到服务端，再重新展开滑翔翼追下一发。
                -- 风爆锤命中会把自己弹起来，这时要更快展开滑翔翼接住上升速度。
                beginRegear(m.autoMaceWindBurst and 0.04 or 0.12)
            end
            return true
        end
        local horizontal, above = Mace.flightGap(target.view)
        local attackRange = tonumber(cfg.AttackRange) or 4.0
        local elapsed = t - (m.autoPhaseAt or t)
        if cfg.Reengage ~= false and (
            (elapsed > 0.35 and (above < -0.5 or horizontal > attackRange + 8.0))
        ) then
            -- 目标飞走了 / 已经落到目标下面：重新滑翔追击，而不是直接摔地。
            beginRegear(0)
            return true
        end
        if elapsed > 6.0 then
            if cfg.Reengage == false then
                beginLand()
            else
                beginRegear(0)
            end
        end
        return true
    end

    -- 命中/扑空后重新展开滑翔翼：从快捷栏拿回滑翔翼装备，再按跳在空中开滑翔。
    -- 胸甲和滑翔翼互换后旧装备会回到原快捷栏槽，下一轮还能继续用。
    if phase == "reglider" then
        if onGround() == true then
            Mace.abortAuto("落地结束", false)
            return true
        end
        if t < (m.autoRegearAt or 0) then return true end
        local target = getTarget()
        if not target then
            beginLand()
            return true
        end
        lockTarget(target)
        if Mace.isGliding() then
            if acSelectedSlot() ~= m.autoMaceSlot then
                acSelectSlot(m.autoMaceSlot)
            end
            if acSelectedSlot() == m.autoMaceSlot then
                m.autoPhase = "chase"
                m.autoPhaseAt = t
                m.autoChaseAt = t
                m.autoAimAt = t
                m.autoRocketsUsed = 0
                m.autoRocketAt = 0
                m.autoRunRocketUsed = false
                m.autoGlideAt = t
                m.autoLastY = nil
                m.autoLastYAt = t
            end
            return true
        end
        if Mace.hasGlider() then
            if m.autoGliderReadyAt == 0 then m.autoGliderReadyAt = t end
            if acSelectedSlot() ~= m.autoMaceSlot then
                acSelectSlot(m.autoMaceSlot)
            end
            if t - (m.autoJumpAt or 0) >= 0.18 and (m.autoJumpCount or 0) < 4 then
                if Mace.pressJump() then
                    m.autoJumpAt = t
                    m.autoJumpCount = (m.autoJumpCount or 0) + 1
                end
            end
            if t - m.autoGliderReadyAt > 1.4 then
                logThrottled("mace_reglide_timeout", "自动重锤：空中重新滑翔失败", 4)
                beginLand()
            end
            return true
        end
        local gliderSlot = Mace.findGliderSlot()
        if not (gliderSlot and okInv and type(Inventory.equipArmor) == "function") then
            logThrottled("mace_no_glider", "自动重锤：没有可重新装备的滑翔翼", 4)
            beginLand()
            return true
        end
        m.autoGliderSlot = gliderSlot
        if t - (m.autoEquipAt or 0) >= 0.45 then
            acSelectSlot(gliderSlot)
            if not pcall(Inventory.equipArmor, "main") then
                beginLand()
                return true
            end
            m.autoEquipAt = t
        end
        if t - (m.autoPhaseAt or t) > 2.5 then
            logThrottled("mace_reglider_timeout", "自动重锤：重新装备滑翔翼超时", 4)
            beginLand()
        end
        return true
    end

    if phase == "land" then
        local ground = onGround()
        if ground == true then
            Mace.abortAuto("落地结束", false)
            return true
        end
        local look = Mace.lookAngles()
        if look then
            Mace.setLookAngles({ yaw = look.yaw, pitch = -1.35 })
        end
        if t - (m.autoPhaseAt or t) > 12.0 then
            Mace.abortAuto("落地超时", false)
        end
        return true
    end

    Mace.abortAuto("未知阶段 " .. tostring(phase), false)
    return true
end

-- AutoMace：自动丢 Wind Orb → 切锤 → 下落够高后出手 → 落地后可继续下一轮。
-- 返回 true 表示这一 tick 接管了主手（跳过 KillAura/水晶）。
function Mace.autoUpdate(t)
    local cfg = CFG.AutoMace
    local m = state.mace
    if cfg.LaunchMode ~= "风弹" then
        return Mace.autoElytraUpdate(t)
    end
    if m.autoLaunchMode == "鞘翅" then
        Mace.abortAuto("切换起飞方式", false)
    end
    if not cfg.Enabled then
        if m.autoPhase ~= "idle" or m.autoPrevSlot ~= nil then Mace.abortAuto("关闭", false) end
        return false
    end

    if m.autoPhase == "windEquip" then
        if not localCanAttack() or t - m.autoWindSelectedAt > 0.65 then
            Mace.abortAuto("切风弹超时/状态变化", false)
            return true
        end
        if acHeldBase() == "wind_charge" then
            m.autoLook = m.autoLook or Mace.lookAngles()
            if not m.autoLook or not lookSetter then
                Mace.abortAuto("没有相机 setter，不能自动风弹", false)
                return true
            end
            Mace.setLookAngles({ yaw = m.autoLook.yaw, pitch = -math.pi / 2 })
            m.autoLookRestored = false
            m.autoAimAt = t
            m.autoPhase = "windAim"
        elseif t - (m.autoWindResendAt or 0) > 0.12 then
            m.autoWindResendAt = t
            acSelectSlot(m.autoWindSlot)
        end
        return true
    end

    if m.autoPhase == "windAim" then
        if not localCanAttack() or t - m.autoWindSelectedAt > 1.2 then
            Mace.abortAuto("风弹准备超时/状态变化", false)
            return true
        end
        if acHeldBase() ~= "wind_charge" then
            Mace.abortAuto("风弹槽被切走", false)
            return true
        end
        if t < m.autoAimAt + 0.14 then return true end
        if not Mace.lookIsDown() then
            Mace.setLookAngles({ yaw = m.autoLook.yaw, pitch = -math.pi / 2 })
            m.autoAimAt = t
            return true
        end
        Mace.allowSelfVelocity(t, 0.85)
        local ok = pcall(function()
            Network.Fire("client_request_item_use", "main", Vector3.new(0, -1, 0))
        end)
        if not ok then
            Mace.abortAuto("风弹使用包失败", false)
            return true
        end
        m.autoWindUseAt = t
        m.autoLaunchedAt = t
        m.launches = m.launches + 1
        m.autoLookRestoreAt = t + 0.13
        m.autoPhase = "windUse"
        return true
    end

    if m.autoPhase == "windUse" then
        if m.autoLookRestoreAt > 0 and t >= m.autoLookRestoreAt then Mace.restoreLook() end
        if not localCanAttack() or t - m.autoWindUseAt > 0.5 then
            Mace.abortAuto("切锤超时/状态变化", false)
            return true
        end
        if t - m.autoWindUseAt >= 0.06 then
            if acSelectSlot(m.autoMaceSlot) then
                m.autoAirAt = t
                m.autoPhase = "air"
            end
        end
        return true
    end

    if m.autoPhase == "air" then
        if m.autoLookRestoreAt > 0 and t >= m.autoLookRestoreAt then Mace.restoreLook() end
        if not localCanAttack() then
            Mace.abortAuto("状态变化", false)
            return true
        end
        local localSlot = acSelectedSlot()
        if localSlot ~= m.autoMaceSlot then
            Mace.abortAuto("手动切槽", false)
            return true
        end
        local f, ground, vel = Mace.motion()
        if not f then return true end
        if not ground then
            if Mace.tryAttack(t, cfg.MinFall, cfg.MinCharge) then
                m.autoAttacks = m.autoAttacks + 1
            end
            -- 防止风弹包被服务端拒绝后一直挂在 air 阶段。
            if m.autoLaunchedAt > 0 and t - m.autoLaunchedAt > 3.5 then
                Mace.abortAuto("下落超时", false)
            end
            return true
        end
        if t - m.autoAirAt > 0.25 then
            if cfg.Chain then
                local nextTarget = findTarget(t, tonumber(cfg.TargetRange) or 4.0)
                if nextTarget and Mace.findWindSlot() then
                    m.autoPhase = "idle"
                    m.autoMaceSlot = nil
                    m.autoWindSlot = nil
                    m.autoTargetId = nil
                    m.autoLaunchedAt = 0
                    m.autoLook = nil
                    m.autoLookRestored = true
                    m.autoNextLaunchAt = math.max(m.autoNextLaunchAt or 0, t + 0.1)
                    return true
                end
            end
            Mace.abortAuto("落地结束", false)
        end
        return true
    end

    -- idle：只在地面寻找目标并起手；空中交给 MaceAura/KillAura。
    if not localCanAttack() then return false end
    if t < (m.autoNextLaunchAt or 0) then return false end
    local okGround, ground = pcall(Movement.isOnGround)
    if not okGround or not ground then return false end
    local target = findTarget(t, tonumber(cfg.TargetRange) or 4.0)
    if not target or not target.view then return false end
    local maceSlot = Mace.bestSlot(target.view, cfg.Mode)
    local windSlot = Mace.findWindSlot()
    if not maceSlot then
        logThrottled("mace_no_mace", "自动重锤：快捷栏没有 Mace", 4)
        return false
    end
    if not windSlot then
        logThrottled("mace_no_wind", "自动重锤：快捷栏没有 Wind Orb", 4)
        return false
    end
    if m.autoPrevSlot == nil then m.autoPrevSlot = acSelectedSlot() end
    m.autoMaceSlot = maceSlot
    m.autoWindSlot = windSlot
    m.autoTargetId = target.view.id
    m.autoLook = Mace.lookAngles()
    m.autoLookRestored = true
    m.autoWindSelectedAt = t
    m.autoLaunchedAt = 0
    m.autoNextLaunchAt = t + 0.55
    if acHeldBase() ~= "wind_charge" then acSelectSlot(windSlot) end
    m.autoPhase = "windEquip"
    return true
end

-- MaceAura：被动。下落开始时（上升结束）就切锤蓄力，离地且下落够高、蓄力够、
-- 目标在攻击距离内才发攻击包；落地后恢复原槽位。返回 true 表示本 tick 接管主手。
function Mace.auraUpdate(t)
    local cfg = CFG.MaceAura
    local m = state.mace
    local f, ground, vel = Mace.motion()
    if not cfg.Enabled then
        if m.auraPrevSlot then Mace.restoreAura("关闭") end
        return false
    end
    if not localCanAttack() then
        if ground and m.auraPrevSlot then Mace.restoreAura("不可攻击") end
        return false
    end
    if m.auraPrevSlot and ground and t - m.auraSwitchedAt > 0.15 then
        if cfg.RestoreSlot then
            Mace.restoreAura("落地")
        else
            m.auraPrevSlot = nil
            m.auraMaceSlot = nil
            m.auraSwitchedAt = 0
        end
    end
    if not f or ground then return false end
    local near = findTarget(t, math.max((tonumber(CFG.Reach) or BASE_REACH) + 0.8, 4.0))
    if not near then return false end
    local heldBase = acHeldBase()
    if heldBase ~= "mace" then
        if not cfg.AutoSwitch then return false end
        local slot = Mace.bestSlot(near.view, cfg.Mode)
        if not slot then return false end
        local prev = acSelectedSlot()
        if not acSelectSlot(slot) then return false end
        if m.auraPrevSlot == nil then
            m.auraPrevSlot = prev
            m.auraSwitchedAt = t
        end
        m.auraMaceSlot = slot
        state.target = near.view
        pcall(Hud.touch, near.view, t)
        return true
    end
    -- 已经手持/由光环切到 Mace：只允许在真正 smash 条件下出手。
    if Mace.tryAttack(t, cfg.MinFall, cfg.MinCharge) then
        m.auraAttacks = m.auraAttacks + 1
    end
    state.target = near.view
    pcall(Hud.touch, near.view, t)
    return true
end

function Mace.abortAll(reason)
    if state.mace.autoPhase ~= "idle" or state.mace.autoPrevSlot ~= nil then
        Mace.abortAuto(reason, false)
    end
    if state.mace.auraPrevSlot then
        Mace.restoreAura(reason)
    end
end

pcall(function()
    if getgenv().__BPKA then getgenv().__BPKA.mace = Mace end
end)

-- ─────────────────────────────────────────────────────
-- v3.1 SpearAura（长矛）
-- 按本作 SpearController 的客户端协议：沿镜头射线算 reach segment，收集
-- 线段碰到的实体 id，发 client_request_spear_jab；攻击蓄力用游戏 AttackStrength 门控。
-- 参考：ReplicatedStorage.Client.Controller_5.SpearController / Shared.SpearReach。
-- ─────────────────────────────────────────────────────
SpearAura = {}

function SpearAura.isSpear(info)
    return info ~= nil and info.spear ~= nil and info.attackRange ~= nil
end

function SpearAura.findSlot()
    local inv = getInventoryTable()
    if not inv then return nil end
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local id = baseItemId(st.itemId)
            local def = okItems and Items and Items[id or ""] or nil
            if def and (def.kind == "spear" or def.spear) then
                return slot
            end
        end
    end
    return nil
end

function SpearAura.update(t, dt)
    local cfg = CFG.SpearAura
    local okSpearReach, SpearReach = reqShared("SpearReach")
    if not cfg.Enabled then
        state.spearAimId = nil
        return false
    end
    if not localCanAttack() then return false end
    local info = selectedItemInfo()
    if not SpearAura.isSpear(info) then
        state.spearAimId = nil
        state.spearReason = "not_spear"
        if cfg.AutoSwitch and okInv then
            local slot = SpearAura.findSlot()
            if slot and acSelectSlot(slot) then
                state.spearReason = "switching"
                return true
            end
        end
        return false
    end
    if not (okMove and okER and okPhysics and okSpearReach) then
        state.spearErr = "长矛模块缺少依赖"
        return true
    end
    local cand = findTarget(t, math.max(1, tonumber(cfg.Range) or 6.0))
    if not cand then
        state.spearAimId = nil
        state.spearReason = "no_target"
        return true
    end
    local view = cand.view
    state.target = view
    pcall(Hud.touch, view, t)

    local ar = info.attackRange
    local minReach = tonumber(ar.minReach) or 2
    local hitboxMargin = tonumber(ar.hitboxMargin) or 0
    if cand.entry and cand.entry < minReach - hitboxMargin then
        state.spearReason = "too_close"
        state.spearAimId = nil
        return true
    end

    if cfg.Rotation ~= false and lookSetter then
        if state.spearAimId ~= view.id or state.spearNeedAim
            or t - (state.spearAimAt or 0) > 0.10 then
            state.spearAimId = view.id
            state.spearAimAt = t
            state.spearNeedAim = false
            Mace.aimAtPosition(Mace.targetCenter(view))
            return true
        end
        if t < (state.spearAimAt or t) + 1 / TICK_RATE then
            return true
        end
    end

    if okAttack and AttackStrength and type(AttackStrength.canAttackWithItem) == "function" then
        local okCan, can = pcall(AttackStrength.canAttackWithItem, info, 0)
        if okCan and can == false then
            state.spearReason = "charging"
            return true
        end
    elseif t < (state.spearNextAt or 0) then
        return true
    end
    if t < (state.spearNextAt or 0) then return true end

    local okEye, eye = pcall(Movement.getEyePosition_5)
    local okLook, look = pcall(Movement.getLookVector)
    if not okEye or typeof(eye) ~= "Vector3"
        or not okLook or typeof(look) ~= "Vector3" or look.Magnitude < 1e-4 then
        state.spearErr = "look/eye unavailable"
        return true
    end
    look = look.Unit
    local pos = localFightPosition()
    if not pos then return true end
    local okPrev, prev = pcall(Movement.getPreviousPosition)
    local moveDelta = (okPrev and typeof(prev) == "Vector3") and (pos - prev) or Vector3.zero
    local start, finish = SpearReach.getReachSegment(eye, look, moveDelta, ar)
    if not (start and finish) then
        state.spearReason = "blocked_or_no_reach"
        state.spearNextAt = t + 0.05
        return true
    end

    local ids = {}
    for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
        if #ids >= 16 then break end
        if targetAllowed(v, pos) then
            local lo, hi = entityBox(v)
            if lo and hi
                and SpearReach.isBoxTouched(start, finish, lo, hi, hitboxMargin) then
                ids[#ids + 1] = v.id
            end
        end
    end
    if #ids == 0 then
        state.spearReason = "line_miss"
        state.spearNextAt = t + 0.05
        state.spearNeedAim = true
        return true
    end
    if cfg.Swing and okViewmodel and type(Viewmodel.swing_5) == "function" then
        pcall(Viewmodel.swing_5)
    end
    local okFire, err = pcall(Network.Fire, "client_request_spear_jab", ids, {})
    if not okFire then
        state.spearErr = tostring(err)
        state.spearNextAt = t + 0.05
        return true
    end
    if okAttack and AttackStrength and type(AttackStrength.resetAttackTicker) == "function" then
        pcall(AttackStrength.resetAttackTicker)
    end
    state.spearAttacks = (state.spearAttacks or 0) + 1
    state.spearLastHits = #ids
    state.spearLastAt = t
    state.spearNextAt = t + 0.05
    state.spearAimId = nil
    state.spearNeedAim = true
    state.lastAttackAt = t
    state.spearReason = "jab:" .. table.concat(ids, ",")
    return true
end

pcall(function()
    if getgenv().__BPKA then getgenv().__BPKA.spear = SpearAura end
end)

-- ─────────────────────────────────────────────────────
-- v3.4 SwordAura（全自动暴力剑）
-- 参考 LiquidBounce KillAura 文档的 Criticals（Smart）和 AutoBlocking：
--   · 只在满蓄力、跳起下落、停冲刺时出手，服务端才判暴击；
--   · 攻击间隙把盾牌放副手举起来，出手前收盾；用副手盾不会重置主手蓄力；
--   · 自动力量/迅捷喷溅药水、金苹果、左右绕圈和贴脸/后撤；
--   · 敌人用盾挡下我们的剑时换斧头破盾。
-- 协议参考本作 CombatController / ItemUseController / AttackStrength /
-- InventoryRules：client_request_attack_5 / client_request_item_throw /
-- client_request_swap_hands / client_request_inventory_click。
-- ─────────────────────────────────────────────────────
SwordAura = {}

SwordAura.Potions = {
    strength = { effect = "strength", strong = "splash_potion_strong_strength", normal = "splash_potion_strength" },
    speed = { effect = "speed", strong = "splash_potion_strong_swiftness", normal = "splash_potion_swiftness" },
}

function SwordAura.offhandBase()
    if not (okInv and Inventory.getOffhandStack_5) then return nil end
    local ok, st = pcall(Inventory.getOffhandStack_5)
    if ok and type(st) == "table" then return baseItemId(st.itemId) end
    return nil
end

function SwordAura.findHotbarByIds(ids)
    local set = {}
    for _, id in ipairs(ids) do set[id] = true end
    local slot, st = findHotbarSlot(function(raw)
        local base = baseItemId(raw)
        return base ~= nil and set[base] == true
    end)
    return slot, st
end

function SwordAura.findBackpackByIds(ids)
    local set = {}
    for _, id in ipairs(ids) do set[id] = true end
    local inv = getInventoryTable()
    if not inv then return nil, nil end
    for slot = 10, 36 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0
            and set[baseItemId(st.itemId) or ""] then
            return slot, st
        end
    end
    return nil, nil
end

SwordAura.BuildBlockIds = {
    "cobblestone", "cobbled_deepslate", "stone", "deepslate", "dirt",
    "netherrack", "blackstone", "tuff", "andesite", "diorite", "granite",
    "oak_planks", "spruce_planks", "birch_planks",
}

function SwordAura.hotbarSwappableSlot(protectedSlot)
    local inv = getInventoryTable()
    if not inv then return nil end
    local s = state.sword
    local avoid = {}
    local function protect(slot)
        if slot then avoid[slot] = true end
    end
    protect(protectedSlot)
    protect(acSelectedSlot())
    local pending = s.refillPending
    if pending then
        protect(pending.source)
        protect(pending.target)
    end
    local off = s.offhandSwap
    if off then
        protect(off.source)
        protect(off.target)
    end
    for slot = 1, 9 do
        if not avoid[slot] and invStackCount(inv, slot) <= 0 then
            return slot
        end
    end
    local counts, slotsById = {}, {}
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local id = baseItemId(st.itemId) or ""
            counts[id] = (counts[id] or 0) + 1
            slotsById[id] = slotsById[id] or {}
            slotsById[id][#slotsById[id] + 1] = slot
        end
    end
    local function pick(id)
        if (counts[id] or 0) < 2 then return nil end
        local list = slotsById[id] or {}
        for i = #list, 1, -1 do
            local slot = list[i]
            if not avoid[slot] then return slot end
        end
        return nil
    end
    for _, id in ipairs({
        "ender_pearl", "golden_apple",
        "splash_potion_strong_swiftness", "splash_potion_strong_strength",
        "cobweb", "splash_potion_swiftness", "splash_potion_strength",
    }) do
        local slot = pick(id)
        if slot then return slot end
    end
    for id, c in pairs(counts) do
        if c >= 2 then
            local slot = pick(id)
            if slot then return slot end
        end
    end
    return nil
end

function SwordAura.ensureBuildBlock(t)
    local s = state.sword
    local hot = SwordAura.findHotbarByIds(SwordAura.BuildBlockIds)
    if hot then
        s.buildSlot = hot
        return hot
    end
    if t < (s.buildRefillNextAt or 0) then return nil end
    local source = SwordAura.findBackpackByIds(SwordAura.BuildBlockIds)
    if not source then return nil end
    local target = SwordAura.hotbarSwappableSlot(nil)
    if not target then return nil end
    if SwordAura.invSwap(source, target) then
        s.buildRefillNextAt = t + 0.35
        s.buildSlot = target
        s.buildRefillPending = { source = source, target = target, untilAt = t + 0.8 }
        if CFG.Debug then
            logEvent(string.format("SwordAura：搭路方块 背包槽 %d → 快捷栏槽 %d", source, target))
        end
    else
        s.buildRefillNextAt = t + 0.45
    end
    return nil
end

function SwordAura.placeBlockSilent(cell, t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not (cfg.AutoBuild and okBlockPlacement and AC_KNOCK
        and AC_KNOCK.ghostPlacement and okNet and Network.Fire) then
        return false
    end
    if t - (s.lastBuildPlaceAt or -10) < 0.08 then return false end
    local okEmpty, empty = pcall(BlockPlacement.isCellEmpty, cell)
    if not (okEmpty and empty) then return false end
    local okArea, inArea = pcall(BlockPlacement.isCellInBuildArea, cell)
    if not (okArea and inArea) then return false end
    local slot = SwordAura.ensureBuildBlock(t)
    if not slot then return false end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local gp = AC_KNOCK.ghostPlacement(cell, eye, buildReach())
    if not gp then return false end
    local seq = (state.blockSeq or 0) + 1
    state.blockSeq = seq
    local ok, err = AC_KNOCK.packetWithSlot(slot, function()
        Network.Fire(
            "client_request_place_block",
            seq,
            gp.worldFolder,
            cell,
            gp.faceNormal,
            gp.hitHeight
        )
    end)
    s.lastBuildPlaceAt = t
    if ok then
        s.buildPlaces = (s.buildPlaces or 0) + 1
        s.lastBuildCell = cell
        s.lastErr = nil
        if CFG.Debug then
            logEvent("SwordAura：静默搭路 " .. tostring(cell))
        end
        return true
    end
    s.buildFails = (s.buildFails or 0) + 1
    s.lastErr = "搭路失败: " .. tostring(err)
    return false
end

function SwordAura.bestSwordSlot()
    local inv = getInventoryTable()
    if not inv then return nil end
    local best, bestScore = nil, -1
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local def = itemDef(st.itemId)
            if def and def.kind == "sword" then
                local score = (tonumber(def.newerAttackDamage) or tonumber(def.attackDamage) or 0)
                    + acEnchantLevel(st.itemId, "sharpness") * 0.5
                if score > bestScore then best, bestScore = slot, score end
            end
        end
    end
    return best
end

function SwordAura.axeSlot()
    local inv = getInventoryTable()
    if not inv then return nil end
    local best, bestScore = nil, -1
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local def = itemDef(st.itemId)
            if def and def.kind == "axe" then
                local score = (tonumber(def.newerAttackDamage) or 0)
                    + (def.disablesBlockingTicks and 20 or 0)
                if score > bestScore then best, bestScore = slot, score end
            end
        end
    end
    return best
end

function SwordAura.selectedKind()
    local info = selectedItemInfo()
    return info and info.kind or nil
end

function SwordAura.envReady()
    if not (okER and okMove and okInv and okNet) then return false end
    if LP:GetAttribute("isInMainMenu") == true then return false end
    if LP:GetAttribute("isFrozen") == true then return false end
    if Inventory.isOpen then
        local okOpen, open = pcall(Inventory.isOpen)
        if okOpen and open then return false end
    end
    if EntityRenderer.isLocalSpectating and EntityRenderer.isLocalSpectating() then return false end
    if EntityRenderer.isLocalVanished and EntityRenderer.isLocalVanished() then return false end
    local pos = localFightPosition()
    if pos and okPvp and PvpArea.canUseWeaponsAt then
        local ok, can = pcall(PvpArea.canUseWeaponsAt, pos)
        if ok and can == false then return false end
    end
    return EntityRenderer.getLocalEntityId() ~= nil
end

function SwordAura.setUse(desired)
    local s = state.sword
    desired = desired and true or false
    if s.useHeld == desired then return true end
    local okK, K = reqClient("KeybindController")
    if not (okK and K and type(K.setActionHeld) == "function") then
        s.lastErr = "KeybindController.setActionHeld 不可用"
        return false
    end
    local ok, err = pcall(K.setActionHeld, "useItem", desired)
    if not ok then s.lastErr = tostring(err); return false end
    s.useHeld = desired
    if desired and s.phase ~= "potion" then s.shieldRaises = s.shieldRaises + 1 end
    return true
end

function SwordAura.setSprint(desired)
    local s = state.sword
    desired = desired and true or false
    if s.sprintHeld == desired then return true end
    local okK, K = reqClient("KeybindController")
    if not (okK and K and type(K.setActionHeld) == "function") then return false end
    local ok, err = pcall(K.setActionHeld, "sprint", desired)
    if not ok then s.lastErr = tostring(err); return false end
    s.sprintHeld = desired
    return true
end

function SwordAura.setMoveVector(v)
    local s = state.sword
    if v and v.Magnitude > 0.01 then
        s.moving = true
        pcall(Movement.setTouchMoveInput, v)
    elseif s.moving then
        s.moving = false
        pcall(Movement.setTouchMoveInput, Vector2.zero)
    end
end

function SwordAura.stopMove()
    local s = state.sword
    if s.moving then
        s.moving = false
        pcall(Movement.setTouchMoveInput, Vector2.zero)
    end
end

function SwordAura.pause()
    local s = state.sword
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.stopMove()
    s.phase = "idle"
    s.jumpAt = 0
    s.fallAt = 0
    s.critShieldDropped = false
end

function SwordAura.pressAction(action)
    local okK, K = reqClient("KeybindController")
    if not (okK and K and type(K.pressAction_5) == "function") then return false end
    local ok, err = pcall(K.pressAction_5, action)
    if not ok then state.sword.lastErr = tostring(err) end
    return ok
end

function SwordAura.selectMainSlot(slot, t)
    local s = state.sword
    if not slot then return false end
    if acSelectedSlot() == slot then return true end
    if not acSelectSlot(slot, true) then
        s.lastErr = "切换主手槽位失败 slot=" .. tostring(slot)
        return false
    end
    if okAttack and AttackStrength and type(AttackStrength.resetAttackAndSwitchTickers) == "function" then
        pcall(AttackStrength.resetAttackAndSwitchTickers)
    end
    s.weaponChangedAt = t
    return true
end

function SwordAura.charge()
    if okAttack and AttackStrength and type(AttackStrength.getAttackStrengthScale) == "function" then
        local ok, v = pcall(AttackStrength.getAttackStrengthScale, 0.5)
        if ok and type(v) == "number" then return v end
    end
    return 1
end

function SwordAura.invMakeMove()
    if type(state.invMakeMove) == "function" then return state.invMakeMove end
    if state.invMakeMove == false then return nil end
    if not (okInv and Inventory.bringTotemToOffhand) then return nil end
    -- Delta 的 debug.getupvalue 只返回值，且 bringTotemToOffhand 的第 1 个 upvalue
    -- 可能是 nil；旧的“遇到 nil 就 break”的读法会直接失败。优先用执行器的
    -- getupvalues 拿整张表，里面唯一的函数 upvalue 就是 InventoryController.makeMove。
    if type(getupvalues) == "function" then
        local okU, ups = pcall(getupvalues, Inventory.bringTotemToOffhand)
        if okU and type(ups) == "table" then
            for _, v in pairs(ups) do
                if type(v) == "function" then
                    state.invMakeMove = v
                    return v
                end
            end
        end
    end
    for i = 1, 12 do
        local ok, a, b = pcall(debug.getupvalue, Inventory.bringTotemToOffhand, i)
        if not ok then break end
        local v = (type(a) == "string" and b ~= nil) and b or a
        if type(v) == "function" then state.invMakeMove = v; return v end
    end
    state.invMakeMove = false
    return nil
end

function SwordAura.invRules()
    local s = state.sword
    if s.invRules ~= nil then return s.invRules or nil end
    local ok, Rules = reqShared("InventoryRules")
    s.invRules = (ok and Rules) or false
    return s.invRules or nil
end

function SwordAura.invSwap(source, target)
    if not (source and target and okNet and Network.Fire) then return false end
    local rules = SwordAura.invRules()
    local makeMove = SwordAura.invMakeMove()
    if not (rules and type(rules.click) == "function" and makeMove) then return false end
    local okMove, moveId = pcall(makeMove, function(inv)
        rules.click(inv, source, "swap", target)
    end)
    if not okMove or not moveId then return false end
    local okFire, err = pcall(Network.Fire, "client_request_inventory_click", moveId, source, "swap", target)
    if not okFire then
        state.sword.lastErr = "inventory_click 失败: " .. tostring(err)
        return false
    end
    return true
end

function SwordAura.findAnySlot(ids)
    local hot = SwordAura.findHotbarByIds(ids)
    if hot then return hot end
    local back = SwordAura.findBackpackByIds(ids)
    if back then return back end
    return nil
end

function SwordAura.attackDelaySeconds()
    if okAttack and AttackStrength and type(AttackStrength.getAttackStrengthDelay) == "function" then
        local ok, ticks = pcall(AttackStrength.getAttackStrengthDelay)
        if ok and type(ticks) == "number" and ticks > 0 then
            return ticks / TICK_RATE
        end
    end
    local info = selectedItemInfo()
    local speed = info and tonumber(info.newerAttackSpeed) or 4
    if not speed or speed <= 0 then speed = 4 end
    return 1 / speed
end

-- v3.3 副手管理：盾牌和图腾都通过 client_request_inventory_click 直接在背包里
-- 和副手槽 41 互换，不切主手，所以不会重置剑的攻击蓄力。
function SwordAura.offhandUpdate(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    local off = SwordAura.offhandBase()
    s.offhandKind = off
    if not cfg.AutoShield then
        s.offhandReady = off == "shield"
        s.offhandReleaseBlocking = false
        return s.offhandReady
    end

    local pending = s.offhandSwap
    if pending then
        if (pending.want == "shield" and off == "shield")
            or (pending.want == "totem" and off == "totem_of_undying") then
            s.offhandSwap = nil
            s.offhandSwaps = (s.offhandSwaps or 0) + 1
            s.offhandLastSwapAt = t
            if CFG.Debug then
                logEvent("SwordAura：副手切换完成 → " .. tostring(pending.want))
            end
        elseif t >= (pending.untilAt or 0) then
            s.offhandSwap = nil
            s.offhandNextTryAt = t + 0.45
            s.lastErr = "副手切换等待服务端确认超时"
            logThrottled("sword_offhand_timeout", "SwordAura：副手切换等待超时", 5)
        else
            s.offhandReady = false
            return false
        end
    end

    off = SwordAura.offhandBase()
    s.offhandKind = off
    if s.refillPending then
        s.offhandReady = off == "shield"
        return s.offhandReady
    end
    local health = acLocalHealth() or 20
    local shieldSlot = SwordAura.findAnySlot({ "shield" })
    local totemSlot = SwordAura.findAnySlot({ "totem_of_undying" })
    local haveShield = (off == "shield") or (shieldSlot ~= nil)
    local haveTotem = (off == "totem_of_undying") or (totemSlot ~= nil)
    local disabled = t < (s.shieldDisabledUntil or 0)
    local low = health <= acNum(cfg.TotemHealth, 10)
    local restore = health >= acNum(cfg.ShieldRestoreHealth, 14)
    local wantTotem = false
    if cfg.AutoTotemSwap and haveTotem then
        if low or disabled or not haveShield then
            wantTotem = true
        elseif restore then
            wantTotem = false
        else
            wantTotem = off == "totem_of_undying"
        end
    end
    if not wantTotem and not haveShield and cfg.AutoTotemSwap and haveTotem then
        wantTotem = true
    end
    if wantTotem and not haveTotem then wantTotem = false end

    if wantTotem then
        if off == "totem_of_undying" then
            s.offhandReady = false
            s.offhandReleaseBlocking = false
            return false
        end
        if off == "shield" and (s.useHeld or (okMove and Movement.isUsingItem and Movement.isUsingItem())) then
            s.offhandReady = false
            s.offhandReleaseBlocking = true
            SwordAura.setUse(false)
            return false
        end
        s.offhandReleaseBlocking = false
        if not totemSlot then
            s.offhandReady = off == "shield"
            return s.offhandReady
        end
        if t < (s.offhandNextTryAt or 0) then
            s.offhandReady = off == "shield"
            return s.offhandReady
        end
        if SwordAura.invSwap(totemSlot, 41) then
            s.offhandSwap = {
                want = "totem", source = totemSlot, target = 41,
                untilAt = t + 0.7,
            }
            s.offhandReady = false
            if CFG.Debug then
                logEvent(string.format("SwordAura：盾牌 %s → 副手换图腾（槽 %d）",
                    tostring(off or "空"), totemSlot))
            end
        else
            s.offhandNextTryAt = t + 0.45
            s.lastErr = "副手换图腾失败"
        end
        s.offhandReady = false
        return false
    end

    s.offhandReleaseBlocking = false
    if off == "shield" then
        s.offhandReady = true
        return true
    end
    s.offhandReady = false
    if disabled or not haveShield or not shieldSlot then
        return false
    end
    if t < (s.offhandNextTryAt or 0) then
        return false
    end
    if SwordAura.invSwap(shieldSlot, 41) then
        s.offhandSwap = {
            want = "shield", source = shieldSlot, target = 41,
            untilAt = t + 0.7,
        }
        if CFG.Debug then
            logEvent(string.format("SwordAura：副手换盾（槽 %d）", shieldSlot))
        end
    else
        s.offhandNextTryAt = t + 0.45
        s.lastErr = "副手换盾失败"
    end
    return false
end

function SwordAura.freeHotbarSlot()
    local inv = getInventoryTable()
    if not inv then return nil end
    for slot = 1, 9 do
        if invStackCount(inv, slot) <= 0 then return slot end
    end
    return nil
end

function SwordAura.getEffects()
    local s = state.sword
    if s.ae == nil then
        local ok, mod = reqClient("ActiveEffects")
        s.ae = (ok and mod) or false
    end
    if not s.ae then return nil end
    if type(s.ae.getEffectLookup) ~= "function" then return nil end
    local ok, lookup = pcall(s.ae.getEffectLookup)
    if ok and type(lookup) == "table" then return lookup end
    return nil
end

function SwordAura.potionAvailability(kind)
    local def = SwordAura.Potions[kind]
    if not def then return nil end
    local hStrong = SwordAura.findHotbarByIds({ def.strong })
    local hNormal = SwordAura.findHotbarByIds({ def.normal })
    local bStrong = SwordAura.findBackpackByIds({ def.strong })
    local bNormal = SwordAura.findBackpackByIds({ def.normal })
    local bestAmp = (hStrong or bStrong) and 1 or ((hNormal or bNormal) and 0 or nil)
    local hotSlot = hStrong or hNormal
    local hotAmp = hStrong and 1 or (hNormal and 0 or nil)
    local hotId = hStrong and def.strong or (hNormal and def.normal or nil)
    local needRefill = bestAmp ~= nil and (hotSlot == nil or (hotAmp or 0) < bestAmp)
    return bestAmp, hotSlot, hotId, hotAmp, needRefill
end

function SwordAura.buffNeedsUse(kind, bestAmp)
    local def = SwordAura.Potions[kind]
    if not def or bestAmp == nil then return false end
    local effects = SwordAura.getEffects()
    local e = effects and effects[def.effect]
    local refresh = acNum(CFG.SwordAura.PotionRefreshTicks, 200)
    if not e then return true end
    local amp = tonumber(e.amplifier) or 0
    local dur = tonumber(e.durationTicks) or 0
    if dur <= refresh then return true end
    if bestAmp > amp then return true end
    return false
end

function SwordAura.tryRefillPotion(kind, t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.RefillPotions then return false end
    local def = SwordAura.Potions[kind]
    if not def then return false end
    local pending = s.refillPending
    if pending then
        local slot = SwordAura.findHotbarByIds({ pending.itemId })
        if slot then
            s.refillPending = nil
            s.refillSuccess = s.refillSuccess + 1
            logEvent("SwordAura：药水补货成功 " .. tostring(pending.itemId) .. " 槽 " .. tostring(slot))
            return true
        end
        if t >= (pending.untilAt or 0) then
            s.refillPending = nil
            s.refillNextAt = t + 0.5
            logThrottled("sword_refill_timeout", "SwordAura：等待药水补货超时", 5)
        end
        return false
    end
    if s.offhandSwap then return false end
    if t < (s.refillNextAt or 0) then return false end
    s.refillNextAt = t + 0.4
    local source = SwordAura.findBackpackByIds({ def.strong })
    local itemId = def.strong
    if not source then
        source = SwordAura.findBackpackByIds({ def.normal })
        itemId = def.normal
    end
    if not source then return false end
    local target = SwordAura.freeHotbarSlot()
    if not target then return false end
    if SwordAura.invSwap(source, target) then
        s.refillPending = {
            kind = kind, itemId = itemId, source = source, target = target,
            untilAt = t + 0.8,
        }
        s.refillAttempts = s.refillAttempts + 1
        logEvent(string.format("SwordAura：补货 %s 背包槽 %d → 快捷栏槽 %d",
            tostring(itemId), source, target))
    end
    return false
end

function SwordAura.tickRefill(t)
    local s = state.sword
    local pending = s.refillPending
    if not pending then return end
    local slot = SwordAura.findHotbarByIds({ pending.itemId })
    if slot then
        s.refillPending = nil
        s.refillSuccess = (s.refillSuccess or 0) + 1
        logEvent("SwordAura：补货完成 " .. tostring(pending.itemId) .. " 槽 " .. tostring(slot))
    elseif t >= (pending.untilAt or 0) then
        s.refillPending = nil
        s.refillNextAt = t + 0.5
        logThrottled("sword_refill_timeout", "SwordAura：等待补货超时", 5)
    end
end

function SwordAura.startPotion(kind, slot, itemId, t)
    local s = state.sword
    if not slot then return false end
    s.potionTask = {
        kind = kind, slot = slot, itemId = itemId, step = "release",
        stepAt = t, restoreSlot = SwordAura.bestSwordSlot() or acSelectedSlot(),
        aimMode = "down",
        prevYaw = okCamera and Camera and Camera.getYaw and select(2, pcall(Camera.getYaw)) or nil,
        prevPitch = okCamera and Camera and Camera.getPitch and select(2, pcall(Camera.getPitch)) or nil,
    }
    s.lastPotionAt = t
    s.potionTries = s.potionTries + 1
    s.lastPotionErr = nil
    s.potionUsedAt = s.potionUsedAt or {}
    s.potionUsedAt[kind] = t
    if s.refillPending and s.refillPending.itemId == itemId then
        s.refillPending = nil
    end
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.stopMove()
    s.phase = "potion"
    s.jumpAt = 0
    s.fallAt = 0
    s.critShieldDropped = false
    return true
end

function SwordAura.finishPotion(t, errText)
    local s = state.sword
    local task = s.potionTask
    if not task then return end
    if errText then
        s.lastPotionErr = errText
        s.lastErr = "道具: " .. tostring(errText)
        logThrottled("sword_potion_err", "SwordAura 道具失败: " .. tostring(errText), 5)
    end
    local slot = task.restoreSlot
    if not slot then slot = SwordAura.bestSwordSlot() end
    if slot then SwordAura.selectMainSlot(slot, t) end
    if lookSetter and task.prevYaw ~= nil and task.prevPitch ~= nil then
        pcall(lookSetter, task.prevYaw, task.prevPitch)
    end
    s.potionTask = nil
    s.phase = "idle"
    if task.kind == "pearl" then
        s.lastPearlAt = t
    elseif task.kind == "water" or task.kind == "bucketFill" then
        s.lastWaterAt = t
    else
        s.lastPotionAt = t
    end
end

function SwordAura.tickPotionTask(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    local task = s.potionTask
    if not task then return end
    if task.step == "release" then
        SwordAura.setUse(false)
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        if Movement.isUsingItem() then
            if t - (task.stepAt or t) > 0.5 then
                SwordAura.finishPotion(t, "等待收盾超时")
            end
            return
        end
        if t < (task.stepAt or 0) then return end
        if acSelectedSlot() ~= task.slot then
            if not acSelectSlot(task.slot, true) then
                SwordAura.finishPotion(t, "切换药水失败")
                return
            end
            if okAttack and AttackStrength and type(AttackStrength.resetAttackAndSwitchTickers) == "function" then
                pcall(AttackStrength.resetAttackAndSwitchTickers)
            end
        end
        task.step = "aim"
        task.stepAt = t + 0.10
        return
    elseif task.step == "aim" then
        if t < (task.stepAt or 0) then return end
        if acSelectedSlot() ~= task.slot then
            if not acSelectSlot(task.slot, true) then
                SwordAura.finishPotion(t, "切换药水失败")
                return
            end
        end
        local pos = localFightPosition()
        if task.kind == "pearl" and task.aimTargetId and pos then
            local target = EntityRenderer.getEntityView(task.aimTargetId)
            if not target or not targetAllowed(target, pos) then
                SwordAura.finishPotion(t, "珍珠目标已消失")
                return
            end
            local d = (target.position - pos).Magnitude
            if d < acNum(cfg.PearlMinRange, 5.5)
                or d > acNum(cfg.PearlMaxRange, 28.0) + 6 then
                SwordAura.finishPotion(t, "珍珠目标距离变化")
                return
            end
            local okEye, eye = pcall(Movement.getEyePosition_5)
            if not okEye or typeof(eye) ~= "Vector3" then
                SwordAura.finishPotion(t, "读不到眼睛位置")
                return
            end
            local vel = SwordAura.getViewVelocity(target, t)
            local newAim, _, _, newFlight = SwordAura.pearlAimPoint(eye, target.position, vel, task.aimLeadTime or 0.12)
            if not newAim then
                SwordAura.finishPotion(t, "没有可行的珍珠弹道")
                return
            end
            task.aimPos = newAim
            task.pearlFlight = newFlight
        end
        local okAim, aimed = false, false
        if task.aimMode == "point" and task.aimPos then
            okAim, aimed = pcall(SwordAura.aimAtPoint, task.aimPos, false)
        elseif pos and Mace and type(Mace.aimAtPosition) == "function" then
            okAim, aimed = pcall(Mace.aimAtPosition, pos, -math.pi / 2)
        end
        if not (okAim and aimed) then
            SwordAura.finishPotion(t, "投掷物瞄准备失败")
            return
        end
        -- 相机低头和按 use 之间隔一点时间，确保游戏下一帧读到的是向下视角。
        task.step = "use"
        -- 水桶放置/收回对镜头落点更敏感，给镜头多一点平滑时间，减少水落到旁边格。
        task.stepAt = t + (((task.kind == "water" or task.kind == "bucketFill") and 0.22) or 0.08)
        return
    elseif task.step == "use" then
        if t < (task.stepAt or 0) then return end
        if acSelectedSlot() ~= task.slot then
            if not acSelectSlot(task.slot, true) then
                SwordAura.finishPotion(t, "切换药水失败")
                return
            end
        end
        -- 用游戏自己的 ItemUseController 走 useItem 动作：它会选槽、predictShot、
        -- 发 client_request_item_throw，比手搓 item_throw 多出 shot_view，药水才会生效。
        if not SwordAura.setUse(true) then
            SwordAura.finishPotion(t, "按下 useItem 失败")
            return
        end
        if task.kind == "water" then
            s.waterUses = (s.waterUses or 0) + 1
            logEvent("SwordAura：倒水冲蜘蛛网 source=" .. tostring(task.waterCell))
            s.waterPickupCell = task.waterCell
            s.waterPickupUntil = t + 20
            s.waterPickupAttemptAt = t + 0.15
            s.waterRecoverUntil = t + 3.0
            s.waterSourceMissingAt = nil
            s.waterWaitLogged = false
            s.waterOverlapCell = nil
            s.waterOverlapSince = 0
            s.waterStepTarget = nil
            s.waterStepSince = 0
            s.waterStepGaveUpUntil = 0
        elseif task.kind == "bucketFill" then
            s.waterFills = (s.waterFills or 0) + 1
            logEvent("SwordAura：收回水源，水桶已补回")
        elseif task.kind == "pearl" then
            s.pearlThrows = (s.pearlThrows or 0) + 1
            s.lastPearlAt = t
            s.pearlInFlight = {
                targetId = task.aimTargetId,
                at = t,
                maxUntil = t + math.max(0.7, ((tonumber(task.pearlFlight) or 0) / TICK_RATE) + 1.0),
            }
            logEvent("SwordAura：丢出末影珍珠")
        else
            s.potionThrows = s.potionThrows + 1
        end
        if task.kind == "strength" then
            s.strengthUses = s.strengthUses + 1
        elseif task.kind == "speed" then
            s.speedUses = s.speedUses + 1
        end
        s.lastPotionId = task.itemId
        s.lastPotionErr = nil
        if task.kind == "strength" or task.kind == "speed" then
            logEvent("SwordAura：丢出 " .. tostring(task.kind) .. " 药水 " .. tostring(task.itemId))
        end
        task.step = "throwWait"
        task.stepAt = t + 0.12
        return
    elseif task.step == "throwWait" then
        if t < (task.stepAt or 0) then return end
        SwordAura.setUse(false)
        task.step = "restore"
        task.stepAt = t + 0.06
        return
    elseif task.step == "restore" then
        if t < (task.stepAt or 0) then return end
        SwordAura.finishPotion(t, nil)
        return
    end
    SwordAura.finishPotion(t, "未知药水状态")
end

function SwordAura.maybeStartPotion(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.AutoPotion or s.potionTask then return false end
    if s.setupActive then return false end
    if state.autoEat.active then return false end
    if not (okMove and Movement.isOnGround and Movement.isOnGround()) then return false end
    if t - (s.lastPotionAt or -10) < acNum(cfg.PotionDelay, 1.0) then return false end
    if not s.targetId then return false end
    if (s.dist or 0) > acNum(cfg.PotionRange, 24.0) then return false end
    for _, kind in ipairs({ "strength", "speed" }) do
        local bestAmp, hotSlot, hotId, hotAmp, needRefill = SwordAura.potionAvailability(kind)
        local recent = t - ((s.potionUsedAt and s.potionUsedAt[kind]) or -100)
        if bestAmp ~= nil and recent >= 5.0 and SwordAura.buffNeedsUse(kind, bestAmp) then
            if needRefill then
                SwordAura.tryRefillPotion(kind, t)
                return false
            end
            if hotSlot then
                SwordAura.startPotion(kind, hotSlot, hotId, t)
                return true
            end
        end
    end
    return false
end

function SwordAura.wantsGapple(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.AutoGapple then return false end
    if state.autoEat.active then return false end
    if t < (state.autoEat.nextAt or 0) then return false end
    if s.potionTask or s.setupActive or (s.phase or "idle") ~= "idle" then return false end
    local health = acLocalHealth()
    if not health or health <= 0 then return false end
    if health >= acNum(CFG.AutoGapple.HealthThreshold, 15) then return false end
    if not autoFindAppleSlot() then return false end
    if okMove and Movement.isOnGround and not Movement.isOnGround() then return false end
    -- 与 AutoGapple 入口的“安全进食距离”保持一致，避免它不启动而 SwordAura 一直让位。
    local safe = acNum(cfg.EatSafeRange, 6.0)
    local force = acNum(cfg.EatForceHealth, 6.0)
    local forceActive = force > 0 and health <= force
    if safe > 0 and s.targetId and (s.dist or 0) <= safe and not forceActive then
        return false
    end
    return SwordAura.envReady()
end

function SwordAura.shieldHotbarSlot()
    local slot = SwordAura.findHotbarByIds({ "shield" })
    return slot
end

function SwordAura.ensureOffhandShield(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.AutoShield then
        s.setupActive = false
        s.offhandReady = false
        s.setup = "disabled"
        return false
    end
    if SwordAura.offhandBase() == "shield" then
        if not s.offhandReady then
            logEvent("SwordAura：副手盾牌就绪")
        end
        s.offhandReady = true
        s.allowTotem = false
        s.setup = "done"
        s.setupActive = false
        if s.setupSwordSlot and acSelectedSlot() ~= s.setupSwordSlot then
            local slot = SwordAura.bestSwordSlot() or s.setupSwordSlot
            if slot then SwordAura.selectMainSlot(slot, t) end
        end
        return true
    end
    s.offhandReady = false
    local hot = SwordAura.shieldHotbarSlot()
    local back = SwordAura.findBackpackByIds({ "shield" })
    if not hot and not back then
        s.allowTotem = true
        if s.setup ~= "failed" then
            s.setup = "failed"
            s.setupActive = false
            s.setupRetryAt = t + 3.0
            s.lastErr = "快捷栏/背包里没有盾牌"
            logThrottled("sword_no_shield", "SwordAura：没有可用盾牌，自动图腾恢复", 10)
        end
        return false
    end
    s.allowTotem = false
    if s.setup == "failed" then
        if t < (s.setupRetryAt or 0) then return false end
        s.setup = "none"
        s.setupTries = 0
    end
    if s.setup == "none" then
        s.setupSwordSlot = SwordAura.bestSwordSlot() or acSelectedSlot()
        s.setupTries = 0
        s.setupActive = true
        if hot then
            if acSelectedSlot() ~= hot then
                if not acSelectSlot(hot, true) then
                    s.setup = "failed"
                    s.setupRetryAt = t + 2.0
                    s.setupActive = false
                    s.lastErr = "选择盾牌失败"
                    return false
                end
            end
            s.setup = "select"
            s.setupAt = t
            return false
        end
        if back then
            local target = SwordAura.freeHotbarSlot()
            if target and SwordAura.invSwap(back, target) then
                s.setup = "refill"
                s.setupAt = t
                logEvent(string.format("SwordAura：盾牌 背包槽 %d → 快捷栏槽 %d", back, target))
            else
                s.setup = "failed"
                s.setupRetryAt = t + 2.0
                s.setupActive = false
                s.lastErr = "盾牌补到快捷栏失败"
            end
        end
        return false
    end
    if s.setup == "refill" then
        if hot then
            s.setup = "none"
        elseif t - (s.setupAt or t) > 0.8 then
            s.setup = "failed"
            s.setupRetryAt = t + 2.0
            s.setupActive = false
            s.lastErr = "等待盾牌补货超时"
        end
        return false
    end
    if s.setup == "select" then
        if not hot then
            s.setup = "failed"
            s.setupRetryAt = t + 2.0
            s.setupActive = false
            s.lastErr = "盾牌不在快捷栏"
            return false
        end
        if acSelectedSlot() ~= hot then
            if not acSelectSlot(hot, true) then
                s.setup = "failed"
                s.setupRetryAt = t + 1.0
                s.setupActive = false
                s.lastErr = "选择盾牌失败"
                return false
            end
            s.setupAt = t
            return false
        end
        if t - (s.setupAt or t) < 1 / math.max(1, TICK_RATE) * 2 then
            return false
        end
        if SwordAura.pressAction("swapHands") then
            s.setupTries = s.setupTries + 1
            s.setup = "swap"
            s.setupAt = t
        else
            s.setup = "failed"
            s.setupRetryAt = t + 1.0
            s.setupActive = false
            s.lastErr = "swapHands 不可用"
        end
        return false
    end
    if s.setup == "swap" then
        if SwordAura.offhandBase() == "shield" then
            s.offhandReady = true
            s.setup = "done"
            s.setupActive = false
            local slot = SwordAura.bestSwordSlot() or s.setupSwordSlot
            if slot then SwordAura.selectMainSlot(slot, t) end
            logEvent("SwordAura：盾牌已换到副手")
            return true
        end
        if t - (s.setupAt or t) > 0.6 then
            if (s.setupTries or 0) >= 4 then
                s.setup = "failed"
                s.setupRetryAt = t + 2.5
                s.setupActive = false
                s.lastErr = "副手换盾超时"
                local slot = SwordAura.bestSwordSlot() or s.setupSwordSlot
                if slot then SwordAura.selectMainSlot(slot, t) end
            else
                s.setup = "select"
                s.setupAt = t
            end
        end
        return false
    end
    return false
end

function SwordAura.axeMode(t)
    local s = state.sword
    if not CFG.SwordAura.AxeBreakShield then return false end
    if t >= (s.axeUntil or 0) then return false end
    if s.axeTargetId ~= s.targetId then return false end
    return true
end

function SwordAura.cellHasCobweb(cell)
    if not (okBlockPlacement and cell) then return false end
    local ok, model = pcall(BlockPlacement.getPlacedBlockAt, cell)
    if ok and model then
        local okId, id = pcall(BlockPlacement.getBlockItemId, model)
        return okId and id == "cobweb"
    end
    return false
end

function SwordAura.webKey(cell)
    return tostring(cell.X) .. "," .. tostring(cell.Y) .. "," .. tostring(cell.Z)
end

function SwordAura.refreshWebMap(t, pos)
    local s = state.sword
    if not pos then return end
    local moved = s.webMapCenter and (pos - s.webMapCenter).Magnitude > 0.75
    if not moved and type(s.webMap) == "table" and t - (s.webMapAt or -10) < 0.08 then
        return
    end
    local map = {}
    local ix = math.floor(pos.X)
    local iy = math.floor(pos.Y + 0.1)
    local iz = math.floor(pos.Z)
    local x0, x1 = ix - 2, ix + 2
    local z0, z1 = iz - 2, iz + 2
    for x = x0, x1 do
        for z = z0, z1 do
            for dy = 0, 1 do
                local cell = Vector3.new(x, iy + dy, z)
                if SwordAura.cellHasCobweb(cell) then
                    map[SwordAura.webKey(cell)] = true
                end
            end
        end
    end
    s.webMap = map
    s.webMapAt = t
    s.webMapCenter = pos
    s.webMapBounds = { x0 = x0, x1 = x1, y0 = iy, y1 = iy + 1, z0 = z0, z1 = z1 }
end

function SwordAura.mapHasCobweb(cell)
    local s = state.sword
    local b = s.webMapBounds
    if b and type(s.webMap) == "table"
        and cell.X >= b.x0 and cell.X <= b.x1
        and cell.Y >= b.y0 and cell.Y <= b.y1
        and cell.Z >= b.z0 and cell.Z <= b.z1 then
        return s.webMap[SwordAura.webKey(cell)] == true
    end
    return SwordAura.cellHasCobweb(cell)
end

function SwordAura.webOverlapsAt(point)
    if not point then return false end
    local half = (okPhysics and Physics.PLAYER_WIDTH and Physics.PLAYER_WIDTH * 0.5) or 0.3
    if half < 0.2 then half = 0.3 end
    local x0, x1 = math.floor(point.X - half), math.floor(point.X + half)
    local z0, z1 = math.floor(point.Z - half), math.floor(point.Z + half)
    local y0 = math.floor(point.Y + 0.1)
    for x = x0, x1 do
        for z = z0, z1 do
            for dy = 0, 1 do
                if SwordAura.mapHasCobweb(Vector3.new(x, y0 + dy, z)) then return true end
            end
        end
    end
    return false
end

function SwordAura.pathHitsCobweb(pos, dir, maxDist)
    local d = maxDist or 1.6
    for _, step in ipairs({ 0.35, 0.65, 0.95, 1.25 }) do
        if step <= d and SwordAura.webOverlapsAt(pos + dir * step) then return true end
    end
    if d > 1.25 and SwordAura.webOverlapsAt(pos + dir * d) then return true end
    return false
end

function SwordAura.rotateDir(dir, angle)
    local c, s = math.cos(angle), math.sin(angle)
    return Vector3.new(dir.X * c + dir.Z * s, 0, -dir.X * s + dir.Z * c)
end

function SwordAura.avoidCobwebDirection(pos, desired, side)
    if desired.Magnitude < 0.01 then return desired, false, side end
    local dir = desired.Unit
    if not SwordAura.pathHitsCobweb(pos, dir, 1.6) then
        return desired, false, side
    end
    local sign = (side or 1) >= 0 and 1 or -1
    local order = {}
    for _, mag in ipairs({ 30, 60, 90, 120, 150 }) do
        order[#order + 1] = { mag * sign, sign }
        order[#order + 1] = { -mag * sign, -sign }
    end
    order[#order + 1] = { 180, sign }
    for _, item in ipairs(order) do
        local cand = SwordAura.rotateDir(dir, math.rad(item[1]))
        if not SwordAura.pathHitsCobweb(pos, cand, 1.6) then
            return cand, true, item[2]
        end
    end
    -- 被密集蜘蛛网包围时，不要原地卡死；至少朝 0.75 格内没网的方向挪一步。
    for _, item in ipairs(order) do
        local cand = SwordAura.rotateDir(dir, math.rad(item[1]))
        if not SwordAura.pathHitsCobweb(pos, cand, 0.75) then
            return cand, true, item[2]
        end
    end
    return Vector3.zero, true, sign
end

function SwordAura.applyMovement(t, cand, cfg)
    local s = state.sword
    if not cfg.Move then
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        return
    end
    if state.autoEat.active or s.potionTask or s.setupActive then
        -- setup 期间仍然允许追人，但先别举盾。
    end
    local pos = localFightPosition()
    if not pos then SwordAura.stopMove(); return end
    local targetPos = cand.view.position
    local dx = targetPos.X - pos.X
    local dz = targetPos.Z - pos.Z
    local flat = math.sqrt(dx * dx + dz * dz)
    if flat < 1e-3 then
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        return
    end
    local radial = Vector3.new(dx / flat, 0, dz / flat)
    local tangent = Vector3.new(-radial.Z, 0, radial.X) * s.strafeDir
    local airPhase = s.phase == "critJump" or s.phase == "critFall" or s.phase == "direct"
    local entry = s.entry or flat
    local desired
    if airPhase then
        if cfg.AutoStrafe then
            desired = tangent
        else
            desired = Vector3.zero
        end
    elseif entry > (cfg.AttackRange or 3.0) - 0.2 then
        desired = radial * 0.85 + (cfg.AutoStrafe and tangent * 0.45 or Vector3.zero)
    elseif entry < 1.7 then
        desired = -radial * 0.4 + (cfg.AutoStrafe and tangent * 0.9 or Vector3.zero)
    else
        desired = cfg.AutoStrafe and tangent or Vector3.zero
    end
    if not airPhase then
        SwordAura.refreshWebMap(t, pos)
    end
    if not airPhase and desired.Magnitude > 0.01 then
        local avoided, blocked, usedSide = SwordAura.avoidCobwebDirection(pos, desired, s.webAvoidSide or 1)
        if usedSide and usedSide ~= (s.webAvoidSide or 1) then
            s.webAvoidSide = usedSide
        end
        if blocked then
            if not s.avoidingWeb and CFG.Debug then
                logThrottled("sword_web_avoid", "SwordAura：前方有蜘蛛网，绕行", 1.0)
            end
            s.avoidingWeb = true
            desired = avoided
        elseif s.avoidingWeb then
            s.avoidingWeb = false
        end
    elseif airPhase and s.avoidingWeb then
        s.avoidingWeb = false
    end
    if cfg.AutoStrafe and not s.avoidingWeb and t >= (s.strafeAt or 0) then
        s.strafeAt = t + math.max(0.05, acNum(cfg.StrafeInterval, 0.35))
        s.strafeDir = -(s.strafeDir or 1)
    end
    if desired.Magnitude < 0.01 then
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        return
    end
    desired = desired.Unit
    local yaw = s.facingYaw
    if yaw == nil then
        local okLook, look = pcall(Movement.getLookVector)
        if okLook and typeof(look) == "Vector3" then
            yaw = math.atan2(-look.X, -look.Z)
        else
            yaw = 0
        end
    end
    local fwd = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
    local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
    local forward = math.clamp(desired:Dot(fwd), -1, 1)
    local strafe = math.clamp(desired:Dot(right), -1, 1)
    if airPhase then
        forward = 0
        strafe = strafe >= 0 and 1 or -1
        if not cfg.AutoStrafe then strafe = 0 end
    end
    SwordAura.setMoveVector(Vector2.new(strafe, forward))
    SwordAura.setSprint(forward >= 0.8 and not airPhase)
end

function SwordAura.tickAttack(t, cand, cfg)
    local s = state.sword
    local axeMode = SwordAura.axeMode(t)
    local kind = SwordAura.selectedKind()
    local weaponOk = (axeMode and kind == "axe") or ((not axeMode) and kind == "sword")
    if not weaponOk then
        s.phase = "idle"
        s.jumpAt = 0
        s.fallAt = 0
        return
    end
    local entry = cand.entry
    local inRange = entry ~= nil and entry <= acNum(cfg.AttackRange, 3.0) and not s.targetBlocked
    local minCharge = acNum(cfg.MinCharge, 0.95)
    local charge = s.charge or 0
    local canStart = inRange and charge >= minCharge
    local onGround = true
    if okMove and Movement.isOnGround then
        onGround = Movement.isOnGround() ~= false
    end
    local vy = 0
    if okMove and Movement.getVelocity then
        local okV, v = pcall(Movement.getVelocity)
        if okV and typeof(v) == "Vector3" then vy = v.Y end
    end
    local fall = 0
    if okMove and Movement.getFallDistance then
        local okF, f = pcall(Movement.getFallDistance)
        if okF and type(f) == "number" then fall = f end
    end

    if s.phase == "critJump" or s.phase == "critFall" or s.phase == "direct" then
        if s.phaseTargetId ~= cand.view.id then
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
        end
    end

    if s.phase == "critJump" then
        if not inRange then
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
            return
        end
        if onGround then
            if t - (s.jumpAt or 0) > 0.12 then
                if s.useHeld and not s.critShieldDropped then
                    s.critShieldDropped = true
                    SwordAura.setUse(false)
                    s.jumpRetryAt = t + 0.06
                    return
                end
                if not Movement.isUsingItem() and t >= (s.jumpRetryAt or 0) then
                    if SwordAura.pressAction("jump") then
                        s.jumps = s.jumps + 1
                        s.jumpAt = t
                        s.jumpRetryAt = t + 0.25
                    end
                    return
                end
                if t - (s.critStartAt or t) > 0.75 then
                    s.phase = "direct"
                    s.phaseAt = t
                    s.critShieldDropped = true
                    SwordAura.setUse(false)
                end
            end
            return
        end
        local falling = vy <= 0 and fall >= acNum(cfg.CritFall, 0.08)
        if falling then
            -- 提前把副手盾放掉：利用下落/蓄力最后几十毫秒清掉 useItem 状态，
            -- 这样满蓄力、下落、收盾三件事能同时到位，不需要每次再白等一帧。
            if not s.critShieldDropped then
                s.critShieldDropped = true
                SwordAura.setUse(false)
            end
            if not s.fallAt or s.fallAt <= 0 then s.fallAt = t end
            if charge >= minCharge and t - s.fallAt >= 0.05 then
                s.phase = "critFall"
                s.phaseAt = t
                s.critShieldDropped = true
                SwordAura.setUse(false)
                return
            end
        elseif s.fallAt and s.fallAt > 0 then
            s.fallAt = 0
        end
        if t - (s.critStartAt or t) > 1.4 then
            s.phase = "direct"
            s.phaseAt = t
            s.critShieldDropped = true
            SwordAura.setUse(false)
        end
        return
    end

    if s.phase == "critFall" or s.phase == "direct" then
        if s.phase == "critFall" then
            if onGround then
                s.phase = "idle"
                s.jumpAt = 0
                s.fallAt = 0
                return
            end
            if not inRange then
                s.phase = "idle"
                s.jumpAt = 0
                s.fallAt = 0
                return
            end
        end
        if Movement.isUsingItem() then
            if s.useHeld then SwordAura.setUse(false) end
            if t - (s.phaseAt or t) > 0.5 then
                s.phase = "idle"
                s.jumpAt = 0
                s.fallAt = 0
            end
            return
        end
        if not inRange or charge < minCharge then
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
            return
        end
        local okFire = fireTarget(cand, t, true)
        if okFire then
            s.attacks = s.attacks + 1
            s.lastAttackAt = t
            s.lastAttackTarget = cand.view.id
            s.lockId = cand.view.id
            s.lockUntil = t + 4.0
            s.lastAttackFall = fall
            s.lastAttackAir = not onGround
            s.attackChargeAtFire = charge
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
            s.critShieldDropped = false
            s.edgeWaitSince = nil
            if okMove and Movement.applyAttackSlowdown then
                pcall(Movement.applyAttackSlowdown)
            end
            if CFG.Debug then
                logEvent(string.format("SwordAura：攻击 %s entry=%.2f charge=%.2f air=%s fall=%.2f axe=%s",
                    tostring(cand.view.name or cand.view.id), entry or -1, charge,
                    tostring(not onGround), fall, tostring(axeMode)))
            end
        elseif t - (s.phaseAt or t) > 0.4 then
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
        end
        return
    end

    -- idle：决定起跳暴击 / 直接出手 / 等蓄力
    if cfg.Crit then
        if onGround then
            local delaySec = SwordAura.attackDelaySeconds()
            local remaining = math.max(0, (1 - charge) * delaySec)
            local preJumpLead = acNum(cfg.PreJumpLead, 0.38)
            local preJump = preJumpLead > 0 and remaining <= preJumpLead
            local jumpStart = canStart or (inRange and preJump)
            if jumpStart then
                if entry <= acNum(cfg.AttackRange, 3.0) - acNum(cfg.PreJumpMargin, 0.25) then
                    if SwordAura.pressAction("jump") then
                        s.jumps = s.jumps + 1
                        s.phase = "critJump"
                        s.phaseTargetId = cand.view.id
                        s.critStartAt = t
                        s.jumpAt = t
                        s.jumpRetryAt = t + 0.25
                        s.fallAt = 0
                        s.critShieldDropped = false
                        s.edgeWaitSince = nil
                        s.preJumpAt = t
                    end
                elseif canStart then
                    if not s.edgeWaitSince then s.edgeWaitSince = t end
                    if t - s.edgeWaitSince > 0.35 then
                        s.phase = "direct"
                        s.phaseAt = t
                        s.phaseTargetId = cand.view.id
                        s.critShieldDropped = true
                        SwordAura.setUse(false)
                    end
                end
            else
                s.edgeWaitSince = nil
            end
        else
            -- 被打飞/已经在空中：等下落时直接打（也是暴击）
            if vy <= 0 and fall >= acNum(cfg.CritFall, 0.08) and canStart then
                s.phase = "direct"
                s.phaseAt = t
                s.phaseTargetId = cand.view.id
                s.critShieldDropped = true
                SwordAura.setUse(false)
            end
        end
    elseif canStart then
        s.phase = "direct"
        s.phaseAt = t
        s.phaseTargetId = cand.view.id
        s.critShieldDropped = true
        SwordAura.setUse(false)
    end
end

function SwordAura.faceTarget(cand)
    if not (lookSetter and okMove) then return end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return end
    local want = cand.hitPoint - eye
    if want.Magnitude < 1e-4 then return end
    local yaw = math.atan2(-want.X, -want.Z)
    local pitch = math.atan2(want.Y, math.sqrt(want.X * want.X + want.Z * want.Z))
    pcall(lookSetter, yaw, pitch)
    state.sword.facingYaw = yaw
end

function SwordAura.aimAtPoint(point, keepYaw)
    if not (lookSetter and okMove and typeof(point) == "Vector3") then return false end
    local s = state.sword
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local want = point - eye
    if want.Magnitude < 1e-4 then return false end
    local horizontal = math.sqrt(want.X * want.X + want.Z * want.Z)
    local yaw
    if keepYaw then
        yaw = s.facingYaw
        if yaw == nil and okCamera and Camera and Camera.getYaw then
            local okY, cur = pcall(Camera.getYaw)
            if okY and type(cur) == "number" then yaw = cur end
        end
    end
    if yaw == nil then
        yaw = horizontal > 1e-4 and math.atan2(-want.X, -want.Z) or 0
    end
    local pitch = math.atan2(want.Y, math.max(horizontal, 1e-4))
    pcall(lookSetter, yaw, pitch)
    s.facingYaw = yaw
    return true
end

function SwordAura.trackVelocities(t)
    local s = state.sword
    local tracks = s.velTracks
    if type(tracks) ~= "table" then
        tracks = {}
        s.velTracks = tracks
    end
    local seen = {}
    for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
        local id = v.id
        if id ~= nil then
            seen[id] = true
            local pos = v.targetPosition or v.position
            local tick = v.targetUpdateTick
            local tr = tracks[id]
            if tr then
                if tick ~= nil and tr.tick ~= nil and tick ~= tr.tick and pos and tr.pos then
                    local dt = (tick - tr.tick) / TICK_RATE
                    if dt > 0.001 and dt < 0.5 then
                        local vel = (pos - tr.pos) / dt
                        if vel.Magnitude > 80 then vel = Vector3.zero end
                        if tr.vel then
                            tr.vel = tr.vel * 0.55 + vel * 0.45
                        else
                            tr.vel = vel
                        end
                        tr.updatedAt = t
                        tr.samples = (tr.samples or 0) + 1
                    end
                elseif tick == nil and tr.t ~= nil and tr.pos and pos then
                    local dt = t - tr.t
                    if dt > 0.04 then
                        local vel = (pos - tr.pos) / dt
                        if vel.Magnitude > 80 then vel = Vector3.zero end
                        if tr.vel then
                            tr.vel = tr.vel * 0.55 + vel * 0.45
                        else
                            tr.vel = vel
                        end
                        tr.updatedAt = t
                        tr.samples = (tr.samples or 0) + 1
                    end
                end
                if tr.vel and tr.updatedAt and t - tr.updatedAt > 0.35 then
                    tr.vel = tr.vel * 0.8
                end
            else
                tr = { pos = pos, tick = tick, t = t, vel = Vector3.zero, samples = 0 }
            end
            if pos ~= nil then tr.pos = pos end
            if tick ~= nil then tr.tick = tick end
            tr.t = t
            tracks[id] = tr
        end
    end
    for id in pairs(tracks) do
        if not seen[id] then tracks[id] = nil end
    end
end

function SwordAura.getViewVelocity(view, t)
    local s = state.sword
    local tr = view and s.velTracks and s.velTracks[view.id]
    if tr and tr.vel then return tr.vel end
    return Vector3.zero
end

function SwordAura.updateTargetView(t, view, prevId)
    local s = state.sword
    s.targetView = view
    s.targetPos = view.position
    s.targetPosAt = t
    s.targetVel = SwordAura.getViewVelocity(view, t)
    return s.targetVel or Vector3.zero
end

function SwordAura.isViewWebbed(view)
    if not (okBlockPlacement and view and view.position) then return false end
    local pos = view.position
    local half = (okPhysics and Physics.PLAYER_WIDTH and Physics.PLAYER_WIDTH * 0.5) or 0.3
    if half < 0.2 then half = 0.3 end
    local x0, x1 = math.floor(pos.X - half), math.floor(pos.X + half)
    local z0, z1 = math.floor(pos.Z - half), math.floor(pos.Z + half)
    local y0 = math.floor(pos.Y)
    for x = x0, x1 do
        for z = z0, z1 do
            for dy = 0, 1 do
                if SwordAura.mapHasCobweb(Vector3.new(x, y0 + dy, z)) then return true end
            end
        end
    end
    return false
end

function SwordAura.findTargetInternal(t, range)
    local s = state.sword
    local base = findTarget(t, range)
    local myPos = localFightPosition()
    if not myPos then return base end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return base end
    local okLook, look = pcall(Movement.getLookVector)
    if not okLook or typeof(look) ~= "Vector3" then look = nil end
    local function candidateFor(view, allowWeb, rangeOverride)
        if not view then return nil end
        if not targetAllowed(view, myPos) then return nil end
        local lim = rangeOverride or range
        if allowWeb then
            local lo, hi = entityBox(view)
            local aim
            if lo and hi then
                aim = Vector3.new((lo.X + hi.X) * 0.5, hi.Y - 0.25, (lo.Z + hi.Z) * 0.5)
            end
            if aim then
                local ok1, cand1 = pcall(computeCandidate, view, eye, look, lim, aim, false)
                if ok1 and cand1 then return cand1 end
                local ok2, cand2 = pcall(computeCandidate, view, eye, look, lim, aim, true)
                if ok2 and cand2 then return cand2 end
            end
            local ok3, cand3 = pcall(computeCandidate, view, eye, look, lim, nil, true)
            if ok3 and cand3 then return cand3 end
        end
        local ok, cand = pcall(computeCandidate, view, eye, look, lim)
        if ok and cand then return cand end
        return nil
    end
    if s.lockId and t < (s.lockUntil or 0) then
        local locked = EntityRenderer.getEntityView(s.lockId)
        local chaseRange = math.max(range, acNum(CFG.SwordAura.ChaseRange, 48.0))
        local cand = candidateFor(locked, locked and SwordAura.isViewWebbed(locked), chaseRange)
        if cand then return cand end
    end
    local webCand, webEntry = nil, math.huge
    for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
        if v.id ~= s.lockId and targetAllowed(v, myPos) and SwordAura.isViewWebbed(v) then
            local cand = candidateFor(v, true)
            if cand and cand.entry < webEntry then
                webCand, webEntry = cand, cand.entry
            end
        end
    end
    if webCand then return webCand end
    return base
end

function SwordAura.findTarget(t, range)
    local oldLos = CFG.LosOnly
    if oldLos then CFG.LosOnly = false end
    local ok, result = pcall(SwordAura.findTargetInternal, t, range)
    if oldLos then CFG.LosOnly = oldLos end
    if not ok then
        if CFG.Debug then
            logEvent("SwordAura：目标搜索失败 " .. tostring(result))
        end
        return nil
    end
    return result
end

function SwordAura.attackLineBlocked(cand)
    if not (cand and cand.dir and cand.entry) then return false end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local d = blockStopDistanceIgnoreWeb(eye, cand.dir, cand.entry)
    return d ~= nil and d < cand.entry - 0.02
end

function SwordAura.findBlockingBlock(eye, dir, maxDist)
    if not (okBlockPlacement and okBlocks and typeof(eye) == "Vector3") then return nil end
    if not (dir and maxDist and maxDist > 0.1) then return nil end
    local skipped = 0
    for _ = 1, 16 do
        local ok, hit = pcall(BlockPlacement.raycastTarget, eye + dir * skipped, dir, maxDist - skipped)
        if not ok or not hit or not hit.part then return nil end
        local info = Blocks.getBlockInfo(hit.part)
        local fluid = info and info.fluid ~= nil
        local inst = hit.part
        local okInst, blockInst = pcall(BlockPlacement.getBlockInstance, hit.part)
        if okInst and blockInst then inst = blockInst end
        local blockName = nil
        local okId, id = pcall(BlockPlacement.getBlockItemId, inst)
        if okId and type(id) == "string" then blockName = id end
        if not blockName then
            local okName, nm = pcall(function() return inst.Name end)
            if okName and type(nm) == "string" then blockName = nm end
        end
        local isWeb = blockName ~= nil and blockName:lower():find("cobweb") ~= nil
        if fluid or isWeb then
            skipped = skipped + hit.distance + 0.02
            if maxDist <= skipped then return nil end
        else
            local cell = nil
            local okCell, c = pcall(BlockPlacement.getClickedCell, hit)
            if okCell then cell = c end
            if not cell then
                local okBC, bc = pcall(BlockPlacement.getBlockCell, inst)
                if okBC then cell = bc end
            end
            local okBreak, breakable = pcall(BlockPlacement.isBreakable, hit.part)
            return hit, skipped + hit.distance, blockName, cell, hit.part, okBreak and breakable
        end
    end
    return nil
end

function SwordAura.miningToolSlot(blockName)
    local inv = getInventoryTable()
    if not inv then return nil end
    local name = tostring(blockName or ""):lower()
    local want = "pickaxe"
    if name:find("cobweb") or name:find("leaves") or name:find("wool")
        or name:find("vine") or name:find("plant") or name:find("flower")
        or name:find("crop") or name:find("sapling") or name:find("coral")
        or name:find("moss") or name:find("carpet") then
        want = "sword"
    elseif name:find("wood") or name:find("log") or name:find("plank")
        or name:find("fence") or name:find("door") or name:find("chest")
        or name:find("barrel") or name:find("crafting") or name:find("bamboo") then
        want = "axe"
    elseif name:find("dirt") or name:find("sand") or name:find("gravel")
        or name:find("clay") or name:find("snow") then
        want = "shovel"
    end
    local fallback = nil
    for slot = 1, 9 do
        local st = inv[slot]
        if type(st) == "table" and (tonumber(st.count) or 0) > 0 then
            local def = itemDef(st.itemId)
            local kind = def and def.kind
            if kind == want then return slot, kind end
            if not fallback and (kind == "pickaxe" or kind == "axe" or kind == "sword" or kind == "shovel") then
                fallback = slot
            end
        end
    end
    return fallback, nil
end

function SwordAura.miningBreakTime(blockName)
    if not (okBlockPlacement and blockName) then return nil end
    local info = selectedItemInfo()
    if not info then return nil end
    local ok, bt = pcall(BlockPlacement.getBreakTime, blockName, info)
    if not ok or type(bt) ~= "number" or bt ~= bt or bt == math.huge then return nil end
    if bt < 0 then return nil end
    return bt
end

function SwordAura.mineUpdate(t, cand)
    local cfg = CFG.SwordAura
    local s = state.sword
    if s.mine then
        local health = acLocalHealth()
        if health and health <= acNum(cfg.EatForceHealth, 6.0) then
            s.mine = nil
            s.phase = "idle"
            return false
        end
    end
    if not cfg.AutoMine or not okBlockPlacement then
        s.mine = nil
        return false
    end
    if t < (s.mineUnavailableUntil or 0) then return false end
    if not (cand and cand.dir and cand.entry) then
        if s.mine then
            s.mine = nil
            s.phase = "idle"
        end
        return false
    end
    if not s.targetBlocked and not s.mine then return false end
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local hit, dist, blockName, cell, part, breakable = SwordAura.findBlockingBlock(eye, cand.dir, cand.entry)
    local m = s.mine
    -- 已经开始的方块尽量挖完：目标和射线可能让“第一阻挡块”变到相邻格，
    -- 不要因为阻挡格变化就每 0.3s 重新开始（真人局里会永远挖不掉）。
    if m then
        local keep = false
        if m.part and m.part.Parent and m.cell then
            keep = ((m.cell + Vector3.new(0.5, 0.5, 0.5)) - eye).Magnitude <= buildReach() - 0.05
        end
        if not keep then
            s.mine = nil
            s.phase = "idle"
            m = nil
        end
    end
    if m then
        if not hit then
            -- 当前射线已经没有阻挡，先把旧方块停掉，交回正常攻击。
            s.mine = nil
            s.phase = "idle"
            return false
        end
    else
        if not hit or not cell then return false end
        if dist > buildReach() - 0.05 then
            if s.phase == "mine" then s.phase = "idle" end
            return false
        end
        if not breakable then
            if CFG.Debug then
                logEvent("SwordAura：阻挡方块不可挖 " .. tostring(blockName))
            end
            s.mineUnavailableUntil = t + 0.6
            s.phase = "idle"
            return false
        end
        -- aimAtPoint 使用格坐标（与 Movement.getEyePosition 同一坐标系）；
        -- getCellCenter 是 3 倍 studs 的世界坐标，不能直接拿来算镜头方向。
        local aimPos = Vector3.new(cell.X + 0.5, cell.Y + 0.5, cell.Z + 0.5)
        m = {
            cell = cell, part = part, blockName = blockName,
            state = "waitUse", stateAt = t, attempts = 0,
            toolSlot = nil, breakTime = nil, aimPos = aimPos,
        }
        s.mine = m
        s.phase = "mine"
        SwordAura.stopMove()
        SwordAura.setSprint(false)
        SwordAura.setUse(false)
        if CFG.Debug then
            logEvent("SwordAura：开始挖阻挡方块 " .. tostring(blockName) .. " cell=" .. tostring(cell))
        end
    end
    s.phase = "mine"
    if m.state == "waitUse" then
        if s.useHeld then SwordAura.setUse(false) end
        if okMove and Movement.isUsingItem and Movement.isUsingItem() then
            return true
        end
        if t < (m.stateAt or 0) + 0.06 then return true end
        m.state = "switch"
        m.stateAt = t
        return true
    elseif m.state == "switch" then
        if t < (m.stateAt or 0) then return true end
        if not m.toolSlot then
            local toolSlot = SwordAura.miningToolSlot(m.blockName)
            if not toolSlot then
                s.lastErr = "没有可用挖矿工具"
                s.mine = nil
                s.mineUnavailableUntil = t + 0.8
                s.phase = "idle"
                return false
            end
            m.toolSlot = toolSlot
        end
        if acSelectedSlot() ~= m.toolSlot then
            if not SwordAura.selectMainSlot(m.toolSlot, t) then
                s.mine = nil
                s.mineUnavailableUntil = t + 0.6
                s.phase = "idle"
                return false
            end
            m.stateAt = t + 0.14
            return true
        end
        m.state = "aim"
        m.stateAt = t + 0.08
        return true
    elseif m.state == "aim" then
        if t < (m.stateAt or 0) then return true end
        SwordAura.aimAtPoint(m.aimPos, false)
        m.state = "start"
        m.stateAt = t + 0.10
        return true
    elseif m.state == "start" then
        if t < (m.stateAt or 0) then return true end
        if not m.breakTime then
            local bt = SwordAura.miningBreakTime(m.blockName)
            if not bt then
                s.lastErr = "无法计算挖掘时间 " .. tostring(m.blockName)
                s.mine = nil
                s.mineUnavailableUntil = t + 0.6
                s.phase = "idle"
                return false
            end
            m.breakTime = bt
        end
        m.startAt = t
        m.readyAt = t + math.max(0.12, (m.breakTime or 0.1) + 0.12)
        m.attempts = (m.attempts or 0) + 1
        local ok, err = pcall(Network.Fire, "client_request_break_start", m.part)
        if not ok then
            s.lastErr = "挖方块 break_start 失败: " .. tostring(err)
            s.mine = nil
            s.phase = "idle"
            return false
        end
        m.state = "breaking"
        if CFG.Debug then
            logEvent(string.format("SwordAura：挖 %s cell=%s 约 %.2fs", tostring(m.blockName), tostring(m.cell), m.breakTime or 0))
        end
        return true
    elseif m.state == "breaking" then
        if t < (m.readyAt or 0) then return true end
        local seq = (state.blockSeq or 0) + 1
        state.blockSeq = seq
        local ok, err = pcall(Network.Fire, "client_request_break_block", seq, m.part)
        if not ok then
            s.lastErr = "挖方块 break_block 失败: " .. tostring(err)
            s.mine = nil
            s.phase = "idle"
            return false
        end
        m.state = "check"
        m.checkAt = t + 0.25
        return true
    elseif m.state == "check" then
        if t < (m.checkAt or 0) then return true end
        local alive = false
        pcall(function() alive = m.part ~= nil and m.part.Parent ~= nil end)
        if not alive then
            s.mine = nil
            s.phase = "idle"
            s.mineBreaks = (s.mineBreaks or 0) + 1
            if CFG.Debug then logEvent("SwordAura：挖开方块 cell=" .. tostring(m.cell)) end
            return false
        end
        if (m.attempts or 0) >= 4 then
            s.mine = nil
            s.phase = "idle"
            s.mineUnavailableUntil = t + 1.0
            s.lastErr = "挖方块重试次数过多"
            return false
        end
        m.state = "aim"
        m.stateAt = t + 0.05
        return true
    end
    s.mine = nil
    s.phase = "idle"
    return false
end

function SwordAura.planNav(t, startCell, targetPos)
    local cfg = CFG.SwordAura
    if not (okBlockPlacement and startCell and targetPos) then return nil end
    local okTarget, targetCell = pcall(BlockPlacement.getCellAt, targetPos)
    if not okTarget or typeof(targetCell) ~= "Vector3" then
        targetCell = Vector3.new(math.floor(targetPos.X), math.floor(targetPos.Y), math.floor(targetPos.Z))
    end
    local sx, sy, sz = startCell.X, startCell.Y, startCell.Z
    local tx, ty, tz = targetCell.X, targetCell.Y, targetCell.Z
    local R = 5
    local x0, x1 = math.min(sx, tx) - R, math.max(sx, tx) + R
    local z0, z1 = math.min(sz, tz) - R, math.max(sz, tz) + R
    local y0, y1 = math.min(sy, ty) - 3, math.max(sy, ty) + 4
    local attackRange = acNum(cfg.AttackRange, 3.0)
    local goalRadius = math.max(1.5, attackRange - 0.6)
    local maxBuilds = acNum(cfg.BuildMaxBlocks, 48)
    local maxExpansions = 3500
    local emptyCache = {}
    local webCache = {}
    local function key(x, y, z)
        return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z)
    end
    local function inBounds(x, y, z)
        return x >= x0 and x <= x1 and y >= y0 and y <= y1 and z >= z0 and z <= z1
    end
    local function cell(x, y, z)
        return Vector3.new(x, y, z)
    end
    local function isEmpty(x, y, z)
        local k = key(x, y, z)
        local v = emptyCache[k]
        if v ~= nil then return v end
        local ok, empty = pcall(BlockPlacement.isCellEmpty, cell(x, y, z))
        v = ok and empty or false
        emptyCache[k] = v
        return v
    end
    local function isWeb(x, y, z)
        local k = key(x, y, z)
        local v = webCache[k]
        if v ~= nil then return v end
        v = SwordAura.cellHasCobweb(cell(x, y, z))
        webCache[k] = v
        return v
    end
    local function isSupport(x, y, z)
        if inBounds(x, y, z) and not isEmpty(x, y, z) then
            return not isWeb(x, y, z)
        end
        return false
    end
    local function walkable(x, y, z)
        if not inBounds(x, y, z) then return false end
        if not isEmpty(x, y, z) or not isEmpty(x, y + 1, z) then return false end
        return isSupport(x, y - 1, z)
    end
    local function canBuild(x, y, z)
        if not inBounds(x, y, z) then return false end
        if not isEmpty(x, y, z) then return false end
        local ok, area = pcall(BlockPlacement.isCellInBuildArea, cell(x, y, z))
        return ok and area
    end
    local function isWalkableStep(x, y, z)
        if not inBounds(x, y, z) then return false end
        if isEmpty(x, y, z) or isWeb(x, y, z) then return false end
        return walkable(x, y + 1, z)
    end
    local function heuristic(x, y, z)
        return math.abs(x - tx) + math.abs(z - tz) + math.abs(y - ty)
    end
    local function isGoal(x, y, z)
        local dx = (x + 0.5) - targetPos.X
        local dz = (z + 0.5) - targetPos.Z
        if math.sqrt(dx * dx + dz * dz) > goalRadius then return false end
        return y >= ty and y <= ty + 1
    end
    if not (inBounds(sx, sy, sz) and walkable(sx, sy, sz)) then return nil end
    local nodes = {}
    local heap = {}
    local function heapPush(node)
        local i = #heap + 1
        while i > 1 do
            local p = math.floor(i / 2)
            if heap[p].f <= node.f then break end
            heap[i] = heap[p]
            i = p
        end
        heap[i] = node
    end
    local function heapPop()
        local n = #heap
        if n == 0 then return nil end
        local top = heap[1]
        local last = table.remove(heap)
        n = n - 1
        if n > 0 then
            local i = 1
            while true do
                local l = i * 2
                if l > n then break end
                local r = l + 1
                local c = l
                if r <= n and heap[r].f < heap[l].f then c = r end
                if heap[c].f >= last.f then break end
                heap[i] = heap[c]
                i = c
            end
            heap[i] = last
        end
        return top
    end
    local function relax(nx, ny, nz, ng, parent, action, buildCell)
        if not inBounds(nx, ny, nz) then return end
        local k = key(nx, ny, nz)
        local old = nodes[k]
        if old and ng >= old.g - 1e-6 then return end
        local builds = parent.builds + ((action == "bridge" or action == "pillar") and 1 or 0)
        if builds > maxBuilds then return end
        local h = heuristic(nx, ny, nz)
        local nd = {
            x = nx, y = ny, z = nz, g = ng, h = h, f = ng + h,
            parent = parent, action = action, buildCell = buildCell,
            builds = builds, key = k,
        }
        nodes[k] = nd
        heapPush(nd)
        return nd
    end
    local skey = key(sx, sy, sz)
    local startNode = {
        x = sx, y = sy, z = sz, g = 0, h = heuristic(sx, sy, sz), f = heuristic(sx, sy, sz),
        parent = nil, action = nil, buildCell = nil, builds = 0, key = skey,
    }
    startNode.f = startNode.h
    nodes[skey] = startNode
    heapPush(startNode)
    if isGoal(sx, sy, sz) then return { startNode } end
    local function reconstruct(node)
        local path = {}
        local n = node
        while n do
            table.insert(path, 1, n)
            n = n.parent
        end
        return path
    end
    local dirs = {
        { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
    }
    local expanded = 0
    -- 参考 Baritone 的“完整路径未找到时先走最佳可达节点”分段思路：
    -- 在边界/展开预算内找不到目标时，退回最接近目标的可达节点，执行器走完
    -- 这一段后 navUpdate 会从新位置继续算下一段，而不是直接判失败。
    local bestNode = startNode
    local bestH = startNode.h
    local bestG = 0
    while #heap > 0 do
        local cur = heapPop()
        if cur and nodes[cur.key] == cur then
            if isGoal(cur.x, cur.y, cur.z) then
                return reconstruct(cur)
            end
            if cur.h < bestH - 1e-6 or (math.abs(cur.h - bestH) <= 1e-6 and cur.g < bestG) then
                bestNode = cur
                bestH = cur.h
                bestG = cur.g
            end
            expanded = expanded + 1
            if expanded > maxExpansions then break end
            local g = cur.g
            for _, d in ipairs(dirs) do
                local nx, nz = cur.x + d[1], cur.z + d[2]
                -- 平走
                if walkable(nx, cur.y, nz) then
                    relax(nx, cur.y, nz, g + 1, cur, "walk", nil)
                end
                -- 搭桥：前方悬空，在下方放一块地板
                if isEmpty(nx, cur.y, nz) and isEmpty(nx, cur.y + 1, nz)
                    and isEmpty(nx, cur.y - 1, nz)
                    and canBuild(nx, cur.y - 1, nz) then
                    relax(nx, cur.y, nz, g + 3.5, cur, "bridge", cell(nx, cur.y - 1, nz))
                end
                -- 走上已有的 1 格台阶
                if isWalkableStep(nx, cur.y, nz) and isEmpty(cur.x, cur.y + 2, cur.z) then
                    relax(nx, cur.y + 1, nz, g + 2, cur, "jump", nil)
                end
                -- 走下去/掉下去：先在水平方向离开脚下，再落地
                if isEmpty(nx, cur.y, nz) and isEmpty(nx, cur.y + 1, nz) then
                    for k = 1, 6 do
                        local yy = cur.y - k
                        if not inBounds(nx, yy, nz) then break end
                        if not isEmpty(nx, yy, nz) then
                            if isWeb(nx, yy, nz) then break end
                            local landY = yy + 1
                            if landY < cur.y and isEmpty(nx, landY, nz) and isEmpty(nx, landY + 1, nz) then
                                relax(nx, landY, nz, g + 2 + (cur.y - landY), cur, "drop", nil)
                            end
                            break
                        end
                    end
                end
            end
            -- 原地垫高
            if isEmpty(cur.x, cur.y + 1, cur.z) and isEmpty(cur.x, cur.y + 2, cur.z)
                and canBuild(cur.x, cur.y, cur.z) then
                relax(cur.x, cur.y + 1, cur.z, g + 3.5, cur, "pillar", cell(cur.x, cur.y, cur.z))
            end
        end
    end
    if bestNode ~= startNode and bestNode.h < startNode.h - 0.25 then
        local path = reconstruct(bestNode)
        path.partial = true
        return path
    end
    return nil
end

function SwordAura.navClear(t)
    local s = state.sword
    s.nav = nil
    if s.phase == "nav" then s.phase = "idle" end
    if s.moving then SwordAura.stopMove() end
    SwordAura.setSprint(false)
end

function SwordAura.navYaw()
    local s = state.sword
    if okCamera and Camera and type(Camera.getYaw) == "function" then
        local ok, y = pcall(Camera.getYaw)
        if ok and type(y) == "number" then return y end
    end
    local okL, look = pcall(Movement.getLookVector)
    if okL and typeof(look) == "Vector3" then
        local h = Vector3.new(look.X, 0, look.Z)
        if h.Magnitude > 0.05 then return math.atan2(-h.X, -h.Z) end
    end
    return s.facingYaw or 0
end

function SwordAura.navMoveToward(tx, tz, scale, stopDist, slowNear)
    local pos = localFightPosition()
    if not pos then return math.huge end
    local dx, dz = tx - pos.X, tz - pos.Z
    local d = math.sqrt(dx * dx + dz * dz)
    if d <= (stopDist or 0.18) then
        if state.sword.moving then SwordAura.stopMove() end
        return d
    end
    local yaw = SwordAura.navYaw()
    local fx, fz = -math.sin(yaw), -math.cos(yaw)
    local rx, rz = math.cos(yaw), -math.sin(yaw)
    local nx, nz = dx / d, dz / d
    local forward = math.clamp(nx * fx + nz * fz, -1, 1)
    local strafe = math.clamp(nx * rx + nz * rz, -1, 1)
    local mag = scale or 1
    if slowNear and d < 0.85 and mag > 0.35 then
        mag = math.max(0.35, mag * (d / 0.85))
    end
    SwordAura.setSprint(false)
    SwordAura.setMoveVector(Vector2.new(strafe * mag, forward * mag))
    return d
end

function SwordAura.navPillarTick(t, nav, curNode, nextNode)
    local s = state.sword
    local cfg = CFG.SwordAura
    local P = nav.pillar
    if not P or P.buildCell ~= nextNode.buildCell or P.toNode ~= nextNode then
        local pos0 = localFightPosition()
        local onGround0 = true
        if okMove and Movement.isOnGround then onGround0 = Movement.isOnGround() ~= false end
        local centerDist = 999
        if pos0 then
            local dx0, dz0 = (curNode.x + 0.5) - pos0.X, (curNode.z + 0.5) - pos0.Z
            centerDist = math.sqrt(dx0 * dx0 + dz0 * dz0)
        end
        local startStage = "center"
        if cfg.ScaffoldTower and onGround0 and centerDist <= 0.30 then
            startStage = "jump"
        end
        P = {
            stage = startStage, startX = curNode.x, startY = curNode.y, startZ = curNode.z,
            buildCell = nextNode.buildCell, toNode = nextNode, started = t,
            jumpAt = 0, retries = 0,
        }
        nav.pillar = P
        SwordAura.stopMove()
    end
    local pos = localFightPosition()
    if not pos then return true end
    local onGround = true
    if okMove and Movement.isOnGround then onGround = Movement.isOnGround() ~= false end
    if P.stage == "center" then
        local d = SwordAura.navMoveToward(P.startX + 0.5, P.startZ + 0.5, 0.8, 0.24, true)
        if d > 0.24 then
            P.centerAt = nil
            if t - (P.started or t) > 1.4 then
                P.stage = "jump"
            end
            return true
        end
        SwordAura.stopMove()
        if not P.centerAt then P.centerAt = t end
        if t - P.centerAt < 0.12 then return true end
        P.stage = "jump"
        P.jumpAt = 0
        return true
    elseif P.stage == "jump" then
        SwordAura.stopMove()
        if not onGround then
            P.stage = "waitAir"
            P.jumpAt = t
            return true
        end
        if t - (P.jumpAt or 0) < 0.15 then return true end
        local ok = SwordAura.pressAction("jump")
        P.jumpAt = t
        P.stage = "waitAir"
        if not ok then
            P.retries = (P.retries or 0) + 1
        end
        return true
    elseif P.stage == "waitAir" then
        SwordAura.stopMove()
        if not onGround or pos.Y > P.startY + 0.14 then
            P.stage = "place"
            return true
        end
        if t - (P.jumpAt or 0) > 0.35 then
            P.retries = (P.retries or 0) + 1
            if P.retries > 3 then
                nav.pillar = nil
                SwordAura.navClear(t)
                s.navFailUntil = t + 0.5
                return false
            end
            SwordAura.pressAction("jump")
            P.jumpAt = t
        end
        return true
    elseif P.stage == "place" then
        SwordAura.stopMove()
        local okE, empty = pcall(BlockPlacement.isCellEmpty, P.buildCell)
        if okE and not empty then
            P.stage = "land"
            return true
        end
        if t - (P.lastPlaceAt or -10) > 0.32 then
            P.lastPlaceAt = t
            SwordAura.placeBlockSilent(P.buildCell, t)
        end
        return true
    elseif P.stage == "land" then
        SwordAura.stopMove()
        if not onGround then return true end
        local okCell, c2 = pcall(BlockPlacement.getCellAt, pos)
        if okCell and c2 and c2.X == P.startX and c2.Y == P.startY + 1 and c2.Z == P.startZ then
            nav.pillar = nil
            nav.index = nav.index + 1
            nav.edgeAt = t
            return true
        end
        local okE, empty = pcall(BlockPlacement.isCellEmpty, P.buildCell)
        P.landRetries = (P.landRetries or 0) + 1
        if okE and empty and P.landRetries < 3 then
            P.stage = "center"
            P.centerAt = nil
            P.jumpAt = 0
            return true
        end
        nav.pillar = nil
        SwordAura.navClear(t)
        s.navFailUntil = t + 1.0
        return false
    end
    return false
end

function SwordAura.scaffoldPrefetch(t, nav)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not (cfg.ScaffoldBridge and cfg.AutoBuild and nav and nav.path) then return false end
    if nav.pillar or not okBlockPlacement then return false end
    if okMove and Movement.isOnGround and not Movement.isOnGround() then return false end
    if t - (nav.scaffoldDelayAt or -10) < acNum(cfg.ScaffoldDelay, 0.20) then return false end
    local ahead = math.max(1, math.floor(acNum(cfg.ScaffoldAhead, 2)))
    local last = math.min(#nav.path, nav.index + 1 + ahead)
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then return false end
    local reach = buildReach()
    for j = nav.index + 2, last do
        local node = nav.path[j]
        local action = node and node.action
        if action == "pillar" or action == "jump" or action == "drop" then
            break
        elseif action == "bridge" then
            local parent = nav.path[j - 1]
            local buildCell = node.buildCell
            if not (parent and buildCell) then break end
            local supportCell = Vector3.new(parent.x, parent.y - 1, parent.z)
            local okSupport, supportEmpty = pcall(BlockPlacement.isCellEmpty, supportCell)
            if not okSupport or supportEmpty then
                break
            end
            if SwordAura.cellHasCobweb(supportCell) then break end
            local okTarget, targetEmpty = pcall(BlockPlacement.isCellEmpty, buildCell)
            if not okTarget then break end
            if SwordAura.cellHasCobweb(buildCell) then break end
            if targetEmpty then
                local key = tostring(buildCell.X) .. "," .. tostring(buildCell.Y) .. "," .. tostring(buildCell.Z)
                local sentAt = nav.scaffoldSent and nav.scaffoldSent[key]
                if sentAt and t - sentAt < 0.40 then
                    break
                end
                local center = buildCell + Vector3.new(0.5, 0.5, 0.5)
                if (center - eye).Magnitude > reach - 0.08 then break end
                local okArea, area = pcall(BlockPlacement.isCellInBuildArea, buildCell)
                if not (okArea and area) then break end
                if SwordAura.placeBlockSilent(buildCell, t) then
                    nav.scaffoldSent = nav.scaffoldSent or {}
                    nav.scaffoldSent[key] = t
                    nav.scaffoldDelayAt = t + acNum(cfg.ScaffoldDelay, 0.20)
                    s.scaffoldPrefetches = (s.scaffoldPrefetches or 0) + 1
                    return true
                end
                nav.scaffoldDelayAt = t + math.max(0.10, acNum(cfg.ScaffoldDelay, 0.20) * 0.5)
                break
            end
        end
    end
    return false
end

function SwordAura.navUpdate(t, cand)
    local cfg = CFG.SwordAura
    local s = state.sword
    if s.nav then
        local health = acLocalHealth()
        if health and health <= acNum(cfg.EatForceHealth, 6.0) then
            SwordAura.navClear(t)
            s.phase = "idle"
            return false
        end
    end
    if not cfg.AutoNav then
        if s.nav then SwordAura.navClear(t) end
        return false
    end
    if not (cand and cand.view) then
        s.navWantedSince = 0
        if s.nav then SwordAura.navClear(t) end
        return false
    end
    local myPos = localFightPosition()
    if not myPos then return false end
    local targetPos = cand.view.position
    local attackRange = acNum(cfg.AttackRange, 3.0)
    local attackable = s.entry and s.entry <= attackRange and not s.targetBlocked
    if attackable then
        s.navWantedSince = 0
        if s.nav then SwordAura.navClear(t) end
        return false
    end
    local dy = targetPos.Y - myPos.Y
    local vertical = math.abs(dy) > 1.8
    local dx, dz = targetPos.X - myPos.X, targetPos.Z - myPos.Z
    local horiz = math.sqrt(dx * dx + dz * dz)
    local onGround = true
    if okMove and Movement.isOnGround then onGround = Movement.isOnGround() ~= false end
    local nav = s.nav
    if nav and nav.targetId ~= cand.view.id then
        SwordAura.navClear(t)
        nav = nil
        s.navWantedSince = 0
    end
    if not nav and not vertical and not s.targetBlocked then
        s.navWantedSince = 0
        return false
    end
    if not nav and not onGround then return false end
    if not nav then
        if not s.navWantedSince or s.navWantedSince == 0 then
            s.navWantedSince = t
            return false
        end
        if t - s.navWantedSince < 0.15 then return false end
    end
    if not nav and horiz > acNum(cfg.NavRange, 48.0) then return false end
    if not nav and t < (s.navFailUntil or 0) then return false end
    local okPosCell, currentCell = pcall(BlockPlacement.getCellAt, myPos)
    if not okPosCell or typeof(currentCell) ~= "Vector3" then return false end
    local okTargetCell, targetCell = pcall(BlockPlacement.getCellAt, targetPos)
    if not okTargetCell or typeof(targetCell) ~= "Vector3" then targetCell = currentCell end
    if not nav then
        local path = SwordAura.planNav(t, currentCell, targetPos)
        if not path or #path <= 1 then
            s.navFailUntil = t + 0.7
            return false
        end
        s.nav = {
            path = path, index = 1, planAt = t, targetId = cand.view.id,
            goalCell = targetCell, edgeAt = t, pillar = nil,
            waitBuildCell = nil, waitBuildAt = 0, waitBuildStartAt = nil,
            lastJumpAt = 0, scaffoldSent = {}, scaffoldDelayAt = 0,
        }
        nav = s.nav
        s.navWantedSince = 0
        s.phase = "nav"
        s.mine = nil
        s.navPlans = (s.navPlans or 0) + 1
        SwordAura.setSprint(false)
        SwordAura.setUse(false)
        if CFG.Debug then
            local builds = 0
            for i = 2, #path do
                local a = path[i].action
                if a == "bridge" or a == "pillar" then builds = builds + 1 end
            end
            logEvent(string.format("SwordAura：A* 路径 %d 步（%d 次搭路）", #path - 1, builds))
        end
        return true
    end
    s.phase = "nav"
    SwordAura.setSprint(false)
    if nav.pillar then
        local nextNode = nav.path[nav.index + 1]
        if not nextNode or nextNode.action ~= "pillar" then
            nav.pillar = nil
        else
            return SwordAura.navPillarTick(t, nav, nav.path[nav.index], nextNode)
        end
    end
    if not nav.waitBuildCell and onGround and t - (nav.planAt or 0) > acNum(cfg.NavReplan, 1.5) then
        local newPath = SwordAura.planNav(t, currentCell, targetPos)
        if newPath and #newPath > 1 then
            nav.path = newPath
            nav.index = 1
            nav.planAt = t
            nav.edgeAt = t
            nav.targetId = cand.view.id
            nav.goalCell = targetCell
            nav.pillar = nil
        else
            nav.planAt = t
        end
    end
    if onGround then
        local best = nil
        for j = nav.index, math.min(#nav.path, nav.index + 5) do
            local p = nav.path[j]
            if p.x == currentCell.X and p.y == currentCell.Y and p.z == currentCell.Z then
                best = j
            end
        end
        if best then
            if best ~= nav.index then
                nav.index = best
                nav.edgeAt = t
            end
        elseif not nav.waitBuildCell then
            SwordAura.navClear(t)
            s.navFailUntil = t + 0.15
            return false
        end
    end
    if nav.index >= #nav.path then
        SwordAura.navClear(t)
        return false
    end
    local curNode = nav.path[nav.index]
    local nextNode = nav.path[nav.index + 1]
    if nextNode.action == "pillar" then
        return SwordAura.navPillarTick(t, nav, curNode, nextNode)
    end
    SwordAura.scaffoldPrefetch(t, nav)
    if nextNode.action == "bridge" then
        local bc = nextNode.buildCell
        if bc and BlockPlacement then
            local okE, empty = pcall(BlockPlacement.isCellEmpty, bc)
            if okE and empty then
                if not nav.waitBuildStartAt then nav.waitBuildStartAt = t end
                nav.waitBuildCell = bc
                if t - (nav.waitBuildAt or 0) > 0.35 then
                    nav.waitBuildAt = t
                    SwordAura.placeBlockSilent(bc, t)
                end
                SwordAura.stopMove()
                if t - nav.waitBuildStartAt > 2.0 then
                    nav.waitBuildCell = nil
                    nav.waitBuildStartAt = nil
                    SwordAura.navClear(t)
                    s.navFailUntil = t + 0.5
                    return false
                end
                return true
            end
        end
        nav.waitBuildCell = nil
        nav.waitBuildStartAt = nil
    end
    local tx = nextNode.x + 0.5
    local tz = nextNode.z + 0.5
    local action = nextNode.action
    local pos = localFightPosition()
    if not pos then return true end
    local dx2, dz2 = tx - pos.X, tz - pos.Z
    local horizTo = math.sqrt(dx2 * dx2 + dz2 * dz2)
    if action == "jump" then
        if onGround and horizTo <= 0.95 and t - (nav.lastJumpAt or 0) >= 0.32 then
            SwordAura.pressAction("jump")
            nav.lastJumpAt = t
        end
        SwordAura.navMoveToward(tx, tz, 1, 0.18, false)
    elseif action == "drop" then
        SwordAura.navMoveToward(tx, tz, 1, 0.15, false)
    else
        SwordAura.navMoveToward(tx, tz, 0.9, 0.20, true)
    end
    if t - (nav.edgeAt or t) > 4.0 then
        SwordAura.navClear(t)
        s.navFailUntil = t + 0.2
        return false
    end
    return true
end

-- 解算末影珍珠的瞄准点：按本作 ArrowPhysics 的 pearl(速度 1.5/格/tick、重力 0.03、
-- 阻力 0.99) 做逐 tick 模拟，搜索俯仰角，目标点是预测落点脚下的地面。
function SwordAura.pearlAimPoint(eye, targetFeet, vel, extraLead)
    local speed = 1.5
    local gravity = 0.03
    local drag = 0.99
    extraLead = tonumber(extraLead) or 0
    local tx, ty, tz = targetFeet.X, targetFeet.Y, targetFeet.Z
    local vx = (vel and vel.X) or 0
    local vz = (vel and vel.Z) or 0
    local dx, dz = tx - eye.X, tz - eye.Z
    local dist = math.sqrt(dx * dx + dz * dz)
    local approxFlight = math.clamp(dist / 22.0, 0.08, 2.0) + extraLead
    local yaw = math.atan2(-(dx + vx * approxFlight), -(dz + vz * approxFlight))
    local bestPitch, bestErr, bestFlight = 0, math.huge, 0
    for pass = 1, 2 do
        local passPitch, passErr, passFlight = 0, math.huge, 0
        for i = 0, 80 do
            local pitch = math.rad(-55 + i * 1.7)
            local dir = CFrame.fromOrientation(pitch, yaw, 0).LookVector
            local pos = eye
            local v = dir * speed
            for tick = 1, 120 do
                pos = pos + v
                v = v * drag - Vector3.new(0, gravity, 0)
                if pos.Y <= ty + 0.05 then
                    local flightTime = tick / TICK_RATE + extraLead
                    local ex = pos.X - (tx + vx * flightTime)
                    local ez = pos.Z - (tz + vz * flightTime)
                    local err = math.sqrt(ex * ex + ez * ez)
                    if err < passErr then
                        passErr = err
                        passPitch = pitch
                        passFlight = tick
                    end
                    break
                end
            end
        end
        if passErr == math.huge then
            return nil
        end
        bestPitch, bestErr, bestFlight = passPitch, passErr, passFlight
        if pass == 1 then
            local flightTime = passFlight / TICK_RATE + extraLead
            yaw = math.atan2(-(tx + vx * flightTime - eye.X), -(tz + vz * flightTime - eye.Z))
        end
    end
    local dir = CFrame.fromOrientation(bestPitch, yaw, 0).LookVector
    return eye + dir * 12, bestPitch, bestErr, bestFlight
end

function SwordAura.webbedCell()
    if not (okBlockPlacement and okMove) then return nil end
    local pos = localFightPosition()
    if not pos then return nil end
    local half = (okPhysics and Physics.PLAYER_WIDTH and Physics.PLAYER_WIDTH * 0.5) or 0.3
    local height = 1.8
    if okPhysics and Physics.getPoseHeight and Movement.getPose then
        local okPose, pose = pcall(Movement.getPose)
        if okPose then
            local okH, h = pcall(Physics.getPoseHeight, pose)
            if okH and type(h) == "number" then height = h end
        end
    end
    local x0 = math.floor(pos.X - half)
    local x1 = math.floor(pos.X + half)
    local y0 = math.floor(pos.Y)
    local y1 = math.floor(pos.Y + height - 0.001)
    local z0 = math.floor(pos.Z - half)
    local z1 = math.floor(pos.Z + half)
    for y = y0, y1 do
        for x = x0, x1 do
            for z = z0, z1 do
                local cell = Vector3.new(x, y, z)
                local ok, model = pcall(BlockPlacement.getPlacedBlockAt, cell)
                if ok and model then
                    local okName, id = pcall(BlockPlacement.getBlockItemId, model)
                    if okName and id == "cobweb" then
                        return cell, model
                    end
                end
            end
        end
    end
    return nil
end

function SwordAura.cellIsSelf(cell, pos, height, half)
    pos = pos or localFightPosition()
    if not pos then return false end
    height = height or 1.8
    half = half or 0.3
    if pos.X + half <= cell.X or pos.X - half >= cell.X + 1 then return false end
    if pos.Z + half <= cell.Z or pos.Z - half >= cell.Z + 1 then return false end
    if pos.Y + height <= cell.Y or pos.Y >= cell.Y + 1 then return false end
    return true
end

function SwordAura.webPart(cell, model)
    if model then
        local ok, part = pcall(function()
            return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
        end)
        if ok and part then return part end
    end
    return nil
end

function SwordAura.webBreakSeconds()
    if okBlockPlacement then
        local info = selectedItemInfo()
        local ok, prog = pcall(BlockPlacement.getBreakProgressPerTick, "cobweb", info, true, false)
        if ok and type(prog) == "number" and prog > 0 then
            return math.max(0.16, (1 / prog) / TICK_RATE + 0.06)
        end
    end
    return acNum(CFG.SwordAura.WebBreakTime, 0.46)
end

function SwordAura.bucketRules()
    local s = state.sword
    if s.bucketRules ~= nil then return s.bucketRules or nil end
    local ok, mod = reqShared("BucketRules")
    s.bucketRules = (ok and mod) or false
    return s.bucketRules or nil
end

function SwordAura.chooseWaterCell(webCell)
    if not (okBlockPlacement and okMove and AC_KNOCK and AC_KNOCK.ghostPlacement) then return nil end
    local rules = SwordAura.bucketRules()
    if not (rules and type(rules.canPourInto) == "function") then return nil end
    local eyeFn = Movement.getTickEyePosition or Movement.getEyePosition_5
    local okEye, eye = pcall(eyeFn)
    if not okEye or typeof(eye) ~= "Vector3" then return nil end
    local reach = buildReach()
    local dirs = {
        Vector3.new(0, 1, 0),
        Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
        Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
    }
    for _, d in ipairs(dirs) do
        local cell = webCell + d
        local ok, can = pcall(rules.canPourInto, cell)
        if ok and can then
            local okGp, gp = pcall(AC_KNOCK.ghostPlacement, cell, eye, reach)
            if okGp and gp then return cell, gp end
        end
    end
    return nil
end

function SwordAura.startWaterWeb(t, webCell)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.UseWaterWeb or s.potionTask then return false end
    if t < (s.webWaterRetryAt or 0) then return false end
    local slot = SwordAura.findHotbarByIds({ "water_bucket" })
    if not slot then return false end
    local wcell, gp = SwordAura.chooseWaterCell(webCell)
    if not wcell or not gp then
        s.webWaterRetryAt = t + 0.35
        return false
    end
    s.webWaterRetryAt = t + 1.2
    s.potionTask = {
        kind = "water", slot = slot, itemId = "water_bucket", step = "release",
        stepAt = t, restoreSlot = SwordAura.bestSwordSlot() or acSelectedSlot(),
        aimMode = "point", aimPos = gp.aim,
        prevYaw = okCamera and Camera and Camera.getYaw and select(2, pcall(Camera.getYaw)) or nil,
        prevPitch = okCamera and Camera and Camera.getPitch and select(2, pcall(Camera.getPitch)) or nil,
        waterCell = wcell,
    }
    s.webWaterCell = wcell
    s.webWaterUntil = t + acNum(cfg.WaterWebGrace, 0.55)
    s.phase = "potion"
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.stopMove()
    s.jumpAt = 0
    s.fallAt = 0
    s.critShieldDropped = false
    if CFG.Debug then
        logEvent("SwordAura：用水桶冲蜘蛛网 source=" .. tostring(wcell) .. " web=" .. tostring(webCell))
    end
    return true
end

function SwordAura.waterStepOut(t, sourceCell)
    local s = state.sword
    if not (sourceCell and s.waterPickupCell) then return false end
    if t < (s.waterStepGaveUpUntil or 0) then return false end
    local pos = localFightPosition()
    if not pos then return false end
    local eyeFn = Movement.getTickEyePosition or Movement.getEyePosition_5
    local okEye, eye = pcall(eyeFn)
    local overlapping = SwordAura.cellIsSelf(sourceCell, pos)
    if not overlapping and okEye and typeof(eye) == "Vector3" then
        overlapping = eye.X >= sourceCell.X and eye.X < sourceCell.X + 1
            and eye.Y >= sourceCell.Y and eye.Y < sourceCell.Y + 1
            and eye.Z >= sourceCell.Z and eye.Z < sourceCell.Z + 1
    end
    if not overlapping then
        s.waterOverlapCell = nil
        s.waterOverlapSince = 0
        s.waterStepTarget = nil
        s.waterStepSince = 0
        return false
    end
    if t - (s.waterOverlapSince or t) > 2.5 then
        s.waterStepGaveUpUntil = t + 1.0
        s.waterOverlapCell = nil
        s.waterOverlapSince = 0
        s.waterStepTarget = nil
        s.waterStepSince = 0
        return false
    end
    if not okBlockPlacement then return false end
    local function validStepCell(cell)
        local okF, feet = pcall(BlockPlacement.isCellEmpty, cell)
        if not (okF and feet) then return false end
        local head = cell + Vector3.new(0, 1, 0)
        local okH, headEmpty = pcall(BlockPlacement.isCellEmpty, head)
        if not (okH and headEmpty) then return false end
        local below = cell - Vector3.new(0, 1, 0)
        local okB, belowEmpty = pcall(BlockPlacement.isCellEmpty, below)
        if not okB or belowEmpty then return false end
        if SwordAura.cellHasCobweb(cell)
            or SwordAura.cellHasCobweb(head)
            or SwordAura.cellHasCobweb(below) then
            return false
        end
        return true
    end
    local okCell, current = pcall(BlockPlacement.getCellAt, pos)
    if not okCell or typeof(current) ~= "Vector3" then return false end
    local target = s.waterStepTarget
    if not target or not validStepCell(target) then
        target = nil
        for _, d in ipairs({
            Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
            Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
            Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1),
            Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1),
        }) do
            local cand = current + d
            if validStepCell(cand) then
                target = cand
                s.waterStepTarget = cand
                s.waterStepSince = t
                break
            end
        end
    end
    if not target then
        s.waterStepGaveUpUntil = t + 0.7
        s.waterOverlapCell = nil
        s.waterOverlapSince = 0
        s.waterStepTarget = nil
        return false
    end
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.navMoveToward(target.X + 0.5, target.Z + 0.5, 0.85, 0.16, true)
    return true
end

function SwordAura.maybeFillWater(t)
    local s = state.sword
    local cell = s.waterPickupCell
    if not cell then return false end
    s.waterFillCalls = (s.waterFillCalls or 0) + 1
    s.waterFillLastCallAt = t
    s.waterFillAt = t
    if s.potionTask then s.waterFillDiag = "task_busy"; return false end
    if t < (s.waterPickupAttemptAt or 0) then s.waterFillDiag = "wait_timer"; return false end
    if t > (s.waterPickupUntil or 0) then
        s.waterPickupCell = nil
        s.waterFillDiag = "expired"
        return false
    end
    local slot = SwordAura.findHotbarByIds({ "bucket" })
    if not slot then
        s.waterFillDiag = "no_bucket"
        -- 刚倒完水时服务端可能还没把 water_bucket 同步成 bucket；不要因此永久放弃。
        s.waterPickupAttemptAt = t + 0.15
        if CFG.Debug and not s.waterWaitLogged then
            s.waterWaitLogged = true
            logEvent("SwordAura：等待水桶变空")
        end
        return false
    end
    local rules = SwordAura.bucketRules()
    if not (rules and rules.getSourceModel and BlockPlacement and BlockPlacement.getCellCenter) then
        s.waterPickupCell = nil
        s.waterFillDiag = "no_rules"
        return false
    end
    local chosenCell = cell
    local okSrc, source = pcall(rules.getSourceModel, cell)
    if not (okSrc and source) then
        -- 相机落点可能偏一格：倒水后实际源水经常在所选格附近（本例在
        -- (+1,-1,+1) 的邻格）。在 5x4x5 范围找最近的源水，避免过早清 pickup。
        local bestD = math.huge
        local bestCell, bestSource = nil, nil
        for dx = -2, 2 do
            for dy = -2, 1 do
                for dz = -2, 2 do
                    if dx ~= 0 or dy ~= 0 or dz ~= 0 then
                        local cand = cell + Vector3.new(dx, dy, dz)
                        local okC, src = pcall(rules.getSourceModel, cand)
                        if okC and src then
                            local d = dx * dx + dy * dy + dz * dz
                            if d < bestD then
                                bestD = d
                                bestCell = cand
                                bestSource = src
                            end
                        end
                    end
                end
            end
        end
        if bestCell then
            cell = bestCell
            source = bestSource
        end
    end
    if not (source and cell) then
        s.waterFillDiag = "source_missing"
        if not s.waterSourceMissingAt then s.waterSourceMissingAt = t end
        if t - s.waterSourceMissingAt < 4.0 then
            s.waterPickupAttemptAt = t + 0.15
            return false
        end
        s.waterPickupCell = nil
        return false
    else
        s.waterSourceMissingAt = nil
    end
    if CFG.Debug and cell ~= chosenCell then
        logEvent("SwordAura：水源在附近 " .. tostring(cell) .. "（原 " .. tostring(chosenCell) .. "）")
    end
    if cell ~= chosenCell then s.waterPickupCell = cell end
    local posOverlap = localFightPosition()
    local overlapping = posOverlap ~= nil and SwordAura.cellIsSelf(cell, posOverlap)
    if not overlapping then
        local eyeFnO = Movement.getTickEyePosition or Movement.getEyePosition_5
        local okEyeO, eyeO = pcall(eyeFnO)
        if okEyeO and typeof(eyeO) == "Vector3" then
            overlapping = eyeO.X >= cell.X and eyeO.X < cell.X + 1
                and eyeO.Y >= cell.Y and eyeO.Y < cell.Y + 1
                and eyeO.Z >= cell.Z and eyeO.Z < cell.Z + 1
        end
    end
    if overlapping then
        s.waterFillDiag = "overlap"
        s.waterOverlapCell = cell
        if not s.waterOverlapSince or s.waterOverlapSince == 0 then
            s.waterOverlapSince = t
        end
        s.waterPickupAttemptAt = t + 0.15
        return false
    end
    s.waterFillDiag = "source_found"
    s.waterOverlapCell = nil
    s.waterOverlapSince = 0
    local okCenter, center = pcall(BlockPlacement.getCellCenter, cell)
    if not (okCenter and typeof(center) == "Vector3") then
        s.waterPickupCell = nil
        s.waterFillDiag = "no_center"
        return false
    end
    local eyeFn = Movement.getTickEyePosition or Movement.getEyePosition_5
    local okEye, eye = pcall(eyeFn)
    if not (okEye and typeof(eye) == "Vector3") then
        s.waterFillDiag = "no_eye"
        return false
    end
    s.waterFillCenter = center
    s.waterFillEye = eye
    s.waterFillPos = localFightPosition()
    -- getCellCenter 返回世界 studs（本作 studsPerBlock 可能是 3），
    -- 而 Movement 的位置/眼睛是格坐标；reach 判断必须用格坐标，aimPos 才用世界坐标。
    local centerBlocks = Vector3.new(cell.X + 0.5, cell.Y + 0.5, cell.Z + 0.5)
    local dist = (centerBlocks - eye).Magnitude
    if dist > buildReach() + 0.5 then
        s.waterFillDiag = string.format("far:%.2f", dist)
        s.waterPickupAttemptAt = t + 0.35
        return false
    end
    s.waterFillDiag = "start_fill"
    s.waterPickupCell = nil
    s.potionTask = {
        kind = "bucketFill", slot = slot, itemId = "bucket", step = "release",
        stepAt = t, restoreSlot = SwordAura.bestSwordSlot() or acSelectedSlot(),
        aimMode = "point", aimPos = centerBlocks, waterCell = cell,
        prevYaw = okCamera and Camera and Camera.getYaw and select(2, pcall(Camera.getYaw)) or nil,
        prevPitch = okCamera and Camera and Camera.getPitch and select(2, pcall(Camera.getPitch)) or nil,
    }
    s.phase = "potion"
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.stopMove()
    s.jumpAt = 0
    s.fallAt = 0
    s.critShieldDropped = false
    if CFG.Debug then
        logEvent("SwordAura：收回水源 " .. tostring(cell))
    end
    return true
end

function SwordAura.breakWebTick(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    local cell, model = SwordAura.webbedCell()
    if not cell or not cfg.BreakWeb then
        s.breakingWeb = false
        s.webBreak = nil
        return false
    end
    s.breakingWeb = true
    if SwordAura.selectedKind() ~= "sword" then
        local slot = SwordAura.bestSwordSlot()
        if slot then
            SwordAura.selectMainSlot(slot, t)
            return true
        end
    end
    if s.useHeld then SwordAura.setUse(false) end
    if Movement.isUsingItem() then return true end
    local center = cell + Vector3.new(0.5, 0.5, 0.5)
    SwordAura.aimAtPoint(center, true)
    local wb = s.webBreak
    if wb and wb.cell == cell then
        if t < (wb.readyAt or 0) then return true end
        local seq = (state.blockSeq or 0) + 1
        state.blockSeq = seq
        local ok, err = pcall(Network.Fire, "client_request_break_block", seq, wb.part)
        if ok then
            s.webBreaks = (s.webBreaks or 0) + 1
        else
            s.lastErr = "破蜘蛛网失败: " .. tostring(err)
        end
        s.webBreak = nil
        s.webBreakCooldownUntil = t + 0.30
        return true
    end
    if t < (s.webBreakCooldownUntil or 0) then return true end
    local eye = nil
    if okMove and Movement.getEyePosition_5 then
        local okEye, e = pcall(Movement.getEyePosition_5)
        if okEye and typeof(e) == "Vector3" then eye = e end
    end
    local part = nil
    if eye and okBlockPlacement then
        local dir = center - eye
        if dir.Magnitude > 0.05 then
            local okHit, hit = pcall(BlockPlacement.raycastTarget, eye, dir.Unit, buildReach())
            if okHit and hit and hit.part then
                local okCell, hitCell = pcall(BlockPlacement.getClickedCell, hit)
                if okCell and hitCell == cell then part = hit.part end
            end
        end
    end
    if not part then part = SwordAura.webPart(cell, model) end
    if not part then
        s.breakingWeb = false
        return false
    end
    local ok, err = pcall(Network.Fire, "client_request_break_start", part)
    if not ok then
        s.lastErr = "break_start 失败: " .. tostring(err)
        s.breakingWeb = false
        return false
    end
    s.webBreak = { cell = cell, part = part, startAt = t, readyAt = t + SwordAura.webBreakSeconds() }
    if CFG.Debug then
        logEvent("SwordAura：开始破蜘蛛网 cell=" .. tostring(cell))
    end
    return true
end

function SwordAura.findCobwebPlacement(t, cand)
    if not (okBlockPlacement and AC_KNOCK and AC_KNOCK.ghostPlacement and okMove) then return nil end
    local s = state.sword
    local eye
    local okEye, e = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(e) ~= "Vector3" then return nil end
    eye = e
    local pos = localFightPosition()
    if not pos then return nil end
    local vel = s.targetVel or Vector3.zero
    local lead = 0.12
    local base = cand.view.position + vel * lead
    local cells, seen = {}, {}
    local function addCell(p)
        local cell = Vector3.new(math.floor(p.X), math.floor(p.Y), math.floor(p.Z))
        local key = tostring(cell)
        if seen[key] then return end
        seen[key] = true
        cells[#cells + 1] = cell
    end
    addCell(base)
    addCell(cand.view.position)
    local reach = buildReach()
    for _, cell in ipairs(cells) do
        local farEnough = ((cell + Vector3.new(0.5, 0.5, 0.5)) - pos).Magnitude >= 2.2
        if farEnough and not SwordAura.cellIsSelf(cell, pos) then
            local okEmpty, empty = pcall(BlockPlacement.isCellEmpty, cell)
            local okSup, supported = pcall(BlockPlacement.isCellSupported, cell)
            local okArea, inArea = pcall(BlockPlacement.isCellInBuildArea, cell)
            if okEmpty and empty and okSup and supported and okArea and inArea then
                local okGp, gp = pcall(AC_KNOCK.ghostPlacement, cell, eye, reach)
                if okGp and gp then return cell, gp end
            end
        end
    end
    return nil
end

function SwordAura.maybeCobweb(t, cand)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.AutoCobweb or state.autoEat.active or s.phase ~= "idle" then return false end
    if s.breakingWeb or s.potionTask then return false end
    if not cand or (s.dist or 0) < acNum(cfg.WebMinRange, 2.0) then return false end
    if (s.dist or 0) > acNum(cfg.WebMaxRange, 4.2) then return false end
    if t - (s.lastCobwebAt or -10) < acNum(cfg.WebCooldown, 1.2) then return false end
    -- 目标已经在网里时不要再补一张网；把动作留给逼近/攻击，也避免继续铺网挡自己。
    if SwordAura.isViewWebbed(cand.view) then return false end
    local slot = SwordAura.findHotbarByIds({ "cobweb" })
    if not slot then return false end
    local cell, gp = SwordAura.findCobwebPlacement(t, cand)
    if not cell or not gp then
        s.lastCobwebAt = t
        s.cobwebFails = (s.cobwebFails or 0) + 1
        return false
    end
    s.lastCobwebAt = t
    local ok, err = AC_KNOCK.packetWithSlot(slot, function()
        state.blockSeq = (state.blockSeq or 0) + 1
        Network.Fire(
            "client_request_place_block",
            state.blockSeq,
            gp.worldFolder,
            cell,
            gp.faceNormal,
            gp.hitHeight
        )
    end)
    if ok then
        s.cobwebPlaces = (s.cobwebPlaces or 0) + 1
        s.lockId = cand.view.id
        s.lockUntil = t + 4.5
        s.webMapAt = -10
        if okAttack and AttackStrength and type(AttackStrength.resetAttackAndSwitchTickers) == "function" then
            pcall(AttackStrength.resetAttackAndSwitchTickers)
        end
        if CFG.Debug then
            logEvent("SwordAura：放蜘蛛网 cell=" .. tostring(cell))
        end
    else
        s.cobwebFails = (s.cobwebFails or 0) + 1
        s.lastErr = "放蜘蛛网失败: " .. tostring(err)
    end
    return true
end

function SwordAura.tryRefillPearl(t)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.RefillPearls then return false end
    if s.refillPending or s.offhandSwap then return false end
    if t < (s.refillNextAt or 0) then return false end
    local source = SwordAura.findBackpackByIds({ "ender_pearl" })
    if not source then return false end
    local target = SwordAura.freeHotbarSlot()
    if not target then return false end
    s.refillNextAt = t + 0.4
    if SwordAura.invSwap(source, target) then
        s.refillPending = {
            kind = "pearl", itemId = "ender_pearl", source = source, target = target,
            untilAt = t + 0.8,
        }
        s.refillAttempts = (s.refillAttempts or 0) + 1
        logEvent(string.format("SwordAura：补货 ender_pearl 背包槽 %d → 快捷栏槽 %d", source, target))
    end
    return false
end

function SwordAura.maybePearl(t, cand)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.AutoPearl or s.potionTask or s.breakingWeb or s.pearlInFlight then return false end
    if state.autoEat.active then return false end
    if t - (s.lastPearlAt or -10) < acNum(cfg.PearlCooldown, 1.4) then return false end
    if s.offhandSwap or s.refillPending then return false end
    local health = acLocalHealth() or 20
    if health <= acNum(cfg.PearlChaseMinHealth, 8.0) then return false end
    local slot = SwordAura.findHotbarByIds({ "ender_pearl" })
    if not slot then
        SwordAura.tryRefillPearl(t)
        return false
    end
    local eye
    local okEye, e = pcall(Movement.getEyePosition_5)
    if okEye and typeof(e) == "Vector3" then eye = e else return false end
    local pos = localFightPosition()
    if not pos then return false end
    local targetView = nil
    local targetPos = nil
    local vel = s.targetVel or Vector3.zero
    if cand then
        targetView = cand.view
        targetPos = targetView.position
        vel = SwordAura.getViewVelocity(targetView, t)
        local d = (targetPos - pos).Magnitude
        if d < acNum(cfg.PearlMinRange, 5.5) or d > acNum(cfg.PearlMaxRange, 28.0) then
            return false
        end
    else
        local best, bestD = nil, math.huge
        local minR = acNum(cfg.PearlMinRange, 5.5)
        local maxR = acNum(cfg.PearlMaxRange, 28.0)
        if s.lockId and t < (s.lockUntil or 0) then
            local lv = EntityRenderer.getEntityView(s.lockId)
            if lv and targetAllowed(lv, pos) and (tonumber(lv.health) or 0) > 0 then
                local d = (lv.position - pos).Magnitude
                if d >= minR and d <= maxR then
                    local dir = lv.position - eye
                    local blockD = blockStopDistance(eye, dir.Unit, d)
                    if not blockD or blockD >= d - 0.4 then
                        best, bestD = lv, d
                    end
                end
            end
        end
        if not best then
            for _, v in ipairs(EntityRenderer.getEntityViewList_5()) do
                if targetAllowed(v, pos) and (tonumber(v.health) or 0) > 0 then
                    local d = (v.position - pos).Magnitude
                    if d >= minR and d <= maxR and d < bestD then
                        local dir = v.position - eye
                        local blockD = blockStopDistance(eye, dir.Unit, d)
                        if not blockD or blockD >= d - 0.4 then
                            best, bestD = v, d
                        end
                    end
                end
            end
        end
        if not best then return false end
        targetView, targetPos, vel = best, best.position, SwordAura.getViewVelocity(best, t)
    end
    if not targetView or not targetPos then return false end
    local aimPos, _, _, aimFlight = SwordAura.pearlAimPoint(eye, targetPos, vel, 0.12)
    if not aimPos then return false end
    s.lastPearlAt = t
    s.pearlTries = (s.pearlTries or 0) + 1
    s.phase = "potion"
    s.potionTask = {
        kind = "pearl", slot = slot, itemId = "ender_pearl", step = "release",
        stepAt = t, restoreSlot = SwordAura.bestSwordSlot() or acSelectedSlot(),
        aimMode = "point", aimPos = aimPos,
        aimTargetId = targetView.id, aimLeadTime = 0.12,
        pearlFlight = aimFlight,
        prevYaw = okCamera and Camera and Camera.getYaw and select(2, pcall(Camera.getYaw)) or nil,
        prevPitch = okCamera and Camera and Camera.getPitch and select(2, pcall(Camera.getPitch)) or nil,
    }
    SwordAura.setUse(false)
    SwordAura.setSprint(false)
    SwordAura.stopMove()
    s.jumpAt = 0
    s.fallAt = 0
    s.critShieldDropped = false
    return true
end

function SwordAura.onServerShieldBlock(entityId)
    local s = state.sword
    local localId = EntityRenderer.getLocalEntityId()
    if entityId == localId then
        s.shieldBlocks = s.shieldBlocks + 1
        return
    end
    if entityId == s.lastAttackTarget and now() - (s.lastAttackAt or -10) <= 0.5 then
        s.shieldBlocksByTarget = s.shieldBlocksByTarget + 1
        s.targetBlockAt = now()
        if CFG.SwordAura.AxeBreakShield and now() >= (s.axeCooldownUntil or 0) then
            s.axeUntil = now() + 2.5
            s.axeTargetId = entityId
            logEvent("SwordAura：目标用盾挡下攻击，准备换斧破盾")
        end
    end
end

function SwordAura.onServerShieldDisabled(entityId)
    local s = state.sword
    local localId = EntityRenderer.getLocalEntityId()
    if entityId == localId then
        -- 本作 server_shield_disabled 通常是斧头破盾后的“暂时禁用”而不是盾牌销毁：
        -- 物品还在副手，5 秒内不能再格挡。保持 offhandReady，期间别再举盾。
        s.shieldDisabledUntil = now() + 5.0
        s.shieldBreaks = s.shieldBreaks + 1
        SwordAura.setUse(false)
        logEvent("SwordAura：副手盾牌被禁用约 5 秒")
    elseif entityId == s.axeTargetId then
        s.axeUntil = 0
        s.axeCooldownUntil = now() + 4.5
        logEvent("SwordAura：目标盾牌已破，切回剑")
    end
end

function SwordAura.onServerCriticalHit(entityId, attacker)
    local s = state.sword
    local localId = EntityRenderer.getLocalEntityId()
    local recent = entityId == s.lastAttackTarget and now() - (s.lastAttackAt or -10) <= 0.6
    if recent then
        s.crits = s.crits + 1
        if attacker == LP then s.critsByPlayer = s.critsByPlayer + 1 end
        if CFG.Debug then
            logEvent("SwordAura：暴击命中 " .. tostring(entityId))
        end
    elseif entityId == localId then
        s.critsTaken = s.critsTaken + 1
    end
end

function SwordAura.shutdown()
    local s = state.sword
    if s.potionTask then
        pcall(SwordAura.finishPotion, now(), nil)
    end
    if s.setupActive then
        local slot = s.setupSwordSlot or SwordAura.bestSwordSlot() or s.mainSlotAtEnable
        if slot then pcall(SwordAura.selectMainSlot, slot, now()) end
    end
    pcall(SwordAura.pause)
    s.active = false
    s.setupActive = false
    s.setup = "none"
    s.eatWaitSince = nil
    s.mine = nil
    s.nav = nil
    s.pearlInFlight = nil
    s.waterOverlapCell = nil
    s.waterStepTarget = nil
end

function SwordAura.setEnabled(v)
    CFG.SwordAura.Enabled = v and true or false
    if not CFG.SwordAura.Enabled then
        pcall(SwordAura.shutdown)
    end
    return CFG.SwordAura.Enabled
end

function SwordAura.buildTab(Window)
    local cfg = CFG.SwordAura
    local tab = Window:Tab({ Title = "剑", Icon = "sword" })
    local sec = tab:Section({ Title = "SwordAura（全自动暴力剑）" })
    sec:Toggle({
        Title = "启用 SwordAura",
        Desc = "V 键开关。自动暴击跳打、副手盾牌、药水、金苹果和走位；开启时优先于 KillAura/长矛/重锤",
        Value = cfg.Enabled, Flag = "BPKA_SwordOn",
        Callback = function(v) SwordAura.setEnabled(v) end,
    })
    sec:Keybind({
        Title = "开关按键", Value = cfg.Key,
        Callback = function(k) cfg.Key = k end,
    })
    sec:Slider({
        Title = "攻击距离",
        Desc = "眼睛到碰撞盒入口；游戏基础近战距离 3.0。超过服务端上限的设置在实战里可能打不中",
        Step = 0.1, IsTextbox = true,
        Value = { Min = 2, Max = 4, Default = cfg.AttackRange },
        Callback = function(v) cfg.AttackRange = v end,
    })
    sec:Slider({
        Title = "追踪范围",
        Desc = "findTarget 搜索/贴近范围；已锁定目标还可追到“追击范围”。真正出手仍受攻击距离限制",
        Step = 0.5, IsTextbox = true,
        Value = { Min = 3, Max = 48, Default = cfg.SearchRange },
        Callback = function(v) cfg.SearchRange = v end,
    })
    sec:Toggle({
        Title = "自动暴击（跳劈）",
        Desc = "参考 LiquidBounce Criticals Smart：提前起跳、等满蓄力且下落/停冲刺时出手。水/卡住时自动退回普通攻击",
        Value = cfg.Crit, Flag = "BPKA_SwordCrit",
        Callback = function(v) cfg.Crit = v end,
    })
    sec:Slider({
        Title = "提前起跳",
        Desc = "蓄力还剩这么多秒就起跳，让满蓄力和下落同时到位；越小越晚跳，越大越容易提前落地",
        Step = 0.01, IsTextbox = true,
        Value = { Min = 0.20, Max = 0.50, Default = cfg.PreJumpLead },
        Callback = function(v) cfg.PreJumpLead = v end,
    })
    sec:Toggle({
        Title = "自动副手盾牌",
        Desc = "开战时把盾牌换到副手，攻击间隙举盾、出手前收盾；副手盾不重置主手蓄力。与“图腾自动切换”配合，由 SwordAura 统一管理副手",
        Value = cfg.AutoShield, Flag = "BPKA_SwordShield",
        Callback = function(v) cfg.AutoShield = v end,
    })
    sec:Toggle({
        Title = "图腾自动切换",
        Desc = "血量低、盾被斧头禁用、或没有盾时，把图腾换到副手；安全且盾可用时换回盾。盾/图腾都用背包槽 41 直接互换，不切主手",
        Value = cfg.AutoTotemSwap, Flag = "BPKA_SwordTotemSwap",
        Callback = function(v) cfg.AutoTotemSwap = v end,
    })
    sec:Slider({
        Title = "图腾血量",
        Desc = "血量不高于这个值时，副手优先图腾",
        Step = 0.5, IsTextbox = true,
        Value = { Min = 2, Max = 18, Default = cfg.TotemHealth },
        Callback = function(v) cfg.TotemHealth = v end,
    })
    sec:Slider({
        Title = "换回盾牌的血量",
        Desc = "血量回到这个值以上、且盾没被禁用时，副手换回盾（避免图腾和盾来回切换）",
        Step = 0.5, IsTextbox = true,
        Value = { Min = 4, Max = 20, Default = cfg.ShieldRestoreHealth },
        Callback = function(v) cfg.ShieldRestoreHealth = v end,
    })
    sec:Toggle({
        Title = "自动走位",
        Desc = "贴近目标、绕圈、贴脸后撤；出手和跳劈时自动停冲刺以避免冲刺攻击丢暴击",
        Value = cfg.AutoStrafe, Flag = "BPKA_SwordStrafe",
        Callback = function(v) cfg.AutoStrafe = v end,
    })
    sec:Toggle({
        Title = "自动移动",
        Desc = "用游戏触摸移动输入朝目标走；关闭后只原地转向/攻击，不替你移动",
        Value = cfg.Move, Flag = "BPKA_SwordMove",
        Callback = function(v) cfg.Move = v end,
    })
    sec:Toggle({
        Title = "自动药水",
        Desc = "力量/迅捷效果消失或快结束时朝脚下丢喷溅药水；优先 strong，快捷栏没有时从背包补到空槽",
        Value = cfg.AutoPotion, Flag = "BPKA_SwordPotion",
        Callback = function(v) cfg.AutoPotion = v end,
    })
    sec:Toggle({
        Title = "自动末影珍珠",
        Desc = "目标较远或有远处的可打目标时，预测落点并扔珍珠贴近；不会在低血量时用珍珠追人",
        Value = cfg.AutoPearl, Flag = "BPKA_SwordPearl",
        Callback = function(v) cfg.AutoPearl = v end,
    })
    sec:Toggle({
        Title = "自动蜘蛛网",
        Desc = "目标在 3~4.2 格内且落点可放时，往目标脚下放蜘蛛网减速；贴近目标时优先砍人，不放网",
        Value = cfg.AutoCobweb, Flag = "BPKA_SwordCobweb",
        Callback = function(v) cfg.AutoCobweb = v end,
    })
    sec:Toggle({
        Title = "用水冲蜘蛛网",
        Desc = "自己被困在蜘蛛网里时优先切水桶，朝相邻格倒水让水流冲掉网；没有水桶/放不下时回退用剑破网",
        Value = cfg.UseWaterWeb, Flag = "BPKA_SwordWaterWeb",
        Callback = function(v) cfg.UseWaterWeb = v end,
    })
    sec:Toggle({
        Title = "自动金苹果",
        Desc = "SwordAura 开启时也允许 AutoGapple 低血吃苹果；阈值/冷却用“辅助”页的设置",
        Value = cfg.AutoGapple, Flag = "BPKA_SwordGapple",
        Callback = function(v) cfg.AutoGapple = v end,
    })
    sec:Slider({
        Title = "安全进食距离",
        Desc = "这个距离内有目标时不吃金苹果，且进食中目标靠近会立刻取消；0=不限制（会像以前一样打断动作）",
        Step = 0.5, IsTextbox = true,
        Value = { Min = 0, Max = 16, Default = cfg.EatSafeRange },
        Callback = function(v) cfg.EatSafeRange = v end,
    })
    sec:Slider({
        Title = "残血强制进食",
        Desc = "血量不高于此值时无视安全距离，允许金苹果打断去保命；0=永不强制",
        Step = 0.5, IsTextbox = true,
        Value = { Min = 0, Max = 12, Default = cfg.EatForceHealth },
        Callback = function(v) cfg.EatForceHealth = v end,
    })
    sec:Toggle({
        Title = "药水自动补货",
        Desc = "快捷栏没有对应药水时，把背包里的 strong/普通药水交换到空快捷栏槽",
        Value = cfg.RefillPotions, Flag = "BPKA_SwordRefill",
        Callback = function(v) cfg.RefillPotions = v end,
    })
    sec:Toggle({
        Title = "珍珠自动补货",
        Desc = "快捷栏没有珍珠时，把背包里的珍珠补到空快捷栏槽",
        Value = cfg.RefillPearls, Flag = "BPKA_SwordPearlRefill",
        Callback = function(v) cfg.RefillPearls = v end,
    })
    sec:Toggle({
        Title = "斧头破盾",
        Desc = "服务端发 server_shield_block 说明目标挡下了我们的剑时，换斧头打掉它的盾",
        Value = cfg.AxeBreakShield, Flag = "BPKA_SwordAxe",
        Callback = function(v) cfg.AxeBreakShield = v end,
    })
    sec:Toggle({
        Title = "3D A* 寻路",
        Desc = "目标在上下层或隔墙时，用三维 A* 规划平走/跳台阶/下落/搭桥/垫高；到达攻击距离后交给正常剑击",
        Value = cfg.AutoNav, Flag = "BPKA_SwordNav",
        Callback = function(v) cfg.AutoNav = v end,
    })
    sec:Toggle({
        Title = "静默搭路",
        Desc = "寻路需要桥面/垫脚时，先发 client_request_place_block 在路径前方放方块，等服务器确认后再走；不切本地主手",
        Value = cfg.AutoBuild, Flag = "BPKA_SwordBuild",
        Callback = function(v) cfg.AutoBuild = v end,
    })
    sec:Toggle({
        Title = "Scaffold 预搭",
        Desc = "参考 open-zio 的 Scaffold Offset：沿 A* 路径把后面的桥面提前放好，边移动边铺；延迟和最大预搭见配置",
        Value = cfg.ScaffoldBridge, Flag = "BPKA_SwordScaffold",
        Callback = function(v) cfg.ScaffoldBridge = v end,
    })
    sec:Toggle({
        Title = "Scaffold Tower",
        Desc = "参考 open-zio 的 Scaffold Tower：原地跳起时只按跳、不按方向，落地就在脚下续块；连续垫高时跳过重新对中",
        Value = cfg.ScaffoldTower, Flag = "BPKA_SwordTower",
        Callback = function(v) cfg.ScaffoldTower = v end,
    })
    sec:Toggle({
        Title = "隔墙挖方块",
        Desc = "目标被方块挡住且阻挡块在可挖范围内时，自动切镐/斧按游戏破坏协议挖开；不可挖时回退寻路",
        Value = cfg.AutoMine, Flag = "BPKA_SwordMine",
        Callback = function(v) cfg.AutoMine = v end,
    })
    sec:Slider({
        Title = "寻路范围",
        Desc = "水平超过这个距离先正常追击；靠近后才启动 A*。完整路径超出搜索边界/展开预算时，参考 Baritone 的最佳节点回退为 path.partial 段，走到段尾后从新位置续算；一次寻路最多尝试的方块数由 BuildMaxBlocks 限制",
        Step = 1, IsTextbox = true,
        Value = { Min = 8, Max = 48, Default = cfg.NavRange },
        Callback = function(v) cfg.NavRange = v end,
    })
    sec:Slider({
        Title = "最多搭路方块",
        Desc = "一次 A* 路径最多消耗/尝试放置多少块，防止目标在高处时无限垫高",
        Step = 1, IsTextbox = true,
        Value = { Min = 4, Max = 64, Default = cfg.BuildMaxBlocks },
        Callback = function(v) cfg.BuildMaxBlocks = v end,
    })
    sec:Toggle({
        Title = "3D 调试渲染",
        Desc = "总开关：在游戏场景里画 A* 路径、搭路预览、目标框、挖墙/水源和距离圈；渲染物 CanQuery/CanCollide=false，不参与游戏射线和碰撞",
        Value = cfg.Render, Flag = "BPKA_Render",
        Callback = function(v) cfg.Render = v end,
    })
    sec:Toggle({
        Title = "A* 路径",
        Desc = "绿=走 黄=跳 蓝=下落 青=搭桥 橙=垫高；当前步大一些，终点白色竖标",
        Value = cfg.RenderPath, Flag = "BPKA_RenderPath",
        Callback = function(v) cfg.RenderPath = v end,
    })
    sec:Toggle({
        Title = "搭路方块预览",
        Desc = "把路径上要放的桥面/垫脚方块先画成半透明方块；等待服务器确认的格会变白",
        Value = cfg.RenderBuild, Flag = "BPKA_RenderBuild",
        Callback = function(v) cfg.RenderBuild = v end,
    })
    sec:Toggle({
        Title = "目标框 / 追踪线",
        Desc = "当前目标位置画红框，并从眼睛连一条红线；目标脚下有红色标记",
        Value = cfg.RenderTarget, Flag = "BPKA_RenderTarget",
        Callback = function(v) cfg.RenderTarget = v end,
    })
    sec:Toggle({
        Title = "挖墙 / 水源",
        Desc = "正在挖的阻挡块画紫框，待收回的水源画蓝框，身体所在水源画黄框",
        Value = cfg.RenderMine, Flag = "BPKA_RenderMine",
        Callback = function(v)
            cfg.RenderMine = v
            cfg.RenderWater = v
        end,
    })
    sec:Toggle({
        Title = "珍珠瞄准线",
        Desc = "珍珠任务有瞄准点时，从眼睛连一条粉线并在落点画粉色小方块",
        Value = cfg.RenderPearl, Flag = "BPKA_RenderPearl",
        Callback = function(v) cfg.RenderPearl = v end,
    })
    sec:Toggle({
        Title = "攻击距离圈",
        Desc = "脚下画一个当前 AttackRange 的画面圈，方便确认近战距离；纯提示，不改变判定",
        Value = cfg.RenderRange, Flag = "BPKA_RenderRange",
        Callback = function(v) cfg.RenderRange = v end,
    })
    sec:Toggle({
        Title = "蜘蛛网标记",
        Desc = "自己身体所在格的蜘蛛网画紫色框",
        Value = cfg.RenderWeb, Flag = "BPKA_RenderWeb",
        Callback = function(v) cfg.RenderWeb = v end,
    })
    sec:Paragraph({
        Title = "渲染图例",
        Desc = "A*：绿=走、黄=跳、蓝=下落、青=搭桥、橙=垫高、白=当前/终点；搭路预览同动作色，待确认白；红=当前目标/追踪线；紫=挖墙或蜘蛛网；蓝=水源；黄=身体所在水源；粉=珍珠命中落点；金圈=攻击距离。渲染不写入任何网络/移动/背包操作。",
    })
    sec:Paragraph({
        Title = "机制",
        Desc = "暴击：提前起跳，满蓄力且下落/停冲刺时出手，攻击间隔用 AttackStrength 门控，并提前收盾。副手：盾/图腾都通过背包槽 41 互换，不切主手；图腾在低血/盾禁用时自动上，安全后换盾。药水：走游戏 ItemUseController(useItem) 低头丢脚下。珍珠：按 ArrowPhysics 的珍珠轨迹预测落点，出手前再次按目标当前速度重算；一颗没落地/超时前不再丢下一颗。蜘蛛网：可放可破；寻路用 5x5 本地格网按身体宽度避网，被困优先水冲再剑破，空桶会回填水源。目标锁：被网住或刚放网的目标保持锁定，搜索范围默认 32、锁定追击到 48。3D 寻路：A* 平走/跳台阶/下落/搭桥/垫高；桥面先放等服务器确认，参考 open-zio Scaffold 做路径前方预搭和原地 Tower。隔墙：优先挖掉阻挡块；不可挖再绕。金苹果：复用 AutoGapple 的安全距离限制；残血强制进食会中断寻路保命。自动水晶/锚光环仍优先接管。",
    })
end

function SwordAura.update(t, dt)
    local cfg = CFG.SwordAura
    local s = state.sword
    if not cfg.Enabled then
        if s.active or s.useHeld or s.moving or s.potionTask or s.sprintHeld then
            SwordAura.shutdown()
        end
        return false
    end
    if not SwordAura.envReady() then
        SwordAura.pause()
        s.active = false
        return true
    end
    if not s.active then
        s.active = true
        s.mainSlotAtEnable = acSelectedSlot()
        s.weaponChangedAt = 0
        if CFG.Debug then logEvent("SwordAura：启动") end
    end
    SwordAura.tickRefill(t)
    SwordAura.trackVelocities(t)
    local posNow = localFightPosition()
    if posNow then
        if s.lastPos and s.lastPosAt and t > s.lastPosAt then
            local pdt = t - s.lastPosAt
            local jump = (posNow - s.lastPos).Magnitude
            if pdt > 0.005 and jump > 2.0 + 8.0 * pdt and jump <= 60
                and t - (s.lastPearlAt or -10) < 2.5 then
                s.pearlHits = (s.pearlHits or 0) + 1
                s.pearlInFlight = nil
                if CFG.Debug then
                    logEvent(string.format("末影珍珠命中/瞬移 %.1f 格", jump))
                end
            end
        end
        s.lastPos = posNow
        s.lastPosAt = t
    end
    if s.pearlInFlight and t >= (s.pearlInFlight.maxUntil or 0) then
        s.pearlInFlight = nil
    end

    -- 蜘蛛网优先：被困时取消投掷/攻击序列，先破网。
    local webCell = SwordAura.webbedCell()
    local webbed = webCell ~= nil and cfg.BreakWeb == true
    if webbed then
        if s.potionTask and s.potionTask.kind ~= "water" then
            pcall(SwordAura.finishPotion, t, "被蜘蛛网困住")
        end
        if s.phase == "critJump" or s.phase == "critFall" or s.phase == "direct" then
            s.phase = "idle"
            s.jumpAt = 0
            s.fallAt = 0
            s.critShieldDropped = true
        end
        if s.mine then s.mine = nil end
        if s.nav then SwordAura.navClear(t) end
        s.edgeWaitSince = nil
        s.breakingWeb = true
        s.webSeenAt = t
    else
        s.breakingWeb = false
        s.webBreak = nil
    end

    if s.potionTask and (not webbed or s.potionTask.kind == "water") then
        SwordAura.tickPotionTask(t)
        if s.potionTask then return true end
    end

    local shieldReady = SwordAura.offhandUpdate(t)

    local cand = SwordAura.findTarget(t, math.max(1, acNum(cfg.SearchRange, 32.0)))
    local view = cand and cand.view or nil
    local prevId = s.targetId
    if view then
        SwordAura.updateTargetView(t, view, prevId)
        s.targetId = view.id
        s.entry = cand.entry
        local pos = localFightPosition()
        s.dist = pos and (view.position - pos).Magnitude or nil
        state.target = view
        if prevId and view.id ~= prevId and CFG.Debug then
            local oldView = EntityRenderer.getEntityView(prevId)
            local oldWeb = oldView and SwordAura.isViewWebbed(oldView) or false
            logEvent("SwordAura：切换目标 " .. tostring(prevId) .. " -> " .. tostring(view.id)
                .. " oldWeb=" .. tostring(oldWeb))
        end
        if s.lockId ~= view.id then
            s.lockId = view.id
            s.lockUntil = t + 1.0
        elseif t >= (s.lockUntil or 0) then
            s.lockUntil = t + 1.0
        end
        s.targetBlocked = SwordAura.attackLineBlocked(cand)
        if SwordAura.isViewWebbed(view) then
            s.lockId = view.id
            s.lockUntil = math.max(s.lockUntil or 0, t + 4.0)
        end
    else
        s.targetId = nil
        s.entry = nil
        s.dist = nil
        s.targetView = nil
        s.targetVel = Vector3.zero
        s.targetPos = nil
        s.targetBlocked = false
        state.target = nil
    end

    if webbed then
        s.phase = "idle"
        s.jumpAt = 0
        s.fallAt = 0
        SwordAura.setUse(false)
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        -- 刚倒完水，先给水流一点时间把网冲掉；这段时间不要再切道具/攻击。
        if s.webWaterCell and t < (s.webWaterUntil or 0) then
            return true
        end
        if SwordAura.startWaterWeb(t, webCell) then
            return true
        end
        SwordAura.breakWebTick(t)
        return true
    end

    if state.autoEat.active then
        SwordAura.pause()
        return true
    end
    if s.waterPickupCell then
        if SwordAura.maybeFillWater(t) then
            return true
        end
        if s.waterOverlapCell then
            if SwordAura.waterStepOut(t, s.waterOverlapCell) then
                return true
            end
        end
        if s.waterPickupCell and t < (s.waterRecoverUntil or 0) then
            -- 刚倒完水：优先等服务器把水桶同步为空并收回水源，期间原地举盾。
            SwordAura.stopMove()
            local holdShield = cfg.AutoShield and shieldReady and s.offhandReady
                and s.entry ~= nil and s.entry <= acNum(cfg.BlockRange, 4.0)
            SwordAura.setUse(holdShield)
            return true
        end
    end
    if s.mine and not cand then
        s.mine = nil
        if s.phase == "mine" then s.phase = "idle" end
    end
    if not cand and s.nav then
        SwordAura.navClear(t)
    end
    if cand then
        local myPosNav = localFightPosition()
        local vertical = myPosNav and math.abs(cand.view.position.Y - myPosNav.Y) > 1.8 or false
        local navTried = false
        if s.nav or vertical then
            navTried = true
            if SwordAura.navUpdate(t, cand) then
                return true
            end
        end
        if s.targetBlocked and not vertical then
            if SwordAura.mineUpdate(t, cand) then
                return true
            end
            if not navTried then
                navTried = true
                if SwordAura.navUpdate(t, cand) then
                    return true
                end
            end
        end
        if s.targetBlocked then
            if SwordAura.mineUpdate(t, cand) then
                return true
            end
        end
    end

    if not cand then
        -- 没有近处目标时用末影珍珠追远处的敌人。
        if SwordAura.maybePearl(t, nil) then
            return true
        end
        s.phase = "idle"
        s.mine = nil
        s.jumpAt = 0
        s.fallAt = 0
        s.critShieldDropped = false
        s.edgeWaitSince = nil
        SwordAura.setUse(false)
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        return true
    end

    if cfg.Rotation then
        SwordAura.faceTarget(cand)
    else
        s.facingYaw = nil
    end
    pcall(Hud.touch, view, t)

    if SwordAura.wantsGapple(t) then
        s.phase = "idle"
        s.jumpAt = 0
        s.fallAt = 0
        s.critShieldDropped = false
        SwordAura.setUse(false)
        SwordAura.setSprint(false)
        SwordAura.stopMove()
        return true
    end

    local axeMode = SwordAura.axeMode(t)
    if s.phase == "idle" then
        local wantSlot
        if axeMode then
            wantSlot = SwordAura.axeSlot()
        end
        if not wantSlot then
            wantSlot = SwordAura.bestSwordSlot()
        end
        if wantSlot and acSelectedSlot() ~= wantSlot then
            SwordAura.selectMainSlot(wantSlot, t)
        end
    end
    s.charge = SwordAura.charge()

    local melee = s.entry ~= nil and s.entry <= acNum(cfg.AttackRange, 3.0) + 0.35
    if s.phase == "idle" and not melee then
        if SwordAura.maybePearl(t, cand) then return true end
        if SwordAura.maybeStartPotion(t) then return true end
        if SwordAura.maybeCobweb(t, cand) then return true end
    end

    SwordAura.applyMovement(t, cand, cfg)

    local wantShield = cfg.AutoShield and shieldReady and s.offhandReady and not s.setupActive
    if wantShield then
        wantShield = s.entry ~= nil and s.entry <= acNum(cfg.BlockRange, 4.0)
    end
    if s.phase == "critFall" or s.phase == "direct" then wantShield = false end
    if s.phase == "critJump" and s.critShieldDropped then wantShield = false end
    if t < (s.shieldDisabledUntil or 0) then wantShield = false end
    if s.offhandReleaseBlocking or s.offhandSwap then wantShield = false end
    SwordAura.setUse(wantShield)

    SwordAura.tickAttack(t, cand, cfg)
    return true
end

pcall(function()
    if getgenv().__BPKA then getgenv().__BPKA.sword = SwordAura end
end)

-- ─────────────────────────────────────────────────────
-- 5. 事件 / 主循环
-- ─────────────────────────────────────────────────────
local conns = {}
local function addConn(conn)
    if conn then conns[#conns + 1] = conn end
end
local netConns = {}
local function onNet(name, fn)
    if not (okNet and Network.Connect) then return end
    pcall(Network.Connect, name, fn)
    netConns[#netConns + 1] = { name = name, fn = fn }
end

onNet("server_attack_sound", function(entityId, sound)
    if entityId ~= EntityRenderer.getLocalEntityId() then return end
    -- 手动攻击时如果 KA 没有当前目标，用准星目标显示信息卡；KA 静默时不覆盖自己的目标。
    if state.target then return end
    if okCombat and CombatCtrl.getTargetedEntity_5 then
        local ok, view = pcall(CombatCtrl.getTargetedEntity_5)
        if ok and view then
            Hud.touch(view, now())
        end
    end
end)

onNet("server_shield_block", function(entityId)
    pcall(SwordAura.onServerShieldBlock, entityId)
end)

onNet("server_shield_disabled", function(entityId)
    pcall(SwordAura.onServerShieldDisabled, entityId)
end)

onNet("server_critical_hit", function(entityId, attacker)
    pcall(SwordAura.onServerCriticalHit, entityId, attacker)
end)

onNet("server_mace_smash", function(entityId, position)
    local localId = EntityRenderer.getLocalEntityId()
    if localId == nil or tostring(entityId) ~= tostring(localId) then return end
    state.mace.smashHits = state.mace.smashHits + 1
    state.mace.lastSmashAt = now()
    if CFG.Debug then
        logEvent("重锤 smash 命中 targetPos=" .. tostring(position))
    end
end)

-- 记录每发烟花的剩余加速 tick（zio：已有烟花加速时不再补新的火箭）。
onNet("server_rocket_boost", function(rocketId, entityId, ticksLeft)
    local localId = EntityRenderer.getLocalEntityId()
    if localId == nil or tostring(entityId) ~= tostring(localId) then return end
    local ticks = tonumber(ticksLeft)
    if not ticks or ticks < 0 then return end
    state.mace.rocketBoostExpires[rocketId] = now() + ticks / TICK_RATE
end)

-- zio Instant：CrystalRenderer 先收到 spawn，本脚本随后标记；下一 tick 立即评估引爆。
onNet("server_crystal_spawned", function(id, position)
    state.acUrgentSpawn = true
    state.acUrgentSpawnAt = now()
    state.acInstantSpawns = (state.acInstantSpawns or 0) + 1
    state.acSpawnAtById = state.acSpawnAtById or {}
    if type(id) == "number" then
        state.acSpawnAtById[id] = now()
    end
end)

-- 游戏内 3D 调试渲染：A* 路径、搭路预览、目标框、挖墙块、水源、珍珠瞄准和攻击距圈。
-- 渲染部件独立放在 BPKA_Render，CanQuery/CanCollide/CanTouch 关闭，避免影响游戏射线和碰撞。
function SwordAura.renderEnsure()
    local s = state.sword
    if s.renderFolder and s.renderFolder.Parent then return s.renderFolder end
    local ok, folder = pcall(function()
        local old = workspace:FindFirstChild("BPKA_Render")
        if old then old:Destroy() end
        local f = Instance.new("Folder")
        f.Name = "BPKA_Render"
        f.Parent = workspace
        return f
    end)
    if not (ok and folder) then return nil end
    s.renderFolder = folder
    s.renderParts = {}
    return folder
end

function SwordAura.renderNewPart(folder)
    local p = Instance.new("Part")
    p.Name = "BPKA_R"
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Massless = true
    p.Material = Enum.Material.Neon
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Transparency = 1
    p.Size = Vector3.new(0.2, 0.2, 0.2)
    p.Parent = folder
    return p
end

function SwordAura.renderDestroy()
    local s = state.sword
    if s.renderFolder then
        pcall(function() s.renderFolder:Destroy() end)
    end
    s.renderFolder = nil
    s.renderParts = nil
    s.renderNextAt = 0
    s.renderErr = nil
end

function SwordAura.renderUpdate(t)
    local s = state.sword
    local cfg = CFG.SwordAura
    if not cfg.Enabled or not cfg.Render then
        if s.renderParts then
            for _, p in ipairs(s.renderParts) do
                if p and p.Parent then p.Transparency = 1 end
            end
        end
        return
    end
    if t < (s.renderNextAt or 0) then return end
    s.renderNextAt = t + 0.05
    local folder = SwordAura.renderEnsure()
    if not folder then return end

    local prims = {}
    local maxPrims = 260
    local lineW = 0.055
    local scale = (okCfg and tonumber(GameCfg.studsPerBlock)) or 3
    if scale <= 0 then scale = 3 end
    local C = {
        walk = Color3.fromRGB(90, 255, 140),
        jump = Color3.fromRGB(255, 225, 80),
        drop = Color3.fromRGB(100, 170, 255),
        bridge = Color3.fromRGB(0, 230, 255),
        pillar = Color3.fromRGB(255, 150, 60),
        goal = Color3.fromRGB(255, 255, 255),
        target = Color3.fromRGB(255, 70, 70),
        mine = Color3.fromRGB(255, 60, 220),
        water = Color3.fromRGB(60, 160, 255),
        waterOverlap = Color3.fromRGB(255, 220, 80),
        step = Color3.fromRGB(140, 255, 180),
        range = Color3.fromRGB(255, 215, 80),
        web = Color3.fromRGB(180, 100, 255),
        pearl = Color3.fromRGB(255, 100, 220),
    }
    local function addBox(center, size, color, transp)
        if #prims >= maxPrims then return end
        center = center * scale
        size = size * scale
        prims[#prims + 1] = {
            size = size,
            cframe = CFrame.new(center),
            color = color,
            transp = transp or 0.5,
        }
    end
    local function addLine(a, b, thickness, color, transp)
        if #prims >= maxPrims then return end
        a = a * scale
        b = b * scale
        thickness = thickness * scale
        local delta = b - a
        local len = delta.Magnitude
        if len < 0.04 then return end
        local x = delta / len
        local up = math.abs(x.Y) > 0.99 and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0)
        local y = x:Cross(up)
        if y.Magnitude < 0.01 then y = x:Cross(Vector3.new(1, 0, 0)) end
        if y.Magnitude < 0.01 then return end
        y = y.Unit
        local z = x:Cross(y).Unit
        prims[#prims + 1] = {
            size = Vector3.new(len, thickness, thickness),
            cframe = CFrame.fromMatrix((a + b) * 0.5, x, y, z),
            color = color,
            transp = transp or 0.5,
        }
    end

    local pos = localFightPosition()
    local okEye, eye = pcall(Movement.getEyePosition_5)
    if not okEye or typeof(eye) ~= "Vector3" then eye = nil end

    if cfg.RenderPath and s.nav and s.nav.path and #s.nav.path > 0 then
        local path = s.nav.path
        local idx = math.max(1, math.min(s.nav.index or 1, #path))
        local function nodePos(n)
            return Vector3.new(n.x + 0.5, n.y + 0.5, n.z + 0.5)
        end
        for i = idx, #path do
            local n = path[i]
            local p = nodePos(n)
            local col = (i == idx) and C.goal or (C[n.action] or C.walk)
            local sz = (i == idx) and 0.42 or 0.28
            addBox(p, Vector3.new(sz, sz, sz), col, (i == idx) and 0.12 or 0.35)
            if i > idx then
                addLine(nodePos(path[i - 1]), p, lineW, col, 0.22)
            end
        end
        local goal = nodePos(path[#path])
        addBox(goal + Vector3.new(0, 0.85, 0), Vector3.new(0.5, 2.0, 0.5), C.goal, 0.62)
        if cfg.RenderBuild then
            for i = idx + 1, #path do
                local n = path[i]
                if n.buildCell and (n.action == "bridge" or n.action == "pillar") then
                    local col = (n.action == "bridge") and C.bridge or C.pillar
                    addBox(n.buildCell + Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.92, 0.92, 0.92), col, 0.74)
                end
            end
            if s.nav.waitBuildCell then
                addBox(s.nav.waitBuildCell + Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.96, 0.96, 0.96), C.goal, 0.38)
            end
            if s.nav.pillar and s.nav.pillar.buildCell then
                addBox(s.nav.pillar.buildCell + Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.96, 0.96, 0.96), C.pillar, 0.42)
            end
        end
    end

    if cfg.RenderTarget and state.target and state.target.position then
        local tv = state.target.position
        local center = tv + Vector3.new(0, 0.9, 0)
        addBox(center, Vector3.new(0.72, 1.8, 0.72), C.target, 0.82)
        addBox(tv + Vector3.new(0, 0.06, 0), Vector3.new(0.9, 0.06, 0.9), C.target, 0.55)
        if eye then addLine(eye, center, lineW * 0.7, C.target, 0.52) end
    end

    if cfg.RenderMine and s.mine and s.mine.cell then
        local c = s.mine.cell + Vector3.new(0.5, 0.5, 0.5)
        addBox(c, Vector3.new(0.97, 0.97, 0.97), C.mine, 0.62)
        if eye then addLine(eye, c, lineW * 0.7, C.mine, 0.42) end
    end

    if cfg.RenderWater then
        if s.waterPickupCell then
            addBox(s.waterPickupCell + Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.96, 0.96, 0.96), C.water, 0.64)
        end
        if s.waterOverlapCell then
            addBox(s.waterOverlapCell + Vector3.new(0.5, 0.5, 0.5), Vector3.new(1.0, 1.0, 1.0), C.waterOverlap, 0.42)
        end
        if s.waterStepTarget then
            addBox(s.waterStepTarget + Vector3.new(0.5, 0.08, 0.5), Vector3.new(0.62, 0.12, 0.62), C.step, 0.38)
        end
    end

    if cfg.RenderPearl and s.potionTask and s.potionTask.kind == "pearl" and s.potionTask.aimPos then
        addBox(s.potionTask.aimPos, Vector3.new(0.34, 0.34, 0.34), C.pearl, 0.15)
        if eye then addLine(eye, s.potionTask.aimPos, lineW * 0.8, C.pearl, 0.46) end
    end

    if cfg.RenderWeb then
        local okW, web = pcall(SwordAura.webbedCell)
        if okW and web then
            addBox(web + Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.96, 0.96, 0.96), C.web, 0.56)
        end
    end

    if cfg.RenderRange and pos then
        local range = acNum(cfg.AttackRange, 3.0)
        local y = pos.Y + 0.06
        local segments = 28
        for i = 0, segments - 1 do
            local a = (i / segments) * math.pi * 2
            local b = ((i + 1) / segments) * math.pi * 2
            addLine(
                Vector3.new(pos.X + math.cos(a) * range, y, pos.Z + math.sin(a) * range),
                Vector3.new(pos.X + math.cos(b) * range, y, pos.Z + math.sin(b) * range),
                lineW * 0.65,
                C.range,
                0.58
            )
        end
    end

    local parts = s.renderParts
    if not parts then
        parts = {}
        s.renderParts = parts
    end
    for i = 1, #prims do
        local p = parts[i]
        if not p or p.Parent ~= folder then
            p = SwordAura.renderNewPart(folder)
            parts[i] = p
        end
        local pr = prims[i]
        p.Size = pr.size
        p.CFrame = pr.cframe
        p.Color = pr.color
        p.Transparency = pr.transp
    end
    for i = #prims + 1, #parts do
        local p = parts[i]
        if p and p.Parent then p.Transparency = 1 end
    end
end

-- 如果准星目标死亡/受伤则不在这里处理，Hud.tick 通过血量变化检测动画。

getgenv().__BPKA_cleanup = function()
    state.stopped = true
    pcall(function() autoGappleFinish(now(), false, "脚本卸载") end)
    pcall(Mace.abortAll, "脚本卸载")
    pcall(noKnockbackRestore)
    pcall(acRestoreSlot)
    pcall(acReset)
    pcall(AN.restoreSlot)
    pcall(AN.reset)
    pcall(SwordAura.shutdown)
    pcall(SwordAura.renderDestroy)
    pcall(Hud.destroy)
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    conns = {}
    if okNet and Network.Disconnect then
        for _, c in ipairs(netConns) do
            pcall(Network.Disconnect, c.name, c.fn)
        end
        netConns = {}
    end
    if getgenv().__BPKA_Window then
        pcall(function() getgenv().__BPKA_Window:Destroy() end)
        getgenv().__BPKA_Window = nil
    end
    getgenv().__BPKA_cleanup = nil
end

addConn(RunService.Heartbeat:Connect(function(dt)
    if state.stopped then return end
    local t = now()
    local ok, err = xpcall(function()
        if not (okER and okMove and okNet and okRay and okPhysics) then return end
        -- SwordAura 关闭（可能是直接改了 CFG/UI）时，即使主循环不再进入它的分支，
        -- 也要把举盾/冲刺/移动/选中的药水槽释放掉。
        if not CFG.SwordAura.Enabled and state.sword
            and (state.sword.active or state.sword.useHeld or state.sword.moving
                or state.sword.potionTask or state.sword.sprintHeld) then
            pcall(SwordAura.shutdown)
        end
        local autoEating = false
        local okAuto, autoErr = xpcall(function()
            noKnockbackUpdate()
            autoEating = autoGappleUpdate(t)
            if not autoEating then autoTotemUpdate(t) end
        end, function(e)
            return tostring(e) .. " | " .. tostring(debug.traceback())
        end)
        if not okAuto then
            state.autoErr = autoErr
            logThrottled("auto_tick_err", "自动辅助报错: " .. tostring(autoErr), 5)
            warn("[BPKA] 自动辅助报错: " .. tostring(autoErr))
        end
        if autoEating then
            -- 正在吃金苹果：主手被占用，暂停 KillAura / CrystalAura 的切槽和发包。
            if state.sword and (state.sword.active or state.sword.useHeld) then
                pcall(SwordAura.pause)
            end
            pcall(Mace.abortAll, "进食暂停")
            state.acPending = nil
            state.anPending = nil
            if CFG.AutoCrystal.Enabled then state.acWasEnabled = true end
            if CFG.AnchorAura.Enabled then state.anWasEnabled = true end
        elseif CFG.AutoCrystal.Enabled then
            -- 自动水晶接管：它自己选目标、转向、切槽和发水晶包。
            if state.sword and (state.sword.active or state.sword.useHeld) then
                pcall(SwordAura.pause)
            end
            if state.anWasEnabled then
                state.anWasEnabled = false
                pcall(AN.restoreSlot)
                pcall(AN.reset)
            end
            pcall(Mace.abortAll, "水晶接管")
            local okAc, acErr = xpcall(function()
                acTick(t, dt)
            end, function(e)
                return tostring(e) .. " | " .. tostring(debug.traceback())
            end)
            if not okAc then
                state.acErr = acErr
                logThrottled("ac_tick_err", "自动水晶报错: " .. tostring(acErr), 5)
                warn("[BPKA] 自动水晶报错: " .. tostring(acErr))
            end
            state.acWasEnabled = true
        elseif CFG.AnchorAura.Enabled then
            -- 锚光环接管：CrystalAura 关闭后才会进入；自行选目标、切槽、放置/充能/引爆。
            if state.sword and (state.sword.active or state.sword.useHeld) then
                pcall(SwordAura.pause)
            end
            if state.acWasEnabled then
                state.acWasEnabled = false
                pcall(acRestoreSlot)
                pcall(acReset)
            end
            pcall(Mace.abortAll, "锚光环接管")
            local okAn, anErr = xpcall(function()
                AN.tick(t, dt)
            end, function(e)
                return tostring(e) .. " | " .. tostring(debug.traceback())
            end)
            if not okAn then
                state.anErr = anErr
                logThrottled("an_tick_err", "锚光环报错: " .. tostring(anErr), 5)
                warn("[BPKA] 锚光环报错: " .. tostring(anErr))
            end
            state.anWasEnabled = true
        elseif CFG.SwordAura.Enabled then
            -- 全自动暴力剑：自己控制主手武器/副手盾、移动、用药和暴击跳打。
            if state.mace and state.mace.autoPhase ~= "idle" then
                pcall(Mace.abortAll, "SwordAura 接管")
            end
            state.spearAimId = nil
            local okSword, swordErr = xpcall(function()
                SwordAura.update(t, dt)
            end, function(e)
                return tostring(e) .. " | " .. tostring(debug.traceback())
            end)
            if not okSword then
                state.swordErr = swordErr
                logThrottled("sword_tick_err", "SwordAura 报错: " .. tostring(swordErr), 5)
                warn("[BPKA] SwordAura 报错: " .. tostring(swordErr))
                pcall(SwordAura.shutdown)
            end
        else
            if state.acWasEnabled then
                state.acWasEnabled = false
                pcall(acRestoreSlot)
                pcall(acReset)
            end
            if state.anWasEnabled then
                state.anWasEnabled = false
                pcall(AN.restoreSlot)
                pcall(AN.reset)
            end
            local maceHandled = false
            local okMace, maceErr = xpcall(function()
                if Mace.autoUpdate(t) then
                    maceHandled = true
                    return
                end
                if (CFG.MaceAura.Enabled or state.mace.auraPrevSlot ~= nil) and Mace.auraUpdate(t) then
                    maceHandled = true
                end
            end, function(e)
                return tostring(e) .. " | " .. tostring(debug.traceback())
            end)
            if not okMace then
                state.mace.lastErr = maceErr
                logThrottled("mace_tick_err", "重锤逻辑报错: " .. tostring(maceErr), 5)
                pcall(Mace.abortAll, "异常")
                maceHandled = true
            end
            if not maceHandled then
                local spearHandled = false
                if CFG.SpearAura.Enabled then
                    local okSpear, spearErr = xpcall(function()
                        spearHandled = SpearAura.update(t, dt)
                    end, function(e)
                        return tostring(e) .. " | " .. tostring(debug.traceback())
                    end)
                    if not okSpear then
                        state.spearErr = spearErr
                        logThrottled("spear_tick_err", "长矛逻辑报错: " .. tostring(spearErr), 5)
                        spearHandled = true
                    end
                end
                if not spearHandled then
                    local active = CFG.Enabled and ((not CFG.Hold) or state.keyDown)
                    local cand = nil
                    if active then
                        cand = findTarget(t)
                        state.target = cand and cand.view or nil
                        if cand then
                            rotateCamera(cand, dt)
                            if localCanAttack() then
                                fireTarget(cand, t)
                            end
                        end
                    else
                        state.target = nil
                        state.lockedId = nil
                    end
                    if cand then
                        Hud.touch(cand.view, t)
                    end
                end
            end
        end
        -- 从当前选中物品变化时记录（调试用）
        local itemId = selectedItemId()
        if itemId ~= state.lastItemId then
            state.lastItemId = itemId
        end
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok and not state.err then
        state.err = err
        warn("[BPKA] 循环报错: " .. tostring(err))
    end
end))

addConn(UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == Enum.KeyCode[CFG.Key] then
        if CFG.Hold then
            state.keyDown = true
        else
            CFG.Enabled = not CFG.Enabled
            if not CFG.Enabled then state.lockedId = nil end
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.AutoCrystal.Key] then
        CFG.AutoCrystal.Enabled = not CFG.AutoCrystal.Enabled
        if not CFG.AutoCrystal.Enabled then
            state.acPending = nil
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.AnchorAura.Key] then
        CFG.AnchorAura.Enabled = not CFG.AnchorAura.Enabled
        if not CFG.AnchorAura.Enabled then
            state.anPending = nil
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.MaceAura.Key] then
        CFG.MaceAura.Enabled = not CFG.MaceAura.Enabled
        if not CFG.MaceAura.Enabled then
            pcall(Mace.restoreAura, "按键关闭")
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.AutoMace.Key] then
        CFG.AutoMace.Enabled = not CFG.AutoMace.Enabled
        if not CFG.AutoMace.Enabled then
            pcall(Mace.abortAuto, "按键关闭", false)
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.SpearAura.Key] then
        CFG.SpearAura.Enabled = not CFG.SpearAura.Enabled
        if not CFG.SpearAura.Enabled then
            state.spearAimId = nil
        end
    elseif input.KeyCode == Enum.KeyCode[CFG.SwordAura.Key] then
        SwordAura.setEnabled(not CFG.SwordAura.Enabled)
    end
end))
addConn(UIS.InputEnded:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == Enum.KeyCode[CFG.Key] and CFG.Hold then
        state.keyDown = false
        state.lockedId = nil
    end
end))

addConn(RunService.RenderStepped:Connect(function()
    if state.stopped then return end
    local ok, err = xpcall(function()
        Hud.tick(os.clock())
    end, function(e)
        return tostring(e) .. " | " .. tostring(debug.traceback())
    end)
    if not ok then Hud.tickErr = err end
    local okR, errR = pcall(SwordAura.renderUpdate, os.clock())
    if not okR then state.sword.renderErr = errR end
end))

-- ─────────────────────────────────────────────────────
-- 6. UI（WindUI）
-- ─────────────────────────────────────────────────────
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
    else
        libNote = "fail: " .. tostring(lib)
        warn("[BPKA] WindUI 加载失败: " .. tostring(lib))
    end
end

local Window = nil
if WindUI then
    local okW, win = pcall(function()
        return WindUI:CreateWindow({
            Title = "BLOCK PVP · KillAura",
            Icon = "crosshair",
            Folder = "BPKA",
            Size = UDim2.fromOffset(480, 420),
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
        getgenv().__BPKA_Window = Window
        ConfigStore.hookWindowTabs(Window)

        local tab = Window:Tab({ Title = "光环", Icon = "crosshair" })
        local sec = tab:Section({ Title = "KillAura" })
        sec:Toggle({
            Title = "启用 KillAura",
            Desc = "自动攻击最近目标；G 键开关",
            Value = CFG.Enabled,
            Flag = "BPKA_KaOn",
            Callback = function(v) CFG.Enabled = v end,
        })
        sec:Keybind({ Title = "开关按键", Value = CFG.Key, Callback = function(k) CFG.Key = k end })
        sec:Toggle({ Title = "按住才生效", Value = CFG.Hold, Callback = function(v) CFG.Hold = v end })
        sec:Dropdown({
            Title = "攻击模式",
            Desc = "静默 = 镜头不动、只发瞄准包；旋转 = 镜头真实转过去",
            Values = { "静默", "旋转" },
            Value = CFG.View,
            Flag = "BPKA_View",
            Callback = function(v) CFG.View = v end,
        })
        sec:Slider({
            Title = "旋转平滑",
            Desc = "仅旋转模式；0=立即对准，越大越慢",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0, Max = 0.9, Default = CFG.RotateSmooth },
            Callback = function(v) CFG.RotateSmooth = v end,
        })
        sec:Slider({
            Title = "范围（blocks）",
            Desc = "眼睛到目标碰撞盒；游戏基础近战距离 3，向前移动可略增",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 6, Default = CFG.Reach },
            Callback = function(v) CFG.Reach = v end,
        })
        sec:Toggle({
            Title = "只打视线能到的",
            Desc = "用游戏方块射线检查遮挡（会忽略水/流体）",
            Value = CFG.LosOnly, Callback = function(v) CFG.LosOnly = v end,
        })
        sec:Toggle({
            Title = "间隔抖动",
            Desc = "在攻击间隔上追加 0~8% 随机",
            Value = CFG.Jitter, Callback = function(v) CFG.Jitter = v end,
        })
        sec:Toggle({
            Title = "挥臂动画",
            Desc = "每次出手调用游戏的挥臂（含 client_request_swing_5）",
            Value = CFG.Swing, Callback = function(v) CFG.Swing = v end,
        })

        -- 配置保存：打开面板即可看到“配置”页；保存/加载的是完整 CFG + 全部带值控件。
        -- 用 do 包起来，避免这些 UI 临时局部变量占满主 chunk 的 200 个 local 寄存器。
        do
        local cfgTab = Window:Tab({ Title = "配置", Icon = "save" })
        local cfgSec = cfgTab:Section({ Title = "本地配置（完整保存）" })
        local profileNames = {}
        if ConfigStore.available() then
            pcall(ConfigStore.ensureDirs)
            profileNames = ConfigStore.list()
        else
            cfgSec:Paragraph({
                Title = "文件保存不可用",
                Desc = "当前执行器缺少 writefile/readfile/isfile/isfolder/makefolder/listfiles/delfile，配置保存会失败。",
            })
        end
        local selectedProfile = profileNames[1]
        local draftName = selectedProfile or ""
        local pendingDelete, pendingAt = nil, 0
        local nameInput, profileDropdown
        local refreshProfileList, saveConfigButton, loadConfigButton
        local refreshConfigButton, deleteConfigButton

        local function notifyConfig(title, content, icon)
            if WindUI and type(WindUI.Notify) == "function" then
                pcall(function()
                    WindUI:Notify({
                        Title = title,
                        Content = content,
                        Icon = icon or "check",
                        Duration = 5,
                    })
                end)
            end
        end

        refreshProfileList = function(preferred)
            if ConfigStore.available() then
                pcall(ConfigStore.ensureDirs)
                profileNames = ConfigStore.list()
            else
                profileNames = {}
            end
            if not profileDropdown then return end
            pcall(function() profileDropdown:Refresh(profileNames) end)
            local pick = nil
            if preferred and table.find(profileNames, preferred) then
                pick = preferred
            elseif selectedProfile and table.find(profileNames, selectedProfile) then
                pick = selectedProfile
            elseif #profileNames > 0 then
                pick = profileNames[1]
            end
            if pick then
                pcall(function() profileDropdown:Select(pick) end)
                selectedProfile = pick
                draftName = pick
                if nameInput then nameInput:Set(pick) end
            else
                selectedProfile = nil
                draftName = ""
                pcall(function() profileDropdown:Select(nil) end)
                if nameInput then nameInput:Set("") end
            end
        end

        nameInput = cfgSec:Input({
            Title = "配置名",
            Desc = "输入新名字=另存；用下拉框里的同名=覆盖。保存全部 CFG 字段和当前 UI 状态",
            Placeholder = "例如：PVP-远距离",
            Value = draftName,
            Type = "Text",
            BPKA_Ignore = true,
            Callback = function(v) draftName = v end,
        })

        profileDropdown = cfgSec:Dropdown({
            Title = "已保存配置",
            Desc = "来自 BPKA/configs；选中后点“加载所选配置”",
            Values = profileNames,
            Value = selectedProfile,
            BPKA_Ignore = true,
            Callback = function(v)
                selectedProfile = v
                draftName = v or ""
                pendingDelete = nil
                if nameInput then nameInput:Set(v or "") end
            end,
        })

        local function currentInputName()
            local v = nameInput and nameInput.Value or draftName
            v = tostring(v or "")
            if #v == 0 then v = selectedProfile or "" end
            return v
        end

        saveConfigButton = cfgSec:Button({
            Title = "保存当前配置",
            Icon = "save",
            Callback = function()
                pendingDelete = nil
                local ok, err, info = ConfigStore.save(currentInputName())
                if ok then
                    refreshProfileList(info.name)
                    notifyConfig(
                        "配置已保存",
                        string.format("%s\n字段 %d · UI %d · %d 字节\n%s",
                            info.name, info.leaves, info.ui, info.bytes, info.path)
                    )
                else
                    notifyConfig("保存失败", tostring(err), "alert-triangle")
                end
            end,
        })

        loadConfigButton = cfgSec:Button({
            Title = "加载所选配置",
            Icon = "folder",
            Callback = function()
                pendingDelete = nil
                if not selectedProfile or selectedProfile == "" then
                    notifyConfig("先选择配置", "请先在上面的“已保存配置”下拉框里选择一项。", "alert-triangle")
                    return
                end
                local ok, err, info = ConfigStore.load(selectedProfile)
                if ok then
                    refreshProfileList(info.name)
                    local sync = string.format("字段 %d · UI %d/%d",
                        info.leaves, info.uiApplied or 0, info.uiTotal or 0)
                    if (info.uiSkipped or 0) > 0 then
                        sync = sync .. string.format("（%d 个控件未匹配）", info.uiSkipped)
                    end
                    notifyConfig("配置已加载", info.name .. "\n" .. sync)
                else
                    notifyConfig("加载失败", tostring(err), "alert-triangle")
                end
            end,
        })

        refreshConfigButton = cfgSec:Button({
            Title = "刷新配置列表",
            Icon = "refresh",
            Callback = function()
                pendingDelete = nil
                refreshProfileList(nil)
                notifyConfig("配置列表已刷新", string.format("找到 %d 个已保存配置。", #profileNames))
            end,
        })

        deleteConfigButton = cfgSec:Button({
            Title = "删除所选配置",
            Icon = "trash",
            Callback = function()
                if not selectedProfile or selectedProfile == "" then
                    notifyConfig("先选择配置", "请先选择要删除的配置。", "alert-triangle")
                    return
                end
                local nowClock = os.clock()
                if pendingDelete ~= selectedProfile or nowClock - pendingAt > 5 then
                    pendingDelete = selectedProfile
                    pendingAt = nowClock
                    notifyConfig("确认删除", "5 秒内再点一次“删除所选配置”确认删除：" .. selectedProfile, "alert-triangle")
                    return
                end
                local deletedName = selectedProfile
                local ok, err = ConfigStore.delete(deletedName)
                pendingDelete = nil
                if ok then
                    refreshProfileList(nil)
                    notifyConfig("配置已删除", deletedName)
                else
                    notifyConfig("删除失败", tostring(err), "alert-triangle")
                end
            end,
        })

        cfgSec:Paragraph({
            Title = "说明",
            Desc = "保存位置：BPKA/configs（执行器本地目录）。存入完整的 CFG 递归数据（含所有嵌套表、键位、开关、数值）和全部窗口取值控件状态；写入后立即 readfile 回读并递归比对，失败会提示。加载时完整覆盖 CFG，再补齐本版本新增的默认字段，然后同步 UI。文件名为配置名的十六进制，避免中文/空格路径问题。删除需要 5 秒内点两次确认。",
        })

        getgenv().__BPKA_CONFIG_UI = {
            nameInput = nameInput,
            dropdown = profileDropdown,
            save = saveConfigButton,
            load = loadConfigButton,
            refresh = refreshConfigButton,
            delete = deleteConfigButton,
            list = function() return ConfigStore.list() end,
        }
        end

        local tgt = Window:Tab({ Title = "目标", Icon = "users" })
        local tgtSec = tgt:Section({ Title = "目标选择" })
        tgtSec:Dropdown({
            Title = "目标类型", Values = { "全部", "玩家", "假人", "怪物" },
            Value = CFG.Target, Flag = "BPKA_Target",
            Callback = function(v)
                CFG.Target = v
                state.lockedId = nil
            end,
        })
        tgtSec:Dropdown({
            Title = "优先级", Values = { "最近", "血最少", "准星最近", "随机" },
            Value = CFG.Priority, Flag = "BPKA_Priority",
            Callback = function(v)
                CFG.Priority = v
                state.lockedId = nil
            end,
        })
        tgtSec:Toggle({
            Title = "锁定目标",
            Desc = "锁定后不因优先级变化而切换，目标死亡/超出范围/被遮挡才重选",
            Value = CFG.Lock, Flag = "BPKA_Lock",
            Callback = function(v)
                CFG.Lock = v
                state.lockedId = nil
            end,
        })
        tgtSec:Paragraph({
            Title = "说明",
            Desc = "游戏是自定义实体（非 Roblox Humanoid）。目标列表来自 EntityRenderer，过滤死亡/隐身/观战/安全区 PvP 规则；进场前用游戏方块射线判遮挡。",
        })

        local maceTab = Window:Tab({ Title = "重锤", Icon = "crosshair" })
        local maceSec = maceTab:Section({ Title = "重锤光环（MaceAura）" })
        maceSec:Toggle({
            Title = "启用重锤光环",
            Desc = "下落够高时自动切/用 Mace 打敌人；J 键开关。只在真实下落判定，不伪造高度",
            Value = CFG.MaceAura.Enabled, Flag = "BPKA_MaceAuraOn",
            Callback = function(v)
                CFG.MaceAura.Enabled = v
                if not v then pcall(Mace.restoreAura, "面板关闭") end
            end,
        })
        maceSec:Keybind({ Title = "开关按键", Value = CFG.MaceAura.Key, Callback = function(k) CFG.MaceAura.Key = k end })
        maceSec:Toggle({
            Title = "自动切锤",
            Desc = "离地且附近有目标时自动切到最合适的 Mace；关闭则只用手里的锤",
            Value = CFG.MaceAura.AutoSwitch, Flag = "BPKA_MaceAutoSwitch",
            Callback = function(v) CFG.MaceAura.AutoSwitch = v end,
        })
        maceSec:Dropdown({
            Title = "锤选择",
            Desc = "自动 = 高护甲优先 Breach，否则优先 Density/WindBurst",
            Values = { "自动", "破甲", "密度", "风爆" },
            Value = CFG.MaceAura.Mode, Flag = "BPKA_MaceMode",
            Callback = function(v) CFG.MaceAura.Mode = v end,
        })
        maceSec:Slider({
            Title = "最小下落",
            Desc = "至少下落这么多格才出手；游戏 smash 最低 1.5",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 1.5, Max = 8, Default = CFG.MaceAura.MinFall },
            Callback = function(v) CFG.MaceAura.MinFall = v end,
        })
        maceSec:Slider({
            Title = "最小蓄力",
            Desc = "0=立刻打，1=满蓄力；切槽会重置蓄力，建议 0.5 左右",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0, Max = 1, Default = CFG.MaceAura.MinCharge },
            Callback = function(v) CFG.MaceAura.MinCharge = v end,
        })
        maceSec:Toggle({
            Title = "落地恢复槽位",
            Desc = "自动切到 Mace 后，落地且仍安全时切回原先手里的物品",
            Value = CFG.MaceAura.RestoreSlot, Flag = "BPKA_MaceRestore",
            Callback = function(v) CFG.MaceAura.RestoreSlot = v end,
        })
        maceSec:Paragraph({
            Title = "说明",
            Desc = "MaceAura 不负责起跳/风弹；它只在真实离地并下落时切锤/用锤。注意：无击飞/击退若开着，会同时挂起手动 Wind Orb 的自弹速度；要用自动重锤让脚本临时放行，或先在辅助页关闭 NoKnockback 的 Velocity。",
        })

        local maceAutoSec = maceTab:Section({ Title = "自动重锤（AutoMace）" })
        maceAutoSec:Toggle({
            Title = "启用自动重锤",
            Desc = "默认鞘翅：自动追击（含空中目标）、贴近后下砸、命中后空中再追；U 键开关",
            Value = CFG.AutoMace.Enabled, Flag = "BPKA_AutoMaceOn",
            Callback = function(v)
                CFG.AutoMace.Enabled = v
                if not v then pcall(Mace.abortAuto, "面板关闭", false) end
            end,
        })
        maceAutoSec:Keybind({ Title = "开关按键", Value = CFG.AutoMace.Key, Callback = function(k) CFG.AutoMace.Key = k end })
        maceAutoSec:Dropdown({
            Title = "起飞方式",
            Desc = "鞘翅 = 自动双击跳滑翔 + 烟花；风弹 = 旧的 Wind Orb 朝脚下丢",
            Values = { "鞘翅", "风弹" },
            Value = CFG.AutoMace.LaunchMode, Flag = "BPKA_AutoMaceLaunch",
            Callback = function(v)
                CFG.AutoMace.LaunchMode = v
                pcall(Mace.abortAuto, "切换起飞方式", false)
            end,
        })
        maceAutoSec:Slider({
            Title = "鞘翅搜索距离",
            Desc = "鞘翅模式按实际距离找最近目标并持续锁定；目标类型仍由“目标”页决定",
            Step = 1, IsTextbox = true,
            Value = { Min = 8, Max = 256, Default = CFG.AutoMace.ElytraRange },
            Callback = function(v) CFG.AutoMace.ElytraRange = v end,
        })
        maceAutoSec:Slider({
            Title = "飞行高度",
            Desc = "追击时想把位置保持在目标上方多少格；只用于追，不会在过远时提前停滑翔",
            Step = 1, IsTextbox = true,
            Value = { Min = 4, Max = 32, Default = CFG.AutoMace.Height },
            Callback = function(v) CFG.AutoMace.Height = v end,
        })
        maceAutoSec:Slider({
            Title = "俯冲高度",
            Desc = "比目标高至少这么多格才停滑翔俯冲；调低更容易打天上目标，调高下落伤害更高",
            Step = 1, IsTextbox = true,
            Value = { Min = 2, Max = 24, Default = CFG.AutoMace.AttackHeight },
            Callback = function(v) CFG.AutoMace.AttackHeight = v end,
        })
        maceAutoSec:Slider({
            Title = "俯冲水平距离",
            Desc = "到目标上方这个水平距离内才切入俯冲；飞行途中不会在半路换胸甲",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 2, Max = 12, Default = CFG.AutoMace.AttackRange },
            Callback = function(v) CFG.AutoMace.AttackRange = v end,
        })
        maceAutoSec:Slider({
            Title = "最多烟花",
            Desc = "每一段滑翔最多用几发；命中后空中重新展开滑翔翼会重新计数",
            Step = 1, IsTextbox = true,
            Value = { Min = 2, Max = 64, Default = CFG.AutoMace.MaxRockets },
            Callback = function(v) CFG.AutoMace.MaxRockets = v end,
        })
        maceAutoSec:Slider({
            Title = "追击超时",
            Desc = "单段追击最长时间；超时保持滑翔落地，不会半路换甲",
            Step = 1, IsTextbox = true,
            Value = { Min = 5, Max = 60, Default = CFG.AutoMace.ChaseTimeout },
            Callback = function(v) CFG.AutoMace.ChaseTimeout = v end,
        })
        maceAutoSec:Slider({
            Title = "烟花间隔",
            Desc = "两次 client_request_item_use 之间的最短时间",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0.15, Max = 1, Default = CFG.AutoMace.RocketInterval },
            Callback = function(v) CFG.AutoMace.RocketInterval = v end,
        })
        maceAutoSec:Toggle({
            Title = "自动装备滑翔翼",
            Desc = "胸甲不是滑翔翼时，把快捷栏里的滑翔翼装上胸甲；不替换已有滑翔翼装备",
            Value = CFG.AutoMace.EquipGlider, Flag = "BPKA_AutoMaceGlider",
            Callback = function(v) CFG.AutoMace.EquipGlider = v end,
        })
        maceAutoSec:Toggle({
            Title = "下砸前换胸甲停滑翔",
            Desc = "实测滑翔中重锤不触发 smash；zio 做法是接近攻击范围时换快捷栏胸甲停滑翔，再切回 Mace 真实下落。没有备用胸甲时会继续滑翔下砸但没有 smash",
            Value = CFG.AutoMace.StopGliding, Flag = "BPKA_AutoMaceStopGlide",
            Callback = function(v) CFG.AutoMace.StopGliding = v end,
        })
        maceAutoSec:Toggle({
            Title = "zio 智能下砸（规划）",
            Desc = "移植 open-zio 的 AttackStrikePlanner：高于目标 Height 或头顶有方块后，枚举目标周围路点，用游戏自己的 MovementPhysics 仿真下落轨迹，按下落距离和命中 tick 选最优路线。关闭则用旧的 AttackHeight/AttackRange 逻辑",
            Value = CFG.AutoMace.Smart, Flag = "BPKA_AutoMaceSmart",
            Callback = function(v) CFG.AutoMace.Smart = v end,
        })
        maceAutoSec:Slider({
            Title = "飞行抬头角",
            Desc = "zio 飞行时固定抬头这个角度（水平距离 <12 时朝反向 yaw 减速），靠烟花上升；进入下砸后由规划器接管视角",
            Step = 1, IsTextbox = true,
            Value = { Min = 45, Max = 90, Default = CFG.AutoMace.Angle },
            Callback = function(v) CFG.AutoMace.Angle = v end,
        })
        maceAutoSec:Slider({
            Title = "换甲提前tick",
            Desc = "规划器算出多少 tick 后进入攻击范围时提前换胸甲（本作换胸甲/切回 Mace 要等属性同步）。越小越接近 zio 的 0~1，但可能来不及换完；越大越早停滑翔",
            Step = 1, IsTextbox = true,
            Value = { Min = 0, Max = 14, Default = CFG.AutoMace.SwapLead },
            Callback = function(v) CFG.AutoMace.SwapLead = v end,
        })
        maceAutoSec:Slider({
            Title = "风弹起跳范围",
            Desc = "仅风弹模式：目标离你超过该距离时不自动丢风弹",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 6, Default = CFG.AutoMace.TargetRange },
            Callback = function(v) CFG.AutoMace.TargetRange = v end,
        })
        maceAutoSec:Dropdown({
            Title = "锤选择",
            Desc = "自动 = 高护甲优先 Breach，否则优先 Density/WindBurst",
            Values = { "自动", "破甲", "密度", "风爆" },
            Value = CFG.AutoMace.Mode, Flag = "BPKA_AutoMaceMode",
            Callback = function(v) CFG.AutoMace.Mode = v end,
        })
        maceAutoSec:Slider({
            Title = "最小下落",
            Desc = "真实下落至少这么多格才出手；鞘翅俯冲和风弹都适用",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 1.5, Max = 8, Default = CFG.AutoMace.MinFall },
            Callback = function(v) CFG.AutoMace.MinFall = v end,
        })
        maceAutoSec:Slider({
            Title = "风弹最低蓄力",
            Desc = "仅风弹模式：切到 Mace 后等蓄力到该值再打",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0, Max = 1, Default = CFG.AutoMace.MinCharge },
            Callback = function(v) CFG.AutoMace.MinCharge = v end,
        })
        maceAutoSec:Slider({
            Title = "鞘翅下砸蓄力",
            Desc = "换胸甲后再握锤，本地蓄力从 0 开始；设太高会错过下落窗口。默认 0=能打就打",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0, Max = 1, Default = CFG.AutoMace.ElytraMinCharge },
            Callback = function(v) CFG.AutoMace.ElytraMinCharge = v end,
        })
        maceAutoSec:Toggle({
            Title = "落地后继续",
            Desc = "落地后仍发现目标就再来一轮（鞘翅/风弹均适用）",
            Value = CFG.AutoMace.Chain, Flag = "BPKA_AutoMaceChain",
            Callback = function(v) CFG.AutoMace.Chain = v end,
        })
        maceAutoSec:Toggle({
            Title = "命中后空中继续追",
            Desc = "锤中后如果目标还活着且仍在范围内，不等落地，立即重新展开滑翔翼追上去再锤",
            Value = CFG.AutoMace.Reengage, Flag = "BPKA_AutoMaceReengage",
            Callback = function(v) CFG.AutoMace.Reengage = v end,
        })
        maceAutoSec:Toggle({
            Title = "风爆连击",
            Desc = "锤选择=自动且有带风爆的 Mace 时优先选它：命中被弹起后立即展开滑翔翼，借上升速度继续追着锤。要破甲伤害可关掉或把锤选择设为破甲",
            Value = CFG.AutoMace.WindBurstChain, Flag = "BPKA_AutoMaceWindBurst",
            Callback = function(v) CFG.AutoMace.WindBurstChain = v end,
        })
        maceAutoSec:Toggle({
            Title = "结束恢复槽位",
            Desc = "关闭或序列结束时切回开始前的槽位",
            Value = CFG.AutoMace.RestoreSlot, Flag = "BPKA_AutoMaceRestore",
            Callback = function(v) CFG.AutoMace.RestoreSlot = v end,
        })
        maceAutoSec:Paragraph({
            Title = "判定 / 兼容",
            Desc = "v3.0 移植 open-zio：AutoMace 双击跳滑翔 → 抬头 Angle 飞行，目标水平距离 <12 时 yaw 反向 180° → 离目标超过 10 格且身上没有烟花加速时才补火箭 → 高于目标 Height 或头顶有方块进入 striking → StrikePlanner 用本作 MovementPhysics 按 tick 仿真（重力、滑翔、火箭、碰撞）选命中路线 → 到攻击范围换胸甲停滑翔 → Aura/KillAura 用 Mace 下落 smash → 命中后重新展开滑翔翼继续追。旧版实测滑翔中 server_mace_smash=0、换胸甲后触发 smash；v3.0 规划器待游戏实测。",
        })
        maceAutoSec:Paragraph({
            Title = "提示",
            Desc = "需要快捷栏有烟花、Mace 和备用胸甲；胸甲要是滑翔翼。练习用 AI 机器人时把“目标”页设为“怪物”或“全部”，真人对战设为“玩家”；游戏里可用 /kit mace 快速切换 Mace 训练套装。风弹模式仍保持旧的本地切槽/蓄力逻辑。自动重锤与自动水晶同时开启时当前自动水晶优先。",
        })

        local spearTab = Window:Tab({ Title = "长矛", Icon = "sword" })
        local spearSec = spearTab:Section({ Title = "SpearAura（长矛）" })
        spearSec:Toggle({
            Title = "启用长矛光环",
            Desc = "按本作 SpearController/SpearReach 计算长矛直线命中并发送 client_request_spear_jab；会命中线段上所有符合目标类型/过滤的实体（最多 16 个）",
            Value = CFG.SpearAura.Enabled, Flag = "BPKA_SpearOn",
            Callback = function(v)
                CFG.SpearAura.Enabled = v
                if not v then state.spearAimId = nil end
            end,
        })
        spearSec:Keybind({ Title = "开关按键", Value = CFG.SpearAura.Key, Callback = function(k) CFG.SpearAura.Key = k end })
        spearSec:Slider({
            Title = "搜索范围",
            Desc = "寻找目标的范围；实际命中仍按长矛 attackRange（minReach 2 / maxReach 4.5 + 移动加成 + hitboxMargin）",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 2, Max = 8, Default = CFG.SpearAura.Range },
            Callback = function(v) CFG.SpearAura.Range = v end,
        })
        spearSec:Toggle({
            Title = "瞄准转镜头",
            Desc = "把镜头转向目标中心再发长矛包；关闭则直接用当前镜头方向计算命中",
            Value = CFG.SpearAura.Rotation, Flag = "BPKA_SpearRotate",
            Callback = function(v) CFG.SpearAura.Rotation = v end,
        })
        spearSec:Toggle({
            Title = "自动切到长矛",
            Desc = "手里不是长矛时自动选快捷栏里的第一把长矛；关闭则只在手持长矛时生效",
            Value = CFG.SpearAura.AutoSwitch, Flag = "BPKA_SpearSwitch",
            Callback = function(v) CFG.SpearAura.AutoSwitch = v end,
        })
        spearSec:Toggle({
            Title = "挥臂动画",
            Desc = "发包前调用游戏 ViewmodelController.swing_5()",
            Value = CFG.SpearAura.Swing, Flag = "BPKA_SpearSwing",
            Callback = function(v) CFG.SpearAura.Swing = v end,
        })
        spearSec:Paragraph({
            Title = "说明",
            Desc = "长矛 kit 为 /kit spearmace：diamond_spear@lunge3,sharpness5 + 两把 Mace + wind_charge。长矛的 minReach 为 2 格，贴脸小于 2 格打不到，需要保持距离；长矛命中使用游戏 AttackStrength 蓄力门控（约 1.05 秒/次）。与 KillAura 同时开启时长矛优先处理；若 AutoMace 正在自动重锤，则先由 AutoMace 接管。",
        })

        SwordAura.buildTab(Window)

        local acTab = Window:Tab({ Title = "水晶", Icon = "gem" })
        local acSec = acTab:Section({ Title = "CrystalAura（扫描 + 伤害评分）" })
        acSec:Toggle({
            Title = "启用自动水晶",
            Desc = "扫描已有水晶/底座，按对敌/自伤选最优动作；Place、Destroy、BasePlace 独立运行。C 键开关",
            Value = CFG.AutoCrystal.Enabled, Flag = "BPKA_AcOn",
            Callback = function(v)
                CFG.AutoCrystal.Enabled = v
                if not v then state.acPending = nil end
            end,
        })
        acSec:Keybind({ Title = "开关按键", Value = CFG.AutoCrystal.Key, Callback = function(k) CFG.AutoCrystal.Key = k end })
        acSec:Slider({
            Title = "目标范围",
            Desc = "只对范围内、满足当前目标类型/优先级/锁定的敌人启动",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 8, Default = CFG.AutoCrystal.TargetRange },
            Callback = function(v) CFG.AutoCrystal.TargetRange = v end,
        })
        acSec:Slider({
            Title = "放水晶距离",
            Desc = "眼睛到可点击面的距离；本作建筑 reach 4.5，超过会被客户端/服务端拒绝",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 4.5, Default = CFG.AutoCrystal.PlaceRange },
            Callback = function(v) CFG.AutoCrystal.PlaceRange = math.min(v, 4.5) end,
        })
        acSec:Slider({
            Title = "引爆距离",
            Desc = "眼睛到水晶碰撞盒的距离；服务端实际上限尚未单独实测",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 6, Default = CFG.AutoCrystal.BreakRange },
            Callback = function(v) CFG.AutoCrystal.BreakRange = v end,
        })
        acSec:Slider({
            Title = "最小对敌伤害",
            Desc = "护甲/保护减伤后的期望伤害，低于它不选这个位置",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 20, Default = CFG.AutoCrystal.MinEnemyDamage },
            Callback = function(v) CFG.AutoCrystal.MinEnemyDamage = v end,
        })
        acSec:Slider({
            Title = "最大自伤",
            Desc = "LiquidBounce 默认 2；本作满甲时自伤更高，默认 6 以保持可用",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 12, Default = CFG.AutoCrystal.MaxSelfDamage },
            Callback = function(v) CFG.AutoCrystal.MaxSelfDamage = v end,
        })
        acSec:Slider({
            Title = "最低血量保护",
            Desc = "预计自伤后生命不高于该值时不放/不炸",
            Step = 1, IsTextbox = true,
            Value = { Min = 1, Max = 20, Default = CFG.AutoCrystal.MinHealth },
            Callback = function(v) CFG.AutoCrystal.MinHealth = v end,
        })
        acSec:Toggle({
            Title = "必须比对敌更划算",
            Desc = "对敌伤害不高于自伤时跳过（LiquidBounce Efficient）",
            Value = CFG.AutoCrystal.Efficient, Flag = "BPKA_AcEff",
            Callback = function(v) CFG.AutoCrystal.Efficient = v end,
        })
        acSec:Toggle({
            Title = "防自杀",
            Desc = "低血量或预计会把自己炸到保护线以下时不行动",
            Value = CFG.AutoCrystal.AntiSuicide, Flag = "BPKA_AcAnti",
            Callback = function(v) CFG.AutoCrystal.AntiSuicide = v end,
        })
        acSec:Toggle({
            Title = "FacePlace 收残血",
            Desc = "zio：目标血量很低时把最低对敌伤害降到 0.6，允许低伤害水晶收尾",
            Value = CFG.AutoCrystal.FacePlace, Flag = "BPKA_AcFace",
            Callback = function(v) CFG.AutoCrystal.FacePlace = v end,
        })
        acSec:Slider({
            Title = "FacePlace 血量",
            Desc = "目标当前生命不高于该值时启用 FacePlace",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 1, Max = 12, Default = CFG.AutoCrystal.FacePlaceHealth },
            Callback = function(v) CFG.AutoCrystal.FacePlaceHealth = v end,
        })
        acSec:Toggle({
            Title = "致死绕过伤害上限",
            Desc = "zio：预计这一炸能直接击杀目标时，跳过 MinDamage / MaxSelfDamage / Efficient；防自杀仍然生效",
            Value = CFG.AutoCrystal.LethalBypass, Flag = "BPKA_AcLethal",
            Callback = function(v) CFG.AutoCrystal.LethalBypass = v end,
        })
        acSec:Toggle({
            Title = "图腾换命",
            Desc = "zio：自己会被炸死且目标必死、同时本地手持或副手有图腾时允许出手；只在防自杀触发且确实会死时生效",
            Value = CFG.AutoCrystal.TotemTrade, Flag = "BPKA_AcTotemTrade",
            Callback = function(v) CFG.AutoCrystal.TotemTrade = v end,
        })
        acSec:Toggle({
            Title = "预测目标/自身位置",
            Desc = "按当前速度外推（放 2 tick、引爆 1 tick、补底座 4 tick）",
            Value = CFG.AutoCrystal.Predict, Flag = "BPKA_AcPredict",
            Callback = function(v) CFG.AutoCrystal.Predict = v end,
        })
        acSec:Dropdown({
            Title = "转向模式",
            Desc = "真实转向=已验证；静默=镜头不动，按计算方向直接发水晶包、同帧执行（用户已确认可用）",
            Values = { "真实转向", "静默" },
            Value = CFG.AutoCrystal.Silent and "静默" or "真实转向",
            Flag = "BPKA_AcSilent",
            Callback = function(v)
                CFG.AutoCrystal.Silent = (v == "静默")
                state.acSilent = CFG.AutoCrystal.Silent
                state.acPending = nil
            end,
        })

        local acAdv = acTab:Section({ Title = "底座 / 计时 / 实验" })
        acAdv:Toggle({
            Title = "自动补货（背包 → 快捷栏）",
            Desc = "CrystalAura 开启时，快捷栏缺少黑曜石或 Blast Crystal 且背包有，就自动换到空快捷栏槽；不会替换快捷栏里已有的其他物品",
            Value = CFG.AutoCrystal.AutoRefill, Flag = "BPKA_AcRefill",
            Callback = function(v)
                CFG.AutoCrystal.AutoRefill = v
                if not v then state.acRefillPending = nil end
            end,
        })
        acAdv:Toggle({
            Title = "静默切槽（放水晶 / 黑曜石）",
            Desc = "只给服务端发 client_request_select_slot 选槽，紧接着发放置包，再切回你原来的槽；本地快捷栏和手部模型不切换。已实测 place_block 与 item_use 都能生成",
            Value = CFG.AutoCrystal.SilentHotbar, Flag = "BPKA_AcSilentHotbar",
            Callback = function(v) CFG.AutoCrystal.SilentHotbar = v end,
        })
        acAdv:Toggle({
            Title = "鬼手底座（不要求视线）",
            Desc = "补黑曜石时从格子中心向支撑邻居合成放置上下文，镜头看不见或隔墙的合法格也能放；水晶本身仍需镜头对准，不受此开关影响",
            Value = CFG.AutoCrystal.GhostPlace, Flag = "BPKA_AcGhostPlace",
            Callback = function(v) CFG.AutoCrystal.GhostPlace = v end,
        })
        acAdv:Toggle({
            Title = "黑曜石盒内用剑击飞",
            Desc = "目标脚/头四周至少 4 格硬方块且侧面 6 格以上被封住时，先切剑蓄力击飞，再继续放/引爆水晶；没有盒子时不影响正常水晶",
            Value = CFG.AutoCrystal.KnockUp, Flag = "BPKA_AcKnockUp",
            Callback = function(v) CFG.AutoCrystal.KnockUp = v end,
        })
        acAdv:Slider({
            Title = "击飞蓄力",
            Desc = "切剑后等 AttackStrength 达到该值再击飞；0.9 接近完整蓄力，越大越慢但击退更稳定",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0.5, Max = 1, Default = CFG.AutoCrystal.KnockUpCharge },
            Callback = function(v) CFG.AutoCrystal.KnockUpCharge = math.clamp(v, 0.5, 1) end,
        })
        acAdv:Slider({
            Title = "击飞冷却",
            Desc = "一次击飞后多久内不重复触发（秒）",
            Step = 0.05, IsTextbox = true,
            Value = { Min = 0.1, Max = 1.5, Default = CFG.AutoCrystal.KnockUpCooldown },
            Callback = function(v) CFG.AutoCrystal.KnockUpCooldown = v end,
        })
        acAdv:Toggle({
            Title = "BasePlace 补黑曜石",
            Desc = "没有可用底座时，才在目标附近找空位放黑曜石",
            Value = CFG.AutoCrystal.BasePlace, Flag = "BPKA_AcBase",
            Callback = function(v) CFG.AutoCrystal.BasePlace = v end,
        })
        acAdv:Slider({
            Title = "底座最小额外收益",
            Desc = "新底座的对敌伤害需比现有最好方案高这么多（LiquidBounce MinAdvantage 参考 2）",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 8, Default = CFG.AutoCrystal.BaseMinAdvantage },
            Callback = function(v) CFG.AutoCrystal.BaseMinAdvantage = v end,
        })
        acAdv:Slider({
            Title = "底座计算间隔（批间）",
            Desc = "每批 BasePlace 之间的等待；同批内的额外底座仍同帧发出，不受它限制",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.5, Default = CFG.AutoCrystal.BaseDelay },
            Callback = function(v) CFG.AutoCrystal.BaseDelay = v end,
        })
        acAdv:Slider({
            Title = "同帧补底座（多线程批量）",
            Desc = "一个 tick 内连续发几个黑曜石放置包；1=关闭，实测同帧 4 个都能被服务端确认",
            Step = 1, IsTextbox = true,
            Value = { Min = 1, Max = 4, Default = CFG.AutoCrystal.BaseBatch },
            Callback = function(v)
                CFG.AutoCrystal.BaseBatch = math.clamp(math.floor(tonumber(v) or 1), 1, 4)
            end,
        })
        acAdv:Slider({
            Title = "放置间隔",
            Desc = "两次放水晶之间的额外等待（秒）",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.AutoCrystal.PlaceDelay },
            Callback = function(v) CFG.AutoCrystal.PlaceDelay = v end,
        })
        acAdv:Slider({
            Title = "引爆间隔",
            Desc = "两次引爆之间的额外等待（秒）",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.AutoCrystal.BreakDelay },
            Callback = function(v) CFG.AutoCrystal.BreakDelay = v end,
        })
        acAdv:Toggle({
            Title = "SetDead（实验）",
            Desc = "引爆后在本地忽略该水晶 150ms，允许更快复用同一位置；服务端是否接受未验证",
            Value = CFG.AutoCrystal.SetDead, Flag = "BPKA_AcSetDead",
            Callback = function(v) CFG.AutoCrystal.SetDead = v end,
        })
        acAdv:Toggle({
            Title = "IDPredict（实验）",
            Desc = "放完水晶后按当前最大水晶 id + 偏移提前发引爆；id 是否可预测未验证",
            Value = CFG.AutoCrystal.IDPredict, Flag = "BPKA_AcIDPredict",
            Callback = function(v) CFG.AutoCrystal.IDPredict = v end,
        })
        acAdv:Paragraph({
            Title = "模块",
            Desc = "Destroy：扫描所有已有水晶，按对敌/自伤选最好的一颗。Place：扫描目标附近 obsidian/bedrock 底座，只看可见面并在放置范围内。BasePlace：没有好底座才补一块黑曜石；要求额外收益。每次动作独立计时，不再等 spawn/remove 才做下一步。",
        })
        acAdv:Paragraph({
            Title = "协议 / 注意",
            Desc = "放方块：client_request_place_block(seq, worldFolder, cell, faceNormal, hitHeight)；水晶：切到 end_crystal 后 client_request_item_use(main, 指向底座的 look)；引爆：client_request_crystal_hit(id, 命中点)。需要快捷栏有 obsidian 和 end_crystal；自动补货只补到空快捷栏槽，快捷栏满时不会替换已有物品。会炸到自己，默认关闭；IDPredict/SetDead 属于速度层，先别同时开。开启时 KillAura 暂停，关闭时恢复原快捷栏槽位。",
        })

        local anTab = Window:Tab({ Title = "锚光环", Icon = "anchor" })
        local anSec = anTab:Section({ Title = "AnchorAura（充能 + 引爆 + 自动放锚）" })
        anSec:Toggle({
            Title = "启用锚光环",
            Desc = "扫描附近 Blast Anchor，用 Glow Block 主手充能，再用主手非 Glow Block 物品引爆；没有可用锚时可自动放锚。N 键开关",
            Value = CFG.AnchorAura.Enabled, Flag = "BPKA_AnOn",
            Callback = function(v)
                CFG.AnchorAura.Enabled = v
                if not v then state.anPending = nil end
            end,
        })
        anSec:Keybind({ Title = "开关按键", Value = CFG.AnchorAura.Key, Callback = function(k) CFG.AnchorAura.Key = k end })
        anSec:Slider({
            Title = "目标范围",
            Desc = "只对范围内、满足当前目标类型/优先级/锁定的敌人启动",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 8, Default = CFG.AnchorAura.TargetRange },
            Callback = function(v) CFG.AnchorAura.TargetRange = v end,
        })
        anSec:Slider({
            Title = "放锚距离",
            Desc = "眼睛到可点击面的距离；本作建筑 reach 4.5，超过会被客户端/服务端拒绝",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 4.5, Default = CFG.AnchorAura.PlaceRange },
            Callback = function(v) CFG.AnchorAura.PlaceRange = math.min(v, 4.5) end,
        })
        anSec:Slider({
            Title = "锚的距离",
            Desc = "眼睛到锚可点击面的距离；服务端实际上限尚未单独实测",
            Step = 0.1, IsTextbox = true,
            Value = { Min = 2, Max = 6, Default = CFG.AnchorAura.BreakRange },
            Callback = function(v) CFG.AnchorAura.BreakRange = v end,
        })
        anSec:Toggle({
            Title = "自动放锚",
            Desc = "没有满足条件的已有锚时，在目标附近找可放格并放 Blast Anchor",
            Value = CFG.AnchorAura.AutoPlace, Flag = "BPKA_AnPlace",
            Callback = function(v) CFG.AnchorAura.AutoPlace = v end,
        })
        anSec:Toggle({
            Title = "放锚后用方块挡自伤",
            Desc = "锚即将充能/引爆前，在自己和锚之间放一块完整方块（优先黑曜石）；会先用伤害模型确认挡板不会把对敌伤害挡到不合格",
            Value = CFG.AnchorAura.SelfCover, Flag = "BPKA_AnCover",
            Callback = function(v) CFG.AnchorAura.SelfCover = v end,
        })
        anSec:Toggle({
            Title = "静默切槽（放锚 / 挡板）",
            Desc = "只给服务端发选槽包再放锚/挡板并切回，本地快捷栏不切；充能/引爆仍走原来的选择逻辑",
            Value = CFG.AnchorAura.SilentHotbar, Flag = "BPKA_AnSilentHotbar",
            Callback = function(v) CFG.AnchorAura.SilentHotbar = v end,
        })
        anSec:Toggle({
            Title = "鬼手放锚 / 挡板（不要求视线）",
            Desc = "放锚、放自伤挡板时用支撑邻居合成放置上下文，镜头看不见或隔墙的合法格也能放；充能/引爆仍需看锚",
            Value = CFG.AnchorAura.GhostPlace, Flag = "BPKA_AnGhostPlace",
            Callback = function(v) CFG.AnchorAura.GhostPlace = v end,
        })
        anSec:Slider({
            Title = "最小对敌伤害",
            Desc = "护甲/保护减伤后的期望伤害，低于它不选这个位置",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 20, Default = CFG.AnchorAura.MinEnemyDamage },
            Callback = function(v) CFG.AnchorAura.MinEnemyDamage = v end,
        })
        anSec:Slider({
            Title = "最大自伤",
            Desc = "预计爆炸对自身的伤害超过它就不放/不充/不引爆",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 12, Default = CFG.AnchorAura.MaxSelfDamage },
            Callback = function(v) CFG.AnchorAura.MaxSelfDamage = v end,
        })
        anSec:Slider({
            Title = "最低血量保护",
            Desc = "预计自伤后生命不高于该值时不行动",
            Step = 1, IsTextbox = true,
            Value = { Min = 1, Max = 20, Default = CFG.AnchorAura.MinHealth },
            Callback = function(v) CFG.AnchorAura.MinHealth = v end,
        })
        anSec:Toggle({
            Title = "必须比对敌更划算",
            Desc = "对敌伤害不高于自伤时跳过（Efficient）",
            Value = CFG.AnchorAura.Efficient, Flag = "BPKA_AnEff",
            Callback = function(v) CFG.AnchorAura.Efficient = v end,
        })
        anSec:Toggle({
            Title = "防自杀",
            Desc = "低血量或预计会把自己炸到保护线以下时不行动",
            Value = CFG.AnchorAura.AntiSuicide, Flag = "BPKA_AnAnti",
            Callback = function(v) CFG.AnchorAura.AntiSuicide = v end,
        })
        anSec:Toggle({
            Title = "致死绕过自伤上限",
            Desc = "zio 锚光环：预计这一炸能直接击杀目标时，跳过 MaxSelfDamage/Efficient；最低对敌伤害和防自杀仍然生效",
            Value = CFG.AnchorAura.LethalBypass, Flag = "BPKA_AnLethal",
            Callback = function(v) CFG.AnchorAura.LethalBypass = v end,
        })
        anSec:Toggle({
            Title = "预测目标/自身位置",
            Desc = "按当前速度外推放锚/引爆位置",
            Value = CFG.AnchorAura.Predict, Flag = "BPKA_AnPredict",
            Callback = function(v) CFG.AnchorAura.Predict = v end,
        })
        anSec:Dropdown({
            Title = "转向模式",
            Desc = "真实转向=先转到锚/放置面再发包；静默=镜头不动，直接按计算出的命中点发包",
            Values = { "真实转向", "静默" },
            Value = CFG.AnchorAura.Silent and "静默" or "真实转向",
            Flag = "BPKA_AnSilent",
            Callback = function(v)
                CFG.AnchorAura.Silent = (v == "静默")
                state.anPending = nil
            end,
        })
        local anAdv = anTab:Section({ Title = "计时 / 协议" })
        anAdv:Slider({
            Title = "放锚间隔",
            Desc = "两次放锚之间的额外等待（秒）",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.AnchorAura.PlaceDelay },
            Callback = function(v) CFG.AnchorAura.PlaceDelay = v end,
        })
        anAdv:Slider({
            Title = "充能间隔",
            Desc = "两次充能之间的额外等待（秒）；充能后要等服务端把锚状态改成已充能",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.AnchorAura.ChargeDelay },
            Callback = function(v) CFG.AnchorAura.ChargeDelay = v end,
        })
        anAdv:Slider({
            Title = "引爆间隔",
            Desc = "两次引爆之间的额外等待（秒）",
            Step = 0.01, IsTextbox = true,
            Value = { Min = 0, Max = 0.3, Default = CFG.AnchorAura.BreakDelay },
            Callback = function(v) CFG.AnchorAura.BreakDelay = v end,
        })
        anAdv:Paragraph({
            Title = "协议",
            Desc = "已放锚：主手选 Glow Block，发 client_request_respawn_anchor_use(cell, 'main', 命中点) 充能；再切主手非 Glow Block 物品，发同一包引爆。自动放锚：client_request_place_block。挡板也走 client_request_place_block，优先选快捷栏里的黑曜石，其次石头/圆石/木板等完整方块；不会用 Glow Block 或锚当挡板。需要快捷栏里有 Blast Anchor 和 Glow Block（当前不自动补货）。与 CrystalAura 同时开启时 CrystalAura 优先。",
        })
        anAdv:Paragraph({
            Title = "注意",
            Desc = "参考 Meteor/Wurst 的 AnchorAura：先处理已充能的锚，再处理未充能的锚；没有可用锚才放新锚。爆炸威力按 Shared.RespawnAnchors.EXPLOSION_POWER（5）计算，充能只补 1 次（能引爆即可）。会炸到自己，默认关闭。",
        })

        local auxTab = Window:Tab({ Title = "辅助", Icon = "shield" })
        local nkSec = auxTab:Section({ Title = "无击飞 / 击退（LiquidBounce Velocity 思路）" })
        nkSec:Toggle({
            Title = "启用无击飞/击退",
            Desc = "挂起游戏对 server_velocity_5 / server_push 的处理；不影响自己的移动、跳跃和 server_boost_5 火箭/烟花",
            Value = CFG.NoKnockback.Enabled, Flag = "BPKA_NoKbOn",
            Callback = function(v) CFG.NoKnockback.Enabled = v end,
        })
        nkSec:Toggle({
            Title = "屏蔽 server_velocity_5",
            Desc = "被攻击/爆炸时的服务端速度包；关闭后保留游戏原始击退",
            Value = CFG.NoKnockback.Velocity, Flag = "BPKA_NoKbVel",
            Callback = function(v) CFG.NoKnockback.Velocity = v end,
        })
        nkSec:Toggle({
            Title = "屏蔽 server_push",
            Desc = "实体推挤/爆炸推力叠加；关闭后保留原始推挤",
            Value = CFG.NoKnockback.Push, Flag = "BPKA_NoKbPush",
            Callback = function(v) CFG.NoKnockback.Push = v end,
        })
        nkSec:Paragraph({
            Title = "说明",
            Desc = "直接清空 Network 信号里这两个事件的连接，关闭或在脚本卸载时恢复。服务端可能仍会因位置不一致发移动修正；若出现卡住/瞬移，先关这一项。",
        })

        local gappleSec = auxTab:Section({ Title = "自动金苹果（AutoGapple）" })
        gappleSec:Toggle({
            Title = "启用自动金苹果",
            Desc = "当前总生命（含吸收）低于阈值时自动切到金苹果并保持使用，吃完切回原槽位",
            Value = CFG.AutoGapple.Enabled, Flag = "BPKA_GappleOn",
            Callback = function(v) CFG.AutoGapple.Enabled = v end,
        })
        gappleSec:Slider({
            Title = "触发血量",
            Desc = "参考 LiquidBounce AutoGapple 的 Health=15；低于该值才吃",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 1, Max = 20, Default = CFG.AutoGapple.HealthThreshold },
            Callback = function(v) CFG.AutoGapple.HealthThreshold = v end,
        })
        gappleSec:Slider({
            Title = "再次触发冷却",
            Desc = "一次进食完成后的等待秒数，避免连续吃光金苹果",
            Step = 0.5, IsTextbox = true,
            Value = { Min = 0, Max = 10, Default = CFG.AutoGapple.Cooldown },
            Callback = function(v) CFG.AutoGapple.Cooldown = v end,
        })
        gappleSec:Toggle({
            Title = "吃完恢复原槽位",
            Desc = "进食期间暂停 KillAura/CrystalAura，完成后切回开始前的快捷栏槽位",
            Value = CFG.AutoGapple.RestoreSlot, Flag = "BPKA_GappleRestore",
            Callback = function(v) CFG.AutoGapple.RestoreSlot = v end,
        })
        gappleSec:Paragraph({
            Title = "协议",
            Desc = "切到 gapple 后直接发 client_request_item_use_start(main)，等待 32 tick（1.6s）服务端扣除物品；若超时或中途被手动切槽则发 use_release 清理。只使用主手快捷栏里的 golden_apple / enchanted_golden_apple。",
        })

        local totemSec = auxTab:Section({ Title = "自动副手图腾（AutoTotem）" })
        totemSec:Toggle({
            Title = "启用自动副手图腾",
            Desc = "副手不是 Life Totem 且背包里有图腾时，调用游戏的 bringTotemToOffhand",
            Value = CFG.AutoTotem.Enabled, Flag = "BPKA_TotemOn",
            Callback = function(v) CFG.AutoTotem.Enabled = v end,
        })
        totemSec:Toggle({
            Title = "仅低血量补图腾",
            Desc = "关闭=始终补齐；打开=只在当前总生命不高于阈值时补",
            Value = CFG.AutoTotem.OnlyWhenLow, Flag = "BPKA_TotemLow",
            Callback = function(v) CFG.AutoTotem.OnlyWhenLow = v end,
        })
        totemSec:Slider({
            Title = "低血量阈值",
            Desc = "仅“仅低血量补图腾”开启时生效",
            Step = 1, IsTextbox = true,
            Value = { Min = 1, Max = 20, Default = CFG.AutoTotem.HealthThreshold },
            Callback = function(v) CFG.AutoTotem.HealthThreshold = v end,
        })
        totemSec:Paragraph({
            Title = "说明",
            Desc = "使用客户端自己的 InventoryController.bringTotemToOffhand，不打开背包界面；主菜单/冻结/背包打开时会等待。副手原本的其他物品会被换回背包。",
        })

        local viewTab = Window:Tab({ Title = "信息卡", Icon = "eye" })
        local hudSec = viewTab:Section({ Title = "目标信息卡" })
        hudSec:Toggle({
            Title = "启用目标信息卡",
            Desc = "显示当前 KillAura 目标：头像、名字、心数、护甲、装备图标、血条",
            Value = CFG.TargetHud.Enabled, Flag = "BPKA_HudOn",
            Callback = function(v) CFG.TargetHud.Enabled = v end,
        })
        hudSec:Toggle({
            Title = "只显示玩家",
            Desc = "关闭后假人/怪物也会显示（没有头像会用首字母占位）",
            Value = CFG.TargetHud.PlayersOnly, Flag = "BPKA_HudPlayers",
            Callback = function(v) CFG.TargetHud.PlayersOnly = v end,
        })
        hudSec:Toggle({
            Title = "受击动画",
            Desc = "目标血量下降时头像抖动 + 红闪 + 伤害数字",
            Value = CFG.TargetHud.HitAnim, Flag = "BPKA_HudHitAnim",
            Callback = function(v) CFG.TargetHud.HitAnim = v end,
        })
        hudSec:Slider({
            Title = "显示时长",
            Desc = "最后一次看到/命中目标后保留的秒数",
            Step = 1, IsTextbox = true,
            Value = { Min = 2, Max = 15, Default = CFG.TargetHud.Duration },
            Callback = function(v) CFG.TargetHud.Duration = v end,
        })
        hudSec:Button({
            Title = "预览目标卡",
            Icon = "eye",
            Callback = function()
                Hud.preview()
            end,
        })
        hudSec:Paragraph({
            Title = "说明",
            Desc = "心数 = 目标当前生命 ÷ 2 向上取整（游戏满血 20 = 10 心）；护甲值 = 头/胸/腿/脚四件 armor.defense 总和。装备图标读目标玩家属性 armorHead/armorChest/armorLegs/armorFeet 和 heldItemId。卡片可拖动。",
        })

        local infoTab = Window:Tab({ Title = "说明", Icon = "info" })
        infoTab:Paragraph({
            Title = "攻击协议",
            Desc = "使用游戏客户端自己的 Network 通道：client_request_attack_5(targetId, hitPoint-target.position, lastUpdateTick, target.position, lookTurn, fromUpdateTick)。lookTurn 用 ANY_TURN=180（点击瞄准时客户端也这样发）。",
        })
        infoTab:Paragraph({
            Title = "静默 / 旋转",
            Desc = "静默：不调用相机 setter，只把攻击包方向指向目标；旋转：通过 AimTargeting 转交的 CameraController setLook(yaw,pitch) 真实转镜头。两者都使用同一合法包格式；服务端是否有额外校验以后续实测为准。",
        })
        infoTab:Paragraph({
            Title = "自动水晶",
            Desc = "CrystalAura 已按 LiquidBounce 的思路重写：每 tick 扫描obsidian/bedrock 底座和已有水晶，按伤害/自伤评分，Place、Destroy、BasePlace 独立计时；不再固定先放黑曜石、砍一剑再放水晶。伤害模型用本作暴露值、护甲、Protection/Blast Protection；MaxSelfDamage 默认 6 是因为本作满甲的期望自伤高于 LiquidBounce 的保守默认 2。v1.5 新增并发放置底座：需要 BasePlace 时同一 tick 最多补 BaseBatch 个黑曜石（默认 3、可调 1–4，1=关闭）；实测同帧 4 个 place_block 都能被服务端确认。只是批量发包，不是真正的多线程；水晶放置仍走原来的单次请求。",
        })
        infoTab:Paragraph({
            Title = "辅助模块",
            Desc = "无击飞/击退（挂起 server_velocity_5 / server_push）、自动金苹果（AutoGapple）、自动副手图腾（AutoTotem）已加入“辅助”页；CrystalAura 支持真实转向/静默两种模式，静默模式同帧执行、不转镜头。",
        })
        infoTab:Paragraph({
            Title = "重锤模块",
            Desc = "MaceAura=只有在真正离地、下落≥1.5 格且蓄力足够时自动切/用 Mace。AutoMace v3.0 按 open-zio 思路：确认/装备滑翔翼 → 双击跳滑翔 → 抬头 Angle 用烟花上升（目标水平 <12 格反向 yaw） → 高于目标 Height 或头顶有方块后，StrikePlanner 用本作 MovementPhysics 仿真滑翔/火箭/碰撞选命中路线 → 接近攻击范围时换备用胸甲停滑翔 → 握 Mace 真实下落 smash；命中后空中重新展开滑翔翼继续追。带 WindBurst 的锤可优先用于空中连击。烟花用 SilentHotbar，本地保持握锤。旧 Wind Orb 起跳保留为“风弹”模式。",
        })
        infoTab:Paragraph({
            Title = "锚光环 / 长矛（v3.1）",
            Desc = "锚光环按 open-zio 的 AnchorAura 思路补强：锚位和已有锚都对范围内所有合法目标算伤害、取最优；目标会被炸死时绕过 MaxSelfDamage/Efficient（最低伤害和防自杀仍生效）。长矛按本作 SpearController/SpearReach：沿镜头算 reach segment、收集线段碰到的实体 id、发 client_request_spear_jab，并用 AttackStrength 蓄力门控；/kit spearmace 是 lunge3 长矛 + 双 Mace + wind_charge，长矛 minReach 2 格。",
        })
        infoTab:Paragraph({
            Title = "暴力剑（v3.4）",
            Desc = "面板“剑”页启用 SwordAura（V 键）：提前起跳满蓄力暴击；副手由管理器在盾/图腾间自动切换（低血/盾被斧禁用上图腾，安全后换盾，不再让旧 AutoTotem 抢副手）；力量/迅捷药水、低血金苹果、敌人举盾时斧头破盾。寻路会按身体宽度绕开地面蜘蛛网；被困优先用水桶冲网并尝试回收水源，没水再剑破。末影珍珠按目标速度预判落点；被网住/刚放网的目标优先保持锁定。自动水晶/锚光环仍优先于 SwordAura。",
        })
        infoTab:Paragraph({
            Title = "配置保存（v2.1）",
            Desc = "“配置”页可把当前全部设置保存成多个命名配置：递归保存 CFG 的每个字段（包括嵌套表、键位、开关和数值）以及所有窗口取值控件，文件在 BPKA/configs。写入后立即 readfile 回读并递归比对，失败会通知。加载会完整覆盖 CFG，补齐新版本默认字段，再同步窗口控件。文件用配置名十六进制命名，避免中文/空格/路径分隔符问题。",
        })
        infoTab:Paragraph({
            Title = "注意",
            Desc = "本脚本做 KillAura、目标信息、CrystalAura、无击飞/击退、自动金苹果、自动副手图腾、重锤、锚、长矛和暴力剑；只挖近战目标身边的阻挡块，不含 Aimbot/ESP/自动矿机/背包/移速。AutoMace 鞘翅模式会自动双击跳、转镜头、用烟花，必要时替换胸甲为快捷栏里的滑翔翼。自动模块在进入安全区、主菜单或食物占用主手时会停手；是否被服务器检测未证明。IDPredict 和 SetDead 默认关闭。",
        })
    else
        warn("[BPKA] 窗口创建失败: " .. tostring(win))
    end
end

print("[BPKA] v" .. SCRIPT_VERSION .. " 已加载 · network=" .. tostring(okNet)
    .. " · entities=" .. tostring(okER)
    .. " · movement=" .. tostring(okMove)
    .. " · inventory=" .. tostring(okInv)
    .. " · combat=" .. tostring(okCombat)
    .. " · physics=" .. tostring(okPhysics)
    .. " · pvp=" .. tostring(okPvp)
    .. " · crystals=" .. tostring(okCrystalRenderer and okCrystalRules)
    .. " · cameraSetter=" .. tostring(lookSetter ~= nil)
    .. " · windui=" .. libNote
    .. " · config=" .. tostring(ConfigStore.available()) .. "(" .. tostring(#ConfigStore.uiElements) .. ")"
    .. " · window=" .. tostring(Window ~= nil))
