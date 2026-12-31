///|
/// Phase 15B: Field-level reactive form validation controller (`use_form`) with
/// dirty tracking, sync/async validation, auto-focus on first invalid field,
/// and `A11Y_STATE_INVALID` propagation.
///
/// 100% pure MoonBit dual-target package (0B Release overhead when unused).

///|
pub fn required(
  message~ : String = "This field is required",
) -> (String) -> String? {
  fn(v : String) {
    if v.trim().to_owned().length() == 0 {
      Some(message)
    } else {
      None
    }
  }
}

///|
fn count_codepoints(s : String) -> Int32 {
  let mut n = 0
  for _ in s {
    n = n + 1
  }
  n
}

///|
pub fn min_length(min : Int32, message? : String) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must be at least \{min} characters"
  }
  fn(v : String) { if count_codepoints(v) < min { Some(msg) } else { None } }
}

///|
pub fn max_length(max : Int32, message? : String) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must be at most \{max} characters"
  }
  fn(v : String) { if count_codepoints(v) > max { Some(msg) } else { None } }
}

///|
fn is_ascii_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_ascii_alnum(c : Char) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c)
}

///|
fn is_whitespace_char(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn is_email_local_char(c : Char) -> Bool {
  is_ascii_alnum(c) ||
  c == '.' ||
  c == '!' ||
  c == '#' ||
  c == '$' ||
  c == '%' ||
  c == '&' ||
  c == '\'' ||
  c == '*' ||
  c == '+' ||
  c == '-' ||
  c == '/' ||
  c == '=' ||
  c == '?' ||
  c == '^' ||
  c == '_' ||
  c == '`' ||
  c == '{' ||
  c == '|' ||
  c == '}' ||
  c == '~'
}

///|
fn is_valid_domain_host(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> Bool {
  let len = end - start
  if len < 3 || len > 253 {
    return false
  }
  if chars[start] == '.' || chars[end - 1] == '.' {
    return false
  }
  let mut label_start = start
  let mut dot_count = 0
  let mut last_label_start = start
  let mut i = start
  while i <= end {
    if i == end || chars[i] == '.' {
      let label_len = i - label_start
      if label_len == 0 || label_len > 63 {
        return false
      }
      if chars[label_start] == '-' || chars[i - 1] == '-' {
        return false
      }
      for j in label_start..<i {
        let ch = chars[j]
        if !(is_ascii_alnum(ch) || ch == '-') {
          return false
        }
      }
      last_label_start = label_start
      if i < end {
        dot_count += 1
      }
      label_start = i + 1
    }
    i += 1
  }
  if dot_count == 0 {
    return false
  }
  // TLD must be >= 2 ASCII letters.
  let tld_len = end - last_label_start
  if tld_len < 2 {
    return false
  }
  for j in last_label_start..<end {
    if !is_ascii_alpha(chars[j]) {
      return false
    }
  }
  true
}

///|
fn is_valid_ipv4_host(chars : Array[Char], start : Int32, end : Int32) -> Bool {
  let mut octet_count = 0
  let mut i = start
  while i < end {
    let seg_start = i
    let mut val = 0
    let mut digits = 0
    while i < end && chars[i] != '.' {
      if !is_ascii_digit(chars[i]) {
        return false
      }
      val = val * 10 + (chars[i].to_int() - '0'.to_int())
      digits += 1
      if digits > 3 || val > 255 {
        return false
      }
      i += 1
    }
    if digits == 0 || (digits > 1 && chars[seg_start] == '0') {
      return false
    }
    octet_count += 1
    if i < end {
      if chars[i] != '.' || i + 1 == end {
        return false
      }
      i += 1
    }
  }
  octet_count == 4
}

///|
fn parse_decimal_number(raw : String) -> Double? {
  let trimmed = raw.trim().to_owned()
  let chars = trimmed.to_array()
  let len = chars.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut sign = 1.0
  if chars[0] == '-' {
    sign = -1.0
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  if i >= len {
    return None
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 1.0
  let mut seen_dot = false
  let mut seen_digit = false
  while i < len {
    let c = chars[i]
    if is_ascii_digit(c) {
      seen_digit = true
      let d = (c.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_scale = frac_scale * 10.0
        frac_part = frac_part + d / frac_scale
      } else {
        int_part = int_part * 10.0 + d
      }
    } else if c == '.' && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    i += 1
  }
  if !seen_digit {
    None
  } else {
    Some(sign * (int_part + frac_part))
  }
}

///|
/// Strict RFC-lite email validator (`local@domain.tld`) with zero regex dependency.
/// Allows empty input (compose with `required()` when non-empty is required).
pub fn email_format(
  message~ : String = "Invalid email address",
) -> (String) -> String? {
  fn(v : String) {
    let s = v.trim().to_owned()
    if s.length() == 0 {
      return None
    }
    let chars = s.to_array()
    let len = chars.length()
    let mut at_idx = -1
    for i in 0..<len {
      let c = chars[i]
      if is_whitespace_char(c) {
        return Some(message)
      }
      if c == '@' {
        if at_idx >= 0 {
          return Some(message)
        }
        at_idx = i
      }
    }
    if at_idx <= 0 || at_idx > 64 || at_idx >= len - 1 {
      return Some(message)
    }
    if chars[0] == '.' || chars[at_idx - 1] == '.' {
      return Some(message)
    }
    let mut prev_dot = false
    for i in 0..<at_idx {
      let c = chars[i]
      if !is_email_local_char(c) {
        return Some(message)
      }
      if c == '.' {
        if prev_dot {
          return Some(message)
        }
        prev_dot = true
      } else {
        prev_dot = false
      }
    }
    if is_valid_domain_host(chars, at_idx + 1, len) {
      None
    } else {
      Some(message)
    }
  }
}

///|
/// Validate `http://` or `https://` URLs with a valid hostname (domain, `localhost`, or IPv4)
/// and optional `:port`. Allows empty input (compose with `required()` when needed).
pub fn url_format(message~ : String = "Invalid URL") -> (String) -> String? {
  fn(v : String) {
    let s = v.trim().to_owned()
    if s.length() == 0 {
      return None
    }
    let chars = s.to_array()
    let len = chars.length()
    for c in chars {
      if is_whitespace_char(c) {
        return Some(message)
      }
    }
    let lower_ascii = fn(c : Char) -> Char {
      if c >= 'A' && c <= 'Z' {
        Int32::unsafe_to_char(c.to_int() + 32)
      } else {
        c
      }
    }
    let has_prefix_ci = fn(prefix : String) -> Bool {
      let p = prefix.to_array()
      if len < p.length() {
        return false
      }
      for i in 0..<p.length() {
        if lower_ascii(chars[i]) != p[i] {
          return false
        }
      }
      true
    }
    let host_start = if has_prefix_ci("https://") {
      8
    } else if has_prefix_ci("http://") {
      7
    } else {
      return Some(message)
    }
    if host_start >= len {
      return Some(message)
    }
    // Extract authority slice up to '/', '?', or '#'.
    let mut auth_end = host_start
    while auth_end < len &&
          chars[auth_end] != '/' &&
          chars[auth_end] != '?' &&
          chars[auth_end] != '#' {
      auth_end += 1
    }
    if auth_end <= host_start {
      return Some(message)
    }
    // Split optional `:port`.
    let mut colon_idx = -1
    for i in host_start..<auth_end {
      if chars[i] == ':' {
        if colon_idx >= 0 {
          return Some(message)
        }
        colon_idx = i
      }
    }
    let host_end = if colon_idx >= 0 { colon_idx } else { auth_end }
    if colon_idx >= 0 {
      let port_start = colon_idx + 1
      if port_start >= auth_end || auth_end - port_start > 5 {
        return Some(message)
      }
      let mut port = 0
      for i in port_start..<auth_end {
        if !is_ascii_digit(chars[i]) {
          return Some(message)
        }
        port = port * 10 + (chars[i].to_int() - '0'.to_int())
      }
      if port < 1 || port > 65535 {
        return Some(message)
      }
    }
    if host_end <= host_start {
      return Some(message)
    }
    // Check `localhost` (case-insensitive)
    let is_localhost = {
      let lh = "localhost".to_array()
      if host_end - host_start == lh.length() {
        let mut ok = true
        for i in 0..<lh.length() {
          if lower_ascii(chars[host_start + i]) != lh[i] {
            ok = false
            break
          }
        }
        ok
      } else {
        false
      }
    }
    if is_localhost ||
      is_valid_domain_host(chars, host_start, host_end) ||
      is_valid_ipv4_host(chars, host_start, host_end) {
      None
    } else {
      Some(message)
    }
  }
}

///|
/// Parse a numeric string (int or decimal float) and ensure `min <= val <= max`.
/// Allows empty input (compose with `required()` when non-empty is required).
pub fn numeric_range(
  min~ : Double,
  max~ : Double,
  message? : String,
) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must be between \{min} and \{max}"
  }
  fn(v : String) {
    let trimmed = v.trim().to_owned()
    if trimmed.length() == 0 {
      return None
    }
    match parse_decimal_number(trimmed) {
      Some(num) => if num >= min && num <= max { None } else { Some(msg) }
      None => Some(msg)
    }
  }
}

///|
/// Cross-field equality validator (e.g. confirm password matching password signal).
/// Uses `other_sig.peek()` so validation stays free of untracked reactive reads.
pub fn matches_field(
  other_name : String,
  other_sig : @ui_reactive.Signal[String],
  message? : String,
) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must match \{other_name}"
  }
  fn(v : String) { if v == other_sig.peek() { None } else { Some(msg) } }
}

