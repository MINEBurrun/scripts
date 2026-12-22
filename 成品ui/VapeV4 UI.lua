--[[
    Vape V4 UI
    made by zimi

    推荐：
    - Combat -> AimAssist
    - Combat -> AutoClicker
    - Blatant -> Fly
    - Render -> BedESP
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local TextService = game:GetService("TextService")
local SoundService = game:GetService("SoundService")
local LP = Players.LocalPlayer

local HS = utf8.char(0x200A)
local MAIN = Color3.fromRGB(26, 25, 26)
local TEXT = Color3.fromRGB(200, 200, 200)
local FONT = Font.fromEnum(Enum.Font.Arial)
local MAIN_V = select(3, MAIN:ToHSV())

local UI = {
	Open = false,
	Modules = {},
	ModuleList = {},
	CategoryWindows = {},
	CategoryButtons = {},
	CategoryLists = {},
	LegitModules = {},
	Legit = {},
	Settings = {
		blur = true,
		guiIndicator = true,
		tooltips = true,
		showLegit = true,
		autoScale = true,
		scale = 1,
		rainbowSpeed = 1,
		rainbowRate = 60,
		searchStyle = "Floating",
		rainbowMode = "Normal",
		notifications = true,
		toggleAlerts = true,
		settingAlerts = true,
		multiKeybind = false,
		allowSettingBinds = false,
		teamsByServer = true,
		teamColor = true,
		textGUI = true,
		watermark = false,
		guiBind = "RightShift",
		accent = { h = 0.46, s = 0.96, v = 0.52 },
	},
	accent = Color3.fromHSV(0.46, 0.96, 0.52),
}

local function make(cls, props, parent)
	local o = Instance.new(cls)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

-- 与 Vape 的 color.lua 一致：相对 MAIN 的明暗变化
local function dark(c, num)
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(MAIN_V > 0.5 and v + num or v - num, 0, 1))
end
local function light(c, num)
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(MAIN_V > 0.5 and v - num or v + num, 0, 1))
end

local function accentColor()
	local a = UI.Settings.accent
	return Color3.fromHSV(a.h, a.s, a.v)
end

-- Vape 的 vape:TextColor(h, s, v)
local function textOnAccent(c)
	local h, s, v = c:ToHSV()
	if v >= 0.7 and (s < 0.6 or (h > 0.04 and h < 0.56)) then
		return Color3.fromRGB(48, 48, 48)
	end
	return Color3.new(1, 1, 1)
end

local accentRefreshers = {}
local function addAccentRefresh(fn)
	table.insert(accentRefreshers, fn)
end
local function refreshAccent()
	UI.accent = accentColor()
	for _, fn in ipairs(accentRefreshers) do
		pcall(fn, UI.accent)
	end
end

local function addCorner(obj, radius)
	return make("UICorner", { CornerRadius = radius or UDim.new(0, 4) }, obj)
end

local function addStroke(obj, color, transparency, thickness)
	return make("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Color3.fromRGB(85, 85, 85),
		Transparency = transparency == nil and 0.8 or transparency,
		Thickness = thickness or 1,
	}, obj)
end

local blurImage = "rbxassetid://79246816170155"
local function addBlur(parent)
	local blur = make("ImageLabel", {
		Name = "Blur",
		Size = UDim2.new(1, 89, 1, 52),
		Position = UDim2.fromOffset(-48, -31),
		BackgroundTransparency = 1,
		Image = blurImage,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(52, 31, 261, 502),
		ZIndex = 0,
	}, parent)
	return blur
end

-- 原版 getvapeasset.lua 里的资源 ID
local ASSETS = {
	blur = blurImage,
	combat = "rbxassetid://94762732349053",
	blatant = "rbxassetid://126929923309265",
	render = "rbxassetid://125472576898654",
	utility = "rbxassetid://108303206513893",
	world = "rbxassetid://118917453153459",
	inventory = "rbxassetid://93264756888499",
	friends = "rbxassetid://92957214042038",
	profiles = "rbxassetid://126051451865127",
	search = "rbxassetid://115611852955611",
	legit_switch = "rbxassetid://127508881124779",
	settings = "rbxassetid://73820177347303",
	overlays = "rbxassetid://136535637407545",
	overlayslarge = "rbxassetid://127574141208160",
	expandarrow = "rbxassetid://86360332526471",
	downexpand = "rbxassetid://94197751291504",
	editlarge = "rbxassetid://119233876755282",
	backmini = "rbxassetid://85859225495272",
	close = "rbxassetid://121816018671466",
	closemini = "rbxassetid://108320409341289",
	closetiny = "rbxassetid://71393233149714",
	add = "rbxassetid://121642387707174",
	bind = "rbxassetid://81399857677684",
	bindbkg = "rbxassetid://101996225428926",
	edit = "rbxassetid://105801951237137",
	settingdots = "rbxassetid://130896840048276",
	vapelogo = "rbxassetid://126205920310261",
	vapelogomini = "rbxassetid://109041903452149",
	v4 = "rbxassetid://102549752760489",
	v4mini = "rbxassetid://115213099001611",
	vape = "rbxassetid://92153855792786",
	discord = "rbxassetid://99871463341003",
	min = "rbxassetid://82175054487146",
	notification = "rbxassetid://90300780458781",
	noti_alert = "rbxassetid://82356478726846",
	noti_info = "rbxassetid://102614825645099",
	noti_warning = "rbxassetid://119631730212167",
	colorpreview = "rbxassetid://140438628568318",
	downexpandslider = "rbxassetid://90289944682645",
	theme = "rbxassetid://111525258317113",
	customtheme = "rbxassetid://91756736022800",
	rainbow_1 = "rbxassetid://101329996188554",
	rainbow_2 = "rbxassetid://72739074644654",
	rainbow_3 = "rbxassetid://100716555253397",
	rainbow_4 = "rbxassetid://133424174227092",
	range = "rbxassetid://107794917650053",
	rangeindicator = "rbxassetid://107038094175283",
	legit_mode_icon = "rbxassetid://102858626075156",
	overlaydots = "rbxassetid://78012624671930",
	allowedicon = "rbxassetid://112336790299036",
	allowediconmini = "rbxassetid://90142384730147",
	textgui = "rbxassetid://99438663817412",
	targetinfo = "rbxassetid://121604266095276",
	npcs = "rbxassetid://104434365485227",
	players = "rbxassetid://105137446428129",
	pin = "rbxassetid://92459145800579",
	aim = "rbxassetid://122207028123421",
	blurnoti = "rbxassetid://124705876663719",
}

-- 数据：Vape V4 (BedWars) 的真实模块名与设置（仅 UI 数据，不含玩法逻辑）
local DEMO_CATEGORIES = {
	{
		Name = "Combat",
		Modules = {
			{
				Name = "AimAssist",
				Tooltip = "Smoothly aims to closest valid target with sword",
				Settings = {
					{Type="Dropdown", Name="Target Mode", List={"Distance","Damage","Mouse","Health"}},
					{Type="Slider", Name="Aim Speed", Min=1, Max=20, Default=6},
					{Type="Slider", Name="Distance", Min=1, Max=30, Default=30},
					{Type="Slider", Name="Max angle", Min=1, Max=360, Default=70},
					{Type="Toggle", Name="Click Aim", Default=true},
					{Type="Toggle", Name="Use killaura target"},
					{Type="Toggle", Name="Strafe increase"},
				},
			},
			{
				Name = "AutoClicker",
				Tooltip = "Hold attack button to automatically click",
				Settings = {
					{Type="Toggle", Name="Place Blocks", Default=true},
				},
			},
			{
				Name = "NoClickDelay",
				Tooltip = "Remove the CPS cap",
			},
			{
				Name = "Reach",
				Tooltip = "Extends attack reach",
				Settings = {
					{Type="Slider", Name="Range", Min=0, Max=18, Default=18},
				},
			},
			{
				Name = "Sprint",
				Tooltip = "Sets your sprinting to true.",
			},
			{
				Name = "TriggerBot",
				Tooltip = "Automatically swings when hovering over a entity",
			},
			{
				Name = "Velocity",
				Tooltip = "Reduces knockback taken",
				Settings = {
					{Type="Slider", Name="Horizontal", Min=0, Max=100, Default=0, Suffix="%"},
					{Type="Slider", Name="Vertical", Min=0, Max=100, Default=0, Suffix="%"},
					{Type="Slider", Name="Chance", Min=0, Max=100, Default=100, Suffix="%"},
					{Type="Toggle", Name="Only when targeting"},
				},
			},
		},
	},
	{
		Name = "Blatant",
		Modules = {
			{
				Name = "AntiFall",
				Tooltip = "Help\\'s you with your Parkinson\\'s\\nPrevents you from falling into the void.",
				Settings = {
					{Type="Dropdown", Name="Move Mode", List={"Normal","Collide","Velocity"}},
					{Type="Dropdown", Name="Material", List={"Any","Wool","Wood","Glass","Blastproof"}},
				},
			},
			{
				Name = "FastBreak",
				Tooltip = "Decreases block hit cooldown",
				Settings = {
					{Type="Slider", Name="Break speed", Min=0, Max=0.3, Default=0.25, Decimal=100, Suffix="seconds"},
				},
			},
			{
				Name = "Fly",
				Tooltip = "Makes you go zoom.",
				Settings = {
					{Type="Slider", Name="Speed", Min=1, Max=23, Default=23},
					{Type="Slider", Name="Vertical Speed", Min=1, Max=150, Default=50},
					{Type="Toggle", Name="Wall Check", Default=true},
					{Type="Toggle", Name="Pop Balloons", Default=true},
					{Type="Toggle", Name="TP Down", Default=true},
				},
			},
			{
				Name = "HitBoxes",
				Tooltip = "Expands attack hitbox",
				Settings = {
					{Type="Dropdown", Name="Mode", List={"Sword","Player"}},
					{Type="Slider", Name="Expand amount", Min=0, Max=14.4, Default=14.4, Decimal=10},
				},
			},
			{
				Name = "KeepSprint",
				Tooltip = "Lets you sprint with a speed potion.",
			},
			{
				Name = "Killaura",
				Tooltip = "Attack players around you\\nwithout aiming at them.",
				Settings = {
					{Type="Slider", Name="Swing range", Min=1, Max=28, Default=28},
					{Type="Slider", Name="Attack range", Min=1, Max=28, Default=28},
					{Type="Slider", Name="Max angle", Min=1, Max=360, Default=360},
					{Type="Slider", Name="Update rate", Min=1, Max=120, Default=60, Suffix="hz"},
					{Type="Slider", Name="Max targets", Min=1, Max=5, Default=5},
					{Type="Dropdown", Name="Target Mode", List={"Distance","Damage","Mouse","Health"}},
					{Type="Toggle", Name="Require mouse down"},
					{Type="Toggle", Name="No Swing"},
					{Type="Toggle", Name="GUI check"},
					{Type="Toggle", Name="Show target"},
					{Type="Toggle", Name="Target particles"},
					{Type="Input", Name="Texture", Default="rbxassetid://14736249347"},
					{Type="Slider", Name="Size", Min=0, Max=1, Default=0.2, Decimal=100},
					{Type="Toggle", Name="Face target"},
					{Type="Toggle", Name="Custom Animation"},
					{Type="Dropdown", Name="Animation Mode", List={"None","Swing","Swing2","CandyCane","Ghost"}},
					{Type="Slider", Name="Animation Speed", Min=0, Max=2, Default=1, Decimal=10},
					{Type="Toggle", Name="No Tween"},
					{Type="Toggle", Name="Limit to items"},
					{Type="Toggle", Name="Swing only"},
				},
			},
			{
				Name = "LongJump",
				Tooltip = "Lets you jump farther",
				Settings = {
					{Type="Slider", Name="Speed", Min=1, Max=37, Default=37},
					{Type="Toggle", Name="Camera Direction"},
				},
			},
			{
				Name = "NoFall",
				Tooltip = "Prevents taking fall damage.",
				Settings = {
					{Type="Dropdown", Name="Mode", List={"Packet","Gravity","Teleport","Bounce"}},
				},
			},
			{
				Name = "NoSlowdown",
				Tooltip = "Prevents slowing down when using items.",
			},
			{
				Name = "ProjectileAimbot",
				Tooltip = "Silently adjusts your aim towards the enemy",
				Settings = {
					{Type="Dropdown", Name="Part", List={"RootPart","Head"}},
					{Type="Slider", Name="FOV", Min=1, Max=1000, Default=1000},
					{Type="Toggle", Name="Other Projectiles", Default=true},
				},
			},
			{
				Name = "ProjectileAura",
				Tooltip = "Shoots people around you",
				Settings = {
					{Type="Slider", Name="Range", Min=1, Max=50, Default=50},
				},
			},
			{
				Name = "Speed",
				Tooltip = "Increases your movement with various methods.",
				Settings = {
					{Type="Slider", Name="Speed", Min=1, Max=23, Default=23},
					{Type="Toggle", Name="Wall Check", Default=true},
					{Type="Toggle", Name="AutoJump"},
					{Type="Toggle", Name="Always Jump"},
				},
			},
		},
	},
	{
		Name = "Render",
		Modules = {
			{
				Name = "BedESP",
				Tooltip = "Render Beds through walls",
			},
			{
				Name = "Health",
				Tooltip = "Displays your health in the center of your screen.",
			},
			{
				Name = "KitESP",
				Tooltip = "ESP for certain kit related objects",
				Settings = {
					{Type="Toggle", Name="Background", Default=true},
				},
			},
			{
				Name = "NameTags",
				Tooltip = "Renders nametags on entities through walls.",
				Settings = {
					{Type="Slider", Name="Scale", Min=0.1, Max=1.5, Default=1, Decimal=10},
					{Type="Slider", Name="Transparency", Min=0, Max=1, Default=0.5, Decimal=10},
					{Type="Toggle", Name="Health"},
					{Type="Toggle", Name="Distance"},
					{Type="Toggle", Name="Equipment"},
					{Type="Toggle", Name="Use Displayname", Default=true},
					{Type="Toggle", Name="Priority Only", Default=true},
					{Type="Toggle", Name="Drawing"},
					{Type="Toggle", Name="Distance Check"},
				},
			},
			{
				Name = "StorageESP",
				Tooltip = "Displays items in chests",
				Settings = {
					{Type="Toggle", Name="Background", Default=true},
				},
			},
		},
	},
	{
		Name = "Utility",
		Modules = {
			{
				Name = "AutoBalloon",
				Tooltip = "Inflates when you fall into the void",
			},
			{
				Name = "AutoKit",
				Tooltip = "Automatically uses kit abilities.",
				Settings = {
					{Type="Toggle", Name="Legit Range"},
				},
			},
			{
				Name = "AutoPearl",
				Tooltip = "Automatically throws a pearl onto nearby ground after\\nfalling a certain distance.",
			},
			{
				Name = "AutoPlay",
				Tooltip = "Automatically queues after the match ends.",
				Settings = {
					{Type="Toggle", Name="Random"},
				},
			},
			{
				Name = "AutoShoot",
				Tooltip = "Automatically crossbow macro\\'s",
			},
			{
				Name = "AutoToxic",
				Tooltip = "Says a message after a certain action",
				Settings = {
					{Type="Toggle", Name="AutoGG", Default=true},
				},
			},
			{
				Name = "AutoVoidDrop",
				Tooltip = "Drops resources when you fall into the void",
				Settings = {
					{Type="Toggle", Name="Owl check", Default=true},
				},
			},
			{
				Name = "MissileTP",
				Tooltip = "Spawns and teleports a missile to a player\\nnear your mouse.",
			},
			{
				Name = "PickupRange",
				Tooltip = "Picks up items from a farther distance",
				Settings = {
					{Type="Slider", Name="Range", Min=1, Max=10, Default=10},
					{Type="Toggle", Name="Network TP", Default=true},
					{Type="Toggle", Name="Feet Check"},
				},
			},
			{
				Name = "RavenTP",
				Tooltip = "Spawns and teleports a raven to a player\\nnear your mouse.",
			},
			{
				Name = "Scaffold",
				Tooltip = "Helps you make bridges/scaffold walk.",
				Settings = {
					{Type="Slider", Name="Expand", Min=1, Max=6, Default=1},
					{Type="Toggle", Name="Tower", Default=true},
					{Type="Toggle", Name="Downwards", Default=true},
					{Type="Toggle", Name="Diagonal", Default=true},
					{Type="Toggle", Name="Limit to items"},
					{Type="Toggle", Name="Require mouse down"},
					{Type="Toggle", Name="Block Count"},
				},
			},
			{
				Name = "ShopTierBypass",
				Tooltip = "Lets you buy things like armor early.",
			},
			{
				Name = "StaffDetector",
				Tooltip = "Detects people with a staff rank ingame",
				Settings = {
					{Type="Dropdown", Name="Mode", List={"Uninject","Profile","Requeue","AutoConfig","Notify"}},
					{Type="Toggle", Name="Blacklist clans", Default=true},
					{Type="Toggle", Name="Leave party"},
					{Type="Input", Name="Profile", Default="default"},
				},
			},
			{
				Name = "TrapDisabler",
				Tooltip = "Disables Snap Traps",
			},
		},
	},
	{
		Name = "World",
		Modules = {
			{
				Name = "Anti-AFK",
				Tooltip = "Lets you stay ingame without getting kicked",
			},
			{
				Name = "AutoSuffocate",
				Tooltip = "Places blocks on nearby confined entities",
				Settings = {
					{Type="Slider", Name="Range", Min=1, Max=20, Default=20},
					{Type="Toggle", Name="Limit to Items", Default=true},
				},
			},
			{
				Name = "AutoTool",
				Tooltip = "Automatically selects the correct tool",
			},
			{
				Name = "BedPlates",
				Tooltip = "Displays blocks over the bed",
				Settings = {
					{Type="Toggle", Name="Background", Default=true},
				},
			},
			{
				Name = "BedProtector",
				Tooltip = "Automatically places strong blocks around the bed.",
			},
			{
				Name = "Breaker",
				Tooltip = "Break blocks around you automatically",
				Settings = {
					{Type="Slider", Name="Break range", Min=1, Max=30, Default=30},
					{Type="Slider", Name="Break speed", Min=0, Max=0.3, Default=0.25, Decimal=100, Suffix="seconds"},
					{Type="Slider", Name="Update rate", Min=1, Max=120, Default=60, Suffix="hz"},
					{Type="Toggle", Name="Break Bed", Default=true},
					{Type="Toggle", Name="Break Lucky Block", Default=true},
					{Type="Toggle", Name="Break Iron Ore", Default=true},
					{Type="Toggle", Name="Show Healthbar & Effects", Default=true},
					{Type="Toggle", Name="Custom Healthbar", Default=true},
					{Type="Toggle", Name="Animation"},
					{Type="Toggle", Name="Self Break"},
					{Type="Toggle", Name="Instant Break"},
					{Type="Toggle", Name="Limit to items"},
				},
			},
			{
				Name = "ChestSteal",
				Tooltip = "Grabs items from near chests.",
				Settings = {
					{Type="Slider", Name="Range", Min=0, Max=18, Default=18},
					{Type="Toggle", Name="GUI Check"},
					{Type="Toggle", Name="Only Skywars", Default=true},
				},
			},
			{
				Name = "Schematica",
				Tooltip = "Save and load placements of buildings",
				Settings = {
					{Type="Input", Name="File"},
					{Type="Dropdown", Name="Mode", List={"Load","Save"}},
					{Type="Slider", Name="Transparency", Min=0, Max=1, Default=0.7, Decimal=10},
				},
			},
		},
	},
	{
		Name = "Inventory",
		Modules = {
			{
				Name = "ArmorSwitch",
				Tooltip = "Puts on / takes off armor when toggled for baiting.",
				Settings = {
					{Type="Dropdown", Name="Mode", List={"Toggle","On Key"}},
					{Type="Slider", Name="Range", Min=1, Max=30, Default=30},
				},
			},
			{
				Name = "AutoBank",
				Tooltip = "Automatically puts resources in ender chest",
				Settings = {
					{Type="Toggle", Name="UI", Default=true},
				},
			},
			{
				Name = "AutoBuy",
				Tooltip = "Automatically buys items when you go near the shop",
				Settings = {
					{Type="Toggle", Name="Buy Sword"},
					{Type="Toggle", Name="Buy Armor", Default=true},
					{Type="Toggle", Name="Buy Axe"},
					{Type="Toggle", Name="Buy Pickaxe"},
					{Type="Toggle", Name="Buy Upgrades", Default=true},
					{Type="Toggle", Name="Tier Check"},
					{Type="Toggle", Name="Only Bedwars", Default=true},
					{Type="Toggle", Name="GUI check"},
					{Type="Toggle", Name="Smart check", Default=true},
				},
			},
			{
				Name = "AutoConsume",
				Tooltip = "Automatically heals for you when health or shield is under threshold.",
				Settings = {
					{Type="Slider", Name="Health Percent", Min=1, Max=99, Default=70, Suffix="%"},
					{Type="Toggle", Name="Speed Potions", Default=true},
					{Type="Toggle", Name="Apple", Default=true},
					{Type="Toggle", Name="Shield Potions", Default=true},
				},
			},
			{
				Name = "AutoHotbar",
				Tooltip = "Automatically arranges hotbar to your liking.",
				Settings = {
					{Type="Dropdown", Name="Activation", List={"Toggle","On Key"}},
					{Type="Toggle", Name="Clear Hotbar"},
				},
			},
			{
				Name = "FastConsume",
				Tooltip = "Use/Consume items quicker.",
				Settings = {
					{Type="Slider", Name="Multiplier", Min=0, Max=100, Default=0},
				},
			},
			{
				Name = "FastDrop",
				Tooltip = "Drops items fast when you hold Q",
			},
		},
	},
}

