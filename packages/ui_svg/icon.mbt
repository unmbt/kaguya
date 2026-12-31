///|
/// Unified SVG icon source supporting automatic Iconify API fetching (`"prefix:name"`),
/// static local/embedded SVG files, and inline SVG markup.
#derive(Eq, Debug)
pub(all) enum IconSource {
  Iconify(String)
  File(String)
  Inline(String)
}

///|
/// Reactive lifecycle status for an icon asset loaded via `use_icon`.
#derive(Eq, Debug)
pub(all) enum IconStatus {
  Loading
  Ready(String)
  Failed(String)
}

///|
/// Pluggable filesystem & disk-cache backend injected by `packages/ui_svg/native`
/// (keeps `packages/ui_svg` 100% pure MoonBit dual-target with 0B native overhead).
pub(all) struct SvgAssetBackend {
  read_file : (String) -> String?
  cache_read : (String) -> String?
  cache_write : (String, String) -> Bool
}

///|
const MAX_ICON_MARKUP_CACHE : Int32 = 512

///|
priv struct MarkupCacheEntry {
  markup : String
  mut last_used : UInt64
}

///|
priv struct InflightWaiter {
  id : Int32
  on_done : (IconStatus) -> Unit
}

///|
priv struct InflightFetch {
  waiters : Array[InflightWaiter]
  cancel : @ui_net.CancelToken
  mut preloaded : Bool
}

///|
priv struct IconRuntime {
  mut backend : SvgAssetBackend?
  embedded_svgs : Map[String, String]
  mut iconify_api_base : String
  markup_cache : Map[String, MarkupCacheEntry]
  mut cache_clock : UInt64
  inflight : Map[String, InflightFetch]
  mut next_waiter_id : Int32
}

///|
let icon_runtime : IconRuntime = {
  backend: None,
  embedded_svgs: Map([]),
  iconify_api_base: "https://api.iconify.design",
  markup_cache: Map([]),
  cache_clock: 0UL,
  inflight: Map([]),
  next_waiter_id: 1,
}

///|
/// Install a platform SVG file & disk-cache backend (e.g. `packages/ui_svg/native`).
pub fn set_svg_asset_backend(backend : SvgAssetBackend) -> Unit {
  icon_runtime.backend = Some(backend)
}

///|
/// Clear the active SVG asset backend.
pub fn clear_svg_asset_backend() -> Unit {
  icon_runtime.backend = None
}

///|
/// Register a statically embedded SVG markup string under `path` for zero-I/O `IconSource::File(path)` lookup.
pub fn register_embedded_svg(path : String, markup : String) -> Unit {
  icon_runtime.embedded_svgs[path] = markup
}

///|
/// Clear all statically embedded SVGs.
pub fn clear_embedded_svgs() -> Unit {
  icon_runtime.embedded_svgs.clear()
}

///|
/// Configure the Iconify HTTP API base URL (default `"https://api.iconify.design"`).
pub fn set_iconify_api_base(url : String) -> Unit {
  let chars : Array[Char] = []
  for ch in trim_ascii(url) {
    chars.push(ch)
  }
  let mut end = chars.length()
  while end > 0 && chars[end - 1] == '/' {
    end = end - 1
  }
  let cleaned = slice_chars(chars, 0, end)
  icon_runtime.iconify_api_base = if cleaned.length() > 0 {
    cleaned
  } else {
    "https://api.iconify.design"
  }
}

///|
/// Clear the in-memory Iconify SVG markup LRU cache.
pub fn clear_icon_markup_cache() -> Unit {
  icon_runtime.markup_cache.clear()
  icon_runtime.cache_clock = 0UL
}

///|
fn icon_markup_cache_get(key : String) -> String? {
  match icon_runtime.markup_cache.get(key) {
    Some(entry) => {
      icon_runtime.cache_clock = icon_runtime.cache_clock + 1UL
      entry.last_used = icon_runtime.cache_clock
      Some(entry.markup)
    }
    None => None
  }
}

