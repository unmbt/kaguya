///|
fn section_badge_label(section : String, is_zh : Bool) -> String {
  if section == "docs" {
    if is_zh {
      "文档"
    } else {
      "Docs"
    }
  } else if section == "components" {
    if is_zh {
      "组件"
    } else {
      "Components"
    }
  } else if section == "labs" {
    if is_zh {
      "实验室"
    } else {
      "Labs"
    }
  } else if is_zh {
    "首页"
  } else {
    "Home"
  }
}

///|
fn drop_last_char(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.is_empty() {
    return ""
  }
  let sb = StringBuilder(capacity=s.length())
  for i in 0..<(chars.length() - 1) {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Global Ctrl+K quick search modal indexing all documentation pages, components, and labs
/// with automatic input focus, type-to-focus forwarding, and live ArrowUp / ArrowDown /
/// Enter / Escape keyboard navigation.
pub fn search_modal(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let query = @ui_reactive.use_signal("")
  let active_idx : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let search_input_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let results_scroll_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let results_scroll_y : Ref[Float] = Ref(0.0)
  let filtered = @ui_reactive.use_memo(fn() {
    @core.search_nav_items(query.get())
  })
  let _ = @ui_reactive.use_effect(fn() {
    if !ctx.search_open.get() {
      if !query.peek().is_empty() {
        query.set("")
      }
      if active_idx.peek() != 0 {
        active_idx.set(0)
      }
      results_scroll_y.val = (0.0 : Float)
    }
  })
  let _ = @ui_reactive.use_effect(fn() {
    let hits = filtered.get()
    let cur = active_idx.peek()
    if hits.is_empty() {
      if cur != 0 {
        active_idx.set(0)
      }
    } else if cur < 0 || cur >= hits.length() {
      active_idx.set(0)
    }
  })
  let _ = @ui_reactive.use_effect(fn() {
    ignore(query.get())
    active_idx.set(0)
    results_scroll_y.val = (0.0 : Float)
    if results_scroll_id.val is Some(sid) {
      @ui_protocol.scroll_to(sid, 0.0, 0.0, smooth=false)
    }
  })
  let focus_search_input = fn() {
    if search_input_id.val is Some(iid) {
      @ui_protocol.request_focus(iid)
    }
  }
  let scroll_active_into_view = fn(idx : Int32) {
    if results_scroll_id.val is Some(sid) {
      let row_pitch : Float = 62.0
      let row_h : Float = 56.0
      let vp_h : Float = 296.0
      let item_top = Float::from_int(idx) * row_pitch
      let item_bottom = item_top + row_h
      let cur_y = results_scroll_y.val
      if item_top < cur_y {
        results_scroll_y.val = item_top
        @ui_protocol.scroll_to(sid, 0.0, item_top, smooth=true)
      } else if item_bottom > cur_y + vp_h {
        let next_y = item_bottom - vp_h
        results_scroll_y.val = next_y
        @ui_protocol.scroll_to(sid, 0.0, next_y, smooth=true)
      }
    }
  }
  let pick_item = fn(item : @core.NavItem) {
    ctx.navigate(item.route)
    ctx.search_open.set(false)
    query.set("")
    active_idx.set(0)
  }
  let pick_active = fn() {
    let hits = @ui_reactive.untracked(fn() { filtered.peek() })
    if hits.length() > 0 {
      let idx = active_idx.peek()
      let safe_idx = if idx >= 0 && idx < hits.length() { idx } else { 0 }
      pick_item(hits[safe_idx])
    }
  }
  let move_active = fn(delta : Int32) {
    let hits = @ui_reactive.untracked(fn() { filtered.peek() })
    let len = hits.length()
    if len <= 0 {
      return
    }
    let cur = active_idx.peek()
    let next = (cur + delta + len) % len
    active_idx.set(next)
    scroll_active_into_view(next)
  }
  let handle_modal_key = fn(key_code : UInt32, modifiers : Byte) -> Bool {
    if key_code == @ui_protocol.KEY_DOWN {
      move_active(1)
      true
    } else if key_code == @ui_protocol.KEY_UP {
      move_active(-1)
      true
    } else if key_code == @ui_protocol.KEY_ENTER {
      pick_active()
      true
    } else if key_code == @ui_protocol.KEY_BACKSPACE &&
      (
        modifiers.to_int() &
        (
          @ui_protocol.KEY_MOD_CTRL.to_int() |
          @ui_protocol.KEY_MOD_META.to_int() |
          @ui_protocol.KEY_MOD_ALT.to_int()
        )
      ) ==
      0 {
      let cur_q = query.peek()
      if !cur_q.is_empty() {
        query.set(drop_last_char(cur_q))
      }
      focus_search_input()
      true
    } else {
      false
    }
  }

  @ui_widgets.modal(
    ctx.search_open,
    title="Quick Search (Ctrl+K)",
    title_dyn=fn() {
      if ctx.is_zh() {
        "快速搜索 (Ctrl+K)"
      } else {
        "Quick Search (Ctrl+K)"
      }
    },
    width=560.0,
    initial_focus=fn() { search_input_id.val },
    on_key_down=handle_modal_key,
    on_text_input=fn(text) {
      let sb = StringBuilder(capacity=text.length())
      for ch in text {
        if ch != '\r' && ch != '\n' {
          sb.write_char(ch)
        }
      }
      let clean = sb.to_string()
      if !clean.is_empty() {
        query.set(query.peek() + clean)
        focus_search_input()
      }
    },
    test_id="studio-search-modal",
    on_close=fn() {
      query.set("")
      active_idx.set(0)
    },
    children=fn() {
      let input = @ui_widgets.text_input(
        query,
        placeholder_dyn=fn() { ctx.t("search.placeholder") },
        clearable=true,
        width=@ui_protocol.Size::Fill,
        test_id="studio-search-input",
        on_key_down=fn(key_code, _modifiers) {
          if key_code == @ui_protocol.KEY_DOWN {
            move_active(1)
            true
          } else if key_code == @ui_protocol.KEY_UP {
            move_active(-1)
            true
          } else {
            false
          }
        },
        on_submit=fn(_) { pick_active() },
      )
      search_input_id.val = Some(input.id())
      @ui_reactive.on_cleanup(fn() { search_input_id.val = None })

      let empty_view = @ui_dsl.show(fn() { filtered.get().length() == 0 }, fn() {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(12.0, 24.0),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
          ]),
          children=[
            themed_text_dyn(fn() { ctx.t("search.empty") }, size=13.0, color_fn=fn(
              t,
            ) {
              t.text_secondary
            }),
          ],
        )
      })

      let result_list = @ui_dsl.for_each(
        fn() { filtered.get() },
        key=fn(item) { item.route.to_path() },
        fn(item) {
          let sec = item.route.section()
          let route_path = item.route.to_path()
          let is_active = fn() -> Bool {
            let hits = filtered.get()
            let idx = active_idx.get()
            idx >= 0 &&
            idx < hits.length() &&
            hits[idx].route.to_path() == route_path
          }
          let sec_pill = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(8.0, 3.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.bg_dyn(fn() {
                color_alpha(@ui_dsl.use_theme().accent_primary, b'\x22')
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            children=[
              themed_text_dyn(
                fn() { section_badge_label(sec, ctx.is_zh()) },
                size=11.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.accent_primary },
              ),
            ],
          )
          let text_col = @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.gap(2.0),
            ]),
            children=[
              themed_text_dyn(
                fn() { item.title(ctx.is_zh()) },
                size=13.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) {
                  if is_active() {
                    t.accent_primary
                  } else {
                    t.text_primary
                  }
                },
              ),
              themed_text_dyn(fn() { item.subtitle(ctx.is_zh()) }, size=12.0, color_fn=fn(
                t,
              ) {
                t.text_secondary
              }),
            ],
          )
          let row_node = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(12.0, 10.0),
              @ui_dsl.gap(10.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_active() {
                  color_alpha(t.accent_primary, b'\x18')
                } else {
                  t.bg_surface_secondary
                }
              }),
              @ui_dsl.border_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_active() {
                  (1.5, t.accent_primary)
                } else {
                  (1.0, t.border_subtle)
                }
              }),
              @ui_dsl.animate(@ui_protocol.Transition::snappy()),
            ]),
            test_id="search-result-\{sec}-\{item.slug}",
            children=[sec_pill, text_col],
          )
          let hover_hid = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerEnter,
                ..
              ) => {
                let hits = @ui_reactive.untracked(fn() { filtered.peek() })
                for i in 0..<hits.length() {
                  if hits[i].route.to_path() == route_path {
                    active_idx.set(i)
                    break
                  }
                }
              }
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            row_node.id(),
            @ui_protocol.EventKind::PointerEnter,
            hover_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(hover_hid)
          })
          bind_clickable(row_node, item.title_en, selected=is_active, fn() {
            pick_item(item)
          })
        },
        gap=6.0,
      )

      let results_viewport = @ui_dsl.scroll_container(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(300.0),
          @ui_dsl.gap(6.0),
        ]),
        test_id="studio-search-results",
        children=[empty_view, result_list],
      )
      results_scroll_id.val = Some(results_viewport.id())
      let scroll_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Scroll(scroll_y~, ..) =>
            results_scroll_y.val = scroll_y
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        results_viewport.id(),
        @ui_protocol.EventKind::Scroll,
        scroll_hid,
      )
      @ui_reactive.on_cleanup(fn() {
        results_scroll_id.val = None
        @ui_protocol.unregister_handler(scroll_hid)
      })

      let footer_hint = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.gap(8.0),
          @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
        ]),
        children=[
          themed_text_dyn(
            fn() {
              let hits = filtered.get()
              let count = hits.length()
              let idx = if count > 0 { active_idx.get() + 1 } else { 0 }
              if ctx.is_zh() {
                "↑↓ 切换高亮 · Enter 跳转 · Esc 关闭（\{idx}/\{count}）"
              } else {
                "↑↓ Navigate · Enter Open · Esc Close (\{idx}/\{count})"
              }
            },
            size=11.5,
            color_fn=fn(t) { t.text_muted },
            test_id="studio-search-kb-hint",
          ),
        ],
      )

      let key_host = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        test_id="studio-search-body",
        children=[input, results_viewport, footer_hint],
      )
      let nav_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            ..
          ) => ignore(handle_modal_key(key_code, modifiers))
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        key_host.id(),
        @ui_protocol.EventKind::KeyDown,
        nav_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(nav_hid) })

      [key_host]
    },
  )
}
