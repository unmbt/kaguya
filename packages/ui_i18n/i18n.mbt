///|
/// Phase 15B: Zero-remount fine-grained reactive internationalization (`ui_i18n`).
///
/// Switching locales mutates a single `Signal[String]`, updating only leaf
/// `text_dyn` nodes via `SetText` without unmounting components, losing focus,
/// or disturbing HMR state.
///
/// 100% pure MoonBit dual-target package (0B Release overhead when unused).

///|
pub struct I18nCatalog {
  locale : @ui_reactive.Signal[String]
  fallback_locale : String
  priv bundles : Map[String, Map[String, String]]
}

///|
pub fn I18nCatalog::new(
  locale~ : String = "en",
  fallback_locale~ : String = "en",
) -> I18nCatalog {
  {
    locale: @ui_reactive.use_signal(locale),
    fallback_locale,
    bundles: Map([]),
  }
}

///|
pub fn I18nCatalog::add_messages(
  self : I18nCatalog,
  locale : String,
  messages : Map[String, String],
) -> Unit {
  match self.bundles.get(locale) {
    Some(existing) =>
      for k, v in messages {
        existing.set(k, v)
      }
    None => {
      let copy : Map[String, String] = Map([])
      for k, v in messages {
        copy.set(k, v)
      }
      self.bundles.set(locale, copy)
    }
  }
}

///|
pub fn I18nCatalog::set_locale(self : I18nCatalog, locale : String) -> Unit {
  self.locale.set(locale)
}

///|
pub fn I18nCatalog::current_locale(self : I18nCatalog) -> String {
  self.locale.get()
}

///|
fn interpolate_params(
  template : String,
  params : Map[String, String],
) -> String {
  let mut out = template
  for k, v in params {
    out = out.replace_all(old="{\{k}}", new=v)
  }
  out
}

///|
/// Looks up `key` reactively in the active locale (falling back to
/// `fallback_locale`, then returning `key` if missing).
pub fn I18nCatalog::t(
  self : I18nCatalog,
  key : String,
  params? : Map[String, String],
) -> String {
  let loc = self.locale.get()
  let resolved = match self.bundles.get(loc) {
    Some(map) =>
      match map.get(key) {
        Some(v) => v
        None =>
          match self.bundles.get(self.fallback_locale) {
            Some(fb) =>
              match fb.get(key) {
                Some(v2) => v2
                None => key
              }
            None => key
          }
      }
    None =>
      match self.bundles.get(self.fallback_locale) {
        Some(fb) =>
          match fb.get(key) {
            Some(v2) => v2
            None => key
          }
        None => key
      }
  }
  match params {
    Some(p) => interpolate_params(resolved, p)
    None => resolved
  }
}

///|
/// Renders a fine-grained reactive text node that updates in-place (`SetText`)
/// whenever `self.locale` changes.
pub fn I18nCatalog::t_node(
  self : I18nCatalog,
  key : String,
  params? : Map[String, String],
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color? : @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_dsl.text_dyn(
    fn() { self.t(key, params?) },
    size~,
    weight~,
    color?,
    test_id?,
  )
}

///|
/// Audits all registered locales against `reference_locale`, returning
/// `(locale, missing_key)` pairs for `kaguya vet` / CI translation checks.
pub fn I18nCatalog::find_missing_keys(
  self : I18nCatalog,
  reference_locale~ : String = self.fallback_locale,
) -> Array[(String, String)] {
  let missing : Array[(String, String)] = []
  let ref_map = match self.bundles.get(reference_locale) {
    Some(m) => m
    None => return missing
  }
  for loc, bundle in self.bundles {
    if loc == reference_locale {
      continue
    }
    for key, _ in ref_map {
      if !bundle.contains(key) {
        missing.push((loc, key))
      }
    }
  }
  missing
}
