# Kaguya (`unmbt/kaguya`) Project & Architecture Guide

This repository is **Kaguya**, a MoonBit declarative cross-platform GUI framework featuring **Dev `mbt-v8` component-level HMR + Release pure Native AOT static linking**.

## Six Non-Negotiable Architecture Invariants (`docs/sdd.md`)

1. **Release Zero Bloat**: Never import `packages/dev_host_v8`, `unmbt/v8`, `packages/hmr_injector`, or `packages/local_ipc` into root Release targets (`cmd/main`, `ui_*`, `engine_core`). Optional packages (`ui_mcp`, `ui_svg`, `ui_lottie`, `platform_shell`, `ui_webview`) must produce `0B` Release binary delta when unused.
2. **Single-Source Binary Protocol**: All Host/Guest commands live in `packages/ui_protocol`. Never duplicate wire encodings in JS or C.
3. **Single Flush Per Frame**: Guest batches commands in `V8Buffer` and flushes once per frame (or segmented transaction chunks via `__host_flush_chunk` + `__host_commit`); never call FFI per node property.
4. **100% Valid `.mbt` First-Class**: Never introduce proprietary template syntax or require preprocessors for Release builds. Keep `/// @component` markers in standard MoonBit doc comments.
5. **Render-Thread 120Hz Animations**: Drive animations via `engine_core` tracks (`Transition::spring_duration`, `theme_transition`, `animate_enter`); never animate by mutating `Signal` on timers.
6. **Headless-First Verification**: Verify layout, reactivity, animations, and automation deterministically via `HeadlessApp` + `AutomationDispatcher` before visual PNG checks.

## Reactive & UI DSL Rules

- **Run-once Components**: Component functions execute ONCE on mount. **Never** read `sig.get()` bare at the top level of a component function (Dev/Headless `ReactiveDiagnostic::UntrackedRead` will warn). Always wrap dynamic reads in:
  - `text_dyn(fn() { ... })`
  - `show(fn() { ... }, ...)` / `for_each(fn() { ... }, key=..., ...)`
  - `Style::of([bg_dyn(fn() { ... })])` / `bind_visual_style(...)`
  - Use `sig.peek()` or `@ui_reactive.untracked(fn() { ... })` only for intentional one-time reads.
- **Native Optional Params & `Style::of`**: Pass `bg=color`, `border_width=1.0`, `test_id="id"`, `style=Style::of([...])` directly — never wrap optional params in `Some(...)`.
- **`for_each` Stable Keys**: Always pass a stable business key (`key=fn(item) { item.id }`, never array index) so HMR state slots and LIS reordering remain stable.
- **Dual-Target Pure Packages**: Packages without `supported_targets = "native"` (`ui_reactive`, `ui_protocol`, `ui_dsl`, `ui_widgets`, `engine_core`, `ui_svg`, `ui_lottie`, `ui_mcp`, `platform_shell`, `ui_webview`) must stay 100% pure MoonBit with zero C FFI and pass `moon check --deny-warn --target all`.
- **Single-Threaded MoonBit GC**: Native C worker threads (`local_ipc`, `platform_window`, `ui_mcp/native`) may only push raw bytes into C queues and signal `kaguya_win_wake`; never touch MoonBit heap objects off the main thread.

## Verified Idiomatic Component Snippet

```mbt
///|
fn agents_doc_counter_card() -> @ui_dsl.Node {
  let count = @ui_reactive.use_state("count", 0)
  let card_style = @ui_dsl.Style::of([
    @ui_dsl.gap(8.0),
    @ui_dsl.pad(12.0),
    @ui_dsl.radius(8.0),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
  ])
  @ui_dsl.column(style=card_style, test_id="doc-counter", children=[
    @ui_dsl.text_dyn(fn() { "Count: \{count.get()}" }, size=16.0),
    @ui_widgets.button("Increment", test_id="doc-inc", on_click=fn() {
      count.update(fn(v) { v + 1 })
    }),
  ])
}
```

## Coding Conventions & Tooling

- Organize MoonBit code in block style separated by `///|`. Keep deprecated blocks in `deprecated.mbt`.
- Use `.mbtx` scripts (`moonx scripts/...`) for repository automation rather than ad-hoc shell/Python scripts.
- Use `moon ide` (`peek-def`, `outline`, `find-references`) for codebase navigation.
- Prefer `assert_eq` or `assert_true(val is Pattern(...))` for deterministic assertions; use `#derive(Debug)` + `debug_inspect` for snapshot tests (never `#derive(Show)` solely for debugging).
- Before finishing any change, run:
  1. `moon info && moon fmt` (and review `.mbti` diffs)
  2. `moon check --deny-warn --target all`
  3. `moon test --target all`
  4. `moonx scripts/check_docs_sync.mbtx` (when modifying public APIs, `AGENTS.md`, `SKILL.md`, or docs)
  5. For `packages/dev_host_v8` changes: `cd packages/dev_host_v8 && moon info && moon fmt && moon check --deny-warn --target native`
- See `skills/kaguya/SKILL.md` (synced with `kaguya_ctl skill`) for the Agent Build/Operate loop CLI and Dev MCP reference.
