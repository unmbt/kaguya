///|
/// Signed release manifest parsed from JSON for Kaguya's optional desktop updater.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct UpdateManifest {
  version : String
  channel : String
  url : String
  sha256_hex : String
  signature_hex : String
  key_id : String
  notes : String
  mandatory : Bool
}

///|
/// Outcome of checking and verifying a signed application update manifest & payload.
#derive(Eq, Debug)
pub(all) enum UpdateVerifyResult {
  UpToDate(current~ : String)
  Verified(manifest~ : UpdateManifest)
  Rejected(reason~ : String)
}

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
/// Pure MoonBit FIPS 180-4 SHA-256 digest (32 bytes, cross-target Native/JS/Wasm).
pub fn sha256_bytes(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  // Padded length is a multiple of 64 bytes with 1 byte 0x80 + >=0 zero bytes + 8-byte big-endian length.
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let buf = FixedArray::make(total_len, b'\x00')
  for i in 0..<msg_len {
    buf[i] = data[i]
  }
  buf[msg_len] = b'\x80'
  for i in 0..<8 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 : UInt32 = 0x6a09e667U
  let mut h1 : UInt32 = 0xbb67ae85U
  let mut h2 : UInt32 = 0x3c6ef372U
  let mut h3 : UInt32 = 0xa54ff53aU
  let mut h4 : UInt32 = 0x510e527fU
  let mut h5 : UInt32 = 0x9b05688cU
  let mut h6 : UInt32 = 0x1f83d9abU
  let mut h7 : UInt32 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut offset = 0
  while offset < total_len {
    for i in 0..<16 {
      let idx = offset + i * 4
      w[i] = (buf[idx].to_uint() << 24) |
        (buf[idx + 1].to_uint() << 16) |
        (buf[idx + 2].to_uint() << 8) |
        buf[idx + 3].to_uint()
    }
    for i in 16..<64 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i in 0..<64 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    offset = offset + 64
  }

  let out = FixedArray::make(32, b'\x00')
  let hs = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i in 0..<8 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Encode `bytes` as lowercase hexadecimal text.
pub fn bytes_to_hex_lower(bytes : Bytes) -> String {
  let digits = "0123456789abcdef"
  let d_chars : Array[Char] = []
  for ch in digits {
    d_chars.push(ch)
  }
  let sb = StringBuilder(capacity=bytes.length() * 2)
  for i in 0..<bytes.length() {
    let b = bytes[i].to_int()
    sb.write_char(d_chars[(b >> 4) & 0xF])
    sb.write_char(d_chars[b & 0xF])
  }
  sb.to_string()
}

///|
/// Compute the lowercase hex SHA-256 digest of `data`.
pub fn sha256_hex(data : Bytes) -> String {
  bytes_to_hex_lower(sha256_bytes(data))
}

///|
fn parse_semver_triple(raw : String) -> (Int32, Int32, Int32)? {
  let trimmed = if raw.has_prefix("v") || raw.has_prefix("V") {
    raw[1:].to_owned()
  } else {
    raw
  }
  let core = {
    let sb = StringBuilder()
    for ch in trimmed {
      if ch == '-' || ch == '+' {
        break
      }
      sb.write_char(ch)
    }
    sb.to_string()
  }
  let parts : Array[Int32] = []
  let mut cur = 0
  let mut has_digit = false
  for ch in core {
    if ch == '.' {
      if !has_digit {
        return None
      }
      parts.push(cur)
      cur = 0
      has_digit = false
    } else if ch >= '0' && ch <= '9' {
      has_digit = true
      cur = cur * 10 + (ch.to_int() - 48)
    } else {
      return None
    }
  }
  if !has_digit {
    return None
  }
  parts.push(cur)
  if parts.length() != 3 {
    None
  } else {
    Some((parts[0], parts[1], parts[2]))
  }
}

///|
/// Compare two SemVer strings (`"1.2.3"` or `"v1.2.3"`).
/// Returns `-1` if `a < b`, `0` if `a == b`, `1` if `a > b` (`None` if malformed).
pub fn compare_semver(a : String, b : String) -> Int32? {
  match (parse_semver_triple(a), parse_semver_triple(b)) {
    (Some((a0, a1, a2)), Some((b0, b1, b2))) =>
      if a0 != b0 {
        Some(if a0 < b0 { -1 } else { 1 })
      } else if a1 != b1 {
        Some(if a1 < b1 { -1 } else { 1 })
      } else if a2 != b2 {
        Some(if a2 < b2 { -1 } else { 1 })
      } else {
        Some(0)
      }
    _ => None
  }
}

///|
/// Canonical byte string signed by the release authority for an `UpdateManifest`.
pub fn UpdateManifest::signing_payload(self : UpdateManifest) -> Bytes {
  let canonical = "kaguya-update-v1\nversion=\{self.version}\nchannel=\{self.channel}\nurl=\{self.url}\nsha256=\{self.sha256_hex}\nkey_id=\{self.key_id}\n"
  @utf8.encode(canonical)
}

///|
/// Signed desktop application updater verifying SemVer monotonicity, release signature,
/// HTTPS transport policy, and artifact SHA-256 integrity before staging.
pub struct SignedUpdater {
  current_version : String
  channel : String
  allow_http_localhost : Bool
  verify_signature : (Bytes, String, String) -> Bool
}

///|
/// Construct a `SignedUpdater` pinned to `current_version`, `channel`, and a cryptographic
/// signature verifier `(canonical_payload, signature_hex, key_id) -> Bool`.
pub fn SignedUpdater::new(
  current_version~ : String,
  channel~ : String = "stable",
  allow_http_localhost~ : Bool = false,
  verify_signature~ : (Bytes, String, String) -> Bool,
) -> SignedUpdater {
  { current_version, channel, allow_http_localhost, verify_signature, }
}

///|
/// Parse and verify a signed `UpdateManifest` JSON string plus downloaded artifact `payload`.
/// Rejects downgrades, channel mismatches, non-HTTPS URLs, invalid signatures, and SHA-256 mismatches.
pub fn SignedUpdater::verify_manifest_and_artifact(
  self : SignedUpdater,
  manifest_json : String,
  artifact_bytes : Bytes,
) -> UpdateVerifyResult {
  let parsed : UpdateManifest = try {
    let j = @json.parse(manifest_json)
    @json.from_json(j)
  } catch {
    err =>
      return UpdateVerifyResult::Rejected(
        reason="invalid manifest JSON: \{err}",
      )
  }
  if parsed.channel != self.channel {
    return UpdateVerifyResult::Rejected(
      reason="channel mismatch: expected '\{self.channel}', got '\{parsed.channel}'",
    )
  }
  let url_ok = parsed.url.has_prefix("https://") ||
    (
      self.allow_http_localhost &&
      (
        parsed.url.has_prefix("http://127.0.0.1") ||
        parsed.url.has_prefix("http://localhost")
      )
    )
  if !url_ok {
    return UpdateVerifyResult::Rejected(
      reason="insecure update URL (https:// required): '\{parsed.url}'",
    )
  }
  match compare_semver(parsed.version, self.current_version) {
    None =>
      return UpdateVerifyResult::Rejected(
        reason="invalid semver in manifest: '\{parsed.version}'",
      )
    Some(cmp) if cmp <= 0 =>
      return UpdateVerifyResult::UpToDate(current=self.current_version)
    Some(_) => ()
  }
  if !(self.verify_signature)(
      parsed.signing_payload(),
      parsed.signature_hex,
      parsed.key_id,
    ) {
    return UpdateVerifyResult::Rejected(
      reason="manifest signature verification failed (key_id='\{parsed.key_id}')",
    )
  }
  let actual_sha = sha256_hex(artifact_bytes)
  if actual_sha != parsed.sha256_hex.to_lower() {
    return UpdateVerifyResult::Rejected(
      reason="artifact SHA-256 mismatch: expected \{parsed.sha256_hex}, got \{actual_sha}",
    )
  }
  UpdateVerifyResult::Verified(manifest=parsed)
}
