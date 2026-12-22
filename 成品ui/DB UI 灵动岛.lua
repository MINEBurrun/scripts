--注释为AI所加，每一个分类或功能左边的图标为别人上传的GITHUB资源 loadstring(game:HttpGetAsync("https://raw.githubusercontent.com/Footagesus/Icons/main/Main-v2.lua"))()
--可直接拿给ai解析 可以让AI把自己写的功能加进这个UI 需要注意的是，并不是每一个切换按钮都会有快捷按钮，快捷按钮需要自己加上下面的注释中已经给出了方法，可以跟AI说明哪一个切换按钮要加上快捷按钮

--[[
    ============================================================
        DBUI 加载脚本（完整版）
        --------------------------------------------------------
        用法：
        1. 本脚本会从网络加载 DBUI 本体库（返回 Library）
        2. 自动下载左下角/左上角图标并转成 customasset
        3. 创建一个主窗口 Window
        4. 调用 Library:EnableQuickButtons() 开启快捷按钮功能
           （只有开启后，前三个分类里的开关才会生成右侧快捷按钮）
        5. 依次创建 8 个分类，并往每个分类里放：
           按钮 / 下拉框 / 开关 / 输入框
    ============================================================
--]]

-- ============================================================
-- 第 1 步：加载 DBUI 库本体
-- loadstring + game:HttpGet 从 GitHub 拉取最新的 DBUI 代码并执行，
-- 执行后会返回一个 Library 对象，后面所有窗口都用它来创建。
-- ============================================================
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/Lisz123456789/DBNB/main/DBUI"))()

-- ============================================================
-- 第 2 步：自动下载网络图标，并转成本地 customasset
-- 说明：
--   * iconUrl 就是窗口左上角那个图标的网络地址（可自行替换）
--   * 如果执行器支持 getcustomasset / writefile / isfolder / isfile，
--     就把网络图片下载到 DBUI/custom_icon.png，
--     再用 getcustomasset 转成可直接给 ImageLabel 用的资源路径
--   * 如果不支持这些函数，就直接用原始网络 URL 兜底
-- ============================================================
local iconUrl = "https://i.imgs.ovh/2026/12/06/d2d4d368f8c1a5abc49dd6787c62165a.jpg"
local finalIcon = iconUrl
if getcustomasset and writefile and isfolder and isfile then
    pcall(function()
        -- 确保 DBUI 文件夹存在
        if not isfolder("DBUI") then makefolder("DBUI") end
        local path = "DBUI/custom_icon.png"
        -- 只在本地还没有这张图时才下载，节省时间
        if not isfile(path) then
            writefile(path, game:HttpGet(iconUrl))
        end
        -- 把本地文件转成 UI 可用的资源路径
        finalIcon = getcustomasset(path)
    end)
end

-- ============================================================
-- 第 3 步：创建主窗口 Window
--   ToggleKeybind : 按哪个键开/关键盘（这里是右 Ctrl）
--   Icon          : 窗口左上角图标（用上面下好的图）
--   Title         : 窗口标题
--   IntroText     : 开场动画正中间显示的文字（可自行修改）
--   ConfigId      : 配置存档的唯一标识（不同窗口用不同名字，避免互相覆盖）
-- ============================================================
local Window = Library:Window({
    ToggleKeybind = Enum.KeyCode.RightControl,
    Icon = finalIcon,
    Title = "DBUI",
    IntroText = "67676767[可改]",
    ConfigId = "Example_UI"
})

-- ============================================================
-- 第 4 步：开启"快捷按钮"功能（关键开关）
--   默认情况下，开关（Toggle）只会在面板里开关，不会生成悬浮快捷按钮。
--   只有调用下面这一条之后，快捷按钮才会启用。
--   注意：启用后，也仅"前三个分类"里的开关会生成快捷按钮，
--        第 4 个及以后的分类不会生成。
-- ============================================================
Library:EnableQuickButtons()


-- ============================================================
-- 第 5 步：开始创建各个分类（Category）
--   每个分类相当于左侧栏的一个标签页，
--   分类里可以放按钮、下拉框、开关、输入框等控件。
-- ============================================================

-- ============== 分类示例 1 ==============
-- 创建第 1 个分类，Title 是显示名字，Icon 是左侧小图标
local Tab1 = Window:Category({ Title = "分类示例 1", Icon = "layout-grid" })

-- 普通按钮：点击后触发 Callback
Tab1:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")   -- 右下角弹出提示
end })

-- 下拉框：Options 是选项列表，Default 是默认选中项，Callback 返回选中的值
Tab1:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })

-- 开关：Default 为默认状态，切换时会回调 true/false
-- （因为已开启快捷按钮且这是第 1 个分类，所以这个开关会生成右侧快捷按钮）
Tab1:Toggle({ Title = "切换示例一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })

-- 输入框：Placeholder 是未输入时的提示文字，Callback 返回输入内容
Tab1:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 2 ==============
local Tab2 = Window:Category({ Title = "分类示例 2", Icon = "layers" })

Tab2:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab2:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab2:Toggle({ Title = "切换示例一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab2:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 3 ==============
-- 第 3 个分类里的开关同样会生成快捷按钮（前三个分类都生效）
local Tab3 = Window:Category({ Title = "分类示例 3", Icon = "box" })

Tab3:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab3:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab3:Toggle({ Title = "切换示例一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab3:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 4 ==============
-- 从这里开始是第 4 个分类，其开关不会再生成快捷按钮
local Tab4 = Window:Category({ Title = "分类示例 4", Icon = "package" })

Tab4:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab4:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab4:Toggle({ Title = "切换示例一一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab4:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 5 ==============
local Tab5 = Window:Category({ Title = "分类示例 5", Icon = "archive" })

Tab5:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab5:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab5:Toggle({ Title = "切换示例一一一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab5:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 6 ==============
local Tab6 = Window:Category({ Title = "分类示例 6", Icon = "folder" })

Tab6:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab6:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab6:Toggle({ Title = "切换示例一一一一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab6:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 7 ==============
local Tab7 = Window:Category({ Title = "分类示例 7", Icon = "database" })

Tab7:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab7:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab7:Toggle({ Title = "切换示例一一一一一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab7:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============== 分类示例 8 ==============
local Tab8 = Window:Category({ Title = "分类示例 8", Icon = "server" })

Tab8:Button({ Title = "点击示例", Icon = "mouse-pointer-click", Callback = function()
    Library:Notify("你点击了示例按钮")
end })
Tab8:Dropdown({ Title = "分类示例", Icon = "list", Options = {"选项 1", "选项 2", "选项 3", "选项 4"}, Default = "选项 1", Callback = function(v)
    print("Dropdown 选择了:", v)
end })
Tab8:Toggle({ Title = "切换示例一一一一一一一一", Icon = "toggle-left", Default = false, Callback = function(v)
    print("Toggle 状态:", v)
end })
Tab8:Input({ Title = "输入示例", Icon = "text-cursor", Placeholder = "在这里输入...", Callback = function(v)
    print("Input 输入了:", v)
end })

-- ============================================================
--                脚本结束
--   提示：
--   * 想改窗口标题 / 开场文字 → 改上面的 Window({ Title=..., IntroText=... })
--   * 想改图标 → 改 iconUrl
--   * 想新增分类 → 复制一个 Tab 段落，改 Title 和 Icon 即可
--   * 想关闭快捷按钮功能 → 删掉 Library:EnableQuickButtons() 那一行
-- ============================================================
