# Kaguya Agent Skill (`kaguya_ctl` & Dev MCP v0.2)

Build, audit, and operate `unmbt/kaguya` MoonBit GUI applications with zero-drift semantics:
monotonic `@eN` references (tombstoned on unmount), 2-space hierarchy indentation, `[redacted]`
secret fields, two-phase destructive confirmation, CSPRNG tiered IPC session tokens,
Source-Filtered Undo (`AgentActionJournal`), and unified 13-tool Dev MCP / `kaguya` CLI automation.

> **Companion Resources**:
> - UI & Motion Design System Skill: `skills/kaguya-design/SKILL.md`
> - Exact `.mbti` API Reference for LLMs: `docs/llms.txt` & `docs/llms-full.txt`
> - Verified Golden UI Recipes (0 `audit_layout` defects): `examples/recipes/`

## Architecture Rules (Non-Negotiable)
1. **Run-once Components**: Component functions run once on mount. NEVER read `sig.get()` bare at the top level of a component; wrap dynamic UI in `text_dyn(fn() { ... })`, `show(fn() { ... }, ...)`, `for_each(...)`, or `Style::of([bg_dyn(...)])`. Catch violations early with `kaguya vet`.
2. **Dual-Target Isolation**: Pure packages (`ui_reactive`, `ui_protocol`, `ui_dsl`, `ui_base`, `ui_widgets`, `ui_table`, `ui_markdown`, `ui_editor`, `ui_dynamic`, `engine_core`, `ui_svg`, `ui_lottie`, `ui_mcp`, `ui_mcp/widgets`, `platform_shell`, `ui_webview`) must pass `moon check --deny-warn --target all` with zero Native FFI or V8 imports.
3. **Release Zero Bloat**: Never import `dev_host_v8` or `unmbt/v8` into Release targets. Optional packages (`ui_mcp`, `ui_mcp/widgets`, `ui_table`, `ui_markdown`, `ui_editor`, `ui_dynamic`, `ui_svg`, `ui_lottie`, `platform_shell`, `ui_webview`) link at `0B` delta when unused.
4. **Native Optional Params & `Style::of`**: Pass `bg=color`, `test_id="id"`, `style=Style::of([...])` directly (never wrap in `Some(...)`).
5. **Render-Thread Animations**: Drive transitions via `animate=Transition::snappy()` / `Transition::smooth()` / `Transition::spring_duration(...)` / `theme_transition()`; never animate by calling `sig.set` on a timer.
6. **Headless-First Verification**: Verify logic and layout deterministically via `HeadlessApp` + `AutomationDispatcher` before visual PNG checks.

## Build Loop (Coding Agent Workflow)
1. Discover & bind live `kaguya_dev` instance (never guesses across >= 2 instances):
   `kaguya_ctl list`
   `kaguya_ctl use <instance_id|pid>`
2. Inspect compact semantic tree (`@eN [role] "label" key=<test_id>`), with optional subtree pruning:
   `kaguya_ctl snapshot -i`
   `kaguya_ctl snapshot --scope @e3 --depth 2`
3. Act with automatic Post-Settle receipt (diff + Live Region announcements + `pending_tasks`):
   `kaguya_ctl fill @e1 "测试中文" --ime --settle`
   `kaguya_ctl press @e2 --settle`
   `kaguya_ctl act @e3 scroll_to_index --index 5000 --settle`
4. Static lint & runtime diagnostics (`KGY001..KGY004`, `UntrackedRead`, `DisposedDepended`):
   `kaguya vet`
   `kaguya_ctl diagnostics`
   `kaguya_ctl errors`
   `kaguya_ctl hmr-wait`
5. Audit layout & WCAG contrast automatically (text clipping, 0px collapse, overlay occlusion, contrast + `fix_hint`):
   `kaguya_ctl audit`