///|
fn icon_markup_cache_put(key : String, markup : String) -> Unit {
  icon_runtime.cache_clock = icon_runtime.cache_clock + 1UL
  let now = icon_runtime.cache_clock
  if icon_runtime.markup_cache.contains(key) {
    icon_runtime.markup_cache[key] = { markup, last_used: now, }
    return
  }
  while icon_runtime.markup_cache.length() >= MAX_ICON_MARKUP_CACHE {
    let mut oldest_key : String? = None
    let mut oldest_tick : UInt64 = 0xFFFFFFFFFFFFFFFFUL
    for k, v in icon_runtime.markup_cache {
      if v.last_used < oldest_tick {
        oldest_tick = v.last_used
        oldest_key = Some(k)
      }
    }
    match oldest_key {
      Some(evict) => icon_runtime.markup_cache.remove(evict)
      None => break
    }
  }
  icon_runtime.markup_cache[key] = { markup, last_used: now, }
}

///|
fn is_iconify_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-'
}

///|
fn parse_iconify_name(raw : String) -> (String, String)? {
  let chars : Array[Char] = []
  for ch in raw {
    chars.push(ch)
  }
  let mut colon_idx = -1
  for i in 0..<chars.length() {
    let ch = chars[i]
    if ch == ':' {
      if colon_idx >= 0 {
        return None
      }
      colon_idx = i
    } else if !is_iconify_ident_char(ch) {
      return None
    }
  }
  if colon_idx <= 0 || colon_idx >= chars.length() - 1 {
    return None
  }
  let prefix = slice_chars(chars, 0, colon_idx)
  let name = slice_chars(chars, colon_idx + 1, chars.length())
  Some((prefix, name))
}

///|
fn alloc_waiter_id() -> Int32 {
  let id = icon_runtime.next_waiter_id
  icon_runtime.next_waiter_id = if id >= 0x7FFFFFFE { 1 } else { id + 1 }
  id
}

///|
fn remove_inflight_waiter(canonical_key : String, waiter_id : Int32) -> Unit {
  match icon_runtime.inflight.get(canonical_key) {
    None => ()
    Some(entry) => {
      let remaining : Array[InflightWaiter] = []
      for w in entry.waiters {
        if w.id != waiter_id {
          remaining.push(w)
        }
      }
      entry.waiters.clear()
      for w in remaining {
        entry.waiters.push(w)
      }
      if entry.waiters.length() == 0 && !entry.preloaded {
        icon_runtime.inflight.remove(canonical_key)
        entry.cancel.cancel()
      }
    }
  }
}

///|
fn format_net_error(err : @ui_net.NetError) -> String {
  match err {
    @ui_net.NetError::Network(msg) => msg
    @ui_net.NetError::Timeout => "timeout"
    @ui_net.NetError::Cancelled => "cancelled"
    @ui_net.NetError::HttpStatus(code, msg) => "HTTP \{code}: \{msg}"
    @ui_net.NetError::Decode(msg) => "decode error: \{msg}"
    @ui_net.NetError::Unsupported(msg) => "unsupported: \{msg}"
  }
}

