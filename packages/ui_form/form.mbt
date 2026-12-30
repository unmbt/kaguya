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
pub fn min_length(min : Int32, message? : String) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must be at least \{min} characters"
  }
  fn(v : String) { if v.length() < min { Some(msg) } else { None } }
}

///|
pub fn max_length(max : Int32, message? : String) -> (String) -> String? {
  let msg = match message {
    Some(m) => m
    None => "Must be at most \{max} characters"
  }
  fn(v : String) { if v.length() > max { Some(msg) } else { None } }
}

///|
pub fn email_format(
  message~ : String = "Invalid email address",
) -> (String) -> String? {
  fn(v : String) {
    let s = v.trim().to_owned()
    if s.length() == 0 {
      return None
    }
    if s.contains("@") && s.contains(".") {
      None
    } else {
      Some(message)
    }
  }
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
}

///|
pub fn[T] FormField::bind_node(
  self : FormField[T],
  node : @ui_dsl.Node,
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
  node
}

///|
pub fn[T] FormField::mark_touched(self : FormField[T]) -> Unit {
  self.touched.set(true)
}

///|
pub fn[T] FormField::validate(self : FormField[T]) -> Bool {
  self.touched.set(true)
  match self.validator {
    Some(check) =>
      match check(self.value.peek()) {
        Some(msg) => {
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
        self.validating.set(false)
        self.error.set(err_opt)
        @ui_protocol.end_async_task()
      })
    }
    None => ()
  }
  self.error.peek() is None
}

///|
pub fn[T : Eq] FormField::reset(self : FormField[T]) -> Unit {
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
pub fn FormController::reset_all(self : FormController) -> Unit {
  for f in self.fields {
    (f.reset)()
  }
}

///|
pub fn FormController::field_names(self : FormController) -> Array[String] {
  let out : Array[String] = []
  for f in self.fields {
    out.push(f.name)
  }
  out
}
