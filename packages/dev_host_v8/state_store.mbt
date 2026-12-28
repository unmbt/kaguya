///|
priv struct StateEntry {
  type_tag : String
  payload : Bytes
  mut last_epoch : UInt32
}

///|
/// Native host-side externalized HMR state store keyed by `(instance_path, slot_key)`.
/// Stores raw typed payloads (fast-path binary primitives and JSON structs) with `TypeTag` validation
/// and epoch-based orphan slot garbage collection (ADR-007).
pub struct HostStateStore {
  priv entries : Map[String, StateEntry]
  warnings : Array[String]
  mut current_epoch : UInt32
}

///|
/// Construct an empty host state store.
pub fn HostStateStore::new() -> HostStateStore {
  { entries: Map([]), warnings: [], current_epoch: 1U, }
}

///|
/// Return the active HMR epoch tracked by this state store.
pub fn HostStateStore::current_epoch(self : HostStateStore) -> UInt32 {
  self.current_epoch
}

///|
/// Synchronize the active HMR epoch used to stamp state slot accesses.
pub fn HostStateStore::set_epoch(self : HostStateStore, epoch : UInt32) -> Unit {
  self.current_epoch = epoch
}

///|
/// Advance the active HMR epoch by 1 and return the new epoch number.
pub fn HostStateStore::bump_epoch(self : HostStateStore) -> UInt32 {
  self.current_epoch = self.current_epoch + 1U
  self.current_epoch
}

///|
/// Garbage-collect orphan state slots not accessed for more than `max_age` HMR epochs
/// (`entry.last_epoch + max_age < current_epoch`).
/// Typically invoked after a full remount / silent Context recycle where all live components
/// have just refreshed their active slots. Returns the number of pruned slots.
pub fn HostStateStore::prune_stale_slots(
  self : HostStateStore,
  max_age~ : UInt32 = 2U,
) -> Int32 {
  if self.current_epoch <= max_age {
    return 0
  }
  let cutoff = self.current_epoch - max_age
  let to_remove : Array[String] = []
  self.entries.each(fn(k, entry) {
    if entry.last_epoch < cutoff {
      to_remove.push(k)
    }
  })
  for k in to_remove {
    self.entries.remove(k)
  }
  to_remove.length()
}

///|
/// Garbage-collect stale state slots belonging specifically to a re-executed component prefix
/// (preserving untouched mounted sibling components during partial HMR swaps).
pub fn HostStateStore::prune_stale_for_prefix(
  self : HostStateStore,
  prefix : String,
  max_age~ : UInt32 = 2U,
) -> Int32 {
  if self.current_epoch <= max_age || prefix.length() == 0 {
    return 0
  }
  let cutoff = self.current_epoch - max_age
  let to_remove : Array[String] = []
  self.entries.each(fn(k, entry) {
    if k.contains(prefix) && entry.last_epoch < cutoff {
      to_remove.push(k)
    }
  })
  for k in to_remove {
    self.entries.remove(k)
  }
  to_remove.length()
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
  self.current_epoch = 1U
}

///|
fn base_type_tag(tag : String) -> String {
  let sb = StringBuilder()
  for ch in tag {
    if ch == '@' {
      break
    }
    sb.write_char(ch)
  }
  sb.to_string()
}

///|
/// Query a state slot with strict `type_tag` (and optional `@init_hash`) verification.
/// On hit, refreshes `last_epoch` so active slots survive orphan GC.
/// On initial-value hash change (same base type) or type mismatch, drops the stale slot,
/// logs a clear diagnostic, and returns `TypeMismatch` so the signal cleanly resets.
pub fn HostStateStore::get(
  self : HostStateStore,
  instance_path : String,
  slot_key : String,
  expected_type_tag : String,
) -> @ui_reactive.StateLookup {
  let composite = make_state_key(instance_path, slot_key)
  match self.entries.get(composite) {
    Some(entry) =>
      if entry.type_tag == expected_type_tag {
        entry.last_epoch = self.current_epoch
        @ui_reactive.StateLookup::Hit(entry.payload)
      } else {
        self.entries.remove(composite)
        let old_base = base_type_tag(entry.type_tag)
        let new_base = base_type_tag(expected_type_tag)
        if old_base == new_base && old_base.length() > 0 {
          self.warnings.push(
            "HMR initial value changed for \{composite} (\{new_base}); reset to new initial value",
          )
        } else {
          self.warnings.push(
            "HMR state type mismatch for \{composite} (expected \{expected_type_tag}, found \{entry.type_tag}); reset to initial value",
          )
        }
        @ui_reactive.StateLookup::TypeMismatch
      }
    None => @ui_reactive.StateLookup::Miss
  }
}

///|
/// Persist a typed state payload for `(instance_path, slot_key)` stamped with `current_epoch`.
pub fn HostStateStore::set(
  self : HostStateStore,
  instance_path : String,
  slot_key : String,
  type_tag : String,
  payload : Bytes,
) -> Unit {
  self.entries[make_state_key(instance_path, slot_key)] = {
    type_tag,
    payload,
    last_epoch: self.current_epoch,
  }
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
