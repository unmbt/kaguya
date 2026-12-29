# Kaguya Agent Skill (`kaguya_ctl` & Dev MCP v0.2)

Build, audit, and operate `unmbt/kaguya` MoonBit GUI applications with zero-drift semantics:
monotonic `@eN` references (tombstoned on unmount), 2-space hierarchy indentation, `[redacted]`
secret fields, two-phase destructive confirmation, CSPRNG tiered IPC session tokens, and
unified Dev MCP / `kaguya_ctl` automation.

## Architecture Rules (Non-Negotiable)
1. **Run-once Components**: Component functions run once on mount. NEVER read `sig.get()` bare at the top level of a component; wrap dynamic UI in `text_dyn(fn() { ... })`, `show(fn() { ... }, ...)`, `for_each(...)`, or `Style::of([bg_dyn(...)])`.
2. **Dual-Target Isolation**: Pure packages (`ui_reactive`, `ui_protocol`, `ui_dsl`, `ui_widgets`, `engine_core`, `ui_svg`, `ui_lottie`, `ui_mcp`, `platform_shell`, `ui_webview`) must pass `moon check --deny-warn --target all` with zero Native FFI or V8 imports.
3. **Release Zero Bloat**: Never import `dev_host_v8` or `unmbt/v8` into Release targets. Optional packages (`ui_mcp`, `ui_svg`, `ui_lottie`, `platform_shell`, `ui_webview`) link at `0B` delta when unused.
4. **Native Optional Params & `Style::of`**: Pass `bg=color`, `test_id="id"`, `style=Style::of([...])` directly (never wrap in `Some(...)`).
5. **Render-Thread Animations**: Drive transitions via `animate=Transition::spring_duration(...)` / `theme_transition()`; never animate by calling `sig.set` on a timer.
6. **Headless-First Verification**: Verify logic and layout deterministically via `HeadlessApp` + `AutomationDispatcher` before visual PNG checks.

## Build Loop (Coding Agent Workflow)
1. Discover & bind live `kaguya_dev` instance (never guesses across >= 2 instances):
   `kaguya_ctl list`
   `kaguya_ctl use <instance_id|pid>`
2. Inspect compact semantic tree (`@eN [role] "label" key=<test_id>`):
   `kaguya_ctl snapshot -i`
3. Act with automatic Post-Settle receipt (diff + Live Region announcements + `pending_tasks`):
   `kaguya_ctl fill @e1 "测试中文" --ime --settle`
   `kaguya_ctl press @e2 --settle`
   `kaguya_ctl act @e3 scroll_to_index --index 5000 --settle`
4. Diagnose compiler, HMR, and reactive errors (`UntrackedRead`, `DisposedMemoRead`):
   `kaguya_ctl diagnostics`
   `kaguya_ctl errors`
   `kaguya_ctl hmr-wait`
5. Audit layout & WCAG contrast automatically (text clipping, 0px collapse, overlay occlusion, contrast):
   `kaguya_ctl audit`
6. Trace causal frame commits (`file.mbt:line -> effects -> layout/glyphs`) and Signal state:
   `kaguya_ctl trace --limit 10`
   `kaguya_ctl state --component TodoApp`
7. Capture PNGs, animation keyframe strips, or export a deterministic `*_wbtest.mbt`:
   `kaguya_ctl screenshot check.png`
   `kaguya_ctl strip anim.png --deltas 0,32,64,128`
   `kaguya_ctl export-wbtest --name todo_flow --mount "todo_app()"`
8. Connect any MCP coding client directly to the Dev MCP Server over stdio:
   `kaguya_ctl mcp-stdio`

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
- `@eN` refs are monotonic and bound to `(NodeId, Generation)`; unmounted refs enter tombstones and return `STALE_REF`.
- Sensitive fields (`text_input(secret=true)`) always emit `value="[redacted]"` across snapshots and A11y bridges.
- Destructive buttons (`button(..., destructive=true)`) and destructive Tier 1 MCP tools return `CONFIRM_REQUIRED` with a short-lived one-time `confirm_token`; never bypass user confirmation.
- Local IPC enforces CSPRNG tiered session tokens (`readonly_token` / `control_token`) stored in user-private `0600`/DACL registry files.
