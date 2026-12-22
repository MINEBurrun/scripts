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
loadstring(game:HttpGet("https://raw.githubusercontent.com/MINEBurrun/scripts/main/%E6%88%90%E5%93%81/loadscripts/voxel-war-silent-aim.luau"))()
```

需要执行器支持 `loadstring`、`game:HttpGet` 以及 `request` / `http_request` 之一。WindUI 版找不到本地 `WindUI_dist.lua` 时会自动从上游 WindUI 加载。

## 目录

- 根目录：各脚本，`ai-ui-translator-windui.luau`、`ai-ui-translator.luau`、`blind-danger.luau`、`dump-loadstring.luau`、`luarmor_bypass.luau`、`luarmor_bypass_v2.luau`、`probe-fire-remote.luau`
- `成品/`：已验证的完整脚本
- `成品/src/`：成品脚本的源码副本
- `成品/loadscripts/`：成品游戏脚本副本，以及按游戏名命名的 `.txt`（每个文件只包含 loadstring）
- `成品ui/`：成品 UI 文件
- `varo-pvp/`：varo-pvp 相关脚本
- `user-scripts/`：小型用户脚本

## AI 界面翻译

- 支持 OpenAI 兼容接口，API Key 由使用者在执行器内填写
- 扫描 PlayerGui、CoreGui、gethui 以及 Workspace 中的 SurfaceGui / BillboardGui
- 自动跳过图标字体、已经是目标语言的文本
- 配置与翻译缓存只写执行器本地，不包含在仓库里

请不要把包含 API Key 的本地 `ai_ui_translator_config/` 或缓存文件上传到公开仓库。
