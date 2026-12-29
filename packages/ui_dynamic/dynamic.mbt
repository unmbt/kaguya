///|
/// Structured validation issue returned when a GenUI JSON schema violates the
/// `ui_dynamic` whitelist, depth/node budget, or registered action contract.
#derive(Eq, Debug)
pub(all) struct DynamicValidationIssue {
  path : String
  code : String
  message : String
}

///|
/// Allow-list registry of host-provided actions callable from AI-generated `ui_dynamic` trees.
/// Guarantees zero arbitrary script execution: dynamic JSON nodes may only trigger pre-registered IDs.
struct DynamicActionRegistry {
  handlers : Map[String, (Map[String, Json]) -> Unit]
}

///|
/// Create an empty `DynamicActionRegistry`.
pub fn DynamicActionRegistry::new() -> DynamicActionRegistry {
  { handlers: Map([]), }
}

///|
/// Register a host action callback under `action_id`.
pub fn DynamicActionRegistry::register(
  self : DynamicActionRegistry,
  action_id : String,
  handler : (Map[String, Json]) -> Unit,
) -> Unit {
  self.handlers[action_id] = handler
}

///|
/// Check whether `action_id` is allow-listed in this registry.
pub fn DynamicActionRegistry::has(
  self : DynamicActionRegistry,
  action_id : String,
) -> Bool {
  self.handlers.contains(action_id)
}

///|
/// Return all allow-listed action IDs.
pub fn DynamicActionRegistry::registered_ids(
  self : DynamicActionRegistry,
) -> Array[String] {
  let out : Array[String] = []
  self.handlers.each(fn(k, _) { out.push(k) })
  out
}

///|
/// Dispatch a host action if and only if `action_id` is allow-listed.
pub fn DynamicActionRegistry::dispatch(
  self : DynamicActionRegistry,
  action_id : String,
  payload : Map[String, Json],
) -> Bool {
  match self.handlers.get(action_id) {
    Some(h) => {
      h(payload)
      true
    }
    None => false
  }
}

///|
/// Validated declarative node specification parsed from constrained GenUI JSON.
#derive(Eq, Debug)
pub(all) enum DynamicNodeSpec {
  Column(
    gap~ : Double,
    pad~ : Double,
    test_id~ : String,
    children~ : Array[DynamicNodeSpec],
  )
  Row(
    gap~ : Double,
    pad~ : Double,
    justify_between~ : Bool,
    test_id~ : String,
    children~ : Array[DynamicNodeSpec],
  )
  Card(
    title~ : String,
    subtitle~ : String,
    test_id~ : String,
    children~ : Array[DynamicNodeSpec],
  )
  Scroll(
    height~ : Double,
    test_id~ : String,
    children~ : Array[DynamicNodeSpec],
  )
  Text(content~ : String, size~ : Double, muted~ : Bool, test_id~ : String)
  Heading(content~ : String, level~ : Int32, test_id~ : String)
  Button(
    label~ : String,
    action_id~ : String,
    payload~ : Map[String, Json],
    variant~ : String,
    destructive~ : Bool,
    test_id~ : String,
  )
  Badge(label~ : String, tone~ : String, test_id~ : String)
  Alert(title~ : String, body~ : String, tone~ : String, test_id~ : String)
  Progress(value~ : Double, test_id~ : String)
  Input(
    placeholder~ : String,
    value~ : String,
    action_id~ : String,
    test_id~ : String,
  )
  Switch(
    label~ : String,
    checked~ : Bool,
    action_id~ : String,
    test_id~ : String,
  )
  Divider
  Spacer(size~ : Double)
}

///|
fn j_str(obj : Map[String, Json], key : String, default : String) -> String {
  match obj.get(key) {
    Some(Json::String(s)) => s
    _ => default
  }
}

///|
fn j_num(obj : Map[String, Json], key : String, default : Double) -> Double {
  match obj.get(key) {
    Some(Json::Number(n, ..)) => n
    _ => default
  }
}

