# Kaguya Desktop Templates (`templates/`)

> **Status Notice (`⚠️ Prototype / Functional Baseline`)**
>
> All six templates in `templates/` currently implement **basic core functionality and visual layout prototypes** inspired by Skathi's six flagship showcase apps (`player`, `weather`, `sequencer`, `draw`, `rv32`, `fluidsim`).
>
> **Important:** These templates **still have bugs and rough edges** and have **NOT been audited or replicated 1:1 functionally** against the original Skathi applications. Treat them as architectural dogfooding demos and visual/framework validation showcases rather than feature-complete production apps.

## Template Matrix

| Template | Package | Status | Core Capabilities Implemented | Known Gaps / Differences vs Original |
| :--- | :--- | :--- | :--- | :--- |
| **Player** | `templates/player` | Prototype | Frameless aurora background, frosted jelly glass sidebar, circular FFT spectrum shader, candy hearts burst, album cover art & basic playback state | Visual/state simulation only (no real OS audio decoding/output); many edge interactions not 1:1 verified |
| **Weather** | `templates/weather` | Prototype | Sky/land/rain/snow/lightning shader layers, frosted condensation glass cards, multi-city/time-of-day switching | Static demo weather dataset (no live weather API); shader details and sub-views not 1:1 audited |
| **SK-16 Sequencer** | `templates/sequencer` | Prototype | Metallic hardware faceplate, SDF glass knobs, backlit step pads, LED level meters, 4 preset patterns & EffectQuality tiers | Visual/step-clock simulation only (no real audio synth DSP output); edge interactions not 1:1 audited |
| **Draw** | `templates/draw` | Prototype | Infinite dotted canvas (`StreamingSurface`), multi-layer RGBA8 compositing, 10 dock tools, Undo/Redo, symmetry, Navigator minimap, floating glass popovers | Software RGBA8 canvas (not WebGPU MSAA stroke tessellator); no `WM_POINTER` stylus pressure/tilt, multi-touch pinch, or native OS file save dialog; many brush/selection edge cases and bugs remain |
| **RV32 Workbench** | `templates/rv32` | Prototype | Pure-MoonBit RV32IM CPU + disassembler + 10-ecall Doom ABI, built-in clean RV32IM raycaster guest demo, `CRT Glass` shader, live register/disassembly/timing inspector, `--bin`/`--wad` loader | Pure MoonBit Native AOT interpreter (no dynamic JIT recompiler); does not bundle GPL `doom.bin` or 27.5 MB WAD; edge cases and real-WAD compatibility require further testing |
| **FluidSim** | `templates/fluidsim` | Prototype | Floating dark glass HUD (`Water`/`Slime`/`Lava`, transport/telemetry, 7-icon tool rail, 3-tab Settings, 6-view Frame Debugger), interactive 2.5D shallow-water/foam + 3D heightfield raymarcher | Not a 117k-particle WebGPU MLS-MPM compute + hardware ray-tracing / SSFR / TAA / scRGB 10-bit HDR 3D engine (kept out of Kaguya core to preserve Release Zero Bloat); visual fidelity and physics are simplified approximations with remaining bugs |

## Running & Capturing Previews

All six templates default to Windows 11 native rounded corners + focus-aware accent border (`WindowFrameStyle::System`) and link `/SUBSYSTEM:WINDOWS` on MSVC (zero black console window on launch).

```bash
# Run any template natively (replace <name> with player|weather|sequencer|draw|rv32|fluidsim)
moon run --target native --release templates/<name>/main

# Capture an offscreen PNG preview
moon run --target native templates/<name>/main -- --capture-png preview.png

# Disable frameless rounded corners & focus border, or preview unfocused gray border
moon run --target native templates/<name>/main -- --no-window-frame
moon run --target native templates/<name>/main -- --unfocused --capture-png unfocused.png
```
