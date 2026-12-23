# scripts

Roblox 脚本与成品 UI 合集。

## 直接 loadstring 加载

WindUI 版 AI 界面翻译（推荐）：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MINEBurrun/scripts/main/ai-ui-translator-windui.luau"))()
```

独立面板版 AI 界面翻译：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MINEBurrun/scripts/main/ai-ui-translator.luau"))()
```

成品游戏脚本也可以按游戏名文件直接复制。例如体素战争：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MINEBurrun/scripts/main/%E6%88%90%E5%93%81/src/voxel-war-silent-aim.luau"))()
```

需要执行器支持 `loadstring`、`game:HttpGet` 以及 `request` / `http_request` 之一。WindUI 版找不到本地 `WindUI_dist.lua` 时会自动从上游 WindUI 加载。

## 目录

```text
scripts/
├── ai-ui-translator-windui.luau
├── ai-ui-translator.luau
├── 成品/
│   ├── src/                所有成品游戏脚本源码
│   └── loadscripts/        游戏名.txt（仅 loadstring）
├── 成品ui/                  成品 UI 文件
├── 工具/                    其他工具脚本
│   ├── blind-danger.luau
│   ├── dump-loadstring.luau
│   ├── luarmor_bypass.luau
│   ├── luarmor_bypass_v2.luau
│   └── probe-fire-remote.luau
└── user-scripts/            小型用户脚本
```

## AI 界面翻译

- 当前主脚本为 v2.1（`ai-ui-translator-windui.luau`），液态玻璃按 qyin-liquid-glass 重写为覆盖层近似，动画按文字实际范围计算，TextBox 不覆盖
- 支持 OpenAI 兼容接口、百度通用翻译、百度大模型翻译
- 扫描 PlayerGui、CoreGui、gethui 以及 Workspace 中的 SurfaceGui / BillboardGui
- 缓存版本化 + 跨服通用缓存池（LRU、zstd）；自适应并发/批量；按需扫描
- 加载动效可切换“扫光 / 液态玻璃”，翻译完成白闪
- 加载后不会自动开始翻译，需要手动打开“启用翻译”或点“应用并开始”
- 术语表、扩展占位符保护、单条校验失败重试
- 配置与翻译缓存只写执行器本地，不包含在仓库里

请不要把包含 API Key 的本地 `ai_ui_translator_config/` 或缓存文件上传到公开仓库。
