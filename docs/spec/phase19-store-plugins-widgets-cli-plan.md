# Phase 19 实施计划：`ui_store` 插件与持久化、`ui_router` 路由完备化、高频桌面组件与 `kaguya add` CLI 工程化

> **文档定位**：面向新会话的直接可执行实施计划（承接已闭环的 Phase 0–18）。
>
> **前置基线**：
> - Phase 13–15（响应式内核与生命周期、`ui_store` / `ui_net` / `ui_storage` / `ui_query` / `ui_router`、`ui_image` / `ui_base` 浮层碰撞 / 16 个桌面组件 / `ui_form` / `ui_i18n` / `FileDrop` + RGBA 剪贴板 / `kaguya bundle`）均已闭环落地；
> - Phase 16–18（[phase16-gpu-effects-and-graphics-roadmap.md](phase16-gpu-effects-and-graphics-roadmap.md)：无边框窗口、`96B` Uber-Quad、离屏 Backdrop/Content/History 特效管线、`ui_shader` 与 `ui_gpu`）均已闭环落地。
>
> **不可变架构红线**：
> 1. **Release 零膨胀**：所有新增可选包（如 `packages/ui_store_persist`）未引入时 Release 体积增量严格 `0B`；`packages/ui_store` 本身严禁反向依赖 `ui_storage` 或 `engine_core`。
> 2. **双端纯 MoonBit**：`ui_store`、`ui_store_persist`、`ui_widgets`、`ui_base` 必须保持 100% 纯 MoonBit 零 C FFI，通过 `moon check --deny-warn --target all` 与 `moon test --target all`。
> 3. **向后兼容**：现有 `define_store("id", fn() { ... })`、`store_action`、`store_undoable_action` 调用签名零破坏。

---

## 模块一：`ui_store` Pinia 风格插件体系与持久化插件生态

### 1.1 现状诊断（`packages/ui_store/store.mbt`）
当前 `ui_store` 仅有 `set_store_action_observer` 与 `set_store_undo_hook` 两个全局单槽回调，**尚未支持多插件扩展体系**，缺少：
- 多插件注册管线（全局插件 + 单 Store 插件）；
- Store 生命周期钩子（初始化完成、状态变更、Action 前后置拦截、重置/销毁）；
- 面向无运行时反射静态语言（MoonBit）的声明式状态快照协议（`serialize` / `hydrate` / `paths` 过滤）；
- 开箱即用的持久化驱动（Preferences 原子 JSON、独立 JSON 文件、系统 Keychain、SQLite）。

### 1.2 核心架构设计（纯 MoonBit、无反射、零耦合）

因为 MoonBit 没有 JS 的 `Proxy` / `Object.keys` 运行时反射，插件不能靠遍历 JS 对象偷取状态。采用 **`StoreContext` 显式字段注册 + JSON 快照总线**，既保持强类型安全，又让插件作者用极简代码就能读写任意 Store：

#### A. 升级 `packages/ui_store`（仅增加 `moonbitlang/core/json` 依赖，零存储耦合）

1. **`StoreContext` 与声明式字段注册**（在 `define_store` 的 `setup` 内调用，完全兼容现有无参 `setup : () -> T`）：
   ```mbt nocheck
   /// 在 `define_store` 的 `setup` 内部调用：创建带 HMR 保活的 Signal，
   /// 同时向当前 Store 注册类型擦除后的 JSON 序列化/反序列化桥，供持久化/DevTools 插件消费。
   pub fn[T : Eq + @json.ToJson + @json.FromJson] use_store_field(
     key : String,
     initial : T,
   ) -> @ui_reactive.Signal[T]

   /// 整块状态快照注册（适合单个大结构体 `Signal[AppState]` 的 Store）
   pub fn register_store_snapshot(
     serialize~ : () -> @json.Json,
     hydrate~ : (@json.Json) -> Bool,
   ) -> Unit

   /// 给当前 Store 附加插件元数据（对齐 Pinia `persist: { key, paths, version }`）
   pub fn set_store_meta(key : String, value : String) -> Unit
   ```

