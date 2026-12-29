# Kaguya UI & Motion Design Skill (`kaguya-design`)

Companion design-system skill to `skills/kaguya/SKILL.md`. Follow this specification whenever creating or redesigning screens, dashboards, editors, or dialogs in `unmbt/kaguya` so generated interfaces look cohesive, pass WCAG AA in both Light and Dark themes, and ship with 0 layout defects.

## 1. Mandatory Pre-Code UI & Motion Spec

Before writing component code for any non-trivial screen, explicitly decide and record these 4 contracts:

1. **Layout Skeleton & Scroll Ownership**:
   - Root viewport fills available space (`w_fill()`, `h_fill()`, `bg_dyn(fn() { use_theme().bg_canvas })`).
   - Identify fixed chrome (header, sidebar, toolbar, status bar) vs. fluid regions (`flex_grow(1.0)`).
   - Assign explicit scroll ownership (`scroll_container` or `virtual_list` / `virtual_table`) so long lists never clip against fixed-height parents.
   - Avoid hard-coded narrow `w(...)` on text containers; prefer `min_width(...)`, `w_fill()`, or `flex_grow(1.0)` so `TextClipped` never triggers at `800x600` or `2.0x` DPI.

2. **Semantic Theme Token Mapping (Zero Hardcoded Magic RGB)**:
   - Never hardcode raw `Color::hex(...)` for surfaces, borders, or copy in application components.
   - Always bind colors reactively via `@ui_dsl.use_theme()` inside `bg_dyn` / `border_color_dyn` / `text_dyn`:
     - Canvas backdrop: `bg_canvas`
     - Elevated cards & panels: `bg_surface`, `bg_surface_elevated`, `bg_surface_secondary`
     - Hairlines & focus rings: `border_subtle`, `border`, `border_strong`, `border_focus`
     - Typography hierarchy: `text_primary` (titles/body), `text_secondary` (captions), `text_muted` (placeholders), `text_on_accent` (text on `accent_primary` / `danger` / `success`)
   - Use spacing scale (`space_xs..xl`), typography scale (`font_xs..xl`), radii (`radius_sm/md/lg`), and layout presets (`Style::card()`, `Style::row_between()`, `Style::stack_sm()`, `Style::stack_md()`).

3. **Render-Thread 120Hz Motion Spec**:
   - Never animate by mutating a `Signal` on a timer.
   - Drive micro-interactions and layout/theme transitions on the render thread via:
     - `@ui_protocol.Transition::snappy()` for button/tab/hover feedback
     - `@ui_protocol.Transition::smooth()` for panel/drawer/accordion expansion
     - `@ui_dsl.theme_transition()` for Light/Dark mode cross-fades

4. **Edge States & Accessibility**:
   - Define explicit Empty, Loading, and Error states with clear recovery actions.
   - Every interactive control must have a readable label or `a11y_label` plus a stable `test_id` for deterministic automation.
   - Use `destructive=true` on irreversible actions and `secret=true` on credentials.

## 2. Verified Design-Token Component Pattern

```mbt
///|
fn design_skill_metric_card(title : String, value : @ui_reactive.Signal[Int32]) -> @ui_dsl.Node {
  @ui_dsl.column(
    style=@ui_dsl.Style::card(),
    test_id="metric-card",
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::row_between(),
        children=[
          @ui_dsl.text(title, size=14.0, weight=@ui_protocol.FontWeight::SemiBold),
          @ui_dsl.text_dyn(
            fn() { "\{value.get()}" },
            size=20.0,
            weight=@ui_protocol.FontWeight::Bold,
            test_id="metric-value",
          ),
        ],
      ),
    ],
  )
}
```

## 3. Mandatory Post-Code Verification Gate

Before delivering any UI change, run this 4-step gate to zero defects:

1. **Static Lint**: Run `kaguya vet` (or Dev MCP `dev_vet_and_build`) and confirm `0` errors (`KGY001..KGY004`).
2. **Multi-Viewport Matrix Audit**: Run Dev MCP `dev_matrix_audit` (covering `800x600`, `1280x800`, `1440x900` × `Light`/`Dark` × `1.0x`/`2.0x` DPI) and fix every `TextClipped`, `ZeroSizeCollapse`, `OverlayOcclusion`, and `LowContrast` finding using its `fix_hint`.
3. **Dual-Theme & Scoped Snapshot Check**: Verify semantic tree integrity in both Light and Dark themes (`kaguya_ctl snapshot --scope <panel>`).
4. **Visual Diff Verification**: Run `dev_diff_visual` to confirm pixel changes (`changed_bbox` & `change_ratio`) match only the intended region, then export a regression test via `dev_export_wbtest`.