///|
fn start_or_join_iconify_fetch(
  canonical_key : String,
  prefix : String,
  name : String,
  waiter : InflightWaiter?,
  is_preload : Bool,
) -> Unit {
  match icon_runtime.inflight.get(canonical_key) {
    Some(existing) => {
      if is_preload {
        existing.preloaded = true
      }
      if waiter is Some(w) {
        existing.waiters.push(w)
      }
      return
    }
    None => ()
  }
  let waiters : Array[InflightWaiter] = []
  if waiter is Some(w) {
    waiters.push(w)
  }
  let cancel = @ui_net.CancelToken::new()
  let entry : InflightFetch = { waiters, cancel, preloaded: is_preload, }
  icon_runtime.inflight[canonical_key] = entry

  let url = "\{icon_runtime.iconify_api_base}/\{prefix}/\{name}.svg"
  let req = @ui_net.HttpRequest::get(url, headers={
    "Accept": "image/svg+xml, text/plain;q=0.8",
  })
  let _ = @ui_net.fetch(req, cancel~, on_complete=fn(res) {
    icon_runtime.inflight.remove(canonical_key)
    let pending = entry.waiters.copy()
    entry.waiters.clear()
    let final_status : IconStatus = match res {
      Ok(resp) =>
        if !resp.is_ok() {
          IconStatus::Failed("Iconify HTTP \{resp.status} for \{canonical_key}")
        } else {
          let decoded : String? = Some(@utf8.decode(resp.body[:])) catch {
            _ => None
          }
          match decoded {
            None =>
              IconStatus::Failed(
                "Invalid UTF-8 SVG response for \{canonical_key}",
              )
            Some(markup) =>
              match SvgDocument::parse_checked(markup) {
                Some(_) => {
                  icon_markup_cache_put(canonical_key, markup)
                  match icon_runtime.backend {
                    Some(backend) => {
                      let _ = (backend.cache_write)(canonical_key, markup)
                    }
                    None => ()
                  }
                  IconStatus::Ready(markup)
                }
                None =>
                  IconStatus::Failed(
                    "Invalid SVG markup from Iconify for \{canonical_key}",
                  )
              }
          }
        }
      Err(err) =>
        IconStatus::Failed(
          "Iconify fetch failed for \{canonical_key}: \{format_net_error(err)}",
        )
    }
    if pending.length() > 0 {
      @ui_reactive.batch(fn() {
        for w in pending {
          (w.on_done)(final_status)
        }
      })
    }
  })
}

///|
/// Eagerly prefetch an Iconify icon (`"prefix:name"`) into the in-memory and disk caches
/// without requiring a mounted component. Coalesces with any active `use_icon` requests.
pub fn preload_iconify_icon(name : String) -> Unit {
  match parse_iconify_name(name) {
    None => ()
    Some((prefix, icon_name)) => {
      let key = "\{prefix}:\{icon_name}"
      if icon_markup_cache_get(key) is Some(_) {
        return
      }
      match icon_runtime.backend {
        Some(backend) =>
          match (backend.cache_read)(key) {
            Some(cached) =>
              if SvgDocument::parse_checked(cached) is Some(_) {
                icon_markup_cache_put(key, cached)
                return
              }
            None => ()
          }
        None => ()
      }
      start_or_join_iconify_fetch(key, prefix, icon_name, None, true)
    }
  }
}

