///|
/// Central reactive state & service container shared across all Kaguya Studio views.
pub struct StudioContext {
  router : @ui_router.Router[StudioRoute]
  i18n : @ui_i18n.I18nCatalog
  theme_pref : @ui_reactive.Signal[@ui_dsl.ThemePreference]
  system_dark : @ui_reactive.Signal[Bool]
  preset : @ui_reactive.Signal[StudioPreset]
  radius_scale : @ui_reactive.Signal[Float]
  effect_quality : @ui_reactive.Signal[@ui_protocol.EffectQuality]
  sidebar_collapsed : @ui_reactive.Signal[Bool]
  search_open : @ui_reactive.Signal[Bool]
  theme_drawer_open : @ui_reactive.Signal[Bool]
  splash_done : @ui_reactive.Signal[Bool]
  toast : @ui_widgets.ToastStore
  messages : @ui_widgets.ToastStore
  loading_bar : @ui_widgets.LoadingBarController
  mcp : StudioMcpState
  theme_sig : @ui_reactive.Signal[@ui_dsl.ThemeTokens]
  nav_transition_seq : @ui_reactive.Signal[Int32]
  action_logs : @ui_reactive.Signal[Array[String]]
  demo_counter_store_tt : @ui_store.TimeTravelController
  demo_counter_value : @ui_reactive.Signal[Int32]
}

///|
/// Construct a fresh `StudioContext` with router, i18n catalog, resolved theme tokens,
/// global toast store, Tier-1 MCP server, and live time-travel demo store.
pub fn StudioContext::new(
  initial_route~ : StudioRoute = StudioRoute::Home,
  initial_pref~ : @ui_dsl.ThemePreference = @ui_dsl.ThemePreference::System,
  system_dark~ : Bool = true,
  skip_splash~ : Bool = false,
  initial_locale~ : String = "zh-CN",
) -> StudioContext {
  let router = @ui_router.Router::new(
    initial_route,
    codec=studio_route_codec(),
    store_key="__kaguya_studio_router__",
    max_history=64,
  )
  let i18n = create_studio_i18n()
  i18n.set_locale(initial_locale)
  let theme_pref = @ui_reactive.use_signal(initial_pref)
  let system_dark_sig = @ui_reactive.use_signal(system_dark)
  let preset = @ui_reactive.use_signal(StudioPreset::Emerald)
  let radius_scale : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (1.0 : Float),
  )
  let effect_quality = @ui_reactive.use_signal(@ui_protocol.EffectQuality::Auto)
  let sidebar_collapsed = @ui_reactive.use_signal(false)
  let search_open = @ui_reactive.use_signal(false)
  let theme_drawer_open = @ui_reactive.use_signal(false)
  let splash_done = @ui_reactive.use_signal(skip_splash)
  let toast = @ui_widgets.ToastStore::new()
  let messages = @ui_widgets.ToastStore::new()
  let loading_bar = @ui_widgets.LoadingBarController::new()
  let mcp = StudioMcpState::new(router)
  let initial_tokens = resolve_studio_theme(
    initial_pref,
    system_dark,
    StudioPreset::Emerald,
    (1.0 : Float),
  )
  let theme_sig = @ui_reactive.use_signal(initial_tokens)
  let nav_transition_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    0,
  )
  let action_logs : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let (tt_plugin, demo_counter_store_tt) = @ui_store.time_travel_plugin(
    max_snapshots=32,
  )
  let demo_counter_def = @ui_store.define_store(
    "studio_demo_counter",
    plugins=[tt_plugin],
    fn() { @ui_store.use_store_field("count", 0) },
  )
  let demo_counter_value = demo_counter_def.use_store()

  ignore(
    router.on_before_each(fn(_from, _to) {
      loading_bar.start()
      @ui_router.GuardDecision::Allow
    }),
  )
  ignore(
    router.on_after_each(fn(_from, _to) {
      nav_transition_seq.update(fn(n) { n + 1 })
      loading_bar.finish()
    }),
  )
  ignore(router.on_error(fn(_from, _to, _reason) { loading_bar.error() }))

  {
    router,
    i18n,
    theme_pref,
    system_dark: system_dark_sig,
    preset,
    radius_scale,
    effect_quality,
    sidebar_collapsed,
    search_open,
    theme_drawer_open,
    splash_done,
    toast,
    messages,
    loading_bar,
    mcp,
    theme_sig,
    nav_transition_seq,
    action_logs,
    demo_counter_store_tt,
    demo_counter_value,
  }
}

///|
/// Reactively check whether the active locale is Chinese (`zh-CN`).
pub fn StudioContext::is_zh(self : StudioContext) -> Bool {
  let loc = self.i18n.current_locale()
  loc == "zh-CN" || loc == "zh"
}

///|
/// Non-reactively check whether the active locale is Chinese (safe inside event handlers).
pub fn StudioContext::is_zh_peek(self : StudioContext) -> Bool {
  let loc = self.i18n.locale.peek()
  loc == "zh-CN" || loc == "zh"
}

///|
/// Reactively check whether the resolved active theme is dark.
pub fn StudioContext::is_dark(self : StudioContext) -> Bool {
  self.theme_sig.get().mode == @ui_dsl.ThemeMode::Dark
}

///|
/// Reactively translate an i18n message key using the active Studio locale.
pub fn StudioContext::t(self : StudioContext, key : String) -> String {
  self.i18n.t(key)
}