///|
fn j_bool(obj : Map[String, Json], key : String, default : Bool) -> Bool {
  match obj.get(key) {
    Some(Json::True) => true
    Some(Json::False) => false
    _ => default
  }
}

///|
fn j_obj(obj : Map[String, Json], key : String) -> Map[String, Json] {
  match obj.get(key) {
    Some(Json::Object(m)) => m
    _ => Map([])
  }
}

///|
fn parse_node_recursive(
  node_json : Json,
  path : String,
  depth : Int32,
  max_depth : Int32,
  max_nodes : Int32,
  node_count : Ref[Int32],
  registry : DynamicActionRegistry?,
  strict_actions : Bool,
  issues : Array[DynamicValidationIssue],
) -> DynamicNodeSpec? {
  if depth > max_depth {
    issues.push({
      path,
      code: "MAX_DEPTH_EXCEEDED",
      message: "Dynamic UI depth exceeded limit of \{max_depth}",
    })
    return None
  }
  node_count.val = node_count.val + 1
  if node_count.val > max_nodes {
    issues.push({
      path,
      code: "MAX_NODES_EXCEEDED",
      message: "Dynamic UI node count exceeded limit of \{max_nodes}",
    })
    return None
  }
  let obj = match node_json {
    Json::Object(m) => m
    _ => {
      issues.push({
        path,
        code: "EXPECTED_OBJECT",
        message: "Dynamic UI node must be a JSON object",
      })
      return None
    }
  }
  let kind = j_str(obj, "type", "")
  if kind.length() == 0 {
    issues.push({
      path,
      code: "MISSING_TYPE",
      message: "Dynamic UI node is missing required string field 'type'",
    })
    return None
  }
  let test_id = j_str(obj, "test_id", "")

  let parse_children = fn() -> Array[DynamicNodeSpec] {
    let out : Array[DynamicNodeSpec] = []
    match obj.get("children") {
      Some(Json::Array(arr)) =>
        for i in 0..<arr.length() {
          if parse_node_recursive(
              arr[i],
              "\{path}.children[\{i}]",
              depth + 1,
              max_depth,
              max_nodes,
              node_count,
              registry,
              strict_actions,
              issues,
            )
            is Some(child) {
            out.push(child)
          }
        }
      _ => ()
    }
    out
  }

  let check_action = fn(action_id : String) -> Unit {
    if strict_actions && action_id.length() > 0 {
      if registry is Some(reg) && !reg.has(action_id) {
        issues.push({
          path,
          code: "UNKNOWN_ACTION_ID",
          message: "Action '\{action_id}' is not allow-listed in DynamicActionRegistry",
        })
      }
    }
  }

  match kind {
    "column" =>
      Some(
        DynamicNodeSpec::Column(
          gap=j_num(obj, "gap", 8.0),
          pad=j_num(obj, "pad", 0.0),
          test_id~,
          children=parse_children(),
        ),
      )
    "row" =>
      Some(
        DynamicNodeSpec::Row(
          gap=j_num(obj, "gap", 8.0),
          pad=j_num(obj, "pad", 0.0),
          justify_between=j_bool(obj, "justify_between", false),
          test_id~,
          children=parse_children(),
        ),
      )
    "card" =>
      Some(
        DynamicNodeSpec::Card(
          title=j_str(obj, "title", ""),
          subtitle=j_str(obj, "subtitle", ""),
          test_id~,
          children=parse_children(),
        ),
      )
    "scroll" =>
      Some(
        DynamicNodeSpec::Scroll(
          height=j_num(obj, "height", 240.0),
          test_id~,
          children=parse_children(),
        ),
      )
    "text" =>
      Some(
        DynamicNodeSpec::Text(
          content=j_str(obj, "text", j_str(obj, "content", "")),
          size=j_num(obj, "size", 14.0),
          muted=j_bool(obj, "muted", false),
          test_id~,
        ),
      )
    "heading" =>
      Some(
        DynamicNodeSpec::Heading(
          content=j_str(obj, "text", j_str(obj, "content", "")),
          level=j_num(obj, "level", 2.0).to_int(),
          test_id~,
        ),
      )
    "button" => {
      let action_id = j_str(obj, "action", j_str(obj, "action_id", ""))
      check_action(action_id)
      Some(
        DynamicNodeSpec::Button(
          label=j_str(obj, "label", "Action"),
          action_id~,
          payload=j_obj(obj, "payload"),
          variant=j_str(obj, "variant", "primary"),
          destructive=j_bool(obj, "destructive", false),
          test_id~,
        ),
      )
    }
    "badge" =>
      Some(
        DynamicNodeSpec::Badge(
          label=j_str(obj, "label", j_str(obj, "text", "")),
          tone=j_str(obj, "tone", "neutral"),
          test_id~,
        ),
      )
    "alert" =>
      Some(
        DynamicNodeSpec::Alert(
          title=j_str(obj, "title", ""),
          body=j_str(obj, "body", j_str(obj, "text", "")),
          tone=j_str(obj, "tone", "info"),
          test_id~,
        ),
      )
    "progress" => {
      let raw = j_num(obj, "value", 0.0)
      let clamped = if raw < 0.0 { 0.0 } else if raw > 1.0 { 1.0 } else { raw }
      Some(DynamicNodeSpec::Progress(value=clamped, test_id~))
    }
    "input" => {
      let action_id = j_str(obj, "action", j_str(obj, "action_id", ""))
      check_action(action_id)
      Some(
        DynamicNodeSpec::Input(
          placeholder=j_str(obj, "placeholder", ""),
          value=j_str(obj, "value", ""),
          action_id~,
          test_id~,
        ),
      )
    }
    "switch" => {
      let action_id = j_str(obj, "action", j_str(obj, "action_id", ""))
      check_action(action_id)
      Some(
        DynamicNodeSpec::Switch(
          label=j_str(obj, "label", ""),
          checked=j_bool(obj, "checked", false),
          action_id~,
          test_id~,
        ),
      )
    }
    "divider" => Some(DynamicNodeSpec::Divider)
    "spacer" => Some(DynamicNodeSpec::Spacer(size=j_num(obj, "size", 8.0)))
    _ => {
      issues.push({
        path,
        code: "DISALLOWED_NODE_TYPE",
        message: "Node type '\{kind}' is not in the ui_dynamic safe whitelist",
      })
      None
    }
  }
}

