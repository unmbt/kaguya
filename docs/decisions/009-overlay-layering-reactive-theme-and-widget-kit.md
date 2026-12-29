# ADR-009：离流浮层与 Z-Index 分层、响应式 Theme 与核心桌面组件库（Phase 5）

- **状态**：`Implemented`
- **日期**：2026-12-29
- **关联需求**：`REQ-KGY-LAYOUT-01`、`REQ-KGY-THEME-01`、`REQ-KGY-WIDGET-01`

---

## 1. 背景与问题

截至 Phase 4，Kaguya 已具备双模式热重载、`V8Buffer` 单源协议、$O(\Delta)$ SoA 保留式引擎、GPU 2D Uber-Quad 与 Agent-Native 自动化 / 可选 `ui_mcp` 运行时，但在构建真实桌面应用时存在三处核心缺口：

1. **缺乏离流定位与分层叠放**：`LayoutStyle` 仅支持常规流内 Flexbox/Grid，缺少 `PositionMode::Absolute` / `Fixed`、`inset(top/right/bottom/left)` 与 `z_index` 分层绘制/命中测试；无法正确实现下拉菜单（`select`）、弹窗（`modal`）、气泡与悬浮层。
2. **主题颜色为静态常量**：`ui_dsl` 仅有静态浅色 Token 函数，无法通过响应式 Context 在运行期 $O(\Delta)$ 无重排切换浅色 / 深色 / 自定义主题。
3. **内置组件库过薄**：`packages/ui_widgets` 仅有 `button`、`text_input`、`text_area`、`scroll_view`、`virtual_list` 五个控件，缺少桌面应用高频交互控件（复选框、物理弹簧开关、单选组、滑块、进度条、标签页、折叠面板、下拉选择器、模态弹窗、卡片/徽章/分割线）。

---

## 2. 架构决策

### 2.1 离流定位与全局 Z-Layer 叠放（`ui_protocol` + `engine_core`）

- 在 `ui_protocol` 新增 `PositionMode::{Relative, Absolute, Fixed}`、`LAYOUT_MASK_POSITION`、`LAYOUT_MASK_INSET`、`LAYOUT_MASK_Z_INDEX`、`KEY_SPACE` 与 `Transform2D::translate`，并补齐 9 个桌面语义角色（`RadioButton`、`RadioGroup`、`Slider`、`ProgressBar`、`Tab`、`TabList`、`ComboBox`、`Menu`、`MenuItem`）。
- **布局隔离**：`collect_flow_children` 过滤 `Absolute`/`Fixed` 子节点，确保离流浮层绝不撑大父容器固有尺寸；父盒确定后再通过 `layout_overlay_children` 解析 `Absolute`（相对父容器盒）与 `Fixed`（相对视口 `(0, 0, viewport_w, viewport_h)`）几何。
- **绘制与命中镜像对称**：`raster.mbt` 在常规 `z == 0` 遍历期间零额外开销直出，仅当节点显式 `z_index > 0` 时将其延迟入栈并按 `(z_index, order)` 稳定升序绘制；`hittest.mbt` 按严格逆序 `(z_index DESC, order DESC)` 优先命中高层浮层，`PositionMode::Fixed` 忽略祖先滚动偏移（含 `slot_screen_rect`），且非 `Scroll` 容器允许溢出父盒的 `Absolute` 子节点（如下拉菜单）正常接收点击。

### 2.2 $O(\Delta)$ 响应式主题系统（`packages/ui_dsl/theme.mbt`）

- 提供值语义 `ThemeTokens`（内置 `ThemeTokens::light()` / `ThemeTokens::dark()`）与基于 `@ui_reactive.Context` 的 `provide_theme(theme_signal, render)`、`use_theme()`（响应式追踪读）与 `use_theme_peek()`（静态非追踪读，保持零 `UntrackedRead` 告警）。
- 提供细粒度样式绑定原语 `bind_visual_style` / `bind_text_style` / `bind_layout_style` / `bind_transform`；并在 `ui_dsl::show` / `for_each` 中捕获并透传主题 Context，确保延迟挂载的 Modal/Dropdown/TabPanel 自动继承当前主题。
- 切换浅色/深色主题时仅派发 `SetVisualStyle` / `SetTextStyle`（纯绘制脏位），满足 `nodes_laid_out == 0` 的 $O(\Delta)$ 硬预算。

### 2.3 双端纯 MoonBit 核心桌面组件库（`packages/ui_widgets`）

- 在保持 100% 纯 MoonBit 全目标（`native` / `js` / `wasm` / `wasm-gc`）前提下，拆分为内聚文件 `controls.mbt` 与 `overlays.mbt`，全部内置响应式主题、键盘导航、完整 `SetSemantics` 与 `AutomationDispatcher` 语义动作支持：
  - `card`、`badge`、`divider`
  - `checkbox`（`CheckBox`，Click / Space / Enter）
  - `switch_toggle`（`Switch`，120Hz 渲染线程物理弹簧滑块 + Click / Space / Enter）
  - `radio_group`（`RadioGroup` / `RadioButton`，Click / 方向键）
  - `slider`（`Slider`，Click / Drag / Arrow / Home / End + `A11yAction::SetValue`）
  - `progress_bar`（`ProgressBar`）
  - `tabs`（`TabList` / `Tab` + `show` 面板，Click / 左右键）
  - `accordion`（`A11Y_STATE_EXPANDED` + `Expand`/`Collapse`）
  - `select`（`ComboBox` + `Absolute` `z_index=200` `Menu`/`MenuItem` + `Expand`/`Collapse`/`Escape`）
  - `modal`（`Fixed` `z_index=500` 全屏遮罩 + `Dialog` 卡片拦截底层点击 + `Escape`）

---

## 3. 验收证据

- 全目标零告警校验：`moon check --deny-warn --target all`
- 协议往返：`packages/ui_protocol/codec_test.mbt` 覆盖 `PositionMode::Absolute` + `inset` + `z_index`
- 引擎浮层：`packages/engine_core/overlay_test.mbt` 验证离流尺寸隔离、视口固定定位、`z_index` 绘制像素与跨兄弟命中拦截
- 双端组件：`packages/ui_widgets/controls_test.mbt` 在 Native / JS / Wasm-GC 全目标验证全套控件与主题切换
- 端到端 Showcase：`phase5_test.mbt` + `packages/demo_apps/showcase.mbt` + `cmd/kaguya_headless --demo showcase` 验证浅/深色切换 `nodes_laid_out == 0`、弹簧开关收敛、滑块 `SetValue`、下拉菜单跨层点击与模态遮罩事件拦截。