local DEMO_LEGIT = {
	{
		Name = "Bed Break Effect",
		Tooltip = "Custom bed break effects",
		Settings = {
			{Type="Dropdown", Name="Effect", List={"Effect","None"}},
		},
	},
	{
		Name = "Clean Kit",
		Tooltip = "Removes zephyr status indicator",
	},
	{
		Name = "Crosshair",
		Tooltip = "Custom first person crosshair depending on the image choosen.",
		Settings = {
			{Type="Input", Name="Image"},
		},
	},
	{
		Name = "Damage Indicator",
		Tooltip = "Customize the damage indicator",
		Settings = {
			{Type="Dropdown", Name="Font", List={"Font","None"}},
			{Type="Slider", Name="Size", Min=1, Max=32, Default=32},
			{Type="Slider", Name="Anchor", Min=0, Max=1, Default=0, Decimal=10},
			{Type="Toggle", Name="Stroke"},
		},
	},
	{
		Name = "FOV",
		Tooltip = "Adjusts camera vision",
		Settings = {
			{Type="Slider", Name="FOV", Min=30, Max=120, Default=30},
		},
	},
	{
		Name = "FPS Boost",
		Tooltip = "Improves the framerate by turning off certain effects",
		Settings = {
			{Type="Toggle", Name="Kill Effects", Default=true},
			{Type="Toggle", Name="Visualizer", Default=true},
		},
	},
	{
		Name = "Hit Color",
		Tooltip = "Customize the hit highlight options",
	},
	{
		Name = "HitFix",
		Tooltip = "Changes the raycast function to the correct one",
	},
	{
		Name = "Interface",
		Tooltip = "Customize bedwars UI",
		Settings = {
			{Type="Dropdown", Name="Health Font", List={"Health Font","None"}},
		},
	},
	{
		Name = "Kill Effect",
		Tooltip = "Custom final kill effects",
		Settings = {
			{Type="Dropdown", Name="Mode", List={"Mode","None"}},
			{Type="Dropdown", Name="Bedwars", List={"Bedwars","None"}},
		},
	},
	{
		Name = "Reach Display",
	},
	{
		Name = "Song Beats",
		Tooltip = "Built in mp3 player",
		Settings = {
			{Type="Toggle", Name="Beat FOV", Default=true},
			{Type="Slider", Name="Adjustment", Min=1, Max=30, Default=5},
			{Type="Slider", Name="Volume", Min=1, Max=100, Default=100},
		},
	},
	{
		Name = "SoundChanger",
		Tooltip = "Change ingame sounds to custom ones.",
	},
	{
		Name = "UI Cleanup",
		Tooltip = "Cleans up the UI for kits & main",
		Settings = {
			{Type="Toggle", Name="Resize Health", Default=true},
			{Type="Toggle", Name="No Hotbar Numbers", Default=true},
			{Type="Toggle", Name="No Inventory Button", Default=true},
			{Type="Toggle", Name="No Kill Feed", Default=true},
			{Type="Toggle", Name="Old Player List", Default=true},
			{Type="Toggle", Name="Fix Queue Card", Default=true},
		},
	},
	{
		Name = "Viewmodel",
		Tooltip = "Changes the viewmodel animations",
		Settings = {
			{Type="Slider", Name="Depth", Min=0, Max=2, Default=0.8, Decimal=10},
			{Type="Slider", Name="Horizontal", Min=0, Max=2, Default=0.8, Decimal=10},
			{Type="Slider", Name="Vertical", Min=-0.2, Max=2, Default=-0.2, Decimal=10},
			{Type="Toggle", Name="No Bobbing", Default=true},
		},
	},
	{
		Name = "WinEffect",
		Tooltip = "Allows you to select any clientside win effect",
		Settings = {
			{Type="Dropdown", Name="Effects", List={"Effects","None"}},
		},
	},
}

local guiParent
do
	local ok, res = pcall(function()
		if type(gethui) == "function" then
			return gethui()
		end
	end)
	if ok and res then
		guiParent = res
	else
		guiParent = CoreGui
	end
end

local gui = make("ScreenGui", {
	Name = "VapeV4UI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 9999999,
}, nil)
if type(protectgui) == "function" then
	pcall(protectgui, gui)
end
local okParent = pcall(function()
	gui.Parent = guiParent
end)
if not okParent then
	gui.Parent = LP:WaitForChild("PlayerGui")
end
UI.gui = gui

local scaledgui = make("Frame", {
	Name = "ScaledGui",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Active = false,
}, gui)
local scale = make("UIScale", { Scale = 1 }, scaledgui)
UI.scale = scale

local function updateScale()
	local w = gui.AbsoluteSize.X
	if w > 0 then
		if UI.Settings.autoScale then
			scale.Scale = math.max(w / 1920, 0.6)
		else
			scale.Scale = UI.Settings.scale
		end
	end
	scaledgui.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	if UI.recalcMainHeight then
		UI.recalcMainHeight()
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
task.defer(updateScale)

local clickgui = make("Frame", {
	Name = "ClickGui",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
}, scaledgui)
UI.clickgui = clickgui

local blurFX = make("BlurEffect", {
	Name = "VapeV4Blur",
	Size = 0,
	Enabled = false,
}, Lighting)

local function setBlur()
	if UI.Open and UI.Settings.blur then
		blurFX.Enabled = true
		TweenService:Create(blurFX, TweenInfo.new(0.35), { Size = 20 }):Play()
	else
		TweenService:Create(blurFX, TweenInfo.new(0.35), { Size = 0 }):Play()
		task.delay(0.36, function()
			if not (UI.Open and UI.Settings.blur) then
				blurFX.Enabled = false
			end
		end)
	end
end

-- 全局 tween 封装（同对象重复 tween 时先取消旧的）
local tweenMap = setmetatable({}, { __mode = "k" })
local function tween(obj, info, goal)
	if not obj or not obj.Parent then
		return
	end
	local old = tweenMap[obj]
	if old then
		old:Cancel()
		tweenMap[obj] = nil
	end
	local ok, t = pcall(function()
		return TweenService:Create(obj, info or TweenInfo.new(0.16), goal)
	end)
	if not ok then
		for prop, value in pairs(goal) do
			obj[prop] = value
		end
		return
	end
	tweenMap[obj] = t
	t.Completed:Connect(function()
		if tweenMap[obj] == t then
			tweenMap[obj] = nil
		end
	end)
	t:Play()
end

-- 拖动（鼠标/触摸）
local dragOwner
local function addDrag(window, handle)
	handle = handle or window
	handle.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if dragOwner then
			return
		end
		dragOwner = window
		local startPos = input.Position
		local basePos = window.Position
		local moveConn, endConn
		local function finish()
			if moveConn then
				moveConn:Disconnect()
				moveConn = nil
			end
			if endConn then
				endConn:Disconnect()
				endConn = nil
			end
			if dragOwner == window then
				dragOwner = nil
			end
		end
		moveConn = UIS.InputChanged:Connect(function(changed)
			if changed.UserInputType ~= Enum.UserInputType.MouseMovement and changed.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if changed ~= input and input.UserInputType == Enum.UserInputType.MouseButton1 and changed.UserInputType == Enum.UserInputType.Touch then
				return
			end
			local sc = scale.Scale > 0 and scale.Scale or 1
			local delta = (changed.Position - startPos) / sc
			window.Position = UDim2.new(
				basePos.X.Scale, basePos.X.Offset + delta.X,
				basePos.Y.Scale, basePos.Y.Offset + delta.Y
			)
		end)
		endConn = UIS.InputEnded:Connect(function(ended)
			if ended.UserInputType == Enum.UserInputType.MouseButton1 or ended.UserInputType == Enum.UserInputType.Touch then
				finish()
			end
		end)
	end)
end

-- 提示条
local tooltip = make("TextLabel", {
	Name = "Tooltip",
	BackgroundColor3 = dark(MAIN, 0.02),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	FontFace = FONT,
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	RichText = true,
	Text = "",
	TextColor3 = dark(TEXT, 0.16),
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Center,
	Visible = false,
	ZIndex = 10000,
}, scaledgui)
addCorner(tooltip)
make("UIPadding", {
	PaddingLeft = UDim.new(0, 6),
	PaddingRight = UDim.new(0, 6),
	PaddingTop = UDim.new(0, 4),
	PaddingBottom = UDim.new(0, 4),
}, tooltip)
local tooltipOpen = false
local tooltipText = ""
local function updateTooltipPos()
	if not tooltipOpen then
		return
	end
	local sc = scale.Scale > 0 and scale.Scale or 1
	local mouse = UIS:GetMouseLocation()
	local p = Vector2.new(mouse.X / sc, mouse.Y / sc)
	local screen = gui.AbsoluteSize / sc
	local size = tooltip.AbsoluteSize
	tooltip.Position = UDim2.fromOffset(
		math.clamp(p.X + 14, 0, math.max(0, screen.X - size.X)),
		math.clamp(p.Y + 16, 0, math.max(0, screen.Y - size.Y))
	)
end
UIS.InputChanged:Connect(function(input)
	if UI._destroyed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement and tooltipOpen then
		updateTooltipPos()
	end
end)
local function hideTooltip()
	tooltipOpen = false
	tooltip.Visible = false
end
local function showTooltip(text)
	if not UI.Settings.tooltips or text == nil or text == "" then
		return
	end
	tooltipText = text
	tooltip.Text = text
	tooltip.Visible = true
	tooltipOpen = true
	updateTooltipPos()
end
local function addTooltip(obj, text)
	if text == nil or text == "" then
		return
	end
	obj.MouseEnter:Connect(function()
		showTooltip(text)
	end)
	obj.MouseLeave:Connect(function()
		if tooltip.Text == text then
			hideTooltip()
		end
	end)
end

-- 通知（右下角小提示）
local toasts = {}
local toastTweens = setmetatable({}, { __mode = "k" })
local function toastY(i)
	return -8 - (i - 1) * 50
end
local function toastTween(toast, info, goal, done)
	local old = toastTweens[toast]
	if old then
		old:Cancel()
		toastTweens[toast] = nil
	end
	local tw = TweenService:Create(toast, info, goal)
	toastTweens[toast] = tw
	tw.Completed:Connect(function()
		if toastTweens[toast] == tw then
			toastTweens[toast] = nil
		end
		if done then
			done()
		end
	end)
	tw:Play()
	return tw
end
local function cancelToastTween(t)
	local old = toastTweens[t]
	if old then
		old:Cancel()
		toastTweens[t] = nil
	end
end
local function layoutToasts(except)
	for i, t in ipairs(toasts) do
		if t ~= except then
			cancelToastTween(t)
			t.Position = UDim2.new(1, -8, 1, toastY(i))
		end
	end
end
local function removeToast(t)
	local index
	for i, v in ipairs(toasts) do
		if v == t then
			index = i
			break
		end
	end
	if not index then
		return
	end
	table.remove(toasts, index)
	layoutToasts()
	local y = t.Position.Y.Offset
	toastTween(t, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
		Position = UDim2.new(1, 260, 1, y),
	}, function()
		if t and t.Parent then
			t:Destroy()
		end
	end)
end
local function paintContent(label, content)
	label.Text = tostring(content or "")
	label.TextColor3 = TEXT
end
local function notify(title, content, duration, kind)
	if not UI.Settings.notifications then
		return
	end
	local key = tostring(title or "Vape")
	local toast = make("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 260, 1, toastY(1)),
		Size = UDim2.fromOffset(220, 44),
		BackgroundColor3 = dark(MAIN, 0.02),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		ZIndex = 5000,
	}, scaledgui)
	addCorner(toast)
	addStroke(toast, Color3.fromRGB(85, 85, 85), 0.5)
	make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = kind == "warning" and ASSETS.noti_warning or kind == "alert" and ASSETS.noti_alert or ASSETS.noti_info,
		ImageColor3 = accentColor(),
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 5001,
	}, toast)
	make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(42, 4),
		Size = UDim2.new(1, -52, 0, 16),
		Text = key,
		TextColor3 = accentColor(),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5001,
	}, toast)
	local contentLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(42, 20),
		Size = UDim2.new(1, -52, 0, 18),
		Text = "",
		TextColor3 = TEXT,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 5001,
	}, toast)
	paintContent(contentLabel, content)
	table.insert(toasts, 1, toast)
	local data = { frame = toast, contentLabel = contentLabel, generation = 1 }
	-- 已有的提示立即让位，避免多条提示在动画过程中重叠
	layoutToasts(toast)
	-- 新提示从屏幕右边滑入
	toastTween(toast, TweenInfo.new(0.32, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
		Position = UDim2.new(1, -8, 1, toastY(1)),
	})
	local generation = data.generation
	task.delay(duration or 3, function()
		if data.generation == generation and data.frame and data.frame.Parent then
			removeToast(data.frame)
		end
	end)
end
UI.notify = notify

local toggleButton, legitWindow, textGUI
local updateTextGUI
local function setOpen(state)
	state = state == true
	if UI.Open == state then
		return
	end
	UI.Open = state
	clickgui.Visible = state
	if state then
		hideTooltip()
		if legitWindow then
			legitWindow.Visible = false
		end
	elseif legitWindow then
		legitWindow.Visible = false
	end
	setBlur()
	if toggleButton then
		toggleButton.Visible = true
	end
	if updateTextGUI then
		updateTextGUI()
	end
end
UI.setOpen = setOpen

-- ---------- 绑定按键捕获（模块按键 / 设置绑定） ----------
local bindingTarget
local function startBind(target)
	bindingTarget = target
	if target and target.onStart then
		target.onStart()
	end
end

local function addDivider(parent, text)
	local frame = make("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = light(MAIN, 0.02),
		BorderSizePixel = 0,
		Parent = parent,
	})
	if text then
		local label = make("TextLabel", {
			Size = UDim2.fromOffset(218, 27),
			BackgroundTransparency = 1,
			FontFace = FONT,
			Text = HS:rep(10) .. tostring(text):upper(),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = dark(TEXT, 0.43),
			TextSize = 9,
			Parent = parent,
		})
		frame.BackgroundTransparency = 1
		frame.Parent = label
	end
	return frame
end