///|
/// Parse and strictly validate a constrained GenUI JSON string against the `ui_dynamic`
/// safe widget whitelist, depth/node budgets, and optional `DynamicActionRegistry`.
pub fn parse_dynamic_ui(
  json_text : String,
  registry? : DynamicActionRegistry,
  max_depth~ : Int32 = 16,
  max_nodes~ : Int32 = 256,
  strict_actions~ : Bool = true,
) -> Result[DynamicNodeSpec, Array[DynamicValidationIssue]] {
  let parsed = @json.parse(json_text) catch {
    err =>
      return Err([
        {
          path: "$",
          code: "JSON_PARSE_ERROR",
          message: "Invalid JSON: \{err}",
        },
      ])
  }
  let issues : Array[DynamicValidationIssue] = []
  let count : Ref[Int32] = Ref(0)
  let root = parse_node_recursive(
    parsed, "$", 0, max_depth, max_nodes, count, registry, strict_actions, issues,
  )
  if issues.length() > 0 {
    return Err(issues)
  }
  match root {
    Some(spec) => Ok(spec)
    None =>
      Err([
        {
          path: "$",
          code: "EMPTY_SPEC",
          message: "Dynamic UI payload produced no root node",
        },
      ])
  }
}

///|
/// Mount a validated `DynamicNodeSpec` directly onto the native `NodeArena` using
/// standard Kaguya `ui_dsl` + `ui_widgets` + semantic `ThemeTokens` (zero WebView!).
pub fn render_dynamic_ui(
  spec : DynamicNodeSpec,
  registry : DynamicActionRegistry,
) -> @ui_dsl.Node {
  match spec {
    Column(gap~, pad~, test_id~, children~) => {
      let props : Array[@ui_dsl.StyleProp] = [
        @ui_dsl.w_fill(),
        @ui_dsl.gap(Float::from_double(gap)),
      ]
      if pad > 0.0 {
        props.push(@ui_dsl.pad(Float::from_double(pad)))
      }
      @ui_dsl.column(
        style=@ui_dsl.Style::of(props),
        test_id~,
        children=children.map(fn(c) { render_dynamic_ui(c, registry) }),
      )
    }
    Row(gap~, pad~, justify_between~, test_id~, children~) => {
      let props : Array[@ui_dsl.StyleProp] = [
        @ui_dsl.w_fill(),
        @ui_dsl.gap(Float::from_double(gap)),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]
      if pad > 0.0 {
        props.push(@ui_dsl.pad(Float::from_double(pad)))
      }
      if justify_between {
        props.push(@ui_dsl.justify(@ui_protocol.Justify::SpaceBetween))
      }
      @ui_dsl.row(
        style=@ui_dsl.Style::of(props),
        test_id~,
        children=children.map(fn(c) { render_dynamic_ui(c, registry) }),
      )
    }
    Card(title~, subtitle~, test_id~, children~) => {
      let body : Array[@ui_dsl.Node] = []
      if title.length() > 0 {
        body.push(
          @ui_dsl.text(
            title,
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
          ),
        )
      }
      if subtitle.length() > 0 {
        body.push(
          @ui_dsl.text_dyn(
            fn() { subtitle },
            size=12.0,
            color=@ui_dsl.use_theme().text_secondary,
          ),
        )
      }
      for c in children {
        body.push(render_dynamic_ui(c, registry))
      }
      @ui_dsl.column(style=@ui_dsl.Style::card(), test_id~, children=body)
    }
    Scroll(height~, test_id~, children~) =>
      @ui_dsl.scroll_container(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(Float::from_double(height)),
        ]),
        test_id~,
        children=children.map(fn(c) { render_dynamic_ui(c, registry) }),
      )
    Text(content~, size~, muted~, test_id~) =>
      if muted {
        @ui_dsl.text(
          content,
          size=Float::from_double(size),
          color=@ui_dsl.use_theme().text_secondary,
          test_id~,
        )
      } else {
        @ui_dsl.text(content, size=Float::from_double(size), test_id~)
      }
    Heading(content~, level~, test_id~) => {
      let sz : Float = match level {
        1 => 22.0
        2 => 18.0
        3 => 15.0
        _ => 14.0
      }
      @ui_dsl.text(
        content,
        size=sz,
        weight=@ui_protocol.FontWeight::Bold,
        test_id~,
      )
    }
    Button(label~, action_id~, payload~, variant~, destructive~, test_id~) => {
      let btn_variant = match variant {
        "secondary" => @ui_widgets.ButtonVariant::Secondary
        "ghost" => @ui_widgets.ButtonVariant::Ghost
        "danger" => @ui_widgets.ButtonVariant::Danger
        _ => @ui_widgets.ButtonVariant::Primary
      }
      @ui_widgets.button(label, variant=btn_variant, destructive~, test_id~, on_click=fn() {
        if action_id.length() > 0 {
          ignore(registry.dispatch(action_id, payload))
        }
      })
    }
    Badge(label~, tone~, test_id~) => {
      let style = @ui_dsl.Style::of([
        @ui_dsl.pad_xy(8.0, 3.0),
        @ui_dsl.radius(999.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() {
          let th = @ui_dsl.use_theme()
          match tone {
            "accent" => th.accent_primary
            _ => th.bg_surface_secondary
          }
        }),
        @ui_dsl.border_color_dyn(fn() {
          let th = @ui_dsl.use_theme()
          match tone {
            "success" => th.success
            "warning" => th.warning
            "danger" => th.danger
            "accent" => th.accent_primary
            _ => th.border_subtle
          }
        }),
      ])
      let fg = match tone {
        "accent" => @ui_dsl.use_theme().text_on_accent
        _ => @ui_dsl.use_theme().text_primary
      }
      @ui_dsl.row(style~, test_id~, children=[
        @ui_dsl.text(label, size=11.0, color=fg),
      ])
    }
    Alert(title~, body~, tone~, test_id~) => {
      let border_col = fn() {
        let th = @ui_dsl.use_theme()
        match tone {
          "success" => th.success
          "warning" => th.warning
          "danger" => th.danger
          _ => th.accent_primary
        }
      }
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(4.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.border_width(1.5),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
          @ui_dsl.border_color_dyn(border_col),
        ]),
        test_id~,
        children=[
          @ui_dsl.text(
            title,
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
          ),
          @ui_dsl.text(
            body,
            size=12.0,
            color=@ui_dsl.use_theme().text_secondary,
          ),
        ],
      )
    }
    Progress(value~, test_id~) => {
      let filled = Float::from_double(value)
      let rest = Float::from_double(1.0 - value)
      let kids : Array[@ui_dsl.Node] = []
      if value > 0.0 {
        kids.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(filled),
              @ui_dsl.h(8.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
            ]),
          ),
        )
      }
      if value < 1.0 {
        kids.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([@ui_dsl.flex_grow(rest), @ui_dsl.h(8.0)]),
          ),
        )
      }
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(8.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id~,
        children=kids,
      )
    }
    Input(placeholder~, value~, action_id~, test_id~) => {
      let sig = @ui_reactive.use_signal(value)
      @ui_widgets.text_input(sig, placeholder~, test_id~, on_submit=fn(
        next_val,
      ) {
        if action_id.length() > 0 {
          let p : Map[String, Json] = Map([])
          p["value"] = Json::string(next_val)
          ignore(registry.dispatch(action_id, p))
        }
      })
    }
    Switch(label~, checked~, action_id~, test_id~) => {
      let sig = @ui_reactive.use_signal(checked)
      @ui_widgets.switch_toggle(sig, label~, test_id~, on_change=fn(next_val) {
        if action_id.length() > 0 {
          let p : Map[String, Json] = Map([])
          p["checked"] = Json::boolean(next_val)
          ignore(registry.dispatch(action_id, p))
        }
      })
    }
    Divider =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(1.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
        ]),
      )
    Spacer(size~) =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.h(Float::from_double(size))]),
      )
  }
}

///|
/// Reactive Generative UI mount surface that parses a streaming/updating JSON `Signal[String]`
/// into native Kaguya nodes, showing a safe fallback card when JSON is incomplete or rejected.
pub fn dynamic_ui_surface(
  json_source : @ui_reactive.Signal[String],
  registry : DynamicActionRegistry,
  test_id~ : String = "kaguya-dynamic-ui",
) -> @ui_dsl.Node {
  let rendered_spec = @ui_reactive.use_memo(fn() {
    parse_dynamic_ui(json_source.get(), registry~)
  })
  @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w_fill()]), test_id~, children=[
    @ui_dsl.show(
      fn() { rendered_spec.get() is Ok(_) },
      fn() {
        match rendered_spec.peek() {
          Ok(spec) => render_dynamic_ui(spec, registry)
          Err(_) => @ui_dsl.text("Invalid dynamic UI", size=12.0)
        }
      },
      fallback=fn() {
        @ui_dsl.column(
          style=@ui_dsl.Style::card(),
          test_id="dynamic-ui-error",
          children=[
            @ui_dsl.text(
              "Waiting for valid dynamic UI schema...",
              size=13.0,
              color=@ui_dsl.use_theme().text_secondary,
            ),
          ],
        )
      },
    ),
  ])
}