2. **`StorePluginContext`（暴露给插件作者的统一操作句柄）**：
   ```mbt nocheck
   pub struct StorePluginContext {
     store_id : String
     /// 读取完整状态快照（JSON Object，按注册字段名组织；支持 paths 白名单过滤）
     snapshot : (Array[String]?) -> @json.Json
     /// 将外部 JSON 快照批量写回 Store 字段（在单个 batch 内完成，支持 paths 过滤）
     hydrate : (@json.Json, Array[String]?) -> Bool
     /// 订阅状态变更（由 use_store_field 的 use_watch 驱动，回调运行在 detached Scope 内）
     on_state_change : ((String, @json.Json) -> Unit) -> Unit
     /// 读取 Store 元数据配置
     get_meta : (String) -> String?
     /// 注册销毁回调（随 Store reset / dispose 触发）
     on_dispose : (() -> Unit) -> Unit
   }
   ```

3. **`StorePlugin` 扩展点契约**：
   ```mbt nocheck
   pub(all) struct StorePlugin {
     name : String
     /// Store 首次实例化并完成 setup 后触发（在 detached ReactiveScope 内执行，
     /// 可立即 hydrate 恢复状态，并注册 on_state_change 监听）
     on_init : (StorePluginContext) -> Unit
     /// Action 执行前钩子
     on_before_action : ((StoreActionEvent, StorePluginContext) -> Unit)?
     /// Action 执行后钩子
     on_after_action : ((StoreActionEvent, StorePluginContext) -> Unit)?
     /// Store reset 时触发
     on_reset : ((StorePluginContext) -> Unit)?
   }

   /// 注册全局插件（对所有后续初始化的 Store 生效）
   pub fn register_store_plugin(plugin : StorePlugin) -> Unit
   pub fn clear_store_plugins() -> Unit

   /// 单 Store 局部插件（向后兼容新增可选参数）
   pub fn[T] define_store(
     id : String,
     plugins? : Array[StorePlugin],
     setup : () -> T,
   ) -> StoreDefinition[T]
   ```

4. **`ui_store` 内置零依赖通用插件**：
   - `logger_plugin(on_log~ : (String) -> Unit)`：记录 Store 初始化、Action 触发与状态变更日志；
   - `time_travel_plugin(max_snapshots~ : Int32 = 50)`：基于 `snapshot` / `hydrate` 实现通用快照历史回退/重做（`undo()` / `redo()`）。

#### B. 新增可选持久化插件包 `packages/ui_store_persist`（连接 `ui_store` + `ui_storage`，未引入 `0B`）

1. **自定义持久化驱动协议（让插件作者 10 行代码实现任意存储介质）**：
   ```mbt nocheck
   pub(all) struct PersistDriver {
     name : String
     read : (String) -> String?
     write : (String, String) -> Bool
     remove : (String) -> Bool
   }

   pub(all) struct PersistOptions {
     /// 存储键前缀/覆盖键，默认 `"store:<id>"`
     key : String?
     /// 字段白名单（None 表示持久化全部注册字段；支持将 token 存 Keychain、普通配置存 JSON）
     paths : Array[String]?
     /// Schema 版本号（默认 1）
     version : Int32
     /// 版本迁移函数：(old_version, old_json) -> migrated_json
     migrate : ((Int32, @json.Json) -> @json.Json)?
     /// 自定义序列化/反序列化钩子
     serializer : ((@json.Json) -> String)?
     deserializer : ((String) -> @json.Json?)?
     /// 仅对显式声明 `set_store_meta("persist", "true")` 的 Store 生效（全局注册时防误存）
     opt_in_only : Bool
   }

   /// 核心工厂：任何自定义 PersistDriver 都可直接转为 StorePlugin
   pub fn create_persist_plugin(
     driver : PersistDriver,
     options? : PersistOptions,
   ) -> @ui_store.StorePlugin
   ```

