///|
/// Structured representation of a parsed URL / desktop Deep Link
/// (`scheme://host/a/b?k=v#fragment` or `/a/b?k=v#fragment`).
#derive(Eq, Debug)
pub(all) struct ParsedUrl {
  scheme : String
  host : String
  path : String
  segments : Array[String]
  query : Map[String, String]
  fragment : String
}

///|
fn hex_nibble(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
fn decode_percent(s : String) -> String {
  let chars = s.to_array()
  let buf = StringBuilder()
  let mut i = 0
  let len = chars.length()
  while i < len {
    let c = chars[i]
    if c == '+' {
      buf.write_char(' ')
      i += 1
    } else if c == '%' && i + 2 < len {
      match (hex_nibble(chars[i + 1]), hex_nibble(chars[i + 2])) {
        (Some(hi), Some(lo)) => {
          let code = hi * 16 + lo
          if code >= 0 && code <= 127 {
            buf.write_char(Int32::unsafe_to_char(code))
            i += 3
          } else {
            buf.write_char(c)
            i += 1
          }
        }
        _ => {
          buf.write_char(c)
          i += 1
        }
      }
    } else {
      buf.write_char(c)
      i += 1
    }
  }
  buf.to_string()
}

///|
fn split_path_segments(path : String) -> Array[String] {
  let out : Array[String] = []
  for part in path.split("/") {
    let seg = part.to_owned()
    if !seg.is_empty() {
      out.push(decode_percent(seg))
    }
  }
  out
}

///|
fn split_once_char(s : String, sep : Char) -> (String, String?) {
  let chars = s.to_array()
  let len = chars.length()
  for i in 0..<len {
    if chars[i] == sep {
      let left = StringBuilder()
      for j in 0..<i {
        left.write_char(chars[j])
      }
      let right = StringBuilder()
      for j in (i + 1)..<len {
        right.write_char(chars[j])
      }
      return (left.to_string(), Some(right.to_string()))
    }
  }
  (s, None)
}

///|
fn find_scheme_sep(s : String) -> Int32? {
  let chars = s.to_array()
  let len = chars.length()
  if len < 3 {
    return None
  }
  for i in 0..<(len - 2) {
    if chars[i] == ':' && chars[i + 1] == '/' && chars[i + 2] == '/' {
      return Some(i)
    }
  }
  None
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < end && i < chars.length() {
    buf.write_char(chars[i])
    i += 1
  }
  buf.to_string()
}

///|
/// Parse a URL or desktop Deep Link string into scheme, host, path, segments, query map, and fragment.
pub fn ParsedUrl::parse(raw : String) -> ParsedUrl {
  let trimmed = raw.trim().to_owned()
  let (before_frag, frag_opt) = split_once_char(trimmed, '#')
  let fragment = match frag_opt {
    Some(f) => decode_percent(f)
    None => ""
  }
  let (before_query, query_opt) = split_once_char(before_frag, '?')
  let query : Map[String, String] = Map([])
  if query_opt is Some(qstr) {
    for pair in qstr.split("&") {
      let p = pair.to_owned()
      if !p.is_empty() {
        let (k, v_opt) = split_once_char(p, '=')
        let key = decode_percent(k)
        if !key.is_empty() {
          let val = match v_opt {
            Some(v) => decode_percent(v)
            None => ""
          }
          query[key] = val
        }
      }
    }
  }
  let (scheme, host, path) = match find_scheme_sep(before_query) {
    Some(sep_idx) => {
      let chars = before_query.to_array()
      let sch = slice_chars(chars, 0, sep_idx)
      let rest = slice_chars(chars, sep_idx + 3, chars.length())
      let (h, p_opt) = split_once_char(rest, '/')
      let normalized_path = match p_opt {
        Some(p) => "/\{p}"
        None => "/"
      }
      (sch, h, normalized_path)
    }
    None => {
      let p = if before_query.is_empty() { "/" } else { before_query }
      ("", "", p)
    }
  }
  let segments = split_path_segments(path)
  { scheme, host, path, segments, query, fragment, }
}

///|
/// Look up a single query parameter by key.
pub fn ParsedUrl::query_param(self : ParsedUrl, key : String) -> String? {
  self.query.get(key)
}

///|
/// Return `[host, ...segments]` when `host` is non-empty (convenient for custom desktop schemes
/// such as `myapp://project/42/settings` where `"project"` sits in the host slot).
pub fn ParsedUrl::full_segments(self : ParsedUrl) -> Array[String] {
  if self.host.is_empty() {
    self.segments.copy()
  } else {
    let out : Array[String] = [self.host]
    for s in self.segments {
      out.push(s)
    }
    out
  }
}

///|
/// Match a route pattern (supporting `:param` dynamic segments and trailing `*wildcard` catch-alls)
/// against pre-split path `segments`, returning captured parameter bindings on match.
pub fn match_route_pattern(
  pattern : String,
  segments : Array[String],
) -> Map[String, String]? {
  let pat_segs : Array[String] = []
  for part in pattern.split("/") {
    let s = part.to_owned()
    if !s.is_empty() {
      pat_segs.push(s)
    }
  }
  let params : Map[String, String] = Map([])
  let pat_len = pat_segs.length()
  let seg_len = segments.length()
  let mut i = 0
  while i < pat_len {
    let p = pat_segs[i]
    let p_chars = p.to_array()
    if p_chars.length() > 0 && p_chars[0] == '*' {
      let name = if p_chars.length() > 1 {
        slice_chars(p_chars, 1, p_chars.length())
      } else {
        "*"
      }
      let rest = StringBuilder()
      for j in i..<seg_len {
        if j > i {
          rest.write_char('/')
        }
        rest.write_string(segments[j])
      }
      params[name] = rest.to_string()
      return Some(params)
    }
    if i >= seg_len {
      return None
    }
    if p_chars.length() > 1 && p_chars[0] == ':' {
      let name = slice_chars(p_chars, 1, p_chars.length())
      params[name] = segments[i]
    } else if p != segments[i] {
      return None
    }
    i += 1
  }
  if seg_len != pat_len {
    return None
  }
  Some(params)
}

///|
/// Convenience helper: parse `raw_path` and match it against `pattern` (e.g. `"/project/:id"`).
pub fn match_path(pattern : String, raw_path : String) -> Map[String, String]? {
  let parsed = ParsedUrl::parse(raw_path)
  let segs = if parsed.host.is_empty() {
    parsed.segments
  } else {
    parsed.full_segments()
  }
  match_route_pattern(pattern, segs)
}