-- 与原版 SettingsPane / Module 一样的通用设置控件
local function buildSetting(parentOptions, parentFrame, parentBg, def)
	local typ = def.Type

	if typ == "Toggle" then
		local option = {
			Type = "Toggle",
			Name = def.Name,
			Enabled = def.Default == true,
		}
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			FontFace = FONT,
			Size = UDim2.new(1, 0, 0, 30),
			Text = HS:rep(10) .. def.Name,
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip)
		local holder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.14),
			Name = "Holder",
			Position = UDim2.new(1, -30, 0, 9),
			Size = UDim2.fromOffset(22, 12),
			Parent = row,
		})
		addCorner(holder, UDim.new(1, 0))
		local knob = make("Frame", {
			BackgroundColor3 = MAIN,
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.fromOffset(8, 8),
			Parent = holder,
		})
		addCorner(knob, UDim.new(1, 0))
		option.Object = row
		local isHover = false

		local function paint()
			if option.Enabled then
				tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = accentColor() })
				tween(knob, TweenInfo.new(0.16), { Position = UDim2.fromOffset(12, 2) })
			else
				tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = isHover and light(MAIN, 0.37) or light(MAIN, 0.14) })
				tween(knob, TweenInfo.new(0.16), { Position = UDim2.fromOffset(2, 2) })
			end
		end

		function option:Toggle()
			self.Enabled = not self.Enabled
			paint()
			if def.Function then
				task.spawn(def.Function, self.Enabled)
			end
		end
		function option:Set(v)
			self.Enabled = v == true
			paint()
		end

		if option.Enabled then
			holder.BackgroundColor3 = accentColor()
			knob.Position = UDim2.fromOffset(12, 2)
		end
		row.MouseEnter:Connect(function()
			isHover = true
			if not option.Enabled then
				tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.37) })
			end
		end)
		row.MouseLeave:Connect(function()
			isHover = false
			if not option.Enabled then
				tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.14) })
			end
		end)
		row.MouseButton1Click:Connect(function()
			option:Toggle()
		end)
		addAccentRefresh(function()
			if option.Enabled then
				tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = accentColor() })
			end
		end)
		parentOptions[def.Name] = option
		return option

	elseif typ == "Slider" then
		local minV = tonumber(def.Min) or 0
		local maxV = tonumber(def.Max) or 100
		if maxV <= minV then
			maxV = minV + 1
		end
		local option = {
			Type = "Slider",
			Name = def.Name,
			Value = tonumber(def.Default) or minV,
			Min = minV,
			Max = maxV,
		}
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 50),
			Text = "",
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip)
		local title = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Position = UDim2.fromOffset(10, 2),
			Size = UDim2.fromOffset(60, 30),
			Text = def.Name,
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		local valLbl = make("TextButton", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Position = UDim2.new(1, -69, 0, 9),
			Size = UDim2.fromOffset(60, 15),
			Text = "",
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		local custombox = make("TextBox", {
			BackgroundTransparency = 1,
			ClearTextOnFocus = false,
			FontFace = FONT,
			Position = valLbl.Position,
			Size = valLbl.Size,
			Text = "",
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
			Visible = false,
			Parent = row,
		})
		local holder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.034),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, 37),
			Size = UDim2.new(1, -20, 0, 2),
			Parent = row,
		})
		local fill = make("Frame", {
			BackgroundColor3 = accentColor(),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0.04, 1),
			Parent = holder,
		})
		local knobholder = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = row.BackgroundColor3,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(24, 4),
			Parent = fill,
		})
		local knob = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = accentColor(),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			Parent = knobholder,
		})
		addCorner(knob, UDim.new(1, 0))
		option.Object = row

		local decimal = tonumber(def.Decimal) or 1
		local function suffixOf(v)
			if def.Suffix == nil then
				return tostring(v)
			end
			local suf = def.Suffix
			if type(suf) == "function" then
				local ok, res = pcall(suf, v)
				suf = ok and res or ""
			end
			return tostring(v) .. " " .. tostring(suf)
		end
		local function fractionOf(v)
			local f = (v - minV) / (maxV - minV)
			return math.clamp(f, 0.04, 0.96)
		end
		local function refreshLabel()
			valLbl.Text = suffixOf(option.Value)
		end
		local function paint(fraction)
			tween(fill, TweenInfo.new(0.16), { Size = UDim2.fromScale(math.clamp(fraction or fractionOf(option.Value), 0.04, 0.96), 1) })
		end
		function option:SetValue(v, position, wasReleased)
			if type(v) ~= "number" or not math.isfinite(v) then
				return
			end
			self.Value = math.clamp(v, minV, maxV)
			refreshLabel()
			paint(position)
			if def.Function then
				task.spawn(def.Function, self.Value, wasReleased == true)
			end
		end
		function option:Set(v)
			self:SetValue(tonumber(v) or minV, nil, false)
		end
		refreshLabel()
		paint(fractionOf(option.Value))

		row.InputBegan:Connect(function(input)
			if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch)
				and (input.Position.Y - row.AbsolutePosition.Y) > 20 * scale.Scale then
				local function setFromX(x)
					local f = math.clamp((x - holder.AbsolutePosition.X) / math.max(holder.AbsoluteSize.X, 1), 0, 1)
					local value = math.floor((minV + (maxV - minV) * f) * decimal) / decimal
					option.Value = math.clamp(value, minV, maxV)
					refreshLabel()
					paint(f)
					if def.Function then
						task.spawn(def.Function, option.Value, false)
					end
					return f
				end
				local last = setFromX(input.Position.X)
				local moveConn, releaseConn
				moveConn = UIS.InputChanged:Connect(function(changed)
					if changed.UserInputType == (input.UserInputType == Enum.UserInputType.MouseButton1 and Enum.UserInputType.MouseMovement or Enum.UserInputType.Touch) then
						last = setFromX(changed.Position.X)
					end
				end)
				releaseConn = input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						if moveConn then
							moveConn:Disconnect()
							moveConn = nil
						end
						if releaseConn then
							releaseConn:Disconnect()
							releaseConn = nil
						end
						if def.Function then
							task.spawn(def.Function, option.Value, true)
						end
					end
				end)
			end
		end)
		row.MouseEnter:Connect(function()
			tween(knob, TweenInfo.new(0.16), { Size = UDim2.fromOffset(16, 16) })
		end)
		row.MouseLeave:Connect(function()
			tween(knob, TweenInfo.new(0.16), { Size = UDim2.fromOffset(14, 14) })
		end)
		valLbl.MouseButton1Click:Connect(function()
			valLbl.Visible = false
			custombox.Visible = true
			custombox.Text = tostring(option.Value)
			custombox:CaptureFocus()
		end)
		custombox.FocusLost:Connect(function(enter)
			valLbl.Visible = true
			custombox.Visible = false
			if enter then
				local v = tonumber(custombox.Text)
				if v then
					option:SetValue(v, nil, true)
				end
			end
		end)
		addAccentRefresh(function(c)
			fill.BackgroundColor3 = c
			knob.BackgroundColor3 = c
		end)
		parentOptions[def.Name] = option
		return option

	elseif typ == "Dropdown" then
		local list = def.List
		if type(list) ~= "table" or #list == 0 then
			list = { "None" }
		end
		local option = {
			Type = "Dropdown",
			Name = def.Name,
			Value = table.find(list, def.Default) and def.Default or list[1],
			List = list,
		}
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 40),
			Text = "",
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip or def.Name)
		local holder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.034),
			Position = UDim2.fromOffset(10, 4),
			Size = UDim2.new(1, -20, 1, -11),
			Parent = row,
		})
		addCorner(holder, UDim.new(0, 6))
		local button = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = MAIN,
			Position = UDim2.fromOffset(1, 1),
			Size = UDim2.new(1, -2, 1, -2),
			Text = "",
			Parent = holder,
		})
		addCorner(button, UDim.new(0, 6))
		local title = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Size = UDim2.new(1, 0, 0, 29),
			Text = "",
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 13,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = button,
		})
		local arrow = make("ImageLabel", {
			BackgroundTransparency = 1,
			Image = ASSETS.expandarrow,
			ImageColor3 = Color3.fromRGB(140, 140, 140),
			Position = UDim2.new(1, -17, 0, 11),
			Rotation = 90,
			Size = UDim2.fromOffset(4, 8),
			Parent = button,
		})
		option.Object = row
		local opened

		local function refreshTitle()
			title.Text = HS:rep(9) .. def.Name .. " - " .. tostring(option.Value)
		end
		local function closeList()
			if opened then
				arrow.Rotation = 90
				opened:Destroy()
				opened = nil
				row.Size = UDim2.new(1, 0, 0, 40)
			end
		end
		function option:SetValue(value, isClick)
			self.Value = table.find(list, value) and value or list[1] or "None"
			refreshTitle()
			closeList()
			if def.Function then
				task.spawn(def.Function, self.Value, isClick == true)
			end
		end
		function option:Set(v)
			self:SetValue(v, false)
		end
		refreshTitle()
		button.MouseButton1Click:Connect(function()
			if not opened then
				arrow.Rotation = 270
				row.Size = UDim2.new(1, 0, 0, 43 + (#list - 1) * 26)
				opened = make("Frame", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 27),
					Size = UDim2.new(1, 0, 0, (#list - 1) * 26),
					Parent = button,
				})
				local index = 0
				for _, v in ipairs(list) do
					if v ~= option.Value then
						local entry = make("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = MAIN,
							BorderSizePixel = 0,
							FontFace = FONT,
							Position = UDim2.fromOffset(0, index * 26),
							Size = UDim2.new(1, 0, 0, 26),
							Text = HS:rep(9) .. tostring(v),
							TextColor3 = dark(TEXT, 0.16),
							TextSize = 13,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextXAlignment = Enum.TextXAlignment.Left,
							Parent = opened,
						})
						entry.MouseEnter:Connect(function()
							entry.BackgroundColor3 = light(MAIN, 0.02)
							entry.TextColor3 = TEXT
						end)
						entry.MouseLeave:Connect(function()
							entry.BackgroundColor3 = MAIN
							entry.TextColor3 = dark(TEXT, 0.16)
						end)
						entry.MouseButton1Click:Connect(function()
							option:SetValue(v, true)
						end)
						index = index + 1
					end
				end
			else
				option:SetValue(option.Value, true)
			end
		end)
		row.MouseEnter:Connect(function()
			tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.0875) })
		end)
		row.MouseLeave:Connect(function()
			tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.034) })
		end)
		parentOptions[def.Name] = option
		return option

	elseif typ == "Button" then
		local option = { Type = "Button", Name = def.Name }
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 31),
			Text = "",
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip)
		local holder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.05),
			Position = UDim2.fromOffset(10, 2),
			Size = UDim2.fromOffset(200, 27),
			Parent = row,
		})
		addCorner(holder)
		local title = make("TextLabel", {
			BackgroundColor3 = MAIN,
			FontFace = FONT,
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 1, -4),
			Text = def.Name,
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 14,
			Parent = holder,
		})
		addCorner(title, UDim.new(0, 4))
		option.Object = row
		row.MouseEnter:Connect(function()
			tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.0875) })
		end)
		row.MouseLeave:Connect(function()
			tween(holder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.05) })
		end)
		row.MouseButton1Click:Connect(function()
			if def.Function then
				task.spawn(def.Function)
			end
		end)
		parentOptions[def.Name] = option
		return option

	elseif typ == "Input" or typ == "TextBox" then
		local option = {
			Type = "Input",
			Name = def.Name,
			Value = def.Default or "",
		}
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 58),
			Text = "",
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip)
		local title = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Position = UDim2.fromOffset(10, 3),
			Size = UDim2.new(1, -10, 0, 20),
			Text = def.Name,
			TextColor3 = TEXT,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		local holder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.02),
			Position = UDim2.fromOffset(10, 23),
			Size = UDim2.new(1, -20, 0, 29),
			Parent = row,
		})
		addCorner(holder, UDim.new(0, 4))
		local inputBox = make("TextBox", {
			BackgroundTransparency = 1,
			ClearTextOnFocus = false,
			FontFace = FONT,
			PlaceholderColor3 = dark(TEXT, 0.31),
			PlaceholderText = def.Placeholder or "Click to set",
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -8, 1, 0),
			Text = tostring(option.Value),
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = holder,
		})
		option.Object = row
		function option:Set(v)
			self.Value = tostring(v or "")
			inputBox.Text = self.Value
		end
		row.MouseButton1Click:Connect(function()
			inputBox:CaptureFocus()
		end)
		inputBox.FocusLost:Connect(function(enter)
			option.Value = inputBox.Text
			if def.Function then
				task.spawn(def.Function, inputBox.Text, enter)
			end
		end)
		parentOptions[def.Name] = option
		return option

	elseif typ == "Bind" then
		local option = {
			Type = "Bind",
			Name = def.Name,
			Key = type(def.Default) == "string" and def.Default or nil,
		}
		local row = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = dark(parentBg, def.Darker and 0.02 or 0),
			BorderSizePixel = 0,
			FontFace = FONT,
			Size = UDim2.new(1, 0, 0, 40),
			Text = HS:rep(10) .. def.Name,
			TextColor3 = dark(TEXT, 0.16),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = parentFrame,
		})
		addTooltip(row, def.Tooltip)
		local bindButton = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.92,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(20, 20),
			Text = "",
			Parent = row,
		})
		addCorner(bindButton, UDim.new(0, 4))
		local bindIcon = make("ImageLabel", {
			BackgroundTransparency = 1,
			Image = ASSETS.bind,
			ImageColor3 = dark(TEXT, 0.43),
			Position = UDim2.new(0.5, -5, 0, 5),
			Size = UDim2.fromOffset(10, 10),
			Parent = bindButton,
		})
		local bindLabel = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Position = UDim2.fromOffset(-1, 0),
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextColor3 = dark(TEXT, 0.43),
			TextSize = 12,
			Visible = option.Key ~= nil,
			Parent = bindButton,
		})
		if option.Key then
			bindIcon.Visible = false
			bindLabel.Text = option.Key
		end
		option.Object = row
		local function showKey()
			bindLabel.Text = option.Key or ""
			bindLabel.Visible = option.Key ~= nil
			bindIcon.Visible = option.Key == nil
		end
		function option:SetKey(key)
			self.Key = key
			showKey()
		end
		bindButton.MouseButton1Click:Connect(function()
			startBind({
				onStart = function()
					bindLabel.Text = "..."
					bindLabel.Visible = true
					bindIcon.Visible = false
				end,
				onKey = function(key)
					option.Key = key
					showKey()
					if def.Function then
						task.spawn(def.Function, key)
					end
				end,
			})
		end)
		parentOptions[def.Name] = option
		return option
	end
end

-- 模块（220x40 行 + 下方设置面板）
local function buildModule(cat, def, order)
	local module = {
		Name = def.Name,
		Category = cat.Name,
		Enabled = false,
		Visible = true,
		Options = {},
		Rows = {},
		BindKey = nil,
		Index = #UI.ModuleList + 1,
		Order = order,
	}
	local button = make("TextButton", {
		Name = def.Name,
		AutoButtonColor = false,
		BackgroundColor3 = MAIN,
		BorderSizePixel = 0,
		FontFace = FONT,
		Size = UDim2.fromOffset(220, 40),
		Text = HS:rep(12) .. def.Name,
		TextColor3 = dark(TEXT, 0.16),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = cat.Children,
	})
	button.LayoutOrder = order * 2
	module.Object = button
	addTooltip(button, def.Tooltip)
	local gradient = make("UIGradient", { Enabled = false, Rotation = 90, Parent = button })
	local moduleChildren = make("Frame", {
		Name = def.Name .. "Children",
		BackgroundColor3 = dark(MAIN, 0.02),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		Visible = false,
		Parent = cat.Children,
	})
	moduleChildren.LayoutOrder = order * 2 + 1
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = moduleChildren,
	})
	local dotsButton = make("TextButton", {
		BackgroundTransparency = 1,
		Name = "Dots",
		Position = UDim2.new(1, -25, 0, 0),
		Size = UDim2.fromOffset(25, 40),
		Text = "",
		Parent = button,
	})
	local dots = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.settingdots,
		ImageColor3 = light(MAIN, 0.37),
		Name = "Dots",
		Position = UDim2.fromOffset(4, 12),
		Size = UDim2.fromOffset(3, 16),
		Parent = dotsButton,
	})
	local divider = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(48, 48, 48),
		BackgroundTransparency = 0.52,
		BorderSizePixel = 0,
		Name = "Divider",
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		Visible = false,
		Parent = button,
	})
	-- 模块行的按键绑定按钮
	local bindButton = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Name = "Bind",
		Position = UDim2.new(1, -36, 0, 10),
		Size = UDim2.fromOffset(20, 20),
		Text = "",
		Visible = false,
		Parent = button,
	})
	addCorner(bindButton, UDim.new(0, 4))
	local bindIcon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.bind,
		ImageColor3 = dark(TEXT, 0.43),
		Name = "Icon",
		Position = UDim2.new(0.5, -5, 0, 5),
		Size = UDim2.fromOffset(10, 10),
		Parent = bindButton,
	})
	local bindLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(-1, 0),
		Size = UDim2.fromScale(1, 1),
		Text = "",
		TextColor3 = dark(TEXT, 0.43),
		TextSize = 12,
		Visible = false,
		Parent = bindButton,
	})
	module.BindButton = bindButton
	local isHover = false

	for i, sdef in ipairs(def.Settings or {}) do
		local option = buildSetting(module.Options, moduleChildren, dark(MAIN, 0.02), sdef)
		if option then
			table.insert(module.Rows, option)
		end
	end

	local function syncBind()
		local hasKey = module.BindKey ~= nil
		bindLabel.Text = module.BindKey or ""
		bindLabel.Visible = hasKey
		bindIcon.Visible = not hasKey
		bindButton.Visible = isHover or moduleChildren.Visible
	end

	local function paintModule()
		if module.Enabled then
			local c = accentColor()
			button.BackgroundColor3 = c
			button.TextColor3 = textOnAccent(c)
			divider.Visible = true
			gradient.Enabled = false
			dots.ImageColor3 = Color3.fromRGB(50, 50, 50)
			bindIcon.ImageColor3 = dark(TEXT, 0.43)
			bindLabel.TextColor3 = dark(TEXT, 0.43)
		else
			local highlight = isHover or moduleChildren.Visible
			button.BackgroundColor3 = highlight and light(MAIN, 0.02) or MAIN
			button.TextColor3 = highlight and TEXT or dark(TEXT, 0.16)
			divider.Visible = false
			gradient.Enabled = false
			dots.ImageColor3 = light(MAIN, 0.37)
			bindIcon.ImageColor3 = dark(TEXT, 0.43)
			bindLabel.TextColor3 = dark(TEXT, 0.43)
		end
	end

	function module:Toggle(silent)
		self.Enabled = not self.Enabled
		paintModule()
		if not silent and UI.Settings.toggleAlerts then
			notify(self.Name, self.Enabled and "Enabled" or "Disabled", 1.5)
		end
		if def.Function then
			task.spawn(def.Function, self.Enabled)
		end
		if updateTextGUI then
			updateTextGUI()
		end
		if UI.refreshSearch then
			task.defer(UI.refreshSearch)
		end
	end
	function module:SetEnabled(v, silent)
		if self.Enabled ~= (v == true) then
			self:Toggle(silent)
		end
	end
	function module:SetVisible(v)
		self.Visible = v == true
		button.Visible = self.Visible
	end

	button.MouseEnter:Connect(function()
		isHover = true
		paintModule()
		syncBind()
	end)
	button.MouseLeave:Connect(function()
		isHover = false
		paintModule()
		syncBind()
	end)
	button.MouseButton1Click:Connect(function()
		module:Toggle()
	end)
	button.MouseButton2Click:Connect(function()
		moduleChildren.Visible = not moduleChildren.Visible
		paintModule()
		syncBind()
	end)
	dotsButton.MouseButton1Click:Connect(function()
		moduleChildren.Visible = not moduleChildren.Visible
		paintModule()
		syncBind()
	end)
	dotsButton.MouseButton2Click:Connect(function()
		moduleChildren.Visible = not moduleChildren.Visible
		paintModule()
		syncBind()
	end)
	dotsButton.MouseEnter:Connect(function()
		if not module.Enabled then
			dots.ImageColor3 = TEXT
		end
	end)
	dotsButton.MouseLeave:Connect(function()
		if not module.Enabled then
			dots.ImageColor3 = light(MAIN, 0.37)
		end
	end)
	bindButton.MouseButton1Click:Connect(function()
		startBind({
			onStart = function()
				bindLabel.Text = "..."
				bindLabel.Visible = true
				bindIcon.Visible = false
			end,
			onKey = function(key)
				module.BindKey = key
				syncBind()
			end,
		})
	end)

	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		local sc = scale.Scale > 0 and scale.Scale or 1
		moduleChildren.Size = UDim2.new(1, 0, 0, layout.AbsoluteContentSize.Y / sc)
	end)
	task.defer(function()
		local sc = scale.Scale > 0 and scale.Scale or 1
		moduleChildren.Size = UDim2.new(1, 0, 0, layout.AbsoluteContentSize.Y / sc)
	end)
	addAccentRefresh(function(c)
		if module.Enabled then
			button.BackgroundColor3 = c
			button.TextColor3 = textOnAccent(c)
		end
	end)
	syncBind()
	paintModule()

	moduleChildren.Visible = false
	module.Layout = layout
	module.Children = moduleChildren
	module.BindIcon = bindIcon
	module.BindLabel = bindLabel
	module.Dots = dots
	module.Object = button
	table.insert(cat.Modules, module)
	table.insert(UI.ModuleList, module)
	UI.Modules[module.Name] = module
	return module
end

-- 主窗口里的分类 / 设置按钮
local windowOrder = {}
local raiseHooked = setmetatable({}, { __mode = "k" })
local function bringToFront(win)
	if not win then
		return
	end
	local n = #windowOrder
	if windowOrder[n] == win then
		return
	end
	for i = n, 1, -1 do
		if windowOrder[i] == win then
			table.remove(windowOrder, i)
			break
		end
	end
	table.insert(windowOrder, win)
	for i, w in ipairs(windowOrder) do
		w.ZIndex = 10 + i
	end
end

local function hookRaiseObject(obj, win)
	if not obj or raiseHooked[obj] then
		return
	end
	if not obj:IsA("GuiObject") then
		return
	end
	raiseHooked[obj] = true
	obj.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			bringToFront(win)
		end
	end)
end

-- 窗口里的任意位置按下时置顶（Windows 那种点哪个窗口哪个窗口到最前）
local function setupWindowRaise(win)
	hookRaiseObject(win, win)
	for _, obj in ipairs(win:GetDescendants()) do
		hookRaiseObject(obj, win)
	end
	win.DescendantAdded:Connect(function(obj)
		hookRaiseObject(obj, win)
	end)
end
UI.setupWindowRaise = setupWindowRaise
UI.bringToFront = bringToFront

-- 手机小屏：窗口打开/展开时把窗口拉回屏幕内，避免整列跑到屏幕外
local function clampWindow(win)
	if not win or not win.Parent then
		return
	end
	local sc = scale.Scale > 0 and scale.Scale or 1
	local screenW = gui.AbsoluteSize.X / sc
	local screenH = gui.AbsoluteSize.Y / sc
	local pos = win.Position
	local x = pos.X.Scale * screenW + pos.X.Offset
	local y = pos.Y.Scale * screenH + pos.Y.Offset
	local abs = win.AbsoluteSize
	local w = abs.X / sc
	local h = abs.Y / sc
	x = math.clamp(x, 0, math.max(0, screenW - w))
	y = math.clamp(y, 0, math.max(0, screenH - h))
	win.Position = UDim2.fromOffset(x, y)
end
UI.clampWindow = clampWindow

local function getScreenSize()
	local sc = scale.Scale > 0 and scale.Scale or 1
	return gui.AbsoluteSize.X / sc, gui.AbsoluteSize.Y / sc
end
UI.getScreenSize = getScreenSize

-- 在手机小屏上同时限制窗口高度：内容超出时让 ScrollingFrame 真正滚起来
local function fitWindowHeight(win, fullHeight, minHeight)
	if not win or not win.Parent then
		return
	end
	local screenW, screenH = getScreenSize()
	local margin = 8
	minHeight = minHeight or 80
	local pos = win.Position
	local x = pos.X.Scale * screenW + pos.X.Offset
	local y = pos.Y.Scale * screenH + pos.Y.Offset
	y = math.clamp(y, 0, math.max(0, screenH - minHeight))
	x = math.clamp(x, 0, math.max(0, screenW - 220))
	local available = screenH - y - margin
	local h = math.min(fullHeight, math.max(minHeight, available))
	win.Size = UDim2.fromOffset(220, h)
	win.Position = UDim2.fromOffset(x, y)
end
UI.fitWindowHeight = fitWindowHeight

local function makeMenuButton(parent, def)
	local row = make("TextButton", {
		Name = def.Name,
		AutoButtonColor = false,
		BackgroundColor3 = MAIN,
		BorderSizePixel = 0,
		FontFace = FONT,
		Size = UDim2.fromOffset(220, 40),
		Text = (def.Icon and HS:rep(39) or HS:rep(10)) .. def.Name,
		TextColor3 = dark(TEXT, 0.16),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	})
	local component = {
		Name = def.Name,
		Object = row,
		Enabled = false,
	}
	if def.Icon then
		local icon = make("ImageLabel", {
			BackgroundTransparency = 1,
			Image = def.Icon,
			ImageColor3 = dark(TEXT, 0.16),
			Position = UDim2.fromOffset(16, 13),
			Size = def.Size or UDim2.fromOffset(14, 14),
			Parent = row,
		})
		component.Icon = icon
	end
	local arrow = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.expandarrow,
		ImageColor3 = light(MAIN, 0.37),
		Name = "Arrow",
		Position = UDim2.new(1, -20, 0, 16),
		Size = UDim2.fromOffset(4, 8),
		Parent = row,
	})
	if def.ProfileLabel then
		local label = make("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			BackgroundColor3 = light(MAIN, 0.04),
			FontFace = FONT,
			Position = UDim2.new(1, -36, 0, 8),
			Size = UDim2.fromOffset(53, 24),
			Text = "default",
			TextColor3 = dark(TEXT, 0.29),
			TextSize = 12,
			Parent = row,
		})
		addCorner(label)
		UI.ProfileLabel = label
	end
	addTooltip(row, def.Tooltip)
	function component:Toggle()
		if def.Window then
			self.Enabled = not self.Enabled
			tween(arrow, TweenInfo.new(0.16), {
				Position = UDim2.new(1, self.Enabled and -14 or -20, 0, 16),
			})
			row.TextColor3 = self.Enabled and accentColor() or TEXT
			if self.Icon then
				self.Icon.ImageColor3 = row.TextColor3
			end
			row.BackgroundColor3 = light(MAIN, 0.02)
			def.Window.Visible = self.Enabled
			if self.Enabled then
				bringToFront(def.Window)
				clampWindow(def.Window)
			end
		elseif def.Function then
			task.spawn(def.Function)
		end
	end
	row.MouseEnter:Connect(function()
		if not component.Enabled then
			row.TextColor3 = TEXT
			row.BackgroundColor3 = light(MAIN, 0.02)
			if component.Icon then
				component.Icon.ImageColor3 = TEXT
			end
		end
	end)
	row.MouseLeave:Connect(function()
		if not component.Enabled then
			row.TextColor3 = dark(TEXT, 0.16)
			row.BackgroundColor3 = MAIN
			if component.Icon then
				component.Icon.ImageColor3 = dark(TEXT, 0.16)
			end
		end
	end)
	row.MouseButton1Click:Connect(function()
		component:Toggle()
	end)
	addAccentRefresh(function()
		if component.Enabled then
			row.TextColor3 = accentColor()
			if component.Icon then
				component.Icon.ImageColor3 = row.TextColor3
			end
		end
	end)
	return component
end

