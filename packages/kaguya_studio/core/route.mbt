///|
/// Strongly-typed top-level route ADT for Kaguya Studio.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) enum StudioRoute {
  Home
  Doc(String)
  Component(String)
  Lab(String)
}

///|
/// Return the top-level navigation section identifier for a route.
pub fn StudioRoute::section(self : StudioRoute) -> String {
  match self {
    Home => "home"
    Doc(_) => "docs"
    Component(_) => "components"
    Lab(_) => "labs"
  }
}

///|
/// Return the slug payload of a route, or `""` for `Home`.
pub fn StudioRoute::slug(self : StudioRoute) -> String {
  match self {
    Home => ""
    Doc(slug) => slug
    Component(slug) => slug
    Lab(slug) => slug
  }
}

///|
/// Encode a `StudioRoute` into its canonical slash-prefixed path.
pub fn StudioRoute::to_path(self : StudioRoute) -> String {
  match self {
    Home => "/"
    Doc(slug) => "/docs/" + slug
    Component(slug) => "/components/" + slug
    Lab(slug) => "/labs/" + slug
  }
}

///|
fn is_locale_segment(seg : String) -> Bool {
  seg == "zh-CN" || seg == "en-US" || seg == "zh-cn" || seg == "en-us"
}

///|
fn is_theme_segment(seg : String) -> Bool {
  seg == "dark" || seg == "light" || seg == "system"
}

///|
/// Bidirectional URL / Deep Link codec for `StudioRoute`.
///
/// Accepts standard paths (`/`, `/docs/<slug>`, `/components/<slug>`, `/labs/<slug>`),
/// custom desktop deep links (`kaguya://docs/<slug>`), and optional leading locale
/// (`zh-CN` / `en-US`) and theme (`dark` / `light` / `system`) prefix segments.
pub fn studio_route_codec() -> @ui_router.RouteCodec[StudioRoute] {
  {
    encode: fn(route) { route.to_path() },
    decode: fn(url) {
      let parsed = @ui_router.ParsedUrl::parse(url)
      let segs = if parsed.scheme == "http" || parsed.scheme == "https" {
        parsed.segments
      } else {
        parsed.full_segments()
      }
      let mut idx = 0
      if idx < segs.length() && is_locale_segment(segs[idx]) {
        idx += 1
      }
      if idx < segs.length() && is_theme_segment(segs[idx]) {
        idx += 1
      }
      let rem = segs.length() - idx
      if rem <= 0 {
        return Some(StudioRoute::Home)
      }
      let head = segs[idx]
      if rem >= 2 && !segs[idx + 1].is_empty() {
        let slug = segs[idx + 1]
        if head == "docs" {
          return Some(StudioRoute::Doc(slug))
        } else if head == "components" {
          return Some(StudioRoute::Component(slug))
        } else if head == "labs" {
          return Some(StudioRoute::Lab(slug))
        }
      }
      Some(StudioRoute::Home)
    },
  }
}
