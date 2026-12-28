///|
/// External state store operation opcodes for `__host_state_op(op, byte_len)`.
pub const STATE_OP_GET : Int32 = 1

///|
pub const STATE_OP_SET : Int32 = 2

///|
pub const STATE_OP_REMOVE : Int32 = 3

///|
/// Result of querying an externalized HMR state slot.
#derive(Eq, Debug)
pub(all) enum StateLookup {
  Hit(Bytes)
  Miss
  TypeMismatch
}

///|
/// In-process externalized state store hook for testing or custom runtimes.
pub(all) struct StateStoreHook {
  get : (String, String, String) -> StateLookup
  set : (String, String, String, Bytes) -> Unit
  remove : (String, String) -> Unit
}

///|
priv struct StateHookSlot {
  mut hook : StateStoreHook?
}

///|
let state_hook_slot : StateHookSlot = { hook: None, }

///|
/// Install a custom externalized state store hook (e.g. for deterministic tests).
pub fn set_state_store_hook(hook : StateStoreHook) -> Unit {
  state_hook_slot.hook = Some(hook)
}

///|
/// Clear any installed custom externalized state store hook.
pub fn clear_state_store_hook() -> Unit {
  state_hook_slot.hook = None
}

///|
/// Codec trait for values persisted across HMR via the externalized state store.
pub(open) trait StateCodec {
  fn state_type_tag(Self) -> String
  fn encode_state(Self) -> Bytes
  fn decode_state(Self, Bytes) -> Self?
}

///|
fn write_u16_le(buf : Buffer, v : Int32) -> Unit {
  let clamped = if v < 0 { 0 } else if v > 65535 { 65535 } else { v }
  buf.write_byte((clamped & 0xFF).to_byte())
  buf.write_byte(((clamped >> 8) & 0xFF).to_byte())
}