///|
/// Ensure a non-empty string parses as a signed whole integer (`-?[0-9]+`).
pub fn integer_only(
  message~ : String = "Must be a whole number",
) -> (String) -> String? {
  fn(v : String) {
    let trimmed = v.trim().to_owned()
    if trimmed.length() == 0 {
      return None
    }
    let chars = trimmed.to_array()
    let len = chars.length()
    let start = if chars[0] == '-' || chars[0] == '+' { 1 } else { 0 }
    if start >= len {
      return Some(message)
    }
    for i in start..<len {
      if !is_ascii_digit(chars[i]) {
        return Some(message)
      }
    }
    None
  }
}

///|
/// Ensure a non-empty string contains only ASCII letters and digits (`[A-Za-z0-9]+`).
pub fn alphanumeric(
  message~ : String = "Only letters and numbers are allowed",
) -> (String) -> String? {
  fn(v : String) {
    let trimmed = v.trim().to_owned()
    if trimmed.length() == 0 {
      return None
    }
    for c in trimmed {
      if !is_ascii_alnum(c) {
        return Some(message)
      }
    }
    None
  }
}

///|
/// Wrap any predicate into a typed validator returning `None` when `pred(v)` holds.
pub fn[T] custom_rule(pred : (T) -> Bool, message : String) -> (T) -> String? {
  fn(v : T) { if pred(v) { None } else { Some(message) } }
}

