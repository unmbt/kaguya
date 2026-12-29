# ADR-012：单调持久化 `@eN` 语义引用、作用域动态 MCP 与 Agent 安全护栏

- **状态**：`Implemented`
- **关联需求**：`REQ-KGY-AGENT-05`、`REQ-KGY-MCP-04`、`REQ-KGY-MCP-05`
- **日期**：2026-12-29

---

## 1. 背景与问题

Phase 4 已打通 `AutomationDispatcher`、`kaguya_ctl` 与可选 `packages/ui_mcp` 双角色运行时，但在生产级 AI 自动化与编码闭环下仍存在四项关键缺口：

1. **`@eN` 重编号移位误点风险**：`AutomationSession::snapshot` / `diff_with_current` 每次从 `1` 重新编号并覆写 `self.refs`，当上方动态插入控件后，Agent 依据旧记忆对 `@e3` 发起点击会静默命中相邻控件；且输出为单层扁平列表，丢失容器归属上下文。
2. **全局静态注册的工具无法匹配动态页面上下文**：`ui_mcp::Server::tool` 仅支持启动期静态注册，无法随路由、抽屉或模态弹窗动态挂载与回收，既浪费上下文 Token 又易诱导非法状态调用。
3. **虚拟列表屏外数据对 Agent 不可见**：`virtual_list` 在 100k 行下仅挂载视口内 `< 80` 个节点，Agent 无法获知总行数或一步定位屏外目标行。
4. **隐私泄露与间接 Prompt Injection 风险**：`TextInput` 当前明文输出密码/密钥值；高危按钮与业务工具缺乏两阶段确认；`local_ipc` 缺少会话级分级握手令牌。

---

## 2. 决策方向

1. **会话期单调 `@eN` 与树层级缩进**：
   - `AutomationSession` 维护单调递增 `next_ref_seq`、`(NodeId, Generation) -> @eN` 双向表与墓碑集：存活节点恒定保持同一 `@eN`，卸载后永不复用，命中墓碑即刻返回 `STALE_REF`；
   - 紧凑文本快照按语义树深度添加 2 空格缩进，并附带 `settle=true` 后的 Live Region 播报与 `pending_tasks` 计数。
2. **统一 `DevAutomationServer` 之上的 Dev MCP Server**：
   - 先在 `DevAutomationServer` / `kaguya_ctl` 扩展 `dev_get_diagnostics`、`dev_audit_layout`（文本裁剪、0 尺寸坍缩、浮层遮挡、对比度检测）、`dev_trace_reactivity`、`dev_capture_strip` 与 `dev_export_wbtest`，再复用 `ui_mcp` JSON-RPC 2.0 基础设施暴露为开发态 MCP Server；
   - 配套 Kaguya 专属 `AGENTS.md`、`skills/kaguya/SKILL.md`（与 `kaguya_ctl skill` 同源）、CI 代码块编译同步门禁及 `HeadlessApp` 假桌面副作用桩。
3. **绑定 `ReactiveScope` 的动态业务 MCP 工具与屏外可达性**：
   - 在 `ui_mcp` 提供 `use_mcp_tool` / `use_mcp_resource`、`unregister_tool` 与 `notifications/tools/list_changed` 推送，随 `on_cleanup` 自动注销；
   - 为 `virtual_list` / `scroll_view` 输出 `window=start..end total=N can_scroll_y=true` 元数据，扩充 `scroll_to_index` / `scroll_page` 与纯数据层 `on_agent_query` 回调。
4. **纵深安全护栏**：
   - `text_input(secret=true)` 在快照、AccessKit JSON 与日志中强制脱敏为 `value="[redacted]"`；
   - 高危 Tier 1 工具与 Tier 2 按钮支持 `destructive=true` 两阶段确认（UI 高亮确认态 + 短效一次性 `confirm_token`），阻断间接 Prompt Injection；
   - `local_ipc` 增加 CSPRNG 分级会话令牌（`readonly_token` / `control_token`）握手校验（明确其防御边界为防路径猜测/串连与统一 `127.0.0.1` HTTP 鉴权，高危副作用最终防线落在进程内 UI 确认）。
