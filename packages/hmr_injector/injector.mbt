///|
/// Metadata emitted for each discovered `/// @component` function.
#derive(Eq, Debug)
pub(all) struct InjectedComponent {
  component_id : String
  fn_name : String
  body_hash : UInt64
  sig_hash : UInt64
  is_generic : Bool
  slot_keys : Array[String]
  start_line : Int32
  end_line : Int32
}

///|
/// Output of Dev-only 1:1 line-preserving HMR source injection.
#derive(Eq, Debug)
pub(all) struct InjectResult {
  /// Rewritten source code (original lines 1..=original_line_count keep exact 1:1 line numbers,
  /// followed by generated HMR epilogue lines).
  code : String
  /// Number of lines in the original input source.
  original_line_count : Int32
  /// Line count of the rewritten body portion BEFORE the appended epilogue (must equal `original_line_count`).
  preserved_line_count : Int32
  /// Number of appended epilogue lines after the original source.
  epilogue_line_count : Int32
  /// Components discovered and instrumented in source order.
  components : Array[InjectedComponent]
}

///|
#derive(Eq)
priv enum TokKind {
  Ident
  DocComment
  Comment
  StringLit
  CharLit
  NumberLit
  Punct
  Whitespace
  Newline
}

///|
priv struct Token {
  kind : TokKind
  start : Int32
  end : Int32
  line : Int32
  text : String
}

///|
priv struct Patch {
  start : Int32
  end : Int32
  replacement : String
}

