<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/kaguya-dark-bg.jpeg" />
  <source media="(prefers-color-scheme: light)" srcset="./docs/assets/kaguya-light-bg.jpeg" />
  <img src="./docs/assets/kaguya-light-bg.jpeg" alt="Kaguya — MoonBit GUI Framework" width="100%" />
</picture>

<br />

<p>
  <strong>English</strong> &nbsp;|&nbsp; <a href="./README.zh.md">简体中文</a>
</p>

<p>
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/Status-Phase%200--9%20Implemented-10B981?style=flat-square" alt="Status: Phase 0-9 Implemented" /></a>
  <a href="https://www.moonbitlang.com/"><img src="https://img.shields.io/badge/Language-MoonBit%20Native%20%2B%20JS-7C3AED?style=flat-square" alt="MoonBit Native + JS" /></a>
  <a href="https://github.com/unmbt/mbt-v8"><img src="https://img.shields.io/badge/Dev%20HMR-mbt--v8%20(V8Buffer)-0EA5E9?style=flat-square" alt="Dev HMR: mbt-v8" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-10B981?style=flat-square" alt="License: MIT" /></a>
</p>

<p>
  <strong>Moonlit Radiance for Native UI.</strong><br />
  Write <strong>100% pure MoonBit</strong> once — enjoy <strong>sub-200ms state-preserving HMR</strong> via <code>mbt-v8</code> in Dev,<br />
  and ship a <strong>zero-V8, zero-serialization, pure Native AOT binary</strong> in Release.
</p>

<p>
  <a href="#-why-kaguya">Why Kaguya</a> &nbsp;·&nbsp;
  <a href="#-a-taste-of-pure-moonbit-ui">Code Taste</a> &nbsp;·&nbsp;
  <a href="#-dual-mode-architecture">Architecture</a> &nbsp;·&nbsp;
  <a href="#-ai-agent--vibe-coding-workflow">AI Agent &amp; Vibe Debugging</a> &nbsp;·&nbsp;
  <a href="#-package-topology">Packages</a> &nbsp;·&nbsp;
  <a href="#-roadmap">Roadmap</a> &nbsp;·&nbsp;
  <a href="./docs/README.md">SDD Docs</a>
</p>

</div>

---

## 🌙 Why Kaguya?

> **Kaguya (辉夜 / かぐや)** — inspired by *The Tale of the Bamboo Cutter* — evokes both **Moon (MoonBit)** and **Radiance (GPU-accelerated rendering)**.

Native GUI toolkits usually force a painful trade-off: **fast hot reload with a heavy runtime VM**, or **lean native binaries with slow edit-compile-relink loops that wipe your UI state**.

