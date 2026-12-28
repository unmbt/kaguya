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
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/Status-Spec%20Ready-F59E0B?style=flat-square" alt="Status: Spec Ready" /></a>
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

## 📦 Package Topology

Kaguya enforces a strict 5-layer unidirectional dependency graph so dual-target UI packages stay 100% pure MoonBit and Release builds link zero V8 code:

| Layer | Package | Targets | Responsibility |
| :---: | :--- | :--- | :--- |
| **L1** | `packages/ui_reactive` | `native` + `js` | `Signal[T]`, `Memo[T]`, `Effect`, glitch-free Batch Scheduler, `ReactiveScope`, dual-target `store_native.mbt` / `store_js.mbt` |
| **L2** | `packages/ui_protocol` | `native` + `js` | Single-source-of-truth `Opcode`, `Style` enums, Little-Endian binary Command Buffer codec, Event frames, `bridge_native.mbt` / `bridge_js.mbt` |
| **L3** | `packages/ui_dsl` & `packages/ui_widgets` | `native` + `js` | Declarative primitives (`column`, `row`, `text`, `text_dyn`, `show`, `for_each`, `component`), Theme tokens, standard widgets (`button`, `text_input`, `scroll_view`) |
| **L4** | `packages/engine_core` | `native` only | SoA `NodeArena`, Dirty Bitmask propagation, Flexbox/Grid layout, OS native text & IME, 120Hz spring tracks, 2D/GPU renderer, **`HeadlessApp` + Virtual Clock** |
| **L5** | `packages/dev_host_v8` | `native` (Dev only) | File watcher, Dev-only line-preserving HMR injector, `mbt-v8` `V8Buffer` runtime, `HostStateStore`, subtree hot-swap, Error Overlay & silent Context recycling |

---

## 🗺️ Roadmap

Kaguya follows a pragmatic, gated delivery plan (**SDD**) — closing the hardest architectural loop first before expanding widget breadth:

| Phase | Milestone | Focus & Hard Acceptance Gate | Status |
| :---: | :--- | :--- | :---: |
| **Phase 0** | **Scaffold & Single-Source Protocol** | 5-layer package topology, `ui_protocol` binary codec round-trip tests, `mbt-v8` `V8Buffer` smoke path, minimal `HeadlessApp` tree dump | 🟢 `Done` |
| **Phase 1** | **Core Closed Loop (HMR + Native AOT)** | `ui_reactive` + `ui_dsl` (`show`/`for_each`/`component`), SoA Arena + Dirty Bitmask, Flexbox + 2D Software Rasterizer & PNG, `dev_host_v8` state-preserving subtree HMR + Error Overlay + **200-reload Context recycling & dual-mode pixel equivalence gate** | 🟢 `Done (Headless + V8 HMR)` |
| **Phase 2** | **Engine Polish & Zero-Boilerplate DX** | Desktop native GPU window backend, full Flexbox/Grid, OS native text (Core Text / DirectWrite / Pango+HarfBuzz) + IME, render-thread 120Hz RK4 springs (**0 JS callbacks during animation**), **Dev-only line-preserving HMR injector** (`/// @component`) | ⚪ `Next` |
| **Phase 3** | **Widget Ecosystem & DevTools** | `virtual_list` (100k rows @ 120fps), rich multi-line text input, Accessibility (A11y) tree, live Dev Inspector, optional `.mui` SFC frontend evaluation | ⚪ `Planned` |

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
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 3 delivery slices, benchmarks & ASan / Headless gates |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | Architecture Decision Records (**ADR-001 ~ ADR-005**) |

---

## 📄 License

Licensed under the [MIT License](./LICENSE).

<div align="center">
  <sub>Crafted for the <strong>MoonBit</strong> ecosystem under <strong>unmbt</strong> · Powered in Dev by <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a></sub>
</div>
