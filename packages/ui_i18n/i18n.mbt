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
fn I18nCatalog::lookup_in_locale(
  self : I18nCatalog,
  locale : String,
  key : String,
) -> String? {
  match self.bundles.get(locale) {
    Some(map) => map.get(key)
    None => None
  }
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
  let resolved = match self.lookup_in_locale(loc, key) {
    Some(v) => v
    None =>
      match self.lookup_in_locale(self.fallback_locale, key) {
        Some(v2) => v2
        None => key
      }
  }
  match params {
    Some(p) => interpolate_params(resolved, p)
    None => resolved
  }
}

///|
/// CLDR-style pluralized lookup resolving `"{key_base}.zero"`, `"{key_base}.one"`,
/// or `"{key_base}.other"` in the active locale (falling back to `.other` within the
/// active locale before checking `fallback_locale`, and finally `key_base`).
/// Automatically interpolates `"{count}"` alongside any additional `params`.
pub fn I18nCatalog::t_plural(
  self : I18nCatalog,
  key_base : String,
  count : Int32,
  params? : Map[String, String],
) -> String {
  let loc = self.locale.get()
  let form = if count == 0 {
    "zero"
  } else if count == 1 {
    "one"
  } else {
    "other"
  }
  let exact_key = "\{key_base}.\{form}"
  let other_key = "\{key_base}.other"
  let resolve_in = fn(target_loc : String) -> String? {
    match self.lookup_in_locale(target_loc, exact_key) {
      Some(v) => Some(v)
      None =>
        if form != "other" {
          self.lookup_in_locale(target_loc, other_key)
        } else {
          None
        }
    }
  }
  let template = match resolve_in(loc) {
    Some(v) => v
    None =>
      match resolve_in(self.fallback_locale) {
        Some(v2) => v2
        None => key_base
      }
  }
  let merged : Map[String, String] = Map([])
  merged.set("count", count.to_string())
  if params is Some(p) {
    for k, v in p {
      merged.set(k, v)
    }
  }
  interpolate_params(template, merged)
}

///|
fn pow10_int64(exp : Int32) -> Int64 {
  let mut acc : Int64 = 1L
  for _ in 0..<exp {
    acc = acc * 10L
  }
  acc
}

///|
fn pow10_double(exp : Int32) -> Double {
  let mut acc : Double = 1.0
  for _ in 0..<exp {
    acc = acc * 10.0
  }
  acc
}

///|
/// Format a numeric `value` with fixed `decimals` (0..9), `thousands_sep`, and `decimal_sep`.
/// Pure MoonBit implementation with exact rounding carry and zero `-0.00` artifacts.
pub fn format_number(
  value : Double,
  decimals~ : Int32 = 2,
  thousands_sep~ : String = ",",
  decimal_sep~ : String = ".",
) -> String {
  if value.is_nan() {
    return "NaN"
  }
  if value.is_inf() {
    return if value < 0.0 { "-Infinity" } else { "Infinity" }
  }
  let dec = if decimals < 0 { 0 } else if decimals > 9 { 9 } else { decimals }
  let is_neg = value < 0.0
  let abs_val = if is_neg { -value } else { value }
  let scale_d = pow10_double(dec)
  if abs_val * scale_d >= 9.0e18 {
    return if is_neg { "-\{abs_val.to_string()}" } else { abs_val.to_string() }
  }
  let factor = pow10_int64(dec)
  let scaled = (abs_val * scale_d + 0.5).floor().to_int64()
  let int_part = scaled / factor
  let frac_part = scaled % factor

  let raw_int = int_part.to_string()
  let int_chars = raw_int.to_array()
  let int_len = int_chars.length()
  let buf = StringBuilder()
  if is_neg && scaled > 0L {
    buf.write_char('-')
  }
  for i in 0..<int_len {
    if i > 0 && thousands_sep.length() > 0 && (int_len - i) % 3 == 0 {
      buf.write_string(thousands_sep)
    }
    buf.write_char(int_chars[i])
  }
  if dec > 0 {
    buf.write_string(decimal_sep)
    let raw_frac = frac_part.to_string()
    let pad = dec - raw_frac.length()
    for _ in 0..<pad {
      buf.write_char('0')
    }
    buf.write_string(raw_frac)
  }
  buf.to_string()
}

///|
/// Format a monetary `amount` adapting currency symbol, decimals, and separators to
/// the active locale (`zh`, `en`, `ja`, `de`). Subscribes reactively to `self.locale`.
pub fn I18nCatalog::format_currency(
  self : I18nCatalog,
  amount : Double,
  currency~ : String = "CNY",
) -> String {
  let loc = self.locale.get().to_lower()
  let code = currency.to_upper()
  let symbol = match code {
    "CNY" | "RMB" | "JPY" => "¥"
    "USD" => "$"
    "EUR" => "€"
    "GBP" => "£"
    "KRW" => "₩"
    _ => code
  }
  let decimals : Int32 = if code == "JPY" || code == "KRW" { 0 } else { 2 }
  let is_de = loc.has_prefix("de")
  let thousands_sep = if is_de { "." } else { "," }
  let decimal_sep = if is_de { "," } else { "." }
  if amount.is_nan() {
    return if is_de {
      "NaN \{symbol}"
    } else if symbol == code {
      "\{symbol} NaN"
    } else {
      "\{symbol}NaN"
    }
  }
  if amount.is_inf() {
    let sign = if amount < 0.0 { "-" } else { "" }
    return if is_de {
      "\{sign}Infinity \{symbol}"
    } else if symbol == code {
      "\{sign}\{symbol} Infinity"
    } else {
      "\{sign}\{symbol}Infinity"
    }
  }
  let is_neg = amount < 0.0
  let abs_amount = if is_neg { -amount } else { amount }
  let formatted = format_number(
    abs_amount,
    decimals~,
    thousands_sep~,
    decimal_sep~,
  )
  let zero_threshold = if decimals == 0 { 0.5 } else { 0.005 }
  let sign = if is_neg && abs_amount >= zero_threshold { "-" } else { "" }
  if is_de {
    "\{sign}\{formatted} \{symbol}"
  } else if symbol == code {
    "\{sign}\{symbol} \{formatted}"
  } else {
    "\{sign}\{symbol}\{formatted}"
  }
}

///|
let i18n_ctx : @ui_reactive.Context[I18nCatalog?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide an `I18nCatalog` to all descendants in `render` without prop drilling.
pub fn[T] provide_i18n(catalog : I18nCatalog, render : () -> T) -> T {
  @ui_reactive.provide(i18n_ctx, Some(catalog), render)
}

///|
/// Access the nearest provided `I18nCatalog` from reactive context, or `None`.
pub fn use_i18n() -> I18nCatalog? {
  @ui_reactive.use_context(i18n_ctx)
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