///|
/// Toggle the Studio locale between `"zh-CN"` and `"en-US"`.
pub fn StudioContext::toggle_locale(self : StudioContext) -> Unit {
  let next = if self.is_zh_peek() { "en-US" } else { "zh-CN" }
  self.i18n.set_locale(next)
}

///|
/// Recompute and publish `theme_sig` from `theme_pref`, `system_dark`, `preset`, and `radius_scale`.
pub fn StudioContext::sync_theme(self : StudioContext) -> Unit {
  let tokens = resolve_studio_theme(
    self.theme_pref.peek(),
    self.system_dark.peek(),
    self.preset.peek(),
    self.radius_scale.peek(),
  )
  self.theme_sig.set(tokens)
}

///|
/// Cycle user theme preference (`System -> Light -> Dark -> System`) and sync tokens.
pub fn StudioContext::cycle_theme_pref(self : StudioContext) -> Unit {
  let next : @ui_dsl.ThemePreference = match self.theme_pref.peek() {
    System => Light
    Light => Dark
    Dark => System
  }
  self.set_theme_pref(next)
}

///|
/// Update user theme preference and recompute `theme_sig`.
pub fn StudioContext::set_theme_pref(
  self : StudioContext,
  pref : @ui_dsl.ThemePreference,
) -> Unit {
  self.theme_pref.set(pref)
  self.sync_theme()
}

///|
/// Update host OS dark-mode flag and recompute `theme_sig`.
pub fn StudioContext::set_system_dark(
  self : StudioContext,
  dark : Bool,
) -> Unit {
  self.system_dark.set(dark)
  self.sync_theme()
}

///|
/// Update the active color preset and recompute `theme_sig`.
pub fn StudioContext::set_preset(
  self : StudioContext,
  preset : StudioPreset,
) -> Unit {
  self.preset.set(preset)
  self.sync_theme()
}

///|
/// Update the corner radius scale factor and recompute `theme_sig`.
pub fn StudioContext::set_radius_scale(
  self : StudioContext,
  scale : Float,
) -> Unit {
  self.radius_scale.set(clamp_radius_scale(scale))
  self.sync_theme()
}

///|
/// Update visual effect quality tier.
pub fn StudioContext::set_effect_quality(
  self : StudioContext,
  q : @ui_protocol.EffectQuality,
) -> Unit {
  self.effect_quality.set(q)
}

///|
/// Restore theme mode, accent preset, corner radius scale, and effect quality to defaults.
pub fn StudioContext::reset_theme(self : StudioContext) -> Unit {
  self.theme_pref.set(@ui_dsl.ThemePreference::System)
  self.preset.set(StudioPreset::Emerald)
  self.radius_scale.set((1.0 : Float))
  self.effect_quality.set(@ui_protocol.EffectQuality::Auto)
  self.sync_theme()
}

///|
/// Push a new `StudioRoute` onto the Studio router (ignoring duplicate navigation to the active route).
pub fn StudioContext::navigate(
  self : StudioContext,
  route : StudioRoute,
) -> Unit {
  if self.router.current_peek() == route {
    return
  }
  ignore(self.router.push(route))
}

///|
fn StudioContext::record_action_log(self : StudioContext, msg : String) -> Unit {
  let current = self.action_logs.peek()
  let next : Array[String] = []
  let start = if current.length() >= 30 { current.length() - 29 } else { 0 }
  for i in start..<current.length() {
    next.push(current[i])
  }
  next.push(msg)
  self.action_logs.set(next)
}

///|
/// Push a lightweight top-center Message pill and record it in `action_logs`.
pub fn StudioContext::message(
  self : StudioContext,
  text : String,
  variant~ : @ui_widgets.ToastVariant = @ui_widgets.ToastVariant::Info,
) -> Unit {
  ignore(self.messages.push(text, variant~, duration_ms=3000.0))
  self.record_action_log(text)
}

///|
/// Push a top-right Notification card and record the message in `action_logs`.
pub fn StudioContext::notify(
  self : StudioContext,
  msg : String,
  description~ : String = "",
  variant~ : @ui_widgets.ToastVariant = @ui_widgets.ToastVariant::Info,
) -> Unit {
  ignore(self.toast.push(msg, description~, variant~))
  self.record_action_log(msg)
}

///|
/// Increment or decrement the live Store doc demo counter inside a tracked `store_action`.
pub fn StudioContext::bump_demo_counter(
  self : StudioContext,
  delta : Int32,
) -> Unit {
  ignore(
    @ui_store.store_action("studio_demo_counter", "bump", fn() {
      self.demo_counter_value.update(fn(v) { v + delta })
    }),
  )
}

///|
let studio_ctx : @ui_reactive.Context[StudioContext?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide `ctx` (along with its reactive `ThemeTokens`, global `LoadingBarController`,
/// and `ui_mcp.Server`) to descendants.
pub fn provide_studio(
  ctx : StudioContext,
  render : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  @ui_reactive.provide(studio_ctx, Some(ctx), fn() {
    @ui_dsl.provide_theme(ctx.theme_sig, fn() {
      @ui_widgets.provide_loading_bar(ctx.loading_bar, fn() {
        @ui_mcp.provide_mcp_server(ctx.mcp.server, render)
      })
    })
  })
}

///|
/// Access the nearest provided `StudioContext` from the current component tree.
pub fn use_studio() -> StudioContext {
  match @ui_reactive.use_context(studio_ctx) {
    Some(ctx) => ctx
    None => abort("use_studio() must be called inside provide_studio(...)")
  }
}