-- ---------- 主窗口 ----------
local mainWindow, mainChildren, mainLayout
local openMainSettings, openPane, closePane
local mainBaseHeight = 0
local function recalcMainHeight()
	if not mainWindow then
		return
	end
	local sc = scale.Scale > 0 and scale.Scale or 1
	if mainChildren and mainChildren.Visible then
		mainBaseHeight = mainLayout.AbsoluteContentSize.Y / sc
	end
	if mainChildren then
		mainChildren.CanvasSize = UDim2.fromOffset(0, mainBaseHeight)
	end
	local screenW, screenH = getScreenSize()
	local pos = mainWindow.Position
	local mainY = pos.Y.Scale * screenH + pos.Y.Offset
	local maxMain = math.max(140, screenH - math.max(0, mainY) - 8)
	local desired = 42 + mainBaseHeight
	if UI.currentPane and UI.currentPane.Object.Visible then
		desired = math.max(desired, 37 + UI.currentPane.Object.AbsoluteSize.Y / sc)
	end
	mainWindow.Size = UDim2.fromOffset(220, math.min(desired, maxMain))
end
UI.recalcMainHeight = recalcMainHeight

local function createMainWindow()
	mainWindow = make("TextButton", {
		Name = "GUICategory",
		AutoButtonColor = false,
		BackgroundColor3 = dark(MAIN, 0.02),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, 60),
		Size = UDim2.fromOffset(220, 41),
		Text = "",
		Parent = clickgui,
	})
	addBlur(mainWindow)
	addCorner(mainWindow)
	addStroke(mainWindow)
	setupWindowRaise(mainWindow)
	local header = make("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 37),
		Parent = mainWindow,
	})
	local logo = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.vapelogomini,
		ImageColor3 = Color3.new(1, 1, 1),
		Name = "VapeLogo",
		Position = UDim2.fromOffset(12, 11),
		Size = UDim2.fromOffset(55, 16),
		Parent = header,
	})
	make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.v4mini,
		Name = "V4Logo",
		Position = UDim2.new(1, -1, 0, 0),
		Size = UDim2.fromOffset(23, 16),
		Parent = logo,
	})
	local discord = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.discord,
		Position = UDim2.new(1, -56, 0, 11),
		Size = UDim2.fromOffset(16, 16),
		Parent = header,
	})
	addTooltip(discord, "Join discord")
	local settingsButton = make("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -40, 0, 0),
		Size = UDim2.fromOffset(40, 40),
		Text = "",
		Parent = header,
	})
	local settingsIcon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.settings,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.fromOffset(15, 12),
		Size = UDim2.fromOffset(14, 14),
		Parent = settingsButton,
	})
	addTooltip(settingsButton, "Open settings")
	local minimizeButton = make("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -80, 0, 0),
		Size = UDim2.fromOffset(24, 40),
		Text = "",
		Parent = header,
	})
	local minimizeIcon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.min,
		ImageColor3 = light(MAIN, 0.24),
		Position = UDim2.fromOffset(5, 13),
		Size = UDim2.fromOffset(14, 14),
		Parent = minimizeButton,
	})
	addTooltip(minimizeButton, "Minimize / close GUI")
	minimizeButton.MouseEnter:Connect(function()
		minimizeIcon.ImageColor3 = TEXT
	end)
	minimizeButton.MouseLeave:Connect(function()
		minimizeIcon.ImageColor3 = light(MAIN, 0.24)
	end)
	minimizeButton.MouseButton1Click:Connect(function()
		setOpen(false)
	end)
	mainChildren = make("ScrollingFrame", {
		Name = "Children",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 37),
		Size = UDim2.new(1, 0, 1, -33),
		CanvasSize = UDim2.new(),
		ScrollingEnabled = true,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.35,
		Parent = mainWindow,
	})
	mainLayout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = mainChildren,
	})
	addDrag(mainWindow, header)
	discord.MouseButton1Click:Connect(function()
		notify("Vape", "Discord: discord.gg/VZEQJxMSnG", 4)
	end)
	settingsButton.MouseEnter:Connect(function()
		settingsIcon.ImageColor3 = TEXT
	end)
	settingsButton.MouseLeave:Connect(function()
		settingsIcon.ImageColor3 = light(MAIN, 0.37)
	end)
	settingsButton.MouseButton1Click:Connect(function()
		if openMainSettings then
			openMainSettings()
		end
	end)
	UI.mainWindow = mainWindow
	UI.mainChildren = mainChildren
	UI.mainLayout = mainLayout
end

-- ---------- 分类窗口 ----------
local function createCategory(def, index)
	local win = make("TextButton", {
		Name = def.Name .. "Category",
		AutoButtonColor = false,
		BackgroundColor3 = MAIN,
		Position = UDim2.fromOffset(236 + 230 * index, 60),
		Size = UDim2.fromOffset(220, 41),
		Text = "",
		Visible = false,
		Parent = clickgui,
	})
	addBlur(win)
	addCorner(win)
	addStroke(win)
	setupWindowRaise(win)
	local header = make("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 41),
		Parent = win,
	})
	local iconSize = def.Size or UDim2.fromOffset(14, 14)
	local icon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = def.Icon,
		ImageColor3 = TEXT,
		Position = UDim2.fromOffset(12, iconSize.X.Offset > 20 and 14 or 13),
		Size = iconSize,
		Parent = header,
	})
	local title = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Size = UDim2.new(1, -(iconSize.X.Offset > 18 and 40 or 33), 0, 41),
		Position = UDim2.fromOffset(iconSize.X.Offset > 18 and 40 or 33, 0),
		Text = def.Name,
		TextColor3 = TEXT,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = header,
	})
	local arrowButton = make("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -29, 0, 0),
		Size = UDim2.fromOffset(27, 40),
		Text = "",
		Parent = header,
	})
	local arrow = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.downexpand,
		ImageColor3 = Color3.fromRGB(140, 140, 140),
		Size = UDim2.fromOffset(9, 4),
		Position = UDim2.fromOffset(9, 18),
		Rotation = 180,
		Parent = arrowButton,
	})
	local children = make("ScrollingFrame", {
		Name = "Children",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		Position = UDim2.fromOffset(0, 37),
		Size = UDim2.new(1, 0, 1, -41),
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.35,
		ScrollingEnabled = true,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = win,
	})
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = children,
	})
	local divider = make("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.928,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 37),
		Size = UDim2.new(1, 0, 0, 1),
		Visible = false,
		Parent = win,
	})
	addDrag(win, header)
	local cat = {
		Name = def.Name,
		Def = def,
		Window = win,
		Header = header,
		Children = children,
		Layout = layout,
		Expanded = false,
		Modules = {},
		Icon = icon,
		Arrow = arrow,
	}
	UI.CategoryWindows[def.Name] = cat
	UI.CategoryButtons[def.Name] = makeMenuButton(mainChildren, {
		Name = def.Name,
		Icon = def.Icon,
		Size = def.Size,
		Window = win,
	})

	local function setExpanded(state)
		cat.Expanded = state == true
		children.Visible = cat.Expanded
		arrow.Rotation = cat.Expanded and 0 or 180
		local sc = scale.Scale > 0 and scale.Scale or 1
		if cat.Expanded then
			fitWindowHeight(win, math.min(41 + layout.AbsoluteContentSize.Y / sc, 601), 41 + 60)
		else
			fitWindowHeight(win, 41, 41)
		end
		divider.Visible = children.CanvasPosition.Y > 10 and children.Visible
	end
	function cat:SetExpanded(state)
		setExpanded(state)
	end
	function cat:Clamp()
		if win.Visible then
			clampWindow(win)
		end
	end
	arrowButton.MouseButton1Click:Connect(function()
		setExpanded(not cat.Expanded)
	end)
	arrowButton.MouseEnter:Connect(function()
		arrow.ImageColor3 = Color3.fromRGB(220, 220, 220)
	end)
	arrowButton.MouseLeave:Connect(function()
		arrow.ImageColor3 = Color3.fromRGB(140, 140, 140)
	end)
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			setExpanded(not cat.Expanded)
		end
	end)
	for i, mdef in ipairs(def.Modules or {}) do
		buildModule(cat, mdef, i)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		local sc = scale.Scale > 0 and scale.Scale or 1
		children.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y / sc)
		if cat.Expanded then
			fitWindowHeight(win, math.min(41 + layout.AbsoluteContentSize.Y / sc, 601), 41 + 60)
		end
	end)
	children:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		divider.Visible = children.CanvasPosition.Y > 10 and children.Visible
	end)
	setExpanded(false)
	win.Visible = false
	return cat
end

-- ---------- Friends / Profiles / Targets 列表窗口 ----------
local function createCategoryList(def, index)
	local isProfiles = def.Profiles == true
	local color = def.Color or Color3.fromRGB(5, 134, 105)
	local win = make("TextButton", {
		Name = def.Name .. "CategoryList",
		AutoButtonColor = false,
		BackgroundColor3 = MAIN,
		Position = UDim2.fromOffset(236 + 230 * index, 60),
		Size = UDim2.fromOffset(220, 45),
		Text = "",
		Visible = false,
		Parent = clickgui,
	})
	addBlur(win)
	addCorner(win)
	addStroke(win)
	setupWindowRaise(win)
	local header = make("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 45),
		Parent = win,
	})
	local iconSize = def.Size or UDim2.fromOffset(17, 16)
	local icon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = def.Icon,
		ImageColor3 = TEXT,
		Position = UDim2.fromOffset(12, iconSize.X.Offset > 20 and 13 or 12),
		Size = iconSize,
		Parent = header,
	})
	local title = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Size = UDim2.new(1, -(iconSize.X.Offset > 20 and 44 or 36), 0, 20),
		Position = UDim2.fromOffset(iconSize.X.Offset > 20 and 44 or 36, 12),
		Text = def.Name,
		TextColor3 = TEXT,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = header,
	})
	local arrowButton = make("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -40, 0, 0),
		Size = UDim2.fromOffset(40, 40),
		Text = "",
		Parent = header,
	})
	local arrow = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.downexpand,
		ImageColor3 = Color3.fromRGB(140, 140, 140),
		Position = UDim2.fromOffset(15, 20),
		Size = UDim2.fromOffset(9, 4),
		Rotation = 180,
		Parent = arrowButton,
	})
	local settingsButton = make("ImageButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Image = ASSETS.settings,
		ImageColor3 = dark(TEXT, 0.43),
		Position = UDim2.new(1, -56, 0, 15),
		Size = UDim2.fromOffset(14, 14),
		Parent = header,
	})
	local children = make("ScrollingFrame", {
		Name = "Children",
		Position = UDim2.fromOffset(0, 45),
		Size = UDim2.new(1, 0, 1, -45),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.35,
		ScrollingEnabled = true,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		Parent = win,
	})
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = children,
	})
	local divider = make("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.928,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 41),
		Size = UDim2.new(1, 0, 0, 1),
		Visible = false,
		Parent = win,
	})
	local function makeAddBox()
		local addBox = make("Frame", {
			Size = UDim2.fromOffset(200, 31),
			BackgroundColor3 = light(MAIN, 0.02),
			BorderSizePixel = 0,
			Parent = children,
		})
		addCorner(addBox)
		make("Frame", {
			BackgroundColor3 = dark(MAIN, 0.02),
			Position = UDim2.fromOffset(1, 1),
			Size = UDim2.new(1, -2, 1, -2),
			Parent = addBox,
		})
		addCorner(addBox)
		local box = make("TextBox", {
			BackgroundTransparency = 1,
			ClearTextOnFocus = false,
			FontFace = FONT,
			PlaceholderText = def.Placeholder or "Add entry...",
			PlaceholderColor3 = Color3.fromRGB(204, 204, 204),
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -35, 1, 0),
			Text = "",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = addBox,
		})
		local addButton = make("ImageButton", {
			BackgroundTransparency = 1,
			Image = ASSETS.add,
			ImageColor3 = color,
			ImageTransparency = 0.3,
			Position = UDim2.new(1, -26, 0, 8),
			Size = UDim2.fromOffset(16, 16),
			Parent = addBox,
		})
		return addBox, box, addButton
	end
	local addBox, addInput, addButton = makeAddBox()
	addBox.LayoutOrder = 0
	addDrag(win, header)
	local list = {
		Name = def.Name,
		Window = win,
		Header = header,
		Children = children,
		Layout = layout,
		Expanded = false,
		Profiles = isProfiles,
		List = {},
		ListEnabled = {},
		Entries = {},
		Selected = isProfiles and "default" or nil,
		Color = color,
	}
	if isProfiles then
		UI.currentProfile = "default"
	end
	UI.CategoryLists[def.Name] = list
	UI.CategoryButtons[def.Name] = makeMenuButton(mainChildren, {
		Name = def.Name,
		Icon = def.Icon,
		Size = def.Size,
		Window = win,
		ProfileLabel = isProfiles,
	})
	if isProfiles then
		table.insert(list.List, { Name = "default", Key = nil })
	end
	if def.Name == "Friends" then
		list.HasFriendsSettings = true
	end

	local function refreshEntries()
		for _, e in ipairs(list.Entries) do
			e:Destroy()
		end
		table.clear(list.Entries)
		local order = 1
		for _, item in ipairs(list.List) do
			local entry = make("TextButton", {
				Name = item.Name or tostring(item),
				Size = UDim2.fromOffset(200, isProfiles and 32 or 31),
				BackgroundColor3 = light(MAIN, 0.02),
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = order,
				Parent = children,
			})
			order = order + 1
			addCorner(entry)
			if isProfiles then
				local selected = list.Selected == item.Name
				local stroke = addStroke(entry, light(MAIN, 0.1), 0.2)
				stroke.Enabled = selected
				local label = make("TextLabel", {
					BackgroundTransparency = 1,
					FontFace = FONT,
					Name = "Title",
					Position = UDim2.fromOffset(10, 0),
					Size = UDim2.new(1, -10, 1, 0),
					Text = item.Name,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = selected and TEXT or dark(TEXT, 0.4),
					TextSize = 15,
					Parent = entry,
				})
				local dotsButton = make("TextButton", {
					BackgroundTransparency = 1,
					Name = "Dots",
					Position = UDim2.new(1, -25, 0, 0),
					Size = UDim2.fromOffset(25, 32),
					Text = "",
					Parent = entry,
				})
				local dots = make("ImageLabel", {
					BackgroundTransparency = 1,
					Image = ASSETS.settingdots,
					ImageColor3 = light(MAIN, 0.37),
					Position = UDim2.fromOffset(11, 9),
					Size = UDim2.fromOffset(3, 16),
					Parent = dotsButton,
				})
				if item.Key then
					local bind = make("TextLabel", {
						BackgroundTransparency = 1,
						FontFace = FONT,
						Position = UDim2.new(1, -45, 0, 0),
						Size = UDim2.fromOffset(20, 32),
						Text = item.Key,
						TextColor3 = dark(TEXT, 0.43),
						TextSize = 12,
						Parent = entry,
					})
					bind.Name = "Bind"
				end
				local function select()
					list.Selected = item.Name
					UI.currentProfile = item.Name
					if UI.ProfileLabel then
						UI.ProfileLabel.Text = item.Name
					end
					refreshEntries()
				end
				entry.MouseButton1Click:Connect(select)
				dotsButton.MouseButton1Click:Connect(select)
				dotsButton.MouseEnter:Connect(function()
					dots.ImageColor3 = TEXT
				end)
				dotsButton.MouseLeave:Connect(function()
					dots.ImageColor3 = light(MAIN, 0.37)
				end)
			else
				local indexInList = table.find(list.List, item)
				local enabled = table.find(list.ListEnabled, item) ~= nil
				local bkg = make("Frame", {
					BackgroundColor3 = MAIN,
					Position = UDim2.fromOffset(1, 1),
					Size = UDim2.new(1, -2, 1, -2),
					Visible = false,
					Parent = entry,
				})
				addCorner(bkg)
				local dot = make("Frame", {
					BackgroundColor3 = enabled and color or light(MAIN, 0.37),
					Position = UDim2.fromOffset(10, 12),
					Size = UDim2.fromOffset(10, 11),
					Parent = entry,
				})
				addCorner(dot, UDim.new(1, 0))
				local dotIn = make("Frame", {
					BackgroundColor3 = enabled and color or light(MAIN, 0.02),
					Position = UDim2.fromOffset(1, 1),
					Size = UDim2.fromOffset(8, 9),
					Parent = dot,
				})
				local label = make("TextLabel", {
					BackgroundTransparency = 1,
					FontFace = FONT,
					Position = UDim2.fromOffset(30, 0),
					Size = UDim2.new(1, -30, 1, 0),
					Text = item,
					TextColor3 = dark(TEXT, 0.16),
					TextSize = 15,
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = entry,
				})
				local closeButton = make("ImageButton", {
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					Image = ASSETS.closetiny,
					ImageColor3 = light(TEXT, 0.2),
					ImageTransparency = 0.5,
					Position = UDim2.new(1, -27, 0, 8),
					Size = UDim2.fromOffset(18, 17),
					Parent = entry,
				})
				addCorner(closeButton, UDim.new(1, 0))
				local function toggleEntry()
					local idx = table.find(list.ListEnabled, item)
					if idx then
						table.remove(list.ListEnabled, idx)
					else
						table.insert(list.ListEnabled, item)
					end
					refreshEntries()
				end
				entry.MouseEnter:Connect(function()
					bkg.Visible = true
				end)
				entry.MouseLeave:Connect(function()
					bkg.Visible = false
				end)
				entry.MouseButton1Click:Connect(toggleEntry)
				closeButton.MouseButton1Click:Connect(function()
					local idx = table.find(list.List, item)
					if idx then
						table.remove(list.List, idx)
					end
					idx = table.find(list.ListEnabled, item)
					if idx then
						table.remove(list.ListEnabled, idx)
					end
					refreshEntries()
				end)
			end
			table.insert(list.Entries, entry)
		end
		local sc = scale.Scale > 0 and scale.Scale or 1
		children.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y / sc)
		if list.Expanded then
			win.Size = UDim2.fromOffset(220, math.min(45 + layout.AbsoluteContentSize.Y / sc, 601))
		end
	end

	local function addValue()
		local value = addInput.Text
		if value == "" then
			return
		end
		if isProfiles then
			local exists = false
			for _, item in ipairs(list.List) do
				if item.Name == value then
					exists = true
					break
				end
			end
			if not exists then
				table.insert(list.List, { Name = value })
			end
		else
			if not table.find(list.List, value) then
				table.insert(list.List, value)
				table.insert(list.ListEnabled, value)
			end
		end
		addInput.Text = ""
		refreshEntries()
	end
	addInput.FocusLost:Connect(function(enter)
		if enter then
			addValue()
		end
	end)
	addButton.MouseButton1Click:Connect(addValue)

	local function setExpanded(state)
		list.Expanded = state == true
		children.Visible = list.Expanded
		arrow.Rotation = list.Expanded and 0 or 180
		local sc = scale.Scale > 0 and scale.Scale or 1
		if list.Expanded then
			fitWindowHeight(win, math.min(45 + layout.AbsoluteContentSize.Y / sc, 601), 45 + 60)
		else
			fitWindowHeight(win, 45, 45)
		end
		divider.Visible = children.CanvasPosition.Y > 10 and children.Visible
	end
	function list:SetExpanded(state)
		setExpanded(state)
	end
	arrowButton.MouseButton1Click:Connect(function()
		setExpanded(not list.Expanded)
	end)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		local sc = scale.Scale > 0 and scale.Scale or 1
		children.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y / sc)
		if list.Expanded then
			fitWindowHeight(win, math.min(45 + layout.AbsoluteContentSize.Y / sc, 601), 45 + 60)
		end
	end)
	children:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		divider.Visible = children.CanvasPosition.Y > 10 and children.Visible
	end)
	settingsButton.MouseButton1Click:Connect(function()
		notify(def.Name, "Settings are UI-only in this demo", 2)
	end)
	list.Refresh = refreshEntries
	refreshEntries()
	setExpanded(false)
	win.Visible = false
	return list
end

-- ---------- 搜索栏 ----------
local searchBar
local function updateLegitUIVisible(v)
	if not searchBar then
		return
	end
	v = v == true
	searchBar.Legit.Visible = v
	searchBar.LegitDivider.Visible = v
	searchBar.Box.Size = UDim2.new(1, v and -50 or -10, 0, 37)
	searchBar.Box.Position = UDim2.fromOffset(v and 50 or 10, 0)
end
UI.updateLegitUIVisible = updateLegitUIVisible