///|
/// Reactively resolve an `IconSource` (`Iconify`, `File`, or `Inline`) into a
/// `ReadonlySignal[IconStatus]`.
/// - `Iconify("prefix:name")`: validates `[a-z0-9-]`, checks in-memory LRU cache (max 512),
///   checks optional disk cache, then issues a coalesced async HTTP fetch via `@ui_net.fetch`.
/// - `File(path)`: checks embedded SVG registry first, then `backend.read_file(path)`.
/// - `Inline(markup)`: validates synchronously via `SvgDocument::parse_checked`.
pub fn use_icon(source : IconSource) -> @ui_reactive.ReadonlySignal[IconStatus] {
  match source {
    IconSource::Inline(markup) => {
      let initial = match SvgDocument::parse_checked(markup) {
        Some(_) => IconStatus::Ready(markup)
        None => IconStatus::Failed("Invalid inline SVG markup")
      }
      @ui_reactive.use_signal(initial).as_readonly()
    }
    IconSource::File(path) => {
      let raw_opt = match icon_runtime.embedded_svgs.get(path) {
        Some(m) => Some(m)
        None =>
          match icon_runtime.backend {
            Some(backend) => (backend.read_file)(path)
            None => None
          }
      }
      let initial = match raw_opt {
        None => IconStatus::Failed("SVG file not found: \{path}")
        Some(markup) =>
          match SvgDocument::parse_checked(markup) {
            Some(_) => IconStatus::Ready(markup)
            None => IconStatus::Failed("Invalid SVG file: \{path}")
          }
      }
      @ui_reactive.use_signal(initial).as_readonly()
    }
    IconSource::Iconify(raw_name) =>
      match parse_iconify_name(raw_name) {
        None =>
          @ui_reactive.use_signal(
            IconStatus::Failed("Invalid Iconify icon name: \{raw_name}"),
          ).as_readonly()
        Some((prefix, icon_name)) => {
          let key = "\{prefix}:\{icon_name}"
          match icon_markup_cache_get(key) {
            Some(hit) =>
              return @ui_reactive.use_signal(IconStatus::Ready(hit)).as_readonly()
            None => ()
          }
          match icon_runtime.backend {
            Some(backend) =>
              match (backend.cache_read)(key) {
                Some(disk_svg) =>
                  if SvgDocument::parse_checked(disk_svg) is Some(_) {
                    icon_markup_cache_put(key, disk_svg)
                    return @ui_reactive.use_signal(IconStatus::Ready(disk_svg)).as_readonly()
                  }
                None => ()
              }
            None => ()
          }
          let status : @ui_reactive.Signal[IconStatus] = @ui_reactive.use_signal(
            IconStatus::Loading,
          )
          let disposed = Ref(false)
          let waiter_id = alloc_waiter_id()
          @ui_reactive.on_cleanup(fn() {
            disposed.val = true
            remove_inflight_waiter(key, waiter_id)
          })
          let waiter : InflightWaiter = {
            id: waiter_id,
            on_done: fn(next_status) {
              if !disposed.val {
                status.set(next_status)
              }
            },
          }
          start_or_join_iconify_fetch(
            key,
            prefix,
            icon_name,
            Some(waiter),
            false,
          )
          status.as_readonly()
        }
      }
  }
}

///|
fn default_icon_placeholder(w_dip : Float, h_dip : Float) -> @ui_dsl.Node {
  let r = if w_dip < h_dip {
    w_dip * (0.2 : Float)
  } else {
    h_dip * (0.2 : Float)
  }
  @ui_dsl.column(
    width=@ui_protocol.Size::Px(w_dip),
    height=@ui_protocol.Size::Px(h_dip),
    radius=r,
    bg=@ui_dsl.use_theme_peek().bg_surface_secondary,
  )
}

///|
fn default_icon_fallback(w_dip : Float, h_dip : Float) -> @ui_dsl.Node {
  let r = if w_dip < h_dip {
    w_dip * (0.2 : Float)
  } else {
    h_dip * (0.2 : Float)
  }
  @ui_dsl.column(
    width=@ui_protocol.Size::Px(w_dip),
    height=@ui_protocol.Size::Px(h_dip),
    radius=r,
    border_width=(1.0 : Float),
    border_color=@ui_dsl.use_theme_peek().border_subtle,
  )
}