///|
priv struct ParamSpec {
  name : String
  impl_type : String
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_continue(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn chars_to_string(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  for i in start..<end {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn count_newlines_str(s : String) -> Int32 {
  let mut n = 0
  for ch in s {
    if ch == '\n' {
      n = n + 1
    }
  }
  n
}

///|
/// Count total lines in `s` (`1` for empty/single-line without `\n`, `newlines + 1` otherwise).
pub fn count_lines(s : String) -> Int32 {
  if s.length() == 0 {
    return 0
  }
  count_newlines_str(s) + 1
}

///|
/// Lex MoonBit source into trivia-preserving tokens while properly handling
/// doc comments, string escapes, `\{...}` string interpolations, char literals, and `#|`/`$|` multiline strings.
fn tokenize_moonbit(chars : Array[Char]) -> Array[Token] {
  let tokens : Array[Token] = []
  let n = chars.length()
  let mut i = 0
  let mut line = 1
  while i < n {
    let ch = chars[i]
    if ch == '\n' {
      tokens.push({ kind: Newline, start: i, end: i + 1, line, text: "\n", })
      i = i + 1
      line = line + 1
      continue
    }
    if ch == ' ' || ch == '\t' || ch == '\r' {
      let s = i
      while i < n && (chars[i] == ' ' || chars[i] == '\t' || chars[i] == '\r') {
        i = i + 1
      }
      tokens.push({
        kind: Whitespace,
        start: s,
        end: i,
        line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Line comment or doc comment (`//` or `///`).
    if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      let s = i
      let is_doc = i + 2 < n && chars[i + 2] == '/'
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      tokens.push({
        kind: if is_doc {
          DocComment
        } else {
          Comment
        },
        start: s,
        end: i,
        line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Multiline raw/interpolated string line (`#|...` or `$|...`).
    if (ch == '#' || ch == '$') && i + 1 < n && chars[i + 1] == '|' {
      let s = i
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      tokens.push({
        kind: StringLit,
        start: s,
        end: i,
        line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Double-quoted string literal (including `\"`, `\\`, and nested `\{ ... }` interpolation).
    if ch == '"' {
      let s = i
      let start_line = line
      i = i + 1
      while i < n {
        let c = chars[i]
        if c == '\\' && i + 1 < n {
          let next_c = chars[i + 1]
          if next_c == '{' {
            // Skip balanced braces inside string interpolation `\{ ... }`.
            i = i + 2
            let mut depth = 1
            while i < n && depth > 0 {
              let ic = chars[i]
              if ic == '\n' {
                line = line + 1
                i = i + 1
              } else if ic == '"' {
                // Nested string inside interpolation.
                i = i + 1
                while i < n {
                  if chars[i] == '\\' && i + 1 < n {
                    i = i + 2
                  } else if chars[i] == '"' {
                    i = i + 1
                    break
                  } else {
                    if chars[i] == '\n' {
                      line = line + 1
                    }
                    i = i + 1
                  }
                }
              } else if ic == '{' {
                depth = depth + 1
                i = i + 1
              } else if ic == '}' {
                depth = depth - 1
                i = i + 1
              } else {
                i = i + 1
              }
            }
          } else {
            if next_c == '\n' {
              line = line + 1
            }
            i = i + 2
          }
        } else if c == '"' {
          i = i + 1
          break
        } else {
          if c == '\n' {
            line = line + 1
          }
          i = i + 1
        }
      }
      tokens.push({
        kind: StringLit,
        start: s,
        end: i,
        line: start_line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Byte string literal `b"..."` or byte char literal `b'...'`.
    if ch == 'b' && i + 1 < n && (chars[i + 1] == '"' || chars[i + 1] == '\'') {
      let quote = chars[i + 1]
      let s = i
      let start_line = line
      i = i + 2
      while i < n {
        if chars[i] == '\\' && i + 1 < n {
          i = i + 2
        } else if chars[i] == quote {
          i = i + 1
          break
        } else {
          if chars[i] == '\n' {
            line = line + 1
          }
          i = i + 1
        }
      }
      tokens.push({
        kind: if quote == '"' {
          StringLit
        } else {
          CharLit
        },
        start: s,
        end: i,
        line: start_line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Char literal `'a'`, `'\n'`, `'\''`.
    if ch == '\'' {
      let s = i
      let start_line = line
      i = i + 1
      while i < n {
        if chars[i] == '\\' && i + 1 < n {
          i = i + 2
        } else if chars[i] == '\'' {
          i = i + 1
          break
        } else {
          if chars[i] == '\n' {
            line = line + 1
          }
          i = i + 1
        }
      }
      tokens.push({
        kind: CharLit,
        start: s,
        end: i,
        line: start_line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Identifiers.
    if is_ident_start(ch) {
      let s = i
      while i < n && is_ident_continue(chars[i]) {
        i = i + 1
      }
      tokens.push({
        kind: Ident,
        start: s,
        end: i,
        line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Numeric literals.
    if is_digit(ch) {
      let s = i
      while i < n &&
            (
              is_ident_continue(chars[i]) ||
              (chars[i] == '.' && i + 1 < n && is_digit(chars[i + 1]))
            ) {
        i = i + 1
      }
      tokens.push({
        kind: NumberLit,
        start: s,
        end: i,
        line,
        text: chars_to_string(chars, s, i),
      })
      continue
    }
    // Two-char punctuation (`->`, `::`, `==`, `!=`, `<=`, `>=`, `=>`, `..`).
    if i + 1 < n {
      let c2 = chars[i + 1]
      if (ch == '-' && c2 == '>') ||
        (ch == ':' && c2 == ':') ||
        (ch == '=' && (c2 == '=' || c2 == '>')) ||
        (ch == '!' && c2 == '=') ||
        (ch == '<' && c2 == '=') ||
        (ch == '>' && c2 == '=') ||
        (ch == '.' && c2 == '.') {
        tokens.push({
          kind: Punct,
          start: i,
          end: i + 2,
          line,
          text: chars_to_string(chars, i, i + 2),
        })
        i = i + 2
        continue
      }
    }
    tokens.push({
      kind: Punct,
      start: i,
      end: i + 1,
      line,
      text: chars_to_string(chars, i, i + 1),
    })
    i = i + 1
  }
  tokens
}

///|
fn is_trivia(kind : TokKind) -> Bool {
  kind == Whitespace || kind == Newline || kind == Comment || kind == DocComment
}

///|
fn next_code_idx(tokens : Array[Token], from : Int32) -> Int32 {
  let mut idx = from
  while idx < tokens.length() && is_trivia(tokens[idx].kind) {
    idx = idx + 1
  }
  idx
}

///|
fn prev_code_idx(tokens : Array[Token], from : Int32) -> Int32 {
  let mut idx = from
  while idx >= 0 && is_trivia(tokens[idx].kind) {
    idx = idx - 1
  }
  idx
}

///|
/// Find matching closing delimiter token index starting at `open_idx`.
fn find_matching_delim(
  tokens : Array[Token],
  open_idx : Int32,
  open_str : String,
  close_str : String,
) -> Int32 {
  let mut depth = 0
  let mut idx = open_idx
  while idx < tokens.length() {
    let tok = tokens[idx]
    if tok.kind == Punct {
      if tok.text == open_str {
        depth = depth + 1
      } else if tok.text == close_str {
        depth = depth - 1
        if depth == 0 {
          return idx
        }
      }
    }
    idx = idx + 1
  }
  -1
}

///|
/// Stable FNV-1a 64-bit hash over normalized non-trivia tokens (ignores comments & whitespace).
fn hash_normalized_tokens(
  tokens : Array[Token],
  start_idx : Int32,
  end_idx : Int32,
) -> UInt64 {
  let mut h : UInt64 = 0xCBF2_9CE4_8422_2325UL
  let prime : UInt64 = 0x0000_0100_0000_01B3UL
  for i in start_idx..<end_idx {
    let tok = tokens[i]
    if is_trivia(tok.kind) {
      continue
    }
    for ch in tok.text {
      let cp = ch.to_int().to_uint64()
      h = (h ^ (cp & 0xFFUL)) * prime
      if cp > 0xFFUL {
        h = (h ^ ((cp >> 8) & 0xFFUL)) * prime
        h = (h ^ ((cp >> 16) & 0xFFUL)) * prime
      }
    }
    // Token boundary separator so `ab c` != `a bc`.
    h = (h ^ 0x1FUL) * prime
  }
  h
}

///|
fn trim_string(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let mut start = 0
  let mut end = chars.length()
  while start < end &&
        (
          chars[start] == ' ' ||
          chars[start] == '\t' ||
          chars[start] == '\r' ||
          chars[start] == '\n'
        ) {
    start = start + 1
  }
  while end > start &&
        (
          chars[end - 1] == ' ' ||
          chars[end - 1] == '\t' ||
          chars[end - 1] == '\r' ||
          chars[end - 1] == '\n'
        ) {
    end = end - 1
  }
  chars_to_string(chars, start, end)
}

///|
fn collapse_ws_single_line(s : String) -> String {
  let sb = StringBuilder()
  let mut prev_space = false
  for ch in s {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      if !prev_space {
        sb.write_char(' ')
        prev_space = true
      }
    } else {
      sb.write_char(ch)
      prev_space = false
    }
  }
  trim_string(sb.to_string())
}

///|
/// Split a parameter slice `( ... )` into typed `ParamSpec`s, respecting nested generics/tuples/closures.
fn parse_param_specs(
  tokens : Array[Token],
  lparen : Int32,
  rparen : Int32,
) -> Array[ParamSpec]? {
  let specs : Array[ParamSpec] = []
  let mut cur = lparen + 1
  while cur < rparen {
    // Skip leading trivia.
    while cur < rparen && is_trivia(tokens[cur].kind) {
      cur = cur + 1
    }
    if cur >= rparen {
      break
    }
    // Find end of this parameter (top-level `,` or `rparen`).
    let p_start = cur
    let mut depth_p = 0
    let mut depth_b = 0
    let mut depth_c = 0
    while cur < rparen {
      let t = tokens[cur]
      if t.kind == Punct {
        if t.text == "(" {
          depth_p = depth_p + 1
        } else if t.text == ")" {
          depth_p = depth_p - 1
        } else if t.text == "[" {
          depth_b = depth_b + 1
        } else if t.text == "]" {
          depth_b = depth_b - 1
        } else if t.text == "{" {
          depth_c = depth_c + 1
        } else if t.text == "}" {
          depth_c = depth_c - 1
        } else if t.text == "," && depth_p == 0 && depth_b == 0 && depth_c == 0 {
          break
        }
      }
      cur = cur + 1
    }
    let p_end = cur
    if cur < rparen && tokens[cur].text == "," {
      cur = cur + 1
    }
    // Locate top-level `:` and optional `=` inside [p_start, p_end).
    let mut colon_idx = -1
    let mut eq_idx = -1
    depth_p = 0
    depth_b = 0
    depth_c = 0
    for k in p_start..<p_end {
      let t = tokens[k]
      if t.kind == Punct {
        if t.text == "(" {
          depth_p = depth_p + 1
        } else if t.text == ")" {
          depth_p = depth_p - 1
        } else if t.text == "[" {
          depth_b = depth_b + 1
        } else if t.text == "]" {
          depth_b = depth_b - 1
        } else if t.text == "{" {
          depth_c = depth_c + 1
        } else if t.text == "}" {
          depth_c = depth_c - 1
        } else if depth_p == 0 && depth_b == 0 && depth_c == 0 {
          if t.text == ":" && colon_idx == -1 {
            colon_idx = k
          } else if t.text == "=" && eq_idx == -1 {
            eq_idx = k
          }
        }
      }
    }
    if colon_idx == -1 {
      // Untyped parameter cannot be typed in a top-level Ref slot.
      return None
    }
    // Extract parameter name and optional `?` marker before `:`.
    let mut name = ""
    let mut is_optional = false
    for k in p_start..<colon_idx {
      let t = tokens[k]
      if t.kind == Ident {
        name = t.text
      } else if t.kind == Punct && t.text == "?" {
        is_optional = true
      }
    }
    if name.length() == 0 {
      return None
    }
    let type_end = if eq_idx != -1 { eq_idx } else { p_end }
    let type_sb = StringBuilder()
    for k in (colon_idx + 1)..<type_end {
      let t = tokens[k]
      if t.kind != Comment && t.kind != DocComment {
        type_sb.write_string(t.text)
      }
    }
    let raw_type = collapse_ws_single_line(type_sb.to_string())
    if raw_type.length() == 0 {
      return None
    }
    let impl_type = if is_optional && eq_idx == -1 {
      "\{raw_type}?"
    } else {
      raw_type
    }
    specs.push({ name, impl_type, })
  }
  Some(specs)
}

///|
fn format_u64_hex_literal(v : UInt64) -> String {
  let digits = "0123456789ABCDEF"
  let d_chars : Array[Char] = []
  for ch in digits {
    d_chars.push(ch)
  }
  let sb = StringBuilder()
  sb.write_string("0x")
  for shift_idx in 0..<16 {
    let shift = (15 - shift_idx) * 4
    let nib = ((v >> shift) & 0xFUL).to_int()
    sb.write_char(d_chars[nib])
  }
  sb.write_string("UL")
  sb.to_string()
}

///|
fn doc_comment_has_component_marker(text : String) -> Bool {
  text.contains("@component")
}

///|
fn pad_exact_newlines(replacement : String, target_newlines : Int32) -> String {
  let cur = count_newlines_str(replacement)
  if cur == target_newlines {
    return replacement
  }
  if cur < target_newlines {
    let sb = StringBuilder()
    sb.write_string(replacement)
    for _ in cur..<target_newlines {
      sb.write_char('\n')
    }
    return sb.to_string()
  }
  replacement
}

///|
/// Detect preceding `let <var> =` (or `let <var> : Type =`) binding name before a `use_signal(` call.
fn detect_binding_name(
  tokens : Array[Token],
  call_start_tok : Int32,
  body_start_tok : Int32,
) -> String {
  let eq_idx = prev_code_idx(tokens, call_start_tok - 1)
  if eq_idx <= body_start_tok || tokens[eq_idx].text != "=" {
    return "_anon"
  }
  // Scan backwards up to the `let` keyword on the same statement.
  let mut cursor = eq_idx - 1
  let mut depth_p = 0
  let mut depth_b = 0
  while cursor > body_start_tok {
    let t = tokens[cursor]
    if t.kind == Punct {
      if t.text == ")" {
        depth_p = depth_p + 1
      } else if t.text == "(" {
        depth_p = depth_p - 1
      } else if t.text == "]" {
        depth_b = depth_b + 1
      } else if t.text == "[" {
        depth_b = depth_b - 1
      } else if (t.text == ";" || t.text == "{" || t.text == "}") &&
        depth_p == 0 &&
        depth_b == 0 {
        break
      }
    } else if t.kind == Ident && t.text == "let" && depth_p == 0 && depth_b == 0 {
      let next_tok = next_code_idx(tokens, cursor + 1)
      if next_tok < eq_idx && tokens[next_tok].kind == Ident {
        if tokens[next_tok].text == "mut" {
          let after_mut = next_code_idx(tokens, next_tok + 1)
          if after_mut < eq_idx && tokens[after_mut].kind == Ident {
            return tokens[after_mut].text
          }
        } else {
          return tokens[next_tok].text
        }
      }
      break
    }
    cursor = cursor - 1
  }
  "_anon"
}

///|
fn sort_patches(patches : Array[Patch]) -> Unit {
  let n = patches.length()
  for i in 1..<n {
    let key = patches[i]
    let mut j = i - 1
    while j >= 0 && patches[j].start > key.start {
      patches[j + 1] = patches[j]
      j = j - 1
    }
    patches[j + 1] = key
  }
}

///|
fn apply_patches(chars : Array[Char], patches : Array[Patch]) -> String {
  sort_patches(patches)
  let sb = StringBuilder()
  let mut cursor = 0
  for p in patches {
    if p.start < cursor {
      continue
    }
    for i in cursor..<p.start {
      sb.write_char(chars[i])
    }
    sb.write_string(p.replacement)
    cursor = p.end
  }
  for i in cursor..<chars.length() {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Rewrite a valid `.mbt` source file for Dev-mode HMR while strictly preserving
/// 1:1 line numbers across the entire original source span.
///
/// - Discovers functions annotated with `/// @component`.
/// - Computes normalized FNV-1a 64-bit `(BodyHash, SignatureHash)` ignoring comments/whitespace.
/// - Rewrites `use_signal(...)` inside components to `use_signal_retained("<var>#<idx>", ...)`.
/// - For non-generic components, emits a **Typed Indirection Slot** in the post-file epilogue so
///   body-only HMR preserves arbitrary strongly typed parameters without reflection.
/// - For generic components, falls back to inline single-line `hmr_boundary` wrapping.
pub fn inject_hmr_source(
  module_path : String,
  source : String,
  js_shared_slots~ : Bool = false,
) -> InjectResult {
  let chars : Array[Char] = []
  for ch in source {
    chars.push(ch)
  }
  let original_line_count = count_lines(source)
  let tokens = tokenize_moonbit(chars)
  let patches : Array[Patch] = []
  let epilogue_lines : Array[String] = []
  let components : Array[InjectedComponent] = []

  let mut pending_component = false
  let mut i = 0
  while i < tokens.length() {
    let tok = tokens[i]
    if tok.kind == DocComment {
      if doc_comment_has_component_marker(tok.text) {
        pending_component = true
      }
      i = i + 1
      continue
    }
    if tok.kind == Whitespace || tok.kind == Newline || tok.kind == Comment {
      i = i + 1
      continue
    }
    if !pending_component {
      i = i + 1
      continue
    }
    // Check for `[pub[(...)]] fn ...` following `/// @component`.
    let decl_start_tok = i
    let mut cursor = i
    let mut vis_prefix = ""
    if tokens[cursor].kind == Ident && tokens[cursor].text == "pub" {
      let mut vis_end = cursor + 1
      let maybe_lp = next_code_idx(tokens, vis_end)
      if maybe_lp < tokens.length() && tokens[maybe_lp].text == "(" {
        let vis_rp = find_matching_delim(tokens, maybe_lp, "(", ")")
        if vis_rp != -1 {
          vis_end = vis_rp + 1
        }
      }
      vis_prefix = collapse_ws_single_line(
          chars_to_string(
            chars,
            tokens[decl_start_tok].start,
            tokens[vis_end - 1].end,
          ),
        ) +
        " "
      cursor = next_code_idx(tokens, vis_end)
    }
    if cursor >= tokens.length() ||
      tokens[cursor].kind != Ident ||
      tokens[cursor].text != "fn" {
      pending_component = false
      i = i + 1
      continue
    }
    pending_component = false
    let fn_tok = cursor
    cursor = next_code_idx(tokens, fn_tok + 1)

    // Optional generic parameter block `[T, ...]`.
    let mut is_generic = false
    let sig_start_tok = cursor
    if cursor < tokens.length() && tokens[cursor].text == "[" {
      let close_br = find_matching_delim(tokens, cursor, "[", "]")
      if close_br == -1 {
        i = fn_tok + 1
        continue
      }
      is_generic = true
      cursor = next_code_idx(tokens, close_br + 1)
    }

    // Function name.
    if cursor >= tokens.length() || tokens[cursor].kind != Ident {
      i = fn_tok + 1
      continue
    }
    let fn_name = tokens[cursor].text
    let lparen = next_code_idx(tokens, cursor + 1)
    if lparen >= tokens.length() || tokens[lparen].text != "(" {
      i = cursor + 1
      continue
    }
    let rparen = find_matching_delim(tokens, lparen, "(", ")")
    if rparen == -1 {
      i = lparen + 1
      continue
    }

    // Find opening `{` of function body.
    let mut open_brace = rparen + 1
    while open_brace < tokens.length() && tokens[open_brace].text != "{" {
      open_brace = open_brace + 1
    }
    if open_brace >= tokens.length() {
      i = rparen + 1
      continue
    }
    let close_brace = find_matching_delim(tokens, open_brace, "{", "}")
    if close_brace == -1 {
      i = open_brace + 1
      continue
    }

    let comp_id = "\{module_path}::\{fn_name}"
    let body_hash = hash_normalized_tokens(tokens, open_brace + 1, close_brace)
    let sig_hash = hash_normalized_tokens(tokens, sig_start_tok, open_brace)
    let body_hex = format_u64_hex_literal(body_hash)
    let sig_hex = format_u64_hex_literal(sig_hash)

    // Instrument `use_signal(...)` inside the component body with stable `"<var>#<occ>"` slot keys,
    // and inject 1:1 line-preserving `loc="module:line"` into local signal `.set(...)`/`.update(...)` calls.
    let slot_counts : Map[String, Int32] = Map([])
    let slot_keys : Array[String] = []
    let local_signal_vars : Map[String, Bool] = Map([])
    let mut scan = open_brace + 1
    while scan < close_brace {
      let t = tokens[scan]
      if t.kind == Ident &&
        (
          t.text == "use_signal" ||
          t.text == "use_state" ||
          t.text == "use_signal_retained" ||
          t.text == "use_signal_json" ||
          t.text == "use_signal_keyed"
        ) {
        let next_t = next_code_idx(tokens, scan + 1)
        if next_t < close_brace && tokens[next_t].text == "(" {
          // Determine whether preceded by `@pkg.` qualifier so binding detection checks before `@pkg`.
          let mut call_start = scan
          let prev_t = prev_code_idx(tokens, scan - 1)
          if prev_t > open_brace && tokens[prev_t].text == "." {
            let pkg_t = prev_code_idx(tokens, prev_t - 1)
            if pkg_t > open_brace && tokens[pkg_t].kind == Ident {
              call_start = pkg_t
              let at_t = prev_code_idx(tokens, pkg_t - 1)
              if at_t > open_brace && tokens[at_t].text == "@" {
                call_start = at_t
              }
            }
          }
          let var_name = detect_binding_name(tokens, call_start, open_brace)
          if var_name != "_anon" {
            local_signal_vars[var_name] = true
          }
          if t.text == "use_signal" {
            let occ = match slot_counts.get(var_name) {
              Some(c) => c
              None => 0
            }
            slot_counts[var_name] = occ + 1
            let slot_key = "\{var_name}#\{occ}"
            slot_keys.push(slot_key)
            let call_rparen = find_matching_delim(tokens, next_t, "(", ")")
            let init_hash_arg = if call_rparen != -1 &&
              call_rparen <= close_brace {
              let init_hash = hash_normalized_tokens(
                tokens,
                next_t + 1,
                call_rparen,
              )
              "init_hash=\{format_u64_hex_literal(init_hash)}, "
            } else {
              ""
            }
            let span_orig = chars_to_string(chars, t.start, tokens[next_t].end)
            let repl = pad_exact_newlines(
              "use_signal_retained(\"\{slot_key}\", \{init_hash_arg}",
              count_newlines_str(span_orig),
            )
            patches.push({
              start: t.start,
              end: tokens[next_t].end,
              replacement: repl,
            })
          }
          scan = next_t + 1
          continue
        }
      } else if t.kind == Ident &&
        (t.text == "set" || t.text == "update" || t.text == "set_unchecked") {
        let prev_dot = prev_code_idx(tokens, scan - 1)
        let next_lp = next_code_idx(tokens, scan + 1)
        if prev_dot > open_brace &&
          tokens[prev_dot].text == "." &&
          next_lp < close_brace &&
          tokens[next_lp].text == "(" {
          let recv_tok = prev_code_idx(tokens, prev_dot - 1)
          if recv_tok > open_brace &&
            tokens[recv_tok].kind == Ident &&
            local_signal_vars.contains(tokens[recv_tok].text) {
            let call_rp = find_matching_delim(tokens, next_lp, "(", ")")
            let mut has_loc = false
            if call_rp != -1 && call_rp <= close_brace {
              for k in (next_lp + 1)..<call_rp {
                if tokens[k].kind == Ident && tokens[k].text == "loc" {
                  has_loc = true
                  break
                }
              }
            }
            if !has_loc {
              let span_orig = chars_to_string(
                chars,
                t.start,
                tokens[next_lp].end,
              )
              let loc_str = "\{module_path}:\{t.line}"
              let repl = pad_exact_newlines(
                "\{t.text}(loc=\"\{loc_str}\", ",
                count_newlines_str(span_orig),
              )
              patches.push({
                start: t.start,
                end: tokens[next_lp].end,
                replacement: repl,
              })
            }
            scan = next_lp + 1
            continue
          }
        }
      }
      scan = scan + 1
    }

    // Extract return type segment (`-> Node`, etc.).
    let ret_raw = chars_to_string(
      chars,
      tokens[rparen].end,
      tokens[open_brace].start,
    )
    let ret_single = collapse_ws_single_line(ret_raw)
    let ret_type_only = if ret_single.has_prefix("->") {
      let r_chars : Array[Char] = []
      for ch in ret_single {
        r_chars.push(ch)
      }
      trim_string(chars_to_string(r_chars, 2, r_chars.length()))
    } else {
      ret_single
    }

    let parsed_params = if is_generic {
      None
    } else {
      parse_param_specs(tokens, lparen, rparen)
    }

    match parsed_params {
      Some(param_specs) if ret_type_only.length() > 0 => {
        // Typed Indirection Slot mode:
        // Rewrite original header in place preserving exact newline count,
        // and append typed Ref slot + public wrapper + init registration in epilogue.
        let orig_header = chars_to_string(
          chars,
          tokens[decl_start_tok].start,
          tokens[open_brace].start,
        )
        let orig_header_nls = count_newlines_str(orig_header)
        let impl_params_sb = StringBuilder()
        let param_types_sb = StringBuilder()
        let arg_names_sb = StringBuilder()
        for idx in 0..<param_specs.length() {
          let ps = param_specs[idx]
          if idx > 0 {
            impl_params_sb.write_string(", ")
            param_types_sb.write_string(", ")
            arg_names_sb.write_string(", ")
          }
          impl_params_sb.write_string("\{ps.name} : \{ps.impl_type}")
          param_types_sb.write_string(ps.impl_type)
          arg_names_sb.write_string(ps.name)
        }
        let impl_params_str = impl_params_sb.to_string()
        let param_types_str = param_types_sb.to_string()
        let arg_names_str = arg_names_sb.to_string()
        let impl_header_base = "fn __hmr_impl_\{fn_name}(\{impl_params_str}) \{ret_single} "
        let impl_header = pad_exact_newlines(impl_header_base, orig_header_nls)
        patches.push({
          start: tokens[decl_start_tok].start,
          end: tokens[open_brace].start,
          replacement: impl_header,
        })

        let orig_params_single = collapse_ws_single_line(
          chars_to_string(chars, tokens[lparen].start + 1, tokens[rparen].start),
        )
        if js_shared_slots {
          epilogue_lines.push(
            "extern \"js\" fn __hmr_shared_slot_\{fn_name}(init_ref : Ref[(\{param_types_str}) -> \{ret_type_only}]) -> Ref[(\{param_types_str}) -> \{ret_type_only}] = \"(r) => { const m = (globalThis.__kaguya_hmr_slots ||= Object.create(null)); return m['\{comp_id}'] || (m['\{comp_id}'] = r); }\"",
          )
          epilogue_lines.push(
            "let __hmr_slot_\{fn_name} : Ref[(\{param_types_str}) -> \{ret_type_only}] = __hmr_shared_slot_\{fn_name}(Ref(__hmr_impl_\{fn_name}))",
          )
        } else {
          epilogue_lines.push(
            "let __hmr_slot_\{fn_name} : Ref[(\{param_types_str}) -> \{ret_type_only}] = Ref(__hmr_impl_\{fn_name})",
          )
        }
        epilogue_lines.push(
          "\{vis_prefix}fn \{fn_name}(\{orig_params_single}) \{ret_single} { @ui_dsl.hmr_boundary(\"\{comp_id}\", \{body_hex}, \{sig_hex}, fn() { (__hmr_slot_\{fn_name}.val)(\{arg_names_str}) }) }",
        )
        epilogue_lines.push(
          "fn init { @ui_dsl.register_hmr_component(\"\{comp_id}\", \{body_hex}, \{sig_hex}, fn() { __hmr_slot_\{fn_name}.val = __hmr_impl_\{fn_name} }) }",
        )
      }
      _ => {
        // Generic or untyped component fallback: inline single-line `hmr_boundary` wrap (0 added newlines).
        patches.push({
          start: tokens[open_brace].start,
          end: tokens[open_brace].end,
          replacement: "{ @ui_dsl.hmr_boundary(\"\{comp_id}\", \{body_hex}, \{sig_hex}, fn() {",
        })
        patches.push({
          start: tokens[close_brace].start,
          end: tokens[close_brace].end,
          replacement: "}) }",
        })
        epilogue_lines.push(
          "fn init { @ui_dsl.register_hmr_component(\"\{comp_id}\", \{body_hex}, \{sig_hex}, fn() {}) }",
        )
      }
    }

    components.push({
      component_id: comp_id,
      fn_name,
      body_hash,
      sig_hash,
      is_generic,
      slot_keys,
      start_line: tokens[decl_start_tok].line,
      end_line: tokens[close_brace].line,
    })

    i = close_brace + 1
  }

  let body_code = apply_patches(chars, patches)
  let preserved_line_count = count_lines(body_code)
  let final_sb = StringBuilder()
  final_sb.write_string(body_code)
  if epilogue_lines.length() > 0 {
    if !body_code.has_suffix("\n") {
      final_sb.write_char('\n')
    }
    for idx in 0..<epilogue_lines.length() {
      final_sb.write_string(epilogue_lines[idx])
      if idx + 1 < epilogue_lines.length() {
        final_sb.write_char('\n')
      }
    }
  }
  {
    code: final_sb.to_string(),
    original_line_count,
    preserved_line_count,
    epilogue_line_count: epilogue_lines.length(),
    components,
  }
}
