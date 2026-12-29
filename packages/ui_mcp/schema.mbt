///|
/// Declarative JSON Schema definition for MCP tool parameters.
#derive(Eq, Debug)
pub(all) struct Schema {
  kind : String
  description : String
  required : Bool
  properties : Array[(String, Schema)]
}

///|
/// Construct a `string` parameter schema.
pub fn str(description~ : String = "", required~ : Bool = false) -> Schema {
  { kind: "string", description, required, properties: [], }
}

///|
/// Construct an `integer` parameter schema.
pub fn int(description~ : String = "", required~ : Bool = false) -> Schema {
  { kind: "integer", description, required, properties: [], }
}

///|
/// Construct a `number` parameter schema.
pub fn num(description~ : String = "", required~ : Bool = false) -> Schema {
  { kind: "number", description, required, properties: [], }
}

///|
/// Construct a `boolean` parameter schema.
pub fn bool(description~ : String = "", required~ : Bool = false) -> Schema {
  { kind: "boolean", description, required, properties: [], }
}

///|
/// Construct an `object` schema from named field schemas.
pub fn obj(
  properties : Array[(String, Schema)],
  description~ : String = "",
) -> Schema {
  { kind: "object", description, required: false, properties, }
}

///|
/// Convert a `Schema` into standard JSON Schema `Json`.
pub fn Schema::to_json(self : Schema) -> Json {
  let m : Map[String, Json] = Map([])
  m["type"] = Json::string(self.kind)
  if self.description.length() > 0 {
    m["description"] = Json::string(self.description)
  }
  if self.kind == "object" {
    let props : Map[String, Json] = Map([])
    let req : Array[Json] = []
    for pair in self.properties {
      let (name, field) = pair
      props[name] = field.to_json()
      if field.required {
        req.push(Json::string(name))
      }
    }
    m["properties"] = Json::object(props)
    if req.length() > 0 {
      m["required"] = Json::array(req)
    }
  }
  Json::object(m)
}

///|
/// Typed error raised when an MCP tool receives invalid or missing arguments.
#derive(Eq, Debug)
pub(all) suberror ToolError {
  InvalidArgument(message~ : String)
  ExecutionFailed(message~ : String)
}

///|
/// Ergonomic typed wrapper over JSON object tool arguments.
pub struct ToolArgs {
  raw : Map[String, Json]
}

///|
/// Construct `ToolArgs` from a parsed JSON map.
pub fn ToolArgs::new(raw : Map[String, Json]) -> ToolArgs {
  { raw, }
}

///|
/// Borrow the underlying JSON map.
pub fn ToolArgs::raw(self : ToolArgs) -> Map[String, Json] {
  self.raw
}

///|
/// Read a required `String` argument or raise `ToolError::InvalidArgument`.
pub fn ToolArgs::require_string(
  self : ToolArgs,
  key : String,
) -> String raise ToolError {
  match self.raw.get(key) {
    Some(Json::String(s)) => s
    _ =>
      raise ToolError::InvalidArgument(
        message="missing required string argument '\{key}'",
      )
  }
}

///|
/// Read an optional `String` argument.
pub fn ToolArgs::opt_string(self : ToolArgs, key : String) -> String? {
  match self.raw.get(key) {
    Some(Json::String(s)) => Some(s)
    _ => None
  }
}

///|
/// Read a required `Int32` argument or raise `ToolError::InvalidArgument`.
pub fn ToolArgs::require_int(
  self : ToolArgs,
  key : String,
) -> Int32 raise ToolError {
  match self.raw.get(key) {
    Some(Json::Number(n, ..)) => n.to_int()
    _ =>
      raise ToolError::InvalidArgument(
        message="missing required integer argument '\{key}'",
      )
  }
}

///|
/// Read an optional `Int32` argument.
pub fn ToolArgs::opt_int(self : ToolArgs, key : String) -> Int32? {
  match self.raw.get(key) {
    Some(Json::Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
/// Read an optional `Double` argument.
pub fn ToolArgs::opt_double(self : ToolArgs, key : String) -> Double? {
  match self.raw.get(key) {
    Some(Json::Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
/// Read an optional `Bool` argument.
pub fn ToolArgs::opt_bool(self : ToolArgs, key : String) -> Bool? {
  match self.raw.get(key) {
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    _ => None
  }
}

///|
/// Structured MCP tool invocation result.
#derive(Eq, Debug)
pub(all) struct ToolResult {
  content_text : String
  is_error : Bool
}

///|
/// Return a successful text `ToolResult`.
pub fn text(content : String) -> ToolResult {
  { content_text: content, is_error: false, }
}

///|
/// Return a successful JSON-encoded `ToolResult`.
pub fn json_result(value : Json) -> ToolResult {
  { content_text: value.stringify(), is_error: false, }
}

///|
/// Return a tool error `ToolResult` (`isError: true`).
pub fn error_result(message : String) -> ToolResult {
  { content_text: message, is_error: true, }
}
