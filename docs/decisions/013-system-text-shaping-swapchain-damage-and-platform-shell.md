# ADR-013：现代系统文本塑形、交换链脏矩形局部重绘、macOS 后端与可选外壳边界

- **状态**：`Implemented`
- **关联需求**：`REQ-KGY-ENGINE-07`、`REQ-KGY-ENGINE-08`、`REQ-KGY-PLAT-01`、`REQ-KGY-SHELL-01`
- **日期**：2026-12-29

---

## 1. 背景与问题

Phase 2.5–6 已在 Windows 与 Linux 跑通 Uber-Quad GPU 2D、矢量 SVG/Lottie 与 120Hz 渲染线程动效，但面向完整生产级桌面应用仍需收口五项底层能力：

1. **文本塑形与字形缓存淘汰**：Windows 仍采用 GDI `GetTextExtentPoint32W`、Linux 采用单码点 `FT_Load_Glyph`（缺少连字/Kerning/复杂脚本与彩色 Emoji）；CPU `glyph_cache` 与 GPU R8/RGBA8 图集满容时均整表 `clear()` 引发重光栅化尖峰。
2. **渲染能效与局部重绘**：GPU 后端每帧仍全屏重绘；`run_loop` 空闲态仍有 `5000ms` 定时唤醒，`kaguya_dev` 仍以 `25ms` 轮询 `mtime`。
3. **超大列表与长步进动画精度**：`scroll_y` 采用 `Float` 在百万行级存在精度抖动，且 `virtual_list` 仅支持固定行高；弹簧轨道采用固定步长 RK4 数值积分，大虚拟时间步进开销随步数线性增长。
4. **平台缺口与无 C 工具链开发体验**：Linux 缺少真实跨进程剪贴板与 XIM 候选框同步；macOS 后端尚未落地；Windows 运行 `kaguya_dev.mbtx` 仍依赖本机 MSVC 现场编译链接 `dev_host_v8`。
5. **系统桌面外壳与真实 OS 无障碍树**：缺少可选原生菜单/托盘/文件对话框/通知能力，`a11y_bridge.c` 尚未向 OS 屏幕阅读器暴露完整节点树。

---

## 2. 决策方向

1. **两级文本塑形快慢路径 + 分架 LRU 图集**：
   - 纯 ASCII 可打印文本走零分配快速宽度累加路径；复杂脚本/连字/Kerning/RTL/Emoji 在 Windows 动态加载 **DirectWrite**、Linux `dlopen` **HarfBuzz + FreeType**、macOS 使用 **CoreText**；彩色 Emoji 路由至现有预乘 `u_rgba_atlas`（Primitive Kind `4`）；
   - CPU `glyph_cache` 与 GPU R8/RGBA8 图集升级为双代 / 分架帧戳 LRU 淘汰，禁止整表 `clear()`。
2. **渲染能效、解析解弹簧与百万行虚拟列表**：
   - GPU 后端引入交换链脏矩形历史追踪（Swapchain Damage `Ages`，最多 8 个不相交 Scissor 局部重绘）；
   - `run_loop` 空闲态采用无限阻塞等待（仅由 OS 事件 / `wake()` 唤醒），`kaguya_dev` 改用 OS 文件监视事件唤醒；
   - 弹簧轨道升级为阻尼谐振子闭合解析解（$O(1)$ 任意步长精确求值）；
   - `scroll_y` 升级为 `Double` 并支持 `virtual_list` 动态行高锚点稳定与普通 `scroll_view` 离屏测量延迟。
3. **三端解耦推进与免 C 工具链 Dev Host**：
   - Phase 7A 收口 Linux X11 剪贴板/XIM 与根 `moon.mod` `preferred_target = "native"`；
   - Phase 7B 发布预编译 `kaguya-dev-host` 二进制，消除开发者与 Agent 本地配置 MSVC/C 工具链门槛；
   - Phase 7C 独立交付 macOS 原生后端（单 `.m` 封装 `NSWindow` + `CAMetalLayer` Uber-Quad MSL + `CADisplayLink` 120Hz + CoreText + `NSTextInputClient` + 剪贴板），不阻塞 Windows/Linux 主线。
4. **Pay-for-what-you-use 系统外壳与可选拓展边界**：
   - 原生菜单、托盘、文件对话框、系统通知、全局快捷键与增量更新器统一收敛至独立可选包 `packages/platform_shell`（未导入 Release 增量 `0B`）；
   - OS 原生无障碍提供者优先通过可选 C ABI 对接 `accesskit_c`（或最小平台提供者桥接）；
   - 混合 WebView 严格隔离为独立可选包 `packages/ui_webview`（首次创建节点才懒加载 WebView2 / WKWebView / WebKitGTK），严禁进入 `engine_core`。
