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
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/Status-Phase%200--6%20Implemented-10B981?style=flat-square" alt="Status: Phase 0-6 Implemented" /></a>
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

No custom template compiler. No broken LSP. No Rust `Rc<RefCell<>>` or `clone!` ceremony.
MoonBit's named arguments, optional defaults, ADTs, and effortless closures make **100% valid `.mbt`** read like a purpose-built UI DSL:

```mbt nocheck
///|
/// @component
pub fn counter(title~ : String = "Counter") -> Node {
  let count = use_signal(0)
  let doubled = use_memo(fn() { count.get() * 2 })

  column(gap=12.0, padding=Edge::all(16.0), align=Center, children=[
    text(title, size=14.0, color=Theme::text_muted()),
    // Fine-grained binding: only this text node updates when `count` changes —
    // `counter()` never re-runs!
    text_dyn(
      fn() { "\{count.get()} (x2 = \{doubled.get()})" },
      size=32.0,
      weight=Bold,
    ),
    row(gap=8.0, children=[
      button(label="-1", variant=Secondary, on_click=fn() {
        count.update(fn(n) { n - 1 })
      }),
      button(label="+1", variant=Primary, on_click=fn() {
        count.update(fn(n) { n + 1 })
      }),
    ]),
  ])
}
```

> **How Dev HMR stays boilerplate-free**: In **Release**, `moonc` compiles this file directly with zero preprocessors. In **Dev**, Kaguya's lightweight **line-preserving HMR injector** wraps `/// @component` and rewrites `use_signal(...)` → `use_signal_keyed("count#0", ...)` on a temporary build copy — preserving 1:1 stack line numbers and 100% official MoonBit LSP support.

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

### 2. Agent-Native Automation & Optional `ui_mcp` (Phase 4 Implemented)

Bypassing brittle OS accessibility APIs (AX / UIA / AT-SPI) and heavy browser protocols, **Phase 4** ([ADR-008](./docs/decisions/008-agent-native-automation-and-optional-ui-mcp.md)) ships two first-class workflows on top of Kaguya's `SetSemantics` / `A11yTreeSnapshot` / `HostStateStore` foundation:

- **Dev / Vibe Debugging (`Phase 4A` — Rune + MyGo synthesis)**:
  - **Headless batch self-check (`cmd/kaguya_headless`)**: `--tree`, `--snap <out.png>`, `--strip <out.png>` (horizontal keyframe filmstrip for spring animations), and deterministic virtual-clock `--script <steps.json>`.
  - **Live Dev IPC + low-token `kaguya_ctl` CLI (`packages/dev_host_v8/cmd/kaguya_ctl`)**: Connect to a running `kaguya_dev` window over local user-only JSONL IPC under `.unmbt/kaguya/` (UDS `0700/0600` on Linux/macOS, Named Pipe on Windows — **0 bytes linked into Release**):

```bash
kaguya_ctl list                                  # Discover running kaguya_dev instances
kaguya_ctl snapshot -i                           # Compact interactive tree: @e1 [TextInput] "" key=todo-input
kaguya_ctl fill @e1 "Buy milk" --ime --settle    # Type via IME/TextInput, wait idle, print +/-/= diff only
kaguya_ctl press @e2 --settle                    # Click button (stale @eN rejected via generation NodeId)
kaguya_ctl state --component TodoApp             # Inspect live HostStateStore signals & reactive graph
kaguya_ctl errors                                # Read exact HMR compiler diagnostics / ErrorOverlay
kaguya_ctl screenshot /tmp/check.png             # Escalate to PNG only for final visual verification
```

- **Agent-Native Release Apps (`Phase 4B` — Optional `packages/ui_mcp` + `packages/ui_mcp/native`, runnable example in [`cmd/mcp_todo_window`](./cmd/mcp_todo_window/main.mbt))**:
  - **Single-binary dual role**: The same Native Release binary runs either as the desktop GUI or as a thin `mcp_todo_window --mcp-stdio` proxy (no window, no GPU, zero `stdout` pollution; also supports `--mcp-stdio --headless`) talking over local IPC to the live GUI instance — multiple agents share one window without spawning duplicates or killing the app on disconnect, and multi-account instances disambiguate via `--instance` or `kaguya_list_instances`/`kaguya_select_instance`.
  - **Two-tier capability model**: **Tier 1** business Tools & Resources bind directly to `Signal[T]` (and push `notifications/resources/updated` via `Effect`); **Tier 2** generic UI automation tools (`ui_snapshot` / `ui_act` / `ui_screenshot`) stay **Off by default** in Release unless explicitly opted in (`ReadOnly` / `Full`).
  - **Pay-for-what-you-use**: Apps that don't import `@ui_mcp` pay **0 bytes** in Release; apps that do still ship with **zero V8 dependency**.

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
| **L4** | `packages/engine_core` & `packages/platform_window` | `native` only | SoA `NodeArena`, Dirty Bitmask & tight relayout boundaries, Flexbox/Grid, native text/IME, 120Hz springs, Uber-Quad GPU 2D + CPU fallback, A11y tree, Dev Inspector, **`HeadlessApp` + Virtual Clock** |
| **L5** | `packages/dev_host_v8` & `packages/hmr_injector` | `native` (Dev only) | Line-preserving HMR injector, `ShadowHmrProject`, `mbt-v8` `V8Buffer` runtime, `HostStateStore` + decoded snapshots, subtree hot-swap, Error Overlay, silent Context recycling, `DevAutomationServer` JSONL IPC, `RewindBuffer` & `kaguya_ctl` CLI |
| **Opt** | `packages/local_ipc`, `packages/ui_mcp` & `packages/ui_mcp/native` | `native` + `js` (contract) / `native` (IPC) | Optional Agent-Native MCP runtime & `.unmbt/kaguya/` local IPC: single-binary `--mcp-stdio` thin proxy, multi-instance disambiguation (`AMBIGUOUS_INSTANCE`), Tier 1 Signal-bound business Tools/Resources (`Effect` push) & opt-in Tier 2 UI Tools (**0B DCE cost when unused, 0 V8**) |
| **Opt** | `packages/ui_svg` & `packages/ui_lottie` | `native` + `js` + `wasm` | Optional pure-MoonBit 2D vector ecosystem (zero C deps, **0B when unused**): Iconify static SVGs (`currentColor` theme-reactive, 0 steady-state GPU uploads), `line-md` SMIL stroke-dashoffset/transform 120Hz render-thread animations, Lottie JSON player (Trim Path + cubic Bezier keyframes + scrubbing), and declarative custom `canvas(...)` |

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
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 6 delivery slices, Agent/MCP gates, SVG/Lottie/Canvas & ASan / Headless gates |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | Architecture Decision Records (**ADR-001 ~ ADR-010**) |

---

## 📄 License

Licensed under the [MIT License](./LICENSE).

<div align="center">
  <sub>Crafted for the <strong>MoonBit</strong> ecosystem under <strong>unmbt</strong> · Powered in Dev by <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a></sub>
</div>