6. Trace causal frame commits (`file.mbt:line -> effects -> layout/glyphs`) and Signal state:
   `kaguya_ctl trace --limit 10`
   `kaguya_ctl state --component TodoApp`
7. Capture PNGs, animation keyframe strips, or export a deterministic `*_wbtest.mbt`:
   `kaguya_ctl screenshot check.png`
   `kaguya_ctl strip anim.png --deltas 0,32,64,128`
   `kaguya_ctl export-wbtest --name todo_flow --mount "todo_app()"`
8. Connect any MCP coding client directly to the 13-tool Dev MCP Server over stdio:
   `kaguya_ctl mcp-stdio`
   - Tools: `dev_query_api`, `dev_vet_and_build`, `dev_get_diagnostics`, `dev_audit_layout`, `dev_matrix_audit`, `dev_diff_visual`, `dev_trace_reactivity`, `dev_capture_strip`, `dev_export_wbtest`, `dev_snapshot`, `dev_act`, `dev_state`, `dev_hmr_status`.

## Golden Recipes Index (`examples/recipes/`)
- `master_detail_settings` — Sidebar + settings form workspace
- `searchable_virtual_table` — Filterable/sortable 2D `@ui_table.virtual_table`
- `command_palette_panel` — `Cmd+K` filterable command launcher
- `tabbed_workspace` — Multi-tab `@ui_widgets.tabs` view
- `streaming_ai_chat_panel` — Streaming `@ui_markdown.streaming_markdown_view` + composer
- `form_wizard_with_toast` — Multi-step form wizard with progress bar & live toast
- `genui_dynamic_card` — Safe allow-listed `@ui_dynamic` Generative UI card
- `agent_governance_view` — Drop-in `@ui_mcp/widgets.agent_settings_panel`

## Verified Component, Scoped MCP & Safe Automation Pattern

```mbt
///|
fn skill_doc_safe_panel(mcp : @ui_mcp.Server) -> @ui_dsl.Node {
  let count = @ui_reactive.use_state("count", 0)
  let _ = @ui_mcp.use_mcp_tool(
    "reset_panel",
    server=mcp,
    destructive=true,
    impact="Resets counter to zero",
    fn(_args) {
      count.set(0)
      @ui_mcp.text("reset")
    },
  )
  @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.gap(8.0), @ui_dsl.pad(12.0)]),
    test_id="safe-panel",
    children=[
      @ui_dsl.text_dyn(fn() { "Count: \{count.get()}" }, size=16.0),
      @ui_widgets.button(
        "Reset All",
        variant=@ui_widgets.ButtonVariant::Danger,
        destructive=true,
        test_id="btn-reset",
        on_click=fn() { count.set(0) },
      ),
    ],
  )
}
```

## Safety & Operate Loop Rules
- Single-binary Release apps bootstrap via `@ui_mcp_native.handle_cli_or_run(...)` supporting `myapp mcp` and `--background` silent launch.
- Prefer Tier 1 domain tools (`use_mcp_tool`, `use_mcp_undoable_tool`), `use_mcp_resource`, and workflow `use_mcp_prompt` (`prompts/list`, `prompts/get`) over raw UI clicks.
- Reversible mutations use `use_mcp_undoable_tool` + `mcp_begin_batch`/`mcp_preview_batch`/`mcp_commit_batch`/`mcp_undo_last` for per-session Source-Filtered Undo.
- `@eN` refs are monotonic and bound to `(NodeId, Generation)`; unmounted refs enter tombstones and return `STALE_REF`.
- Sensitive fields (`text_input(secret=true)`) always emit `value="[redacted]"` across snapshots and A11y bridges.
- Destructive buttons (`button(..., destructive=true)`) and destructive Tier 1 MCP tools return `CONFIRM_REQUIRED` with a short-lived one-time `confirm_token`; never bypass user confirmation.
- Local IPC enforces CSPRNG tiered session tokens (`readonly_token` / `control_token`) stored in user-private `0600`/DACL registry files.