local function createSearchBar()
	local search = make("Frame", {
		Name = "Search",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = dark(MAIN, 0.02),
		BorderSizePixel = 0,
		Position = UDim2.new(0.5, 0, 0, 13),
		Size = UDim2.fromOffset(220, 37),
		Parent = clickgui,
		ZIndex = 500,
	})
	addBlur(search)
	addCorner(search)
	addStroke(search)
	local icon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.search,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.new(1, -25, 0, 11),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 2,
		Parent = search,
	})
	local legitIcon = make("ImageButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Image = ASSETS.legit_switch,
		ImageColor3 = accentColor(),
		Name = "Legit",
		Position = UDim2.fromOffset(8, 11),
		Size = UDim2.fromOffset(29, 16),
		ZIndex = 2,
		Parent = search,
	})
	local legitDivider = make("Frame", {
		BackgroundColor3 = light(MAIN, 0.14),
		BorderSizePixel = 0,
		Name = "LegitDivider",
		Position = UDim2.fromOffset(43, 13),
		Size = UDim2.fromOffset(2, 12),
		ZIndex = 2,
		Parent = search,
	})
	local box = make("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = FONT,
		PlaceholderText = "",
		Position = UDim2.fromOffset(50, 0),
		Size = UDim2.new(1, -50, 0, 37),
		Text = "",
		TextColor3 = TEXT,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
		Parent = search,
	})
	local resultList = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		Position = UDim2.fromOffset(0, 34),
		ScrollBarThickness = 2,
		ScrollBarImageTransparency = 0.75,
		Size = UDim2.new(1, 0, 1, -37),
		Parent = search,
	})
	local resultLayout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = resultList,
	})
	local divider = make("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.928,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 33),
		Size = UDim2.new(1, 0, 0, 1),
		Visible = false,
		Parent = search,
	})
	local function rebuildResults()
		for _, child in ipairs(resultList:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local query = box.Text
		if query == "" then
			search.Size = UDim2.fromOffset(220, 37)
			resultList.CanvasSize = UDim2.new()
			divider.Visible = false
			return
		end
		local lower = query:lower()
		local count = 0
		for _, module in ipairs(UI.ModuleList) do
			if module.Name:lower():find(lower, 1, true) then
				count = count + 1
				local enabled = module.Enabled
				local bg = enabled and accentColor() or MAIN
				local row = make("TextButton", {
					AutoButtonColor = false,
					BackgroundColor3 = bg,
					BorderSizePixel = 0,
					FontFace = FONT,
					Size = UDim2.new(1, 0, 0, 40),
					Text = HS:rep(12) .. module.Name,
					TextColor3 = enabled and textOnAccent(bg) or dark(TEXT, 0.16),
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Left,
					LayoutOrder = count,
					Parent = resultList,
				})
				row.MouseButton1Click:Connect(function()
					module:Toggle()
				end)
				row.MouseButton2Click:Connect(function()
					local cat = UI.CategoryWindows[module.Category]
					if not cat then
						return
					end
					if not cat.Window.Visible then
						local btn = UI.CategoryButtons[module.Category]
						if btn then
							btn:Toggle()
						else
							cat.Window.Visible = true
						end
					else
						bringToFront(cat.Window)
					end
					cat:SetExpanded(true)
					task.defer(function()
						cat.Children.CanvasPosition = Vector2.new(0, math.max(0, ((module.Order or 1) - 1) * 40 - 200))
					end)
				end)
			end
		end
		local sc = scale.Scale > 0 and scale.Scale or 1
		local total = resultLayout.AbsoluteContentSize.Y / sc
		search.Size = UDim2.fromOffset(220, math.min(37 + total, 437))
		resultList.CanvasSize = UDim2.fromOffset(0, total)
		divider.Visible = resultList.CanvasPosition.Y > 10
	end
	UI.refreshSearch = function()
		if box.Text ~= "" then
			rebuildResults()
		end
	end
	box:GetPropertyChangedSignal("Text"):Connect(rebuildResults)
	resultList:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		divider.Visible = resultList.CanvasPosition.Y > 10
	end)
	legitIcon.MouseButton1Click:Connect(function()
		if not legitWindow then
			return
		end
		clickgui.Visible = false
		legitWindow.Visible = true
		legitWindow.Position = UDim2.new(0.5, -350, 0.5, -194)
		hideTooltip()
		if updateTextGUI then
			updateTextGUI()
		end
	end)
	addAccentRefresh(function(c)
		legitIcon.ImageColor3 = c
		if box.Text ~= "" then
			UI.refreshSearch()
		end
	end)
	searchBar = {
		Object = search,
		Box = box,
		Results = resultList,
		Layout = resultLayout,
		Legit = legitIcon,
		LegitDivider = legitDivider,
		Divider = divider,
	}
	UI.search = searchBar
	updateLegitUIVisible(UI.Settings.showLegit)
	search.Visible = UI.Settings.searchStyle == "Floating"
	return searchBar
end

-- ---------- Legit 模式窗口 ----------
local function createLegitWindow()
	local win = make("Frame", {
		Name = "LegitGUI",
		BackgroundColor3 = MAIN,
		Position = UDim2.new(0.5, -350, 0.5, -190),
		Size = UDim2.fromOffset(700, 380),
		Visible = false,
		ZIndex = 30,
		Parent = scaledgui,
	})
	addBlur(win)
	addCorner(win)
	local header = make("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 42),
		Parent = win,
	})
	addDrag(win, header)
	make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.legit_mode_icon,
		ImageColor3 = TEXT,
		Position = UDim2.fromOffset(18, 11),
		Size = UDim2.fromOffset(16, 16),
		Parent = header,
	})
	local close = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.min,
		ImageColor3 = light(MAIN, 0.24),
		Position = UDim2.new(1, -31, 0, 11),
		Size = UDim2.fromOffset(16, 16),
		Parent = header,
	})
	local holder = make("Frame", {
		BackgroundColor3 = dark(MAIN, 0.02),
		Position = UDim2.new(1, -253, 0, 42),
		Size = UDim2.fromOffset(242, 29),
		Parent = win,
	})
	addCorner(holder, UDim.new(0, 4))
	local holderStroke = addStroke(holder, light(MAIN, 0.02), 0)
	local searchIcon = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.search,
		ImageColor3 = light(MAIN, 0.42),
		Position = UDim2.new(1, -25, 0, 9),
		Size = UDim2.fromOffset(12, 12),
		Parent = holder,
	})
	local box = make("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = FONT,
		PlaceholderColor3 = dark(TEXT, 0.16),
		PlaceholderText = "Search mods",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -8, 1, 0),
		Text = "",
		TextColor3 = dark(TEXT, 0.16),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = holder,
	})
	holder.MouseEnter:Connect(function()
		tween(holderStroke, TweenInfo.new(0.16), { Color = light(MAIN, 0.0875) })
	end)
	holder.MouseLeave:Connect(function()
		tween(holderStroke, TweenInfo.new(0.16), { Color = light(MAIN, 0.02) })
	end)
	local children = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		Position = UDim2.fromOffset(14, 76),
		ScrollBarThickness = 2,
		ScrollBarImageTransparency = 0.75,
		Size = UDim2.fromOffset(684, 301),
		Parent = win,
	})
	local grid = make("UIGridLayout", {
		CellSize = UDim2.fromOffset(163, 114),
		CellPadding = UDim2.fromOffset(6, 6),
		FillDirectionMaxCells = 4,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = children,
	})
	-- 右侧弹层设置面板
	local panel = make("TextButton", {
		Name = "LegitSettings",
		AutoButtonColor = false,
		BackgroundColor3 = MAIN,
		Position = UDim2.new(1, -220, 0, 0),
		Size = UDim2.fromOffset(220, 380),
		Text = "",
		Visible = false,
		ZIndex = 80,
		Parent = win,
	})
	addCorner(panel)
	local panelTitle = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(36, 12),
		Size = UDim2.new(1, -36, 0, 20),
		Text = "",
		TextColor3 = TEXT,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 81,
		Parent = panel,
	})
	local panelBack = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.backmini,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.fromOffset(12, 14),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 81,
		Parent = panel,
	})
	local panelChildren = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 41),
		Size = UDim2.new(1, 0, 1, -41),
		ScrollBarThickness = 2,
		ScrollBarImageTransparency = 0.75,
		CanvasSize = UDim2.new(),
		ZIndex = 81,
		Parent = panel,
	})
	local panelLayout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = panelChildren,
	})
	panelBack.MouseButton1Click:Connect(function()
		panel.Visible = false
	end)
	panel.MouseEnter:Connect(function()
		panelBack.ImageColor3 = TEXT
	end)
	panel.MouseLeave:Connect(function()
		panelBack.ImageColor3 = light(MAIN, 0.37)
	end)
	local function openPanel(module)
		for _, child in ipairs(panelChildren:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		panelTitle.Text = module.Name
		local options = {}
		for _, sdef in ipairs(module.Settings or {}) do
			buildSetting(options, panelChildren, MAIN, sdef)
		end
		panel.Visible = true
		local sc = scale.Scale > 0 and scale.Scale or 1
		panelChildren.CanvasSize = UDim2.fromOffset(0, panelLayout.AbsoluteContentSize.Y / sc)
	end
	panelLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		local sc = scale.Scale > 0 and scale.Scale or 1
		panelChildren.CanvasSize = UDim2.fromOffset(0, panelLayout.AbsoluteContentSize.Y / sc)
	end)
	local cards = {}
	for index, def in ipairs(DEMO_LEGIT) do
		local module = {
			Name = def.Name,
			Enabled = false,
			Settings = def.Settings or {},
			Options = {},
		}
		local card = make("TextButton", {
			Name = def.Name,
			AutoButtonColor = false,
			BackgroundColor3 = light(MAIN, 0.02),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(163, 114),
			Text = "",
			LayoutOrder = index,
			Parent = children,
		})
		addCorner(card)
		addTooltip(card, def.Tooltip)
		local title = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Position = UDim2.fromOffset(16, 81),
			Size = UDim2.new(1, -16, 0, 20),
			Text = def.Name,
			TextColor3 = dark(TEXT, 0.31),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = card,
		})
		local swHolder = make("Frame", {
			BackgroundColor3 = light(MAIN, 0.14),
			Position = UDim2.new(1, -57, 0, 15),
			Size = UDim2.fromOffset(22, 12),
			Parent = card,
		})
		addCorner(swHolder, UDim.new(1, 0))
		local swKnob = make("Frame", {
			BackgroundColor3 = MAIN,
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.fromOffset(8, 8),
			Parent = swHolder,
		})
		addCorner(swKnob, UDim.new(1, 0))
		local dotsButton = make("TextButton", {
			BackgroundTransparency = 1,
			Name = "Dots",
			Position = UDim2.new(1, -27, 0, 9),
			Size = UDim2.fromOffset(14, 24),
			Text = "",
			Parent = card,
		})
		local dots = make("ImageLabel", {
			BackgroundTransparency = 1,
			Image = ASSETS.overlaydots,
			ImageColor3 = light(MAIN, 0.37),
			Name = "Dots",
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(2, 12),
			Parent = dotsButton,
		})
		local function paint()
			if module.Enabled then
				title.TextColor3 = accentColor()
				tween(swHolder, TweenInfo.new(0.16), { BackgroundColor3 = accentColor() })
				tween(swKnob, TweenInfo.new(0.16), { Position = UDim2.fromOffset(12, 2) })
			else
				title.TextColor3 = dark(TEXT, 0.31)
				tween(swHolder, TweenInfo.new(0.16), { BackgroundColor3 = light(MAIN, 0.14) })
				tween(swKnob, TweenInfo.new(0.16), { Position = UDim2.fromOffset(2, 2) })
			end
		end
		function module:Toggle()
			self.Enabled = not self.Enabled
			paint()
			if UI.Settings.toggleAlerts then
				notify(self.Name, self.Enabled and "Enabled" or "Disabled", 1.5)
			end
		end
		card.MouseButton1Click:Connect(function()
			module:Toggle()
		end)
		dotsButton.MouseButton1Click:Connect(function()
			openPanel(module)
		end)
		dotsButton.MouseEnter:Connect(function()
			dots.ImageColor3 = TEXT
		end)
		dotsButton.MouseLeave:Connect(function()
			dots.ImageColor3 = light(MAIN, 0.37)
		end)
		addAccentRefresh(function()
			if module.Enabled then
				title.TextColor3 = accentColor()
				swHolder.BackgroundColor3 = accentColor()
			end
		end)
		module.Object = card
		module.SwHolder = swHolder
		module.SwKnob = swKnob
		module.Title = title
		table.insert(UI.LegitModules, module)
		UI.Legit[module.Name] = module
		cards[index] = card
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local query = box.Text:lower()
		for index, def in ipairs(DEMO_LEGIT) do
			local card = cards[index]
			if card then
				card.Visible = query == "" or def.Name:lower():find(query, 1, true) ~= nil
			end
		end
	end)
	close.MouseButton1Click:Connect(function()
		win.Visible = false
		panel.Visible = false
		clickgui.Visible = true
		if updateTextGUI then
			updateTextGUI()
		end
	end)
	close.MouseEnter:Connect(function()
		close.ImageColor3 = light(MAIN, 0.37)
	end)
	close.MouseLeave:Connect(function()
		close.ImageColor3 = light(MAIN, 0.24)
	end)
	UI.legitWindow = win
	return win
end

-- ---------- Overlays 菜单 ----------
local function createOverlaysPanel()
	local bar = make("Frame", {
		Name = "Overlays",
		Size = UDim2.fromOffset(220, 36),
		BackgroundColor3 = MAIN,
		BorderSizePixel = 0,
		Parent = mainChildren,
	})
	make("Frame", {
		BackgroundColor3 = light(MAIN, 0.02),
		Size = UDim2.new(1, 0, 0, 1),
		BorderSizePixel = 0,
		Parent = bar,
	})
	local button = make("ImageButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Image = ASSETS.overlays,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.new(1, -34, 0, 7),
		Size = UDim2.fromOffset(24, 24),
		Parent = bar,
	})
	addCorner(button, UDim.new(1, 0))
	addTooltip(button, "Open overlays menu")
	local shadow = make("TextButton", {
		Name = "OverlaysShadow",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 1, -5),
		Text = "",
		Visible = false,
		ZIndex = 70,
		Parent = mainWindow,
	})
	addCorner(shadow)
	local window = make("Frame", {
		BackgroundColor3 = MAIN,
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(220, 42),
		ZIndex = 71,
		Parent = shadow,
	})
	addCorner(window)
	make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.overlayslarge,
		ImageColor3 = TEXT,
		Position = UDim2.fromOffset(10, 13),
		Size = UDim2.fromOffset(14, 12),
		ZIndex = 72,
		Parent = window,
	})
	make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -36, 0, 38),
		Text = "Overlays",
		TextColor3 = TEXT,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 72,
		Parent = window,
	})
	local close = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.closemini,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.new(1, -35, 0, 7),
		Size = UDim2.fromOffset(16, 16),
		ZIndex = 72,
		Parent = window,
	})
	make("Frame", {
		BackgroundColor3 = light(MAIN, 0.02),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 37),
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = 72,
		Parent = window,
	})
	local content = make("Frame", {
		BackgroundColor3 = MAIN,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 0),
		Parent = window,
	})
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})
	local options = {}
	buildSetting(options, content, MAIN, {
		Type = "Toggle",
		Name = "Text GUI",
		Default = UI.Settings.textGUI,
		Tooltip = "Show enabled modules on screen",
		Function = function(v)
			UI.Settings.textGUI = v
			if updateTextGUI then
				updateTextGUI()
			end
		end,
	})
	buildSetting(options, content, MAIN, {
		Type = "Toggle",
		Name = "Watermark",
		Default = UI.Settings.watermark,
		Tooltip = "Renders a vape watermark",
		Function = function(v)
			UI.Settings.watermark = v
			if updateTextGUI then
				updateTextGUI()
			end
		end,
	})
	buildSetting(options, content, MAIN, { Type = "Toggle", Name = "Target Info", Default = false })
	buildSetting(options, content, MAIN, { Type = "Toggle", Name = "Radar", Default = false })
	buildSetting(options, content, MAIN, { Type = "Toggle", Name = "Session Info", Default = false })
	buildSetting(options, content, MAIN, { Type = "Toggle", Name = "Spotify", Default = false })

	local function layoutWindow()
		local sc = scale.Scale > 0 and scale.Scale or 1
		local h = math.min(37 + layout.AbsoluteContentSize.Y / sc, 605)
		window.Size = UDim2.fromOffset(220, h)
		content.Size = UDim2.new(1, 0, 0, h - 38)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(layoutWindow)
	layoutWindow()
	local function open()
		shadow.Visible = true
		tween(shadow, TweenInfo.new(0.16), { BackgroundTransparency = 0.5 })
		tween(window, TweenInfo.new(0.16), { Position = UDim2.new(0, 0, 1, -window.Size.Y.Offset) })
	end
	local function closePanel()
		tween(shadow, TweenInfo.new(0.16), { BackgroundTransparency = 1 })
		tween(window, TweenInfo.new(0.16), { Position = UDim2.fromScale(0, 1) })
		task.delay(0.2, function()
			if shadow.BackgroundTransparency >= 1 then
				shadow.Visible = false
			end
		end)
	end
	button.MouseEnter:Connect(function()
		button.ImageColor3 = TEXT
		tween(button, TweenInfo.new(0.16), { BackgroundTransparency = 0.9 })
	end)
	button.MouseLeave:Connect(function()
		button.ImageColor3 = light(MAIN, 0.37)
		tween(button, TweenInfo.new(0.16), { BackgroundTransparency = 1 })
	end)
	button.MouseButton1Click:Connect(open)
	close.MouseButton1Click:Connect(closePanel)
	shadow.MouseButton1Click:Connect(closePanel)
	UI.overlays = { Bar = bar, Button = button, Shadow = shadow, Window = window, Options = options }
	return UI.overlays
end

-- ---------- 右上角 Text GUI + 悬浮按钮 ----------
local textGUIState
updateTextGUI = function()
	if not textGUIState then
		return
	end
	local show = UI.Settings.textGUI and not UI.Open
	textGUIState.Container.Visible = show
	for i = #textGUIState.Labels, 1, -1 do
		textGUIState.Labels[i]:Destroy()
	end
	table.clear(textGUIState.Labels)
	local enabled = {}
	for _, module in ipairs(UI.ModuleList) do
		if module.Enabled then
			table.insert(enabled, module)
		end
	end
	table.sort(enabled, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)
	for i, module in ipairs(enabled) do
		local label = make("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT,
			Size = UDim2.new(1, 0, 0, 26),
			Text = module.Name,
			TextColor3 = accentColor(),
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextYAlignment = Enum.TextYAlignment.Center,
			LayoutOrder = i,
			Parent = textGUIState.Holder,
		})
		table.insert(textGUIState.Labels, label)
	end
	textGUIState.Holder.Size = UDim2.fromOffset(260, #enabled * 26)
	textGUIState.Logo.Visible = UI.Settings.watermark and show
	-- 模块列表排在开关按钮下面；开关按钮固定在右上角，不会被越开越多的模块顶出屏幕
	local buttonBottom = 8 + 32 + 8
	textGUIState.Container.Position = UDim2.new(1, -8, 0, buttonBottom)
	textGUIState.Holder.Position = UDim2.new(1, 0, 0, (UI.Settings.watermark and 30 or 0) + 6)
	if toggleButton then
		toggleButton.Position = UDim2.new(1, -8, 0, 8)
		toggleButton.Visible = true
	end
end

local function createTextGUI()
	local container = make("Frame", {
		Name = "TextGUI",
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -8, 0, 48),
		Size = UDim2.fromOffset(260, 0),
		ZIndex = 400,
		Parent = scaledgui,
	})
	local logo = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.vapelogo,
		ImageColor3 = accentColor(),
		Name = "Logo",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(81, 24),
		Visible = false,
		ZIndex = 401,
		Parent = container,
	})
	make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.v4,
		Name = "Logo2",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -1, 0, 0),
		Size = UDim2.fromOffset(35, 24),
		ZIndex = 401,
		Parent = logo,
	})
	local holder = make("Frame", {
		Name = "Holder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 30),
		Size = UDim2.fromOffset(260, 0),
		Parent = container,
	})
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = holder,
	})
	textGUIState = {
		Container = container,
		Logo = logo,
		Holder = holder,
		Layout = layout,
		Labels = {},
	}
	addAccentRefresh(function()
		logo.ImageColor3 = accentColor()
	end)
	updateTextGUI()
	return container
end

local function createToggleButton()
	toggleButton = make("TextButton", {
		Name = "VapeButton",
		AnchorPoint = Vector2.new(1, 0),
		AutoButtonColor = false,
		BackgroundColor3 = dark(MAIN, 0.02),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(96, 32),
		Text = "",
		ZIndex = 410,
		Parent = scaledgui,
	})
	addCorner(toggleButton, UDim.new(0, 6))
	addStroke(toggleButton, Color3.fromRGB(85, 85, 85), 0.5)
	local logo = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.vapelogo,
		ImageColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(81, 24),
		Parent = toggleButton,
	})
	addTooltip(toggleButton, "Open / Close GUI")
	toggleButton.MouseButton1Click:Connect(function()
		setOpen(not UI.Open)
	end)
	UI.toggleButton = toggleButton
	toggleButton.Visible = true
	return toggleButton
end

