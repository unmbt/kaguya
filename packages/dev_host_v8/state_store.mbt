///|
/// Native host-side externalized HMR state store keyed by `(instance_path, slot_key)`.
/// Stores raw typed payloads (fast-path binary primitives and JSON structs) with `TypeTag` validation.
pub struct HostStateStore {
  entries : Map[String, (String, Bytes)]
  warnings : Array[String]
}

///|
/// Construct an empty host state store.
pub fn HostStateStore::new() -> HostStateStore {
  { entries: Map([]), warnings: [], }
}

///|
fn make_state_key(instance_path : String, slot_key : String) -> String {
  "\{instance_path}::\{slot_key}"
}

///|
/// Number of currently persisted state slots across all component instances.
pub fn HostStateStore::len(self : HostStateStore) -> Int32 {
  self.entries.length()
}

///|
/// Return non-blocking diagnostic warnings emitted on `TypeTag` mismatch resets.
pub fn HostStateStore::warnings(self : HostStateStore) -> Array[String] {
  self.warnings.copy()
}

///|
/// Clear all stored state slots and diagnostics.
pub fn HostStateStore::clear(self : HostStateStore) -> Unit {
  self.entries.clear()
  self.warnings.clear()
}

///|
/// Query a state slot with strict `type_tag` verification.
/// On mismatch, drops the stale slot, logs a diagnostic warning, and returns `TypeMismatch`.
pub fn HostStateStore::get(
  self : HostStateStore,
  instance_path : String,
  slot_key : String,
  expected_type_tag : String,
) -> @ui_reactive.StateLookup {
  let composite = make_state_key(instance_path, slot_key)
  match self.entries.get(composite) {
    Some((stored_tag, payload)) =>
      if stored_tag == expected_type_tag {
        @ui_reactive.StateLookup::Hit(payload)
      } else {
        self.entries.remove(composite)
        self.warnings.push(
          "HMR state type mismatch for \{composite} (expected \{expected_type_tag}, found \{stored_tag}); reset to initial value",
        )
        @ui_reactive.StateLookup::TypeMismatch
      }
    None => @ui_reactive.StateLookup::Miss
  }
}

///|
/// Persist a typed state payload for `(instance_path, slot_key)`.
pub fn HostStateStore::set(
  self : HostStateStore,
  instance_path : String,
  slot_key : String,
  type_tag : String,
  payload : Bytes,
) -> Unit {
  self.entries[make_state_key(instance_path, slot_key)] = (type_tag, payload)
}

///|
/// Remove a stored state slot.
pub fn HostStateStore::remove(
  self : HostStateStore,
  instance_path : String,
  slot_key : String,
) -> Unit {
  self.entries.remove(make_state_key(instance_path, slot_key))
}

///|
/// Handle a wire request coming from Guest `globalThis.__host_state_op(op, byte_len)`.
/// For `STATE_OP_GET`, writes found payload bytes into `evt_buf` and returns byte length (`>= 0`),
/// `-1` on miss, `-2` on type mismatch, or `-3` on malformed request / overflow.
pub fn HostStateStore::handle_wire_op(
  self : HostStateStore,
  op : Int32,
  req_bytes : Bytes,
  evt_buf : @v8.V8Buffer,
) -> Int32 {
  if op == @ui_reactive.STATE_OP_GET {
    match @ui_reactive.decode_state_get_request(req_bytes) {
      Some((path, slot, tag)) =>
        match self.get(path, slot, tag) {
          Hit(payload) => {
            if payload.length() > evt_buf.length() {
              return -3
            }
            evt_buf.write_bytes(payload, offset=0) catch {
              _ => return -3
            }
            payload.length()
          }
          Miss => -1
          TypeMismatch => -2
        }
      None => -3
    }
  } else if op == @ui_reactive.STATE_OP_SET {
    match @ui_reactive.decode_state_set_request(req_bytes) {
      Some((path, slot, tag, payload)) => {
        self.set(path, slot, tag, payload)
        0
      }
      None => -3
    }
  } else if op == @ui_reactive.STATE_OP_REMOVE {
    match @ui_reactive.decode_state_remove_request(req_bytes) {
      Some((path, slot)) => {
        self.remove(path, slot)
        0
      }
      None => -3
    }
  } else {
    -3
  }
}
