///|
/// Severity level for a static `kaguya vet` diagnostic.
#derive(Eq, Debug)
pub(all) enum VetSeverity {
  Error
  Warning
}

///|
/// Structured static analysis finding emitted by `kaguya vet` (`KGY001..KGY004`).
#derive(Eq, Debug)
pub(all) struct VetDiagnostic {
  code : String
  severity : VetSeverity
  file : String
  line : Int32
  col : Int32
  message : String
  fix_hint : String
}

///|
/// Format a `VetDiagnostic` into a compiler-style single-line message with actionable fix hint.
pub fn VetDiagnostic::format(self : VetDiagnostic) -> String {
  let sev = match self.severity {
    Error => "error"
    Warning => "warning"
  }
  "\{self.file}:\{self.line}:\{self.col}: \{sev}[\{self.code}]: \{self.message}\n  hint: \{self.fix_hint}"
}

///|
fn json_escape_vet(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 8)
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Serialize an array of `VetDiagnostic` entries to deterministic JSON for agents and IDEs.
pub fn vet_diagnostics_to_json(diags : Array[VetDiagnostic]) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_char('[')
  for i in 0..<diags.length() {
    if i > 0 {
      sb.write_char(',')
    }
    let d = diags[i]
    let sev = match d.severity {
      Error => "error"
      Warning => "warning"
    }
    sb.write_string("{\"code\":\"")
    sb.write_string(json_escape_vet(d.code))
    sb.write_string("\",\"severity\":\"")
    sb.write_string(sev)
    sb.write_string("\",\"file\":\"")
    sb.write_string(json_escape_vet(d.file))
    sb.write_string("\",\"line\":")
    sb.write_string(d.line.to_string())
    sb.write_string(",\"col\":")
    sb.write_string(d.col.to_string())
    sb.write_string(",\"message\":\"")
    sb.write_string(json_escape_vet(d.message))
    sb.write_string("\",\"fix_hint\":\"")
    sb.write_string(json_escape_vet(d.fix_hint))
    sb.write_string("\"}")
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn compute_line_starts(chars : Array[Char]) -> Array[Int32] {
  let starts : Array[Int32] = [0]
  for i in 0..<chars.length() {
    if chars[i] == '\n' {
      starts.push(i + 1)
    }
  }
  starts
}

///|
fn col_for_token(tok : Token, line_starts : Array[Int32]) -> Int32 {
  let idx = tok.line - 1
  if idx >= 0 && idx < line_starts.length() {
    tok.start - line_starts[idx] + 1
  } else {
    1
  }
}

///|
fn vet_next_non_trivia(tokens : Array[Token], start : Int32) -> Int32 {
  let mut i = start
  while i < tokens.length() {
    match tokens[i].kind {
      Whitespace | Newline | Comment => i = i + 1
      _ => return i
    }
  }
  -1
}

///|
fn vet_next_code_tok(tokens : Array[Token], start : Int32) -> Int32 {
  let mut i = start
  while i < tokens.length() {
    match tokens[i].kind {
      Whitespace | Newline | Comment | DocComment => i = i + 1
      _ => return i
    }
  }
  -1
}

///|
fn vet_find_matching(
  tokens : Array[Token],
  open_idx : Int32,
  open_text : String,
  close_text : String,
) -> Int32 {
  let mut depth = 0
  let mut i = open_idx
  while i < tokens.length() {
    if tokens[i].kind == Punct {
      if tokens[i].text == open_text {
        depth = depth + 1
      } else if tokens[i].text == close_text {
        depth = depth - 1
        if depth == 0 {
          return i
        }
      }
    }
    i = i + 1
  }
  -1
}

///|
fn vet_is_component_fn_header(
  tokens : Array[Token],
  fn_idx : Int32,
  has_component_doc : Bool,
) -> (Bool, Int32, Int32) {
  // Returns (is_component, body_open_brace_idx, body_close_brace_idx).
  let n = tokens.length()
  let mut i = fn_idx + 1
  let mut paren_depth = 0
  let mut bracket_depth = 0
  let mut saw_arrow = false
  let mut returns_node = false
  while i < n {
    let t = tokens[i]
    if t.kind == Punct {
      if t.text == "(" {
        paren_depth = paren_depth + 1
      } else if t.text == ")" {
        if paren_depth > 0 {
          paren_depth = paren_depth - 1
        }
      } else if t.text == "[" {
        bracket_depth = bracket_depth + 1
      } else if t.text == "]" {
        if bracket_depth > 0 {
          bracket_depth = bracket_depth - 1
        }
      } else if t.text == "{" && paren_depth == 0 && bracket_depth == 0 {
        let close = vet_find_matching(tokens, i, "{", "}")
        return (has_component_doc || returns_node, i, close)
      } else if t.text == "-" &&
        paren_depth == 0 &&
        bracket_depth == 0 &&
        i + 1 < n &&
        tokens[i + 1].kind == Punct &&
        tokens[i + 1].text == ">" {
        saw_arrow = true
      }
    } else if saw_arrow &&
      paren_depth == 0 &&
      bracket_depth == 0 &&
      t.kind == Ident &&
      t.text == "Node" {
      returns_node = true
    }
    i = i + 1
  }
  (false, -1, -1)
}

///|
/// KGY001: Scan component body for top-level `.get()` calls outside closures / `untracked(...)`.
fn vet_check_component_body_kgy001(
  file : String,
  tokens : Array[Token],
  line_starts : Array[Int32],
  body_open : Int32,
  body_close : Int32,
  out : Array[VetDiagnostic],
) -> Unit {
  // Track nested brace scopes that belong to inner `fn(...) { ... }` closures
  // and paren scopes that belong to `untracked(...)`.
  let brace_is_closure : Array[Bool] = []
  let mut closure_depth = 0
  let mut pending_closure_brace = false
  let mut pending_closure_paren = 0

  let paren_is_untracked : Array[Bool] = []
  let mut untracked_depth = 0
  let mut pending_untracked_paren = false

  let mut i = body_open + 1
  while i < body_close {
    let t = tokens[i]
    if t.kind == Ident && t.text == "fn" {
      pending_closure_brace = true
      pending_closure_paren = 0
    } else if t.kind == Ident && t.text == "untracked" {
      let nx = vet_next_code_tok(tokens, i + 1)
      if nx != -1 && tokens[nx].kind == Punct && tokens[nx].text == "(" {
        pending_untracked_paren = true
      }
    } else if t.kind == Punct && t.text == "(" {
      if pending_closure_brace {
        pending_closure_paren = pending_closure_paren + 1
      }
      if pending_untracked_paren {
        paren_is_untracked.push(true)
        untracked_depth = untracked_depth + 1
        pending_untracked_paren = false
      } else {
        paren_is_untracked.push(false)
      }
    } else if t.kind == Punct && t.text == ")" {
      if pending_closure_brace && pending_closure_paren > 0 {
        pending_closure_paren = pending_closure_paren - 1
      }
      if paren_is_untracked.length() > 0 {
        if paren_is_untracked.pop() == Some(true) {
          untracked_depth = untracked_depth - 1
        }
      }
    } else if t.kind == Punct && t.text == "{" {
      if pending_closure_brace && pending_closure_paren == 0 {
        brace_is_closure.push(true)
        closure_depth = closure_depth + 1
        pending_closure_brace = false
      } else {
        brace_is_closure.push(false)
      }
    } else if t.kind == Punct && t.text == "}" {
      if brace_is_closure.length() > 0 {
        if brace_is_closure.pop() == Some(true) {
          closure_depth = closure_depth - 1
        }
      }
    } else if closure_depth == 0 &&
      untracked_depth == 0 &&
      t.kind == Punct &&
      t.text == "." {
      let m = vet_next_code_tok(tokens, i + 1)
      if m != -1 &&
        m < body_close &&
        tokens[m].kind == Ident &&
        tokens[m].text == "get" {
        let lp = vet_next_code_tok(tokens, m + 1)
        if lp != -1 &&
          lp < body_close &&
          tokens[lp].kind == Punct &&
          tokens[lp].text == "(" {
          let rp = vet_next_code_tok(tokens, lp + 1)
          // Only flag zero-arg `.get()` (Signal/Memo reactive read), never `map.get(k)`!
          if rp != -1 &&
            rp < body_close &&
            tokens[rp].kind == Punct &&
            tokens[rp].text == ")" {
            out.push({
              code: "KGY001",
              severity: VetSeverity::Error,
              file,
              line: tokens[m].line,
              col: col_for_token(tokens[m], line_starts),
              message: "Untracked top-level `.get()` inside Run-once component body (will only read once on mount).",
              fix_hint: "Wrap reactive reads in `text_dyn(fn() { ... })`, `show(fn() { ... }, ...)`, or `Style::of([bg_dyn(fn() { ... })])`; use `.peek()` or `@ui_reactive.untracked(fn() { ... })` if a one-time snapshot is intentional.",
            })
          }
        }
      }
    }
    i = i + 1
  }
}

///|
fn is_index_ident(name : String) -> Bool {
  name == "i" ||
  name == "idx" ||
  name == "index" ||
  name == "row_idx" ||
  name == "col_idx"
}

///|
/// KGY002: Check `for_each` / `for_each_reactive` `key=` closures for constant literals or index keys.
fn vet_check_for_each_kgy002(
  file : String,
  tokens : Array[Token],
  line_starts : Array[Int32],
  call_idx : Int32,
  lp_idx : Int32,
  rp_idx : Int32,
  out : Array[VetDiagnostic],
) -> Unit {
  ignore(call_idx)
  let mut i = lp_idx + 1
  while i < rp_idx {
    if tokens[i].kind == Ident && tokens[i].text == "key" {
      let eq = vet_next_code_tok(tokens, i + 1)
      if eq != -1 &&
        eq < rp_idx &&
        tokens[eq].kind == Punct &&
        tokens[eq].text == "=" {
        let fn_tok = vet_next_code_tok(tokens, eq + 1)
        if fn_tok != -1 &&
          fn_tok < rp_idx &&
          tokens[fn_tok].kind == Ident &&
          tokens[fn_tok].text == "fn" {
          // Find closure parameter list and body braces.
          let cp = vet_next_code_tok(tokens, fn_tok + 1)
          if cp != -1 &&
            cp < rp_idx &&
            tokens[cp].kind == Punct &&
            tokens[cp].text == "(" {
            let cp_end = vet_find_matching(tokens, cp, "(", ")")
            if cp_end != -1 && cp_end < rp_idx {
              let mut param_name = ""
              let mut p = cp + 1
              while p < cp_end {
                if tokens[p].kind == Ident {
                  param_name = tokens[p].text
                  break
                }
                p = p + 1
              }
              let mut body_open = vet_next_code_tok(tokens, cp_end + 1)
              while body_open != -1 &&
                    body_open < rp_idx &&
                    !(tokens[body_open].kind == Punct &&
                    tokens[body_open].text == "{") {
                body_open = vet_next_code_tok(tokens, body_open + 1)
              }
              if body_open != -1 && body_open < rp_idx {
                let body_close = vet_find_matching(tokens, body_open, "{", "}")
                if body_close != -1 && body_close <= rp_idx {
                  // Gather non-trivia code tokens inside the key closure body.
                  let body_toks : Array[Token] = []
                  for k in (body_open + 1)..<body_close {
                    match tokens[k].kind {
                      Whitespace | Newline | Comment | DocComment => ()
                      _ => body_toks.push(tokens[k])
                    }
                  }
                  if body_toks.length() == 1 {
                    let only = body_toks[0]
                    if (only.kind == StringLit && !only.text.contains("\\{")) ||
                      only.kind == NumberLit ||
                      only.kind == CharLit ||
                      (
                        only.kind == Ident &&
                        (only.text == "true" || only.text == "false")
                      ) {
                      out.push({
                        code: "KGY002",
                        severity: VetSeverity::Error,
                        file,
                        line: only.line,
                        col: col_for_token(only, line_starts),
                        message: "Unstable `for_each` key closure returns a constant literal (`\{only.text}`).",
                        fix_hint: "Return a stable business identifier from the item (e.g. `key=fn(item) { item.id }`) so HMR state slots and LIS reordering remain stable.",
                      })
                    } else if only.kind == Ident &&
                      is_index_ident(only.text) &&
                      (param_name == "_" || param_name == only.text) {
                      out.push({
                        code: "KGY002",
                        severity: VetSeverity::Error,
                        file,
                        line: only.line,
                        col: col_for_token(only, line_starts),
                        message: "Unstable `for_each` key closure appears to use an array index (`\{only.text}`).",
                        fix_hint: "Use a stable domain key (e.g. `key=fn(item) { item.id }`) rather than an index.",
                      })
                    }
                  }
                }
              }
            }
          }
        }
        break
      }
    }
    i = i + 1
  }
}

///|
fn is_interactive_widget_name(name : String) -> Bool {
  name == "button" ||
  name == "text_input" ||
  name == "text_area" ||
  name == "switch_toggle" ||
  name == "checkbox" ||
  name == "select" ||
  name == "slider"
}

///|
/// KGY004: Warn when an interactive control has no visible label/placeholder and no `test_id`/`a11y_label`.
fn vet_check_interactive_kgy004(
  file : String,
  tokens : Array[Token],
  line_starts : Array[Int32],
  call_idx : Int32,
  lp_idx : Int32,
  rp_idx : Int32,
  out : Array[VetDiagnostic],
) -> Unit {
  let name = tokens[call_idx].text
  let mut has_semantic_id = false
  let mut has_nonempty_first_str = false
  let mut depth = 0
  let mut i = lp_idx + 1
  let mut first_arg_checked = false
  while i < rp_idx {
    let t = tokens[i]
    if t.kind == Punct {
      if t.text == "(" || t.text == "[" || t.text == "{" {
        depth = depth + 1
      } else if t.text == ")" || t.text == "]" || t.text == "}" {
        if depth > 0 {
          depth = depth - 1
        }
      }
    } else if depth == 0 {
      if !first_arg_checked && name == "button" {
        match t.kind {
          Whitespace | Newline | Comment | DocComment => ()
          StringLit => {
            first_arg_checked = true
            if t.text != "\"\"" {
              has_nonempty_first_str = true
            }
          }
          _ => {
            // Dynamic expression label (e.g. variable) — don't false-positive.
            first_arg_checked = true
            has_nonempty_first_str = true
          }
        }
      }
      if t.kind == Ident &&
        (
          t.text == "test_id" ||
          t.text == "a11y_label" ||
          t.text == "label" ||
          t.text == "placeholder"
        ) {
        let nx = vet_next_code_tok(tokens, i + 1)
        if nx != -1 &&
          nx < rp_idx &&
          tokens[nx].kind == Punct &&
          (
            tokens[nx].text == "=" ||
            tokens[nx].text == "~" ||
            tokens[nx].text == "?"
          ) {
          // If `label=""` or `placeholder=""`, don't count as semantic label.
          let val = vet_next_code_tok(tokens, nx + 1)
          if !(val != -1 &&
            tokens[val].kind == StringLit &&
            tokens[val].text == "\"\"") {
            has_semantic_id = true
          }
        }
      }
    }
    i = i + 1
  }
  let ok = if name == "button" {
    has_nonempty_first_str || has_semantic_id
  } else {
    has_semantic_id
  }
  if !ok {
    out.push({
      code: "KGY004",
      severity: VetSeverity::Warning,
      file,
      line: tokens[call_idx].line,
      col: col_for_token(tokens[call_idx], line_starts),
      message: "Interactive control `\{name}` has no visible label/placeholder and no `test_id` / `a11y_label`.",
      fix_hint: "Pass `label=\"...\"`, `placeholder=\"...\"`, or `test_id=\"...\"` so screen readers and AI automation agents can reliably target this control.",
    })
  }
}

///|
fn line_allows_code(
  lines : Array[String],
  line_1based : Int32,
  code : String,
) -> Bool {
  let needle = "kaguya-vet: allow(\{code})"
  let idx = line_1based - 1
  if idx >= 0 && idx < lines.length() && lines[idx].contains(needle) {
    return true
  }
  if idx - 1 >= 0 && idx - 1 < lines.length() && lines[idx - 1].contains(needle) {
    return true
  }
  false
}

///|
fn split_source_lines(src : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in src {
    if ch == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  out.push(sb.to_string())
  out
}

///|
/// Run Kaguya static rules (`KGY001`, `KGY002`, `KGY004`) over a single `.mbt` source file.
/// Supports inline `// kaguya-vet: allow(KGY00X)` suppression on the same or preceding line.
pub fn vet_source(file_path : String, source : String) -> Array[VetDiagnostic] {
  let raw : Array[VetDiagnostic] = []
  let chars = source.to_array()
  let line_starts = compute_line_starts(chars)
  let tokens = tokenize_moonbit(chars)
  let n = tokens.length()

  let mut saw_component_doc = false
  let mut i = 0
  while i < n {
    let t = tokens[i]
    match t.kind {
      DocComment =>
        if t.text.contains("@component") {
          saw_component_doc = true
        }
      Ident =>
        if t.text == "fn" {
          let (is_comp, body_open, body_close) = vet_is_component_fn_header(
            tokens, i, saw_component_doc,
          )
          saw_component_doc = false
          if is_comp && body_open != -1 && body_close != -1 {
            vet_check_component_body_kgy001(
              file_path, tokens, line_starts, body_open, body_close, raw,
            )
          }
        } else if t.text == "for_each" || t.text == "for_each_reactive" {
          let lp = vet_next_code_tok(tokens, i + 1)
          if lp != -1 && tokens[lp].kind == Punct && tokens[lp].text == "(" {
            let rp = vet_find_matching(tokens, lp, "(", ")")
            if rp != -1 {
              vet_check_for_each_kgy002(
                file_path, tokens, line_starts, i, lp, rp, raw,
              )
            }
          }
        } else if is_interactive_widget_name(t.text) {
          // Skip function definitions (`fn button(...)`) and only check call sites.
          let mut prev = i - 1
          while prev >= 0 &&
                (
                  tokens[prev].kind == Whitespace ||
                  tokens[prev].kind == Newline
                ) {
            prev = prev - 1
          }
          let is_def = prev >= 0 &&
            tokens[prev].kind == Ident &&
            tokens[prev].text == "fn"
          if !is_def {
            let lp = vet_next_code_tok(tokens, i + 1)
            if lp != -1 && tokens[lp].kind == Punct && tokens[lp].text == "(" {
              let rp = vet_find_matching(tokens, lp, "(", ")")
              if rp != -1 {
                vet_check_interactive_kgy004(
                  file_path, tokens, line_starts, i, lp, rp, raw,
                )
              }
            }
          }
        } else if t.text != "pub" && t.text != "priv" && t.text != "async" {
          // Reset doc marker if another non-fn top-level declaration starts.
          if t.text == "struct" ||
            t.text == "enum" ||
            t.text == "trait" ||
            t.text == "let" ||
            t.text == "const" ||
            t.text == "type" {
            saw_component_doc = false
          }
        }
      _ => {
        let _ = vet_next_non_trivia(tokens, i)
      }
    }
    i = i + 1
  }
  if raw.length() == 0 {
    return raw
  }
  let lines = split_source_lines(source)
  let out : Array[VetDiagnostic] = []
  for d in raw {
    if !line_allows_code(lines, d.line, d.code) {
      out.push(d)
    }
  }
  out
}

///|
fn is_forbidden_release_import(pkg_path : String) -> Bool {
  pkg_path.contains("dev_host_v8") ||
  pkg_path.contains("unmbt/v8") ||
  pkg_path.contains("hmr_injector") ||
  pkg_path.contains("local_ipc")
}

///|
/// KGY003: Verify a `moon.pkg` / `moon.mod` manifest upholds Architecture Invariant #1 (Release Zero Bloat).
/// Skips `import { ... } for "test"` / `"wbtest"` blocks and exempts explicitly Dev-only packages.
pub fn vet_package_manifest(
  file_path : String,
  content : String,
  is_dev_package~ : Bool = false,
) -> Array[VetDiagnostic] {
  let out : Array[VetDiagnostic] = []
  if is_dev_package {
    return out
  }
  let chars = content.to_array()
  let line_starts = compute_line_starts(chars)
  let tokens = tokenize_moonbit(chars)
  let n = tokens.length()
  let mut i = 0
  while i < n {
    if tokens[i].kind == Ident && tokens[i].text == "import" {
      let lb = vet_next_code_tok(tokens, i + 1)
      if lb != -1 && tokens[lb].kind == Punct && tokens[lb].text == "{" {
        let rb = vet_find_matching(tokens, lb, "{", "}")
        if rb != -1 {
          // Check if followed by `for "test"` or `for "wbtest"`.
          let mut is_test_only = false
          let after = vet_next_code_tok(tokens, rb + 1)
          if after != -1 &&
            tokens[after].kind == Ident &&
            tokens[after].text == "for" {
            let target_str = vet_next_code_tok(tokens, after + 1)
            if target_str != -1 &&
              tokens[target_str].kind == StringLit &&
              tokens[target_str].text.contains("test") {
              is_test_only = true
            }
          }
          if !is_test_only {
            for k in (lb + 1)..<rb {
              if tokens[k].kind == StringLit &&
                is_forbidden_release_import(tokens[k].text) {
                out.push({
                  code: "KGY003",
                  severity: VetSeverity::Error,
                  file: file_path,
                  line: tokens[k].line,
                  col: col_for_token(tokens[k], line_starts),
                  message: "Release package manifest imports Dev/V8/IPC dependency \{tokens[k].text}.",
                  fix_hint: "Remove Dev/V8/IPC imports from Release packages to uphold Kaguya Architecture Invariant #1 (Release Zero Bloat).",
                })
              }
            }
          }
          i = rb + 1
          continue
        }
      }
    }
    i = i + 1
  }
  out
}