///|
pub fn[T] compose_validators(
  validators : Array[(T) -> String?],
) -> (T) -> String? {
  fn(v : T) {
    for check in validators {
      match check(v) {
        Some(err) => return Some(err)
        None => ()
      }
    }
    None
  }
}

///|
/// A single reactive form field backed by a `Signal[T]` (including `Signal::lens`).
pub struct FormField[T] {
  name : String
  value : @ui_reactive.Signal[T]
  error : @ui_reactive.Signal[String?]
  touched : @ui_reactive.Signal[Bool]
  dirty : @ui_reactive.Memo[Bool]
  validating : @ui_reactive.Signal[Bool]
  priv initial : T
  priv validator : ((T) -> String?)?
  priv async_validator : ((T, (String?) -> Unit) -> Unit)?
  priv mut bound_node : @ui_protocol.NodeId?
  priv mut async_gen : Int32
}

///|
pub fn[T] FormField::bind_node(
  self : FormField[T],
  node : @ui_dsl.Node,
  validate_on_blur~ : Bool = false,
) -> @ui_dsl.Node {
  self.bound_node = Some(node.id)
  let _ = @ui_reactive.use_effect(fn() {
    match self.error.get() {
      Some(msg) =>
        @ui_protocol.emit_set_semantics(node.id, {
          ..@ui_protocol.A11yProps::empty(),
          description: Some(msg),
          state_bits: Some(
            @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_INVALID,
          ),
        })
      None =>
        @ui_protocol.emit_set_semantics(node.id, {
          ..@ui_protocol.A11yProps::empty(),
          description: Some(""),
          state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
        })
    }
  })
  if validate_on_blur {
    let blur_hid = @ui_protocol.register_handler(fn(evt) {
      if evt is @ui_protocol.EventFrame::Focus(focused=false) {
        let _ = self.validate_on_blur()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id,
      @ui_protocol.EventKind::FocusChange,
      blur_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(blur_hid) })
  }
  node
}

///|
pub fn[T] FormField::mark_touched(self : FormField[T]) -> Unit {
  self.touched.set(true)
}

///|
/// Blur validation helper: marks the field touched and runs sync/async validation.
pub fn[T] FormField::validate_on_blur(self : FormField[T]) -> Bool {
  self.mark_touched()
  self.validate()
}

///|
pub fn[T] FormField::validate(self : FormField[T]) -> Bool {
  self.touched.set(true)
  self.async_gen = self.async_gen + 1
  let gen = self.async_gen
  match self.validator {
    Some(check) =>
      match check(self.value.peek()) {
        Some(msg) => {
          self.validating.set(false)
          self.error.set(Some(msg))
          return false
        }
        None => self.error.set(None)
      }
    None => self.error.set(None)
  }
  match self.async_validator {
    Some(async_check) => {
      self.validating.set(true)
      @ui_protocol.begin_async_task()
      async_check(self.value.peek(), fn(err_opt) {
        if self.async_gen == gen {
          self.validating.set(false)
          self.error.set(err_opt)
        }
        @ui_protocol.end_async_task()
      })
    }
    None => self.validating.set(false)
  }
  self.error.peek() is None
}

///|
pub fn[T : Eq] FormField::reset(self : FormField[T]) -> Unit {
  self.async_gen = self.async_gen + 1
  self.value.set(self.initial)
  self.error.set(None)
  self.touched.set(false)
  self.validating.set(false)
}

///|
priv struct ErasedField {
  name : String
  validate : () -> Bool
  is_dirty : () -> Bool
  is_valid : () -> Bool
  reset : () -> Unit
  focus_node : () -> @ui_protocol.NodeId?
}

///|
/// Coordinates multiple typed `FormField[T]` instances for form-level dirty
/// detection, validation, auto-focus on first error, and submission.
pub struct FormController {
  submitted_count : @ui_reactive.Signal[Int32]
  priv fields : Array[ErasedField]
}

///|
pub fn use_form() -> FormController {
  { submitted_count: @ui_reactive.use_signal(0), fields: [], }
}

///|
pub fn[T : Eq] FormController::register_signal(
  self : FormController,
  name : String,
  signal : @ui_reactive.Signal[T],
  initial : T,
  validator? : (T) -> String?,
  async_validator? : (T, (String?) -> Unit) -> Unit,
) -> FormField[T] {
  let dirty = @ui_reactive.use_memo(fn() { signal.get() != initial })
  let field : FormField[T] = {
    name,
    value: signal,
    error: @ui_reactive.use_signal(None),
    touched: @ui_reactive.use_signal(false),
    dirty,
    validating: @ui_reactive.use_signal(false),
    initial,
    validator,
    async_validator,
    bound_node: None,
    async_gen: 0,
  }
  self.fields.push({
    name,
    validate: fn() { field.validate() },
    is_dirty: fn() { field.dirty.get() },
    is_valid: fn() { field.error.get() is None },
    reset: fn() { field.reset() },
    focus_node: fn() { field.bound_node },
  })
  field
}

///|
pub fn[T : Eq] FormController::field(
  self : FormController,
  name : String,
  initial : T,
  validator? : (T) -> String?,
  async_validator? : (T, (String?) -> Unit) -> Unit,
) -> FormField[T] {
  let sig = @ui_reactive.use_signal(initial)
  self.register_signal(name, sig, initial, validator?, async_validator?)
}

///|
pub fn FormController::is_dirty(self : FormController) -> Bool {
  for f in self.fields {
    if (f.is_dirty)() {
      return true
    }
  }
  false
}

///|
pub fn FormController::is_valid(self : FormController) -> Bool {
  for f in self.fields {
    if !(f.is_valid)() {
      return false
    }
  }
  true
}

///|
pub fn FormController::validate_all(self : FormController) -> Bool {
  let mut all_ok = true
  let mut first_invalid_node : @ui_protocol.NodeId? = None
  for f in self.fields {
    let ok = (f.validate)()
    if !ok {
      all_ok = false
      if first_invalid_node is None {
        first_invalid_node = (f.focus_node)()
      }
    }
  }
  match first_invalid_node {
    Some(nid) => @ui_protocol.request_focus(nid)
    None => ()
  }
  all_ok
}

///|
pub fn FormController::submit(
  self : FormController,
  on_valid : () -> Unit,
) -> Bool {
  self.submitted_count.update(fn(c) { c + 1 })
  if self.validate_all() {
    on_valid()
    true
  } else {
    false
  }
}

///|
/// Reset every registered field to its initial value, clear errors & touched state,
/// and reset `submitted_count` back to `0`.
pub fn FormController::reset_all(self : FormController) -> Unit {
  for f in self.fields {
    (f.reset)()
  }
  self.submitted_count.set(0)
}

///|
pub fn FormController::field_names(self : FormController) -> Array[String] {
  let out : Array[String] = []
  for f in self.fields {
    out.push(f.name)
  }
  out
}