-- ---------- 设置面板 ----------
local panes = {}
local settingsMainPane
local function createPane(title, hasBack)
	local pane = make("TextButton", {
		Name = "SettingsPane",
		AutoButtonColor = false,
		BackgroundColor3 = hasBack and MAIN or dark(MAIN, 0.02),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 37),
		Size = UDim2.fromOffset(220, 41),
		Text = "",
		Visible = false,
		ZIndex = 60,
		Parent = mainWindow,
	})
	addCorner(pane)
	local titleLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Name = "Title",
		Position = UDim2.fromOffset(36, 11),
		Size = UDim2.new(1, -36, 0, 20),
		Text = title,
		TextColor3 = TEXT,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 61,
		Parent = pane,
	})
	local back
	if hasBack then
		back = make("ImageButton", {
			BackgroundTransparency = 1,
			Image = ASSETS.backmini,
			ImageColor3 = light(MAIN, 0.37),
			Position = UDim2.fromOffset(12, 14),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 61,
			Parent = pane,
		})
	end
	local close = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.closemini,
		ImageColor3 = light(MAIN, 0.37),
		Position = UDim2.new(1, -26, 0, 10),
		Size = UDim2.fromOffset(16, 16),
		ZIndex = 61,
		Parent = pane,
	})
	local children = make("ScrollingFrame", {
		BackgroundColor3 = hasBack and MAIN or light(MAIN, 0.02),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Name = "Children",
		Position = UDim2.fromOffset(0, 41),
		Size = UDim2.new(1, 0, 1, -41),
		CanvasSize = UDim2.new(),
		ScrollingEnabled = true,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.35,
		Parent = pane,
		ZIndex = 61,
	})
	local layout = make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = children,
	})
	local component = {
		Name = title,
		Object = pane,
		Children = children,
		Layout = layout,
		Title = titleLabel,
		HasBack = hasBack,
		Back = back,
		Close = close,
		Options = {},
	}
	if back then
		back.MouseButton1Click:Connect(function()
			if settingsMainPane then
				openPane(settingsMainPane)
			end
		end)
		back.MouseEnter:Connect(function()
			back.ImageColor3 = TEXT
		end)
		back.MouseLeave:Connect(function()
			back.ImageColor3 = light(MAIN, 0.37)
		end)
	end
	close.MouseButton1Click:Connect(function()
		closePane()
	end)
	close.MouseEnter:Connect(function()
		close.ImageColor3 = TEXT
	end)
	close.MouseLeave:Connect(function()
		close.ImageColor3 = light(MAIN, 0.37)
	end)
	local function layoutPane()
		local sc = scale.Scale > 0 and scale.Scale or 1
		local contentH = layout.AbsoluteContentSize.Y / sc
		children.CanvasSize = UDim2.fromOffset(0, contentH)
		local screenW, screenH = getScreenSize()
		local pos = mainWindow.Position
		local mainY = pos.Y.Scale * screenH + pos.Y.Offset
		local maxPane = math.max(41 + 60, screenH - mainY - 37 - 8)
		local wanted = math.max(41 + contentH, mainBaseHeight + 5)
		pane.Size = UDim2.fromOffset(220, math.min(wanted, maxPane))
		if UI.currentPane == component and pane.Visible then
			recalcMainHeight()
		end
	end
	component.LayoutPane = layoutPane
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(layoutPane)
	table.insert(panes, component)
	return component
end

openPane = function(pane)
	for _, p in ipairs(panes) do
		p.Object.Visible = false
	end
	mainChildren.Visible = false
	pane.Object.Visible = true
	UI.currentPane = pane
	pane.LayoutPane()
	bringToFront(mainWindow)
	recalcMainHeight()
	task.defer(recalcMainHeight)
end

closePane = function()
	if UI.currentPane then
		UI.currentPane.Object.Visible = false
		UI.currentPane = nil
	end
	mainChildren.Visible = true
	recalcMainHeight()
	task.defer(recalcMainHeight)
end

local THEME_COLORS = {
	Color3.fromRGB(250, 50, 56),
	Color3.fromRGB(242, 99, 33),
	Color3.fromRGB(252, 179, 22),
	Color3.fromRGB(5, 133, 104),
	Color3.fromRGB(47, 122, 229),
	Color3.fromRGB(126, 84, 217),
	Color3.fromRGB(232, 96, 152),
}
local THEME_POS = { 4, 33, 62, 90, 119, 148, 177 }

local function buildThemeRow(parentFrame, parentBg)
	local row = make("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = parentBg,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 50),
		Text = "",
		Parent = parentFrame,
	})
	make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Position = UDim2.fromOffset(10, 2),
		Size = UDim2.fromOffset(60, 30),
		Text = "GUI Theme",
		TextColor3 = dark(TEXT, 0.16),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = row,
	})
	local preview = make("ImageButton", {
		BackgroundTransparency = 1,
		Image = ASSETS.colorpreview,
		ImageColor3 = accentColor(),
		Position = UDim2.new(1, -22, 0, 10),
		Size = UDim2.fromOffset(12, 12),
		Parent = row,
	})
	local holder = make("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 37),
		Size = UDim2.fromOffset(200, 2),
		Parent = row,
	})
	local xpos = 0
	for index, colorValue in ipairs(THEME_COLORS) do
		local width = (index % 2 == 1) and 28 or 27
		make("Frame", {
			BackgroundColor3 = colorValue,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(xpos, 0),
			Size = UDim2.fromOffset(width, 2),
			Parent = holder,
		})
		xpos = xpos + width + 1
	end
	local knob = make("ImageLabel", {
		BackgroundTransparency = 1,
		Image = ASSETS.theme,
		ImageColor3 = THEME_COLORS[4],
		Name = "Knob",
		Position = UDim2.fromOffset(THEME_POS[4] - 3, -5),
		Size = UDim2.fromOffset(26, 12),
		Parent = holder,
	})
	local current = 4
	local function setIndex(index)
		index = math.clamp(index, 1, #THEME_COLORS)
		current = index
		local color = THEME_COLORS[index]
		knob.Position = UDim2.fromOffset(THEME_POS[index] - 3, -5)
		knob.ImageColor3 = color
		preview.ImageColor3 = color
		local h, s, v = color:ToHSV()
		UI.Settings.accent = { h = h, s = s, v = v }
		refreshAccent()
	end
	row.InputBegan:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch)
			and (input.Position.Y - row.AbsolutePosition.Y) > 20 * scale.Scale then
			local px = input.Position.X
			local best, bestD = 1, math.huge
			for i, pos in ipairs(THEME_POS) do
				local d = math.abs(px - (holder.AbsolutePosition.X + pos * scale.Scale))
				if d < bestD then
					bestD = d
					best = i
				end
			end
			setIndex(best)
		end
	end)
	addAccentRefresh(function(c)
		preview.ImageColor3 = c
		if current then
			knob.ImageColor3 = c
		end
	end)
	return row
end

local function buildSettingsPanes()
	settingsMainPane = createPane("Settings", false)
	UI.settingsMainPane = settingsMainPane
	local generalPane = createPane("General", true)
	local modulesPane = createPane("Modules", true)
	local guiPane = createPane("GUI", true)
	local notifPane = createPane("Notifications", true)

	makeMenuButton(settingsMainPane.Children, {
		Name = "General",
		Function = function()
			openPane(generalPane)
		end,
	})
	makeMenuButton(settingsMainPane.Children, {
		Name = "Modules",
		Function = function()
			openPane(modulesPane)
		end,
	})
	makeMenuButton(settingsMainPane.Children, {
		Name = "GUI",
		Function = function()
			openPane(guiPane)
		end,
	})
	makeMenuButton(settingsMainPane.Children, {
		Name = "Notifications",
		Function = function()
			openPane(notifPane)
		end,
	})
	make("Frame", {
		Size = UDim2.fromOffset(220, 20),
		BackgroundTransparency = 1,
		Parent = settingsMainPane.Children,
	})
	make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT,
		Name = "Version",
		Position = UDim2.new(0, 0, 1, -16),
		Size = UDim2.new(1, 0, 0, 16),
		Text = "Vape 4.0",
		TextColor3 = dark(TEXT, 0.43),
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = settingsMainPane.Object,
	})

	-- General
	buildSetting(generalPane.Options, generalPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Enable Multi-Keybinding",
		Default = UI.Settings.multiKeybind,
		Tooltip = "Allows multiple keys to be bound to a module (eg. G + H)",
		Function = function(v)
			UI.Settings.multiKeybind = v
		end,
	})
	buildSetting(generalPane.Options, generalPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Allow setting keybinds",
		Default = UI.Settings.allowSettingBinds,
		Tooltip = "Hover a toggle setting to bind it to a key",
		Function = function(v)
			UI.Settings.allowSettingBinds = v
		end,
	})
	buildSetting(generalPane.Options, generalPane.Children, MAIN, {
		Type = "Button",
		Name = "Reset current profile",
		Tooltip = "This will set your profile to the default settings of Vape",
		Function = function()
			if UI.ResetProfile then
				UI:ResetProfile()
			end
		end,
	})
	buildSetting(generalPane.Options, generalPane.Children, MAIN, {
		Type = "Button",
		Name = "Self destruct",
		Tooltip = "Removes vape from the current game",
		Function = function()
			UI:Destroy()
		end,
	})
	buildSetting(generalPane.Options, generalPane.Children, MAIN, {
		Type = "Button",
		Name = "Reinject",
		Tooltip = "Reloads vape for debugging purposes",
		Function = function()
			notify("Vape", "Reinject: run the script again", 3)
		end,
	})

	-- Modules
	buildSetting(modulesPane.Options, modulesPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Teams by server",
		Default = UI.Settings.teamsByServer,
		Tooltip = "Ignore players on your team designated by the server",
		Function = function(v)
			UI.Settings.teamsByServer = v
		end,
	})
	buildSetting(modulesPane.Options, modulesPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Use team color",
		Default = UI.Settings.teamColor,
		Tooltip = "Uses the TeamColor property on players for render modules",
		Function = function(v)
			UI.Settings.teamColor = v
		end,
	})

	-- GUI
	local scaleSlider
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Blur background",
		Default = UI.Settings.blur,
		Tooltip = "Blur the background of the GUI",
		Function = function(v)
			UI.Settings.blur = v
			setBlur()
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Toggle",
		Name = "GUI bind indicator",
		Default = UI.Settings.guiIndicator,
		Tooltip = "Displays a message indicating your GUI upon injecting",
		Function = function(v)
			UI.Settings.guiIndicator = v
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Show tooltips",
		Default = UI.Settings.tooltips,
		Tooltip = "Toggles visibility of these",
		Function = function(v)
			UI.Settings.tooltips = v
			if not v then
				hideTooltip()
			end
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Show legit mode",
		Default = UI.Settings.showLegit,
		Tooltip = "Shows the button to switch to the legit mod menu",
		Function = function(v)
			UI.Settings.showLegit = v
			updateLegitUIVisible(v)
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Auto rescale",
		Default = UI.Settings.autoScale,
		Tooltip = "Automatically rescales the gui using the screens resolution",
		Function = function(v)
			UI.Settings.autoScale = v
			scaleSlider.Object.Visible = not v
			updateScale()
		end,
	})
	scaleSlider = buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Slider",
		Name = "Scale",
		Min = 0.1,
		Max = 2,
		Decimal = 10,
		Default = 1,
		Visible = false,
		Darker = true,
		Tooltip = "Auto rescale off 时生效",
		Function = function(val, final)
			if final and not UI.Settings.autoScale then
				UI.Settings.scale = val
				updateScale()
			end
		end,
	})
	if scaleSlider and scaleSlider.Object then
		scaleSlider.Object.Visible = false
	end
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Slider",
		Name = "Rainbow speed",
		Min = 0.1,
		Max = 10,
		Decimal = 10,
		Default = 1,
		Tooltip = "Adjusts the speed of rainbow values",
		Function = function(v)
			UI.Settings.rainbowSpeed = v
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Slider",
		Name = "Rainbow update rate",
		Min = 1,
		Max = 144,
		Default = 60,
		Suffix = "hz",
		Function = function(v)
			UI.Settings.rainbowRate = v
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Dropdown",
		Name = "Search bar style",
		List = { "Floating", "None" },
		Default = "Floating",
		Tooltip = "Switch between search bar styles",
		Function = function(v)
			UI.Settings.searchStyle = v
			if searchBar then
				searchBar.Object.Visible = v == "Floating"
			end
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Dropdown",
		Name = "Rainbow Mode",
		List = { "Normal", "Gradient", "Retro" },
		Default = "Normal",
		Tooltip = "Normal - Smooth color fade\nGradient - Gradient color fade\nRetro - Static color",
		Function = function(v)
			UI.Settings.rainbowMode = v
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Button",
		Name = "Reset GUI positions",
		Tooltip = "This will reset your GUI back to the default",
		Function = function()
			if UI.ResetPositions then
				UI:ResetPositions()
			end
		end,
	})
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Button",
		Name = "Sort GUI",
		Tooltip = "Sorts GUI by category order",
		Function = function()
			if UI.SortGUI then
				UI:SortGUI()
			end
		end,
	})
	buildThemeRow(guiPane.Children, MAIN)
	buildSetting(guiPane.Options, guiPane.Children, MAIN, {
		Type = "Bind",
		Name = "Rebind GUI",
		Default = UI.Settings.guiBind,
		Tooltip = "Change the bind of the GUI",
		Function = function(key)
			UI.Settings.guiBind = key
		end,
	})

	-- Notifications
	buildSetting(notifPane.Options, notifPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Notifications",
		Default = UI.Settings.notifications,
		Tooltip = "Shows notifications",
		Function = function(v)
			UI.Settings.notifications = v
		end,
	})
	buildSetting(notifPane.Options, notifPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Toggle alert",
		Default = UI.Settings.toggleAlerts,
		Tooltip = "Notifies you if a module is enabled/disabled.",
		Function = function(v)
			UI.Settings.toggleAlerts = v
		end,
	})
	buildSetting(notifPane.Options, notifPane.Children, MAIN, {
		Type = "Toggle",
		Name = "Setting toggle alert",
		Default = UI.Settings.settingAlerts,
		Tooltip = "Notifies you when a bound setting is toggled.",
		Function = function(v)
			UI.Settings.settingAlerts = v
		end,
	})

	UI.panes = {
		Settings = settingsMainPane,
		General = generalPane,
		Modules = modulesPane,
		GUI = guiPane,
		Notifications = notifPane,
	}
end
openMainSettings = function()
	openPane(settingsMainPane)
end

-- ---------- 控制接口 ----------
local function windowPositionTable()
	return {
		{ obj = mainWindow, x = 6, y = 60 },
		{ obj = UI.CategoryWindows.Combat and UI.CategoryWindows.Combat.Window, x = 236, y = 60 },
		{ obj = UI.CategoryWindows.Blatant and UI.CategoryWindows.Blatant.Window, x = 466, y = 60 },
		{ obj = UI.CategoryWindows.Render and UI.CategoryWindows.Render.Window, x = 696, y = 60 },
		{ obj = UI.CategoryWindows.Utility and UI.CategoryWindows.Utility.Window, x = 926, y = 60 },
		{ obj = UI.CategoryWindows.World and UI.CategoryWindows.World.Window, x = 1156, y = 60 },
		{ obj = UI.CategoryWindows.Inventory and UI.CategoryWindows.Inventory.Window, x = 1386, y = 60 },
		{ obj = UI.CategoryLists.Friends and UI.CategoryLists.Friends.Window, x = 1616, y = 60 },
		{ obj = UI.CategoryLists.Profiles and UI.CategoryLists.Profiles.Window, x = 6, y = 420 },
		{ obj = UI.CategoryLists.Targets and UI.CategoryLists.Targets.Window, x = 236, y = 420 },
	}
end

function UI:ResetPositions()
	for _, item in ipairs(windowPositionTable()) do
		if item.obj then
			item.obj.Position = UDim2.fromOffset(item.x, item.y)
			if item.obj.Visible and UI.clampWindow then
				UI.clampWindow(item.obj)
			end
		end
	end
end
function UI:SortGUI()
	self:ResetPositions()
end
function UI:ResetProfile()
	for _, module in ipairs(self.ModuleList) do
		if module.Enabled then
			module:SetEnabled(false, true)
		end
	end
	notify("Vape", "Profile reset to defaults", 3)
end
UI.openPane = openPane
UI.closePane = closePane
function UI:OpenSettings()
	openMainSettings()
end
function UI:SetTheme(color)
	local h, s, v = color:ToHSV()
	UI.Settings.accent = { h = h, s = s, v = v }
	refreshAccent()
end
function UI:Toggle()
	setOpen(not UI.Open)
end
function UI:AddModule(categoryName, def)
	local cat = UI.CategoryWindows[categoryName]
	if not cat then
		return nil
	end
	local module = buildModule(cat, def, #cat.Modules + 1)
	return module
end
function UI:AddCategory(def)
	local count = 0
	for _ in pairs(UI.CategoryWindows) do
		count = count + 1
	end
	return createCategory(def, count)
end
function UI:Destroy()
	if UI._destroyed then
		return
	end
	UI._destroyed = true
	pcall(function()
		gui:Destroy()
	end)
	pcall(function()
		blurFX:Destroy()
	end)
	if getgenv().VapeV4UI == UI then
		getgenv().VapeV4UI = nil
	end
end

-- ---------- 构建 ----------
do
	local previous = getgenv().VapeV4UI
	if type(previous) == "table" and previous.Destroy then
		pcall(function()
			previous:Destroy()
		end)
	end
end

createMainWindow()

local catMeta = {
	{ Name = "Combat", Icon = ASSETS.combat, Size = UDim2.fromOffset(13, 14) },
	{ Name = "Blatant", Icon = ASSETS.blatant, Size = UDim2.fromOffset(14, 14) },
	{ Name = "Render", Icon = ASSETS.render, Size = UDim2.fromOffset(15, 14) },
	{ Name = "Utility", Icon = ASSETS.utility, Size = UDim2.fromOffset(15, 14) },
	{ Name = "World", Icon = ASSETS.world, Size = UDim2.fromOffset(14, 14) },
	{ Name = "Inventory", Icon = ASSETS.inventory, Size = UDim2.fromOffset(15, 14) },
}
local demoByName = {}
for _, def in ipairs(DEMO_CATEGORIES) do
	demoByName[def.Name] = def
end
for index, meta in ipairs(catMeta) do
	local def = demoByName[meta.Name] or { Name = meta.Name, Modules = {} }
	def.Name = meta.Name
	def.Icon = meta.Icon
	def.Size = meta.Size
	createCategory(def, index - 1)
end
addDivider(mainChildren, "misc")
createCategoryList({
	Name = "Friends",
	Icon = ASSETS.friends,
	Size = UDim2.fromOffset(17, 16),
	Placeholder = "Roblox username",
	Color = Color3.fromRGB(5, 134, 105),
}, 0)
createCategoryList({
	Name = "Profiles",
	Icon = ASSETS.profiles,
	Size = UDim2.fromOffset(17, 10),
	Position = UDim2.fromOffset(12, 16),
	Placeholder = "Type name",
	Profiles = true,
}, 1)
createCategoryList({
	Name = "Targets",
	Icon = ASSETS.friends,
	Size = UDim2.fromOffset(17, 16),
	Placeholder = "Roblox username",
}, 2)
if UI.CategoryLists.Profiles then
	UI.currentProfile = "default"
	UI.CategoryLists.Profiles.Selected = "default"
	if UI.CategoryLists.Profiles.Refresh then
		UI.CategoryLists.Profiles.Refresh()
	end
end
createLegitWindow()
legitWindow = UI.legitWindow
createSearchBar()
createOverlaysPanel()
createTextGUI()
createToggleButton()
buildSettingsPanes()
updateTextGUI()

mainLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	if mainChildren.Visible then
		recalcMainHeight()
	end
end)
UI:ResetPositions()
recalcMainHeight()
task.defer(recalcMainHeight)

-- Text GUI：无模块时隐藏水印；通过刷新保持按钮位置
addAccentRefresh(function()
	if updateTextGUI then
		updateTextGUI()
	end
end)
if UI.Settings.searchStyle == "None" and UI.search then
	UI.search.Object.Visible = false
end
if UI.Settings.showLegit then
	updateLegitUIVisible(true)
end

-- 热键 / 模块按键
UIS.InputBegan:Connect(function(input, processed)
	if UI._destroyed or getgenv().VapeV4UI ~= UI then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if UIS:GetFocusedTextBox() then
		return
	end
	local key = input.KeyCode.Name
	if bindingTarget then
		local target = bindingTarget
		bindingTarget = nil
		if target and target.onKey then
			pcall(target.onKey, key)
		end
		return
	end
	if key == UI.Settings.guiBind then
		setOpen(not UI.Open)
		return
	end
	for _, module in ipairs(UI.ModuleList) do
		if module.BindKey and module.BindKey == key then
			module:Toggle()
		end
	end
end)

setOpen(false)
if UI.Settings.guiIndicator then
	task.delay(0.4, function()
		notify("Vape", "Press " .. UI.Settings.guiBind:upper() .. " to open GUI", 5)
	end)
end

getgenv().VapeV4UI = UI
shared.VapeV4UI = UI


-- ═══════════════════════════════════════════════════════════════════
-- AI 界面翻译 · VapeV4 UI 模块（v1.0）
-- 打开 VapeV4 UI（默认右 Shift）→ AI → AI 界面翻译
-- 展开模块填 API Key 后开启；Key 只保存在本次运行的内存里。
-- ═══════════════════════════════════════════════════════════════════
do
	local env = (getgenv and getgenv()) or _G
	local localPlayer = LP

local function trim(s)
	s = tostring(s or "")
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function clampNumber(value, default, minValue, maxValue)
	local n = tonumber(value)
	if not n then
		return default
	end
	if n < minValue then
		n = minValue
	end
	if n > maxValue then
		n = maxValue
	end
	return n
