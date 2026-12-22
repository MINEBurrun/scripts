# Vape V4 UI

made by zimi

## AI 界面翻译

脚本里已经内置「AI」分类 →「AI 界面翻译」模块（引擎在脚本末尾）。

1. 打开 VapeV4 UI（默认右 Shift）→ 点 **AI** → 展开 **AI 界面翻译**。
2. 填 **API Key**（Key 只保存在本次运行内存里，不写文件；输入后会留在框里）。
3. 目标语言默认「简体中文」，接口地址默认 DeepSeek，模型默认 `deepseek-chat`；也可换任意 OpenAI 兼容接口。
4. 点模块开关开启；`状态` 会显示监控/已翻译/待处理数量，出错时右下角会弹提示。
5. 改了配置点 **应用配置并开始**；要还原界面文字点 **还原界面文字** 或关掉模块。

- 默认只扫 `PlayerGui` 里可见文字，**翻译 CoreGui** 默认关（聊天框等逐条翻译会持续计费）。
- **翻译其他脚本界面** 默认开：会扫描 `gethui()` 里其他脚本的界面（WindUI 等其他脚本面板），Vape 自身面板不翻；如果某个脚本 UI 直接挂在 CoreGui 顶层而不是 `gethui()`，打开 **翻译 CoreGui** 即可。
- **仅扫描界面** 可填 `MainGui,HUD`（逗号分隔，留空=全部 PlayerGui），用来只翻译指定 ScreenGui。
- 译文按「游戏 PlaceId + 服务器 JobId」分开缓存，同一物品名/同一句话翻过一次后，界面重建、刷新或重新注入脚本都直接应用，不再调用 AI。
- 缓存保存在执行器工作目录的 `ai_ui_translator_cache/<PlaceId>/<JobId>.json`，每台服务器一个文件，文件内按目标语言分组；只保存有实际变化的译文，**不会保存 API Key**。旧单文件缓存会自动迁移。
- 缓存用执行器的 `zstdcompress` 压缩（文件头 `AIZ1`），体积大幅缩小；没有 zstd 的执行器自动保存为明文 JSON。
- 游戏脚本把已翻译的文字改回原文时会持续写回，不会翻几次就放弃；频繁被改回时约 1–2 秒重写一次，避免和游戏脚本死循环。
- 流畅度优化：只遍历可见且启用的界面，隐藏界面整棵跳过；文案写回分批（约每 10 个让一帧）；缓存约每 20 秒写盘一次。翻译请求 2 路并发、每批最多 32 条 / 4000 字符。
- 响应速度：可见的 TextLabel / TextButton / TextBox 会挂 `Text` / `PlaceholderText` 变化监听，游戏一改文本就立刻套用已有缓存（实测约 0.02 秒）；新界面或新文本出现也会主动唤醒扫描。缓存里没有的新文本才需要等待 AI 响应（实测约 1 秒）。
- 扫描、缓存、数字占位符保护、退出还原都和独立脚本 `roblox/scripts/ai-ui-translator.luau` 一致。
- 关闭 Vape UI 时会自动停止翻译并还原文字。

独立版（自带小面板，不依赖 Vape UI）在 `roblox/scripts/ai-ui-translator.luau`。

推荐：

- Combat → AimAssist
- Combat → AutoClicker
- Blatant → Fly
- Render → BedESP