Because MoonBit compiles the **exact same codebase** to both **Native** and **JavaScript**, and [`unmbt/v8`](https://github.com/unmbt/mbt-v8) (`mbt-v8`) embeds V8 directly into MoonBit Native with zero-copy `V8Buffer` shared memory, Kaguya closes that gap completely:

| Pillar | What It Delivers |
| :--- | :--- |
| **⚡ Dual-Mode Host / Guest** | **Dev**: Persistent Native engine host + JS guest inside `mbt-v8` for instant component HMR.<br>**Release**: Guest statically links directly into Native AOT via `bridge_native.mbt` — **zero V8, zero serialization, zero bridge tax**. |
| **🧬 State-Preserving Component HMR** | Signals are externalized to a **Native Host State Store** keyed by `(ComponentInstancePath, SlotKey, TypeTag)`. Only components whose `BodyHash` changed are hot-swapped; focus, scroll offsets, and state survive intact, with Fast-Refresh **Error Overlays** and automatic **Silent Context Recycling** to cap V8 memory forever. |
| **🚀 Zero-Copy `V8Buffer` Command Stream** | Never pay per-node FFI or JSON costs. All Dev mutations serialize into a compact Little-Endian binary stream inside a shared `Uint8Array` (`V8Buffer`), flushed **once per frame** via `__host_flush(len)`. |
| **🎯 Run-Once $O(\Delta)$ Reactive Engine** | Components execute **once** on mount. Fine-grained `Signal` / `Memo` / `Effect` updates propagate into a **SoA flat Arena** with a **Dirty Bitmask** tree — clean subtrees are pruned completely, keeping steady-state frames **zero-allocation**. |
| **🌊 Decoupled 120Hz Render-Thread Springs** | Views declare target styles and spring physics (`Transition::spring(...)`); RK4 spring integration runs exclusively on the Native engine thread with velocity-preserving interruption — **zero callbacks into JS between frames**. |
| **🧪 Headless + Virtual Clock First-Class** | Run full layout, scripted input, spring physics, HMR swaps, tree dumps, and pixel-accurate **PNG snapshots** without opening an OS window — built for deterministic CI and AI Agent self-verification. |

---

## ✨ A Taste of Pure MoonBit UI

No custom template compiler. No broken LSP. No `Some(...)` boilerplate or Rust `Rc<RefCell<>>` ceremony.
MoonBit's native optional parameters, composable `Style::of([...])` bundles, `#derive(ToJson, @json.FromJson)` state persistence, and effortless closures make **100% valid `.mbt`** read like a purpose-built UI DSL (this exact block is type-checked by CI via `scripts/check_docs_sync.mbtx`):

```mbt nocheck
// @kaguya-doc-check

///|
/// @component
fn readme_doc_counter(title~ : String = "Counter") -> @ui_dsl.Node {
  let count = @ui_reactive.use_state("count", 0)
  let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
  let card = @ui_dsl.Style::of([
    @ui_dsl.gap(12.0),
    @ui_dsl.pad(16.0),
    @ui_dsl.radius(12.0),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
  ])

  @ui_dsl.column(style=card, test_id="readme-counter", children=[
    @ui_dsl.text(title, size=14.0, color=@ui_dsl.theme_text_muted()),
    // Fine-grained binding: only this text node updates when `count` changes —
    // `readme_doc_counter()` never re-runs!
    @ui_dsl.text_dyn(
      fn() { "\{count.get()} (x2 = \{doubled.get()})" },
      size=28.0,
      weight=@ui_protocol.FontWeight::Bold,
    ),
    @ui_dsl.row(gap=8.0, children=[
      @ui_widgets.button("-1", variant=@ui_widgets.ButtonVariant::Secondary, on_click=fn() {
        count.update(fn(n) { n - 1 })
      }),
      @ui_widgets.button("+1", variant=@ui_widgets.ButtonVariant::Primary, on_click=fn() {
        count.update(fn(n) { n + 1 })
      }),
    ]),
  ])
}
```

> **How Dev HMR stays boilerplate-free**: In **Release**, `moonc` compiles this file directly with zero preprocessors. In **Dev**, Kaguya's lightweight **line-preserving HMR injector** wraps `/// @component`, injects 1:1 `file:line` causal trace locations (`--trace`), and rewrites `use_signal(...)` / `use_state(...)` on a temporary build copy — preserving exact stack line numbers and 100% official MoonBit LSP support. Prebuilt `kaguya-dev-host` binaries are also supported via `.github/workflows/release_dev_host.yml` so JS HMR launches without a local C/MSVC toolchain.

---

## 🏛️ Dual-Mode Architecture

```text
╔══════════════════════════════════════════════════════════════════════════════╗
║                    Same Pure MoonBit Application Code                        ║
║              (ui_dsl / ui_widgets / ui_reactive / ui_protocol)               ║
╚══════════════════════════════════════╦═══════════════════════════════════════╝
                                       │
              ┌────────────────────────┴────────────────────────┐
              │                                                 │
              ▼                                                 ▼
┌───────────────────────────┐                     ┌───────────────────────────┐
│   Release Mode (Native)   │                     │     Dev Mode (JS HMR)     │
│ moon build --target native│                     │  moon build --target js   │
└─────────────┬─────────────┘                     └─────────────┬─────────────┘
              │                                                 │
              ▼                                                 ▼
┌───────────────────────────┐                     ┌───────────────────────────┐
│     bridge_native.mbt     │                     │       bridge_js.mbt       │
│  Direct inline calls      │                     │  Compact binary opcodes   │
│  Zero V8 · Zero Serde     │                     │  → Shared V8Buffer (4MiB) │
└─────────────┬─────────────┘                     └─────────────┬─────────────┘
              │                                                 │ 1x __host_flush(len)
              │                                                 ▼
              │                                   ┌───────────────────────────┐
              │                                   │   dev_host_v8 (mbt-v8)    │
              │                                   │ • Externalized SignalStore│
              │                                   │ • BodyHash Subtree Swap   │
              │                                   │ • Error Overlay & GC Guard│
              │                                   └─────────────┬─────────────┘
              │                                                 │ Decode batch
              └────────────────────────┬────────────────────────┘
                                       ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                     engine_core (Persistent Native Host)                     │
│  • SoA Flat NodeArena & Dirty Bitmask Pruning  • Flexbox / Grid Layout       │
│  • Native Text (Core Text / DirectWrite / Pango)  • 120Hz Spring Tracks      │
│  • Pluggable 2D/GPU Backend   • Headless Runner + Deterministic Virtual Clock│
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 🧩 Design DNA — Best-of-Breed Synthesis

Kaguya deliberately cherry-picks the single most battle-tested engineering strength from each inspiration while leaving their runtime baggage behind:

| Inspiration | What Kaguya Adopts | What Kaguya Leaves Behind |
| :--- | :--- | :--- |
| **MyGo (`ui` 1.0)** | Run-once view functions, fine-grained Signals, Dirty Bitmask $O(\Delta)$ frames, pay-for-what-you-use binaries | Verbose fluent builder chains caused by missing named/default arguments |
| **Rune (`anomalyco/rune`)** | Render-thread 120Hz spring tracks decoupled from view code, SoA flat Arena (zero-alloc steady frames), native Headless + Virtual Clock | Borrow-checker closure ergonomics (`Rc<RefCell<>>`, `clone!`) |
| **Flutter** | Three-tree separation (Declarative / Retained Element & State / Layout & Render) and "swap build logic, keep state" hot reload | Shipping a full VM runtime inside every production binary |
| **Vue & React** | Vue's fine-grained dependency tracking + React's composable functions, unidirectional flow, and Fast Refresh Error Boundaries | Full-tree VDOM diffing and mandatory custom template compilers |
| **MoonBit** | Native + JS dual targets, target-isolated files (`*_native.mbt` / `*_js.mbt`), named defaults, ADTs, clean closures | — |

---

## 🤖 AI Agent & Vibe Coding Workflow

Kaguya is designed from day one to be **AI-native** — both when coding agents build and debug your UI (**Vibe Coding**), and when released desktop apps collaborate with external agents.

### 1. Available Today (Phase 0–3 Built-In Loop)

Instead of guessing UI state from raw coordinates or slow manual rebuilds, coding agents can verify changes deterministically right inside MoonBit:

- **100% Standard `.mbt` + Strict Multi-Target Gates**: No custom template compiler means official MoonBit LSP diagnostics and `moon check --deny-warn --target all` catch type/target errors immediately.
- **Deterministic Headless Self-Verification (`HeadlessApp`)**: Drive UI without opening an OS window — inject `click_by_id`, `type_text`, `ime_preedit`/`ime_commit`, `press_key`, `scroll`, advance/converge springs via `advance()` / `settle()`, inspect the semantic tree (`a11y_tree()` / `diff_a11y_trees()`), dispatch semantic `A11yAction`s, and run pixel-level PNG assertions (`render_png_bytes()` + `diff_framebuffer()`).
- **Live GPU + V8 Subtree HMR**: Run `moonx scripts/kaguya_dev.mbtx` to watch `.mbt` edits, auto-inject HMR boundaries on a shadow copy, incrementally rebuild JS, and hot-swap changed components in V8 15.9 while preserving `HostStateStore` signals (rolling back safely to an Error Overlay on syntax/runtime errors).
- **Built-In Dev Inspector & Frame Capture**: Toggle the live overlay with `F12` (`Alt+Click` to pick nodes, 4-layer box model, dirty-bit heatmap, `snapshot_reactive_graph().to_dot()`), or export GPU/CPU framebuffers directly via `--capture-png <out.png>` and `--parity-check`.

```bash
# Fast AI-friendly verification loop (all targets + native/js tests + V8 HMR host)
moon fmt --check && moon check --deny-warn --target all
moon test --target native -v && moon test --target js -v
cd packages/dev_host_v8 && moon check --deny-warn --target native . && moon test --target native -v .
```

### 2. AI-Native Build & Operate Dual Loop (Phase 4 & Phase 9 Implemented)

Bypassing brittle OS accessibility APIs (AX / UIA / AT-SPI) and heavy browser protocols, **Phase 4 & Phase 9** ([ADR-008](./docs/decisions/008-agent-native-automation-and-optional-ui-mcp.md), [ADR-012](./docs/decisions/012-monotonic-semantic-refs-scoped-mcp-and-agent-security.md)) ship a complete **Build Loop + Operate Loop** on top of Kaguya's `SetSemantics` / `A11yTreeSnapshot` / `HostStateStore` foundation:

- **Build Loop (Dev IPC, Dev MCP Server & `kaguya_ctl` CLI)**:
  - **Headless batch self-check (`cmd/kaguya_headless`) & Mock Desktop Stubs**: `--tree`, `--snap <out.png>`, `--strip <out.png>` (horizontal animation filmstrip), `--script <steps.json>`, plus `HeadlessApp::desktop_mocks()` (clipboard, preset file dialogs, notifications, external URLs, multi-window focus).
  - **Unified Dev MCP Server & `kaguya_ctl`** (`packages/dev_host_v8`): Connect any MCP client via `kaguya_ctl mcp-stdio` or invoke short CLI commands over CSPRNG-authenticated local JSONL IPC (`.unmbt/kaguya/` — **0 bytes linked into Release**). Uses **monotonic `@eN` refs** (tombstoned on unmount -> `STALE_REF`), 2-space hierarchy indentation, `[redacted]` secret fields, and Post-Settle receipts (`diff`, `live_announcements`, `pending_tasks`):

```bash
kaguya_ctl list                                       # Discover running kaguya_dev instances
kaguya_ctl snapshot -i                                # Monotonic @eN tree with hierarchy & list window metadata
kaguya_ctl fill @e1 "Buy milk" --ime --settle         # IME input + idle settle + +/-/= diff & Live Region receipt
kaguya_ctl press @e2 --settle                         # Click button (destructive=true returns CONFIRM_REQUIRED + token)
kaguya_ctl diagnostics                                # Compiler, HMR, ErrorOverlay & ReactiveDiagnostic (UntrackedRead)
kaguya_ctl audit                                      # Auto-detect text clipping, 0px collapse, occlusion & WCAG contrast
kaguya_ctl trace --limit 10                           # Causal frame log (file.mbt:line -> effects -> layout/glyphs)
kaguya_ctl strip anim.png --deltas 0,32,64,128        # Deterministic virtual-clock animation keyframe strip
kaguya_ctl export-wbtest --name flow                  # Export session as compilable *_wbtest.mbt regression test
kaguya_ctl mcp-stdio                                  # Expose unified Dev MCP Server to Claude/Cursor/Antigravity
```

- **Operate Loop (Release Optional `packages/ui_mcp` + `packages/ui_mcp/native`, runnable example in [`cmd/mcp_todo_window`](./cmd/mcp_todo_window/main.mbt))**:
  - **Single-binary dual role & CSPRNG tiered tokens**: The same Native Release binary runs either as the desktop GUI or as a thin `mcp_todo_window --mcp-stdio` proxy (zero window, zero GPU, zero `stdout` pollution), authenticated with OS CSPRNG `readonly_token` / `control_token` stored in `0600`/DACL registry files.
  - **ReactiveScope-bound dynamic tools & two-phase safety**: `use_mcp_tool` / `use_mcp_resource` automatically register when a route/modal mounts and unregister on `on_cleanup` (broadcasting `notifications/tools/list_changed`); high-risk Tier 1 tools and Tier 2 `button(..., destructive=true)` enforce two-phase `CONFIRM_REQUIRED` + one-time `confirm_token` with UI highlight.
  - **Offscreen virtual list reachability**: `virtual_list` exposes `window=start..end total=N can_scroll_y=true` and handles `scroll_to_index`, `scroll_page`, and `on_agent_query`.
  - **Docs-sync CI & Skill**: [AGENTS.md](./AGENTS.md) and [skills/kaguya/SKILL.md](./skills/kaguya/SKILL.md) (synced with `kaguya_ctl skill`) are continuously verified by `moonx scripts/check_docs_sync.mbtx` in CI.

```mbt nocheck
// Full runnable example: cmd/mcp_todo_window/main.mbt
// 1) Launch GUI: moon run --target native cmd/mcp_todo_window -- --instance work
// 2) MCP stdio proxy (connect live GUI or --headless):
//    moon run --target native cmd/mcp_todo_window -- --mcp-stdio --instance work
let mcp = @ui_mcp.Server::new(app_id="kaguya-todo", name="kaguya-todo", version="0.1.0")
if @ui_mcp_native.maybe_run_stdio_proxy(mcp) {
  return
}
let items = @kaguya.use_signal(initial_todos())
mcp.tool("add_todo", description="Add a todo item", schema=..., (args) => {
  items.update(fn(list) { push_todo(list, args.require_string("title")) })
  @ui_mcp.text("Added")
})
mcp.resource("todo://list", description="Current todo items", fn() { encode_todos(items.peek()) })
let _ = mcp.watch_resource("todo://list", fn() { ignore(items.get()) })
mcp.enable_ui_tools(mode=@ui_mcp.UiToolMode::ReadOnly)
@ui_mcp_native.run_window_with_mcp(app=fn() { todo_view(items) }, mcp~)
```

---

## 📦 Package Topology

Kaguya enforces a strict 5-layer unidirectional dependency graph so dual-target UI packages stay 100% pure MoonBit and Release builds link zero V8 code:

| Layer | Package | Targets | Responsibility |
| :---: | :--- | :--- | :--- |
| **L1** | `packages/ui_reactive` | `native` + `js` | `Signal[T]`, `Memo[T]`, `Effect`, glitch-free Batch Scheduler, `ReactiveScope`, dual-target `store_native.mbt` / `store_js.mbt` |
| **L2** | `packages/ui_protocol` | `native` + `js` | Single-source-of-truth `Opcode`, `Style` enums, Little-Endian binary Command Buffer codec, Event frames, `bridge_native.mbt` / `bridge_js.mbt` |
| **L3** | `packages/ui_dsl` & `packages/ui_widgets` | `native` + `js` | Declarative primitives (`column`, `row`, `grid`, `group`, `text`, `text_dyn`, `show`, `for_each`, `component`, `with_semantics`), Theme tokens, standard widgets (`button`, `text_input`, `text_area`, `scroll_view`, `virtual_list`) |
| **L4** | `packages/engine_core` & `packages/platform_window` | `native` only | SoA `NodeArena`, Dirty Bitmask & tight relayout boundaries, Flexbox/Grid, native text/IME, 120Hz springs, Uber-Quad GPU 2D (DXGI Flip Model / GLX / Metal) + multithreaded 64×64 Tile CPU fallback (`DIBSection` / MIT-SHM), A11y tree, Dev Inspector, **`HeadlessApp` + Virtual Clock** |
| **L5** | `packages/dev_host_v8` & `packages/hmr_injector` | `native` (Dev only) | Line-preserving HMR injector, `ShadowHmrProject`, `mbt-v8` `V8Buffer` runtime, `HostStateStore` + decoded snapshots, subtree hot-swap, Error Overlay, silent Context recycling, `DevAutomationServer` JSONL IPC, `RewindBuffer` & `kaguya_ctl` CLI |
| **Opt** | `packages/local_ipc`, `packages/ui_mcp` & `packages/ui_mcp/native` | `native` + `js` (contract) / `native` (IPC) | Optional Agent-Native MCP runtime & `.unmbt/kaguya/` local IPC: single-binary `--mcp-stdio` thin proxy, multi-instance disambiguation (`AMBIGUOUS_INSTANCE`), Tier 1 Signal-bound business Tools/Resources (`Effect` push) & opt-in Tier 2 UI Tools (**0B DCE cost when unused, 0 V8**) |
| **Opt** | `packages/ui_svg` & `packages/ui_lottie` | `native` + `js` + `wasm` | Optional pure-MoonBit 2D vector ecosystem (zero C deps, **0B when unused**): Iconify static SVGs (`currentColor` theme-reactive, 0 steady-state GPU uploads), `line-md` SMIL stroke-dashoffset/transform 120Hz render-thread animations, Lottie JSON player (Trim Path + cubic Bezier keyframes + scrubbing), and declarative custom `canvas(...)` |
| **Opt** | `packages/platform_shell` & `packages/platform_shell/native` | `native` + `js` + `wasm` (contract) / `native` (OS) | Optional desktop shell suite (**0B when unused**, zero extra linker flags): native menus, system tray, file dialogs, OS notifications, global hotkeys, pure-MoonBit SHA-256 `SignedUpdater`, and `MockShellBackend` for CI |
| **Opt** | `packages/ui_webview` & `packages/ui_webview/native` | `native` + `js` + `wasm` (contract) / `native` (lazy probe) | Optional lazy-loaded hybrid WebView (**0B when unused**, zero cold-start cost): dynamically loads WebView2 / WKWebView / WebKitGTK only when the first `webview(...)` mounts, plus `MockWebViewBackend` for headless CI |

---

## 🗺️ Roadmap

Kaguya follows a pragmatic, gated delivery plan (**SDD**) — closing the hardest architectural loop first before expanding widget breadth and Agent-Native capabilities:

| Phase | Milestone | Focus & Hard Acceptance Gate | Status |
| :---: | :--- | :--- | :---: |
| **Phase 0** | **Scaffold & Single-Source Protocol** | 5-layer package topology, `ui_protocol` binary codec round-trip tests, `mbt-v8` `V8Buffer` smoke path, minimal `HeadlessApp` tree dump | 🟢 `Done` |
| **Phase 1** | **Core Closed Loop (HMR + Native AOT)** | `ui_reactive` + `ui_dsl`, SoA Arena + Dirty Bitmask, Flexbox + 2D Software Rasterizer & PNG, `dev_host_v8` state-preserving subtree HMR + Error Overlay + **200-reload Context recycling & Release 0-V8 gate** | 🟢 `Done` |
| **Phase 2 & 2.5** | **GPU 2D, Native Text & Zero-Boilerplate HMR** | Full Flexbox/2D Grid, 120Hz RK4 springs (**0 JS callbacks**), Windows (D3D11/GL3.3/GDI + ClearType/IMM32) & Linux (GLX/EGL/X11 + Fontconfig/FreeType2/XIM) GPU 2D + **0-diff GPU/CPU PNG parity**, line-preserving HMR injector (`/// @component`) + one-command `scripts/kaguya_dev.mbtx`, Linux ASan/LSan 0-leak CI | 🟢 `Done (Win + Linux)` |
| **Phase 3** | **$O(\Delta)$ Hardening, Widgets, A11y & Inspector** | `NodeKind::Group`, `NODE_FLAG_TIGHT` (**3,000-row edit lays out 2 nodes**), analytical `erf` shadows + `ImageRGBA` + HiDPI two-edge snapping, HMR Epoch fencing + signal initial-value reset, `virtual_list` (100k rows `< 80` nodes), full `text_input`/`text_area`, Dev Inspector (`F12`), `SetSemantics` A11y tree + UIA/AT-SPI bridges | 🟢 `Done` |
| **Phase 4A** | **Agent-Native Automation & `kaguya ctl`** | Unified `AutomationDispatcher` (`act`/`input`/`idle`), Rune-style headless batch CLI (`cmd/kaguya_headless`: `--tree`/`--snap`/`--strip`/`--script`), MyGo-style Dev JSONL IPC (`.unmbt/kaguya/` Named Pipe/UDS + `state`/`errors`/`hmr_wait`/`rewind`) & low-token `kaguya_ctl` CLI (`list`, `use`, `snapshot -i`, `@eN`, `--settle` diffs, `skill`) | 🟢 `Done` |
| **Phase 4B** | **Release `ui_mcp` Runtime & Wake Primitives** | `NativeWindow::wake()` (0% idle CPU + GC-safe C byte queue) & `run_window`, optional `packages/ui_mcp` + `packages/ui_mcp/native` single-binary `--mcp-stdio` proxy ↔ live GUI IPC, multi-account disambiguation (`AMBIGUOUS_INSTANCE` + `kaguya_list_instances`/`kaguya_select_instance`), Tier 1 Signal Tools/Resources + `Effect` push, opt-in Tier 2 UI Tools (default `Off`), Dev V8 Guest Tool bridge | 🟢 `Done` |
| **Phase 5 & 5.5** | **Overlays, OS-Synced Theme, Widgets & 120Hz Motion** | `PositionMode::{Relative, Absolute, Fixed}` + global `z_index` stacking, OS dark/light detection & live `ThemePreference::System` sync (+ Win32 dark titlebar), 120Hz paint-only theme cross-fades (`nodes_laid_out == 0`, `texts_shaped == 0`), pointer-captured slider dragging, full dual-target desktop widget kit with 120Hz enter/spring transitions, and `cmd/showcase_window` | 🟢 `Done` |
| **Phase 6A & 6B** | **Optional `ui_svg` (Iconify / `line-md`), `ui_lottie` & `canvas`** | Optional pure-MoonBit SVG vector engine (Iconify 200k+ icons, `currentColor` 0-relayout theming, `line-md` SMIL `stroke-dashoffset` 120Hz render-thread animations with in-place GPU atlas reuse), shared-core `packages/ui_lottie` JSON player (Trim Path, Bezier keyframes, scrubbing), and declarative custom vector `canvas(...)` over `NodeKind::Custom` (0B when unused) | 🟢 `Done` |
| **Phase 7A / 7B / 7C** | **Hardening, Modern Text/Damage, 1M List & macOS Metal** | Stable-key `for_each` LIS + full Context snapshot, chunked `V8Buffer` tx + 256 KiB events, monotonic `@eN` + `[redacted]`, CPU/GPU shelf LRU, DirectWrite/HarfBuzz/CoreText + Color Emoji, Swapchain Damage `Ages`, Analytic Spring, 1M-row `Double` `virtual_list`, native Cocoa/`CAMetalLayer` macOS backend & zero-wake idle loop | 🟢 `Done (Win + Linux + macOS)` |
| **Phase 8** | **Zero-Noise DX, `--trace`, `--preview` & Desktop Shell** | Native `param? : T` (0 `Some(...)` style noise), composable `Style::of([...])` / `.merge` (0 extra `Effect`s), `#derive(ToJson, @json.FromJson)` + `use_state`, `--trace` file:line causal commit log, Dev Inspector live tweak/export (`Alt+C`), `--preview <pkg>:<fn>`, optional `packages/platform_shell` & Windows UIA / `accesskit_c` A11y provider bridge | 🟢 `Done` |
| **Phase 9** | **AI-Native Build/Operate Loops, Security & `ui_webview`** | Kaguya `AGENTS.md` + `skills/kaguya/SKILL.md` + `check_docs_sync.mbtx` CI gate, unified Dev MCP Server (`dev_get_diagnostics` / `dev_audit_layout` / `dev_trace_reactivity` / `dev_capture_strip` / `dev_export_wbtest` via `kaguya_ctl mcp-stdio`), `HeadlessDesktopMocks`, `ReactiveScope`-bound `use_mcp_tool` + `list_changed`, `virtual_list` offscreen `on_agent_query`, Post-Settle Live Region receipt, two-phase `destructive=true` `confirm_token`, CSPRNG tiered IPC tokens & optional lazy `packages/ui_webview` | 🟢 `Done` |

---

## 📚 Architecture & SDD Documentation

All design specifications, wire contracts, invariants, and Architecture Decision Records live in [`docs/`](./docs/README.md):

| Document | Description |
| :--- | :--- |
| [**`docs/README.md`**](./docs/README.md) | Documentation hub, reading order, target matrix & toolchain baseline |
| [**`docs/sdd.md`**](./docs/sdd.md) | SDD methodology, `REQ-KGY-*` traceability, 6 Core Invariants & AI Vibe Coding rules |
| [**`docs/architecture/system-overview.md`**](./docs/architecture/system-overview.md) | Framework DNA synthesis, dual-mode topology & 5-layer package boundaries |
| [**`docs/architecture/hmr-and-v8-bridge.md`**](./docs/architecture/hmr-and-v8-bridge.md) | `V8Buffer` batch protocol, `HostStateStore`, component subtree swap & Context recycling |
| [**`docs/architecture/retained-engine-and-rendering.md`**](./docs/architecture/retained-engine-and-rendering.md) | Run-once signals, SoA flat Arena, Dirty Bitmask, 120Hz springs & Headless Virtual Clock |
| [**`docs/architecture/syntax-and-hmr-injector.md`**](./docs/architecture/syntax-and-hmr-injector.md) | Pure `.mbt` vs DSL trade-offs & line-preserving Dev-only HMR source injector |
| [**`docs/spec/requirements.md`**](./docs/spec/requirements.md) | Explicit Non-Goals & full `REQ-KGY-*` acceptance traceability matrix |
| [**`docs/spec/protocol-and-bridge-contract.md`**](./docs/spec/protocol-and-bridge-contract.md) | Binary Command Buffer wire format, Opcode table, Event frames & Bridge contract |
| [**`docs/spec/moonbit-api-contract.md`**](./docs/spec/moonbit-api-contract.md) | Public MoonBit API contracts for `ui_reactive`, `ui_dsl`, `ui_widgets` & `HeadlessApp` |
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 9 delivery slices, Agent/MCP gates, SVG/Lottie/Canvas, macOS Metal & ASan / Headless gates |
| [**`docs/benchmarks.md`**](./docs/benchmarks.md) | `cmd/bench` GPU vs. multithreaded Tile CPU benchmark guide & 1080p/2K/4K reference metrics |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | Architecture Decision Records (**ADR-001 ~ ADR-014**) |

---

## 📄 License

Licensed under the [MIT License](./LICENSE).

<div align="center">
  <sub>Crafted for the <strong>MoonBit</strong> ecosystem under <strong>unmbt</strong> · Powered in Dev by <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a></sub>
</div>