///|
fn write_u32_le(buf : Buffer, v : UInt32) -> Unit {
  buf.write_byte((v & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn write_u64_le(buf : Buffer, v : UInt64) -> Unit {
  for shift in 0..<8 {
    let b = ((v >> (shift * 8)) & 0xFFUL).to_int().to_byte()
    buf.write_byte(b)
  }
}

///|
fn read_u16_le(data : Bytes, off : Int32) -> Int32? {
  if off < 0 || off + 2 > data.length() {
    return None
  }
  Some(data[off].to_int() | (data[off + 1].to_int() << 8))
}

///|
fn read_u32_le(data : Bytes, off : Int32) -> UInt32? {
  if off < 0 || off + 4 > data.length() {
    return None
  }
  Some(
    data[off].to_uint() |
    (data[off + 1].to_uint() << 8) |
    (data[off + 2].to_uint() << 16) |
    (data[off + 3].to_uint() << 24),
  )
}

///|
fn read_u64_le(data : Bytes, off : Int32) -> UInt64? {
  if off < 0 || off + 8 > data.length() {
    return None
  }
  let mut acc = 0UL
  for shift in 0..<8 {
    acc = acc | (data[off + shift].to_uint64() << (shift * 8))
  }
  Some(acc)
}

///|
fn write_len_str_u16(buf : Buffer, s : String) -> Unit {
  let encoded = @utf8.encode(s)
  let len = if encoded.length() > 65535 { 65535 } else { encoded.length() }
  write_u16_le(buf, len)
  buf.write_bytesview(encoded[:len])
}

///|
fn read_len_str_u16(data : Bytes, off : Int32) -> (String, Int32)? {
  let len = match read_u16_le(data, off) {
    Some(v) => v
    None => return None
  }
  let start = off + 2
  if start + len > data.length() {
    return None
  }
  let text = @utf8.decode(data[start:start + len]) catch { _ => return None }
  Some((text, start + len))
}

///|
/// Encode a `STATE_OP_GET` wire request frame.
pub fn encode_state_get_request(
  instance_path : String,
  slot_key : String,
  type_tag : String,
) -> Bytes {
  let buf = Buffer(capacity=64)
  write_len_str_u16(buf, instance_path)
  write_len_str_u16(buf, slot_key)
  write_len_str_u16(buf, type_tag)
  buf.to_bytes()
}

///|
/// Decode a `STATE_OP_GET` wire request frame into `(instance_path, slot_key, type_tag)`.
pub fn decode_state_get_request(data : Bytes) -> (String, String, String)? {
  let (path, off1) = match read_len_str_u16(data, 0) {
    Some(v) => v
    None => return None
  }
  let (slot, off2) = match read_len_str_u16(data, off1) {
    Some(v) => v
    None => return None
  }
  let (tag, _) = match read_len_str_u16(data, off2) {
    Some(v) => v
    None => return None
  }
  Some((path, slot, tag))
}

///|
/// Encode a `STATE_OP_SET` wire request frame.
pub fn encode_state_set_request(
  instance_path : String,
  slot_key : String,
  type_tag : String,
  payload : Bytes,
) -> Bytes {
  let buf = Buffer(capacity=64 + payload.length())
  write_len_str_u16(buf, instance_path)
  write_len_str_u16(buf, slot_key)
  write_len_str_u16(buf, type_tag)
  write_u32_le(buf, payload.length().reinterpret_as_uint())
  buf.write_bytesview(payload[:])
  buf.to_bytes()
}

///|
/// Decode a `STATE_OP_SET` wire request frame into `(instance_path, slot_key, type_tag, payload)`.
pub fn decode_state_set_request(
  data : Bytes,
) -> (String, String, String, Bytes)? {
  let (path, off1) = match read_len_str_u16(data, 0) {
    Some(v) => v
    None => return None
  }
  let (slot, off2) = match read_len_str_u16(data, off1) {
    Some(v) => v
    None => return None
  }
  let (tag, off3) = match read_len_str_u16(data, off2) {
    Some(v) => v
    None => return None
  }
  let raw_len = match read_u32_le(data, off3) {
    Some(v) => v
    None => return None
  }
  if raw_len > 0x7FFF_FFFFU {
    return None
  }
  let payload_len = raw_len.reinterpret_as_int()
  let start = off3 + 4
  if start + payload_len > data.length() {
    return None
  }
  let out = FixedArray::make(payload_len, b'\x00')
  for i in 0..<payload_len {
    out[i] = data[start + i]
  }
  Some((path, slot, tag, Bytes::from_array(out)))
}

///|
/// Encode a `STATE_OP_REMOVE` wire request frame.
pub fn encode_state_remove_request(
  instance_path : String,
  slot_key : String,
) -> Bytes {
  let buf = Buffer(capacity=48)
  write_len_str_u16(buf, instance_path)
  write_len_str_u16(buf, slot_key)
  buf.to_bytes()
}

///|
/// Decode a `STATE_OP_REMOVE` wire request frame into `(instance_path, slot_key)`.
pub fn decode_state_remove_request(data : Bytes) -> (String, String)? {
  let (path, off1) = match read_len_str_u16(data, 0) {
    Some(v) => v
    None => return None
  }
  let (slot, _) = match read_len_str_u16(data, off1) {
    Some(v) => v
    None => return None
  }
  Some((path, slot))
}

///|
/// Read a state slot through the custom hook if installed, else target transport.
pub fn external_state_get(
  instance_path : String,
  slot_key : String,
  type_tag : String,
) -> StateLookup {
  match state_hook_slot.hook {
    Some(h) => (h.get)(instance_path, slot_key, type_tag)
    None => target_state_get(instance_path, slot_key, type_tag)
  }
}

///|
/// Write a state slot through the custom hook if installed, else target transport.
pub fn external_state_set(
  instance_path : String,
  slot_key : String,
  type_tag : String,
  payload : Bytes,
) -> Unit {
  match state_hook_slot.hook {
    Some(h) => (h.set)(instance_path, slot_key, type_tag, payload)
    None => target_state_set(instance_path, slot_key, type_tag, payload)
  }
}

///|
/// Remove a state slot through the custom hook if installed, else target transport.
pub fn external_state_remove(instance_path : String, slot_key : String) -> Unit {
  match state_hook_slot.hook {
    Some(h) => (h.remove)(instance_path, slot_key)
    None => target_state_remove(instance_path, slot_key)
  }
}

///|
/// Fast-path binary state codecs for primitive types.
pub impl StateCodec for Bool with fn state_type_tag(_self) {
  "Bool"
}

///|
pub impl StateCodec for Bool with fn encode_state(self) {
  Bytes::from_array([if self { b'\x01' } else { b'\x00' }])
}

///|
pub impl StateCodec for Bool with fn decode_state(_self, data) {
  if data.length() != 1 {
    None
  } else {
    Some(data[0] != b'\x00')
  }
}

///|
pub impl StateCodec for Int32 with fn state_type_tag(_self) {
  "Int32"
}

///|
pub impl StateCodec for Int32 with fn encode_state(self) {
  let buf = Buffer(capacity=4)
  write_u32_le(buf, self.reinterpret_as_uint())
  buf.to_bytes()
}

///|
pub impl StateCodec for Int32 with fn decode_state(_self, data) {
  if data.length() != 4 {
    return None
  }
  read_u32_le(data, 0).map(fn(u) { u.reinterpret_as_int() })
}

///|
pub impl StateCodec for Int64 with fn state_type_tag(_self) {
  "Int64"
}

///|
pub impl StateCodec for Int64 with fn encode_state(self) {
  let buf = Buffer(capacity=8)
  write_u64_le(buf, self.reinterpret_as_uint64())
  buf.to_bytes()
}

///|
pub impl StateCodec for Int64 with fn decode_state(_self, data) {
  if data.length() != 8 {
    return None
  }
  read_u64_le(data, 0).map(fn(u) { u.reinterpret_as_int64() })
}

///|
pub impl StateCodec for Double with fn state_type_tag(_self) {
  "Double"
}

///|
pub impl StateCodec for Double with fn encode_state(self) {
  let buf = Buffer(capacity=8)
  write_u64_le(buf, self.reinterpret_as_uint64())
  buf.to_bytes()
}

///|
pub impl StateCodec for Double with fn decode_state(_self, data) {
  if data.length() != 8 {
    return None
  }
  read_u64_le(data, 0).map(fn(u) { u.reinterpret_as_double() })
}

///|
pub impl StateCodec for String with fn state_type_tag(_self) {
  "String"
}

///|
pub impl StateCodec for String with fn encode_state(self) {
  @utf8.encode(self)
}

///|
pub impl StateCodec for String with fn decode_state(_self, data) {
  let text = @utf8.decode(data[:]) catch { _ => return None }
  Some(text)
}

///|
pub impl StateCodec for Bytes with fn state_type_tag(_self) {
  "Bytes"
}

///|
pub impl StateCodec for Bytes with fn encode_state(self) {
  self
}

///|
pub impl StateCodec for Bytes with fn decode_state(_self, data) {
  Some(data)
}

///|
/// Return whether externalized state persistence is active (JS dev host or custom hook).
fn has_active_external_store() -> Bool {
  state_hook_slot.hook is Some(_) || target_store_is_external()
}