end

local function redact(message, secret)
	message = tostring(message or "")
	if type(secret) == "string" and #secret >= 4 then
		local pattern = secret:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1")
		message = message:gsub(pattern, "***")
	end
	return message
end

-- ───────────────────────── HTTP ─────────────────────────

local function getProviders()
	local list = {}
	local seen = {}

	local function add(name, fn)
		if type(fn) == "function" and not seen[fn] then
			seen[fn] = true
			list[#list + 1] = { name = name, fn = fn }
		end
	end

	add("request", rawget(env, "request") or rawget(_G, "request"))
	add("http_request", rawget(env, "http_request") or rawget(_G, "http_request"))

	local syn = rawget(env, "syn") or rawget(_G, "syn")
	if type(syn) == "table" then
		add("syn.request", rawget(syn, "request"))
	end

	local httpLib = rawget(env, "http") or rawget(_G, "http")
	if type(httpLib) == "table" then
		add("http.request", rawget(httpLib, "request"))
	end

	local ok, hs = pcall(function()
		return game:GetService("HttpService")
	end)
	if ok and hs then
		add("HttpService:RequestAsync", function(options)
			return hs:RequestAsync(options)
		end)
	end

	return list
end

local function httpPost(providers, url, headers, body)
	if #providers == 0 then
		return { ok = false, status = 0, body = "", error = "执行器没有可用的 HTTP POST 函数（需要 request 或 http_request）" }
	end

	local lastError = nil
	for _, provider in ipairs(providers) do
		local ok, res = pcall(provider.fn, {
			Url = url,
			Method = "POST",
			Headers = headers,
			Body = body,
		})

		if ok and res ~= nil then
			if type(res) == "table" then
				local status = tonumber(res.StatusCode or res.Status or res.status) or 0
				local responseBody = res.Body
				if responseBody == nil then
					responseBody = res.body
				end
				if responseBody == nil then
					responseBody = res.Content
				end
				if responseBody == nil then
					responseBody = ""
				end
				responseBody = tostring(responseBody)

				if res.Success == false and status == 0 then
					lastError = responseBody ~= "" and responseBody:sub(1, 200) or (provider.name .. " 请求失败")
					continue
				end

				return {
					ok = true,
					status = status,
					body = responseBody,
					provider = provider.name,
				}
			elseif type(res) == "string" then
				return {
					ok = true,
					status = 200,
					body = res,
					provider = provider.name,
				}
			end
		else
			lastError = tostring(res)
		end
	end

	return {
		ok = false,
		status = 0,
		body = "",
		error = lastError or "HTTP 请求失败",
	}
end

-- ───────────────────────── 文本处理 ─────────────────────────

local function splitSpace(s)
	local lead, core, tail = s:match("^(%s*)(.-)(%s*)$")
	return lead or "", core or s, tail or ""
end

local function hasLatin(s)
	return s:find("[A-Za-z]") ~= nil
end

local function hasCJK(s)
	-- UTF-8 三字节区间的首字节 E4..E9 覆盖主要汉字
	return s:find("[\228-\233]") ~= nil
end

local function hasKana(s)
	-- 平假名 U+3040..309F、片假名 U+30A0..30FF
	return s:find("\227[\129\130]") ~= nil
end

local function hasLetter(s)
	return s:find("[A-Za-z]") ~= nil or s:find("[\128-\255]") ~= nil
end

local function looksLikeKeyOrIcon(core)
	if core:find("^https?://%S+$") then
		return true
	end
	if core:find("^[%w_%.+-]+@[%w_%.+-]+$") then
		return true
	end
	if not core:find("%s") then
		-- ui.play / v1.2.3 / abc_def / triangle-exclamation
		if core:find("^[%w_]+%.[%w_%.]+$") then
			return true
		end
		if core:find("^[%w_]+_[%w_]+$") then
			return true
		end
	end
	return false
end

local function looksLikeLeaderboardName(core)
	-- #1 Player_Name
	if core:match("^#%d+%s+[%w_]+$") then
		return true
	end
	return false
end

local function isProbablyTargetLanguage(core, target)
	local lower = target:lower()
	local latin = hasLatin(core)
	local kana = hasKana(core)
	local cjk = hasCJK(core)

	if lower:find("chinese", 1, true) or target:find("中文", 1, true) or target:find("汉语", 1, true) or target:find("漢語", 1, true) or lower:find("zh", 1, true) then
		if cjk and not kana and not latin then
			return true
		end
	elseif lower:find("japanese", 1, true) or target:find("日本語", 1, true) or target:find("日语", 1, true) or target:find("日文", 1, true) then
		if kana and not latin then
			return true
		end
	elseif lower:find("korean", 1, true) or target:find("한국어", 1, true) or target:find("韩语", 1, true) or target:find("韓語", 1, true) then
		if core:find("[\234-\237]") then
			return true
		end
	end

	return false
end

local function shouldTranslate(core, target)
	if #core == 0 or #core > 2000 then
		return false
	end
	if not hasLetter(core) then
		return false
	end
	if looksLikeKeyOrIcon(core) or looksLikeLeaderboardName(core) then
		return false
	end
	if isProbablyTargetLanguage(core, target) then
		return false
	end
	return true
end

-- 把数字替换成占位符 {n1} {n2}…，避免计时器/计数器每个数字都发一次请求
local function normalizeNumbers(text)
	local nums = {}
	local count = 0
	local out = text:gsub("%d[%d%.,]*", function(match)
		count = count + 1
		nums[count] = match
		return "{n" .. count .. "}"
	end)
	return out, nums
end

local function fillTranslation(template, nums)
	return (template:gsub("{n(%d+)}", function(index)
		local i = tonumber(index) or 0
		return nums[i] or ""
	end))
end

local function placeholdersOk(key, translation)
	for index in key:gmatch("{n(%d+)}") do
		if not translation:find("{n" .. index .. "}", 1, true) then
			return false
		end
	end
	return true
end

local function tagsOk(key, translation)
	for tag in key:gmatch("<[^>]+>") do
		if not translation:find(tag, 1, true) then
			return false
		end
	end
	return true
end

-- ───────────────────────── AI 请求 ─────────────────────────

local function translateBatch(providers, cfg, keys)
	local arrayJson = HttpService:JSONEncode(keys)
	local systemPrompt = table.concat({
		"You are a localization engine for a Roblox game interface.",
		"Translate every input string into " .. cfg.target .. ".",
		"Rules:",
		"1. Return a single JSON object. Each key must be the exact input string, and each value its translation.",
		"2. Keep placeholders {n1}, {n2}, ... exactly as written, even if grammar moves them. Never add or remove placeholders.",
		"3. Keep Roblox rich text tags (like <b>, <font face=\"...\">, </font>), line breaks, URLs, numbers, player names, usernames and code identifiers unchanged.",
		"4. If a string is already in " .. cfg.target .. ", or is a player name, username, symbol, or icon ligature name, return it unchanged.",
		"5. Keep UI translations short and natural. Never add explanations or notes.",
		"6. Include every input string as a key, even when unchanged.",
	}, "\n")

	local body = HttpService:JSONEncode({
		model = cfg.model,
		messages = {
			{ role = "system", content = systemPrompt },
			{ role = "user", content = "Strings as a JSON array:\n" .. arrayJson },
		},
		temperature = 0.2,
		stream = false,
	})

	local headers = {
		["Content-Type"] = "application/json",
		["Accept"] = "application/json",
		["Authorization"] = "Bearer " .. cfg.apiKey,
	}

	local response = httpPost(providers, cfg.endpoint, headers, body)
	if not response.ok then
		return nil, response.error or "HTTP 请求失败"
	end

	if response.status ~= 0 and (response.status < 200 or response.status >= 300) then
		local message = response.body
		local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, response.body)
		if okDecode and type(decoded) == "table" and type(decoded.error) == "table" and decoded.error.message then
			message = tostring(decoded.error.message)
		end
		local hint = ""
		if response.status == 401 then
			hint = "（API Key 无效或已过期）"
		elseif response.status == 402 then
			hint = "（账户余额不足）"
		elseif response.status == 404 then
			hint = "（接口地址错误，通常应以 /chat/completions 结尾）"
		elseif response.status == 429 then
			hint = "（请求太频繁或额度不足）"
		end
		return nil, ("HTTP %d%s：%s"):format(response.status, hint, tostring(message):sub(1, 260))
	end

	local okDecode, data = pcall(HttpService.JSONDecode, HttpService, response.body)
	if not okDecode or type(data) ~= "table" then
		return nil, "AI 返回的不是 JSON：" .. tostring(response.body):sub(1, 160)
	end

	local content = data.choices
		and data.choices[1]
		and data.choices[1].message
		and data.choices[1].message.content
	if type(content) ~= "string" then
		return nil, "AI 返回缺少 choices[1].message.content"
	end

	-- 去掉可能的 ```json 围栏，只取最外层对象
	content = content:gsub("^%s*```%w*%s*", ""):gsub("%s*```%s*$", "")
	local startPos = content:find("{", 1, true)
	local endPos = select(2, content:match(".*()"))
	if startPos and endPos and endPos >= startPos then
		content = content:sub(startPos, endPos)
	end

	local okMap, map = pcall(HttpService.JSONDecode, HttpService, content)
	if not okMap or type(map) ~= "table" then
		return nil, "AI 返回的 JSON 无法解析"
	end
	if map[keys[1]] == nil and type(map.translations) == "table" then
		map = map.translations
	end

	local result = {}
	local asArray = #map == #keys
	for i, key in ipairs(keys) do
		local value = map[key]
		if value == nil and asArray then
			value = map[i]
		end
		if type(value) == "string" and value ~= "" then
			if not placeholdersOk(key, value) or not tagsOk(key, value) then
				value = key
			end
			result[key] = value
		else
			result[key] = key
		end
	end

	return result
end

-- ───────────────────────── 持久化翻译缓存 ─────────────────────────
-- 按服务器（PlaceId + JobId）分开保存：
--   ai_ui_translator_cache/<PlaceId>/<JobId>.json
-- 文件里按目标语言分组，只保存真正改变了原文的译文；不保存 API Key。
local CACHE_ROOT = "ai_ui_translator_cache"
local CACHE_ENV_KEY = "__AIUITranslatorServerCache"
local LEGACY_ENV_KEY = "__AIUITranslatorCache"
local LEGACY_CACHE_FILE = "ai_ui_translator_cache.json"
local MAX_CACHE_PER_SCOPE = 20000
local MAX_CACHE_FILE_BYTES = 8 * 1024 * 1024

local function readExecutorFile(name)
	local readFile = rawget(env, "readfile") or rawget(_G, "readfile")
	if type(readFile) ~= "function" then
		return nil
	end
	local ok, content = pcall(readFile, name)
	if ok and type(content) == "string" then
		return content
	end
	return nil
end

local function writeExecutorFile(name, content)
	local writeFile = rawget(env, "writefile") or rawget(_G, "writefile")
	if type(writeFile) ~= "function" then
		return false
	end
	return (pcall(writeFile, name, content))
end

local function getExecutorFunction(name)
	return rawget(env, name) or rawget(_G, name)
end

local function deleteExecutorFile(name)
	local fn = getExecutorFunction("delfile")
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn, name))
end

local function ensureFolder(path)
	local fn = getExecutorFunction("makefolder")
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn, path))
end

local CACHE_MAGIC_ZSTD = "AIZ1"

local function getCompressor()
	local fn = getExecutorFunction("zstdcompress") or getExecutorFunction("zstd_compress")
	if type(fn) == "function" then
		return fn
	end
	return nil
end

local function getDecompressor()
	local fn = getExecutorFunction("zstddecompress") or getExecutorFunction("zstd_decompress")
	if type(fn) == "function" then
		return fn
	end
	return nil
end

local function decodeCacheContent(content)
	if type(content) ~= "string" or #content == 0 then
		return nil, false
	end
	local payload = content
	local wasCompressed = false
	if content:sub(1, 4) == CACHE_MAGIC_ZSTD then
		local decompress = getDecompressor()
		if type(decompress) ~= "function" then
			return nil, true
		end
		local ok, decoded = pcall(decompress, content:sub(5))
		if not ok or type(decoded) ~= "string" then
			return nil, true
		end
		payload = decoded
		wasCompressed = true
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, payload)
	if ok and type(data) == "table" then
		return data, wasCompressed
	end
	return nil, wasCompressed
end

local function encodeServerSnapshot(snapshot)
	local ok, json = pcall(HttpService.JSONEncode, HttpService, snapshot)
	if not ok or type(json) ~= "string" then
		return nil
	end
	local compress = getCompressor()
	if compress then
		local okCompress, compressed = pcall(compress, json)
		if okCompress and type(compressed) == "string" and #compressed < #json then
			return CACHE_MAGIC_ZSTD .. compressed
		end
	end
	return json
end

local function sanitizePathPart(value)
	local s = tostring(value or "")
	s = s:gsub("[/\\:*?\"<>|%s]+", "_")
	if s == "" then
		s = "_"
	end
	return s
end

local function makeServerKey(placeId, jobId)
	local job = tostring(jobId or "")
	if job == "" then
		job = "_local"
	end
	return sanitizePathPart(placeId) .. "/" .. sanitizePathPart(job)
end

local function getServerFolder(placeId)
	return CACHE_ROOT .. "/" .. sanitizePathPart(placeId)
end

local function getServerFile(placeId, jobId)
	local job = tostring(jobId or "")
	if job == "" then
		job = "_local"
	end
	return getServerFolder(placeId) .. "/" .. sanitizePathPart(job) .. ".json"
end

local function countTableKeys(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

local function mergeLanguageMaps(targetServer, sourceServer)
	if type(sourceServer) ~= "table" then
		return false
	end
	local changed = false
	for language, sourceMap in pairs(sourceServer) do
		if type(language) == "string" and type(sourceMap) == "table" then
			local targetMap = targetServer[language]
			if type(targetMap) ~= "table" then
				targetMap = {}
				targetServer[language] = targetMap
			end
			for source, translation in pairs(sourceMap) do
				if type(source) == "string" and type(translation) == "string" and targetMap[source] == nil then
					targetMap[source] = translation
					changed = true
				end
			end
		end
	end
	return changed
end

local function makeServerSnapshot(serverCache)
	local snapshot = {}
	for language, scope in pairs(serverCache) do
		if type(language) == "string" and type(scope) == "table" then
			local entries = {}
			local count = 0
			for source, translation in pairs(scope) do
				if type(source) == "string" and type(translation) == "string" and source ~= translation then
					entries[source] = translation
					count = count + 1
					if count >= MAX_CACHE_PER_SCOPE then
						break
					end
				end
			end
			if count > 0 then
				snapshot[language] = entries
			end
		end
	end
	return snapshot
end

local function saveServerCache(serverCache, placeId, jobId)
	ensureFolder(CACHE_ROOT)
	ensureFolder(getServerFolder(placeId))
	local snapshot = makeServerSnapshot(serverCache)
	local encoded = encodeServerSnapshot(snapshot)
	if type(encoded) == "string" and #encoded <= MAX_CACHE_FILE_BYTES then
		return writeExecutorFile(getServerFile(placeId, jobId), encoded) == true
	end
	return false
end

local function getSharedCache(placeId, jobId)
	local shared = rawget(env, CACHE_ENV_KEY)
	if type(shared) ~= "table" then
		shared = {}
	end

	local serverKey = makeServerKey(placeId, jobId)
	local serverCache = shared[serverKey]
	if type(serverCache) ~= "table" then
		serverCache = {}
		shared[serverKey] = serverCache
	end
	local changed = false

	-- 新格式：当前服务器自己的文件
	local content = readExecutorFile(getServerFile(placeId, jobId))
	if content and #content > 0 and #content <= MAX_CACHE_FILE_BYTES then
		local data, wasCompressed = decodeCacheContent(content)
		if type(data) == "table" then
			if mergeLanguageMaps(serverCache, data) then
				changed = true
			end
			if not wasCompressed and getCompressor() then
				-- 旧的明文 JSON 中转成 zstd 压缩
				changed = true
			end
		end
	end

	-- 旧格式 1：内存里的按 PlaceId 缓存
	local legacyEnv = rawget(env, LEGACY_ENV_KEY)
	if type(legacyEnv) == "table" and type(legacyEnv[tostring(placeId)]) == "table" then
		if mergeLanguageMaps(serverCache, legacyEnv[tostring(placeId)]) then
			changed = true
		end
	end

	-- 旧格式 2：单个 ai_ui_translator_cache.json，把当前游戏的数据搬进当前服务器
	local legacyContent = readExecutorFile(LEGACY_CACHE_FILE)
	local legacyData = nil
	if legacyContent and #legacyContent > 0 then
		local ok, legacy = pcall(HttpService.JSONDecode, HttpService, legacyContent)
		if ok and type(legacy) == "table" then
			local legacyForPlace = legacy[tostring(placeId)]
			if type(legacyForPlace) == "table" then
				if mergeLanguageMaps(serverCache, legacyForPlace) then
					changed = true
				end
				legacyData = legacy
			end
		end
	end

	rawset(env, CACHE_ENV_KEY, shared)
	local saved = true
	if changed then
		saved = saveServerCache(serverCache, placeId, jobId)
	end

	-- 新服务器文件写成功后，再删除/裁剪旧单文件，避免写失败丢缓存
	if legacyData and saved then
		local placeKey = tostring(placeId)
		legacyData[placeKey] = nil
		local hasOtherPlaces = false
		for _ in pairs(legacyData) do
			hasOtherPlaces = true
			break
		end
		if hasOtherPlaces then
			local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, legacyData)
			if okEnc and type(encoded) == "string" then
				writeExecutorFile(LEGACY_CACHE_FILE, encoded)
			end
		elseif not deleteExecutorFile(LEGACY_CACHE_FILE) then
			writeExecutorFile(LEGACY_CACHE_FILE, "{}")
		end
	end
	return shared, serverKey
end

local function getCacheScope(shared, serverKey, target)
	local serverCache = shared[serverKey]
	if type(serverCache) ~= "table" then
		serverCache = {}
		shared[serverKey] = serverCache
	end
	local targetKey = tostring(target or "")
	local scope = serverCache[targetKey]
	if type(scope) ~= "table" then
		scope = {}
		serverCache[targetKey] = scope
	end
	return scope
end

local function getGethuiRoot()
	local fn = rawget(env, "gethui") or rawget(_G, "gethui")
	if type(fn) ~= "function" then
		fn = gethui
	end
	if type(fn) ~= "function" then
		return nil
	end
	local ok, root = pcall(fn)
	if ok and typeof(root) == "Instance" then
		return root
	end
	return nil
end

-- ───────────────────────── 翻译引擎 ─────────────────────────

local function createEngine(cfg, ui)
	local providers = getProviders()
	if #providers == 0 then
		ui.setStatus("当前执行器没有 request / http_request，无法调用 AI 接口。", true)
		return nil
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui", 15)
	if not playerGui then
		ui.setStatus("找不到 PlayerGui。", true)
		return nil
	end

	local engine = {
		running = true,
		paused = false,
		stats = {
			translated = 0,
			requests = 0,
			errors = 0,
			skipped = 0,
		},
		lastError = nil,
		failCount = 0,
		nextTryAt = 0,
		inFlight = false,
		activeRequests = 0,
		wakeScan = false,
		wakeWorker = false,
		writing = nil,
		trackedCount = 0,
		pendingCount = 0,
	}

	local pending = {}
	local pendingSet = {}
	local inflightKeys = {}
	local textSignals = {}
	local textSignalLast = {}
	local tracked = {}
	local states = {}
	local connections = {}
	local trackedCount = 0
	local scanRoots = {}
	local WRITE_CHUNK = 10
	local MAX_CONCURRENT_REQUESTS = 2

	local placeId = game.PlaceId
	local jobId = game.JobId
	local sharedCache, serverKey = getSharedCache(placeId, jobId)
	local cache = getCacheScope(sharedCache, serverKey, cfg.target)
	local cacheSaveScheduled = false
	local lastCacheSaveAt = os.clock()
	local CACHE_SAVE_INTERVAL = 20

	local function saveCacheNow()
		lastCacheSaveAt = os.clock()
		local serverCache = sharedCache[serverKey]
		if type(serverCache) == "table" then
			saveServerCache(serverCache, placeId, jobId)
		end
	end

	local function scheduleCacheSave()
		if cacheSaveScheduled then
			return
		end
		cacheSaveScheduled = true
		local waitSeconds = math.max(1, CACHE_SAVE_INTERVAL - (os.clock() - lastCacheSaveAt))
		task.delay(waitSeconds, function()
			cacheSaveScheduled = false
			saveCacheNow()
		end)
	end

	engine.stats.translated = countTableKeys(cache)
	engine.cache = cache

	local function rememberConnection(connection)
		connections[#connections + 1] = connection
	end

	local function reportError(message)
		engine.lastError = redact(message, cfg.apiKey)
		if cfg.debug then
			warn("[AI Translator] " .. engine.lastError)
		end
	end

	local function getTextProp(inst)
		local className = inst.ClassName
		if className == "TextLabel" or className == "TextButton" then
			return "Text"
		end
		if className == "TextBox" then
			return "PlaceholderText"
		end
		return nil
	end

	local function addInstance(inst)
		if not inst:IsA("GuiObject") then
			return
		end
		if getTextProp(inst) == nil then
			return
		end
		if ui.gui and inst:IsDescendantOf(ui.gui) then
			return
		end
		if tracked[inst] then
			return
		end
		tracked[inst] = true
		trackedCount = trackedCount + 1
		engine.wakeScan = true
	end

	local function removeInstance(inst)
		local connection = textSignals[inst]
		if connection then
			pcall(function()
				connection:Disconnect()
			end)
			textSignals[inst] = nil
			textSignalLast[inst] = nil
		end
		if tracked[inst] then
			tracked[inst] = nil
			states[inst] = nil
			trackedCount = trackedCount - 1
		end
	end

	local function watchRoot(root)
		local ok = pcall(function()
			for _, descendant in ipairs(root:GetDescendants()) do
				addInstance(descendant)
			end
			rememberConnection(root.DescendantAdded:Connect(addInstance))
			rememberConnection(root.DescendantRemoving:Connect(removeInstance))
		end)
		if not ok then
			reportError("扫描界面失败：" .. tostring(root))
		end
	end

	-- 选择扫描范围
	local foundRoot = false
	local function watchRootTree(base)
		if type(cfg.onlyGuiNames) ~= "table" or #cfg.onlyGuiNames == 0 then
			watchRoot(base)
			scanRoots[#scanRoots + 1] = base
			foundRoot = true
			return
		end
		for _, name in ipairs(cfg.onlyGuiNames) do
			local ok, node = pcall(function()
				return base:FindFirstChild(name, true)
			end)
			if ok and node and not (ui.gui and (node == ui.gui or node:IsDescendantOf(ui.gui))) then
				watchRoot(node)
				scanRoots[#scanRoots + 1] = node
				foundRoot = true
			end
		end
	end

	watchRootTree(playerGui)

	local useCoreGui = cfg.includeCoreGui == true
	if useCoreGui then
		local okCore, coreGui = pcall(function()
			return game:GetService("CoreGui")
		end)
		if okCore and coreGui then
			watchRootTree(coreGui)
		end
	elseif cfg.includeOtherScripts ~= false then
		local otherRoot = getGethuiRoot()
		if otherRoot then
			watchRootTree(otherRoot)
		end
	end

	if not foundRoot then
		ui.setStatus("没有找到要扫描的界面（onlyGuiNames 可能写错了）。", true)
		return nil
	end

	local function enqueue(key)
		if pendingSet[key] or inflightKeys[key] or cache[key] ~= nil then
			return
		end
		pendingSet[key] = true
		pending[#pending + 1] = key
		engine.wakeWorker = true
	end

	-- 返回：lead, core, tail, normalized, numbers；空文本返回 nil
	local function prepare(cur)
		local lead, core, tail = splitSpace(cur)
		if core == "" then
			return nil
		end
		local normalized, numbers = normalizeNumbers(core)
		return lead, core, tail, normalized, numbers
	end

	local function process(inst, prop, cur)
		local wrote = false
		local lead, core, tail, normalized, numbers = prepare(cur)
		if not lead then
			return
		end

		local state = states[inst]
		if state then
			if state.applied == cur then
				return
			end
		end

		if not state or state.origCore ~= core then
			state = { origCore = core, orig = cur, reverts = 0 }
			states[inst] = state
		end

		local template = cache[normalized]
		if template ~= nil then
			local translated = fillTranslation(template, numbers)
			if translated == cur then
				-- 译文和原文相同（例如模型判断无需翻译），标记为已处理
				state.applied = cur
				state.orig = cur
				state.appliedTrans = translated
				return
			end

			-- 游戏脚本把已经翻译的文字改回了原文：继续写回，不放弃
			-- 频繁被改回时稍微放慢重写速度，避免和游戏脚本死循环
			if state.orig == cur and state.appliedTrans == translated then
				local gap = (state.reverts or 0) >= 4 and 1.0 or 0.35
				if os.clock() - (state.lastApply or 0) < gap then
					return
				end
				state.reverts = (state.reverts or 0) + 1
			else
				state.reverts = 0
			end

			local newText = lead .. translated .. tail
			if newText ~= cur then
				engine.writing = inst
				local ok = pcall(function()
					inst[prop] = newText
				end)
				engine.writing = nil
				if not ok then
					return
				end
				wrote = true
			end

			state.orig = cur
			state.applied = newText
			state.appliedTrans = translated
			state.lastApply = os.clock()
		else
			if shouldTranslate(core, cfg.target) then
				enqueue(normalized)
			end
			state.orig = cur
			state.origCore = core
			state.applied = nil
			state.appliedTrans = nil
		end
		return wrote
	end

	local TEXT_SIGNAL_COOLDOWN = 0.12

	local function isVisibleNow(inst)
		if cfg.onlyVisible == false then
			return true
		end
		if inst.Parent == nil then
			return false
		end
		if inst:IsA("GuiObject") then
			local ok, visible = pcall(function()
				return inst.Visible
			end)
			if ok and visible == false then
				return false
			end
		end
		local parent = inst.Parent
		local depth = 0
		while parent and depth < 24 do
			local className = parent.ClassName
			if className == "PlayerGui" or className == "CoreGui" then
				break
			end
			if parent:IsA("GuiObject") then
				if parent.Visible == false then
					return false
				end
			elseif parent:IsA("ScreenGui") or parent:IsA("SurfaceGui") or parent:IsA("BillboardGui") then
				if parent.Enabled == false then
					return false
				end
			end
			parent = parent.Parent
			depth = depth + 1
		end
		return true
	end

	local function onTextChanged(inst, prop)
		if not engine.running or engine.paused then
			return
		end
		if engine.writing == inst then
			return
		end
		if not isVisibleNow(inst) then
			return
		end
		local now = os.clock()
		local last = textSignalLast[inst]
		if last and now - last < TEXT_SIGNAL_COOLDOWN then
			engine.wakeScan = true
			return
		end
		textSignalLast[inst] = now
		local ok, cur = pcall(function()
			return inst[prop]
		end)
		if ok and type(cur) == "string" and cur ~= "" then
			local okProcess, err = pcall(process, inst, prop, cur)
			if not okProcess then
				reportError("即时翻译失败：" .. tostring(err))
			end
		end
	end

	local function ensureTextSignal(inst, prop)
		if textSignals[inst] then
			return
		end
		local ok, connection = pcall(function()
			return inst:GetPropertyChangedSignal(prop):Connect(function()
				onTextChanged(inst, prop)
			end)
		end)
		if ok and connection then
			textSignals[inst] = connection
		end
	end

	local function isScanContainer(node)
		return node:IsA("GuiObject")
			or node:IsA("LayerCollector")
			or node:IsA("Folder")
	end

	local function scanNode(node, budget, isRoot)
		if not engine.running or engine.paused then
			return
		end
		if node == ui.gui then
			return
		end
		if not isRoot and not isScanContainer(node) then
			return
		end

		if cfg.onlyVisible ~= false then
			if node:IsA("GuiObject") then
				if node.Visible == false then
					return
				end
			elseif node:IsA("ScreenGui") or node:IsA("SurfaceGui") or node:IsA("BillboardGui") then
				if node.Enabled == false then
					return
				end
			end
		end

		local prop = getTextProp(node)
		if prop then
			ensureTextSignal(node, prop)
			local ok, cur = pcall(function()
				return node[prop]
			end)
			if ok and type(cur) == "string" and cur ~= "" then
				if process(node, prop, cur) then
					budget.writes = budget.writes + 1
					if budget.writes >= WRITE_CHUNK then
						budget.writes = 0
						task.wait()
						if not engine.running or engine.paused then
							return
						end
					end
				end
			end
		end

		for _, child in ipairs(node:GetChildren()) do
			scanNode(child, budget, false)
		end
	end

	local function scanOnce()
		local budget = { writes = 0 }
		for _, root in ipairs(scanRoots) do
			if not engine.running or engine.paused then
				break
			end
			scanNode(root, budget, true)
		end
	end

	local function takeBatch()
		local batch = {}
		local rest = {}
		local charCount = 0
		for _, key in ipairs(pending) do
			if cache[key] ~= nil then
				pendingSet[key] = nil
			elseif #batch < cfg.maxBatch and (charCount == 0 or charCount + #key <= cfg.maxChars) then
				batch[#batch + 1] = key
				pendingSet[key] = nil
				inflightKeys[key] = true
				charCount = charCount + #key
			else
				rest[#rest + 1] = key
			end
		end
		pending = rest
		engine.pendingCount = #pending
		return batch
	end

	local function requeueBatch(batch)
		for _, key in ipairs(batch) do
			inflightKeys[key] = nil
			if cache[key] == nil and not pendingSet[key] then
				pendingSet[key] = true
				pending[#pending + 1] = key
			end
		end
	end

	local function refreshStatus()
		if not engine.running then
			return
		end
		engine.trackedCount = trackedCount
		engine.pendingCount = #pending

		local parts = {
			("已监控 %d 个文本 · 已翻译 %d 条"):format(trackedCount, engine.stats.translated),
		}
		if #pending > 0 then
			parts[#parts + 1] = ("待处理 %d"):format(#pending)
		end
		if engine.inFlight then
			parts[#parts + 1] = "请求中"
		end
		if engine.paused then
			parts[#parts + 1] = "已暂停"
		end
		local message = table.concat(parts, " · ")
		if engine.lastError then
			message = message .. "\n错误：" .. engine.lastError:sub(1, 180)
		end
		ui.setStatus(redact(message, cfg.apiKey), engine.lastError ~= nil)
	end

	local function scanLoop()
		while engine.running do
			if not engine.paused then
				local ok, err = pcall(scanOnce)
				if not ok then
					reportError("扫描出错：" .. tostring(err))
				end
				refreshStatus()
			end
			local waited = 0
			while engine.running and waited < cfg.pollInterval do
				if engine.wakeScan and not engine.paused then
					engine.wakeScan = false
					break
				end
				task.wait(0.1)
				waited = waited + 0.1
			end
		end
	end

	local function workerLoop()
		while engine.running do
			task.wait(0.05)
			if not engine.running then
				break
			end
			if engine.paused or engine.activeRequests >= MAX_CONCURRENT_REQUESTS then
				continue
			end
			if #pending == 0 then
				continue
			end
			if os.clock() < engine.nextTryAt then
				continue
			end

			local batch = takeBatch()
			if #batch == 0 then
				continue
			end

			engine.activeRequests = engine.activeRequests + 1
			engine.inFlight = engine.activeRequests > 0
			engine.stats.requests = engine.stats.requests + 1
			refreshStatus()

			local okCall, first, second = pcall(translateBatch, providers, cfg, batch)
			local map = nil
			local err = nil
			if okCall then
				map = first
				err = second
			else
				err = tostring(first)
			end

			engine.activeRequests = math.max(0, engine.activeRequests - 1)
			engine.inFlight = engine.activeRequests > 0

			if engine.running then
				if type(map) == "table" then
					for _, key in ipairs(batch) do
						inflightKeys[key] = nil
						if cache[key] == nil then
							engine.stats.translated = engine.stats.translated + 1
						end
						cache[key] = map[key] or key
					end
					engine.failCount = 0
					engine.nextTryAt = 0
					engine.lastError = nil
					engine.wakeScan = true
					scheduleCacheSave()
				else
					requeueBatch(batch)
					engine.failCount = engine.failCount + 1
					engine.stats.errors = engine.stats.errors + 1
					local waitSeconds = math.min(60, 3 * (2 ^ math.min(engine.failCount - 1, 5)))
					engine.nextTryAt = os.clock() + waitSeconds
					reportError(err or "AI 请求失败")
				end
				refreshStatus()
			end
		end
	end

	local function restoreTexts()
		for inst, state in pairs(states) do
			if inst.Parent ~= nil and state.applied and state.orig then
				local prop = getTextProp(inst)
				if prop then
					local ok, current = pcall(function()
						return inst[prop]
					end)
					if ok and current == state.applied then
						pcall(function()
							inst[prop] = state.orig
						end)
					end
				end
			end
		end
	end

	local function stop(restore)
		if not engine.running then
			return
		end
		engine.running = false
		if restore then
			restoreTexts()
		end
		for _, connection in ipairs(connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		for _, connection in pairs(textSignals) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		textSignals = {}
		textSignalLast = {}
		engine.writing = nil
		connections = {}
		tracked = {}
		states = {}
		trackedCount = 0
		pending = {}
		pendingSet = {}
		inflightKeys = {}
		saveCacheNow()
		ui.setStatus("已停止。", false)
	end

	engine.stop = stop
	engine.refreshStatus = refreshStatus

	function engine.setPaused(paused)
		engine.paused = paused == true
		if not engine.paused then
			engine.wakeScan = true
		end
		refreshStatus()
	end

	function engine.isPaused()
		return engine.paused
	end

	ui.setStatus("正在扫描界面…", false)
	task.spawn(scanLoop)
	for _ = 1, MAX_CONCURRENT_REQUESTS do
		task.spawn(workerLoop)
	end

	-- 暴露只读统计给脚本调用
	engine.getStats = function()
		return engine.stats
	end

	return engine
end

	-- ───────────── VapeV4 UI 接入 ─────────────
	local savedKey = ""
	local translatorModule
	local statusOption
	local currentEngine = nil
	local lastStatusText = ""
	local lastErrorNotifyAt = 0

	local function notifyTranslator(message, kind, duration)
		pcall(function()
			UI.notify("AI 界面翻译", tostring(message), duration or 3, kind)
		end)
	end

	local function setStatus(message, isError)
		message = tostring(message or ""):gsub("[\r\n]+", " | ")
		if #message > 240 then
			message = message:sub(1, 237) .. "..."
		end
		if message ~= lastStatusText then
			lastStatusText = message
			if statusOption then
				pcall(function()
					statusOption:Set(message)
				end)
			end
		end
		if isError then
			local now = os.clock()
			if now - lastErrorNotifyAt > 6 then
				lastErrorNotifyAt = now
				notifyTranslator(message:sub(1, 140), "warning", 4)
			end
		end
	end

	local function getOption(name)
		if not translatorModule then
			return nil
		end
		return translatorModule.Options[name]
	end

	local function getOptionText(name)
		local option = getOption(name)
		if not option then
			return ""
		end
		return trim(option.Value or "")
	end

	local function getOptionToggle(name)
		local option = getOption(name)
		return option ~= nil and option.Enabled == true
	end

	-- 支持填 Base URL（如 https://api.deepseek.com/v1）或完整 .../chat/completions
	local function normalizeEndpoint(endpoint)
		endpoint = trim(endpoint)
		if endpoint == "" then
			return endpoint
		end
		endpoint = endpoint:gsub("/+$", "")
		if endpoint:match("/chat/completions$") then
			return endpoint
		end
		if endpoint:match("^https?://[^/]+$") then
			return endpoint .. "/v1/chat/completions"
		end
		return endpoint .. "/chat/completions"
	end

	local function buildConfig()
		local typedKey = getOptionText("API Key")
		if typedKey ~= "" then
			savedKey = typedKey
		end
		local target = getOptionText("目标语言")
		if target == "" then
			target = "简体中文"
		end
		local endpoint = normalizeEndpoint(getOptionText("接口地址"))
		if endpoint == "" then
			endpoint = "https://api.deepseek.com/chat/completions"
		end
		local model = getOptionText("模型")
		if model == "" then
			model = "deepseek-chat"
		end

		local onlyNames = nil
		local namesRaw = getOptionText("仅扫描界面")
		if namesRaw ~= "" then
			onlyNames = {}
			for part in namesRaw:gmatch("[^,，]+") do
				part = trim(part)
				if part ~= "" then
					onlyNames[#onlyNames + 1] = part
				end
			end
			if #onlyNames == 0 then
				onlyNames = nil
			end
		end

		return {
			apiKey = savedKey,
			target = target,
			endpoint = endpoint,
			model = model,
			onlyGuiNames = onlyNames,
			includeCoreGui = getOptionToggle("翻译 CoreGui"),
			includeOtherScripts = getOptionToggle("翻译其他脚本界面"),
			onlyVisible = true,
			maxBatch = 32,
			maxChars = 4000,
			pollInterval = 0.3,
			debug = false,
		}
	end

	local function stopTranslator(restore)
		local engine = currentEngine
		currentEngine = nil
		if engine then
			engine.stop(restore == true)
		end
	end

	local function startTranslator()
		local cfg = buildConfig()
		if cfg.apiKey == "" then
			setStatus("请先展开模块并填写 API Key")
			notifyTranslator("请先填写 API Key（只保存在内存）", "warning", 4)
			return false
		end
		if not cfg.endpoint:match("^https?://") then
			setStatus("接口地址需要以 http:// 或 https:// 开头")
			notifyTranslator("接口地址格式错误", "warning", 4)
			return false
		end
		local endpointOption = getOption("接口地址")
		if endpointOption and trim(endpointOption.Value or "") ~= cfg.endpoint then
			pcall(function()
				endpointOption:Set(cfg.endpoint)
			end)
		end

		stopTranslator(true)
		local engine = createEngine(cfg, {
			gui = UI.gui,
			setStatus = setStatus,
		})
		if not engine then
			return false
		end
		currentEngine = engine
		return true
	end

	local function applyTranslatorConfig()
		if not translatorModule then
			return
		end
		if translatorModule.Enabled then
			stopTranslator(true)
			if startTranslator() then
				notifyTranslator("已应用配置，重新开始翻译", "info", 2.5)
			else
				translatorModule:SetEnabled(false, true)
			end
		else
			translatorModule:SetEnabled(true, true)
			notifyTranslator("已应用配置，开始翻译", "info", 2.5)
		end
	end

	local function restoreTranslatorText()
		local hadEngine = currentEngine ~= nil
		stopTranslator(true)
		if translatorModule and translatorModule.Enabled then
			translatorModule:SetEnabled(false, true)
		end
		setStatus("未启动")
		if hadEngine then
			notifyTranslator("已还原界面文字", "info", 2)
		end
	end

	local aiCategory = UI:AddCategory({
		Name = "AI",
		Icon = "rbxassetid://108303206513893",
		Size = UDim2.fromOffset(15, 14),
	})
	if aiCategory and aiCategory.Window then
		pcall(function()
			aiCategory.Window.Position = UDim2.fromOffset(466, 420)
		end)
	end

	translatorModule = UI:AddModule("AI", {
		Name = "AI 界面翻译",
		Tooltip = "用 AI 翻译界面上还没有翻译过的文字",
		Settings = {
			{
				Type = "Input",
				Name = "API Key",
				Default = "",
				Placeholder = "sk-...（只保存在内存，不写文件）",
				Tooltip = "Key 只保存在本次运行内存中，不写文件；输入后会保留在框里",
				Function = function(text)
					savedKey = trim(text)
				end,
			},
			{
				Type = "Input",
				Name = "目标语言",
				Default = "简体中文",
				Placeholder = "简体中文 / English / 日本語",
			},
			{
				Type = "Input",
				Name = "接口地址",
				Default = "https://api.deepseek.com/chat/completions",
				Placeholder = "Base URL（…/v1）或完整 …/chat/completions",
			},
			{
				Type = "Input",
				Name = "模型",
				Default = "deepseek-chat",
				Placeholder = "deepseek-chat",
			},
			{
				Type = "Input",
				Name = "仅扫描界面",
				Default = "",
				Placeholder = "留空=全部 PlayerGui；如 MainGui,HUD",
			},
			{
				Type = "Toggle",
				Name = "翻译其他脚本界面",
				Default = true,
				Tooltip = "扫描 gethui() 里其他脚本的界面（Vape 自身不翻）",
			},
			{
				Type = "Toggle",
				Name = "翻译 CoreGui",
				Default = false,
				Tooltip = "扫描整个 Roblox CoreGui（系统界面/聊天等）；默认关，开启后会同时覆盖 gethui",
			},
			{
				Type = "Input",
				Name = "状态",
				Default = "未启动",
				Tooltip = "自动更新，不需要填写",
			},
			{
				Type = "Button",
				Name = "应用配置并开始",
				Function = function()
					applyTranslatorConfig()
				end,
			},
			{
				Type = "Button",
				Name = "还原界面文字",
				Function = function()
					restoreTranslatorText()
				end,
			},
		},
		Function = function(enabled)
			if enabled then
				if not startTranslator() then
					task.defer(function()
						if translatorModule and translatorModule.Enabled then
							translatorModule:SetEnabled(false, true)
						end
					end)
				end
			else
				stopTranslator(true)
				setStatus("未启动")
			end
		end,
	})

	statusOption = translatorModule and translatorModule.Options["状态"] or nil
	if statusOption then
		pcall(function()
			statusOption:Set("未启动")
		end)
	end

	if UI.refreshSearch then
		task.defer(UI.refreshSearch)
	end

	UI.AITranslator = {
		category = aiCategory,
		module = translatorModule,
		start = startTranslator,
		stop = function(restore)
			stopTranslator(restore ~= false)
		end,
		getEngine = function()
			return currentEngine
		end,
		status = function()
			return lastStatusText
		end,
	}

	-- Vape 界面销毁时，先停掉翻译并还原文字
	local previousDestroy = UI.Destroy
	function UI:Destroy()
		pcall(function()
			stopTranslator(true)
			savedKey = ""
		end)
		return previousDestroy(self)
	end
end

return UI
