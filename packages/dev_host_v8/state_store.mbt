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
/// Read-only decoded snapshot of a single persisted `HostStateStore` entry for Agent/Dev inspection.
#derive(Eq, Debug)
pub(all) struct StateEntrySnapshot {
  instance_path : String
  slot_key : String
  type_tag : String
  base_type : String
  decoded_value : String
  byte_len : Int32
  last_epoch : UInt32
}

///|
fn split_composite_state_key(composite : String) -> (String, String) {
  let bytes = @utf8.encode(composite)
  let len = bytes.length()
  let mut split_at = -1
  for i in 0..<(len - 1) {
    if bytes[i] == b':' && bytes[i + 1] == b':' {
      split_at = i
    }
  }
  if split_at < 0 {
    return ("", composite)
  }
  let left = @utf8.decode(bytes[:split_at]) catch { _ => "" }
  let right = @utf8.decode(bytes[split_at + 2:]) catch { _ => "" }
  (left, right)
}

///|
fn decode_u32_le(data : Bytes) -> UInt32? {
  if data.length() != 4 {
    return None
  }
  Some(
    data[0].to_uint() |
    (data[1].to_uint() << 8) |
    (data[2].to_uint() << 16) |
    (data[3].to_uint() << 24),
  )
}

///|
fn decode_u64_le(data : Bytes) -> UInt64? {
  if data.length() != 8 {
    return None
  }
  let mut acc = 0UL
  for shift in 0..<8 {
    acc = acc | (data[shift].to_uint64() << (shift * 8))
  }
  Some(acc)
}

///|
fn decode_payload_readable(base_type : String, payload : Bytes) -> String {
  match base_type {
    "Bool" =>
      if payload.length() == 1 {
        if payload[0] != b'\x00' {
          "true"
        } else {
          "false"
        }
      } else {
        "<invalid Bool len=\{payload.length()}>"
      }
    "Int32" =>
      match decode_u32_le(payload) {
        Some(u) => "\{u.reinterpret_as_int()}"
        None => "<invalid Int32 len=\{payload.length()}>"
      }
    "Int64" =>
      match decode_u64_le(payload) {
        Some(u) => "\{u.reinterpret_as_int64()}"
        None => "<invalid Int64 len=\{payload.length()}>"
      }
    "Double" =>
      match decode_u64_le(payload) {
        Some(u) => "\{u.reinterpret_as_double()}"
        None => "<invalid Double len=\{payload.length()}>"
      }
    "String" =>
      @utf8.decode(payload[:]) catch {
        _ => "<invalid utf8 len=\{payload.length()}>"
      }
    "Bytes" => "<bytes len=\{payload.length()}>"
    _ => {
      let as_text = @utf8.decode(payload[:]) catch { _ => "" }
      if as_text.length() > 0 {
        as_text
      } else {
        "<binary type=\{base_type} len=\{payload.length()}>"
      }
    }
  }
}

///|
/// Return a read-only, type-decoded snapshot of persisted `HostStateStore` slots,
/// optionally filtered by `prefix` (matching `instance_path` or `slot_key`).
pub fn HostStateStore::snapshot_entries(
  self : HostStateStore,
  prefix~ : String = "",
) -> Array[StateEntrySnapshot] {
  let out : Array[StateEntrySnapshot] = []
  self.entries.each(fn(composite, entry) {
    let (instance_path, slot_key) = split_composite_state_key(composite)
    if prefix.length() > 0 &&
      !instance_path.contains(prefix) &&
      !slot_key.contains(prefix) {
      return
    }
    let btype = base_type_tag(entry.type_tag)
    let decoded_value = decode_payload_readable(btype, entry.payload)
    out.push({
      instance_path,
      slot_key,
      type_tag: entry.type_tag,
      base_type: btype,
      decoded_value,
      byte_len: entry.payload.length(),
      last_epoch: entry.last_epoch,
    })
  })
  out.sort_by(fn(a, b) {
    let c1 = a.instance_path.compare(b.instance_path)
    if c1 != 0 {
      c1
    } else {
      a.slot_key.compare(b.slot_key)
    }
  })
  out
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
