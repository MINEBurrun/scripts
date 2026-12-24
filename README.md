# Ai2-Deepseek harness

Roblox 脚本与 UI 工作区。

- `roblox/README.md` — Roblox 项目总览
- `roblox/scripts/README.md` — 脚本和 AI 界面翻译引擎说明
- `roblox/scripts/成品/src/` — 各成品游戏脚本源码
- `roblox/scripts/成品/loadscripts/` — 游戏名 `.txt`（只放 loadstring）
- `roblox/ui/成品ui/` — 成品 UI
- `user-scripts/` — 小型用户脚本

GitHub 仓库：<https://github.com/MINEBurrun/scripts>

主翻译脚本的 loadstring：

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MINEBurrun/scripts/main/ai-ui-translator-windui.luau"))()
```

GitHub 仓库里的同名脚本已更新到 v3.2，直接执行上面的 loadstring 即可。

## 翻译脚本下一步

- 当前使用 `roblox/scripts/ai-ui-translator-windui.luau`（v3.2）；独立版和 VapeV4 内置模块仍停在 v1.2。
- 缓存池按目标语言分文件（`ai_ui_translator_cache_v3/pool/<语言>.json`），跨服务器/跨游戏复用；服务器缓存按 `游戏名_PlaceId/JobId_语言.json` 命名，不再限制条数。
- 已加翻译加载动效：等待 AI 返回时在文本上覆盖流动高亮（类似 Telegram），翻译应用后淡出；可在翻译页开关。
- 已加翻译完成白闪；API Key 可留空以适配本地/云端无鉴权接口，接口页有“填入本地 Hy-MT3 预设”，状态区显示正在翻译预览、缓存命中率和各项统计。
- 界面与文案已按 de-ai-ui 重排：单主色、中性色板、分区顺序调整（运行/扫描范围/动效/性能/状态），说明页拆成短段落。
- v2.0：支持百度通用翻译 / 百度大模型翻译；加载动效可切换“扫光 / 液态玻璃”；完成缓存版本化、自适应调度、按需扫描、扩展占位符、术语表、max_tokens/prompt 缓存、逐条写回、单条重试、TextBox 保护与延迟/重试统计。
- 脚本加载后只打开面板，不会自动启用翻译；需要手动打开开关或点“应用并开始”。
- v2.1：液态玻璃动效按 qyin-liquid-glass 重写：晶体通透中心、双层描边边缘、斜向扫光、游动焦散光斑与缓慢流动渐变。
- v2.2：缓存更激进：保存原文不变的结果、旧命名空间结果回退复用、3 次命中进入热缓存、脏标记 + 5 秒节流落盘。
- v2.3：状态区拆成 正在翻译 / 缓存 / 请求 / 并发与错误 / 运行状态 / 最近错误 六个短字段，避免单行截断。
- v2.4：缓存池取消条数与文件大小限制，去掉 LRU 裁剪；同一执行器内已加载的池和服务器缓存不重复读盘。
- v2.5：缓存只按目标语言复用（换模型/接口也能命中），翻译一次直接进热缓存并立即落盘当前游戏；池和服务器缓存都按语言拆成小文件；缓存文件名带游戏名；缓存命中的译文也会闪白；关闭通知弹窗；旧缓存自动清理。
- v2.6：新增服务商方案，可保存多组服务商/Key/请求地址/模型，下拉选择即切换并在运行时自动重启；接口页按“方案 / 接口 / 语言 / 保存”重排，文案与间距按 de-ai-ui 提纯。
- v2.7：加入必应免费翻译（免 Key，接口页可直接切换），请求带 Edge User-Agent 并自动重试 429；增强 OpenAI 兼容提示词的 UI 语境、占位符与术语约束；所有服务商仍可共存，默认保持 OpenAI 兼容。
- v2.8：新增异常译文检测与脏缓存清理；完成动效增加贪吃蛇逐字替换、打字机、淡入；配置页按服务商自动隐藏无关字段并填入默认地址；新增“搜索”页和自动搜索桥，在游戏背包搜索框输入译名会自动换回原文触发游戏搜索。
- 本地离线模型：`/root/models/Hy-MT3/Hy-MT3-1.8B-1.25bit.gguf`（441MB），启动脚本 `/root/llama-cpp/start-hy-mt3.sh`（127.0.0.1:8088，使用编译好的 STQ1_0 版 llama.cpp）。
- 准备接入 SiliconFlow 的免费专用翻译模型 `tencent/Hunyuan-MT-7B`，需要 API Key，并先实测它的批量/JSON 输出兼容性（暂未接入）。
- 廉价备用方案：`GLM-5.3-Flash`。
- 目录和 loadstring 路径保持不变；已同步到 GitHub。