///|
/// Unified declarative Icon component supporting Iconify API icons (`IconSource::Iconify`),
/// local/embedded `.svg` files (`IconSource::File`), and inline SVG markup (`IconSource::Inline`).
/// - **Zero layout shift**: immediately reserves `Size::Px(w) x Size::Px(h)`.
/// - **Zero flash on cache hit**: renders `svg_icon` directly without intermediate placeholder.
/// - Supports both static monochrome/multicolor SVGs and SMIL-animated `line-md:*` icons automatically.
pub fn icon(
  source : IconSource,
  size~ : Float = 20.0,
  width? : Float,
  height? : Float,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  follow_theme~ : Bool = true,
  placeholder? : () -> @ui_dsl.Node,
  fallback? : (String) -> @ui_dsl.Node,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  let w_dip = match width {
    Some(w) if w > (0.0 : Float) => w
    _ => if size > (0.0 : Float) { size } else { (20.0 : Float) }
  }
  let h_dip = match height {
    Some(h) if h > (0.0 : Float) => h
    _ => if size > (0.0 : Float) { size } else { (20.0 : Float) }
  }
  let status = use_icon(source)
  let render_ph = fn() -> @ui_dsl.Node {
    match placeholder {
      Some(f) => f()
      None => default_icon_placeholder(w_dip, h_dip)
    }
  }
  let render_fb = fn(err : String) -> @ui_dsl.Node {
    match fallback {
      Some(f) => f(err)
      None => default_icon_fallback(w_dip, h_dip)
    }
  }
  // Zero flash on cache hit / sync hit: render svg_icon directly without intermediate placeholder!
  match status.peek() {
    IconStatus::Ready(markup) =>
      return svg_icon(
        markup,
        width=w_dip,
        height=h_dip,
        color?,
        color_fn?,
        follow_theme~,
        label?,
        test_id?,
      )
    IconStatus::Failed(msg) => {
      let node = @ui_dsl.column(
        width=@ui_protocol.Size::Px(w_dip),
        height=@ui_protocol.Size::Px(h_dip),
        test_id?,
        children=[render_fb(msg)],
      )
      if label is Some(lbl) {
        @ui_protocol.emit_set_semantics(node.id(), {
          ..@ui_protocol.A11yProps::empty(),
          role: Some(@ui_protocol.A11yRole::Image),
          label: Some(lbl),
        })
      }
      return node
    }
    IconStatus::Loading => ()
  }
  let outer = @ui_dsl.column(
    width=@ui_protocol.Size::Px(w_dip),
    height=@ui_protocol.Size::Px(h_dip),
    test_id?,
    children=[
      @ui_dsl.show(
        fn() { status.get() is IconStatus::Ready(_) },
        fn() {
          match status.peek() {
            IconStatus::Ready(markup) =>
              svg_icon(
                markup,
                width=w_dip,
                height=h_dip,
                color?,
                color_fn?,
                follow_theme~,
                label?,
              )
            _ => @ui_dsl.group()
          }
        },
        fallback=fn() {
          @ui_dsl.show(
            fn() { status.get() is IconStatus::Failed(_) },
            fn() {
              match status.peek() {
                IconStatus::Failed(msg) => render_fb(msg)
                _ => @ui_dsl.group()
              }
            },
            fallback=render_ph,
          )
        },
      ),
    ],
  )
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(outer.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  outer
}

///|
/// Shorthand declarative component for an Iconify icon (`"prefix:name"`, e.g. `"lucide:sparkles"` or `"line-md:loading-loop"`).
pub fn iconify_icon(
  name : String,
  size~ : Float = 20.0,
  width? : Float,
  height? : Float,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  follow_theme~ : Bool = true,
  placeholder? : () -> @ui_dsl.Node,
  fallback? : (String) -> @ui_dsl.Node,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  icon(
    IconSource::Iconify(name),
    size~,
    width?,
    height?,
    color?,
    color_fn?,
    follow_theme~,
    placeholder?,
    fallback?,
    label?,
    test_id?,
  )
}

///|
/// Shorthand declarative component for a local or statically embedded `.svg` file.
pub fn svg_file_icon(
  path : String,
  size~ : Float = 20.0,
  width? : Float,
  height? : Float,
  color? : @ui_protocol.Color,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  follow_theme~ : Bool = true,
  placeholder? : () -> @ui_dsl.Node,
  fallback? : (String) -> @ui_dsl.Node,
  label? : String,
  test_id? : String,
) -> @ui_dsl.Node {
  icon(
    IconSource::File(path),
    size~,
    width?,
    height?,
    color?,
    color_fn?,
    follow_theme~,
    placeholder?,
    fallback?,
    label?,
    test_id?,
  )
}