2. **内置 4 个开箱即用持久化插件（全部自动兼容 Dev V8 / Release Native / Headless Mock）**：
   - **`preferences_persist_plugin(options?)`**：基于 `@ui_storage.pref_get/set/remove`（Release 态走三端标准应用目录原子 JSON 落盘，测试态走 `MockStorageBackend`）；
   - **`json_file_persist_plugin(path~, options?)`**：读写独立人类可读 JSON 文件（适合桌面工作区配置 `workspace.json`）；
   - **`secure_persist_plugin(service~, options?)`**：基于 `@ui_storage.secure_get/set/delete`（Windows Credential Manager / macOS Keychain / Linux libsecret），推荐配合 `paths=["access_token", "refresh_token"]` 与 JSON 插件混用；
   - **`sqlite_persist_plugin(table~ = "kaguya_store_kv", options?)`**：基于 `@ui_storage.db_exec` / `@ui_storage.db_query` 自动建表 `CREATE TABLE IF NOT EXISTS ... (store_key TEXT PRIMARY KEY, version INTEGER, payload TEXT)` 并按行持久化，写入时可选触发 `tables_affected=[table]` 联动 `ui_query` 缓存刷新。

3. **文件与验证清单**：
   - 修改：[packages/ui_store/moon.pkg](file:///d:/project/moonbit/unmbt/kaguya/packages/ui_store/moon.pkg)、[packages/ui_store/store.mbt](file:///d:/project/moonbit/unmbt/kaguya/packages/ui_store/store.mbt)、[packages/ui_store/store_test.mbt](file:///d:/project/moonbit/unmbt/kaguya/packages/ui_store/store_test.mbt)
   - 新增：`packages/ui_store_persist/moon.pkg`、`packages/ui_store_persist/persist.mbt`、`packages/ui_store_persist/persist_test.mbt`
   - 验收用例：
     - 自定义 `PersistDriver` 往返 hydrate + 修改自动落盘；
     - 同一 Store 同时挂载 `preferences_persist_plugin(paths=["theme"])` + `secure_persist_plugin(paths=["api_key"])` 实现敏感字段隔离持久化；
     - `version` 升级触发 `migrate(1, old_json)` 并回写新版本；
     - `sqlite_persist_plugin` 在 `MockStorageBackend` 下验证建表、读写 SQL 与 `db_exec` 日志；
     - `time_travel_plugin` 快照回退与重做。

---

## 模块二：补齐高频桌面组件（`packages/ui_widgets`）

> 目标：在现有 17 个基础控件 + Phase 15A 的 16 个控件基础上，补齐 **15+ 个**真实桌面生产力应用每天都会用到的缺失组件，达到 ~48 个开箱即用桌面控件（覆盖 95% 桌面业务，避免为了凑数造 Web 布局补丁）。

### 2.1 分组组件清单（新增 `packages/ui_widgets/desktop_widgets_extra.mbt`）

1. **桌面工作区骨架（5 个）**
   - `sidebar`：可折叠侧边导航栏（支持分组标题、图标/文字、当前激活态高亮、折叠窄栏模式）
   - `toolbar`：桌面顶部工具栏容器（左/中/右三段槽位 + 自动分隔线）
   - `status_bar`：VS Code / Linear 风格底部状态栏（固定 24–28px 高度、左右状态项、主题底色）
   - `menubar`：应用顶部菜单栏（组合 `dropdown_menu`，支持菜单组切换）
   - `steps`：向导/多步骤进度条（`Pending` / `Active` / `Done` / `Error` 四态，支持横向/纵向）

2. **信息展示（7 个）**
   - `avatar`：圆形/圆角头像（支持 `ui_image` 或纯文本首字母 fallback + 在线状态角标）
   - `empty_state`：空状态占位卡片（标题、描述、可选主操作按钮）
   - `stat_card`：数据指标卡（标题、数值 `() -> String` 细粒度动态更新、趋势涨跌徽章）
   - `descriptions`：键值对属性面板（桌面 Inspector / 详情抽屉高频刚需，支持多列网格）
   - `timeline`：时间轴列表（节点色点 + 连接线 + 时间戳 + 标题/描述）
   - `kbd`：键盘快捷键徽章（如 `Ctrl` + `K`，等宽/微边框桌面样式）
   - `tree_view`：开箱即用树形目录控件（基于 `@ui_base.headless_tree`，缩进 + 展开箭头 + 选中态）

3. **状态反馈与高阶输入（6 个）**
   - `alert`：内联提示/警告横幅（`Info` / `Success` / `Warning` / `Danger` + 可关闭按钮）
   - `spinner`：加载指示器（尺寸枚举 `Sm` / `Md` / `Lg` + 可选文案）
   - `result_view`：操作结果页（成功/失败/无权限/404 语义状态 + 副标题 + 操作按钮组）
   - `file_dropzone`：拖拽上传区（直接绑定 Phase 15B 的 `@ui_dsl.on_file_drop`，展示拖入文件列表 + 校验扩展名）
   - `color_picker`：紧凑桌面选色器（预设色板 + Hex 文本输入同步 `Signal[@ui_protocol.Color]`）
   - `pin_input`：分段验证码/OTP 输入框（支持 N 位 `Signal[String]`）

### 2.2 文件与验证清单
- 新增：`packages/ui_widgets/desktop_widgets_extra.mbt`、`packages/ui_widgets/desktop_widgets_extra_test.mbt`
- 约束：全部遵守 Run-Once（不裸读 `sig.get()`）、明暗双主题响应 `@ui_dsl.use_theme()`、`test_id?` 透传、纯 MoonBit 零 C FFI。

---

## 模块三：`kaguya add` CLI 工程化升级（真正 Copy-Owned 源码模板体系）

### 3.1 现状问题（[cmd/kaguya/main.mbt](file:///d:/project/moonbit/unmbt/kaguya/cmd/kaguya/main.mbt)）
1. 后增的 14 个模板仅是转发 `@ui_widgets.xxx(...)` 的 1 行薄包装，拉进 `src/ui/` 后开发者无法真正修改内部样式与布局；
2. 模板字符串全部堆在 `main.mbt` 单文件内，不可维护；
3. 缺少分类浏览、批量拉取、覆盖保护与组件依赖提示。

### 3.2 工程化改造方案

1. **拆分注册表模块（目录结构）**：
   - `cmd/kaguya/registry.mbt`：定义 `ComponentTemplate` 元数据结构与查询/列表 API：
     ```mbt nocheck
     struct ComponentTemplate {
       name : String
       category : String      // "layout" | "input" | "feedback" | "display" | "navigation" | "overlay"
       summary : String
       deps : Array[String]   // 依赖的其他 copy-owned 模板（如 alert_dialog 依赖 button/dialog）
       source : String        // 100% 合法、可编译、直接基于 ui_base + ui_dsl + ThemeTokens 的源码
     }
     ```
   - `cmd/kaguya/registry_layout.mbt`：工作区骨架与容器（`card`、`split_pane`、`sidebar`、`toolbar`、`status_bar`、`divider`、`scroll_view`）
   - `cmd/kaguya/registry_inputs.mbt`：交互输入（`button`、`switch`、`checkbox`、`radio_group`、`select`、`text_input`、`textarea`、`slider`、`combobox`、`tag_input`、`number_input`、`date_picker`、`file_dropzone`、`color_picker`、`pin_input`）
   - `cmd/kaguya/registry_display.mbt`：数据展示（`badge`、`kbd`、`avatar`、`empty_state`、`stat_card`、`descriptions`、`timeline`、`tree_view`、`skeleton`、`accordion`、`tabs`、`progress`）
   - `cmd/kaguya/registry_feedback.mbt`：反馈与浮层（`dialog`、`drawer`、`alert_dialog`、`popconfirm`、`command_palette`、`toast`、`tooltip`、`dropdown_menu`、`context_menu`、`alert`、`spinner`、`result_view`、`breadcrumb`、`pagination`、`segmented_control`、`steps`）
   - 总计 **~45 个高质量 Copy-Owned 模板**，彻底淘汰 1 行薄包装（全部基于 `@ui_base` + `@ui_dsl.Style::of` + `@ui_dsl.use_theme()`，让开发者拉到 `src/ui/` 后直接拥有 100% 样式控制权）。

2. **升级 `kaguya add` CLI 体验**：
   - `kaguya add --list`（或 `kaguya add list`）：按 `category` 分组打印全部可用模板名称与一句话说明；
   - `kaguya add button card sidebar status_bar`：支持单次批量拉取多个组件；
   - `kaguya add --all`：一键拉取全部模板到目标目录；
   - 自动解析 `deps`（例如 `kaguya add alert_dialog` 自动补拉缺失的 `button` 依赖，跳过已存在文件避免覆盖用户改过的代码）；
   - 默认防覆盖（目标文件已存在时跳过并提示，传 `--overwrite` / `-f` 强制覆盖）；
   - `kaguya add --json --list`：输出 JSON 清单，方便 AI Agent（如 `SKILL.md` 流程）精准检索可用组件。

3. **模板编译正确性自动门禁（防止字符串模板腐化）**：
   - 新增单测 `cmd/kaguya/registry_test.mbt`（或 `.mbtx` 校验脚本）：
     - 断言所有模板名称唯一、`deps` 指向有效模板、无循环依赖；
     - 断言每个模板都不含薄包装反模式（且符合 `kaguya vet` KGY001–KGY004 静态规则，直接用 `@hmr_injector.vet_source` 扫描每一个模板源码！）。

---

## 模块四：`packages/ui_router` 生产级完备化（修 Bug + 守卫 + Context + 桌面多标签增强）

### 4.1 现状盘点与实测缺口（核对 `packages/ui_router/router.mbt`）
现有 `ui_router` 已具备 ADT 强类型 `Router[R]`、HMR 历史栈保活、`before_each`、`RouteCodec`、`stack_outlet`、`nested_outlet`、`TabWorkspace`（`keep_alive` + LRU）及 MCP 辅助方法，但在真实桌面业务中存在 **6 项明确缺口/缺陷**：
1. **`stack_outlet` 退场动画 Bug（`router.mbt:259-266`）**：当前调用 `animate_exit` 后同帧同步立刻 `emit_remove_node` + `dispose()`，未接入 Phase 13 的延迟退场调度；另 `back()` / `forward()` 在守卫返回 `Redirect(r)` 时忽略了重定向目标 `r`。
2. **缺少组件内离开守卫与后置钩子**：无 `on_before_leave`（随组件 `ReactiveScope` 自动解绑，用于 `ui_form.is_dirty()` 未保存拦截）、无异步守卫 `before_each_async`、无 `after_each`（同步窗口标题/面包屑/埋点）。
3. **缺少 Context 透传与声明式导航原语**：缺少 `provide_router` / `use_router` 与自带高亮/无障碍 `A11Y_STATE_SELECTED` 的 `router_link`。
4. **缺少 URL 路径与 Query 解析辅助**：`RouteCodec` 需业务手写字符串切分，缺 `ParsedUrl`（`scheme` / `segments` / `query : Map[String, String]` / `fragment`）与 `match_path("/project/:id", path)`。
5. **`TabWorkspace` 桌面生产力缺口**：
   - 使用 `use_signal` 而非 `use_state`，Dev HMR 会重置打开的标签页；
   - 缺 `pin_tab` / `unpin_tab`（固定标签免于 LRU 淘汰）、`close_other_tabs`、`close_tabs_to_right`、`reorder_tab(from, to)`（联动 `SortableList`）、`set_tab_dirty` + `on_before_close` 关闭确认拦截；
   - `close_tab` 未同步修正 `lru_order` 索引偏移（关闭靠前标签后 `lru_order` 内旧下标会错位！）。
6. **历史栈持久化与路由元信息**：缺少历史栈上限裁剪（`max_history` 防内存无限增长）及与 `ui_store_persist` / `ui_storage` 的重启恢复衔接。

### 4.2 改造交付清单（`packages/ui_router`）
- **修复两个真实 Bug**：
  - `stack_outlet` 改走 Phase 13 延迟退场队列（在 `ui_dsl` 暴露 `schedule_exit_transition(node, scope, transition)` 供 `show` 与 `stack_outlet` 共用），确保 120Hz 退场动画播完再移除节点并 `dispose()`；
  - `back()` / `forward()` 遇到 `Redirect(resolved)` 时正确跳转到 `resolved`；
  - `TabWorkspace::close_tab` 正确重算 `lru_order` 索引，杜绝关闭标签后 LRU 错位淘汰。
- **补齐守卫与生命周期**：
  - `Router::after_each(fn(from, to))`；
  - `Router::before_leave(fn(from, to) -> Bool)`（自动绑定当前 `ReactiveScope::on_cleanup` 卸载解绑，一行对接 `ui_form.is_dirty()`）；
  - `Router::push_async` / `before_each_async`（飞行期间自动调用 `@ui_protocol.begin_async_task / end_async_task` 联动 `HeadlessApp --settle`）。
- **补齐 Context 与 `router_link`**：
  - `provide_router(router, fn() { ... })` / `use_router()`；
  - `router_link(router, to~, label~, active_style?, test_id?)`（自动响应 `is_active`、写入 `A11Y_STATE_SELECTED`）。
- **补齐 URL 解析与路径匹配工具（`packages/ui_router/url.mbt`）**：
  - `ParsedUrl::parse(raw : String)`（解析 `scheme://host/a/b?k=v#hash`）；
  - `match_route_pattern(pattern : String, segments : Array[String]) -> Map[String, String]?`（支持 `:param` 与 `*wildcard`）。
- **升级 `TabWorkspace[R]`**：
  - 接入 `use_state`（`"__kaguya_tabs__"`）支持 HMR 保活；
  - 新增 `TabEntry[R]` 元数据（`pinned : Bool`、`dirty : Bool`、`title : String`）与 `pin_tab`、`close_other_tabs`、`close_tabs_to_right`、`reorder_tab`、`set_tab_dirty`、`on_before_close`。

---

## 模块五：推进顺序与验收门禁（新会话执行 Checklist）

按以下 5 步串行执行，每步都保持绿灯：

1. **Step 1 — `ui_store` 插件内核 + `packages/ui_store_persist`**
   - 实现 `use_store_field` / `register_store_snapshot` / `set_store_meta` / `StorePlugin` / `register_store_plugin` / `logger_plugin` / `time_travel_plugin`；
   - 实现 `packages/ui_store_persist`（`PersistDriver`、`create_persist_plugin`、`preferences_persist_plugin`、`json_file_persist_plugin`、`secure_persist_plugin`、`sqlite_persist_plugin`）；
   - 补齐 `store_test.mbt` 与 `persist_test.mbt`。
2. **Step 2 — `packages/ui_router` 生产级完备化**
   - 修复 `stack_outlet` 退场延迟、`back`/`forward` 重定向与 `TabWorkspace::close_tab` LRU 索引 Bug；
   - 实现 `url.mbt`（`ParsedUrl` + `match_route_pattern`）、`before_leave` / `after_each` / `before_each_async`、`provide_router` / `use_router` / `router_link`，以及 `TabWorkspace` 的 HMR 保活、`pin`/`dirty`/`reorder`/`close_others`/`on_before_close`；
   - 补齐 `packages/ui_router/router_test.mbt`。
3. **Step 3 — `packages/ui_widgets` 15+ 高频桌面组件扩容**
   - 实现 `desktop_widgets_extra.mbt` 与 `desktop_widgets_extra_test.mbt`。
4. **Step 4 — `cmd/kaguya` 注册表拆分与 CLI 工程化**
   - 拆分 `registry.mbt` + 4 个分类文件（~45 个真正 Copy-Owned 模板）；
   - 升级 `cmd_add` 支持 `--list` / `--json` / 多组件批量拉取 / `--all` / 自动 `deps` 解析 / 防覆盖与 `--overwrite`；
   - 新增 `cmd/kaguya/registry_test.mbt` 用 `@hmr_injector.vet_source` 自动扫描全部模板零告警。
5. **Step 5 — 端到端验证与文档同步**
   - 新增 `phase19_test.mbt`（仅在根 `moon.pkg` `for "test"` 中引入，确保 Release `0B` 增量）；
   - 更新 `docs/README.md` 索引；
   - 最终必跑门禁：
     - `moon info && moon fmt`
     - `moon check --deny-warn --target all`
     - `moon test --target all`
     - `cd packages/dev_host_v8 && moon check --deny-warn --target native`
